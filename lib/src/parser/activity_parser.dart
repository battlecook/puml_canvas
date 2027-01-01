import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import 'line_body.dart';

RegExp _re(String pattern) => RegExp('^$pattern', caseSensitive: false);

final _actionRe = RegExp(r'^(?:#([^:;\s]+))?:(?!:)');
final _notedRe =
    _re(r'(?:floating\s+)?note\b\s*(left|right)?\s*(#\w+)?\s*(?::\s*(.*))?$');
final _swimlaneRe = RegExp(r'^\|(?:(#[^|]+)\|)?([^|]+)\|(?:\s*(\S.*))?$');
final _containerRe =
    _re(r'(partition|group|package|rectangle|card)\b\s*(#\S+)?\s*(.*?)'
        r'(?:\s+(#\S+))?\s*\{$');
final _groupRe = _re(r'group\b\s*(#\S+)?\s*(.*)$');
final _loopStartRe = _re(r'repeat\b(?!\s*while)\s*(.*)$');
final _repeatWhileRe = _re(r'repeat\s*while\b\s*');
final _backwardRe = _re(r'backward\s*(?=:)');
final _elseifRe = _re(r'(?:\((.*?)\)\s*)?else\s*if\b\s*(?=\()');

/// True when a `@startuml` body reads as an activity diagram. Lines inside
/// notes, legends and styles do not count.
bool looksLikeActivity(Iterable<String> body) {
  var found = false;
  RegExp? skipUntil;
  var first = true;
  for (final raw in body) {
    final s = raw.trim();
    if (skipUntil != null) {
      if (skipUntil.hasMatch(s)) skipUntil = null;
      continue;
    }
    if (s.isEmpty || s.startsWith("'")) continue;
    final lower = s.toLowerCase();
    if (lower.startsWith('<style>') && !lower.contains('</style>')) {
      skipUntil = _re('</style>');
      continue;
    }
    final block =
        _re(r'(title|header|footer|caption|legend|note)\b[^:]*$').firstMatch(s);
    if (block != null) {
      final word = block[1]!.toLowerCase();
      // `title Foo` is a one-liner; a bare keyword opens a block.
      if (word == 'legend' || word == 'note' || lower == word) {
        skipUntil = _re('end\\s*$word');
      }
      continue;
    }
    if (_re(r'(title|header|footer|caption|skinparam|!)').hasMatch(s)) {
      continue;
    }
    // Declarations that belong to sequence and timing diagrams.
    if (_re(r'(participant|actor|boundary|control|entity|collections|queue|'
            r'database)\s+["\w]|(robust|concise|clock|binary|analog)\s+["\w]|'
            r'@\S')
        .hasMatch(s)) {
      return false;
    }
    if (_actionRe.hasMatch(s) && RegExp(r';\s*(<<.*>>)?$').hasMatch(s) ||
        first && RegExp(r'^(-|\*+)\s+\S').hasMatch(s) ||
        _re(r'(start|stop|fork|split)$').hasMatch(s) ||
        _re(r'(if|while|switch)\s*\(').hasMatch(s) ||
        _re(r'repeat(\s*$|\s*:|\s*while\b)').hasMatch(s) ||
        _re(r'partition\s').hasMatch(s) ||
        _swimlaneRe.hasMatch(s)) {
      found = true;
    }
    first = false;
  }
  return found;
}

/// Parses the body of an activity diagram (the "new" syntax).
class ActivityParser extends LineBodyParser {
  final _swimlanes = <String, Swimlane>{};
  var _verticalIf = false;

  ActivityDiagram parse(String body, int firstLine) {
    var n = firstLine;
    lines = [
      for (final text in body.split('\n')) (text: text, line: n++, column: 1),
    ];
    final nodes = _block(null);
    if (pos < lines.length) throw _unexpected();
    return ActivityDiagram(
      nodes: List.unmodifiable(nodes),
      swimlanes: _swimlanes.values.toList(),
      verticalIf: _verticalIf,
      style: style.isEmpty ? null : style,
      skinparams: skinparams,
      decorations: buildDecorations(),
    );
  }

