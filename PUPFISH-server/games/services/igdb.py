import json
import os
import re
import time
from datetime import datetime, timezone

import requests
from django.db import IntegrityError, transaction

from game_platform.models import GamePlatform
from games.models import Game, Genre, Theme
from platforms.models import Platform

_CACHED_TOKEN: dict[str, tuple[str, float]] = {}


def get_twitch_token(client_id: str, client_secret: str, use_cache: bool = True) -> str:
    cache_key = f"{client_id}:{client_secret}"
    now = time.time()
    if use_cache and cache_key in _CACHED_TOKEN:
        token, expires_at = _CACHED_TOKEN[cache_key]
        if now < expires_at - 60:
            return token

    response = requests.post(
        "https://id.twitch.tv/oauth2/token",
        data={
            "client_id": client_id,
            "client_secret": client_secret,
            "grant_type": "client_credentials",
        },
        timeout=15,
    )
    data = response.json()
    if "access_token" not in data:
        raise RuntimeError(f"Twitch auth failed: {data}")

    token = data["access_token"]
    expires_in = data.get("expires_in", 3600)
    _CACHED_TOKEN[cache_key] = (token, now + float(expires_in))
    return token


def fetch_cover_by_id(token: str, client_id: str, cover_id: int) -> dict | None:
    url = "https://api.igdb.com/v4/covers"
    headers = {
        "Client-ID": client_id,
        "Authorization": f"Bearer {token}",
    }
    body = f"fields id, image_id, url; where id = {cover_id}; limit 1;"
    try:
        response = requests.post(url, headers=headers, data=body, timeout=10)
        data = response.json()
        if isinstance(data, list) and len(data) > 0:
            return data[0]
    except Exception:
        pass
    return None


def get_igdb_image_url(
    cover: dict | int | None,
    token: str | None = None,
    client_id: str | None = None,
    size: str = "cover_big",
) -> str | None:
    if not cover:
        return None

    if isinstance(cover, int):
        if not token or not client_id:
            return None
        cover = fetch_cover_by_id(token, client_id, cover)
        if not cover:
            return None

    if isinstance(cover, dict):
        image_id = cover.get("image_id")
        if image_id:
            return f"https://images.igdb.com/igdb/image/upload/t_{size}/{image_id}.jpg"
        url = cover.get("url")
        if url:
            if url.startswith("//"):
                url = f"https:{url}"
            if "/t_thumb/" in url and size != "thumb":
                url = url.replace("/t_thumb/", f"/t_{size}/")
            return url

    return None


def extract_steam_app_id(external_games: list[dict] | None) -> str | None:
    if not external_games or not isinstance(external_games, list):
        return None

    for ext in external_games:
        if not isinstance(ext, dict):
            continue

        url = ext.get("url") or ""
        uid = ext.get("uid")
        category = ext.get("category")
        source = ext.get("external_game_source")

        # Steam source or category is 1 in IGDB, or check url
        if category == 1 or source == 1 or "steampowered.com/app/" in url:
            if uid and str(uid).isdigit():
                return str(uid).strip()
            match = re.search(r"store\.steampowered\.com/app/(\d+)", url)
            if match:
                return match.group(1)

    return None


