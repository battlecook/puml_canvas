part of 'description_layout.dart';

/// Compartments of a class, object or map, measured from its top left corner.
class _ClassBox {
  final Size size;
  final TextBlock header;
  final Offset headerAt;

  /// Centre of the spot, null without one.
  final Offset? spot;
  final Rect? generics;
  final List<({TextBlock text, Offset at, ClassMember member, double height})>
      rows;

  /// Horizontal lines; the title of a separator interrupts its line.
  final List<({double y, String style, TextBlock? title})> rules;

  /// Vertical lines of a map.
  final List<(double x, double top, double bottom)> columns;

  const _ClassBox({
    required this.size,
    required this.header,
    required this.headerAt,
    this.spot,
    this.generics,
    this.rows = const [],
    this.rules = const [],
    this.columns = const [],
  });

  /// Vertical middle of the member called [name].
  double? middleOf(String? name) => edgeOf(name, right: false)?.dy;

  /// Left or right end of the member called [name].
  Offset? edgeOf(String? name, {required bool right}) {
    if (name == null) return null;
    for (final exact in [true, false]) {
      for (final r in rows) {
        final text = r.member.text;
        if (exact
            ? text == name
            : RegExp('(^|\\W)${RegExp.escape(name)}(\\W|\$)').hasMatch(text)) {
          return Offset(right ? r.at.dx + r.text.size.width + 2 : 3,
              r.at.dy + r.height / 2);
        }
      }
    }
    return null;
  }
}

const _spots = {
  ClassKind.class_: ('C', Color(0xFFADD1B2)),
  ClassKind.abstractClass: ('A', Color(0xFFA9DCDF)),
  ClassKind.interface: ('I', Color(0xFFB4A7E5)),
  ClassKind.enum_: ('E', Color(0xFFEB937F)),
  ClassKind.annotation: ('@', Color(0xFFE3664A)),
  ClassKind.exception: ('X', Color(0xFFD94321)),
  ClassKind.entity: ('E', Color(0xFFADD1B2)),
  ClassKind.record: ('R', Color(0xFFFF8F00)),
  ClassKind.dataclass: ('D', Color(0xFF7E57C2)),
  ClassKind.metaclass: ('M', Color(0xFFCCCCCC)),
  ClassKind.protocol: ('P', Color(0xFFF1F1F1)),
  ClassKind.stereotype: ('S', Color(0xFFFF77FF)),
  ClassKind.struct: ('S', Color(0xFFF1F1F1)),
};

extension on _Drawing {
  bool get _visibilityIcons => theme.any(['classattributeiconsize']) != '0';

  TextBlock _plain(String text, TextStyle style) {
    return TextBlock.plain(text, style, measurer);
  }

  TextStyle _memberFont(DescriptionElement e) => theme.font(
        _baseFont.copyWith(color: e.style.text),
        color: theme.of(e.kind, e.stereotypes, 'attributefontcolor') ??
            _themed(e, 'fontcolor'),
        size: theme.of(e.kind, e.stereotypes, 'attributefontsize') ??
            _themed(e, 'fontsize'),
        name: theme.of(e.kind, e.stereotypes, 'attributefontname') ??
            _themed(e, 'fontname'),
        style: theme.of(e.kind, e.stereotypes, 'attributefontstyle'),
      );

  /// What the theme says about all text in boxes like [e].
  String? _themed(DescriptionElement e, String property) =>
      diagram.style?.theme == null
          ? null
          : theme._sheet(_Theme.namesOf(e.kind).first, property);

  TextBlock _classHeader(DescriptionElement e) {
    final c = e.classifier!;
    var font = _font(e);
    final small = theme.font(
      font.copyWith(fontSize: 12, fontStyle: FontStyle.italic),
      color: theme.of(e.kind, e.stereotypes, 'stereotypefontcolor') ??
          theme._sheet('stereotype', 'fontcolor'),
      size: theme.of(e.kind, e.stereotypes, 'stereotypefontsize') ??
          theme._sheet('stereotype', 'fontsize'),
    );
    if (e.kind == ElementKind.classifier &&
        (c.kind == ClassKind.abstractClass || c.kind == ClassKind.interface)) {
      font = font.copyWith(fontStyle: FontStyle.italic);
    }
    return TextBlock([
      if (c.showStereotypes)
        if (!diagram.hideStereotypes)
          for (final s in e.stereotypes) ('«$s»', small),
      (e.label, font),
    ], measurer);
  }

  _ClassBox _classBox(DescriptionElement e) => switch (e.kind) {
        ElementKind.map => _mapBox(e),
        _ => _memberBox(e),
      };

