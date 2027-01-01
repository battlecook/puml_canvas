import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';

/// Pen and brush of one element.
class ShapeInk {
  final Color fill;
  final Color stroke;
  final double strokeWidth;
  final (double, double)? dash;
  final double shadow;

  const ShapeInk(this.fill, this.stroke, this.strokeWidth,
      [this.dash, this.shadow = 0]);
}

/// Outline of an element, and the lines drawn on top of it.
typedef ElementOutline = ({Path outline, Path? details});

/// Kinds drawn as a small picture with the label next to it.
bool isIcon(ElementKind kind) => switch (kind) {
      ElementKind.actor ||
      ElementKind.boundary ||
      ElementKind.circle ||
      ElementKind.control ||
      ElementKind.entity ||
      ElementKind.interface ||
      ElementKind.port ||
      ElementKind.portIn ||
      ElementKind.portOut ||
      ElementKind.start ||
      ElementKind.end ||
      ElementKind.branch ||
      ElementKind.diamond ||
      ElementKind.lollipop ||
      ElementKind.fork ||
      ElementKind.history ||
      ElementKind.deepHistory ||
      ElementKind.entryPoint ||
      ElementKind.exitPoint ||
      ElementKind.expansionInput ||
      ElementKind.expansionOutput ||
      ElementKind.point ||
      ElementKind.syncBar =>
        true,
      _ => false,
    };

/// Room between the border of a childless element and its label.
EdgeInsets labelInsets(ElementKind kind) => switch (kind) {
      ElementKind.action => const EdgeInsets.fromLTRB(10, 10, 20, 10),
      ElementKind.artifact => const EdgeInsets.fromLTRB(10, 13, 20, 10),
      ElementKind.card =>
        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      ElementKind.cloud => const EdgeInsets.all(15),
      ElementKind.collections => const EdgeInsets.fromLTRB(8, 8, 12, 12),
      ElementKind.component ||
      ElementKind.frame ||
      ElementKind.node =>
        const EdgeInsets.fromLTRB(15, 20, 25, 10),
      ElementKind.database => const EdgeInsets.fromLTRB(10, 24, 10, 5),
      ElementKind.folder => const EdgeInsets.fromLTRB(10, 28, 20, 10),
      ElementKind.hexagon ||
      ElementKind.process =>
        const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      ElementKind.label => EdgeInsets.zero,
      ElementKind.package => const EdgeInsets.fromLTRB(10, 3, 32, 20),
      ElementKind.queue => const EdgeInsets.fromLTRB(5, 5, 15, 5),
      ElementKind.stack =>
        const EdgeInsets.symmetric(horizontal: 25, vertical: 10),
      ElementKind.sdlReceive => const EdgeInsets.fromLTRB(21, 20, 31, 10),
      _ => const EdgeInsets.all(10),
    };

/// Radius of the head of a person whose body has the size [body].
double personHead(Size body) => 0.21 * math.sqrt(body.width * body.height);

/// Placement of the title of a container: distance from the top border and
/// free room below it, before the content starts.
({double top, double below}) titleRoom(ElementKind kind) => switch (kind) {
      ElementKind.component || ElementKind.cloud || ElementKind.stack => (
          top: 13.5,
          below: 13
        ),
      ElementKind.database => (top: 22.5, below: 19),
      ElementKind.node => (top: 13.5, below: 22),
      ElementKind.storage => (top: 7.5, below: 19),
      _ => (top: 2.5, below: 24),
    };

/// True when a container shows its title in a tab at the left.
bool hasTab(ElementKind kind) =>
    kind == ElementKind.package ||
    kind == ElementKind.folder ||
    kind == ElementKind.frame;

