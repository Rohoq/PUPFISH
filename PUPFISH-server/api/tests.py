import os
import requests
from unittest.mock import patch

from django.test import TestCase

from game_platform.models import GamePlatform
from games.models import Game
from games.services.igdb import (
    fetch_platforms_page,
    sync_game_platforms,
    extract_steam_app_id,
)
from games.services.steam import STEAM_NEWS_URL, fetch_game_news
from platforms.models import Platform


class IgdbSyncTests(TestCase):
    @patch("games.services.igdb.requests.post")
    def test_fetch_platforms_page_returns_platforms(self, mock_post):
        mock_post.return_value.json.return_value = [
            {"id": 6, "name": "PC (Microsoft Windows)"},
            {"id": 48, "name": "PlayStation 4"},
        ]

        result = fetch_platforms_page("token", "client-id", offset=10, limit=25)

        self.assertEqual(len(result), 2)
        self.assertEqual(result[0]["name"], "PC (Microsoft Windows)")
        self.assertEqual(result[1]["name"], "PlayStation 4")

    @patch.dict(
        os.environ,
        {"CLIENT_ID": "client-id", "CLIENT_SECRET": "client-secret"},
        clear=False,
    )
    @patch("games.services.igdb.get_twitch_token", return_value="token")
    @patch(
        "games.services.igdb.fetch_games_page",
        return_value=[
            {"name": "Test Game", "platforms": [6, 48]},
        ],
    )
    @patch(
        "games.services.igdb.fetch_platforms_page",
        return_value=[
            {"id": 6, "name": "PC (Microsoft Windows)"},
            {"id": 48, "name": "PlayStation 4"},
        ],
    )
    def test_sync_game_platforms_creates_platform_links(
        self, mock_platforms, mock_games, mock_token
    ):
        result = sync_game_platforms(pages=1, limit=25, delay=0)

        self.assertEqual(result["total"], 1)
        self.assertEqual(Game.objects.filter(name="Test Game").count(), 1)
        self.assertEqual(
            Platform.objects.filter(name="PC (Microsoft Windows)").count(), 1
        )
        self.assertEqual(GamePlatform.objects.filter(game__name="Test Game").count(), 2)


