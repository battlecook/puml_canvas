import '../ast/diagram.dart';
import 'line_body.dart';

final _command = RegExp(r'^\s*listsprites?\s*$', caseSensitive: false);

bool looksLikeSpriteList(List<String> body) => body.any(_command.hasMatch);

/// Parses `listsprite`, which stands beside nothing but sprites and titles.
class SpriteListParser extends LineBodyParser {
  SpriteListDiagram parse(String body, int firstLine) {
    lines = [
      for (final (i, text) in body.split('\n').indexed)
        (text: text, line: firstLine + i, column: 1)
    ];
    for (pos = 0; pos < lines.length; pos++) {
      final s = lines[pos].text.trim();
      if (skipTrivia(s) || _command.hasMatch(s) || parseCommon(s)) continue;
      throw error('Unexpected "$s"');
    }
    return SpriteListDiagram(buildDecorations());
  }
}
