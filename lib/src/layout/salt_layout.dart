import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart';
import '../text/inline_markup.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const _ink = Color(0xFF000000);
const _clear = Color(0x00000000);
const _widget = Color(0xFFEEEEEE);
const _menu = Color(0xFFDDDDDD);
const _rule = Color(0xFFAAAAAA);
const _treeLine = Color(0xFF888888);
const _font = TextStyle(color: _ink, fontSize: 12);

/// Widgets take their width from the number of characters.
const _charWidth = 8.0;
const _margin = 5.0;

/// Wireframes (`@startsalt`).
class SaltLayout implements DiagramLayout {
  const SaltLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! SaltDiagram) {
      throw ArgumentError('SaltLayout expects SaltDiagram');
    }
    final background = diagram.decorations.skin.backgroundColor ??
        tryParseColor(
            diagram.style?.value('saltDiagram', '', 'backgroundcolor') ?? '');
    final box = _Builder(measurer).build(diagram.root);
    final pen = _Pen(background ?? const Color(0xFFFFFFFF));
    if (box.size != Size.zero) box.paint(pen, Offset.zero, box.size.width);
    for (final popup in pen.popups) {
      popup();
    }
    final inner = wrapWithDecorations(
      Scene(
        size: Size(math.max(box.size.width, pen.right), pen.bottom(box.size)),
        shapes: pen.shapes,
        background: background,
      ),
      diagram.decorations,
      measurer,
    );
    if (inner.size.isEmpty) return inner;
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
}

class _Pen {
  final Color background;
  final shapes = <SceneShape>[];

  /// Open lists and menus, which cover everything else.
  final popups = <void Function()>[];
  var right = 0.0;
  var _bottom = 0.0;

  _Pen(this.background);

  double bottom(Size size) => math.max(size.height, _bottom);

  void _cover(Rect r) {
    right = math.max(right, r.right);
    _bottom = math.max(_bottom, r.bottom);
  }

  void path(Path path,
          {Color fill = _clear,
          Color stroke = _ink,
          double width = 1,
          (double, double)? dash}) =>
      shapes.add(ScenePath(
          path: path,
          fill: fill,
          stroke: stroke,
          strokeWidth: width,
          dash: dash));

  void line(double x1, double y1, double x2, double y2,
          {Color color = _ink, double width = 1, (double, double)? dash}) =>
      path(
          Path()
            ..moveTo(x1, y1)
            ..lineTo(x2, y2),
          stroke: color,
          width: width,
          dash: dash);

  void rect(Rect r, {Color fill = _clear, Color stroke = _ink}) {
    _cover(r);
    path(Path()..addRect(r), fill: fill, stroke: stroke);
  }

  void triangle(Offset a, Offset b, Offset c) =>
      path(Path()..addPolygon([a, b, c], true), fill: _ink, stroke: _clear);

  void text(TextBlock block, Offset at) => block.paint(shapes, at);
}

/// Something with a size that can be drawn.
abstract class _Box {
  Size get size;

  /// Draws at [at]; [width] is the space up to the end of the cell.
  void paint(_Pen pen, Offset at, double width);
}

class _Simple extends _Box {
  @override
  final Size size;
  final void Function(_Pen pen, Offset at, double width) draw;
  _Simple(this.size, this.draw);

  @override
  void paint(_Pen pen, Offset at, double width) => draw(pen, at, width);
}

class _Builder {
  final TextMeasurer measurer;
  _Builder(this.measurer);

  TextBlock _text(String text) => TextBlock([(text, _font)], measurer);

  /// Width of a widget that holds [text].
  double _room(String text, TextBlock block) {
    // An icon counts as two characters.
    final plain =
        parseInlineMarkup(text.replaceAll(RegExp(r'<&[\w-]+>'), 'XX'), _font)
            .toPlainText();
    return math.max(plain.length * _charWidth, block.size.width);
  }

