import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 34,
        height: 34,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppColors.primary.withValues(alpha: .3)),
        ),
        child: Image.asset('assets/Devils_Hole_Pupfish.webp'),
      ),
      const SizedBox(width: 9),
      const Flexible(
        child: Text.rich(
          TextSpan(
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w800,
              letterSpacing: -.8,
            ),
            children: [
              TextSpan(
                text: 'pup',
                style: TextStyle(color: AppColors.text),
              ),
              TextSpan(
                text: 'fish',
                style: TextStyle(color: AppColors.lavender),
              ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

class SpaceAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SpaceAppBar({super.key, this.onProfile});
  final VoidCallback? onProfile;

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  Widget build(BuildContext context) => AppBar(
    automaticallyImplyLeading: false,
    toolbarHeight: 72,
    titleSpacing: 20,
    title: const BrandMark(),
    shape: const Border(bottom: BorderSide(color: AppColors.border)),
    actions: [
      IconButton.outlined(
        tooltip: 'Powiadomienia',
        onPressed: () => showComingSoon(
          context,
          'Powiadomienia',
          'Tutaj pojawią się zaproszenia i aktualności od znajomych.',
        ),
        style: IconButton.styleFrom(
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: const Icon(Icons.notifications_none_rounded, size: 21),
      ),
      if (onProfile != null) ...[
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: 'Twój profil',
          onPressed: onProfile,
          style: IconButton.styleFrom(backgroundColor: AppColors.primarySoft),
          icon: const Icon(
            Icons.person_outline_rounded,
            color: AppColors.lavender,
          ),
        ),
      ],
      const SizedBox(width: 16),
    ],
  );
}

class ScreenHeading extends StatelessWidget {
  const ScreenHeading({
    super.key,
    required this.title,
    required this.subtitle,
    this.action,
  });
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        '●  TWÓJ GAMINGOWY ŚWIAT',
        style: TextStyle(
          color: AppColors.lavender,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.7,
        ),
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                color: AppColors.text,
                fontSize: 29,
                height: 1.15,
                letterSpacing: -.8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (action != null) ...[const SizedBox(width: 12), action!],
        ],
      ),
      const SizedBox(height: 8),
      Text(
        subtitle,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 13,
          height: 1.5,
        ),
      ),
    ],
  );
}

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: AppColors.border),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class ComingSoonBadge extends StatelessWidget {
  const ComingSoonBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Text(
      'Wkrótce',
      style: TextStyle(
        color: AppColors.lavender,
        fontSize: 10,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class FeaturePlaceholder extends StatelessWidget {
  const FeaturePlaceholder({
    super.key,
    required this.title,
    required this.description,
    this.icon = Icons.auto_awesome_outlined,
  });
  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.lavender, size: 24),
            ),
            const Spacer(),
            const ComingSoonBadge(),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          title,
          style: const TextStyle(
            color: AppColors.text,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          description,
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 13,
            height: 1.6,
          ),
        ),
      ],
    ),
  );
}

Future<void> showComingSoon(
  BuildContext context,
  String title,
  String description,
) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FeaturePlaceholder(title: title, description: description),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Rozumiem'),
            ),
          ),
        ],
      ),
    ),
  ),
);

class LibraryStatusBadge extends StatelessWidget {
  const LibraryStatusBadge({super.key, required this.state});
  final String? state;

  static const labels = {
    'playing': 'W trakcie',
    'completed': 'Ukończona',
    'dropped': 'Porzucona',
  };
  static const colors = {
    'playing': AppColors.lavender,
    'completed': AppColors.green,
    'dropped': AppColors.rose,
  };

  @override
  Widget build(BuildContext context) {
    final color = colors[state] ?? AppColors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '●  ${labels[state] ?? 'Bez statusu'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.description,
    this.icon = Icons.library_books_outlined,
    this.action,
  });
  final String title;
  final String description;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
    child: Column(
      children: [
        Icon(icon, size: 36, color: AppColors.lavender),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          description,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.muted,
            height: 1.6,
            fontSize: 13,
          ),
        ),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}
