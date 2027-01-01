import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../text/colors.dart' as text_colors;
import 'decoration_wrapper.dart';
import 'embedded_diagram.dart';
import 'scene.dart';
import 'sprites.dart';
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
  /// For separators [level] is the free room above.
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
  static final _rule = RegExp(r'^(--|==|\.\.|__)(?:(.*)\1|[-=._]?)$');
  static final _strictRule =
      RegExp(r'^(?:(--)([^-]*)--|(==)([^=]*)==|(\.\.)([^.]*)\.\.)$');

  /// Labels and notes take `--` and the like for separators. In [strict]
  /// text, such as actions, trees and titles, these must be closed (`----`,
  /// `--title--`) and `__` only underlines.
  factory TextBlock(Iterable<(String, TextStyle)> rows, TextMeasurer measurer,
      {bool strict = false}) {
    final lines = <TextLine>[];
    final counts = <int>[]; // of numbered lists, by level
    var ruled = false;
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
        final source = (part as String).split('\n');
        for (var n = 0; n < source.length; n++) {
          final line = source[n];
          if (_row.hasMatch(line)) {
            final table = <String>[];
            while (n < source.length && _row.hasMatch(source[n])) {
              table.add(source[n++].trim());
            }
            n--;
            final scene = _table(table, style, measurer);
            lines.add((
              text: '',
              style: style,
              size: scene.size,
              rule: null,
              scene: scene,
              indent: 0,
              level: 0,
              marker: null
            ));
            continue;
          }
          final m = (strict ? _strictRule : _rule).firstMatch(line);
          if (m != null) {
            final mark = m[0]!.substring(0, 2);
            final title = ((strict ? m[2] ?? m[4] ?? m[6] : m[2]) ?? '').trim();
            // The first separator of a label sits close to the text above.
            final room =
                strict && title.isNotEmpty || !strict && !ruled ? 0 : 4;
            ruled = true;
            final text =
                title.isEmpty ? Size.zero : measurer.measure(title, style);
            final size =
                Size(text.width, room + (title.isEmpty ? 4 : text.height));
            lines.add((
              text: title,
              style: style,
              size: size,
              rule: mark,
              scene: null,
              indent: 0,
              level: room,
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
            final picture = lineWithSprites(shown, font, measurer);
            final text = picture?.size ??
                measurer.measure(shown.isEmpty ? ' ' : shown, font);
            lines.add((
              text: picture == null ? shown : '',
              style: font,
              size: Size(text.width + indent, text.height),
              rule: null,
              scene: picture,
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

  static final _row = RegExp(r'^\s*(?:<#[^>|]+>)?\|.*\|\s*$');
  static final _paint = RegExp(r'^\s*<(#[^>,]+)(?:,\s*(#[^>]+))?>');

  /// A Creole table: `|= heading | cell |`. Rows and cells may start with a
  /// colour, `<#pink>`.
  static Scene _table(
      List<String> rows, TextStyle style, TextMeasurer measurer) {
    final space = measurer.measure('x x', style).width -
        2 * measurer.measure('x', style).width;
    final cells = <List<(String, TextStyle, double, Color?)>>[];
    final widths = <double>[];
    for (var row in rows) {
      final rowPaint = _paint.firstMatch(row);
      if (rowPaint != null) row = row.substring(rowPaint.end);
      final parts = row.substring(1, row.length - 1).split('|');
      final out = <(String, TextStyle, double, Color?)>[];
      for (var (i, text) in parts.indexed) {
        var font = style;
        if (text.startsWith('=')) {
          text = text.substring(1);
          font = style.copyWith(fontWeight: FontWeight.bold);
        }
        final own = _paint.firstMatch(text);
        if (own != null) text = text.substring(own.end);
        final shown = text.trim();
        final lead = (text.length - text.trimLeft().length) * space;
        final trail =
            shown.isEmpty ? 0 : (text.length - text.trimRight().length) * space;
        final width = lead +
            trail +
            (shown.isEmpty ? 0 : measurer.measure(shown, font).width);
        if (widths.length <= i) widths.add(0);
        widths[i] = math.max(widths[i], width);
        final color = own?[1] ?? rowPaint?[1];
        out.add((
          shown,
          font,
          lead,
          color == null ? null : text_colors.tryParseColor(color)
        ));
      }
      cells.add(out);
    }
    final height = measurer.measure('X', style).height;
    final fills = <SceneShape>[], texts = <SceneShape>[];
    final grid = Path();
    final total = widths.fold(0.0, (a, b) => a + b);
    for (final (r, row) in cells.indexed) {
      var x = 0.0;
      for (final (c, (text, font, lead, color)) in row.indexed) {
        if (color != null) {
          fills.add(ScenePath(
            path: Path()
              ..addRect(Rect.fromLTWH(x, r * height, widths[c], height)),
            fill: color,
            stroke: _clear,
          ));
        }
        if (text.isNotEmpty) {
          texts.add(SceneText(
              offset: Offset(x + lead, r * height),
              text: text,
              textStyle: font));
        }
        x += widths[c];
      }
    }
    for (var r = 0; r <= cells.length; r++) {
      grid
        ..moveTo(0, r * height)
        ..lineTo(total, r * height);
    }
    var x = 0.0;
    for (final width in [0.0, ...widths]) {
      x += width;
      grid
        ..moveTo(x, 0)
        ..lineTo(x, cells.length * height);
    }
    return Scene(
      size: Size(total, cells.length * height),
      shapes: [...fills, ...texts, ScenePath(path: grid, strokeWidth: 0.5)],
      background: _clear,
    );
  }

  /// Draws at [origin]; rules run over [span] when given. [align] is the share
  /// of the free space that goes before a line. [spanAt] gives the ends of
  /// rules in shapes that are not straight.
  void paint(List<SceneShape> out, Offset origin,
      {bool centered = false,
      double? align,
      (double, double)? span,
      (double, double) Function(double y)? spanAt,
      Color ink = textBlockInk}) {
    var y = origin.dy;
    final fixed = span ?? (origin.dx, origin.dx + size.width);
    for (final l in lines) {
      final share = l.rule != null ? 0.5 : align ?? (centered ? 0.5 : 0);
      final x = origin.dx + (size.width - l.size.width) * share;
      if (l.rule != null) {
        final line =
            y + l.level + (l.text.isEmpty ? 0 : (l.size.height - l.level) / 2);
        void stroke(double from, double to, double at) => out.add(ScenePath(
              path: Path()
                ..moveTo(from, at)
                ..lineTo(to, at),
              stroke: ink,
              strokeWidth: l.rule == '__' ? 0.5 : 1,
              dash: l.rule == '..' ? (1, 2) : null,
            ));
        for (final at in l.rule == '==' ? [line, line + 2] : [line]) {
          final (left, right) = spanAt?.call(at) ?? fixed;
          if (l.text.isEmpty) {
            stroke(left, right, at);
          } else {
            stroke(left, x, at);
            stroke(x + l.size.width, right, at);
          }
        }
      }
      if (l.scene case final scene?) {
        if (scene.background != _clear) {
          out.add(ScenePath(
            path: Path()..addRect(Offset(x, y) & scene.size),
            fill: const Color(0xFFFFFFFF),
            stroke: _clear,
          ));
        }
        for (final shape in scene.shapes) {
          out.add(translateShape(shape, x, y));
        }
      }
      if (l.marker case final marker?) _mark(out, Offset(x, y), l, marker);
      if (l.text.isNotEmpty) {
        out.add(SceneText(
            offset:
                Offset(x + l.indent, y + (l.rule == null ? 0 : l.level - 0.5)),
            text: l.text,
            textStyle: l.style));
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
