import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/space_widgets.dart';
import '../widgets/top_games.dart';
import 'games_screen.dart';
import 'posts_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onDiscover, this.onProfile});
  final VoidCallback? onDiscover;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(onProfile: onProfile),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
      children: [
        const ScreenHeading(
          title: 'Dla Ciebie',
          subtitle: 'Twoja kolejna ulubiona gra czeka na odkrycie.',
        ),
        const SizedBox(height: 24),
        const FeaturePlaceholder(
          title: 'Dopasowane do Twojego stylu',
          description:
              'Personalizowane rekomendacje są w przygotowaniu. Tymczasem odkrywaj katalog i gry najwyżej oceniane przez społeczność.',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed:
              onDiscover ??
              () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const GamesScreen()),
              ),
          icon: const Icon(Icons.search_rounded, size: 19),
          label: const Text('Odkrywaj gry'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const PostsScreen()),
          ),
          icon: const Icon(Icons.forum_outlined, size: 19),
          label: const Text('Dyskusje społeczności'),
        ),
        const SizedBox(height: 32),
        const Text(
          'Najlepsze gry według\nspołeczności',
          style: TextStyle(
            fontSize: 22,
            height: 1.3,
            fontWeight: FontWeight.w600,
            letterSpacing: -.4,
            color: AppColors.text,
          ),
        ),
        const SizedBox(height: 20),
        const TopGames(),
      ],
    ),
  );
}
