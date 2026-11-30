import os
from unittest.mock import patch

import requests
from django.test import SimpleTestCase, TestCase

from .models import Game
from .services.igdb import fetch_games_by_ids, fetch_games_by_names, fetch_games_page, sync_games


class EditionFetchTests(SimpleTestCase):
    @patch("games.services.igdb.requests.post")
    def test_legacy_name_lookup_escapes_names_and_requests_exact_case_insensitive_matches(self, post):
        post.return_value.json.return_value = []
        fetch_games_by_names("token", "client", ['Game "Special"', "Player's Edition"])
        query = post.call_args.kwargs["data"]
        self.assertIn('name ~ "Game \\"Special\\""', query)
        self.assertIn('name ~ "Player\'s Edition"', query)
        self.assertNotIn("version_parent = null", query)
        self.assertNotIn("*", query)

    @patch("games.services.igdb.time.sleep")
    @patch("games.services.igdb.requests.post")
    def test_legacy_name_lookup_reads_every_page_before_disambiguating(self, post, sleep):
        first_page = [{"id": index, "name": "Repeated"} for index in range(1, 501)]
        post.return_value.json.side_effect = [first_page, [{"id": 501, "name": "Repeated"}]]
        result = fetch_games_by_names("token", "client", ["Repeated"])
        self.assertEqual(len(result), 501)
        self.assertIn("offset 500;", post.call_args.kwargs["data"])

    @patch("games.services.igdb.requests.post")
    def test_catalog_queries_exclude_versions_not_words_in_game_names(self, post):
        post.return_value.json.return_value = []
        fetch_games_page("token", "client", offset=100, limit=25)
        query = post.call_args.kwargs["data"]
        self.assertIn("where game_type = 0 & version_parent = null;", query)
        self.assertIn("version_parent,", query)
        self.assertIn("version_title,", query)
        self.assertNotIn("Ultimate", query)
        self.assertNotIn("Deluxe", query)

    @patch("games.services.igdb.requests.post")
    def test_id_lookup_includes_editions_and_normalizes_the_requested_ids(self, post):
        edition = {"id": 103206, "name": "Red Dead Redemption 2: Ultimate Edition", "version_parent": 25076}
        post.return_value.json.return_value = [edition]
        result = fetch_games_by_ids("token", "client", [103206, "25076", 103206])
        self.assertEqual(result, [edition])
        query = post.call_args.kwargs["data"]
        self.assertIn("where id = (25076,103206);", query)
        self.assertIn("limit 2;", query)
        self.assertIn("version_parent", query)
        self.assertNotIn("version_parent = null", query)
        self.assertNotIn("game_type = 0", query)
        post.return_value.raise_for_status.assert_called_once()

    @patch("games.services.igdb.requests.post")
    def test_empty_or_invalid_lookup_does_not_issue_api_queries(self, post):
        self.assertEqual(fetch_games_by_ids("token", "client", []), [])
        for ids in ([0], [-1], [True], [1.5], ["not-an-id"], range(1, 502)):
            with self.subTest(ids=ids):
                with self.assertRaises(ValueError):
                    fetch_games_by_ids("token", "client", ids)
        post.assert_not_called()

    @patch("games.services.igdb.requests.post")
    def test_lookup_rejects_http_errors_and_unexpected_responses(self, post):
        post.return_value.raise_for_status.side_effect = requests.HTTPError("503")
        with self.assertRaises(requests.HTTPError):
            fetch_games_by_ids("token", "client", [25076])
        post.return_value.json.assert_not_called()
        post.return_value.raise_for_status.side_effect = None
        post.return_value.json.return_value = {"unexpected": "response"}
        with self.assertRaises(RuntimeError):
            fetch_games_by_ids("token", "client", [25076])


@patch.dict(os.environ, {"CLIENT_ID": "client", "CLIENT_SECRET": "secret"})
class EditionImportTests(TestCase):
    def sync(self, payloads):
        with patch("games.services.igdb.get_twitch_token", return_value="token"), patch(
            "games.services.igdb.fetch_platforms_page", return_value=[]
        ), patch("games.services.igdb.fetch_games_page", return_value=payloads):
            return sync_games(pages=1, limit=100, delay=0)

    def test_parented_editions_are_skipped_even_when_returned_by_the_upstream_query(self):
        result = self.sync([
            {"id": 25076, "name": "Red Dead Redemption 2"},
            {"id": 103206, "name": "Red Dead Redemption 2: Ultimate Edition", "version_parent": 25076},
            {"id": 100, "name": "Deluxe release", "version_parent": {"id": 25076}},
        ])
        self.assertEqual(result["total"], 1)
        self.assertEqual(list(Game.objects.values_list("igdb_id", flat=True)), [25076])

    def test_legitimate_ultimate_deluxe_and_edition_titles_without_a_parent_remain(self):
        names = ["Super Smash Bros. Ultimate", "Kirby: Triple Deluxe", "Minecraft: Java Edition"]
        result = self.sync([{"id": index + 1, "name": name, "version_parent": None} for index, name in enumerate(names)])
        self.assertEqual(result["total"], 3)
        self.assertEqual(set(Game.objects.values_list("name", flat=True)), set(names))

    def test_reimporting_a_known_alias_without_parent_metadata_cannot_modify_or_reexpose_it(self):
        base = Game.objects.create(name="Base", release_date="2020-01-01", igdb_id=1)
        edition = Game.objects.create(
            name="Base: Ultimate Edition", release_date="2020-01-01", igdb_id=2,
            canonical_game=base, rating=70,
        )
        result = self.sync([{"id": 2, "name": "Changed alias name", "rating": 99}])
        self.assertEqual(result["total"], 0)
        edition.refresh_from_db()
        self.assertEqual(edition.name, "Base: Ultimate Edition")
        self.assertEqual(edition.rating, 70)
        self.assertEqual(edition.canonical_game_id, base.pk)
        self.assertEqual(Game.objects.count(), 2)
