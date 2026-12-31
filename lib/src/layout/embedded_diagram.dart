import '../lexer/lexer.dart';
import '../parser/parser.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_measurer.dart';

final _embedded = RegExp(r'\s*\{\{\s*(\w+)?(.*?)\}\}\s*', dotAll: true);

/// Splits [text] at `{{ ... }}` blocks into strings and the [Scene]s drawn
/// from those blocks. A block that cannot be read stays text.
List<Object> splitEmbedded(String text, TextMeasurer measurer) {
  if (!text.contains('{{')) return [text];
  final result = <Object>[];
  var at = 0;
  for (final m in _embedded.allMatches(text)) {
    final Scene scene;
    try {
      const types = {'salt', 'json', 'yaml', 'mindmap', 'wbs', 'gantt', 'ebnf'};
      final word = m[1]?.toLowerCase();
      final known = types.contains(word);
      final type = known ? word : 'uml';
      final body = known || word == 'uml' ? m[2]! : '${m[1] ?? ''}${m[2]}';
      scene = const AutoLayout().layout(
          Parser().parse(
              Lexer().tokenize('@start$type\n${body.trim()}\n@end$type\n')),
          measurer);
    } on Exception {
      continue;
    }
    if (m.start > at) result.add(text.substring(at, m.start));
    result.add(scene);
    at = m.end;
  }
  if (at < text.length) result.add(text.substring(at));
  return result.isEmpty ? [''] : result;
}
