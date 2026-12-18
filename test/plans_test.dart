import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridlearn/app.dart';
import 'package:gridlearn/game/game_result.dart';
import 'package:gridlearn/game/mastery_tracker.dart';
import 'package:gridlearn/models/word.dart';
import 'package:gridlearn/plans/learning_progress.dart';
import 'package:gridlearn/plans/plan_catalog.dart';
import 'package:gridlearn/plans/progress_repository.dart';
import 'package:gridlearn/screens/home_screen.dart';
import 'package:gridlearn/screens/plans_screens.dart';
import 'package:gridlearn/screens/saved_vocabularies_screen.dart';
import 'package:gridlearn/services/auth/local_auth_service.dart';
import 'package:gridlearn/services/local_vocabulary_repository.dart';
import 'package:gridlearn/services/vocabulary_repository.dart';
import 'package:gridlearn/state/vocab_controller.dart';
import 'package:gridlearn/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// Catálogo pequeño para las pruebas de pantallas.
const _miniCatalog = '''
{"version":2,
 "words":{"house":{"en":"house","s":null,"ph":"/haʊs/"},"go":{"en":"go","s":null,"ph":"/goʊ/"},"bank-money":{"en":"bank","s":"money"},"cat":{"en":"cat","s":null}},
 "plans":[
  {"id":"esenciales-1000","title":"1000 palabras esenciales","description":"Las más usadas.","level":"A1–A2","source":"1000englishwords.com","count":2,
   "lessons":[{"n":1,"t":"Lección 1","w":[{"k":"house","es":"casa"},{"k":"go","es":"ir"}]}]},
  {"id":"oxford-a1","title":"Oxford A1 · Principiante","description":"Nivel A1.","level":"A1","source":"Oxford 3000","count":3,
   "lessons":[{"n":1,"t":"Sustantivos","w":[{"k":"bank-money","es":"banco","pos":"n.","lv":"A1"},{"k":"cat","es":"gato","pos":"n.","lv":"A1"},{"k":"house","es":"casa","pos":"n.","lv":"A1"}]}]}
 ]}
''';

class _FailingProgressRepository implements ProgressRepository {
  @override
  Future<Map<String, WordProgress>> load() async => {};
  @override
  Future<void> upsert(Map<String, WordProgress> items) async => throw const RepositoryException('Sin conexión');
  @override
  Future<void> remove(Iterable<String> ids) async => throw const RepositoryException('Sin conexión');
}

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

