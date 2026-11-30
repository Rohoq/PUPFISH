from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.db import IntegrityError, transaction
from rest_framework.test import APITestCase

from game_comment.models import GameComment
from game_platform.models import GamePlatform
from libraries.models import GamesLibrary
from platforms.models import Platform
from posts.models import Post
from .models import Game
from .services.metadata_backfill import backfill_game_metadata
from .services.recommendation_cache import invalidate_recommendations, refresh_user_recommendations


class EditionApiTests(APITestCase):
    def setUp(self):
        self.user = get_user_model().objects.create_user(username="player")
        self.client.force_authenticate(self.user)
        self.base = Game.objects.create(
            name="Red Dead Redemption 2", igdb_id=25076, release_date="2018-10-26",
            rating=90, rating_count=100, aggregated_rating=88, aggregated_rating_count=20,
            steam_app_id="1174180", cover_url="https://example.com/base.jpg",
        )
        self.edition = Game.objects.create(
            name="Red Dead Redemption 2: Ultimate Edition", igdb_id=103206,
            release_date="2018-10-26", canonical_game=self.base,
            rating=100, rating_count=500, aggregated_rating=100, aggregated_rating_count=50,
            steam_app_id="other", cover_url="https://example.com/edition.jpg",
        )

    def test_catalog_search_ranking_and_recommendations_exclude_edition_aliases(self):
        standalone = Game.objects.create(
            name="Super Smash Bros. Ultimate", release_date="2018-12-07", rating=95, rating_count=100,
        )
        GamesLibrary.objects.create(user=self.user, game=self.base, rating=9)
        GamesLibrary.objects.create(user=self.user, game=standalone, rating=8)
        for params in ({}, {"search": "Red Dead"}, {"top": "10"}):
            response = self.client.get("/api/games/", params)
            self.assertEqual(response.status_code, 200)
            ids = [item["id"] for item in response.data["results"]]
            self.assertIn(self.base.pk, ids)
            self.assertNotIn(self.edition.pk, ids)
        response = self.client.get("/api/games/", {"search": "Ultimate"})
        self.assertEqual(set(item["id"] for item in response.data["results"]), {standalone.pk, self.base.pk})
        invalidate_recommendations({self.user.pk}, immediate=True, enqueue=False)
        refresh_user_recommendations(self.user.pk)
        response = self.client.get("/api/recommendations/")
        self.assertNotIn(self.edition.pk, [item["id"] for item in response.data["results"]])

    def test_searching_an_edition_returns_the_main_game_only_once(self):
        Game.objects.create(
            name="Red Dead Redemption 2: Deluxe Edition", release_date="2018-10-26",
            canonical_game=self.base,
        )
        for term in ("Red Dead", "Ultimate Edition", "Deluxe Edition"):
            response = self.client.get("/api/games/", {"search": term})
            self.assertEqual(response.status_code, 200)
            self.assertEqual([item["id"] for item in response.data["results"]], [self.base.pk])

    def test_old_edition_detail_id_resolves_to_base_and_keeps_its_igdb_scores(self):
        response = self.client.get(f"/api/games/{self.edition.pk}/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["id"], self.base.pk)
        self.assertEqual(response.data["name"], self.base.name)
        self.assertEqual(response.data["critic_rating"], 8.8)
        self.assertEqual(response.data["critic_rating_count"], 20)
        self.assertEqual(response.data["igdb_user_rating"], 9.0)

    def test_old_edition_ids_cannot_create_a_second_library_entry(self):
        response = self.client.post("/api/library/", {"game": self.edition.pk, "rating": 9})
        self.assertEqual(response.status_code, 201)
        entry = GamesLibrary.objects.get()
        self.assertEqual(entry.game_id, self.base.pk)
        self.assertEqual(entry.rating, 9)
        for game in (self.base, self.edition):
            response = self.client.post("/api/library/", {"game": game.pk, "rating": 7})
            self.assertEqual(response.status_code, 400)
            self.assertIn("game", response.data)
        self.assertEqual(GamesLibrary.objects.count(), 1)
        library = self.client.get("/api/library/")
        self.assertEqual(library.data["results"][0]["game_name"], self.base.name)

    def test_posts_and_game_comments_accept_and_filter_by_old_edition_ids(self):
        post = self.client.post("/api/posts/", {
            "game": self.edition.pk, "title": "Example", "content": "Content",
        })
        self.assertEqual(post.status_code, 201)
        self.assertEqual(Post.objects.get().game_id, self.base.pk)
        comment = self.client.post("/api/game-comments/", {"game": self.edition.pk, "comment": "Example"})
        self.assertEqual(comment.status_code, 201)
        self.assertEqual(GameComment.objects.get().game_id, self.base.pk)
        for game in (self.base, self.edition):
            for endpoint in ("posts", "game-comments"):
                response = self.client.get(f"/api/{endpoint}/", {"game": game.pk})
                self.assertEqual(response.status_code, 200)
                self.assertEqual(response.data["count"], 1)

    @patch("games.views.fetch_game_news")
    def test_news_thumbnails_and_platforms_resolve_edition_alias(self, news):
        news.return_value = []
        response = self.client.get(f"/api/games/{self.edition.pk}/news/")
        self.assertEqual(response.status_code, 200)
        news.assert_called_once_with(self.base.steam_app_id, count=10)
        response = self.client.get(f"/api/games/{self.edition.pk}/thumbnail/", {"format": "json"})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["thumbnail_url"], self.base.cover_url)
        pc = Platform.objects.create(name="PC")
        GamePlatform.objects.create(game=self.base, platform=pc)
        response = self.client.get("/api/game-platforms/", {"game": self.edition.pk})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["count"], 1)
        self.assertEqual(response.data["results"][0]["game"], self.base.pk)

    @patch.dict("os.environ", {"CLIENT_ID": "client", "CLIENT_SECRET": "secret"})
    @patch("games.services.metadata_backfill.get_twitch_token", return_value="token")
    @patch("games.services.metadata_backfill.fetch_games_page")
    def test_backfill_cannot_overwrite_a_retained_edition_alias(self, fetch, token):
        fetch.return_value = [{"id": self.edition.igdb_id, "name": "Unrelated title", "rating": 1, "rating_count": 1}]
        result = backfill_game_metadata(pages=1, limit=100, delay=0)
        self.assertEqual(result["matched"], 0)
        self.edition.refresh_from_db()
        self.assertEqual(self.edition.canonical_game_id, self.base.pk)
        self.assertEqual(self.edition.name, "Red Dead Redemption 2: Ultimate Edition")

    def test_database_rejects_a_game_aliasing_itself(self):
        with self.assertRaises(IntegrityError), transaction.atomic():
            Game.objects.filter(pk=self.base.pk).update(canonical_game_id=self.base.pk)
