import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/game_service.dart';
import '../theme/app_theme.dart';
import '../widgets/game_tile.dart';
import '../widgets/space_widgets.dart';
import '../widgets/scrolling_page.dart';
import 'game_details_screen.dart';

class GamesScreen extends StatefulWidget {
  const GamesScreen({super.key, this.gameService});
  final GameService? gameService;
  @override
  State<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends State<GamesScreen> {
  late final _gameService = widget.gameService ?? GameService();
  final _searchController = TextEditingController();
  final _tagController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _searchTimer;
  List<Map<String, dynamic>> _games = [];
  bool _loading = true;
  bool _failed = false;
  int _currentPage = 1, _totalPages = 1, _totalCount = 0, _revision = 0;

  @override
  void initState() {
    super.initState();
    _loadGames();
  }

  Future<void> _loadGames() async {
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final data = await _gameService.getGames(
        page: _currentPage,
        search: _searchController.text.trim(),
        tag: _tagController.text.trim(),
      );
      if (!mounted || revision != _revision) return;
      setState(() {
        _games = (data['results'] as List? ?? []).cast<Map<String, dynamic>>();
        _totalCount = (data['count'] as num?)?.toInt() ?? _games.length;
        _totalPages = math.max(1, (_totalCount / 20).ceil());
        _loading = false;
      });
    } catch (_) {
      if (!mounted || revision != _revision) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _search() {
    _searchTimer?.cancel();
    _currentPage = 1;
    _loadGames();
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    _tagController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _changePage(int page) {
    _currentPage = page;
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    _loadGames();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: RefreshIndicator(
      onRefresh: _loadGames,
      child: ScrollingPage(
        controller: _scrollController,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 18),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ScreenHeading(
                    eyebrow: 'Zanurkuj w świat gier',
                    title: 'Znajdź swoją następną przygodę.',
                    subtitle:
                        'Od małych perełek po światy, w których zgubisz się na długo.',
                  ),
                  const SizedBox(height: 22),
                  TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    onChanged: (_) {
                      setState(() {});
                      _searchTimer?.cancel();
                      _searchTimer = Timer(
                        const Duration(milliseconds: 350),
                        _search,
                      );
                    },
                    decoration: InputDecoration(
                      hintText: 'Szukaj po nazwie',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_searchController.text.isNotEmpty)
                            IconButton(
                              tooltip: 'Wyczyść wyszukiwanie',
                              onPressed: () {
                                _searchController.clear();
                                _search();
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          IconButton(
                            tooltip: 'Szukaj',
                            onPressed: _search,
                            icon: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _tagController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _search(),
                    onChanged: (_) {
                      _searchTimer?.cancel();
                      _searchTimer = Timer(
                        const Duration(milliseconds: 350),
                        _search,
                      );
                    },
                    decoration: InputDecoration(
                      hintText: 'Filtruj po gatunku lub motywie',
                      helperText: 'Np. RPG, fantasy, science fiction',
                      prefixIcon: const Icon(Icons.local_offer_outlined),
                      suffixIcon: _tagController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Wyczyść filtr tagu',
                              onPressed: () {
                                _tagController.clear();
                                _search();
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _loading
                        ? 'Szukamy dobrych przygód…'
                        : '$_totalCount gier do odkrycia',
                    style: TextStyle(fontSize: 12, color: context.colors.muted),
                  ),
                ],
              ),
            ),
          ),
          if (_loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_failed)
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverToBoxAdapter(
                child: EmptyState(
                  title: 'Coś zakłóciło nurt.',
                  description:
                      'Nie udało się pobrać gier. Spróbuj jeszcze raz.',
                  icon: Icons.wifi_off_rounded,
                  action: FilledButton(
                    onPressed: _loadGames,
                    child: const Text('Spróbuj ponownie'),
                  ),
                ),
              ),
            )
          else if (_games.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.all(20),
              sliver: SliverToBoxAdapter(
                child: EmptyState(
                  title: 'Tu jeszcze nic nie pływa.',
                  description: 'Nie znaleziono gier. Spróbuj innej nazwy.',
                  icon: Icons.search_off_rounded,
                  action: OutlinedButton(
                    onPressed: () {
                      _searchController.clear();
                      _search();
                    },
                    child: const Text('Wyczyść wyszukiwanie'),
                  ),
                ),
              ),
            )
          else
            SliverLayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.crossAxisExtent >= 740
                    ? 4
                    : constraints.crossAxisExtent >= 540
                    ? 3
                    : 2;
                final width =
                    (constraints.crossAxisExtent - 40 - (columns - 1) * 16) /
                    columns;
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 20,
                      mainAxisExtent:
                          width / .75 +
                          188 * MediaQuery.textScalerOf(context).scale(14) / 14,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => GameTile(
                        game: _games[index],
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => GameDetailsScreen(
                              game: _games[index],
                              gameService: _gameService,
                            ),
                          ),
                        ),
                      ),
                      childCount: _games.length,
                    ),
                  ),
                );
              },
            ),
          if (!_loading && !_failed && _totalPages > 1)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      tooltip: 'Poprzednia strona',
                      onPressed: _currentPage > 1
                          ? () => _changePage(_currentPage - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Text(
                        '$_currentPage / $_totalPages',
                        style: TextStyle(
                          color: context.colors.muted,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Następna strona',
                      onPressed: _currentPage < _totalPages
                          ? () => _changePage(_currentPage + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
