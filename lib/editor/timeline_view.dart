import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../models/project.dart';
import '../services/storage.dart';
import '../theme.dart';
import 'editor_controller.dart';
import 'preview_engine.dart';

const _rulerH = 22.0;
const _mainH = 58.0;
const _ovH = 28.0;
const _auH = 34.0;
const _gap = 6.0;

String fmtTime(double s, {bool tenths = false}) {
  if (s.isNaN || s < 0) s = 0;
  final m = s ~/ 60;
  final sec = s - m * 60;
  if (tenths) {
    return '$m:${sec.floor().toString().padLeft(2, '0')}.${((sec - sec.floor()) * 10).floor()}';
  }
  return '$m:${sec.floor().toString().padLeft(2, '0')}';
}

/// Timeline com cursor fixo no meio, como nos editores de celular.
class TimelineView extends StatefulWidget {
  const TimelineView({
    super.key,
    required this.ed,
    required this.engine,
    required this.onAddMedia,
    required this.onAddAudio,
    required this.onTransition,
  });

  final EditorController ed;
  final PreviewEngine engine;
  final VoidCallback onAddMedia;
  final VoidCallback onAddAudio;
  final void Function(int clipIndex) onTransition;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView> {
  final _scroll = ScrollController();
  bool _userScrolling = false;
  bool _programmatic = false;

  // Pinça para zoom.
  final Map<int, Offset> _pointers = {};
  double? _pinchStartDist;
  double _pinchStartPps = 64;

  EditorController get ed => widget.ed;

  @override
  void initState() {
    super.initState();
    ed.clock.addListener(_follow);
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    ed.clock.removeListener(_follow);
    _scroll.dispose();
    super.dispose();
  }

  void _follow() {
    if (_userScrolling || !_scroll.hasClients) return;
    final target = ed.position * ed.pps;
    if ((_scroll.offset - target).abs() < 0.5) return;
    _programmatic = true;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
    _programmatic = false;
  }

  void _onScroll() {
    if (_programmatic || !_userScrolling) return;
    ed.position = _scroll.offset / ed.pps;
    widget.engine.sync();
  }

  bool _onNotification(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _userScrolling = true;
      if (ed.playing) widget.engine.pause();
    } else if (n is ScrollEndNotification) {
      if (_userScrolling) {
        _userScrolling = false;
        widget.engine.sync(force: true);
      }
    }
    return false;
  }

