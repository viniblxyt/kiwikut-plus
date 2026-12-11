import 'dart:math' as math;

/// Gera um identificador curto e único o bastante para itens do projeto.
String newId() {
  final r = math.Random();
  final t = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final s = List.generate(6, (_) => r.nextInt(36).toRadixString(36)).join();
  return '$t$s';
}

double _d(dynamic v, [double def = 0]) => v is num ? v.toDouble() : def;
int _i(dynamic v, [int def = 0]) => v is num ? v.toInt() : def;
bool _b(dynamic v, [bool def = false]) => v is bool ? v : def;
String _s(dynamic v, [String def = '']) => v is String ? v : def;

enum ClipKind { video, image, color }

/// Tipo de enquadramento do clipe dentro do canvas.
enum FitMode { fit, fill, blur }

/// Transição aplicada no começo do clipe (entre o clipe anterior e este).
enum TransitionKind { none, black, white }

/// Um clipe da trilha principal.
class VClip {
  VClip({
    required this.id,
    required this.kind,
    this.path = '',
    this.mediaId = '',
    this.srcDuration = 3,
    this.inPoint = 0,
    this.outPoint = 3,
    this.speed = 1,
    this.volume = 1,
    this.muted = false,
    this.hasAudio = false,
    this.width = 1080,
    this.height = 1920,
    this.color = 0xFF101514,
    this.brightness = 0,
    this.contrast = 1,
    this.saturation = 1,
    this.blur = 0,
    this.vignette = false,
    this.filter = 'none',
    this.rotation = 0,
    this.flipH = false,
    this.flipV = false,
    this.fit = FitMode.fit,
    this.transition = TransitionKind.none,
    this.transitionDuration = 0.6,
    this.zoom = 1,
  });

  String id;
  ClipKind kind;
  String path;
  String mediaId;
  double srcDuration;
  double inPoint;
  double outPoint;
  double speed;
  double volume;
  bool muted;
  bool hasAudio;
  int width;
  int height;
  int color;
  double brightness;
  double contrast;
  double saturation;
  double blur;
  bool vignette;
  String filter;
  int rotation;
  bool flipH;
  bool flipV;
  FitMode fit;
  TransitionKind transition;
  double transitionDuration;
  double zoom;

  /// Duração do clipe na timeline, já com a velocidade aplicada.
  double get duration => (outPoint - inPoint) / speed;

  bool get isVideo => kind == ClipKind.video;

  /// Largura e altura já considerando a rotação escolhida pelo usuário.
  int get displayWidth => rotation % 180 == 0 ? width : height;
  int get displayHeight => rotation % 180 == 0 ? height : width;

  VClip copy({String? newIdValue}) =>
      VClip.fromJson(toJson())..id = newIdValue ?? newId();

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'path': path,
        'mediaId': mediaId,
        'srcDuration': srcDuration,
        'inPoint': inPoint,
        'outPoint': outPoint,
        'speed': speed,
        'volume': volume,
        'muted': muted,
        'hasAudio': hasAudio,
        'width': width,
        'height': height,
        'color': color,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'blur': blur,
        'vignette': vignette,
        'filter': filter,
        'rotation': rotation,
        'flipH': flipH,
        'flipV': flipV,
        'fit': fit.name,
        'transition': transition.name,
        'transitionDuration': transitionDuration,
        'zoom': zoom,
      };

  factory VClip.fromJson(Map<String, dynamic> j) => VClip(
        id: _s(j['id'], newId()),
        kind: ClipKind.values.firstWhere((k) => k.name == j['kind'],
            orElse: () => ClipKind.video),
        path: _s(j['path']),
        mediaId: _s(j['mediaId']),
        srcDuration: _d(j['srcDuration'], 3),
        inPoint: _d(j['inPoint']),
        outPoint: _d(j['outPoint'], 3),
        speed: _d(j['speed'], 1),
        volume: _d(j['volume'], 1),
        muted: _b(j['muted']),
        hasAudio: _b(j['hasAudio']),
        width: _i(j['width'], 1080),
        height: _i(j['height'], 1920),
        color: _i(j['color'], 0xFF101514),
        brightness: _d(j['brightness']),
        contrast: _d(j['contrast'], 1),
        saturation: _d(j['saturation'], 1),
        blur: _d(j['blur']),
        vignette: _b(j['vignette']),
        filter: _s(j['filter'], 'none'),
        rotation: _i(j['rotation']),
        flipH: _b(j['flipH']),
        flipV: _b(j['flipV']),
        fit: FitMode.values.firstWhere((k) => k.name == j['fit'],
            orElse: () => FitMode.fit),
        transition: TransitionKind.values.firstWhere(
            (k) => k.name == j['transition'],
            orElse: () => TransitionKind.none),
        transitionDuration: _d(j['transitionDuration'], 0.6),
        zoom: _d(j['zoom'], 1),
      );
}

