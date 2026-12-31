import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import '../text/style_block.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const _margin = 16.0;
const _gap = 20.0; // between consecutive nodes
const _columnGap = 20.0; // between branches
const _halfDiamond = 12.0;
const _transparent = Color(0x00000000);

/// Lays out activity diagrams by composing tiles.
///
/// Every construct becomes a [_Tile] hanging from a vertical axis on which
/// the flow enters and leaves. Tiles are drawn once their position is known.
/// With swimlanes the whole flow is first drawn in shared coordinates; each
/// lane is then shifted sideways, bending the connections that cross lanes.
class ActivityLayout implements DiagramLayout {
  const ActivityLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! ActivityDiagram) {
      throw ArgumentError('ActivityLayout expects ActivityDiagram');
    }
    final scene = diagram.nodes.isEmpty
        ? Scene(
            size: Size.zero,
            shapes: const [],
            background: diagram.decorations.skin.backgroundColor,
          )
        : _ActivityBuilder(diagram, measurer).build();
    return wrapWithDecorations(scene, diagram.decorations, measurer);
  }
}

class _Tile {
  /// Extent on either side of the axis.
  final double left;
  final double right;
  final double height;

  /// Where the flow enters, relative to the top of the axis.
  final Offset entry;

  /// Where the flow leaves; null when it ends inside.
  final Offset? exit;
  final String inLane;
  final String outLane;

  /// Arrow styles requested before the first and after the last node.
  final ActivityArrow? lead;
  final ActivityArrow? tail;

  /// True for a tile without nodes: the flow passes straight through.
  final bool isEmpty;
  final void Function(Offset top) draw;

  const _Tile({
    required this.left,
    required this.right,
    required this.height,
    this.entry = Offset.zero,
    required this.exit,
    required this.inLane,
    required this.outLane,
    this.lead,
    this.tail,
    this.isEmpty = false,
    required this.draw,
  });

  double get width => left + right;
}

/// A connection; the first vertical run belongs to [fromLane], the rest to
/// [toLane].
class _Wire {
  final List<Offset> points;
  final String fromLane;
  final String toLane;
  final ActivityArrow? arrow;
  final bool head;

  /// Marks the direction halfway along the longest run.
  final bool midHead;
  _Wire(this.points, this.fromLane, this.toLane, this.arrow, this.head,
      this.midHead);
}

class _Frame {
  final Rect rect;
  final Set<String> lanes;
  final List<SceneShape> Function(Rect) shapes;
  _Frame(this.rect, this.lanes, this.shapes);
}

/// Open `break`s of the loop being drawn.
typedef _Outlets = List<(Offset, String)>;

class _ActivityBuilder {
  final ActivityDiagram d;
  final TextMeasurer measurer;
  final StyleSheet style;

  final _shapes = <(String, SceneShape)>[];
  final _texts = <(String, SceneShape)>[]; // painted above the wires
  final _wires = <_Wire>[];
  final _frames = <_Frame>[];
  final _breaks = <_Outlets>[];
  String _lane = '';

  late final TextStyle _actionText;
  late final TextStyle _diamondText;
  late final TextStyle _arrowText;
  late final TextStyle _noteText;
  late final TextStyle _frameText;
  late final Color _fill;
  late final Color _border;
  late final Color _arrowColor;
  late final double _minWidth;

  _ActivityBuilder(this.d, this.measurer) : style = d.style ?? StyleSheet() {
    const base = TextStyle(color: Color(0xFF000000), fontSize: 12);
    final size = d.decorations.skin.defaultFontSize;
    final common =
        _styled('', size == null ? base : base.copyWith(fontSize: size));
    _actionText =
        _styled('activity', common).copyWith(color: _skin('activityfontcolor'));
    _diamondText = _styled(
        'diamond', common.copyWith(fontSize: size ?? 11, color: base.color));
    _arrowText = _styled(
        'arrow', common.copyWith(fontSize: size ?? 11, color: base.color));
    _noteText = _styled('note', base.copyWith(fontSize: size ?? 13));
    _frameText = _styled('partition', base.copyWith(fontSize: size ?? 14));
    _fill = _skin('activitybackgroundcolor') ??
        _style('activity', 'BackgroundColor') ??
        _style('', 'BackgroundColor') ??
        const Color(0xFFF1F1F1);
    _border = _skin('activitybordercolor') ??
        _style('activity', 'LineColor') ??
        _style('', 'BorderColor') ??
        _style('', 'LineColor') ??
        const Color(0xFF181818);
    _arrowColor = _skin('activityarrowcolor') ??
        _skin('arrowcolor') ??
        _style('arrow', 'LineColor') ??
        const Color(0xFF181818);
    _minWidth = style.number('activityDiagram', 'element', 'MinimumWidth') ?? 0;
  }

  Color? _skin(String name) {
    final raw = d.skinparams[name];
    return raw == null ? null : text_colors.tryParseColor(raw);
  }

  Color? _style(String selector, String property) =>
      style.color('activityDiagram', selector, property);

  TextStyle _styled(String selector, TextStyle base) =>
      style.textStyle('activityDiagram', selector, base);

  bool get _headless => d.skinparams['arrowheadcolor']?.toLowerCase() == 'none';

  // --- Assembly ------------------------------------------------------------

  Scene build() {
    final root = _sequence(d.nodes);
    root.draw(Offset.zero);

    final lanes = d.swimlanes;
    final order = [
      if (lanes.isEmpty || _shapes.any((s) => s.$1 == '')) '',
      for (final lane in lanes) lane.id,
    ];
    final spans = {for (final lane in order) lane: _span(lane)};

    final shift = <String, double>{};
    final bounds = <String, (double, double)>{};
    final titleHeight =
        lanes.isEmpty ? 0.0 : measurer.measure('X', _laneText).height + 5;
    var x = lanes.isEmpty ? _margin : _margin + 4;
    for (final id in order) {
      final (from, to) = spans[id]!;
      final title = _laneLabel(id);
      final width = lanes.isEmpty
          ? to - from
          : math.max(
              to - from + 10, measurer.measure(title, _laneText).width + 10);
      shift[id] = x + (width - (to - from)) / 2 - from;
      bounds[id] = (x, x + width);
      x += width;
    }

    final top = lanes.isEmpty ? 15.0 : 17.0 + titleHeight;
    final bottom = top + root.height;
    final out = <SceneShape>[];
    for (final lane in lanes) {
      if (lane.color == null) continue;
      final (x1, x2) = bounds[lane.id]!;
      out.add(SceneBox(
        rect: Rect.fromLTRB(x1, 17, x2, bottom),
        textStyle: _laneText,
        fill: lane.color!,
        stroke: lane.color!,
      ));
    }
    for (final f in _frames) {
      final used = f.lanes.where(shift.containsKey);
      final l = used.map((id) => f.rect.left + shift[id]!).reduce(math.min);
      final r = used.map((id) => f.rect.right + shift[id]!).reduce(math.max);
      out.addAll(
          f.shapes(Rect.fromLTRB(l, f.rect.top + top, r, f.rect.bottom + top)));
    }
    for (final (lane, shape) in _shapes) {
      out.add(translateShape(shape, shift[lane]!, top));
    }
    for (final wire in _wires) {
      out.addAll(_wireShapes(wire, shift, top));
    }
    for (final (lane, shape) in _texts) {
      out.add(translateShape(shape, shift[lane]!, top));
    }
    if (lanes.isNotEmpty) {
      for (final id in order) {
        final (x1, x2) = bounds[id]!;
        final title = _laneLabel(id);
        final width = measurer.measure(title, _laneText).width;
        out.add(SceneText(
          offset: Offset((x1 + x2 - width) / 2, 17),
          text: title,
          textStyle: _laneText,
        ));
        for (final edge in [if (id == order.first) x1, x2]) {
          out.add(SceneLine(
            from: Offset(edge, 17),
            to: Offset(edge, bottom),
            head: null,
            strokeWidth: 1.5,
          ));
        }
      }
    }
    return Scene(
      size: Size((x + _margin + 2).ceilToDouble(),
          (bottom + _margin + 2).ceilToDouble()),
      shapes: out,
      background: d.decorations.skin.backgroundColor,
    );
  }

