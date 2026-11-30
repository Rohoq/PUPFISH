from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.db import IntegrityError, transaction
from rest_framework.test import APITestCase

from games.models import Game
from libraries.models import GamesLibrary
from .models import Friendship

User = get_user_model()


class ProfileTests(APITestCase):
    def setUp(self):
        self.alice = User.objects.create_user(username="alice", email="private@example.com")
        self.bob = User.objects.create_user(username="bob")

    def test_generated_username_is_unique_even_after_collision_and_can_log_in(self):
        User.objects.create_user(username="pupfish_aaaaaaaa")
        with patch("user.serializers.secrets.token_hex", side_effect=["aaaaaaaa", "bbbbbbbb"]):
            response = self.client.post("/api/register/", {"email": "new@example.com", "password": "qR7!vK2#zM9@tB4"})
        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data["username"], "pupfish_bbbbbbbb")
        self.assertNotIn("password", response.data)
        login = self.client.post("/api/login/", {"username": response.data["username"], "password": "qR7!vK2#zM9@tB4"})
        self.assertEqual(login.status_code, 200)

    def test_public_profile_only_contains_public_fields_and_correct_counts(self):
        Friendship.objects.create(user_low=self.alice, user_high=self.bob, requested_by=self.alice, status="accepted")
        third = User.objects.create_user(username="third")
        Friendship.objects.create(user_low=self.alice, user_high=third, requested_by=third)
        for number in range(2):
            GamesLibrary.objects.create(user=self.alice, game=Game.objects.create(name=f"Game {number}", release_date="2020-01-01"))
        response = self.client.get(f"/api/users/{self.alice.pk}/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(set(response.data), {"id", "username", "date_joined", "library_count", "friends_count", "is_self", "friendship"})
        self.assertEqual(response.data["library_count"], 2)
        self.assertEqual(response.data["friends_count"], 1)
        self.assertIsNone(response.data["friendship"])
        self.client.force_authenticate(self.bob)
        self.assertEqual(self.client.get(f"/api/users/{self.alice.pk}/").data["friendship"], {"status": "accepted", "direction": "incoming"})

    def test_only_own_username_can_be_changed_and_it_must_be_unique(self):
        self.assertEqual(self.client.patch("/api/users/me/", {"username": "new"}).status_code, 401)
        self.client.force_authenticate(self.alice)
        self.assertEqual(self.client.patch("/api/users/me/", {"username": "bob"}).status_code, 400)
        self.assertEqual(self.client.patch("/api/users/me/", {"username": ""}).status_code, 400)
        self.assertEqual(self.client.patch(f"/api/users/{self.bob.pk}/", {"username": "changed"}).status_code, 405)
        response = self.client.patch("/api/users/me/", {"username": "new_name", "is_staff": True, "email": "changed@example.com"})
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.data["is_self"])
        self.alice.refresh_from_db()
        self.assertEqual(self.alice.username, "new_name")
        self.assertFalse(self.alice.is_staff)
        self.assertEqual(self.alice.email, "private@example.com")

    def test_search_is_paginated_and_excludes_self_and_inactive_accounts(self):
        self.client.force_authenticate(self.alice)
        for number in range(21):
            User.objects.create_user(username=f"player_{number:02}")
        User.objects.create_user(username="player_hidden", is_active=False)
        first = self.client.get("/api/users/?search=player")
        second = self.client.get("/api/users/?search=player&page=2")
        self.assertEqual(first.data["count"], 21)
        self.assertEqual(len(first.data["results"]) + len(second.data["results"]), 21)
        self.assertEqual(set(first.data["results"][0]), {"id", "username"})
        self.assertEqual(self.client.get("/api/users/?search=alice").data["count"], 0)
        self.assertEqual(self.client.get("/api/users/").data["count"], 0)
        self.client.force_authenticate(None)
        self.assertEqual(self.client.get("/api/users/?search=player").status_code, 401)

    def test_missing_and_inactive_profiles_and_libraries_return_404(self):
        self.bob.is_active = False
        self.bob.save()
        for user_id in (self.bob.pk, 9999):
            for suffix in ("", "library/"):
                self.assertEqual(self.client.get(f"/api/users/{user_id}/{suffix}").status_code, 404)


