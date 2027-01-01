import 'package:flutter/painting.dart';

import '../text/style_block.dart';
import '../text/theme.dart';

sealed class Diagram {
  const Diagram();

  DiagramDecorations get decorations;

  /// How many pages `newpage` makes.
  int get pageCount => 1;
}

class DiagramDecorations {
  final String? title;
  final String? caption;
  final HeaderFooter? header;
  final HeaderFooter? footer;
  final Legend? legend;
  final SkinParams skin;

  /// Label of the frame around everything.
  final String? mainframe;

  /// `scale 2`, `scale 350 width`: factor, or size to scale to.
  final Scale? scale;

  /// Pictures for `<$name>` in texts.
  final Map<String, Sprite> sprites;

  /// Styles of `title`, `header`, `footer`, `legend`, `caption` and
  /// `mainframe`, where they are not the usual ones.
  final Map<String, BlockLook> looks;

  /// Set with `!theme`.
  final PumlTheme? theme;

  /// Whether lines look drawn by hand.
  final bool handwritten;

  const DiagramDecorations({
    this.title,
    this.caption,
    this.header,
    this.footer,
    this.legend,
    this.skin = const SkinParams(),
    this.mainframe,
    this.scale,
    this.sprites = const {},
    this.looks = const {},
    this.theme,
    this.handwritten = false,
  });
}

/// Style of a block of text; null where it is the default.
class BlockLook {
  final Color? fill;
  final Color? stroke;
  final double? strokeWidth;
  final double? corner;
  final Color? fontColor;
  final double? fontSize;
  final String? fontName;

  /// Such as `bold italic`.
  final String? fontStyle;

  const BlockLook({
    this.fill,
    this.stroke,
    this.strokeWidth,
    this.corner,
    this.fontColor,
    this.fontSize,
    this.fontName,
    this.fontStyle,
  });

  TextStyle on(TextStyle base) => base.copyWith(
        color: fontColor,
        fontSize: fontSize,
        fontFamily: fontName,
        fontWeight: fontStyle == null
            ? null
            : fontStyle!.contains('bold')
                ? FontWeight.bold
                : FontWeight.normal,
        fontStyle: fontStyle == null
            ? null
            : fontStyle!.contains('italic')
                ? FontStyle.italic
                : FontStyle.normal,
      );
}

/// Size of the whole drawing, either as a [factor] or in pixels.
class Scale {
  final double? factor;
  final double? width;
  final double? height;

  /// Only shrink (`scale max 350 width`).
  final bool max;

  const Scale({this.factor, this.width, this.height, this.max = false});

  double of(double width, double height) {
    final byWidth = this.width == null ? null : this.width! / width;
    final byHeight = this.height == null ? null : this.height! / height;
    final f = factor ??
        (byWidth == null
            ? byHeight
            : byHeight == null || byWidth < byHeight
                ? byWidth
                : byHeight) ??
        1;
    return max && f > 1 ? 1 : f;
  }
}

class SequenceDiagram extends Diagram {
  final List<Participant> participants;
  final List<SequenceEvent> events;
  final List<ParticipantBox> boxes;
  // Display names for aliases introduced inline via `"X" as Alias` in a
  // message; the alias is auto-discovered by event traversal so it must NOT
  // be added to `participants` (which would override its layout order).
  final Map<String, String> aliasDisplayNames;
  // Set by the `autoactivate on` directive. Informational only — the parser
  // already lowers autoactivate semantics into explicit Activate/Deactivate
  // events plus return messages, so layout does not need to inspect this.
  final bool autoactivate;
  // Set by the `hide unlinked` directive. When true, layout removes any
  // participant that is not referenced as the source or target of a
  // [Message] (declared boxes/groups and activate/deactivate-only references
  // do not count as "linked"). Order-independent — applied at render time.
  final bool hideUnlinked;
  // Set by the `hide footbox` directive. When true, layout skips the
  // bottom (foot) participant boxes/symbols that mirror the header row at
  // the end of the lifelines. Lifelines still terminate at the same Y.
  final bool hideFootbox;
  // Set by `skinparam actorStyle <value>` (e.g. `awesome`, `Hollow`). When
  // null, actors render with the default stick-figure shape. Currently
  // `awesome` is honoured visually (cartoonier figure); other values are
  // stored but render identically to the default until implemented.
  final String? actorStyle;
  // Set by the `mainframe <label>` directive. When non-null, layout wraps
  // the entire diagram in an outer rectangle with a folded-corner label tab
  // in the top-left containing this label (which honours inline markup like
  // `**bold**`).
  final String? mainframeLabel;
  @override
  final DiagramDecorations decorations;
  final StyleSheet? style;

  /// Lower-cased `skinparam` settings.
  final Map<String, String> skinparams;

  /// Aliases in the order the source mentions them, which is that of the life
  /// lines. Empty when unknown.
  final List<String> mentioned;

  const SequenceDiagram({
    this.participants = const [],
    this.events = const [],
    this.boxes = const [],
    this.aliasDisplayNames = const {},
    this.autoactivate = false,
    this.hideUnlinked = false,
    this.hideFootbox = false,
    this.actorStyle,
    this.mainframeLabel,
    this.decorations = const DiagramDecorations(),
    this.style,
    this.skinparams = const {},
    this.mentioned = const [],
  });

  /// Returns the set of participant aliases that are referenced as the source
  /// or target of at least one [Message] anywhere in the event tree
  /// (recursing into [Group] branches). External "found"/"lost" endpoints do
  /// not count — only declared participant aliases.
  Set<String> linkedAliases() {
    final out = <String>{};
    void visit(List<SequenceEvent> list) {
      for (final e in list) {
        switch (e) {
          case Message():
            if (e.fromExternal == null) out.add(e.from);
            if (e.toExternal == null) out.add(e.to);
          case Group():
            for (final b in e.branches) {
              visit(b.events);
            }
          case Note():
          case RefBox():
          case Activate():
          case Deactivate():
          case Create():
          case Destroy():
          case Separator():
          case NewPage():
          case DurationArrow():
            break;
        }
      }
    }

    visit(events);
    return out;
  }

  @override
  int get pageCount {
    int breaks(List<SequenceEvent> events) => events.fold(
        0,
        (n, e) =>
            n +
            switch (e) {
              NewPage() => 1,
              Group() => e.branches.fold(0, (n, b) => n + breaks(b.events)),
              _ => 0,
            });
    return 1 + breaks(events);
  }

