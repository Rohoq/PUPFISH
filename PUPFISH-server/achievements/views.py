from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework.permissions import IsAuthenticated

from .services import get_achievements


class AchievementsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        achievements = get_achievements(request.user.pk)

        return Response({
            "total": len(achievements),
            "unlocked_count": sum(
                1 for a in achievements if a["unlocked"]
            ),
            "achievements": achievements,
        })