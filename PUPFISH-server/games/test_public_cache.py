from unittest.mock import patch

import requests
from django.core.cache import cache
from django.test import TestCase, override_settings

from .models import Game


@override_settings(CACHES={"default": {
    "BACKEND": "django.core.cache.backends.locmem.LocMemCache", "LOCATION": "public-cache-tests",
}})
class PublicCacheTests(TestCase):
    def setUp(self):
        cache.clear()
        self.addCleanup(cache.clear)
        self.game = Game.objects.create(name="Cached game", release_date="2020-01-01", steam_app_id="123")

    @patch("games.views.fetch_game_news", return_value=[{"title": "Update"}])
    def test_news_cache_separates_counts_and_expires(self, fetch):
        url = f"/api/games/{self.game.pk}/news/"
        self.assertEqual(self.client.get(url).json()["news"], [{"title": "Update"}])
        self.client.get(url)
        self.assertEqual(fetch.call_count, 1)
        self.client.get(url, {"count": 25})
        self.assertEqual(fetch.call_count, 2)
        with patch("django.core.cache.backends.locmem.time.time", return_value=10**11):
            self.client.get(url)
        self.assertEqual(fetch.call_count, 3)

    @patch("games.views.fetch_game_news", return_value=[{"title": "Aktualizacja"}])
    def test_polish_rss_does_not_reuse_legacy_api_cache(self, fetch):
        cache.set(f"steam-news:{self.game.steam_app_id}:10", [{"title": "Update"}])
        url = f"/api/games/{self.game.pk}/news/"
        self.assertEqual(self.client.get(url).json()["news"], [{"title": "Aktualizacja"}])
        self.client.get(url)
        fetch.assert_called_once_with(self.game.steam_app_id, count=10)

    @patch("games.views.fetch_game_news", side_effect=[requests.Timeout(), []])
    def test_upstream_errors_are_not_cached(self, fetch):
        url = f"/api/games/{self.game.pk}/news/"
        self.assertEqual(self.client.get(url).status_code, 502)
        self.assertEqual(self.client.get(url).status_code, 200)
        self.client.get(url)
        self.assertEqual(fetch.call_count, 2)

    @patch("games.views.fetch_game_metadata_from_igdb", return_value={"cover_url": None, "steam_app_id": None})
    def test_missing_metadata_is_cached_briefly(self, fetch):
        url = f"/api/games/{self.game.pk}/thumbnail/"
        self.assertEqual(self.client.get(url).status_code, 404)
        self.assertEqual(self.client.get(url).status_code, 404)
        self.assertEqual(fetch.call_count, 1)
        with patch("django.core.cache.backends.locmem.time.time", return_value=10**11):
            self.client.get(url)
        self.assertEqual(fetch.call_count, 2)

    @patch("games.views.requests.get")
    @patch("games.views.fetch_game_metadata_from_igdb", return_value={"cover_url": None, "steam_app_id": None})
    def test_image_and_missing_steam_metadata_are_reused(self, metadata, fetch):
        self.game.cover_url = "https://images.igdb.com/cover.jpg"
        self.game.steam_app_id = None
        self.game.save()
        fetch.return_value.status_code = 200
        fetch.return_value.content = b"cover image"
        fetch.return_value.headers = {"Content-Type": "image/jpeg"}
        url = f"/api/games/{self.game.pk}/thumbnail/"
        self.assertEqual(self.client.get(url).content, b"cover image")
        self.assertEqual(self.client.get(url).content, b"cover image")
        self.assertEqual(fetch.call_count, 1)
        self.assertEqual(metadata.call_count, 1)
        self.assertEqual(self.client.get(url, {"redirect": "true"}).status_code, 302)
        self.assertEqual(self.client.get(url, {"format": "json"}).json()["thumbnail_url"], self.game.cover_url)
