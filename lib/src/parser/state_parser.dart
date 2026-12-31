part of 'description_parser.dart';

/// `[*]`, `[H]`, `State[H*]`, `==bar==`, `"name"`, `name`.
const _stateReference =
    '(?:(?:$_word)?\\[(?:\\*|H\\*?)\\]|==+\\s*$_word\\s*==+|"[^"]*"|$_word)';
final _stateLinkRe = _linkBetween(_stateReference);
final _stateRe = _re('state\\s+("[^"]*"|$_word)(?:\\s+as\\s+("[^"]*"|$_word))?'
    r'((?:\s+(?:<<.*?>>|#[^\s{]+|\$[^\s{]+|\[\[.*?\]\]))*)'
    r'\s*(\{\s*\}|\{)?\s*(?::\s*(.*))?$');
final _stateTextRe = RegExp('^("[^"]*"|$_word)\\s*:\\s*(.*)\$', unicode: true);

const _pseudoStates = {
  'start': ElementKind.start,
  'end': ElementKind.end,
  'choice': ElementKind.diamond,
  'fork': ElementKind.fork,
  'join': ElementKind.fork,
  'history': ElementKind.history,
  'history*': ElementKind.deepHistory,
  'entrypoint': ElementKind.entryPoint,
  'exitpoint': ElementKind.exitPoint,
  'inputpin': ElementKind.portIn,
  'outputpin': ElementKind.portOut,
  'expansioninput': ElementKind.expansionInput,
  'expansionoutput': ElementKind.expansionOutput,
  'sdlreceive': ElementKind.sdlReceive,
};

/// True when a `@startuml` body reads as a state diagram. Other types have to
/// be ruled out before.
bool looksLikeState(Iterable<String> body) {
  var found = false;
  for (final s in _telling(body)) {
    if (_re(r'(?:(robust|concise|clock|binary|analog)\s+["\w]|@\S|'
            r'(participant|activate|deactivate|autonumber)\s+["\w(])')
        .hasMatch(s)) {
      return false;
    }
    found |= _re(r'state\s+["\p{L}\p{N}_$]').hasMatch(s) ||
        RegExp(r'\[(\*|H\*?)\]').hasMatch(s.split(':').first);
  }
  return found;
}

/// Parses state diagrams. States, pseudo states and frames are elements;
/// concurrent regions are containers of their own inside a state.
class StateParser extends DescriptionParser {
  /// States that have been declared, not just mentioned.
  final _declared = <_Draft>{};

  /// Lines of the text below the name of a state.
  final _texts = <_Draft, List<String>>{};
  var _hideEmpty = false;

  @override
  RegExp get _linkGrammar => _stateLinkRe;

  @override
  bool get _unlinkedInRow => true;

  @override
  bool _statement(String s) {
    if (s == '}') {
      if (_open.last.kind == ElementKind.region) _open.removeLast();
      return super._statement(s);
    }
    if (_re(r'(-{2,}|\|\|)$').hasMatch(s)) return _separate(s);
    if (_re(r'hide\s+empty\s+description$').hasMatch(s)) {
      return _hideEmpty = true;
    }
    if (_state(s)) return true;
    if (_note(s) || _json(s) || _link(s)) return true;
    final text = _stateTextRe.firstMatch(s);
    if (text != null) {
      _describe(_named(_read(text[1]!).name), text[2]!);
      return true;
    }
    return super._statement(s);
  }

  @override
  bool _declaration(String s) =>
      _re(r'frame\b').hasMatch(s) && super._declaration(s);

  void _describe(_Draft e, String text) =>
      (_texts[e] ??= []).add(DescriptionParser._text(text));

  /// Starts the next concurrent region of the innermost state.
  bool _separate(String s) {
    var state = _open.last;
    if (state == _root) return false;
    final side = s.startsWith('|') ? LinkDirection.right : LinkDirection.down;
    _Draft region(int n) => _Draft('${state.id}/$n', '', ElementKind.region)
      ..container = true
      ..side = side;
    if (state.kind == ElementKind.region) {
      _open.removeLast();
      state = _open.last;
    } else {
      final first = region(1)..children.addAll(state.children);
      _byId[first.id] = first;
      state.children
        ..clear()
        ..add(first);
    }
    final next = region(state.children.length + 1);
    _byId[next.id] = next;
    state.children.add(next);
    _open.add(next);
    return true;
  }

