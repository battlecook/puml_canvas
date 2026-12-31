import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import 'line_body.dart';

const _date =
    r'(?:the\s+)?(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}(?:st|nd|rd|th)?\s+(?:of\s+)?[a-z]+\s+\d{4})';
const _amount = r'\d+\s+(?:minute|hour|day|week|month|year)s?';
const _duration = '$_amount(?:\\s+and\\s+$_amount)*';
const _weekday =
    r'(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)';

const _weekdays = [
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
];

const _months = [
  'jan',
  'feb',
  'mar',
  'apr',
  'may',
  'jun',
  'jul',
  'aug',
  'sep',
  'oct',
  'nov',
  'dec',
];

RegExp _re(String pattern) => RegExp('^$pattern', caseSensitive: false);

const _daySeconds = 86400;

/// Days are handled as integers (days since the epoch) so arithmetic is not
/// affected by daylight-saving changes; the AST exposes local midnights.
int _dayOf(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

DateTime _dateOf(int day) {
  final u = DateTime.fromMillisecondsSinceEpoch(day * 86400000, isUtc: true);
  return DateTime(u.year, u.month, u.day);
}

int _dayAt(int seconds) => (seconds / _daySeconds).floor();

/// Wall-clock time of [seconds] since the epoch.
DateTime _timeOf(int seconds) {
  final u = DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second);
}

/// Parses the body of a `@startgantt` block.
///
/// A statement is a subject (`[Task]`) followed by clauses joined with `and`;
/// `then` starts a new subject chained to the previous one. Constraints are
/// collected first and resolved into dates once everything has been read, so
/// declaration order does not matter.
class GanttParser extends LineBodyParser {
  final _items = <_Entry>[]; // rows, in source order
  final _byKey = <String, _Item>{};
  final _links = <_Link>[];

  int? _projectStart;
  bool _startIsExplicit = false;
  final _closedWeekdays = <int>{};
  final _closedDates = <int>{};
  final _openedDates = <int>{};
  final _coloredDays = <GanttDayRange>[];
  final _namedDays = <GanttDayRange>[];
  final _separators = <_Moment>[];
  final _resourceOff = <String, Set<int>>{};
  (_Moment, Color)? _today;

  var _scale = GanttScale.daily;
  var _zoom = 1.0;
  int? _firstWeekNumber;
  var _weekCalendarDate = false;
  var _weekStart = DateTime.monday;
  var _minDaysInFirstWeek = 4;
  var _showResourceNames = true;
  var _showResourceFootbox = true;
  var _showFootbox = true;
  var _language = 'en';
  DateTime? _printFrom;
  DateTime? _printTo;

  _Item? _previous;

  GanttDiagram parse(List<SourceLine> source) {
    lines = source;
    for (pos = 0; pos < lines.length; pos++) {
      final text = lines[pos].text.trim();
      if (skipTrivia(text)) continue;
      if (!_parseLine(text)) {
        throw error('Unrecognized gantt line: "$text"');
      }
    }
    return _build();
  }

  // --- Lines -------------------------------------------------------------

  bool _parseLine(String s) =>
      parseCommon(s) ||
      _parseNote(s) ||
      _parseSetting(s) ||
      _parseDayRule(s) ||
      _parseStatement(s);

  bool _parseNote(String s) {
    if (!_re(r'note\s+bottom\s*$').hasMatch(s)) return false;
    final note = readBlock(_re(r'end\s*note$'))
        .map((l) => l.trim())
        .where((l) => !l.startsWith("'"))
        .join('\n');
    _previous?.note = note;
    return true;
  }

