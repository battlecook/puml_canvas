import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

class _Measurer implements TextMeasurer {
  @override
  Size measure(String text, TextStyle style, {double? maxWidth}) {
    final lines = text.split('\n');
    final longest = lines.map((l) => l.length).reduce((a, b) => a > b ? a : b);
    return Size(longest * 8.0, lines.length * 16.0);
  }
}

DescriptionDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startuml\n$body\n@enduml\n'))
        as DescriptionDiagram;

Scene _scene(String body) =>
    const AutoLayout().layout(_parse(body), _Measurer());

SceneText _text(Scene scene, String text) =>
    scene.shapes.whereType<SceneText>().firstWhere((t) => t.text == text);

List<String> _texts(Scene scene) =>
    [for (final t in scene.shapes.whereType<SceneText>()) t.text];

/// Outline of the class or object with the title [text].
Rect _box(Scene scene, String text) {
  final at = _text(scene, text).offset + const Offset(1, 1);
  final boxes = [
    for (final p in scene.shapes.whereType<ScenePath>())
      if (p.path.getBounds().contains(at)) p.path.getBounds()
  ]..sort((a, b) => (a.width * a.height).compareTo(b.width * b.height));
  return boxes.firstWhere((b) => b.height >= 16);
}

/// Heights of the lines across the box of [text], from its top.
List<double> _rules(Scene scene, String text) {
  final box = _box(scene, text);
  return [
    for (final p in scene.shapes.whereType<ScenePath>())
      if (p.path.getBounds() case final b
          when b.height == 0 && box.contains(b.center))
        b.top - box.top
  ];
}

DescriptionElement _element(DescriptionDiagram d, String id) =>
    d.allElements.firstWhere((e) => e.id == id);