  /// Returns participants in the order they should appear left-to-right.
  ///
  /// That is the order of [mentioned]. Without it, boxed participants come
  /// first (in box declaration order, then by their declaration order within
  /// each box), followed by any top-level participants not contained in a box,
  /// followed by aliases referenced by events but not declared anywhere.
  List<Participant> participantsInOrder() {
    final byAlias = <String, Participant>{
      for (final p in participants) p.alias: p,
    };
    final order = <Participant>[];
    final seen = <String>{};

    for (final alias in mentioned) {
      if (seen.add(alias)) {
        order.add(byAlias[alias] ??
            Participant(alias: alias, displayName: aliasDisplayNames[alias]));
      }
    }
    for (final box in boxes) {
      for (final p in box.allParticipants()) {
        if (seen.add(p.alias)) {
          order.add(byAlias[p.alias] ?? p);
        }
      }
    }
    for (final p in participants) {
      if (seen.add(p.alias)) {
        order.add(p);
      }
    }

    void touch(String alias) {
      if (seen.add(alias)) {
        order.add(byAlias[alias] ??
            Participant(
              alias: alias,
              displayName: aliasDisplayNames[alias],
            ));
      }
    }

    void visit(List<SequenceEvent> list) {
      for (final e in list) {
        switch (e) {
          case Message():
            // Skip anonymous endpoints — they're not real participants and
            // must not appear in the lifeline column order.
            if (e.fromExternal == null) touch(e.from);
            if (e.toExternal == null) touch(e.to);
          case Note():
            for (final alias in e.participants) {
              touch(alias);
            }
          case RefBox():
            for (final alias in e.participants) {
              touch(alias);
            }
          case Activate():
            touch(e.participant);
          case Deactivate():
            touch(e.participant);
          case Create():
            touch(e.participant);
          case Destroy():
            touch(e.participant);
          case Group():
            for (final b in e.branches) {
              visit(b.events);
            }
          case Separator():
            break;
          case NewPage():
          case DurationArrow():
            break;
        }
      }
    }

    visit(events);
    // `order N`, zero by default, comes before the position in the source.
    if (order.any((p) => p.order != null)) {
      final indexed = order.indexed.toList()
        ..sort((a, b) {
          final byOrder = (a.$2.order ?? 0).compareTo(b.$2.order ?? 0);
          return byOrder != 0 ? byOrder : a.$1.compareTo(b.$1);
        });
      return [for (final (_, p) in indexed) p];
    }
    return order;
  }

  /// Returns the innermost box containing the participant with the given
  /// alias, or null if the participant is not declared inside any box.
  ParticipantBox? boxOf(String alias) {
    ParticipantBox? search(ParticipantBox box) {
      for (final c in box.children) {
        final found = search(c);
        if (found != null) return found;
      }
      for (final p in box.participants) {
        if (p.alias == alias) return box;
      }
      return null;
    }

    for (final box in boxes) {
      final found = search(box);
      if (found != null) return found;
    }
    return null;
  }
}

class SkinParams {
  final Color? backgroundColor;
  final double? defaultFontSize;
  final Color? sequenceArrowColor;
  final Color? sequenceLifeLineBackgroundColor;
  final Color? participantBackgroundColor;
  final Color? participantBorderColor;
  final Color? noteBackgroundColor;
  final Color? noteBorderColor;

  const SkinParams({
    this.backgroundColor,
    this.defaultFontSize,
    this.sequenceArrowColor,
    this.sequenceLifeLineBackgroundColor,
    this.participantBackgroundColor,
    this.participantBorderColor,
    this.noteBackgroundColor,
    this.noteBorderColor,
  });

  SkinParams merge(SkinParams other) {
    return SkinParams(
      backgroundColor: other.backgroundColor ?? backgroundColor,
      defaultFontSize: other.defaultFontSize ?? defaultFontSize,
      sequenceArrowColor: other.sequenceArrowColor ?? sequenceArrowColor,
      sequenceLifeLineBackgroundColor: other.sequenceLifeLineBackgroundColor ??
          sequenceLifeLineBackgroundColor,
      participantBackgroundColor:
          other.participantBackgroundColor ?? participantBackgroundColor,
      participantBorderColor:
          other.participantBorderColor ?? participantBorderColor,
      noteBackgroundColor: other.noteBackgroundColor ?? noteBackgroundColor,
      noteBorderColor: other.noteBorderColor ?? noteBorderColor,
    );
  }
}

class HeaderFooter {
  final String text;
  final TextAlign align;
  const HeaderFooter({required this.text, this.align = TextAlign.center});
}

class Legend {
  final String text;
  final TextAlign align;

  /// Above the diagram instead of below it.
  final bool atTop;
  const Legend({
    required this.text,
    this.align = TextAlign.left,
    this.atTop = false,
  });
}

class ParticipantBox {
  final String label;
  final Color? color;
  // Participants declared directly inside this box (not inside a nested box).
  final List<Participant> participants;
  // Nested boxes declared inside this box.
  final List<ParticipantBox> children;

  const ParticipantBox({
    required this.label,
    this.color,
    this.participants = const [],
    this.children = const [],
  });

  /// All participants enclosed by this box (recursing into nested boxes).
  List<Participant> allParticipants() {
    final out = <Participant>[];
    void visit(ParticipantBox b) {
      out.addAll(b.participants);
      for (final c in b.children) {
        visit(c);
      }
    }

    visit(this);
    return out;
  }
}

enum ParticipantKind {
  participant,
  actor,
  boundary,
  control,
  entity,
  database,
  collections,
  queue,
}

enum ParticipantLabelStyle { normal, title, code }

class ParticipantLabelLine {
  final String text;
  final ParticipantLabelStyle style;
  const ParticipantLabelLine(this.text, this.style);
}

class ParticipantLabelSection {
  final List<ParticipantLabelLine> lines;
  const ParticipantLabelSection(this.lines);
}

class Participant {
  final String alias;
  final String? displayName;
  final ParticipantKind kind;
  final int? order;
  final List<ParticipantLabelSection>? labelSections;
  final Color? color;
  final String? stereotype;

  /// Letter and colour of the circle given by `<< (C,#ADD1B2) name >>`.
  final String? spot;
  final Color? spotColor;

  /// Creole lines of a `participant A [ ... ]` declaration.
  final List<String>? body;

  const Participant({
    required this.alias,
    this.displayName,
    this.kind = ParticipantKind.participant,
    this.order,
    this.labelSections,
    this.color,
    this.stereotype,
    this.spot,
    this.spotColor,
    this.body,
  });

  String get label => displayName ?? alias;
}

sealed class SequenceEvent {
  const SequenceEvent();
}

enum LineStyle { solid, dashed }

enum ArrowHead {
  filled,
  open,
  openCircle,
  cross,
  triangle,
  filledDiamond,
  hollowDiamond,
  square,
  bracket,
  plus,
  caret,
}

enum MessageDirection { forward, backward, bidirectional }

/// Optional decoration drawn at the non-triangle endpoint of a [Message].
///
/// PlantUML sequence syntax allows decorating the TAIL end of an arrow
/// independently of the head triangle: a small open circle (`o->`, `o<-`,
/// `o<->o`) or a cross (`x->`, `x<-`, `x<->x`). The head can ALSO carry such
/// a decoration when stacked behind the triangle (`->>o`, `-\o`) — when
/// present, the decoder records the visible shape in [Message.head]
/// (e.g. [ArrowHead.openCircle]) and the head decoration is implicit in that.
///
/// For bidirectional arrows both endpoints carry the SAME decoration, so a
/// single `tailDecoration` plus [Message.head] suffices to round-trip the
/// 20 PlantUML head/tail combos.
enum EndpointDecoration { openCircle, cross }

enum ActivationSuffix {
  activateTarget,
  deactivateSource,
  createTarget,
  destroyTarget,
}

