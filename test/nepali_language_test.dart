import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/l10n.dart';

import 'support/guest_test_support.dart';

void main() {
  test(
    'Nepali sentences place dynamic values without changing user content',
    () {
      const strings = AppStrings('ne-NP');
      expect(strings.get('Practice'), 'अभ्यास');
      expect(
        strings.format('QUESTION {current} OF {total}', {
          'current': 2,
          'total': 5,
        }),
        'प्रश्न 2 / 5',
      );
      expect(
        strings.format('Answer: {answer}', {'answer': '値段が高い {total}'}),
        'उत्तर: 値段が高い {total}',
      );
      expect(
        const AppStrings(
          'en',
        ).format('QUESTION {current} OF {total}', {'current': 2, 'total': 5}),
        'QUESTION 2 OF 5',
      );
    },
  );

  testWidgets(
    'Nepali can be chosen immediately and persists through onboarding',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = (await tester.runAsync(() => GuestFixture.create()))!;
      addTearDown(() => closeFixture(tester, fixture));
      await tester.pumpWidget(fixture.widget);
      await tester.pumpAndSettle();

      final picker = find.byKey(const ValueKey('onboarding-language'));
      expect(picker, findsOneWidget);
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('नेपाली').last);
      await tester.pumpAndSettle();

      expect(fixture.app.language, 'ne');
      expect(fixture.app.explanationLanguage, 'ne');
      expect(
        find.text('तपाईंको अर्को अध्याय\nयहीँ सुरु हुन्छ।'),
        findsOneWidget,
      );
      for (var step = 0; step < 3; step++) {
        await tapText(tester, fixture.app.t('Continue'));
      }
      expect(find.text('20 मिनेट'), findsOneWidget);
      await tapText(tester, fixture.app.t('Start learning'));
      await pumpUntil(
        tester,
        () => find.text('साना पाइला।\nसम्भावनाको संसार।').evaluate().isNotEmpty,
      );
      expect(fixture.app.onboarded, isTrue);
      expect(fixture.app.prefs.getString('language'), 'ne');
      expect(fixture.app.explanationLanguage, 'ne');
      expect(find.text('गृह'), findsWidgets);
      expect(find.text('अभ्यास'), findsWidgets);
      expect(tester.takeException(), isNull);

      // An explicitly selected explanation language remains independent of UI.
      await tester.runAsync(() => fixture.app.set('explanationLanguage', 'ja'));
      await tester.runAsync(() => fixture.app.set('language', 'en'));
      await tester.pumpAndSettle();
      expect(fixture.app.explanationLanguage, 'ja');
      expect(
        find.text('Small steps.\nA world of possibility.'),
        findsOneWidget,
      );
    },
  );
}
