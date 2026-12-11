import 'dart:io';

import 'package:gal/gal.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models/project.dart';
import '../services/exporter.dart';
import '../services/storage.dart';
import '../theme.dart';
import '../ui/widgets.dart';

class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key, required this.project});
  final Project project;

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

enum _Stage { setup, running, done, failed }

class _ExportScreenState extends State<ExportScreen> {
  int _res = Store.setting<int>('exportRes', 1080);
  int _fps = Store.setting<int>('exportFps', 30);
  int _quality = Store.setting<int>('exportQuality', 1);
  _Stage _stage = _Stage.setup;
  double _progress = 0;
  Exporter? _exporter;
  String? _out;
  String? _error;
  bool _saved = false;
  VideoPlayerController? _player;

  @override
  void dispose() {
    _exporter?.cancel();
    _player?.dispose();
    _wake(false);
    super.dispose();
  }

  /// Mantém a tela acesa durante a exportação. Falhas aqui não importam.
  void _wake(bool on) {
    WakelockPlus.toggle(enable: on).catchError((_) {});
  }

  Future<void> _start() async {
    await Store.setSetting('exportRes', _res);
    await Store.setSetting('exportFps', _fps);
    await Store.setSetting('exportQuality', _quality);
    setState(() {
      _stage = _Stage.running;
      _progress = 0;
      _error = null;
      _saved = false;
    });
    _wake(true);
    final ex = Exporter(widget.project, ExportSettings(shortSide: _res, fps: _fps, quality: _quality));
    _exporter = ex;
    final r = await ex.run((p) {
      if (mounted) setState(() => _progress = p);
    });
    _wake(false);
    if (!mounted) return;
    _exporter = null;
    if (r.success) {
      _out = r.path;
      setState(() => _stage = _Stage.done);
      final ctrl = VideoPlayerController.file(File(r.path!));
      _player = ctrl;
      await ctrl.initialize().catchError((_) {});
      await ctrl.setLooping(true);
      if (mounted) {
        setState(() {});
        ctrl.play();
      }
      _saveToGallery(auto: true);
    } else {
      setState(() {
        _stage = r.error == 'Exportação cancelada.' ? _Stage.setup : _Stage.failed;
        _error = r.error;
      });
    }
  }

  Future<void> _saveToGallery({bool auto = false}) async {
    final out = _out;
    if (out == null || _saved) return;
    try {
      if (!await Gal.hasPermission(toAlbum: true)) {
        final ok = await Gal.requestPermission(toAlbum: true);
        if (!ok) {
          if (mounted && !auto) toast(context, 'Permita o acesso às fotos para salvar.');
          return;
        }
      }
      await Gal.putVideo(out, album: 'KiwiKut+');
      if (mounted) {
        setState(() => _saved = true);
        toast(context, 'Vídeo salvo na galeria.');
      }
    } catch (_) {
      if (mounted && !auto) toast(context, 'Não consegui salvar na galeria. Tente compartilhar.');
    }
  }

