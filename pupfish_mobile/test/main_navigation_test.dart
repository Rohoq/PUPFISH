import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/screens/main_navigation_screen.dart';
import 'package:pupfish_mobile/screens/profile_screen.dart';
import 'package:pupfish_mobile/screens/games_screen.dart';
import 'package:pupfish_mobile/services/game_service.dart';
import 'package:pupfish_mobile/theme/app_theme.dart';

class EmptyLibraryService extends GameService {
  @override
  Future<Map<String, dynamic>> getMyLibrary({int page = 1}) async => {
    'results': <Map<String, dynamic>>[],
    'next': null,
    'count': 0,
  };
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('navigation starts in library and opens profile placeholders', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MainNavigationScreen(gameService: EmptyLibraryService()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.text('Twoja biblioteka'), findsOneWidget);
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Zapisz zmiany · Wkrótce'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      4,
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Biblioteka'));
    await tester.pumpAndSettle();
    expect(find.text('Twoja biblioteka'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
  });

  testWidgets(
    'catalog stays inside library tab and switching tabs preserves route',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MainNavigationScreen(gameService: EmptyLibraryService()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Dodaj grę'));
      await tester.pumpAndSettle();
      expect(find.byType(GamesScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Biblioteka'));
      await tester.pumpAndSettle();
      expect(find.byType(GamesScreen), findsOneWidget);
      // Reselecting a destination returns to its root.
      await tester.tap(find.text('Biblioteka'));
      await tester.pumpAndSettle();
      expect(find.byType(GamesScreen), findsNothing);
      expect(find.text('Twoja biblioteka'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'friends and statistics use explicit upcoming states on a narrow phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MainNavigationScreen(gameService: EmptyLibraryService()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Znajomi'));
      await tester.pumpAndSettle();
      expect(find.text('Granie łączy ludzi'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Statystyki'));
      await tester.pumpAndSettle();
      expect(find.text('Twoje granie w liczbach'), findsOneWidget);
      expect(find.text('Wkrótce'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
