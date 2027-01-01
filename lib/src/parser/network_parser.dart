import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import 'description_parser.dart' show elementKinds;
import 'line_body.dart';

class _Server {
  final String name;
  String? description;
  ElementKind shape = ElementKind.rectangle;
  Color? color;

  _Server(this.name);
}

class _Network {
  final String name;
  final bool visible;
  String? address;
  String? description;
  Color? color;
  var fullWidth = false;

  /// Addresses by server.
  final nodes = <String, String?>{};

  _Network(this.name, {this.visible = true});
}

class _Group {
  String? description;
  Color? color;
  final members = <String>[];
}

/// What a `{` was opened by.
enum _Scope { root, network, group }

/// Bodies of `@startnwdiag`.
class NetworkParser extends LineBodyParser {
  static final _open = RegExp(r'^(nwdiag|network|group)(?:\s+("[^"]*"|\S+))?$');
  static final _assignment = RegExp(r'^(\w+)\s*=\s*(.*)$', dotAll: true);
  static const _word = r'(?:"[^"]+"|[^\s"\[\]=;,{}]+)';
  static final _peers = RegExp('^$_word(?:\\s+--\\s+$_word)+\$');
  static final _peers2 = RegExp('^$_word(?:\\s*--\\s*$_word)+\$');
  static final _node = RegExp('^($_word)\\s*(?:\\[(.*)\\])?\$', dotAll: true);
  static final _attribute =
      RegExp(r'\s*(\w+)\s*(?:=\s*("[^"]*"|[^,\]]*))?\s*(?:,|$)');

  final _servers = <String, _Server>{};
  final _networks = <_Network>[];
  final _groups = <_Group>[];
  final _links = <NetworkPeer>[];
  final _scopes = <_Scope>[];

  NetworkDiagram parse(List<SourceLine> source) {
    lines = source;
    var text = '';
    var comment = false;
    for (pos = 0; pos < lines.length; pos++) {
      final line = lines[pos].text;
      final s = line.trim();
      if (text.isEmpty && !comment) {
        if (skipTrivia(s)) continue;
        if (!_scopes.any((s) => s != _Scope.root) &&
            !RegExp(r'^\w+\s*(=|\[|--|;|$)').hasMatch(s) &&
            parseCommon(s)) {
          continue;
        }
        // Blocks whose keyword stands alone.
        if (_scopes.every((s) => s == _Scope.root) &&
            RegExp(r'^(title|legend|header|footer|caption)$',
                    caseSensitive: false)
                .hasMatch(s) &&
            parseCommon(s)) {
          continue;
        }
      }
      if (text.isEmpty && (s.startsWith('#') || s.startsWith('!'))) continue;
      var quoted = false;
      for (var i = 0; i < line.length; i++) {
        final c = line[i];
        final two = i + 1 < line.length ? line.substring(i, i + 2) : c;
        if (comment) {
          if (two == '*/') {
            comment = false;
            i++;
          }
          continue;
        }
        if (c == '"') quoted = !quoted;
        if (!quoted) {
          if (two == '//') break;
          if (two == '/*') {
            comment = true;
            i++;
            continue;
          }
          final inList = text.contains('[') && !text.trimRight().endsWith(']');
          if (!inList && (c == ';' || c == '{' || c == '}')) {
            _statement(text.trim());
            text = '';
            if (c == '}' && _scopes.isNotEmpty) _scopes.removeLast();
            continue;
          }
        }
        text += c;
      }
      // An attribute list may go on in the next line.
      final open = text.contains('[') && !text.trimRight().endsWith(']');
      if (open && pos + 1 < lines.length) {
        text += ' ';
        continue;
      }
      _statement(text.trim());
      text = '';
    }
    pos = lines.length - 1;
    return _build();
  }

  NetworkDiagram _build() {
    final shadow = skinparams['shadowing'];
    if (shadow != null && style.value('root', '', 'Shadowing') == null) {
      style.addBlock('root {\nShadowing $shadow\n}');
    }
    final fontColor = skinparams['defaultfontcolor'];
    if (fontColor != null && style.value('root', '', 'FontColor') == null) {
      style.addBlock('root {\nFontColor $fontColor\n}');
    }
    // Servers that are only in groups belong to the first network.
    for (final group in _groups) {
      for (final name in group.members) {
        if (_networkOf(name) == null) _addLoose(name);
      }
    }
    final order = [
      for (final name in _servers.keys)
        if (_networkOf(name) != null) name
    ];
    return NetworkDiagram(
      networks: [
        for (final n in _networks)
          NetworkSegment(
            name: n.name,
            address: n.address,
            description: n.description,
            color: n.color,
            fullWidth: n.fullWidth,
            visible: n.visible,
            nodes: [
              for (final MapEntry(:key, :value) in n.nodes.entries)
                NetworkNode(name: key, address: value)
            ],
          )
      ],
      servers: [
        for (final name in order)
          if (_servers[name] case final s?)
            NetworkServer(
              name: name,
              description: s.description,
              shape: s.shape,
              color: s.color,
            )
      ],
      groups: [
        for (final g in _groups)
          if (g.members.isNotEmpty)
            NetworkGroup(
              description: g.description,
              color: g.color,
              members: g.members,
            )
      ],
      peers: _links,
      style: style.isEmpty ? null : style,
      decorations: buildDecorations(),
    );
  }

