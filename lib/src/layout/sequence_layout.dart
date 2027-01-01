import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import '../text/style_block.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const _margin = 10.0;
const _gap = 10.0; // between participants
const _barWidth = 10.0;
const _barStep = 5.0; // between nested activations
const _selfWidth = 42.0;
const _selfHeight = 13.0;
const _pageGap = 20.0; // between the pages of `newpage`
const _ink = Color(0xFF181818);
const _black = Color(0xFF000000);
const _clear = Color(0x00000000);
const _destroyColor = Color(0xFFA80036);

/// Room an arrow needs besides its label.
const _labelRoom = 24.0;

/// Lays out sequence diagrams: participants side by side, events top down.
///
/// Every event is walked twice. The first time only finds out how far apart
/// the participants have to stand; the second time draws. Frames and
/// separators reach to the borders of the diagram, which are known only at
/// the end, so shapes are recorded as functions and built last.
class SequenceLayout implements DiagramLayout {
  const SequenceLayout();

  /// All pages, one below the other.
  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) =>
      stackPages(layoutPages(diagram, measurer));

  /// A picture of every page; `newpage` starts one.
  List<Scene> layoutPages(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! SequenceDiagram) {
      throw ArgumentError('SequenceLayout expects SequenceDiagram');
    }
    var decorations = diagram.decorations;
    final label = diagram.mainframeLabel;
    if (label != null && decorations.mainframe == null) {
      decorations = DiagramDecorations(
        title: decorations.title,
        caption: decorations.caption,
        header: decorations.header,
        footer: decorations.footer,
        legend: decorations.legend,
        skin: decorations.skin,
        mainframe: label,
        scale: decorations.scale,
      );
    }
    final pages = _SequenceBuilder(diagram, measurer).build();
    String? numbered(String? text, int number) => text
        ?.replaceAll('%page%', '$number')
        .replaceAll('%lastpage%', '${pages.length}');
    HeaderFooter? line(HeaderFooter? line, int number) => line == null
        ? null
        : HeaderFooter(text: numbered(line.text, number)!, align: line.align);
    return [
      for (final (i, (scene, title)) in pages.indexed)
        wrapWithDecorations(
          scene,
          pages.length == 1
              ? decorations
              : DiagramDecorations(
                  title: numbered(i == 0 ? decorations.title : title, i + 1),
                  caption: decorations.caption,
                  header: line(decorations.header, i + 1),
                  footer: line(decorations.footer, i + 1),
                  legend: decorations.legend,
                  skin: decorations.skin,
                  mainframe: decorations.mainframe,
                  scale: decorations.scale,
                  sprites: decorations.sprites,
                  looks: decorations.looks,
                  theme: decorations.theme,
                  handwritten: decorations.handwritten,
                ),
          measurer,
          inset: 5,
        ),
    ];
  }
}

/// Puts [pages] one below the other.
Scene stackPages(List<Scene> pages) {
  if (pages.length == 1) return pages.single;
  final shapes = <SceneShape>[];
  var width = 0.0, height = 0.0;
  for (final page in pages) {
    if (height > 0) height += _pageGap;
    for (final shape in page.shapes) {
      shapes.add(translateShape(shape, 0, height));
    }
    height += page.size.height;
    width = math.max(width, page.size.width);
  }
  return Scene(
    size: Size(width, height),
    shapes: shapes,
    background: pages.first.background,
    scale: pages.first.scale,
  );
}

/// Builds a shape once the left and right border of the diagram are known.
typedef _Draw = void Function(List<SceneShape> out, double left, double right);

/// A participant with its place among the others.
class _Column {
  final Participant participant;
  final TextBlock text;
  final TextStyle style;
  final double width;
  final double height;
  double x = 0; // of the life line
  double extraLeft = 0; // for notes inside a `box`
  double extraRight = 0;

  /// Life lines run from [start] to [end].
  double start = 0;
  double? end;
  double? createdAt;

  /// What came before the last `create`: a life from start to end, and where
  /// its head stood when it was created, too.
  final past = <(double, double, double?)>[];

  /// Open activations: where they start and their colour.
  final bars = <(double, Color?)>[];

  /// Included in the size of some kinds.
  final double shadow;

  _Column(this.participant, this.text, this.style, this.width, this.height,
      {this.shadow = 0});

  double get left => x - width / 2;
  double get right => x + width / 2;
}

/// Horizontal space used by a part of the diagram.
class _Extent {
  double left = double.infinity;
  double right = double.negativeInfinity;

  /// As far as the participants outside a frame have to keep off.
  double clearLeft = double.infinity;
  double clearRight = double.negativeInfinity;

  bool get isEmpty => left > right;

  void add(double from, double to) {
    left = math.min(left, from);
    right = math.max(right, to);
    keepClear(from, to);
  }

  void keepClear(double from, double to) {
    clearLeft = math.min(clearLeft, from);
    clearRight = math.max(clearRight, to);
  }

  void merge(_Extent other, [double before = 0, double after = 0]) {
    if (!other.isEmpty) add(other.left - before, other.right + after);
  }
}

class _SequenceBuilder {
  final SequenceDiagram d;
  final TextMeasurer measurer;
  final StyleSheet style;
  final _columns = <String, _Column>{};
  late final List<_Column> _order;
  late final List<ParticipantBox> _boxes;

  late final TextStyle _messageText =
      _font(['arrow', 'sequencearrow'], 'arrow', _base(13));
  late final TextStyle _noteText = _font(['note'], 'note', _base(13));
  late final TextStyle _groupText = _font(['sequencegroupheader'],
      'groupHeader', _base(13).copyWith(fontWeight: FontWeight.bold));
  late final TextStyle _conditionText = _font(['sequencegroup'], 'group',
      _base(11).copyWith(fontWeight: FontWeight.bold));
  late final TextStyle _dividerText = _font(['sequencedivider'], 'separator',
      _base(13).copyWith(fontWeight: FontWeight.bold));
  late final TextStyle _delayText =
      _font(['sequencedelay'], 'delay', _base(11));
  late final TextStyle _boxText = _font(
      ['sequencebox'], 'box', _base(13).copyWith(fontWeight: FontWeight.bold));
  late final TextStyle _refHeaderText = _font(['sequencereference'],
      'referenceHeader', _base(13).copyWith(fontWeight: FontWeight.bold));
  late final TextStyle _refText =
      _font(['sequencereference'], 'reference', _base(12));

  late final Color _arrowColor =
      _color(['sequencearrowcolor', 'arrowcolor'], 'arrow', 'LineColor') ??
          d.decorations.skin.sequenceArrowColor ??
          _ink;
  late final double _arrowWidth = _number(
          ['sequencearrowthickness', 'arrowthickness'],
          'arrow',
          'LineThickness') ??
      1;
  late final Color _barFill = _color(
          ['sequencelifelinebackgroundcolor'], 'lifeLine', 'BackgroundColor') ??
      d.decorations.skin.sequenceLifeLineBackgroundColor ??
      _color(const [], 'activation', 'BackgroundColor') ??
      const Color(0xFFFFFFFF);
  late final Color _barStroke =
      _color(const [], 'activation', 'LineColor') ?? _ink;
  late final bool _strict = d.skinparams['style']?.toLowerCase() == 'strictuml';

  /// Room added on both sides of [c]. Only boxes get it.
  double _room(_Column c) =>
      c.participant.kind == ParticipantKind.participant ? _spread : 0;
  late final double _spread =
      (_number(const ['participantpadding'], '', '') ?? 0).clamp(0, 1000);

  /// Room outside of `box` frames.
  late final double _boxPadding =
      (_number(const ['boxpadding'], '', '') ?? 0).clamp(0, 1000);

  /// Between the text and the border of participants.
  late final double _padding = style.theme?.participantPadding ?? 7;
  late final double _corner =
      (_number(['roundcorner'], 'participant', 'RoundCorner') ?? 5) / 2;

  // State of one walk through the events.
  final _behind = <_Draw>[]; // fills of frames, below the life lines
  final _frames = <_Draw>[];
  final _front = <_Draw>[];
  final _bars = <(int, _Draw)>[];
  final _delays = <(double, double)>[];
  final _needs = <(int, int, double)>[];
  final _marks = <String, (double, double)>{}; // `{name}`: middle and height
  var _extent = _Extent();
  var _wide = <double>[]; // widths separators need

  /// Where pages end, and the title of the page after that.
  final _breaks = <(double, String?)>[];
  var _pendingCreate = <String>{};

