import 'dart:io';
import 'dart:ui' as ui;

import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';

import '../models/project.dart';
import 'storage.dart';

const _imageExt = {'jpg', 'jpeg', 'png', 'webp', 'heic', 'heif', 'bmp', 'gif'};
const _audioExt = {'mp3', 'm4a', 'aac', 'wav', 'ogg', 'oga', 'opus', 'flac', 'amr', 'wma'};

String extOf(String path) {
  final i = path.lastIndexOf('.');
  if (i < 0) return '';
  return path.substring(i + 1).toLowerCase();
}

String baseName(String path) {
  final i = path.lastIndexOf('/');
  return i < 0 ? path : path.substring(i + 1);
}

String guessKind(String path) {
  final e = extOf(path);
  if (_imageExt.contains(e)) return 'image';
  if (_audioExt.contains(e)) return 'audio';
  return 'video';
}

class ProbeResult {
  ProbeResult({
    required this.duration,
    required this.width,
    required this.height,
    required this.hasAudio,
    required this.hasVideo,
  });
  final double duration;
  final int width;
  final int height;
  final bool hasAudio;
  final bool hasVideo;
}

Future<bool> runFfmpeg(List<String> args) async {
  final s = await FFmpegKit.executeWithArguments(args);
  final rc = await s.getReturnCode();
  return ReturnCode.isSuccess(rc);
}

class Media {
  Media._();

  static Future<ProbeResult?> probe(String path) async {
    try {
      final session = await FFprobeKit.getMediaInformation(path);
      final info = session.getMediaInformation();
      if (info == null) return null;
      final dur = double.tryParse(info.getDuration() ?? '') ?? 0;
      int w = 0, h = 0;
      bool hasA = false, hasV = false;
      for (final s in info.getStreams()) {
        final t = s.getType();
        if (t == 'audio') hasA = true;
        if (t == 'video' && !hasV) {
          final props = s.getAllProperties() ?? {};
          // Capas embutidas em músicas também aparecem como vídeo.
          final disp = props['disposition'];
          if (disp is Map && disp['attached_pic'] == 1) continue;
          hasV = true;
          w = s.getWidth() ?? 0;
          h = s.getHeight() ?? 0;
          int rot = 0;
          final tags = s.getTags();
          if (tags != null && tags['rotate'] != null) {
            rot = int.tryParse('${tags['rotate']}') ?? 0;
          }
          final side = props['side_data_list'];
          if (side is List) {
            for (final d in side) {
              if (d is Map && d['rotation'] != null) {
                rot = (d['rotation'] as num).toInt();
              }
            }
          }
          if (rot.abs() % 180 == 90) {
            final t2 = w;
            w = h;
            h = t2;
          }
        }
      }
      return ProbeResult(
          duration: dur, width: w, height: h, hasAudio: hasA, hasVideo: hasV);
    } catch (_) {
      return null;
    }
  }

  /// Copia o arquivo escolhido para a pasta do projeto e lê as informações.
  static Future<MediaItem?> importFile(
      String projectId, String srcPath, String displayName,
      {String? forceKind}) async {
    final kind = forceKind ?? guessKind(displayName.isNotEmpty ? displayName : srcPath);
    final dir = await Store.mediaDir(projectId);
    final id = newId();
    if (kind == 'image') {
      final out = '$dir/$id.png';
      final ok = await _normalizeImage(srcPath, out);
      if (!ok) return null;
      final img = await _imageSize(out);
      final m = MediaItem(
        id: id,
        path: Store.rel(out),
        name: displayName,
        kind: 'image',
        duration: 3,
        width: img.$1,
        height: img.$2,
        thumbPath: Store.rel(out),
      );
      return m;
    }
    var ext = extOf(srcPath);
    if (ext.isEmpty) ext = kind == 'audio' ? 'm4a' : 'mp4';
    final dest = '$dir/$id.$ext';
    await File(srcPath).copy(dest);
    final info = await probe(dest);
    if (info == null || info.duration <= 0.05) {
      await File(dest).delete().catchError((_) => File(dest));
      return null;
    }
    final realKind = kind == 'audio' || !info.hasVideo ? 'audio' : 'video';
    final m = MediaItem(
      id: id,
      path: Store.rel(dest),
      name: displayName,
      kind: realKind,
      duration: info.duration,
      width: info.width,
      height: info.height,
      hasAudio: info.hasAudio,
    );
    if (realKind == 'video') {
      final cache = await Store.cacheDir(projectId);
      final thumb = '$cache/${id}_thumb.jpg';
      if (await frameAt(dest, info.duration * 0.1, thumb, width: 360)) {
        m.thumbPath = Store.rel(thumb);
      }
    }
    return m;
  }

