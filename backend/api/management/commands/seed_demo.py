"""``python manage.py seed_demo`` – demo data for the video.

Creates the user *aarav* (no usable password: only this command acts for
him) with a contact whose e-mail is ``--email`` (default
suwas@example.com), and a Rs 850 lunch split 50/50 with that contact.
When you then register in the app with that e-mail, the lunch appears in
"Shared with you", History and People.
"""
import uuid
from datetime import timedelta

from django.contrib.auth import get_user_model
from django.core.management.base import BaseCommand
from django.db import transaction
from django.utils import timezone

from api.models import Expense, Person, Profile, Split
from api.serializers import find_user_for_contact


class Command(BaseCommand):
    help = "Creates demo user 'aarav' who shares a lunch with --email."

    def add_arguments(self, parser):
        parser.add_argument("--email", default="suwas@example.com")

    @transaction.atomic
    def handle(self, *args, email: str, **options):
        User = get_user_model()
        aarav, created = User.objects.get_or_create(
            username="aarav", defaults={"email": "aarav@example.com"}
        )
        if created:
            aarav.set_unusable_password()
            aarav.save()
            Profile.objects.create(user=aarav)

        contact, _ = Person.objects.get_or_create(
            owner=aarav,
            email=email,
            defaults={"client_uuid": uuid.uuid4(), "name": email.split("@")[0].title()},
        )
        contact.linked_user = find_user_for_contact(aarav, email, "")
        contact.save()

        now = timezone.now()
        lunch = Expense.objects.create(
            owner=aarav,
            client_uuid=uuid.uuid4(),
            amount_minor=85000,
            description="lunch and coffee at Thamel",
            category="Food",
            payment_method=Expense.PaymentMethod.CARD,
            date_time=now - timedelta(hours=2),
            lat=27.7149,
            lng=85.3123,
            updated_at=now,
        )
        Split.objects.create(expense=lunch, person=contact, share_minor=42500)
        linked = contact.linked_user.username if contact.linked_user else "nobody yet (register with that e-mail)"
        self.stdout.write(self.style.SUCCESS(f"aarav shared Rs 850 lunch with {email} - linked to: {linked}"))
