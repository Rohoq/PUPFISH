import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pupfish_mobile/screens/main_navigation_screen.dart';
import 'package:pupfish_mobile/screens/profile_screen.dart';

void main() {
  testWidgets('bottom navigation opens profile preview and returns home', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Profil już wkrótce'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      4,
    );
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Twoja kolekcja,\ntwoje zasady.'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
  });

  testWidgets(
    'home catalog shortcut switches tab and keeps bottom navigation',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: MainNavigationScreen()));
      await tester.tap(find.text('Odkrywaj gry'));
      await tester.pump();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        1,
      );
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(find.text('Profil już wkrótce'), findsOneWidget);
    },
  );
}