  /// Whom the last message created; the event that says so comes after it.
  String? _creating;

  /// Where the next event starts.
  double _y = 0;

  /// Start of the row that `&` joins, null after anything it cannot join.
  double? _row;

  /// Height at which `activate` and `deactivate` take effect.
  double? _level;
  double? _openLevel;

  _SequenceBuilder(this.d, this.measurer) : style = d.style ?? StyleSheet() {
    var participants = d.participantsInOrder();
    var boxes = d.boxes;
    if (d.hideUnlinked) {
      final linked = d.linkedAliases();
      participants =
          participants.where((p) => linked.contains(p.alias)).toList();
      boxes = _withOnly(boxes, linked);
    }
    _boxes = boxes;
    _order = [for (final p in participants) _column(p)];
    for (final c in _order) {
      _columns[c.participant.alias] = c;
    }
  }

  static List<ParticipantBox> _withOnly(
      List<ParticipantBox> boxes, Set<String> aliases) {
    final out = <ParticipantBox>[];
    for (final b in boxes) {
      final inside =
          b.participants.where((p) => aliases.contains(p.alias)).toList();
      final children = _withOnly(b.children, aliases);
      if (inside.isEmpty && children.isEmpty) continue;
      out.add(ParticipantBox(
          label: b.label,
          color: b.color,
          participants: inside,
          children: children));
    }
    return out;
  }

  // --- Styles --------------------------------------------------------------

  TextStyle _base(double size) => style.textStyle(
      'sequenceDiagram',
      '',
      TextStyle(
        color: _black,
        fontSize: d.decorations.skin.defaultFontSize ?? size,
        fontFamily: d.skinparams['defaultfontname'],
      ));

  TextStyle _font(List<String> names, String selector, TextStyle base) {
    var out = style.textStyle('sequenceDiagram', selector, base);
    // `defaultFontSize` also replaces the sizes set before it.
    final keys = d.skinparams.keys.toList();
    final reset = keys.indexOf('defaultfontsize');
    String? size(String name) {
      final short = name.replaceFirst('sequence', '');
      final at = math.max(keys.indexOf(name),
          math.max(keys.indexOf(short), keys.indexOf('sequence$short')));
      return at < reset ? null : _param(name);
    }

    for (final name in names) {
      final look = _param('${name}fontstyle')?.toLowerCase();
      out = out.copyWith(
        color: _skin('${name}fontcolor'),
        fontSize: double.tryParse(size('${name}fontsize') ?? ''),
        fontFamily: _param('${name}fontname'),
        fontWeight: look == null
            ? null
            : look.contains('bold')
                ? FontWeight.bold
                : FontWeight.normal,
        fontStyle: look == null
            ? null
            : look.contains('italic')
                ? FontStyle.italic
                : FontStyle.normal,
      );
    }
    return out;
  }

  double? _themed(String name) => double.tryParse(
      d.skinparams[name] ?? d.style?.theme?.skinparams[name] ?? '');

  late final double _spotFontSize =
      (_themed('circledcharacterfontsize') ?? 17).clamp(1, 200);
  late final double _spotRadius = (_themed('circledcharacterradius') ??
          (_spotFontSize / 3).floorToDouble() + 6)
      .clamp(1, 200);

  /// `skinparam sequence { ArrowColor }` is the same as `ArrowColor`.
  String? _param(String name) =>
      d.skinparams[name] ??
      (name.startsWith('sequence')
          ? d.skinparams[name.substring(8)]
          : d.skinparams['sequence$name']);

  Color? _skin(String name) {
    final raw = _param(name);
    if (raw == null) return null;
    if (raw.toLowerCase() == 'transparent') return _clear;
    return text_colors.tryParseColor(raw);
  }

  Color? _color(List<String> names, String selector, String property) {
    for (final name in names) {
      final color = _skin(name);
      if (color != null) return color;
    }
    return style.color('sequenceDiagram', selector, property);
  }

  /// Radius of the corners of frames.
  double _round(String selector) =>
      (_number(const [], selector, 'RoundCorner') ?? 0) / 2;

  double _shadow(String selector) =>
      parseShadow(d.skinparams['${selector}shadowing'] ??
          style.value('sequenceDiagram', selector, 'Shadowing') ??
          style.value('sequenceDiagram', '', 'Shadowing') ??
          d.skinparams['shadowing']) ??
      0;

  double? _number(List<String> names, String selector, String property) {
    for (final name in names) {
      final value = double.tryParse(_param(name) ?? '');
      if (value != null) return value;
    }
    return style.number('sequenceDiagram', selector, property);
  }

  double _align(List<String> names, String selector, double fallback) {
    String? value;
    for (final name in names) {
      value ??= _param(name);
    }
    value ??= style.value('sequenceDiagram', selector, 'HorizontalAlignment');
    return switch (value?.toLowerCase()) {
      'left' => 0,
      'center' => 0.5,
      'right' => 1,
      _ => fallback,
    };
  }

  TextBlock _block(String text, TextStyle style,
      {double? maxWidth, bool strict = true}) {
    final rows = <(String, TextStyle)>[];
    for (final line in text.replaceAll(RegExp(r'\\[nlr]'), '\n').split('\n')) {
      final parts = maxWidth == null || maxWidth <= 0
          ? [line]
          : wrapWords(line, maxWidth, (s) => measurer.measure(s, style).width);
      for (final part in parts) {
        rows.add((part.replaceAll(r'\t', '        '), style));
      }
    }
    return TextBlock(rows, measurer, strict: strict);
  }

  // --- Participants --------------------------------------------------------

  bool get _guillemets => d.skinparams['guillemet']?.toLowerCase() != 'false';

  String? _stereotype(Participant p) {
    final text = p.stereotype
        ?.replaceAll(RegExp(r'^<<|>>$'), '')
        .replaceFirst(RegExp(r'^\s*\(\s*.\s*,[^)]*\)'), '')
        .trim();
    if (text == null || text.isEmpty) return null;
    return _guillemets ? '«$text»' : '<<$text>>';
  }

  _Column _column(Participant p) {
    final name = p.kind.name;
    final tag = p.stereotype?.toLowerCase().trim();
    var font = _font([
      name,
      if (tag != null) 'participant<<$tag>>',
    ], p.kind == ParticipantKind.participant ? 'participant' : name, _base(14));
    if (d.skinparams['sequenceparticipant']?.toLowerCase() == 'underline') {
      font = font.copyWith(decoration: TextDecoration.underline);
    }
    final label = p.body == null
        ? null
        : TextBlock([for (final l in p.body!) (l, font)], measurer,
            strict: true);
    final plain = _plainLabel(p, font);
    final text =
        label ?? (p.labelSections == null ? plain : _sectionBlock(p, font));
    var size = text.size;
    if (p.spot != null) {
      size = Size(size.width + 2 * _spotRadius + 6, size.height);
    }
    final (width, height) = switch (p.kind) {
      ParticipantKind.participant => (
          size.width + 2 * _padding,
          size.height + 2 * _padding
        ),
      ParticipantKind.actor => switch (d.actorStyle?.toLowerCase()) {
          'awesome' => (math.max(size.width, 55.0), size.height + 61),
          'hollow' => (math.max(size.width, 26.0), size.height + 33),
          _ => (math.max(size.width, 27.0), size.height + 60),
        },
      ParticipantKind.boundary => (
          math.max(size.width, 49.0),
          size.height + 32
        ),
      ParticipantKind.control || ParticipantKind.entity => (
          math.max(size.width, 32.0),
          size.height + 32
        ),
      ParticipantKind.database => (
          math.max(size.width, 36.0),
          size.height + 46
        ),
      ParticipantKind.collections => (size.width + 18, size.height + 18),
      ParticipantKind.queue => (size.width + 20, size.height + 10),
    };
    final shadow = _shadow(name);
    final (wider, higher) = switch (p.kind) {
      ParticipantKind.participant || ParticipantKind.collections => (1, 1),
      ParticipantKind.actor => (0, 1),
      ParticipantKind.queue => (1, 0),
      _ => (0, 0),
    };
    return _Column(
        p, text, font, width + wider * shadow, height + higher * shadow,
        shadow: shadow);
  }

  /// A font style for the participant also replaces the italics of its
  /// stereotype.
  bool _hasLook(Participant p) => _param('${p.kind.name}fontstyle') != null;

  String _labelOf(Participant p) {
    final stereotype = _stereotype(p);
    return [
      if (stereotype != null) _hasLook(p) ? stereotype : '//$stereotype//',
      p.label.replaceAll(r'\n', '\n'),
    ].join('\n');
  }

