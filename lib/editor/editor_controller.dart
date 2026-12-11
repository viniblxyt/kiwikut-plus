import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/project.dart';
import '../services/media.dart';
import '../services/storage.dart';

enum SelKind { none, clip, overlay, audio }

/// Estado do editor: projeto, seleção, cursor de tempo e histórico.
class EditorController extends ChangeNotifier {
  EditorController(this.project);

  Project project;

  double _position = 0;
  bool playing = false;

  /// Avisa a cada mudança de tempo (inclusive durante a reprodução).
  final ValueNotifier<double> clock = ValueNotifier(0);
  SelKind selKind = SelKind.none;
  String? selId;

  /// Pixels por segundo na timeline.
  double pps = 64;
  int revision = 0;

  final List<String> _undo = [];
  final List<String> _redo = [];
  Timer? _saveTimer;
  bool dirty = false;
  bool busy = false;
  String? busyLabel;

  double get position => _position;
  double get duration => project.duration;

  set position(double v) {
    final d = duration;
    _position = v.clamp(0.0, d <= 0 ? 0.0 : d);
    clock.value = _position;
    notifyListeners();
  }

  /// Muda o tempo sem avisar a tela (usado pelo relógio da reprodução).
  void setPositionSilently(double v) {
    final d = duration;
    _position = v.clamp(0.0, d <= 0 ? 0.0 : d);
    clock.value = _position;
  }

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  // ---------------- histórico ----------------

  String _snap() => jsonEncode(project.toJson());

  void _restore(String s) {
    final j = Map<String, dynamic>.from(jsonDecode(s) as Map);
    final keepName = project.name;
    project = Project.fromJson(j)..name = keepName;
    if (selId != null && _findSelected() == null) clearSelection(notify: false);
    _position = _position.clamp(0.0, math.max(0.0, duration));
  }

