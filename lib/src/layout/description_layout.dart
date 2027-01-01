import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../parser/description_parser.dart' show elementKinds;
import '../text/colors.dart' as text_colors;
import '../text/style_block.dart';
import 'decoration_wrapper.dart';
import 'element_shapes.dart';
import 'graph/cluster_layout.dart';
import 'layout.dart';
import 'scene.dart';
import 'sprites.dart';
import 'text_block.dart';
import 'text_measurer.dart';

part 'class_box.dart';
part 'state_box.dart';

/// Class, object, state, component, deployment, use case and legacy activity
/// diagrams.
class DescriptionLayout implements DiagramLayout {
  const DescriptionLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! DescriptionDiagram) {
      throw ArgumentError('DescriptionLayout expects DescriptionDiagram');
    }
    return _Drawing(diagram, measurer).draw();
  }
}

const _ink = Color(0xFF181818);
const _fill = Color(0xFFF1F1F1);
const _noteFill = Color(0xFFFEFFDD);
const _clear = Color(0x00000000);

/// Colours and fonts, from the most specific source to the default:
/// inline style, stereotype, element kind.
class _Theme {
  final StyleSheet? sheet;
  final Map<String, String> skin;

  _Theme(this.sheet, Map<String, String> skinparams)
      : skin = {for (final e in skinparams.entries) _normalize(e.key): e.value};

  static final _stereotype = RegExp(r'<<\s*(.*?)\s*>>');

  /// `rectangle<<x>>roundcorner` and `rectangleroundcorner<<x>>` are one key.
  static String _normalize(String key) {
    final names = _stereotype.allMatches(key).map((m) => '<<${m[1]}>>').join();
    return key.replaceAll(_stereotype, '').replaceAll(' ', '') + names;
  }

  static List<String> namesOf(ElementKind kind) => [
        if (kind == ElementKind.actor) 'usecaseactor',
        if (kind == ElementKind.portIn || kind == ElementKind.portOut) 'port',
        if (kind == ElementKind.classifier)
          'class'
        else
          kind.name.toLowerCase(),
        if (kind == ElementKind.sdlReceive ||
            kind == ElementKind.history ||
            kind == ElementKind.deepHistory)
          'state',
      ];

  /// [container]: for an element with others inside.
  String? of(ElementKind kind, List<String> stereotypes, String property,
      {bool container = false}) {
    final p = property.toLowerCase();
    final names = namesOf(kind);
    for (final s in stereotypes) {
      final tag = '<<${s.toLowerCase()}>>';
      for (final name in names) {
        final v = skin['$name$p$tag'];
        if (v != null) return v;
      }
      final styled = [
        for (final name in names) _sheet('.${s.toLowerCase()}.$name', p),
        _sheet('.${s.toLowerCase()}', p),
      ].nonNulls.firstOrNull;
      if (styled != null) return styled;
    }
    for (final name in names) {
      final v = skin['$name$p'] ?? _sheet(container ? '$name+' : name, p);
      if (v != null) return v;
    }
    return _sheet('element', p) ?? _sheet('', p);
  }

  String? _sheet(String selector, String property) {
    for (final diagram in const [
      'classDiagram',
      'objectDiagram',
      'stateDiagram',
      'componentDiagram',
      'deploymentDiagram',
      'usecaseDiagram',
    ]) {
      final other = switch (property) {
        'bordercolor' => 'linecolor',
        'borderthickness' => 'linethickness',
        _ => null,
      };
      final v = sheet?.value(diagram, selector, property) ??
          (other == null ? null : sheet?.value(diagram, selector, other));
      if (v != null) return v;
    }
    return null;
  }

  /// First of [keys] given as a global skin parameter.
  String? any(List<String> keys) {
    for (final k in keys) {
      final v = skin[k.toLowerCase()];
      if (v != null) return v;
    }
    return null;
  }

  static Color? color(String? raw) {
    if (raw == null) return null;
    if (raw.toLowerCase() == 'transparent') return _clear;
    return text_colors.tryParseColor(raw);
  }

  TextStyle font(
    TextStyle base, {
    String? color,
    String? size,
    String? name,
    String? style,
  }) {
    final s = (style ?? '').toLowerCase();
    return base.copyWith(
      color: _Theme.color(color),
      fontSize: size == null ? null : double.tryParse(size),
      fontFamily: name,
      fontWeight: s.contains('bold')
          ? FontWeight.bold
          : s.contains('plain')
              ? FontWeight.normal
              : null,
      fontStyle: s.contains('italic') ? FontStyle.italic : null,
    );
  }
}

/// Texts and size of a package without content.
class _Folder {
  final TextBlock title;
  final Offset titleAt;
  final TextBlock? body;
  final Offset bodyAt;
  final Size size;
  const _Folder(this.title, this.titleAt, this.body, this.bodyAt, this.size);
}

/// A placed or measured element.
class _Item {
  final DescriptionElement element;
  final TextBlock text;

  /// Size of the whole drawing and position of its anchor inside it.
  final Size size;
  final Offset anchor;

  /// Room the layout keeps around the anchor.
  final EdgeInsets extent;
  int? node;

  /// Top left corner relative to the node when several items share it.
  Offset? offset;
  int? cluster;

  /// The container of a port.
  _Item? parent;
  Rect rect = Rect.zero;

  /// Where the node ended up.
  Offset point = Offset.zero;

  /// Areas where links end.
  List<Path> outline = const [];

  _Item(this.element, this.text, this.size, this.anchor, [EdgeInsets? extent])
      : extent = extent ??
            EdgeInsets.fromLTRB(anchor.dx, anchor.dy, size.width - anchor.dx,
                size.height - anchor.dy);
}

class _Drawing {
  final DescriptionDiagram diagram;
  final TextMeasurer measurer;
  final _Theme theme;
  final _items = <String, _Item>{};
  final _shapes = <SceneShape>[];

  /// Compartments of classes, objects and maps by element.
  final _boxes = <String, _ClassBox>{};

  /// Of the packages without content.
  final _folders = <String, _Folder>{};

  /// States with content of their own.
  final _inner = <String, _InnerDrawing>{};

  _Drawing(this.diagram, this.measurer)
      : theme = _Theme(diagram.style, diagram.skinparams);

  late final String _actorStyle =
      theme.any(['actorstyle'])?.toLowerCase() ?? '';
  late final String _componentStyle =
      theme.any(['componentstyle'])?.toLowerCase() ?? '';
  late final TextStyle _baseFont = theme.font(
    const TextStyle(color: Color(0xFF000000), fontSize: 14),
    color: theme.any(['defaultfontcolor']),
    size: theme.any(['defaultfontsize']),
    name: theme.any(['defaultfontname']),
    style: theme.any(['defaultfontstyle']),
  );
  late final TextStyle _linkFont = theme.font(
    _baseFont.copyWith(
        fontSize: theme.any(['defaultfontsize']) == null ? 13 : null),
    color: _arrow('fontcolor'),
    size: _arrow('fontsize'),
    name: _arrow('fontname'),
    style: _arrow('fontstyle'),
  );

  /// Arrow settings may be nested in the block of an element.
  String? _arrow(String property) =>
      theme.any([
        'arrow$property',
        for (final k in ElementKind.values)
          for (final name in _Theme.namesOf(k)) '${name}arrow$property',
      ]) ??
      theme._sheet('arrow', property) ??
      (property.startsWith('font') ? theme._sheet('', property) : null);

  ElementKind _kindOf(DescriptionElement e) {
    if (e.kind == ElementKind.component && _componentStyle == 'rectangle') {
      return ElementKind.rectangle;
    }
    if (e.kind == ElementKind.package) {
      final style = theme.any(['packagestyle'])?.toLowerCase();
      return switch (style) {
        'rectangle' || 'rect' => ElementKind.rectangle,
        'node' => ElementKind.node,
        'frame' => ElementKind.frame,
        'cloud' => ElementKind.cloud,
        'database' => ElementKind.database,
        _ => ElementKind.package,
      };
    }
    return e.kind;
  }

  Scene draw() {
    final decorations = diagram.decorations;
    var scene = diagram.elements.isEmpty
        ? Scene.empty
        : _compose(const EdgeInsets.fromLTRB(6, 12, 15, 15));
    if (decorations.mainframe case final label?) {
      scene = _mainframe(scene, label);
    }
    return wrapWithDecorations(
      Scene(
        size: scene.size,
        shapes: scene.shapes,
        background: decorations.skin.backgroundColor ??
            _Theme.color(theme._sheet('', 'backgroundcolor')),
      ),
      decorations,
      measurer,
      drawMainframe: false,
    );
  }

