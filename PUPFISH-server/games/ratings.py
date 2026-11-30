"""Keep the two IGDB rating sources separate from Pupfish library ratings."""
import math

from django.db.models import Avg, Count, FloatField, IntegerField, OuterRef, Subquery, Value
from django.db.models.functions import Coalesce

from libraries.models import GamesLibrary
from .models import Game


def igdb_rating_out_of_ten(value, count):
    if not count or count < 1 or value is None:
        return None
    numeric = float(value)
    if not math.isfinite(numeric) or not 0 <= numeric <= 100:
        return None
    return round(numeric / 10, 1)


def with_game_ratings(queryset=None):
    """Correlated aggregates stay correct when a caller joins genres/platforms."""
    if queryset is None:
        queryset = Game.objects.all()
    votes = (
        GamesLibrary.objects.filter(
            game_id=OuterRef("pk"), user__is_active=True, rating__isnull=False
        )
        .order_by()
        .values("game_id")
        .annotate(average=Avg("rating"), vote_count=Count("pk"))
    )
    return queryset.annotate(
        community_rating=Subquery(votes.values("average")[:1], output_field=FloatField()),
        community_rating_count=Coalesce(
            Subquery(votes.values("vote_count")[:1], output_field=IntegerField()),
            Value(0),
        ),
    ).prefetch_related("genres", "themes")


def community_rating_summary(game):
    if hasattr(game, "community_rating") and hasattr(game, "community_rating_count"):
        return game.community_rating, game.community_rating_count
    if game.pk is None:
        return None, 0
    # Standalone serializer callers may pass an unannotated model instance.
    # List/detail API querysets use with_game_ratings, so this never adds an N+1.
    if not hasattr(game, "_community_rating_summary"):
        game._community_rating_summary = GamesLibrary.objects.filter(
            game=game, user__is_active=True, rating__isnull=False
        ).aggregate(average=Avg("rating"), vote_count=Count("pk"))
    summary = game._community_rating_summary
    return summary["average"], summary["vote_count"]
