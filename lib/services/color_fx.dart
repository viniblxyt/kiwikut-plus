import '../models/project.dart';

/// Filtro pronto: uma matriz 3x3 de mistura de canais e ajustes base.
class FilterPreset {
  const FilterPreset(this.id, this.label, this.m,
      {this.b = 0, this.c = 1, this.s = 1});
  final String id;
  final String label;

  /// Matriz linha a linha: r', g', b' a partir de r, g, b.
  final List<double> m;
  final double b;
  final double c;
  final double s;
}

const _id = <double>[1, 0, 0, 0, 1, 0, 0, 0, 1];
const _gray = <double>[0.299, 0.587, 0.114, 0.299, 0.587, 0.114, 0.299, 0.587, 0.114];
const _sepia = <double>[0.393, 0.769, 0.189, 0.349, 0.686, 0.168, 0.272, 0.534, 0.131];

List<double> _mix(List<double> a, List<double> b, double t) =>
    List.generate(9, (i) => a[i] * (1 - t) + b[i] * t);

final filterPresets = <FilterPreset>[
  const FilterPreset('none', 'Original', _id),
  const FilterPreset('vivid', 'Vívido', _id, c: 1.12, s: 1.45),
  const FilterPreset('warm', 'Quente', [1.12, 0, 0, 0, 1.02, 0, 0, 0, 0.82],
      s: 1.08),
  const FilterPreset('cool', 'Frio', [0.88, 0, 0, 0, 1.0, 0, 0, 0, 1.16]),
  FilterPreset('vintage', 'Vintage', _mix(_id, _sepia, 0.55), c: 0.9, b: 0.03),
  const FilterPreset('sepia', 'Sépia', _sepia),
  const FilterPreset('bw', 'P&B', _gray),
  const FilterPreset('noir', 'Noir', _gray, c: 1.45, b: -0.04),
  const FilterPreset('fade', 'Fosco', _id, c: 0.78, s: 0.8, b: 0.06),
  const FilterPreset('golden', 'Dourado', [1.1, 0.08, 0, 0.04, 1.02, 0, 0, 0, 0.75],
      c: 1.05),
  const FilterPreset('rose', 'Rosé', [1.08, 0, 0.04, 0, 0.94, 0.02, 0.04, 0, 1.04],
      s: 1.05),
  const FilterPreset('kiwi', 'Kiwi', [0.96, 0.06, 0, 0.02, 1.08, 0, 0, 0.04, 0.86],
      s: 1.15, c: 1.06),
  const FilterPreset('night', 'Noturno', [0.8, 0, 0.1, 0, 0.9, 0.1, 0.05, 0.05, 1.2],
      b: -0.06, c: 1.1),
  const FilterPreset('cinema', 'Cinema', [1.05, 0, -0.05, -0.02, 1.0, 0.02, -0.05, 0.05, 1.05],
      c: 1.18, s: 0.85),
];

FilterPreset presetOf(String id) =>
    filterPresets.firstWhere((p) => p.id == id, orElse: () => filterPresets.first);

/// Matriz 4x5 (formato do Flutter) a partir de uma 3x3 sem deslocamento.
List<double> _fromMix(List<double> m) => [
      m[0], m[1], m[2], 0, 0, //
      m[3], m[4], m[5], 0, 0, //
      m[6], m[7], m[8], 0, 0, //
      0, 0, 0, 1, 0,
    ];

/// Aplica primeiro [b] e depois [a].
List<double> _compose(List<double> a, List<double> b) {
  final out = List<double>.filled(20, 0);
  for (var r = 0; r < 4; r++) {
    for (var c = 0; c < 5; c++) {
      double v = 0;
      for (var k = 0; k < 4; k++) {
        v += a[r * 5 + k] * b[k * 5 + c];
      }
      if (c == 4) v += a[r * 5 + 4];
      out[r * 5 + c] = v;
    }
  }
  return out;
}

List<double> _contrastBrightness(double c, double b) {
  final off = 255 * (0.5 - 0.5 * c) + 255 * b;
  return [
    c, 0, 0, 0, off, //
    0, c, 0, 0, off, //
    0, 0, c, 0, off, //
    0, 0, 0, 1, 0,
  ];
}

List<double> _saturation(double s) {
  const lr = 0.299, lg = 0.587, lb = 0.114;
  final sr = (1 - s) * lr, sg = (1 - s) * lg, sb = (1 - s) * lb;
  return [
    sr + s, sg, sb, 0, 0, //
    sr, sg + s, sb, 0, 0, //
    sr, sg, sb + s, 0, 0, //
    0, 0, 0, 1, 0,
  ];
}

/// Valores efetivos (filtro + ajustes do usuário).
(double, double, double) effectiveEq(VClip c) {
  final p = presetOf(c.filter);
  return (
    (p.b + c.brightness).clamp(-1.0, 1.0),
    (p.c * c.contrast).clamp(0.0, 3.0),
    (p.s * c.saturation).clamp(0.0, 3.0),
  );
}

bool hasColorWork(VClip c) {
  final (b, ct, s) = effectiveEq(c);
  return c.filter != 'none' ||
      b.abs() > 0.001 ||
      (ct - 1).abs() > 0.001 ||
      (s - 1).abs() > 0.001;
}

/// Matriz para pré-visualizar no app.
List<double> previewMatrix(VClip c) {
  final p = presetOf(c.filter);
  final (b, ct, s) = effectiveEq(c);
  var m = _fromMix(p.m);
  m = _compose(_contrastBrightness(ct, b), m);
  m = _compose(_saturation(s), m);
  return m;
}

String _n(double v) => v.toStringAsFixed(4);

/// Filtros equivalentes do FFmpeg, sem vírgula inicial.
List<String> ffmpegColorFilters(VClip c) {
  final out = <String>[];
  final p = presetOf(c.filter);
  final isId = List.generate(9, (i) => (p.m[i] - _id[i]).abs() < 1e-6).every((e) => e);
  if (!isId) {
    final m = p.m;
    out.add('colorchannelmixer=rr=${_n(m[0])}:rg=${_n(m[1])}:rb=${_n(m[2])}'
        ':gr=${_n(m[3])}:gg=${_n(m[4])}:gb=${_n(m[5])}'
        ':br=${_n(m[6])}:bg=${_n(m[7])}:bb=${_n(m[8])}');
  }
  final (b, ct, s) = effectiveEq(c);
  if (b.abs() > 0.001 || (ct - 1).abs() > 0.001 || (s - 1).abs() > 0.001) {
    out.add('eq=brightness=${_n(b)}:contrast=${_n(ct)}:saturation=${_n(s)}');
  }
  return out;
}
