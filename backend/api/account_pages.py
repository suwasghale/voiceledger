"""Public policy and an authenticated, CSRF-protected deletion form."""
from pathlib import Path

from django.contrib.auth import authenticate
from django.http import HttpResponse
from django.shortcuts import render
from django.views.decorators.cache import never_cache
from django.views.decorators.http import require_http_methods
from django.views.decorators.debug import sensitive_post_parameters


def privacy(request):
    policy = Path(__file__).resolve().parents[2] / "docs" / "PRIVACY.md"
    return HttpResponse(policy.read_text(encoding="utf8"), content_type="text/plain; charset=utf-8")


@never_cache
@sensitive_post_parameters("password")
@require_http_methods(["GET", "POST"])
def delete_account(request):
    if request.method == "POST":
        user = authenticate(request, username=request.POST.get("username", ""),
                            password=request.POST.get("password", ""))
        if user is not None and not user.is_staff and not user.is_superuser and request.POST.get("confirm") == "yes":
            user.delete()
            return render(request, "api/delete.html", {"deleted": True})
        return render(request, "api/delete.html", {"error": True}, status=400)
    return render(request, "api/delete.html")
