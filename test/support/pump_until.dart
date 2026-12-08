import 'package:flutter_test/flutter_test.dart';

/// Pumps real image callbacks and frames until the expected UI is painted.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final elapsed = Stopwatch()..start();
  while (!done()) {
    if (elapsed.elapsed >= timeout) fail('Timed out waiting for rendered UI');
    await tester.runAsync(() => tester.pump());
  }
}
