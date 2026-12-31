import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

RegexDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startregex\n$body\n@endregex\n'))
        as RegexDiagram;

String _show(RegexNode n) => switch (n) {
      RegexLiteral(:final text) => "'$text'",
      RegexToken(:final text) => '<$text>',
      RegexSet(:final items, :final negated) =>
        '${negated ? '^' : ''}[${items.join(' ')}]',
      RegexSequence(:final items) => '(${items.map(_show).join(' ')})',
      RegexAlternation(:final items) => '{${items.map(_show).join('|')}}',
      RegexRepetition(:final inner, :final quantifier) =>
        '${_show(inner)}$quantifier',
      RegexGroup(:final name, :final inner) => '$name=${_show(inner)}',
      RegexLookaround(:final mark, :final inner) => '$mark${_show(inner)}',
    };

void main() {
  for (final (source, tree) in [
    (r'abc', "'abc'"),
    (r'ab+c', "('a' 'b'+ 'c')"),
    (r'(ab)c', "'abc'"),
    (r'a+?b*+c{1,2}?', "('a'+ 'b'* 'c'{1,2})"),
    (r'a|(b|c)|d', "{'a'|'b'|'c'|'d'}"),
    (r'a|', "{'a'|()}"),
    (r'\d\.\n\1', r"(<\d> '.' <\n> <\1>)"),
    (r'\p{Lu}\x{41}\u0041\k<n>', r'(<\p{Lu}> <\x{41}> <\u0041> <\k<n>>)'),
    (r'[^a-z\]_-]', '^[a-z ] _ -]'),
    (r'[]a]', '[] a]'),
    (r'[[:alpha:]]', '<:alpha:>'),
    (r'[[:alpha:]0-9]', '[:alpha: 0-9]'),
    (r'[a-z&&[^b]]', '[a-z && [^b]]'),
    (r'(?<year>\d{4})', r'year=<\d>{4}'),
    (r'(?=a)(?!b)(?<=c)(?<!d)(?:e)', "(?='a' ?!'b' ?<='c' ?<!'d' 'e')"),
    (r'(?i)a', "(<(?i)> 'a')"),
  ]) {
    test('parses $source', () => expect(_show(_parse(source).root), tree));
  }

  test('rejects broken expressions', () {
    for (final source in ['(a', 'a)', '*a', '[', r'a\']) {
      expect(() => _parse(source), throwsA(isA<ParserException>()),
          reason: source);
    }
  });

  test('names classes in several languages', () {
    expect(
        _show(_parse('!option language de\n!option useDescriptiveNames true\n'
                r'\d.')
            .root),
        '(<Ziffer> <BeliebigesZeichen>)');
  });

  test('draws text as it is written', () {
    final scene = const RegexLayout()
        .layout(_parse(r'\n<b>x</b>'), const FlutterTextMeasurer());
    expect([
      for (final s in scene.shapes)
        if (s is SceneText) parseInlineMarkup(s.text, s.textStyle).toPlainText()
    ], [
      r'\n',
      '<b>x</b>'
    ]);
  });
}
