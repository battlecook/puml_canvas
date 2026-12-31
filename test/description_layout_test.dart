import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';
import 'package:puml_canvas/src/layout/graph/cluster_layout.dart';
import 'package:puml_canvas/src/layout/graph/network_simplex.dart';

class _Measurer implements TextMeasurer {
  @override
  Size measure(String text, TextStyle style, {double? maxWidth}) {
    final lines = text.split('\n');
    final longest = lines.map((l) => l.length).reduce((a, b) => a > b ? a : b);
    return Size(longest * 8.0, lines.length * 16.0);
  }
}

Scene _scene(String body) => const AutoLayout().layout(
    Parser().parse(Lexer().tokenize('@startuml\n$body\n@enduml\n')),
    _Measurer());

Offset _text(Scene scene, String text) => scene.shapes
    .whereType<SceneText>()
    .firstWhere((t) => t.text == text)
    .offset;

List<String> _texts(Scene scene) =>
    [for (final t in scene.shapes.whereType<SceneText>()) t.text];

/// Bounds of the smallest outline around the label [text].
Rect _box(Scene scene, String text) {
  final at = _text(scene, text) + const Offset(1, 1);
  final boxes = [
    for (final p in scene.shapes.whereType<ScenePath>())
      if (p.path.getBounds().contains(at)) p.path.getBounds()
  ]..sort((a, b) => (a.width * a.height).compareTo(b.width * b.height));
  return boxes.firstWhere((b) => b.height >= 16);
}

void main() {
  group('networkSimplex', () {
    test('keeps every edge at least as long as asked', () {
      final edges = <SimplexEdge>[
        (from: 0, to: 1, minLength: 1, weight: 1),
        (from: 1, to: 2, minLength: 2, weight: 1),
        (from: 0, to: 2, minLength: 1, weight: 1),
        (from: 3, to: 2, minLength: 1, weight: 1),
      ];
      final rank = networkSimplex(4, edges);
      for (final e in edges) {
        expect(rank[e.to] - rank[e.from], greaterThanOrEqualTo(e.minLength));
      }
      // Short edges are preferred: 3 sits right above 2.
      expect(rank[2] - rank[3], 1);
    });
  });

  group('ClusterGraph', () {
    // Random graphs with nested clusters, cycles, loops and labels.
    for (final leftToRight in [false, true]) {
      test('keeps nodes and clusters apart (leftToRight: $leftToRight)', () {
        for (var seed = 0; seed < 150; seed++) {
          _checkRandomGraph(seed, leftToRight);
        }
      });
    }
  });

  group('DescriptionLayout', () {
    test('an empty diagram is an empty scene', () {
      final scene = const DescriptionLayout()
          .layout(const DescriptionDiagram(), _Measurer());
      expect(scene.shapes, isEmpty);
      expect(scene.size, Size.zero);
    });

    test('a link leads down, a short one to the right', () {
      final down = _scene('[A] --> [B]');
      expect(_box(down, 'B').top, greaterThan(_box(down, 'A').bottom));
      final right = _scene('[A] -> [B]');
      expect(_box(right, 'B').left, greaterThan(_box(right, 'A').right));
      final up = _scene('[A] -up-> [B]');
      expect(_box(up, 'B').bottom, lessThan(_box(up, 'A').top));
      final turned = _scene('left to right direction\n[A] --> [B]');
      expect(_box(turned, 'B').left, greaterThan(_box(turned, 'A').right));
    });

    test('containers enclose their content and exclude the rest', () {
      final scene = _scene('package Outer {\n  node Inner {\n    [Inside]\n'
          '  }\n  [Beside]\n}\n[Outside]\n[Outside] --> [Inside]');
      final outer = _box(scene, 'Outer'), inner = _box(scene, 'Inner');
      expect(outer.expandToInclude(inner), outer);
      expect(inner.expandToInclude(_box(scene, 'Inside')), inner);
      expect(outer.expandToInclude(_box(scene, 'Beside')), outer);
      expect(inner.overlaps(_box(scene, 'Beside')), isFalse);
      expect(outer.overlaps(_box(scene, 'Outside')), isFalse);
    });

    test('labels, stereotypes and link labels are drawn', () {
      final texts = _texts(_scene('actor User <<Human>>\n'
          'usecase "Browse" as UC\nUser ..> UC : uses\n'
          'note right of UC : why'));
      expect(texts, containsAll(['User', '«Human»', 'Browse', 'uses', 'why']));
    });

    test('separators in a label become lines', () {
      final plain = _scene('usecase U as "one\ntwo"');
      final ruled = _scene('usecase U as "one\n--\ntwo\n..Title.."');
      expect(_texts(ruled), containsAll(['one', 'two', 'Title']));
      expect(_texts(ruled), isNot(contains('--')));
      expect(ruled.shapes.length, greaterThan(plain.shapes.length));
    });

    test('inline colours win over skinparams', () {
      final fills = _scene('skinparam componentBackgroundColor yellow\n'
              '[A]\ncomponent B #pink')
          .shapes
          .whereType<ScenePath>()
          .map((p) => p.fill)
          .toSet();
      expect(fills,
          containsAll([const Color(0xFFFFFF00), const Color(0xFFFFC0CB)]));
    });

    test('hidden elements take up room, removed ones do not', () {
      const body = '[Component A]\n[Component B]\n';
      final hidden = _scene('${body}hide [Component B]');
      final removed = _scene('${body}remove [Component B]');
      expect(_texts(hidden), isNot(contains('Component B')));
      expect(_texts(removed), isNot(contains('Component B')));
      expect(hidden.size, _scene(body).size);
      expect(removed.size.width, lessThan(hidden.size.width));
    });

    test('a salt block inside a label is drawn', () {
      final scene = _scene('(*) --> "\n{{\nsalt\n{+\n<b>Pick one\n[ok]\n}\n}}\n'
          '" as choose');
      expect(_texts(scene).join(), isNot(contains('{{')));
      expect(scene.shapes.toString(), isNotEmpty);
    });

    test('a json element shows its data', () {
      final scene = _scene('allowmixing\n[C]\njson J {\n"k": ["v1", "v2"]\n}');
      expect(_texts(scene), containsAll(['J', 'k', 'v1', 'v2']));
    });
  });
}