  Scene _mainframe(Scene scene, String label) {
    final look = diagram.decorations.looks['mainframe'];
    final title =
        TextBlock([(label, look?.on(_baseFont) ?? _baseFont)], measurer);
    final r = Rect.fromLTRB(
        5,
        10,
        math.max(scene.size.width + 27, title.size.width + 30),
        scene.size.height + 37);
    final x = r.left + title.size.width + 13, y = r.top + title.size.height + 3;
    return Scene(size: Size(r.right + 11, r.bottom + 15), shapes: [
      mainframeShape(r, Offset(x, y), look),
      ...(() {
        final shapes = <SceneShape>[];
        title.paint(shapes, Offset(r.left + 3, r.top + 1));
        return shapes;
      })(),
      for (final shape in scene.shapes) translateShape(shape, 10, 37.5),
    ]);
  }

  /// Lays out and draws the elements, without decorations.
  Scene _compose(EdgeInsets margin) {
    final graph = ClusterGraph(
      nodeGap: double.tryParse(theme.any(['nodesep']) ?? '') ?? 18,
      layerGap: double.tryParse(theme.any(['ranksep']) ?? '') ?? 36,
      leftToRight: diagram.leftToRight,
    );
    for (final e in diagram.elements) {
      _add(graph, e, null);
    }
    _arrangeLoose(graph, diagram.elements);
    final edges = _addLinks(graph);
    final placed = graph.layout();

    var bounds = placed.bounds;
    for (final e in diagram.allElements) {
      for (final child in e.children) {
        _items[child.id]?.parent = _items[e.id];
      }
    }
    for (final item in _items.values) {
      if (item.cluster != null) {
        item.rect = placed.clusters[item.cluster!];
      }
    }
    for (final item in _items.values) {
      if (item.node == null || !_isPort(_kindOf(item.element))) continue;
      final r = _portName(item, placed.nodes[item.node!]);
      bounds = bounds.expandToInclude(Rect.fromLTRB(
          r.left + margin.left,
          r.top + margin.top,
          r.right + 6 - margin.right,
          r.bottom + 6 - margin.bottom));
    }
    for (final item in _items.values) {
      final kind = _kindOf(item.element);
      if (item.node == null ||
          item.cluster != null ||
          item.text.lines.isEmpty ||
          kind != ElementKind.circle && kind != ElementKind.interface) {
        continue;
      }
      item.rect = placed.nodes[item.node!] - item.anchor & item.size;
      final (above, below) = _labelsAround(item);
      for (final r in [above, below]) {
        if (r.isEmpty) continue;
        bounds = Rect.fromLTRB(
          math.min(bounds.left, r.left + margin.left),
          math.min(bounds.top, r.top + margin.top),
          math.max(bounds.right, r.right + 6 - margin.right),
          math.max(bounds.bottom, r.bottom + 6 - margin.bottom),
        );
      }
    }
    final origin = Offset(margin.left, margin.top) - bounds.topLeft;
    for (final item in _items.values) {
      if (item.node != null) item.point = placed.nodes[item.node!] + origin;
      item.rect = item.cluster != null
          ? placed.clusters[item.cluster!].shift(origin)
          : placed.nodes[item.node!] + (item.offset ?? -item.anchor) + origin &
              item.size;
    }
    for (final item in _items.values) {
      if (item.cluster != null) _drawContainer(item);
    }
    for (final item in _items.values) {
      if (item.cluster == null) _drawElement(item);
    }
    for (final (link, edge, reversed) in edges) {
      if (edge == null) {
        final (at, label) = _loopPlace(link);
        _drawLink(link, [at], label);
        continue;
      }
      final bent = theme.any(['linetype'])?.toLowerCase() == 'polyline';
      final route = [
        for (final p
            in (bent ? placed.corners[edge] : null) ?? placed.edges[edge])
          p + origin
      ];
      final curve = placed.curves[edge]?.map((p) => p + origin).toList();
      _drawLink(link, reversed ? route.reversed.toList() : route,
          placed.labels[edge]?.shift(origin),
          curve: reversed ? curve?.reversed.toList() : curve);
    }
    for (final item in _items.values) {
      if (item.element.kind == ElementKind.note) _drawNote(item);
    }
    return Scene(size: margin.inflateSize(bounds.size), shapes: _shapes);
  }

  // ------------------------------------------------------------ measuring

  TextStyle _font(DescriptionElement e, {bool inline = true}) {
    final base = theme.font(
      theme.any(['defaultfontsize']) == null &&
              (e.kind == ElementKind.note || e.kind == ElementKind.activity)
          ? _baseFont.copyWith(fontSize: e.kind == ElementKind.note ? 13 : 12)
          : _baseFont,
      color: theme.of(e.kind, e.stereotypes, 'fontcolor'),
      size: theme.of(e.kind, e.stereotypes, 'fontsize'),
      name: theme.of(e.kind, e.stereotypes, 'fontname'),
      style: theme.of(e.kind, e.stereotypes, 'fontstyle'),
    );
    final style = e.style.text == null || !inline
        ? base
        : base.copyWith(color: e.style.text);
    return e.children.isNotEmpty && e.kind != ElementKind.state ||
            e.kind == ElementKind.package &&
                (diagram.classes || _kindOf(e) == ElementKind.package)
        ? style.copyWith(fontWeight: FontWeight.bold)
        : style;
  }

  /// A sprite takes the place of the stereotypes; those of states select a
  /// shape or a style.
  List<String> _shownStereotypes(DescriptionElement e) => e.sprite != null ||
          diagram.hideStereotypes ||
          diagram.unlinkedInRow ||
          e.kind == ElementKind.state
      ? const []
      : e.stereotypes;

  TextBlock _text(DescriptionElement e) {
    final font = _font(e);
    return TextBlock([
      for (final s in _shownStereotypes(e))
        (
          '«$s»',
          font.copyWith(
              fontStyle: FontStyle.italic, fontWeight: FontWeight.normal)
        ),
      if (e.label.isNotEmpty) (e.label, font),
    ], measurer);
  }

  void _add(ClusterGraph graph, DescriptionElement e, int? parent) {
    if (e.children.isEmpty || _standsAlone(e)) {
      final item = _measure(e);
      // Notes on the same side of an element are stacked into one node.
      final stack = _stackOf(e);
      if (stack.length > 1) {
        _items[e.id] = item;
        if (!identical(stack.last, e)) return;
        final sizes = [for (final n in stack) _items[n.id]!.size];
        final width = sizes.map((s) => s.width).reduce(math.max);
        final height = sizes.fold(-8.0, (h, s) => h + s.height + 8);
        final node = graph.addNode(
          extent:
              EdgeInsets.symmetric(horizontal: width / 2, vertical: height / 2),
          cluster: parent,
        );
        var y = -height / 2;
        for (final n in stack) {
          final other = _items[n.id]!;
          final left = e.side == LinkDirection.left;
          other
            ..node = node
            ..offset =
                Offset(left ? width / 2 - other.size.width : -width / 2, y);
          y += other.size.height + 8;
        }
        return;
      }
      _items[e.id] = item
        ..node = graph.addNode(
          extent: _roomWithLoops(item),
          cluster: parent,
          isPort: parent != null && _isPort(e.kind),
        );
      return;
    }
    final kind = _kindOf(e);
    if (kind == ElementKind.state) {
      final text = _text(e), about = _description(e).size;
      final cluster = graph.addCluster(
        parent: parent,
        margin: EdgeInsets.fromLTRB(
            16,
            text.size.height +
                (about.height == 0 ? 0 : about.height + 5) +
                26.5,
            16,
            16),
        minWidth: math.max(text.size.width + 20, about.width + 10),
      );
      _items[e.id] = _Item(e, text, Size.zero, Offset.zero)..cluster = cluster;
      final content = _contentOf(e);
      for (final c in content) {
        _add(graph, c, cluster);
      }
      _arrangeLoose(graph, content);
      return;
    }
    final text = _text(e);
    final room = titleRoom(kind);
    final titled = text.size.height > 0;
    final extra = kind == ElementKind.database
        ? 15.0
        : kind == ElementKind.node
            ? 10.0
            : 0.0;
    final cluster = graph.addCluster(
      parent: parent,
      margin: EdgeInsets.fromLTRB(
        16,
        titled ? room.top + text.size.height + room.below : 16 + extra,
        switch (kind) {
          ElementKind.node || ElementKind.action || ElementKind.queue => 26,
          _ => 16,
        },
        kind == ElementKind.node ? 20 : 16,
      ),
      minWidth: text.size.width +
          switch (kind) {
            ElementKind.component || ElementKind.artifact => 50,
            ElementKind.node => 40,
            ElementKind.stack || ElementKind.hexagon => 15,
            _ => 22,
          },
    );
    _items[e.id] = _Item(e, text, Size.zero, Offset.zero)..cluster = cluster;
    for (final c in e.children) {
      _add(graph, c, cluster);
    }
    _arrangeLoose(graph, e.children);
  }

