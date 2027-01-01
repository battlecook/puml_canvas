import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';
import 'package:puml_canvas/src/layout/archimate_icons.dart';
import 'package:puml_canvas/src/text/sprite_codec.dart';

class _Measurer implements TextMeasurer {
  @override
  Size measure(String text, TextStyle style) =>
      Size(text.length * 8.0, style.fontSize ?? 14);
}

Scene _scene(String body) => const AutoLayout().layout(
    Parser().parse(Lexer()
        .tokenize(Preprocessor().preprocess('@startuml\n$body\n@enduml\n'))),
    _Measurer());

SceneText _text(Scene scene, String text) =>
    scene.shapes.whereType<SceneText>().firstWhere((t) => t.text == text);

void main() {
  // The same 20 x 13 picture in every format.
  List<List<double>> square(int levels, String data) => decodeSprite([data],
      width: 20, height: 13, levels: levels, packed: true)!;

  group('sprite data', () {
    test('packed pictures', () {
      final four = square(4,
          'XOwr0S1000BXil_CiNUdn0N2icKbN2Sg0NwguZXHgMr2CQ58LE94pBQKJrGwEw7y');
      expect(four, hasLength(13));
      expect(
          four.first.take(6).map((v) => (v * 3).round()), [0, 2, 2, 0, 2, 1]);
      final sixteen = square(
          16,
          'PSx50K0X3C3Gu0xxJ_jTaEk3jY55lCCOj49AX81yaUsffOM0u2_Ig9VIINQaU96vI9'
          'vq7i3Tf1ug2T_JWVKW_v4yYNpUx6hFoJkZJwj4ZvjgOpW8LZ8x');
      expect(sixteen.first.take(6).map((v) => (v * 15).round()),
          [0, 11, 10, 0, 8, 7]);
    });

    test('rows of 4 and 8 grey levels are stacked', () {
      final four =
          decodeSprite(['EeY9aH5KH4G00000000C'], height: 3, levels: 4)!;
      expect(four, hasLength(3));
      expect(
          four.first.take(6).map((v) => (v * 3).round()), [0, 2, 2, 0, 2, 1]);
      final eight =
          decodeSprite(['6je4ZO3IG2H819800007'], height: 1, levels: 8)!;
      expect(
          eight.single.take(6).map((v) => (v * 7).round()), [0, 5, 5, 0, 4, 3]);
    });

    test('damaged data is refused', () {
      expect(decodeSprite(['zzzz'], width: 4, height: 4, packed: true), isNull);
      expect(decodeSprite([''], width: 4, height: 4, packed: true), isNull);
    });
  });

  test('symbols have aliases with and without a layer', () {
    for (final name in [
      'process', 'business-process', 'technology-process-filled', //
      'application-data-object', 'strategy-course-of-action', 'junction-or',
    ]) {
      expect(ArchimateIcon.of(name), isNotNull, reason: name);
    }
    expect(ArchimateIcon.of('no-such-thing'), isNull);
  });

  test('sprites stand in lines of text and in legends', () {
    final scene = _scene(r'sprite $p jar:archimate/business-process'
        '\n'
        r'rectangle "with <$p> icon" as a'
        '\n'
        'legend\n'
        r'<$p> process'
        '\nendlegend');
    final before = _text(scene, 'with '), after = _text(scene, ' icon');
    expect(after.offset.dx - before.offset.dx, closeTo(40 + 20 * 14 / 13, 0.1));
    expect(after.offset.dy, before.offset.dy);
    expect(_text(scene, ' process'), isNotNull);
  });

  test('library elements have round or cut corners and wide boxes', () {
    final scene = _scene('!include <archimate/Archimate>\n'
        'Business_Service(a, "x")\nMotivation_Goal(b, "y")\n'
        'Rel_Flow(a, b, "why")');
    final boxes = [
      for (final p in scene.shapes.whereType<ScenePath>())
        if (p.path.getBounds().width.round() == 140) p
    ];
    expect(boxes, hasLength(2));
    for (final box in boxes) {
      final r = box.path.getBounds();
      expect(box.path.contains(r.topLeft + const Offset(1, 1)), isFalse);
      expect(r.height, closeTo(52, 0.5));
    }
    // Quotes around arguments are not part of the text.
    expect(_text(scene, 'why').textStyle.fontSize, 12);
  });

  test('`hide stereotype`', () {
    final scene = _scene('hide stereotype\nrectangle a <<s>>');
    expect(scene.shapes.whereType<SceneText>().map((t) => t.text), ['a']);
  });

  test('unconnected parts stack upwards from left to right', () {
    final scene = _scene('left to right direction\n'
        '(a1) --> (a2)\n(b1) --> (b2)\nrectangle R {\n(c1)\n(c2)\n'
        'c1 --> c2\n}');
    double y(String t) => _text(scene, t).offset.dy;
    expect(y('b1'), lessThan(y('a1')));
    expect(y('c1'), lessThan(y('b1')));
    final row = _scene('left to right direction\n(x1)\n(x2)');
    expect(_text(row, 'x2').offset.dy, lessThan(_text(row, 'x1').offset.dy));
    // From three on they form a grid in the order of the source.
    final grid = _scene('left to right direction\n(x1)\n(x2)\n(x3)');
    expect(_text(grid, 'x1').offset.dy, lessThan(_text(grid, 'x2').offset.dy));
  });

  test('the name of an interface takes no room but stays in the picture', () {
    final scene = _scene('() "a rather long name" as i\n[c] --> i');
    final name = _text(scene, 'a rather long name');
    expect(name.offset.dx, greaterThanOrEqualTo(0));
    expect(scene.size.width, greaterThanOrEqualTo(name.offset.dx + 18 * 8));
    expect(scene.size.height, greaterThanOrEqualTo(name.offset.dy + 14));
  });
}
