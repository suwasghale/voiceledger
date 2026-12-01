"""Shared helpers for the API tests."""
import uuid

from django.contrib.auth import get_user_model
from rest_framework.authtoken.models import Token
from rest_framework.test import APIClient

from api.models import Profile

User = get_user_model()

PASSWORD = "Str0ng-pass-123"


def make_user(username: str, email: str | None = None, phone: str = "") -> User:
    """Creates a user with a profile."""
    user = User.objects.create_user(username, email or f"{username}@example.com", PASSWORD)
    Profile.objects.create(user=user, phone=phone)
    return user


def client_for(user) -> APIClient:
    """An API client that sends the user's token, like the phone does."""
    client = APIClient()
    token, _ = Token.objects.get_or_create(user=user)
    client.credentials(HTTP_AUTHORIZATION=f"Token {token.key}")
    return client


def expense_json(**overrides) -> dict:
    """A valid expense body, as the phone sends it."""
    data = {
        "client_uuid": str(uuid.uuid4()),
        "amount_minor": 85000,
        "currency": "NPR",
        "description": "lunch and coffee",
        "category": "Food",
        "payment_method": "cash",
        "date_time": "2026-11-30T07:15:00Z",
        "lat": 27.7172,
        "lng": 85.3240,
        "is_recurring": False,
        "deleted": False,
        "updated_at": "2026-11-30T07:16:00Z",
    }
    data.update(overrides)
    return data


def person_json(name: str = "Aarav", **overrides) -> dict:
    """A valid contact body."""
    data = {"client_uuid": str(uuid.uuid4()), "name": name, "email": "", "phone": ""}
    data.update(overrides)
    return data
