import 'package:flutter/painting.dart';

import 'colors.dart';
import 'emoji.dart';
import 'open_iconic.dart';
import 'pictures.dart';

/// Turns Creole and HTML-like markup into spans. Pictures (`<img:name>`) come
/// from [images]; those not in there show as `[img]`.
TextSpan parseInlineMarkup(String input, TextStyle baseStyle,
    {PumlImages images = PumlImages.none}) {
  final parser = _Parser(input, baseStyle.fontSize ?? 14, images);
  final children = parser.parse();
  return TextSpan(style: baseStyle, children: children);
}

enum _TagKind {
  bold,
  italic,
  underline,
  strikethrough,
  monospace,
  color,
  size,
  background,
  coloredUnderline,
  coloredStrike,
  wavyUnderline,
  font,
}

class _OpenTag {
  final _TagKind kind;
  final String rawOpen;
  final List<InlineSpan> children;
  final Color? color;
  final double? size;
  final String? family;
  _OpenTag({
    required this.kind,
    required this.rawOpen,
    this.color,
    this.size,
    this.family,
  }) : children = <InlineSpan>[];
}

class _Parser {
  final String input;
  final double _fontSize;
  final PumlImages _images;
  int _pos = 0;
  final StringBuffer _buf = StringBuffer();
  final List<_OpenTag> _stack = <_OpenTag>[];
  final List<InlineSpan> _root = <InlineSpan>[];

  _Parser(this.input, this._fontSize, this._images);

  List<InlineSpan> parse() {
    while (_pos < input.length) {
      final ch = input[_pos];

      if (ch == '\\' && _pos + 1 < input.length && input[_pos + 1] == 'n') {
        _flushText();
        _appendSpan(const TextSpan(text: '\n'));
        _pos += 2;
        continue;
      }

      // `~` takes the meaning away from the markup that follows it.
      if (ch == '~') {
        final next = _escapable.matchAsPrefix(input, _pos + 1);
        if (next != null) {
          _buf.write(next[0]);
          _pos = next.end;
          continue;
        }
      }

      if (ch == '[' && _peek(1) == '[' && _tryConsumeLink()) continue;

      if (ch == '&' && _peek(1) == '#') {
        final m = _entity.matchAsPrefix(input, _pos);
        if (m != null) {
          _buf.write(_character(int.parse(m[1]!)));
          _pos = m.end;
          continue;
        }
      }

      if (ch == '<') {
        if (_tryConsumeIcon() || _tryConsumeGlyph() || _tryConsumeTag()) {
          continue;
        }
      }

      if (ch == '*' && _peek(1) == '*') {
        if (_toggleMarkdown(_TagKind.bold, '**')) {
          _pos += 2;
          continue;
        }
      }

      // The slashes of `http://` are not markup.
      if (ch == '/' && _peek(1) == '/' && _peek(-1) != ':') {
        if (_toggleMarkdown(_TagKind.italic, '//')) {
          _pos += 2;
          continue;
        }
      }

      if (ch == '_' && _peek(1) == '_') {
        if (_toggleMarkdown(_TagKind.underline, '__')) {
          _pos += 2;
          continue;
        }
      }

      if (ch == '~' && _peek(1) == '~') {
        if (_toggleMarkdown(_TagKind.wavyUnderline, '~~')) {
          _pos += 2;
          continue;
        }
      }

      if (ch == '"' && _peek(1) == '"') {
        if (_toggleMarkdown(_TagKind.monospace, '""')) {
          _pos += 2;
          continue;
        }
      }

      // `--text--` as a strikethrough alternative; only treat as markup when
      // adjacent to non-whitespace so plain `--` separators stay intact.
      if (ch == '-' && _peek(1) == '-') {
        if (_canToggleDoubleDash()) {
          if (_toggleMarkdown(_TagKind.strikethrough, '--')) {
            _pos += 2;
            continue;
          }
        }
      }

      _buf.write(ch);
      _pos++;
    }

    _flushText();
    while (_stack.isNotEmpty) {
      _collapseTop();
    }
    return _root;
  }

  static final _escapable =
      RegExp(r'\*\*|//|__|""|--|\[\[|~~|<(?=[A-Za-z/&:$#])');
  static final _entity = RegExp(r'&#(\d{1,7});');
  static final _link = RegExp(
      r'\[\[\s*(?:"([^"\]]*)"|([^\s\]{}|]*))\s*(?:\{([^}]*)\})?[\s|]*([^\]]*)\]\]');
  static final _icon = RegExp(r'<&([\w-]+)(?:\*([\d.]+))?'
      r'(?:,color=([#\w]+)|\{([^{}>]*)\})?>');
  static final _iconScale = RegExp(r'scale=([\d.]+)');
  static final _iconColor = RegExp(r'color=([#\w]+)');
  static final _glyph =
      RegExp(r'<U\+([0-9A-Fa-f]{1,6})>|<(#\w+)?:([^:<>\s]+):>');

