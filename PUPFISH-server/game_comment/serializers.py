from rest_framework import serializers
from .models import GameComment
from games.catalog import canonical_game


class GameCommentSerializer(serializers.ModelSerializer):
    def validate_game(self, value):
        return canonical_game(value)

    username = serializers.CharField(source="user.username", read_only=True)
    can_delete = serializers.SerializerMethodField()

    def get_can_delete(self, obj):
        request = self.context.get("request")
        user = getattr(request, "user", None)
        return bool(user and user.is_authenticated and obj.user_id == user.pk)

    class Meta:
        model = GameComment
        fields = ["id", "game", "user", "username", "comment", "created_at", "can_delete"]
        read_only_fields = ["id", "user", "created_at"]
