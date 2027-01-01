import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import 'line_body.dart';

class _Node {
  final int depth;
  final String text;
  final MindmapSide side;
  final bool boxless;
  final Color? color;
  final List<String> stereotypes;
  final String? alias;
  final children = <_Node>[];

  _Node(this.text,
      {required this.depth,
      required this.side,
      required this.boxless,
      this.color,
      this.stereotypes = const [],
      this.alias});

  MindmapNode build() => MindmapNode(
        text: text,
        depth: depth,
        side: side,
        boxless: boxless,
        color: color,
        stereotypes: stereotypes,
        alias: alias,
        children: [for (final child in children) child.build()],
      );
}

/// Bodies of `@startmindmap` and `@startwbs`.
class TreeParser extends LineBodyParser {
  static final _marker = RegExp(r'^(\s*)([*+-]+|#+)');
  static final _color = RegExp(r'^\[(#?\w+)\]');
  static final _alias = RegExp(r'^\(([^()\s]+)\)');
  static final _named =
      RegExp(r'^\s*"(.+)"\s+as\s+([\p{L}\p{N}_.]+)\s*$', unicode: true);
  static final _stereotypes = RegExp(r'((?:<<[^<>]+>>\s*)+)$');
  static final _stereotype = RegExp('<<([^<>]+)>>');
  static final _end = RegExp(r'^(.*);\s*((?:<<[^<>]+>>\s*)*)$');
  static final _code = RegExp(r'<(/?)(?:code|pre)>', caseSensitive: false);
  static final _direction = RegExp(
      r'^(left to right|right to left|top to bottom|bottom to top)\s+'
      r'direction(?:\s+(left|right)\s+side)?$',
      caseSensitive: false);
  static final _side = RegExp(r'^(left|right)\s+side$', caseSensitive: false);
  static final _link = RegExp(
      r'^([\p{L}\p{N}_.]+)\s*(<?)[-.]+(>?)\s*([\p{L}\p{N}_.]+)'
      r'\s*(?:<<([^<>]+)>>)?\s*(#[\w#;:.]+)?\s*(?::.*)?$',
      unicode: true);

  final bool _wbs;
  final _roots = <_Node>[];
  final _links = <WbsLink>[];

  /// The last node and those above it.
  final _open = <_Node>[];

  /// Nodes of an indented list that are still open, with their indentation.
  final _indents = <(int, int)>[];
  var _current = MindmapSide.right;
  var _vertical = false;

  TreeParser._({required bool wbs}) : _wbs = wbs;

  static MindmapDiagram parseMindmap(String body, int firstLine) {
    final p = TreeParser._(wbs: false).._read(body, firstLine);
    return MindmapDiagram(
      roots: [for (final root in p._roots) root.build()],
      vertical: p._vertical,
      style: p.style.isEmpty ? null : p.style,
      decorations: p.buildDecorations(),
    );
  }

  static WbsDiagram parseWbs(String body, int firstLine) {
    final p = TreeParser._(wbs: true).._read(body, firstLine);
    return WbsDiagram(
      root: p._roots.firstOrNull?.build(),
      links: List.unmodifiable(p._links),
      style: p.style.isEmpty ? null : p.style,
      decorations: p.buildDecorations(),
    );
  }

  void _read(String body, int firstLine) {
    lines = [
      for (final (i, text) in body.replaceAll('\r', '').split('\n').indexed)
        (text: text, line: firstLine + i, column: 1)
    ];
    final aliases = <String>{};
    for (pos = 0; pos < lines.length; pos++) {
      final raw = lines[pos].text;
      final text = raw.trim();
      if (skipTrivia(text) || text.startsWith('!')) continue;
      final marker = _marker.firstMatch(raw);
      if (marker != null) {
        final alias = _readNode(raw, marker).alias;
        if (alias != null) aliases.add(alias);
        continue;
      }
      if (parseCommon(text) || _readSide(text)) continue;
      final link = _wbs ? _link.firstMatch(text) : null;
      if (link == null) throw error('Unexpected line "$text"');
      for (final end in [link[1]!, link[4]!]) {
        if (!aliases.contains(end)) throw error('No such node "$end"');
      }
      final back = link[2]!.isNotEmpty && link[3]!.isEmpty;
      _links.add(WbsLink(
        from: link[back ? 4 : 1]!,
        to: link[back ? 1 : 4]!,
        stereotype: link[5]?.trim(),
        color: link[6] == null ? null : _linkColor(link[6]!),
      ));
    }
    _applySkinparams();
  }

  /// `#blue` or `#line:blue;line.dashed`.
  static Color? _linkColor(String spec) {
    for (final part in spec.substring(1).split(';')) {
      final color = text_colors
          .tryParseColor(part.replaceFirst(RegExp('^(?:line|color):'), ''));
      if (color != null) return color;
    }
    return null;
  }

