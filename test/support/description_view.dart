import 'package:puml_canvas/puml_canvas.dart';

/// Shorthands for looking at a parsed [DescriptionDiagram] in tests.
extension DescriptionView on DescriptionDiagram {
  bool _isNote(String id) =>
      allElements.any((e) => e.id == id && e.kind == ElementKind.note);

  /// Everything but notes and containers, in order of declaration.
  List<DescriptionElement> get nodes => [
        for (final e in allElements)
          if (!e.container && e.kind != ElementKind.note) e
      ];

  /// Top level containers.
  List<DescriptionElement> get containers => [
        for (final e in elements)
          if (e.container) e
      ];

  List<DescriptionElement> get notes => [
        for (final e in allElements)
          if (e.kind == ElementKind.note) e
      ];

  List<DescriptionLink> get relations => [
        for (final l in links)
          if (!_isNote(l.from) && !_isNote(l.to)) l
      ];

  List<DescriptionLink> get noteConnections => [
        for (final l in links)
          if (_isNote(l.from) || _isNote(l.to)) l
      ];
}

extension ElementView on DescriptionElement {
  List<String> get nodeIds => [
        for (final e in children)
          if (!e.container && e.kind != ElementKind.note) e.id
      ];

  List<DescriptionElement> get nestedContainers => [
        for (final e in children)
          if (e.container) e
      ];
}
