import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/game_service.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';
import '../widgets/game_cover.dart';
import '../widgets/space_widgets.dart';
import '../widgets/scrolling_page.dart';
import 'friends_screen.dart';
import 'achievements_screen.dart';
import 'game_details_screen.dart';
import 'login_screen.dart';
import 'platforms_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.userId, this.userService});
  final int? userId;
  final UserService? userService;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _service = widget.userService ?? UserService();
  final _gameService = GameService();
  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _library = [];
  bool _loading = true;
  bool _loadingLibrary = false;
  bool _busy = false;
  bool _savingFavorite = false;
  bool _hasMore = false;
  int _page = 1;
  String? _error;
  String? _libraryError;
  bool _retryLibraryMore = false;
  bool get _own => _profile?['is_self'] == true || widget.userId == null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _service.getProfile(userId: widget.userId);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _loading = false;
      });
      await _loadLibrary();
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _loadLibrary({bool more = false}) async {
    if (_loadingLibrary || _profile == null) return;
    setState(() {
      _loadingLibrary = true;
      _libraryError = null;
      _retryLibraryMore = more;
    });
    try {
      final page = more ? _page + 1 : 1;
      final data = await _service.getLibrary(
        _profile!['id'] as int,
        page: page,
      );
      if (!mounted) return;
      final entries = (data['results'] as List).cast<Map<String, dynamic>>();
      setState(() {
        _library = more ? [..._library, ...entries] : entries;
        _page = page;
        _hasMore = data['next'] != null;
      });
    } catch (error) {
      if (mounted) setState(() => _libraryError = error.toString());
    } finally {
      if (mounted) setState(() => _loadingLibrary = false);
    }
  }

  Future<void> _friendAction(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      final profile = await _service.getProfile(userId: widget.userId);
      if (mounted) setState(() => _profile = profile);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rename() async {
    var draft = _profile!['username'] as String;
    final username = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Zmień nazwę użytkownika'),
        content: TextFormField(
          initialValue: draft,
          onChanged: (value) => draft = value,
          autofocus: true,
          maxLength: 150,
          decoration: const InputDecoration(
            labelText: 'Unikalna nazwa',
            helperText: 'Ta nazwa służy również do logowania.',
          ),
          onFieldSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, draft),
            child: const Text('Zapisz'),
          ),
        ],
      ),
    );
    if (!mounted || username == null) return;
    if (username.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nazwa nie może być pusta.')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final profile = await _service.updateUsername(username);
      if (mounted) setState(() => _profile = profile);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Odpływasz na chwilę?'),
        content: const Text(
          'Możesz wrócić w każdej chwili. Twoja kolekcja będzie na Ciebie czekać.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Wyloguj się'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await AuthService().logout();
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  Future<void> _openFriends() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => FriendsScreen(userService: _service),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _toggleFavorite(Map<String, dynamic> entry) async {
    if (_savingFavorite) return;
    final isFavorite = entry['is_favorite'] == true;
    final favoriteCount = _library.where((item) => item['is_favorite'] == true).length;
    if (!isFavorite && favoriteCount >= 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Możesz mieć maksymalnie 3 ulubione gry.')),
      );
      return;
    }
    setState(() => _savingFavorite = true);
    try {
      await _gameService.updateLibraryEntry(entry['id'] as int, {
        'is_favorite': !isFavorite,
      });
      if (mounted) {
        setState(() {
          final index = _library.indexWhere((item) => item['id'] == entry['id']);
          if (index >= 0) _library[index] = {..._library[index], 'is_favorite': !isFavorite};
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _savingFavorite = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: RefreshIndicator(
      onRefresh: _load,
      child: ScrollingPage(
        title: widget.userId == null ? null : 'Profil gracza',
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
        children: [
          ScreenHeading(
            eyebrow: 'Twoje miejsce w ławicy',
            title: _own ? 'Mój profil' : 'Profil gracza',
            subtitle: '',
          ),
          const SizedBox(height: 26),
          if (_own) ...[
            OutlinedButton.icon(
              onPressed: _openFriends,
              icon: const Icon(Icons.people_outline_rounded),
              label: const Text('Znajomi'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const AchievementsScreen()),
              ),
              icon: const Icon(Icons.emoji_events_outlined),
              label: const Text('Osiągnięcia'),
            ),
            const SizedBox(height: 16),
          ],
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            EmptyState(
              title: 'Nie udało się wczytać profilu',
              description: _error!,
              action: OutlinedButton(
                onPressed: _load,
                child: const Text('Spróbuj ponownie'),
              ),
            )
          else if (_profile != null) ...[
            _profileCard(),
            if (_own) ...[
              const SizedBox(height: 24),
              Text('Ulubione gry', style: TextStyle(color: context.colors.text, fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text('${_library.where((item) => item['is_favorite'] == true).length} z 3 wybranych', style: TextStyle(color: context.colors.muted, fontSize: 12)),
              const SizedBox(height: 12),
              if (_library.where((item) => item['is_favorite'] == true).isEmpty)
                const EmptyState(title: 'Wybierz swoje ulubione gry', description: 'Dotknij serca przy grze w bibliotece. Możesz wybrać maksymalnie trzy.'),
              ..._library.where((item) => item['is_favorite'] == true).map(_favoriteTile),
            ],
            const SizedBox(height: 24),
            Text(
              _own ? 'Moja biblioteka' : 'Biblioteka gracza',
              style: TextStyle(
                color: context.colors.text,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${_profile!['library_count']} gier · statusy i oceny gracza',
              style: TextStyle(color: context.colors.muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            if (_library.isEmpty && !_loadingLibrary && _libraryError == null)
              const EmptyState(
                title: 'Biblioteka jest jeszcze pusta',
                description: 'Dodane gry pojawią się tutaj.',
              ),
            ..._library.map(_libraryTile),
            if (_loadingLibrary)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (_libraryError != null)
              EmptyState(
                title: 'Nie udało się wczytać biblioteki',
                description: _libraryError!,
                action: OutlinedButton(
                  onPressed: () => _loadLibrary(more: _retryLibraryMore),
                  child: const Text('Spróbuj ponownie'),
                ),
              )
            else if (_hasMore && !_loadingLibrary)
              OutlinedButton(
                onPressed: () => _loadLibrary(more: true),
                child: const Text('Pokaż więcej gier'),
              ),
          ],
          if (_own) ...[
            const SizedBox(height: 24),
            SurfaceCard(
              child: Column(
                children: [
                  _link(
                    icon: Icons.sports_esports_outlined,
                    label: 'Moje platformy',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => const PlatformsScreen(),
                      ),
                    ),
                  ),
                  const Divider(height: 12),
                  _link(
                    icon: Icons.logout_rounded,
                    label: 'Wyloguj się',
                    color: context.colors.rose,
                    onTap: _logout,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const AppearanceSettings(),
          ],
        ],
      ),
    ),
  );

  Widget _profileCard() => SurfaceCard(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.person_outline_rounded,
              size: 44,
              color: context.colors.accent,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _profile!['username'] as String,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${_profile!['library_count']} gier · ${_profile!['friends_count']} znajomych',
                    style: TextStyle(color: context.colors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (_own)
          OutlinedButton.icon(
            onPressed: _busy ? null : _rename,
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Zmień nazwę'),
          )
        else
          ..._friendButtons(),
      ],
    ),
  );

  List<Widget> _friendButtons() {
    final id = _profile!['id'] as int;
    final relationship = _profile!['friendship'] as Map<String, dynamic>?;
    if (relationship == null) {
      return [
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _friendAction(() => _service.sendFriendRequest(id)),
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Dodaj do znajomych'),
        ),
      ];
    }
    final accepted = relationship['status'] == 'accepted';
    final incoming = relationship['direction'] == 'incoming';
    return [
      Text(
        accepted
            ? 'Jesteście znajomymi'
            : incoming
            ? 'Ten gracz zaprasza Cię do znajomych'
            : 'Zaproszenie zostało wysłane',
        style: TextStyle(color: context.colors.muted),
      ),
      const SizedBox(height: 10),
      if (!accepted && incoming)
        FilledButton(
          onPressed: _busy
              ? null
              : () => _friendAction(() => _service.acceptFriendRequest(id)),
          child: const Text('Akceptuj zaproszenie'),
        ),
      OutlinedButton(
        onPressed: _busy
            ? null
            : () => _friendAction(() => _service.removeFriendship(id)),
        child: Text(
          accepted
              ? 'Usuń ze znajomych'
              : incoming
              ? 'Odrzuć zaproszenie'
              : 'Anuluj zaproszenie',
        ),
      ),
    ];
  }

  Widget _libraryTile(Map<String, dynamic> entry) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => GameDetailsScreen(
            inLibrary: _own,
            game: {
              'id': entry['game'],
              'name': entry['game_name'],
              'cover_url': entry['game_cover_url'],
              'release_date': entry['game_release_date'],
            },
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            GameCover(
              gameId: entry['game'] as int,
              url: entry['game_cover_url'] as String?,
              width: 54,
              height: 72,
              borderRadius: 8,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry['game_name'] as String? ?? 'Gra',
                    style: TextStyle(
                      color: context.colors.text,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      LibraryStatusBadge(state: entry['state'] as String?),
                      Text(
                        entry['rating'] == null
                            ? 'Bez oceny'
                            : '★ ${entry['rating']}/10',
                        style: TextStyle(
                          color: context.colors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_own)
              IconButton(
                tooltip: entry['is_favorite'] == true ? 'Usuń z ulubionych' : 'Dodaj do ulubionych',
                onPressed: _savingFavorite ? null : () => _toggleFavorite(entry),
                icon: Icon(
                  entry['is_favorite'] == true ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: entry['is_favorite'] == true ? context.colors.rose : context.colors.muted,
                ),
              )
            else
              Icon(Icons.chevron_right_rounded, color: context.colors.muted),
          ],
        ),
      ),
    ),
  );

  Widget _favoriteTile(Map<String, dynamic> entry) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: GameCover(gameId: entry['game'] as int?, url: entry['game_cover_url'] as String?, width: 42, height: 56, borderRadius: 7),
      title: Text(entry['game_name'] as String? ?? 'Gra', maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: IconButton(
        tooltip: 'Usuń z ulubionych',
        onPressed: _savingFavorite ? null : () => _toggleFavorite(entry),
        icon: Icon(Icons.favorite_rounded, color: context.colors.rose),
      ),
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => GameDetailsScreen(inLibrary: true, game: {
        'id': entry['game'], 'name': entry['game_name'], 'cover_url': entry['game_cover_url'], 'release_date': entry['game_release_date'],
      }))),
    ),
  );

  Widget _link({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: color ?? context.colors.accent, size: 21),
    title: Text(
      label,
      style: TextStyle(
        color: color ?? context.colors.text,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    ),
    trailing: Icon(
      Icons.chevron_right_rounded,
      size: 19,
      color: context.colors.muted,
    ),
    onTap: onTap,
  );
}