  static const _laneText = TextStyle(color: Color(0xFF000000), fontSize: 18);

  String _laneLabel(String id) =>
      d.swimlanes.where((l) => l.id == id).map((l) => l.label).firstOrNull ??
      '';

  /// Horizontal extent of everything drawn in [lane].
  (double, double) _span(String lane) {
    var from = double.infinity;
    var to = double.negativeInfinity;
    void include(double x1, double x2) {
      from = math.min(from, x1);
      to = math.max(to, x2);
    }

    for (final (id, shape) in [..._shapes, ..._texts]) {
      if (id != lane) continue;
      final r = _shapeBounds(shape);
      include(r.left, r.right);
    }
    for (final wire in _wires) {
      if (wire.fromLane != lane || wire.toLane != lane) continue;
      for (final p in wire.points) {
        include(p.dx, p.dx);
      }
    }
    for (final frame in _frames) {
      if (frame.lanes.length == 1 && frame.lanes.first == lane) {
        include(frame.rect.left, frame.rect.right);
      }
    }
    return from > to ? (0, 0) : (from, to);
  }

  Rect _shapeBounds(SceneShape shape) => switch (shape) {
        SceneRoundedBox(:final rect) => rect,
        SceneBox(:final rect) => rect,
        SceneNote(:final rect) => rect,
        SceneDiamond(:final rect) => rect,
        SceneCircle(:final center, :final radius) =>
          Rect.fromCircle(center: center, radius: radius),
        SceneText(:final offset, :final text, :final textStyle) =>
          offset & measurer.measure(text, textStyle),
        SceneLine(:final from, :final to) => Rect.fromPoints(from, to),
        ScenePolygon(:final points) => points
            .map((p) => p & Size.zero)
            .reduce((a, b) => a.expandToInclude(b)),
        _ => Rect.zero,
      };

  List<SceneShape> _wireShapes(
      _Wire wire, Map<String, double> shift, double top) {
    final arrow = wire.arrow;
    if (arrow?.hidden ?? false) return const [];
    final from = shift[wire.fromLane] ?? 0;
    final to = shift[wire.toLane] ?? 0;
    final source = wire.points;
    final startX = source.first.dx;
    var leftStart = false;
    final points = <Offset>[];
    for (final p in source) {
      if (p.dx != startX) leftStart = true;
      points.add(p.translate(leftStart ? to : from, top));
    }
    // A straight drop into another lane needs a jog.
    if (!leftStart && (from - to).abs() > 0.01) {
      final first = points.first;
      final last = Offset(source.last.dx + to, source.last.dy + top);
      final y = first.dy + math.min(5, (last.dy - first.dy) / 2);
      points
        ..clear()
        ..addAll([first, Offset(first.dx, y), Offset(last.dx, y), last]);
    }
    final color = arrow?.color ?? _arrowColor;
    var marked = -1;
    if (wire.midHead) {
      var longest = 0.0;
      for (var i = 1; i < points.length; i++) {
        final length = (points[i] - points[i - 1]).distance;
        if (points[i].dx == points[i - 1].dx && length > longest) {
          longest = length;
          marked = i;
        }
      }
      if (longest < 30) marked = -1;
    }
    final head = _headless ? null : ArrowHead.filled;
    return [
      for (var i = 1; i < points.length; i++) ...[
        if (i == marked)
          SceneLine(
            from: points[i - 1],
            to: Offset.lerp(points[i - 1], points[i], 0.5)!,
            head: head,
            stroke: color,
            dashed: arrow?.dashed ?? false,
          ),
        SceneLine(
          from: i == marked
              ? Offset.lerp(points[i - 1], points[i], 0.5)!
              : points[i - 1],
          to: points[i],
          head: wire.head && i == points.length - 1 ? head : null,
          stroke: color,
          strokeWidth: arrow?.bold ?? false ? 2 : 1,
          dashed: arrow?.dashed ?? false,
        ),
      ],
    ];
  }

  // --- Drawing helpers -----------------------------------------------------

  void _add(String lane, SceneShape shape) => _shapes.add((lane, shape));

  void _wire(List<Offset> points, String from, String to,
          {ActivityArrow? arrow, bool head = true, bool midHead = false}) =>
      _wires.add(_Wire(points, from, to, arrow, head, midHead));

  void _label(String? text, String lane, Offset at) {
    if (text == null || text.isEmpty) return;
    _texts
        .add((lane, SceneText(offset: at, text: text, textStyle: _arrowText)));
  }

  Size _labelSize(String? text) => text == null || text.isEmpty
      ? Size.zero
      : measurer.measure(text, _arrowText);

  /// Vertical gap for a transition carrying [labels].
  double _gapFor(Iterable<String?> labels) {
    var height = 0.0;
    for (final l in labels) {
      height = math.max(height, _labelSize(l).height);
    }
    return height == 0 ? _gap : _gap + height;
  }

  /// Connects two points on vertical axes, jogging when they differ.
  void _connect(Offset from, String fromLane, Offset to, String toLane,
      {ActivityArrow? arrow, String? label, bool head = true}) {
    final points = (from.dx - to.dx).abs() < 0.01
        ? [from, to]
        : [
            from,
            Offset(from.dx, from.dy + 5),
            Offset(to.dx, from.dy + 5),
            to,
          ];
    _wire(points, fromLane, toLane, arrow: arrow, head: head);
    final text = label ?? arrow?.label;
    if (text == null) return;
    final size = _labelSize(text);
    _label(text, toLane,
        Offset(to.dx + 4, (from.dy + to.dy - size.height) / 2 - 2));
  }

  void _diamond(String lane, Offset center) => _add(
      lane,
      SceneDiamond(
        rect: Rect.fromCircle(center: center, radius: _halfDiamond),
        textStyle: _diamondText,
        fill: _style('diamond', 'BackgroundColor') ?? _fill,
        stroke: _style('diamond', 'LineColor') ?? _border,
        strokeWidth: 0.5,
      ));

  /// A text with a `{{ ... }}` diagram in it.
  TextBlock? _embedded(String text, TextStyle style) {
    if (!text.contains('{{')) return null;
    final block = TextBlock([(text.replaceAll(r'\n', '\n'), style)], measurer);
    return block.lines.any((l) => l.scene != null) ? block : null;
  }

  void _addBlock(String lane, TextBlock block, Offset center) {
    final shapes = <SceneShape>[];
    block.paint(shapes, center - block.size.center(Offset.zero),
        centered: true);
    for (final shape in shapes) {
      _add(lane, shape);
    }
  }

  double get _lineHeight => measurer.measure('X', _diamondText).height;

  Size _conditionSize(String text) {
    final block = _embedded(text, _diamondText);
    final size = block?.size ??
        measurer.measure(text.isEmpty ? ' ' : text, _diamondText);
    // Empty lines around a diagram count.
    final blank = block == null
        ? 10.0
        : (RegExp(r'^\s*\\n').hasMatch(text) ? 1 : 0) * _lineHeight +
            (RegExp(r'\\n\s*$').hasMatch(text) ? 1 : 0) * _lineHeight;
    final height = math.max(_halfDiamond * 2, size.height + blank);
    return Size(size.width + _halfDiamond * 2, height);
  }

  /// Draws a condition centred on [topCenter]'s axis.
  Rect _condition(String lane, Offset topCenter, String text) {
    final size = _conditionSize(text);
    final rect = Rect.fromLTWH(
        topCenter.dx - size.width / 2, topCenter.dy, size.width, size.height);
    final block = _embedded(text, _diamondText);
    _add(
        lane,
        SceneDiamond(
          rect: rect,
          cornerDepth: _halfDiamond,
          label: block == null ? text : null,
          textStyle: _diamondText,
          fill: _style('diamond', 'BackgroundColor') ?? _fill,
          stroke: _style('diamond', 'LineColor') ?? _border,
          strokeWidth: 0.5,
        ));
    if (block != null) _addBlock(lane, block, rect.center);
    return rect;
  }

