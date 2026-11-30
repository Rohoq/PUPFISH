from rest_framework import serializers
from django.contrib.auth import get_user_model
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError
from django.db import IntegrityError, transaction
import secrets

from .models import Friendship

User = get_user_model()


class RegisterSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True, trim_whitespace=False)

    class Meta:
        model = User
        fields = ["username", "email", "password"]
        extra_kwargs = {"username": {"required": False, "allow_blank": True}}

    def validate(self, attrs):
        user = User(username=attrs.get("username", ""), email=attrs.get("email", ""))
        try:
            validate_password(attrs["password"], user=user)
        except ValidationError as exc:
            raise serializers.ValidationError({"password": exc.messages})
        return attrs

    def create(self, validated_data):
        if validated_data.get("username"):
            return User.objects.create_user(**validated_data)
        for _ in range(10):
            validated_data["username"] = f"pupfish_{secrets.token_hex(4)}"
            try:
                with transaction.atomic():
                    return User.objects.create_user(**validated_data)
            except IntegrityError:
                if not User.objects.filter(username=validated_data["username"]).exists():
                    raise
        raise serializers.ValidationError({"username": "Nie udało się nadać nazwy. Spróbuj ponownie."})


class UserSummarySerializer(serializers.ModelSerializer):
    class Meta:
        model = User
        fields = ["id", "username"]
        read_only_fields = fields


class FriendshipSerializer(serializers.ModelSerializer):
    user = serializers.SerializerMethodField()
    direction = serializers.SerializerMethodField()

    def get_user(self, obj):
        me = self.context["request"].user.pk
        return UserSummarySerializer(obj.user_high if obj.user_low_id == me else obj.user_low).data

    def get_direction(self, obj):
        return "outgoing" if obj.requested_by_id == self.context["request"].user.pk else "incoming"

    class Meta:
        model = Friendship
        fields = ["user", "status", "direction", "created_at"]
        read_only_fields = fields


class UserProfileSerializer(serializers.ModelSerializer):
    library_count = serializers.IntegerField(read_only=True)
    friends_count = serializers.IntegerField(read_only=True)
    is_self = serializers.SerializerMethodField()
    friendship = serializers.SerializerMethodField()

    def get_is_self(self, obj):
        return self.context["request"].user.pk == obj.pk

    def get_friendship(self, obj):
        relationship = self.context.get("friendship")
        if relationship is None:
            return None
        return {
            "status": relationship.status,
            "direction": "outgoing" if relationship.requested_by_id == self.context["request"].user.pk else "incoming",
        }

    class Meta:
        model = User
        fields = ["id", "username", "date_joined", "library_count", "friends_count", "is_self", "friendship"]
        read_only_fields = ["id", "date_joined", "library_count", "friends_count", "is_self", "friendship"]
