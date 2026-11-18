"""Add repeatable demo community data without modifying the game catalog."""

import hashlib
import json
import random
import secrets
from datetime import timedelta

from django.contrib.auth import get_user_model
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction
from django.utils import timezone

from games.models import Game
from libraries.models import GamesLibrary
from game_comment.models import GameComment
from posts.models import Post
from post_comment.models import PostComment


NAMES = [
    "NocnyGracz", "PixelowaMaja", "RPGWloczega", "KawaIPad",
    "RetroLis", "ZuziaQuest", "PanCheckpoint", "Koperacja",
    "OlaNaSzlaku", "SavePoint", "MatiOdStrategii", "SpokojnyBoss",
]
COMMENTS = [
    "Najbardziej doceniam klimat. To jeden z tych tytułów, do których chętnie wracam po przerwie.",
    "Pierwsze godziny miałem dość spokojne, ale potem trudno było odłożyć pada. Polecam dać tej grze trochę czasu.",
    "Gram bez pośpiechu i zaglądam w każdy zakamarek. Odkrywanie wszystkiego samemu daje sporo frajdy.",
    "Bardzo przyjemna rozgrywka, choć kilka momentów wymagało ode mnie więcej cierpliwości. Ogólnie udany zakup.",
    "W końcu nadrobiłam ten tytuł. Rozumiem już, skąd tyle dyskusji wokół niego. Mam ochotę na kolejne podejście.",
    "Dla mnie mocna pozycja, ale nie bez wad. Czasem tempo siada, za to najlepsze fragmenty wynagradzają przestoje.",
    "Dobrze się bawię, szczególnie podczas krótszych wieczornych sesji. Zdecydowanie zostaje w mojej bibliotece.",
    "Nie wszystko trafiło w mój gust, ale doceniam pomysł i wykonanie. Warto sprawdzić samemu, zamiast sugerować się samą oceną.",
    "Zaczęłam niedawno i na razie jestem pozytywnie zaskoczona. Zobaczymy, czy do końca utrzyma ten poziom.",
    "Przy drugim podejściu zauważyłem sporo rzeczy, które wcześniej przegapiłem. Lubię takie powroty do znanych gier.",
    "Solidny tytuł na dłużej. Szkoda tylko, że nie mam ostatnio więcej czasu na granie.",
    "Kilka fragmentów mnie zmęczyło, ale całość wspominam dobrze. Chętnie przeczytam, co najbardziej podobało się innym.",
]
TOPICS = [
    ("Wasze pierwsze wrażenia", "Jak wspominacie początek gry? Co Was najbardziej zachęciło do dalszego grania? Ja staram się unikać poradników i odkrywać wszystko we własnym tempie."),
    ("Warto wrócić po przerwie?", "Mam ochotę wrócić do tego tytułu po dłuższej przerwie. Zaczynacie wtedy od nowa czy kontynuujecie stary zapis? Chętnie poznam Wasze doświadczenia."),
    ("Porady na start bez spoilerów", "Zakładam wątek z poradami dla nowych graczy. Co warto wiedzieć przed pierwszym uruchomieniem? Proszę bez zdradzania fabuły i ważnych niespodzianek."),
    ("Gracie dokładnie czy prosto do celu?", "Zauważyłam, że poświęcam mnóstwo czasu na sprawdzanie każdego szczegółu. Wolicie spokojną eksplorację czy skupienie na głównym celu?"),
]
REPLIES = [
    "Ja zdecydowanie wolę grać we własnym tempie. Gdy próbuję zrobić wszystko naraz, szybko tracę ochotę na dalszą zabawę.",
    "Najlepiej zacząć bez poradnika, a dopiero później sprawdzić pominięte rzeczy. Pierwsze podejście ma się tylko raz.",
    "Mam podobne doświadczenia. Po przerwie zwykle zaczynam nowy zapis, żeby przypomnieć sobie sterowanie i zasady.",
    "Dużo zależy od ilości wolnego czasu. W tygodniu gram krótko, a w weekend mogę pozwolić sobie na spokojniejsze odkrywanie.",
    "Dzięki za ten wątek! Właśnie planuję pierwsze podejście i takie wskazówki bez spoilerów bardzo mi pomagają.",
    "U mnie sprawdza się robienie przerw i granie wtedy, kiedy faktycznie mam ochotę. Nie traktuję ukończenia gry jak obowiązku.",
]


