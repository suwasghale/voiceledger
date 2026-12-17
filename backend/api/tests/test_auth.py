"""POST /api/register, POST /api/login, GET /api/me."""
from django.contrib.auth import get_user_model
from rest_framework import status
from rest_framework.test import APITestCase

from api.models import Person

from .helpers import PASSWORD, client_for, make_user

User = get_user_model()


class RegisterTests(APITestCase):
    def test_register_returns_a_token(self):
        response = self.client.post(
            "/api/register",
            {"username": "suwas", "email": "Suwas@Example.com", "password": PASSWORD, "phone": "98-0123 4567"},
            format="json",
        )
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(response.data["username"], "suwas")
        self.assertEqual(response.data["email"], "suwas@example.com")  # stored lower-case
        self.assertEqual(len(response.data["token"]), 40)
        self.assertEqual(User.objects.get(username="suwas").profile.phone, "9801234567")

    def test_duplicate_username_and_email_are_refused(self):
        make_user("suwas", "suwas@example.com")
        response = self.client.post(
            "/api/register",
            {"username": "SUWAS", "email": "suwas@example.com", "password": PASSWORD},
            format="json",
        )
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertIn("username", response.data)
        self.assertIn("email", response.data)

    def test_weak_password_is_refused(self):
        response = self.client.post(
            "/api/register",
            {"username": "suwas", "email": "s@example.com", "password": "12345678"},
            format="json",
        )
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
        self.assertNotIn("token", response.data)

    def test_existing_contacts_are_linked_to_the_new_account(self):
        aarav = make_user("aarav")
        contact = Person.objects.create(
            owner=aarav, client_uuid="4b1f1c33-0d4b-4a63-9f5e-111111111111", name="Suwas", email="suwas@example.com"
        )
        self.client.post(
            "/api/register",
            {"username": "suwas", "email": "suwas@example.com", "password": PASSWORD},
            format="json",
        )
        contact.refresh_from_db()
        self.assertEqual(contact.linked_user.username, "suwas")


class LoginTests(APITestCase):
    def setUp(self):
        self.user = make_user("suwas", "suwas@example.com")

    def test_login_with_username_or_email(self):
        for login in ["suwas", "SUWAS@example.com"]:
            response = self.client.post("/api/login", {"login": login, "password": PASSWORD}, format="json")
            self.assertEqual(response.status_code, status.HTTP_200_OK, login)
            self.assertEqual(response.data["username"], "suwas")

    def test_same_token_every_time(self):
        first = self.client.post("/api/login", {"login": "suwas", "password": PASSWORD}, format="json")
        second = self.client.post("/api/login", {"login": "suwas", "password": PASSWORD}, format="json")
        self.assertEqual(first.data["token"], second.data["token"])

    def test_wrong_password_or_unknown_user(self):
        for login, password in [("suwas", "nope"), ("nobody", PASSWORD)]:
            response = self.client.post("/api/login", {"login": login, "password": password}, format="json")
            self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)
            self.assertEqual(response.data["non_field_errors"][0], "Wrong username/e-mail or password.")


class MeTests(APITestCase):
    def test_needs_a_token(self):
        self.assertEqual(self.client.get("/api/me").status_code, status.HTTP_401_UNAUTHORIZED)

    def test_returns_the_user(self):
        response = client_for(make_user("suwas")).get("/api/me")
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["username"], "suwas")
        self.assertIn("server_time", response.data)


class DeletionTests(APITestCase):
    def test_delete_requires_password_and_removes_only_current_account(self):
        owner = make_user("guide")
        other = make_user("other")
        client = client_for(owner)
        self.assertEqual(client.delete("/api/me", {"password": "wrong"}, format="json").status_code, 400)
        self.assertEqual(client.delete("/api/me", {"password": PASSWORD}, format="json").status_code, 204)
        self.assertFalse(User.objects.filter(pk=owner.pk).exists())
        self.assertTrue(User.objects.filter(pk=other.pk).exists())
        self.assertEqual(client.get("/api/me").status_code, 401)

    def test_web_deletion_requires_explicit_confirmation(self):
        owner = make_user("guide")
        self.assertContains(self.client.get("/privacy/"), "VoiceLedger")
        self.assertContains(self.client.get("/delete-account/"), "csrfmiddlewaretoken")
        fields = {"username": owner.username, "password": PASSWORD}
        self.assertEqual(self.client.post("/delete-account/", fields).status_code, 400)
        self.assertTrue(User.objects.filter(pk=owner.pk).exists())
        fields["confirm"] = "yes"
        self.assertContains(self.client.post("/delete-account/", fields), "has been deleted")
        self.assertFalse(User.objects.filter(pk=owner.pk).exists())
