import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/game_service.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'profile_screen.dart';
import 'games_screen.dart';
import 'posts_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({
    super.key,
    this.gameService,
    this.initialIndex = 0,
  }) : assert(initialIndex >= 0 && initialIndex < 5);
  final GameService? gameService;
  final int initialIndex;
  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  late int _selectedIndex;
  late final Set<int> _visitedTabs;
  final _navigatorKeys = List.generate(5, (_) => GlobalKey<NavigatorState>());
  final _libraryKey = GlobalKey<LibraryScreenState>();
  final _homeKey = GlobalKey<HomeScreenState>();

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex;
    _visitedTabs = {widget.initialIndex};
  }

  void _selectTab(int index) {
    if (index == _selectedIndex) {
      _navigatorKeys[index].currentState?.popUntil((route) => route.isFirst);
      return;
    }
    setState(() {
      _selectedIndex = index;
      _visitedTabs.add(index);
    });
    if (index == 3) _libraryKey.currentState?.refresh();
    if (index == 0) _homeKey.currentState?.refresh();
  }

  Widget _page(int index) => switch (index) {
    0 => HomeScreen(
      key: _homeKey,
      gameService: widget.gameService,
      onDiscover: () => _selectTab(1),
      onLibrary: () => _selectTab(3),
      onDiscussions: () => _selectTab(2),
    ),
    1 => GamesScreen(gameService: widget.gameService),
    2 => const PostsScreen(),
    3 => LibraryScreen(
      key: _libraryKey,
      gameService: widget.gameService,
      onDiscover: () => _selectTab(1),
      onProfile: () => _selectTab(4),
    ),
    _ => const ProfileScreen(),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _selectedIndex,
      children: List.generate(5, (index) {
        if (!_visitedTabs.contains(index)) return const SizedBox.shrink();
        return NavigatorPopHandler<Object?>(
          enabled: index == _selectedIndex,
          onPopWithResult: (result) =>
              _navigatorKeys[index].currentState!.pop(result),
          child: TickerMode(
            enabled: index == _selectedIndex,
            child: Navigator(
              key: _navigatorKeys[index],
              onGenerateRoute: (_) =>
                  MaterialPageRoute<void>(builder: (_) => _page(index)),
            ),
          ),
        );
      }),
    ),
    bottomNavigationBar: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.border)),
      ),
      child: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Start',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore_rounded),
            label: 'Odkrywaj',
          ),
          NavigationDestination(
            icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum_rounded),
            label: 'Dyskusje',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_books_outlined),
            selectedIcon: Icon(Icons.library_books_rounded),
            label: 'Biblioteka',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    ),
  );
}
