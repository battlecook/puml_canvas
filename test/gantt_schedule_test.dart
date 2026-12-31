import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

GanttDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startgantt\n$body\n@endgantt\n'))
        as GanttDiagram;

GanttDiagram _march(String body) => _parse('Project starts 2024-03-01\n$body');

GanttTask _task(GanttDiagram d, String name) =>
    d.items.whereType<GanttTask>().firstWhere((t) => t.name == name);

Scene _scene(GanttDiagram d) =>
    const GanttLayout().layout(d, const FlutterTextMeasurer());

List<String> _texts(Scene s) =>
    [for (final t in s.shapes.whereType<SceneText>()) t.text];

void main() {
  group('schedule', () {
    test('two people halve the time a task takes', () {
      final d = _march("[A] on {Al} {Bo} requires 5 days\n"
          "[B] requires 2 days\n[B] starts at [A]'s end\n"
          "[M] happens at [A]'s end");
      expect(_task(d, 'A').duration, const Duration(days: 2, hours: 12));
      expect(_task(d, 'B').start, DateTime(2024, 3, 3, 12));
      final m = d.items.whereType<GanttMilestone>().single;
      expect(m.date, DateTime(2024, 3, 2, 12));
      expect(_texts(_scene(d)),
          containsAll(['Mar 3 12:00', '2 days, 12 hours', '2 days']));
    });

    test('part-time work ends at a time of day', () {
      final d = _march('[A] on {Al:70%} requires 5 days');
      expect(_task(d, 'A').duration,
          const Duration(days: 7, hours: 3, minutes: 25, seconds: 42));
      expect(
          _texts(_scene(d)),
          containsAll([
            'Mar 8 03:25:42',
            '7 days, 3 hours, 25 minutes, 42 seconds',
          ]));
    });

    test('a day off takes only the share of that person', () {
      final d = _march('[A] on {Al} {Bo:50%} requires 10 days\n'
          '{Al} is off on 2024-03-05');
      expect(_task(d, 'A').duration, const Duration(days: 7, hours: 8));
    });

    test('hours and minutes', () {
      final d = _march('[A] requires 1 day and 12 hours\n'
          '[B] requires 90 minutes');
      expect(_task(d, 'A').duration, const Duration(hours: 36));
      expect(_task(d, 'B').duration, const Duration(minutes: 90));
    });

    test('days worked on in part are not counted for a resource', () {
      final d = _march('[A] on {Al:200%} requires 3 days\n'
          '[B] on {Al:90%} requires 2 days');
      expect(d.resources.single.load,
          {DateTime(2024, 3, 1): 290, DateTime(2024, 3, 2): 90});
    });

    test('a milestone on a closed day lasts until work has been done', () {
      final d = _march('saturday are closed\nsunday are closed\n'
          '[M] happens on 2024-03-09\n[M] -> [B]\n[B] requires 1 week');
      final m = d.items.whereType<GanttMilestone>().single;
      expect(m.duration, const Duration(days: 3));
      expect(_task(d, 'B').start, DateTime(2024, 3, 12));
    });

    test('ends before the first day without a project start', () {
      final d = _parse("[A] requires 5 days\n[B] requires 10 days\n"
          "[B] ends at [A]'s end");
      expect(_texts(_scene(d)), contains('Day -4'));
    });

    test('the first date stands in for a missing project start', () {
      final d = _parse('[A] requires 3 days\n[M] happens at 2024-05-05');
      expect(d.projectStart, DateTime(2024, 5, 5));
      expect(_scene(d).size.width, lessThan(400));
    });
  });

  group('drawing', () {
    test('a link back to an earlier start runs between the rows', () {
      final s = _scene(_march("[A] requires 10 days\n[B] requires 3 days\n"
          "[B] starts 3 days before [A]'s end"));
      final path = s.shapes
          .whereType<ScenePath>()
          .firstWhere((p) => p.strokeWidth == 1.5);
      expect(path.path.getBounds().width, greaterThan(50));
    });

    test('completion is a share of the days worked', () {
      final s = _scene(_march('sunday are closed\n'
          '[A] requires 10 days and is 40% completed'));
      final done = s.shapes
          .whereType<ScenePath>()
          .where((p) => p.fill == const Color(0xFFE2E2F0))
          .map((p) => p.path.getBounds().width);
      expect(done.fold(0.0, (a, b) => a + b), closeTo(156 * .4, .1));
    });

    test('rows outside the printed days carry no text', () {
      final s = _scene(_march("[A] requires 15 days\n[B] requires 3 days\n"
          "[B] starts at [A]'s end\n"
          'Print between 2024-03-03 and 2024-03-12'));
      expect(_texts(s), isNot(contains('Mar 16')));
    });

    test('months and units in French, Spanish and Russian', () {
      List<String> of(String language) => _texts(_scene(_march(
          'language $language\n[A] requires 1 day\n[B] requires 22 days')));
      expect(of('fr'), containsAll(['Durée', '1 mars', '22 jours', 've']));
      expect(of('es'), containsAll(['Inicio', '1 de mar', '22 días', 'vi']));
      expect(of('ru'), containsAll(['Начало', '1 март', '22 дня', 'пт']));
    });

    test('notes, legend and frame', () {
      final s = _scene(_march('mainframe Plan\nlegend\n|= a | b |\n'
          '__x__ y\nend legend\n[A] requires 5 days\n'
          'note bottom\n* item\nend note'));
      expect(_texts(s), containsAll(['Plan', 'item', '__x__ y']));
      expect(_texts(s).where((t) => t.contains('|')), isEmpty);
    });
  });
}
