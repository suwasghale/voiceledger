"""Django admin pages (http://127.0.0.1:8000/admin) to inspect the data."""
from django.contrib import admin

from .models import Expense, Person, Profile, Split


class SplitInline(admin.TabularInline):
    model = Split
    extra = 0


@admin.register(Expense)
class ExpenseAdmin(admin.ModelAdmin):
    list_display = ["description", "amount_minor", "currency", "category", "owner", "date_time", "deleted"]
    list_filter = ["category", "deleted", "owner"]
    search_fields = ["description"]
    inlines = [SplitInline]


@admin.register(Person)
class PersonAdmin(admin.ModelAdmin):
    list_display = ["name", "owner", "email", "phone", "linked_user"]


admin.site.register(Profile)
