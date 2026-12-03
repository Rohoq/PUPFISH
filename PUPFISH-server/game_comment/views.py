from rest_framework import viewsets
from api.permissions import IsOwnerOrReadOnly
from .models import GameComment
from .serializers import GameCommentSerializer
from games.catalog import canonical_game_id


class GameCommentViewSet(viewsets.ModelViewSet):
    serializer_class = GameCommentSerializer
    permission_classes = [IsOwnerOrReadOnly]

    def get_queryset(self):
        qs = GameComment.objects.select_related("user", "game").all()
        game_id = self.request.query_params.get("game")
        if game_id:
            try:
                game_id = canonical_game_id(int(game_id))
            except (ValueError, TypeError):
                return qs.none()
            qs = qs.filter(game_id=game_id)
        return qs.order_by("created_at", "id")

    def perform_create(self, serializer):
        serializer.save(user=self.request.user)
