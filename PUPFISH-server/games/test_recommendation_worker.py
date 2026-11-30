from collections import Counter
from datetime import timedelta
from threading import Condition, Event, current_thread, enumerate as all_threads
from unittest.mock import patch
import uuid

from django.contrib.auth import get_user_model
from django.db.models import F
from django.test import override_settings
from django.utils import timezone
from rest_framework.test import APITransactionTestCase

from libraries.models import GamesLibrary
from .models import Game, UserRecommendations
from .services.recommendation_cache import invalidate_recommendations, refresh_user_recommendations
from .services.recommendations import recommend_games
from .services.recommendation_worker import RecommendationWorker

User = get_user_model()


@override_settings(RECOMMENDATIONS_QUEUE_ENABLED=True, RECOMMENDATIONS_BACKEND="thread", RECOMMENDATIONS_DEBOUNCE_SECONDS=0)
class RecommendationWorkerTests(APITransactionTestCase):
    def setUp(self):
        self.worker = RecommendationWorker(poll_interval=0.05, retry_delay=0.1)
        worker_patch = patch("games.services.recommendation_worker._worker", self.worker)
        worker_patch.start()
        self.addCleanup(worker_patch.stop)
        self.processed = Counter()
        self.completed = Condition()

        def refresh(user_id):
            result = refresh_user_recommendations(user_id)
            if result:
                with self.completed:
                    self.processed[user_id] += 1
                    self.completed.notify_all()
            return result

        refresh_patch = patch("games.services.recommendation_worker.refresh_user_recommendations", side_effect=refresh)
        refresh_patch.start()
        self.addCleanup(refresh_patch.stop)
        self.addCleanup(self.worker.stop)
        self.user = User.objects.create_user(username="free-player")
        self.a = Game.objects.create(name="First", release_date="2020-01-01", rating=90, rating_count=100)
        self.b = Game.objects.create(name="Second", release_date="2020-01-01", rating=80, rating_count=100)
        self.client.force_authenticate(self.user)

    def wait_for_generation(self, user=None, count=1):
        user = user or self.user
        with self.completed:
            self.assertTrue(
                self.completed.wait_for(lambda: self.processed[user.pk] >= count, timeout=5),
                "The API's background worker did not generate recommendations",
            )

    def test_http_returns_before_computation_and_never_contacts_celery(self):
        entered, release = Event(), Event()
        threads = []

        def blocked(user, limit):
            threads.append(current_thread().name)
            entered.set()
            release.wait(5)
            return recommend_games(user, limit)

        with patch("games.services.recommendation_cache.recommend_games", side_effect=blocked):
            with patch("games.tasks.refresh_user_recommendations.apply_async") as broker:
                try:
                    # Merely saving models must not start threads in CLI commands.
                    self.assertIsNone(self.worker._thread)
                    response = self.client.get("/api/recommendations/")
                    self.assertEqual(response.data["status"], "pending")
                    self.assertTrue(entered.wait(3))
                    again = self.client.get("/api/recommendations/")
                    self.assertEqual(again.data["status"], "pending")
                    self.assertEqual(threads, ["PupfishRecommendations"])
                    self.assertEqual(sum(thread.name == "PupfishRecommendations" for thread in all_threads()), 1)
                    broker.assert_not_called()
                finally:
                    release.set()
                self.wait_for_generation()
        response = self.client.get("/api/recommendations/")
        self.assertEqual(response.data["status"], "ready")
        self.assertEqual(response.data["count"], 2)

    def test_library_changes_wake_the_existing_worker_after_commit(self):
        self.client.get("/api/recommendations/")
        self.wait_for_generation()
        response = self.client.post("/api/library/", {"game": self.a.pk, "rating": 10})
        self.assertEqual(response.status_code, 201)
        self.wait_for_generation(count=2)
        data = self.client.get("/api/recommendations/").data
        self.assertEqual(data["status"], "ready")
        self.assertEqual([item["id"] for item in data["results"]], [self.b.pk])

    def test_a_new_api_process_recovers_persisted_changes_on_any_request(self):
        self.client.get("/api/recommendations/")
        self.wait_for_generation()
        self.worker.stop()
        GamesLibrary.objects.create(user=self.user, game=self.a, rating=10)
        replacement = RecommendationWorker(poll_interval=0.05)
        with patch("games.services.recommendation_worker._worker", replacement):
            try:
                self.assertEqual(self.client.get("/api/games/").status_code, 200)
                self.wait_for_generation(count=2)
                snapshot = UserRecommendations.objects.get(user=self.user)
                self.assertEqual(snapshot.revision, snapshot.generated_revision)
                self.assertEqual([item["game_id"] for item in snapshot.items], [self.b.pk])
            finally:
                replacement.stop()

    def test_periodic_expiration_refreshes_without_another_http_request(self):
        invalidate_recommendations({self.user.pk}, immediate=True, enqueue=False)
        refresh_user_recommendations(self.user.pk)
        previous = UserRecommendations.objects.get(user=self.user).generated_at
        UserRecommendations.objects.filter(user=self.user).update(refresh_after=timezone.now() + timedelta(seconds=0.15))
        response = self.client.get("/api/recommendations/")
        self.assertEqual(response.data["status"], "ready")
        self.wait_for_generation()
        self.assertGreater(UserRecommendations.objects.get(user=self.user).generated_at, previous)

    def test_a_lease_left_by_a_crashed_process_is_retried_when_it_expires(self):
        UserRecommendations.objects.filter(user=self.user).update(
            lease_token=uuid.uuid4(), lease_expires_at=timezone.now() + timedelta(seconds=0.15),
        )
        self.client.get("/api/recommendations/")
        self.wait_for_generation()
        snapshot = UserRecommendations.objects.get(user=self.user)
        self.assertIsNone(snapshot.lease_token)
        self.assertEqual(snapshot.revision, snapshot.generated_revision)

    def test_failed_account_does_not_block_other_lists(self):
        other = User.objects.create_user(username="other-player")
        self.worker.retry_delay = 60

        def compute(user, limit):
            if user.pk == self.user.pk:
                raise RuntimeError("temporary error")
            return recommend_games(user, limit)

        with self.assertLogs("games.services.recommendation_worker", level="ERROR"):
            with patch("games.services.recommendation_cache.recommend_games", side_effect=compute):
                self.client.get("/api/recommendations/")
                self.wait_for_generation(other)
                snapshot = UserRecommendations.objects.get(user=self.user)
                self.assertIsNone(snapshot.generated_at)
                self.assertIsNone(snapshot.lease_token)
                self.assertGreater(snapshot.refresh_after, timezone.now())
                self.worker.stop()

    def test_failed_computation_is_retried_automatically(self):
        attempts = []

        def compute(user, limit):
            attempts.append(user.pk)
            if len(attempts) == 1:
                raise RuntimeError("temporary error")
            return recommend_games(user, limit)

        with self.assertLogs("games.services.recommendation_worker", level="ERROR"):
            with patch("games.services.recommendation_cache.recommend_games", side_effect=compute):
                self.client.get("/api/recommendations/")
                self.wait_for_generation()
                self.assertEqual(len(attempts), 2)

    def test_new_and_changed_lists_have_priority_over_periodic_refreshes(self):
        periodic = User.objects.create_user(username="periodic-player")
        UserRecommendations.objects.filter(user=periodic).update(
            generated_at=timezone.now() - timedelta(hours=7), generated_revision=F("revision"),
            refresh_after=timezone.now() - timedelta(hours=1),
        )
        self.worker._process_next()
        self.assertEqual(self.processed[self.user.pk], 1)
        self.assertEqual(self.processed[periodic.pk], 0)
        UserRecommendations.objects.filter(user=self.user).update(revision=F("revision") + 1, refresh_after=timezone.now())
        self.worker._process_next()
        self.assertEqual(self.processed[self.user.pk], 2)
        self.assertEqual(self.processed[periodic.pk], 0)

    @override_settings(RECOMMENDATIONS_QUEUE_ENABLED=False)
    def test_manual_mode_does_not_start_background_jobs(self):
        response = self.client.get("/api/recommendations/")
        self.assertEqual(response.data["status"], "pending")
        self.assertIsNone(self.worker._thread)

    def test_thread_start_failure_does_not_fail_a_successful_http_request(self):
        with patch("games.middleware.ensure_worker", side_effect=RuntimeError("thread limit")):
            with self.assertLogs("games.middleware", level="ERROR"):
                response = self.client.get("/api/recommendations/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["status"], "pending")
        self.client.get("/api/recommendations/")
        self.wait_for_generation()
