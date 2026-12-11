import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../models/project.dart';
import '../services/storage.dart';
import 'editor_controller.dart';

/// Reprodução da prévia: um relógio próprio e players de vídeo e áudio
/// que seguem esse relógio.
class PreviewEngine extends ChangeNotifier {
  PreviewEngine(this.ed);

  final EditorController ed;
  final Map<String, VideoPlayerController> _videos = {};
  final Map<String, Future<void>> _videoInit = {};
  final Map<String, VideoPlayerController> _audios = {};
  final Map<String, Future<void>> _audioInit = {};
  final Map<String, DateTime> _lastUse = {};
  DateTime _lastScrubSeek = DateTime.fromMillisecondsSinceEpoch(0);
  bool _disposed = false;

  /// Clipe que aparece na prévia agora.
  VClip? currentClip;
  double currentLocal = 0;
  int currentIndex = -1;

  VideoPlayerController? controllerFor(VClip c) {
    final ctrl = _videos[c.path];
    if (ctrl == null || !ctrl.value.isInitialized) return null;
    return ctrl;
  }

  Future<void> _ensureVideo(String rel) {
    if (_videos.containsKey(rel)) return _videoInit[rel] ?? Future.value();
    final ctrl = VideoPlayerController.file(File(Store.abs(rel)),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _videos[rel] = ctrl;
    final f = ctrl.initialize().then((_) {
      if (_disposed) return;
      ctrl.setLooping(false);
      notifyListeners();
      sync(force: true);
    }).catchError((_) {});
    _videoInit[rel] = f;
    return f;
  }

  Future<void> _ensureAudio(AudioTrack a) {
    if (_audios.containsKey(a.id)) return _audioInit[a.id] ?? Future.value();
    final ctrl = VideoPlayerController.file(File(Store.abs(a.path)),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    _audios[a.id] = ctrl;
    final f = ctrl.initialize().then((_) {
      if (!_disposed) sync(force: true);
    }).catchError((_) {});
    _audioInit[a.id] = f;
    return f;
  }

  void play() {
    if (ed.duration <= 0) return;
    if (ed.position >= ed.duration - 0.05) ed.setPositionSilently(0);
    ed.playing = true;
    sync(force: true);
    ed.changed(save: false);
  }

  void pause() {
    ed.playing = false;
    for (final c in _videos.values) {
      if (c.value.isPlaying) c.pause();
    }
    for (final c in _audios.values) {
      if (c.value.isPlaying) c.pause();
    }
    sync(force: true);
    ed.changed(save: false);
  }

  void toggle() => ed.playing ? pause() : play();

  /// Chamado a cada quadro da tela enquanto toca.
  void tick(double dt) {
    if (!ed.playing) return;
    final next = ed.position + dt;
    if (next >= ed.duration) {
      ed.setPositionSilently(ed.duration);
      pause();
      return;
    }
    ed.setPositionSilently(next);
    sync();
  }

  /// Ajusta players ao tempo atual da timeline.
  void sync({bool force = false}) {
    if (_disposed) return;
    final p = ed.project;
    final t = ed.position;
    final hit = ed.clipAt(t);
    VClip? clip;
    double local = 0;
    if (hit != null) {
      clip = p.clips[hit.$1];
      local = hit.$2;
      currentIndex = hit.$1;
    } else {
      currentIndex = -1;
    }
    final changedClip = clip?.id != currentClip?.id;
    currentClip = clip;
    currentLocal = local;

    // Vídeo principal
    String? activePath;
    if (clip != null && clip.kind == ClipKind.video) {
      activePath = clip.path;
      _lastUse[clip.path] = DateTime.now();
      _ensureVideo(clip.path);
      final ctrl = controllerFor(clip);
      if (ctrl != null) {
        final want = Duration(
            microseconds: ((clip.inPoint + local * clip.speed) * 1e6).round());
        final vol = clip.muted ? 0.0 : clip.volume.clamp(0.0, 1.0);
        if (ctrl.value.volume != vol) ctrl.setVolume(vol);
        if (ed.playing) {
          if (ctrl.value.playbackSpeed != clip.speed) {
            ctrl.setPlaybackSpeed(clip.speed);
          }
          final drift = (ctrl.value.position - want).inMilliseconds.abs();
          if (!ctrl.value.isPlaying) {
            ctrl.seekTo(want);
            ctrl.play();
          } else if (drift > 350 || changedClip) {
            ctrl.seekTo(want);
          }
        } else {
          if (ctrl.value.isPlaying) ctrl.pause();
          final now = DateTime.now();
          final drift = (ctrl.value.position - want).inMilliseconds.abs();
          if (force ||
              (drift > 30 &&
                  now.difference(_lastScrubSeek).inMilliseconds > 70)) {
            _lastScrubSeek = now;
            ctrl.seekTo(want);
          }
        }
      }
      // Prepara o próximo clipe para a troca ser rápida.
      final ni = currentIndex + 1;
      if (ni < p.clips.length && p.clips[ni].kind == ClipKind.video) {
        _lastUse[p.clips[ni].path] = DateTime.now();
        _ensureVideo(p.clips[ni].path);
      }
    }
    for (final e in _videos.entries) {
      if (e.key != activePath && e.value.value.isPlaying) e.value.pause();
    }

    // Faixas de áudio
    for (final a in p.audios) {
      final inside = t >= a.start && t < a.end;
      if (!inside) {
        final c = _audios[a.id];
        if (c != null && c.value.isPlaying) c.pause();
        continue;
      }
      _ensureAudio(a);
      final c = _audios[a.id];
      if (c == null || !c.value.isInitialized) continue;
      final want =
          Duration(microseconds: ((a.inPoint + t - a.start) * 1e6).round());
      double vol = a.volume;
      if (a.fadeIn > 0 && t - a.start < a.fadeIn) {
        vol *= (t - a.start) / a.fadeIn;
      }
      if (a.fadeOut > 0 && a.end - t < a.fadeOut) vol *= (a.end - t) / a.fadeOut;
      vol = vol.clamp(0.0, 1.0);
      if ((c.value.volume - vol).abs() > 0.02) c.setVolume(vol);
      if (ed.playing) {
        final drift = (c.value.position - want).inMilliseconds.abs();
        if (!c.value.isPlaying) {
          c.seekTo(want);
          c.play();
        } else if (drift > 400) {
          c.seekTo(want);
        }
      } else if (c.value.isPlaying) {
        c.pause();
      }
    }
    // Remove players de faixas apagadas.
    final ids = p.audios.map((a) => a.id).toSet();
    for (final id in _audios.keys.where((k) => !ids.contains(k)).toList()) {
      _audios.remove(id)?.dispose();
      _audioInit.remove(id);
    }
    _trimPool(activePath);
    if (changedClip) notifyListeners();
  }

  /// Mantém poucos players de vídeo abertos para não pesar a memória.
  void _trimPool(String? active) {
    if (_videos.length <= 3) return;
    final keys = _videos.keys.where((k) => k != active).toList()
      ..sort((a, b) => (_lastUse[a] ?? DateTime(2000))
          .compareTo(_lastUse[b] ?? DateTime(2000)));
    while (_videos.length > 3 && keys.isNotEmpty) {
      final k = keys.removeAt(0);
      _videos.remove(k)?.dispose();
      _videoInit.remove(k);
    }
  }

  /// Força recarregar um áudio (depois de cortar ou trocar o arquivo).
  void resetAudio(String id) {
    _audios.remove(id)?.dispose();
    _audioInit.remove(id);
  }

  @override
  void dispose() {
    _disposed = true;
    for (final c in _videos.values) {
      c.dispose();
    }
    for (final c in _audios.values) {
      c.dispose();
    }
    _videos.clear();
    _audios.clear();
    super.dispose();
  }
}
