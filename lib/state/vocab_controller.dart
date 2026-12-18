import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logic/grid_builder.dart';
import '../logic/row_cover.dart';
import '../models/vocabulary.dart';
import '../models/word.dart';
import '../services/draft_storage.dart';
import '../services/vocabulary_repository.dart';

/// Estado del vocabulario que se está editando: título opcional, palabras,
/// grilla del bingo y guardado/apertura de vocabularios.
///
/// Las palabras se guardan en orden de llegada (la primera ocupa la primera
/// casilla). El borrador se conserva localmente para no perder el trabajo al
/// recargar la página.
class VocabController extends ChangeNotifier {
  VocabController({required VocabularyRepository repository, required DraftStorage draft})
      : _repository = repository,
        _draft = draft {
    final restored = draft.load();
    _id = restored.vocabulary.id;
    _title = restored.vocabulary.title;
    _words = [...restored.vocabulary.words];
    _dirty = restored.dirty;
    _shape = draft.loadShape();
    _grid = buildGrid(_words, _shape);
  }

  final VocabularyRepository _repository;
  final DraftStorage _draft;

  String? _id;
  String _title = '';
  List<Word> _words = [];
  late List<GridSlot> _grid;
  late GridShape _shape;

  /// Filas tapadas para practicar (no se guarda: es solo para la sesión).
  final Map<int, RowCover> _rowCovers = {};
  Word? _editing;
  bool _dirty = false;
  bool _saving = false;
  int _idCounter = 0;

  /// Id del vocabulario guardado que está abierto; `null` si aún no se guardó.
  String? get id => _id;
  String get title => _title;

  /// Palabras en orden de llegada.
  List<Word> get words => List.unmodifiable(_words);
  List<GridSlot> get grid => _grid;

  /// Dimensiones de la grilla (5 x 6 por defecto).
  GridShape get shape => _shape;

  /// Cambia las dimensiones de la grilla. Las palabras no cambian: si no caben,
  /// siguen en el listado. Se recuerda para la próxima vez.
  void setShape(GridShape shape) {
    if (shape == _shape) return;
    _shape = shape;
    _rowCovers.clear();
    _grid = buildGrid(_words, _shape);
    unawaited(_draft.saveShape(shape));
    notifyListeners();
  }
  Word? get editing => _editing;
  bool get saving => _saving;

  bool get hasContent => _title.trim().isNotEmpty || _words.isNotEmpty;

  /// Hay algo que se perdería al abrir otro vocabulario o cerrar sesión.
  bool get hasUnsavedWork => _dirty && hasContent;

  /// El vocabulario abierto ya está guardado y sin cambios pendientes.
  bool get isSaved => _id != null && !_dirty;

  // --- Título y palabras ----------------------------------------------------

  void setTitle(String value) {
    final next = value.length > maxTitleLength ? value.substring(0, maxTitleLength) : value;
    if (next == _title) return;
    _title = next;
    _changed();
  }

  /// Si [english] ya está en el vocabulario (sin distinguir mayúsculas),
  /// sin contar la palabra [exceptId] (la que se está editando).
  bool hasWord(String english, {String? exceptId}) {
    final id = english.trim().toLowerCase();
    return _words.any((w) => w.id != exceptId && w.english.trim().toLowerCase() == id);
  }