  /// The notes left or right of the same element as the note [e].
  List<DescriptionElement> _stackOf(DescriptionElement e) {
    if (e.attachedTo == null ||
        e.side != LinkDirection.left && e.side != LinkDirection.right) {
      return const [];
    }
    return [
      for (final n in diagram.allElements)
        if (n.attachedTo == e.attachedTo && n.side == e.side) n
    ];
  }

  Set<String> get _linked => {
        for (final l in diagram.links) ...[l.from, l.to],
        for (final e in diagram.allElements)
          if (e.attachedTo != null) ...[e.id, e.attachedTo!],
      };

  /// Puts elements without links into a roughly square grid. In state
  /// diagrams they come first, with all that stands for itself.
  void _arrangeLoose(ClusterGraph graph, List<DescriptionElement> siblings) {
    final linked = _linked;
    if (diagram.unlinkedInRow) {
      graph.keepTogether([
        for (final e in siblings)
          if (e.children.isEmpty
              ? !linked.contains(e.id) && !_isPort(e.kind)
              : _standsAlone(e))
            _items[e.id]!.node!
      ], leading: true);
      return;
    }
    final loose = [
      for (final e in siblings)
        if (!e.container && !linked.contains(e.id) && !_isPort(e.kind))
          _items[e.id]!.node!
    ];
    if (loose.length < 3) return;
    graph.keepTogether(loose);
    final columns = math.sqrt(loose.length).ceil();
    for (var i = 0; i + columns < loose.length; i++) {
      graph.addEdge(loose[i], loose[i + columns]);
    }
  }

  _Item _measure(DescriptionElement e) {
    final kind = _kindOf(e);
    if (e.classifier != null) {
      final box = _boxes[e.id] = _classBox(e);
      return _Item(e, box.header, box.size, box.size.center(Offset.zero));
    }
    if (kind == ElementKind.state) {
      final inner = e.children.isEmpty ? null : _inner[e.id] = _drawInside(e);
      final size = inner?.size ?? _stateSize(e);
      return _Item(e, _text(e), size, size.center(Offset.zero));
    }
    if (kind == ElementKind.json) {
      final title = TextBlock([(e.label, _font(e))], measurer);
      final table = _DataTable(e.data, _font(e), measurer);
      final width = math.max(title.size.width + 10, table.size.width);
      final size = Size(width, title.size.height + 4 + table.size.height);
      return _Item(e, title, size, size.center(Offset.zero));
    }
    if (e.kind == ElementKind.package &&
        (diagram.classes || kind == ElementKind.package)) {
      final folder = _folders[e.id] = _folder(e, kind);
      final size = folder.size;
      return _Item(e, folder.title, size, size.center(Offset.zero));
    }
    var text = _text(e);
    final least = _minWidth(e);
    if (text.size.width < least &&
        !isIcon(kind) &&
        kind != ElementKind.usecase) {
      text = TextBlock.raw(text.lines, Size(least, text.size.height));
    }
    if (kind == ElementKind.note) {
      final size =
          const EdgeInsets.fromLTRB(6, 5, 15, 5).inflateSize(text.size);
      return _Item(e, text, size, size.center(Offset.zero));
    }
    final sprite = findSprite(e.sprite, diagram.sprites);
    final picture = sprite == null ? Size.zero : spriteSize(sprite);
    if (isIcon(kind)) return _measureIcon(e, kind, text);

    final content = Size(
        math.max(text.size.width, picture.width) +
            (e.business && kind == ElementKind.usecase ? 14 : 0),
        text.size.height + picture.height);
    if (kind == ElementKind.usecase) {
      // Smallest ellipse of the text's proportions around the text.
      final ratio =
          (content.height / math.max(content.width, 1)).clamp(0.2, 0.8);
      final w = content.width / 2, h = content.height / 2 / ratio;
      final rx = math.sqrt(w * w + h * h);
      final size = Size(rx * 2 + 6, rx * ratio * 2 + 6);
      return _Item(e, text, size, size.center(Offset.zero));
    }
    var size = _insets(kind).inflateSize(content);
    if (kind == ElementKind.activity) {
      size = Size(size.width, content.height + 18);
    } else if (kind == ElementKind.folder) {
      size = Size(math.max(70, size.width), size.height);
    } else if (kind == ElementKind.person) {
      size = Size(size.width, size.height + 2 * personHead(size));
    }
    return _Item(e, text, size, size.center(Offset.zero));
  }

  /// Component diagrams show the code of a package in the tab, and the name
  /// below when it is a different one; class diagrams always the name.
  _Folder _folder(DescriptionElement e, ElementKind kind) {
    final font = _font(e);
    final plain = font.copyWith(fontWeight: FontWeight.normal);
    // The name of a shape as stereotype gives the look of components.
    final classes = diagram.classes && !_namesShape(e);
    if (kind != ElementKind.package) {
      final title = _text(e);
      final name = TextBlock([(e.label, font)], measurer);
      final edge = kind == ElementKind.node ? 10.0 : 0.0;
      return _Folder(
        title,
        Offset(10, 2 + edge),
        null,
        Offset.zero,
        Size(title.size.width + 20 + edge,
            math.max(2 * name.size.height + 20, title.size.height + 10)),
      );
    }
    final code = e.id.trim();
    final named = !classes && code != e.label && code.isNotEmpty;
    final title = TextBlock([(named ? code : e.label, font)], measurer);
    final body = TextBlock([
      for (final s in _shownStereotypes(e))
        ('«$s»', plain.copyWith(fontStyle: FontStyle.italic)),
      if (named) (e.label, plain),
    ], measurer);
    final band = title.size.height + 6;
    if (!classes) {
      return _Folder(
        title,
        const Offset(10, 3),
        body,
        Offset(10, band + 7),
        Size(math.max(title.size.width + 42, body.size.width + 20),
            band + 17 + body.size.height),
      );
    }
    final width = math.max(title.size.width + 20, body.size.width + 22);
    return _Folder(
      title,
      const Offset(4, 2),
      body,
      Offset((width - body.size.width) / 2 + 4, band + 2),
      Size(width,
          math.max(2 * title.size.height + 20, band + 4 + body.size.height)),
    );
  }

  static bool _namesShape(DescriptionElement e) =>
      e.stereotypes.any((s) => elementKinds.containsKey(s.toLowerCase()));

  double _pictureHeight(DescriptionElement e) {
    final sprite = findSprite(e.sprite, diagram.sprites);
    return sprite == null ? 0 : spriteSize(sprite).height;
  }

  EdgeInsets _insets(ElementKind kind) =>
      kind == ElementKind.component && _componentStyle == 'uml1'
          ? const EdgeInsets.all(10)
          : labelInsets(kind);

  Size _iconSize(ElementKind kind) {
    final size = iconSize(kind, _actorStyle);
    return kind == ElementKind.fork && diagram.leftToRight
        ? size.flipped
        : size;
  }

  _Item _measureIcon(DescriptionElement e, ElementKind kind, TextBlock text) {
    final icon = _iconSize(kind);
    switch (kind) {
      case ElementKind.actor:
        // Stereotypes go above the head, the name below the feet.
        final above = _stereotypeHeight(e, text);
        final size = Size(math.max(icon.width, text.size.width),
            icon.height + text.size.height);
        final item = _Item(e, text, size, size.center(Offset.zero));
        assert(above <= size.height);
        return item;
      case ElementKind.start ||
            ElementKind.end ||
            ElementKind.branch ||
            ElementKind.diamond ||
            ElementKind.point ||
            ElementKind.fork ||
            ElementKind.history ||
            ElementKind.deepHistory ||
            ElementKind.syncBar:
        return _Item(e, text, icon, icon.center(Offset.zero));
      case ElementKind.port ||
            ElementKind.portIn ||
            ElementKind.portOut ||
            ElementKind.entryPoint ||
            ElementKind.exitPoint ||
            ElementKind.expansionInput ||
            ElementKind.expansionOutput:
        // The name gets no room of its own above or below.
        final half = math.max(icon.width / 2, text.size.width / 2);
        return _Item(
          e,
          text,
          icon,
          icon.center(Offset.zero),
          diagram.leftToRight
              ? const EdgeInsets.fromLTRB(6, 6, 10, 18)
              : EdgeInsets.fromLTRB(half, 6, half, 18),
        );
      case ElementKind.circle || ElementKind.interface:
        // The label takes no room and may cover what is around.
        final size = Size(icon.width, icon.height + (e.label.isEmpty ? 0 : 6));
        return _Item(e, text, size, size.center(Offset.zero));
      default:
        final width = math.max(icon.width, text.size.width);
        final size = Size(width, icon.height + 6 + text.size.height);
        return _Item(e, text, size, Offset(width / 2, icon.height / 2));
    }
  }

