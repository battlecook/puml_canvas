import 'dart:math' as math;
import 'dart:ui';

/// A box that an edge passes, from top to bottom.
typedef Band = ({double top, double bottom, double left, double right});

/// Corners of the shortest way from [from] down to [to] through [bands],
/// which follow each other.
List<Offset> shortestPath(Offset from, Offset to, List<Band> bands) {
  // Gates between bands, as the left and the right post.
  final gates = [
    for (var i = 0; i + 1 < bands.length; i++)
      () {
        final l = math.max(bands[i].left, bands[i + 1].left);
        final r = math.min(bands[i].right, bands[i + 1].right);
        final y = bands[i].bottom;
        return l <= r
            ? (Offset(l, y), Offset(r, y))
            : (Offset((l + r) / 2, y), Offset((l + r) / 2, y));
      }(),
    (to, to),
  ];
  double turn(Offset a, Offset b, Offset c) =>
      (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);

  final path = [from];
  var apex = from, left = gates.first.$1, right = gates.first.$2;
  var atLeft = 0, atRight = 0;
  for (var i = 1; i < gates.length; i++) {
    final (l, r) = gates[i];
    // Going down, a point right of the line from apex to post turns negative.
    if (turn(apex, left, l) <= 0) {
      if (turn(apex, right, l) < 0) {
        path.add(apex = right);
        i = atRight;
        if (i + 1 >= gates.length) break;
        (left, right) = gates[i + 1];
        atLeft = atRight = ++i;
        continue;
      }
      left = l;
      atLeft = i;
    }
    if (turn(apex, right, r) >= 0) {
      if (turn(apex, left, r) > 0) {
        path.add(apex = left);
        i = atLeft;
        if (i + 1 >= gates.length) break;
        (left, right) = gates[i + 1];
        atLeft = atRight = ++i;
        continue;
      }
      right = r;
      atRight = i;
    }
  }
  path.add(to);
  return [
    for (var i = 0; i < path.length; i++)
      if (i == 0 || (path[i] - path[i - 1]).distance > 0.01) path[i]
  ];
}

/// Control points (3n + 1) of a smooth curve near [path] that stays within
/// [bands] (Schneider's curve fitting, as in Graphviz).
List<Offset> smoothPath(List<Offset> path, List<Band> bands) {
  final result = [path.first];
  _fit(path, Offset.zero, Offset.zero, bands, result);
  return result;
}

/// Point at [t] of the piece of [curve] that starts at [index].
Offset curvePoint(List<Offset> curve, int index, double t) => _bezier(
    curve[index], curve[index + 1], curve[index + 2], curve[index + 3], t);

Offset _unit(Offset v) => v.distance < 1e-6 ? Offset.zero : v / v.distance;

double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

Offset _bezier(Offset a, Offset b, Offset c, Offset d, double t) {
  final s = 1 - t;
  return a * (s * s * s) +
      b * (3 * s * s * t) +
      c * (3 * s * t * t) +
      d * (t * t * t);
}

double _length(List<Offset> points) {
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    total += (points[i] - points[i - 1]).distance;
  }
  return total;
}

bool _fits(Offset a, Offset b, Offset c, Offset d, List<Band> bands) {
  const slack = 0.5;
  final steps = math.max(12, ((d - a).distance / 8).ceil());
  var i = 0;
  for (var k = 1; k < steps; k++) {
    final p = _bezier(a, b, c, d, k / steps);
    if (p.dy < bands.first.top - slack || p.dy > bands.last.bottom + slack) {
      return false;
    }
    while (i + 1 < bands.length && p.dy > bands[i].bottom) {
      i++;
    }
    while (i > 0 && p.dy < bands[i].top) {
      i--;
    }
    if (p.dx < bands[i].left - slack || p.dx > bands[i].right + slack) {
      return false;
    }
  }
  return true;
}

void _fit(List<Offset> path, Offset start, Offset end, List<Band> bands,
    List<Offset> out) {
  final a = path.first, d = path.last;
  final total = _length(path);
  final at = <double>[0];
  for (var i = 1; i < path.length; i++) {
    at.add(at.last + (path[i] - path[i - 1]).distance / total);
  }
  // Lengths of the handles with the least squares to the corners.
  var c00 = 0.0, c01 = 0.0, c11 = 0.0, x0 = 0.0, x1 = 0.0;
  for (var i = 0; i < path.length; i++) {
    final t = at[i], s = 1 - t;
    final u = start * (3 * s * s * t), v = -end * (3 * s * t * t);
    final rest = path[i] -
        a * (s * s * s + 3 * s * s * t) -
        d * (t * t * t + 3 * s * t * t);
    c00 += _dot(u, u);
    c01 += _dot(u, v);
    c11 += _dot(v, v);
    x0 += _dot(u, rest);
    x1 += _dot(v, rest);
  }
  final det = c00 * c11 - c01 * c01;
  var first = det.abs() < 1e-6 ? 0.0 : (x0 * c11 - x1 * c01) / det;
  var last = det.abs() < 1e-6 ? 0.0 : (c00 * x1 - c01 * x0) / det;
  if (first <= 0 || last <= 0) first = last = (d - a).distance / 3;

  for (var scale = 4 / 3;; scale = scale > 0.01 ? scale / 2 : 0) {
    final b = a + start * (first * scale), c = d - end * (last * scale);
    if (scale > 1 &&
        (b - a).distance + (c - b).distance + (d - c).distance <
            total - 0.001) {
      break;
    }
    if (path.length == 2 && scale == 0 || _fits(a, b, c, d, bands)) {
      out.addAll([b, c, d]);
      return;
    }
    if (scale == 0) break;
  }

  // Split where the curve is farthest from its corner.
  final b = a + start * first, c = d - end * last;
  var split = 1, most = -1.0;
  for (var i = 1; i + 1 < path.length; i++) {
    final off = (_bezier(a, b, c, d, at[i]) - path[i]).distance;
    if (off > most) {
      most = off;
      split = i;
    }
  }
  if (path.length == 2) {
    out.addAll([a, d, d]);
    return;
  }
  final way = _unit(_unit(path[split] - path[split - 1]) +
      _unit(path[split + 1] - path[split]));
  _fit(path.sublist(0, split + 1), start, way, bands, out);
  _fit(path.sublist(split), way, end, bands, out);
}
