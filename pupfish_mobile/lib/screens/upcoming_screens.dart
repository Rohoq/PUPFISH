import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/space_widgets.dart';

class FriendsScreen extends StatelessWidget {
  const FriendsScreen({super.key, this.onProfile});
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(onProfile: onProfile),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
      children: [
        const ScreenHeading(
          title: 'Znajomi',
          subtitle: 'Dobre gry są jeszcze lepsze w dobrym towarzystwie.',
        ),
        const SizedBox(height: 24),
        const TextField(
          enabled: false,
          decoration: InputDecoration(
            hintText: 'Szukaj graczy…',
            prefixIcon: Icon(Icons.search_rounded),
            suffixIcon: Icon(Icons.lock_outline_rounded, size: 17),
          ),
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final label in ['Moi znajomi', 'Otrzymane', 'Wysłane'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Chip(label: Text('$label  —')),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const FeaturePlaceholder(
          title: 'Granie łączy ludzi',
          description:
              'Wyszukiwanie graczy, zaproszenia i biblioteki znajomych pojawią się tutaj w kolejnej wersji.',
          icon: Icons.people_outline_rounded,
        ),
        const SizedBox(height: 24),
        const SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Wasze wspólne przygody',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 10),
              Text(
                'Zobaczysz, w co grają znajomi i które tytuły polecają.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 13,
                  height: 1.6,
                ),
              ),
              SizedBox(height: 18),
              OutlinedButton(
                onPressed: null,
                child: Text('Dodaj znajomego · Wkrótce'),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class StatisticsScreen extends StatelessWidget {
  const StatisticsScreen({super.key, this.onProfile});
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(onProfile: onProfile),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
      children: [
        const ScreenHeading(
          title: 'Statystyki',
          subtitle: 'Każda przygoda się liczy. Zobacz swoje postępy.',
        ),
        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final label in [
              'Wszystkie gry',
              'Ukończone',
              'Średnia ocen',
            ]) ...[
              if (label != 'Wszystkie gry') const SizedBox(width: 10),
              Expanded(
                child: SurfaceCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '—',
                        style: TextStyle(
                          fontSize: 27,
                          color: AppColors.lavender,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 20),
        const FeaturePlaceholder(
          title: 'Twoje granie w liczbach',
          description:
              'Pełne statystyki biblioteki i podsumowania aktywności są w przygotowaniu. Podstawowe podsumowanie wczytanych gier znajdziesz już w Bibliotece.',
          icon: Icons.bar_chart_rounded,
        ),
        const SizedBox(height: 20),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Twoja biblioteka w liczbach',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              const Text(
                'Zestawienie pojawi się po uruchomieniu statystyk.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              for (final label in [
                'W trakcie',
                'Ukończone',
                'Posiadane',
                'Lista życzeń',
                'Porzucone',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              color: AppColors.muted,
                              fontSize: 13,
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            '—',
                            style: TextStyle(color: AppColors.muted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        height: 7,
                        decoration: BoxDecoration(
                          color: AppColors.border,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
