import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/a11y_guidelines.dart';
import 'photo_editor_test.dart' show FakePhotoAdapter, photoFixture;
import 'photo_start_test.dart' show open, tapAndWait;

void main() {
  testWidgets('before a photo the screen meets the accessibility guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    usePhoneViewport(tester);
    await open(tester, FakePhotoAdapter());
    await expectMeetsA11yGuidelines(tester);
    handle.dispose();
  });

  testWidgets('editing a photo meets the accessibility guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    usePhoneViewport(tester);
    final adapter = FakePhotoAdapter();
    final state = await open(tester, adapter);
    adapter.next = await tester.runAsync(photoFixture);
    await tapAndWait(tester, state, 'photo_gallery');
    expect(find.byKey(const ValueKey('photo_save')), findsOneWidget);
    await expectMeetsA11yGuidelines(tester);
    handle.dispose();
  });
}
