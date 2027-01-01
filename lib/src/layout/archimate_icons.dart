import 'dart:math' as math;
import 'dart:ui';

/// An ArchiMate symbol on a field of [size] by [size]: outlines one unit
/// wide, areas in the same colour and areas in a light yellow.
class ArchimateIcon {
  final double size;
  final Path outline;
  final Path area;
  final Path? tint;
  final (double, double)? dash;

  ArchimateIcon._(
      this.size, String outline, String area, String tint, this.dash)
      : outline = _path(outline),
        area = _path(area),
        tint = tint.isEmpty ? null : _path(tint);

  static final _cache = <String, ArchimateIcon?>{};

  /// The symbol of a sprite like `business-process` or `process`.
  static ArchimateIcon? of(String name) => _cache.putIfAbsent(name, () {
        final row = _small[name];
        if (row != null) {
          return ArchimateIcon._(15, row.$1, row.$2, row.$3, null);
        }
        var key = name.toLowerCase().replaceFirst(RegExp(r'-filled$'), '');
        key = key.replaceFirst(
            RegExp(r'^(?:application|business|implementation|motivation|other|'
                r'physical|strategy|technology)-'),
            '');
        key = key.replaceAll('-', '');
        key = _synonyms[key] ?? key;
        final shape = _shapes[key];
        if (shape == null) return null;
        return ArchimateIcon._(
            20, shape.$1, shape.$2, '', key == 'grouping' ? (1.8, 1.4) : null);
      });
}

const _synonyms = {
  'dataobject': 'object',
  'stakeholder': 'role',
  'communicationpath': 'path',
  'communicationnetwork': 'network',
};

const _target = 'O 10.2 10.2 5.7 5.7 O 10.2 10.2 3.4 3.4';