  static String _character(int code) =>
      code <= 0x10FFFF ? String.fromCharCode(code) : '\uFFFD';

  /// `[[url]]`, `[[url label]]` and `[[url{tooltip} label]]`.
  bool _tryConsumeLink() {
    final m = _link.matchAsPrefix(input, _pos);
    if (m == null) return false;
    final url = m[1] ?? m[2]!;
    final label = m[4]!.trim();
    if (label.isEmpty && url.isEmpty) return false;
    _flushText();
    _appendSpan(TextSpan(
      style: const TextStyle(
        color: Color(0xFF0000FF),
        decoration: TextDecoration.underline,
      ),
      children: label.isEmpty
          ? [TextSpan(text: url)]
          : _Parser(label, _currentSize, _images).parse(),
    ));
    _pos = m.end;
    return true;
  }

  double get _currentSize {
    for (final tag in _stack.reversed) {
      if (tag.size != null) return tag.size!;
    }
    return _fontSize;
  }

  /// `<&person>`: an icon of Open Iconic, two thirds of the font size high.
  /// `<&person*2,color=red>` and `<&person{scale=2,color=red}>` change it.
  bool _tryConsumeIcon() {
    final m = _icon.matchAsPrefix(input, _pos);
    final glyph = m == null ? null : openIconicGlyph(m[1]!);
    if (glyph == null) return false;
    final options = m![4] ?? '';
    final color = m[3] ?? _iconColor.firstMatch(options)?[1];
    final scale =
        double.tryParse(m[2] ?? _iconScale.firstMatch(options)?[1] ?? '') ?? 1;
    _flushText();
    _appendSpan(TextSpan(
      text: glyph,
      style: TextStyle(
        color: color == null ? null : tryParseColor(color),
        fontFamily: openIconicFamily,
        fontSize:
            _currentSize * 2 / 3 * (scale > 0 ? scale.clamp(0.1, 100) : 1),
        height: scale > 1 ? 1 : null,
        fontWeight: FontWeight.normal,
        fontStyle: FontStyle.normal,
        letterSpacing: 1,
      ),
    ));
    _pos = m.end;
    return true;
  }

  /// `<U+221E>`, `<:1f600:>` and the named emoji in [emojiCodes], which are
  /// larger than the text. `<#red:sunny:>` colours one where the font can.
  bool _tryConsumeGlyph() {
    final m = _glyph.matchAsPrefix(input, _pos);
    if (m == null) return false;
    final name = m[3]?.toLowerCase();
    final code = m[1] != null
        ? int.parse(m[1]!, radix: 16)
        : emojiCodes[name] ??
            (name!.length > 3 ? int.tryParse(name, radix: 16) : null);
    if (code == null) return false;
    _pos = m.end;
    if (m[1] != null) {
      _buf.write(_character(code));
      return true;
    }
    final color = m[2] == null ? null : tryParseColor(m[2]!);
    _flushText();
    _appendSpan(TextSpan(
      // The selector asks for a picture in one colour.
      text: '${_character(code)}${color == null ? '' : '\uFE0E'}',
      // Emoji are 1.25 times as wide as their font size.
      style: TextStyle(
        color: color,
        fontSize: _currentSize * 1.2,
        height: 1.625 / 1.2,
        fontWeight: FontWeight.normal,
        fontStyle: FontStyle.normal,
      ),
    ));
    return true;
  }

  String? _peek(int offset) {
    final p = _pos + offset;
    if (p < 0 || p >= input.length) return null;
    return input[p];
  }

  bool _canToggleDoubleDash() {
    // Avoid eating `--` separators / arrow bodies: require either an open
    // strike already on the stack (closing case) or a non-space char ahead.
    if (_findOpenIndex(_TagKind.strikethrough) >= 0) return true;
    final ahead = _pos + 2 < input.length ? input[_pos + 2] : ' ';
    return ahead != ' ' && ahead != '\t' && ahead != '\n';
  }

  bool _toggleMarkdown(_TagKind kind, String marker) {
    final idx = _findOpenIndex(kind);
    if (idx >= 0) {
      _flushText();
      _closeTo(idx);
      return true;
    }
    // `****` and markers that are never closed are plain text.
    if (input.indexOf(marker, _pos + 2) <= _pos + 2) return false;
    _flushText();
    _stack.add(_OpenTag(kind: kind, rawOpen: marker));
    return true;
  }

