import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Returns the bytes of the picture called [source] in a diagram, such as
/// `https://example.com/logo.png` or `logo.png`; null when there is none.
typedef ImageLoader = Future<Uint8List?> Function(String source);

final _tag = RegExp(r'<img([:= /][^>]*)>', caseSensitive: false);
final _spriteFile = RegExp(
    r'^\s*sprite\s+\$?[\w/-]+\s+(?!jar:)(\S+\.(?:png|jpe?g|gif|webp|bmp))\s*$',
    caseSensitive: false,
    multiLine: true);

/// Name and scale of a picture from the inside of an `<img...>` tag, without
/// the word `img`; null when it names nothing.
({String source, double scale})? readPictureTag(String rest) {
  final m = RegExp(
          r'^\s*[:= /]?\s*(?:src\s*[:=])?\s*(.*?)\s*(?:\{\s*scale\s*=\s*([\d.]+)\s*\})?\s*/?$',
          caseSensitive: false)
      .firstMatch(rest);
  var source = m?[1] ?? '';
  if (source.length > 1 &&
      (source.startsWith('"') && source.endsWith('"') ||
          source.startsWith("'") && source.endsWith("'"))) {
    source = source.substring(1, source.length - 1);
  }
  if (source.isEmpty) return null;
  final scale = double.tryParse(m![2] ?? '') ?? 1;
  return (source: source, scale: scale > 0 ? scale.clamp(0.01, 100) : 1);
}

/// The pictures of a diagram, decoded.
class PumlImages {
  final Map<String, ui.Image?> _images;

  const PumlImages(this._images);

  static const none = PumlImages({});

  /// Names of all pictures that a preprocessed [diagram] shows.
  static Set<String> sourcesIn(String diagram) => {
        for (final m in _tag.allMatches(diagram))
          if (readPictureTag(m[1]!) case final tag?) tag.source,
        for (final m in _spriteFile.allMatches(diagram)) m[1]!,
      };

  /// Fetches [sources] through [loader]. `data:` addresses need none.
  static Future<PumlImages> load(
      Iterable<String> sources, ImageLoader? loader) async {
    Future<MapEntry<String, ui.Image?>?> read(String source) async {
      try {
        final data = source.startsWith('data:')
            ? _dataOf(source)
            : loader == null
                ? null
                : await loader(source);
        if (data == null) {
          return loader == null && !source.startsWith('data:')
              ? null
              : MapEntry(source, null);
        }
        final codec = await ui.instantiateImageCodec(data);
        try {
          return MapEntry(source, (await codec.getNextFrame()).image);
        } finally {
          codec.dispose();
        }
      } catch (_) {
        // Whatever goes wrong, the diagram says so in place of the picture.
        return MapEntry(source, null);
      }
    }

    return PumlImages(
        Map.fromEntries((await Future.wait(sources.map(read))).nonNulls));
  }

  static Uint8List _dataOf(String source) {
    final comma = source.indexOf(',');
    final body = source.substring(comma + 1);
    return source.substring(0, comma).endsWith(';base64')
        ? base64Decode(base64.normalize(Uri.decodeComponent(body)))
        : Uri.decodeComponent(body).codeUnits.toBytes();
  }

  bool get isEmpty => _images.isEmpty;

  /// What stands for the picture [source] in a line of text.
  InlineSpan spanFor(String source, double scale) {
    final image = _images[source];
    if (image != null) return PictureSpan(image, scale);
    // Nobody tried to load it.
    if (!_images.containsKey(source)) return const TextSpan(text: '[img]');
    final name = source.startsWith('http') ? ': $source' : '';
    return TextSpan(
        text: '(Cannot decode$name)',
        style: const TextStyle(fontFamily: 'monospace'));
  }

  void dispose() {
    for (final image in _images.values) {
      image?.dispose();
    }
  }
}

extension on List<int> {
  Uint8List toBytes() => Uint8List.fromList(this);
}

/// A picture in a line of text, its lower edge on that of the line.
class PictureSpan extends WidgetSpan {
  final ui.Image image;
  final double scale;

  const PictureSpan(this.image, this.scale)
      : super(
            child: const SizedBox.shrink(),
            alignment: PlaceholderAlignment.bottom);

  Size get size => Size(image.width * scale, image.height * scale);
}

/// Lays out and paints text with [PictureSpan]s.
class MarkupPainter extends TextPainter {
  final _pictures = <PictureSpan>[];

  MarkupPainter({required InlineSpan super.text, super.textAlign})
      : super(textDirection: TextDirection.ltr) {
    text!.visitChildren((span) {
      if (span is PictureSpan) _pictures.add(span);
      return true;
    });
    if (_pictures.isEmpty) return;
    setPlaceholderDimensions([
      for (final p in _pictures)
        PlaceholderDimensions(size: p.size, alignment: p.alignment)
    ]);
  }

  @override
  void paint(Canvas canvas, Offset offset) {
    super.paint(canvas, offset);
    final boxes = inlinePlaceholderBoxes ?? const <TextBox>[];
    for (var i = 0; i < boxes.length && i < _pictures.length; i++) {
      final image = _pictures[i].image;
      canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          boxes[i].toRect().shift(offset),
          Paint()..filterQuality = FilterQuality.medium);
    }
  }
}