/// Outline and area of the symbols of the elements; see [_path].
const _shapes = {
  'actor': (
    'O 10.2 4.8 3.3 3.3 M 4 10.1 L 16.5 10.1 M 10.2 8 L 10.2 14.2 '
        'M 7.2 19.2 L 10.2 14.2 L 13.2 19.2',
    ''
  ),
  'artifact': (
    'M 5.1 4.3 L 12.4 4.3 L 15.5 7.3 L 15.5 16.5 L 5.1 16.5 Z '
        'M 12.4 4.3 L 12.4 7.3 L 15.5 7.3',
    ''
  ),
  'assessment': ('O 13.8 6.9 4.3 4.3 M 4.4 17.1 L 10.8 10', ''),
  'capability': (
    'R 2.1 13.2 7.1 18 R 7.1 13.2 12.1 18 R 12.1 13.2 17.2 18 '
        'R 7.1 8.2 12.1 13.2 R 12.1 8.2 17.2 13.2 R 12.1 3.1 17.2 8.2',
    ''
  ),
  'collaboration': ('O 7.3 10.3 5.6 5.6 O 12.8 10.3 5.6 5.6', ''),
  'component': (
    'R 1.1 7.2 7.2 9.4 R 1.1 11.2 7.2 13.4 M 4.1 7.2 L 4.1 5.4 L 19 5.4 '
        'L 19 16.7 L 4.1 16.7 L 4.1 13.4 M 4.1 9.4 L 4.1 11.2',
    ''
  ),
  'constraint': (
    'M 5.3 7.3 L 19.3 7.3 L 15.3 15.3 L 1.3 15.3 Z M 8.3 7.3 L 4.3 15.3',
    ''
  ),
  'contract': (
    'R 1.3 4.5 19.3 16.6 M 1.3 7.5 L 19.3 7.5 M 1.3 13.6 L 19.3 13.6',
    ''
  ),
  'courseofaction': (
    'O 13.4 7 5.7 5.7 O 13.4 7 3.4 3.4',
    'O 13.4 7 1.7 1.7 M 1 18.6 C 1 16 2 13.8 3.4 12.4 L 1.3 12.2 L 1.1 11.2 '
        'L 7.9 10.4 L 7.2 16.2 L 6 16.4 L 5.5 14.3 C 4 15.5 3.4 17 3.3 18.8 '
        'C 2.9 20 1.2 20 1 18.6 Z'
  ),
  'deliverable': (
    'M 1.3 16.3 L 1.3 4 L 19.3 4 L 19.3 16.3 C 17.3 12.9 13.5 11.1 10.5 13.8 '
        'C 8 16.5 6 19.8 1.3 16.3 Z',
    ''
  ),
  'device': ('R 2.1 3.8 18.3 13.8 M 6 14 L 3 16.8 L 18.1 16.8 L 15.2 14', ''),
  'distributionnetwork': (
    'M 6.5 6.1 L 1.5 11.1 L 6.5 16.1 M 14.3 6 L 19.3 11 L 14.3 16.1 '
        'M 3.6 9.2 L 17.3 9.2 M 3.6 13.1 L 17.3 13.1',
    ''
  ),
  'driver': (
    'O 10.2 10.2 5.4 5.4 O 10.2 10.2 6 6 M 10.2 1.2 L 10.2 19.3 '
        'M 1.2 10.2 L 19.3 10.2 M 3.9 3.9 L 16.6 16.6 M 16.6 3.9 L 3.9 16.6',
    'O 10.2 10.2 1.6 1.6'
  ),
  'equipment': (
    'G 8.3 12.5 6.9 5.4 11 O 8.3 12.5 2.1 2.1 G 15.6 5 3.7 2.5 6 '
        'O 15.6 5 0.9 0.9',
    ''
  ),
  'event': (
    'M 1.3 7.2 L 14 7.2 A 14 11.6 4.4 270 180 L 1.3 16 L 6.2 11.6 Z',
    ''
  ),
  'facility': (
    'M 2.4 2.8 L 5.8 2.8 L 5.8 12.7 L 9.8 9.4 L 9.8 12.9 L 13.8 9.4 '
        'L 13.8 12.7 L 17.8 9.4 L 17.8 18.7 L 2.4 18.7 Z',
    ''
  ),
  'function': ('M 1.2 9 L 10.2 5 L 19.2 9 L 19.2 17 L 10.2 13 L 1.2 17 Z', ''),
  'gap': ('O 10.2 11 5.7 5.7 M 1.4 9.3 L 19.2 9.3 M 1.4 13.2 L 19.2 13.2', ''),
  'goal': (_target, 'O 10.2 10.2 1.7 1.7'),
  'grouping': (
    'M 1.7 8.2 L 1.7 5.1 L 15.8 5.1 L 15.8 8.2 R 1.7 8.2 18.7 17.2',
    ''
  ),
  'interaction': (
    'M 8.8 5.4 L 8.8 16.8 A 8.8 11.1 5.7 90 180 Z '
        'M 11.6 5.4 L 11.6 16.8 A 11.6 11.1 5.7 90 -180 Z',
    ''
  ),
  'interface': ('O 12.8 9.7 5.7 5.7 M 1.2 10.1 L 7.1 10.1', ''),
  'location': (
    'M 10.3 18.1 C 10.3 13 4.9 12 4.9 8 A 10.3 8 5.4 180 180 '
        'C 15.7 12 10.3 13 10.3 18.1 Z',
    ''
  ),
  'material': (
    'M 6.7 2.7 L 14.2 2.7 L 18.6 10.1 L 14.2 17.5 L 6.7 17.5 L 2.1 10.1 Z '
        'M 8.2 5.6 L 5.3 10.4 M 12.3 5.6 L 15.3 10.4 M 7.2 14.3 L 13.4 14.3',
    ''
  ),
  'meaning': (
    'M 5.3 7.4 C 3.6 4.4 8 2.7 9.7 6 C 10.5 4.2 12.6 4.4 13.3 6.1 '
        'C 16.5 3.2 20 7.6 18 10.7 C 17.5 11.7 16.6 11.9 16 11.6 '
        'C 16.5 14 11.9 14.6 11.4 12 C 10.6 13.9 7.3 13.7 6.6 11.9 '
        'C 2.4 13.3 1 7.6 5.3 7.4 Z O 5 15 2.5 1.2 O 2.7 18.1 0.8 0.8',
    ''
  ),
  'network': (
    'M 7.6 7.7 L 16.5 7.7 L 12.5 15.3 L 3.5 15.3 Z',
    'O 7.6 7.7 1.7 1.7 O 16.5 7.7 1.7 1.7 O 3.5 15.2 1.7 1.7 '
        'O 12.5 15.2 1.7 1.7'
  ),
  'node': (
    'R 2.2 6.7 14.1 15.5 M 2.2 6.7 L 6.4 3.6 L 18.2 3.6 L 14.1 6.7 '
        'M 18.2 3.6 L 18.2 12.4 L 14.1 15.5',
    ''
  ),
  'object': ('R 1.2 4.5 19.3 16.6 M 1.2 7.5 L 19.3 7.5', ''),
  'outcome': (
    'O 7.6 12.9 5.7 5.7 O 7.6 12.9 3.4 3.4 M 7.6 12.9 L 15.4 4.8 L 15.4 1.8 '
        'M 15.4 4.8 L 18.3 4.8 M 7.7 9.3 L 7.7 12.9 L 11.2 12.9',
    'O 7.6 12.9 1.5 1.5'
  ),
  'path': (
    'M 6.2 5.2 L 1 10.3 L 6.2 15.4 M 14 5.2 L 19.2 10.3 L 14 15.4 '
        'M 4 10.3 L 8.2 10.3 M 12 10.3 L 16.2 10.3',
    ''
  ),
  'plateau': (
    '',
    'R 6.3 6.3 18.3 8.3 R 4.3 10.3 16.3 12.3 R 2.3 14.3 14.3 16.3'
  ),
  'principle': (
    'M 3.9 5 C 8 3.9 13 3.9 17 5 C 18.4 8 18.4 13 17 16.1 '
        'C 13 17.1 8 17.1 3.9 16.1 C 2.5 13 2.5 8 3.9 5 Z',
    'M 8.6 5.9 L 11.6 5.9 L 10.6 12 L 9.7 12 Z O 10.1 14.2 0.9 0.9'
  ),
  'process': (
    'M 1.1 7.3 L 14.1 7.3 L 14.1 4.1 L 19.2 10.1 L 14.1 16.1 L 14.1 13.3 '
        'L 1.1 13.3 Z',
    ''
  ),
  'product': ('R 1.2 4.5 19.3 16.7 M 1.2 7.6 L 10.1 7.6 L 10.1 4.5', ''),
  'representation': (
    'M 1.2 16.8 L 1.2 4.5 L 19.3 4.5 L 19.3 16.8 '
        'C 17.3 13.4 13.5 11.6 10.5 14.3 C 8 17 6 20.3 1.2 16.8 Z '
        'M 1.2 7.5 L 19.3 7.5',
    ''
  ),
  'requirement': ('M 5.3 7.3 L 19.3 7.3 L 15.3 15.3 L 1.3 15.3 Z', ''),
  'resource': (
    'R 1.3 5.9 16.3 15.3 M 16.3 8 L 18.4 8 L 18.4 13 L 16.3 13',
    'R 3.1 7.7 3.7 13.3 R 6 7.7 6.6 13.3 R 9 7.7 9.6 13.3'
  ),
  'role': (
    'M 15.8 6.2 L 4.8 6.2 C 0.9 6.2 0.9 14.1 4.8 14.1 L 15.8 14.1 '
        'O 15.8 10.15 2.9 3.95',
    ''
  ),
  'service': (
    'M 6.7 6.6 L 14.3 6.6 A 14.3 11 4.45 270 180 L 6.7 15.45 '
        'A 6.7 11 4.45 90 180 Z',
    ''
  ),
  'systemsoftware': ('O 8.4 12.1 5.7 5.7 A+ 10.1 9.9 5.8 206 195', ''),
  'value': ('O 10.2 10.2 8.4 5', ''),
  'valuestream': (
    'M 1 4.2 L 14.2 4.2 L 19.2 10.2 L 14.2 16.3 L 1 16.3 L 6.2 10.2 Z',
    ''
  ),
  'workpackage': (
    'A+ 8.1 10.1 5.6 45 -315 L 15.5 15.7',
    'M 15 13 L 19.4 15.8 L 15 18.6 Z'
  ),
};

