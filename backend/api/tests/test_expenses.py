"""/api/expenses: owner scope, upsert, last-write-wins, updated_since,
validation, soft delete, pagination."""
from datetime import timedelta

from django.utils import timezone
from rest_framework import status
from rest_framework.test import APITestCase

from api.models import Expense, Split

from .helpers import client_for, expense_json, make_user, person_json


class ExpenseTests(APITestCase):
    def setUp(self):
        self.me = make_user("suwas")
        self.api = client_for(self.me)

    def create(self, **overrides):
        return self.api.post("/api/expenses", expense_json(**overrides), format="json")

    def test_needs_a_token(self):
        self.assertEqual(self.client.get("/api/expenses").status_code, status.HTTP_401_UNAUTHORIZED)

    def test_create_and_list(self):
        response = self.create()
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(response.data["amount_minor"], 85000)
        self.assertEqual(response.data["splits"], [])
        listing = self.api.get("/api/expenses")
        self.assertEqual(listing.data["count"], 1)
        self.assertIn("server_time", listing.data)

    def test_same_client_uuid_updates_instead_of_duplicating(self):
        body = expense_json()
        first = self.api.post("/api/expenses", body, format="json")
        body.update(description="lunch only", updated_at="2026-11-30T08:00:00Z")
        second = self.api.post("/api/expenses", body, format="json")
        self.assertEqual(second.status_code, status.HTTP_200_OK)
        self.assertEqual(second.data["id"], first.data["id"])
        self.assertEqual(Expense.objects.count(), 1)
        self.assertEqual(Expense.objects.get().description, "lunch only")

    def test_older_change_does_not_overwrite_newer(self):
        body = expense_json(updated_at="2026-11-30T09:00:00Z")
        self.api.post("/api/expenses", body, format="json")
        body.update(description="stale", updated_at="2026-11-30T08:00:00Z")
        response = self.api.post("/api/expenses", body, format="json")
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["description"], "lunch and coffee")

    def test_other_users_expenses_are_invisible(self):
        other = client_for(make_user("aarav"))
        expense_id = other.post("/api/expenses", expense_json(), format="json").data["id"]
        self.assertEqual(self.api.get("/api/expenses").data["count"], 0)
        self.assertEqual(self.api.get(f"/api/expenses/{expense_id}").status_code, status.HTTP_404_NOT_FOUND)
        self.assertEqual(self.api.delete(f"/api/expenses/{expense_id}").status_code, status.HTTP_404_NOT_FOUND)

    def test_the_same_uuid_for_two_users_is_two_rows(self):
        body = expense_json()
        self.api.post("/api/expenses", body, format="json")
        response = client_for(make_user("aarav")).post("/api/expenses", body, format="json")
        self.assertEqual(response.status_code, status.HTTP_201_CREATED)
        self.assertEqual(Expense.objects.count(), 2)

    def test_updated_since_returns_only_newer_changes(self):
        old_id = self.create().data["id"]
        Expense.objects.filter(pk=old_id).update(modified=timezone.now() - timedelta(days=2))
        new_id = self.create().data["id"]
        since = (timezone.now() - timedelta(days=1)).isoformat()
        response = self.api.get("/api/expenses", {"updated_since": since})
        self.assertEqual([e["id"] for e in response.data["results"]], [new_id])

    def test_bad_updated_since_is_a_400(self):
        response = self.api.get("/api/expenses", {"updated_since": "yesterday"})
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    def test_validation(self):
        cases = [
            ({"amount_minor": 0}, "amount_minor"),
            ({"currency": "rupees"}, "currency"),
            ({"payment_method": "cheque"}, "payment_method"),
            ({"lat": 95}, "lat"),
            ({"lat": None}, "non_field_errors"),  # lng without lat
            ({"date_time": "tomorrow"}, "date_time"),
        ]
        for overrides, field in cases:
            response = self.create(**overrides)
            self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST, overrides)
            self.assertIn(field, response.data, overrides)

    def test_splits_are_saved_and_replaced(self):
        aarav = person_json("Aarav")
        sita = person_json("Sita")
        self.api.post("/api/people", aarav, format="json")
        self.api.post("/api/people", sita, format="json")
        body = expense_json(splits=[{"person_uuid": aarav["client_uuid"], "share_minor": 42500}])
        response = self.api.post("/api/expenses", body, format="json")
        self.assertEqual(response.data["splits"][0]["share_minor"], 42500)

        body.update(
            updated_at="2026-11-30T10:00:00Z",
            splits=[{"person_uuid": sita["client_uuid"], "share_minor": 30000, "settled": True}],
        )
        self.api.post("/api/expenses", body, format="json")
        self.assertEqual(
            list(Split.objects.values_list("person__name", "share_minor", "settled")), [("Sita", 30000, True)]
        )

    def test_split_validation(self):
        aarav = person_json()
        self.api.post("/api/people", aarav, format="json")
        too_much = self.create(splits=[{"person_uuid": aarav["client_uuid"], "share_minor": 90000}])
        self.assertIn("splits", too_much.data)
        unknown = self.create(
            splits=[{"person_uuid": "9a3c6c2e-5b84-4a63-9f5e-222222222222", "share_minor": 100}]
        )
        self.assertIn("Unknown person", str(unknown.data["splits"]))
        twice = self.create(
            splits=[
                {"person_uuid": aarav["client_uuid"], "share_minor": 100},
                {"person_uuid": aarav["client_uuid"], "share_minor": 100},
            ]
        )
        self.assertIn("twice", str(twice.data["splits"]))

    def test_delete_is_a_soft_delete(self):
        expense_id = self.create().data["id"]
        self.assertEqual(self.api.delete(f"/api/expenses/{expense_id}").status_code, status.HTTP_204_NO_CONTENT)
        self.assertTrue(Expense.objects.get(pk=expense_id).deleted)

    def test_patch_one_field(self):
        expense_id = self.create().data["id"]
        response = self.api.patch(f"/api/expenses/{expense_id}", {"description": "dinner"}, format="json")
        self.assertEqual(response.status_code, status.HTTP_200_OK)
        self.assertEqual(response.data["description"], "dinner")

    def test_pagination(self):
        for _ in range(3):
            self.create()
        page = self.api.get("/api/expenses", {"page_size": 2})
        self.assertEqual(page.data["count"], 3)
        self.assertEqual(len(page.data["results"]), 2)
        self.assertIsNotNone(page.data["next"])
        last = self.api.get("/api/expenses", {"page_size": 2, "page": 2})
        self.assertEqual(len(last.data["results"]), 1)
        self.assertIsNone(last.data["next"])
