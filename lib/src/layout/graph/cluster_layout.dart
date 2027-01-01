import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'crossings.dart';
import 'network_simplex.dart';
import 'router.dart';

/// Placement of everything added to a [ClusterGraph], by index.
class ClusterLayout {
  /// Anchor point of every node.
  final List<Offset> nodes;
  final List<Rect> clusters;

  /// Way points of every edge from anchor to anchor.
  final List<List<Offset>> edges;

  /// Smooth way of every edge as control points of cubic curves; null for
  /// edges that follow their way points.
  final List<List<Offset>?> curves;

  /// Corners of the shortest way of the same edges.
  final List<List<Offset>?> corners;

  /// Label area of every edge that has a label.
  final List<Rect?> labels;
  final Rect bounds;

  const ClusterLayout(this.nodes, this.clusters, this.edges, this.curves,
      this.corners, this.labels, this.bounds);
}

/// Layered drawing of a directed graph with nested clusters.
///
/// Edges run from one layer to a later one, except `sameLayer` edges, which
/// put both ends side by side. Clusters are laid out together with the rest
/// of the graph, so edges may cross their borders.
class ClusterGraph {
  final double nodeGap;
  final double layerGap;
  final double clusterGap;

  /// Layers follow each other from left to right instead of downwards.
  final bool leftToRight;

  final _nodes = <_Vertex>[];
  final _clusters = <_Cluster>[];
  final _edges = <_Edge>[];
  final _together = <List<_Vertex>>[];

  /// Come before all others.
  final _leading = <_Vertex>[];

  ClusterGraph({
    this.nodeGap = 18,
    this.layerGap = 36,
    this.clusterGap = 16,
    this.leftToRight = false,
  });

  /// Adds a cluster whose border keeps [margin] around its content and is at
  /// least [minWidth] wide.
  int addCluster({
    int? parent,
    EdgeInsets margin = const EdgeInsets.all(16),
    double minWidth = 0,
  }) {
    _clusters.add(_Cluster(
      parent == null ? null : _clusters[parent],
      leftToRight
          ? EdgeInsets.fromLTRB(
              margin.top, margin.left, margin.bottom, margin.right)
          : margin,
      minWidth,
    ));
    return _clusters.length - 1;
  }

  /// Adds a node that extends by [extent] around its anchor.
  int addNode({
    required EdgeInsets extent,
    int? cluster,
    bool isPort = false,
  }) {
    var room = leftToRight
        ? EdgeInsets.fromLTRB(
            extent.top, extent.left, extent.bottom, extent.right)
        : extent;
    var lift = Offset.zero;
    if (isPort) {
      lift = Offset(room.left - room.right, room.top - room.bottom) / 2;
      room = EdgeInsets.symmetric(
          horizontal: room.horizontal / 2, vertical: room.vertical / 2);
    }
    _nodes.add(_Vertex(room, cluster == null ? null : _clusters[cluster],
        isPort: isPort, lift: lift));
    return _nodes.length - 1;
  }

  /// Keeps the order of unconnected [nodes]; see [_orderLayers].
  /// They stand next to each other, where the first of them would be, or in
  /// front of everything when [leading].
  void keepTogether(List<int> nodes, {bool leading = false}) {
    final group = [for (final n in nodes) _nodes[n]];
    if (leading) {
      _leading.addAll(group);
    } else {
      _together.add(group);
    }
  }

  /// Adds an edge that spans at least [length] layers.
  int addEdge(
    int from,
    int to, {
    int length = 1,
    int weight = 1,
    bool sameLayer = false,
    Size? label,
    bool labelOnLine = false,
  }) {
    _edges.add(_Edge(_nodes[from], _nodes[to], length, weight, sameLayer,
        label == null || !leftToRight ? label : label.flipped, labelOnLine));
    return _edges.length - 1;
  }

  ClusterLayout layout() {
    // Layers are split in half when labels need a layer of their own.
    final scale = _edges.any((e) => e.label != null && !e.sameLayer) ? 2 : 1;
    _assignLayers(scale);
    final layers = _buildLayers(scale);
    _orderLayers(layers);
    _assignX(layers);
    final y = _assignY(layers, layerGap / scale);
    return _result(layers, y);
  }

  // ------------------------------------------------------------- layering

  /// Clusters are layered on their own first and then move as one block, so a
  /// link into a cluster never pulls its content apart.
  void _assignLayers(int scale) {
    for (final c in _clusters.reversed) {
      _layerLevel(c, scale);
    }
    _layerLevel(null, scale);
  }

  /// Layers the direct content of [level], whose clusters are done. Every
  /// connected part starts at layer 0.
  void _layerLevel(_Cluster? level, int scale) {
    final nodes = [
      for (final v in _nodes)
        if (v.isIn(level)) v
    ];
    if (nodes.isEmpty) return;

    // Items that share a layer form a group; `shift` is the layer of an item
    // relative to its group.
    final parent = <Object, (Object, int)>{};
    (Object, int) find(Object item) {
      var root = item, shift = 0;
      while (parent[root] != null) {
        final (next, by) = parent[root]!;
        root = next;
        shift += by;
      }
      return (root, shift);
    }

    /// Group of [v] and its layer in there.
    (Object, int) place(_Vertex v) {
      final (root, shift) = find(v.itemIn(level));
      return (root, shift + v.layer);
    }

    final links = [
      for (final e in _edges)
        if (e.from.isIn(level) &&
            e.to.isIn(level) &&
            !identical(e.from.itemIn(level), e.to.itemIn(level)))
          e
    ];
    bool isLoose(_Edge e) =>
        e.from.itemIn(level) is _Cluster || e.to.itemIn(level) is _Cluster;
    for (final e in links) {
      if (!e.sameLayer || isLoose(e)) continue;
      final (a, atA) = place(e.from);
      final (b, atB) = place(e.to);
      if (!identical(a, b)) parent[a] = (b, atB - atA);
    }
    final index = <Object, int>{};
    for (final v in nodes) {
      index.putIfAbsent(place(v).$1, () => index.length);
    }

    final wanted = <_Span>[];
    void below(_Vertex upper, _Vertex lower, int length, int weight) {
      final (a, atA) = place(upper);
      final (b, atB) = place(lower);
      if (identical(a, b)) return;
      wanted.add((
        from: index[a]!,
        to: index[b]!,
        length: length,
        lift: atA - atB,
        weight: weight,
      ));
    }

    // As in Graphviz, links of clusters may point upwards, at a cost: a helper
    // above both ends pays for the distance to them.
    final loose = <SimplexEdge>[];
    var count = index.length;
    void loosely(_Vertex upper, _Vertex lower, int length, int weight) {
      final (a, atA) = place(upper);
      final (b, atB) = place(lower);
      if (identical(a, b)) return;
      final offset = length + atA - atB;
      loose
        ..add((
          from: count,
          to: index[a]!,
          minLength: math.max(0, -offset),
          weight: 10 * weight
        ))
        ..add((
          from: count,
          to: index[b]!,
          minLength: math.max(0, offset),
          weight: weight
        ));
      count++;
    }

    for (final e in links) {
      if (isLoose(e)) {
        loosely(e.from, e.to, e.sameLayer ? 0 : e.length * scale, e.weight);
      } else if (!e.sameLayer) {
        below(e.from, e.to, e.length * scale, e.weight);
      }
    }
    final edges = [..._withoutCycles(index.length, wanted), ...loose];
    final layer = networkSimplex(count, edges,
        // As in Graphviz, clusters keep the first solution.
        balance: index.keys.any((k) => k is _Cluster)
            ? Balance.none
            : Balance.evenRanks);

    final part = List.generate(count, (i) => i);
    int partOf(int i) {
      while (part[i] != i) {
        i = part[i];
      }
      return i;
    }

    for (final e in edges) {
      part[partOf(e.from)] = partOf(e.to);
    }
    final top = <int, int>{};
    final result = <_Vertex, (int, int)>{};
    for (final v in nodes) {
      final (root, at) = place(v);
      final i = index[root]!, p = partOf(i), y = layer[i] + at;
      result[v] = (p, y);
      top[p] = math.min(top[p] ?? y, y);
    }
    result.forEach((v, at) => v.layer = at.$2 - top[at.$1]!);
  }

