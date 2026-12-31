import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'railroad.dart';
import 'scene.dart';
import 'text_measurer.dart';

const _ink = Color(0xFF000000);
const _clear = Color(0x00000000);
const _margin = 10.0;

/// Between a rule and what follows it.
const _gap = 15.0;

/// Grammars (`@startebnf`) as railroad diagrams.
class EbnfLayout implements DiagramLayout {
  const EbnfLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! EbnfDiagram) {
      throw ArgumentError('EbnfLayout expects EbnfDiagram');
    }
    final inner = wrapWithDecorations(
        _Builder(diagram, measurer).build(), diagram.decorations, measurer);
    if (inner.size.isEmpty) return inner;
    return Scene(
      size: Size(
        (inner.size.width + 2 * _margin).floorToDouble() + 1,
        (inner.size.height + 2 * _margin).floorToDouble() + 1,
      ),
      shapes: [
        for (final shape in inner.shapes)
          translateShape(shape, _margin, _margin)
      ],
      background: inner.background,
    );
  }
}

class _Builder {
  final EbnfDiagram d;
  final TextMeasurer measurer;

  _Builder(this.d, this.measurer);

  /// `ebnf` may stand alone or in `element`, and inherits from both.
  String? _value(String property, [String selector = '']) {
    final style = d.style;
    if (style == null) return null;
    if (selector.isNotEmpty) {
      final own = style.value('ebnf', selector, property) ??
          style.value('element.ebnf', selector, property);
      if (own != null) return own;
    }
    for (final scope in const ['ebnf', 'element.ebnf', 'element', 'root']) {
      final value = style.value(scope, '', property);
      if (value != null) return value;
    }
    return null;
  }

  Color? _color(String property, [String selector = '']) {
    final raw = _value(property, selector);
    return raw == null ? null : tryParseColor(raw);
  }

  TextStyle _font(double size, {String selector = '', bool bold = false}) {
    final style = _value('FontStyle', selector)?.toLowerCase() ?? '';
    return TextStyle(
      color: _color('FontColor', selector) ?? _ink,
      fontSize: double.tryParse(_value('FontSize', selector) ?? '') ?? size,
      fontFamily: _value('FontName', selector),
      fontWeight: bold || style.contains('bold') ? FontWeight.bold : null,
      fontStyle: style.contains('italic') ? FontStyle.italic : null,
    );
  }

  late final _line = _color('LineColor') ?? const Color(0xFF181818);
  late final _fill = _color('BackgroundColor') ?? const Color(0xFFF1F1F1);
  late final _text = _font(14);
  late final _count = _text.copyWith(fontSize: _text.fontSize! - 2);
  late final _note = _NoteStyle(
    text: _font(13, selector: 'note'),
    fill: _color('BackgroundColor', 'note') ?? const Color(0xFFFEFFDD),
    line: _color('LineColor', 'note') ?? _line,
    width: double.tryParse(_value('LineThickness', 'note') ?? '') ?? 0.5,
  );

  Scene build() {
    final pen = RailPen(_line, width: 1.5);
    final titles = _font(14, bold: true);
    var y = 0.0, right = 0.0;
    void see(double x) => right = math.max(right, x);

    for (final item in d.items) {
      switch (item) {
        case EbnfRemark():
          final note = _Note(item.text, _note, measurer);
          y += 5;
          note.paint(pen, Offset(0, y));
          see(note.size.width);
          y += note.size.height + _gap;
        case EbnfRule():
          final name = literalText(item.name);
          final size = measurer.measure(name, titles);
          final note = item.note == null
              ? null
              : _Note(item.note!, _note, measurer, indent: true);
          final width = math.max(size.width, note?.size.width ?? 0);
          pen.text(item.name, titles, Offset((width - size.width) / 2, y));
          see(width);
          y += size.height;
          if (note != null) {
            note.paint(pen, Offset(0, y));
            y += note.size.height;
          }
          final expression = item.expression;
          if (expression == null) {
            const message = 'Syntax error!';
            final size = measurer.measure(message, _text);
            y += _margin;
            pen.text(message, _text, Offset(0, y));
            see(size.width);
            y += size.height + _gap;
            continue;
          }
          final tile = _tile(expression);
          y += _margin + tile.up;
          _track(pen, tile, y);
          see(tile.width + 60);
          y += tile.down + _gap;
      }
    }
    return Scene(
      size: Size(right, y),
      shapes: pen.shapes,
      background: d.decorations.skin.backgroundColor ??
          _pageColor('ebnf') ??
          _pageColor('document') ??
          _pageColor('root'),
    );
  }

  Color? _pageColor(String scope) {
    final raw = d.style?.value(scope, '', 'BackgroundColor');
    return raw == null ? null : tryParseColor(raw);
  }