  TextBlock _plainLabel(Participant p, TextStyle font) {
    final stereotypeFont = _font(['participantstereotype'], 'stereotype', font);
    final stereotype = _stereotype(p);
    return TextBlock([
      if (stereotype != null)
        (_hasLook(p) ? stereotype : '//$stereotype//', stereotypeFont),
      for (final line in p.label.replaceAll(r'\n', '\n').split('\n'))
        (line, font),
    ], measurer, strict: true);
  }

  TextBlock _sectionBlock(Participant p, TextStyle font) => TextBlock([
        for (final (i, section) in p.labelSections!.indexed) ...[
          if (i > 0) ('----', font),
          for (final line in section.lines)
            (
              switch (line.style) {
                ParticipantLabelStyle.title => '=${line.text}',
                ParticipantLabelStyle.code => '""${line.text}""',
                ParticipantLabelStyle.normal => line.text,
              },
              font
            ),
        ],
      ], measurer);

  void _drawParticipant(List<SceneShape> out, _Column c, double top,
      {required bool foot}) {
    final p = c.participant;
    final isBox = p.kind == ParticipantKind.participant;
    final selector = isBox ? 'participant' : p.kind.name;
    final tag = p.stereotype?.toLowerCase().trim();
    final skin = d.decorations.skin;
    final fill = p.color ??
        _color([
          if (tag != null) '${selector}backgroundcolor<<$tag>>',
          '${selector}backgroundcolor',
        ], selector, 'BackgroundColor') ??
        (isBox ? skin.participantBackgroundColor : null) ??
        const Color(0xFFE2E2F0);
    final stroke = _color([
          if (tag != null) '${selector}bordercolor<<$tag>>',
          '${selector}bordercolor',
        ], selector, 'LineColor') ??
        (isBox ? skin.participantBorderColor : null) ??
        _ink;
    final width = _number(['sequenceparticipantborderthickness'], selector,
            'LineThickness') ??
        0.5;
    final rect = switch (p.kind) {
      ParticipantKind.participant ||
      ParticipantKind.collections =>
        Rect.fromLTWH(c.left, top, c.width - c.shadow, c.height - c.shadow),
      ParticipantKind.queue =>
        Rect.fromLTWH(c.left, top, c.width - c.shadow, c.height),
      _ => Rect.fromLTWH(c.left, top, c.width, c.height),
    };
    if (!isBox) {
      out.add(SceneSymbol(
        rect: rect,
        label: _labelOf(p),
        labelStyle: c.style,
        kind: p.kind,
        shadow: c.shadow,
        fill: fill,
        stroke: stroke,
        strokeWidth: width,
        style: d.actorStyle,
        labelOnTop: foot,
      ));
      return;
    }
    // A label without separators and spots can be drawn by the box itself.
    final simple = p.spot == null &&
        p.body == null &&
        p.labelSections == null &&
        c.text.lines.every((l) =>
            l.rule == null &&
            l.scene == null &&
            l.marker == null &&
            l.style == c.style);
    out.add(SceneBox(
      rect: rect,
      label: simple ? _labelOf(p) : null,
      textStyle: c.style,
      shadow: c.shadow,
      fill: fill,
      stroke: stroke,
      strokeWidth: width,
      cornerRadius: _corner,
    ));
    if (simple) return;
    var origin = rect.topLeft.translate(_padding, _padding);
    if (p.spot case final letter?) {
      out.add(SceneSpot(
        center: rect.topLeft
            .translate(_padding + _spotRadius, _padding + _spotRadius),
        radius: _spotRadius,
        fontSize: _spotFontSize,
        letter: letter,
        fill: p.spotColor ?? const Color(0xFFADD1B2),
        ink: style.color('sequenceDiagram', 'spotClass', 'FontColor') ?? _black,
      ));
      origin = origin.translate(2 * _spotRadius + 6, 0);
    }
    c.text.paint(out, origin,
        centered: true, span: (rect.left, rect.right), ink: stroke);
  }

  // --- Columns -------------------------------------------------------------

  int _index(_Column c) => _order.indexOf(c);

  void _place() {
    // How many boxes start before and end after every participant.
    final starts = <String, int>{}, ends = <String, int>{};
    final spans = <(int, int, double)>[];
    void visit(ParticipantBox b) {
      final at = [
        for (final p in b.allParticipants())
          if (_columns[p.alias] case final c?) _index(c)
      ];
      if (at.isEmpty) return;
      final first = at.reduce(math.min), last = at.reduce(math.max);
      final a = _order[first].participant.alias;
      final z = _order[last].participant.alias;
      starts[a] = (starts[a] ?? 0) + 1;
      ends[z] = (ends[z] ?? 0) + 1;
      final title = b.label.isEmpty
          ? 0.0
          : _block(b.label, _boxText).size.width + 16 + 10 * (last - first);
      spans.add((first, last, title));
      b.children.forEach(visit);
    }

    _boxes.forEach(visit);
    // A title wider than the box spreads evenly on both sides.
    final before = List.filled(_order.length, 0.0);
    final after = List.filled(_order.length, 0.0);
    void solve() {
      for (final (i, c) in _order.indexed) {
        final alias = c.participant.alias;
        final half = c.width / 2 + c.extraLeft + before[i];
        final opens = (starts[alias] ?? 0) > 0;
        var start = _margin + _room(c) + (opens ? 10 + _boxPadding : 0);
        if (i > 0) {
          final previous = _order[i - 1];
          final ended = (ends[previous.participant.alias] ?? 0) > 0;
          start = previous.right +
              previous.extraRight +
              after[i - 1] +
              (ended
                  ? 20 + 2 * _boxPadding
                  : _gap + (opens ? _boxPadding : 0)) +
              _room(previous) +
              _room(c);
        }
        c.x = start + half;
        for (final (from, to, distance) in _needs) {
          if (to == i) c.x = math.max(c.x, _order[from].x + distance);
        }
      }
    }

    solve();
    for (final (first, last, title) in spans.reversed) {
      final width = _order[last].right +
          _order[last].extraRight +
          after[last] -
          _order[first].left +
          _order[first].extraLeft +
          before[first];
      if (title <= width) continue;
      before[first] += (title - width) / 2;
      after[last] += (title - width) / 2;
      solve();
    }
    for (final (i, c) in _order.indexed) {
      _pad[c] = (before[i] + c.extraLeft, after[i] + c.extraRight);
    }
  }

  final _pad = <_Column, (double, double)>{};

  // --- Assembly ------------------------------------------------------------

