import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../models/project.dart';
import '../theme.dart';
import '../ui/widgets.dart';
import 'editor_controller.dart';

/// Editor de texto, legenda e figurinha. As mudanças aparecem na hora na prévia.
Future<void> showTextSheet(BuildContext context, EditorController ed, OverlayItem o,
    {bool focusText = false}) async {
  ed.beginLive();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    barrierColor: Colors.black12,
    builder: (ctx) => _TextSheet(ed: ed, o: o, focusText: focusText),
  );
  if (o.text.trim().isEmpty) {
    o.text = o.kind == OverlayKind.sticker ? '⭐' : 'Texto';
  }
  ed.endLive();
}

class _TextSheet extends StatefulWidget {
  const _TextSheet({required this.ed, required this.o, required this.focusText});
  final EditorController ed;
  final OverlayItem o;
  final bool focusText;

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  late final TextEditingController _ctrl = TextEditingController(text: widget.o.text);
  int _tab = 0;

  OverlayItem get o => widget.o;

  void _set(void Function() fn) {
    widget.ed.live(fn);
    setState(() {});
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sticker = o.kind == OverlayKind.sticker;
    final tabs = sticker
        ? const ['Tamanho', 'Animação']
        : const ['Fonte', 'Cor', 'Fundo', 'Contorno', 'Estilo', 'Animação'];
    if (_tab >= tabs.length) _tab = 0;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  autofocus: widget.focusText,
                  minLines: 1,
                  maxLines: sticker ? 1 : 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: sticker ? 'Emoji' : 'Escreva aqui',
                    prefixIcon: Icon(sticker ? Symbols.add_reaction_rounded : Symbols.title_rounded),
                  ),
                  onChanged: (v) => _set(() => o.text = v),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: Kc.accent, foregroundColor: Kc.ink),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Symbols.check_rounded, weight: 700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 38,
            child: ListView(
              key: const Key('textTabs'),
              scrollDirection: Axis.horizontal,
              children: [
                for (var i = 0; i < tabs.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(tabs[i]),
                      selected: _tab == i,
                      showCheckmark: false,
                      selectedColor: Kc.accent,
                      side: BorderSide.none,
                      labelStyle: TextStyle(
                        fontFamily: 'Nunito',
                        fontVariations: wght(800),
                        color: _tab == i ? Kc.ink : null,
                      ),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      onSelected: (_) => setState(() => _tab = i),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 190,
            child: SingleChildScrollView(child: _body(tabs[_tab], tt)),
          ),
        ],
      ),
    );
  }

  Widget _body(String tab, TextTheme tt) {
    switch (tab) {
      case 'Fonte':
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in overlayFonts)
              GestureDetector(
                onTap: () => _set(() => o.font = f),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: o.font == f ? Kc.accent : (isDark(context) ? Kc.darkLine : Kc.page),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    fontLabels[f] ?? f,
                    style: TextStyle(
                      fontFamily: f,
                      fontVariations: fontVariationFor(f),
                      fontSize: 17,
                      color: o.font == f ? Kc.ink : null,
                    ),
                  ),
                ),
              ),
          ],
        );
      case 'Cor':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwatchRow(colors: swatches, selected: o.color, onPick: (c) => _set(() => o.color = c)),
            const SizedBox(height: 8),
            LabeledSlider(
              label: 'Transparência',
              value: o.opacity,
              min: 0.1,
              max: 1,
              format: (v) => '${(v * 100).round()}%',
              onChanged: (v) => _set(() => o.opacity = v),
            ),
          ],
        );
      case 'Fundo':
        final alpha = (o.bgColor >> 24) & 0xFF;
        final base = o.bgColor | 0xFF000000;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwatchRow(
              colors: swatches,
              selected: alpha == 0 ? null : base,
              allowNone: true,
              onPick: (c) => _set(() {
                if (((c >> 24) & 0xFF) == 0) {
                  o.bgColor = 0;
                } else {
                  final a = alpha == 0 ? 0xE6 : alpha;
                  o.bgColor = (a << 24) | (c & 0xFFFFFF);
                }
              }),
            ),
            if (alpha > 0)
              LabeledSlider(
                label: 'Força do fundo',
                value: alpha / 255,
                min: 0.15,
                max: 1,
                format: (v) => '${(v * 100).round()}%',
                onChanged: (v) => _set(() {
                  o.bgColor = ((v * 255).round() << 24) | (o.bgColor & 0xFFFFFF);
                }),
              ),
          ],
        );
      case 'Contorno':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwatchRow(
                colors: swatches,
                selected: o.strokeColor,
                onPick: (c) => _set(() {
                      o.strokeColor = c;
                      if (o.strokeWidth == 0) o.strokeWidth = 1;
                    })),
            LabeledSlider(
              label: 'Espessura',
              value: o.strokeWidth,
              min: 0,
              max: 4,
              format: (v) => v == 0 ? 'Sem' : v.toStringAsFixed(1),
              onChanged: (v) => _set(() => o.strokeWidth = v),
            ),
          ],
        );
      case 'Estilo':
      case 'Tamanho':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledSlider(
              label: 'Tamanho',
              value: o.fontSize,
              min: 0.02,
              max: o.kind == OverlayKind.sticker ? 0.4 : 0.2,
              format: (v) => '${(v * 1000).round()}',
              onChanged: (v) => _set(() => o.fontSize = v),
            ),
            LabeledSlider(
              label: 'Girar',
              value: o.rotation,
              min: -180,
              max: 180,
              format: (v) => '${v.round()}°',
              onChanged: (v) => _set(() => o.rotation = v),
            ),
            if (tab == 'Estilo') ...[
              const SizedBox(height: 4),
              PillChoice<String>(
                options: const [('left', 'Esquerda'), ('center', 'Centro'), ('right', 'Direita')],
                value: o.align,
                onChanged: (v) => _set(() => o.align = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sombra'),
                value: o.shadow,
                onChanged: (v) => _set(() => o.shadow = v),
              ),
            ],
          ],
        );
      case 'Animação':
        final maxFade = (o.duration / 2).clamp(0.1, 3.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledSlider(
              label: 'Aparecer aos poucos',
              value: o.fadeIn.clamp(0, maxFade),
              min: 0,
              max: maxFade,
              format: (v) => v < 0.05 ? 'Sem' : '${v.toStringAsFixed(1)} s',
              onChanged: (v) => _set(() => o.fadeIn = v < 0.05 ? 0 : v),
            ),
            LabeledSlider(
              label: 'Sumir aos poucos',
              value: o.fadeOut.clamp(0, maxFade),
              min: 0,
              max: maxFade,
              format: (v) => v < 0.05 ? 'Sem' : '${v.toStringAsFixed(1)} s',
              onChanged: (v) => _set(() => o.fadeOut = v < 0.05 ? 0 : v),
            ),
          ],
        );
    }
    return const SizedBox.shrink();
  }
}

const stickerSet = <String>[
  '😀', '😂', '🥹', '😍', '😎', '🤩', '🥳', '😭', '😱', '🤯', '😴', '🤔',
  '👍', '👏', '🙌', '💪', '🙏', '👀', '✌️', '🤙', '👋', '🫶', '❤️', '💛',
  '💚', '💙', '💜', '🖤', '🔥', '✨', '⭐', '🌟', '⚡', '💥', '💯', '✅',
  '❌', '❗', '❓', '🎉', '🎊', '🎁', '🎂', '🎵', '🎶', '🎬', '📸', '🎮',
  '🏆', '⚽', '🏀', '🚀', '✈️', '🚗', '🌈', '☀️', '🌙', '☁️', '❄️', '🌊',
  '🌸', '🌻', '🍀', '🥝', '🍕', '🍔', '🍟', '🍩', '🍦', '☕', '🐶', '🐱',
  '🦊', '🐼', '🐸', '🦄', '🐝', '👑', '💎', '💡', '📌', '➡️', '⬅️', '⬆️',
];
