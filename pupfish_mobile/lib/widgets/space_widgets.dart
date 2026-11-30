import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';

class FishMark extends StatelessWidget {
  const FishMark({super.key, this.size = 38});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/Devils_Hole_Pupfish.webp',
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
    excludeFromSemantics: true,
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const FishMark(),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          'PUPFISH',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Roboto',
            color: context.colors.accent,
            fontSize: 21,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.2,
          ),
        ),
      ),
    ],
  );
}

class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ThemeScope.maybeOf(context);
    if (controller == null) return const SizedBox.shrink();
    final dark = controller.mode == ThemeMode.dark;
    return IconButton(
      tooltip: dark ? 'Włącz jasny motyw' : 'Włącz ciemny motyw',
      onPressed: controller.toggle,
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: context.colors.accent,
      ),
      icon: Icon(
        dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        size: 22,
      ),
    );
  }
}

class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ThemeScope.maybeOf(context);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Wygląd aplikacji',
            style: TextStyle(
              color: context.colors.text,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Wybierz swój rytm. Zapamiętamy go na kolejną wizytę.',
            style: TextStyle(
              color: context.colors.muted,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                value: ThemeMode.light,
                icon: Icon(Icons.light_mode_outlined),
                label: Text('Jasny'),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                icon: Icon(Icons.dark_mode_outlined),
                label: Text('Ciemny'),
              ),
            ],
            selected: {
              controller?.mode ??
                  (Theme.of(context).brightness == Brightness.dark
                      ? ThemeMode.dark
                      : ThemeMode.light),
            },
            onSelectionChanged: controller == null
                ? null
                : (selection) => controller.setMode(selection.single),
          ),
        ],
      ),
    );
  }
}

class SpaceAppBar extends StatelessWidget implements PreferredSizeWidget {
  const SpaceAppBar({super.key, this.onProfile, this.showBack = false});
  final VoidCallback? onProfile;
  final bool showBack;
  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) => AppBar(
    automaticallyImplyLeading: showBack,
    toolbarHeight: 76,
    titleSpacing: showBack ? 0 : 20,
    backgroundColor: context.colors.navigation,
    title: const BrandMark(),
    shape: Border(bottom: BorderSide(color: context.colors.border)),
    actions: actionsFor(context),
  );

  static List<Widget> actionsFor(BuildContext context) => [
    const ThemeToggleButton(),
    IconButton.outlined(
      tooltip: 'Powiadomienia',
      onPressed: () => showComingSoon(
        context,
        'Na bieżąco z ławicą',
        'Powiadomienia i zaproszenia pojawią się tutaj po uruchomieniu obsługi znajomych.',
      ),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        side: BorderSide(color: context.colors.border),
        shape: const CircleBorder(),
        foregroundColor: context.colors.text,
      ),
      icon: const Icon(Icons.notifications_none_rounded, size: 21),
    ),
    const SizedBox(width: 16),
  ];
}

class ScreenHeading extends StatelessWidget {
  const ScreenHeading({
    super.key,
    required this.title,
    required this.subtitle,
    this.eyebrow = 'Twój świat gier',
    this.action,
  });
  final String title, subtitle, eyebrow;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        eyebrow.toUpperCase(),
        style: TextStyle(
          color: context.colors.accent,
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
              style: TextStyle(
                color: context.colors.text,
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
      if (subtitle.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(
          subtitle,
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 13,
            height: 1.6,
          ),
        ),
      ],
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
    color: context.colors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: context.colors.border),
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
      color: context.colors.primarySoft,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      'Wkrótce',
      style: TextStyle(
        color: context.colors.accent,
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
  final String title, description;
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
                color: context.colors.primarySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: context.colors.accent, size: 24),
            ),
            const Spacer(),
            const ComingSoonBadge(),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          title,
          style: TextStyle(
            color: context.colors.text,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          description,
          style: TextStyle(
            color: context.colors.muted,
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
    child: SingleChildScrollView(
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

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      'playing' => context.colors.accent,
      'completed' => context.colors.green,
      'dropped' => context.colors.rose,
      _ => context.colors.muted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        labels[state] ?? 'Bez statusu',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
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
  final String title, description;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SurfaceCard(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
    child: Column(
      children: [
        Icon(icon, size: 36, color: context.colors.accent),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: context.colors.text,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          description,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.colors.muted,
            height: 1.6,
            fontSize: 13,
          ),
        ),
        if (action != null) ...[const SizedBox(height: 16), action!],
      ],
    ),
  );
}
