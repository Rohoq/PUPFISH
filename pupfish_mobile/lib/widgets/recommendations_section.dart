import 'dart:async';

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

class _RecommendationsSectionState extends State<RecommendationsSection>
    with AutomaticKeepAliveClientMixin {
  late Future<Map<String, dynamic>> _recommendations;
  Map<String, dynamic>? _lastData;
  Timer? _pollTimer;
  int _loadVersion = 0;
  int _polls = 0;
  int _visibleCount = 3;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _recommendations = _load();
  }

  Future<Map<String, dynamic>> _load() {
    final version = ++_loadVersion;
    _pollTimer?.cancel();
    final future = Future<Map<String, dynamic>>.sync(widget.loadRecommendations)
        .then((data) {
          if (mounted && version == _loadVersion) {
            _lastData = data;
            if ((data['status'] == 'pending' ||
                    data['status'] == 'refreshing') &&
                _polls < 20) {
              final seconds = (data['retry_after'] as num? ?? 3).toInt().clamp(
                2,
                10,
              );
              _pollTimer = Timer(Duration(seconds: seconds), () {
                if (!mounted) return;
                setState(() {
                  _polls++;
                  _recommendations = _load();
                });
              });
            }
          }
          return data;
        });
    // Timer-triggered requests may finish before FutureBuilder's next frame.
    future.ignore();
    return future;
  }

  void _retry() {
    setState(() {
      _polls = 0;
      _recommendations = _load();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant RecommendationsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loadRecommendations != widget.loadRecommendations) {
      _lastData = null;
      _polls = 0;
      _recommendations = _load();
      _visibleCount = 3;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(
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
            if (snapshot.connectionState != ConnectionState.done &&
                snapshot.data == null &&
                _lastData == null) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError && _lastData == null) {
              return EmptyState(
                title: 'Propozycje na chwilę odpłynęły',
                description: 'Nie udało się pobrać rekomendacji.',
                action: OutlinedButton(
                  onPressed: _retry,
                  child: const Text('Spróbuj ponownie'),
                ),
              );
            }
            final data = snapshot.data ?? _lastData ?? {};
            final games = (data['results'] as List? ?? [])
                .cast<Map<String, dynamic>>();
            final personalized = data['personalized'] == true;
            final refreshing =
                data['status'] == 'pending' || data['status'] == 'refreshing';
            if (games.isEmpty && refreshing) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Column(
                  children: [
                    if (_polls < 20 && !snapshot.hasError)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 14),
                        child: CircularProgressIndicator(),
                      ),
                    const Text('Przygotowujemy Twoje propozycje'),
                    const SizedBox(height: 8),
                    Text(
                      'Nowe gry pojawią się tutaj po zakończeniu przygotowania listy.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.colors.muted,
                        fontSize: 12,
                      ),
                    ),
                    if (_polls >= 20 || snapshot.hasError)
                      TextButton(
                        onPressed: _retry,
                        child: const Text('Sprawdź ponownie'),
                      ),
                  ],
                ),
              );
            }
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
                if (refreshing || snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          snapshot.hasError
                              ? 'Nie udało się odświeżyć propozycji.'
                              : 'Odświeżamy propozycje. Możesz przeglądać poprzednią listę.',
                          style: TextStyle(
                            color: context.colors.muted,
                            fontSize: 12,
                          ),
                        ),
                        if (snapshot.hasError || _polls >= 20)
                          TextButton(
                            onPressed: _retry,
                            child: const Text('Spróbuj ponownie'),
                          ),
                      ],
                    ),
                  ),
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
  }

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