  // --- Tiles ---------------------------------------------------------------

  _Tile _sequence(List<ActivityNode> nodes) {
    final entryLane = _lane;
    final tiles = <_Tile>[];
    final arrows = <ActivityArrow?>[]; // arrow before each tile
    ActivityArrow? pending;
    ActivityNoteAttachment? leading; // written before the first node
    var ended = false;
    for (final node in nodes) {
      switch (node) {
        case ActivityArrow():
          pending = _merge(pending, node);
        case SwimlaneChange(:final id):
          _lane = id;
        case ActivityLabel():
          break;
        case Detach() || ActivityGoto() when tiles.isNotEmpty:
          tiles.last = _ending(tiles.last);
          ended = true;
        case Detach() || ActivityGoto():
          ended = true;
        case StandaloneNote(:final note) when tiles.isNotEmpty:
          tiles.last = _withNote(tiles.last, note);
        case StandaloneNote(:final note) when node == nodes.first:
          leading = note;
        default:
          final tile = _node(node);
          tiles.add(tile);
          arrows.add(pending);
          pending = null;
          ended = false;
      }
    }
    if (tiles.isEmpty && leading != null) {
      tiles.add(_standaloneNote(leading));
      arrows.add(null);
      leading = null;
    }
    if (tiles.isEmpty) {
      return _Tile(
        left: 0,
        right: _labelSize(pending?.label).width,
        height: 0,
        exit: ended ? null : Offset.zero,
        inLane: entryLane,
        outLane: _lane,
        lead: pending,
        isEmpty: true,
        draw: (_) {},
      );
    }

    final offsets = <double>[];
    var y = 0.0;
    var left = 0.0;
    var right = 0.0;
    for (var i = 0; i < tiles.length; i++) {
      if (i > 0) {
        final arrow = _between(tiles, arrows, i);
        y += tiles[i - 1].exit == null ? _gap / 2 : _gapFor([arrow?.label]);
        right = math.max(right, _labelSize(arrow?.label).width + 8);
      }
      offsets.add(y);
      y += tiles[i].height;
      left = math.max(left, tiles[i].left);
      right = math.max(right, tiles[i].right);
    }
    final last = tiles.last;
    final exit = last.exit;
    final sequence = _Tile(
      left: left,
      right: right,
      height: y,
      entry: tiles.first.entry,
      exit: exit == null ? null : exit + Offset(0, offsets.last),
      inLane: tiles.first.inLane,
      outLane: last.outLane,
      lead: _merge(arrows.first, tiles.first.lead),
      tail: _merge(last.tail, pending),
      draw: (top) {
        for (var i = 0; i < tiles.length; i++) {
          final at = top + Offset(0, offsets[i]);
          tiles[i].draw(at);
          if (i == 0) continue;
          final previous = tiles[i - 1];
          if (previous.exit == null) continue;
          _connect(
            top + Offset(0, offsets[i - 1]) + previous.exit!,
            previous.outLane,
            at + tiles[i].entry,
            tiles[i].inLane,
            arrow: _between(tiles, arrows, i),
          );
        }
      },
    );
    return leading == null ? sequence : _withNote(sequence, leading);
  }

  /// Puts [note] beside a whole [tile], as for notes on containers.
  _Tile _withNote(_Tile tile, ActivityNoteAttachment note) {
    final size = _noteSize(note);
    final onRight = note.position == NotePosition.rightOf;
    final height = math.max(tile.height, size.height);
    final dy = (height - tile.height) / 2;
    final side = size.width + _gap;
    final exit = tile.exit;
    return _Tile(
      left: tile.left + (onRight ? 0 : side),
      right: tile.right + (onRight ? side : 0),
      height: height,
      entry: tile.entry + Offset(0, dy),
      exit: exit == null ? null : exit + Offset(0, dy),
      inLane: tile.inLane,
      outLane: tile.outLane,
      lead: tile.lead,
      tail: tile.tail,
      isEmpty: tile.isEmpty,
      draw: (top) {
        tile.draw(top + Offset(0, dy));
        final x = onRight ? tile.right + _gap : -tile.left - side;
        _drawNote(tile.inLane,
            top + Offset(x, (height - size.height) / 2) & size, note);
      },
    );
  }

  ActivityArrow? _between(
          List<_Tile> tiles, List<ActivityArrow?> arrows, int i) =>
      _merge(_merge(tiles[i - 1].tail, arrows[i]), tiles[i].lead);

  static ActivityArrow? _merge(ActivityArrow? a, ActivityArrow? b) {
    if (a == null || b == null) return a ?? b;
    return ActivityArrow(
      label: b.label ?? a.label,
      color: b.color ?? a.color,
      dashed: a.dashed || b.dashed,
      bold: a.bold || b.bold,
      hidden: a.hidden || b.hidden,
    );
  }

  static _Tile _ending(_Tile t) => _Tile(
        left: t.left,
        right: t.right,
        height: t.height,
        entry: t.entry,
        exit: null,
        inLane: t.inLane,
        outLane: t.outLane,
        lead: t.lead,
        draw: t.draw,
      );

  _Tile _node(ActivityNode node) => switch (node) {
        StartNode() => _circle(10, (lane, c) {
            _add(lane, SceneCircle(center: c, radius: 10, fill: _nodeInk));
          }),
        StopNode() => _circle(11, ends: true, (lane, c) {
            _add(lane,
                SceneCircle(center: c, radius: 11, fill: _nodeInk, ring: true));
          }),
        EndNode() => _circle(10, ends: true, (lane, c) {
            _add(
                lane,
                SceneCircle(
                    center: c,
                    radius: 10,
                    fill: _transparent,
                    stroke: _nodeInk,
                    strokeWidth: 1.5));
            _cross(lane, c, 6.5, 2.5);
          }),
        Kill() => _circle(7, ends: true, (lane, c) => _cross(lane, c, 7, 1.5)),
        Break() => _break(),
        Action() => _action(node),
        Connector() => _connector(node),
        StandaloneNote(:final note) => _standaloneNote(note),
        Partition() => _partition(node),
        IfBlock() => _if(node),
        SwitchBlock() => _switch(node),
        WhileBlock() => _while(node),
        RepeatBlock() => _repeat(node),
        ForkBlock() => _parallel(
            node.branches, node.merge ? _Join.merge : _Join.bar,
            label: node.joinLabel),
        SplitBlock() => _parallel(node.branches, _Join.line),
        Detach() ||
        ActivityGoto() ||
        ActivityArrow() ||
        ActivityLabel() ||
        SwimlaneChange() =>
          throw StateError('handled by _sequence'),
      };

  static const _nodeInk = Color(0xFF222222);

  void _cross(String lane, Offset c, double r, double width) {
    for (final sign in [1.0, -1.0]) {
      _add(
          lane,
          SceneLine(
            from: c + Offset(-r, -r * sign),
            to: c + Offset(r, r * sign),
            head: null,
            stroke: _nodeInk,
            strokeWidth: width,
          ));
    }
  }

  _Tile _circle(double radius, void Function(String, Offset) draw,
      {bool ends = false}) {
    final lane = _lane;
    return _Tile(
      left: radius,
      right: radius,
      height: radius * 2,
      exit: ends ? null : Offset(0, radius * 2),
      inLane: lane,
      outLane: lane,
      draw: (top) => draw(lane, top + Offset(0, radius)),
    );
  }

  _Tile _break() {
    final lane = _lane;
    return _Tile(
      left: 0,
      right: 0,
      height: 0,
      exit: null,
      inLane: lane,
      outLane: lane,
      draw: (top) {
        if (_breaks.isNotEmpty) _breaks.last.add((top, lane));
      },
    );
  }

  _Tile _connector(Connector node) {
    return _circle(10, (lane, c) {
      _add(
          lane,
          SceneCircle(
            center: c,
            radius: 10,
            fill: node.color ?? _style('circle', 'BackgroundColor') ?? _fill,
            stroke: _style('circle', 'LineColor') ?? _border,
            strokeWidth: 0.5,
          ));
      final text = _actionText.copyWith(fontWeight: FontWeight.bold);
      final size = measurer.measure(node.label, text);
      _texts.add((
        lane,
        SceneText(
          offset: c - Offset(size.width / 2, size.height / 2),
          text: node.label,
          textStyle: text,
        ),
      ));
    });
  }

