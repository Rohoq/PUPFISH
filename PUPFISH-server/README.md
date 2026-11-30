# Backend

## Main games and special editions

The catalog, search, top-ten ranking and recommendations contain main game
entries. Imports exclude IGDB editions using `version_parent = null` as
[documented by IGDB](https://api-docs.igdb.com/#search-games-but-exclude-versions-editions).
Words such as Ultimate or Deluxe alone never decide whether a title is hidden.

Existing source-confirmed editions are retained as aliases with
`Game.canonical_game`. Old game IDs resolve to the main game across detail,
library writes, comments, posts, news, thumbnails and platforms. Searching an
edition's name returns its main game once. New library writes through an edition
ID cannot create another entry for the same main game.

Review the consolidation plan, then apply it:

```shell
python manage.py deduplicate_game_editions
python manage.py deduplicate_game_editions --apply
```

The command identifies existing IGDB IDs and safely resolves unique legacy
names, follows source parent relationships, and creates a missing main entry
from its own source metadata. Unresolvable or cyclic relationships abort before
changes. Edition aliases retain their original metadata. Posts and comments
keep their IDs; library entries move to the main game with their status and
rating. If an account owns both versions, its existing main-game rating and
status win; an empty main-game rating may inherit the edition's rating.

`GameEditionMerge.snapshot` preserves the original edition and every moved or
conflicting library entry before a duplicate row is removed. These records can
be inspected in Django admin as read-only history. IGDB scores are not combined
across editions. Applying the command again preserves prior history and can
collect any references created by a legacy client after the earlier cleanup.

## Recommendations and rating sources

`GET /api/recommendations/?limit=10` requires authentication and returns
`{count, personalized, results}`. Each result includes a `recommendation_reason`.
The optional limit accepts 1–50. Candidates exclude the user's library and
respect selected platforms. Genre/theme similarity to highly rated games is
the main signal; unrated completed/playing games contribute less. Low ratings
reduce affinity, while a dropped status alone is neutral. Accepted, active
friends' high ratings add a small bonus. With little preference data, the
endpoint uses general ratings with vote-count smoothing and marks the result
as not personalized. Scores are recomputed from current library entries.
The initial score combines 70% feature affinity, 25% smoothed quality and a 5%
friend bonus. Preference confidence keeps an isolated unrated status weaker
than an explicit favorite. Negative ratings also count as personalization.

`GET /api/games/`, `GET /api/games/<id>/`, and recommendations expose:

- `critic_rating`, `critic_rating_count`: IGDB external critics, normalized to 0–10.
- `community_rating`, `community_rating_count`: mean of non-null 1–10 ratings in active Pupfish users' libraries.
- `igdb_user_rating`, `igdb_user_rating_count`: IGDB's own audience, normalized to 0–10.

No votes are represented as `null` and count `0`. Legacy raw `rating` and
`aggregated_rating` fields remain on IGDB's 0–100 scale. The top-ten ranking
(`GET /api/games/?top=10`) uses only active Pupfish users' non-null library
ratings: average descending, vote count descending, then local ID for stable
ties. Games without Pupfish votes are excluded; there is no IGDB fallback.
Search filters are applied before the top-ten limit. Each new request reflects
current ratings, including changed or removed votes.
The source meanings follow the [IGDB game schema](https://api-docs.igdb.com/#game).

Apply migrations, then synchronize metadata to populate genres, themes and
stable IGDB IDs (existing local IDs are preserved when a unique legacy name
can be matched safely):

```shell
python manage.py migrate
python manage.py seed_igdb --pages 100 --limit 100
```

To enrich a large existing catalog efficiently, fetch and apply metadata in
batches instead. This updates existing games only, preserves local IDs, covers,
platforms and library links, and safely skips ambiguous names:

```shell
python manage.py backfill_game_metadata --pages 30 --limit 500
```

The command fetches all requested pages before writing, then atomically updates
matched games, ratings and taxonomy relations with bulk operations. Its summary
distinguishes fetched source games from matched local games.

`seed_igdb` and the daily Celery job use the same synchronization service.
The recommendation endpoint reads the local database and makes no IGDB calls.

## Profiles and friends

Apply the migration before running the updated API:

```shell
python manage.py migrate
```

`user_friendship` stores one ordered pair of users, the sender, creation time,
and `pending` / `accepted` status. Database constraints prevent duplicate or
reversed pairs, self invitations and senders outside the pair.

- `GET /api/users/?search=<username>&page=1`: authenticated, paginated username search (at least two characters).
- `GET /api/users/<id>/`: public profile with username and library/friend counts; no email or account permissions.
- `GET /api/users/<id>/library/?page=1`: public, read-only library with ratings and statuses.
- `GET /api/users/me/`, `PATCH /api/users/me/` with `{"username": "new_name"}`: own profile and unique login name.
- `GET /api/users/friends/?status=accepted&page=1`: own friends. For requests use `status=pending&direction=incoming` or `outgoing`.
- `POST /api/users/<id>/friendship/`: invite the user.
- `PATCH /api/users/<id>/friendship/` with `{"action": "accept"}`: recipient accepts.
- `DELETE /api/users/<id>/friendship/`: cancel, reject, or remove the relationship as either participant.

Registration accepts an omitted or blank `username` and returns a randomly
generated unique name. Existing usernames and login behavior remain supported.
Renaming a profile also changes its login name; relationships, posts, comments
and libraries continue to use the stable user ID. Profile pictures are not stored.

Run the backend tests on an isolated in-memory SQLite database:

```shell
python manage.py test --settings=config.test_settings
```

## Daily IGDB sync and Steam news

Celery Beat synchronizes the game catalog from IGDB daily at 02:00 UTC. Steam news is fetched on demand from Steam's API and is not stored in the database.

The public news endpoint is `GET /api/games/<game_id>/news/?count=10`. The optional `count` parameter accepts values from 1 to 100.

Run Redis and set `CELERY_BROKER_URL`, `CLIENT_ID`, and `CLIENT_SECRET`. From this directory, run one Celery worker and one Beat process:

```shell
celery -A config worker --loglevel=INFO
celery -A config beat --loglevel=INFO
```

Run only one Celery Beat instance per environment to avoid queueing duplicate sync tasks.
