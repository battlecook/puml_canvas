import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart';
import '../text/style_block.dart';
import 'decoration_wrapper.dart';
import 'element_shapes.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const _ink = Color(0xFF181818);
const _clear = Color(0x00000000);
const _barHeight = 5.0;

/// Around the diagram and the servers of a group.
const _margin = 5.0;

/// Row of a network without servers of its own.
const _emptyRow = 50.0;

/// Room between bars and servers in a row, the bar included.
const _rowRoom = 70.0;

/// Networks as bars below each other. Every server is below its first
/// network, in a column where the lines to its other networks have room.
class NetworkLayout implements DiagramLayout {
  const NetworkLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! NetworkDiagram) {
      throw ArgumentError('NetworkLayout expects NetworkDiagram');
    }
    final inner = wrapWithDecorations(
        _Builder(diagram, measurer).build(), diagram.decorations, measurer);
    return Scene(
      size: Size((inner.size.width + 1).floorToDouble() + 1,
          (inner.size.height + 1).floorToDouble() + 1),
      shapes: inner.shapes,
      background: inner.background,
    );
  }
}

class _Server {
  final NetworkServer server;
  final TextBlock text;
  final Size size;

  /// Indexes of its networks, and its addresses there.
  final List<int> networks;
  final Map<int, TextBlock> addresses;
  _Group? group;
  var column = 0;
  var box = Rect.zero;

  _Server(this.server, this.text, this.size, this.networks, this.addresses);

  int get row => networks.first;

  /// Last row its box or a line of it runs through.
  int get lastRow => math.max(row, networks.last - 1);

  /// Width it needs in its column.
  double get width => addresses.values
      .fold(size.width + 30, (w, text) => math.max(w, text.size.width + 20));

  /// Height it needs in its row.
  double get height =>
      size.height +
      (addresses[row]?.size.height ?? 0) +
      (networks.length < 2 ? 0 : addresses[networks[1]]?.size.height ?? 0) +
      2 * (group?.label?.size.height ?? 0);
}

class _Group {
  final NetworkGroup group;
  final TextBlock? label;
  final List<_Server> members;

  _Group(this.group, this.label, this.members);
}

/// Cells taken in a grid of rows and columns.
class _Grid {
  final _taken = <(int, int)>{};

  /// First column where [width] columns are free in the given rows.
  int place(int from, int to, [int width = 1]) {
    var column = 0;
    bool free() {
      for (var r = from; r <= to; r++) {
        for (var c = column; c < column + width; c++) {
          if (_taken.contains((r, c))) return false;
        }
      }
      return true;
    }

    while (!free()) {
      column++;
    }
    for (var r = from; r <= to; r++) {
      for (var c = column; c < column + width; c++) {
        _taken.add((r, c));
      }
    }
    return column;
  }
}

class _Builder {
  final NetworkDiagram d;
  final TextMeasurer measurer;
  final _shapes = <SceneShape>[];

  _Builder(this.d, this.measurer);

  // --------------------------------------------------------------- styles

  String? _value(String selector, String property) =>
      d.style?.value('nwdiagDiagram', selector, property) ??
      d.style?.value('nwdiagDiagram', '', property) ??
      d.style?.value('root', '', property);

  double _shadow(String selector) =>
      parseShadow(_value(selector, 'Shadowing')) ?? 0;

  Color? _color(String selector, String property) =>
      switch (_value(selector, property)) {
        null => null,
        final raw when raw.toLowerCase() == 'transparent' => _clear,
        final raw => tryParseColor(raw),
      };

  TextStyle _font(String selector, double size) {
    final style = _value(selector, 'FontStyle')?.toLowerCase() ?? '';
    return TextStyle(
      color: _color(selector, 'FontColor') ?? const Color(0xFF000000),
      fontSize: double.tryParse(_value(selector, 'FontSize') ?? '') ??
          d.decorations.skin.defaultFontSize ??
          size,
      fontFamily: _value(selector, 'FontName'),
      fontWeight: style.contains('bold') ? FontWeight.bold : null,
      fontStyle: style.contains('italic') ? FontStyle.italic : null,
    );
  }

  late final _lineColor = _color('arrow', 'LineColor') ?? _ink;

  // ------------------------------------------------------------- contents

  TextBlock _text(String text, TextStyle font) =>
      TextBlock([(text.replaceAll(r'\n', '\n'), font)], measurer);

  /// A comma followed by a space separates lines.
  static String _split(String text) => text.replaceAll(RegExp(r', +'), '\n');

