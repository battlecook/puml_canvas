import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart';
import '../text/style_block.dart';
import 'railroad.dart' show literalText;
import 'scene.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const _ink = Color(0xFF181818);
const _clear = Color(0x00000000);

/// Look of a line between nodes.
typedef TreeLine = ({Color color, double width, (double, double)? dash});

/// Values of the diagram type that styles override.
typedef TreeDefaults = ({
  double fontSize,
  double margin,
  double corner,
  double arrowThickness,
});

/// Style rules of a mind map or a work breakdown structure.
class TreeStyles {
  final StyleSheet? sheet;
  final TreeDefaults defaults;
  final TextMeasurer measurer;

  /// By increasing weight.
  late final List<List<StyleRule>> _rules;

  TreeStyles(String diagram, this.sheet, this.defaults, this.measurer) {
    _rules = [[], [], []];
    final rules = [...?sheet?.theme?.rulesOf(diagram), ...?sheet?.rules];
    for (final rule in rules) {
      var path = rule.path;
      if (path.isNotEmpty &&
          {'root', 'element', diagram.toLowerCase()}.contains(path.first)) {
        path = path.sublist(1);
      }
      // Classes come first; otherwise the last rule wins.
      final weight = path.isEmpty
          ? 0
          : path.any((step) => step.startsWith('.'))
              ? 2
              : 1;
      _rules[weight]
          .add((path: path, property: rule.property, value: rule.value));
    }
  }

  static final _depth = RegExp(r'^:depth\((\d+)\)$');

  /// Values for [node], or for the lines to its children.
  Map<String, String> _resolve(TreeNode node, {required bool arrow}) => {
        for (final rules in _rules)
          for (final rule in rules)
            if (_matches(rule.path, node, arrow: arrow))
              rule.property: rule.value
      };

  static bool _matches(List<String> path, TreeNode node,
      {required bool arrow}) {
    final descend = path.contains('*');
    for (final step in path) {
      final fits = switch (step) {
        '*' => true,
        'arrow' => arrow,
        'node' => !arrow,
        'boxless' => !arrow && node.source.boxless,
        'rootnode' => !arrow && node.parent == null,
        'leafnode' =>
          !arrow && node.parent != null && node.source.children.isEmpty,
        _ => _selects(step, node, descend: descend),
      };
      if (!fits) return false;
    }
    return true;
  }

  static bool _selects(String step, TreeNode node, {required bool descend}) {
    final depth = _depth.firstMatch(step)?[1];
    for (TreeNode? n = node; n != null; n = descend ? n.parent : null) {
      if (depth != null
          ? n.depth == int.tryParse(depth)
          : step.startsWith('.') &&
              n.source.stereotypes
                  .any((s) => s.toLowerCase() == step.substring(1))) {
        return true;
      }
    }
    return false;
  }

  static Color? _color(String? value) => value == null
      ? null
      : value.toLowerCase() == 'transparent'
          ? _clear
          : tryParseColor(value.split(';').first.trim());

  /// Lengths and widths, which are never negative.
  static double? _number(String? value) {
    final n = double.tryParse(value?.split(';').first.trim() ?? '');
    return n == null || !n.isFinite ? null : n.clamp(0, 10000);
  }

  static (double, double)? _dash(String? value) {
    final parts = value?.split(';').first.split('-') ?? const [];
    final on = _number(parts.firstOrNull), off = _number(parts.lastOrNull);
    return on == null || off == null || on <= 0 || off <= 0 ? null : (on, off);
  }

  TreeLine line(TreeNode node) {
    final style = _resolve(node, arrow: true);
    return (
      color: _color(style['linecolor']) ?? _ink,
      width: _number(style['linethickness']) ?? defaults.arrowThickness,
      dash: _dash(style['linestyle']),
    );
  }

  /// Of an arrow with [stereotype] that belongs to no node.
  Color linkColor(String? stereotype) {
    Color? color;
    for (final rules in _rules) {
      for (final (:path, :property, :value) in rules) {
        if (property == 'linecolor' &&
            path.every((step) =>
                step == 'arrow' || step == '.${stereotype?.toLowerCase()}')) {
          color = _color(value) ?? color;
        }
      }
    }
    return color ?? _ink;
  }

  /// Of the page.
  Color? get background {
    for (final scope in const ['document', null, 'root']) {
      for (final rule in (sheet?.rules ?? const <StyleRule>[]).reversed) {
        final path = rule.path;
        final fits = path.length == 1 &&
            (scope == null ? path.first.endsWith('diagram') : path[0] == scope);
        if (fits && rule.property == 'backgroundcolor') {
          return _color(rule.value);
        }
      }
    }
    return null;
  }
}

