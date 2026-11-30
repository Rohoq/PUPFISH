import 'package:flutter/material.dart';
import '../widgets/author_link.dart';
import '../theme/app_theme.dart';
import '../services/game_service.dart';
import '../widgets/game_cover.dart';
import '../widgets/game_ratings.dart';
import '../widgets/steam_news_card.dart';
import '../widgets/space_widgets.dart';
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

  // Comments
  List<dynamic> _comments = [];
  bool _commentsLoading = true;

  int get _gameId => widget.game['id'] as int;

  @override
  void initState() {
    super.initState();
    _added = widget.inLibrary;
    _game = Map<String, dynamic>.from(widget.game);
    _loadAllData();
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
    _loadComments();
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
    try {
      final platforms = await _gameService.getGamePlatforms(gameId: _gameId);
      if (!mounted) return;
      setState(() {
        _platforms = platforms;
        _platformsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _platformsLoading = false);
    }
  }

  Future<void> _loadComments() async {
    try {
      final comments = await _gameService.getGameComments(_gameId);
      if (!mounted) return;
      setState(() {
        _comments = comments;
        _commentsLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _commentsLoading = false);
    }
  }

  Future<void> _addToLibrary() async {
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Błąd: $e')));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _addComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    setState(() => _submittingComment = true);

    try {
      await _gameService.addGameComment(gameId: _gameId, comment: text);
      _commentController.clear();
      await _loadComments();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Błąd dodawania komentarza: $e')));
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
      setState(() {
        _comments.removeWhere((c) => c['id'] == commentId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Komentarz został usunięty')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Nie udało się usunąć komentarza: $e')),
      );
    }
  }

  String _formatDate(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    try {
      final dt = DateTime.parse(raw);
      return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return raw.length > 10 ? raw.substring(0, 10) : raw;
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    final gameTitle = game['name'] as String? ?? 'Gra';

    return Scaffold(
      appBar: AppBar(
        title: Text(gameTitle),
        actions: const [ThemeToggleButton(), SizedBox(width: 12)],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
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
                      value: game['release_date']?.toString() ?? 'Brak danych',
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

            // Komentarze do gry
            const SizedBox(height: 28),
            Text(
              'Komentarze społeczności (${_comments.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: context.colors.text,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            _buildCommentsSection(),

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
    );
  }

  Widget _buildPlatformsSection() {
    if (_platformsLoading) {
      return const SizedBox(
        height: 24,
        child: Center(child: LinearProgressIndicator()),
      );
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

  Widget _buildCommentsSection() {
    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentController,
                    decoration: InputDecoration(
                      hintText: 'Napisz komentarz do gry...',
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _addComment(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _submittingComment ? null : _addComment,
                  icon: _submittingComment
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 20),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_commentsLoading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_comments.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Text(
                  'Brak komentarzy. Bądź pierwszą osobą, która skomentuje tę grę!',
                  style: TextStyle(color: context.colors.muted),
                ),
              ),
            ),
          )
        else
          ..._comments.map<Widget>((c) {
            final commentId = c['id'] as int;
            final user = c['username'] as String? ?? 'Użytkownik';
            final text = c['comment'] as String? ?? '';
            final date = _formatDate(c['created_at'] as String?);

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: AuthorLink(
                            userId: c['user'] as int?,
                            username: user,
                          ),
                        ),
                        Row(
                          children: [
                            Text(
                              date,
                              style: TextStyle(
                                color: context.colors.muted,
                                fontSize: 11,
                              ),
                            ),
                            if (c['can_delete'] == true) ...[
                              const SizedBox(width: 4),
                              IconButton(
                                icon: const Icon(Icons.close, size: 16),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                color: context.colors.muted,
                                tooltip: 'Usuń',
                                onPressed: () => _deleteComment(commentId),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      text,
                      style: TextStyle(
                        color: context.colors.text,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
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
