from django.conf import settings
from django.db import models


class UserAchievement(models.Model):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="achievements",
    )

    achievement_key = models.CharField(max_length=64)

    unlocked_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["unlocked_at", "id"]

        constraints = [
            models.UniqueConstraint(
                fields=["user", "achievement_key"],
                name="unique_user_achievement",
            )
        ]

    def __str__(self):
        return f"{self.user.username} - {self.achievement_key}"