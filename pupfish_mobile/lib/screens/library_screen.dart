import 'package:flutter/material.dart';
import '../services/game_service.dart';
import '../theme/app_theme.dart';
import '../widgets/game_cover.dart';
import '../widgets/space_widgets.dart';
import 'game_details_screen.dart';
import 'games_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    this.gameService,
    this.onDiscover,
    this.onProfile,
  });
  final GameService? gameService;
  final VoidCallback? onDiscover;
  final VoidCallback? onProfile;

  @override
  State<LibraryScreen> createState() => LibraryScreenState();
}

class LibraryScreenState extends State<LibraryScreen> {
  late final _gameService = widget.gameService ?? GameService();
  final _search = TextEditingController();
  final Set<int> _updatingEntries = {};
  List<Map<String, dynamic>> _games = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _listView = false;
  bool _failed = false;
  int _page = 1;
  int? _total;
  String _filter = 'all';
  String _sort = 'recent';

  static const _filters = {
    'all': 'Wszystkie',
    'playing': 'W trakcie',
    'completed': 'Ukończone',
    'dropped': 'Porzucone',
  };

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (_loadingMore) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final data = await _gameService.getMyLibrary();
      if (!mounted) return;
      setState(() {
        _games = (data['results'] as List).cast<Map<String, dynamic>>();
        _page = 1;
        _hasMore = data['next'] != null;
        _total = (data['count'] as num?)?.toInt();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final data = await _gameService.getMyLibrary(page: _page + 1);
      if (!mounted) return;
      setState(() {
        _games = [
          ..._games,
          ...(data['results'] as List).cast<Map<String, dynamic>>(),
        ];
        _page++;
        _hasMore = data['next'] != null;
        _total = (data['count'] as num?)?.toInt() ?? _total;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Nie udało się pobrać kolejnej strony. Spróbuj ponownie.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _updateEntry(
    Map<String, dynamic> game,
    Map<String, dynamic> changes,
  ) async {
    final entryId = game['id'] as int;
    setState(() => _updatingEntries.add(entryId));
    try {
      await _gameService.updateLibraryEntry(entryId, changes);
      if (!mounted) return;
      setState(() {
        final index = _games.indexWhere((entry) => entry['id'] == entryId);
        if (index != -1) _games[index] = {...game, ...changes};
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Zmiany zostały zapisane.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nie udało się zapisać zmian. Spróbuj ponownie.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _updatingEntries.remove(entryId));
    }
  }

  void _discover() {
    if (widget.onDiscover != null) {
      widget.onDiscover!();
    } else {
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const GamesScreen()),
      ).then((_) {
        if (mounted) refresh();
      });
    }
  }

  Future<void> _editGame(Map<String, dynamic> game) async {
    var state = LibraryStatusBadge.labels.containsKey(game['state'])
        ? game['state'] as String
        : 'playing';
    int? rating = (game['rating'] as num?)?.toInt();
    final changes = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    GameCover(
                      gameId: game['game'] as int?,
                      url: _coverUrl(game),
                      width: 62,
                      height: 82,
                      borderRadius: 10,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            game['game_name'] as String? ?? 'Gra',
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Twoje miejsce na tę przygodę.',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Text(
                  'Status w bibliotece',
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: state,
                  items: LibraryStatusBadge.labels.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setSheetState(() => state = value);
                  },
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    const Text('Twoja ocena', style: TextStyle(fontSize: 13)),
                    const Spacer(),
                    const Icon(
                      Icons.star_rounded,
                      color: AppColors.amber,
                      size: 18,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      rating == null ? 'Brak oceny' : '${rating!}/10',
                      style: const TextStyle(
                        color: AppColors.lavender,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: (rating ?? 0).toDouble(),
                  min: 0,
                  max: 10,
                  divisions: 10,
                  label: rating == null ? 'Brak oceny' : '$rating/10',
                  onChanged: (value) => setSheetState(
                    () => rating = value == 0 ? null : value.toInt(),
                  ),
                ),
                const Text(
                  '1–10 · przesuń do 0, aby usunąć ocenę',
                  style: TextStyle(color: AppColors.muted, fontSize: 11),
                ),
                const SizedBox(height: 22),
                const Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Prywatna notatka', style: TextStyle(fontSize: 13)),
                    ComingSoonBadge(),
                  ],
                ),
                const SizedBox(height: 10),
                const TextField(
                  enabled: false,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'Twoje wrażenia i niezapomniane momenty…',
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.pop(sheetContext, {
                    'state': state,
                    'rating': rating,
                  }),
                  child: const Text('Zapisz zmiany'),
                ),
                TextButton.icon(
                  onPressed: game['game'] == null
                      ? null
                      : () {
                          Navigator.pop(sheetContext);
                          _openDetails(game);
                        },
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('Pełne szczegóły gry'),
                ),
                const TextButton(
                  onPressed: null,
                  child: Text('Usuń z biblioteki · Wkrótce'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (changes != null &&
        mounted &&
        (changes['state'] != game['state'] ||
            changes['rating'] != game['rating'])) {
      await _updateEntry(game, changes);
    }
  }

  void _openDetails(Map<String, dynamic> game) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => GameDetailsScreen(
          inLibrary: true,
          game: {
            'id': game['game'],
            'name': game['game_name'],
            'cover_url': _coverUrl(game),
            'release_date': game['game_release_date'],
          },
        ),
      ),
    ).then((_) {
      if (mounted) refresh();
    });
  }

  static String? _coverUrl(Map<String, dynamic> game) =>
      game['game_cover_url'] as String? ?? game['cover_url'] as String?;

  Future<void> _showFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Filtry biblioteki',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 24),
              DropdownButtonFormField<String>(
                initialValue: _filter,
                decoration: const InputDecoration(labelText: 'Status'),
                items: _filters.entries
                    .map(
                      (e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _filter = value);
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _sort,
                decoration: const InputDecoration(labelText: 'Sortowanie'),
                items: const [
                  DropdownMenuItem(
                    value: 'recent',
                    child: Text('Ostatnio dodane'),
                  ),
                  DropdownMenuItem(
                    value: 'rating',
                    child: Text('Najwyżej oceniane'),
                  ),
                  DropdownMenuItem(value: 'name', child: Text('Alfabetycznie')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _sort = value);
                },
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Pokaż wyniki'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _visibleGames {
    final query = _search.text.trim().toLowerCase();
    final result = _games
        .where(
          (g) =>
              (_filter == 'all' || g['state'] == _filter) &&
              (g['game_name'] as String? ?? '').toLowerCase().contains(query),
        )
        .toList();
    if (_sort == 'rating') {
      result.sort(
        (a, b) => ((b['rating'] as num?) ?? -1).compareTo(
          (a['rating'] as num?) ?? -1,
        ),
      );
    } else if (_sort == 'name') {
      result.sort(
        (a, b) => (a['game_name'] as String? ?? '').toLowerCase().compareTo(
          (b['game_name'] as String? ?? '').toLowerCase(),
        ),
      );
    } else {
      result.sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleGames;
    return Scaffold(
      appBar: SpaceAppBar(onProfile: widget.onProfile),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
          children: [
            ScreenHeading(
              title: 'Twoja biblioteka',
              subtitle: 'Wszystkie Twoje przygody. W jednym miejscu.',
              action: IconButton.filled(
                tooltip: 'Dodaj grę',
                onPressed: _discover,
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_rounded),
              ),
            ),
            const SizedBox(height: 24),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_failed)
              EmptyState(
                title: 'Nie udało się połączyć',
                description: 'Sprawdź połączenie i spróbuj ponownie.',
                icon: Icons.wifi_off_rounded,
                action: FilledButton(
                  onPressed: refresh,
                  child: const Text('Spróbuj ponownie'),
                ),
              )
            else ...[
              _metrics(),
              if (_hasMore)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'Podsumowanie wczytanych gier (${_games.length}).',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              if (_games.any((g) => g['state'] == 'playing')) ...[
                _hero(_games.firstWhere((g) => g['state'] == 'playing')),
                const SizedBox(height: 24),
              ],
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Szukaj w bibliotece…',
                        prefixIcon: const Icon(Icons.search_rounded, size: 21),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Wyczyść wyszukiwanie',
                                onPressed: () => setState(_search.clear),
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.outlined(
                    tooltip: 'Filtry i sortowanie',
                    onPressed: _showFilters,
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.tune_rounded, size: 21),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SingleChildScrollView(
                key: const ValueKey('library-filters'),
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final filter in _filters.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            '${filter.value}  ${filter.key == 'all' ? _games.length : _games.where((g) => g['state'] == filter.key).length}',
                          ),
                          selected: _filter == filter.key,
                          showCheckmark: false,
                          onSelected: (_) =>
                              setState(() => _filter = filter.key),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            color: _filter == filter.key
                                ? AppColors.lavender
                                : AppColors.muted,
                          ),
                        ),
                      ),
                    for (final label in ['Posiadane', 'Lista życzeń'])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          label: Text(
                            '$label · Wkrótce',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                          onPressed: () => showComingSoon(
                            context,
                            label,
                            'Ten status biblioteki będzie dostępny w kolejnej wersji.',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 32),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_filters[_filter] == 'Wszystkie' ? 'Wszystkie gry' : _filters[_filter]} (${visible.length})',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _viewButton(false, Icons.grid_view_rounded, 'Widok siatki'),
                  _viewButton(true, Icons.view_list_outlined, 'Widok listy'),
                ],
              ),
              if (_hasMore)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    'Wczytano ${_games.length}${_total == null ? '' : ' z $_total'} gier. Wyszukiwanie, filtry i sortowanie obejmują wczytane gry.',
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 11,
                      height: 1.5,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                EmptyState(
                  title: _games.isEmpty
                      ? 'Tu zaczyna się Twoja przygoda'
                      : 'Nie znaleziono gier',
                  description: _games.isEmpty
                      ? 'Dodaj pierwszą grę i stwórz własną kolekcję.'
                      : 'Spróbuj innego tytułu lub zmień filtry.',
                  action: _games.isEmpty
                      ? FilledButton.icon(
                          onPressed: _discover,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Dodaj grę'),
                        )
                      : TextButton(
                          onPressed: () => setState(() {
                            _filter = 'all';
                            _search.clear();
                          }),
                          child: const Text('Wyczyść filtry'),
                        ),
                )
              else if (_listView) ...[
                for (final game in visible)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _gameCard(game, list: true),
                  ),
              ] else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 700
                        ? 4
                        : constraints.maxWidth >= 520
                        ? 3
                        : 2;
                    return Column(
                      children: [
                        for (var i = 0; i < visible.length; i += columns)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 22),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (var col = 0; col < columns; col++) ...[
                                  if (col > 0) const SizedBox(width: 16),
                                  Expanded(
                                    child: i + col < visible.length
                                        ? _gameCard(visible[i + col])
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
              if (_hasMore)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: _loadingMore
                        ? const CircularProgressIndicator()
                        : OutlinedButton(
                            onPressed: _loadMore,
                            child: const Text('Pokaż więcej'),
                          ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _viewButton(bool list, IconData icon, String label) => IconButton(
    tooltip: label,
    isSelected: _listView == list,
    style: IconButton.styleFrom(
      backgroundColor: _listView == list
          ? AppColors.primarySoft
          : AppColors.surface,
      foregroundColor: _listView == list ? AppColors.lavender : AppColors.muted,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    ),
    onPressed: () => setState(() => _listView = list),
    icon: Icon(icon, size: 19),
  );

  Widget _metrics() {
    final rated = _games.where((g) => g['rating'] is num).toList();
    final average = rated.isEmpty
        ? '—'
        : (rated.fold<double>(
                    0,
                    (s, g) => s + (g['rating'] as num).toDouble(),
                  ) /
                  rated.length)
              .toStringAsFixed(1)
              .replaceAll('.', ',');
    final metrics = [
      (
        '${_games.length}',
        'Gier w bibliotece',
        Icons.library_books_outlined,
        AppColors.lavender,
      ),
      (
        '${_games.where((g) => g['state'] == 'playing').length}',
        'W trakcie grania',
        Icons.auto_awesome_outlined,
        AppColors.blue,
      ),
      (
        '${_games.where((g) => g['state'] == 'completed').length}',
        'Ukończone gry',
        Icons.check_rounded,
        AppColors.green,
      ),
      (
        average,
        'Średnia Twoich ocen',
        Icons.star_outline_rounded,
        AppColors.amber,
      ),
    ];
    return Column(
      children: [
        for (var row = 0; row < 2; row++)
          Padding(
            padding: EdgeInsets.only(bottom: row == 0 ? 10 : 0),
            child: Row(
              children: [
                for (var col = 0; col < 2; col++) ...[
                  if (col > 0) const SizedBox(width: 10),
                  Expanded(
                    child: SurfaceCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: metrics[row * 2 + col].$4.withValues(
                                    alpha: .1,
                                  ),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(
                                  metrics[row * 2 + col].$3,
                                  color: metrics[row * 2 + col].$4,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  metrics[row * 2 + col].$1,
                                  style: const TextStyle(
                                    color: AppColors.text,
                                    fontSize: 23,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            metrics[row * 2 + col].$2,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _hero(Map<String, dynamic> game) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: Stack(
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) => GameCover(
              gameId: game['game'] as int?,
              url: _coverUrl(game),
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              borderRadius: 0,
            ),
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF23212F),
                  const Color(0xFF23212F).withValues(alpha: .92),
                  const Color(0xFF23212F).withValues(alpha: .3),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '●  W TRAKCIE PRZYGODY',
                style: TextStyle(
                  color: AppColors.lavender,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Twoja przygoda trwa.',
                style: TextStyle(
                  color: AppColors.text,
                  fontWeight: FontWeight.w700,
                  fontSize: 23,
                  letterSpacing: -.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Wróć do gry ${game['game_name'] ?? ''}\ni napisz kolejny rozdział.',
                style: const TextStyle(
                  color: Color(0xFFCCC6DA),
                  fontSize: 12,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => _editGame(game),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.text,
                  foregroundColor: AppColors.surface,
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                label: const Text('Zobacz swoją grę'),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _gameCard(Map<String, dynamic> game, {bool list = false}) {
    final rating = game['rating'];
    final updating = _updatingEntries.contains(game['id']);
    final cover = Stack(
      children: [
        LayoutBuilder(
          builder: (context, constraints) => GameCover(
            gameId: game['game'] as int?,
            url: _coverUrl(game),
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            borderRadius: 12,
          ),
        ),
        if (rating is num)
          Positioned(
            bottom: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .8),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: Colors.white.withValues(alpha: .12)),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: '★ ',
                      style: TextStyle(color: AppColors.amber),
                    ),
                    TextSpan(
                      text: '${rating.toInt()}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const TextSpan(
                      text: '/10',
                      style: TextStyle(color: AppColors.muted, fontSize: 9),
                    ),
                  ],
                ),
                style: const TextStyle(color: AppColors.text, fontSize: 12),
              ),
            ),
          ),
      ],
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          game['game_name'] as String? ?? 'Bez nazwy',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.text,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          game['game_release_date']?.toString() ?? 'Data premiery nieznana',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppColors.muted, fontSize: 10),
        ),
        const SizedBox(height: 9),
        LibraryStatusBadge(state: game['state'] as String?),
      ],
    );
    return Semantics(
      key: ValueKey('library-game-${game['id']}'),
      button: true,
      label: 'Edytuj grę ${game['game_name']}',
      child: Material(
        color: list ? AppColors.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: updating ? null : () => _editGame(game),
          borderRadius: BorderRadius.circular(14),
          child: list
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      SizedBox(width: 66, height: 92, child: cover),
                      const SizedBox(width: 14),
                      Expanded(child: info),
                      if (updating)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.muted,
                          size: 20,
                        ),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(aspectRatio: 3 / 3.8, child: cover),
                    const SizedBox(height: 10),
                    info,
                    if (updating)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: LinearProgressIndicator(),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
