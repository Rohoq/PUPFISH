"""One lazy background thread per API process; pending work lives in Postgres."""
import logging
from datetime import timedelta
from threading import Event, Lock, Thread, current_thread

from django.conf import settings
from django.db import connections
from django.db.models import Case, F, Min, Q, Value, When
from django.db.models.functions import Coalesce, Greatest
from django.utils import timezone

from games.models import UserRecommendations
from .recommendation_cache import refresh_user_recommendations

logger = logging.getLogger(__name__)


def enabled():
    return settings.RECOMMENDATIONS_QUEUE_ENABLED and settings.RECOMMENDATIONS_BACKEND == "thread"


class RecommendationWorker:
    def __init__(self, poll_interval=30, retry_delay=30):
        self.poll_interval = poll_interval
        self.retry_delay = retry_delay
        self._lock = Lock()
        self._wake = Event()
        self._stop = Event()
        self._thread = None

    def start(self):
        # Called by middleware, after Gunicorn forks, never by AppConfig.ready.
        if not enabled():
            return
        with self._lock:
            if self._thread is not None and self._thread.is_alive():
                return
            self._stop.clear()
            self._thread = Thread(target=self._run, name="PupfishRecommendations", daemon=True)
            self._thread.start()

    def wake(self):
        # Model saves/management commands only signal an existing API worker.
        # The next API request starts one if the service has just woken up.
        self._wake.set()

    def stop(self, timeout=5):
        self._stop.set()
        self._wake.set()
        with self._lock:
            thread = self._thread
        if thread is not None and thread is not current_thread():
            thread.join(timeout)

    def _run(self):
        delay = 0
        try:
            while not self._stop.is_set() and enabled():
                self._wake.wait(delay)
                self._wake.clear()
                if self._stop.is_set() or not enabled():
                    break
                try:
                    delay = self._process_next()
                except Exception:
                    logger.exception("Recommendation worker will retry after a temporary failure")
                    delay = self.retry_delay
                finally:
                    # Django connections belong to this thread. Do not keep an
                    # idle database connection open between scheduled jobs.
                    connections.close_all()
        finally:
            connections.close_all()

    def _process_next(self):
        now = timezone.now()
        active = UserRecommendations.objects.filter(user__is_active=True)
        job = (
            active.filter(refresh_after__lte=now)
            .filter(Q(lease_expires_at__isnull=True) | Q(lease_expires_at__lte=now))
            .annotate(priority=Case(
                When(generated_at__isnull=True, then=0),
                When(~Q(revision=F("generated_revision")), then=1),
                default=2,
            ))
            .order_by("priority", "refresh_after", "pk")
            .values("user_id", "revision").first()
        )
        if job is not None:
            try:
                if refresh_user_recommendations(job["user_id"]):
                    logger.info("Saved recommendations for user %s", job["user_id"])
            except Exception:
                # Do not let one broken account block other pending lists.
                active.filter(
                    user_id=job["user_id"], revision=job["revision"], lease_token__isnull=True,
                ).update(refresh_after=timezone.now() + timedelta(seconds=self.retry_delay))
                logger.exception("Cannot refresh recommendations for user %s; will retry", job["user_id"])
            return 0.05

        next_due = active.aggregate(next_due=Min(Greatest(
            "refresh_after", Coalesce("lease_expires_at", Value(now)),
        )))["next_due"]
        if next_due is None:
            return self.poll_interval
        return min(self.poll_interval, max(0.05, (next_due - timezone.now()).total_seconds()))


_worker = RecommendationWorker()


def ensure_worker():
    _worker.start()


def wake_worker():
    _worker.wake()
