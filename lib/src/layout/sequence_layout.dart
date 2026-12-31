import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../ast/diagram.dart';
import 'decoration_wrapper.dart';
import 'layout.dart';
import 'scene.dart';
import 'text_measurer.dart';

class SequenceLayout implements DiagramLayout {
  static const _padding = 10.0;
  static const _actorBoxPaddingX = 7.0;
  static const _actorBoxPaddingY = 7.0;
  static const _actorIconWidth = 28.0;
  static const _actorGap = 10.0;
  // Vertical rhythm: every event starts at the cursor and leaves the cursor
  // where the next one starts.
  static const _firstEventGap = 13.0;
  static const _lastEventGap = 6.0;
  static const _messageTextGap = 2.0; // label to arrow
  static const _messageGapAfter = 12.0; // arrow to next event
  // Room an arrow needs besides its label.
  static const _messageLabelMargin = 24.0;
  // PlantUML "transmission duration" annotation (`->(N)` / `(N)<-`): each
  // unit of N translates to this many vertical pixels between the message's
  // tail Y and its head Y. The exact ratio doesn't have to match PlantUML's
  // server output — small constant keeps the diagonal visible without
  // ballooning the diagram height.
  static const _durationPixelsPerUnit = 0.5;
  static const _selfMessageWidth = 42.0;
  static const _selfMessageHeight = 13.0;
  // Horizontal stub length for "found" / "lost" short-form messages
  // (`?->` / `->?`). The arrow extends this distance from the participant
  // lifeline to a notional anonymous endpoint.
  static const _externalShortOffset = 30.0;
  static const _notePaddingX = 6.0;
  static const _notePaddingY = 5.0;
  static const _noteHorizontalGap = 5.0;
  static const _noteVerticalGap = 10.0;
  static const _activationBarWidth = 10.0;
  static const _activationNestingOffset = 5.0;
  static const _groupHorizontalPadding = 16.0;
  static const _groupNestingPadding = 19.0;
  static const _groupTabPaddingX = 15.0;
  static const _groupTabNotch = 10.0;
  static const _groupContentGap = 14.0;
  static const _groupGapAfter = 18.0;
  static const _ink = Color(0xFF181818);
  static const _participantStyle =
      TextStyle(color: Color(0xFF000000), fontSize: 14);
  static const _labelStyle = TextStyle(color: Color(0xFF000000), fontSize: 13);
  static const _noteStyle = TextStyle(color: Color(0xFF000000), fontSize: 13);
  static const _groupKindStyle = TextStyle(
      color: Color(0xFF000000), fontSize: 13, fontWeight: FontWeight.bold);
  static const _groupBranchStyle = TextStyle(
      color: Color(0xFF000000), fontSize: 11, fontWeight: FontWeight.bold);
  static const _frameBorder = Color(0xFF000000);
  static const _frameTabFill = Color(0xFFEEEEEE);
  static const _refTabPaddingX = 13.0;
  static const _refTabWidthExtra = 44.0;
  static const _refGapAfter = 9.0;
  static const _refBodyStyle =
      TextStyle(color: Color(0xFF000000), fontSize: 12);
  static const _separatorTitlePaddingX = 6.0;
  static const _separatorTitlePaddingY = 4.0;
  static const _separatorTitleTopGap = 6.0;
  static const _separatorTitleBottomGap = 14.0;
  static const _separatorDashHeight = 12.0;
  static const _separatorDelayDefault = 28.0;
  static const _separatorTitleStyle = TextStyle(
      color: Color(0xFF000000), fontSize: 13, fontWeight: FontWeight.bold);
  static const _delayStyle = TextStyle(color: Color(0xFF000000), fontSize: 11);
  static const _separatorStroke = Color(0xFF000000);
  static const _newPageStrokeWidth = 2.5;
  static const _newPageTopPadding = 10.0;
  static const _newPageBottomPadding = 10.0;
  static const _newPageTitleGap = 4.0;
  static const _newPageTitleStyle =
      TextStyle(color: Color(0xFF000000), fontSize: 11, fontWeight: FontWeight.w600);
  static const _participantBoxPaddingX = 4.0;
  static const _participantBoxLabelGap = 4.0;
  static const _participantBoxPaddingBottom = 6.0;
  static const _participantBoxDefaultFill = Color(0x33C0C0C0);
  static const _participantBoxDefaultStroke = Color(0xFF808080);
  static const _participantBoxLabelStyle =
      TextStyle(color: Color(0xFF000000), fontSize: 11, fontWeight: FontWeight.w600);
  static const _richLabelNormalStyle =
      TextStyle(color: Color(0xFF000000), fontSize: 12);
  static const _richLabelTitleStyle = TextStyle(
      color: Color(0xFF000000), fontSize: 13, fontWeight: FontWeight.w700);
  static const _richLabelCodeStyle = TextStyle(
      color: Color(0xFF000000), fontSize: 11, fontFamily: 'monospace');
  static const _richLabelLineGap = 2.0;
  static const _richLabelSectionGap = 4.0;
  static const _actorIconHeight = 60.0;
  static const _smallIconHeight = 22.0;
  static const _databaseCapHeight = 6.0;
  static const _collectionsOffset = 6.0;
  static const _queueCapWidth = 8.0;
  // `mainframe <label>` directive — outer UML frame with a folded-corner
  // label tab in the top-left. The tab is a small rectangle whose bottom-
  // right corner is clipped diagonally so it reads as a folded-paper notch.
  static const _mainframeOuterPadding = 12.0;
  static const _mainframeTabPaddingX = 8.0;
  static const _mainframeTabPaddingY = 4.0;
  static const _mainframeTabFoldSize = 8.0;
  static const _mainframeTabGap = 6.0;
  static const _mainframeStroke = Color(0xFF000000);
  static const _mainframeTabStyle =
      TextStyle(color: Color(0xFF000000), fontSize: 12);

  const SequenceLayout();