  /// The pages with their titles.
  List<(Scene, String?)> build() {
    final background = d.decorations.skin.backgroundColor ??
        style.color('document', '', 'BackgroundColor');
    if (_order.isEmpty) {
      return [
        (Scene(size: Size.zero, shapes: const [], background: background), null)
      ];
    }
    final boxDepth = _boxes.fold(0, (n, b) => math.max(n, _depth(b)));
    final titleHeight = _block('X', _boxText).size.height + 4;
    final top = _margin + (boxDepth == 0 ? 0 : boxDepth * (titleHeight + 1));
    final headHeight = _order.fold(0.0, (h, c) => math.max(h, c.height));

    void reset() {
      _behind.clear();
      _frames.clear();
      _front.clear();
      _bars.clear();
      _delays.clear();
      _marks.clear();
      _extent = _Extent();
      _wide = [];
      _breaks.clear();
      _pendingCreate = {};
      _y = top + headHeight + 13;
      _row = null;
      _level = _openLevel = null;
      for (final c in _order) {
        c
          ..start = top + headHeight + 1
          ..end = null
          ..createdAt = null
          ..past.clear()
          ..bars.clear();
      }
    }

    _place();
    // The second time, frames and notes know where the participants stand.
    for (var i = 0; i < 2; i++) {
      reset();
      _needs.clear();
      for (final c in _order) {
        c.extraLeft = c.extraRight = 0;
      }
      _walk(d.events);
      _place();
    }
    reset();
    _walk(d.events);

    final foot = _y + 6;
    for (final c in _order) {
      while (c.bars.isNotEmpty) {
        _closeBar(c, c.end ?? foot);
      }
    }
    final hideFoot = d.hideFootbox || _strict;
    final footHeight = hideFoot ? 0.0 : headHeight;

    // Borders.
    // The height is that of the title; the lower edge depends on the page.
    final boxRects = <(ParticipantBox, Rect)>[];
    void frame(ParticipantBox b, int depth) {
      final members = [
        for (final p in b.allParticipants())
          if (_columns[p.alias] case final c?) c
      ];
      if (members.isEmpty) return;
      final left =
          members.map((c) => c.left - _pad[c]!.$1 - _room(c)).reduce(math.min) -
              4;
      final right = members
              .map((c) => c.right + _pad[c]!.$2 + _room(c))
              .reduce(math.max) +
          4;
      final rect = Rect.fromLTRB(left, 11 + depth * (titleHeight + 1), right,
          11 + (depth + 1) * (titleHeight + 1));
      boxRects.add((b, rect));
      _extent.add(left - 6 - _boxPadding, right + 6);
      for (final child in b.children) {
        frame(child, depth + 1);
      }
    }

    for (final b in _boxes) {
      frame(b, 0);
    }
    for (final c in _order) {
      _extent.add(c.left - _room(c), c.right + _room(c));
    }
    for (final width in _wide) {
      final missing = width - (_extent.right - _extent.left);
      if (missing > 0) {
        _extent.add(_extent.left - missing / 2, _extent.right + missing / 2);
      }
    }
    final left = _extent.left, right = _extent.right;

    final shift = _margin - left;
    final body = top + headHeight + 1;

    /// What lies between [from] and [to], the page having its foot at [foot].
    Scene page(double from, double to, double foot) {
      final whole = _breaks.isEmpty;
      final up = from - body;
      final out = <SceneShape>[];
      void part(void Function(List<SceneShape> out) draw) {
        if (whole) return draw(out);
        final shapes = <SceneShape>[];
        draw(shapes);
        final area = Rect.fromLTRB(left - 20, from, right + 20, to);
        for (final shape in shapes) {
          final (first, last) = _heights(shape);
          if (last < from || first > to) continue;
          final inside = first >= from && last <= to;
          out.add(translateShape(
              inside ? shape : SceneClip(rect: area, shape: shape), 0, -up));
        }
      }

      for (final (b, head) in boxRects) {
        final rect = Rect.fromLTRB(
            head.left, head.top, head.right, foot - up + footHeight + 7);
        out.add(SceneBox(
          rect: rect,
          textStyle: _boxText,
          fill: b.color ??
              _color(
                  ['sequenceboxbackgroundcolor'], 'box', 'BackgroundColor') ??
              const Color(0xFFDDDDDD),
          stroke:
              _color(['sequenceboxbordercolor'], 'box', 'LineColor') ?? _ink,
          strokeWidth: _number(const [], 'box', 'LineThickness') ?? 0.5,
          cornerRadius: _round('box'),
        ));
        if (b.label.isEmpty) continue;
        final title = _block(b.label, _boxText);
        title.paint(
            out, Offset(rect.center.dx - title.size.width / 2, rect.top),
            centered: true);
      }
      part((out) {
        for (final draw in _behind) {
          draw(out, left, right);
        }
        for (final c in _order) {
          _lifeLine(out, c, whole ? foot : _foot);
        }
        for (final (_, draw) in _bars) {
          draw(out, left, right);
        }
      });
      for (final c in _order) {
        final head = top + headHeight - c.height;
        final lives = [
          for (final (_, end, created) in c.past) (end, created),
          (c.end, c.createdAt),
        ];
        // Those created later have no head at the top of any page.
        if (lives.first.$2 == null) {
          _drawParticipant(out, c, head, foot: false);
        }
        part((out) {
          for (final (i, (end, created)) in lives.indexed) {
            if (created != null || i > 0) {
              _drawParticipant(out, c, created ?? head, foot: false);
            }
            if (end != null && i < lives.length - 1) {
              _drawEnd(out, Offset(c.x, end));
            }
          }
        });
        if (!hideFoot) _drawParticipant(out, c, foot - up, foot: true);
        part((out) {
          if (c.end case final y?) _drawEnd(out, Offset(c.x, y));
        });
      }
      part((out) {
        for (final draw in _frames.followedBy(_front)) {
          draw(out, left, right);
        }
      });
      return Scene(
        size: Size(
          (right + shift + _margin).ceilToDouble(),
          (foot - up + footHeight + 11 + (boxRects.isEmpty ? 0 : 10))
              .ceilToDouble(),
        ),
        shapes: [for (final shape in out) translateShape(shape, shift, 0)],
        background: background,
      );
    }

    _foot = foot;
    // Inner bars overlap the ones they are nested in.
    _bars.sort((a, b) => a.$1.compareTo(b.$1));
    return [
      for (var i = 0; i <= _breaks.length; i++)
        (
          page(
            i == 0 ? body : _breaks[i - 1].$1 - 10,
            i == _breaks.length ? foot : _breaks[i].$1 + 11,
            i == _breaks.length ? foot : _breaks[i].$1 + 11,
          ),
          i == 0 ? null : _breaks[i - 1].$2,
        ),
    ];
  }

  /// The foot of the last page.
  double _foot = 0;

  /// Upper and lower end of [shape].
  (double, double) _heights(SceneShape shape) {
    (double, double) of(Rect r) => (r.top, r.bottom);
    return switch (shape) {
      SceneBox(:final rect) ||
      SceneNote(:final rect) ||
      SceneSymbol(:final rect) ||
      SceneEllipse(:final rect) ||
      SceneDiamond(:final rect) ||
      SceneTriangle(:final rect) ||
      SceneRoundedBox(:final rect) ||
      SceneClip(:final rect) =>
        of(rect),
      SceneText(:final offset, :final text, :final textStyle) => (
          offset.dy,
          offset.dy + measurer.measure(text, textStyle).height
        ),
      SceneCircle(:final center, :final radius) ||
      SceneSpot(:final center, :final radius) =>
        (center.dy - radius, center.dy + radius),
      SceneLine(:final from, :final to) => (
          math.min(from.dy, to.dy),
          math.max(from.dy, to.dy)
        ),
      ScenePath(:final path) => of(path.getBounds()),
      ScenePolygon(:final points) => (
          points.map((p) => p.dy).reduce(math.min),
          points.map((p) => p.dy).reduce(math.max)
        ),
    };
  }

  static int _depth(ParticipantBox b) =>
      1 + b.children.fold(0, (n, c) => math.max(n, _depth(c)));

  void _lifeLine(List<SceneShape> out, _Column c, double foot) {
    final stroke =
        _color(['sequencelifelinebordercolor'], 'lifeLine', 'LineColor') ??
            _ink;
    final solid =
        style.value('sequenceDiagram', 'lifeLine', 'LineStyle') == '0';
    final width = _number(
            ['sequencelifelineborderthickness'], 'lifeLine', 'LineThickness') ??
        0.5;
    void line(double from, double to, (double, double)? dash) {
      if (to <= from) return;
      out.add(SceneLine(
        from: Offset(c.x, from),
        to: Offset(c.x, to),
        head: null,
        dashed: dash != null,
        dash: dash ?? (5, 5),
        stroke: stroke,
        strokeWidth: width,
      ));
    }

    for (final (start, end, _) in [...c.past, (c.start, c.end ?? foot, null)]) {
      var y = start;
      for (final (from, to) in _delays) {
        if (from < y || to > end) continue;
        line(y, from, solid ? null : (5, 5));
        line(from, to, (1, 4));
        y = to;
      }
      line(y, end, solid ? null : (5, 5));
    }
  }

  void _drawEnd(List<SceneShape> out, Offset at) {
    for (final slope in [1.0, -1.0]) {
      out.add(SceneLine(
        from: at.translate(-9, -9 * slope),
        to: at.translate(9, 9 * slope),
        head: null,
        stroke: _destroyColor,
        strokeWidth: 2,
      ));
    }
  }

  // --- Events --------------------------------------------------------------

  void _walk(List<SequenceEvent> events) {
    for (final (i, event) in events.indexed) {
      switch (event) {
        case Message():
          final note = i + 1 < events.length ? _attached(events, i) : null;
          _message(event, _effects(events, i), note);
        case Note():
          if (_isAttached(events, i)) continue;
          _note(event);
        case Activate():
          final c = _columns[event.participant];
          if (c == null) continue;
          c.bars.add((_openLevel ?? _y - 4, event.color));
        case Deactivate():
          final c = _columns[event.participant];
          if (c == null || c.bars.isEmpty) continue;
          _closeBar(c, _level ?? _y - 4);
        case Create():
          // Created by the message in front of it, or by the next one.
          final c = _columns[event.participant];
          if (c != null && _creating != event.participant) {
            _pendingCreate.add(event.participant);
          }
        case Destroy():
          final c = _columns[event.participant];
          if (c == null) continue;
          final y = _level ?? _y + 5;
          c.end = y;
          while (c.bars.isNotEmpty) {
            _closeBar(c, y);
          }
          if (_level == null) _y += 14;
        case Separator():
          _separator(event);
        case RefBox():
          _ref(event);
        case Group():
          _group(event);
        case DurationArrow():
          _durationArrow(event);
        case NewPage():
          final y = _y + 6;
          _breaks.add((y, event.title));
          _front.add((out, left, right) => out.add(SceneLine(
                from: Offset(left, y),
                to: Offset(right, y),
                head: null,
                dashed: true,
                dash: (2, 2),
                strokeWidth: 0.5,
              )));
          _y = y + 15;
          _row = null;
          _level = _openLevel = null;
      }
    }
  }

