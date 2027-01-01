import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import 'line_body.dart';

const _participantKinds = <String, ParticipantKind>{
  'participant': ParticipantKind.participant,
  'actor': ParticipantKind.actor,
  'boundary': ParticipantKind.boundary,
  'control': ParticipantKind.control,
  'entity': ParticipantKind.entity,
  'database': ParticipantKind.database,
  'collections': ParticipantKind.collections,
  'queue': ParticipantKind.queue,
};

const _groupKinds = <String, GroupKind>{
  'alt': GroupKind.alt,
  'opt': GroupKind.opt,
  'loop': GroupKind.loop,
  'par': GroupKind.par,
};

const _name = r'(?:"[^"]+"|[\p{L}\p{N}_.@$]'
    r'(?:[\p{L}\p{N}_.@$]|-(?=[\p{L}\p{N}_]))*)';
const _color = r'#[^\s:]+(?:;[\w.]+(?::[\w#]+)?)*';

RegExp _re(String pattern) =>
    RegExp('^$pattern', caseSensitive: false, unicode: true);

/// One end of an arrow is a name, `[` or `]` for the border of the diagram,
/// or `?` for nowhere. `o` and `x` belong to the arrow only when they stand
/// apart from the name.
final _message = _re('($_name)?(?:\\s+as\\s+($_name))?\\s*'
    r'((?:(?<=\s|^)[\[?]|\[|\?)?(?:\(\d+\))?(?:(?<=[\s\[?)]|^)[ox])?'
    r'(?:<<|<|\\\\|\\|\/\/|\/)?'
    r'(?:-|\.)+(?:\[[^\]]*\](?:-|\.)*)?'
    r'(?:>>|>|\\\\|\\|\/\/|\/)?(?:\(\d+\))?'
    r'(?:[ox](?=[\s\]?]|$))?(?:\(\d+\))?[\]?]?)\s*'
    '($_name)?(?:\\s+as\\s+($_name))?\\s*'
    r'((?:(?:\+\+|--|\*\*|!!)\s*)*)'
    '($_color)?\\s*((?:(?:\\+\\+|--|\\*\\*|!!)\\s*)*)(?::(.*))?\$');

final _participant = _re('(create\\s+)?(${_participantKinds.keys.join('|')})'
    r'/?\s+(\S.*)$');
final _note = _re(r'([&/]\s*)?([rh]?note)\s+(left|right|over|across)\b\s*'
    '(?:of\\b\\s*)?((?:$_name)(?:\\s*,\\s*$_name)*)?\\s*'
    '(<<.*?>>)?\\s*($_color)?\\s*(?::(.*)|(.*))\$');
final _ref =
    _re('ref(?:\\s*(#\\S+))?\\s+over\\s+((?:$_name)(?:\\s*,\\s*$_name)*)'
        '\\s*(?:$_color)?\\s*(?::(.*))?\$');
final _group = _re(
    r'(alt|opt|loop|par2?|break|critical|group|partition)(?![\w.@"])(#\w+)?\s*(.*)$');
final _bodyColor = RegExp(r'^(#\w+)(?=\s|$)\s*(.*)$');
final _duration = _re(r'\{(\w+)\}\s*<-+>\s*\{(\w+)\}\s*(?::(.*))?$');

String _bare(String name) =>
    name.startsWith('"') ? name.substring(1, name.length - 1) : name;

List<String> _names(String list) => [
      for (final m in RegExp(_name, unicode: true).allMatches(list))
        _bare(m[0]!)
    ];

/// PlantUML takes any source for a sequence that it can read as one.
bool looksLikeSequence(List<String> body) {
  // Most other diagrams have a line that settles it.
  final parser = SequenceParser();
  try {
    parser.parse(body.join('\n'), 1);
  } on Exception {
    return false;
  }
  return parser._messages > 0 && !parser._lenient;
}

class _Branch {
  final String? label;
  final Color? bodyColor;
  final events = <SequenceEvent>[];
  _Branch(this.label, this.bodyColor);
}

class _OpenGroup {
  final GroupKind kind;
  final String? title;
  final Color? tabColor;
  final bool isPartition;
  final branches = <_Branch>[];
  _OpenGroup(this.kind, this.title, this.tabColor, this.isPartition);
}

class _OpenBox {
  final String label;
  final Color? color;
  final participants = <Participant>[];
  final children = <ParticipantBox>[];
  _OpenBox(this.label, this.color);

  ParticipantBox close() => ParticipantBox(
        label: label,
        color: color,
        participants: List.unmodifiable(participants),
        children: List.unmodifiable(children),
      );
}

