import 'package:balmatchum_app/features/ads/ads_controller.dart';
import 'package:balmatchum_app/features/ads/ads_sheet.dart';
import 'package:balmatchum_app/features/first_meeting/meeting_theme.dart';
import 'package:balmatchum_app/features/records/product_page.dart'
    show PixelIcon;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/a11y_guidelines.dart';
import 'ads_fakes.dart';

void main() {
  testWidgets('the close button is the pixel X', (tester) async {
    final controller = AdsController(
      server: FakeAdsServer([]),
      sdk: FakeAdsSdk([]),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdsSheet(
            controller: controller,
            purpose: 'dailyReward',
            targetDate: '2026-10-19',
            targetRevision: 2,
          ),
        ),
      ),
    );
    expect(
      tester
          .widget<PixelIcon>(
            find.descendant(
              of: find.byKey(const ValueKey('ads_close')),
              matching: find.byType(PixelIcon),
            ),
          )
          .name,
      'close-x',
    );
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('a failed check names the check button only while it shows', (
    tester,
  ) async {
    final controller = AdsController(
      server: FakeAdsServer([]),
      sdk: FakeAdsSdk([]),
    )..status = AdsStatus.failed;
    addTearDown(controller.dispose);
    for (final intent in [adIntent(), null]) {
      controller.intent = intent;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AdsSheet(
              key: ValueKey(intent),
              controller: controller,
              purpose: 'dailyReward',
              targetDate: '2026-10-19',
              targetRevision: 2,
            ),
          ),
        ),
      );
      final shown = intent == null ? findsNothing : findsOneWidget;
      expect(find.byKey(const ValueKey('ads_refresh')), shown);
      expect(find.textContaining('시청 확인하기를 눌러'), shown);
      expect(find.byKey(const ValueKey('ads_retry')), findsOneWidget);
    }
  });

  for (final width in [390.0, 1440.0]) {
    for (final brightness in Brightness.values) {
      testWidgets('sheet fits $width $brightness with large text', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final controller = AdsController(
          server: FakeAdsServer([]),
          sdk: FakeAdsSdk([]),
        );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 844),
                  textScaler: const TextScaler.linear(2),
                ),
                child: AdsSheet(
                  controller: controller,
                  purpose: 'dailyReward',
                  targetDate: '2026-10-19',
                  targetRevision: 2,
                ),
              ),
            ),
          ),
        );
        for (final status in AdsStatus.values) {
          controller.status = status;
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: Scaffold(
                body: MediaQuery(
                  data: MediaQueryData(
                    size: Size(width, 844),
                    textScaler: const TextScaler.linear(2),
                  ),
                  child: AdsSheet(
                    key: ValueKey(status),
                    controller: controller,
                    purpose: 'dailyReward',
                    targetDate: '2026-10-19',
                    targetRevision: 2,
                  ),
                ),
              ),
            ),
          );
          expect(
            find.byKey(ValueKey('ads_status_${status.name}')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      });
    }
  }

  testWidgets('every sheet status meets the accessibility guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    usePhoneViewport(tester);
    // The privacy options link shows too, as it does where consent applies.
    final controller = AdsController(
      server: FakeAdsServer([]),
      sdk: FakeAdsSdk([])..privacyOptionsRequired = true,
    );
    addTearDown(controller.dispose);
    for (final status in AdsStatus.values) {
      controller.status = status;
      await tester.pumpWidget(
        MaterialApp(
          theme: meetingTheme(),
          home: Scaffold(
            body: AdsSheet(
              key: ValueKey(status),
              controller: controller,
              purpose: 'dailyReward',
              targetDate: '2026-10-19',
              targetRevision: 2,
            ),
          ),
        ),
      );
      expect(find.byKey(ValueKey('ads_status_${status.name}')), findsOneWidget);
      await expectMeetsA11yGuidelines(tester);
    }
    handle.dispose();
  });
}
