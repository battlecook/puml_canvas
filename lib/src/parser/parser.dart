import '../ast/diagram.dart';
import '../lexer/token.dart';
import 'activity_parser.dart';
import 'data_parser.dart';
import 'description_parser.dart';
import 'ebnf_parser.dart';
import 'gantt_parser.dart';
import 'legacy_activity_parser.dart';
import 'line_body.dart';
import 'network_parser.dart';
import 'regex_parser.dart';
import 'salt_parser.dart';
import 'sequence_parser.dart';
import 'sprite_list_parser.dart';
import 'timing_parser.dart';
import 'tree_parser.dart';

class ParserException implements Exception {
  final String message;
  final int line;
  final int column;
  ParserException(this.message, this.line, this.column);
  @override
  String toString() => 'ParserException($line:$column): $message';
}

/// Hands the first diagram of a source to the parser of its type.
class Parser {
  late List<Token> _tokens;
  var _pos = 0;

  Diagram parse(List<Token> tokens) {
    _tokens = tokens;
    _pos = 0;
    final first = _advance();
    final body = first.lexeme, line = first.line;
    switch (first.type) {
      case TokenType.startJson:
        return DataParser(DataFormat.json).parse(_takeLines(TokenType.endJson));
      case TokenType.startYaml:
        return DataParser(DataFormat.yaml).parse(_takeLines(TokenType.endYaml));
      case TokenType.startSalt:
        return SaltParser().parse(_takeLines(TokenType.endSalt));
      case TokenType.startGantt:
        return GanttParser().parse(_takeLines(TokenType.endGantt));
      case TokenType.startNwdiag:
        return NetworkParser().parse(_takeLines(TokenType.endNwdiag));
      case TokenType.regexBody:
        return RegexParser().parse(body, line);
      case TokenType.ebnfBody:
        return EbnfParser().parse(body, line);
      case TokenType.mindmapBody:
        return TreeParser.parseMindmap(body, line);
      case TokenType.wbsBody:
        return TreeParser.parseWbs(body, line);
      case TokenType.startUml:
        final diagram = _parseUml(_advance());
        if (_peek().type != TokenType.endUml) {
          throw _unexpected(TokenType.endUml);
        }
        return diagram;
      default:
        _pos = 0;
        throw _unexpected(TokenType.startUml);
    }
  }

  Diagram _parseUml(Token token) {
    final body = token.lexeme, line = token.line;
    if (looksLikeSpriteList(body.split('\n'))) {
      try {
        return SpriteListParser().parse(body, line);
      } on ParserException {
        // The word stands in some text.
      }
    }
    return switch (token.type) {
      TokenType.activityBody => ActivityParser().parse(body, line),
      TokenType.descriptionBody => looksLikeLegacyActivity(body.split('\n'))
          ? LegacyActivityParser().parse(body, line)
          : DescriptionParser().parse(body, line),
      TokenType.stateBody => StateParser().parse(body, line),
      TokenType.timingBody => TimingParser().parse(body, line),
      TokenType.classBody => ClassParser().parse(body, line),
      _ => SequenceParser().parse(body, line),
    };
  }

  /// The raw lines up to [end].
  List<SourceLine> _takeLines(TokenType end) {
    final lines = <SourceLine>[];
    while (_peek().type != end && _peek().type != TokenType.eof) {
      final t = _advance();
      lines.add((text: t.lexeme, line: t.line, column: t.column));
    }
    return lines;
  }

  ParserException _unexpected(TokenType expected) {
    final t = _peek();
    return ParserException(
        'Expected $expected, got ${t.type}', t.line, t.column);
  }

  Token _peek() => _tokens[_pos];

  Token _advance() => _tokens[_pos++];
}
