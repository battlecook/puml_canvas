# puml_canvas

A native [PlantUML](https://plantuml.com/)-compatible diagram renderer for
Flutter. Parses the PlantUML language directly in Dart and paints the result
onto a `CustomPaint` canvas — **no server, no WebView, no JavaScript bridge**.

> `puml_canvas` is an independent reimplementation that accepts PlantUML's
> textual syntax. It is **not affiliated with, sponsored by, or endorsed by the
> PlantUML project**. "PlantUML" is a trademark of its respective owner; the
> name is used here only to describe input syntax compatibility.

## Compared with PlantUML

The same source, drawn by `puml_canvas` on the left and by the official Java
program (1.2026.10) on the right.

**Sequence**

<img src="https://raw.githubusercontent.com/battlecook/puml_canvas/main/doc/images/sequence.png" width="760" alt="Sequence diagram drawn by puml_canvas and by PlantUML">

**Class**

<img src="https://raw.githubusercontent.com/battlecook/puml_canvas/main/doc/images/class.png" width="760" alt="Class diagram drawn by puml_canvas and by PlantUML">

**Component**

<img src="https://raw.githubusercontent.com/battlecook/puml_canvas/main/doc/images/component.png" width="640" alt="Component diagram drawn by puml_canvas and by PlantUML">

**State**

<img src="https://raw.githubusercontent.com/battlecook/puml_canvas/main/doc/images/state.png" width="394" alt="State diagram drawn by puml_canvas and by PlantUML">

**Activity**

<img src="https://raw.githubusercontent.com/battlecook/puml_canvas/main/doc/images/activity.png" width="760" alt="Activity diagram drawn by puml_canvas and by PlantUML">

**Gantt**

<img src="https://raw.githubusercontent.com/battlecook/puml_canvas/main/doc/images/gantt.png" width="760" alt="Gantt diagram drawn by puml_canvas and by PlantUML">

**Mindmap**

<img src="https://raw.githubusercontent.com/battlecook/puml_canvas/main/doc/images/mindmap.png" width="760" alt="Mindmap diagram drawn by puml_canvas and by PlantUML">

**JSON**

<img src="https://raw.githubusercontent.com/battlecook/puml_canvas/main/doc/images/json.png" width="760" alt="JSON diagram drawn by puml_canvas and by PlantUML">

More than 90% of the 748 samples of the example app have the same texts as the
official output and about the same size (within a third). It is not a
pixel-perfect copy: fonts differ, and elements of larger graphs can end up in
another order, for instance when links lead into a container and back out. The
pictures were made without Graphviz, with the layout engine that PlantUML
brings along; with Graphviz its layouts can differ.

The sources are in [`tool/showcase`](https://github.com/battlecook/puml_canvas/tree/main/tool/showcase).
To compare your own, run the app in `example/`: it shows both next to each
other. It gets the official picture from plantuml.com, so it sends the source
there. The package itself never goes online.

## Features

- Pure-Dart pipeline: `source → lexer → parser → AST → layout → scene → renderer → widget`.
- Sequence, class, object, ER, use case, component, deployment, activity,
  state, timing, Archimate, Gantt, mindmap, WBS, network, JSON, YAML, EBNF,
  regex and Salt wireframe diagrams.
- `!theme`, `skinparam`, `<style>`, the preprocessor, sprites, gradients,
  shadows and handwritten style.
- Runs offline on every Flutter target: mobile, desktop, web.
- Test-friendly: a `TextMeasurer` abstraction lets layout be unit-tested
  without a Flutter binding; rendering is verified with golden tests.

## Getting started

Add `puml_canvas` to your `pubspec.yaml`:

```yaml
dependencies:
  puml_canvas: ^0.14.1
```

## Usage

```dart
import 'package:flutter/material.dart';
import 'package:puml_canvas/puml_canvas.dart';

class Demo extends StatelessWidget {
  const Demo({super.key});

  @override
  Widget build(BuildContext context) {
    return const PumlView(source: '''
@startuml
participant "Web Client" as W
participant "API Server" as S
participant Database as DB

W -> S : POST /login
activate S
S -> DB : SELECT user
activate DB
DB --> S : row
deactivate DB
alt valid credentials
  S --> W : 200 OK
else invalid
  S --> W : 401 Unauthorized
end
deactivate S
@enduml
''');
  }
}
```

Wrap the widget with `InteractiveViewer` to get pan/zoom for free.

See [`example/lib/main.dart`](example/lib/main.dart) for a live editor that
re-renders on every keystroke.

## Supported PlantUML syntax

### Universal directives

The six top-of-diagram directives `title`, `header`, `footer`,
`caption`, `legend`, and `skinparam` are accepted by every
keyword-dispatched diagram type (sequence, class, use case,
activity, state, component, timing), not just sequence diagrams.
A source like:

```
@startuml
title My Diagram
class Foo
@enduml
```

now parses cleanly as a class diagram with a title; previously the
parser threw on `title` outside a sequence body. Each `Diagram`
subclass exposes a `decorations` field of type `DiagramDecorations`
that holds the parsed title / header / footer / caption / legend /
skin values; rendering wraps the inner layout's scene with the
decoration regions.

### Diagram types

Sequence diagrams, (as of 0.4.0) class diagrams, use case diagrams,
activity diagrams, state diagrams, component diagrams, timing
diagrams, mindmaps, work breakdown structure (WBS) diagrams,
JSON / YAML data diagrams, Salt wireframes, Gantt diagrams, and
network (nwdiag) diagrams. Mindmaps use a dedicated
`@startmindmap` / `@endmindmap` boundary, WBS diagrams use
`@startwbs` / `@endwbs`, JSON diagrams use `@startjson` /
`@endjson`, YAML diagrams use `@startyaml` / `@endyaml`, Salt
uses `@startsalt` / `@endsalt`, Gantt uses `@startgantt` /
`@endgantt`, and network diagrams use `@startnwdiag` /
`@endnwdiag`; everything else uses the shared `@startuml` /
`@enduml` boundary. Within an `@startuml` body
the parser auto-detects the diagram type: if it sees timing markers
(`robust` / `concise` / `clock` keyword or an `@<number>` time cursor)
it parses as a timing diagram;
else if it sees activity markers (`start` / `stop` / `if (` /
`while (` / `repeat` / `fork` / `partition` / a `:Action;` line) it
parses as an activity diagram; else if it sees an element of a component,
deployment or use case diagram (`usecase`, `component`, `node`, `[Name]`,
`(Name)`, `:Name:`, ...) and no class or state, it parses as a
`DescriptionDiagram`; else if it sees a class
keyword (`class`, `interface`, `enum`, `object`, `map`, ...), an `entity`
followed by a `{` body, or a relation that sequence diagrams do not have
(`<|--`, `*--`, `A -- B`, `||--o{`, ...), it parses as a class, object or
ER diagram, also to a `DescriptionDiagram`; else if it sees the `state`
keyword or the `[*]` pseudo-state literal it parses as a
state diagram, again to a `DescriptionDiagram`;
otherwise the source is interpreted as a sequence diagram.

### Sequence diagrams

Within that scope:

| Feature           | Syntax                                                 |
| ----------------- | ------------------------------------------------------ |
| Diagram boundary  | `@startuml` / `@enduml`                                |
| Message arrows    | see [Arrow variants](#arrow-variants) below            |
| Self-message      | `A -> A : label`                                       |
| Participant decl. | `participant Alice` / `participant "Name" as Alias`    |
| Note (side)       | `note left of A : text` / `note right of A : text`     |
| Note (over)       | `note over A : text` / `note over A, B : text`         |
| Note (multi-line) | `note left of A` … `end note` (also `right of` / `over`) |
| Reference box     | `ref over A : text` / `ref over A, B : text`           |
| Activation        | `activate A` / `deactivate A`                          |
| Lifecycle         | `create A` / `create participant "Name" as A` / `destroy A` |
| Inline lifecycle  | `A -> B ++` / `B --> A --` / `A -> C **` / `C -> A !!` |
| Alternatives      | `alt label` … `else other` … `end`                     |
| Optional          | `opt label` … `end`                                    |
| Loop              | `loop label` … `end`                                   |
| Parallel          | `par label` … `else label` … `end`                     |
| Group             | `group Name [label]` … `end`, also `break`, `critical`, `partition` |
| Notes side by side | `& note right of B : text`                            |
| Duration          | `{a} A -> B` … `{b} B -> A`, then `{a} <-> {b} : text`  |
| Participant box   | `box "Label" [#color]` … participant decls … `end box` |
| Separator (title) | `== Title ==`                                          |
| Separator (delay) | `\|\|n\|\|` (n pixels of vertical gap) |
| Separator (skip)  | `...` / `... text ...` (dots the lifelines)           |
| Separator (dash)  | `--` (dashed horizontal line across all lifelines)     |
| Autonumber        | `autonumber` / `autonumber 10` / `autonumber 10 5` / `autonumber "[%03d]"` / `autonumber stop` / `autonumber resume [n]` |
| Title             | `title My Title` / `title` … `end title`               |
| Header            | `header text` / `header left text` / `header` … `end header` (also `center` / `right`) |
| Footer            | `footer text` / `footer right text` / `footer` … `end footer` (also `center` / `left`) |
| Caption           | `caption My Caption` / `caption` … `end caption`       |
| Legend            | `legend` … `endlegend` (also `end legend`); optional `left` / `right` / `center` modifier (default `center`) |
| Page break        | `newpage` / `newpage Per-page Title`                   |
| Comment           | `' line comment` / `/' multi-line comment '/`          |

### Arrow variants

| Syntax  | Arrowhead style              | Line style |
| ------- | ---------------------------- | ---------- |
| `->`    | filled triangle              | solid      |
| `-->`   | filled triangle              | dashed     |
| `->>`   | open V                       | solid      |
| `-->>`  | open V                       | dashed     |
| `->o`   | small filled circle          | solid      |
| `-->o`  | small filled circle          | dashed     |
| `->x`   | × (cross)                    | solid      |
| `-->x`  | × (cross)                    | dashed     |
| `<-`    | filled triangle, head at `from` | solid   |
| `<--`   | filled triangle, head at `from` | dashed  |
| `<<-`   | open V, head at `from`       | solid      |
| `<<--`  | open V, head at `from`       | dashed     |

### Lifecycle and inline activation

Append a two-character marker right after the target identifier (before the
optional `:` label) to attach a lifecycle hint to a message:

| Suffix | Applies to | Effect                                                            |
| ------ | ---------- | ----------------------------------------------------------------- |
| `++`   | target     | Activate the target after this message (push an activation bar).  |
| `--`   | source     | Deactivate the source after this message (pop an activation bar). |
| `**`   | target     | Create the target lifeline at this message (top box drops down).  |
| `!!`   | target     | Destroy the target after this message (lifeline ends with an X).  |

Examples:

```
A -> B ++ : request
B --> A -- : reply
A -> C ** : new
C -> A !! : crash
```

Each suffix decomposes at parse time into a `Message` plus a follow-up
`Activate` / `Deactivate` / `Create` / `Destroy` event, so it composes with
existing `activate` / `deactivate` blocks. Suffixes are only accepted
immediately after the target identifier; other positions raise a
`ParserException`.

### Autonumber

`autonumber` prepends a running sequence number to every subsequent message's
label. Variants:

```
autonumber                       ' start=1, increment=1, format="%d"
autonumber 10                    ' start=10, increment=1
autonumber 10 5                  ' start=10, increment=5
autonumber 10 5 "<b>[%03d]</b>"  ' with a format string
autonumber "%03d"                ' format only; resets start=1, increment=1
autonumber stop                  ' pause numbering of subsequent messages
autonumber resume                ' resume from the current value
autonumber resume 100            ' resume from 100
```

Supported format placeholders: `%d` (plain integer) and `%0Nd` for `N` in 1–9
(zero-padded integer of width `N`). Any other characters in the format string
are kept as-is around the number. If the format string contains no `%d`-like
placeholder, the whole string is treated as a literal prefix and the number is
appended after a space (e.g. `autonumber "step"` produces `step 1`, `step 2`,
…). Messages parsed before any `autonumber` directive are left unnumbered.

### Arrow modifiers

Any arrow can carry a single bracketed modifier between its dashes:

| Modifier         | Effect                                                       |
| ---------------- | ------------------------------------------------------------ |
| `[hidden]`       | Reserves vertical space but draws no line (e.g. `-[hidden]->`). |
| `[#RRGGBB]`      | Strokes the arrow with the given hex color (also `#RGB` / `#AARRGGBB`). |
| `[#name]`        | Named color (`red`, `blue`, `lightgray`, `darkgreen`, …; case-insensitive). |

The modifier composes with any head/style variant — `--[#blue]->>` is a
dashed open-V arrow drawn in blue, `<-[#red]-` is a solid red backward
arrow, and so on.

### Page breaks (`newpage`)

`newpage` splits a single sequence into multiple logical pages within one
source. Each page shares the diagram's participants, header, footer, legend
and caption. The title belongs to the first page; others have the one after
their keyword (`newpage Section Two`). Participants keep their places, and
open activations and groups go on on the next page.

PlantUML makes an image of every page. Here the pages stand below each other
unless `PumlView(page: 2)` asks for one of them. `Diagram.pageCount` tells how
many there are, and `AutoLayout().layoutPages(...)` returns a scene for each.
`%page%` and `%lastpage%` in headers and footers count them.

Anything outside this table is not yet implemented.

### Text formatting

Most text-bearing positions — message labels, note bodies, participant display
names, group/box labels, and the title / caption / header / footer / legend
regions — accept a small subset of PlantUML's inline HTML and Markdown
formatting:

| Markup                          | Effect          |
| ------------------------------- | --------------- |
| `<b>bold</b>` / `**bold**`      | bold            |
| `<i>italic</i>` / `//italic//`  | italic          |
| `<u>under</u>` / `__under__`    | underlined      |
| `<s>strike</s>` / `--strike--`  | strikethrough   |
| `<w>wave</w>` / `~~wave~~`      | wavy underline  |
| `<&person>`                     | Open Iconic icon |
| `<color:red>x</color>`          | named color     |
| `<color:#FF8800>x</color>`      | hex color (`#RGB`, `#RRGGBB`, `#AARRGGBB`) |
| `<size:14>bigger</size>`        | font size in px |
| `<br>` / `\n`                   | line break      |

Tags nest, and unknown tags pass through as literal text so plain strings
containing angle brackets keep their original characters. Color names accept
the same set as arrow `[#color]` modifiers (case-insensitive).

### Styling (`skinparam`)

A small subset of PlantUML's `skinparam` directive is supported for tweaking
colors and font size on a per-diagram basis. Both the inline form and the
block form (with optional prefix) are accepted:

```
skinparam backgroundColor #FFF8E7
skinparam defaultFontSize 14

skinparam sequence {
  ArrowColor #003366
  LifeLineBackgroundColor #888888
}
```

Inside a block form, the prefix and the inner key are concatenated, so
`skinparam sequence { ArrowColor #Red }` is equivalent to
`skinparam sequenceArrowColor #Red`. Keys are matched case-insensitively;
unknown keys are silently ignored. Color values accept the same named or hex
forms as arrow `[#color]` modifiers; `defaultFontSize` accepts an integer.

| Key                                | Type  | Effect                                              |
| ---------------------------------- | ----- | --------------------------------------------------- |
| `backgroundColor`                  | color | Diagram canvas fill                                 |
| `defaultFontSize`                  | int   | Base font size for labels / notes / text regions    |
| `sequenceArrowColor`               | color | Default message arrow stroke (no explicit `[#color]`) |
| `sequenceLifeLineBackgroundColor`  | color | Activation bar fill                                 |
| `participantBackgroundColor`       | color | Actor box fill                                      |
| `participantBorderColor`           | color | Actor box stroke                                    |
| `noteBackgroundColor`              | color | Note fill                                           |
| `noteBorderColor`                  | color | Note stroke                                         |
| `shadowing`                        | bool or number | Shadows, 3 pixels away by default          |
| `boxPadding`                       | number | Room around `box ... end box`                       |
| `participantPadding`               | number | Room on both sides of participant boxes            |
| `titleBorderColor`, `legendFontColor`, … | | Colours, fonts, `BorderThickness` and `BorderRoundCorner` of `title`, `legend`, `header`, `footer` and `caption` |
| `handwritten`                      | bool  | Uneven lines                                        |

Two colours make a gradient: `#red-blue` runs down, `#red|blue` to the
right, and `/` and `\` along the diagonals.

### Class, object and ER diagrams

These parse to a `DescriptionDiagram` too, so the elements of component,
deployment and use case diagrams mix with them.

| Feature              | Syntax                                                    |
| -------------------- | --------------------------------------------------------- |
| Kinds                | `class`, `abstract`, `interface`, `enum`, `annotation`, `exception`, `entity`, `record`, `dataclass`, `metaclass`, `protocol`, `stereotype`, `struct` |
| Other shapes         | `object`, `map`, `diamond` / `<>`, `circle` / `()`, `json` |
| Names                | `class "Long name" as L`, `class Foo<T extends Bar>`       |
| Members              | `class Foo { ... }`, `Foo : member`                       |
| Visibility           | `+` public, `-` private, `#` protected, `~` package; also in front of `class` |
| Mandatory attribute  | `* id : int`                                              |
| Modifiers            | `{static}`, `{abstract}`, `{field}`, `{method}`           |
| Separators           | `--`, `..`, `==`, `__`, with a title as in `.. title ..`  |
| Map entry            | `UK => London`, `UK *-> London`                           |
| Spot                 | `class A << (S,#FF7700) Singleton >>`                     |
| Inheritance          | `class A extends B, C implements D`                       |
| Packages             | `package a.b { ... }`, `class a.b.Foo`, `set separator ::` |
| Notes on members     | `note right of A::member`                                 |
| Hiding               | `hide empty members`, `hide circle`, `hide private methods`, `hide <<S>> fields`, `show A methods` |

`skinparam classAttributeIconSize 0` prints the visibility as a character
instead of an icon.

| Relation              | Meaning                                              |
| --------------------- | ---------------------------------------------------- |
| `A <\|-- B`           | B inherits from A                                    |
| `A <\|.. B`           | B implements A                                       |
| `A *-- B`             | composition                                          |
| `A o-- B`             | aggregation                                          |
| `A --> B`, `A ..> B`  | association, dependency                              |
| `A \|\|--o{ B`        | crow's feet: `\|\|`, `\|o`, `}o`, `}\|`, `}`          |
| `A "1" *-- "*" B : has >` | multiplicities, label with reading direction     |
| `(A, B) .. C`         | association class                                    |
| `bar ()- A`           | lollipop interface                                   |
| `A::x --> B::y`       | link between members                                 |

### Use case, component and deployment diagrams

These share one syntax, and their elements mix freely. All of them parse to
a `DescriptionDiagram`.

| Feature              | Syntax                                              |
| -------------------- | --------------------------------------------------- |
| Actor                | `actor User` / `:Admin User: as Admin`              |
| Use case             | `usecase Login` / `(Place Order) as UC1`            |
| Component            | `component Web` / `[Auth Service] as Auth`          |
| Interface            | `interface "HTTP API" as HTTP` / `() "REST" as R`   |
| Port                 | `port p` / `portin p` / `portout p`                 |
| Other elements       | `node`, `artifact`, `cloud`, `database`, `queue`, `storage`, `folder`, `frame`, `file`, `card`, `rectangle`, `stack`, `hexagon`, `person`, `agent`, `action`, `process`, `collections`, `boundary`, `control`, `entity`, `circle`, `label` |
| Business variant     | `actor/ A` / `(Use case)/`                          |
| Container            | `package "Backend" { ... }`, nested to any depth    |
| Long label           | `component C [` ... `]`, with `--`, `==`, `..Title..` separators |
| Relationship         | `A --> B`, `A -> B`, `A -left-> B`, `A ..> B : uses` |
| Arrow ends           | `<\|`, `*`, `o`, `+`, `#`, `^`, `@`, `0`, `(`, `0)`, ... |
| Styles               | `A -[#red,dashed,thickness=2]-> B`, `node N #pink;line:red` |
| Notes                | `note right of A : text`, `note "text" as N`, `note on link` |
| Filters              | `hide`, `remove`, `restore` with names, `$tags`, `<<stereotypes>>`, `@unlinked` |
| Data                 | `json J { ... }`                                    |
| Direction            | `left to right direction`                           |
| Sprites              | `sprite $s [16x16/16] { ... }`, `<$s*2,color=red>` in texts, `<<$s>>`, `class A <<($s) x>>`; `sprite s <svg ...>...</svg>`; `archimate/business-process` and the other ArchiMate symbols are built in; `listsprite` alone shows your sprites, or the built-in ones without any |

SVG sprites may have paths, basic shapes, one-line texts, groups, transforms,
plain colours and linear gradients. CSS classes, masks and `<use>` are not
read.

Elements are placed in layers like Graphviz does, with containers kept
apart, so the arrangement is close to PlantUML's but not always the same.
Order inside a layer may differ where several orders are equally good.

### Activity diagrams

Activity diagrams describe a control flow as a sequence of actions joined by
decisions, loops, and parallel branches. The parser dispatches to an
`ActivityDiagram` when it sees a `start` / `stop` line, an `if (` / `while (`
header, a `repeat` / `fork` / `partition` keyword, or a `:Action;` line.

| Feature             | Syntax                                                |
| ------------------- | ----------------------------------------------------- |
| Start node          | `start`                                               |
| Stop node           | `stop`                                                |
| End node            | `end`                                                 |
| Action              | `:Process Order;`                                     |
| If / else           | `if (cond) then (yes)` … `else (no)` … `endif`        |
| Else if             | `elseif (cond) then (label)`                          |
| While loop          | `while (cond) is (yes)` … `endwhile (no)`             |
| Repeat loop         | `repeat` … `repeat while (cond)`                      |
| Fork                | `fork` … `fork again` … `end fork`                    |
| Partition           | `partition Name { ... }`                              |

Also supported: `switch` / `case`, `backward`, `break`, `split`,
`end merge`, swimlanes (`|Lane|`), connectors (`(A)`), arrow labels and
styles (`-[#red,dashed]-> text;`), notes, `kill` / `detach`, action colours
(`#pink:text;`), SDL shapes by stereotype (`:text; <<input>>`), and
`<style> activityDiagram { ... }`. Branches run side by side; add
`!pragma useVerticalIf on` to stack an `elseif` chain.

`goto` ends its branch without drawing the jump. The legacy
`(*) --> "A"` syntax is supported, too; it parses to a
`DescriptionDiagram`.

### State diagrams

The parser recognises them by a `state` declaration or by `[*]`, `[H]` or
`[H*]`, and returns a `DescriptionDiagram` whose elements have
`ElementKind.state` or one of the pseudo state kinds.

| Feature            | Syntax                                                  |
| ------------------ | ------------------------------------------------------- |
| State              | `state Idle`, `state "Long name" as s`, `s : text`      |
| Transition         | `A --> B : label`, `A -up-> B`, `A -[#red,dashed]-> B`, `A x->o B` |
| Start and end      | `[*]` (start as source, end as target)                  |
| History            | `[H]`, `[H*]`, `Outer[H]`                               |
| Composite state    | `state Outer { ... }`, `state Outer.Inner`              |
| Concurrent regions | `--` (stacked) or `\|\|` (side by side) inside a state   |
| Shapes             | `<<choice>>`, `<<fork>>`, `<<join>>`, `<<start>>`, `<<end>>`, `<<history>>`, `<<entryPoint>>`, `<<exitPoint>>`, `<<inputPin>>`, `<<outputPin>>`, `<<expansionInput>>`, `<<expansionOutput>>`, `<<sdlreceive>>` |
| Colours            | `state A #pink;line:red;line.dashed`, `##[dashed]blue`  |
| Others             | notes, `frame`, `json`, `hide empty description`, `skinparam stateDiagramEdgeLabelStyle node`, `<style> stateDiagram` |

State names are unique in the whole diagram.

### Timing diagrams

Drawn like PlantUML does: `robust`, `concise`, `rectangle`, `binary`,
`clock` and `analog` participants above a common time axis.

| Feature       | Syntax                                                        |
| ------------- | ------------------------------------------------------------- |
| Participants  | `robust "Web Browser" as WB`, `compact concise "User" as U`   |
| Clock         | `clock "C" as C with period 50 pulse 15 offset 10`            |
| Analog        | `analog "V" between 0 and 5 as V`, `V ticks num on multiple 1` |
| Times         | `@100`, `@+50`, `@1:15:00`, `@2024/01/30`, `@5 as :a`, `@:a+3`, `@C*2` |
| States        | `WB is Idle #pink : comment`, `{-}`, `{hidden}`, `{a,b}`, `WB has a,b` |
| By participant | `@WB`, then `0 is idle`, `+200 is busy`                      |
| Messages      | `U -> WB@+50 : URL`                                           |
| Constraints   | `WB@0 <-> @50 : {50 ms}`                                      |
| Others        | `highlight 200 to 450 #Gold : text`, `note top of U : text`   |
| Axis          | `scale 100 as 50 pixels`, `hide time-axis`, `manual time-axis`, `use date format "yy-MM"` |

`mode compact` and `<style> timingDiagram` work, too.

### EBNF diagrams

`@startebnf` draws the rules of a grammar as railroad diagrams, like
PlantUML does: terminals, names, `? special ?` sequences, `[a]`, `{a}`,
`{a}-`, `3 * a`, `a - b`, groups, and comments, which become notes on rules
and elements. Colours and fonts come from `<style>` (`ebnf`, also inside
`element`, and `note` in it). A rule that cannot be read shows
`Syntax error!`; the others are still drawn.

### Regex diagrams

`@startregex` draws a regular expression as a railroad diagram, like
PlantUML does: literals, classes, sets, alternation, repetition (`?`, `*`,
`+`, `{1,2}`), named groups and lookarounds. If there are several lines, the
last one is the expression. `!option useDescriptiveNames true` writes
`Digit` instead of `\d`, and `!option language` takes `en`, `de`, `fr`,
`ja` and `ko`.

### ER diagrams

Entity-relationship diagrams reuse the class-diagram infrastructure: the
parser recognizes the `entity` keyword as a class-kind header (when followed
by a `{ ... }` body or used with crow's foot relationship arrows) and
dispatches to the same `ClassLayout`. Entity headers render with an
`<<entity>>` stereotype label above the name.

| Feature              | Syntax                                              |
| -------------------- | --------------------------------------------------- |
| Entity               | `entity Customer { ... }`                           |
| Required field       | `* name : varchar` (leading `*`)                    |
| Field stereotype     | `* id : int <<PK>>` / `* customer_id : int <<FK>>`  |
| Section divider      | `--` / `..` / `==` (key fields / data fields split) |
| One-to-one           | `A ||--|| B`                                        |
| One-to-zero-or-one   | `A ||--o| B`                                        |
| One-to-zero-or-many  | `A ||--o{ B`                                        |
| One-to-one-or-many   | `A ||--|{ B`                                        |
| Zero-or-many-to-one  | `A }o--|| B`                                        |

Crow's foot relationship arrows encode cardinality on each endpoint with two
characters: `||` (exactly one), `o|` (zero or one), `o{` (zero or many), and
`|{` (one or many) on the right side; their mirrored forms `||`, `|o`,
`}o`, `}|` apply on the left side. The body between the endpoints accepts
the standard `--` (solid) and `..` (dashed) line styles. Each endpoint
renders as a dedicated crow's foot mark: a perpendicular tick for "one", a
small white circle for the "zero" part, and a three-pronged crow for the
"many" part.

### Object diagrams

Object diagrams reuse the class-diagram infrastructure: the parser recognizes
`object` and `map` headers (in addition to the class keywords) and dispatches
to the same `ClassLayout`. Object and map headers are rendered with an
underlined name per the UML convention for instances; `map` adds a `<<map>>`
stereotype label above the name.

| Feature             | Syntax                                          |
| ------------------- | ----------------------------------------------- |
| Object              | `object alice` (optionally followed by `{ ... }`) |
| Typed instance      | `object alice : Person`                         |
| Object attribute    | `name = "Alice"` (inside an `object` body)      |
| Map                 | `map config { ... }`                            |
| Map entry           | `host => "localhost"` (inside a `map` body)     |
| Object relationship | reuses class relationship arrows (`-->`, `--`, etc.) |

Attribute values are stored verbatim; surrounding double quotes are
stripped. Section dividers (`--`, `..`, `==`) are accepted inside object /
map bodies just like in class bodies.

### Mindmaps

`@startmindmap` draws trees like PlantUML. The number of signs is the level
of a node; several roots are drawn one below the other:

```
@startmindmap
* Root
** Branch A
*** Leaf A1
**_ Without a box
left side
**[#lightblue] Branch B <<important>>
**:Text of
several lines;
@endmindmap
```

| Feature          | Syntax                                                 |
| ---------------- | ------------------------------------------------------ |
| Levels           | `*`, `**`, …, `#`, `##`, … or `*` with indentation     |
| Sides            | `++` right, `--` left, `left side`, `right side`       |
| Direction        | `top to bottom direction`, `right to left direction`   |
| Without a box    | `**_ Text`                                             |
| Colour           | `**[#color] Text`                                      |
| Several lines    | `**:Text` … `;`, also with Creole and `<code>`         |
| Style            | `<<name>>` with `.name { }` in `<style>`               |

`<style>` knows `node`, `rootNode`, `leafNode`, `boxless`, `arrow`,
`:depth(n)`, `.name` and `.name *` with colours, fonts, `Padding`, `Margin`,
`RoundCorner`, `LineStyle`, `LineThickness`, `MaximumWidth` and
`HorizontalAlignment`. Shadows and gradients are drawn.

### WBS

`@startwbs` draws a work breakdown structure from the same kind of tree. The
first level lies side by side, deeper ones hang on a trunk:

```
@startwbs
* Business Plan
** Goals
***(sales) Increase sales
***< Reduce costs
** "Risks" as risks
*** Market risk
risks -> sales #red
@endwbs
```

Colours, text of several lines, nodes without a box and `<style>` work as in
mindmaps. In addition:

| Feature           | Syntax                                                |
| ----------------- | ----------------------------------------------------- |
| Side of the trunk | `***<`, `***>`, or `---` and `+++`                    |
| Names             | `**(name) Text`, `** "Text" as name`                  |
| Links             | `a -> b`, `a -> b #color`, `a -> b <<style>>`         |
| Join only         | `**_` without text hangs its children on the parent   |

Unlike PlantUML, further nodes of the first level are taken as children of
the root, and a tree may skip levels.

### JSON / YAML data diagrams

Data diagrams visualize a JSON or YAML value as a nested key/value
table. JSON diagrams use `@startjson` / `@endjson` and YAML
diagrams use `@startyaml` / `@endyaml`. The body between the
boundary markers is parsed as a single literal JSON or YAML
document; malformed input raises `ParserException`.

```
@startjson
{
  "name": "Alice",
  "age": 30,
  "tags": ["admin", "user"],
  "address": {
    "city": "Seoul",
    "zip": "12345"
  }
}
@endjson
```

```
@startyaml
name: Alice
age: 30
tags:
  - admin
  - user
address:
  city: Seoul
  zip: "12345"
@endyaml
```

Every object and list is a table of its own, with arrows to what is inside
it. Texts may contain Creole markup, and `\\n` in a JSON string breaks the
line. Before the data there may be

- `#highlight "key" / "0" / "key"`, where lists count from 0 and `**`
  stands for any number of steps; `<<name>>` at the end uses the style
  `.name`,
- `<style>` with `jsonDiagram` or `yamlDiagram`, and in them `node`
  (`header`, `separator`), `arrow` and `highlight`,
- `title`, `legend`, `scale` and the other common statements.

YAML covers mappings, lists, quoted and block scalars (`|`, `>`),
`[a, b]`, comments, anchors, aliases and merge keys. Inline mappings
(`{a: 1}`) stay text, as in PlantUML.

### Gantt diagrams

Gantt diagrams describe a project schedule as a sequence of dated
tasks, milestones, and section dividers. They use a dedicated
`@startgantt` / `@endgantt` boundary; each body line is one
declaration parsed in source order:

```
@startgantt
Project starts 2026-01-01
[Design] lasts 10 days
[Prototype] lasts 14 days
[Prototype] starts at [Design]'s end
[Implementation] lasts 21 days
[Implementation] starts at [Prototype]'s end
[Testing] lasts 7 days
[Testing] starts at [Implementation]'s end
-- Milestone --
[Release] happens at [Testing]'s end
@endgantt
```

| Feature              | Syntax                                              |
| -------------------- | --------------------------------------------------- |
| Diagram boundary     | `@startgantt` / `@endgantt`                         |
| Project start        | `Project starts YYYY-MM-DD`                         |
| Task duration        | `[Name] lasts N days` (also `weeks` / `months`)     |
| Task explicit start  | `[Name] starts YYYY-MM-DD`                          |
| Task chained start   | `[Name] starts at [Other]'s end` (also `'s start`)  |
| Milestone            | `[Name] happens at [Other]'s end`                   |
| Section divider      | `-- Title --`                                       |

Also supported: `requires`, `on {Resource:50%}`, `is N% completed`,
`is colored in`, `[A] -> [B]`, `starts N days after`, pauses, closed days
(`saturday are closed`), named dates, notes, `printscale` with zoom,
`language`, and `<style> ganttDiagram { ... }`. An end date is inclusive.
Durations are given in minutes, hours, days, weeks, months or years; a task
shared by several resources, or done part-time, may end at a time of day.

### Network diagrams

`@startnwdiag` draws networks as bars with their servers below, like
PlantUML does. A server that is in several networks is one box with a line to
each of them; the `nwdiag { ... }` wrapper is optional:

```
@startnwdiag
nwdiag {
  internet [shape = cloud];
  internet -- web01;

  network dmz {
    address = "210.0.0.0/24"
    web01 [address = "210.0.0.1, 210.0.0.20"];
    web02 [address = "210.0.0.2", description = "<&cog*2>\nweb"];
  }
  network internal {
    address = "172.0.0.0/24"
    color = palegreen
    web01;
    db01 [address = "172.0.0.100", shape = database];
  }
  group {
    color = "#FFAAAA"
    description = "Restarted nightly"
    web02;
    db01;
  }
}
@endnwdiag
```

| Feature    | Syntax                                                         |
| ---------- | -------------------------------------------------------------- |
| Network    | `network NAME { ... }` with `address`, `description`, `color`, `width = full` |
| Server     | `NAME [address = "...", description = "...", shape = ..., color = ...]` |
| Group      | `group { ... }` with `description` and `color`, in or outside a network |
| Connection | `a -- b`                                                       |

Shapes are those of deployment diagrams (`cloud`, `database`, `node`, ...).
Colours and fonts come from `<style> nwdiagDiagram` with `network`,
`server`, `arrow` and `group`.

### Salt wireframes

Salt diagrams describe lightweight UI mockups using a tabular widget
syntax. They use a dedicated `@startsalt` / `@endsalt` boundary; the
body is wrapped in `{` `}` and each subsequent line is one row of
cells separated by `|`:

```
@startsalt
{
  Name | "Alice"
  Age  | "30"
  [Submit] | [Cancel]
  (X) Option 1
  ( ) Option 2
  [X] Checked
  [ ] Unchecked
  --
  Done
}
@endsalt
```

| Widget or container | Syntax                                              |
| ------------------- | --------------------------------------------------- |
| Text                | `Name`, `.` for an empty cell                       |
| Button              | `[Submit]`                                          |
| Text field          | `"Alice   "`; blanks make it wider                  |
| Radio button        | `(X) on`, `() off`                                  |
| Checkbox            | `[X] on`, `[] off`                                  |
| Drop list           | `^closed^`, `^open^^ item 1^^ item 2^`              |
| Separator           | `--`, `==`, `..`, `~~`                              |
| Cells               | `a \| b`; `*` continues the cell on the left        |
| Frame               | `{+` around, `{#` all lines, `{!` vertical, `{-` horizontal |
| Group box           | `{^"Title"`                                         |
| Scroll bars         | `{S`, `{SI` vertical, `{S-` horizontal              |
| Tree                | `{T` with `+ a`, `++ b \| cell`; `{T#`, `{T!`, `{T-`, `{T+` |
| Tabs                | `{/ A \| B }`, below each other on separate lines   |
| Menu                | `{* File \| Edit` and `File \| New \| - \| Quit }`  |
| Sprite              | `<<name` ... `>>`, then `<<name>>`                  |

Containers nest, and `{{salt ... }}` puts a wireframe into an activity or
the label of an element. `!option handwritten true` draws uneven
lines.

### Preprocessor

Before lexing, the source string is run through a small PlantUML-style
preprocessor that handles macro substitution, conditional inclusion,
and file includes. Sources that don't use any `!` directives pass
through verbatim.

| Directive                          | Effect                                                  |
| ---------------------------------- | ------------------------------------------------------- |
| `!define NAME value`               | Define a simple text macro; later occurrences of `NAME` expand to `value`. |
| `!define NAME(a,b) body`           | Function-like macro; `NAME(x,y)` expands to `body` with `a` / `b` replaced by `x` / `y`. |
| `!undef NAME`                      | Remove a previously defined macro.                      |
| `!if expr` … `!elseif expr` … `!else` … `!endif` | Conditional inclusion; nests freely.       |
| `!include path`                    | Inline the contents of `path` (resolved via the host's `FileLoader`). |
| `!include path!sub_id`             | Include only the named subsection of `path`.            |
| `!includesub path!sub_id`          | Same as `!include path!sub_id`.                         |
| `!startsub id` / `!endsub`         | Capture content into a named bin reusable by `!includesub`. |
| `!pragma key value`                | Reserved for engine settings; ignored.                  |

Further directives: `!$x = expr` (and `?=`, `!local`, `!global`),
`!function` / `!return`, `!procedure`, `!unquoted`, `!while`, `!foreach`,
`!ifdef` / `!ifndef`, `!definelong`, `!include_once`, `!assert`, `!exit`.
Expressions cover integers, strings, JSON arrays and objects, `+ - * /`,
comparisons, `&& || !`, function calls, `defined(NAME)` and most of
PlantUML's `%builtin()` functions. `%date()` names months in English, and
`%getenv()` / `%filename()` are always empty.

`!theme name` selects one of PlantUML's 43 themes, such as `cerulean`,
`plain` or `sketchy`; `%get_all_theme()` lists them. Skin parameters and
styles after the theme override it. `$success()`, `$failure()` and
`$warning()` colour messages in the themes that have them.
`!theme name from path` loads `path/puml-theme-name.puml` with the
`FileLoader`. Themes name fonts such as Verdana; where one is missing, the
`fontFamily` of `PumlView` is used.

`$variables` and calls are expanded everywhere; `!define` macros are left
alone inside double quotes.

`!include <archimate/Archimate>` is built in, with element, group,
junction and relation macros. Other `<library/...>` includes
are passed to the `FileLoader` with their angle brackets.

`!include` resolves paths through a pluggable `FileLoader`:

```dart
typedef FileLoader = String Function(String path);
```

In Flutter UI code, pass one through `PumlView(fileLoader: ...)`. The
default is `null`, which leaves `!include` / `!includesub` unsupported
(any attempt raises `PreprocessorException`) — fine for inline sources.
The following directives are reserved but not yet implemented:
`!function`, `!procedure`, `!return`, `!include_many`.

### Pictures

`<img:logo.png>`, `<img:https://example.com/logo.png{scale=0.5}>` and
`sprite $logo logo.png` get their bytes from the host, so that the package
itself never opens files or connections:

```dart
typedef ImageLoader = Future<Uint8List?> Function(String source);

PumlView(
  source: source,
  imageLoader: (source) async =>
      (await rootBundle.load('assets/$source')).buffer.asUint8List(),
)
```

The diagram is drawn at once and again when the pictures are there. Those
that cannot be read show as `(Cannot decode)`. `data:` pictures need no
loader. A source you do not trust can name any address; check it in the
loader before fetching.

## Architecture

The pipeline is split into independent modules under `lib/src/`:

```
source ─▶ preprocessor ─▶ lexer ─▶ parser ─▶ ast ─▶ layout ─▶ scene ─▶ render ─▶ widget
```

- **`preprocessor`** — handles `!define` / `!if` / `!include` / `!startsub`
  before the lexer ever runs. Pure Dart, no Flutter, no `dart:io`.
- **`lexer`** — finds the diagrams in the source and tells their types apart. Pure Dart, no Flutter.
- **`parser`** — recursive-descent parse into a typed AST. Pure Dart.
- **`ast`** — sealed `Diagram` / `SequenceEvent` hierarchy.
- **`layout`** — assigns positions and sizes via a pluggable `TextMeasurer`.
  Pure Dart given a measurer; ships with a Flutter `TextPainter`-based one.
- **`scene`** — geometry-only shape list (`SceneBox`, `SceneLine`,
  `SceneNote`, `SceneText`).
- **`render`** — paints the scene onto a Flutter `Canvas`.
- **`widget`** — `PumlView` ties it all together inside `CustomPaint`.

Each module has dedicated unit tests under `test/`. Renderer regressions are
caught by macOS-platform golden tests in `test/golden/`.

## Roadmap

- [x] Class diagrams (shared layered graph layout; lightweight orthogonal routing with lane separation)
- [x] Use case, component and deployment diagrams (all element shapes, nested containers, layered layout)
- [x] Activity diagrams (every block, swimlanes, notes, connectors, Creole text, `skinparam` and `<style>`)
- [x] State diagrams (pseudo states, composite states, concurrent regions, history, entry and exit points, notes)
- [x] Timing diagrams (robust + concise lanes, `@time` cursor, state changes, arrow annotations)
- [ ] PNG/SVG export

## Development

```bash
flutter pub get
flutter analyze
flutter test --exclude-tags golden     # fast unit/widget tests
flutter test --tags golden             # macOS-only render goldens
flutter test --tags golden --update-goldens  # regenerate baselines
```

Goldens are generated on macOS; rendering differences across platforms mean
they're tagged and excluded from the default test run. Regenerate them on the
same OS as the CI golden-check job to avoid spurious diffs.

## License

MIT — see [LICENSE](LICENSE).

The bundled Open Iconic font is licensed under the SIL OFL 1.1 — see
[fonts/open-iconic-LICENSE.txt](fonts/open-iconic-LICENSE.txt).