  /// Events that take effect on the arrow of the message at [i].
  Iterable<SequenceEvent> _effects(List<SequenceEvent> events, int i) =>
      events.skip(i + 1).where((e) => e is! Note).takeWhile((e) =>
          e is Activate || e is Deactivate || e is Create || e is Destroy);

  /// A note without participant belongs to the message before it.
  bool _isAttached(List<SequenceEvent> events, int i) {
    final note = events[i];
    if (note is! Note || note.participants.isNotEmpty) return false;
    while (--i >= 0) {
      if (events[i] is Message) return true;
      if (events[i] case Note(:final participants) when participants.isEmpty) {
        continue;
      }
      if (events[i] is! Activate &&
          events[i] is! Deactivate &&
          events[i] is! Create &&
          events[i] is! Destroy) {
        return false;
      }
    }
    return false;
  }

  List<Note> _attached(List<SequenceEvent> events, int i) => [
        for (var n = i + 1; n < events.length && events[n] is! Message; n++)
          if (_isAttached(events, n)) events[n] as Note
      ];

  void _closeBar(_Column c, double to) {
    final (from, color) = c.bars.removeLast();
    final level = c.bars.length;
    final x = c.x - _barWidth / 2 + level * _barStep;
    final rect = Rect.fromLTRB(x, from, x + _barWidth, math.max(from, to));
    _bars.add((
      level,
      (out, _, __) => out.add(SceneBox(
            rect: rect,
            textStyle: _messageText,
            shadow: _shadow('lifeline'),
            fill: color ?? _barFill,
            stroke: _barStroke,
            strokeWidth: _number(const [], 'activation', 'LineThickness') ?? 1,
          ))
    ));
  }

  /// Where an arrow meets the life line with [bars] activations.
  double _side(_Column c, int bars, {required bool onRight}) => bars == 0
      ? c.x
      : onRight
          ? c.x + bars * _barStep
          : c.x - _barStep;

  // --- Messages ------------------------------------------------------------

  TextBlock? _messageLabel(Message m) {
    var text = m.label;
    if (text == null || text.isEmpty) return null;
    final number = m.number;
    if (number != null && text.startsWith(number)) {
      text = '<b>$number</b>${text.substring(number.length)}';
    }
    if (_guillemets) {
      text = text.replaceAllMapped(RegExp(r'<<([^<>]+)>>'), (m) => '«${m[1]}»');
    }
    final max = double.tryParse(d.skinparams['maxmessagesize'] ??
        d.skinparams['wrapwidth'] ??
        style.value('sequenceDiagram', 'arrow', 'MaximumWidth') ??
        '');
    return _block(text, _messageText, maxWidth: max);
  }

  void _message(Message m, Iterable<SequenceEvent> effects, List<Note>? notes) {
    final from = m.fromExternal == null ? _columns[m.from] : null;
    final to = m.toExternal == null ? _columns[m.to] : null;
    if (from == null && to == null) return;
    final row = m.synchronized ? _row : null;
    final below = _y;
    if (row != null) _y = row;
    final start = _y;
    final label = _messageLabel(m);
    final textHeight = label?.size.height ?? 0;
    final textWidth = label?.size.width ?? 0;
    final y = _y + textHeight + 2;

    // Activations change with the arrow: at its tail they still are what
    // they were, at its head they already are what they will be.
    int bars(_Column? c, {required bool after}) {
      if (c == null) return 0;
      var n = c.bars.length;
      if (!after) return n;
      for (final e in effects) {
        if (e is Activate && e.participant == c.participant.alias) n++;
        if (e is Deactivate && e.participant == c.participant.alias) n--;
      }
      return math.max(n, 0);
    }

    final self = from != null && identical(from, to);
    final created = effects.any((e) => e is Create && e.participant == m.to) ||
            _pendingCreate.contains(m.to)
        ? to
        : null;
    _pendingCreate.remove(m.to);
    _creating = created == null ? null : m.to;
    final draw = _ArrowPainter(this, m);
    var bottom = y + 12;
    var noteLeft = 0.0, noteRight = 0.0;
    var end = y;
    if (self) {
      final before = bars(from, after: false), after = bars(from, after: true);
      final onLeft = m.direction == MessageDirection.backward;
      end = y + _selfHeight;
      bottom = end + 12;
      final x1 = _side(from, before, onRight: !onLeft);
      final x2 = _side(from, after, onRight: !onLeft);
      final width = math.max(_selfWidth, textWidth + 14);
      if (onLeft) {
        final edge = x1 - _selfWidth;
        if (!m.hidden) {
          draw.self(Offset(x1 - 1, y), edge, Offset(x2, end), toRight: true);
          _text(
              label, Offset(x1 - math.max(_selfWidth + 1, textWidth + 8), _y));
        }
        _extent.add(x1 - width - 8, from.x);
        noteLeft = x1 - width - 8;
        noteRight = from.x + bars(from, after: true) * _barStep;
        if (_index(from) > 0) {
          _needs.add((_index(from) - 1, _index(from), from.x - x1 + width + 8));
        }
      } else {
        final edge = math.max(x1, x2) + _selfWidth;
        if (!m.hidden) {
          draw.self(Offset(x1, y), edge, Offset(x2, end), toRight: false);
          _text(label, Offset(math.max(x1, x2) + 7, _y));
        }
        final right = math.max(edge + 8, math.max(x1, x2) + width + 8);
        _extent.add(from.x, right);
        noteLeft = from.x;
        noteRight = math.max(edge + 8, math.max(x1, x2) + textWidth + 14);
        if (_index(from) + 1 < _order.length) {
          _needs.add((_index(from), _index(from) + 1, right - from.x));
        }
      }
    } else {
      // The ends from left to right.
      final reversed =
          to != null && from != null && _index(from) > _index(to) ||
              from == null && m.fromExternal == MessageExternal.toEdge ||
              to == null &&
                  (m.toExternal == MessageExternal.fromEdge ||
                      m.toExternal == MessageExternal.fromShort);
      final leftColumn = reversed ? to : from;
      final rightColumn = reversed ? from : to;
      final backward = m.direction == MessageDirection.backward;
      // The head is at the target, `<-` puts it at the source.
      final headLeft = m.direction == MessageDirection.bidirectional ||
          (reversed != backward);
      final headRight = m.direction == MessageDirection.bidirectional ||
          (reversed == backward);
      final leftBars = bars(leftColumn, after: headLeft);
      final rightBars = bars(rightColumn, after: headRight);
      final distance = textWidth + _labelRoom + (rightBars > 0 ? _barStep : 0);
      double x1, x2;
      _Reach? stretch;
      if (leftColumn == null) {
        final target = rightColumn!;
        x2 = created == null
            ? _side(target, rightBars, onRight: false)
            : target.left;
        x1 = x2 - textWidth - _labelRoom;
        final edge = m.fromExternal == MessageExternal.fromEdge ||
            m.toExternal == MessageExternal.fromEdge ||
            m.toExternal == MessageExternal.toEdge;
        if (edge) stretch = _Reach.left;
        _extent.add(x1, x2);
      } else if (rightColumn == null) {
        x1 = _side(leftColumn, leftBars, onRight: true);
        x2 = x1 + textWidth + _labelRoom;
        final edge = m.toExternal == MessageExternal.toEdge ||
            m.fromExternal == MessageExternal.toEdge;
        if (edge) stretch = _Reach.right;
        _extent.add(x1, x2);
      } else {
        x1 = _side(leftColumn, leftBars, onRight: true);
        x2 = _side(rightColumn, rightBars, onRight: false);
        var needed = distance;
        if (created != null) {
          needed += created.width / 2;
          if (identical(created, rightColumn)) {
            x2 = created.left;
          } else {
            x1 = created.right;
          }
        }
        _needs.add((_index(leftColumn), _index(rightColumn), needed));
        _extent.add(leftColumn.x, rightColumn.x);
      }
      final near = leftColumn ?? rightColumn!, far = rightColumn ?? near;
      noteLeft = near.x - (leftBars > 0 ? _barStep : 0);
      noteRight = far.x + rightBars * _barStep;
      final slope = (m.duration ?? 0).toDouble();
      end = y + slope;
      // An arrow going down to the left takes its height twice.
      bottom = end + 12 + (headLeft && !headRight ? slope : 0);
      if (!m.hidden) {
        final row = _y;
        final yLeft = headLeft && !headRight ? end : y;
        final yRight = headRight ? end : y;
        final share = _align([
          'sequencemessagealign',
          'sequencemessagealignment',
        ], 'arrow', -1);
        final byDirection = d.skinparams['sequencemessagealign']?.toLowerCase();
        _front.add((out, left, right) {
          final a = stretch == _Reach.left ? left : x1;
          final b = stretch == _Reach.right ? right : x2;
          draw.straight(out, Offset(a, yLeft), Offset(b, yRight),
              headLeft: headLeft, headRight: headRight, reversed: reversed);
          if (label == null) return;
          final from = a + (headLeft ? 17 : 7);
          final to = b - (headRight ? 17 : 7) - textWidth;
          final at = switch (byDirection) {
            'direction' => headRight ? 0.0 : 1.0,
            'reversedirection' => headRight ? 1.0 : 0.0,
            _ => share >= 0
                ? share
                : stretch == _Reach.left
                    ? 1.0
                    : 0.0,
          };
          final x =
              at == 0.5 ? (a + b - textWidth) / 2 : from + (to - from) * at;
          label.paint(out, Offset(x, row),
              align: at, ink: _messageText.color ?? _black);
        });
      }
    }
    if (m.anchor case final name?) {
      _marks[name] = (
        from != null && to != null ? (from.x + to.x) / 2 : (from ?? to)!.x,
        y
      );
    }
    if (created != null) {
      final top = y - (label == null ? 15.244 : textHeight + 6);
      if (created.createdAt != null || created.end != null) {
        created.past.add((
          created.start,
          created.end ?? top,
          created.createdAt,
        ));
      }
      created
        ..createdAt = top
        ..end = null
        ..start = top + created.height + 1;
      noteRight = math.max(noteRight, created.right);
      bottom = math.max(bottom, top + created.height + 5);
    }
    for (final note in notes ?? const <Note>[]) {
      bottom = math.max(
          bottom,
          _drawNote(note, start,
              left: noteLeft - 5,
              right: noteRight + 5,
              onLeft: from != null && to != null
                  ? null
                  // Never on the arrow to the border of the diagram.
                  : m.fromExternal == null));
    }
    _y = math.max(bottom, row == null ? 0 : below);
    _row = start;
    _level = y;
    _openLevel = end;
  }