  /// Turns the edges that close a cycle around.
  List<SimplexEdge> _withoutCycles(int count, List<_Span> edges) {
    final out = List.generate(count, (_) => <int>[]);
    for (var i = 0; i < edges.length; i++) {
      out[edges[i].from].add(i);
    }
    final result = <SimplexEdge>[
      for (final e in edges)
        (
          from: e.from,
          to: e.to,
          minLength: e.length + e.lift,
          weight: e.weight,
        )
    ];
    final state = List.filled(count, 0); // 1: on the current path, 2: done
    for (var root = 0; root < count; root++) {
      if (state[root] != 0) continue;
      final stack = [(root, 0)];
      state[root] = 1;
      while (stack.isNotEmpty) {
        final (v, next) = stack.removeLast();
        if (next == out[v].length) {
          state[v] = 2;
          continue;
        }
        stack.add((v, next + 1));
        final i = out[v][next];
        final e = edges[i];
        if (state[e.to] == 1) {
          result[i] = (
            from: e.to,
            to: e.from,
            minLength: e.length - e.lift,
            weight: e.weight,
          );
        } else if (state[e.to] == 0) {
          state[e.to] = 1;
          stack.add((e.to, 0));
        }
      }
    }
    return result;
  }

  // ------------------------------------------------------------- vertices

  /// Fills the layers with the nodes and with one bend per layer for every
  /// edge that passes through.
  List<List<_Vertex>> _buildLayers(int scale) {
    var last = 0;
    for (final v in _nodes) {
      last = math.max(last, v.layer);
      for (_Cluster? c = v.cluster; c != null; c = c.parent) {
        c.first = math.min(c.first, v.layer);
        c.last = math.max(c.last, v.layer);
      }
    }
    final layers = List.generate(last + 1, (_) => <_Vertex>[]);
    for (final v in _nodes) {
      layers[v.layer].add(v);
    }
    // Graphviz follows links in the order in which their ends were declared.
    final place = <_Vertex, int>{};
    for (final v in [
      ..._nodes.where((v) => v.cluster == null),
      ..._nodes.where((v) => v.cluster != null),
    ]) {
      place[v] = place.length;
    }
    (int, int, int) rank(int i) {
      final e = _edges[i];
      final a = place[e.from]!, b = place[e.to]!;
      return e.from.layer <= e.to.layer ? (a, b, i) : (b, a, i);
    }

    final ranks = [for (var i = 0; i < _edges.length; i++) rank(i)]
      ..sort((x, y) => x.$1 != y.$1
          ? x.$1 - y.$1
          : x.$2 != y.$2
              ? x.$2 - y.$2
              : x.$3 - y.$3);
    for (final e in ranks.map((r) => _edges[r.$3])) {
      if (e.from.layer == e.to.layer) {
        if (!identical(e.from, e.to)) e.from.besides.add(e.to);
        continue;
      }
      final down = e.from.layer < e.to.layer;
      final a = down ? e.from : e.to, b = down ? e.to : e.from;
      final labelLayer = (a.layer + b.layer) ~/ 2;
      var previous = a;
      for (var layer = a.layer + 1; layer < b.layer; layer++) {
        final label = layer == labelLayer ? e.label : null;
        // Labels sit right of a vertical edge and above a horizontal one.
        final bend = _Vertex(
          label == null
              ? EdgeInsets.zero
              : e.labelOnLine
                  ? EdgeInsets.symmetric(
                      horizontal: label.width / 2 + 4,
                      vertical: label.height / 2 + layerGap / 2)
                  : EdgeInsets.fromLTRB(
                      leftToRight ? label.width + 4 : 0,
                      label.height / 2,
                      leftToRight ? 0 : label.width + 4,
                      label.height / 2),
          _around(a, b),
          isBend: true,
          ends: (a, b),
        )..layer = layer;
        if (label != null) e.labelBend = bend;
        e.bends.add(bend);
        layers[layer].add(bend);
        previous.link(bend, e.weight);
        previous = bend;
      }
      previous.link(b, e.weight);
      if (!down) e.bends.setAll(0, e.bends.reversed.toList());
    }
    for (final c in _clusters) {
      if (c.first > c.last) continue;
      _Vertex? above;
      for (var layer = c.first; layer <= c.last; layer++) {
        if (layers[layer].any((v) => v.isIn(c))) {
          above = null;
          continue;
        }
        final filler = _Vertex(EdgeInsets.zero, c, isBend: true)..layer = layer;
        above?.link(filler, 1);
        layers[layer].add(above = filler);
      }
    }
    return layers;
  }

  /// Innermost cluster around both [a] and [b]. Edges between clusters pass
  /// outside of them.
  static _Cluster? _around(_Vertex a, _Vertex b) {
    var c = a.cluster;
    while (c != null && !b.isIn(c)) {
      c = c.parent;
    }
    return c;
  }

  // ------------------------------------------------------------- ordering

