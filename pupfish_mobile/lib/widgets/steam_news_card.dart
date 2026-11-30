import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

import '../services/steam_news_content.dart';

class SteamNewsCard extends StatelessWidget {
  const SteamNewsCard({super.key, required this.news, this.onTap});

  final Map<String, dynamic> news;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final title = news['title'] as String? ?? '';
    final contents = SteamNewsContent.toPlainText(
      news['contents'] as String? ?? '',
    );
    final author = news['author'] as String? ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: context.colors.text,
                      ),
                    ),
                  ),
                  if (onTap != null)
                    Tooltip(
                      message: 'Czytaj w aplikacji',
                      child: Icon(
                        Icons.article_outlined,
                        size: 18,
                        color: context.colors.accent,
                      ),
                    ),
                ],
              ),
              if (author.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  author,
                  style: TextStyle(fontSize: 12, color: context.colors.muted),
                ),
              ],
              if (contents.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  contents,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: context.colors.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
