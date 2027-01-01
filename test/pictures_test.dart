import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';
import 'package:puml_canvas/src/text/pictures.dart';

// A PNG of 40 x 30 pixels.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAACgAAAAeCAIAAADRv8uKAAAARklEQVR4nO3U0QkAMAwCUeP+O7e/dYELFG+BB0Ey0tFGXlFVGMwk9lb4/1PPzt9Sx8Vl0IoKY5mjssJY5qisMJY5Kissqgs19wI54rceHQAAAABJRU5ErkJggg==';

void main() {
  test('names and scales in the tag', () {
    expect(readPictureTag(':a.png'), (source: 'a.png', scale: 1.0));
    expect(readPictureTag(' a.png{scale=0.5}'), (source: 'a.png', scale: 0.5));
    expect(readPictureTag(' src="a b.png"'), (source: 'a b.png', scale: 1.0));
    expect(readPictureTag(':'), isNull);
  });

  test('sources in a diagram', () {
    expect(
        PumlImages.sourcesIn('a <img:x.png> <img y.png{scale=2}>\n'
            'sprite \$s z.png\nsprite p jar:archimate/gap'),
        {'x.png', 'y.png', 'z.png'});
  });

  testWidgets('pictures take their size', (tester) async {
    final asked = <String>[];
    Future<Uint8List?> loader(String source) async {
      asked.add(source);
      if (source == 'bad.png') throw StateError('offline');
      return source == 'a.png' ? base64Decode(_png) : null;
    }

    final images = (await tester.runAsync(() => PumlImages.load(
        ['a.png', 'bad.png', 'data:image/png;base64,$_png'], loader)))!;
    expect(asked, ['a.png', 'bad.png']);
    final m = FlutterTextMeasurer(images: images);
    const style = TextStyle(fontSize: 14);
    expect(m.measure('<img:a.png>', style), const Size(40, 30));
    expect(m.measure('<img:a.png{scale=2}>', style), const Size(80, 60));
    expect(m.measure('<img:data:image/png;base64,$_png>', style),
        const Size(40, 30));
    String shown(String text) => parseInlineMarkup(text, style, images: images)
        .toPlainText(includePlaceholders: false);
    expect(shown('<img:bad.png>'), '(Cannot decode)');
    expect(shown('<img:unasked.png>'), '[img]');
    images.dispose();
  });

  testWidgets('PumlView draws again when pictures arrive', (tester) async {
    var calls = 0;
    Widget view(String label) => Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: PumlView(
              source:
                  '@startuml\nrectangle "$label <img:a.png{scale=5}>" as a\n'
                  '@enduml',
              imageLoader: (_) async {
                calls++;
                return base64Decode(_png);
              },
            ),
          ),
        );
    Size size() => tester.getSize(find.byType(CustomPaint));
    await tester.runAsync(() async {
      await tester.pumpWidget(view('x'));
      final before = size();
      for (var i = 0; i < 100 && size() == before; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
      expect(size().height, greaterThan(before.height + 100));
      // Other text with the same picture does not load it again.
      await tester.pumpWidget(view('y'));
      expect(size().height, greaterThan(before.height + 100));
      await tester.pumpWidget(const SizedBox());
    });
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });

  test('tags end with the markup around them', () {
    String plain(String s) =>
        parseInlineMarkup(s, const TextStyle()).toPlainText();
    expect(plain('--<color:red>two--x'), 'twox');
    expect(plain('**b //i** c// d'), 'b //i c// d');
  });

  test('separators need to be closed in strict text only', () {
    List<String> texts(String source) => [
          for (final s in const AutoLayout()
              .layout(Parser().parse(Lexer().tokenize(source)),
                  const FlutterTextMeasurer())
              .shapes
              .whereType<SceneText>())
            s.text
        ];
    expect(
        texts(
            '@startuml\nrectangle "a\\n--\\nb\\n--t--\\n--open" as r\n@enduml'),
        ['a', 'b', 't', '--open']);
    expect(texts('@startmindmap\n*:a\n--\n----\n____\nb;\n@endmindmap'),
        ['a', '--', '____', 'b']);
  });
}
