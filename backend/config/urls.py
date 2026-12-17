"""Top-level URLs: the Django admin and the VoiceLedger API."""
from django.contrib import admin
from api.account_pages import delete_account, privacy
from django.urls import include, path

urlpatterns = [
    path("delete-account/", delete_account),
    path("privacy/", privacy),
    path("admin/", admin.site.urls),
    path("api/", include("api.urls")),
]