/// Parses sequence diagrams line by line.
class SequenceParser extends LineBodyParser {
  final _participants = <Participant>[];
  final _events = <SequenceEvent>[];
  final _boxes = <ParticipantBox>[];
  final _openGroups = <_OpenGroup>[];
  final _openBoxes = <_OpenBox>[];
  final _displayNames = <String, String>{};

  /// Every alias seen so far, for `note across`.
  final _known = <String>{};

  /// Open activations as (caller, callee, colour). `return` answers the
  /// latest one, going back to whoever caused it.
  final _calls = <(String, String, Color?)>[];
  final _number = _Autonumber();
  Message? _lastForward;
  var _externals = 0;
  var _autoactivate = false;
  var _hideUnlinked = false;
  var _hideFootbox = false;
  var _ignoreNewpage = false;
  var _messages = 0;

  /// Something was accepted here that PlantUML would not take in a sequence.
  var _lenient = false;

  List<SequenceEvent> get _out =>
      _openGroups.isEmpty ? _events : _openGroups.last.branches.last.events;

  /// Comments may stand between the words of a line.
  static final _comment = RegExp(r"/'.*?'/", dotAll: true);

  SequenceDiagram parse(String body, int firstLine) {
    final source = body.replaceAllMapped(
        _comment, (m) => '\n' * '\n'.allMatches(m[0]!).length);
    lines = [
      for (final (i, text) in source.split('\n').indexed)
        (text: text, line: firstLine + i, column: 1)
    ];
    for (pos = 0; pos < lines.length; pos++) {
      final s = lines[pos].text.trim();
      if (skipTrivia(s) || parseCommon(s)) continue;
      _statement(s);
    }
    pos = lines.length;
    if (_openGroups.isNotEmpty) throw error("Expected 'end'");
    if (_openBoxes.isNotEmpty) throw error("Expected 'end box' to close box");
    return SequenceDiagram(
      participants: List.unmodifiable(_participants),
      events: List.unmodifiable(_events),
      boxes: List.unmodifiable(_boxes),
      aliasDisplayNames: Map.unmodifiable(_displayNames),
      autoactivate: _autoactivate,
      hideUnlinked: _hideUnlinked,
      hideFootbox: _hideFootbox,
      actorStyle: skinparams['actorstyle'],
      mainframeLabel: mainframe,
      decorations: _decorations(),
      style: style.isEmpty ? null : style,
      skinparams: Map.unmodifiable(skinparams),
      mentioned: List.unmodifiable(_known),
    );
  }

  DiagramDecorations _decorations() {
    final common = buildDecorations();
    Color? color(String name) =>
        text_colors.tryParseColor(skinparams[name] ?? '');
    return DiagramDecorations(
      title: common.title,
      caption: common.caption,
      header: common.header,
      footer: common.footer,
      legend: common.legend,
      mainframe: common.mainframe,
      scale: common.scale,
      sprites: common.sprites,
      looks: common.looks,
      theme: common.theme,
      handwritten: common.handwritten,
      skin: common.skin.merge(SkinParams(
        sequenceArrowColor: color('sequencearrowcolor'),
        sequenceLifeLineBackgroundColor:
            color('sequencelifelinebackgroundcolor'),
        participantBackgroundColor: color('participantbackgroundcolor'),
        participantBorderColor: color('participantbordercolor'),
        noteBackgroundColor: color('notebackgroundcolor'),
        noteBorderColor: color('notebordercolor'),
      )),
    );
  }