  bool _parseSetting(String s) {
    var m =
        _re(r'(?:project|print)scale\s+(daily|weekly|monthly|quarterly|yearly)\b(.*)$')
            .firstMatch(s);
    if (m != null) {
      _scale = GanttScale.values.byName(m.group(1)!.toLowerCase());
      final options = m.group(2)!.toLowerCase();
      final zoom = RegExp(r'zoom\s+([\d.]+)').firstMatch(options);
      if (zoom != null) _zoom = double.parse(zoom.group(1)!);
      final week = RegExp(r'numbering\s+from\s+(-?\d+)').firstMatch(options);
      if (week != null) _firstWeekNumber = int.parse(week.group(1)!);
      _weekCalendarDate = options.contains('calendar date');
      return true;
    }
    m = _re(r'zoom\s+([\d.]+)\s*$').firstMatch(s);
    if (m != null) {
      _zoom = double.parse(m.group(1)!);
      return true;
    }
    m = _re(r'language\s+(\w+)\s*$').firstMatch(s);
    if (m != null) {
      _language = m.group(1)!.toLowerCase();
      return true;
    }
    m = _re(r'hide\s+(footbox|ress?ources?\s+(?:names?|footbox))\s*$')
        .firstMatch(s);
    if (m != null) {
      final what = m.group(1)!.toLowerCase();
      if (what == 'footbox') {
        _showFootbox = false;
      } else if (what.endsWith('footbox')) {
        _showResourceFootbox = false;
      } else {
        _showResourceNames = false;
      }
      return true;
    }
    m = _re('weeks?\\s+starts?\\s+(?:on\\s+)?($_weekday)'
            r'(?:.*?at\s+least\s+(\d)\s+days?)?\s*$')
        .firstMatch(s);
    if (m != null) {
      _weekStart = _weekdays.indexOf(m.group(1)!.toLowerCase()) + 1;
      if (m.group(2) != null) _minDaysInFirstWeek = int.parse(m.group(2)!);
      return true;
    }
    m = _re('print\\s+between\\s+($_date)\\s+and\\s+($_date)\\s*\$')
        .firstMatch(s);
    if (m != null) {
      _printFrom = _dateOf(_parseDate(m.group(1)!));
      _printTo = _dateOf(_parseDate(m.group(2)!));
      return true;
    }
    // Accepted for compatibility: PlantUML itself dropped label placement.
    return _re(r'labels?\s+on\b').hasMatch(s);
  }

  bool _parseDayRule(String s) {
    var m = _re('project\\s+starts?\\s+(?:on\\s+|at\\s+)?($_date)\\s*\$')
        .firstMatch(s);
    if (m != null) {
      _projectStart = _parseDate(m.group(1)!);
      _startIsExplicit = true;
      return true;
    }
    m = _re('($_weekday)s?\\s+(?:are|is)\\s+(close|open)(?:e?d)?\\s*\$')
        .firstMatch(s);
    if (m != null) {
      final day = _weekdays.indexOf(m.group(1)!.toLowerCase()) + 1;
      m.group(2)!.toLowerCase() == 'close'
          ? _closedWeekdays.add(day)
          : _closedWeekdays.remove(day);
      return true;
    }
    m = _re('($_date)(?:\\s+to\\s+($_date))?\\s+(?:are|is)\\s+(?:'
            r'(close|open)(?:e?d)?|colou?red\s+in\s+(\S+)|named\s+\[(.+)\])\s*$')
        .firstMatch(s);
    if (m != null) {
      final from = _parseDate(m.group(1)!);
      final to = m.group(2) == null ? from : _parseDate(m.group(2)!);
      if (m.group(3) != null) {
        final target =
            m.group(3)!.toLowerCase() == 'close' ? _closedDates : _openedDates;
        for (var d = from; d <= to; d++) {
          target.add(d);
        }
      } else if (m.group(4) != null) {
        _coloredDays.add(GanttDayRange(
          from: _dateOf(from),
          to: _dateOf(to),
          color: text_colors.tryParseColor(m.group(4)!),
        ));
      } else {
        _namedDays.add(GanttDayRange(
          from: _dateOf(from),
          to: _dateOf(to),
          name: m.group(5)!,
        ));
      }
      return true;
    }
    m = _re(r'\{(.+?)\}\s+is\s+off\s+on\s+'
            '($_date)(?:\\s+to\\s+($_date))?\\s*\$')
        .firstMatch(s);
    if (m != null) {
      final from = _parseDate(m.group(2)!);
      final to = m.group(3) == null ? from : _parseDate(m.group(3)!);
      final off = _resourceOff.putIfAbsent(m.group(1)!, () => {});
      for (var d = from; d <= to; d++) {
        off.add(d);
      }
      return true;
    }
    m = _re(r'today\s+is\s+(?:(.+?)\s+and\s+is\s+)?colou?red\s+in\s+(\S+)\s*$')
        .firstMatch(s);
    if (m != null) {
      final color = text_colors.tryParseColor(m.group(2)!);
      final moment = m.group(1) == null
          ? _Moment.fixed(_dayOf(DateTime.now()))
          : _moment(m.group(1)!);
      if (moment == null) return false;
      if (color != null) _today = (moment, color);
      return true;
    }
    m = _re(r'separator\s+just\s+(.+)$').firstMatch(s);
    if (m != null) {
      final moment = _moment(m.group(1)!);
      if (moment == null) return false;
      _separators.add(moment);
      return true;
    }
    return false;
  }