  /// Places of the stereotypes and the name of an interface.
  (Rect, Rect) _labelsAround(_Item item) {
    final lines = item.text.lines;
    final n = _shownStereotypes(item.element).length;
    Rect block(Iterable<TextLine> part, double edge, bool up) {
      final width = part.fold(0.0, (w, l) => math.max(w, l.size.width));
      final height = part.fold(0.0, (h, l) => h + l.size.height);
      return Rect.fromLTWH(item.rect.center.dx - width / 2,
          up ? edge - height : edge, width, height);
    }

    final icon = _iconSize(_kindOf(item.element));
    return (
      block(lines.take(n), item.rect.top - 8, true),
      block(lines.skip(n), item.rect.top + icon.height + 8, false)
    );
  }

  /// Place of the name of a port at [center]: outside of the near half of its
  /// container.
  Rect _portName(_Item item, Offset center) {
    final size = item.text.size;
    final up = item.parent == null || center.dy < item.parent!.rect.center.dy;
    final half = item.size.height / 2;
    return Offset(center.dx - size.width / 2,
            up ? center.dy - half - 12 - size.height : center.dy + half) &
        size;
  }

  double _stereotypeHeight(DescriptionElement e, TextBlock text) => text.lines
      .take(_shownStereotypes(e).length)
      .fold(0.0, (h, l) => h + l.size.height);

  // ---------------------------------------------------------------- links

  /// Adds the links to [graph]; the flag tells that an edge runs from the
  /// target to the source.
  List<(DescriptionLink, int?, bool)> _addLinks(ClusterGraph graph) {
    final result = <(DescriptionLink, int?, bool)>[];
    int node(String id) {
      final item = _items[id]!;
      // Links to a container aim at a point inside it.
      return item.node ??=
          graph.addNode(extent: _loopRoom(id), cluster: item.cluster);
    }

    for (final link in diagram.links) {
      // Links inside a separate drawing belong there.
      if (!_items.containsKey(link.from) || !_items.containsKey(link.to)) {
        continue;
      }
      final from = node(link.from), to = node(link.to);
      if (from == to) {
        result.add((link, null, false));
        continue;
      }
      final sideways = link.direction == LinkDirection.left ||
          link.direction == LinkDirection.right;
      final reversed = link.direction == LinkDirection.left ||
          link.direction == LinkDirection.up;
      result.add((
        link,
        graph.addEdge(
          reversed ? to : from,
          reversed ? from : to,
          length: link.length,
          sameLayer: sideways,
          label: link.hidden ? null : _labelSize(link),
          labelOnLine: _isLabelOnLine(link),
        ),
        reversed
      ));
    }
    for (final item in _items.values.toList()) {
      final e = item.element;
      if (e.attachedTo == null || !_items.containsKey(e.attachedTo)) continue;
      final stack = _stackOf(e);
      if (stack.isNotEmpty && !identical(stack.last, e)) continue;
      final target = node(e.attachedTo!);
      final first = e.side == LinkDirection.left || e.side == LinkDirection.up;
      graph.addEdge(
        first ? item.node! : target,
        first ? target : item.node!,
        sameLayer:
            e.side == LinkDirection.left || e.side == LinkDirection.right,
      );
    }
    return result;
  }

  TextBlock _linkText(DescriptionLink link) => TextBlock([
        (
          link.label ?? '',
          link.textColor == null
              ? _linkFont
              : _linkFont.copyWith(color: link.textColor)
        )
      ], measurer);

  TextBlock _linkNote(DescriptionLink link) => TextBlock([
        (
          link.note!,
          _baseFont.copyWith(
              fontSize: theme.any(['defaultfontsize']) == null ? 13 : null)
        )
      ], measurer);

  /// Room for the icon and the reading arrow in front of a label.
  static double _labelIndent(DescriptionLink link) =>
      (link.visibility == null ? 0 : 14) + (link.readsForward == null ? 0 : 13);

  /// Links from the element [id] to itself.
  List<DescriptionLink> _loopsOf(String id) => [
        for (final l in diagram.links)
          if (l.from == id && l.to == id && !l.hidden) l
      ];

  double _loopHeight(DescriptionLink link) =>
      math.max(24, (_labelSize(link)?.height ?? 0) + 4);

  /// Room right of the element [id] for its loops.
  EdgeInsets _loopRoom(String id) {
    var width = 0.0, height = 0.0;
    for (final l in _loopsOf(id)) {
      width = math.max(width, 28 + (_labelSize(l)?.width ?? 0));
      height += _loopHeight(l);
    }
    return EdgeInsets.fromLTRB(0, height / 2, width, height / 2);
  }

  EdgeInsets _roomWithLoops(_Item item) {
    final loops = _loopRoom(item.element.id), own = item.extent;
    return EdgeInsets.fromLTRB(own.left, math.max(own.top, loops.top),
        own.right + loops.right, math.max(own.bottom, loops.bottom));
  }

  /// Point right of which a loop is drawn, and the place of its label.
  (Offset, Rect?) _loopPlace(DescriptionLink link) {
    final item = _items[link.from]!;
    var y = item.point.dy - _loopRoom(link.from).top;
    for (final l in _loopsOf(link.from)) {
      if (identical(l, link)) break;
      y += _loopHeight(l);
    }
    y += _loopHeight(link) / 2;
    final x = item.cluster != null ? item.point.dx : item.rect.right;
    final size = _labelSize(link);
    return (
      Offset(x, y),
      size == null
          ? null
          : Rect.fromLTWH(x + 28, y - size.height / 2, size.width, size.height)
    );
  }

  bool _isLabelOnLine(DescriptionLink link) =>
      link.labelOnLine ||
      diagram.unlinkedInRow &&
          theme.any(['statediagramedgelabelstyle'])?.toLowerCase() == 'node';

  Size? _labelSize(DescriptionLink link) {
    if (link.label == null && link.note == null) {
      // Multiplicities need room between neighbours.
      final sideways = link.direction == LinkDirection.left ||
          link.direction == LinkDirection.right;
      if (!sideways || link.fromLabel == null && link.toLabel == null) {
        return null;
      }
      final widths = [
        for (final t in [link.fromLabel, link.toLabel])
          if (t != null) measurer.measure(t, _linkFont).width
      ];
      return Size(math.max(0, widths.reduce((a, b) => a + b) - 14), 0);
    }
    final text = link.label == null
        ? Size.zero
        : Size(_linkText(link).size.width + _labelIndent(link),
            _linkText(link).size.height);
    final note = link.note == null
        ? Size.zero
        : const EdgeInsets.fromLTRB(6, 5, 15, 5)
            .inflateSize(_linkNote(link).size);
    return Size(math.max(text.width, note.width), text.height + note.height);
  }

