import 'dart:async';
import 'package:flutter/material.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';
import '../widgets/space_widgets.dart';
import 'profile_screen.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key, this.userService});
  final UserService? userService;
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  late final _service = widget.userService ?? UserService();
  final _search = TextEditingController();
  final Set<int> _busy = {};
  Timer? _debounce;
  List<Map<String, dynamic>> _items = [];
  String _tab = 'accepted';
  String _query = '';
  String? _error;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _retryMore = false;
  int _page = 1;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final request = ++_request;
    final page = more ? _page + 1 : 1;
    setState(() {
      _error = null;
      _loading = !more;
      _loadingMore = more;
      _retryMore = more;
    });
    try {
      final data = _query.isEmpty
          ? await _service.getFriends(tab: _tab, page: page)
          : await _service.searchUsers(_query, page: page);
      if (!mounted || request != _request) return;
      final items = (data['results'] as List).cast<Map<String, dynamic>>();
      setState(() {
        _items = more ? [..._items, ...items] : items;
        _page = page;
        _hasMore = data['next'] != null;
      });
    } catch (error) {
      if (mounted && request == _request) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _searchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      setState(() => _query = value.trim());
      _load();
    });
  }

  Future<void> _action(int id, Future<void> Function() action) async {
    setState(() => _busy.add(id));
    try {
      await action();
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _openProfile(int id) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(userId: id, userService: _service),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Znajomi'),
      actions: const [ThemeToggleButton(), SizedBox(width: 12)],
    ),
    body: RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
        children: [
          const ScreenHeading(
            title: 'Znajomi',
            subtitle: 'Dobre gry są jeszcze lepsze w dobrym towarzystwie.',
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _search,
            onChanged: _searchChanged,
            decoration: const InputDecoration(
              hintText: 'Szukaj graczy po nazwie…',
              helperText: 'Wpisz co najmniej 2 znaki i otwórz profil gracza.',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final entry in {
                  'accepted': 'Moi znajomi',
                  'incoming': 'Otrzymane',
                  'outgoing': 'Wysłane',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.value),
                      selected: _query.isEmpty && _tab == entry.key,
                      onSelected: (_) {
                        _debounce?.cancel();
                        _search.clear();
                        setState(() {
                          _tab = entry.key;
                          _query = '';
                        });
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (_query.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'Wyniki wyszukiwania',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else ...[
            if (_items.isEmpty && _error == null)
              EmptyState(
                icon: Icons.people_outline_rounded,
                title: _query.isNotEmpty
                    ? 'Brak wyników'
                    : _tab == 'accepted'
                    ? 'Zaproś pierwszego znajomego'
                    : 'Brak zaproszeń',
                description: _query.isNotEmpty
                    ? 'Sprawdź nazwę. Wpisz co najmniej 2 znaki.'
                    : 'Wyszukaj gracza i wyślij zaproszenie z jego profilu.',
              ),
            ..._items.map(_userCard),
            if (_error != null)
              EmptyState(
                title: 'Nie udało się wczytać graczy',
                description: _error!,
                action: OutlinedButton(
                  onPressed: () => _load(more: _retryMore),
                  child: const Text('Spróbuj ponownie'),
                ),
              )
            else if (_hasMore)
              OutlinedButton(
                onPressed: _loadingMore ? null : () => _load(more: true),
                child: Text(_loadingMore ? 'Wczytywanie…' : 'Pokaż więcej'),
              ),
          ],
        ],
      ),
    ),
  );

  Widget _userCard(Map<String, dynamic> item) {
    final user = _query.isEmpty ? item['user'] as Map<String, dynamic> : item;
    final id = user['id'] as int;
    final busy = _busy.contains(id);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: Icon(
              Icons.person_outline_rounded,
              color: context.colors.accent,
            ),
            title: Text(
              user['username'] as String,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: const Text('Zobacz profil i bibliotekę'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _openProfile(id),
          ),
          if (_query.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Wrap(
                spacing: 8,
                children: [
                  if (_tab == 'incoming')
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => _action(
                              id,
                              () => _service.acceptFriendRequest(id),
                            ),
                      child: const Text('Akceptuj'),
                    ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () =>
                              _action(id, () => _service.removeFriendship(id)),
                    child: Text(
                      _tab == 'accepted'
                          ? 'Usuń ze znajomych'
                          : _tab == 'incoming'
                          ? 'Odrzuć'
                          : 'Anuluj zaproszenie',
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