class GameThumbnailTests(TestCase):
    def setUp(self):
        self.game = Game.objects.create(
            name="The Witcher 3",
            release_date="2015-05-19",
            cover_url="https://images.igdb.com/igdb/image/upload/t_cover_big/co1r7f.jpg",
        )
        self.game_without_cover = Game.objects.create(
            name="Cyberpunk 2077",
            release_date="2020-12-10",
        )

    @patch("games.views.requests.get")
    def test_get_thumbnail_by_pk_directly_serves_image(self, mock_requests_get):
        mock_requests_get.return_value.status_code = 200
        mock_requests_get.return_value.content = b"fake_image_bytes"
        mock_requests_get.return_value.headers = {"Content-Type": "image/jpeg"}

        response = self.client.get(f"/api/games/{self.game.pk}/thumbnail/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response["Content-Type"], "image/jpeg")
        self.assertEqual(response.content, b"fake_image_bytes")
        mock_requests_get.assert_called_once_with(self.game.cover_url, timeout=10)

    def test_get_thumbnail_format_json(self):
        response = self.client.get(f"/api/games/{self.game.pk}/thumbnail/?format=json")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["thumbnail_url"], self.game.cover_url)

    def test_get_thumbnail_redirect(self):
        response = self.client.get(
            f"/api/games/{self.game.pk}/thumbnail/?redirect=true"
        )
        self.assertEqual(response.status_code, 302)
        self.assertEqual(response.url, self.game.cover_url)

    @patch("games.views.fetch_game_metadata_from_igdb")
    @patch("games.views.requests.get")
    def test_get_thumbnail_fetches_from_igdb_if_not_cached(
        self, mock_requests_get, mock_fetch_meta
    ):
        mock_fetch_meta.return_value = {
            "cover_url": "https://images.igdb.com/igdb/image/upload/t_cover_big/cyberpunk.jpg",
            "steam_app_id": "1091500",
        }
        mock_requests_get.return_value.status_code = 200
        mock_requests_get.return_value.content = b"cyberpunk_image_bytes"
        mock_requests_get.return_value.headers = {"Content-Type": "image/jpeg"}

        response = self.client.get(
            f"/api/games/{self.game_without_cover.pk}/thumbnail/"
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.content, b"cyberpunk_image_bytes")
        mock_fetch_meta.assert_called_once_with("Cyberpunk 2077", size="cover_big")

        # Sprawdź, czy cover_url oraz steam_app_id zostały zaktualizowane w bazie
        self.game_without_cover.refresh_from_db()
        self.assertEqual(
            self.game_without_cover.cover_url,
            "https://images.igdb.com/igdb/image/upload/t_cover_big/cyberpunk.jpg",
        )
        self.assertEqual(self.game_without_cover.steam_app_id, "1091500")

    @patch("games.views.requests.get")
    def test_get_thumbnail_by_name_query(self, mock_requests_get):
        mock_requests_get.return_value.status_code = 200
        mock_requests_get.return_value.content = b"fake_image_bytes"
        mock_requests_get.return_value.headers = {"Content-Type": "image/jpeg"}

        response = self.client.get("/api/games/thumbnail/?name=The Witcher 3")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.content, b"fake_image_bytes")

    def test_get_thumbnail_missing_param_returns_400(self):
        response = self.client.get("/api/games/thumbnail/")
        self.assertEqual(response.status_code, 400)

    @patch(
        "games.views.fetch_game_metadata_from_igdb",
        return_value={"cover_url": None, "steam_app_id": None},
    )
    def test_get_thumbnail_not_found_returns_404(self, mock_fetch_meta):
        response = self.client.get(
            f"/api/games/{self.game_without_cover.pk}/thumbnail/"
        )
        self.assertEqual(response.status_code, 404)


class SteamAppIdTests(TestCase):
    def test_extract_steam_app_id_from_uid(self):
        external_games = [
            {"category": 5, "uid": "123", "url": "https://gog.com"},
            {
                "category": 1,
                "uid": "292030",
                "url": "https://store.steampowered.com/app/292030",
            },
        ]
        steam_id = extract_steam_app_id(external_games)
        self.assertEqual(steam_id, "292030")

    def test_extract_steam_app_id_from_source(self):
        external_games = [
            {
                "external_game_source": 1,
                "uid": "1091500",
                "url": "https://store.steampowered.com/app/1091500",
            },
        ]
        steam_id = extract_steam_app_id(external_games)
        self.assertEqual(steam_id, "1091500")

    def test_extract_steam_app_id_from_url_fallback(self):
        external_games = [
            {
                "category": 99,
                "uid": None,
                "url": "https://store.steampowered.com/app/730/Counter_Strike_2",
            },
        ]
        steam_id = extract_steam_app_id(external_games)
        self.assertEqual(steam_id, "730")

    def test_extract_steam_app_id_none_when_no_steam(self):
        external_games = [
            {"category": 5, "uid": "gog123", "url": "https://gog.com"},
        ]
        self.assertIsNone(extract_steam_app_id(external_games))
        self.assertIsNone(extract_steam_app_id([]))
        self.assertIsNone(extract_steam_app_id(None))

    @patch.dict(
        os.environ,
        {"CLIENT_ID": "client-id", "CLIENT_SECRET": "client-secret"},
        clear=False,
    )
    @patch("games.services.igdb.get_twitch_token", return_value="token")
    @patch(
        "games.services.igdb.fetch_games_page",
        return_value=[
            {
                "name": "Witcher Test",
                "platforms": [],
                "cover": {"image_id": "co1r7f", "url": "//images.igdb.com/co1r7f.jpg"},
                "external_games": [
                    {
                        "category": 1,
                        "uid": "292030",
                        "url": "https://store.steampowered.com/app/292030",
                    }
                ],
            },
        ],
    )
    @patch("games.services.igdb.fetch_platforms_page", return_value=[])
    def test_sync_games_saves_steam_app_id_and_cover(
        self, mock_platforms, mock_games, mock_token
    ):
        sync_game_platforms(pages=1, limit=10, delay=0)

        game = Game.objects.get(name="Witcher Test")
        self.assertEqual(game.steam_app_id, "292030")
        self.assertEqual(
            game.cover_url,
            "https://images.igdb.com/igdb/image/upload/t_cover_big/co1r7f.jpg",
        )


