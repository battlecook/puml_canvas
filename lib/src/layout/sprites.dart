import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import '../text/svg_picture.dart';
import 'archimate_icons.dart';
import 'scene.dart';
import 'text_measurer.dart';

const _clear = Color(0x00000000);
const _tint = Color(0xFFFFFFB5);

/// Carries the sprites of a diagram to wherever its texts are laid out.
class SpriteMeasurer implements TextMeasurer {
  final TextMeasurer inner;
  final Map<String, Sprite> sprites;

  const SpriteMeasurer(this.inner, this.sprites);

  @override
  Size measure(String text, TextStyle style) => inner.measure(text, style);
}

/// The sprite called [name]: one of the diagram, or an ArchiMate symbol.
Sprite? findSprite(String? name, Map<String, Sprite> sprites) {
  if (name == null) return null;
  final own = sprites[name];
  if (own != null) return own;
  final built = name.startsWith('archimate/') ? name : null;
  return built != null && ArchimateIcon.of(built.substring(10)) != null
      ? Sprite(const [], icon: built)
      : null;
}

ArchimateIcon? _iconOf(Sprite sprite) => sprite.icon == null
    ? null
    : ArchimateIcon.of(sprite.icon!.replaceFirst('archimate/', ''));

final _pictures = Expando<SvgPicture>();

SvgPicture? _svgOf(Sprite sprite) => sprite.svg == null
    ? null
    : _pictures[sprite] ??=
        SvgPicture.parse(sprite.svg!) ?? const SvgPicture(Size.zero, []);

/// [color] as PlantUML paints it in [tint]: dark becomes the tint, light
/// becomes white.
Color _tinted(Color color, Color tint) {
  double linear(double v) =>
      v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  double gamma(double v) =>
      v <= 0.0031308 ? v * 12.92 : 1.055 * math.pow(v, 1 / 2.4) - 0.055;
  final light = math
      .pow(0.299 * color.r + 0.587 * color.g + 0.114 * color.b, 1.25)
      .toDouble();
  double mix(double from) =>
      gamma(light + (1 - light) * linear(from)).clamp(0, 1);
  return Color.from(
      alpha: color.a, red: mix(tint.r), green: mix(tint.g), blue: mix(tint.b));
}

void _drawSvg(List<SceneShape> out, SvgPicture picture, Offset topLeft,
    Path Function(Path) placed, Color color, double scale, Color? tint) {
  Color paint(Color c) => tint == null ? c : _tinted(c, tint);
  for (final shape in picture.shapes) {
    final fill = shape.fill == null ? color : paint(shape.fill!);
    if (shape.text case final text?) {
      final size = shape.fontSize * scale;
      out.add(SceneText(
        offset: topLeft + shape.at * scale - Offset(0, size * 0.93),
        text: text,
        textStyle: TextStyle(fontSize: size, color: fill),
      ));
      continue;
    }
    out.add(ScenePath(
      path: placed(shape.path),
      fill: shape.filled ? fill : _clear,
      stroke: shape.stroke == null ? _clear : paint(shape.stroke!),
      strokeWidth: shape.strokeWidth * scale,
    ));
  }
}

Size spriteSize(Sprite sprite) {
  if (_svgOf(sprite) case final picture?) return picture.size;
  final icon = _iconOf(sprite);
  if (icon != null) return Size.square(icon.size);
  if (sprite.rows.isEmpty) return Size.zero;
  return Size(sprite.rows.map((r) => r.length).reduce(math.max).toDouble(),
      sprite.rows.length.toDouble());
}