  void _drawLink(DescriptionLink link, List<Offset> route, Rect? label,
      {List<Offset>? curve}) {
    final from = _items[link.from]!, to = _items[link.to]!;
    if (link.hidden || from.element.hidden || to.element.hidden) return;
    if (_isBubble(from.element) || _isBubble(to.element)) return;
    final color = link.color ??
        _Theme.color(_arrow('color') ?? theme._sheet('arrow', 'linecolor')) ??
        _ink;
    final width = link.thickness ??
        double.tryParse(_arrow('thickness') ??
            theme._sheet('arrow', 'linethickness') ??
            '') ??
        (link.line == LinkLine.bold ? 2 : 1);

    final Path path;
    if (identical(from, to)) {
      final p = route.single;
      path = Path()
        ..moveTo(p.dx, p.dy - 8)
        ..cubicTo(p.dx + 34, p.dy - 16, p.dx + 34, p.dy + 16, p.dx, p.dy + 8);
    } else {
      // Links of a member start next to it.
      final points = [...route];
      double? middle(_Item item, String? member) =>
          _boxes[item.element.id]?.middleOf(member);
      if (middle(from, link.fromMember) case final y?) {
        points.first = Offset(points.first.dx, from.rect.top + y);
      }
      if (middle(to, link.toMember) case final y?) {
        points.last = Offset(points.last.dx, to.rect.top + y);
      }
      final type = theme.any(['linetype'])?.toLowerCase();
      if (curve != null && type != 'ortho' && type != 'polyline') {
        final c = [...curve];
        c[1] += points.first - c.first;
        c.first = points.first;
        c[c.length - 2] += points.last - c.last;
        c.last = points.last;
        path = Path()..moveTo(c.first.dx, c.first.dy);
        if (_isStraight(c)) path.lineTo(c.last.dx, c.last.dy);
        for (var i = 1; i < c.length && !_isStraight(c); i += 3) {
          path.cubicTo(c[i].dx, c[i].dy, c[i + 1].dx, c[i + 1].dy, c[i + 2].dx,
              c[i + 2].dy);
        }
      } else {
        path = _curve(points, from.rect, to.rect);
      }
    }
    final metric = path.computeMetrics().first;
    double clip(_Item item, bool start) {
      final other = identical(item, from) ? to : from;
      // A link between a container and its own content starts at a point.
      if (identical(from, to) ||
          item.cluster != null && item.rect.contains(other.rect.center)) {
        return start ? 0 : metric.length;
      }
      bool inside(double at) {
        final p = metric.getTangentForOffset(at)!.position;
        return item.outline.any((o) => o.contains(p));
      }

      const step = 1.0;
      var at = start ? 0.0 : metric.length;
      // Walk to the last point that is still covered by the element.
      var result = at;
      while (at >= 0 && at <= metric.length) {
        if (inside(at)) result = at;
        at += start ? step : -step;
      }
      return result;
    }

    var begin = clip(from, true), finish = clip(to, false);
    if (finish <= begin) {
      begin = 0;
      finish = metric.length;
    }
    final headRoom = math.max(0.0, (finish - begin) / 2 - 1);
    final trimStart = math.min(headRoom, _endLength(link.fromEnd));
    final trimEnd = math.min(headRoom, _endLength(link.toEnd));
    // Between a container and one inside it only the ends are visible.
    final nested = !identical(from, to) &&
        from.cluster != null &&
        to.cluster != null &&
        (from.rect.contains(to.rect.center) &&
                from.rect.contains(to.rect.topLeft) ||
            to.rect.contains(from.rect.topLeft));
    final pieces = <(double, double)>[];
    var start = begin + trimStart;
    if (label != null && _isLabelOnLine(link)) {
      final gap = label.inflate(3);
      for (var at = start; at < finish - trimEnd; at++) {
        if (!gap.contains(metric.getTangentForOffset(at)!.position)) continue;
        if (at > start) pieces.add((start, at));
        start = at + 1;
      }
    }
    pieces.add((start, finish - trimEnd));
    for (final (first, last) in nested ? const <(double, double)>[] : pieces) {
      _shapes.add(ScenePath(
        path: metric.extractPath(first, last),
        stroke: color,
        strokeWidth: width,
        dash: switch (link.line) {
          LinkLine.dashed => (7, 7),
          LinkLine.dotted => (1, 3),
          _ => null,
        },
      ));
    }
    void end(LinkEnd? kind, double at, double inner) {
      if (kind == null) return;
      final tip = metric.getTangentForOffset(at)!.position;
      final tail = metric.getTangentForOffset(inner)!.position;
      final v = tip - tail;
      final angle = v.distance < 0.01
          ? metric.getTangentForOffset(at)!.vector.direction
          : v.direction;
      _drawEnd(kind, tip, angle, color);
    }

    end(link.fromEnd, begin, math.min(begin + 10, finish));
    end(link.toEnd, finish, math.max(finish - 10, begin));
    if (link.middle != null) {
      final t = metric.getTangentForOffset((begin + finish) / 2)!;
      _drawMiddle(link.middle!, t.position, t.vector.direction, color);
    }
    if (label != null) {
      var y = label.top;
      if (link.label != null) {
        final text = _linkText(link);
        final indent = _labelIndent(link);
        final left = label.left + (label.width - text.size.width - indent) / 2;
        if (link.visibility != null) {
          _visibilityIcon(
              link.visibility!, Offset(left + 7, y + text.size.height * 0.59),
              filled: false);
        }
        if (link.readsForward != null) {
          final way = metric.getTangentForOffset(finish)!.position -
              metric.getTangentForOffset(begin)!.position;
          final angle = way.direction + (link.readsForward! ? 0 : math.pi);
          final c = Offset(left + indent - 7, y + text.size.height / 2);
          _shapes.add(ScenePolygon(
            points: [
              for (final turn in [0.0, 2.3, -2.3])
                c + Offset.fromDirection(angle + turn, 5)
            ],
            fill: color,
            stroke: color,
          ));
        }
        text.paint(_shapes, Offset(left + indent, y), centered: true);
        y += text.size.height;
      }
      if (link.note != null) {
        _noteBox(
            Rect.fromLTRB(label.left, y, label.right, label.bottom),
            _linkNote(link),
            link.noteColor ??
                _Theme.color(
                    theme.of(ElementKind.note, const [], 'backgroundcolor')) ??
                _noteFill,
            _Theme.color(theme.of(ElementKind.note, const [], 'bordercolor')) ??
                _ink,
            width: double.tryParse(
                    theme.of(ElementKind.note, const [], 'borderthickness') ??
                        '') ??
                0.5,
            radius: _noteRadius());
      }
    }
    // Multiplicities sit next to the element, beside the line.
    void multiplicity(String? text, double at, {required bool start}) {
      if (text == null) return;
      final block = TextBlock([(text, _linkFont)], measurer);
      final size = block.size;
      final p = metric.getTangentForOffset(at)!.position;
      final inner =
          start ? math.min(at + 12, metric.length) : math.max(at - 12, 0.0);
      final away = metric.getTangentForOffset(inner)!.position - p;
      final Offset corner;
      if (away.dy.abs() >= away.dx.abs()) {
        corner = Offset(p.dx - 1 - size.width,
            away.dy >= 0 ? p.dy + 1 : p.dy - 1 - size.height);
      } else {
        corner = Offset(away.dx >= 0 ? p.dx + 2 : p.dx - 2 - size.width,
            start ? p.dy - 1 - size.height : p.dy + 1);
      }
      block.paint(_shapes, corner);
    }

    multiplicity(link.fromLabel, begin, start: true);
    multiplicity(link.toLabel, finish, start: false);
  }

  static bool _isStraight(List<Offset> c) =>
      c.length == 4 &&
      (c[1] - c[0]).distance +
              (c[2] - c[1]).distance +
              (c[3] - c[2]).distance -
              (c[3] - c[0]).distance <
          0.01;

