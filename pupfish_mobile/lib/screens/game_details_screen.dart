import '../services/api_error.dart';
import 'package:flutter/material.dart';
import '../widgets/comments_feed.dart';
import '../theme/app_theme.dart';
import '../services/game_service.dart';
import '../widgets/game_cover.dart';
import '../widgets/game_ratings.dart';
import '../widgets/steam_news_card.dart';
import '../widgets/space_widgets.dart';
import '../widgets/scrolling_page.dart';
import 'posts_screen.dart';
import 'steam_news_detail_screen.dart';

class GameDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> game;
  final bool inLibrary;
  final GameService? gameService;

  const GameDetailsScreen({
    super.key,
    required this.game,
    this.inLibrary = false,
    this.gameService,
  });

  @override
  State<GameDetailsScreen> createState() => _GameDetailsScreenState();
}

class _GameDetailsScreenState extends State<GameDetailsScreen> {
  late final _gameService = widget.gameService ?? GameService();
  late Map<String, dynamic> _game;
  bool _refreshingRatings = true;
  bool _ratingsFailed = false;
  final _commentController = TextEditingController();

  bool _adding = false;
  bool _added = false;
  bool _submittingComment = false;

  // News
  List<dynamic> _news = [];
  bool _newsLoading = true;
  String? _newsError;

  // Platforms
  List<dynamic> _platforms = [];
  bool _platformsLoading = true;
  String? _platformsError;

  // Comments
  final _commentsKey = GlobalKey<CommentsFeedState>();

  int get _gameId => widget.game['id'] as int;

