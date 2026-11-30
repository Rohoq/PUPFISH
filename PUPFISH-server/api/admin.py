from django.contrib import admin
from games.models import Game, GameEditionMerge, Genre, Theme, UserRecommendations
from platforms.models import Platform
from game_platform.models import GamePlatform
from game_comment.models import GameComment
from posts.models import Post
from post_comment.models import PostComment
from libraries.models import GamesLibrary
from user.models import Friendship, User
from user_platform.models import UserPlatform

admin.site.register(Game)
admin.site.register(Genre)
admin.site.register(Theme)
admin.site.register(Platform)
admin.site.register(User)
admin.site.register(Friendship)
admin.site.register(GameComment)
admin.site.register(UserPlatform)
admin.site.register(GamePlatform)
admin.site.register(GamesLibrary)
admin.site.register(Post)
admin.site.register(PostComment)


@admin.register(GameEditionMerge)
class GameEditionMergeAdmin(admin.ModelAdmin):
    list_display = ("edition", "canonical_game", "created_at")
    readonly_fields = ("edition", "canonical_game", "snapshot", "created_at", "updated_at")

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return False


# Register your models here.


@admin.register(UserRecommendations)
class UserRecommendationsAdmin(admin.ModelAdmin):
    list_display = ("user", "generated_at", "revision", "generated_revision", "refresh_after")
    readonly_fields = (
        "user", "items", "personalized", "generated_at", "revision", "generated_revision",
        "refresh_after", "queued_until", "lease_token", "lease_expires_at",
    )

    def has_add_permission(self, request):
        return False
