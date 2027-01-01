import '../ast/diagram.dart';
import 'line_body.dart';
import 'parser.dart' show ParserException;

/// Bodies of `@startjson` and `@startyaml`.
class DataParser extends LineBodyParser {
  final DataFormat format;
  final _highlights = <DataHighlight>[];

  DataParser(this.format);

  static final _highlight =
      RegExp(r'^\s*#highlight\s+(.+?)\s*(?:<<(.+?)>>)?$', caseSensitive: false);
  static final _step = RegExp(r'"([^"]*)"|([^\s/"]+)');
  static final _styleTag = RegExp(r'^\s*<style>', caseSensitive: false);
  static final _yamlKey = RegExp(r'^[^\s:]+\s*:(\s|$)');

  DataDiagram parse(List<SourceLine> source) {
    lines = source;
    final body = <SourceLine>[];
    for (pos = 0; pos < lines.length; pos++) {
      final line = lines[pos];
      final m = _highlight.firstMatch(line.text);
      if (m != null) {
        final path = [
          for (final s in _step.allMatches(m[1]!)) s[1] ?? s[2]!,
        ];
        if (path.isNotEmpty) {
          _highlights.add(DataHighlight(path, m[2]?.trim()));
        }
      } else if (_styleTag.hasMatch(line.text)) {
        parseCommon(line.text.trim());
      } else if (format == DataFormat.json &&
          line.text.trimLeft().startsWith('#')) {
        continue;
      } else if (body.isNotEmpty || !_isStatement(line.text.trim())) {
        if (body.isNotEmpty || line.text.trim().isNotEmpty) body.add(line);
      }
    }
    // Neither JSON nor YAML is drawn in another resolution.
    skinparams.remove('dpi');
    return DataDiagram(
      root: format == DataFormat.json ? _Json(body).read() : _Yaml(body).read(),
      format: format,
      highlights: List.unmodifiable(_highlights),
      style: style.isEmpty ? null : style,
      decorations: buildDecorations(),
    );
  }

  /// Statements such as `title` come before the data.
  bool _isStatement(String s) {
    if (format == DataFormat.yaml && _yamlKey.hasMatch(s)) return false;
    return s.startsWith('!') || parseCommon(s);
  }
}

/// Reads JSON as it is written: numbers keep their digits, and a key may
/// come twice.
class _Json {
  static final _number = RegExp(r'-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?');
  static final _space = RegExp(r'[ \t\r\n]*');

  final List<SourceLine> _lines;
  final String _source;
  var _pos = 0;

  _Json(this._lines) : _source = _lines.map((l) => l.text).join('\n');

  DataNode read() {
    _skipSpace();
    if (_pos == _source.length) throw _error('Empty JSON body');
    final root = _value(0);
    if (_pos < _source.length) throw _error('Unexpected text after the data');
    return root;
  }

  ParserException _error(String message) {
    if (_lines.isEmpty) return ParserException(message, 1, 1);
    final before = _source.substring(0, _pos).split('\n');
    return ParserException('Invalid JSON: $message',
        _lines[before.length - 1].line, before.last.length + 1);
  }

  void _skipSpace() => _pos = _space.matchAsPrefix(_source, _pos)!.end;

  bool _take(String token) {
    if (!_source.startsWith(token, _pos)) return false;
    _pos += token.length;
    _skipSpace();
    return true;
  }

  void _expect(String token) {
    if (!_take(token)) throw _error('Expected "$token"');
  }

  DataNode _value(int depth) {
    if (depth > 500) throw _error('Too many levels');
    if (_take('{')) {
      final entries = <MapEntry<String, DataNode>>[];
      if (_take('}')) return DataObject(List.unmodifiable(entries));
      do {
        final key = _string();
        _expect(':');
        entries.add(MapEntry(key, _value(depth + 1)));
      } while (_take(','));
      _expect('}');
      return DataObject(List.unmodifiable(entries));
    }
    if (_take('[')) {
      final items = <DataNode>[];
      if (_take(']')) return DataArray(List.unmodifiable(items));
      do {
        items.add(_value(depth + 1));
      } while (_take(','));
      _expect(']');
      return DataArray(List.unmodifiable(items));
    }
    if (_source.startsWith('"', _pos)) {
      return DataScalar(value: _string(), kind: ScalarKind.string);
    }
    for (final (word, kind) in const [
      ('true', ScalarKind.boolean),
      ('false', ScalarKind.boolean),
      ('null', ScalarKind.null_),
    ]) {
      if (_take(word)) return DataScalar(value: word, kind: kind);
    }
    final m = _number.matchAsPrefix(_source, _pos);
    if (m == null) throw _error('Expected a value');
    _pos = m.end;
    _skipSpace();
    return DataScalar(value: m[0]!, kind: ScalarKind.number);
  }

