from django.core.management.base import BaseCommand, CommandError
from requests import RequestException

from games.services.igdb import sync_games


class Command(BaseCommand):
    help = "Synchronize games, ratings, genres, themes and platforms from IGDB."

    def add_arguments(self, parser):
        parser.add_argument("--pages", type=int, default=100)
        parser.add_argument("--limit", type=int, default=100)

    def handle(self, *args, **options):
        pages, limit = options["pages"], options["limit"]
        if pages < 1 or not 1 <= limit <= 500:
            raise CommandError("pages must be positive; limit must be between 1 and 500.")

        def progress(page, total_pages, offset):
            self.stdout.write(f"Sync: page {page}/{total_pages}, offset {offset}")

        try:
            result = sync_games(pages=pages, limit=limit, progress_callback=progress)
        except (ValueError, RuntimeError, RequestException) as exc:
            raise CommandError(str(exc)) from exc
        self.stdout.write(self.style.SUCCESS(
            f"DONE — total: {result['total']}, created: {result['created']}, "
            f"updated: {result['updated']}, platforms: {result['platforms']}"
        ))