  void _pointerDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2) {
      final p = _pointers.values.toList();
      _pinchStartDist = (p[0] - p[1]).distance;
      _pinchStartPps = ed.pps;
    }
  }

  void _pointerMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2 && _pinchStartDist != null && _pinchStartDist! > 10) {
      final p = _pointers.values.toList();
      final d = (p[0] - p[1]).distance;
      final next = (_pinchStartPps * d / _pinchStartDist!).clamp(8.0, 480.0);
      if ((next - ed.pps).abs() > 0.5) {
        ed.pps = next;
        setState(() {});
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_scroll.hasClients) return;
          _programmatic = true;
          _scroll.jumpTo((ed.position * ed.pps).clamp(0.0, _scroll.position.maxScrollExtent));
          _programmatic = false;
        });
      }
    }
  }

  void _pointerUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length < 2) _pinchStartDist = null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ed,
      builder: (context, _) {
        return LayoutBuilder(builder: (context, box) {
          final half = box.maxWidth / 2;
          final p = ed.project;
          final total = math.max(p.duration, 0.0);
          final pps = ed.pps;
          final ovLanes = EditorController.lanes<OverlayItem>(
              p.overlays, (o) => o.start, (o) => o.end);
          final auLanes = EditorController.lanes<AudioTrack>(
              p.audios, (a) => a.start, (a) => a.end);
          final nOv = p.overlays.isEmpty ? 0 : ovLanes.reduce(math.max) + 1;
          final nAu = p.audios.isEmpty ? 1 : auLanes.reduce(math.max) + 2;
          final ovTop = _rulerH + _mainH + _gap;
          final auTop = ovTop + nOv * (_ovH + 4) + (nOv > 0 ? _gap : 0);
          final height = auTop + nAu * (_auH + 4) + 8;
          final contentW = total * pps + box.maxWidth;
          final dark = Theme.of(context).brightness == Brightness.dark;

          final children = <Widget>[
            Positioned(
              left: 0,
              top: 0,
              width: contentW,
              height: height,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => ed.clearSelection(),
              ),
            ),
            Positioned(
              left: half,
              top: 0,
              height: _rulerH,
              width: total * pps + 1,
              child: CustomPaint(painter: _RulerPainter(pps, total, dark)),
            ),
          ];

          // Trilha principal
          final starts = p.clipStarts();
          for (var i = 0; i < p.clips.length; i++) {
            final c = p.clips[i];
            children.add(Positioned(
              left: half + starts[i] * pps,
              top: _rulerH,
              width: math.max(2, c.duration * pps),
              height: _mainH,
              child: _ClipBox(ed: ed, clip: c, index: i),
            ));
          }
          // Botões de transição entre clipes
          for (var i = 1; i < p.clips.length; i++) {
            final c = p.clips[i];
            final x = half + starts[i] * pps;
            children.add(Positioned(
              left: x - 13,
              top: _rulerH + _mainH / 2 - 13,
              width: 26,
              height: 26,
              child: _JunctionButton(
                active: c.transition != TransitionKind.none,
                onTap: () => widget.onTransition(i),
              ),
            ));
          }
          // Botão + no fim da trilha
          children.add(Positioned(
            left: half + total * pps + 10,
            top: _rulerH + 7,
            width: 44,
            height: 44,
            child: Material(
              color: Kc.accent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: widget.onAddMedia,
                child: const Icon(Symbols.add_rounded, color: Kc.ink, weight: 700),
              ),
            ),
          ));

          // Textos e figurinhas
          for (var i = 0; i < p.overlays.length; i++) {
            final o = p.overlays[i];
            children.add(Positioned(
              left: half + o.start * pps,
              top: ovTop + ovLanes[i] * (_ovH + 4),
              width: math.max(8, o.duration * pps),
              height: _ovH,
              child: _BarItem(
                ed: ed,
                id: o.id,
                kind: SelKind.overlay,
                label: o.kind == OverlayKind.sticker
                    ? o.text
                    : o.text.replaceAll('\n', ' '),
                icon: switch (o.kind) {
                  OverlayKind.text => Symbols.title_rounded,
                  OverlayKind.caption => Symbols.subtitles_rounded,
                  OverlayKind.sticker => Symbols.add_reaction_rounded,
                },
                color: switch (o.kind) {
                  OverlayKind.text => const Color(0xFFFFE680),
                  OverlayKind.caption => const Color(0xFFBFD7FF),
                  OverlayKind.sticker => const Color(0xFFFFC7DE),
                },
                start: () => o.start,
                end: () => o.end,
                onMove: (dt) {
                  final len = o.duration;
                  o.start = math.max(0, o.start + dt);
                  o.end = o.start + len;
                },
                onTrimStart: (dt) =>
                    o.start = (o.start + dt).clamp(0.0, o.end - 0.2),
                onTrimEnd: (dt) =>
                    o.end = math.max(o.start + 0.2, o.end + dt),
              ),
            ));
          }

          // Áudios
          for (var i = 0; i < p.audios.length; i++) {
            final a = p.audios[i];
            children.add(Positioned(
              left: half + a.start * pps,
              top: auTop + auLanes[i] * (_auH + 4),
              width: math.max(8, a.duration * pps),
              height: _auH,
              child: _BarItem(
                ed: ed,
                id: a.id,
                kind: SelKind.audio,
                label: a.name,
                icon: switch (a.kind) {
                  AudioKind.voice => Symbols.mic_rounded,
                  AudioKind.extracted => Symbols.graphic_eq_rounded,
                  _ => Symbols.music_note_rounded,
                },
                color: const Color(0xFFB9EBC4),
                wave: a.wavePath.isEmpty
                    ? null
                    : _Wave(path: a.wavePath, srcDuration: a.srcDuration, inPoint: a.inPoint, pps: pps),
                start: () => a.start,
                end: () => a.end,
                onMove: (dt) => a.start = math.max(0, a.start + dt),
                onTrimStart: (dt) {
                  final nd = dt.clamp(-a.inPoint, a.duration - 0.2);
                  a.inPoint += nd;
                  a.start += nd;
                  if (a.start < 0) {
                    a.inPoint -= a.start;
                    a.start = 0;
                  }
                  widget.engine.resetAudio(a.id);
                },
                onTrimEnd: (dt) {
                  a.outPoint = (a.outPoint + dt).clamp(a.inPoint + 0.2, a.srcDuration);
                },
              ),
            ));
          }
          // Linha para adicionar áudio
          final addAudioLane = p.audios.isEmpty ? 0 : auLanes.reduce(math.max) + 1;
          children.add(Positioned(
            left: half,
            top: auTop + addAudioLane * (_auH + 4),
            height: _auH,
            child: _AddRow(onTap: widget.onAddAudio),
          ));

          return Listener(
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: _pointerUp,
            child: Stack(
              children: [
                NotificationListener<ScrollNotification>(
                  onNotification: _onNotification,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.vertical,
                    child: SizedBox(
                      height: math.max(height, box.maxHeight),
                      child: SingleChildScrollView(
                        controller: _scroll,
                        scrollDirection: Axis.horizontal,
                        physics: const ClampingScrollPhysics(),
                        child: SizedBox(
                          width: contentW,
                          height: math.max(height, box.maxHeight),
                          child: Stack(clipBehavior: Clip.none, children: children),
                        ),
                      ),
                    ),
                  ),
                ),
                // Cursor fixo
                Positioned(
                  left: half - 1,
                  top: 0,
                  bottom: 0,
                  width: 2,
                  child: IgnorePointer(
                    child: Container(color: dark ? Colors.white : Kc.ink),
                  ),
                ),
                Positioned(
                  left: half - 6,
                  top: 0,
                  width: 12,
                  height: 12,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Kc.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: dark ? Colors.white : Kc.ink, width: 2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        });
      },
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.pps, this.total, this.dark);
  final double pps;
  final double total;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    // Escolhe um intervalo que deixa os números legíveis.
    const steps = [0.5, 1.0, 2.0, 5.0, 10.0, 15.0, 30.0, 60.0, 120.0];
    var step = steps.last;
    for (final s in steps) {
      if (s * pps >= 56) {
        step = s;
        break;
      }
    }
    final tick = Paint()
      ..color = (dark ? Colors.white : Kc.ink).withValues(alpha: 0.25)
      ..strokeWidth = 1;
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (double t = 0; t <= total + 0.001; t += step) {
      final x = t * pps;
      canvas.drawLine(Offset(x, size.height - 6), Offset(x, size.height), tick);
      tp.text = TextSpan(
        text: fmtTime(t),
        style: TextStyle(
          fontFamily: 'Nunito',
          fontVariations: wght(800),
          fontSize: 10,
          color: Kc.muted,
        ),
      );
      tp.layout();
      tp.paint(canvas, Offset(x + 3, 2));
      final half = t + step / 2;
      if (half < total) {
        final hx = half * pps;
        canvas.drawLine(Offset(hx, size.height - 3), Offset(hx, size.height), tick);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) =>
      old.pps != pps || old.total != total || old.dark != dark;
}

