import 'dart:convert';

import 'package:flutter/services.dart';

/// Ruta del catálogo generado por `tool/plans/build_plans.py`.
const planCatalogAsset = 'assets/plans/catalog.json';

/// Una palabra dentro de una lección. [key] es la clave estable del catálogo:
/// la misma palabra en dos planes comparte clave (y su estado "aprendida").
class PlanWord {
  const PlanWord({
    required this.key,
    required this.english,
    required this.spanish,
    this.sense,
    this.phonetic = '',
    this.partOfSpeech = '',
    this.level,
    this.icon = '',
    this.iconSpecific = true,
  });

  final String key;
  final String english;
  final String spanish;

  /// Sentido cuando hay varias entradas iguales: bank (money) / bank (river).
  final String? sense;

  /// Pronunciación en AFI (inglés americano), p. ej. `/əˈbɑlɪʃ/`.
  final String phonetic;
  final String partOfSpeech;

  /// Nivel CEFR (A1–C1), si la lista lo indica.
  final String? level;

  /// Emoji alusivo a la palabra (vacío si no tiene; ver `tool/plans/icons.py`).
  final String icon;

  /// true: el emoji representa la palabra misma; false: su campo de significado.
  final bool iconSpecific;
}

class PlanLesson {
  const PlanLesson({required this.number, required this.title, required this.words});

  final int number;
  final String title;
  final List<PlanWord> words;
}

class LearningPlan {
  const LearningPlan({
    required this.id,
    required this.title,
    required this.description,
    required this.level,
    required this.source,
    required this.lessons,
  });

  final String id;
  final String title;
  final String description;
  final String? level;
  final String source;
  final List<PlanLesson> lessons;

  Iterable<PlanWord> get words => lessons.expand((l) => l.words);
  int get wordCount => lessons.fold(0, (sum, l) => sum + l.words.length);
}

/// Los planes de aprendizaje incluidos en la app (estrategias de vocabulario).
class PlanCatalog {
  const PlanCatalog(this.plans);

  final List<LearningPlan> plans;

  LearningPlan? byId(String id) {
    for (final p in plans) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Todas las claves distintas del catálogo.
  Set<String> get allKeys => {for (final p in plans) for (final w in p.words) w.key};

  static PlanCatalog parse(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final words = (json['words'] as Map<String, dynamic>).cast<String, Map<String, dynamic>>();
    return PlanCatalog([
      for (final p in (json['plans'] as List).cast<Map<String, dynamic>>())
        LearningPlan(
          id: p['id'] as String,
          title: p['title'] as String,
          description: p['description'] as String? ?? '',
          level: p['level'] as String?,
          source: p['source'] as String? ?? '',
          lessons: [
            for (final l in (p['lessons'] as List).cast<Map<String, dynamic>>())
              PlanLesson(
                number: l['n'] as int,
                title: l['t'] as String,
                words: [
                  for (final w in (l['w'] as List).cast<Map<String, dynamic>>())
                    PlanWord(
                      key: w['k'] as String,
                      english: words[w['k']]?['en'] as String? ?? w['k'] as String,
                      sense: words[w['k']]?['s'] as String?,
                      phonetic: words[w['k']]?['ph'] as String? ?? '',
                      icon: words[w['k']]?['ic'] as String? ?? '',
                      iconSpecific: words[w['k']]?['ik'] != 'c',
                      spanish: w['es'] as String,
                      partOfSpeech: w['pos'] as String? ?? '',
                      level: w['lv'] as String?,
                    ),
                ],
              ),
          ],
        ),
    ]);
  }

  static Future<PlanCatalog>? _cached;

  /// Carga (una sola vez) el catálogo empaquetado en la app.
  static Future<PlanCatalog> load([AssetBundle? bundle]) {
    return _cached ??= (bundle ?? rootBundle)
        .loadString(planCatalogAsset)
        .then(parse)
        .catchError((Object e) {
      _cached = null;
      throw e;
    });
  }
}
