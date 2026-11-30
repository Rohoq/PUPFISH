import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../screens/game_details_screen.dart';
import '../services/game_service.dart';
import 'game_cover.dart';

class TopGames extends StatefulWidget {
  const TopGames({super.key, this.loadGames, this.title = 'TOP 10 gier'});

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
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: 14),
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
              if (games.isEmpty) {
                return const Text('Brak ocenionych gier.');
              }
              return Column(
                children: [
                  for (var index = 0; index < games.length; index++)
                    Padding(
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
                            MaterialPageRoute(
                              builder: (_) =>
                                  GameDetailsScreen(game: games[index]),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Stack(
                                  children: [
                                    GameCover(
                                      url: games[index]['cover_url'] as String?,
                                      gameId: games[index]['id'] as int,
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
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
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
                                  child: Text(
                                    games[index]['name'] as String? ??
                                        'Bez nazwy',
                                    style: TextStyle(
                                      color: context.colors.text,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: context.colors.primarySoft,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        (games[index]['rating'] as num)
                                            .toStringAsFixed(1),
                                        style: TextStyle(
                                          color: context.colors.text,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Icon(
                                        Icons.star_rounded,
                                        size: 19,
                                        color: context.colors.amber,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