/// Marks one endpoint of a [Message] as anonymous — the arrow attaches to a
/// notional "external" location instead of a declared participant lifeline.
///
/// Source forms:
/// - `[-> Alice`  → message starts at the LEFT edge of the diagram
///   ([fromEdge]).
/// - `?-> Alice`  → message starts at a SHORT stub to the left of Alice's
///   lifeline ([fromShort]).
///
/// Target forms (mirrored):
/// - `Alice ->]`  → message ends at the RIGHT edge of the diagram ([toEdge]).
/// - `Alice ->?`  → message ends at a SHORT stub to the right of Alice's
///   lifeline ([toShort]).
///
/// PlantUML calls these "found" (source is external) and "lost"
/// (target is external) messages. When [Message.fromExternal] is non-null,
/// [Message.from] holds the placeholder alias of the external endpoint and
/// must NOT be auto-declared as a participant — layout substitutes a
/// computed X coordinate instead. Same for [Message.toExternal] / [Message.to].
enum MessageExternal { fromEdge, fromShort, toEdge, toShort }

/// Which side of the line an arrow head is drawn on.
enum HeadPart { both, upper, lower }

class Message extends SequenceEvent {
  final String from;
  final String to;
  final String? label;
  final LineStyle lineStyle;
  final ArrowHead head;
  final MessageDirection direction;
  final bool hidden;
  final Color? color;
  final ActivationSuffix? activation;
  // Non-null when the source endpoint is anonymous (`[->` / `?->`). The
  // [from] field still carries a synthetic alias so the layout can key into
  // per-event maps, but no participant should be declared for it.
  final MessageExternal? fromExternal;
  // Non-null when the target endpoint is anonymous (`->]` / `->?`). Same
  // alias caveat as [fromExternal].
  final MessageExternal? toExternal;

  /// Optional decoration drawn at the TAIL end of the arrow body (the
  /// endpoint opposite the head triangle for a forward / backward message,
  /// or the source endpoint for a forward bidirectional). Encodes the leading
  /// `o` / `x` of PlantUML forms like `o->`, `x->`, `o<->o`, `x<->x`,
  /// `x->o`. The head's own decoration (e.g. trailing `o` in `->o`) is
  /// captured by the visible shape in [head], not here.
  final EndpointDecoration? tailDecoration;

  /// Optional PlantUML "transmission duration" annotation embedded in the
  /// arrow body — `A ->(N) B` or `A (N)<- B`. When non-null, the arrow is
  /// rendered as a slanted/diagonal line: the head endpoint sits below the
  /// tail endpoint by an amount proportional to [duration]. Forward arrows
  /// slant DOWN to the right; backward arrows slant DOWN to the left.
  /// Visualises "time passes during message transmission".
  final int? duration;

  /// When true, this message shares its START Y coordinate with the
  /// immediately preceding message rather than advancing past it. Set by the
  /// PlantUML `&` line-prefix marker (used together with `!pragma teoz` to
  /// group parallel messages that arrive at slightly different times).
  final bool synchronized;

  /// `>>` instead of `>`, also behind a circle.
  final bool thin;
  final HeadPart headPart;
  final bool dotted;
  final double? thickness;

  /// The automatic number [label] starts with, when it has the default look.
  final String? number;

  /// `{name}` in front of the message, for a [DurationArrow].
  final String? anchor;

  const Message({
    required this.from,
    required this.to,
    this.label,
    this.lineStyle = LineStyle.solid,
    this.head = ArrowHead.filled,
    this.direction = MessageDirection.forward,
    this.hidden = false,
    this.color,
    this.activation,
    this.fromExternal,
    this.toExternal,
    this.tailDecoration,
    this.duration,
    this.synchronized = false,
    this.thin = false,
    this.headPart = HeadPart.both,
    this.dotted = false,
    this.thickness,
    this.number,
    this.anchor,
  });
}

/// `{from} <-> {to} : label`: the time between two marked messages.
class DurationArrow extends SequenceEvent {
  final String from;
  final String to;
  final String? label;
  const DurationArrow(this.from, this.to, this.label);
}

class Activate extends SequenceEvent {
  final String participant;
  final Color? color;
  const Activate(this.participant, {this.color});
}

class Deactivate extends SequenceEvent {
  final String participant;
  const Deactivate(this.participant);
}

class Create extends SequenceEvent {
  final String participant;
  const Create(this.participant);
}

class Destroy extends SequenceEvent {
  final String participant;
  const Destroy(this.participant);
}

enum NotePosition { leftOf, rightOf, over }

/// Visible outline shape for a [Note]. Defaults to [rectangle]; PlantUML's
/// `hnote` keyword selects [hexagon] and `rnote` selects [rectangle]
/// explicitly.
enum NoteShape { rectangle, hexagon }

class Note extends SequenceEvent {
  final NotePosition position;
  final List<String> participants;
  final String text;
  final Color? color;
  final NoteShape shape;

  /// `rnote`: without the folded corner.
  final bool plain;

  /// On the same row as the note before it (`&`).
  final bool parallel;

  const Note({
    required this.position,
    required this.participants,
    required this.text,
    this.color,
    this.shape = NoteShape.rectangle,
    this.plain = false,
    this.parallel = false,
  });
}

class RefBox extends SequenceEvent {
  final List<String> participants;
  final String text;

  const RefBox({
    required this.participants,
    required this.text,
  });
}

enum SeparatorKind { title, delay, skip, dash }

class Separator extends SequenceEvent {
  final SeparatorKind kind;
  final String? label;
  final int? delayPixels;

  const Separator({
    required this.kind,
    this.label,
    this.delayPixels,
  });
}

class NewPage extends SequenceEvent {
  final String? title;
  const NewPage([this.title]);
}

enum GroupKind { alt, opt, loop, par, group }

class GroupBranch {
  final String? label;
  final List<SequenceEvent> events;

  /// Optional background fill colour for this branch's vertical span.
  /// PlantUML syntax: `alt #Body label` / `else #Body label`.
  final Color? bodyColor;

  const GroupBranch({this.label, this.events = const [], this.bodyColor});
}

class Group extends SequenceEvent {
  final GroupKind kind;
  final List<GroupBranch> branches;

  /// Optional background fill for the small kind tab (e.g. the "alt" corner).
  /// PlantUML syntax: `alt#Tab` — colour attached directly to the keyword.
  final Color? tabColor;

  /// Text of the tab when it is not the name of [kind].
  final String? title;

  /// `partition`: a titled frame as wide as the diagram.
  final bool isPartition;

  const Group({
    required this.kind,
    required this.branches,
    this.tabColor,
    this.title,
    this.isPartition = false,
  });
}

enum ClassKind {
  class_,
  abstractClass,
  interface,
  enum_,
  annotation,
  exception,
  entity,
  record,
  dataclass,
  metaclass,
  protocol,
  stereotype,
  struct,
}

enum Visibility {
  public,
  private,
  protected,
  packagePrivate,

  /// `*` in front of the attribute of an entity.
  mandatory,
}

/// One line in the body of a class, object or map.
class ClassMember {
  /// Text without modifiers and visibility.
  final String text;
  final Visibility? visibility;
  final bool isStatic;
  final bool isAbstract;
  final bool isMethod;

  /// `--`, `..`, `==` or `__` when this line separates groups of members;
  /// [text] is the title then.
  final String? separator;

  /// Right side of a `key => value` line in a map.
  final String? value;