void main() {
  group('class boxes', () {
    test('a class has a spot, its name and two empty compartments', () {
      final scene = _scene('class Foo');
      expect(_texts(scene), ['Foo']);
      expect(scene.shapes.whereType<SceneSpot>().single.letter, 'C');
      expect(_rules(scene, 'Foo'), [32, 40]);
      expect(_box(scene, 'Foo').height, 48);
    });

    test('fields come before methods, whatever their order', () {
      final scene = _scene('class Foo {\ngo()\nint x\n}');
      expect(_text(scene, 'int x').offset.dy,
          lessThan(_text(scene, 'go()').offset.dy));
      expect(_box(scene, 'Foo').height, 32 + 24 + 24);
    });

    test('a separator keeps members in the order written', () {
      final scene = _scene('class Foo {\ngo()\n--\nint x\n.. more ..\ny\n}');
      final heights = [
        for (final t in ['go()', 'int x', 'more', 'y'])
          _text(scene, t).offset.dy
      ];
      expect(heights, [...heights]..sort());
    });

    test('visibility is an icon, or a character without icons', () {
      expect(_texts(_scene('class A {\n-x\n+go()\n}')), ['A', 'x', 'go()']);
      expect(
          _texts(_scene(
              'skinparam classAttributeIconSize 0\nclass A {\n-x\n+go()\n}')),
          ['A', '-x', '+go()']);
    });

    test('static members are underlined, abstract ones italic', () {
      final scene = _scene('class A {\n{static} x\n{abstract} go()\n}');
      expect(_text(scene, 'x').textStyle.decoration, TextDecoration.underline);
      expect(_text(scene, 'go()').textStyle.fontStyle, FontStyle.italic);
    });

    test('each kind has its own letter', () {
      final scene = _scene('abstract A\nannotation B\nclass C\nenum D\n'
          'exception E\ninterface F\nrecord G\nstruct H');
      expect([for (final s in scene.shapes.whereType<SceneSpot>()) s.letter],
          ['A', '@', 'C', 'E', 'X', 'I', 'R', 'S']);
      expect(_text(scene, 'F').textStyle.fontStyle, FontStyle.italic);
    });

    test('a stereotype can choose the spot', () {
      final scene = _scene('class System << (S,#FF7700) Singleton >>');
      final spot = scene.shapes.whereType<SceneSpot>().single;
      expect(spot.letter, 'S');
      expect(spot.fill, const Color(0xFFFF7700));
      expect(_texts(scene), ['«Singleton»', 'System']);
    });

    test('generics sit on the top right corner', () {
      final scene = _scene('class Foo<T> {\nsome long member\n}');
      final at = _text(scene, 'T').offset;
      final box = _box(scene, 'some long member');
      expect(at.dx, greaterThan(box.center.dx));
      expect(at.dy, lessThan(box.top + 1));
    });

    test('hide leaves out compartments and spots', () {
      final scene = _scene('class A {\nx\n}\nclass B\n'
          'hide empty members\nhide circle');
      expect(scene.shapes.whereType<SceneSpot>(), isEmpty);
      expect(_rules(scene, 'A'), hasLength(1));
      expect(_rules(scene, 'B'), isEmpty);
    });

    test('hide applies to chosen classes and visibilities', () {
      final scene = _scene('class A {\n-a\n+b\n}\nclass B {\nc\n}\n'
          'hide private members\nhide B fields');
      expect(_texts(scene), containsAll(['A', 'b', 'B']));
      expect(_texts(scene), isNot(contains('a')));
      expect(_texts(scene), isNot(contains('c')));
    });
  });

  group('objects and maps', () {
    test('an object has no spot and keeps its fields as written', () {
      final scene = _scene('object alice {\nname = "Alice"\n}');
      expect(_texts(scene), ['alice', 'name = "Alice"']);
      expect(scene.shapes.whereType<SceneSpot>(), isEmpty);
    });

    test('a map is a table with keys left of values', () {
      final scene = _scene('map Capital {\nUK => London\nUSA => Washington\n}');
      expect(_text(scene, 'UK').offset.dx,
          lessThan(_text(scene, 'London').offset.dx));
      expect(_text(scene, 'London').offset.dx,
          _text(scene, 'Washington').offset.dx);
      expect(_text(scene, 'UK').offset.dy, _text(scene, 'London').offset.dy);
    });

    test('a row of a map can point at an object', () {
      final d = _parse('object London\nmap Capital {\nUK *-> London\n}');
      expect(d.links.single.fromMember, 'UK');
      expect(d.links.single.to, 'London');
    });
  });

  group('relations', () {
    test('parents are above their children', () {
      final scene = _scene('A <|-- B\ninterface I\nclass C implements I');
      expect(_box(scene, 'A').bottom, lessThan(_box(scene, 'B').top));
      expect(_box(scene, 'I').bottom, lessThan(_box(scene, 'C').top));
    });

    test('boxes of a larger diagram do not overlap', () {
      final scene = _scene('A <|-- B\nA <|-- C\nB *-- D\nC o-- D\nA -> E\n'
          'E ..> D\nD "1" --> "*" F : uses >');
      final boxes = [
        for (final n in ['A', 'B', 'C', 'D', 'E', 'F']) _box(scene, n)
      ];
      for (var i = 0; i < boxes.length; i++) {
        for (var j = 0; j < i; j++) {
          expect(boxes[i].overlaps(boxes[j]), isFalse);
        }
      }
    });

    test('crow\'s feet are read at both ends', () {
      final d = _parse('A }o..o| B\nC }|--|| D');
      expect([
        for (final l in d.links) (l.fromEnd, l.toEnd)
      ], [
        (LinkEnd.zeroOrMany, LinkEnd.zeroOrOne),
        (LinkEnd.oneOrMany, LinkEnd.one),
      ]);
      expect(d.links.first.line, LinkLine.dashed);
    });

    test('labels carry visibility and reading direction', () {
      final d = _parse('A -- B : drives >\nA -- C : < owns\nA *-- D : -part');
      expect([for (final l in d.links) l.label], ['drives', 'owns', 'part']);
      expect([for (final l in d.links) l.readsForward], [true, false, null]);
      expect(d.links.last.visibility, Visibility.private);
    });

    test('an association class hangs on the middle of the relation', () {
      final d = _parse('class Student\nStudent "0..*" - "1..*" Course\n'
          '(Student, Course) .. Enrollment');
      final point =
          d.allElements.singleWhere((e) => e.kind == ElementKind.point);
      expect([
        for (final l in d.links) (l.from, l.to)
      ], [
        ('Student', point.id),
        (point.id, 'Course'),
        (point.id, 'Enrollment'),
      ]);
      expect(d.links.first.fromLabel, '0..*');
      expect(d.links[1].toLabel, '1..*');
    });

    test('an association class needs a relation', () {
      expect(() => _parse('class A\nclass B\n(A, B) .. C'),
          throwsA(isA<ParserException>()));
    });

    test('a lollipop is a ball beside the class', () {
      final d = _parse('class foo\nbar ()- foo');
      expect(_element(d, 'bar').kind, ElementKind.lollipop);
    });

    test('notes point at members', () {
      final d = _parse('class A {\nx\ngo(int n)\n}\n'
          'note right of A::x\none\nend note\n'
          'note right of A::"go(int n)"\ntwo\nend note');
      final notes = d.allElements.where((e) => e.kind == ElementKind.note);
      expect([for (final n in notes) n.attachedMember], ['x', 'go(int n)']);
      expect([for (final n in notes) n.attachedTo], ['A', 'A']);
    });
  });

  group('packages', () {
    List<String> path(DescriptionDiagram d, String id) {
      List<String>? walk(List<DescriptionElement> all, List<String> at) {
        for (final e in all) {
          if (e.id == id) return at;
          final found = walk(e.children, [...at, e.label]);
          if (found != null) return found;
        }
        return null;
      }

      return walk(d.elements, [])!;
    }

    test('dots create packages', () {
      final d = _parse('class com.acme.Foo\ncom.acme.Foo --> Bar');
      expect(path(d, 'com.acme.Foo'), ['com', 'acme']);
      expect(path(d, 'Bar'), isEmpty);
      expect(_element(d, 'com.acme.Foo').label, 'Foo');
    });

    test('the separator can be changed or switched off', () {
      expect(path(_parse('set separator ::\nclass X::Y::foo'), 'X::Y::foo'),
          ['X', 'Y']);
      expect(path(_parse('set separator none\nclass X.Y.foo'), 'X.Y.foo'),
          isEmpty);
    });

    test('the same name in two packages is two classes', () {
      final d = _parse('package a {\nclass Foo\n}\npackage b {\nclass Foo\n'
          'Foo --> Bar\n}');
      final classes = d.allElements.where((e) => e.label == 'Foo').toList();
      expect(classes, hasLength(2));
      expect(d.links.single.from, classes.last.id);
      expect(path(d, classes.last.id), ['b']);
    });
  });

  group('type of a diagram', () {
    Diagram parse(String body) =>
        Parser().parse(Lexer().tokenize('@startuml\n$body\n@enduml\n'));

    test('class', () {
      for (final body in [
        'A <|-- B',
        'A -- B',
        'A *--> B',
        'A ||--o{ B',
        'A ..> B',
        'class A\nA --> B',
        'object a\na -> b',
        'skinparam class {\nBorderColor red\n}\nenum X {\nA -> B\n}',
      ]) {
        expect(parse(body), isA<DescriptionDiagram>(), reason: body);
      }
    });

    test('sequence', () {
      for (final body in [
        'A -> B',
        'A --> B : hi',
        'A ->x B',
        'A ->o B',
        'A <- B\nnote left: class X',
        'participant A\nentity B\nA -> B',
      ]) {
        expect(parse(body), isA<SequenceDiagram>(), reason: body);
      }
    });

    test('state', () {
      for (final body in ['[*] --> A', 'state A\nA -> B', 'state A {\n}']) {
        expect((parse(body) as DescriptionDiagram).unlinkedInRow, isTrue,
            reason: body);
      }
    });
  });
}
