/// Source of a bundled standard library, or null when it is not available.
String? bundledLibrary(String name) =>
    name.toLowerCase() == 'archimate/archimate' ? _archimate : null;

/// Element macros are named `Layer_Type`; the prefix picks the colour.
const _archimateElements = {
  'APPLICATION': [
    'Collaboration', 'Component', 'DataObject', 'Event', 'Function', //
    'Interaction', 'Interface', 'Process', 'Service',
  ],
  'BUSINESS': [
    'Actor', 'Collaboration', 'Contract', 'Event', 'Function', //
    'Interaction', 'Interface', 'Object', 'Process', 'Product',
    'Representation', 'Role', 'Service',
  ],
  'IMPLEMENTATION': [
    'Deliverable', 'Event', 'Gap', 'Plateau', 'WorkPackage', //
  ],
  'MOTIVATION': [
    'Assessment', 'Constraint', 'Driver', 'Goal', 'Meaning', 'Outcome', //
    'Principle', 'Requirement', 'Stakeholder', 'Value',
  ],
  'PHYSICAL': ['DistributionNetwork', 'Equipment', 'Facility', 'Material'],
  'STRATEGY': ['Capability', 'CourseOfAction', 'Resource', 'ValueStream'],
  'TECHNOLOGY': [
    'Artifact', 'Collaboration', 'CommunicationNetwork', 'Device', 'Event', //
    'Function', 'Interaction', 'Interface', 'Node', 'Path', 'Process',
    'Service', 'SystemSoftware',
  ],
};

/// Arrow of each relation: line end at the source, line, end at the target.
const _archimateRelations = {
  'Access': ('', '~', ''),
  'Access_r': ('<', '~', ''),
  'Access_rw': ('<', '~', '>'),
  'Access_w': ('', '~', '>'),
  'Aggregation': ('o', '-', ''),
  'Assignment': ('@', '-', '>>'),
  'Association': ('', '-', ''),
  'Association_dir': ('', '-', r'\\'),
  'Composition': ('*', '-', ''),
  'Flow': ('', '.', '>>'),
  'Influence': ('', '.', '>'),
  'Realization': ('', '~', '|>'),
  'Serving': ('', '-', '>'),
  'Specialization': ('', '-', '|>'),
  'Triggering': ('', '-', '>>'),
};

/// Elements with round corners; those of the motivation layer have them cut.
const _archimateRounded = {
  'Capability', 'CourseOfAction', 'Event', 'Function', 'Interaction', //
  'Process', 'Service', 'ValueStream', 'WorkPackage',
};

const _archimateColors = {
  'APPLICATION': 'C2F0FF',
  'BUSINESS': 'FFFFCC',
  'IMPLEMENTATION': 'FFE0E0',
  'MOTIVATION': 'CCCCFF',
  'PHYSICAL': '97FF97',
  'STRATEGY': 'F8E7C0',
  'TECHNOLOGY': 'C9FFC9',
};

/// The macro interface of the ArchiMate library, defined from scratch.
/// Elements are rectangles in the colour of their layer with their symbol in
/// the corner.
final String _archimate = () {
  final out = StringBuffer(r"""
<style>
element {
  BackgroundColor white
  MinimumWidth 120
}
</style>
skinparam defaultFontSize 12
skinparam stereotypeAlignment right
skinparam arrowColor #000000
skinparam rectangleRoundCorner 1
skinparam rectangleFontSize<<boundary>> 14
skinparam folderBorderThickness 1.5
hide stereotype
!unquoted procedure Group($alias, $label)
folder "$label" as $alias #D3D3D3;line:black
!endprocedure
!unquoted procedure Grouping($alias, $label)
folder "$label" as $alias #white;line:444444;line.dashed
!endprocedure
!unquoted procedure Boundary($alias, $label)
rectangle "$label" as $alias <<boundary>> #white;line:444444;line.dashed
!endprocedure
!unquoted procedure Junction_Or($alias, $label="")
circle "$label" as $alias #F5F5F5
!endprocedure
!unquoted procedure Junction_And($alias, $label="")
circle "$label" as $alias #000000
!endprocedure
""");
  void element(String macro, String icon, String color, String corners) {
    if (corners.isNotEmpty) {
      out.writeln('skinparam rectangle$corners<<$icon>> '
          '${corners == 'RoundCorner' ? 25 : 12}');
    }
    out.writeln('!unquoted procedure $macro(\$alias, \$label)\n'
        'archimate #$color "\$label" <<$icon>> as \$alias\n'
        '!endprocedure');
  }

  _archimateElements.forEach((layer, types) {
    final name = layer[0] + layer.substring(1).toLowerCase();
    for (final type in types) {
      element(
          '${name}_$type',
          '${layer.toLowerCase()}-${type.toLowerCase()}',
          _archimateColors[layer]!,
          layer == 'MOTIVATION'
              ? 'DiagonalCorner'
              : _archimateRounded.contains(type)
                  ? 'RoundCorner'
                  : '');
    }
  });
  element('Business_Location', 'business-location', 'FFFFCC', '');
  element('Other_Location', 'other-location', 'EFD1E4', '');
  element('Other_Grouping', 'other-grouping', 'transparent', '');
  _archimateRelations.forEach((type, arrow) {
    final (tail, line, head) = arrow;
    const directions = {
      '': '', '_Up': 'up', '_Down': 'down', '_Left': 'left',
      '_Right': 'right', //
    };
    directions.forEach((suffix, direction) {
      out.writeln('!unquoted procedure '
          'Rel_$type$suffix(\$from, \$to, \$label="")\n'
          '!if \$label == ""\n'
          '\$from $tail$line$direction$line$head \$to\n'
          '!else\n'
          '\$from $tail$line$direction$line$head \$to : \$label\n'
          '!endif\n'
          '!endprocedure');
    });
  });
  return out.toString();
}();
