import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../layout/layout.dart';
import '../layout/scene.dart';
import '../layout/text_measurer.dart';
import '../lexer/lexer.dart';
import '../parser/parser.dart';
import '../preprocessor/preprocessor.dart';
import '../render/renderer.dart';
import '../text/pictures.dart';

class PumlView extends StatefulWidget {
  final String source;
  final Widget Function(BuildContext, Object)? errorBuilder;
  final FileLoader? fileLoader;

  /// Fetches the pictures of `<img:name>`. Without one only `data:` pictures
  /// are shown. The diagram is drawn at once and again when they are there.
  final ImageLoader? imageLoader;

  /// Shows only this page, the first being 1, of a diagram with `newpage`;
  /// null shows all of them, one below the other. Numbers after the last page
  /// show the last one. `Diagram.pageCount` tells how many there are.
  final int? page;

  /// Font family for diagram text. Null uses the platform default.
  final String? fontFamily;

  const PumlView({
    super.key,
    required this.source,
    this.errorBuilder,
    this.fileLoader,
    this.imageLoader,
    this.page,
    this.fontFamily,
  });

  @override
  State<PumlView> createState() => _PumlViewState();
}

class _PumlViewState extends State<PumlView> {
  Scene? _scene;
  Object? _error;
  PumlImages _images = PumlImages.none;
  Set<String> _sources = const {};
  var _request = 0;

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void didUpdateWidget(PumlView old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source ||
        old.fileLoader != widget.fileLoader ||
        (old.imageLoader == null) != (widget.imageLoader == null) ||
        old.page != widget.page ||
        old.fontFamily != widget.fontFamily) {
      if ((old.imageLoader == null) != (widget.imageLoader == null)) {
        _sources = const {};
      }
      _compute();
    }
  }

  @override
  void dispose() {
    _images.dispose();
    super.dispose();
  }

  /// Loads the pictures [sources] unless they are those already there.
  Future<void> _load(Set<String> sources) async {
    if (setEquals(sources, _sources)) return;
    _sources = sources;
    final request = ++_request;
    final images = await PumlImages.load(sources, widget.imageLoader);
    if (!mounted || request != _request) {
      images.dispose();
      return;
    }
    if (images.isEmpty && _images.isEmpty) return;
    final before = _images;
    setState(() {
      _images = images;
      _compute();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }

  /// Parses and lays the source out once; rebuilds reuse the result.
  void _compute() {
    _scene = null;
    _error = null;
    try {
      final pre =
          Preprocessor(fileLoader: widget.fileLoader).preprocess(widget.source);
      _load(PumlImages.sourcesIn(pre));
      final diagram = Parser().parse(Lexer().tokenize(pre));
      final measurer =
          FlutterTextMeasurer(fontFamily: widget.fontFamily, images: _images);
      if (widget.page case final page?) {
        final pages = const AutoLayout().layoutPages(diagram, measurer);
        _scene = pages[(page - 1).clamp(0, pages.length - 1)];
      } else {
        _scene = const AutoLayout().layout(diagram, measurer);
      }
    } catch (e) {
      _error = e;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    if (scene == null) {
      return widget.errorBuilder?.call(context, _error!) ??
          _DefaultError(error: _error.toString());
    }
    if (scene.size == Size.zero) return const SizedBox.shrink();
    return CustomPaint(
      size: scene.size,
      painter: _PumlPainter(scene, widget.fontFamily, _images),
    );
  }
}

class _PumlPainter extends CustomPainter {
  final Scene scene;
  final String? fontFamily;
  final PumlImages images;
  const _PumlPainter(this.scene, this.fontFamily, this.images);

  @override
  void paint(Canvas canvas, Size size) {
    Renderer(fontFamily: fontFamily, images: images).render(canvas, scene);
  }

  @override
  bool shouldRepaint(covariant _PumlPainter old) =>
      !identical(old.scene, scene) || old.fontFamily != fontFamily;
}

class _DefaultError extends StatelessWidget {
  final String error;
  const _DefaultError({required this.error});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      color: const Color(0xFFFFEBEE),
      child: Text(
        error,
        style: const TextStyle(color: Color(0xFFB71C1C), fontSize: 12),
      ),
    );
  }
}
