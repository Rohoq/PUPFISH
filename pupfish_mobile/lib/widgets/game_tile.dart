import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'game_cover.dart';
import 'game_ratings.dart';

class GameTile extends StatelessWidget {
  const GameTile({
    super.key,
    required this.game,
    required this.onTap,
    this.playersFirst = false,
  });
  final Map<String, dynamic> game;
  final VoidCallback onTap;
  final bool playersFirst;

  @override
  Widget build(BuildContext context) {
    final release = game['release_date']?.toString();
    final year = release == null || release.isEmpty
        ? 'Premiera nieznana'
        : release.split('-').first;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: .75,
              child: LayoutBuilder(
                builder: (context, constraints) => GameCover(
                  url: game['cover_url'] as String?,
                  gameId: game['id'] as int?,
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  borderRadius: 16,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              game['name'] as String? ?? 'Bez nazwy',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.colors.text,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              year,
              style: TextStyle(color: context.colors.muted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            GameRatings(game: game, compact: true, playersFirst: playersFirst),
          ],
        ),
      ),
    );
  }
}
