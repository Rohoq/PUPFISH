import uuid
from datetime import timedelta
from threading import Event
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.db import connection, transaction
from django.test import TransactionTestCase, override_settings
from django.test.utils import CaptureQueriesContext
from django.utils import timezone
from rest_framework.test import APITestCase

from game_platform.models import GamePlatform
from libraries.models import GamesLibrary
from platforms.models import Platform
from user.models import Friendship
from user_platform.models import UserPlatform
from .models import Game, UserRecommendations
from .services.recommendation_cache import (
    enqueue_recommendations, invalidate_recommendations,
    refresh_user_recommendations, schedule_due_recommendations,
)

User = get_user_model()


class RecommendationCacheTests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(username="player")
        self.friend = User.objects.create_user(username="friend")
        self.other = User.objects.create_user(username="other")
        Friendship.objects.create(user_low=self.user, user_high=self.friend, requested_by=self.user, status="accepted")
        self.a = Game.objects.create(name="First", release_date="2020-01-01", rating=90, rating_count=100)
        self.b = Game.objects.create(name="Second", release_date="2020-01-01", rating=80, rating_count=100)
        self.client.force_authenticate(self.user)

    def snapshot(self, user=None):
        return UserRecommendations.objects.get(user=user or self.user)

    def prime(self, user=None):
        user = user or self.user
        invalidate_recommendations({user.pk}, immediate=True, enqueue=False)
        self.assertTrue(refresh_user_recommendations(user.pk))
        return self.snapshot(user)

    def revision(self, user=None):
        return self.snapshot(user).revision

    def test_first_request_is_pending_and_does_not_run_the_algorithm(self):
        with patch("games.services.recommendation_cache.recommend_games") as compute:
            response = self.client.get("/api/recommendations/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["status"], "pending")
        self.assertEqual(response.data["results"], [])
        self.assertIsNone(response.data["generated_at"])
        self.assertEqual(response.data["retry_after"], 3)
        compute.assert_not_called()

    def test_saved_order_is_served_with_live_ratings_without_recomputation(self):
        snapshot = self.prime()
        before = self.client.get("/api/recommendations/").data
        GamesLibrary.objects.create(user=self.other, game=self.a, rating=4)
        Game.objects.filter(pk=self.a.pk).update(aggregated_rating=88, aggregated_rating_count=10)
        with patch("games.services.recommendation_cache.recommend_games") as compute:
            response = self.client.get("/api/recommendations/", {"limit": 1})
        self.assertEqual(response.data["status"], "ready")
        self.assertEqual(response.data["count"], 1)
        first = response.data["results"][0]
        self.assertEqual(first["id"], before["results"][0]["id"])
        self.assertEqual(first["community_rating"], 4.0)
        self.assertEqual(first["community_rating_count"], 1)
        self.assertEqual(first["critic_rating"], 8.8)
        self.assertEqual(self.snapshot().generated_at, snapshot.generated_at)
        compute.assert_not_called()

    def test_dirty_snapshot_keeps_old_candidates_but_hides_newly_owned_games(self):
        self.prime()
        GamesLibrary.objects.create(user=self.user, game=self.a, rating=9)
        with patch("games.services.recommendation_cache.recommend_games") as compute:
            data = self.client.get("/api/recommendations/").data
        self.assertEqual(data["status"], "refreshing")
        self.assertEqual([game["id"] for game in data["results"]], [self.b.pk])
        compute.assert_not_called()

    def test_platform_changes_filter_old_results_immediately(self):
        self.prime()
        pc = Platform.objects.create(name="PC")
        GamePlatform.objects.create(game=self.b, platform=pc)
        UserPlatform.objects.create(user=self.user, platform=pc)
        data = self.client.get("/api/recommendations/").data
        self.assertEqual(data["status"], "refreshing")
        self.assertEqual([game["id"] for game in data["results"]], [self.b.pk])

    def test_multiple_library_edits_debounce_to_one_recalculation(self):
        self.prime()
        entry = GamesLibrary.objects.create(user=self.user, game=self.a, rating=7)
        for rating in (8, 9, 10):
            entry.rating = rating
            entry.save(update_fields=["rating"])
        with patch("games.services.recommendation_cache.recommend_games", return_value=([(self.b, "new")], True)) as compute:
            self.assertFalse(refresh_user_recommendations(self.user.pk))
            compute.assert_not_called()
            UserRecommendations.objects.filter(user=self.user).update(refresh_after=timezone.now() - timedelta(seconds=1))
            self.assertTrue(refresh_user_recommendations(self.user.pk))
            self.assertFalse(refresh_user_recommendations(self.user.pk))
            compute.assert_called_once()
        data = self.client.get("/api/recommendations/").data
        self.assertEqual(data["status"], "ready")
        self.assertTrue(data["personalized"])
        self.assertEqual(data["results"][0]["recommendation_reason"], "new")

    def test_library_create_edit_clear_and_delete_refresh_owner_and_accepted_friends(self):
        pending = User.objects.create_user(username="pending")
        Friendship.objects.create(user_low=self.user, user_high=pending, requested_by=self.user)
        untouched = {user.pk: self.revision(user) for user in (self.other, pending)}
        entries = []
        operations = (
            lambda: entries.append(GamesLibrary.objects.create(user=self.user, game=self.a, rating=9)),
            lambda: self.client.patch(f"/api/library/{entries[0].pk}/", {"state": "completed"}),
            lambda: self.client.patch(f"/api/library/{entries[0].pk}/", {"rating": None}, format="json"),
            lambda: self.client.delete(f"/api/library/{entries[0].pk}/"),
        )
        for operation in operations:
            owner, friend = self.revision(), self.revision(self.friend)
            operation()
            self.assertGreater(self.revision(), owner)
            self.assertGreater(self.revision(self.friend), friend)
            for user in (self.other, pending):
                self.assertEqual(self.revision(user), untouched[user.pk])

    def test_platform_create_and_delete_only_refresh_the_owner(self):
        pc = Platform.objects.create(name="PC")
        original, friend = self.revision(), self.revision(self.friend)
        relation = UserPlatform.objects.create(user=self.user, platform=pc)
        self.assertGreater(self.revision(), original)
        changed = self.revision()
        relation.delete()
        self.assertGreater(self.revision(), changed)
        self.assertEqual(self.revision(self.friend), friend)

    def test_friend_acceptance_and_removal_refresh_both_sides_but_pending_does_not(self):
        old = self.revision(), self.revision(self.other)
        relation = Friendship.objects.create(user_low=self.user, user_high=self.other, requested_by=self.other)
        self.assertEqual((self.revision(), self.revision(self.other)), old)
        self.assertEqual(self.client.patch(f"/api/users/{self.other.pk}/friendship/", {"action": "accept"}).status_code, 200)
        accepted = self.revision(), self.revision(self.other)
        self.assertTrue(all(after > before for before, after in zip(old, accepted)))
        self.assertEqual(self.client.delete(f"/api/users/{self.other.pk}/friendship/").status_code, 204)
        self.assertGreater(self.revision(), accepted[0])
        self.assertGreater(self.revision(self.other), accepted[1])
        self.assertFalse(Friendship.objects.filter(pk=relation.pk).exists())

    def test_change_during_computation_does_not_publish_the_outdated_result(self):
        original = self.prime()
        invalidate_recommendations({self.user.pk}, immediate=True, enqueue=False)

        def changed_during_compute(*args, **kwargs):
            GamesLibrary.objects.create(user=self.user, game=self.a, rating=10)
            return [(self.a, "outdated")], True

        with patch("games.services.recommendation_cache.recommend_games", side_effect=changed_during_compute):
            self.assertFalse(refresh_user_recommendations(self.user.pk))
        snapshot = self.snapshot()
        self.assertEqual(snapshot.items, original.items)
        self.assertEqual(snapshot.generated_at, original.generated_at)
        self.assertNotEqual(snapshot.revision, snapshot.generated_revision)
        self.assertIsNone(snapshot.lease_token)
        self.prime()
        self.assertEqual([item["game_id"] for item in self.snapshot().items], [self.b.pk])

    def test_busy_worker_is_not_duplicated_and_expired_lease_recovers(self):
        UserRecommendations.objects.filter(user=self.user).update(
            refresh_after=timezone.now(), lease_token=uuid.uuid4(),
            lease_expires_at=timezone.now() + timedelta(minutes=5),
        )
        with patch("games.services.recommendation_cache.recommend_games", return_value=([], False)) as compute:
            self.assertFalse(refresh_user_recommendations(self.user.pk))
            compute.assert_not_called()
            UserRecommendations.objects.filter(user=self.user).update(lease_expires_at=timezone.now() - timedelta(seconds=1))
            self.assertTrue(refresh_user_recommendations(self.user.pk))
            compute.assert_called_once()

    def test_failed_computation_keeps_snapshot_and_releases_lease_for_retry(self):
        original = self.prime()
        invalidate_recommendations({self.user.pk}, immediate=True, enqueue=False)
        with patch("games.services.recommendation_cache.recommend_games", side_effect=RuntimeError("temporary")):
            with self.assertRaises(RuntimeError):
                refresh_user_recommendations(self.user.pk)
        self.assertEqual(self.snapshot().items, original.items)
        self.assertIsNone(self.snapshot().lease_token)
        self.assertTrue(refresh_user_recommendations(self.user.pk))

    def test_transaction_rollback_neither_invalidates_nor_publishes(self):
        before = self.revision()
        with patch("games.services.recommendation_cache.enqueue_recommendations") as enqueue:
            with self.captureOnCommitCallbacks(execute=True):
                with self.assertRaises(RuntimeError):
                    with transaction.atomic():
                        GamesLibrary.objects.create(user=self.user, game=self.a, rating=10)
                        raise RuntimeError("rollback")
            enqueue.assert_not_called()
        self.assertEqual(self.revision(), before)

    @override_settings(RECOMMENDATIONS_QUEUE_ENABLED=True, RECOMMENDATIONS_BACKEND="celery")
    def test_repeated_requests_publish_one_celery_job_and_broker_failure_preserves_data(self):
        with patch("games.tasks.refresh_user_recommendations.apply_async") as publish:
            enqueue_recommendations(self.user.pk)
            enqueue_recommendations(self.user.pk)
            publish.assert_called_once()
            self.assertEqual(publish.call_args.kwargs["args"], [self.user.pk])
        UserRecommendations.objects.filter(user=self.user).update(queued_until=None)
        with patch("games.tasks.refresh_user_recommendations.apply_async", side_effect=ConnectionError("offline")):
            with self.assertLogs("games.services.recommendation_cache", level="WARNING"):
                with self.captureOnCommitCallbacks(execute=True):
                    response = self.client.post("/api/library/", {"game": self.a.pk, "rating": 9})
        self.assertEqual(response.status_code, 201)
        self.assertTrue(GamesLibrary.objects.filter(user=self.user, game=self.a, rating=9).exists())
        self.assertIsNone(self.snapshot().queued_until)

    def test_periodic_sweep_recovers_expired_snapshots_and_lost_broker_jobs(self):
        snapshot = self.prime()
        UserRecommendations.objects.exclude(user=self.user).update(refresh_after=timezone.now() + timedelta(hours=1))
        UserRecommendations.objects.filter(pk=snapshot.pk).update(
            refresh_after=timezone.now() - timedelta(seconds=1),
            queued_until=timezone.now() - timedelta(seconds=1),
        )
        with patch("games.services.recommendation_cache.enqueue_recommendations") as enqueue:
            self.assertEqual(schedule_due_recommendations(), 1)
            enqueue.assert_called_once_with(self.user.pk)

    def test_user_deactivation_and_deletion_refresh_surviving_friends(self):
        GamesLibrary.objects.create(user=self.friend, game=self.a, rating=10)
        self.prime()
        before = self.revision()
        self.friend.is_active = False
        self.friend.save(update_fields=["is_active"])
        self.assertGreater(self.revision(), before)
        self.friend.is_active = True
        self.friend.save(update_fields=["is_active"])
        before = self.revision()
        friend_id = self.friend.pk
        self.friend.delete()
        self.assertGreater(self.revision(), before)
        self.assertFalse(UserRecommendations.objects.filter(user_id=friend_id).exists())
        connection.check_constraints()

    def test_queryset_user_deletion_does_not_recreate_cascaded_snapshots(self):
        GamesLibrary.objects.create(user=self.friend, game=self.a, rating=10)
        GamesLibrary.objects.create(user=self.other, game=self.b, rating=8)
        User.objects.filter(pk__in=[self.friend.pk, self.other.pk]).delete()
        self.assertEqual(list(UserRecommendations.objects.values_list("user_id", flat=True)), [self.user.pk])
        connection.check_constraints()

    def test_cached_read_does_not_scale_with_catalog_size_and_is_user_scoped(self):
        self.prime()
        Game.objects.bulk_create([
            Game(name=f"Unrelated {i}", release_date="2020-01-01", rating=99, rating_count=1000)
            for i in range(1000)
        ])
        with CaptureQueriesContext(connection) as queries:
            data = self.client.get("/api/recommendations/").data
        self.assertEqual([item["id"] for item in data["results"]], [self.a.pk, self.b.pk])
        self.assertLessEqual(len(queries), 6)
        self.client.force_authenticate(self.other)
        self.assertEqual(self.client.get("/api/recommendations/").data["status"], "pending")

    def test_generated_empty_list_is_ready_instead_of_perpetually_pending(self):
        Game.objects.all().delete()
        self.prime()
        data = self.client.get("/api/recommendations/").data
        self.assertEqual(data["status"], "ready")
        self.assertEqual(data["results"], [])
        self.assertIsNone(data["retry_after"])


class CeleryRecommendationIntegrationTests(TransactionTestCase):
    def test_committed_library_change_is_processed_by_a_real_celery_worker(self):
        from celery import Celery, current_app
        from celery.contrib.testing.worker import start_worker
        from celery.signals import task_postrun

        user = User.objects.create_user(username="celery-player")
        favorite = Game.objects.create(name="Favorite", release_date="2020-01-01", rating=90, rating_count=100)
        candidate = Game.objects.create(name="Candidate", release_date="2020-01-01", rating=85, rating_count=100)
        original_app = current_app._get_current_object()
        app = Celery("recommendation-test", broker="memory://", set_as_current=False)
        app.conf.update(task_ignore_result=True, worker_hijack_root_logger=False, imports=("games.tasks",))
        app.set_current()
        app.loader.import_default_modules()
        finished = Event()

        def completed(sender, **kwargs):
            if sender.name == "games.tasks.refresh_user_recommendations":
                finished.set()

        task_postrun.connect(completed, weak=False)
        try:
            with start_worker(app, pool="solo", concurrency=1, perform_ping_check=False, shutdown_timeout=10):
                with override_settings(RECOMMENDATIONS_QUEUE_ENABLED=True, RECOMMENDATIONS_DEBOUNCE_SECONDS=0, RECOMMENDATIONS_BACKEND="celery"):
                    with transaction.atomic():
                        GamesLibrary.objects.create(user=user, game=favorite, rating=10)
                self.assertTrue(finished.wait(8), "Celery did not process the committed library change")
                snapshot = UserRecommendations.objects.get(user=user)
                self.assertIsNotNone(snapshot.generated_at)
                self.assertEqual(snapshot.generated_revision, snapshot.revision)
                self.assertEqual([item["game_id"] for item in snapshot.items], [candidate.pk])
        finally:
            task_postrun.disconnect(completed)
            original_app.set_current()
            app.close()
