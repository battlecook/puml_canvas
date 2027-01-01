part of 'description_layout.dart';

const _dark = Color(0xFF222222);

/// Content of a composite state that no link enters or leaves. It is laid
/// out on its own and placed as one block.
class _InnerDrawing {
  /// Size with the title of the state.
  final Size size;
  final double header;
  final List<({Scene scene, Offset at})> parts;

  /// Lines between concurrent regions.
  final List<(Offset, Offset)> separators;

  const _InnerDrawing(this.size, this.header, this.parts, this.separators);
}

/// Side of the border of a container where an element sits.
NodePlacement _placement(ElementKind kind) => switch (kind) {
      ElementKind.port ||
      ElementKind.portIn ||
      ElementKind.entryPoint ||
      ElementKind.expansionInput =>
        NodePlacement.entry,
      ElementKind.portOut ||
      ElementKind.exitPoint ||
      ElementKind.expansionOutput =>
        NodePlacement.exit,
      _ => NodePlacement.inside,
    };

Set<String> _idsIn(DescriptionElement e) => {
      for (final c in e.children) ...[c.id, ..._idsIn(c)]
    };

/// Children of [e] when its regions cannot stand alone.
List<DescriptionElement> _contentOf(DescriptionElement e) => [
      for (final c in e.children)
        if (c.kind == ElementKind.region) ...c.children else c
    ];

extension on _Drawing {
  /// True when the content of the state [e] has nothing to do with the rest
  /// of the drawing.
  bool _standsAlone(DescriptionElement e) {
    if (e.kind != ElementKind.state || e.children.isEmpty) return false;
    bool alone(DescriptionElement part) {
      final inside = _idsIn(part);
      return !part.children
              .any((c) => _placement(c.kind) != NodePlacement.inside) &&
          diagram.links
              .every((l) => inside.contains(l.from) == inside.contains(l.to));
    }

    return alone(e) &&
        e.children.every((c) => c.kind != ElementKind.region || alone(c));
  }

  Scene _scenePart(List<DescriptionElement> elements, EdgeInsets margin) {
    final inside = {
      for (final e in elements) ...[e.id, ..._idsIn(e)]
    };
    return _Drawing(
      DescriptionDiagram(
        elements: elements,
        links: [
          for (final l in diagram.links)
            if (inside.contains(l.from) && inside.contains(l.to)) l
        ],
        leftToRight: diagram.leftToRight,
        unlinkedInRow: diagram.unlinkedInRow,
        classes: diagram.classes,
        hideStereotypes: diagram.hideStereotypes,
        sprites: diagram.sprites,
        style: diagram.style,
        skinparams: diagram.skinparams,
      ),
      measurer,
    )._compose(margin);
  }

  _InnerDrawing _drawInside(DescriptionElement e) {
    final title = _text(e).size;
    final about = _description(e).size;
    final header = title.height + 10;
    final top = header + (about.height == 0 ? 0 : about.height + 10);
    var width = math.max(title.width + 20, about.width + 10);
    if (e.children.first.kind != ElementKind.region) {
      final scene =
          _scenePart(e.children, const EdgeInsets.fromLTRB(6, 11, 19, 15));
      width = math.max(width, scene.size.width);
      return _InnerDrawing(
          Size(width, top + scene.size.height),
          header,
          [(scene: scene, at: Offset((width - scene.size.width) / 2, top))],
          const []);
    }

    final down = e.children.first.side == LinkDirection.down;
    final scenes = [
      for (final region in e.children)
        _scenePart(region.children, const EdgeInsets.fromLTRB(6, 12, 15, 16))
    ];
    final across = scenes
        .map((s) => down ? s.size.width : s.size.height)
        .fold(0.0, math.max);
    width = math.max(width, down ? across + 20 : 0);
    final parts = <({Scene scene, Offset at})>[];
    final separators = <(Offset, Offset)>[];
    var at = Offset(5, top + 5);
    for (final scene in scenes) {
      if (parts.isNotEmpty) {
        separators.add((
          at,
          down ? Offset(width - 15, at.dy) : Offset(at.dx, at.dy + across)
        ));
      }
      parts.add((scene: scene, at: at));
      at += down ? Offset(0, scene.size.height) : Offset(scene.size.width, 0);
    }
    return _InnerDrawing(
      down
          ? Size(width, at.dy + 5)
          : Size(math.max(width, at.dx + 5), at.dy + across + 5),
      header,
      parts,
      separators,
    );
  }

