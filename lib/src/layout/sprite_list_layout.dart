import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import 'archimate_icons.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
import 'sprites.dart';
import 'text_block.dart';
import 'text_measurer.dart';

const _ink = Color(0xFF000000);

/// Lays out `listsprite`.
class SpriteListLayout implements DiagramLayout {
  const SpriteListLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    final decorations = (diagram as SpriteListDiagram).decorations;
    final background =
        decorations.skin.backgroundColor ?? const Color(0xFFFFFFFF);
    final Scene scene;
    if (decorations.sprites.isNotEmpty) {
      scene = _own(decorations.sprites, measurer, background);
    } else if (decorations.title == null) {
      scene = _builtIn(measurer, background);
    } else {
      scene = Scene(
          size: const Size(20, 20), shapes: const [], background: background);
    }
    return wrapWithDecorations(scene, decorations, measurer);
  }

  /// Sprites in rows by name, with the name under each.
  Scene _own(Map<String, Sprite> sprites, TextMeasurer measurer, Color paper) {
    const style = TextStyle(fontSize: 14, color: _ink);
    final shapes = <SceneShape>[];
    var x = 10.0, y = 10.0, high = 0.0, width = 0.0, bottom = 0.0;
    for (final name in sprites.keys.toList()..sort()) {
      final sprite = sprites[name]!;
      if (x - 10 > 1024) {
        x = 10;
        y += high + 50;
        high = 0;
      }
      final file = sprite.file;
      final picture = file == null ? spriteSize(sprite) : const Size(40, 16);
      final label = measurer.measure(name, style);
      final wide = math.max(picture.width, label.width);
      if (file == null) {
        drawSprite(
            shapes, sprite, Offset(x + (wide - picture.width) / 2, y), _ink);
      } else {
        shapes.add(SceneText(
            offset: Offset(x, y), text: '<img:$file>', textStyle: style));
      }
      shapes.add(SceneText(
          offset: Offset(x + (wide - label.width) / 2, y + picture.height),
          text: name,
          textStyle: style));
      x += wide + 30;
      high = math.max(high, picture.height + label.height);
      width = math.max(width, x + 10);
      bottom = math.max(bottom, y + high + 10);
    }
    return Scene(
        size: Size(width.ceilToDouble(), bottom.ceilToDouble()),
        shapes: shapes,
        background: paper);
  }

  Scene _builtIn(TextMeasurer measurer, Color paper) {
    const style = TextStyle(fontSize: 12, color: _ink);
    final lines = [
      '<b>List Current Sprites',
      ' ',
      '<u>archimate</u> :',
      ' ',
      for (final name in _names.trim().split(RegExp(r'\s+')))
        if (ArchimateIcon.of(name.replaceAll('*', '')) != null)
          '<\$archimate/${name.replaceAll('*', '')}> '
              '${name.replaceAll('*', '')} '
              '(${name.endsWith('*') ? 'png' : 'svg'})',
    ];
    final shapes = <SceneShape>[];
    final rows = (lines.length / 4).ceil();
    var x = 5.0, height = 0.0;
    for (var i = 0; i < lines.length; i += rows) {
      final block = TextBlock([
        for (final line in lines.skip(i).take(rows)) (line, style),
      ], measurer, strict: true);
      block.paint(shapes, Offset(x, 5));
      x += block.size.width + 10;
      height = math.max(height, block.size.height);
    }
    return Scene(
        size: Size((x - 5).ceilToDouble(), (height + 10).ceilToDouble()),
        shapes: shapes,
        background: paper);
  }
}

/// Names of the built-in sprites, `*` marks the small ones.
const _names =
    'access* activity* actor aggregation* application-collaboration '
    'application-component application-data-object application-dataobject '
    'application-event application-function application-interaction '
    'application-interface application-process application-service '
    'assessment-filled assessment assignment* association-unidirect* '
    'association* business-activity* business-actor business-collaboration '
    'business-contract business-event business-function '
    'business-interaction business-interface business-location '
    'business-meaning* business-object business-process business-product '
    'business-representation business-role business-service business-value* '
    'collaboration communication-path component composition* '
    'constraint-filled constraint contract deliverable-filled deliverable '
    'device driver-filled driver equipment event facility flow* function '
    'gap-filled gap goal-filled goal implementation-deliverable '
    'implementation-event implementation-gap implementation-plateau '
    'implementation-workpackage influence* interaction interface-required* '
    'interface-symmetric* interface junction-and* junction-or* junction* '
    'location material meaning motivation-assessment motivation-constraint '
    'motivation-driver motivation-goal motivation-meaning '
    'motivation-outcome motivation-principle motivation-requirement '
    'motivation-stakeholder motivation-value network node object '
    'other-grouping other-location physical-equipment physical-facility '
    'physical-material plateau principle-filled principle process product '
    'realisation* representation requirement-filled requirement role '
    'service serving* specialisation* specialization* stakeholder-filled '
    'stakeholder strategy-capability strategy-course-of-action '
    'strategy-courseofaction strategy-resource strategy-valuestream '
    'system-software technology-artifact technology-collaboration '
    'technology-communication-network technology-communication-path '
    'technology-communicationnetwork technology-device '
    'technology-distribution-network technology-distributionnetwork '
    'technology-equipment technology-event technology-facility '
    'technology-function technology-interaction technology-interface '
    'technology-material technology-node technology-path technology-process '
    'technology-service technology-system-software '
    'technology-systemsoftware triggering* used-by* value '
    'workpackage-filled workpackage ';
