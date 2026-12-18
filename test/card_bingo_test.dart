import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridlearn/game/card_bingo_session.dart';
import 'package:gridlearn/game/game_result.dart';
import 'package:gridlearn/game/mastery_tracker.dart';
import 'package:gridlearn/logic/grid_builder.dart';
import 'package:gridlearn/models/word.dart';
import 'package:gridlearn/theme/app_theme.dart';
import 'package:gridlearn/widgets/game/game_dialog.dart';
import 'package:gridlearn/widgets/game/game_effects.dart';

Word w(int i) => Word(id: 'id$i', english: 'word$i', spanish: 'palabra$i', createdAt: 0);
List<Word> words(int n) => [for (var i = 0; i < n; i++) w(i)];

void main() {
  group('lógica del Bingo', () {
    test('el cartón tiene las palabras que caben en la grilla y las vacías son libres', () {
      final s = CardBingoSession(words(40), shape: GridShape.standard);
      expect(s.words, hasLength(30), reason: 'solo las de la grilla principal');
      final small = CardBingoSession(words(7), shape: const GridShape(3, 3));
      expect(small.cellCount, 9);
      expect(small.at(6)!.id, 'id6');
      expect(small.at(7), isNull);
    });

    test('marcar una fila o una columna completa es línea; todas, cartón lleno', () {
      final s = CardBingoSession(words(12), shape: const GridShape(4, 3));
      for (final i in [0, 1, 2, 3]) {
        s.toggle('id$i');
      }
      expect(s.completedLines.map((l) => l.label), ['Fila 1']);
      s.toggle('id4');
      s.toggle('id8');
      expect(s.completedLines.map((l) => l.label), ['Fila 1', 'Columna 1']);
      expect(s.winningCells, containsAll([0, 1, 2, 3, 4, 8]));
      expect(s.fullCard, isFalse);
      for (var i = 0; i < 12; i++) {
        if (!s.isMarked('id$i')) s.toggle('id$i');
      }
      expect(s.fullCard, isTrue);
      s.toggle('id0');
      expect(s.isMarked('id0'), isFalse, reason: 'tocar de nuevo desmarca');
    });

    test('diagonales solo en cartones cuadrados; las casillas vacías cuentan como libres', () {
      final s = CardBingoSession(words(9), shape: const GridShape(3, 3));
      for (final i in [0, 4, 8]) {
        s.toggle('id$i');
      }
      expect(s.completedLines.map((l) => l.label), ['Diagonal 1']);

      // 3 x 3 con 7 palabras: la fila 3 tiene 1 palabra y 2 libres.
      final partial = CardBingoSession(words(7), shape: const GridShape(3, 3));
      partial.toggle('id6');
      expect(partial.completedLines.map((l) => l.label), contains('Fila 3'));
    });

    test('mezclar cambia el orden, las marcas siguen a su palabra y se puede volver al orden', () {
      final s = CardBingoSession(words(10), shape: GridShape.standard, random: Random(3));
      s.toggle('id0');
      s.shuffle();
      final order = [for (var i = 0; i < 10; i++) s.at(i)!.id];
      expect(order, isNot([for (var i = 0; i < 10; i++) 'id$i']));
      expect(order.toSet(), {for (var i = 0; i < 10; i++) 'id$i'}, reason: 'las mismas palabras');
      expect(s.isMarked('id0'), isTrue);
      s.restoreOrder();
      expect(s.at(0)!.id, 'id0');
    });

    test('cantar saca palabras sin repetir, en el idioma que no se ve', () {
      final s = CardBingoSession(words(5), shape: GridShape.standard, random: Random(1));
      final called = <String>{};
      for (var i = 0; i < 5; i++) {
        called.add(s.callNext()!.id);
      }
      expect(called, hasLength(5));
      expect(s.allCalled, isTrue);
      expect(s.callNext(), isNull);
      expect(s.callText(w(0)), 'palabra0', reason: 'con el cartón en ambos o en inglés, se canta en español');
      s.face = CardFace.spanish;
      expect(s.callText(w(0)), 'word0');
    });

    test('comprobar: marcas que no se cantaron y cantadas sin marcar', () {
      final s = CardBingoSession(words(6), shape: GridShape.standard, random: Random(2));
      expect(s.wrongMarks, isEmpty, reason: 'sin cantar, no hay nada que comprobar');
      final a = s.callNext()!;
      final b = s.callNext()!;
      s.toggle(a.id);
      final other = s.words.firstWhere((x) => x.id != a.id && x.id != b.id);
      s.toggle(other.id);
      expect(s.wrongMarks, {other.id});
      expect(s.missingMarks, {b.id});
    });

    test('sin cantar es juego libre: no se califica ni se aprende', () {
      final s = CardBingoSession(words(4), shape: const GridShape(4, 3));
      for (var i = 0; i < 4; i++) {
        s.toggle('id$i');
      }
      final r = s.result();
      expect(r.mode, GameMode.cardBingo);
      expect(r.graded, isFalse);
      expect(r.perfect, isFalse);
      expect(r.headline, '¡BINGO!');
      final t = MasteryTracker()..startRound(review: false);
      expect(t.finishRound(r), isEmpty);
    });

    test('con palabras cantadas y todo bien marcado es perfecto y se aprenden', () {
      final s = CardBingoSession(words(4), shape: const GridShape(4, 3), random: Random(4));
      final called = [s.callNext()!, s.callNext()!];
      for (final x in called) {
        s.toggle(x.id);
      }
      final r = s.result();
      expect(r.graded, isTrue);
      expect(r.perfect, isTrue);
      expect(r.rightIds, {for (final x in called) x.id});
      final t = MasteryTracker()..startRound(review: false);
      expect(t.finishRound(r), {for (final x in called) x.id});

      // Una marca de más (no cantada) ya no es perfecto.
      s.toggle(s.words.firstWhere((x) => !called.contains(x)).id);
      expect(s.result().perfect, isFalse);
      expect(s.result().missed, hasLength(1));
    });
  });

  group('pantalla del Bingo', () {
    Future<void> pumpShell(WidgetTester tester, List<Word> list, {LearnedCallback? onLearned}) async {
      tester.view.physicalSize = const Size(700, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(useGoogleFonts: false),
        home: Scaffold(
          body: SizedBox(
            height: 1000,
            child: GameShell(
              words: list,
              onClose: () {},
              random: Random(5),
              shape: const GridShape(3, 3),
              onLearned: onLearned,
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bingo'));
      await tester.pumpAndSettle();
    }

    testWidgets('muestra el cartón de la grilla, marca, mezcla y celebra la línea', (tester) async {
      await pumpShell(tester, words(9));
      for (var i = 0; i < 9; i++) {
        expect(find.text('word$i'), findsOneWidget);
      }
      expect(find.text('Marcadas: 0 de 9'), findsOneWidget);

      await tester.tap(find.text('word0'));
      await tester.pump();
      expect(find.text('Marcadas: 1 de 9'), findsOneWidget);

      double x(String t) => tester.getCenter(find.text(t)).dx;
      double y(String t) => tester.getCenter(find.text(t)).dy;
      final before = [for (var i = 0; i < 9; i++) Offset(x('word$i'), y('word$i'))];
      await tester.tap(find.text('Mezclar'));
      await tester.pumpAndSettle();
      final after = [for (var i = 0; i < 9; i++) Offset(x('word$i'), y('word$i'))];
      expect(after, isNot(before), reason: 'las palabras cambian de casilla');
      expect(find.text('Marcadas: 1 de 9'), findsOneWidget, reason: 'la marca sigue a su palabra');

      // Marca la primera fila que se ve (las 3 palabras de arriba).
      final top = [for (var i = 0; i < 9; i++) 'word$i']..sort((a, b) {
          final dy = y(a).compareTo(y(b));
          return dy != 0 ? dy : x(a).compareTo(x(b));
        });
      for (final t in top.take(3)) {
        if (t != 'word0') await tester.tap(find.text(t));
      }
      await tester.pump();
      // Si "word0" no quedó arriba, la desmarca y marca la que falta.
      if (!top.take(3).contains('word0')) {
        await tester.tap(find.text('word0'));
        await tester.tap(find.text(top.take(3).firstWhere((t) => t != 'word0')));
        await tester.pump();
        await tester.tap(find.text(top.take(3).firstWhere((t) => t != 'word0')));
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('¡Línea! Fila 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ver solo español y cantar en inglés', (tester) async {
      await pumpShell(tester, words(4));
      await tester.tap(find.text('Español'));
      await tester.pumpAndSettle();
      expect(find.text('word0'), findsNothing);
      expect(find.text('palabra0'), findsOneWidget);
      await tester.tap(find.text('Cantar palabra'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Palabra cantada 1 de 4'), findsOneWidget);
      expect(find.textContaining(RegExp(r'^word\d$')), findsOneWidget, reason: 'se canta en inglés');
    });

    testWidgets('cantar, marcar, comprobar y terminar perfecto aprende las palabras', (tester) async {
      List<Word>? learned;
      await pumpShell(tester, words(4), onLearned: (list) {
        learned = list;
        return list.length;
      });
      await tester.tap(find.text('Cantar palabra'));
      await tester.pumpAndSettle();
      // La palabra cantada sale en español; se marca su casilla en inglés.
      final callText = tester
          .widgetList<Text>(find.textContaining(RegExp(r'^palabra\d$')))
          .map((t) => t.data!)
          .firstWhere((t) => find.text(t).evaluate().length == 2);
      final n = callText.substring('palabra'.length);
      // Una marca equivocada primero, para ver que Comprobar la señala.
      final wrong = n == '0' ? '1' : '0';
      await tester.tap(find.text('word$wrong'));
      await tester.pump();
      await tester.tap(find.text('Comprobar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 marca no se cantó'), findsOneWidget);
      expect(find.textContaining('1 cantada falta por marcar'), findsOneWidget);

      await tester.tap(find.text('word$wrong'));
      await tester.tap(find.text('word$n'));
      await tester.pump();
      await tester.tap(find.text('Comprobar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('¡Todo correcto!'), findsOneWidget);

      await tester.tap(find.text('Terminar'));
      await tester.pumpAndSettle();
      expect(learned!.map((x) => x.id), ['id$n']);
      expect(find.text('Jugar de nuevo'), findsOneWidget);
    });

    testWidgets('el cartón lleno canta BINGO con confeti; jugar libre no pide 100 %', (tester) async {
      await pumpShell(tester, words(3));
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.text('word$i'));
      }
      await tester.pump();
      expect(find.text('¡BINGO! Cartón lleno'), findsOneWidget);
      expect(find.byType(Confetti), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.tap(find.text('Terminar'));
      await tester.pumpAndSettle();
      expect(find.text('¡BINGO!'), findsOneWidget);
      expect(find.textContaining('calificación perfecta'), findsNothing);
    });
  });
}
