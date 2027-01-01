import 'dart:math' as math;

import 'style_block.dart' show StyleRule;
import 'theme_data.dart';

/// Names of the bundled themes, in the order `%get_all_theme()` lists them.
final themeNames = List<String>.unmodifiable(['_none_', ...themeData.keys]);

/// A look for all diagrams, chosen with `!theme`.
class PumlTheme {
  final String name;

  /// Values by lower-cased `diagram.selector.property` or
  /// `selector.property`.
  final _looks = <String, String>{};

  /// Room around the diagram by kind: `d` for descriptions, `q` for
  /// sequences, `a` for activities and so on.
  final margins = <String, (double, double)>{};

  /// Skin parameters the theme sets.
  final skinparams = <String, String>{};

  /// Between the text and the border of participants.
  double? participantPadding;

  /// Colours of `$success`, `$failure` and `$warning`.
  List<String> messageColors = const [];

  PumlTheme._(this.name, String data) {
    final lines = data.split('\n');
    _readSettings(lines.first);
    for (final line in lines.skip(1)) {
      final colon = line.indexOf(':');
      final values = <String, String>{};
      // Names of fonts may have spaces, and come last.
      final font = line.indexOf(RegExp('[: ]N'), colon);
      final end = font < 0 ? line.length : font;
      for (final token
          in line.substring(math.min(colon + 1, end), end).split(' ')) {
        if (token.isEmpty) continue;
        final property = _properties[token[0]]!;
        final value = token.substring(1);
        values[property] = switch (token[0]) {
          'F' || 'S' || 'C' => value == '-' ? 'transparent' : _color(value),
          'Y' => value.replaceAll('+', ' '),
          _ => value,
        };
      }
      if (font >= 0) values['fontname'] = line.substring(font + 2);
      final names = line.substring(0, colon);
      for (final name in (names == '*' ? themedSelectors : names).split(',')) {
        for (final MapEntry(:key, :value) in values.entries) {
          if (names == '*') _everywhere[key] = value;
          for (final selector in _expand(name)) {
            _looks['$selector.$key'] = value;
          }
        }
      }
    }
  }

  /// Applies where no selector of the theme does.
  final _everywhere = <String, String>{};

  static const _properties = {
    'F': 'backgroundcolor',
    'S': 'linecolor',
    'W': 'linethickness',
    'R': 'roundcorner',
    'H': 'shadowing',
    'P': 'padding',
    'G': 'margin',
    'C': 'fontcolor',
    'Z': 'fontsize',
    'Y': 'fontstyle',
  };

  static const _diagrams = {
    'q': ['sequencediagram'],
    'a': ['activitydiagram'],
    's': ['statediagram'],
    'm': ['mindmapdiagram'],
    'w': ['wbsdiagram'],
    'j': ['jsondiagram', 'yamldiagram'],
    'g': ['ganttdiagram'],
    'n': ['nwdiagdiagram'],
    't': ['timingdiagram'],
    'e': ['ebnf'],
    'r': ['regex'],
  };

  static final _cache = <String, PumlTheme>{};

  /// The bundled theme [name]; null when there is none.
  static PumlTheme? of(String name) {
    final data = themeData[name];
    return data == null ? null : _cache[name] ??= PumlTheme._(name, data);
  }

  static String _color(String value) =>
      value.splitMapJoin(RegExp(r'[-|/\\]'), onNonMatch: (hex) => '#$hex');

  static Iterable<String> _expand(String name) {
    final slash = name.indexOf('/');
    return slash < 0
        ? [name]
        : [
            for (final diagram in _diagrams[name.substring(0, slash)]!)
              '$diagram.${name.substring(slash + 1)}'
          ];
  }

  void _readSettings(String line) {
    for (final token in line.split(' ')) {
      if (token.isEmpty) continue;
      final value = token.substring(1);
      switch (token[0]) {
        case 'P':
          participantPadding = double.parse(value);
        case 'M':
          skinparams['participantpadding'] = value;
        case 'D':
          skinparams['dpi'] = value;
        case 'O':
          final parts = value.split(',');
          skinparams['circledcharacterradius'] = parts.first;
          skinparams['circledcharacterfontsize'] = parts.last;
        case 'I':
          skinparams['handwritten'] = 'true';
        case r'$':
          messageColors = value.split(',');
        case final kind:
          final parts = value.split(',').map(double.parse);
          margins[kind] = (parts.first, parts.last);
      }
    }
  }

  /// Like [StyleSheet.value]; everything is in lower case. A selector that
  /// ends in `+` is for elements with others inside.
  String? value(String diagram, String selector, String property) {
    if (selector.isEmpty) {
      return _looks[diagram == 'root' || diagram == 'document'
              ? '$diagram.$property'
              : '$diagram..$property'] ??
          (diagram == 'document' ? null : _everywhere[property]);
    }
    final own = _looks['$diagram.$selector.$property'] ??
        (diagram == 'jsondiagram' || diagram == 'yamldiagram'
            ? null
            : _looks['$selector.$property']);
    return own == null && selector.endsWith('+')
        ? value(diagram, selector.substring(0, selector.length - 1), property)
        : own;
  }

  /// The looks of [diagram] as rules.
  Iterable<StyleRule> rulesOf(String diagram) sync* {
    final prefix = '${diagram.toLowerCase()}.';
    for (final MapEntry(:key, :value) in _looks.entries) {
      if (!key.startsWith(prefix)) continue;
      final path = key.split('.');
      yield (
        path: path.sublist(0, path.length - 1),
        property: path.last,
        value: value
      );
    }
  }
}