  String _string() {
    if (!_source.startsWith('"', _pos)) throw _error('Expected a string');
    final out = StringBuffer();
    for (_pos++; _pos < _source.length; _pos++) {
      final c = _source[_pos];
      if (c == '"') {
        _pos++;
        _skipSpace();
        return out.toString();
      }
      if (c.codeUnitAt(0) < 0x20) break;
      if (c != r'\') {
        out.write(c);
        continue;
      }
      if (++_pos >= _source.length) break;
      switch (_source[_pos]) {
        case 'b':
          out.write('\b');
        case 'f':
          out.write('\f');
        case 'n':
          out.write('\n');
        case 'r':
          out.write('\r');
        case 't':
          out.write('\t');
        case '"' || r'\' || '/':
          out.write(_source[_pos]);
        case 'u':
          final hex = RegExp('[0-9a-fA-F]{4}').matchAsPrefix(_source, _pos + 1);
          if (hex == null) throw _error('Bad escape sequence');
          out.writeCharCode(int.parse(hex[0]!, radix: 16));
          _pos += 4;
        default:
          throw _error('Bad escape sequence');
      }
    }
    throw _error('Unterminated string');
  }
}

/// The commonly used part of YAML: mappings, lists, quoted and block
/// scalars, `[a, b]`, anchors, aliases and merge keys.
class _Yaml {
  static const _nothing = DataScalar(value: '', kind: ScalarKind.null_);
  static final _anchor = RegExp(r'^&(\S+)\s*');
  static final _block = RegExp(r'^[|>][+-]?\d*$');
  static final _comment = RegExp(r'\s#.*$');

  final _lines = <SourceLine>[];
  final _anchors = <String, DataNode>{};
  var _pos = 0;

  _Yaml(List<SourceLine> source) {
    for (final line in source) {
      // The last document counts.
      if (line.text.trimRight() == '---') {
        _lines.clear();
      } else if (line.text.trimRight() != '...') {
        _lines.add(line);
      }
    }
  }

  static int _indentOf(String s) => s.length - s.trimLeft().length;

  ParserException _error(String message) {
    if (_lines.isEmpty) return ParserException(message, 1, 1);
    final line = _lines[_pos.clamp(0, _lines.length - 1)];
    return ParserException(message, line.line, _indentOf(line.text) + 1);
  }

  /// Moves to the next line with data; false at the end.
  bool _more() {
    while (_pos < _lines.length) {
      final text = _lines[_pos].text.trimLeft();
      if (text.isNotEmpty && !text.startsWith('#')) return true;
      _pos++;
    }
    return false;
  }

  int get _indent => _indentOf(_lines[_pos].text);
  String get _text => _lines[_pos].text.trim();
  static bool _isItem(String s) => s == '-' || s.startsWith('- ');

  DataNode read() {
    if (!_more()) throw _error('Empty YAML body');
    final root = _node(_indent);
    if (_more()) throw _error('YAML indent error');
    return root;
  }

  DataNode _node(int indent) =>
      _isItem(_text) ? _list(indent) : _mapping(indent);

  /// What belongs to the line before: deeper lines, or nothing. A list may
  /// also start right below its key.
  DataNode _nested(int indent, {bool key = false}) {
    if (!_more()) return _nothing;
    if (_indent > indent || key && _indent == indent && _isItem(_text)) {
      return _node(_indent);
    }
    return _nothing;
  }

  DataArray _list(int indent) {
    final items = <DataNode>[];
    while (_more() && _indent == indent && _isItem(_text)) {
      final line = _lines[_pos];
      final rest = line.text.substring(indent + 1);
      final text = rest.trim();
      if (text.isEmpty) {
        _pos++;
        items.add(_nested(indent));
      } else if (_colon(text) >= 0) {
        // A mapping starts on the line of the dash: read it in its place.
        final column = indent + 1 + _indentOf(rest);
        _lines[_pos] = (
          text: ' ' * column + text,
          line: line.line,
          column: line.column,
        );
        items.add(_mapping(column));
      } else {
        _pos++;
        items.add(_value(text, indent));
      }
    }
    if (_more() && _indent > indent) throw _error('YAML indent error');
    return DataArray(List.unmodifiable(items));
  }

