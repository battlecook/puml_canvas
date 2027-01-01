import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';
import 'package:puml_canvas/src/text/theme.dart';

Scene _scene(String body, [String kind = 'uml']) {
  final source = Preprocessor().preprocess('@start$kind\n$body\n@end$kind\n');
  return const AutoLayout().layout(
      Parser().parse(Lexer().tokenize(source)), const FlutterTextMeasurer());
}

Set<Color> _fills(Scene scene) => {
      for (final s in scene.shapes)
        switch (s) {
          ScenePath(:final fill) ||
          SceneBox(:final fill) ||
          SceneNote(:final fill) =>
            fill,
          _ => const Color(0x00000000),
        }
    };

const _samples = {
  'uml': [
    'title T\nlegend\nl\nend legend\nA -> B : x\nnote right: n\nalt q\nB -> A\nend',
    'class A {\n+x\n}\ninterface I\nA --> I\nnote left of A : n',
    'package P {\ncomponent C\n}\nactor U\nU --> C',
    '[*] --> S\nS --> [*]',
    '|L|\nstart\nif (c?) then (y)\n:a;\nelse (n)\n:b;\nendif\nstop',
    'robust R\n@0\nR is a\n@5\nR is b',
  ],
  'nwdiag': ['nwdiag {\nnetwork n {\na;\nb;\n}\n}'],
  'mindmap': ['* a\n** b'],
  'wbs': ['* a\n** b'],
  'json': ['{"a": {"b": 1}}'],
  'gantt': ['[a] lasts 3 days\n-- s --\n[b] lasts 2 days'],
  'ebnf': ['a = "b";'],
  'regex': ['a[bc]'],
};

void main() {
  test('every theme draws every kind of diagram', () {
    for (final name in themeNames) {
      for (final MapEntry(key: kind, value: bodies) in _samples.entries) {
        for (final body in bodies) {
          final scene = _scene('!theme $name\n$body', kind);
          expect(scene.shapes, isNotEmpty, reason: '$name $kind');
          expect(scene.size.isFinite, isTrue, reason: '$name $kind');
        }
      }
    }
  });

  test('a theme sets the page and the elements', () {
    final scene = _scene('!theme amiga\nrectangle a');
    expect(scene.background, const Color(0xFF0B58A8));
    expect(_fills(scene), contains(const Color(0xFF0B58A8)));
  });

  test('what follows a theme overrides it, what comes before does not', () {
    const red = Color(0xFFFF0000);
    for (final own in [
      'skinparam rectangleBackgroundColor #FF0000',
      '<style>\nrectangle {\nBackgroundColor #FF0000\n}\n</style>',
    ]) {
      expect(
          _fills(_scene('!theme cerulean\n$own\nrectangle a')), contains(red));
      expect(_fills(_scene('$own\n!theme cerulean\nrectangle a')),
          isNot(contains(red)));
    }
  });

  test('themes reset by _none_ leave no trace', () {
    final plain = _scene('rectangle a');
    final reset = _scene('!theme amiga\n!theme _none_\nrectangle a');
    expect(reset.size, plain.size);
    expect(_fills(reset), _fills(plain));
  });

  test('gradients have two colours and a direction', () {
    for (final (mark, end) in [
      ('-', GradientEnd.bottom),
      ('|', GradientEnd.right),
      ('/', GradientEnd.bottomRight),
      ('\\', GradientEnd.topRight),
    ]) {
      final color = tryParseColor('#red${mark}blue');
      expect(color, isA<GradientColor>());
      expect((color! as GradientColor).end, end);
    }
    expect(_fills(_scene('rectangle a #red|blue')).whereType<GradientColor>(),
        isNotEmpty);
  });

  test('shadows follow the skin parameter and the style', () {
    double most(String body) =>
        _scene(body).shapes.fold(0, (m, s) => s.shadow > m ? s.shadow : m);
    expect(most('rectangle a'), 0);
    expect(most('skinparam shadowing true\nrectangle a'), 3);
    expect(
        most('<style>\nrectangle {\nShadowing 7\n}\n</style>\nrectangle a'), 7);
    expect(most('skinparam shadowing true\nusecase a'), 0);
  });

  test('handwritten lines are asked for', () {
    expect(_scene('A -> B').handwritten, isFalse);
    expect(_scene('!option handwritten true\nA -> B').handwritten, isTrue);
    expect(_scene('!theme sketchy\nA -> B').handwritten, isTrue);
  });

  test('themes set the size of the letters of classes', () {
    double radius(String theme) => _scene('!theme $theme\nclass A')
        .shapes
        .whereType<SceneSpot>()
        .single
        .radius;
    expect(radius('cerulean'), 10);
    expect(radius('mono'), 8);
    expect(radius('vibrant'), 11);
  });
}
