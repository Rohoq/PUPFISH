import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pupfish_mobile/screens/library_screen.dart';
import 'package:pupfish_mobile/services/game_service.dart';
import 'package:pupfish_mobile/services/steam_news_content.dart';

class FakeGameService extends GameService {
  final List<int> requestedPages = [];
  bool failNextPage = false;

  @override
  Future<Map<String, dynamic>> getMyLibrary({int page = 1}) async {
    requestedPages.add(page);
    if (page == 2 && failNextPage) throw Exception('offline');
    return {
      'results': [
        {'id': page, 'game_name': 'Game $page', 'state': 'playing'},
      ],
      'next': page == 1 ? 'page=2' : null,
    };
  }
}

void main() {
  test('Steam links preserve their labels', () {
    expect(
      SteamNewsContent.toPlainText(
        '[url=https://example.com]Read [b]more[/b][/url] and '
        '[URL=https://example.org]another link[/URL]',
      ),
      'Read more and another link',
    );
  });

  testWidgets('library appends next page and refresh starts from page one', (
    tester,
  ) async {
    final service = FakeGameService();
    await tester.pumpWidget(
      MaterialApp(home: LibraryScreen(gameService: service)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Game 1'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Game 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Pokaż więcej'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Pokaż więcej'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Game 1'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Game 1'), findsOneWidget);
    expect(find.text('Game 2'), findsOneWidget);
    expect(find.text('Pokaż więcej'), findsNothing);
    tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show();
    await tester.pumpAndSettle();
    expect(service.requestedPages, [1, 2, 1]);
    expect(find.text('Game 2'), findsNothing);
  });

  testWidgets('failed next page preserves entries and can be retried', (
    tester,
  ) async {
    final service = FakeGameService()..failNextPage = true;
    await tester.pumpWidget(
      MaterialApp(home: LibraryScreen(gameService: service)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Pokaż więcej'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Pokaż więcej'));
    await tester.pumpAndSettle();
    expect(find.text('Game 1'), findsOneWidget);
    service.failNextPage = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pokaż więcej'));
    await tester.pumpAndSettle();
    expect(service.requestedPages, [1, 2, 2]);
    expect(find.text('Game 2'), findsOneWidget);
  });
}
