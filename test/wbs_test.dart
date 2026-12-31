import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

WbsDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startwbs\n$body\n@endwbs\n'))
        as WbsDiagram;

Scene _draw(String body) =>
    const WbsLayout().layout(_parse(body), const FlutterTextMeasurer());

/// `text(child child)`, with `<` before nodes on the left.
String _show(MindmapNode n) => [
      if (n.side == MindmapSide.left) '<',
      n.text.trim(),
      if (n.children.isNotEmpty) '(${n.children.map(_show).join(' ')})',
    ].join();

String _tree(String body) => _show(_parse(body).root!);

/// Boxes by the text in them.
Map<String, Rect> _rects(Scene scene) {
  final boxes = [
    for (final s in scene.shapes)
      if (s is ScenePath && s.fill.a > 0) s.path.getBounds()
  ];
  return {
    for (final s in scene.shapes)
      if (s is SceneText) s.text: boxes.firstWhere((b) => b.contains(s.offset))
  };
}

void main() {
  group('parser', () {
    test('reads levels and sides', () {
      expect(_tree('* r\n** a\n***< b\n***> c'), 'r(a(<b c))');
      expect(_tree('+ r\n++ a\n+++ b\n--- c\n++- d'), 'r(a(b <c <d))');
    });

    test('takes further roots as children of the first', () {
      expect(_tree('* r\n* a\n* b'), 'r(a b)');
    });

    test('reads modifiers in any order', () {
      final nodes =
          _parse('* r\n**_< a\n**[#red]< b\n**(k)[#red] c\n**[#red](l)_ d')
              .root!
              .children;
      const red = Color(0xFFFF0000);
      expect([
        for (final n in nodes)
          (n.text, n.side == MindmapSide.left, n.boxless, n.color, n.alias)
      ], [
        ('a', true, true, null, null),
        ('b', true, false, red, null),
        ('c', false, false, red, 'k'),
        ('d', false, true, red, 'l'),
      ]);
    });

    test('reads names and links', () {
      final d = _parse('* r\n'
          '** "Some text" as t\n'
          '**(u) U\n'
          't -> u <<foo>>\n'
          'u ..> t #blue\n'
          't <- u #line:red;line.dashed\n'
          't --> u : label');
      expect(d.root!.children.first.text, 'Some text');
      expect([
        for (final l in d.links) (l.from, l.to, l.stereotype, l.color)
      ], [
        ('t', 'u', 'foo', null),
        ('u', 't', null, const Color(0xFF0000FF)),
        ('u', 't', null, const Color(0xFFFF0000)),
        ('t', 'u', null, null),
      ]);
    });

    test('rejects links to unknown nodes', () {
      expect(() => _parse('* r\n**(a) a\na -> b'),
          throwsA(isA<ParserException>()));
    });
  });

  group('layout', () {
    test('an empty diagram draws nothing', () {
      expect(_draw('').shapes, isEmpty);
    });

    test('puts the first level side by side', () {
      final r = _rects(_draw('* r\n** a\n** b\n**< c'));
      expect(r['a']!.top - r['r']!.bottom, closeTo(40, 0.01));
      expect(r['a']!.left - r['c']!.right, closeTo(20, 0.01));
      expect(r['b']!.left - r['a']!.right, closeTo(20, 0.01));
      expect(r['r']!.center.dx,
          closeTo((r['c']!.center.dx + r['b']!.center.dx) / 2, 0.01));
    });

    test('stacks deeper levels on both sides of a trunk', () {
      final r = _rects(_draw('* r\n** a\n*** b\n*** c\n***< d'));
      final trunk = r['a']!.center.dx;
      expect(r['b']!.left - trunk, closeTo(10, 0.01));
      expect(trunk - r['d']!.right, closeTo(10, 0.01));
      expect(r['b']!.top, r['d']!.top);
      expect(r['b']!.top - r['a']!.bottom, closeTo(15, 0.01));
      expect(r['c']!.top - r['b']!.bottom, closeTo(15, 0.01));
    });

    test('keeps left descendants off the trunk', () {
      final r = _rects(_draw('* r\n** a\n*** b\n****< long name'));
      expect(r['long name']!.left - r['a']!.center.dx, closeTo(10, 0.01));
    });

    test('an empty node without a box only joins its children', () {
      final r = _rects(_draw('* r\n**_\n*** a\n*** b'));
      expect(r['a']!.top - r['r']!.bottom, closeTo(40, 0.01));
      expect(r['b']!.top, closeTo(r['a']!.bottom, 0.01));
    });

    test('links end at the boxes', () {
      final scene = _draw('<style>\n.foo {\nLineColor red\n}\n</style>\n'
          '* r\n**(a) a\n**(b) b\na -> b <<foo>>');
      final r = _rects(scene);
      final head = scene.shapes.whereType<ScenePolygon>().single;
      expect(head.fill, const Color(0xFFFF0000));
      expect(head.points.first.dx, closeTo(r['b']!.left, 0.01));
      expect(head.points.first.dy, closeTo(r['b']!.center.dy, 0.01));
    });
  });
}