  String get _line => lines[pos].text.trim();

  Exception _unexpected() => error('Unexpected "$_line" in activity diagram');

  /// Parses statements until a line matches [end], which is left for the
  /// caller, or the source runs out.
  List<ActivityNode> _block(RegExp? end) {
    final nodes = <ActivityNode>[];
    while (pos < lines.length) {
      final s = _line;
      if (skipTrivia(s)) {
        pos++;
        continue;
      }
      if (end != null && end.hasMatch(s)) return nodes;
      final pragma = _re(r'!pragma\s+useVerticalIf\s*(\w*)').firstMatch(s);
      if (pragma != null) {
        final value = pragma[1]!.toLowerCase();
        _verticalIf = value != 'off' && value != 'false';
      }
      if (!parseCommon(s) && !_statement(s, nodes)) throw _unexpected();
      pos++;
    }
    if (end != null) {
      pos = lines.length - 1;
      throw error('Unterminated activity block');
    }
    return nodes;
  }

  /// Parses the statement starting on the current line and leaves the cursor
  /// on its last line.
  bool _statement(String s, List<ActivityNode> nodes) {
    final word = s.toLowerCase();
    final simple = switch (word) {
      'start' => const StartNode(),
      'stop' => const StopNode(),
      'end' => const EndNode(),
      'detach' => const Detach(),
      'kill' => const Kill(),
      'break' => const Break(),
      _ => null,
    };
    if (simple != null) {
      nodes.add(simple);
      return true;
    }
    if (_actionRe.hasMatch(s)) {
      final connector = RegExp(r'^(#\S+):\s*\((.{1,2})\)$').firstMatch(s);
      nodes.add(connector == null
          ? _action()
          : Connector(label: connector[2]!, color: _color(connector[1])));
      return true;
    }
    final connector = RegExp(r'^\((.{1,2})\)$').firstMatch(s);
    if (connector != null) {
      nodes.add(Connector(label: connector[1]!));
      return true;
    }
    final arrow = _arrow(s);
    if (arrow != null) {
      nodes.add(arrow);
      return true;
    }
    if (_re(r'if\s*\(').hasMatch(s)) {
      nodes.add(_if(s));
      return true;
    }
    if (_re(r'switch\s*\(').hasMatch(s)) {
      nodes.add(_switch(s));
      return true;
    }
    if (_re(r'while\s*\(').hasMatch(s)) {
      nodes.add(_while(s));
      return true;
    }
    final loop = _loopStartRe.firstMatch(s);
    if (loop != null) {
      nodes.add(_repeat(loop[1]!));
      return true;
    }
    if (word == 'fork' || word == 'split') {
      nodes.add(_parallel(word));
      return true;
    }
    final container = _containerRe.firstMatch(s);
    if (container != null) {
      pos++;
      final body = _block(RegExp(r'^\}$'));
      nodes.add(Partition(
        name: _unquote(container[3]!),
        kind: PartitionKind.values.byName(container[1]!.toLowerCase()),
        color: _color(container[2] ?? container[4]),
        body: body,
      ));
      return true;
    }
    final group = _groupRe.firstMatch(s);
    if (group != null) {
      pos++;
      final body = _block(_re(r'end\s*group$'));
      nodes.add(Partition(
        name: _unquote(group[2]!),
        kind: PartitionKind.group,
        color: _color(group[1]),
        body: body,
      ));
      return true;
    }
    final lane = _swimlaneRe.firstMatch(s);
    if (lane != null) {
      final id = lane[2]!.trim();
      final known = _swimlanes[id];
      _swimlanes[id] = Swimlane(
        id: id,
        label: lane[3]?.trim() ?? known?.label ?? id,
        color: _color(lane[1]) ?? known?.color,
      );
      nodes.add(SwimlaneChange(id));
      return true;
    }
    if (_notedRe.hasMatch(s)) {
      _note(s, nodes);
      return true;
    }
    final link = _re(r'link\s+(#\S+)$').firstMatch(s);
    if (link != null) {
      nodes.add(ActivityArrow(color: _color(link[1])));
      return true;
    }
    final jump = _re(r'(label|goto)\s+(\S+)$').firstMatch(s);
    if (jump != null) {
      nodes.add(jump[1]!.toLowerCase() == 'label'
          ? ActivityLabel(jump[2]!)
          : ActivityGoto(jump[2]!));
      return true;
    }
    final stereotype = RegExp(r'^<<\s*(.+?)\s*>>$').firstMatch(s);
    if (stereotype != null) {
      if (nodes.isNotEmpty && nodes.last is Action) {
        nodes.last = _withStereotype(nodes.last as Action, stereotype[1]!);
      }
      return true;
    }
    final bullet = RegExp(r'^(-|\*+)\s*(\S.*)$').firstMatch(s);
    if (bullet != null) {
      final depth = bullet[1]!.length;
      nodes.add(Action(
          text:
              depth > 1 ? '${'  ' * (depth - 2)}• ${bullet[2]!}' : bullet[2]!));
      return true;
    }
    return false;
  }

