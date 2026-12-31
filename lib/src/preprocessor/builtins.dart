import 'dart:convert' as convert;
import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../text/colors.dart';
import 'expression.dart';

/// PlantUML release whose behaviour is followed; the value of `%version()`.
const compatibleVersion = '1.2026.10';

typedef Builtin = Object Function(List<Object> args);

String _s(List<Object> a, int i, [String fallback = '']) =>
    i < a.length ? valueToText(a[i]) : fallback;

int _i(List<Object> a, int i, [int fallback = 0]) {
  if (i >= a.length) return fallback;
  final v = a[i];
  return v is num ? v.toInt() : int.tryParse(valueToText(v).trim()) ?? fallback;
}

int _b(bool v) => v ? 1 : 0;

/// Functions that depend only on their arguments. Those that need the
/// interpreter's state live in the preprocessor itself.
final Map<String, Builtin> pureBuiltins = {
  // Text
  '%strlen': (a) => _s(a, 0).length,
  '%upper': (a) => _s(a, 0).toUpperCase(),
  '%lower': (a) => _s(a, 0).toLowerCase(),
  '%strpos': (a) => _s(a, 0).indexOf(_s(a, 1)),
  '%substr': (a) {
    final s = _s(a, 0);
    final from = math.min(math.max(0, _i(a, 1)), s.length);
    final length = math.max(0, _i(a, 2, s.length));
    return s.substring(from, math.min(from + length, s.length));
  },
  '%splitstr': (a) => _s(a, 0).split(_s(a, 1)),
  '%splitstr_regex': (a) => _s(a, 0).split(RegExp(_s(a, 1))),
  '%string': (a) => _s(a, 0),
  '%quote': (a) => '"',
  '%newline': (a) => r'\n',
  '%n': (a) => r'\n',
  '%breakline': (a) => '\n',
  '%tab': (a) => '\t',
  '%backslash': (a) => r'\',
  '%dollar': (a) => r'$',
  '%percent': (a) => '%',
  '%chr': (a) => String.fromCharCode(_i(a, 0)),
  '%ord': (a) => _s(a, 0).isEmpty ? 0 : _s(a, 0).runes.first,
  // Numbers and logic
  '%intval': (a) => _i(a, 0),
  '%mod': (a) => _i(a, 1) == 0 ? 0 : _i(a, 0).remainder(_i(a, 1)),
  '%dec2hex': (a) => _i(a, 0).toRadixString(16),
  '%hex2dec': (a) => int.tryParse(_s(a, 0), radix: 16) ?? 0,
  '%true': (a) => 1,
  '%false': (a) => 0,
  '%not': (a) => _b(a.isEmpty || !isTruthy(a[0])),
  '%boolval': (a) => _b(const {'true', '1'}.contains(_s(a, 0).toLowerCase())),
  '%random': (a) => a.length > 1
      ? _i(a, 0) + math.Random().nextInt(math.max(1, _i(a, 1) - _i(a, 0)))
      : math.Random().nextInt(math.max(1, _i(a, 0, 2))),
  // Time
  '%now': (a) => DateTime.now().millisecondsSinceEpoch ~/ 1000,
  '%date': (a) => _formatDate(
        a.length > 1
            ? DateTime.fromMillisecondsSinceEpoch(_i(a, 1) * 1000)
            : DateTime.now(),
        _s(a, 0, 'EEE MMM dd HH:mm:ss yyyy'),
      ),
  // JSON
  '%size': (a) => switch (a.firstOrNull) {
        final List<Object?> l => l.length,
        final Map<Object?, Object?> m => m.length,
        _ => _s(a, 0).length,
      },
  '%get_json_type': (a) => switch (a.firstOrNull) {
        List() => 'array',
        Map() => 'object',
        num() => 'number',
        _ => 'string',
      },
  '%get_json_keys': (a) =>
      a.firstOrNull is Map ? [...(a[0] as Map).keys.cast<Object>()] : <Object>[],
  '%get_json_attribute': (a) =>
      a.length > 1 ? ExpressionParser.member(a[0], a[1]) : '',
  '%json_key_exists': (a) =>
      _b(a.firstOrNull is Map && (a[0] as Map).containsKey(_s(a, 1))),
  '%str2json': (a) => fromJson(convert.jsonDecode(_s(a, 0))),
  '%json_add': _jsonSet,
  '%json_set': _jsonSet,
  '%json_remove': (a) => switch (a.firstOrNull) {
        final Map<Object?, Object?> m => {...m}..remove(_s(a, 1)),
        final List<Object?> l => [
            for (final (i, e) in l.indexed)
              if (i != _i(a, 1, -1)) e,
          ],
        _ => '',
      },
  '%json_merge': (a) => switch ((a.firstOrNull, a.elementAtOrNull(1))) {
        (final Map<Object?, Object?> x, final Map<Object?, Object?> y) => {
            ...x,
            ...y
          },
        (final List<Object?> x, final List<Object?> y) => [...x, ...y],
        _ => a.firstOrNull ?? '',
      },
  // Colours
  '%lighten': (a) => _recolor(a, (c) {
        final f = 1 + _i(a, 1) / 100;
        return c.withLightness((c.lightness * f).clamp(0, 1));
      }),
  '%darken': (a) => _recolor(a, (c) {
        final f = 1 - _i(a, 1) / 100;
        return c.withLightness((c.lightness * f).clamp(0, 1));
      }),
  '%reverse_color': (a) {
    final c = tryParseColor(_s(a, 0));
    return c == null
        ? _s(a, 0)
        : _hex(Color(0xFF000000 | (~c.toARGB32() & 0xFFFFFF)));
  },
  '%hsl_color': (a) => _hex(HSLColor.fromAHSL(
          1,
          (_i(a, 0) % 360).toDouble(),
          (_i(a, 1) / 100).clamp(0, 1),
          (_i(a, 2) / 100).clamp(0, 1))
      .toColor()),
  '%is_dark': (a) => _b(_luma(_s(a, 0)) < 128),
  '%is_light': (a) => _b(_luma(_s(a, 0)) >= 128),
  // Environment. Nothing outside the source is visible here.
  '%version': (a) => compatibleVersion,
  '%getenv': (a) => '',
  '%filename': (a) => '',
  '%dirpath': (a) => '',
  '%get_current_theme': (a) => <String, Object>{},
  '%get_all_theme': (a) => <Object>[],
};

