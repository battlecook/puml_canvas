import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/style_block.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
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
  static const _milestoneRadius = 5.0;

  static const _gridColor = Color(0xFFC0C0C0);
  static const _closedText = Color(0xFF989898);

  final GanttDiagram d;
  final TextMeasurer measurer;
  final StyleSheet style;
  final _Words words;
  final shapes = <SceneShape>[];

  late final double dayWidth = _dayWidths[d.scale]! * d.zoom;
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

  double _dayX(DateTime day) => left + _days(first, day) * dayWidth;
  double _startX(GanttItem item) => _dayX(_firstDay(item));
  double _endX(GanttItem item) =>
      _dayX(_firstDay(item)) + _span(item) * dayWidth;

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
          {double width = 1, bool dashed = false, ArrowHead? head}) =>
      shapes.add(SceneLine(
        from: from,
        to: to,
        head: head,
        stroke: color,
        strokeWidth: width,
        dashed: dashed,
      ));

  Scene build() {
    _computeRange();
    left = _tableWidths().fold(0.0, (a, b) => a + b);

    final headerHeight = _headerHeight();
    final rows = <GanttItem, _Row>{};
    final notes = <(Rect, String)>[];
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
          width: 2, dashed: true);
    }
    for (final link in d.links) {
      _drawLink(link, rows);
    }
    for (final (rect, text) in notes) {
      _drawNote(rect, text);
    }
    var maxX = right;
    for (final item in d.items) {
      if (item is! GanttSection && !_isPrinted(item)) continue;
      maxX = math.max(maxX, _drawItem(item, rows[item]!));
    }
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
      if (a.isBefore(from)) from = a;
      if (b.isAfter(to)) to = b;
    }

    for (final item in d.items) {
      if (item is! GanttSection) include(_firstDay(item), _lastDay(item));
    }
    for (final range in [...d.coloredDays, ...d.namedDays]) {
      include(from, range.to);
    }
    first = d.printFrom ?? from;
    last = d.printTo ?? to;
    dayCount = math.max(1, _days(first, last) + 1);
  }

  bool _isPrinted(GanttItem item) =>
      !_lastDay(item).isBefore(first) && !_firstDay(item).isAfter(last);

  // --- Table -------------------------------------------------------------

  TextStyle get _tableStyle =>
      TextStyle(color: timelineStyle.color, fontSize: 10);

  List<String> _tableCells(GanttItem item) {
    final span = _span(item);
    if (d.hasCalendar) {
      return [
        words.shortDate(_firstDay(item)),
        words.shortDate(_lastDay(item)),
        words.days(span),
      ];
    }
    final start = _days(d.projectStart, _firstDay(item)) + 1;
    return ['Day $start', 'Day ${start + span - 1}', words.days(span)];
  }

  List<double> _tableWidths() {
    final widths = [
      for (final h in words.columns) measurer.measure(h, _tableStyle).width,
    ];
    for (final item in d.items) {
      if (item is GanttSection) continue;
      final cells = _tableCells(item);
      for (var i = 0; i < 3; i++) {
        widths[i] = math.max(
            widths[i], measurer.measure(cells[i], _tableStyle).width);
      }
    }
    return [for (final w in widths) w + _cellPadding * 2];
  }

  void _drawTable(
      double headerHeight, double bottom, Map<GanttItem, _Row> rows) {
    final widths = _tableWidths();
    final width = widths.fold(0.0, (a, b) => a + b);
    for (final y in [0.0, headerHeight, bottom]) {
      _line(Offset(0, y), Offset(width, y), _gridColor);
    }
    var x = 0.0;
    for (var i = 0; i < 3; i++) {
      _line(Offset(x, 0), Offset(x, bottom), _gridColor);
      final h = measurer.measure(words.columns[i], _tableStyle).height;
      _text(words.columns[i], _tableStyle, x + _cellPadding,
          (headerHeight - h) / 2);
      for (final item in d.items) {
        if (item is GanttSection) continue;
        final cell = _tableCells(item)[i];
        _text(cell, _tableStyle, x + _cellPadding,
            rows[item]!.center - measurer.measure(cell, _tableStyle).height / 2);
      }
      x += widths[i];
    }
    _line(Offset(x, 0), Offset(x, bottom), _gridColor);
  }

  // --- Rows --------------------------------------------------------------

  double _rowHeight(GanttItem item) {
    final style = item is GanttMilestone ? milestoneStyle : taskStyle;
    return measurer.measure('X', style).height + _rowMargin * 2;
  }

  static const _notePadding = 6.0;

  Size _noteSize(String note) {
    var width = 0.0;
    var height = 0.0;
    for (final line in note.split('\n')) {
      final s = measurer.measure(line.isEmpty ? ' ' : line, noteStyle);
      width = math.max(width, s.width);
      height += s.height;
    }
    return Size(width + _notePadding * 2 + 9, height + 10);
  }

  /// Stacks rows from [top] and returns the bottom of the last one. A row is
  /// pushed below a note only when it would otherwise overlap it.
  double _placeRows(double top, Map<GanttItem, _Row> rows,
      List<(Rect, String)> notes) {
    var y = top;
    var bottom = top;
    for (final item in d.items) {
      if (item is GanttSection) {
        for (final (rect, _) in notes) {
          y = math.max(y, rect.bottom);
        }
        final margin = style.number('ganttDiagram', 'separator', 'Margin') ?? 5;
        final padding =
            style.number('ganttDiagram', 'separator', 'Padding') ?? 5;
        final height = measurer.measure('X', separatorStyle).height +
            (margin + padding) * 2;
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
          final area = Rect.fromLTRB(
              _startX(item), y, math.max(_endX(item), _startX(item)), y + height);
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
        final rect =
            Offset(_startX(item), row.top + row.height) & _noteSize(note);
        notes.add((rect, note));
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
      _text(
          range.name!,
          timelineStyle.copyWith(fontSize: 12),
          math.max(left, _dayX(range.from)),
          top - _nameRow);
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
  void _centered(List<String> options, TextStyle style, double x1, double x2,
      double y, {bool force = true}) {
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
          if (x2 - x1 < 7 * dayWidth - 0.1) continue;
          _centered([_weekLabel(day)], timelineStyle, x1, x2, _bandRow - 1);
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
    for (final (day, x1, x2)
        in _groups((day) => day.year * 100 + day.month)) {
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
      _centered(['${d.hasCalendar ? day.day : index}'], style, x,
          x + dayWidth, numberY);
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
              for (final (day, x1, x2) in _groups(
                  (day) => day.year * 10 + (day.month - 1) ~/ 3))
                (['Q${(day.month - 1) ~/ 3 + 1}'], x1, x2, true),
            ];

  /// Draws one row of labelled cells (label options, x1, x2, minor?).
  void _drawBands(List<(List<String>, double, double, bool)> bands,
      double top, double bottom, double? bodyTop, double? bodyBottom) {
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
    final line = _color('separator', 'LineColor') ?? _ink;
    final background = _color('separator', 'BackgroundColor');
    final size = measurer.measure(section.title, separatorStyle);
    if (background != null) {
      _fill(Rect.fromLTRB(left, row.top + 5, right, row.top + row.height - 5),
          background);
    }
    final textLeft = left + 10;
    if (section.title.isEmpty) {
      _line(Offset(left, row.center), Offset(right - 1, row.center), line);
      return right;
    }
    _line(Offset(left, row.center), Offset(textLeft - 5, row.center), line);
    _line(Offset(textLeft + size.width + 5, row.center),
        Offset(right - 1, row.center), line);
    _text(section.title, separatorStyle, textLeft,
        row.center - size.height / 2);
    return textLeft + size.width;
  }

  double _drawMilestone(GanttMilestone m, _Row row) {
    final fontSize = milestoneStyle.fontSize ?? 11;
    final radius = _milestoneRadius * math.max(1, fontSize / 11);
    final center = Offset((_startX(m) + _endX(m)) / 2, row.center);
    shapes.add(SceneDiamond(
      rect: Rect.fromCircle(center: center, radius: radius),
      textStyle: milestoneStyle,
      fill: m.deleted
          ? const Color(0xFFFFFFFF)
          : m.color ?? _color('milestone', 'BackGroundColor') ?? _black,
      stroke: m.borderColor ?? _color('milestone', 'LineColor') ?? _black,
    ));
    return _drawLabel(
        m.name, milestoneStyle, m.url, center.dx + radius + 3, row);
  }

  double _drawLabel(
      String text, TextStyle style, String? url, double x, _Row row) {
    if (url != null) {
      style = style.copyWith(
        color: const Color(0xFF0000FF),
        decoration: TextDecoration.underline,
      );
    }
    final size = measurer.measure(text, style);
    _text(text, style, x, row.center - size.height / 2);
    return x + size.width;
  }

  double _drawTask(GanttTask t, _Row row) {
    final x1 = math.max(left, _startX(t)) + _rowMargin;
    final x2 = math.min(right, _endX(t)) - _rowMargin;
    final box = Rect.fromLTRB(x1, row.top + _rowMargin,
        math.max(x1 + 1, x2), row.top + row.height - _rowMargin);
    final fill = t.deleted
        ? const Color(0xFFFFFFFF)
        : t.color ?? _color('task', 'BackGroundColor') ??
            const Color(0xFFE2E2F0);
    final stroke = t.borderColor ??
        (t.color != null && !t.deleted ? t.color : null) ??
        _color('task', 'LineColor') ??
        _ink;

    final segments = _workedSegments(t, box);
    if (segments.length <= 1) {
      final done = t.completion;
      if (done != null && !t.deleted) {
        final split = box.left + box.width * done / 100;
        _fill(Rect.fromLTRB(box.left, box.top, split, box.bottom), fill);
        _fill(
            Rect.fromLTRB(split, box.top, box.right, box.bottom),
            _color('undone', 'BackGroundColor') ??
                _color('task.unstarted', 'BackGroundColor') ??
                const Color(0xFFFFFFFF));
      }
      shapes.add(SceneBox(
        rect: box,
        textStyle: taskStyle,
        fill: done != null && !t.deleted ? _transparent : fill,
        stroke: stroke,
      ));
    } else {
      _drawSplitBar(box, segments, fill, stroke);
    }

    final resources = d.showResourceNames ? t.resources : null;
    final label = [t.name, if (resources != null) resources].join(' ');
    final width = measurer.measure(label, taskStyle).width;
    final inside = width + _rowMargin * 2 <= box.width;
    final x = inside ? box.left + 4 : box.right + _rowMargin * 2;
    return math.max(
        box.right, _drawLabel(label, taskStyle, t.url, x, row));
  }

  /// Horizontal stretches of [box] on which the task is being worked on.
  List<(double, double)> _workedSegments(GanttTask t, Rect box) {
    final out = <(double, double)>[];
    var open = false;
    for (var i = 0; i < _span(t); i++) {
      final day = _addDays(t.start, i);
      final x = _dayX(day);
      if (d.calendar.isClosed(day) || t.pauses.contains(day)) {
        open = false;
        continue;
      }
      final from = math.max(box.left, x);
      final to = math.min(box.right, x + dayWidth);
      if (to <= from) continue;
      if (open) {
        out.last = (out.last.$1, to);
      } else {
        out.add((from, to));
        open = true;
      }
    }
    return out;
  }

  void _drawSplitBar(Rect box, List<(double, double)> segments, Color fill,
      Color stroke) {
    void edges(double x1, double x2, {bool dashed = false}) {
      for (final y in [box.top, box.bottom]) {
        _line(Offset(x1, y), Offset(x2, y), stroke, dashed: dashed);
      }
    }

    for (final (i, (x1, x2)) in segments.indexed) {
      _fill(Rect.fromLTRB(x1, box.top, x2, box.bottom), fill);
      edges(x1, x2);
      if (i > 0) edges(segments[i - 1].$2 + 3, x1 - 3, dashed: true);
    }
    for (final x in [box.left, box.right]) {
      _line(Offset(x, box.top), Offset(x, box.bottom), stroke);
    }
  }

  void _drawNote(Rect rect, String text) {
    shapes.add(SceneNote(
      rect: rect,
      text: '',
      textStyle: noteStyle,
      fill: _color('note', 'BackGroundColor') ?? const Color(0xFFFEFFDD),
      stroke: _color('note', 'LineColor') ?? _ink,
      strokeWidth: 0.5,
      foldSize: 10,
    ));
    _text(text, noteStyle, rect.left + _notePadding, rect.top + 5);
  }

  // --- Links -------------------------------------------------------------

  void _drawLink(GanttLink link, Map<GanttItem, _Row> rows) {
    if (!_isPrinted(link.from) || !_isPrinted(link.to)) return;
    final source = rows[link.from]!;
    final target = rows[link.to]!;
    final color = link.color ?? _color('arrow', 'LineColor') ?? _ink;
    final dashed = link.style == GanttLinkStyle.dashed ||
        link.style == GanttLinkStyle.dotted ||
        style.value('ganttDiagram', 'arrow', 'LineStyle') != null;
    final width = link.style == GanttLinkStyle.bold ? 2.0 : 1.5;

    final targetX = link.toEnd ? _endX(link.to) : _startX(link.to);
    final sourceX = link.fromEnd ? _endX(link.from) : _startX(link.from);
    final targetY = target.center;
    final List<Offset> points;
    if (identical(source, target)) {
      points = [Offset(sourceX, targetY), Offset(targetX, targetY)];
    } else {
      final below = targetY > source.center;
      final edgeY = below ? source.top + source.height - _rowMargin
          : source.top + _rowMargin;
      final sourceOutward = link.fromEnd ? 8.0 : -8.0;
      final targetOutward = link.toEnd ? 8.0 : -8.0;
      // Leave through the bar's edge when the target lies beyond it,
      // otherwise loop around its side.
      final leavesVertically = link.fromEnd
          ? !link.toEnd && targetX >= sourceX - 0.1
          : link.toEnd && targetX <= sourceX + 0.1;
      if (leavesVertically) {
        final x = sourceX - sourceOutward;
        points = [Offset(x, edgeY), Offset(x, targetY), Offset(targetX, targetY)];
      } else {
        final outer = link.toEnd
            ? math.max(targetX, sourceX) + targetOutward
            : math.min(targetX, sourceX) + targetOutward;
        points = [
          Offset(sourceX - sourceOutward / 4, source.center),
          Offset(outer, source.center),
          Offset(outer, targetY),
          Offset(targetX, targetY),
        ];
      }
    }
    for (var i = 1; i < points.length; i++) {
      final isLast = i == points.length - 1;
      _line(points[i - 1], points[i], color,
          width: width,
          dashed: dashed,
          head: isLast ? ArrowHead.filled : null);
    }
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
            load > 100
                ? value.copyWith(color: const Color(0xFFFF0000))
                : value,
            x1,
            x2,
            top + 16);
      }
      top += _resourceHeight;
    }
  }
}

