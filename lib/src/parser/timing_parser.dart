import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart';
import 'line_body.dart';

final _laneRe = RegExp(
    r'^(compact\s+)?(robust|concise|clock|binary|analog|rectangle)\s+'
    r'(?:"([^"]*)"|([\p{L}\p{N}_.]+))(.*)$',
    caseSensitive: false,
    unicode: true);

/// Whether [body] declares a participant of a timing diagram.
bool looksLikeTiming(Iterable<String> body) {
  var bare = false, times = false;
  for (final raw in body) {
    final s = raw.trim();
    final m = _laneRe.firstMatch(s);
    if (m != null && m[2]!.toLowerCase() != 'rectangle') {
      final rest = m[5]!.trim();
      if (!RegExp(r'^(?:$|(?:as|with|between)\s|<<|#)').hasMatch(rest)) {
        continue;
      }
      if (m[3] != null || rest.isNotEmpty) return true;
      bare = true;
    }
    times |= s.startsWith('@') || RegExp(r'^\S+\s+is\s+\S').hasMatch(s);
    if (bare && times) return true;
  }
  return false;
}

class _Lane {
  final String alias;
  final String label;
  final TimingLaneKind kind;
  final bool titled;
  bool compact;
  String? stereotype;
  final states = <({String name, String label})>[];
  TimingState? initial;
  final changes = <TimingState>[];
  double? period;
  double? pulse;
  double offset = 0;
  String? min;
  String? max;
  double? tick;
  double? height;

  _Lane(this.alias, this.label, this.kind, this.titled, this.compact);

  TimingLane build() {
    // Like PlantUML: the first statement about a time wins.
    final byTime = {
      for (final c
          in kind == TimingLaneKind.analog ? changes : changes.reversed)
        c.time: c
    };
    return TimingLane(
      alias: alias,
      label: label,
      kind: kind,
      titled: titled,
      compact: compact,
      stereotype: stereotype,
      states: List.unmodifiable(states),
      initial: initial,
      changes: List.unmodifiable(
          byTime.values.toList()..sort((a, b) => a.time.compareTo(b.time))),
      clockPeriod: period,
      clockPulse: pulse,
      clockOffset: offset,
      min: min,
      max: max,
      tick: tick,
      height: height,
    );
  }
}

/// Parses timing diagrams.
class TimingParser extends LineBodyParser {
  static const _number = r'\d+(?:\.\d+)?';
  static const _name = r'"[^"]+"|[\p{L}\p{N}_.]+';

  /// A point in time: a number, date, time of day, `:anchor+1` or `clk*2`.
  static const _time = r'(?:[+-]?\d[\d:/.]*|:[\p{L}\p{N}_]+(?:[+-]\d[\d.]*)?|'
      r'[\p{L}_][\p{L}\p{N}_]*\*\d+)';

  static RegExp _re(String pattern) =>
      RegExp('^$pattern\$', caseSensitive: false, unicode: true);

  static final _atRe = _re('@\\s*($_time)(?:\\s+as\\s+:([\\p{L}\\p{N}_]+))?');
  static final _focusRe = _re('@\\s*($_name)');
  static final _isRe = _re('(\\S+|"[^"]+")\\s+is\\s+'
      r'(\{[^}]*\}|"[^"]*"|[^:#]+?)\s*(#\S+)?\s*(?::\s*(.*))?');
  static final _hasRe = _re('($_name)\\s+has\\s+(.+)');
  static final _messageRe = _re('($_name)(?:@($_time))?\\s*'
      r'(<)?-+(?:\[([^\]]*)\])?-*(>{1,2})?\s*'
      '($_name)(?:@($_time))?\\s*(?::\\s*(.*))?');
  static final _constraintRe = _re('($_name)?\\s*@($_time)\\s*'
      r'<-+(?:\[([^\]]*)\])?-*>\s*'
      '@($_time)\\s*(?::\\s*(.*))?');
  static final _highlightRe = _re('highlight\\s+($_time)\\s+to\\s+($_time)'
      r'\s*(#\w+(?:;line:#?\w+)?)?\s*(?::\s*(.*))?');
  static final _noteRe =
      _re('note\\s+(top|bottom)\\s+of\\s+($_name)\\s*(?::\\s*(.*))?');
  static final _scaleRe =
      _re('scale\\s+($_number)\\s+as\\s+($_number)\\s+pixels?');
  static final _formatRe = _re('use\\s+date\\s+format\\s+"([^"]+)"');
  static final _axisRe = _re(r'(hide|manual)\s+time[\s-]?axis');
  static final _heightRe =
      _re('($_name)\\s+is\\s+($_number)\\s+pixels?\\s+height');
  static final _ticksRe =
      _re('($_name)\\s+ticks\\s+num\\s+on\\s+multiple\\s+($_number)');
  static final _clockRe = _re('with\\s+period\\s+($_number)'
      '(?:\\s+pulse\\s+($_number))?(?:\\s+offset\\s+($_number))?');
  static final _betweenRe =
      _re('between\\s+(-?$_number)\\s+and\\s+(-?$_number)');