class _JunctionButton extends StatelessWidget {
  const _JunctionButton({required this.active, required this.onTap});
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? Kc.accent : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Kc.ink, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Icon(
          active ? Symbols.join_inner_rounded : Symbols.add_rounded,
          size: 16,
          color: Kc.ink,
          weight: 700,
        ),
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  const _AddRow({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: dark ? Kc.darkLine : Kc.line,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Symbols.music_note_rounded, size: 16, color: Kc.muted),
              const SizedBox(width: 6),
              Text('Adicionar áudio', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Kc.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Clipe da trilha principal com miniaturas e alças de corte.
class _ClipBox extends StatelessWidget {
  const _ClipBox({required this.ed, required this.clip, required this.index});
  final EditorController ed;
  final VClip clip;
  final int index;

  @override
  Widget build(BuildContext context) {
    final selected = ed.selKind == SelKind.clip && ed.selId == clip.id;
    final pps = ed.pps;
    final c = clip;
    final w = c.duration * pps;
    Widget content;
    if (c.kind == ClipKind.color) {
      content = ColoredBox(color: Color(c.color));
    } else {
      content = _Filmstrip(ed: ed, clip: c, width: w);
    }
    return GestureDetector(
      key: ValueKey('clip-${c.id}'),
      onTap: () {
        HapticFeedback.selectionClick();
        if (selected) {
          ed.clearSelection();
        } else {
          ed.select(SelKind.clip, c.id);
        }
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: selected ? Kc.accent : Colors.transparent, width: 3),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(selected ? 7 : 10),
                child: content,
              ),
            ),
          ),
          // Selos de informação
          Positioned(
            left: 6,
            bottom: 4,
            child: IgnorePointer(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (w > 60) _Chip(text: fmtTime(c.duration, tenths: true)),
                  if ((c.speed - 1).abs() > 0.01 && w > 110)
                    _Chip(text: '${c.speed.toStringAsFixed(c.speed < 1 ? 2 : 1)}x'),
                  if (c.muted && w > 140) const _Chip(icon: Symbols.volume_off_rounded),
                  if (c.filter != 'none' && w > 170) const _Chip(icon: Symbols.auto_awesome_rounded),
                ],
              ),
            ),
          ),
          if (selected) ...[
            Positioned(
              left: -10,
              top: 0,
              bottom: 0,
              width: 22,
              child: _TrimHandle(
                left: true,
                onStart: ed.beginLive,
                onDrag: (dx) => ed.live(() {
                  final ds = dx / pps * c.speed;
                  if (c.kind == ClipKind.video) {
                    c.inPoint = (c.inPoint + ds).clamp(0.0, c.outPoint - 0.1 * c.speed);
                  } else {
                    c.outPoint = math.max(0.2, c.outPoint - ds);
                  }
                }),
                onEnd: ed.endLive,
              ),
            ),
            Positioned(
              right: -10,
              top: 0,
              bottom: 0,
              width: 22,
              child: _TrimHandle(
                left: false,
                onStart: ed.beginLive,
                onDrag: (dx) => ed.live(() {
                  final ds = dx / pps * c.speed;
                  if (c.kind == ClipKind.video) {
                    c.outPoint = (c.outPoint + ds).clamp(c.inPoint + 0.1 * c.speed, c.srcDuration);
                  } else {
                    c.outPoint = math.max(0.2, c.outPoint + ds);
                  }
                }),
                onEnd: ed.endLive,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({this.text, this.icon});
  final String? text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xAA101514),
        borderRadius: BorderRadius.circular(6),
      ),
      child: icon != null
          ? Icon(icon, size: 11, color: Colors.white)
          : Text(text!,
              style: TextStyle(
                  fontFamily: 'Nunito',
                  fontVariations: wght(800),
                  fontSize: 10,
                  color: Colors.white)),
    );
  }
}

