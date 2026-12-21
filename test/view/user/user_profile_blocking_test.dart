import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lichess_mobile/src/model/common/id.dart';
import 'package:lichess_mobile/src/model/user/user.dart';
import 'package:lichess_mobile/src/network/http.dart';
import 'package:lichess_mobile/src/view/user/user_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../../model/auth/fake_auth_storage.dart';
import '../../network/fake_http_client_factory.dart';
import '../../test_helpers.dart';
import '../../test_provider_scope.dart';

const testUserId = UserId('target');
const testUserName = 'Target';
const testUser = LightUser(id: testUserId, name: testUserName);
const _viewerAccount = '{"id":"testuser","username":"testUser","kid":false}';

void main() {
  testWidgets('blocking hides contact actions until the user is explicitly unblocked', (
    tester,
  ) async {
    var blocking = false;
    final blockedProfile = Completer<http.Response>();
    Future<http.Response> respondToBlock({required bool blocked}) {
      blocking = blocked;
      return mockResponse('{"ok":true}', 200);
    }

    final app = await makeTestProviderScopeApp(
      tester,
      home: const UserScreen(user: testUser),
      authUser: fakeAuthUser,
      overrides: {
        httpClientFactoryProvider: httpClientFactoryProvider.overrideWith((ref) {
          return FakeHttpClientFactory(
            () => MockClient((request) {
              if (request.url.path == '/api/account') return mockResponse(_viewerAccount, 200);
              if (request.url.path == '/api/mobile/profile/$testUserId') {
                return blocking ? blockedProfile.future : mockResponse(profileWithBlocking(), 200);
              }
              if (request.url.path == '/api/rel/block/$testUserId') {
                return respondToBlock(blocked: true);
              }
              if (request.url.path == '/api/rel/unblock/$testUserId') {
                return respondToBlock(blocked: false);
              }
              return mockResponse('', 404);
            }),
          );
        }),
      },
    );

    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    final follow = find.text('Follow');
    final challenge = find.text('Challenge');
    final message = find.text('Message');
    final more = find.text('More');
    expect(follow, findsOneWidget);
    expect(challenge, findsOneWidget);
    expect(message, findsOneWidget);

    await tester.ensureVisible(more);
    await tester.tap(more.hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block').hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    for (final label in ['Follow', 'Challenge', 'Message']) {
      expect(tester.widget<InkWell>(find.widgetWithText(InkWell, label)).onTap, isNull);
    }

    blockedProfile.complete(http.Response(profileWithBlocking(blocking: true), 200));
    await tester.pumpAndSettle();
    expect(follow, findsNothing);
    expect(challenge, findsNothing);
    expect(message, findsNothing);
    expect(find.text('Watch'), findsOneWidget);

    final moreButton = find.widgetWithText(InkWell, 'More');
    await Scrollable.ensureVisible(tester.element(moreButton), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(moreButton.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Report $testUserName to moderators'), findsOneWidget);
    await tester.tap(find.text('Unblock').hitTestable());
    await tester.pumpAndSettle();
    expect(follow, findsOneWidget);
    expect(challenge, findsOneWidget);
    expect(message, findsOneWidget);
  }, variant: kPlatformVariant);
}

/// Lila can still return positive challenge and follow flags for a user the viewer blocks.
String profileWithBlocking({bool blocking = false}) {
  return jsonEncode({
    'profile': {
      'id': testUserId.value,
      'username': testUserName,
      'blocking': blocking,
      'canChallenge': true,
      'followable': true,
    },
    'recentGames': const <Object>[],
    'activity': const <Object>[],
  });
}
