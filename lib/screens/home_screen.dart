import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../editor/editor_screen.dart';
import '../editor/timeline_view.dart' show fmtTime;
import '../models/project.dart';
import '../services/storage.dart';
import '../theme.dart';
import '../ui/widgets.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.themeMode, required this.onThemeMode});
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeMode;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Project> _all = [];
  bool _loading = true;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load(first: true);
  }

  Future<void> _load({bool first = false}) async {
    var all = await Store.listProjects();
    if (first && all.isEmpty && !Store.setting<bool>('welcomeMade', false)) {
      await _makeWelcome();
      all = await Store.listProjects();
    }
    if (!mounted) return;
    setState(() {
      _all = all;
      _loading = false;
    });
  }

  /// Projeto de boas-vindas feito só com telas de cor e textos.
  Future<void> _makeWelcome() async {
    final p = await Store.create('Conheça KiwiKut+', countsInSequence: false);
    p.clips.addAll([
      VClip(id: newId(), kind: ClipKind.color, color: 0xFFFFDC00, srcDuration: 3600, outPoint: 3),
      VClip(
          id: newId(),
          kind: ClipKind.color,
          color: 0xFF101514,
          srcDuration: 3600,
          outPoint: 3.5,
          transition: TransitionKind.white),
      VClip(
          id: newId(),
          kind: ClipKind.color,
          color: 0xFF3A7BFF,
          srcDuration: 3600,
          outPoint: 3.5,
          transition: TransitionKind.black),
    ]);
    p.overlays.addAll([
      OverlayItem(
          id: newId(),
          kind: OverlayKind.text,
          text: 'KiwiKut+',
          font: 'Nunito',
          color: 0xFF101514,
          fontSize: 0.09,
          shadow: false,
          start: 0,
          end: 3,
          fadeIn: 0.4),
      OverlayItem(
          id: newId(),
          kind: OverlayKind.sticker,
          text: '🥝',
          fontSize: 0.1,
          y: 0.35,
          shadow: false,
          start: 0.4,
          end: 3,
          fadeIn: 0.3),
      OverlayItem(
          id: newId(),
          kind: OverlayKind.text,
          text: 'Toque em um texto\npara editar',
          font: 'Caveat',
          color: 0xFFFFDC00,
          fontSize: 0.07,
          start: 3,
          end: 6.5,
          fadeIn: 0.3,
          fadeOut: 0.3),
      OverlayItem(
          id: newId(),
          kind: OverlayKind.caption,
          text: 'Arraste a timeline para navegar',
          fontSize: 0.04,
          strokeWidth: 0.8,
          shadow: false,
          y: 0.8,
          start: 3,
          end: 6.5),
      OverlayItem(
          id: newId(),
          kind: OverlayKind.text,
          text: 'Importe seus vídeos\ne crie seu Kut!',
          font: 'Bangers',
          fontSize: 0.075,
          strokeWidth: 1.5,
          start: 6.5,
          end: 10,
          fadeIn: 0.3),
    ]);
    await Store.save(p);
    await Store.setSetting('welcomeMade', true);
  }

  List<Project> get _active => _all.where((p) => !p.trashed).toList();
  List<Project> get _trash => _all.where((p) => p.trashed).toList();

  Future<void> _new() async {
    final name = await askName(context, title: 'Novo Kut', initial: Store.suggestedName(), action: 'Criar Kut');
    if (name == null) return;
    final p = await Store.create(name);
    if (!mounted) return;
    await _open(p);
  }

  Future<void> _open(Project p) async {
    final fresh = await Store.load(p.id) ?? p;
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditorScreen(project: fresh)));
    _load();
  }

  Future<void> _menu(Project p) async {
    await showKSheet<void>(context, title: p.name, builder: (ctx) {
      if (p.trashed) {
        return Column(mainAxisSize: MainAxisSize.min, children: [
          SheetOption(
            icon: Symbols.restore_from_trash_rounded,
            title: 'Restaurar',
            onTap: () async {
              Navigator.pop(ctx);
              await Store.restore(p);
              _load();
            },
          ),
          SheetOption(
            icon: Symbols.delete_forever_rounded,
            title: 'Apagar para sempre',
            danger: true,
            onTap: () async {
              Navigator.pop(ctx);
              if (await confirm(context,
                  title: 'Apagar para sempre?',
                  body: 'O Kut "${p.name}" e os arquivos dele vão sumir. Isso não pode ser desfeito.',
                  action: 'Apagar')) {
                await Store.deleteForever(p.id);
                _load();
              }
            },
          ),
        ]);
      }
      return Column(mainAxisSize: MainAxisSize.min, children: [
        SheetOption(
          icon: Symbols.edit_rounded,
          title: 'Renomear',
          onTap: () async {
            Navigator.pop(ctx);
            final n = await askName(context, title: 'Renomear Kut', initial: p.name, action: 'Salvar');
            if (n == null) return;
            p.name = n;
            await Store.save(p);
            _load();
          },
        ),
        SheetOption(
          icon: Symbols.content_copy_rounded,
          title: 'Duplicar',
          onTap: () async {
            Navigator.pop(ctx);
            await Store.duplicate(p);
            _load();
          },
        ),
        SheetOption(
          icon: Symbols.delete_rounded,
          title: 'Mover para a lixeira',
          subtitle: 'Fica lá por 30 dias',
          danger: true,
          onTap: () async {
            Navigator.pop(ctx);
            await Store.moveToTrash(p);
            _load();
          },
        ),
      ]);
    });
  }

  Future<void> _emptyTrash() async {
    if (_trash.isEmpty) return;
    if (!await confirm(context,
        title: 'Esvaziar a lixeira?',
        body: '${_trash.length} Kut(s) serão apagados para sempre.',
        action: 'Esvaziar')) {
      return;
    }
    for (final p in _trash) {
      await Store.deleteForever(p.id);
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final list = _tab == 0 ? _active : _trash;
    final dark = isDark(context);
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: Kc.accentDeep,
          onRefresh: _load,
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 10, 0),
                child: Row(children: [
                  const KiwiLogo(),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Tema',
                    onPressed: () => widget.onThemeMode(switch (widget.themeMode) {
                      ThemeMode.system => dark ? ThemeMode.light : ThemeMode.dark,
                      ThemeMode.light => ThemeMode.dark,
                      ThemeMode.dark => ThemeMode.light,
                    }),
                    icon: Icon(dark ? Symbols.light_mode_rounded : Symbols.dark_mode_rounded),
                  ),
                ]),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                child: _NewCard(onTap: _new),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Row(children: [
                  Expanded(
                    child: PillChoice<int>(
                      options: [(0, 'Meus Kuts (${_active.length})'), (1, 'Lixeira (${_trash.length})')],
                      value: _tab,
                      onChanged: (v) => setState(() => _tab = v),
                    ),
                  ),
                  if (_tab == 1 && _trash.isNotEmpty)
                    TextButton(onPressed: _emptyTrash, child: const Text('Esvaziar')),
                ]),
              ),
            ),
            if (_loading)
              const SliverFillRemaining(child: Center(child: CircularProgressIndicator(color: Kc.accentDeep)))
            else if (list.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(_tab == 0 ? Symbols.movie_edit_rounded : Symbols.delete_rounded,
                          size: 48, color: Kc.muted),
                      const SizedBox(height: 10),
                      Text(_tab == 0 ? 'Nenhum Kut ainda' : 'A lixeira está vazia',
                          style: tt.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        _tab == 0
                            ? 'Toque em Criar Kut para começar.'
                            : 'Kuts apagados ficam aqui por 30 dias.',
                        style: tt.bodyMedium?.copyWith(color: Kc.muted),
                        textAlign: TextAlign.center,
                      ),
                    ]),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 30),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                    childAspectRatio: 0.78,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => _ProjectCard(
                      p: list[i],
                      onTap: () => list[i].trashed ? _menu(list[i]) : _open(list[i]),
                      onMenu: () => _menu(list[i]),
                    ),
                    childCount: list.length,
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _NewCard extends StatelessWidget {
  const _NewCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(kRadius),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(gradient: Kc.gradient),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Criar Kut',
                      style: TextStyle(
                          fontFamily: 'Nunito', fontVariations: wght(900), fontSize: 26, color: Kc.ink)),
                  const SizedBox(height: 4),
                  Text('Vídeos, fotos, textos, música e efeitos.',
                      style: TextStyle(
                          fontFamily: 'Nunito', fontVariations: wght(700), fontSize: 14, color: Kc.accentInk)),
                ]),
              ),
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(color: Kc.ink, borderRadius: BorderRadius.circular(20)),
                child: const Icon(Symbols.add_rounded, color: Kc.accent, size: 34, weight: 700),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({required this.p, required this.onTap, required this.onMenu});
  final Project p;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final dark = isDark(context);
    Widget thumb;
    if (p.thumbPath.isNotEmpty) {
      thumb = Image.file(
        File(Store.abs(p.thumbPath)),
        fit: BoxFit.cover,
        cacheWidth: 360,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    } else if (p.clips.isNotEmpty && p.clips.first.kind == ClipKind.color) {
      thumb = ColoredBox(color: Color(p.clips.first.color));
    } else {
      thumb = _placeholder();
    }
    return Material(
      color: dark ? Kc.darkSurface : Kc.white,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onMenu,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
              thumb,
              Positioned(
                left: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                  child: Text(fmtTime(p.duration),
                      style: TextStyle(
                          fontFamily: 'Nunito', fontVariations: wght(800), fontSize: 11, color: Colors.white)),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 2, 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.titleSmall),
                  Text(_when(p.updatedAt), style: tt.bodySmall?.copyWith(fontSize: 11)),
                ]),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onMenu,
                icon: const Icon(Symbols.more_vert_rounded),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _placeholder() => Container(
        decoration: const BoxDecoration(gradient: Kc.gradient),
        child: const Icon(Symbols.movie_rounded, color: Kc.ink, size: 36),
      );

  String _when(DateTime d) {
    final now = DateTime.now();
    final diff = now.difference(d);
    if (diff.inMinutes < 1) return 'Agora';
    if (diff.inHours < 1) return 'Há ${diff.inMinutes} min';
    if (diff.inDays < 1 && now.day == d.day) return 'Hoje';
    if (diff.inDays < 2) return 'Ontem';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }
}