  void _orderLayers(List<List<_Vertex>> layers) {
    final constraints = <(Object, Object)>[];
    for (final v in _nodes) {
      for (final w in v.besides) {
        final pair = _siblings(v, w);
        // Links in a circle cannot all point to the right.
        if (pair == null || _reachable(constraints)(pair.$2, pair.$1)) continue;
        constraints.add(pair);
      }
    }
    final isBefore = _reachable(constraints);
    final groups = {
      for (final nodes in _together)
        for (final v in nodes) v: nodes
    };

    // First with the outermost clusters closed, one connected part after the
    // other.
    final closed = {
      for (final c in _clusters)
        if (c.parent == null && c.first <= c.last) c
    };
    final rows = [
      for (final layer in layers)
        {for (final v in layer) v.itemIn(null)}.toList()
    ];
    var cells = _cellsOf(rows, layers, closed);
    final all = [
      for (final v in _nodes)
        if (v.cluster == null) cells.at(v, v.layer),
      for (final c in closed) cells.at(c, c.first),
      for (final layer in cells.layers) ...layer,
    ];
    final first = _firstOrder(all, groups, cells);
    for (var y = 0; y < rows.length; y++) {
      cells.layers[y].setAll(0, first[y]);
    }
    for (final part in _parts(all)) {
      final own = [
        for (final layer in cells.layers) layer.where(part.contains).toList()
      ];
      CrossingReducer(own, isBefore).reduce(
          other: () => _spread(all.where(part.contains), layers.length, cells,
              down: false));
      // Parts take the places they had.
      for (var y = 0; y < rows.length; y++) {
        var next = 0;
        final layer = cells.layers[y];
        for (var i = 0; i < layer.length; i++) {
          if (part.contains(layer[i])) layer[i] = own[y][next++];
        }
      }
    }

    // Then open one cluster after the other, from the outside inwards.
    final content = _contentOrder(groups);
    final waiting = [...closed];
    while (waiting.isNotEmpty) {
      final c = waiting.removeAt(0);
      final inner = [
        for (final k in _clusters)
          if (identical(k.parent, c) && k.first <= k.last) k
      ];
      closed
        ..remove(c)
        ..addAll(inner);
      waiting.insertAll(0, inner);
      for (var y = c.first; y <= c.last; y++) {
        final items = {
          for (final v in content[c.top]!)
            if (v.layer == y && v.isIn(c)) v.itemIn(c),
          for (final v in layers[y])
            if (v.isIn(c)) v.itemIn(c),
        };
        rows[y] = [
          for (final cell in cells.layers[y])
            if (identical(cell.item, c)) ...items else cell.item
        ];
      }
      for (var y = 0; y < rows.length; y++) {
        if (y < c.first || y > c.last) {
          rows[y] = [for (final cell in cells.layers[y]) cell.item];
        }
      }
      cells = _cellsOf(rows, layers, closed);
      CrossingReducer(cells.layers, isBefore, only: c).reduce();
    }
    CrossingReducer(cells.layers, isBefore).reduce();
    for (var y = 0; y < layers.length; y++) {
      layers[y].setAll(0, cells.layers[y].map((c) => c.item as _Vertex));
    }
    _alignClusters(layers, constraints);
    layers.forEach(_number);
  }

  /// Whether the first item comes before the second one in [pairs].
  static bool Function(Object, Object) _reachable(
      List<(Object, Object)> pairs) {
    final next = <Object, Set<Object>>{};
    for (final (a, b) in pairs) {
      (next[a] ??= {}).add(b);
    }
    final found = <Object, Set<Object>>{};
    return (a, b) {
      if (!next.containsKey(a)) return false;
      final after = found[a] ??= () {
        final seen = <Object>{};
        final stack = [...next[a]!];
        while (stack.isNotEmpty) {
          final item = stack.removeLast();
          if (seen.add(item)) stack.addAll(next[item] ?? const {});
        }
        return seen;
      }();
      return after.contains(b);
    };
  }

  /// Cells for the items of [rows], where the clusters of [closed] count as
  /// one item per layer.
  _Cells _cellsOf(List<List<Object>> rows, List<List<_Vertex>> layers,
      Set<_Cluster> closed) {
    final cells = _Cells();
    for (var y = 0; y < rows.length; y++) {
      cells.layers.add([
        for (final item in rows[y])
          cells.all[(item, y)] = Cell(item,
              item is _Cluster ? item.parent : (item as _Vertex).cluster, y)
      ]);
    }
    Cell cellOf(_Vertex v) {
      Object item = v;
      for (_Cluster? c = v.cluster; c != null; c = c.parent) {
        if (closed.contains(c)) item = c;
      }
      return cells.at(item, v.layer);
    }

    for (final c in closed) {
      for (var y = c.first; y < c.last; y++) {
        cells.at(c, y).link(cells.at(c, y + 1), 1000);
      }
    }
    for (final v in [
      ..._nodes,
      ...layers.expand((l) => l.where((v) => v.isBend))
    ]) {
      final from = cellOf(v);
      for (final (w, _) in v.below) {
        final to = cellOf(w);
        if (!identical(from.item, to.item)) from.link(to, 1);
      }
      for (final w in v.besides) {
        final to = cellOf(w);
        if (identical(from, to)) continue;
        from.besides.add(to);
        to.before.add(from);
      }
    }
    return cells;
  }

  /// The connected parts of [all].
  static List<Set<Cell>> _parts(List<Cell> all) {
    final seen = <Cell>{};
    final parts = <Set<Cell>>[];
    for (final start in all) {
      if (seen.contains(start)) continue;
      final part = <Cell>{};
      final stack = [start];
      while (stack.isNotEmpty) {
        final c = stack.removeLast();
        if (!part.add(c)) continue;
        stack
          ..addAll(c.above.map((l) => l.$1))
          ..addAll(c.below.map((l) => l.$1))
          ..addAll(c.before)
          ..addAll(c.besides);
      }
      seen.addAll(part);
      parts.add(part);
    }
    return parts;
  }

  /// Order of [from] and everything linked below (above) them, row by row
  /// from those with nothing above (below).
  static List<List<Cell>> _spread(Iterable<Cell> from, int count, _Cells cells,
      {bool down = true, Set<Cell>? seen}) {
    final order = List.generate(count, (_) => <Cell>[]);
    final found = seen ?? <Cell>{};
    List<(Cell, int)> next(Cell c) => down ? c.below : c.above;
    void visit(Cell start) {
      final queue = Queue.of([start]);
      while (queue.isNotEmpty) {
        final c = queue.removeFirst();
        if (found.contains(c)) continue;
        final whole = c.item is _Cluster ? cells.layersOf(c.item) : [c];
        for (final part in whole) {
          found.add(part);
          order[part.layer].add(part);
          for (final w in part.besides.reversed) {
            queue.addFirst(w);
          }
          queue.addAll(next(part).map((l) => l.$1));
        }
      }
    }

    bool isEnd(Cell c) => (c.item is _Cluster ? cells.layersOf(c.item) : [c])
        .every((part) => (down ? part.above : part.below)
            .every((l) => identical(l.$1.item, c.item)));
    from.where(isEnd).forEach(visit);
    from.forEach(visit);
    return order;
  }

