import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pupfish_mobile/config/api_config.dart';
import 'package:pupfish_mobile/widgets/game_cover.dart';

void main() {
  testWidgets('saved cover is used instead of thumbnail endpoint', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: GameCover(gameId: 42, url: 'https://example.invalid/cover.jpg'),
      ),
    );
    await tester.pumpAndSettle();
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(image.imageUrl, 'https://example.invalid/cover.jpg');
  });

  for (final url in [null, '', '   ']) {
    testWidgets('missing cover ($url) uses game thumbnail endpoint', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(home: GameCover(gameId: 42, url: url)),
      );
      await tester.pumpAndSettle();
      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.imageUrl, '${ApiConfig.baseUrl}/games/42/thumbnail/');
    });
  }

  testWidgets('no url or id shows placeholder without image request', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: GameCover()));
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.videogame_asset_rounded), findsOneWidget);
  });

  testWidgets('failed thumbnail request shows placeholder', (tester) async {
    // Flutter tests return HTTP 400 for image requests by default.
    await tester.pumpWidget(const MaterialApp(home: GameCover(gameId: 42)));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.videogame_asset_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