class GameNewsTests(TestCase):
    def setUp(self):
        self.game = Game.objects.create(
            name="Steam Game",
            release_date="2020-01-01",
            steam_app_id="12345",
        )

    @patch("games.views.fetch_game_news")
    def test_game_news_returns_steam_news_without_persisting_it(self, mock_fetch):
        mock_fetch.return_value = [{"title": "Update"}]

        response = self.client.get(f"/api/games/{self.game.pk}/news/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["news"], [{"title": "Update"}])
        mock_fetch.assert_called_once_with("12345", count=10)

    @patch("games.views.fetch_game_news")
    def test_game_news_accepts_count_query_parameter(self, mock_fetch):
        mock_fetch.return_value = []

        response = self.client.get(f"/api/games/{self.game.pk}/news/?count=25")

        self.assertEqual(response.status_code, 200)
        mock_fetch.assert_called_once_with("12345", count=25)

    @patch("games.views.fetch_game_news")
    def test_game_news_rejects_invalid_count(self, mock_fetch):
        response = self.client.get(f"/api/games/{self.game.pk}/news/?count=101")

        self.assertEqual(response.status_code, 400)
        mock_fetch.assert_not_called()

    @patch("games.views.fetch_game_news", side_effect=requests.Timeout)
    def test_game_news_reports_steam_failure(self, mock_fetch):
        response = self.client.get(f"/api/games/{self.game.pk}/news/")

        self.assertEqual(response.status_code, 502)
        mock_fetch.assert_called_once_with("12345", count=10)
        self.assertEqual(
            response.json()["detail"], "Nie udało się pobrać newsów ze Steam."
        )

    @patch("games.services.steam.requests.get")
    def test_game_news_returns_localized_rss_through_existing_endpoint(self, mock_get):
        mock_get.return_value.content = SteamNewsServiceTests.rss
        response = self.client.get(f"/api/games/{self.game.pk}/news/?count=1")
        self.assertEqual(response.status_code, 200)
        payload = response.json()
        self.assertEqual(payload["game"], self.game.name)
        self.assertEqual(payload["steam_app_id"], "12345")
        self.assertEqual(len(payload["news"]), 1)
        self.assertEqual(payload["news"][0]["title"], "Aktualizacja już dostępna!")
        self.assertEqual(payload["news"][0]["date"], 1700000000)

    @patch("games.services.steam.requests.get")
    def test_game_news_reports_invalid_rss_as_upstream_failure(self, mock_get):
        mock_get.return_value.content = b"<html />"
        response = self.client.get(f"/api/games/{self.game.pk}/news/")
        self.assertEqual(response.status_code, 502)

    def test_game_without_steam_id_has_no_news_endpoint(self):
        self.game.steam_app_id = None
        self.game.save(update_fields=["steam_app_id"])

        response = self.client.get(f"/api/games/{self.game.pk}/news/")

        self.assertEqual(response.status_code, 404)


class ScheduledGameSyncTests(TestCase):
    @patch("games.tasks.sync_games", return_value={"total": 1})
    def test_celery_task_runs_existing_igdb_sync(self, mock_sync):
        from games.tasks import sync_games_from_igdb

        self.assertEqual(sync_games_from_igdb.run(), {"total": 1})
        mock_sync.assert_called_once_with()


class SteamNewsServiceTests(TestCase):
    rss = """<?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0"><channel><title>Steam</title>
      <item>
        <title>Aktualizacja już dostępna!</title>
        <description><![CDATA[<p>Nowości &amp; poprawki błędów.</p>]]></description>
        <link>https://store.steampowered.com/news/app/12345/view/100</link>
        <guid isPermaLink="true">https://store.steampowered.com/news/app/12345/view/100</guid>
        <pubDate>Tue, 14 Nov 2023 23:13:20 +0100</pubDate>
      </item>
      <item>
        <title>Kolejne wieści</title>
        <link>https://store.steampowered.com/news/app/12345/view/99?l=english&amp;source=rss</link>
        <pubDate>Tue, 14 Nov 2023 22:13:20 +0000</pubDate>
        <author>Twórcy gry</author>
      </item>
    </channel></rss>""".encode("utf-8")

    @patch("games.services.steam.requests.get")
    def test_fetch_game_news_reads_polish_rss_in_existing_json_format(self, mock_get):
        mock_get.return_value.content = self.rss

        news = fetch_game_news("12345", count=25)

        self.assertEqual(len(news), 2)
        self.assertEqual(news[0], {
            "gid": "100",
            "title": "Aktualizacja już dostępna!",
            "url": "https://store.steampowered.com/news/app/12345/view/100?l=polish",
            "is_external_url": False,
            "author": "",
            "contents": "<p>Nowości &amp; poprawki błędów.</p>",
            "feedlabel": "Steam",
            "date": 1700000000,
            "feedname": "steam_community_announcements",
            "feed_type": 1,
            "appid": 12345,
        })
        self.assertEqual(news[1]["gid"], "99")
        self.assertEqual(news[1]["author"], "Twórcy gry")
        self.assertEqual(news[1]["contents"], "")
        self.assertEqual(news[1]["date"], 1700000000)
        self.assertEqual(news[1]["url"],
                         "https://store.steampowered.com/news/app/12345/view/99?l=polish&source=rss")
        mock_get.assert_called_once_with(
            STEAM_NEWS_URL.format(appid="12345"),
            params={"l": "polish"},
            timeout=10,
        )
        mock_get.return_value.raise_for_status.assert_called_once_with()

    @patch("games.services.steam.requests.get")
    def test_fetch_game_news_limits_items_to_requested_count(self, mock_get):
        mock_get.return_value.content = self.rss
        self.assertEqual(len(fetch_game_news("12345", count=1)), 1)

    @patch("games.services.steam.requests.get")
    def test_fetch_game_news_accepts_empty_feed(self, mock_get):
        mock_get.return_value.content = b"<rss><channel /></rss>"
        self.assertEqual(fetch_game_news("12345"), [])

    @patch("games.services.steam.requests.get")
    def test_fetch_game_news_rejects_invalid_feed(self, mock_get):
        for content in (b"not xml", b"<html />", b"<rss />",
                        self.rss.replace(b"Tue, 14 Nov 2023 23:13:20 +0100", b"invalid date")):
            with self.subTest(content=content):
                mock_get.return_value.content = content
                with self.assertRaises(ValueError):
                    fetch_game_news("12345")

    @patch("games.services.steam.requests.get")
    def test_fetch_game_news_propagates_http_errors(self, mock_get):
        mock_get.return_value.raise_for_status.side_effect = requests.HTTPError()
        with self.assertRaises(requests.HTTPError):
            fetch_game_news("12345")

    @patch("games.services.steam.requests.get")
    def test_fetch_game_news_rejects_non_numeric_app_id(self, mock_get):
        with self.assertRaises(ValueError):
            fetch_game_news("not-an-app-id")
        mock_get.assert_not_called()
