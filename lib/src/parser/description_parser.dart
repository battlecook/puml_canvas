import 'dart:convert' as convert;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import 'line_body.dart';

part 'class_parser.dart';
part 'state_parser.dart';

RegExp _re(String pattern) =>
    RegExp('^$pattern', caseSensitive: false, unicode: true);

/// Element keywords.
const elementKinds = {
  'action': ElementKind.action,
  'actor': ElementKind.actor,
  'agent': ElementKind.agent,
  'archimate': ElementKind.rectangle,
  'artifact': ElementKind.artifact,
  'boundary': ElementKind.boundary,
  'card': ElementKind.card,
  'circle': ElementKind.circle,
  'cloud': ElementKind.cloud,
  'collections': ElementKind.collections,
  'component': ElementKind.component,
  'control': ElementKind.control,
  'database': ElementKind.database,
  'entity': ElementKind.entity,
  'file': ElementKind.file,
  'folder': ElementKind.folder,
  'frame': ElementKind.frame,
  'hexagon': ElementKind.hexagon,
  'interface': ElementKind.interface,
  'label': ElementKind.label,
  'node': ElementKind.node,
  'package': ElementKind.package,
  'person': ElementKind.person,
  'port': ElementKind.port,
  'portin': ElementKind.portIn,
  'portout': ElementKind.portOut,
  'process': ElementKind.process,
  'queue': ElementKind.queue,
  'rectangle': ElementKind.rectangle,
  'stack': ElementKind.stack,
  'storage': ElementKind.storage,
  'usecase': ElementKind.usecase,
};

/// Element keywords that no other diagram type uses.
const _ownKeywords =
    'action|agent|archimate|artifact|card|cloud|component|file|folder|frame|'
    'hexagon|label|node|person|portin|portout|process|rectangle|stack|storage|'
    'usecase';

final _keyword = elementKinds.keys.join('|');
const _word = r'[\p{L}\p{N}_$]+(?:\.[\p{L}\p{N}_$]+)*';

/// `[component]`, `(use case)/`, `:actor:/`, `() interface`, `"text"`, `id`.
const _reference = '(?:\\(\\)\\s*(?:"[^"]*"|$_word)'
    r'|\[[^\]]*\]|\([^()]+\)/?|:[^:]+:/?|"[^"]*"'
    '|$_word)';

const _leftEnd =
    r'[ox]<|<\|\||<\|:|<\||<<|<|\}o|\}\||\}|\|o|\|\||\(\)|0\)|\)|\(|//?|\\\\?|[*+#^@0]|[ox](?=[-=.~])';
const _rightEnd =
    r'\|\|>|:\|>|\|>|>>|>[ox](?=\s)|>|o\{|\|\{|\{|o\||\|\||\(\)|\(0|\(|\)|//?|\\\\?|[*+#^@0]|'
    r'[ox](?=[\s"\[(:])';
const _directionWord = r'left|right|up|down|le|ri|do|[lrud]';

final _linkRe = _linkBetween(_reference);

RegExp _linkBetween(String reference) => _re('($reference)\\s*("[^"]*"\\s*)?'
    '($_leftEnd)?([-=.~]+)(\\[[^\\]]*\\])?($_directionWord)?(\\[[^\\]]*\\])?'
    r'(\(0\)|\(0|0\)|0)?([-=.~]*)'
    '($_rightEnd)?'
    '\\s*("[^"]*"\\s*)?($reference)\\s*(#\\S+)?\\s*(?::\\s*(.*))?\$');

final _stereotypeRe = RegExp(r'<<\s*(.*?)\s*>>');
final _tagRe = RegExp(r'\s\$([\p{L}\p{N}_-]+)', unicode: true);
final _styleRe = RegExp(r'\s(#[^\s"\[{]+)');

/// `##color`, `##[dashed]color`: the border.
final _borderRe = RegExp(r'\s##(?:\[(\w+)\])?(\w*)');
final _declarationRe = _re('($_keyword)(/)?(?=[\\s"\\[(:]|\$)\\s*(.*)\$');
final _noteRe = _re(r'note\b\s*(left|right|top|bottom)?\s*(on\s+link)?'
    '\\s*(?:of\\s+($_reference(?:::(?:"[^"]*"|$_word))?))?\\s*(#[^\\s:]+)?\\s*(?::\\s*(.*))?\$');
