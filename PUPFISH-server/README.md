# Backend

## Reset hasła

API wysyła wiadomości resetujące przez Gmail SMTP. W środowisku serwera ustaw:

- `EMAIL_HOST` — host SMTP; dla Gmaila `smtp.gmail.com`.
- `EMAIL_PORT` — port SMTP; dla Gmaila `587`.
- `EMAIL_USE_TLS` — `True`.
- `EMAIL_HOST_USER` — adres konta Gmail używanego do wysyłki.
- `EMAIL_HOST_PASSWORD` — hasło aplikacji Google, nie zwykłe hasło do konta.
- `DEFAULT_FROM_EMAIL` — adres nadawcy; ustaw taki sam jak `EMAIL_HOST_USER`.
- `PASSWORD_RESET_URL` — opcjonalny adres strony formularza; domyślnie `https://pupfish.onrender.com/reset-password/`.

Link resetujący jest jednorazowy i ważny przez godzinę. API zwraca taką samą
odpowiedź dla istniejących i nieistniejących adresów e-mail. Zmiana hasła
unieważnia wcześniej wydane tokeny JWT, więc po wdrożeniu użytkownicy zalogują
się ponownie.

## Login protection and public-data cache

`SECRET_KEY` is required in the environment (or local `.env`). Startup rejects
missing keys, keys shorter than 50 characters, repetitive keys and Django's
`django-insecure-` development prefix. Keep the existing strong production key;
changing it invalidates existing signed tokens. Generate a new random key when
setting up a new environment; never commit it.

Apply migrations before starting the API:

```shell
python manage.py migrate
```

`django-axes` protects both JWT login and Django admin. It allows three failed
password checks per username and client address observed by Django. The third failure starts a
five-minute cooldown and returns HTTP 429 with `Retry-After` (seconds). Attempts
during cooldown do not extend it. Successful login clears the failure count;
malformed requests do not count as password failures. Unknown accounts have the
same behavior. Counters live in the database, so API restarts do not reset them.
The mobile app displays the wait time. JWT issuance explicitly notifies Axes of
successful authentication, without creating a Django session. Login names use
the same whitespace normalization for authentication and lockout tracking;
password whitespace is preserved. Client identity deliberately ignores
untrusted `X-Forwarded-For`: behind a proxy the bucket uses the address Django
actually observes, which may be shared by multiple clients.

Install the updated requirements and apply migrations before deploying. Axes
uses its own database tables; the old `LoginAttempt` model is retired. Its old
table is deliberately retained for rolling deployments and rollback; new code
never reads or writes its counters. Existing legacy cooldowns are not transferred
because that table contains only irreversible account/address hashes.

Public Steam news is cached for five minutes per source, language, Steam ID and requested count.
IGDB thumbnail metadata is cached for one hour per game name and size; empty
results are retried after five minutes. Successful thumbnail image responses up
to 512 KiB are cached for one day, keyed by their source URL. Failed news/image
requests are not cached. JSON and redirect thumbnail variants remain available.
The default cache holds at most 64 entries in the API process, needs no Redis,
and is cleared on restart. This matches the single Gunicorn worker in
`render.yaml`; multiple processes would each have their own cache.

Mobile platform lookup lists collect successive API pages, preserving filters.
Game/post comments instead use `infinite_scroll_pagination`: the first page is
shown immediately, later pages load on scroll, and a failed page can be retried
without losing earlier comments. Requests are cancelled on refresh/disposal.
List querysets use stable ordering. The library keeps its incremental pagination.

Mobile API traffic uses one Dio client with timeouts and an authentication
interceptor. Simultaneous 401 responses share one token refresh; original method,
filters and mutation body are preserved on the one permitted retry. Login and
refresh calls do not recursively refresh. Public requests send no token. A logout
or newer login wins over an older in-flight refresh.

Token pairs are saved as one `flutter_secure_storage` value. Legacy access/refresh
preferences are removed only after the secure write succeeds. Username and theme
preferences remain ordinary preferences. Logout clears secure and legacy tokens.
Android backup is disabled to avoid restoring encrypted data without its key.
Game covers use `cached_network_image` with the existing placeholder/fallback URL.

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
`{count, personalized, results, status, generated_at, retry_after}`. Each result includes a `recommendation_reason`.
The optional limit accepts 1–50. Candidates exclude the user's library and
respect selected platforms. Genre/theme similarity to highly rated games is
the main signal; unrated completed/playing games contribute less. Low ratings
reduce affinity, while a dropped status alone is neutral. Accepted, active
friends' high ratings add a small bonus. With little preference data, the
endpoint uses general ratings with vote-count smoothing and marks the result
as not personalized.
The initial score combines 70% feature affinity, 25% smoothed quality and a 5%
friend bonus. Preference confidence keeps an isolated unrated status weaker
than an explicit favorite. Negative ratings also count as personalization.

Recommendations are saved in `games_userrecommendations`: up to 50 ordered game
IDs with explanations, personalization and generation time. GET reads this
snapshot and fetches current game data/ratings only for the requested results;
it never runs the full ranking algorithm. Newly owned games, edition aliases,
deleted games and games outside the user's current platforms are filtered even
while an older snapshot is displayed.

