import 'dart:math' as math;

/// `rank[to] - rank[from] >= minLength`, costing [weight] per unit of length.
typedef SimplexEdge = ({int from, int to, int minLength, int weight});

enum Balance {
  none,

  /// In the middle of their range.
  centred,

  /// On the rank of their range with the fewest nodes.
  evenRanks,
}

/// Assigns integer ranks to [nodeCount] nodes that satisfy every edge and
/// minimise the total weighted edge length (Gansner et al., "A Technique for
/// Drawing Directed Graphs"). The edges must form an acyclic graph.
///
/// [balance] places the nodes that could move at no cost. The lowest rank of the result is 0.
List<int> networkSimplex(int nodeCount, List<SimplexEdge> edges,
    {Balance balance = Balance.none}) {
  if (nodeCount == 0) return const [];
  return (_NetworkSimplex(nodeCount, edges)..solve(balance)).rank;
}

class _NetworkSimplex {
  final int n;
  final List<SimplexEdge> edges;
  final List<int> rank;
  final List<List<int>> _incident;

  /// Tree edges; `_parentEdge[v]` leads from v towards the root.
  late final List<bool> _inTree = List.filled(edges.length, false);
  late final List<int> _parentEdge = List.filled(n, -1);
  late final List<int> _low = List.filled(n, 0);
  late final List<int> _lim = List.filled(n, 0);
  late final List<int> _subtreeFlow = List.filled(n, 0);
  late final List<int> _netFlow = List.filled(n, 0);

  _NetworkSimplex(int nodeCount, List<SimplexEdge> input)
      : n = nodeCount + 1,
        edges = [...input],
        rank = List.filled(nodeCount + 1, 0, growable: true),
        _incident = List.generate(nodeCount + 1, (_) => []) {
    // One extra node ties unconnected components together at no cost.
    final group = List.generate(nodeCount, (i) => i);
    int find(int v) {
      while (group[v] != v) {
        v = group[v] = group[group[v]];
      }
      return v;
    }

    for (final e in input) {
      group[find(e.from)] = find(e.to);
    }
    final hasIncoming = List.filled(nodeCount, false);
    for (final e in input) {
      hasIncoming[e.to] = true;
    }
    final seen = <int>{};
    for (var v = 0; v < nodeCount; v++) {
      if (!hasIncoming[v] && seen.add(find(v))) {
        edges.add((from: nodeCount, to: v, minLength: 0, weight: 0));
      }
    }
    for (var i = 0; i < edges.length; i++) {
      final e = edges[i];
      _incident[e.from].add(i);
      _incident[e.to].add(i);
      _netFlow[e.from] += e.weight;
      _netFlow[e.to] -= e.weight;
    }
  }

  int _slack(SimplexEdge e) => rank[e.to] - rank[e.from] - e.minLength;

  void solve(Balance balance) {
    _longestPath();
    _tightTree();
    _index();
    final maxPivots = math.max(500, n * 20);
    var cursor = 0;
    for (var pivot = 0; pivot < maxPivots; pivot++) {
      // Continue where the last search stopped, to spread the pivots.
      int? leaving;
      for (var k = 0; k < n; k++) {
        final v = (cursor + k) % n;
        if (_parentEdge[v] >= 0 && _cutValue(v) < 0) {
          leaving = v;
          cursor = v + 1;
          break;
        }
      }
      if (leaving == null) break;
      final entering = _entering(leaving);
      if (entering < 0) break;
      _shift(leaving, _slack(edges[entering]));
      _inTree[_parentEdge[leaving]] = false;
      _inTree[entering] = true;
      _index();
    }
    if (balance == Balance.evenRanks) _even();
    if (balance == Balance.centred) {
      for (var v = 0; v < n; v++) {
        if (_parentEdge[v] < 0 || _cutValue(v) != 0) continue;
        final e = _entering(v);
        if (e < 0) continue;
        final slack = _slack(edges[e]);
        if (slack > 1) _shift(v, slack ~/ 2);
      }
    }
    final base = rank.take(n - 1).reduce(math.min);
    rank.removeLast();
    for (var v = 0; v < rank.length; v++) {
      rank[v] -= base;
    }
  }