  // --- Task statements ---------------------------------------------------

  static final _sectionRe = RegExp(r'^--+\s*(.*?)\s*--+$');
  static final _arrowRe =
      RegExp(r'^\[(.+?)\]\s*[-.]+(?:\[(.*?)\])?[-.]*>\s*\[(.+?)\]\s*$');
  static final _thenRe = _re(r'then\s+(?=\[)');
  static final _subjectRe = _re(r'\[(.+?)\](?:\s+as\s+\[(.+?)\])?(?=\s|$)\s*');

  bool _parseStatement(String s) {
    final section = _sectionRe.firstMatch(s);
    if (section != null) {
      _items.add(_Section(section.group(1)!));
      return true;
    }
    final arrow = _arrowRe.firstMatch(s);
    if (arrow != null) {
      final from = _item(arrow.group(1)!);
      final to = _item(arrow.group(3)!);
      _constrain(to.starts, _Moment.of(from, atEnd: true),
          linkTo: to, spec: arrow.group(2));
      _previous = to;
      return true;
    }

    var rest = s;
    _Item? current;
    while (rest.isNotEmpty) {
      final then = _thenRe.firstMatch(rest);
      if (then != null) rest = rest.substring(then.end);
      final subject = _subjectRe.firstMatch(rest);
      if (subject != null) {
        final chainedTo = then == null ? null : (current ?? _previous);
        current = _item(subject.group(1)!, alias: subject.group(2));
        rest = rest.substring(subject.end);
        if (chainedTo != null) {
          _constrain(current.starts, _Moment.of(chainedTo, atEnd: true),
              linkTo: current);
        }
      } else if (then != null || current == null) {
        return false;
      }
      final used = _parseClause(current, rest);
      if (used == 0 && rest.isNotEmpty) return false;
      rest = rest.substring(used).trimLeft().replaceFirst(_re(r'and\s+'), '');
      _previous = current;
    }
    return current != null;
  }

  static final _resourceRe = _re(r'(?:on\s+)?((?:\{[^}]+\}\s*)+)');
  static final _durationRe = _re('(?:requires?|lasts?)\\s+($_duration)');
  static final _coloredRe =
      _re(r'(?:is|are)\s+colou?red\s+in\s+([#\w]+)(?:\s*/\s*([#\w]+))?');
  static final _completeRe = _re(r'(?:is|are)\s+(\d+)\s*%\s+complete(?:d)?');
  static final _deletedRe = _re(r'is\s+deleted');
  static final _pausesRe = _re('pauses?\\s+(?:on\\s+)?(?:($_weekday)s?|($_date)'
      '(?:\\s+to\\s+($_date))?)');
  static final _urlRe = _re(r'links?\s+to\s+\[\[(.+?)\]\]');
  static final _sameRowRe =
      _re(r'displays?\s+on\s+(?:the\s+)?same\s+row\s+as\s+\[(.+?)\]');
  static final _occursRe = _re(r'occurs?\s+from\s+\[(.+?)\]\s+to\s+\[(.+?)\]');
  static final _timingRe =
      _re('(starts?|ends?|happens?)\\s+(?:on\\s+|at\\s+)?($_momentPattern)'
          r'(?:\s+with\s+(.+?)\s+link)?(?=\s+and\s|\s+then\s|\s*$)');

