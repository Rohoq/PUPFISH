import requests
from django.core.management.base import BaseCommand, CommandError

from games.services.metadata_backfill import backfill_game_metadata


class Command(BaseCommand):
    help = "Batch-update existing games' IGDB metadata and ratings without creating games."

    def add_arguments(self, parser):
        parser.add_argument("--pages", type=int, default=100)
        parser.add_argument("--limit", type=int, default=100)
        parser.add_argument("--delay", type=float, default=0.25)

    def handle(self, *args, **options):
        def progress(page, total_pages, offset):
            self.stdout.write(f"Fetch: page {page}/{total_pages}, offset {offset}")

        try:
            result = backfill_game_metadata(
                pages=options["pages"], limit=options["limit"], delay=options["delay"],
                progress_callback=progress,
            )
        except (ValueError, RuntimeError, requests.RequestException) as exc:
            raise CommandError(str(exc)) from exc
        self.stdout.write(self.style.SUCCESS(
            "DONE — " + ", ".join(f"{key}: {value}" for key, value in result.items())
        ))
