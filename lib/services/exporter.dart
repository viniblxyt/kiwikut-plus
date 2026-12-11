import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_min_gpl/return_code.dart';

import '../models/project.dart';
import 'color_fx.dart';
import 'overlay_paint.dart';
import 'storage.dart';

class ExportSettings {
  const ExportSettings({this.shortSide = 1080, this.fps = 30, this.quality = 1});
  final int shortSide;
  final int fps;

  /// 0 = leve, 1 = padrão, 2 = alta
  final int quality;

  int get crf => switch (quality) { 0 => 28, 2 => 18, _ => 22 };
}

class ExportResult {
  ExportResult.ok(this.path) : error = null;
  ExportResult.fail(this.error) : path = null;
  final String? path;
  final String? error;
  bool get success => path != null;
}

String _f(double v) => v.toStringAsFixed(3);

String _hex(int argb) =>
    '0x${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// Divide a velocidade em etapas que o filtro atempo aceita.
List<String> atempoChain(double speed) {
  final out = <String>[];
  var s = speed;
  while (s > 2.0 + 1e-9) {
    out.add('atempo=2.0');
    s /= 2.0;
  }
  while (s < 0.5 - 1e-9) {
    out.add('atempo=0.5');
    s /= 0.5;
  }
  if ((s - 1).abs() > 1e-6) out.add('atempo=${s.toStringAsFixed(5)}');
  return out;
}

class Exporter {
  Exporter(this.project, this.settings);
  final Project project;
  final ExportSettings settings;

  int? _sessionId;
  bool _cancelled = false;

  static const _afmt =
      'aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo';

  Future<void> cancel() async {
    _cancelled = true;
    final id = _sessionId;
    if (id != null) await FFmpegKit.cancel(id);
  }