  void _statement(String s) {
    final lower = s.toLowerCase();
    if (lower == 'mainframe') {
      mainframe = '';
      return;
    }
    if (s == '&' ||
        s == '/' ||
        s.startsWith('!') ||
        _re(r'\{\w+\}$').hasMatch(s)) {
      return;
    }
    if (_re(r'(allowmixing|left to right|top to bottom)').hasMatch(s)) {
      _lenient = true;
      return;
    }
    if (_re(r'json\s').hasMatch(s) && s.endsWith('{')) {
      _lenient = true;
      _skipBraces();
      return;
    }
    if (_parseMessage(s)) return;
    // Business actors are for use case diagrams.
    if (_re(r'(actor|usecase)/').hasMatch(s)) {
      throw error('Unexpected "$s"');
    }
    var m = _participant.firstMatch(s);
    if (m != null) {
      final p = _declare(_participantKinds[m[2]!.toLowerCase()]!, m[3]!);
      if (m[1] != null) _out.add(Create(p.alias));
      return;
    }
    if (_re(r'create\s*$').hasMatch(s)) {
      throw error("Expected participant name after 'create'");
    }
    m = _re('create\\s+($_name)\$').firstMatch(s);
    if (m != null) {
      _out.add(Create(_know(_bare(m[1]!))));
      return;
    }
    m = _re('(activate|deactivate|destroy)\\s+($_name)\\s*(#\\S+)?\$')
        .firstMatch(s);
    if (m != null) {
      _lifeEvent(m[1]!.toLowerCase(), _know(_bare(m[2]!)), _tryColor(m[3]));
      return;
    }
    if (_re(r'(activate|deactivate|destroy)\s*$').hasMatch(s)) {
      if (lower == 'deactivate' && _calls.isNotEmpty) {
        _lifeEvent('deactivate', _calls.last.$2, null);
        return;
      }
      throw error('Expected participant name after "$s"');
    }
    m = _re(r'box\b\s*(?:"([^"]*)"|([^#]*))?\s*(#\S+)?\s*$').firstMatch(s);
    if (m != null) {
      _openBoxes.add(_OpenBox(
          (m[1] ?? m[2] ?? '').trim(), m[3] == null ? null : _colorOf(m[3]!)));
      return;
    }
    if (_re(r'end\s*box$').hasMatch(s)) {
      if (_openBoxes.isEmpty) throw error("Unexpected '$s'");
      final box = _openBoxes.removeLast().close();
      (_openBoxes.isEmpty ? _boxes : _openBoxes.last.children).add(box);
      return;
    }
    if (_re(r'autonumber\b').hasMatch(s)) {
      _number.command(s.substring(10).trim());
      return;
    }
    if (_re(r'autoactivate\b').hasMatch(s)) {
      _autoactivate = !lower.endsWith('off');
      if (!_autoactivate) _calls.clear();
      return;
    }
    if (_re(r'(hide|show)\b').hasMatch(s) && !s.contains('->')) {
      final unlinked = _re(r'hide\s+unlinked').hasMatch(s);
      final footbox = _re(r'hide\s+footbox').hasMatch(s);
      _hideUnlinked |= unlinked;
      _hideFootbox |= footbox;
      _lenient |= !unlinked && !footbox && !s.endsWith('footbox');
      return;
    }
    if (_re(r'ignore\s+newpage').hasMatch(s)) {
      _ignoreNewpage = true;
      return;
    }
    m = _re(r'newpage\b\s*(.*)$').firstMatch(s);
    if (m != null) {
      final title = m[1]!.trim();
      if (!_ignoreNewpage) _out.add(NewPage(title.isEmpty ? null : title));
      return;
    }
    if (_separator(s)) return;
    m = _duration.firstMatch(s);
    if (m != null) {
      _out.add(DurationArrow(m[1]!, m[2]!, m[3]?.trim()));
      return;
    }
    m = _note.firstMatch(s);
    if (m != null) {
      _addNote(m);
      return;
    }
    m = _ref.firstMatch(s);
    if (m != null) {
      for (final name in _names(m[2]!)) {
        _know(name);
      }
      _out.add(RefBox(
        participants: List.unmodifiable(_names(m[2]!)),
        text: m[3]?.trim() ?? _block(_re(r'end\s*ref$')),
      ));
      return;
    }
    m = _re(r'return\b\s*:?\s*(.*)$').firstMatch(s);
    if (m != null) {
      _return(m[1]!);
      return;
    }
    if (_groupStatement(s)) return;
    // The text of a delay may stand on a line of its own.
    String near(int i) =>
        i < 0 || i >= lines.length ? '' : lines[i].text.trim();
    if (near(pos - 1) == '...' && near(pos + 1) == '...') {
      _out
        ..removeLast()
        ..add(Separator(kind: SeparatorKind.skip, label: _number.expand(s)));
      pos++;
      return;
    }
    throw error('Unexpected "$s"');
  }

  void _skipBraces() {
    var depth = 0;
    do {
      final text = lines[pos].text;
      depth += '{'.allMatches(text).length - '}'.allMatches(text).length;
      if (depth <= 0) return;
    } while (++pos < lines.length);
  }

  String _block(RegExp end) =>
      _number.expand(readBlock(end).map((l) => l.trim()).join('\n'));

  String _know(String alias) {
    _known.add(alias);
    return alias;
  }

  Color? _tryColor(String? spec) => spec == null
      ? null
      : text_colors.tryParseColor(spec.substring(1).split(';').first);

  Color _colorOf(String spec) =>
      _tryColor(spec) ?? (throw error("Unknown color '$spec'"));

  // --- Participants --------------------------------------------------------

