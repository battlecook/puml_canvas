import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

import 'support/description_view.dart';

class _Measurer implements TextMeasurer {
  const _Measurer();
  @override
  Size measure(String text, TextStyle style) {
    final size = style.fontSize ?? 14;
    return Size(text.length * size * 0.6, size * 1.2);
  }
}

DescriptionDiagram parse(String body) =>
    Parser().parse(Lexer().tokenize('@startuml\n$body\n@enduml\n'))
        as DescriptionDiagram;

Scene scene(String body) =>
    const AutoLayout().layout(parse(body), const _Measurer());

Offset textAt(Scene s, String text) =>
    s.shapes.whereType<SceneText>().firstWhere((t) => t.text == text).offset;

List<String> ids(List<DescriptionElement> elements) =>
    [for (final e in elements) e.id];

void main() {
  DescriptionElement find(DescriptionDiagram d, String id) =>
      d.allElements.firstWhere((e) => e.id == id);

  group('parsing', () {
    test('start and end depend on the side of the arrow', () {
      final d = parse('[*] --> A\nA --> [*] : done\nB <-- [*]');
      expect(find(d, d.links[0].from).kind, ElementKind.start);
      expect(find(d, d.links[1].to).kind, ElementKind.end);
      expect(d.links[1].label, 'done');
      expect(find(d, d.links[2].to).kind, ElementKind.start);
    });

    test('one start per state', () {
      final d = parse('[*] --> A\n[*] --> B\nstate A {\n[*] --> C\n}');
      expect(d.links[0].from, d.links[1].from);
      expect(d.links[2].from, isNot(d.links[0].from));
      expect(find(d, 'A').children.map((e) => e.kind),
          contains(ElementKind.start));
    });

    test('names and labels', () {
      final d = parse('state "Long A" as a\nstate b as "Long B"\nstate "c"');
      expect(ids(d.elements), ['a', 'b', 'c']);
      expect(d.elements.map((e) => e.label), ['Long A', 'Long B', 'c']);
    });

    test('descriptions add up', () {
      final d = parse('state A : one\nA : two\nstate B');
      expect(find(d, 'A').description, 'one\ntwo');
      expect(find(d, 'B').description, '');
    });

    test('hide empty description', () {
      final d = parse('hide empty description\nstate A : text\nstate B');
      expect(find(d, 'A').description, 'text');
      expect(find(d, 'B').description, isNull);
    });

    test('quotes inside a description', () {
      final d = parse('state "alias2" : ""state "alias2"""\n'
          'state "long name" as alias3 : ""state "long name" as alias3""');
      expect(ids(d.elements), ['alias2', 'alias3']);
    });

    test('dotted names nest', () {
      final d = parse('state A.X\nstate A.Y : hello\nstate B.Z\n'
          'X --> Z\nZ --> Y');
      expect(ids(d.elements), ['A', 'B']);
      expect(ids(find(d, 'A').children), ['X', 'Y']);
      expect(find(d, 'Y').description, 'hello');
      expect(d.links.map((l) => '${l.from}>${l.to}'), ['X>Z', 'Z>Y']);

      final deep = parse('state A.B.C').elements.single;
      expect(deep.children.single.children.single.id, 'C');
    });

    test('a quoted name with a dot does not nest when it has an alias', () {
      expect(parse('state "A.X" as Foo').elements.single.id, 'Foo');
    });

    test('names are global', () {
      final d = parse('A --> B\nstate C {\n[*] --> D\nB --> D\n}');
      expect(ids(d.elements), containsAll(['A', 'B', 'C']));
      expect(ids(find(d, 'C').children), isNot(contains('B')));
    });

    test('a mentioned state moves to its declaration', () {
      final d = parse('state A {\nX --> Later\n}\nstate Later {\nstate Y\n}');
      expect(ids(d.elements), ['A', 'Later']);
      expect(ids(find(d, 'A').children), ['X']);
    });

    test('history of another state', () {
      final d = parse('state S {\nstate T\n}\nA --> S[H*]\nA --> S[H]');
      expect(find(d, 'S').children.map((e) => e.kind),
          containsAll([ElementKind.history, ElementKind.deepHistory]));
      expect(ids(d.elements), ['S', 'A']);
    });

    test('concurrent regions', () {
      for (final (line, side) in [
        ('--', LinkDirection.down),
        ('||', LinkDirection.right),
      ]) {
        final d = parse('state S {\n[*] --> A\n$line\n[*] --> B\n$line\n'
            'state C\n}\nstate After');
        final regions = find(d, 'S').children;
        expect(regions.map((e) => e.kind), everyElement(ElementKind.region));
        expect(regions, hasLength(3));
        expect(regions.first.side, side);
        expect(ids(regions[1].children), contains('B'));
        expect(ids(d.elements), ['S', 'After']);
      }
    });

    test('pseudo states', () {
      const kinds = {
        'start': ElementKind.start,
        'end': ElementKind.end,
        'choice': ElementKind.diamond,
        'fork': ElementKind.fork,
        'join': ElementKind.fork,
        'history': ElementKind.history,
        'history*': ElementKind.deepHistory,
        'entryPoint': ElementKind.entryPoint,
        'exitPoint': ElementKind.exitPoint,
        'inputPin': ElementKind.portIn,
        'outputPin': ElementKind.portOut,
        'expansionInput': ElementKind.expansionInput,
        'expansionOutput': ElementKind.expansionOutput,
        'sdlreceive': ElementKind.sdlReceive,
      };
      kinds.forEach((name, kind) {
        expect(parse('state x <<$name>>').elements.single.kind, kind,
            reason: name);
      });
    });

    test('arrow direction, length and ends', () {
      final d = parse('state A\nA -> B\nA --> C\nA -up-> D\nA -left-> E\n'
          'A ->o F\nA x-> G');
      expect(d.links[0].direction, LinkDirection.right);
      expect(d.links[1].direction, isNot(LinkDirection.right));
      expect(d.links[2].direction, LinkDirection.up);
      expect(d.links[3].direction, LinkDirection.left);
      expect(d.links[4].toEnd, LinkEnd.arrowAtCircle);
      expect(d.links[5].fromEnd, LinkEnd.cross);
    });

    test('styles', () {
      final d = parse('state a #pink;line:red;line.bold;text:red : text\n'
          'state b ##[dashed]blue\nstate c #lightblue ##00FFFF {\nstate d\n}');
      expect(find(d, 'a').style.fill, const Color(0xFFFFC0CB));
      expect(find(d, 'a').style.text, const Color(0xFFFF0000));
      expect(find(d, 'b').style.line, const Color(0xFF0000FF));
      expect(find(d, 'c').style.fill, const Color(0xFFADD8E6));
      expect(find(d, 'c').style.line, const Color(0xFF00FFFF));
    });

    test('notes, frames and json', () {
      final d = parse('state a\nnote left of a : hello\nframe F {\nstate b\n}\njson J {\n"k": 1\n}\na --> b\n'
          'note on link\nonlink\nend note');
      expect(d.notes, isNotEmpty);
      expect(find(d, 'F').kind, ElementKind.frame);
      expect(find(d, 'J').kind, ElementKind.json);
    });
  });

  group('layout', () {
    test('empty state box', () {
      final s = scene('state A');
      expect(s.size.width, closeTo(71, 1));
      expect(s.size.height, closeTo(77, 1));
    });

    test('content follows its state, and the state its content', () {
      final s = scene('[*] --> S\nstate S {\nA --> B\n}\nS --> C');
      expect(textAt(s, 'S').dy, lessThan(textAt(s, 'A').dy));
      expect(textAt(s, 'A').dy, lessThan(textAt(s, 'B').dy));
      expect(textAt(s, 'B').dy, lessThan(textAt(s, 'C').dy));
    });

    test('links across borders keep the content of a state together', () {
      final s = scene('state A {\nstate X\nstate Y\n}\nstate B {\nstate Z\n}\n'
          'X --> Z\nZ --> Y');
      expect(textAt(s, 'X').dy, textAt(s, 'Y').dy);
      expect(textAt(s, 'Z').dy, greaterThan(textAt(s, 'X').dy));
    });

    test('regions are stacked or side by side', () {
      final down = scene('state S {\nstate A\n--\nstate B\n}');
      expect(textAt(down, 'A').dx, closeTo(textAt(down, 'B').dx, 1));
      expect(textAt(down, 'A').dy, lessThan(textAt(down, 'B').dy));
      final right = scene('state S {\nstate A\n||\nstate B\n}');
      expect(textAt(right, 'A').dy, closeTo(textAt(right, 'B').dy, 1));
      expect(textAt(right, 'A').dx, lessThan(textAt(right, 'B').dx));
    });

    test('labels of loops do not overlap', () {
      final s = scene('state A\nA --> A : first\nA --> A : second');
      final a = textAt(s, 'first'), b = textAt(s, 'second');
      expect((a.dy - b.dy).abs(), greaterThan(13));
      expect(a.dx, greaterThan(textAt(s, 'A').dx + 20));
      expect(s.size.width, greaterThan(a.dx + 5 * 13 * 0.6));
    });

    test('scale', () {
      const body = 'state A\nA --> B';
      final plain = scene(body);
      expect(scene('scale 2\n$body').size, plain.size * 2);
      expect(scene('scale 1/2\n$body').size, plain.size * 0.5);
      expect(scene('scale 350 width\n$body').size.width, closeTo(350, 0.01));
      expect(scene('scale 90 height\n$body').size.height, closeTo(90, 0.01));
      expect(scene('scale max 5000 width\n$body').size, plain.size);
      final box = scene('scale 200x100\n$body').size;
      expect(box.width, lessThanOrEqualTo(200.01));
      expect(box.height, lessThanOrEqualTo(100.01));
    });

    test('mainframe surrounds the diagram', () {
      final plain = scene('state A'), framed = scene('mainframe M\nstate A');
      expect(framed.size.height, greaterThan(plain.size.height + 37));
      expect(
          textAt(framed, 'A').dy, closeTo(textAt(plain, 'A').dy + 37.5, 0.1));
    });

    test('odd input is drawn, too', () {
      for (final body in [
        'state A {\n}',
        'state A {\n--\n}',
        'state A {\n--\nstate B\n}',
        'state A {\nstate B\n||\nstate C\n}\nB --> C',
        'state A {\nstate B\n}\nA --> B\nB --> A',
        'state A {\nstate B {\nstate C\n}\n}\nC --> C : x\nA --> A',
        'state A {\nstate i <<entryPoint>>\nstate o <<exitPoint>>\n'
            'i --> o\n}\n[*] --> i\no --> [*]',
        'left to right direction\nstate f <<fork>>\n[*] --> f\nf --> A\n'
            'state A {\nB -> C\n}',
      ]) {
        final s = scene(body);
        expect(s.size.isFinite && !s.size.isEmpty, isTrue, reason: body);
        for (final t in s.shapes.whereType<SceneText>()) {
          expect((Offset.zero & s.size).inflate(1).contains(t.offset), isTrue,
              reason: '$body: ${t.text}');
        }
      }
    });
  });
}
