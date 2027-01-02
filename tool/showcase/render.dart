// Draws the sources of the pictures in README.md with puml_canvas.
//
//   SHOWCASE_OUT=/some/dir flutter test tool/showcase/render.dart
//
// make.sh does the whole way.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

const _family = 'Showcase';

void main() {
  final out = Platform.environment['SHOWCASE_OUT'];
  testWidgets('render showcase', (tester) async {
    await tester.runAsync(() async {
      final font = Platform.environment['SHOWCASE_FONT'] ??
          '/System/Library/Fonts/Supplemental/Arial.ttf';
      final loader = FontLoader(_family);
      for (final style in const ['', ' Bold', ' Italic', ' Bold Italic']) {
        final file = File(font.replaceFirst(RegExp(r'\.ttf$'), '$style.ttf'));
        if (!file.existsSync()) continue;
        loader.addFont(
            Future.value(ByteData.sublistView(file.readAsBytesSync())));
      }
      await loader.load();
      for (final file in Directory('tool/showcase').listSync()) {
        if (file is! File || !file.path.endsWith('.puml')) continue;
        final source = Preprocessor().preprocess(file.readAsStringSync());
        final scene = const AutoLayout().layout(
            Parser().parse(Lexer().tokenize(source)),
            FlutterTextMeasurer(fontFamily: _family));
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)
          ..drawColor(const Color(0xFFFFFFFF), BlendMode.src)
          ..scale(2);
        Renderer(fontFamily: _family).render(canvas, scene);
        final image = await recorder.endRecording().toImage(
            (scene.size.width * 2).ceil(), (scene.size.height * 2).ceil());
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final name = file.uri.pathSegments.last.replaceFirst('.puml', '.png');
        File('$out/$name').writeAsBytesSync(png!.buffer.asUint8List());
      }
    });
  }, skip: out == null);
}
