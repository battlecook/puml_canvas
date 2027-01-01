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
const _slack = 15.0; // taken back where nothing stands beside an arrow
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

  /// Gap below a tile whose [tail] is the label of a condition, which sits
  /// right under it.
  final double? tailGap;

  /// True for a tile without nodes: the flow passes straight through.
  final bool isEmpty;

  /// Frames stand closer to what comes before them.
  final bool isFrame;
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
    this.tailGap,
    this.isEmpty = false,
    this.isFrame = false,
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
  final _Turn turn;

  /// Where the tip of [midHead] is; null for halfway.
  double? mark;
  _Wire(this.points, this.fromLane, this.toLane, this.arrow, this.head,
      this.midHead, this.turn, this.mark);
}

/// Wires between the side of a diamond and a branch; they go around the
/// diamond when the lane of the branch lies on its other side. The way back
/// of a loop, `back`, runs in the rightmost of its lanes.
enum _Turn { none, leave, arrive, back }

class _Frame {
  final Rect rect;
  final Set<String> lanes;
  final double titleHeight;
  final List<SceneShape> Function(Rect) shapes;
  _Frame(this.rect, this.lanes, this.titleHeight, this.shapes);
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

  /// Vertical extent of the arrows drawn with [_slack].
  final _loose = <(double, double)>[];

  /// Labels below conditions of loops, which get closer to these.
  final _sunken = <SceneShape>{};
  String _lane = '';

  late final TextStyle _actionText;
  late final TextStyle _diamondText;
  late final TextStyle _arrowText;
  late final TextStyle _noteText;
  late final TextStyle _frameText;
  late final Color _fill;
  late final Color _border;
  late final Color _diamondFill;
  late final Color _diamondBorder;
  late final Color _arrowColor;
  late final double _stroke;
  late final double _diamondStroke;
  late final double _arrowStroke;
  late final double _noteStroke;
  late final double _corner;
  late final double _textAlign;
  late final double _minWidth;

  _ActivityBuilder(this.d, this.measurer) : style = d.style ?? StyleSheet() {
    const base = TextStyle(color: Color(0xFF000000), fontSize: 12);
    final size = d.decorations.skin.defaultFontSize;
    final common =
        _styled('', size == null ? base : base.copyWith(fontSize: size));
    _actionText = _skinned('activity', _styled('activity', common));
    // Diamonds take over the look of actions, except for the default size.
    final hasSize = size != null ||
        _actionText.fontSize != common.fontSize ||
        common.fontSize != base.fontSize;
    _diamondText = _skinned(
        'activitydiamond',
        _styled('diamond',
            hasSize ? _actionText : _actionText.copyWith(fontSize: 11)));
    final small = common.copyWith(fontSize: size ?? 11, color: base.color);
    _arrowText =
        _skinned('activityarrow', _skinned('arrow', _styled('arrow', small)));
    _noteText =
        _skinned('note', _styled('note', base.copyWith(fontSize: size ?? 13)));
    _frameText = _skinned(
        'partition', _styled('partition', base.copyWith(fontSize: size ?? 14)));
    _fill = _skin('activitybackgroundcolor') ??
        _style('activity', 'BackgroundColor') ??
        _style('', 'BackgroundColor') ??
        const Color(0xFFF1F1F1);
    _border = _skin('activitybordercolor') ??
        _style('activity', 'LineColor') ??
        _style('', 'BorderColor') ??
        _style('', 'LineColor') ??
        const Color(0xFF181818);
    _diamondFill = _skin('activitydiamondbackgroundcolor') ??
        _style('diamond', 'BackgroundColor') ??
        _fill;
    _diamondBorder = _skin('activitydiamondbordercolor') ??
        _style('diamond', 'LineColor') ??
        _border;
    _arrowColor = _skin('activityarrowcolor') ??
        _skin('arrowcolor') ??
        _style('arrow', 'LineColor') ??
        const Color(0xFF181818);
    final skinStroke = _skinNumber('activityborderthickness');
    _stroke = skinStroke ?? _number('activity', 'LineThickness') ?? 0.5;
    _diamondStroke = skinStroke ??
        _number('diamond', 'LineThickness') ??
        (style.theme == null ? 0.5 : _stroke);
    _arrowStroke = skinStroke ??
        _skinNumber('arrowthickness') ??
        _number('arrow', 'LineThickness') ??
        1;
    _noteStroke = _number('note', 'LineThickness') ?? 0.5;
    _corner = (_skinNumber('roundcorner') ??
            _number('activity', 'RoundCorner') ??
            _number('', 'RoundCorner') ??
            25) /
        2;
    _textAlign = switch (style
        .value('activityDiagram', 'activity', 'HorizontalAlignment')
        ?.toLowerCase()) {
      'center' => 0.5,
      'right' => 1,
      _ => 0,
    };
    _minWidth = style.number('activityDiagram', 'element', 'MinimumWidth') ?? 0;
  }

  double? _skinNumber(String name) => double.tryParse(d.skinparams[name] ?? '');

  double? _number(String selector, String property) =>
      style.number('activityDiagram', selector, property);

  /// [base] with the `skinparam <name>Font...` settings.
  TextStyle _skinned(String name, TextStyle base) {
    final look = d.skinparams['${name}fontstyle']?.toLowerCase() ?? '';
    return base.copyWith(
      color: _skin('${name}fontcolor'),
      fontSize: _skinNumber('${name}fontsize'),
      fontFamily: d.skinparams['${name}fontname'],
      fontWeight: look.contains('bold') ? FontWeight.bold : null,
      fontStyle: look.contains('italic') ? FontStyle.italic : null,
    );
  }

  Color? _skin(String name) {
    final raw = d.skinparams[name];
    return raw == null ? null : text_colors.tryParseColor(raw);
  }

  double _shadow(String selector) =>
      parseShadow(d.skinparams['${selector}shadowing'] ??
          style.value('activityDiagram', selector, 'Shadowing') ??
          style.value('activityDiagram', '', 'Shadowing') ??
          d.skinparams['shadowing']) ??
      0;

  Color? _style(String selector, String property) =>
      style.color('activityDiagram', selector, property);

  TextStyle _styled(String selector, TextStyle base) =>
      style.textStyle('activityDiagram', selector, base);

  bool get _headless => d.skinparams['arrowheadcolor']?.toLowerCase() == 'none';

  // --- Assembly ------------------------------------------------------------

