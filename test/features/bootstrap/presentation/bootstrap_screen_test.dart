import 'dart:async';

import 'package:balmatchum_app/app/dependencies.dart';
import 'package:balmatchum_app/app/duo_rail.dart';
import 'package:balmatchum_app/app/router.dart';
import 'package:balmatchum_app/features/bootstrap/presentation/bootstrap_screen.dart';
import 'package:balmatchum_app/main.dart';
import 'package:balmatchum_client/balmatchum_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/a11y_guidelines.dart';
import '../../../support/duo_viewports.dart';

void main() {
  testWidgets('request only starts on tap and disables duplicate requests', (
    tester,
  ) async {
    final response = Completer<Greeting>();
    final names = <String>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          greetingCheckProvider.overrideWithValue((name) {
            names.add(name);
            return response.future;
          }),
        ],
        child: const AppBootstrap(),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(AppBootstrap)))
        .read(routerProvider)
        .go('/greeting');
    await tester.pumpAndSettle();
    expect(names, isEmpty);

    final button = find.byKey(const ValueKey('bootstrap_check_connection'));
    await tester.tap(button);
    await tester.pump();
    expect(names, ['Balmatchum']);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.tap(button);
    expect(names, hasLength(1));

    response.complete(
      Greeting(
        message: 'server response',
        author: 'Serverpod',
        timestamp: DateTime.utc(2026),
      ),
    );
    await tester.pumpAndSettle();
    final result = tester.widget<Text>(
      find.byKey(const ValueKey('bootstrap_connection_success')),
    );
    expect(result.data, 'server response');
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });

  testWidgets('failure is visible and a new explicit tap can retry', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          greetingCheckProvider.overrideWithValue((name) async {
            calls++;
            if (calls == 1) throw Exception('offline');
            return Greeting(
              message: name,
              author: 'test',
              timestamp: DateTime.utc(2026),
            );
          }),
        ],
        child: const AppBootstrap(),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(AppBootstrap)))
        .read(routerProvider)
        .go('/greeting');
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('bootstrap_check_connection'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('bootstrap_connection_error')),
      findsOneWidget,
    );
    expect(calls, 1);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(
      find.byKey(const ValueKey('bootstrap_connection_error')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('bootstrap_connection_success')),
      findsOneWidget,
    );
  });

  testWidgets('missing server configuration disables check', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [greetingCheckProvider.overrideWithValue(null)],
        child: const AppBootstrap(),
      ),
    );
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(AppBootstrap)))
        .read(routerProvider)
        .go('/greeting');
    await tester.pumpAndSettle();
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('bootstrap_check_connection')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets(
    'in-flight completion after removal does not update disposed UI',
    (tester) async {
      final response = Completer<Greeting>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            greetingCheckProvider.overrideWithValue((_) => response.future),
          ],
          child: const AppBootstrap(),
        ),
      );
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(AppBootstrap)))
          .read(routerProvider)
          .go('/greeting');
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('bootstrap_check_connection')),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      response.completeError(Exception('disconnected'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  for (final MapEntry(key: viewport, value: rail) in duoRailColumns.entries) {
    testWidgets('Duo $viewport paints an empty side rail', (tester) async {
      // Given a Duo panel whose side column carries the rail.
      useDuoViewport(tester, viewport);
      // When the bootstrap screen is shown.
      await tester.pumpWidget(
        duoHost(const BootstrapScreen(checkGreeting: null)),
      );
      await tester.pumpAndSettle();
      // Then the side column is painted with no rail button, beside the check.
      expectEmptyDuoRail(tester, viewport);
      final check = find.byKey(const ValueKey('bootstrap_check_connection'));
      expect(check.hitTestable(), findsOneWidget);
      expect(tester.getRect(check).right, lessThanOrEqualTo(rail.column.left));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('normal iPhone bootstrap has no side rail', (tester) async {
    // Given an ordinary iPhone safe area.
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.padding = const FakeViewPadding(top: 177, bottom: 102);
    addTearDown(tester.view.reset);
    // When the bootstrap screen is shown.
    await tester.pumpWidget(
      duoHost(const BootstrapScreen(checkGreeting: null)),
    );
    await tester.pumpAndSettle();
    // Then no rail or side column is drawn.
    expect(find.byType(DuoRail), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the check and both its results meet the accessibility guidelines',
    (tester) async {
      final handle = tester.ensureSemantics();
      usePhoneViewport(tester);
      // Given a check that fails once, then answers.
      var calls = 0;
      await tester.pumpWidget(
        duoHost(
          BootstrapScreen(
            checkGreeting: (name) async {
              if (++calls == 1) throw Exception('offline');
              return Greeting(
                message: name,
                author: 'test',
                timestamp: DateTime.utc(2026),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await expectMeetsA11yGuidelines(tester);
      // When it is run twice, then the failure and the answer each meet them.
      for (final shown in [
        'bootstrap_connection_error',
        'bootstrap_connection_success',
      ]) {
        await tester.tap(
          find.byKey(const ValueKey('bootstrap_check_connection')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey(shown)), findsOneWidget);
        await expectMeetsA11yGuidelines(tester);
      }
      handle.dispose();
    },
  );
}