  /// Parses one clause at the start of [s]; returns the consumed length.
  int _parseClause(_Item item, String s) {
    var m = _resourceRe.firstMatch(s);
    if (m != null) {
      for (final r in RegExp(r'\{(.+?)(?::(\d+)%)?\}').allMatches(m[1]!)) {
        item.resources[r[1]!] = int.parse(r[2] ?? '100');
      }
      item.resourceLabel = [
        if (item.resourceLabel != null) item.resourceLabel!,
        m[1]!.trim(),
      ].join(' ');
      return m.end;
    }
    m = _timingRe.firstMatch(s);
    if (m != null) {
      final moment = _moment(m[2]!);
      if (moment == null) return 0;
      switch (m[1]!.toLowerCase()[0]) {
        case 's':
          _constrain(item.starts, moment, linkTo: item, spec: m[3]);
        case 'e':
          _constrain(item.ends, moment,
              linkTo: item, linkToEnd: true, spec: m[3]);
        default:
          item.isMilestone = true;
          _constrain(item.starts, moment);
      }
      return m.end;
    }
    m = _durationRe.firstMatch(s);
    if (m != null) {
      item.effort = _parseDuration(m[1]!);
      return m.end;
    }
    m = _coloredRe.firstMatch(s);
    if (m != null) {
      item.color = text_colors.tryParseColor(m[1]!);
      if (m[2] != null) item.borderColor = text_colors.tryParseColor(m[2]!);
      return m.end;
    }
    m = _completeRe.firstMatch(s);
    if (m != null) {
      item.completion = int.parse(m[1]!).clamp(0, 100);
      return m.end;
    }
    m = _occursRe.firstMatch(s);
    if (m != null) {
      _constrain(item.starts, _Moment.of(_item(m[1]!), atEnd: false),
          linkTo: item);
      _constrain(item.ends, _Moment.of(_item(m[2]!), atEnd: true),
          linkTo: item, linkToEnd: true);
      return m.end;
    }
    m = _pausesRe.firstMatch(s);
    if (m != null) {
      if (m[1] != null) {
        item.pausedWeekdays.add(_weekdays.indexOf(m[1]!.toLowerCase()) + 1);
      } else {
        final from = _parseDate(m[2]!);
        final to = m[3] == null ? from : _parseDate(m[3]!);
        for (var d = from; d <= to; d++) {
          item.pausedDays.add(d);
        }
      }
      return m.end;
    }
    m = _urlRe.firstMatch(s);
    if (m != null) {
      item.url = m[1]!.split(RegExp(r'\s')).first;
      return m.end;
    }
    m = _sameRowRe.firstMatch(s);
    if (m != null) {
      item.sameRowAs = _item(m[1]!);
      return m.end;
    }
    m = _deletedRe.firstMatch(s);
    if (m != null) {
      item.deleted = true;
      return m.end;
    }
    return 0;
  }

  _Item _item(String name, {String? alias}) {
    name = name.trim();
    final key = alias?.trim() ?? name;
    final known = _byKey[key] ??
        (alias != null
            ? null
            : _items
                .whereType<_Item>()
                .where((i) => i.name == name)
                .firstOrNull);
    if (known != null) return known;
    final item = _Item(name);
    _byKey[key] = item;
    _items.add(item);
    return item;
  }

  void _constrain(
    List<_Moment> target,
    _Moment moment, {
    _Item? linkTo,
    bool linkToEnd = false,
    String? spec,
  }) {
    target.add(moment);
    final from = moment.item;
    if (from == null || linkTo == null) return;
    Color? color;
    var linkStyle = GanttLinkStyle.solid;
    for (final word in (spec ?? '').split(RegExp(r'[\s,;]+'))) {
      if (word.isEmpty) continue;
      final known = GanttLinkStyle.values
          .where((v) => v.name == word.toLowerCase())
          .firstOrNull;
      if (known != null) {
        linkStyle = known;
      } else {
        color = text_colors.tryParseColor(word) ?? color;
      }
    }
    _links.add(_Link(from, moment.atEnd, linkTo, linkToEnd, color, linkStyle));
  }

  // --- Dates and durations -----------------------------------------------

  static const _momentPattern = '(?:$_date|d\\s*[+-]\\s*\\d+'
      '|$_duration\\s+(?:after|before)\\s+(?:the\\s+)?start'
      "|(?:(?:\\d+\\s+working\\s+days?|$_duration)\\s+(?:after|before)\\s+)?"
      "\\[.+?\\]'s\\s+(?:start|end))";
  static final _relativeRe =
      _re("(?:(?:(\\d+)\\s+working\\s+days?|($_duration))"
          "\\s+(after|before)\\s+)?\\[(.+?)\\]'s\\s+(start|end)\$");
  static final _fromStartRe =
      _re('($_duration)\\s+(after|before)\\s+(?:the\\s+)?start\$');

