import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

GanttDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startgantt\n$body\n@endgantt\n'))
        as GanttDiagram;

GanttTask _task(GanttDiagram d, String name) =>
    d.items.whereType<GanttTask>().firstWhere((t) => t.name == name);

GanttMilestone _milestone(GanttDiagram d, String name) =>
    d.items.whereType<GanttMilestone>().firstWhere((m) => m.name == name);

class _FixedMeasurer implements TextMeasurer {
  @override
  Size measure(String text, TextStyle style) =>
      Size(text.length * 6.0, style.fontSize ?? 12);
}

/// Expected dates below were taken from the output of PlantUML 1.2026.10.
void main() {
  group('gantt scheduling', () {
    test('closed days stretch a task over them', () {
      final d = _parse('project starts the 2018/04/09\n'
          'saturday are closed\n'
          'sunday are closed\n'
          '2018/05/01 is closed\n'
          '2018/04/17 to 2018/04/19 is closed\n'
          '[P] requires 14 days\n'
          '[T] requires 4 days\n'
          "[T] starts at [P]'s end");
      expect(_task(d, 'P').duration, const Duration(days: 24));
      expect(_task(d, 'T').start, DateTime(2018, 5, 3));
      expect(_task(d, 'T').duration, const Duration(days: 6));
    });

    test('a week counts only its working days', () {
      final d = _parse('saturday are closed\n'
          'sunday are closed\n'
          '2022-07-04 to 2022-07-15 is closed\n'
          'Project starts 2022-06-27\n'
          '[a] starts at 2022-06-27 and requires 1 week\n'
          "[b] starts 2 working days after [a]'s end and requires 3 days");
      expect(_task(d, 'a').duration, const Duration(days: 5));
      expect(_task(d, 'b').start, DateTime(2022, 7, 19));
    });

    test('pauses extend a task and are reported', () {
      final d = _parse('Project starts the 5th of december 2018\n'
          'saturday are closed\n'
          'sunday are closed\n'
          '2018/12/29 is opened\n'
          '[P] requires 17 days\n'
          '[P] pauses on 2018/12/13\n'
          '[P] pauses on 2018/12/14\n'
          '[P] pauses on monday');
      expect(_task(d, 'P').duration, const Duration(days: 30));
      expect(_task(d, 'P').pauses, contains(DateTime(2018, 12, 13)));
    });

    test('resource load and days off change the duration', () {
      final d = _parse('project starts on 2020-06-19\n'
          '[A] on {Alice} requires 10 days\n'
          '[B] on {Bob:50%} requires 2 days\n'
          '[C] on {Carl} {Dan} requires 20 days\n'
          '{Alice} is off on 2020-06-24 to 2020-06-26');
      expect(_task(d, 'A').duration, const Duration(days: 13));
      expect(_task(d, 'B').duration, const Duration(days: 4));
      expect(_task(d, 'C').duration, const Duration(days: 10));
    });

    test('before/after offsets and backwards scheduling', () {
      final d = _parse('Project starts 2020-01-01\n'
          '[P] requires 13 days\n'
          "[T] requires 9 days and starts 3 days after [P]'s end\n"
          "[W] requires 5 days and ends at [P]'s end\n"
          "[H] requires 6 days and ends at [W]'s start\n"
          "[I] starts 1 day before [T]'s start and ends at [T]'s end");
      expect(_task(d, 'T').start, DateTime(2020, 1, 17));
      expect(_task(d, 'W').start, DateTime(2020, 1, 9));
      expect(_task(d, 'H').start, DateTime(2020, 1, 3));
      expect(_task(d, 'I').start, DateTime(2020, 1, 16));
      expect(_task(d, 'I').duration, const Duration(days: 10));
    });

    test('a milestone takes the latest of its constraints', () {
      final d = _parse('Project starts 2020-01-01\n'
          '[A] requires 4 days\n'
          '[B] requires 7 days\n'
          "[M] happens at [A]'s end\n"
          "[M] happens at [B]'s end");
      expect(_milestone(d, 'M').date, DateTime(2020, 1, 7));
    });

    test('tasks sharing a name are told apart by alias', () {
      final d = _parse('[Same] as [T1] lasts 7 days and is colored in pink\n'
          '[Same] as [T2] lasts 3 days\n'
          '[T1] -> [T2]');
      expect(d.items, hasLength(2));
      expect(d.links.single.from, same(d.items[0]));
      expect(d.links.single.to, same(d.items[1]));
    });

    test('then chains several tasks on one line', () {
      final d = _parse('[A] requires 14 days then [B] requires 4 days '
          'then [C] requires 6 days');
      expect(d.links, hasLength(2));
      expect(_task(d, 'C').start.difference(_task(d, 'A').start).inDays, 18);
    });

    test('circular references are reported', () {
      expect(
        () => _parse("[A] starts at [B]'s end\n[B] starts at [A]'s end"),
        throwsA(isA<ParserException>()),
      );
    });

    test('unknown statements are still rejected', () {
      expect(() => _parse('[A] frobnicates the 12 widgets'),
          throwsA(isA<ParserException>()));
    });
  });

  group('gantt layout', () {
    List<String> texts(String body) => const GanttLayout()
        .layout(_parse(body), _FixedMeasurer())
        .shapes
        .whereType<SceneText>()
        .map((t) => t.text)
        .toList();

    test('numbers days when the project has no start date', () {
      expect(texts('[A] requires 3 days'),
          containsAll(['Day 1', 'Day 3', '3 days', '1', '2', '3']));
    });

    test('labels the calendar when it has one', () {
      expect(texts('Project starts 2021-01-01\n[A] requires 31 days'),
          containsAll(['January 2021', 'Jan 1', 'Jan 31', 'Mo', '31']));
    });

    test('localises the calendar', () {
      expect(
          texts('language ko\nProject starts 2021-01-01\n'
              '[A] requires 31 days'),
          containsAll(['시작', '1월 2021', '1월 31일', '31일', '월']));
    });

    test('numbers weeks by the ISO rule', () {
      expect(
          texts('printscale weekly zoom 4\nProject starts 2021-01-01\n'
              '[A] requires 20 days'),
          containsAll(['1', '2']));
    });
  });

  test('style sheet nests selectors and prefers the diagram scope', () {
    final sheet = StyleSheet()
      ..addBlock('ganttDiagram {\n task {\n  FontColor red\n }\n}\n'
          'task { FontColor blue }\narrow\n{\n LineColor #00FF00\n}');
    expect(sheet.color('ganttDiagram', 'task', 'fontcolor'),
        const Color(0xFFFF0000));
    expect(sheet.color('other', 'task', 'FontColor'), const Color(0xFF0000FF));
    expect(sheet.color('ganttDiagram', 'arrow', 'LineColor'),
        const Color(0xFF00FF00));
  });
}
