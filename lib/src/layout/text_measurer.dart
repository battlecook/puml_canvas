import 'package:flutter/painting.dart';

import '../text/inline_markup.dart';
import '../text/pictures.dart';

abstract class TextMeasurer {
  Size measure(String text, TextStyle style);
}

class FlutterTextMeasurer implements TextMeasurer {
  /// Family used for text that does not name one itself.
  final String? fontFamily;

  /// Pictures shown in texts.
  final PumlImages images;

  const FlutterTextMeasurer({this.fontFamily, this.images = PumlImages.none});

  @override
  Size measure(String text, TextStyle style) {
    final painter = MarkupPainter(
      text: parseInlineMarkup(text, withDefaultFont(style, fontFamily),
          images: images),
    )..layout();
    return painter.size;
  }
}

TextStyle withDefaultFont(TextStyle style, String? fontFamily) =>
    fontFamily == null
        ? style
        : style.fontFamily != null
            // The font of a theme may not be there.
            ? style.copyWith(fontFamilyFallback: [fontFamily])
            : style.copyWith(fontFamily: fontFamily);