class _TrimHandle extends StatelessWidget {
  const _TrimHandle({
    required this.left,
    required this.onStart,
    required this.onDrag,
    required this.onEnd,
  });
  final bool left;
  final VoidCallback onStart;
  final void Function(double dx) onDrag;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => onStart(),
      onHorizontalDragUpdate: (d) => onDrag(d.delta.dx),
      onHorizontalDragEnd: (_) => onEnd(),
      onHorizontalDragCancel: onEnd,
      child: Center(
        child: Container(
          width: 14,
          decoration: BoxDecoration(
            color: Kc.accent,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: Kc.ink, width: 1.2),
          ),
          child: Icon(
            left ? Symbols.chevron_left_rounded : Symbols.chevron_right_rounded,
            size: 14,
            color: Kc.ink,
            weight: 800,
          ),
        ),
      ),
    );
  }
}

class _Filmstrip extends StatelessWidget {
  const _Filmstrip({required this.ed, required this.clip, required this.width});
  final EditorController ed;
  final VClip clip;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = clip;
    final m = ed.mediaOf(c);
    const tileW = 44.0;
    final n = math.max(1, math.min(160, (width / tileW).ceil()));
    String? frameFor(int k) {
      if (m == null) return null;
      if (c.kind == ClipKind.image) return m.path;
      if (m.stripCount > 0 && m.stripDir.isNotEmpty && m.duration > 0) {
        final tl = (k + 0.5) * tileW / ed.pps;
        final src = c.inPoint + tl * c.speed;
        final idx = (src / m.duration * m.stripCount).floor().clamp(0, m.stripCount - 1);
        return '${m.stripDir}/f_$idx.jpg';
      }
      return m.thumbPath.isEmpty ? null : m.thumbPath;
    }

