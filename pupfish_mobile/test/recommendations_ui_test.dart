import 'package:dio/dio.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pupfish_mobile/screens/game_details_screen.dart';
import 'package:pupfish_mobile/services/game_service.dart';
import 'package:pupfish_mobile/theme/app_theme.dart';
import 'package:pupfish_mobile/widgets/recommendations_section.dart';

Map<String, dynamic> recommendationGame({String? reason}) => {
  'id': 42,
  'name': 'Polecana przygoda',
  'critic_rating': 8.4,
  'critic_rating_count': 12,
  'community_rating': 9.2,
  'community_rating_count': 5,
  'recommendation_reason': reason ?? 'Podobne do wysoko ocenionych gier RPG.',
};

class DetailRatingsService extends GameService {
  final details = Completer<Map<String, dynamic>>();
  final requestedIds = <int>[];

  @override
  Future<Map<String, dynamic>> getGameDetails(int gameId) {
    requestedIds.add(gameId);
    return details.future;
  }

  @override
  Future<List<dynamic>> getGameNews(int gameId, {int count = 10}) async => [];

  @override
  Future<Map<String, dynamic>> getGameCommentsPage(
    int gameId, {
    int page = 1,
    CancelToken? cancelToken,
  }) async => {'results': [], 'next': null, 'count': 0};

  @override
  Future<List<dynamic>> getGamePlatforms({int? gameId}) async => [];
}