  // --- Actions and notes ---------------------------------------------------

  /// `:text;`, possibly over several lines, with an optional colour prefix
  /// and a trailing stereotype.
  Action _action([String? firstLine]) {
    final start = pos;
    final first = firstLine ?? _line;
    final color = _color(_actionRe.firstMatch(first)?[1]);
    final text = <String>[first.replaceFirst(_actionRe, '')];
    final end = RegExp(r';\s*(?:<<\s*(.+?)\s*>>)?$');
    RegExpMatch? m;
    while ((m = end.firstMatch(text.last)) == null) {
      if (++pos >= lines.length) {
        pos = start;
        throw error('Unterminated action, expected ";"');
      }
      text.add(lines[pos].text.trim());
    }
    text.last = text.last.substring(0, m!.start).trimRight();
    final action = Action(
      text: _expandTabs(text.join('\n').replaceAll(r'\t', '\t')),
      color: color,
    );
    return m[1] == null ? action : _withStereotype(action, m[1]!);
  }

  Action _withStereotype(Action a, String stereotype) {
    final color = stereotype.startsWith('#') ? _color(stereotype) : null;
    return a.copyWith(
      color: color,
      stereotype: color == null
          ? stereotype.toLowerCase() == 'icon'
              ? 'icon'
              : stereotype
          : null,
    );
  }

  void _note(String s, List<ActivityNode> nodes) {
    final m = _notedRe.firstMatch(s)!;
    final text =
        m[3] ?? readBlock(_re(r'end\s*note$')).map((l) => l.trim()).join('\n');
    final note = ActivityNoteAttachment(
      position: m[1]?.toLowerCase() == 'right'
          ? NotePosition.rightOf
          : NotePosition.leftOf,
      text: text.replaceAll(r'\n', '\n'),
      floating: _re('floating').hasMatch(s),
      color: _color(m[2]),
    );
    if (nodes.isNotEmpty && nodes.last is Action) {
      final action = nodes.last as Action;
      if (action.note == null) {
        nodes.last = action.copyWith(note: note);
        return;
      }
    }
    if (nodes.isNotEmpty && nodes.last is Partition) {
      // A note after a container belongs to its last action, or else is drawn
      // next to its content.
      final p = nodes.last as Partition;
      if (p.body.lastOrNull case Action(note: null) && final last) {
        nodes.last = Partition(
          name: p.name,
          kind: p.kind,
          color: p.color,
          body: [
            ...p.body.take(p.body.length - 1),
            last.copyWith(note: note),
          ],
        );
        return;
      }
      nodes.last = Partition(
        name: p.name,
        kind: p.kind,
        color: p.color,
        body: [StandaloneNote(note), ...p.body],
      );
      return;
    }
    nodes.add(StandaloneNote(note));
  }

  // --- Arrows --------------------------------------------------------------

  static final _arrowRe =
      RegExp(r'^-+(?:\[(.*?)\]-*)?>\s*(.*?)\s*;?$', dotAll: true);

