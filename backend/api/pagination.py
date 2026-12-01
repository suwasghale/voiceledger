"""Pagination that also tells the phone the server's clock."""
from django.utils import timezone
from rest_framework.pagination import PageNumberPagination
from rest_framework.response import Response


class SyncPagination(PageNumberPagination):
    """Pages of 50 (``?page=2``) plus ``server_time``.

    The phone saves ``server_time`` from the first page and sends it back as
    ``?updated_since=`` next time. Using the *server's* clock means a phone
    with a wrong date cannot miss changes.
    """

    page_size_query_param = "page_size"
    max_page_size = 200

    def get_paginated_response(self, data):
        return Response(
            {
                "count": self.page.paginator.count,
                "next": self.get_next_link(),
                "previous": self.get_previous_link(),
                "server_time": self.request.server_time.isoformat(),
                "results": data,
            }
        )

    def paginate_queryset(self, queryset, request, view=None):
        # Remember "now" *before* reading, so nothing saved during the
        # request can fall between two syncs.
        request.server_time = getattr(request, "server_time", None) or timezone.now()
        return super().paginate_queryset(queryset, request, view)

    def get_paginated_response_schema(self, schema):
        result = super().get_paginated_response_schema(schema)
        result["properties"]["server_time"] = {"type": "string", "format": "date-time"}
        return result
