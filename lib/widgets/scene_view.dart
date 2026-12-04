import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:video_player/video_player.dart';
import '../models/project.dart';
import '../services/trigger_engine.dart';

class SceneView extends StatelessWidget {
  final TriggerEngine engine;
  final bool interactive, editing;
  final String? selected;
  final void Function(String)? onSelect;
  final void Function(WallLayer, double, double)? onDrag;
  const SceneView({
    super.key,
    required this.engine,
    this.interactive = true,
    this.editing = false,
    this.selected,
    this.onSelect,
    this.onDrag,
  });
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: engine,
    builder: (context, _) => LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight;
        final stack = Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(engine.background),
                      Color(engine.backgroundEnd),
                    ],
                  ),
                ),
              ),
            ),
            for (final l in engine.project.layers)
              if (engine.state(l).visible) _layer(l, w, h),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: ParticlePainter(engine.bursts, engine.time),
                ),
              ),
            ),
          ],
        );
        if (!interactive) return stack;
        if (editing) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (e) {
              final hits = engine.project.layers.reversed.where(
                (l) =>
                    !l.locked &&
                    engine.state(l).visible &&
                    engine.hit(
                      l.id,
                      e.localPosition.dx / w,
                      e.localPosition.dy / h,
                    ),
              );
              if (hits.isNotEmpty) onSelect?.call(hits.first.id);
            },
            onPanUpdate: (e) {
              final l = engine.project.layers
                  .where((l) => l.id == selected && !l.locked)
                  .firstOrNull;
              if (l != null) onDrag?.call(l, e.delta.dx / w, e.delta.dy / h);
            },
            child: stack,
          );
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => engine.pointer(
            'down',
            e.localPosition.dx / w,
            e.localPosition.dy / h,
          ),
          onPointerMove: (e) => engine.pointer(
            'move',
            e.localPosition.dx / w,
            e.localPosition.dy / h,
          ),
          onPointerUp: (e) => engine.pointer(
            'up',
            e.localPosition.dx / w,
            e.localPosition.dy / h,
          ),
          onPointerCancel: (e) => engine.pointer('cancel', 0, 0),
          child: stack,
        );
      },
    ),
  );
  Widget _layer(WallLayer l, double w, double h) {
    final s = engine.state(l);
    Widget content;
    switch (l.kind) {
      case LayerKind.image:
        if (l.source.startsWith('builtin:')) {
          content = CustomPaint(
            painter: DemoPainter(l.source, Color(l.color), engine.time),
          );
        } else if (l.source.isNotEmpty) {
          content = Image.file(
            File(l.source),
            fit:
                {'fit': BoxFit.contain, 'stretch': BoxFit.fill}[l.fit] ??
                BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const Center(
              child: Icon(Icons.broken_image_outlined, color: Colors.orange),
            ),
          );
        } else {
          content = const Center(
            child: Icon(Icons.add_photo_alternate_outlined, size: 56),
          );
        }
      case LayerKind.text:
        content = Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              l.text,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(l.color),
                fontSize: 44,
                height: .98,
                fontWeight: FontWeight.w900,
                letterSpacing: -2,
              ),
            ),
          ),
        );
      case LayerKind.sticker:
        content = Center(
          child: FittedBox(
            child: Text(l.text, style: const TextStyle(fontSize: 96)),
          ),
        );
      case LayerKind.shape:
        content = DecoratedBox(
          decoration: BoxDecoration(
            color: Color(l.color),
            borderRadius: BorderRadius.circular(
              l.fit == 'circle'
                  ? 10000
                  : l.fit == 'rounded'
                  ? 24
                  : 0,
            ),
          ),
        );
      case LayerKind.particle:
        content = CustomPaint(
          painter: AmbientPainter(engine.time, Color(l.color), l.particleStyle),
        );
      case LayerKind.video:
        content = l.source.isEmpty
            ? const Icon(Icons.movie_outlined)
            : LoopVideo(path: l.source, running: engine.running);
    }
    if (l.kind == LayerKind.image && !l.transparent) {
      content = ColoredBox(color: Color(l.color), child: content);
    }
    content = ColorFiltered(
      colorFilter: ColorFilter.matrix(colorMatrix(l)),
      child: content,
    );
    if (l.mask != 'none') {
      content = ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => l.mask == 'fade'
            ? const RadialGradient(
                colors: [Colors.white, Colors.white, Colors.transparent],
                stops: [0, .6, 1],
              ).createShader(r)
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, Colors.transparent],
              ).createShader(r),
        child: content,
      );
    }
    if (l.blur > 0) {
      content = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: l.blur, sigmaY: l.blur),
        child: content,
      );
    }
    if (l.fit == 'circle') content = ClipOval(child: content);
    if (l.fit == 'rounded') {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: content,
      );
    }
    if (l.vignette > 0) {
      content = Stack(
        fit: StackFit.expand,
        children: [
          content,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: l.vignette),
                ],
              ),
            ),
          ),
        ],
      );
    }
    if (s.glow > 0) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Color(l.color).withValues(alpha: .35),
              blurRadius: s.glow,
              spreadRadius: 2,
            ),
          ],
        ),
        child: content,
      );
    }
    if (editing && l.id == selected) {
      content = DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xffbcff60), width: 1.5),
        ),
        child: content,
      );
    }
    content = _Blend(
      mode:
          BlendMode.values.where((v) => v.name == l.blend).firstOrNull ??
          BlendMode.srcOver,
      child: content,
    );
    return Positioned(
      left: s.x * w - l.width * w / 2,
      top: s.y * h - l.height * h / 2,
      width: l.width * w,
      height: l.height * h,
      child: Transform.rotate(
        angle: s.rotation * math.pi / 180,
        child: Transform.scale(
          scale:
              s.scale *
              (!editing && !l.locked
                  ? 1 + .006 * math.sin(engine.time * 1.2)
                  : 1),
          child: Opacity(opacity: s.opacity.clamp(0, 1), child: content),
        ),
      ),
    );
  }
}