  void _text(TextBlock? block, Offset at) {
    if (block == null) return;
    _front.add((out, _, __) =>
        block.paint(out, at, ink: _messageText.color ?? _black));
  }

  void _durationArrow(DurationArrow e) {
    final a = _marks[e.from], b = _marks[e.to];
    if (a == null || b == null) return;
    final x = a.$1;
    final top = math.min(a.$2, b.$2) + 2, bottom = math.max(a.$2, b.$2) - 2;
    final label = e.label == null || e.label!.isEmpty
        ? null
        : _block(e.label!, _messageText);
    _extent.add(x - 4, x + 4 + (label?.size.width ?? 0));
    _front.add((out, _, __) {
      _head(out, Offset(x, top), const Offset(0, -1), _arrowColor);
      _head(out, Offset(x, bottom), const Offset(0, 1), _arrowColor);
      out.add(SceneLine(
        from: Offset(x, top),
        to: Offset(x, bottom),
        head: null,
        stroke: _arrowColor,
      ));
      label?.paint(out, Offset(x + 4, (top + bottom - label.size.height) / 2));
    });
  }

  // --- Notes ---------------------------------------------------------------

  void _note(Note note) {
    final columns = [
      for (final alias in note.participants)
        if (_columns[alias] case final c?) c
    ];
    // Without participants, such a note stands beside the whole diagram.
    if (columns.isEmpty) {
      columns.addAll(note.position == NotePosition.rightOf
          ? [_order.last]
          : note.position == NotePosition.leftOf
              ? [_order.first]
              : _order);
    }
    final row = note.parallel ? _row : null;
    final below = _y;
    if (row != null) _y = row;
    final start = _y;
    final first = columns.reduce((a, b) => a.x <= b.x ? a : b);
    final last = columns.reduce((a, b) => a.x >= b.x ? a : b);
    final bottom = switch (note.position) {
      NotePosition.leftOf =>
        _drawNote(note, start, left: first.x - 5, at: first),
      NotePosition.rightOf => _drawNote(note, start,
          right: last.x + last.bars.length * _barStep + 5, at: last),
      NotePosition.over => _drawNote(note, start,
          center: (first.x + last.x) / 2,
          minWidth: identical(first, last) ? 0 : last.right - first.left - 10,
          at: identical(first, last) ? first : null),
    };
    _y = math.max(bottom, row == null ? 0 : below);
    _row = start;
    _level = _openLevel = null;
  }

  /// Draws [note] in the row at [y] and returns where the next row starts.
  double _drawNote(Note note, double y,
      {double left = 0,
      double right = 0,
      double? center,
      double minWidth = 0,
      bool? onLeft,
      _Column? at}) {
    final hexagon = note.shape == NoteShape.hexagon;
    final max = double.tryParse(d.skinparams['wrapwidth'] ??
        style.value('sequenceDiagram', 'note', 'MaximumWidth') ??
        '');
    final text = _block(note.text, _noteText, maxWidth: max, strict: false);
    final (padX, padY, extra) = hexagon
        ? (12.0, 4.0, 24.0)
        : note.plain
            ? (4.0, 4.0, 8.0)
            : (6.0, 5.0, 21.0);
    final shadow = _shadow('note');
    // Plain and hexagonal notes leave no room for their shadow.
    final room = hexagon || note.plain ? 0.0 : shadow;
    final needed = text.size.width + extra + room;
    final width = math.max(needed, minWidth);
    final height = text.size.height + 2 * padY;
    final x = center != null
        ? center - width / 2
        : onLeft ?? note.position == NotePosition.leftOf
            ? left - width
            : right;
    _extent.add(x - 5, x + width + 5);
    if (at != null) _makeRoom(at, x - 5, x + width + 5);
    final rect = Rect.fromLTWH(
        x,
        y + 1,
        (width > needed ? width : width - room).floorToDouble(),
        height.floorToDouble());
    final fill = note.color ??
        _color(['notebackgroundcolor'], 'note', 'BackgroundColor') ??
        d.decorations.skin.noteBackgroundColor ??
        const Color(0xFFFEFFDD);
    final stroke = _color(['notebordercolor'], 'note', 'LineColor') ??
        d.decorations.skin.noteBorderColor ??
        _ink;
    final stroked = _number(['noteborderthickness'], 'note', 'LineThickness');
    final align = _align([
      'notetextalignment',
      'defaulttextalignment',
    ], 'note', minWidth > needed ? 0.5 : 0);
    _front.add((out, _, __) {
      if (hexagon) {
        final middle = rect.center.dy;
        out.add(ScenePath(
          path: Path()
            ..moveTo(rect.left + 10, rect.top)
            ..lineTo(rect.right - 10, rect.top)
            ..lineTo(rect.right, middle)
            ..lineTo(rect.right - 10, rect.bottom)
            ..lineTo(rect.left + 10, rect.bottom)
            ..lineTo(rect.left, middle)
            ..close(),
          shadow: shadow,
          fill: fill,
          stroke: stroke,
          strokeWidth: stroked ?? 0.5,
        ));
      } else if (note.plain) {
        out.add(SceneBox(
          rect: rect,
          textStyle: _noteText,
          shadow: shadow,
          fill: fill,
          stroke: stroke,
          strokeWidth: stroked ?? 0.5,
        ));
      } else {
        out.add(SceneNote(
          rect: rect,
          text: '',
          textStyle: _noteText,
          shadow: shadow,
          fill: fill,
          stroke: stroke,
          strokeWidth: stroked ?? 0.5,
          foldSize: 10,
          cornerRadius: _round('note'),
        ));
      }
      final spare = width - needed;
      text.paint(out, Offset(rect.left + padX + spare * align, rect.top + padY),
          align: align, span: (rect.left + 1, rect.right), ink: stroke);
    });
    return y + height + room + 10;
  }