  _Moment? _moment(String text) {
    text = text.trim().replaceFirst(_re(r'(?:on|at)\s+'), '');
    var m = _relativeRe.firstMatch(text);
    if (m != null) {
      final sign = m[3]?.toLowerCase() == 'before' ? -1 : 1;
      return _Moment.of(
        _item(m[4]!),
        atEnd: m[5]!.toLowerCase() == 'end',
        workingDays: m[1] == null ? 0 : sign * int.parse(m[1]!),
        offset: m[2] == null ? null : _parseDuration(m[2]!),
        sign: sign,
      );
    }
    m = _fromStartRe.firstMatch(text);
    if (m != null) {
      return _Moment.project(
          _parseDuration(m[1]!), m[2]!.toLowerCase() == 'before' ? -1 : 1);
    }
    m = _re(r'd\s*([+-])\s*(\d+)$').firstMatch(text);
    if (m != null) {
      return _Moment.project(
          (days: int.parse(m[2]!), weeks: 0, seconds: 0), m[1] == '-' ? -1 : 1);
    }
    if (_re('$_date\$').hasMatch(text)) return _Moment.fixed(_parseDate(text));
    return null;
  }

  int _parseDate(String text) {
    var m = RegExp(r'(\d{4})[-/](\d{1,2})[-/](\d{1,2})').firstMatch(text);
    if (m != null) {
      return _dayOf(
          DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!)));
    }
    m = RegExp(r'(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?([a-z]+)\s+(\d{4})',
            caseSensitive: false)
        .firstMatch(text)!;
    final name = m[2]!.toLowerCase();
    final month = name.length < 3 ? -1 : _months.indexOf(name.substring(0, 3));
    if (month < 0) throw error('Unknown month "${m[2]}"');
    return _dayOf(DateTime(int.parse(m[3]!), month + 1, int.parse(m[1]!)));
  }

  _Effort _parseDuration(String text) {
    var days = 0;
    var weeks = 0;
    var seconds = 0;
    for (final m in RegExp(r'(\d+)\s+(minute|hour|day|week|month|year)',
            caseSensitive: false)
        .allMatches(text)) {
      final n = int.parse(m[1]!);
      switch (m[2]!.toLowerCase()) {
        case 'minute':
          seconds += n * 60;
        case 'hour':
          seconds += n * 3600;
        case 'day':
          days += n;
        case 'week':
          weeks += n;
        case 'month':
          days += n * 30;
        case 'year':
          days += n * 365;
      }
    }
    return (days: days, weeks: weeks, seconds: seconds);
  }

  // --- Scheduling --------------------------------------------------------

  /// First day of the project. Without `Project starts` it is the earliest
  /// date mentioned, if there is one.
  late final int _origin = _projectStart ??
      [
        for (final i in _items.whereType<_Item>())
          for (final m in [...i.starts, ...i.ends])
            if (m.day case final day?) day,
        for (final range in [..._coloredDays, ..._namedDays])
          _dayOf(range.from),
      ].fold<int?>(null, (a, b) => a == null ? b : math.min(a, b)) ??
      0;

  /// A week lasts as many days as are worked in one.
  int _workingDays(_Effort e) =>
      e.days + e.weeks * math.max(1, 7 - _closedWeekdays.length);

  int _seconds(_Effort e) => _workingDays(e) * _daySeconds + e.seconds;

  bool _isClosed(int day) =>
      !_openedDates.contains(day) &&
      (_closedDates.contains(day) ||
          (_closedWeekdays.isNotEmpty &&
              _closedWeekdays.contains(_dateOf(day).weekday)));

  bool _isPaused(_Item item, int day) =>
      item.pausedDays.contains(day) ||
      (item.pausedWeekdays.isNotEmpty &&
          item.pausedWeekdays.contains(_dateOf(day).weekday));

  /// Percentage of a working day spent on [item] on [day].
  int _loadOn(_Item item, int day) {
    if (_isClosed(day) || _isPaused(item, day)) return 0;
    if (item.resources.isEmpty) return 100;
    var load = 0;
    item.resources.forEach((name, percent) {
      if (!(_resourceOff[name]?.contains(day) ?? false)) load += percent;
    });
    return load;
  }

  /// Walks from the moment [at] in direction [step] until [effort] seconds of
  /// full-time work are done, and returns the moment that is.
  int _advance(_Item item, int at, int effort, int step) {
    var remaining = effort * 100;
    // Bounded so contradictory rules (every day closed) still terminate.
    for (var guard = 0; guard < 200000; guard++) {
      final day = _dayAt(step > 0 ? at : at - 1);
      final edge = (step > 0 ? day + 1 : day) * _daySeconds;
      final load = _loadOn(item, day);
      final done = (edge - at).abs() * load;
      if (load > 0 && done >= remaining) return at + step * (remaining ~/ load);
      remaining -= done;
      at = edge;
    }
    throw error('Task "${item.name}" can never be completed');
  }

  /// The first moment from [at] on, in direction [step], with work going on.
  int _nextWorked(_Item item, int at, [int step = 1]) {
    for (var guard = 0; guard < 4000; guard++) {
      final day = _dayAt(step > 0 ? at : at - 1);
      if (_loadOn(item, day) > 0) return at;
      at = (step > 0 ? day + 1 : day) * _daySeconds;
    }
    return at;
  }

  void _schedule(_Item item) {
    if (item.start != null) return;
    if (item.visiting) {
      throw error('Circular gantt reference involving "${item.name}"');
    }
    item.visiting = true;
    int? latest(Iterable<int> moments) =>
        moments.fold(null, (a, b) => a == null ? b : math.max(a, b));

    if (item.isMilestone) {
      // "At X's end" is the last day of X; on a date it lasts until a day of
      // work has passed.
      final start = latest(item.starts.map((m) {
            final after = m.item != null && m.atEnd;
            return _resolve(m, asEnd: after) - (after ? _daySeconds : 0);
          })) ??
          _origin * _daySeconds;
      item.start = start;
      item.end = _advance(item, start, _daySeconds, 1);
      item.visiting = false;
      return;
    }
    var effort = item.effort == null ? null : _seconds(item.effort!);
    if (effort == 0) effort = _daySeconds;
    var start = latest(item.starts.map(_resolve));
    final end = latest(item.ends.map(
        (m) => _resolve(m, asEnd: true) + (m.item == null ? _daySeconds : 0)));
    if (start == null && end != null && effort != null) {
      item.end = _nextWorked(item, end, -1);
      item.start = _advance(item, item.end!, effort, -1);
    } else {
      start = _nextWorked(item,
          start ?? (end == null ? _origin * _daySeconds : end - _daySeconds));
      item.start = start;
      item.end = effort != null
          ? _advance(item, start, effort, 1)
          : math.max(start + _daySeconds, end ?? 0);
    }
    item.visiting = false;
  }

  /// The moment a constraint points at: the start of a fixed day, or that of
  /// X's start or end. Counted in working days it is the start of the day
  /// arrived at, or its end when [asEnd].
  int _resolve(_Moment m, {bool asEnd = false}) {
    final item = m.item;
    if (item == null) {
      final day = m.day;
      if (day != null) return day * _daySeconds;
      return _origin * _daySeconds + m.sign * _seconds(m.offset!);
    }
    _schedule(item);
    final at = m.atEnd ? item.end! : item.start!;
    if (m.workingDays != 0) {
      var day = _dayAt(m.atEnd ? at - 1 : at);
      for (var n = m.workingDays.abs(); n > 0;) {
        day += m.workingDays.sign;
        if (!_isClosed(day)) n--;
      }
      return (m.atEnd && asEnd ? day + 1 : day) * _daySeconds;
    }
    return m.offset == null ? at : at + m.sign * _seconds(m.offset!);
  }

  // --- Result ------------------------------------------------------------

  GanttDiagram _build() {
    final all = _items.whereType<_Item>().toList();
    all.forEach(_schedule);

    final built = <_Item, GanttItem>{};
    GanttItem build(_Item i) {
      final known = built[i];
      if (known != null) return known;
      final anchor = i.sameRowAs;
      final sameRow = anchor == null || identical(anchor, i)
          ? null
          : build(anchor..sameRowAs = null);
      final first = _dayAt(i.start!);
      final last = _dayAt(i.end! - 1);
      final start = _timeOf(i.start!);
      final duration = Duration(seconds: i.end! - i.start!);
      return built[i] = i.isMilestone
          ? GanttMilestone(
              name: i.name,
              date: start,
              duration: duration,
              color: i.color,
              borderColor: i.borderColor,
              note: i.note,
              url: i.url,
              deleted: i.deleted,
              sameRowAs: sameRow,
            )
          : GanttTask(
              name: i.name,
              start: start,
              duration: duration,
              color: i.color,
              borderColor: i.borderColor,
              completion: i.completion,
              pauses: {
                for (var d = first; d <= last; d++)
                  if (!_isClosed(d) && _isPaused(i, d)) _dateOf(d),
              },
              resources: i.resourceLabel,
              note: i.note,
              url: i.url,
              deleted: i.deleted,
              sameRowAs: sameRow,
            );
    }

    final items = <GanttItem>[
      for (final e in _items)
        switch (e) {
          _Section(:final title) => GanttSection(title),
          final _Item i => build(i),
        },
    ];

    final load = <String, Map<DateTime, int>>{};
    for (final i in all) {
      i.resources.forEach((name, percent) {
        final days = load.putIfAbsent(name, () => {});
        // Days worked on only in part do not count.
        final last = _dayAt(i.end!);
        for (var d = _dayAt(i.start! + _daySeconds - 1); d < last; d++) {
          if (_isClosed(d) ||
              _isPaused(i, d) ||
              (_resourceOff[name]?.contains(d) ?? false)) {
            continue;
          }
          days.update(_dateOf(d), (v) => v + percent, ifAbsent: () => percent);
        }
      });
    }

    final today = switch (_today) {
      null => null,
      (final m, _) => _dateOf(_dayAt(
          _resolve(m, asEnd: true) - (m.item != null && m.atEnd ? 1 : 0))),
    };
    return GanttDiagram(
      projectStart: _dateOf(_origin),
      hasCalendar: _startIsExplicit || _origin != 0,
      items: List.unmodifiable(items),
      scale: _scale,
      zoom: _zoom,
      firstWeekNumber: _firstWeekNumber,
      weekCalendarDate: _weekCalendarDate,
      weekStart: _weekStart,
      minDaysInFirstWeek: _minDaysInFirstWeek,
      calendar: GanttCalendar(
        closedWeekdays: _closedWeekdays,
        closedDates: _closedDates.map(_dateOf).toSet(),
        openedDates: _openedDates.map(_dateOf).toSet(),
      ),
      coloredDays: [
        ..._coloredDays,
        if (today != null)
          GanttDayRange(
            from: today,
            to: today,
            color: _today!.$2,
          ),
      ],
      namedDays: _namedDays,
      links: [
        for (final l in _links)
          GanttLink(
            from: built[l.from]!,
            fromEnd: l.fromEnd,
            to: built[l.to]!,
            toEnd: l.toEnd,
            color: l.color,
            style: l.style,
          ),
      ],
      verticalSeparators: [
        for (final m in _separators) _timeOf(_resolve(m)),
      ],
      resources: [
        for (final e in load.entries) GanttResource(name: e.key, load: e.value),
      ],
      showResourceNames: _showResourceNames,
      showResourceFootbox: _showResourceFootbox,
      showFootbox: _showFootbox,
      language: _language,
      printFrom: _printFrom,
      printTo: _printTo,
      style: style.isEmpty ? null : style,
      decorations: buildDecorations(),
    );
  }
}

