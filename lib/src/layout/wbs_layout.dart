import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_measurer.dart';
import 'tree_style.dart';

const _outer = 20.0;

/// From the root down to the bar, from there to the children, and between
/// these.
const _step = 20.0;

/// From a trunk to the nodes beside it.
const _twig = 10.0;

/// Work breakdown structures (`@startwbs`).
class WbsLayout implements DiagramLayout {
  const WbsLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! WbsDiagram) {
      throw ArgumentError('WbsLayout expects WbsDiagram');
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

/// A node with a trunk below it that has its children on both sides.
class _Branch {
  final TreeNode node;
  final left = <_Branch>[];
  final right = <_Branch>[];

  /// From the trunk to the ends of the branch.
  late final double toLeft;
  late final double toRight;
  late final double height;

  _Branch(this.node) {
    for (final child in node.children) {
      (child.source.side == MindmapSide.left ? left : right)
          .add(_Branch(child));
    }
    double reach(List<_Branch> items) => math.max(
        node.size.width / 2,
        node.children.isEmpty
            ? 0
            : _twig + items.fold(0, (w, b) => math.max(w, b.width)));
    double stack(List<_Branch> items) =>
        items.fold(0, (h, b) => h + gap + b.height);
    toLeft = reach(left);
    toRight = reach(right);
    height = node.size.height + math.max(stack(left), stack(right));
  }

  /// Above each child.
  double get gap => node.isEmpty ? 0 : node.margin;

  double get width => toLeft + toRight;
}

class _Builder {
  final WbsDiagram d;
  final TreeStyles styles;
  final shapes = <SceneShape>[];

  _Builder(this.d, TextMeasurer measurer)
      : styles = TreeStyles(
            'wbsDiagram',
            d.style,
            (fontSize: 12, margin: 15, corner: 0, arrowThickness: 1.5),
            measurer);

  Scene build() {
    final source = d.root;
    if (source == null) return const Scene(size: Size.zero, shapes: []);
    final root = TreeNode(source, styles);
    // The left ones count outwards from the middle.
    final branches = [
      for (final child in root.children.reversed)
        if (child.source.side == MindmapSide.left) _Branch(child),
      for (final child in root.children)
        if (child.source.side == MindmapSide.right) _Branch(child),
    ];

    final bar = root.size.height + _step;
    final trunks = <double>[];
    var x = 0.0, height = 0.0;
    for (final branch in branches) {
      trunks.add(x + branch.toLeft);
      _place(branch, trunks.last, bar + _step);
      x += branch.width + _step;
      height = math.max(height, branch.height);
    }
    x = math.max(0, x - _step);
    final middle = math.max(root.size.width / 2,
        trunks.length > 1 ? (trunks.first + trunks.last) / 2 : x / 2);
    root.at = Offset(middle - root.size.width / 2, 0);
    root.paint(shapes);
    _line(root, Offset(middle, root.size.height), Offset(middle, bar));
    for (final trunk in trunks) {
      _line(root, Offset(trunk, bar), Offset(trunk, bar + _step));
    }
    final from = trunks.fold(middle, math.min);
    final to = trunks.fold(middle, math.max);
    if (to > from) _line(root, Offset(from, bar), Offset(to, bar));
    _links(root);
    return Scene(
      size:
          Size(math.max(x, middle + root.size.width / 2), bar + _step + height),
      shapes: shapes,
      background: d.decorations.skin.backgroundColor ?? styles.background,
    );
  }

  void _place(_Branch branch, double trunk, double top) {
    final node = branch.node, size = node.size;
    node.at = Offset(trunk - size.width / 2, top);
    node.paint(shapes);
    final bottom = top + size.height;
    var end = bottom;
    for (final (items, sign) in [(branch.left, -1), (branch.right, 1)]) {
      var y = bottom;
      for (final item in items) {
        y += branch.gap;
        final center =
            trunk + sign * (_twig + (sign < 0 ? item.toRight : item.toLeft));
        _place(item, center, y);
        final size = item.node.size;
        final middle = y + size.height / 2;
        _line(node, Offset(trunk, middle),
            Offset(center - sign * size.width / 2, middle));
        end = math.max(end, middle);
        y += item.height;
      }
    }
    if (end > bottom) _line(node, Offset(trunk, bottom), Offset(trunk, end));
  }

  void _line(TreeNode node, Offset a, Offset b) {
    final look = node.line;
    shapes.add(ScenePath(
      path: Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy),
      stroke: look.color,
      strokeWidth: look.width,
      dash: look.dash,
    ));
  }

  void _links(TreeNode root) {
    final byAlias = {
      for (final node in root.all)
        if (node.source.alias case final alias?) alias: node
    };
    for (final link in d.links) {
      final a = byAlias[link.from]?.rect, b = byAlias[link.to]?.rect;
      if (a == null || b == null || a.center == b.center) continue;
      final from = _edge(a, b.center), tip = _edge(b, a.center);
      final color = link.color ?? styles.linkColor(link.stereotype);
      shapes.add(ScenePath(
        path: Path()
          ..moveTo(from.dx, from.dy)
          ..lineTo(tip.dx, tip.dy),
        stroke: color,
      ));
      final ahead = (b.center - a.center) / (b.center - a.center).distance;
      Offset at(double along, double across) => tip.translate(
          ahead.dx * along - ahead.dy * across,
          ahead.dy * along + ahead.dx * across);
      shapes.add(ScenePolygon(
        points: [tip, at(-9, -4), at(-5, 0), at(-9, 4)],
        fill: color,
        stroke: color,
      ));
    }
  }

  /// Where the line from the middle of [box] to [target] leaves it.
  static Offset _edge(Rect box, Offset target) {
    final way = target - box.center;
    final share = math.min(
        way.dx == 0 ? double.infinity : box.width / 2 / way.dx.abs(),
        way.dy == 0 ? double.infinity : box.height / 2 / way.dy.abs());
    return share.isFinite ? box.center + way * share : box.center;
  }
}