final _namedNoteRe = _re('note\\s+(?:"([^"]*)"\\s+)?as\\s+($_word)'
    r'\s*(#\S+)?\s*$');
final _filterRe = _re(r'(hide|remove|restore)\s+(.+)$');

/// Statements of a `@startuml` body that tell its type: no comments,
/// decorations, skin parameters or text blocks.
Iterable<String> _telling(Iterable<String> body) sync* {
  RegExp? skipUntil;
  for (final raw in body) {
    final s = raw.trim();
    if (skipUntil != null) {
      if (skipUntil.hasMatch(s)) skipUntil = null;
      continue;
    }
    if (s.isEmpty || s.startsWith("'")) continue;
    if (_re(r'<style>').hasMatch(s) && !s.contains('</style>')) {
      skipUntil = _re('</style>');
      continue;
    }
    if (_re(r'skinparam\b.*\{$').hasMatch(s)) {
      skipUntil = _re(r'\}$');
      continue;
    }
    final block =
        _re(r'(title|header|footer|caption|legend|[hr]?note|ref)\b[^:"]*$')
            .firstMatch(s);
    if (block != null) {
      final word = block[1]!.toLowerCase();
      if (word == 'legend' ||
          word.endsWith('note') ||
          word == 'ref' ||
          s.toLowerCase() == word) {
        skipUntil = _re('end\\s*$word');
      }
      continue;
    }
    if (_re(r'(title|header|footer|caption|skinparam|[hr]?note|!)')
        .hasMatch(s)) {
      continue;
    }
    yield s;
  }
}

/// True when a `@startuml` body reads as a component, deployment or use case
/// diagram rather than as a sequence, class, state or timing diagram.
bool looksLikeDescription(Iterable<String> body) {
  var found = false;
  var weak = false, links = false, actor = false, onlyPackages = true;
  // Sequence diagrams know no interfaces and no direction, class diagrams no
  // boundaries.
  var notClass = false, notSequence = false;
  for (final s in _telling(body)) {
    if (_re(r'(participant|class|enum|annotation|exception|object|map|record|'
                r'state|robust|concise|clock|binary|analog|abstract(?:\s+class)?|'
                r'activate|deactivate|autonumber|alt|loop|opt|par)\s+["\w(]')
            .hasMatch(s) ||
        s.contains('[*]') ||
        _re(r'@\S').hasMatch(s) ||
        _re(r'\[-+(\[.*\])?>|\[<').hasMatch(s)) {
      return false;
    }
    if (!_re(
            r'(package\b.*\{\s*\}?|\}|(left to right|top to bottom) direction)$')
        .hasMatch(s)) {
      onlyPackages = false;
    }
    actor |= _re(r'actor\s+["\w]').hasMatch(s);
    final link = _linkRe.firstMatch(s);
    if (link != null) {
      links = true;
      final ends = [link[1]!, link[12]!];
      // Only these diagrams have `~` lines.
      found |= link[4]!.contains('~') ||
          ends.any((e) =>
              e.startsWith('[') ||
              e.startsWith('(') && e != '(*)' ||
              e.endsWith('/'));
      continue;
    }
    notClass |= _re(r'(boundary|control)\s+["\w]').hasMatch(s);
    notSequence |=
        _re(r'(interface\s+["\w]|(left to right|top to bottom) direction)')
            .hasMatch(s);
    weak |= _re(r'(package\b.*\{$|'
            r'(left to right|top to bottom) direction)')
        .hasMatch(s);
    found |= _re('($_ownKeywords)(/|\\s|\\[|\\()').hasMatch(s) ||
        _re(r'(actor/|sprite\s|\(\)\s*["\w])').hasMatch(s) ||
        _re(r'(database|queue)\b.*(\{|\[)$').hasMatch(s) ||
        _re(r'(actor|interface)\b.*\bas\b.*:$').hasMatch(s) ||
        _re(r'\[[^\]*]+\]\s*(as\b.*|[$<#].*)?$').hasMatch(s) ||
        _re(r'\([^()*]+\)/?\s*(as\b.*|[$<#].*)?$').hasMatch(s) ||
        _re(r'(actor/?\s*)?:[^:]+:(/|\s*(as\b.*|[$<#].*)?$)').hasMatch(s);
  }
  // Links between plain names make these a class or sequence diagram.
  // Packages alone belong to a class diagram.
  return found ||
      notClass && notSequence ||
      weak && !onlyPackages && (!links || actor);
}