  List<List<Cell>> _firstOrder(
      List<Cell> all, Map<_Vertex, List<_Vertex>> groups, _Cells cells) {
    final count = cells.layers.length;
    final result = List.generate(count, (_) => <Cell>[]);
    final seen = <Cell>{};
    final partOf = <Cell, int>{};
    final parts = _parts(all);
    for (final (i, part) in parts.indexed) {
      for (final c in part) {
        partOf[c] = i;
      }
    }
    final number = <Cell, int>{};
    var numbers = 0;
    void add(Iterable<Cell> from) {
      final order = _spread(from, count, cells, seen: seen);
      for (var y = 0; y < count; y++) {
        for (final c in order[y]) {
          number[c] = numbers;
        }
        result[y].addAll(order[y]);
      }
    }

    Cell cellOf(_Vertex v) => cells.at(v.itemIn(null), v.layer);
    final inPart = [for (final part in parts) all.where(part.contains).toSet()];
    for (final c in [..._leading.map(cellOf), ...all]) {
      if (seen.contains(c)) continue;
      numbers++;
      if (groups[c.item] case final group?) add(group.map(cellOf));
      add(inPart[partOf[c]!]);
    }
    if (leftToRight) _reverseParts(result, number);
    return result;
  }

  /// First order of everything inside the outermost clusters. As in Graphviz
  /// the last element comes first, followed by what is linked below it, and
  /// the last one of the inner clusters after all elements.
  Map<_Cluster, List<_Vertex>> _contentOrder(
      Map<_Vertex, List<_Vertex>> groups) {
    final own = <_Cluster, List<_Vertex>>{};
    final inner = <_Cluster, List<_Cluster>>{};
    for (final c in _clusters) {
      if (c.parent case final parent?) (inner[parent] ??= []).add(c);
    }
    for (final v in _nodes) {
      if (v.cluster case final c?) (own[c] ??= []).add(v);
    }
    final found = <_Vertex>{};
    // To the right, the order of the source stays.
    Iterable<T> turned<T>(List<T> items) =>
        leftToRight ? items : items.reversed;
    List<_Vertex> contentOf(_Cluster c) {
      final result = <_Vertex>[];
      late final void Function(_Vertex) visit;
      visit = (start) {
        final queue = Queue.of([start]);
        while (queue.isNotEmpty) {
          final v = queue.removeFirst();
          if (!identical(v.cluster, c) || !found.add(v)) continue;
          result.add(v);
          for (final w in v.besides.reversed) {
            queue.addFirst(w);
          }
          queue.addAll(v.below.map((l) => l.$1));
        }
      };
      final mine = turned(own[c] ?? const <_Vertex>[]);
      bool starts(_Vertex v) =>
          v.above.every((l) => !identical(l.$1.cluster, c));
      for (final v in mine) {
        final group = groups[v];
        if (group == null) {
          if (starts(v)) visit(v);
        } else if (identical(group.first, v)) {
          group.forEach(visit);
        }
      }
      mine.forEach(visit);
      for (final k in turned(inner[c] ?? const <_Cluster>[])) {
        result.addAll(contentOf(k));
      }
      return result;
    }

    return {
      for (final c in _clusters)
        if (c.parent == null) c: contentOf(c)
    };
  }

  /// Unconnected [part]s stack upwards when the layers run to the right. A
  /// cluster belongs to one part with everything linked to its content.
  void _reverseParts(List<List<Cell>> order, Map<Cell, int> part) {
    final parent = <int, int>{};
    int find(int p) {
      while (parent[p] != null) {
        p = parent[p]!;
      }
      return p;
    }

    final firstOf = <Object, int>{};
    void join(Object item, int p) {
      final a = find(firstOf.putIfAbsent(item, () => p)), b = find(p);
      if (a != b) parent[math.max(a, b)] = math.min(a, b);
    }

    final together = {
      for (final nodes in _together)
        for (final v in nodes) v.itemIn(null): nodes
    };
    final clusters = <int>{};
    part.forEach((c, p) {
      if (c.item is _Cluster) {
        clusters.add(p);
        join(c.item, p);
      }
      if (together[c.item] case final nodes?) join(nodes, p);
    });
    // Parts without clusters count as the first ones.
    final clustered = {for (final p in clusters) find(p)};
    int rank(int p) => clustered.contains(p) ? p + part.length : p;
    for (final layer in order) {
      final groups = <int, List<Cell>>{};
      for (final c in layer) {
        (groups[find(part[c]!)] ??= []).add(c);
      }
      final keys = groups.keys.toList()..sort((a, b) => rank(b) - rank(a));
      layer
        ..clear()
        ..addAll([for (final k in keys) ...groups[k]!]);
    }
  }

  static void _number(List<_Vertex> layer) {
    for (var i = 0; i < layer.length; i++) {
      layer[i].position = i;
    }
  }

  /// The two items holding [v] and [w] directly below their common cluster.
  static (Object, Object)? _siblings(_Vertex v, _Vertex w) {
    final common = _around(v, w);
    final a = v.itemIn(common), b = w.itemIn(common);
    return identical(a, b) ? null : (a, b);
  }

  /// Orders one layer, keeping the members of every cluster together.
  /// [compare] sees the sibling items (nodes and clusters) of one level.
  static List<_Vertex> _arrange(
    List<_Vertex> members,
    _Cluster? level,
    List<Object> Function(List<Object> items, Map<Object, List<_Vertex>>)
        reorder,
  ) {
    final groups = <Object, List<_Vertex>>{};
    for (final v in members) {
      (groups[v.itemIn(level)] ??= []).add(v);
    }
    return [
      for (final item in reorder(groups.keys.toList(), groups))
        if (item is _Cluster)
          ..._arrange(groups[item]!, item, reorder)
        else
          item as _Vertex
    ];
  }

