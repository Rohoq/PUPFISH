import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'games_screen.dart';
import '../widgets/top_games.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.onDestinationSelected});

  final ValueChanged<int>? onDestinationSelected;

  void _openTab(BuildContext context, int index, Widget screen) {
    if (onDestinationSelected != null) {
      onDestinationSelected!(index);
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEFFAFF),
      appBar: AppBar(
        backgroundColor: const Color(0xFFEFFAFF),
        title: Row(
          children: [
            Image.asset(
              'assets/Devils_Hole_Pupfish.webp',
              width: 34,
              height: 34,
            ),
            const SizedBox(width: 8),
            const Text(
              'Pupfish',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Wyloguj się',
            onPressed: () async {
              await AuthService().logout();

              if (context.mounted) {
                Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (_) => false,
                );
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 20),
              child: Text(
                'Najlepsze gry według\nspołeczności',
                textAlign: TextAlign.left,
                style: TextStyle(
                  color: Color(0xFF073B50),
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
            const TopGames(),
            TextButton(
              onPressed: () => _openTab(context, 1, const GamesScreen()),
              child: const Text('Odkrywaj gry'),
            ),
          ],
        ),
      ),
    );
  }
}
