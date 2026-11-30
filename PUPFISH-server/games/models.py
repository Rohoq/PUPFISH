from django.db import models


class Genre(models.Model):
    igdb_id = models.PositiveIntegerField(unique=True)
    name = models.CharField(max_length=255)

    def __str__(self):
        return self.name


class Theme(models.Model):
    igdb_id = models.PositiveIntegerField(unique=True)
    name = models.CharField(max_length=255)

    def __str__(self):
        return self.name


class Game(models.Model):
    igdb_id = models.PositiveIntegerField(null=True, blank=True, unique=True)
    name = models.CharField(max_length=255)
    release_date = models.DateField()
    rating = models.FloatField(null=True, blank=True)
    rating_count = models.IntegerField(default=0)
    aggregated_rating = models.FloatField(default=0)
    aggregated_rating_count = models.IntegerField(default=0)
    steam_app_id = models.CharField(max_length=50, null=True, blank=True, db_index=True)
    cover_url = models.URLField(max_length=500, null=True, blank=True)
    genres = models.ManyToManyField(Genre, blank=True, related_name="games")
    themes = models.ManyToManyField(Theme, blank=True, related_name="games")

    def __str__(self):
        return self.name