  Scene build() {
    final root = _sequence(d.nodes);
    root.draw(Offset.zero);
    final squeezed = _squeeze(root.height);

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
    final bottom = top + squeezed;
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
      if (used.isEmpty) continue;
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
      if (_style('swimlane', 'BackgroundColor') case final band?) {
        out.add(SceneBox(
          rect: Rect.fromLTRB(bounds[order.first]!.$1, 17,
              bounds[order.last]!.$2, 17 + titleHeight - 5),
          textStyle: _laneText,
          fill: band,
          stroke: _transparent,
        ));
      }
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
            stroke: _style('swimlane', 'LineColor') ?? const Color(0xFF000000),
            strokeWidth: _number('swimlane', 'LineThickness') ?? 1.5,
          ));
        }
      }
    }
    final shadow = out.fold(0.0, (s, shape) => math.max(s, shape.shadow));
    return Scene(
      size: Size((x + _margin + 2 + math.max(0, 2 * shadow - 2)).ceilToDouble(),
          (bottom + _margin + 2 + 2 * shadow).ceilToDouble()),
      shapes: out,
      background: d.decorations.skin.backgroundColor,
    );
  }

  /// Takes out the free height beside the loose arrows, where no other branch
  /// has anything to show. Returns what is left of [height].
  double _squeeze(double height) {
    final used = <(double, double)>[
      for (final (_, shape) in [..._shapes, ..._texts])
        if (_sunken.contains(shape))
          (_shapeBounds(shape).top + 10, _shapeBounds(shape).top + 12.1)
        else if (shape is ScenePath)
          (shape.path.getBounds().top, shape.path.getBounds().bottom)
        else if (shape is SceneText)
          // Labels keep a little room above.
          (_shapeBounds(shape).top - 0.8, _shapeBounds(shape).bottom - 0.8)
        else
          (_shapeBounds(shape).top, _shapeBounds(shape).bottom),
      for (final f in _frames) (f.rect.top, f.rect.top + f.titleHeight),
      for (final wire in _wires) ..._extentsOf(wire),
      (height, height),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final cuts = <(double, double)>[];
    var end = 0.0;
    for (final (from, to) in used) {
      if (from - end > 10 && _loose.any((l) => l.$1 < from && l.$2 > end)) {
        cuts.add((end + 5, from - 5));
      }
      end = math.max(end, to);
    }
    if (cuts.isEmpty) return height;
    double map(double y) {
      var result = y;
      for (final (from, to) in cuts) {
        if (y <= from) break;
        result -= math.min(y, to) - from;
      }
      return result;
    }

    for (final list in [_shapes, _texts]) {
      for (var i = 0; i < list.length; i++) {
        final (lane, shape) = list[i];
        final top = shape is ScenePath
            ? shape.path.getBounds().top
            : _shapeBounds(shape).top + (_sunken.contains(shape) ? 10 : 0);
        list[i] = (lane, translateShape(shape, 0, map(top) - top));
      }
    }
    for (final wire in _wires) {
      if (wire.midHead) {
        if (wire.mark ?? _middleOf(wire.points) case final y?) {
          wire.mark = map(y);
        }
      }
      for (var i = 0; i < wire.points.length; i++) {
        final p = wire.points[i];
        wire.points[i] = Offset(p.dx, map(p.dy));
      }
    }
    for (var i = 0; i < _frames.length; i++) {
      final f = _frames[i];
      _frames[i] = _Frame(
          Rect.fromLTRB(
              f.rect.left, map(f.rect.top), f.rect.right, map(f.rect.bottom)),
          f.lanes,
          f.titleHeight,
          f.shapes);
    }
    return map(height);
  }

  /// Vertical extents of the arrow heads and level runs of [wire].
  static Iterable<(double, double)> _extentsOf(_Wire wire) sync* {
    final points = wire.points;
    if (wire.head && points.length > 1) {
      final a = points[points.length - 2], b = points.last;
      yield a.dy == b.dy
          ? (b.dy - 4, b.dy + 4)
          : a.dy < b.dy
              ? (b.dy - 10, b.dy)
              : (b.dy, b.dy + 10);
    }
    // The jog right below a node moves with the rest of its arrow.
    final jog = points.length == 4 && points[1].dy - points[0].dy == 5;
    for (var i = 1; i < points.length && !jog; i++) {
      if (points[i].dy == points[i - 1].dy) yield (points[i].dy, points[i].dy);
    }
    if (!wire.midHead) return;
    final run = _longestOf(points);
    if (run == null) return;
    final y = wire.mark ?? (run.$1.dy + run.$2.dy) / 2;
    yield run.$1.dy < run.$2.dy ? (y - 10, y) : (y, y + 10);
  }

  /// The longest vertical run, if it has room for an arrow head.
  static (Offset, Offset)? _longestOf(List<Offset> points) {
    (Offset, Offset)? longest;
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      if (a.dx != b.dx) continue;
      final length = (b - a).distance;
      if (length >= 30 &&
          (longest == null || length > (longest.$2 - longest.$1).distance)) {
        longest = (a, b);
      }
    }
    return longest;
  }

  static double? _middleOf(List<Offset> points) {
    final run = _longestOf(points);
    return run == null ? null : (run.$1.dy + run.$2.dy) / 2;
  }

  late final _laneText = _styled(
      'swimlane', const TextStyle(color: Color(0xFF000000), fontSize: 18));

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
      // Conditions and the ways around bodies keep more distance.
      final room = shape is SceneDiamond && shape.cornerDepth != null ? 10 : 0;
      include(r.left - room, r.right + room);
    }
    for (final wire in _wires) {
      if (_goesAround(wire)) {
        final (at, dx) = wire.turn == _Turn.leave
            ? (wire.points.first.dx, 12.0)
            : (wire.points.last.dx, 18.0);
        if (lane == (wire.turn == _Turn.leave ? wire.fromLane : wire.toLane)) {
          final x = at + dx * _side(wire);
          include(x, x);
        }
      }
      if (wire.turn == _Turn.back &&
          wire.fromLane != wire.toLane &&
          _laneIndex(lane) ==
              math.max(_laneIndex(wire.fromLane), _laneIndex(wire.toLane))) {
        final x = wire.points.map((p) => p.dx).reduce(math.max);
        include(x, x);
      }
      if (wire.fromLane != lane || wire.toLane != lane) continue;
      final room = wire.midHead ? 14 : 0;
      for (final p in wire.points) {
        include(p.dx - room, p.dx + room);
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

  int _laneIndex(String id) => d.swimlanes.indexWhere((l) => l.id == id);

  /// The side of its diamond, -1 or 1, on which a turning [wire] is attached.
  double _side(_Wire wire) => wire.turn == _Turn.leave
      ? (wire.points[1].dx - wire.points.first.dx).sign
      : (wire.points.first.dx - wire.points.last.dx).sign;

  bool _goesAround(_Wire wire) {
    if (wire.turn != _Turn.leave && wire.turn != _Turn.arrive ||
        wire.fromLane == wire.toLane) {
      return false;
    }
    final (diamond, branch) = wire.turn == _Turn.leave
        ? (wire.fromLane, wire.toLane)
        : (wire.toLane, wire.fromLane);
    return (_laneIndex(branch) - _laneIndex(diamond)) * _side(wire) < 0;
  }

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
      final inner = leftStart && !identical(p, source.last);
      points.add(p.translate(
          inner && wire.turn == _Turn.back
              ? math.max(from, to)
              : leftStart
                  ? to
                  : from,
          top));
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
    if (_goesAround(wire)) {
      final side = _side(wire);
      final a = points.first, b = points.last;
      if (wire.turn == _Turn.leave) {
        final x = a.dx + 12 * side, y = b.dy - 14;
        points
          ..clear()
          ..addAll([
            a,
            Offset(x, a.dy),
            Offset(x, y),
            Offset(b.dx, y),
            b,
          ]);
      } else {
        final start = Offset(source.first.dx + from, a.dy);
        final x = b.dx + 18 * side, y = b.dy - 18;
        points
          ..clear()
          ..addAll([
            start,
            Offset(start.dx, y),
            Offset(x, y),
            Offset(x, b.dy),
            b,
          ]);
      }
    }
    final color = arrow?.color ?? _arrowColor;
    final dotted = arrow?.dotted ?? false;
    final dashed = dotted || (arrow?.dashed ?? false);
    final width = arrow?.bold ?? false
        ? math.max(2.0, _arrowStroke)
        : dashed
            ? math.max(1.5, _arrowStroke)
            : _arrowStroke;
    final dash = dotted ? (1.0, 3.0) : (7.0, 7.0);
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
    var middle = Offset.zero;
    if (marked > 0) {
      final a = points[marked - 1], b = points[marked];
      final y = wire.mark == null ? double.nan : wire.mark! + top;
      middle = y > math.min(a.dy, b.dy) && y < math.max(a.dy, b.dy)
          ? Offset(a.dx, y)
          : Offset.lerp(a, b, 0.5)!;
    }
    return [
      for (var i = 1; i < points.length; i++) ...[
        if (i == marked)
          SceneLine(
            from: points[i - 1],
            to: middle,
            head: head,
            stroke: color,
            strokeWidth: width,
            dashed: dashed,
            dash: dash,
          ),
        SceneLine(
          from: i == marked ? middle : points[i - 1],
          to: points[i],
          head: wire.head && i == points.length - 1 ? head : null,
          stroke: color,
          strokeWidth: width,
          dashed: dashed,
          dash: dash,
        ),
      ],
    ];
  }

  // --- Drawing helpers -----------------------------------------------------

  void _add(String lane, SceneShape shape) => _shapes.add((lane, shape));

  void _wire(List<Offset> points, String from, String to,
          {ActivityArrow? arrow,
          bool head = true,
          bool midHead = false,
          _Turn turn = _Turn.none,
          double? mark}) =>
      _wires.add(_Wire(points, from, to, arrow, head, midHead, turn, mark));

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

  /// Gap for a transition with a label of its own, `-> label;`, to be marked
  /// with [_loosen].
  double _arrowGap(ActivityArrow? arrow) =>
      _gap + _slack + _labelSize(arrow?.label).height;

  void _loosen(Offset from, Offset to) => _loose.add((from.dy, to.dy));

  /// Gap between a condition and what follows on its axis.
  double _branchGap(String? label) {
    final height = _labelSize(label).height;
    return height == 0 ? _gap : 18 + height / 2;
  }

  /// Connects two points on vertical axes, jogging when they differ. The
  /// label starts [labelDy] below the start.
  void _connect(Offset from, String fromLane, Offset to, String toLane,
      {ActivityArrow? arrow,
      String? label,
      bool head = true,
      double labelDy = 10.8}) {
    final points = (from.dx - to.dx).abs() < 0.01
        ? [from, to]
        : [
            from,
            Offset(from.dx, from.dy + 5),
            Offset(to.dx, from.dy + 5),
            to,
          ];
    _wire(points, fromLane, toLane, arrow: arrow, head: head);
    _label(label ?? arrow?.label, toLane,
        Offset(to.dx + 4, from.dy + (label == null ? labelDy : 0)));
  }

  void _diamond(String lane, Offset center) => _add(
      lane,
      SceneDiamond(
        rect: Rect.fromCircle(center: center, radius: _halfDiamond),
        textStyle: _diamondText,
        shadow: _shadow('diamond'),
        fill: _diamondFill,
        stroke: _diamondBorder,
        strokeWidth: _diamondStroke,
      ));

  TextBlock _block(String text, TextStyle style) =>
      TextBlock([(text.replaceAll(r'\n', '\n'), style)], measurer,
          strict: true);

  void _addBlock(String lane, TextBlock block, Offset center,
      {double align = 0.5, (double, double)? span}) {
    final shapes = <SceneShape>[];
    block.paint(shapes, center - block.size.center(Offset.zero),
        align: align, span: span);
    _texts.addAll([for (final shape in shapes) (lane, shape)]);
  }

  double get _lineHeight => measurer.measure('X', _diamondText).height;

  Size _conditionSize(String text) {
    if (text.trim().isEmpty) {
      return const Size(_halfDiamond * 2, _halfDiamond * 2);
    }
    final block = _block(text, _diamondText);
    // Empty lines around a diagram count.
    final blank = text.contains('{{')
        ? (RegExp(r'^\s*\\n').hasMatch(text) ? 1 : 0) * _lineHeight +
            (RegExp(r'\\n\s*$').hasMatch(text) ? 1 : 0) * _lineHeight
        : 0.0;
    return Size(math.max(block.size.width, 24) + _halfDiamond * 2,
        math.max(_halfDiamond * 2, block.size.height + blank));
  }

  /// Draws a condition centred on [topCenter]'s axis.
  Rect _condition(String lane, Offset topCenter, String text) {
    final size = _conditionSize(text);
    final rect = Rect.fromLTWH(
        topCenter.dx - size.width / 2, topCenter.dy, size.width, size.height);
    _add(
        lane,
        SceneDiamond(
          rect: rect,
          cornerDepth: _halfDiamond,
          textStyle: _diamondText,
          shadow: _shadow('diamond'),
          fill: _diamondFill,
          stroke: _diamondBorder,
          strokeWidth: _diamondStroke,
        ));
    if (text.trim().isNotEmpty) {
      _addBlock(lane, _block(text, _diamondText), rect.center, align: 0);
    }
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
    for (var n = 0; n < nodes.length; n++) {
      final node = nodes[n];
      switch (node) {
        case ActivityArrow():
          pending = _merge(pending, node);
        case SwimlaneChange(:final id):
          _lane = id;
        case ActivityLabel():
          break;
        case ActivityGoto() when tiles.isNotEmpty && tiles.last.exit != null:
          // An arrow that leads away; the jump itself is not drawn.
          tiles.add(_Tile(
            left: 0,
            right: 0,
            height: 0,
            exit: null,
            inLane: _lane,
            outLane: _lane,
            draw: (_) {},
          ));
          arrows.add(pending);
          pending = null;
          ended = true;
        case Detach() || Kill() || ActivityGoto() when tiles.isNotEmpty:
          tiles.last = _ending(tiles.last);
          ended = true;
        case Detach() || Kill() || ActivityGoto():
          ended = true;
        case WhileBlock()
            when n == nodes.length - 2 &&
                (nodes.last is StopNode || nodes.last is EndNode) &&
                !_hasBreak(node.body):
          // The end hangs from the exit, beside the body.
          tiles.add(_while(node, end: nodes.last));
          arrows.add(pending);
          pending = null;
          n++;
        case WhileBlock()
            when n + 1 < nodes.length && nodes[n + 1] is SwimlaneChange:
          final next = (nodes[n + 1] as SwimlaneChange).id;
          tiles.add(_while(node, leaves: next != _lane));
          arrows.add(pending);
          pending = null;
          ended = false;
        case Action(:final note?)
            when n + 1 < nodes.length && nodes[n + 1] is StandaloneNote:
          final notes = [note];
          for (; n + 1 < nodes.length; n++) {
            final next = nodes[n + 1];
            if (next is! StandaloneNote) break;
            notes.add(next.note);
          }
          tiles.add(_action(node, notes: notes));
          arrows.add(pending);
          pending = null;
          ended = false;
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

    final sequence = _stack(tiles, arrows, pending);
    return leading == null ? sequence : _withNote(sequence, leading);
  }

  /// Puts [tiles] below each other; [arrows] lead to each of them, [pending]
  /// away from the last.
  _Tile _stack(List<_Tile> tiles, List<ActivityArrow?> arrows,
      [ActivityArrow? pending]) {
    bool labelsCondition(int i) =>
        tiles[i - 1].tailGap != null &&
        arrows[i]?.label == null &&
        tiles[i].lead?.label == null;
    final offsets = <double>[];
    var y = 0.0;
    var left = 0.0;
    var right = 0.0;
    for (var i = 0; i < tiles.length; i++) {
      if (i > 0) {
        final arrow = _between(tiles, arrows, i);
        y += tiles[i - 1].exit == null
            ? _gap / 2
            : labelsCondition(i)
                ? tiles[i - 1].tailGap!
                : tiles[i].isFrame && arrow?.label == null
                    ? _gap / 2
                    : _arrowGap(arrow);
        right = math.max(right, _labelSize(arrow?.label).width + 8);
      }
      offsets.add(y);
      y += tiles[i].height;
      left = math.max(left, tiles[i].left);
      right = math.max(right, tiles[i].right);
    }
    final last = tiles.last;
    final exit = last.exit;
    return _Tile(
      left: left,
      right: right,
      height: y,
      entry: tiles.first.entry,
      exit: exit == null ? null : exit + Offset(0, offsets.last),
      inLane: tiles.first.inLane,
      outLane: last.outLane,
      lead: _merge(arrows.first, tiles.first.lead),
      tail: _merge(last.tail, pending),
      tailGap: pending?.label == null ? last.tailGap : null,
      draw: (top) {
        for (var i = 0; i < tiles.length; i++) {
          final at = top + Offset(0, offsets[i]);
          tiles[i].draw(at);
          if (i == 0) continue;
          final previous = tiles[i - 1];
          if (previous.exit == null) continue;
          final from = top + Offset(0, offsets[i - 1]) + previous.exit!;
          final labelled = labelsCondition(i);
          if (!labelled) _loosen(from, at + tiles[i].entry);
          _connect(
            from,
            previous.outLane,
            at + tiles[i].entry,
            tiles[i].inLane,
            arrow: _between(tiles, arrows, i),
            labelDy: labelled ? 0 : 17.5,
          );
        }
      },
    );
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
      dotted: a.dotted || b.dotted,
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
            _add(
                lane,
                SceneCircle(
                  center: c,
                  radius: 10,
                  shadow: _shadow('circle'),
                  fill: _skin('activitystartcolor') ??
                      _endColor('start', 'BackgroundColor'),
                  stroke: _endColor('start', 'LineColor'),
                ));
          }),
        StopNode() => _circle(11, ends: true, (lane, c) {
            _add(
                lane,
                SceneCircle(
                  center: c,
                  radius: 11,
                  shadow: _shadow('circle'),
                  fill: _endColor('stop', 'BackgroundColor'),
                  stroke: _endColor('stop', 'LineColor'),
                  ring: true,
                ));
          }),
        EndNode() => _circle(10, ends: true, (lane, c) {
            final ink = _endColor('end', 'LineColor');
            _add(
                lane,
                SceneCircle(
                    center: c,
                    radius: 10,
                    shadow: _shadow('circle'),
                    fill: _transparent,
                    stroke: ink,
                    strokeWidth: 1.5));
            _cross(lane, c, 6.2, 2.5, ink);
          }),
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
        Kill() ||
        ActivityGoto() ||
        ActivityArrow() ||
        ActivityLabel() ||
        SwimlaneChange() =>
          throw StateError('handled by _sequence'),
      };

  static const _nodeInk = Color(0xFF222222);

  Color _endColor(String selector, String property) =>
      _style(selector, property) ?? _style('circle', property) ?? _nodeInk;

  void _cross(String lane, Offset c, double r, double width, Color ink) {
    for (final sign in [1.0, -1.0]) {
      _add(
          lane,
          SceneLine(
            from: c + Offset(-r, -r * sign),
            to: c + Offset(r, r * sign),
            head: null,
            stroke: ink,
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
            shadow: _shadow('circle'),
            fill: node.color ?? _style('circle', 'BackgroundColor') ?? _fill,
            stroke: _style('circle', 'LineColor') ?? _border,
            strokeWidth: _number('circle', 'LineThickness') ?? 0.5,
          ));
      final text = _actionText;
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

  static const _notePad = 6.0;

  Size _noteSize(ActivityNoteAttachment note) {
    final text = _block(note.text, _noteText).size;
    return Size(text.width + _notePad * 2 + 9, text.height + 10);
  }

  Color _noteFill(ActivityNoteAttachment note) =>
      note.color ??
      _skin('notebackgroundcolor') ??
      _style('note', 'BackgroundColor') ??
      const Color(0xFFFEFFDD);

  Color get _noteBorder =>
      _skin('notebordercolor') ??
      _style('note', 'LineColor') ??
      const Color(0xFF181818);

  void _drawNote(String lane, Rect rect, ActivityNoteAttachment note) {
    _add(
        lane,
        SceneNote(
          rect: rect,
          text: '',
          textStyle: _noteText,
          shadow: _shadow('note'),
          fill: _noteFill(note),
          stroke: _noteBorder,
          strokeWidth: _noteStroke,
          foldSize: 10,
        ));
    final block = _block(note.text, _noteText);
    _addBlock(
        lane,
        block,
        rect.topLeft +
            const Offset(_notePad, 5) +
            block.size.center(Offset.zero),
        align: 0,
        span: (rect.left, rect.right));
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

  /// An emoji that is the whole `<<icon>>` is drawn large.
  TextBlock _actionBlock(Action a, String? kind) => _block(
      a.text,
      kind == 'icon' && RegExp(r'^\s*<:[\w+-]+:>\s*$').hasMatch(a.text)
          ? _actionText.copyWith(fontSize: 24)
          : _actionText);

  _Tile _action(Action a, {List<ActivityNoteAttachment>? notes}) {
    final lane = _lane;
    final kind = a.stereotype?.toLowerCase().replaceAll(RegExp(r'\s'), '');
    final text = _actionBlock(a, kind).size;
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
    notes ??= [if (a.note case final note?) note];
    // Several notes stand closer and have no pointers.
    final apart = notes.length > 1 ? 10.0 : _gap;
    final sides = [
      for (final side in [NotePosition.leftOf, NotePosition.rightOf])
        [
          for (final note in notes)
            if ((note.position == NotePosition.rightOf) ==
                (side == NotePosition.rightOf))
              (note, _noteSize(note)),
        ],
    ];
    double widthOf(int side) =>
        sides[side].fold(0.0, (w, n) => math.max(w, n.$2.width + apart));
    double heightOf(int side) =>
        sides[side].fold(-_gap, (h, n) => h + n.$2.height + _gap);
    final height = math.max(box.height, math.max(heightOf(0), heightOf(1)));
    final offsetY = (height - box.height) / 2;
    return _Tile(
      left: box.width / 2 + widthOf(0),
      right: box.width / 2 + widthOf(1),
      height: height,
      entry: Offset(0, offsetY),
      exit: Offset(0, offsetY + box.height),
      inLane: lane,
      outLane: lane,
      draw: (top) {
        final rect = top.translate(-box.width / 2, offsetY) & box;
        for (final (i, side) in sides.indexed) {
          var y = top.dy + (height - heightOf(i)) / 2;
          for (final (note, size) in side) {
            final x =
                i == 1 ? rect.right + apart : rect.left - apart - size.width;
            _drawNote(lane, Offset(x, y) & size, note);
            y += size.height + _gap;
            if (note.floating || notes!.length > 1) continue;
            final edge = i == 1 ? x : x + size.width;
            final tip = i == 1 ? rect.right : rect.left;
            _add(
                lane,
                ScenePolygon(
                  points: [
                    Offset(edge, rect.center.dy - 4),
                    Offset(tip, rect.center.dy),
                    Offset(edge, rect.center.dy + 4),
                  ],
                  closed: false,
                  fill: _noteFill(note),
                  stroke: _noteBorder,
                  strokeWidth: _noteStroke,
                ));
          }
        }
        _drawAction(lane, rect, a, kind);
      },
    );
  }

  void _drawAction(String lane, Rect r, Action a, String? kind) {
    final fill = a.color ?? _fill;
    void polygon(List<Offset> points, {bool closed = true, Color? color}) =>
        _add(
            lane,
            ScenePolygon(
              points: points,
              closed: closed,
              fill: color ?? fill,
              shadow: closed ? _shadow('activity') : 0,
              stroke: _border,
              strokeWidth: _stroke,
            ));
    void rectangle() => _add(
        lane,
        SceneBox(
          rect: r,
          textStyle: _actionText,
          shadow: _shadow('activity'),
          fill: fill,
          stroke: _border,
          strokeWidth: _stroke,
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
        final glass = Rect.fromLTRB(r.center.dx - r.height / 3,
            r.bottom - r.height * 2 / 3, r.center.dx + r.height / 3, r.bottom);
        polygon([
          glass.topLeft,
          glass.topRight,
          glass.bottomLeft,
          glass.bottomRight,
        ]);
      case 'task' || 'object':
        rectangle();
      default:
        _add(
            lane,
            SceneRoundedBox(
              rect: r,
              textStyle: _actionText,
              shadow: _shadow('activity'),
              fill: fill,
              stroke: _border,
              strokeWidth: _stroke,
              cornerRadius: math.min(_corner, r.shortestSide / 2),
            ));
    }
    _addBlock(lane, _actionBlock(a, kind), r.center + Offset(textDx, 0),
        align: _textAlign, span: (r.left, r.right));
  }

  // --- Containers ----------------------------------------------------------

  static const _framePad = 10.0;

  _Tile _partition(Partition p) {
    final body = _sequence(p.body);
    final title = measurer.measure(p.name, _frameText);
    final isTab =
        p.kind == PartitionKind.partition || p.kind == PartitionKind.group;
    // A long title widens the frame on both sides.
    final spare =
        math.max(0.0, title.width - body.left - body.right) / 2 + _framePad;
    final left = body.left + spare;
    final right = body.right + spare;
    final top = title.height + 20;
    final height = top + body.height + (isTab ? 12 : 20);
    final exit = body.exit;
    return _Tile(
      left: left,
      right: right,
      height: height,
      isFrame: true,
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
          if (_shapes.length == before) body.inLane,
        };
        // Outer frames go first so nested ones stay visible.
        _frames.insert(
            slot,
            _Frame(
              Rect.fromLTRB(at.dx - left, at.dy, at.dx + right, at.dy + height),
              lanes,
              title.height + 10,
              (rect) => _frameShapes(p, rect, title),
            ));
      },
    );
  }

  List<SceneShape> _frameShapes(Partition p, Rect r, Size title) {
    final stroke = _skin('partitionbordercolor') ??
        _style('partition', 'LineColor') ??
        const Color(0xFF000000);
    final width = _number('partition', 'LineThickness') ?? 1.5;
    final centered =
        p.kind == PartitionKind.rectangle || p.kind == PartitionKind.card;
    SceneLine line(Offset a, Offset b) => SceneLine(
        from: a, to: b, head: null, stroke: stroke, strokeWidth: width);
    final fill = p.color ??
        _skin('partitionbackgroundcolor') ??
        _style('partition', 'BackgroundColor') ??
        _transparent;
    final isPackage = p.kind == PartitionKind.package;
    // The tab of a package stands on top of its body.
    final tab = r.left + title.width + 6;
    final bottom = r.top + title.height + (isPackage ? 6 : 3);
    return [
      if (isPackage)
        ScenePolygon(
          points: [
            r.topLeft,
            Offset(tab, r.top),
            Offset(tab + 7, bottom),
            Offset(r.right, bottom),
            r.bottomRight,
            r.bottomLeft,
          ],
          shadow: _shadow('partition'),
          fill: fill,
          stroke: stroke,
          strokeWidth: width,
        )
      else
        SceneBox(
          rect: r,
          textStyle: _frameText,
          shadow: _shadow('partition'),
          fill: fill,
          stroke: stroke,
          strokeWidth: width,
          cornerRadius: (_number('partition', 'RoundCorner') ?? 0) / 2,
        ),
      if (p.name.isNotEmpty)
        SceneText(
          offset: centered
              ? Offset(r.center.dx - title.width / 2, r.top + 2)
              : isPackage
                  ? r.topLeft + const Offset(4, 2)
                  : r.topLeft + const Offset(3, 1),
          text: p.name,
          textStyle: _frameText,
        ),
      if (p.kind == PartitionKind.card)
        line(Offset(r.left, bottom + 1), Offset(r.right, bottom + 1)),
      if (isPackage) line(Offset(r.left, bottom), Offset(tab + 7, bottom)),
      if (!centered && !isPackage && p.name.isNotEmpty) ...[
        line(Offset(r.left, bottom), Offset(tab - 6, bottom)),
        line(Offset(tab - 6, bottom), Offset(tab + 4, bottom - 10)),
        line(Offset(tab + 4, bottom - 10), Offset(tab + 4, r.top)),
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
    final yes = branch.thenLabel, no = block.elseLabel;
    final thenAside = _isAside(branch.body), noAside = _isAside(block.elseBody);
    if (thenAside != noAside) {
      return thenAside
          ? _ifAside(branch.condition, yes, then, no, otherwise, lane)
          : _ifAside(branch.condition, no, otherwise, yes, then, lane);
    }
    if (then.isEmpty == otherwise.isEmpty) {
      return _ifColumns(branch, no, then, otherwise, lane);
    }
    return then.isEmpty
        ? _ifSingle(branch.condition, no, otherwise, yes, then.lead, lane)
        : _ifSingle(branch.condition, yes, then, no, otherwise.lead, lane);
  }

  /// A lone node that ends the flow sits beside its condition.
  static bool _isAside(List<ActivityNode> body) => switch (body) {
        [StopNode() || EndNode()] => true,
        [Action(), Detach() || Kill()] => true,
        _ => false,
      };

  /// [aside] stands to the right of the condition, [below] follows on the
  /// axis.
  _Tile _ifAside(String condition, String? asideLabel, _Tile aside,
      String? belowLabel, _Tile below, String lane) {
    final size = _conditionSize(condition);
    final label = _labelSize(asideLabel);
    final height = math.max(size.height, aside.height);
    final conditionTop = (height - size.height) / 2;
    final asideX = size.width / 2 + _gap + label.width + aside.left;
    final head = _Tile(
      left: size.width / 2,
      right: asideX + aside.right,
      height: height,
      entry: Offset(0, conditionTop),
      exit: Offset(0, conditionTop + size.height),
      inLane: lane,
      outLane: lane,
      tail: belowLabel == null ? null : ActivityArrow(label: belowLabel),
      tailGap: belowLabel == null
          ? null
          : math.max(_gap / 2, _branchGap(belowLabel) - conditionTop),
      draw: (top) {
        final r = _condition(lane, top.translate(0, conditionTop), condition);
        final at = top.translate(asideX, (height - aside.height) / 2);
        aside.draw(at);
        _wire([
          r.centerRight,
          Offset(at.dx - aside.left, r.center.dy),
        ], lane, aside.inLane, arrow: aside.lead);
        _label(asideLabel, lane, r.centerRight.translate(0, -label.height));
      },
    );
    return below.isEmpty ? head : _stack([head, below], [null, null]);
  }

  /// Only one branch has content: it follows on the axis and the other path,
  /// the rail, runs down its side.
  _Tile _ifSingle(String condition, String? bodyLabel, _Tile body,
      String? railLabel, ActivityArrow? railArrow, String lane) {
    final size = _conditionSize(condition);
    // The rail keeps clear of a body in a lane further right.
    final side = _laneIndex(body.inLane) > _laneIndex(lane) ? -1.0 : 1.0;
    final label = body.lead?.label ?? bodyLabel;
    final other = railArrow?.label ?? railLabel;
    final otherSize = _labelSize(other);
    final x = math.max(size.width / 2,
            body.inLane != lane ? 0.0 : (side > 0 ? body.right : body.left)) +
        12;
    final bodyTop = size.height + _branchGap(label);
    final joins = body.exit != null;
    final useLine = _joinWithLine || !joins;
    final tailSize = _labelSize(body.tail?.label);
    final mergeTop = bodyTop +
        body.height +
        (useLine
            ? 22
            : tailSize.height == 0
                ? _gap
                : 10.8 + tailSize.height);
    final height = mergeTop + (useLine ? 0 : _halfDiamond * 2);
    final outer = math.max(x, size.width / 2 + otherSize.width);
    return _Tile(
      left: math.max(body.left, side < 0 ? outer : size.width / 2),
      right: math.max(body.right, side > 0 ? outer : size.width / 2),
      height: height,
      exit: Offset(0, height),
      inLane: lane,
      outLane: lane,
      draw: (top) {
        final r = _condition(lane, top, condition);
        final at = top + Offset(0, bodyTop);
        body.draw(at);
        _connect(r.bottomCenter, lane, at + body.entry, body.inLane,
            arrow: _plain(body.lead), label: label);
        final merge = top + Offset(0, mergeTop);
        if (joins) {
          _connect(at + body.exit!, body.outLane, merge, lane,
              arrow: _plain(body.tail));
          _label(body.tail?.label, lane, merge.translate(6, -tailSize.height));
        }
        final from = side > 0 ? r.centerRight : r.centerLeft;
        _label(other, lane,
            from.translate(side > 0 ? 0 : -otherSize.width, -otherSize.height));
        final rail = top.dx + x * side;
        if (useLine) {
          _wire(
              [from, Offset(rail, from.dy), Offset(rail, merge.dy)], lane, lane,
              arrow: railArrow, head: joins, midHead: !joins);
          _wire([Offset(rail, merge.dy), merge], lane, lane,
              arrow: railArrow, head: false);
        } else {
          final center = merge + const Offset(0, _halfDiamond);
          _diamond(lane, center);
          _wire([
            from,
            Offset(rail, from.dy),
            Offset(rail, center.dy),
            center.translate(_halfDiamond * side, 0),
          ], lane, lane, arrow: railArrow, midHead: true);
        }
      },
    );
  }

  /// [arrow] without its label, for wires labelled separately.
  static ActivityArrow? _plain(ActivityArrow? arrow) => arrow == null
      ? null
      : ActivityArrow(
          color: arrow.color,
          dashed: arrow.dashed,
          dotted: arrow.dotted,
          bold: arrow.bold,
          hidden: arrow.hidden,
        );

  _Tile _ifColumns(IfBranch branch, String? elseLabel, _Tile then,
      _Tile otherwise, String lane) {
    final size = _conditionSize(branch.condition);
    final yes = then.lead?.label ?? branch.thenLabel;
    final no = otherwise.lead?.label ?? elseLabel;
    final thenLabel = _labelSize(yes), otherLabel = _labelSize(no);
    final spread = math.max(
        size.width / 2 + 10, (then.right + _columnGap + otherwise.left) / 2);
    final crosses = then.inLane != lane || otherwise.inLane != lane;
    final bodyTop = size.height + (crosses ? _gap : _gap / 2);
    final bottom = bodyTop + math.max(then.height, otherwise.height);
    final join = _joinBranches([
      (then, -spread, bodyTop),
      (otherwise, spread, bodyTop),
    ], bottom, lane, useLine: _joinWithLine);
    double outer(_Tile tile, double extent, Size label) => math.max(
        spread + (tile.isEmpty ? 14 : extent), size.width / 2 + label.width);
    return _Tile(
      left: outer(then, then.left, thenLabel),
      right: outer(otherwise, otherwise.right, otherLabel),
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
              arrow: tile.lead,
              head: !tile.isEmpty,
              midHead: tile.isEmpty,
              turn: _Turn.leave);
        }
        _label(yes, lane,
            r.centerLeft - Offset(thenLabel.width, thenLabel.height));
        _label(no, lane, r.centerRight - Offset(0, otherLabel.height));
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
      var axis = math.max(half, bodies[i].left);
      if (i > 0) {
        final entry = _labelSize(block.branches[i].entryLabel).width;
        axis = math.max(
            x + 10 + bodies[i].left,
            axes.last +
                sizes[i - 1].width / 2 +
                math.max(_columnGap, entry + 10) +
                half);
      }
      axes.add(axis);
      x = axis + math.max(half, bodies[i].right);
    }
    final lastRight = axes.last + sizes.last.width / 2;
    final elseAxis = math.max(
        x + 10 + otherwise.left,
        lastRight +
            _labelSize(block.elseLabel).width +
            10 +
            math.max(4, otherwise.left));
    final width = elseAxis + (otherwise.isEmpty ? 14 : otherwise.right);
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
            arrow: otherwise.lead,
            head: !otherwise.isEmpty,
            midHead: otherwise.isEmpty);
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
    var axis = half + 10 + bodies.map((b) => b.left).reduce(math.max);
    for (final (i, b) in block.branches.indexed) {
      axis = math.max(
          axis, sizes[i].width / 2 + _labelSize(b.thenLabel).width + 6);
    }
    final rail = axis + bodies.map((b) => b.right).reduce(math.max);
    // Conditions stand left of the axis on which the flow goes on.
    final conditions = (half - rail) / 2;
    final tops = <double>[];
    var y = 0.0;
    for (final (i, body) in bodies.indexed) {
      tops.add(y);
      final next =
          i + 1 < bodies.length ? block.branches[i + 1].entryLabel : null;
      y += sizes[i].height + body.height + _gapFor([next]);
    }
    final elseTop = y;
    final open = bodies.any((b) => b.exit != null) || otherwise.exit != null;
    final mergeTop =
        otherwise.isEmpty ? elseTop + 18 : elseTop + otherwise.height + _gap;
    final height = open ? mergeTop + _halfDiamond * 2 : mergeTop;
    return _Tile(
      left: math.max(half - conditions, otherwise.left),
      right: math.max(rail + conditions, otherwise.right),
      height: height,
      entry: Offset(conditions, 0),
      exit: open ? Offset(0, height) : null,
      inLane: lane,
      outLane: lane,
      draw: (top) {
        final merge = top + Offset(0, mergeTop + _halfDiamond);
        final railX = top.dx + conditions + rail;
        double? railTop;
        late Rect r;
        for (final (i, body) in bodies.indexed) {
          final branch = block.branches[i];
          final above = i == 0 ? null : r;
          r = _condition(
              lane, top + Offset(conditions, tops[i]), branch.condition);
          if (above != null) {
            _connect(above.bottomCenter, lane, r.topCenter, lane,
                label: branch.entryLabel);
          }
          final at = Offset(r.center.dx + axis, r.bottom);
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
            final y = exit.dy + 15;
            final isFirst = railTop == null;
            railTop ??= y;
            _wire([
              exit,
              Offset(exit.dx, y),
              Offset(railX, y)
            ], body.outLane, lane, arrow: body.tail, head: !isFirst);
          }
        }
        final below = otherwise.isEmpty
            ? merge - const Offset(0, _halfDiamond)
            : top + Offset(0, elseTop) + otherwise.entry;
        final jog = top.dy + elseTop - 15;
        _wire([
          r.bottomCenter,
          Offset(r.center.dx, jog),
          Offset(below.dx, jog),
          below,
        ], lane, otherwise.inLane, arrow: otherwise.lead);
        _label(
            block.elseLabel,
            lane,
            Offset(r.center.dx + 4,
                (r.bottom + jog - _labelSize(block.elseLabel).height) / 2));
        if (!otherwise.isEmpty) otherwise.draw(top + Offset(0, elseTop));
        if (!open) return;
        _diamond(lane, merge);
        if (!otherwise.isEmpty && otherwise.exit != null) {
          _connect(top + Offset(0, elseTop) + otherwise.exit!,
              otherwise.outLane, merge - const Offset(0, _halfDiamond), lane,
              arrow: otherwise.tail);
        }
        if (railTop != null) {
          _wire([
            Offset(railX, railTop),
            Offset(railX, merge.dy),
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
        size.height + 10 + labels.map((s) => s.height).reduce(math.max) * 2;
    final axes = <double>[];
    var x = 0.0;
    for (var i = 0; i < bodies.length; i++) {
      if (i > 0) x += _columnGap;
      var axis = x + bodies[i].left;
      if (i > 0 && i == bodies.length - 1) {
        // The outer columns clear the condition.
        axis = math.max(axis, axes.first + size.width + 30);
      }
      axes.add(axis);
      x = axes.last + math.max(bodies[i].right, labels[i].width);
    }
    final center = (axes.first + axes.last) / 2;
    final columns = [
      for (var i = 0; i < bodies.length; i++)
        (bodies[i], axes[i] - center, bodyTop),
    ];
    final bottom = bodyTop + bodies.map((b) => b.height).reduce(math.max);
    final join =
        _joinBranches(columns, bottom, lane, useLine: false, always: true);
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
                arrow: tile.lead, head: !tile.isEmpty, turn: _Turn.leave);
          }
          _label(block.cases[i].label, tile.inLane,
              Offset(target.dx, r.bottom + 5.5));
        }
        join.draw(top);
      },
    );
  }

  /// Brings [columns] (tile, x, top) back together below [bottom].
  _JoinPlan _joinBranches(
      List<(_Tile, double, double)> columns, double bottom, String lane,
      {required bool useLine, bool always = false}) {
    final open = [
      for (final c in columns)
        if (c.$1.exit != null) c,
    ];
    if (open.isEmpty) return _JoinPlan(bottom, null, lane, null, (_) {});
    if (open.length == 1 && !always) {
      // Only one way out: continue from it without a merge.
      final (tile, x, y) = open.single;
      final exit = Offset(x, y) + tile.exit!;
      final end = Offset(exit.dx, bottom);
      return _JoinPlan(end.dy, end, tile.outLane, tile.tail, (top) {
        if (exit.dy < end.dy) {
          _wire([top + exit, top + end], tile.outLane, tile.outLane,
              arrow: _plain(tile.tail), head: false);
        }
      });
    }
    if (useLine) {
      final y = bottom + _gapFor([for (final c in open) c.$1.tail?.label]);
      return _JoinPlan(y, Offset(0, y), lane, null, (top) {
        var from = 0.0;
        var to = 0.0;
        for (final (tile, x, tileTop) in open) {
          final exit = Offset(x, tileTop) + tile.exit!;
          from = math.min(from, exit.dx);
          to = math.max(to, exit.dx);
          _connect(
              top + exit, tile.outLane, top + Offset(exit.dx, y), tile.outLane,
              arrow: tile.tail);
        }
        _wire([
          top + Offset(from, y),
          top + Offset(to, y)
        ], open.first.$1.outLane, open.last.$1.outLane, head: false);
      });
    }
    bool onAxis((_Tile, double, double) c) =>
        (c.$2 + c.$1.exit!.dx).abs() < _halfDiamond;
    var gap = 6.0;
    if (always || open.any((c) => c.$1.outLane != lane)) gap = 10;
    if (open.any(onAxis)) gap = _gap;
    for (final (tile, _, _) in open) {
      final height = _labelSize(tile.tail?.label).height;
      if (height > 0) gap = math.max(gap, height - 1.2);
    }
    final center = Offset(0, bottom + gap + _halfDiamond);
    return _JoinPlan(center.dy + _halfDiamond,
        center + const Offset(0, _halfDiamond), lane, null, (top) {
      _diamond(lane, top + center);
      for (final (tile, x, tileTop) in open) {
        final exit = Offset(x, tileTop) + tile.exit!;
        if (onAxis((tile, x, tileTop))) {
          _connect(top + exit, tile.outLane,
              top + center - const Offset(0, _halfDiamond), lane,
              arrow: tile.tail);
          continue;
        }
        final side = exit.dx.sign;
        final end = top + center + Offset(_halfDiamond * side, 0);
        _wire([
          top + exit,
          top + Offset(exit.dx, center.dy),
          end,
        ], tile.outLane, lane, arrow: tile.tail, turn: _Turn.arrive);
        final label = _labelSize(tile.tail?.label);
        _label(tile.tail?.label, lane,
            end.translate(side < 0 ? -label.width : 0, -label.height));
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

  /// [end] is a node that ends the flow right after the loop.
  ///
  /// With [leaves] the flow goes on in another lane, so it stays on the rail.
  _Tile _while(WhileBlock loop, {ActivityNode? end, bool leaves = false}) {
    final lane = _lane;
    final body = _sequence(loop.body);
    final backward = loop.backward == null ? null : _action(loop.backward!);
    final size = _conditionSize(loop.condition);
    final exitLabel = _labelSize(loop.endLabel);
    final label = body.lead?.label ?? loop.isLabel;
    final tailLabel = _labelSize(body.tail?.label);
    final sameLane = _lane == lane;
    final last = end == null || !sameLane ? null : _node(end);
    final half = size.width / 2;
    final bodyTop = size.height + _gapFor([label]) + _slack;
    final backTop = bodyTop + body.height + 10;
    final lastTop = size.height + _gap + _slack;
    final height = math.max(
        backTop + (tailLabel.height == 0 ? 12 : tailLabel.height + 4),
        last == null ? 0.0 : lastTop + last.height);
    final rightAxis = math.max(half, body.right) + 12 + (backward?.left ?? 0);
    final leftAxis = last == null
        ? math.max(half, body.left) + 12
        : math.max(half + 12.7, body.left + last.left + 10);
    leaves = leaves || !sameLane;
    final tile = _Tile(
      left: math.max(leftAxis + (last?.left ?? 0), half + exitLabel.width),
      right: math.max(rightAxis + (backward?.right ?? 0),
          math.max(tailLabel.width, _labelSize(label).width + 4)),
      height: height,
      exit: last == null ? Offset(leaves ? -leftAxis : 0, height) : null,
      inLane: lane,
      outLane: lane,
      draw: (top) {
        final r = _condition(lane, top, loop.condition);
        final at = top + Offset(0, bodyTop);
        final outlets = _collectBreaks(() => body.draw(at));
        _loosen(r.bottomCenter, at + body.entry);
        _connect(r.bottomCenter, lane, at + body.entry, body.inLane,
            arrow: _plain(body.lead), head: !body.isEmpty);
        if (_labelSize(label).height > 0) {
          _label(label, body.inLane,
              Offset(at.dx + body.entry.dx + 4, r.bottom + 11));
          _sunken.add(_texts.last.$2);
        }
        if (body.exit != null) {
          _wireBack(at + body.exit!, body.outLane, top.dy + backTop,
              top.dx + rightAxis, r.centerRight, lane, backward, body.tail,
              mark: (r.bottom + 1 + top.dy + backTop) / 2);
          _label(body.tail?.label, body.outLane,
              Offset(at.dx + body.exit!.dx, top.dy + backTop));
        }
        final x = top.dx - leftAxis;
        if (last != null) {
          final at = Offset(x, top.dy + lastTop);
          last.draw(at);
          _loosen(r.bottomLeft, at);
          _wire([r.centerLeft, Offset(x, r.center.dy), at], lane, lane);
        } else {
          final y = top.dy + height;
          _wire([
            r.centerLeft,
            Offset(x, r.center.dy),
            Offset(x, y),
            if (!leaves) Offset(top.dx, y),
          ], lane, lane,
              head: false, midHead: true, mark: (r.bottom + 1 + y) / 2);
        }
        for (final (from, fromLane) in outlets) {
          _wire([from, Offset(from.dx, from.dy + 5), Offset(x, from.dy + 5)],
              fromLane, lane);
        }
        _label(loop.endLabel, lane,
            r.centerLeft - Offset(exitLabel.width, exitLabel.height));
      },
    );
    return end == null || last != null
        ? tile
        : _stack([tile, _node(end)], [null, null]);
  }

  _Tile _repeat(RepeatBlock loop) {
    final lane = _lane;
    final first = loop.first == null ? null : _action(loop.first!);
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
    final startExit = first?.exit ?? const Offset(0, diamond);
    final bodyTop = (first?.height ?? diamond) + _arrowGap(body.lead);
    final conditionTop =
        bodyTop + body.height + (body.isEmpty ? 0 : _arrowGap(body.tail));
    final conditionBottom = conditionTop + size.height;
    final mergeTop = conditionBottom + _gapFor([loop.notLabel]);
    final startRight = first?.right ?? _halfDiamond;
    final double rightAxis;
    if (backward == null) {
      rightAxis = math.max(
              math.max(
                  size.width / 2 + math.max(0, yes.width - 12), body.right),
              startRight) +
          12;
    } else {
      final clear = yes.width == 0 ? 10 : yes.width + 6.5;
      rightAxis = math.max(
              size.width / 2 + clear, math.max(body.right, startRight) + 10) +
          backward.left;
    }
    final startLeft = first?.left ?? _halfDiamond;
    final leftAxis =
        math.max(math.max(size.width / 2, body.left), startLeft) + 10;
    final height = hasBreak ? mergeTop + diamond : conditionBottom;
    return _Tile(
      left: hasBreak ? leftAxis : leftAxis - 10,
      right: rightAxis + (backward?.right ?? 0),
      height: height,
      exit: Offset(0, height),
      inLane: lane,
      outLane: endLane,
      tail: hasBreak || loop.notLabel == null
          ? null
          : ActivityArrow(label: loop.notLabel),
      tailGap:
          hasBreak || loop.notLabel == null ? null : _gapFor([loop.notLabel]),
      entry: first?.entry ?? Offset.zero,
      draw: (top) {
        final Offset start;
        if (first == null) {
          final center = top + const Offset(0, _halfDiamond);
          _diamond(lane, center);
          start = center.translate(_halfDiamond, 0);
        } else {
          first.draw(top);
          start = top + Offset(startRight, (first.entry.dy + startExit.dy) / 2);
        }
        final at = top + Offset(0, bodyTop);
        final outlets = _collectBreaks(() => body.draw(at));
        if (!body.isEmpty) {
          _loosen(top + startExit, at + body.entry);
          _connect(top + startExit, lane, at + body.entry, body.inLane,
              arrow: body.lead, labelDy: 17.5);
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
            ? top + startExit
            : body.exit == null
                ? null
                : at + body.exit!;
        if (from != null) {
          _loosen(from, r.topCenter);
          _connect(from, body.outLane, r.topCenter, endLane,
              arrow: body.tail, labelDy: 17.5);
        }
        _wireBack(r.centerRight, endLane, r.center.dy, top.dx + rightAxis,
            start, lane, backward, null);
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
      String lane, _Tile? backward, ActivityArrow? arrow,
      {double? mark}) {
    final start = from.dy == y ? [from] : [from, Offset(from.dx, y)];
    if (backward == null) {
      _wire([...start, Offset(x, y), Offset(x, to.dy), to], fromLane, lane,
          arrow: arrow, midHead: true, turn: _Turn.back, mark: mark);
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
    final endLane = _lane;
    final isLine = join == _Join.line;
    final barHeight = isLine ? 1.5 : 6.0;
    final side = isLine ? 0.0 : 12.0;
    final between = isLine ? 14.0 : 28.0;
    double room(Iterable<String?> labels) {
      final gap = _gapFor(labels);
      return gap == _gap ? gap + _slack : gap;
    }

    final gap = room([for (final t in tiles) t.lead?.label]);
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
    final joinTop = bodyBottom +
        (join == _Join.merge
            ? 10
            : room([for (final t in tiles) t.tail?.label]));
    final height = !open
        ? bodyBottom
        : joinTop + (join == _Join.merge ? _halfDiamond * 2 : barHeight);
    final labelWidth = _labelSize(label).width;

    void bar(String lane, Offset topCenter, {Iterable<double>? ends}) {
      if (isLine) {
        final xs = ends ?? axes.map((x) => x - center);
        _add(
            lane,
            SceneLine(
              from: topCenter.translate(xs.reduce(math.min), 0),
              to: topCenter.translate(xs.reduce(math.max), 0),
              head: null,
              stroke: _arrowColor,
              strokeWidth: barHeight,
            ));
        return;
      }
      final ink = _skin('activitybarcolor') ??
          _style('activityBar', 'BackgroundColor') ??
          const Color(0xFF555555);
      _add(
          lane,
          SceneRoundedBox(
            rect: Rect.fromLTWH(
                topCenter.dx - center, topCenter.dy, width, barHeight),
            textStyle: _actionText,
            shadow: _shadow('activitybar'),
            fill: ink,
            stroke: ink,
            cornerRadius: 2.5,
          ));
    }

    return _Tile(
      left: center,
      right: width - center + (labelWidth == 0 ? 0 : labelWidth + 5),
      height: height,
      exit: open ? Offset(0, height) : null,
      inLane: lane,
      outLane: endLane,
      draw: (top) {
        bar(lane, top);
        final target = top + Offset(0, joinTop);
        if (gap == _gap + _slack) _loosen(top, top + Offset(0, bodyTop));
        if (joinTop - bodyBottom == _gap + _slack) {
          _loosen(top + Offset(0, bodyBottom), target);
        }
        for (final (i, tile) in tiles.indexed) {
          // Shorter branches are centred against the tallest one.
          final at = top.translate(
              axes[i] - center, bodyTop + (inner - tile.height) / 2);
          tile.draw(at);
          final entry = at + tile.entry;
          if (tile.isEmpty) {
            if (tile.exit != null) {
              _connect(Offset(entry.dx, top.dy + barHeight), lane,
                  Offset(entry.dx, target.dy), endLane,
                  arrow: tile.lead);
            }
            continue;
          }
          _connect(
              Offset(entry.dx, top.dy + barHeight), lane, entry, tile.inLane,
              arrow: tile.lead);
          if (tile.exit == null) continue;
          final exit = at + tile.exit!;
          if (join == _Join.merge) {
            final middle = target + const Offset(0, _halfDiamond);
            final dx = exit.dx - target.dx;
            if (dx.abs() < _halfDiamond) {
              _connect(exit, tile.outLane, target, endLane, arrow: tile.tail);
            } else {
              _wire([
                exit,
                Offset(exit.dx, middle.dy),
                middle.translate(_halfDiamond * dx.sign, 0),
              ], tile.outLane, endLane, arrow: tile.tail);
            }
          } else {
            _connect(exit, tile.outLane, Offset(exit.dx, target.dy), endLane,
                arrow: tile.tail);
          }
        }
        if (!open) return;
        if (join == _Join.merge) {
          _diamond(endLane, target + const Offset(0, _halfDiamond));
        } else {
          bar(endLane, target, ends: [
            0,
            for (final (i, tile) in tiles.indexed)
              if (tile.exit case final exit?) axes[i] - center + exit.dx,
          ]);
        }
        _label(label, endLane,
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