DateTime _firstDay(GanttItem item) => switch (item) {
      GanttTask(:final start) => start,
      GanttMilestone(:final date) => date,
      GanttSection() => throw ArgumentError('sections have no date'),
    };

int _span(GanttItem item) =>
    item is GanttTask ? math.max(1, item.duration.inDays) : 1;

DateTime _lastDay(GanttItem item) =>
    _addDays(_firstDay(item), _span(item) - 1);

/// Calendar arithmetic that ignores daylight-saving shifts.
DateTime _addDays(DateTime day, int n) =>
    DateTime(day.year, day.month, day.day + n);

int _days(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

/// Calendar vocabulary of the languages gantt diagrams support.
class _Words {
  final List<String> columns;
  final List<String> _months;
  final List<String>? _shortMonths;
  final List<String> _weekdays; // Monday first
  final String Function(DateTime, String shortMonth) _shortDate;
  final String Function(int) days;

  const _Words(this.columns, this._months, this._shortMonths, this._weekdays,
      this._shortDate, this.days);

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
    (n) => n == 1 ? '1 day' : '$n days',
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
    (n) => n == 1 ? '1 Tag' : '$n Tage',
  );

  static final _japanese = _Words(
    const ['開始', '終了', '期間'],
    [for (var m = 1; m <= 12; m++) '$m月'],
    [for (var m = 1; m <= 12; m++) '$m月'],
    const ['月', '火', '水', '木', '金', '土', '日'],
    (d, month) => '${d.month}月/${d.day}日',
    (n) => '$n日',
  );

  static final _korean = _Words(
    const ['시작', '끝', '기간'],
    [for (var m = 1; m <= 12; m++) '$m월'],
    [for (var m = 1; m <= 12; m++) '$m월'],
    const ['월', '화', '수', '목', '금', '토', '일'],
    (d, month) => '${d.month}월 ${d.day}일',
    (n) => '$n일',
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
    (n) => '$n天',
  );
}