def catalog_hash():
    digest = hashlib.sha256()
    for row in Game.objects.order_by("id").values().iterator():
        digest.update(json.dumps(row, sort_keys=True, default=str).encode())
    return digest.hexdigest()


class Command(BaseCommand):
    help = "Create demo users, library ratings, game comments and forum discussions."

    @transaction.atomic
    def handle(self, *args, **options):
        before = catalog_hash()
        popular = list(Game.objects.order_by("-rating_count", "id")[:20])
        top = list(Game.objects.filter(rating__isnull=False).order_by("-rating", "-rating_count", "id")[:10])
        games = list({game.pk: game for game in popular + top}.values())
        if not games:
            raise CommandError("No existing games. Nothing was created.")

        User = get_user_model()
        rng = random.Random(20261118)
        password = secrets.token_urlsafe(16)
        now = timezone.now()
        users = []
        counts = dict(users=0, ratings=0, game_comments=0, posts=0, post_comments=0)
        for name in NAMES:
            user, created = User.objects.get_or_create(
                username=f"demo_{name}",
                defaults={"email": f"{name.lower()}@example.invalid", "first_name": "Demo"},
            )
            if created:
                user.set_password(password)
                user.save(update_fields=["password"])
                counts["users"] += 1
            elif user.email != f"{name.lower()}@example.invalid" or user.first_name != "Demo":
                raise CommandError(f"Username collision: {user.username}. No changes saved.")
            users.append(user)

        for i, game in enumerate(games):
            for j in range(6):
                user = users[(i + j) % len(users)]
                _, created = GamesLibrary.objects.get_or_create(
                    user=user, game=game,
                    defaults={"rating": rng.choice([6, 7, 7, 8, 8, 9, 9, 10]),
                              "state": rng.choice(["playing", "completed", "completed", "dropped"])},
                )
                counts["ratings"] += created
                if j < 4:
                    comment, created = GameComment.objects.get_or_create(
                        user=user, game=game, comment=COMMENTS[(i + j) % len(COMMENTS)],
                    )
                    if created:
                        GameComment.objects.filter(pk=comment.pk).update(
                            created_at=now - timedelta(days=rng.randint(0, 28), hours=rng.randint(1, 23)),
                        )
                        counts["game_comments"] += 1

        for i in range(12):
            game = games[i % len(games)]
            title, content = TOPICS[i % len(TOPICS)]
            post, created = Post.objects.get_or_create(
                user=users[i], game=game, title=f"{game.name} — {title}",
                defaults={"content": content},
            )
            posted_at = now - timedelta(days=12-i, hours=i)
            if created:
                Post.objects.filter(pk=post.pk).update(created_at=posted_at)
                counts["posts"] += 1
            for j in range(3):
                comment, created = PostComment.objects.get_or_create(
                    post=post, user=users[(i+j+1) % len(users)],
                    comment=REPLIES[(i+j) % len(REPLIES)],
                )
                if created:
                    PostComment.objects.filter(pk=comment.pk).update(
                        created_at=posted_at + timedelta(hours=j+1),
                    )
                    counts["post_comments"] += 1

        if catalog_hash() != before:
            raise CommandError("Game catalog changed; rolling back demo data.")
        self.stdout.write(self.style.SUCCESS(json.dumps(counts)))
        self.stdout.write("Game catalog unchanged (SHA-256 verified).")
        if counts["users"]:
            self.stdout.write(f"New demo account password: {password}")
            self.stdout.write("Example login: demo_NocnyGracz")