def fetch_game_metadata_from_igdb(
    game_name: str, size: str = "cover_big"
) -> dict[str, str | None]:
    client_id = os.getenv("CLIENT_ID")
    client_secret = os.getenv("CLIENT_SECRET")
    if not client_id or not client_secret:
        return {"cover_url": None, "steam_app_id": None}

    try:
        token = get_twitch_token(client_id, client_secret)
    except Exception:
        return {"cover_url": None, "steam_app_id": None}

    url = "https://api.igdb.com/v4/games"
    headers = {
        "Client-ID": client_id,
        "Authorization": f"Bearer {token}",
    }

    fields = (
        "id, name, cover.image_id, cover.url, "
        "external_games.category, external_games.external_game_source, "
        "external_games.uid, external_games.url"
    )

    safe_name = game_name.replace('"', '\\"')

    def _pick_best_match(items: list[dict]) -> dict | None:
        if not items:
            return None
        for it in items:
            if it.get("name", "").strip().lower() == game_name.strip().lower():
                return it
        return items[0]

    # 1. Search with game_type = 0 (primary base games)
    body_main = f'search "{safe_name}"; where game_type = 0 & version_parent = null; fields {fields}; limit 5;'
    try:
        response = requests.post(url, headers=headers, data=body_main, timeout=10)
        data = response.json()
        if isinstance(data, list) and len(data) > 0:
            item = _pick_best_match(data)
            if item:
                cover_url = get_igdb_image_url(
                    item.get("cover"), token=token, client_id=client_id, size=size
                )
                steam_app_id = extract_steam_app_id(item.get("external_games"))
                if cover_url or steam_app_id:
                    return {"cover_url": cover_url, "steam_app_id": steam_app_id}
    except Exception:
        pass

    # 2. Search without game_type constraint
    body = f'search "{safe_name}"; where version_parent = null; fields {fields}; limit 5;'
    try:
        response = requests.post(url, headers=headers, data=body, timeout=10)
        data = response.json()
        if isinstance(data, list) and len(data) > 0:
            item = _pick_best_match(data)
            if item:
                cover_url = get_igdb_image_url(
                    item.get("cover"), token=token, client_id=client_id, size=size
                )
                steam_app_id = extract_steam_app_id(item.get("external_games"))
                if cover_url or steam_app_id:
                    return {"cover_url": cover_url, "steam_app_id": steam_app_id}
    except Exception:
        pass

    # 3. Fallback: exact match in where clause
    body_fallback = f'where name = "{safe_name}" & version_parent = null; fields {fields}; limit 1;'
    try:
        response = requests.post(url, headers=headers, data=body_fallback, timeout=10)
        data = response.json()
        if isinstance(data, list) and len(data) > 0:
            item = data[0]
            cover_url = get_igdb_image_url(
                item.get("cover"), token=token, client_id=client_id, size=size
            )
            steam_app_id = extract_steam_app_id(item.get("external_games"))
            return {"cover_url": cover_url, "steam_app_id": steam_app_id}
    except Exception:
        pass

    return {"cover_url": None, "steam_app_id": None}


def fetch_game_cover_from_igdb(game_name: str, size: str = "cover_big") -> str | None:
    metadata = fetch_game_metadata_from_igdb(game_name, size=size)
    return metadata.get("cover_url")


def fetch_games_page(
    token: str, client_id: str, offset: int = 0, limit: int = 100
) -> list[dict]:
    url = "https://api.igdb.com/v4/games"
    headers = {
        "Client-ID": client_id,
        "Authorization": f"Bearer {token}",
    }
    body = f"""
    fields
        id,
        name,
        version_parent,
        version_title,
        first_release_date,
        rating,
        rating_count,
        aggregated_rating,
        aggregated_rating_count,
        genres.id,
        genres.name,
        themes.id,
        themes.name,
        platforms,
        cover.image_id,
        cover.url,
        external_games.category,
        external_games.external_game_source,
        external_games.uid,
        external_games.url;
    where game_type = 0 & version_parent = null;
    sort rating_count desc;
    limit {limit};
    offset {offset};
    """

    response = requests.post(url, headers=headers, data=body, timeout=20)
    response.raise_for_status()
    data = response.json()

    if isinstance(data, dict) and data.get("message"):
        raise RuntimeError(f"IGDB error: {data}")

    if not isinstance(data, list):
        raise RuntimeError("Unexpected response from IGDB games API")
    return data


def fetch_games_by_ids(token: str, client_id: str, ids) -> list[dict]:
    """Read edition relationships too, without the catalog import filters."""
    requested_ids = list(ids)
    normalized = [_positive_igdb_id(value) for value in requested_ids]
    if any(value is None for value in normalized):
        raise ValueError("IGDB game IDs must be positive integers")
    unique_ids = sorted(set(normalized))
    if len(unique_ids) > 500:
        raise ValueError("At most 500 IGDB game IDs may be fetched at once")
    if not unique_ids:
        return []
    id_list = ",".join(str(value) for value in unique_ids)
    body = f"""
    fields
        id, name, version_parent, version_title, game_type,
        first_release_date, rating, rating_count,
        aggregated_rating, aggregated_rating_count,
        genres.id, genres.name, themes.id, themes.name,
        platforms, cover.image_id, cover.url,
        external_games.category, external_games.external_game_source,
        external_games.uid, external_games.url;
    where id = ({id_list});
    limit {len(unique_ids)};
    """
    response = requests.post(
        "https://api.igdb.com/v4/games",
        headers={"Client-ID": client_id, "Authorization": f"Bearer {token}"},
        data=body,
        timeout=20,
    )
    response.raise_for_status()
    data = response.json()
    if not isinstance(data, list):
        raise RuntimeError("Unexpected response from IGDB games API")
    return data


