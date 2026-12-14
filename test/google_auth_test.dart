import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/firebase/account_profile.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/features/home/home_screen.dart';
import 'package:michi/features/profile/profile_screen.dart';

import 'support/guest_test_support.dart';

class _GoogleGateway extends FirebaseGateway {
  _GoogleGateway(super.repo);
  final response = Completer<bool>();
  int requests = 0;

  @override
  bool get configured => true;
  @override
  bool get googleSignInSupported => true;
  @override
  User? get user => null;

  @override
  Future<bool> signInWithGoogle() {
    requests++;
    return response.future;
  }
}

Future<(GuestFixture, _GoogleGateway)> _googleFixture() async {
  final guest = await GuestFixture.create(onboarded: true);
  final gateway = _GoogleGateway(guest.repo);
  final controller = AppController(guest.repo, gateway, guest.app.prefs);
  await controller.load();
  guest.app.dispose();
  return (GuestFixture(guest.repo, controller), gateway);
}

Future<void> _openAuth(WidgetTester tester, GuestFixture fixture) async {
  await tester.pumpWidget(fixture.widget);
  await tester.pumpAndSettle();
  GoRouter.of(tester.element(find.byType(HomeScreen))).push('/auth');
  await tester.pumpAndSettle();
}

void main() {
  test('profile names obey the cloud limit without splitting Unicode', () {
    expect(boundedProfileDisplayName(null), 'Learner');
    expect(boundedProfileDisplayName('  '), 'Learner');
    expect(boundedProfileDisplayName('  はるか  '), 'はるか');
    expect(boundedProfileDisplayName('A' * 120), 'A' * 80);
    final unicode = boundedProfileDisplayName('道🙂' * 60);
    expect(unicode.runes.length, 80);
    expect(unicode, '道🙂' * 40);
    expect(unicode.contains('\uFFFD'), isFalse);
  });

  test('new Google profile retains valid guest study choices only', () {
    final fields = initialGoogleProfileFields(
      displayName: '  Haruka  ',
      devicePreferences: {
        'exam': 'ssw',
        'level': 'N3',
        'language': 'ne',
        'goal': 45,
        'fieldId': 'food-service',
        'examDate': '2026-12-06T00:00:00.000',
        'analytics': false,
        'onboarded': true,
        'local_account_uid': 'previous-account',
        'notification_device_id': 'private-device',
        'cloud_cursor_previous_progress': 'private-cursor',
        'theme': 'Invalid theme',
        'romaji': 'true',
      },
    );
    expect(fields['displayName'], 'Haruka');
    expect(fields['settings'], {
      'exam': 'ssw',
      'level': 'N3',
      'language': 'ne',
      'goal': 45,
      'fieldId': 'food-service',
      'examDate': '2026-12-06T00:00:00.000',
      'analytics': false,
    });
    expect(fields.keys, unorderedEquals(['displayName', 'settings']));
  });

  testWidgets(
    'Google chooser bypasses empty email validation and cancel releases busy state',
    (tester) async {
      final (fixture, gateway) = (await tester.runAsync(_googleFixture))!;
      addTearDown(() => closeFixture(tester, fixture));
      await _openAuth(tester, fixture);

      await tester.tap(find.text('Sign in with Google'));
      await tester.pump();
      expect(gateway.requests, 1);
      expect(find.text('Enter a valid email address'), findsNothing);
      expect(find.text('Use at least 6 characters'), findsNothing);
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      // Even a repeated tap cannot start a second native account chooser.
      await tester.tap(find.byType(OutlinedButton));
      await tester.pump();
      expect(gateway.requests, 1);

      gateway.response.complete(false);
      await pumpUntil(
        tester,
        () =>
            tester
                .widget<OutlinedButton>(find.byType(OutlinedButton))
                .onPressed !=
            null,
      );
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(fixture.app.gateway.user, isNull);
      expect(find.text('Sign in with Google'), findsOneWidget);
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNotNull,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Google failure shows a safe message and makes sign-in usable again',
    (tester) async {
      final (fixture, gateway) = (await tester.runAsync(_googleFixture))!;
      addTearDown(() => closeFixture(tester, fixture));
      await _openAuth(tester, fixture);
      await tester.tap(find.text('Sign in with Google'));
      await tester.pump();
      gateway.response.completeError(
        const GoogleAccountSignInFailure(
          'Google could not confirm your account. Please try again.',
        ),
      );
      await pumpUntil(
        tester,
        () =>
            tester
                .widget<OutlinedButton>(find.byType(OutlinedButton))
                .onPressed !=
            null,
      );
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(
        find.text('Google could not confirm your account. Please try again.'),
        findsOneWidget,
      );
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNotNull,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('completed Google flow opens the profile screen', (tester) async {
    final (fixture, gateway) = (await tester.runAsync(_googleFixture))!;
    addTearDown(() => closeFixture(tester, fixture));
    await _openAuth(tester, fixture);
    await tester.tap(find.text('Sign in with Google'));
    await tester.pump();
    gateway.response.complete(true);
    await pumpUntil(
      tester,
      () => find.byType(ProfileScreen).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.byType(AuthScreen), findsNothing);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(gateway.requests, 1);
    expect(tester.takeException(), isNull);
  });
}