  @override
  Scene layout(Diagram diagram, TextMeasurer measurer) {
    if (diagram is! SequenceDiagram) {
      throw ArgumentError('SequenceLayout expects SequenceDiagram');
    }

    final allParticipants = diagram.participantsInOrder();
    // `hide unlinked`: drop participants that no Message references as
    // source or target. Activate/Note/RefBox references do NOT count. Empty
    // boxes (whose every member was filtered out) are also dropped so we
    // don't render a phantom rectangle.
    final List<Participant> participants;
    final List<ParticipantBox> boxes;
    if (diagram.hideUnlinked) {
      final visible = diagram.linkedAliases();
      participants = [
        for (final p in allParticipants)
          if (visible.contains(p.alias)) p,
      ];
      boxes = _filterBoxes(diagram.boxes, visible);
    } else {
      participants = allParticipants;
      boxes = diagram.boxes;
    }
    if (participants.isEmpty) {
      final emptyInner = Scene(
        size: Size.zero,
        shapes: const [],
        background: diagram.decorations.skin.backgroundColor,
      );
      return wrapWithDecorations(emptyInner, diagram.decorations, measurer);
    }

    final skin = diagram.decorations.skin;
    final labelStyle = skin.defaultFontSize == null
        ? _labelStyle
        : _labelStyle.copyWith(fontSize: skin.defaultFontSize);
    final participantStyle = skin.defaultFontSize == null
        ? _participantStyle
        : _participantStyle.copyWith(fontSize: skin.defaultFontSize);
    final noteStyle = skin.defaultFontSize == null
        ? _noteStyle
        : _noteStyle.copyWith(fontSize: skin.defaultFontSize);
    final defaultArrowColor =
        skin.sequenceArrowColor ?? _ink;
    final lifelineStroke =
        skin.sequenceLifeLineBackgroundColor ?? _ink;
    final actorFill =
        skin.participantBackgroundColor ?? const Color(0xFFE2E2F0);
    final actorStroke =
        skin.participantBorderColor ?? _ink;
    final noteFill = skin.noteBackgroundColor ?? const Color(0xFFFEFFDD);
    final noteStroke = skin.noteBorderColor ?? _ink;

    final actorWidths = <String, double>{};
    final actorHeights = <String, double>{};
    final richSectionSizes = <String, List<Size>>{};
    var actorBoxHeight = 0.0;
    for (final p in participants) {
      final Size size;
      if (p.labelSections != null &&
          p.kind == ParticipantKind.participant) {
        final sizes = _richSectionSizes(p.labelSections!, measurer);
        richSectionSizes[p.alias] = sizes;
        size = _richLabelTotalSize(sizes);
      } else {
        size = measurer.measure(_participantText(p), participantStyle);
      }
      final (w, h) = _symbolSize(p.kind, size);
      actorWidths[p.alias] = w;
      actorHeights[p.alias] = h;
      if (h > actorBoxHeight) actorBoxHeight = h;
    }

    final (actorCenters, fromEdge, toEdge) =
        _placeColumns(participants, actorWidths, diagram.events, measurer, labelStyle);
    final last = participants.last.alias;
    var totalWidth = actorCenters[last]! + actorWidths[last]! / 2 + _padding;

    // Use min/max of actual assigned centers (not declaration order) so groups
    // span the rendered leftmost..rightmost lifeline regardless of ordering.
    final double diagramLeftX;
    final double diagramRightX;
    if (actorCenters.isEmpty) {
      diagramLeftX = _padding;
      diagramRightX = totalWidth - _padding;
    } else {
      var minCx = double.infinity;
      var maxCx = double.negativeInfinity;
      for (final p in participants) {
        final cx = actorCenters[p.alias];
        if (cx == null) continue;
        if (cx < minCx) minCx = cx;
        if (cx > maxCx) maxCx = cx;
      }
      diagramLeftX = minCx - _groupHorizontalPadding;
      diagramRightX = maxCx + _groupHorizontalPadding;
    }

    final shapes = <SceneShape>[];
    final eventShapes = <SceneShape>[];
    final eventBackgrounds = <SceneShape>[];

    final hasBoxes = boxes.isNotEmpty;
    int maxBoxDepth(ParticipantBox b) {
      var d = 1;
      for (final c in b.children) {
        final cd = 1 + maxBoxDepth(c);
        if (cd > d) d = cd;
      }
      return d;
    }

    var boxDepth = 0;
    for (final b in boxes) {
      final d = maxBoxDepth(b);
      if (d > boxDepth) boxDepth = d;
    }
    final boxLabelReserve = hasBoxes
        ? (measurer
                    .measure('Ag', _participantBoxLabelStyle)
                    .height +
                _participantBoxLabelGap * 2) *
            boxDepth
        : 0.0;
    final topActorY = _padding + boxLabelReserve;
    final messagesStartY = topActorY + actorBoxHeight + _firstEventGap;

    final ctx = _Ctx(
      shapes: eventShapes,
      backgrounds: eventBackgrounds,
      centers: actorCenters,
      measurer: measurer,
      diagramLeftX: diagramLeftX,
      diagramRightX: diagramRightX,
      halfWidths: {
        for (final e in actorWidths.entries) e.key: e.value / 2,
      },
      fromEdge: fromEdge,
      toEdge: toEdge,
      background: skin.backgroundColor ?? const Color(0xFFFFFFFF),
      labelStyle: labelStyle,
      noteStyle: noteStyle,
      defaultArrowColor: defaultArrowColor,
      noteFill: noteFill,
      noteStroke: noteStroke,
    );

    final bottomActorY = messagesStartY +
        _emitEvents(diagram.events, messagesStartY, ctx) +
        _lastEventGap;

    for (final entry in ctx.activationStacks.entries) {
      final cx = actorCenters[entry.key];
      if (cx == null) continue;
      while (entry.value.isNotEmpty) {
        final tuple = entry.value.removeLast();
        final endY = ctx.destroyY[entry.key] ?? bottomActorY;
        _emitActivationBar(
            ctx.bars, cx, tuple.$1, endY, entry.value.length,
            color: tuple.$2);
      }
    }

    final labelLineHeight =
        measurer.measure('Ag', _participantBoxLabelStyle).height;
    void emitBox(ParticipantBox box, int depth) {
      final memberAliases = box.allParticipants().map((p) => p.alias).toList();
      if (memberAliases.isEmpty) {
        for (final child in box.children) {
          emitBox(child, depth);
        }
        return;
      }
      var minLeft = double.infinity;
      var maxRight = double.negativeInfinity;
      for (final alias in memberAliases) {
        final cx = actorCenters[alias];
        final w = actorWidths[alias];
        if (cx == null || w == null) continue;
        final left = cx - w / 2;
        final right = cx + w / 2;
        if (left < minLeft) minLeft = left;
        if (right > maxRight) maxRight = right;
      }
      if (minLeft == double.infinity) {
        for (final child in box.children) {
          emitBox(child, depth);
        }
        return;
      }
      // Each level shrinks the rectangle inward so nested boxes nest visually
      // and each parent's label has room above the child's edge.
      final inset = depth *
          (_participantBoxPaddingX / 2);
      final labelInsetTop = depth *
          (labelLineHeight + _participantBoxLabelGap);
      final boxLeft = minLeft - _participantBoxPaddingX + inset;
      final boxRight = maxRight + _participantBoxPaddingX - inset;
      final boxTop = _padding + labelInsetTop;
      final boxBottom =
          (diagram.hideFootbox ? bottomActorY : bottomActorY + actorBoxHeight) +
              _participantBoxPaddingBottom -
              inset;
      final fill = box.color ?? _participantBoxDefaultFill;
      final stroke = box.color ?? _participantBoxDefaultStroke;
      shapes.add(SceneBox(
        rect: Rect.fromLTRB(boxLeft, boxTop, boxRight, boxBottom),
        fill: fill,
        stroke: stroke,
        textStyle: _participantBoxLabelStyle,
      ));
      shapes.add(SceneText(
        offset: Offset(
          boxLeft + _participantBoxPaddingX,
          boxTop + _participantBoxLabelGap,
        ),
        text: box.label,
        textStyle: _participantBoxLabelStyle,
      ));
      for (final child in box.children) {
        emitBox(child, depth + 1);
      }
    }

    for (final box in boxes) {
      emitBox(box, 0);
    }

    // Coloured `alt`/`else` branch fills must sit behind lifelines and
    // message arrows but above the participant frames, so insert them after
    // the participant boxes and before the participants/lifelines.
    shapes.addAll(eventBackgrounds);

    final actorStyle = diagram.actorStyle;
    final hideFootbox = diagram.hideFootbox;
    for (final p in participants) {
      final w = actorWidths[p.alias]!;
      final h = actorHeights[p.alias]!;
      final cx = actorCenters[p.alias]!;
      final createY = ctx.createY[p.alias];
      final destroyY = ctx.destroyY[p.alias];
      final topY = createY != null
          ? createY - h / 2
          : topActorY + actorBoxHeight - h;
      final topRect = Rect.fromLTWH(cx - w / 2, topY, w, h);
      final pFill = p.color ?? actorFill;
      // Render the foot row only when neither destroyed nor suppressed via
      // `hide footbox`. The lifeline still terminates at [bottomActorY] so
      // the diagram extent is unchanged.
      final emitFoot = destroyY == null && !hideFootbox;
      if (p.kind == ParticipantKind.participant) {
        final sectionSizes = richSectionSizes[p.alias];
        if (sectionSizes != null && p.labelSections != null) {
          _emitRichParticipant(shapes, topRect, p.labelSections!,
              sectionSizes, pFill, actorStroke, participantStyle, measurer);
          if (emitFoot) {
            _emitRichParticipant(
                shapes,
                Rect.fromLTWH(cx - w / 2, bottomActorY, w, h),
                p.labelSections!,
                sectionSizes,
                pFill,
                actorStroke,
                participantStyle,
                measurer);
          }
        } else {
          shapes.add(SceneBox(
            rect: topRect,
            label: _participantText(p),
            textStyle: participantStyle,
            fill: pFill,
            stroke: actorStroke,
            strokeWidth: 0.5,
            cornerRadius: 2.5,
          ));
          if (emitFoot) {
            shapes.add(SceneBox(
              rect: Rect.fromLTWH(cx - w / 2, bottomActorY, w, h),
              label: _participantText(p),
              textStyle: participantStyle,
              fill: pFill,
              stroke: actorStroke,
              strokeWidth: 0.5,
              cornerRadius: 2.5,
            ));
          }
        }
      } else {
        shapes.add(SceneSymbol(
          rect: topRect,
          label: _participantText(p),
          labelStyle: participantStyle,
          kind: p.kind,
          fill: pFill,
          stroke: actorStroke,
          strokeWidth: 0.5,
          style: actorStyle,
        ));
        if (emitFoot) {
          shapes.add(SceneSymbol(
            rect: Rect.fromLTWH(cx - w / 2, bottomActorY, w, h),
            label: _participantText(p),
            labelStyle: participantStyle,
            kind: p.kind,
            fill: pFill,
            stroke: actorStroke,
            strokeWidth: 0.5,
            style: actorStyle,
          ));
        }
      }
      final lifelineStart = topY + h;
      final lifelineEnd = destroyY ?? bottomActorY;
      if (lifelineEnd > lifelineStart) {
        shapes.add(SceneLine(
          from: Offset(cx, lifelineStart),
          to: Offset(cx, lifelineEnd),
          dashed: true,
          head: null,
          strokeWidth: 0.5,
          dash: (5, 5),
          stroke: lifelineStroke,
        ));
      }
      if (destroyY != null) {
        _emitDestroyMark(shapes, cx, destroyY);
      }
    }

    // Inner bars overlap the ones they are nested in.
    ctx.bars.sort((a, b) => a.$1.compareTo(b.$1));
    shapes.addAll(ctx.bars.map((b) => b.$2));
    shapes.addAll(eventShapes);

    // Shift everything right when notes / labels extend past the left margin
    // so left-of notes don't get clipped off-canvas.
    final leftShift = ctx.leftmost < _padding ? _padding - ctx.leftmost : 0.0;
    if (leftShift > 0) {
      for (var i = 0; i < shapes.length; i++) {
        shapes[i] = translateShape(shapes[i], leftShift, 0);
      }
    }

    totalWidth = math.max(totalWidth, ctx.rightmost + _padding) + leftShift;
    final diagramBottomY = bottomActorY + actorBoxHeight;
    var totalHeight = diagramBottomY +
        _padding +
        (hasBoxes ? _participantBoxPaddingBottom : 0);

    final mainframeLabel = diagram.mainframeLabel;
    if (mainframeLabel != null) {
      // Measure the label as rich text (inline markup like `**bold**`).
      final labelSize = measurer.measure(
        mainframeLabel.isEmpty ? 'A' : mainframeLabel,
        _mainframeTabStyle,
      );
      final hasLabel = mainframeLabel.isNotEmpty;
      final tabHeight = (hasLabel ? labelSize.height : 0.0) +
          _mainframeTabPaddingY * 2;
      final tabWidth = (hasLabel ? labelSize.width : 0.0) +
          _mainframeTabPaddingX * 2;
      final dx = _mainframeOuterPadding;
      final dy = _mainframeOuterPadding + tabHeight + _mainframeTabGap;
      for (var i = 0; i < shapes.length; i++) {
        shapes[i] = translateShape(shapes[i], dx, dy);
      }
      totalWidth = math.max(totalWidth + dx + _mainframeOuterPadding,
          tabWidth + _mainframeOuterPadding * 2);
      totalHeight += dy + _mainframeOuterPadding;

      final frameRect = Rect.fromLTWH(
        _mainframeOuterPadding / 2,
        _mainframeOuterPadding / 2,
        totalWidth - _mainframeOuterPadding,
        totalHeight - _mainframeOuterPadding,
      );
      final framed = <SceneShape>[
        SceneBox(
          rect: frameRect,
          fill: const Color(0x00000000),
          stroke: _mainframeStroke,
          textStyle: _mainframeTabStyle,
        ),
        ...shapes,
        // Tab rectangle (top-left, just inside the outer frame).
        SceneBox(
          rect: Rect.fromLTWH(
            frameRect.left,
            frameRect.top,
            tabWidth,
            tabHeight,
          ),
          fill: skin.backgroundColor ?? const Color(0xFFFFFFFF),
          stroke: _mainframeStroke,
          textStyle: _mainframeTabStyle,
        ),
        // Diagonal fold line clipping the bottom-right corner of the tab so
        // the tab reads as a "folded paper" notch. Drawn as a stroke line on
        // top of the (already drawn) tab fill+border.
        SceneLine(
          from: Offset(
            frameRect.left + tabWidth - _mainframeTabFoldSize,
            frameRect.top + tabHeight,
          ),
          to: Offset(
            frameRect.left + tabWidth,
            frameRect.top + tabHeight - _mainframeTabFoldSize,
          ),
          head: null,
          stroke: _mainframeStroke,
        ),
      ];
      if (hasLabel) {
        framed.add(SceneText(
          offset: Offset(
            frameRect.left + _mainframeTabPaddingX,
            frameRect.top + _mainframeTabPaddingY,
          ),
          text: mainframeLabel,
          textStyle: _mainframeTabStyle,
        ));
      }
      shapes
        ..clear()
        ..addAll(framed);
    }

    final innerScene = Scene(
      size: Size(totalWidth, totalHeight),
      shapes: shapes,
      background: skin.backgroundColor,
    );
    return wrapWithDecorations(innerScene, diagram.decorations, measurer);
  }