  bool _readSide(String text) {
    if (_wbs) return false;
    final side = _side.firstMatch(text);
    if (side != null) {
      _current = side[1]!.toLowerCase() == 'left'
          ? MindmapSide.left
          : MindmapSide.right;
      return true;
    }
    final m = _direction.firstMatch(text);
    if (m == null) return false;
    // There is no tree that grows upwards; PlantUML draws it to the left.
    final way = m[1]!.toLowerCase();
    final left = m[2]?.toLowerCase() == 'left' ||
        way == 'right to left' ||
        way == 'bottom to top';
    _current = left ? MindmapSide.left : MindmapSide.right;
    _vertical = !left && way == 'top to bottom';
    return true;
  }

  _Node _readNode(String raw, RegExpMatch marker) {
    final run = marker[2]!;
    var rest = raw.substring(marker.end);
    var depth = run.length;
    var side = _current;
    if (run.endsWith('+')) side = MindmapSide.right;
    if (run.endsWith('-')) side = MindmapSide.left;
    if (run.endsWith('*') && !run.startsWith('*')) {
      // `-** text`
      depth--;
      side = run.startsWith('-') ? MindmapSide.left : MindmapSide.right;
    } else if (run == '*' || run == '#') {
      depth = _indented(marker[1]!.length);
    }

    var boxless = false;
    Color? color;
    String? alias;
    if (_wbs) side = run.endsWith('-') ? MindmapSide.left : MindmapSide.right;
    while (true) {
      final m = _color.firstMatch(rest);
      if (m != null && color == null && !(boxless && !_wbs)) {
        color = text_colors.tryParseColor(m[1]!);
        if (color == null) throw error('No such color "${m[1]}"');
        rest = rest.substring(m.end);
      } else if (rest.startsWith('_') && !boxless) {
        boxless = true;
        rest = rest.substring(1);
      } else if (_wbs && (rest.startsWith('<') || rest.startsWith('>'))) {
        if (rest.startsWith('<<') || rest.startsWith('<&')) break;
        side = rest[0] == '<' ? MindmapSide.left : MindmapSide.right;
        rest = rest.substring(1);
      } else if (_wbs && alias == null && _alias.hasMatch(rest)) {
        final m = _alias.firstMatch(rest)!;
        alias = m[1];
        rest = rest.substring(m.end);
      } else {
        break;
      }
    }

    String text;
    var stereotypes = '';
    if (rest.trimLeft().startsWith(':')) {
      (text, stereotypes) = _readBlock(rest.trimLeft().substring(1).trimLeft());
    } else {
      text = rest.trimLeft();
      final m = _stereotypes.firstMatch(text);
      if (m != null) {
        stereotypes = m[1]!;
        text = text.substring(0, m.start);
      }
      final named = _wbs ? _named.firstMatch(text) : null;
      if (named != null) {
        text = named[1]!;
        alias = named[2];
      }
      text = text.replaceAll(r'\n', '\n');
    }

    final node = _Node(
      text,
      depth: depth,
      side: side,
      boxless: boxless,
      color: color,
      alias: alias,
      stereotypes: [
        for (final m in _stereotype.allMatches(stereotypes)) m[1]!.trim()
      ],
    );
    _open.removeWhere((n) => n.depth >= depth);
    // Unlike PlantUML, a tree without a root or with a gap is accepted.
    final parent =
        _open.lastOrNull ?? (_wbs && _roots.isNotEmpty ? _roots.first : null);
    (parent?.children ?? _roots).add(node);
    _open.add(node);
    return node;
  }

  int _indented(int indent) {
    while (_indents.isNotEmpty && _indents.last.$1 >= indent) {
      _indents.removeLast();
    }
    final depth = _indents.isEmpty ? 1 : _indents.last.$2 + 1;
    _indents.add((indent, depth));
    return depth;
  }

  /// Text up to a line that ends with `;`, and the stereotypes after it.
  (String, String) _readBlock(String first) {
    final start = pos;
    final out = <String>[];
    var code = 0;
    for (var line = first;;) {
      for (final m in _code.allMatches(line)) {
        code += m[1]!.isEmpty ? 1 : -1;
      }
      final end = _end.firstMatch(line);
      if (end != null && (code <= 0 || line.trim() == ';')) {
        out.add(end[1]!);
        return (out.join('\n'), end[2]!);
      }
      out.add(line);
      if (++pos >= lines.length) break;
      line = lines[pos].text;
    }
    // The `;` is missing.
    pos = start;
    return (first, '');
  }

  void _applySkinparams() {
    skinparams.forEach((name, value) {
      if (name.startsWith('default')) {
        style.addDefault(const [], name.substring(7), value);
      } else if (name == 'shadowing') {
        style.addDefault(const ['node'], name, value);
      } else if (name.startsWith('node')) {
        style.addDefault(const ['node'], name.substring(4), value);
      } else if (name == 'arrowcolor' || name == 'arrowthickness') {
        style.addDefault(const ['arrow'], 'line${name.substring(5)}', value);
      }
    });
  }
}
