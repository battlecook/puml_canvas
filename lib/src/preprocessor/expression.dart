import 'dart:convert' as convert;

import 'preprocessor.dart' show PreprocessorException;

/// What an [ExpressionParser] needs from the running preprocessor.
abstract class ExpressionScope {
  /// Value of a variable or simple macro, or null when undefined.
  Object? lookup(String name);
  bool isDefined(String name);
  bool isFunction(String name);

  /// Calls a user function or a `%builtin`.
  Object call(String name, List<Object> args, Map<String, Object> named);
}

/// Text form of a preprocessor value: numbers and strings as they are,
/// arrays and objects as JSON.
String valueToText(Object? v) => switch (v) {
      null => '',
      String() => v,
      List() || Map() => convert.jsonEncode(v),
      _ => '$v',
    };

bool isTruthy(Object? v) => switch (v) {
      null => false,
      num() => v != 0,
      String() => v.isNotEmpty,
      _ => true,
    };

/// Converts decoded JSON to preprocessor values (booleans become 1 and 0).
Object fromJson(Object? v) => switch (v) {
      null => '',
      bool() => v ? 1 : 0,
      double() when v == v.truncateToDouble() => v.toInt(),
      List() => [for (final e in v) fromJson(e)],
      Map() => {for (final e in v.entries) '${e.key}': fromJson(e.value)},
      _ => v,
    };

/// Recursive-descent evaluator for `!if`, `!$x = ...`, call arguments, etc.
class ExpressionParser {
  final String src;
  final int line;
  final ExpressionScope scope;
  int pos;

  ExpressionParser(this.src, this.line, this.scope, {this.pos = 0});

  Object evaluate() {
    final v = parseOr();
    _skip();
    if (pos != src.length) {
      throw _error('trailing characters in expression: '
          '"${src.substring(pos)}"');
    }
    return v;
  }

  PreprocessorException _error(String message) =>
      PreprocessorException(message, line);

  void _skip() {
    while (pos < src.length && (src[pos] == ' ' || src[pos] == '\t')) {
      pos++;
    }
  }

  bool _match(String s) {
    _skip();
    if (!src.startsWith(s, pos)) return false;
    pos += s.length;
    return true;
  }

  void _expect(String s) {
    if (!_match(s)) throw _error('expected "$s"');
  }

  static int _bool(bool b) => b ? 1 : 0;

  // Both sides are always parsed; expressions have no side effects worth
  // short-circuiting for.
  Object parseOr() {
    var left = _and();
    while (_match('||')) {
      final right = _and();
      left = _bool(isTruthy(left) || isTruthy(right));
    }
    return left;
  }

  Object _and() {
    var left = _compare();
    while (_match('&&')) {
      final right = _compare();
      left = _bool(isTruthy(left) && isTruthy(right));
    }
    return left;
  }

  Object _compare() {
    var left = _sum();
    while (true) {
      String? op;
      for (final candidate in const ['==', '!=', '<=', '>=', '<', '>']) {
        if (_match(candidate)) {
          op = candidate;
          break;
        }
      }
      if (op == null) return left;
      final right = _sum();
      final order = left is num && right is num
          ? left.compareTo(right)
          : valueToText(left).compareTo(valueToText(right));
      left = _bool(switch (op) {
        '==' => order == 0,
        '!=' => order != 0,
        '<=' => order <= 0,
        '>=' => order >= 0,
        '<' => order < 0,
        _ => order > 0,
      });
    }
  }

  Object _sum() {
    var left = _product();
    while (true) {
      if (_match('+')) {
        final right = _product();
        left = left is num && right is num
            ? left + right
            : valueToText(left) + valueToText(right);
      } else if (_match('-')) {
        left = _number(left) - _number(_product());
      } else {
        return left;
      }
    }
  }

  Object _product() {
    var left = _unary();
    while (true) {
      if (_match('*')) {
        left = _number(left) * _number(_unary());
      } else if (_match('/')) {
        final divisor = _number(_unary());
        if (divisor == 0) throw _error('division by zero');
        left = _number(left) ~/ divisor;
      } else {
        return left;
      }
    }
  }