  /// Returns a copy of [boxes] with every participant whose alias is not in
  /// [visible] dropped. A box whose `participants` list AND nested children
  /// all become empty is omitted entirely so we don't render an empty
  /// rectangle when `hide unlinked` filters out every box member.
  List<ParticipantBox> _filterBoxes(
    List<ParticipantBox> boxes,
    Set<String> visible,
  ) {
    final out = <ParticipantBox>[];
    for (final b in boxes) {
      final filteredParticipants = [
        for (final p in b.participants)
          if (visible.contains(p.alias)) p,
      ];
      final filteredChildren = _filterBoxes(b.children, visible);
      if (filteredParticipants.isEmpty && filteredChildren.isEmpty) {
        continue;
      }
      out.add(ParticipantBox(
        label: b.label,
        color: b.color,
        participants: filteredParticipants,
        children: filteredChildren,
      ));
    }
    return out;
  }

  void _emitDestroyMark(List<SceneShape> shapes, double cx, double y) {
    const half = 9.0;
    const stroke = Color(0xFFA80036);
    shapes.add(SceneLine(
      from: Offset(cx - half, y - half),
      to: Offset(cx + half, y + half),
      dashed: false,
      head: null,
      stroke: stroke,
      strokeWidth: 2,
    ));
    shapes.add(SceneLine(
      from: Offset(cx - half, y + half),
      to: Offset(cx + half, y - half),
      dashed: false,
      head: null,
      stroke: stroke,
      strokeWidth: 1.5,
    ));
  }