  static ElementKind _shapeOf(NetworkServer s) => switch (s.shape) {
        ElementKind.component || ElementKind.package => ElementKind.rectangle,
        _ => s.shape,
      };

  _Server _measure(NetworkServer s) {
    final kind = _shapeOf(s);
    final text = _text(s.description == null ? s.name : _split(s.description!),
        _font('server', 12));
    final networks = <int>[];
    final addresses = <int, TextBlock>{};
    for (final (i, network) in d.networks.indexed) {
      for (final node in network.nodes) {
        if (node.name != s.name) continue;
        networks.add(i);
        final address = node.address;
        if (address != null && address.isNotEmpty) {
          addresses[i] = _text(_split(address), _font('arrow', 11));
        }
      }
    }
    return _Server(s, text, _sizeOf(kind, text.size), networks, addresses);
  }

  static Size _sizeOf(ElementKind kind, Size text) {
    if (isIcon(kind)) {
      final icon = iconSize(kind, '');
      return Size(math.max(icon.width, text.width),
          icon.height + _iconGap(kind) + text.height);
    }
    if (kind == ElementKind.usecase) {
      // Smallest ellipse of the text's proportions around the text.
      final ratio = (text.height / math.max(text.width, 1)).clamp(0.2, 0.8);
      final w = text.width / 2, h = text.height / 2 / ratio;
      final rx = math.sqrt(w * w + h * h);
      return Size(rx * 2 + 6, rx * ratio * 2 + 6);
    }
    return _insets(kind).inflateSize(text);
  }

  static double _iconGap(ElementKind kind) => kind == ElementKind.actor ? 0 : 6;

  static EdgeInsets _insets(ElementKind kind) =>
      kind == ElementKind.label ? const EdgeInsets.all(10) : labelInsets(kind);

  // --------------------------------------------------------------- layout

  Scene build() {
    final servers = [
      for (final s in d.servers) _measure(s),
      for (final name in {
        for (final n in d.networks)
          for (final node in n.nodes) node.name
      })
        if (!d.servers.any((s) => s.name == name))
          _measure(NetworkServer(name: name)),
    ]..removeWhere((s) => s.networks.isEmpty);
    final groups = [
      for (final g in d.groups)
        _Group(
          g,
          g.description == null
              ? null
              : _text(g.description!, _font('group', 12)),
          [
            for (final s in servers)
              if (s.group == null && g.members.contains(s.server.name)) s
          ],
        )
    ]..removeWhere((g) => g.members.isEmpty);
    for (final g in groups) {
      for (final s in g.members) {
        s.group ??= g;
      }
    }
    _placeInColumns(servers, groups);

    // Rows.
    final rows = List.filled(d.networks.length, _emptyRow);
    for (final s in servers) {
      rows[s.row] = math.max(rows[s.row], _rowRoom + s.height);
    }

    // Titles of the networks; the first one tells where bars are in a row.
    final font = _font('network', 12);
    final titles = [
      for (final n in d.networks)
        [
          for (final line in [
            if (n.visible) ...[
              n.description ?? n.name,
              if (n.address != null) n.address!
            ],
          ])
            ...line.replaceAll(r'\n', '\n').split('\n')
        ]..removeWhere((line) => line.isEmpty && n.address != null)
    ];
    final sizes = [
      for (final title in titles)
        [
          for (final line in title.isEmpty ? [' '] : title)
            measurer.measure(line.isEmpty ? ' ' : line, font)
        ]
    ];
    double heightOf(List<Size> title) =>
        title.fold(0, (h, line) => h + line.height);
    final titleWidth =
        sizes.expand((s) => s).fold(0.0, (w, line) => math.max(w, line.width));
    final toBar = sizes.isEmpty
        ? 0.0
        : math.max(0.0, (heightOf(sizes.first) - _barHeight) / 2);

    final bars = <double>[];
    var y = _margin;
    for (final (i, height) in rows.indexed) {
      bars.add(y + toBar);
      var top = y;
      for (final (k, line) in titles[i].indexed) {
        final size = sizes[i][k];
        _shapes.add(SceneText(
          offset: Offset(_margin + titleWidth - size.width, top),
          text: line,
          textStyle: font,
        ));
        top += size.height;
      }
      y += height;
    }

    // Columns.
    final left = d.networks.isEmpty ? _margin : titleWidth + 2 * _margin;
    final widths =
        List.filled(servers.fold(0, (n, s) => math.max(n, s.column + 1)), 0.0);
    for (final s in servers) {
      widths[s.column] = math.max(widths[s.column], s.width);
    }
    final columns = [left];
    for (final width in widths) {
      columns.add(columns.last + width);
    }
    for (final s in servers) {
      s.box = Rect.fromCenter(
        center: Offset(
          (columns[s.column] + columns[s.column + 1]) / 2,
          bars[s.row] + rows[s.row] / 2,
        ),
        width: s.size.width,
        height: s.size.height,
      );
    }

    var right = columns.last;
    final spans = [
      for (final (i, n) in d.networks.indexed)
        n.visible ? _spanOf(i, servers, columns) : null
    ];
    for (final span in spans.nonNulls) {
      right = math.max(right, span.$2);
    }
    right += _margin;
    for (final g in groups) {
      right = math.max(right, _drawGroup(g));
    }
    for (final (i, span) in spans.indexed) {
      if (span == null) continue;
      _shapes.add(ScenePath(
        path: Path()
          ..addRect(
              Rect.fromLTRB(span.$1, bars[i], span.$2, bars[i] + _barHeight)),
        shadow: _shadow('network'),
        fill: d.networks[i].color ??
            _color('network', 'BackgroundColor') ??
            const Color(0xFFE2E2F0),
        stroke: _color('network', 'LineColor') ?? _ink,
      ));
    }
    for (final s in servers) {
      right = math.max(right, _drawLines(s, bars, spans, rows));
    }
    _drawPeers(servers, bars);
    for (final s in servers) {
      _drawServer(s);
    }
    return Scene(
      size: Size(right, y + toBar + _margin),
      shapes: _shapes,
      background: d.style?.color('document', '', 'BackgroundColor') ??
          d.style?.color('nwdiagDiagram', '', 'BackgroundColor') ??
          d.style?.color('root', '', 'BackgroundColor') ??
          const Color(0xFFFFFFFF),
    );
  }

