// Renders every example sample with puml_canvas and dumps, per sample, the
// source (.puml), a PNG and a JSON summary for tool/fidelity/compare.py.
//
//   FIDELITY_OUT=/some/dir flutter test tool/fidelity/render_corpus.dart
//
// Optional: FIDELITY_IMAGES=/dir/of/pictures, by file name;
// FIDELITY_FONT=/path/to/font.ttf (default: macOS Arial).
// ignore_for_file: avoid_relative_lib_imports
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';
// ignore: implementation_imports
import 'package:puml_canvas/src/text/open_iconic.dart';

import '../../example/lib/samples/activity_samples.dart';
import '../../example/lib/samples/archimate_samples.dart';
import '../../example/lib/samples/class_samples.dart';
import '../../example/lib/samples/component_samples.dart';
import '../../example/lib/samples/deployment_samples.dart';
import '../../example/lib/samples/ebnf_samples.dart';
import '../../example/lib/samples/gantt_samples.dart';
import '../../example/lib/samples/json_samples.dart';
import '../../example/lib/samples/mindmap_samples.dart';
import '../../example/lib/samples/network_samples.dart';
import '../../example/lib/samples/object_samples.dart';
import '../../example/lib/samples/regex_samples.dart';
import '../../example/lib/samples/sample_models.dart';
import '../../example/lib/samples/sequence_samples.dart';
import '../../example/lib/samples/state_samples.dart';
import '../../example/lib/samples/timing_samples.dart';
import '../../example/lib/samples/use_case_samples.dart';
import '../../example/lib/samples/wbs_samples.dart';
import '../../example/lib/samples/wireframe_samples.dart';
import '../../example/lib/samples/yaml_samples.dart';

// A real font: the test default draws every glyph as a filled square.
const _family = 'FidelitySans';

const _corpus = <String, List<SubSample>>{
  'sequence': sequenceSubSamples,
  'usecase': useCaseSubSamples,
  'class': classSubSamples,
  'activity': activitySubSamples,
  'component': componentSubSamples,
  'state': stateSubSamples,
  'object': objectSubSamples,
  'deployment': deploymentSubSamples,
  'timing': timingSubSamples,
  'regex': regexSubSamples,
  'network': networkSubSamples,
  'salt': wireframeSubSamples,
  'archimate': archimateSubSamples,
  'gantt': ganttSubSamples,
  'mindmap': mindMapSubSamples,
  'wbs': wbsSubSamples,
  'ebnf': ebnfSubSamples,
  'json': jsonSubSamples,
  'yaml': yamlSubSamples,
};

var _images = PumlImages.none;

String _plain(String s) =>
    parseInlineMarkup(s, const TextStyle(), images: _images)
        .toPlainText(includePlaceholders: false)
        .replaceAll(RegExp('[\uE000-\uE0FF]'), ' ');

List<String> _texts(Scene scene) => [
      for (final s in scene.shapes)
        ...switch (s) {
          SceneBox(:final label) => [label],
          SceneNote(:final text) => [text],
          SceneText(:final text) => [text],
          SceneSymbol(:final label) => [label],
          SceneEllipse(:final label) => [label],
          SceneDiamond(:final label) => [label],
          SceneRoundedBox(:final label) => [label],
          SceneLine(:final label) => [label],
          _ => const <String?>[],
        }
            .whereType<String>()
            .map(_plain),
    ];

/// Pictures by file name from the directory FIDELITY_IMAGES.
Future<Uint8List?> _read(String source) async {
  final dir = Platform.environment['FIDELITY_IMAGES'];
  final file = File('$dir/${source.split('/').last}');
  return dir != null && source.startsWith('http') && file.existsSync()
      ? file.readAsBytes()
      : null;
}

void main() {
  final outPath = Platform.environment['FIDELITY_OUT'];
  testWidgets('render corpus', (tester) async {
    final out = Directory(outPath!)..createSync(recursive: true);
    final font = File(Platform.environment['FIDELITY_FONT'] ??
        '/System/Library/Fonts/Supplemental/Arial.ttf');
    final bytes = font.readAsBytesSync();
    await tester.runAsync(() async {
      final styles = [
        for (final suffix in const [' Bold', ' Italic', ' Bold Italic'])
          File(font.path.replaceFirst(RegExp(r'\.ttf$'), '$suffix.ttf')),
      ].where((f) => f.existsSync());
      // Samples that name a font get the same one.
      await (FontLoader(openIconicFamily)
            ..addFont(Future.value(ByteData.sublistView(
                File('fonts/open-iconic.ttf').readAsBytesSync()))))
          .load();
      // Fonts that differ a lot in width from the default.
      for (final (family, file) in const [
        ('Impact', 'Impact.ttf'),
        ('Verdana', 'Verdana.ttf'),
        ('IBM Plex Sans', 'Verdana.ttf'),
        ('Hack', 'Courier New.ttf'),
        ('monospace', 'Courier New.ttf'),
        ('monospaced', 'Courier New.ttf'),
        ('courier', 'Courier New.ttf'),
        ('Courier', 'Courier New.ttf'),
      ]) {
        final f = File('${font.parent.path}/$file');
        if (!f.existsSync()) continue;
        await (FontLoader(family)
              ..addFont(
                  Future.value(ByteData.sublistView(f.readAsBytesSync()))))
            .load();
      }
      for (final family in const [_family, 'arial', 'Arial', 'Helvetica']) {
        final loader = FontLoader(family)
          ..addFont(Future.value(ByteData.sublistView(bytes)));
        for (final f in styles) {
          loader
              .addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
        }
        await loader.load();
      }
    });
    for (final MapEntry(key: kind, value: samples) in _corpus.entries) {
      for (var i = 0; i < samples.length; i++) {
        final id = '$kind-${i.toString().padLeft(3, '0')}';
        final source = samples[i].source;
        File('${out.path}/$id.puml').writeAsStringSync(source);
        final info = <String, Object?>{'name': samples[i].name};
        try {
          final text = Preprocessor().preprocess(source);
          await tester.runAsync(() async {
            _images = await PumlImages.load(PumlImages.sourcesIn(text), _read);
          });
          final diagram = Parser().parse(Lexer().tokenize(text));
          // PlantUML writes a file per page; the first has the plain name.
          final scene = const AutoLayout()
              .layoutPages(diagram,
                  FlutterTextMeasurer(fontFamily: _family, images: _images))
              .first;
          info['type'] = '${diagram.runtimeType}';
          info['w'] = scene.size.width;
          info['h'] = scene.size.height;
          info['texts'] = _texts(scene);
          await tester.runAsync(() async {
            final rec = ui.PictureRecorder();
            final canvas = Canvas(rec)
              ..drawColor(const Color(0xFFFFFFFF), BlendMode.src);
            Renderer(fontFamily: _family, images: _images)
                .render(canvas, scene);
            final image = await rec.endRecording().toImage(
                scene.size.width.ceil().clamp(1, 6000),
                scene.size.height.ceil().clamp(1, 6000));
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            File('${out.path}/$id.png')
                .writeAsBytesSync(png!.buffer.asUint8List());
          });
        } catch (e) {
          info['error'] = '$e';
        }
        File('${out.path}/$id.json').writeAsStringSync(jsonEncode(info));
      }
    }
  }, skip: outPath == null, timeout: const Timeout(Duration(minutes: 10)));
}
