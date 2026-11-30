"""Explainable recommendations using local game metadata and library ratings."""
from collections import defaultdict
from math import isfinite, sqrt

from django.db.models import Avg, Count, Q

from games.models import Game
from games.ratings import with_game_ratings
from libraries.models import GamesLibrary
from user.models import Friendship
from user_platform.models import UserPlatform


def _features(game):
    return (
        {genre.pk for genre in game.genres.all()},
        {theme.pk for theme in game.themes.all()},
    )


def _entry_weight(entry):
    if entry.rating is not None:
        return max(-1.0, min(1.0, (entry.rating - 6) / 4))
    return {"completed": 0.2, "playing": 0.1}.get(entry.state, 0.0)


def _cosine(preferences, features):
    length = sqrt(sum(weight * weight for weight in preferences.values()))
    if not features or not length:
        return 0.0
    return sum(preferences.get(feature, 0.0) for feature in features) / (length * sqrt(len(features)))


def _affinity(preferences, features):
    weighted = [
        (weight, _cosine(vector, values))
        for weight, vector, values in zip((0.65, 0.35), preferences, features)
        if any(vector.values())
    ]
    total = sum(weight for weight, _ in weighted)
    return sum(weight * score for weight, score in weighted) / total if total else 0.0


def _quality(game):
    # Ratings are normalized before combining them. Smoothing limits the effect
    # of a single perfect vote; absent ratings never masquerade as real votes.
    sources = (
        (game.community_rating, game.community_rating_count, 10, 5, 0.5),
        (game.aggregated_rating, game.aggregated_rating_count, 100, 10, 0.3),
        (game.rating, game.rating_count, 100, 25, 0.2),
    )
    scores = []
    for rating, count, scale, prior_count, weight in sources:
        if rating is None or count <= 0 or not isfinite(rating) or not 0 <= rating <= scale:
            continue
        normalized = rating / scale
        smoothed = (count * normalized + prior_count * 0.65) / (count + prior_count)
        scores.append((weight, smoothed))
    total = sum(weight for weight, _ in scores)
    return sum(weight * score for weight, score in scores) / total if total else 0.0


def _friends_ratings(user):
    relations = Friendship.objects.filter(
        Q(user_low=user) | Q(user_high=user),
        status=Friendship.Status.ACCEPTED,
        user_low__is_active=True,
        user_high__is_active=True,
    ).values_list("user_low_id", "user_high_id")
    friend_ids = {high if low == user.pk else low for low, high in relations}
    if not friend_ids:
        return {}
    return {
        item["game_id"]: item
        for item in GamesLibrary.objects.filter(user_id__in=friend_ids, rating__gte=8)
        .values("game_id")
        .annotate(average=Avg("rating"), count=Count("id"))
    }


def _reason(game, features, anchors, friend_rating):
    best_anchor = None
    best_similarity = 0.0
    for entry, anchor_features in anchors:
        similarity = sum(
            len(left & right) / sqrt(len(left) * len(right)) if left and right else 0
            for left, right in zip(features, anchor_features)
        )
        if similarity > best_similarity:
            best_anchor, best_similarity = entry, similarity
    if best_anchor is not None:
        if best_anchor.rating is not None:
            return f"Podobne do {best_anchor.game.name} — Twoja ocena: {best_anchor.rating}/10."
        return f"Podobne do {best_anchor.game.name} z Twojej biblioteki."
    if friend_rating:
        return "Wysoko ocenione przez znajomego." if friend_rating["count"] == 1 else "Wysoko oceniane przez Twoich znajomych."
    if game.community_rating_count:
        return "Wybrane na podstawie ocen graczy Pupfisha."
    return "Wybrane na podstawie ocen w IGDB."


def recommend_games(user, limit=10):
    entries = list(
        GamesLibrary.objects.filter(user=user)
        .select_related("game")
        .prefetch_related("game__genres", "game__themes")
        .order_by("pk")
    )
    preferences = (defaultdict(float), defaultdict(float))
    anchors = []
    evidence = 0.0
    for entry in entries:
        weight = _entry_weight(entry)
        features = _features(entry.game)
        if any(features):
            evidence += abs(weight)
        for vector, values in zip(preferences, features):
            for feature in values:
                vector[feature] += weight / sqrt(len(values))
        if weight > 0 and any(features):
            anchors.append((entry, features))

    friend_ratings = _friends_ratings(user)
    personalized = any(any(vector.values()) for vector in preferences) or bool(friend_ratings)
    confidence = min(evidence, 1.0)
    candidate_query = Game.objects.filter(canonical_game__isnull=True).exclude(
        pk__in=[entry.game_id for entry in entries]
    )
    platforms = list(UserPlatform.objects.filter(user=user).values_list("platform_id", flat=True))
    if platforms:
        candidate_query = candidate_query.filter(gameplatform__platform_id__in=platforms).distinct()

    ranked = []
    # The current catalog fits in memory. Prefetching keeps query count constant
    # while scoring all candidates, including niche games with few ratings.
    for game in with_game_ratings(candidate_query).order_by("pk"):
        features = _features(game)
        affinity = confidence * _affinity(preferences, features)
        quality = _quality(game)
        friend_rating = friend_ratings.get(game.pk)
        if not quality and affinity <= 0 and not friend_rating:
            continue
        friend_score = 0.0
        if friend_rating:
            friend_score = ((friend_rating["average"] - 7) / 3) * min(friend_rating["count"] / 3, 1)
        score = 0.7 * affinity + 0.25 * quality + 0.05 * friend_score
        ranked.append((score, quality, game, features, friend_rating))

    ranked.sort(key=lambda item: (-item[0], -item[1], item[2].pk))
    return [
        (game, _reason(game, features, anchors, friend_rating))
        for _, _, game, features, friend_rating in ranked[:limit]
    ], personalized
