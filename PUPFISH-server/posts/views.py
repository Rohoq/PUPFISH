from django.db.models import Count
from rest_framework import viewsets
from api.permissions import IsOwnerOrReadOnly
from .models import Post
from .serializers import PostSerializer
from games.catalog import canonical_game_id


class PostViewSet(viewsets.ModelViewSet):
    serializer_class = PostSerializer
    permission_classes = [IsOwnerOrReadOnly]

    def get_queryset(self):
        qs = Post.objects.select_related("user", "game").annotate(
            comments_count=Count("postcomment")
        )
        game_id = self.request.query_params.get("game")
        if game_id:
            try:
                game_id = canonical_game_id(int(game_id))
            except (ValueError, TypeError):
                return qs.none()
            qs = qs.filter(game_id=game_id)
        return qs.order_by("-created_at")

    def perform_create(self, serializer):
        serializer.save(user=self.request.user)
