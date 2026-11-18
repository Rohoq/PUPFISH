from django.test import TestCase

from games.models import Game


class GameRankingTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        Game.objects.bulk_create([
            Game(name=f"Matching game {i}", release_date="2020-01-01", rating=80-i)
            for i in range(14)
        ] + [
            Game(name=f"Other game {i}", release_date="2020-01-01", rating=99-i)
            for i in range(10)
        ] + [
            Game(name="Unrated game", release_date="2020-01-01", rating=None),
        ])

    def test_search_is_applied_before_top_ten_limit(self):
        response = self.client.get("/api/games/", {"top": "10", "search": "Matching"})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data["count"], 10)
        self.assertIsNone(data["next"])
        self.assertEqual(
            [game["name"] for game in data["results"]],
            [f"Matching game {i}" for i in range(10)],
        )

    def test_top_ten_uses_whole_catalog_and_excludes_unrated(self):
        response = self.client.get("/api/games/", {"top": "10"})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            [game["name"] for game in response.json()["results"]],
            [f"Other game {i}" for i in range(10)],
        )

    def test_regular_search_is_not_limited_to_ten(self):
        response = self.client.get("/api/games/", {"search": "Matching"})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["count"], 14)

    def test_search_without_matches_returns_empty_ranking(self):
        response = self.client.get("/api/games/", {"top": "10", "search": "Missing"})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["results"], [])
