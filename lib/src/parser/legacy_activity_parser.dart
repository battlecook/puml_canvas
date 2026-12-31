import '../ast/diagram.dart';
import 'description_parser.dart';
import 'line_body.dart';

RegExp _re(String pattern) =>
    RegExp('^$pattern', caseSensitive: false, unicode: true, dotAll: true);

const _node = r'\(\*(?:top)?\)|"[^"]*"|={2,}[^=]+={2,}|[\p{L}\p{N}_.$]+';
final _arrowRe = _re('($_node)?\\s*(?:<<(.*?)>>)?\\s*'
    r'([-.=]+)(\[[^\]]*\])?(left|right|up|down|[lrud])?(\[[^\]]*\])?([-.=]*)>'
    r'\s*(?:\[(.*?)\])?\s*(.*)$');
final _targetRe = _re('($_node)\\s*(?:as\\s+([\\p{L}\\p{N}_.]+))?\\s*'
    r'(?:<<(.*?)>>)?\s*(#\S+)?\s*$');
final _chainRe = _re('((?:$_node)\\s*(?:as\\s+[\\p{L}\\p{N}_.]+)?)\\s*'
    r'([-.=]+(?:\[[^\]]*\])?(?:left|right|up|down|[lrud])?[-.=]*>.*)$');
final _ifRe = _re(r'if\s+"?(.*?)"?\s*(?:then)?\s*$');

/// True when a body uses the first activity syntax: `(*) --> "Action"`.
bool looksLikeLegacyActivity(Iterable<String> body) => body.any((l) =>
    RegExp(r'^\s*\(\*(top)?\)\s*[-.=<]|>\s*(\[.*\])?\s*\(\*\)\s*$')
        .hasMatch(l));

/// Parses the first activity diagram syntax into a [DescriptionDiagram].
class LegacyActivityParser extends LineBodyParser {
  final _nodes = <String, DescriptionElement>{};
  final _order = <List<String>>[[]];
  final _partitions = <DescriptionElement>[];
  final _partitionNames = <String>[];
  final _links = <DescriptionLink>[];
  final _branches = <String>[];
  String? _current;
  var _leftToRight = false;

  DescriptionDiagram parse(String body, int firstLine) {
    var n = firstLine;
    lines = _joinQuotes([
      for (final text in body.split('\n'))
        (text: text.replaceAll('\r', ''), line: n++, column: 1)
    ]);
    for (pos = 0; pos < lines.length; pos++) {
      final s = lines[pos].text.trim();
      if (skipTrivia(s) || parseCommon(s)) continue;
      if (!_statement(s)) throw error('Cannot read "$s"');
    }
    while (_order.length > 1) {
      _closePartition();
    }
    return DescriptionDiagram(
      elements: [
        ..._partitions,
        for (final id in _order.first) _nodes[id]!,
      ],
      links: _links,
      leftToRight: _leftToRight,
      style: style,
      skinparams: skinparams,
      decorations: buildDecorations(),
    );
  }

  /// Quoted text may run over several lines.
  static List<SourceLine> _joinQuotes(List<SourceLine> source) {
    final result = <SourceLine>[];
    for (var i = 0; i < source.length; i++) {
      var text = source[i].text;
      final first = source[i];
      if (!text.trimLeft().startsWith("'")) {
        while ('"'.allMatches(text).length.isOdd && i + 1 < source.length) {
          text = '$text\n${source[++i].text}';
        }
      }
      result.add((text: text, line: first.line, column: first.column));
    }
    return result;
  }