  /// Servers without a group come first, then every group as one block.
  void _placeInColumns(List<_Server> servers, List<_Group> groups) {
    final grid = _Grid();
    for (final s in servers) {
      if (s.group == null) s.column = grid.place(s.row, s.lastRow);
    }
    for (final g in groups) {
      final block = _Grid();
      for (final s in g.members) {
        s.column = block.place(s.row, s.lastRow);
      }
      final column = grid.place(
        g.members.map((s) => s.row).reduce(math.min),
        g.members.map((s) => s.lastRow).reduce(math.max),
        g.members.map((s) => s.column).reduce(math.max) + 1,
      );
      for (final s in g.members) {
        s.column += column;
      }
    }
  }

  (double, double) _spanOf(int i, List<_Server> servers, List<double> columns) {
    final own = [
      for (final s in servers)
        if (s.networks.contains(i)) s.column
    ];
    var from = columns.first, to = columns.first;
    if (d.networks[i].fullWidth) {
      to = columns.last;
    } else if (own.isNotEmpty) {
      from = columns[own.reduce(math.min)];
      to = columns[own.reduce(math.max) + 1];
    }
    return (from, math.max(to, from + 70));
  }

  // -------------------------------------------------------------- drawing

  double _drawGroup(_Group g) {
    final box = g.members
        .map((s) => s.box)
        .reduce((a, b) => a.expandToInclude(b))
        .inflate(_margin);
    final label = g.label;
    final r = Rect.fromLTRB(
        box.left, box.top - (label?.size.height ?? 0), box.right, box.bottom);
    _shapes.add(ScenePath(
      path: Path()..addRect(r),
      shadow: _shadow('group'),
      fill: g.group.color ??
          _color('group', 'BackgroundColor') ??
          const Color(0xFFE7E7E7),
      stroke: _color('group', 'LineColor') ?? const Color(0xFFE7E7E7),
    ));
    if (label == null) return r.right;
    label.paint(_shapes, r.topLeft.translate(_margin, 0));
    return math.max(r.right, r.left + _margin + label.size.width);
  }

  /// Lines side by side are apart, also from those of the row before.
  double _shift(int network) => !d.networks[network].visible
      ? 0
      : network.isEven
          ? -2
          : 2;

  /// Where the line of [s] down to its network [i] starts.
  double _downAt(_Server s, int i) {
    final down = s.networks.skip(1).toList();
    return s.box.center.dx +
        (down.indexOf(i) - (down.length - 1) / 2) * 9 +
        _shift(i);
  }

