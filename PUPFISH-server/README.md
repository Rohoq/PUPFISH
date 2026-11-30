# Backend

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
