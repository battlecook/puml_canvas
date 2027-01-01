import '../ast/diagram.dart';
import 'activity_layout.dart';
import 'data_layout.dart';
import 'decoration_wrapper.dart';
import 'description_layout.dart';
import 'ebnf_layout.dart';
import 'gantt_layout.dart';
import 'mindmap_layout.dart';
import 'network_layout.dart';
import 'regex_layout.dart';
import 'salt_layout.dart';
import 'scene.dart';
import 'sequence_layout.dart';
import 'sprite_list_layout.dart';
import 'sprites.dart';
import 'text_measurer.dart';
import 'timing_layout.dart';
import 'wbs_layout.dart';

abstract class DiagramLayout {
  Scene layout(Diagram diagram, TextMeasurer measurer);
}

class AutoLayout implements DiagramLayout {
  const AutoLayout();

  /// The whole diagram; the pages of `newpage` stand one below the other.
  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) =>
      _finish(stackPages(_pages(diagram, measurer)), diagram);

  /// A picture of every page. Only `newpage` in sequence diagrams starts
  /// pages; see [Diagram.pageCount].
  List<Scene> layoutPages(Diagram diagram, TextMeasurer measurer) =>
      [for (final page in _pages(diagram, measurer)) _finish(page, diagram)];

  List<Scene> _pages(Diagram diagram, TextMeasurer measurer) {
    final sprites = diagram.decorations.sprites;
    if (sprites.isNotEmpty) measurer = SpriteMeasurer(measurer, sprites);
    if (diagram is SequenceDiagram) {
      return [
        for (final page
            in const SequenceLayout().layoutPages(diagram, measurer))
          withThemeMargin(page, diagram.decorations.theme, 'q')
      ];
    }
    final drawn = switch (diagram) {
      SequenceDiagram() => throw StateError('unreachable'),
      ActivityDiagram() => const ActivityLayout().layout(diagram, measurer),
      DescriptionDiagram() =>
        const DescriptionLayout().layout(diagram, measurer),
      TimingDiagram() => const TimingLayout().layout(diagram, measurer),
      MindmapDiagram() => const MindmapLayout().layout(diagram, measurer),
      WbsDiagram() => const WbsLayout().layout(diagram, measurer),
      DataDiagram() => const DataLayout().layout(diagram, measurer),
      SaltDiagram() => const SaltLayout().layout(diagram, measurer),
      GanttDiagram() => const GanttLayout().layout(diagram, measurer),
      NetworkDiagram() => const NetworkLayout().layout(diagram, measurer),
      RegexDiagram() => const RegexLayout().layout(diagram, measurer),
      EbnfDiagram() => const EbnfLayout().layout(diagram, measurer),
      SpriteListDiagram() => const SpriteListLayout().layout(diagram, measurer),
    };
    return [
      withThemeMargin(
        drawn,
        diagram.decorations.theme,
        switch (diagram) {
          ActivityDiagram() || TimingDiagram() => 'a',
          DescriptionDiagram() || NetworkDiagram() => 'd',
          MindmapDiagram() => 'm',
          WbsDiagram() => 'w',
          DataDiagram() => 'j',
          GanttDiagram() => 'g',
          EbnfDiagram() => 'e',
          RegexDiagram() => 'r',
          SaltDiagram() || SpriteListDiagram() || SequenceDiagram() => '',
        },
      )
    ];
  }

  Scene _finish(Scene scene, Diagram diagram) {
    final scale = diagram.decorations.scale;
    final handwritten = diagram.decorations.handwritten;
    if (scale == null && !handwritten) return scene;
    final factor = scale?.of(scene.size.width, scene.size.height) ?? 1;
    return Scene(
      size: scene.size * factor,
      shapes: scene.shapes,
      background: scene.background,
      scale: factor,
      handwritten: handwritten,
    );
  }
}