  /// Gera os quadros da faixa de miniaturas (pode demorar um pouco).
  static Future<void> buildStrip(String projectId, MediaItem m) async {
    if (m.kind != 'video' || m.stripCount > 0) return;
    final cache = await Store.cacheDir(projectId);
    final dir = Directory('$cache/${m.id}_strip');
    await dir.create(recursive: true);
    final count = (m.duration / 1.5).clamp(4, 24).round();
    final src = Store.abs(m.path);
    int made = 0;
    for (var i = 0; i < count; i++) {
      final t = m.duration * (i + 0.5) / count;
      final ok = await frameAt(src, t, '${dir.path}/f_$i.jpg', width: 120, quality: 8);
      if (!ok) break;
      made++;
    }
    if (made > 0) {
      m.stripDir = Store.rel(dir.path);
      m.stripCount = made;
    }
  }

  static Future<bool> frameAt(String src, double t, String out,
      {int width = 240, int quality = 4}) async {
    return runFfmpeg([
      '-y',
      '-ss',
      t.toStringAsFixed(3),
      '-i',
      src,
      '-frames:v',
      '1',
      '-vf',
      'scale=$width:-2',
      '-q:v',
      '$quality',
      out,
    ]);
  }

  /// Quadro em tamanho cheio (para "congelar quadro").
  static Future<bool> fullFrameAt(String src, double t, String out) async {
    return runFfmpeg([
      '-y',
      '-ss',
      t.toStringAsFixed(3),
      '-i',
      src,
      '-frames:v',
      '1',
      out,
    ]);
  }

  static Future<String> waveform(String projectId, String src) async {
    final cache = await Store.cacheDir(projectId);
    final out = '$cache/${newId()}_wave.png';
    final ok = await runFfmpeg([
      '-y',
      '-i',
      src,
      '-filter_complex',
      'aformat=channel_layouts=mono,showwavespic=s=1200x120:colors=white',
      '-frames:v',
      '1',
      out,
    ]);
    return ok ? Store.rel(out) : '';
  }

  static Future<bool> _normalizeImage(String src, String out) async {
    try {
      final bytes = await File(src).readAsBytes();
      final probe = await ui.instantiateImageCodec(bytes);
      final first = await probe.getNextFrame();
      final w = first.image.width, h = first.image.height;
      first.image.dispose();
      probe.dispose();
      // Limita o maior lado em 2560 px para não pesar na exportação.
      const maxSide = 2560;
      int? tw, th;
      if (w >= h && w > maxSide) tw = maxSide;
      if (h > w && h > maxSide) th = maxSide;
      final codec = await ui.instantiateImageCodec(bytes,
          targetWidth: tw, targetHeight: th);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      if (data == null) return false;
      await File(out).writeAsBytes(data.buffer.asUint8List(), flush: true);
      return true;
    } catch (_) {
      // Último recurso: deixa o FFmpeg converter.
      return runFfmpeg(['-y', '-i', src, '-frames:v', '1', out]);
    }
  }

  static Future<(int, int)> _imageSize(String path) async {
    try {
      final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
      final f = await codec.getNextFrame();
      final r = (f.image.width, f.image.height);
      f.image.dispose();
      codec.dispose();
      return r;
    } catch (_) {
      return (1080, 1920);
    }
  }
}