  // --- Actions and notes ---------------------------------------------------

  static const _notePad = 7.0;

  Size _noteSize(ActivityNoteAttachment note) {
    final text = measurer.measure(note.text, _noteText);
    return Size(text.width + _notePad * 2 + 7, text.height + 10);
  }

  void _drawNote(String lane, Rect rect, ActivityNoteAttachment note) {
    _add(
        lane,
        SceneNote(
          rect: rect,
          text: '',
          textStyle: _noteText,
          fill: note.color ??
              _style('note', 'BackgroundColor') ??
              const Color(0xFFFEFFDD),
          stroke: _style('note', 'LineColor') ?? const Color(0xFF181818),
          strokeWidth: 0.5,
          foldSize: 10,
        ));
    _texts.add((
      lane,
      SceneText(
        offset: rect.topLeft + const Offset(_notePad, 5),
        text: note.text,
        textStyle: _noteText,
      ),
    ));
  }

  _Tile _standaloneNote(ActivityNoteAttachment note) {
    final lane = _lane;
    final size = _noteSize(note);
    return _Tile(
      left: size.width / 2,
      right: size.width / 2,
      height: size.height,
      exit: Offset(0, size.height),
      inLane: lane,
      outLane: lane,
      draw: (top) =>
          _drawNote(lane, top.translate(-size.width / 2, 0) & size, note),
    );
  }

  _Tile _action(Action a) {
    final lane = _lane;
    final kind = a.stereotype?.toLowerCase().replaceAll(RegExp(r'\s'), '');
    final text = _embedded(a.text, _actionText)?.size ??
        measurer.measure(a.text.isEmpty ? ' ' : a.text, _actionText);
    final extra = switch (kind) {
      'input' || 'output' || 'load' || 'save' => 10.0,
      'sendsignal' || 'trigger' || 'acceptevent' => 10.0,
      'procedure' => 10.0,
      'objectsignal' => 20.0,
      _ => 0.0,
    };
    final box = kind == 'icon'
        ? text
        : Size(math.max(text.width + 20 + extra, _minWidth), text.height + 20);
    final note = a.note;
    final noteSize = note == null ? Size.zero : _noteSize(note);
    final height = math.max(box.height, noteSize.height);
    final noteSide = note == null ? 0.0 : noteSize.width + _gap;
    final onRight = note?.position == NotePosition.rightOf;
    final offsetY = (height - box.height) / 2;
    return _Tile(
      left: box.width / 2 + (onRight ? 0 : noteSide),
      right: box.width / 2 + (onRight ? noteSide : 0),
      height: height,
      entry: Offset(0, offsetY),
      exit: Offset(0, offsetY + box.height),
      inLane: lane,
      outLane: lane,
      draw: (top) {
        final rect = top.translate(-box.width / 2, offsetY) & box;
        if (note != null) {
          final noteTop = top.dy + (height - noteSize.height) / 2;
          final noteLeft =
              onRight ? rect.right + _gap : rect.left - _gap - noteSize.width;
          _drawNote(lane, Offset(noteLeft, noteTop) & noteSize, note);
          if (!note.floating) {
            final edge = onRight ? noteLeft : noteLeft + noteSize.width;
            final tip = onRight ? rect.right : rect.left;
            _add(
                lane,
                ScenePolygon(
                  points: [
                    Offset(edge, rect.center.dy - 4),
                    Offset(tip, rect.center.dy),
                    Offset(edge, rect.center.dy + 4),
                  ],
                  closed: false,
                  fill: note.color ??
                      _style('note', 'BackgroundColor') ??
                      const Color(0xFFFEFFDD),
                  stroke:
                      _style('note', 'LineColor') ?? const Color(0xFF181818),
                  strokeWidth: 0.5,
                ));
          }
        }
        _drawAction(lane, rect, a, kind);
      },
    );
  }

  void _drawAction(String lane, Rect r, Action a, String? kind) {
    final block = _embedded(a.text, _actionText);
    final fill = a.color ?? _fill;
    void polygon(List<Offset> points, {bool closed = true, Color? color}) =>
        _add(
            lane,
            ScenePolygon(
              points: points,
              closed: closed,
              fill: color ?? fill,
              stroke: _border,
              strokeWidth: 0.5,
            ));
    void rectangle() => _add(
        lane,
        SceneBox(
          rect: r,
          textStyle: _actionText,
          fill: fill,
          stroke: _border,
          strokeWidth: 0.5,
        ));

    var textDx = 0.0;
    const notch = 10.0;
    final midRight = Offset(r.right, r.center.dy);
    switch (kind) {
      case 'icon':
        break;
      case 'input' || 'trigger':
        textDx = -notch / 2;
        polygon([
          r.topLeft,
          r.topRight,
          midRight.translate(-notch, 0),
          r.bottomRight,
          r.bottomLeft,
        ]);
      case 'output' || 'sendsignal':
        textDx = -notch / 2;
        polygon([
          r.topLeft,
          r.topRight.translate(-notch, 0),
          midRight,
          r.bottomRight.translate(-notch, 0),
          r.bottomLeft,
        ]);
      case 'acceptevent':
        textDx = notch / 2;
        polygon([
          r.topLeft,
          r.topRight,
          r.bottomRight,
          r.bottomLeft,
          Offset(r.left + notch, r.center.dy),
        ]);
      case 'objectsignal':
        polygon([
          r.topLeft,
          r.topRight.translate(-notch, 0),
          midRight,
          r.bottomRight.translate(-notch, 0),
          r.bottomLeft,
          Offset(r.left + notch, r.center.dy),
        ]);
      case 'load':
        polygon([
          r.topLeft,
          r.topRight.translate(-notch, 0),
          r.bottomRight,
          r.bottomLeft.translate(notch, 0),
        ]);
      case 'save':
        polygon([
          r.topLeft.translate(notch, 0),
          r.topRight,
          r.bottomRight.translate(-notch, 0),
          r.bottomLeft,
        ]);
      case 'procedure':
        rectangle();
        for (final x in [r.left + 5, r.right - 5]) {
          polygon([Offset(x, r.top), Offset(x, r.bottom)], closed: false);
        }
      case 'continuous':
        for (final (edge, inner) in [
          (r.left, r.left + 6),
          (r.right, r.right - 6)
        ]) {
          polygon([
            Offset(inner, r.top),
            Offset(edge, r.center.dy),
            Offset(inner, r.bottom),
          ], closed: false, color: _transparent);
        }
      case 'timeevent':
        final c = r.center;
        polygon([
          c + const Offset(-11, -11),
          c + const Offset(11, -11),
          c + const Offset(-11, 11),
          c + const Offset(11, 11),
        ]);
      case 'task' || 'object':
        rectangle();
      default:
        _add(
            lane,
            SceneRoundedBox(
              rect: r,
              label: block == null ? a.text : null,
              textStyle: _actionText,
              fill: fill,
              stroke: _border,
              strokeWidth: 0.5,
              cornerRadius: 12.5,
            ));
        if (block == null) return;
    }
    if (block != null) {
      _addBlock(lane, block, r.center + Offset(textDx, 0));
      return;
    }
    final size = measurer.measure(a.text, _actionText);
    final at = r.center - Offset(size.width / 2 - textDx, size.height / 2);
    _texts.add((
      lane,
      SceneText(offset: at, text: a.text, textStyle: _actionText),
    ));
  }

  // --- Containers ----------------------------------------------------------

  static const _framePad = 10.0;

