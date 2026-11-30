import 'package:flutter/material.dart';
import '../services/game_service.dart';
import '../services/post_service.dart';
import '../theme/app_theme.dart';
import '../widgets/game_cover.dart';
import '../widgets/game_tile.dart';
import '../widgets/space_widgets.dart';
import '../widgets/top_games.dart';
import '../widgets/scrolling_page.dart';
import '../widgets/recommendations_section.dart';
import 'game_details_screen.dart';
import 'games_screen.dart';
import 'library_screen.dart';
import 'posts_screen.dart';
import 'post_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.gameService,
    this.postService,
    this.onDiscover,
    this.onLibrary,
    this.onDiscussions,
  });
  final GameService? gameService;
  final PostService? postService;
  final VoidCallback? onDiscover, onLibrary, onDiscussions;

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  late final _gameService = widget.gameService ?? GameService();
  int _recommendationsVersion = 0;
  late Future<List<Map<String, dynamic>>> _topGames;
  late Future<Map<String, dynamic>?> _posts;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _topGames = _gameService.getTopGames();
    _recommendationsVersion++;
    _posts = (widget.postService ?? PostService())
        .getPosts()
        .then<Map<String, dynamic>?>(
          (data) => data,
          onError: (Object _) => null,
        );
  }

  Future<void> refresh() async {
    setState(_load);
    await _topGames.then<void>((_) {}, onError: (Object _) {});
  }

  void _discover() {
    if (widget.onDiscover != null) {
      widget.onDiscover!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const GamesScreen()),
    );
  }

  void _discussions() {
    if (widget.onDiscussions != null) {
      widget.onDiscussions!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const PostsScreen()),
    );
  }

  void _library() {
    if (widget.onLibrary != null) {
      widget.onLibrary!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const LibraryScreen()),
    );
  }

  void _openGame(Map<String, dynamic> game) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => GameDetailsScreen(game: game, gameService: _gameService),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: _topGames,
      builder: (context, snapshot) {
        final games = snapshot.data ?? [];
        final featured =
            games
                .where(
                  (g) => (g['name'] as String? ?? '').toLowerCase().contains(
                    'stardew valley',
                  ),
                )
                .firstOrNull ??
            games.firstOrNull;
        return RefreshIndicator(
          onRefresh: refresh,
          child: ScrollingPage(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
            children: [
              Text(
                'Cześć! Dobrze Cię widzieć.',
                style: TextStyle(color: context.colors.muted, fontSize: 13),
              ),
              const SizedBox(height: 10),
              Text(
                'Dobrze trafiłeś.',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 31,
                  height: 1.15,
                  letterSpacing: -1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Małe odkrycia. Wielkie przygody. Twój świat gier.',
                style: TextStyle(
                  color: context.colors.muted,
                  fontSize: 13,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 26),
              _hero(featured),
              const SizedBox(height: 30),
              RecommendationsSection(
                key: ValueKey(_recommendationsVersion),
                loadRecommendations: _gameService.getRecommendations,
                onOpenGame: _openGame,
                onOpenLibrary: _library,
              ),
              const SizedBox(height: 30),
              Text(
                'Najlepsze gry według graczy Pupfish',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
              const SizedBox(height: 18),
              if (snapshot.connectionState != ConnectionState.done)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.hasError)
                EmptyState(
                  title: 'Fala na chwilę ucichła.',
                  description: 'Nie udało się pobrać gier społeczności.',
                  action: TextButton(
                    onPressed: refresh,
                    child: const Text('Spróbuj ponownie'),
                  ),
                )
              else if (games.isEmpty)
                const EmptyState(
                  title: 'Pierwsze odkrycia przed nami.',
                  description: 'Ranking pojawi się, gdy społeczność oceni gry.',
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 650 ? 4 : 2;
                    final firstGames = games.take(4).toList();
                    return Column(
                      children: [
                        for (
                          var row = 0;
                          row < firstGames.length;
                          row += columns
                        )
                          Padding(
                            padding: const EdgeInsets.only(bottom: 22),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (var col = 0; col < columns; col++) ...[
                                  if (col > 0) const SizedBox(width: 16),
                                  Expanded(
                                    child: row + col < firstGames.length
                                        ? GameTile(
                                            playersFirst: true,
                                            game: firstGames[row + col],
                                            onTap: () => _openGame(
                                              firstGames[row + col],
                                            ),
                                          )
                                        : const SizedBox.shrink(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              OutlinedButton.icon(
                onPressed: _discover,
                label: const Text('Odkrywaj gry'),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              ),
              const SizedBox(height: 30),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'W ławicy się mówi',
                      style: TextStyle(
                        color: context.colors.text,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _discussions,
                    child: const Text('Wszystkie'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FutureBuilder<Map<String, dynamic>?>(
                future: _posts,
                builder: (context, snapshot) {
                  final posts = snapshot.data?['results'] as List? ?? [];
                  if (posts.isEmpty) {
                    return SurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Dobre historie zaczynają rozmowę.',
                            style: TextStyle(
                              color: context.colors.text,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Podziel się odkryciem, zapytaj o grę albo dołącz do rozmowy.',
                            style: TextStyle(
                              color: context.colors.muted,
                              fontSize: 13,
                              height: 1.6,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextButton.icon(
                            onPressed: _discussions,
                            icon: const Icon(Icons.forum_outlined, size: 18),
                            label: const Text('Dyskusje społeczności'),
                          ),
                        ],
                      ),
                    );
                  }
                  return _postCard(posts.first as Map<String, dynamic>);
                },
              ),
              const SizedBox(height: 26),
              if (games.isNotEmpty)
                SurfaceCard(
                  child: TopGames(
                    loadGames: () => _topGames,
                    title: 'Na szczycie fali · gracze Pupfish',
                  ),
                ),
              if (games.isNotEmpty) const SizedBox(height: 26),
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: context.colors.primarySoft,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: context.colors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'TWOJA KOLEKCJA',
                            style: TextStyle(
                              color: context.colors.muted,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.8,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.library_books_outlined,
                          color: context.colors.accent,
                          size: 20,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Przygody czekają.',
                      style: TextStyle(
                        color: context.colors.text,
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Może dziś jest dobry dzień, żeby wrócić do swoich gier?',
                      style: TextStyle(
                        color: context.colors.muted,
                        fontSize: 13,
                        height: 1.7,
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _library,
                      icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                      label: const Text('Moja biblioteka'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              Text(
                'Stworzone z miłości do gier.\nPUPFISH · Płyń po swojemu.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.colors.muted,
                  fontSize: 11,
                  height: 1.8,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );

  Widget _hero(Map<String, dynamic>? game) {
    final farm = (game?['name'] as String? ?? '').toLowerCase().contains(
      'stardew valley',
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        children: [
          const Positioned.fill(child: ColoredBox(color: Color(0xFF183F3B))),
          if (game != null)
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) => GameCover(
                  gameId: game['id'] as int?,
                  url: game['cover_url'] as String?,
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  borderRadius: 0,
                ),
              ),
            ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFF073B38),
                    Color(0xEC073B38),
                    Color(0x52073B38),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF154A43),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .3),
                    ),
                  ),
                  child: const Text(
                    'Pora na nową przygodę',
                    style: TextStyle(color: Colors.white, fontSize: 10),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  farm
                      ? 'Jeszcze tylko\njeden dzień\nna farmie.'
                      : 'Daj się porwać\nnowej przygodzie.',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 33,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.8,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  game == null
                      ? 'Odkrywaj, graj i dziel się tym, co lubisz.'
                      : farm
                      ? 'Zwolnij tempo. Zasadź coś dobrego.\nOdkryj magię Stardew Valley.'
                      : 'Odkryj świat gry ${game['name']}.',
                  style: const TextStyle(
                    color: Color(0xFFE0F0E5),
                    fontSize: 13,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: game == null ? _discover : () => _openGame(game),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF073B50),
                  ),
                  label: Text(
                    game == null ? 'Zanurkuj w świat gier' : 'Poznaj grę',
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _postCard(Map<String, dynamic> post) => SurfaceCard(
    child: InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => PostDetailScreen(post: post)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: context.colors.primarySoft,
                child: Icon(
                  Icons.person_outline_rounded,
                  color: context.colors.accent,
                  size: 17,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  post['username'] as String? ?? 'Gracz',
                  style: TextStyle(color: context.colors.muted, fontSize: 12),
                ),
              ),
              Icon(Icons.forum_outlined, color: context.colors.muted, size: 16),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            post['title'] as String? ?? '',
            style: TextStyle(
              color: context.colors.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            post['content'] as String? ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: context.colors.muted,
              fontSize: 13,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Dołącz do rozmowy →',
            style: TextStyle(
              color: context.colors.accent,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}
