"""JWT validation plus django-axes lockout integration."""
import math
from datetime import timedelta

from axes.handlers.proxy import AxesProxyHandler
from axes.models import AccessAttempt
from django.contrib.auth import get_user_model
from django.http import JsonResponse
from django.utils import timezone
from rest_framework import serializers
from rest_framework.exceptions import AuthenticationFailed
from rest_framework.response import Response
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer
from rest_framework_simplejwt.views import TokenObtainPairView


def client_ip(request):
    # Trust only the address supplied by the server, not arbitrary forwarded headers.
    return request.META.get("REMOTE_ADDR")


def axes_username(request, credentials=None):
    value = getattr(request, "axes_normalized_username", None)
    if value is None:
        value = (credentials or {}).get("username", "")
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


class LoginSerializer(TokenObtainPairSerializer):
    """Accept a username or a unique email address in the standard username field."""

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.fields[self.username_field].max_length = 254

    def validate(self, attrs):
        identifier = str(attrs.get(self.username_field, "")).strip()
        attrs[self.username_field] = identifier
        if "@" in identifier:
            user_model = get_user_model()
            matches = list(
                user_model.objects.filter(email__iexact=identifier)
                .values_list(user_model.USERNAME_FIELD, flat=True)[:2]
            )
            if len(matches) == 1:
                attrs[self.username_field] = matches[0]
            else:
                # Preserve the normal authentication failure path for unknown or
                # ambiguous emails, including django-axes accounting.
                attrs[self.username_field] = f"__invalid_email__{identifier.casefold()}"
        return super().validate(attrs)


class LoginView(TokenObtainPairView):
    serializer_class = LoginSerializer

    def get_serializer(self, *args, **kwargs):
        serializer = super().get_serializer(*args, **kwargs)
        serializer.fields["password"].trim_whitespace = False
        return serializer

    def post(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        # Field validation happens before authenticate(), which triggers Axes signals.
        credentials = serializers.Serializer.to_internal_value(serializer, request.data)
        raw_request = request._request
        identifier = credentials[serializer.username_field]
        raw_request.axes_normalized_username = (
            identifier.casefold() if "@" in identifier else identifier
        )
        serializer = self.get_serializer(data=credentials)
        serializer.context["request"] = raw_request
        try:
            serializer.is_valid(raise_exception=True)
        except AuthenticationFailed:
            if getattr(raw_request, "axes_locked_out", False):
                return lockout_response(raw_request, credentials)
            return Response({"detail": "Nieprawidłowy login, e-mail lub hasło."}, status=401)
        # JWT issuance does not call Django login(); notify Axes of this success.
        AxesProxyHandler.user_logged_in(sender=type(serializer.user), request=raw_request, user=serializer.user)
        return Response({**serializer.validated_data, "username": serializer.user.get_username()})
