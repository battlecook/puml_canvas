import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'scene.dart';
import 'text_measurer.dart';

const _clear = Color(0x00000000);

final _markup = RegExp(r'[*_\-/"<~\[&\\]');

/// [text] as it is, without inline markup.
String literalText(String text) =>
    text.replaceAllMapped(_markup, (m) => '&#${m[0]!.codeUnitAt(0)};');

/// Where the tiles of a railroad diagram are drawn.
class RailPen {
  final shapes = <SceneShape>[];
  final Color line;

  /// Of the tracks.
  final double width;

  /// Of all text, where it is not black.
  final Color? ink;

  /// Of filled boxes, where a theme changes it.
  final Color? box;

  RailPen(this.line, {this.width = 1, this.ink, this.box});

  void path(Path path,
          {Color? stroke,
          Color fill = _clear,
          double? width,
          (double, double)? dash}) =>
      shapes.add(ScenePath(
          path: path,
          fill: fill,
          stroke: stroke ?? line,
          strokeWidth: width ?? this.width,
          dash: dash));

  void track(Offset from, Offset to, [double? width]) {
    if (from == to) return;
    path(
        Path()
          ..moveTo(from.dx, from.dy)
          ..lineTo(to.dx, to.dy),
        width: width);
  }

  /// An arrow head on a track; [way] is 1 to the right and -1 to the left.
  void head(Offset at, int way) => path(
      Path()
        ..addPolygon([
          at.translate(0, -3),
          at.translate(6.0 * way, 0),
          at.translate(0, 3),
        ], true),
      stroke: _clear,
      fill: line);

  void text(String text, TextStyle style, Offset at) => shapes
      .add(SceneText(
          offset: at,
          text: literalText(text),
          textStyle: style.copyWith(color: ink)));
}

/// A piece of a railroad diagram. The track enters on the left and leaves on
/// the right at the same height, [up] below the top.
abstract class RailTile {
  double get width;
  double get up;
  double get down;
  double get height => up + down;

  /// [at] is where the track enters.
  void paint(RailPen pen, Offset at);
}

/// Text in a box.
class RailBox extends RailTile {
  final String text;
  final TextStyle style;
  final Color fill;
  final Color? stroke;
  final double strokeWidth;
  final double radius;
  final (double, double)? dash;
  final Size _size;

  RailBox(this.text, this.style, TextMeasurer measurer,
      {this.fill = _clear,
      this.stroke,
      this.strokeWidth = 0.5,
      this.radius = 0,
      this.dash})
      : _size = measurer.measure(literalText(text), style);

  static const _pad = 5.0;

  @override
  double get width => _size.width + 2 * _pad;
  @override
  double get up => _size.height / 2 + _pad;
  @override
  double get down => up;

  @override
  void paint(RailPen pen, Offset at) {
    pen.path(
        Path()
          ..addRRect(RRect.fromRectAndRadius(
              Rect.fromLTWH(at.dx, at.dy - up, width, height),
              Radius.circular(radius))),
        fill: fill == _clear ? fill : pen.box ?? fill,
        stroke: stroke,
        width: strokeWidth,
        dash: dash);
    pen.text(text, style, at.translate(_pad, _pad - up));
  }
}

/// One tile after the other.
class RailSequence extends RailTile {
  final List<RailTile> tiles;
  RailSequence(this.tiles);

  static const _gap = 20.0;

  @override
  late final double width =
      tiles.fold(tiles.isEmpty ? 0 : -_gap, (w, t) => w + _gap + t.width);
  @override
  late final double up = tiles.fold(0, (h, t) => math.max(h, t.up));
  @override
  late final double down = tiles.fold(0, (h, t) => math.max(h, t.down));

  @override
  void paint(RailPen pen, Offset at) {
    for (final (i, tile) in tiles.indexed) {
      if (i > 0) {
        pen.track(at, at.translate(_gap, 0));
        at = at.translate(_gap, 0);
      }
      tile.paint(pen, at);
      at = at.translate(tile.width, 0);
    }
  }
}

/// Nothing: the track goes on.
class RailEmpty extends RailTile {
  @override
  double get width => 20;
  @override
  double get up => 5;
  @override
  double get down => 5;

  @override
  void paint(RailPen pen, Offset at) => pen.track(at, at.translate(width, 0));
}

const _side = 24.0;

/// Tiles below each other, one of which is passed.
class RailChoice extends RailTile {
  final List<RailTile> tiles;
  RailChoice(this.tiles);

  static const _gap = 10.0;

  late final double _inner = tiles.fold(0, (w, t) => math.max(w, t.width));
  @override
  late final double width = _inner + 2 * _side;
  @override
  double get up => tiles.first.up;
  @override
  late final double down =
      tiles.fold(-_gap, (h, t) => h + _gap + t.height) - up;