The API regenerates lists in its own background thread after library/rating/status changes (the owner and
accepted friends), platform changes (the owner), accepted/removed friendships
(both users), registration and account activity changes. Changes are marked in
the same database transaction and the thread is notified after commit. A three-second
debounce coalesces rapid edits. Revisions prevent a computation from publishing
after another edit, and expiring leases prevent concurrent recomputation while
allowing recovery after a worker crash. Django model signals cover API/admin
writes; bulk ORM changes bypass signals and must explicitly invalidate snapshots.

The endpoint returns `pending` for the first generation, `refreshing` while
serving the previous list, or `ready` (including a genuinely empty generated
list). Clients poll pending/refreshing lists using `retry_after`. Ratings are
always live; changes to unrelated users' votes affect the stored ordering on
the next periodic regeneration. The thread checks for due/lost jobs every 30 seconds;
all snapshots expire after six hours. IGDB sync, metadata backfill and edition
merging explicitly invalidate existing lists. Snapshots and pending revisions
remain in Postgres if the API sleeps or restarts. The first request to any API
endpoint starts the thread again and resumes due work. A job interrupted during
computation can be claimed again after its processing lease expires (five minutes).
Failed jobs retry after 30 seconds and do not block other users' lists. New users
and changed preferences take priority over routine six-hour refreshes.

Apply the migration, then optionally prewarm all existing accounts before
deploying the API. The synchronous command does not require Redis:

```shell
python manage.py migrate
python manage.py refresh_recommendations
python manage.py refresh_recommendations --user 123
python manage.py refresh_recommendations --enqueue
```

Inspect generation time and pending revisions in Django admin under
**User recommendations**. Cached reads should keep `generated_at` unchanged;
an edit first increments `revision`, then the worker catches up
`generated_revision` and updates `generated_at`.

### Render Free: one API service

The default `RECOMMENDATIONS_BACKEND=thread` and
`RECOMMENDATIONS_QUEUE_ENABLED=true` need only the existing API and database.
Recommendations require no Redis, Celery worker or additional paid service.
Middleware starts one serial background thread per API process lazily, after an
HTTP view finishes. `AppConfig.ready` and CLI model saves do not start threads.
The thread closes its own database connections between jobs and waits for an
event or the next due time rather than polling continuously.

The repository-root `render.yaml` defines a **single Free web service**, including
migration before startup. It contains no Background Worker or Key Value service.
For an existing Render API, redeploy the code in that service; there is no need
to create another service or a new database. Keep the existing `DATABASE_URL`,
`SECRET_KEY`, `CLIENT_ID` and `CLIENT_SECRET`. Use the two recommendation settings
above if overriding defaults. A suitable start command for Free's limited memory
uses one Gunicorn process and four request threads:

```shell
python manage.py migrate --noinput && gunicorn config.wsgi:application --workers 1 --threads 4 --bind 0.0.0.0:$PORT
```

As described in [Render's Free plan](https://render.com/docs/free), the service
sleeps after inactivity. Background work stops while it is asleep. Existing
lists remain in the database, and the first request after wake-up starts pending
refreshes again. Periodic regeneration runs while the API is awake; it does not
keep the service awake with self-requests.

To verify, change a library rating and observe `/api/recommendations/` move from
`refreshing` to `ready`, with a newer `generated_at`. First-time accounts move
from `pending` to `ready`. Repeated reads of a fresh list do not change the
generation time. `--enqueue` records pending changes and wakes an existing API
thread; if no API is running, they wait for its next request. For manual-only
development set `RECOMMENDATIONS_QUEUE_ENABLED=false` and use the synchronous
prewarm command.

Celery remains an optional execution backend: set `RECOMMENDATIONS_BACKEND=celery`
in both API and Celery services, set a shared `CELERY_BROKER_URL`, and run a worker
and one Beat instance. This disables the API's embedded thread. The existing
daily IGDB task still requires Celery/Beat; the embedded thread handles
recommendations only. Without those services, import catalog changes manually
with `seed_igdb` or `backfill_game_metadata`.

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

Celery Beat synchronizes the game catalog from IGDB daily at 02:00 UTC. Steam news is fetched on demand from `https://store.steampowered.com/feeds/news/app/<appid>/?l=polish` and is not stored in the database. Unlike `GetNewsForApp`, this RSS feed supports localized titles and article content. Polish is requested; posts without a Polish translation may remain in their original language. RSS items are converted to the existing news JSON format, including Unix timestamps and links requesting Polish, so clients need no changes.

The public news endpoint is `GET /api/games/<game_id>/news/?count=10`. The optional `count` parameter accepts values from 1 to 100 and sets the maximum number of returned items. Steam's RSS currently provides only the 10 latest posts, so larger counts still return at most the available feed items.

Run Redis and set `CELERY_BROKER_URL`, `CLIENT_ID`, and `CLIENT_SECRET`. From this directory, run one Celery worker and one Beat process:

```shell
celery -A config worker --loglevel=INFO
celery -A config beat --loglevel=INFO
```

Run only one Celery Beat instance per environment to avoid queueing duplicate sync tasks.