enum OverlayKind { text, sticker, caption }

/// Textos, legendas e figurinhas que ficam sobre o vídeo.
class OverlayItem {
  OverlayItem({
    required this.id,
    required this.kind,
    this.text = 'Texto',
    this.font = 'Nunito',
    this.fontSize = 0.06,
    this.color = 0xFFFFFFFF,
    this.bgColor = 0x00000000,
    this.strokeColor = 0xFF101514,
    this.strokeWidth = 0,
    this.shadow = true,
    this.align = 'center',
    this.x = 0.5,
    this.y = 0.5,
    this.scale = 1,
    this.rotation = 0,
    this.start = 0,
    this.end = 3,
    this.opacity = 1,
    this.fadeIn = 0,
    this.fadeOut = 0,
  });

  String id;
  OverlayKind kind;
  String text;
  String font;

  /// Tamanho da fonte como fração da altura do canvas.
  double fontSize;
  int color;
  int bgColor;
  int strokeColor;
  double strokeWidth;
  bool shadow;
  String align;

  /// Centro do item, de 0 a 1 em relação ao canvas.
  double x;
  double y;
  double scale;
  double rotation;
  double start;
  double end;
  double opacity;
  double fadeIn;
  double fadeOut;

  double get duration => end - start;

  OverlayItem copy() => OverlayItem.fromJson(toJson())..id = newId();

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'text': text,
        'font': font,
        'fontSize': fontSize,
        'color': color,
        'bgColor': bgColor,
        'strokeColor': strokeColor,
        'strokeWidth': strokeWidth,
        'shadow': shadow,
        'align': align,
        'x': x,
        'y': y,
        'scale': scale,
        'rotation': rotation,
        'start': start,
        'end': end,
        'opacity': opacity,
        'fadeIn': fadeIn,
        'fadeOut': fadeOut,
      };

  factory OverlayItem.fromJson(Map<String, dynamic> j) => OverlayItem(
        id: _s(j['id'], newId()),
        kind: OverlayKind.values.firstWhere((k) => k.name == j['kind'],
            orElse: () => OverlayKind.text),
        text: _s(j['text'], 'Texto'),
        font: _s(j['font'], 'Nunito'),
        fontSize: _d(j['fontSize'], 0.06),
        color: _i(j['color'], 0xFFFFFFFF),
        bgColor: _i(j['bgColor']),
        strokeColor: _i(j['strokeColor'], 0xFF101514),
        strokeWidth: _d(j['strokeWidth']),
        shadow: _b(j['shadow'], true),
        align: _s(j['align'], 'center'),
        x: _d(j['x'], 0.5),
        y: _d(j['y'], 0.5),
        scale: _d(j['scale'], 1),
        rotation: _d(j['rotation']),
        start: _d(j['start']),
        end: _d(j['end'], 3),
        opacity: _d(j['opacity'], 1),
        fadeIn: _d(j['fadeIn']),
        fadeOut: _d(j['fadeOut']),
      );
}