  const ClassMember(
    this.text, {
    this.visibility,
    this.isStatic = false,
    this.isAbstract = false,
    this.isMethod = false,
    this.separator,
    this.value,
  });
}

/// What a class, object or map has beyond other elements.
class Classifier {
  final ClassKind kind;
  final String? generics;
  final Visibility? visibility;
  final List<ClassMember> members;

  /// Name of the sprite in place of the spot.
  final String? spotSprite;

  /// Letter and colour of the spot when given by a stereotype.
  final String? spot;
  final Color? spotColor;

  final bool showSpot;
  final bool showStereotypes;
  final bool showFields;
  final bool showMethods;

  const Classifier({
    this.kind = ClassKind.class_,
    this.generics,
    this.visibility,
    this.members = const [],
    this.spot,
    this.spotColor,
    this.spotSprite,
    this.showSpot = true,
    this.showStereotypes = true,
    this.showFields = true,
    this.showMethods = true,
  });

  Iterable<ClassMember> get fields =>
      members.where((m) => !m.isMethod && m.separator == null);
  Iterable<ClassMember> get methods => members.where((m) => m.isMethod);
}

/// Shape of an element in a [DescriptionDiagram].
enum ElementKind {
  action,
  actor,
  agent,
  artifact,
  boundary,
  card,
  circle,
  cloud,
  collections,
  component,
  control,
  database,
  entity,
  file,
  folder,
  frame,
  hexagon,
  interface,
  label,
  node,
  package,
  person,
  process,
  queue,
  rectangle,
  stack,
  storage,
  usecase,
  port,
  portIn,
  portOut,
  note,
  json,

  // Class and object diagrams.
  classifier,
  object,
  map,
  diamond,

  // State diagrams.
  state,

  /// Concurrent part of a state; its side tells where the next one is.
  region,

  /// Bar of a fork or join.
  fork,
  history,
  deepHistory,
  entryPoint,
  exitPoint,
  expansionInput,
  expansionOutput,
  sdlReceive,

  /// Ball of a lollipop interface.
  lollipop,

  /// Point on a link where an association class starts.
  point,

  // Legacy activity diagrams (`(*) --> "Action"`).
  start,
  end,
  activity,
  branch,
  syncBar,
}

enum LinkLine { solid, dashed, dotted, bold }

/// Colours given inline: `#fill;line:red;line.dashed;text:blue`.
class ElementStyle {
  final Color? fill;
  final Color? line;
  final Color? text;
  final LinkLine? lineStyle;

  const ElementStyle({this.fill, this.line, this.text, this.lineStyle});
}

/// A declared or implied element. Elements with [children] are containers.
class DescriptionElement {
  final String id;
  final String label;
  final ElementKind kind;
  final List<String> stereotypes;
  final List<String> tags;
  final ElementStyle style;
  final List<DescriptionElement> children;

  /// Declared with braces, even when nothing is inside.
  final bool container;

  /// Declared with a trailing slash (`actor/`, `(usecase)/`).
  final bool business;

  /// `hide`: takes up room but is not drawn.
  final bool hidden;

  /// Name of the sprite shown with the element.
  final String? sprite;

  /// Content of a `json` element: maps, lists, strings, numbers, booleans.
  final Object? data;

  /// Set for classes, objects and maps.
  final Classifier? classifier;

  /// Element a note belongs to, and the side it sits on.
  final String? attachedTo;
  final LinkDirection? side;

  /// Member of the element that a note belongs to.
  final String? attachedMember;

  /// Text below the name of a state. Null without a compartment for it.
  final String? description;

  const DescriptionElement({
    required this.id,
    required this.label,
    required this.kind,
    this.stereotypes = const [],
    this.tags = const [],
    this.style = const ElementStyle(),
    this.children = const [],
    this.container = false,
    this.business = false,
    this.hidden = false,
    this.sprite,
    this.data,
    this.classifier,
    this.attachedTo,
    this.side,
    this.attachedMember,
    this.description,
  });
}

/// Decoration at one end of a [DescriptionLink].
enum LinkEnd {
  arrow,
  filledArrow,
  halfArrow,
  triangle,
  redefines,
  definedBy,
  diamond,
  openDiamond,
  circle,
  disc,
  plus,
  square,
  cross,

  /// `(`: the socket that receives a ball.
  socket,

  /// `>o` and `>x`: an arrow at a circle on the border of the element.
  arrowAtCircle,
  arrowAtCross,

  /// Crow's feet.
  many,
  one,
  zeroOrOne,
  zeroOrMany,
  oneOrMany,

  /// `0)`: a ball in its socket.
  ballAndSocket,
}

enum LinkDirection { down, up, left, right }

class DescriptionLink {
  final String from;
  final String to;
  final LinkEnd? fromEnd;
  final LinkEnd? toEnd;

  /// `-0-`, `-(0-`, `-0)-` and `-(0)-` as written, without the line.
  final String? middle;
  final LinkLine line;
  final double? thickness;
  final Color? color;
  final Color? textColor;
  final bool hidden;
  final String? label;

  /// Multiplicities next to the ends.
  final String? fromLabel;
  final String? toLabel;
  final LinkDirection direction;

  /// Number of layers the link spans at least.
  final int length;

  /// Text of a `note on link`.
  final String? note;
  final Color? noteColor;

  /// Members of the elements where the link starts and ends.
  final String? fromMember;
  final String? toMember;

  /// Icon in front of the label (`: -name`).
  final Visibility? visibility;

  /// Reading direction of the label: `: owns >` (true) or `: < owns`.
  final bool? readsForward;

  /// The label interrupts the line instead of sitting beside it.
  final bool labelOnLine;

  const DescriptionLink({
    required this.from,
    required this.to,
    this.fromEnd,
    this.toEnd,
    this.middle,
    this.line = LinkLine.solid,
    this.thickness,
    this.color,
    this.textColor,
    this.hidden = false,
    this.label,
    this.fromLabel,
    this.toLabel,
    this.direction = LinkDirection.down,
    this.length = 1,
    this.note,
    this.noteColor,
    this.fromMember,
    this.toMember,
    this.visibility,
    this.readsForward,
    this.labelOnLine = false,
  });

  DescriptionLink withNote(String note, Color? color) => DescriptionLink(
        from: from,
        to: to,
        fromEnd: fromEnd,
        toEnd: toEnd,
        middle: middle,
        line: line,
        thickness: thickness,
        color: this.color,
        textColor: textColor,
        hidden: hidden,
        label: label,
        fromLabel: fromLabel,
        toLabel: toLabel,
        direction: direction,
        length: length,
        note: note,
        noteColor: color,
        fromMember: fromMember,
        toMember: toMember,
        visibility: visibility,
        readsForward: readsForward,
        labelOnLine: labelOnLine,
      );
}

/// A `sprite` drawn as rows of grey levels from 0 (clear) to 1 (dark).
class Sprite {
  final List<List<double>> rows;

  /// Name of a built-in picture instead, such as `archimate/process`.
  final String? icon;

  /// Name of an image file instead.
  final String? file;

  /// Source of an SVG picture instead.
  final String? svg;
  const Sprite(this.rows, {this.icon, this.file, this.svg});
}

