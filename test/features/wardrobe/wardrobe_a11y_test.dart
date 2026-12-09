import 'package:balmatchum_app/features/first_meeting/meeting_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/a11y_guidelines.dart';
import 'wardrobe_screen_test.dart' show screen, settle, tapVisible;

void main() {
  testWidgets(
    'the wardrobe and its purchase question meet the accessibility guidelines',
    (tester) async {
      final handle = tester.ensureSemantics();
      usePhoneViewport(tester, height: 1600);
      // The app theme the router gives every screen.
      await tester.pumpWidget(screen(theme: meetingTheme()));
      await settle(tester);
      await expectMeetsA11yGuidelines(tester);
      await tapVisible(
        tester,
        find.byKey(const ValueKey('wardrobe_set_action_winter')),
      );
      expect(
        find.byKey(const ValueKey('wardrobe_purchase_title')),
        findsOneWidget,
      );
      await expectMeetsA11yGuidelines(tester);
      handle.dispose();
    },
  );
}