  void _emitRichParticipant(
      List<SceneShape> shapes,
      Rect rect,
      List<ParticipantLabelSection> sections,
      List<Size> sectionSizes,
      Color fill,
      Color stroke,
      TextStyle fallbackStyle,
      TextMeasurer measurer) {
    shapes.add(SceneBox(
      rect: rect,
      textStyle: fallbackStyle,
      fill: fill,
      stroke: stroke,
    ));
    // Section block is centered vertically inside the rect.
    final total = _richLabelTotalSize(sectionSizes);
    var y = rect.top + (rect.height - total.height) / 2;
    for (var i = 0; i < sections.length; i++) {
      final section = sections[i];
      var lineY = y;
      for (var j = 0; j < section.lines.length; j++) {
        final line = section.lines[j];
        final style = _richLabelStyle(line.style);
        final text = line.text.isEmpty ? ' ' : line.text;
        final size = measurer.measure(text, style);
        shapes.add(SceneText(
          offset: Offset(rect.center.dx - size.width / 2, lineY),
          text: text,
          textStyle: style,
        ));
        lineY += size.height;
        if (j < section.lines.length - 1) lineY += _richLabelLineGap;
      }
      y += sectionSizes[i].height;
      if (i < sections.length - 1) {
        final dividerY = y + _richLabelSectionGap;
        shapes.add(SceneLine(
          from: Offset(rect.left, dividerY),
          to: Offset(rect.right, dividerY),
          head: null,
          stroke: stroke,
        ));
        y += _richLabelSectionGap * 2;
      }
    }
  }

  /// Header text of a participant, with its stereotype above.
  String _participantText(Participant p) {
    final stereotype = p.stereotype
        ?.replaceAll(RegExp(r'^<<|>>$'), '')
        .replaceFirst(RegExp(r'^\s*\(\s*.\s*,[^)]*\)'), '')
        .trim();
    return stereotype == null || stereotype.isEmpty
        ? p.label
        : '//«$stereotype»//\n${p.label}';
  }

  /// Spreads the participants so that every label fits between the lifelines
  /// it joins. Also returns the ends of arrows that touch the borders.
  (Map<String, double>, double, double) _placeColumns(
      List<Participant> participants,
      Map<String, double> widths,
      List<SequenceEvent> events,
      TextMeasurer measurer,
      TextStyle labelStyle) {
    final index = {
      for (final (i, p) in participants.indexed) p.alias: i,
    };
    final needs = <(int, int, double)>[];
    final leftNeeds = <(int, double)>[];
    final rightNeeds = <(int, double)>[];
    void collect(List<SequenceEvent> events) {
      for (final e in events) {
        if (e is Group) {
          for (final b in e.branches) {
            collect(b.events);
          }
        }
        if (e is! Message) continue;
        final label = e.label ?? '';
        final width = (label.isEmpty
                ? 0.0
                : _measureMultilineText(label, measurer, labelStyle).width) +
            _messageLabelMargin;
        final from = index[e.from];
        final to = index[e.to];
        if (e.fromExternal == MessageExternal.fromEdge && to != null) {
          leftNeeds.add((to, width));
        } else if (e.toExternal == MessageExternal.toEdge && from != null) {
          rightNeeds.add((from, width));
        } else if (e.fromExternal != null || e.toExternal != null) {
          continue;
        } else if (from != null && to != null) {
          if (from == to) {
            final room = math.max(width, _selfMessageWidth + 14);
            if (e.direction == MessageDirection.backward) {
              if (from > 0) needs.add((from - 1, from, room));
            } else if (from + 1 < participants.length) {
              needs.add((from, from + 1, room));
            }
          } else {
            needs.add((math.min(from, to), math.max(from, to), width));
          }
        }
      }
    }

    collect(events);
    final centers = <double>[];
    for (final (i, p) in participants.indexed) {
      final half = widths[p.alias]! / 2;
      var x = i == 0
          ? _padding + half
          : centers[i - 1] +
              widths[participants[i - 1].alias]! / 2 +
              _actorGap +
              half;
      for (final (from, to, width) in needs) {
        if (to == i) x = math.max(x, centers[from] + width);
      }
      centers.add(x);
    }
    var left = centers.first - widths[participants.first.alias]! / 2;
    for (final (i, width) in leftNeeds) {
      left = math.min(left, centers[i] - width);
    }
    var right = centers.last + widths[participants.last.alias]! / 2;
    for (final (i, width) in rightNeeds) {
      right = math.max(right, centers[i] + width);
    }
    return (
      {for (final (i, p) in participants.indexed) p.alias: centers[i]},
      left,
      right,
    );
  }

  /// Where an arrow meets [alias]'s lifeline, or the edge of its topmost
  /// activation bar when there is one. [pending] counts bars about to open.
  double _attach(String alias, _Ctx ctx,
      {required bool onRight, int pending = 0}) {
    final depth = (ctx.activationStacks[alias]?.length ?? 0) + pending;
    final cx = ctx.centers[alias]!;
    if (depth == 0) return cx;
    const half = _activationBarWidth / 2;
    final bar = cx + (depth - 1) * _activationNestingOffset;
    return onRight ? bar + half : bar - half;
  }

  double _newPageHeight(NewPage event, TextMeasurer measurer) {
    final titleHeight = event.title == null
        ? 0.0
        : measurer.measure(event.title!, _newPageTitleStyle).height +
            _newPageTitleGap;
    return _newPageTopPadding + titleHeight + _newPageBottomPadding;
  }

