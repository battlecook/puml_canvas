import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const _clear = Color(0x00000000);
const _ink = Color(0xFF333333);
const _signal = Color(0xFF006400);
const _margin = 10.0;

/// Between the frame and the drawings in it.
const _pad = 5.0;

/// Height of a value (`concise`, `rectangle`) and length of its points.
const _boxHeight = 24.0;
const _point = 12.0;

/// Between two states of a `robust` participant.
const _step = 20.0;

/// Pixels between two ticks, unless there is a `scale`.
const _tickWidth = 50.0;

/// More ticks than this are thinned out.
const _maxTicks = 5000;

/// Timing diagrams.
class TimingLayout implements DiagramLayout {
  const TimingLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! TimingDiagram) {
      throw ArgumentError('TimingLayout expects TimingDiagram');
    }
    if (diagram.lanes.isEmpty && diagram.decorations.title == null) {
      return const Scene(size: Size.zero, shapes: []);
    }
    return _Builder(diagram, measurer).build();
  }
}

class _Lane {
  final TimingLane lane;

  /// `robust`: states from top to bottom.
  final List<({String name, String label})> states;

  /// `analog`: the range and its labels.
  final double min;
  final double max;
  final List<(double, String)> ticks;

  var top = 0.0;

  /// Below the title.
  var content = 0.0;
  var bottom = 0.0;

  /// Top of the signal itself, below comments, notes and constraints.
  var body = 0.0;

  _Lane(
    this.lane, {
    this.states = const [],
    this.min = 0,
    this.max = 0,
    this.ticks = const [],
  });

  TimingLaneKind get kind => lane.kind;
  bool get isBox =>
      kind == TimingLaneKind.concise || kind == TimingLaneKind.rectangle;
}

class _Builder {
  final TimingDiagram d;
  final TextMeasurer measurer;
  final shapes = <SceneShape>[];

  late final List<_Lane> lanes = [for (final l in d.lanes) _prepare(l)];
  late final Map<String, _Lane> byAlias = {
    for (final l in lanes) l.lane.alias: l
  };

  /// First and last time, and the time between two ticks.
  late final double first;
  late final double last;
  late final double tick;
  late final double pixels;

  /// Where drawings start, and the place of [first].
  var left = 0.0;
  var origin = 0.0;
  late final double right = x(last);
  late double bottom;

  _Builder(this.d, this.measurer);

  double x(double time) => origin + (time - first) * pixels;

  // Styles --------------------------------------------------------------

  static const _diagram = 'timingDiagram';

  List<String> _selectors(TimingLane lane) => [
        if (lane.stereotype != null) '.${lane.stereotype}',
        lane.kind.name,
        '',
      ];

  String? _value(List<String> selectors, String property) {
    for (final s in selectors) {
      final value = d.style?.value(_diagram, s, property);
      if (value != null) return value;
    }
    return null;
  }

  Color? _color(List<String> selectors, String property) {
    final raw = _value(selectors, property);
    return raw == null ? null : tryParseColor(raw);
  }

  double? _number(List<String> selectors, String property) =>
      double.tryParse(_value(selectors, property) ?? '');

  TextStyle _text(List<String> selectors, double size,
      {bool bold = false, Color color = _ink}) {
    final style = _value(selectors, 'FontStyle')?.toLowerCase();
    return TextStyle(
      color: _color(selectors, 'FontColor') ?? color,
      fontSize: _number(selectors, 'FontSize') ?? size,
      fontFamily: _value(selectors, 'FontName'),
      fontWeight: (style?.contains('bold') ?? bold) ? FontWeight.bold : null,
      fontStyle:
          style != null && style.contains('italic') ? FontStyle.italic : null,
    );
  }

  late final double _frameWidth = _number(const [''], 'LineThickness') ?? 0.5;
  late final Color _frame = _color(const [''], 'LineColor') ?? _ink;
  late final TextStyle _titleText = _text(const [''], 14, bold: true);
  late final TextStyle _noteText = _text(const ['note', ''], 13, bold: true);
  late final TextStyle _constraintText =
      _text(const ['constraintArrow'], 12, color: const Color(0xFF8B0000));

