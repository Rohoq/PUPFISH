from django.contrib.auth import get_user_model
from django.test import TestCase

from games.models import Game
from libraries.models import GamesLibrary


class GameRankingTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        User = get_user_model()
        voters = [User.objects.create_user(username=f"voter_{i}") for i in range(10)]
        matches = [
            Game.objects.create(name=f"Matching game {i}", release_date="2020-01-01", rating=99-i)
            for i in range(14)
        ]
        others = [
            Game.objects.create(name=f"Other game {i}", release_date="2020-01-01", rating=10+i)
            for i in range(10)
        ]
        GamesLibrary.objects.bulk_create([
            GamesLibrary(user=voters[j], game=game, rating=8-((i+j)//2))
            for i, game in enumerate(matches) for j in range(2)
        ] + [
            GamesLibrary(user=voter, game=game, rating=9 if j < i else 10)
            for i, game in enumerate(others) for j, voter in enumerate(voters)
        ])
        cls.unrated = Game.objects.create(name="IGDB favorite without Pupfish votes", release_date="2020-01-01", rating=100, rating_count=1000)

    def test_search_is_applied_before_top_ten_limit(self):
        response = self.client.get("/api/games/", {"top": "10", "search": "Matching"})
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data["count"], 10)
        self.assertIsNone(data["next"])
        self.assertEqual([game["name"] for game in data["results"]], [f"Matching game {i}" for i in range(10)])

    def test_top_ten_uses_pupfish_averages_and_ignores_igdb_order(self):
        response = self.client.get("/api/games/", {"top": "10"})
        self.assertEqual(response.status_code, 200)
        items = response.json()["results"]
        self.assertEqual([game["name"] for game in items], [f"Other game {i}" for i in range(10)])
        self.assertEqual(items[0]["community_rating"], 10.0)
        self.assertEqual(items[0]["community_rating_count"], 10)
        self.assertNotIn(self.unrated.pk, [game["id"] for game in items])

    def test_unrated_and_inactive_users_votes_do_not_enter_the_ranking(self):
        User = get_user_model()
        inactive = User.objects.create_user(username="inactive", is_active=False)
        active = User.objects.create_user(username="unrated")
        GamesLibrary.objects.create(user=inactive, game=self.unrated, rating=10)
        GamesLibrary.objects.create(user=active, game=self.unrated, rating=None)
        response = self.client.get("/api/games/", {"top": "10", "search": "IGDB favorite"})
        self.assertEqual(response.json()["results"], [])

    def test_equal_averages_use_vote_count_then_id_and_refresh_after_rating_change(self):
        User = get_user_model()
        voters = [User.objects.create_user(username=f"tie_voter_{i}") for i in range(3)]
        first, second = [Game.objects.create(name=f"Tie game {i}", release_date="2020-01-01") for i in range(2)]
        first_entry = GamesLibrary.objects.create(user=voters[0], game=first, rating=9)
        for voter in voters[:2]:
            GamesLibrary.objects.create(user=voter, game=second, rating=9)
        def ranked_ids():
            return [item["id"] for item in self.client.get("/api/games/", {"top": "10", "search": "Tie game"}).json()["results"]]
        self.assertEqual(ranked_ids(), [second.pk, first.pk])
        GamesLibrary.objects.create(user=voters[1], game=first, rating=9)
        self.assertEqual(ranked_ids(), [first.pk, second.pk])
        first_entry.rating = 1
        first_entry.save(update_fields=["rating"])
        self.assertEqual(ranked_ids(), [second.pk, first.pk])
        GamesLibrary.objects.filter(game__in=[first, second]).update(rating=None)
        self.assertEqual(ranked_ids(), [])

    def test_regular_search_is_not_limited_to_ten(self):
        response = self.client.get("/api/games/", {"search": "Matching"})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["count"], 14)

    def test_search_without_matches_returns_empty_ranking(self):
        response = self.client.get("/api/games/", {"top": "10", "search": "Missing"})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["results"], [])
