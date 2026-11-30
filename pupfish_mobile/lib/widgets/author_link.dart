import 'package:flutter/material.dart';
import '../screens/profile_screen.dart';
import '../theme/app_theme.dart';

class AuthorLink extends StatelessWidget {
  const AuthorLink({
    super.key,
    required this.userId,
    required this.username,
    this.fontSize = 13,
  });
  final int? userId;
  final String username;
  final double fontSize;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(6),
    onTap: userId == null
        ? null
        : () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ProfileScreen(userId: userId),
            ),
          ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        username,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: context.colors.accent,
          fontWeight: FontWeight.w700,
          fontSize: fontSize,
        ),
      ),
    ),
  );
}