  TextStyle _laneText(TimingLane lane) => _text(
        _selectors(lane),
        lane.kind == TimingLaneKind.rectangle ||
                lane.kind == TimingLaneKind.analog
            ? 14
            : 12,
        bold: const {
          TimingLaneKind.concise,
          TimingLaneKind.rectangle,
          TimingLaneKind.analog,
        }.contains(lane.kind),
      );

  // Pen -----------------------------------------------------------------

  void _path(Path path,
          {Color fill = _clear,
          Color stroke = _clear,
          double width = 1,
          (double, double)? dash}) =>
      shapes.add(ScenePath(
          path: path,
          fill: fill,
          stroke: stroke,
          strokeWidth: width,
          dash: dash));

  void _line(Offset a, Offset b, Color color, double width,
          [(double, double)? dash]) =>
      _path(
          Path()
            ..moveTo(a.dx, a.dy)
            ..lineTo(b.dx, b.dy),
          stroke: color,
          width: width,
          dash: dash);

  /// Lines of text, one below the other.
  List<TextBlock> _lines(String text, TextStyle style) => [
        for (final line in text.split('\n'))
          TextBlock.plain(line, style, measurer)
      ];

  static Size _sizeOf(List<TextBlock> lines) => Size(
        lines.fold(0, (w, l) => math.max(w, l.size.width)),
        lines.fold(0, (h, l) => h + l.size.height),
      );

  void _write(List<TextBlock> lines, Offset at) {
    for (final line in lines) {
      line.paint(shapes, at);
      at += Offset(0, line.size.height);
    }
  }

  // Preparation ---------------------------------------------------------

  _Lane _prepare(TimingLane lane) {
    final all = [if (lane.initial != null) lane.initial!, ...lane.changes];
    if (lane.kind == TimingLaneKind.robust) {
      final states = [...lane.states];
      final known = {for (final s in states) s.name};
      final seen = [
        for (final state in all)
          if (!state.isHidden)
            for (final v in state.values)
              if (known.add(v)) (name: v, label: v)
      ];
      // Without an order, new states go on top.
      return _Lane(lane,
          states: states.isEmpty ? seen.reversed.toList() : states + seen);
    }
    if (lane.kind != TimingLaneKind.analog) return _Lane(lane);

    final values = [for (final s in all) double.tryParse(s.values.first) ?? 0];
    var min =
        double.tryParse(lane.min ?? '') ?? values.fold<double>(0, math.min);
    var max = double.tryParse(lane.max ?? '') ??
        values.fold<double>(double.negativeInfinity, math.max);
    if (!max.isFinite) max = min + 1;
    if (max < min) (min, max) = (max, min);
    if (max == min) max = min + 1;
    final whole = lane.min != null &&
        !lane.min!.contains('.') &&
        !lane.max!.contains('.');
    String label(double v) =>
        whole && v == v.roundToDouble() ? '${v.round()}' : _dot(v);
    final tick = lane.tick;
    return _Lane(
      lane,
      min: min,
      max: max,
      ticks: tick == null || (max - min) / tick > 500
          ? [(min, lane.min ?? label(min)), (max, lane.max ?? label(max))]
          : [
              for (var i = (min / tick).ceil(); i <= (max / tick).floor(); i++)
                (i * tick, label(i * tick))
            ],
    );
  }

