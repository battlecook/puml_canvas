import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

class _Measurer implements TextMeasurer {
  const _Measurer();
  @override
  Size measure(String text, TextStyle style) => Size(text.length * 6, 16);
}

DataDiagram json(String body) =>
    Parser().parse(Lexer().tokenize('@startjson\n$body\n@endjson\n'))
        as DataDiagram;

DataDiagram yaml(String body) =>
    Parser().parse(Lexer().tokenize('@startyaml\n$body\n@endyaml\n'))
        as DataDiagram;

/// The data as text; objects are lists of `(key, value)`.
String plain(DataNode node) => '${_plain(node)}';

Object _plain(DataNode node) => switch (node) {
      DataScalar() => node.value,
      DataArray() => [for (final i in node.items) _plain(i)],
      DataObject() => [for (final e in node.entries) (e.key, _plain(e.value))],
    };

Scene scene(DataDiagram d) => const DataLayout().layout(d, const _Measurer());

SceneText text(Scene s, String t) =>
    s.shapes.whereType<SceneText>().firstWhere((x) => x.text == t);

List<Rect> tables(Scene s) => [
      for (final p in s.shapes.whereType<ScenePath>())
        if (p.strokeWidth == 1.5) p.path.getBounds()
    ];

void main() {
  group('JSON', () {
    test('keeps numbers and repeated keys as written', () {
      expect(plain(json('{"a": 1E5, "a": 1.50, "b": -0}').root),
          [('a', '1E5'), ('a', '1.50'), ('b', '-0')].toString());
    });

    test('escape sequences', () {
      expect(plain(json(r'"\u0041\n\t\\\/\""').root), 'A\n\t\\/"');
    });

    test('errors carry the line', () {
      for (final (body, line) in [
        ('{"a": 1,}', 2),
        ('{\n"a": 1,\nb: 2}', 4),
        ('{"a": tru}', 2),
        ('{"a": 1} x', 2),
        ('[1, 2', 2),
        ('"open', 2),
        ('01', 2),
        (r'"\x"', 2),
      ]) {
        expect(() => json(body),
            throwsA(isA<ParserException>().having((e) => e.line, 'line', line)),
            reason: body);
      }
      expect(() => json(''), throwsA(isA<ParserException>()));
    });

    test('highlights and statements before the data', () {
      final d = json('title T\n#highlight "a" / "0" <<h1>>\n'
          '#highlight **/ "x"\n#highlight /\n<style>\n.h1 {\n'
          'FontColor red\n}\n</style>\n{"title": 1}');
      expect(d.decorations.title, 'T');
      expect(d.highlights.map((h) => h.path), [
        ['a', '0'],
        ['**', 'x']
      ]);
      expect(d.highlights.first.style, 'h1');
      expect(plain(d.root), [('title', '1')].toString());
    });
  });

  group('YAML', () {
    test('mappings and lists', () {
      expect(
          plain(yaml('a: 1\nb:\n- x\n- k: v\n  k2: w\n-\n  z: 1\nc:\n'
                  '    d: e')
              .root),
          [
            ('a', '1'),
            (
              'b',
              [
                'x',
                [('k', 'v'), ('k2', 'w')],
                [('z', '1')]
              ]
            ),
            ('c', [('d', 'e')]),
          ].toString());
    });

    test('scalars', () {
      expect(
          plain(yaml('a: "x: y"\nb: \'q\'\nc: False\nd: ~\ne:\n'
                  'f: v # note\ng: http://a/b#c\n"h: i": 1\nj: [1, "a, b", [2]]')
              .root),
          [
            ('a', 'x: y'),
            ('b', 'q'),
            ('c', 'False'),
            ('d', '~'),
            ('e', ''),
            ('f', 'v'),
            ('g', 'http://a/b#c'),
            ('h: i', '1'),
            (
              'j',
              [
                '1',
                'a, b',
                ['2']
              ]
            ),
          ].toString());
    });

    test('block scalars', () {
      expect(plain(yaml('a: |\n  one\n    two\nb: >\n  x\n  y\nc: 1').root),
          [('a', 'one\n  two'), ('b', 'x y'), ('c', '1')].toString());
    });

    test('anchors, aliases and merge keys', () {
      expect(
          plain(yaml('a: &x\n  p: 1\nb: *x\nc:\n  <<: *x\n  q: 2').root),
          [
            ('a', [('p', '1')]),
            ('b', [('p', '1')]),
            ('c', [('p', '1'), ('q', '2')]),
          ].toString());
    });

    test('keys named like statements are data', () {
      final d = yaml('title: x\nheader: y\nscale: 2');
      expect(plain(d.root),
          [('title', 'x'), ('header', 'y'), ('scale', '2')].toString());
      expect(d.decorations.title, isNull);
    });

    test('the last document counts', () {
      expect(plain(yaml('---\na: 1\n---\nb: 2').root), [('b', '2')].toString());
    });

    test('wrong indentation is reported', () {
      for (final body in ['a: 1\n  b: 2', '  a: 1\nb: 2', 'just text', '']) {
        expect(() => yaml(body), throwsA(isA<ParserException>()), reason: body);
      }
    });
  });

  group('layout', () {
    test('one table for each object and list', () {
      final s = scene(json('{"a": {"b": [{"c": 1}]}, "d": []}'));
      expect(tables(s), hasLength(5));
      expect(s.shapes.whereType<SceneCircle>(), hasLength(4));
      expect(s.shapes.whereType<ScenePath>().where((p) => p.dash != null),
          hasLength(4));
    });

    test('a table is level with its row', () {
      final s = scene(json('{"a": 1, "b": 2, "c": {"d": 3}}'));
      expect(text(s, 'd').offset.dy, closeTo(text(s, 'c').offset.dy, 1));
      expect(text(s, 'd').offset.dx, greaterThan(tables(s).first.right));
    });

    test('tables do not overlap, not even in large data', () {
      for (final n in [30, 500]) {
        final s = scene(json('[${[
          for (var i = 0; i < n; i++) '{"i": $i, "l": [1, 2, {"x": 1}]}'
        ].join(',')}]'));
        final all = tables(s)
          ..sort((a, b) => a.left == b.left
              ? a.top.compareTo(b.top)
              : a.left.compareTo(b.left));
        expect(all, hasLength(3 * n + 1));
        for (var i = 1; i < all.length; i++) {
          expect(all[i].overlaps(all[i - 1]), isFalse);
        }
      }
    });

    test('only a written-out line break breaks the line', () {
      expect(text(scene(json(r'{"a": "x\ny"}')), 'x y'), isNotNull);
      final s = scene(json(r'{"a": "x\\ny"}'));
      expect(text(s, 'y').offset.dy, greaterThan(text(s, 'x').offset.dy));
    });

    test('highlights', () {
      Iterable<Color> fills(String head) => scene(json('$head\n'
              '{"a": {"x": 1}, "b": ["p", {"x": 2}]}'))
          .shapes
          .whereType<ScenePath>()
          .map((p) => p.fill)
          .where((c) => c == const Color(0xFFCCFF02) || c == Colors.red);
      expect(fills('#highlight "a"'), hasLength(1));
      expect(fills('#highlight "b" / "0"'), hasLength(1));
      expect(fills('#highlight ** / "x"'), hasLength(2));
      expect(fills('#highlight "a" / "nothing"'), isEmpty);
    });

    test('styles', () {
      final s = scene(json('<style>\njsonDiagram {\n'
          'node {\nFontColor red\nBackgroundColor blue\n'
          'header {\nFontColor green\n}\n}\n'
          'arrow {\nLineColor lime\n}\n}\n</style>\n{"k": "v", "o": {}}'));
      expect(text(s, 'v').textStyle.color, const Color(0xFFFF0000));
      expect(text(s, 'k').textStyle.color, const Color(0xFF008000));
      expect(s.shapes.whereType<SceneCircle>().single.fill,
          const Color(0xFF00FF00));
    });

    test('a single value and empty data are drawn', () {
      for (final body in ['42', 'null', 'true', '""', '[]', '{}', '[[[]]]']) {
        expect(scene(json(body)).size.isEmpty, isFalse, reason: body);
      }
    });
  });
}
