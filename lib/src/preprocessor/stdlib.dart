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
/// Access relations are dotted; the parser has no separate wavy line.
const _archimateRelations = {
  'Access': ('', '.', ''),
  'Access_r': ('<', '.', ''),
  'Access_rw': ('<', '.', '>'),
  'Access_w': ('', '.', '>'),
  'Aggregation': ('o', '-', ''),
  'Assignment': ('@', '-', '>>'),
  'Association': ('', '-', ''),
  'Association_dir': ('', '-', r'\\'),
  'Composition': ('*', '-', ''),
  'Flow': ('', '.', '>>'),
  'Influence': ('', '.', '>'),
  'Realization': ('', '.', '|>'),
  'Serving': ('', '-', '>'),
  'Specialization': ('', '-', '|>'),
  'Triggering': ('', '-', '>>'),
};

/// The macro interface of the ArchiMate library, defined from scratch.
/// Elements are plain cards, the shape every description diagram draws.
final String _archimate = () {
  final out = StringBuffer();
  _archimateElements.forEach((layer, types) {
    final name = layer[0] + layer.substring(1).toLowerCase();
    for (final type in types) {
      out.writeln('!unquoted procedure ${name}_$type(\$alias, \$label)\n'
          'card \$label as \$alias '
          '<<${layer.toLowerCase()}-${type.toLowerCase()}>> #$name\n'
          '!endprocedure');
    }
  });
  _archimateRelations.forEach((type, arrow) {
    final (tail, line, head) = arrow;
    const directions = {
      '': '', '_Up': 'up', '_Down': 'down', '_Left': 'left', '_Right': 'right', //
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
