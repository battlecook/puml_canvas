import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart';
import '../text/style_block.dart';
import 'decoration_wrapper.dart';
import 'graph/network_simplex.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const _ink = Color(0xFF000000);
const _clear = Color(0x00000000);
const _margin = 10.0;

/// Room around the text of a cell.
const _padX = 5.0;
const _padY = 2.0;

/// Between the tables of neighbouring columns and of one column.
const _columnGap = 37.0;
const _rowGap = 18.0;

/// More tables than this get a simpler, faster placement.
const _exactLimit = 400;

/// JSON and YAML data: a table for every object and list, with arrows to the
/// tables inside it.
class DataLayout implements DiagramLayout {
  const DataLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! DataDiagram) {
      throw ArgumentError('DataLayout expects DataDiagram');
    }
    return _Builder(diagram, measurer).build();
  }
}

/// Reads the declarations that apply to tables, arrows and highlights.
class _Look {
  final StyleSheet? sheet;
  final String diagram;
  _Look(DataDiagram d)
      : sheet = d.style,
        diagram = d.format == DataFormat.json ? 'jsonDiagram' : 'yamlDiagram';

  static const node = ['node', 'element', '', 'root'];
  static const separator = ['node.separator', 'separator', ...node];
  static const header = ['node.header', 'header'];
  static const arrow = ['arrow', '', 'root'];
  static List<String> highlight(String? name) => [
        if (name != null)
          for (final at in ['.', 'node..', 'highlight..'])
            '$at${name.toLowerCase()}',
        'highlight',
        'node.highlight',
      ];

  String? value(List<String> selectors, String property) {
    for (final s in selectors) {
      final value = sheet?.value(diagram, s, property);
      if (value != null) return value;
    }
    return null;
  }

  Color? color(List<String> selectors, String property) {
    final raw = value(selectors, property);
    if (raw == null) return null;
    return raw.toLowerCase() == 'transparent' ? _clear : tryParseColor(raw);
  }

  double? number(List<String> selectors, String property) {
    final n = double.tryParse(value(selectors, property) ?? '');
    return n == null || n < 0 ? null : n;
  }

  /// `10-5`: lengths of dashes and gaps.
  (double, double)? dash(List<String> selectors) {
    final parts = (value(selectors, 'LineStyle') ?? '').split(RegExp('[-;,]'));
    final on = double.tryParse(parts.first.trim());
    final off = double.tryParse(parts.last.trim());
    return on == null || off == null || on <= 0 || off <= 0 ? null : (on, off);
  }

  TextStyle text(List<String> selectors, TextStyle base) {
    final style = value(selectors, 'FontStyle')?.toLowerCase();
    return base.copyWith(
      color: color(selectors, 'FontColor'),
      fontSize: number(selectors, 'FontSize'),
      fontFamily: value(selectors, 'FontName'),
      fontWeight: style == null
          ? null
          : style.contains('bold')
              ? FontWeight.bold
              : FontWeight.normal,
      fontStyle: style == null
          ? null
          : style.contains('italic')
              ? FontStyle.italic
              : FontStyle.normal,
    );
  }
}

class _Builder {
  final DataDiagram d;
  final TextMeasurer measurer;
  final _Look look;
  final shapes = <SceneShape>[];

  /// Tables by depth, from top to bottom.
  final columns = <List<_Table>>[];

  late final TextStyle _valueText = look.text(
      _Look.node, const TextStyle(color: _ink, fontSize: 14, height: null));
  late final TextStyle _keyText =
      look.text(_Look.header, _valueText.copyWith(fontWeight: _keyWeight));
  late final Color _fill =
      look.color(_Look.node, 'BackgroundColor') ?? const Color(0xFFF1F1F1);
  late final Color _border = look.color(_Look.node, 'LineColor') ?? _ink;
  late final double _borderWidth =
      look.number(_Look.node, 'LineThickness') ?? 1.5;
  late final double _corner =
      (look.number(_Look.node, 'RoundCorner') ?? 10) / 2;
  late final double _maxWidth =
      look.number(_Look.node, 'MaximumWidth') ?? double.infinity;
  late final double _align =
      switch (look.value(_Look.node, 'HorizontalAlignment')?.toLowerCase()) {
    'center' => 0.5,
    'right' => 1,
    _ => 0,
  };

  _Builder(this.d, this.measurer) : look = _Look(d);