  void addWord({required String english, required String spanish, String phonetic = ''}) {
    final word = Word(
      id: '${DateTime.now().microsecondsSinceEpoch}-${_idCounter++}',
      english: english.trim(),
      spanish: spanish.trim(),
      phonetic: phonetic.trim(),
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _editing = null;
    _setWords([..._words, word]);
  }

  void updateWord(String id, {required String english, required String spanish, String phonetic = ''}) {
    _editing = null;
    _setWords([
      for (final w in _words)
        if (w.id == id)
          w.copyWith(
            english: english.trim(),
            spanish: spanish.trim(),
            phonetic: phonetic.trim(),
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          )
        else
          w,
    ]);
  }

  /// Cómo está tapada la fila [row] (empieza en 0).
  RowCover rowCover(int row) => _rowCovers[row] ?? RowCover.none;

  /// Hay alguna fila tapada.
  bool get hasRowCovers => _rowCovers.isNotEmpty;

  /// Difumina u oculta el inglés o el español de la fila [row] para practicarla.
  void setRowCover(int row, RowCover cover) {
    if (rowCover(row) == cover) return;
    cover == RowCover.none ? _rowCovers.remove(row) : _rowCovers[row] = cover;
    notifyListeners();
  }

  /// Destapa todas las filas.
  void clearRowCovers() {
    if (_rowCovers.isEmpty) return;
    _rowCovers.clear();
    notifyListeners();
  }

  /// Casillas libres en la grilla.
  int get freeSlots => _words.length >= _shape.size ? 0 : _shape.size - _words.length;

  /// Agrega al final varias palabras (por ejemplo, las elegidas en una lección).
  /// Se saltan las que ya están en el vocabulario. Devuelve las agregadas.
  List<Word> addWords(List<({String english, String spanish, String phonetic, String source})> words) {
    final now = DateTime.now();
    final added = <Word>[];
    final seen = {for (final w in _words) w.english.trim().toLowerCase()};
    for (final w in words) {
      if (!seen.add(w.english.trim().toLowerCase())) continue;
      added.add(Word(
        id: '${now.microsecondsSinceEpoch}-${_idCounter++}',
        english: w.english.trim(),
        spanish: w.spanish.trim(),
        phonetic: w.phonetic.trim(),
        source: w.source,
        createdAt: now.millisecondsSinceEpoch,
      ));
    }
    if (added.isNotEmpty) {
      _editing = null;
      _setWords([..._words, ...added]);
    }
    return added;
  }

  /// Quita todas las palabras (el título se conserva). Devuelve las quitadas.
  List<Word> clearWords() {
    final removed = [..._words];
    if (removed.isEmpty) return removed;
    _editing = null;
    _setWords([]);
    return removed;
  }

  void removeWord(String id) {
    if (_editing?.id == id) _editing = null;
    _setWords(_words.where((w) => w.id != id).toList());
  }

  void startEditing(Word word) {
    _editing = word;
    notifyListeners();
  }

  void cancelEditing() {
    _editing = null;
    notifyListeners();
  }

  // --- Vocabularios guardados -----------------------------------------------

  /// Guarda (crea o actualiza) el vocabulario actual. Lanza [RepositoryException]
  /// con un mensaje para el usuario si falla.
  Future<void> save() async {
    if (_saving) return;
    _saving = true;
    notifyListeners();
    try {
      final id = await _repository.save(Vocabulary(id: _id, title: _title.trim(), words: _words));
      _id = id;
      _dirty = false;
      await _persistDraft();
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<List<VocabularySummary>> listSaved() => _repository.list();

  /// Abre un vocabulario guardado, reemplazando el actual.
  Future<void> openSaved(String id) async {
    final vocabulary = await _repository.load(id);
    _replaceWith(vocabulary, dirty: false);
  }

  Future<void> deleteSaved(String id) async {
    await _repository.delete(id);
    if (_id == id) startNew();
  }

  /// Empieza un vocabulario vacío (descarta el actual).
  void startNew() => _replaceWith(const Vocabulary(), dirty: false);

  /// Empieza un vocabulario nuevo, aún sin guardar, con [title] y [words]
  /// (por ejemplo, una lección de un plan de aprendizaje, con su fonética).
  void startWith({
    required String title,
    required List<({String english, String spanish, String phonetic})> words,
  }) {
    final now = DateTime.now();
    _replaceWith(
      Vocabulary(
        title: title.length > maxTitleLength ? title.substring(0, maxTitleLength) : title,
        words: [
          for (final w in words)
            Word(
              id: '${now.microsecondsSinceEpoch}-${_idCounter++}',
              english: w.english,
              spanish: w.spanish,
              phonetic: w.phonetic,
              createdAt: now.millisecondsSinceEpoch,
            ),
        ],
      ),
      dirty: true,
    );
  }

  /// Borra el borrador local (al cerrar sesión).
  Future<void> discardDraft() => _draft.clear();

  // --- Internos -------------------------------------------------------------

  void _replaceWith(Vocabulary vocabulary, {required bool dirty}) {
    _id = vocabulary.id;
    _title = vocabulary.title;
    _words = [...vocabulary.words];
    _dirty = dirty;
    _editing = null;
    _rowCovers.clear();
    _grid = buildGrid(_words, _shape);
    unawaited(_persistDraft());
    notifyListeners();
  }

  void _setWords(List<Word> next) {
    _words = next;
    _grid = buildGrid(_words, _shape);
    _changed();
  }

  void _changed() {
    _dirty = true;
    unawaited(_persistDraft());
    notifyListeners();
  }

  Future<void> _persistDraft() {
    return _draft.save(Vocabulary(id: _id, title: _title, words: _words), dirty: _dirty);
  }
}
