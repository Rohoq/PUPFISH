"""Consolidate source-confirmed editions while retaining recoverable history."""
import os
import time
from collections import defaultdict

from django.db import transaction
from django.utils import timezone

from game_comment.models import GameComment
from game_platform.models import GamePlatform
from games.models import Game, GameEditionMerge, Genre, Theme
from libraries.models import GamesLibrary
from posts.models import Post
from .igdb import (
    _parse_release_date, _positive_igdb_id, _save_igdb_game, _sync_game_taxonomy,
    extract_steam_app_id, fetch_games_by_ids, fetch_games_by_names, get_igdb_image_url, get_twitch_token,
)


def _parent_id(item):
    value = item.get("version_parent")
    if value is None:
        return None
    result = _positive_igdb_id(value.get("id") if isinstance(value, dict) else value)
    if result is None:
        raise ValueError(f"Invalid version_parent for IGDB game {item.get('id')}.")
    return result


def _fetch_catalog(ids, token, client_id, batch_size, delay, progress):
    payloads = {}
    requested = set()

    def fetch_batch(batch, stage, current, total):
        if requested and delay:
            time.sleep(delay)
        if progress:
            progress(stage, current, total)
        result = fetch_games_by_ids(token, client_id, batch)
        requested.update(batch)
        for item in result:
            if not isinstance(item, dict):
                raise ValueError("Invalid game payload from IGDB.")
            item_id = _positive_igdb_id(item.get("id"))
            if item_id not in batch:
                raise ValueError("IGDB returned a game outside the requested IDs.")
            payloads[item_id] = item

    batches = [ids[start:start + batch_size] for start in range(0, len(ids), batch_size)]
    for index, batch in enumerate(batches, 1):
        fetch_batch(batch, "fetch", index, len(batches))
    for depth in range(20):
        missing = sorted({
            parent for item in payloads.values()
            if (parent := _parent_id(item)) is not None and parent not in payloads
        })
        if not missing:
            return payloads
        if any(item_id in requested for item_id in missing):
            raise ValueError("IGDB omitted an edition's parent; no changes were made.")
        batches = [missing[start:start + batch_size] for start in range(0, len(missing), batch_size)]
        for index, batch in enumerate(batches, 1):
            fetch_batch(batch, "parents", index, len(batches))
    raise ValueError("Edition parent chain is too deep; no changes were made.")


def _identify_legacy_games(catalog, token, client_id, delay, progress):
    """Assign identities in memory only when both sides have a unique title."""
    local_names = defaultdict(list)
    for game in catalog:
        local_names[game.name.strip().casefold()].append(game)
    unknown = {
        game.name.strip().casefold(): game
        for game in catalog
        if game.igdb_id is None and len(local_names[game.name.strip().casefold()]) == 1
    }
    if not unknown:
        return
    remote_names = defaultdict(dict)
    names = [game.name for game in unknown.values()]
    batches = [names[start:start + 100] for start in range(0, len(names), 100)]
    for index, batch in enumerate(batches, 1):
        if delay:
            time.sleep(delay)
        if progress:
            progress("identify", index, len(batches))
        for item in fetch_games_by_names(token, client_id, batch):
            if not isinstance(item, dict) or not isinstance(item.get("name"), str):
                raise ValueError("Invalid IGDB name lookup response.")
            key = item["name"].strip().casefold()
            item_id = _positive_igdb_id(item.get("id"))
            if key in unknown and item_id is not None:
                remote_names[key][item_id] = item
    claimed = {game.igdb_id for game in catalog if game.igdb_id is not None}
    for key, matches in remote_names.items():
        if len(matches) != 1:
            continue
        item_id = next(iter(matches))
        if item_id not in claimed:
            unknown[key].igdb_id = item_id
            claimed.add(item_id)


def _remote_root(item_id, payloads):
    seen = set()
    while True:
        if item_id in seen:
            raise ValueError("IGDB edition relationship contains a cycle.")
        seen.add(item_id)
        item = payloads.get(item_id)
        if item is None:
            raise ValueError("Missing IGDB parent metadata.")
        parent = _parent_id(item)
        if parent is None:
            name = item.get("name")
            if not isinstance(name, str) or not name.strip():
                raise ValueError("The main game has no valid name.")
            return item_id
        item_id = parent


def _library_snapshot(entry):
    return {
        "id": entry.pk, "user_id": entry.user_id, "game_id": entry.game_id,
        "rating": entry.rating, "state": entry.state,
    }