  /// Guarda o estado atual antes de uma mudança (para desfazer).
  void checkpoint() {
    _undo.add(_snap());
    if (_undo.length > 80) _undo.removeAt(0);
    _redo.clear();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_snap());
    _restore(_undo.removeLast());
    changed();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_snap());
    _restore(_redo.removeLast());
    changed();
  }

  /// Avisa a tela e agenda o salvamento automático.
  void changed({bool save = true}) {
    revision++;
    if (save) {
      dirty = true;
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(milliseconds: 900), () => this.save());
    }
    notifyListeners();
  }

  Future<void> save() async {
    _saveTimer?.cancel();
    await _updateProjectThumb();
    await Store.save(project);
    dirty = false;
  }

  Future<void> _updateProjectThumb() async {
    String thumb = '';
    for (final c in project.clips) {
      final m = mediaOf(c);
      if (m != null && m.thumbPath.isNotEmpty) {
        thumb = m.thumbPath;
        break;
      }
    }
    project.thumbPath = thumb;
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    clock.dispose();
    super.dispose();
  }

  void setBusy(String? label) {
    busy = label != null;
    busyLabel = label;
    notifyListeners();
  }

  // ---------------- seleção ----------------

  void select(SelKind k, String? id) {
    selKind = id == null ? SelKind.none : k;
    selId = id;
    notifyListeners();
  }

  void clearSelection({bool notify = true}) {
    selKind = SelKind.none;
    selId = null;
    if (notify) notifyListeners();
  }

  Object? _findSelected() => switch (selKind) {
        SelKind.clip => selectedClip,
        SelKind.overlay => selectedOverlay,
        SelKind.audio => selectedAudio,
        SelKind.none => null,
      };

  VClip? get selectedClip => selKind == SelKind.clip
      ? project.clips.where((c) => c.id == selId).firstOrNull
      : null;
  OverlayItem? get selectedOverlay => selKind == SelKind.overlay
      ? project.overlays.where((c) => c.id == selId).firstOrNull
      : null;
  AudioTrack? get selectedAudio => selKind == SelKind.audio
      ? project.audios.where((c) => c.id == selId).firstOrNull
      : null;

  MediaItem? mediaOf(VClip c) =>
      project.media.where((m) => m.id == c.mediaId).firstOrNull;

  int clipIndex(String id) => project.clips.indexWhere((c) => c.id == id);

  /// Clipe sob o cursor e o tempo dentro dele.
  (int, double)? clipAt(double t) {
    final clips = project.clips;
    if (clips.isEmpty) return null;
    double start = 0;
    for (var i = 0; i < clips.length; i++) {
      final d = clips[i].duration;
      if (t < start + d || i == clips.length - 1) {
        return (i, (t - start).clamp(0.0, d));
      }
      start += d;
    }
    return null;
  }

  double clipStart(int index) {
    double s = 0;
    for (var i = 0; i < index; i++) {
      s += project.clips[i].duration;
    }
    return s;
  }

  // ---------------- clipes ----------------

  VClip clipFromMedia(MediaItem m) {
    if (m.kind == 'image') {
      return VClip(
        id: newId(),
        kind: ClipKind.image,
        path: m.path,
        mediaId: m.id,
        srcDuration: 3600,
        inPoint: 0,
        outPoint: 3,
        width: m.width,
        height: m.height,
        fit: FitMode.fit,
      );
    }
    return VClip(
      id: newId(),
      kind: ClipKind.video,
      path: m.path,
      mediaId: m.id,
      srcDuration: m.duration,
      inPoint: 0,
      outPoint: m.duration,
      hasAudio: m.hasAudio,
      width: m.width,
      height: m.height,
    );
  }

  /// Coloca a mídia na trilha principal (no fim ou depois do clipe atual).
  void addClips(List<MediaItem> items, {bool atPlayhead = false}) {
    if (items.isEmpty) return;
    checkpoint();
    var insertAt = project.clips.length;
    if (atPlayhead && project.clips.isNotEmpty) {
      final hit = clipAt(_position);
      if (hit != null) insertAt = hit.$1 + 1;
    }
    final firstEmpty = project.clips.isEmpty;
    for (final m in items) {
      if (m.kind == 'audio') continue;
      project.clips.insert(insertAt++, clipFromMedia(m));
    }
    if (firstEmpty) _autoAspect();
    changed();
  }

  /// No primeiro vídeo, ajusta a proporção ao formato dele.
  void _autoAspect() {
    if (project.clips.isEmpty) return;
    final c = project.clips.first;
    if (c.width <= 0 || c.height <= 0) return;
    final r = c.displayWidth / c.displayHeight;
    var best = aspectOptions.first;
    var bestDiff = double.infinity;
    for (final a in aspectOptions) {
      final diff = (a.w / a.h - r).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = a;
      }
    }
    project.aspect = best.id;
  }

  void addColorClip(int color, {double seconds = 3}) {
    checkpoint();
    final c = VClip(
      id: newId(),
      kind: ClipKind.color,
      color: color,
      srcDuration: 3600,
      inPoint: 0,
      outPoint: seconds,
    );
    final hit = clipAt(_position);
    project.clips.insert(hit == null ? project.clips.length : hit.$1 + 1, c);
    select(SelKind.clip, c.id);
    changed();
  }

  bool splitAtPlayhead() {
    final t = _position;
    switch (selKind) {
      case SelKind.overlay:
        final o = selectedOverlay;
        if (o == null || t <= o.start + 0.05 || t >= o.end - 0.05) return false;
        checkpoint();
        final b = o.copy()..start = t;
        o.end = t;
        project.overlays.insert(project.overlays.indexOf(o) + 1, b);
        changed();
        return true;
      case SelKind.audio:
        final a = selectedAudio;
        if (a == null || t <= a.start + 0.05 || t >= a.end - 0.05) return false;
        checkpoint();
        final local = t - a.start;
        final b = a.copy()
          ..inPoint = a.inPoint + local
          ..start = t
          ..fadeIn = 0;
        a.outPoint = a.inPoint + local;
        a.fadeOut = 0;
        project.audios.insert(project.audios.indexOf(a) + 1, b);
        changed();
        return true;
      default:
        final hit = clipAt(t);
        if (hit == null) return false;
        final (i, local) = hit;
        final c = project.clips[i];
        if (local <= 0.05 || local >= c.duration - 0.05) return false;
        checkpoint();
        final srcCut = c.inPoint + local * c.speed;
        final b = c.copy()
          ..inPoint = srcCut
          ..transition = TransitionKind.none;
        c.outPoint = srcCut;
        project.clips.insert(i + 1, b);
        select(SelKind.clip, b.id);
        changed();
        return true;
    }
  }

  void deleteSelected() {
    switch (selKind) {
      case SelKind.clip:
        checkpoint();
        project.clips.removeWhere((c) => c.id == selId);
      case SelKind.overlay:
        checkpoint();
        project.overlays.removeWhere((c) => c.id == selId);
      case SelKind.audio:
        checkpoint();
        project.audios.removeWhere((c) => c.id == selId);
      case SelKind.none:
        return;
    }
    clearSelection(notify: false);
    _position = _position.clamp(0.0, math.max(0.0, duration));
    changed();
  }

  void duplicateSelected() {
    switch (selKind) {
      case SelKind.clip:
        final c = selectedClip;
        if (c == null) return;
        checkpoint();
        final b = c.copy();
        project.clips.insert(clipIndex(c.id) + 1, b);
        select(SelKind.clip, b.id);
      case SelKind.overlay:
        final o = selectedOverlay;
        if (o == null) return;
        checkpoint();
        final b = o.copy()
          ..x = (o.x + 0.04).clamp(0.0, 1.0)
          ..y = (o.y + 0.04).clamp(0.0, 1.0);
        project.overlays.add(b);
        select(SelKind.overlay, b.id);
      case SelKind.audio:
        final a = selectedAudio;
        if (a == null) return;
        checkpoint();
        final b = a.copy()..start = a.end;
        project.audios.add(b);
        select(SelKind.audio, b.id);
      case SelKind.none:
        return;
    }
    changed();
  }

  void moveClip(String id, int dir) {
    final i = clipIndex(id);
    final j = i + dir;
    if (i < 0 || j < 0 || j >= project.clips.length) return;
    checkpoint();
    final c = project.clips.removeAt(i);
    project.clips.insert(j, c);
    _position = clipStart(j);
    changed();
  }

  /// Mudança simples em uma propriedade, com histórico.
  void edit(void Function() fn, {bool history = true}) {
    if (history) checkpoint();
    fn();
    changed();
  }

  /// Para sliders: guarda o histórico uma vez no começo do arraste.
  bool _live = false;
  void beginLive() {
    if (_live) return;
    _live = true;
    checkpoint();
  }

  void live(void Function() fn) {
    if (!_live) beginLive();
    fn();
    changed(save: false);
  }

  void endLive() {
    if (!_live) return;
    _live = false;
    changed();
  }

  void setSpeed(VClip c, double s) {
    final oldDur = c.duration;
    c.speed = s;
    // Mantém o trecho dentro do arquivo original.
    if (c.outPoint > c.srcDuration) c.outPoint = c.srcDuration;
    if (oldDur <= 0) return;
  }

  // ---------------- textos ----------------

  OverlayItem addText(
      {String text = 'Seu texto', OverlayKind kind = OverlayKind.text}) {
    checkpoint();
    final start = _position;
    final len = duration > 0 ? math.min(3.0, math.max(1.0, duration - start)) : 3.0;
    final o = OverlayItem(
      id: newId(),
      kind: kind,
      text: text,
      start: start,
      end: start + len,
    );
    if (kind == OverlayKind.caption) {
      o
        ..y = 0.8
        ..fontSize = 0.042
        ..strokeWidth = 0.8
        ..shadow = false
        ..color = 0xFFFFFFFF;
    } else if (kind == OverlayKind.sticker) {
      o
        ..fontSize = 0.12
        ..shadow = false;
    } else {
      o
        ..fontSize = 0.065
        ..strokeWidth = 0;
    }
    project.overlays.add(o);
    select(SelKind.overlay, o.id);
    changed();
    return o;
  }

  // ---------------- áudio ----------------

  Future<AudioTrack?> addAudioFile(String projectId, MediaItem m,
      {AudioKind kind = AudioKind.music, double? at}) async {
    final wave = await Media.waveform(projectId, Store.abs(m.path));
    checkpoint();
    final a = AudioTrack(
      id: newId(),
      path: m.path,
      name: m.name,
      kind: kind,
      srcDuration: m.duration,
      inPoint: 0,
      outPoint: m.duration,
      start: at ?? _position,
      wavePath: wave,
    );
    // Música não passa do fim do vídeo, a menos que o projeto esteja vazio.
    if (project.videoDuration > 0 && a.end > project.videoDuration && kind == AudioKind.music) {
      a.outPoint = a.inPoint + math.max(0.5, project.videoDuration - a.start);
    }
    project.audios.add(a);
    select(SelKind.audio, a.id);
    changed();
    return a;
  }

  /// Separa o som do clipe em uma faixa própria e silencia o clipe.
  Future<String?> extractAudio(VClip c) async {
    if (!c.hasAudio) return 'Esse clipe não tem som.';
    if ((c.speed - 1).abs() > 0.001) {
      return 'Volte a velocidade para 1x antes de extrair o som.';
    }
    final i = clipIndex(c.id);
    if (i < 0) return null;
    final wave = await Media.waveform(project.id, Store.abs(c.path));
    checkpoint();
    final a = AudioTrack(
      id: newId(),
      path: c.path,
      name: 'Som extraído',
      kind: AudioKind.extracted,
      srcDuration: c.srcDuration,
      inPoint: c.inPoint,
      outPoint: c.outPoint,
      start: clipStart(i),
      volume: c.volume,
      wavePath: wave,
    );
    c.muted = true;
    project.audios.add(a);
    select(SelKind.audio, a.id);
    changed();
    return null;
  }

  /// Cria uma foto do quadro atual e insere 2 s dela no lugar.
  Future<String?> freezeFrame() async {
    final hit = clipAt(_position);
    if (hit == null) return 'Coloque o cursor sobre um vídeo.';
    final (i, local) = hit;
    final c = project.clips[i];
    if (c.kind != ClipKind.video) return 'Congelar funciona em vídeos.';
    final dir = await Store.mediaDir(project.id);
    final id = newId();
    final out = '$dir/$id.png';
    final ok = await Media.fullFrameAt(
        Store.abs(c.path), c.inPoint + local * c.speed, out);
    if (!ok) return 'Não foi possível capturar o quadro.';
    final m = MediaItem(
      id: id,
      path: Store.rel(out),
      name: 'Quadro congelado',
      kind: 'image',
      duration: 2,
      width: c.width,
      height: c.height,
      thumbPath: Store.rel(out),
    );
    project.media.add(m);
    checkpoint();
    // Divide o clipe no cursor e põe a foto no meio.
    final srcCut = c.inPoint + local * c.speed;
    final frame = clipFromMedia(m)
      ..outPoint = 2
      ..fit = c.fit
      ..filter = c.filter
      ..brightness = c.brightness
      ..contrast = c.contrast
      ..saturation = c.saturation
      ..rotation = c.rotation
      ..flipH = c.flipH
      ..flipV = c.flipV
      ..zoom = c.zoom;
    if (local > 0.05 && local < c.duration - 0.05) {
      final b = c.copy()
        ..inPoint = srcCut
        ..transition = TransitionKind.none;
      c.outPoint = srcCut;
      project.clips.insert(i + 1, frame);
      project.clips.insert(i + 2, b);
    } else {
      project.clips.insert(local <= 0.05 ? i : i + 1, frame);
    }
    select(SelKind.clip, frame.id);
    changed();
    return null;
  }

  /// Distribui itens em faixas sem sobreposição (para desenhar a timeline).
  static List<int> lanes<T>(
      List<T> items, double Function(T) start, double Function(T) end) {
    final laneEnds = <double>[];
    final out = List<int>.filled(items.length, 0);
    final order = List.generate(items.length, (i) => i)
      ..sort((a, b) => start(items[a]).compareTo(start(items[b])));
    for (final i in order) {
      final s = start(items[i]);
      var lane = laneEnds.indexWhere((e) => e <= s + 0.001);
      if (lane < 0) {
        laneEnds.add(end(items[i]));
        lane = laneEnds.length - 1;
      } else {
        laneEnds[lane] = end(items[i]);
      }
      out[i] = lane;
    }
    return out;
  }
}
