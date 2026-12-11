import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/project.dart';
import '../theme.dart';

/// Desenha textos, legendas e figurinhas do mesmo jeito na prévia e na
/// exportação, para o vídeo final ficar igual ao que aparece na tela.
class OverlayLayout {
  OverlayLayout(this.fill, this.stroke, this.box, this.fontPx);
  final TextPainter fill;
  final TextPainter? stroke;

  /// Tamanho do bloco (com fundo) antes de girar e escalar.
  final Size box;
  final double fontPx;
}

TextAlign _align(String a) => switch (a) {
      'left' => TextAlign.left,
      'right' => TextAlign.right,
      _ => TextAlign.center,
    };

OverlayLayout layoutOverlay(OverlayItem o, Size canvas) {
  final fontPx = math.max(4.0, o.fontSize * canvas.height);
  final isSticker = o.kind == OverlayKind.sticker;
  final family = isSticker ? null : o.font;
  final variations = isSticker ? null : fontVariationFor(o.font);
  final shadows = o.shadow && !isSticker
      ? [
          Shadow(
              blurRadius: fontPx * 0.14,
              color: const Color(0x88000000),
              offset: Offset(0, fontPx * 0.04)),
        ]
      : null;
  final base = TextStyle(
    fontFamily: family,
    fontVariations: variations,
    fontSize: fontPx,
    height: 1.15,
    color: Color(o.color),
    shadows: shadows,
  );
  final maxW = math.max(10.0, canvas.width * 0.92 / math.max(0.2, o.scale));
  final fill = TextPainter(
    text: TextSpan(text: o.text, style: base),
    textAlign: _align(o.align),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxW);
  TextPainter? stroke;
  if (o.strokeWidth > 0 && !isSticker) {
    stroke = TextPainter(
      text: TextSpan(
        text: o.text,
        style: base.copyWith(
          color: null,
          shadows: null,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = fontPx * 0.16 * o.strokeWidth
            ..color = Color(o.strokeColor),
        ),
      ),
      textAlign: _align(o.align),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxW);
  }
  final hasBg = (o.bgColor >> 24) & 0xFF > 0;
  final padX = hasBg ? fontPx * 0.42 : fontPx * 0.08;
  final padY = hasBg ? fontPx * 0.2 : fontPx * 0.04;
  final box = Size(fill.width + padX * 2, fill.height + padY * 2);
  return OverlayLayout(fill, stroke, box, fontPx);
}

/// Opacidade do item no tempo [t], com entrada e saída suaves.
double overlayAlphaAt(OverlayItem o, double t) {
  if (t < o.start || t > o.end) return 0;
  double a = o.opacity;
  if (o.fadeIn > 0 && t < o.start + o.fadeIn) {
    a *= ((t - o.start) / o.fadeIn).clamp(0.0, 1.0);
  }
  if (o.fadeOut > 0 && t > o.end - o.fadeOut) {
    a *= ((o.end - t) / o.fadeOut).clamp(0.0, 1.0);
  }
  return a;
}

void paintOverlay(Canvas canvas, Size size, OverlayItem o, {double alpha = 1}) {
  if (alpha <= 0.001 || o.text.trim().isEmpty) return;
  final l = layoutOverlay(o, size);
  final cx = o.x * size.width;
  final cy = o.y * size.height;
  canvas.save();
  canvas.translate(cx, cy);
  canvas.rotate(o.rotation * math.pi / 180);
  canvas.scale(o.scale);
  canvas.translate(-l.box.width / 2, -l.box.height / 2);
  final useLayer = alpha < 0.999;
  if (useLayer) {
    canvas.saveLayer(
      Rect.fromLTWH(-l.fontPx, -l.fontPx, l.box.width + l.fontPx * 2,
          l.box.height + l.fontPx * 2),
      Paint()..color = Color.fromRGBO(0, 0, 0, alpha),
    );
  }
  final hasBg = (o.bgColor >> 24) & 0xFF > 0;
  if (hasBg) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Offset.zero & l.box, Radius.circular(l.fontPx * 0.35)),
      Paint()..color = Color(o.bgColor),
    );
  }
  final off = Offset((l.box.width - l.fill.width) / 2,
      (l.box.height - l.fill.height) / 2);
  l.stroke?.paint(canvas, off);
  l.fill.paint(canvas, off);
  if (useLayer) canvas.restore();
  canvas.restore();
}

/// Retângulo girado do item, usado para tocar e arrastar na prévia.
bool overlayHit(OverlayItem o, Size size, Offset p) {
  final l = layoutOverlay(o, size);
  final c = Offset(o.x * size.width, o.y * size.height);
  final a = -o.rotation * math.pi / 180;
  final d = p - c;
  final rx = d.dx * math.cos(a) - d.dy * math.sin(a);
  final ry = d.dx * math.sin(a) + d.dy * math.cos(a);
  final hw = l.box.width * o.scale / 2 + 12;
  final hh = l.box.height * o.scale / 2 + 12;
  return rx.abs() <= hw && ry.abs() <= hh;
}

Size overlayScreenBox(OverlayItem o, Size size) {
  final l = layoutOverlay(o, size);
  return Size(l.box.width * o.scale, l.box.height * o.scale);
}

/// Gera um PNG transparente do tamanho do vídeo com o item desenhado.
Future<bool> renderOverlayPng(OverlayItem o, int w, int h, String out) async {
  try {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    // A transparência e os fades são aplicados pelo FFmpeg.
    paintOverlay(canvas, Size(w.toDouble(), h.toDouble()), o,
        alpha: o.opacity.clamp(0.0, 1.0));
    final pic = rec.endRecording();
    final img = await pic.toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    pic.dispose();
    if (data == null) return false;
    await File(out).writeAsBytes(data.buffer.asUint8List(), flush: true);
    return true;
  } catch (_) {
    return false;
  }
}

/// Painter da camada de textos da prévia.
class OverlaysPainter extends CustomPainter {
  OverlaysPainter(this.items, this.time, this.selectedId, this.repaintKey);
  final List<OverlayItem> items;
  final double time;
  final String? selectedId;
  final int repaintKey;

  @override
  void paint(Canvas canvas, Size size) {
    for (final o in items) {
      final a = overlayAlphaAt(o, time);
      if (a <= 0) continue;
      paintOverlay(canvas, size, o, alpha: a);
    }
    for (final o in items) {
      if (o.id != selectedId) continue;
      if (time < o.start || time > o.end) continue;
      final l = layoutOverlay(o, size);
      canvas.save();
      canvas.translate(o.x * size.width, o.y * size.height);
      canvas.rotate(o.rotation * math.pi / 180);
      final w = l.box.width * o.scale + 12, h = l.box.height * o.scale + 12;
      final r = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: w, height: h),
          const Radius.circular(10));
      canvas.drawRRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Kc.accent);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant OverlaysPainter old) =>
      old.time != time ||
      old.selectedId != selectedId ||
      old.repaintKey != repaintKey ||
      old.items != items;
}