  Participant _declare(ParticipantKind kind, String source) {
    var rest = source;
    String take(RegExpMatch m) {
      rest = rest.substring(m.end).trim();
      return m[0]!;
    }

    String? display;
    String? alias;
    final colon = _re(r':([^:]+):/?').firstMatch(rest);
    final first = colon ?? _re(r'(?:"[^"]*"|[^\s"\[#<]+)').firstMatch(rest);
    if (first == null) throw error('Expected participant name');
    if (colon != null) {
      display = colon[1]!;
      take(colon);
    } else if (take(first).startsWith('"')) {
      display = _bare(first[0]!);
    } else {
      alias = first[0]!;
    }
    int? order;
    Color? color;
    String? stereotype;
    List<String>? body;
    while (rest.isNotEmpty) {
      RegExpMatch? m;
      if ((m = _re(r'as\s+("[^"]*"|[^\s"\[#<]+)').firstMatch(rest)) != null) {
        take(m!);
        final name = m[1]!;
        if (name.startsWith('"')) {
          alias ??= _bare(name);
          display = _bare(name);
        } else {
          display ??= alias;
          alias = name;
        }
      } else if ((m = _re(r'<<(.*?)>>').firstMatch(rest)) != null) {
        take(m!);
        final text = m[1]!.trim();
        if (text.isNotEmpty) stereotype ??= text;
      } else if ((m = _re(r'order\s+(-?\d+)').firstMatch(rest)) != null) {
        take(m!);
        order = int.parse(m[1]!);
      } else if ((m = _re(r'\[\[.*?\]\]').firstMatch(rest)) != null) {
        take(m!);
      } else if ((m = _re(r'\[(.*)\]').firstMatch(rest)) != null) {
        take(m!);
        body = [m[1]!.trim()];
      } else if ((m = _re(r'\[\s*$').firstMatch(rest)) != null) {
        body = [for (final l in readBlock(_re(r'\]$'))) l.trim()];
        break;
      } else if ((m = _re(r'#\S+').firstMatch(rest)) != null) {
        color ??= _tryColor(take(m!));
      } else {
        throw error('Unexpected "$rest" after participant');
      }
    }
    display = display?.replaceAll(r'\n', '\n');
    alias ??= switch (display!.replaceAll(RegExp(r'\s+'), '')) {
      '' => display,
      final stripped => colon == null ? display : stripped,
    };
    final sections = body == null ? null : _sections(body);
    if (body != null) {
      display ??= [
        for (final s in sections ?? const <ParticipantLabelSection>[])
          for (final l in s.lines)
            if (l.text.isNotEmpty) l.text,
        if (sections == null) ...body.where((l) => l.isNotEmpty),
      ].join('\n');
    }
    final spot = stereotype == null
        ? null
        : _re(r'\(\s*(\S)\s*,\s*([^)]+)\)\s*').firstMatch(stereotype);
    final result = Participant(
      alias: _know(alias),
      displayName: display,
      kind: kind,
      order: order,
      labelSections: sections,
      color: color,
      stereotype: stereotype,
      spot: spot?[1],
      spotColor: spot == null
          ? null
          : text_colors.tryParseColor(spot[2]!.split(',').first.trim()),
      body: body,
    );
    _participants.add(result);
    if (_openBoxes.isNotEmpty) _openBoxes.last.participants.add(result);
    return result;
  }

  /// Splits a `[ ... ]` label at its `----` lines; null when it is plain.
  static List<ParticipantLabelSection>? _sections(List<String> body) {
    final code = RegExp(r'^""\s*(.*?)\s*""$');
    final sections = <ParticipantLabelSection>[];
    var lines = <ParticipantLabelLine>[];
    var rich = false;
    for (final raw in body) {
      if (raw.isEmpty) continue;
      if (RegExp(r'^-{3,}$').hasMatch(raw)) {
        rich = true;
        if (lines.isNotEmpty) sections.add(ParticipantLabelSection(lines));
        lines = [];
      } else if (raw.startsWith('=')) {
        rich = true;
        lines.add(ParticipantLabelLine(
            raw.substring(1).trim(), ParticipantLabelStyle.title));
      } else if (code.firstMatch(raw) case final m?) {
        rich = true;
        lines.add(ParticipantLabelLine(m[1]!, ParticipantLabelStyle.code));
      } else {
        lines.add(ParticipantLabelLine(raw, ParticipantLabelStyle.normal));
      }
    }
    if (lines.isNotEmpty) sections.add(ParticipantLabelSection(lines));
    return rich && sections.isNotEmpty ? sections : null;
  }

  // --- Life lines ----------------------------------------------------------

  void _lifeEvent(String verb, String name, Color? color) {
    switch (verb) {
      case 'activate':
        _out.add(Activate(name, color: color));
        final last = _lastForward;
        if (last != null && last.to == name) {
          _calls.add((last.from, name, color));
        }
      case 'deactivate':
        _out.add(Deactivate(name));
        _popCall(name);
      default:
        _out.add(Destroy(name));
        _popCall(name);
    }
  }

