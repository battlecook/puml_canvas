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

Diagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startuml\n$body\n@enduml\n'));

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

  group('like PlantUML', () {
    test('the circle of a class follows its font size or radius', () {
      SceneSpot spot(String body) =>
          _scene(body).shapes.whereType<SceneSpot>().first;
      expect(spot('class A').radius, 11);
      expect(spot('skinparam circledCharacterFontSize 24\nclass A').radius, 14);
      final set = spot('skinparam circledCharacterRadius 16\nclass A');
      expect((set.radius, set.fontSize), (16, 17));
      expect(
          spot('skinparam circledCharacterRadius 16\n'
                  'participant B << (D,red) x >>\nB -> C')
              .radius,
          16);
    });

    test('a gradient of a composite state starts again below its title', () {
      int parts(String body) => _scene(body)
          .shapes
          .whereType<ScenePath>()
          .where((p) => p.fill is GradientColor)
          .length;
      expect(parts('state A #red-blue {\nstate B\n}'), 2);
      expect(parts('state A #red-blue : text'), 1);
    });

    test('business actors make a use case diagram', () {
      expect(_parse('actor/ B\nB -> C'), isA<DescriptionDiagram>());
      expect(_parse('actor B\nB -> C'), isA<SequenceDiagram>());
    });

    test('unlinked elements stand together', () {
      final scene = _scene('class P\nA --> B\nclass Q\nC --> D\nclass R');
      expect(_text(scene, 'P').dx, lessThan(_text(scene, 'Q').dx));
      expect(_text(scene, 'Q').dx, lessThan(_text(scene, 'A').dx));
      final states = _scene('A --> B\nstate P\nstate Q');
      expect(_text(states, 'Q').dx, lessThan(_text(states, 'A').dx));
    });

    test('packages come after what is in none', () {
      final scene = _scene('package o {\nclass X\n}\nclass A');
      expect(_text(scene, 'A').dx, lessThan(_text(scene, 'X').dx));
    });

    test('the last element of a package comes first', () {
      final scene = _scene('package p {\nA --> B\nC --> D\n}');
      expect(_text(scene, 'C').dx, lessThan(_text(scene, 'A').dx));
      final grid = _scene('package p {\nclass A\nclass B\nclass C\n}');
      expect(_text(grid, 'A').dx, lessThan(_text(grid, 'B').dx));
    });

    test('a long link may pass through a package', () {
      final scene = _scene('package p {\nA --> B\nB --> C\nA --> C\n}\n'
          'X --> A\nX --> C\nA --> Y\nC --> Y');
      expect(_texts(scene), containsAll(['A', 'B', 'C', 'X', 'Y']));
    });

    test('the box of a stack is narrower than its top', () {
      final scene = _scene('stack s {\nrectangle r\n}');
      final box = _box(scene, 'r');
      final wide = scene.shapes
          .whereType<ScenePath>()
          .map((p) => p.path.getBounds().width)
          .reduce(math.max);
      expect(wide, greaterThan(box.width + 20));
    });

    group('as in Graphviz', () {
      double x(Scene scene, String name) => _box(scene, name).center.dx;

      test('links are followed in the order of the elements', () {
        final scene = _scene('class A\nclass B\nclass D\nA --> D\nA --> B');
        expect(x(scene, 'B'), lessThan(x(scene, 'D')));
      });

      test('the order of a row does not follow links from below', () {
        final scene = _scene('A <|-- B\nA <|-- M\nA <|-- D\n'
            'B --> E\nD --> E\nD --> F');
        expect(x(scene, 'B'), lessThan(x(scene, 'M')));
        expect(x(scene, 'M'), lessThan(x(scene, 'D')));
      });

      test('neighbours change places to avoid crossings', () {
        final scene = _scene('class A\nclass B\nclass M\nclass D\n'
            'A --> B\nA --> M\nB --> D\nB --> M');
        expect(x(scene, 'M'), lessThan(x(scene, 'D')));
      });

      test('elements with room take the emptier row', () {
        final scene = _scene('class A\nclass B\nclass M\nclass D\nclass E\n'
            'class F\nA --> B\nA --> F\nB --> M\nM --> E\nA --> D\nD --> E');
        expect(_box(scene, 'D').top, _box(scene, 'M').top);
      });

      test('long links curve instead of winding', () {
        final scene = _scene('class A\nclass B\nclass M\nclass D\n'
            'A --> B\nB --> M\nM --> D\nA --> D');
        final b = _box(scene, 'B');
        final long = scene.shapes
            .whereType<ScenePath>()
            .map((p) => p.path.getBounds())
            .reduce((x, y) => x.height > y.height ? x : y);
        expect(long.left, greaterThan(b.right));
        expect(long.width, lessThan(20));
      });

      test('straight links are straight', () {
        final scene = _scene('class A\nclass B\nA --> B');
        final link = scene.shapes
            .whereType<ScenePath>()
            .map((p) => p.path.getBounds())
            .where((r) => r.height > 15 && r.width < 0.1);
        expect(link, isNotEmpty);
      });

      test('links in a circle through a package find a place', () {
        final scene = _scene('package p {\nclass A\nclass B\n}\nclass E\n'
            'A --> E\nE --> A\nB --> E : x\nE --> B : y');
        expect(_texts(scene), containsAll(['A', 'B', 'E', 'x', 'y']));
      });

      test('a link that leaves a package does not widen it', () {
        double width(String more) {
          final scene = _scene('package p {\nclass A\nclass B\n}\n'
              'class M\nA --> B\nB --> M\n$more');
          return scene.shapes
              .whereType<ScenePath>()
              .map((s) => s.path.getBounds().width)
              .reduce(math.max);
        }

        expect(width('A --> M'), width(''));
      });
    });

    group('ports', () {
      Rect square(Scene scene, String name) {
        final text = scene.shapes
            .whereType<SceneText>()
            .firstWhere((t) => t.text == name);
        final x = text.offset.dx + 6;
        return scene.shapes
            .whereType<ScenePath>()
            .map((p) => p.path.getBounds())
            .where((r) =>
                (r.width - 12).abs() < 0.1 && (r.height - 12).abs() < 0.1)
            .reduce((a, b) => (a.center - Offset(x, text.offset.dy)).distance <
                    (b.center - Offset(x, text.offset.dy)).distance
                ? a
                : b);
      }

      test('stand where their links put them', () {
        final scene = _scene('component c {\nportin i\nportin j\n[x]\n}\n'
            'x --> i\nj --> x');
        final x = _box(scene, 'x');
        expect(square(scene, 'j').bottom, lessThan(x.top));
        expect(square(scene, 'i').top, greaterThan(x.bottom));
        expect(_text(scene, 'j').dy, lessThan(square(scene, 'j').top));
        expect(_text(scene, 'i').dy,
            greaterThanOrEqualTo(square(scene, 'i').bottom - 0.1));
      });

      test('the border passes through the middle', () {
        final scene = _scene(
            'component c {\nportin i\n[x]\nportout o\n}\ni --> x\nx --> o');
        final border = scene.shapes
            .whereType<ScenePath>()
            .map((p) => p.path.getBounds())
            .reduce((a, b) => a.width * a.height > b.width * b.height ? a : b);
        expect(border.top,
            moreOrLessEquals(square(scene, 'i').center.dy, epsilon: 1));
        expect(border.bottom,
            moreOrLessEquals(square(scene, 'o').center.dy, epsilon: 1));
      });
    });

    test('links into a package may leave their row', () {
      final scene = _scene('package foo {\nobject baz\n}\n'
          'package bar {\nmap A {\nb *-> baz\nc =>\n}\n}\nA::c --> foo');
      expect(_text(scene, 'baz').dy, greaterThan(_text(scene, 'c').dy));
    });

    test('orthogonal lines enter elements from above', () {
      final scene = _scene('skinparam linetype ortho\nclass A\nclass B\n'
          'class M\nclass D\nA --> B\nB --> M\nM --> D\nA --> D\n'
          'A --> M : text');
      final d = _box(scene, 'D');
      final long = scene.shapes
          .whereType<ScenePath>()
          .where((p) => p.path.getBounds().height > 150)
          .map((p) => p.path.computeMetrics().last)
          .reduce((x, y) => x.length > y.length ? x : y);
      final end = long.getTangentForOffset(long.length)!.position;
      expect(end.dx, inExclusiveRange(d.left + 2, d.right - 2));
      expect(end.dy, lessThanOrEqualTo(d.top));
    });

    test('polylines turn beside what is in between', () {
      final scene = _scene('skinparam linetype polyline\nclass A\nclass B\n'
          'class M\nclass D\nA --> B\nB --> M\nM --> D\nA --> D');
      final long = scene.shapes
          .whereType<ScenePath>()
          .map((p) => p.path.getBounds())
          .reduce((x, y) => x.height > y.height ? x : y);
      expect(long.left, greaterThan(_box(scene, 'B').right));
    });

    test('an empty package with a code names its shape', () {
      final scene = _scene('class A\npackage "f name" <<Node>> as p1 {\n}');
      expect(_texts(scene), containsAll(['p1', '«Node»', 'f name']));
    });

    test('an empty package shows its code and its name', () {
      final body = 'package "long name" as p {\n}';
      final parts = _scene('rectangle r\n$body');
      expect(_texts(parts), containsAll(['p', 'long name']));
      expect(_text(parts, 'p').dy, lessThan(_text(parts, 'long name').dy));
      expect(_texts(_scene('class r\n$body')), isNot(contains('p')));
    });

    test('folders have a least width and persons a head of their size', () {
      expect(_box(_scene('folder f'), 'f').width, 70);
      final small = _box(_scene('person p'), 'p');
      final large =
          _box(_scene('person "a much longer name"'), 'a much longer name');
      expect(large.height, greaterThan(small.height));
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
