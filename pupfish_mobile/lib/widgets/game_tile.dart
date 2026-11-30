import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'game_cover.dart';

class GameTile extends StatelessWidget {
  const GameTile({super.key, required this.game, required this.onTap});
  final Map<String, dynamic> game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rating = game['rating'];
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
              child: Stack(
                children: [
                  Positioned.fill(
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
                  if (rating is num)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.surface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.star_rounded,
                              size: 13,
                              color: context.colors.accent,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              rating.toStringAsFixed(1).replaceAll('.', ','),
                              style: TextStyle(
                                color: context.colors.text,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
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
          ],
        ),
      ),
    );
  }
}