/// Draws an element into [r]. [tab] is the size of the title of containers
/// with a tab, null for childless elements.
ElementOutline elementOutline(ElementKind kind, Rect r,
    {Size? tab, bool container = false, double radius = 2.5, double cut = 0}) {
  Path polygon(List<Offset> points) => Path()..addPolygon(points, true);
  final rounded = cut > 0
      ? polygon([
          Offset(r.left + cut, r.top),
          Offset(r.right - cut, r.top),
          Offset(r.right, r.top + cut),
          Offset(r.right, r.bottom - cut),
          Offset(r.right - cut, r.bottom),
          Offset(r.left + cut, r.bottom),
          Offset(r.left, r.bottom - cut),
          Offset(r.left, r.top + cut),
        ])
      : (Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius))));

  switch (kind) {
    case ElementKind.action:
      final d = math.min(10.0, r.width / 4);
      return (
        outline: polygon([
          r.topLeft,
          Offset(r.right - d, r.top),
          r.centerRight,
          Offset(r.right - d, r.bottom),
          r.bottomLeft,
        ]),
        details: null
      );
    case ElementKind.process:
      final d = math.min(10.0, r.width / 4);
      return (
        outline: polygon([
          r.topLeft,
          Offset(r.right - d, r.top),
          r.centerRight,
          Offset(r.right - d, r.bottom),
          r.bottomLeft,
          Offset(r.left + d, r.center.dy),
        ]),
        details: null
      );
    case ElementKind.hexagon:
      final d = container ? r.width / 8 : math.min(10.0, r.width / 4);
      return (
        outline: polygon([
          Offset(r.left + d, r.top),
          Offset(r.right - d, r.top),
          r.centerRight,
          Offset(r.right - d, r.bottom),
          Offset(r.left + d, r.bottom),
          r.centerLeft,
        ]),
        details: null
      );
    case ElementKind.artifact:
      final p = Offset(r.right - 17, r.top + 5);
      return (
        outline: rounded,
        details: Path()
          ..addPolygon([
            p,
            p + const Offset(0, 14),
            p + const Offset(12, 14),
            p + const Offset(12, 6),
            p + const Offset(6, 0),
          ], true)
          ..addPolygon([
            p + const Offset(6, 0),
            p + const Offset(6, 6),
            p + const Offset(12, 6),
          ], false)
      );
    case ElementKind.component:
      final p = Offset(r.right - 20, r.top + 5);
      return (
        outline: rounded,
        details: Path()
          ..addRect(p & const Size(15, 10))
          ..addRect(p + const Offset(-2, 2) & const Size(4, 2))
          ..addRect(p + const Offset(-2, 6) & const Size(4, 2))
      );
    case ElementKind.card:
      return (
        outline: rounded,
        details: container && tab != null
            ? (Path()
              ..moveTo(r.left, r.top + tab.height + 4)
              ..lineTo(r.right, r.top + tab.height + 4))
            : null
      );
    case ElementKind.cloud:
      return (outline: _cloud(r), details: null);
    case ElementKind.collections:
      final back = Rect.fromLTRB(r.left + 4, r.top + 4, r.right, r.bottom);
      final front = Rect.fromLTRB(r.left, r.top, r.right - 4, r.bottom - 4);
      return (
        outline: Path()
          ..addRect(front)
          ..addPolygon([
            Offset(front.right, back.top),
            back.topRight,
            back.bottomRight,
            back.bottomLeft,
            Offset(back.left, front.bottom),
            front.bottomRight,
          ], true),
        details: null
      );
    case ElementKind.database:
      final oval = Rect.fromLTWH(r.left, r.top, r.width, 20);
      return (
        outline: Path()
          ..moveTo(r.left, r.top + 10)
          ..arcTo(oval, math.pi, math.pi, false)
          ..lineTo(r.right, r.bottom - 10)
          ..arcTo(Rect.fromLTWH(r.left, r.bottom - 20, r.width, 20), 0, math.pi,
              false)
          ..close(),
        details: Path()..addArc(oval, 0, math.pi)
      );
    case ElementKind.file:
      final fold = Offset(r.right - 10, r.top + 10);
      return (
        outline: Path()
          ..moveTo(r.left, r.top + 2.5)
          ..arcToPoint(Offset(r.left + 2.5, r.top),
              radius: const Radius.circular(2.5))
          ..lineTo(fold.dx, r.top)
          ..lineTo(r.right, fold.dy)
          ..lineTo(r.right, r.bottom - 2.5)
          ..arcToPoint(Offset(r.right - 2.5, r.bottom),
              radius: const Radius.circular(2.5))
          ..lineTo(r.left + 2.5, r.bottom)
          ..arcToPoint(Offset(r.left, r.bottom - 2.5),
              radius: const Radius.circular(2.5))
          ..close(),
        details: Path()
          ..moveTo(fold.dx, r.top)
          ..lineTo(fold.dx, fold.dy)
          ..lineTo(r.right, fold.dy)
      );
    case ElementKind.folder || ElementKind.package:
      final width = tab == null ? 46.0 : tab.width + 7;
      final height = tab == null ? 21.0 : tab.height + 6;
      final slope = math.min(r.right - 1, r.left + width + 7);
      final round = math.max(0.0, math.min(radius, (r.height - height) / 2));
      final corner = Radius.circular(round);
      return (
        outline: Path()
          ..moveTo(r.left, r.top + round)
          ..arcToPoint(Offset(r.left + round, r.top), radius: corner)
          ..lineTo(r.left + width - 2, r.top)
          ..quadraticBezierTo(
              r.left + width, r.top, r.left + width + 1, r.top + 3)
          ..lineTo(slope, r.top + height)
          ..lineTo(r.right - round, r.top + height)
          ..arcToPoint(Offset(r.right, r.top + height + round), radius: corner)
          ..lineTo(r.right, r.bottom - round)
          ..arcToPoint(Offset(r.right - round, r.bottom), radius: corner)
          ..lineTo(r.left + round, r.bottom)
          ..arcToPoint(Offset(r.left, r.bottom - round), radius: corner)
          ..close(),
        details: Path()
          ..moveTo(r.left, r.top + height)
          ..lineTo(slope, r.top + height)
      );
    case ElementKind.frame:
      final width = tab == null ? r.width / 3 : tab.width + 10;
      final height = tab == null ? 12.0 : tab.height + 3;
      final cut = tab == null ? 7.0 : 10.0;
      return (
        outline: rounded,
        details: Path()
          ..moveTo(r.left + width, r.top)
          ..lineTo(r.left + width, r.top + height - cut)
          ..lineTo(r.left + width - cut, r.top + height)
          ..lineTo(r.left, r.top + height)
      );
    case ElementKind.node:
      final front = Offset(r.right - 10, r.top + 10);
      return (
        outline: polygon([
          Offset(r.left, r.top + 10),
          Offset(r.left + 10, r.top),
          r.topRight,
          Offset(r.right, r.bottom - 10),
          Offset(r.right - 10, r.bottom),
          r.bottomLeft,
        ]),
        details: Path()
          ..moveTo(r.left, front.dy)
          ..lineTo(front.dx, front.dy)
          ..lineTo(r.right, r.top)
          ..moveTo(front.dx, front.dy)
          ..lineTo(front.dx, r.bottom)
      );
    case ElementKind.person:
      // Solves [personHead] for the height of both together.
      final k = 0.21 * 0.21 * r.width;
      final round = math.sqrt(k * k + k * r.height) - k;
      final head = Rect.fromCircle(
          center: Offset(r.center.dx, r.top + round), radius: round);
      return (
        outline: Path()
          ..addOval(head)
          ..addRRect(RRect.fromLTRBR(
              r.left, head.bottom, r.right, r.bottom, Radius.circular(round))),
        details: null
      );
    case ElementKind.queue:
      final cap = Rect.fromLTWH(r.right - 10, r.top, 10, r.height);
      return (
        outline: Path()
          ..moveTo(r.right - 5, r.top)
          ..arcTo(cap, -math.pi / 2, math.pi, false)
          ..lineTo(r.left + 5, r.bottom)
          ..arcTo(Rect.fromLTWH(r.left, r.top, 10, r.height), math.pi / 2,
              math.pi, false)
          ..close(),
        details: Path()..addArc(cap, math.pi / 2, math.pi)
      );
    case ElementKind.stack:
      const round = Radius.circular(2.5);
      final left = r.left + 15, right = r.right - 15;
      return (
        outline: Path()
          ..moveTo(left, r.top)
          ..lineTo(left, r.bottom - 2.5)
          ..arcToPoint(Offset(left + 2.5, r.bottom),
              radius: round, clockwise: false)
          ..lineTo(right - 2.5, r.bottom)
          ..arcToPoint(Offset(right, r.bottom - 2.5),
              radius: round, clockwise: false)
          ..lineTo(right, r.top),
        details: Path()
          ..moveTo(r.left, r.top)
          ..lineTo(left, r.top)
          ..moveTo(right, r.top)
          ..lineTo(r.right, r.top)
      );
    case ElementKind.storage:
      return (
        outline: Path()
          ..addRRect(RRect.fromRectXY(
              r, math.min(35, r.width / 2), math.min(35, r.height / 2))),
        details: null
      );
    case ElementKind.usecase:
      return (outline: Path()..addOval(r), details: null);
    case ElementKind.sdlReceive:
      final width = r.width / 3;
      return (
        outline: Path()
          ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(12.5))),
        details: Path()
          ..moveTo(r.left + width, r.top)
          ..lineTo(r.left + width, r.top + 5)
          ..lineTo(r.left + width - 7, r.top + 12)
          ..lineTo(r.left, r.top + 12)
      );
    case ElementKind.activity:
      return (
        outline: Path()
          ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(12.5))),
        details: null
      );
    default:
      return (outline: rounded, details: null);
  }
}