/// `listsprite`: the sprites of the source, or the built-in ones when there
/// are none.
class SpriteListDiagram extends Diagram {
  @override
  final DiagramDecorations decorations;
  const SpriteListDiagram(this.decorations);
}

/// Class, object, state, component, deployment, use case and legacy activity
/// diagrams.
class DescriptionDiagram extends Diagram {
  final List<DescriptionElement> elements;
  final List<DescriptionLink> links;
  final bool leftToRight;

  /// Elements without links form one row instead of a grid.
  final bool unlinkedInRow;

  /// Whether this is a class or object diagram, where packages without
  /// content look different.
  final bool classes;

  /// `hide stereotype`.
  final bool hideStereotypes;
  final Map<String, Sprite> sprites;
  final StyleSheet? style;

  /// Skin parameters by lower-cased name.
  final Map<String, String> skinparams;
  @override
  final DiagramDecorations decorations;

  const DescriptionDiagram({
    this.elements = const [],
    this.links = const [],
    this.leftToRight = false,
    this.unlinkedInRow = false,
    this.classes = false,
    this.hideStereotypes = false,
    this.sprites = const {},
    this.style,
    this.skinparams = const {},
    this.decorations = const DiagramDecorations(),
  });

  /// Every element, containers before their content.
  Iterable<DescriptionElement> get allElements sync* {
    Iterable<DescriptionElement> walk(List<DescriptionElement> list) sync* {
      for (final e in list) {
        yield e;
        yield* walk(e.children);
      }
    }

    yield* walk(elements);
  }
}

class ActivityDiagram extends Diagram {
  final List<ActivityNode> nodes;

  /// `!pragma useVerticalIf on`: conditions of an `elseif` chain are stacked
  /// instead of set side by side.
  final bool verticalIf;

  /// Swimlanes in order of appearance; empty when none are used.
  final List<Swimlane> swimlanes;
  final StyleSheet? style;

  /// Raw skin parameters by lower-cased name.
  final Map<String, String> skinparams;
  @override
  final DiagramDecorations decorations;

  const ActivityDiagram({
    this.nodes = const [],
    this.swimlanes = const [],
    this.verticalIf = false,
    this.style,
    this.skinparams = const {},
    this.decorations = const DiagramDecorations(),
  });
}

class ActivityNoteAttachment {
  final NotePosition position;
  final String text;

  /// Floating notes are drawn without a pointer to their action.
  final bool floating;
  final Color? color;

  const ActivityNoteAttachment({
    required this.position,
    required this.text,
    this.floating = false,
    this.color,
  });
}

sealed class ActivityNode {
  const ActivityNode();
}

class StartNode extends ActivityNode {
  const StartNode();
}

class StopNode extends ActivityNode {
  const StopNode();
}

class EndNode extends ActivityNode {
  const EndNode();
}

class Action extends ActivityNode {
  final String text;
  final ActivityNoteAttachment? note;

  /// Optional `<<stereotype>>`; the SDL/UML ones (`<<input>>`,
  /// `<<procedure>>`, `<<sendSignal>>`, ...) select the node's shape.
  final String? stereotype;
  final Color? color;

  const Action({required this.text, this.note, this.stereotype, this.color});

  Action copyWith({
    ActivityNoteAttachment? note,
    String? stereotype,
    Color? color,
  }) =>
      Action(
        text: text,
        note: note ?? this.note,
        stereotype: stereotype ?? this.stereotype,
        color: color ?? this.color,
      );
}

/// Style and label of the transition between its neighbours.
class ActivityArrow extends ActivityNode {
  final String? label;
  final Color? color;
  final bool dashed;
  final bool dotted;
  final bool bold;
  final bool hidden;

  const ActivityArrow({
    this.label,
    this.color,
    this.dashed = false,
    this.dotted = false,
    this.bold = false,
    this.hidden = false,
  });
}

/// Small circle holding one or two characters: `(A)`.
class Connector extends ActivityNode {
  final String label;
  final Color? color;
  const Connector({required this.label, this.color});
}

/// A note that is not attached to an action.
class StandaloneNote extends ActivityNode {
  final ActivityNoteAttachment note;
  const StandaloneNote(this.note);
}

class Swimlane {
  final String id;
  final String label;
  final Color? color;
  const Swimlane({required this.id, required this.label, this.color});
}

/// Nodes after this one belong to the swimlane [id].
class SwimlaneChange extends ActivityNode {
  final String id;
  const SwimlaneChange(this.id);
}

class ActivityLabel extends ActivityNode {
  final String name;
  const ActivityLabel(this.name);
}

/// Ends the flow here; the jump itself is not drawn.
class ActivityGoto extends ActivityNode {
  final String target;
  const ActivityGoto(this.target);
}

class SwitchCase {
  final String label;
  final List<ActivityNode> body;
  const SwitchCase({required this.label, this.body = const []});
}

class SwitchBlock extends ActivityNode {
  final String condition;
  final List<SwitchCase> cases;
  const SwitchBlock({required this.condition, this.cases = const []});
}

/// Multi-way split block: `split` / `split again` / `end split`.
/// Semantically identical to [ForkBlock] for parsing purposes; rendered with
/// a diamond split-bar in PlantUML. Each entry of [branches] holds the
/// activity nodes for that branch.
class SplitBlock extends ActivityNode {
  final List<List<ActivityNode>> branches;

  const SplitBlock({this.branches = const []});
}

class IfBranch {
  final String condition;
  final String? thenLabel;

  /// Label on the edge arriving from the previous condition:
  /// `(no) elseif (...)`.
  final String? entryLabel;
  final List<ActivityNode> body;

  const IfBranch({
    required this.condition,
    this.entryLabel,
    this.thenLabel,
    this.body = const [],
  });
}

class IfBlock extends ActivityNode {
  final List<IfBranch> branches;
  final String? elseLabel;
  final List<ActivityNode> elseBody;

  const IfBlock({
    this.branches = const [],
    this.elseLabel,
    this.elseBody = const [],
  });
}

class WhileBlock extends ActivityNode {
  final String condition;
  final String? isLabel;
  final String? endLabel;
  final List<ActivityNode> body;

  /// Action on the way back to the condition.
  final Action? backward;

  const WhileBlock({
    this.backward,
    required this.condition,
    this.isLabel,
    this.endLabel,
    this.body = const [],
  });
}

class RepeatBlock extends ActivityNode {
  /// `repeat :action;`: where the loop starts, instead of a diamond.
  final Action? first;
  final List<ActivityNode> body;
  final String? whileCondition;
  final String? isLabel;
  final String? notLabel;

  /// Action on the way back to the start of the loop.
  final Action? backward;

  const RepeatBlock({
    this.first,
    this.backward,
    this.body = const [],
    this.whileCondition,
    this.isLabel,
    this.notLabel,
  });
}

class ForkBlock extends ActivityNode {
  final List<List<ActivityNode>> branches;

  /// Closed with `end merge`: branches join in a diamond, not a bar.
  final bool merge;

  /// Join specification such as `{or}`.
  final String? joinLabel;

  const ForkBlock({
    this.branches = const [],
    this.merge = false,
    this.joinLabel,
  });
}

enum PartitionKind { partition, group, package, rectangle, card }

