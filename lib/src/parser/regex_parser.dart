import '../ast/diagram.dart';
import 'line_body.dart';

/// Names of character classes (`!option useDescriptiveNames true`).
const _names = {
  'en': [
    'Digit', 'NonDigit', 'Word', 'NonWord', //
    'Whitespace', 'NonWhitespace', 'AnyChar',
  ],
  'de': [
    'Ziffer', 'KeineZiffer', 'Wort', 'NichtWort', //
    'Leerzeichen', 'KeinLeerzeichen', 'BeliebigesZeichen',
  ],
  'fr': [
    'Chiffre', 'NonChiffre', 'Mot', 'NonMot', //
    'EspaceBlanc', 'NonEspaceBlanc', 'ToutCaractère',
  ],
  'ja': ['数字', '非数字', '単語', '非単語', '空白文字', '非空白文字', '任意文字'],
  'ko': ['숫자', '비숫자', '단어', '비단어', '공백문자', '비공백문자', '임의문자'],
};
const _classes = [r'\d', r'\D', r'\w', r'\W', r'\s', r'\S', '.'];

/// Bodies of `@startregex`.
class RegexParser extends LineBodyParser {
  static final _option =
      RegExp(r'^!option\s+(\w+)\s+(\S+)$', caseSensitive: false);

  var _descriptive = false;
  var _language = 'en';

  RegexDiagram parse(String body, int firstLine) {
    lines = [
      for (final (i, text) in body.split('\n').indexed)
        (text: text.replaceAll('\r', ''), line: firstLine + i, column: 1)
    ];
    // Like PlantUML: the last line is the expression.
    int? last;
    for (pos = 0; pos < lines.length; pos++) {
      final s = lines[pos].text.trim();
      if (skipTrivia(s)) continue;
      final option = _option.firstMatch(s);
      if (option != null) {
        final value = option[2]!.toLowerCase();
        switch (option[1]!.toLowerCase()) {
          case 'usedescriptivenames':
            _descriptive = value == 'true';
          case 'language':
            _language = value;
        }
      } else if (!parseCommon(s)) {
        last = pos;
      }
    }
    final RegexNode root;
    if (last == null) {
      root = const RegexSequence([]);
    } else {
      pos = last;
      _s = lines[last].text.trim();
      _i = 0;
      root = _alternation();
      if (_i < _s.length) throw error('Unmatched ")" in "$_s"');
    }
    return RegexDiagram(root: root, decorations: buildDecorations());
  }

  // The expression ------------------------------------------------------

  var _s = '';
  var _i = 0;

  static final _escape = RegExp(r'\\(?:0[0-7]{0,3}|u[0-9a-fA-F]{4}|'
      r'x[0-9a-fA-F]{2}|[xuNoLpPkgbB]\{[^}]*\}|k<[^>]*>|c.|[pP]\w|.)');
  static final _quantifier = RegExp(r'[?*+]|\{\d*(?:,\d*)?\}');
  static final _group = RegExp(r"\?(?:P?<(?![=!])([^>]*)>|'([^']*)'|"
      r'(<?[=!]|>)|([a-zA-Z-]*:)|([a-zA-Z-]+)\))');

  bool _take(String s) {
    if (!_s.startsWith(s, _i)) return false;
    _i += s.length;
    return true;
  }

  String? _match(RegExp re) {
    final m = re.matchAsPrefix(_s, _i);
    if (m == null) return null;
    _i = m.end;
    return m[0];
  }

  RegexNode _alternation() {
    final items = <RegexNode>[];
    do {
      final item = _sequence();
      item is RegexAlternation ? items.addAll(item.items) : items.add(item);
    } while (_take('|'));
    return items.length == 1 ? items.single : RegexAlternation(items);
  }

  RegexNode _sequence() {
    final items = <RegexNode>[];
    while (_i < _s.length && _s[_i] != '|' && _s[_i] != ')') {
      var node = _atom();
      while (true) {
        final q = _match(_quantifier);
        if (q == null) break;
        // Lazy (`a+?`) and possessive (`a++`) ones look the same.
        if (!_take('?')) _take('+');
        node = RegexRepetition(node, q);
      }
      for (final n in node is RegexSequence ? node.items : [node]) {
        if (n is RegexLiteral && items.lastOrNull is RegexLiteral) {
          final before = items.removeLast() as RegexLiteral;
          items.add(RegexLiteral(before.text + n.text));
        } else {
          items.add(n);
        }
      }
    }
    return items.length == 1 ? items.single : RegexSequence(items);
  }