  /// Stable reordering of [items] that puts `a` before `b` for every pair
  /// `(a, b)` of [order], which has no contradictions, and of [wishes] as far
  /// as they agree with that and with each other.
  static List<Object> _respect(
      List<Object> items, Iterable<(Object, Object)> wishes,
      [Iterable<(Object, Object)> order = const []]) {
    Map<Object, Set<Object>> blockers(Iterable<(Object, Object)> pairs) {
      final result = {for (final i in items) i: <Object>{}};
      for (final (a, b) in pairs) {
        if (result.containsKey(a)) result[b]?.add(a);
      }
      return result;
    }

    final hard = blockers(order), soft = blockers(wishes);
    final rest = [...items];
    final result = <Object>[];
    while (rest.isNotEmpty) {
      final free = [
        for (final i in rest)
          if (!rest.any(hard[i]!.contains)) i
      ];
      final next = free.firstWhere((i) => !rest.any(soft[i]!.contains),
          orElse: () => free.first);
      rest.remove(next);
      result.add(next);
    }
    return result;
  }

  /// Gives sibling clusters the same left-to-right order in every layer.
  void _alignClusters(
      List<List<_Vertex>> layers, List<(Object, Object)> constraints) {
    final sums = <_Cluster, (double, int)>{};
    for (final layer in layers) {
      for (var i = 0; i < layer.length; i++) {
        for (_Cluster? c = layer[i].cluster; c != null; c = c.parent) {
          final (sum, n) = sums[c] ?? (0, 0);
          sums[c] = (sum + (i + 0.5) / layer.length, n + 1);
        }
      }
    }
    double mean(_Cluster c) => sums[c]!.$1 / sums[c]!.$2;
    final order = <(Object, Object)>[];
    final byParent = <_Cluster?, List<_Cluster>>{};
    for (final c in _clusters) {
      if (sums.containsKey(c)) (byParent[c.parent] ??= []).add(c);
    }
    for (final siblings in byParent.values) {
      final before = {for (var i = 0; i < siblings.length; i++) siblings[i]: i};
      siblings.sort((a, b) {
        final c = mean(a).compareTo(mean(b));
        return c != 0 ? c : before[a]!.compareTo(before[b]!);
      });
      final ordered = _respect(siblings, constraints);
      for (var i = 0; i < ordered.length; i++) {
        for (var j = i + 1; j < ordered.length; j++) {
          order.add((ordered[i], ordered[j]));
        }
      }
    }
    for (final layer in layers) {
      layer.setAll(
          0,
          _arrange(
              layer, null, (items, _) => _respect(items, constraints, order)));
    }
  }

  // ----------------------------------------------------------- coordinates

  /// Room around a bend; labels bring their own.
  static double _roomOf(_Vertex v) =>
      v.isBend && v.extent == EdgeInsets.zero ? _bendRoom : 0;

  void _assignX(List<List<_Vertex>> layers) {
    var count = 0;
    final index = <Object, int>{};
    for (final layer in layers) {
      for (final v in layer) {
        index[v] = count++;
      }
    }
    final used = [
      for (final c in _clusters)
        if (c.first <= c.last) c
    ];
    final right = <_Cluster, int>{};
    for (final c in used) {
      index[c] = count++;
      right[c] = count++;
    }
    final edges = <SimplexEdge>[];
    void apart(int a, int b, double distance, [int weight = 0]) =>
        edges.add((from: a, to: b, minLength: distance.ceil(), weight: weight));

    for (final c in used) {
      apart(index[c]!, right[c]!, leftToRight ? 0 : c.minWidth, 128);
      final p = c.parent;
      if (p != null) {
        apart(index[p]!, index[c]!, p.margin.left);
        apart(right[c]!, right[p]!, p.margin.right);
      }
    }
    // Room for the labels of edges between neighbours.
    final wide = <(_Vertex, _Vertex), double>{};
    for (final e in _edges) {
      if (e.from.layer != e.to.layer || e.label == null) continue;
      wide[(e.from, e.to)] =
          math.max(wide[(e.from, e.to)] ?? 0, e.label!.width + 24);
    }
    for (final layer in layers) {
      for (var i = 0; i < layer.length; i++) {
        final v = layer[i], x = index[v]!;
        if (v.cluster case final c?) {
          // A label above a line may come closer to the title.
          final near = leftToRight && v.isBend ? 8 : 0;
          apart(
              index[c]!, x, math.max(0, c.margin.left - near) + v.extent.left);
          apart(x, right[c]!, c.margin.right + v.extent.right);
        }
        if (i + 1 == layer.length) continue;
        final w = layer[i + 1];
        final gap = nodeGap + _roomOf(v) + _roomOf(w);
        apart(x, index[w]!,
            math.max(wide[(v, w)] ?? 0, gap) + v.extent.right + w.extent.left);
      }
      // Clusters keep their distance from all but the edges that leave them.
      for (final c in used) {
        final from = layer.indexWhere((v) => v.isIn(c));
        if (from < 0) continue;
        final to = layer.lastIndexWhere((v) => v.isIn(c));
        final before = layer
            .take(from)
            .toList()
            .reversed
            .where((v) => !v.touches(c))
            .firstOrNull;
        if (before != null) {
          final (a, b) = _siblings(before, layer[from])!;
          if (identical(b, c)) {
            a is _Cluster
                ? apart(right[a]!, index[c]!, clusterGap)
                : apart(index[before]!, index[c]!,
                    clusterGap + before.extent.right);
          }
        }
        final after =
            layer.skip(to + 1).where((v) => !v.touches(c)).firstOrNull;
        if (after != null) {
          final (a, b) = _siblings(layer[to], after)!;
          if (identical(a, c) && b is _Vertex) {
            apart(right[c]!, index[b]!, clusterGap + b.extent.left);
          }
        }
      }
    }
    final degree = <_Vertex, int>{};
    for (final e in _edges) {
      for (final v in [e.from, e.to]) {
        degree[v] = (degree[v] ?? 0) + 1;
      }
    }
    // Straightness: an extra node per link turns |x1 - x2| into two lengths.
    for (final layer in layers) {
      for (final v in layer) {
        for (final (w, weight) in v.below) {
          int kind(_Vertex v) => v.isBend
              ? 2
              : (degree[v] ?? 0) <= 1
                  ? 1
                  : 0;
          final factor = _straightness[kind(v)][kind(w)];
          final helper = count++;
          apart(helper, index[v]!, 0, weight * factor);
          apart(helper, index[w]!, 0, weight * factor);
        }
      }
    }
    final x = networkSimplex(count, edges, balance: Balance.centred);
    for (final layer in layers) {
      for (final v in layer) {
        v.x = x[index[v]!].toDouble();
      }
    }
    for (final c in used) {
      c.left = x[index[c]!].toDouble();
      c.right = x[right[c]!].toDouble();
    }
  }

