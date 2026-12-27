import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/dependencies.dart';
import '../billing/billing_providers.dart';
import 'product_controller.dart';
import 'product_repository.dart';
import '../watch_sync/watch_bridge.dart';
import 'daily_steps_controller.dart';
import 'step_counting_start.dart';

final dailyStepsControllerProvider = Provider<DailyStepsController>((ref) {
  // Don't show a previous account's last count on the next account's home.
  ref.watch(authenticatedAccountProvider);
  return _deviceSteps(ref);
});

// The local home survives connecting its development user.
final devDailyStepsControllerProvider = Provider<DailyStepsController>(
  _deviceSteps,
);

DailyStepsController _deviceSteps(Ref ref) {
  final start = StepCountingStart.device();
  final bridge = WatchBridge();
  final controller = DailyStepsController(
    readSteps: () async => bridge.requestDailySteps(since: await start.read()),
  );
  ref.onDispose(controller.dispose);
  return controller;
}

final productControllerProvider = Provider<ProductController>((ref) {
  final controller = ProductController(
    ProductRepository(ref.watch(clientProvider)),
    ref.watch(devDailyStepsControllerProvider),
    ref.watch(watchSyncServiceProvider),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

final authenticatedProductControllerProvider = Provider<ProductController?>((
  ref,
) {
  final account = ref.watch(authenticatedAccountProvider);
  if (account == null) return null;
  final client = ref.watch(clientProvider);
  final billing = ref.watch(billingRepositoryProvider);
  final deleted = ref.watch(deletedAccountsProvider);
  final controller = ProductController(
    ProductRepository(
      client,
      accountId: account,
      billing: billing,
      pool: ref.watch(accountClientPoolProvider),
    ),
    ref.watch(dailyStepsControllerProvider),
    ref.watch(watchSyncServiceProvider),
    account: account,
    isCurrentAccount: () =>
        (billing?.isCurrent ?? false) && !deleted.contains(account),
    bootstrap: ref.watch(homeBootstrapProvider),
  );
  ref.onDispose(controller.dispose);
  return controller;
});
