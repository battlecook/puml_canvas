import '../ast/diagram.dart';
import 'line_body.dart';

/// Something in a rule that does not fit there.
class _Unexpected implements Exception {}

class _Token {
  /// `a` for names, `"` for terminals, `?` for special sequences, `*` for
  /// comments, or the sign itself. `x` is the sign `*`.
  final String kind;
  final String text;
  const _Token(this.kind, this.text);
}

/// Bodies of `@startebnf`.
class EbnfParser extends LineBodyParser {
  static final _space = RegExp(r'\s+');
  static final _name =
      RegExp(r'[\p{L}\p{N}_]+(?:-+[\p{L}\p{N}_]+)*', unicode: true);
  static final _comment = RegExp(r'\(\*(.*?)\*\)', dotAll: true);
  static final _quoted =
      RegExp('"([^"\\n]*)"|\'([^\'\\n]*)\'|\\?([^?]*)\\?', dotAll: true);
  static final _equals = RegExp(r'(?:::?)?=');
  static final _sign = RegExp(r'[,|\[\]{}()*;-]|\.(?=\s|$)');
  static final _ruleStart =
      RegExp(r'^[\p{L}\p{N}_-]+\s*(?:\(\*.*?\*\)\s*)?(?:::?)?=', unicode: true);

  var _s = '';
  var _i = 0;

  EbnfDiagram parse(String body, int firstLine) {
    _s = body.replaceAll('\r', '');
    lines = [
      for (final (i, text) in _s.split('\n').indexed)
        (text: text, line: firstLine + i, column: 1)
    ];
    final starts = [0];
    for (final line in lines) {
      starts.add(starts.last + line.text.length + 1);
    }
    final items = <EbnfItem>[];
    while (true) {
      _skip(_space);
      if (_i >= _s.length) break;
      pos = starts.lastIndexWhere((start) => start <= _i);
      final line = lines[pos].text.trim();
      if (starts[pos] + lines[pos].text.indexOf(line) == _i &&
          !line.startsWith('(*') &&
          !_ruleStart.hasMatch(line) &&
          (skipTrivia(line) || line.startsWith('!') || parseCommon(line))) {
        _i = starts[pos + 1].clamp(0, _s.length);
        continue;
      }
      final comment = _comment.matchAsPrefix(_s, _i);
      if (comment != null) {
        _i = comment.end;
        items.add(EbnfRemark(_trimLines(comment[1]!)));
      } else {
        items.add(_rule());
      }
    }
    return EbnfDiagram(
      items: List.unmodifiable(items),
      style: style.isEmpty ? null : style,
      decorations: buildDecorations(),
    );
  }

  static String _trimLines(String s) =>
      s.trim().split('\n').map((l) => l.trim()).join('\n');

  String? _skip(RegExp re) {
    final m = re.matchAsPrefix(_s, _i);
    if (m == null) return null;
    _i = m.end;
    return m[0];
  }

  var _tokens = <_Token>[];
  var _next = 0;

  EbnfRule _rule() {
    final name = _skip(_name);
    _skip(_space);
    final note = _comment.matchAsPrefix(_s, _i);
    if (note != null) _i = note.end;
    _skip(_space);
    if (name == null || _skip(_equals) == null) {
      throw error('Expected a rule: "${lines[pos].text.trim()}"');
    }
    _tokens = _read();
    _next = 0;
    EbnfExpr? expression;
    try {
      expression = _tokens.isEmpty ? const EbnfEmpty() : _alternation();
      if (_next < _tokens.length) expression = null;
    } on _Unexpected {
      // Like PlantUML, the other rules are drawn.
    }
    return EbnfRule(name: name, note: note?[1]?.trim(), expression: expression);
  }

  /// Reads up to the end of the rule.
  List<_Token> _read() {
    final tokens = <_Token>[];
    while (true) {
      _skip(_space);
      if (_i >= _s.length) return tokens;
      final comment = _comment.matchAsPrefix(_s, _i);
      if (comment != null) {
        _i = comment.end;
        tokens.add(_Token('*', comment[1]!));
        continue;
      }
      final quoted = _quoted.matchAsPrefix(_s, _i);
      if (quoted != null) {
        _i = quoted.end;
        tokens.add(quoted[3] != null
            ? _Token('?', quoted[3]!.replaceAll('\n', ' '))
            : _Token('"', quoted[1] ?? quoted[2]!));
        continue;
      }
      final name = _skip(_name);
      if (name != null) {
        tokens.add(_Token('a', name));
        continue;
      }
      final sign = _skip(_sign);
      if (sign == ';' || sign == '.') return tokens;
      // Also `=`, which makes the rule a wrong one.
      if (sign == null && _skip(_equals) == null) {
        throw error('Unexpected "${_s[_i]}" in a rule');
      }
      tokens.add(_Token(sign == '*' ? 'x' : sign ?? '=', ''));
    }
  }

  // Expressions ---------------------------------------------------------

  String? get _kind => _next < _tokens.length ? _tokens[_next].kind : null;

  bool _take(String kind) {
    if (_kind != kind) return false;
    _next++;
    return true;
  }

  EbnfExpr _alternation() {
    final items = [_sequence()];
    while (_take('|')) {
      items.add(_sequence());
    }
    return items.length == 1 ? items.single : EbnfAlternation(items);
  }

  EbnfExpr _sequence() {
    final items = [_term()];
    while (_take(',')) {
      items.add(_term());
    }
    return items.length == 1 ? items.single : EbnfSequence(items);
  }

  EbnfExpr _term() {
    final before = _comments();
    if (_kind == 'a' &&
        _next + 1 < _tokens.length &&
        _tokens[_next + 1].kind == 'x') {
      final count = int.tryParse(_tokens[_next].text);
      if (count == null) throw _Unexpected();
      _next += 2;
      return _annotate(EbnfCount(count, _term()), before, above: true);
    }
    var item = _annotate(_primary(), before, above: true);
    if (_take('-')) {
      if (const {null, ',', '|', ')', ']', '}', '*'}.contains(_kind)) {
        if (item is! EbnfRepetition) throw _Unexpected();
        item = EbnfRepetition(item.inner, atLeastOnce: true);
      } else {
        item = EbnfException(item, _annotate(_primary(), _comments()));
      }
    }
    return _annotate(item, _comments());
  }

  EbnfExpr _primary() {
    if (_next >= _tokens.length) throw _Unexpected();
    final token = _tokens[_next++];
    EbnfExpr until(String end) {
      final inner = _alternation();
      if (!_take(end)) throw _Unexpected();
      return inner;
    }

    final item = switch (token.kind) {
      'a' => EbnfNonTerminal(token.text),
      '"' => EbnfTerminal(token.text),
      '?' => EbnfSpecial(token.text),
      '(' => EbnfGroup(until(')')),
      '[' => EbnfOptional(until(']')),
      '{' => EbnfRepetition(until('}')),
      _ => throw _Unexpected(),
    };
    return _kind == '*' ? _annotate(item, _comments()) : item;
  }

  String? _comments() {
    final texts = <String>[];
    while (_kind == '*') {
      texts.add(_trimLines(_tokens[_next++].text));
    }
    return texts.isEmpty ? null : texts.join('\n');
  }

  static EbnfExpr _annotate(EbnfExpr item, String? note,
          {bool above = false}) =>
      note == null ? item : EbnfAnnotated(item, note, above: above);
}
