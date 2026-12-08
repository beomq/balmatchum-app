import 'package:balmatchum_app/features/first_meeting/domain/first_meeting.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/a11y_guidelines.dart';
import 'domain/authenticated_profile_test.dart' show Profiles;
import 'domain/first_meeting_test.dart' show MemoryStorage;
import 'goal_step_test.dart' show atGoal, show;

/// A signed-in account's first meeting walked to [step] the way its screen
/// walks it. Only the Dev local flow shows the login step.
Future<FirstMeetingController> walkedTo(FirstMeetingStep step) async {
  if (step == FirstMeetingStep.goal) return atGoal(server: Profiles());
  final c = FirstMeetingController(
    storage: MemoryStorage(),
    profileRepository: step == FirstMeetingStep.login ? null : Profiles(),
  );
  await c.initialize();
  switch (step) {
    case FirstMeetingStep.question || FirstMeetingStep.results:
      await c.chooseRecommendation();
      while (step == FirstMeetingStep.results &&
          c.state.step == FirstMeetingStep.question) {
        await c.answer(false);
      }
    case FirstMeetingStep.catalog ||
        FirstMeetingStep.confirm ||
        FirstMeetingStep.name:
      await c.chooseCatalog();
      if (step != FirstMeetingStep.catalog) await c.selectBreed('pug');
      if (step == FirstMeetingStep.name) await c.confirmCandidate();
    default:
      break;
  }
  expect(c.state.step, step);
  return c;
}

void main() {
  // The home after the meeting is checked with its product in home_a_test.
  for (final step in FirstMeetingStep.values) {
    if (step == FirstMeetingStep.home) continue;
    testWidgets('the ${step.name} step meets the accessibility guidelines', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final c = await walkedTo(step);
      addTearDown(c.dispose);
      await show(tester, c);
      // The Dev login step draws the provider buttons, Naver's included.
      await expectMeetsA11yGuidelines(
        tester,
        contrastExempt: step == FirstMeetingStep.login
            ? {naverLoginLabel}
            : const {},
      );
      handle.dispose();
    });
  }
}
