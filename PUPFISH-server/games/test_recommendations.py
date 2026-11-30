from django.contrib.auth import get_user_model
from django.db import connection
from django.test.utils import CaptureQueriesContext
from rest_framework.test import APITestCase

from game_platform.models import GamePlatform
from libraries.models import GamesLibrary
from platforms.models import Platform
from user.models import Friendship
from user_platform.models import UserPlatform
from .models import Game, Genre, Theme
from .services.recommendation_cache import invalidate_recommendations, refresh_user_recommendations

User = get_user_model()


class RecommendationTests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(username="player")
        self.client.force_authenticate(self.user)
        self.rpg = Genre.objects.create(igdb_id=12, name="RPG")
        self.shooter = Genre.objects.create(igdb_id=5, name="Shooter")
        self.fantasy = Theme.objects.create(igdb_id=17, name="Fantasy")

    def game(self, name, genre=None, theme=None, **kwargs):
        game = Game.objects.create(name=name, release_date="2020-01-01", **kwargs)
        if genre:
            game.genres.add(genre)
        if theme:
            game.themes.add(theme)
        return game

    def prime(self):
        invalidate_recommendations({self.user.pk}, immediate=True, enqueue=False)
        refresh_user_recommendations(self.user.pk)

    def results(self, **params):
        self.prime()
        response = self.client.get("/api/recommendations/", params)
        self.assertEqual(response.status_code, 200)
        return response.data

    def test_similarity_uses_likes_excludes_owned_and_explains_the_anchor(self):
        favorite = self.game("Favorite RPG", self.rpg, self.fantasy)
        GamesLibrary.objects.create(user=self.user, game=favorite, rating=9)
        similar = self.game("Another RPG", self.rpg, self.fantasy)
        self.game("Popular shooter", self.shooter, rating=95, rating_count=1000)
        data = self.results()
        self.assertTrue(data["personalized"])
        self.assertEqual(data["results"][0]["id"], similar.pk)
        self.assertNotIn(favorite.pk, [item["id"] for item in data["results"]])
        self.assertIn("Favorite RPG", data["results"][0]["recommendation_reason"])
        self.assertIn("9/10", data["results"][0]["recommendation_reason"])

    def test_low_ratings_reduce_affinity_without_treating_dropped_as_dislike(self):
        liked = self.game("Liked RPG", self.rpg)
        disliked = self.game("Disliked shooter", self.shooter)
        GamesLibrary.objects.create(user=self.user, game=liked, rating=10)
        GamesLibrary.objects.create(user=self.user, game=disliked, rating=1)
        positive = self.game("Similar to liked", self.rpg, rating=80, rating_count=100)
        negative = self.game("Similar to disliked", self.shooter, rating=80, rating_count=100)
        neutral = self.game("Unknown genre", rating=80, rating_count=100)
        ids = [game["id"] for game in self.results()["results"]]
        self.assertLess(ids.index(positive.pk), ids.index(neutral.pk))
        self.assertLess(ids.index(neutral.pk), ids.index(negative.pk))
        GamesLibrary.objects.filter(user=self.user).update(rating=None, state="dropped")
        self.assertFalse(self.results()["personalized"])

    def test_completed_unrated_games_are_a_weak_positive_signal(self):
        completed = self.game("Completed", self.rpg)
        GamesLibrary.objects.create(user=self.user, game=completed, state="completed")
        match = self.game("Match", self.rpg)
        data = self.results()
        self.assertTrue(data["personalized"])
        self.assertEqual(data["results"][0]["id"], match.pk)
        self.assertIn("z Twojej biblioteki", data["results"][0]["recommendation_reason"])

    def test_status_only_similarity_has_less_weight_than_an_explicit_favorite(self):
        seed = self.game("In progress", self.rpg)
        entry = GamesLibrary.objects.create(user=self.user, game=seed, state="playing")
        match = self.game("Genre match", self.rpg)
        popular = self.game("Strong general choice", aggregated_rating=95, aggregated_rating_count=100)
        self.assertEqual(self.results()["results"][0]["id"], popular.pk)
        entry.rating = 10
        entry.save(update_fields=["rating"])
        self.assertEqual(self.results()["results"][0]["id"], match.pk)

    def test_negative_only_ratings_are_marked_personalized_when_used_for_ranking(self):
        seed = self.game("Disliked", self.shooter)
        GamesLibrary.objects.create(user=self.user, game=seed, rating=1)
        self.game("Another shooter", self.shooter, rating=80, rating_count=100)
        alternative = self.game("Alternative", self.rpg, rating=80, rating_count=100)
        data = self.results()
        self.assertTrue(data["personalized"])
        self.assertEqual(data["results"][0]["id"], alternative.pk)

    def test_selected_platforms_filter_and_do_not_duplicate_recommendations(self):
        pc = Platform.objects.create(name="PC")
        console = Platform.objects.create(name="Console")
        other_platform = Platform.objects.create(name="Other")
        UserPlatform.objects.create(user=self.user, platform=pc)
        UserPlatform.objects.create(user=self.user, platform=console)
        supported = self.game("Supported", rating=80, rating_count=100)
        unsupported = self.game("Unsupported", rating=99, rating_count=1000)
        for platform in (pc, console):
            GamePlatform.objects.create(game=supported, platform=platform)
        GamePlatform.objects.create(game=unsupported, platform=other_platform)
        self.assertEqual([item["id"] for item in self.results()["results"]], [supported.pk])

    def test_cold_start_uses_reliable_ratings_without_fabricating_personalization(self):
        reliable = self.game("Reliable", aggregated_rating=90, aggregated_rating_count=100)
        self.game("One perfect review", aggregated_rating=100, aggregated_rating_count=1)
        self.game("Unrated")
        data = self.results()
        self.assertFalse(data["personalized"])
        self.assertEqual(data["results"][0]["id"], reliable.pk)
        self.assertEqual(data["count"], 2)
        self.assertIn("IGDB", data["results"][0]["recommendation_reason"])

    def test_only_accepted_active_friends_contribute_friend_bonus(self):
        friend = User.objects.create_user(username="friend")
        pending = User.objects.create_user(username="pending")
        inactive = User.objects.create_user(username="inactive", is_active=False)
        for person, state in ((friend, "accepted"), (pending, "pending"), (inactive, "accepted")):
            Friendship.objects.create(user_low=self.user, user_high=person, requested_by=person, status=state)
        pending_game = self.game("Pending friend's pick")
        accepted_game = self.game("Accepted friend's pick")
        GamesLibrary.objects.create(user=pending, game=pending_game, rating=9)
        GamesLibrary.objects.create(user=friend, game=accepted_game, rating=9)
        data = self.results()
        self.assertEqual(data["results"][0]["id"], accepted_game.pk)
        self.assertIn("znajomego", data["results"][0]["recommendation_reason"])
        friend.is_active = False
        friend.save(update_fields=["is_active"])
        self.assertFalse(self.results()["personalized"])

    def test_list_detail_and_recommendations_expose_separate_live_rating_sources(self):
        game = self.game("Rated", aggregated_rating=88, aggregated_rating_count=12, rating=76, rating_count=100)
        reviewer = User.objects.create_user(username="reviewer")
        entry = GamesLibrary.objects.create(user=reviewer, game=game, rating=9)
        self.prime()
        for url, unpack in (
            ("/api/games/", lambda data: data["results"][0]),
            (f"/api/games/{game.pk}/", lambda data: data),
            ("/api/recommendations/", lambda data: data["results"][0]),
        ):
            response = self.client.get(url)
            self.assertEqual(response.status_code, 200)
            item = unpack(response.data)
            self.assertEqual(item["critic_rating"], 8.8)
            self.assertEqual(item["critic_rating_count"], 12)
            self.assertEqual(item["community_rating"], 9.0)
            self.assertEqual(item["community_rating_count"], 1)
            self.assertEqual(item["igdb_user_rating"], 7.6)
        self.client.force_authenticate(reviewer)
        self.assertEqual(self.client.patch(f"/api/library/{entry.pk}/", {"rating": 3}).status_code, 200)
        self.assertEqual(self.client.get(f"/api/games/{game.pk}/").data["community_rating"], 3.0)
        self.assertEqual(self.client.patch(f"/api/library/{entry.pk}/", {"rating": None}, format="json").status_code, 200)
        response = self.client.get(f"/api/games/{game.pk}/")
        self.assertIsNone(response.data["community_rating"])
        self.assertEqual(response.data["community_rating_count"], 0)

    def test_endpoint_requires_authentication_and_validates_limit(self):
        for limit in ("no", "", "0", "-1", "51", "2.5"):
            self.assertEqual(self.client.get("/api/recommendations/", {"limit": limit}).status_code, 400)
        for index in range(3):
            self.game(f"Candidate {index}", rating=80, rating_count=10)
        self.assertEqual(self.results(limit=2)["count"], 2)
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get("/api/recommendations/").status_code, 401)

    def test_no_unrated_candidates_returns_empty_instead_of_fake_scores(self):
        self.game("No votes", rating=99, rating_count=0, aggregated_rating=99, aggregated_rating_count=0)
        self.assertEqual(self.results()["results"], [])

    def test_query_count_stays_bounded_with_many_candidates(self):
        for index in range(30):
            self.game(f"Candidate {index}", self.rpg, self.fantasy, rating=80, rating_count=10)
        self.prime()
        with CaptureQueriesContext(connection) as queries:
            response = self.client.get("/api/recommendations/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["count"], 10)
        self.assertLessEqual(len(queries), 12)