class _Draft {
  final String id;
  String label;

  /// Null until something tells what the element is.
  ElementKind? kind;
  final stereotypes = <String>{};

  /// The stereotype that chose the shape of a package.
  String? shape;
  final tags = <String>{};
  ElementStyle style = const ElementStyle();
  final children = <_Draft>[];
  bool container = false;
  bool business = false;
  bool hidden = false;
  bool removed = false;
  String? sprite;
  Object? data;
  String? attachedTo;
  LinkDirection? side;
  String? attachedMember;
  _ClassDraft? classifier;
  String? description;

  _Draft(this.id, this.label, this.kind);

  DescriptionElement build() {
    // Takes the spot out of the stereotypes.
    final classifier = this.classifier?.build(this);
    return DescriptionElement(
      id: id,
      label: label,
      kind: kind!,
      stereotypes: stereotypes.toList(),
      tags: tags.toList(),
      style: style,
      children: [
        for (final c in children)
          if (!c.removed) c.build()
      ],
      container: container,
      business: business,
      hidden: hidden,
      sprite: sprite,
      data: data,
      classifier: classifier,
      attachedTo: attachedTo,
      side: side,
      attachedMember: attachedMember,
      description: description,
    );
  }
}

/// Parses the body of a component, deployment or use case diagram.
class DescriptionParser extends LineBodyParser {
  final _root = _Draft('', '', ElementKind.package);
  late final _open = <_Draft>[_root];
  final _byId = <String, _Draft>{};
  final _links = <DescriptionLink>[];
  final _filters = <(String, String)>[];
  var _hideStereotypes = false;
  _Draft? _last;

  /// Container for new elements in place of the innermost open one.
  _Draft? _home;
  var _leftToRight = false;
  var _notes = 0;

  DescriptionDiagram parse(String body, int firstLine) {
    var n = firstLine;
    lines = [
      for (final text in body.split('\n'))
        (text: text.replaceAll('\r', ''), line: n++, column: 1)
    ];
    for (pos = 0; pos < lines.length; pos++) {
      final s = lines[pos].text.trim();
      if (skipTrivia(s) || parseCommon(s)) continue;
      if (!_statement(s)) throw error('Cannot read "$s"');
    }
    if (_open.length > 1) {
      pos = lines.length;
      throw error('Missing "}"');
    }
    return _build();
  }

  bool _statement(String s) {
    if (s == '}') {
      if (_open.length == 1) throw error('Unexpected "}"');
      _open.removeLast();
      return true;
    }
    final direction =
        _re(r'(left to right|top to bottom)\s+direction$').firstMatch(s);
    if (direction != null) {
      _leftToRight = direction[1]!.toLowerCase().startsWith('left');
      return true;
    }
    if (_re(r'(allow_?mixing|newpage\b.*|ignore\s+newpage|scale\s.*|'
            r'set\s.*|!.*|hide\s+(empty|footbox)\b.*)$')
        .hasMatch(s)) {
      return true;
    }
    if (_re(r'together\s*\{$').hasMatch(s)) {
      _open.add(_open.last);
      return true;
    }
    // A description on the lines after `component id`.
    if (s == '[' && _last != null) {
      _last!.label =
          _text(readBlock(RegExp(r'^\s*\]$')).map((l) => l.trim()).join('\n'));
      return true;
    }
    final filter = _filterRe.firstMatch(s);
    if (filter != null) {
      if (RegExp(r'^stereotypes?$', caseSensitive: false)
          .hasMatch(filter[2]!.trim())) {
        _hideStereotypes = filter[1]!.toLowerCase() != 'restore';
        return true;
      }
      _filters.add((filter[1]!.toLowerCase(), filter[2]!.trim()));
      return true;
    }
    return _note(s) ||
        _json(s) ||
        _link(s) ||
        _declaration(s) ||
        _shorthand(s) ||
        _byId.containsKey(s);
  }

