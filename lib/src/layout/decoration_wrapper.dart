import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart';
import '../text/theme.dart';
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
    innerScene =
        _mainframe(innerScene, label, measurer, extra, dec.looks['mainframe']);
  }
  final background = dec.skin.backgroundColor ?? innerScene.background;
  final fontSize = dec.skin.defaultFontSize;
  final small = _headerFooterStyle.copyWith(fontSize: fontSize);
  final normal = _textStyle.copyWith(fontSize: fontSize);
  TextStyle styled(String name, TextStyle base) =>
      dec.looks[name]?.on(base) ?? base;
  // Themes with a margin of their own leave more room in boxes, too.
  final roomy = (dec.theme?.margins['d']?.$1 ?? 0) > 5;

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

  /// [inside] with the box [name] is drawn in, [margin] from its edges.
  _Decoration boxed(_Decoration inside, String name, double margin,
      {Color fill = const Color(0x00000000),
      Color stroke = const Color(0x00000000),
      double corner = 0}) {
    final look = dec.looks[name];
    fill = look?.fill ?? fill;
    stroke = look?.stroke ?? stroke;
    if (fill is! GradientColor && fill.a == 0 && stroke.a == 0) return inside;
    return _Decoration(
      inside.size,
      inside.align,
      (at) => [
        ScenePath(
          path: Path()
            ..addRRect(RRect.fromRectAndRadius(
                (at & inside.size).deflate(margin),
                Radius.circular((look?.corner ?? corner) / 2))),
          fill: fill,
          stroke: stroke,
          strokeWidth: look?.strokeWidth ?? 1,
        ),
        ...inside.draw(at),
      ],
    );
  }

  _Decoration? legend(Legend legend) {
    final margin = roomy ? 10.0 : _legendMargin;
    return boxed(
      text(legend.text, styled('legend', legendStyle ?? normal),
          align: legend.align,
          margin: margin + (roomy ? 6 : _legendPadding),
          ruleMargin: margin,
          textAlign: TextAlign.left)!,
      'legend',
      margin,
      // On a page with a colour the legend has none.
      fill: dec.skin.backgroundColor == null
          ? const Color(0xFFDDDDDD)
          : const Color(0x00000000),
      stroke: const Color(0xFF000000),
      corner: 15,
    );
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
    text(dec.header?.text, styled('header', small),
        align: dec.header?.align ?? TextAlign.right),
    if (text(dec.title, styled('title', _titleStyle),
            margin: roomy ? 16 : _titleMargin)
        case final title?)
      boxed(title, 'title', roomy ? 10 : _titleMargin - 5),
  ].nonNulls.toList();
  final below = [
    text(dec.caption, styled('caption', normal), margin: 1),
    text(dec.footer?.text, styled('footer', small),
        align: dec.footer?.align ?? TextAlign.center),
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

/// [scene] with the room a theme leaves around diagrams of the kinds [kind].
Scene withThemeMargin(Scene scene, PumlTheme? theme, String kind) {
  final margin = theme?.margins[kind];
  if (margin == null || scene.size.isEmpty) return scene;
  return _pad(scene, margin.$1, margin.$2);
}

Scene _pad(Scene scene, double x, [double? y]) => Scene(
      size: Size(scene.size.width + 2 * x, scene.size.height + 2 * (y ?? x)),
      shapes: [for (final s in scene.shapes) translateShape(s, x, y ?? x)],
      background: scene.background,
      scale: scene.scale,
    );

Scene _mainframe(Scene scene, String label, TextMeasurer measurer, Offset extra,
    BlockLook? look) {
  final title =
      TextBlock.plain(label, look?.on(_textStyle) ?? _textStyle, measurer);
  final r = Rect.fromLTWH(
      5,
      10,
      math.max(scene.size.width + extra.dx, title.size.width + 20),
      scene.size.height + title.size.height + 29.5 + extra.dy);
  final x = r.left + title.size.width + 10, y = r.top + title.size.height + 3;
  final shapes = <SceneShape>[
    mainframeShape(r, Offset(x, y), look),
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

/// The frame [r] with the tab that ends at [tab].
SceneShape mainframeShape(Rect r, Offset tab, BlockLook? look) => ScenePath(
      path: Path()
        ..addRRect(RRect.fromRectAndRadius(
            r, Radius.circular((look?.corner ?? 0) / 2)))
        ..moveTo(tab.dx, r.top)
        ..lineTo(tab.dx, tab.dy - 10)
        ..lineTo(tab.dx - 10, tab.dy)
        ..lineTo(r.left, tab.dy),
      fill: look?.fill ?? const Color(0x00000000),
      stroke: look?.stroke ?? const Color(0xFF181818),
      strokeWidth: look?.strokeWidth ?? 1.5,
    );

class _Decoration {
  final Size size;
  final TextAlign align;
  final List<SceneShape> Function(Offset at) draw;
  _Decoration(this.size, this.align, this.draw);
}

SceneShape translateShape(SceneShape shape, double dx, double dy) {
  if (dx == 0 && dy == 0) return shape;
  switch (shape) {
    case SceneClip():
      return SceneClip(
        rect: shape.rect.shift(Offset(dx, dy)),
        shape: translateShape(shape.shape, dx, dy),
      );
    case ScenePath():
      return ScenePath(
        shadow: shape.shadow,
        path: shape.path.shift(Offset(dx, dy)),
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        dash: shape.dash,
      );
    case ScenePolygon():
      return ScenePolygon(
        shadow: shape.shadow,
        points: [for (final p in shape.points) p.translate(dx, dy)],
        closed: shape.closed,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
      );
    case SceneBox():
      return SceneBox(
        shadow: shape.shadow,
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
        shadow: shape.shadow,
        rect: shape.rect.shift(Offset(dx, dy)),
        text: shape.text,
        textStyle: shape.textStyle,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        foldSize: shape.foldSize,
        cornerRadius: shape.cornerRadius,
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
        shadow: shape.shadow,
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
        shadow: shape.shadow,
        rect: shape.rect.shift(Offset(dx, dy)),
        label: shape.label,
        textStyle: shape.textStyle,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
      );
    case SceneDiamond():
      return SceneDiamond(
        shadow: shape.shadow,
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
        shadow: shape.shadow,
        center: shape.center.translate(dx, dy),
        radius: shape.radius,
        fill: shape.fill,
        stroke: shape.stroke,
        strokeWidth: shape.strokeWidth,
        ring: shape.ring,
      );
    case SceneRoundedBox():
      return SceneRoundedBox(
        shadow: shape.shadow,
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
        ink: shape.ink,
        fontSize: shape.fontSize,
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
