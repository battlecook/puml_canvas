import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

TimingDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startuml\n$body\n@enduml\n'))
        as TimingDiagram;

List<String> _texts(String body) => [
      for (final s in const TimingLayout()
          .layout(_parse(body), const FlutterTextMeasurer())
          .shapes)
        if (s is SceneText) s.text
    ];

void main() {
  test('reads anchors, relative times and participants', () {
    final d = _parse('clock "C" as C with period 50 pulse 15 offset 10\n'
        'concise "B" as B\n@10 as :start\nB is a\n@:start+5\nB is b\n'
        '@C*2\nB is c\n@B\n+7 is d #red;line:blue : note');
    expect(d.lanes.first.clockPulse, 15);
    expect(d.lanes.last.changes.map((c) => c.time), [10, 15, 110, 117]);
    expect(d.lanes.last.changes.last.comment, 'note');
    expect(d.lanes.last.changes.last.color, const Color(0xFFFF0000));
  });

  test('reads messages, constraints, highlights and notes', () {
    final d = _parse('robust "A" as A\nconcise "B" as B\n@0\nA is x\nB is y\n'
        'A -> B@+10 : go\nA@0 <-> @20 : wait\n'
        'highlight 5 to 10 #Gold;line:red : cap\nnote top of B : hi');
    expect(d.messages.single.toTime, 10);
    expect(d.constraints.single.to, 20);
    expect(d.highlights.single.label, 'cap');
    expect(d.notes.single.above, isTrue);
  });

  test('labels dates and times of day', () {
    expect(_texts('concise "B" as B\n@2024/01/30\nB is a\n@2024/02/01\nB is b'),
        containsAll(['01/30', '02/01']));
    expect(_texts('concise "B" as B\n@1:15:00\nB is a'), contains('1:15:00'));
  });

  test('the axis can be hidden', () {
    expect(_texts('concise "B" as B\nhide time-axis\n@7\nB is a'),
        isNot(contains('7')));
  });

  test('rejects unknown statements and participants', () {
    expect(() => _parse('robust "A" as A\nfoo bar'),
        throwsA(isA<ParserException>()));
    expect(() => _parse('robust "A" as A\n@0\nZ is x'),
        throwsA(isA<ParserException>()));
  });
}