Path _cloud(Rect r) {
  // Uneven bumps along the sides of a smaller box, which curve outwards.
  final inner = Rect.fromLTRB(
    r.left + math.min(8, r.width * 0.2),
    r.top + math.min(8, r.height * 0.2),
    r.right - math.min(8, r.width * 0.2),
    r.bottom - math.min(8, r.height * 0.2),
  );
  final corners = [
    inner.topLeft,
    inner.topRight,
    inner.bottomRight,
    inner.bottomLeft,
    inner.topLeft,
  ];
  var n = 0;
  // The same cloud looks the same every time.
  double uneven(double size) => math.sin(++n * 12.9898 + r.width) * size;
  var from = inner.topLeft;
  final path = Path()..moveTo(from.dx, from.dy);
  for (var side = 0; side < 4; side++) {
    final a = corners[side], b = corners[side + 1];
    final length = (b - a).distance;
    final count = math.max(2, (length / 12.5).round());
    final along = (b - a) / length;
    final outward = Offset(along.dy, -along.dx);
    final bulge = count == 2 ? 6.5 : 3.0;
    for (var i = 1; i <= count; i++) {
      final t = i / count;
      final to = i == count
          ? b
          : a +
              along * (length * t + uneven(1)) +
              outward * (4 * t * (1 - t) * bulge + uneven(1));
      final step = to - from;
      final up = Offset(step.dy, -step.dx) * 0.5;
      final c1 = from + step * 0.29 + up, c2 = from + step * 0.68 + up;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, to.dx, to.dy);
      from = to;
    }
  }
  return path..close();
}

