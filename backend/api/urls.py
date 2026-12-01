"""URLs of the API (no trailing slashes: /api/expenses, /api/expenses/7)."""
from django.urls import path
from rest_framework.routers import SimpleRouter

from . import views

router = SimpleRouter(trailing_slash=False)
router.register("expenses", views.ExpenseViewSet, basename="expense")
router.register("people", views.PersonViewSet, basename="person")
router.register("splits", views.SharedSplitViewSet, basename="split")

urlpatterns = [
    path("register", views.RegisterView.as_view(), name="register"),
    path("login", views.LoginView.as_view(), name="login"),
    path("me", views.MeView.as_view(), name="me"),
    *router.urls,
]