  // ---------------------------------------------------------------- states

  bool _state(String s) {
    final m = _stateRe.firstMatch(s);
    if (m == null) return false;
    var name = m[1]!;
    String? label;
    if (m[2] != null) {
      // `id as "Label"` and `"Label" as id` both work.
      final labelLast = m[2]!.startsWith('"') && !name.startsWith('"');
      label = _read(labelLast ? m[2]! : name).name;
      if (!labelLast) name = m[2]!;
    }
    final changes = <void Function(_Draft)>[];
    _attributes(m[3]!, changes.add);

    final e = _named(_read(name).name, declared: true);
    if (label != null) e.label = DescriptionParser._text(label);
    for (final change in changes) {
      change(e);
    }
    for (final stereotype in e.stereotypes) {
      e.kind = _pseudoStates[stereotype.toLowerCase()] ?? e.kind;
    }
    if (m[4] != null) e.container = true;
    if (m[5] != null) _describe(e, m[5]!);
    if (m[4] == '{') {
      _open.add(e);
    }
    _last = e;
    return true;
  }

  /// The state called [name], which may be a path such as `Outer.Inner`.
  /// Names are unique in the whole diagram; a state that was only mentioned
  /// so far moves to the place of its declaration.
  _Draft _named(String name, {bool declared = false}) {
    final known = _byId[name];
    if (known != null) {
      if (declared && _declared.add(known)) {
        final home = _open.last;
        if (!_isIn(home, known)) {
          _parentOf(known).children.remove(known);
          home.children.add(known);
        }
      }
      return _last = known;
    }
    final parts = name.split('.');
    if (parts.length == 1 || parts.any((p) => p.isEmpty)) {
      final e = _element(name, kind: ElementKind.state);
      if (declared) _declared.add(e);
      return e;
    }
    var at = _named(parts.first, declared: declared && !_isKnown(parts.first));
    for (final part in parts.skip(1)) {
      final inside = at.children.where((c) => c.label == part || c.id == part);
      if (inside.isNotEmpty) {
        at = inside.first;
        continue;
      }
      at.container = true;
      _home = at;
      at = _element(_isKnown(part) ? '${at.id}.$part' : part,
          label: part, kind: ElementKind.state);
      _home = null;
      if (declared) _declared.add(at);
    }
    return _last = at;
  }

  bool _isKnown(String id) => _byId.containsKey(id);

  bool _isIn(_Draft e, _Draft container) =>
      identical(e, container) || container.children.any((c) => _isIn(e, c));

  // ----------------------------------------------------------------- links

  @override
  _Draft _resolveEnd(String reference, {required bool target}) {
    final r = reference.trim();
    if (r.startsWith('==')) {
      return _element(r.replaceAll('=', '').trim(), kind: ElementKind.fork);
    }
    final m = RegExp(r'^(.*)\[(\*|H\*?)\]$').firstMatch(r);
    if (m == null) return _named(_read(r).name);
    // One start, end and history for every container.
    final home = m[1]!.isEmpty ? _open.last : _named(m[1]!);
    if (home != _root) home.container = true;
    final kind = switch (m[2]) {
      'H' => ElementKind.history,
      'H*' => ElementKind.deepHistory,
      _ => target ? ElementKind.end : ElementKind.start,
    };
    _home = home;
    final e = _element('${home.id}[${kind.name}]', label: '', kind: kind);
    _home = null;
    return e;
  }

  @override
  _Draft _resolve(String reference) => _named(_read(reference).name);

  @override
  void _nameKinds(List<_Draft> all) {
    for (final e in all) {
      if (e.kind != ElementKind.state) continue;
      final text = _texts[e];
      e.description =
          text?.join('\n') ?? (_hideEmpty && !e.container ? null : '');
    }
  }
}