  void _popCall(String participant) {
    final i = _calls.lastIndexWhere((call) => call.$2 == participant);
    if (i >= 0) _calls.removeAt(i);
  }

  /// Without an open activation, `return` answers the last message.
  void _return(String text) {
    final last = _lastForward;
    final (String, String, Color?) call;
    if (_calls.isNotEmpty) {
      call = _calls.removeLast();
    } else if (last != null) {
      call = (last.from, last.to, null);
    } else {
      return;
    }
    final (label, number) = _number.label(text.isEmpty ? null : text);
    _out
      ..add(Message(
        from: call.$2,
        to: call.$1,
        label: label,
        number: number,
        lineStyle: LineStyle.dashed,
        activation: ActivationSuffix.deactivateSource,
        // Back to where an anonymous caller came from.
        toExternal: call.$1.startsWith('__external_')
            ? call.$1.contains('Short')
                ? MessageExternal.fromShort
                : MessageExternal.fromEdge
            : null,
      ))
      ..add(Deactivate(call.$2));
  }

  // --- Notes, separators, groups -------------------------------------------

  void _addNote(RegExpMatch m) {
    final keyword = m[2]!.toLowerCase();
    final where = m[3]!.toLowerCase();
    final targets = m[4] == null ? const <String>[] : _names(m[4]!);
    if (where == 'over' && targets.isEmpty) {
      throw error("Expected participant after 'over'");
    }
    for (final name in targets) {
      _know(name);
    }
    final color = _tryColor(m[6]);
    var text = m[7]?.trim();
    if (text == null) {
      final first = m[8]!.trim();
      text = _block(_re(r'end\s*[rh]?note$'));
      if (first.isNotEmpty) text = text.isEmpty ? first : '$first\n$text';
    } else {
      text = _number.expand(text);
    }
    _out.add(Note(
      position: switch (where) {
        'left' => NotePosition.leftOf,
        'right' => NotePosition.rightOf,
        _ => NotePosition.over,
      },
      participants:
          List.unmodifiable(where == 'across' ? _known.toList() : targets),
      text: text,
      color: color,
      shape: keyword == 'hnote' ? NoteShape.hexagon : NoteShape.rectangle,
      plain: keyword == 'rnote',
      parallel: m[1] != null,
    ));
  }

  bool _separator(String s) {
    if (RegExp(r'^={4,}$').hasMatch(s)) {
      _out.add(const Separator(kind: SeparatorKind.title));
      return true;
    }
    var m = RegExp(r'^==+(.*?)==+$').firstMatch(s);
    if (m != null) {
      final label = m[1]!.trim();
      _out.add(Separator(
          kind: SeparatorKind.title, label: label.isEmpty ? null : label));
      return true;
    }
    m = RegExp(r'^\|\|(\d*)\|{1,2}$').firstMatch(s);
    if (m != null) {
      _out.add(Separator(
          kind: SeparatorKind.delay, delayPixels: int.tryParse(m[1]!)));
      return true;
    }
    m = RegExp(r'^(?:\.\.\.|…)(?:(.*?)(?:\.\.\.|…))?$').firstMatch(s);
    if (m != null) {
      final label = m[1]?.trim() ?? '';
      _out.add(Separator(
          kind: SeparatorKind.skip,
          label: label.isEmpty ? null : _number.expand(label)));
      return true;
    }
    if (s == '--') {
      _out.add(const Separator(kind: SeparatorKind.dash));
      return true;
    }
    return false;
  }

