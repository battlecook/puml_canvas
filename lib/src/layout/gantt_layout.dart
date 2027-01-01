import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/style_block.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const _black = Color(0xFF000000);
const _ink = Color(0xFF181818);
const _transparent = Color(0x00000000);

/// Lays a gantt diagram out like PlantUML does: a start/end/duration table on
/// the left, the timeline above and below, one row per task.
///
/// Dimensions follow the output of the reference implementation.
class GanttLayout implements DiagramLayout {
  const GanttLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! GanttDiagram) {
      throw ArgumentError('GanttLayout expects GanttDiagram');
    }
    final scene = diagram.items.isEmpty
        ? Scene(
            size: Size.zero,
            shapes: const [],
            background: diagram.decorations.skin.backgroundColor,
          )
        : _GanttPainter(diagram, measurer).build();
    return wrapWithDecorations(scene, diagram.decorations, measurer);
  }
}

/// Horizontal placement of an item's bar and the row it occupies.
class _Row {
  final double top;
  final double height;
  const _Row(this.top, this.height);
  double get center => top + height / 2;
}

class _GanttPainter {
  static const _dayWidths = {
    GanttScale.daily: 16.0,
    GanttScale.weekly: 4.0,
    GanttScale.monthly: 16.0 / 15,
    GanttScale.quarterly: 0.4,
    GanttScale.yearly: 4.0 / 15,
  };
  static const _rowMargin = 2.0;
  static const _cellPadding = 5.0;
  static const _rightMargin = 20.0;
  static const _resourceHeight = 32.0;

  static const _gridColor = Color(0xFFC0C0C0);
  static const _closedText = Color(0xFF989898);

  final GanttDiagram d;
  final TextMeasurer measurer;
  final StyleSheet style;
  final _Words words;
  final shapes = <SceneShape>[];

  /// Names of tasks and milestones, drawn over all bars.
  final labels = <SceneShape>[];

  /// Themes with a larger font have wider days.
  late final double dayWidth = _dayWidths[d.scale]! *
      d.zoom *
      (style.theme == null ? 1 : (timelineStyle.fontSize ?? 10) / 10);
  late final DateTime first;
  late final DateTime last;
  late final int dayCount;
  late double left; // left edge of the timeline
  double get right => left + dayCount * dayWidth;

  late final TextStyle taskStyle;
  late final TextStyle milestoneStyle;
  late final TextStyle noteStyle;
  late final TextStyle separatorStyle;
  late final TextStyle timelineStyle;

  _GanttPainter(this.d, this.measurer)
      : style = d.style ?? StyleSheet(),
        words = _Words.of(d.language) {
    const base = TextStyle(color: _black, fontSize: 11);
    taskStyle = _styled('task', base);
    milestoneStyle = _styled('milestone', base);
    separatorStyle = _styled('separator', base);
    noteStyle = _styled('note', base.copyWith(fontSize: 9));
    timelineStyle = _styled('timeline', base.copyWith(fontSize: 10));
  }

  TextStyle _styled(String selector, TextStyle base) =>
      style.textStyle('ganttDiagram', selector, base);
  Color? _color(String selector, String property) =>
      style.color('ganttDiagram', selector, property);

  double _dayX(DateTime time) =>
      left + _seconds(first, time) / Duration.secondsPerDay * dayWidth;
  double _startX(GanttItem item) => _dayX(_start(item));
  double _endX(GanttItem item) =>
      _startX(item) +
      _duration(item).inSeconds / Duration.secondsPerDay * dayWidth;

  /// Where the bar of a task is, or the diamond of a milestone.
  Rect _box(GanttItem item, _Row row) {
    if (item is GanttMilestone) {
      return Rect.fromCircle(
          center: Offset(_startX(item) + dayWidth / 2,
              row.top + _rowMargin + _milestoneRadius),
          radius: _milestoneRadius);
    }
    // Themes with wide margins have them above and below only.
    final side =
        style.theme != null && _taskMargin > 5 ? _rowMargin : _taskMargin;
    final x1 = math.max(left, _startX(item)) + side;
    final x2 = math.min(right, _endX(item)) - side;
    return Rect.fromLTRB(x1, row.top + _taskMargin, math.max(x1 + 1, x2),
        row.top + row.height - _taskMargin);
  }

  late final double _taskMargin =
      style.number('ganttDiagram', 'task', 'Margin') ?? _rowMargin;
  late final double _taskPadding =
      style.number('ganttDiagram', 'task', 'Padding') ?? 0;
  double get _milestoneRadius =>
      ((milestoneStyle.fontSize ?? 11) / 2).floorToDouble();

  void _text(String text, TextStyle style, double x, double y) {
    if (style.color == _transparent) return;
    shapes.add(SceneText(offset: Offset(x, y), text: text, textStyle: style));
  }

  void _fill(Rect rect, Color color) => shapes.add(SceneBox(
        rect: rect,
        textStyle: timelineStyle,
        fill: color,
        stroke: _transparent,
      ));

  void _line(Offset from, Offset to, Color color,
          {double width = 1, (double, double)? dash}) =>
      shapes.add(SceneLine(
        from: from,
        to: to,
        head: null,
        stroke: color,
        strokeWidth: width,
        dashed: dash != null,
        dash: dash ?? (6, 4),
      ));

