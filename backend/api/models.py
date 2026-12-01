"""Database tables of the VoiceLedger API.

Every row belongs to an ``owner`` (the user who created it), and the phone's
own random id (``client_uuid``) is stored too. Together they are unique, so
when the phone sends the same change twice (e.g. after a lost connection)
the server updates the existing row instead of creating a duplicate.

``modified`` is set by the *server* on every save. Phones ask for
"everything modified since <time>" (``?updated_since=``), so a phone whose
clock is wrong can never miss a change.
"""
from django.conf import settings
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models


class Profile(models.Model):
    """Extra data for a user: an optional phone number used for linking."""

    user = models.OneToOneField(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="profile"
    )
    phone = models.CharField(max_length=20, blank=True, db_index=True)

    def __str__(self) -> str:
        return f"{self.user.username} ({self.phone or 'no phone'})"


class Person(models.Model):
    """Someone the owner shares expenses with (a contact).

    When the contact's e-mail or phone matches another user, ``linked_user``
    points to that user, and splits with this person become visible in the
    linked user's app ("shared with me").
    """

    owner = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="people"
    )
    client_uuid = models.UUIDField()
    name = models.CharField(max_length=60)
    email = models.EmailField(blank=True)
    phone = models.CharField(max_length=20, blank=True)
    linked_user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name="linked_as",
    )
    modified = models.DateTimeField(auto_now=True, db_index=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["owner", "client_uuid"], name="unique_person_per_owner"
            )
        ]
        ordering = ["name"]

    def __str__(self) -> str:
        return f"{self.name} (contact of {self.owner})"


class Expense(models.Model):
    """One expense of the owner. Money is in integer minor units (paisa)."""

    class PaymentMethod(models.TextChoices):
        CASH = "cash"
        CARD = "card"
        WALLET = "wallet"
        BANK = "bank"

    owner = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="expenses"
    )
    client_uuid = models.UUIDField()
    amount_minor = models.PositiveBigIntegerField(validators=[MinValueValidator(1)])
    currency = models.CharField(max_length=3, default="NPR")
    description = models.CharField(max_length=200, blank=True)
    # Categories are known by name: ids differ on every phone.
    category = models.CharField(max_length=40)
    payment_method = models.CharField(
        max_length=10, choices=PaymentMethod.choices, default=PaymentMethod.CASH
    )
    date_time = models.DateTimeField()
    lat = models.FloatField(
        null=True, blank=True, validators=[MinValueValidator(-90), MaxValueValidator(90)]
    )
    lng = models.FloatField(
        null=True, blank=True, validators=[MinValueValidator(-180), MaxValueValidator(180)]
    )
    is_recurring = models.BooleanField(default=False)
    # Soft delete: other phones learn about deletions through sync.
    deleted = models.BooleanField(default=False)
    # When the change was made *on the phone* (used for last-write-wins).
    updated_at = models.DateTimeField()
    # When the server last saved the row (used for ?updated_since).
    modified = models.DateTimeField(auto_now=True, db_index=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(
                fields=["owner", "client_uuid"], name="unique_expense_per_owner"
            )
        ]
        ordering = ["-date_time"]

    def __str__(self) -> str:
        return f"{self.amount_minor / 100:.2f} {self.currency} – {self.description}"


class Split(models.Model):
    """One contact's share of one expense the owner paid (many-to-many)."""

    expense = models.ForeignKey(Expense, on_delete=models.CASCADE, related_name="splits")
    person = models.ForeignKey(Person, on_delete=models.CASCADE, related_name="splits")
    share_minor = models.PositiveBigIntegerField()
    settled = models.BooleanField(default=False)
    modified = models.DateTimeField(auto_now=True, db_index=True)

    class Meta:
        constraints = [
            models.UniqueConstraint(fields=["expense", "person"], name="unique_split")
        ]
        ordering = ["-expense__date_time"]

    def __str__(self) -> str:
        return f"{self.person.name} owes {self.share_minor / 100:.2f} for {self.expense}"