  void _even() {
    final count = <int, int>{};
    for (var v = 0; v < n - 1; v++) {
      count[rank[v]] = (count[rank[v]] ?? 0) + 1;
    }
    for (var v = 0; v < n - 1; v++) {
      if (_netFlow[v] != 0) continue;
      int? low, high;
      for (final k in _incident[v]) {
        final e = edges[k];
        if (e.from == n - 1) continue;
        if (e.to == v) {
          low = math.max(
              low ?? rank[e.from] + e.minLength, rank[e.from] + e.minLength);
        } else {
          high = math.min(
              high ?? rank[e.to] - e.minLength, rank[e.to] - e.minLength);
        }
      }
      if (low == null || high == null) continue;
      var best = low;
      for (var r = low + 1; r <= high; r++) {
        if ((count[r] ?? 0) < (count[best] ?? 0)) best = r;
      }
      count[rank[v]] = count[rank[v]]! - 1;
      count[best] = (count[best] ?? 0) + 1;
      rank[v] = best;
    }
  }

  void _longestPath() {
    final pending = List.filled(n, 0);
    for (final e in edges) {
      pending[e.to]++;
    }
    final queue = [
      for (var v = 0; v < n; v++)
        if (pending[v] == 0) v
    ];
    for (var i = 0; i < queue.length; i++) {
      final v = queue[i];
      for (final k in _incident[v]) {
        final e = edges[k];
        if (e.from != v) continue;
        rank[e.to] = math.max(rank[e.to], rank[v] + e.minLength);
        if (--pending[e.to] == 0) queue.add(e.to);
      }
    }
    assert(queue.length == n, 'network simplex needs an acyclic graph');
  }

  void _tightTree() {
    final reached = List.filled(n, false);
    final members = <int>[];
    void grow(int start) {
      reached[start] = true;
      members.add(start);
      final stack = [start];
      while (stack.isNotEmpty) {
        final v = stack.removeLast();
        for (final k in _incident[v]) {
          final e = edges[k];
          final w = e.from == v ? e.to : e.from;
          if (reached[w] || _slack(e) != 0) continue;
          reached[w] = true;
          _inTree[k] = true;
          members.add(w);
          stack.add(w);
        }
      }
    }

    grow(0);
    while (members.length < n) {
      var best = -1;
      for (var k = 0; k < edges.length; k++) {
        final e = edges[k];
        if (reached[e.from] == reached[e.to]) continue;
        if (best < 0 || _slack(e) < _slack(edges[best])) best = k;
      }
      if (best < 0) break;
      final e = edges[best];
      final outward = reached[e.from];
      final delta = outward ? _slack(e) : -_slack(e);
      for (final v in members) {
        rank[v] += delta;
      }
      _inTree[best] = true;
      grow(outward ? e.to : e.from);
    }
  }

  /// Numbers the tree so that subtree membership is a range test, and sums
  /// the flow leaving each subtree, which is its parent edge's cut value.
  void _index() {
    var counter = 0;
    final stack = <(int, int)>[(0, 0)];
    _parentEdge[0] = -1;
    _low[0] = 1;
    _subtreeFlow[0] = _netFlow[0];
    while (stack.isNotEmpty) {
      final (v, next) = stack.removeLast();
      var i = next;
      var descended = false;
      while (i < _incident[v].length) {
        final k = _incident[v][i++];
        if (!_inTree[k] || k == _parentEdge[v]) continue;
        final e = edges[k];
        final w = e.from == v ? e.to : e.from;
        stack.add((v, i));
        _parentEdge[w] = k;
        _low[w] = counter + 1;
        _subtreeFlow[w] = _netFlow[w];
        stack.add((w, 0));
        descended = true;
        break;
      }
      if (descended) continue;
      _lim[v] = ++counter;
      if (_parentEdge[v] >= 0) {
        final e = edges[_parentEdge[v]];
        _subtreeFlow[e.from == v ? e.to : e.from] += _subtreeFlow[v];
      }
    }
  }

  bool _inSubtree(int v, int root) =>
      _low[root] <= _lim[v] && _lim[v] <= _lim[root];

  int _cutValue(int v) =>
      edges[_parentEdge[v]].from == v ? _subtreeFlow[v] : -_subtreeFlow[v];

  /// Tightest edge that bounds the growth of the parent edge of [v].
  int _entering(int v) {
    final upward = edges[_parentEdge[v]].from == v;
    var best = -1;
    for (var k = 0; k < edges.length; k++) {
      if (_inTree[k]) continue;
      final e = edges[k];
      final from = _inSubtree(e.from, v);
      if (from == upward || from == _inSubtree(e.to, v)) continue;
      if (best < 0 || _slack(e) < _slack(edges[best])) best = k;
    }
    return best;
  }

  /// Lengthens the parent edge of [v] by moving the subtree below it.
  void _shift(int v, int amount) {
    if (amount == 0) return;
    final delta = edges[_parentEdge[v]].from == v ? -amount : amount;
    for (var w = 0; w < n; w++) {
      if (_inSubtree(w, v)) rank[w] += delta;
    }
  }
}
