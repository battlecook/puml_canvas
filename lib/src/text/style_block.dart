import 'package:flutter/painting.dart';

import 'colors.dart' as text_colors;

/// Declarations collected from PlantUML `<style>` blocks.
///
/// Selectors nest (`ganttDiagram { task { FontColor red } }`); every
/// declaration is stored under its lower-cased, dot-joined selector path.
class StyleSheet {
  final Map<String, String> _declarations = {};

  bool get isEmpty => _declarations.isEmpty;

  /// Adds the declarations of one `<style>` body (without the tags).
  /// Later declarations win over earlier ones.
  void addBlock(String body) {
    final path = <String>[];
    final buffer = StringBuffer();

    void flushDeclaration() {
      final text = buffer.toString().trim();
      buffer.clear();
      final m = RegExp(r'^([\w-]+)\s*:?\s+(.+?);?$').firstMatch(text);
      if (m == null) return;
      // `a, b { ... }` declares for both.
      var keys = [''];
      for (final step in path) {
        keys = [
          for (final key in keys)
            for (final name in step.split(',')) '$key${name.trim()}.'
        ];
      }
      for (final key in keys) {
        _declarations['$key${m.group(1)!.toLowerCase()}'] = m.group(2)!.trim();
      }
    }

    for (final char in body.split('')) {
      switch (char) {
        case '{':
          path.add(buffer.toString().trim().toLowerCase());
          buffer.clear();
        case '}':
          flushDeclaration();
          if (path.isNotEmpty) path.removeLast();
        case '\n':
          // A selector may sit on its own line before the brace.
          if (buffer.toString().trim().contains(RegExp(r'\s'))) {
            flushDeclaration();
          }
        default:
          buffer.write(char);
      }
    }
  }

  /// Looks [property] up on [selector], preferring the declaration nested in
  /// [diagram] (`ganttDiagram.task`) over a top-level one (`task`). An empty
  /// selector reads the declarations made directly on the diagram.
  String? value(String diagram, String selector, String property) {
    if (selector.isEmpty) {
      return _declarations[
          '${diagram.toLowerCase()}.${property.toLowerCase()}'];
    }
    final tail = '${selector.toLowerCase()}.${property.toLowerCase()}';
    return _declarations['${diagram.toLowerCase()}.$tail'] ??
        _declarations[tail];
  }

  Color? color(String diagram, String selector, String property) {
    final raw = value(diagram, selector, property);
    if (raw == null) return null;
    if (raw.toLowerCase() == 'transparent') return const Color(0x00000000);
    return text_colors.tryParseColor(raw);
  }

  double? number(String diagram, String selector, String property) =>
      double.tryParse(value(diagram, selector, property) ?? '');

  /// Applies the font declarations of [selector] on top of [base].
  TextStyle textStyle(String diagram, String selector, TextStyle base) {
    final fontStyle =
        value(diagram, selector, 'FontStyle')?.toLowerCase() ?? '';
    return base.copyWith(
      color: color(diagram, selector, 'FontColor'),
      fontSize: number(diagram, selector, 'FontSize'),
      fontFamily: value(diagram, selector, 'FontName'),
      fontWeight: fontStyle.contains('bold') ? FontWeight.bold : null,
      fontStyle: fontStyle.contains('italic') ? FontStyle.italic : null,
    );
  }
}
