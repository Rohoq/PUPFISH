from rest_framework import viewsets
from api.permissions import IsOwnerOrReadOnly
from .models import PostComment
from .serializers import PostCommentSerializer


class PostCommentViewSet(viewsets.ModelViewSet):
    serializer_class = PostCommentSerializer
    permission_classes = [IsOwnerOrReadOnly]

    def get_queryset(self):
        qs = PostComment.objects.select_related("user", "post").all()
        post_id = self.request.query_params.get("post")
        if post_id:
            qs = qs.filter(post_id=post_id)
        return qs.order_by("created_at", "id")

    def perform_create(self, serializer):
        serializer.save(user=self.request.user)