class FriendshipTests(APITestCase):
    def setUp(self):
        self.alice = User.objects.create_user(username="alice")
        self.bob = User.objects.create_user(username="bob")
        self.charlie = User.objects.create_user(username="charlie")
        self.url = f"/api/users/{self.bob.pk}/friendship/"
        self.client.force_authenticate(self.alice)

    def test_request_accept_and_remove_work_in_both_directions(self):
        response = self.client.post(self.url)
        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.data["direction"], "outgoing")
        self.assertEqual(self.client.get("/api/users/friends/").data["count"], 0)
        self.assertEqual(self.client.get("/api/users/friends/?status=pending&direction=outgoing").data["count"], 1)
        self.assertEqual(self.client.patch(self.url, {"action": "accept"}).status_code, 403)
        self.assertEqual(self.client.post(self.url).status_code, 400)
        self.client.force_authenticate(self.bob)
        reverse_url = f"/api/users/{self.alice.pk}/friendship/"
        self.assertEqual(self.client.post(reverse_url).status_code, 400)
        self.assertEqual(Friendship.objects.count(), 1)
        self.assertEqual(self.client.get("/api/users/friends/?status=pending&direction=incoming").data["count"], 1)
        self.assertEqual(self.client.patch(reverse_url, {"action": "accept"}).status_code, 200)
        for viewer, friend in ((self.alice, self.bob), (self.bob, self.alice)):
            self.client.force_authenticate(viewer)
            response = self.client.get("/api/users/friends/")
            self.assertEqual(response.data["count"], 1)
            self.assertEqual(response.data["results"][0]["user"], {"id": friend.pk, "username": friend.username})
        self.assertEqual(self.client.delete(reverse_url).status_code, 204)
        self.assertFalse(Friendship.objects.exists())

    def test_sender_can_cancel_and_recipient_can_reject_then_send_again(self):
        for actor in (self.alice, self.bob):
            self.client.force_authenticate(self.alice)
            self.assertEqual(self.client.post(self.url).status_code, 201)
            self.client.force_authenticate(actor)
            target = self.bob if actor == self.alice else self.alice
            self.assertEqual(self.client.delete(f"/api/users/{target.pk}/friendship/").status_code, 204)

    def test_self_guests_and_unrelated_users_cannot_change_relationship(self):
        self.assertEqual(self.client.post(f"/api/users/{self.alice.pk}/friendship/").status_code, 400)
        self.assertEqual(self.client.post(self.url).status_code, 201)
        self.client.force_authenticate(self.charlie)
        self.assertEqual(self.client.get("/api/users/friends/?status=pending").data["count"], 0)
        self.assertEqual(self.client.patch(self.url, {"action": "accept"}).status_code, 404)
        self.assertEqual(self.client.delete(self.url).status_code, 404)
        self.client.force_authenticate(None)
        for method in (self.client.post, self.client.patch, self.client.delete):
            self.assertEqual(method(self.url).status_code, 401)
        self.assertEqual(Friendship.objects.get().status, "pending")

    def test_database_rejects_duplicate_reversed_self_and_invalid_requester(self):
        Friendship.objects.create(user_low=self.alice, user_high=self.bob, requested_by=self.alice)
        for low, high, sender in (
            (self.alice, self.bob, self.bob), (self.bob, self.alice, self.bob),
            (self.alice, self.alice, self.alice), (self.alice, self.charlie, self.bob),
        ):
            with self.subTest(low=low.pk, high=high.pk, sender=sender.pk):
                with self.assertRaises(IntegrityError), transaction.atomic():
                    Friendship.objects.create(user_low=low, user_high=high, requested_by=sender)
