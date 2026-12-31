import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

EbnfDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startebnf\n$body\n@endebnf\n'))
        as EbnfDiagram;

String _show(EbnfExpr? e) => switch (e) {
      null => 'error',
      EbnfTerminal(:final value) => '"$value"',
      EbnfNonTerminal(:final name) => name,
      EbnfSpecial(:final text) => '?$text?',
      EbnfSequence(:final items) => '(${items.map(_show).join(' ')})',
      EbnfAlternation(:final items) => '<${items.map(_show).join('|')}>',
      EbnfGroup(:final inner) => _show(inner),
      EbnfOptional(:final inner) => '${_show(inner)}?',
      EbnfRepetition(:final inner, :final atLeastOnce) =>
        '${_show(inner)}${atLeastOnce ? '+' : '*'}',
      EbnfCount(:final count, :final inner) => '$count×${_show(inner)}',
      EbnfException(:final inner, :final except) =>
        '${_show(inner)}!${_show(except)}',
      EbnfAnnotated(:final inner, :final note, :final above) =>
        above ? '{$note}${_show(inner)}' : '${_show(inner)}{$note}',
      EbnfEmpty() => 'empty',
    };

void main() {
  for (final (source, tree) in [
    ('a, b | c', '<(a b)|c>'),
    ('(a | b), c', '(<a|b> c)'),
    ("[a], {b}, {c}-, 'x\"y'", '(a? b* c+ "x"y")'),
    ('3 * a - b', '3×a!b'),
    ('2 * 3 * [a]', '2×3×a?'),
    ('a-b - c', 'a-b!c'),
    ('a (* one *), (* two *) b', '(a{one} {two}b)'),
    ('{a}- (* rep *)', 'a+{rep}'),
    ('? A - "Z"; ?', '? A - "Z"; ?'),
    ('été\n  | 한글', '<été|한글>'),
    ('', 'empty'),
    ('a b', 'error'),
    ('(a', 'error'),
    ('a -', 'error'),
    ('[]', 'error'),
  ]) {
    test(
        'parses $source',
        () => expect(
            _show(_parse('r = $source;').rules.single.expression), tree));
  }

  test('keeps comments between rules and on names', () {
    final d = _parse('title T\n(* first *)\na (* name *) = b;\n(* last *)');
    expect(d.decorations.title, 'T');
    expect(
        d.items.whereType<EbnfRemark>().map((r) => r.text), ['first', 'last']);
    expect(d.rules.single.note, 'name');
  });

  test('a rule may be called like a statement', () {
    expect(_parse('title = "x";').rules.single.name, 'title');
  });

  test('draws the other rules when one is wrong', () {
    final scene = const EbnfLayout()
        .layout(_parse('a = b c;\nd = e;'), const FlutterTextMeasurer());
    expect([
      for (final s in scene.shapes)
        if (s is SceneText) s.text
    ], [
      'a',
      'Syntax error!',
      'd',
      'e'
    ]);
  });
}