  bool _statement(String s) {
    if (s == '}') {
      if (_order.length == 1) throw error('Unexpected "}"');
      _closePartition();
      return true;
    }
    final partition = _re(r'partition\s+(.*?)\s*(#\S+)?\s*\{$').firstMatch(s);
    if (partition != null) {
      _partitionNames.add(partition[1]!.replaceAll('"', ''));
      _order.add([]);
      return true;
    }
    if (_re(r'(left to right|top to bottom)\s+direction$').hasMatch(s)) {
      _leftToRight = s.toLowerCase().startsWith('left');
      return true;
    }
    if (_re(r'(scale|hide|!)').hasMatch(s)) return true;
    if (_re(r'end\s?if$').hasMatch(s)) {
      if (_branches.isEmpty) throw error('"endif" without "if"');
      _branches.removeLast();
      return true;
    }
    if (_re(r'else$').hasMatch(s)) {
      if (_branches.isEmpty) throw error('"else" without "if"');
      _current = _branches.last;
      return true;
    }
    final note =
        _re(r'note\s+(left|right|top|bottom)\s*(?::\s*(.*))?$').firstMatch(s);
    if (note != null) {
      final target = _current;
      if (target == null) throw error('No activity to attach the note to');
      final id = 'note#${_nodes.length}';
      _put(DescriptionElement(
        id: id,
        label: (note[2] ??
                readBlock(_re(r'end\s*note$')).map((l) => l.trim()).join('\n'))
            .replaceAll(r'\n', '\n'),
        kind: ElementKind.note,
        attachedTo: target,
        side: switch (note[1]!.toLowerCase()) {
          'left' => LinkDirection.left,
          'top' => LinkDirection.up,
          'bottom' => LinkDirection.down,
          _ => LinkDirection.right,
        },
      ));
      return true;
    }
    final condition = _ifRe.firstMatch(s);
    if (condition != null) {
      _openIf(condition[1]!, null);
      return true;
    }
    final arrow = _arrowRe.firstMatch(s);
    if (arrow != null) {
      if (arrow[1] != null) _current = _nodeFor(arrow[1]!, source: true);
      _arrow(arrow);
      return true;
    }
    final target = _targetRe.firstMatch(s);
    if (target == null) return false;
    _current =
        _nodeFor(target[1]!, source: true, alias: target[2], color: target[4]);
    return true;
  }

  void _closePartition() {
    final ids = _order.removeLast();
    final name = _partitionNames.removeLast();
    _partitions.add(DescriptionElement(
      id: 'partition $name',
      label: name,
      kind: ElementKind.frame,
      children: [for (final id in ids) _nodes[id]!],
    ));
  }

  void _put(DescriptionElement e) {
    if (!_nodes.containsKey(e.id)) _order.last.add(e.id);
    _nodes[e.id] = e;
  }

  String _nodeFor(String reference,
      {required bool source, String? alias, String? color}) {
    if (reference.startsWith('(*')) {
      final id = source ? 'start' : 'end';
      _put(DescriptionElement(
          id: id,
          label: '',
          kind: source ? ElementKind.start : ElementKind.end));
      return id;
    }
    final bar = _re(r'={2,}\s*(.*?)\s*={2,}$').firstMatch(reference);
    if (bar != null) {
      final id = '== ${bar[1]}';
      _put(DescriptionElement(id: id, label: '', kind: ElementKind.syncBar));
      return id;
    }
    final text = reference.replaceAll('"', '').trim();
    final id = alias ?? text;
    if (!_nodes.containsKey(id)) {
      _put(DescriptionElement(
        id: id,
        label: text.replaceAll(r'\n', '\n'),
        kind: ElementKind.activity,
        style: color == null ? const ElementStyle() : parseElementStyle(color),
      ));
    }
    return id;
  }

  void _arrow(RegExpMatch m) {
    final from = _current;
    if (from == null) throw error('Arrow without a source');
    final body = m[3]! + m[7]!;
    final style = LinkStyle.parse(m[4], m[6]);
    DescriptionLink link(String to) => DescriptionLink(
          from: from,
          to: to,
          toEnd: LinkEnd.arrow,
          line: style.line ?? lineOf(body),
          thickness: style.thickness,
          color: style.color,
          hidden: style.hidden,
          label: m[8]?.replaceAll(r'\n', '\n'),
          direction: linkDirection(m[5], body.length),
          length: body.length < 3 ? 1 : body.length - 1,
        );
    final rest = m[9]!.trim();
    final condition = _ifRe.firstMatch(rest);
    if (condition != null) {
      _openIf(condition[1]!, link);
      return;
    }
    // `--> "A" -right-> "B"` continues from the target.
    final chain = _chainRe.firstMatch(rest);
    final target = _targetRe.firstMatch(chain?[1] ?? rest);
    if (target == null) throw error('Cannot read the arrow target "$rest"');
    final to =
        _nodeFor(target[1]!, source: false, alias: target[2], color: target[4]);
    _links.add(link(to));
    _current = to;
    if (chain != null) _arrow(_arrowRe.firstMatch(chain[2]!)!);
  }

  void _openIf(String condition, DescriptionLink Function(String)? link) {
    final id = 'if#${_nodes.length}';
    _put(DescriptionElement(
        id: id,
        label: condition.replaceAll(r'\n', '\n'),
        kind: ElementKind.branch));
    if (link != null) {
      _links.add(link(id));
    } else if (_current != null) {
      _links
          .add(DescriptionLink(from: _current!, to: id, toEnd: LinkEnd.arrow));
    }
    _branches.add(id);
    _current = id;
  }
}
