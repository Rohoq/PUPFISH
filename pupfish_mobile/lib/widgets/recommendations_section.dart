import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'game_cover.dart';
import 'game_ratings.dart';
import 'space_widgets.dart';

class RecommendationsSection extends StatefulWidget {
  const RecommendationsSection({
    super.key,
    required this.loadRecommendations,
    required this.onOpenGame,
    this.onOpenLibrary,
  });
  final Future<Map<String, dynamic>> Function() loadRecommendations;
  final ValueChanged<Map<String, dynamic>> onOpenGame;
  final VoidCallback? onOpenLibrary;

  @override
  State<RecommendationsSection> createState() => _RecommendationsSectionState();
}

class _RecommendationsSectionState extends State<RecommendationsSection> {
  late Future<Map<String, dynamic>> _recommendations;
  int _visibleCount = 3;
  @override
  void initState() {
    super.initState();
    _recommendations = widget.loadRecommendations();
  }

  @override
  void didUpdateWidget(covariant RecommendationsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loadRecommendations != widget.loadRecommendations) {
      _recommendations = widget.loadRecommendations();
      _visibleCount = 3;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Dla Ciebie',
        style: TextStyle(
          color: context.colors.text,
          fontSize: 21,
          fontWeight: FontWeight.w700,
          letterSpacing: -.4,
        ),
      ),
      const SizedBox(height: 14),
      FutureBuilder<Map<String, dynamic>>(
        future: _recommendations,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return EmptyState(
              title: 'Propozycje na chwilę odpłynęły',
              description: 'Nie udało się pobrać rekomendacji.',
              action: OutlinedButton(
                onPressed: () => setState(() {
                  _recommendations = widget.loadRecommendations();
                  _visibleCount = 3;
                }),
                child: const Text('Spróbuj ponownie'),
              ),
            );
          }
          final data = snapshot.data ?? {};
          final games = (data['results'] as List? ?? [])
              .cast<Map<String, dynamic>>();
          final personalized = data['personalized'] == true;
          if (games.isEmpty) {
            return EmptyState(
              title: 'Kolejne odkrycia przed Tobą',
              description:
                  'Oceń gry w swojej bibliotece. Nowe propozycje pojawią się, gdy znajdziemy pasujące tytuły.',
              action: widget.onOpenLibrary == null
                  ? null
                  : TextButton(
                      onPressed: widget.onOpenLibrary,
                      child: const Text('Oceń gry w bibliotece'),
                    ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  personalized
                      ? 'Propozycje na podstawie Twojej biblioteki i ocen znajomych.'
                      : 'Na dobry początek: dobrze oceniane gry. Oceń kilka gier w bibliotece, aby dopasować propozycje do siebie.',
                  style: TextStyle(
                    color: context.colors.muted,
                    fontSize: 12,
                    height: 1.6,
                  ),
                ),
              ),
              if (!personalized && widget.onOpenLibrary != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: OutlinedButton.icon(
                    onPressed: widget.onOpenLibrary,
                    icon: const Icon(Icons.library_books_outlined),
                    label: const Text('Oceń gry w bibliotece'),
                  ),
                ),
              for (final game in games.take(_visibleCount))
                _gameCard(context, game),
              if (games.length > _visibleCount)
                OutlinedButton(
                  onPressed: () => setState(() => _visibleCount += 3),
                  child: const Text('Pokaż więcej propozycji'),
                ),
              if (_visibleCount > 3)
                TextButton(
                  onPressed: () => setState(() => _visibleCount = 3),
                  child: const Text('Pokaż mniej'),
                ),
            ],
          );
        },
      ),
    ],
  );

  Widget _gameCard(BuildContext context, Map<String, dynamic> game) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => widget.onOpenGame(game),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GameCover(
                  gameId: game['id'] as int?,
                  url: game['cover_url'] as String?,
                  width: 62,
                  height: 82,
                  borderRadius: 10,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        game['name'] as String? ?? 'Gra',
                        style: TextStyle(
                          color: context.colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        game['recommendation_reason'] as String? ??
                            'Gra warta odkrycia.',
                        style: TextStyle(
                          color: context.colors.muted,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            GameRatings(game: game),
          ],
        ),
      ),
    ),
  );
}
