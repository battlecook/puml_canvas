import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import 'scene.dart';
import 'text_measurer.dart';

const double _titleMargin = 10;
const double _legendMargin = 12;
const double _legendPadding = 5;

const TextStyle _titleStyle = TextStyle(
    color: Color(0xFF000000), fontSize: 14, fontWeight: FontWeight.bold);
const TextStyle _headerFooterStyle =
    TextStyle(color: Color(0xFF888888), fontSize: 10);
const TextStyle _textStyle = TextStyle(color: Color(0xFF000000), fontSize: 14);

/// Puts header, title and legend above [innerScene] and legend, caption and
/// footer below it.
Scene wrapWithDecorations(
    Scene innerScene, DiagramDecorations dec, TextMeasurer measurer,
    {TextStyle? legendStyle}) {
  final background = dec.skin.backgroundColor ?? innerScene.background;
  final fontSize = dec.skin.defaultFontSize;
  final small = _headerFooterStyle.copyWith(fontSize: fontSize);
  final normal = _textStyle.copyWith(fontSize: fontSize);

  _Decoration? text(String? text, TextStyle style,
      {TextAlign align = TextAlign.center, double margin = 0}) {
    if (text == null) return null;
    final size = _measureMultiline(text, style, measurer);
    return _Decoration(
      Size(size.width + 2 * margin, size.height + 2 * margin),
      align,
      (at) => [
        SceneText(
            offset: at.translate(margin, margin), text: text, textStyle: style)
      ],
    );
  }

  _Decoration? legend(Legend legend) {
    const margin = _legendMargin + _legendPadding;
    final inside = text(legend.text, legendStyle ?? normal, margin: margin)!;
    return _Decoration(inside.size, legend.align, (at) {
      final r = (at & inside.size).deflate(_legendMargin);
      return [
        ScenePath(
          path: Path()
            ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(7.5))),
          fill: const Color(0xFFDDDDDD),
          stroke: const Color(0xFF000000),
        ),
        ...inside.draw(at),
      ];
    });
  }

  final legendBox = dec.legend == null ? null : legend(dec.legend!);
  final legendAtTop = dec.legend?.atTop ?? false;
  final above = [
    text(dec.header?.text, small, align: dec.header?.align ?? TextAlign.right),
    text(dec.title, _titleStyle, margin: _titleMargin),
    if (legendAtTop) legendBox,
  ].nonNulls.toList();
  final below = [
    if (!legendAtTop) legendBox,
    text(dec.caption, normal),
    text(dec.footer?.text, small, align: dec.footer?.align ?? TextAlign.center),
  ].nonNulls.toList();
  if (above.isEmpty && below.isEmpty) {
    return innerScene.background == background
        ? innerScene
        : Scene(
            size: innerScene.size,
            shapes: innerScene.shapes,
            background: background,
          );
  }

  final width = [...above, ...below]
      .fold(innerScene.size.width, (w, d) => math.max(w, d.size.width));
  final shapes = <SceneShape>[];
  var y = 0.0;
  void add(_Decoration d) {
    final x = switch (d.align) {
      TextAlign.left || TextAlign.start => 0.0,
      TextAlign.right || TextAlign.end => width - d.size.width,
      _ => (width - d.size.width) / 2,
    };
    shapes.addAll(d.draw(Offset(x, y)));
    y += d.size.height;
  }

  above.forEach(add);
  final x = (width - innerScene.size.width) / 2;
  shapes.addAll(innerScene.shapes.map((s) => translateShape(s, x, y)));
  y += innerScene.size.height;
  below.forEach(add);
  return Scene(size: Size(width, y), shapes: shapes, background: background);
}

class _Decoration {
  final Size size;
  final TextAlign align;
  final List<SceneShape> Function(Offset at) draw;
  _Decoration(this.size, this.align, this.draw);
}

Size _measureMultiline(String text, TextStyle style, TextMeasurer measurer) {
  if (!text.contains('\n')) {
    return measurer.measure(text, style);
  }
  final lines = text.split('\n');
  var maxWidth = 0.0;
  var totalHeight = 0.0;
  for (final line in lines) {
    final size = measurer.measure(line.isEmpty ? ' ' : line, style);
    if (size.width > maxWidth) maxWidth = size.width;
    totalHeight += size.height;
  }
  return Size(maxWidth, totalHeight);
}

SceneShape translateShape(SceneShape shape, double dx, double dy) {
  if (dx == 0 && dy == 0) return shape;
  switch (shape) {
    case ScenePath():
      return ScenePath(
        path: shape.path.shift(Offset(dx, dy)),
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        dash: shape.dash,
      );
    case ScenePolygon():
      return ScenePolygon(
        points: [for (final p in shape.points) p.translate(dx, dy)],
        closed: shape.closed,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
      );
    case SceneBox():
      return SceneBox(
        rect: shape.rect.shift(Offset(dx, dy)),
        label: shape.label,
        textStyle: shape.textStyle,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        cornerRadius: shape.cornerRadius,
        notch: shape.notch,
      );
    case SceneNote():
      return SceneNote(
        rect: shape.rect.shift(Offset(dx, dy)),
        text: shape.text,
        textStyle: shape.textStyle,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        foldSize: shape.foldSize,
      );
    case SceneText():
      return SceneText(
        offset: shape.offset.translate(dx, dy),
        text: shape.text,
        textStyle: shape.textStyle,
        maxWidth: shape.maxWidth,
      );
    case SceneSymbol():
      return SceneSymbol(
        rect: shape.rect.shift(Offset(dx, dy)),
        label: shape.label,
        labelStyle: shape.labelStyle,
        kind: shape.kind,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        style: shape.style,
      );
    case SceneEllipse():
      return SceneEllipse(
        rect: shape.rect.shift(Offset(dx, dy)),
        label: shape.label,
        textStyle: shape.textStyle,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
      );
    case SceneDiamond():
      return SceneDiamond(
        rect: shape.rect.shift(Offset(dx, dy)),
        cornerDepth: shape.cornerDepth,
        label: shape.label,
        textStyle: shape.textStyle,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
      );
    case SceneTriangle():
      return SceneTriangle(
        rect: shape.rect.shift(Offset(dx, dy)),
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
      );
    case SceneCircle():
      return SceneCircle(
        center: shape.center.translate(dx, dy),
        radius: shape.radius,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        ring: shape.ring,
      );
    case SceneRoundedBox():
      return SceneRoundedBox(
        rect: shape.rect.shift(Offset(dx, dy)),
        label: shape.label,
        textStyle: shape.textStyle,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        cornerRadius: shape.cornerRadius,
      );
    case SceneSpot():
      return SceneSpot(
        center: shape.center.translate(dx, dy),
        radius: shape.radius,
        letter: shape.letter,
        fill: shape.fill,
        stroke: shape.stroke,
      );
    case SceneLine():
      return SceneLine(
        from: shape.from.translate(dx, dy),
        to: shape.to.translate(dx, dy),
        dashed: shape.dashed,
        head: shape.head,
        headAtFrom: shape.headAtFrom,
        label: shape.label,
        labelStyle: shape.labelStyle,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        dash: shape.dash,
        labelInset: shape.labelInset,
      );
  }
}
