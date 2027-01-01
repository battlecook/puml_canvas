import '../parser/activity_parser.dart' show looksLikeActivity;
import '../parser/description_parser.dart'
    show looksLikeClass, looksLikeDescription, looksLikeState;
import '../parser/legacy_activity_parser.dart' show looksLikeLegacyActivity;
import '../parser/sequence_parser.dart' show looksLikeSequence;
import '../parser/timing_parser.dart' show looksLikeTiming;
import 'token.dart';

class LexerException implements Exception {
  final String message;
  final int line;
  final int column;
  LexerException(this.message, this.line, this.column);
  @override
  String toString() => 'LexerException($line:$column): $message';
}

/// Diagrams that are handed to their parser as they are.
const _rawBodies = {
  'regex': TokenType.regexBody,
  'ebnf': TokenType.ebnfBody,
  'mindmap': TokenType.mindmapBody,
  'wbs': TokenType.wbsBody,
};

/// Diagrams whose parser takes one token per line.
const _lineBodies = {
  'json': (TokenType.startJson, TokenType.endJson),
  'yaml': (TokenType.startYaml, TokenType.endYaml),
  'salt': (TokenType.startSalt, TokenType.endSalt),
  'gantt': (TokenType.startGantt, TokenType.endGantt),
  'nwdiag': (TokenType.startNwdiag, TokenType.endNwdiag),
};

/// Finds the diagrams in a source and tells their types apart. What is
/// inside them is left to the parser of the type.
class Lexer {
  static final _directive = RegExp(r'^\s*@(start|end)(\w+)');

  List<Token> tokenize(String source) {
    final lines = source.split('\n');
    final tokens = <Token>[];
    var i = 0;

    void emit(TokenType type, String lexeme, int line, [int column = 1]) =>
        tokens.add(Token(type, lexeme, line, column));

    /// Takes the lines up to `@end<name>`; [i] ends up on that line.
    List<String> body(String name) {
      final end = RegExp('^\\s*@end$name\\b', caseSensitive: false);
      final from = ++i;
      while (i < lines.length && !end.hasMatch(lines[i])) {
        i++;
      }
      return lines.sublist(from, i);
    }

    for (; i < lines.length; i++) {
      final text = lines[i].trim();
      if (text.isEmpty || text.startsWith("'")) continue;
      if (text.startsWith("/'")) {
        final start = i;
        while (i < lines.length && !lines[i].contains("'/")) {
          i++;
        }
        if (i == lines.length) {
          throw LexerException('Unterminated multi-line comment', start + 1, 1);
        }
        continue;
      }
      final m = _directive.firstMatch(lines[i].toLowerCase());
      final line = i + 1, column = lines[i].indexOf('@') + 1;
      if (m == null) {
        if (text.startsWith('@')) {
          throw LexerException("Unknown directive '$text'", line, column);
        }
        emit(TokenType.text, text, line);
        continue;
      }
      final name = m[2]!;
      final word = '@${m[1]}$name';
      if (m[1] == 'end') {
        throw LexerException("Unexpected '$word'", line, column);
      }
      if (_rawBodies[name] case final type?) {
        emit(type, body(name).join('\n'), line + 1);
      } else if (_lineBodies[name] case (final start, final end)?) {
        emit(start, word, line, column);
        for (final (n, text) in body(name).indexed) {
          if (text.isNotEmpty) emit(TokenType.text, text, line + 1 + n);
        }
        if (i < lines.length) emit(end, '@end$name', i + 1);
      } else if (name == 'uml') {
        emit(TokenType.startUml, word, line, column);
        final inside = body(name);
        _checkComments(inside, line + 1);
        emit(_typeOf(inside), inside.join('\n'), line + 1);
        if (i < lines.length) emit(TokenType.endUml, '@enduml', i + 1);
      } else {
        throw LexerException("Unknown directive '$word'", line, column);
      }
    }
    emit(TokenType.eof, '', lines.length, lines.last.length + 1);
    return tokens;
  }

  /// Every line that starts a `/' ... '/` comment needs its end.
  static void _checkComments(List<String> lines, int firstLine) {
    for (var i = 0; i < lines.length; i++) {
      if (!lines[i].trimLeft().startsWith("/'")) continue;
      final start = i;
      while (i < lines.length && !lines[i].contains("'/")) {
        i++;
      }
      if (i == lines.length) {
        throw LexerException(
            'Unterminated multi-line comment', firstLine + start, 1);
      }
    }
  }

  static TokenType _typeOf(List<String> lines) {
    if (looksLikeSequence(lines)) return TokenType.sequenceBody;
    if (looksLikeTiming(lines)) return TokenType.timingBody;
    if (looksLikeLegacyActivity(lines)) return TokenType.descriptionBody;
    if (looksLikeActivity(lines)) return TokenType.activityBody;
    if (looksLikeDescription(lines)) return TokenType.descriptionBody;
    if (looksLikeClass(lines)) return TokenType.classBody;
    if (looksLikeState(lines)) return TokenType.stateBody;
    return TokenType.sequenceBody;
  }
}