const _cornerArrow = 'M 10.5 1.7 L 14.6 1.7 L 14.6 6';
const _cornerHead = 'M 10.2 1.2 L 15 1.2 L 15 6.2 Z';
const _dashes = 'M 1.5 14.5 L 4 12 M 5.5 10.5 L 8 8 M 9.5 6.5 L 12 4';

/// The smaller symbols: outline, area and tinted area.
const _small = {
  'access': (
    _cornerArrow,
    'O 2.7 13.7 0.6 0.6 O 4.7 11.7 0.6 0.6 O 6.7 9.7 0.6 0.6 '
        'O 8.7 7.7 0.6 0.6 O 10.7 5.7 0.6 0.6 O 12.7 3.7 0.6 0.6',
    ''
  ),
  'activity': ('O 8.2 7.2 4.6 4.6', '', ''),
  'aggregation': (
    'R 2.5 9.5 7 14 M 7 9.5 L 12.3 4.2 R 12.3 1.5 14.5 3.9',
    '',
    ''
  ),
  'assignment': ('M 8 8.4 L 12.6 3.8', 'O 5.7 10.7 3.3 3.3 $_cornerHead', ''),
  'association': ('M 2.5 13.5 L 14.5 1.5', '', ''),
  'association-unidirect': ('M 2.5 13.5 L 14.3 1.7 L 9.5 1.7', '', ''),
  'business-activity': ('O 8.2 7.2 4.6 4.6', '', 'O 8.2 7.2 4.6 4.6'),
  'business-meaning': (
    'M 6.6 5.5 C 6 2 2 2 1.6 5 L 1.6 8 C 1.3 11 1.3 14 5 13.6 '
        'L 7.5 13.6 L 12 14.3 C 15 14 15 11 14 9.5 C 15 7 14.6 4 12.5 2.2 '
        'C 10 0.8 7 1.5 6.6 5.5 Z',
    '',
    'M 6.6 5.5 C 6 2 2 2 1.6 5 L 1.6 8 C 1.3 11 1.3 14 5 13.6 '
        'L 7.5 13.6 L 12 14.3 C 15 14 15 11 14 9.5 C 15 7 14.6 4 12.5 2.2 '
        'C 10 0.8 7 1.5 6.6 5.5 Z'
  ),
  'business-value': ('O 8 8.2 7.3 5.4', '', 'O 8 8.2 7.3 5.4'),
  'composition': (
    'M 7 9.5 L 12.3 4.2 R 12.3 1.5 14.5 3.9',
    'R 2 9 7.4 14.4',
    ''
  ),
  'flow': (_dashes, _cornerHead, ''),
  'influence': (
    '$_dashes M 10.5 10.7 L 15 10.7 M 12.7 8.3 L 12.7 13',
    _cornerHead,
    ''
  ),
  'interface-required': ('M 0 7.7 L 6.5 7.7 A+ 12 7.7 5.3 110 140', '', ''),
  'interface-symmetric': (
    'M 0 7.7 L 6.5 7.7 M 11.7 2.5 L 11.7 12.9 A 11.7 7.7 5.2 90 180',
    '',
    ''
  ),
  'junction': (
    'R 1.5 1.5 3.8 3.9 R 1.5 11.6 3.8 14 M 3.8 3.9 L 5.6 5.7 '
        'M 3.8 11.6 L 5.6 9.8 M 10 7.7 L 13.5 7.7 R 13.5 6.6 15 8.9',
    'O 7.7 7.7 2.6 2.6',
    ''
  ),
  'junction-and': (
    'R 1.5 1.5 3.8 3.9 R 1.5 11.6 3.8 14 M 3.8 3.9 L 5.6 5.7 '
        'M 3.8 11.6 L 5.6 9.8 M 10 7.7 L 13.5 7.7 R 13.5 6.6 15 8.9',
    'R 5.2 5.2 10.2 10.2',
    ''
  ),
  'junction-or': (
    'R 1.5 1.5 3.8 3.9 R 1.5 11.6 3.8 14 M 3.8 3.9 L 5.6 5.7 '
        'M 3.8 11.6 L 5.6 9.8 M 10 7.7 L 13.5 7.7 R 13.5 6.6 15 8.9 '
        'R 5.6 5.6 9.8 9.8',
    '',
    ''
  ),
  'realisation': (
    'M 7.5 1.7 L 14.6 1.7 L 14.6 8.5 Z M 1.5 14.5 L 4 12 '
        'M 5.5 10.5 L 8 8 M 9.5 6.5 L 11 5',
    '',
    ''
  ),
  'serving': ('M 2.5 13.7 L 14.5 1.7 $_cornerArrow', '', ''),
  'specialisation': (
    'M 7.5 1.7 L 14.6 1.7 L 14.6 8.5 Z M 1.5 14.5 L 11 5',
    '',
    ''
  ),
  'specialization': (
    'M 7.5 1.7 L 14.6 1.7 L 14.6 8.5 Z M 1.5 14.5 L 11 5',
    '',
    ''
  ),
  'triggering': ('M 1.5 14.5 L 12.6 3.4', _cornerHead, ''),
  'used-by': ('M 2.5 13.7 L 14.5 1.7 $_cornerArrow', '', ''),
};