  /// A `box` is as wide as the notes in it, and whatever follows it stays
  /// clear of it with its own notes, too.
  void _makeRoom(_Column at, double left, double right) {
    final box = d.boxOf(at.participant.alias);
    if (box == null) {
      final i = _index(at);
      if (i > 0 && d.boxOf(_order[i - 1].participant.alias) != null) {
        at.extraLeft = math.max(at.extraLeft, at.left - left);
      }
      return;
    }
    final members = [
      for (final p in box.allParticipants())
        if (_columns[p.alias] case final c?) c
    ]..sort((a, b) => _index(a).compareTo(_index(b)));
    final first = members.first, last = members.last;
    first.extraLeft = math.max(first.extraLeft, first.left - left);
    last.extraRight = math.max(last.extraRight, right - last.right);
  }

  // --- Separators and references -------------------------------------------

  void _separator(Separator s) {
    _row = null;
    switch (s.kind) {
      case SeparatorKind.title:
        final title = s.label == null ? null : _block(s.label!, _dividerText);
        final height = title == null ? 8.0 : title.size.height + 8;
        final middle = _y + 6 + height / 2;
        final fill = _color(['sequencedividerbackgroundcolor'], 'separator',
                'BackgroundColor') ??
            const Color(0xFFEEEEEE);
        final stroke =
            _color(['sequencedividerbordercolor'], 'separator', 'LineColor') ??
                _black;
        if (title != null) _wide.add(title.size.width + 12);
        _front.add((out, left, right) {
          out.add(SceneBox(
            rect: Rect.fromLTRB(left, middle - 1, right, middle + 2),
            textStyle: _dividerText,
            shadow: _shadow('separator'),
            fill: fill,
            stroke: fill,
          ));
          for (final y in [middle - 1, middle + 2]) {
            out.add(SceneLine(
                from: Offset(left, y),
                to: Offset(right, y),
                head: null,
                stroke: stroke));
          }
          if (title == null) return;
          out.add(SceneBox(
            rect: Rect.fromCenter(
                center: Offset((left + right) / 2, middle),
                width: title.size.width + 12,
                height: height),
            label: s.label!.replaceAll(r'\n', '\n'),
            textStyle: _dividerText,
            shadow: _shadow('separator'),
            fill: fill,
            stroke: stroke,
            strokeWidth: _number(const [], 'separator', 'LineThickness') ?? 2,
            cornerRadius: _round('separator'),
          ));
        });
        _y += height + 20;
      case SeparatorKind.delay:
        _y += s.delayPixels ?? 25;
      case SeparatorKind.skip:
        final text = s.label == null ? null : _block(s.label!, _delayText);
        final height = 28 + (text?.size.height ?? 0);
        _delays.add((_y - 4, _y - 4 + height));
        if (text != null) {
          final at = Offset(
              (_order.first.x + _order.last.x - text.size.width) / 2, _y + 10);
          _extent.add(at.dx, at.dx + text.size.width);
          _front.add((out, _, __) => text.paint(out, at, centered: true));
        }
        _y += height;
      case SeparatorKind.dash:
        final y = _y;
        _front.add((out, left, right) => out.add(SceneLine(
              from: Offset(left, y),
              to: Offset(right, y),
              head: null,
              dashed: true,
            )));
        _y += 12;
    }
    _level = _openLevel = null;
  }

  void _ref(RefBox ref) {
    final columns = [
      for (final alias in ref.participants)
        if (_columns[alias] case final c?) c
    ];
    if (columns.isEmpty) return;
    final text = _block(ref.text, _refText);
    final title = _block('ref', _refHeaderText);
    final tab = Size((title.size.width + 44).floorToDouble(),
        (title.size.height + 2).floorToDouble());
    final left = columns.map((c) => c.left).reduce(math.min) + 2;
    final right = columns.map((c) => c.right).reduce(math.max) - 2;
    final width = [
      right - left,
      title.size.width + 45,
      text.size.width + 8,
    ].reduce(math.max);
    final rect = Rect.fromLTWH(
        left, _y - 4, width, tab.height + text.size.height + 8.31);
    final stroke =
        _color(['sequencereferencebordercolor'], 'reference', 'LineColor') ??
            _black;
    final fill = _color(['sequencereferencebackgroundcolor'], 'reference',
            'BackgroundColor') ??
        _clear;
    final tabFill = _color(['sequencereferenceheaderbackgroundcolor'],
            'referenceHeader', 'BackgroundColor') ??
        const Color(0xFFEEEEEE);
    final border = _number(const [], 'reference', 'LineThickness') ?? 1.5;
    _extent.add(rect.left - 2, rect.right + 2);
    _front.add((out, _, __) {
      out
        ..add(SceneBox(
          rect: rect,
          textStyle: _refText,
          shadow: _shadow('reference'),
          fill: fill,
          stroke: stroke,
          strokeWidth: border,
          cornerRadius: _round('reference'),
        ))
        ..add(_tab(
            rect.topLeft & tab,
            'ref',
            _refHeaderText,
            13,
            tabFill,
            _color(const [], 'referenceHeader', 'LineColor') ?? stroke,
            2,
            _round('reference')));
      final align = _align(['sequencereferencealign'], 'reference', 0.5);
      text.paint(
          out,
          Offset(rect.left + 4 + (width - 8 - text.size.width) * align,
              rect.top + tab.height + 4),
          align: align);
    });
    _y = rect.bottom + 9;
    _row = null;
    _level = _openLevel = null;
  }

  /// A tab with its lower right corner cut off.
  SceneShape _tab(Rect rect, String label, TextStyle font, double inset,
          Color fill, Color stroke, double width, double corner) =>
      SceneBox(
        rect: rect,
        label: label,
        textStyle: font,
        fill: fill,
        stroke: stroke,
        strokeWidth: width,
        notch: 10,
        cornerRadius: corner,
        labelInset: inset,
      );

  // --- Groups --------------------------------------------------------------