  Scene build() {
    _computeRange();
    left = _tableWidths().fold(0.0, (a, b) => a + b);

    final headerHeight = _headerHeight();
    final rows = <GanttItem, _Row>{};
    final notes = <(Rect, TextBlock)>[];
    final bodyBottom = _placeRows(headerHeight, rows, notes);
    final gridBottom = bodyBottom + _resourcesHeight();
    final footerHeight = d.showFootbox ? _footerHeight() : 0.0;

    _drawTable(headerHeight, gridBottom, rows);
    _drawTimelineBackground(headerHeight, gridBottom, footerHeight);
    _drawDays(headerHeight, gridBottom);
    _drawHeader(headerHeight, gridBottom);
    for (final day in d.verticalSeparators) {
      _line(Offset(_dayX(day), headerHeight), Offset(_dayX(day), gridBottom),
          _black,
          width: 2, dash: (2, 2));
    }
    for (final link in d.links) {
      _drawLink(link, rows);
    }
    for (final (rect, block) in notes) {
      _drawNote(rect, block);
    }
    var maxX = right;
    for (final item in d.items) {
      if (item is! GanttSection && !_isPrinted(item)) continue;
      maxX = math.max(maxX, _drawItem(item, rows[item]!));
    }
    shapes.addAll(labels);
    _drawResources(bodyBottom);
    if (d.showFootbox) _drawFooter(gridBottom);
    for (final (rect, _) in notes) {
      maxX = math.max(maxX, rect.right);
    }

    return Scene(
      size: Size((maxX + _rightMargin).ceilToDouble(),
          (gridBottom + footerHeight + 1).ceilToDouble()),
      shapes: shapes,
      background: d.decorations.skin.backgroundColor,
    );
  }

  // --- Extent ------------------------------------------------------------

  void _computeRange() {
    var from = d.projectStart;
    var to = d.projectStart;
    void include(DateTime a, DateTime b) {
      a = _dayOf(a);
      b = _dayOf(b);
      if (a.isBefore(from)) from = a;
      if (b.isAfter(to)) to = b;
    }

    for (final item in d.items) {
      if (item is! GanttSection) include(_firstDay(item), _lastDay(item));
    }
    for (final range in [...d.coloredDays, ...d.namedDays]) {
      include(from, range.to);
    }
    first = _dayOf(d.printFrom ?? from);
    last = _dayOf(d.printTo ?? to);
    dayCount = math.max(1, _days(first, last) + 1);
  }

  bool _isPrinted(GanttItem item) =>
      !_lastDay(item).isBefore(first) && !_firstDay(item).isAfter(last);

  // --- Table -------------------------------------------------------------

  TextStyle get _tableStyle => style.theme == null
      ? TextStyle(color: timelineStyle.color, fontSize: 10)
      : timelineStyle.copyWith(fontWeight: FontWeight.normal);

  List<String> _tableCells(GanttItem item) {
    final start = _start(item);
    final length = _duration(item);
    // An end at midnight is that of the day before.
    final end = _lastDay(item);
    final endTime = _atMidnight(_end(item)) ? '' : _time(_end(item));
    final startTime = _atMidnight(start) ? '' : _time(start);
    String name(DateTime day) => d.hasCalendar
        ? words.shortDate(day)
        : 'Day ${_days(d.projectStart, day) + 1}';
    return [
      '${name(start)}$startTime',
      '${name(end)}$endTime',
      words.duration(length),
    ];
  }

  static bool _atMidnight(DateTime t) =>
      t.hour == 0 && t.minute == 0 && t.second == 0;

