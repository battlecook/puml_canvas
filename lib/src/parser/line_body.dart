import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import '../text/colors.dart' as text_colors;
import '../text/pictures.dart';
import '../text/sprite_codec.dart';
import '../text/style_block.dart';
import '../text/theme.dart';
import 'parser.dart' show ParserException;

typedef SourceLine = ({String text, int line, int column});

RegExp _re(String pattern) => RegExp('^$pattern', caseSensitive: false);

/// The skin parameter the preprocessor turns `!theme` into.
const themeParam = 'puml-theme';

/// Shared machinery for diagram bodies that are parsed line by line: cursor,
/// comments, `<style>`, skinparam and the title/header/... decorations.
abstract class LineBodyParser {
  final style = StyleSheet();

  /// Skin parameters by lower-cased, prefix-expanded name.
  final skinparams = <String, String>{};

  late List<SourceLine> lines;
  var pos = 0;

  String? title;
  String? caption;
  HeaderFooter? header;
  HeaderFooter? footer;
  Legend? legend;
  String? mainframe;
  Scale? scale;
  final sprites = <String, Sprite>{};

  ParserException error(String message) {
    if (lines.isEmpty) return ParserException(message, 0, 0);
    final src = lines[math.min(pos, lines.length - 1)];
    return ParserException(message, src.line, src.column);
  }

  /// Consumes lines up to the one matching [end] and returns them.
  List<String> readBlock(RegExp end) {
    final start = pos;
    final out = <String>[];
    while (++pos < lines.length) {
      final raw = lines[pos].text;
      if (end.hasMatch(raw.trim())) return out;
      out.add(raw);
    }
    pos = start;
    throw error('Unterminated block "${lines[start].text.trim()}"');
  }

  /// Consumes blank lines and comments; true when [text] was one.
  bool skipTrivia(String text) {
    if (text.isEmpty || text.startsWith("'")) return true;
    if (!text.startsWith("/'")) return false;
    while (!lines[pos].text.contains("'/") && pos + 1 < lines.length) {
      pos++;
    }
    return true;
  }

  /// Handles the statements every diagram type accepts.
  bool parseCommon(String s) {
    final lower = s.toLowerCase();
    if (lower.startsWith('<style>')) {
      final inline =
          RegExp(r'<style>(.*)</style>', caseSensitive: false).firstMatch(s);
      style.addBlock(inline?.group(1) ?? readBlock(_re('</style>')).join('\n'));
      return true;
    }
    if (_re(r'!pragma\b').hasMatch(s)) return true;
    // Cuts the printed picture into sheets.
    if (_re(r'page\s+\d+\s*x\s*\d+$').hasMatch(s)) return true;
    var m = _re(r'mainframe\s+(.+)$').firstMatch(s);
    if (m != null) {
      mainframe = m[1]!.trim();
      return true;
    }
    if (_readScale(s) || _readSprite(s)) return true;
    m = _re(r'skinparam\s+((?:<<.*?>>|\S)+?)?\s*\{\s*$').firstMatch(s);
    if (m != null) {
      final prefix = [m[1] ?? ''];
      for (final raw in _readBraces()) {
        final line = raw.trim();
        if (line == '}') {
          prefix.removeLast();
        } else if (line.endsWith('{')) {
          prefix.add(line.substring(0, line.length - 1).trim());
        } else {
          final p = RegExp(r'^((?:<<.*?>>|\S)+)\s+(.+)$').firstMatch(line);
          if (p != null) {
            skinparams['${prefix.join()}${p[1]}'.toLowerCase()] = p[2]!;
          }
        }
      }
      return true;
    }
    m = _re(r'skinparam\s+((?:<<.*?>>|\S)+)\s+(.+)$').firstMatch(s);
    if (m != null) {
      final name = m[1]!.toLowerCase(), value = m[2]!.trim();
      if (name == themeParam) {
        _useTheme(value);
      } else {
        skinparams[name] = value;
      }
      return true;
    }
    return _parseDecoration(s);
  }

  static final _look = RegExp(
      r'color|font|thickness|roundcorner|shadowing|padding|dpi|handwritten');

  /// A theme replaces the looks set before it.
  void _useTheme(String name) {
    final theme = PumlTheme.of(name);
    style.theme = theme;
    skinparams.removeWhere((key, _) => key.contains(_look));
    if (theme != null) skinparams.addAll(theme.skinparams);
  }

