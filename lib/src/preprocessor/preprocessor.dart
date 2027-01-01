import 'dart:convert' as convert;

import '../parser/line_body.dart' show themeParam;
import '../text/theme.dart';
import 'builtins.dart';
import 'expression.dart';
import 'stdlib.dart';

/// Returns the content of an included file. Library includes are passed with
/// their angle brackets (`<office/Servers/server>`) when the library is not
/// bundled.
typedef FileLoader = String Function(String path);

class PreprocessorException implements Exception {
  final String message;
  final int line;
  PreprocessorException(this.message, this.line);
  @override
  String toString() => 'PreprocessorException($line): $message';
}

// --- Statements --------------------------------------------------------------

sealed class _Stmt {
  final int line;
  const _Stmt(this.line);
}

class _Text extends _Stmt {
  final String text;
  const _Text(this.text, super.line);
}

class _Directive extends _Stmt {
  final String name;
  final String rest;
  final String raw;
  const _Directive(this.name, this.rest, this.raw, super.line);
}

class _Branch {
  /// `if`, `ifdef`, `ifndef` or null for `!else`.
  final String? test;
  final String condition;
  final int line;
  final List<_Stmt> body = [];
  _Branch(this.test, this.condition, this.line);
}

class _If extends _Stmt {
  final List<_Branch> branches = [];
  _If(super.line);
}

class _Loop extends _Stmt {
  final bool isWhile;
  final String header;
  final List<_Stmt> body = [];
  _Loop(this.isWhile, this.header, super.line);
}

class _Sub extends _Stmt {
  final String id;
  final List<_Stmt> body = [];
  _Sub(this.id, super.line);
}

class _Definition extends _Stmt {
  final _Callable callable;
  const _Definition(this.callable, super.line);
}

class _LongDefine extends _Stmt {
  final String header;
  final List<String> body = [];
  _LongDefine(this.header, super.line);
}

class _Param {
  final String name;
  final String? defaultValue;
  const _Param(this.name, this.defaultValue);
}

/// A `!function` or `!procedure`.
class _Callable {
  final String name;
  final List<_Param> params;
  final bool isFunction;

  /// `!unquoted`: arguments are taken as plain text, not evaluated.
  final bool unquoted;
  final List<_Stmt> body = [];
  _Callable(this.name, this.params,
      {required this.isFunction, required this.unquoted});

  bool accepts(int positional, Set<String> named) =>
      positional <= params.length &&
      params
          .skip(positional)
          .every((p) => p.defaultValue != null || named.contains(p.name));
}

class _Macro {
  final List<_Param>? params;
  final String body;
  const _Macro(this.params, this.body);
}

/// Unwinds out of a function body on `!return`.
class _Return {
  final Object value;
  const _Return(this.value);
}

/// Unwinds everything on `!exit`.
class _Exit {
  const _Exit();
}

bool _isNameChar(int c) =>
    (c >= 0x30 && c <= 0x39) ||
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    c == 0x5F;

/// Interprets PlantUML's preprocessor language: variables, expressions,
/// conditionals, loops, functions, procedures, macros and includes.
class Preprocessor implements ExpressionScope {
  static const _maxIterations = 10000;
  static const _maxDepth = 200;

  final FileLoader? fileLoader;
  final Map<String, _Macro> _macros = {};
  final Map<String, Object> _globals = {};
  final List<Map<String, Object>> _locals = [];
  final Map<String, List<_Callable>> _callables = {};
  final Map<String, String> _subs = {};
  final Set<String> _includeStack = {};
  final Set<String> _included = {};
  PumlTheme? _theme;
  int _depth = 0;
  int _line = 0;

  Preprocessor({this.fileLoader});

