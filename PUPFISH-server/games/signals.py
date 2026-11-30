"""Invalidate snapshots for changes made by the API, admin, or model saves."""
from django.contrib.auth import get_user_model
from django.db.models import Q
from django.db.models.signals import post_delete, post_save, pre_save
from django.dispatch import receiver

from libraries.models import GamesLibrary
from user.models import Friendship
from user_platform.models import UserPlatform
from .services.recommendation_cache import invalidate_recommendations


def _friends(user_id):
    pairs = Friendship.objects.filter(
        Q(user_low_id=user_id) | Q(user_high_id=user_id), status=Friendship.Status.ACCEPTED,
    ).values_list("user_low_id", "user_high_id")
    return {high if low == user_id else low for low, high in pairs}


def _deleting_users(origin):
    user_model = get_user_model()
    if isinstance(origin, user_model):
        return {origin.pk}
    if getattr(origin, "model", None) is user_model:
        return set(origin.values_list("pk", flat=True))
    return set()


@receiver(pre_save, sender=GamesLibrary)
@receiver(pre_save, sender=UserPlatform)
def previous_owner(sender, instance, raw=False, **kwargs):
    if not raw and instance.pk:
        instance._recommendations_previous_owner = sender.objects.filter(pk=instance.pk).values_list("user_id", flat=True).first()


@receiver(post_save, sender=GamesLibrary)
@receiver(post_delete, sender=GamesLibrary)
def library_changed(sender, instance, raw=False, origin=None, **kwargs):
    if not raw:
        owners = {instance.user_id, getattr(instance, "_recommendations_previous_owner", None)} - {None}
        affected = set(owners)
        for user_id in owners:
            affected.update(_friends(user_id))
        invalidate_recommendations(affected - _deleting_users(origin))


@receiver(post_save, sender=UserPlatform)
@receiver(post_delete, sender=UserPlatform)
def platforms_changed(sender, instance, raw=False, origin=None, **kwargs):
    if not raw:
        invalidate_recommendations({instance.user_id, getattr(instance, "_recommendations_previous_owner", None)} - _deleting_users(origin))


@receiver(pre_save, sender=Friendship)
def previous_friendship(sender, instance, raw=False, **kwargs):
    instance._recommendations_previous_pair = None
    if not raw and instance.pk:
        instance._recommendations_previous_pair = sender.objects.filter(pk=instance.pk, status="accepted").values_list("user_low_id", "user_high_id").first()


@receiver(post_save, sender=Friendship)
@receiver(post_delete, sender=Friendship)
def friendship_changed(sender, instance, raw=False, origin=None, **kwargs):
    if not raw:
        affected = set(getattr(instance, "_recommendations_previous_pair", None) or ())
        if instance.status == Friendship.Status.ACCEPTED:
            affected.update((instance.user_low_id, instance.user_high_id))
        invalidate_recommendations(affected - _deleting_users(origin))


@receiver(pre_save, sender=get_user_model())
def previous_activity(sender, instance, raw=False, **kwargs):
    if not raw and instance.pk:
        instance._recommendations_was_active = sender.objects.filter(pk=instance.pk).values_list("is_active", flat=True).first()


@receiver(post_save, sender=get_user_model())
def user_changed(sender, instance, created, raw=False, **kwargs):
    if raw:
        return
    if created:
        invalidate_recommendations({instance.pk})
    elif getattr(instance, "_recommendations_was_active", instance.is_active) != instance.is_active:
        invalidate_recommendations({instance.pk} | _friends(instance.pk))
