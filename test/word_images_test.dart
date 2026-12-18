import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridlearn/images/word_images.dart';
import 'package:gridlearn/layout/breakpoints.dart';
import 'package:gridlearn/models/word.dart';
import 'package:gridlearn/plans/plan_catalog.dart';
import 'package:gridlearn/theme/app_theme.dart';
import 'package:gridlearn/widgets/bingo_grid.dart';
import 'package:gridlearn/widgets/word_image_sheet.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

/// Catálogo pequeño: house (icono de la palabra), talk (de categoría), the (sin icono)
/// y bank con dos sentidos.
const _catalog = '''
{"version":3,
 "words":{
  "house":{"en":"house","s":null,"ph":"/haʊs/","ic":"🏠","ik":"e"},
  "talk":{"en":"talk","s":null,"ph":"/tɔk/","ic":"💬","ik":"c"},
  "the":{"en":"the","s":null,"ph":"/ðə/"},
  "bank-money":{"en":"bank","s":"money","ph":"/bæŋk/","ic":"🏦","ik":"e"},
  "bank-river":{"en":"bank","s":"river","ph":"/bæŋk/","ic":"🏞️","ik":"e"}},
 "plans":[{"id":"p","title":"P","description":"","level":"A1","source":"x","count":5,
   "lessons":[{"n":1,"t":"L","w":[{"k":"house","es":"casa"},{"k":"talk","es":"hablar"},{"k":"the","es":"el"},
     {"k":"bank-money","es":"banco"},{"k":"bank-river","es":"orilla"}]}]}]}
''';