  bool _groupStatement(String s) {
    var m = _group.firstMatch(s);
    if (m != null) {
      final keyword = m[1]!.toLowerCase();
      // `alt#tab #body condition`
      final tab = m[2] == null ? null : _colorOf(m[2]!);
      final colored = _bodyColor.firstMatch(m[3]!);
      final body = colored == null ? null : _colorOf(colored[1]!);
      String? label = (colored?[2] ?? m[3]!).trim();
      if (label.isEmpty) label = null;
      String? title;
      if (keyword == 'group') {
        // `group Name [condition]`
        final named = RegExp(r'^(.*?)\s*\[(.*)\]$').firstMatch(label ?? '');
        if (named != null) {
          title = named[1]!.isEmpty ? null : named[1];
          label = named[2];
        } else if (label != null) {
          title = label;
        }
      } else if (keyword == 'partition') {
        title = _bare(label ?? '');
      } else if (!_groupKinds.containsKey(keyword)) {
        title = keyword == 'par2' ? 'par' : keyword;
      }
      _openGroups.add(_OpenGroup(_groupKinds[keyword] ?? GroupKind.group, title,
          tab, keyword == 'partition')
        ..branches.add(_Branch(label, body)));
      return true;
    }
    m = _re(r'(?:else|also)\b\s*(#\w+(?=\s|$))?\s*(.*)$').firstMatch(s);
    if (m != null && _openGroups.isNotEmpty) {
      final label = m[2]!.trim();
      _openGroups.last.branches.add(_Branch(
          label.isEmpty ? null : label, m[1] == null ? null : _colorOf(m[1]!)));
      return true;
    }
    if (_re(r'(?:end\b.*|\})$').hasMatch(s) && _openGroups.isNotEmpty) {
      final group = _openGroups.removeLast();
      _out.add(Group(
        kind: group.kind,
        title: group.title,
        tabColor: group.tabColor,
        isPartition: group.isPartition,
        branches: List.unmodifiable([
          for (final b in group.branches)
            GroupBranch(
              label: b.label,
              bodyColor: b.bodyColor,
              events: List.unmodifiable(b.events),
            )
        ]),
      ));
      return true;
    }
    return false;
  }

  // --- Messages ------------------------------------------------------------

  bool _parseMessage(String source) {
    var s = source;
    String? anchor;
    final marked = _re(r'\{(\w+)\}\s*').firstMatch(s);
    if (marked != null) {
      anchor = marked[1];
      s = s.substring(marked.end);
    }
    final synchronized = s.startsWith('&');
    if (synchronized) s = s.substring(1).trimLeft();
    final m = _message.firstMatch(s);
    if (m == null) return false;
    final body = m[3]!;
    if (!RegExp(r'[<>\\/ox]').hasMatch(body)) return false;
    final arrow = _Arrow.decode(body, _colorOf);
    // Every arrow needs a name on both sides, or a mark for no one.
    if ((m[1] == null) != (arrow.left != null) ||
        (m[4] == null) != (arrow.right != null) ||
        m[1] == null && m[4] == null) {
      return false;
    }

    _messages++;
    bool hyphenated(String? name) =>
        name != null && !name.startsWith('"') && name.contains('-');
    _lenient |= body.replaceAll(RegExp(r'\[.*?\]'), '').contains('.') ||
        hyphenated(m[1]) ||
        hyphenated(m[4]);

    String end(String? name, String? alias, MessageExternal? external) {
      if (name == null) return '__external_${external!.name}_${_externals++}';
      final bare = _bare(name);
      if (alias == null) return _know(bare.replaceAll(r'\n', '\n'));
      // Of `"Name" as A` and `A as "Name"`, the quoted one is shown.
      final swapped = alias.startsWith('"') && !name.startsWith('"');
      final id = swapped ? bare : _bare(alias);
      _displayNames.putIfAbsent(
          id, () => (swapped ? _bare(alias) : bare).replaceAll(r'\n', '\n'));
      return _know(id);
    }

    final from = end(m[1], m[2], arrow.left);
    final to = end(m[4], m[5], arrow.right);

    var deactivates = false;
    ActivationSuffix? effect;
    for (final suffix
        in RegExp(r'\+\+|--|\*\*|!!').allMatches('${m[6]}${m[8]}')) {
      if (suffix[0] == '--') {
        if (deactivates) throw error("Duplicate '--' activation suffix");
        deactivates = true;
      } else {
        if (effect != null) {
          throw error("Conflicting activation suffix '${suffix[0]}'");
        }
        effect = switch (suffix[0]) {
          '++' => ActivationSuffix.activateTarget,
          '**' => ActivationSuffix.createTarget,
          _ => ActivationSuffix.destroyTarget,
        };
      }
    }

    // After `++` the colour is that of the activation.
    final given = _tryColor(m[7]);
    final color = m[6]!.isEmpty ? given : null;
    final barColor = given ?? arrow.color;
    final text = m[9]?.trim();
    final (label, number) =
        _number.label(text == null || text.isEmpty ? null : text);
    final message = Message(
      from: from,
      to: to,
      label: label,
      number: number,
      lineStyle: arrow.lineStyle,
      head: arrow.head,
      direction: arrow.direction,
      hidden: arrow.hidden,
      color: color ?? arrow.color,
      activation:
          effect ?? (deactivates ? ActivationSuffix.deactivateSource : null),
      fromExternal: arrow.left,
      toExternal: arrow.right,
      tailDecoration: arrow.tail,
      duration: arrow.duration,
      synchronized: synchronized,
      thin: arrow.thin,
      headPart: arrow.part,
      dotted: arrow.dotted,
      thickness: arrow.thickness,
      anchor: anchor,
    );
    _out.add(message);
    final forward = message.direction == MessageDirection.forward;
    if (forward) _lastForward = message;
    if (deactivates) {
      _out.add(Deactivate(from));
      _popCall(from);
    }
    switch (effect) {
      case ActivationSuffix.activateTarget:
        _out.add(Activate(to, color: barColor));
      case ActivationSuffix.createTarget:
        _out.add(Create(to));
      case ActivationSuffix.destroyTarget:
        _out.add(Destroy(to));
      default:
        break;
    }
    // Under `autoactivate on` every forward call activates its target, except
    // those that create or destroy it.
    final implicit =
        _autoactivate && effect == null && !message.hidden && forward;
    if (implicit) _out.add(Activate(to, color: message.color));
    if (implicit || effect == ActivationSuffix.activateTarget) {
      _calls.add((from, to, message.color));
    }
    return true;
  }
}