  double _emitEvents(
      List<SequenceEvent> events, double startY, _Ctx ctx) {
    var y = startY;
    for (final (index, event) in events.indexed) {
      switch (event) {
        case Message():
          // `&` parallel/sync marker: rewind to the previous message's tail Y
          // so this message shares the same start coordinate. The group's
          // overall Y advance becomes `max(previousAdvance, thisAdvance)` so
          // subsequent events clear the tallest slant in the group.
          double rewoundBy = 0.0;
          if (event.synchronized && ctx.previousMessageStartY != null) {
            rewoundBy = y - ctx.previousMessageStartY!;
            y = ctx.previousMessageStartY!;
          }
          final messageStartY = y;
          final labelHeight = event.label == null || event.label!.isEmpty
              ? 0.0
              : _measureMultilineText(event.label!, ctx.measurer, ctx.labelStyle)
                  .height;
          final arrowY = y + labelHeight + _messageTextGap;
          var lastY = arrowY;
          if (event.fromExternal == null &&
              event.toExternal == null &&
              event.from == event.to) {
            if (!event.hidden) {
              _emitSelfMessage(event, ctx.centers[event.from]!, y, ctx);
              final cx = ctx.centers[event.from]!;
              final mirrored = event.direction == MessageDirection.backward;
              final reach = math.max(
                  _selfMessageWidth,
                  7 +
                      _measureMultilineText(
                              event.label ?? '', ctx.measurer, ctx.labelStyle)
                          .width);
              final far = mirrored ? cx - reach : cx + reach;
              ctx.rightmost = math.max(ctx.rightmost, far);
              ctx.leftmost = math.min(ctx.leftmost, far);
              ctx.includeInGroup(math.min(cx, far), math.max(cx, far));
            }
            lastY = arrowY + _selfMessageHeight;
            final advance = lastY + _messageGapAfter - y;
            y += advance;
            ctx.previousMessageAdvance = advance;
          } else {
            if (!event.hidden) {
              // Resolve X coordinates, substituting computed values for any
              // anonymous "found" / "lost" endpoints. The fixed-participant
              // endpoint anchors the calculation for short-form arrows.
              final double fx;
              final double tx;
              if (event.fromExternal != null) {
                // Source is anonymous; target must be a real participant.
                final targetX = ctx.centers[event.to]!;
                fx = event.fromExternal == MessageExternal.fromEdge
                    ? ctx.fromEdge
                    : targetX - _externalShortOffset;
                tx = _attach(event.to, ctx, onRight: false);
              } else if (event.toExternal != null) {
                // Target is anonymous; source must be a real participant.
                final sourceX = ctx.centers[event.from]!;
                fx = _attach(event.from, ctx, onRight: true);
                tx = event.toExternal == MessageExternal.toEdge
                    ? ctx.toEdge
                    : sourceX + _externalShortOffset;
              } else {
                final rightward =
                    ctx.centers[event.from]! < ctx.centers[event.to]!;
                // An activation written after the message starts at its arrow.
                var opening = 0;
                for (final next in events.skip(index + 1)) {
                  if (next is! Activate) break;
                  if (next.participant == event.to) opening++;
                }
                fx = _attach(event.from, ctx, onRight: rightward);
                // The message that creates a participant ends at its header.
                bool creates(int i) =>
                    i >= 0 &&
                    i < events.length &&
                    switch (events[i]) {
                      Create(:final participant) => participant == event.to,
                      _ => false,
                    };
                if (creates(index - 1) || creates(index + 1)) {
                  final half = ctx.halfWidths[event.to]!;
                  tx = ctx.centers[event.to]! + (rightward ? -half : half);
                  ctx.createY[event.to] = arrowY;
                } else {
                  tx = _attach(event.to, ctx,
                      onRight: !rightward, pending: opening);
                }
              }
              _emitStraightMessage(event, fx, tx, arrowY, ctx);
              ctx.leftmost = math.min(ctx.leftmost, math.min(fx, tx));
              ctx.rightmost = math.max(ctx.rightmost, math.max(fx, tx));
              if (event.fromExternal == null && event.toExternal == null) {
                final a = ctx.centers[event.from]!;
                final b = ctx.centers[event.to]!;
                ctx.includeInGroup(math.min(a, b), math.max(a, b));
              } else {
                ctx.includeInGroup(math.min(fx, tx), math.max(fx, tx));
              }
            }
            // Per-message duration adds extra vertical space so the slanted
            // head endpoint doesn't overlap the next event.
            final durationPx = event.duration == null
                ? 0.0
                : event.duration! * _durationPixelsPerUnit;
            final advance =
                arrowY + durationPx + _messageGapAfter - y;
            y += advance;
            ctx.previousMessageAdvance = advance;
          }
          // When this message synchronized onto the previous one, the group's
          // effective advance is the max of all member messages' advances.
          if (event.synchronized) {
            final groupAdvance = math.max(rewoundBy, ctx.previousMessageAdvance);
            if (groupAdvance > ctx.previousMessageAdvance) {
              y += groupAdvance - ctx.previousMessageAdvance;
            }
            ctx.previousMessageAdvance = groupAdvance;
          } else {
            ctx.previousMessageStartY = messageStartY;
          }
          ctx.lastMessageY = lastY;
        case Note():
          final size = _measureNoteText(event.text, ctx.measurer, ctx.noteStyle);
          final boxSize = Size(size.width + _notePaddingX * 2 + 9,
              size.height + _notePaddingY * 2);
          // PlantUML convention: an inline `note right` / `note left` without
          // `of <participant>` immediately following a message attaches at
          // roughly the same Y as that message's arrow. Anchor it just below
          // the arrow line instead of waiting for the full `_messageGap`.
          final bool inlineAfterMessage =
              event.participants.isEmpty && ctx.previousMessageStartY != null;
          final double noteY;
          if (inlineAfterMessage) {
            // Centred on the arrow, but never above the event's start.
            noteY = math.max(ctx.previousMessageStartY!,
                (ctx.lastMessageY ?? y) - boxSize.height / 2);
          } else {
            noteY = y;
          }
          final rect = _resolveNoteRect(event, boxSize, noteY, ctx.centers);
          ctx.shapes.add(SceneNote(
            rect: rect,
            text: event.text,
            textStyle: ctx.noteStyle,
            fill: event.color ?? ctx.noteFill,
            stroke: ctx.noteStroke,
            strokeWidth: 0.5,
            foldSize: 10,
          ));
          ctx.includeInGroup(rect.left, rect.right);
          if (rect.right > ctx.rightmost) ctx.rightmost = rect.right;
          if (rect.left < ctx.leftmost) ctx.leftmost = rect.left;
          if (inlineAfterMessage) {
            // Ensure the next event clears the note's bottom edge while
            // keeping the original advance when the message gap already
            // extends past it.
            final noteBottomY = rect.bottom + _noteVerticalGap;
            if (noteBottomY > y) y = noteBottomY;
          } else {
            y += boxSize.height + _noteVerticalGap;
          }
        case RefBox():
          y = _emitRefBox(event, y, ctx);
        case Activate():
          final stack = ctx.activationStacks
              .putIfAbsent(event.participant, () => <(double, Color?)>[]);
          stack.add((ctx.lastMessageY ?? y, event.color));
        case Deactivate():
          final stack = ctx.activationStacks[event.participant];
          if (stack != null && stack.isNotEmpty) {
            final entry = stack.removeLast();
            final endY = ctx.lastMessageY ?? y;
            _emitActivationBar(ctx.bars,
                ctx.centers[event.participant]!,
                entry.$1, endY, stack.length,
                color: entry.$2);
          }
        case Create():
          ctx.createY.putIfAbsent(
              event.participant, () => ctx.lastMessageY ?? y);
        case Destroy():
          ctx.destroyY[event.participant] = ctx.lastMessageY ?? y;
        case Group():
          y = _emitGroup(event, y, ctx);
        case Separator():
          y = _emitSeparator(event, y, ctx);
        case NewPage():
          y = _emitNewPage(event, y, ctx);
      }
    }
    return y - startY;
  }

  double _emitNewPage(NewPage event, double startY, _Ctx ctx) {
    final height = _newPageHeight(event, ctx.measurer);
    var lineY = startY + _newPageTopPadding;
    if (event.title != null) {
      final titleSize = ctx.measurer.measure(event.title!, _newPageTitleStyle);
      final midX = (ctx.diagramLeftX + ctx.diagramRightX) / 2;
      ctx.shapes.add(SceneText(
        offset: Offset(midX - titleSize.width / 2, lineY),
        text: event.title!,
        textStyle: _newPageTitleStyle,
      ));
      lineY += titleSize.height + _newPageTitleGap;
    }
    ctx.shapes.add(SceneLine(
      from: Offset(ctx.diagramLeftX, lineY),
      to: Offset(ctx.diagramRightX, lineY),
      dashed: false,
      head: null,
      stroke: _separatorStroke,
      strokeWidth: _newPageStrokeWidth,
    ));
    if (ctx.diagramRightX > ctx.rightmost) ctx.rightmost = ctx.diagramRightX;
    return startY + height;
  }

