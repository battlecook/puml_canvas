import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';
import 'package:puml_canvas/src/text/svg_picture.dart';

Diagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startuml\n$body\n@enduml\n'));

Scene _layout(String body) =>
    const AutoLayout().layout(_parse(body), const FlutterTextMeasurer());

SvgShape _shape(String body) =>
    SvgPicture.parse('<svg viewBox="0 0 40 30">$body</svg>')!.shapes.single;

void main() {
  const red = Color(0xFFFF0000);

  test('the view box gives the size, then width and height', () {
    Size? size(String attributes) =>
        SvgPicture.parse('<svg $attributes></svg>')?.size;
    expect(
        size('width="60" height="60" viewBox="0 0 20 10"'), const Size(20, 10));
    expect(size('width="20px" height="30"'), const Size(20, 30));
    expect(size('width="20"'), isNull);
  });

  test('paths take all commands, relative ones and packed flags', () {
    Rect bounds(String d) => svgPath(d).getBounds();
    expect(bounds('M5 5h10v20H5z'), const Rect.fromLTRB(5, 5, 15, 25));
    expect(bounds('m5,5 10,0 0,10'), const Rect.fromLTRB(5, 5, 15, 15));
    expect(bounds('M0 0L1.5.5'), const Rect.fromLTRB(0, 0, 1.5, 0.5));
    final arc = bounds('M0 10a10 10 0 0120 0');
    expect(arc.width, closeTo(20, 0.1));
    expect(arc.top, closeTo(0, 0.1));
    expect(bounds('M0 0C0 10 10 10 10 0S20-10 20 0').right, 20);
    expect(bounds('M0 0Q5 10 10 0T20 0').right, 20);
    for (final broken in ['', 'L5 5', 'M', 'M1', 'M1 1L', 'M1 1 X', 'M0 0Z5']) {
      expect(() => bounds(broken), returnsNormally, reason: broken);
    }
  });

  test('groups pass on transforms and colours', () {
    final shape = _shape('<g transform="translate(10 5)" fill="red">'
        '<g transform="scale(2)"><rect x="1" y="1" width="4" height="3"/>'
        '</g></g>');
    expect(shape.fill, red);
    expect(shape.path.getBounds(), const Rect.fromLTRB(12, 7, 20, 13));
  });

  test('styles, outlines and gradients', () {
    final ring = _shape('<circle cx="9" cy="9" r="4" '
        'style="fill:none;stroke:rgb(255,0,0);stroke-width:3"/>');
    expect(ring.filled, isFalse);
    expect(ring.stroke, red);
    expect(ring.strokeWidth, 3);
    expect(
        _shape('<defs><linearGradient id="g"><stop stop-color="red"/>'
                '<stop offset="1" stop-color="blue"/></linearGradient></defs>'
                '<ellipse cx="5" cy="5" rx="5" ry="3" fill="url(#g)"/>')
            .fill,
        isA<GradientColor>());
  });

  test('a sprite may span lines and takes a scale and a colour', () {
    final scene = _layout('sprite foo <svg viewBox="0 0 20 20">\n'
        '<path fill="black" d="M0 0h20v20h-20z"/>\n</svg>\n'
        r'rectangle "<$foo{scale=2,color=red}>" as a');
    final picture = scene.shapes
        .whereType<ScenePath>()
        .firstWhere((p) => p.fill.toARGB32() == red.toARGB32());
    expect(picture.path.getBounds().width, greaterThan(39));
  });

  test('a sprite stands in for the letter of a class', () {
    final scene = _layout(
        'sprite foo <svg viewBox="0 0 20 20"><circle cx="9" cy="9" r="9" '
        r'fill="red"/></svg>'
        '\n'
        r'class A <<($foo) x>>');
    expect(scene.shapes.whereType<SceneSpot>(), isEmpty);
    expect(scene.shapes.whereType<ScenePath>().where((p) => p.fill == red),
        hasLength(1));
  });

  test('an open picture is an error', () {
    expect(() => _parse('class A\nsprite foo <svg viewBox="0 0 9 9">'),
        throwsA(isA<ParserException>()));
  });

  test('listsprite shows the sprites by name', () {
    final scene = _layout('sprite b <svg viewBox="0 0 9 9"></svg>\n'
        'sprite a <svg viewBox="0 0 9 9"></svg>\nlistsprite');
    expect([for (final t in scene.shapes.whereType<SceneText>()) t.text],
        ['a', 'b']);
    expect(_parse('listsprites'), isA<SpriteListDiagram>());
    expect(_layout('listsprite').shapes.length, greaterThan(200));
    expect(
        () => _parse('class A\nlistsprite'), throwsA(isA<ParserException>()));
  });

  test('`page` for printing changes nothing', () {
    expect(_layout('page 2x2\nclass A').size, _layout('class A').size);
  });
}
