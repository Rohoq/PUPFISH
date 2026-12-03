from datetime import timedelta
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.core.exceptions import ImproperlyConfigured
from django.test import SimpleTestCase
from django.utils import timezone
from rest_framework.test import APITestCase

from config.security import require_secret_key
from .models import LoginAttempt


class SecretKeyTests(SimpleTestCase):
    def test_missing_and_insecure_keys_are_rejected(self):
        for value in (None, "", "change-me-in-production", "a" * 80, "django-insecure-" + "abcdefghij" * 8):
            with self.subTest(value=value):
                with self.assertRaises(ImproperlyConfigured):
                    require_secret_key(value)

    def test_configured_strong_key_is_preserved(self):
        value = "random-secret-0123456789-ABCDEFGHIJKLMNOPQRSTUVWXYZ-!@#$%^&*"
        self.assertEqual(require_secret_key(value), value)


class LoginCooldownTests(APITestCase):
    def setUp(self):
        self.user = get_user_model().objects.create_user(username="player", password="correct-password")

    def login(self, password="wrong", username="player", **extra):
        return self.client.post("/api/login/", {"username": username, "password": password}, format="json", **extra)

    def test_third_failure_locks_even_correct_password_then_expires(self):
        now = timezone.now()
        with patch("user.login.timezone.now", return_value=now):
            self.assertEqual(self.login().status_code, 401)
            self.assertEqual(self.login().status_code, 401)
            third = self.login()
            self.assertEqual(third.status_code, 429)
            self.assertEqual(third["Retry-After"], "300")
            self.assertEqual(self.login("correct-password").status_code, 429)
            self.assertEqual(LoginAttempt.objects.get().failures, 3)
        with patch("user.login.timezone.now", return_value=now + timedelta(minutes=5, seconds=1)):
            response = self.login("correct-password")
            self.assertEqual(response.status_code, 200)
            self.assertIn("access", response.data)
            self.assertEqual(LoginAttempt.objects.get().failures, 0)

    def test_success_resets_failures(self):
        self.login()
        self.login()
        self.assertEqual(self.login("correct-password").status_code, 200)
        self.assertEqual(self.login().status_code, 401)
        self.assertEqual(LoginAttempt.objects.get().failures, 1)

    def test_other_accounts_and_clients_are_independent_and_forwarded_header_cannot_bypass(self):
        for _ in range(3):
            self.login()
        self.assertEqual(self.login("correct-password", HTTP_X_FORWARDED_FOR="203.0.113.1").status_code, 429)
        self.assertEqual(self.login("correct-password", REMOTE_ADDR="203.0.113.2").status_code, 200)
        self.assertEqual(self.login(username="unknown").status_code, 401)

    def test_old_failures_expire_and_invalid_payloads_do_not_count(self):
        self.login()
        attempt = LoginAttempt.objects.get()
        attempt.window_started_at -= timedelta(minutes=6)
        attempt.save()
        self.login()
        attempt.refresh_from_db()
        self.assertEqual(attempt.failures, 1)
        self.assertEqual(self.client.post("/api/login/", {"username": "player"}).status_code, 400)
        attempt.refresh_from_db()
        self.assertEqual(attempt.failures, 1)
