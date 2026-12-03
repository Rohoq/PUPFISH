"""JWT validation plus django-axes lockout integration."""
import math
from datetime import timedelta

from axes.handlers.proxy import AxesProxyHandler
from axes.models import AccessAttempt
from django.http import JsonResponse
from django.utils import timezone
from rest_framework import serializers
from rest_framework.exceptions import AuthenticationFailed
from rest_framework.response import Response
from rest_framework_simplejwt.views import TokenObtainPairView


def client_ip(request):
    # Trust only the address supplied by the server, not arbitrary forwarded headers.
    return request.META.get("REMOTE_ADDR")


def axes_username(request, credentials=None):
    value = (credentials or {}).get("username", getattr(request, "axes_normalized_username", ""))
    return str(value).strip()


def lockout_response(request, credentials=None, *args, **kwargs):
    credentials = credentials or getattr(request, "axes_credentials", None)
    latest = AccessAttempt.objects.filter(
        username=axes_username(request, credentials), ip_address=client_ip(request),
    ).order_by("-attempt_time").first()
    until = latest.attempt_time + timedelta(minutes=5) if latest else timezone.now() + timedelta(minutes=5)
    seconds = max(1, math.ceil((until - timezone.now()).total_seconds()))
    response = JsonResponse({
        "detail": "Zbyt wiele błędnych prób logowania. Spróbuj ponownie później.",
        "retry_after": seconds,
    }, status=429)
    response["Retry-After"] = str(seconds)
    return response


class LoginView(TokenObtainPairView):
    def get_serializer(self, *args, **kwargs):
        serializer = super().get_serializer(*args, **kwargs)
        serializer.fields["password"].trim_whitespace = False
        return serializer

    def post(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        # Field validation happens before authenticate(), which triggers Axes signals.
        credentials = serializers.Serializer.to_internal_value(serializer, request.data)
        raw_request = request._request
        raw_request.axes_normalized_username = credentials[serializer.username_field]
        serializer = self.get_serializer(data=credentials)
        serializer.context["request"] = raw_request
        try:
            serializer.is_valid(raise_exception=True)
        except AuthenticationFailed:
            if getattr(raw_request, "axes_locked_out", False):
                return lockout_response(raw_request, credentials)
            return Response({"detail": "Nieprawidłowa nazwa użytkownika lub hasło."}, status=401)
        # JWT issuance does not call Django login(); notify Axes of this success.
        AxesProxyHandler.user_logged_in(sender=type(serializer.user), request=raw_request, user=serializer.user)
        return Response(serializer.validated_data)