void _checkRandomGraph(int seed, bool leftToRight) {
  final random = math.Random(seed);
  final g = ClusterGraph(leftToRight: leftToRight);
  final parents = <int?>[];
  for (var i = random.nextInt(5); i > 0; i--) {
    final parent = parents.isEmpty || random.nextBool()
        ? null
        : random.nextInt(parents.length);
    g.addCluster(parent: parent);
    parents.add(parent);
  }
  final sizes = <Size>[], homes = <int?>[];
  for (var i = 2 + random.nextInt(12); i > 0; i--) {
    final size =
        Size(20 + random.nextInt(120) + 0.0, 20 + random.nextInt(60) + 0.0);
    final home = parents.isEmpty || random.nextInt(3) == 0
        ? null
        : random.nextInt(parents.length);
    g.addNode(
        cluster: home,
        extent: EdgeInsets.symmetric(
            horizontal: size.width / 2, vertical: size.height / 2));
    sizes.add(size);
    homes.add(home);
  }
  for (var i = random.nextInt(sizes.length * 2); i > 0; i--) {
    g.addEdge(random.nextInt(sizes.length), random.nextInt(sizes.length),
        length: 1 + random.nextInt(2),
        sameLayer: random.nextInt(4) == 0,
        label: random.nextInt(3) == 0 ? const Size(40, 14) : null);
  }
  final result = g.layout();
  final rects = [
    for (var i = 0; i < sizes.length; i++)
      Rect.fromCenter(
          center: result.nodes[i],
          width: sizes[i].width,
          height: sizes[i].height)
  ];
  bool isIn(int? home, int cluster) =>
      home != null && (home == cluster || isIn(parents[home], cluster));
  for (var i = 0; i < rects.length; i++) {
    for (var j = i + 1; j < rects.length; j++) {
      expect(rects[i].deflate(0.1).overlaps(rects[j]), isFalse,
          reason: 'seed $seed: nodes $i and $j');
    }
    for (var c = 0; c < parents.length; c++) {
      if (isIn(homes[i], c)) {
        expect(result.clusters[c].inflate(0.1).expandToInclude(rects[i]),
            result.clusters[c].inflate(0.1),
            reason: 'seed $seed: node $i in cluster $c');
      } else if (homes.any((h) => isIn(h, c))) {
        expect(result.clusters[c].deflate(0.1).overlaps(rects[i]), isFalse,
            reason: 'seed $seed: node $i outside cluster $c');
      }
    }
  }
}
