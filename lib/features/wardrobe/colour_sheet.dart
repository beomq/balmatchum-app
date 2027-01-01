import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// All colours of one item on one breed share a crop on the dog's canvas.
class ColourSheet {
  const ColourSheet(this.origin, this.colours);

  final ui.Offset origin;
  final List<String> colours;

  static const asset = 'assets/wardrobe/colours/index.json';

  static Future<Map<String, ColourSheet>> load(AssetBundle bundle) =>
      bundle.loadStructuredData(asset, (text) async {
        final index = jsonDecode(text) as Map<String, dynamic>;
        return index.map((path, data) {
          final x = data['x'] as int;
          final y = data['y'] as int;
          return MapEntry(
            path,
            ColourSheet(
              ui.Offset(x.toDouble(), y.toDouble()),
              List<String>.from(data['colours'] as List),
            ),
          );
        });
      });

  /// Restore integer pixels before the final contain fit. Scaling a cropped
  /// rectangle directly rounds its edges differently at fractional sizes.
  ui.Image restore(ui.Image image, String colour, ui.Image base) {
    final column = colours.indexOf(colour);
    if (column < 0 || image.width % colours.length != 0) {
      throw FormatException('Invalid wardrobe colour sheet: $colour');
    }
    final width = image.width / colours.length;
    final tile = ui.Rect.fromLTWH(
      column * width,
      0,
      width,
      image.height.toDouble(),
    );
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      image,
      tile,
      origin & tile.size,
      ui.Paint()..filterQuality = ui.FilterQuality.none,
    );
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(base.width, base.height);
    } finally {
      picture.dispose();
    }
  }
}
