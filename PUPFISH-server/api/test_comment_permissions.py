from types import SimpleNamespace

from django.contrib.auth import get_user_model
from django.contrib.auth.models import AnonymousUser
from django.test import SimpleTestCase

from api.permissions import IsOwnerOrReadOnly
from game_comment.models import GameComment
from game_comment.serializers import GameCommentSerializer
from post_comment.models import PostComment
from post_comment.serializers import PostCommentSerializer
from posts.models import Post
from posts.serializers import PostSerializer


class CommentDeleteVisibilityTests(SimpleTestCase):
    def test_post_delete_visibility_matches_permission(self):
        User = get_user_model()
        author = User(pk=11, username="author")
        post = Post(user=author, title="Example", content="Content")
        for user, expected in (
            (author, True), (User(pk=12), False), (AnonymousUser(), False),
            (User(pk=13, is_staff=True, is_superuser=True), False),
        ):
            with self.subTest(user=user):
                request = SimpleNamespace(user=user, method="DELETE")
                serializer = PostSerializer(post, context={"request": request})
                self.assertEqual(serializer.data["can_delete"], expected)
                self.assertTrue(serializer.fields["can_delete"].read_only)
                permission = IsOwnerOrReadOnly()
                self.assertEqual(bool(
                    permission.has_permission(request, None)
                    and permission.has_object_permission(request, None, post)
                ), expected)
        self.assertFalse(PostSerializer(post).data["can_delete"])

    def test_delete_visibility_matches_backend_permission_for_both_comment_types(self):
        User = get_user_model()
        author = User(pk=11, username="author")
        visitor = User(pk=12, username="visitor")
        for model, serializer_class in (
            (GameComment, GameCommentSerializer),
            (PostComment, PostCommentSerializer),
        ):
            comment = model(user=author, comment="Example")
            for user, expected in (
                (author, True), (visitor, False), (AnonymousUser(), False),
                (User(pk=13, is_staff=True, is_superuser=True), False),
            ):
                with self.subTest(model=model.__name__, user=user, expected=expected):
                    request = SimpleNamespace(user=user, method="DELETE")
                    serializer = serializer_class(comment, context={"request": request})
                    self.assertEqual(serializer.data["can_delete"], expected)
                    permission = IsOwnerOrReadOnly()
                    allowed = bool(
                        permission.has_permission(request, None)
                        and permission.has_object_permission(request, None, comment)
                    )
                    self.assertEqual(allowed, expected)

    def test_without_request_delete_is_hidden_and_field_is_read_only(self):
        for model, serializer_class in (
            (GameComment, GameCommentSerializer),
            (PostComment, PostCommentSerializer),
        ):
            serializer = serializer_class(
                model(user=get_user_model()(pk=11, username="author"), comment="Example")
            )
            self.assertFalse(serializer.data["can_delete"])
            self.assertTrue(serializer.fields["can_delete"].read_only)