  num _number(Object v) => v is num ? v : num.tryParse(valueToText(v)) ?? 0;

  Object _unary() {
    _skip();
    if (!src.startsWith('!=', pos) && _match('!')) {
      return _bool(!isTruthy(_unary()));
    }
    if (_match('-')) return -_number(_unary());
    return _access(_primary());
  }

  Object _access(Object value) {
    while (pos < src.length) {
      if (src[pos] == '[' && (value is List || value is Map)) {
        pos++;
        final key = parseOr();
        _expect(']');
        value = member(value, key);
      } else if (src[pos] == '.' && value is Map) {
        final m = RegExp(r'\.(\w+)').matchAsPrefix(src, pos);
        if (m == null) break;
        pos = m.end;
        value = member(value, m[1]!);
      } else {
        break;
      }
    }
    return value;
  }

  static Object member(Object container, Object key) {
    if (container is List && key is num) {
      final i = key.toInt();
      return i >= 0 && i < container.length ? container[i] as Object : '';
    }
    if (container is Map) return (container[valueToText(key)] ?? '') as Object;
    return '';
  }

  static final _identifier = RegExp(r'[$%]?[A-Za-z_]\w*');
  static final _numeral = RegExp(r'\d+(\.\d+)?');

  Object _primary() {
    _skip();
    if (pos >= src.length) throw _error('unexpected end of expression');
    final c = src[pos];
    if (c == '(') {
      pos++;
      final v = parseOr();
      _expect(')');
      return v;
    }
    if (c == '"' || c == "'") {
      final end = src.indexOf(c, pos + 1);
      if (end < 0) throw _error('unterminated string literal');
      final text = src.substring(pos + 1, end);
      pos = end + 1;
      return text;
    }
    if (c == '{' || c == '[') return _json();
    final number = _numeral.matchAsPrefix(src, pos);
    if (number != null) {
      pos = number.end;
      return num.parse(number[0]!);
    }
    final id = _identifier.matchAsPrefix(src, pos);
    if (id == null) {
      throw _error('unexpected character "$c" in expression');
    }
    final name = id[0]!;
    pos = id.end;
    if (name == 'defined') {
      _expect('(');
      _skip();
      final target = _identifier.matchAsPrefix(src, pos);
      if (target == null) throw _error('defined requires "(name)"');
      pos = target.end;
      _expect(')');
      return _bool(scope.isDefined(target[0]!));
    }
    if (pos < src.length &&
        src[pos] == '(' &&
        (name.startsWith('%') || scope.isFunction(name))) {
      final (args, named) = arguments();
      return scope.call(name, args, named);
    }
    if (name == 'true') return 1;
    if (name == 'false') return 0;
    return scope.lookup(name) ?? '';
  }

  /// Parses `(a, b, $key = c)` with [pos] on the opening parenthesis.
  (List<Object>, Map<String, Object>) arguments() {
    _expect('(');
    final args = <Object>[];
    final named = <String, Object>{};
    if (_match(')')) return (args, named);
    do {
      _skip();
      final key = RegExp(r'(\$\w+)\s*=(?!=)').matchAsPrefix(src, pos);
      if (key != null) {
        pos = key.end;
        named[key[1]!] = parseOr();
      } else {
        args.add(parseOr());
      }
    } while (_match(','));
    _expect(')');
    return (args, named);
  }

  Object _json() {
    final start = pos;
    var depth = 0;
    var quoted = false;
    for (; pos < src.length; pos++) {
      final c = src[pos];
      if (c == '\\' && quoted) {
        pos++;
      } else if (c == '"') {
        quoted = !quoted;
      } else if (!quoted && (c == '{' || c == '[')) {
        depth++;
      } else if (!quoted && (c == '}' || c == ']') && --depth == 0) {
        pos++;
        break;
      }
    }
    try {
      return fromJson(convert.jsonDecode(src.substring(start, pos)));
    } on FormatException {
      throw _error('invalid JSON value');
    }
  }
}
