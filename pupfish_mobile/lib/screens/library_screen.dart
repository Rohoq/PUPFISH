import 'package:flutter/material.dart';
import '../services/game_service.dart';
import '../theme/app_theme.dart';
import '../widgets/game_cover.dart';
import '../widgets/space_widgets.dart';
import '../widgets/scrolling_page.dart';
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
  bool _listView = true;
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

  Future<void> _removeEntry(Map<String, dynamic> game) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Usuń grę z biblioteki'),
        content: Text('Usunąć „${game['game_name'] ?? 'Gra'}” z biblioteki?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Anuluj')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: context.colors.rose),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final entryId = game['id'] as int;
    setState(() => _updatingEntries.add(entryId));
    try {
      await _gameService.removeFromLibrary(entryId);
      if (!mounted) return;
      setState(() {
        _games.removeWhere((entry) => entry['id'] == entryId);
        if (_total != null) _total = _total! - 1;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gra została usunięta z biblioteki.')),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Nie udało się usunąć gry: $error')),
        );
      }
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
    var removeRequested = false;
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
                          Text(
                            'Twoje miejsce na tę przygodę.',
                            style: TextStyle(
                              color: context.colors.muted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Status w bibliotece',
                  style: TextStyle(fontSize: 13, color: context.colors.muted),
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
                    Icon(
                      Icons.star_rounded,
                      color: context.colors.amber,
                      size: 18,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      rating == null ? 'Brak oceny' : '${rating!}/10',
                      style: TextStyle(
                        color: context.colors.accent,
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
                Text(
                  '1–10 · przesuń do 0, aby usunąć ocenę',
                  style: TextStyle(color: context.colors.muted, fontSize: 11),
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
                TextButton.icon(
                  onPressed: () {
                    removeRequested = true;
                    Navigator.pop(sheetContext);
                  },
                  icon: Icon(Icons.delete_outline_rounded, color: context.colors.rose),
                  label: Text('Usuń z biblioteki', style: TextStyle(color: context.colors.rose)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (removeRequested && mounted) {
      await _removeEntry(game);
      return;
    }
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
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ScrollingPage(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
          children: [
            ScreenHeading(
              eyebrow: 'Twoja kolekcja, Twoje zasady',
              title: 'Moja biblioteka',
              subtitle: _loading
                  ? 'Twoje gry, Twoje historie.'
                  : '${_hasMore ? '${_games.length} wczytanych' : _games.length} gier · ${_games.where((game) => game['state'] == 'completed').length} ukończonych${_hasMore ? ' wśród wczytanych' : ' przygód'}',
              action: IconButton.filled(
                tooltip: 'Dodaj grę',
                onPressed: _discover,
                style: IconButton.styleFrom(
                  backgroundColor: context.colors.primary,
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
                      side: BorderSide(color: context.colors.border),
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
                                ? context.colors.accent
                                : context.colors.muted,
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
                    style: TextStyle(
                      color: context.colors.muted,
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
          ? context.colors.primarySoft
          : context.colors.surface,
      foregroundColor: _listView == list
          ? context.colors.accent
          : context.colors.muted,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
    ),
    onPressed: () => setState(() => _listView = list),
    icon: Icon(icon, size: 19),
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
        if (rating is num && !list)
          Positioned(
            bottom: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: context.colors.surface,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: context.colors.border),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '★ ',
                      style: TextStyle(color: context.colors.amber),
                    ),
                    TextSpan(
                      text: '${rating.toInt()}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: '/10',
                      style: TextStyle(
                        color: context.colors.muted,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
                style: TextStyle(color: context.colors.text, fontSize: 12),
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
          style: TextStyle(
            fontSize: list ? 15 : 13,
            color: context.colors.text,
            fontWeight: FontWeight.w600,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          game['game_release_date']?.toString() ?? 'Data premiery nieznana',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: context.colors.muted, fontSize: 10),
        ),
        const SizedBox(height: 9),
        LibraryStatusBadge(state: game['state'] as String?),
        if (list) ...[
          const SizedBox(height: 8),
          Text(
            'Twoja ocena: ${rating is num ? '${rating.toInt()}/10' : 'brak'}',
            style: TextStyle(color: context.colors.muted, fontSize: 12),
          ),
          TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              alignment: Alignment.centerLeft,
            ),
            onPressed: updating ? null : () => _editGame(game),
            child: const Text(
              'Zmień status i ocenę',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ],
      ],
    );
    return Semantics(
      key: ValueKey('library-game-${game['id']}'),
      button: true,
      label: 'Edytuj grę ${game['game_name']}',
      child: Material(
        color: list ? context.colors.surface : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: list ? context.colors.border : Colors.transparent,
          ),
        ),
        child: InkWell(
          onTap: updating ? null : () => _editGame(game),
          borderRadius: BorderRadius.circular(14),
          child: list
              ? Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      SizedBox(width: 82, height: 124, child: cover),
                      const SizedBox(width: 14),
                      Expanded(child: info),
                      if (updating)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          Icons.chevron_right_rounded,
                          color: context.colors.muted,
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