  double _emitSeparator(Separator sep, double startY, _Ctx ctx) {
    final left = ctx.centers.entries
        .map((e) => e.value - ctx.halfWidths[e.key]!)
        .reduce(math.min);
    final right = ctx.centers.entries
        .map((e) => e.value + ctx.halfWidths[e.key]!)
        .reduce(math.max);
    final label = sep.label ?? '';
    SceneLine rule(double x1, double x2, double y, {bool dashed = false}) =>
        SceneLine(
          from: Offset(x1, y),
          to: Offset(x2, y),
          dashed: dashed,
      dash: (2, 2),
          head: null,
          stroke: _separatorStroke,
        );
    switch (sep.kind) {
      case SeparatorKind.title:
        final text = ctx.measurer
            .measure(label.isEmpty ? ' ' : label, _separatorTitleStyle);
        final box = Rect.fromLTWH(
          (left + right - text.width) / 2 - _separatorTitlePaddingX,
          startY + _separatorTitleTopGap,
          text.width + _separatorTitlePaddingX * 2,
          text.height + _separatorTitlePaddingY * 2,
        );
        for (final y in [box.center.dy - 1.5, box.center.dy + 1.5]) {
          ctx.shapes.add(rule(math.min(left, box.left - 10), box.left, y));
          ctx.shapes.add(rule(box.right, math.max(right, box.right + 10), y));
        }
        ctx.shapes.add(SceneBox(
          rect: box,
          fill: _frameTabFill,
          stroke: _separatorStroke,
          strokeWidth: 2,
          label: label.isEmpty ? null : label,
          textStyle: _separatorTitleStyle,
        ));
        ctx.leftmost = math.min(ctx.leftmost, box.left - 10);
        ctx.rightmost = math.max(ctx.rightmost, box.right + 10);
        return box.bottom + _separatorTitleBottomGap;
      case SeparatorKind.delay:
        if (sep.delayPixels != null) {
          // `||45||`: plain extra space.
          return startY + sep.delayPixels!;
        }
        return _emitDelay('', startY, ctx);
      case SeparatorKind.skip:
        return _emitDelay(label, startY, ctx);
      case SeparatorKind.dash:
        final y = startY + _separatorDashHeight / 2;
        ctx.shapes.add(rule(left, right, y, dashed: true));
        return startY + _separatorDashHeight;
    }
  }

  /// `...` and `...5 minutes later...`: the lifelines turn into dots.
  double _emitDelay(String label, double startY, _Ctx ctx) {
    final text = label.isEmpty
        ? Size.zero
        : ctx.measurer.measure(label, _delayStyle);
    final height = _separatorDelayDefault + text.height;
    for (final cx in ctx.centers.values) {
      ctx.shapes.add(SceneLine(
        from: Offset(cx, startY),
        to: Offset(cx, startY + height),
        head: null,
        stroke: ctx.background,
        strokeWidth: 2,
      ));
      ctx.shapes.add(SceneLine(
        from: Offset(cx, startY),
        to: Offset(cx, startY + height),
        dashed: true,
        dash: (1, 4),
        head: null,
        stroke: _ink,
      ));
    }
    if (label.isNotEmpty) {
      final xs = ctx.centers.values;
      final middle = (xs.reduce(math.min) + xs.reduce(math.max)) / 2;
      ctx.shapes.add(SceneText(
        offset: Offset(
            middle - text.width / 2, startY + (height - text.height) / 2),
        text: label,
        textStyle: _delayStyle,
      ));
      ctx.leftmost = math.min(ctx.leftmost, middle - text.width / 2);
      ctx.rightmost = math.max(ctx.rightmost, middle + text.width / 2);
    }
    return startY + height;
  }

  /// Title of a group's tab and the condition shown next to it. A plain
  /// `group` shows its own label in the tab.
  (String, String?) _groupTitles(Group group) {
    final label = group.branches.first.label;
    if (group.kind != GroupKind.group || label == null || label.isEmpty) {
      return (_kindLabel(group.kind), label);
    }
    final m = RegExp(r'^(.*?)\s*\[(.*)\]$').firstMatch(label);
    return m == null ? (label, null) : (m[1]!, m[2]);
  }

  double _emitGroup(Group group, double startY, _Ctx ctx) {
    final top = startY;
    final (title, condition) = _groupTitles(group);
    final titleSize = ctx.measurer.measure(title, _groupKindStyle);
    final tabSize = Size(titleSize.width + _groupTabPaddingX * 3,
        titleSize.height + 2);

    final outerSpan = ctx.groupSpan;
    ctx.groupSpan = null;
    // The frame goes under its content but its extent is only known later.
    final slot = ctx.shapes.length;
    final dividers = <(double, String?)>[];
    var y = top + tabSize.height + _groupContentGap;
    for (final (i, branch) in group.branches.indexed) {
      if (i > 0) {
        dividers.add((y - 3, branch.label));
        y += 6 +
            (branch.label == null
                ? 4
                : ctx.measurer.measure(branch.label!, _groupBranchStyle).height);
      }
      y += _emitEvents(branch.events, y, ctx);
    }
    final bottom = y - 4;

    final hasNested =
        group.branches.any((b) => b.events.any((e) => e is Group));
    final pad = hasNested ? _groupNestingPadding : _groupHorizontalPadding;
    final span = ctx.groupSpan ?? (ctx.diagramLeftX + pad, ctx.diagramRightX - pad);
    final left = span.$1 - pad;
    final conditionWidth = condition == null || condition.isEmpty
        ? 0.0
        : ctx.measurer.measure('[$condition]', _groupBranchStyle).width +
            _groupTabPaddingX;
    var right =
        math.max(span.$2 + pad, left + tabSize.width + conditionWidth + 5);
    for (final (_, label) in dividers) {
      if (label == null) continue;
      right = math.max(right,
          left + 10 + ctx.measurer.measure('[$label]', _groupBranchStyle).width);
    }

    // Coloured branches are filled behind the lifelines.
    final edges = [top, for (final d in dividers) d.$1, bottom];
    for (final (i, branch) in group.branches.indexed) {
      if (branch.bodyColor == null) continue;
      ctx.backgrounds.add(SceneBox(
        rect: Rect.fromLTRB(left, edges[i], right, edges[i + 1]),
        fill: branch.bodyColor!,
        stroke: const Color(0x00000000),
        strokeWidth: 0,
        textStyle: ctx.labelStyle,
      ));
    }
    ctx.shapes.insertAll(slot, [
      SceneBox(
        rect: Rect.fromLTRB(left, top, right, bottom),
        fill: const Color(0x00000000),
        stroke: _frameBorder,
        strokeWidth: 1.5,
        textStyle: ctx.labelStyle,
      ),
      SceneBox(
        rect: Offset(left, top) & tabSize,
        fill: group.tabColor ?? _frameTabFill,
        stroke: _frameBorder,
        strokeWidth: 1.5,
        notch: _groupTabNotch,
        label: title,
        textStyle: _groupKindStyle,
      ),
      if (conditionWidth > 0)
        SceneText(
          offset: Offset(left + tabSize.width + _groupTabPaddingX, top + 2),
          text: '[$condition]',
          textStyle: _groupBranchStyle,
        ),
      for (final (dividerY, label) in dividers) ...[
        SceneLine(
          from: Offset(left, dividerY),
          to: Offset(right, dividerY),
          dashed: true,
          dash: (2, 2),
          head: null,
          stroke: _frameBorder,
        ),
        SceneText(
          offset: Offset(left + 5, dividerY + 2),
          text: '[${label ?? 'else'}]',
          textStyle: _groupBranchStyle,
        ),
      ],
    ]);

    ctx.leftmost = math.min(ctx.leftmost, left);
    ctx.rightmost = math.max(ctx.rightmost, right);
    ctx.groupSpan = outerSpan;
    ctx.includeInGroup(left, right);
    return bottom + _groupGapAfter;
  }