/// Reads the drawing commands `M x y`, `L x y`, `C x y x y x y` and `Z`, and
/// `R left top right bottom`, `O x y rx ry`, `G x y outer inner teeth` (a
/// gear) and `A x y radius start sweep` (an arc in degrees that goes on from
/// the last point; `A+` starts anew).
Path _path(String source) {
  final path = Path();
  final words = source.trim().split(RegExp(r'\s+'));
  var i = 0;
  double n() => double.parse(words[i++]);
  while (i < words.length) {
    switch (words[i++]) {
      case 'M':
        path.moveTo(n(), n());
      case 'L':
        path.lineTo(n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      case 'Z':
        path.close();
      case 'R':
        path.addRect(Rect.fromLTRB(n(), n(), n(), n()));
      case 'O':
        path.addOval(Rect.fromCenter(
            center: Offset(n(), n()), width: 2 * n(), height: 2 * n()));
      case 'A' || 'A+':
        final anew = words[i - 1] == 'A+';
        path.arcTo(Rect.fromCircle(center: Offset(n(), n()), radius: n()),
            n() * math.pi / 180, n() * math.pi / 180, anew);
      case 'G':
        final center = Offset(n(), n());
        final outer = n(), inner = n(), teeth = n();
        final middle = (outer + inner) / 2, height = (outer - inner) / 2;
        const steps = 120;
        path.addPolygon([
          for (var k = 0; k < steps; k++)
            center +
                Offset.fromDirection(
                    k * 2 * math.pi / steps - math.pi / 2,
                    middle +
                        height *
                            (1.8 * math.cos(k * 2 * math.pi / steps * teeth))
                                .clamp(-1.0, 1.0))
        ], true);
      default:
        break;
    }
  }
  return path;
}
