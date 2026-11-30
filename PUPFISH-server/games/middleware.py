import logging

from .services.recommendation_worker import ensure_worker

logger = logging.getLogger(__name__)


class RecommendationWorkerMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        response = self.get_response(request)
        # No database queries or calculations run in this call. The worker
        # checks persisted jobs after the view has committed its changes.
        try:
            ensure_worker()
        except RuntimeError:
            logger.exception("Cannot start recommendation thread; next request will retry")
        return response
