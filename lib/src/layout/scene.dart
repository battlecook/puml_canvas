import 'package:flutter/painting.dart';

import '../ast/diagram.dart';

class Scene {
  final Size size;
  final List<SceneShape> shapes;
  final Color? background;

  /// Factor to draw [shapes] with; [size] includes it.
  final double scale;

  /// Whether to draw uneven lines.
  final bool handwritten;

  const Scene({
    required this.size,
    required this.shapes,
    this.background,
    this.scale = 1,
    this.handwritten = false,
  });

  static const empty = Scene(size: Size.zero, shapes: []);
}

sealed class SceneShape {
  /// How far down and to the right the shadow lies; 0 draws none.
  final double shadow;
  const SceneShape({this.shadow = 0});
}

class SceneBox extends SceneShape {
  final Rect rect;
  final String? label;
  final TextStyle textStyle;
  final Color fill;
  final Color stroke;
  final double strokeWidth;
  final double cornerRadius;

  /// Cuts the bottom-right corner by this much, as on frame title tabs.
  final double notch;

  /// Distance of the label from the left; centred when null.
  final double? labelInset;

  const SceneBox({
    super.shadow,
    this.cornerRadius = 0,
    this.notch = 0,
    this.labelInset,
    required this.rect,
    this.label,
    required this.textStyle,
    this.fill = const Color(0xFFFFFFFF),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
  });
}

class SceneNote extends SceneShape {
  final Rect rect;
  final String text;
  final TextStyle textStyle;
  final Color fill;
  final Color stroke;
  final double strokeWidth;
  final double foldSize;

  /// Of the corners that are not folded.
  final double cornerRadius;

  const SceneNote({
    super.shadow,
    required this.rect,
    required this.text,
    required this.textStyle,
    this.fill = const Color(0xFFFEF9C3),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
    this.foldSize = 8.0,
    this.cornerRadius = 0,
  });
}

class SceneText extends SceneShape {
  final Offset offset;
  final String text;
  final TextStyle textStyle;
  final double maxWidth;

  const SceneText({
    required this.offset,
    required this.text,
    required this.textStyle,
    this.maxWidth = double.infinity,
  });
}

class SceneSymbol extends SceneShape {
  final Rect rect;
  final String label;
  final TextStyle labelStyle;
  final ParticipantKind kind;
  final Color fill;
  final Color stroke;
  final double strokeWidth;

  /// Variant of the actor: `awesome`, `hollow`, or null for the stick figure.
  final String? style;

  /// Puts the label above the icon, as at the foot of a life line.
  final bool labelOnTop;

  const SceneSymbol({
    super.shadow,
    required this.rect,
    required this.label,
    required this.labelStyle,
    required this.kind,
    this.fill = const Color(0xFFFFFFFF),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
    this.style,
    this.labelOnTop = false,
  });
}

class SceneEllipse extends SceneShape {
  final Rect rect;
  final String label;
  final TextStyle textStyle;
  final Color fill;
  final Color stroke;
  final double strokeWidth;

  const SceneEllipse({
    super.shadow,
    required this.rect,
    required this.label,
    required this.textStyle,
    this.fill = const Color(0xFFFFFFFF),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
  });
}

class SceneDiamond extends SceneShape {
  final Rect rect;

  /// When set, the left and right corners are only this deep, which turns
  /// the diamond into the flat hexagon used for conditions.
  final double? cornerDepth;
  final String? label;
  final TextStyle textStyle;
  final Color fill;
  final Color stroke;
  final double strokeWidth;

  const SceneDiamond({
    super.shadow,
    required this.rect,
    this.cornerDepth,
    this.label,
    required this.textStyle,
    this.fill = const Color(0xFFFFFFFF),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
  });
}

/// Upright isoceles triangle inscribed in [rect] with its apex at the top
/// midpoint. Used by the class layout to draw the package-private visibility
/// glyph (hollow or filled blue triangle) on class members.
class SceneTriangle extends SceneShape {
  final Rect rect;
  final Color fill;
  final Color stroke;
  final double strokeWidth;

  const SceneTriangle({
    required this.rect,
    this.fill = const Color(0x00000000),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
  });
}

class SceneCircle extends SceneShape {
  final Offset center;
  final double radius;
  final Color fill;
  final Color stroke;
  final double strokeWidth;
  final bool ring;

  const SceneCircle({
    super.shadow,
    required this.center,
    required this.radius,
    this.fill = const Color(0xFF000000),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
    this.ring = false,
  });
}

class SceneRoundedBox extends SceneShape {
  final Rect rect;
  final String? label;
  final TextStyle textStyle;
  final Color fill;
  final Color stroke;
  final double strokeWidth;
  final double cornerRadius;

  const SceneRoundedBox({
    super.shadow,
    required this.rect,
    this.label,
    required this.textStyle,
    this.fill = const Color(0xFFFFFFFF),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
    this.cornerRadius = 8.0,
  });
}

/// Letter in a circle, in front of the name of a class.
class SceneSpot extends SceneShape {
  final Offset center;
  final double radius;
  final String letter;
  final Color fill;
  final Color stroke;

  /// Of the letter.
  final Color ink;

  /// Of the letter; null fits it to the circle.
  final double? fontSize;

  const SceneSpot({
    required this.center,
    required this.radius,
    required this.letter,
    required this.fill,
    this.stroke = const Color(0xFF000000),
    this.ink = const Color(0xFF000000),
    this.fontSize,
  });
}

class SceneLine extends SceneShape {
  final Offset from;
  final Offset to;
  final bool dashed;
  final ArrowHead? head;
  final bool headAtFrom;
  final String? label;
  final TextStyle? labelStyle;
  final Color stroke;
  final double strokeWidth;

  /// Lengths of dashes and of the gaps between them when [dashed].
  final (double, double) dash;

  /// Distance of the label from the left end; null centres it.
  final double? labelInset;

  const SceneLine({
    this.dash = (6, 4),
    this.labelInset,
    required this.from,
    required this.to,
    this.dashed = false,
    this.head = ArrowHead.filled,
    this.headAtFrom = false,
    this.label,
    this.labelStyle,
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
  });
}

/// The part of [shape] inside [rect], such as a frame that goes on on the
/// next page.
class SceneClip extends SceneShape {
  final Rect rect;
  final SceneShape shape;

  const SceneClip({required this.rect, required this.shape});
}

/// Free-form outline or line.
class ScenePath extends SceneShape {
  final Path path;
  final Color fill;
  final Color stroke;
  final double strokeWidth;

  /// Lengths of dashes and gaps; null draws a solid line.
  final (double, double)? dash;

  const ScenePath({
    super.shadow,
    required this.path,
    this.fill = const Color(0x00000000),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
    this.dash,
  });
}

/// Closed or open run of straight segments.
class ScenePolygon extends SceneShape {
  final List<Offset> points;
  final bool closed;
  final Color fill;
  final Color stroke;
  final double strokeWidth;

  const ScenePolygon({
    super.shadow,
    required this.points,
    this.closed = true,
    this.fill = const Color(0x00000000),
    this.stroke = const Color(0xFF000000),
    this.strokeWidth = 1.0,
  });
}
