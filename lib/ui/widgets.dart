import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

void toast(BuildContext context, String msg) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(msg)));
}

/// Botão da barra de ferramentas: ícone redondo com rótulo embaixo.
class ToolButton extends StatelessWidget {
  const ToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
    this.active = false,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final bool active;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    final fg = !enabled
        ? Kc.muted.withValues(alpha: 0.5)
        : danger
            ? Kc.danger
            : (dark ? Kc.white : Kc.ink);
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: InkWell(
        borderRadius: BorderRadius.circular(kControlRadius),
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onTap();
              }
            : null,
        child: SizedBox(
          width: 70,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: active
                        ? Kc.accent
                        : danger
                            ? Kc.danger.withValues(alpha: 0.1)
                            : (dark ? Kc.darkLine : Kc.line),
                    borderRadius: BorderRadius.circular(kControlRadius),
                  ),
                  child: Icon(icon, size: 22, color: active ? Kc.ink : fg, weight: 600),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Nunito',
                    fontVariations: wght(800),
                    fontSize: 11,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Folha inferior padrão com título.
Future<T?> showKSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  bool scrollable = true,
  bool barrierClear = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    barrierColor: barrierClear ? Colors.transparent : null,
    builder: (ctx) {
      final body = Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 14),
            Flexible(child: builder(ctx)),
          ],
        ),
      );
      return scrollable ? SingleChildScrollView(child: body) : body;
    },
  );
}

/// Linha de opção em listas de folhas.
class SheetOption extends StatelessWidget {
  const SheetOption({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.danger = false,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: dark ? Kc.darkLine : Kc.page,
        borderRadius: BorderRadius.circular(kControlRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(kControlRadius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: danger ? Kc.danger.withValues(alpha: 0.12) : Kc.accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: danger ? Kc.danger : Kc.ink, weight: 600),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: danger ? Kc.danger : null)),
                      if (subtitle != null)
                        Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Slider com rótulo e valor.
class LabeledSlider extends StatelessWidget {
  const LabeledSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onStart,
    this.onEnd,
    this.format,
    this.divisions,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final VoidCallback? onStart;
  final VoidCallback? onEnd;
  final String Function(double)? format;
  final int? divisions;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(min, max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: Theme.of(context).textTheme.labelLarge)),
            Text(format?.call(v) ?? v.toStringAsFixed(2),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Kc.muted)),
          ],
        ),
        Slider(
          value: v,
          min: min,
          max: max,
          divisions: divisions,
          onChangeStart: onStart == null ? null : (_) => onStart!(),
          onChanged: onChanged,
          onChangeEnd: onEnd == null ? null : (_) => onEnd!(),
        ),
      ],
    );
  }
}

/// Fileira de cores para escolher.
class SwatchRow extends StatelessWidget {
  const SwatchRow({
    super.key,
    required this.colors,
    required this.selected,
    required this.onPick,
    this.allowNone = false,
  });
  final List<int> colors;
  final int? selected;
  final ValueChanged<int> onPick;
  final bool allowNone;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    if (allowNone) {
      items.add(_swatch(context, 0x00000000, selected == null || ((selected! >> 24) & 0xFF) == 0));
    }
    for (final c in colors) {
      items.add(_swatch(context, c, selected == c));
    }
    return SizedBox(
      height: 46,
      child: ListView(scrollDirection: Axis.horizontal, children: items),
    );
  }

  Widget _swatch(BuildContext context, int c, bool sel) {
    final none = ((c >> 24) & 0xFF) == 0;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => onPick(c),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: none ? Colors.transparent : Color(c),
            shape: BoxShape.circle,
            border: Border.all(
              color: sel ? Kc.accentDeep : Kc.muted.withValues(alpha: 0.35),
              width: sel ? 3.5 : 1.2,
            ),
          ),
          child: none ? const Icon(Symbols.block_rounded, color: Kc.muted, size: 20) : null,
        ),
      ),
    );
  }
}

/// Escolha entre poucas opções em forma de pílulas.
class PillChoice<T> extends StatelessWidget {
  const PillChoice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (v, label) in options)
          ChoiceChip(
            label: Text(label),
            selected: v == value,
            onSelected: (_) => onChanged(v),
            selectedColor: Kc.accent,
            backgroundColor: dark ? Kc.darkLine : Kc.page,
            labelStyle: TextStyle(
              fontFamily: 'Nunito',
              fontVariations: wght(800),
              color: v == value ? Kc.ink : (dark ? Kc.white : Kc.ink),
            ),
            showCheckmark: false,
            side: BorderSide.none,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
      ],
    );
  }
}

/// Pede um nome (Kut) com no máximo 15 letras.
Future<String?> askName(BuildContext context,
    {required String title, required String initial, required String action}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 15,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: 'Nome do Kut'),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: Text(action),
        ),
      ],
    ),
  ).then((v) {
    ctrl.dispose();
    if (v == null) return null;
    return v.isEmpty ? initial : v;
  });
}

Future<bool> confirm(BuildContext context,
    {required String title, required String body, required String action, bool danger = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(backgroundColor: Kc.danger, foregroundColor: Colors.white)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Logo do KiwiKut+: um kiwi amarelo com o nome.
class KiwiLogo extends StatelessWidget {
  const KiwiLogo({super.key, this.size = 34});
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = isDark(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.28),
          child: Image.asset('assets/icon.png', width: size, height: size),
        ),
        SizedBox(width: size * 0.3),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: 'KiwiKut', style: TextStyle(color: dark ? Kc.white : Kc.ink)),
            const TextSpan(text: '+', style: TextStyle(color: Kc.accentDeep)),
          ]),
          style: TextStyle(
            fontFamily: 'Nunito',
            fontVariations: wght(900),
            fontSize: size * 0.7,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }
}
