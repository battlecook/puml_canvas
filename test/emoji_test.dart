import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/src/text/inline_markup.dart';

void main() {
  List<TextSpan> parse(String text) =>
      parseInlineMarkup(text, const TextStyle(fontSize: 10))
          .children!
          .cast<TextSpan>();

  test('emoji are larger than the text around them', () {
    final spans = parse('x <:1f600:> y');
    expect(spans.map((s) => s.text), ['x ', '\u{1F600}', ' y']);
    expect(spans[1].style!.fontSize, 12);
    expect(spans[1].style!.fontSize! * spans[1].style!.height!,
        moreOrLessEquals(16.25));
  });

  test('emoji may have a colour', () {
    final span = parse('<#red:1f600:>').single;
    expect(span.style!.color, const Color(0xFFFF0000));
    expect(span.text, '\u{1F600}\uFE0E');
  });

  test('characters by code keep the size of the text', () {
    expect(parse('a<U+221E>').single.text, 'a\u221E');
  });
}