  /// Way through the points [p] from the element at [from] to the one at [to].
  Path _curve(List<Offset> p, Rect from, Rect to) {
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    final type = theme.any(['linetype'])?.toLowerCase();
    if (type == 'polyline' || p.length == 2 && type != 'ortho') {
      for (final q in p.skip(1)) {
        path.lineTo(q.dx, q.dy);
      }
      return path;
    }
    if (type == 'ortho') {
      // Lines turn in the middle of the free room between elements.
      double turn(int i, double a, double b, (double, double) leave,
          (double, double) enter) {
        final down = b > a;
        final start = i > 1 ? a : (down ? leave.$2 : leave.$1);
        final end = i + 1 < p.length ? b : (down ? enter.$1 : enter.$2);
        return (end > start) == down ? (start + end) / 2 : (a + b) / 2;
      }

      for (var i = 1; i < p.length; i++) {
        final a = p[i - 1], b = p[i];
        if (diagram.leftToRight) {
          final x =
              turn(i, a.dx, b.dx, (from.left, from.right), (to.left, to.right));
          path
            ..lineTo(x, a.dy)
            ..lineTo(x, b.dy);
        } else {
          final y =
              turn(i, a.dy, b.dy, (from.top, from.bottom), (to.top, to.bottom));
          path
            ..lineTo(a.dx, y)
            ..lineTo(b.dx, y);
        }
        path.lineTo(b.dx, b.dy);
      }
      return path;
    }
    // Catmull-Rom spline through the way points.
    for (var i = 0; i + 1 < p.length; i++) {
      final before = i == 0 ? p[i] : p[i - 1];
      final after = i + 2 < p.length ? p[i + 2] : p[i + 1];
      // Longer handles than the segment has room for would make loops.
      final room = (p[i + 1] - p[i]).distance / 3;
      Offset handle(Offset along) =>
          along.distance <= room ? along : along * (room / along.distance);
      final c1 = p[i] + handle((p[i + 1] - before) / 6);
      final c2 = p[i + 1] - handle((after - p[i]) / 6);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p[i + 1].dx, p[i + 1].dy);
    }
    return path;
  }

  /// Length of the line that the decoration covers.
  static double _endLength(LinkEnd? end) => switch (end) {
        null ||
        LinkEnd.halfArrow ||
        LinkEnd.cross ||
        LinkEnd.many ||
        LinkEnd.one ||
        LinkEnd.oneOrMany =>
          0,
        LinkEnd.zeroOrOne => 15,
        LinkEnd.zeroOrMany => 18,
        LinkEnd.arrow => 5,
        LinkEnd.arrowAtCircle => 10,
        LinkEnd.arrowAtCross => 12,
        LinkEnd.filledArrow => 7,
        LinkEnd.triangle || LinkEnd.redefines || LinkEnd.definedBy => 17,
        LinkEnd.diamond || LinkEnd.openDiamond => 12,
        LinkEnd.circle || LinkEnd.disc => 9,
        LinkEnd.plus => 16,
        LinkEnd.square => 10,
        LinkEnd.socket => 5,
        LinkEnd.ballAndSocket => 14,
      };

  void _drawEnd(LinkEnd kind, Offset tip, double angle, Color color) {
    final back = Offset.fromDirection(angle + math.pi);
    final side = Offset.fromDirection(angle + math.pi / 2);
    Offset at(double behind, [double across = 0]) =>
        tip + back * behind + side * across;
    void polygon(List<Offset> points, Color fill, [bool closed = true]) =>
        _shapes.add(ScenePolygon(
            points: points, closed: closed, fill: fill, stroke: color));
    void circle(double behind, double radius, Color fill,
            [double width = 1.5]) =>
        _shapes.add(ScenePath(
          path: Path()
            ..addOval(Rect.fromCircle(center: at(behind), radius: radius)),
          fill: fill,
          stroke: color,
          strokeWidth: width,
        ));
    // Empty ends hide the line, so they have the colour of the page.
    final white =
        diagram.decorations.skin.backgroundColor ?? const Color(0xFFFFFFFF);
    switch (kind) {
      case LinkEnd.arrow:
        polygon([tip, at(9, -4), at(5), at(9, 4)], color);
      case LinkEnd.arrowAtCircle || LinkEnd.arrowAtCross:
        final radius = kind == LinkEnd.arrowAtCircle ? 5.0 : 7.0;
        circle(0, radius, white);
        if (kind == LinkEnd.arrowAtCross) {
          polygon([at(-5, -5), at(5, 5)], color, false);
          polygon([at(-5, 5), at(5, -5)], color, false);
        }
        polygon([
          at(radius), at(radius + 9, -4), at(radius + 5), at(radius + 9, 4) //
        ], color);
      case LinkEnd.filledArrow:
        polygon([tip, at(8, -3), at(8, 3)], color);
      case LinkEnd.halfArrow:
        polygon([tip, at(9, -4)], color, false);
      case LinkEnd.triangle:
        polygon([tip, at(18, -6), at(18, 6)], white);
      case LinkEnd.redefines:
        polygon([tip, at(18, -6), at(18, 6)], white);
        polygon([at(21, -6), at(21, 6)], color, false);
      case LinkEnd.definedBy:
        polygon([tip, at(18, -6), at(18, 6)], white);
        for (final across in [-4.0, 4.0]) {
          _shapes.add(ScenePath(
            path: Path()
              ..addOval(Rect.fromCircle(center: at(22, across), radius: 1.5)),
            fill: color,
            stroke: color,
          ));
        }
      case LinkEnd.diamond:
        polygon([tip, at(6, -4), at(12), at(6, 4)], color);
      case LinkEnd.openDiamond:
        polygon([tip, at(6, -4), at(12), at(6, 4)], white);
      case LinkEnd.circle:
        circle(5, 4, white);
      case LinkEnd.disc:
        circle(5, 4, color);
      case LinkEnd.plus:
        circle(8, 8, white, 1);
        polygon([tip, at(16)], color, false);
        polygon([at(8, -8), at(8, 8)], color, false);
      case LinkEnd.square:
        polygon([at(0, -5), at(0, 5), at(10, 5), at(10, -5)], white);
      case LinkEnd.cross when diagram.unlinkedInRow:
        circle(0, 7, white);
        polygon([at(-5, -5), at(5, 5)], color, false);
        polygon([at(-5, 5), at(5, -5)], color, false);
      case LinkEnd.cross:
        polygon([at(4, -4), at(12, 4)], color, false);
        polygon([at(4, 4), at(12, -4)], color, false);
      case LinkEnd.socket:
        _arc(at(-4), 9, angle + math.pi, color);
      case LinkEnd.many || LinkEnd.zeroOrMany || LinkEnd.oneOrMany:
        polygon([at(0, -6), at(8), at(0, 6)], _clear, false);
        polygon([tip, at(8)], _clear, false);
        if (kind == LinkEnd.zeroOrMany) circle(14, 4, _clear, 1);
        if (kind == LinkEnd.oneOrMany) {
          polygon([at(10, -4), at(10, 4)], _clear, false);
        }
      case LinkEnd.one:
        polygon([at(4, -4), at(4, 4)], _clear, false);
        polygon([at(7, -4), at(7, 4)], _clear, false);
      case LinkEnd.zeroOrOne:
        polygon([at(4, -4), at(4, 4)], _clear, false);
        polygon([tip, at(7)], _clear, false);
        circle(11, 4, _clear, 1);
      case LinkEnd.ballAndSocket:
        circle(4, 4, white);
        _arc(at(4), 9, angle + math.pi, color);
    }
  }

  void _arc(Offset center, double radius, double facing, Color color) =>
      _shapes.add(ScenePath(
        path: Path()
          ..addArc(Rect.fromCircle(center: center, radius: radius),
              facing - 1.1, 2.2),
        stroke: color,
        strokeWidth: 1.5,
      ));

  void _drawMiddle(String middle, Offset at, double angle, Color color) {
    _shapes.add(ScenePath(
      path: Path()..addOval(Rect.fromCircle(center: at, radius: 4)),
      fill: const Color(0xFFFFFFFF),
      stroke: color,
      strokeWidth: 1.5,
    ));
    if (middle.startsWith('(')) _arc(at, 8, angle + math.pi, color);
    if (middle.endsWith(')')) _arc(at, 8, angle, color);
  }

  // ------------------------------------------------------------- elements

  ShapeInk _inkOf(DescriptionElement e) {
    final container = e.children.isNotEmpty && e.kind != ElementKind.state;
    final kind = _kindOf(e);
    final heavy = container &&
        (kind == ElementKind.package ||
            kind == ElementKind.folder ||
            diagram.classes && e.kind == ElementKind.package);
    final filled = switch (e.kind) {
      ElementKind.start || ElementKind.syncBar => const Color(0xFF222222),
      ElementKind.fork => const Color(0xFF555555),
      ElementKind.point => _ink,
      ElementKind.note => _noteFill,
      _ => container ? _clear : _fill,
    };
    final style = e.style;
    return ShapeInk(
      style.fill ??
          (kind == ElementKind.start || kind == ElementKind.end
              ? _Theme.color(theme.any(['state${kind.name}color']))
              : null) ??
          (kind == ElementKind.end
              ? null
              : _Theme.color(theme.of(e.kind, e.stereotypes, 'backgroundcolor',
                  container: container))) ??
          filled,
      style.line ??
          _Theme.color(theme.of(e.kind, e.stereotypes, 'bordercolor',
              container: container)) ??
          (heavy
              ? const Color(0xFF000000)
              : kind == ElementKind.start
                  ? filled
                  : _ink),
      double.tryParse(theme.of(e.kind, e.stereotypes, 'borderthickness',
                  container: container) ??
              '') ??
          switch (style.lineStyle) {
            LinkLine.bold => 2,
            null when kind == ElementKind.start => 1,
            null => heavy || kind == ElementKind.lollipop
                ? 1.5
                : container && !diagram.unlinkedInRow
                    ? 1
                    : 0.5,
            _ => 1,
          },
      switch (style.lineStyle) {
        LinkLine.dashed => (7, 7),
        LinkLine.dotted => (1, 3),
        _ => null,
      },
      _shadowOf(e),
    );
  }

  double _shadowOf(DescriptionElement e) => switch (e.kind) {
        ElementKind.action ||
        ElementKind.hexagon ||
        ElementKind.label ||
        ElementKind.process ||
        ElementKind.usecase =>
          0,
        _ => parseShadow(theme.of(e.kind, e.stereotypes, 'shadowing') ??
                theme.any(['shadowing'])) ??
            0,
      };

  double _radius(DescriptionElement e) {
    final raw = theme.of(e.kind, e.stereotypes, 'roundcorner') ??
        theme.any(['roundcorner']);
    if (raw == null && diagram.unlinkedInRow) return 12.5;
    // The parameter is a diameter.
    return (double.tryParse(raw ?? '') ?? 5) / 2;
  }

  /// Length cut off the corners.
  double _cut(DescriptionElement e) =>
      double.tryParse(
          theme.of(e.kind, e.stereotypes, 'diagonalcorner') ?? '') ??
      0;

  /// Least room for the label of an element.
  double _minWidth(DescriptionElement e) =>
      double.tryParse(theme.of(e.kind, e.stereotypes, 'minimumwidth') ?? '') ??
      0;

  void _paint(ElementOutline o, ShapeInk ink, {bool filledDetails = false}) {
    _shapes.add(ScenePath(
      path: o.outline,
      shadow: ink.shadow,
      fill: ink.fill,
      stroke: ink.stroke,
      strokeWidth: ink.strokeWidth,
      dash: ink.dash,
    ));
    if (o.details != null) {
      _shapes.add(ScenePath(
        path: o.details!,
        fill: filledDetails ? ink.stroke : _clear,
        stroke: ink.stroke,
        strokeWidth: ink.strokeWidth,
        dash: ink.dash,
      ));
    }
  }

  void _drawContainer(_Item item) {
    final e = item.element, r = item.rect;
    item.outline = [Path()..addRect(r)];
    if (e.hidden) return;
    final kind = _kindOf(e);
    final ink = _inkOf(e);
    if (kind == ElementKind.state) {
      _drawState(item, ink, header: item.text.size.height + 5);
      return;
    }
    _paint(
        elementOutline(kind, r,
            container: true,
            tab: item.text.size,
            radius: _radius(e),
            cut: _cut(e)),
        ink);
    final x = hasTab(kind)
        ? r.left + 4
        : kind == ElementKind.node
            ? r.left + (r.width - 10 - item.text.size.width) / 2
            : r.left + (r.width - item.text.size.width) / 2;
    item.text.paint(_shapes, Offset(x, r.top + titleRoom(kind).top),
        centered: !hasTab(kind), ink: ink.stroke);
  }

  void _drawElement(_Item item) {
    final e = item.element, r = item.rect, text = item.text;
    final kind = _kindOf(e);
    item.outline = [Path()..addRect(r)];
    if (kind == ElementKind.note) return;
    final ink = _inkOf(e);
    if (isIcon(kind)) {
      _drawIcon(item, kind, ink);
      return;
    }
    if (kind == ElementKind.state) {
      if (!e.hidden) _drawState(item, ink, header: _inner[e.id]?.header);
      return;
    }
    if (kind == ElementKind.json) {
      if (!e.hidden) _drawData(item, ink);
      return;
    }
    if (e.classifier != null) {
      if (!e.hidden) _drawClass(item, ink);
      return;
    }
    final o = elementOutline(kind, r,
        radius: _radius(e),
        cut: _cut(e),
        tab: kind == ElementKind.package
            ? text.size +
                Offset(diagram.classes && !_namesShape(e) ? -1 : 11, 0)
            : null);
    item.outline = [
      kind == ElementKind.usecase || kind == ElementKind.cloud
          ? o.outline
          : (Path()..addRect(r))
    ];
    if (e.hidden) return;
    final uml1 = kind == ElementKind.component && _componentStyle == 'uml1';
    if (kind != ElementKind.label) {
      _paint((outline: o.outline, details: uml1 ? null : o.details), ink);
    }
    if (uml1) {
      for (final y in [r.top + 5, r.bottom - 10]) {
        _shapes.add(ScenePath(
          path: Path()..addRect(Rect.fromLTWH(r.left - 5, y, 10, 5)),
          fill: ink.fill,
          stroke: ink.stroke,
          strokeWidth: ink.strokeWidth,
        ));
      }
    }
    if (_folders[e.id] case final folder?) {
      text.paint(_shapes, r.topLeft + folder.titleAt,
          centered: kind != ElementKind.package, ink: ink.stroke);
      folder.body?.paint(_shapes, r.topLeft + folder.bodyAt,
          centered: true, ink: ink.stroke);
      return;
    }
    if (e.business && kind == ElementKind.usecase) {
      // From the right down to the left, until it meets the border again.
      final rx = r.width / 2, ry = r.height / 2;
      final length =
          2 * (0.92 / rx + 0.35 / ry) / (1 / (rx * rx) + 1 / (ry * ry));
      _shapes.add(ScenePath(
        path: Path()
          ..moveTo(r.center.dx + 0.92 * rx, r.center.dy - 0.35 * ry)
          ..relativeLineTo(-length, length),
        stroke: ink.stroke,
        strokeWidth: ink.strokeWidth,
      ));
    }
    var origin = kind == ElementKind.usecase
        ? r.center - text.size.center(Offset.zero)
        : kind == ElementKind.person
            ? Offset(r.left + 10,
                r.bottom - 10 - text.size.height - _pictureHeight(e))
            : r.topLeft + _insets(kind).topLeft;
    if (findSprite(e.sprite, diagram.sprites) case final sprite?) {
      final size = spriteSize(sprite);
      final right =
          theme.any(['stereotypealignment'])?.toLowerCase() == 'right';
      final x = right && kind != ElementKind.usecase
          ? r.right - _insets(kind).right - size.width
          : r.center.dx - size.width / 2;
      drawSprite(_shapes, sprite, Offset(x, origin.dy),
          _font(e).color ?? const Color(0xFF000000));
      origin = origin.translate(0, size.height);
    }
    // Labels sit left in their box, except below a stereotype.
    text.paint(
      _shapes,
      origin,
      centered: _shownStereotypes(e).isNotEmpty ||
          _minWidth(e) > 0 ||
          kind == ElementKind.usecase ||
          kind == ElementKind.storage,
      span: (r.left, r.right),
      spanAt: kind == ElementKind.usecase
          ? (y) {
              final at = (y - r.center.dy) / (r.height / 2);
              final half = r.width / 2 * math.sqrt(math.max(0, 1 - at * at));
              return (r.center.dx - half, r.center.dx + half);
            }
          : null,
      ink: ink.stroke,
    );
  }

  void _drawIcon(_Item item, ElementKind kind, ShapeInk ink) {
    final e = item.element, r = item.rect, text = item.text;
    final icon = _iconSize(kind);
    if (kind == ElementKind.actor) {
      final above = _stereotypeHeight(e, text);
      final box = Rect.fromLTWH(
          r.center.dx - icon.width / 2, r.top + above, icon.width, icon.height);
      if (e.hidden) return;
      _paint(iconOutline(kind, box, _actorStyle, business: e.business), ink);
      final n = _shownStereotypes(e).length;
      TextBlock.raw(text.lines.take(n).toList(), Size(text.size.width, above))
          .paint(_shapes, Offset(r.center.dx - text.size.width / 2, r.top),
              centered: true);
      TextBlock.raw(text.lines.skip(n).toList(),
              Size(text.size.width, text.size.height - above))
          .paint(
              _shapes, Offset(r.center.dx - text.size.width / 2, box.bottom));
      return;
    }
    final box = Rect.fromCenter(
        center: r.topLeft + item.anchor,
        width: icon.width,
        height: icon.height);
    switch (kind) {
      case ElementKind.port ||
            ElementKind.portIn ||
            ElementKind.portOut ||
            ElementKind.entryPoint ||
            ElementKind.exitPoint ||
            ElementKind.expansionInput ||
            ElementKind.expansionOutput:
        item.outline = [Path()..addRect(box)];
        if (e.hidden) return;
        _paint(iconOutline(kind, box, ''),
            ShapeInk(ink.fill, ink.stroke, 1.5, ink.dash, ink.shadow));
        text.paint(_shapes, _portName(item, box.center).topLeft);
      case ElementKind.start ||
            ElementKind.end ||
            ElementKind.branch ||
            ElementKind.diamond ||
            ElementKind.point ||
            ElementKind.fork ||
            ElementKind.history ||
            ElementKind.deepHistory ||
            ElementKind.syncBar:
        final o = iconOutline(kind, box, '');
        item.outline = [o.outline];
        if (e.hidden) return;
        if (kind == ElementKind.end) {
          final chosen = _Theme.color(theme.any(['stateendcolor']) ??
                  theme._sheet('end', 'linecolor')) ??
              _dark;
          _paint(o, ShapeInk(_clear, chosen, 1, null, ink.shadow));
        } else {
          _paint(o, ink);
        }
        if (kind == ElementKind.history || kind == ElementKind.deepHistory) {
          final letter = TextBlock(
              [(kind == ElementKind.history ? 'H' : 'H*', _font(e))], measurer);
          letter.paint(_shapes, box.center - letter.size.center(Offset.zero));
        }
        if (kind == ElementKind.end) {
          _shapes.add(ScenePath(
            path: Path()
              ..addOval(Rect.fromCircle(center: box.center, radius: 6)),
            fill: _Theme.color(theme.any(['stateendcolor']) ??
                    theme._sheet('end', 'backgroundcolor') ??
                    theme._sheet('end', 'linecolor')) ??
                _dark,
            stroke: _Theme.color(theme.any(['stateendcolor']) ??
                    theme._sheet('end', 'linecolor')) ??
                _dark,
          ));
        }
      case ElementKind.circle || ElementKind.interface:
        final circle = (r.topLeft & icon);
        item.outline = [
          if (e.label.isEmpty) Path()..addOval(circle) else Path()..addRect(r)
        ];
        if (e.hidden) return;
        _paint(iconOutline(kind, circle, ''), ink);
        final (above, below) = _labelsAround(item);
        final n = _shownStereotypes(e).length;
        TextBlock.raw(text.lines.take(n).toList(), above.size)
            .paint(_shapes, above.topLeft, centered: true);
        TextBlock.raw(text.lines.skip(n).toList(), below.size)
            .paint(_shapes, below.topLeft, centered: true);
      default:
        final label = Offset(
            r.center.dx - text.size.width / 2, r.bottom - text.size.height);
        item.outline = [
          Path()..addOval(box),
          if (text.size.height > 0) Path()..addRect(label & text.size),
        ];
        if (e.hidden) return;
        _paint(iconOutline(kind, box, ''), ink,
            filledDetails: kind == ElementKind.control);
        text.paint(_shapes, label, centered: true);
    }
  }

  void _drawData(_Item item, ShapeInk ink) {
    final e = item.element, r = item.rect;
    final table = _DataTable(e.data, _font(e), measurer);
    _paint((
      outline: Path()
        ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(_radius(e)))),
      details: null
    ), ShapeInk(ink.fill, ink.stroke, 1, ink.dash, ink.shadow));
    final title = item.text;
    title.paint(_shapes, Offset(r.center.dx - title.size.width / 2, r.top + 2));
    final top = r.top + title.size.height + 4;
    _shapes.add(ScenePolygon(
        points: [Offset(r.left, top), Offset(r.right, top)],
        closed: false,
        stroke: ink.stroke));
    table.paint(_shapes, Rect.fromLTRB(r.left, top, r.right, r.bottom), ink);
  }

  // ---------------------------------------------------------------- notes

  /// Links of a free note that has a single plain one.
  bool _isBubble(DescriptionElement e) =>
      e.kind == ElementKind.note &&
      (e.attachedTo != null || _bubbleTarget(e) != null);

  String? _bubbleTarget(DescriptionElement e) {
    if (e.attachedTo != null) return e.attachedTo;
    final links = [
      for (final l in diagram.links)
        if (l.from == e.id || l.to == e.id) l
    ];
    if (links.length != 1) return null;
    final l = links.single;
    if (l.label != null || l.fromEnd != null || l.toEnd != null) return null;
    final other = l.from == e.id ? l.to : l.from;
    return _items[other]!.element.kind == ElementKind.note ? null : other;
  }

  void _drawNote(_Item item) {
    final e = item.element, r = item.rect;
    if (e.hidden) return;
    final ink = _inkOf(e);
    final target = _bubbleTarget(e);
    Offset? tip;
    if (target != null) {
      final goal = _items[target]!;
      var end = goal.cluster == null
          ? goal.rect.topLeft + goal.anchor
          : goal.rect.center;
      final row = _boxes[target]
          ?.edgeOf(e.attachedMember, right: r.center.dx > goal.rect.center.dx);
      if (row != null) {
        end = Offset(goal.rect.left + row.dx, goal.rect.top + row.dy);
      }
      final line = Path()
        ..moveTo(r.center.dx, r.center.dy)
        ..lineTo(end.dx, end.dy);
      final metric = line.computeMetrics().firstOrNull;
      if (metric != null) {
        for (var at = 0.0; at < metric.length; at++) {
          final p = metric.getTangentForOffset(at)!.position;
          // The tip reaches into the box up to the member.
          if (row == null && goal.outline.any((o) => o.contains(p))) break;
          tip = p;
        }
      }
    }
    _noteBox(r, item.text, ink.fill, ink.stroke,
        tip: tip,
        shadow: ink.shadow,
        width: ink.strokeWidth,
        radius: _noteRadius(e.stereotypes));
  }

  double _noteRadius([List<String> stereotypes = const []]) =>
      (double.tryParse(
              theme.of(ElementKind.note, stereotypes, 'roundcorner') ?? '') ??
          0) /
      2;

  void _noteBox(Rect r, TextBlock text, Color fill, Color stroke,
      {Offset? tip, double shadow = 0, double width = 0.5, double radius = 0}) {
    const fold = 10.0;
    double along(double wanted, double low, double high) =>
        high <= low ? (low + high) / 2 : wanted.clamp(low, high);
    final points = <Offset>[r.topLeft];
    void pointer(Offset a, Offset b) => points.addAll([a, tip!, b]);
    final outside = tip != null && !r.contains(tip);
    if (outside && tip.dy < r.top) {
      final x = along(tip.dx, r.left + 5, r.right - fold - 5);
      pointer(Offset(x - 4, r.top), Offset(x + 4, r.top));
    }
    points
        .addAll([Offset(r.right - fold, r.top), Offset(r.right, r.top + fold)]);
    final sideways = outside && tip.dy >= r.top && tip.dy <= r.bottom;
    if (sideways && tip.dx > r.right) {
      final y = along(tip.dy, r.top + fold + 4, r.bottom - 5);
      pointer(Offset(r.right, y - 4), Offset(r.right, y + 4));
    }
    points.add(r.bottomRight);
    if (outside && tip.dy > r.bottom) {
      final x = along(tip.dx, r.left + 5, r.right - 5);
      pointer(Offset(x + 4, r.bottom), Offset(x - 4, r.bottom));
    }
    points.add(r.bottomLeft);
    if (sideways && tip.dx < r.left) {
      final y = along(tip.dy, r.top + 5, r.bottom - 5);
      pointer(Offset(r.left, y + 4), Offset(r.left, y - 4));
    }
    _shapes
      ..add(ScenePath(
          path: radius <= 0
              ? (Path()..addPolygon(points, true))
              : _roundedNote(points, r, radius),
          fill: fill,
          stroke: stroke,
          strokeWidth: width,
          shadow: shadow))
      ..add(ScenePolygon(
        points: [
          Offset(r.right - fold, r.top),
          Offset(r.right - fold, r.top + fold),
          Offset(r.right, r.top + fold),
        ],
        closed: false,
        stroke: stroke,
        strokeWidth: width,
      ));
    text.paint(_shapes, r.topLeft + const Offset(6, 5),
        span: (r.left, r.right), ink: stroke);
  }
}