def _game_snapshot(game):
    return {
        "id": game.pk, "igdb_id": game.igdb_id, "name": game.name,
        "release_date": game.release_date.isoformat(),
        "rating": game.rating, "rating_count": game.rating_count,
        "aggregated_rating": game.aggregated_rating,
        "aggregated_rating_count": game.aggregated_rating_count,
        "steam_app_id": game.steam_app_id, "cover_url": game.cover_url,
        "genre_ids": list(game.genres.values_list("pk", flat=True)),
        "theme_ids": list(game.themes.values_list("pk", flat=True)),
        "platform_ids": list(GamePlatform.objects.filter(game=game).values_list("platform_id", flat=True)),
    }


def _make_plan(catalog, payloads):
    known = {game.igdb_id: game for game in catalog if game.igdb_id is not None}
    editions = []
    for game in catalog:
        item = payloads.get(game.igdb_id)
        if item is not None and _parent_id(item) is not None:
            root_id = _remote_root(game.igdb_id, payloads)
            editions.append((game, root_id))
        elif game.canonical_game_id is not None:
            # A retained alias remains authoritative even if upstream omitted
            # it on this run; legacy clients may have added new references.
            by_pk = {item.pk: item for item in catalog}
            root, seen = game, set()
            while root.canonical_game_id is not None:
                if root.pk in seen or root.canonical_game_id not in by_pk:
                    raise ValueError("Invalid stored edition relationship.")
                seen.add(root.pk)
                root = by_pk[root.canonical_game_id]
            if root.igdb_id is None:
                raise ValueError("Stored edition parent has no IGDB identity.")
            editions.append((game, root.igdb_id))

    # Resolve every remote relationship before describing or applying changes.
    for game, root_id in editions:
        if root_id == game.igdb_id:
            raise ValueError("An edition cannot point to itself.")

    edition_ids = {game.pk for game, _ in editions}
    root_ids = {known[root].pk for _, root in editions if root in known}
    libraries = list(GamesLibrary.objects.filter(game_id__in=edition_ids | root_ids).order_by("pk"))
    by_game = defaultdict(list)
    for entry in libraries:
        by_game[entry.game_id].append(entry)
    occupied = {
        (entry.user_id, game.igdb_id)
        for game in catalog if game.pk in root_ids
        for entry in by_game[game.pk]
    }
    plan = []
    for edition, root_id in editions:
        root = known.get(root_id)
        payload = payloads.get(root_id)
        if root is None and payload is None:
            raise ValueError("A main game is unavailable locally and in IGDB.")
        moved = conflicts = 0
        for entry in by_game[edition.pk]:
            key = (entry.user_id, root_id)
            if key in occupied:
                conflicts += 1
            else:
                moved += 1
                occupied.add(key)
        plan.append({
            "edition_id": edition.pk, "edition_name": edition.name,
            "edition_igdb_id": edition.igdb_id,
            "canonical_igdb_id": root_id,
            "canonical_id": root.pk if root else None,
            "canonical_name": root.name if root else payload["name"].strip(),
            "library_moved": moved, "library_conflicts": conflicts,
            "posts_moved": Post.objects.filter(game=edition).count(),
            "comments_moved": GameComment.objects.filter(game=edition).count(),
        })
    return plan


def _create_parent(item, taxonomy_cache):
    name = item["name"].strip()
    game, created = _save_igdb_game(item, name, {
        "release_date": _parse_release_date(item.get("first_release_date")),
        "rating": item.get("rating"), "rating_count": item.get("rating_count", 0) or 0,
        "aggregated_rating": item.get("aggregated_rating", 0) or 0,
        "aggregated_rating_count": item.get("aggregated_rating_count", 0) or 0,
        # Expanded cover data can be handled without another network call.
        "cover_url": get_igdb_image_url(item.get("cover")),
        "steam_app_id": extract_steam_app_id(item.get("external_games")),
    })
    if game is None:
        raise ValueError("Cannot safely adopt the main game.")
    for relation, model in (("genres", Genre), ("themes", Theme)):
        if relation in item:
            _sync_game_taxonomy(game, relation, model, item[relation], taxonomy_cache)
    return game, created


