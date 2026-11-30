from django.conf import settings
from django.db import models
from django.utils import timezone


class Genre(models.Model):
    igdb_id = models.PositiveIntegerField(unique=True)
    name = models.CharField(max_length=255)

    def __str__(self):
        return self.name


class Theme(models.Model):
    igdb_id = models.PositiveIntegerField(unique=True)
    name = models.CharField(max_length=255)

    def __str__(self):
        return self.name


class Game(models.Model):
    canonical_game = models.ForeignKey(
        "self", null=True, blank=True, on_delete=models.PROTECT,
        related_name="edition_aliases",
    )
    igdb_id = models.PositiveIntegerField(null=True, blank=True, unique=True)
    name = models.CharField(max_length=255)
    release_date = models.DateField()
    rating = models.FloatField(null=True, blank=True)
    rating_count = models.IntegerField(default=0)
    aggregated_rating = models.FloatField(default=0)
    aggregated_rating_count = models.IntegerField(default=0)
    steam_app_id = models.CharField(max_length=50, null=True, blank=True, db_index=True)
    cover_url = models.URLField(max_length=500, null=True, blank=True)
    genres = models.ManyToManyField(Genre, blank=True, related_name="games")
    themes = models.ManyToManyField(Theme, blank=True, related_name="games")

    def __str__(self):
        return self.name

    class Meta:
        constraints = [
            models.CheckConstraint(
                condition=~models.Q(canonical_game=models.F("pk")),
                name="game_cannot_alias_itself",
            ),
        ]


class GameEditionMerge(models.Model):
    edition = models.OneToOneField(Game, on_delete=models.PROTECT, related_name="merge_audit")
    canonical_game = models.ForeignKey(Game, on_delete=models.PROTECT, related_name="edition_merge_audits")
    snapshot = models.JSONField(default=dict)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    def __str__(self):
        return f"{self.edition_id} → {self.canonical_game_id}"


class UserRecommendations(models.Model):
    user = models.OneToOneField(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="recommendations",
    )
    # Store identities and explanations, so ratings are always read live.
    items = models.JSONField(default=list)
    personalized = models.BooleanField(default=False)
    generated_at = models.DateTimeField(null=True, blank=True)
    revision = models.PositiveBigIntegerField(default=1)
    generated_revision = models.PositiveBigIntegerField(default=0)
    refresh_after = models.DateTimeField(default=timezone.now, db_index=True)
    queued_until = models.DateTimeField(null=True, blank=True)
    lease_token = models.UUIDField(null=True, blank=True)
    lease_expires_at = models.DateTimeField(null=True, blank=True)

    def __str__(self):
        return f"Recommendations for user {self.user_id}"