  ActivityArrow? _arrow(String s) {
    if (!RegExp(r'^-+(\[.*?\]-*)?>').hasMatch(s)) return null;
    // A label may run over several lines, up to its `;`.
    if (!s.endsWith(';')) {
      final rest = <String>[];
      for (var i = pos + 1; i < lines.length && i <= pos + 10; i++) {
        final next = lines[i].text.trim();
        // Anything that is a statement itself means the `;` was omitted.
        if (next.isEmpty ||
            RegExp(r'^[:#|(}-]|^\w+\s*[({]').hasMatch(next) ||
            _re(r'(end|stop|detach|kill|else|note|fork|split|repeat)')
                .hasMatch(next)) {
          break;
        }
        rest.add(next);
        if (next.endsWith(';')) {
          pos = i;
          s = [s, ...rest].join('\n');
          break;
        }
      }
    }
    final m = _arrowRe.firstMatch(s)!;
    Color? color;
    final flags = <String>{};
    for (final word in (m[1] ?? '').toLowerCase().split(RegExp(r'[,;\s]+'))) {
      if (const {'dashed', 'dotted', 'bold', 'hidden', 'plain'}
          .contains(word)) {
        flags.add(word);
      } else {
        color ??= _color(word);
      }
    }
    return ActivityArrow(
      label: m[2]!.isEmpty ? null : m[2],
      color: color,
      dashed: flags.contains('dashed'),
      dotted: flags.contains('dotted'),
      bold: flags.contains('bold'),
      hidden: flags.contains('hidden'),
    );
  }

  // --- Blocks --------------------------------------------------------------

  /// Reads `(…)` starting at or after [from], honouring nested parentheses.
  (String, int) _paren(String s, int from) {
    final open = s.indexOf('(', from);
    if (open < 0) throw error('Expected "(…)" in "$s"');
    var depth = 0;
    for (var i = open; i < s.length; i++) {
      if (s[i] == '(') depth++;
      if (s[i] == ')' && --depth == 0) {
        return (s.substring(open + 1, i).trim(), i + 1);
      }
    }
    throw error('Missing ")" in "$s"');
  }

  /// Reads `keyword (label)` pairs from [s], e.g. `is (yes) not (no)`.
  Map<String, String> _labels(String s, int from) {
    final out = <String, String>{};
    final word = RegExp(r'\s*(is|equals?|then|not)\b\s*', caseSensitive: false);
    while (true) {
      final m = word.matchAsPrefix(s, from);
      if (m == null) break;
      from = m.end;
      var label = '';
      if (from < s.length && s[from] == '(') (label, from) = _paren(s, from);
      out[m[1]!.toLowerCase()] = label;
    }
    final tail = RegExp(r'^\s*->\s*(.+?);?$').firstMatch(s.substring(from));
    if (tail != null) out['not'] = tail[1]!;
    return out;
  }

  static String? _nonEmpty(String? s) => s == null || s.isEmpty ? null : s;

  static String? _positive(Map<String, String> labels) =>
      _nonEmpty(labels['then']) ??
      _nonEmpty(labels['is']) ??
      _nonEmpty(labels['equals'] ?? labels['equal']);

  IfBlock _if(String s) {
    final branches = <IfBranch>[];
    final end = _re(r'end\s*if$');
    final divider = RegExp('${end.pattern}|^else\\b|${_elseifRe.pattern}',
        caseSensitive: false);
    String? entry;
    while (true) {
      final (condition, after) =
          _paren(s, entry == null ? 0 : _elseifRe.firstMatch(s)!.end);
      final labels = _labels(s, after);
      pos++;
      final body = _block(divider);
      branches.add(IfBranch(
        condition: condition,
        thenLabel: _positive(labels),
        entryLabel: _nonEmpty(entry),
        body: body,
      ));
      s = _line;
      final next = _elseifRe.firstMatch(s);
      if (next == null) break;
      entry = next[1] ?? '';
    }
    String? elseLabel;
    var elseBody = const <ActivityNode>[];
    if (!end.hasMatch(s)) {
      if (s.contains('(')) elseLabel = _nonEmpty(_paren(s, 0).$1);
      pos++;
      elseBody = _block(end);
    }
    return IfBlock(
        branches: branches, elseLabel: elseLabel, elseBody: elseBody);
  }

