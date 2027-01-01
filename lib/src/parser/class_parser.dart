part of 'description_parser.dart';

const _classKinds = {
  'abstract': ClassKind.abstractClass,
  'abstract class': ClassKind.abstractClass,
  'annotation': ClassKind.annotation,
  'class': ClassKind.class_,
  'dataclass': ClassKind.dataclass,
  'entity': ClassKind.entity,
  'enum': ClassKind.enum_,
  'exception': ClassKind.exception,
  'interface': ClassKind.interface,
  'metaclass': ClassKind.metaclass,
  'protocol': ClassKind.protocol,
  'record': ClassKind.record,
  'stereotype': ClassKind.stereotype,
  'struct': ClassKind.struct,
};

final _classRe = _re(r'([-+#~])?(abstract\s+class|'
    '${_classKinds.keys.where((k) => !k.contains(' ')).join('|')}|'
    r'object|map)(?=[\s"])\s*(.*)$');

/// `name`, `pkg.name`, `name::member`, `Name<T>`.
const _className = r'[\p{L}\p{N}_$]+(?:(?:\.|::)[\p{L}\p{N}_$]+)*'
    r'(?:::"[^"]*")?(?:<[\p{L}\p{N}_$\s,?]+>)?';
const _classReference = r'(?:\(\)\s*(?:"[^"]*"|[\p{L}\p{N}_$]+)'
    r'|\[[^\]]*\]|\([^()]+\)/?|:[^:]+:/?|"[^"]*"|'
    '$_className)';
final _classLinkRe = _linkBetween(_classReference);
final _memberLineRe =
    RegExp('^("[^"]*"|$_className)\\s*:\\s*(.+)\$', unicode: true);
final _coupleRe = RegExp('^\\(\\s*($_className)\\s*,\\s*($_className)\\s*\\)\$',
    unicode: true);
final _portionRe = _re(r'(hide|show)\s+(?:(<<.*?>>|"[^"]*"|\S+)\s+)??'
    r'(empty\s+)?((?:(?:public|private|protected|package)\b[\s,]*(?:and\s+)?)*)'
    r'(members?|fields?|attributes?|methods?|circles?|stereotypes?)$');

/// Elements of component and use case diagrams only.
final _otherRe = _re(r'(actor/?|usecase/?|component|node|artifact|agent|'
    r'boundary|cloud|folder|frame|storage|rectangle|card|file)\s+["\w]');

/// True when a `@startuml` body reads as a class, object or entity diagram.
bool looksLikeClass(Iterable<String> body) {
  var marked = false, state = false, found = false;
  var other = false, mixed = false;
  var depth = 0;
  for (final s in _telling(body)) {
    // Members of a class may look like anything.
    if (depth > 0) {
      depth += '{'.allMatches(s).length - '}'.allMatches(s).length;
      continue;
    }
    if (_re(r'(?:(robust|concise|clock|binary|analog)\s+["\w]|@\S|'
            r'mode\s+(compact|tabular))')
        .hasMatch(s)) {
      return false;
    }
    final m = _classRe.firstMatch(s);
    if (m != null &&
        RegExp(r'^["$\p{L}\p{N}_]', unicode: true).hasMatch(m[3]!)) {
      final opens = s.endsWith('{');
      if (opens) depth = 1;
      // `entity` and `interface` alone also occur in other diagrams.
      if (m[2]!.toLowerCase() != 'entity' || opens) marked = true;
      continue;
    }
    if (_re(r'allow_?mixing').hasMatch(s)) mixed = true;
    if (_otherRe.hasMatch(s)) other = true;
    if (s.contains('[*]') || _re(r'state\s').hasMatch(s)) state = true;
    if (_re(r'(participant|activate|deactivate|autonumber|alt|loop|opt|par|'
            r'group|box|create|destroy)\s+["\w(]')
        .hasMatch(s)) {
      return marked;
    }
    found |= _portionRe.hasMatch(s) ||
        _re(r'(?:(package|namespace|together)\b.*\{$|<>\s*\w|diamond\s+\w|'
                r'set\s+(namespace)?separator|'
                r'(left to right|top to bottom)\s+direction)')
            .hasMatch(s);
    final link = _classLinkRe.firstMatch(s);
    if (link == null) continue;
    final ends = '${link[3] ?? ''} ${link[10] ?? ''}';
    final body = '${link[4]}${link[9]}';
    found |= RegExp(r'[*#+^{}|@]').hasMatch(ends) ||
        // Messages of a sequence have an arrow head.
        !RegExp(r'[<>\\/]').hasMatch(ends) ||
        body.contains('.') ||
        link[6] != null;
  }
  return marked || found && !state && (mixed || !other);
}

