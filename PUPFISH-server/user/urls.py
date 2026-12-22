from django.urls import path
from .views import FriendsView, FriendshipView, MyProfileView, UserAchievementsView, UserLibraryView, UserProfileView, UserSearchView

urlpatterns = [
    path("", UserSearchView.as_view()),
    path("me/", MyProfileView.as_view()),
    path("friends/", FriendsView.as_view()),
    path("<int:id>/", UserProfileView.as_view()),
    path("<int:id>/friendship/", FriendshipView.as_view()),
    path("<int:id>/library/", UserLibraryView.as_view()),
    path("<int:id>/achievements/", UserAchievementsView.as_view()),
]
