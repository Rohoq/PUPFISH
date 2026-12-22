import 'package:flutter/material.dart';
import '../services/achievement_service.dart';
import '../services/api_error.dart';
import '../theme/app_theme.dart';
import '../widgets/scrolling_page.dart';
import '../widgets/space_widgets.dart';

class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key, this.achievementService});

  final AchievementService? achievementService;

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  late final _service = widget.achievementService ?? AchievementService();
  Map<String, dynamic>? _data;
  String _filter = 'all';
  String? _error;
  bool _loading = true;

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
      final data = await _service.getAchievements();
      if (mounted) setState(() => _data = data);
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = (_data?['total'] as num?)?.toInt() ?? 0;
    final unlocked = (_data?['unlocked_count'] as num?)?.toInt() ?? 0;
    final achievements = (_data?['achievements'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .where((item) => _filter == 'all' ||
            (_filter == 'unlocked' ? item['unlocked'] == true : item['unlocked'] != true))
        .toList();
    const categories = {
      'library': 'Biblioteka gier',
      'ratings': 'Oceny gier',
      'forum': 'Forum',
      'social': 'Znajomi i profil',
    };

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ScrollingPage(
          title: 'Osiągnięcia',
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
          children: [
            const ScreenHeading(
              eyebrow: 'Rozwijaj swoje konto',
              title: 'Osiągnięcia',
              subtitle: 'Wykonuj zadania i zdobywaj wyjątkowe odznaki.',
            ),
            const SizedBox(height: 22),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_error != null)
              EmptyState(
                title: 'Nie udało się wczytać osiągnięć',
                description: _error!,
                action: OutlinedButton(onPressed: _load, child: const Text('Spróbuj ponownie')),
              )
            else ...[
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Zdobyto $unlocked z $total odznak',
                        style: TextStyle(color: context.colors.text, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: total == 0 ? 0 : unlocked / total,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 8),
                    Text('${total == 0 ? 0 : (100 * unlocked / total).round()}% ukończone',
                        style: TextStyle(color: context.colors.muted, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                children: [
                  for (final (key, label) in [('all', 'Wszystkie'), ('locked', 'W trakcie'), ('unlocked', 'Zdobyte')])
                    ChoiceChip(label: Text(label), selected: _filter == key,
                        onSelected: (_) => setState(() => _filter = key)),
                ],
              ),
              for (final category in categories.entries) ...[
                ..._categorySection(category.key, category.value, achievements),
              ],
              if (achievements.isEmpty)
                const EmptyState(title: 'Brak osiągnięć w tym widoku', description: 'Zmień filtr, aby zobaczyć inne odznaki.'),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _categorySection(String key, String title, List<Map<String, dynamic>> all) {
    final items = all.where((item) => item['category'] == key).toList();
    if (items.isEmpty) return const [];
    return [
      const SizedBox(height: 24),
      Text(title, style: TextStyle(color: context.colors.text, fontSize: 19, fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      for (final item in items) _achievementCard(item),
    ];
  }

  Widget _achievementCard(Map<String, dynamic> item) {
    final target = (item['target'] as num?)?.toDouble() ?? 1;
    final progress = (item['progress'] as num?)?.toDouble() ?? 0;
    final unlocked = item['unlocked'] == true;
    final color = switch (item['color']) {
      'green' => context.colors.green,
      'gold' => context.colors.amber,
      'purple' => Colors.deepPurple,
      'blue' => context.colors.blue,
      'teal' => context.colors.accent,
      _ => context.colors.muted,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: unlocked ? color.withValues(alpha: .15) : context.colors.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(item['icon'] as String? ?? '🏆', style: TextStyle(fontSize: 23, color: unlocked ? color : context.colors.muted)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(child: Text(item['title'] as String? ?? 'Osiągnięcie', style: TextStyle(color: context.colors.text, fontWeight: FontWeight.w700))),
                    if (unlocked) Icon(Icons.check_circle_rounded, color: color, size: 19),
                  ]),
                  const SizedBox(height: 4),
                  Text(item['description'] as String? ?? '', style: TextStyle(color: context.colors.muted, fontSize: 12, height: 1.4)),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: target == 0 ? 0 : (progress / target).clamp(0.0, 1.0).toDouble(),
                    minHeight: 5,
                  ),
                  const SizedBox(height: 5),
                  Text('${progress.toInt()}/${target.toInt()}', style: TextStyle(color: context.colors.muted, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
