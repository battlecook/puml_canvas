import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

void main() {
  group('Lexer', () {
    test('emits start/end uml around an empty diagram', () {
      final tokens = Lexer().tokenize('@startuml\n@enduml\n');
      final types = tokens.map((t) => t.type).toList();
      expect(types, [
        TokenType.startUml,
        TokenType.sequenceBody,
        TokenType.endUml,
        TokenType.eof,
      ]);
    });

    test('hands a sequence diagram to its parser as one body', () {
      final tokens = Lexer().tokenize('@startuml\nA -> B : hello\n@enduml\n');
      expect(tokens.map((t) => t.type), [
        TokenType.startUml,
        TokenType.sequenceBody,
        TokenType.endUml,
        TokenType.eof,
      ]);
      expect(tokens[1].lexeme.trim(), 'A -> B : hello');
    });

    group('multi-line comments', () {
      test("unterminated /' throws LexerException", () {
        expect(
          () =>
              Lexer().tokenize("@startuml\n/' never closed\nA -> B\n@enduml\n"),
          throwsA(isA<LexerException>()),
        );
      });
    });

    test('rejects an unknown directive', () {
      expect(
          () => Lexer().tokenize('@bogus\n'), throwsA(isA<LexerException>()));
    });

    group('json directives', () {
      test('lexes @startjson / @endjson as dedicated tokens', () {
        final tokens = Lexer().tokenize('@startjson\n{"a": 1}\n@endjson\n');
        expect(tokens.first.type, TokenType.startJson);
        expect(
          tokens.any((t) => t.type == TokenType.endJson),
          isTrue,
        );
      });

      test('captures json body lines as raw text tokens preserving spacing',
          () {
        final tokens = Lexer().tokenize('@startjson\n'
            '{\n'
            '  "a": 1\n'
            '}\n'
            '@endjson\n');
        final texts = tokens
            .where((t) => t.type == TokenType.text)
            .map((t) => t.lexeme)
            .toList();
        expect(texts, ['{', '  "a": 1', '}']);
      });
    });

    group('yaml directives', () {
      test('lexes @startyaml / @endyaml as dedicated tokens', () {
        final tokens = Lexer().tokenize('@startyaml\na: 1\n@endyaml\n');
        expect(tokens.first.type, TokenType.startYaml);
        expect(
          tokens.any((t) => t.type == TokenType.endYaml),
          isTrue,
        );
      });

      test('captures yaml body lines preserving indentation', () {
        final tokens = Lexer().tokenize('@startyaml\n'
            'name: Alice\n'
            'address:\n'
            '  city: Seoul\n'
            '@endyaml\n');
        final texts = tokens
            .where((t) => t.type == TokenType.text)
            .map((t) => t.lexeme)
            .toList();
        expect(texts, ['name: Alice', 'address:', '  city: Seoul']);
      });
    });

    group('salt directives', () {
      test('lexes @startsalt / @endsalt as dedicated tokens', () {
        final tokens = Lexer().tokenize('@startsalt\n{\n[Ok]\n}\n@endsalt\n');
        expect(tokens.first.type, TokenType.startSalt);
        expect(
          tokens.any((t) => t.type == TokenType.endSalt),
          isTrue,
        );
      });

      test('captures salt body lines as raw text tokens', () {
        final tokens = Lexer().tokenize('@startsalt\n'
            '{\n'
            '  Name | "Alice"\n'
            '  [Ok] | [Cancel]\n'
            '}\n'
            '@endsalt\n');
        final texts = tokens
            .where((t) => t.type == TokenType.text)
            .map((t) => t.lexeme)
            .toList();
        expect(texts, [
          '{',
          '  Name | "Alice"',
          '  [Ok] | [Cancel]',
          '}',
        ]);
      });
    });

    group('gantt directives', () {
      test('lexes @startgantt / @endgantt as dedicated tokens', () {
        final tokens = Lexer()
            .tokenize('@startgantt\nProject starts 2026-01-01\n@endgantt\n');
        expect(tokens.first.type, TokenType.startGantt);
        expect(
          tokens.any((t) => t.type == TokenType.endGantt),
          isTrue,
        );
      });

      test('captures gantt body lines verbatim as text tokens', () {
        final tokens = Lexer().tokenize('@startgantt\n'
            'Project starts 2026-01-01\n'
            '[Design] lasts 10 days\n'
            '@endgantt\n');
        final texts = tokens
            .where((t) => t.type == TokenType.text)
            .map((t) => t.lexeme)
            .toList();
        expect(texts, [
          'Project starts 2026-01-01',
          '[Design] lasts 10 days',
        ]);
      });
    });

    group('nwdiag directives', () {
      test('lexes @startnwdiag / @endnwdiag as dedicated tokens', () {
        final tokens =
            Lexer().tokenize('@startnwdiag\nnetwork dmz {\n}\n@endnwdiag\n');
        expect(tokens.first.type, TokenType.startNwdiag);
        expect(
          tokens.any((t) => t.type == TokenType.endNwdiag),
          isTrue,
        );
      });

      test('captures nwdiag body lines verbatim as text tokens', () {
        final tokens = Lexer().tokenize('@startnwdiag\n'
            'network dmz {\n'
            '  web01 [address = "210.0.0.1"]\n'
            '}\n'
            '@endnwdiag\n');
        final texts = tokens
            .where((t) => t.type == TokenType.text)
            .map((t) => t.lexeme)
            .toList();
        expect(texts, [
          'network dmz {',
          '  web01 [address = "210.0.0.1"]',
          '}',
        ]);
      });
    });

    test('hands class diagrams to their own parser as one body', () {
      final tokens =
          Lexer().tokenize('@startuml\nA <|-- B\nC <|.. D\n@enduml\n');
      expect(tokens.map((t) => t.type), contains(TokenType.classBody));
    });
  });
}