  BlockLook? _blockLook(String name) {
    String? read(String skin, String property) =>
        skinparams['$name$skin'] ?? style.value('document', name, property);
    final values = [
      read('backgroundcolor', 'BackgroundColor'),
      read('bordercolor', 'LineColor'),
      read('borderthickness', 'LineThickness'),
      read('borderroundcorner', 'RoundCorner'),
      read('fontcolor', 'FontColor'),
      read('fontsize', 'FontSize'),
      read('fontname', 'FontName'),
      read('fontstyle', 'FontStyle'),
    ];
    if (values.every((v) => v == null)) return null;
    Color? color(String? v) => v == null
        ? null
        : v.toLowerCase() == 'transparent'
            ? const Color(0x00000000)
            : text_colors.tryParseColor(v);
    double? number(String? v) {
      final n = double.tryParse(v ?? '');
      return n == null || !n.isFinite ? null : n.clamp(0, 1000);
    }

    return BlockLook(
      fill: color(values[0]),
      stroke: color(values[1]),
      strokeWidth: number(values[2]),
      corner: number(values[3]),
      fontColor: color(values[4]),
      fontSize: number(values[5]),
      fontName: values[6],
      fontStyle: values[7]?.toLowerCase(),
    );
  }

  bool _readScale(String s) {
    final m = _re(r'scale\s+(max\s+)?([\d.]+)\s*(?:([/*x])\s*([\d.]+)|'
            r'(width|height))?$')
        .firstMatch(s);
    final a = double.tryParse(m?[2] ?? ''), b = double.tryParse(m?[4] ?? '1');
    if (m == null || a == null || a <= 0 || b == null || b <= 0) return false;
    final max = m[1] != null;
    scale = switch (m[3]?.toLowerCase() ?? m[5]?.toLowerCase()) {
      '/' => Scale(factor: a / b, max: max),
      'x' || '*' => Scale(width: a, height: b, max: max),
      'width' => Scale(width: a, max: max),
      'height' => Scale(height: a, max: max),
      _ => Scale(factor: a, max: max),
    };
    return true;
  }

  static final _svgStart = _re(r'sprite\s+\$?([\w/.-]+)\s+(<svg\b.*)$');

  static final _sprite = _re(
      r'sprite\s+\$?([\w/-]+)\s*(?:\[(\d+)x(\d+)(?:/(\d+)(z)?)?\])?\s*(.*)$');

  /// `sprite $name { rows }`, `sprite $name [48x48/16z] data` or
  /// `sprite $name jar:archimate/process`.
  bool _readSprite(String s) {
    final svg = _svgStart.firstMatch(s);
    if (svg != null) {
      final source = StringBuffer(svg[2]!);
      final end = RegExp('</svg>', caseSensitive: false);
      if (!end.hasMatch(s)) {
        final start = pos;
        while (++pos < lines.length) {
          source.write('\n${lines[pos].text}');
          if (end.hasMatch(lines[pos].text)) break;
        }
        if (pos >= lines.length) {
          pos = start;
          throw error('Unterminated picture');
        }
      }
      sprites[svg[1]!] = Sprite(const [], svg: '$source');
      return true;
    }
    final m = _sprite.firstMatch(s);
    if (m == null) return false;
    final rest = m[6]!.trim();
    if (rest.startsWith('jar:')) {
      sprites[m[1]!] = Sprite(const [], icon: rest.substring(4));
      return true;
    }
    if (PumlImages.sourcesIn(s).firstOrNull case final file?) {
      sprites[m[1]!] = Sprite(const [], file: file);
      return true;
    }
    final block = rest == '{';
    final levels = int.tryParse(m[4] ?? '') ?? 16;
    // External pictures of other kinds are not read.
    if (!block && m[5] == null || !const {4, 8, 16}.contains(levels)) {
      if (block) readBlock(RegExp(r'^\}$'));
      return true;
    }
    final rows = decodeSprite(
      block ? readBlock(RegExp(r'^\}$')) : [rest],
      width: int.tryParse(m[2] ?? ''),
      height: int.tryParse(m[3] ?? ''),
      levels: levels,
      packed: m[5] != null,
    );
    if (rows != null) sprites[m[1]!] = Sprite(rows);
    return true;
  }