  String preprocess(String source) {
    final out = StringBuffer();
    try {
      _run(_parse(source, '<root>'), out);
    } on _Exit {
      // Keep what was produced so far, and close the diagram.
      final open = RegExp(r'^\s*@start(\w+)', multiLine: true)
          .firstMatch(out.toString());
      if (open != null) out.writeln('@end${open[1]}');
    }
    final result = out.toString();
    if (source.isNotEmpty && !source.endsWith('\n') && result.endsWith('\n')) {
      return result.substring(0, result.length - 1);
    }
    return result;
  }

  // --- Parsing ---------------------------------------------------------------

  static final _directiveRe = RegExp(r'^!\s*(\$?\w+)\s*(.*?)\s*$');
  static final _headerRe = RegExp(r'^(\$?\w+)\s*(?:\((.*?)\))?\s*(.*)$');

  List<_Stmt> _parse(String source, String label) {
    final lines = const convert.LineSplitter().convert(source);
    final root = <_Stmt>[];
    final open = <(String, _Stmt)>[]; // kind, statement
    var body = root;
    final bodies = <List<_Stmt>>[];

    void push(String kind, _Stmt stmt, List<_Stmt> inner) {
      body.add(stmt);
      bodies.add(body);
      open.add((kind, stmt));
      body = inner;
    }

    void pop(String kind, String name, int line) {
      if (open.isEmpty || open.last.$1 != kind) {
        throw PreprocessorException('!$name without matching !$kind', line);
      }
      open.removeLast();
      body = bodies.removeLast();
    }

    for (var i = 0; i < lines.length; i++) {
      final raw = lines[i];
      final trimmed = raw.trimLeft();
      final n = i + 1;
      final long = open.isEmpty ? null : open.last.$2;
      if (long is _LongDefine) {
        if (RegExp(r'^!\s*enddefinelong\b').hasMatch(trimmed)) {
          pop('definelong', 'enddefinelong', n);
        } else {
          long.body.add(raw);
        }
        continue;
      }
      final m =
          trimmed.startsWith('!!') ? null : _directiveRe.firstMatch(trimmed);
      if (m == null) {
        body.add(_Text(raw, n));
        continue;
      }
      final word = m[1]!;
      final name = word.startsWith(r'$') ? word : word.toLowerCase();
      final rest = m[2]!;
      switch (name) {
        case 'if' || 'ifdef' || 'ifndef':
          final branch = _Branch(name, rest, n);
          push('if', _If(n)..branches.add(branch), branch.body);
        case 'elseif' || 'else':
          if (open.isEmpty || open.last.$1 != 'if') {
            throw PreprocessorException('!$name without matching !if', n);
          }
          final branches = (open.last.$2 as _If).branches;
          if (branches.last.test == null) {
            throw PreprocessorException('!$name after !else', n);
          }
          final branch = _Branch(name == 'else' ? null : 'if', rest, n);
          branches.add(branch);
          body = branch.body;
        case 'endif':
          pop('if', name, n);
        case 'while' || 'foreach':
          final loop = _Loop(name == 'while', rest, n);
          push(name, loop, loop.body);
        case 'endwhile':
          pop('while', name, n);
        case 'endfor':
          pop('foreach', name, n);
        case 'startsub':
          if (open.any((o) => o.$1 == 'startsub')) {
            throw PreprocessorException('nested !startsub is not supported', n);
          }
          if (rest.isEmpty) {
            throw PreprocessorException('!startsub requires an id', n);
          }
          final sub = _Sub(rest, n);
          push('startsub', sub, sub.body);
        case 'endsub':
          pop('startsub', name, n);
        case 'definelong':
          push('definelong', _LongDefine(rest, n), []);
        case 'unquoted' || 'final' || 'function' || 'procedure':
          final callable = _parseCallable('$name $rest', n);
          final inline = callable.$2;
          if (inline != null) {
            callable.$1.body.addAll(_parse(inline, label));
            body.add(_Definition(callable.$1, n));
          } else {
            push(callable.$1.isFunction ? 'function' : 'procedure',
                _Definition(callable.$1, n), callable.$1.body);
          }
        case 'endfunction' || 'endprocedure':
          pop(name.substring(3), name, n);
        default:
          body.add(_Directive(name, rest, raw, n));
      }
    }
    if (open.isNotEmpty) {
      throw PreprocessorException(
          'unterminated !${open.last.$1} in $label', lines.length);
    }
    return root;
  }