class _ClassDraft {
  var kind = ClassKind.class_;
  String? generics;
  Visibility? visibility;
  var members = <ClassMember>[];
  bool declared = false;
  bool showSpot = true;
  bool showStereotypes = true;
  bool showFields = true;
  bool showMethods = true;

  _ClassDraft();

  static final _picture = RegExp(r'^\(\s*\$([\w/.-]+)\s*(?:,[^)]*)?\)\s*(.*)$');
  static final _spot = RegExp(r'^\(\s*(\S)\s*(?:,\s*([^)]*))?\)\s*(.*)$');

  Classifier build(_Draft e) {
    String? letter;
    Color? color;
    String? picture;
    for (final s in e.stereotypes.toList()) {
      if (_picture.firstMatch(s) case final m?) {
        picture = m[1];
        e.stereotypes.remove(s);
        if (m[2]!.isNotEmpty) e.stereotypes.add(m[2]!);
        continue;
      }
      final m = _spot.firstMatch(s);
      if (m == null) continue;
      letter = m[1];
      color = m[2] == null ? null : parseElementStyle('#${m[2]!.trim()}').fill;
      e.stereotypes.remove(s);
      if (m[3]!.isNotEmpty) e.stereotypes.add(m[3]!);
    }
    return Classifier(
      kind: kind,
      generics: generics,
      visibility: visibility,
      members: members,
      spot: letter,
      spotColor: color,
      spotSprite: picture,
      showSpot: showSpot,
      showStereotypes: showStereotypes,
      showFields: showFields,
      showMethods: showMethods,
    );
  }
}

/// Parses class, object and entity diagrams. Everything a component or use
/// case diagram knows may be mixed in.
class ClassParser extends DescriptionParser {
  @override
  bool get _classes => true;

  /// Separator of package names; null switches packages by name off.
  String? _separator = '.';

  /// Elements and packages by their full path.
  final _paths = <String, _Draft>{};
  final _portions = <RegExpMatch>[];

  @override
  bool _statement(String s) {
    var m = _re(r'set\s+(?:namespace)?separator\s+(\S+)$').firstMatch(s);
    if (m != null) {
      _separator = m[1]!.toLowerCase() == 'none' ? null : m[1];
      return true;
    }
    m = _portionRe.firstMatch(s);
    if (m != null) {
      _portions.add(m);
      return true;
    }
    return _class(s) ||
        _simple(s) ||
        _package(s) ||
        _link(s) ||
        _member(s) ||
        super._statement(s);
  }

  // -------------------------------------------------------------- packages

  String get _here => _open.last == _root ? '' : _pathOf(_open.last);

  String _pathOf(_Draft e) => _paths.entries
      .firstWhere((p) => identical(p.value, e), orElse: () => MapEntry(e.id, e))
      .key;

  String _join(String path, String name) =>
      path.isEmpty ? name : '$path${_separator ?? '.'}$name';

  List<String> _split(String name) {
    final by = _separator;
    if (by == null) return [name];
    final parts = name.split(by);
    return parts.any((p) => p.isEmpty) ? [name] : parts;
  }

  /// The package at [parts], created with its parents when needed.
  _Draft _packageAt(List<String> parts) {
    // A path may repeat the packages that are open.
    var path = '';
    var home = _root;
    if (_here.isNotEmpty && !_paths.containsKey(parts.first)) {
      path = _here;
      home = _open.last;
    }
    for (final part in parts) {
      path = _join(path, part);
      home = _paths[path] ??= () {
        final e = _Draft(_free(path), part, ElementKind.package)
          ..container = true;
        _byId[e.id] = e;
        home.children.add(e);
        return e;
      }();
    }
    return home;
  }

  String _free(String id) => _byId.containsKey(id) ? _free('$id ') : id;