/// The outline [points] of a note in [r], with all corners round but the folded
/// one.
Path _roundedNote(List<Offset> points, Rect r, double radius) {
  final round = math.min(radius, r.shortestSide / 2 - 1);
  final path = Path();
  for (final (i, p) in points.indexed) {
    void step(Offset to) => i == 0 && path.getBounds().isEmpty
        ? path.moveTo(to.dx, to.dy)
        : path.lineTo(to.dx, to.dy);
    if (p != r.topLeft && p != r.bottomRight && p != r.bottomLeft) {
      step(p);
      continue;
    }
    Offset toward(Offset other) {
      final way = other - p;
      return p + way / way.distance * math.min(round, way.distance);
    }

    final from = toward(points[(i - 1) % points.length]);
    final to = toward(points[(i + 1) % points.length]);
    step(from);
    path.quadraticBezierTo(p.dx, p.dy, to.dx, to.dy);
  }
  return path..close();
}

/// Nested table of a JSON value: maps have a key column, lists one row per
/// entry.
class _DataTable {
  final TextBlock? scalar;
  final List<({TextBlock? key, _DataTable value})> rows;
  late final double keyWidth;
  late final Size size;

  _DataTable._(this.scalar, this.rows) {
    if (scalar != null) {
      keyWidth = 0;
      size = Size(scalar!.size.width + 10, scalar!.size.height + 4);
      return;
    }
    keyWidth = rows.fold(
        0, (w, r) => r.key == null ? w : math.max(w, r.key!.size.width + 10));
    size = Size(
        keyWidth + rows.fold(0.0, (w, r) => math.max(w, r.value.size.width)),
        rows.fold(0.0, (h, r) => h + r.value.size.height));
  }

