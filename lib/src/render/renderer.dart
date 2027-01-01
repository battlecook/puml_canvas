import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../layout/scene.dart';
import '../layout/text_measurer.dart';
import '../text/colors.dart';
import '../text/inline_markup.dart';
import '../text/pictures.dart';

class Renderer {
  static const _arrowHeadLength = 10.0;
  static const _arrowHeadAngle = 0.5;
  static const _dashOn = 6.0;
  static const _dashOff = 4.0;

  /// Family used for text that does not name one itself. Null keeps the
  /// platform default. Pass the same family to [FlutterTextMeasurer].
  final String? fontFamily;

  /// Pictures shown in texts; the same as for [FlutterTextMeasurer].
  final PumlImages images;

  /// Draws uneven lines. Scenes can ask for it, too.
  final bool handwritten;

  const Renderer({
    this.fontFamily,
    this.images = PumlImages.none,
    this.handwritten = false,
  });

  TextSpan _span(String text, TextStyle style) =>
      parseInlineMarkup(text, withDefaultFont(style, fontFamily),
          images: images);

  void render(Canvas canvas, Scene scene) {
    if (scene.handwritten && !handwritten) {
      return Renderer(fontFamily: fontFamily, images: images, handwritten: true)
          .render(canvas, scene);
    }
    final bg = scene.background;
    if (bg != null) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, scene.size.width, scene.size.height),
        _brush(bg, Offset.zero & scene.size),
      );
    }
    if (scene.scale != 1) canvas.scale(scene.scale);
    _drawShapes(canvas, scene.shapes);
  }

  void _drawShapes(Canvas canvas, Iterable<SceneShape> shapes) {
    for (final shape in shapes) {
      switch (shape) {
        case SceneClip():
          canvas
            ..save()
            ..clipRect(shape.rect);
          _drawShapes(canvas, [shape.shape]);
          canvas.restore();
        case ScenePath():
          _drawPath(canvas, shape);
        case ScenePolygon():
          _drawPolygon(canvas, shape);
        case SceneBox():
          _drawBox(canvas, shape);
        case SceneLine():
          _drawLine(canvas, shape);
        case SceneNote():
          _drawNote(canvas, shape);
        case SceneText():
          _drawText(canvas, shape);
        case SceneSymbol():
          _drawSymbol(canvas, shape);
        case SceneEllipse():
          _drawEllipse(canvas, shape);
        case SceneDiamond():
          _drawDiamond(canvas, shape);
        case SceneTriangle():
          _drawTriangle(canvas, shape);
        case SceneCircle():
          _drawCircle(canvas, shape);
        case SceneRoundedBox():
          _drawRoundedBox(canvas, shape);
        case SceneSpot():
          _drawSpot(canvas, shape);
      }
    }
  }

  /// Fills with [color], or with the gradient it is across [area].
  static Paint _brush(Color color, Rect area) {
    final paint = Paint()..color = color;
    if (color is GradientColor) {
      // A line has no extent to spread the colours over in one direction.
      final flat = switch (color.end) {
        GradientEnd.bottom => area.height <= 0,
        GradientEnd.right => area.width <= 0,
        _ => area.width <= 0 && area.height <= 0,
      };
      if (!flat) paint.shader = color.shader(area);
    }
    return paint;
  }

  static Paint _pen(Color color, double width, Rect area) => _brush(color, area)
    ..strokeWidth = width
    ..style = PaintingStyle.stroke;

  /// [path] as if drawn by hand. The same path always looks the same.
  static Path _unsteady(Path path) {
    const step = 6.0, short = 30.0, reach = 1.1;
    final out = Path();
    for (final metric in path.computeMetrics()) {
      // Arrow heads and other small marks stay readable.
      if (metric.length < short) {
        out.addPath(metric.extractPath(0, metric.length), Offset.zero);
        continue;
      }
      final first = metric.getTangentForOffset(0)!.position;
      final random = math.Random(first.dx.round() * 31 + first.dy.round());
      out.moveTo(first.dx, first.dy);
      for (var at = step; at < metric.length - step / 2; at += step) {
        final p = metric.getTangentForOffset(at)!.position;
        out.lineTo(p.dx + (random.nextDouble() * 2 - 1) * reach,
            p.dy + (random.nextDouble() * 2 - 1) * reach);
      }
      if (metric.isClosed) {
        out.close();
      } else {
        final last = metric.getTangentForOffset(metric.length)!.position;
        out.lineTo(last.dx, last.dy);
      }
    }
    return out;
  }

  /// Draws [path] with its shadow.
  void _drawOutline(
      Canvas canvas, Path path, Color fill, Color stroke, double strokeWidth,
      {double shadow = 0, (double, double)? dash}) {
    if (handwritten) path = _unsteady(path);
    final filled = fill.a > 0;
    final stroked = stroke.a > 0 && strokeWidth > 0;
    if (shadow > 0 && (filled || stroked)) {
      final paint = Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
      if (!filled) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth + 2;
      }
      canvas.drawPath(path.shift(Offset(shadow, shadow)), paint);
    }
    if (filled) canvas.drawPath(path, _brush(fill, path.getBounds()));
    if (!stroked) return;
    final pen = _pen(stroke, strokeWidth, path.getBounds());
    if (dash case (final on, final off)?) {
      for (final metric in path.computeMetrics()) {
        for (var at = 0.0; at < metric.length; at += on + off) {
          canvas.drawPath(metric.extractPath(at, at + on), pen);
        }
      }
    } else {
      canvas.drawPath(path, pen);
    }
  }

  void _drawPath(Canvas canvas, ScenePath p) =>
      _drawOutline(canvas, p.path, p.fill, p.stroke, p.strokeWidth,
          shadow: p.shadow, dash: p.dash);

  void _drawPolygon(Canvas canvas, ScenePolygon p) {
    if (p.points.isEmpty) return;
    _drawOutline(canvas, Path()..addPolygon(p.points, p.closed), p.fill,
        p.stroke, p.strokeWidth,
        shadow: p.shadow);
  }

  void _drawSpot(Canvas canvas, SceneSpot s) {
    canvas
      ..drawCircle(s.center, s.radius,
          _brush(s.fill, Rect.fromCircle(center: s.center, radius: s.radius)))
      ..drawCircle(
          s.center,
          s.radius,
          Paint()
            ..color = s.stroke
            ..style = PaintingStyle.stroke);
    final letter = TextPainter(
      text: TextSpan(
          text: s.letter,
          style: TextStyle(
              color: s.ink,
              fontSize: s.fontSize ?? s.radius * 1.55,
              fontWeight: FontWeight.bold,
              fontFamily: fontFamily)),
      textDirection: TextDirection.ltr,
    )..layout();
    letter.paint(
        canvas, s.center - Offset(letter.width / 2, letter.height / 2));
  }

  void _drawDiamond(Canvas canvas, SceneDiamond d) {
    final r = d.rect;
    final depth = math.min(d.cornerDepth ?? r.width / 2, r.width / 2);
    final path = Path()
      ..moveTo(r.left + depth, r.top)
      ..lineTo(r.right - depth, r.top)
      ..lineTo(r.right, r.center.dy)
      ..lineTo(r.right - depth, r.bottom)
      ..lineTo(r.left + depth, r.bottom)
      ..lineTo(r.left, r.center.dy)
      ..close();
    _drawOutline(canvas, path, d.fill, d.stroke, d.strokeWidth,
        shadow: d.shadow);
    final label = d.label;
    if (label != null && label.isNotEmpty) {
      final painter = MarkupPainter(
        text: _span(label, d.textStyle),
        textAlign: TextAlign.center,
      )..layout(maxWidth: r.width);
      painter.paint(
        canvas,
        Offset(
          r.center.dx - painter.width / 2,
          r.center.dy - painter.height / 2,
        ),
      );
    }
  }

  void _drawTriangle(Canvas canvas, SceneTriangle t) {
    final r = t.rect;
    final path = Path()
      ..moveTo(r.center.dx, r.top)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..close();
    _drawOutline(canvas, path, t.fill, t.stroke, t.strokeWidth);
  }

  void _drawCircle(Canvas canvas, SceneCircle c) {
    Path circle(double radius) =>
        Path()..addOval(Rect.fromCircle(center: c.center, radius: radius));
    _drawOutline(canvas, circle(c.radius),
        c.ring ? const Color(0x00000000) : c.fill, c.stroke, c.strokeWidth,
        shadow: c.shadow);
    if (c.ring) {
      _drawOutline(canvas, circle(c.radius * 0.55), c.fill, c.stroke,
          c.stroke == c.fill ? 0 : 1);
    }
  }

  void _drawRoundedBox(Canvas canvas, SceneRoundedBox b) {
    _drawOutline(
        canvas,
        Path()
          ..addRRect(
              RRect.fromRectAndRadius(b.rect, Radius.circular(b.cornerRadius))),
        b.fill,
        b.stroke,
        b.strokeWidth,
        shadow: b.shadow);
    final label = b.label;
    if (label != null && label.isNotEmpty) {
      final painter = MarkupPainter(
        text: _span(label, b.textStyle),
        textAlign: TextAlign.center,
      )..layout(maxWidth: b.rect.width);
      painter.paint(
        canvas,
        Offset(
          b.rect.center.dx - painter.width / 2,
          b.rect.center.dy - painter.height / 2,
        ),
      );
    }
  }

  void _drawSymbol(Canvas canvas, SceneSymbol s) {
    void draw(Path path, {bool filled = true, bool shaded = true}) =>
        _drawOutline(canvas, path, filled ? s.fill : const Color(0x00000000),
            s.stroke, s.strokeWidth,
            shadow: shaded ? s.shadow : 0);

    final label = MarkupPainter(
      text: _span(s.label, s.labelStyle),
      textAlign: TextAlign.center,
    )..layout();
    final r = s.rect;
    // Box shapes carry their label inside.
    final inside = switch (s.kind) {
      ParticipantKind.participant => r,
      ParticipantKind.collections =>
        Rect.fromLTRB(r.left, r.top + 4, r.right - 4, r.bottom),
      ParticipantKind.queue =>
        Rect.fromLTRB(r.left + 5, r.top, r.right - 15, r.bottom),
      _ => null,
    };
    if (inside != null) {
      switch (s.kind) {
        case ParticipantKind.collections:
          draw(Path()..addRect(inside.translate(4, -4)));
          draw(Path()..addRect(inside));
        case ParticipantKind.queue:
          _drawQueue(draw, r);
        default:
          draw(Path()..addRect(r));
      }
      label.paint(
          canvas,
          Offset(inside.center.dx - label.width / 2,
              inside.center.dy - label.height / 2));
      return;
    }

    final top = s.labelOnTop ? r.top + label.height : r.top;
    label.paint(
        canvas,
        Offset(r.center.dx - label.width / 2,
            s.labelOnTop ? r.top : r.bottom - label.height));
    canvas
      ..save()
      ..translate(r.center.dx, top);
    switch (s.kind) {
      case ParticipantKind.actor:
        _drawActor(draw, s.style?.toLowerCase());
      case ParticipantKind.boundary:
        draw(
            Path()
              ..moveTo(-20.5, 4)
              ..lineTo(-20.5, 28)
              ..moveTo(-20.5, 16)
              ..lineTo(-3.5, 16),
            filled: false);
        draw(Path()
          ..addOval(
              Rect.fromCircle(center: const Offset(8.5, 16), radius: 12)));
      case ParticipantKind.control:
        draw(Path()
          ..addOval(Rect.fromCircle(center: const Offset(0, 16), radius: 12)));
        final arrow = Path()
          ..addPolygon(const [
            Offset(-4, 4),
            Offset(2, -1),
            Offset(0, 4),
            Offset(2, 9),
          ], true);
        _drawOutline(canvas, arrow, s.stroke, s.stroke, s.strokeWidth);
      case ParticipantKind.entity:
        draw(Path()
          ..addOval(Rect.fromCircle(center: const Offset(0, 16), radius: 12)));
        draw(
            Path()
              ..moveTo(-12, 30)
              ..lineTo(12, 30),
            filled: false,
            shaded: false);
      default:
        draw(Path()
          ..moveTo(-18, 10)
          ..cubicTo(-18, 0, 0, 0, 0, 0)
          ..cubicTo(0, 0, 18, 0, 18, 10)
          ..lineTo(18, 36)
          ..cubicTo(18, 46, 0, 46, 0, 46)
          ..cubicTo(0, 46, -18, 46, -18, 36)
          ..close());
        draw(
            Path()
              ..moveTo(-18, 10)
              ..cubicTo(-18, 20, 0, 20, 0, 20)
              ..cubicTo(0, 20, 18, 20, 18, 10),
            filled: false,
            shaded: false);
    }
    canvas.restore();
  }

  void _drawActor(
      void Function(Path, {bool filled, bool shaded}) draw, String? style) {
    switch (style) {
      case 'awesome':
        draw(Path()
          ..moveTo(0, 36.5)
          ..cubicTo(4, 36.5, 7, 36.5, 11, 32.5)
          ..cubicTo(19, 32.5, 27, 40.5, 27, 48.5)
          ..lineTo(27, 52.5)
          ..cubicTo(27, 56.5, 23, 60.5, 19, 60.5)
          ..lineTo(-19, 60.5)
          ..cubicTo(-23, 60.5, -27, 56.5, -27, 52.5)
          ..lineTo(-27, 48.5)
          ..cubicTo(-27, 40.5, -19, 32.5, -11, 32.5)
          ..cubicTo(-7, 36.5, -4, 36.5, 0, 36.5)
          ..close());
        draw(Path()
          ..addOval(
              Rect.fromCircle(center: const Offset(0, 16.5), radius: 16)));
      case 'hollow':
        draw(Path()
          ..addPolygon(const [
            Offset(-12.5, 11.5),
            Offset(-12.5, 16.5),
            Offset(-3, 16.5),
            Offset(-3, 18.757),
            Offset(-12.5, 28.257),
            Offset(-8.257, 32.5),
            Offset(0, 24.243),
            Offset(8.257, 32.5),
            Offset(12.5, 28.257),
            Offset(3, 18.757),
            Offset(3, 16.5),
            Offset(12.5, 16.5),
            Offset(12.5, 11.5),
          ], true));
        draw(Path()
          ..addOval(Rect.fromCircle(center: const Offset(0, 5), radius: 4.5)));
      default:
        draw(Path()
          ..addOval(Rect.fromCircle(center: const Offset(0, 8.5), radius: 8)));
        draw(
            Path()
              ..moveTo(0, 16.5)
              ..lineTo(0, 43.5)
              ..moveTo(-13, 24.5)
              ..lineTo(13, 24.5)
              ..moveTo(0, 43.5)
              ..lineTo(-13, 58.5)
              ..moveTo(0, 43.5)
              ..lineTo(13, 58.5),
            filled: false);
    }
  }

  void _drawQueue(
      void Function(Path, {bool filled, bool shaded}) draw, Rect r) {
    final middle = r.center.dy;
    final from = r.left + 5, to = r.right - 5;
    draw(Path()
      ..moveTo(from, r.top)
      ..lineTo(to, r.top)
      ..cubicTo(r.right, r.top, r.right, middle, r.right, middle)
      ..cubicTo(r.right, middle, r.right, r.bottom, to, r.bottom)
      ..lineTo(from, r.bottom)
      ..cubicTo(r.left, r.bottom, r.left, middle, r.left, middle)
      ..cubicTo(r.left, middle, r.left, r.top, from, r.top)
      ..close());
    draw(
        Path()
          ..moveTo(to, r.top)
          ..cubicTo(to - 5, r.top, to - 5, middle, to - 5, middle)
          ..cubicTo(to - 5, r.bottom, to, r.bottom, to, r.bottom),
        filled: false,
        shaded: false);
  }

  void _drawText(Canvas canvas, SceneText text) {
    final painter = MarkupPainter(
      text: _span(text.text, text.textStyle),
    )..layout(maxWidth: text.maxWidth);
    painter.paint(canvas, text.offset);
  }

  void _drawNote(Canvas canvas, SceneNote note) {
    final r = note.rect;
    final fold = note.foldSize.clamp(0.0, math.min(r.width, r.height) / 2);

    final round = math.min(note.cornerRadius, r.shortestSide / 2);
    final path = Path()
      ..moveTo(r.left, r.top + round)
      ..quadraticBezierTo(r.left, r.top, r.left + round, r.top)
      ..lineTo(r.right - fold, r.top)
      ..lineTo(r.right, r.top + fold)
      ..lineTo(r.right, r.bottom - round)
      ..quadraticBezierTo(r.right, r.bottom, r.right - round, r.bottom)
      ..lineTo(r.left + round, r.bottom)
      ..quadraticBezierTo(r.left, r.bottom, r.left, r.bottom - round)
      ..close();

    _drawOutline(canvas, path, note.fill, note.stroke, note.strokeWidth,
        shadow: note.shadow);

    final foldPath = Path()
      ..moveTo(r.right - fold, r.top)
      ..lineTo(r.right - fold, r.top + fold)
      ..lineTo(r.right, r.top + fold);
    canvas.drawPath(
      foldPath,
      Paint()
        ..color = note.stroke
        ..strokeWidth = note.strokeWidth
        ..style = PaintingStyle.stroke,
    );

    final painter = MarkupPainter(
      text: _span(note.text, note.textStyle),
    )..layout(maxWidth: r.width);
    painter.paint(
      canvas,
      Offset(
        r.center.dx - painter.width / 2,
        r.center.dy - painter.height / 2,
      ),
    );
  }

  void _drawBox(Canvas canvas, SceneBox box) {
    final r = box.rect;
    final outline = Path();
    if (box.notch > 0) {
      final round = box.cornerRadius;
      outline.addPolygon([
        if (round <= 0)
          r.topLeft
        else
          for (final a in const [1.0, 0.5, 0.0])
            r.topLeft +
                Offset(round * (1 - math.sin(a * math.pi / 2)),
                    round * (1 - math.cos(a * math.pi / 2))),
        r.topRight,
        r.bottomRight.translate(0, -box.notch),
        r.bottomRight.translate(-box.notch, 0),
        r.bottomLeft,
      ], true);
    } else {
      outline.addRRect(
          RRect.fromRectAndRadius(r, Radius.circular(box.cornerRadius)));
    }
    _drawOutline(canvas, outline, box.fill, box.stroke, box.strokeWidth,
        shadow: box.shadow);

    final label = box.label;
    if (label != null && label.isNotEmpty) {
      final painter = MarkupPainter(
        text: _span(label, box.textStyle),
        textAlign: TextAlign.center,
      )..layout();
      final offset = Offset(
        box.labelInset == null
            ? box.rect.center.dx - painter.width / 2
            : box.rect.left + box.labelInset!,
        box.rect.center.dy - painter.height / 2,
      );
      painter.paint(canvas, offset);
    }
  }

  void _drawEllipse(Canvas canvas, SceneEllipse ellipse) {
    _drawOutline(canvas, Path()..addOval(ellipse.rect), ellipse.fill,
        ellipse.stroke, ellipse.strokeWidth,
        shadow: ellipse.shadow);

    if (ellipse.label.isNotEmpty) {
      final painter = MarkupPainter(
        text: _span(ellipse.label, ellipse.textStyle),
        textAlign: TextAlign.center,
      )..layout(maxWidth: ellipse.rect.width);
      painter.paint(
        canvas,
        Offset(
          ellipse.rect.center.dx - painter.width / 2,
          ellipse.rect.center.dy - painter.height / 2,
        ),
      );
    }
  }

  void _drawLine(Canvas canvas, SceneLine line) {
    final paint = _pen(
        line.stroke, line.strokeWidth, Rect.fromPoints(line.from, line.to));

    if (handwritten) {
      _drawOutline(
          canvas,
          Path()
            ..moveTo(line.from.dx, line.from.dy)
            ..lineTo(line.to.dx, line.to.dy),
          const Color(0x00000000),
          line.stroke,
          line.strokeWidth,
          dash: line.dashed ? line.dash : null);
    } else if (line.dashed) {
      _drawDashedLine(canvas, line.from, line.to, paint, line.dash);
    } else {
      canvas.drawLine(line.from, line.to, paint);
    }

    final head = line.head;
    if (head != null) {
      final tip = line.headAtFrom ? line.from : line.to;
      final tail = line.headAtFrom ? line.to : line.from;
      _drawHead(canvas, tail, tip, paint, head);
    }

    final label = line.label;
    final style = line.labelStyle;
    if (label != null && label.isNotEmpty && style != null) {
      final painter = MarkupPainter(
        text: _span(label, style),
      )..layout();
      final inset = line.labelInset;
      final x = inset == null
          ? (line.from.dx + line.to.dx - painter.width) / 2
          : math.min(line.from.dx, line.to.dx) + inset;
      final y = math.min(line.from.dy, line.to.dy) - painter.height - 2;
      painter.paint(canvas, Offset(x, y));
    }
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint,
      [(double, double) dash = (_dashOn, _dashOff)]) {
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist == 0) return;
    final ux = dx / dist;
    final uy = dy / dist;
    var traveled = 0.0;
    var on = true;
    while (traveled < dist) {
      final segLen = on ? dash.$1 : dash.$2;
      final next = math.min(traveled + segLen, dist);
      if (on) {
        canvas.drawLine(
          Offset(a.dx + ux * traveled, a.dy + uy * traveled),
          Offset(a.dx + ux * next, a.dy + uy * next),
          paint,
        );
      }
      traveled = next;
      on = !on;
    }
  }

  void _drawHead(
      Canvas canvas, Offset from, Offset to, Paint paint, ArrowHead head) {
    switch (head) {
      case ArrowHead.filled:
        _drawFilledTriangleHead(canvas, from, to, paint);
      case ArrowHead.open:
        _drawOpenVHead(canvas, from, to, paint);
      case ArrowHead.openCircle:
        _drawOpenCircleHead(canvas, to, paint);
      case ArrowHead.cross:
        _drawCrossHead(canvas, from, to, paint);
      case ArrowHead.triangle:
        _drawHollowTriangleHead(canvas, from, to, paint);
      case ArrowHead.filledDiamond:
        _drawDiamondHead(canvas, from, to, paint, filled: true);
      case ArrowHead.hollowDiamond:
        _drawDiamondHead(canvas, from, to, paint, filled: false);
      case ArrowHead.square:
        _drawSquareHead(canvas, from, to, paint);
      case ArrowHead.bracket:
        _drawBracketHead(canvas, from, to, paint);
      case ArrowHead.plus:
        _drawPlusHead(canvas, from, to, paint);
      case ArrowHead.caret:
        _drawCaretHead(canvas, from, to, paint);
    }
  }

  void _drawSquareHead(Canvas canvas, Offset from, Offset to, Paint paint) {
    const half = _arrowSquareSide / 2;
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    final cx = to.dx - half * math.cos(angle);
    final cy = to.dy - half * math.sin(angle);
    final perp = angle + math.pi / 2;
    final ax = half * math.cos(angle);
    final ay = half * math.sin(angle);
    final px = half * math.cos(perp);
    final py = half * math.sin(perp);
    final p1 = Offset(cx - ax - px, cy - ay - py);
    final p2 = Offset(cx + ax - px, cy + ay - py);
    final p3 = Offset(cx + ax + px, cy + ay + py);
    final p4 = Offset(cx - ax + px, cy - ay + py);
    final path = Path()
      ..moveTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..lineTo(p3.dx, p3.dy)
      ..lineTo(p4.dx, p4.dy)
      ..close();
    final stroke = Paint()
      ..color = paint.color
      ..strokeWidth = paint.strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, stroke);
  }

  void _drawBracketHead(Canvas canvas, Offset from, Offset to, Paint paint) {
    // Bracket opens AWAY from the arrow direction: spine perpendicular to the
    // line at the tip, two short prongs extending back toward the tail.
    const halfTall = _arrowBracketTall / 2;
    const deep = _arrowBracketDeep;
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    final perp = angle + math.pi / 2;
    final spineTop = Offset(
      to.dx + halfTall * math.cos(perp),
      to.dy + halfTall * math.sin(perp),
    );
    final spineBot = Offset(
      to.dx - halfTall * math.cos(perp),
      to.dy - halfTall * math.sin(perp),
    );
    final prongTop = Offset(
      spineTop.dx - deep * math.cos(angle),
      spineTop.dy - deep * math.sin(angle),
    );
    final prongBot = Offset(
      spineBot.dx - deep * math.cos(angle),
      spineBot.dy - deep * math.sin(angle),
    );
    canvas.drawLine(spineTop, spineBot, paint);
    canvas.drawLine(spineTop, prongTop, paint);
    canvas.drawLine(spineBot, prongBot, paint);
  }

  void _drawPlusHead(Canvas canvas, Offset from, Offset to, Paint paint) {
    const half = _arrowPlusLength / 2;
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    final perp = angle + math.pi / 2;
    final cx = to.dx - half * math.cos(angle);
    final cy = to.dy - half * math.sin(angle);
    final ax = half * math.cos(angle);
    final ay = half * math.sin(angle);
    final px = half * math.cos(perp);
    final py = half * math.sin(perp);
    canvas.drawLine(
      Offset(cx - ax, cy - ay),
      Offset(cx + ax, cy + ay),
      paint,
    );
    canvas.drawLine(
      Offset(cx - px, cy - py),
      Offset(cx + px, cy + py),
      paint,
    );
  }

  void _drawCaretHead(Canvas canvas, Offset from, Offset to, Paint paint) {
    // Vertex sits at the tip; legs splay back along the arrow.
    const leg = _arrowCaretLeg;
    const halfAngle = _arrowCaretHalfAngle;
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    final back = angle + math.pi;
    final p1 = Offset(
      to.dx + leg * math.cos(back - halfAngle),
      to.dy + leg * math.sin(back - halfAngle),
    );
    final p2 = Offset(
      to.dx + leg * math.cos(back + halfAngle),
      to.dy + leg * math.sin(back + halfAngle),
    );
    canvas.drawLine(to, p1, paint);
    canvas.drawLine(to, p2, paint);
  }

  void _drawHollowTriangleHead(
      Canvas canvas, Offset from, Offset to, Paint paint) {
    final length = _arrowHeadLength + 4;
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    final p1 = Offset(
      to.dx - length * math.cos(angle - _arrowHeadAngle),
      to.dy - length * math.sin(angle - _arrowHeadAngle),
    );
    final p2 = Offset(
      to.dx - length * math.cos(angle + _arrowHeadAngle),
      to.dy - length * math.sin(angle + _arrowHeadAngle),
    );
    final path = Path()
      ..moveTo(to.dx, to.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    final fill = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fill);
    final stroke = Paint()
      ..color = paint.color
      ..strokeWidth = paint.strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, stroke);
  }

  void _drawDiamondHead(Canvas canvas, Offset from, Offset to, Paint paint,
      {required bool filled}) {
    final length = _arrowHeadLength + 2;
    final halfWidth = 5.0;
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    final tip = to;
    final baseCenter = Offset(
      to.dx - length * math.cos(angle),
      to.dy - length * math.sin(angle),
    );
    final tail = Offset(
      to.dx - 2 * length * math.cos(angle),
      to.dy - 2 * length * math.sin(angle),
    );
    final perp = angle + math.pi / 2;
    final p1 = Offset(
      baseCenter.dx + halfWidth * math.cos(perp),
      baseCenter.dy + halfWidth * math.sin(perp),
    );
    final p2 = Offset(
      baseCenter.dx - halfWidth * math.cos(perp),
      baseCenter.dy - halfWidth * math.sin(perp),
    );
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(tail.dx, tail.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    final fillColor = filled ? paint.color : const Color(0xFFFFFFFF);
    final fill = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fill);
    final stroke = Paint()
      ..color = paint.color
      ..strokeWidth = paint.strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path, stroke);
  }

  void _drawOpenVHead(Canvas canvas, Offset from, Offset to, Paint paint) {
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    final p1 = Offset(
      to.dx - _arrowHeadLength * math.cos(angle - _arrowHeadAngle),
      to.dy - _arrowHeadLength * math.sin(angle - _arrowHeadAngle),
    );
    final p2 = Offset(
      to.dx - _arrowHeadLength * math.cos(angle + _arrowHeadAngle),
      to.dy - _arrowHeadLength * math.sin(angle + _arrowHeadAngle),
    );
    canvas.drawLine(to, p1, paint);
    canvas.drawLine(to, p2, paint);
  }

  /// PlantUML's standard head: a triangle with a notched back.
  void _drawFilledTriangleHead(
      Canvas canvas, Offset from, Offset to, Paint paint) {
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    final along = Offset(math.cos(angle), math.sin(angle));
    final across = Offset(-along.dy, along.dx);
    final path = Path()
      ..addPolygon([
        to,
        to - along * _arrowHeadLength + across * 4,
        to - along * 6,
        to - along * _arrowHeadLength - across * 4,
      ], true);
    canvas.drawPath(path, Paint()..color = paint.color);
    canvas.drawPath(
        path,
        Paint()
          ..color = paint.color
          ..strokeWidth = 1
          ..style = PaintingStyle.stroke);
  }

  void _drawOpenCircleHead(Canvas canvas, Offset to, Paint paint) {
    final fill = Paint()
      ..color = paint.color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(to, _arrowCircleRadius, fill);
  }

  void _drawCrossHead(Canvas canvas, Offset from, Offset to, Paint paint) {
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    const half = _arrowCrossLength / 2;
    final perp = angle + math.pi / 2;
    final dx = half * math.cos(angle);
    final dy = half * math.sin(angle);
    final px = half * math.cos(perp);
    final py = half * math.sin(perp);
    final a1 = Offset(to.dx - dx - px, to.dy - dy - py);
    final a2 = Offset(to.dx + dx + px, to.dy + dy + py);
    final b1 = Offset(to.dx - dx + px, to.dy - dy + py);
    final b2 = Offset(to.dx + dx - px, to.dy + dy - py);
    canvas.drawLine(a1, a2, paint);
    canvas.drawLine(b1, b2, paint);
  }

  static const _arrowCircleRadius = 4.0;
  static const _arrowCrossLength = 8.0;
  static const _arrowSquareSide = 8.0;
  static const _arrowBracketTall = 10.0;
  static const _arrowBracketDeep = 6.0;
  static const _arrowPlusLength = 10.0;
  static const _arrowCaretLeg = 8.0;
  static const _arrowCaretHalfAngle = math.pi / 6; // 60-degree opening
}