  _Network? _networkOf(String name) =>
      _networks.where((n) => n.nodes.containsKey(name)).firstOrNull;

  _Server _server(String name) =>
      _servers.putIfAbsent(name, () => _Server(name));

  /// Puts a server that is in no network next to those of the first one.
  void _addLoose(String name) {
    if (_networks.isEmpty) _networks.add(_Network('', visible: false));
    _networks.first.nodes[name] = null;
  }

  void _statement(String s) {
    if (s.isEmpty) return;
    final inNetwork = _scopes.contains(_Scope.network);
    final inGroup = _scopes.lastOrNull == _Scope.group;

    var m = _open.firstMatch(s);
    if (m != null) {
      final name = _unquote(m[2] ?? '');
      switch (m[1]) {
        case 'network':
          // A missing "}" of the network before.
          _scopes.removeWhere((s) => s != _Scope.root);
          _networks.add(_Network(name));
          _scopes.add(_Scope.network);
        case 'group':
          _groups.add(_Group());
          _scopes.add(_Scope.group);
        default:
          _scopes.add(_Scope.root);
      }
      return;
    }

    m = _assignment.firstMatch(s);
    if (m != null) {
      final value = _unquote(m[2]!.trim());
      final key = m[1]!.toLowerCase();
      if (inGroup) {
        switch (key) {
          case 'color':
            _groups.last.color = _color(value);
          case 'description' || 'label':
            _groups.last.description = value;
        }
      } else if (inNetwork) {
        final network = _networks.last;
        switch (key) {
          case 'address':
            network.address = value;
          case 'color':
            network.color = _color(value);
          case 'description' || 'label':
            network.description = value;
          case 'width':
            network.fullWidth = value.toLowerCase() == 'full';
        }
      }
      return;
    }

    if (_peers.hasMatch(s) || s.contains('--') && _peers2.hasMatch(s)) {
      final names = [
        for (final name in s.split('--')) _unquote(name.trim()),
      ];
      for (var i = 1; i < names.length; i++) {
        _connect(names[i - 1], names[i]);
      }
      return;
    }

    m = _node.firstMatch(s);
    if (m == null) {
      throw error('Expected a network, a group or a server: "$s"');
    }
    final name = _unquote(m[1]!);
    final server = _server(name);
    final address = _attributes(server, m[2] ?? '');
    if (inGroup && !_groups.any((g) => g.members.contains(name))) {
      _groups.last.members.add(name);
    }
    if (inNetwork) {
      final nodes = _networks.last.nodes;
      nodes[name] = address ?? nodes[name];
      return;
    }
    if (_networkOf(name) == null && !inGroup) _addLoose(name);
    if (address == null) return;
    final free = _networks
        .where((n) => n.nodes.containsKey(name) && n.nodes[name] == null);
    if (free.isNotEmpty) free.first.nodes[name] = address;
  }

  /// `a -- b`: a new server goes in a row of its own below.
  void _connect(String from, String to) {
    _server(from);
    if (_networkOf(from) == null) _addLoose(from);
    final last = _networks.last;
    if (last.visible || identical(last, _networkOf(from))) {
      _networks.add(_Network('', visible: false));
    }
    for (final name in [from, to]) {
      _server(name);
      _networks.last.nodes.putIfAbsent(name, () => null);
    }
    _links.add(NetworkPeer(from, to, _networks.length - 1));
  }

  /// Applies `key = value, ...` and returns the address.
  String? _attributes(_Server server, String list) {
    String? address;
    for (final m in _attribute.allMatches(list)) {
      final value = _unquote((m[2] ?? '').trim());
      switch (m[1]!.toLowerCase()) {
        case 'address':
          address = value;
        case 'description' || 'label':
          server.description = value;
        case 'color':
          server.color = _color(value);
        case 'shape':
          server.shape =
              elementKinds[value.toLowerCase()] ?? ElementKind.rectangle;
      }
    }
    return address;
  }

  static Color? _color(String value) =>
      text_colors.tryParseColor(value.split(';').first.trim());

  static String _unquote(String s) =>
      s.length > 1 && s.startsWith('"') && s.endsWith('"')
          ? s.substring(1, s.length - 1)
          : s;
}