  // ------------------------------------------------------------- elements

  _Draft _element(String id, {String? label, ElementKind? kind}) {
    final known = _byId[id];
    if (known != null) {
      if (label != null) known.label = label;
      if (kind != null) known.kind = kind;
      return _last = known;
    }
    final e = _Draft(id, label ?? _text(id), kind);
    _byId[id] = e;
    (_home ?? _open.last).children.add(e);
    return _last = e;
  }

  static String _text(String raw) =>
      raw.replaceAll(r'\n', '\n').replaceAll(r'\\', r'\');

  /// Name, label and implied kind of a [_reference].
  ({String name, ElementKind? kind, bool business}) _read(String reference) {
    var r = reference.trim();
    final business =
        r.length > 1 && r.endsWith('/') && ')]:'.contains(r[r.length - 2]);
    if (business) r = r.substring(0, r.length - 1);
    if (r.startsWith('()')) {
      return (
        name: _read(r.substring(2)).name,
        kind: ElementKind.interface,
        business: false
      );
    }
    final kind = switch (r[0]) {
      '[' => ElementKind.component,
      '(' => ElementKind.usecase,
      ':' => ElementKind.actor,
      _ => null,
    };
    final quoted = kind != null || r.startsWith('"');
    return (
      name: quoted ? r.substring(1, r.length - 1).trim() : r,
      kind: kind,
      business: business
    );
  }

  _Draft _resolve(String reference) {
    final r = _read(reference);
    // Aliases keep the kind they were declared with.
    final e = _byId.containsKey(r.name)
        ? _element(r.name)
        : _element(r.name, kind: r.kind);
    e.business |= r.business;
    return e;
  }

  /// Splits stereotypes, tags, links and the colour off a declaration.
  String _attributes(String s, void Function(void Function(_Draft)) apply) {
    var rest = ' $s';
    rest = rest.replaceAllMapped(_stereotypeRe, (m) {
      for (final name in m[1]!.split(RegExp(r'>>\s*<<'))) {
        apply((e) {
          if (name.startsWith(r'$')) {
            e.sprite = name.substring(1).split(',').first.trim();
          } else {
            e.stereotypes.add(name);
          }
        });
      }
      return ' ';
    });
    rest = rest.replaceAll(RegExp(r'\[\[.*?\]\]'), ' ');
    final styles = <String>[];
    rest = rest.replaceAllMapped(_borderRe, (m) {
      if (m[1] != null) styles.add('line.${m[1]}');
      if (m[2]!.isNotEmpty) styles.add('line:${m[2]}');
      return ' ';
    });
    // Text in quotes and brackets is not an attribute.
    final kept = <String>[];
    rest = rest.replaceAllMapped(
        RegExp(r'"[^"]*"|\[[^\]]*\]|\([^()]*\)|:[^:;#]+:(?=\s|/|$)'), (m) {
      kept.add(m[0]!);
      return '\u0000${kept.length - 1}\u0000';
    });
    rest = rest.replaceAllMapped(_tagRe, (m) {
      apply((e) => e.tags.add(m[1]!));
      return ' ';
    });
    rest = rest.replaceAllMapped(_styleRe, (m) {
      styles.insert(0, m[1]!);
      return ' ';
    });
    if (styles.isNotEmpty) {
      final style = parseElementStyle(styles.join(';'));
      apply((e) => e.style = style);
    }
    return rest
        .replaceAllMapped(
            RegExp('\u0000(\\d+)\u0000'), (m) => kept[int.parse(m[1]!)])
        .trim();
  }

  bool _declaration(String s) {
    final m = _declarationRe.firstMatch(s);
    if (m == null) return false;
    var kind = elementKinds[m[1]!.toLowerCase()]!;
    // The stereotype of `archimate #Color "x" <<layer-type>>` is its icon.
    final icon = m[1]!.toLowerCase() == 'archimate';
    var rest = m[3]!.trim();
    // A quoted label over several lines.
    while ('"'.allMatches(rest).length.isOdd && pos + 1 < lines.length) {
      rest += '\n${lines[++pos].text.trim()}';
    }
    final opens = rest.endsWith('{');
    if (opens) rest = rest.substring(0, rest.length - 1).trim();
    final multiline = !opens && rest.endsWith('[');
    if (multiline) rest = rest.substring(0, rest.length - 1).trim();

    // `cloud c2 [Description]` on one line.
    final described =
        RegExp('^($_word)\\s*\\[([^\\]]*)\\]', unicode: true).firstMatch(rest);
    if (described != null) {
      rest = '"${described[2]!.trim()}" as ${described[1]}'
          '${rest.substring(described.end)}';
    }

    final changes = <void Function(_Draft)>[];
    // `component $C1` is a name, not a tag.
    if (rest.startsWith(r'$')) {
      final word = rest.split(RegExp(r'\s')).first;
      rest = '$word ${_attributes(rest.substring(word.length), changes.add)}';
    } else {
      rest = _attributes(rest, changes.add);
    }
    rest = rest.trim();

    String id, label;
    final alias =
        RegExp('^($_reference)\\s+as\\s+($_reference)\$', unicode: true)
            .firstMatch(rest);
    if (alias != null) {
      final a = alias[1]!, b = alias[2]!;
      // `id as "Label"` and `"Label" as id` both work.
      final labelLast = b.startsWith('"') && !a.startsWith('"');
      id = _read(labelLast ? a : b).name;
      label = _read(labelLast ? b : a).name;
    } else if (rest.isEmpty) {
      if (!opens) return false;
      id = '${m[1]!.toLowerCase()}#${_byId.length}';
      label = '';
    } else {
      if (!RegExp('^$_reference\$', unicode: true).hasMatch(rest)) {
        // `package Some free text {`
        if (!opens) return false;
        id = label = rest;
      } else {
        id = label = _read(rest).name;
      }
    }
    if (multiline) {
      label = readBlock(RegExp(r'^\s*\]$')).map((l) => l.trim()).join('\n');
    }
    // A stereotype may name another container shape.
    final draft = _Draft(id, _text(label), kind);
    for (final change in changes) {
      change(draft);
    }
    if (kind == ElementKind.package) {
      for (final name in draft.stereotypes.toList()) {
        final other = elementKinds[name.toLowerCase()];
        if (other != null) {
          kind = other;
          draft.stereotypes.remove(name);
          changes.add((e) => e.shape = name);
        }
      }
    }
    if (icon && draft.stereotypes.isNotEmpty) {
      changes.add((e) => e.sprite = 'archimate/${draft.stereotypes.first}');
    }
    final e = _element(id, label: draft.label, kind: kind)
      ..business = m[2] != null;
    for (final change in changes) {
      change(e);
    }
    e.stereotypes.retainAll(draft.stereotypes);
    if (opens) {
      e.container = true;
      _open.add(e);
    }
    return true;
  }

  /// `[x] as y`, `(x) as (y)`, `:x: as y`, `() x`, `"x" as y`, `x <<y>>`.
  bool _shorthand(String s) {
    final changes = <void Function(_Draft)>[];
    final rest = _attributes(s, changes.add);
    final m =
        RegExp('^($_reference)(?:\\s+as\\s+($_reference))?\$', unicode: true)
            .firstMatch(rest);
    if (m == null) return false;
    final shown = _read(m[1]!);
    if (m[2] == null) {
      if (shown.kind == null && changes.isEmpty) return false;
      final e = _resolve(m[1]!);
      for (final change in changes) {
        change(e);
      }
      return true;
    }
    final target = _read(m[2]!);
    final e = _element(target.name,
        label: _text(shown.name), kind: shown.kind ?? target.kind)
      ..business = shown.business || target.business;
    for (final change in changes) {
      change(e);
    }
    return true;
  }

  // ---------------------------------------------------------------- links

  bool _link(String s) {
    // Keep `<<stereotypes>>` out of the arrow grammar.
    final m = _linkGrammar.firstMatch(s);
    if (m == null) return false;
    final backwards = m[3] != null && m[10] == null;
    final from = _resolveEnd(m[1]!, target: backwards);
    final to = _resolveEnd(m[12]!, target: !backwards);
    final body = m[4]! + m[9]!;
    var style = LinkStyle.parse(m[5], m[7]);
    if (m[13] != null) {
      style = style.withElementStyle(parseElementStyle(m[13]!));
    }
    final direction = linkDirection(m[6], body.length);
    _links.add(DescriptionLink(
      from: from.id,
      to: to.id,
      fromEnd: linkEnd(m[3], atStart: true),
      toEnd: linkEnd(m[10], atStart: false),
      middle: m[8],
      line: style.line ?? lineOf(body),
      thickness: style.thickness,
      color: style.color,
      textColor: style.textColor,
      hidden: style.hidden,
      label:
          m[14] == null || m[14]!.trim().isEmpty ? null : _text(m[14]!.trim()),
      fromLabel: _unquote(m[2]),
      toLabel: _unquote(m[11]),
      direction: direction,
      length: body.length < 3 ? 1 : body.length - 1,
      labelOnLine: '${m[5]}${m[7]}'.contains('node'),
    ));
    return true;
  }

  /// Grammar of the links.
  RegExp get _linkGrammar => _linkRe;

  /// The element at one end of a link.
  _Draft _resolveEnd(String reference, {required bool target}) =>
      _resolve(reference);

  /// Whether elements without links stay in one row.
  bool get _unlinkedInRow => false;

  bool get _classes => false;

  static String? _unquote(String? s) =>
      s?.trim().replaceAll('"', '').replaceAll(r'\n', '\n');

  // ---------------------------------------------------------------- notes

  bool _note(String s) {
    final named = _namedNoteRe.firstMatch(s);
    if (named != null) {
      final text = named[1] == null
          ? readBlock(_re(r'end\s*note$')).map((l) => l.trim()).join('\n')
          : _text(named[1]!);
      final e = _element(named[2]!, label: text, kind: ElementKind.note);
      if (named[3] != null) e.style = parseElementStyle(named[3]!);
      return true;
    }
    final m = _noteRe.firstMatch(s);
    if (m == null) return false;
    // An omitted target means the element mentioned last.
    final last = _last;
    final (name, member) = _splitMember(m[3]);
    final target = name == null ? last : _resolve(name);
    final text = m[5] != null
        ? _text(m[5]!)
        : readBlock(_re(r'end\s*note$')).map((l) => l.trim()).join('\n');
    if (m[2] != null) {
      if (_links.isEmpty) throw error('No link to attach the note to');
      _links.add(_links
          .removeLast()
          .withNote(text, m[4] == null ? null : parseElementStyle(m[4]!).fill));
      return true;
    }
    if (target == null) throw error('No element to attach the note to');
    // The note lives next to its element, whatever container is open.
    final home = _parentOf(target);
    final e = _Draft('note#${_notes++}', text, ElementKind.note)
      ..attachedTo = target.id
      ..attachedMember = member
      ..side = switch (m[1]?.toLowerCase()) {
        'left' => LinkDirection.left,
        'top' => LinkDirection.up,
        'bottom' => LinkDirection.down,
        _ => LinkDirection.right,
      };
    if (m[4] != null) e.style = parseElementStyle(m[4]!);
    _byId[e.id] = e;
    home.children.add(e);
    _last = target;
    return true;
  }

  /// Splits `Class::member`.
  (String?, String?) _splitMember(String? reference) => (reference, null);

  _Draft _parentOf(_Draft e) {
    _Draft? search(_Draft p) {
      if (p.children.contains(e)) return p;
      for (final c in p.children) {
        final found = search(c);
        if (found != null) return found;
      }
      return null;
    }

    return search(_root) ?? _root;
  }

  // -------------------------------------------------------- data

  bool _json(String s) {
    final m = _re('json\\s+(?:"([^"]*)"\\s+as\\s+)?($_word)\\s*(#\\S+)?\\s*'
            r'(\{.*|\[.*)$')
        .firstMatch(s);
    if (m == null) return false;
    final source = StringBuffer(m[4]!);
    int depth(String t) =>
        RegExp(r'[{\[]').allMatches(t).length -
        RegExp(r'[}\]]').allMatches(t).length;
    final start = pos;
    while (depth(source.toString()) > 0) {
      if (++pos >= lines.length) {
        pos = start;
        throw error('Unterminated json element');
      }
      source.write(lines[pos].text.trim());
    }
    final e = _element(m[2]!, label: m[1] ?? m[2]!, kind: ElementKind.json);
    try {
      e.data = convert.jsonDecode(source.toString());
    } on FormatException catch (x) {
      pos = start;
      throw error('Invalid json: ${x.message}');
    }
    if (m[3] != null) e.style = parseElementStyle(m[3]!);
    return true;
  }

  // --------------------------------------------------------------- result

  DescriptionDiagram _build() {
    final all = _byId.values.toList();
    _nameKinds(all);
    _applyFilters(all);
    bool shown(String id) => !_byId[id]!.removed;
    return DescriptionDiagram(
      elements: [
        for (final e in _root.children)
          if (!e.removed) e.build()
      ],
      links: [
        for (final l in _links)
          if (shown(l.from) && shown(l.to)) l
      ],
      leftToRight: _leftToRight,
      unlinkedInRow: _unlinkedInRow,
      classes: _classes,
      hideStereotypes: _hideStereotypes,
      sprites: sprites,
      style: style,
      skinparams: skinparams,
      decorations: buildDecorations(),
    );
  }

  /// Names that were only mentioned are actors next to use cases, and
  /// interfaces otherwise.
  void _nameKinds(List<_Draft> all) {
    final useCases = all.any((e) =>
        !e.business &&
        (e.kind == ElementKind.usecase || e.kind == ElementKind.actor));
    for (final e in all) {
      e.kind ??= useCases ? ElementKind.actor : ElementKind.interface;
    }
  }

  void _applyFilters(List<_Draft> all) {
    final linked = {
      for (final l in _links) ...[l.from, l.to]
    };
    for (final (verb, what) in _filters) {
      for (final e in all) {
        final hit = switch (what[0]) {
          '*' => true,
          r'$' => e.tags.contains(what.substring(1)),
          '@' => what.toLowerCase() == '@unlinked' &&
              !linked.contains(e.id) &&
              e.children.isEmpty,
          '<' => e.stereotypes
              .contains(what.replaceAll(RegExp(r'^<<\s*|\s*>>$'), '')),
          _ => e.id == _read(what).name,
        };
        if (!hit) continue;
        switch (verb) {
          case 'hide':
            e.hidden = true;
          case 'remove':
            e.removed = true;
          default:
            e.hidden = e.removed = false;
        }
      }
    }
  }
}

LinkLine lineOf(String body) => switch (body[0]) {
      '.' => LinkLine.dashed,
      '~' => LinkLine.dotted,
      '=' => LinkLine.bold,
      _ => LinkLine.solid,
    };

LinkDirection linkDirection(String? word, int length) =>
    switch (word?.toLowerCase()[0]) {
      'l' => LinkDirection.left,
      'r' => LinkDirection.right,
      'u' => LinkDirection.up,
      'd' => LinkDirection.down,
      _ => length == 1 ? LinkDirection.right : LinkDirection.down,
    };

LinkEnd? linkEnd(String? s, {required bool atStart}) => switch (s) {
      null => null,
      '<' || '>' => LinkEnd.arrow,
      '<<' || '>>' => LinkEnd.filledArrow,
      '<|' || '|>' || '^' => LinkEnd.triangle,
      '<||' || '||>' => LinkEnd.redefines,
      '<|:' || ':|>' => LinkEnd.definedBy,
      '*' => LinkEnd.diamond,
      'o' => LinkEnd.openDiamond,
      '0' => LinkEnd.circle,
      '@' => LinkEnd.disc,
      '+' => LinkEnd.plus,
      '#' => LinkEnd.square,
      'x' => LinkEnd.cross,
      '(' || ')' => LinkEnd.socket,
      '(0' || '0)' => LinkEnd.ballAndSocket,
      '}' || '{' => LinkEnd.many,
      '||' => LinkEnd.one,
      '|o' || 'o|' => LinkEnd.zeroOrOne,
      '}o' || 'o{' => LinkEnd.zeroOrMany,
      '}|' || '|{' => LinkEnd.oneOrMany,
      '()' => null,
      '>o' || 'o<' => LinkEnd.arrowAtCircle,
      '>x' || 'x<' => LinkEnd.arrowAtCross,
      _ => LinkEnd.halfArrow,
    };

/// Bracketed arrow attributes: `[#red,dashed,thickness=2]`.
class LinkStyle {
  final Color? color;
  final Color? textColor;
  final LinkLine? line;
  final double? thickness;
  final bool hidden;

