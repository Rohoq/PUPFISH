from django.conf import settings
from django.db import models
from django.core.validators import MinValueValidator, MaxValueValidator


class GamesLibrary(models.Model):

    STATUS_CHOICES = [
        ("playing", "Playing"),
        ("completed", "Completed"),
        ("dropped", "Dropped"),
    ]

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE)

    game = models.ForeignKey("games.Game", on_delete=models.CASCADE)

    rating = models.IntegerField(
        null=True, blank=True, validators=[MinValueValidator(1), MaxValueValidator(10)]
    )

    state = models.CharField(max_length=20, choices=STATUS_CHOICES, default="playing")

    is_favorite = models.BooleanField(default=False)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["user", "game"], name="unique_user_game")
        ]