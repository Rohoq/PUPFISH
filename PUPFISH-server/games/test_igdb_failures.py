from io import StringIO
from unittest.mock import patch

import requests
from django.core.management import call_command
from django.test import SimpleTestCase

from .services.igdb import fetch_games_page, fetch_platforms_page


class IgdbFailureTests(SimpleTestCase):
    @patch("games.services.igdb.requests.post")
    def test_http_failures_are_not_treated_as_empty_successful_sync(self, request):
        response = request.return_value
        response.raise_for_status.side_effect = requests.HTTPError("503 unavailable")
        for fetch in (fetch_games_page, fetch_platforms_page):
            with self.subTest(fetch=fetch.__name__):
                with self.assertRaises(requests.HTTPError):
                    fetch("token", "client")
        response.json.assert_not_called()

    @patch("games.services.igdb.requests.post")
    def test_malformed_successful_responses_report_failure(self, request):
        request.return_value.json.return_value = {"unexpected": "shape"}
        for fetch in (fetch_games_page, fetch_platforms_page):
            with self.subTest(fetch=fetch.__name__):
                with self.assertRaises(RuntimeError):
                    fetch("token", "client")

    @patch("api.management.commands.seed_igdb.sync_games")
    def test_manual_seed_uses_the_same_metadata_sync_as_daily_job(self, sync):
        sync.return_value = {"total": 2, "created": 1, "updated": 1, "platforms": 3}
        output = StringIO()
        call_command("seed_igdb", pages=2, limit=25, stdout=output)
        self.assertEqual(sync.call_args.kwargs["pages"], 2)
        self.assertEqual(sync.call_args.kwargs["limit"], 25)
        self.assertIn("total: 2", output.getvalue())