  /// Size of the circles with letters.
  ({double radius, double fontSize}) get _letter {
    double? number(String name) {
      final key = 'circledcharacter$name';
      return double.tryParse(
          theme.any([key]) ?? diagram.style?.theme?.skinparams[key] ?? '');
    }

    final fontSize = (number('fontsize') ?? 17).clamp(1.0, 200.0);
    return (
      radius: (number('radius') ?? (fontSize / 3).floorToDouble() + 6)
          .clamp(1, 200),
      fontSize: fontSize,
    );
  }

  /// The picture in place of the letter in a circle.
  Sprite? _spotSprite(DescriptionElement e) =>
      findSprite(e.classifier?.spotSprite ?? e.sprite, diagram.sprites);

  _ClassBox _memberBox(DescriptionElement e) {
    final c = e.classifier!;
    final header = _classHeader(e);
    final isObject = e.kind == ElementKind.object;
    final hasSpot = !isObject && c.showSpot;
    final picture = hasSpot ? _spotSprite(e) : null;
    final spot =
        picture == null ? Size.square(2 * _letter.radius) : spriteSize(picture);
    final font = _memberFont(e);

    // Header: spot, visibility of the class, name.
    final side = isObject ? 7.0 : 3.0;
    final lead =
        (hasSpot ? spot.width + 4 : 0.0) + (c.visibility == null ? 0 : 12);
    final generic = c.generics == null
        ? null
        : _plain(c.generics!,
            font.copyWith(fontSize: 12, fontStyle: FontStyle.italic));
    final headerWidth = lead +
        side * 2 +
        header.size.width +
        (generic == null ? 0 : generic.size.width + 4);
    final headerHeight = isObject
        ? header.size.height + 4
        : math.max(hasSpot ? spot.height + 10 : 0.0, header.size.height + 10);

    // Members, in compartments of 4 pixels padding.
    final rows =
        <({TextBlock text, Offset at, ClassMember member, double height})>[];
    final rules = <({double y, String style, TextBlock? title})>[];
    var y = headerHeight;
    var width = headerWidth;
    void compartment(Iterable<ClassMember> members) {
      final icons =
          _visibilityIcons && members.any((m) => m.visibility != null);
      y += 4;
      for (final m in members) {
        final mark = icons ? '' : _mark(m.visibility);
        final text = _plain(
            '$mark${m.text}',
            font.copyWith(
              decoration: m.isStatic ? TextDecoration.underline : null,
              fontStyle: m.isAbstract ? FontStyle.italic : null,
            ));
        rows.add((
          text: text,
          at: Offset(icons ? 20 : 6, y),
          member: m,
          height: text.size.height
        ));
        width = math.max(width, text.size.width + (icons ? 26 : 12));
        y += text.size.height;
      }
      y += 4;
    }

    void rule(String style, [TextBlock? title]) {
      if (title != null) {
        y += title.size.height / 2;
        width = math.max(width, title.size.width + 20);
      }
      rules.add((y: y, style: style, title: title));
      if (title != null) y += title.size.height / 2 - 4;
    }

    if (c.members.any((m) => m.separator != null) &&
        (c.showFields || c.showMethods)) {
      var group = <ClassMember>[];
      final first = c.members.first;
      if (first.separator == null) rule('');
      for (final m in c.members) {
        if (m.separator == null) {
          group.add(m);
          continue;
        }
        if (!identical(m, first)) compartment(group);
        group = [];
        rule(m.separator!, m.text.isEmpty ? null : _plain(m.text, font));
      }
      compartment(group);
    } else if (isObject) {
      if (c.showFields) {
        rule('');
        c.members.isEmpty ? y += 16 : compartment(c.members);
      }
    } else {
      if (c.showFields) {
        rule('');
        compartment(c.fields);
      }
      if (c.showMethods) {
        rule('');
        compartment(c.methods);
      }
    }

    // Spare room goes to the sides and a little between spot and name.
    final spare = width - headerWidth;
    final left = generic != null
        ? 0.0
        : hasSpot
            ? spare * 0.45
            : spare / 2;
    return _ClassBox(
      size: Size(width, y),
      header: header,
      headerAt: Offset(left + lead + side + (hasSpot ? spare * 0.1 : 0),
          (headerHeight - header.size.height) / 2),
      spot:
          hasSpot ? Offset(left + 4 + spot.width / 2, headerHeight / 2) : null,
      generics: generic == null
          ? null
          : Rect.fromLTWH(width + 1 - generic.size.width, -3,
              generic.size.width + 2, generic.size.height + 2),
      rows: rows,
      rules: rules,
    );
  }

