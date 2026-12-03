from django.core.exceptions import ImproperlyConfigured


def require_secret_key(value):
    if (
        not value or len(value) < 50 or len(set(value)) < 5
        or value.startswith("django-insecure-")
    ):
        raise ImproperlyConfigured(
            "Set SECRET_KEY to a randomly generated secret of at least 50 characters."
        )
    return value