  /// `3.0` on every platform.
  static String _dot(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(1) : '$v';

  /// The end of the first period of a clock is a time of its own.
  late final _periods = [
    for (final l in d.lanes)
      if (l.clockPeriod case final period?) period
  ];

  void _scale() {
    final times = [
      ..._periods,
      ...d.axis.times,
      if (d.axis.times.isEmpty)
        for (final l in d.lanes)
          for (final c in l.changes) c.time
    ];
    first = times.isEmpty ? 0 : times.reduce(math.min);
    final latest = times.isEmpty ? 0.0 : times.reduce(math.max);
    final scale = d.axis.scale;
    if (scale != null) {
      tick = scale.units;
      pixels = scale.pixels / scale.units;
    } else {
      var step = 0;
      for (final t in times) {
        step = step.gcd(t.floor().abs());
      }
      tick = math.max(step, 1).toDouble();
      pixels = _tickWidth / tick;
    }
    last = latest + tick;
  }

  /// Room on the left for the names of the states and for what is before
  /// the first time.
  void _reserve() {
    var column = _pad;
    var before = 0.0;
    for (final l in lanes) {
      final style = _laneText(l.lane);
      final labels = switch (l.kind) {
        TimingLaneKind.robust => [for (final s in l.states) s.label],
        TimingLaneKind.analog => [for (final t in l.ticks) t.$2],
        _ => const <String>[],
      };
      var width = 0.0;
      for (final label in labels) {
        width = math.max(width, _sizeOf(_lines(label, style)).width);
      }
      if (labels.isNotEmpty) {
        column = math.max(
            column, width + _pad + (l.kind == TimingLaneKind.analog ? 6 : 0));
      }
    }
    for (final l in lanes) {
      final initial = l.lane.initial;
      if (initial == null || l.kind == TimingLaneKind.analog) continue;
      before = math.max(
          before, l.isBox ? _initialWidth(l, initial) + _pad - column : 40);
    }
    left = _margin + column;
    origin = left + math.max(before, 0);
  }

  double _initialWidth(_Lane l, TimingState s) =>
      _sizeOf(_lines(s.values.join(','), _laneText(l.lane))).width + 2 * _point;

  /// The highest state of the `robust` [l] during [c].
  double _highest(_Lane l, TimingConstraint c) {
    final from = math.min(c.from, c.to), to = math.max(c.from, c.to);
    var top = double.infinity;
    final all = [
      if (l.lane.initial != null) l.lane.initial!,
      ...l.lane.changes
    ];
    for (final (i, s) in all.indexed) {
      final starts =
          i == 0 && l.lane.initial != null ? double.negativeInfinity : s.time;
      final ends = i + 1 < all.length ? all[i + 1].time : double.infinity;
      if (s.isHidden || starts >= to && starts > from || ends <= from) continue;
      for (final v in s.values) {
        top = math.min(top, _stateY(l, v) - l.body);
      }
    }
    return top.isFinite ? top : 10;
  }

  /// Height for comments, constraints and notes of [l], by kind.
  ({double notes, double constraints, double comments, double below}) _extras(
      _Lane l) {
    var notes = 0.0, below = 0.0, constraints = 0.0, comments = 0.0;
    for (final n in d.notes) {
      if (n.lane != l.lane.alias) continue;
      final height = _noteSize(n).height + 10;
      n.above
          ? notes = math.max(notes, height)
          : below = math.max(below, height);
    }
    for (final c in d.constraints) {
      if (c.lane != l.lane.alias) continue;
      final height = _sizeOf(_lines(c.label, _constraintText)).height;
      constraints = math.max(
          constraints,
          switch (l.kind) {
            _ when l.isBox => height,
            // Above the state, where there may be room.
            TimingLaneKind.robust => height + 2 * _pad - _highest(l, c),
            _ => height + _pad,
          });
    }
    if (l.isBox) {
      for (final s in [l.lane.initial, ...l.lane.changes]) {
        if (s?.comment case final comment?) {
          comments = math.max(
              comments, _sizeOf(_lines(comment, _laneText(l.lane))).height);
        }
      }
    }
    return (
      notes: notes,
      constraints: constraints,
      comments: comments,
      below: below
    );
  }

  Size _noteSize(TimingNote n) {
    final text = _sizeOf(_lines(n.text, _noteText));
    return Size(text.width + 21, text.height + 10);
  }

  void _stack() {
    var y = _margin;
    for (final l in lanes) {
      l.top = y;
      final title = _sizeOf(_lines(l.lane.label, _titleText)).height;
      l.content = y +
          (!l.lane.titled
              ? 1
              : l.lane.compact
                  ? title - 1
                  : title + 1);
      final extra = _extras(l);
      l.body = l.content + extra.notes + extra.constraints + extra.comments;
      l.bottom = l.body +
          switch (l.kind) {
            TimingLaneKind.robust => math.max(l.states.length, 1) * _step + 8,
            TimingLaneKind.clock || TimingLaneKind.binary => 30,
            TimingLaneKind.analog => l.lane.height ?? 100,
            _ => _boxHeight + 15,
          } +
          extra.below;
      y = l.bottom;
    }
    bottom = y;
  }

  // Drawing -------------------------------------------------------------

  Scene build() {
    _scale();
    _reserve();
    _stack();
    final frame = right + _pad;

    for (final h in d.highlights) {
      _path(Path()..addRect(Rect.fromLTRB(x(h.from), _margin, x(h.to), bottom)),
          fill: h.color ??
              _color(const ['highlight'], 'BackgroundColor') ??
              const Color(0xFFEEEEEE));
    }
    if (lanes.any((l) => !l.lane.compact)) {
      for (final at in [_margin, frame]) {
        _line(Offset(at, _margin), Offset(at, bottom), _frame, _frameWidth);
      }
    }
    final ticks = [
      for (var i = 0; i <= math.min((last - first) / tick, _maxTicks); i++)
        first + i * tick
    ];
    for (final t in ticks) {
      _line(Offset(x(t), _margin), Offset(x(t), bottom), _frame, 0.5, (3, 5));
    }

    for (final l in lanes) {
      _title(l, frame);
      switch (l.kind) {
        case TimingLaneKind.robust:
          _robust(l);
        case TimingLaneKind.binary:
          _binary(l);
        case TimingLaneKind.clock:
          _clock(l);
        case TimingLaneKind.analog:
          _analog(l);
        case TimingLaneKind.concise || TimingLaneKind.rectangle:
          _boxes(l);
      }
    }
    d.notes.forEach(_note);
    d.constraints.forEach(_constraint);
    if (!d.axis.hidden) _axis(ticks);
    d.messages.forEach(_message);
    for (final h in d.highlights) {
      final color =
          h.lineColor ?? _color(const ['highlight', ''], 'LineColor') ?? _ink;
      for (final t in [h.from, h.to]) {
        _line(Offset(x(t), _margin), Offset(x(t), bottom), color, 2, (4, 4));
      }
      if (h.label case final label?) {
        _write(
            _lines(label,
                _text(const ['highlight'], 12, color: const Color(0xFF000000))),
            Offset(x(h.from) + 3, _margin + 2));
      }
    }

    final background = d.decorations.skin.backgroundColor ??
        _color(const ['document', ''], 'BackgroundColor');
    final axisHeight =
        measurer.measure('0', _text(const ['timeline', ''], 11)).height;
    final inner = wrapWithDecorations(
      Scene(
        size: Size(frame + _margin, bottom + axisHeight + _margin),
        shapes: shapes,
        background: background,
      ),
      d.decorations,
      measurer,
      legendStyle: _text(const ['legend', ''], 14, bold: true),
    );
    return Scene(
      size: Size(
        (inner.size.width + 2 * _margin).floorToDouble() + 1,
        (inner.size.height + 2 * _margin).floorToDouble() + 1,
      ),
      shapes: [
        for (final shape in inner.shapes)
          translateShape(shape, _margin, _margin)
      ],
      background: inner.background,
    );
  }

  void _title(_Lane l, double frame) {
    if (!l.lane.compact) {
      _line(Offset(_margin, l.top), Offset(frame, l.top), _frame, _frameWidth);
    }
    if (!l.lane.titled) return;
    final text = _lines(l.lane.label, _titleText);
    _write(text, Offset(_margin + _pad, l.top));
    if (l.lane.compact) return;
    final end = _margin + _pad + _sizeOf(text).width + 1;
    _path(
        Path()
          ..moveTo(_margin, l.content)
          ..lineTo(end, l.content)
          ..lineTo(end + 10, l.top),
        stroke: _frame,
        width: _frameWidth);
  }

  Color _lineColor(TimingLane lane, [Color fallback = _signal]) =>
      _color(_selectors(lane), 'LineColor') ?? fallback;

  double _lineWidth(TimingLane lane, double fallback) =>
      _number(
          d.style?.theme == null
              ? (_selectors(lane)..removeLast())
              : _selectors(lane),
          'LineThickness') ??
      fallback;

  /// The states of [l] with the places where they start and end.
  List<(TimingState, double, double)> _spans(_Lane l) {
    final changes = l.lane.changes;
    final initial = l.lane.initial;
    return [
      if (initial != null)
        (
          initial,
          l.isBox ? origin - _initialWidth(l, initial) : left,
          changes.isEmpty ? right : x(changes.first.time)
        ),
      for (final (i, c) in changes.indexed)
        (c, x(c.time), i + 1 < changes.length ? x(changes[i + 1].time) : right),
    ];
  }

  double _stateY(_Lane l, String name) =>
      l.body + 10 + _step * l.states.indexWhere((s) => s.name == name);

  void _robust(_Lane l) {
    final style = _laneText(l.lane);
    final width = l.states.fold(
        0.0, (w, s) => math.max(w, _sizeOf(_lines(s.label, style)).width));
    for (final (i, s) in l.states.indexed) {
      final text = _lines(s.label, style);
      final size = _sizeOf(text);
      _write(
          text,
          Offset(math.max(_margin + _pad, left - _pad - width),
              l.body + 10 + i * _step + 1 - size.height / 2));
    }
    _levels(l, 2, (s) => [for (final v in s.values) _stateY(l, v)]);
  }

  static bool _isLow(String value) => const {
        'low',
        '0',
        'false',
        'down',
        'off',
        'no',
        'l',
        '{-}',
      }.contains(value.toLowerCase());

  void _binary(_Lane l) => _levels(
      l, 2, (s) => [for (final v in s.values) l.body + (_isLow(v) ? 22 : 8)]);

  /// Lines at the heights of the states, joined by vertical ones.
  void _levels(
      _Lane l, double width, List<double> Function(TimingState) heights) {
    final color = _lineColor(l.lane);
    width = _lineWidth(l.lane, width);
    final style = _laneText(l.lane);
    // Binary signals are low until told otherwise.
    final binary = l.kind == TimingLaneKind.binary;
    List<double>? before;
    if (binary && l.lane.initial == null && l.lane.changes.isNotEmpty) {
      final y = l.body + 22;
      before = [y, y];
      final start = x(l.lane.changes.first.time);
      if (start > origin) {
        _line(Offset(origin, y), Offset(start, y), color, width);
      }
    }
    for (final (s, from, to) in _spans(l)) {
      if (s.isHidden) {
        before = null;
        continue;
      }
      final ys = heights(s);
      final top = ys.reduce(math.min), low = ys.reduce(math.max);
      if (before != null) {
        final above = math.min(before.first, top);
        final below = math.max(before.last, low);
        _line(Offset(from, above), Offset(from, below), color, width);
      }
      if (top == low) {
        _line(Offset(from, top), Offset(to, top), color, width);
      } else {
        final hatch = Path();
        if (l.kind == TimingLaneKind.robust) {
          hatch.addRect(Rect.fromLTRB(from, top, to, low));
        }
        final step = math.max(5.0, (to - from) / _maxTicks);
        for (var at = from; at <= to; at += step) {
          hatch
            ..moveTo(at, top)
            ..lineTo(at, low);
        }
        _path(hatch, fill: s.color ?? _clear, stroke: color, width: width);
      }
      if (s.comment case final comment?) {
        final text = _lines(comment, style);
        _write(text,
            Offset(from + 2, binary ? l.body + 8 : low - _sizeOf(text).height));
      }
      before = [top, low];
    }
  }

  void _clock(_Lane l) {
    final period = l.lane.clockPeriod ?? tick;
    final pulse = l.lane.clockPulse ?? period / 2;
    final color = _lineColor(l.lane);
    final width = _lineWidth(l.lane, 1.5);
    final high = l.body + 8, low = l.body + 22;
    if (period * pixels < 1 || (last - first) / period > 4 * _maxTicks) {
      // Too dense to tell the edges apart.
      _path(Path()..addRect(Rect.fromLTRB(x(first), high, right, low)),
          fill: color, stroke: color);
      return;
    }
    final path = Path();
    var n = math.max(0, ((first - l.lane.clockOffset) / period).floor());
    double rise() => l.lane.clockOffset + n * period;
    final starts = first >= rise() && first < rise() + pulse;
    path.moveTo(x(first), low);
    if (starts) path.lineTo(x(first), high);
    for (;; n++) {
      final up = rise(), down = up + pulse;
      if (up > last) break;
      if (up > first) {
        path
          ..lineTo(x(up), low)
          ..lineTo(x(up), high);
      }
      if (down > last) break;
      if (down > first) {
        path
          ..lineTo(x(down), high)
          ..lineTo(x(down), low);
      }
    }
    path.lineTo(right, last >= rise() && last < rise() + pulse ? high : low);
    _path(path, stroke: color, width: width);
  }

  double _analogY(_Lane l, double value) {
    final height = (l.lane.height ?? 100) - 16;
    return l.body + 8 + height * (l.max - value) / (l.max - l.min);
  }

  void _analog(_Lane l) {
    final style = _laneText(l.lane);
    for (final (value, label) in l.ticks) {
      final text = _lines(label, style);
      final size = _sizeOf(text);
      final y = _analogY(l, value);
      _write(text, Offset(left - 3 - size.width, y - size.height / 2));
      if (l.lane.tick != null) {
        _line(Offset(left, y), Offset(right, y), _frame, 0.5, (3, 5));
      }
    }
    final states = _spans(l);
    if (states.isEmpty) return;
    final path = Path();
    for (final (i, (s, start, _)) in states.indexed) {
      final from = math.max(start, origin);
      final y = _analogY(l, double.tryParse(s.values.first) ?? 0);
      i == 0 ? path.moveTo(from, y) : path.lineTo(from, y);
      if (i == states.length - 1) path.lineTo(right, y);
    }
    _path(path,
        stroke: _lineColor(l.lane, _ink), width: _lineWidth(l.lane, 0.5));
  }

  void _boxes(_Lane l) {
    final concise = l.kind == TimingLaneKind.concise;
    final style = _laneText(l.lane);
    final line = _lineColor(l.lane, concise ? _signal : _ink);
    final width = _lineWidth(l.lane, concise ? 1.5 : 0.5);
    final fill = _color(_selectors(l.lane), 'BackgroundColor') ??
        (concise ? const Color(0xFFE2E2F0) : const Color(0xFFF1F1F1));
    final top = l.body + _pad, low = top + _boxHeight;
    final middle = top + _boxHeight / 2;
    final point = concise ? _point : 0.0;
    final spans = _spans(l);
    for (final (i, (s, from, to)) in spans.indexed) {
      if (s.isHidden) continue;
      final value = s.values.join(',');
      if (value == '{-}') {
        _line(Offset(from, middle), Offset(to, middle), line, width);
        continue;
      }
      final opensLeft = i == 0 && l.lane.initial != null;
      final opensRight = i == spans.length - 1;
      final path = Path();
      if (opensRight) {
        path.moveTo(to, top);
      } else {
        path
          ..moveTo(to, middle)
          ..lineTo(to - point, top);
      }
      if (opensLeft) {
        path.lineTo(from, top);
        path.moveTo(from, low);
      } else {
        path
          ..lineTo(from + point, top)
          ..lineTo(from, middle)
          ..lineTo(from + point, low);
      }
      if (opensRight) {
        path.lineTo(to, low);
      } else {
        path
          ..lineTo(to - point, low)
          ..lineTo(to, middle);
      }
      final area = Path()
        ..addPolygon([
          Offset(opensRight ? to : to - point, top),
          Offset(opensLeft ? from : from + point, top),
          if (!opensLeft) Offset(from, middle),
          Offset(opensLeft ? from : from + point, low),
          Offset(opensRight ? to : to - point, low),
          if (!opensRight) Offset(to, middle),
        ], true);
      _path(area, fill: s.color ?? fill);
      _path(path, stroke: s.lineColor ?? line, width: width);

      final text = _lines(value, style);
      final size = _sizeOf(text);
      _write(
          text,
          Offset(
              opensRight || opensLeft
                  ? from + _point
                  : (from + to - size.width) / 2,
              middle - size.height / 2));
      if (s.comment case final comment?) {
        final above = _lines(comment, style);
        _write(above, Offset(from + _point, top - _sizeOf(above).height));
      }
    }
  }

  void _note(TimingNote n) {
    final l = byAlias[n.lane]!;
    final size = _noteSize(n);
    final at = Offset(
        x(n.time),
        n.above
            ? l.content + (l.isBox ? 0 : 8)
            : l.bottom - size.height - (l.isBox ? 15 : 9));
    shapes.add(SceneNote(
      rect: at & size,
      text: '',
      textStyle: _noteText,
      fill:
          _color(const ['note'], 'BackgroundColor') ?? const Color(0xFFFEFFDD),
      stroke: _color(const ['note', ''], 'LineColor') ?? _ink,
      strokeWidth: _number(const ['note'], 'LineThickness') ?? 0.5,
      foldSize: 10,
    ));
    _write(_lines(n.text, _noteText), at + const Offset(6, 5));
  }

  void _constraint(TimingConstraint c) {
    final l = byAlias[c.lane]!;
    final color = c.color ??
        _color(const ['constraintArrow', ''], 'LineColor') ??
        const Color(0xFF8B0000);
    final from = math.min(x(c.from), x(c.to));
    final to = math.max(x(c.from), x(c.to));
    final text = _lines(c.label, _constraintText);
    final size = _sizeOf(text);
    final double y;
    if (l.isBox) {
      final comments = _extras(l).comments;
      y = l.body + _pad - comments - 9.566;
    } else {
      y = l.body +
          (l.kind == TimingLaneKind.robust ? _highest(l, c) - _pad : 0);
    }

    // In narrow gaps the heads point at each other from outside.
    final narrow = to - from < 30;
    final inset = narrow ? math.min((to - from) / 5, 2.5) : 1.0;
    final a = from + inset, b = to - inset;
    final out = narrow ? -8.0 : 8.0;
    final dash = _value(const ['constraintArrow'], 'LineStyle')
        ?.split(RegExp('[-;,]'))
        .map(double.tryParse)
        .toList();
    _line(
      Offset(a + (narrow ? -1 : 3), y),
      Offset(b - (narrow ? -1 : 3), y),
      color,
      _number(const ['constraintArrow'], 'LineThickness') ?? 1.5,
      dash != null && dash.length == 2 && !dash.contains(null)
          ? (math.max(dash[0]!, 0.5), math.max(dash[1]!, 0.5))
          : null,
    );
    for (final (tip, back) in [(a, a + out), (b, b - out)]) {
      _path(
          Path()
            ..addPolygon(
                [Offset(tip, y), Offset(back, y - 4), Offset(back, y + 4)],
                true),
          fill: color,
          stroke: color);
    }
    _write(text, Offset((from + to - size.width) / 2, y - 5 - size.height));
  }

  /// Heights at which an arrow can meet [l] at [time].
  List<double> _around(_Lane l, double time) {
    final changes = l.lane.changes;
    final i = changes.lastIndexWhere((c) => c.time <= time);
    final now = i < 0 ? l.lane.initial : changes[i];
    final edge = i >= 0 && changes[i].time == time;
    final before = !edge ? null : (i == 0 ? l.lane.initial : changes[i - 1]);
    final near = [if (now != null) now, if (before != null) before];
    switch (l.kind) {
      case TimingLaneKind.binary:
        final high = near.any((s) => !s.isHidden && !s.values.every(_isLow));
        return [l.body + (high ? 8 : 22)];
      case TimingLaneKind.robust:
        final ys = [
          for (final s in near)
            if (!s.isHidden)
              for (final v in s.values) _stateY(l, v)
        ];
        return ys.isEmpty ? [(l.body + l.bottom) / 2] : ys;
      case TimingLaneKind.clock:
        final period = l.lane.clockPeriod ?? tick;
        final phase = (time - l.lane.clockOffset) % period;
        final high = time >= l.lane.clockOffset &&
            phase < (l.lane.clockPulse ?? period / 2);
        return [l.body + (high ? 8 : 22)];
      case TimingLaneKind.analog:
        if (now == null) return [_analogY(l, l.min)];
        final value = double.tryParse(now.values.first) ?? 0;
        if (i < 0 || i + 1 >= changes.length) return [_analogY(l, value)];
        final next = changes[i + 1];
        final part = (time - now.time) / (next.time - now.time);
        final goal = double.tryParse(next.values.first) ?? 0;
        return [_analogY(l, value + (goal - value) * part)];
      case TimingLaneKind.concise || TimingLaneKind.rectangle:
        final top = l.body + _pad;
        final middle = top + _boxHeight / 2;
        return edge || now == null || now.isHidden || now.values.first == '{-}'
            ? [middle]
            : [top, top + _boxHeight];
    }
  }

  void _message(TimingMessage m) {
    final from = byAlias[m.from]!, to = byAlias[m.to]!;
    var best = (double.infinity, 0.0, 0.0);
    for (final a in _around(from, m.fromTime)) {
      for (final b in _around(to, m.toTime)) {
        if ((a - b).abs() < best.$1) best = ((a - b).abs(), a, b);
      }
    }
    final start = Offset(x(m.fromTime), best.$2);
    final end = Offset(x(m.toTime), best.$3);
    final way = end - start;
    if (way.distance < 0.01) return;
    final direction = way / way.distance;
    final side = Offset(-direction.dy, direction.dx);
    final color = m.color ??
        _color(const ['arrow', ''], 'LineColor') ??
        const Color(0xFF00008B);
    final width = _number(const ['arrow'], 'LineThickness') ?? 1.5;
    _line(start, end, color, width);
    final back = end - direction * 7.52;
    _path(
        Path()..addPolygon([end, back + side * 2.74, back - side * 2.74], true),
        fill: color,
        stroke: color,
        width: 1.5);
    if (m.label case final label?) {
      final text = _lines(
          label, _text(const ['arrow'], 14, color: const Color(0xFF00008B)));
      _write(text, back - Offset(0, way.dy > 0 ? _sizeOf(text).height : 0));
    }
  }

  // Axis ----------------------------------------------------------------

  void _axis(List<double> ticks) {
    final color = _color(const ['timeline', ''], 'LineColor') ?? _ink;
    final axis = _number(const ['timeline', ''], 'LineThickness') ?? 2;
    final style = _text(const ['timeline', ''], 11);
    final times = {
      for (final t in d.axis.times) t.floorToDouble(),
      ..._periods,
      if (d.axis.times.isEmpty && _periods.isEmpty) first,
    }.toList()
      ..sort();
    // The line stands for the time from zero on.
    final shown = [
      for (final t in d.axis.manual ? times : ticks)
        if (t >= 0 || last < 0) t
    ];
    if (shown.isEmpty) return;
    for (final t in shown) {
      _line(Offset(x(t), bottom), Offset(x(t), bottom + 5), color, axis);
    }
    final end = x(first + ((last - first) / tick).floor() * tick);
    _line(Offset(x(shown.first), bottom), Offset(end, bottom), color, axis);

    for (final t in d.axis.scale != null && !d.axis.manual ? ticks : times) {
      final text = _lines(_label(t), style);
      _write(text, Offset(x(t) - _sizeOf(text).width / 2, bottom + 6));
    }
  }

  String _label(double t) {
    String two(int n) => '$n'.padLeft(2, '0');
    switch (d.axis.unit) {
      case TimingUnit.number:
        return t == t.roundToDouble() ? '${t.round()}' : '$t';
      case TimingUnit.clock:
        final s = t.round().abs();
        return '${t < 0 ? '-' : ''}${s ~/ 3600}:${two(s ~/ 60 % 60)}'
            ':${two(s % 60)}';
      case TimingUnit.date:
        final day = DateTime.fromMillisecondsSinceEpoch((t * 1000).round(),
            isUtc: true);
        const months = [
          'January', 'February', 'March', 'April', 'May', 'June', 'July', //
          'August', 'September', 'October', 'November', 'December',
        ];
        const days = [
          'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', //
          'Saturday', 'Sunday',
        ];
        String name(String s, int length) => length > 3 ? s : s.substring(0, 3);
        String number(int n, int length) => '$n'.padLeft(length, '0');
        return (d.axis.dateFormat ?? 'MM/dd').replaceAllMapped(
            RegExp(r"'([^']*)'|([yY]+|M+|d+|E+|H+|m+|s+)"), (m) {
          final field = m[2];
          if (field == null) return m[1]!.isEmpty ? "'" : m[1]!;
          final length = field.length;
          return switch (field[0]) {
            'y' ||
            'Y' =>
              length == 2 ? two(day.year % 100) : number(day.year, length),
            'M' => length > 2
                ? name(months[day.month - 1], length)
                : number(day.month, length),
            'd' => number(day.day, length),
            'E' => name(days[day.weekday - 1], length),
            'H' => number(day.hour, length),
            'm' => number(day.minute, length),
            _ => number(day.second, length),
          };
        });
    }
  }
}
