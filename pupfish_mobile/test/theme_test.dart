import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/main.dart';
import 'package:pupfish_mobile/screens/main_navigation_screen.dart';
import 'package:pupfish_mobile/screens/library_screen.dart';
import 'package:pupfish_mobile/theme/app_theme.dart';
import 'package:pupfish_mobile/theme/theme_controller.dart';
import 'package:pupfish_mobile/services/game_service.dart';

class ThemeGameService extends GameService {
  @override
  Future<Map<String, dynamic>> getMyLibrary({int page = 1}) async => {
    'results': [
      {'id': 1, 'game_name': 'Hades', 'state': 'playing', 'rating': 9},
    ],
    'count': 1,
    'next': null,
  };
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'theme preference survives a new controller and rapid changes keep the last choice',
    () async {
      final controller = ThemeController();
      await controller.restore();
      expect(controller.mode, ThemeMode.light);
      await controller.setMode(ThemeMode.dark);
      final restored = ThemeController();
      await restored.restore();
      expect(restored.mode, ThemeMode.dark);
      await Future.wait([
        controller.setMode(ThemeMode.light),
        controller.setMode(ThemeMode.dark),
        controller.setMode(ThemeMode.light),
      ]);
      final finalController = ThemeController();
      await finalController.restore();
      expect(finalController.mode, ThemeMode.light);
      controller.dispose();
      restored.dispose();
      finalController.dispose();
    },
  );

  test(
    'a slow preference restore does not replace a newer user selection',
    () async {
      final controller = ThemeController();
      final restoring = controller.restore();
      await controller.setMode(ThemeMode.dark);
      await restoring;
      expect(controller.mode, ThemeMode.dark);
      controller.dispose();
    },
  );

  testWidgets(
    'header toggle updates library, modal and saved preference without resetting navigation',
    (tester) async {
      final controller = ThemeController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MyApp(
          themeController: controller,
          home: MainNavigationScreen(
            initialIndex: 3,
            gameService: ThemeGameService(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final library = tester.element(find.byType(LibraryScreen));
      expect(Theme.of(library).brightness, Brightness.light);
      expect(library.colors.background, AppPalette.light.background);
      await tester.tap(find.byTooltip('Włącz ciemny motyw'));
      await tester.pumpAndSettle();
      expect(Theme.of(library).brightness, Brightness.dark);
      expect(library.colors.background, AppPalette.dark.background);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      expect(
        (await SharedPreferences.getInstance()).getString(
          ThemeController.preferenceKey,
        ),
        'dark',
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('library-game-1')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.byKey(const ValueKey('library-game-1'))),
        alignment: .4,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('library-game-1')));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(Slider))).brightness,
        Brightness.dark,
      );
      await controller.setMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(Slider))).brightness,
        Brightness.light,
      );
      expect(find.text('Zapisz zmiany'), findsOneWidget);
      Navigator.of(
        tester.element(find.byType(Slider)),
        rootNavigator: true,
      ).pop();
      await tester.pumpAndSettle();
      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('library-game-1')), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('profile appearance control works on a 320 px phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = ThemeController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MyApp(
        themeController: controller,
        home: MainNavigationScreen(
          initialIndex: 4,
          gameService: ThemeGameService(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Ciemny'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ciemny'));
    await tester.pumpAndSettle();
    expect(controller.mode, ThemeMode.dark);
    expect(find.byTooltip('Włącz jasny motyw').hitTestable(), findsNothing);
    await tester.tap(find.text('Jasny'));
    await tester.pumpAndSettle();
    expect(controller.mode, ThemeMode.light);
    await tester.scrollUntilVisible(
      find.byTooltip('Włącz ciemny motyw'),
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Włącz ciemny motyw').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
