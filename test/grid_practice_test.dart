import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridlearn/game/bingo_session.dart';
import 'package:gridlearn/layout/breakpoints.dart';
import 'package:gridlearn/logic/grid_builder.dart';
import 'package:gridlearn/logic/row_cover.dart';
import 'package:gridlearn/models/word.dart';
import 'package:gridlearn/services/grid_exporter.dart';
import 'package:gridlearn/state/vocab_controller.dart';
import 'package:gridlearn/theme/app_theme.dart';
import 'package:gridlearn/widgets/bingo_grid.dart';
import 'package:gridlearn/widgets/grid_size_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

Word _w(String id) => Word(id: id, english: 'w$id', spanish: 'p$id', createdAt: 0);

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

void main() {
  group('dimensiones de la grilla', () {
    test('5 x 6 es la predeterminada', () async {
      final controller = await makeController();
      expect(controller.shape, GridShape.standard);
      expect(controller.shape.label, '5 x 6');
      expect(controller.grid, hasLength(30));
      expect(GridShape.presets, contains(GridShape.standard));
    });

    test('buildGrid usa columnas x filas y calcula la fila de cada casilla', () {
      final grid = buildGrid([for (var i = 0; i < 7; i++) _w('$i')], const GridShape(4, 5));
      expect(grid, hasLength(20));
      expect(grid[3].row, 0);
      expect(grid[4].row, 1);
      expect(grid[19].row, 4);
      expect(grid.where((s) => !s.isPlaceholder), hasLength(7));
    });

    test('se lee y escribe como "4x5" y rechaza tamaños fuera de rango', () {
      expect(GridShape.tryParse('4x5'), const GridShape(4, 5));
      expect(const GridShape(6, 8).encode(), '6x8');
      expect(GridShape.tryParse('9x9'), isNull);
      expect(GridShape.tryParse('2x5'), isNull);
      expect(GridShape.tryParse('hola'), isNull);
    });

    test('cambiar el tamaño se recuerda, ajusta las casillas libres y no borra palabras', () async {
      final prefs = await _prefs();
      final controller = await makeController(prefs: prefs);
      for (var i = 0; i < 12; i++) {
        controller.addWord(english: 'w$i', spanish: 'p$i');
      }
      controller.setShape(const GridShape(3, 3));
      expect(controller.grid, hasLength(9));
      expect(controller.words, hasLength(12), reason: 'las que no caben siguen en el listado');
      expect(controller.freeSlots, 0);

      controller.setShape(const GridShape(4, 4));
      expect(controller.freeSlots, 4);

      final again = await makeController(prefs: prefs);
      expect(again.shape, const GridShape(4, 4));
    });

    test('el Bingo cantado usa el mismo tamaño (línea de 3 en una grilla de 3 x 3)', () {
      final session = BingoSession([for (var i = 0; i < 9; i++) _w('$i')], shape: const GridShape(3, 3));
      expect(session.board, hasLength(9));
      // Marca la primera fila siguiendo el orden en que se cantan.
      while (!session.finished) {
        final call = session.currentCall!;
        session.tap(call.index);
      }
      expect(session.bingo, isTrue);
      expect(session.winningCells.length, anyOf(3, 9));
    });

    testWidgets('el selector cambia el tamaño de la grilla', (tester) async {
      final controller = await makeController();
      for (var i = 0; i < 22; i++) {
        controller.addWord(english: 'w$i', spanish: 'p$i');
      }
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(useGoogleFonts: false),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => Center(child: GridSizeButton(controller: controller)),
          ),
        ),
      ));
      expect(find.text('5 x 6'), findsOneWidget);
      await tester.tap(find.text('5 x 6'));
      await tester.pumpAndSettle();
      expect(find.text('5 x 6 (predeterminada)'), findsOneWidget);
      await tester.tap(find.text('4 x 5'));
      await tester.pumpAndSettle();
      expect(find.text('20 casillas'), findsOneWidget);
      expect(find.textContaining('2 palabras no cabrán'), findsOneWidget);
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();
      expect(controller.shape, const GridShape(4, 5));
      expect(find.text('4 x 5'), findsOneWidget);

      await tester.tap(find.text('4 x 5'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver a 5 x 6'));
      await tester.pump();
      await tester.tap(find.text('Aplicar'));
      await tester.pumpAndSettle();
      expect(controller.shape, GridShape.standard);
    });
  });

  group('practicar por fila', () {
    late VocabController controller;

    Future<void> pumpGrid(WidgetTester tester, {GridShape shape = GridShape.standard}) async {
      controller = await makeController();
      controller.setShape(shape);
      for (var i = 0; i < 8; i++) {
        controller.addWord(english: 'word$i', spanish: 'palabra$i', phonetic: '/f$i/');
      }
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(useGoogleFonts: false),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => BingoGrid(controller: controller, size: ScreenSize.compact),
            ),
          ),
        ),
      ));
    }

    Finder rowButton(int row) => find.byTooltip('Practicar la fila $row: ocultar inglés o español');

    testWidgets('cada fila tiene su botón (también con otro tamaño)', (tester) async {
      await pumpGrid(tester);
      for (var r = 1; r <= 6; r++) {
        expect(rowButton(r), findsOneWidget);
      }
      await pumpGrid(tester, shape: const GridShape(4, 4));
      expect(rowButton(4), findsOneWidget);
      expect(rowButton(5), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ocultar el inglés de una fila tapa solo esa fila', (tester) async {
      await pumpGrid(tester);
      expect(controller.rowCover(0), RowCover.none);
      await tester.tap(rowButton(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ocultar inglés'));
      await tester.pumpAndSettle();

      expect(controller.rowCover(0), RowCover.hideEnglish);
      // 5 casillas de la fila 1 con el inglés tapado; la fila 2 se ve.
      expect(find.text('• • •'), findsNWidgets(5));
      expect(find.text('palabra0'), findsOneWidget, reason: 'el español de la fila sigue visible');
      // El texto en inglés de la fila 1 queda invisible (ocupa su lugar); el de la fila 2, no.
      bool hidden(String text) => find
          .ancestor(of: find.text(text), matching: find.byType(Opacity))
          .evaluate()
          .any((e) => (e.widget as Opacity).opacity == 0);
      expect(hidden('WORD0'), isTrue);
      expect(hidden('WORD4'), isTrue);
      expect(hidden('WORD5'), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('difuminar el español usa un filtro de blur y se puede destapar', (tester) async {
      await pumpGrid(tester);
      await tester.tap(rowButton(2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Difuminar español'));
      await tester.pumpAndSettle();
      expect(controller.rowCover(1), RowCover.blurSpanish);
      expect(find.byType(ImageFiltered), findsNWidgets(3), reason: 'la fila 2 tiene 3 palabras');
      expect(find.text('ES'), findsOneWidget, reason: 'el botón indica qué se tapa');

      await tester.tap(rowButton(2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mostrar todo'));
      await tester.pumpAndSettle();
      expect(controller.hasRowCovers, isFalse);
      expect(find.byType(ImageFiltered), findsNothing);
    });

    testWidgets('las filas vacías no se pueden tapar', (tester) async {
      await pumpGrid(tester);
      await tester.tap(rowButton(5));
      await tester.pumpAndSettle();
      expect(find.text('Ocultar inglés'), findsNothing);
    });

    testWidgets('los botones de fila no salen al imprimir', (tester) async {
      await pumpGrid(tester);
      controller.setRowCover(0, RowCover.blurEnglish);
      await tester.pump();
      GridExporter.capturing.value = true;
      await tester.pump();
      expect(rowButton(1), findsNothing);
      expect(find.byType(ImageFiltered), findsWidgets, reason: 'lo tapado sí sale, como hoja de práctica');
      GridExporter.capturing.value = false;
      await tester.pump();
      expect(rowButton(1), findsOneWidget);
    });

    test('las filas tapadas se destapan al cambiar de tamaño o empezar otro vocabulario', () async {
      final c = await makeController();
      c.setRowCover(2, RowCover.hideSpanish);
      c.setShape(const GridShape(4, 4));
      expect(c.hasRowCovers, isFalse);
      c.setRowCover(1, RowCover.blurEnglish);
      c.startNew();
      expect(c.hasRowCovers, isFalse);
      c.setRowCover(1, RowCover.blurEnglish);
      c.clearRowCovers();
      expect(c.rowCover(1), RowCover.none);
    });
  });
}
