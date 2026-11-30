"""Batch-enrich the existing catalog without replacing local game identities."""
import math
import os
import time
from collections import defaultdict

from django.db import transaction

from games.models import Game, Genre, Theme
from .igdb import _positive_igdb_id, fetch_games_page, get_twitch_token


def _rating(value, default=None):
    try:
        value = float(value)
    except (TypeError, ValueError, OverflowError):
        return default
    return value if math.isfinite(value) and 0 <= value <= 100 else default


def _count(value):
    try:
        return max(int(value), 0)
    except (TypeError, ValueError, OverflowError):
        return 0


def _taxonomy_values(value):
    """Return IDs and available names; bare IDs can reuse existing taxonomy."""
    if not isinstance(value, list):
        return None
    ids, names = set(), {}
    for item in value:
        item_id = _positive_igdb_id(item.get("id") if isinstance(item, dict) else item)
        if item_id is None:
            continue
        ids.add(item_id)
        name = item.get("name") if isinstance(item, dict) else None
        if isinstance(name, str) and name.strip():
            names[item_id] = name.strip()
    return ids, names


def _replace_taxonomy(model, relation, matches):
    desired_by_game, taxonomy_names = {}, {}
    for game, item in matches:
        if relation not in item:
            continue
        values = _taxonomy_values(item[relation])
        if values is None:
            continue
        desired_by_game[game.pk] = values[0]
        taxonomy_names.update(values[1])
    if not desired_by_game:
        return 0

    if taxonomy_names:
        model.objects.bulk_create(
            [model(igdb_id=item_id, name=name) for item_id, name in taxonomy_names.items()],
            update_conflicts=True,
            unique_fields=["igdb_id"],
            update_fields=["name"],
            batch_size=500,
        )
    local_ids = dict(model.objects.values_list("igdb_id", "pk"))
    through = getattr(Game, relation).through
    related_field = "genre_id" if relation == "genres" else "theme_id"
    through.objects.filter(game_id__in=desired_by_game).delete()
    through.objects.bulk_create(
        [
            through(game_id=game_id, **{related_field: local_ids[item_id]})
            for game_id, item_ids in desired_by_game.items()
            for item_id in item_ids
            if item_id in local_ids
        ],
        batch_size=1000,
    )
    return len(taxonomy_names)


def backfill_game_metadata(pages=100, limit=100, delay=0.25, progress_callback=None):
    """Fetch first, then atomically update existing games and their metadata.

    Unknown external IDs bind only when both the complete fetched name set and
    the local catalog identify one unbound row. The function never creates Game
    rows; saved libraries, posts and comments keep their existing foreign keys.
    """
    if pages < 1 or not 1 <= limit <= 500 or delay < 0:
        raise ValueError("pages must be positive, limit 1–500 and delay non-negative.")
    client_id, client_secret = os.getenv("CLIENT_ID"), os.getenv("CLIENT_SECRET")
    if not client_id or not client_secret:
        raise ValueError("Missing CLIENT_ID or CLIENT_SECRET environment variables")
    token = get_twitch_token(client_id, client_secret)

    payloads, upstream_names = {}, defaultdict(set)
    fetched = invalid = duplicates = 0
    for page in range(pages):
        if page:
            time.sleep(delay)
        if progress_callback:
            progress_callback(page + 1, pages, page * limit)
        batch = fetch_games_page(token, client_id, offset=page * limit, limit=limit)
        fetched += len(batch)
        for item in batch:
            if not isinstance(item, dict):
                invalid += 1
                continue
            item_id, name = _positive_igdb_id(item.get("id")), item.get("name")
            if item_id is None or not isinstance(name, str) or not name.strip():
                invalid += 1
                continue
            name = name.strip()
            upstream_names[name].add(item_id)
            if item_id in payloads:
                duplicates += 1
            payloads[item_id] = {**item, "name": name}
        if len(batch) < limit:
            break

    fields = ["igdb_id", "name", "rating", "rating_count", "aggregated_rating", "aggregated_rating_count"]
    with transaction.atomic():
        catalog = list(Game.objects.select_for_update().only("pk", "canonical_game", *fields).order_by("pk"))
        known_ids = {game.igdb_id: game for game in catalog if game.igdb_id is not None}
        local_names = defaultdict(list)
        for game in catalog:
            local_names[game.name].append(game)

        matches, claimed = [], set()
        for item_id, item in payloads.items():
            game = known_ids.get(item_id)
            if game is not None and game.canonical_game_id is not None:
                continue
            if game is None:
                named_games = local_names[item["name"]]
                if len(named_games) != 1 or len(upstream_names[item["name"]]) != 1:
                    continue
                candidate = named_games[0]
                if candidate.igdb_id is not None or candidate.canonical_game_id is not None:
                    continue
                game = candidate
            if game.pk in claimed:
                continue
            claimed.add(game.pk)
            game.igdb_id, game.name = item_id, item["name"]
            if "rating" in item or "rating_count" in item:
                game.rating, game.rating_count = _rating(item.get("rating")), _count(item.get("rating_count"))
            if "aggregated_rating" in item or "aggregated_rating_count" in item:
                game.aggregated_rating = _rating(item.get("aggregated_rating"), default=0)
                game.aggregated_rating_count = _count(item.get("aggregated_rating_count"))
            matches.append((game, item))

        if matches:
            Game.objects.bulk_update([game for game, _ in matches], fields, batch_size=500)
        genres = _replace_taxonomy(Genre, "genres", matches)
        themes = _replace_taxonomy(Theme, "themes", matches)
        if matches:
            from .recommendation_cache import invalidate_all_recommendations
            invalidate_all_recommendations()

    return {
        "fetched": fetched,
        "unique": len(payloads),
        "matched": len(matches),
        "skipped": invalid + len(payloads) - len(matches),
        "duplicates": duplicates,
        "genres": genres,
        "themes": themes,
    }