class _Arrow {
  LineStyle lineStyle = LineStyle.solid;
  ArrowHead head = ArrowHead.filled;
  MessageDirection direction = MessageDirection.forward;
  var hidden = false;
  var dotted = false;
  var thin = false;
  HeadPart part = HeadPart.both;
  double? thickness;
  Color? color;
  MessageExternal? left;
  MessageExternal? right;
  EndpointDecoration? tail;
  int? duration;

  static final _shape =
      RegExp(r'^([ox]?)(<<|<|\\\\|\\|//|/)?[-.]+(>>|>|\\\\|\\|//|/)?([ox]?)$');

  static _Arrow decode(String source, Color Function(String) colorOf) {
    final a = _Arrow();
    var s = source.replaceAllMapped(RegExp(r'\((\d+)\)'), (m) {
      a.duration = int.parse(m[1]!);
      return '';
    });
    if (s.startsWith('[') || s.startsWith('?')) {
      a.left =
          s[0] == '[' ? MessageExternal.fromEdge : MessageExternal.fromShort;
      s = s.substring(1);
    }
    if (s.endsWith(']') || s.endsWith('?')) {
      a.right =
          s.endsWith(']') ? MessageExternal.toEdge : MessageExternal.toShort;
      s = s.substring(0, s.length - 1);
    }
    s = s.replaceFirstMapped(RegExp(r'\[([^\]]*)\]'), (m) {
      for (final raw in m[1]!.split(',')) {
        final word = raw.trim();
        switch (word.toLowerCase()) {
          case '':
            break;
          case 'hidden':
            a.hidden = true;
          case 'dashed':
            a.lineStyle = LineStyle.dashed;
          case 'dotted':
            a.dotted = true;
          case 'plain' || 'bold': // the official one draws no difference
            break;
          default:
            final width = _re(r'thickness=([\d.]+)').firstMatch(word);
            if (width != null) {
              a.thickness = double.tryParse(width[1]!);
            } else {
              a.color = colorOf(word.startsWith('#') ? word : '#$word');
            }
        }
      }
      return '';
    });
    if (s.contains('--') || s.contains('..')) {
      // `-[#red]->` is a single dash on either side of the brackets.
      a.lineStyle = LineStyle.dashed;
    }
    final m = _shape.firstMatch(s);
    if (m == null) return a;
    final leftMark = m[1]!, rightMark = m[4]!;
    final leftHead = m[2], rightHead = m[3];
    EndpointDecoration? decoration(String mark) => switch (mark) {
          'o' => EndpointDecoration.openCircle,
          'x' => EndpointDecoration.cross,
          _ => null,
        };
    // Without a head on the left, `x-` alone points there.
    final pointsLeft = leftHead != null ||
        leftMark.isNotEmpty && rightHead == null && rightMark.isEmpty;
    final pointsRight = rightHead != null || rightMark.isNotEmpty;
    final shape = pointsRight ? rightHead : leftHead;
    final mark = pointsRight ? rightMark : leftMark;
    a.thin = shape != null && shape.length == 2;
    a.part = switch (shape?[0]) {
      r'\' => HeadPart.upper,
      '/' => HeadPart.lower,
      _ => HeadPart.both,
    };
    a.head = switch (mark) {
      'o' => ArrowHead.openCircle,
      'x' => ArrowHead.cross,
      _ =>
        a.thin || a.part != HeadPart.both ? ArrowHead.open : ArrowHead.filled,
    };
    if (pointsRight) a.tail = decoration(leftMark);
    if (pointsLeft && pointsRight) {
      a.direction = MessageDirection.bidirectional;
    } else if (pointsLeft) {
      a.direction = MessageDirection.backward;
    }
    // With no one on the other side there is only one direction.
    if (a.direction == MessageDirection.bidirectional &&
        (a.left == null) != (a.right == null)) {
      a.direction = MessageDirection.forward;
    }
    return a;
  }
}

