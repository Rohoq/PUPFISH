from rest_framework import serializers
from .models import Post
from games.catalog import canonical_game


class PostSerializer(serializers.ModelSerializer):
    def validate_game(self, value):
        return canonical_game(value)

    username = serializers.CharField(source="user.username", read_only=True)
    can_delete = serializers.SerializerMethodField()
    comments_count = serializers.IntegerField(read_only=True)

    def get_can_delete(self, obj):
        request = self.context.get("request")
        user = getattr(request, "user", None)
        return bool(user and user.is_authenticated and obj.user_id == user.pk)

    game_name = serializers.CharField(source="game.name", read_only=True)  # popraw na faktyczne pole w Game (title/name)

    class Meta:
        model = Post
        fields = ["id", "title", "content", "game", "game_name", "user",
                  "username", "created_at", "can_delete", "comments_count"]
        read_only_fields = ["id", "user", "created_at"]
