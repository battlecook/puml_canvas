import '../ast/diagram.dart';
import 'line_body.dart';

final _open = RegExp(r'^\{(?:(S[I-]?|T[#!+-]?)(?=\s|$)|([+#!\-*/^])|(?=\s|$))');
final _separator = RegExp(r'^(?:([-=.])\1{3,}|~~|(--|==|\.\.)(?:.*\2)?)$');
final _checkbox = RegExp(r'^\[\s*([xX]?)\s*\]\s*(.*)$');
final _radio = RegExp(r'^\(\s*([xX]?)\s*\)\s*(.*)$');
final _sprite = RegExp(r'^<<\s*(\w+)\s*$');
final _spriteUse = RegExp(r'^<<\s*(\w+)\s*>>$');
final _tree = RegExp(r'^(\++)\s*(.*)$');

/// A container whose closing brace has not been seen yet.
class _Level {
  /// What stands behind `{`: `+`, `#`, `S-`, `T!`, `/`, `*`, `^`, ...
  final String kind;
  final String title;

  /// Line of the opening brace.
  final int line;

  final rows = <List<SaltCell>>[];
  final treeRows = <SaltTreeRow>[];

  /// Cells of tabs and menus, by line.
  final texts = <List<String>>[];

  /// The next cell belongs to the last row.
  var inRow = false;

  /// The last line ended with `|`.
  var continued = false;

  _Level(this.kind, this.title, this.line);

  bool get isTree => kind.startsWith('T');
  bool get isList => kind == '/' || kind == '*';

  void add(SaltCell cell) {
    if (!inRow) rows.add([]);
    inRow = true;
    rows.last.add(cell);
  }
}

/// Parses the wireframes of `@startsalt`.
class SaltParser extends LineBodyParser {
  final _levels = <_Level>[_Level('', '', 0)];
  final _sprites = <String, List<String>>{};
  var _line = 0;

  SaltDiagram parse(List<SourceLine> source) {
    lines = source;
    for (pos = 0; pos < lines.length; pos++) {
      _line = pos;
      final text = lines[pos].text.trim();
      if (text.isEmpty || text.startsWith("'")) continue;
      if (_levels.length == 1 &&
          !text.startsWith('{') &&
          (parseCommon(text) ||
              RegExp(r'^!(option|theme)\b').hasMatch(text) ||
              RegExp(r'^hide\s').hasMatch(text))) {
        continue;
      }
      _readLine(text);
    }
    while (_levels.length > 1) {
      _close();
    }
    final rows = _levels.single.rows;
    return SaltDiagram(
      // The outermost braces are the drawing itself.
      root: rows.length == 1 && rows.single.length == 1
          ? rows.single.single
          : SaltGrid(rows: rows),
      style: style,
      decorations: buildDecorations(),
    );
  }

  void _readLine(String text) {
    final level = _levels.last;
    var rest = text;
    if (!level.continued) level.inRow = false;
    if (!level.isList || level.kind == '*') level.texts.add([]);
    level.continued = false;
    if (level.isTree && !rest.startsWith('}')) {
      _readTreeRow(rest);
      return;
    }
    if (rest.startsWith('|')) rest = rest.substring(1);
    if (rest.trim().isEmpty) return;
    final sprite = _sprite.firstMatch(rest.trim().split('|').last.trim());
    if (sprite != null) {
      // The picture ends with `>>`, and the row goes on behind it.
      final before = rest.lastIndexOf('|');
      if (before >= 0) _readCells(rest.substring(0, before));
      final picture = <String>[];
      while (++pos < lines.length && !lines[pos].text.contains('>>')) {
        picture.add(lines[pos].text.trim());
      }
      _sprites[sprite[1]!] = picture;
      _levels.last.add(SaltSprite(picture));
      if (pos >= lines.length) return;
      rest = lines[pos].text.trim().substring(2).trim();
      if (!rest.startsWith('|')) return;
      rest = rest.substring(1);
    }
    _readCells(rest);
  }

  void _readCells(String text) {
    final parts = text.split('|');
    final continued = parts.length > 1 && parts.last.trim().isEmpty;
    if (continued) parts.removeLast();
    for (final part in parts) {
      _readPart(part.trim());
    }
    _levels.last.continued = continued;
  }

