from django.db.models.signals import post_save
from django.dispatch import receiver

from libraries.models import GamesLibrary
from posts.models import Post
from post_comment.models import PostComment
from user.models import Friendship

from .services import unlock_achievements


@receiver(post_save, sender=GamesLibrary)
def library_changed(sender, instance, raw=False, **kwargs):
    if not raw:
        unlock_achievements(instance.user_id)


@receiver(post_save, sender=Post)
def post_changed(sender, instance, raw=False, **kwargs):
    if not raw:
        unlock_achievements(instance.user_id)


@receiver(post_save, sender=PostComment)
def comment_changed(sender, instance, raw=False, **kwargs):
    if not raw:
        unlock_achievements(instance.user_id)


@receiver(post_save, sender=Friendship)
def friendship_changed(sender, instance, raw=False, **kwargs):
    if not raw and instance.status == Friendship.Status.ACCEPTED:
        unlock_achievements(instance.user_low_id)
        unlock_achievements(instance.user_high_id)