  bool _package(String s) {
    // `package a { class B }` on one line.
    final whole = _re(r'((?:package|namespace)\s[^{]*\{)\s*([^{}\s].*?)\s*\}$')
        .firstMatch(s);
    if (whole != null) {
      return _package(whole[1]!) && _statement(whole[2]!) && _statement('}');
    }
    final m =
        _re('(?:package|namespace)\\s+("[^"]*"|$_className)(?=\\s|\$|#|\\{)'
                r'(.*)$')
            .firstMatch(s);
    if (m == null) return false;
    var rest = m[2]!.trim();
    final empty = RegExp(r'\{\s*\}$').firstMatch(rest);
    if (empty != null) rest = rest.substring(0, empty.start);
    if (rest.contains(RegExp(r'(^|\s)as\s'))) {
      if (!super._declaration('package ${m[1]} $rest')) return false;
    } else {
      final quoted = m[1]!.startsWith('"');
      final parts = quoted ? [_read(m[1]!).name] : _split(m[1]!);
      final target = _packageAt(parts);
      if (!super
          ._declaration('package "${target.label}" as "${target.id}" $rest')) {
        return false;
      }
    }
    _paths.putIfAbsent(_join(_pathAbove(_last!), _last!.id), () => _last!);
    if (empty != null) _last!.container = true;
    return true;
  }

  String _pathAbove(_Draft e) {
    final parent = _parentOf(e);
    return identical(parent, _root) ? '' : _pathOf(parent);
  }

  // --------------------------------------------------------------- classes

  /// Finds an element by the name used in a statement, looking into the open
  /// packages first.
  _Draft? _find(String name) {
    for (final open in _open.reversed) {
      if (open == _root) continue;
      final e = _paths[_join(_pathOf(open), name)];
      if (e != null) return e;
    }
    return _paths[name] ?? _byId[name];
  }

  /// The element called [name]; [declared] tells that the statement defines
  /// it here, so one of another package is a different element.
  _Draft _named(String name, {bool declared = false, bool plain = false}) {
    final found = _find(name);
    if (found != null) {
      final elsewhere = declared &&
          (found.kind == ElementKind.package ||
              (found.classifier?.declared ?? false) &&
                  !_paths.containsKey(name) &&
                  !_open.last.children.contains(found));
      if (!elsewhere) return _last = found;
    }
    final parts = plain ? [name] : _split(name);
    final home = parts.length == 1
        ? _open.last
        : _packageAt(parts.sublist(0, parts.length - 1));
    final path = _join(identical(home, _root) ? '' : _pathOf(home), parts.last);
    final id = _byId.containsKey(name) ? _free(path) : name;
    _home = home;
    final e = _element(id, label: _text(parts.last));
    _home = null;
    return _paths[path] = e;
  }

  _ClassDraft _classifier(_Draft e, [ClassKind? kind]) {
    e.kind ??= ElementKind.classifier;
    final c = e.classifier ??= _ClassDraft();
    if (kind != null) c.kind = kind;
    return c;
  }

  static Visibility? _visibility(String? mark) => switch (mark) {
        '+' => Visibility.public,
        '-' => Visibility.private,
        '#' => Visibility.protected,
        '~' => Visibility.packagePrivate,
        '*' => Visibility.mandatory,
        _ => null,
      };

