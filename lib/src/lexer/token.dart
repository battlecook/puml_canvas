enum TokenType {
  startUml,

  /// The whole, unlexed body of an activity diagram.
  activityBody,

  /// Body of a component, deployment, use case or legacy activity diagram.
  descriptionBody,

  /// Whole text of a class, object or entity diagram.
  classBody,

  /// Whole text of a state diagram.
  stateBody,

  /// Untouched text of a timing diagram.
  timingBody,

  /// Untouched text between `@startregex` and `@endregex`.
  regexBody,

  /// Untouched text between `@startebnf` and `@endebnf`.
  ebnfBody,

  /// Untouched text between `@startmindmap` and `@endmindmap`.
  mindmapBody,

  /// Untouched text between `@startwbs` and `@endwbs`.
  wbsBody,
  endUml,
  startJson,
  endJson,
  startYaml,
  endYaml,
  startSalt,
  endSalt,
  startGantt,
  endGantt,
  startNwdiag,
  endNwdiag,
  identifier,
  stringLiteral,
  arrow,
  colon,
  comma,
  text,
  stereotype,
  generics,
  plusPlus,
  minusMinus,
  starStar,
  bangBang,
  hashColor,
  doubleEquals,
  doublePipe,
  dotDotDot,
  equals,
  mapArrow,
  atTime,
  leftBrace,
  rightBrace,
  leftParen,
  rightParen,
  leftBracket,
  rightBracket,
  amp,
  slash,
  newline,
  eof,
}

class Token {
  final TokenType type;
  final String lexeme;
  final int line;
  final int column;

  const Token(this.type, this.lexeme, this.line, this.column);

  @override
  String toString() => 'Token($type, "$lexeme", $line:$column)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Token &&
          type == other.type &&
          lexeme == other.lexeme &&
          line == other.line &&
          column == other.column;

  @override
  int get hashCode => Object.hash(type, lexeme, line, column);
}
