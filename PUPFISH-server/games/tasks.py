from celery import shared_task

from games.services.igdb import sync_games
from games.services import recommendation_cache


@shared_task
def sync_games_from_igdb():
    return sync_games()


@shared_task(
    autoretry_for=(Exception,), retry_backoff=5, retry_backoff_max=60,
    retry_kwargs={"max_retries": 3}, acks_late=True, reject_on_worker_lost=True,
    soft_time_limit=150, time_limit=180,
)
def refresh_user_recommendations(user_id):
    return recommendation_cache.refresh_user_recommendations(user_id)


@shared_task
def schedule_due_recommendations():
    return recommendation_cache.schedule_due_recommendations()