class Partition extends ActivityNode {
  final String name;
  final PartitionKind kind;
  final Color? color;
  final List<ActivityNode> body;

  const Partition({
    required this.name,
    this.kind = PartitionKind.partition,
    this.color,
    this.body = const [],
  });
}

class Detach extends ActivityNode {
  const Detach();
}

class Break extends ActivityNode {
  const Break();
}

class Kill extends ActivityNode {
  const Kill();
}

/// How a participant of a timing diagram is drawn.
enum TimingLaneKind { robust, concise, clock, binary, analog, rectangle }

class TimingLane {
  final String alias;
  final String label;
  final TimingLaneKind kind;

  /// Declared as `"label" as alias`; others show no title.
  final bool titled;
  final bool compact;
  final String? stereotype;

  /// Order and texts of the states (`has`), from top to bottom.
  final List<({String name, String label})> states;

  /// State before the first time of the diagram.
  final TimingState? initial;

  /// In the order of time.
  final List<TimingState> changes;

  /// Of clocks. [clockPulse] is half the period unless given.
  final double? clockPeriod;
  final double? clockPulse;
  final double clockOffset;

  /// Of analog signals: the range (`between`), the distance of the ticks,
  /// and the height in pixels.
  final String? min;
  final String? max;
  final double? tick;
  final double? height;

  const TimingLane({
    required this.alias,
    required this.label,
    required this.kind,
    this.titled = true,
    this.compact = false,
    this.stereotype,
    this.states = const [],
    this.initial,
    this.changes = const [],
    this.clockPeriod,
    this.clockPulse,
    this.clockOffset = 0,
    this.min,
    this.max,
    this.tick,
    this.height,
  });
}

/// What a participant is from [time] on.
class TimingState {
  final double time;

  /// Several for an undefined state (`{low,high}`).
  final List<String> values;
  final String? comment;
  final Color? color;
  final Color? lineColor;

  const TimingState({
    required this.time,
    required this.values,
    this.comment,
    this.color,
    this.lineColor,
  });

  bool get isHidden => values.length == 1 && values.first == '{hidden}';
}

class TimingMessage {
  final String from;
  final double fromTime;
  final String to;
  final double toTime;
  final String? label;
  final Color? color;

  const TimingMessage({
    required this.from,
    required this.fromTime,
    required this.to,
    required this.toTime,
    this.label,
    this.color,
  });
}

/// `lane@from <-> @to : label`
class TimingConstraint {
  final String lane;
  final double from;
  final double to;
  final String label;
  final Color? color;

  const TimingConstraint({
    required this.lane,
    required this.from,
    required this.to,
    this.label = '',
    this.color,
  });
}

class TimingHighlight {
  final double from;
  final double to;
  final String? label;
  final Color? color;
  final Color? lineColor;

  const TimingHighlight({
    required this.from,
    required this.to,
    this.label,
    this.color,
    this.lineColor,
  });
}

class TimingNote {
  final String lane;
  final double time;
  final String text;
  final bool above;

  const TimingNote({
    required this.lane,
    required this.time,
    required this.text,
    required this.above,
  });
}

enum TimingUnit { number, date, clock }

/// The time axis. Dates and times of day are counted in seconds.
class TimingAxis {
  final TimingUnit unit;

  /// `use date format "yy-MM"`
  final String? dateFormat;
  final bool hidden;

  /// Labels only at times that occur (`manual time-axis`).
  final bool manual;

  /// `scale 100 as 50 pixels`
  final ({double units, double pixels})? scale;

  /// Times that occur in the diagram, in order.
  final List<double> times;

  const TimingAxis({
    this.unit = TimingUnit.number,
    this.dateFormat,
    this.hidden = false,
    this.manual = false,
    this.scale,
    this.times = const [],
  });
}

class TimingDiagram extends Diagram {
  final List<TimingLane> lanes;
  final List<TimingMessage> messages;
  final List<TimingConstraint> constraints;
  final List<TimingHighlight> highlights;
  final List<TimingNote> notes;
  final TimingAxis axis;
  final StyleSheet? style;
  @override
  final DiagramDecorations decorations;

  const TimingDiagram({
    this.lanes = const [],
    this.messages = const [],
    this.constraints = const [],
    this.highlights = const [],
    this.notes = const [],
    this.axis = const TimingAxis(),
    this.style,
    this.decorations = const DiagramDecorations(),
  });
}

enum MindmapSide { right, left }

/// Node of a mind map or a work breakdown structure.
class MindmapNode {
  final String text;

  /// 1 for a root.
  final int depth;

  /// In a mind map only that of the children of a root counts.
  final MindmapSide side;

  /// Text without a box (`**_ text`).
  final bool boxless;
  final Color? color;

  /// Names in `<<...>>`, which select styles.
  final List<String> stereotypes;

  /// What the links of a WBS call the node.
  final String? alias;
  final List<MindmapNode> children;

  const MindmapNode({
    required this.text,
    required this.depth,
    this.side = MindmapSide.right,
    this.boxless = false,
    this.color,
    this.stereotypes = const [],
    this.alias,
    this.children = const [],
  });
}

class MindmapDiagram extends Diagram {
  /// Drawn one below the other.
  final List<MindmapNode> roots;

  /// `top to bottom direction`: the right side is below the root and the left
  /// side above it.
  final bool vertical;
  final StyleSheet? style;
  @override
  final DiagramDecorations decorations;

  const MindmapDiagram({
    this.roots = const [],
    this.vertical = false,
    this.style,
    this.decorations = const DiagramDecorations(),
  });
}

/// Arrow between two nodes of a WBS, given by their aliases.
class WbsLink {
  final String from;
  final String to;
  final String? stereotype;
  final Color? color;

  const WbsLink(
      {required this.from, required this.to, this.stereotype, this.color});
}

class WbsDiagram extends Diagram {
  final MindmapNode? root;
  final List<WbsLink> links;
  final StyleSheet? style;
  @override
  final DiagramDecorations decorations;

  const WbsDiagram({
    this.root,
    this.links = const [],
    this.style,
    this.decorations = const DiagramDecorations(),
  });
}

enum DataFormat { json, yaml }

enum ScalarKind { string, number, boolean, null_ }

sealed class DataNode {
  const DataNode();
}

class DataObject extends DataNode {
  final List<MapEntry<String, DataNode>> entries;
  const DataObject(this.entries);
}

class DataArray extends DataNode {
  final List<DataNode> items;
  const DataArray(this.items);
}

class DataScalar extends DataNode {
  /// As written; without the quotes and escapes of a string.
  final String value;
  final ScalarKind kind;
  const DataScalar({required this.value, required this.kind});
}

/// `#highlight "key" / "0" <<style>>`: list items go by their position, and
/// `**` stands for any number of steps.
class DataHighlight {
  final List<String> path;
  final String? style;
  const DataHighlight(this.path, [this.style]);
}

class DataDiagram extends Diagram {
  final DataNode root;
  final DataFormat format;
  final List<DataHighlight> highlights;
  final StyleSheet? style;
  @override
  final DiagramDecorations decorations;

  const DataDiagram({
    required this.root,
    required this.format,
    this.highlights = const [],
    this.style,
    this.decorations = const DiagramDecorations(),
  });
}