enum AudioKind { music, voice, extracted, sound }

/// Faixa de áudio extra (música, voz gravada, som extraído).
class AudioTrack {
  AudioTrack({
    required this.id,
    required this.path,
    required this.name,
    this.kind = AudioKind.music,
    this.srcDuration = 0,
    this.inPoint = 0,
    this.outPoint = 0,
    this.start = 0,
    this.volume = 1,
    this.fadeIn = 0,
    this.fadeOut = 0,
    this.wavePath = '',
  });

  String id;
  String path;
  String name;
  AudioKind kind;
  double srcDuration;
  double inPoint;
  double outPoint;
  double start;
  double volume;
  double fadeIn;
  double fadeOut;
  String wavePath;

  double get duration => outPoint - inPoint;
  double get end => start + duration;

  AudioTrack copy() => AudioTrack.fromJson(toJson())..id = newId();

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'name': name,
        'kind': kind.name,
        'srcDuration': srcDuration,
        'inPoint': inPoint,
        'outPoint': outPoint,
        'start': start,
        'volume': volume,
        'fadeIn': fadeIn,
        'fadeOut': fadeOut,
        'wavePath': wavePath,
      };

  factory AudioTrack.fromJson(Map<String, dynamic> j) => AudioTrack(
        id: _s(j['id'], newId()),
        path: _s(j['path']),
        name: _s(j['name'], 'Áudio'),
        kind: AudioKind.values.firstWhere((k) => k.name == j['kind'],
            orElse: () => AudioKind.music),
        srcDuration: _d(j['srcDuration']),
        inPoint: _d(j['inPoint']),
        outPoint: _d(j['outPoint']),
        start: _d(j['start']),
        volume: _d(j['volume'], 1),
        fadeIn: _d(j['fadeIn']),
        fadeOut: _d(j['fadeOut']),
        wavePath: _s(j['wavePath']),
      );
}

/// Arquivo importado para a biblioteca do projeto.
class MediaItem {
  MediaItem({
    required this.id,
    required this.path,
    required this.name,
    required this.kind,
    this.duration = 0,
    this.width = 0,
    this.height = 0,
    this.hasAudio = false,
    this.thumbPath = '',
    this.stripDir = '',
    this.stripCount = 0,
  });

  String id;
  String path;
  String name;

  /// video, image ou audio
  String kind;
  double duration;
  int width;
  int height;
  bool hasAudio;
  String thumbPath;

  /// Pasta com quadros para a faixa de miniaturas da timeline.
  String stripDir;
  int stripCount;

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'name': name,
        'kind': kind,
        'duration': duration,
        'width': width,
        'height': height,
        'hasAudio': hasAudio,
        'thumbPath': thumbPath,
        'stripDir': stripDir,
        'stripCount': stripCount,
      };

  factory MediaItem.fromJson(Map<String, dynamic> j) => MediaItem(
        id: _s(j['id'], newId()),
        path: _s(j['path']),
        name: _s(j['name']),
        kind: _s(j['kind'], 'video'),
        duration: _d(j['duration']),
        width: _i(j['width']),
        height: _i(j['height']),
        hasAudio: _b(j['hasAudio']),
        thumbPath: _s(j['thumbPath']),
        stripDir: _s(j['stripDir']),
        stripCount: _i(j['stripCount']),
      );
}

/// Proporções disponíveis para o canvas.
class AspectOption {
  const AspectOption(this.id, this.label, this.w, this.h, this.icon);
  final String id;
  final String label;
  final int w;
  final int h;
  final String icon;
}

const aspectOptions = <AspectOption>[
  AspectOption('9:16', '9:16', 9, 16, 'Stories'),
  AspectOption('16:9', '16:9', 16, 9, 'YouTube'),
  AspectOption('1:1', '1:1', 1, 1, 'Quadrado'),
  AspectOption('4:5', '4:5', 4, 5, 'Feed'),
  AspectOption('3:4', '3:4', 3, 4, 'Retrato'),
  AspectOption('4:3', '4:3', 4, 3, 'Clássico'),
  AspectOption('21:9', '21:9', 21, 9, 'Cinema'),
];

