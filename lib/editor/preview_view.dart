import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/project.dart';
import '../services/color_fx.dart';
import '../services/overlay_paint.dart';
import '../services/storage.dart';
import 'editor_controller.dart';
import 'preview_engine.dart';

/// Canvas da prévia com o clipe atual, efeitos e textos.
class PreviewView extends StatefulWidget {
  const PreviewView({super.key, required this.ed, required this.engine, this.onEditOverlay});
  final EditorController ed;
  final PreviewEngine engine;
  final void Function(OverlayItem o)? onEditOverlay;

  @override
  State<PreviewView> createState() => _PreviewViewState();
}

class _PreviewViewState extends State<PreviewView> {
  OverlayItem? _drag;
  Offset _dragStartPos = Offset.zero;
  double _dragStartX = 0, _dragStartY = 0, _dragStartScale = 1, _dragStartRot = 0;
  Size _canvas = Size.zero;

  EditorController get ed => widget.ed;

  List<OverlayItem> _visibleOverlays() => ed.project.overlays
      .where((o) => ed.position >= o.start && ed.position <= o.end)
      .toList();

  void _onTapUp(TapUpDetails d) {
    final vis = _visibleOverlays();
    for (final o in vis.reversed) {
      if (overlayHit(o, _canvas, d.localPosition)) {
        if (ed.selId == o.id) {
          widget.onEditOverlay?.call(o);
        } else {
          ed.select(SelKind.overlay, o.id);
        }
        return;
      }
    }
    if (ed.selKind == SelKind.overlay) {
      ed.clearSelection();
    } else {
      widget.engine.toggle();
    }
  }