  void _group(Group g) {
    final outer = _extent;
    final content = _extent = _Extent();
    final top = _y;
    final stroke =
        _color(['sequencegroupbordercolor'], 'group', 'LineColor') ?? _black;
    final tabStroke = _color(const [], 'groupHeader', 'LineColor') ?? stroke;
    final strokeWidth =
        _number(['sequencegroupborderthickness'], 'group', 'LineThickness') ??
            1.5;
    final bodyFill = _color(
        ['sequencegroupbodybackgroundcolor'], 'group', 'BackgroundColor');
    final tabFill = g.tabColor ??
        _color(['sequencegroupbackgroundcolor'], 'groupHeader',
            'BackgroundColor') ??
        const Color(0xFFEEEEEE);
    final first = g.branches.first;
    final title = g.title ?? g.kind.name;
    final titleBlock = _block(title, _groupText);
    double? tabWidth;
    if (g.isPartition) {
      _y += titleBlock.size.height + 22;
    } else {
      tabWidth = titleBlock.size.width + 45;
      _y += titleBlock.size.height + 16;
    }
    // The condition of a named `group` is its title already.
    final condition = first.label == null || first.label == g.title
        ? null
        : _block('[${first.label}]', _conditionText);

    final splits = <(double, TextBlock?)>[];
    for (final (i, branch) in g.branches.indexed) {
      if (i > 0) {
        final label = branch.label == null || branch.label!.isEmpty
            ? null
            : _block('[${branch.label}]', _conditionText);
        splits.add((_y - 3, label));
        _y += 6 + (label?.size.height ?? 0);
      }
      _row = null;
      _level = _openLevel = null;
      _walk(branch.events);
    }
    final bottom = _y - 4;
    _y = bottom + 18;
    _row = null;
    _level = _openLevel = null;

    if (content.isEmpty) {
      final x = _order.first.left + 16;
      content.add(x, x);
    }
    final left = content.left - 16;
    var right = content.right + 16;
    if (tabWidth != null) {
      right = math.max(
          right,
          left +
              tabWidth +
              16 +
              (condition == null ? 0 : condition.size.width + 15));
    }
    for (final (_, label) in splits) {
      if (label != null) right = math.max(right, left + label.size.width + 21);
    }
    _extent = outer;
    if (g.isPartition) {
      outer.merge(content);
    } else {
      outer.add(left - 3, right + 9);
      final clearLeft = content.clearLeft - 16 - 9;
      final clearRight = math.max(content.clearRight + 16, right) + 9;
      outer.keepClear(clearLeft, clearRight);
      // The participants beside the frame stand clear of it.
      final inside = {
        for (final alias in SequenceDiagram(events: [g]).participantsInOrder())
          if (_columns[alias.alias] case final c?) _index(c)
      };
      if (inside.isNotEmpty) {
        final from = inside.reduce(math.min), to = inside.reduce(math.max);
        if (from > 0) {
          _needs.add((from - 1, from, _order[from].x - clearLeft));
        }
        if (to + 1 < _order.length) {
          _needs.add((to, to + 1, clearRight - _order[to].x));
        }
      }
    }

    (double, double) span(double l, double r) =>
        g.isPartition ? (l, r) : (left, right);
    // Outer frames are recorded after the ones inside them, but lie below.
    _behind.insert(0, (out, l, r) {
      final (x1, x2) = span(l, r);
      final corner = Radius.circular(_round('group'));
      final edges = [top, for (final (y, _) in splits) y, bottom];
      for (final (i, branch) in g.branches.indexed) {
        final fill = branch.bodyColor ??
            (i == 0 ? null : first.bodyColor) ??
            bodyFill ??
            (g.isPartition ? g.tabColor : null);
        if (fill == null) continue;
        if (corner == Radius.zero) {
          out.add(SceneBox(
            rect: Rect.fromLTRB(x1, edges[i], x2, edges[i + 1]),
            textStyle: _conditionText,
            fill: fill,
            stroke: fill,
          ));
          continue;
        }
        out.add(ScenePath(
          path: Path()
            ..addRRect(RRect.fromRectAndCorners(
              Rect.fromLTRB(x1, edges[i], x2, edges[i + 1]),
              topLeft: i == 0 ? corner : Radius.zero,
              topRight: i == 0 ? corner : Radius.zero,
              bottomLeft: i + 2 == edges.length ? corner : Radius.zero,
              bottomRight: i + 2 == edges.length ? corner : Radius.zero,
            )),
          fill: fill,
          stroke: fill,
        ));
      }
    });
    _frames.insert(0, (out, l, r) {
      final (x1, x2) = span(l, r);
      out.add(SceneBox(
        rect: Rect.fromLTRB(x1, top, x2, bottom),
        textStyle: _conditionText,
        shadow: _shadow('group'),
        fill: _clear,
        stroke: stroke,
        strokeWidth: strokeWidth,
        cornerRadius: _round('group'),
      ));
      if (tabWidth == null) {
        titleBlock.paint(
            out, Offset((x1 + x2 - titleBlock.size.width) / 2, top + 4),
            centered: true);
      } else {
        out.add(_tab(
            Rect.fromLTWH(x1, top, tabWidth, titleBlock.size.height + 2),
            title,
            _groupText,
            15,
            tabFill,
            tabStroke,
            strokeWidth,
            _round('group')));
        condition?.paint(out, Offset(x1 + tabWidth + 15, top + 2));
      }
      for (final (y, label) in splits) {
        out.add(SceneLine(
          from: Offset(x1, y),
          to: Offset(x2, y),
          head: null,
          dashed: true,
          dash: (2, 2),
          stroke: stroke,
        ));
        label?.paint(out, Offset(x1 + 5, y + 2));
      }
    });
  }

  /// A filled arrow head at [tip], pointing along [way].
  static void _head(List<SceneShape> out, Offset tip, Offset way, Color color,
      {HeadPart part = HeadPart.both, bool notch = true}) {
    final across = Offset(-way.dy, way.dx);
    // Upper and lower are meant on the screen, whatever the direction.
    final up = across.dy < 0 ? across : -across;
    final back = tip - way * 10;
    out.add(ScenePolygon(
      points: [
        tip,
        if (part != HeadPart.lower) back + up * 4,
        if (part != HeadPart.both) back else if (notch) tip - way * 6,
        if (part != HeadPart.upper) back - up * 4,
      ],
      closed: true,
      fill: color,
      stroke: color,
    ));
  }
}

enum _Reach { left, right }

/// Draws the line and the ends of one message.
class _ArrowPainter {
  final _SequenceBuilder b;
  final Message m;
  late final Color color = m.color ?? b._arrowColor;
  late final double width = m.thickness ?? b._arrowWidth;
  late final (double, double)? dash = m.dotted
      ? (1, 3)
      : m.lineStyle == LineStyle.dashed
          ? (2, 2)
          : null;

  _ArrowPainter(this.b, this.m);

  SceneLine _line(Offset from, Offset to,
          {ArrowHead? head, bool headAtFrom = false}) =>
      SceneLine(
        from: from,
        to: to,
        dashed: dash != null,
        dash: dash ?? (2, 2),
        head: head,
        headAtFrom: headAtFrom,
        stroke: color,
        strokeWidth: width,
      );

  bool get _thin =>
      m.thin || m.head == ArrowHead.open && m.headPart == HeadPart.both;

  EndpointDecoration? get _headMark => switch (m.head) {
        ArrowHead.openCircle => EndpointDecoration.openCircle,
        ArrowHead.cross => EndpointDecoration.cross,
        _ => null,
      };

  /// Finishes the end at [at], where the line arrives along [way]. Returns
  /// where the line stops, and the head it still has to draw there.
  (Offset, ArrowHead?) _end(List<SceneShape> out, Offset at, Offset way,
      {required bool head, required EndpointDecoration? mark}) {
    // PlantUML stays one pixel further away from the right life line.
    final gap = way.dx > 0 ? 2.0 : 1.0;
    if (mark == EndpointDecoration.cross) {
      final center = at - way * (gap + 11);
      for (final slope in [1.0, -1.0]) {
        out.add(SceneLine(
          from: center.translate(-5, -5 * slope),
          to: center.translate(5, 5 * slope),
          head: null,
          stroke: color,
          strokeWidth: 2,
        ));
      }
      return (center, null);
    }
    var tip = at - way * gap;
    if (mark == EndpointDecoration.openCircle) {
      out.add(ScenePath(
        path: Path()
          ..addOval(Rect.fromCircle(
              center: at.translate(-way.dx * 0.5, -0.75), radius: 4)),
        fill: const Color(0xFF000000),
        stroke: color,
        strokeWidth: 1.5,
      ));
      if (!head) return (at - way * 4.5, null);
      tip -= way * 5.5;
    }
    if (!head) return (way.dx > 0 ? at.translate(-1, 0) : at, null);
    if (_thin && m.headPart == HeadPart.both) return (tip, ArrowHead.open);
    if (_thin) {
      out.add(SceneLine(
        from: tip,
        to: tip - way * 10 + Offset(0, m.headPart == HeadPart.upper ? -4 : 4),
        head: null,
        stroke: color,
        strokeWidth: width,
      ));
      return (tip, null);
    }
    if (b._strict || m.headPart != HeadPart.both) {
      _SequenceBuilder._head(out, tip, way, color,
          part: m.headPart, notch: false);
      return (tip - way * 4, null);
    }
    return (tip, ArrowHead.filled);
  }

  /// [reversed] when the target is on the left.
  void straight(List<SceneShape> out, Offset a, Offset b,
      {required bool headLeft,
      required bool headRight,
      required bool reversed}) {
    final length = (b - a).distance;
    final way = length == 0 ? const Offset(1, 0) : (b - a) / length;
    final backward = m.direction == MessageDirection.backward;
    final markLeft = reversed != backward;
    final (left, leftHead) = _end(out, a, -way,
        head: headLeft, mark: markLeft ? _headMark : m.tailDecoration);
    final (right, rightHead) = _end(out, b, way,
        head: headRight, mark: markLeft ? m.tailDecoration : _headMark);
    out.add(_line(left, right,
        head: rightHead ?? leftHead, headAtFrom: rightHead == null));
    if (rightHead != null && leftHead != null) {
      // The other head of a line that has two.
      out.add(_line(left + way * 10, left, head: leftHead));
    }
  }

  /// A message to oneself, around the life line at [edge].
  void self(Offset from, double edge, Offset to, {required bool toRight}) {
    b._front.add((out, _, __) {
      final (tip, head) = _end(out, to, Offset(toRight ? 1 : -1, 0),
          head: true, mark: _headMark);
      out
        ..add(_line(from, Offset(edge, from.dy)))
        ..add(_line(Offset(edge, from.dy), Offset(edge, to.dy)))
        ..add(_line(Offset(edge, to.dy), tip, head: head));
    });
  }
}