List<double> colorMatrix(WallLayer l) {
  var result = <double>[
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ];
  void compose(List<double> b) {
    final a = result;
    result = List.filled(20, 0);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 5; col++) {
        result[row * 5 + col] = (col == 4 ? b[row * 5 + 4] : 0);
        for (var k = 0; k < 4; k++) {
          result[row * 5 + col] += b[row * 5 + k] * a[k * 5 + col];
        }
      }
    }
  }

  final s = l.saturation * (1 - l.grayscale), inv = 1 - s;
  compose([
    .213 * inv + s,
    .715 * inv,
    .072 * inv,
    0,
    0,
    .213 * inv,
    .715 * inv + s,
    .072 * inv,
    0,
    0,
    .213 * inv,
    .715 * inv,
    .072 * inv + s,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);
  final v = l.contrast, b = l.brightness * 255 + 128 * (1 - v);
  compose([v, 0, 0, 0, b, 0, v, 0, 0, b, 0, 0, v, 0, b, 0, 0, 0, 1, 0]);
  final t = l.sepia;
  compose([
    1 - .607 * t,
    .769 * t,
    .189 * t,
    0,
    0,
    .349 * t,
    1 - .314 * t,
    .168 * t,
    0,
    0,
    .272 * t,
    .534 * t,
    1 - .869 * t,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);
  final c = math.cos(l.hue * math.pi / 180),
      z = math.sin(l.hue * math.pi / 180);
  compose([
    .213 + .787 * c - .213 * z,
    .715 - .715 * c - .715 * z,
    .072 - .072 * c + .928 * z,
    0,
    0,
    .213 - .213 * c + .143 * z,
    .715 + .285 * c + .140 * z,
    .072 - .072 * c - .283 * z,
    0,
    0,
    .213 - .213 * c - .787 * z,
    .715 - .715 * c + .715 * z,
    .072 + .928 * c + .072 * z,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);
  return result;
}

class _Blend extends SingleChildRenderObjectWidget {
  final BlendMode mode;
  const _Blend({required this.mode, required super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _BlendRender(mode);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant _BlendRender renderObject,
  ) {
    renderObject.mode = mode;
    renderObject.markNeedsPaint();
  }
}

class _BlendRender extends RenderProxyBox {
  BlendMode mode;
  _BlendRender(this.mode);
  @override
  void paint(PaintingContext context, Offset offset) {
    context.canvas.saveLayer(offset & size, Paint()..blendMode = mode);
    super.paint(context, offset);
    context.canvas.restore();
  }
}

class LoopVideo extends StatefulWidget {
  final String path;
  final bool running;
  const LoopVideo({super.key, required this.path, required this.running});
  @override
  State<LoopVideo> createState() => _LoopVideoState();
}

class _LoopVideoState extends State<LoopVideo> {
  VideoPlayerController? _controller;
  String? error;
  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final c = VideoPlayerController.file(File(widget.path));
    _controller = c;
    try {
      await c.initialize();
      if (!mounted || c != _controller) return;
      await c.setLooping(true);
      await c.setVolume(0);
      if (widget.running) await c.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => error = 'Video unavailable');
    }
  }

  @override
  void didUpdateWidget(covariant LoopVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _controller?.dispose();
      _open();
    } else if (_controller?.value.isInitialized == true) {
      widget.running ? _controller?.play() : _controller?.pause();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => error != null
      ? Center(child: Text(error!))
      : _controller?.value.isInitialized == true
      ? FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: _controller!.value.size.width,
            height: _controller!.value.size.height,
            child: VideoPlayer(_controller!),
          ),
        )
      : const Center(child: CircularProgressIndicator(strokeWidth: 2));
}