  void _readPart(String part) {
    var text = part;
    while (true) {
      final m = _open.firstMatch(text);
      if (m == null) break;
      final kind = m[1] ?? m[2] ?? '';
      var rest = text.substring(m.end).trim();
      var title = '';
      if (kind == '^') {
        title = rest.replaceAll(RegExp(r'^"|"$'), '');
        rest = '';
      }
      _levels.add(_Level(kind, title, _line)..texts.add([]));
      if (rest.isEmpty) return;
      text = rest;
      if (_levels.last.isTree) {
        _readTreeRow(text);
        return;
      }
    }
    var closing = 0;
    while (text.endsWith('}') && !text.contains('{') && _levels.length > 1) {
      text = text.substring(0, text.length - 1).trim();
      closing++;
      if (closing >= _levels.length - 1) break;
    }
    if (text.isNotEmpty || closing == 0) {
      final level = _levels.last;
      if (level.isList) {
        if (level.texts.isEmpty) level.texts.add([]);
        level.texts.last.add(text);
      } else {
        level.add(_cell(text));
      }
    }
    for (; closing > 0; closing--) {
      _close();
    }
  }

  void _readTreeRow(String text) {
    var row = text;
    final closing = row.endsWith('}');
    if (closing) row = row.substring(0, row.length - 1).trim();
    if (row.isNotEmpty) {
      final m = _tree.firstMatch(row);
      _levels.last.treeRows.add(SaltTreeRow(m?[1]!.length ?? 1,
          [for (final cell in (m?[2] ?? row).split('|')) cell.trim()]));
    }
    if (closing) _close();
  }

  void _close() {
    final level = _levels.removeLast();
    _levels.last.add(_finish(level));
  }

  SaltCell _finish(_Level level) {
    final frame = switch (
        level.kind.isEmpty ? '' : level.kind.substring(level.kind.length - 1)) {
      '#' => SaltFrame.all,
      '!' => SaltFrame.vertical,
      '-' when level.kind != 'S-' => SaltFrame.horizontal,
      '+' || '^' || 'S' || 'I' => SaltFrame.outer,
      '-' => SaltFrame.outer,
      _ => SaltFrame.none,
    };
    if (level.isTree) return SaltTree(rows: level.treeRows, frame: frame);
    final texts = [
      for (final line in level.texts)
        if (line.isNotEmpty) line
    ];
    switch (level.kind) {
      case '/':
        return SaltTabs(
          [for (final line in texts) ...line],
          vertical: _line != level.line,
        );
      case '*':
        final items = <String>[];
        final menus = <String, List<String>>{};
        for (final line in texts) {
          if (items.contains(line.first)) {
            menus[line.first] = line.sublist(1);
          } else {
            items.addAll(line);
          }
        }
        return SaltMenu(items: items, open: menus);
    }
    return SaltGrid(
      rows: level.rows,
      frame: frame,
      title: level.kind == '^' ? level.title : null,
      horizontalScroll: level.kind == 'S' || level.kind == 'S-',
      verticalScroll: level.kind == 'S' || level.kind == 'SI',
    );
  }

  SaltCell _cell(String text) {
    if (text.isEmpty || text == '.') return const SaltLabel('');
    if (text == '*') return const SaltSpan();
    final separator = _separator.firstMatch(text);
    if (separator != null) return SaltSeparator(text[0]);
    if (text.length > 1 && text.startsWith('"') && text.endsWith('"')) {
      return SaltTextField(text.substring(1, text.length - 1));
    }
    if (text.length > 2 && text.startsWith('^') && text.endsWith('^')) {
      final parts = [
        for (final part in text.split('^'))
          if (part.trim().isNotEmpty) part.trim()
      ];
      if (parts.isNotEmpty) {
        return SaltDropList(parts.first, items: parts.sublist(1));
      }
    }
    var m = _checkbox.firstMatch(text);
    if (m != null) {
      return SaltCheckbox(checked: m[1]!.isNotEmpty, label: m[2]!);
    }
    m = _radio.firstMatch(text);
    if (m != null) return SaltRadio(selected: m[1]!.isNotEmpty, label: m[2]!);
    if (text.startsWith('[') && text.endsWith(']') && !text.startsWith('[[')) {
      return SaltButton(text.substring(1, text.length - 1));
    }
    final sprite = _sprites[_spriteUse.firstMatch(text)?[1]];
    if (sprite != null) return SaltSprite(sprite);
    return SaltLabel(text);
  }
}