typedef _Effort = ({int days, int weeks, int seconds});

sealed class _Entry {}

class _Section extends _Entry {
  final String title;
  _Section(this.title);
}

class _Item extends _Entry {
  final String name;
  final starts = <_Moment>[];
  final ends = <_Moment>[];
  final resources = <String, int>{};
  final pausedDays = <int>{};
  final pausedWeekdays = <int>{};
  _Effort? effort;
  bool isMilestone = false;
  bool deleted = false;
  Color? color;
  Color? borderColor;
  int? completion;
  String? resourceLabel;
  String? note;
  String? url;
  _Item? sameRowAs;

  bool visiting = false;

  /// Seconds since the epoch; the end is exclusive.
  int? start;
  int? end;

  _Item(this.name);
}

/// A point in time: a fixed day, an offset from the project start, or an
/// offset from another item's start or end.
class _Moment {
  final int? day;
  final _Item? item;
  final bool atEnd;
  final int workingDays;
  final _Effort? offset;
  final int sign;

  _Moment.fixed(int this.day)
      : item = null,
        atEnd = false,
        workingDays = 0,
        offset = null,
        sign = 1;
  _Moment.project(_Effort this.offset, this.sign)
      : day = null,
        item = null,
        atEnd = false,
        workingDays = 0;
  _Moment.of(
    _Item this.item, {
    required this.atEnd,
    this.workingDays = 0,
    this.offset,
    this.sign = 1,
  }) : day = null;
}

class _Link {
  final _Item from;
  final bool fromEnd;
  final _Item to;
  final bool toEnd;
  final Color? color;
  final GanttLinkStyle style;
  _Link(this.from, this.fromEnd, this.to, this.toEnd, this.color, this.style);
}
