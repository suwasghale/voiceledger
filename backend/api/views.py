"""API endpoints. Each view only ever touches the logged-in user's data."""
from datetime import timezone as dt_timezone

from django.db.models import Q
from django.utils import timezone
from django.utils.dateparse import parse_datetime
from rest_framework import generics, mixins, status, viewsets
from rest_framework.exceptions import ValidationError
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import Expense, Person, Split
from .serializers import (
    ExpenseSerializer,
    LoginSerializer,
    PersonSerializer,
    RegisterSerializer,
    SharedSplitSerializer,
    token_response,
)


def updated_since(request):
    """Parses ``?updated_since=<ISO time>``; None when absent."""
    raw = request.query_params.get("updated_since")
    if not raw:
        return None
    # A "+" in a URL means a space, so put it back for time zones like +05:45.
    value = parse_datetime(raw.replace(" ", "+"))
    if value is None:
        raise ValidationError({"updated_since": "Use an ISO 8601 date-time."})
    if timezone.is_naive(value):
        value = timezone.make_aware(value, dt_timezone.utc)
    return value


class ServerTimeMixin:
    """Notes the time a request started (returned as ``server_time``)."""

    def initial(self, request, *args, **kwargs):
        request.server_time = timezone.now()
        super().initial(request, *args, **kwargs)


# --------------------------------------------------------------- accounts ---


class RegisterView(APIView):
    """POST /api/register → 201 {token, username, email}."""

    permission_classes = [AllowAny]

    def post(self, request):
        serializer = RegisterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = serializer.save()
        return Response(token_response(user), status=status.HTTP_201_CREATED)


class LoginView(APIView):
    """POST /api/login → 200 {token, username, email}."""

    permission_classes = [AllowAny]

    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        return Response(token_response(serializer.validated_data["user"]))


# ------------------------------------------------------------ upsert base ---


class UpsertViewSet(ServerTimeMixin, viewsets.ModelViewSet):
    """CRUD on the user's own rows, where POST is an *upsert*.

    POST with a ``client_uuid`` the user already sent updates that row
    (200) instead of failing, so a phone can safely retry after a lost
    connection. Other users' rows are never in the queryset → 404.
    """

    model = None  # set by subclasses

    def get_queryset(self):
        queryset = self.model.objects.filter(owner=self.request.user)
        since = updated_since(self.request)
        if since is not None:
            queryset = queryset.filter(modified__gte=since)
        return queryset

    def create(self, request, *args, **kwargs):
        client_uuid = request.data.get("client_uuid")
        existing = (
            self.model.objects.filter(owner=request.user, client_uuid=client_uuid).first()
            if client_uuid
            else None
        )
        if existing is None:
            return super().create(request, *args, **kwargs)
        if not self.should_overwrite(existing, request.data):
            # The server already has a newer version: keep it, tell the phone.
            return Response(self.get_serializer(existing).data)
        serializer = self.get_serializer(existing, data=request.data)
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response(serializer.data)

    def should_overwrite(self, existing, data) -> bool:
        return True

    def perform_create(self, serializer):
        serializer.save(owner=self.request.user)


class ExpenseViewSet(UpsertViewSet):
    """/api/expenses and /api/expenses/<id> (my expenses only).

    ``?updated_since=`` returns only rows the server changed since then.
    DELETE is a *soft* delete so other phones learn about it.
    """

    model = Expense
    serializer_class = ExpenseSerializer

    def get_queryset(self):
        return super().get_queryset().prefetch_related("splits__person")

    def should_overwrite(self, existing, data) -> bool:
        # Last write wins: an older change from a phone that was offline
        # for a while must not undo a newer one.
        incoming = parse_datetime(str(data.get("updated_at", "")))
        if incoming is None:
            return True  # the serializer will report the missing field
        if timezone.is_naive(incoming):
            incoming = timezone.make_aware(incoming, dt_timezone.utc)
        return incoming >= existing.updated_at

    def perform_destroy(self, instance):
        instance.deleted = True
        instance.updated_at = timezone.now()
        instance.save()


class PersonViewSet(UpsertViewSet):
    """/api/people – my contacts. Saving one with the e-mail or phone of
    another user links them (``linked_username``)."""

    model = Person
    serializer_class = PersonSerializer
    http_method_names = ["get", "post", "put", "patch", "head", "options"]


class SharedSplitViewSet(
    ServerTimeMixin,
    mixins.ListModelMixin,
    mixins.RetrieveModelMixin,
    mixins.UpdateModelMixin,
    viewsets.GenericViewSet,
):
    """/api/splits – shares of other users' expenses that are *mine*.

    GET lists splits whose contact is linked to me. PATCH ``{"settled":
    true}`` is allowed for me (I paid them back) or for the expense owner.
    """

    serializer_class = SharedSplitSerializer
    http_method_names = ["get", "patch", "head", "options"]

    def get_queryset(self):
        user = self.request.user
        queryset = Split.objects.select_related("expense__owner", "person")
        if self.action == "list":
            queryset = queryset.filter(person__linked_user=user)
            since = updated_since(self.request)
            if since is None:
                queryset = queryset.filter(expense__deleted=False)
            else:
                # Include splits whose expense was changed/deleted, so the
                # phone can update or hide them.
                queryset = queryset.filter(Q(modified__gte=since) | Q(expense__modified__gte=since))
            return queryset
        return queryset.filter(Q(person__linked_user=user) | Q(expense__owner=user))


class MeView(ServerTimeMixin, generics.GenericAPIView):
    """GET /api/me – who am I (lets the app check that a token still works)."""

    def get(self, request):
        return Response(
            {
                "username": request.user.username,
                "email": request.user.email,
                "server_time": request.server_time.isoformat(),
            }
        )

    def delete(self, request):
        password = request.data.get("password")
        if not isinstance(password, str) or not request.user.check_password(password):
            raise ValidationError({"password": "Check your current password."})
        request.user.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)