  /// Monta os argumentos do FFmpeg para o projeto inteiro.
  Future<List<String>> buildArgs(String out, String workDir,
      {required String videoCodec}) async {
    final p = project;
    final (w, h) = p.outputSize(settings.shortSide);
    final fps = settings.fps;
    final total = p.duration;
    final inputs = <String>[];
    final fc = <String>[];
    var k = 0; // índice da próxima entrada

    // ---------- trilha principal ----------
    final vLabels = <String>[];
    final aLabels = <String>[];
    final clips = p.clips;
    if (clips.isEmpty) {
      fc.add('color=c=${_hex(p.bgColor)}:s=${w}x$h:r=$fps:d=${_f(total)},'
          'format=yuv420p,setsar=1[vbase]');
      fc.add('anullsrc=r=44100:cl=stereo,atrim=duration=${_f(total)},$_afmt[abase]');
      vLabels.add('[vbase]');
      aLabels.add('[abase]');
    }

    for (var i = 0; i < clips.length; i++) {
      final c = clips[i];
      final d = c.duration;
      final next = i + 1 < clips.length ? clips[i + 1] : null;
      final vChain = <String>[];
      String vSrc;
      int? inputIdx;

      if (c.kind == ClipKind.video) {
        inputs.addAll([
          '-ss', _f(c.inPoint), //
          '-t', _f(c.outPoint - c.inPoint),
          '-i', Store.abs(c.path),
        ]);
        inputIdx = k++;
        vSrc = '[$inputIdx:v]';
        vChain.add('trim=duration=${_f(c.outPoint - c.inPoint)}');
        vChain.add('setpts=(PTS-STARTPTS)/${c.speed.toStringAsFixed(5)}');
      } else if (c.kind == ClipKind.image) {
        inputs.addAll([
          '-loop', '1', //
          '-framerate', '$fps',
          '-t', _f(d),
          '-i', Store.abs(c.path),
        ]);
        inputIdx = k++;
        vSrc = '[$inputIdx:v]';
        vChain.add('setpts=PTS-STARTPTS');
      } else {
        vSrc = '';
        vChain.add('color=c=${_hex(c.color)}:s=${w}x$h:r=$fps:d=${_f(d)}');
      }

      if (c.kind != ClipKind.color) {
        // Giro e espelhamento.
        switch (c.rotation % 360) {
          case 90:
            vChain.add('transpose=1');
          case 180:
            vChain.addAll(['hflip', 'vflip']);
          case 270:
            vChain.add('transpose=2');
        }
        if (c.flipH) vChain.add('hflip');
        if (c.flipV) vChain.add('vflip');
        if (c.zoom > 1.001) {
          final z = c.zoom.toStringAsFixed(4);
          vChain.add("crop=w='trunc(iw/$z/2)*2':h='trunc(ih/$z/2)*2'");
        }
        final color = ffmpegColorFilters(c);
        final blurSigma = c.blur * 0.02 * h;
        final look = <String>[
          ...color,
          if (blurSigma > 0.3) 'gblur=sigma=${blurSigma.toStringAsFixed(2)}',
        ];
        final bg = _hex(p.bgColor);
        switch (c.fit) {
          case FitMode.fill:
            vChain.add('scale=$w:$h:force_original_aspect_ratio=increase');
            vChain.add('crop=$w:$h');
            vChain.addAll(look);
          case FitMode.fit:
            vChain.add('scale=$w:$h:force_original_aspect_ratio=decrease');
            vChain.addAll(look);
            vChain.add('pad=$w:$h:(ow-iw)/2:(oh-ih)/2:color=$bg');
          case FitMode.blur:
            // Fundo desfocado com o vídeo inteiro por cima.
            final pre = vChain.join(',');
            final base = vSrc.isEmpty ? pre : '$vSrc${pre.isEmpty ? 'null' : pre}';
            fc.add('$base,split[fg$i][bg$i]');
            fc.add('[bg$i]scale=$w:$h:force_original_aspect_ratio=increase,'
                'crop=$w:$h,${look.isEmpty ? '' : '${look.join(',')},'}'
                'gblur=sigma=${(0.03 * h).toStringAsFixed(1)},eq=brightness=-0.06[bgb$i]');
            fc.add('[fg$i]scale=$w:$h:force_original_aspect_ratio=decrease'
                '${look.isEmpty ? '' : ',${look.join(',')}'}[fgs$i]');
            fc.add('[bgb$i][fgs$i]overlay=(W-w)/2:(H-h)/2[cmp$i]');
            vSrc = '[cmp$i]';
            vChain.clear();
        }
        if (c.vignette) vChain.add('vignette=angle=PI/4.5');
      }

      vChain.add('fps=$fps');
      vChain.add('format=yuv420p');
      vChain.add('setsar=1');
      // Garante a duração exata do pedaço.
      vChain.add('tpad=stop_mode=clone:stop_duration=1');
      vChain.add('trim=duration=${_f(d)}');
      vChain.add('setpts=PTS-STARTPTS');

      // Transições: escurece ou clareia na troca de clipes.
      final inT = i > 0 ? c.transition : TransitionKind.none;
      final outT = next?.transition ?? TransitionKind.none;
      if (inT != TransitionKind.none) {
        final td = (c.transitionDuration / 2).clamp(0.05, d / 2);
        vChain.add('fade=t=in:st=0:d=${_f(td)}:color=${inT == TransitionKind.white ? 'white' : 'black'}');
      }
      if (outT != TransitionKind.none && next != null) {
        final td = (next.transitionDuration / 2).clamp(0.05, d / 2);
        vChain.add('fade=t=out:st=${_f(d - td)}:d=${_f(td)}:color=${outT == TransitionKind.white ? 'white' : 'black'}');
      }

      final chain = vChain.join(',');
      fc.add('${vSrc.isEmpty ? '' : vSrc}$chain[v$i]');
      vLabels.add('[v$i]');

      // Áudio do clipe.
      final aChain = <String>[];
      if (c.kind == ClipKind.video &&
          c.hasAudio &&
          !c.muted &&
          c.volume > 0.001 &&
          inputIdx != null) {
        aChain.add('[$inputIdx:a]atrim=duration=${_f(c.outPoint - c.inPoint)}');
        aChain.add('asetpts=PTS-STARTPTS');
        aChain.addAll(atempoChain(c.speed));
        aChain.add('volume=${c.volume.toStringAsFixed(3)}');
        aChain.add(_afmt);
        aChain.add('apad');
        aChain.add('atrim=duration=${_f(d)}');
        aChain.add('asetpts=PTS-STARTPTS');
      } else {
        aChain.add('anullsrc=r=44100:cl=stereo');
        aChain.add('atrim=duration=${_f(d)}');
        aChain.add(_afmt);
      }
      if (inT != TransitionKind.none) {
        final td = (c.transitionDuration / 2).clamp(0.05, d / 2);
        aChain.add('afade=t=in:st=0:d=${_f(td)}');
      }
      if (outT != TransitionKind.none && next != null) {
        final td = (next.transitionDuration / 2).clamp(0.05, d / 2);
        aChain.add('afade=t=out:st=${_f(d - td)}:d=${_f(td)}');
      }
      fc.add('${aChain.join(',')}[a$i]');
      aLabels.add('[a$i]');
    }

    String vCur, aCur;
    if (vLabels.length == 1) {
      vCur = vLabels.first;
      aCur = aLabels.first;
    } else {
      final pairs = StringBuffer();
      for (var i = 0; i < vLabels.length; i++) {
        pairs.write('${vLabels[i]}${aLabels[i]}');
      }
      fc.add('${pairs}concat=n=${vLabels.length}:v=1:a=1[vcat][acat]');
      vCur = '[vcat]';
      aCur = '[acat]';
    }

    // ---------- textos, legendas e figurinhas ----------
    var oi = 0;
    for (final o in p.overlays) {
      if (o.text.trim().isEmpty) continue;
      final s = o.start.clamp(0.0, total);
      final e = o.end.clamp(0.0, total);
      if (e - s < 0.02) continue;
      final png = '$workDir/ov_$oi.png';
      final ok = await renderOverlayPng(o, w, h, png);
      if (!ok) continue;
      inputs.addAll([
        '-loop', '1', //
        '-framerate', '$fps',
        '-t', _f(total),
        '-i', png,
      ]);
      final idx = k++;
      final ch = <String>['format=rgba'];
      if (o.fadeIn > 0) {
        ch.add('fade=t=in:st=${_f(s)}:d=${_f(o.fadeIn)}:alpha=1');
      }
      if (o.fadeOut > 0) {
        ch.add('fade=t=out:st=${_f(e - o.fadeOut)}:d=${_f(o.fadeOut)}:alpha=1');
      }
      fc.add('[$idx:v]${ch.join(',')}[ov$oi]');
      fc.add("$vCur[ov$oi]overlay=0:0:enable='between(t,${_f(s)},${_f(e)})'[vo$oi]");
      vCur = '[vo$oi]';
      oi++;
    }

    // ---------- músicas, voz e sons ----------
    final mix = <String>[aCur];
    var ti = 0;
    for (final a in p.audios) {
      if (a.duration < 0.02 || a.start >= total) continue;
      final dur = (a.duration).clamp(0.0, total - a.start);
      inputs.addAll([
        '-ss', _f(a.inPoint), //
        '-t', _f(dur),
        '-i', Store.abs(a.path),
      ]);
      final idx = k++;
      final ch = <String>[
        'atrim=duration=${_f(dur)}',
        'asetpts=PTS-STARTPTS',
        _afmt,
        'volume=${a.volume.toStringAsFixed(3)}',
      ];
      if (a.fadeIn > 0) ch.add('afade=t=in:st=0:d=${_f(a.fadeIn)}');
      if (a.fadeOut > 0) {
        ch.add('afade=t=out:st=${_f((dur - a.fadeOut).clamp(0, dur))}:d=${_f(a.fadeOut)}');
      }
      final ms = (a.start * 1000).round();
      if (ms > 0) ch.add('adelay=$ms:all=1');
      fc.add('[$idx:a]${ch.join(',')}[t$ti]');
      mix.add('[t$ti]');
      ti++;
    }
    if (mix.length > 1) {
      fc.add('${mix.join()}amix=inputs=${mix.length}:duration=first:'
          'dropout_transition=0:normalize=0,alimiter=limit=0.97[aout]');
      aCur = '[aout]';
    }

    final args = <String>[
      '-y',
      ...inputs,
      '-filter_complex',
      fc.join(';'),
      '-map',
      vCur,
      '-map',
      aCur,
      '-c:v',
      videoCodec,
      if (videoCodec == 'libx264') ...[
        '-preset',
        'veryfast',
        '-crf',
        '${settings.crf}',
        '-profile:v',
        'high',
      ] else ...[
        '-q:v',
        settings.quality == 2 ? '2' : (settings.quality == 0 ? '6' : '3'),
      ],
      '-pix_fmt',
      'yuv420p',
      '-r',
      '$fps',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-ar',
      '44100',
      '-t',
      _f(total),
      '-movflags',
      '+faststart',
      out,
    ];
    return args;
  }