  /// Parses a definition header; the second value is the body of a
  /// single-line `!function $f($x) !return ...`.
  (_Callable, String?) _parseCallable(String text, int line) {
    var unquoted = false;
    var isFunction = false;
    var rest = text;
    while (true) {
      final m = RegExp(r'^(unquoted|final|function|procedure)\b\s*',
              caseSensitive: false)
          .firstMatch(rest);
      if (m == null) break;
      rest = rest.substring(m.end);
      final word = m[1]!.toLowerCase();
      if (word == 'unquoted') unquoted = true;
      if (word == 'function') isFunction = true;
      if (word == 'function' || word == 'procedure') break;
    }
    final name = RegExp(r'^\$?\w+').firstMatch(rest)?[0];
    if (name == null) {
      throw PreprocessorException(
          '!${isFunction ? 'function' : 'procedure'} requires a name', line);
    }
    rest = rest.substring(name.length).trimLeft();
    var params = const <_Param>[];
    if (rest.startsWith('(')) {
      final args = _splitArgs(rest, 0);
      if (args == null) {
        throw PreprocessorException('unterminated parameter list', line);
      }
      params = _params(args.$1);
      rest = rest.substring(args.$2).trim();
    }
    return (
      _Callable(name, params, isFunction: isFunction, unquoted: unquoted),
      rest.startsWith('!') ? rest : null,
    );
  }

  static List<_Param> _params(List<String> specs) => [
        for (final spec in specs)
          if (spec.isNotEmpty)
            spec.contains('=')
                ? _Param(spec.substring(0, spec.indexOf('=')).trim(),
                    spec.substring(spec.indexOf('=') + 1).trim())
                : _Param(spec, null),
      ];

  // --- Execution -------------------------------------------------------------

  void _run(List<_Stmt> body, StringBuffer out) {
    for (final stmt in body) {
      _line = stmt.line;
      switch (stmt) {
        case _Text():
          out.writeln(_expand(stmt.text));
        case _If():
          for (final branch in stmt.branches) {
            if (!_test(branch)) continue;
            _run(branch.body, out);
            break;
          }
        case _Loop():
          _runLoop(stmt, out);
        case _Sub():
          final inner = StringBuffer();
          _run(stmt.body, inner);
          _subs[stmt.id] = inner.toString();
          if (_includeStack.isEmpty) out.write(inner);
        case _Definition(:final callable):
          final known = _callables.putIfAbsent(callable.name, () => []);
          known.removeWhere((c) => c.params.length == callable.params.length);
          known.add(callable);
        case _LongDefine():
          final m = _headerRe.firstMatch(stmt.header);
          if (m == null) {
            throw PreprocessorException('!definelong requires a name', _line);
          }
          _macros[m[1]!] = _Macro(
              m[2] == null ? null : _params(_commaSplit(m[2]!)),
              stmt.body.join('\n'));
        case _Directive():
          _runDirective(stmt, out);
      }
    }
  }

  bool _test(_Branch branch) => switch (branch.test) {
        null => true,
        'ifdef' => isDefined(branch.condition.trim()),
        'ifndef' => !isDefined(branch.condition.trim()),
        _ => isTruthy(_eval(branch.condition, branch.line)),
      };

  Object _eval(String src, int line) =>
      ExpressionParser(src, line, this).evaluate();