  bool _class(String s) {
    final m = _classRe.firstMatch(s);
    if (m == null) return false;
    final keyword = m[2]!.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    var rest = m[3]!.trim();
    String? inline;
    final braces = RegExp(r'\{([^{}]*(?:\{\w+\}[^{}]*)*)\}$').firstMatch(rest);
    final opens = rest.endsWith('{');
    if (opens) {
      rest = rest.substring(0, rest.length - 1).trim();
    } else if (braces != null) {
      inline = braces[1]!.trim();
      rest = rest.substring(0, braces.start).trim();
    }
    final name =
        RegExp('^("[^"]*"|(?:[^\\s"<{:]|::)+)', unicode: true).firstMatch(rest);
    if (name == null) return false;
    rest = rest.substring(name.end);

    String? generics;
    if (rest.startsWith('<') && !rest.startsWith('<<')) {
      var depth = 0, end = 0;
      for (; end < rest.length; end++) {
        if (rest[end] == '<') depth++;
        if (rest[end] == '>' && --depth == 0) break;
      }
      if (depth == 0) {
        generics = rest.substring(1, end).trim();
        rest = rest.substring(end + 1);
      }
    }
    final changes = <void Function(_Draft)>[];
    rest = _attributes(rest, changes.add);
    final parents = <(String, bool)>[];
    rest = rest.replaceAllMapped(
        RegExp(
            r'\b(extends|implements)\s+(.*?)(?=\s+(?:extends|implements)\s|$)',
            caseSensitive: false), (p) {
      for (final parent in p[2]!.split(',')) {
        parents.add((
          parent.trim().replaceAll(RegExp(r'<.*>$'), ''),
          p[1]!.toLowerCase() == 'implements'
        ));
      }
      return '';
    }).trim();

    var id = _read(name[1]!).name;
    String? label;
    var plain = name[1]!.startsWith('"');
    String? type;
    final alias = RegExp('^as\\s+("[^"]*"|$_className)\$',
            unicode: true, caseSensitive: false)
        .firstMatch(rest);
    if (alias != null) {
      final other = _read(alias[1]!).name;
      if (plain || !alias[1]!.startsWith('"')) {
        label = id;
        id = other;
        plain = false;
      } else {
        label = other;
      }
    } else if (keyword == 'object' && rest.startsWith(':')) {
      type = rest.substring(1).trim();
    } else if (rest.isNotEmpty) {
      return false;
    }

    final e = _named(id, declared: true, plain: plain);
    if (label != null) {
      e.label = _text(label);
    } else if (keyword == 'object' || keyword == 'map') {
      e.label = _text(id);
    }
    if (type != null) e.label = '${e.label} : $type';
    e.kind = switch (keyword) {
      'object' => ElementKind.object,
      'map' => ElementKind.map,
      _ => ElementKind.classifier,
    };
    final c = _classifier(e, _classKinds[keyword])..declared = true;
    c.generics = generics ?? c.generics;
    c.visibility = _visibility(m[1]) ?? c.visibility;
    for (final change in changes) {
      change(e);
    }
    if (opens) {
      for (final line in readBlock(RegExp(r'^\}$'))) {
        _addMember(e, line.trim());
      }
    } else if (inline != null) {
      _addMember(e, inline);
    }
    for (final (parent, implements) in parents) {
      final p = _named(parent);
      if (p.kind == null && implements) {
        _classifier(p, ClassKind.interface);
      }
      _links.add(DescriptionLink(
        from: p.id,
        to: e.id,
        fromEnd: LinkEnd.triangle,
        line: implements ? LinkLine.dashed : LinkLine.solid,
      ));
    }
    _last = e;
    return true;
  }

  /// `diamond name`, `<> name`, `circle name`, `() name` and `state name`.
  bool _simple(String s) {
    final m = _re('(diamond|<>|circle|state|\\(\\))\\s*("[^"]*"|$_className)'
            '(?:\\s+as\\s+($_className))?\\s*(#\\S+)?\$')
        .firstMatch(s);
    if (m == null) return false;
    final name = _read(m[2]!).name;
    final e = _named(m[3] ?? name, declared: true, plain: true)
      ..label = _text(name)
      ..kind = switch (m[1]!.toLowerCase()) {
        'diamond' || '<>' => ElementKind.diamond,
        'state' => ElementKind.state,
        _ => ElementKind.circle,
      };
    if (e.kind == ElementKind.state) e.description = '';
    if (m[4] != null) e.style = parseElementStyle(m[4]!);
    return true;
  }

  // --------------------------------------------------------------- members

  static final _separatorRe = RegExp(r'^(--|\.\.|==|__)(?:(.*)\1)?$');
  static final _modifierRe = RegExp(
      r'\{\s*(static|classifier|abstract|field|method)\s*\}\s*',
      caseSensitive: false);