  @override
  void paint(RailPen pen, Offset at) {
    var y = at.dy - up;
    final end = at.dx + width;
    for (final (i, tile) in tiles.indexed) {
      y += tile.up;
      final from = Offset(at.dx + _side, y);
      tile.paint(pen, from);
      pen.track(from.translate(tile.width, 0), Offset(end - _side, y));
      final rest = _inner - tile.width;
      if (i > 0 && rest > 25) {
        pen.head(from.translate(tile.width + rest / 2 - 2, 0), 1);
      }
      if (i == 0) {
        pen.track(at, from);
        pen.track(Offset(end - _side, y), Offset(end, y));
      } else {
        for (final (x, way) in [(at.dx, 1), (end, -1)]) {
          pen.path(Path()
            ..moveTo(x, at.dy)
            ..relativeCubicTo(9.0 * way, 0, 12.0 * way, 3, 12.0 * way, 12)
            ..lineTo(x + 12 * way, y - 12)
            ..relativeCubicTo(0, 9, 3.0 * way, 12, 12.0 * way, 12));
        }
      }
      y += tile.down + _gap;
    }
  }
}

/// A tile that the track can pass by, above it.
class RailOptional extends RailTile {
  final RailTile tile;
  RailOptional(this.tile);

  static const _gap = 10.0;

  @override
  double get width => tile.width + 2 * _side;
  @override
  double get up => _gap;
  @override
  double get down => _gap + tile.height;

  @override
  void paint(RailPen pen, Offset at) {
    final end = at.translate(width, 0);
    pen.track(at, end);
    pen.head(at.translate(0.4 * width - 2, 0), 1);
    final dy = _gap + tile.up;
    for (final (p, way) in [(at, 1), (end, -1)]) {
      pen.path(Path()
        ..moveTo(p.dx, p.dy)
        ..relativeCubicTo(
            9.0 * way, 0, 12.0 * way, dy / 2 - 9, 12.0 * way, dy / 2)
        ..relativeCubicTo(0, 9, 3.0 * way, dy / 2, 12.0 * way, dy / 2));
    }
    tile.paint(pen, at.translate(_side, dy));
  }
}

/// A tile with a way back above it.
class RailLoop extends RailTile {
  final RailTile tile;
  RailLoop(this.tile);

  static const _pad = 15.0;

  @override
  double get width => tile.width + 2 * _pad;
  @override
  double get up => tile.up + 12;
  @override
  double get down => tile.down;

  @override
  void paint(RailPen pen, Offset at) {
    final end = at.translate(width, 0);
    final back = at.dy - tile.up - 7;
    pen.track(at, at.translate(_pad, 0));
    pen.track(end.translate(-_pad, 0), end);
    pen.track(Offset(at.dx + _pad, back), Offset(end.dx - _pad, back));
    pen.head(Offset(at.dx + _pad + 0.6 * tile.width - 2, back), -1);
    for (final (x, way) in [(at.dx + 8, 1), (end.dx - 8, -1)]) {
      pen.path(Path()
        ..moveTo(x + 8 * way, back)
        ..relativeCubicTo(-6.0 * way, 0, -8.0 * way, 2, -8.0 * way, 8)
        ..lineTo(x, at.dy - 8)
        ..relativeCubicTo(0, 6, 2.0 * way, 8, 8.0 * way, 8));
    }
    tile.paint(pen, at.translate(_pad, 0));
  }
}

/// A tile below a brace with a text on it.
class RailBrace extends RailTile {
  final RailTile tile;
  final String text;
  final TextStyle style;
  final Size _size;

  RailBrace(this.tile, this.text, this.style, TextMeasurer measurer)
      : _size = measurer.measure(literalText(text), style);

  @override
  double get width => tile.width;
  @override
  double get up => tile.up + 15;
  @override
  double get down => tile.down;

  @override
  void paint(RailPen pen, Offset at) {
    tile.paint(pen, at);
    final y = at.dy - tile.up - 5;
    final middle = at.dx + width / 2;
    for (final (x, way) in [(at.dx, 1), (at.dx + width, -1)]) {
      pen.path(
          Path()
            ..moveTo(x, y + 5)
            ..relativeCubicTo(0, -3.75, 1.25 * way, -5, 5.0 * way, -5)
            ..lineTo(middle - 5 * way, y)
            ..relativeCubicTo(3.75 * way, 0, 5.0 * way, -1.25, 5.0 * way, -5),
          width: 0.5);
    }
    pen.text(
        text, style, Offset(middle - _size.width / 2, y - 5 - _size.height));
  }
}
