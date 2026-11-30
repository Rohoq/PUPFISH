import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/screens/games_screen.dart';
import 'package:pupfish_mobile/screens/posts_screen.dart';
import 'package:pupfish_mobile/services/game_service.dart';
import 'package:pupfish_mobile/services/post_service.dart';
import 'package:pupfish_mobile/theme/app_theme.dart';
import 'package:pupfish_mobile/widgets/scrolling_page.dart';
import 'package:pupfish_mobile/widgets/space_widgets.dart';

class ScrollGames extends GameService {
  final calls = <({int page, String search})>[];
  @override
  Future<Map<String, dynamic>> getGames({
    int page = 1,
    String search = '',
  }) async {
    calls.add((page: page, search: search));
    return {
      'count': 21,
      'results': [
        for (
          var index = page == 1 ? 1 : 21;
          index <= (page == 1 ? 20 : 21);
          index++
        )
          {
            'id': index,
            'name': 'Testowa gra $index',
            'release_date': '2020-01-01',
            'community_rating': 9.0,
            'community_rating_count': 5,
          },
      ],
    };
  }
}

class ScrollPosts extends PostService {
  final pages = <int>[];
  @override
  Future<Map<String, dynamic>> getPosts({int? gameId, int page = 1}) async {
    pages.add(page);
    return {
      'count': 21,
      'results': [
        for (
          var index = page == 1 ? 1 : 21;
          index <= (page == 1 ? 20 : 21);
          index++
        )
          {
            'id': index,
            'title': 'Dyskusja numer $index',
            'content': 'Przykładowa treść rozmowy o grze.',
            'username': 'Gracz',
            'user': 1,
            'created_at': '2026-11-30T10:00:00Z',
            'game': 1,
          },
      ],
    };
  }
}

void main() {
  setUpAll(() async {
    const fonts = String.fromEnvironment('UI_FONT_DIR');
    if (fonts.isEmpty) return;
    for (final family in ['Roboto', 'Ahem']) {
      final loader = FontLoader(family);
      for (final font in [
        'roboto-regular.ttf',
        'roboto-medium.ttf',
        'roboto-bold.ttf',
      ]) {
        loader.addFont(
          File('$fonts/$font').readAsBytes().then(ByteData.sublistView),
        );
      }
      await loader.load();
    }
    await (FontLoader('MaterialIcons')..addFont(
          File(
            '$fonts/materialicons-regular.otf',
          ).readAsBytes().then(ByteData.sublistView),
        ))
        .load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> capture(WidgetTester tester, String name) async {
    const directory = String.fromEnvironment('UI_PREVIEW_DIR');
    if (directory.isEmpty) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('scroll-preview')),
      );
      final preview = await boundary.toImage(pixelRatio: 2);
      final bytes = await preview.toByteData(format: ui.ImageByteFormat.png);
      await Directory(directory).create(recursive: true);
      await File(
        '$directory/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      preview.dispose();
    });
  }

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('scroll-preview'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'catalog heading search and toolbar leave the viewport together and search survives',
    (tester) async {
      final service = ScrollGames();
      await show(tester, GamesScreen(gameService: service));
      expect(find.byType(BrandMark).hitTestable(), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Test');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await capture(tester, 'catalog-before-scroll');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -850));
      await tester.pumpAndSettle();
      await capture(tester, 'catalog-after-scroll');
      expect(find.byType(BrandMark).hitTestable(), findsNothing);
      expect(
        find.text('Znajdź swoją następną przygodę.').hitTestable(),
        findsNothing,
      );
      expect(find.byType(TextField).hitTestable(), findsNothing);
      expect(find.byType(Scrollable), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 1100));
      await tester.pumpAndSettle();
      expect(find.byType(BrandMark).hitTestable(), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Test',
      );
      expect(service.calls.length, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'catalog pagination keeps the query and returns to the next page start',
    (tester) async {
      final service = ScrollGames();
      await show(tester, GamesScreen(gameService: service));
      await tester.enterText(find.byType(TextField), 'Test');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byTooltip('Następna strona'),
        600,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Następna strona'));
      await tester.pumpAndSettle();
      expect(service.calls.last, (page: 2, search: 'Test'));
      expect(find.byType(BrandMark).hitTestable(), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Test',
      );
      expect(find.text('Testowa gra 21'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'discussion heading and toolbar scroll with posts on a narrow phone',
    (tester) async {
      final service = ScrollPosts();
      await show(tester, PostsScreen(postService: service));
      expect(find.text('Dyskusje').hitTestable(), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
      await tester.pumpAndSettle();
      expect(find.text('Dyskusje').hitTestable(), findsNothing);
      await capture(tester, 'posts-after-scroll');
      expect(find.byType(BrandMark).hitTestable(), findsNothing);
      expect(find.byType(Scrollable), findsOneWidget);
      expect(service.pages, [1]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('system back still works after scrolling a detail toolbar away', (
    tester,
  ) async {
    await show(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    body: ScrollingPage(
                      title: 'Szczegóły',
                      children: [
                        for (var i = 0; i < 40; i++)
                          ListTile(title: Text('Wiersz $i')),
                      ],
                    ),
                  ),
                ),
              ),
              child: const Text('Otwórz'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Otwórz'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('Szczegóły').hitTestable(), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Otwórz'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
