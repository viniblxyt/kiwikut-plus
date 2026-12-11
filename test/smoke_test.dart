// Abre o app, o projeto de boas-vindas e as principais folhas do editor.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kiwikut_plus/main.dart';
import 'package:kiwikut_plus/services/storage.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('início e editor abrem sem erro', (tester) async {
    final dir = Directory.systemTemp.createTempSync('kk');
    Directory('${dir.path}/projects').createSync();
    Directory('${dir.path}/exports').createSync();
    Store.rootPath = dir.path;
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const KiwiKutApp());
    await settle(tester, find.text('Conheça KiwiKut+'));
    expect(find.text('Criar Kut'), findsOneWidget);
    expect(find.text('Conheça KiwiKut+'), findsOneWidget);

    await tester.tap(find.text('Conheça KiwiKut+'));
    await settle(tester, find.text('Exportar'));
    expect(find.text('Exportar'), findsOneWidget);
    expect(find.text('Importar'), findsOneWidget);

    // Abre algumas folhas.
    for (final label in ['Formato', 'Áudio', 'Figurinhas', 'Importar']) {
      await tool(tester, label);
      await tester.pump(const Duration(milliseconds: 600));
      await dismiss(tester);
    }

    // Texto novo abre o editor de texto.
    await tool(tester, 'Texto');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Fonte'), findsOneWidget);
    final chips = find.byKey(const Key('textTabs'));
    for (final tab in ['Cor', 'Fundo', 'Contorno', 'Estilo', 'Animação', 'Fonte']) {
      await tester.dragUntilVisible(find.text(tab), chips, const Offset(-80, 0));
      await tester.drag(chips, const Offset(0, 0));
      await tester.ensureVisible(find.text(tab));
      await tester.pump();
      await tester.tap(find.text(tab));
      await tester.pump(const Duration(milliseconds: 300));
      if (tab == 'Animação') {
        await tester.drag(chips, const Offset(1000, 0));
        await tester.pump();
      }
    }
    await dismiss(tester);
    // Ferramentas do texto selecionado.
    await tester.drag(find.byKey(const Key('tools')), const Offset(2000, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Editar'), findsOneWidget);
    await tool(tester, 'Tempo');
    await tester.pump(const Duration(milliseconds: 600));
    await dismiss(tester);
    await tool(tester, 'Excluir');
    await tester.pump(const Duration(milliseconds: 300));

    // Seleciona o primeiro clipe na timeline e abre as folhas do clipe.
    final clip = find.byWidgetPredicate(
        (w) => w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('clip-'));
    expect(clip, findsWidgets);
    await tester.tapAt(tester.getTopLeft(clip.first) + const Offset(24, 20));
    await tester.pump(const Duration(milliseconds: 300));
    var opened = 0;
    for (final label in ['Velocidade', 'Volume', 'Duração', 'Cor', 'Filtros', 'Ajustes', 'Enquadrar', 'Transição']) {
      if (!await tool(tester, label)) continue;
      opened++;
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      await dismiss(tester);
    }
    expect(opened, greaterThanOrEqualTo(4));
    for (final label in ['Girar', 'Espelhar', 'Duplicar', 'Dividir']) {
      await tool(tester, label);
      await tester.pump(const Duration(milliseconds: 600));
    }
    await tester.tap(find.byTooltip('Desfazer'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Refazer'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Ver tudo'));
    await tester.pump(const Duration(milliseconds: 300));

    // Exportação abre.
    await settle(tester, find.text('Exportar'));
    await tester.tap(find.text('Exportar'));
    await settle(tester, find.text('Resolução'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Resolução'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));

    // Volta para o início.
    await tester.tap(find.byTooltip('Voltar'));
    await settle(tester, find.text('Criar Kut'));
    expect(find.text('Criar Kut'), findsOneWidget);
    dir.deleteSync(recursive: true);
  });
}

/// Deixa o disco trabalhar de verdade até o item aparecer.
Future<void> settle(WidgetTester tester, Finder f) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
    if (f.evaluate().isNotEmpty) break;
  }
  // Deixa a animação de troca de tela terminar.
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 150));
  }
}

/// Rola a barra de ferramentas até o botão aparecer e toca nele.
Future<bool> tool(WidgetTester tester, String label) async {
  final bar = find.byKey(const Key('tools'));
  final pos = tester
      .state<ScrollableState>(find.descendant(of: bar, matching: find.byType(Scrollable)).first)
      .position;
  pos.jumpTo(0);
  await tester.pump();
  final f = find.descendant(of: bar, matching: find.text(label));
  Rect barRect() => tester.getRect(bar);
  bool shown() =>
      f.evaluate().isNotEmpty &&
      tester.getCenter(f.first).dx > barRect().left + 20 &&
      tester.getCenter(f.first).dx < barRect().right - 20;
  while (!shown() && pos.pixels < pos.maxScrollExtent) {
    pos.jumpTo((pos.pixels + 60).clamp(0, pos.maxScrollExtent));
    await tester.pump();
  }
  if (!shown()) return false;
  await tester.tap(f.first);
  return true;
}

/// Fecha a folha aberta tocando fora dela, se houver uma.
Future<void> dismiss(WidgetTester tester) async {
  expect(find.byType(BottomSheet), findsOneWidget, reason: 'esperava uma folha aberta');
  await tester.tapAt(const Offset(10, 10));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
  expect(find.byType(BottomSheet), findsNothing);
}