/// `@startregex`
class RegexDiagram extends Diagram {
  final RegexNode root;
  @override
  final DiagramDecorations decorations;

  const RegexDiagram({
    required this.root,
    this.decorations = const DiagramDecorations(),
  });
}

sealed class RegexNode {
  const RegexNode();
}

/// Characters that stand for themselves.
class RegexLiteral extends RegexNode {
  final String text;
  const RegexLiteral(this.text);
}

/// `\d`, `.`, `^`, `\1` and the like.
class RegexToken extends RegexNode {
  final String text;
  const RegexToken(this.text);
}

/// `[a-z_]`
class RegexSet extends RegexNode {
  final List<String> items;
  final bool negated;
  const RegexSet(this.items, {this.negated = false});
}

class RegexSequence extends RegexNode {
  final List<RegexNode> items;
  const RegexSequence(this.items);
}

class RegexAlternation extends RegexNode {
  final List<RegexNode> items;
  const RegexAlternation(this.items);
}

class RegexRepetition extends RegexNode {
  final RegexNode inner;

  /// `?`, `*`, `+` or `{1,2}`
  final String quantifier;
  const RegexRepetition(this.inner, this.quantifier);
}

/// `(?<name>…)`; groups without a name are not kept.
class RegexGroup extends RegexNode {
  final String name;
  final RegexNode inner;
  const RegexGroup(this.name, this.inner);
}

class RegexLookaround extends RegexNode {
  /// `?=`, `?!`, `?<=`, `?<!`, or `?>` of atomic groups.
  final String mark;
  final RegexNode inner;
  const RegexLookaround(this.mark, this.inner);
}

/// `@startebnf`
class EbnfDiagram extends Diagram {
  /// Rules and the comments between them.
  final List<EbnfItem> items;
  final StyleSheet? style;
  @override
  final DiagramDecorations decorations;

  const EbnfDiagram({
    this.items = const [],
    this.style,
    this.decorations = const DiagramDecorations(),
  });

  Iterable<EbnfRule> get rules => items.whereType<EbnfRule>();
}

sealed class EbnfItem {
  const EbnfItem();
}

class EbnfRule extends EbnfItem {
  final String name;

  /// Comment between the name and the `=`.
  final String? note;

  /// Null if it could not be read.
  final EbnfExpr? expression;
  const EbnfRule({required this.name, required this.expression, this.note});
}

/// `(* … *)` between rules.
class EbnfRemark extends EbnfItem {
  final String text;
  const EbnfRemark(this.text);
}

sealed class EbnfExpr {
  const EbnfExpr();
}

class EbnfTerminal extends EbnfExpr {
  final String value;
  const EbnfTerminal(this.value);
}

class EbnfNonTerminal extends EbnfExpr {
  final String name;
  const EbnfNonTerminal(this.name);
}

class EbnfSequence extends EbnfExpr {
  final List<EbnfExpr> items;
  const EbnfSequence(this.items);
}

class EbnfAlternation extends EbnfExpr {
  final List<EbnfExpr> items;
  const EbnfAlternation(this.items);
}

class EbnfOptional extends EbnfExpr {
  final EbnfExpr inner;
  const EbnfOptional(this.inner);
}

/// `{a}`, or `{a}-` with [atLeastOnce].
class EbnfRepetition extends EbnfExpr {
  final EbnfExpr inner;
  final bool atLeastOnce;
  const EbnfRepetition(this.inner, {this.atLeastOnce = false});
}

/// `3 * a`
class EbnfCount extends EbnfExpr {
  final int count;
  final EbnfExpr inner;
  const EbnfCount(this.count, this.inner);
}

/// `letter - vowel`
class EbnfException extends EbnfExpr {
  final EbnfExpr inner;
  final EbnfExpr except;
  const EbnfException(this.inner, this.except);
}

class EbnfGroup extends EbnfExpr {
  final EbnfExpr inner;
  const EbnfGroup(this.inner);
}

/// [inner] with a comment before ([above]) or after it.
class EbnfAnnotated extends EbnfExpr {
  final EbnfExpr inner;
  final String note;
  final bool above;
  const EbnfAnnotated(this.inner, this.note, {this.above = false});
}

/// `? … ?`, with the spaces in it.
class EbnfSpecial extends EbnfExpr {
  final String text;
  const EbnfSpecial(this.text);
}

class EbnfEmpty extends EbnfExpr {
  const EbnfEmpty();
}

/// A widget or a container of a wireframe.
sealed class SaltCell {
  const SaltCell();
}

class SaltLabel extends SaltCell {
  final String text;
  const SaltLabel(this.text);
}

class SaltButton extends SaltCell {
  final String label;
  const SaltButton(this.label);
}

class SaltTextField extends SaltCell {
  final String value;
  const SaltTextField(this.value);
}

class SaltRadio extends SaltCell {
  final bool selected;
  final String label;
  const SaltRadio({required this.selected, required this.label});
}

class SaltCheckbox extends SaltCell {
  final bool checked;
  final String label;
  const SaltCheckbox({required this.checked, required this.label});
}

/// `^label^`; with [items] (`^label^one^two^`) it is open.
class SaltDropList extends SaltCell {
  final String label;
  final List<String> items;
  const SaltDropList(this.label, {this.items = const []});
}

/// `--`, `==`, `..` or `~~`; [style] is the character.
class SaltSeparator extends SaltCell {
  final String style;
  const SaltSeparator(this.style);
}

/// `*`: the cell on the left goes on here.
class SaltSpan extends SaltCell {
  const SaltSpan();
}

/// Black and white picture; `.` is an empty pixel.
class SaltSprite extends SaltCell {
  final List<String> rows;
  const SaltSprite(this.rows);
}

/// Lines around and between the cells of a container.
enum SaltFrame { none, outer, all, vertical, horizontal }

/// `{ ... }`: rows of cells in common columns.
class SaltGrid extends SaltCell {
  final List<List<SaltCell>> rows;
  final SaltFrame frame;

  /// Title in the upper line of the frame (`{^title`).
  final String? title;
  final bool horizontalScroll;
  final bool verticalScroll;

  const SaltGrid({
    this.rows = const [],
    this.frame = SaltFrame.none,
    this.title,
    this.horizontalScroll = false,
    this.verticalScroll = false,
  });
}

class SaltTreeRow {
  /// Number of `+`.
  final int depth;
  final List<String> cells;
  const SaltTreeRow(this.depth, this.cells);
}

/// `{T ... }`: a tree, with more columns if the rows have several cells.
class SaltTree extends SaltCell {
  final List<SaltTreeRow> rows;
  final SaltFrame frame;
  const SaltTree({required this.rows, this.frame = SaltFrame.none});
}

/// `{/ ... }`
class SaltTabs extends SaltCell {
  final List<String> labels;
  final bool vertical;
  const SaltTabs(this.labels, {this.vertical = false});
}

/// `{* ... }`; [open] has the entries of the open menus, `-` is a line.
class SaltMenu extends SaltCell {
  final List<String> items;
  final Map<String, List<String>> open;
  const SaltMenu({required this.items, this.open = const {}});
}

class SaltDiagram extends Diagram {
  /// Usually a [SaltGrid].
  final SaltCell root;
  final StyleSheet? style;
  @override
  final DiagramDecorations decorations;