  /// Keys are bold unless the style of the tables says otherwise.
  FontWeight get _keyWeight => look.value(_Look.node, 'FontStyle') == null
      ? FontWeight.bold
      : _valueText.fontWeight!;

  Scene build() {
    final root = d.root;
    _collect(
      root is DataScalar ? DataArray([root]) : root,
      0,
      null,
      [for (final h in d.highlights) (h, 0)],
    );
    _place();
    for (final column in columns) {
      column.forEach(_draw);
    }
    for (final column in columns) {
      for (final table in column) {
        if (table.parent != null) _arrow(table);
      }
    }

    var right = 0.0, bottom = 0.0;
    for (final column in columns) {
      for (final t in column) {
        right = math.max(right, t.rect.right);
        bottom = math.max(bottom, t.rect.bottom);
      }
    }
    final background = d.decorations.skin.backgroundColor ??
        look.color(const [''], 'BackgroundColor');
    final inner = wrapWithDecorations(
      Scene(
        size: Size(right, bottom),
        shapes: shapes,
        background: background,
      ),
      d.decorations,
      measurer,
    );
    return Scene(
      size: Size(
        (inner.size.width + 2 * _margin + 1).ceilToDouble(),
        (inner.size.height + 2 * _margin + 1).ceilToDouble(),
      ),
      shapes: [
        for (final shape in inner.shapes)
          translateShape(shape, _margin, _margin)
      ],
      background: inner.background,
    );
  }

  // Tables --------------------------------------------------------------

  /// [open] are the highlights whose path leads into [node], with the number
  /// of steps already taken.
  void _collect(DataNode node, int depth, (_Table, int)? parent,
      List<(DataHighlight, int)> open) {
    final entries = switch (node) {
      DataObject() => [for (final e in node.entries) (e.key, e.value)],
      DataArray() => [for (final item in node.items) (null, item)],
      DataScalar() => const <(String?, DataNode)>[],
    };
    final rows = <_Row>[];
    final nested = <(DataNode, int, List<(DataHighlight, int)>)>[];
    for (final (i, (key, value)) in entries.indexed) {
      final next = <(DataHighlight, int)>[];
      DataHighlight? hit;
      for (final (h, at) in open) {
        // `**` stands for any number of steps.
        final anywhere = h.path[at] == '**' && at + 1 < h.path.length;
        if (anywhere) next.add((h, at));
        final step = anywhere ? at + 1 : at;
        if (h.path[step] != (key ?? '$i')) continue;
        if (step + 1 == h.path.length) {
          hit = h;
        } else {
          next.add((h, step + 1));
        }
      }
      final style = hit == null ? null : _Look.highlight(hit.style);
      TextStyle text(TextStyle base) =>
          style == null ? base : look.text(style, base);
      rows.add(_Row(
        key: key == null ? null : _text(key, text(_keyText)),
        value: value is DataScalar
            ? _scalar(value, text(_valueText))
            : _text('   ', text(_valueText)),
        highlight: style,
      ));
      if (value is! DataScalar) nested.add((value, i, next));
    }

    final table = _Table(depth, parent, rows);
    if (columns.length == depth) columns.add([]);
    columns[depth].add(table);
    for (final (value, i, next) in nested) {
      _collect(value, depth + 1, (table, i), next);
    }
  }

  _Cell _scalar(DataScalar scalar, TextStyle style) {
    if (d.format == DataFormat.yaml) return _text(scalar.value, style);
    return switch (scalar.kind) {
      ScalarKind.boolean => _checkbox(scalar.value, style),
      ScalarKind.null_ => _text('\u2400', style),
      _ => _text(scalar.value, style),
    };
  }

  _Cell _checkbox(String text, TextStyle style) {
    final label = _text(text, style);
    final em = style.fontSize ?? 14;
    final indent = em * 1.18;
    return _Cell(
      Size(label.size.width + indent, label.size.height),
      (at) {
        label.paint(at + Offset(indent, 0));
        final color = style.color ?? _ink;
        final box = Rect.fromCenter(
          center: at + Offset(em * 0.45, label.size.height / 2),
          width: em * 0.62,
          height: em * 0.62,
        );
        shapes.add(ScenePath(
            path: Path()..addRect(box), stroke: color, strokeWidth: em / 16));
        if (text != 'true') return;
        shapes.add(ScenePath(
          path: Path()
            ..moveTo(box.left + box.width * 0.2, box.top + box.height * 0.5)
            ..lineTo(box.left + box.width * 0.42, box.top + box.height * 0.75)
            ..lineTo(box.left + box.width * 0.82, box.top + box.height * 0.22),
          stroke: color,
          strokeWidth: em / 11,
        ));
      },
    );
  }

