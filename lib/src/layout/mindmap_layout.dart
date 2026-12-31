import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_measurer.dart';
import 'tree_style.dart';

const _outer = 10.0;

/// Mind maps (`@startmindmap`).
class MindmapLayout implements DiagramLayout {
  const MindmapLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! MindmapDiagram) {
      throw ArgumentError('MindmapLayout expects MindmapDiagram');
    }
    final inner = wrapWithDecorations(
        _Builder(diagram, measurer).build(), diagram.decorations, measurer);
    if (inner.size.isEmpty) return inner;
    return Scene(
      size: Size(
        (inner.size.width + 2 * _outer).floorToDouble() + 1,
        (inner.size.height + 2 * _outer).floorToDouble() + 1,
      ),
      shapes: [
        for (final shape in inner.shapes) translateShape(shape, _outer, _outer)
      ],
      background: inner.background,
    );
  }
}

/// A node and everything beyond it. The tree grows along the main axis;
/// brothers follow each other along the cross axis.
class _Branch {
  final TreeNode node;
  final double main;
  final List<_Branch> children;

  /// Space the node takes on the cross axis, and that of all its children.
  final double cross;
  late final double beyond;

  /// Middle of the node, from the middle of its brothers.
  var center = 0.0;

  _Branch(this.node, this.children, {required bool vertical})
      : main = vertical ? node.size.height : node.size.width,
        cross = (vertical ? node.size.width : node.size.height) +
            (node.boxless ? 0 : 2 * node.margin) {
    beyond = arrange(children);
  }

  /// Whether this node reaches to where the children of [other] are.
  bool _reaches(_Branch other) => main > other.main + other.node.margin + 0.001;

  /// Puts [items] next to each other and returns how much they take. A short
  /// node may lie beside the children of its brother.
  static double arrange(List<_Branch> items) {
    if (items.isEmpty) return 0;
    var low = double.infinity, high = double.negativeInfinity;
    // Ends of what is placed: a node or its children, and how far it reaches.
    for (final (i, item) in items.indexed) {
      var center = i == 0 ? 0.0 : double.negativeInfinity;
      for (final before in items.take(i)) {
        void after(double a, double b) =>
            center = math.max(center, before.center + (a + b) / 2);
        after(before.cross, item.cross);
        if (before.beyond > 0 && item.beyond > 0) {
          after(before.beyond, item.beyond);
        }
        if (before.beyond > 0 && item._reaches(before)) {
          after(before.beyond, item.cross);
        }
        if (item.beyond > 0 && before._reaches(item)) {
          after(before.cross, item.beyond);
        }
      }
      item.center = center;
      final half = math.max(item.cross, item.beyond) / 2;
      low = math.min(low, center - half);
      high = math.max(high, center + half);
    }
    for (final item in items) {
      item.center -= (low + high) / 2;
    }
    return high - low;
  }
}

class _Builder {
  final MindmapDiagram d;
  final TreeStyles styles;
  final shapes = <SceneShape>[];

  _Builder(this.d, TextMeasurer measurer)
      : styles = TreeStyles(
            'mindmapDiagram',
            d.style,
            (fontSize: 14, margin: 10, corner: 25, arrowThickness: 1),
            measurer);

  bool get _vertical => d.vertical;

  Scene build() {
    var width = 0.0, y = 0.0;
    for (final root in d.roots) {
      final size = _tree(TreeNode(root, styles), y);
      width = math.max(width, size.width);
      y += size.height;
    }
    return Scene(
      size: d.roots.isEmpty ? Size.zero : Size(width + 10, y),
      shapes: shapes,
      background: d.decorations.skin.backgroundColor ?? styles.background,
    );
  }

  Size _tree(TreeNode root, double top) {
    List<_Branch> side(MindmapSide side) => [
          for (final child in root.children)
            if (child.source.side == side) _branch(child)
        ];
    final right = side(MindmapSide.right), left = side(MindmapSide.left);
    final cross = [
      _Branch(root, const [], vertical: _vertical).cross,
      _Branch.arrange(right),
      _Branch.arrange(left)
    ].reduce(math.max);

    _place(root, 0, 0);
    _placeAll(root, right, 0, 1);
    _placeAll(root, left, 0, -1);
    final all = root.all;
    double start(TreeNode n) => _vertical ? n.at.dy : n.at.dx;
    double end(TreeNode n) => _vertical ? n.rect.bottom : n.rect.right;
    final low = all.map(start).reduce(math.min);
    var high = all.map(end).reduce(math.max);
    // Like PlantUML, room for the line of a root without children.
    if (root.children.isEmpty) high += _gap(root, root);
    final shift = _vertical
        ? Offset(cross / 2, top - low)
        : Offset(-low, top + cross / 2);
    for (final node in all) {
      node.at += shift;
    }
    _paint(root, right, left);
    return _vertical ? Size(cross, high - low) : Size(high - low, cross);
  }

  _Branch _branch(TreeNode node) =>
      _Branch(node, [for (final child in node.children) _branch(child)],
          vertical: _vertical);

  double _gap(TreeNode a, TreeNode b) =>
      a.margin + b.margin + (_vertical ? 5 : 30);

  /// [main] is the near end of the node for [sign] 1 and the far end for -1.
  void _place(TreeNode node, double main, double center) {
    final size = node.size;
    node.at = _vertical
        ? Offset(center - size.width / 2, main)
        : Offset(main, center - size.height / 2);
  }

  void _placeAll(
      TreeNode parent, List<_Branch> children, double center, int sign) {
    final near = _vertical ? parent.at.dy : parent.at.dx;
    final length = _vertical ? parent.size.height : parent.size.width;
    for (final child in children) {
      final gap = _gap(parent, child.node);
      final middle = center + child.center;
      _place(child.node,
          sign > 0 ? near + length + gap : near - gap - child.main, middle);
      _placeAll(child.node, child.children, middle, sign);
    }
  }

  void _paint(TreeNode root, List<_Branch> right, List<_Branch> left) {
    void branch(_Branch b, int sign) {
      b.node.paint(shapes, indent: sign > 0 ? 3 : 0);
      for (final child in b.children) {
        _line(b.node, child.node, sign);
        branch(child, sign);
      }
    }

    root.paint(shapes, indent: 3);
    for (final (children, sign) in [(right, 1), (left, -1)]) {
      for (final child in children) {
        _line(root, child.node, sign);
        branch(child, sign);
      }
    }
  }

  void _line(TreeNode a, TreeNode b, int sign) {
    final p = a.rect, q = b.rect;
    final double x1, y1, x2, y2;
    if (_vertical) {
      (x1, x2) = (p.center.dx, q.center.dx);
      (y1, y2) = sign > 0 ? (p.bottom, q.top) : (p.top, q.bottom);
    } else {
      (x1, x2) = sign > 0 ? (p.right, q.left) : (p.left, q.right);
      (y1, y2) = (p.center.dy, q.center.dy);
    }
    final s = sign.toDouble();
    final path = Path()..moveTo(x1, y1);
    if (_vertical) {
      path
        ..lineTo(x1, y1 + 3 * s)
        ..cubicTo(x1, y1 + 10 * s, x2, y2 - 10 * s, x2, y2 - 3 * s);
    } else {
      path
        ..lineTo(x1 + 10 * s, y1)
        ..cubicTo(x1 + 25 * s, y1, x2 - 25 * s, y2, x2 - 10 * s, y2);
    }
    path.lineTo(x2, y2);
    final look = a.line;
    shapes.add(ScenePath(
        path: path,
        stroke: look.color,
        strokeWidth: look.width,
        dash: look.dash));
  }
}