  DataObject _mapping(int indent) {
    final entries = <MapEntry<String, DataNode>>[];
    while (_more() && _indent == indent && !_isItem(_text)) {
      final text = _text;
      final colon = _colon(text);
      if (colon < 0) throw _error('Expected YAML "key: value"');
      final key = _unquote(text.substring(0, colon).trim());
      final rest = text.substring(colon + 1).trim();
      _pos++;
      final value = _value(rest, indent, key: true);
      if (key == '<<' && rest.startsWith('*')) {
        if (value is DataObject) entries.addAll(value.entries);
      } else {
        entries.add(MapEntry(key, value));
      }
    }
    if (_more() && _indent > indent) throw _error('YAML indent error');
    return DataObject(List.unmodifiable(entries));
  }

  /// The value [text], which may go on in the lines below.
  DataNode _value(String text, int indent, {bool key = false}) {
    final anchor = _anchor.firstMatch(text);
    if (anchor != null) {
      final node = _value(text.substring(anchor.end), indent, key: key);
      _anchors[anchor[1]!] = node;
      return node;
    }
    if (text.isEmpty || text.startsWith('#')) return _nested(indent, key: key);
    if (text.startsWith('*')) {
      final node = _anchors[text.substring(1).trim()];
      if (node != null) return node;
    }
    if (_block.hasMatch(text)) return _blockScalar(text[0], indent);
    return _scalar(text);
  }

  DataScalar _blockScalar(String style, int indent) {
    final out = <String>[];
    int? margin;
    for (; _pos < _lines.length; _pos++) {
      final text = _lines[_pos].text;
      if (text.trim().isEmpty) {
        out.add('');
        continue;
      }
      if (_indentOf(text) <= indent) break;
      margin ??= _indentOf(text);
      out.add(
          text.substring(_indentOf(text) < margin ? _indentOf(text) : margin));
    }
    while (out.isNotEmpty && out.last.isEmpty) {
      out.removeLast();
    }
    return DataScalar(
        value: out.join(style == '|' ? '\n' : ' '), kind: ScalarKind.string);
  }

  /// Position of the colon that ends a key, or -1.
  static int _colon(String s) {
    String? quote;
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (quote != null) {
        if (c == quote) quote = null;
      } else if (i == 0 && (c == '"' || c == "'")) {
        quote = c;
      } else if (c == ':' && (i + 1 == s.length || s[i + 1] == ' ')) {
        return i;
      } else if (i == 0 && (c == '[' || c == '{')) {
        return -1;
      }
    }
    return -1;
  }

  static bool _isQuoted(String s) =>
      s.length >= 2 && (s[0] == '"' || s[0] == "'") && s.endsWith(s[0]);

  static String _unquote(String s) =>
      _isQuoted(s) ? s.substring(1, s.length - 1) : s;

  static DataNode _scalar(String raw) {
    if (_isQuoted(raw)) {
      return DataScalar(value: _unquote(raw), kind: ScalarKind.string);
    }
    final s = raw.replaceFirst(_comment, '').trim();
    if (_isQuoted(s)) {
      return DataScalar(value: _unquote(s), kind: ScalarKind.string);
    }
    if (s.startsWith('[') && s.endsWith(']')) {
      return DataArray(List.unmodifiable([
        for (final item in _split(s.substring(1, s.length - 1)))
          if (item.trim().isNotEmpty) _scalar(item.trim())
      ]));
    }
    return DataScalar(
      value: s,
      kind: switch (s.toLowerCase()) {
        'null' || '~' => ScalarKind.null_,
        'true' || 'false' => ScalarKind.boolean,
        _ when num.tryParse(s) != null => ScalarKind.number,
        _ => ScalarKind.string,
      },
    );
  }

  /// Splits at the commas that are not inside quotes or brackets.
  static List<String> _split(String s) {
    final out = <String>[];
    var start = 0, depth = 0;
    String? quote;
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (quote != null) {
        if (c == quote) quote = null;
      } else if (c == '"' || c == "'") {
        quote = c;
      } else if (c == '[' || c == '{') {
        depth++;
      } else if (c == ']' || c == '}') {
        depth--;
      } else if (c == ',' && depth == 0) {
        out.add(s.substring(start, i));
        start = i + 1;
      }
    }
    return out..add(s.substring(start));
  }
}
