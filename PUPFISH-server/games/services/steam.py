from datetime import timezone
from email.utils import parsedate_to_datetime
from urllib.parse import parse_qsl, urlencode, urlsplit, urlunsplit
from xml.etree import ElementTree

import requests


STEAM_NEWS_URL = "https://store.steampowered.com/feeds/news/app/{appid}/"
STEAM_NEWS_LANGUAGE = "polish"


def fetch_game_news(steam_app_id: str, count: int = 10) -> list[dict]:
    """Return up to count localized posts available in Steam's RSS feed."""
    if not steam_app_id.isdecimal():
        raise ValueError("Steam app ID must contain only digits.")

    response = requests.get(
        STEAM_NEWS_URL.format(appid=steam_app_id),
        params={"l": STEAM_NEWS_LANGUAGE},
        timeout=10,
    )
    response.raise_for_status()

    try:
        root = ElementTree.fromstring(response.content)
    except ElementTree.ParseError as exc:
        raise ValueError("Steam returned an invalid news response.") from exc
    channel = root.find("channel") if root.tag == "rss" else None
    if channel is None:
        raise ValueError("Steam returned an invalid news response.")

    news_items = []
    for item in channel.findall("item")[:count]:
        link = item.findtext("link", "").strip()
        guid = item.findtext("guid", "").strip() or link
        article_url = urlsplit(link)
        query = dict(parse_qsl(article_url.query))
        query["l"] = STEAM_NEWS_LANGUAGE
        localized_url = urlunsplit(article_url._replace(query=urlencode(query)))
        try:
            published_at = parsedate_to_datetime(item.findtext("pubDate", ""))
        except (TypeError, ValueError, OverflowError) as exc:
            raise ValueError("Steam returned an invalid news date.") from exc
        if published_at.tzinfo is None:
            published_at = published_at.replace(tzinfo=timezone.utc)
        news_items.append({
            "gid": urlsplit(guid).path.rstrip("/").rsplit("/", 1)[-1],
            "title": item.findtext("title", ""),
            "url": localized_url,
            "is_external_url": False,
            "author": item.findtext("author", ""),
            "contents": item.findtext("description", ""),
            "feedlabel": "Steam",
            "date": int(published_at.timestamp()),
            "feedname": "steam_community_announcements",
            "feed_type": 1,
            "appid": int(steam_app_id),
        })

    return news_items
