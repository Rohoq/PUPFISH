from django.db.models import Count, Q

from libraries.models import GamesLibrary
from posts.models import Post
from post_comment.models import PostComment
from user.models import Friendship

from .definitions import ACHIEVEMENTS
from .models import UserAchievement


def get_user_metrics(user_id):
    library = GamesLibrary.objects.filter(
        user_id=user_id
    ).aggregate(
        games=Count("id"),
        completed=Count(
            "id", filter=Q(state="completed")
        ),
        ratings=Count(
            "id", filter=Q(rating__isnull=False)
        ),
        favorites=Count(
            "id", filter=Q(is_favorite=True)
        ),
    )

    return {
        **library,

        "posts": Post.objects.filter(
            user_id=user_id
        ).count(),

        "comments": PostComment.objects.filter(
            user_id=user_id
        ).count(),

        "friends": Friendship.objects.filter(
            Q(user_low_id=user_id) |
            Q(user_high_id=user_id),
            status=Friendship.Status.ACCEPTED,
            user_low__is_active=True,
            user_high__is_active=True,
        ).count(),
    }


def unlock_achievements(user_id, metrics=None):
    if metrics is None:
        metrics = get_user_metrics(user_id)

    unlocked_keys = set(
        UserAchievement.objects.filter(
            user_id=user_id
        ).values_list("achievement_key", flat=True)
    )

    for achievement in ACHIEVEMENTS:
        key = achievement["key"]
        progress = metrics[achievement["metric"]]

        if key not in unlocked_keys:
            if progress >= achievement["target"]:
                UserAchievement.objects.get_or_create(
                    user_id=user_id,
                    achievement_key=key,
                )

                unlocked_keys.add(key)


def get_achievements(user_id):
    metrics = get_user_metrics(user_id)

    unlock_achievements(user_id, metrics)

    unlocked = {
        achievement.achievement_key: achievement.unlocked_at
        for achievement in UserAchievement.objects.filter(
            user_id=user_id
        )
    }

    result = []

    for achievement in ACHIEVEMENTS:
        key = achievement["key"]
        target = achievement["target"]
        is_unlocked = key in unlocked

        progress = min(
            metrics[achievement["metric"]],
            target,
        )

        if is_unlocked:
            progress = target

        result.append({
            **achievement,
            "progress": progress,
            "unlocked": is_unlocked,
            "unlocked_at": unlocked.get(key),
        })

    return result