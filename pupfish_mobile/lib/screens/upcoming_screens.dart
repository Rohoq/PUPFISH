import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/space_widgets.dart';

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
                      Text(
                        '—',
                        style: TextStyle(
                          fontSize: 27,
                          color: context.colors.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        style: TextStyle(
                          color: context.colors.muted,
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
              Text(
                'Zestawienie pojawi się po uruchomieniu statystyk.',
                style: TextStyle(
                  color: context.colors.muted,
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
                            style: TextStyle(
                              color: context.colors.muted,
                              fontSize: 13,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '—',
                            style: TextStyle(color: context.colors.muted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        height: 7,
                        decoration: BoxDecoration(
                          color: context.colors.border,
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
