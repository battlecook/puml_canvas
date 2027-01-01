import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import 'scene.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const double _titleMargin = 10;
const double _legendMargin = 12;
const double _legendPadding = 5;

const _ink = Color(0xFF000000);
const TextStyle _titleStyle = TextStyle(
    color: Color(0xFF000000), fontSize: 14, fontWeight: FontWeight.bold);
const TextStyle _headerFooterStyle =
    TextStyle(color: Color(0xFF888888), fontSize: 10);
const TextStyle _textStyle = TextStyle(color: Color(0xFF000000), fontSize: 14);

/// Puts header, title and legend above [innerScene] and legend, caption and
/// footer below it. The `mainframe` goes around [innerScene] alone.
Scene wrapWithDecorations(
    Scene innerScene, DiagramDecorations dec, TextMeasurer measurer,
    {TextStyle? legendStyle,
    bool drawMainframe = true,
    double inset = 0,
    Offset extra = Offset.zero}) {
  if (inset > 0) {
    // This much of the margin of [innerScene] lies outside the decorations.
    final scene = wrapWithDecorations(_pad(innerScene, -inset), dec, measurer,
        legendStyle: legendStyle,
        drawMainframe: drawMainframe,
        extra: const Offset(16, -8));
    return _pad(scene, inset);
  }
  if (dec.mainframe case final label? when drawMainframe) {
    innerScene = _mainframe(innerScene, label, measurer, extra);
  }
  final background = dec.skin.backgroundColor ?? innerScene.background;
  final fontSize = dec.skin.defaultFontSize;
  final small = _headerFooterStyle.copyWith(fontSize: fontSize);
  final normal = _textStyle.copyWith(fontSize: fontSize);

  _Decoration? text(String? text, TextStyle style,
      {TextAlign align = TextAlign.center,
      TextAlign? textAlign,
      double margin = 0,
      double ruleMargin = 0}) {
    if (text == null) return null;
    final block = TextBlock(
        [for (final l in text.split('\n')) (l, style)], measurer,
        strict: true);
    final size = block.size;
    return _Decoration(
      Size(size.width + 2 * margin, size.height + 2 * margin),
      align,
      (at) {
        final shapes = <SceneShape>[];
        block.paint(
          shapes,
          at.translate(margin, margin),
          align: switch (textAlign ?? align) {
            TextAlign.left || TextAlign.start => 0,
            TextAlign.right || TextAlign.end => 1,
            _ => 0.5,
          },
          span: (
            at.dx + ruleMargin,
            at.dx + size.width + 2 * margin - ruleMargin
          ),
          ink: _ink,
        );
        return shapes;
      },
    );
  }

  _Decoration? legend(Legend legend) {
    const margin = _legendMargin + _legendPadding;
    final inside = text(legend.text, legendStyle ?? normal,
        margin: margin, ruleMargin: _legendMargin, textAlign: TextAlign.left)!;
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

  // The legend is aligned with the diagram, everything else with both.
  if (dec.legend case final given?) {
    final box = legend(given)!;
    final width = math.max(innerScene.size.width, box.size.width);
    final height = innerScene.size.height;
    final x = switch (given.align) {
      TextAlign.left || TextAlign.start => 0.0,
      TextAlign.right || TextAlign.end => width - box.size.width,
      _ => (width - box.size.width) / 2,
    };
    innerScene = Scene(
      size: Size(width, height + box.size.height + 1),
      shapes: [
        ...box.draw(Offset(x, given.atTop ? 0 : height)),
        for (final s in innerScene.shapes)
          translateShape(s, (width - innerScene.size.width) / 2,
              given.atTop ? box.size.height + 1 : 0),
      ],
      background: innerScene.background,
    );
  }
  final above = [
    text(dec.header?.text, small, align: dec.header?.align ?? TextAlign.right),
    text(dec.title, _titleStyle, margin: _titleMargin),
  ].nonNulls.toList();
  final below = [
    text(dec.caption, normal, margin: 1),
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
    y += d.size.height + 1;
  }

  above.forEach(add);
  final x = (width - innerScene.size.width) / 2;
  shapes.addAll(innerScene.shapes.map((s) => translateShape(s, x, y)));
  y += innerScene.size.height;
  below.forEach(add);
  return Scene(size: Size(width, y), shapes: shapes, background: background);
}

Scene _pad(Scene scene, double by) => Scene(
      size: Size(scene.size.width + 2 * by, scene.size.height + 2 * by),
      shapes: [for (final s in scene.shapes) translateShape(s, by, by)],
      background: scene.background,
      scale: scene.scale,
    );

Scene _mainframe(
    Scene scene, String label, TextMeasurer measurer, Offset extra) {
  const ink = Color(0xFF181818);
  final title = TextBlock.plain(label, _textStyle, measurer);
  final r = Rect.fromLTWH(
      5,
      10,
      math.max(scene.size.width + extra.dx, title.size.width + 20),
      scene.size.height + title.size.height + 29.5 + extra.dy);
  final x = r.left + title.size.width + 10, y = r.top + title.size.height + 3;
  final shapes = <SceneShape>[
    ScenePath(
      path: Path()
        ..addRect(r)
        ..moveTo(x, r.top)
        ..lineTo(x, y - 10)
        ..lineTo(x - 10, y)
        ..lineTo(r.left, y),
      stroke: ink,
      strokeWidth: 1.5,
    ),
  ];
  title.paint(shapes, r.topLeft + const Offset(3, 0));
  return Scene(
    size: Size(r.right + 5, r.bottom + 10),
    shapes: [
      ...shapes,
      for (final shape in scene.shapes)
        translateShape(shape, r.left + 5, y + 9),
    ],
    background: scene.background,
  );
}

class _Decoration {
  final Size size;
  final TextAlign align;
  final List<SceneShape> Function(Offset at) draw;
  _Decoration(this.size, this.align, this.draw);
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
        labelInset: shape.labelInset,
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
        labelOnTop: shape.labelOnTop,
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
