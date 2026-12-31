import 'package:flutter/widgets.dart';

import '../layout/layout.dart';
import '../layout/scene.dart';
import '../layout/text_measurer.dart';
import '../lexer/lexer.dart';
import '../parser/parser.dart';
import '../preprocessor/preprocessor.dart';
import '../render/renderer.dart';

class PumlView extends StatefulWidget {
  final String source;
  final Widget Function(BuildContext, Object)? errorBuilder;
  final FileLoader? fileLoader;

  /// Opt-in flag for the Phase-5 Sugiyama-backed state diagram layout. False
  /// (default) keeps the existing [StateLayout] path so output is unchanged.
  final bool useSugiyamaForStates;

  /// Font family for diagram text. Null uses the platform default.
  final String? fontFamily;

  const PumlView({
    super.key,
    required this.source,
    this.errorBuilder,
    this.fileLoader,
    this.useSugiyamaForStates = false,
    this.fontFamily,
  });

  @override
  State<PumlView> createState() => _PumlViewState();
}

class _PumlViewState extends State<PumlView> {
  Scene? _scene;
  Object? _error;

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
        old.useSugiyamaForStates != widget.useSugiyamaForStates ||
        old.fontFamily != widget.fontFamily) {
      _compute();
    }
  }

  /// Parses and lays the source out once; rebuilds reuse the result.
  void _compute() {
    _scene = null;
    _error = null;
    try {
      final pre = Preprocessor(fileLoader: widget.fileLoader)
          .preprocess(widget.source);
      final diagram = Parser().parse(Lexer().tokenize(pre));
      _scene = AutoLayout(useSugiyamaForStates: widget.useSugiyamaForStates)
          .layout(diagram, FlutterTextMeasurer(fontFamily: widget.fontFamily));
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
      painter: _PumlPainter(scene, widget.fontFamily),
    );
  }
}

class _PumlPainter extends CustomPainter {
  final Scene scene;
  final String? fontFamily;
  const _PumlPainter(this.scene, this.fontFamily);

  @override
  void paint(Canvas canvas, Size size) {
    Renderer(fontFamily: fontFamily).render(canvas, scene);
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
