import 'dart:convert';
import 'dart:io';

import 'package:balmatchum_client/balmatchum_client.dart';
import 'package:path_provider/path_provider.dart';
import 'package:serverpod_auth_core_flutter/serverpod_auth_core_flutter.dart';

import '../watch_sync/watch_bridge.dart';
import 'scoped_client.dart';

/// Serialized by the owning product controller. The pending payload is durable
/// before upload, so a lost reply replays the same generation and revision.
class StepUpload {
  StepUpload(
    this.client,
    this.accountId, {
    required this.pool,
    this.directory = getApplicationSupportDirectory,
  });
  final Client client;
  final String accountId;
  final ScopedClientPool pool;
  final Future<Directory> Function() directory;
  void Function() _checkAccount = () {};

  /// [knownDay] and [knownStreamGeneration] come from a snapshot the caller
  /// just read; they replace the `getDay` and first-registration `getWallet`
  /// round trips. Without them both are fetched as before.
  Future<DailyRecord?> submit(
    DailyStepsResult observation, {
    DailyRecord? knownDay,
    int? knownStreamGeneration,
  }) async {
    final authentication = client.auth.authInfo;
    void checkAccount() {
      if (!identical(authentication, client.auth.authInfo) ||
          authentication?.authUserId.toString() != accountId) {
        throw StateError('Step upload account changed');
      }
    }

    checkAccount();
    final header = await client.auth.authHeaderValue;
    checkAccount();
    if (header == null || header.isEmpty) {
      throw StateError('Step upload authentication missing');
    }
    // The pool may hand back a client another caller created, whose provider
    // never checks this account. Every request below therefore checks it first;
    // this provider only matters when this call creates the client.
    _checkAccount = checkAccount;
    return pool.run(
      header,
      (value) => _StepAuthHeader(value, () => _checkAccount()),
      (upload) async {
        try {
          return await _submit(
            observation,
            upload,
            checkAccount,
            knownDay,
            knownStreamGeneration,
          );
        } on ProductException catch (error) {
          // Another phone of this account took the stream over, or a restored
          // backup repeats its revisions. This phone is in use now, so it
          // takes over once; otherwise every later upload fails the same way.
          if (!{'staleGeneration', 'snapshotConflict'}.contains(error.code)) {
            rethrow;
          }
          return _submit(
            observation,
            upload,
            checkAccount,
            knownDay,
            null,
            takeOver: true,
          );
        }
      },
    );
  }

  Future<DailyRecord?> _submit(
    DailyStepsResult observation,
    Client upload,
    void Function() checkAccount,
    DailyRecord? knownDay,
    int? knownStreamGeneration, {
    bool takeOver = false,
  }) async {
    final resolvedDirectory = await directory();
    final file = File('${resolvedDirectory.path}/steps-$accountId.json');
    var state = <String, dynamic>{};
    if (await file.exists()) {
      state = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    }
    if (takeOver) {
      state
        ..remove('generation')
        ..remove('registration')
        ..remove('expectedGeneration');
    }
    Future<T> send<T>(Future<T> Function() call) {
      checkAccount();
      return call();
    }

    Future<void> persist() async {
      checkAccount();
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(jsonEncode(state), flush: true);
      await temp.rename(file.path);
    }

    if (state['generation'] == null) {
      if (state['registration'] == null) {
        state['registration'] = Uuid().v4();
        state['expectedGeneration'] =
            knownStreamGeneration ??
            (await send(() => upload.product.getWallet())).streamGeneration;
        await persist();
      }
      state['generation'] = await send(
        () => upload.product.registerStepStream(
          state['registration'] as String,
          state['expectedGeneration'] as int,
        ),
      );
      state['revision'] = 0;
      await persist();
    }
    if (state['pending'] != null) {
      var pending = DailyStepInput.fromJson(
        state['pending'] as Map<String, dynamic>,
      );
      var unsent = true;
      if (pending.streamGeneration != state['generation']) {
        // The other phone may have recorded more of that day meanwhile.
        final stored = await send(() => upload.product.getDay(pending.date));
        unsent = !stored.deleted && (stored.steps ?? -1) < pending.total!;
        if (unsent) {
          pending = pending.copyWith(
            streamGeneration: state['generation'] as int,
            revision: (state['revision'] as int) + 1,
          );
          state['revision'] = pending.revision;
          state['pending'] = pending.toJson();
          await persist();
        }
      }
      if (unsent) {
        try {
          await send(() => upload.product.submitSteps(pending));
        } on ProductException catch (error) {
          // Neither a deleted day nor one outside the server's dates is ever
          // taken; kept, it would stop every later day too.
          if (!{'dayDeleted', 'invalidSnapshot'}.contains(error.code)) rethrow;
        }
      }
      state.remove('pending');
      await persist();
    }
    // Missing HealthKit data must not replace a previously confirmed total.
    final steps = observation.dailySteps;
    if (observation.status != DailyStepsStatus.available || steps == null) {
      return null;
    }
    final date = steps['date']! as String;
    final currentDay = knownDay != null && knownDay.date == date
        ? knownDay
        : await send(() => upload.product.getDay(date));
    if (currentDay.deleted) return currentDay;
    final start = DateTime.parse('${date}T00:00:00Z')
        .subtract(const Duration(hours: 9));
    final input = DailyStepInput(
      date: date,
      streamGeneration: state['generation'] as int,
      revision: (state['revision'] as int) + 1,
      windowStart: start,
      windowEnd: start.add(const Duration(days: 1)),
      observedAt: DateTime.parse(steps['observedAt']! as String),
      total: steps['count']! as int,
      availability: 'confirmed',
    );
    state['revision'] = input.revision;
    state['pending'] = input.toJson();
    await persist();
    DailyRecord result;
    try {
      result = await send(() => upload.product.submitSteps(input));
    } on ProductException catch (error) {
      if (error.code != 'dayDeleted') rethrow;
      state.remove('pending');
      await persist();
      return send(() => upload.product.getDay(date));
    }
    state.remove('pending');
    await persist();
    return result;
  }
}

class _StepAuthHeader implements ClientAuthKeyProvider {
  _StepAuthHeader(this.header, this.checkAccount);
  final String header;
  final void Function() checkAccount;

  @override
  Future<String?> get authHeaderValue async {
    checkAccount();
    return header;
  }
}
