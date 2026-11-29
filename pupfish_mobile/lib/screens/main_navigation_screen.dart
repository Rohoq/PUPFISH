import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/game_service.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'profile_screen.dart';
import 'upcoming_screens.dart';
import 'games_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key, this.gameService});
  final GameService? gameService;
  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  final _visitedTabs = <int>{0};
  final _navigatorKeys = List.generate(5, (_) => GlobalKey<NavigatorState>());
  final _libraryKey = GlobalKey<LibraryScreenState>();

  void _selectTab(int index) {
    if (index == _selectedIndex) {
      _navigatorKeys[index].currentState?.popUntil((route) => route.isFirst);
      return;
    }
    setState(() {
      _selectedIndex = index;
      _visitedTabs.add(index);
    });
    if (index == 0) _libraryKey.currentState?.refresh();
  }

  Future<void> _discover() async {
    await _navigatorKeys[_selectedIndex].currentState?.push<void>(
      MaterialPageRoute(builder: (_) => const GamesScreen()),
    );
    _libraryKey.currentState?.refresh();
  }

  Widget _page(int index) => switch (index) {
    0 => LibraryScreen(
      key: _libraryKey,
      gameService: widget.gameService,
      onDiscover: _discover,
      onProfile: () => _selectTab(4),
    ),
    1 => HomeScreen(onDiscover: _discover, onProfile: () => _selectTab(4)),
    2 => FriendsScreen(onProfile: () => _selectTab(4)),
    3 => StatisticsScreen(onProfile: () => _selectTab(4)),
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
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.library_books_outlined),
            selectedIcon: Icon(Icons.library_books_rounded),
            label: 'Biblioteka',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'Dla Ciebie',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'Znajomi',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'Statystyki',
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