void drawSprite(
    List<SceneShape> out, Sprite sprite, Offset topLeft, Color color,
    [double scale = 1, Color? tint]) {
  final matrix = Float64List.fromList([
    for (final row in [
      [scale, 0.0, 0.0, 0.0],
      [0.0, scale, 0.0, 0.0],
      [0.0, 0.0, 1.0, 0.0],
      [topLeft.dx, topLeft.dy, 0.0, 1.0],
    ])
      ...row
  ]);
  Path placed(Path path) => path.transform(matrix);

  if (_svgOf(sprite) case final picture?) {
    _drawSvg(out, picture, topLeft, placed, color, scale, tint);
    return;
  }
  final icon = _iconOf(sprite);
  if (icon != null) {
    if (icon.tint case final tint?) {
      out.add(ScenePath(path: placed(tint), fill: _tint, stroke: _clear));
    }
    out
      ..add(ScenePath(
        path: placed(icon.outline),
        stroke: color,
        strokeWidth: scale,
        dash: icon.dash == null
            ? null
            : (icon.dash!.$1 * scale, icon.dash!.$2 * scale),
      ))
      ..add(ScenePath(path: placed(icon.area), fill: color, stroke: _clear));
    return;
  }
  final byLevel = <double, Path>{};
  for (final (y, row) in sprite.rows.indexed) {
    for (var x = 0; x < row.length;) {
      final level = row[x];
      final from = x;
      while (x < row.length && row[x] == level) {
        x++;
      }
      if (level <= 0) continue;
      (byLevel[level] ??= Path()).addRect(Rect.fromLTWH(
          from.toDouble(), y.toDouble(), (x - from).toDouble(), 1));
    }
  }
  byLevel.forEach((level, path) => out.add(ScenePath(
        path: placed(path),
        fill: color.withValues(alpha: color.a * level),
        stroke: _clear,
      )));
}

final _use = RegExp(r'<\$([\w/.-]+)(?:\*([\d.]+))?(?:[,{]([^>]*?)\}?)?>');
final _color = RegExp(r'color[=:]\s*(#?\w+)');
final _scale = RegExp(r'scale[=:]\s*([\d.]+)');

/// A line of text with sprites (`<$name>`, `<$name*2,color=red>`) in it, or
/// null when there are none.
Scene? lineWithSprites(String text, TextStyle style, TextMeasurer measurer) {
  if (!text.contains(r'<$')) return null;
  final sprites =
      measurer is SpriteMeasurer ? measurer.sprites : const <String, Sprite>{};
  final parts = <(Object, double, Color, Color?)>[];
  var at = 0;
  final ink = style.color ?? const Color(0xFF000000);
  for (final m in _use.allMatches(text)) {
    final sprite = findSprite(m[1], sprites);
    if (sprite == null) continue;
    final options = m[3] ?? '';
    final scale =
        double.tryParse(m[2] ?? _scale.firstMatch(options)?[1] ?? '') ?? 1;
    final tint =
        text_colors.tryParseColor(_color.firstMatch(options)?[1] ?? '');
    if (m.start > at) {
      parts.add((text.substring(at, m.start), 1, ink, null));
    }
    if (sprite.file case final file?) {
      final size = scale.clamp(0.05, 50) * (style.fontSize ?? 13) / 13;
      parts.add(('<img:$file{scale=$size}>', 1, ink, null));
      at = m.end;
      continue;
    }
    parts.add((
      sprite,
      scale.clamp(0.05, 50) * (style.fontSize ?? 13) / 13,
      tint ?? ink,
      tint,
    ));
    at = m.end;
  }
  if (parts.isEmpty) return null;
  if (at < text.length) {
    parts.add((text.substring(at), 1, ink, null));
  }

  // Blanks at the end of a part count.
  final dot = measurer.measure('.', style).width;
  final sizes = [
    for (final (part, scale, _, _) in parts)
      part is Sprite
          ? spriteSize(part) * scale
          : Size(measurer.measure('$part.', style).width - dot,
              measurer.measure('$part', style).height)
  ];
  final height = sizes.fold(0.0, (h, s) => math.max(h, s.height));
  final shapes = <SceneShape>[];
  var x = 0.0;
  for (final (i, (part, scale, color, tint)) in parts.indexed) {
    final origin = Offset(x, height - sizes[i].height);
    if (part is Sprite) {
      drawSprite(shapes, part, origin, color, scale, tint);
    } else {
      shapes.add(
          SceneText(offset: origin, text: part as String, textStyle: style));
    }
    x += sizes[i].width;
  }
  return Scene(size: Size(x, height), shapes: shapes, background: _clear);
}
