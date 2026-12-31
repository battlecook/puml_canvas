// Behaviour checked against the official PlantUML 1.2026.10 output.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

class _Measurer implements TextMeasurer {
  @override
  Size measure(String text, TextStyle style) {
    final lines = text.split('\n');
    final widest = lines.map((l) => l.length).reduce((a, b) => a > b ? a : b);
    return Size(widest * 7.0, lines.length * 14.0);
  }
}

Diagram _parse(String source) =>
    Parser().parse(Lexer().tokenize(Preprocessor().preprocess(source)));

ActivityDiagram _activity(String body) =>
    _parse('@startuml\n$body\n@enduml\n') as ActivityDiagram;

Scene _layout(Diagram d) => const AutoLayout().layout(d, _Measurer());

String _pre(String source) => Preprocessor().preprocess(source).trim();

void main() {
  group('preprocessor', () {
    test('arithmetic, concatenation and precedence', () {
      expect(_pre('!\$a = 3\n!\$b = \$a * 2 + 1\n\$b\n'), '7');
      expect(_pre('!\$s = "x" + 3 + 4\n\$s\n'), 'x34');
      expect(_pre('!\$s = 3 + 4 + "x"\n\$s\n'), '7x');
      expect(_pre('!\$s = 10/4\n\$s\n'), '2');
    });

    test('functions with defaults, keywords and recursion', () {
      const f = '!function \$f(\$x, \$y=5)\n!return \$x*2+\$y\n!endfunction\n';
      expect(_pre('$f\$f(4) \$f(1,\$y=1)\n'), '13 3');
      expect(
        _pre('!function \$fact(\$n)\n!if \$n <= 1\n!return 1\n!endif\n'
            '!return \$n * \$fact(\$n - 1)\n!endfunction\n\$fact(5)\n'),
        '120',
      );
    });

    test('loops over arrays and conditions', () {
      expect(_pre('!foreach \$e in ["a","b"]\nk \$e\n!endfor\n'), 'k a\nk b');
      expect(
          _pre('!\$i = 0\n!while \$i < 3\nn \$i\n!\$i = \$i + 1\n!endwhile\n'),
          'n 0\nn 1\nn 2');
    });

    test('a loop that never ends is reported', () {
      expect(() => _pre('!while 1\nx\n!endwhile\n'),
          throwsA(isA<PreprocessorException>()));
    });

    test('JSON values', () {
      expect(
          _pre('!\$j = {"n":"Bob","l":[1,{"z":"q"}]}\n'
              '\$j.n \$j.l[1].z %size(\$j)\n'),
          'Bob q 2');
    });

    test('built-in functions', () {
      expect(_pre('%upper("abc") %strlen("hello") %substr("abcdef",2,3)\n'),
          'ABC 5 cde');
      expect(_pre('%lighten("red", 20) %darken("#3344AA", 10)\n'),
          '#FF3333 #2E3D99');
      expect(_pre('%date("yyyy-MM-dd", 86400*200)\n'), '1970-07-20');
    });

    test('unquoted procedures and invocation by name', () {
      expect(
          _pre('!unquoted procedure R(\$x, \$y="d")\nraw \$x \$y\n'
              '!endprocedure\nR(hello world)\n'),
          'raw hello world d');
      expect(
          _pre('!procedure _ch()\nch\n!endprocedure\n'
              '%invoke_procedure("_"+"ch")\n'),
          'ch');
    });

    test('procedure variables stay local unless declared global', () {
      expect(
          _pre('!procedure \$p()\n!\$loc = "in"\n!global \$glo = "g"\n'
                  '!endprocedure\n\$p()\n\$loc \$glo\n')
              .trim(),
          r'$loc g');
    });

    test('libraries that are not bundled say so', () {
      expect(
          () => _pre('!include <office/Servers/server>\n'),
          throwsA(isA<PreprocessorException>()
              .having((e) => e.message, 'message', contains('not bundled'))));
    });

    test('ArchiMate macros produce elements and relations', () {
      final d = _parse('@startuml\n!include <archimate/Archimate>\n'
          'Motivation_Stakeholder(S, "Holder")\n'
          'Business_Service(B, "Service")\n'
          'Rel_Composition(S, B, "why")\n@enduml\n');
      expect((d as DescriptionDiagram).links, hasLength(1));
      expect(
          _layout(d).shapes.map((s) => switch (s) {
                SceneBox(:final label) => label,
                SceneText(:final text) => text,
                _ => null,
              }),
          containsAll(['Holder', 'Service']));
    });
  });

  group('activity syntax', () {
    test('actions keep punctuation, colours and stereotypes', () {
      final a = _activity('start\n#pink:a; b (c) -> d;\n:in; <<input>>\nstop')
          .nodes
          .whereType<Action>()
          .toList();
      expect(a[0].text, 'a; b (c) -> d');
      expect(a[0].color, isNotNull);
      expect(a[1].stereotype, 'input');
    });

    test('elseif with entry labels', () {
      final d = _activity('if (a?) then (yes)\n:1;\n(no) elseif (b?) then (y)\n'
          ':2;\nelse (none)\n:3;\nendif');
      final block = d.nodes.single as IfBlock;
      expect(block.branches.map((b) => b.condition), ['a?', 'b?']);
      expect(block.branches[1].entryLabel, 'no');
      expect(block.elseLabel, 'none');
    });

    test('switch, backward and arrow styles', () {
      final d = _activity(
          'switch (t?)\ncase (A)\n:1;\ncase (B)\n:2;\nendswitch\n'
          '-[#red,dashed]-> go;\n'
          'repeat\n:x;\nbackward:again;\nrepeat while (more?) is (yes) not (no)');
      expect((d.nodes[0] as SwitchBlock).cases.map((c) => c.label), ['A', 'B']);
      final arrow = d.nodes[1] as ActivityArrow;
      expect((arrow.label, arrow.dashed), ('go', true));
      final loop = d.nodes[2] as RepeatBlock;
      expect(loop.backward?.text, 'again');
      expect((loop.isLabel, loop.notLabel), ('yes', 'no'));
    });

    test('unterminated blocks are errors', () {
      expect(() => _activity('start\nif (a) then\n:x;'),
          throwsA(isA<ParserException>()));
      expect(() => _activity('start\n:never closed'),
          throwsA(isA<ParserException>()));
    });

    test('swimlanes keep their nodes in separate columns', () {
      final d = _activity('|A|\nstart\n:first;\n|#eee|B|\n:second;\nstop');
      expect(d.swimlanes.map((l) => l.id), ['A', 'B']);
      final boxes = {
        for (final b in _layout(d).shapes.whereType<SceneRoundedBox>())
          b.label: b.rect,
      };
      expect(boxes['first']!.right, lessThan(boxes['second']!.left));
    });

    test('sequence diagrams are not mistaken for activities', () {
      expect(
          _parse('@startuml\nA -> B : if (x) then\nB --> A : start\n@enduml'),
          isA<SequenceDiagram>());
    });
  });

  test('sequence lifelines spread to fit the longest label', () {
    const label = 'a label much longer than the participants';
    final scene = _layout(_parse('@startuml\nA -> B : $label\n@enduml'));
    final arrow =
        scene.shapes.whereType<SceneLine>().firstWhere((l) => l.head != null);
    expect((arrow.to.dx - arrow.from.dx).abs(),
        greaterThan(_Measurer().measure(label, const TextStyle()).width));
  });

  group('inline markup', () {
    String plain(String s) =>
        parseInlineMarkup(s, const TextStyle()).toPlainText();

    test('links show their label, or the address without one', () {
      expect(plain('see [[http://x.org the site]]!'), 'see the site!');
      expect(plain('[[http://x.org]]'), 'http://x.org');
      expect(plain('[[http://x.org{tip} label]]'), 'label');
      expect(plain('at http://x.org/a'), 'at http://x.org/a');
      expect(plain('a[[0]] = 1'), 'a0 = 1');
    });

    test('characters by code and by name', () {
      expect(plain('<U+221E> &#8734; <:umbrella:>'), '\u221E \u221E \u2614');
      expect(plain('<:no_such_emoji:>'), '<:no_such_emoji:>');
    });

    test('~ escapes markup', () {
      expect(plain('~__not underlined__'), startsWith('__not underlined'));
      expect(plain('~/home'), '~/home');
    });
  });

  test('mindmap accepts markdown headers and decorations', () {
    final d = _parse('@startmindmap\ntitle T\ncaption C\n# root\n## child\n'
        'legend right\nL\nendlegend\n@endmindmap\n') as MindmapDiagram;
    expect(d.roots.single.text, 'root');
    expect(d.roots.single.children.single.text, 'child');
    expect((d.decorations.title, d.decorations.caption), ('T', 'C'));
    expect(d.decorations.legend!.text, 'L');
  });
}
