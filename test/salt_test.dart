import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';
import 'package:puml_canvas/src/text/open_iconic.dart';

class _Measurer implements TextMeasurer {
  const _Measurer();
  @override
  Size measure(String text, TextStyle style) => Size(text.length * 6, 14);
}

SaltDiagram parse(String body) =>
    Parser().parse(Lexer().tokenize('@startsalt\n$body\n@endsalt\n'))
        as SaltDiagram;

List<List<SaltCell>> rows(String body) => (parse(body).root as SaltGrid).rows;

SaltCell cell(String text) => rows('{\n$text\n}').single.single;

Scene scene(String body) =>
    const AutoLayout().layout(parse(body), const _Measurer());

Offset at(Scene s, String text) =>
    s.shapes.whereType<SceneText>().firstWhere((t) => t.text == text).offset;

void main() {
  group('widgets', () {
    test('text, buttons and fields', () {
      expect((cell('Some text') as SaltLabel).text, 'Some text');
      expect((cell('.') as SaltLabel).text, '');
      expect((cell('[OK]') as SaltButton).label, 'OK');
      expect((cell('"name  "') as SaltTextField).value, 'name  ');
    });

    test('radio buttons and boxes', () {
      for (final (text, on) in [('()', false), ('( )', false), ('(X)', true)]) {
        final c = cell('$text a') as SaltRadio;
        expect((c.selected, c.label), (on, 'a'), reason: text);
      }
      for (final (text, on) in [('[]', false), ('[ ]', false), ('[x]', true)]) {
        final c = cell('$text a') as SaltCheckbox;
        expect((c.checked, c.label), (on, 'a'), reason: text);
      }
    });

    test('drop lists', () {
      expect((cell('^a^') as SaltDropList).items, isEmpty);
      final open = cell('^a^^ one ^^ two^') as SaltDropList;
      expect(open.label, 'a');
      expect(open.items, ['one', 'two']);
    });

    test('separators', () {
      for (final text in ['--', '==', '..', '~~', '----', '==title==']) {
        expect((cell(text) as SaltSeparator).style, text[0], reason: text);
      }
      expect(cell('____'), isA<SaltLabel>());
    });

    test('sprites', () {
      final r = rows('{\n<<dot\n...\n.X.\n>> | after\n<<dot>>\n}');
      expect((r[0][0] as SaltSprite).rows, ['...', '.X.']);
      expect((r[0][1] as SaltLabel).text, 'after');
      expect(r[1].single, isA<SaltSprite>());
    });
  });

  group('containers', () {
    test('rows and columns', () {
      final r = rows('{\nA | B\nC\n\nD | | E |\nF\n| G\n}');
      expect(r.map((row) => row.length), [2, 1, 4, 1]);
    });

    test('nesting on one and on several lines', () {
      final r = rows('{\nA | {\nB\nC\n} | D\n{+ x | y } | z\n}');
      expect(r, hasLength(2));
      expect((r[0][1] as SaltGrid).rows, hasLength(2));
      expect((r[0][2] as SaltLabel).text, 'D');
      expect((r[1][0] as SaltGrid).frame, SaltFrame.outer);
      expect((r[1][0] as SaltGrid).rows.single, hasLength(2));
      expect((r[1][1] as SaltLabel).text, 'z');
    });

    test('boxes side by side with }| at the end of a line', () {
      final r = rows('{\n{^One\na\n}|\n{^"Two"\nb\n}\n}');
      expect(r.single.map((c) => (c as SaltGrid).title), ['One', 'Two']);
    });

    test('frames and scroll bars', () {
      SaltGrid grid(String flags) => parse('{$flags\na\n}').root as SaltGrid;
      expect(grid('').frame, SaltFrame.none);
      expect(grid('+').frame, SaltFrame.outer);
      expect(grid('#').frame, SaltFrame.all);
      expect(grid('!').frame, SaltFrame.vertical);
      expect(grid('-').frame, SaltFrame.horizontal);
      expect(
          (grid('S').horizontalScroll, grid('S').verticalScroll), (true, true));
      expect((grid('SI').horizontalScroll, grid('SI').verticalScroll),
          (false, true));
      expect((grid('S-').horizontalScroll, grid('S-').verticalScroll),
          (true, false));
    });

    test('trees', () {
      final tree = parse('{T#\n+a | 1\n++b | 2\n}').root as SaltTree;
      expect(tree.frame, SaltFrame.all);
      expect(tree.rows.map((r) => r.depth), [1, 2]);
      expect(tree.rows.last.cells, ['b', '2']);
    });

    test('tabs are horizontal on one line only', () {
      final flat = rows('{\n{/ A | B }\n}').single.single as SaltTabs;
      expect((flat.labels.join(), flat.vertical), ('AB', false));
      final tall = rows('{\n{/\nA\nB\n}\n}').single.single as SaltTabs;
      expect((tall.labels.join(), tall.vertical), ('AB', true));
    });

    test('menus', () {
      final menu = rows('{\n{* File | Edit\nFile | New | - | Quit }\n}')
          .single
          .single as SaltMenu;
      expect(menu.items, ['File', 'Edit']);
      expect(menu.open, {
        'File': ['New', '-', 'Quit']
      });
    });

    test('statements before the braces', () {
      final d = parse('title T\nscale 2\nskinparam backgroundColor red\n'
          '<style>\nsaltDiagram {\nBackgroundColor blue\n}\n</style>\n{\nA\n}');
      expect(d.decorations.title, 'T');
      expect(d.decorations.scale!.factor, 2);
      expect((d.root as SaltGrid).rows, hasLength(1));
    });
  });

  group('layout', () {
    test('columns are shared by the rows', () {
      final s = scene('{\nA long text | x\nB | y\n}');
      expect(at(s, 'x').dx, at(s, 'y').dx);
      expect(at(s, 'y').dy - at(s, 'x').dy, 16);
    });

    test('a spanning cell does not widen its first column', () {
      final s = scene('{#\nA very long text here | *\nB | C\n}');
      expect(at(s, 'C').dx, 5 + 8 + 1);
    });

    test('an open list covers the rows below', () {
      final s = scene('{\n^a^one^two^\nbelow\n}');
      final texts = s.shapes.whereType<SceneText>().map((t) => t.text).toList();
      expect(texts.indexOf('one'), greaterThan(texts.indexOf('below')));
    });

    test('odd input is drawn, too', () {
      for (final body in [
        '',
        '{\n}',
        '{',
        '{+\n}',
        'A | B\n[C]',
        '{\nA\n}}',
        '{\n* | *\n}',
        '{T\n+++ a\n+ b\n}',
        '{*\n}',
        '{/\n}',
        '{\n<<never closed\n...\n}',
        '{S\n{SI\n{S-\nx\n}\n}\n}',
      ]) {
        expect(scene(body).size.isFinite, isTrue, reason: body);
      }
    });
  });

  group('text', () {
    test('sizes and colours icons', () {
      for (final source in [
        '<&cog*3,color=red>',
        '<&cog{scale=3,color=red}>',
      ]) {
        TextStyle? found;
        parseInlineMarkup(source, const TextStyle(fontSize: 12))
            .visitChildren((span) {
          if (span is TextSpan && span.text != null) found = span.style;
          return found == null;
        });
        expect(found?.fontSize, 24, reason: source);
        expect(found?.color, const Color(0xFFFF0000), reason: source);
      }
    });

    test('icons', () {
      final span = parseInlineMarkup('a <&person> b', const TextStyle());
      expect(span.toPlainText(), 'a ${openIconicGlyph('person')} b');
      expect(parseInlineMarkup('<&nothing>', const TextStyle()).toPlainText(),
          '<&nothing>');
    });

    test('markers without a partner stay', () {
      for (final text in ['****', 'a ** b', '____', 'x // y']) {
        expect(parseInlineMarkup(text, const TextStyle()).toPlainText(), text);
      }
    });

    test('lists and headings in the label of an element', () {
      final s = const AutoLayout().layout(
          Parser().parse(Lexer().tokenize('@startuml\nrectangle R [\n'
              '== Title\n* one\n** two\n# first\n# second\n]\n@enduml\n')),
          const _Measurer());
      final texts = s.shapes.whereType<SceneText>().map((t) => t.text);
      expect(texts, containsAll(['Title', 'one', 'two', '1. ', '2. ']));
    });
  });

  group('decorations', () {
    test('surround the drawing', () {
      final s = scene('title T\nheader H\nfooter F\ncaption C\n'
          'legend\nL\nend legend\n{\nA\n}');
      final order = ['H', 'T', 'A', 'L', 'C', 'F'];
      for (var i = 1; i < order.length; i++) {
        expect(at(s, order[i]).dy, greaterThan(at(s, order[i - 1]).dy));
      }
    });

    test('a legend can be on top', () {
      final s = scene('legend top left\nL\nend legend\n{\nA\n}');
      expect(at(s, 'L').dy, lessThan(at(s, 'A').dy));
    });
  });
}