  Future<void> _share() async {
    final out = _out;
    if (out == null) return;
    await SharePlus.instance.share(ShareParams(files: [XFile(out, mimeType: 'video/mp4')]));
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return PopScope(
      canPop: _stage != _Stage.running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) toast(context, 'Cancele a exportação antes de sair.');
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Exportar')),
        body: SafeArea(
          child: switch (_stage) {
            _Stage.setup || _Stage.failed => _setup(tt),
            _Stage.running => _running(tt),
            _Stage.done => _done(tt),
          },
        ),
      ),
    );
  }

  Widget _setup(TextTheme tt) {
    final (w, h) = widget.project.outputSize(_res);
    final dur = widget.project.duration;
    // Estimativa grosseira de tamanho em MB.
    final mbps = (w * h * _fps / (1920 * 1080 * 30)) * [4.0, 8.0, 14.0][_quality];
    final mb = (mbps * dur / 8) + dur * 0.024;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(gradient: Kc.gradient, borderRadius: BorderRadius.circular(16)),
              child: const Icon(Symbols.movie_rounded, color: Kc.ink, weight: 700),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.project.name, style: tt.titleMedium),
                Text('${_fmtDur(dur)}  •  $w×$h  •  cerca de ${mb < 1 ? '<1' : mb.round()} MB',
                    style: tt.bodySmall),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 18),
      Text('Resolução', style: tt.titleSmall),
      const SizedBox(height: 8),
      PillChoice<int>(
        options: const [(480, '480p'), (720, '720p'), (1080, '1080p'), (1440, '2K')],
        value: _res,
        onChanged: (v) => setState(() => _res = v),
      ),
      const SizedBox(height: 18),
      Text('Quadros por segundo', style: tt.titleSmall),
      const SizedBox(height: 8),
      PillChoice<int>(
        options: const [(24, '24'), (30, '30'), (60, '60')],
        value: _fps,
        onChanged: (v) => setState(() => _fps = v),
      ),
      const SizedBox(height: 18),
      Text('Qualidade', style: tt.titleSmall),
      const SizedBox(height: 8),
      PillChoice<int>(
        options: const [(0, 'Leve'), (1, 'Boa'), (2, 'Máxima')],
        value: _quality,
        onChanged: (v) => setState(() => _quality = v),
      ),
      if (_error != null) ...[
        const SizedBox(height: 18),
        Card(
          color: Kc.danger.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(_error!, maxLines: 12, overflow: TextOverflow.ellipsis, style: tt.bodySmall),
          ),
        ),
      ],
      const SizedBox(height: 26),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
        onPressed: _start,
        icon: const Icon(Symbols.rocket_launch_rounded, weight: 700),
        label: Text(_error != null ? 'Tentar de novo' : 'Exportar vídeo'),
      ),
      const SizedBox(height: 10),
      Text('O vídeo fica salvo no aparelho e vai para a galeria, no álbum KiwiKut+.',
          textAlign: TextAlign.center, style: tt.bodySmall),
    ]);
  }

  Widget _running(TextTheme tt) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        SizedBox(
          width: 170,
          height: 170,
          child: Stack(fit: StackFit.expand, children: [
            CircularProgressIndicator(
              value: _progress <= 0 ? null : _progress,
              strokeWidth: 12,
              strokeCap: StrokeCap.round,
              color: Kc.accentDeep,
              backgroundColor: Kc.accent.withValues(alpha: 0.25),
            ),
            Center(child: Text('${(_progress * 100).floor()}%', style: tt.displaySmall)),
          ]),
        ),
        const SizedBox(height: 26),
        Text('Montando seu vídeo', style: tt.titleLarge),
        const SizedBox(height: 6),
        Text('Deixe o app aberto até terminar.', style: tt.bodyMedium?.copyWith(color: Kc.muted)),
        const SizedBox(height: 26),
        OutlinedButton(
          onPressed: () => _exporter?.cancel(),
          child: const Text('Cancelar'),
        ),
      ]),
    );
  }

  Widget _done(TextTheme tt) {
    final p = _player;
    return ListView(padding: const EdgeInsets.all(20), children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(kRadius),
        child: ColoredBox(
          color: Colors.black,
          child: AspectRatio(
            aspectRatio: widget.project.aspectRatio,
            child: p != null && p.value.isInitialized
                ? GestureDetector(
                    onTap: () => p.value.isPlaying ? p.pause() : p.play(),
                    child: VideoPlayer(p),
                  )
                : const Center(child: CircularProgressIndicator(color: Kc.accent)),
          ),
        ),
      ),
      const SizedBox(height: 18),
      Row(children: [
        const Icon(Symbols.check_circle_rounded, color: Kc.green, fill: 1),
        const SizedBox(width: 8),
        Expanded(child: Text(_saved ? 'Pronto e salvo na galeria' : 'Pronto', style: tt.titleMedium)),
      ]),
      const SizedBox(height: 16),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: _share,
        icon: const Icon(Symbols.share_rounded, weight: 700),
        label: const Text('Compartilhar'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: _saved ? null : () => _saveToGallery(),
        icon: const Icon(Symbols.download_rounded),
        label: Text(_saved ? 'Já está na galeria' : 'Salvar na galeria'),
      ),
      const SizedBox(height: 10),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Voltar ao editor'),
      ),
    ]);
  }

  String _fmtDur(double s) {
    final m = s ~/ 60;
    final r = (s - m * 60).round();
    return m > 0 ? '$m min ${r}s' : '${r}s';
  }
}