  SwitchBlock _switch(String s) {
    final condition = _paren(s, 0).$1;
    final cases = <SwitchCase>[];
    final end = _re(r'end\s*switch$');
    final divider = RegExp('^case\\s*\\(|${end.pattern}', caseSensitive: false);
    pos++;
    _block(divider);
    while (!end.hasMatch(_line)) {
      final label = _paren(_line, 0).$1;
      pos++;
      cases.add(SwitchCase(label: label, body: _block(divider)));
    }
    return SwitchBlock(condition: condition, cases: cases);
  }

  /// Parses a loop body up to [end], pulling out its `backward` action.
  (List<ActivityNode>, Action?) _loopBody(RegExp end) {
    final divider =
        RegExp('${end.pattern}|${_backwardRe.pattern}', caseSensitive: false);
    pos++;
    final body = _block(divider);
    final backward = <ActivityNode>[];
    if (_backwardRe.hasMatch(_line)) {
      backward.add(_action(_line.replaceFirst(_backwardRe, '')));
      pos++;
      for (; !end.hasMatch(_line); pos++) {
        final s = _line;
        if (!skipTrivia(s) && !_statement(s, backward)) throw _unexpected();
        if (pos + 1 >= lines.length) throw error('Unterminated loop');
      }
    }
    return (body, backward.whereType<Action>().firstOrNull);
  }

  WhileBlock _while(String s) {
    final (condition, after) = _paren(s, 0);
    final labels = _labels(s, after);
    final (body, backward) = _loopBody(_re(r'end\s*while\b'));
    final end = _line;
    return WhileBlock(
      condition: condition,
      isLabel: _positive(labels),
      endLabel: end.contains('(') ? _nonEmpty(_paren(end, 0).$1) : null,
      body: body,
      backward: backward,
    );
  }

  RepeatBlock _repeat(String startAction) {
    final first = _actionRe.hasMatch(startAction) ? _action(startAction) : null;
    final (body, backward) = _loopBody(_repeatWhileRe);
    final s = _line;
    var condition = '';
    var labels = const <String, String>{};
    if (s.contains('(')) {
      final (c, after) = _paren(s, 0);
      condition = c;
      labels = _labels(s, after);
    }
    return RepeatBlock(
      first: first,
      body: body,
      whileCondition: _nonEmpty(condition),
      isLabel: _positive(labels),
      notLabel: _nonEmpty(labels['not']),
      backward: backward,
    );
  }

  ActivityNode _parallel(String word) {
    final end = _re('end\\s*(?:$word|merge)\\b');
    final divider =
        RegExp('^$word\\s*again\$|${end.pattern}', caseSensitive: false);
    final branches = <List<ActivityNode>>[];
    do {
      pos++;
      branches.add(_block(divider));
    } while (!end.hasMatch(_line));
    if (word == 'split') return SplitBlock(branches: branches);
    return ForkBlock(
      branches: branches,
      merge: _re(r'end\s*merge').hasMatch(_line),
      joinLabel: RegExp(r'\{.*\}').firstMatch(_line)?[0],
    );
  }

  // --- Helpers -------------------------------------------------------------

  /// Reads a spec such as `#pink`, `red/white` or `blue;line:red`.
  Color? _color(String? spec) {
    if (spec == null) return null;
    final first = spec.replaceFirst('#', '').split(';').first;
    return text_colors.tryParseColor(first);
  }

  /// Tabs reach to the next multiple of eight characters.
  static String _expandTabs(String s) => s.contains('\t')
      ? s.split('\n').map((line) {
          final out = StringBuffer();
          for (final char in line.split('')) {
            out.write(char == '\t' ? ' ' * (8 - out.length % 8) : char);
          }
          return '$out';
        }).join('\n')
      : s;

  static String _unquote(String s) =>
      s.length > 1 && s.startsWith('"') && s.endsWith('"')
          ? s.substring(1, s.length - 1)
          : s;
}
