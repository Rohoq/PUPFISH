"""Isolated local tests; never connect the test runner to the configured server."""
import os

os.environ.setdefault("DATABASE_URL", "sqlite:///:memory:")
os.environ.setdefault("SECRET_KEY", "test-only-key-not-for-production-0123456789-abcdefghijklmno")

from .settings import *  # noqa: F403, E402

DATABASES = {"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": ":memory:"}}
PASSWORD_HASHERS = ["django.contrib.auth.hashers.MD5PasswordHasher"]
RECOMMENDATIONS_QUEUE_ENABLED = False
# Each cache behavior test opts in to an isolated cache explicitly.
CACHES = {"default": {"BACKEND": "django.core.cache.backends.dummy.DummyCache"}}