  /// [tile] between the signs for the start and the end.
  void _track(RailPen pen, RailTile tile, double y) {
    Path dot(double x) =>
        Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: 4));
    final end = 30 + tile.width;
    pen.path(dot(4), width: 2);
    pen.track(Offset(8, y), Offset(30, y));
    tile.paint(pen, Offset(30, y));
    pen.track(Offset(end, y), Offset(end + 26, y));
    pen.head(Offset(end + 11, y), 1);
    pen.path(dot(end + 30), fill: _line, width: 1);
  }

  RailTile _tile(EbnfExpr e) => switch (e) {
        EbnfTerminal(:final value) => RailBox(_orSpace(value), _text, measurer),
        EbnfNonTerminal(:final name) => RailBox(name, _text, measurer,
            fill: _fill, strokeWidth: 1.5, radius: 5),
        EbnfSpecial(:final text) => RailBox(_orSpace(text), _text, measurer,
            strokeWidth: 1, dash: (5, 5)),
        EbnfSequence(:final items) =>
          RailSequence([for (final i in items) _tile(i)]),
        EbnfAlternation(:final items) =>
          RailChoice([for (final i in items) _tile(i)]),
        EbnfGroup(:final inner) => _tile(inner),
        EbnfOptional(:final inner) => RailOptional(_tile(inner)),
        EbnfRepetition(:final inner, :final atLeastOnce) => atLeastOnce
            ? RailLoop(_tile(inner))
            : RailOptional(RailLoop(_tile(inner))),
        EbnfCount(:final count, :final inner) =>
          RailBrace(RailLoop(_tile(inner)), '$count×', _count, measurer),
        EbnfException(:final inner, :final except) => RailSequence(
            [_tile(inner), _NotTile(_tile(except), _text, measurer)]),
        EbnfAnnotated(:final inner, :final note, :final above) => _NoteTile(
            _tile(inner), _Note(note, _note, measurer, indent: true),
            above: above,
            pointed: inner is EbnfTerminal ||
                inner is EbnfNonTerminal ||
                inner is EbnfSpecial),
        EbnfEmpty() => RailSequence(const []),
      };

  static String _orSpace(String text) => text.isEmpty ? ' ' : text;
}

class _NoteStyle {
  final TextStyle text;
  final Color fill;
  final Color line;
  final double width;
  const _NoteStyle(
      {required this.text,
      required this.fill,
      required this.line,
      required this.width});
}

class _Note {
  final List<(String, Size)> lines;
  final _NoteStyle style;

  /// Before the text.
  final double indent;

  _Note(String text, this.style, TextMeasurer measurer, {bool indent = false})
      : lines = [
          for (final line in text.split('\n'))
            (line, measurer.measure(line.isEmpty ? ' ' : line, style.text))
        ],
        indent = indent ? measurer.measure(' ', style.text).width : 0;

  late final Size size = Size(
      lines.fold(0.0, (w, l) => math.max(w, l.$2.width)) + 2 * indent + 21,
      lines.fold(10, (h, l) => h + l.$2.height));

  /// With a tail that ends at [tip] above or below the note.
  void paint(RailPen pen, Offset at, {Offset? tip}) {
    const fold = 10.0;
    final r = at & size;
    final path = Path()..moveTo(r.left, r.top);
    if (tip != null && tip.dy < r.top) {
      path
        ..lineTo(tip.dx - 4, r.top)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(tip.dx + 4, r.top);
    }
    path
      ..lineTo(r.right - fold, r.top)
      ..lineTo(r.right, r.top + fold)
      ..lineTo(r.right, r.bottom);
    if (tip != null && tip.dy > r.bottom) {
      path
        ..lineTo(tip.dx + 4, r.bottom)
        ..lineTo(tip.dx, tip.dy)
        ..lineTo(tip.dx - 4, r.bottom);
    }
    path
      ..lineTo(r.left, r.bottom)
      ..close();
    for (final p in [
      path,
      Path()
        ..moveTo(r.right - fold, r.top)
        ..lineTo(r.right - fold, r.top + fold)
        ..lineTo(r.right, r.top + fold),
    ]) {
      pen.path(p,
          fill: p == path ? style.fill : _clear,
          stroke: style.line,
          width: style.width);
    }
    var text = at + Offset(6 + indent, 5);
    for (final (line, size) in lines) {
      // Comments may have markup.
      pen.shapes
          .add(SceneText(offset: text, text: line, textStyle: style.text));
      text += Offset(0, size.height);
    }
  }
}

/// A tile with a note above or below it.
class _NoteTile extends RailTile {
  final RailTile tile;
  final _Note note;
  final bool above;

  /// Whether the note has a tail.
  final bool pointed;

  _NoteTile(this.tile, this.note, {required this.above, required this.pointed});

  late final double _extra = note.size.height + (pointed ? 20 : 10);

  @override
  late final double width = math.max(tile.width, note.size.width);
  @override
  double get up => tile.up + (above ? _extra : 0);
  @override
  double get down => tile.down + (above ? 0 : _extra);

  @override
  void paint(RailPen pen, Offset at) {
    final side = (width - tile.width) / 2;
    for (final x in [at.dx, at.dx + width - side]) {
      final from = Offset(x, at.dy);
      pen.track(from, from.translate(side, 0));
      if (side > 25) pen.head(from.translate(side / 2 - 2, 0), 1);
    }
    tile.paint(pen, at.translate(side, 0));
    final center = at.dx + width / 2;
    note.paint(
      pen,
      Offset(center - note.size.width / 2,
          above ? at.dy - up : at.dy + down - note.size.height),
      tip: pointed
          ? Offset(center, above ? at.dy - tile.up : at.dy + tile.down)
          : null,
    );
  }
}

/// `NOT` before what is excluded.
class _NotTile extends RailTile {
  static const _word = 'NOT';
  final RailTile tile;
  final TextStyle style;
  final Size _size;

  _NotTile(this.tile, this.style, TextMeasurer measurer)
      : _size = measurer.measure(_word, style);

  @override
  double get width => _size.width + 6 + tile.width;
  @override
  double get up => math.max(tile.up, _size.height / 2 + 1);
  @override
  double get down => tile.down;

  @override
  void paint(RailPen pen, Offset at) {
    pen.text(_word, style, at.translate(3, -_size.height / 2 - 1));
    tile.paint(pen, at.translate(_size.width + 6, 0));
  }
}