  List<String> _readBraces() {
    final out = <String>[];
    var depth = 1;
    while (++pos < lines.length) {
      final text = lines[pos].text;
      depth += '{'.allMatches(text).length - '}'.allMatches(text).length;
      if (depth <= 0) return out;
      out.add(text);
    }
    throw error('Unterminated "{" block');
  }

  /// Whether an `end [keyword]` follows that no later line opens.
  bool _closes(String keyword) {
    for (final line in lines.skip(pos + 1)) {
      final text = line.text.trim();
      if (_re('end\\s*$keyword\$').hasMatch(text)) return true;
      if (_re('$keyword\\b').hasMatch(text)) return false;
    }
    return false;
  }

  bool _parseDecoration(String s) {
    final m = _re(r'(title|caption|header|footer|legend|'
            r'(?:left|right|center)\s+(?:header|footer))\b\s*(.*)$')
        .firstMatch(s);
    if (m == null) return false;
    final words = m[1]!.toLowerCase().split(RegExp(r'\s+'));
    final keyword = words.last;
    var alignment = words.length > 1 ? words.first : null;
    var rest = m[2]!.trim().replaceFirst(RegExp(r'^:\s*'), '');
    final atTop = keyword == 'legend' && _re(r'top\b').hasMatch(rest);
    if (keyword != 'title' && keyword != 'caption') {
      final a = _re(r'(?:(?:top|bottom)\s+)?(left|right|center)\b\s*(.*)$')
          .firstMatch(rest);
      if (a != null) {
        alignment ??= a[1]!.toLowerCase();
        rest = a[2]!;
      }
    }
    if (rest.isEmpty || keyword == 'legend') {
      rest =
          readBlock(_re('end\\s*$keyword\$')).map((l) => l.trim()).join('\n');
    } else if (_closes(keyword)) {
      // The block may start on the line of the keyword.
      final more = readBlock(_re('end\\s*$keyword\$')).map((l) => l.trim());
      rest = [rest, ...more].join('\n');
    }
    rest = rest.replaceAll(r'\n', '\n');
    TextAlign align(TextAlign fallback) => switch (alignment) {
          'left' => TextAlign.left,
          'right' => TextAlign.right,
          'center' => TextAlign.center,
          _ => fallback,
        };
    switch (keyword) {
      case 'title':
        title = rest;
      case 'caption':
        caption = rest;
      case 'header':
        header = HeaderFooter(text: rest, align: align(TextAlign.right));
      case 'footer':
        footer = HeaderFooter(text: rest, align: align(TextAlign.center));
      case 'legend':
        legend =
            Legend(text: rest, align: align(TextAlign.center), atTop: atTop);
    }
    return true;
  }

  /// Consumes every common statement in [source] and returns the rest.
  List<SourceLine> strip(List<SourceLine> source) {
    lines = source;
    final rest = <SourceLine>[];
    for (pos = 0; pos < lines.length; pos++) {
      final line = lines[pos];
      if (!parseCommon(line.text.trim())) rest.add(line);
    }
    return rest;
  }

  DiagramDecorations buildDecorations() {
    final background = skinparams['backgroundcolor'] ??
        style.value('document', '', 'BackgroundColor') ??
        style.value('root', '', 'BackgroundColor');
    final fontSize = skinparams['defaultfontsize'];
    final dpi = double.tryParse(skinparams['dpi'] ?? '');
    return DiagramDecorations(
      title: title,
      caption: caption,
      header: header,
      footer: footer,
      legend: legend,
      mainframe: mainframe,
      sprites: sprites,
      looks: {
        for (final name in const [
          'title',
          'header',
          'footer',
          'legend',
          'caption',
          'mainframe',
        ])
          if (_blockLook(name) case final look?) name: look,
      },
      theme: style.theme,
      handwritten: skinparams['handwritten']?.toLowerCase() == 'true',
      scale:
          scale ?? (dpi == null || dpi <= 0 ? null : Scale(factor: dpi / 96)),
      skin: SkinParams(
        backgroundColor: background == null
            ? null
            : background.toLowerCase() == 'transparent'
                ? const Color(0x00000000)
                : text_colors.tryParseColor(background),
        defaultFontSize: fontSize == null ? null : double.tryParse(fontSize),
      ),
    );
  }
}

/// Extracts the common statements from a body that has its own parser.
class CommonStatements extends LineBodyParser {}