  _Tile _partition(Partition p) {
    final body = _sequence(p.body);
    final title = measurer.measure(p.name, _frameText);
    final header = title.height + 5;
    final titleWidth = title.width + 26;
    final left = body.left + _framePad;
    final right = math.max(body.right + _framePad, titleWidth - left);
    final top = header + _framePad;
    final height = top + body.height + _framePad;
    final exit = body.exit;
    return _Tile(
      left: left,
      right: right,
      height: height,
      entry: body.isEmpty ? Offset.zero : body.entry + Offset(0, top),
      exit: exit == null
          ? null
          : Offset(exit.dx, body.isEmpty ? height : top + exit.dy),
      inLane: body.inLane,
      outLane: body.outLane,
      lead: body.lead,
      tail: body.tail,
      draw: (at) {
        final before = _shapes.length;
        final slot = _frames.length;
        body.draw(at + Offset(0, top));
        final lanes = {
          for (final (lane, _) in _shapes.skip(before)) lane,
          if (body.isEmpty) body.inLane,
        };
        // Outer frames go first so nested ones stay visible.
        _frames.insert(
            slot,
            _Frame(
              Rect.fromLTRB(at.dx - left, at.dy, at.dx + right, at.dy + height),
              lanes,
              (rect) => _frameShapes(p, rect, title, header),
            ));
      },
    );
  }

  List<SceneShape> _frameShapes(
      Partition p, Rect r, Size title, double header) {
    final stroke = _style('partition', 'LineColor') ?? const Color(0xFF000000);
    final centered =
        p.kind == PartitionKind.rectangle || p.kind == PartitionKind.card;
    SceneLine line(Offset a, Offset b) =>
        SceneLine(from: a, to: b, head: null, stroke: stroke, strokeWidth: 1.5);
    final tab = r.left + title.width + 6;
    final bottom = r.top + title.height + 3;
    return [
      SceneBox(
        rect: r,
        textStyle: _frameText,
        fill: p.color ?? _style('partition', 'BackgroundColor') ?? _transparent,
        stroke: stroke,
        strokeWidth: 1.5,
      ),
      if (p.name.isNotEmpty)
        SceneText(
          offset: Offset(
              centered ? r.center.dx - title.width / 2 : r.left + 3, r.top + 1),
          text: p.name,
          textStyle: _frameText,
        ),
      if (p.kind == PartitionKind.card)
        line(Offset(r.left, bottom), Offset(r.right, bottom)),
      if (!centered && p.name.isNotEmpty) ...[
        line(Offset(r.left, bottom),
            Offset(p.kind == PartitionKind.package ? tab + 10 : tab, bottom)),
        if (p.kind == PartitionKind.package)
          line(Offset(tab + 10, bottom), Offset(tab + 4, r.top))
        else ...[
          line(Offset(tab, bottom), Offset(tab + 9, bottom - 9)),
          line(Offset(tab + 9, bottom - 9), Offset(tab + 9, r.top)),
        ],
      ],
    ];
  }

  // --- Branching -----------------------------------------------------------

  bool get _joinWithLine =>
      d.skinparams['conditionendstyle']?.toLowerCase() == 'hline';

  _Tile _if(IfBlock block) {
    if (block.branches.length > 1) {
      return d.verticalIf ? _ifVertical(block) : _ifChain(block);
    }
    final lane = _lane;
    final branch = block.branches.single;
    final then = _sequence(branch.body);
    final otherwise = _sequence(block.elseBody);
    if (!otherwise.isEmpty || then.isEmpty) {
      return _ifColumns(branch, block.elseLabel, then, otherwise, lane);
    }
    final isAside = then.exit == null &&
        branch.body.length == 2 &&
        branch.body.first is Action &&
        (branch.body.last is Detach || branch.body.last is Kill);
    return isAside
        ? _ifAside(branch, block.elseLabel, then, lane)
        : _ifSingle(branch, block.elseLabel, then, otherwise.lead, lane);
  }

  /// A lone action that ends the flow sits beside the condition.
  _Tile _ifAside(IfBranch branch, String? elseLabel, _Tile then, String lane) {
    final size = _conditionSize(branch.condition);
    final label = _labelSize(branch.thenLabel);
    final gap = math.max(_gap, label.width + 14);
    final height = math.max(size.height, then.height);
    final conditionTop = (height - size.height) / 2;
    final thenX = size.width / 2 + gap + then.left;
    return _Tile(
      left: size.width / 2,
      right: thenX + then.right,
      height: height,
      entry: Offset(0, conditionTop),
      exit: Offset(0, conditionTop + size.height),
      inLane: lane,
      outLane: lane,
      tail: elseLabel == null ? null : ActivityArrow(label: elseLabel),
      draw: (top) {
        final r =
            _condition(lane, top.translate(0, conditionTop), branch.condition);
        final at = top.translate(thenX, (height - then.height) / 2);
        then.draw(at);
        _wire([
          r.centerRight,
          Offset(at.dx - then.left, r.center.dy),
        ], lane, then.inLane, arrow: then.lead);
        _label(
            branch.thenLabel, lane, r.centerRight.translate(2, -label.height));
      },
    );
  }

  /// `if` without `else`: the body follows on the axis and the other path
  /// runs down its right side.
  _Tile _ifSingle(IfBranch branch, String? elseLabel, _Tile then,
      ActivityArrow? elseArrow, String lane) {
    final size = _conditionSize(branch.condition);
    final elseWidth = math.max(
        _labelSize(elseLabel).width, _labelSize(elseArrow?.label).width);
    final side =
        math.max(size.width / 2 + math.max(12, elseWidth), then.right + 12);
    final gap = _gapFor([branch.thenLabel, then.lead?.label]) -
        (branch.thenLabel == null && then.lead?.label == null ? 10 : 0);
    final bodyTop = size.height + gap;
    final joins = then.exit != null;
    final mergeTop = bodyTop + then.height + (joins ? 8 : 12);
    final useLine = _joinWithLine || !joins;
    final height = mergeTop + (useLine ? 0 : _halfDiamond * 2);
    return _Tile(
      left: math.max(then.left, size.width / 2),
      right: side,
      height: height,
      exit: Offset(0, height),
      inLane: lane,
      outLane: lane,
      tail: then.tail,
      draw: (top) {
        final r = _condition(lane, top, branch.condition);
        final at = top + Offset(0, bodyTop);
        then.draw(at);
        _connect(r.bottomCenter, lane, at + then.entry, then.inLane,
            arrow: then.lead, label: branch.thenLabel);
        final merge = top + Offset(0, mergeTop);
        if (joins) {
          _connect(at + then.exit!, then.outLane, merge, lane,
              arrow: then.tail, head: !useLine);
        }
        _label(elseLabel, lane,
            r.centerRight.translate(0, -_labelSize(elseLabel).height));
        final x = top.dx + side;
        if (useLine) {
          _wire([
            r.centerRight,
            Offset(x, r.center.dy),
            Offset(x, merge.dy),
            merge,
          ], lane, lane, arrow: elseArrow, head: false, midHead: true);
        } else {
          final center = merge + const Offset(0, _halfDiamond);
          _diamond(lane, center);
          _wire([
            r.centerRight,
            Offset(x, r.center.dy),
            Offset(x, center.dy),
            center.translate(_halfDiamond, 0),
          ], lane, lane, arrow: elseArrow, midHead: true);
        }
        _label(elseArrow?.label, lane,
            Offset(x + 4, (r.center.dy + merge.dy) / 2));
      },
    );
  }