def fetch_games_by_names(token: str, client_id: str, names) -> list[dict]:
    """Identify legacy rows without guessing which edition a title describes."""
    requested = list(names)
    if any(not isinstance(name, str) or not name.strip() for name in requested):
        raise ValueError("Game names must be non-empty strings")
    requested = sorted({name.strip() for name in requested})
    if len(requested) > 100:
        raise ValueError("At most 100 game names may be fetched at once")
    if not requested:
        return []
    conditions = " | ".join(f"name ~ {json.dumps(name, ensure_ascii=False)}" for name in requested)
    result = []
    for page in range(20):
        if page:
            time.sleep(0.25)
        response = requests.post(
            "https://api.igdb.com/v4/games",
            headers={"Client-ID": client_id, "Authorization": f"Bearer {token}"},
            data=f"fields id, name; where ({conditions}); sort id asc; limit 500; offset {page * 500};",
            timeout=20,
        )
        response.raise_for_status()
        data = response.json()
        if not isinstance(data, list):
            raise RuntimeError("Unexpected response from IGDB game name lookup")
        result.extend(data)
        if len(data) < 500:
            return result
    raise RuntimeError("IGDB name lookup is too ambiguous; no identities were assigned")


def fetch_platforms_page(
    token: str, client_id: str, offset: int = 0, limit: int = 100
) -> list[dict]:
    url = "https://api.igdb.com/v4/platforms"
    headers = {
        "Client-ID": client_id,
        "Authorization": f"Bearer {token}",
    }
    body = f"""
    fields
        id,
        name,
        slug,
        abbreviation,
        category;
    limit {limit};
    offset {offset};
    """

    response = requests.post(url, headers=headers, data=body, timeout=20)
    response.raise_for_status()
    data = response.json()

    if isinstance(data, dict) and data.get("message"):
        raise RuntimeError(f"IGDB platform error: {data}")

    if not isinstance(data, list):
        raise RuntimeError("Unexpected response from IGDB platforms API")
    return data


def _parse_release_date(ts):
    if not ts:
        return datetime(1970, 1, 1).date()
    try:
        return datetime.fromtimestamp(ts, tz=timezone.utc).date()
    except (ValueError, OSError, OverflowError):
        return datetime(1970, 1, 1).date()


def _platform_lookup_from_igdb(platforms: list[dict]) -> dict[int, str]:
    lookup: dict[int, str] = {}
    for platform in platforms:
        platform_id = platform.get("id")
        name = platform.get("name")
        if platform_id is None or not name:
            continue
        lookup[int(platform_id)] = name.strip()
    return lookup


def _link_game_platforms(
    game_obj: Game,
    platform_ids: list[int | str] | None,
    platform_lookup: dict[int, str],
) -> int:
    if not platform_ids:
        return 0

    linked = 0
    for platform_id in platform_ids:
        try:
            platform_key = int(platform_id)
        except (TypeError, ValueError):
            continue

        platform_name = platform_lookup.get(platform_key)
        if not platform_name:
            continue

        platform_obj, _ = Platform.objects.get_or_create(name=platform_name)
        _, created = GamePlatform.objects.get_or_create(
            game=game_obj, platform=platform_obj
        )
        if created:
            linked += 1

    return linked


def _positive_igdb_id(value):
    if isinstance(value, bool) or isinstance(value, float) and not value.is_integer():
        return None
    try:
        number = int(value)
    except (TypeError, ValueError, OverflowError):
        return None
    return number if number > 0 else None


def _is_igdb_edition(item):
    parent = item.get("version_parent")
    if isinstance(parent, dict):
        parent = parent.get("id")
    return _positive_igdb_id(parent) is not None


def _save_igdb_game(item, name, defaults):
    """Adopt a single legacy row once, then identify imports by their IGDB ID."""
    if _is_igdb_edition(item):
        return None, False
    igdb_id = _positive_igdb_id(item.get("id"))
    try:
        with transaction.atomic():
            game = None
            if igdb_id is not None:
                game = Game.objects.select_for_update().filter(igdb_id=igdb_id).first()
            if game is None:
                matches = list(Game.objects.select_for_update().filter(name=name).order_by("pk")[:2])
                if len(matches) == 1 and (igdb_id is None or matches[0].igdb_id is None):
                    game = matches[0]
                elif igdb_id is None and len(matches) > 1:
                    # A legacy payload without an ID cannot disambiguate names.
                    return None, False
            if game is None:
                return Game.objects.create(igdb_id=igdb_id, name=name, **defaults), True
            if getattr(game, "canonical_game_id", None) is not None:
                # An already merged edition remains an alias even if an upstream
                # payload omits its relationship or an older response is cached.
                return None, False
            for field, value in defaults.items():
                setattr(game, field, value)
            game.name = name
            if igdb_id is not None:
                game.igdb_id = igdb_id
            game.save()
            return game, False
    except IntegrityError:
        # Another sync may have inserted this exact external ID concurrently.
        if igdb_id is None or not Game.objects.filter(igdb_id=igdb_id).exists():
            raise
        game = Game.objects.get(igdb_id=igdb_id)
        if getattr(game, "canonical_game_id", None) is not None:
            return None, False
        return Game.objects.update_or_create(igdb_id=igdb_id, defaults={"name": name, **defaults})


