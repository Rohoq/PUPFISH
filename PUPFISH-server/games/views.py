import requests
import hashlib
from django.db import models
from django.core.cache import cache
from django.http import HttpResponse, HttpResponseRedirect
from django.shortcuts import get_object_or_404
from rest_framework import filters, generics, serializers, status
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import Game
from .serializers import GameSerializer
from .catalog import canonical_game
from .ratings import with_game_ratings
from .services.recommendation_cache import cached_recommendations
from .services.igdb import fetch_game_cover_from_igdb, fetch_game_metadata_from_igdb
from .services.steam import STEAM_NEWS_LANGUAGE, fetch_game_news


class GameListView(generics.ListAPIView):
    serializer_class = GameSerializer
    permission_classes = [AllowAny]

    filter_backends = [filters.SearchFilter]
    search_fields = ["name", "edition_aliases__name"]

    def get_queryset(self):
        return with_game_ratings(Game.objects.filter(canonical_game__isnull=True)).order_by("id")

    def filter_queryset(self, queryset):
        queryset = super().filter_queryset(queryset)

        # Optional free-text filter across the same genre and theme taxonomy
        # used by recommendation matching.
        tag = self.request.query_params.get("tag", "").strip()
        if tag:
            queryset = queryset.filter(
                models.Q(genres__name__icontains=tag)
                | models.Q(themes__name__icontains=tag)
            ).distinct()

        if self.request.query_params.get("top") == "10":
            # Only Pupfish votes determine the community ranking.
            return queryset.filter(community_rating__isnull=False, community_rating_count__gt=0).order_by(
                "-community_rating", "-community_rating_count", "id"
            )[:10]

        sort = self.request.query_params.get("sort")
        order = self.request.query_params.get("order", "desc")

        # Kierunek sortowania ocen
        prefix = "" if order == "asc" else "-"

        if sort == "critics":
            return queryset.filter(aggregated_rating_count__gt=0).order_by(
                f"{prefix}aggregated_rating", "-aggregated_rating_count", "id"
            )

        if sort == "players":
            return queryset.filter(community_rating__isnull=False, community_rating_count__gt=0).order_by(
                f"{prefix}community_rating", "-community_rating_count", "id"
            )

        return queryset

class GameDetailView(generics.RetrieveAPIView):
    serializer_class = GameSerializer
    permission_classes = [AllowAny]

    def get_queryset(self):
        return with_game_ratings()

    def get_object(self):
        game = super().get_object()
        if game.canonical_game_id is None:
            return game
        return get_object_or_404(self.get_queryset(), pk=canonical_game(game).pk)


class RecommendationsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        try:
            limit = int(request.query_params.get("limit", "10"))
        except (ValueError, TypeError):
            limit = 0
        if not 1 <= limit <= 50:
            return Response({"detail": "Parametr limit musi być liczbą od 1 do 50."}, status=status.HTTP_400_BAD_REQUEST)
        snapshot, recommendations, cache_status = cached_recommendations(request.user, limit)
        games = [game for game, _ in recommendations]
        results = GameSerializer(games, many=True, context={"request": request}).data
        for result, (_, reason) in zip(results, recommendations):
            result["recommendation_reason"] = reason
        return Response({
            "count": len(results), "personalized": snapshot.personalized, "results": results,
            "status": cache_status, "generated_at": snapshot.generated_at,
            "retry_after": 3 if cache_status != "ready" else None,
        })


