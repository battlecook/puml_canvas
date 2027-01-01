import 'package:flutter/painting.dart';

const namedColors = <String, Color>{
  'red': Color(0xFFFF0000),
  'green': Color(0xFF008000),
  'blue': Color(0xFF0000FF),
  'yellow': Color(0xFFFFFF00),
  'orange': Color(0xFFFFA500),
  'purple': Color(0xFF800080),
  'pink': Color(0xFFFFC0CB),
  'brown': Color(0xFFA52A2A),
  'black': Color(0xFF000000),
  'white': Color(0xFFFFFFFF),
  'gray': Color(0xFF808080),
  'grey': Color(0xFF808080),
  'lightblue': Color(0xFFADD8E6),
  'lightgreen': Color(0xFF90EE90),
  'lightgray': Color(0xFFD3D3D3),
  'lightgrey': Color(0xFFD3D3D3),
  'lightyellow': Color(0xFFFFFFE0),
  'lightpink': Color(0xFFFFB6C1),
  'lightcyan': Color(0xFFE0FFFF),
  'lightcoral': Color(0xFFF08080),
  'lightsalmon': Color(0xFFFFA07A),
  'lightseagreen': Color(0xFF20B2AA),
  'lightskyblue': Color(0xFF87CEFA),
  'lightsteelblue': Color(0xFFB0C4DE),
  'darkblue': Color(0xFF00008B),
  'darkgreen': Color(0xFF006400),
  'darkred': Color(0xFF8B0000),
  'salmon': Color(0xFFFA8072),
  'gold': Color(0xFFFFD700),
  'silver': Color(0xFFC0C0C0),
  'cyan': Color(0xFF00FFFF),
  'magenta': Color(0xFFFF00FF),
  'olive': Color(0xFF808000),
  'navy': Color(0xFF000080),
  'teal': Color(0xFF008080),
  'maroon': Color(0xFF800000),
  'aqua': Color(0xFF00FFFF),
  'fuchsia': Color(0xFFFF00FF),
  'lime': Color(0xFF00FF00),
  'indigo': Color(0xFF4B0082),
  'violet': Color(0xFFEE82EE),
  'beige': Color(0xFFF5F5DC),
  'tan': Color(0xFFD2B48C),
  'khaki': Color(0xFFF0E68C),
  'plum': Color(0xFFDDA0DD),
  'cadetblue': Color(0xFF5F9EA0),
  'steelblue': Color(0xFF4682B4),
  'royalblue': Color(0xFF4169E1),
  'dodgerblue': Color(0xFF1E90FF),
  'skyblue': Color(0xFF87CEEB),
  'turquoise': Color(0xFF40E0D0),
  'chocolate': Color(0xFFD2691E),
  'crimson': Color(0xFFDC143C),
  'tomato': Color(0xFFFF6347),
  'coral': Color(0xFFFF7F50),
  'wheat': Color(0xFFF5DEB3),
  'orchid': Color(0xFFDA70D6),
  'aliceblue': Color(0xFFF0F8FF),
  'antiquewhite': Color(0xFFFAEBD7),
  'aquamarine': Color(0xFF7FFFD4),
  'azure': Color(0xFFF0FFFF),
  'bisque': Color(0xFFFFE4C4),
  'blanchedalmond': Color(0xFFFFEBCD),
  'blueviolet': Color(0xFF8A2BE2),
  'burlywood': Color(0xFFDEB887),
  'chartreuse': Color(0xFF7FFF00),
  'cornflowerblue': Color(0xFF6495ED),
  'cornsilk': Color(0xFFFFF8DC),
  'darkcyan': Color(0xFF008B8B),
  'darkgoldenrod': Color(0xFFB8860B),
  'darkgray': Color(0xFFA9A9A9),
  'darkgrey': Color(0xFFA9A9A9),
  'darkkhaki': Color(0xFFBDB76B),
  'darkmagenta': Color(0xFF8B008B),
  'darkolivegreen': Color(0xFF556B2F),
  'darkorange': Color(0xFFFF8C00),
  'darkorchid': Color(0xFF9932CC),
  'darksalmon': Color(0xFFE9967A),
  'darkseagreen': Color(0xFF8FBC8F),
  'darkslateblue': Color(0xFF483D8B),
  'darkslategray': Color(0xFF2F4F4F),
  'darkslategrey': Color(0xFF2F4F4F),
  'darkturquoise': Color(0xFF00CED1),
  'darkviolet': Color(0xFF9400D3),
  'deeppink': Color(0xFFFF1493),
  'deepskyblue': Color(0xFF00BFFF),
  'dimgray': Color(0xFF696969),
  'dimgrey': Color(0xFF696969),
  'firebrick': Color(0xFFB22222),
  'floralwhite': Color(0xFFFFFAF0),
  'forestgreen': Color(0xFF228B22),
  'gainsboro': Color(0xFFDCDCDC),
  'ghostwhite': Color(0xFFF8F8FF),
  'goldenrod': Color(0xFFDAA520),
  'greenyellow': Color(0xFFADFF2F),
  'honeydew': Color(0xFFF0FFF0),
  'hotpink': Color(0xFFFF69B4),
  'indianred': Color(0xFFCD5C5C),
  'ivory': Color(0xFFFFFFF0),
  'lavender': Color(0xFFE6E6FA),
  'lavenderblush': Color(0xFFFFF0F5),
  'lawngreen': Color(0xFF7CFC00),
  'lemonchiffon': Color(0xFFFFFACD),
  'lightgoldenrodyellow': Color(0xFFFAFAD2),
  'lightslategray': Color(0xFF778899),
  'lightslategrey': Color(0xFF778899),
  'limegreen': Color(0xFF32CD32),
  'linen': Color(0xFFFAF0E6),
  'mediumaquamarine': Color(0xFF66CDAA),
  'mediumblue': Color(0xFF0000CD),
  'mediumorchid': Color(0xFFBA55D3),
  'mediumpurple': Color(0xFF9370DB),
  'mediumseagreen': Color(0xFF3CB371),
  'mediumslateblue': Color(0xFF7B68EE),
  'mediumspringgreen': Color(0xFF00FA9A),
  'mediumturquoise': Color(0xFF48D1CC),
  'mediumvioletred': Color(0xFFC71585),
  'midnightblue': Color(0xFF191970),
  'mintcream': Color(0xFFF5FFFA),
  'mistyrose': Color(0xFFFFE4E1),
  'moccasin': Color(0xFFFFE4B5),
  'navajowhite': Color(0xFFFFDEAD),
  'oldlace': Color(0xFFFDF5E6),
  'olivedrab': Color(0xFF6B8E23),
  'orangered': Color(0xFFFF4500),
  'palegoldenrod': Color(0xFFEEE8AA),
  'palegreen': Color(0xFF98FB98),
  'paleturquoise': Color(0xFFAFEEEE),
  'palevioletred': Color(0xFFDB7093),
  'papayawhip': Color(0xFFFFEFD5),
  'peachpuff': Color(0xFFFFDAB9),
  'peru': Color(0xFFCD853F),
  'powderblue': Color(0xFFB0E0E6),
  'rosybrown': Color(0xFFBC8F8F),
  'saddlebrown': Color(0xFF8B4513),
  'sandybrown': Color(0xFFF4A460),
  'seagreen': Color(0xFF2E8B57),
  'seashell': Color(0xFFFFF5EE),
  'sienna': Color(0xFFA0522D),
  'slateblue': Color(0xFF6A5ACD),
  'slategray': Color(0xFF708090),
  'slategrey': Color(0xFF708090),
  'snow': Color(0xFFFFFAFA),
  'springgreen': Color(0xFF00FF7F),
  'thistle': Color(0xFFD8BFD8),
  'whitesmoke': Color(0xFFF5F5F5),
  'yellowgreen': Color(0xFF9ACD32),
};

