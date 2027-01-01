import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/src/layout/graph/router.dart';

void main() {
  Band band(double top, double bottom, double left, double right) =>
      (top: top, bottom: bottom, left: left, right: right);

  test('the way is straight where nothing is in between', () {
    final bands = [band(0, 50, -100, 100), band(50, 100, -100, 100)];
    final path = shortestPath(Offset.zero, const Offset(20, 100), bands);
    expect(path, const [Offset.zero, Offset(20, 100)]);
    expect(smoothPath(path, bands), hasLength(4));
  });

  test('the way turns at the corners of what is in between', () {
    final bands = [
      band(0, 40, -100, 100),
      band(40, 60, 30, 100),
      band(60, 100, -100, 100),
    ];
    final path = shortestPath(Offset.zero, const Offset(0, 100), bands);
    expect(path, const [
      Offset.zero,
      Offset(30, 40),
      Offset(30, 60),
      Offset(0, 100),
    ]);
    final curve = smoothPath(path, bands);
    expect(curve.length % 3, 1);
    expect(curve.first, Offset.zero);
    expect(curve.last, const Offset(0, 100));
    for (var i = 0; i + 3 < curve.length; i += 3) {
      for (var k = 0; k <= 20; k++) {
        final p = curvePoint(curve, i, k / 20);
        if (p.dy > 41 && p.dy < 59) expect(p.dx, greaterThan(29));
      }
    }
  });

  test('a way between two obstacles passes both', () {
    final bands = [
      band(0, 20, -200, 200),
      band(20, 40, 50, 200),
      band(40, 60, -200, 200),
      band(60, 80, -200, -50),
      band(80, 100, -200, 200),
    ];
    final path = shortestPath(Offset.zero, const Offset(0, 100), bands);
    expect(path, containsAllInOrder(const [Offset(50, 40), Offset(-50, 60)]));
  });
}