/// The `autonumber` counter.
class _Autonumber {
  static const _default = '%d';
  var current = 1;
  var increment = 1;
  var format = _default;
  var stopped = true;
  List<int>? levels;
  var separators = <String>[]; // between the levels
  String? last;

  void command(String raw) {
    if (raw.isEmpty) {
      current = increment = 1;
      format = _default;
      stopped = false;
      levels = null;
      return;
    }
    final lower = raw.toLowerCase();
    if (lower == 'stop') {
      stopped = true;
      return;
    }
    final quoted = RegExp(r'"(.*)"').firstMatch(raw);
    final words = (quoted == null ? raw : raw.substring(0, quoted.start))
        .trim()
        .split(RegExp(r'\s+'));
    if (words.first.toLowerCase() == 'inc') {
      _increase(words.length > 1 ? words[1].toUpperCase() : 'A');
      return;
    }
    stopped = false;
    if (quoted != null) format = quoted[1]!;
    if (words.first.toLowerCase() == 'resume') {
      if (words.length > 1) increment = int.tryParse(words[1]) ?? increment;
      return;
    }
    if (words.first.isEmpty) {
      current = 1;
      levels = null;
    } else {
      final parts = [
        for (final part in words.first.split(RegExp(r'[^\d]+')))
          if (part.isNotEmpty) int.parse(part)
      ];
      if (parts.length > 1) {
        levels = parts;
        separators = [
          for (final m
              in RegExp(r'(?<=\d)[^\d]+(?=\d)').allMatches(words.first))
            m[0]!
        ];
      } else if (parts.isNotEmpty) {
        levels = null;
        current = parts.single;
      }
    }
    if (words.length > 1) increment = int.tryParse(words[1]) ?? increment;
  }

  void _increase(String level) {
    final counts = levels ?? [current];
    final i = level.codeUnitAt(0) - 'A'.codeUnitAt(0);
    if (i < 0 || i >= 26) return;
    while (counts.length <= i) {
      counts.add(0);
    }
    counts[i]++;
    counts.fillRange(i + 1, counts.length, 1);
    levels = counts;
    current = counts.first;
  }

  /// Puts the next number in front of [text]. Also returns that number when
  /// it has no format of its own.
  (String?, String?) label(String? text) {
    if (stopped) return (text == null ? null : expand(text), null);
    final counts = levels;
    final plain = counts == null
        ? '$current'
        : [
            for (final (i, n) in counts.indexed) ...[
              if (i > 0) i <= separators.length ? separators[i - 1] : '.',
              n,
            ]
          ].join();
    final number = counts == null ? _format(current) : plain;
    last = plain;
    final rest = text == null ? '' : expand(text);
    if (counts == null) {
      current += increment;
    } else {
      counts.last += increment;
    }
    return (
      rest.isEmpty ? number : '${_closeTags(number)} $rest',
      format == _default || counts != null ? number : null
    );
  }

  /// Fills in `%autonumber%` and `<U+1F600>`.
  String expand(String text) {
    final out = text.replaceAllMapped(
        RegExp(r'<U\+([0-9A-Fa-f]{2,6})>'),
        (m) => switch (int.parse(m[1]!, radix: 16)) {
              final code when code <= 0x10FFFF => String.fromCharCode(code),
              _ => m[0]!,
            });
    return last == null ? out : out.replaceAll('%autonumber%', last!);
  }

  /// `%02d`, a run of `0`s for a padded and of `#`s for a plain number;
  /// anything else is put in front of it.
  String _format(int n) {
    final m = RegExp(r'%(?:0([1-9]))?d').firstMatch(format) ??
        RegExp(r'(?:0+|#+)').firstMatch(format);
    if (m == null) return '$format $n';
    final width = m.groupCount > 0
        ? int.parse(m[1] ?? '0')
        : m[0]!.startsWith('0')
            ? m[0]!.length
            : 0;
    return format.replaceRange(m.start, m.end, '$n'.padLeft(width, '0'));
  }

  /// Closes what the format leaves open, so that the text stays plain.
  static String _closeTags(String s) {
    final open = <String>[];
    for (final m in RegExp(r'<(/?)\s*(b|i|u|s|strike|color|font|size)\b[^>]*>',
            caseSensitive: false)
        .allMatches(s)) {
      final tag = m[2]!.toLowerCase();
      if (m[1]!.isEmpty) {
        open.add(tag);
      } else if (open.lastIndexOf(tag) case final i when i >= 0) {
        open.removeAt(i);
      }
    }
    return s + open.reversed.map((tag) => '</$tag>').join();
  }
}