  @override
  void initState() {
    super.initState();
    _added = widget.inLibrary;
    _game = Map<String, dynamic>.from(widget.game);
    _loadAllData();
    if (!_added) _checkLibrary();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadAllData() async {
    _loadGame();
    _loadNews();
    _loadPlatforms();
  }

  Future<void> _loadGame() async {
    setState(() {
      _refreshingRatings = true;
      _ratingsFailed = false;
    });
    try {
      final game = await _gameService.getGameDetails(_gameId);
      if (!mounted) return;
      setState(() => _game = {..._game, ...game});
    } catch (_) {
      if (mounted) setState(() => _ratingsFailed = true);
    } finally {
      if (mounted) setState(() => _refreshingRatings = false);
    }
  }

  Future<void> _loadNews() async {
    try {
      final news = await _gameService.getGameNews(_gameId);
      if (!mounted) return;
      setState(() {
        _news = news;
        _newsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _newsError = e.toString();
        _newsLoading = false;
      });
    }
  }

  Future<void> _loadPlatforms() async {
    setState(() {
      _platformsLoading = true;
      _platformsError = null;
    });
    try {
      final platforms = await _gameService.getGamePlatforms(gameId: _gameId);
      if (!mounted) return;
      setState(() {
        _platforms = platforms;
        _platformsLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _platformsLoading = false;
        _platformsError = apiErrorMessage(error);
      });
    }
  }

  Future<void> _addToLibrary() async {
    if (_adding || _added) return;
    setState(() => _adding = true);

    try {
      await _gameService.addToLibrary(_gameId);
      if (!mounted) return;
      setState(() => _added = true);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gra została dodana do biblioteki')),
      );
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.code == 'already_in_library') {
        setState(() => _added = true);
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _checkLibrary() async {
    try {
      final inLibrary = await _gameService.isInLibrary(_gameId);
      if (mounted && inLibrary) setState(() => _added = true);
    } catch (_) {
      // The add action still handles auth/network errors and duplicate entries.
    }
  }

  Future<void> _addComment() async {
    if (_submittingComment) return;
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    setState(() => _submittingComment = true);

    try {
      await _gameService.addGameComment(gameId: _gameId, comment: text);
      if (!mounted) return;
      _commentController.clear();
      _commentsKey.currentState?.refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _submittingComment = false);
    }
  }

  Future<void> _deleteComment(int commentId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Usuń komentarz'),
        content: const Text('Czy na pewno chcesz usunąć swój komentarz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      await _gameService.deleteGameComment(commentId);
      if (!mounted) return;
      _commentsKey.currentState?.remove(commentId);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Komentarz został usunięty')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    final gameTitle = game['name'] as String? ?? 'Gra';

    return Scaffold(
      body: ScrollingPage(
        title: gameTitle,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            sliver: SliverList.list(
              children: [
                AspectRatio(
                  aspectRatio: 2.15,
                  child: GameCover(
                    url: game['cover_url'] as String?,
                    gameId: _gameId,
                    width: double.infinity,
                    height: double.infinity,
                    borderRadius: 16,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  gameTitle,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: context.colors.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 18),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _GameInfoRow(
                          icon: Icons.calendar_month_outlined,
                          label: 'Data premiery',
                          value:
                              game['release_date']?.toString() ?? 'Brak danych',
                        ),
                        const Divider(height: 24),
                        GameRatings(game: game),
                        if (_refreshingRatings)
                          const Padding(
                            padding: EdgeInsets.only(top: 14),
                            child: LinearProgressIndicator(),
                          ),
                        if (_ratingsFailed)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Column(
                              children: [
                                Text(
                                  'Nie udało się odświeżyć ocen.',
                                  style: TextStyle(
                                    color: context.colors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _loadGame,
                                  child: const Text('Spróbuj ponownie'),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // Platformy
                const SizedBox(height: 16),
                _buildPlatformsSection(),

                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: _adding || _added ? null : _addToLibrary,
                  icon: _adding
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(_added ? Icons.check_rounded : Icons.add_rounded),
                  label: Text(
                    _adding
                        ? 'Dodawanie...'
                        : _added
                        ? 'W Twojej bibliotece'
                        : 'Dodaj do biblioteki',
                  ),
                ),

                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            PostsScreen(gameId: _gameId, gameTitle: gameTitle),
                      ),
                    );
                  },
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text('Dyskusje i posty o tej grze'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    foregroundColor: context.colors.accent,
                    side: BorderSide(color: context.colors.accent),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),

                const SizedBox(height: 20),
                const FeaturePlaceholder(
                  title: 'Prywatne notatki',
                  description:
                      'Miejsce na Twoje wrażenia, cele i niezapomniane momenty z gry.',
                  icon: Icons.edit_note_rounded,
                ),

                // Newsy
                const SizedBox(height: 28),
                Text(
                  'Aktualności ze Steam',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: context.colors.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                _buildNewsSection(),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            sliver: CommentsFeed(
              key: _commentsKey,
              title: 'Komentarze społeczności',
              loadPage: (page, token) => _gameService.getGameCommentsPage(
                _gameId,
                page: page,
                cancelToken: token,
              ),
              onDelete: _deleteComment,
              header: CommentInput(
                controller: _commentController,
                submitting: _submittingComment,
                onSubmit: _addComment,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _retrySection(String message, VoidCallback retry) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          TextButton(onPressed: retry, child: const Text('Spróbuj ponownie')),
        ],
      ),
    ),
  );

  Widget _buildPlatformsSection() {
    if (_platformsLoading) {
      return const SizedBox(
        height: 24,
        child: Center(child: LinearProgressIndicator()),
      );
    }

    if (_platformsError != null) {
      return _retrySection(_platformsError!, _loadPlatforms);
    }
    if (_platforms.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Dostępne platformy:',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: context.colors.muted,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: _platforms.map<Widget>((gp) {
            final name = gp['platform_name'] as String? ?? 'Platforma';
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: context.colors.primarySoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.sports_esports_rounded,
                    size: 14,
                    color: context.colors.accent,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    name,
                    style: TextStyle(
                      color: context.colors.accent,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildNewsSection() {
    if (_newsLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_newsError != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Nie udało się załadować newsów.',
            style: TextStyle(color: context.colors.muted),
          ),
        ),
      );
    }

    if (_news.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Brak newsów dla tej gry (brak powiązanego Steam ID).',
            style: TextStyle(color: context.colors.muted),
          ),
        ),
      );
    }

    return Column(
      children: _news.map<Widget>((item) {
        final newsItem = Map<String, dynamic>.from(item as Map);
        return SteamNewsCard(
          news: newsItem,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (context) => SteamNewsDetailScreen(
                  news: newsItem,
                  gameName: _game['name'] as String? ?? '',
                ),
              ),
            );
          },
        );
      }).toList(),
    );
  }
}

class _GameInfoRow extends StatelessWidget {
  const _GameInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: context.colors.accent),
        const SizedBox(width: 12),
        Expanded(
          child: Text(label, style: TextStyle(color: context.colors.muted)),
        ),
        Text(
          value,
          style: TextStyle(
            color: context.colors.text,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