  void _runLoop(_Loop loop, StringBuffer out) {
    if (loop.isWhile) {
      var count = 0;
      while (isTruthy(_eval(loop.header, loop.line))) {
        if (++count > _maxIterations) {
          throw PreprocessorException('!while does not terminate', loop.line);
        }
        _run(loop.body, out);
      }
      return;
    }
    final m = RegExp(r'^(\$?\w+)\s+in\s+(.+)$').firstMatch(loop.header);
    if (m == null) {
      throw PreprocessorException('expected "!foreach \$x in ..."', loop.line);
    }
    final items = _eval(m[2]!, loop.line);
    for (final item in switch (items) {
      List() => items,
      Map() => items.keys,
      _ => const [],
    }) {
      _assign(m[1]!, item as Object);
      _run(loop.body, out);
    }
  }

  void _runDirective(_Directive d, StringBuffer out) {
    switch (d.name) {
      case 'define':
        final m = _headerRe.firstMatch(d.rest);
        if (m == null) {
          throw PreprocessorException('!define requires a name', d.line);
        }
        _macros[m[1]!] =
            _Macro(m[2] == null ? null : _params(_commaSplit(m[2]!)), m[3]!);
      case 'undef' || 'undefine':
        if (d.rest.isEmpty) {
          throw PreprocessorException('!undef requires a name', d.line);
        }
        _macros.remove(d.rest);
        _globals.remove(d.rest);
      case 'include' || 'include_many' || 'include_once' || 'includeurl':
        _include(d, out);
      case 'includesub':
        if (!d.rest.contains('!')) {
          throw PreprocessorException(
              '!includesub requires "path!sub_id"', d.line);
        }
        _include(d, out);
      case 'return':
        throw _Return(_eval(d.rest, d.line));
      case 'exit':
        throw const _Exit();
      case 'assert':
        final m = RegExp(r'^(.*?)(?::\s*"?(.*?)"?)?$').firstMatch(d.rest)!;
        if (!isTruthy(_eval(m[1]!, d.line))) {
          throw PreprocessorException(
              'Assertion error : ${m[2] ?? m[1]}', d.line);
        }
      case 'local' || 'global':
        final m = RegExp(r'^(\$?\w+)\s*(.*)$').firstMatch(d.rest);
        if (m != null) _assignment(m[1]!, m[2]!, d.line, scope: d.name);
      case 'theme':
        _useTheme(d, out);
      case 'option':
        // Regex and EBNF diagrams read their options themselves.
        final hand = RegExp(r'^handwritten\s+(\w+)$', caseSensitive: false)
            .firstMatch(d.rest);
        out.writeln(
            hand == null ? d.raw : 'skinparam handwritten ${hand[1]}');
      case 'pragma':
        if (d.rest.toLowerCase().startsWith('useverticalif')) {
          out.writeln(d.raw);
        }
      default:
        // `!$x = ...`; anything else is an unknown directive and ignored.
        _assignment(d.name, d.rest, d.line);
    }
  }

  void _assignment(String name, String rest, int line, {String? scope}) {
    final m = RegExp(r'^(\?)?=\s*(.*)$').firstMatch(rest);
    if (m == null) return;
    if (m[1] != null && lookup(name) != null) return;
    Object value;
    try {
      value = _eval(m[2]!, line);
    } on PreprocessorException {
      // Tolerate unquoted text on the right-hand side.
      value = _expand(m[2]!);
    }
    _assign(name, value, scope: scope);
  }

  void _assign(String name, Object value, {String? scope}) {
    if (_locals.isEmpty ||
        scope == 'global' ||
        scope == null &&
            !_locals.last.containsKey(name) &&
            _globals.containsKey(name)) {
      _globals[name] = value;
    } else {
      _locals.last[name] = value;
    }
  }