/// Size of the picture of an [isIcon] kind.
Size iconSize(ElementKind kind, String actorStyle) => switch (kind) {
      ElementKind.actor => switch (actorStyle) {
          'awesome' => const Size(56, 62),
          'hollow' => const Size(28, 34),
          _ => const Size(27, 60),
        },
      ElementKind.boundary => const Size(42, 26),
      ElementKind.control => const Size(26, 30),
      ElementKind.entity => const Size(26, 28),
      ElementKind.circle || ElementKind.interface => const Size(18, 18),
      ElementKind.port ||
      ElementKind.portIn ||
      ElementKind.portOut =>
        const Size(12, 12),
      ElementKind.start => const Size(20, 20),
      ElementKind.end => const Size(22, 22),
      ElementKind.branch || ElementKind.diamond => const Size(24, 24),
      ElementKind.lollipop ||
      ElementKind.entryPoint ||
      ElementKind.exitPoint =>
        const Size(12, 12),
      ElementKind.expansionInput ||
      ElementKind.expansionOutput =>
        const Size(48, 12),
      ElementKind.history || ElementKind.deepHistory => const Size(22, 22),
      ElementKind.fork => const Size(80, 8),
      ElementKind.point => const Size(6, 6),
      ElementKind.syncBar => const Size(80, 6),
      _ => Size.zero,
    };