  static String _time(DateTime t) => ' ${[
        t.hour,
        t.minute,
        if (t.second != 0) t.second,
      ].map((n) => '$n'.padLeft(2, '0')).join(':')}';

  List<double> _tableWidths() {
    final widths = [
      for (final h in words.columns) measurer.measure(h, _tableStyle).width,
    ];
    for (final item in d.items) {
      if (item is GanttSection) continue;
      final cells = _tableCells(item);
      for (var i = 0; i < 3; i++) {
        widths[i] =
            math.max(widths[i], measurer.measure(cells[i], _tableStyle).width);
      }
    }
    return [for (final w in widths) w + _cellPadding * 2];
  }

  void _drawTable(
      double headerHeight, double bottom, Map<GanttItem, _Row> rows) {
    final widths = _tableWidths();
    final width = widths.fold(0.0, (a, b) => a + b);
    for (final y in [0.0, headerHeight, bottom]) {
      _line(Offset(0, y), Offset(width, y), _gridInk);
    }
    var x = 0.0;
    for (var i = 0; i < 3; i++) {
      _line(Offset(x, 0), Offset(x, bottom), _gridInk);
      final h = measurer.measure(words.columns[i], _tableStyle).height;
      _text(words.columns[i], _tableStyle, x + _cellPadding,
          (headerHeight - h) / 2);
      for (final item in d.items) {
        if (item is GanttSection || !_isPrinted(item)) continue;
        final cell = _tableCells(item)[i];
        _text(
            cell,
            _tableStyle,
            x + _cellPadding,
            rows[item]!.center -
                measurer.measure(cell, _tableStyle).height / 2);
      }
      x += widths[i];
    }
    _line(Offset(x, 0), Offset(x, bottom), _gridInk);
  }

  // --- Rows --------------------------------------------------------------

  double _rowHeight(GanttItem item) {
    if (item is GanttMilestone) {
      return measurer.measure('X', milestoneStyle).height + _rowMargin * 2;
    }
    return measurer.measure('X', taskStyle).height +
        (_taskMargin + _taskPadding) * 2;
  }

  static const _notePadding = 6.0;

  TextBlock _noteText(String note) =>
      TextBlock([for (final l in note.split('\n')) (l, noteStyle)], measurer,
          strict: true);

  late final double _separatorMargin =
      style.number('ganttDiagram', 'separator', 'Margin') ?? 5;
  late final double _separatorPadding =
      style.number('ganttDiagram', 'separator', 'Padding') ?? 5;

  /// Stacks rows from [top] and returns the bottom of the last one. A row is
  /// pushed below a note only when it would otherwise overlap it.
  double _placeRows(
      double top, Map<GanttItem, _Row> rows, List<(Rect, TextBlock)> notes) {
    var y = top;
    var bottom = top;
    for (final item in d.items) {
      if (item is GanttSection) {
        for (final (rect, _) in notes) {
          y = math.max(y, rect.bottom);
        }
        final height = measurer.measure('X', separatorStyle).height +
            (_separatorMargin + _separatorPadding) * 2;
        rows[item] = _Row(y, height);
        y += height;
        bottom = math.max(bottom, y);
        continue;
      }
      final anchor = switch (item) {
        GanttTask(:final sameRowAs) => sameRowAs,
        GanttMilestone(:final sameRowAs) => sameRowAs,
        GanttSection() => null,
      };
      final anchorRow = anchor == null ? null : rows[anchor];
      if (anchorRow != null) {
        rows[item] = anchorRow;
      } else {
        final height = _rowHeight(item);
        var moved = true;
        while (moved) {
          moved = false;
          final area = Rect.fromLTRB(_startX(item), y,
              math.max(_endX(item), _startX(item)), y + height);
          for (final (rect, _) in notes) {
            if (rect.overlaps(area)) {
              y = rect.bottom;
              moved = true;
            }
          }
        }
        rows[item] = _Row(y, height);
        y += height;
        bottom = math.max(bottom, y);
      }
      final note = switch (item) {
        GanttTask(:final note) => note,
        GanttMilestone(:final note) => note,
        GanttSection() => null,
      };
      if (note != null) {
        final row = rows[item]!;
        final block = _noteText(note);
        final rect = Offset(_startX(item), row.top + row.height) &
            Size(block.size.width + _notePadding * 2 + 9,
                block.size.height + 10);
        notes.add((rect, block));
        bottom = math.max(bottom, rect.bottom);
      }
    }
    return bottom;
  }

  // --- Timeline ----------------------------------------------------------

  static const _monthRow = 14.0;
  static const _dayRow = 12.0;
  static const _bandRow = 16.0;
  static const _nameRow = 16.0;

  /// Range names are only shown on scales fine enough to place them.
  List<GanttDayRange> get _namedDays => switch (d.scale) {
        GanttScale.quarterly || GanttScale.yearly => const [],
        _ => d.namedDays,
      };

  double _headerHeight() {
    final names = _namedDays.isEmpty ? 0.0 : _nameRow;
    if (!d.hasCalendar && d.scale == GanttScale.daily) return _bandRow + names;
    return names +
        switch (d.scale) {
          GanttScale.daily => _monthRow + _dayRow * 2 + 1,
          GanttScale.weekly => 27,
          GanttScale.monthly || GanttScale.quarterly => 30,
          GanttScale.yearly => 17,
        };
  }

  double _footerHeight() {
    if (!d.hasCalendar && d.scale == GanttScale.daily) return _bandRow - 1;
    return switch (d.scale) {
      GanttScale.daily => 39,
      GanttScale.weekly => _bandRow,
      GanttScale.monthly || GanttScale.quarterly => 30,
      GanttScale.yearly => 17,
    };
  }

  static const _boldStyle =
      TextStyle(color: _black, fontSize: 12, fontWeight: FontWeight.bold);

  TextStyle get _bandStyle => _boldStyle.copyWith(color: timelineStyle.color);

  Iterable<DateTime> get _allDays sync* {
    for (var i = 0; i < dayCount; i++) {
      yield _addDays(first, i);
    }
  }

  void _drawTimelineBackground(double top, double bottom, double footer) {
    final color = _color('timeline', 'BackgroundColor');
    if (color == null) return;
    _fill(Rect.fromLTRB(left, 0, right, top), color);
    if (footer > 0) {
      _fill(Rect.fromLTRB(left, bottom, right, bottom + footer), color);
    }
  }

  void _drawDays(double top, double bottom) {
    // Merge neighbouring days that share a colour into one rectangle.
    final closed =
        _color('closed', 'BackgroundColor') ?? const Color(0xFFF1E5E5);
    Color? colorOf(DateTime day) {
      for (final range in d.coloredDays.reversed) {
        if (!day.isBefore(range.from) && !day.isAfter(range.to)) {
          return range.color;
        }
      }
      return d.calendar.isClosed(day) ? closed : null;
    }

    Color? current;
    var from = left;
    void flush(double x) {
      if (current != null) _fill(Rect.fromLTRB(from, top, x, bottom), current);
    }

    for (final day in _allDays) {
      final color = colorOf(day);
      if (color != current) {
        flush(_dayX(day));
        current = color;
        from = _dayX(day);
      }
    }
    flush(right);
    for (final range in _namedDays) {
      _text(range.name!, timelineStyle.copyWith(fontSize: 12),
          math.max(left, _dayX(range.from)), top - _nameRow);
    }
  }

  /// Consecutive days grouped by [key], as (first day, start x, end x).
  List<(DateTime, double, double)> _groups(Object Function(DateTime) key) {
    final out = <(DateTime, double, double)>[];
    Object? previous;
    for (final day in _allDays) {
      final k = key(day);
      final x = _dayX(day);
      if (k == previous) {
        final g = out.last;
        out.last = (g.$1, g.$2, x + dayWidth);
      } else {
        out.add((day, x, x + dayWidth));
        previous = k;
      }
    }
    return out;
  }

  /// Draws the longest of [options] that fits, centred between [x1] and [x2].
  void _centered(
      List<String> options, TextStyle style, double x1, double x2, double y,
      {bool force = true}) {
    for (final (i, text) in options.indexed) {
      final width = measurer.measure(text, style).width;
      if (width <= x2 - x1 || (force && i == options.length - 1)) {
        _text(text, style, math.max(x1, (x1 + x2 - width) / 2), y);
        return;
      }
    }
  }

  Color get _gridInk => _color('timeline', 'LineColor') ?? _gridColor;

  void _drawHeader(double top, double bottom) {
    final grid = _gridInk;
    void vertical(double x, double y1, double y2) =>
        _line(Offset(x, y1), Offset(x, y2), grid);

    final bandsBottom = top - (_namedDays.isEmpty ? 0.0 : _nameRow);
    switch (d.scale) {
      case GanttScale.daily:
        if (d.hasCalendar) {
          _drawMonthNames(0);
          _drawDayLabels(_monthRow - 1, bandsBottom - _dayRow - 1);
          for (var i = 0; i <= dayCount; i++) {
            vertical(left + i * dayWidth, top, bottom);
          }
        } else {
          _drawDayLabels(null, 1);
          for (var i = 0; i <= dayCount; i++) {
            vertical(left + i * dayWidth, 6, bottom + 8);
          }
        }
      case GanttScale.weekly:
        _drawBands(_months(true), 0, _bandRow, top, bottom);
        for (final (day, x1, x2) in _groups(_weekStartOf)) {
          if (day.weekday != d.weekStart) continue;
          vertical(x1, _bandRow, bottom);
          final label = _weekLabel(day);
          if (x2 - x1 < measurer.measure(label, timelineStyle).width + 5) {
            continue;
          }
          _text(label, timelineStyle, x1 + 5, _bandRow - 1);
        }
        vertical(right, 0, bottom);
      case GanttScale.monthly:
      case GanttScale.quarterly:
        _drawBands(_years(), 0, _bandRow, top, bottom);
        _drawBands(_minorBands(), _bandRow, bandsBottom, top, bottom);
      case GanttScale.yearly:
        _drawBands(_years(), 0, bandsBottom, top, bottom);
    }
    _line(Offset(left, top), Offset(right, top), grid);
  }

  void _drawFooter(double top) {
    switch (d.scale) {
      case GanttScale.daily:
        if (d.hasCalendar) {
          _drawDayLabels(top, top + _dayRow + 1);
          _drawMonthNames(top + _dayRow * 2 + 1);
        } else {
          _drawDayLabels(null, top + 1);
        }
      case GanttScale.weekly:
        _drawBands(_months(true), top, top + _bandRow, null, null);
      case GanttScale.monthly:
      case GanttScale.quarterly:
        _drawBands(_minorBands(), top, top + 14, null, null);
        _drawBands(_years(), top + 14, top + 30, null, null);
      case GanttScale.yearly:
        _drawBands(_years(), top, top + 17, null, null);
    }
    _line(Offset(left, top), Offset(right, top), _gridInk);
  }

  void _drawMonthNames(double y) {
    for (final (day, x1, x2) in _groups((day) => day.year * 100 + day.month)) {
      _centered(
        [
          '${words.month(day)} ${day.year}',
          words.month(day),
          words.shortMonth(day),
        ],
        _bandStyle,
        x1,
        x2,
        y,
      );
    }
  }

  /// Weekday names at [weekdayY] (when given) and day numbers at [numberY].
  void _drawDayLabels(double? weekdayY, double numberY) {
    final closed = _color('closed', 'FontColor') ?? _closedText;
    var index = _days(d.projectStart, first);
    for (final day in _allDays) {
      final style = d.calendar.isClosed(day)
          ? timelineStyle.copyWith(color: closed)
          : timelineStyle;
      final x = _dayX(day);
      if (weekdayY != null) {
        _centered([words.weekday(day)], style, x, x + dayWidth, weekdayY);
      }
      index++;
      _centered(['${d.hasCalendar ? day.day : index}'], style, x, x + dayWidth,
          numberY);
    }
  }

  List<(List<String>, double, double, bool)> _months(bool withYear) => [
        for (final (day, x1, x2)
            in _groups((day) => day.year * 100 + day.month))
          (
            withYear
                ? [
                    '${words.shortMonth(day)} ${day.year}',
                    words.shortMonth(day),
                  ]
                : [words.month(day), words.shortMonth(day)],
            x1,
            x2,
            !withYear,
          ),
      ];

  List<(List<String>, double, double, bool)> _years() => [
        for (final (day, x1, x2) in _groups((day) => day.year))
          (['${day.year}'], x1, x2, false),
      ];

  List<(List<String>, double, double, bool)> _minorBands() =>
      d.scale == GanttScale.monthly
          ? _months(false)
          : [
              for (final (day, x1, x2)
                  in _groups((day) => day.year * 10 + (day.month - 1) ~/ 3))
                (['Q${(day.month - 1) ~/ 3 + 1}'], x1, x2, true),
            ];

  /// Draws one row of labelled cells (label options, x1, x2, minor?).
  void _drawBands(List<(List<String>, double, double, bool)> bands, double top,
      double bottom, double? bodyTop, double? bodyBottom) {
    final grid = _gridInk;
    for (final (labels, x1, x2, minor) in bands) {
      final style = minor ? timelineStyle : _bandStyle;
      final height = measurer.measure(labels.last, style).height;
      _centered(labels, style, x1, x2, (top + bottom - height) / 2,
          force: d.scale != GanttScale.yearly);
      _line(Offset(x1, top), Offset(x1, bottom), grid);
      if (bodyTop != null) {
        _line(Offset(x1, bodyTop), Offset(x1, bodyBottom!), grid);
      }
    }
    _line(Offset(right, top), Offset(right, bodyBottom ?? bottom), grid);
    _line(Offset(left, top), Offset(right, top), grid);
    _line(Offset(left, bottom), Offset(right, bottom), grid);
  }

  DateTime _weekStartOf(DateTime day) =>
      _addDays(day, -((day.weekday - d.weekStart) % 7));

  String _weekLabel(DateTime weekStart) {
    if (d.weekCalendarDate) return '${weekStart.day}';
    if (d.firstWeekNumber != null) {
      final origin = _weekStartOf(d.projectStart);
      return '${d.firstWeekNumber! + _days(origin, weekStart) ~/ 7}';
    }
    // The week belongs to the year holding at least [minDaysInFirstWeek] of
    // its first days.
    DateTime firstWeek(int year) {
      final start = _weekStartOf(DateTime(year));
      final inYear = 7 - _days(start, DateTime(year));
      return inYear >= d.minDaysInFirstWeek ? start : _addDays(start, 7);
    }

    var origin = firstWeek(weekStart.year + 1);
    if (weekStart.isBefore(origin)) origin = firstWeek(weekStart.year);
    if (weekStart.isBefore(origin)) origin = firstWeek(weekStart.year - 1);
    return '${_days(origin, weekStart) ~/ 7 + 1}';
  }

  // --- Items -------------------------------------------------------------

  /// Draws [item] and returns its right-most x coordinate.
  double _drawItem(GanttItem item, _Row row) {
    switch (item) {
      case GanttSection():
        return _drawSection(item, row);
      case GanttMilestone():
        return _drawMilestone(item, row);
      case GanttTask():
        return _drawTask(item, row);
    }
  }

  double _drawSection(GanttSection section, _Row row) {
    final background = _color('separator', 'BackgroundColor');
    final size = measurer.measure(section.title, separatorStyle);
    if (background != null) {
      _fill(
          Rect.fromLTRB(left, row.top + _separatorMargin, right,
              row.top + row.height - _separatorMargin),
          background);
    }
    final y = row.center;
    final ink = _color('separator', 'LineColor') ?? _ink;
    if (section.title.isEmpty) {
      _line(Offset(left, y), Offset(right - 1, y), ink);
      return right;
    }
    final textLeft = left + _separatorPadding + 5;
    _line(Offset(left, y), Offset(textLeft - 5, y), ink);
    final textRight = textLeft + size.width;
    if (textRight + 5 < right - 1) {
      _line(Offset(textRight + 5, y), Offset(right - 1, y), ink);
    }
    _text(section.title, separatorStyle, textLeft, y - size.height / 2);
    return textRight;
  }

  double _drawMilestone(GanttMilestone m, _Row row) {
    final box = _box(m, row);
    shapes.add(SceneDiamond(
      rect: box,
      textStyle: milestoneStyle,
      fill: m.deleted
          ? const Color(0xFFFFFFFF)
          : m.color ?? _color('milestone', 'BackGroundColor') ?? _black,
      stroke: m.borderColor ?? _color('milestone', 'LineColor') ?? _black,
    ));
    return _drawLabel(m.name, milestoneStyle, box.right + 3, row);
  }

  double _drawLabel(String text, TextStyle style, double x, _Row row) {
    final size = measurer.measure(text, style);
    if (style.color != _transparent) {
      labels.add(SceneText(
        offset: Offset(x, row.center - size.height / 2),
        text: text,
        textStyle: style,
      ));
    }
    return x + size.width;
  }

  double _drawTask(GanttTask t, _Row row) {
    final box = _box(t, row);
    final fill = t.deleted
        ? const Color(0xFFFFFFFF)
        : t.color ??
            _color('task', 'BackGroundColor') ??
            const Color(0xFFE2E2F0);
    final stroke = t.borderColor ??
        (t.color != null && !t.deleted ? t.color : null) ??
        _color('task', 'LineColor') ??
        _ink;
    _drawBar(t, box, fill, stroke);

    final resources = d.showResourceNames ? t.resources : null;
    final label = [t.name, if (resources != null) resources].join(' ');
    final width = measurer.measure(label, taskStyle).width;
    final inside = width + _rowMargin * 2 <= box.width;
    final x = inside
        ? math.max(left, _startX(t)) + 6
        : math.min(right, _endX(t)) + _rowMargin;
    return math.max(box.right, _drawLabel(label, taskStyle, x, row));
  }

  void _drawBar(GanttTask t, Rect box, Color fill, Color stroke) {
    final segments = _workedSegments(t, box);
    if (segments.isEmpty) segments.add((box.left, box.right));
    final radius = math.min(
        (style.number('ganttDiagram', 'task', 'RoundCorner') ?? 0) / 2,
        box.height / 2);
    // Ends beyond the printed days are left open.
    final opens = _startX(t) < left - 0.1;
    final closes = _endX(t) <= right + 0.1;

    /// Outline of the bar between two of its [segments]' coordinates.
    Path outline(double x1, double x2) {
      final start = opens || x1 > box.left ? 0.0 : radius;
      final end = !closes || x2 < box.right ? 0.0 : radius;
      return Path()
        ..addRRect(RRect.fromLTRBAndCorners(
          x1, box.top, x2, box.bottom, //
          topLeft: Radius.circular(start),
          bottomLeft: Radius.circular(start),
          topRight: Radius.circular(end),
          bottomRight: Radius.circular(end),
        ));
    }

    void area(Path path, Color color) =>
        shapes.add(ScenePath(path: path, fill: color, stroke: _transparent));

    // The share that is done is that of the days worked.
    final worked = segments.fold(0.0, (w, s) => w + s.$2 - s.$1);
    var done = t.deleted ? worked : worked * (t.completion ?? 100) / 100;
    final undone = _color('undone', 'BackGroundColor') ??
        _color('task.unstarted', 'BackGroundColor') ??
        const Color(0xFFFFFFFF);
    // Interrupted tasks are filled first and the open share drawn on top, so
    // a clear colour leaves them whole.
    if (segments.length > 1 && undone.a == 0) done = worked;
    for (final (x1, x2) in segments) {
      final split = (x1 + done).clamp(x1, x2);
      if (split > x1) area(outline(x1, split), fill);
      if (split < x2) area(outline(split, x2), undone);
      done -= split - x1;
    }

    if (segments.length == 1 && !opens && closes) {
      if (radius == 0) {
        shapes.add(SceneBox(
          rect: box,
          textStyle: taskStyle,
          fill: _transparent,
          stroke: stroke,
        ));
      } else {
        shapes
            .add(ScenePath(path: outline(box.left, box.right), stroke: stroke));
      }
      return;
    }
    for (final (i, (x1, x2)) in segments.indexed) {
      final roundStart = i == 0 && !opens;
      final roundEnd = i == segments.length - 1 && closes;
      final path = Path();
      for (final (y, inner) in [(box.top, 1), (box.bottom, -1)]) {
        final corner = Radius.circular(radius);
        if (roundStart) {
          path
            ..moveTo(x1, box.center.dy)
            ..lineTo(x1, y + inner * radius)
            ..arcToPoint(Offset(x1 + radius, y),
                radius: corner, clockwise: inner == 1);
        } else {
          path.moveTo(x1, y);
        }
        if (roundEnd) {
          path
            ..lineTo(x2 - radius, y)
            ..arcToPoint(Offset(x2, y + inner * radius),
                radius: corner, clockwise: inner == 1)
            ..lineTo(x2, box.center.dy);
        } else {
          path.lineTo(x2, y);
        }
      }
      shapes.add(ScenePath(path: path, stroke: stroke));
      if (i == 0) continue;
      for (final y in [box.top, box.bottom]) {
        _line(Offset(segments[i - 1].$2 + 3, y), Offset(x1 - 3, y), stroke,
            dash: (2, 3));
      }
    }
  }

  /// Horizontal stretches of [box] on which the task is being worked on.
  List<(double, double)> _workedSegments(GanttTask t, Rect box) {
    final out = <(double, double)>[];
    var open = false;
    final from = _dayOf(t.start);
    for (var i = 0; i <= _days(from, _lastDay(t)); i++) {
      final day = _addDays(from, i);
      final x = _dayX(day);
      if (d.calendar.isClosed(day) || t.pauses.contains(day)) {
        open = false;
        continue;
      }
      final x1 = math.max(box.left, x);
      final x2 = math.min(box.right, x + dayWidth);
      if (x2 <= x1) continue;
      if (open) {
        out.last = (out.last.$1, x2);
      } else {
        out.add((x1, x2));
        open = true;
      }
    }
    return out;
  }

  void _drawNote(Rect rect, TextBlock block) {
    shapes.add(SceneNote(
      rect: rect,
      text: '',
      textStyle: noteStyle,
      shadow:
          parseShadow(style.value('ganttDiagram', 'note', 'Shadowing')) ?? 0,
      fill: _color('note', 'BackGroundColor') ?? const Color(0xFFFEFFDD),
      stroke: _color('note', 'LineColor') ?? _ink,
      strokeWidth: style.number('ganttDiagram', 'note', 'LineThickness') ?? 0.5,
      foldSize: 10,
    ));
    block.paint(shapes, rect.topLeft + const Offset(_notePadding, 5),
        span: (rect.left, rect.right));
  }

  // --- Links -------------------------------------------------------------

  void _drawLink(GanttLink link, Map<GanttItem, _Row> rows) {
    if (!_isPrinted(link.from) || !_isPrinted(link.to)) return;
    final sourceRow = rows[link.from]!;
    final targetRow = rows[link.to]!;
    final source = _box(link.from, sourceRow);
    final target = _box(link.to, targetRow);
    final color = link.color ?? _color('arrow', 'LineColor') ?? _ink;
    final pattern = double.tryParse(style
            .value('ganttDiagram', 'arrow', 'LineStyle')
            ?.split(RegExp('[;, -]'))
            .first ??
        '');
    final dash = switch (link.style) {
      GanttLinkStyle.dashed => (7.0, 7.0),
      GanttLinkStyle.dotted => (1.0, 3.0),
      _ => pattern == null || pattern <= 0 ? null : (pattern, pattern),
    };
    final width = link.style == GanttLinkStyle.bold ? 2.0 : 1.5;

    // The head stops short of the bar; [inward] points at it.
    final inward = link.toEnd ? -1.0 : 1.0;
    final tip = Offset(
        link.toEnd ? _endX(link.to) : _startX(link.to), target.center.dy);
    final stop = tip.translate(-3 * inward, 0);
    final below = target.center.dy > source.center.dy;
    // Where a line leaves through the lower or upper edge of the bar.
    final drop = Offset(
        link.from is GanttMilestone
            ? source.center.dx
            : link.fromEnd
                ? math.max(source.right - 6, source.left)
                : math.min(source.left + 6, source.right),
        below ? source.bottom : source.top);
    final side =
        Offset(link.fromEnd ? source.right : source.left, source.center.dy);
    final List<Offset> points;
    if (identical(sourceRow, targetRow)) {
      points = [side, stop];
    } else if (link.fromEnd == link.toEnd) {
      final outer = link.fromEnd
          ? math.max(source.right + 8, target.right + 10)
          : math.min(source.left - 8, target.left - 10);
      points = [side, Offset(outer, side.dy), Offset(outer, tip.dy), stop];
    } else if (!link.fromEnd || tip.dx >= drop.dx) {
      points = [drop, Offset(drop.dx, tip.dy), stop];
    } else {
      // Back to a task that starts earlier, between the rows.
      final out = side.dx + 6, back = target.left - 10;
      points = [
        side,
        Offset(out, side.dy),
        Offset(out, targetRow.top),
        Offset(back, targetRow.top),
        Offset(back, tip.dy),
        stop,
      ];
    }
    shapes
      ..add(ScenePath(
        path: Path()..addPolygon(points, false),
        stroke: color,
        strokeWidth: width,
        dash: dash,
      ))
      ..add(ScenePolygon(
        points: [
          tip,
          tip.translate(-4 * inward, -4),
          tip.translate(-4 * inward, 4),
        ],
        fill: color,
        stroke: color,
      ));
  }

  // --- Resources ---------------------------------------------------------

  double _resourcesHeight() =>
      d.showResourceFootbox ? d.resources.length * _resourceHeight : 0;

  void _drawResources(double top) {
    if (!d.showResourceFootbox) return;
    const name = TextStyle(color: _black, fontSize: 13);
    const value = TextStyle(color: _black, fontSize: 9);
    // Wide scales show one figure per week or band instead of one per day.
    final cells = switch (d.scale) {
      GanttScale.daily => _groups((day) => day),
      GanttScale.weekly => _groups(_weekStartOf),
      _ => _groups((day) => day.year * 100 + day.month),
    };
    for (final resource in d.resources) {
      _text(resource.name, name, left, top);
      _line(Offset(left, top + 15), Offset(right, top + 15), _black);
      for (final (day, x1, x2) in cells) {
        final count = ((x2 - x1) / dayWidth).round();
        var load = 0;
        for (var i = 0; i < count; i++) {
          load = math.max(load, resource.load[_addDays(day, i)] ?? 0);
        }
        if (load == 0) continue;
        _centered(
            ['$load'],
            load > 100 ? value.copyWith(color: const Color(0xFFFF0000)) : value,
            x1,
            x2,
            top + 16);
      }
      top += _resourceHeight;
    }
  }
}

