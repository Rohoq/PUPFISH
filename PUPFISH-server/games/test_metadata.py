import os
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.test import TestCase

from libraries.models import GamesLibrary
from .models import Game, Genre, Theme
from .ratings import with_game_ratings
from .serializers import GameSerializer
from .services.igdb import fetch_games_page, sync_games


class GameRatingTests(TestCase):
    def setUp(self):
        self.game = Game.objects.create(
            name="Example", release_date="2020-01-01", rating=92,
            rating_count=100, aggregated_rating=87, aggregated_rating_count=12,
        )

    def test_rating_sources_have_separate_scales_counts_and_active_votes(self):
        User = get_user_model()
        for username, score, active in (("one", 8, True), ("two", 9, True), ("unrated", None, True), ("inactive", 1, False)):
            user = User.objects.create_user(username=username, is_active=active)
            GamesLibrary.objects.create(user=user, game=self.game, rating=score)
        game = with_game_ratings().get(pk=self.game.pk)
        data = GameSerializer(game).data
        self.assertEqual(data["critic_rating"], 8.7)
        self.assertEqual(data["critic_rating_count"], 12)
        self.assertEqual(data["community_rating"], 8.5)
        self.assertEqual(data["community_rating_count"], 2)
        self.assertEqual(data["igdb_user_rating"], 9.2)
        self.assertEqual(data["igdb_user_rating_count"], 100)
        self.assertEqual(data["rating"], 92)

    def test_no_votes_are_null_not_zero_and_unsaved_instances_are_safe(self):
        game = Game(name="New", release_date="2020-01-01", rating=95)
        data = GameSerializer(game).data
        self.assertIsNone(data["critic_rating"])
        self.assertIsNone(data["community_rating"])
        self.assertIsNone(data["igdb_user_rating"])
        self.assertEqual(data["community_rating_count"], 0)
        self.assertEqual(data["genres"], [])
        self.assertEqual(data["themes"], [])
        data = GameSerializer(with_game_ratings().get(pk=self.game.pk)).data
        self.assertIsNone(data["community_rating"])
        self.assertEqual(data["community_rating_count"], 0)

    def test_missing_critic_reviews_do_not_inherit_igdb_user_score(self):
        self.game.aggregated_rating = 0
        self.game.aggregated_rating_count = 0
        data = GameSerializer(self.game).data
        self.assertIsNone(data["critic_rating"])
        self.assertEqual(data["igdb_user_rating"], 9.2)

    def test_metadata_and_community_ratings_avoid_n_plus_one_and_join_bias(self):
        genres = [Genre.objects.create(igdb_id=number, name=f"Genre {number}") for number in (1, 2)]
        self.game.genres.set(genres)
        theme = Theme.objects.create(igdb_id=3, name="Fantasy")
        self.game.themes.add(theme)
        user = get_user_model().objects.create_user(username="reviewer")
        GamesLibrary.objects.create(user=user, game=self.game, rating=8)
        Game.objects.create(name="Another", release_date="2020-01-01")
        with self.assertNumQueries(3):
            data = GameSerializer(with_game_ratings().order_by("pk"), many=True).data
        self.assertEqual(data[0]["genres"], [
            {"id": genre.pk, "igdb_id": genre.igdb_id, "name": genre.name} for genre in genres
        ])
        self.assertEqual(data[0]["themes"][0]["name"], "Fantasy")
        self.assertEqual(data[0]["community_rating_count"], 1)
        joined = with_game_ratings(Game.objects.filter(genres__in=genres)).first()
        self.assertEqual(joined.community_rating_count, 1)
        self.assertEqual(joined.community_rating, 8)


@patch.dict(os.environ, {"CLIENT_ID": "test-client", "CLIENT_SECRET": "test-secret"})
class IgdbMetadataSyncTests(TestCase):
    def sync(self, items):
        with patch("games.services.igdb.get_twitch_token", return_value="token"), patch(
            "games.services.igdb.fetch_platforms_page", return_value=[]
        ), patch("games.services.igdb.fetch_games_page", return_value=items):
            return sync_games(pages=1, limit=100, delay=0)

    def test_existing_game_and_library_keep_local_id_through_adoption_and_rename(self):
        original = Game.objects.create(name="Original", release_date="2020-01-01")
        user = get_user_model().objects.create_user(username="player")
        entry = GamesLibrary.objects.create(user=user, game=original, rating=9)
        result = self.sync([{"id": 50, "name": "Original", "genres": [{"id": 12, "name": "Role-playing"}], "themes": [{"id": 17, "name": "Fantasy"}]}])
        self.assertEqual(result["updated"], 1)
        original.refresh_from_db()
        self.assertEqual(original.igdb_id, 50)
        self.assertEqual(original.genres.get().igdb_id, 12)
        self.assertEqual(original.themes.get().name, "Fantasy")
        self.sync([{"id": 50, "name": "Renamed", "genres": [{"id": 12, "name": "Role-playing (RPG)"}], "themes": []}])
        original.refresh_from_db()
        entry.refresh_from_db()
        self.assertEqual(original.name, "Renamed")
        self.assertEqual(entry.game_id, original.pk)
        self.assertEqual(original.genres.get().name, "Role-playing (RPG)")
        self.assertFalse(original.themes.exists())
        self.assertEqual(Game.objects.count(), 1)
        self.assertEqual(Genre.objects.count(), 1)

    def test_same_name_different_igdb_ids_are_distinct_games(self):
        self.sync([{"id": 50, "name": "Same title"}, {"id": 60, "name": "Same title"}])
        self.assertEqual(Game.objects.filter(name="Same title").count(), 2)
        self.sync([{"id": 60, "name": "New title", "rating": 80}])
        self.assertEqual(Game.objects.get(igdb_id=50).name, "Same title")
        self.assertEqual(Game.objects.get(igdb_id=60).name, "New title")

    def test_ambiguous_legacy_names_are_not_arbitrarily_adopted_or_updated(self):
        originals = [Game.objects.create(name="Ambiguous", release_date="2020-01-01") for _ in range(2)]
        self.sync([{"id": 50, "name": "Ambiguous"}])
        self.assertEqual(Game.objects.count(), 3)
        self.assertTrue(all(Game.objects.get(pk=game.pk).igdb_id is None for game in originals))
        result = self.sync([{"name": "Ambiguous", "rating": 99}])
        self.assertEqual(result["total"], 0)
        self.assertEqual(Game.objects.count(), 3)
        self.assertIsNone(Game.objects.get(igdb_id=50).rating)

    def test_missing_metadata_fields_preserve_existing_relations(self):
        self.sync([{"id": 50, "name": "Game", "genres": [{"id": 12, "name": "RPG"}]}])
        self.sync([{"id": 50, "name": "Game"}])
        self.assertEqual(Game.objects.get(igdb_id=50).genres.get().name, "RPG")

    @patch("games.services.igdb.requests.post")
    def test_request_expands_taxonomy_names(self, request):
        request.return_value.json.return_value = []
        fetch_games_page("token", "client", offset=100, limit=25)
        query = request.call_args.kwargs["data"]
        for field in ("genres.id", "genres.name", "themes.id", "themes.name"):
            self.assertIn(field, query)