  TextBlock _description(DescriptionElement e) => TextBlock([
        if (e.description?.isNotEmpty ?? false)
          (e.description!, _font(e, inline: false))
      ], measurer);

  /// Size of a state without content.
  Size _stateSize(DescriptionElement e) {
    final title = _text(e).size;
    if (e.description == null) {
      return Size(
          math.max(50, title.width + 20), math.max(40, title.height + 10));
    }
    final about = _description(e).size;
    return Size(
      math.max(50, math.max(title.width + 20, about.width + 10)),
      math.max(
          50, title.height + 10 + (about.height == 0 ? 10 : about.height + 10)),
    );
  }

  /// Colour that was asked for, as opposed to the default.
  Color? _chosenFill(DescriptionElement e) =>
      e.style.fill ??
      _Theme.color(theme.of(e.kind, e.stereotypes, 'backgroundcolor'));

  /// Draws a state. [header] is the height of its title when it has content,
  /// which leaves the rest of the box empty by default.
  void _drawState(_Item item, ShapeInk ink, {double? header}) {
    final e = item.element, r = item.rect;
    final box = RRect.fromRectAndRadius(r, Radius.circular(_radius(e)));
    final title = _text(e), about = _description(e);
    final chosen = _chosenFill(e);
    final lines = <double>[
      if (header != null || e.description != null)
        header ?? title.size.height + 10,
    ];
    if (chosen is text_colors.GradientColor &&
        lines.isNotEmpty &&
        (header != null || e.style.fill == null)) {
      // The title and what is below each have the whole range of colours.
      if (ink.shadow > 0) {
        _shapes.add(ScenePath(
            path: Path()..addRRect(box),
            shadow: ink.shadow,
            fill: chosen,
            stroke: _clear));
      }
      final y = r.top + lines.first;
      for (final part in [
        RRect.fromLTRBAndCorners(r.left, r.top, r.right, y,
            topLeft: box.tlRadius, topRight: box.trRadius),
        RRect.fromLTRBAndCorners(r.left, y, r.right, r.bottom,
            bottomLeft: box.blRadius, bottomRight: box.brRadius),
      ]) {
        _shapes.add(ScenePath(
            path: Path()..addRRect(part), fill: chosen, stroke: _clear));
      }
    } else if (header == null || chosen != null) {
      _shapes.add(ScenePath(
          path: Path()..addRRect(box),
          shadow: ink.shadow,
          fill: chosen ?? ink.fill,
          stroke: _clear));
    } else {
      final tight = header < title.size.height + 10 ? 5.0 : 10.0;
      if (about.size.height > 0) {
        lines.add(header + about.size.height + tight);
      }
      _shapes.add(ScenePath(
        path: Path()
          ..addRRect(RRect.fromRectAndCorners(
              r.topLeft & Size(r.width, lines.last),
              topLeft: box.tlRadius,
              topRight: box.trRadius)),
        fill: ink.fill,
        stroke: _clear,
      ));
    }
    final frame = Path()..addRRect(box);
    for (final y in lines) {
      frame
        ..moveTo(r.left, r.top + y)
        ..lineTo(r.right, r.top + y);
    }
    _shapes.add(ScenePath(
      path: frame,
      shadow: header == null || chosen != null ? 0 : ink.shadow,
      fill: _clear,
      stroke: ink.stroke,
      strokeWidth: ink.strokeWidth,
      dash: ink.dash,
    ));
    final top = lines.isEmpty ? (r.height - title.size.height) / 2 : 5.0;
    title.paint(
        _shapes, Offset(r.left + (r.width - title.size.width) / 2, r.top + top),
        centered: true, ink: ink.stroke);
    if (about.size.height > 0 && lines.isNotEmpty) {
      final gap = lines.first < title.size.height + 10 ? 2.5 : 5.0;
      about.paint(_shapes, Offset(r.left + 5, r.top + lines.first + gap));
    }

    final inner = _inner[e.id];
    if (inner == null) return;
    for (final (from, to) in inner.separators) {
      _shapes.add(ScenePath(
        path: Path()
          ..moveTo(r.left + from.dx, r.top + from.dy)
          ..lineTo(r.left + to.dx, r.top + to.dy),
        stroke: ink.stroke,
        strokeWidth: 1.5,
        dash: (8, 10),
      ));
    }
    for (final part in inner.parts) {
      for (final shape in part.scene.shapes) {
        _shapes.add(
            translateShape(shape, r.left + part.at.dx, r.top + part.at.dy));
      }
    }
  }
}
