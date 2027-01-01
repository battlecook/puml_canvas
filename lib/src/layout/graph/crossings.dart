import 'dart:math' as math;

/// Something that takes a place in a layer: a node, a bend of an edge, or one
/// layer of a cluster that is still closed.
class Cell {
  final Object item;

  /// Cells change places within the same group only.
  final Object? group;

  final int layer;
  int position = 0;

  /// Links to the layers around, with the cost of crossing them.
  final above = <(Cell, int)>[];
  final below = <(Cell, int)>[];

  /// Cells that belong to the right of this one.
  final besides = <Cell>[];

  /// Cells that belong to the left of this one.
  final before = <Cell>[];

  Cell(this.item, this.group, this.layer);

  void link(Cell lower, int cost) {
    below.add((lower, cost));
    lower.above.add((this, cost));
  }
}

/// Orders the cells of [layers] so that few links cross, with the steps of
/// Graphviz: neighbours change places while that helps, in turn with sorting
/// by the median of the places of linked cells.
class CrossingReducer {
  final List<List<Cell>> layers;

  /// Whether an item has to stay left of another one.
  final bool Function(Object, Object) isBefore;

  /// Only cells of this group move; all when null.
  final Object? only;

  CrossingReducer(this.layers, this.isBefore, {this.only}) {
    layers.forEach(_number);
  }

  /// Starts from the present order, and from that of [other] if this leaves
  /// crossings.
  void reduce({List<List<Cell>> Function()? other}) {
    var current = _count();
    var best = _save(), least = current;
    void keep() {
      if (current > least) return;
      least = current;
      best = _save();
    }

    void steps(int count) {
      var idle = 0;
      for (var i = 0; i < count && current > 0 && idle < 8; i++) {
        idle++;
        _step(i);
        current = _count();
        if (current < 0.995 * least) idle = 0;
        keep();
      }
    }

    void start() {
      if (current > 0) {
        _exchange(ties: false);
        current = _count();
      }
      keep();
      steps(4);
    }

    if (current == 0) return;
    if (other != null) {
      start();
      if (current > 0) {
        final order = other();
        for (var i = 0; i < layers.length; i++) {
          layers[i].setAll(0, order[i]);
          _number(layers[i]);
        }
        current = _count();
        start();
      }
    }
    if (current > 0) {
      _restore(best);
      current = least;
      steps(24);
      if (current > least) _restore(best);
      if (least > 0) _exchange(ties: false);
    }
  }

  List<List<Cell>> _save() => [
        for (final l in layers) [...l]
      ];

  void _restore(List<List<Cell>> order) {
    for (var i = 0; i < layers.length; i++) {
      layers[i].setAll(0, order[i]);
      _number(layers[i]);
    }
  }

  static void _number(List<Cell> layer) {
    for (var i = 0; i < layer.length; i++) {
      layer[i].position = i;
    }
  }

  int _count() {
    var total = 0;
    for (var i = 0; i + 1 < layers.length; i++) {
      final ends = List.filled(layers[i + 1].length, 0);
      var last = -1;
      for (final cell in layers[i]) {
        for (final (to, cost) in cell.below) {
          for (var k = to.position + 1; k <= last; k++) {
            total += ends[k] * cost;
          }
        }
        for (final (to, cost) in cell.below) {
          ends[to.position] += cost;
          last = math.max(last, to.position);
        }
      }
    }
    return total;
  }

  bool _isFixed(Cell a, Cell b) =>
      !identical(a.group, b.group) ||
      only != null && !identical(a.group, only) ||
      isBefore(a.item, b.item);

  void _swap(Cell a, Cell b) {
    final layer = layers[a.layer], at = a.position;
    layer[b.position] = a;
    layer[at] = b;
    a.position = b.position;
    b.position = at;
  }

  static int _cost(Cell left, Cell right) {
    var n = 0;
    for (final (a, b) in [
      (left.above, right.above),
      (left.below, right.below)
    ]) {
      for (final (p, x) in a) {
        for (final (q, y) in b) {
          if (p.position > q.position) n += x * y;
        }
      }
    }
    return n;
  }

  /// Exchanges neighbours while that helps. With [ties] also those whose
  /// links cross either way.
  void _exchange({required bool ties}) {
    final open = List.filled(layers.length, true);
    // Each round removes a crossing, so this ends.
    while (true) {
      var gain = 0;
      for (var y = 0; y < layers.length; y++) {
        if (!open[y]) continue;
        open[y] = false;
        final layer = layers[y];
        for (var i = 0; i + 1 < layer.length; i++) {
          final a = layer[i], b = layer[i + 1];
          if (_isFixed(a, b)) continue;
          final now = _cost(a, b), then = _cost(b, a);
          if (then > now || then == now && !(ties && now > 0)) continue;
          _swap(a, b);
          gain += now - then;
          open[y] = true;
          if (y > 0) open[y - 1] = true;
          if (y + 1 < layers.length) open[y + 1] = true;
        }
      }
      if (gain < 1) return;
    }
  }

  void _step(int number) {
    final ties = number % 4 < 2;
    final down = number.isEven;
    for (var k = 1; k < layers.length; k++) {
      _sort(layers[down ? k : layers.length - 1 - k], down, ties);
    }
    _exchange(ties: !ties);
  }

  /// Sorts by the medians; cells without links above (below) keep their place.
  void _sort(List<Cell> layer, bool down, bool ties) {
    final medians = <Cell, double>{};
    for (final c in layer) {
      if (_medianOf(down ? c.above : c.below) case final m?) medians[c] = m;
    }
    for (final c in layer) {
      for (final d in c.besides) {
        if (medians[c] case final m? when !medians.containsKey(d)) {
          medians[d] = m;
        } else if (medians[d] case final m? when !medians.containsKey(c)) {
          medians[c] = m;
        }
      }
    }
    var end = layer.length;
    for (var round = 0; round < layer.length; round++) {
      var left = 0;
      while (left < end) {
        while (left < end && !medians.containsKey(layer[left])) {
          left++;
        }
        if (left >= end) break;
        var right = left + 1;
        var stays = false;
        for (; right < end; right++) {
          if (_isFixed(layer[left], layer[right])) {
            stays = true;
            break;
          }
          if (medians.containsKey(layer[right])) break;
        }
        if (right >= end) break;
        if (!stays) {
          final a = medians[layer[left]]!, b = medians[layer[right]]!;
          if (a > b || a == b && ties) _swap(layer[left], layer[right]);
        }
        left = right;
      }
      if (!ties) end--;
    }
  }

  static double? _medianOf(List<(Cell, int)> links) {
    if (links.isEmpty) return null;
    final p = [for (final l in links) l.$1.position]..sort();
    final m = p.length ~/ 2;
    if (p.length.isOdd) return p[m].toDouble();
    if (p.length == 2) return (p[0] + p[1]) / 2;
    final left = p[m - 1] - p.first, right = p.last - p[m];
    if (left == right) return (p[m - 1] + p[m]) / 2;
    return (p[m - 1] * right + p[m] * left) / (left + right);
  }
}
