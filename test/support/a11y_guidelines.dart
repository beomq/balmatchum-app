import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Naver login button's label. Naver's button guide fixes the button's
/// colours (#03A94D fill, #FFFFFF label: "지정 컬러는 변경할 수 없으며"), so the
/// label stays near 3:1 by the provider's rule, not the app's
/// (https://developers.naver.com/docs/login/bi/bi.md). Only the contrast
/// check skips it; its tap target and label are still checked.
const naverLoginLabel = '네이버 로그인';

/// An ordinary iPhone (390 x 844 pt @3 with its notch and home indicator
/// insets). A taller [height] lays a long page out on one screen, so the
/// guidelines see all of it: they skip what is scrolled away.
void usePhoneViewport(WidgetTester tester, {double height = 844}) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = Size(390, height) * 3;
  tester.view.padding = const FakeViewPadding(top: 177, bottom: 102);
  addTearDown(tester.view.reset);
}

/// Checks the current frame against Flutter's official accessibility
/// guidelines: a label on every tap target, 48x48 (Android) and 44x44 (iOS)
/// tap targets, and WCAG AA text contrast. The test holds
/// `tester.ensureSemantics()` from before the screen is pumped.
/// https://api.flutter.dev/flutter/flutter_test/AccessibilityGuideline-class.html
///
/// [contrastExempt] takes text labels out of the contrast check only; each
/// one says why it cannot meet it.
Future<void> expectMeetsA11yGuidelines(
  WidgetTester tester, {
  Set<String> contrastExempt = const {},
}) async {
  for (final guideline in [
    labeledTapTargetGuideline,
    androidTapTargetGuideline,
    iOSTapTargetGuideline,
    if (contrastExempt.isEmpty)
      textContrastGuideline
    else
      _TextContrastExcept(contrastExempt),
  ]) {
    await expectLater(tester, meetsGuideline(guideline));
  }
}

/// [textContrastGuideline] without the text nodes labelled [labels].
class _TextContrastExcept extends MinimumTextContrastGuideline {
  const _TextContrastExcept(this.labels);

  final Set<String> labels;

  @override
  bool shouldSkipNode(SemanticsData data) =>
      labels.contains(data.label) || super.shouldSkipNode(data);
}
