from rest_framework import serializers
from .models import GamesLibrary
from games.catalog import canonical_game
from django.db.models import Q


class LibrariesSerializer(serializers.ModelSerializer):
    def validate_game(self, value):
        return canonical_game(value)

    def validate(self, attrs):
        request = self.context.get("request")
        user = getattr(request, "user", None)
        game = attrs.get("game", getattr(self.instance, "game", None))
        if user and user.is_authenticated and game is not None:
            game = canonical_game(game)
            existing = GamesLibrary.objects.filter(user=user).filter(
                Q(game=game) | Q(game__canonical_game=game)
            )
            if self.instance is not None:
                existing = existing.exclude(pk=self.instance.pk)
            if existing.exists():
                raise serializers.ValidationError(
                    {"game": "Ta gra jest już w Twojej bibliotece."},
                    code="already_in_library",
                )
        return attrs

    game_name = serializers.CharField(source="game.name", read_only=True)

    game_release_date = serializers.DateField(
        source="game.release_date", read_only=True
    )

    game_cover_url = serializers.URLField(
        source="game.cover_url", read_only=True, allow_null=True
    )

    class Meta:
        model = GamesLibrary
        fields = [
            "id",
            "user",
            "game",
            "game_name",
            "game_release_date",
            "game_cover_url",
            "rating",
            "state",
            "is_favorite",
        ]

        read_only_fields = [
            "id",
            "user",
            "game_name",
            "game_release_date",
            "game_cover_url",
        ]