  _ClassBox _mapBox(DescriptionElement e) {
    final header = _classHeader(e);
    final font = _memberFont(e);
    final members = e.classifier!.members;
    final keys = [for (final m in members) _plain(m.text, font)];
    final values = [
      for (final m in members) m.value == null ? null : _plain(m.value!, font)
    ];
    var keyWidth = 0.0, valueWidth = 0.0, wide = header.size.width + 10;
    for (var i = 0; i < members.length; i++) {
      if (values[i] == null) {
        wide = math.max(wide, keys[i].size.width + 10);
      } else {
        keyWidth = math.max(keyWidth, keys[i].size.width + 10);
        valueWidth = math.max(valueWidth, values[i]!.size.width + 10);
      }
    }
    final width = math.max(wide, keyWidth + valueWidth);
    var y = header.size.height + 4;
    final rows =
        <({TextBlock text, Offset at, ClassMember member, double height})>[];
    final rules = <({double y, String style, TextBlock? title})>[];
    final columns = <(double, double, double)>[];
    for (var i = 0; i < members.length; i++) {
      final key = keys[i], value = values[i];
      final column = value == null ? width : keyWidth;
      rules.add((y: y, style: '--', title: null));
      rows.add((
        text: key,
        at: Offset((column - key.size.width) / 2, y + 2),
        member: members[i],
        height: key.size.height
      ));
      final bottom = y + key.size.height + 4;
      if (value != null) {
        columns.add((keyWidth, y, bottom));
        rows.add((
          text: value,
          at: Offset(keyWidth + 5, y + 2),
          member: ClassMember(members[i].value!),
          height: value.size.height
        ));
      }
      y = bottom;
    }
    return _ClassBox(
      size: Size(width, y),
      header: header,
      headerAt: Offset((width - header.size.width) / 2, 2),
      rows: rows,
      rules: rules,
      columns: columns,
    );
  }

  static String _mark(Visibility? v) => switch (v) {
        Visibility.public => '+',
        Visibility.private => '-',
        Visibility.protected => '#',
        Visibility.packagePrivate => '~',
        Visibility.mandatory => '*',
        null => '',
      };

