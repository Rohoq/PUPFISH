from django.db import IntegrityError, transaction
from rest_framework import viewsets
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.permissions import IsAuthenticated
from games.catalog import canonical_game_id

from .models import GamesLibrary
from .serializers import LibrariesSerializer


class LibrariesViewSet(viewsets.ModelViewSet):
    serializer_class = LibrariesSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        qs = GamesLibrary.objects.filter(user=self.request.user).select_related("game").order_by("id")
        game = self.request.query_params.get("game")
        if game is not None:
            try:
                game_id = canonical_game_id(int(game))
            except (ValueError, TypeError):
                raise ValidationError({"game": "Nieprawidłowy identyfikator gry."})
            qs = qs.filter(game_id=game_id)
        return qs

    def create(self, request, *args, **kwargs):
        try:
            return super().create(request, *args, **kwargs)
        except ValidationError as exc:
            if isinstance(exc.detail, dict) and "already_in_library" in exc.get_codes().get("game", []):
                return Response({**exc.detail, "code": "already_in_library"}, status=400)
            raise

    def perform_create(self, serializer):
        try:
            with transaction.atomic():
                serializer.save(user=self.request.user)
        except IntegrityError:
            # A concurrent request may have inserted the same entry after validation.
            if GamesLibrary.objects.filter(user=self.request.user, game=serializer.validated_data["game"]).exists():
                raise ValidationError(
                    {"game": "Ta gra jest już w Twojej bibliotece."}, code="already_in_library",
                )
            raise

    @transaction.atomic
    def perform_update(self, serializer):
        serializer.save()
