import os
from io import StringIO
from unittest.mock import patch

import requests
from django.contrib.auth import get_user_model
from django.core.management import call_command
from django.test import TestCase

from game_comment.models import GameComment
from game_platform.models import GamePlatform
from libraries.models import GamesLibrary
from platforms.models import Platform
from posts.models import Post
from .models import Game, GameEditionMerge, Genre, Theme
from .services.edition_merge import deduplicate_game_editions

User = get_user_model()


@patch.dict(os.environ, {"CLIENT_ID": "test-client", "CLIENT_SECRET": "test-secret"})
class EditionMergeTests(TestCase):
    def setUp(self):
        self.base = Game.objects.create(
            igdb_id=100, name="Main game", release_date="2020-01-01",
            rating=80, rating_count=100, aggregated_rating=85, aggregated_rating_count=12,
        )
        self.edition = Game.objects.create(
            igdb_id=200, name="Main game: Ultimate Edition", release_date="2020-01-01",
            rating=99, rating_count=3, aggregated_rating=100, aggregated_rating_count=1,
        )
        self.user = User.objects.create_user(username="player")
        self.payloads = {
            100: {"id": 100, "name": "Main game"},
            200: {"id": 200, "name": "Main game: Ultimate Edition", "version_parent": 100},
        }

    def execute(self, apply=False, **kwargs):
        def fetch(token, client_id, ids):
            return [self.payloads[item_id] for item_id in ids if item_id in self.payloads]
        with patch("games.services.edition_merge.get_twitch_token", return_value="token"), patch(
            "games.services.edition_merge.fetch_games_by_ids", side_effect=fetch
        ), patch(
            "games.services.edition_merge.fetch_games_by_names",
            side_effect=lambda token, client, names: [item for item in self.payloads.values() if item["name"].casefold() in {name.casefold() for name in names}],
        ):
            return deduplicate_game_editions(apply=apply, delay=0, **kwargs)

    def test_dry_run_describes_moves_without_writing_anything(self):
        entry = GamesLibrary.objects.create(user=self.user, game=self.edition, rating=9)
        post = Post.objects.create(user=self.user, game=self.edition, title="Post", content="Text")
        result = self.execute()
        self.assertFalse(result["apply"])
        self.assertEqual(result["summary"], {
            "aliases": 1, "canonical_created": 0, "library_moved": 1,
            "library_conflicts": 0, "posts_moved": 1, "comments_moved": 0,
        })
        self.assertEqual(result["plan"][0]["canonical_id"], self.base.pk)
        self.edition.refresh_from_db()
        entry.refresh_from_db()
        post.refresh_from_db()
        self.assertIsNone(self.edition.canonical_game_id)
        self.assertEqual(entry.game_id, self.edition.pk)
        self.assertEqual(post.game_id, self.edition.pk)
        self.assertFalse(GameEditionMerge.objects.exists())

    def test_merge_preserves_entry_and_content_ids_and_copies_metadata(self):
        entry = GamesLibrary.objects.create(user=self.user, game=self.edition, rating=9, state="completed")
        post = Post.objects.create(user=self.user, game=self.edition, title="Post", content="Text")
        comment = GameComment.objects.create(user=self.user, game=self.edition, comment="Opinion")
        genre = Genre.objects.create(igdb_id=12, name="RPG")
        theme = Theme.objects.create(igdb_id=17, name="Fantasy")
        self.edition.genres.add(genre)
        self.edition.themes.add(theme)
        pc = Platform.objects.create(name="PC")
        console = Platform.objects.create(name="Console")
        GamePlatform.objects.create(game=self.base, platform=pc)
        for platform in (pc, console):
            GamePlatform.objects.create(game=self.edition, platform=platform)
        result = self.execute(apply=True)
        for obj in (entry, post, comment, self.edition, self.base):
            obj.refresh_from_db()
        self.assertEqual((entry.game_id, entry.rating, entry.state), (self.base.pk, 9, "completed"))
        self.assertEqual((post.game_id, comment.game_id), (self.base.pk, self.base.pk))
        self.assertEqual(self.edition.canonical_game_id, self.base.pk)
        self.assertEqual(self.base.rating, 80)
        self.assertEqual(self.edition.rating, 99)
        self.assertEqual(set(self.base.genres.all()), {genre})
        self.assertEqual(set(self.base.themes.all()), {theme})
        self.assertEqual(set(GamePlatform.objects.filter(game=self.base).values_list("platform_id", flat=True)), {pc.pk, console.pk})
        self.assertEqual(Game.objects.count(), 2)
        audit = GameEditionMerge.objects.get(edition=self.edition)
        event = audit.snapshot["events"][0]
        self.assertEqual(event["libraries"][0]["edition_entry"]["id"], entry.pk)
        self.assertEqual(event["libraries"][0]["edition_entry"]["game_id"], self.edition.pk)
        self.assertEqual(event["post_ids"], [post.pk])
        self.assertEqual(event["comment_ids"], [comment.pk])
        self.assertEqual(result["summary"]["comments_moved"], 1)

    def test_conflicting_ratings_are_archived_and_base_score_remains_authoritative(self):
        base_entry = GamesLibrary.objects.create(user=self.user, game=self.base, rating=6, state="playing")
        duplicate = GamesLibrary.objects.create(user=self.user, game=self.edition, rating=10, state="completed")
        duplicate_id = duplicate.pk
        result = self.execute(apply=True)
        base_entry.refresh_from_db()
        self.assertEqual((base_entry.rating, base_entry.state), (6, "playing"))
        self.assertEqual(GamesLibrary.objects.filter(user=self.user).count(), 1)
        self.assertFalse(GamesLibrary.objects.filter(pk=duplicate_id).exists())
        archived = GameEditionMerge.objects.get(edition=self.edition).snapshot["events"][0]["libraries"][0]
        self.assertEqual(archived["action"], "conflict")
        self.assertEqual(archived["edition_entry"], {"id": duplicate_id, "user_id": self.user.pk, "game_id": self.edition.pk, "rating": 10, "state": "completed"})
        self.assertEqual(archived["canonical_entry_before"]["rating"], 6)
        self.assertEqual(result["summary"]["library_conflicts"], 1)

    def test_unrated_base_inherits_score_but_keeps_its_existing_status(self):
        base_entry = GamesLibrary.objects.create(user=self.user, game=self.base, state="playing")
        GamesLibrary.objects.create(user=self.user, game=self.edition, rating=9, state="completed")
        self.execute(apply=True)
        base_entry.refresh_from_db()
        self.assertEqual((base_entry.rating, base_entry.state), (9, "playing"))
        event = GameEditionMerge.objects.get(edition=self.edition).snapshot["events"][0]
        self.assertIsNone(event["libraries"][0]["canonical_entry_before"]["rating"])

    def test_idempotent_rerun_and_new_legacy_references_append_to_history(self):
        entry = GamesLibrary.objects.create(user=self.user, game=self.edition, rating=9)
        self.execute(apply=True)
        first_snapshot = GameEditionMerge.objects.get(edition=self.edition).snapshot
        second = self.execute(apply=True)
        self.assertEqual(second["summary"]["library_moved"], 0)
        self.assertEqual(GameEditionMerge.objects.get(edition=self.edition).snapshot, first_snapshot)
        visitor = User.objects.create_user(username="visitor")
        newer = GamesLibrary.objects.create(user=visitor, game=self.edition, rating=7)
        self.execute(apply=True)
        newer.refresh_from_db()
        entry.refresh_from_db()
        self.assertEqual((newer.game_id, entry.game_id), (self.base.pk, self.base.pk))
        self.assertEqual(len(GameEditionMerge.objects.get(edition=self.edition).snapshot["events"]), 2)

    def test_missing_parent_is_fetched_and_created_with_parent_ratings(self):
        self.payloads[200]["version_parent"] = {"id": 300}
        self.payloads[300] = {"id": 300, "name": "New parent", "rating": 75, "rating_count": 20, "aggregated_rating": 70, "aggregated_rating_count": 8, "genres": [{"id": 12, "name": "RPG"}]}
        preview = self.execute()
        self.assertEqual(preview["summary"]["canonical_created"], 1)
        self.assertFalse(Game.objects.filter(igdb_id=300).exists())
        result = self.execute(apply=True)
        parent = Game.objects.get(igdb_id=300)
        self.edition.refresh_from_db()
        self.assertEqual(self.edition.canonical_game_id, parent.pk)
        self.assertEqual((parent.rating, parent.aggregated_rating), (75, 70))
        self.assertEqual(parent.genres.get().igdb_id, 12)
        self.assertEqual(result["summary"]["canonical_created"], 1)

    def test_unique_unbound_parent_adoption_preserves_local_library_links(self):
        parent = Game.objects.create(name="New parent", release_date="2020-01-01")
        entry = GamesLibrary.objects.create(user=self.user, game=parent, rating=8)
        self.payloads[200]["version_parent"] = 300
        self.payloads[300] = {"id": 300, "name": "New parent"}
        self.execute(apply=True)
        parent.refresh_from_db()
        entry.refresh_from_db()
        self.assertEqual(parent.igdb_id, 300)
        self.assertEqual(entry.game_id, parent.pk)

    def test_sibling_and_nested_editions_flatten_to_one_parent_and_plan_collisions(self):
        sibling = Game.objects.create(igdb_id=400, name="Special", release_date="2020-01-01")
        self.payloads[200]["version_parent"] = 400
        self.payloads[400] = {"id": 400, "name": "Special", "version_parent": 100}
        GamesLibrary.objects.create(user=self.user, game=self.edition, rating=9)
        GamesLibrary.objects.create(user=self.user, game=sibling, rating=8)
        preview = self.execute()
        self.assertEqual((preview["summary"]["library_moved"], preview["summary"]["library_conflicts"]), (1, 1))
        applied = self.execute(apply=True)
        self.assertEqual(applied["summary"], preview["summary"])
        sibling.refresh_from_db()
        self.edition.refresh_from_db()
        self.assertEqual((sibling.canonical_game_id, self.edition.canonical_game_id), (self.base.pk, self.base.pk))
        self.assertEqual(GamesLibrary.objects.filter(user=self.user, game=self.base).count(), 1)

    def test_genuine_ultimate_title_and_ambiguous_names_are_not_stripped(self):
        real = Game.objects.create(igdb_id=500, name="Super Smash Bros. Ultimate", release_date="2020-01-01")
        self.payloads[500] = {"id": 500, "name": real.name}
        self.execute(apply=True)
        real.refresh_from_db()
        self.assertIsNone(real.canonical_game_id)
        self.assertEqual(real.name, "Super Smash Bros. Ultimate")

    def test_cyclic_or_missing_parent_aborts_before_any_database_change(self):
        for payload in (
            {100: {"id": 100, "name": "Main", "version_parent": 200}, 200: self.payloads[200]},
            {100: self.payloads[100], 200: {"id": 200, "name": "Edition", "version_parent": 999}},
        ):
            with self.subTest(payload=payload):
                self.payloads = payload
                with self.assertRaises(ValueError):
                    self.execute(apply=True)
                self.assertFalse(GameEditionMerge.objects.exists())
                self.assertEqual(Game.objects.count(), 2)

    def test_failure_after_merging_rolls_back_alias_history_and_all_references(self):
        from .services.edition_merge import _merge_one
        entry = GamesLibrary.objects.create(user=self.user, game=self.edition, rating=9)
        def fail(edition, root):
            _merge_one(edition, root)
            raise RuntimeError("Interrupted")
        with patch("games.services.edition_merge._merge_one", side_effect=fail):
            with self.assertRaises(RuntimeError):
                self.execute(apply=True)
        entry.refresh_from_db()
        self.edition.refresh_from_db()
        self.assertEqual(entry.game_id, self.edition.pk)
        self.assertIsNone(self.edition.canonical_game_id)
        self.assertFalse(GameEditionMerge.objects.exists())

    def test_command_is_dry_run_by_default(self):
        output = StringIO()
        with patch("games.services.edition_merge.get_twitch_token", return_value="token"), patch(
            "games.services.edition_merge.fetch_games_by_ids", return_value=list(self.payloads.values())
        ):
            call_command("deduplicate_game_editions", delay=0, stdout=output)
        self.assertIn("DRY RUN", output.getvalue())
        self.assertFalse(GameEditionMerge.objects.exists())

    def test_unique_legacy_edition_is_identified_but_original_identity_is_archived(self):
        self.edition.igdb_id = None
        self.edition.save(update_fields=["igdb_id"])
        self.execute()
        self.edition.refresh_from_db()
        self.assertIsNone(self.edition.igdb_id)
        self.assertIsNone(self.edition.canonical_game_id)
        self.execute(apply=True)
        self.edition.refresh_from_db()
        self.assertEqual(self.edition.igdb_id, 200)
        self.assertEqual(self.edition.canonical_game_id, self.base.pk)
        self.assertIsNone(GameEditionMerge.objects.get(edition=self.edition).snapshot["edition"]["igdb_id"])

    def test_ambiguous_legacy_name_is_left_unmodified(self):
        self.edition.igdb_id = None
        self.edition.save(update_fields=["igdb_id"])
        self.payloads[201] = {"id": 201, "name": self.edition.name, "version_parent": 100}
        result = self.execute(apply=True)
        self.assertEqual(result["summary"]["aliases"], 0)
        self.edition.refresh_from_db()
        self.assertIsNone(self.edition.igdb_id)
        self.assertIsNone(self.edition.canonical_game_id)