  RegexNode _atom() {
    final c = _s[_i];
    if (c == '(') return _parenthesis();
    if (c == '[') return _set();
    if (c == '.' || c == '^' || c == r'$') {
      _i++;
      return RegexToken(_name(c));
    }
    if (c == r'\') {
      final escape = _match(_escape);
      if (escape == null) throw error(r'Nothing after "\"');
      final char = escape.substring(1);
      return char.length == 1 && r'.\[](){}|*?^$'.contains(char)
          ? RegexLiteral(char)
          : RegexToken(_name(escape));
    }
    if ('*+?'.contains(c) || _quantifier.matchAsPrefix(_s, _i) != null) {
      throw error('Nothing to repeat before "${_s.substring(_i)}"');
    }
    final char = String.fromCharCode(_s.substring(_i).runes.first);
    _i += char.length;
    return RegexLiteral(char);
  }

  String _name(String token) {
    final i = _descriptive ? _classes.indexOf(token) : -1;
    return i < 0 ? token : (_names[_language] ?? _names['en']!)[i];
  }

  RegexNode _parenthesis() {
    _i++;
    final m = _group.matchAsPrefix(_s, _i);
    if (m != null) _i = m.end;
    // `(?i)` stands alone.
    if (m?[5] != null) return RegexToken('(${m![0]}');
    final inner = _alternation();
    if (!_take(')')) throw error('Missing ")" in "$_s"');
    if (m == null || m[4] != null) return inner;
    final name = m[1] ?? m[2];
    return name != null
        ? RegexGroup(name, inner)
        : RegexLookaround('?${m[3]}', inner);
  }

  static final _posix = RegExp(r'\[:\^?\w+:\]');

  RegexNode _set() {
    _i++;
    final negated = _take('^');
    final items = <String>[];
    // A bracket that comes first is a character, unless nothing follows.
    var first = _i < _s.length && _s.indexOf(']', _i + 1) > 0;
    while (true) {
      if (_i >= _s.length) {
        if (items.isEmpty) throw error('Empty "[" in "$_s"');
        break;
      }
      if (!first && _take(']')) break;
      first = false;
      final from = _member();
      if (_s.startsWith('-', _i) &&
          _i + 1 < _s.length &&
          _s[_i + 1] != ']' &&
          _s[_i + 1] != '[') {
        _i++;
        items.add('$from-${_member()}');
      } else {
        items.add(from);
      }
    }
    if (items.isEmpty) throw error('Empty "[]" in "$_s"');
    // `[[:alpha:]]`
    final only = items.length == 1 ? items.first : null;
    if (!negated && only != null && _posix.stringMatch(only) == only) {
      return RegexToken(only.substring(1, only.length - 1));
    }
    return RegexSet([
      for (final s in items)
        _posix.stringMatch(s) == s ? s.substring(1, s.length - 1) : s
    ], negated: negated);
  }

  /// A character, class or set in a set.
  String _member() {
    final posix = _match(_posix);
    if (posix != null) return posix;
    if (_take('&&')) return '&&';
    if (_s[_i] == r'\') {
      final escape = _match(_escape);
      if (escape == null) throw error(r'Nothing after "\"');
      return RegExp(r'^\\[^\w\s]$').hasMatch(escape) ? escape[1] : escape;
    }
    if (_s[_i] == '[') {
      // `[a-z&&[^b]]`
      final start = _i;
      var depth = 0;
      for (var j = _i; j < _s.length; j++) {
        if (_s[j] == r'\') {
          j++;
        } else if (_s[j] == '[') {
          depth++;
        } else if (_s[j] == ']' && --depth == 0) {
          // Only with a bracket left for the outer set.
          if (!_s.substring(j + 1).contains(']')) break;
          _i = j + 1;
          return _s.substring(start, _i);
        }
      }
    }
    final char = String.fromCharCode(_s.substring(_i).runes.first);
    _i += char.length;
    return char;
  }
}
