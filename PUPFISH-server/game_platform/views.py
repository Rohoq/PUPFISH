from rest_framework import viewsets
from rest_framework.permissions import AllowAny
from .models import GamePlatform
from .serializers import GamePlatformSerializer
from games.catalog import canonical_game_id


class GamePlatformViewSet(viewsets.ReadOnlyModelViewSet):
    serializer_class = GamePlatformSerializer
    permission_classes = [AllowAny]

    def get_queryset(self):
        qs = GamePlatform.objects.select_related("game", "platform").all()
        game_id = self.request.query_params.get("game")
        if game_id:
            try:
                game_id = canonical_game_id(int(game_id))
            except (ValueError, TypeError):
                return qs.none()
            qs = qs.filter(game_id=game_id)
        return qs.order_by("id")