Object _jsonSet(List<Object> a) {
  final target = a.firstOrNull;
  if (target is Map && a.length > 2) return {...target, _s(a, 1): a[2]};
  if (target is List && a.length > 1) return [...target, a.last];
  return target ?? '';
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

String _recolor(List<Object> a, HSLColor Function(HSLColor) change) {
  final c = tryParseColor(_s(a, 0));
  return c == null ? _s(a, 0) : _hex(change(HSLColor.fromColor(c)).toColor());
}

double _luma(String color) {
  final v = (tryParseColor(color) ?? const Color(0xFFFFFFFF)).toARGB32();
  return 0.299 * (v >> 16 & 255) + 0.587 * (v >> 8 & 255) + 0.114 * (v & 255);
}

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];
const _days = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday',
];

/// The parts of Java's SimpleDateFormat that make sense in a diagram, with
/// English names.
String _formatDate(DateTime t, String pattern) {
  String pad(int v, int width) => '$v'.padLeft(width, '0');
  final token = RegExp(r"'([^']*)'|([A-Za-z])\2*");
  return pattern.replaceAllMapped(token, (m) {
    if (m[1] != null) return m[1]!.isEmpty ? "'" : m[1]!;
    final n = m[0]!.length;
    return switch (m[2]) {
      'y' || 'Y' => n == 2 ? pad(t.year % 100, 2) : pad(t.year, n),
      'M' || 'L' => n > 3
          ? _months[t.month - 1]
          : n == 3
              ? _months[t.month - 1].substring(0, 3)
              : pad(t.month, n),
      'd' => pad(t.day, n),
      'E' => n > 3
          ? _days[t.weekday - 1]
          : _days[t.weekday - 1].substring(0, 3),
      'u' => '${t.weekday}',
      'H' => pad(t.hour, n),
      'h' => pad((t.hour + 11) % 12 + 1, n),
      'm' => pad(t.minute, n),
      's' => pad(t.second, n),
      'S' => pad(t.millisecond, 3),
      'a' => t.hour < 12 ? 'AM' : 'PM',
      'D' => pad(
          DateTime.utc(t.year, t.month, t.day)
                  .difference(DateTime.utc(t.year))
                  .inDays +
              1,
          n),
      'z' => t.timeZoneName,
      _ => m[0]!,
    };
  });
}
