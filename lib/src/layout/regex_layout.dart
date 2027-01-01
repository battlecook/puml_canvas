import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'railroad.dart';
import 'scene.dart';
import 'text_measurer.dart';

const _line = Color(0xFF181818);
const _tokenFill = Color(0xFFF1F1F1);
const _groupFill = Color(0xFFE8E8FF);
const _text = TextStyle(color: Color(0xFF000000), fontSize: 14);
const _small = TextStyle(color: Color(0xFF000000), fontSize: 12);

/// Regular expressions as railroad diagrams.
class RegexLayout implements DiagramLayout {
  const RegexLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! RegexDiagram) {
      throw ArgumentError('RegexLayout expects RegexDiagram');
    }
    Color? themed(String property, [String kind = 'regex']) => tryParseColor(
        diagram.decorations.theme?.value(kind, '', property) ?? '');
    final pen = RailPen(themed('linecolor') ?? _line,
        ink: themed('fontcolor'), box: themed('backgroundcolor', 'ebnf'));
    final tile = _tile(diagram.root, measurer);
    tile.paint(pen, Offset(5, 5 + tile.up));
    final inner = wrapWithDecorations(
      Scene(size: Size(tile.width + 10, tile.height + 10), shapes: pen.shapes),
      diagram.decorations,
      measurer,
    );
    const margin = 10.0;
    return Scene(
      size: Size(
        (inner.size.width + 2 * margin).floorToDouble() + 1,
        (inner.size.height + 2 * margin).floorToDouble() + 1,
      ),
      shapes: [
        for (final shape in inner.shapes) translateShape(shape, margin, margin)
      ],
      background: inner.background,
    );
  }

  static RailTile _tile(RegexNode node, TextMeasurer measurer) {
    RailTile tile(RegexNode n) => _tile(n, measurer);
    switch (node) {
      case RegexLiteral():
        return RailBox(node.text, _text, measurer);
      case RegexToken():
        return RailBox(node.text, _text, measurer,
            fill: _tokenFill, strokeWidth: 1.5, radius: 5);
      case RegexSet():
        return _SetTile(node, measurer);
      case RegexSequence(:final items):
        return items.isEmpty
            ? RailEmpty()
            : RailSequence([for (final n in items) tile(n)]);
      case RegexAlternation(:final items):
        return RailChoice([for (final n in items) tile(n)]);
      case RegexGroup(:final name, :final inner):
        return _GroupTile(name, tile(inner), measurer);
      case RegexLookaround(:final mark, :final inner):
        return _LookaroundTile(mark, tile(inner), measurer);
      case RegexRepetition(:final quantifier, :final inner):
        final loop = RailLoop(tile(inner));
        RailTile brace() => RailBrace(loop, quantifier, _small, measurer);
        return switch (quantifier) {
          '?' => RailOptional(tile(inner)),
          '*' || '{0,}' || '{,}' => RailOptional(loop),
          '+' => loop,
          _ when quantifier.startsWith(RegExp(r'\{0?,')) =>
            RailOptional(brace()),
          _ => brace(),
        };
    }
  }
}

/// The characters of a set below each other, with `^` beside them if they
/// are excluded.
class _SetTile extends RailTile {
  final RegexSet set;
  final Size _row;
  final double _mark;

  _SetTile(this.set, TextMeasurer measurer)
      : _row = [
          for (final s in set.items) measurer.measure(literalText(s), _text)
        ].reduce((a, b) =>
            Size(math.max(a.width, b.width), math.max(a.height, b.height))),
        _mark = set.negated ? measurer.measure('^', _text).width + 10 : 0;

  @override
  double get width => _mark + _row.width + 10;
  @override
  double get up => _row.height * set.items.length / 2;
  @override
  double get down => up;

  @override
  void paint(RailPen pen, Offset at) {
    final box =
        Rect.fromLTWH(at.dx + _mark, at.dy - up, _row.width + 10, height);
    pen.path(Path()..addRect(box), dash: (5, 5));
    if (set.negated) {
      final top = at.dy - _row.height / 2, low = top + _row.height;
      pen.path(
          Path()
            ..moveTo(box.left, top)
            ..lineTo(at.dx, top)
            ..lineTo(at.dx, low)
            ..lineTo(box.left, low),
          dash: (5, 5));
      pen.text('^', _text, Offset(at.dx + 5, top));
    }
    for (final (i, item) in set.items.indexed) {
      final y = box.top + i * _row.height;
      if (i > 0) pen.track(Offset(box.left, y), Offset(box.right, y), 0.3);
      pen.text(item, _text, Offset(box.left + 5, y));
    }
  }
}

/// `(?<name>…)`
class _GroupTile extends RailTile {
  final String name;
  final RailTile tile;
  final Size _size;

  _GroupTile(this.name, this.tile, TextMeasurer measurer)
      : _size = measurer.measure(literalText(name), _text);

  static const _pad = 10.0;

  @override
  double get width => tile.width + 2 * _pad;
  @override
  double get up => tile.up + _pad;
  @override
  double get down => tile.down + _pad;

  @override
  void paint(RailPen pen, Offset at) {
    final top = at.dy - up;
    for (final box in [
      Rect.fromLTWH(at.dx, top, width, height),
      Rect.fromLTWH(at.dx, top - _size.height, _size.width + 10, _size.height),
    ]) {
      pen.path(Path()..addRect(box), fill: _groupFill, stroke: _groupFill);
    }
    pen.track(at, at.translate(_pad, 0));
    pen.track(at.translate(width - _pad, 0), at.translate(width, 0));
    tile.paint(pen, at.translate(_pad, 0));
    pen.text(name, _text, Offset(at.dx + 5, top + 3 - _size.height));
  }
}

/// `(?=…)`, `(?!…)`, `(?<=…)` and `(?<!…)`
class _LookaroundTile extends RailTile {
  final String mark;
  final RailTile tile;
  final Size _size;

  _LookaroundTile(this.mark, this.tile, TextMeasurer measurer)
      : _size = measurer.measure(literalText(mark), _text);

  @override
  double get width => _size.width + tile.width + 12;
  @override
  double get up => tile.up + 6;
  @override
  double get down => tile.down + 6;

  @override
  void paint(RailPen pen, Offset at) {
    pen.path(
        Path()
          ..addRRect(RRect.fromRectAndRadius(
              Rect.fromLTWH(at.dx, at.dy - up, width, height),
              const Radius.circular(15))),
        dash: (2, 3));
    pen.text(mark, _text, at.translate(4, -_size.height / 2));
    tile.paint(pen, at.translate(4 + _size.width, 0));
  }
}