  /// Text with Creole markup. Only written-out `\n` and `\r` break lines.
  _Cell _text(String text, TextStyle style) {
    final blocks = <TextBlock>[];
    for (final line in _lines(text)) {
      blocks.addAll(_wrap(line, style));
    }
    var width = 0.0, height = 0.0;
    for (final b in blocks) {
      width = math.max(width, b.size.width);
      height += b.size.height;
    }
    return _Cell(Size(width, height), (at) {
      var y = at.dy;
      for (final b in blocks) {
        b.paint(shapes, Offset(at.dx + (width - b.size.width) * _align, y));
        y += b.size.height;
      }
    });
  }

  static List<String> _lines(String text) {
    final out = [''];
    for (var i = 0; i < text.length; i++) {
      final c = text[i];
      final next = i + 1 < text.length ? text[i + 1] : '';
      if (c == r'\' && 'nrt\\'.contains(next) && next.isNotEmpty) {
        i++;
        switch (next) {
          case 't':
            out.last += '        ';
          case r'\':
            out.last += next;
          default:
            out.add('');
        }
      } else if (c == '\t') {
        out.last += '        ';
      } else {
        out.last += c == '\n' ? ' ' : (c.codeUnitAt(0) < 0x20 ? '' : c);
      }
    }
    return out;
  }

  Iterable<TextBlock> _wrap(String line, TextStyle style) {
    // `__` at the start is not taken for markup.
    TextBlock block(String s) =>
        TextBlock.plain(s.startsWith('__') ? '~$s' : s, style, measurer);
    final whole = block(line);
    if (whole.size.width <= _maxWidth) return [whole];
    final out = <TextBlock>[];
    var current = '';
    for (final word in line.split(' ')) {
      final longer = current.isEmpty ? word : '$current $word';
      if (current.isNotEmpty && block(longer).size.width > _maxWidth) {
        out.add(block(current));
        current = word;
      } else {
        current = longer;
      }
    }
    return out..add(block(current));
  }

  // Positions -----------------------------------------------------------

  void _place() {
    var x = 0.0;
    for (final column in columns) {
      final width = column.map((t) => t.size.width).reduce(math.max);
      for (final t in column) {
        t.x = x + (width - t.size.width) / 2;
        t.columnLeft = x;
      }
      x += width + _columnGap;
    }

    final tables = [for (final column in columns) ...column];
    if (tables.length > _exactLimit) {
      _stack(tables);
      return;
    }

    // Tables sit as close to the height of their row as the others allow.
    final index = {for (final (i, t) in tables.indexed) t: i};
    final edges = <SimplexEdge>[];
    for (final column in columns) {
      for (var i = 1; i < column.length; i++) {
        final a = column[i - 1], b = column[i];
        edges.add((
          from: index[a]!,
          to: index[b]!,
          minLength: ((a.size.height + b.size.height) / 2 + _rowGap).ceil(),
          weight: 0,
        ));
      }
    }
    var count = tables.length;
    for (final t in tables) {
      final parent = t.parent;
      if (parent == null) continue;
      final (table, row) = parent;
      final port = (table.rowCenter(row) - table.size.height / 2).round();
      final knot = count++;
      edges
        ..add((
          from: knot,
          to: index[table]!,
          minLength: math.max(0, -port),
          weight: 1
        ))
        ..add((
          from: knot,
          to: index[t]!,
          minLength: math.max(0, port),
          weight: 1
        ));
    }
    final centers = networkSimplex(count, edges, balance: true);
    var top = double.infinity;
    for (final (i, t) in tables.indexed) {
      t.y = centers[i] - t.size.height / 2;
      top = math.min(top, t.y);
    }
    for (final t in tables) {
      t.y -= top;
    }
  }

  /// Gives every table and all that is inside it a strip of its own.
  void _stack(List<_Table> tables) {
    final children = <_Table, List<_Table>>{};
    for (final t in tables) {
      if (t.parent case (final parent, _)?) (children[parent] ??= []).add(t);
    }
    final strips = <_Table, double>{};
    for (final t in tables.reversed) {
      var inside = -_rowGap;
      for (final c in children[t] ?? const <_Table>[]) {
        inside += strips[c]! + _rowGap;
      }
      strips[t] = math.max(t.size.height, inside);
    }
    final tops = {tables.first: 0.0};
    for (final t in tables) {
      final top = tops[t]!, inside = children[t] ?? const <_Table>[];
      t.y = top + (strips[t]! - t.size.height) / 2;
      var y = top;
      for (final c in inside) {
        tops[c] = y;
        y += strips[c]! + _rowGap;
      }
    }
  }

