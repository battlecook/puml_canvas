import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puml_canvas/puml_canvas.dart';

SequenceDiagram _parse(String body) =>
    Parser().parse(Lexer().tokenize('@startuml\n$body\n@enduml\n'))
        as SequenceDiagram;

Scene _layout(String body) =>
    const AutoLayout().layout(_parse(body), const FlutterTextMeasurer());

/// Middle of the head box of [alias].
double _x(Scene scene, String alias) => scene.shapes
    .whereType<SceneBox>()
    .firstWhere((b) => b.label == alias)
    .rect
    .center
    .dx;

SceneBox _filled(Scene scene, Color color) =>
    scene.shapes.whereType<SceneBox>().firstWhere((b) => b.fill == color);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('participants stand in the order the source mentions them', () {
    final d = _parse('A -> B\nbox q\nparticipant C\nend box\n'
        'create D\nB -> D\nparticipant E');
    expect([for (final p in d.participantsInOrder()) p.alias],
        ['A', 'B', 'C', 'D', 'E']);
  });

  test('`order` counts as zero where it is missing', () {
    final d = _parse('participant A order 30\nparticipant B\n'
        'participant C order 10\nparticipant D');
    expect([for (final p in d.participantsInOrder()) p.alias],
        ['B', 'D', 'C', 'A']);
  });

  test('a partition with lower case messages stays a sequence', () {
    final d = _parse('alice -> bob : x\npartition p\nalice -> bob\nend');
    expect((d.events.last as Group).isPartition, isTrue);
  });

  test('class arrows are not taken for messages', () {
    final types = Lexer()
        .tokenize('@startuml\nA <|-- B\nA -> C\n@enduml\n')
        .map((t) => t.type);
    expect(types, contains(TokenType.classBody));
  });

  test('levels of autonumber keep their separators', () {
    final d = _parse('autonumber 1.5;2\nA -> B : q\nautonumber inc A\n'
        'A -> B : r');
    final labels = d.events.whereType<Message>().map((m) => m.label);
    expect(labels, ['1.5;2 q', '2.1;1 r']);
  });

  test('`x<-` crosses the end it stands at', () {
    final m = _parse('A x<- B').events.single as Message;
    expect(m.direction, MessageDirection.backward);
    expect(m.head, ArrowHead.cross);
    expect(m.tailDecoration, isNull);
  });

  test('the text of a delay may stand on its own line', () {
    final d = _parse('A -> B\n...\n5 minutes\n...\nA -> B');
    final delay = d.events.whereType<Separator>().single;
    expect(delay.label, '5 minutes');
  });

  test('participants beside a frame stand clear of it', () {
    final scene = _layout('participant A\nparticipant B\nparticipant C\n'
        'group #pink a rather long title\nA -> B\nend\nA -> C');
    final frame = _filled(scene, const Color(0xFFFFC0CB)).rect;
    expect(_x(scene, 'C'), closeTo(frame.right + 9, 0.5));
  });

  test('a box is as wide as the notes in it', () {
    final scene = _layout('box X #pink\nparticipant A\nend box\n'
        'participant B\nnote over A : a note with a long text');
    final box = _filled(scene, const Color(0xFFFFC0CB)).rect;
    final note = scene.shapes.whereType<SceneNote>().single.rect;
    expect(box.left, lessThan(note.left));
    expect(box.right, greaterThan(note.right));
    expect(_x(scene, 'B'), greaterThan(box.right));
  });

  test('a note never covers an arrow to the border', () {
    final scene = _layout('A ->] : out\nnote right : n');
    final note = scene.shapes.whereType<SceneNote>().single.rect;
    expect(note.right, lessThan(_x(scene, 'A')));
  });

  test('a participant can be created again after its end', () {
    final scene = _layout('A -> B\ncreate C\nB -> C : new\n'
        'C -> B !! : ok\nB -> C ** : again');
    final boxes =
        scene.shapes.whereType<SceneBox>().where((b) => b.label == 'C');
    expect(boxes.length, greaterThanOrEqualTo(2));
  });

  test('every page repeats the participants', () {
    final scene = _layout('A -> B : 1\nnewpage\nA -> B : 2');
    final heads =
        scene.shapes.whereType<SceneBox>().where((b) => b.label == 'A');
    expect(heads, hasLength(4));
  });
}