  int _findOpenIndex(_TagKind kind) {
    for (var i = _stack.length - 1; i >= 0; i--) {
      if (_stack[i].kind == kind) return i;
    }
    return -1;
  }

  bool _tryConsumeTag() {
    final close = input.indexOf('>', _pos + 1);
    if (close < 0) return false;
    final inner = input.substring(_pos + 1, close);
    if (inner.isEmpty) return false;

    final lower = inner.toLowerCase();

    if (lower == 'br' || lower == 'br/' || lower == 'br /') {
      _flushText();
      _appendSpan(const TextSpan(text: '\n'));
      _pos = close + 1;
      return true;
    }

    // `<img sourceforge.jpg>`, `<img:foo.png{scale=2}>`, `<img src=foo.png>`.
    if (lower == 'img' ||
        lower.startsWith('img:') ||
        lower.startsWith('img=') ||
        lower.startsWith('img/') ||
        lower.startsWith('img ')) {
      _flushText();
      final tag = readPictureTag(inner.substring(3));
      _appendSpan(tag == null
          ? const TextSpan(text: '[img]')
          : _images.spanFor(tag.source, tag.scale));
      _pos = close + 1;
      return true;
    }

    final isClosing = inner.startsWith('/');
    if (isClosing) {
      final name = inner.substring(1).toLowerCase().trim();
      final kind = _kindForCloseName(name);
      if (kind == null) return false;
      final idx = _findOpenIndex(kind);
      if (idx < 0) return false;
      _flushText();
      _closeTo(idx);
      _pos = close + 1;
      return true;
    }

    final tag = _parseOpenTag(inner);
    if (tag == null) return false;
    _flushText();
    _stack.add(tag);
    _pos = close + 1;
    return true;
  }

  _TagKind? _kindForCloseName(String name) {
    final base = name.split(RegExp(r'[:=\s]')).first;
    switch (base) {
      case 'b':
        return _TagKind.bold;
      case 'i':
        return _TagKind.italic;
      case 'u':
        // Could close `<u>` (plain underline) or `<u:color>` (colored).
        return _findOpenIndex(_TagKind.coloredUnderline) >= 0
            ? _TagKind.coloredUnderline
            : _TagKind.underline;
      case 's':
      case 'strike':
        return _findOpenIndex(_TagKind.coloredStrike) >= 0
            ? _TagKind.coloredStrike
            : _TagKind.strikethrough;
      case 'w':
        return _TagKind.wavyUnderline;
      case 'color':
        return _TagKind.color;
      case 'font':
        return _findOpenIndex(_TagKind.font) >= 0
            ? _TagKind.font
            : _TagKind.color;
      case 'size':
        return _TagKind.size;
      case 'back':
        return _TagKind.background;
      default:
        return null;
    }
  }