/// Where a gradient runs to; it starts on the opposite side.
enum GradientEnd { bottom, right, bottomRight, topRight }

/// A colour that changes to [second] across the shape it fills.
///
/// It counts as its first colour wherever only one can be used.
class GradientColor extends Color {
  final Color second;
  final GradientEnd end;

  GradientColor(Color first, this.second, this.end) : super(first.toARGB32());

  Shader shader(Rect rect) {
    final (from, to) = switch (end) {
      GradientEnd.bottom => (Alignment.topCenter, Alignment.bottomCenter),
      GradientEnd.right => (Alignment.centerLeft, Alignment.centerRight),
      GradientEnd.bottomRight => (Alignment.topLeft, Alignment.bottomRight),
      GradientEnd.topRight => (Alignment.bottomLeft, Alignment.topRight),
    };
    return LinearGradient(
        begin: from,
        end: to,
        colors: [Color(toARGB32()), second]).createShader(rect);
  }

  @override
  bool operator ==(Object other) =>
      other is GradientColor &&
      super == other &&
      other.second == second &&
      other.end == end;

  @override
  int get hashCode => Object.hash(super.hashCode, second, end);
}

/// Reads a name or hexadecimal value, or two of them joined by `-`, `|`, `/`
/// or `\\`, which make a gradient.
Color? tryParseColor(String spec) {
  final joint = spec.length < 2 ? -1 : spec.indexOf(RegExp(r'[-|/\\]'), 1);
  if (joint > 0) {
    final first = _tryParseSolid(spec.substring(0, joint));
    final second = _tryParseSolid(spec.substring(joint + 1));
    if (first == null || second == null) return first;
    return GradientColor(
        first,
        second,
        switch (spec[joint]) {
          '|' => GradientEnd.right,
          '/' => GradientEnd.bottomRight,
          '\\' => GradientEnd.topRight,
          _ => GradientEnd.bottom,
        });
  }
  return _tryParseSolid(spec);
}

Color? _tryParseSolid(String spec) {
  spec = spec.trim();
  if (spec.toLowerCase() == 'transparent') return const Color(0x00000000);
  final body = spec.startsWith('#') ? spec.substring(1) : spec;
  if (_isHex(body)) {
    int? value;
    if (body.length == 3) {
      final r = body[0];
      final g = body[1];
      final b = body[2];
      value = int.tryParse('FF$r$r$g$g$b$b', radix: 16);
    } else if (body.length == 6) {
      value = int.tryParse('FF$body', radix: 16);
    } else if (body.length == 8) {
      value = int.tryParse(body, radix: 16);
    }
    if (value != null) return Color(value);
  }
  return namedColors[body.toLowerCase()];
}

bool _isHex(String s) {
  if (s.isEmpty) return false;
  for (var k = 0; k < s.length; k++) {
    final c = s.codeUnitAt(k);
    final ok = (c >= 0x30 && c <= 0x39) ||
        (c >= 0x41 && c <= 0x46) ||
        (c >= 0x61 && c <= 0x66);
    if (!ok) return false;
  }
  return true;
}
