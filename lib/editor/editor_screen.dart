import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/scheduler.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

import '../models/project.dart';
import '../screens/export_screen.dart';
import '../services/color_fx.dart';
import '../services/media.dart';
import '../services/storage.dart';
import '../theme.dart';
import '../ui/widgets.dart';
import 'editor_controller.dart';
import 'preview_engine.dart';
import 'preview_view.dart';
import 'text_sheet.dart';
import 'timeline_view.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.project});
  final Project project;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with SingleTickerProviderStateMixin {
  late final EditorController ed = EditorController(widget.project);
  late final PreviewEngine engine = PreviewEngine(ed);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      engine.sync(force: true);
      _buildMissingStrips();
    });
  }

  void _onTick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (dt > 0 && dt < 0.25) engine.tick(dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    engine.dispose();
    ed.save();
    ed.dispose();
    super.dispose();
  }

  Future<void> _buildMissingStrips() async {
    for (final m in List.of(ed.project.media)) {
      if (m.kind == 'video' && m.stripCount == 0) {
        await Media.buildStrip(ed.project.id, m);
        if (!mounted) return;
        ed.changed();
      }
    }
  }

  String get pid => ed.project.id;

  /// Alguns seletores do Android não dão um caminho direto; nesse caso copia o arquivo.
  Future<List<(String, String)>> _localPaths(List<PlatformFile> fs) async {
    final out = <(String, String)>[];
    for (final f in fs) {
      final direct = f.path;
      if (direct != null) {
        out.add((direct, f.name));
        continue;
      }
      try {
        final cache = await Store.cacheDir(pid);
        final dest = '$cache/in_${DateTime.now().microsecondsSinceEpoch}_${f.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}';
        final sink = File(dest).openWrite();
        await sink.addStream(f.readAsByteStream());
        await sink.close();
        out.add((dest, f.name));
      } catch (_) {}
    }
    return out;
  }

  // ---------------- importar ----------------

  Future<List<MediaItem>> _importPaths(List<(String, String)> files, {String? forceKind}) async {
    final out = <MediaItem>[];
    for (var i = 0; i < files.length; i++) {
      final (path, name) = files[i];
      ed.setBusy(files.length > 1 ? 'Importando ${i + 1} de ${files.length}' : 'Importando');
      try {
        final m = await Media.importFile(pid, path, name, forceKind: forceKind);
        if (m != null) {
          ed.project.media.add(m);
          out.add(m);
        }
      } catch (_) {}
    }
    ed.setBusy(null);
    if (out.length < files.length && mounted) {
      toast(context, out.isEmpty ? 'Não consegui abrir esse arquivo.' : 'Alguns arquivos não abriram.');
    }
    return out;
  }

  Future<void> _addVisual(List<(String, String)> files) async {
    if (files.isEmpty) return;
    engine.pause();
    final items = await _importPaths(files);
    final visuals = items.where((m) => m.kind != 'audio').toList();
    final audios = items.where((m) => m.kind == 'audio').toList();
    if (visuals.isNotEmpty) ed.addClips(visuals, atPlayhead: ed.project.clips.isNotEmpty);
    for (final a in audios) {
      await ed.addAudioFile(pid, a);
    }
    engine.sync(force: true);
    _buildMissingStrips();
  }

  Future<void> _import() async {
    await showKSheet<void>(context, title: 'Importar', builder: (ctx) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        SheetOption(
          icon: Symbols.photo_library_rounded,
          title: 'Galeria',
          subtitle: 'Vídeos e fotos do celular',
          onTap: () async {
            Navigator.pop(ctx);
            try {
              final xs = await _picker.pickMultipleMedia(requestFullMetadata: false);
              await _addVisual([for (final x in xs) (x.path, x.name)]);
            } catch (_) {
              if (mounted) toast(context, 'Não consegui abrir a galeria.');
            }
          },
        ),
        SheetOption(
          icon: Symbols.folder_open_rounded,
          title: 'Arquivos',
          subtitle: 'Procurar nas pastas do aparelho',
          onTap: () async {
            Navigator.pop(ctx);
            try {
              final fs = await FilePicker.pickFiles(type: FileType.media);
              await _addVisual(await _localPaths(fs));
            } catch (_) {
              if (mounted) toast(context, 'Não consegui abrir os arquivos.');
            }
          },
        ),
        SheetOption(
          icon: Symbols.videocam_rounded,
          title: 'Gravar vídeo',
          subtitle: 'Usar a câmera agora',
          onTap: () {
            Navigator.pop(ctx);
            _camera(video: true);
          },
        ),
        SheetOption(
          icon: Symbols.photo_camera_rounded,
          title: 'Tirar foto',
          onTap: () {
            Navigator.pop(ctx);
            _camera(video: false);
          },
        ),
        SheetOption(
          icon: Symbols.format_color_fill_rounded,
          title: 'Tela de cor',
          subtitle: 'Um fundo liso para títulos',
          onTap: () {
            Navigator.pop(ctx);
            _colorClip();
          },
        ),
      ]);
    });
  }

  Future<void> _camera({required bool video}) async {
    try {
      final x = video
          ? await _picker.pickVideo(source: ImageSource.camera)
          : await _picker.pickImage(source: ImageSource.camera);
      if (x == null) return;
      await _addVisual([(x.path, x.name)]);
    } catch (_) {
      if (mounted) toast(context, 'Não consegui abrir a câmera.');
    }
  }

  Future<void> _library() async {
    final media = ed.project.media.where((m) => m.kind != 'audio').toList();
    if (media.isEmpty) {
      toast(context, 'A biblioteca do Kut ainda está vazia.');
      return;
    }
    await showKSheet<void>(context, title: 'Biblioteca do Kut', builder: (ctx) {
      return GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final m in media)
            GestureDetector(
              onTap: () {
                Navigator.pop(ctx);
                ed.addClips([m], atPlayhead: true);
                engine.sync(force: true);
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(fit: StackFit.expand, children: [
                  m.thumbPath.isEmpty
                      ? Container(color: Kc.darkLine)
                      : Image.file(File(Store.abs(m.thumbPath)), fit: BoxFit.cover, cacheWidth: 240),
                  if (m.kind == 'video')
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                            color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                        child: Text(fmtTime(m.duration),
                            style: const TextStyle(color: Colors.white, fontSize: 11)),
                      ),
                    ),
                ]),
              ),
            ),
        ],
      );
    });
  }

  Future<void> _colorClip() async {
    await showKSheet<void>(context, title: 'Tela de cor', builder: (ctx) {
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final c in swatches)
          GestureDetector(
            onTap: () {
              Navigator.pop(ctx);
              ed.addColorClip(c);
              engine.sync(force: true);
            },
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Color(c),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Kc.muted.withValues(alpha: 0.3)),
              ),
            ),
          ),
      ]);
    });
  }

  // ---------------- textos ----------------

  Future<void> _addText(OverlayKind kind) async {
    engine.pause();
    final o = ed.addText(
      text: kind == OverlayKind.caption ? 'Sua legenda' : 'Seu texto',
      kind: kind,
    );
    await showTextSheet(context, ed, o, focusText: true);
  }

  Future<void> _stickers() async {
    engine.pause();
    await showKSheet<void>(context, title: 'Figurinhas', builder: (ctx) {
      return GridView.count(
        crossAxisCount: 6,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final s in stickerSet)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.pop(ctx);
                ed.addText(text: s, kind: OverlayKind.sticker);
              },
              child: Center(child: Text(s, style: const TextStyle(fontSize: 30))),
            ),
        ],
      );
    });
  }

  // ---------------- áudio ----------------

  Future<void> _audioMenu() async {
    engine.pause();
    await showKSheet<void>(context, title: 'Áudio', builder: (ctx) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        SheetOption(
          icon: Symbols.library_music_rounded,
          title: 'Música do aparelho',
          subtitle: 'MP3, M4A, WAV e outros',
          onTap: () {
            Navigator.pop(ctx);
            _pickAudio(AudioKind.music);
          },
        ),
        SheetOption(
          icon: Symbols.mic_rounded,
          title: 'Gravar narração',
          subtitle: 'Começa no ponto do cursor',
          onTap: () {
            Navigator.pop(ctx);
            _recordVoice();
          },
        ),
        SheetOption(
          icon: Symbols.movie_rounded,
          title: 'Som de outro vídeo',
          subtitle: 'Usa só o áudio do vídeo escolhido',
          onTap: () {
            Navigator.pop(ctx);
            _audioFromVideo();
          },
        ),
      ]);
    });
  }

  Future<void> _pickAudio(AudioKind kind) async {
    try {
      final fs = await FilePicker.pickFiles(type: FileType.audio);
      final items = await _importPaths(await _localPaths(fs), forceKind: 'audio');
      for (final m in items) {
        await ed.addAudioFile(pid, m, kind: kind);
      }
      engine.sync(force: true);
    } catch (_) {
      if (mounted) toast(context, 'Não consegui abrir esse áudio.');
    }
  }

  Future<void> _audioFromVideo() async {
    try {
      final x = await _picker.pickVideo(source: ImageSource.gallery);
      if (x == null) return;
      final items = await _importPaths([(x.path, x.name)], forceKind: 'audio');
      for (final m in items) {
        await ed.addAudioFile(pid, m, kind: AudioKind.sound);
      }
      engine.sync(force: true);
    } catch (_) {
      if (mounted) toast(context, 'Não consegui abrir esse vídeo.');
    }
  }

  Future<void> _recordVoice() async {
    final rec = AudioRecorder();
    try {
      if (!await rec.hasPermission()) {
        if (mounted) toast(context, 'Permita o microfone para gravar.');
        await rec.dispose();
        return;
      }
    } catch (_) {
      await rec.dispose();
      return;
    }
    if (!mounted) return;
    final at = ed.position;
    final cache = await Store.cacheDir(pid);
    final path = '$cache/voz_${DateTime.now().millisecondsSinceEpoch}.m4a';
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (ctx) => _RecordSheet(rec: rec, path: path, onTick: (s) {
        // Mostra a prévia andando junto, sem som.
        ed.setPositionSilently(math.min(ed.duration, at + s));
      }),
    );
    await rec.dispose();
    ed.setPositionSilently(at);
    if (saved != true) return;
    final items = await _importPaths([(path, 'Narração')], forceKind: 'audio');
    for (final m in items) {
      await ed.addAudioFile(pid, m, kind: AudioKind.voice, at: at);
    }
    engine.sync(force: true);
  }

  // ---------------- projeto ----------------

  Future<void> _canvasSheet() async {
    engine.pause();
    await showKSheet<void>(context, title: 'Formato', builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final a in aspectOptions)
                GestureDetector(
                  onTap: () {
                    ed.edit(() => ed.project.aspect = a.id);
                    set(() {});
                  },
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: ed.project.aspect == a.id ? Kc.accent : (isDark(ctx) ? Kc.darkLine : Kc.page),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Container(
                        width: a.w >= a.h ? 34.0 : 34.0 * a.w / a.h,
                        height: a.h >= a.w ? 34.0 : 34.0 * a.h / a.w,
                        decoration: BoxDecoration(
                          border: Border.all(color: Kc.ink, width: 2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(a.label, style: Theme.of(ctx).textTheme.labelMedium),
                    Text(a.icon, style: Theme.of(ctx).textTheme.bodySmall?.copyWith(fontSize: 10)),
                  ]),
                ),
            ]),
            const SizedBox(height: 18),
            Text('Cor de fundo', style: Theme.of(ctx).textTheme.titleSmall),
            const SizedBox(height: 8),
            SwatchRow(
              colors: swatches,
              selected: ed.project.bgColor,
              onPick: (c) {
                ed.edit(() => ed.project.bgColor = c);
                set(() {});
              },
            ),
          ],
        );
      });
    });
  }

  Future<void> _rename() async {
    final n = await askName(context, title: 'Renomear Kut', initial: ed.project.name, action: 'Salvar');
    if (n == null) return;
    ed.edit(() => ed.project.name = n);
  }

  Future<void> _export() async {
    engine.pause();
    await ed.save();
    if (!mounted) return;
    if (ed.duration <= 0.05) {
      toast(context, 'Adicione algo ao Kut antes de exportar.');
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ExportScreen(project: ed.project),
    ));
  }

  // ---------------- clipe selecionado ----------------

  Future<void> _speedSheet(VClip c) async {
    const presets = [0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 4.0];
    ed.beginLive();
    await showKSheet<void>(context, title: 'Velocidade', builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PillChoice<double>(
            options: [for (final p in presets) (p, '${p == p.roundToDouble() ? p.toInt() : p}x')],
            value: presets.contains(c.speed) ? c.speed : -1,
            onChanged: (v) {
              ed.live(() => ed.setSpeed(c, v));
              set(() {});
            },
          ),
          const SizedBox(height: 8),
          LabeledSlider(
            label: 'Ajuste fino',
            value: c.speed,
            min: 0.25,
            max: 4,
            format: (v) => '${v.toStringAsFixed(2)}x',
            onChanged: (v) {
              ed.live(() => ed.setSpeed(c, (v * 20).round() / 20));
              set(() {});
            },
          ),
          Text('Duração: ${fmtTime(c.duration, tenths: true)}',
              style: Theme.of(ctx).textTheme.bodySmall),
        ]);
      });
    });
    ed.endLive();
    engine.sync(force: true);
  }

  Future<void> _volumeSheet({VClip? c, AudioTrack? a}) async {
    ed.beginLive();
    await showKSheet<void>(context, title: 'Volume', builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        final vol = c?.volume ?? a!.volume;
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LabeledSlider(
            label: 'Volume',
            value: vol,
            min: 0,
            max: 2,
            format: (v) => '${(v * 100).round()}%',
            onChanged: (v) {
              ed.live(() {
                if (c != null) {
                  c.volume = v;
                  c.muted = v == 0;
                } else {
                  a!.volume = v;
                }
              });
              engine.sync(force: true);
              set(() {});
            },
          ),
          if (c != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sem som'),
              value: c.muted,
              onChanged: (v) {
                ed.live(() => c.muted = v);
                engine.sync(force: true);
                set(() {});
              },
            ),
          if (a != null) ...[
            LabeledSlider(
              label: 'Entrada suave',
              value: a.fadeIn,
              min: 0,
              max: math.min(5, a.duration / 2),
              format: (v) => v < 0.05 ? 'Sem' : '${v.toStringAsFixed(1)} s',
              onChanged: (v) {
                ed.live(() => a.fadeIn = v < 0.05 ? 0 : v);
                set(() {});
              },
            ),
            LabeledSlider(
              label: 'Saída suave',
              value: a.fadeOut,
              min: 0,
              max: math.min(5, a.duration / 2),
              format: (v) => v < 0.05 ? 'Sem' : '${v.toStringAsFixed(1)} s',
              onChanged: (v) {
                ed.live(() => a.fadeOut = v < 0.05 ? 0 : v);
                set(() {});
              },
            ),
          ],
        ]);
      });
    });
    ed.endLive();
  }

  Future<void> _filterSheet(VClip c) async {
    ed.beginLive();
    final thumb = ed.mediaOf(c)?.thumbPath ?? '';
    await showKSheet<void>(context, title: 'Filtros', barrierClear: true, builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        return SizedBox(
          height: 112,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final p in filterPresets)
              GestureDetector(
                onTap: () {
                  ed.live(() => c.filter = p.id);
                  set(() {});
                },
                child: Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Column(children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: c.filter == p.id ? Kc.accentDeep : Colors.transparent, width: 3),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: ColorFiltered(
                          colorFilter: ColorFilter.matrix(
                              previewMatrix(VClip(id: '', kind: ClipKind.color, filter: p.id))),
                          child: thumb.isNotEmpty
                              ? Image.file(File(Store.abs(thumb)), fit: BoxFit.cover, cacheWidth: 160)
                              : Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(colors: [
                                      Color(c.kind == ClipKind.color ? c.color : 0xFFFF8A00),
                                      const Color(0xFF3A7BFF),
                                    ]),
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(p.label, style: Theme.of(ctx).textTheme.labelMedium),
                  ]),
                ),
              ),
          ]),
        );
      });
    });
    ed.endLive();
  }

  Future<void> _adjustSheet(VClip c) async {
    ed.beginLive();
    await showKSheet<void>(context, title: 'Ajustes', barrierClear: true, builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        void upd(void Function() fn) {
          ed.live(fn);
          set(() {});
        }

        String pct(double v) => '${v >= 0 ? '+' : ''}${(v * 100).round()}';
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LabeledSlider(
              label: 'Brilho',
              value: c.brightness,
              min: -0.4,
              max: 0.4,
              format: pct,
              onChanged: (v) => upd(() => c.brightness = v)),
          LabeledSlider(
              label: 'Contraste',
              value: c.contrast,
              min: 0.5,
              max: 1.6,
              format: (v) => pct(v - 1),
              onChanged: (v) => upd(() => c.contrast = v)),
          LabeledSlider(
              label: 'Saturação',
              value: c.saturation,
              min: 0,
              max: 2,
              format: (v) => pct(v - 1),
              onChanged: (v) => upd(() => c.saturation = v)),
          LabeledSlider(
              label: 'Desfoque',
              value: c.blur,
              min: 0,
              max: 20,
              format: (v) => v < 0.5 ? 'Sem' : v.toStringAsFixed(0),
              onChanged: (v) => upd(() => c.blur = v < 0.5 ? 0 : v)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Vinheta'),
            value: c.vignette,
            onChanged: (v) => upd(() => c.vignette = v),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Symbols.restart_alt_rounded),
              label: const Text('Zerar ajustes'),
              onPressed: () => upd(() {
                c.brightness = 0;
                c.contrast = 1;
                c.saturation = 1;
                c.blur = 0;
                c.vignette = false;
              }),
            ),
          ),
        ]);
      });
    });
    ed.endLive();
  }

  Future<void> _frameSheet(VClip c) async {
    ed.beginLive();
    await showKSheet<void>(context, title: 'Enquadrar', barrierClear: true, builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PillChoice<FitMode>(
            options: const [
              (FitMode.fit, 'Caber inteiro'),
              (FitMode.fill, 'Preencher'),
              (FitMode.blur, 'Fundo desfocado'),
            ],
            value: c.fit,
            onChanged: (v) {
              ed.live(() => c.fit = v);
              set(() {});
            },
          ),
          const SizedBox(height: 8),
          LabeledSlider(
            label: 'Zoom',
            value: c.zoom,
            min: 1,
            max: 3,
            format: (v) => '${v.toStringAsFixed(2)}x',
            onChanged: (v) {
              ed.live(() => c.zoom = v);
              set(() {});
            },
          ),
        ]);
      });
    });
    ed.endLive();
  }

  Future<void> _durationSheet(VClip c) async {
    ed.beginLive();
    await showKSheet<void>(context, title: 'Duração', builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        return LabeledSlider(
          label: 'Tempo na tela',
          value: c.duration,
          min: 0.5,
          max: 15,
          format: (v) => '${v.toStringAsFixed(1)} s',
          onChanged: (v) {
            ed.live(() => c.outPoint = c.inPoint + ((v * 10).round() / 10) * c.speed);
            set(() {});
          },
        );
      });
    });
    ed.endLive();
  }

  Future<void> _clipColorSheet(VClip c) async {
    await showKSheet<void>(context, title: 'Cor da tela', builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        return SwatchRow(
          colors: swatches,
          selected: c.color,
          onPick: (v) {
            ed.edit(() => c.color = v);
            set(() {});
          },
        );
      });
    });
  }

  Future<void> _transitionSheet(int index) async {
    if (index <= 0 || index >= ed.project.clips.length) return;
    final c = ed.project.clips[index];
    ed.beginLive();
    await showKSheet<void>(context, title: 'Transição', builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PillChoice<TransitionKind>(
            options: const [
              (TransitionKind.none, 'Corte seco'),
              (TransitionKind.black, 'Passar pelo preto'),
              (TransitionKind.white, 'Passar pelo branco'),
            ],
            value: c.transition,
            onChanged: (v) {
              ed.live(() => c.transition = v);
              set(() {});
            },
          ),
          if (c.transition != TransitionKind.none)
            LabeledSlider(
              label: 'Duração',
              value: c.transitionDuration,
              min: 0.2,
              max: 2,
              format: (v) => '${v.toStringAsFixed(1)} s',
              onChanged: (v) {
                ed.live(() => c.transitionDuration = v);
                set(() {});
              },
            ),
          TextButton.icon(
            icon: const Icon(Symbols.done_all_rounded),
            label: const Text('Usar em todos os cortes'),
            onPressed: () {
              ed.live(() {
                for (final o in ed.project.clips.skip(1)) {
                  o.transition = c.transition;
                  o.transitionDuration = c.transitionDuration;
                }
              });
              toast(ctx, 'Transição aplicada em todos os cortes.');
            },
          ),
        ]);
      });
    });
    ed.endLive();
    ed.position = math.max(0, ed.clipStart(index) - 0.6);
    engine.sync(force: true);
  }

  Future<void> _overlayTimingSheet(OverlayItem o) async {
    ed.beginLive();
    await showKSheet<void>(context, title: 'Tempo na tela', builder: (ctx) {
      return StatefulBuilder(builder: (ctx, set) {
        final maxT = math.max(ed.project.videoDuration, o.end) + 5;
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LabeledSlider(
            label: 'Começa em',
            value: o.start,
            min: 0,
            max: maxT,
            format: (v) => fmtTime(v, tenths: true),
            onChanged: (v) {
              ed.live(() {
                final len = o.duration;
                o.start = (v * 10).round() / 10;
                o.end = o.start + len;
              });
              set(() {});
            },
          ),
          LabeledSlider(
            label: 'Duração',
            value: o.duration,
            min: 0.3,
            max: 30,
            format: (v) => '${v.toStringAsFixed(1)} s',
            onChanged: (v) {
              ed.live(() => o.end = o.start + (v * 10).round() / 10);
              set(() {});
            },
          ),
          TextButton.icon(
            icon: const Icon(Symbols.expand_rounded),
            label: const Text('Durar o vídeo todo'),
            onPressed: () {
              ed.live(() {
                o.start = 0;
                o.end = math.max(1, ed.project.videoDuration);
              });
              set(() {});
            },
          ),
        ]);
      });
    });
    ed.endLive();
  }

  Future<void> _deleteSelected() async {
    engine.pause();
    ed.deleteSelected();
    engine.sync(force: true);
  }

  void _split() {
    if (!ed.splitAtPlayhead()) {
      toast(context, 'Coloque o cursor no meio do item para dividir.');
    }
    engine.sync(force: true);
  }

  // ---------------- barras ----------------

  List<Widget> _mainTools() => [
        ToolButton(icon: Symbols.add_photo_alternate_rounded, label: 'Importar', onTap: _import, active: true),
        ToolButton(icon: Symbols.title_rounded, label: 'Texto', onTap: () => _addText(OverlayKind.text)),
        ToolButton(icon: Symbols.subtitles_rounded, label: 'Legendas', onTap: () => _addText(OverlayKind.caption)),
        ToolButton(icon: Symbols.music_note_rounded, label: 'Áudio', onTap: _audioMenu),
        ToolButton(icon: Symbols.video_library_rounded, label: 'Biblioteca', onTap: _library),
        ToolButton(icon: Symbols.mic_rounded, label: 'Narração', onTap: _recordVoice),
        ToolButton(icon: Symbols.videocam_rounded, label: 'Câmera', onTap: () => _camera(video: true)),
        ToolButton(icon: Symbols.add_reaction_rounded, label: 'Figurinhas', onTap: _stickers),
        ToolButton(icon: Symbols.aspect_ratio_rounded, label: 'Formato', onTap: _canvasSheet),
        ToolButton(icon: Symbols.format_color_fill_rounded, label: 'Tela de cor', onTap: _colorClip),
      ];

  List<Widget> _clipTools(VClip c) {
    final i = ed.clipIndex(c.id);
    final video = c.kind == ClipKind.video;
    return [
      ToolButton(icon: Symbols.content_cut_rounded, label: 'Dividir', onTap: _split),
      if (video) ToolButton(icon: Symbols.speed_rounded, label: 'Velocidade', onTap: () => _speedSheet(c)),
      if (video && c.hasAudio)
        ToolButton(
            icon: c.muted ? Symbols.volume_off_rounded : Symbols.volume_up_rounded,
            label: 'Volume',
            onTap: () => _volumeSheet(c: c)),
      if (!video) ToolButton(icon: Symbols.timer_rounded, label: 'Duração', onTap: () => _durationSheet(c)),
      if (c.kind == ClipKind.color)
        ToolButton(icon: Symbols.palette_rounded, label: 'Cor', onTap: () => _clipColorSheet(c)),
      ToolButton(icon: Symbols.auto_awesome_rounded, label: 'Filtros', onTap: () => _filterSheet(c)),
      ToolButton(icon: Symbols.tune_rounded, label: 'Ajustes', onTap: () => _adjustSheet(c)),
      if (c.kind != ClipKind.color) ...[
        ToolButton(
            icon: Symbols.rotate_right_rounded,
            label: 'Girar',
            onTap: () => ed.edit(() => c.rotation = (c.rotation + 90) % 360)),
        ToolButton(
            icon: Symbols.flip_rounded, label: 'Espelhar', onTap: () => ed.edit(() => c.flipH = !c.flipH)),
        ToolButton(icon: Symbols.crop_rounded, label: 'Enquadrar', onTap: () => _frameSheet(c)),
      ],
      if (i > 0)
        ToolButton(icon: Symbols.join_inner_rounded, label: 'Transição', onTap: () => _transitionSheet(i)),
      if (video && c.hasAudio && !c.muted)
        ToolButton(
          icon: Symbols.graphic_eq_rounded,
          label: 'Extrair som',
          onTap: () async {
            ed.setBusy('Separando o som');
            final err = await ed.extractAudio(c);
            ed.setBusy(null);
            if (err != null && mounted) toast(context, err);
            engine.sync(force: true);
          },
        ),
      if (video)
        ToolButton(
          icon: Symbols.ac_unit_rounded,
          label: 'Congelar',
          onTap: () async {
            engine.pause();
            ed.setBusy('Congelando o quadro');
            final err = await ed.freezeFrame();
            ed.setBusy(null);
            if (err != null && mounted) toast(context, err);
            engine.sync(force: true);
          },
        ),
      ToolButton(
          icon: Symbols.arrow_back_rounded,
          label: 'Mover',
          enabled: i > 0,
          onTap: () => ed.moveClip(c.id, -1)),
      ToolButton(
          icon: Symbols.arrow_forward_rounded,
          label: 'Mover',
          enabled: i < ed.project.clips.length - 1,
          onTap: () => ed.moveClip(c.id, 1)),
      ToolButton(icon: Symbols.content_copy_rounded, label: 'Duplicar', onTap: ed.duplicateSelected),
      ToolButton(icon: Symbols.delete_rounded, label: 'Excluir', danger: true, onTap: _deleteSelected),
    ];
  }

  List<Widget> _overlayTools(OverlayItem o) => [
        ToolButton(
            icon: Symbols.edit_rounded,
            label: 'Editar',
            active: true,
            onTap: () => showTextSheet(context, ed, o)),
        ToolButton(icon: Symbols.timer_rounded, label: 'Tempo', onTap: () => _overlayTimingSheet(o)),
        ToolButton(icon: Symbols.content_cut_rounded, label: 'Dividir', onTap: _split),
        ToolButton(
            icon: Symbols.center_focus_strong_rounded,
            label: 'Centralizar',
            onTap: () => ed.edit(() {
                  o.x = 0.5;
                  o.y = o.kind == OverlayKind.caption ? 0.8 : 0.5;
                  o.rotation = 0;
                })),
        ToolButton(icon: Symbols.content_copy_rounded, label: 'Duplicar', onTap: ed.duplicateSelected),
        ToolButton(icon: Symbols.delete_rounded, label: 'Excluir', danger: true, onTap: _deleteSelected),
      ];

  List<Widget> _audioTools(AudioTrack a) => [
        ToolButton(icon: Symbols.content_cut_rounded, label: 'Dividir', onTap: _split),
        ToolButton(icon: Symbols.volume_up_rounded, label: 'Volume', onTap: () => _volumeSheet(a: a)),
        ToolButton(
            icon: Symbols.first_page_rounded,
            label: 'No cursor',
            onTap: () => ed.edit(() => a.start = ed.position)),
        ToolButton(icon: Symbols.content_copy_rounded, label: 'Duplicar', onTap: ed.duplicateSelected),
        ToolButton(icon: Symbols.delete_rounded, label: 'Excluir', danger: true, onTap: _deleteSelected),
      ];

  // ---------------- tela ----------------

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return PopScope(
      onPopInvokedWithResult: (_, _) => engine.pause(),
      child: Scaffold(
        body: SafeArea(
          child: ListenableBuilder(
            listenable: ed,
            builder: (context, _) {
              final sel = ed.selKind;
              final List<Widget> tools = switch (sel) {
                SelKind.clip when ed.selectedClip != null => _clipTools(ed.selectedClip!),
                SelKind.overlay when ed.selectedOverlay != null => _overlayTools(ed.selectedOverlay!),
                SelKind.audio when ed.selectedAudio != null => _audioTools(ed.selectedAudio!),
                _ => _mainTools(),
              };
              return Stack(children: [
                Column(children: [
                  _topBar(context),
                  Expanded(
                    flex: 11,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                      child: Center(
                        child: PreviewView(
                          ed: ed,
                          engine: engine,
                          onEditOverlay: (o) => showTextSheet(context, ed, o),
                        ),
                      ),
                    ),
                  ),
                  _transport(context),
                  Expanded(
                    flex: 8,
                    child: TimelineView(
                      ed: ed,
                      engine: engine,
                      onAddMedia: _import,
                      onAddAudio: _audioMenu,
                      onTransition: _transitionSheet,
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: dark ? Kc.darkSurface : Kc.white,
                      border: Border(top: BorderSide(color: dark ? Kc.darkLine : Kc.line)),
                    ),
                    child: Row(children: [
                      if (sel != SelKind.none)
                        IconButton(
                          tooltip: 'Fechar',
                          onPressed: ed.clearSelection,
                          icon: const Icon(Symbols.keyboard_arrow_down_rounded, weight: 700),
                        ),
                      Expanded(
                        child: SizedBox(
                          height: 84,
                          child: ListView(
                            key: const Key('tools'),
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            children: tools,
                          ),
                        ),
                      ),
                    ]),
                  ),
                ]),
                if (ed.busy)
                  Positioned.fill(
                    child: ColoredBox(
                      color: Colors.black38,
                      child: Center(
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(strokeWidth: 3, color: Kc.accentDeep)),
                              const SizedBox(width: 14),
                              Text(ed.busyLabel ?? 'Aguarde', style: Theme.of(context).textTheme.titleSmall),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
              ]);
            },
          ),
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 10, 0),
      child: Row(children: [
        IconButton(
          tooltip: 'Voltar',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Symbols.arrow_back_rounded, weight: 700),
        ),
        Expanded(
          child: GestureDetector(
            onTap: _rename,
            child: Text(
              ed.project.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Desfazer',
          onPressed: ed.canUndo
              ? () {
                  ed.undo();
                  engine.sync(force: true);
                }
              : null,
          icon: const Icon(Symbols.undo_rounded, weight: 700),
        ),
        IconButton(
          tooltip: 'Refazer',
          onPressed: ed.canRedo
              ? () {
                  ed.redo();
                  engine.sync(force: true);
                }
              : null,
          icon: const Icon(Symbols.redo_rounded, weight: 700),
        ),
        const SizedBox(width: 4),
        FilledButton.icon(
          onPressed: _export,
          icon: const Icon(Symbols.ios_share_rounded, size: 18, weight: 700),
          label: const Text('Exportar'),
        ),
      ]),
    );
  }

  Widget _transport(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return SizedBox(
      height: 48,
      child: Row(children: [
        const SizedBox(width: 14),
        Expanded(
          child: ValueListenableBuilder<double>(
            valueListenable: ed.clock,
            builder: (context, t, _) => Text.rich(TextSpan(children: [
              TextSpan(text: fmtTime(t, tenths: true), style: tt.labelLarge),
              TextSpan(
                  text: '  /  ${fmtTime(ed.duration, tenths: true)}',
                  style: tt.labelLarge?.copyWith(color: Kc.muted)),
            ])),
          ),
        ),
        IconButton.filled(
          style: IconButton.styleFrom(
            backgroundColor: Kc.accent,
            foregroundColor: Kc.ink,
            fixedSize: const Size(46, 46),
          ),
          onPressed: engine.toggle,
          icon: Icon(ed.playing ? Symbols.pause_rounded : Symbols.play_arrow_rounded, fill: 1, size: 28),
        ),
        Expanded(
          child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            IconButton(
              tooltip: 'Ir para o início',
              onPressed: () {
                engine.pause();
                ed.position = 0;
                engine.sync(force: true);
              },
              icon: const Icon(Symbols.skip_previous_rounded),
            ),
            IconButton(
              tooltip: 'Ver tudo',
              onPressed: () {
                final w = MediaQuery.sizeOf(context).width - 40;
                if (ed.duration > 0) {
                  ed.pps = (w / ed.duration).clamp(8.0, 480.0);
                  ed.changed(save: false);
                }
              },
              icon: const Icon(Symbols.fit_screen_rounded),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Folha de gravação da narração.
class _RecordSheet extends StatefulWidget {
  const _RecordSheet({required this.rec, required this.path, required this.onTick});
  final AudioRecorder rec;
  final String path;
  final void Function(double seconds) onTick;

  @override
  State<_RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<_RecordSheet> {
  bool _recording = false;
  double _secs = 0;
  Timer? _timer;
  String? _error;

  Future<void> _start() async {
    try {
      await widget.rec.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000, sampleRate: 44100, numChannels: 1),
        path: widget.path,
      );
      final began = DateTime.now();
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        setState(() => _secs = DateTime.now().difference(began).inMilliseconds / 1000);
        widget.onTick(_secs);
      });
      setState(() => _recording = true);
    } catch (_) {
      setState(() => _error = 'Não consegui usar o microfone.');
    }
  }

  Future<void> _stop(bool keep) async {
    _timer?.cancel();
    String? out;
    try {
      out = _recording ? await widget.rec.stop() : null;
    } catch (_) {}
    if (!mounted) return;
    Navigator.pop(context, keep && out != null && _secs > 0.3);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_recording ? 'Gravando' : 'Narração', style: tt.titleLarge),
          const SizedBox(height: 6),
          Text(_error ?? fmtTime(_secs, tenths: true), style: tt.displaySmall?.copyWith(color: _error != null ? Kc.danger : null)),
          const SizedBox(height: 18),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton(onPressed: () => _stop(false), child: const Text('Cancelar')),
            const SizedBox(width: 16),
            GestureDetector(
              onTap: _recording ? () => _stop(true) : _start,
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: _recording ? Kc.danger : Kc.accent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _recording ? Symbols.stop_rounded : Symbols.mic_rounded,
                  color: _recording ? Colors.white : Kc.ink,
                  size: 36,
                  fill: 1,
                ),
              ),
            ),
            const SizedBox(width: 16),
            const SizedBox(width: 72),
          ]),
          const SizedBox(height: 10),
          Text(
            _recording ? 'Toque no quadrado para terminar' : 'Toque no microfone para começar',
            style: tt.bodySmall,
          ),
        ]),
      ),
    );
  }
}