  /// Draws the lines of [s] to its networks and returns their right end.
  double _drawLines(_Server s, List<double> bars, List<(double, double)?> spans,
      List<double> rows) {
    var right = 0.0;
    void address(int network, Offset center, {bool before = false}) {
      final text = s.addresses[network];
      if (text == null) return;
      final at = before
          ? center - Offset(text.size.width, text.size.height / 2)
          : center - text.size.center(Offset.zero);
      text.paint(_shapes, at);
      right = math.max(right, at.dx + text.size.width);
    }

    final linked = d.networks[s.row].visible ||
        d.peers.any((p) => p.network == s.row && p.to == s.server.name);
    if (linked) {
      final x = s.box.center.dx - _shift(s.row);
      if (d.networks[s.row].visible) {
        _line(Path()
          ..moveTo(x, bars[s.row] + _barHeight)
          ..lineTo(x, s.box.top));
      }
      address(s.row, Offset(x, (bars[s.row] + s.box.top) / 2));
    }

    final down = s.networks.skip(1).toList();
    // From the server to the next bar.
    final gap = bars[s.row] + rows[s.row] - s.box.bottom;
    for (final (k, i) in down.indexed) {
      final x = _downAt(s, i);
      if (d.networks[i].visible) {
        final path = Path()..moveTo(x, s.box.bottom);
        for (var n = s.row + 1; n < i; n++) {
          final span = spans[n];
          if (span == null || d.networks[n].nodes.isEmpty) continue;
          if (x < span.$1 || x > span.$2) continue;
          // A hop over the bar.
          path
            ..lineTo(x, bars[n] - 3)
            ..arcToPoint(Offset(x, bars[n] + _barHeight + 4),
                radius: const Radius.circular(6));
        }
        _line(path..lineTo(x, bars[i]));
      }
      if (d.networks[i].visible || s.addresses[i] != null) {
        address(i, Offset(x, bars[i] - gap / 2),
            before: k == 0 && down.length > 1);
      }
    }
    return right;
  }

  void _drawPeers(List<_Server> servers, List<double> bars) {
    final byName = {for (final s in servers) s.server.name: s};
    for (final p in d.peers) {
      final from = byName[p.from], to = byName[p.to];
      if (from == null || to == null || from == to) continue;
      final y = bars[p.network];
      final path = Path();
      for (final (k, s) in [from, to].indexed) {
        final above = s.row < p.network;
        final x = above ? _downAt(s, p.network) : s.box.center.dx;
        final end = Offset(x, above ? s.box.bottom : s.box.top);
        if (k == 0) {
          path
            ..moveTo(end.dx, end.dy)
            ..lineTo(x, y);
        } else {
          path
            ..lineTo(x, y)
            ..lineTo(end.dx, end.dy);
        }
      }
      _line(path);
    }
  }

  void _line(Path path) =>
      _shapes.add(ScenePath(path: path, stroke: _lineColor));

  void _drawServer(_Server s) {
    final kind = _shapeOf(s.server);
    final r = s.box, text = s.text;
    final ink = ShapeInk(
      s.server.color ??
          _color('server', 'BackgroundColor') ??
          const Color(0xFFF1F1F1),
      _color('server', 'LineColor') ?? _ink,
      double.tryParse(_value('server', 'LineThickness') ?? '') ?? 0.5,
      null,
      _shadow('server'),
    );
    void paint(ElementOutline o, {bool filledDetails = false}) {
      _shapes.add(ScenePath(
          path: o.outline,
          shadow: ink.shadow,
          fill: ink.fill,
          stroke: ink.stroke,
          strokeWidth: ink.strokeWidth));
      if (o.details == null) return;
      _shapes.add(ScenePath(
          path: o.details!,
          fill: filledDetails ? ink.stroke : _clear,
          stroke: ink.stroke,
          strokeWidth: ink.strokeWidth));
    }

    if (isIcon(kind)) {
      final icon = iconSize(kind, '');
      paint(
          iconOutline(
              kind,
              Rect.fromLTWH(
                  r.center.dx - icon.width / 2, r.top, icon.width, icon.height),
              ''),
          filledDetails: kind == ElementKind.control);
      text.paint(
          _shapes,
          Offset(
              r.center.dx - text.size.width / 2, r.bottom - text.size.height));
      return;
    }
    if (kind != ElementKind.label) {
      final corner =
          double.tryParse(_value('server', 'RoundCorner') ?? '') ?? 0;
      paint(elementOutline(kind, r, radius: corner / 2));
    }
    text.paint(
      _shapes,
      kind == ElementKind.usecase
          ? r.center - text.size.center(Offset.zero)
          : r.topLeft + _insets(kind).topLeft,
      span: (r.left, r.right),
      ink: ink.stroke,
    );
  }
}