  double _emitRefBox(RefBox ref, double startY, _Ctx ctx) {
    final left = ref.participants
            .map((a) => ctx.centers[a]! - ctx.halfWidths[a]!)
            .reduce(math.min) +
        2;
    final end = ref.participants
        .map((a) => ctx.centers[a]! + ctx.halfWidths[a]!)
        .reduce(math.max);
    final body = ctx.measurer.measure(ref.text, _refBodyStyle);
    final title = ctx.measurer.measure('ref', _groupKindStyle);
    final tab = Size(title.width + _refTabWidthExtra, title.height + 2);
    final width = math.max(end - left, math.max(body.width + 8, tab.width + 10));
    final top = startY - 4;
    final rect = Rect.fromLTWH(left, top, width, tab.height + body.height + 8);

    ctx.shapes.add(SceneBox(
      rect: rect,
      fill: ctx.background,
      stroke: _frameBorder,
      strokeWidth: 1.5,
      textStyle: _refBodyStyle,
    ));
    ctx.shapes.add(SceneBox(
      rect: rect.topLeft & Size(title.width + _refTabPaddingX * 2, tab.height),
      fill: _frameTabFill,
      stroke: _frameBorder,
      strokeWidth: 2,
      notch: _groupTabNotch,
      label: 'ref',
      textStyle: _groupKindStyle,
    ));
    ctx.shapes.add(SceneText(
      offset: Offset(
          rect.center.dx - body.width / 2, top + tab.height + 3),
      text: ref.text,
      textStyle: _refBodyStyle,
    ));
    ctx.rightmost = math.max(ctx.rightmost, rect.right);
    ctx.includeInGroup(rect.left, rect.right);
    return rect.bottom + _refGapAfter;
  }

  TextStyle _richLabelStyle(ParticipantLabelStyle style) {
    switch (style) {
      case ParticipantLabelStyle.title:
        return _richLabelTitleStyle;
      case ParticipantLabelStyle.code:
        return _richLabelCodeStyle;
      case ParticipantLabelStyle.normal:
        return _richLabelNormalStyle;
    }
  }

  // Per-section dimensions (max line width, sum of line heights with gaps).
  List<Size> _richSectionSizes(
      List<ParticipantLabelSection> sections, TextMeasurer measurer) {
    return [
      for (final section in sections)
        () {
          var maxW = 0.0;
          var totalH = 0.0;
          for (var i = 0; i < section.lines.length; i++) {
            final line = section.lines[i];
            final text = line.text.isEmpty ? ' ' : line.text;
            final s = measurer.measure(text, _richLabelStyle(line.style));
            if (s.width > maxW) maxW = s.width;
            totalH += s.height;
            if (i < section.lines.length - 1) totalH += _richLabelLineGap;
          }
          return Size(maxW, totalH);
        }(),
    ];
  }

  Size _richLabelTotalSize(List<Size> sectionSizes) {
    var w = 0.0;
    var h = 0.0;
    for (var i = 0; i < sectionSizes.length; i++) {
      final s = sectionSizes[i];
      if (s.width > w) w = s.width;
      h += s.height;
      if (i < sectionSizes.length - 1) h += _richLabelSectionGap * 2;
    }
    return Size(w, h);
  }

  (double, double) _symbolSize(ParticipantKind kind, Size labelSize) {
    switch (kind) {
      case ParticipantKind.participant:
        final w = (labelSize.width + _actorBoxPaddingX * 2)
;
        final h = labelSize.height + _actorBoxPaddingY * 2;
        return (w, h);
      case ParticipantKind.actor:
        final w = math.max(labelSize.width + _actorBoxPaddingX * 2,
            _actorIconWidth);
        final h = _actorIconHeight + labelSize.height + 2;
        return (w, h);
      case ParticipantKind.boundary:
      case ParticipantKind.control:
      case ParticipantKind.entity:
        final w = math.max(labelSize.width + _actorBoxPaddingX * 2,
            _actorIconWidth);
        final h = _smallIconHeight + labelSize.height + _actorBoxPaddingY;
        return (w, h);
      case ParticipantKind.database:
        final w = (labelSize.width + _actorBoxPaddingX * 2)
;
        final h =
            labelSize.height + _actorBoxPaddingY * 2 + _databaseCapHeight * 2;
        return (w, h);
      case ParticipantKind.collections:
        final w = (labelSize.width + _actorBoxPaddingX * 2 + _collectionsOffset)
;
        final h =
            labelSize.height + _actorBoxPaddingY * 2 + _collectionsOffset;
        return (w, h);
      case ParticipantKind.queue:
        final w = (labelSize.width + _actorBoxPaddingX * 2 + _queueCapWidth * 2)
;
        final h = labelSize.height + _actorBoxPaddingY * 2;
        return (w, h);
    }
  }

  String _kindLabel(GroupKind kind) {
    switch (kind) {
      case GroupKind.alt:
        return 'alt';
      case GroupKind.opt:
        return 'opt';
      case GroupKind.loop:
        return 'loop';
      case GroupKind.par:
        return 'par';
      case GroupKind.group:
        return 'group';
    }
  }

  Size _measureNoteText(String text, TextMeasurer measurer,
      [TextStyle style = _noteStyle]) {
    if (!text.contains('\n')) {
      return measurer.measure(text, style);
    }
    final lines = text.split('\n');
    var maxWidth = 0.0;
    var totalHeight = 0.0;
    for (final line in lines) {
      final size = measurer.measure(line.isEmpty ? ' ' : line, style);
      if (size.width > maxWidth) maxWidth = size.width;
      totalHeight += size.height;
    }
    return Size(maxWidth, totalHeight);
  }

  Rect _resolveNoteRect(
      Note note, Size size, double y, Map<String, double> centers) {
    // `note right` / `note left` without `of X` defaults to the leftmost
    // (or rightmost) participant so the note has somewhere to anchor.
    final String anchor;
    if (note.participants.isEmpty) {
      if (centers.isEmpty) {
        return Rect.fromLTWH(_padding, y, size.width, size.height);
      }
      switch (note.position) {
        case NotePosition.leftOf:
          anchor = centers.entries
              .reduce((a, b) => a.value <= b.value ? a : b)
              .key;
        case NotePosition.rightOf:
          anchor = centers.entries
              .reduce((a, b) => a.value >= b.value ? a : b)
              .key;
        case NotePosition.over:
          anchor = centers.entries.first.key;
      }
    } else {
      anchor = note.participants.first;
    }
    final firstCx = centers[anchor]!;
    switch (note.position) {
      case NotePosition.leftOf:
        return Rect.fromLTWH(firstCx - _noteHorizontalGap - size.width, y,
            size.width, size.height);
      case NotePosition.rightOf:
        return Rect.fromLTWH(
            firstCx + _noteHorizontalGap, y, size.width, size.height);
      case NotePosition.over:
        if (note.participants.length <= 1) {
          return Rect.fromLTWH(
              firstCx - size.width / 2, y, size.width, size.height);
        }
        final xs =
            note.participants.map((a) => centers[a]!).toList(growable: false);
        final minX = xs.reduce(math.min);
        final maxX = xs.reduce(math.max);
        final spanCenter = (minX + maxX) / 2;
        final width = math.max(size.width, (maxX - minX) + _notePaddingX * 2);
        return Rect.fromLTWH(
            spanCenter - width / 2, y, width, size.height);
    }
  }