  void _drawClass(_Item item, ShapeInk ink) {
    final e = item.element, r = item.rect, c = e.classifier!;
    final box = _boxes[e.id]!;
    // Themes with wide borders have wide rules, too.
    final least = diagram.style?.theme == null ? 0.0 : ink.strokeWidth;
    void line(Offset a, Offset b, double width, [String style = '']) =>
        _shapes.add(ScenePath(
          path: Path()
            ..moveTo(a.dx, a.dy)
            ..lineTo(b.dx, b.dy),
          stroke: ink.stroke,
          strokeWidth: math.max(width, least),
          dash: style == '..' ? (1, 2) : null,
        ));

    _shapes.add(ScenePath(
      path: Path()
        ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(_radius(e)))),
      shadow: ink.shadow,
      fill: ink.fill,
      stroke: ink.stroke,
      strokeWidth: ink.strokeWidth,
      dash: ink.dash,
    ));
    final band = e.kind == ElementKind.classifier
        ? _Theme.color(theme.any(['classheaderbackgroundcolor']) ??
            theme._sheet('class.header', 'backgroundcolor'))
        : null;
    if (band != null) {
      final corner = Radius.circular(_radius(e));
      final bottom = box.rules.firstOrNull?.y ?? r.height;
      final whole = bottom >= r.height;
      _shapes.add(ScenePath(
        path: Path()
          ..addRRect(RRect.fromRectAndCorners(
            r.topLeft & Size(r.width, bottom),
            topLeft: corner,
            topRight: corner,
            bottomLeft: whole ? corner : Radius.zero,
            bottomRight: whole ? corner : Radius.zero,
          )),
        fill: band,
        stroke: _clear,
      ));
      _shapes.add(ScenePath(
        path: Path()..addRRect(RRect.fromRectAndRadius(r, corner)),
        stroke: ink.stroke,
        strokeWidth: ink.strokeWidth,
        dash: ink.dash,
      ));
    }
    if (box.spot case final at?) {
      final (letter, color) = _spots[c.kind]!;
      final shown = c.spot ?? letter;
      String? skin(String property) {
        final key = 'stereotype${letter.toLowerCase()}$property';
        final selector = c.spot != null
            ? 'spot'
            : switch (c.kind) {
                ClassKind.abstractClass => 'spotabstractclass',
                final kind =>
                  'spot${kind.name.toLowerCase().replaceFirst('_', '')}',
              };
        return theme.any([
              for (final s in e.stereotypes) '$key<<${s.toLowerCase()}>>',
              key,
            ]) ??
            theme._sheet(
                selector, property == 'bordercolor' ? 'linecolor' : property);
      }

      if (_spotSprite(e) case final picture?) {
        final size = spriteSize(picture);
        drawSprite(
            _shapes,
            picture,
            r.topLeft + at - Offset(size.width / 2, size.height / 2),
            const Color(0xFF000000));
      } else {
        _shapes.add(SceneSpot(
          center: r.topLeft + at,
          radius: _letter.radius,
          fontSize: _letter.fontSize,
          letter: shown,
          fill: c.spotColor ??
              _Theme.color(skin('backgroundcolor')) ??
              (c.spot == null ? color : const Color(0xFFADD1B2)),
          stroke: _Theme.color(skin('bordercolor')) ?? _ink,
          ink: _Theme.color(theme._sheet('spotclass', 'fontcolor')) ??
              const Color(0xFF000000),
        ));
      }
    }
    if (c.visibility != null) {
      _visibilityIcon(
          c.visibility!,
          r.topLeft +
              Offset(box.headerAt.dx - 7,
                  box.headerAt.dy + box.header.size.height * 0.59),
          filled: true);
    }
    box.header.paint(_shapes, r.topLeft + box.headerAt, centered: true);
    if (box.generics case final g?) {
      final at = g.shift(r.topLeft);
      _shapes.add(ScenePath(
        path: Path()..addRect(at),
        fill: const Color(0xFFFFFFFF),
        stroke: ink.stroke,
        dash: (2, 2),
      ));
      _plain(
              c.generics!,
              _memberFont(e)
                  .copyWith(fontSize: 12, fontStyle: FontStyle.italic))
          .paint(_shapes, at.topLeft + const Offset(1, 1));
    }
    for (final rule in box.rules) {
      final y = r.top + rule.y;
      final width = rule.style.isEmpty
          ? 0.5
          : rule.style == '__'
              ? 0.5
              : 1.0;
      for (final at in rule.style == '==' ? [y - 1, y + 1] : [y]) {
        if (rule.title case final title?) {
          final gap = title.size.width / 2 + 2;
          line(Offset(r.left, at), Offset(r.center.dx - gap, at), width,
              rule.style);
          line(Offset(r.center.dx + gap, at), Offset(r.right, at), width,
              rule.style);
        } else {
          line(Offset(r.left, at), Offset(r.right, at), width, rule.style);
        }
      }
      rule.title?.paint(
          _shapes,
          Offset(r.center.dx - rule.title!.size.width / 2,
              y - rule.title!.size.height / 2));
    }
    for (final (x, top, bottom) in box.columns) {
      line(Offset(r.left + x, r.top + top), Offset(r.left + x, r.top + bottom),
          1);
    }
    for (final row in box.rows) {
      final at = r.topLeft + row.at;
      row.text.paint(_shapes, at);
      if (row.at.dx == 20 && row.member.visibility != null) {
        _visibilityIcon(row.member.visibility!,
            Offset(r.left + 11, at.dy + row.height * 0.59),
            filled: row.member.isMethod);
      }
    }
  }

  void _visibilityIcon(Visibility v, Offset c, {required bool filled}) {
    // Themes give all of them one colour and leave them empty.
    final themed = _Theme.color(theme._sheet('visibilityicon', 'linecolor'));
    final (path, stroke, fill) = switch (v) {
      Visibility.public => (
          Path()..addOval(Rect.fromCircle(center: c, radius: 3)),
          const Color(0xFF038048),
          const Color(0xFF84BE84)
        ),
      Visibility.private => (
          Path()..addRect(Rect.fromCenter(center: c, width: 6, height: 6)),
          const Color(0xFFC82930),
          const Color(0xFFF24D5C)
        ),
      Visibility.protected => (
          Path()
            ..addPolygon([
              c.translate(0, -4),
              c.translate(4, 0),
              c.translate(0, 4),
              c.translate(-4, 0),
            ], true),
          const Color(0xFFB38D22),
          const Color(0xFFFFFF44)
        ),
      Visibility.packagePrivate => (
          Path()
            ..addPolygon([
              c.translate(0, -3),
              c.translate(-4, 3),
              c.translate(4, 3),
            ], true),
          const Color(0xFF1963A0),
          const Color(0xFF4177AF)
        ),
      Visibility.mandatory => (
          Path()..addOval(Rect.fromCircle(center: c, radius: 3)),
          const Color(0xFF000000),
          const Color(0xFF000000)
        ),
    };
    _shapes.add(ScenePath(
      path: path,
      fill: themed == null && (filled || v == Visibility.mandatory)
          ? fill
          : _clear,
      stroke: themed ?? stroke,
    ));
  }
}
