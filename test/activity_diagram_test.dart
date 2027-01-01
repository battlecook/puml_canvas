import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

ActivityDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startuml\n$body\n@enduml\n'))
        as ActivityDiagram;

Scene _draw(String body) =>
    const ActivityLayout().layout(_parse(body), const FlutterTextMeasurer());

SceneText _text(Scene scene, String text) =>
    scene.shapes.whereType<SceneText>().firstWhere((t) => t.text == text);

Rect _box(Scene scene, String text) => scene.shapes
    .whereType<SceneRoundedBox>()
    .firstWhere((b) => b.rect.contains(_text(scene, text).offset))
    .rect;

List<SceneDiamond> _diamonds(Scene scene) =>
    scene.shapes.whereType<SceneDiamond>().toList();

List<SceneLine> _lines(Scene scene) =>
    scene.shapes.whereType<SceneLine>().toList();

/// True when some wire ends at the middle of the top of [box].
bool _entered(Scene scene, Rect box) => _lines(scene)
    .any((l) => l.head != null && (l.to - box.topCenter).distance < 0.1);

void main() {
  group('conditions', () {
    test('short conditions are wide hexagons, empty ones diamonds', () {
      expect(_diamonds(_draw('if (x) then\n:a;\nendif')).first.rect.size,
          const Size(48, 24));
      expect(_diamonds(_draw('if () then\n:a;\nendif')).first.rect.size,
          const Size(24, 24));
    });

    test('an empty branch runs beside the other one', () {
      final scene = _draw('if (x) then (y)\nelse (n)\n:b;\nendif');
      final condition = _diamonds(scene).first.rect;
      expect(_box(scene, 'b').center.dx, moreOrLessEquals(condition.center.dx));
      expect(_text(scene, 'y').offset.dx, moreOrLessEquals(condition.right));
    });

    test('a lone action that ends the flow stands beside the condition', () {
      for (final end in ['detach', 'kill']) {
        final scene =
            _draw('if (x) then (y)\n:a;\n$end\nelse (n)\n:b;\nendif\n:c;');
        final condition = _diamonds(scene).single.rect;
        expect(
            _box(scene, 'a').center.dy, moreOrLessEquals(condition.center.dy));
        expect(_box(scene, 'b').top, greaterThan(condition.bottom));
        expect(_entered(scene, _box(scene, 'c')), isTrue);
      }
    });

    test('one way out goes on without a merge', () {
      final scene =
          _draw('if (x) then (y)\n:a;\nstop\nelse (n)\n:b;\nendif\n:c;');
      expect(_diamonds(scene), hasLength(1));
      expect(_entered(scene, _box(scene, 'c')), isTrue);
    });
  });

  group('loops', () {
    test('a loop may start with an action', () {
      final d = _parse('repeat :first;\n:a;\nrepeat while (x)');
      final loop = d.nodes.single as RepeatBlock;
      expect(loop.first!.text, 'first');
      expect(loop.body, hasLength(1));
      final scene = _draw('repeat :first;\n:a;\nrepeat while (x)');
      final first = _box(scene, 'first');
      expect(_diamonds(scene), hasLength(1));
      expect(
          _lines(scene).any(
              (l) => l.head != null && (l.to - first.centerRight).distance < 1),
          isTrue);
    });

    test('the end of the flow hangs beside the loop', () {
      final scene = _draw('while (x)\n:a;\nendwhile\nstop');
      final stop = scene.shapes.whereType<SceneCircle>().single;
      final body = _box(scene, 'a');
      expect(stop.center.dx, lessThan(body.left));
      expect(stop.center.dy, lessThan(body.bottom));
    });

    test('the way back runs in the rightmost lane', () {
      final scene = _draw('|A|\nrepeat\n:c;\n|B|\n:d;\nrepeat while (q)\nstop');
      final d = _box(scene, 'd');
      final right = _lines(scene)
          .where((l) => l.from.dx == l.to.dx && l.strokeWidth == 1)
          .map((l) => l.from.dx)
          .reduce((a, b) => a > b ? a : b);
      expect(right, greaterThan(d.right));
    });
  });

  group('lanes', () {
    test('parallel branches in other lanes stay connected', () {
      final scene =
          _draw('|A|\nfork\n:one;\nfork again\n|B|\n:two;\nend fork\n:c;');
      for (final name in ['one', 'two', 'c']) {
        expect(_entered(scene, _box(scene, name)), isTrue, reason: name);
      }
    });

    test('a branch in the opposite lane goes around the condition', () {
      final scene = _draw('|A|\nif (q) then (y)\n|B|\n:c;\nelse (n)\n'
          '|A|\n:d;\nendif\n:f;');
      final condition = _diamonds(scene).first.rect;
      expect(
          _lines(scene).any((l) =>
              l.from.dy == condition.center.dy &&
              l.to.dx == condition.left - 12),
          isTrue);
      expect(_entered(scene, _box(scene, 'c')), isTrue);
    });
  });

  group('text', () {
    test('lines of an action start at the same x', () {
      final scene = _draw('start\n:long line\nb;');
      expect(_text(scene, 'b').offset.dx,
          moreOrLessEquals(_text(scene, 'long line').offset.dx));
    });

    test('actions and notes show lists, rules and tables', () {
      final scene = _draw(
          ':* item\n----\n|= head |\n| cell |;\nnote right\n* n\nend note');
      final texts = scene.shapes.whereType<SceneText>().map((t) => t.text);
      expect(texts, containsAll(['item', 'head', 'cell', 'n']));
      expect(texts.where((t) => t.contains(RegExp(r'[|*-]'))), isEmpty);
      expect(_text(scene, 'head').textStyle.fontWeight, FontWeight.bold);
    });

    test('several notes stand on both sides without pointers', () {
      final scene = _draw(':a;\nnote left: one\nnote right: two');
      final notes = scene.shapes.whereType<SceneNote>().toList();
      final a = _box(scene, 'a');
      expect(notes, hasLength(2));
      expect(notes.first.rect.right, moreOrLessEquals(a.left - 10));
      expect(notes.last.rect.left, moreOrLessEquals(a.right + 10));
      expect(scene.shapes.whereType<ScenePolygon>(), isEmpty);
    });
  });

  group('style', () {
    test('groups may close with end group', () {
      final group =
          _parse('group My G\n:a;\nend group').nodes.single as Partition;
      expect(group.name, 'My G');
      expect(group.body, hasLength(1));
    });

    test('dashed and dotted arrows differ', () {
      final scene = _draw(':a;\n-[dashed]->\n:b;\n-[dotted]->\n:c;');
      final dashes = _lines(scene).where((l) => l.dashed).map((l) => l.dash);
      expect(dashes, [(7.0, 7.0), (1.0, 3.0)]);
    });

    test('skinparam and style blocks reach every part', () {
      final skinned = _draw('skinparam activity {\nFontSize 18\n'
          'DiamondBackgroundColor yellow\nBarColor green\nStartColor red\n}\n'
          'start\nif (x) then\n:a;\nendif\nfork\n:b;\nend fork');
      expect(_text(skinned, 'a').textStyle.fontSize, 18);
      expect(_text(skinned, 'x').textStyle.fontSize, 18);
      expect(_diamonds(skinned).first.fill, const Color(0xFFFFFF00));
      expect(skinned.shapes.whereType<SceneCircle>().single.fill,
          const Color(0xFFFF0000));
      expect(
          skinned.shapes
              .whereType<SceneRoundedBox>()
              .where((b) => b.fill == const Color(0xFF008000)),
          hasLength(2));

      final styled = _draw('<style>\nactivityDiagram {\nactivity {\n'
          'RoundCorner 6\nLineThickness 3\n}\nstop {\n'
          'BackgroundColor blue\n}\n}\n</style>\n:a;\nstop');
      final box = styled.shapes.whereType<SceneRoundedBox>().single;
      expect((box.cornerRadius, box.strokeWidth), (3, 3));
      expect(styled.shapes.whereType<SceneCircle>().single.fill,
          const Color(0xFF0000FF));
    });
  });

  group('room for arrows', () {
    double gap(Scene scene, String above, String below) =>
        _box(scene, below).top - _box(scene, above).bottom;

    test('is less where no other branch stands beside', () {
      expect(gap(_draw(':a;\n:b;'), 'a', 'b'), moreOrLessEquals(20));
      final even = _draw('fork\n:a;\nfork again\n:b;\n:c;\n:d;\nend fork');
      expect(gap(even, 'b', 'c'), moreOrLessEquals(20));
    });

    test('stays where one does', () {
      final scene =
          _draw('fork\n:a;\n:a2;\nfork again\n:b;\n:c;\n:d;\nend fork');
      expect(gap(scene, 'b', 'c'), moreOrLessEquals(35, epsilon: 1));
      expect(_box(scene, 'a').top, greaterThan(_box(scene, 'b').bottom - 1));
    });

    test('loops leave room for the heads beside them', () {
      final scene = _draw('while (x)\n:a;\n:b;\nendwhile\n:c;');
      expect(gap(scene, 'a', 'b'), moreOrLessEquals(35, epsilon: 1));
      final x = _diamonds(scene).first.rect;
      expect(_box(scene, 'a').top - x.bottom, moreOrLessEquals(20));
    });

    test('goto leaves with an arrow', () {
      final scene = _draw(':a;\ngoto x\n:b;');
      final a = _box(scene, 'a');
      final heads = _lines(scene).where((l) => l.head != null).toList();
      expect(heads, hasLength(1));
      expect(heads.single.to.dy, moreOrLessEquals(a.bottom + 20));
      expect(gap(scene, 'a', 'b'), moreOrLessEquals(30));
    });
  });
}