class GameNewsView(APIView):
    permission_classes = [AllowAny]

    def get(self, request, pk):
        game = canonical_game(get_object_or_404(Game, pk=pk))
        if not game.steam_app_id:
            return Response(
                {"detail": "Ta gra nie ma przypisanego Steam App ID."},
                status=status.HTTP_404_NOT_FOUND,
            )

        try:
            count = int(request.query_params.get("count", "10"))
        except ValueError:
            return Response(
                {"detail": "Parametr 'count' musi być liczbą od 1 do 100."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if not 1 <= count <= 100:
            return Response(
                {"detail": "Parametr 'count' musi być liczbą od 1 do 100."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            news = cache.get_or_set(
                f"steam-news:rss:{STEAM_NEWS_LANGUAGE}:{game.steam_app_id}:{count}",
                lambda: fetch_game_news(game.steam_app_id, count=count),
                timeout=300,
            )
        except (requests.RequestException, ValueError):
            return Response(
                {"detail": "Nie udało się pobrać newsów ze Steam."},
                status=status.HTTP_502_BAD_GATEWAY,
            )

        return Response(
            {
                "game": game.name,
                "steam_app_id": game.steam_app_id,
                "news": news,
            }
        )


class GameThumbnailView(APIView):
    permission_classes = [AllowAny]

    def get(self, request, pk=None):
        size = request.query_params.get("size", "cover_big")
        game = None
        game_name = None

        if pk is not None:
            game = get_object_or_404(Game, pk=pk)
            game_name = game.name
        else:
            game_id = request.query_params.get("id")
            if game_id:
                game = get_object_or_404(Game, pk=game_id)
                game_name = game.name
            else:
                game_name = request.query_params.get("name")
                if not game_name:
                    return Response(
                        {"error": "Wymagany jest parametr 'pk', 'id' lub 'name'."},
                        status=status.HTTP_400_BAD_REQUEST,
                    )
                game = Game.objects.filter(name__iexact=game_name).first()

        if game is not None:
            game = canonical_game(game)
            game_name = game.name

        # 1. Sprawdź, czy miniatura jest już zapisana w bazie dla domyślnego rozmiaru
        cover_url = None
        if game and game.cover_url and size == "cover_big":
            cover_url = game.cover_url

        # 2. Jeśli brakuje miniatury lub steam_app_id, pobierz metadane z IGDB API
        if not cover_url or (game and not game.steam_app_id):
            metadata_key = "igdb-metadata:" + hashlib.sha256(
                f"{game_name.casefold()}\0{size}".encode()
            ).hexdigest()
            metadata = cache.get(metadata_key)
            if metadata is None:
                metadata = fetch_game_metadata_from_igdb(game_name, size=size)
                found = metadata.get("cover_url") or metadata.get("steam_app_id")
                cache.set(metadata_key, metadata, timeout=3600 if found else 300)
            if not cover_url and metadata.get("cover_url"):
                cover_url = metadata["cover_url"]

            if game:
                update_fields = []
                if cover_url and size == "cover_big" and not game.cover_url:
                    game.cover_url = cover_url
                    update_fields.append("cover_url")
                if metadata.get("steam_app_id") and not game.steam_app_id:
                    game.steam_app_id = metadata["steam_app_id"]
                    update_fields.append("steam_app_id")
                if update_fields:
                    game.save(update_fields=update_fields)

        if not cover_url:
            return Response(
                {"detail": f"Nie znaleziono miniaturki dla gry '{game_name}'."},
                status=status.HTTP_404_NOT_FOUND,
            )

        # 3. Opcja format=json - zwrócenie adresu URL jako JSON
        if request.query_params.get("format") == "json":
            return Response(
                {
                    "thumbnail_url": cover_url,
                    "game": game_name,
                    "steam_app_id": game.steam_app_id if game else None,
                }
            )

        # 4. Opcja redirect=true - bezpośrednie przekierowanie HTTP 302 do pliku w CDN
        if request.query_params.get("redirect") in ("true", "1"):
            return HttpResponseRedirect(cover_url)

        # 5. Domyślnie: bezpośrednie serwowanie zawartości pliku obrazka (stream/proxy)
        image_key = "cover-image:" + hashlib.sha256(cover_url.encode()).hexdigest()
        cached_image = cache.get(image_key)
        if cached_image is not None:
            content, content_type = cached_image
            response = HttpResponse(content, content_type=content_type)
            response["Cache-Control"] = "public, max-age=86400"
            return response
        try:
            img_res = requests.get(cover_url, timeout=10)
            if img_res.status_code == 200:
                content_type = img_res.headers.get("Content-Type", "image/jpeg")
                # Bound memory use for unusually large upstream files.
                if len(img_res.content) <= 512 * 1024:
                    cache.set(image_key, (img_res.content, content_type), timeout=86400)
                response = HttpResponse(img_res.content, content_type=content_type)
                response["Cache-Control"] = "public, max-age=86400"
                return response
            else:
                return HttpResponseRedirect(cover_url)
        except requests.RequestException:
            return HttpResponseRedirect(cover_url)

class RankingGameSerializer(serializers.ModelSerializer):
    class Meta:
        model = Game
        fields = ["id", "name", "release_date", "rating", "rating_count", "cover_url"]


class TopRatedView(generics.ListAPIView):
    serializer_class = RankingGameSerializer
    permission_classes = [AllowAny]
    pagination_class = None

    def get_queryset(self):
        return Game.objects.filter(
            canonical_game__isnull=True,   # bez duplikatów edycji
            rating__isnull=False,
            rating_count__gte=50,          # odsiewa gry z garstką ocen
        ).order_by("-rating", "-rating_count", "id")[:50]
