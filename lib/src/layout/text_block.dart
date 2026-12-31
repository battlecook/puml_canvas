import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'decoration_wrapper.dart';
import 'embedded_diagram.dart';
import 'scene.dart';
import 'text_measurer.dart';

const textBlockInk = Color(0xFF181818);
const _clear = Color(0x00000000);

typedef TextLine = ({
  String text,
  TextStyle style,
  Size size,

  /// Marker of a separator line.
  String? rule,

  /// A `{{ ... }}` diagram in place of text.
  Scene? scene,

  /// Item of a list: space for the marker, and the marker itself: `*` is a
  /// dot, `**` and more a square, anything else is text.
  double indent,
  int level,
  String? marker,
});

/// Text with optional separator lines, laid out line by line.
class TextBlock {
  final List<TextLine> lines;
  final Size size;

  TextBlock.raw(this.lines, this.size);

  /// One line without separators, headings and lists.
  factory TextBlock.plain(String text, TextStyle style, TextMeasurer measurer) {
    final size = measurer.measure(text.isEmpty ? ' ' : text, style);
    return TextBlock.raw([
      (
        text: text,
        style: style,
        size: size,
        rule: null,
        scene: null,
        indent: 0,
        level: 0,
        marker: null
      )
    ], size);
  }

  static final _heading = RegExp(r'^(={1,4})(?!=)\s*(\S.*)$');
  static final _item = RegExp(r'^\s*(\*+|#+)\s+(\S.*)$');
  static final _rule = RegExp(r'^(--|==|\.\.|__)(.*?)(?:\1)?$');

  factory TextBlock(Iterable<(String, TextStyle)> rows, TextMeasurer measurer) {
    final lines = <TextLine>[];
    final counts = <int>[]; // of numbered lists, by level
    for (final (text, style) in rows) {
      for (final part in splitEmbedded(text, measurer)) {
        if (part case Scene()) {
          lines.add((
            text: '',
            style: style,
            size: part.size,
            rule: null,
            scene: part,
            indent: 0,
            level: 0,
            marker: null
          ));
          continue;
        }
        for (final line in (part as String).split('\n')) {
          final m = _rule.firstMatch(line.trim());
          final isRule = m != null &&
              m[2] != '.' &&
              (m[1] != '==' || m[2]!.isEmpty || line.trim().endsWith('=='));
          if (isRule) {
            final title = m[2]!.replaceAll(RegExp(r'^[-=._]+$'), '').trim();
            final size = title.isEmpty
                ? const Size(0, 8)
                : measurer.measure(title, style);
            lines.add((
              text: title,
              style: style,
              size: size,
              rule: m[1],
              scene: null,
              indent: 0,
              level: 0,
              marker: null
            ));
          } else {
            var shown = line;
            var font = style;
            var indent = 0.0;
            String? marker;
            final heading = _heading.firstMatch(line);
            final item = _item.firstMatch(line);
            if (heading != null) {
              shown = heading[2]!;
              font = _headingFont(style, heading[1]!.length);
            } else if (item != null) {
              final level = item[1]!.length;
              shown = item[2]!;
              if (line.trimLeft().startsWith('*')) {
                marker = item[1];
                indent = 4 + 8.0 * level;
              } else {
                counts.length = math.min(counts.length, level);
                while (counts.length < level) {
                  counts.add(0);
                }
                marker = '${++counts[level - 1]}. ';
                indent = measurer.measure('1. x', style).width -
                    measurer.measure('x', style).width;
                indent *= level;
              }
            }
            final text = measurer.measure(shown.isEmpty ? ' ' : shown, font);
            lines.add((
              text: shown,
              style: font,
              size: Size(text.width + indent, text.height),
              rule: null,
              scene: null,
              indent: indent,
              level: item?[1]!.length ?? 0,
              marker: marker
            ));
          }
        }
      }
    }
    return TextBlock.raw(
        lines,
        Size(lines.fold(0, (w, l) => math.max(w, l.size.width)),
            lines.fold(0, (h, l) => h + l.size.height)));
  }

  /// Draws at [origin]; rules run over [span] when given. [align] is the share
  /// of the free space that goes before a line.
  void paint(List<SceneShape> out, Offset origin,
      {bool centered = false,
      double? align,
      (double, double)? span,
      Color ink = textBlockInk}) {
    var y = origin.dy;
    final (left, right) = span ?? (origin.dx, origin.dx + size.width);
    for (final l in lines) {
      final share = l.rule != null ? 0.5 : align ?? (centered ? 0.5 : 0);
      final x = origin.dx + (size.width - l.size.width) * share;
      if (l.rule != null) {
        final middle = y + l.size.height / 2;
        void stroke(double from, double to, double at) => out.add(ScenePath(
              path: Path()
                ..moveTo(from, at)
                ..lineTo(to, at),
              stroke: ink,
              strokeWidth: l.rule == '__' ? 1.5 : 1,
              dash: l.rule == '..' ? (1, 2) : null,
            ));
        for (final at in l.rule == '==' ? [middle - 1, middle + 1] : [middle]) {
          if (l.text.isEmpty) {
            stroke(left, right, at);
          } else {
            stroke(left, x - 3, at);
            stroke(x + l.size.width + 3, right, at);
          }
        }
      }
      if (l.scene case final scene?) {
        out.add(ScenePath(
          path: Path()..addRect(Offset(x, y) & scene.size),
          fill: const Color(0xFFFFFFFF),
          stroke: _clear,
        ));
        for (final shape in scene.shapes) {
          out.add(translateShape(shape, x, y));
        }
      }
      if (l.marker case final marker?) _mark(out, Offset(x, y), l, marker);
      if (l.text.isNotEmpty) {
        out.add(SceneText(
            offset: Offset(x + l.indent, y), text: l.text, textStyle: l.style));
      }
      y += l.size.height;
    }
  }

  static TextStyle _headingFont(TextStyle style, int level) {
    if (level == 4) return style.copyWith(fontStyle: FontStyle.italic);
    final size = (style.fontSize ?? 14) + const [4, 2, 1][level - 1];
    return style.copyWith(fontSize: size, fontWeight: FontWeight.bold);
  }

  void _mark(List<SceneShape> out, Offset at, TextLine line, String marker) {
    if (!marker.startsWith('*')) {
      out.add(SceneText(
        offset: at.translate(line.indent * (line.level - 1) / line.level, 0),
        text: marker,
        textStyle: line.style,
      ));
      return;
    }
    final y = at.dy + line.size.height / 2;
    final path = Path();
    if (marker.length == 1) {
      path.addOval(
          Rect.fromCircle(center: Offset(at.dx + 5.5, y), radius: 2.5));
    } else {
      path.addRect(Rect.fromLTWH(at.dx + line.indent - 7, y - 1.75, 3.5, 3.5));
    }
    out.add(ScenePath(
        path: path, fill: line.style.color ?? textBlockInk, stroke: _clear));
  }
}

/// Breaks [line] at spaces so that every part is at most [maxWidth] wide,
/// if its words are.
List<String> wrapWords(
    String line, double maxWidth, double Function(String) widthOf) {
  if (widthOf(line) <= maxWidth) return [line];
  final out = <String>[];
  var current = '';
  for (final word in line.split(' ')) {
    final longer = current.isEmpty ? word : '$current $word';
    if (current.isNotEmpty && widthOf(longer) > maxWidth) {
      out.add(current);
      current = word;
    } else {
      current = longer;
    }
  }
  return out..add(current);
}
