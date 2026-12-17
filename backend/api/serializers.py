"""Serializers: turn JSON into model objects (with validation) and back.

DRF serializers are the API's "forms": every field is checked here, so the
views stay short and bad data never reaches the database.
"""
from django.contrib.auth import get_user_model
from django.contrib.auth.password_validation import validate_password
from django.db import transaction
from django.db.models import Q
from rest_framework import serializers
from rest_framework.authtoken.models import Token

from .models import Expense, Person, Profile, Split

User = get_user_model()


# --------------------------------------------------------------- accounts ---


class RegisterSerializer(serializers.Serializer):
    """POST /api/register – creates a user and returns their token."""

    username = serializers.CharField(min_length=3, max_length=30)
    email = serializers.EmailField()
    password = serializers.CharField(write_only=True, min_length=8)
    phone = serializers.CharField(max_length=20, required=False, allow_blank=True)

    def validate_username(self, value: str) -> str:
        if User.objects.filter(username__iexact=value).exists():
            raise serializers.ValidationError("This username is taken.")
        return value

    def validate_email(self, value: str) -> str:
        if User.objects.filter(email__iexact=value).exists():
            raise serializers.ValidationError("An account with this e-mail exists.")
        return value.lower()

    def validate(self, attrs):
        # Django's built-in password rules (length, too common, all digits,
        # too similar to the username).
        validate_password(attrs["password"], User(username=attrs["username"], email=attrs["email"]))
        return attrs

    @transaction.atomic
    def create(self, validated_data):
        user = User.objects.create_user(
            username=validated_data["username"],
            email=validated_data["email"],
            password=validated_data["password"],
        )
        Profile.objects.create(user=user, phone=normalise_phone(validated_data.get("phone", "")))
        # Contacts other people already saved with this e-mail/phone now
        # point to the new account.
        Person.objects.filter(linked_user__isnull=True).filter(
            _contact_matches(user.email, user.profile.phone)
        ).exclude(owner=user).update(linked_user=user)
        return user


class LoginSerializer(serializers.Serializer):
    """POST /api/login – username *or* e-mail plus password."""

    login = serializers.CharField()
    password = serializers.CharField(write_only=True)

    def validate(self, attrs):
        login = attrs["login"].strip()
        user = (
            User.objects.filter(email__iexact=login).first()
            if "@" in login
            else User.objects.filter(username__iexact=login).first()
        )
        if user is None or not user.check_password(attrs["password"]) or not user.is_active:
            # Same message either way: do not reveal which accounts exist.
            raise serializers.ValidationError("Wrong username/e-mail or password.")
        attrs["user"] = user
        return attrs


def token_response(user) -> dict:
    """The JSON both register and login return."""
    token, _ = Token.objects.get_or_create(user=user)
    return {"id": user.pk, "token": token.key, "username": user.username, "email": user.email}


# ----------------------------------------------------------------- people ---


def normalise_phone(phone: str) -> str:
    """Keeps digits and a leading + so "98-0123 4567" matches "9801234567"."""
    phone = (phone or "").strip()
    digits = "".join(ch for ch in phone if ch.isdigit())
    return ("+" + digits) if phone.startswith("+") and digits else digits


def _contact_matches(email: str, phone: str) -> Q:
    """Query for contacts whose e-mail or phone equals the given ones."""
    q = Q(pk__in=[])  # matches nothing
    if email:
        q |= Q(email__iexact=email)
    if phone:
        q |= Q(phone=phone)
    return q


def find_user_for_contact(owner, email: str, phone: str):
    """The account a contact belongs to (never the owner), or None."""
    q = Q(pk__in=[])
    if email:
        q |= Q(email__iexact=email)
    if phone:
        q |= Q(profile__phone=phone)
    return User.objects.filter(q).exclude(pk=owner.pk).first()


class PersonSerializer(serializers.ModelSerializer):
    """A contact. Saving links it to a user with the same e-mail or phone."""

    linked_username = serializers.CharField(source="linked_user.username", read_only=True, default=None)

    class Meta:
        model = Person
        fields = ["id", "client_uuid", "name", "email", "phone", "linked_username", "modified"]
        read_only_fields = ["id", "modified"]

    def validate_name(self, value: str) -> str:
        value = value.strip()
        if not value:
            raise serializers.ValidationError("A name is required.")
        return value

    def validate_phone(self, value: str) -> str:
        return normalise_phone(value)

    def save(self, **kwargs):
        owner = kwargs.get("owner") or self.instance.owner
        data = {**self.validated_data}
        kwargs["linked_user"] = find_user_for_contact(
            owner, data.get("email", ""), data.get("phone", "")
        )
        return super().save(**kwargs)


# --------------------------------------------------------------- expenses ---


