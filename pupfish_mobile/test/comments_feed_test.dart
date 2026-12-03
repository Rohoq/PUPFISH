import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pupfish_mobile/widgets/comments_feed.dart';
import 'package:pupfish_mobile/services/api_error.dart';

Map<String, dynamic> pageData(int page) => {
  'count': 40,
  'next': page == 1 ? 'page=2' : null,
  'results': List.generate(
    20,
    (index) => {
      'id': (page - 1) * 20 + index,
      'username': 'player',
      'comment': 'Comment ${(page - 1) * 20 + index}',
      'created_at': '2026-12-03T10:00:00Z',
    },
  ),
};

void main() {
  testWidgets(
    'deletion refetches the prefix before continuing numbered pages',
    (tester) async {
      final key = GlobalKey<CommentsFeedState>();
      var loads = 0;
      var deleted = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                CommentsFeed(
                  key: key,
                  loadPage: (page, _) async {
                    loads++;
                    return {
                      'count': deleted ? 39 : 40,
                      'next': 'page=2',
                      'results': List.generate(
                        20,
                        (index) => {
                          'id': index + (deleted ? 1 : 0),
                          'comment': 'Comment ${index + (deleted ? 1 : 0)}',
                          'username': 'player',
                        },
                      ),
                    };
                  },
                  onDelete: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Comment 0'), findsOneWidget);
      deleted = true;
      key.currentState!.remove(0);
      await tester.pumpAndSettle();
      expect(loads, 2);
      expect(find.text('Comment 0'), findsNothing);
      expect(find.text('Comment 1'), findsOneWidget);
    },
  );

  testWidgets(
    'comments fetch next page on scroll and preserve first page on retry',
    (tester) async {
      final calls = <int>[];
      var fail = true;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                CommentsFeed(
                  loadPage: (page, _) async {
                    calls.add(page);
                    if (page == 2 && fail) throw const ApiException('Offline');
                    return pageData(page);
                  },
                  onDelete: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, [1]);
      await tester.scrollUntilVisible(
        find.text('Spróbuj ponownie'),
        400,
        scrollable: find.byType(Scrollable),
      );
      await tester.pumpAndSettle();
      expect(calls, [1, 2]);
      fail = false;
      await tester.tap(find.text('Spróbuj ponownie'));
      await tester.pumpAndSettle();
      expect(calls, [1, 2, 2]);
      await tester.scrollUntilVisible(
        find.text('Comment 39'),
        400,
        scrollable: find.byType(Scrollable),
      );
      expect(calls, [1, 2, 2]);
    },
  );

  testWidgets('disposing the list cancels the in-flight page', (tester) async {
    CancelToken? requestedToken;
    final pending = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              CommentsFeed(
                loadPage: (_, token) {
                  requestedToken = token;
                  return pending.future;
                },
                onDelete: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(requestedToken, isNotNull);
    await tester.pumpWidget(const SizedBox());
    expect(requestedToken!.isCancelled, true);
    pending.complete(pageData(1));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