  final _lanes = <String, _Lane>{};
  final _anchors = <String, double>{};
  final _messages = <TimingMessage>[];
  final _constraints = <TimingConstraint>[];
  final _highlights = <TimingHighlight>[];
  final _notes = <TimingNote>[];
  final _times = <double>{};
  var _unit = TimingUnit.number;
  String? _dateFormat;
  var _hideAxis = false;
  var _manualAxis = false;
  var _compact = false;
  ({double units, double pixels})? _scale;

  /// Null before the first `@time`.
  double? _now;

  /// Set by `@participant`.
  _Lane? _focus;

  /// The participant of the latest state.
  _Lane? _recent;

  TimingDiagram parse(String body, int firstLine) {
    lines = [
      for (final (i, text) in body.split('\n').indexed)
        (text: text.replaceAll('\r', ''), line: firstLine + i, column: 1)
    ];
    for (pos = 0; pos < lines.length; pos++) {
      final s = lines[pos].text.trim();
      if (skipTrivia(s) || _statement(s) || parseCommon(s)) continue;
      throw error('Unknown statement in a timing diagram: "$s"');
    }
    return TimingDiagram(
      lanes: [for (final lane in _lanes.values) lane.build()],
      messages: List.unmodifiable(_messages),
      constraints: List.unmodifiable(_constraints),
      highlights: List.unmodifiable(_highlights),
      notes: List.unmodifiable(_notes),
      axis: TimingAxis(
        unit: _unit,
        dateFormat: _dateFormat,
        hidden: _hideAxis,
        manual: _manualAxis,
        scale: _scale,
        times: List.unmodifiable(_times.toList()..sort()),
      ),
      style: style.isEmpty ? null : style,
      decorations: buildDecorations(),
    );
  }

  static String _unquote(String s) => s.length > 1 && s.startsWith('"')
      ? s.substring(1, s.length - (s.endsWith('"') ? 1 : 0))
      : s;

  static String? _text(String? s) =>
      s == null || s.trim().isEmpty ? null : s.trim().replaceAll(r'\n', '\n');

  /// `#fill;line:color`
  static (Color? fill, Color? line) _colors(String? spec) {
    Color? fill, line;
    for (final part in (spec ?? '').split(';')) {
      final s = part.trim();
      if (s.toLowerCase().startsWith('line:')) {
        line = tryParseColor(s.substring(5));
      } else if (s.isNotEmpty) {
        fill = tryParseColor(s);
      }
    }
    return (fill, line);
  }

  _Lane _lane(String name) {
    final lane = _lanes[_unquote(name)];
    if (lane == null) throw error('Unknown participant "$name"');
    return lane;
  }

  /// The time [s]; `+5` counts from [base].
  double _at(String s, double? base) {
    if (s.startsWith(':')) {
      final m = RegExp(r'^:([^+-]+)([+-].+)?$').firstMatch(s)!;
      final anchor = _anchors[m[1]];
      if (anchor == null) throw error('Unknown anchor ":${m[1]}"');
      return anchor + (m[2] == null ? 0 : _plain(m[2]!));
    }
    if (s.contains('*')) {
      final [name, count] = s.split('*');
      final clock = _lane(name);
      return clock.offset + (clock.period ?? 1) * int.parse(count);
    }
    if (s.startsWith('+')) return (base ?? 0) + _plain(s.substring(1));
    return _plain(s);
  }