  // Drawing -------------------------------------------------------------

  void _draw(_Table t) {
    final rect = t.rect;
    final radius = Radius.circular(_corner);
    shapes.add(ScenePath(
      path: Path()..addRRect(RRect.fromRectAndRadius(rect, radius)),
      fill: _fill,
      stroke: _clear,
    ));
    final lineColor = look.color(_Look.separator, 'LineColor') ?? _border;
    final width =
        look.number(const ['node.separator', 'separator'], 'LineThickness') ??
            1;
    final dash = look.dash(const ['node.separator', 'separator']);
    void line(Offset a, Offset b) => shapes.add(ScenePath(
          path: Path()
            ..moveTo(a.dx, a.dy)
            ..lineTo(b.dx, b.dy),
          stroke: lineColor,
          strokeWidth: width,
          dash: dash,
        ));

    for (final (i, row) in t.rows.indexed) {
      final top = rect.top + t.tops[i];
      if (row.highlight case final style?) {
        shapes.add(ScenePath(
          path: Path()
            ..addRRect(RRect.fromLTRBR(rect.left + 1, top, rect.right - 0.5,
                top + row.height, const Radius.circular(2))),
          fill: look.color(style, 'BackgroundColor') ?? const Color(0xFFCCFF02),
          stroke: _clear,
        ));
      }
      if (i > 0) line(Offset(rect.left, top), Offset(rect.right, top));
      final middle = rect.left + t.keyWidth;
      void cell(_Cell c, double left, double width) => c.paint(Offset(
          left + _padX + (width - 2 * _padX - c.size.width) * _align,
          top + _padY));
      if (row.key case final key?) {
        cell(key, rect.left, t.keyWidth);
        line(Offset(middle, top), Offset(middle, top + row.height));
      }
      cell(row.value, middle, rect.right - middle);
    }
    shapes.add(ScenePath(
      path: Path()..addRRect(RRect.fromRectAndRadius(rect, radius)),
      stroke: _border,
      strokeWidth: _borderWidth,
      dash: look.dash(_Look.node),
    ));
  }

  void _arrow(_Table t) {
    final (from, row) = t.parent!;
    final color = look.color(_Look.arrow, 'LineColor') ?? _ink;
    final dot = Offset(from.rect.right - 12, from.y + from.rowCenter(row));
    final target = t.rect.center;

    // The last row lets steep arrows out at the bottom.
    final down =
        row == from.rows.length - 1 && target.dy - dot.dy > target.dx - dot.dx;
    final start = dot + (down ? const Offset(0, 13) : const Offset(13, 0));

    var curves = [_direct(start, target, down)];
    final top = math.min(start.dy, target.dy) - _rowGap;
    final bottom = math.max(start.dy, target.dy) + _rowGap;
    final others = columns[t.depth]
        .where((o) => o != t && o.y < bottom && o.y + o.size.height > top);
    if (others.any((o) => _hits(curves, o.rect.inflate(3), t.rect))) {
      curves = _around(start, t, down);
    }
    final (path, tip, direction) = _clip(curves, t.rect);
    shapes
      ..add(ScenePath(
        path: Path()
          ..moveTo(dot.dx, dot.dy)
          ..lineTo(start.dx, start.dy)
          ..addPath(path, Offset.zero),
        stroke: color,
        strokeWidth: look.number(_Look.arrow, 'LineThickness') ?? 1,
        dash: look.dash(_Look.arrow) ?? (3, 3),
      ))
      ..add(ScenePath(
        path: Path()..addPolygon(_head(tip, direction), true),
        fill: color,
        stroke: _clear,
      ))
      ..add(SceneCircle(center: dot, radius: 3, fill: color, stroke: color));
  }

  static const _headLength = 7.5;

  static List<Offset> _head(Offset tip, Offset direction) {
    final side = Offset(-direction.dy, direction.dx) * 3;
    final base = tip - direction * _headLength;
    return [tip, base + side, base + direction * 2.3, base - side];
  }

  static _Curve _direct(Offset from, Offset to, bool down) {
    final reach = (to - from).distance * (down ? 0.35 : 0.22);
    return (from, from + (down ? Offset(0, reach) : Offset(reach, 0)), to, to);
  }

