from django.contrib.auth import get_user_model
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction

from games.models import UserRecommendations
from games.services.recommendation_cache import invalidate_recommendations, refresh_user_recommendations


class Command(BaseCommand):
    help = "Regenerate saved recommendations, or use --enqueue to mark them for background processing."

    def add_arguments(self, parser):
        parser.add_argument("--user", type=int, help="Only this user ID (defaults to all active users).")
        parser.add_argument("--enqueue", action="store_true", help="Queue background jobs instead of computing here.")

    def handle(self, *args, **options):
        users = get_user_model().objects.filter(is_active=True).order_by("pk")
        if options["user"] is not None:
            users = users.filter(pk=options["user"])
            if not users.exists():
                raise CommandError("Active user not found.")
        ids = list(users.values_list("pk", flat=True))
        if options["enqueue"]:
            invalidate_recommendations(ids, immediate=True)
            self.stdout.write(self.style.SUCCESS(f"Queued recommendations for {len(ids)} users."))
            return
        # Avoid dispatching a duplicate background job while prewarming locally.
        for user_id in ids:
            with transaction.atomic():
                invalidate_recommendations({user_id}, immediate=True, enqueue=False)
            refreshed = refresh_user_recommendations(user_id)
            snapshot = UserRecommendations.objects.get(user_id=user_id)
            self.stdout.write(f"User {user_id}: {'ready' if refreshed else 'busy'}, {len(snapshot.items)} recommendations")
        self.stdout.write(self.style.SUCCESS(f"DONE — processed {len(ids)} users."))
