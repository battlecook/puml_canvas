import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'colors.dart';

/// A shape of an [SvgPicture], or a text when [text] is set.
class SvgShape {
  final Path path;

  /// Null where the picture names no colour: the ink of the text around it.
  final Color? fill;
  final Color? stroke;
  final bool filled;
  final double strokeWidth;
  final String? text;

  /// Start of the base line of [text].
  final Offset at;
  final double fontSize;
  final double anchor;

  const SvgShape({
    required this.path,
    this.fill,
    this.stroke,
    this.filled = true,
    this.strokeWidth = 1,
    this.text,
    this.at = Offset.zero,
    this.fontSize = 12,
    this.anchor = 0,
  });
}

/// The simple part of SVG: paths, basic shapes, texts, groups, transforms,
/// plain colours and linear gradients of two.
class SvgPicture {
  final Size size;
  final List<SvgShape> shapes;

  const SvgPicture(this.size, this.shapes);

  /// Reads `<svg ...>...</svg>`; null when it has no size.
  static SvgPicture? parse(String source) => _SvgReader(source).read();
}

typedef _Look = ({
  Map<String, String> style,
  Float64List matrix,
});

class _SvgReader {
  final String source;
  final _gradients = <String, List<Color>>{};
  final _shapes = <SvgShape>[];

  _SvgReader(String source)
      : source = source.replaceAll(
            RegExp(r'<!--.*?-->|<\?.*?\?>', dotAll: true), '');

  static final _tag = RegExp(
      r'''<(/?)([A-Za-z][\w:-]*)((?:[^<>"']|"[^"]*"|'[^']*')*)>''',
      dotAll: true);
  static final _attribute =
      RegExp(r'''([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''', dotAll: true);
  static final _number = RegExp(r'[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?');
  static const _hidden = {
    'defs', 'clippath', 'mask', 'symbol', 'title', 'desc', 'style', 'marker', //
    'pattern', 'metadata',
  };
  static const _inherited = {
    'fill', 'stroke', 'stroke-width', 'fill-opacity', 'stroke-opacity', //
    'fill-rule', 'font-size', 'text-anchor', 'color', 'display', 'visibility',
  };

  static List<double> _numbers(String? text) => [
        for (final m in _number.allMatches(text ?? ''))
          double.tryParse(m[0]!) ?? 0
      ];

  static double? _length(String? text) => _numbers(text).firstOrNull;