  _Tile _ifColumns(IfBranch branch, String? elseLabel, _Tile then,
      _Tile otherwise, String lane) {
    final size = _conditionSize(branch.condition);
    final thenLabel = _labelSize(branch.thenLabel);
    final otherLabel = _labelSize(elseLabel);
    // Both axes must clear the condition and the labels next to it.
    final reach = size.width / 2 +
        math.max(12, math.max(thenLabel.width, otherLabel.width) + 4);
    final spread =
        math.max(reach, (then.right + _columnGap + otherwise.left) / 2);
    final gap = math.max(
      then.lead?.label == null ? 0.0 : _gapFor([then.lead!.label]),
      otherwise.lead?.label == null ? 10.0 : _gapFor([otherwise.lead!.label]),
    );
    final bodyTop = size.height + gap;
    final bottom = bodyTop + math.max(then.height, otherwise.height);
    final join = _joinBranches([
      (then, -spread, bodyTop),
      (otherwise, spread, bodyTop),
    ], bottom, lane, useLine: _joinWithLine);
    return _Tile(
      left: math.max(spread + then.left, size.width / 2 + thenLabel.width),
      right:
          math.max(spread + otherwise.right, size.width / 2 + otherLabel.width),
      height: join.height,
      exit: join.exit,
      inLane: lane,
      outLane: join.lane,
      tail: join.tail,
      draw: (top) {
        final r = _condition(lane, top, branch.condition);
        for (final (tile, x, from) in [
          (then, -spread, r.centerLeft),
          (otherwise, spread, r.centerRight),
        ]) {
          final at = top + Offset(x, bodyTop);
          tile.draw(at);
          final target = at + tile.entry;
          _wire([from, Offset(target.dx, from.dy), target], lane, tile.inLane,
              arrow: tile.lead, head: !tile.isEmpty);
          _label(tile.lead?.label, tile.inLane,
              Offset(target.dx + 4, from.dy + 12));
        }
        _label(branch.thenLabel, lane,
            r.centerLeft - Offset(thenLabel.width, thenLabel.height));
        _label(elseLabel, lane, r.centerRight - Offset(0, otherLabel.height));
        join.draw(top);
      },
    );
  }

  /// `if / elseif / else`: conditions in a row, each with its body below.
  _Tile _ifChain(IfBlock block) {
    final lane = _lane;
    final bodies = [for (final b in block.branches) _sequence(b.body)];
    final otherwise = _sequence(block.elseBody);
    final sizes = [
      for (final b in block.branches) _conditionSize(b.condition),
    ];
    final conditionHeight = sizes.map((s) => s.height).reduce(math.max);
    final bodyTop = conditionHeight +
        _gapFor([
          for (final b in block.branches) b.thenLabel,
          for (final t in bodies) t.lead?.label,
        ]);

    // Absolute columns first, then recentred around the middle.
    final axes = <double>[];
    var x = 0.0;
    for (var i = 0; i < bodies.length; i++) {
      final half = sizes[i].width / 2;
      if (i > 0) {
        x += math.max(
            _columnGap, _labelSize(block.branches[i].entryLabel).width + 10);
      }
      axes.add(x + math.max(half, bodies[i].left));
      x = axes.last +
          math.max(math.max(half, bodies[i].right),
              _labelSize(block.branches[i].thenLabel).width + 4);
    }
    final lastRight = axes.last + sizes.last.width / 2;
    final elseAxis = math.max(x + _columnGap + otherwise.left,
        lastRight + math.max(12, _labelSize(block.elseLabel).width + 8));
    final width = elseAxis + otherwise.right;
    final center = width / 2;

    final columns = [
      for (var i = 0; i < bodies.length; i++)
        (bodies[i], axes[i] - center, bodyTop),
      (otherwise, elseAxis - center, bodyTop),
    ];
    final bottom = bodyTop + columns.map((c) => c.$1.height).reduce(math.max);
    final join = _joinBranches(columns, bottom, lane, useLine: true);
    return _Tile(
      left: center,
      right: center,
      height: join.height,
      entry: Offset(axes.first - center, 0),
      exit: join.exit,
      inLane: lane,
      outLane: join.lane,
      tail: join.tail,
      draw: (top) {
        Rect? previous;
        for (var i = 0; i < bodies.length; i++) {
          final branch = block.branches[i];
          final axis = top.translate(axes[i] - center, 0);
          final r = _condition(lane, axis, branch.condition);
          if (previous != null) {
            _wire([previous.centerRight, r.centerLeft], lane, lane);
            final size = _labelSize(branch.entryLabel);
            _label(branch.entryLabel, lane,
                r.centerLeft - Offset(size.width + 4, size.height));
          }
          final at = axis.translate(0, bodyTop);
          bodies[i].draw(at);
          _connect(r.bottomCenter, lane, at + bodies[i].entry, bodies[i].inLane,
              arrow: bodies[i].lead,
              label: branch.thenLabel,
              head: !bodies[i].isEmpty);
          previous = r;
        }
        final at = top.translate(elseAxis - center, bodyTop);
        otherwise.draw(at);
        final target = at + otherwise.entry;
        final from = previous!.centerRight;
        _wire(
            [from, Offset(target.dx, from.dy), target], lane, otherwise.inLane,
            arrow: otherwise.lead, head: !otherwise.isEmpty);
        _label(block.elseLabel, lane,
            from - Offset(0, _labelSize(block.elseLabel).height));
        join.draw(top);
      },
    );
  }

  /// Vertical form of an `elseif` chain: each condition is followed by the
  /// next one below, with its body to the right.
  _Tile _ifVertical(IfBlock block) {
    final lane = _lane;
    final bodies = [for (final b in block.branches) _sequence(b.body)];
    final otherwise = _sequence(block.elseBody);
    final sizes = [
      for (final b in block.branches) _conditionSize(b.condition),
    ];
    final half = sizes.map((s) => s.width / 2).reduce(math.max);
    var axis = half + 12 + bodies.map((b) => b.left).reduce(math.max);
    for (final (i, b) in block.branches.indexed) {
      axis = math.max(
          axis, sizes[i].width / 2 + _labelSize(b.thenLabel).width + 12);
    }
    final rail = math.max(axis + bodies.map((b) => b.right).reduce(math.max),
            otherwise.right) +
        12;
    final tops = <double>[];
    var y = 0.0;
    for (final (i, body) in bodies.indexed) {
      tops.add(y);
      final next = i + 1 < bodies.length
          ? block.branches[i + 1].entryLabel
          : block.elseLabel;
      y += sizes[i].height + 10 + body.height + _gapFor([next]);
    }
    final elseTop = y;
    final open = bodies.any((b) => b.exit != null) || otherwise.exit != null;
    final mergeTop =
        elseTop + otherwise.height + (otherwise.isEmpty ? 0 : _gap);
    final height = open ? mergeTop + _halfDiamond * 2 : mergeTop;
    return _Tile(
      left: math.max(half, otherwise.left),
      right: rail,
      height: height,
      exit: open ? Offset(0, height) : null,
      inLane: lane,
      outLane: lane,
      draw: (top) {
        final merge = top + Offset(0, mergeTop + _halfDiamond);
        double? railTop;
        for (final (i, body) in bodies.indexed) {
          final branch = block.branches[i];
          final r =
              _condition(lane, top + Offset(0, tops[i]), branch.condition);
          final at = Offset(top.dx + axis, r.bottom + 10);
          body.draw(at);
          final target = at + body.entry;
          _wire([
            r.centerRight,
            Offset(target.dx, r.center.dy),
            target
          ], lane, body.inLane, arrow: body.lead, head: !body.isEmpty);
          _label(branch.thenLabel, lane,
              r.centerRight - Offset(0, _labelSize(branch.thenLabel).height));
          if (body.exit != null) {
            final exit = at + body.exit!;
            final y = exit.dy + 10;
            railTop ??= y;
            _wire([
              exit,
              Offset(exit.dx, y),
              Offset(top.dx + rail, y)
            ], body.outLane, lane, arrow: body.tail, head: railTop != y);
          }
          final last = i + 1 == bodies.length;
          final below = last
              ? top + Offset(0, elseTop) + otherwise.entry
              : top + Offset(0, tops[i + 1]);
          _connect(r.bottomCenter, lane, below, last ? otherwise.inLane : lane,
              arrow: last ? otherwise.lead : null,
              label: last ? block.elseLabel : block.branches[i + 1].entryLabel,
              head: !last || !otherwise.isEmpty || open);
        }
        if (!otherwise.isEmpty) otherwise.draw(top + Offset(0, elseTop));
        if (!open) return;
        _diamond(lane, merge);
        if (!otherwise.isEmpty && otherwise.exit != null) {
          _connect(top + Offset(0, elseTop) + otherwise.exit!,
              otherwise.outLane, merge - const Offset(0, _halfDiamond), lane,
              arrow: otherwise.tail);
        }
        if (railTop != null) {
          final x = top.dx + rail;
          _wire([
            Offset(x, railTop),
            Offset(x, merge.dy),
            merge.translate(_halfDiamond, 0),
          ], lane, lane);
        }
      },
    );
  }