def _sync_game_taxonomy(game, field, model, values, cache):
    if not isinstance(values, list):
        return
    related = []
    for item in values:
        taxonomy_id = _positive_igdb_id(item.get("id") if isinstance(item, dict) else item)
        if taxonomy_id is None:
            continue
        name = item.get("name") if isinstance(item, dict) else None
        name = name.strip() if isinstance(name, str) else ""
        key = (field, taxonomy_id)
        cached = cache.get(key)
        if cached is not None and (not name or cached.name == name):
            obj = cached
        elif name:
            obj, _ = model.objects.update_or_create(igdb_id=taxonomy_id, defaults={"name": name})
            cache[key] = obj
        else:
            obj = model.objects.filter(igdb_id=taxonomy_id).first()
            if obj is not None:
                cache[key] = obj
        if obj is not None:
            related.append(obj)
    getattr(game, field).set(related)


def sync_games(
    pages: int = 100, limit: int = 100, delay: float = 0.25, progress_callback=None
) -> dict:
    client_id = os.getenv("CLIENT_ID")
    client_secret = os.getenv("CLIENT_SECRET")

    if not client_id or not client_secret:
        raise ValueError("Missing CLIENT_ID or CLIENT_SECRET environment variables")

    token = get_twitch_token(client_id, client_secret)
    platform_lookup: dict[int, str] = {}
    platform_offset = 0

    for page in range(pages):
        if progress_callback:
            progress_callback(page + 1, pages, platform_offset)

        platform_batch = fetch_platforms_page(
            token, client_id, offset=platform_offset, limit=limit
        )
        if not platform_batch:
            break
        platform_lookup.update(_platform_lookup_from_igdb(platform_batch))
        platform_offset += limit
        time.sleep(delay)

    created = 0
    updated = 0
    total = 0
    offset = 0
    taxonomy_cache = {}

    for page in range(pages):
        if progress_callback:
            progress_callback(page + 1, pages, offset)

        games_batch = fetch_games_page(token, client_id, offset=offset, limit=limit)
        if not games_batch:
            break

        for item in games_batch:
            if not isinstance(item, dict) or _is_igdb_edition(item):
                continue
            name = item.get("name")
            if not isinstance(name, str) or not name.strip():
                continue
            name = name.strip()

            cover_data = item.get("cover")
            cover_url = (
                get_igdb_image_url(cover_data, token=token, client_id=client_id)
                if cover_data
                else None
            )
            steam_app_id = extract_steam_app_id(item.get("external_games"))

            game_obj, was_created = _save_igdb_game(
                item,
                name,
                {
                    "release_date": _parse_release_date(item.get("first_release_date")),
                    "rating": item.get("rating"),
                    "rating_count": item.get("rating_count", 0) or 0,
                    "aggregated_rating": item.get("aggregated_rating", 0) or 0,
                    "aggregated_rating_count": item.get("aggregated_rating_count", 0)
                    or 0,
                    "cover_url": cover_url,
                    "steam_app_id": steam_app_id,
                },
            )
            if game_obj is None:
                continue

            if "genres" in item:
                _sync_game_taxonomy(game_obj, "genres", Genre, item["genres"], taxonomy_cache)
            if "themes" in item:
                _sync_game_taxonomy(game_obj, "themes", Theme, item["themes"], taxonomy_cache)

            if was_created:
                created += 1
            else:
                updated += 1
            total += 1

            _link_game_platforms(game_obj, item.get("platforms"), platform_lookup)

        offset += limit
        time.sleep(delay)

    if total:
        from .recommendation_cache import invalidate_all_recommendations
        invalidate_all_recommendations()
    return {
        "total": total,
        "created": created,
        "updated": updated,
        "platforms": len(platform_lookup),
    }


def sync_game_platforms(
    pages: int = 10, limit: int = 100, delay: float = 0.25, progress_callback=None
) -> dict:
    """Sync game platforms using sync_games with a default of 10 pages."""
    return sync_games(
        pages=pages, limit=limit, delay=delay, progress_callback=progress_callback
    )
