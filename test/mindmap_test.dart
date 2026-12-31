import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

MindmapDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startmindmap\n$body\n@endmindmap\n'))
        as MindmapDiagram;

Scene _draw(String body) =>
    const MindmapLayout().layout(_parse(body), const FlutterTextMeasurer());

/// `text(child child)`, with `<` before nodes on the left.
String _show(MindmapNode n) => [
      if (n.side == MindmapSide.left) '<',
      n.text.trim(),
      if (n.children.isNotEmpty) '(${n.children.map(_show).join(' ')})',
    ].join();

String _tree(String body) => _parse(body).roots.map(_show).join(' | ');

/// Filled shapes in the order of the nodes.
List<ScenePath> _boxes(Scene scene) => [
      for (final s in scene.shapes)
        if (s is ScenePath && s.fill.a > 0) s
    ];

List<ScenePath> _lines(Scene scene) => [
      for (final s in scene.shapes)
        if (s is ScenePath && s.fill.a == 0) s
    ];

List<Rect> _rects(String body) =>
    [for (final box in _boxes(_draw(body))) box.path.getBounds()];

void main() {
  group('parser', () {
    test('reads levels from markers', () {
      expect(_tree('* r\n** a\n*** b\n** c'), 'r(a(b) c)');
      expect(_tree('# r\n## a\n## b'), 'r(a b)');
    });

    test('reads levels from the indentation of a list', () {
      expect(_tree('* r\n * a\n  * b\n * c'), 'r(a(b) c)');
      expect(_tree('* r\n\t* a\n\t\t* b\n* s'), 'r(a(b)) | s');
    });

    test('takes sides from signs and directives', () {
      expect(_tree('+ r\n++ a\n-- b\n--- c'), 'r(a <b(<c))');
      expect(
          _tree('* r\n** a\nleft side\n** b\nright side\n** c'), 'r(a <b c)');
      expect(_tree('* r\n-** a\n+** b'), 'r(<a b)');
      expect(_tree('right to left direction\n* r\n** a\n++ b'), '<r(<a b)');
      expect(_tree('* r\n** 200 left side'), 'r(200 left side)');
    });

    test('reads colours, stereotypes and missing boxes', () {
      final nodes = _parse('* r\n'
              '**[#red] a <<x>> <<y>>\n'
              '**_ b\n'
              '**[#0000FF]_ c\n'
              '**[#red;line:blue] d')
          .roots
          .single
          .children;
      expect(nodes[0].color, const Color(0xFFFF0000));
      expect(nodes[0].stereotypes, ['x', 'y']);
      expect(nodes[1].boxless, isTrue);
      expect(
          (nodes[2].boxless, nodes[2].color), (true, const Color(0xFF0000FF)));
      expect(nodes[3].text, '[#red;line:blue] d');
      expect(() => _parse('*[#nope] r'), throwsA(isA<ParserException>()));
    });

    test('reads text of several lines', () {
      final nodes = _parse('* r\n'
              '**[#red]:a;b\n* c\n  d; <<x>>\n'
              '**:<code>\nf();\n</code>\n;\n'
              '**:one;\n'
              '** g\\nh')
          .roots
          .single
          .children;
      expect([
        for (final n in nodes) n.text
      ], [
        'a;b\n* c\n  d',
        '<code>\nf();\n</code>\n',
        'one',
        'g\nh',
      ]);
      expect(nodes.first.stereotypes, ['x']);
    });

    test('a missing ; takes only the first line', () {
      expect(_tree('* r\n**: a\n** b'), 'r(a b)');
    });

    test('rejects other lines', () {
      expect(() => _parse('* r\nhello'), throwsA(isA<ParserException>()));
    });
  });

  group('layout', () {
    test('an empty diagram draws nothing', () {
      expect(_draw('').shapes, isEmpty);
    });

    test('centres a node on its children', () {
      final [root, a, b, c] = _rects('* r\n** a\n** b\n** c');
      expect(root.left, 10);
      expect(a.left - root.right, 50);
      expect(b.top - a.bottom, 20);
      expect(root.center.dy, closeTo(b.center.dy, 0.01));
      expect({a.left, b.left, c.left}, hasLength(1));
    });

    test('a short node lies beside the children of its brother', () {
      const tree = '* r\n** long name\n*** a\n*** b\n*** c\n';
      final short = _rects('$tree** x'), wide = _rects('$tree** xxxxxxxxxxxxx');
      expect(short[5].top - short[1].bottom, closeTo(20, 0.01));
      expect(wide[5].top - wide[4].bottom, closeTo(20, 0.01));
    });

    test('puts the left side to the left', () {
      final [root, right, left] = _rects('* r\n** a\n-- b');
      expect(left.left, 10);
      expect(root.left - left.right, 50);
      expect(right.left - root.right, 50);
      expect(root.center.dy, closeTo(left.center.dy, 0.01));
    });

    test('grows down and up', () {
      final [root, below, above] =
          _rects('top to bottom direction\n* r\n** a\n-- b');
      expect(below.top - root.bottom, closeTo(25, 0.01));
      expect(root.top - above.bottom, closeTo(25, 0.01));
      expect(above.top, 10);
    });

    test('stacks several roots', () {
      final [r1, a, r2] = _rects('* r1\n** a\n* r2');
      expect(r1.left, r2.left);
      expect(r2.top - a.bottom, 20);
    });

    test('draws only text for a node without a box', () {
      final scene = _draw('* r\n**_ a\n**_ b');
      expect(_boxes(scene), hasLength(1));
      expect(_lines(scene), hasLength(2));
      expect(scene.shapes.whereType<SceneText>().map((t) => t.text),
          ['r', 'a', 'b']);
    });
  });

  group('style', () {
    List<Color> fills(String rules) => [
          for (final box in _boxes(_draw('<style>\n$rules\n</style>\n'
              '* r\n** a <<x>>\n*** b\n** c')))
            box.fill
        ];
    const red = Color(0xFFFF0000), blue = Color(0xFF0000FF);
    const none = Color(0xFFF1F1F1);
    String rule(String selector, String color) =>
        '$selector {\nBackgroundColor $color\n}\n';

    test('selects by kind, depth and class', () {
      expect(fills(rule('node', 'red')), [red, red, red, red]);
      expect(fills(rule('rootNode', 'red')), [red, none, none, none]);
      expect(fills(rule('leafNode', 'red')), [none, none, red, red]);
      expect(fills(rule(':depth(1)', 'red')), [none, red, none, red]);
      expect(fills(rule('.x', 'red')), [none, red, none, none]);
      expect(fills(rule('.x *', 'red')), [none, red, red, none]);
      expect(fills('mindmapDiagram {\n${rule('node', 'red')}}'),
          [red, red, red, red]);
      expect(fills('wbsDiagram {\n${rule('node', 'red')}}'),
          [none, none, none, none]);
    });

    test('the last rule wins, but classes come first', () {
      expect(
          fills('${rule('.x', 'blue')}${rule('leafNode', 'blue')}'
              '${rule('node', 'red')}'),
          [red, blue, red, red]);
    });

    test('lines take the style of the node they start from', () {
      final lines = _lines(_draw('<style>\narrow {\nLineColor red\n}\n'
          '.x {\nLineColor blue\nLineStyle 4\n}\n</style>\n'
          '* r\n** a <<x>>\n*** b'));
      expect([for (final l in lines) l.stroke], [red, blue]);
      expect([for (final l in lines) l.dash], [null, (4.0, 4.0)]);
    });

    test('wraps at MaximumWidth', () {
      final scene = _draw('<style>\nnode {\nMaximumWidth 60\n}\n</style>\n'
          '* some words that need several lines');
      expect(scene.shapes.whereType<SceneText>().length, greaterThan(2));
    });

    test('skinparam gives way to <style>', () {
      final boxes = _boxes(_draw('skinparam nodeBackgroundColor red\n'
          '<style>\nleafNode {\nBackgroundColor blue\n}\n</style>\n'
          '* r\n** a'));
      expect([for (final b in boxes) b.fill], [red, blue]);
    });
  });

  test('shows what is in <code> as it is', () {
    final scene = _draw('*:<code>\n**a** <b>\n...\n</code>;');
    final texts = scene.shapes.whereType<SceneText>().toList();
    expect(texts, hasLength(2));
    expect(parseInlineMarkup(texts[0].text, texts[0].textStyle).toPlainText(),
        '**a** <b>');
    expect(_lines(scene), isEmpty);
  });
}