DateTime _start(GanttItem item) => switch (item) {
      GanttTask(:final start) => start,
      GanttMilestone(:final date) => date,
      GanttSection() => throw ArgumentError('sections have no date'),
    };

Duration _duration(GanttItem item) {
  final length = switch (item) {
    GanttTask(:final duration) => duration,
    GanttMilestone(:final duration) => duration,
    GanttSection() => Duration.zero,
  };
  return length > Duration.zero ? length : const Duration(days: 1);
}

/// First moment after [item].
DateTime _end(GanttItem item) => _addSeconds(_start(item), _duration(item));

DateTime _firstDay(GanttItem item) => _dayOf(_start(item));

DateTime _lastDay(GanttItem item) => _dayOf(
    _addSeconds(_start(item), _duration(item) - const Duration(seconds: 1)));

DateTime _dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

DateTime _addSeconds(DateTime t, Duration d) =>
    DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second + d.inSeconds);

/// Calendar arithmetic that ignores daylight-saving shifts.
DateTime _addDays(DateTime day, int n) =>
    DateTime(day.year, day.month, day.day + n);

int _days(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

/// Wall-clock seconds between two moments.
int _seconds(DateTime a, DateTime b) {
  DateTime utc(DateTime t) =>
      DateTime.utc(t.year, t.month, t.day, t.hour, t.minute, t.second);
  return utc(b).difference(utc(a)).inSeconds;
}

/// Calendar vocabulary of the languages gantt diagrams support.
class _Words {
  final List<String> columns;
  final List<String> _months;
  final List<String>? _shortMonths;
  final List<String> _weekdays; // Monday first
  final String Function(DateTime, String shortMonth) _shortDate;

  /// [n] days, hours, minutes or seconds, by index.
  final String Function(int unit, int n) _amount;
  final String _separator;

  const _Words(this.columns, this._months, this._shortMonths, this._weekdays,
      this._shortDate, this._amount,
      {String separator = ', '})
      : _separator = separator;

  String duration(Duration d) {
    final parts = [
      d.inDays,
      d.inHours % 24,
      d.inMinutes % 60,
      d.inSeconds % 60,
    ];
    return [
      for (final (unit, n) in parts.indexed)
        if (n != 0) _amount(unit, n),
    ].join(_separator);
  }

  static String Function(int, int) _units(List<(String, String)> units) =>
      (unit, n) => '$n ${n == 1 ? units[unit].$1 : units[unit].$2}';

  String month(DateTime d) => _months[d.month - 1];
  String shortMonth(DateTime d) =>
      _shortMonths?[d.month - 1] ??
      (month(d).length > 3 ? month(d).substring(0, 3) : month(d));
  String weekday(DateTime d) => _weekdays[d.weekday - 1];
  String shortDate(DateTime d) => _shortDate(d, shortMonth(d));

  static _Words of(String language) => switch (language) {
        'de' => _german,
        'ja' => _japanese,
        'ko' => _korean,
        'zh' => _chinese,
        'fr' => _french,
        'es' => _spanish,
        'ru' => _russian,
        _ => _english,
      };

  static final _english = _Words(
    const ['Start', 'End', 'Duration'],
    const [
      'January', 'February', 'March', 'April', 'May', 'June', 'July', //
      'August', 'September', 'October', 'November', 'December',
    ],
    null,
    const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su'],
    (d, month) => '$month ${d.day}',
    _units(const [
      ('day', 'days'),
      ('hour', 'hours'),
      ('minute', 'minutes'),
      ('second', 'seconds'),
    ]),
  );

  static final _german = _Words(
    const ['Start', 'Ende', 'Dauer'],
    const [
      'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', //
      'August', 'September', 'Oktober', 'November', 'Dezember',
    ],
    null,
    const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'],
    (d, month) => '${d.day}. $month',
    _units(const [
      ('Tag', 'Tage'),
      ('Stunde', 'Stunden'),
      ('Minute', 'Minuten'),
      ('Sekunde', 'Sekunden'),
    ]),
  );

  static final _japanese = _Words(
    const ['開始', '終了', '期間'],
    [for (var m = 1; m <= 12; m++) '$m月'],
    [for (var m = 1; m <= 12; m++) '$m月'],
    const ['月', '火', '水', '木', '金', '土', '日'],
    (d, month) => '${d.month}月/${d.day}日',
    (unit, n) => '$n${const ['日', '時間', '分', '秒'][unit]}',
    separator: '',
  );

  static final _korean = _Words(
    const ['시작', '끝', '기간'],
    [for (var m = 1; m <= 12; m++) '$m월'],
    [for (var m = 1; m <= 12; m++) '$m월'],
    const ['월', '화', '수', '목', '금', '토', '일'],
    (d, month) => '${d.month}월 ${d.day}일',
    (unit, n) => '$n${const ['일', '시간', '분', '초'][unit]}',
  );

  static final _chinese = _Words(
    const ['开始', '结束', '持续时间'],
    const [
      '一月', '二月', '三月', '四月', '五月', '六月', //
      '七月', '八月', '九月', '十月', '十一月', '十二月',
    ],
    [for (var m = 1; m <= 12; m++) '$m月'],
    const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'],
    (d, month) => '${d.month}月${d.day}日',
    (unit, n) => '$n${const ['天', '小时', '分钟', '秒'][unit]}',
    separator: '',
  );

  static final _french = _Words(
    const ['Début', 'Fin', 'Durée'],
    const [
      'janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', //
      'août', 'septembre', 'octobre', 'novembre', 'décembre',
    ],
    const [
      'janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', //
      'août', 'sept.', 'oct.', 'nov.', 'déc.',
    ],
    const ['lu', 'ma', 'me', 'je', 've', 'sa', 'di'],
    (d, month) => '${d.day} $month',
    _units(const [
      ('jour', 'jours'),
      ('heure', 'heures'),
      ('minute', 'minutes'),
      ('seconde', 'secondes'),
    ]),
  );

  static final _spanish = _Words(
    const ['Inicio', 'Fin', 'Duración'],
    const [
      'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', //
      'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
    ],
    const [
      'ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', //
      'ago', 'sept', 'oct', 'nov', 'dic',
    ],
    const ['lu', 'ma', 'mi', 'ju', 'vi', 'sá', 'do'],
    (d, month) => '${d.day} de $month',
    _units(const [
      ('día', 'días'),
      ('hora', 'horas'),
      ('minuto', 'minutos'),
      ('segundo', 'segundos'),
    ]),
  );

  static const _russianMonths = [
    'январь', 'февраль', 'март', 'апрель', 'май', 'июнь', 'июль', //
    'август', 'сентябрь', 'октябрь', 'ноябрь', 'декабрь',
  ];
  static const _russianUnits = [
    ('день', 'дня', 'дней'),
    ('час', 'часа', 'часов'),
    ('минута', 'минуты', 'минут'),
    ('секунда', 'секунды', 'секунд'),
  ];

  static final _russian = _Words(
    const ['Начало', 'Окончание', 'Длительность'],
    _russianMonths,
    const [
      'янв.', 'февр.', 'март', 'апр.', 'май', 'июнь', 'июль', //
      'авг.', 'сент.', 'окт.', 'нояб.', 'дек.',
    ],
    const ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'],
    // Dates carry the full name of the month.
    (d, _) => '${d.day} ${_russianMonths[d.month - 1]}',
    (unit, n) {
      final (one, few, many) = _russianUnits[unit];
      final teens = n % 100 >= 11 && n % 100 <= 14;
      final word = teens
          ? many
          : switch (n % 10) { 1 => one, 2 || 3 || 4 => few, _ => many };
      return '$n $word';
    },
  );
}
