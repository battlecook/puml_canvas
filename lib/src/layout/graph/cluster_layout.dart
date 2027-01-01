import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'network_simplex.dart';

/// Where a node sits in its cluster.
enum NodePlacement {
  inside,

  /// On the edge of the cluster where links enter.
  entry,

  /// On the edge of the cluster where links leave.
  exit,
}

/// Placement of everything added to a [ClusterGraph], by index.
class ClusterLayout {
  /// Anchor point of every node.
  final List<Offset> nodes;
  final List<Rect> clusters;

  /// Way points of every edge from anchor to anchor.
  final List<List<Offset>> edges;

  /// Label area of every edge that has a label.
  final List<Rect?> labels;
  final Rect bounds;

  const ClusterLayout(
      this.nodes, this.clusters, this.edges, this.labels, this.bounds);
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
    NodePlacement placement = NodePlacement.inside,
  }) {
    _nodes.add(_Vertex(
      leftToRight
          ? EdgeInsets.fromLTRB(
              extent.top, extent.left, extent.bottom, extent.right)
          : extent,
      cluster == null ? null : _clusters[cluster],
      placement,
    ));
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
    for (final e in links) {
      if (!e.sameLayer) continue;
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

    for (final e in links) {
      if (!e.sameLayer) below(e.from, e.to, e.length * scale, e.weight);
    }
    // Entry and exit nodes surround the other content of their cluster.
    for (final v in nodes) {
      if (v.placement == NodePlacement.inside || v.cluster != level) continue;
      for (final w in nodes) {
        if (w.placement == v.placement) continue;
        v.placement == NodePlacement.entry
            ? below(v, w, scale, 0)
            : below(w, v, scale, 0);
      }
    }
    final edges = _withoutCycles(index.length, wanted);
    final layer = networkSimplex(index.length, edges);

    final part = List.generate(index.length, (i) => i);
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
    for (final e in _edges) {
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
          _passing(a, b, layer),
          NodePlacement.inside,
          isBend: true,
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
        final filler =
            _Vertex(EdgeInsets.zero, c, NodePlacement.inside, isBend: true)
              ..layer = layer;
        above?.link(filler, 1);
        layers[layer].add(above = filler);
      }
    }
    return layers;
  }

  /// Cluster in which the edge from [a] down to [b] passes [layer]: it leaves
  /// the clusters of [a] at their bottom and enters those of [b] at the top.
  _Cluster? _passing(_Vertex a, _Vertex b, int layer) {
    for (_Cluster? c = a.cluster; c != null; c = c.parent) {
      if (b.isIn(c) || layer <= c.last) return c;
    }
    for (_Cluster? c = b.cluster; c != null; c = c.parent) {
      if (layer >= c.first) return c;
    }
    return null;
  }

  // ------------------------------------------------------------- ordering

  void _orderLayers(List<List<_Vertex>> layers) {
    // Start in reading order, one connected part after the other.
    final seen = <_Vertex>{};
    final order = List.generate(layers.length, (_) => <_Vertex>[]);
    final part = <_Vertex, int>{};
    var parts = 0;
    final groups = {
      for (final nodes in _together)
        for (final v in nodes) v: nodes
    };
    // To the right, the content of clusters keeps the order of the source.
    final inClusters =
        leftToRight ? const <_Cluster, List<_Vertex>>{} : _contentOrder(groups);
    void visit(_Vertex start) {
      if (seen.contains(start)) return;
      parts++;
      final stack = [start];
      while (stack.isNotEmpty) {
        final next = stack.removeLast();
        if (seen.contains(next)) continue;
        final inside = next.isBend ? null : inClusters[next.outermost];
        for (final v in inside ?? [next]) {
          if (!seen.add(v)) continue;
          order[v.layer].add(v);
          part[v] = parts;
          stack
            ..addAll(v.above.map((l) => l.$1).toList().reversed)
            ..addAll(v.below.map((l) => l.$1).toList().reversed)
            ..addAll(v.besides.reversed);
        }
      }
    }

    _leading.forEach(visit);
    // What is in no cluster comes before the clusters.
    final all = [
      ..._nodes.where((v) => v.cluster == null),
      ..._nodes.where((v) => v.cluster != null),
      for (final layer in layers) ...layer.where((v) => v.isBend),
    ];
    final tops = _topsOfParts(all);
    for (final v in all) {
      if (seen.contains(v)) continue;
      groups[v]?.forEach(visit);
      visit(tops[v]!);
      visit(v);
    }
    if (leftToRight) _reverseParts(order, part);
    for (var i = 0; i < layers.length; i++) {
      layers[i].setAll(0, order[i]);
    }

    final constraints = <(Object, Object)>[];
    for (final v in _nodes) {
      for (final w in v.besides) {
        final pair = _siblings(v, w);
        if (pair != null) constraints.add(pair);
      }
    }
    void settle() {
      _alignClusters(layers, constraints);
      for (final layer in layers) {
        _number(layer);
      }
    }

    settle();
    var best = [
      for (final l in layers) [...l]
    ];
    var bestCrossings = _crossings(layers);
    if (bestCrossings > 0 && inClusters.isNotEmpty) {
      // Clusters keep their place when moving their content is enough.
      final fixed = [...constraints];
      for (final layer in layers) {
        final items = {for (final v in layer) v.itemIn(null)}.toList();
        for (var i = 1; i < items.length; i++) {
          fixed.add((items[i - 1], items[i]));
        }
      }
      for (var pass = 0; pass < 4 && bestCrossings > 0; pass++) {
        final down = pass.isEven;
        for (var k = 1; k < layers.length; k++) {
          _sortByNeighbours(
              layers[down ? k : layers.length - 1 - k], down, fixed);
        }
        settle();
        if (_crossings(layers) > 0) continue;
        bestCrossings = 0;
        best = [
          for (final l in layers) [...l]
        ];
      }
      for (var i = 0; i < layers.length; i++) {
        layers[i].setAll(0, best[i]);
        _number(layers[i]);
      }
    }
    for (var pass = 0; pass < 16 && bestCrossings > 0; pass++) {
      final down = pass.isEven;
      for (var k = 1; k < layers.length; k++) {
        final layer = layers[down ? k : layers.length - 1 - k];
        _sortByNeighbours(layer, down, constraints);
      }
      settle();
      _swapNeighbours(layers);
      final crossings = _crossings(layers);
      if (crossings < bestCrossings) {
        bestCrossings = crossings;
        best = [
          for (final l in layers) [...l]
        ];
      }
    }
    for (var i = 0; i < layers.length; i++) {
      layers[i].setAll(0, best[i]);
      _number(layers[i]);
    }
  }

  /// For every vertex the first one of its connected part with nothing above.
  static Map<_Vertex, _Vertex> _topsOfParts(List<_Vertex> all) {
    final members = <_Cluster, List<_Vertex>>{};
    for (final v in all) {
      if (v.outermost case final c?) (members[c] ??= []).add(v);
    }
    final place = {for (var i = 0; i < all.length; i++) all[i]: i};
    final tops = <_Vertex, _Vertex>{};
    for (final start in all) {
      if (tops.containsKey(start)) continue;
      final found = <_Vertex>{};
      final stack = [start];
      while (stack.isNotEmpty) {
        final v = stack.removeLast();
        if (!found.add(v)) continue;
        stack
          ..addAll(v.above.map((l) => l.$1))
          ..addAll(v.below.map((l) => l.$1))
          ..addAll(v.besides)
          ..addAll(members.remove(v.outermost) ?? const []);
      }
      var top = start;
      for (final v in found) {
        if (v.above.isNotEmpty) continue;
        if (top.above.isNotEmpty || place[v]! < place[top]!) top = v;
      }
      for (final v in found) {
        tops[v] = top;
      }
    }
    return tops;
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
    List<_Vertex> contentOf(_Cluster c) {
      final result = <_Vertex>[];
      late final void Function(_Vertex) visit;
      visit = (start) {
        final stack = [start];
        while (stack.isNotEmpty) {
          final v = stack.removeLast();
          if (!identical(v.cluster, c) || !found.add(v)) continue;
          result.add(v);
          stack
            ..addAll(v.below.map((l) => l.$1).toList().reversed)
            ..addAll(v.besides.reversed);
        }
      };
      final mine = own[c] ?? const <_Vertex>[];
      bool starts(_Vertex v) =>
          v.above.every((l) => !identical(l.$1.cluster, c));
      for (final v in mine.reversed) {
        final group = groups[v];
        if (group == null) {
          if (starts(v)) visit(v);
        } else if (identical(group.first, v)) {
          group.forEach(visit);
        }
      }
      mine.reversed.forEach(visit);
      for (final k in (inner[c] ?? const <_Cluster>[]).reversed) {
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
  void _reverseParts(List<List<_Vertex>> order, Map<_Vertex, int> part) {
    final parent = <int, int>{};
    int find(int p) {
      while (parent[p] != null) {
        p = parent[p]!;
      }
      return p;
    }

    void join(int a, int b) {
      a = find(a);
      b = find(b);
      if (a != b) parent[math.max(a, b)] = math.min(a, b);
    }

    final firstIn = <_Cluster, int>{};
    for (final v in _nodes) {
      var top = v.cluster;
      if (top == null) continue;
      while (top!.parent != null) {
        top = top.parent;
      }
      join(firstIn.putIfAbsent(top, () => part[v]!), part[v]!);
    }
    for (final nodes in _together) {
      for (final v in nodes.skip(1)) {
        join(part[nodes.first]!, part[v]!);
      }
    }
    // Parts without clusters count as the first ones.
    final clustered = {for (final p in firstIn.values) find(p)};
    int rank(int p) => clustered.contains(p) ? p + part.length : p;
    for (final layer in order) {
      final groups = <int, List<_Vertex>>{};
      for (final v in layer) {
        (groups[find(part[v]!)] ??= []).add(v);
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
    _Cluster? common = v.cluster;
    while (common != null && !w.isIn(common)) {
      common = common.parent;
    }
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

  void _sortByNeighbours(
      List<_Vertex> layer, bool down, List<(Object, Object)> constraints) {
    final keys = <_Vertex, double>{};
    for (final v in layer) {
      final links = down ? v.above : v.below;
      if (links.isEmpty) continue;
      final p = [for (final l in links) l.$1.position]..sort();
      final m = p.length ~/ 2;
      keys[v] = p.length.isOdd ? p[m].toDouble() : (p[m - 1] + p[m]) / 2;
    }
    for (final v in layer) {
      for (final w in v.besides) {
        if (keys[v] case final k? when !keys.containsKey(w)) {
          keys[w] = k + 0.01;
        } else if (keys[w] case final k? when !keys.containsKey(v)) {
          keys[v] = k - 0.01;
        }
      }
    }
    final sorted = _arrange(layer, null, (items, groups) {
      final itemKeys = <Object, double>{};
      for (final item in items) {
        final known = [
          for (final v in groups[item]!)
            if (keys[v] case final k?) k
        ];
        if (known.isNotEmpty) {
          itemKeys[item] = known.reduce((a, b) => a + b) / known.length;
        }
      }
      // Items without neighbours stay in their place.
      final movable = items.where(itemKeys.containsKey).toList();
      final before = {for (var i = 0; i < movable.length; i++) movable[i]: i};
      movable.sort((a, b) {
        final c = itemKeys[a]!.compareTo(itemKeys[b]!);
        return c != 0 ? c : before[a]!.compareTo(before[b]!);
      });
      var next = 0;
      final merged = [
        for (final i in items) itemKeys.containsKey(i) ? movable[next++] : i
      ];
      return _respect(merged, constraints);
    });
    layer.setAll(0, sorted);
    _number(layer);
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

  static int _crossings(List<List<_Vertex>> layers) {
    var total = 0;
    for (final layer in layers) {
      final ends = <int>[];
      for (final v in layer) {
        final targets = [for (final l in v.below) l.$1.position];
        for (final t in targets) {
          for (final e in ends) {
            if (e > t) total++;
          }
        }
        ends.addAll(targets);
      }
    }
    return total;
  }

  /// Exchanges adjacent nodes of the same cluster while that helps.
  static void _swapNeighbours(List<List<_Vertex>> layers) {
    int cost(_Vertex a, _Vertex b) {
      var n = 0;
      for (final (x, y) in [(a.above, b.above), (a.below, b.below)]) {
        for (final p in x) {
          for (final q in y) {
            if (p.$1.position > q.$1.position) n++;
          }
        }
      }
      return n;
    }

    for (var pass = 0; pass < 8; pass++) {
      var changed = false;
      for (final layer in layers) {
        for (var i = 0; i + 1 < layer.length; i++) {
          final a = layer[i], b = layer[i + 1];
          if (!identical(a.cluster, b.cluster) ||
              a.besides.isNotEmpty ||
              b.besides.isNotEmpty ||
              layer
                  .any((v) => v.besides.contains(a) || v.besides.contains(b))) {
            continue;
          }
          if (cost(b, a) < cost(a, b)) {
            layer[i] = b..position = i;
            layer[i + 1] = a..position = i + 1;
            changed = true;
          }
        }
      }
      if (!changed) break;
    }
  }

  // ----------------------------------------------------------- coordinates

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
        final pair = _siblings(v, w);
        if (pair == null) continue;
        final (a, b) = pair;
        final gap = math.max(
            wide[(v, w)] ?? 0,
            a is _Cluster || b is _Cluster
                ? clusterGap
                : v.isBend && w.isBend
                    ? math.min(nodeGap, 10.0)
                    : nodeGap);
        apart(
          a is _Cluster ? right[a]! : x,
          index[b]!,
          gap +
              (a is _Vertex ? a.extent.right : 0) +
              (b is _Vertex ? b.extent.left : 0),
        );
      }
    }
    // Straightness: an extra node per link turns |x1 - x2| into two lengths.
    for (final layer in layers) {
      for (final v in layer) {
        for (final (w, weight) in v.below) {
          final factor = v.isBend && w.isBend
              ? 8
              : v.isBend || w.isBend
                  ? 2
                  : 1;
          final helper = count++;
          apart(helper, index[v]!, 0, weight * factor);
          apart(helper, index[w]!, 0, weight * factor);
        }
      }
    }
    final x = networkSimplex(count, edges, balance: true);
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
      final entries = top.any(
          (v) => identical(v.cluster, c) && v.placement == NodePlacement.entry);
      final exits = bottom.any(
          (v) => identical(v.cluster, c) && v.placement == NodePlacement.exit);
      c.reachUp = entries
          ? 0
          : c.margin.top +
              most([
                ...top.where((v) => identical(v.cluster, c)).map(above),
                for (final k in inner)
                  if (k.first == c.first) k.reachUp
              ]);
      c.reachDown = exits
          ? 0
          : c.margin.bottom +
              most([
                ...bottom.where((v) => identical(v.cluster, c)).map(below),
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

    Offset anchor(_Vertex v) => Offset(v.x, y[v.layer]);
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
    final labels = <Rect?>[];
    for (final e in _edges) {
      final a = anchor(e.from), b = anchor(e.to);
      final points = [a];
      Rect? label;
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
        }
      }
      points.add(b);
      routes.add([for (final p in points) turn(p)]);
      labels.add(label == null ? null : turnRect(label));
    }

    final nodes = [for (final v in _nodes) turn(anchor(v))];
    final clusters = [
      for (final c in _clusters)
        c.first > c.last
            ? Rect.zero
            : turnRect(Rect.fromLTRB(c.left, y[c.first] - c.reachUp, c.right,
                y[c.last] + c.reachDown))
    ];
    Rect? bounds;
    void include(Rect r) => bounds = bounds?.expandToInclude(r) ?? r;
    for (final v in _nodes) {
      final p = anchor(v);
      include(turnRect(Rect.fromLTRB(p.dx - v.extent.left, p.dy - v.extent.top,
          p.dx + v.extent.right, p.dy + v.extent.bottom)));
    }
    for (final c in clusters) {
      if (c != Rect.zero) include(c);
    }
    for (final l in labels) {
      if (l != null) include(l);
    }
    for (final route in routes) {
      for (final p in route) {
        include(Rect.fromCenter(center: p, width: 0, height: 0));
      }
    }
    return ClusterLayout(nodes, clusters, routes, labels, bounds ?? Rect.zero);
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
}

class _Vertex {
  final EdgeInsets extent;
  final _Cluster? cluster;
  final NodePlacement placement;

  /// Stands for an edge passing the layer, not for a node.
  final bool isBend;

  int layer = 0;
  int position = 0;
  double x = 0;
  final above = <(_Vertex, int)>[];
  final below = <(_Vertex, int)>[];

  /// Nodes of the same layer that belong to the right of this one.
  final besides = <_Vertex>[];

  _Vertex(this.extent, this.cluster, this.placement, {this.isBend = false});

  _Cluster? get outermost {
    var c = cluster;
    while (c?.parent != null) {
      c = c!.parent;
    }
    return c;
  }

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
