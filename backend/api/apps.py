from django.apps import AppConfig


class ApiConfig(AppConfig):
    """The VoiceLedger REST API app."""

    default_auto_field = "django.db.models.BigAutoField"
    name = "api"