  /// Leads through the gap between the columns to the height of [t] first.
  static List<_Curve> _around(Offset from, _Table t, bool down) {
    final to = t.rect.center;
    final gate = Offset(t.columnLeft,
        from.dy.clamp(t.rect.top - _rowGap / 2, t.rect.bottom + _rowGap / 2));
    final way = to - gate;
    final direction = way / math.max(way.distance, 1);
    final reach = math.min((gate - from).distance * 0.4, 36.0);
    return [
      (
        from,
        from + (down ? Offset(0, reach) : Offset(reach, 0)),
        gate - direction * reach,
        gate
      ),
      (gate, gate + way * 0.25, to, to),
    ];
  }

  static Offset _at(_Curve c, double t) {
    final u = 1 - t;
    return c.$1 * (u * u * u) +
        c.$2 * (3 * u * u * t) +
        c.$3 * (3 * u * t * t) +
        c.$4 * (t * t * t);
  }

  static const _steps = 64;

  /// Whether [curves] touch [rect] on their way to [end].
  static bool _hits(List<_Curve> curves, Rect rect, Rect end) {
    for (final c in curves) {
      for (var i = 0; i <= _steps; i++) {
        final p = _at(c, i / _steps);
        if (end.contains(p)) return false;
        if (rect.contains(p)) return true;
      }
    }
    return false;
  }

  /// Cuts [curves] off in front of [rect], leaving room for the head.
  static (Path, Offset tip, Offset direction) _clip(
      List<_Curve> curves, Rect rect) {
    final path = Path()..moveTo(curves.first.$1.dx, curves.first.$1.dy);
    final last = curves.last;
    for (final c in curves.take(curves.length - 1)) {
      path.cubicTo(c.$2.dx, c.$2.dy, c.$3.dx, c.$3.dy, c.$4.dx, c.$4.dy);
    }
    double solve(bool Function(Offset) reached) {
      var low = 0.0, high = 1.0;
      for (var i = 1; i <= _steps; i++) {
        if (reached(_at(last, i / _steps))) {
          low = (i - 1) / _steps;
          high = i / _steps;
          break;
        }
      }
      for (var i = 0; i < 20; i++) {
        final mid = (low + high) / 2;
        reached(_at(last, mid)) ? high = mid : low = mid;
      }
      return low;
    }

    final tip = _at(last, solve(rect.contains));
    final t = solve((p) => (p - tip).distance <= _headLength);
    final end = _at(last, t);
    // The part up to t, by de Casteljau.
    Offset mix(Offset a, Offset b) => a + (b - a) * t;
    final a = mix(last.$1, last.$2);
    final b = mix(a, mix(last.$2, last.$3));
    path.cubicTo(a.dx, a.dy, b.dx, b.dy, end.dx, end.dy);
    final way = tip - end;
    final direction =
        way.distance < 0.01 ? const Offset(1, 0) : way / way.distance;
    return (path, tip, direction);
  }
}

typedef _Curve = (Offset, Offset, Offset, Offset);

class _Cell {
  final Size size;
  final void Function(Offset at) paint;
  _Cell(this.size, this.paint);
}

class _Row {
  /// Null in lists.
  final _Cell? key;
  final _Cell value;

  /// Selectors of the highlight, if there is one.
  final List<String>? highlight;
  _Row({required this.key, required this.value, this.highlight});

  double get height =>
      math.max(key?.size.height ?? 0, value.size.height) + 2 * _padY;
}

class _Table {
  final int depth;

  /// The table and the row this one belongs to.
  final (_Table, int)? parent;
  final List<_Row> rows;
  final tops = <double>[];
  late final Size size;
  var keyWidth = 0.0;
  var x = 0.0;
  var y = 0.0;
  var columnLeft = 0.0;

  _Table(this.depth, this.parent, this.rows) {
    var values = 0.0, height = 0.0;
    for (final row in rows) {
      tops.add(height);
      height += row.height;
      values = math.max(values, row.value.size.width + 2 * _padX);
      if (row.key case final key?) {
        keyWidth = math.max(keyWidth, key.size.width + 2 * _padX);
      }
    }
    size = rows.isEmpty ? const Size(30, 15) : Size(keyWidth + values, height);
  }

  Rect get rect => Offset(x, y) & size;
  double rowCenter(int i) => tops[i] + rows[i].height / 2;
}
