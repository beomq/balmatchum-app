import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'colour_sheet.dart';
import 'wardrobe_art.dart';

/// Pen sizes of the companion outside home (guide 3.6): beside a result or a
/// record, under an open quiz question, and over an empty state.
abstract final class DogSpriteSize {
  static const companion = 72.0;
  static const hint = 96.0;
  static const emptyState = 140.0;
}

/// The companion's approved sprite, optionally wearing a [look].
///
/// Each cropped colour returns to its place on the base sprite's canvas,
/// with the same contain fit, centre alignment and no smoothing.
/// Until the next outfit is decoded,
/// keep the last complete one for this dog, or the plain sprite on first load.
class DogSprite extends StatelessWidget {
  const DogSprite({
    required this.asset,
    this.look,
    this.spriteKey,
    this.layerKey,
    super.key,
  });

  final String asset;
  final DogLook? look;
  final Key? spriteKey;
  final Key? layerKey;

  @override
  Widget build(BuildContext context) {
    final worn = look;
    if (worn == null || (worn.plain && worn.base == asset)) {
      return _image(asset, spriteKey);
    }
    return _LayeredSprite(
      key: ValueKey(worn.base),
      look: worn,
      spriteKey: spriteKey,
      layerKey: layerKey,
    );
  }
}

Image _image(String asset, Key? key) => Image.asset(
  asset,
  key: key,
  fit: BoxFit.contain,
  filterQuality: FilterQuality.none,
);

class _LayeredSprite extends StatefulWidget {
  const _LayeredSprite({
    required this.look,
    this.spriteKey,
    this.layerKey,
    super.key,
  });

  final DogLook look;
  final Key? spriteKey;
  final Key? layerKey;

  @override
  State<_LayeredSprite> createState() => _LayeredSpriteState();
}

class _LayeredSpriteState extends State<_LayeredSprite> {
  _Stack? stack;
  var _generation = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_resolve());
  }

  @override
  void didUpdateWidget(_LayeredSprite old) {
    super.didUpdateWidget(old);
    if (old.look.key != widget.look.key) unawaited(_resolve());
  }

  /// Each listener receives its own handle of the decoded picture (the
  /// stream clones it per listener), so this state owns it and must dispose
  /// it; the cache keeps its own handle.
  Future<ui.Image> _decode(String asset) {
    final done = Completer<ui.Image>();
    final stream = AssetImage(asset)
        .resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        if (done.isCompleted) {
          info.dispose();
        } else {
          done.complete(info.image);
        }
      },
      onError: (error, trace) {
        stream.removeListener(listener);
        if (!done.isCompleted) done.completeError(error, trace);
      },
    );
    stream.addListener(listener);
    return done.future;
  }

  Future<void> _resolve() async {
    final generation = ++_generation;
    final look = widget.look;
    final assets = [look.base, ...look.cuts, ...look.layers];
    List<ui.Image>? owned;
    try {
      final sheets = look.sheetColours.isEmpty
          ? const <String, ColourSheet>{}
          : await ColourSheet.load(DefaultAssetBundle.of(context));
      if (!mounted || generation != _generation) return;
      owned = await Future.wait(
        assets.map(_decode),
        eagerError: true,
        // Release both the pictures already decoded and any that arrive later.
        cleanUp: (image) => image.dispose(),
      );
      if (!mounted || generation != _generation) return;
      for (final (i, path) in assets.indexed) {
        final colour = look.sheetColours[path];
        if (colour == null) continue;
        final sheet = owned[i];
        owned[i] = sheets[path]!.restore(sheet, colour, owned.first);
        sheet.dispose();
      }
      _replace(
        _Stack(
          owned.first,
          owned.sublist(1, 1 + look.cuts.length),
          owned.sublist(1 + look.cuts.length),
        ),
      );
      owned = null; // Ownership moved to the stack.
    } on Object {
      if (mounted && generation == _generation) _replace(null);
    } finally {
      for (final image in owned ?? const <ui.Image>[]) {
        image.dispose();
      }
    }
  }

  void _replace(_Stack? next) {
    final previous = stack;
    setState(() => stack = next);
    previous?.dispose();
  }

  @override
  void dispose() {
    stack?.dispose();
    stack = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = stack;
    final base = _image(widget.look.base, widget.spriteKey);
    return Stack(
      // The base image sizes the stack exactly as the plain sprite would.
      fit: StackFit.passthrough,
      children: [
        Opacity(opacity: ready == null ? 1 : 0, child: base),
        if (ready != null)
          Positioned.fill(
            child: CustomPaint(
              key: widget.layerKey,
              painter: _StackPainter(ready),
            ),
          ),
      ],
    );
  }
}

class _Stack {
  _Stack(this.base, this.cuts, this.layers);
  final ui.Image base;
  final List<ui.Image> cuts;
  final List<ui.Image> layers;

  void dispose() {
    base.dispose();
    for (final image in [...cuts, ...layers]) {
      image.dispose();
    }
  }
}

class _StackPainter extends CustomPainter {
  _StackPainter(this.stack);
  final _Stack stack;

  @override
  void paint(Canvas canvas, Size size) {
    final source = Size(
      stack.base.width.toDouble(),
      stack.base.height.toDouble(),
    );
    final fitted = applyBoxFit(BoxFit.contain, source, size);
    final dest = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );
    final from = Offset.zero & source;
    final paint = Paint()..filterQuality = FilterQuality.none;
    canvas.saveLayer(dest, Paint());
    canvas.drawImageRect(stack.base, from, dest, paint);
    final erase = Paint()
      ..filterQuality = FilterQuality.none
      ..blendMode = BlendMode.dstOut;
    for (final cut in stack.cuts) {
      canvas.drawImageRect(cut, from, dest, erase);
    }
    for (final layer in stack.layers) {
      canvas.drawImageRect(layer, from, dest, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StackPainter old) => !identical(old.stack, stack);
}