void main() {
  Future<void> showSection(
    WidgetTester tester,
    Future<Map<String, dynamic>> Function() load, {
    ValueChanged<Map<String, dynamic>>? onOpenGame,
    VoidCallback? onOpenLibrary,
    double width = 430,
  }) async {
    tester.view.physicalSize = Size(width, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: RecommendationsSection(
              loadRecommendations: load,
              onOpenGame: onOpenGame ?? (_) {},
              onOpenLibrary: onOpenLibrary,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'recommendations show loading then reason and both score sources',
    (tester) async {
      final response = Completer<Map<String, dynamic>>();
      Map<String, dynamic>? opened;
      await showSection(
        tester,
        () => response.future,
        onOpenGame: (game) => opened = game,
      );
      expect(find.text('Dla Ciebie'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      response.complete({
        'results': [recommendationGame()],
        'count': 1,
        'personalized': true,
      });
      await tester.pumpAndSettle();
      expect(find.text('Polecana przygoda'), findsOneWidget);
      expect(
        find.text('Podobne do wysoko ocenionych gier RPG.'),
        findsOneWidget,
      );
      expect(find.text('Krytycy IGDB'), findsOneWidget);
      expect(find.text('Gracze Pupfish'), findsOneWidget);
      await tester.tap(find.text('Polecana przygoda'));
      expect(opened?['id'], 42);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed recommendations can be retried', (tester) async {
    var calls = 0;
    await showSection(tester, () async {
      if (++calls == 1) throw Exception('offline');
      return {
        'results': [recommendationGame()],
        'count': 1,
        'personalized': true,
      };
    });
    await tester.pumpAndSettle();
    expect(find.text('Polecana przygoda'), findsNothing);
    await tester.tap(find.text('Spróbuj ponownie'));
    await tester.pumpAndSettle();
    expect(find.text('Polecana przygoda'), findsOneWidget);
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending generation is polled until the saved list is ready', (
    tester,
  ) async {
    var calls = 0;
    await showSection(tester, () async {
      calls++;
      if (calls == 1) {
        return {
          'status': 'pending',
          'retry_after': 3,
          'results': [],
          'personalized': false,
        };
      }
      return {
        'status': 'ready',
        'results': [recommendationGame()],
        'personalized': true,
      };
    });
    await tester.pump();
    expect(find.text('Przygotowujemy Twoje propozycje'), findsOneWidget);
    expect(find.text('Kolejne odkrycia przed Tobą'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Polecana przygoda'), findsOneWidget);
    expect(find.text('Przygotowujemy Twoje propozycje'), findsNothing);
    expect(calls, 2);
  });

  testWidgets(
    'previous recommendations remain visible while the worker refreshes',
    (tester) async {
      var calls = 0;
      final fresh = Completer<Map<String, dynamic>>();
      await showSection(tester, () {
        if (++calls == 1) {
          return Future.value({
            'status': 'refreshing',
            'retry_after': 3,
            'results': [recommendationGame()],
            'personalized': true,
          });
        }
        return fresh.future;
      });
      await tester.pump();
      expect(find.text('Polecana przygoda'), findsOneWidget);
      expect(find.textContaining('Odświeżamy propozycje.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.text('Polecana przygoda'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      fresh.complete({
        'status': 'ready',
        'results': [
          {...recommendationGame(), 'name': 'Nowa propozycja'},
        ],
        'personalized': true,
      });
      await tester.pumpAndSettle();
      expect(find.text('Nowa propozycja'), findsOneWidget);
      expect(find.text('Polecana przygoda'), findsNothing);
      expect(find.textContaining('Odświeżamy propozycje.'), findsNothing);
    },
  );

  testWidgets('refresh errors retain the saved list and allow retry', (
    tester,
  ) async {
    var calls = 0;
    await showSection(tester, () async {
      calls++;
      if (calls == 2) throw Exception('offline');
      return {
        'status': calls == 1 ? 'refreshing' : 'ready',
        'retry_after': 3,
        'results': [recommendationGame()],
        'personalized': true,
      };
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Polecana przygoda'), findsOneWidget);
    expect(find.text('Nie udało się odświeżyć propozycji.'), findsOneWidget);
    await tester.tap(find.text('Spróbuj ponownie'));
    await tester.pumpAndSettle();
    expect(calls, 3);
    expect(find.text('Nie udało się odświeżyć propozycji.'), findsNothing);
  });

  testWidgets('disposing pending recommendations cancels polling', (
    tester,
  ) async {
    var calls = 0;
    await showSection(tester, () async {
      calls++;
      return {'status': 'pending', 'retry_after': 3, 'results': []};
    });
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 10));
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing worker does not cause endless automatic requests', (
    tester,
  ) async {
    var calls = 0;
    await showSection(tester, () async {
      calls++;
      return {'status': 'pending', 'retry_after': 3, 'results': []};
    });
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(calls, 21);
    expect(find.text('Sprawdź ponownie'), findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    expect(calls, 21);
  });

  testWidgets('scrolling away and back retains the loaded recommendations', (
    tester,
  ) async {
    var calls = 0;
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: CustomScrollView(
            controller: controller,
            slivers: [
              SliverList.list(
                children: [
                  RecommendationsSection(
                    loadRecommendations: () async {
                      calls++;
                      return {
                        'status': 'ready',
                        'results': [recommendationGame()],
                        'personalized': true,
                      };
                    },
                    onOpenGame: (_) {},
                  ),
                  const SizedBox(height: 5000),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    controller.jumpTo(3000);
    await tester.pumpAndSettle();
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.text('Polecana przygoda'), findsOneWidget);
    expect(calls, 1);
  });

  testWidgets(
    'recommendations expand in batches and collapse without refetching',
    (tester) async {
      var loads = 0;
      await showSection(tester, () async {
        loads++;
        return {
          'results': [
            for (var id = 1; id <= 7; id++)
              {...recommendationGame(), 'id': id, 'name': 'Propozycja $id'},
          ],
          'count': 7,
          'personalized': true,
        };
      });
      await tester.pumpAndSettle();
      expect(find.text('Gracze Pupfish'), findsNWidgets(3));
      expect(find.text('Propozycja 4'), findsNothing);
      expect(find.text('Pokaż mniej'), findsNothing);

      await tester.ensureVisible(find.text('Pokaż więcej propozycji'));
      await tester.tap(find.text('Pokaż więcej propozycji'));
      await tester.pumpAndSettle();
      expect(find.text('Gracze Pupfish'), findsNWidgets(6));
      expect(find.text('Propozycja 6'), findsOneWidget);
      expect(find.text('Propozycja 7'), findsNothing);

      await tester.ensureVisible(find.text('Pokaż więcej propozycji'));
      await tester.tap(find.text('Pokaż więcej propozycji'));
      await tester.pumpAndSettle();
      expect(find.text('Gracze Pupfish'), findsNWidgets(7));
      expect(find.text('Propozycja 7'), findsOneWidget);
      expect(find.text('Pokaż więcej propozycji'), findsNothing);

      await tester.ensureVisible(find.text('Pokaż mniej'));
      await tester.tap(find.text('Pokaż mniej'));
      await tester.pumpAndSettle();
      expect(find.text('Gracze Pupfish'), findsNWidgets(3));
      expect(find.text('Propozycja 4'), findsNothing);
      expect(find.text('Pokaż więcej propozycji'), findsOneWidget);
      expect(find.text('Pokaż mniej'), findsNothing);
      expect(loads, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty recommendations leave a readable stable section', (
    tester,
  ) async {
    await showSection(
      tester,
      () async => {'results': [], 'count': 0, 'personalized': false},
    );
    await tester.pumpAndSettle();
    expect(find.text('Dla Ciebie'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Polecana przygoda'), findsNothing);
    expect(find.text('Kolejne odkrycia przed Tobą'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cold start explains that choices are not personalized yet', (
    tester,
  ) async {
    var libraryOpened = false;
    await showSection(
      tester,
      () async => {
        'results': [recommendationGame(reason: 'Wysoko oceniana gra.')],
        'count': 1,
        'personalized': false,
      },
      onOpenLibrary: () => libraryOpened = true,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Na dobry początek:'), findsOneWidget);
    expect(
      find.text('Propozycje na podstawie Twojej biblioteki i ocen znajomych.'),
      findsNothing,
    );
    expect(find.text('Wysoko oceniana gra.'), findsOneWidget);
    await tester.tap(find.text('Oceń gry w bibliotece'));
    expect(libraryOpened, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long recommendation reason and both ratings fit 320 px', (
    tester,
  ) async {
    final reason =
        'Podobne do Twoich ulubionych rozbudowanych gier fabularnych z odkrywaniem świata i przygodą fantasy.';
    await showSection(
      tester,
      () async => {
        'results': [recommendationGame(reason: reason)],
        'count': 1,
        'personalized': true,
      },
      width: 320,
    );
    await tester.pumpAndSettle();
    expect(find.text(reason), findsOneWidget);
    expect(find.text('Krytycy IGDB'), findsOneWidget);
    expect(find.text('Gracze Pupfish'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'details opened from incomplete library data load current ratings',
    (tester) async {
      final service = DetailRatingsService();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: GameDetailsScreen(
            game: const {'id': 42, 'name': 'Nazwa z biblioteki'},
            gameService: service,
          ),
        ),
      );
      await tester.pump();
      expect(service.requestedIds, [42]);
      expect(find.text('Nazwa z biblioteki'), findsWidgets);
      service.details.complete(recommendationGame());
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp(r'8[,.]4')), findsOneWidget);
      expect(find.textContaining(RegExp(r'9[,.]2')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed fresh details retain the cached title', (tester) async {
    final service = DetailRatingsService();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: GameDetailsScreen(
          game: const {'id': 42, 'name': 'Nazwa z biblioteki'},
          gameService: service,
        ),
      ),
    );
    await tester.pump();
    service.details.completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Nazwa z biblioteki'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
