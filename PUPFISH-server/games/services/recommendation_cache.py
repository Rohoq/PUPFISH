"""Persistent snapshots, with a local API thread or optional Celery execution."""
import logging
import math
import uuid
from datetime import timedelta

from django.conf import settings
from django.contrib.auth import get_user_model
from django.db import transaction
from django.db.models import Case, F, Q, When
from django.utils import timezone

from games.models import Game, UserRecommendations
from games.ratings import with_game_ratings
from games.services.recommendations import recommend_games
from libraries.models import GamesLibrary
from user_platform.models import UserPlatform

logger = logging.getLogger(__name__)
SNAPSHOT_SIZE = 50


def _unlocked(now):
    return Q(lease_expires_at__isnull=True) | Q(lease_expires_at__lte=now)


def enqueue_recommendations(user_id):
    """A short dispatch lease avoids publishing the same job on every GET."""
    if not settings.RECOMMENDATIONS_QUEUE_ENABLED:
        return
    if settings.RECOMMENDATIONS_BACKEND == "thread":
        from .recommendation_worker import wake_worker
        wake_worker()
        return
    from games.tasks import refresh_user_recommendations

    now = timezone.now()
    queued_until = now + timedelta(seconds=60)
    query = UserRecommendations.objects.filter(user_id=user_id, user__is_active=True).filter(
        Q(generated_at__isnull=True) | ~Q(generated_revision=F("revision")) | Q(refresh_after__lte=now),
    )
    if not query.filter(Q(queued_until__isnull=True) | Q(queued_until__lte=now)).update(
        queued_until=queued_until,
    ):
        return
    refresh_after = query.values_list("refresh_after", flat=True).first()
    if refresh_after is None:
        return
    countdown = max(0, math.ceil((refresh_after - timezone.now()).total_seconds()))
    try:
        refresh_user_recommendations.apply_async(args=[user_id], countdown=countdown, retry=False)
    except Exception:
        # The saved revision is the durable job. Beat or a later GET retries it.
        query.filter(queued_until=queued_until).update(queued_until=None)
        logger.warning("Cannot queue recommendations for user %s; will retry", user_id, exc_info=True)


def invalidate_recommendations(user_ids, *, immediate=False, enqueue=True):
    user_ids = set(user_ids) - {None}
    if not user_ids:
        return
    active_ids = list(get_user_model().objects.filter(pk__in=user_ids, is_active=True).values_list("pk", flat=True))
    if not active_ids:
        return
    due = timezone.now() + timedelta(seconds=0 if immediate else settings.RECOMMENDATIONS_DEBOUNCE_SECONDS)
    UserRecommendations.objects.bulk_create(
        [UserRecommendations(user_id=user_id, refresh_after=due) for user_id in active_ids],
        ignore_conflicts=True,
    )
    UserRecommendations.objects.filter(user_id__in=active_ids).update(revision=F("revision") + 1, refresh_after=due)
    if enqueue:
        for user_id in active_ids:
            transaction.on_commit(lambda user_id=user_id: enqueue_recommendations(user_id), robust=True)


def invalidate_all_recommendations():
    UserRecommendations.objects.update(
        revision=F("revision") + 1,
        refresh_after=timezone.now() + timedelta(seconds=settings.RECOMMENDATIONS_DEBOUNCE_SECONDS),
    )
    if settings.RECOMMENDATIONS_QUEUE_ENABLED:
        transaction.on_commit(_enqueue_sweep, robust=True)


def _enqueue_sweep():
    if settings.RECOMMENDATIONS_BACKEND == "thread":
        from .recommendation_worker import wake_worker
        wake_worker()
        return
    from games.tasks import schedule_due_recommendations
    try:
        schedule_due_recommendations.apply_async(countdown=settings.RECOMMENDATIONS_DEBOUNCE_SECONDS, retry=False)
    except Exception:
        logger.warning("Cannot queue recommendation sweep; Beat will retry", exc_info=True)


def schedule_due_recommendations(limit=100):
    now = timezone.now()
    user_ids = list(
        UserRecommendations.objects.filter(user__is_active=True, refresh_after__lte=now)
        .filter(_unlocked(now))
        .filter(Q(queued_until__isnull=True) | Q(queued_until__lte=now))
        .order_by("refresh_after", "pk").values_list("user_id", flat=True)[:limit]
    )
    for user_id in user_ids:
        enqueue_recommendations(user_id)
    return len(user_ids)


def refresh_user_recommendations(user_id):
    """Compute outside transactions, then publish only an unchanged revision."""
    query = UserRecommendations.objects.filter(user_id=user_id, user__is_active=True)
    query.update(queued_until=None)
    snapshot = query.select_related("user").first()
    if snapshot is None:
        return False
    now = timezone.now()
    if snapshot.refresh_after > now:
        if snapshot.generated_revision != snapshot.revision or snapshot.generated_at is None:
            enqueue_recommendations(user_id)
        return False
    token = uuid.uuid4()
    if not query.filter(revision=snapshot.revision).filter(_unlocked(now)).update(
        lease_token=token, lease_expires_at=now + timedelta(minutes=5),
    ):
        return False
    try:
        recommendations, personalized = recommend_games(snapshot.user, limit=SNAPSHOT_SIZE)
        published = query.filter(revision=snapshot.revision, lease_token=token).update(
            items=[{"game_id": game.pk, "reason": reason} for game, reason in recommendations],
            personalized=personalized,
            generated_at=timezone.now(),
            generated_revision=snapshot.revision,
            refresh_after=timezone.now() + timedelta(seconds=settings.RECOMMENDATIONS_MAX_AGE_SECONDS),
            lease_token=None, lease_expires_at=None, queued_until=None,
        )
    except Exception:
        query.filter(lease_token=token).update(lease_token=None, lease_expires_at=None)
        raise
    if not published:
        # Another library change arrived during computation. Keep the old list.
        query.filter(lease_token=token).update(lease_token=None, lease_expires_at=None)
        enqueue_recommendations(user_id)
    return bool(published)


def cached_recommendations(user, limit):
    snapshot, _ = UserRecommendations.objects.get_or_create(user=user)
    stale = (
        snapshot.generated_at is None
        or snapshot.generated_revision != snapshot.revision
        or snapshot.refresh_after <= timezone.now()
    )
    if stale:
        transaction.on_commit(lambda: enqueue_recommendations(user.pk), robust=True)

    reasons = {item["game_id"]: item["reason"] for item in snapshot.items}
    ids = list(reasons)
    games = Game.objects.filter(pk__in=ids, canonical_game__isnull=True).exclude(
        pk__in=GamesLibrary.objects.filter(user=user).values("game_id"),
    )
    platforms = UserPlatform.objects.filter(user=user).values("platform_id")
    if ids and platforms.exists():
        games = games.filter(gameplatform__platform_id__in=platforms).distinct()
    order = Case(*[When(pk=pk, then=index) for index, pk in enumerate(ids)])
    results = [(game, reasons[game.pk]) for game in with_game_ratings(games).order_by(order)[:limit]] if ids else []
    return snapshot, results, "pending" if snapshot.generated_at is None else "refreshing" if stale else "ready"