  _Tile _switch(SwitchBlock block) {
    final lane = _lane;
    final size = _conditionSize(block.condition);
    final bodies = [for (final c in block.cases) _sequence(c.body)];
    if (bodies.isEmpty) {
      return _Tile(
        left: size.width / 2,
        right: size.width / 2,
        height: size.height,
        exit: Offset(0, size.height),
        inLane: lane,
        outLane: lane,
        draw: (top) => _condition(lane, top, block.condition),
      );
    }
    final labels = [for (final c in block.cases) _labelSize(c.label)];
    final bodyTop =
        size.height + 16 + labels.map((s) => s.height).reduce(math.max) + 6;
    final axes = <double>[];
    var x = 0.0;
    for (var i = 0; i < bodies.length; i++) {
      if (i > 0) x += _columnGap;
      axes.add(x + bodies[i].left);
      x = axes.last + math.max(bodies[i].right, labels[i].width + 4);
    }
    final center = (axes.first + axes.last) / 2;
    final columns = [
      for (var i = 0; i < bodies.length; i++)
        (bodies[i], axes[i] - center, bodyTop),
    ];
    final bottom = bodyTop + bodies.map((b) => b.height).reduce(math.max);
    final join = _joinBranches(columns, bottom, lane, useLine: false);
    return _Tile(
      left: math.max(center, size.width / 2),
      right: math.max(x - center, size.width / 2),
      height: join.height,
      exit: join.exit,
      inLane: lane,
      outLane: join.lane,
      tail: join.tail,
      draw: (top) {
        final r = _condition(lane, top, block.condition);
        for (final (i, (tile, dx, _)) in columns.indexed) {
          final at = top.translate(dx, bodyTop);
          tile.draw(at);
          final target = at + tile.entry;
          if (target.dx > r.left && target.dx < r.right) {
            _connect(r.bottomCenter, lane, target, tile.inLane,
                arrow: tile.lead, head: !tile.isEmpty);
          } else {
            final from = target.dx < r.left ? r.centerLeft : r.centerRight;
            _wire([from, Offset(target.dx, from.dy), target], lane, tile.inLane,
                arrow: tile.lead, head: !tile.isEmpty);
          }
          _label(block.cases[i].label, tile.inLane,
              Offset(target.dx + 4, r.bottom + 10));
        }
        join.draw(top);
      },
    );
  }

  /// Brings [columns] (tile, x, top) back together below [bottom].
  _JoinPlan _joinBranches(
      List<(_Tile, double, double)> columns, double bottom, String lane,
      {required bool useLine}) {
    final open = [
      for (final c in columns)
        if (c.$1.exit != null) c,
    ];
    if (open.isEmpty) return _JoinPlan(bottom, null, lane, null, (_) {});
    if (open.length == 1) {
      // Only one way out: continue from it without a merge.
      final (tile, x, y) = open.single;
      final exit = Offset(x, y) + tile.exit!;
      final end = Offset(0, bottom + 12);
      return _JoinPlan(end.dy, end, tile.outLane, tile.tail, (top) {
        _wire([
          top + exit,
          top + Offset(exit.dx, end.dy - 5),
          top + Offset(0, end.dy - 5),
          top + end,
        ], tile.outLane, tile.outLane, head: false);
      });
    }
    if (useLine) {
      final y = bottom + 14;
      return _JoinPlan(y, Offset(0, y), lane, null, (top) {
        var from = 0.0;
        var to = 0.0;
        for (final (tile, x, tileTop) in open) {
          final exit = Offset(x, tileTop) + tile.exit!;
          from = math.min(from, exit.dx);
          to = math.max(to, exit.dx);
          _wire([
            top + exit,
            top + Offset(exit.dx, y)
          ], tile.outLane, tile.outLane, arrow: tile.tail);
        }
        _wire([
          top + Offset(from, y),
          top + Offset(to, y)
        ], open.first.$1.outLane, open.last.$1.outLane, head: false);
      });
    }
    final center = Offset(0, bottom + 6 + _halfDiamond);
    return _JoinPlan(center.dy + _halfDiamond,
        center + const Offset(0, _halfDiamond), lane, null, (top) {
      _diamond(lane, top + center);
      for (final (tile, x, tileTop) in open) {
        final exit = Offset(x, tileTop) + tile.exit!;
        if (exit.dx.abs() < _halfDiamond) {
          _connect(top + exit, tile.outLane,
              top + center - const Offset(0, _halfDiamond), lane,
              arrow: tile.tail);
          continue;
        }
        _wire([
          top + exit,
          top + Offset(exit.dx, center.dy),
          top + center + Offset(_halfDiamond * exit.dx.sign, 0),
        ], tile.outLane, lane, arrow: tile.tail);
      }
    });
  }

  // --- Loops ---------------------------------------------------------------

  static bool _hasBreak(List<ActivityNode> nodes) =>
      nodes.any((n) => switch (n) {
            Break() => true,
            IfBlock(:final branches, :final elseBody) =>
              branches.any((b) => _hasBreak(b.body)) || _hasBreak(elseBody),
            SwitchBlock(:final cases) => cases.any((c) => _hasBreak(c.body)),
            Partition(:final body) => _hasBreak(body),
            ForkBlock(:final branches) ||
            SplitBlock(:final branches) =>
              branches.any(_hasBreak),
            _ => false,
          });

  _Tile _while(WhileBlock loop) {
    final lane = _lane;
    final body = _sequence(loop.body);
    final backward = loop.backward == null ? null : _action(loop.backward!);
    final size = _conditionSize(loop.condition);
    final exitLabel = _labelSize(loop.endLabel);
    final bodyTop = size.height + _gapFor([loop.isLabel, body.lead?.label]);
    final backTop = bodyTop + body.height + 10;
    final height = backTop + 12;
    final rightAxis = math.max(size.width / 2,
            math.max(body.right, _labelSize(loop.isLabel).width + 4)) +
        12 +
        (backward?.left ?? 0);
    final leftAxis = math.max(size.width / 2 + 12, body.left + 12);
    return _Tile(
      left: math.max(leftAxis, size.width / 2 + exitLabel.width),
      right: rightAxis + (backward?.right ?? 0),
      height: height,
      exit: Offset(0, height),
      inLane: lane,
      outLane: lane,
      draw: (top) {
        final r = _condition(lane, top, loop.condition);
        final at = top + Offset(0, bodyTop);
        final outlets = _collectBreaks(() => body.draw(at));
        _connect(r.bottomCenter, lane, at + body.entry, body.inLane,
            arrow: body.lead, label: loop.isLabel, head: !body.isEmpty);
        if (body.exit != null) {
          _wireBack(at + body.exit!, body.outLane, top.dy + backTop,
              top.dx + rightAxis, r.centerRight, lane, backward, body.tail);
        }
        final x = top.dx - leftAxis;
        final end = top.dy + height;
        _wire([
          r.centerLeft,
          Offset(x, r.center.dy),
          Offset(x, end),
          Offset(top.dx, end),
        ], lane, lane, head: false, midHead: true);
        for (final (from, fromLane) in outlets) {
          _wire([from, Offset(from.dx, from.dy + 5), Offset(x, from.dy + 5)],
              fromLane, lane);
        }
        _label(loop.endLabel, lane,
            r.centerLeft - Offset(exitLabel.width, exitLabel.height));
      },
    );
  }