def _merge_one(edition, root):
    entries = list(GamesLibrary.objects.select_for_update().filter(game=edition).order_by("pk"))
    owners = [entry.user_id for entry in entries]
    canonical_entries = {
        entry.user_id: entry
        for entry in GamesLibrary.objects.select_for_update().filter(game=root, user_id__in=owners)
    }
    post_ids = list(Post.objects.select_for_update().filter(game=edition).values_list("pk", flat=True))
    comment_ids = list(GameComment.objects.select_for_update().filter(game=edition).values_list("pk", flat=True))
    actions = []
    for entry in entries:
        existing = canonical_entries.get(entry.user_id)
        actions.append({
            "edition_entry": _library_snapshot(entry),
            "canonical_entry_before": _library_snapshot(existing) if existing else None,
            "canonical_entry_id": existing.pk if existing else entry.pk,
            "action": "conflict" if existing else "moved",
        })
    changed = edition.canonical_game_id != root.pk
    audit = GameEditionMerge.objects.select_for_update().filter(edition=edition).first()
    if changed or actions or post_ids or comment_ids or audit is None:
        snapshot = audit.snapshot if audit else {"version": 1, "edition": _game_snapshot(edition), "events": []}
        snapshot.setdefault("events", []).append({
            "merged_at": timezone.now().isoformat(), "canonical_game_id": root.pk,
            "libraries": actions, "post_ids": post_ids, "comment_ids": comment_ids,
        })
        if audit is None:
            audit = GameEditionMerge(edition=edition, canonical_game=root, snapshot=snapshot)
        else:
            audit.canonical_game, audit.snapshot = root, snapshot
        # Persist the complete originals before replacing/deleting any library
        # row. The enclosing transaction also protects against partial merges.
        audit.save()

    moved = conflicts = 0
    for entry in entries:
        existing = canonical_entries.get(entry.user_id)
        if existing is None:
            entry.game = root
            entry.save(update_fields=["game"])
            canonical_entries[entry.user_id] = entry
            moved += 1
        else:
            if existing.rating is None and entry.rating is not None:
                existing.rating = entry.rating
                existing.save(update_fields=["rating"])
            entry.delete()
            conflicts += 1
    Post.objects.filter(pk__in=post_ids).update(game=root)
    GameComment.objects.filter(pk__in=comment_ids).update(game=root)
    root.genres.add(*edition.genres.values_list("pk", flat=True))
    root.themes.add(*edition.themes.values_list("pk", flat=True))
    GamePlatform.objects.bulk_create([
        GamePlatform(game=root, platform_id=platform_id)
        for platform_id in GamePlatform.objects.filter(game=edition).values_list("platform_id", flat=True)
    ], ignore_conflicts=True)
    if changed:
        edition.canonical_game = root
        edition.save(update_fields=["canonical_game"])
    return {"library_moved": moved, "library_conflicts": conflicts,
            "posts_moved": len(post_ids), "comments_moved": len(comment_ids)}


def deduplicate_game_editions(apply=False, batch_size=500, progress_callback=None, delay=0.25):
    """Return a dry-run plan, or apply it with originals saved in merge audits."""
    if not 1 <= batch_size <= 500 or delay < 0:
        raise ValueError("batch_size must be 1–500 and delay non-negative.")
    catalog = list(Game.objects.order_by("pk"))
    if catalog:
        client_id, secret = os.getenv("CLIENT_ID"), os.getenv("CLIENT_SECRET")
        if not client_id or not secret:
            raise ValueError("Missing CLIENT_ID or CLIENT_SECRET environment variables")
        token = get_twitch_token(client_id, secret)
        _identify_legacy_games(catalog, token, client_id, delay, progress_callback)
        if delay:
            time.sleep(delay)
        ids = sorted({game.igdb_id for game in catalog if game.igdb_id is not None})
        payloads = _fetch_catalog(ids, token, client_id, batch_size, delay, progress_callback)
    else:
        payloads = {}
    plan = _make_plan(catalog, payloads)
    summary = {key: sum(item[key] for item in plan) for key in (
        "library_moved", "library_conflicts", "posts_moved", "comments_moved",
    )}
    summary.update(aliases=len(plan), canonical_created=len({
        item["canonical_igdb_id"] for item in plan if item["canonical_id"] is None
    }))
    if apply and plan:
        with transaction.atomic():
            locked = {game.pk: game for game in Game.objects.select_for_update().order_by("pk")}
            by_external = {game.igdb_id: game for game in locked.values() if game.igdb_id is not None}
            created = 0
            taxonomy_cache = {}
            for item in plan:
                external_id = item["canonical_igdb_id"]
                if external_id not in by_external:
                    root, was_created = _create_parent(payloads[external_id], taxonomy_cache)
                    by_external[external_id] = root
                    created += int(was_created)
            for index, item in enumerate(plan, 1):
                if progress_callback:
                    progress_callback("apply", index, len(plan))
                edition, root = locked[item["edition_id"]], by_external[item["canonical_igdb_id"]]
                item.update(canonical_id=root.pk, canonical_name=root.name)
                item.update(_merge_one(edition, root))
                if edition.igdb_id is None and item["edition_igdb_id"] is not None:
                    edition.igdb_id = item["edition_igdb_id"]
                    edition.save(update_fields=["igdb_id"])
            summary = {key: sum(item[key] for item in plan) for key in (
                "library_moved", "library_conflicts", "posts_moved", "comments_moved",
            )}
            summary.update(aliases=len(plan), canonical_created=created)
            from .recommendation_cache import invalidate_all_recommendations
            invalidate_all_recommendations()
    return {"apply": apply, "plan": plan, "summary": summary}
