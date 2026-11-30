import os
from io import StringIO
from unittest.mock import patch

import requests
from django.contrib.auth import get_user_model
from django.core.management import call_command
from django.core.management.base import CommandError
from django.db import connection
from django.test import TestCase
from django.test.utils import CaptureQueriesContext

from libraries.models import GamesLibrary
from .models import Game, Genre, Theme
from .services.metadata_backfill import backfill_game_metadata


@patch.dict(os.environ, {"CLIENT_ID": "client", "CLIENT_SECRET": "secret"})
class MetadataBackfillTests(TestCase):
    def run_backfill(self, payloads, **kwargs):
        with patch("games.services.metadata_backfill.get_twitch_token", return_value="token"), patch(
            "games.services.metadata_backfill.fetch_games_page", return_value=payloads
        ):
            return backfill_game_metadata(pages=1, limit=100, delay=0, **kwargs)

    def game(self, name, **kwargs):
        return Game.objects.create(name=name, release_date="2020-01-01", **kwargs)

    def test_adoption_preserves_local_ids_libraries_and_non_metadata_fields(self):
        game = self.game("Legacy", cover_url="https://example.com/cover.jpg", steam_app_id="100")
        user = get_user_model().objects.create_user(username="player")
        entry = GamesLibrary.objects.create(user=user, game=game, rating=9)
        result = self.run_backfill([{
            "id": 50, "name": "Legacy", "rating": 88, "rating_count": 100,
            "aggregated_rating": 91, "aggregated_rating_count": 20,
            "cover": {"url": "https://example.com/ignored.jpg"},
            "genres": [{"id": 12, "name": "RPG"}],
            "themes": [{"id": 17, "name": "Fantasy"}],
        }])
        game.refresh_from_db()
        entry.refresh_from_db()
        self.assertEqual(result["matched"], 1)
        self.assertEqual(game.igdb_id, 50)
        self.assertEqual(entry.game_id, game.pk)
        self.assertEqual(game.rating, 88)
        self.assertEqual(game.aggregated_rating, 91)
        self.assertEqual(game.cover_url, "https://example.com/cover.jpg")
        self.assertEqual(game.steam_app_id, "100")
        self.assertEqual(str(game.release_date), "2020-01-01")
        self.assertEqual(game.genres.get().name, "RPG")
        self.assertEqual(game.themes.get().igdb_id, 17)

    def test_known_id_renames_and_replaces_only_present_relations(self):
        game = self.game("Old name", igdb_id=50, rating=80, rating_count=4)
        old = Genre.objects.create(igdb_id=1, name="Old genre")
        theme = Theme.objects.create(igdb_id=17, name="Fantasy")
        game.genres.add(old)
        game.themes.add(theme)
        self.run_backfill([{"id": 50, "name": "New name", "genres": []}])
        game.refresh_from_db()
        self.assertEqual(game.name, "New name")
        self.assertEqual(game.rating, 80)
        self.assertFalse(game.genres.exists())
        self.assertEqual(game.themes.get(), theme)

    def test_ambiguous_names_conflicting_ids_and_unknown_games_are_skipped(self):
        self.game("Ambiguous")
        self.game("Ambiguous")
        one = self.game("One local name")
        known = self.game("Known title", igdb_id=90)
        result = self.run_backfill([
            {"id": 1, "name": "Ambiguous"},
            {"id": 2, "name": "One local name"},
            {"id": 3, "name": "One local name"},
            {"id": 4, "name": "Known title"},
            {"id": 5, "name": "Absent from catalog"},
            {"id": 90, "name": "Renamed known game"},
        ])
        self.assertEqual(result["matched"], 1)
        self.assertEqual(result["skipped"], 5)
        self.assertEqual(Game.objects.count(), 4)
        one.refresh_from_db()
        known.refresh_from_db()
        self.assertIsNone(one.igdb_id)
        self.assertEqual(known.name, "Renamed known game")

    def test_duplicate_external_ids_apply_once_and_taxonomies_upsert(self):
        game = self.game("Game", igdb_id=50)
        genre = Genre.objects.create(igdb_id=12, name="Old genre name")
        result = self.run_backfill([
            {"id": 50, "name": "Game", "genres": [{"id": 12, "name": "Stale name"}]},
            {"id": 50, "name": "Latest name", "genres": [{"id": 12, "name": "RPG"}, {"id": 12, "name": "RPG"}]},
        ])
        self.assertEqual(result["fetched"], 2)
        self.assertEqual(result["unique"], 1)
        self.assertEqual(result["duplicates"], 1)
        self.assertEqual(result["matched"], 1)
        game.refresh_from_db()
        genre.refresh_from_db()
        self.assertEqual(game.name, "Latest name")
        self.assertEqual(game.genres.count(), 1)
        self.assertEqual(genre.name, "RPG")

    def test_name_ambiguity_is_detected_across_pages_before_adopting_legacy_rows(self):
        legacy = self.game("Shared title")
        identified = self.game("Known title", igdb_id=2)
        with patch("games.services.metadata_backfill.get_twitch_token", return_value="token"), patch(
            "games.services.metadata_backfill.fetch_games_page",
            side_effect=[
                [{"id": 1, "name": "Shared title"}],
                [{"id": 2, "name": "Shared title"}],
            ],
        ):
            result = backfill_game_metadata(pages=2, limit=1, delay=0)
        legacy.refresh_from_db()
        identified.refresh_from_db()
        self.assertIsNone(legacy.igdb_id)
        self.assertEqual(identified.name, "Shared title")
        self.assertEqual(result["matched"], 1)
        self.assertEqual(result["skipped"], 1)

    def test_read_query_count_does_not_grow_per_game(self):
        Game.objects.bulk_create([
            Game(name=f"Game {number}", release_date="2020-01-01") for number in range(60)
        ])
        payloads = [{"id": number + 1, "name": f"Game {number}", "genres": [{"id": 12, "name": "RPG"}], "themes": [{"id": 17, "name": "Fantasy"}]} for number in range(60)]
        with CaptureQueriesContext(connection) as queries:
            result = self.run_backfill(payloads)
        self.assertEqual(result["matched"], 60)
        selects = [item["sql"] for item in queries if item["sql"].lstrip().upper().startswith("SELECT")]
        self.assertLessEqual(len(selects), 3)
        self.assertLessEqual(len(queries), 15)

    def test_failure_fetching_later_page_does_not_write_partial_metadata(self):
        game = self.game("Game")
        with patch("games.services.metadata_backfill.get_twitch_token", return_value="token"), patch(
            "games.services.metadata_backfill.fetch_games_page",
            side_effect=[[{"id": 50, "name": "Game"}], requests.HTTPError("upstream unavailable")],
        ):
            with self.assertRaises(requests.HTTPError):
                backfill_game_metadata(pages=2, limit=1, delay=0)
        game.refresh_from_db()
        self.assertIsNone(game.igdb_id)

    def test_command_reports_invalid_arguments_and_http_failures(self):
        for kwargs in ({"pages": 0}, {"limit": 501}, {"delay": -1}):
            with self.assertRaises(CommandError):
                call_command("backfill_game_metadata", stdout=StringIO(), **kwargs)
        with patch("api.management.commands.backfill_game_metadata.backfill_game_metadata", side_effect=requests.HTTPError("unavailable")):
            with self.assertRaises(CommandError):
                call_command("backfill_game_metadata", stdout=StringIO())
