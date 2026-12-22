"""Password reset requests and confirmation using Django's signed reset tokens."""
import hashlib
import logging
import base64
from urllib.parse import urlencode

import requests
from django.conf import settings
from django.contrib.auth import get_user_model
from django.contrib.auth.password_validation import validate_password
from django.contrib.auth.tokens import default_token_generator
from django.core.cache import cache
from django.core.exceptions import ValidationError as DjangoValidationError
from django.core.mail import EmailMultiAlternatives
from django.shortcuts import render
from django.utils.encoding import force_bytes
from django.utils.http import urlsafe_base64_decode, urlsafe_base64_encode
from rest_framework import serializers
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

logger = logging.getLogger(__name__)
User = get_user_model()
RESET_REQUEST_RESPONSE = {
    "detail": "Jeśli konto z tym adresem istnieje, wyślemy link do zmiany hasła."
}


class PasswordResetRequestSerializer(serializers.Serializer):
    email = serializers.EmailField()


class PasswordResetConfirmSerializer(serializers.Serializer):
    uid = serializers.CharField()
    token = serializers.CharField()
    password = serializers.CharField(write_only=True, trim_whitespace=False)
    password_confirm = serializers.CharField(write_only=True, trim_whitespace=False)

    def validate(self, attrs):
        if attrs["password"] != attrs["password_confirm"]:
            raise serializers.ValidationError({"password_confirm": "Hasła nie są takie same."})

        user = self.context.get("user")
        try:
            validate_password(attrs["password"], user=user)
        except DjangoValidationError as exc:
            raise serializers.ValidationError({"password": exc.messages})
        return attrs


def _send_reset_email(user):
    sender = settings.GMAIL_SENDER
    if not all((settings.GMAIL_CLIENT_ID, settings.GMAIL_CLIENT_SECRET, settings.GMAIL_REFRESH_TOKEN, sender)):
        logger.error("Password reset email is not configured: Gmail API OAuth settings are missing.")
        return

    uid = urlsafe_base64_encode(force_bytes(user.pk))
    token = default_token_generator.make_token(user)
    separator = "&" if "?" in settings.PASSWORD_RESET_URL else "?"
    reset_url = f"{settings.PASSWORD_RESET_URL}{separator}{urlencode({'uid': uid, 'token': token})}"
    html = (
        '<div style="font-family:Arial,sans-serif;max-width:560px;margin:32px auto;color:#073b50">'
        '<h1 style="font-size:24px">Zmiana hasła do PUPFISH</h1>'
        '<p>Otrzymaliśmy prośbę o ustawienie nowego hasła do Twojego konta.</p>'
        f'<p><a href="{reset_url}" style="display:inline-block;padding:12px 20px;'
        'background:#087e98;color:#fff;text-decoration:none;border-radius:8px">Ustaw nowe hasło</a></p>'
        '<p>Link jest jednorazowy i wygaśnie po godzinie. Jeśli to nie była Twoja prośba, '
        'zignoruj tę wiadomość.</p></div>'
    )
    text = (
        "Otrzymaliśmy prośbę o ustawienie nowego hasła do Twojego konta PUPFISH.\n\n"
        f"Ustaw nowe hasło: {reset_url}\n\n"
        "Link jest jednorazowy i wygaśnie po godzinie. Jeśli to nie była Twoja prośba, zignoruj tę wiadomość."
    )
    try:
        message = EmailMultiAlternatives(
            subject="Link do zmiany hasła PUPFISH",
            body=text,
            from_email=sender,
            to=[user.email],
        )
        message.attach_alternative(html, "text/html")
        raw_message = base64.urlsafe_b64encode(message.message().as_bytes()).decode("ascii")
        token_response = requests.post(
            "https://oauth2.googleapis.com/token",
            data={
                "client_id": settings.GMAIL_CLIENT_ID,
                "client_secret": settings.GMAIL_CLIENT_SECRET,
                "refresh_token": settings.GMAIL_REFRESH_TOKEN,
                "grant_type": "refresh_token",
            },
            timeout=10,
        )
        token_response.raise_for_status()
        access_token = token_response.json()["access_token"]
        send_response = requests.post(
            "https://gmail.googleapis.com/gmail/v1/users/me/messages/send",
            headers={"Authorization": f"Bearer {access_token}"},
            json={"raw": raw_message},
            timeout=10,
        )
        send_response.raise_for_status()
    except (requests.RequestException, KeyError, ValueError):
        logger.exception("Gmail API failed to send a password reset email.")


class PasswordResetRequestView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def post(self, request):
        serializer = PasswordResetRequestSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        email = serializer.validated_data["email"].strip()
        normalized_email = email.casefold()
        digest = hashlib.sha256(normalized_email.encode("utf-8")).hexdigest()
        ip_digest = hashlib.sha256(request.META.get("REMOTE_ADDR", "").encode("utf-8")).hexdigest()

        # Cooldowns limit abuse without revealing account existence.
        if not cache.add(f"password-reset:email:{digest}", True, timeout=60):
            return Response(RESET_REQUEST_RESPONSE)
        if not cache.add(f"password-reset:ip:{ip_digest}", True, timeout=10):
            return Response(RESET_REQUEST_RESPONSE)

        user = User.objects.filter(email__iexact=email, is_active=True).exclude(email="").order_by("pk").first()
        if user:
            _send_reset_email(user)
        return Response(RESET_REQUEST_RESPONSE)


class PasswordResetConfirmView(APIView):
    permission_classes = [AllowAny]
    authentication_classes = []

    def post(self, request):
        serializer = PasswordResetConfirmSerializer(data=request.data)
        # Validate the user and token before applying the password validators.
        raw_uid = request.data.get("uid", "")
        raw_token = request.data.get("token", "")
        if not isinstance(raw_uid, str):
            return Response({"detail": "Link nieprawidłowy lub wygasł. Poproś o nowy link."}, status=400)
        try:
            user_id = urlsafe_base64_decode(raw_uid).decode("utf-8")
            user = User.objects.get(pk=user_id, is_active=True)
        except (ValueError, TypeError, UnicodeDecodeError, AttributeError, User.DoesNotExist):
            return Response({"detail": "Link nieprawidłowy lub wygasł. Poproś o nowy link."}, status=400)

        if not isinstance(raw_token, str) or not default_token_generator.check_token(user, raw_token):
            return Response({"detail": "Link nieprawidłowy lub wygasł. Poproś o nowy link."}, status=400)

        serializer.context["user"] = user
        serializer.is_valid(raise_exception=True)
        user.set_password(serializer.validated_data["password"])
        user.save(update_fields=["password"])
        return Response({"detail": "Hasło zostało zmienione. Możesz wrócić do aplikacji i się zalogować."})


def password_reset_form(request):
    return render(request, "user/password_reset_confirm.html")