  double _plain(String s) {
    final date = RegExp(r'^(\d+)/(\d+)/(\d+)$').firstMatch(s);
    if (date != null) {
      _unit = TimingUnit.date;
      final day = DateTime.utc(
          int.parse(date[1]!), int.parse(date[2]!), int.parse(date[3]!));
      return day.millisecondsSinceEpoch / 1000;
    }
    final clock = RegExp(r'^(-?)(\d+):(\d+)(?::(\d+))?$').firstMatch(s);
    if (clock != null) {
      _unit = TimingUnit.clock;
      final seconds = int.parse(clock[2]!) * 3600 +
          int.parse(clock[3]!) * 60 +
          int.parse(clock[4] ?? '0');
      return (clock[1] == '-' ? -seconds : seconds).toDouble();
    }
    final n = double.tryParse(s);
    if (n == null) throw error('"$s" is not a time');
    return n;
  }

  bool _statement(String s) {
    if (_declaration(s) || _setting(s)) return true;
    // `@5 <-> @8` before `@5`, and everything with an arrow before `is`,
    // since labels are free text.
    if (_constraint(s) || _message(s) || _state(s)) return true;

    var m = _atRe.firstMatch(s);
    if (m != null) {
      final time = _at(m[1]!, _now);
      _now = time;
      _times.add(time);
      if (m[2] != null) _anchors[m[2]!] = time;
      return true;
    }
    m = _focusRe.firstMatch(s);
    if (m != null) {
      _focus = _lane(m[1]!);
      return true;
    }
    m = _highlightRe.firstMatch(s);
    if (m != null) {
      final from = _at(m[1]!, _now);
      final (fill, line) = _colors(m[3]);
      _highlights.add(TimingHighlight(
        from: from,
        to: _at(m[2]!, from),
        label: _text(m[4]),
        color: fill,
        lineColor: line,
      ));
      return true;
    }
    m = _noteRe.firstMatch(s);
    if (m != null) {
      final lane = _lane(m[2]!);
      final text = m[3] ??
          readBlock(RegExp(r'^end\s*note$', caseSensitive: false))
              .map((l) => l.trim())
              .join('\n');
      _notes.add(TimingNote(
        lane: lane.alias,
        time: _now ?? 0,
        text: _text(text) ?? '',
        above: m[1]!.toLowerCase() == 'top',
      ));
      return true;
    }
    return false;
  }

  bool _declaration(String s) {
    final m = _laneRe.firstMatch(s);
    if (m == null) return false;
    var rest = m[5]!.trim();
    final kind = TimingLaneKind.values.byName(m[2]!.toLowerCase());
    String? take(RegExp re) {
      final found = re.firstMatch(rest);
      if (found == null) return null;
      rest = rest.replaceRange(found.start, found.end, ' ').trim();
      return found[1];
    }

    final stereotype = take(RegExp(r'<<(.*?)>>'));
    take(RegExp(r'(?:^|\s)(#\S+)$'));
    final alias = take(RegExp(r'\bas\s+([\p{L}\p{N}_.]+)', unicode: true));
    final label = m[3] ?? m[4]!;
    final lane = _Lane(alias ?? label, label.replaceAll(r'\n', '\n'), kind,
        m[3] != null || alias != null, _compact || m[1] != null)
      ..stereotype = stereotype?.trim();

    if (kind == TimingLaneKind.clock && rest.isNotEmpty) {
      final clock = _clockRe.firstMatch(rest);
      if (clock == null) return false;
      lane
        ..period = double.parse(clock[1]!)
        ..pulse = double.tryParse(clock[2] ?? '')
        ..offset = double.tryParse(clock[3] ?? '') ?? 0;
      if (lane.period! <= 0) throw error('A clock needs a period');
      rest = '';
    } else if (kind == TimingLaneKind.analog && rest.isNotEmpty) {
      final range = _betweenRe.firstMatch(rest);
      if (range == null) return false;
      lane
        ..min = range[1]
        ..max = range[2];
      rest = '';
    }
    if (rest.isNotEmpty) return false;
    _lanes[lane.alias] = lane;
    return true;
  }