Future<SharedPreferences> _prefs() async {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

Future<WordImages> _images({SharedPreferences? prefs}) async {
  final images = WordImages(prefs ?? await _prefs(), scope: 'ana');
  images.useCatalog(PlanCatalog.parse(_catalog));
  return images;
}

Uint8List _png(int width, int height) =>
    img.encodePng(img.Image(width: width, height: height)..clear(img.ColorRgb8(30, 120, 200)));

void main() {
  group('iconos del catálogo', () {
    test('el catálogo real tiene iconos alusivos y las palabras gramaticales no', () {
      final catalog = PlanCatalog.parse(File('assets/plans/catalog.json').readAsStringSync());
      final words = {for (final p in catalog.plans) for (final w in p.words) w.key: w};
      expect(words['house']!.icon, '🏠');
      expect(words['dog']!.icon, '🐕');
      expect(words['apple']!.icon, '🍎');
      expect(words['car']!.icon, '🚗');
      expect(words['house']!.iconSpecific, isTrue);
      expect(words['the']!.icon, isEmpty);
      final withIcon = words.values.where((w) => w.icon.isNotEmpty).length;
      expect(withIcon, greaterThan(4500), reason: 'cerca de 3 de cada 4 palabras');
      expect(words.values.where((w) => w.icon.isNotEmpty && w.iconSpecific).length, greaterThan(1400));
    });

    test('se buscan por clave (sentido) y, si no, por la palabra en inglés', () async {
      final images = await _images();
      expect(images.iconFor('bank', source: 'p|bank-river')!.emoji, '🏞️');
      expect(images.iconFor('Bank')!.emoji, '🏦', reason: 'escrita a mano: el primero específico');
      expect(images.iconFor(' HOUSE ')!.emoji, '🏠');
      expect(images.iconFor('the'), isNull);
    });

    test('el modo decide qué se ve y se recuerda', () async {
      final prefs = await _prefs();
      final images = await _images(prefs: prefs);
      expect(images.mode, GridImageMode.all, reason: 'por defecto se ven todos');
      expect(images.imageFor('talk')!.specific, isFalse);

      images.setMode(GridImageMode.wordOnly);
      expect(images.imageFor('house')!.emoji, '🏠');
      expect(images.imageFor('talk'), isNull, reason: 'los de categoría se ocultan');

      images.setMode(GridImageMode.off);
      expect(images.imageFor('house'), isNull);

      final again = WordImages(prefs, scope: 'ana');
      expect(again.mode, GridImageMode.off);
      expect(WordImages(prefs, scope: 'beto').mode, GridImageMode.all, reason: 'por usuario');
    });
  });

  group('imagen propia', () {
    test('se reduce, se guarda en el dispositivo y tiene prioridad sobre el icono', () async {
      final prefs = await _prefs();
      final images = await _images(prefs: prefs);
      await images.setUserImage('House', _png(800, 400));

      final own = images.imageFor('house')!;
      expect(own.bytes, isNotNull);
      final stored = img.decodeImage(own.bytes!)!;
      expect(stored.width, WordImages.maxSide);
      expect(stored.height, WordImages.maxSide ~/ 2);

      final again = WordImages(prefs, scope: 'ana');
      expect(again.hasUserImage('HOUSE'), isTrue, reason: 'persiste y no distingue mayúsculas');
      expect(WordImages(prefs, scope: 'beto').hasUserImage('house'), isFalse);

      await images.removeUserImage('house');
      expect(images.imageFor('house')!.emoji, '🏠', reason: 'vuelve el icono');
      expect(WordImages(prefs, scope: 'ana').hasUserImage('house'), isFalse);
    });

    test('las imágenes pequeñas no se agrandan y un archivo inválido da un mensaje claro', () async {
      final images = await _images();
      await images.setUserImage('dog', _png(50, 40));
      expect(img.decodeImage(images.userImage('dog')!)!.width, 50);
      await expectLater(
        images.setUserImage('cat', Uint8List.fromList([1, 2, 3])),
        throwsA(isA<WordImageException>()),
      );
      expect(images.hasUserImage('cat'), isFalse);
    });

    test('las palabras sin icono pueden tener imagen propia', () async {
      final images = await _images();
      expect(images.imageFor('the'), isNull);
      await images.setUserImage('the', _png(10, 10));
      expect(images.imageFor('the')!.bytes, isNotNull);
    });
  });

  group('en pantalla', () {
    Future<(WordImages, dynamic)> pumpGrid(WidgetTester tester) async {
      final prefs = await _prefs();
      final controller = await makeController(prefs: prefs);
      final images = await _images(prefs: prefs);
      controller.addWords([
        (english: 'house', spanish: 'casa', phonetic: '/haʊs/', source: 'p|house'),
        (english: 'talk', spanish: 'hablar', phonetic: '', source: ''),
        (english: 'the', spanish: 'el', phonetic: '', source: ''),
      ]);
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(useGoogleFonts: false),
        home: Scaffold(
          body: SingleChildScrollView(
            child: BingoGrid(controller: controller, size: ScreenSize.compact, images: images),
          ),
        ),
      ));
      return (images, controller);
    }

    testWidgets('la grilla muestra el icono en el centro de la casilla y se puede ocultar', (tester) async {
      final (images, _) = await pumpGrid(tester);
      expect(find.text('🏠'), findsOneWidget);
      expect(find.text('💬'), findsOneWidget);
      // El icono queda entre la palabra en inglés y la traducción.
      double y(Finder f) => tester.getCenter(f).dy;
      expect(y(find.text('🏠')), greaterThan(y(find.text('HOUSE'))));
      expect(y(find.text('🏠')), lessThan(y(find.text('casa'))));

      images.setMode(GridImageMode.wordOnly);
      await tester.pump();
      expect(find.text('💬'), findsNothing);
      expect(find.text('🏠'), findsOneWidget);

      images.setMode(GridImageMode.off);
      await tester.pump();
      expect(find.text('🏠'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('una imagen propia reemplaza al icono en la casilla', (tester) async {
      final (images, _) = await pumpGrid(tester);
      await tester.runAsync(() => images.setUserImage('house', _png(300, 300)));
      await tester.pump();
      expect(find.text('🏠'), findsNothing);
      expect(find.bySemanticsLabel('Imagen propia'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('la hoja de imagen elige una del dispositivo y la quita', (tester) async {
      final images = await _images();
      const word = Word(id: '1', english: 'house', spanish: 'casa', createdAt: 0);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.build(useGoogleFonts: false),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showWordImageSheet(
                context,
                word: word,
                images: images,
                pickImage: () async => _png(64, 64),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Icono de la palabra'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.text('Elegir imagen del dispositivo'));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(images.hasUserImage('house'), isTrue);
      expect(find.text('Tu imagen'), findsOneWidget);

      await tester.tap(find.text('Quitar mi imagen (volver al icono)'));
      await tester.pumpAndSettle();
      expect(images.hasUserImage('house'), isFalse);
    });
  });
}