  List<double> _assignY(List<List<_Vertex>> layers, double gap) {
    double above(_Vertex v) => v.extent.top;
    double below(_Vertex v) => v.extent.bottom;
    double most(Iterable<double> values) => values.fold(0, math.max);

    // How far each cluster reaches beyond its first and last layer.
    for (final c in _clusters.reversed) {
      if (c.first > c.last) continue;
      final inner = [
        for (final k in _clusters)
          if (identical(k.parent, c) && k.first <= k.last) k
      ];
      final top = layers[c.first].where((v) => v.isIn(c));
      final bottom = layers[c.last].where((v) => v.isIn(c));
      double reach(Iterable<_Vertex> edge, double margin,
              double Function(_Vertex) extent, Iterable<double> clusters) =>
          most([
            for (final v in edge)
              if (identical(v.cluster, c)) margin + extent(v),
            for (final inner in clusters) margin + inner,
          ]);
      c.reachUp = reach(top, c.margin.top, above, [
        for (final k in inner)
          if (k.first == c.first) k.reachUp
      ]);
      c.reachDown = reach(bottom, c.margin.bottom, below, [
        for (final k in inner)
          if (k.last == c.last) k.reachDown
      ]);
    }
    List<double> place() {
      final y = <double>[];
      for (var i = 0; i < layers.length; i++) {
        final up = most(layers[i].map(above));
        final clusterUp = most([
          for (final c in _clusters)
            if (c.first == i) c.reachUp
        ]);
        if (i == 0) {
          y.add(math.max(up, clusterUp));
          continue;
        }
        final down = most(layers[i - 1].map(below));
        final clusterDown = most([
          for (final c in _clusters)
            if (c.last == i - 1) c.reachDown
        ]);
        var distance = down + gap + up;
        if (clusterUp > 0 || clusterDown > 0) {
          distance = math.max(distance,
              math.max(down, clusterDown) + 8 + math.max(up, clusterUp));
        }
        y.add(y.last + distance);
      }
      return y;
    }

    var y = place();
    if (leftToRight) {
      // Here the title runs along the layers.
      for (final c in _clusters.reversed) {
        if (c.first > c.last) continue;
        final missing =
            c.minWidth - (y[c.last] + c.reachDown - y[c.first] + c.reachUp);
        if (missing <= 0) continue;
        for (_Cluster? k = c; k != null; k = k.parent) {
          if (k.first == c.first) k.reachUp += missing / 2;
          if (k.last == c.last) k.reachDown += missing / 2;
        }
      }
      y = place();
    }
    return y;
  }

  /// True when the straight line from [a] to [b] meets nothing on its way.
  bool _isFree(Offset a, Offset b, List<List<_Vertex>> layers, List<double> y,
      List<double> up, List<double> down, _Edge edge) {
    if (edge.bends.isEmpty) return true;
    double x(double at) => a.dx + (b.dx - a.dx) * (at - a.dy) / (b.dy - a.dy);
    bool meets(double left, double right, double top, double bottom) {
      final x1 = x(top), x2 = x(bottom);
      return math.max(x1, x2) > left - 6 && math.min(x1, x2) < right + 6;
    }

    for (final bend in edge.bends) {
      final layer = bend.layer;
      for (final v in layers[layer]) {
        // Other edges keep their place, too.
        if (identical(v, bend)) continue;
        if (meets(v.x - v.extent.left, v.x + v.extent.right,
            y[layer] - up[layer], y[layer] + down[layer])) {
          return false;
        }
      }
    }
    final low = math.min(a.dy, b.dy), high = math.max(a.dy, b.dy);
    for (final c in _clusters) {
      if (c.first > c.last || edge.from.isIn(c) || edge.to.isIn(c)) continue;
      final top = math.max(low, y[c.first] - c.reachUp);
      final bottom = math.min(high, y[c.last] + c.reachDown);
      if (top < bottom && meets(c.left, c.right, top, bottom)) return false;
    }
    return true;
  }

  // --------------------------------------------------------------- curves

  /// Shortest and smooth way through the nodes and bends of [chain], from top
  /// to bottom.
  (List<Offset>, List<Offset>) _curveAlong(
      List<_Vertex> chain,
      List<List<_Vertex>> layers,
      List<double> y,
      List<double> up,
      List<double> down) {
    final bands = <Band>[];
    for (var i = 0; i < chain.length; i++) {
      final v = chain[i], at = y[v.layer];
      final (left, right) = _roomAround(v, chain, i, layers);
      final top = i == 0 ? at : at - up[v.layer];
      if (i > 0) {
        bands.add((
          top: bands.last.bottom,
          bottom: top,
          left: double.negativeInfinity,
          right: double.infinity,
        ));
      }
      bands.add((
        top: top,
        bottom: i == chain.length - 1 ? at : at + down[v.layer],
        left: left,
        right: right,
      ));
    }
    Offset anchor(_Vertex v) => Offset(v.x, y[v.layer]) + v.lift;
    final path = shortestPath(anchor(chain.first), anchor(chain.last), bands);
    return (path, smoothPath(path, bands));
  }

  /// How far an edge may move to both sides where it passes [v], the one at
  /// [index] of [chain].
  (double, double) _roomAround(
      _Vertex v, List<_Vertex> chain, int index, List<List<_Vertex>> layers) {
    final layer = layers[v.layer];
    double edgeOf(_Vertex w, int side) {
      // The border of a cluster that the edge has nothing to do with.
      _Cluster? around;
      for (_Cluster? c = w.cluster; c != null; c = c.parent) {
        if (!chain.first.isIn(c) && !chain.last.isIn(c)) around = c;
      }
      if (around != null) {
        return side < 0 ? around.right + 4 : around.left - 4;
      }
      final own = side < 0
          ? w.taken?.$2 ?? w.x + w.extent.right
          : w.taken?.$1 ?? w.x - w.extent.left;
      return own - side * (w.isBend ? 4 : nodeGap / 2);
    }

    double limit(int side) {
      for (var i = v.position + side; i >= 0 && i < layer.length; i += side) {
        final w = layer[i];
        if (w.isBend && w.extent == EdgeInsets.zero && _crosses(v, w)) continue;
        return edgeOf(w, side);
      }
      return side < 0 ? double.negativeInfinity : double.infinity;
    }

    final label = v.isBend ? v.extent : EdgeInsets.zero;
    final left = math.min(limit(-1) + label.left, v.x - 4);
    final right = math.max(limit(1) - label.right, v.x + 4);
    return (left, right);
  }

  /// Whether the edges through [v] and [w] change sides close to here.
  static bool _crosses(_Vertex v, _Vertex w) {
    final side = (v.position - w.position).sign;
    for (final up in [true, false]) {
      var a = v, b = w;
      for (var step = 0; step < 2; step++) {
        final x = up ? a.above : a.below, y = up ? b.above : b.below;
        if (!a.isBend && step > 0 || !b.isBend && step > 0) break;
        if (x.length != 1 || y.length != 1) break;
        a = x.single.$1;
        b = y.single.$1;
        final now = (a.position - b.position).sign;
        if (now == 0) break;
        if (now != side) return true;
      }
    }
    return false;
  }