  void _onScaleStart(ScaleStartDetails d) {
    final vis = _visibleOverlays();
    OverlayItem? hit;
    final sel = ed.selectedOverlay;
    if (sel != null && vis.contains(sel) && d.pointerCount > 1) {
      hit = sel;
    } else {
      for (final o in vis.reversed) {
        if (overlayHit(o, _canvas, d.localFocalPoint)) {
          hit = o;
          break;
        }
      }
    }
    if (hit == null) return;
    if (ed.selId != hit.id) ed.select(SelKind.overlay, hit.id);
    ed.beginLive();
    _drag = hit;
    _dragStartPos = d.localFocalPoint;
    _dragStartX = hit.x;
    _dragStartY = hit.y;
    _dragStartScale = hit.scale;
    _dragStartRot = hit.rotation;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final o = _drag;
    if (o == null || _canvas.isEmpty) return;
    ed.live(() {
      final delta = d.localFocalPoint - _dragStartPos;
      var nx = _dragStartX + delta.dx / _canvas.width;
      var ny = _dragStartY + delta.dy / _canvas.height;
      // Ímã no centro.
      if ((nx - 0.5).abs() < 0.015) nx = 0.5;
      if ((ny - 0.5).abs() < 0.015) ny = 0.5;
      o.x = nx.clamp(-0.2, 1.2);
      o.y = ny.clamp(-0.2, 1.2);
      if (d.pointerCount > 1) {
        o.scale = (_dragStartScale * d.scale).clamp(0.2, 8.0);
        var r = _dragStartRot + d.rotation * 180 / math.pi;
        for (final snap in [0.0, 90.0, -90.0, 180.0, -180.0]) {
          if ((r - snap).abs() < 4) r = snap;
        }
        o.rotation = r;
      }
    });
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_drag != null) ed.endLive();
    _drag = null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([ed, widget.engine, ed.clock]),
      builder: (context, _) {
        final p = ed.project;
        return Center(
          child: AspectRatio(
            aspectRatio: p.aspectRatio,
            child: LayoutBuilder(builder: (context, box) {
              _canvas = Size(box.maxWidth, box.maxHeight);
              return ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: _onTapUp,
                  onScaleStart: _onScaleStart,
                  onScaleUpdate: _onScaleUpdate,
                  onScaleEnd: _onScaleEnd,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: Color(p.bgColor)),
                      _clipLayer(_canvas),
                      _transitionLayer(),
                      IgnorePointer(
                        child: CustomPaint(
                          painter: OverlaysPainter(p.overlays, ed.position,
                              ed.selKind == SelKind.overlay ? ed.selId : null, ed.revision),
                        ),
                      ),
                      if (p.clips.isEmpty && p.overlays.isEmpty)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Toque em Importar para começar',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white70),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }

  Widget _transitionLayer() {
    final eng = widget.engine;
    final c = eng.currentClip;
    final i = eng.currentIndex;
    if (c == null || i < 0) return const SizedBox.shrink();
    final clips = ed.project.clips;
    final local = eng.currentLocal;
    double a = 0;
    Color col = Colors.black;
    if (i > 0 && c.transition != TransitionKind.none) {
      final td = (c.transitionDuration / 2).clamp(0.05, c.duration / 2);
      if (local < td) {
        a = 1 - local / td;
        col = c.transition == TransitionKind.white ? Colors.white : Colors.black;
      }
    }
    if (i + 1 < clips.length) {
      final n = clips[i + 1];
      if (n.transition != TransitionKind.none) {
        final td = (n.transitionDuration / 2).clamp(0.05, c.duration / 2);
        if (local > c.duration - td) {
          a = math.max(a, (local - (c.duration - td)) / td);
          col = n.transition == TransitionKind.white ? Colors.white : Colors.black;
        }
      }
    }
    if (a <= 0.001) return const SizedBox.shrink();
    return IgnorePointer(child: ColoredBox(color: col.withValues(alpha: a.clamp(0.0, 1.0))));
  }

  Widget _clipLayer(Size canvas) {
    final c = widget.engine.currentClip;
    if (c == null) return const SizedBox.shrink();
    if (c.kind == ClipKind.color) return ColoredBox(color: Color(c.color));

    Widget media;
    final double mw = math.max(1, c.width).toDouble();
    final double mh = math.max(1, c.height).toDouble();
    if (c.kind == ClipKind.image) {
      media = Image.file(File(Store.abs(c.path)), fit: BoxFit.fill, gaplessPlayback: true);
    } else {
      final ctrl = widget.engine.controllerFor(c);
      if (ctrl != null) {
        media = VideoPlayer(ctrl);
      } else {
        final m = ed.mediaOf(c);
        media = m != null && m.thumbPath.isNotEmpty
            ? Image.file(File(Store.abs(m.thumbPath)), fit: BoxFit.fill, gaplessPlayback: true)
            : const ColoredBox(color: Colors.black);
      }
    }
    Widget sized = SizedBox(width: mw, height: mh, child: media);
    if (c.rotation % 360 != 0) {
      sized = RotatedBox(quarterTurns: (c.rotation ~/ 90) % 4, child: sized);
    }
    if (c.flipH || c.flipV) {
      sized = Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(c.flipH ? -1 : 1, c.flipV ? -1 : 1, 1),
        child: sized,
      );
    }
    Widget styled(Widget w, {bool extraBlur = false}) {
      Widget out = w;
      if (hasColorWork(c)) {
        out = ColorFiltered(colorFilter: ColorFilter.matrix(previewMatrix(c)), child: out);
      }
      final sigma = c.blur * 0.02 * canvas.height + (extraBlur ? 0.03 * canvas.height : 0);
      if (sigma > 0.3) {
        out = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp),
            child: out);
      }
      return out;
    }

    Widget zoomed(Widget w) => c.zoom > 1.001
        ? ClipRect(child: Transform.scale(scale: c.zoom, child: w))
        : w;

    Widget layer;
    switch (c.fit) {
      case FitMode.fill:
        layer = styled(zoomed(FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: sized)));
      case FitMode.fit:
        layer = Center(child: styled(zoomed(FittedBox(fit: BoxFit.contain, child: sized))));
      case FitMode.blur:
        layer = Stack(fit: StackFit.expand, children: [
          ColorFiltered(
            colorFilter: const ColorFilter.mode(Color(0x22000000), BlendMode.darken),
            child: styled(FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: sized),
                extraBlur: true),
          ),
          Center(child: styled(zoomed(FittedBox(fit: BoxFit.contain, child: sized)))),
        ]);
    }
    if (c.vignette) {
      layer = Stack(fit: StackFit.expand, children: [
        layer,
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: 0.85,
                colors: [Colors.transparent, Color(0x99000000)],
                stops: [0.55, 1],
              ),
            ),
          ),
        ),
      ]);
    }
    return layer;
  }
}