  Future<ExportResult> run(void Function(double progress) onProgress) async {
    final total = project.duration;
    if (total < 0.1) {
      return ExportResult.fail('O projeto está vazio. Adicione um vídeo, foto ou texto.');
    }
    final work = Directory('${Store.exportsDir}/work_${newId()}');
    await work.create(recursive: true);
    final safeName = project.name
        .replaceAll(RegExp(r'[^A-Za-z0-9À-ÿ _-]'), '')
        .replaceAll(' ', '_');
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:.T-]'), '')
        .substring(0, 14);
    final out = '${Store.exportsDir}/KiwiKut_${safeName}_$stamp.mp4';
    String lastLog = '';

    Future<bool> attempt(String codec) async {
      final args = await buildArgs(out, work.path, videoCodec: codec);
      final done = Completer<bool>();
      final logs = StringBuffer();
      final session = await FFmpegKit.executeWithArgumentsAsync(
        args,
        (s) async {
          final rc = await s.getReturnCode();
          done.complete(ReturnCode.isSuccess(rc));
        },
        (log) {
          logs.write(log.getMessage());
          if (logs.length > 20000) {
            final str = logs.toString();
            logs.clear();
            logs.write(str.substring(str.length - 8000));
          }
        },
        (st) {
          final t = st.getTime() / 1000.0;
          if (t > 0) onProgress((t / total).clamp(0.0, 0.999));
        },
      );
      _sessionId = session.getSessionId();
      final ok = await done.future;
      final l = logs.toString();
      lastLog = l.length > 1500 ? l.substring(l.length - 1500) : l;
      return ok;
    }

    try {
      await FFmpegKitConfig.enableLogs();
      var ok = await attempt('libx264');
      if (!ok && !_cancelled) {
        // Plano B: codificador MPEG-4 que existe em todas as versões.
        onProgress(0);
        ok = await attempt('mpeg4');
      }
      if (_cancelled) {
        await File(out).delete().catchError((_) => File(out));
        return ExportResult.fail('Exportação cancelada.');
      }
      if (!ok || !await File(out).exists()) {
        return ExportResult.fail('Não foi possível exportar.\n\n$lastLog');
      }
      onProgress(1);
      return ExportResult.ok(out);
    } finally {
      await work.delete(recursive: true).catchError((_) => work);
    }
  }
}