  void _include(_Directive d, StringBuffer out) {
    var path = _expand(d.rest);
    String? subId;
    // `path!sub`; a leading URL scheme has no `!`.
    final bang = path.lastIndexOf('!');
    if (bang >= 0) {
      subId = path.substring(bang + 1).trim();
      path = path.substring(0, bang).trim();
    }
    path = _unquote(path.trim());
    if (_includeStack.contains(path)) {
      throw PreprocessorException('circular include of "$path"', d.line);
    }
    if (subId == null && d.name == 'include_once' && _included.contains(path)) {
      return;
    }
    final content = _load(path, d);
    _included.add(path);
    _includeStack.add(path);
    try {
      final inner = StringBuffer();
      _run(_parse(content, path), inner);
      if (subId == null) {
        // Included diagrams contribute their body only.
        out.write(inner.toString().replaceAll(
            RegExp(r'^\s*@(start|end)\w+.*\n', multiLine: true), ''));
      } else {
        final sub = _subs[subId];
        if (sub == null) {
          throw PreprocessorException(
              'no !startsub "$subId" in "$path"', d.line);
        }
        out.write(sub);
      }
    } finally {
      _includeStack.remove(path);
    }
  }

  /// `!theme name` or `!theme name from place`.
  void _useTheme(_Directive d, StringBuffer out) {
    final m = RegExp(r'^(\S+)(?:\s+from\s+(.+))?$').firstMatch(_expand(d.rest));
    final name = m?[1];
    if (name == null) {
      throw PreprocessorException('!theme requires a name', d.line);
    }
    if (m![2] case final place?) {
      // Themes of one's own are files with skin parameters and styles.
      final folder = _unquote(place.trim());
      _theme = null;
      _include(
          _Directive(
              'include',
              '${folder.replaceFirst(RegExp(r'/$'), '')}/puml-theme-$name.puml',
              d.raw,
              d.line),
          out);
      return;
    }
    final theme = PumlTheme.of(name);
    if (theme == null && name != '_none_') {
      throw PreprocessorException('Cannot load theme $name', d.line);
    }
    _theme = theme;
    const messages = ['success', 'failure', 'warning'];
    for (final (i, color) in (theme?.messageColors ?? const []).indexed) {
      _run(
          _parse(
              '!procedure \$${messages[i]}(\$msg)\n'
              '<color:#$color><b>\$msg\n!endprocedure\n',
              '<theme>'),
          StringBuffer());
    }
    out.writeln('skinparam $themeParam $name');
  }

  String _load(String path, _Directive d) {
    final library = RegExp(r'^<(.+)>$').firstMatch(path)?[1];
    final bundled = library == null ? null : bundledLibrary(library);
    if (bundled != null) return bundled;
    if (fileLoader == null) {
      throw PreprocessorException(
          library == null
              ? 'file loader not configured for !${d.name}'
              : 'standard library "$library" is not bundled',
          d.line);
    }
    try {
      return fileLoader!(path);
    } catch (e) {
      throw PreprocessorException('failed to load "$path": $e', d.line);
    }
  }

  // --- Scope -----------------------------------------------------------------

  @override
  Object? lookup(String name) {
    final value =
        (_locals.isEmpty ? null : _locals.last[name]) ?? _globals[name];
    if (value != null) return value;
    final macro = _macros[name];
    if (macro == null || macro.params != null) return null;
    return int.tryParse(macro.body) ?? macro.body;
  }

  @override
  bool isDefined(String name) =>
      _macros.containsKey(name) ||
      _callables.containsKey(name) ||
      lookup(name) != null;

  @override
  bool isFunction(String name) =>
      _callables[name]?.any((c) => c.isFunction) ?? false;

