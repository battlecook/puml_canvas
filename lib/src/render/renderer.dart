import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../layout/scene.dart';
import '../layout/text_measurer.dart';
import '../text/inline_markup.dart';

class Renderer {
  static const _arrowHeadLength = 10.0;
  static const _arrowHeadAngle = 0.5;
  static const _dashOn = 6.0;
  static const _dashOff = 4.0;

  /// Family used for text that does not name one itself. Null keeps the
  /// platform default. Pass the same family to [FlutterTextMeasurer].
  final String? fontFamily;

  const Renderer({this.fontFamily});

  TextSpan _span(String text, TextStyle style) =>
      parseInlineMarkup(text, withDefaultFont(style, fontFamily));

  void render(Canvas canvas, Scene scene) {
    final bg = scene.background;
    if (bg != null) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, scene.size.width, scene.size.height),
        Paint()
          ..color = bg
          ..style = PaintingStyle.fill,
      );
    }
    if (scene.scale != 1) canvas.scale(scene.scale);
    for (final shape in scene.shapes) {
      switch (shape) {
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

  void _drawPath(Canvas canvas, ScenePath p) {
    if (p.fill.a > 0) canvas.drawPath(p.path, Paint()..color = p.fill);
    if (p.stroke.a == 0 || p.strokeWidth <= 0) return;
    final paint = Paint()
      ..color = p.stroke
      ..strokeWidth = p.strokeWidth
      ..style = PaintingStyle.stroke;
    if (p.dash case (final on, final off)?) {
      for (final metric in p.path.computeMetrics()) {
        for (var at = 0.0; at < metric.length; at += on + off) {
          canvas.drawPath(metric.extractPath(at, at + on), paint);
        }
      }
    } else {
      canvas.drawPath(p.path, paint);
    }
  }

  void _drawPolygon(Canvas canvas, ScenePolygon p) {
    if (p.points.isEmpty) return;
    final path = Path()..addPolygon(p.points, p.closed);
    if (p.fill.a > 0) canvas.drawPath(path, Paint()..color = p.fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = p.stroke
        ..strokeWidth = p.strokeWidth
        ..style = PaintingStyle.stroke,
    );
  }

  void _drawSpot(Canvas canvas, SceneSpot s) {
    canvas
      ..drawCircle(s.center, s.radius, Paint()..color = s.fill)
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
              color: const Color(0xFF000000),
              fontSize: s.radius * 1.55,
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
    if (d.fill.a > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = d.fill
          ..style = PaintingStyle.fill,
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = d.stroke
        ..strokeWidth = d.strokeWidth
        ..style = PaintingStyle.stroke,
    );
    final label = d.label;
    if (label != null && label.isNotEmpty) {
      final painter = TextPainter(
        text: _span(label, d.textStyle),
        textDirection: TextDirection.ltr,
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
    if (t.fill.a > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = t.fill
          ..style = PaintingStyle.fill,
      );
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = t.stroke
        ..strokeWidth = t.strokeWidth
        ..style = PaintingStyle.stroke,
    );
  }

  void _drawCircle(Canvas canvas, SceneCircle c) {
    if (c.ring) {
      canvas.drawCircle(
        c.center,
        c.radius,
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        c.center,
        c.radius,
        Paint()
          ..color = c.stroke
          ..strokeWidth = c.strokeWidth
          ..style = PaintingStyle.stroke,
      );
      canvas.drawCircle(
        c.center,
        c.radius * 0.55,
        Paint()
          ..color = c.fill
          ..style = PaintingStyle.fill,
      );
    } else {
      canvas.drawCircle(
        c.center,
        c.radius,
        Paint()
          ..color = c.fill
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        c.center,
        c.radius,
        Paint()
          ..color = c.stroke
          ..strokeWidth = c.strokeWidth
          ..style = PaintingStyle.stroke,
      );
    }
  }

  void _drawRoundedBox(Canvas canvas, SceneRoundedBox b) {
    final rrect =
        RRect.fromRectAndRadius(b.rect, Radius.circular(b.cornerRadius));
    if (b.fill.a > 0) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = b.fill
          ..style = PaintingStyle.fill,
      );
    }
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = b.stroke
        ..strokeWidth = b.strokeWidth
        ..style = PaintingStyle.stroke,
    );
    final label = b.label;
    if (label != null && label.isNotEmpty) {
      final painter = TextPainter(
        text: _span(label, b.textStyle),
        textDirection: TextDirection.ltr,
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
    final fill = Paint()..color = s.fill;
    final stroke = Paint()
      ..color = s.stroke
      ..strokeWidth = s.strokeWidth
      ..style = PaintingStyle.stroke;
    void draw(Path path, {bool filled = true}) {
      if (filled) canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    }

    final label = TextPainter(
      text: _span(s.label, s.labelStyle),
      textDirection: TextDirection.ltr,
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
        canvas.drawPath(arrow, Paint()..color = s.stroke);
        canvas.drawPath(arrow, stroke);
      case ParticipantKind.entity:
        draw(Path()
          ..addOval(Rect.fromCircle(center: const Offset(0, 16), radius: 12)));
        draw(
            Path()
              ..moveTo(-12, 30)
              ..lineTo(12, 30),
            filled: false);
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
            filled: false);
    }
    canvas.restore();
  }

  void _drawActor(void Function(Path, {bool filled}) draw, String? style) {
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

  void _drawQueue(void Function(Path, {bool filled}) draw, Rect r) {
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
        filled: false);
  }

  void _drawText(Canvas canvas, SceneText text) {
    final painter = TextPainter(
      text: _span(text.text, text.textStyle),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: text.maxWidth);
    painter.paint(canvas, text.offset);
  }

  void _drawNote(Canvas canvas, SceneNote note) {
    final r = note.rect;
    final fold = note.foldSize.clamp(0.0, math.min(r.width, r.height) / 2);

    final path = Path()
      ..moveTo(r.left, r.top)
      ..lineTo(r.right - fold, r.top)
      ..lineTo(r.right, r.top + fold)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = note.fill
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = note.stroke
        ..strokeWidth = note.strokeWidth
        ..style = PaintingStyle.stroke,
    );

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

    final painter = TextPainter(
      text: _span(note.text, note.textStyle),
      textDirection: TextDirection.ltr,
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
      outline.addPolygon([
        r.topLeft,
        r.topRight,
        r.bottomRight.translate(0, -box.notch),
        r.bottomRight.translate(-box.notch, 0),
        r.bottomLeft,
      ], true);
    } else {
      outline.addRRect(
          RRect.fromRectAndRadius(r, Radius.circular(box.cornerRadius)));
    }
    if (box.fill.a > 0) {
      final fillPaint = Paint()
        ..color = box.fill
        ..style = PaintingStyle.fill;
      canvas.drawPath(outline, fillPaint);
    }
    final strokePaint = Paint()
      ..color = box.stroke
      ..strokeWidth = box.strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawPath(outline, strokePaint);

    final label = box.label;
    if (label != null && label.isNotEmpty) {
      final painter = TextPainter(
        text: _span(label, box.textStyle),
        textDirection: TextDirection.ltr,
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
    if (ellipse.fill.a > 0) {
      final fillPaint = Paint()
        ..color = ellipse.fill
        ..style = PaintingStyle.fill;
      canvas.drawOval(ellipse.rect, fillPaint);
    }
    final strokePaint = Paint()
      ..color = ellipse.stroke
      ..strokeWidth = ellipse.strokeWidth
      ..style = PaintingStyle.stroke;
    canvas.drawOval(ellipse.rect, strokePaint);

    if (ellipse.label.isNotEmpty) {
      final painter = TextPainter(
        text: _span(ellipse.label, ellipse.textStyle),
        textDirection: TextDirection.ltr,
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
    final paint = Paint()
      ..color = line.stroke
      ..strokeWidth = line.strokeWidth
      ..style = PaintingStyle.stroke;

    if (line.dashed) {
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
      final painter = TextPainter(
        text: _span(label, style),
        textDirection: TextDirection.ltr,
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
