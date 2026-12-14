from django.db import IntegrityError, transaction
from django.contrib.auth import get_user_model
from rest_framework import viewsets
from rest_framework.exceptions import ValidationError
from rest_framework.response import Response
from rest_framework.permissions import IsAuthenticated
from games.catalog import canonical_game_id

from .models import GamesLibrary
from .serializers import LibrariesSerializer

User = get_user_model()


class LibrariesViewSet(viewsets.ModelViewSet):
    serializer_class = LibrariesSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        qs = GamesLibrary.objects.filter(
            user=self.request.user
        ).select_related("game").order_by("id")

        game = self.request.query_params.get("game")

        if game is not None:
            try:
                game_id = canonical_game_id(int(game))
            except (ValueError, TypeError):
                raise ValidationError(
                    {"game": "Nieprawidłowy identyfikator gry."}
                )

            qs = qs.filter(game_id=game_id)

        return qs

    def create(self, request, *args, **kwargs):
        try:
            return super().create(request, *args, **kwargs)
        except ValidationError as exc:
            if isinstance(exc.detail, dict) and "already_in_library" in exc.get_codes().get("game", []):
                return Response(
                    {**exc.detail, "code": "already_in_library"},
                    status=400,
                )
            raise

    def validate_favorite_limit(self, serializer):
        if not serializer.validated_data.get("is_favorite", False):
            return

        favorites = GamesLibrary.objects.filter(
            user=self.request.user,
            is_favorite=True,
        )

        if serializer.instance is not None:
            favorites = favorites.exclude(pk=serializer.instance.pk)

        if favorites.count() >= 3:
            raise ValidationError({
                "is_favorite": "Możesz mieć maksymalnie 3 ulubione gry."
            })

    def perform_create(self, serializer):
        try:
            with transaction.atomic():
                User.objects.select_for_update().get(
                    pk=self.request.user.pk
                )

                self.validate_favorite_limit(serializer)
                serializer.save(user=self.request.user)

        except IntegrityError:
            if GamesLibrary.objects.filter(
                user=self.request.user,
                game=serializer.validated_data["game"],
            ).exists():
                raise ValidationError(
                    {"game": "Ta gra jest już w Twojej bibliotece."},
                    code="already_in_library",
                )
            raise

    @transaction.atomic
    def perform_update(self, serializer):
        User.objects.select_for_update().get(
            pk=self.request.user.pk
        )

        self.validate_favorite_limit(serializer)
        serializer.save()