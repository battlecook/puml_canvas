import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

NetworkDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startnwdiag\n$body\n@endnwdiag\n'))
        as NetworkDiagram;

Scene _draw(String body) =>
    const NetworkLayout().layout(_parse(body), const FlutterTextMeasurer());

/// Position of the text of every server and title.
Map<String, Offset> _texts(Scene scene) => {
      for (final s in scene.shapes)
        if (s is SceneText) s.text: s.offset
    };

/// `name(server:address ...)` of every network.
List<String> _show(NetworkDiagram d) => [
      for (final n in d.networks)
        '${n.visible ? n.name : '-'}(${[
          for (final s in n.nodes)
            s.address == null ? s.name : '${s.name}:${s.address}'
        ].join(' ')})'
    ];

void main() {
  group('parser', () {
    test('merges the attributes of a server', () {
      final d = _parse('nwdiag {\n'
          'network a {\n'
          'x [address = "1, 2", shape = cloud];\n'
          '}\n'
          'network b {\n'
          'x [address = 3, description = "a [b] = c"]\n'
          '}\n'
          'x [color = "#FF0000"];\n'
          '}');
      expect(_show(d), ['a(x:1, 2)', 'b(x:3)']);
      final x = d.servers.single;
      expect(x.shape, ElementKind.cloud);
      expect(x.description, 'a [b] = c');
      expect(x.color, const Color(0xFFFF0000));
    });

    test('reads networks and groups', () {
      final d = _parse('network a {\n'
          'address = "10.0.0.0/8"\n'
          'description = "A"\n'
          'color = red\n'
          'width = full\n'
          'group g {\n'
          'description = "G"\n'
          'color = "pink";\n'
          'x;\n'
          'y [address = "1"];\n'
          '}\n'
          '}');
      final a = d.networks.single;
      expect(
          (a.address, a.description, a.fullWidth), ('10.0.0.0/8', 'A', true));
      expect(a.color, const Color(0xFFFF0000));
      expect(_show(d), ['a(x y:1)']);
      expect(d.groups.single.description, 'G');
      expect(d.groups.single.members, ['x', 'y']);
    });

    test('puts connected servers in rows of their own', () {
      expect(_show(_parse('i [shape = cloud];\ni -- r;\nnetwork n {\nr;\n}')),
          ['-(i)', '-(i r)', 'n(r)']);
      expect(_show(_parse('network n {\na;\nb;\n}\na -- c;\nb -- d;\nc -- e;')),
          ['n(a b)', '-(a c b d)', '-(c e)']);
    });

    test('puts servers without a network in the first one', () {
      expect(
          _show(_parse('group {\nx;\nq;\n}\n'
              'network a {\nx;\n}\nnetwork b {\ny;\n}\nz;')),
          ['a(x z q)', 'b(y)']);
    });

    test('skips comments and reads several statements in a line', () {
      final d = _parse('// one\n'
          'network a { x; y [address = "http://h"]; } // two\n'
          '/* three\n'
          'z; */\n'
          "' four\n"
          'network b { /* five */ y [address = "2",\n'
          'color = red]; }');
      expect(_show(d), ['a(x y:http://h)', 'b(y:2)']);
      expect(d.servers.last.color, const Color(0xFFFF0000));
    });

    test('reads decorations and styles', () {
      final d = _parse('title T\n'
          '<style>\nnwdiagDiagram {\nserver {\nFontSize 20\n}\n}\n</style>\n'
          'network a {\ntitle;\n}\nlegend\nL\nend legend');
      expect(d.decorations.title, 'T');
      expect(d.decorations.legend!.text, 'L');
      expect(d.servers.single.name, 'title');
      expect(d.style!.value('nwdiagDiagram', 'server', 'FontSize'), '20');
    });

    test('rejects what is no statement', () {
      expect(() => _parse('network a {\nfoo bar;\n}'),
          throwsA(isA<ParserException>()));
    });
  });

  group('layout', () {
    test('draws a server of two networks once', () {
      final scene = _draw('network a {\nx;\n}\nnetwork b {\nx;\ny;\n}');
      final names = [
        for (final s in scene.shapes)
          if (s is SceneText) s.text
      ];
      expect(names..sort(), ['a', 'b', 'x', 'y']);
      final at = _texts(scene);
      expect(at['x']!.dy, inExclusiveRange(at['a']!.dy, at['b']!.dy));
      expect(at['y']!.dy, greaterThan(at['b']!.dy));
    });

    test('keeps the column of a passing line free', () {
      final at = _texts(_draw('network a {\nx;\ny;\n}\n'
          'network b {\ny;\nz;\n}\n'
          'network c {\nx;\n}'));
      expect(at['z']!.dx, closeTo(at['y']!.dx, 5));
    });

    test('puts groups right of the other servers', () {
      final at = _texts(_draw('group {\nx;\nz;\n}\n'
          'network a {\nx;\ny;\n}\n'
          'network b {\nz;\nw;\n}'));
      expect(at['x']!.dx, greaterThan(at['y']!.dx));
      expect(at['z']!.dx, closeTo(at['x']!.dx, 5));
      expect(at['w']!.dx, closeTo(at['y']!.dx, 5));
    });

    test('splits addresses and descriptions at a comma', () {
      final at = _texts(_draw(
          'network a {\nx [address = "1, 2", description = "p, q\\nr"];\n}'));
      expect(at.keys, containsAll(['1', '2', 'p', 'q', 'r']));
    });

    test('grows for a long address', () {
      const long = '192.168.100.100.and.more';
      final scene = _draw('network a {\nx;\ny [address = "$long"];\n}');
      final width = const FlutterTextMeasurer()
          .measure(long, const TextStyle(fontSize: 11))
          .width;
      expect(_texts(scene)[long]!.dx + width, lessThan(scene.size.width));
    });

    test('draws nodes that are not in servers', () {
      const d = NetworkDiagram(networks: [
        NetworkSegment(name: 'a', nodes: [NetworkNode(name: 'x')])
      ]);
      final scene =
          const NetworkLayout().layout(d, const FlutterTextMeasurer());
      expect(_texts(scene).keys, containsAll(['a', 'x']));
    });

    test('has a size without networks', () {
      expect(_draw('nwdiag {\n}').size.isEmpty, isFalse);
    });
  });
}
