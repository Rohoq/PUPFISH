import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/widgets/top_games.dart';
import 'package:pupfish_mobile/widgets/game_cover.dart';
import 'package:pupfish_mobile/screens/game_details_screen.dart';
import 'package:pupfish_mobile/config/api_config.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('missing cover uses the same image in ranking and details', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TopGames(
              loadGames: () async => [
                {
                  'id': 42,
                  'name': 'Game without cover',
                  'rating': 90.0,
                  'community_rating': 8.0,
                  'community_rating_count': 5,
                  'cover_url': null,
                },
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    String imageUrl() =>
        (tester
                    .widget<Image>(
                      find
                          .descendant(
                            of: find.byType(GameCover),
                            matching: find.byType(Image),
                          )
                          .first,
                    )
                    .image
                as NetworkImage)
            .url;
    final rankingImage = imageUrl();
    expect(rankingImage, '${ApiConfig.baseUrl}/games/42/thumbnail/');
    await tester.tap(find.text('Game without cover'));
    await tester.pumpAndSettle();
    expect(find.byType(GameDetailsScreen), findsOneWidget);
    expect(imageUrl(), rankingImage);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ranking shows ten games and the supplied ratings', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TopGames(
              loadGames: () async => [
                for (var i = 0; i < 10; i++)
                  {
                    'id': i + 1,
                    'name': 'Gra ${i + 1}',
                    'rating': 10.0 + i,
                    'community_rating': 9.5 - i / 10,
                    'community_rating_count': 5 + i,
                  },
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('TOP 10 gier według graczy Pupfish'), findsOneWidget);
    expect(find.text('Gra 1'), findsOneWidget);
    expect(find.text('Gra 10'), findsOneWidget);
    expect(find.text('Krytycy IGDB'), findsNWidgets(10));
    expect(find.text('Gracze Pupfish'), findsNWidgets(10));
    expect(find.text('9,5/10'), findsOneWidget);
    expect(find.text('(5)'), findsOneWidget);
    expect(find.textContaining('Społeczność IGDB:'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ranking can retry a failed request', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TopGames(
            loadGames: () async {
              if (++calls == 1) throw Exception('offline');
              return [];
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spróbuj ponownie'));
    await tester.pumpAndSettle();
    expect(
      find.text('Brak ocen graczy Pupfisha. Oceń pierwszą grę w bibliotece.'),
      findsOneWidget,
    );
    expect(calls, 2);
  });

  testWidgets('a refreshed ranking replaces old community scores', (
    tester,
  ) async {
    Widget ranking(String name, double score) => MaterialApp(
      home: Scaffold(
        body: TopGames(
          loadGames: () async => [
            {
              'id': 1,
              'name': name,
              'community_rating': score,
              'community_rating_count': 2,
              'rating': 100.0,
            },
          ],
        ),
      ),
    );
    await tester.pumpWidget(ranking('Pierwszy lider', 8.0));
    await tester.pumpAndSettle();
    expect(find.text('8,0/10'), findsOneWidget);
    await tester.pumpWidget(ranking('Nowy lider', 9.5));
    await tester.pumpAndSettle();
    expect(find.text('Pierwszy lider'), findsNothing);
    expect(find.text('Nowy lider'), findsOneWidget);
    expect(find.text('9,5/10'), findsOneWidget);
    expect(find.text('10,0/10'), findsNothing);
  });
}
