from django.contrib.auth import get_user_model
from django.db import transaction
from django.db.models import Count, Q
from django.shortcuts import get_object_or_404
from rest_framework import generics, status
from rest_framework.exceptions import ValidationError
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from libraries.models import GamesLibrary
from libraries.serializers import LibrariesSerializer
from achievements.services import get_achievements
from .models import Friendship
from .serializers import (
    FriendshipSerializer, RegisterSerializer, UserProfileSerializer, UserSummarySerializer,
)

User = get_user_model()


def relationships(user_id):
    return Friendship.objects.filter(Q(user_low_id=user_id) | Q(user_high_id=user_id))


def profile_users():
    return User.objects.filter(is_active=True).annotate(
        library_count=Count("gameslibrary", distinct=True),
        friends_count=(
            Count("friendships_low", filter=Q(friendships_low__status="accepted", friendships_low__user_high__is_active=True), distinct=True)
            + Count("friendships_high", filter=Q(friendships_high__status="accepted", friendships_high__user_low__is_active=True), distinct=True)
        ),
    )


class RegisterView(generics.CreateAPIView):
    queryset = User.objects.all()
    permission_classes = [AllowAny]
    serializer_class = RegisterSerializer

    @transaction.atomic
    def perform_create(self, serializer):
        serializer.save()


class UserSearchView(generics.ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = UserSummarySerializer

    def get_queryset(self):
        query = self.request.query_params.get("search", "").strip()
        if len(query) < 2:
            return User.objects.none()
        return User.objects.filter(is_active=True, username__icontains=query).exclude(pk=self.request.user.pk).order_by("username", "pk")


class UserProfileView(generics.RetrieveAPIView):
    permission_classes = [AllowAny]
    serializer_class = UserProfileSerializer
    lookup_url_kwarg = "id"

    def get_queryset(self):
        return profile_users()

    def get_serializer_context(self):
        context = super().get_serializer_context()
        if self.request.user.is_authenticated:
            low, high = sorted([self.request.user.pk, self.kwargs["id"]])
            context["friendship"] = Friendship.objects.filter(user_low_id=low, user_high_id=high).first()
        return context


class MyProfileView(generics.RetrieveUpdateAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = UserProfileSerializer
    http_method_names = ["get", "patch", "head", "options"]

    def get_object(self):
        return get_object_or_404(profile_users(), pk=self.request.user.pk)


class UserLibraryView(generics.ListAPIView):
    serializer_class = LibrariesSerializer
    permission_classes = [AllowAny]

    def get_queryset(self):
        get_object_or_404(User, pk=self.kwargs["id"], is_active=True)
        return (
            GamesLibrary.objects.filter(user_id=self.kwargs["id"])
            .select_related("game")
            .order_by("id")
        )


class UserAchievementsView(APIView):
    permission_classes = [AllowAny]

    def get(self, request, id):
        get_object_or_404(User, pk=id, is_active=True)
        achievements = get_achievements(id)
        return Response({
            "total": len(achievements),
            "unlocked_count": sum(1 for achievement in achievements if achievement["unlocked"]),
            "achievements": achievements,
        })


class FriendsView(generics.ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = FriendshipSerializer

    def get_queryset(self):
        qs = relationships(self.request.user.pk).filter(user_low__is_active=True, user_high__is_active=True)
        relationship_status = self.request.query_params.get("status", "accepted")
        if relationship_status not in Friendship.Status.values:
            raise ValidationError({"status": "Nieprawidłowy status."})
        qs = qs.filter(status=relationship_status)
        direction = self.request.query_params.get("direction")
        if direction == "outgoing":
            qs = qs.filter(requested_by=self.request.user)
        elif direction == "incoming":
            qs = qs.exclude(requested_by=self.request.user)
        elif direction:
            raise ValidationError({"direction": "Nieprawidłowy kierunek."})
        return qs.select_related("user_low", "user_high")


class FriendshipView(APIView):
    permission_classes = [IsAuthenticated]

    def target(self, request, id):
        if request.user.pk == id:
            raise ValidationError({"detail": "Nie możesz dodać siebie do znajomych."})
        return get_object_or_404(User, pk=id, is_active=True)

    def post(self, request, id):
        target = self.target(request, id)
        low, high = sorted([request.user.pk, target.pk])
        relationship, created = Friendship.objects.get_or_create(
            user_low_id=low, user_high_id=high, defaults={"requested_by": request.user},
        )
        if not created:
            return Response({"detail": "Zaproszenie lub znajomość już istnieje."}, status=status.HTTP_400_BAD_REQUEST)
        return Response(FriendshipSerializer(relationship, context={"request": request}).data, status=status.HTTP_201_CREATED)

    def patch(self, request, id):
        self.target(request, id)
        if request.data.get("action") != "accept":
            raise ValidationError({"action": "Dozwolona akcja: accept."})
        with transaction.atomic():
            relationship = get_object_or_404(relationships(request.user.pk).select_for_update(), Q(user_low_id=id) | Q(user_high_id=id))
            if relationship.requested_by_id == request.user.pk:
                return Response({"detail": "Tylko odbiorca może zaakceptować zaproszenie."}, status=status.HTTP_403_FORBIDDEN)
            relationship.status = Friendship.Status.ACCEPTED
            relationship.save(update_fields=["status"])
        return Response(FriendshipSerializer(relationship, context={"request": request}).data)

    def delete(self, request, id):
        self.target(request, id)
        relationship = get_object_or_404(relationships(request.user.pk), Q(user_low_id=id) | Q(user_high_id=id))
        relationship.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)
