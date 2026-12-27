import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../watch_sync/watch_bridge.dart';

/// A device observation is not a server reward confirmation.
class DailyStepsController extends ChangeNotifier {
  DailyStepsController({required this.readSteps});

  final Future<DailyStepsResult> Function() readSteps;
  DailyStepsResult? result;
  bool isLoading = false;
  bool _disposed = false;

  int? get count => result?.dailySteps?['count'] as int?;
  String? get date => result?.dailySteps?['date'] as String?;

  // Display only. Uploads and permission notices need the actual read result.
  ({String date, int count})? _lastRead;
  int? countFor(String today) =>
      _lastRead?.date == today ? _lastRead?.count : null;

  Future<void> refresh() async {
    if (isLoading || _disposed) return;
    isLoading = true;
    result = null;
    notifyListeners();
    DailyStepsResult next;
    try {
      next = await readSteps();
    } on MissingPluginException {
      next = const DailyStepsResult(
        DailyStepsStatus.capabilityUnavailable,
        null,
      );
    } on Exception {
      next = const DailyStepsResult(DailyStepsStatus.error, null);
    }
    if (_disposed) return;
    result = next;
    if (next.status == DailyStepsStatus.available) {
      _lastRead = switch ((date, count)) {
        (final String day, final int value) => (date: day, count: value),
        _ => null,
      };
    } else if (next.status == DailyStepsStatus.empty) {
      _lastRead = null;
    }
    isLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