  void _addMember(_Draft e, String raw) {
    if (raw.isEmpty || raw.startsWith("'")) return;
    final members = _classifier(e).members;
    if (e.kind == ElementKind.map) {
      final link = RegExp(r'^(.*?)\s*\*(-+>)\s*(\S+)$').firstMatch(raw);
      if (link != null) {
        final key = link[1]!.trim();
        members.add(ClassMember(key));
        final length = link[2]!.length - 1;
        _links.add(DescriptionLink(
          from: e.id,
          fromMember: key,
          to: _named(link[3]!).id,
          toEnd: LinkEnd.arrow,
          direction: linkDirection(null, length),
          length: length < 3 ? 1 : length - 1,
        ));
        return;
      }
      final at = raw.indexOf('=>');
      members.add(at < 0
          ? ClassMember(_text(raw))
          : ClassMember(_text(raw.substring(0, at).trim()),
              value: _text(raw.substring(at + 2).trim())));
      return;
    }
    final rule = _separatorRe.firstMatch(raw);
    if (rule != null) {
      members.add(ClassMember(rule[2]?.trim() ?? '', separator: rule[1]));
      return;
    }
    final modifiers = <String>{};
    var text = raw.replaceAllMapped(_modifierRe, (m) {
      modifiers.add(m[1]!.toLowerCase());
      return '';
    }).trim();
    Visibility? visibility;
    final mark = RegExp(r'^([-+#~*])(?!\1)\s*(.*)$').firstMatch(text);
    if (mark != null) {
      visibility = _visibility(mark[1]);
      text = mark[2]!;
    } else if (RegExp(r'^\\[-+#~*]').hasMatch(text)) {
      text = text.substring(1);
    }
    members.add(ClassMember(
      _text(text.replaceAll('<<', '«').replaceAll('>>', '»')),
      visibility: visibility,
      isStatic:
          modifiers.contains('static') || modifiers.contains('classifier'),
      isAbstract: modifiers.contains('abstract'),
      isMethod: modifiers.contains('method') ||
          text.contains('(') && !modifiers.contains('field'),
    ));
  }

  bool _member(String s) {
    final m = _memberLineRe.firstMatch(s);
    if (m == null) return false;
    _addMember(_named(_read(m[1]!).name, plain: m[1]!.startsWith('"')), m[2]!);
    return true;
  }

  // ----------------------------------------------------------------- links

  @override
  (String?, String?) _splitMember(String? reference) {
    if (reference == null || reference.startsWith(RegExp(r'["(\[:]'))) {
      return (reference, null);
    }
    final at = reference.lastIndexOf('::');
    if (at < 0 || _find(reference) != null) return (reference, null);
    final name = reference.substring(0, at);
    if (_separator == '::' && _find(name) == null) return (reference, null);
    return (name, reference.substring(at + 2).replaceAll('"', ''));
  }

  @override
  _Draft _resolve(String reference) {
    final r = reference.trim();
    final couple = _coupleRe.firstMatch(r);
    if (couple != null) return _pointBetween(couple[1]!, couple[2]!);
    final read = _read(r);
    if (read.kind != null) {
      return _find(read.name) ?? super._resolve(r);
    }
    final e = _named(read.name.replaceAll(RegExp(r'<.*>$'), ''),
        plain: r.startsWith('"'));
    return _last = e;
  }

  /// The point on the link between two classes, for an association class.
  _Draft _pointBetween(String first, String second) {
    final a = _named(first), b = _named(second);
    final id = '(${a.id}, ${b.id})';
    final known = _byId[id] ?? _byId['(${b.id}, ${a.id})'];
    if (known != null) return known;
    final at = _links.lastIndexWhere((l) =>
        l.from == a.id && l.to == b.id || l.from == b.id && l.to == a.id);
    if (at < 0) throw error('No link between ${a.id} and ${b.id}');
    final l = _links.removeAt(at);
    _home = _parentOf(a);
    final point = _element(id, label: '', kind: ElementKind.point);
    _home = null;
    DescriptionLink half(String from, String to, bool first) => DescriptionLink(
          from: from,
          to: to,
          fromEnd: first ? l.fromEnd : null,
          toEnd: first ? null : l.toEnd,
          line: l.line,
          thickness: l.thickness,
          color: l.color,
          textColor: l.textColor,
          hidden: l.hidden,
          label: first ? l.label : null,
          fromLabel: first ? l.fromLabel : null,
          toLabel: first ? null : l.toLabel,
          direction: l.direction,
          note: first ? l.note : null,
          noteColor: l.noteColor,
          fromMember: first ? l.fromMember : null,
          toMember: first ? null : l.toMember,
          visibility: first ? l.visibility : null,
          readsForward: first ? l.readsForward : null,
        );
    _links.insertAll(at, [half(l.from, id, true), half(id, l.to, false)]);
    return point;
  }