  const SaltDiagram({
    this.root = const SaltGrid(),
    this.style,
    this.decorations = const DiagramDecorations(),
  });
}

sealed class GanttItem {
  const GanttItem();
}

class GanttTask extends GanttItem {
  final String name;
  final DateTime start;

  /// Calendar span of the bar, non-working days included.
  final Duration duration;
  final Color? color;
  final Color? borderColor;

  /// Completion percentage (0-100), when declared.
  final int? completion;

  /// Days inside the span on which this task is paused. Days closed for the
  /// whole project are not repeated here.
  final Set<DateTime> pauses;

  /// Resource suffix shown after the name, e.g. `{Bob:50%}`.
  final String? resources;
  final String? note;
  final String? url;

  /// Declared `is deleted`: still drawn, but as an empty outline.
  final bool deleted;

  /// Item whose row this one shares.
  final GanttItem? sameRowAs;

  const GanttTask({
    required this.name,
    required this.start,
    required this.duration,
    this.color,
    this.borderColor,
    this.completion,
    this.pauses = const {},
    this.resources,
    this.note,
    this.url,
    this.deleted = false,
    this.sameRowAs,
  });
}

class GanttMilestone extends GanttItem {
  final String name;

  /// The day the milestone is drawn on.
  final DateTime date;

  /// Until the end of the day's work; longer on a closed day.
  final Duration duration;
  final Color? color;
  final Color? borderColor;
  final String? note;
  final String? url;
  final bool deleted;
  final GanttItem? sameRowAs;

  const GanttMilestone({
    required this.name,
    required this.date,
    this.duration = const Duration(days: 1),
    this.color,
    this.borderColor,
    this.note,
    this.url,
    this.deleted = false,
    this.sameRowAs,
  });
}

class GanttSection extends GanttItem {
  final String title;
  const GanttSection(this.title);
}

/// Connection of a server to a network.
class NetworkNode {
  final String name;

  /// Address in this network; several are separated by a comma.
  final String? address;

  const NetworkNode({required this.name, this.address});
}

/// Horizontal bar with servers connected to it.
class NetworkSegment {
  final String name;
  final String? address;

  /// Shown in place of [name].
  final String? description;
  final Color? color;

  /// The bar spans the whole diagram, not only its servers.
  final bool fullWidth;

  /// False for the row of servers that have no network: nothing is drawn for
  /// it but the [NetworkPeer]s.
  final bool visible;
  final List<NetworkNode> nodes;

  const NetworkSegment({
    required this.name,
    this.address,
    this.description,
    this.color,
    this.fullWidth = false,
    this.visible = true,
    this.nodes = const [],
  });
}

/// Box of a [NetworkNode], the same in all of its networks.
class NetworkServer {
  final String name;
  final String? description;
  final ElementKind shape;
  final Color? color;

  const NetworkServer({
    required this.name,
    this.description,
    this.shape = ElementKind.rectangle,
    this.color,
  });
}

class NetworkGroup {
  final String? description;
  final Color? color;

  /// Names of the servers.
  final List<String> members;

  const NetworkGroup({this.description, this.color, this.members = const []});
}

/// Direct connection of two servers: `a -- b`.
class NetworkPeer {
  final String from;
  final String to;

  /// Index of the invisible network the connection runs through.
  final int network;

  const NetworkPeer(this.from, this.to, this.network);
}

class NetworkDiagram extends Diagram {
  final List<NetworkSegment> networks;

  /// Every server of [networks], in the order of their first mention.
  final List<NetworkServer> servers;
  final List<NetworkGroup> groups;
  final List<NetworkPeer> peers;
  final StyleSheet? style;
  @override
  final DiagramDecorations decorations;

  const NetworkDiagram({
    this.networks = const [],
    this.servers = const [],
    this.groups = const [],
    this.peers = const [],
    this.style,
    this.decorations = const DiagramDecorations(),
  });
}

class GanttDiagram extends Diagram {
  final DateTime projectStart;
  final List<GanttItem> items;

  /// False when the source has no `Project starts`: days are then numbered
  /// from 1 instead of carrying calendar dates.
  final bool hasCalendar;
  final GanttScale scale;
  final double zoom;

  /// Number given to the first week, or null for ISO week numbers.
  final int? firstWeekNumber;

  /// Label weeks with their first day instead of a week number.
  final bool weekCalendarDate;

  /// First day of the week, as a [DateTime] weekday constant.
  final int weekStart;

  /// Fewest days the first week of a year must have.
  final int minDaysInFirstWeek;
  final GanttCalendar calendar;
  final List<GanttDayRange> coloredDays;
  final List<GanttDayRange> namedDays;
  final List<GanttLink> links;

  /// Days whose leading edge carries a vertical separator.
  final List<DateTime> verticalSeparators;
  final List<GanttResource> resources;
  final bool showResourceNames;
  final bool showResourceFootbox;
  final bool showFootbox;
  final String language;
  final DateTime? printFrom;
  final DateTime? printTo;
  final StyleSheet? style;
  @override
  final DiagramDecorations decorations;

  const GanttDiagram({
    required this.projectStart,
    this.items = const [],
    this.hasCalendar = true,
    this.scale = GanttScale.daily,
    this.zoom = 1,
    this.firstWeekNumber,
    this.weekCalendarDate = false,
    this.weekStart = DateTime.monday,
    this.minDaysInFirstWeek = 4,
    this.calendar = const GanttCalendar(),
    this.coloredDays = const [],
    this.namedDays = const [],
    this.links = const [],
    this.verticalSeparators = const [],
    this.resources = const [],
    this.showResourceNames = true,
    this.showResourceFootbox = true,
    this.showFootbox = true,
    this.language = 'en',
    this.printFrom,
    this.printTo,
    this.style,
    this.decorations = const DiagramDecorations(),
  });
}

enum GanttScale { daily, weekly, monthly, quarterly, yearly }

/// Working-day rules shared by the whole project.
class GanttCalendar {
  final Set<int> closedWeekdays;
  final Set<DateTime> closedDates;
  final Set<DateTime> openedDates;

  const GanttCalendar({
    this.closedWeekdays = const {},
    this.closedDates = const {},
    this.openedDates = const {},
  });

  bool isClosed(DateTime day) =>
      !openedDates.contains(day) &&
      (closedDates.contains(day) || closedWeekdays.contains(day.weekday));
}

/// Inclusive range of calendar days with a colour or a name.
class GanttDayRange {
  final DateTime from;
  final DateTime to;
  final Color? color;
  final String? name;

  const GanttDayRange({
    required this.from,
    required this.to,
    this.color,
    this.name,
  });
}

enum GanttLinkStyle { solid, bold, dashed, dotted }

class GanttLink {
  final GanttItem from;
  final bool fromEnd;
  final GanttItem to;
  final bool toEnd;
  final Color? color;
  final GanttLinkStyle style;

  const GanttLink({
    required this.from,
    this.fromEnd = true,
    required this.to,
    this.toEnd = false,
    this.color,
    this.style = GanttLinkStyle.solid,
  });
}

/// A resource and its load, in percent, per day.
class GanttResource {
  final String name;
  final Map<DateTime, int> load;

  const GanttResource({required this.name, required this.load});
}
