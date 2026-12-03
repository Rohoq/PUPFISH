import hashlib
import math
from datetime import timedelta

from django.db import transaction
from django.utils import timezone
from rest_framework.exceptions import AuthenticationFailed
from rest_framework.response import Response
from rest_framework_simplejwt.views import TokenObtainPairView

from .models import LoginAttempt


class LoginView(TokenObtainPairView):
    """Three failed attempts per account/client pair, then a five-minute wait."""

    @staticmethod
    def blocked(until, now):
        seconds = max(1, math.ceil((until - now).total_seconds()))
        return Response(
            {"detail": "Zbyt wiele błędnych prób logowania. Spróbuj ponownie później.",
             "retry_after": seconds},
            status=429, headers={"Retry-After": str(seconds)},
        )

    def post(self, request, *args, **kwargs):
        username = request.data.get("username")
        password = request.data.get("password")
        # Malformed requests should use the existing serializer validation.
        if not isinstance(username, str) or not isinstance(password, str) or not username or not password:
            return super().post(request, *args, **kwargs)
        # Never trust a client-supplied X-Forwarded-For for lockout identity.
        address = request.META.get("REMOTE_ADDR", "")
        key = hashlib.sha256(f"{address}\0{username}".encode()).hexdigest()
        with transaction.atomic():
            now = timezone.now()
            LoginAttempt.objects.get_or_create(key=key, defaults={"window_started_at": now})
            attempt = LoginAttempt.objects.select_for_update().get(pk=key)
            if attempt.locked_until and attempt.locked_until > now:
                return self.blocked(attempt.locked_until, now)
            if attempt.locked_until or now - attempt.window_started_at >= timedelta(minutes=5):
                attempt.failures = 0
                attempt.window_started_at = now
                attempt.locked_until = None
            try:
                response = super().post(request, *args, **kwargs)
            except AuthenticationFailed:
                attempt.failures += 1
                if attempt.failures >= 3:
                    attempt.locked_until = now + timedelta(minutes=5)
                attempt.save()
                if attempt.locked_until:
                    return self.blocked(attempt.locked_until, now)
                return Response({"detail": "Nieprawidłowa nazwa użytkownika lub hasło."}, status=401)
            attempt.failures = 0
            attempt.locked_until = None
            attempt.window_started_at = now
            attempt.save()
            return response