  SvgPicture? read() {
    Size? size;
    final stack = <(String, _Look)>[];
    var look = (
      style: <String, String>{},
      matrix: Float64List.fromList(
          [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
    );
    var hidden = 0;
    String? gradient;
    for (final m in _tag.allMatches(source)) {
      final name = m[2]!.toLowerCase();
      if (m[1] == '/') {
        final at = stack.lastIndexWhere((e) => e.$1 == name);
        if (at < 0) continue;
        for (final (closed, _) in stack.skip(at)) {
          if (_hidden.contains(closed)) hidden--;
        }
        look = stack[at].$2;
        stack.length = at;
        if (name == 'lineargradient') gradient = null;
        continue;
      }
      final attributes = {
        for (final a in _attribute.allMatches(m[3]!))
          a[1]!.toLowerCase(): a[2] ?? a[3]!
      };
      for (final rule in (attributes['style'] ?? '').split(';')) {
        final colon = rule.indexOf(':');
        if (colon < 0) continue;
        attributes[rule.substring(0, colon).trim().toLowerCase()] =
            rule.substring(colon + 1).trim();
      }
      if (name == 'svg' && size == null) {
        final box = _numbers(attributes['viewbox']);
        final width = box.length == 4 ? box[2] : _length(attributes['width']);
        final height = box.length == 4 ? box[3] : _length(attributes['height']);
        if (width == null || height == null || width <= 0 || height <= 0) {
          return null;
        }
        size = Size(width.clamp(1, 5000), height.clamp(1, 5000));
      }
      if (name == 'lineargradient') {
        gradient = attributes['id'];
      } else if (name == 'stop' && gradient != null) {
        final color = tryParseColor(attributes['stop-color'] ?? 'black');
        if (color != null) (_gradients[gradient] ??= []).add(color);
      }
      final before = look;
      look = (
        style: {
          ...look.style,
          for (final e in attributes.entries)
            if (_inherited.contains(e.key)) e.key: e.value,
        },
        matrix: _transformed(look.matrix, attributes['transform']),
      );
      if (hidden == 0 && size != null) {
        _draw(name, attributes, look, m.end);
      }
      if (m[3]!.trimRight().endsWith('/')) {
        look = before;
        continue;
      }
      stack.add((name, before));
      if (_hidden.contains(name)) hidden++;
    }
    return size == null ? null : SvgPicture(size, _shapes);
  }

  void _draw(String name, Map<String, String> a, _Look look, int end) {
    final style = look.style;
    if (style['display'] == 'none' || style['visibility'] == 'hidden') return;
    double at(String key) => _length(a[key]) ?? 0;
    final matrix = look.matrix;
    final grown =
        math.sqrt((matrix[0] * matrix[5] - matrix[1] * matrix[4]).abs());
    Path? path;
    var open = false;
    switch (name) {
      case 'path':
        path = svgPath(a['d'] ?? '');
      case 'circle':
        path = Path()
          ..addOval(Rect.fromCircle(
              center: Offset(at('cx'), at('cy')), radius: at('r')));
      case 'ellipse':
        path = Path()
          ..addOval(Rect.fromCenter(
              center: Offset(at('cx'), at('cy')),
              width: 2 * at('rx'),
              height: 2 * at('ry')));
      case 'rect':
        final rect = Rect.fromLTWH(at('x'), at('y'), at('width'), at('height'));
        final rx = _length(a['rx']) ?? at('ry'), ry = _length(a['ry']) ?? rx;
        path = Path()..addRRect(RRect.fromRectXY(rect, rx, ry));
      case 'line':
        open = true;
        path = Path()
          ..moveTo(at('x1'), at('y1'))
          ..lineTo(at('x2'), at('y2'));
      case 'polygon' || 'polyline':
        final n = _numbers(a['points']);
        path = Path()
          ..addPolygon([
            for (var i = 0; i + 1 < n.length; i += 2) Offset(n[i], n[i + 1])
          ], name == 'polygon');
      case 'text':
        final close = source.indexOf('</text', end);
        final text = source
            .substring(end, close < 0 ? source.length : close)
            .replaceAll(RegExp('<[^>]*>'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&amp;', '&')
            .trim();
        if (text.isEmpty) return;
        final x = at('x'), y = at('y');
        _shapes.add(SvgShape(
          path: Path(),
          fill: _paint(style, 'fill'),
          text: text,
          at: Offset(matrix[0] * x + matrix[4] * y + matrix[12],
              matrix[1] * x + matrix[5] * y + matrix[13]),
          fontSize: (_length(style['font-size']) ?? 12) * grown,
          anchor: switch (style['text-anchor']) {
            'middle' => 0.5,
            'end' => 1,
            _ => 0,
          },
        ));
        return;
    }
    if (path == null) return;
    if (style['fill-rule'] == 'evenodd') path.fillType = PathFillType.evenOdd;
    final opacity = _length(a['opacity']);
    Color? faded(Color? color) => color == null || opacity == null
        ? color
        : color.withValues(alpha: color.a * opacity.clamp(0, 1));
    _shapes.add(SvgShape(
      path: path.transform(matrix),
      fill: faded(_paint(style, 'fill')),
      stroke: faded(_paint(style, 'stroke')),
      filled: !open && style['fill'] != 'none',
      strokeWidth: (_length(style['stroke-width']) ?? 1) * grown,
    ));
  }

  static final _rgb = RegExp(r'^rgba?\(([^)]*)\)$', caseSensitive: false);

  Color? _paint(Map<String, String> style, String key) {
    var value = style[key]?.trim();
    if (value == 'currentColor') value = style['color'];
    if (value == null || value == 'none' || value == 'currentColor') {
      return null;
    }
    Color? color;
    if (value.startsWith('url(')) {
      final stops = _gradients[
          value.replaceAll(RegExp(r'''^url\(\s*["']?#|["']?\s*\).*$'''), '')];
      if (stops == null) return null;
      if (stops.length == 1) return stops.single;
      return GradientColor(stops.first, stops.last, GradientEnd.right);
    }
    if (_rgb.firstMatch(value)?[1] case final parts?) {
      final n = _numbers(parts);
      if (n.length < 3) return null;
      final full = parts.contains('%') ? 2.55 : 1;
      int level(double v) => (v * full).round().clamp(0, 255);
      color = Color.fromARGB(255, level(n[0]), level(n[1]), level(n[2]));
    } else {
      color = tryParseColor(value);
    }
    final opacity = _length(style['$key-opacity']);
    return opacity == null
        ? color
        : color?.withValues(alpha: color.a * opacity.clamp(0, 1));
  }

  static final _step = RegExp(r'([a-zA-Z]+)\s*\(([^)]*)\)');

  static Float64List _transformed(Float64List from, String? spec) {
    var out = from;
    for (final m in _step.allMatches(spec ?? '')) {
      final n = _numbers(m[2]);
      if (n.isEmpty) continue;
      double at(int i, double fallback) => i < n.length ? n[i] : fallback;
      void apply(double a, double b, double c, double d, double e, double f) {
        final o = out;
        out = Float64List.fromList([
          o[0] * a + o[4] * b, o[1] * a + o[5] * b, 0, 0, //
          o[0] * c + o[4] * d, o[1] * c + o[5] * d, 0, 0, //
          0, 0, 1, 0, //
          o[0] * e + o[4] * f + o[12], o[1] * e + o[5] * f + o[13], 0, 1,
        ]);
      }

      switch (m[1]!.toLowerCase()) {
        case 'translate':
          apply(1, 0, 0, 1, n[0], at(1, 0));
        case 'scale':
          apply(n[0], 0, 0, at(1, n[0]), 0, 0);
        case 'rotate':
          final angle = n[0] * math.pi / 180;
          final c = math.cos(angle), s = math.sin(angle);
          final x = at(1, 0), y = at(2, 0);
          apply(c, s, -s, c, x - c * x + s * y, y - s * x - c * y);
        case 'skewx':
          apply(1, 0, math.tan(n[0] * math.pi / 180), 1, 0, 0);
        case 'skewy':
          apply(1, math.tan(n[0] * math.pi / 180), 0, 1, 0, 0);
        case 'matrix' when n.length >= 6:
          apply(n[0], n[1], n[2], n[3], n[4], n[5]);
      }
    }
    return out;
  }
}

final _token = RegExp(
    r'([MmZzLlHhVvCcSsQqTtAa])|([-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?)');

/// The outline that the `d` attribute of a path describes, up to its first
/// mistake.
Path svgPath(String d) {
  final path = Path();
  // Flags of arcs may be written without blanks: `a1 1 0 01.5.5`.
  var at = 0;
  String? command() {
    while (at < d.length && ' ,\t\r\n'.contains(d[at])) {
      at++;
    }
    return at < d.length && RegExp('[a-zA-Z]').hasMatch(d[at]) ? d[at++] : null;
  }

  double? number({bool flag = false}) {
    while (at < d.length && ' ,\t\r\n'.contains(d[at])) {
      at++;
    }
    if (flag && at < d.length && '01'.contains(d[at])) {
      return double.parse(d[at++]);
    }
    final m = _token.matchAsPrefix(d, at);
    if (m == null || m[2] == null) return null;
    at = m.end;
    return double.tryParse(m[2]!);
  }

  var current = Offset.zero, start = Offset.zero;
  Offset? control; // of the curve before, and whether it was cubic
  var cubic = false;
  var last = '';
  var started = false;
  while (true) {
    var c = command();
    if (c == null) {
      if (at >= d.length || last.isEmpty || last == 'Z' || last == 'z') break;
      // More numbers repeat the command; after a move they draw lines.
      c = switch (last) { 'M' => 'L', 'm' => 'l', _ => last };
    }
    last = c;
    final kind = c.toUpperCase();
    final base = c == kind ? Offset.zero : current;
    Offset? point() {
      final x = number(), y = number();
      return x == null || y == null ? null : Offset(x, y) + base;
    }

    if (kind != 'M' && !started) break;
    Offset? turn;
    var smooth = false;
    switch (kind) {
      case 'M':
        final p = point();
        if (p == null) return path;
        path.moveTo(p.dx, p.dy);
        current = start = p;
        started = true;
      case 'Z':
        path.close();
        current = start;
      case 'L' || 'H' || 'V':
        Offset? p;
        if (kind == 'L') {
          p = point();
        } else {
          final v = number();
          if (v != null) {
            p = kind == 'H'
                ? Offset(v + base.dx, current.dy)
                : Offset(current.dx, v + base.dy);
          }
        }
        if (p == null) return path;
        path.lineTo(p.dx, p.dy);
        current = p;
      case 'C' || 'S':
        final a = kind == 'C'
            ? point()
            : control != null && cubic
                ? current * 2 - control
                : current;
        final b = point(), p = point();
        if (a == null || b == null || p == null) return path;
        path.cubicTo(a.dx, a.dy, b.dx, b.dy, p.dx, p.dy);
        current = p;
        turn = b;
        smooth = true;
      case 'Q' || 'T':
        final a = kind == 'Q'
            ? point()
            : control != null && !cubic
                ? current * 2 - control
                : current;
        final p = point();
        if (a == null || p == null) return path;
        path.quadraticBezierTo(a.dx, a.dy, p.dx, p.dy);
        current = p;
        turn = a;
      case 'A':
        final rx = number(), ry = number(), angle = number();
        final large = number(flag: true), sweep = number(flag: true);
        final p = point();
        if (rx == null || ry == null || angle == null) return path;
        if (large == null || sweep == null || p == null) return path;
        path.arcToPoint(p,
            radius: Radius.elliptical(rx.abs(), ry.abs()),
            rotation: angle,
            largeArc: large != 0,
            clockwise: sweep != 0);
        current = p;
      default:
        return path;
    }
    control = turn;
    cubic = smooth;
  }
  return path;
}
