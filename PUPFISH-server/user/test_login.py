from datetime import timedelta

from django.contrib.auth import get_user_model
from django.core.exceptions import ImproperlyConfigured
from django.test import SimpleTestCase
from django.utils import timezone
from rest_framework.test import APITestCase

from config.security import require_secret_key
from axes.models import AccessAttempt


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
        self.assertEqual(self.login().status_code, 401)
        self.assertEqual(self.login().status_code, 401)
        third = self.login()
        self.assertEqual(third.status_code, 429)
        self.assertTrue(299 <= int(third["Retry-After"]) <= 300)
        self.assertEqual(self.login("correct-password").status_code, 429)
        self.assertEqual(AccessAttempt.objects.get().failures_since_start, 3)
        AccessAttempt.objects.update(attempt_time=timezone.now() - timedelta(minutes=6))
        response = self.login("correct-password")
        self.assertEqual(response.status_code, 200)
        self.assertIn("access", response.data)
        self.assertFalse(AccessAttempt.objects.exists())

    def test_success_resets_failures(self):
        self.login()
        self.login()
        self.assertEqual(self.login("correct-password").status_code, 200)
        self.assertEqual(self.login().status_code, 401)
        self.assertEqual(AccessAttempt.objects.get().failures_since_start, 1)

    def test_username_whitespace_cannot_bypass_lock_or_split_failure_count(self):
        self.assertEqual(self.login(username=" player ").status_code, 401)
        self.assertEqual(self.login(username="player\t").status_code, 401)
        self.assertEqual(self.login(username="player").status_code, 429)
        for username in ("player", " player ", "\tplayer\n"):
            self.assertEqual(self.login("correct-password", username=username).status_code, 429)
        self.assertEqual(AccessAttempt.objects.count(), 1)

    def test_invalid_payload_types_return_400_without_creating_attempts(self):
        for payload in ([], [1], "string", 123, True, {"username": [], "password": "wrong"},
                        {"username": "player", "password": []}, {"username": "   ", "password": "wrong"}):
            with self.subTest(payload=payload):
                response = self.client.post("/api/login/", payload, format="json")
                self.assertEqual(response.status_code, 400)
        self.assertFalse(AccessAttempt.objects.exists())

    def test_numeric_username_uses_same_lock_after_serializer_conversion(self):
        for username in (123, "123", " 123 "):
            response = self.login(username=username)
        self.assertEqual(response.status_code, 429)
        self.assertEqual(AccessAttempt.objects.count(), 1)

    def test_password_whitespace_is_not_trimmed(self):
        self.user.set_password("  correct-password  ")
        self.user.save()
        self.assertEqual(self.login("  correct-password  ").status_code, 200)

    def test_admin_and_jwt_login_share_axes_protection(self):
        self.user.is_staff = True
        self.user.save()
        for expected in (200, 200, 429):
            response = self.client.post("/admin/login/", {"username": "player", "password": "wrong"})
            self.assertEqual(response.status_code, expected)
        self.assertIn("Retry-After", response)
        self.assertEqual(self.login("correct-password").status_code, 429)

    def test_requests_during_lockout_do_not_extend_it(self):
        for _ in range(3):
            self.login()
        original_time = AccessAttempt.objects.get().attempt_time
        self.login("correct-password")
        self.assertEqual(AccessAttempt.objects.get().attempt_time, original_time)

    def test_other_accounts_and_clients_are_independent_and_forwarded_header_cannot_bypass(self):
        for _ in range(3):
            self.login()
        self.assertEqual(self.login("correct-password", HTTP_X_FORWARDED_FOR="203.0.113.1").status_code, 429)
        self.assertEqual(self.login("correct-password", REMOTE_ADDR="203.0.113.2").status_code, 200)
        self.assertEqual(self.login(username="unknown").status_code, 401)

    def test_old_failures_expire_and_invalid_payloads_do_not_count(self):
        self.login()
        attempt = AccessAttempt.objects.get()
        attempt.attempt_time -= timedelta(minutes=6)
        attempt.save()
        self.login()
        attempt = AccessAttempt.objects.get()
        self.assertEqual(attempt.failures_since_start, 1)
        self.assertEqual(self.client.post("/api/login/", {"username": "player"}).status_code, 400)
        attempt = AccessAttempt.objects.get()
        self.assertEqual(attempt.failures_since_start, 1)
