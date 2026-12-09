import 'package:flutter_test/flutter_test.dart';

import '../../support/a11y_guidelines.dart';
import 'record_day_test.dart' show detail;
import 'records_calendar_test.dart' show calendar, summary;
import 'records_screen_test.dart' show day, host;

void main() {
  testWidgets('the calendar meets the accessibility guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    usePhoneViewport(tester, height: 1200);
    await tester.pumpWidget(host(calendar(loadSummary: () async => summary)));
    await tester.pumpAndSettle();
    await expectMeetsA11yGuidelines(tester);
    handle.dispose();
  });

  for (final (name, value, isToday) in [
    ('today', day(steps: 6840), true),
    ('a past day with points to claim', day(), false),
  ]) {
    testWidgets('$name in detail meets the accessibility guidelines', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      usePhoneViewport(tester, height: 1200);
      await tester.pumpWidget(
        host(detail(value, isToday: isToday, goal: 8000)),
      );
      await tester.pumpAndSettle();
      await expectMeetsA11yGuidelines(tester);
      handle.dispose();
    });
  }
}
