// Monta os argumentos do FFmpeg para um projeto de exemplo e grava em JSON.
// Usado para conferir o filtro com o FFmpeg do computador.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kiwikut_plus/models/project.dart';
import 'package:kiwikut_plus/services/exporter.dart';
import 'package:kiwikut_plus/services/storage.dart';

void main() {
  final media = Platform.environment['KK_MEDIA'];
  final outDir = Platform.environment['KK_OUT'];

  test('monta argumentos de exportação', () async {
    if (media == null || outDir == null) {
      markTestSkipped('KK_MEDIA e KK_OUT não definidos');
      return;
    }
    Store.rootPath = outDir;
    final p = Project(id: 'teste', name: 'Teste')..aspect = '9:16';
    p.clips.addAll([
      VClip(
          id: 'a',
          kind: ClipKind.video,
          path: '$media/vid.mp4',
          srcDuration: 6,
          inPoint: 1,
          outPoint: 4,
          speed: 1.5,
          hasAudio: true,
          width: 1280,
          height: 720,
          fit: FitMode.blur,
          filter: 'vintage',
          brightness: 0.1),
      VClip(
          id: 'b',
          kind: ClipKind.image,
          path: '$media/img.png',
          srcDuration: 3600,
          outPoint: 2,
          width: 800,
          height: 600,
          rotation: 90,
          zoom: 1.3,
          vignette: true,
          transition: TransitionKind.black),
      VClip(
          id: 'c',
          kind: ClipKind.color,
          color: 0xFF3A7BFF,
          srcDuration: 3600,
          outPoint: 1.5,
          transition: TransitionKind.white),
      VClip(
          id: 'd',
          kind: ClipKind.video,
          path: '$media/novoice.mp4',
          srcDuration: 4,
          outPoint: 4,
          speed: 0.5,
          width: 720,
          height: 1280,
          fit: FitMode.fill,
          flipH: true,
          blur: 3),
    ]);
    p.overlays.addAll([
      OverlayItem(id: 't1', kind: OverlayKind.text, text: 'Olá KiwiKut+', start: 0.5, end: 3, fadeIn: 0.3, fadeOut: 0.3, bgColor: 0xCC000000),
      OverlayItem(id: 't2', kind: OverlayKind.caption, text: 'Legenda', y: 0.8, start: 2, end: 30),
    ]);
    p.audios.addAll([
      AudioTrack(id: 'm', path: '$media/tone.m4a', name: 'tom', srcDuration: 10, inPoint: 2, outPoint: 9, start: 1.2, volume: 0.6, fadeIn: 1, fadeOut: 1),
    ]);
    final work = Directory('$outDir/work')..createSync(recursive: true);
    final ex = Exporter(p, const ExportSettings(shortSide: 480, fps: 30, quality: 0));
    final args = await ex.buildArgs('$outDir/out.mp4', work.path, videoCodec: 'libx264');
    File('$outDir/args.json').writeAsStringSync(jsonEncode(args));
    File('$outDir/expected.txt').writeAsStringSync('${p.duration}');
    expect(args, contains('-filter_complex'));
  });
}
