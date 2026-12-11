import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/project.dart';

/// Guarda projetos e mídias dentro da pasta do app.
///
/// Os caminhos ficam salvos relativos à pasta raiz, porque no iPhone o
/// endereço da pasta do app muda entre atualizações.
class Store {
  Store._();

  static late String rootPath;
  static Map<String, dynamic> _settings = {};

  static Future<void> init() async {
    final docs = await getApplicationDocumentsDirectory();
    rootPath = '${docs.path}/kiwikut';
    await Directory('$rootPath/projects').create(recursive: true);
    await Directory('$rootPath/exports').create(recursive: true);
    final f = File('$rootPath/settings.json');
    if (await f.exists()) {
      try {
        _settings = Map<String, dynamic>.from(
            jsonDecode(await f.readAsString()) as Map);
      } catch (_) {
        _settings = {};
      }
    }
  }

  static String abs(String rel) {
    if (rel.isEmpty) return rel;
    if (rel.startsWith('/')) return rel;
    return '$rootPath/$rel';
  }

  static String rel(String absolute) {
    final prefix = '$rootPath/';
    return absolute.startsWith(prefix)
        ? absolute.substring(prefix.length)
        : absolute;
  }

  static String projectDirRel(String id) => 'projects/$id';
  static String projectDir(String id) => abs(projectDirRel(id));

  static Future<String> mediaDir(String projectId) async {
    final d = Directory('${projectDir(projectId)}/media');
    await d.create(recursive: true);
    return d.path;
  }

  static Future<String> cacheDir(String projectId) async {
    final d = Directory('${projectDir(projectId)}/cache');
    await d.create(recursive: true);
    return d.path;
  }

  static String get exportsDir => '$rootPath/exports';

  // ---------- configurações ----------

  static T setting<T>(String key, T def) {
    final v = _settings[key];
    return v is T ? v : def;
  }

  static Future<void> setSetting(String key, Object? value) async {
    _settings[key] = value;
    await File('$rootPath/settings.json').writeAsString(jsonEncode(_settings));
  }

  // ---------- projetos ----------

  static Future<List<Project>> listProjects() async {
    final dir = Directory('$rootPath/projects');
    final out = <Project>[];
    if (!await dir.exists()) return out;
    await for (final e in dir.list()) {
      if (e is! Directory) continue;
      final f = File('${e.path}/project.json');
      if (!await f.exists()) continue;
      try {
        final j = jsonDecode(await f.readAsString());
        out.add(Project.fromJson(Map<String, dynamic>.from(j as Map)));
      } catch (_) {
        // Arquivo corrompido: ignora em vez de travar a lista.
      }
    }
    out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return out;
  }

  static Future<Project?> load(String id) async {
    final f = File('${projectDir(id)}/project.json');
    if (!await f.exists()) return null;
    try {
      return Project.fromJson(
          Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map));
    } catch (_) {
      return null;
    }
  }

  static final Map<String, Project> _pending = {};
  static final Map<String, Future<void>> _loops = {};

  /// Salva o projeto. Só uma gravação por projeto roda de cada vez; pedidos
  /// que chegam no meio se juntam numa só, com o estado mais recente.
  static Future<void> save(Project p, {bool touch = true}) {
    if (touch) p.updatedAt = DateTime.now();
    _pending[p.id] = p;
    return _loops[p.id] ??= _drain(p.id);
  }

  static Future<void> _drain(String id) async {
    try {
      while (true) {
        final p = _pending.remove(id);
        if (p == null) break;
        await _write(id, jsonEncode(p.toJson()));
      }
    } finally {
      _loops.remove(id);
    }
  }

  static Future<void> _write(String id, String json) async {
    final dir = Directory(projectDir(id));
    await dir.create(recursive: true);
    final tmp = File('${dir.path}/project.json.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename('${dir.path}/project.json');
  }

  /// Próximo nome sugerido: Kut 1, Kut 2...
  static String suggestedName() => 'Kut ${setting<int>('nextKut', 1)}';

  static Future<Project> create(String name, {bool countsInSequence = true}) async {
    final p = Project(id: newId(), name: name);
    await save(p);
    if (countsInSequence && name == suggestedName()) {
      await setSetting('nextKut', setting<int>('nextKut', 1) + 1);
    }
    return p;
  }

  static Future<Project> duplicate(Project src) async {
    final id = newId();
    final from = Directory(projectDir(src.id));
    final to = Directory(projectDir(id));
    await _copyDir(from, to);
    final oldPrefix = '${projectDirRel(src.id)}/';
    final newPrefix = '${projectDirRel(id)}/';
    String fix(String path) => path.startsWith(oldPrefix)
        ? newPrefix + path.substring(oldPrefix.length)
        : path;
    final j = src.toJson();
    final p = Project.fromJson(j)
      ..id = id
      ..name = _copyName(src.name)
      ..createdAt = DateTime.now()
      ..trashed = false
      ..trashedAt = null;
    for (final c in p.clips) {
      c.path = fix(c.path);
    }
    for (final a in p.audios) {
      a.path = fix(a.path);
      a.wavePath = fix(a.wavePath);
    }
    for (final m in p.media) {
      m.path = fix(m.path);
      m.thumbPath = fix(m.thumbPath);
      m.stripDir = fix(m.stripDir);
    }
    p.thumbPath = fix(p.thumbPath);
    await save(p);
    return p;
  }

  static String _copyName(String n) {
    final base = n.length > 11 ? n.substring(0, 11) : n;
    return '$base (2)';
  }

  static Future<void> _copyDir(Directory from, Directory to) async {
    await to.create(recursive: true);
    if (!await from.exists()) return;
    await for (final e in from.list(recursive: false)) {
      final name = e.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (e is Directory) {
        await _copyDir(e, Directory('${to.path}/$name'));
      } else if (e is File) {
        await e.copy('${to.path}/$name');
      }
    }
  }

  static Future<void> moveToTrash(Project p) async {
    p.trashed = true;
    p.trashedAt = DateTime.now();
    await save(p, touch: false);
  }

  static Future<void> restore(Project p) async {
    p.trashed = false;
    p.trashedAt = null;
    await save(p);
  }

  static Future<void> deleteForever(String id) async {
    final d = Directory(projectDir(id));
    if (await d.exists()) await d.delete(recursive: true);
  }

  /// Apaga da lixeira o que está lá há mais de 30 dias.
  static Future<void> purgeOldTrash() async {
    final all = await listProjects();
    final limit = DateTime.now().subtract(const Duration(days: 30));
    for (final p in all) {
      if (p.trashed && p.trashedAt != null && p.trashedAt!.isBefore(limit)) {
        await deleteForever(p.id);
      }
    }
  }
}