  @override
  Object call(String name, List<Object> args, Map<String, Object> named) {
    if (!name.startsWith('%')) return _invoke(name, args, named, null);
    final id = name.toLowerCase();
    String arg(int i) => i < args.length ? valueToText(args[i]) : '';
    switch (id) {
      case '%function_exists':
        return _callables.containsKey(arg(0)) ||
                pureBuiltins.containsKey(arg(0))
            ? 1
            : 0;
      case '%variable_exists':
        return lookup(arg(0)) != null ? 1 : 0;
      case '%get_variable_value':
        return lookup(arg(0)) ?? '';
      case '%set_variable_value':
        if (args.length > 1) _assign(arg(0), args[1]);
        return '';
      case '%get_all_theme':
        return <Object>[...themeNames];
      case '%get_current_theme':
        return <String, Object>{if (_theme case final theme?) 'name': theme.name};
      case '%eval':
        return _eval(arg(0), _line);
      case '%call_user_func':
        return _invoke(arg(0), args.skip(1).toList(), named, null);
      case '%invoke_procedure' || '%retrieve_procedure':
        final out = StringBuffer();
        _invoke(arg(0), args.skip(1).toList(), named, out);
        return _dropLastNewline(out.toString());
    }
    final builtin = pureBuiltins[id];
    if (builtin == null) {
      throw PreprocessorException('Unknown built-in function $name', _line);
    }
    try {
      return builtin(args);
    } on FormatException catch (e) {
      throw PreprocessorException('$name: ${e.message}', _line);
    }
  }

  /// Runs a user function or procedure. Procedure output goes to [out].
  Object _invoke(String name, List<Object> args, Map<String, Object> named,
      StringBuffer? out) {
    final candidates = _callables[name] ?? const [];
    final target = candidates
            .where((c) => c.accepts(args.length, named.keys.toSet()))
            .firstOrNull ??
        candidates.firstOrNull;
    if (target == null) {
      throw PreprocessorException('Unknown function $name', _line);
    }
    if (++_depth > _maxDepth) {
      throw PreprocessorException('calls nested too deeply in $name', _line);
    }
    final locals = <String, Object>{};
    for (final (i, p) in target.params.indexed) {
      locals[p.name] = i < args.length
          ? args[i]
          : named[p.name] ??
              (p.defaultValue == null ? '' : _argument(p.defaultValue!));
    }
    _locals.add(locals);
    try {
      _run(target.body, out ?? StringBuffer());
      return '';
    } on _Return catch (r) {
      return r.value;
    } finally {
      _locals.removeLast();
      _depth--;
    }
  }

  /// Evaluates a call argument, falling back to its text for the common
  /// unquoted forms (`#LightBlue`, `Some name`).
  Object _argument(String text) {
    if (RegExp(r'^\w*[A-Za-z_]\w*$').hasMatch(text) && !isDefined(text)) {
      return text;
    }
    try {
      return _eval(text, _line);
    } on PreprocessorException {
      return _expand(_unquote(text));
    }
  }

  // --- Text expansion --------------------------------------------------------

  static final _wordRe = RegExp(r'[$%]?[A-Za-z_]\w*');
  static final _pathRe = RegExp(r'\.\w+|\[[^\]]*\]');

  /// Replaces variables, macros and calls in [line]. Macros made by
  /// `!define` are left alone inside double quotes.
  String _expand(String line, {Set<String> active = const {}}) {
    final out = StringBuffer();
    var quoted = false;
    var i = 0;
    while (i < line.length) {
      final c = line[i];
      if (c == '"') quoted = !quoted;
      final m = _wordRe.matchAsPrefix(line, i);
      // A name must not start in the middle of a word such as `2nd`.
      if (m == null) {
        if (_isNameChar(line.codeUnitAt(i))) {
          final word = RegExp(r'\w+').matchAsPrefix(line, i)!;
          out.write(word[0]);
          i = word.end;
        } else {
          out.write(c);
          i++;
        }
        continue;
      }
      final name = m[0]!;
      final plain = !name.startsWith(RegExp(r'[$%]'));
      final (text, end) = plain && quoted && !_callables.containsKey(name)
          ? (null, 0)
          : _expandName(name, line, m.end, active);
      out.write(text ?? name);
      i = text == null ? m.end : end;
    }
    return out.toString();
  }

