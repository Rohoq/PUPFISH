"""Resolve retained edition IDs to the main game used by the catalog."""
from django.core.exceptions import ValidationError

from .models import Game


def canonical_game(game):
    seen = set()
    while game.canonical_game_id is not None:
        if game.pk in seen:
            raise ValidationError("Cyclic game edition relationship.")
        seen.add(game.pk)
        game = game.canonical_game
    return game


def canonical_game_id(game_id):
    game = Game.objects.filter(pk=game_id).first()
    return canonical_game(game).pk if game is not None else game_id