/// Draws the picture of an [isIcon] kind into [r].
ElementOutline iconOutline(ElementKind kind, Rect r, String actorStyle,
    {bool business = false}) {
  final c = r.center;
  switch (kind) {
    case ElementKind.actor:
      if (actorStyle == 'awesome') {
        return (
          outline: Path()
            ..addOval(
                Rect.fromCircle(center: Offset(c.dx, r.top + 17), radius: 16))
            ..addRRect(RRect.fromLTRBAndCorners(
                r.left + 1, r.top + 35, r.right - 1, r.bottom,
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: const Radius.circular(10),
                bottomRight: const Radius.circular(10))),
          details: null
        );
      }
      if (actorStyle == 'hollow') {
        final y = r.top + 12;
        return (
          outline: Path()
            ..addOval(
                Rect.fromCircle(center: Offset(c.dx, r.top + 5), radius: 4.5))
            ..addPolygon([
              Offset(c.dx - 13, y),
              Offset(c.dx + 13, y),
              Offset(c.dx + 13, y + 5),
              Offset(c.dx + 4, y + 5),
              Offset(c.dx + 4, y + 9),
              Offset(c.dx + 12, y + 17),
              Offset(c.dx + 8, y + 21),
              Offset(c.dx, y + 13),
              Offset(c.dx - 8, y + 21),
              Offset(c.dx - 12, y + 17),
              Offset(c.dx - 4, y + 9),
              Offset(c.dx - 4, y + 5),
              Offset(c.dx - 13, y + 5),
            ], true),
          details: null
        );
      }
      final head = Offset(c.dx, r.top + 8.5);
      return (
        outline: Path()..addOval(Rect.fromCircle(center: head, radius: 8)),
        details: Path()
          ..moveTo(c.dx, head.dy + 8)
          ..lineTo(c.dx, head.dy + 35)
          ..moveTo(c.dx - 13, head.dy + 16)
          ..lineTo(c.dx + 13, head.dy + 16)
          ..moveTo(c.dx - 13, head.dy + 50)
          ..lineTo(c.dx, head.dy + 35)
          ..lineTo(c.dx + 13, head.dy + 50)
          ..addPath(
              business
                  ? (Path()
                    ..moveTo(head.dx - 2, head.dy + 7.7)
                    ..lineTo(head.dx + 7.7, head.dy - 2))
                  : Path(),
              Offset.zero)
      );
    case ElementKind.boundary:
      final center = Offset(r.right - 12.5, c.dy);
      return (
        outline: Path()..addOval(Rect.fromCircle(center: center, radius: 12)),
        details: Path()
          ..moveTo(r.left, c.dy - 12)
          ..lineTo(r.left, c.dy + 12)
          ..moveTo(r.left, c.dy)
          ..lineTo(center.dx - 12, c.dy)
      );
    case ElementKind.control:
      final center = Offset(c.dx, r.bottom - 12.5);
      final top = center.translate(0, -12);
      return (
        outline: Path()..addOval(Rect.fromCircle(center: center, radius: 12)),
        details: Path()
          ..moveTo(top.dx + 2, top.dy - 5)
          ..lineTo(top.dx - 4, top.dy)
          ..lineTo(top.dx + 2, top.dy + 5)
      );
    case ElementKind.entity:
      final center = Offset(c.dx, r.top + 12.5);
      return (
        outline: Path()..addOval(Rect.fromCircle(center: center, radius: 12)),
        details: Path()
          ..moveTo(c.dx - 12, center.dy + 14)
          ..lineTo(c.dx + 12, center.dy + 14)
      );
    case ElementKind.branch || ElementKind.diamond:
      return (
        outline: Path()
          ..addPolygon(
              [r.topCenter, r.centerRight, r.bottomCenter, r.centerLeft], true),
        details: null
      );
    case ElementKind.port ||
          ElementKind.portIn ||
          ElementKind.portOut ||
          ElementKind.fork ||
          ElementKind.syncBar:
      return (outline: Path()..addRect(r), details: null);
    case ElementKind.expansionInput || ElementKind.expansionOutput:
      final lines = Path();
      for (var x = r.left + 12; x < r.right - 1; x += 12) {
        lines
          ..moveTo(x, r.top)
          ..lineTo(x, r.bottom);
      }
      return (outline: Path()..addRect(r), details: lines);
    case ElementKind.entryPoint || ElementKind.exitPoint:
      final d = r.width / 2 * math.sqrt1_2;
      return (
        outline: Path()..addOval(r),
        details: kind == ElementKind.entryPoint
            ? null
            : (Path()
              ..moveTo(c.dx - d, c.dy - d)
              ..lineTo(c.dx + d, c.dy + d)
              ..moveTo(c.dx - d, c.dy + d)
              ..lineTo(c.dx + d, c.dy - d))
      );
    case ElementKind.history || ElementKind.deepHistory:
      return (outline: Path()..addOval(r), details: null);
    default:
      return (
        outline: Path()
          ..addOval(Rect.fromCircle(center: c, radius: r.shortestSide / 2 - 1)),
        details: null
      );
  }
}
