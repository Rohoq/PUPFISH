import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pupfish_mobile/screens/friends_screen.dart';
import 'package:pupfish_mobile/screens/profile_screen.dart';
import 'package:pupfish_mobile/services/user_service.dart';
import 'package:pupfish_mobile/theme/app_theme.dart';
import 'package:pupfish_mobile/widgets/author_link.dart';

class FakeUsers extends UserService {
  Map<String, dynamic>? relationship;
  String username = 'player_seven';
  final libraryPages = <int>[];
  final searches = <String>[];
  final tabs = <String>[];
  bool accepted = false;

  Map<String, dynamic> page(
    List<Map<String, dynamic>> results, {
    bool more = false,
  }) => {
    'results': results,
    'next': more ? 'next' : null,
    'count': results.length,
  };

  @override
  Future<Map<String, dynamic>> getProfile({int? userId}) async => {
    'id': userId ?? 1,
    'username': username,
    'is_self': userId == null,
    'library_count': 2,
    'friends_count': 0,
    'friendship': relationship,
  };

  @override
  Future<Map<String, dynamic>> getLibrary(int userId, {int page = 1}) async {
    libraryPages.add(page);
    return this.page([
      {
        'id': page,
        'game': page,
        'game_name': page == 1 ? 'Hades' : 'Hollow Knight',
        'game_cover_url': null,
        'state': 'completed',
        'rating': 9,
      },
    ], more: page == 1);
  }

  @override
  Future<Map<String, dynamic>> updateUsername(String username) async {
    this.username = username;
    return getProfile();
  }

  @override
  Future<void> sendFriendRequest(int userId) async {
    relationship = {'status': 'pending', 'direction': 'outgoing'};
  }

  @override
  Future<void> acceptFriendRequest(int userId) async {
    accepted = true;
    relationship = {'status': 'accepted', 'direction': 'incoming'};
  }

  @override
  Future<void> removeFriendship(int userId) async {
    relationship = null;
  }

  @override
  Future<Map<String, dynamic>> getFriends({
    String tab = 'accepted',
    int page = 1,
  }) async {
    tabs.add(tab);
    return this.page(
      tab == 'incoming' && !accepted
          ? [
              {
                'user': {'id': 7, 'username': username},
                'status': 'pending',
                'direction': 'incoming',
              },
            ]
          : [],
    );
  }

  @override
  Future<Map<String, dynamic>> searchUsers(
    String search, {
    int page = 1,
  }) async {
    searches.add(search);
    return this.page([
      {'id': 7, 'username': username},
    ]);
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(430, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: screen));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'visitor sees paginated library and can send and cancel invitation',
    (tester) async {
      final service = FakeUsers();
      await show(tester, ProfileScreen(userId: 7, userService: service));
      expect(find.text('player_seven'), findsOneWidget);
      expect(find.text('Hades'), findsOneWidget);
      expect(find.text('★ 9/10'), findsOneWidget);
      expect(find.text('Zmień nazwę'), findsNothing);
      expect(find.text('Wyloguj się'), findsNothing);
      await tester.tap(find.text('Dodaj do znajomych'));
      await tester.pumpAndSettle();
      expect(find.text('Anuluj zaproszenie'), findsOneWidget);
      await tester.tap(find.text('Anuluj zaproszenie'));
      await tester.pumpAndSettle();
      expect(service.relationship, isNull);
      await tester.tap(find.text('Pokaż więcej gier'));
      await tester.pumpAndSettle();
      expect(service.libraryPages, [1, 2]);
      expect(find.text('Hades'), findsOneWidget);
      expect(find.text('Hollow Knight'), findsOneWidget);
      expect(find.text('Pokaż więcej gier'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'incoming invitation can be accepted and friendship removed from profile',
    (tester) async {
      final service = FakeUsers()
        ..relationship = {'status': 'pending', 'direction': 'incoming'};
      await show(tester, ProfileScreen(userId: 7, userService: service));
      await tester.tap(find.text('Akceptuj zaproszenie'));
      await tester.pumpAndSettle();
      expect(find.text('Jesteście znajomymi'), findsOneWidget);
      await tester.tap(find.text('Usuń ze znajomych'));
      await tester.pumpAndSettle();
      expect(find.text('Dodaj do znajomych'), findsOneWidget);
    },
  );

  testWidgets('own profile offers rename and displays updated name', (
    tester,
  ) async {
    final service = FakeUsers();
    await show(tester, ProfileScreen(userService: service));
    expect(find.text('Moja biblioteka'), findsOneWidget);
    await tester.tap(find.text('Zmień nazwę'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'new_player');
    await tester.tap(find.text('Zapisz'));
    await tester.pumpAndSettle();
    expect(find.text('new_player'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'friends search opens matching profile and received tab accepts invitation',
    (tester) async {
      final service = FakeUsers();
      await show(tester, FriendsScreen(userService: service));
      await tester.enterText(find.byType(TextField), 'player');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(service.searches, ['player']);
      await tester.tap(find.text('player_seven'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<ProfileScreen>(find.byType(ProfileScreen)).userId,
        7,
      );
      expect(find.text('Hades'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otrzymane'));
      await tester.pumpAndSettle();
      expect(service.tabs.last, 'incoming');
      await tester.tap(find.text('Akceptuj'));
      await tester.pumpAndSettle();
      expect(service.accepted, isTrue);
      expect(find.text('Brak zaproszeń'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('author link navigates using stable user id', (tester) async {
    await show(
      tester,
      const Scaffold(body: AuthorLink(userId: 7, username: 'author')),
    );
    await tester.tap(find.text('author'));
    await tester.pumpAndSettle();
    expect(tester.widget<ProfileScreen>(find.byType(ProfileScreen)).userId, 7);
    expect(tester.takeException(), isNull);
  });
}