  const LinkStyle(
      {this.color,
      this.textColor,
      this.line,
      this.thickness,
      this.hidden = false});

  factory LinkStyle.parse(String? first, [String? second]) {
    Color? color;
    LinkLine? line;
    double? thickness;
    var hidden = false;
    final parts = '${first ?? ''},${second ?? ''}'
        .replaceAll(RegExp(r'[\[\]]'), '')
        .split(RegExp(r'[,;]'));
    for (final raw in parts) {
      final part = raw.trim().toLowerCase();
      if (part.startsWith('#')) {
        color ??= text_colors.tryParseColor(part.substring(1));
      } else if (part.startsWith('thickness=')) {
        thickness = double.tryParse(part.substring(10));
      } else {
        switch (part) {
          case 'bold':
            line = LinkLine.bold;
          case 'dashed':
            line = LinkLine.dashed;
          case 'dotted':
            line = LinkLine.dotted;
          case 'plain':
            line = LinkLine.solid;
          case 'hidden':
            hidden = true;
        }
      }
    }
    return LinkStyle(
        color: color, line: line, thickness: thickness, hidden: hidden);
  }

  LinkStyle withElementStyle(ElementStyle s) => LinkStyle(
        color: s.line ?? s.fill ?? color,
        textColor: s.text,
        line: s.lineStyle ?? line,
        thickness: thickness,
        hidden: hidden,
      );
}

/// Layer colours of ArchiMate, usable as `#Business`.
const _archimateColors = {
  'application': Color(0xFFC2F0FF),
  'business': Color(0xFFFFFFCC),
  'implementation': Color(0xFFFFE0E0),
  'motivation': Color(0xFFCCCCFF),
  'physical': Color(0xFF97FF97),
  'strategy': Color(0xFFF8E7C0),
  'technology': Color(0xFFC9FFC9),
};

ElementStyle parseElementStyle(String spec) {
  Color? color(String raw) {
    final name = raw.replaceFirst('#', '');
    if (name.toLowerCase() == 'transparent') return const Color(0x00000000);
    return text_colors.tryParseColor(name) ??
        _archimateColors[name.toLowerCase()];
  }

  Color? fill, line, text;
  LinkLine? lineStyle;
  for (final raw in spec.replaceFirst('#', '').split(';')) {
    final part = raw.trim();
    final lower = part.toLowerCase();
    if (lower.startsWith('line:')) {
      line = color(part.substring(5));
    } else if (lower.startsWith('text:')) {
      text = color(part.substring(5));
    } else if (lower.startsWith('back:')) {
      fill = color(part.substring(5));
    } else if (lower.startsWith('line.')) {
      lineStyle = switch (lower.substring(5)) {
        'bold' => LinkLine.bold,
        'dashed' => LinkLine.dashed,
        'dotted' => LinkLine.dotted,
        _ => LinkLine.solid,
      };
    } else if (part.isNotEmpty) {
      fill = color(part);
    }
  }
  return ElementStyle(fill: fill, line: line, text: text, lineStyle: lineStyle);
}
