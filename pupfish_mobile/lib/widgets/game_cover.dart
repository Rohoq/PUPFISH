import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../theme/app_theme.dart';
import '../config/api_config.dart';

class GameCover extends StatelessWidget {
  const GameCover({
    super.key,
    this.url,
    this.gameId,
    this.width = 72,
    this.height = 96,
    this.borderRadius = 14,
  });

  final String? url;
  final int? gameId;
  final double width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final coverUrl = url?.trim();
    final imageUrl = coverUrl != null && coverUrl.isNotEmpty
        ? coverUrl
        : gameId != null
        ? '${ApiConfig.baseUrl}/games/$gameId/thumbnail/'
        : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: imageUrl == null || imageUrl.isEmpty
            ? const _CoverPlaceholder()
            : CachedNetworkImage(
                imageUrl: imageUrl,
                fit: BoxFit.cover,
                placeholder: (_, _) => const _CoverPlaceholder(),
                errorWidget: (_, _, _) => const _CoverPlaceholder(),
              ),
      ),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colors.primarySoft,
      child: Center(
        child: Icon(
          Icons.videogame_asset_rounded,
          color: context.colors.accent,
          size: 30,
        ),
      ),
    );
  }
}