  _Box build(SaltCell cell) => switch (cell) {
        SaltGrid() => _grid(cell),
        SaltTree() => _tree(cell),
        SaltTabs() => cell.vertical ? _verticalTabs(cell) : _tabs(cell),
        SaltMenu() => _menuBar(cell),
        SaltLabel() => _label(cell),
        SaltButton() => _button(cell),
        SaltTextField() => _field(cell),
        SaltRadio() => _mark(cell.label, (pen, c) {
            void circle(double radius, Color fill) => pen.path(
                Path()..addOval(Rect.fromCircle(center: c, radius: radius)),
                fill: fill,
                width: 1.5);
            circle(5, _clear);
            if (cell.selected) circle(2, _ink);
          }),
        SaltCheckbox() => _mark(cell.label, (pen, c) {
            pen.path(
                Path()
                  ..addRect(Rect.fromCenter(center: c, width: 10, height: 10)),
                width: 1.5);
            if (!cell.checked) return;
            pen.path(
                Path()
                  ..addPolygon([
                    c + const Offset(-4, -1),
                    c + const Offset(-1, 2),
                    c + const Offset(6, -7),
                    c + const Offset(-1, 0),
                  ], true),
                fill: _ink,
                width: 1.5);
          }),
        SaltDropList() => _dropList(cell),
        SaltSeparator() => _Simple(const Size(10, 6), (pen, at, width) {
            void line(double y) =>
                pen.line(at.dx, at.dy + y, at.dx + width, at.dy + y,
                    color: _rule,
                    width: cell.style == '~' ? 1.5 : 1,
                    dash: cell.style == '.' ? (1, 2) : null);
            if (cell.style == '=') {
              line(2.5);
              line(4.5);
            } else {
              line(3.5);
            }
          }),
        SaltSprite() => _picture(cell),
        SaltSpan() => _Simple(Size.zero, (_, __, ___) {}),
      };

  _Box _label(SaltLabel cell) {
    // `____` is no line here.
    final text = cell.text.startsWith('__')
        ? TextBlock.plain(cell.text, _font, measurer)
        : _text(cell.text);
    return _Simple(text.size, (pen, at, _) => pen.text(text, at));
  }