  _Tile _repeat(RepeatBlock loop) {
    final lane = _lane;
    final body = _sequence(loop.body);
    final endLane = _lane;
    final backward = loop.backward == null ? null : _action(loop.backward!);
    final condition = loop.whileCondition;
    final size = condition == null
        ? const Size(_halfDiamond * 2, _halfDiamond * 2)
        : _conditionSize(condition);
    final hasBreak = _hasBreak(loop.body);
    final yes = _labelSize(loop.isLabel);
    const diamond = _halfDiamond * 2;
    final bodyTop = diamond + _gapFor([body.lead?.label]);
    final conditionTop = bodyTop +
        body.height +
        (body.isEmpty ? 0 : _gapFor([body.tail?.label]));
    final conditionBottom = conditionTop + size.height;
    final mergeTop = conditionBottom + _gapFor([loop.notLabel]);
    final rightAxis = math.max(
            math.max(size.width / 2 + math.max(0, yes.width - 8), body.right),
            _halfDiamond) +
        12 +
        (backward?.left ?? 0);
    final leftAxis =
        math.max(math.max(size.width / 2, body.left), _halfDiamond) + 10;
    final height = hasBreak ? mergeTop + diamond : conditionBottom;
    return _Tile(
      left: hasBreak ? leftAxis : math.max(size.width / 2, body.left),
      right: rightAxis + (backward?.right ?? 0),
      height: height,
      exit: Offset(0, height),
      inLane: lane,
      outLane: endLane,
      tail: hasBreak || loop.notLabel == null
          ? null
          : ActivityArrow(label: loop.notLabel),
      draw: (top) {
        final start = top + const Offset(0, _halfDiamond);
        _diamond(lane, start);
        final at = top + Offset(0, bodyTop);
        final outlets = _collectBreaks(() => body.draw(at));
        if (!body.isEmpty) {
          _connect(top + const Offset(0, diamond), lane, at + body.entry,
              body.inLane,
              arrow: body.lead);
        }
        final conditionAt = top + Offset(0, conditionTop);
        final Rect r;
        if (condition == null) {
          r = Rect.fromCircle(
              center: conditionAt + const Offset(0, _halfDiamond),
              radius: _halfDiamond);
          _diamond(endLane, r.center);
        } else {
          r = _condition(endLane, conditionAt, condition);
        }
        final from = body.isEmpty
            ? top + const Offset(0, diamond)
            : body.exit == null
                ? null
                : at + body.exit!;
        if (from != null) {
          _connect(from, body.outLane, r.topCenter, endLane, arrow: body.tail);
        }
        _wireBack(r.centerRight, endLane, r.center.dy, top.dx + rightAxis,
            start.translate(_halfDiamond, 0), lane, backward, null);
        _label(loop.isLabel, endLane, r.centerRight - Offset(0, yes.height));
        if (!hasBreak) return;
        final merge = top + Offset(0, mergeTop + _halfDiamond);
        _diamond(endLane, merge);
        _connect(r.bottomCenter, endLane, merge - const Offset(0, _halfDiamond),
            endLane,
            label: loop.notLabel);
        final x = top.dx - leftAxis;
        for (final (from, fromLane) in outlets) {
          _wire([
            from,
            Offset(from.dx, from.dy + 5),
            Offset(x, from.dy + 5),
            Offset(x, merge.dy),
            merge.translate(-_halfDiamond, 0),
          ], fromLane, endLane);
        }
      },
    );
  }

  _Outlets _collectBreaks(void Function() draw) {
    _breaks.add([]);
    draw();
    return _breaks.removeLast();
  }

  /// Draws the way back of a loop: from [from] along [y] to the axis [x], up
  /// (through [backward]) and into [to].
  void _wireBack(Offset from, String fromLane, double y, double x, Offset to,
      String lane, _Tile? backward, ActivityArrow? arrow) {
    final start = from.dy == y ? [from] : [from, Offset(from.dx, y)];
    if (backward == null) {
      _wire([...start, Offset(x, y), Offset(x, to.dy), to], fromLane, lane,
          arrow: arrow, midHead: true);
      return;
    }
    final top = Offset(x, (y + to.dy - backward.height) / 2);
    backward.draw(top);
    _wire([
      ...start,
      Offset(x, y),
      top + backward.exit!
    ], fromLane, backward.inLane, arrow: arrow);
    _wire([top + backward.entry, Offset(x, to.dy), to], backward.outLane, lane);
  }

  // --- Parallel branches ---------------------------------------------------

  _Tile _parallel(List<List<ActivityNode>> branches, _Join join,
      {String? label}) {
    final lane = _lane;
    final tiles = [for (final b in branches) _sequence(b)];
    final isLine = join == _Join.line;
    final barHeight = isLine ? 1.5 : 6.0;
    final side = isLine ? 0.0 : 12.0;
    final between = isLine ? 14.0 : 28.0;
    final gap = _gapFor([for (final t in tiles) t.lead?.label]);
    final inner = tiles.map((t) => t.height).fold(0.0, math.max);

    final axes = <double>[];
    var x = side;
    for (final (i, t) in tiles.indexed) {
      if (i > 0) x += between;
      axes.add(x + t.left);
      x = axes.last + math.max(t.right, _labelSize(t.lead?.label).width + 4);
    }
    final width = x + side;
    final center = isLine ? (axes.first + axes.last) / 2 : width / 2;
    final bodyTop = barHeight + gap;
    final bodyBottom = bodyTop + inner;
    final open = tiles.any((t) => t.exit != null);
    final joinTop = bodyBottom + (join == _Join.merge ? 10 : _gap);
    final height = !open
        ? bodyBottom
        : joinTop + (join == _Join.merge ? _halfDiamond * 2 : barHeight);
    final labelWidth = _labelSize(label).width;

    void bar(Offset topCenter) {
      if (isLine) {
        _add(
            lane,
            SceneLine(
              from: topCenter.translate(axes.first - center, 0),
              to: topCenter.translate(axes.last - center, 0),
              head: null,
              stroke: _arrowColor,
              strokeWidth: barHeight,
            ));
        return;
      }
      const ink = Color(0xFF555555);
      _add(
          lane,
          SceneBox(
            rect: Rect.fromLTWH(
                topCenter.dx - center, topCenter.dy, width, barHeight),
            textStyle: _actionText,
            fill: ink,
            stroke: ink,
          ));
    }

    return _Tile(
      left: center,
      right: width - center + (labelWidth == 0 ? 0 : labelWidth + 5),
      height: height,
      exit: open ? Offset(0, height) : null,
      inLane: lane,
      outLane: lane,
      draw: (top) {
        bar(top);
        final target = top + Offset(0, joinTop);
        for (final (i, tile) in tiles.indexed) {
          // Shorter branches are centred against the tallest one.
          final at = top.translate(
              axes[i] - center, bodyTop + (inner - tile.height) / 2);
          tile.draw(at);
          final entry = at + tile.entry;
          if (tile.isEmpty) {
            if (tile.exit != null) {
              _connect(Offset(entry.dx, top.dy + barHeight), tile.inLane,
                  Offset(entry.dx, target.dy), tile.outLane,
                  arrow: tile.lead);
            }
            continue;
          }
          _connect(Offset(entry.dx, top.dy + barHeight), tile.inLane, entry,
              tile.inLane,
              arrow: tile.lead);
          if (tile.exit == null) continue;
          final exit = at + tile.exit!;
          if (join == _Join.merge) {
            final middle = target + const Offset(0, _halfDiamond);
            final dx = exit.dx - target.dx;
            if (dx.abs() < _halfDiamond) {
              _connect(exit, tile.outLane, target, lane, arrow: tile.tail);
            } else {
              _wire([
                exit,
                Offset(exit.dx, middle.dy),
                middle.translate(_halfDiamond * dx.sign, 0),
              ], tile.outLane, lane, arrow: tile.tail);
            }
          } else {
            _connect(
                exit, tile.outLane, Offset(exit.dx, target.dy), tile.outLane,
                arrow: tile.tail);
          }
        }
        if (!open) return;
        if (join == _Join.merge) {
          _diamond(lane, target + const Offset(0, _halfDiamond));
        } else {
          bar(target);
        }
        _label(label, lane,
            target + Offset(width - center + 5, -_labelSize(label).height / 2));
      },
    );
  }
}

enum _Join { bar, merge, line }

/// How a set of branches comes back together.
class _JoinPlan {
  final double height;
  final Offset? exit;
  final String lane;
  final ActivityArrow? tail;
  final void Function(Offset top) draw;
  _JoinPlan(this.height, this.exit, this.lane, this.tail, this.draw);
}
