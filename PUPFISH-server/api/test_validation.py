from django.contrib.auth import get_user_model
from rest_framework.test import APITestCase

from games.models import Game
from libraries.models import GamesLibrary


class RegistrationValidationTests(APITestCase):
    def test_weak_and_similar_passwords_are_rejected(self):
        for password in ("1", "password", "uniqueplayername123"):
            with self.subTest(password=password):
                response = self.client.post("/api/register/", {
                    "username": "uniqueplayername123",
                    "email": "player@example.com",
                    "password": password,
                })
                self.assertEqual(response.status_code, 400)
                self.assertIn("password", response.data)
        self.assertFalse(get_user_model().objects.exists())

    def test_valid_password_is_hashed_and_preserves_spaces(self):
        password = "  qR7!vK2#zM9@tB4  "
        response = self.client.post("/api/register/", {
            "username": "player", "email": "player@example.com", "password": password,
        })
        self.assertEqual(response.status_code, 201)
        self.assertTrue(get_user_model().objects.get().check_password(password))


class LibraryValidationTests(APITestCase):
    def setUp(self):
        self.user = get_user_model().objects.create_user(username="player")
        self.client.force_authenticate(self.user)
        self.game = Game.objects.create(name="Test game", release_date="2020-01-01")

    def test_rating_range_on_create_and_update(self):
        for rating in (0, -1, 11, 999):
            response = self.client.post("/api/library/", {"game": self.game.pk, "rating": rating})
            self.assertEqual(response.status_code, 400)
            self.assertIn("rating", response.data)
        entry = GamesLibrary.objects.create(user=self.user, game=self.game)
        for rating in (0, 11):
            response = self.client.patch(f"/api/library/{entry.pk}/", {"rating": rating})
            self.assertEqual(response.status_code, 400)
        for rating in (1, 10, None):
            response = self.client.patch(f"/api/library/{entry.pk}/", {"rating": rating}, format="json")
            self.assertEqual(response.status_code, 200)
            entry.refresh_from_db()
            self.assertEqual(entry.rating, rating)

    def test_duplicate_game_has_machine_readable_error_and_preserves_entry(self):
        entry = GamesLibrary.objects.create(user=self.user, game=self.game, rating=9, state="completed")
        response = self.client.post("/api/library/", {"game": self.game.pk})
        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.data["code"], "already_in_library")
        entry.refresh_from_db()
        self.assertEqual((entry.rating, entry.state), (9, "completed"))
        self.assertEqual(GamesLibrary.objects.count(), 1)

    def test_membership_filter_is_scoped_to_logged_in_user(self):
        other = get_user_model().objects.create_user(username="other")
        GamesLibrary.objects.create(user=other, game=self.game)
        url = f"/api/library/?game={self.game.pk}"
        self.assertEqual(self.client.get(url).data["count"], 0)
        GamesLibrary.objects.create(user=self.user, game=self.game)
        self.assertEqual(self.client.get(url).data["count"], 1)
        self.assertEqual(self.client.get("/api/library/?game=invalid").status_code, 400)

    def test_pagination_contains_every_entry_and_excludes_other_users(self):
        entries = [GamesLibrary.objects.create(user=self.user, game=Game.objects.create(name=f"Game {i}", release_date="2020-01-01"))
                   for i in range(21)]
        other = get_user_model().objects.create_user(username="other")
        GamesLibrary.objects.create(user=other, game=self.game)
        first = self.client.get("/api/library/")
        second = self.client.get("/api/library/?page=2")
        self.assertEqual(first.data["count"], 21)
        self.assertIsNotNone(first.data["next"])
        self.assertIsNone(second.data["next"])
        ids = [item["id"] for item in first.data["results"] + second.data["results"]]
        self.assertEqual(ids, [entry.pk for entry in entries])

    def test_other_users_and_guests_can_read_paginated_public_library(self):
        entries = [GamesLibrary.objects.create(
            user=self.user,
            game=Game.objects.create(name=f"Public game {i}", release_date="2020-01-01"),
            rating=8, state="completed",
        ) for i in range(21)]
        other = get_user_model().objects.create_user(username="visitor")
        GamesLibrary.objects.create(user=other, game=self.game)
        for visitor in (other, None):
            with self.subTest(authenticated=visitor is not None):
                self.client.force_authenticate(visitor)
                url = f"/api/users/{self.user.pk}/library/"
                first = self.client.get(url)
                second = self.client.get(url, {"page": 2})
                self.assertEqual(first.status_code, 200)
                self.assertEqual(second.status_code, 200)
                self.assertEqual(first.data["count"], 21)
                self.assertIsNotNone(first.data["next"])
                self.assertIsNone(second.data["next"])
                items = first.data["results"] + second.data["results"]
                self.assertEqual([item["id"] for item in items], [entry.pk for entry in entries])
                self.assertTrue(all(item["rating"] == 8 and item["state"] == "completed" for item in items))

    def test_other_users_cannot_modify_library_entries(self):
        entry = GamesLibrary.objects.create(user=self.user, game=self.game, rating=8)
        other = get_user_model().objects.create_user(username="visitor")
        self.client.force_authenticate(other)
        url = f"/api/library/{entry.pk}/"
        self.assertEqual(self.client.patch(url, {"rating": 1}).status_code, 404)
        self.assertEqual(self.client.delete(url).status_code, 404)
        public_url = f"/api/users/{self.user.pk}/library/"
        self.assertEqual(self.client.post(public_url, {"game": self.game.pk}).status_code, 405)
        entry.refresh_from_db()
        self.assertEqual(entry.rating, 8)
