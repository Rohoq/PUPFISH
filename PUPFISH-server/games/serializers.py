from rest_framework import serializers
from .models import Game, Genre, Theme
from .ratings import community_rating_summary, igdb_rating_out_of_ten


class GenreSerializer(serializers.ModelSerializer):
    class Meta:
        model = Genre
        fields = ["id", "igdb_id", "name"]


class ThemeSerializer(serializers.ModelSerializer):
    class Meta:
        model = Theme
        fields = ["id", "igdb_id", "name"]


class GameSerializer(serializers.ModelSerializer):
    genres = serializers.SerializerMethodField()
    themes = serializers.SerializerMethodField()
    critic_rating = serializers.SerializerMethodField()
    critic_rating_count = serializers.IntegerField(source="aggregated_rating_count", read_only=True)
    igdb_user_rating = serializers.SerializerMethodField()
    igdb_user_rating_count = serializers.IntegerField(source="rating_count", read_only=True)
    community_rating = serializers.SerializerMethodField()
    community_rating_count = serializers.SerializerMethodField()

    def get_genres(self, obj):
        return GenreSerializer(obj.genres.all(), many=True).data if obj.pk is not None else []

    def get_themes(self, obj):
        return ThemeSerializer(obj.themes.all(), many=True).data if obj.pk is not None else []

    def get_critic_rating(self, obj):
        return igdb_rating_out_of_ten(obj.aggregated_rating, obj.aggregated_rating_count)

    def get_igdb_user_rating(self, obj):
        return igdb_rating_out_of_ten(obj.rating, obj.rating_count)

    def get_community_rating(self, obj):
        average, _ = community_rating_summary(obj)
        return round(average, 1) if average is not None else None

    def get_community_rating_count(self, obj):
        _, count = community_rating_summary(obj)
        return count

    class Meta:
        model = Game
        fields = "__all__"
