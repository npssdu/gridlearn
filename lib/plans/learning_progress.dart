import 'package:flutter/foundation.dart';

import 'plan_catalog.dart';
import 'progress_repository.dart';

/// Estado de una palabra de un plan para el usuario.
enum WordStatus {
  /// Se agregó a la grilla (a un bingo), pero aún no se aprendió.
  used,

  /// Se acertó en una evaluación con calificación perfecta.
  learned,
}

/// Progreso guardado de una palabra de un plan.
@immutable
class WordProgress {
  const WordProgress(this.status, this.updatedAt);

  final WordStatus status;
  final DateTime updatedAt;

  @override
  bool operator ==(Object other) =>
      other is WordProgress && other.status == status && other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(status, updatedAt);
}

/// Identificador de una palabra dentro de un plan: `oxford-a1|house`.
///
/// El progreso es **por plan**: "house" en Oxford A1 y "house" en NGSL son
/// independientes. Una palabra aparece una sola vez en cada plan.
String planWordId(String planId, String key) => '$planId|$key';

/// Separa un [planWordId] en plan y clave.
({String planId, String key}) splitPlanWordId(String id) {
  final i = id.indexOf('|');
  return (planId: id.substring(0, i), key: id.substring(i + 1));
}

/// Palabras de los planes que el usuario usó en la grilla o ya aprendió.
///
/// * Al agregar palabras de una lección a la grilla quedan **en uso**.
/// * Pasan a **aprendidas** solo al superar una evaluación con calificación
///   perfecta (ver `GameShell`).
/// * Si se quitan de la grilla antes de aprenderlas, vuelven a estar libres.
class LearningProgress extends ChangeNotifier {
  LearningProgress(this._repository, {DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  final ProgressRepository _repository;
  final DateTime Function() _now;
  Map<String, WordProgress> _items = {};
  bool _loaded = false;
  bool _loading = false;
  Object? _error;

  bool get loaded => _loaded;
  bool get loading => _loading;
  Object? get error => _error;
  Map<String, WordProgress> get items => Map.unmodifiable(_items);

  WordStatus? statusOf(String planId, String key) => _items[planWordId(planId, key)]?.status;
  bool isLearned(String planId, String key) => statusOf(planId, key) == WordStatus.learned;
  bool isUsed(String planId, String key) => statusOf(planId, key) == WordStatus.used;

  int learnedIn(String planId, Iterable<PlanWord> words) => words.where((w) => isLearned(planId, w.key)).length;
  int usedIn(String planId, Iterable<PlanWord> words) => words.where((w) => isUsed(planId, w.key)).length;

  /// Palabras aprendidas en todos los planes, de la más reciente a la más antigua.
  List<({String id, DateTime learnedAt})> get learned {
    final out = [
      for (final e in _items.entries)
        if (e.value.status == WordStatus.learned) (id: e.key, learnedAt: e.value.updatedAt),
    ]..sort((a, b) => b.learnedAt.compareTo(a.learnedAt));
    return out;
  }

  /// Carga el progreso (una vez; [force] para reintentar).
  Future<void> load({bool force = false}) async {
    if (_loading || (_loaded && !force)) return;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _items = await _repository.load();
      _loaded = true;
    } catch (e) {
      _error = e;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Marca [ids] (ver [planWordId]) como en uso. Las ya aprendidas no cambian.
  Future<void> markUsed(Iterable<String> ids) {
    final now = _now();
    return _apply({
      for (final id in ids)
        if (_items[id] == null) id: WordProgress(WordStatus.used, now),
    });
  }

  /// Marca [ids] como aprendidas.
  Future<void> markLearned(Iterable<String> ids) {
    final now = _now();
    return _apply({
      for (final id in ids)
        if (_items[id]?.status != WordStatus.learned) id: WordProgress(WordStatus.learned, now),
    });
  }

  /// Libera las palabras [ids] que estaban en uso sin aprender (se quitaron de
  /// la grilla). Las aprendidas no cambian.
  Future<void> release(Iterable<String> ids) {
    return _apply({
      for (final id in ids)
        if (_items[id]?.status == WordStatus.used) id: null,
    });
  }

  /// Quita [ids] de las aprendidas para volver a estudiarlas.
  Future<void> forget(Iterable<String> ids) {
    return _apply({
      for (final id in ids)
        if (_items[id] != null) id: null,
    });
  }

  /// Aplica los cambios ([null] = borrar). Se ven al instante; si falla al
  /// guardar se deshacen y se relanza el error (con un mensaje para el usuario).
  Future<void> _apply(Map<String, WordProgress?> changes) async {
    if (changes.isEmpty) return;
    final before = {for (final id in changes.keys) id: _items[id]};
    void write(Map<String, WordProgress?> values) {
      values.forEach((id, value) => value == null ? _items.remove(id) : _items[id] = value);
      notifyListeners();
    }

    write(changes);
    try {
      final upserts = {
        for (final e in changes.entries)
          if (e.value != null) e.key: e.value!,
      };
      final removals = [
        for (final e in changes.entries)
          if (e.value == null) e.key,
      ];
      if (upserts.isNotEmpty) await _repository.upsert(upserts);
      if (removals.isNotEmpty) await _repository.remove(removals);
    } catch (_) {
      write(before);
      rethrow;
    }
  }
}