  /// Expansion of [name] ending before [after], with the position to resume
  /// from; a null text means it is not ours to expand.
  (String?, int) _expandName(
      String name, String line, int after, Set<String> active) {
    final isCall = after < line.length && line[after] == '(';
    final callables = _callables[name];
    if (isCall && callables != null) {
      final split = _splitArgs(line, after);
      if (split == null) return (null, 0);
      final (parts, end) = split;
      final args = <Object>[];
      final named = <String, Object>{};
      for (final part in parts) {
        final key = RegExp(r'^(\$\w+)\s*=(?!=)\s*(.*)$').firstMatch(part);
        Object value(String s) =>
            callables.first.unquoted ? _unquote(_expand(s)) : _argument(s);
        if (key != null) {
          named[key[1]!] = value(key[2]!);
        } else {
          args.add(value(part));
        }
      }
      if (callables.first.isFunction) {
        return (valueToText(_invoke(name, args, named, null)), end);
      }
      final out = StringBuffer();
      _invoke(name, args, named, out);
      return (_dropLastNewline(out.toString()), end);
    }
    if (name.startsWith('%')) {
      final id = name.toLowerCase();
      final known = pureBuiltins.containsKey(id) ||
          const {
            '%function_exists',
            '%variable_exists',
            '%get_variable_value',
            '%set_variable_value',
            '%eval',
            '%call_user_func',
            '%invoke_procedure',
            '%retrieve_procedure',
          }.contains(id);
      if (!isCall || !known) return (null, 0);
      final parser = ExpressionParser(line, _line, this, pos: after);
      final (args, named) = parser.arguments();
      return (valueToText(call(name, args, named)), parser.pos);
    }
    final macro = _macros[name];
    if (macro != null && !active.contains(name)) {
      final params = macro.params;
      if (params == null) {
        return (_expand(macro.body, active: {...active, name}), after);
      }
      final split = isCall ? _splitArgs(line, after) : null;
      if (split == null) return (null, 0);
      final (args, end) = split;
      final values = {
        for (final (i, p) in params.indexed)
          p.name: i < args.length ? args[i] : p.defaultValue ?? '',
      };
      final body = macro.body.replaceAllMapped(
          RegExp(r'\$?[A-Za-z_]\w*'), (m) => values[m[0]] ?? m[0]!);
      return (
        _expand(body.replaceAll('##', ''), active: {...active, name}),
        end
      );
    }
    Object? value = name.startsWith(r'$') ? lookup(name) : null;
    if (value == null) return (null, 0);
    var end = after;
    while (value is Map || value is List) {
      final m = _pathRe.matchAsPrefix(line, end);
      if (m == null) break;
      final step = m[0]!;
      final key = step.startsWith('.')
          ? step.substring(1)
          : _eval(step.substring(1, step.length - 1), _line);
      value = ExpressionParser.member(value!, key);
      end = m.end;
    }
    return (valueToText(value), end);
  }

  // --- Helpers ---------------------------------------------------------------

  static String _dropLastNewline(String s) =>
      s.endsWith('\n') ? s.substring(0, s.length - 1) : s;

  static String _unquote(String v) =>
      v.length >= 2 && v.startsWith('"') && v.endsWith('"')
          ? v.substring(1, v.length - 1)
          : v;

  static List<String> _commaSplit(String s) =>
      [for (final part in s.split(',')) part.trim()];

  /// Splits `(a, "b, c", f(d))` starting at [open]; returns the trimmed
  /// arguments and the position after the closing parenthesis.
  static (List<String>, int)? _splitArgs(String line, int open) {
    final args = <String>[];
    var start = open + 1;
    var depth = 0;
    var quoted = false;
    for (var i = open + 1; i < line.length; i++) {
      final c = line[i];
      if (c == '"') quoted = !quoted;
      if (quoted) continue;
      if (c == '(' || c == '[' || c == '{') depth++;
      if (depth == 0 && (c == ',' || c == ')')) {
        args.add(line.substring(start, i).trim());
        start = i + 1;
        if (c == ')') {
          return (args.length == 1 && args.single.isEmpty ? [] : args, i + 1);
        }
      } else if (c == ')' || c == ']' || c == '}') {
        depth--;
      }
    }
    return null;
  }
}
