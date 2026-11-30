import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/screens/main_navigation_screen.dart';
import 'package:pupfish_mobile/screens/profile_screen.dart';
import 'package:pupfish_mobile/screens/games_screen.dart';
import 'package:pupfish_mobile/services/game_service.dart';
import 'package:pupfish_mobile/theme/app_theme.dart';

class EmptyLibraryService extends GameService {
  int recommendationLoads = 0;

  @override
  Future<Map<String, dynamic>> getRecommendations() async {
    recommendationLoads++;
    return {
      'results': <Map<String, dynamic>>[],
      'count': 0,
      'personalized': false,
    };
  }

  @override
  Future<Map<String, dynamic>> getMyLibrary({int page = 1}) async => {
    'results': <Map<String, dynamic>>[],
    'next': null,
    'count': 0,
  };
  @override
  Future<List<Map<String, dynamic>>> getTopGames() async => [];
  @override
  Future<Map<String, dynamic>> getGames({
    int page = 1,
    String search = '',
  }) async => {'results': <Map<String, dynamic>>[], 'count': 0};
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'returning to Start refreshes recommendations after library visits',
    (tester) async {
      final service = EmptyLibraryService();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MainNavigationScreen(gameService: service),
        ),
      );
      await tester.pumpAndSettle();
      expect(service.recommendationLoads, 1);
      await tester.tap(find.text('Biblioteka'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
      expect(service.recommendationLoads, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'navigation starts at Start and exposes appearance and friends from profile',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MainNavigationScreen(gameService: EmptyLibraryService()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDestination), findsNWidgets(5));
      expect(find.text('Dobrze trafiłeś.'), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('Znajomi'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Wygląd aplikacji'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Wygląd aplikacji'), findsOneWidget);
      await tester.tap(find.text('Biblioteka'));
      await tester.pumpAndSettle();
      expect(find.text('Moja biblioteka'), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'library add action opens catalog tab and its search survives tab changes',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MainNavigationScreen(
            gameService: EmptyLibraryService(),
            initialIndex: 3,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Dodaj grę'));
      await tester.pumpAndSettle();
      expect(find.byType(GamesScreen), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      await tester.enterText(find.byType(TextField), 'Hades');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Odkrywaj'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Hades',
      );
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('friends expose search and request tabs on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MainNavigationScreen(
          gameService: EmptyLibraryService(),
          initialIndex: 4,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Znajomi'));
    await tester.pumpAndSettle();
    expect(find.text('Moi znajomi'), findsOneWidget);
    expect(find.text('Otrzymane'), findsOneWidget);
    expect(find.text('Wkrótce'), findsNothing);
    expect(
      tester.widget<TextField>(find.byType(TextField)).enabled,
      isNot(false),
    );
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Mój profil'), findsOneWidget);
  });
}