class ParticlePainter extends CustomPainter {
  final List<Burst> bursts;
  final double time;
  ParticlePainter(this.bursts, this.time);
  @override
  void paint(Canvas canvas, Size size) {
    for (final b in bursts) {
      final t = time - b.born;
      for (var i = 0; i < 36; i++) {
        final a = i * 2.39996;
        final radius = t * (60 + i % 7 * 15);
        final x = b.x * size.width + math.cos(a) * radius;
        final y = b.y * size.height + math.sin(a) * radius + t * t * 45;
        final color = b.style == 'fire'
            ? Colors.deepOrange
            : b.style == 'smoke'
            ? Colors.grey
            : b.style == 'sparks'
            ? Colors.amber
            : const Color(0xffd2b4ff);
        final p = Paint()
          ..color = color.withValues(alpha: (1 - t / 1.5).clamp(0, 1));
        if (b.style == 'smoke') {
          p.maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
        }
        if (b.style == 'stars') {
          final r = 4 * (1 + t);
          final star = Path();
          for (var point = 0; point < 8; point++) {
            final angle = point * math.pi / 4;
            final reach = point.isEven ? r : r * .28;
            final px = x + math.cos(angle) * reach;
            final py = y + math.sin(angle) * reach;
            if (point == 0) {
              star.moveTo(px, py);
            } else {
              star.lineTo(px, py);
            }
          }
          canvas.drawPath(star..close(), p);
        } else if (b.style == 'sparks') {
          canvas.drawLine(
            Offset(x, y),
            Offset(x + math.cos(a) * 9, y + math.sin(a) * 9),
            p..strokeWidth = 1.5,
          );
        } else {
          canvas.drawCircle(
            Offset(x, y),
            (b.style == 'smoke' ? 12 : 2.5) * (1 + t),
            p,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant ParticlePainter oldDelegate) => true;
}

class AmbientPainter extends CustomPainter {
  final double time;
  final Color color;
  final String style;
  AmbientPainter(this.time, this.color, this.style);
  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 45; i++) {
      final x = ((i * .618 + math.sin(time * .2 + i) * .03) % 1) * size.width;
      final y = ((i * .379 - time * .035) % 1) * size.height;
      canvas.drawCircle(
        Offset(x, y),
        style == 'smoke' ? 8 : 1 + i % 3 * .6,
        Paint()
          ..color = color.withValues(
            alpha: .25 + .25 * math.sin(time + i).abs(),
          ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant AmbientPainter oldDelegate) => true;
}

// Bundled vector demo art: replace these layers with the user's own images.
class DemoPainter extends CustomPainter {
  final String source;
  final Color color;
  final double time;
  DemoPainter(this.source, this.color, this.time);
  @override
  void paint(Canvas c, Size s) {
    if (source == 'builtin:city') {
      final p = Paint()..color = const Color(0xff080d1c);
      c.drawCircle(
        Offset(s.width * .72, s.height * .25),
        s.width * .23,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(s.width * .72, s.height * .25),
            s.width * .3,
            [
              const Color(0xffa0a4fa).withValues(alpha: .35),
              Colors.transparent,
            ],
          ),
      );
      for (var i = 0; i < 14; i++) {
        final h = s.height * (.14 + (i * 7 % 9) * .022), x = i * s.width / 13;
        c.drawRect(Rect.fromLTWH(x, s.height - h, s.width * .085, h), p);
        for (var j = 0; j < 8; j++) {
          c.drawRect(
            Rect.fromLTWH(x + 4, s.height - h + 8 + j * 13, 3, 4),
            Paint()..color = const Color(0xff6b6d9b).withValues(alpha: .4),
          );
        }
      }
      return;
    }
    final gear = source == 'builtin:gear';
    final center = Offset(s.width * .5, s.height * .45);
    final aura = Paint()
      ..color = color.withValues(alpha: .13)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);
    c.drawOval(
      Rect.fromCenter(
        center: center,
        width: s.width * .8,
        height: s.height * .8,
      ),
      aura,
    );
    final p = Paint()..color = color;
    final path = Path()
      ..moveTo(s.width * .36, s.height * .4)
      ..quadraticBezierTo(
        s.width * .07,
        s.height * .5,
        s.width * .22,
        s.height * .73,
      )
      ..lineTo(s.width * .4, s.height * .58)
      ..lineTo(s.width * .32, s.height * .94)
      ..lineTo(s.width * .48, s.height * .94)
      ..lineTo(s.width * .53, s.height * .7)
      ..lineTo(s.width * .65, s.height * .95)
      ..lineTo(s.width * .8, s.height * .91)
      ..lineTo(s.width * .63, s.height * .54)
      ..lineTo(s.width * .86, s.height * .56)
      ..lineTo(s.width * .88, s.height * .46)
      ..lineTo(s.width * .62, s.height * .36)
      ..close();
    c.drawPath(path, p);
    c.drawCircle(
      Offset(s.width * .5, s.height * .27),
      s.width * .15,
      Paint()..color = gear ? Colors.white : const Color(0xffffd4a3),
    );
    if (!gear) {
      c.drawOval(
        Rect.fromCenter(
          center: Offset(s.width * .5, s.height * .19),
          width: s.width * .58,
          height: s.height * .08,
        ),
        Paint()..color = const Color(0xffffc85c),
      );
      c.drawArc(
        Rect.fromCenter(
          center: Offset(s.width * .5, s.height * .18),
          width: s.width * .33,
          height: s.height * .18,
        ),
        math.pi,
        math.pi,
        true,
        Paint()..color = const Color(0xffeeb24e),
      );
      c.drawRect(
        Rect.fromLTWH(
          s.width * .34,
          s.height * .17,
          s.width * .32,
          s.height * .025,
        ),
        Paint()..color = const Color(0xffd94752),
      );
    } else {
      for (var i = 0; i < 9; i++) {
        final a = i * math.pi / 8;
        c.drawCircle(
          Offset(
            s.width * .5 + math.cos(a) * s.width * .14,
            s.height * .22 - math.sin(a) * s.height * .08,
          ),
          s.width * .065,
          Paint()..color = Colors.white,
        );
      }
      c.drawArc(
        Rect.fromCenter(
          center: Offset(s.width * .5, s.height * .55),
          width: s.width * .85,
          height: s.height * .46,
        ),
        time * .3,
        math.pi * 1.5,
        false,
        Paint()
          ..color = Colors.white.withValues(alpha: .8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7,
      );
    }
    c.drawArc(
      Rect.fromCenter(
        center: Offset(s.width * .5, s.height * .285),
        width: s.width * .12,
        height: s.height * .045,
      ),
      0,
      math.pi,
      false,
      Paint()
        ..color = const Color(0xff252033)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant DemoPainter oldDelegate) =>
      source != oldDelegate.source ||
      color != oldDelegate.color ||
      (source == 'builtin:gear' && time != oldDelegate.time);
}
