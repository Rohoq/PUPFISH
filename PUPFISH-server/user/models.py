from django.contrib.auth.models import AbstractUser
from django.db import models


class User(AbstractUser):
    pass


class LoginAttempt(models.Model):
    # Hash of account name and client address; no passwords or raw addresses.
    key = models.CharField(max_length=64, primary_key=True)
    failures = models.PositiveSmallIntegerField(default=0)
    window_started_at = models.DateTimeField()
    locked_until = models.DateTimeField(null=True, blank=True)


class Friendship(models.Model):
    class Status(models.TextChoices):
        PENDING = "pending", "Pending"
        ACCEPTED = "accepted", "Accepted"

    # One ordered pair represents the relationship in both directions.
    user_low = models.ForeignKey(User, on_delete=models.CASCADE, related_name="friendships_low")
    user_high = models.ForeignKey(User, on_delete=models.CASCADE, related_name="friendships_high")
    requested_by = models.ForeignKey(User, on_delete=models.CASCADE, related_name="friend_requests")
    status = models.CharField(max_length=8, choices=Status.choices, default=Status.PENDING)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at", "-pk"]
        constraints = [
            models.UniqueConstraint(fields=["user_low", "user_high"], name="unique_friendship_pair"),
            models.CheckConstraint(condition=models.Q(user_low__lt=models.F("user_high")), name="friendship_ordered_users"),
            models.CheckConstraint(
                condition=models.Q(requested_by=models.F("user_low")) | models.Q(requested_by=models.F("user_high")),
                name="friendship_requester_in_pair",
            ),
            models.CheckConstraint(condition=models.Q(status__in=["pending", "accepted"]), name="friendship_valid_status"),
        ]
