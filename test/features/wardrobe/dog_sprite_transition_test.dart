import 'dart:async';
import 'dart:ui' as ui;

import 'package:balmatchum_app/features/wardrobe/dog_sprite.dart';
import 'package:balmatchum_app/features/wardrobe/wardrobe_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

// Resolve under the same asset key as DogSprite, but let the test decide
// exactly when each picture arrives, independently of the file codec.
class _Picture extends AssetImage {
  _Picture(super.assetName);

  final result = Completer<ImageInfo>();

  @override
  ImageStreamCompleter loadImage(
    AssetBundleImageKey key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(result.future);

  void show(Color colour, {double left = 0, double width = 2}) {
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
        .drawRect(Rect.fromLTWH(left, 0, width, 1), Paint()..color = colour);
    final picture = recorder.endRecording();
    result.complete(ImageInfo(image: picture.toImageSync(2, 1)));
    picture.dispose();
  }
}

const red = Color(0xffff0000);
const green = Color(0xff00ff00);
const blue = Color(0xff0000ff);
const white = Color(0xffffffff);
const initial = DogLook(base: 'dog', layers: ['coat']);
const next = DogLook(base: 'dog', layers: ['hat']);

Future<_Picture> _hold(WidgetTester tester, String name) async {
  final provider = _Picture(name);
  final key = await tester.runAsync(
    () => provider.obtainKey(ImageConfiguration.empty),
  );
  imageCache.evict(key!);
  provider.resolve(ImageConfiguration.empty);
  return provider;
}

Future<void> wear(WidgetTester tester, DogLook look) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          child: SizedBox(
            width: 2,
            height: 1,
            child: DogSprite(asset: look.base, look: look),
          ),
        ),
      ),
    ),
  );
}

Future<void> expectPixels(WidgetTester tester, Color left, Color right) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byType(RepaintBoundary).last,
  );
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    } finally {
      image.dispose();
    }
  });
  expect(bytes!.buffer.asUint8List(), [
    for (final pixel in [left, right])
      for (final shift in [16, 8, 0, 24]) (pixel.toARGB32() >> shift) & 255,
  ]);
}

// Deliver the completed futures before asking for the next frame.
Future<void> frame(WidgetTester tester) async {
  await tester.idle();
  await tester.pump();
}

Future<void> start(WidgetTester tester) async {
  (await _hold(tester, 'dog')).show(white);
  (await _hold(tester, 'coat')).show(red);
  await wear(tester, initial);
  await frame(tester);
  await expectPixels(tester, red, red);
}

void main() {
  testWidgets('keeps the whole outfit until the last mask and layer arrive', (
    tester,
  ) async {
    await start(tester);
    final hat = await _hold(tester, 'hat');
    final feet = await _hold(tester, 'feet');
    final cut = await _hold(tester, 'cut');
    await wear(
      tester,
      const DogLook(base: 'dog', cuts: ['cut'], layers: ['feet', 'hat']),
    );
    await expectPixels(tester, red, red);
    hat.show(blue, left: 1, width: 1);
    await frame(tester);
    await expectPixels(tester, red, red);
    cut.show(white);
    await frame(tester);
    await expectPixels(tester, red, red);
    feet.show(green, width: 1);
    await frame(tester);
    await expectPixels(tester, green, blue);
  });

  testWidgets('late success and failure cannot replace the last selection', (
    tester,
  ) async {
    await start(tester);
    final late = await _hold(tester, 'hat');
    final broken = await _hold(tester, 'missing');
    final last = await _hold(tester, 'boots');
    await wear(tester, next);
    await wear(tester, const DogLook(base: 'dog', layers: ['missing']));
    await wear(tester, const DogLook(base: 'dog', layers: ['boots']));
    last.show(blue);
    await frame(tester);
    await expectPixels(tester, blue, blue);
    late.show(green);
    await frame(tester);
    await expectPixels(tester, blue, blue);
    broken.result.completeError(StateError('missing'));
    await frame(tester);
    await expectPixels(tester, blue, blue);
  });

  testWidgets(
    'a broken layer falls back to the dog and the next outfit works',
    (tester) async {
      await start(tester);
      final broken = await _hold(tester, 'hat');
      final pending = await _hold(tester, 'feet');
      await wear(tester, const DogLook(base: 'dog', layers: ['feet', 'hat']));
      broken.result.completeError(StateError('missing'));
      await frame(tester);
      await expectPixels(tester, white, white);
      await wear(tester, initial);
      await frame(tester);
      await expectPixels(tester, red, red);
      pending.show(green);
      await frame(tester);
      await expectPixels(tester, red, red);
    },
  );

  testWidgets('another breed and taking clothes off discard pending outfits', (
    tester,
  ) async {
    await start(tester);
    (await _hold(tester, 'other')).show(blue);
    final pending = await _hold(tester, 'hat');
    await wear(tester, const DogLook(base: 'other', layers: ['hat']));
    await frame(tester);
    await expectPixels(tester, blue, blue);
    await wear(tester, const DogLook(base: 'dog'));
    pending.show(green);
    await frame(tester);
    await expectPixels(tester, white, white);
  });
}