  factory _DataTable(Object? data, TextStyle style, TextMeasurer measurer) {
    TextBlock cell(Object? v) => TextBlock([('$v', style)], measurer);
    return switch (data) {
      Map() when data.isNotEmpty => _DataTable._(null, [
          for (final e in data.entries)
            (key: cell(e.key), value: _DataTable(e.value, style, measurer))
        ]),
      List() when data.isNotEmpty => _DataTable._(null, [
          for (final v in data)
            (key: null, value: _DataTable(v, style, measurer))
        ]),
      Map() || List() => _DataTable._(cell(' '), const []),
      _ => _DataTable._(cell(data), const []),
    };
  }

  void paint(List<SceneShape> out, Rect r, ShapeInk ink) {
    void line(Offset a, Offset b) => out
        .add(ScenePolygon(points: [a, b], closed: false, stroke: ink.stroke));
    if (scalar != null) {
      scalar!.paint(out, r.topLeft + const Offset(5, 2));
      return;
    }
    if (keyWidth > 0) {
      line(Offset(r.left + keyWidth, r.top),
          Offset(r.left + keyWidth, r.bottom));
    }
    var y = r.top;
    for (final row in rows) {
      if (y > r.top) line(Offset(r.left, y), Offset(r.right, y));
      row.key?.paint(out, Offset(r.left + 5, y + 2));
      final bottom = y + row.value.size.height;
      row.value.paint(
          out, Rect.fromLTRB(r.left + keyWidth, y, r.right, bottom), ink);
      y = bottom;
    }
  }
}