/// A node with its style and the size of its box.
class TreeNode {
  final MindmapNode source;
  final TreeNode? parent;

  /// 0 for a root.
  final int depth;
  late final List<TreeNode> children;
  late final TextBlock _text;
  late final Map<String, String> _style;
  late final TreeLine line;
  late final double margin;
  final double _corner;
  late final double _padding;
  late final Size size;

  /// Top left corner of the box.
  var at = Offset.zero;

  TreeNode(this.source, TreeStyles styles, {this.parent})
      : depth = parent == null ? 0 : parent.depth + 1,
        _corner = styles.defaults.corner {
    _style = styles._resolve(this, arrow: false);
    line = styles.line(this);
    margin = TreeStyles._number(_style['margin']) ?? styles.defaults.margin;
    _padding = TreeStyles._number(_style['padding']) ?? 10;
    final maxWidth =
        TreeStyles._number(_style['maximumwidth']) ?? double.infinity;
    final fontStyle = _style['fontstyle']?.toLowerCase() ?? '';
    final font = TextStyle(
      color: TreeStyles._color(_style['fontcolor']) ?? const Color(0xFF000000),
      fontSize: math.max(1,
          TreeStyles._number(_style['fontsize']) ?? styles.defaults.fontSize),
      fontFamily: _style['fontname'],
      fontWeight: fontStyle.contains('bold') ? FontWeight.bold : null,
      fontStyle: fontStyle.contains('italic') ? FontStyle.italic : null,
    );
    _text = TextBlock([
      for (final line in _lines(source.text))
        for (final part in maxWidth.isFinite
            ? wrapWords(
                line,
                maxWidth,
                (s) => TextBlock([(s, font)], styles.measurer, strict: true)
                    .size
                    .width)
            : [line])
          (part, font)
    ], styles.measurer, strict: true);
    size = isEmpty
        ? Size.zero
        : boxless
            ? Size(_text.size.width + 3, _text.size.height + 2)
            : Size(_text.size.width + 2 * _padding,
                _text.size.height + 2 * _padding);
    children = [
      for (final child in source.children) TreeNode(child, styles, parent: this)
    ];
  }

  bool get boxless => source.boxless;

  /// Only joins its children to the tree.
  bool get isEmpty => boxless && source.text.trim().isEmpty;

  Rect get rect => at & size;

  /// This node and all below it.
  Iterable<TreeNode> get all sync* {
    yield this;
    for (final child in children) {
      yield* child.all;
    }
  }

  /// What is in `<code>` is shown as it is.
  static List<String> _lines(String text) {
    if (!text.contains('<')) return text.split('\n');
    final out = <String>[];
    var code = false;
    for (final line in text.split('\n')) {
      final tag = line.trim().toLowerCase();
      if (tag == '<code>' || tag == '</code>') {
        code = tag == '<code>';
      } else if (!code) {
        out.add(line);
      } else if (tag.isNotEmpty) {
        // Escaping the first sign keeps `...` and `* x` from being markup.
        final at = line.length - line.trimLeft().length;
        out.add('<font:monospaced>${line.substring(0, at)}'
            '&#${line.codeUnitAt(at)};${literalText(line.substring(at + 1))}'
            '</font>');
      }
    }
    return out;
  }

  /// [indent] is before the text of a node without a box.
  void paint(List<SceneShape> shapes, {double indent = 0}) {
    if (isEmpty) return;
    if (boxless) {
      _text.paint(shapes, at.translate(indent, 1));
      return;
    }
    final border = TreeStyles._color(_style['linecolor']) ?? _ink;
    final corner = TreeStyles._number(_style['roundcorner']) ?? _corner;
    shapes.add(ScenePath(
      path: Path()
        ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(corner / 2))),
      shadow: parseShadow(_style['shadowing']) ?? 0,
      fill: source.color ??
          TreeStyles._color(_style['backgroundcolor']) ??
          const Color(0xFFF1F1F1),
      stroke: border,
      strokeWidth: TreeStyles._number(_style['linethickness']) ?? 1.5,
      dash: TreeStyles._dash(_style['linestyle']),
    ));
    _text.paint(
      shapes,
      at.translate(_padding, _padding),
      align: switch (_style['horizontalalignment']?.toLowerCase()) {
        'center' => 0.5,
        'right' => 1,
        _ => 0,
      },
      span: (rect.left, rect.right),
      ink: border,
    );
  }
}