  void _emitStraightMessage(
      Message m, double fx, double tx, double y, _Ctx ctx) {
    final stroke = m.color ?? ctx.defaultArrowColor;
    final bidirectional = m.direction == MessageDirection.bidirectional;
    // PlantUML `->(N)` / `(N)<-` transmission-duration annotation: the head
    // endpoint sits BELOW the tail endpoint by `N * _durationPixelsPerUnit`,
    // drawing the arrow as a slanted/diagonal line. The slant direction
    // mirrors the arrow direction: forward arrows go down-and-right (head
    // ends at the right), backward arrows go down-and-left (head ends at the
    // left). Tail Y always stays at `y`; head Y is offset by `durationOffset`.
    final isBackward = m.direction == MessageDirection.backward;
    final durationOffset = m.duration == null
        ? 0.0
        : m.duration! * _durationPixelsPerUnit;
    final fromY = isBackward ? y + durationOffset : y;
    final toY = isBackward ? y : y + durationOffset;
    ctx.shapes.add(SceneLine(
      from: Offset(fx, fromY),
      to: Offset(tx, toY),
      dashed: m.lineStyle == LineStyle.dashed,
      dash: (2, 2),
      head: m.head,
      headAtFrom: isBackward,
      label: m.label,
      labelInset: ((isBackward ? fx < tx : tx < fx) || bidirectional) ? 16 : 7,
      labelStyle: ctx.labelStyle,
      stroke: stroke,
    ));
    if (bidirectional) {
      // Tail-only stub so the renderer draws an arrowhead at the FROM side
      // without duplicating the body stroke. The tail-side shape mirrors the
      // explicit `tailDecoration` when present (`o<->o`, `x<->x`); otherwise
      // it defaults to the filled triangle that matches plain `<->`. The
      // asymmetric form `<->o` (no leading `o`) keeps a filled tail and an
      // open-circle head.
      final tailHead = m.tailDecoration == EndpointDecoration.openCircle
          ? ArrowHead.openCircle
          : m.tailDecoration == EndpointDecoration.cross
              ? ArrowHead.cross
              : ArrowHead.filled;
      final dx = (tx - fx).abs();
      final delta = dx > 0.01 ? (tx > fx ? 0.5 : -0.5) : 0.0;
      ctx.shapes.add(SceneLine(
        from: Offset(fx + delta, fromY),
        to: Offset(fx, fromY),
        dashed: false,
        head: tailHead,
        headAtFrom: false,
        stroke: stroke,
      ));
    }
    // Tail decoration (`o->`, `x->`, `x->o`, `o->o`). For bidirectional
    // arrows the head shape is already mirrored above; the tail decoration
    // would draw an identical shape on top, so skip it. We draw the
    // decoration by emitting a tiny zero-stroke SceneLine whose "head" is
    // the decoration shape — the line itself is collapsed so it doesn't
    // double the main body stroke, but the head call still draws.
    if (!bidirectional && m.tailDecoration != null) {
      // Tail point: the endpoint OPPOSITE the head triangle.
      final tailX = isBackward ? tx : fx;
      final headX = isBackward ? fx : tx;
      final tailPointY = isBackward ? toY : fromY;
      // Tiny offset toward the head — the renderer computes the head angle
      // from (from → to), so we need `from` slightly toward the head and
      // `to` at the tail so the decoration sits exactly on the tail point.
      final dir = headX >= tailX ? 1.0 : -1.0;
      final decoHead = m.tailDecoration == EndpointDecoration.openCircle
          ? ArrowHead.openCircle
          : ArrowHead.cross;
      ctx.shapes.add(SceneLine(
        from: Offset(tailX + dir * 0.5, tailPointY),
        to: Offset(tailX, tailPointY),
        dashed: false,
        head: decoHead,
        headAtFrom: false,
        stroke: stroke,
      ));
    }
  }

  void _emitSelfMessage(Message m, double cx, double y, _Ctx ctx) {
    final dashed = m.lineStyle == LineStyle.dashed;
    final label = m.label;
    final labelSize = label == null || label.isEmpty
        ? Size.zero
        : _measureMultilineText(label, ctx.measurer, ctx.labelStyle);
    final loopTop = y + labelSize.height + _messageTextGap;
    final mirrored = m.direction == MessageDirection.backward;
    final loopFar = mirrored ? cx - _selfMessageWidth : cx + _selfMessageWidth;
    final loopBottomY = loopTop + _selfMessageHeight;
    final stroke = m.color ?? ctx.defaultArrowColor;

    if (label != null && label.isNotEmpty) {
      final lx = mirrored
          ? cx - 7 - labelSize.width
          : cx + 7;
      ctx.shapes.add(SceneText(
        offset: Offset(lx, y),
        text: label,
        textStyle: ctx.labelStyle,
      ));
    }
    ctx.shapes.add(SceneLine(
      from: Offset(cx, loopTop),
      to: Offset(loopFar, loopTop),
      dashed: dashed,
      dash: (2, 2),
      head: null,
      stroke: stroke,
    ));
    ctx.shapes.add(SceneLine(
      from: Offset(loopFar, loopTop),
      to: Offset(loopFar, loopBottomY),
      dashed: dashed,
      dash: (2, 2),
      head: null,
      stroke: stroke,
    ));
    ctx.shapes.add(SceneLine(
      from: Offset(loopFar, loopBottomY),
      to: Offset(cx, loopBottomY),
      dashed: dashed,
      dash: (2, 2),
      head: m.head,
      stroke: stroke,
    ));
  }

  Size _measureMultilineText(String text, TextMeasurer measurer, TextStyle s) {
    var width = 0.0;
    var height = 0.0;
    for (final line in text.split('\n')) {
      final size = measurer.measure(line.isEmpty ? ' ' : line, s);
      if (size.width > width) width = size.width;
      height += size.height;
    }
    return Size(width, height);
  }

  void _emitActivationBar(List<(int, SceneShape)> bars, double cx, double startY,
      double endY, int nestingDepth,
      {Color? color}) {
    if (endY <= startY) return;
    final offset = nestingDepth * _activationNestingOffset;
    bars.add((nestingDepth, SceneBox(
      rect: Rect.fromLTWH(
        cx - _activationBarWidth / 2 + offset,
        startY,
        _activationBarWidth,
        endY - startY,
      ),
      textStyle: _labelStyle,
      fill: color ?? const Color(0xFFFFFFFF),
      stroke: _ink,
    )));
  }
}

class _Ctx {
  final List<SceneShape> shapes;
  // Background fills (e.g. coloured `alt`/`else` branch bodies) that must
  // render behind lifelines and message arrows. Drained into `shapes` before
  // participants/lifelines are added.
  final List<SceneShape> backgrounds;
  final Map<String, double> centers;
  final TextMeasurer measurer;
  final double diagramLeftX;
  final double diagramRightX;
  /// Half the width of each participant's header.
  final Map<String, double> halfWidths;

  /// Where arrows from and to the diagram's borders start and end.
  final double fromEdge;
  final double toEdge;
  final Color background;
  final TextStyle labelStyle;
  final TextStyle noteStyle;
  final Color defaultArrowColor;
  final Color noteFill;
  final Color noteStroke;
  final Map<String, List<(double, Color?)>> activationStacks = {};
  /// Activation bars with their nesting depth.
  final List<(int, SceneShape)> bars = [];
  final Map<String, double> createY = {};
  final Map<String, double> destroyY = {};
  double? lastMessageY;

  /// Extent of the innermost open group's content.
  (double, double)? groupSpan;

  void includeInGroup(double left, double right) {
    final span = groupSpan;
    groupSpan = span == null
        ? (left, right)
        : (math.min(span.$1, left), math.max(span.$2, right));
  }
  // Y coordinate of the most-recently-emitted message's TAIL endpoint. Used
  // by the `&` parallel/sync marker so a `synchronized` message rewinds its
  // start to share the same tail Y as the immediately preceding message.
  double? previousMessageStartY;
  // Y delta consumed by the most-recently-emitted message (`_messageGap` plus
  // any diagonal duration offset). When a synchronized message rewinds, the
  // group's overall Y advance must be `max(previousAdvance, currentAdvance)`
  // so the next event clears the tallest slant in the group.
  double previousMessageAdvance = 0.0;
  double rightmost;
  double leftmost;

  _Ctx({
    required this.shapes,
    required this.backgrounds,
    required this.centers,
    required this.measurer,
    required this.diagramLeftX,
    required this.diagramRightX,
    required this.halfWidths,
    required this.fromEdge,
    required this.toEdge,
    required this.background,
    required this.labelStyle,
    required this.noteStyle,
    required this.defaultArrowColor,
    required this.noteFill,
    required this.noteStroke,
  })  : rightmost = diagramRightX,
        leftmost = diagramLeftX;
}
