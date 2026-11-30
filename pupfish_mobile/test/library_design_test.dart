import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pupfish_mobile/screens/main_navigation_screen.dart';
import 'package:pupfish_mobile/services/game_service.dart';
import 'package:pupfish_mobile/theme/app_theme.dart';

class DesignGameService extends GameService {
  bool failUpdates = false;
  final updates = <Map<String, dynamic>>[];
  final games = <Map<String, dynamic>>[
    {
      'id': 1,
      'game_name': 'Elden Ring',
      'game_release_date': '2022-02-25',
      'state': 'playing',
      'rating': 9,
    },
    {
      'id': 2,
      'game_name': 'Baldur’s Gate 3',
      'game_release_date': '2023-08-03',
      'state': 'playing',
      'rating': 10,
    },
    {
      'id': 3,
      'game_name': 'Hades',
      'game_release_date': '2020-09-17',
      'state': 'completed',
      'rating': 8,
    },
    {
      'id': 4,
      'game_name': 'Hollow Knight',
      'game_release_date': '2017-02-24',
      'state': 'dropped',
      'rating': null,
    },
  ];

  @override
  Future<Map<String, dynamic>> getMyLibrary({int page = 1}) async => {
    'results': games.map((g) => Map<String, dynamic>.from(g)).toList(),
    'count': games.length,
    'next': null,
  };

  @override
  Future<void> updateLibraryEntry(
    int entryId,
    Map<String, dynamic> changes,
  ) async {
    updates.add({'id': entryId, ...changes});
    if (failUpdates) throw Exception('offline');
    games.firstWhere((g) => g['id'] == entryId).addAll(changes);
  }
}

Future<void> capture(WidgetTester tester, String name) async {
  const directory = String.fromEnvironment('UI_PREVIEW_DIR');
  if (directory.isEmpty) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('preview')),
    );
    final image = await boundary.toImage(pixelRatio: 2);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(directory).create(recursive: true);
    await File('$directory/$name.png').writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> reveal(
  WidgetTester tester,
  Finder finder, {
  double delta = 200,
}) async {
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await tester.pumpAndSettle();
}

void phone(WidgetTester tester, double width) {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> openLibrary(WidgetTester tester, DesignGameService service) async {
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('preview'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark,
        home: MainNavigationScreen(gameService: service, initialIndex: 3),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Real SDK fonts are loaded only when explicitly exporting local previews.
    // Normal tests remain portable and use Flutter's standard test font.
    const fontDirectory = String.fromEnvironment('UI_FONT_DIR');
    if (fontDirectory.isEmpty) return;
    for (final family in ['Roboto', 'Ahem']) {
      final loader = FontLoader(family);
      for (final font in [
        'roboto-regular.ttf',
        'roboto-medium.ttf',
        'roboto-bold.ttf',
      ]) {
        loader.addFont(
          File('$fontDirectory/$font').readAsBytes().then(ByteData.sublistView),
        );
      }
      await loader.load();
    }
    await (FontLoader('MaterialIcons')..addFont(
          File(
            '$fontDirectory/materialicons-regular.otf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });
  testWidgets(
    'phone library supports search, filters and list view using API entries',
    (tester) async {
      phone(tester, 390);
      final service = DesignGameService();
      await openLibrary(tester, service);
      await capture(tester, 'library-top');
      expect(find.text('Moja biblioteka'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await reveal(tester, find.byKey(const ValueKey('library-game-1')));
      await capture(tester, 'library-games');
      await reveal(tester, find.byTooltip('Widok listy'), delta: -200);
      await tester.tap(find.byTooltip('Widok listy'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byType(TextField), delta: -200);
      await tester.enterText(find.byType(TextField), 'Hades');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('library-game-3')), findsOneWidget);
      expect(find.text('Elden Ring'), findsNothing);
      await tester.tap(find.byTooltip('Wyczyść wyszukiwanie'));
      await tester.pumpAndSettle();
      await reveal(
        tester,
        find.byKey(const ValueKey('library-filters')),
        delta: -200,
      );
      await tester.ensureVisible(
        find.widgetWithText(ChoiceChip, 'Ukończone  1'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Ukończone  1'));
      await tester.pumpAndSettle();
      await reveal(tester, find.byKey(const ValueKey('library-game-3')));
      expect(find.text('Hades'), findsOneWidget);
      expect(find.text('Hollow Knight'), findsNothing);
      expect(service.updates, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('library editor saves only supported state and rating fields', (
    tester,
  ) async {
    phone(tester, 390);
    final service = DesignGameService();
    await openLibrary(tester, service);
    await reveal(tester, find.byKey(const ValueKey('library-game-1')));
    await tester.tap(find.byKey(const ValueKey('library-game-1')));
    await tester.pumpAndSettle();
    await capture(tester, 'library-editor');
    final note = tester.widget<TextField>(find.byType(TextField).last);
    expect(note.enabled, isFalse);
    expect(find.text('Usuń z biblioteki · Wkrótce'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(-120, 0));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Zapisz zmiany'));
    await tester.tap(find.text('Zapisz zmiany'));
    await tester.pumpAndSettle();
    expect(service.updates, hasLength(1));
    expect(
      service.updates.single.keys,
      unorderedEquals(['id', 'state', 'rating']),
    );
    expect(service.updates.single['rating'], isNot(9));
    expect(find.text('Zmiany zostały zapisane.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed save preserves original library data', (tester) async {
    phone(tester, 320);
    final service = DesignGameService()..failUpdates = true;
    await openLibrary(tester, service);
    await reveal(tester, find.byKey(const ValueKey('library-game-1')));
    await tester.tap(find.byKey(const ValueKey('library-game-1')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Slider), const Offset(-100, 0));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Zapisz zmiany'));
    await tester.tap(find.text('Zapisz zmiany'));
    await tester.pumpAndSettle();
    expect(
      find.text('Nie udało się zapisać zmian. Spróbuj ponownie.'),
      findsOneWidget,
    );
    expect(find.text('Zmiany zostały zapisane.'), findsNothing);
    expect(service.games.first['rating'], 9);
    expect(tester.takeException(), isNull);
  });
}
