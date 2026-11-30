import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Scores from independent audiences. Both are displayed on a 0–10 scale.
class GameRatings extends StatelessWidget {
  const GameRatings({
    super.key,
    required this.game,
    this.compact = false,
    this.playersFirst = false,
  });
  final Map<String, dynamic> game;
  final bool compact;
  final bool playersFirst;

  static String scoreLabel(num score) =>
      '${score.toStringAsFixed(1).replaceAll('.', ',')}/10';

  static String countLabel(int count) {
    if (count == 1) return '1 ocena';
    if (count % 10 >= 2 &&
        count % 10 <= 4 &&
        (count % 100 < 12 || count % 100 > 14)) {
      return '$count oceny';
    }
    return '$count ocen';
  }

  @override
  Widget build(BuildContext context) {
    final criticCount =
        (game['critic_rating_count'] as num?)?.toInt() ??
        (game['aggregated_rating_count'] as num?)?.toInt() ??
        0;
    final explicitCritic = game['critic_rating'];
    final rawCritic = game['aggregated_rating'];
    final critic = explicitCritic is num
        ? explicitCritic
        : rawCritic is num
        ? rawCritic / 10
        : null;
    final playerCount = (game['community_rating_count'] as num?)?.toInt() ?? 0;
    final player = game['community_rating'];
    final critics = _rating(
      context,
      'Krytycy IGDB',
      critic,
      criticCount,
      Icons.rate_review_outlined,
    );
    final players = _rating(
      context,
      'Gracze Pupfish',
      player is num ? player : null,
      playerCount,
      Icons.people_outline_rounded,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        playersFirst ? players : critics,
        SizedBox(height: compact ? 7 : 14),
        playersFirst ? critics : players,
      ],
    );
  }

  Widget _rating(
    BuildContext context,
    String label,
    num? score,
    int count,
    IconData icon,
  ) {
    final valid =
        score != null &&
        score.isFinite &&
        score >= 0 &&
        score <= 10 &&
        count > 0;
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: context.colors.muted, fontSize: 10),
          ),
          const SizedBox(height: 2),
          Wrap(
            spacing: 5,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                valid ? scoreLabel(score) : 'Brak ocen',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (valid)
                Text(
                  '($count)',
                  style: TextStyle(color: context.colors.muted, fontSize: 10),
                ),
            ],
          ),
        ],
      );
    }
    return Row(
      children: [
        Icon(icon, color: context.colors.accent, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: context.colors.muted, fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              valid ? scoreLabel(score) : 'Brak ocen',
              style: TextStyle(
                color: context.colors.text,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (valid)
              Text(
                countLabel(count),
                style: TextStyle(color: context.colors.muted, fontSize: 11),
              ),
          ],
        ),
      ],
    );
  }
}