  /// Moves [label] next to the [curve] that it belongs to.
  Rect _besideCurve(Rect label, List<Offset> curve) {
    final reached = _reachOf(curve, label.top, label.bottom);
    if (reached == null) return label;
    return Rect.fromLTWH(
        leftToRight ? reached.$1 - label.width - 2 : reached.$2 + 2,
        label.top,
        label.width,
        label.height);
  }

  /// Leftmost and rightmost place of [curve] between [top] and [bottom].
  static (double, double)? _reachOf(
      List<Offset> curve, double top, double bottom) {
    (double, double)? result;
    for (var i = 0; i + 3 < curve.length; i += 3) {
      for (var k = 0; k <= 32; k++) {
        final p = curvePoint(curve, i, k / 32);
        if (p.dy < top || p.dy > bottom) continue;
        result = result == null
            ? (p.dx, p.dx)
            : (math.min(result.$1, p.dx), math.max(result.$2, p.dx));
      }
    }
    return result;
  }

  /// The border of a cluster whose [ports] stand on it where they are farther
  /// out than all that is [inside]. At a corner the border of the other side
  /// passes beside them.
  Rect _throughPorts(
      Rect border, Rect? inside, List<Offset> ports, double minWidth) {
    const aside = 18.0;
    final xs = ports.map((p) => p.dx), ys = ports.map((p) => p.dy);
    final left = xs.reduce(math.min), right = xs.reduce(math.max);
    final top = ys.reduce(math.min), bottom = ys.reduce(math.max);
    final onTop = inside == null || top < inside.top;
    final onBottom = inside == null || bottom > inside.bottom;
    // A single row of ports has the border on one side only.
    final oneRow = inside == null && top == bottom;
    final newTop = onTop && !(oneRow && !leftToRight) ? top : border.top;
    final newBottom =
        onBottom && !(oneRow && leftToRight) ? bottom : border.bottom;

    bool atCorner(double x) => ports.any((p) =>
        p.dx == x && (onTop && p.dy == top || onBottom && p.dy == bottom));
    var newLeft = border.left, newRight = border.right;
    if (left < right || inside != null) {
      if (inside == null || left < inside.left) {
        newLeft = atCorner(left) ? left - aside : left;
      }
      if (inside == null || right > inside.right) {
        newRight = atCorner(right) ? right + aside : right;
      }
    }
    if (!leftToRight) newRight = math.max(newRight, newLeft + minWidth);
    return Rect.fromLTRB(newLeft, newTop, newRight, newBottom);
  }

  // --------------------------------------------------------------- result

  ClusterLayout _result(List<List<_Vertex>> layers, List<double> y) {
    Offset turn(Offset p) => leftToRight ? Offset(p.dy, p.dx) : p;
    Rect turnRect(Rect r) =>
        Rect.fromPoints(turn(r.topLeft), turn(r.bottomRight));
    final up = [
      for (final l in layers) l.fold(0.0, (m, v) => math.max(m, v.extent.top))
    ];
    final down = [
      for (final l in layers)
        l.fold(0.0, (m, v) => math.max(m, v.extent.bottom))
    ];

    final reach = down;
    Offset anchor(_Vertex v) => Offset(v.x, y[v.layer]) + v.lift;
    // Edges without bends between the same nodes are spread apart.
    final parallel = <(_Vertex, _Vertex), List<_Edge>>{};
    for (final e in _edges) {
      if (e.bends.isNotEmpty || identical(e.from, e.to)) continue;
      final key = parallel.containsKey((e.to, e.from))
          ? (e.to, e.from)
          : (e.from, e.to);
      (parallel[key] ??= []).add(e);
    }
    final spread = <_Edge, double>{
      for (final group in parallel.values)
        for (var i = 0; i < group.length; i++)
          group[i]: (i - (group.length - 1) / 2) * 16
    };

    final routes = <List<Offset>>[];
    final curves = <List<Offset>?>[];
    final corners = <List<Offset>?>[];
    final labels = <Rect?>[];
    for (final e in _edges) {
      final a = anchor(e.from), b = anchor(e.to);
      final points = [a];
      Rect? label;
      List<Offset>? curve, corner;
      if (e.from.layer == e.to.layer) {
        final low = math.min(e.from.position, e.to.position);
        final blocked = (e.from.position - e.to.position).abs() > 1 &&
            layers[e.from.layer]
                .skip(low + 1)
                .take((e.from.position - e.to.position).abs() - 1)
                .any((v) => !v.isBend);
        final shift = spread[e] ?? 0;
        final top = blocked ? a.dy - up[e.from.layer] - 12 : a.dy + shift;
        if (top != a.dy) {
          points
            ..add(Offset(a.dx + (b.dx - a.dx) * 0.3, top))
            ..add(Offset(a.dx + (b.dx - a.dx) * 0.7, top));
        }
        if (e.label case final size?) {
          final from =
              math.min(a.dx + e.from.extent.right, b.dx + e.to.extent.right);
          final to =
              math.max(a.dx - e.from.extent.left, b.dx - e.to.extent.left);
          label = Rect.fromLTWH(
              (from + to - size.width) / 2,
              e.labelOnLine ? top - size.height / 2 : top - size.height - 2,
              size.width,
              size.height);
        }
      } else {
        final straight =
            e.labelBend == null && _isFree(a, b, layers, y, up, down, e);
        for (final bend in straight ? const <_Vertex>[] : e.bends) {
          final p = anchor(bend);
          final downwards = e.from.layer < e.to.layer;
          // Pass tall layers straight.
          final before = up[bend.layer], after = down[bend.layer];
          if (before + after > 24) {
            final first = p.translate(0, -before), last = p.translate(0, after);
            points.addAll(downwards ? [first, last] : [last, first]);
          } else {
            points.add(p);
          }
          if (identical(bend, e.labelBend)) {
            final size = e.label!;
            label = Rect.fromLTWH(
                e.labelOnLine
                    ? p.dx - size.width / 2
                    : leftToRight
                        ? p.dx - size.width - 2
                        : p.dx + 2,
                p.dy - size.height / 2,
                size.width,
                size.height);
          }
        }
        final shift = spread[e] ?? 0;
        if (shift != 0) {
          points
            ..add(Offset.lerp(a, b, 0.35)!.translate(shift, 0))
            ..add(Offset.lerp(a, b, 0.65)!.translate(shift, 0));
        } else {
          final down = e.from.layer < e.to.layer;
          final chain = [e.from, ...e.bends, e.to];
          (corner, curve) = _curveAlong(
              down ? chain : chain.reversed.toList(), layers, y, up, reach);
          if (label != null && !e.labelOnLine) {
            label = _besideCurve(label, curve);
          }
          for (final bend in e.bends) {
            final at = y[bend.layer];
            final reached = _reachOf(
                curve, at - up[bend.layer] - 1, at + reach[bend.layer] + 1);
            if (reached == null) continue;
            bend.taken = (
              reached.$1 - bend.extent.left,
              reached.$2 + bend.extent.right,
            );
          }
          if (!down) {
            curve = curve.reversed.toList();
            corner = corner.reversed.toList();
          }
        }
      }
      points.add(b);
      routes.add([for (final p in points) turn(p)]);
      curves.add(curve?.map(turn).toList());
      corners.add(corner?.map(turn).toList());
      labels.add(label == null ? null : turnRect(label));
    }

    final nodes = [for (final v in _nodes) turn(anchor(v))];
    final clusters = [
      for (final c in _clusters)
        c.first > c.last
            ? Rect.zero
            : Rect.fromLTRB(c.left, y[c.first] - c.reachUp, c.right,
                y[c.last] + c.reachDown)
    ];
    final whole = [...clusters];
    // Inner clusters come after the outer ones.
    for (var i = _clusters.length - 1; i >= 0; i--) {
      final c = _clusters[i];
      final own = _nodes.where((v) => identical(v.cluster, c));
      final ports = [
        for (final v in own)
          if (v.isPort) anchor(v)
      ];
      if (ports.isEmpty) continue;
      Rect? inside;
      void add(Rect r) => inside = inside?.expandToInclude(r) ?? r;
      for (final v in own) {
        if (v.isPort) continue;
        final p = anchor(v);
        add(Rect.fromLTRB(p.dx - v.extent.left, p.dy - v.extent.top,
            p.dx + v.extent.right, p.dy + v.extent.bottom));
      }
      for (var k = 0; k < _clusters.length; k++) {
        if (identical(_clusters[k].parent, c) && clusters[k] != Rect.zero) {
          add(clusters[k]);
        }
      }
      clusters[i] = _throughPorts(clusters[i], inside, ports, c.minWidth);
    }
    for (var i = 0; i < clusters.length; i++) {
      if (clusters[i] != Rect.zero) clusters[i] = turnRect(clusters[i]);
    }

    Rect? bounds;
    void include(Rect r) => bounds = bounds?.expandToInclude(r) ?? r;
    for (final v in _nodes) {
      final p = anchor(v);
      include(turnRect(Rect.fromLTRB(p.dx - v.extent.left, p.dy - v.extent.top,
          p.dx + v.extent.right, p.dy + v.extent.bottom)));
    }
    for (final c in whole) {
      if (c != Rect.zero) include(turnRect(c));
    }
    for (final l in labels) {
      if (l != null) include(l);
    }
    for (var i = 0; i < routes.length; i++) {
      for (final p in curves[i] ?? routes[i]) {
        include(Rect.fromCenter(center: p, width: 0, height: 0));
      }
    }
    return ClusterLayout(
        nodes, clusters, routes, curves, corners, labels, bounds ?? Rect.zero);
  }
}