    return ColoredBox(
      color: const Color(0xFF2A2F2E),
      child: OverflowBox(
        alignment: Alignment.centerLeft,
        maxWidth: double.infinity,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(n, (k) {
            final f = frameFor(k);
            return SizedBox(
              width: tileW,
              height: _mainH,
              child: f == null
                  ? const SizedBox.shrink()
                  : Image.file(
                      File(Store.abs(f)),
                      fit: BoxFit.cover,
                      cacheWidth: 96,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
            );
          }),
        ),
      ),
    );
  }
}

class _Wave {
  const _Wave({required this.path, required this.srcDuration, required this.inPoint, required this.pps});
  final String path;
  final double srcDuration;
  final double inPoint;
  final double pps;
}

/// Barra de texto, figurinha ou áudio na timeline.
class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.ed,
    required this.id,
    required this.kind,
    required this.label,
    required this.icon,
    required this.color,
    required this.start,
    required this.end,
    required this.onMove,
    required this.onTrimStart,
    required this.onTrimEnd,
    this.wave,
  });

  final EditorController ed;
  final String id;
  final SelKind kind;
  final String label;
  final IconData icon;
  final Color color;
  final double Function() start;
  final double Function() end;
  final void Function(double dt) onMove;
  final void Function(double dt) onTrimStart;
  final void Function(double dt) onTrimEnd;
  final _Wave? wave;

  @override
  Widget build(BuildContext context) {
    final selected = ed.selKind == kind && ed.selId == id;
    final pps = ed.pps;
    Widget body = Row(
      children: [
        const SizedBox(width: 6),
        Icon(icon, size: 14, color: Kc.ink),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.clip,
            style: TextStyle(
                fontFamily: 'Nunito',
                fontVariations: wght(800),
                fontSize: 11,
                color: Kc.ink),
          ),
        ),
      ],
    );
    final wv = wave;
    if (wv != null) {
      body = Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            child: OverflowBox(
              alignment: Alignment.centerLeft,
              maxWidth: double.infinity,
              child: Transform.translate(
                offset: Offset(-wv.inPoint * pps, 0),
                child: SizedBox(
                  width: math.max(1, wv.srcDuration * pps),
                  height: _auH,
                  child: Image.file(
                    File(Store.abs(wv.path)),
                    fit: BoxFit.fill,
                    color: const Color(0x55101514),
                    colorBlendMode: BlendMode.srcIn,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
          body,
        ],
      );
    }
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        if (selected) {
          ed.clearSelection();
        } else {
          ed.select(kind, id);
        }
      },
      onHorizontalDragStart: selected ? (_) => ed.beginLive() : null,
      onHorizontalDragUpdate: selected ? (d) => ed.live(() => onMove(d.delta.dx / pps)) : null,
      onHorizontalDragEnd: selected ? (_) => ed.endLive() : null,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: selected ? Kc.ink : Colors.transparent, width: 2),
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(7), child: body),
            ),
          ),
          if (selected) ...[
            Positioned(
              left: -10,
              top: 0,
              bottom: 0,
              width: 20,
              child: _TrimHandle(
                left: true,
                onStart: ed.beginLive,
                onDrag: (dx) => ed.live(() => onTrimStart(dx / pps)),
                onEnd: ed.endLive,
              ),
            ),
            Positioned(
              right: -10,
              top: 0,
              bottom: 0,
              width: 20,
              child: _TrimHandle(
                left: false,
                onStart: ed.beginLive,
                onDrag: (dx) => ed.live(() => onTrimEnd(dx / pps)),
                onEnd: ed.endLive,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
