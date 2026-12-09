import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/a11y_guidelines.dart';
import '../first_meeting/domain/authenticated_profile_test.dart'
    show Profiles, view;
import 'account_deletion_screen_test.dart' show openDeletion;
import 'settings_screen_test.dart' show host, settings, signedIn;

void main() {
  testWidgets('settings meets the accessibility guidelines', (tester) async {
    final handle = tester.ensureSemantics();
    usePhoneViewport(tester, height: 1400);
    final c = await signedIn(Profiles()..current = view());
    addTearDown(c.dispose);
    await tester.pumpWidget(host(settings(c)));
    await tester.pumpAndSettle();
    await expectMeetsA11yGuidelines(tester);
    handle.dispose();
  });

  testWidgets(
    'account deletion and its failure meet the accessibility guidelines',
    (tester) async {
      final handle = tester.ensureSemantics();
      usePhoneViewport(tester);
      await openDeletion(tester, () async => throw Exception('offline'));
      await expectMeetsA11yGuidelines(tester);
      await tester.tap(find.byKey(const ValueKey('account_deletion_confirm')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('account_deletion_failed')),
        findsOneWidget,
      );
      await expectMeetsA11yGuidelines(tester);
      handle.dispose();
    },
  );
}
