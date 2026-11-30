import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../screens/game_details_screen.dart';
import '../services/game_service.dart';
import 'game_cover.dart';
import 'game_ratings.dart';

class TopGames extends StatefulWidget {
  const TopGames({
    super.key,
    this.loadGames,
    this.title = 'TOP 10 społeczności IGDB',
  });
  final Future<List<Map<String, dynamic>>> Function()? loadGames;
  final String title;

  @override
  State<TopGames> createState() => _TopGamesState();
}

class _TopGamesState extends State<TopGames> {
  late Future<List<Map<String, dynamic>>> _games;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _games = (widget.loadGames ?? GameService().getTopGames)();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          widget.title,
          style: TextStyle(
            color: context.colors.text,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _games,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return Column(
              children: [
                const Text('Nie udało się pobrać rankingu.'),
                TextButton(
                  onPressed: () => setState(_load),
                  child: const Text('Spróbuj ponownie'),
                ),
              ],
            );
          }
          final games = snapshot.data ?? [];
          if (games.isEmpty) return const Text('Brak ocenionych gier.');
          return Column(
            children: [
              for (var index = 0; index < games.length; index++)
                _gameCard(context, games[index], index),
            ],
          );
        },
      ),
    ],
  );

  Widget _gameCard(BuildContext context, Map<String, dynamic> game, int index) {
    final explicitIgdb = game['igdb_user_rating'];
    final rawIgdb = game['rating'];
    final igdb = explicitIgdb is num
        ? explicitIgdb
        : rawIgdb is num
        ? rawIgdb / 10
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        color: context.colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: context.colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => GameDetailsScreen(game: game),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    GameCover(
                      url: game['cover_url'] as String?,
                      gameId: game['id'] as int,
                    ),
                    Positioned(
                      top: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.primary,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          '#${index + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        game['name'] as String? ?? 'Bez nazwy',
                        style: TextStyle(
                          color: context.colors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (igdb != null) ...[
                        const SizedBox(height: 7),
                        Text(
                          'Społeczność IGDB: ${GameRatings.scoreLabel(igdb)}',
                          style: TextStyle(
                            color: context.colors.accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      GameRatings(game: game, compact: true),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