  _Box _button(SaltButton cell) {
    final text = _text(cell.label.trim());
    final width = _room(cell.label, text) + 4;
    final height = text.size.height + 4;
    return _Simple(Size(width + 5, height + 5), (pen, at, _) {
      final r = (at + const Offset(2.5, 2.5)) & Size(width, height);
      pen.path(
          Path()
            ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(5))),
          fill: _widget,
          width: 2.5);
      pen.text(text, r.center - text.size.center(Offset.zero));
    });
  }

  _Box _field(SaltTextField cell) {
    final text = _text(cell.value.trimRight());
    final height = text.size.height;
    final width = _room(cell.value, text) + 3;
    return _Simple(Size(width + 3, height + 2), (pen, at, _) {
      final left = at.dx + 1, y = at.dy + height;
      pen.text(text, at.translate(3, 0));
      pen.line(left, y, left + width, y);
      pen.line(left, y - 3, left, y - 1);
      pen.line(left + width, y - 3, left + width, y - 1);
    });
  }

  _Box _mark(String label, void Function(_Pen pen, Offset center) draw) {
    final text = _text(label);
    return _Simple(Size(text.size.width + 20, text.size.height), (pen, at, _) {
      draw(pen, at.translate(7, text.size.height / 2));
      pen.text(text, at.translate(20, 0));
    });
  }

  _Box _dropList(SaltDropList cell) {
    final text = _text(cell.label);
    final width = _room(cell.label, text) + 15;
    final height = text.size.height + 3;
    return _Simple(Size(width + 1, height + 1), (pen, at, _) {
      final r = at & Size(width, height);
      pen.rect(r, fill: _widget);
      pen.text(text, at.translate(2, 2));
      pen.line(r.right - 11, r.top, r.right - 11, r.bottom);
      pen.triangle(Offset(r.right - 8, r.top + 6),
          Offset(r.right - 2, r.top + 6), Offset(r.right - 5, r.bottom - 5));
      if (cell.items.isNotEmpty) {
        _popup(pen, r.bottomLeft, cell.items, _widget, minWidth: width - 1);
      }
    });
  }

  void _popup(_Pen pen, Offset at, List<String> items, Color fill,
      {double minWidth = 0}) {
    final texts = [
      for (final item in items) item == '-' ? null : _text(item),
    ];
    final width =
        texts.fold(minWidth, (w, t) => math.max(w, t?.size.width ?? 0));
    final height = texts.fold(0.0, (h, t) => h + (t?.size.height ?? 5));
    pen.popups.add(() {
      pen.rect(at & Size(width, height), fill: fill);
      var y = at.dy;
      for (final text in texts) {
        if (text == null) {
          pen.line(at.dx, y + 2.5, at.dx + width, y + 2.5);
        } else {
          pen.text(text, Offset(at.dx, y));
        }
        y += text?.size.height ?? 5;
      }
    });
  }

  _Box _menuBar(SaltMenu cell) {
    final texts = [for (final item in cell.items) _text(item)];
    final width = texts.fold(0.0, (w, t) => w + t.size.width + 10);
    final height = texts.fold(0.0, (h, t) => math.max(h, t.size.height));
    return _Simple(Size(width, height), (pen, at, available) {
      pen.rect(at & Size(available, height + 1), fill: _menu);
      var x = at.dx;
      for (var i = 0; i < texts.length; i++) {
        pen.text(texts[i], Offset(x, at.dy));
        final items = cell.open[cell.items[i]];
        if (items != null) {
          _popup(pen, Offset(x, at.dy + height), items, _menu);
        }
        x += texts[i].size.width + 10;
      }
    });
  }

  _Box _tabs(SaltTabs cell) {
    final texts = [for (final label in cell.labels) _text(label)];
    final width = texts.fold(0.0, (w, t) => w + t.size.width + 15);
    final height = texts.fold(0.0, (h, t) => math.max(h, t.size.height));
    return _Simple(Size(width, height), (pen, at, _) {
      final outline = Path()..moveTo(at.dx, at.dy + height);
      var x = at.dx;
      for (final text in texts) {
        final end = x + text.size.width + 5;
        pen.text(text, Offset(x + 2, at.dy));
        outline
          ..lineTo(x, at.dy)
          ..lineTo(end, at.dy)
          ..lineTo(end, at.dy + height)
          ..lineTo(end + 10, at.dy + height);
        x = end + 10;
      }
      pen.path(outline);
    });
  }

  _Box _verticalTabs(SaltTabs cell) {
    final texts = [for (final label in cell.labels) _text(label)];
    final width = texts.fold(0.0, (w, t) => math.max(w, t.size.width));
    final height = texts.fold(0.0, (h, t) => h + t.size.height + 15);
    return _Simple(Size(width, height), (pen, at, _) {
      final right = at.dx + width;
      final outline = Path()..moveTo(right, at.dy);
      var y = at.dy;
      for (final text in texts) {
        final end = y + text.size.height + 5;
        pen.text(text, Offset(at.dx, y + 2));
        outline
          ..lineTo(at.dx, y)
          ..lineTo(at.dx, end)
          ..lineTo(right, end)
          ..lineTo(right, end + 10);
        y = end + 10;
      }
      pen.path(outline);
    });
  }

  _Box _picture(SaltSprite cell) {
    final width = cell.rows.fold(0, (w, row) => math.max(w, row.length));
    return _Simple(Size(width.toDouble(), cell.rows.length.toDouble()),
        (pen, at, _) {
      final pixels = Path();
      for (var y = 0; y < cell.rows.length; y++) {
        for (var x = 0; x < cell.rows[y].length; x++) {
          if (cell.rows[y][x] == '.' || cell.rows[y][x] == ' ') continue;
          pixels.addRect(Rect.fromLTWH(at.dx + x, at.dy + y, 1, 1));
        }
      }
      pen.path(pixels, fill: _ink, stroke: _clear);
    });
  }

  _Box _tree(SaltTree cell) {
    const indent = 10.0, gap = 10.0;
    final rows = [
      for (final row in cell.rows) [for (final c in row.cells) _text(c)]
    ];
    final widths = <double>[];
    final tops = <double>[0];
    for (var i = 0; i < rows.length; i++) {
      var height = 0.0;
      for (var c = 0; c < rows[i].length; c++) {
        final size = rows[i][c].size;
        final width = size.width + (c == 0 ? indent * cell.rows[i].depth : 0);
        if (c == widths.length) widths.add(0);
        widths[c] = math.max(widths[c], width);
        height = math.max(height, size.height);
      }
      tops.add(tops.last + height);
    }
    final starts = <double>[0];
    for (final width in widths) {
      starts.add(starts.last + width + gap);
    }
    final width = math.max(0.0, starts.last - gap);
    return _Simple(Size(width + 2, tops.last), (pen, at, _) {
      double middle(int i) => at.dy + (tops[i] + tops[i + 1]) / 2;
      for (var i = 0; i < rows.length; i++) {
        final depth = cell.rows[i].depth;
        for (var c = 0; c < rows[i].length; c++) {
          pen.text(rows[i][c],
              at + Offset(c == 0 ? indent * depth : starts[c], tops[i]));
        }
        // Children, up to the next row that is not below this one.
        final x = at.dx + indent * (depth - 1) + 4;
        final children = [
          for (var k = i + 1;
              k < rows.length && cell.rows[k].depth > depth;
              k++)
            if (cell.rows[k].depth == depth + 1) k
        ];
        if (children.isEmpty) continue;
        pen.path(Path()..addRect(Rect.fromLTWH(x - 1, middle(i) - 1, 2, 2)),
            stroke: _treeLine);
        pen.line(x, middle(i) + 2, x, middle(children.last), color: _treeLine);
        for (final k in children) {
          pen.line(x, middle(k), x + indent - 2, middle(k), color: _treeLine);
        }
      }
      final right = at.dx + width + 5;
      _lines(
        pen,
        cell.frame,
        [
          at.dx,
          for (var c = 1; c < widths.length; c++) at.dx + starts[c] - 5,
          right,
        ],
        [for (final top in tops) at.dy + top],
        color: _treeLine,
      );
    });
  }

  /// Lines of a table with columns between [xs] and rows between [ys].
  /// [isJoined] tells the cells that go on in the next column.
  void _lines(_Pen pen, SaltFrame frame, List<double> xs, List<double> ys,
      {Color color = _ink, bool Function(int row, int column)? isJoined}) {
    if (frame == SaltFrame.none || xs.length < 2) return;
    final path = Path();
    final vertical = frame == SaltFrame.vertical || frame == SaltFrame.all;
    final horizontal = frame == SaltFrame.horizontal || frame == SaltFrame.all;
    if (vertical || frame == SaltFrame.outer) {
      for (var c = 0; c < xs.length; c++) {
        final inner = c > 0 && c < xs.length - 1;
        if (inner && !vertical) continue;
        for (var row = 0; row + 1 < ys.length; row++) {
          if (inner && (isJoined?.call(row, c - 1) ?? false)) continue;
          path
            ..moveTo(xs[c], ys[row])
            ..lineTo(xs[c], ys[row + 1]);
        }
      }
    }
    if (horizontal || frame == SaltFrame.outer) {
      for (var row = 0; row < ys.length; row++) {
        if (!horizontal && row > 0 && row < ys.length - 1) continue;
        path
          ..moveTo(xs.first, ys[row])
          ..lineTo(xs.last, ys[row]);
      }
    }
    pen.path(path, stroke: color);
  }

  _Box _grid(SaltGrid cell) {
    final boxes = [
      for (final row in cell.rows) [for (final c in row) build(c)]
    ];
    bool joined(int row, int column) =>
        column + 1 < cell.rows[row].length &&
        cell.rows[row][column + 1] is SaltSpan;

    final columns = cell.rows.fold(0, (n, row) => math.max(n, row.length));
    final widths = List.filled(columns, 0.0);
    // Cells over several columns widen the last of them if necessary.
    for (final spanning in [false, true]) {
      for (var i = 0; i < boxes.length; i++) {
        for (var c = 0; c < boxes[i].length; c++) {
          if (cell.rows[i][c] is SaltSpan || joined(i, c) != spanning) continue;
          var last = c;
          var before = 0.0;
          while (joined(i, last)) {
            before += widths[last++];
          }
          widths[last] =
              math.max(widths[last], boxes[i][c].size.width + 2 - before);
        }
      }
    }
    final heights = [
      for (final row in boxes)
        row.fold(0.0, (h, b) => math.max(h, b.size.height)) + 2
    ];
    final title = cell.title == null ? null : _text(cell.title!);
    final top = title?.size.height ?? 0;
    final xs = <double>[0], ys = <double>[top];
    for (final width in widths) {
      xs.add(xs.last + width);
    }
    for (final height in heights) {
      ys.add(ys.last + height);
    }
    final size = Size(
      xs.last + (cell.verticalScroll ? 30 : 0),
      ys.last + top + (cell.horizontalScroll ? 30 : 0),
    );

    return _Simple(size, (pen, at, _) {
      for (var i = 0; i < boxes.length; i++) {
        for (var c = 0; c < boxes[i].length; c++) {
          var last = c;
          while (joined(i, last)) {
            last++;
          }
          boxes[i][c].paint(
              pen, at + Offset(xs[c] + 1, ys[i] + 1), xs[last + 1] - xs[c] - 1);
        }
      }
      if (columns == 0) return;
      _lines(
        pen,
        cell.frame,
        [for (final x in xs) at.dx + x],
        [at.dy + top / 2, for (final y in ys.skip(1)) at.dy + y],
        isJoined: joined,
      );
      if (title != null && title.size.width > 0) {
        final r = at.translate(6, 0) & title.size;
        pen.rect(r, fill: pen.background, stroke: pen.background);
        pen.text(title, r.topLeft);
      }
      final table = at & Size(xs.last, ys.last);
      if (cell.verticalScroll) _scrollBar(pen, table, true);
      if (cell.horizontalScroll) _scrollBar(pen, table, false);
    });
  }

  void _scrollBar(_Pen pen, Rect table, bool vertical) {
    final length = vertical ? table.height : table.width;
    // Along the bar and across it.
    Offset at(double along, double across) => vertical
        ? table.topRight + Offset(4 + across, along)
        : table.bottomLeft + Offset(along, 4 + across);
    pen.rect(Rect.fromPoints(at(0, 0), at(length, 15)));
    for (final x in [12.0, length - 12]) {
      final a = at(x, 0), b = at(x, 15);
      pen.line(a.dx, a.dy, b.dx, b.dy);
    }
    pen.triangle(at(4, 7), at(9, 10), at(9, 4));
    pen.triangle(at(length - 3, 7), at(length - 8, 10), at(length - 8, 4));
  }
}
