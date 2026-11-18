from rest_framework import serializers
from .models import PostComment


class PostCommentSerializer(serializers.ModelSerializer):
    username = serializers.CharField(source="user.username", read_only=True)
    can_delete = serializers.SerializerMethodField()

    def get_can_delete(self, obj):
        request = self.context.get("request")
        user = getattr(request, "user", None)
        return bool(user and user.is_authenticated and obj.user_id == user.pk)

    class Meta:
        model = PostComment
        fields = ["id", "post", "user", "username", "comment", "created_at", "can_delete"]
        read_only_fields = ["id", "user", "created_at"]