void main() {
  group('catálogo real (assets/plans/catalog.json)', () {
    late PlanCatalog catalog;
    setUpAll(() {
      catalog = PlanCatalog.parse(File('assets/plans/catalog.json').readAsStringSync());
    });

    test('tiene los 10 planes esperados', () {
      expect(catalog.plans.map((p) => p.id), [
        'esenciales-1000',
        'oxford-a1',
        'oxford-a2',
        'oxford-b1',
        'oxford-b2',
        'oxford-c1',
        'ngsl',
        'nawl',
        'toeic',
        'negocios',
      ]);
      expect(catalog.byId('ngsl')!.wordCount, 2809);
      expect(catalog.byId('esenciales-1000')!.wordCount, 1000);
      expect(catalog.byId('esenciales-1000')!.lessons, hasLength(50));
      expect(catalog.plans.fold<int>(0, (s, p) => s + p.wordCount), greaterThan(5900));
    });

    test('ninguna lección pasa de 30 palabras (un cartón) y ninguna queda vacía', () {
      for (final plan in catalog.plans) {
        for (final lesson in plan.lessons) {
          expect(lesson.words.length, inInclusiveRange(1, 30), reason: '${plan.id} ${lesson.title}');
        }
      }
    });

    test('todas las palabras tienen inglés y español válidos', () {
      for (final plan in catalog.plans) {
        for (final w in plan.words) {
          expect(w.english.trim(), isNotEmpty, reason: w.key);
          expect(w.spanish.trim(), isNotEmpty, reason: w.key);
          expect(w.spanish.length, lessThanOrEqualTo(120), reason: w.key);
        }
      }
    });

    test('todas las palabras tienen fonética AFI entre barras', () {
      for (final plan in catalog.plans) {
        for (final w in plan.words) {
          expect(w.phonetic, matches(RegExp(r'^/[^/]+/(, /[^/]+/)*$')), reason: w.key);
          expect(w.phonetic.length, lessThanOrEqualTo(120), reason: w.key);
        }
      }
      final byKey = {for (final p in catalog.plans) for (final w in p.words) w.key: w};
      expect(byKey['house']!.phonetic, '/haʊs/');
      expect(byKey['abolish']!.phonetic, '/əˈbɑlɪʃ/');
      // Heterónimos: misma escritura, distinta pronunciación según el sentido.
      expect(byKey['live-1']!.phonetic, '/lɪv/');
      expect(byKey['live-2']!.phonetic, '/laɪv/');
      expect(byKey['close-1']!.phonetic, '/kloʊz/');
      expect(byKey['close-2']!.phonetic, '/kloʊs/');
    });

    test('NGSL comparte claves con Oxford (aprenderlas cuenta en ambos)', () {
      final ngsl = catalog.byId('ngsl')!.words.map((w) => w.key).toSet();
      final a1 = catalog.byId('oxford-a1')!.words.map((w) => w.key).toSet();
      expect(ngsl.intersection(a1).length, greaterThan(700));
    });

    test('no hay palabras repetidas dentro de un mismo plan', () {
      for (final plan in catalog.plans) {
        final keys = plan.words.map((w) => w.key).toList();
        expect(keys.toSet(), hasLength(keys.length), reason: plan.id);
      }
    });

    test('los planes Oxford solo tienen palabras de su nivel', () {
      for (final level in ['A1', 'A2', 'B1', 'B2', 'C1']) {
        final plan = catalog.byId('oxford-${level.toLowerCase()}')!;
        expect(plan.words.every((w) => w.level == level), isTrue, reason: level);
      }
    });

    test('las palabras comunes comparten clave entre planes', () {
      final essential = catalog.byId('esenciales-1000')!.words.map((w) => w.key).toSet();
      final a1 = catalog.byId('oxford-a1')!.words.map((w) => w.key).toSet();
      expect(essential.intersection(a1), containsAll(['house', 'go', 'family']));
    });

    test('se corrigieron errores del PDF', () {
      final words = {for (final w in catalog.byId('esenciales-1000')!.words) w.english: w.spanish};
      expect(words['sun'], 'sol');
      expect(words['go'], 'ir');
      expect(words['address'], 'dirección');
    });
  });

  group('progreso por plan (en uso y aprendidas)', () {
    test('se guarda por usuario y por plan', () async {
      final prefs = await _prefs();
      final ana = LearningProgress(LocalProgressRepository(prefs, scope: 'ana'));
      await ana.load();
      await ana.markUsed(['oxford-a1|house', 'oxford-a1|cat']);
      await ana.markLearned(['oxford-a1|cat']);
      expect(ana.isUsed('oxford-a1', 'house'), isTrue);
      expect(ana.isLearned('oxford-a1', 'cat'), isTrue);
      // La misma palabra en otro plan es independiente.
      expect(ana.statusOf('esenciales-1000', 'house'), isNull);

      final again = LearningProgress(LocalProgressRepository(prefs, scope: 'ana'));
      await again.load();
      expect(again.statusOf('oxford-a1', 'house'), WordStatus.used);
      expect(again.statusOf('oxford-a1', 'cat'), WordStatus.learned);
      expect(again.learned.map((e) => e.id), ['oxford-a1|cat']);

      final beto = LearningProgress(LocalProgressRepository(prefs, scope: 'beto'));
      await beto.load();
      expect(beto.items, isEmpty);
    });

    test('"en uso" no pisa lo aprendido y liberar solo quita lo que está en uso', () async {
      final progress = LearningProgress(LocalProgressRepository(await _prefs(), scope: 'x'));
      await progress.load();
      await progress.markLearned(['oxford-a1|cat']);
      await progress.markUsed(['oxford-a1|cat', 'oxford-a1|house']);
      expect(progress.isLearned('oxford-a1', 'cat'), isTrue);
      await progress.release(['oxford-a1|cat', 'oxford-a1|house']);
      expect(progress.isLearned('oxford-a1', 'cat'), isTrue);
      expect(progress.statusOf('oxford-a1', 'house'), isNull);
      await progress.forget(['oxford-a1|cat']);
      expect(progress.items, isEmpty);
    });

    test('cuenta en uso y aprendidas dentro de un plan', () async {
      final catalog = PlanCatalog.parse(_miniCatalog);
      final a1 = catalog.byId('oxford-a1')!;
      final progress = LearningProgress(LocalProgressRepository(await _prefs(), scope: 'x'));
      await progress.load();
      await progress.markUsed(['oxford-a1|house', 'oxford-a1|cat']);
      await progress.markLearned(['oxford-a1|cat']);
      expect(progress.usedIn('oxford-a1', a1.words), 1);
      expect(progress.learnedIn('oxford-a1', a1.words), 1);
      expect(progress.learnedIn('esenciales-1000', catalog.byId('esenciales-1000')!.words), 0);
    });

    test('las palabras de un plan recuerdan su origen al guardarse (las escritas a mano, no)', () {
      final fromPlan = Word(id: '1', english: 'house', spanish: 'casa', createdAt: 0, source: 'oxford-a1|house');
      expect(Word.fromJson(fromPlan.toJson()).source, 'oxford-a1|house');
      expect(Word.fromJson(fromPlan.toJson()).fromPlan, isTrue);
      final manual = Word(id: '2', english: 'Egg', spanish: 'Huevo', createdAt: 0);
      expect(manual.toJson().containsKey('source'), isFalse);
      expect(fromPlan.copyWith(spanish: 'hogar').source, 'oxford-a1|house');
    });

    test('si falla al guardar se deshace el cambio y se avisa', () async {
      final progress = LearningProgress(_FailingProgressRepository());
      await progress.load();
      await expectLater(progress.markUsed(['oxford-a1|house']), throwsA(isA<RepositoryException>()));
      expect(progress.items, isEmpty);
    });
  });

  group('aprender solo con calificación perfecta', () {
    Word w(String id) => Word(id: id, english: id, spanish: id, createdAt: 0);
    GameResult round({required Set<String> right, List<String> missed = const [], bool won = true}) => GameResult(
          mode: GameMode.adventure,
          score: 0,
          stars: 1,
          correct: right.length,
          total: right.length + missed.length,
          bestStreak: 0,
          missed: [for (final id in missed) w(id)],
          rightIds: {...right, ...missed},
          won: won,
        );

    test('una partida perfecta deja aprendidas las palabras acertadas', () {
      final t = MasteryTracker()..startRound(review: false);
      expect(t.finishRound(round(right: {'a', 'b', 'c'})), {'a', 'b', 'c'});
    });

    test('con errores no se aprende nada… hasta repasar las falladas sin errores', () {
      final t = MasteryTracker()..startRound(review: false);
      expect(t.finishRound(round(right: {'a', 'b'}, missed: ['c'])), isEmpty);
      t.startRound(review: true);
      // El repaso también falla: sigue sin aprender.
      expect(t.finishRound(round(right: {}, missed: ['c'])), isEmpty);
      t.startRound(review: true);
      expect(t.finishRound(round(right: {'c'})), {'a', 'b', 'c'});
    });

    test('una partida nueva (no repaso) descarta lo pendiente', () {
      final t = MasteryTracker()..startRound(review: false);
      t.finishRound(round(right: {'a'}, missed: ['b']));
      t.startRound(review: false);
      expect(t.finishRound(round(right: {'b'})), {'b'});
    });

    test('perder (sin vidas) no es una calificación perfecta', () {
      final t = MasteryTracker()..startRound(review: false);
      expect(t.finishRound(round(right: {'a'}, won: false)), isEmpty);
    });
  });

  group('pantallas de planes', () {
    late VocabController controller;
    late LearningProgress progress;

    Future<void> pumpPlans(WidgetTester tester, {Size size = const Size(900, 1400)}) async {
      final prefs = await _prefs();
      controller = await makeController(prefs: prefs);
      progress = LearningProgress(LocalProgressRepository(prefs, scope: 'test'));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(useGoogleFonts: false),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => PlansScreen(
                    controller: controller,
                    progress: progress,
                    catalog: Future.value(PlanCatalog.parse(_miniCatalog)),
                  ),
                )),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
    }

    Future<void> openLesson(WidgetTester tester, String plan, String lesson) async {
      await tester.tap(find.text(plan));
      await tester.pumpAndSettle();
      await tester.tap(find.text(lesson));
      await tester.pumpAndSettle();
    }

    testWidgets('lista los planes con su progreso', (tester) async {
      await pumpPlans(tester);
      expect(find.text('Planes de aprendizaje'), findsOneWidget);
      expect(find.text('1000 palabras esenciales'), findsOneWidget);
      expect(find.text('Oxford A1 · Principiante'), findsOneWidget);
      expect(find.text('0 palabras aprendidas'), findsOneWidget);
      expect(find.textContaining('0 / 3 aprendidas'), findsOneWidget);
    });

    testWidgets('agrega a la grilla solo las palabras elegidas de la lección', (tester) async {
      await pumpPlans(tester);
      await openLesson(tester, 'Oxford A1 · Principiante', 'Sustantivos');
      expect(find.textContaining('(money)'), findsOneWidget, reason: '"bank" muestra su sentido');
      expect(find.text('house  /haʊs/'), findsOneWidget, reason: 'palabra y fonética');
      expect(find.text('Por aprender · 3'), findsOneWidget);
      // Sin selección el botón está desactivado.
      expect(tester.widget<ButtonStyleButton>(find.widgetWithText(FilledButton, 'Agregar a la grilla')).enabled, isFalse);

      await tester.tap(find.textContaining('house'));
      await tester.tap(find.textContaining('cat'));
      await tester.pump();
      await tester.tap(find.text('Agregar 2 palabras a la grilla'));
      await tester.pumpAndSettle();

      // En el orden de la lección (bank, cat, house).
      expect(controller.words.map((w) => w.english), ['cat', 'house'], reason: 'solo las 2 elegidas');
      expect(controller.words.map((w) => w.source), ['oxford-a1|cat', 'oxford-a1|house']);
      expect(controller.words.last.phonetic, '/haʊs/');
      expect(progress.isUsed('oxford-a1', 'house'), isTrue);
      expect(progress.isLearned('oxford-a1', 'house'), isFalse, reason: 'en uso, no aprendida');
      expect(progress.statusOf('oxford-a1', 'bank-money'), isNull);
      expect(find.text('Por aprender · 1'), findsOneWidget);
      expect(find.text('En uso · 2'), findsOneWidget);
      expect(find.text('En la grilla'), findsNWidgets(2));
      expect(find.textContaining('Se marcarán como aprendidas'), findsOneWidget);

      // En otro plan, "house" sigue libre.
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await openLesson(tester, '1000 palabras esenciales', 'Lección 1');
      expect(find.text('Por aprender · 2'), findsOneWidget);
      expect(find.text('En la grilla'), findsOneWidget, reason: 'pero no se puede repetir en la grilla');
    });

    testWidgets('"Ver grilla" vuelve a la pantalla principal', (tester) async {
      await pumpPlans(tester);
      await openLesson(tester, '1000 palabras esenciales', 'Lección 1');
      await tester.tap(find.text('Seleccionar todas'));
      await tester.pump();
      await tester.tap(find.text('Agregar 2 palabras a la grilla'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver grilla'));
      await tester.pumpAndSettle();
      expect(find.byType(PlansScreen), findsNothing);
      expect(controller.words.map((w) => w.english), ['house', 'go']);
    });

    testWidgets('las aprendidas van al final, no se pueden elegir y completan la lección', (tester) async {
      await pumpPlans(tester);
      await progress.markLearned(['oxford-a1|house']);
      await openLesson(tester, 'Oxford A1 · Principiante', 'Sustantivos');
      expect(find.text('Aprendidas · 1'), findsOneWidget);
      double y(Finder f) => tester.getTopLeft(f).dy;
      expect(y(find.textContaining('house')), greaterThan(y(find.textContaining('cat'))));
      await tester.tap(find.textContaining('house'));
      await tester.pump();
      expect(find.text('Agregar a la grilla'), findsOneWidget, reason: 'tocar una aprendida no la selecciona');

      await progress.markLearned(['oxford-a1|bank-money', 'oxford-a1|cat']);
      await tester.pumpAndSettle();
      expect(find.textContaining('¡Lección completa!'), findsOneWidget);
      expect(find.text('Agregar a la grilla'), findsNothing);
    });

    testWidgets('no deja agregar más palabras que casillas libres', (tester) async {
      await pumpPlans(tester);
      controller.addWords([
        for (var i = 0; i < 29; i++) (english: 'w$i', spanish: 'p$i', phonetic: '', source: ''),
      ]);
      await openLesson(tester, 'Oxford A1 · Principiante', 'Sustantivos');
      await tester.tap(find.textContaining('house'));
      await tester.tap(find.textContaining('cat'));
      await tester.pump();
      expect(find.textContaining('solo quedan 1 casillas libres'), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(find.widgetWithText(FilledButton, 'Agregar 2 palabras a la grilla')).enabled,
          isFalse);
    });
  });

  testWidgets('Guardados › Palabras aprendidas muestra solo lo aprendido, aparte de los bingos', (tester) async {
    final prefs = await _prefs();
    final controller = await makeController(prefs: prefs);
    final progress = LearningProgress(LocalProgressRepository(prefs, scope: 'g'));
    await progress.load();
    await progress.markUsed(['oxford-a1|cat']);
    await progress.markLearned(['oxford-a1|house']);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(useGoogleFonts: false),
      home: Scaffold(
        body: SavedVocabulariesScreen(
          controller: controller,
          progress: progress,
          embedded: true,
          catalog: Future.value(PlanCatalog.parse(_miniCatalog)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Aún no guardaste ningún bingo'), findsOneWidget);

    await tester.tap(find.text('Palabras aprendidas'));
    await tester.pumpAndSettle();
    expect(find.text('1 palabra aprendida'), findsOneWidget);
    expect(find.text('house  /haʊs/'), findsOneWidget);
    expect(find.text('Oxford A1 · Principiante · Sustantivos'), findsOneWidget);
    expect(find.textContaining('cat'), findsNothing, reason: 'en uso no es aprendida');

    await tester.tap(find.byTooltip('Volver a estudiar'));
    await tester.pumpAndSettle();
    expect(progress.statusOf('oxford-a1', 'house'), isNull);
    expect(find.textContaining('Aún no tienes palabras aprendidas'), findsOneWidget);
  });

  testWidgets('con la grilla vacía la pantalla principal invita a usar un plan (catálogo real)', (tester) async {
    // El asset real (≈1 MB) se lee en tiempo real, fuera del reloj simulado de la
    // prueba; la pantalla principal lo usa para los iconos de las casillas.
    await tester.runAsync(() => PlanCatalog.load());
    final prefs = await _prefs();
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GridLearnApp(
      auth: LocalAuthService(),
      prefs: prefs,
      repositoryFor: (user) => LocalVocabularyRepository(prefs, scope: user.id),
      useGoogleFonts: false,
    ));
    await tester.pumpAndSettle();
    expect(find.text('¿No quieres escribir las palabras?'), findsOneWidget);
    expect(find.text('Planes'), findsOneWidget);

    // El asset real (≈500 KB) se lee en tiempo real, fuera del reloj simulado de la prueba.
    await tester.runAsync(() => PlanCatalog.load());
    await tester.tap(find.text('Ver planes'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(find.byType(PlansScreen), findsOneWidget);
    expect(find.text('Oxford C1 · Avanzado'), findsOneWidget);

    // Al agregar palabras de una lección, la invitación desaparece.
    final home = tester.widget<HomeScreen>(find.byType(HomeScreen, skipOffstage: false));
    home.controller.addWords([
      (english: 'house', spanish: 'casa', phonetic: '/haʊs/', source: 'oxford-a1|house'),
      (english: 'Egg', spanish: 'Huevo', phonetic: '', source: ''),
    ]);
    await home.progress.markUsed(['oxford-a1|house']);
    await tester.tap(find.byTooltip('Tu cartón de bingo'));
    await tester.pumpAndSettle();
    expect(find.text('¿No quieres escribir las palabras?'), findsNothing);

    // "Limpiar" vacía la grilla (tras confirmar) y libera las palabras en uso.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Limpiar'));
    await tester.pumpAndSettle();
    expect(find.text('Limpiar la grilla'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Limpiar'));
    await tester.pumpAndSettle();
    expect(home.controller.words, isEmpty);
    expect(home.progress.statusOf('oxford-a1', 'house'), isNull);
    expect(find.text('¿No quieres escribir las palabras?'), findsOneWidget);
  });
}
