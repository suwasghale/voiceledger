"""/api/people (linking contacts to users) and /api/splits (shared with me)."""
from rest_framework import status
from rest_framework.test import APITestCase

from api.models import Person

from .helpers import client_for, expense_json, make_user, person_json


class PeopleTests(APITestCase):
    def setUp(self):
        self.me = make_user("suwas")
        self.api = client_for(self.me)

    def test_create_upsert_and_list(self):
        body = person_json("Aarav")
        self.assertEqual(self.api.post("/api/people", body, format="json").status_code, status.HTTP_201_CREATED)
        body["name"] = "Aarav K"
        self.assertEqual(self.api.post("/api/people", body, format="json").status_code, status.HTTP_200_OK)
        listing = self.api.get("/api/people")
        self.assertEqual([p["name"] for p in listing.data["results"]], ["Aarav K"])

    def test_link_by_email_or_phone(self):
        make_user("aarav", "aarav@example.com")
        make_user("sita", "sita@example.com", phone="9801234567")
        by_email = self.api.post("/api/people", person_json("Aarav", email="AARAV@example.com"), format="json")
        by_phone = self.api.post("/api/people", person_json("Sita", phone="980-123-4567"), format="json")
        nobody = self.api.post("/api/people", person_json("Hari", email="hari@example.com"), format="json")
        self.assertEqual(by_email.data["linked_username"], "aarav")
        self.assertEqual(by_phone.data["linked_username"], "sita")
        self.assertIsNone(nobody.data["linked_username"])

    def test_never_linked_to_myself(self):
        response = self.api.post("/api/people", person_json("Me", email=self.me.email), format="json")
        self.assertIsNone(response.data["linked_username"])

    def test_blank_name_is_refused(self):
        response = self.api.post("/api/people", person_json("   "), format="json")
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_other_users_contacts_are_invisible(self):
        client_for(make_user("aarav")).post("/api/people", person_json("Hari"), format="json")
        self.assertEqual(self.api.get("/api/people").data["count"], 0)

    def test_people_cannot_be_deleted_through_the_api(self):
        person_id = self.api.post("/api/people", person_json(), format="json").data["id"]
        response = self.api.delete(f"/api/people/{person_id}")
        self.assertEqual(response.status_code, status.HTTP_405_METHOD_NOT_ALLOWED)


class SharedSplitTests(APITestCase):
    """Aarav pays Rs 850 for lunch and splits it with Suwas (a real user)."""

    def setUp(self):
        self.aarav = make_user("aarav")
        self.suwas = make_user("suwas", "suwas@example.com")
        self.stranger = make_user("hari")
        self.aarav_api = client_for(self.aarav)
        contact = person_json("Suwas", email="suwas@example.com")
        self.aarav_api.post("/api/people", contact, format="json")
        self.expense = expense_json(
            splits=[{"person_uuid": contact["client_uuid"], "share_minor": 42500}]
        )
        self.aarav_api.post("/api/expenses", self.expense, format="json")

    def shared_with(self, user):
        return client_for(user).get("/api/splits").data["results"]

    def test_the_linked_user_sees_their_share(self):
        [split] = self.shared_with(self.suwas)
        self.assertEqual(split["owner"], "aarav")
        self.assertEqual(split["share_minor"], 42500)
        self.assertEqual(split["amount_minor"], 85000)
        self.assertEqual(split["description"], "lunch and coffee")
        self.assertFalse(split["settled"])

    def test_nobody_else_sees_it(self):
        self.assertEqual(self.shared_with(self.stranger), [])
        self.assertEqual(self.shared_with(self.aarav), [])  # owner's own split is not "shared with me"

    def test_linked_user_marks_it_settled(self):
        [split] = self.shared_with(self.suwas)
        response = client_for(self.suwas).patch(f"/api/splits/{split['id']}", {"settled": True}, format="json")
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertTrue(response.data["settled"])

    def test_share_cannot_be_changed_and_strangers_get_404(self):
        [split] = self.shared_with(self.suwas)
        client_for(self.suwas).patch(f"/api/splits/{split['id']}", {"share_minor": 1}, format="json")
        self.assertEqual(self.shared_with(self.suwas)[0]["share_minor"], 42500)  # read-only field
        response = client_for(self.stranger).patch(f"/api/splits/{split['id']}", {"settled": True}, format="json")
        self.assertEqual(response.status_code, status.HTTP_404_NOT_FOUND)

    def test_deleted_expense_disappears_but_sync_learns_about_it(self):
        since = client_for(self.suwas).get("/api/splits").data["server_time"]
        self.expense.update(deleted=True, updated_at="2026-11-30T12:00:00Z")
        self.aarav_api.post("/api/expenses", self.expense, format="json")
        self.assertEqual(self.shared_with(self.suwas), [])
        changes = client_for(self.suwas).get("/api/splits", {"updated_since": since}).data["results"]
        self.assertEqual(len(changes), 1)
        self.assertTrue(changes[0]["deleted"])

    def test_contact_saved_before_the_user_registered(self):
        Person.objects.update(linked_user=None)
        # Re-saving the contact links it again.
        contact = Person.objects.get()
        self.aarav_api.post(
            "/api/people",
            {"client_uuid": str(contact.client_uuid), "name": "Suwas", "email": "suwas@example.com", "phone": ""},
            format="json",
        )
        self.assertEqual(len(self.shared_with(self.suwas)), 1)
