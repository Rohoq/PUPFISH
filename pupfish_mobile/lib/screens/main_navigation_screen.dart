import 'package:flutter/material.dart';
import 'games_screen.dart';
import 'home_screen.dart';
import 'library_screen.dart';
import 'posts_screen.dart';
import 'profile_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  final _visitedTabs = <int>{0};
  final _navigatorKeys = List.generate(5, (_) => GlobalKey<NavigatorState>());

  void _selectTab(int index) {
    if (index == _selectedIndex) {
      _navigatorKeys[index].currentState?.popUntil((route) => route.isFirst);
      return;
    }
    setState(() {
      _selectedIndex = index;
      _visitedTabs.add(index);
    });
  }

  Widget _page(int index) => switch (index) {
    0 => HomeScreen(onDestinationSelected: _selectTab),
    1 => const GamesScreen(),
    2 => const PostsScreen(),
    3 => const LibraryScreen(),
    _ => const ProfileScreen(),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEFFAFF),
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
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(36),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFFD6EBF2))),
            ),
            child: NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: _selectTab,
              backgroundColor: const Color(0xFFE8FAFD),
              surfaceTintColor: Colors.transparent,
              indicatorColor: const Color(0xFFD2E8EB),
              height: 68,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Start',
                ),
                NavigationDestination(
                  icon: Icon(Icons.explore_outlined),
                  selectedIcon: Icon(Icons.explore),
                  label: 'Odkrywaj',
                ),
                NavigationDestination(
                  icon: Icon(Icons.forum_outlined),
                  selectedIcon: Icon(Icons.forum),
                  label: 'Dyskusje',
                ),
                NavigationDestination(
                  icon: Icon(Icons.video_library_outlined),
                  selectedIcon: Icon(Icons.video_library),
                  label: 'Biblioteka',
                ),
                NavigationDestination(
                  icon: Icon(Icons.account_circle_outlined),
                  selectedIcon: Icon(Icons.account_circle),
                  label: 'Profil',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