  bool _setting(String s) {
    var m = _scaleRe.firstMatch(s);
    if (m != null) {
      final units = double.parse(m[1]!), pixels = double.parse(m[2]!);
      if (units <= 0 || pixels <= 0) throw error('Scale must not be zero');
      _scale = (units: units, pixels: pixels);
      return true;
    }
    m = _formatRe.firstMatch(s);
    if (m != null) {
      _dateFormat = m[1];
      return true;
    }
    m = _axisRe.firstMatch(s);
    if (m != null) {
      m[1]!.toLowerCase() == 'hide' ? _hideAxis = true : _manualAxis = true;
      return true;
    }
    if (_re(r'mode\s+compact').hasMatch(s)) {
      _compact = true;
      for (final lane in _lanes.values) {
        lane.compact = true;
      }
      return true;
    }
    if (_re(r'(?:mode\s+\w+|hide\s+footbox)').hasMatch(s)) return true;
    m = _ticksRe.firstMatch(s);
    if (m != null) {
      final tick = double.parse(m[2]!);
      if (tick <= 0) throw error('Ticks need a distance');
      _lane(m[1]!).tick = tick;
      return true;
    }
    m = _heightRe.firstMatch(s);
    if (m != null) {
      _lane(m[1]!).height = double.parse(m[2]!);
      return true;
    }
    m = _hasRe.firstMatch(s);
    if (m != null && _lanes.containsKey(_unquote(m[1]!))) {
      final states = _lane(m[1]!).states;
      final named = _re(r'"([^"]*)"\s+as\s+(\S+)').firstMatch(m[2]!.trim());
      if (named != null) {
        states.add((name: named[2]!, label: named[1]!));
      } else {
        for (final part in m[2]!.split(',')) {
          final name = _unquote(part.trim());
          if (name.isNotEmpty) states.add((name: name, label: name));
        }
      }
      return true;
    }
    return false;
  }

  bool _constraint(String s) {
    final m = _constraintRe.firstMatch(s);
    if (m == null) return false;
    final lane = m[1] == null ? _focus ?? _recent : _lane(m[1]!);
    if (lane == null) throw error('This constraint needs a participant');
    final from = _at(m[2]!, _now);
    _constraints.add(TimingConstraint(
      lane: lane.alias,
      from: from,
      to: _at(m[4]!, from),
      label: _text(m[5]) ?? '',
      color: m[3] == null ? null : tryParseColor(m[3]!),
    ));
    return true;
  }

  bool _message(String s) {
    final m = _messageRe.firstMatch(s);
    if (m == null || (m[3] == null) == (m[5] == null)) return false;
    final from = _lane(m[1]!), to = _lane(m[6]!);
    final fromTime = m[2] == null ? _now ?? 0 : _at(m[2]!, _now);
    final toTime = m[7] == null ? _now ?? 0 : _at(m[7]!, _now);
    final back = m[3] != null;
    _messages.add(TimingMessage(
      from: back ? to.alias : from.alias,
      fromTime: back ? toTime : fromTime,
      to: back ? from.alias : to.alias,
      toTime: back ? fromTime : toTime,
      label: _text(m[8]),
      color: m[4] == null ? null : tryParseColor(m[4]!),
    ));
    return true;
  }

  bool _state(String s) {
    final m = _isRe.firstMatch(s);
    if (m == null) return false;
    var lane = _lanes[_unquote(m[1]!)];
    double? time = _now;
    if (lane == null) {
      // After `@participant`, lines start with the time.
      lane = _focus;
      if (lane == null || !_re(_time).hasMatch(m[1]!)) {
        throw error('Unknown participant "${m[1]}"');
      }
      time = _at(m[1]!, _now);
      _now = time;
      _times.add(time);
    }
    _recent = lane;
    final raw = m[2]!.trim();
    final set = RegExp(r'^\{(.+,.+)\}$').firstMatch(raw);
    final (fill, line) = _colors(m[3]);
    final state = TimingState(
      time: time ?? 0,
      values: set == null
          ? [_unquote(raw).replaceAll(r'\n', '\n')]
          : [for (final v in set[1]!.split(',')) _unquote(v.trim())],
      comment: _text(m[4]),
      color: fill,
      lineColor: line,
    );
    if (lane.kind == TimingLaneKind.analog &&
        double.tryParse(state.values.first) == null) {
      throw error('"$raw" is not a number');
    }
    time == null ? lane.initial = state : lane.changes.add(state);
    return true;
  }
}
