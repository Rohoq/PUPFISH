import json

import requests
from django.core.management.base import BaseCommand, CommandError

from games.services.edition_merge import deduplicate_game_editions


class Command(BaseCommand):
    help = "Plan or consolidate IGDB-confirmed game editions, retaining merge history."

    def add_arguments(self, parser):
        parser.add_argument("--apply", action="store_true", help="Apply the reviewed consolidation plan.")
        parser.add_argument("--batch-size", type=int, default=500)
        parser.add_argument("--delay", type=float, default=0.25)

    def handle(self, *args, **options):
        def progress(stage, current, total):
            self.stdout.write(f"{stage}: {current}/{total}")

        try:
            result = deduplicate_game_editions(
                apply=options["apply"], batch_size=options["batch_size"],
                delay=options["delay"], progress_callback=progress,
            )
        except (ValueError, RuntimeError, requests.RequestException) as exc:
            raise CommandError(str(exc)) from exc
        for item in result["plan"]:
            self.stdout.write(
                f"{item['edition_id']}: {item['edition_name']} -> {item['canonical_name']} "
                f"[libraries moved={item['library_moved']}, conflicts={item['library_conflicts']}, "
                f"posts={item['posts_moved']}, comments={item['comments_moved']}]"
            )
        self.stdout.write(("APPLIED " if result["apply"] else "DRY RUN ") + json.dumps(result["summary"], sort_keys=True))