/// `layer[to] >= layer[from] + length + lift`. When turned around, the lift
/// changes its sign.
typedef _Span = ({int from, int to, int length, int lift, int weight});

class _Cluster {
  final _Cluster? parent;
  final EdgeInsets margin;
  final double minWidth;

  /// Layers covered by the content.
  int first = 1 << 30;
  int last = -1;

  double left = 0;
  double right = 0;
  double reachUp = 0;
  double reachDown = 0;

  _Cluster(this.parent, this.margin, this.minWidth);

  /// The outermost cluster around this one.
  _Cluster get top => parent?.top ?? this;
}

class _Cells {
  final layers = <List<Cell>>[];
  final all = <(Object, int), Cell>{};

  Cell at(Object item, int layer) => all[(item, layer)]!;

  /// The cells of a closed cluster.
  List<Cell> layersOf(Object cluster) {
    final c = cluster as _Cluster;
    return [for (var y = c.first; y <= c.last; y++) at(c, y)];
  }
}

class _Vertex {
  final EdgeInsets extent;
  final _Cluster? cluster;

  /// The border of its cluster may run through a port.
  final bool isPort;

  /// Distance of the anchor from the middle of the place in the layer.
  final Offset lift;

  /// Stands for an edge passing the layer, not for a node.
  final bool isBend;

  int layer = 0;
  int position = 0;
  double x = 0;

  /// Room that the finished curve through this bend takes, with its label.
  (double, double)? taken;
  final above = <(_Vertex, int)>[];
  final below = <(_Vertex, int)>[];

  /// Nodes of the same layer that belong to the right of this one.
  final besides = <_Vertex>[];

  /// Ends of the edge that bends here.
  final (_Vertex, _Vertex)? ends;

  _Vertex(this.extent, this.cluster,
      {this.isPort = false,
      this.lift = Offset.zero,
      this.isBend = false,
      this.ends});

  /// Whether the edge that bends here has an end in [c].
  bool touches(_Cluster c) =>
      ends != null && (ends!.$1.isIn(c) || ends!.$2.isIn(c));

  _Cluster? get outermost => cluster?.top;

  bool isIn(_Cluster? c) {
    if (c == null) return true;
    for (_Cluster? k = cluster; k != null; k = k.parent) {
      if (identical(k, c)) return true;
    }
    return false;
  }

  /// This node, or the cluster holding it, as a direct child of [level].
  Object itemIn(_Cluster? level) {
    Object item = this;
    for (_Cluster? c = cluster; !identical(c, level); c = c.parent) {
      item = c!;
    }
    return item;
  }

  void link(_Vertex lower, int weight) {
    below.add((lower, weight));
    lower.above.add((this, weight));
  }
}

class _Edge {
  final _Vertex from;
  final _Vertex to;
  final int length;
  final int weight;
  final bool sameLayer;
  final Size? label;
  final bool labelOnLine;
  final bends = <_Vertex>[];
  _Vertex? labelBend;

  _Edge(this.from, this.to, this.length, this.weight, this.sameLayer,
      this.label, this.labelOnLine);
}

/// Importance of straight links between nodes with several links, nodes with
/// a single one, and bends.
const _straightness = [
  [1, 1, 1],
  [1, 2, 2],
  [1, 2, 4],
];

/// Room on both sides of a bend, besides the gap between nodes.
const _bendRoom = 9.0;
