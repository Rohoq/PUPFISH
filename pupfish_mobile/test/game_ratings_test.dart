import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pupfish_mobile/screens/games_screen.dart';
import 'package:pupfish_mobile/services/game_service.dart';
import 'package:pupfish_mobile/theme/app_theme.dart';
import 'package:pupfish_mobile/widgets/game_ratings.dart';

class RatedCatalogService extends GameService {
  @override
  Future<Map<String, dynamic>> getGames({
    int page = 1,
    String search = '',
  }) async => {
    'results': [
      for (var id = 1; id <= 2; id++)
        {
          'id': id,
          'name': 'Długa nazwa gry fabularnej numer $id',
          'release_date': '2020-01-01',
          'critic_rating': 10.0,
          'critic_rating_count': 1234,
          'community_rating': 8.7,
          'community_rating_count': 123456,
        },
    ],
    'count': 2,
    'next': null,
  };
}

void main() {
  Future<void> showRatings(
    WidgetTester tester,
    Map<String, dynamic> game, {
    bool compact = false,
    double width = 430,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: GameRatings(game: game, compact: compact),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('critic and Pupfish scores retain separate labels and scales', (
    tester,
  ) async {
    await showRatings(tester, {
      'rating': 99.0,
      'rating_count': 500,
      'critic_rating': 8.4,
      'critic_rating_count': 13,
      'community_rating': 7.8,
      'community_rating_count': 3,
    });
    expect(find.text('Krytycy IGDB'), findsOneWidget);
    expect(find.text('Gracze Pupfish'), findsOneWidget);
    expect(find.textContaining(RegExp(r'8[,.]4')), findsOneWidget);
    expect(find.textContaining(RegExp(r'7[,.]8')), findsOneWidget);
    expect(find.textContaining('/10'), findsNWidgets(2));
    expect(find.text('13 ocen'), findsOneWidget);
    expect(find.text('3 oceny'), findsOneWidget);
    expect(find.textContaining('99'), findsNothing);
    expect(find.textContaining('500'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zero votes do not display a stale numeric score', (
    tester,
  ) async {
    await showRatings(tester, {
      'critic_rating': 9.1,
      'critic_rating_count': 0,
      'community_rating': 8.5,
      'community_rating_count': 0,
    });
    expect(find.text('Brak ocen'), findsNWidgets(2));
    expect(find.textContaining(RegExp(r'9[,.]1')), findsNothing);
    expect(find.textContaining(RegExp(r'8[,.]5')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('legacy IGDB user rating is never presented as Pupfish votes', (
    tester,
  ) async {
    await showRatings(tester, {'rating': 97.0, 'rating_count': 121});
    expect(find.text('Brak ocen'), findsNWidgets(2));
    expect(find.textContaining('97'), findsNothing);
    expect(find.textContaining('121'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final compact in [false, true]) {
    testWidgets('separate ratings fit 320 px (compact=$compact)', (
      tester,
    ) async {
      await showRatings(
        tester,
        {
          'critic_rating': 10.0,
          'critic_rating_count': 1234,
          'community_rating': 8.7,
          'community_rating_count': 123456,
        },
        compact: compact,
        width: 320,
      );
      expect(find.text('Krytycy IGDB'), findsOneWidget);
      expect(find.text('Gracze Pupfish'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('catalog grid keeps both score sources visible on 320 px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: GamesScreen(gameService: RatedCatalogService()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Krytycy IGDB'), findsNWidgets(2));
    expect(find.text('Gracze Pupfish'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
