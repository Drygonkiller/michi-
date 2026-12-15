import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/features/home/home_screen.dart';
import 'package:michi/features/profile/profile_screen.dart';

import 'support/guest_test_support.dart';

void main() {
  testWidgets(
    'bundled study Home lists every exam and Profile shows progress',
    (tester) async {
      final fixture = (await tester.runAsync(
        () => GuestFixture.create(onboarded: true, useBundledQuestions: true),
      ))!;
      addTearDown(() => closeFixture(tester, fixture));
      await tester.pumpWidget(fixture.widget);
      await tester.pumpAndSettle();

      final cards = find.byType(ExamCards);
      await tester.scrollUntilVisible(
        cards,
        240,
        scrollable: find.byType(Scrollable).first,
      );
      for (final label in [
        'JLPT',
        'N5',
        'N4',
        'N3',
        'N2',
        'N1',
        'JPT',
        'JFT-Basic',
        'SSW',
      ]) {
        expect(
          find.descendant(of: cards, matching: find.text(label)),
          findsOneWidget,
        );
      }

      final navigation = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );
      expect(
        navigation.destinations.cast<NavigationDestination>().map(
          (tab) => tab.label,
        ),
        ['Home', 'Profile'],
      );
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('Level 1'), findsOneWidget);
      expect(find.text('0 total XP · 200 to the next level'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Your effort, in numbers'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Questions answered'), findsOneWidget);
      expect(find.text('Practice accuracy'), findsOneWidget);
      expect(find.text('Recorded study time'), findsOneWidget);
      expect(find.text('Meaningful study streak'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
