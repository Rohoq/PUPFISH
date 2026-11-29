import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/space_widgets.dart';
import 'login_screen.dart';
import 'platforms_screen.dart';
import 'posts_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    await AuthService().logout();
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SpaceAppBar(),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
      children: [
        const ScreenHeading(
          title: 'Twój profil',
          subtitle: 'Twoje gry, Twój styl, Twoja przestrzeń.',
        ),
        const SizedBox(height: 24),
        const SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: AppColors.primarySoft,
                    child: Icon(
                      Icons.person_outline_rounded,
                      color: AppColors.lavender,
                      size: 32,
                    ),
                  ),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Profil gracza',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 7),
                        ComingSoonBadge(),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 24),
              Text('Nazwa wyświetlana', style: TextStyle(fontSize: 13)),
              SizedBox(height: 8),
              TextField(
                enabled: false,
                decoration: InputDecoration(hintText: 'Twoja nazwa gracza'),
              ),
              SizedBox(height: 18),
              Text('O mnie', style: TextStyle(fontSize: 13)),
              SizedBox(height: 8),
              TextField(
                enabled: false,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Miejsce na Twoją historię…',
                ),
              ),
              SizedBox(height: 18),
              FilledButton(
                onPressed: null,
                child: Text('Zapisz zmiany · Wkrótce'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const FeaturePlaceholder(
          title: 'Ulubione gry',
          description:
              'Tutaj wyróżnisz tytuły, do których zawsze chcesz wracać.',
          icon: Icons.favorite_border_rounded,
        ),
        const SizedBox(height: 20),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Twoja przestrzeń',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              _link(
                Icons.sports_esports_outlined,
                'Moje platformy',
                () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const PlatformsScreen(),
                  ),
                ),
              ),
              const Divider(),
              _link(
                Icons.forum_outlined,
                'Dyskusje społeczności',
                () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const PostsScreen()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Prywatność i konto',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  SizedBox(width: 8),
                  ComingSoonBadge(),
                ],
              ),
              SizedBox(height: 20),
              TextField(
                enabled: false,
                decoration: InputDecoration(
                  labelText: 'Widoczność profilu',
                  hintText: 'Ustawienia w przygotowaniu',
                  suffixIcon: Icon(Icons.expand_more_rounded),
                ),
              ),
              SizedBox(height: 14),
              TextField(
                enabled: false,
                decoration: InputDecoration(
                  labelText: 'Widoczność biblioteki',
                  hintText: 'Ustawienia w przygotowaniu',
                  suffixIcon: Icon(Icons.expand_more_rounded),
                ),
              ),
              SizedBox(height: 16),
              OutlinedButton(
                onPressed: null,
                child: Text('Zmień hasło · Wkrótce'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () => _logout(context),
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.rose),
          icon: const Icon(Icons.logout_rounded, size: 19),
          label: const Text('Wyloguj się'),
        ),
      ],
    ),
  );

  Widget _link(IconData icon, String label, VoidCallback onTap) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon, color: AppColors.lavender, size: 21),
    title: Text(label, style: const TextStyle(fontSize: 14)),
    trailing: const Icon(
      Icons.chevron_right_rounded,
      size: 20,
      color: AppColors.muted,
    ),
    onTap: onTap,
  );
}
