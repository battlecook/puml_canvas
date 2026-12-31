import 'package:flutter/painting.dart';

import '../text/inline_markup.dart';

abstract class TextMeasurer {
  Size measure(String text, TextStyle style);
}

class FlutterTextMeasurer implements TextMeasurer {
  /// Family used for text that does not name one itself.
  final String? fontFamily;

  const FlutterTextMeasurer({this.fontFamily});

  @override
  Size measure(String text, TextStyle style) {
    final painter = TextPainter(
      text: parseInlineMarkup(text, withDefaultFont(style, fontFamily)),
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.size;
  }
}

TextStyle withDefaultFont(TextStyle style, String? fontFamily) =>
    fontFamily == null || style.fontFamily != null
        ? style
        : style.copyWith(fontFamily: fontFamily);