class Project {
  Project({
    required this.id,
    required this.name,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.aspect = '9:16',
    this.bgColor = 0xFF000000,
    List<VClip>? clips,
    List<OverlayItem>? overlays,
    List<AudioTrack>? audios,
    List<MediaItem>? media,
    this.trashed = false,
    this.trashedAt,
    this.thumbPath = '',
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now(),
        clips = clips ?? [],
        overlays = overlays ?? [],
        audios = audios ?? [],
        media = media ?? [];

  String id;
  String name;
  DateTime createdAt;
  DateTime updatedAt;
  String aspect;
  int bgColor;
  List<VClip> clips;
  List<OverlayItem> overlays;
  List<AudioTrack> audios;
  List<MediaItem> media;
  bool trashed;
  DateTime? trashedAt;
  String thumbPath;

  double get videoDuration =>
      clips.fold<double>(0, (sum, c) => sum + c.duration);

  /// Duração total: a trilha principal manda. Sem clipes, os textos
  /// e áudios definem o tamanho.
  double get duration {
    final v = videoDuration;
    if (v > 0) return v;
    double m = 0;
    for (final o in overlays) {
      m = math.max(m, o.end);
    }
    for (final a in audios) {
      m = math.max(m, a.end);
    }
    return m;
  }

  /// Início de cada clipe na timeline.
  List<double> clipStarts() {
    final out = <double>[];
    double t = 0;
    for (final c in clips) {
      out.add(t);
      t += c.duration;
    }
    return out;
  }

  /// Razão largura/altura do canvas.
  double get aspectRatio {
    final o = aspectOptions.firstWhere((a) => a.id == aspect,
        orElse: () => aspectOptions.first);
    return o.w / o.h;
  }

  /// Tamanho de saída com o lado menor igual a [shortSide], sempre par.
  (int, int) outputSize(int shortSide) {
    final r = aspectRatio;
    int w, h;
    if (r >= 1) {
      h = shortSide;
      w = (shortSide * r).round();
    } else {
      w = shortSide;
      h = (shortSide / r).round();
    }
    w -= w % 2;
    h -= h % 2;
    return (w, h);
  }

  Map<String, dynamic> toJson() => {
        'version': 1,
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'aspect': aspect,
        'bgColor': bgColor,
        'clips': clips.map((c) => c.toJson()).toList(),
        'overlays': overlays.map((o) => o.toJson()).toList(),
        'audios': audios.map((a) => a.toJson()).toList(),
        'media': media.map((m) => m.toJson()).toList(),
        'trashed': trashed,
        'trashedAt': trashedAt?.toIso8601String(),
        'thumbPath': thumbPath,
      };

  factory Project.fromJson(Map<String, dynamic> j) => Project(
        id: _s(j['id'], newId()),
        name: _s(j['name'], 'Kut'),
        createdAt: DateTime.tryParse(_s(j['createdAt'])),
        updatedAt: DateTime.tryParse(_s(j['updatedAt'])),
        aspect: _s(j['aspect'], '9:16'),
        bgColor: _i(j['bgColor'], 0xFF000000),
        clips: (j['clips'] as List? ?? [])
            .map((e) => VClip.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        overlays: (j['overlays'] as List? ?? [])
            .map((e) =>
                OverlayItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        audios: (j['audios'] as List? ?? [])
            .map((e) =>
                AudioTrack.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        media: (j['media'] as List? ?? [])
            .map(
                (e) => MediaItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        trashed: _b(j['trashed']),
        trashedAt: j['trashedAt'] is String
            ? DateTime.tryParse(j['trashedAt'] as String)
            : null,
        thumbPath: _s(j['thumbPath']),
      );
}