  @override
  bool _link(String s) {
    final m = _classLinkRe.firstMatch(s);
    if (m == null) return false;
    final (fromName, fromMember) = _splitMember(m[1]);
    final (toName, toMember) = _splitMember(m[12]);
    final from = _resolve(fromName!), to = _resolve(toName!);
    // `ball ()- class`
    if (m[3] == '()') _lollipop(from);
    if (m[10] == '()') _lollipop(to);
    final body = m[4]! + m[9]!;
    var style = LinkStyle.parse(m[5], m[7]);
    if (m[13] != null) {
      style = style.withElementStyle(parseElementStyle(m[13]!));
    }
    var label = m[14]?.trim() ?? '';
    bool? forward;
    if (label.endsWith(' >') || label.startsWith('> ')) forward = true;
    if (label.endsWith(' <') || label.startsWith('< ')) forward = false;
    if (forward != null) {
      label = label.replaceAll(RegExp(r'^[<>] | [<>]$'), '').trim();
    }
    Visibility? visibility;
    final mark = RegExp(r'^([-+#~])\s*(?=[\w"])').firstMatch(label);
    if (mark != null) {
      visibility = _visibility(mark[1]);
      label = label.substring(mark.end);
    }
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
      label: label.isEmpty ? null : _text(label),
      fromLabel: DescriptionParser._unquote(m[2]),
      toLabel: DescriptionParser._unquote(m[11]),
      direction: linkDirection(m[6], body.length),
      length: body.length < 3 ? 1 : body.length - 1,
      fromMember: fromMember,
      toMember: toMember,
      visibility: visibility,
      readsForward: forward,
    ));
    return true;
  }

  static void _lollipop(_Draft e) => e.kind ??= ElementKind.lollipop;

  static String _text(String raw) => DescriptionParser._text(raw);

  // ---------------------------------------------------------------- result

  @override
  void _nameKinds(List<_Draft> all) {
    for (final e in all) {
      if (e.shape case final shape?
          when e.children.isEmpty && e.id.trim() != e.label) {
        e.kind = ElementKind.package;
        e.stereotypes.add(shape);
      }
      e.kind ??= ElementKind.classifier;
      if (e.kind == ElementKind.classifier) _classifier(e);
    }
    for (final rule in _portions) {
      for (final e in all) {
        if (e.classifier != null && _concerns(rule[2], e)) {
          _applyPortion(rule, e);
        }
      }
    }
  }

  bool _concerns(String? target, _Draft e) {
    if (target == null || target == '*') return true;
    if (target.startsWith('<<')) {
      final name = target.substring(2, target.length - 2).trim();
      return e.stereotypes
          .any((s) => s.replaceFirst(RegExp(r'^\(.*?\)\s*'), '') == name);
    }
    if (target.startsWith(r'$') && e.tags.contains(target.substring(1))) {
      return true;
    }
    final kind = _classKinds[target.toLowerCase()];
    if (kind != null) {
      return e.kind == ElementKind.classifier && e.classifier!.kind == kind;
    }
    if (target.toLowerCase() == 'object') return e.kind == ElementKind.object;
    return identical(_find(_read(target).name), e);
  }

  static void _applyPortion(RegExpMatch rule, _Draft e) {
    final show = rule[1]!.toLowerCase() == 'show';
    final c = e.classifier!;
    final portion = rule[5]!.toLowerCase();
    if (portion.startsWith('circle')) {
      c.showSpot = show;
      return;
    }
    if (portion.startsWith('stereotype')) {
      c.showStereotypes = show;
      return;
    }
    final fields = !portion.startsWith('method');
    final methods = portion.startsWith('me');
    final kinds = [
      for (final m in RegExp(r'public|private|protected|package')
          .allMatches(rule[4]!.toLowerCase()))
        switch (m[0]) {
          'public' => Visibility.public,
          'private' => Visibility.private,
          'protected' => Visibility.protected,
          _ => Visibility.packagePrivate,
        }
    ];
    if (kinds.isNotEmpty) {
      if (!show) {
        c.members = [
          for (final m in c.members)
            if (!(kinds.contains(m.visibility) &&
                (m.isMethod ? methods : fields)))
              m
        ];
      }
      return;
    }
    final onlyEmpty = rule[3] != null;
    if (fields &&
        !(onlyEmpty &&
            c.members.any((m) => !m.isMethod && m.separator == null))) {
      c.showFields = show;
    }
    if (methods && !(onlyEmpty && c.members.any((m) => m.isMethod))) {
      c.showMethods = show;
    }
  }
}