class SplitInSerializer(serializers.Serializer):
    """One share inside an expense: the person is identified by their UUID."""

    person_uuid = serializers.UUIDField()
    share_minor = serializers.IntegerField(min_value=0)
    settled = serializers.BooleanField(default=False)


class ExpenseSerializer(serializers.ModelSerializer):
    """An expense with its splits nested inside (one request = one expense)."""

    # Written from the JSON; the response is built in to_representation().
    splits = SplitInSerializer(many=True, required=False, write_only=True)

    class Meta:
        model = Expense
        fields = [
            "id",
            "client_uuid",
            "amount_minor",
            "currency",
            "description",
            "category",
            "payment_method",
            "date_time",
            "lat",
            "lng",
            "is_recurring",
            "deleted",
            "updated_at",
            "modified",
            "splits",
        ]
        read_only_fields = ["id", "modified"]
        # The phone's own id may be re-sent (upsert), so the automatic
        # "must be unique" check is replaced by the logic in the view.
        validators = []

    def validate_currency(self, value: str) -> str:
        value = value.upper()
        if len(value) != 3 or not value.isalpha():
            raise serializers.ValidationError("Use a 3-letter currency code, e.g. NPR.")
        return value

    def validate(self, attrs):
        lat, lng = attrs.get("lat"), attrs.get("lng")
        if (lat is None) != (lng is None):
            raise serializers.ValidationError("Send both lat and lng, or neither.")
        splits = attrs.get("splits")
        amount = attrs.get("amount_minor", getattr(self.instance, "amount_minor", 0))
        if splits is not None:
            if sum(s["share_minor"] for s in splits) > amount:
                raise serializers.ValidationError({"splits": "The shares add up to more than the amount."})
            uuids = [s["person_uuid"] for s in splits]
            if len(set(uuids)) != len(uuids):
                raise serializers.ValidationError({"splits": "A person appears twice."})
            owner = self.context["request"].user
            known = set(
                Person.objects.filter(owner=owner, client_uuid__in=uuids).values_list("client_uuid", flat=True)
            )
            missing = [str(u) for u in uuids if u not in known]
            if missing:
                raise serializers.ValidationError({"splits": f"Unknown person: {', '.join(missing)}. Send the person first."})
        return attrs

    def to_representation(self, instance):
        data = super().to_representation(instance)
        data["splits"] = [
            {
                "person_uuid": str(s.person.client_uuid),
                "share_minor": s.share_minor,
                "settled": s.settled,
            }
            for s in instance.splits.select_related("person")
        ]
        return data

    @transaction.atomic
    def create(self, validated_data):
        splits = validated_data.pop("splits", None)
        expense = Expense.objects.create(**validated_data)
        if splits is not None:
            self._replace_splits(expense, splits)
        return expense

    @transaction.atomic
    def update(self, instance, validated_data):
        splits = validated_data.pop("splits", None)
        expense = super().update(instance, validated_data)
        if splits is not None:
            self._replace_splits(expense, splits)
        return expense

    @staticmethod
    def _replace_splits(expense: Expense, splits: list) -> None:
        """Makes the expense's splits exactly the list sent by the phone."""
        people = {
            p.client_uuid: p
            for p in Person.objects.filter(
                owner=expense.owner, client_uuid__in=[s["person_uuid"] for s in splits]
            )
        }
        keep = []
        for s in splits:
            person = people[s["person_uuid"]]
            split, _ = Split.objects.update_or_create(
                expense=expense,
                person=person,
                defaults={"share_minor": s["share_minor"], "settled": s["settled"]},
            )
            keep.append(split.pk)
        expense.splits.exclude(pk__in=keep).delete()


# ------------------------------------------------------ shared with me ---


class SharedSplitSerializer(serializers.ModelSerializer):
    """A split someone else shared with me: my share of their expense."""

    owner = serializers.CharField(source="expense.owner.username", read_only=True)
    expense_uuid = serializers.UUIDField(source="expense.client_uuid", read_only=True)
    amount_minor = serializers.IntegerField(source="expense.amount_minor", read_only=True)
    currency = serializers.CharField(source="expense.currency", read_only=True)
    description = serializers.CharField(source="expense.description", read_only=True)
    category = serializers.CharField(source="expense.category", read_only=True)
    date_time = serializers.DateTimeField(source="expense.date_time", read_only=True)
    deleted = serializers.BooleanField(source="expense.deleted", read_only=True)

    class Meta:
        model = Split
        fields = [
            "id",
            "owner",
            "expense_uuid",
            "amount_minor",
            "currency",
            "description",
            "category",
            "date_time",
            "deleted",
            "share_minor",
            "settled",
            "modified",
        ]
        # Only "settled" can be changed (PATCH /api/splits/<id>).
        read_only_fields = ["id", "share_minor", "modified"]