  _OpenTag? _parseOpenTag(String inner) {
    final trimmed = inner.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();

    if (lower == 'b') {
      return _OpenTag(kind: _TagKind.bold, rawOpen: '<$inner>');
    }
    if (lower == 'i') {
      return _OpenTag(kind: _TagKind.italic, rawOpen: '<$inner>');
    }
    if (lower == 'u') {
      return _OpenTag(kind: _TagKind.underline, rawOpen: '<$inner>');
    }
    if (lower == 'w') {
      return _OpenTag(kind: _TagKind.wavyUnderline, rawOpen: '<$inner>');
    }
    if (lower.startsWith('font:')) {
      return _OpenTag(
        kind: _TagKind.font,
        rawOpen: '<$inner>',
        family: trimmed.substring(5).trim(),
      );
    }
    if (lower == 's' || lower == 'strike') {
      return _OpenTag(kind: _TagKind.strikethrough, rawOpen: '<$inner>');
    }

    // `<u:red>` colored underline; `<s:red>` / `<strike:red>` colored strike;
    // `<w:#FF33FF>` wavy underline.
    final coloredDeco = RegExp(
      r'^(u|s|strike|w)\s*[:=]\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (coloredDeco != null) {
      final kindName = coloredDeco.group(1)!.toLowerCase();
      final color = tryParseColor(coloredDeco.group(2)!.trim());
      if (color == null) return null;
      final kind = switch (kindName) {
        'u' => _TagKind.coloredUnderline,
        's' || 'strike' => _TagKind.coloredStrike,
        'w' => _TagKind.wavyUnderline,
        _ => _TagKind.coloredUnderline,
      };
      return _OpenTag(kind: kind, rawOpen: '<$inner>', color: color);
    }

    // `<back:cadetblue>` / `<back=#aabb00>` text background.
    if (lower.startsWith('back:') ||
        lower.startsWith('back=') ||
        lower.startsWith('back ')) {
      final spec = trimmed.substring(5).trim();
      final color = tryParseColor(spec);
      if (color == null) return null;
      return _OpenTag(
        kind: _TagKind.background,
        rawOpen: '<$inner>',
        color: color,
      );
    }

    // `<color:red>`, `<color=red>`, `<color red>` and `<color #118888>` all
    // map to a font-color span. The space-delimited form (often used with
    // hex values) needs to be handled in addition to the `:` / `=` forms.
    if (lower.startsWith('color:') ||
        lower.startsWith('color=') ||
        lower.startsWith('color ')) {
      final spec = trimmed.substring(6).trim();
      final color = tryParseColor(spec);
      if (color == null) return null;
      return _OpenTag(
        kind: _TagKind.color,
        rawOpen: '<$inner>',
        color: color,
      );
    }

    // `<font color=red>` and `<font color="#ff0000" size=12>` — pick out the
    // attributes and map to color/size, ignoring face etc.
    if (lower.startsWith('font') && (lower.length == 4 || lower[4] == ' ')) {
      final attrs = trimmed.substring(4).trim();
      final colorMatch =
          RegExp(r'''color\s*[:=]\s*"?([^"\s]+)"?''').firstMatch(attrs);
      final sizeMatch = RegExp(r'''size\s*[:=]\s*"?([0-9]+(?:\.[0-9]+)?)"?''')
          .firstMatch(attrs);
      Color? color;
      if (colorMatch != null) {
        color = tryParseColor(colorMatch.group(1)!);
      }
      double? size;
      if (sizeMatch != null) {
        size = double.tryParse(sizeMatch.group(1)!);
      }
      if (color != null) {
        return _OpenTag(
          kind: _TagKind.color,
          rawOpen: '<$inner>',
          color: color,
          size: size,
        );
      }
      if (size != null) {
        return _OpenTag(
          kind: _TagKind.size,
          rawOpen: '<$inner>',
          size: size,
        );
      }
      return null;
    }

    if (lower.startsWith('size:') || lower.startsWith('size=')) {
      final spec = trimmed.substring(5).trim();
      final size = double.tryParse(spec);
      if (size == null || size <= 0) return null;
      return _OpenTag(
        kind: _TagKind.size,
        rawOpen: '<$inner>',
        size: size,
      );
    }

    return null;
  }

  void _flushText() {
    if (_buf.isEmpty) return;
    final text = _buf.toString();
    _buf.clear();
    _appendSpan(TextSpan(text: text));
  }

  void _appendSpan(InlineSpan span) {
    if (_stack.isEmpty) {
      _root.add(span);
    } else {
      _stack.last.children.add(span);
    }
  }

  /// Closes the tag at [idx] and those opened after it. Markers such as `**`
  /// that are not closed in there are plain text.
  void _closeTo(int idx) {
    while (_stack.length > idx + 1) {
      if (_stack.last.rawOpen.startsWith('<')) {
        _collapseTop();
        continue;
      }
      final top = _stack.removeLast();
      _appendSpan(TextSpan(text: top.rawOpen));
      top.children.forEach(_appendSpan);
    }
    _collapseTop();
  }

  void _collapseTop() {
    final top = _stack.removeLast();
    final span = TextSpan(
      style: _styleFor(top),
      children: top.children.isEmpty ? null : top.children,
      text: top.children.isEmpty ? '' : null,
    );
    _appendSpan(span);
  }

  TextStyle _styleFor(_OpenTag tag) {
    switch (tag.kind) {
      case _TagKind.bold:
        return const TextStyle(fontWeight: FontWeight.bold);
      case _TagKind.italic:
        return const TextStyle(fontStyle: FontStyle.italic);
      case _TagKind.underline:
        return const TextStyle(decoration: TextDecoration.underline);
      case _TagKind.strikethrough:
        return const TextStyle(decoration: TextDecoration.lineThrough);
      case _TagKind.font:
        return TextStyle(
            fontFamily: tag.family!.toLowerCase().startsWith('monospace')
                ? 'monospace'
                : tag.family);
      case _TagKind.monospace:
        return const TextStyle(fontFamily: 'monospace');
      case _TagKind.color:
        return TextStyle(color: tag.color);
      case _TagKind.size:
        return TextStyle(fontSize: tag.size);
      case _TagKind.background:
        return TextStyle(backgroundColor: tag.color);
      case _TagKind.coloredUnderline:
        return TextStyle(
          decoration: TextDecoration.underline,
          decorationColor: tag.color,
          decorationThickness: 2.0,
        );
      case _TagKind.coloredStrike:
        return TextStyle(
          decoration: TextDecoration.lineThrough,
          decorationColor: tag.color,
        );
      case _TagKind.wavyUnderline:
        return TextStyle(
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.wavy,
          decorationColor: tag.color,
        );
    }
  }
}
