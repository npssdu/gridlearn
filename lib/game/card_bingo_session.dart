import 'dart:math';

import '../logic/grid_builder.dart';
import '../models/word.dart';
import 'game_result.dart';

/// Qué muestran las casillas del cartón.
enum CardFace {
  both('Ambos'),
  english('Inglés'),
  spanish('Español');

  const CardFace(this.label);
  final String label;
}

/// Una línea completa del cartón: fila, columna o diagonal.
class BingoLine {
  const BingoLine(this.kind, this.number, this.cells);

  /// "Fila", "Columna" o "Diagonal".
  final String kind;

  /// Empieza en 1.
  final int number;

  /// Posiciones de las casillas.
  final List<int> cells;

  String get label => kind == 'Diagonal' ? 'Diagonal $number' : '$kind $number';
}

/// Juego "Bingo": el cartón de la grilla principal para jugar libre o en grupo.
///
/// * Se **marcan** y desmarcan casillas tocándolas.
/// * **Mezclar** pone las palabras en otro orden al azar (las marcas siguen a
///   su palabra).
/// * **Cantar** saca una palabra al azar que aún no salió (para jugar solo, o
///   para que la app sea quien canta en un juego en grupo).
/// * **Comprobar** revisa el cartón contra las palabras cantadas: marcas de
///   palabras que no salieron y cantadas que faltan por marcar.
/// * Se detectan las **líneas** (filas, columnas y, si el cartón es cuadrado,
///   diagonales) y el **cartón lleno**. Las casillas vacías cuentan como libres.
///
/// Con palabras cantadas la partida se califica (las bien marcadas pueden
/// quedar aprendidas); sin cantar, es juego libre y no se califica.
class CardBingoSession {
  CardBingoSession(List<Word> words, {required this.shape, Random? random})
      : random = random ?? Random(),
        words = words.take(shape.size).toList() {
    _order = [...this.words];
  }

  final GridShape shape;
  final Random random;

  /// Palabras del cartón (las que caben en la grilla), en su orden original.
  final List<Word> words;
  late List<Word> _order;

  final Set<String> marked = {};
  final List<String> called = [];
  CardFace face = CardFace.both;
  final Stopwatch _clock = Stopwatch()..start();
  int shuffles = 0;

  /// Casilla [i]: su palabra, o null si está vacía (libre).
  Word? at(int i) => i < _order.length ? _order[i] : null;

  int get cellCount => shape.size;
  int indexOf(String wordId) => _order.indexWhere((w) => w.id == wordId);

  bool isMarked(String wordId) => marked.contains(wordId);
  bool isCalled(String wordId) => called.contains(wordId);

  void toggle(String wordId) {
    if (!marked.remove(wordId)) marked.add(wordId);
  }

  void clearMarks() => marked.clear();

  /// Pone las palabras en otro orden al azar (distinto del actual si se puede).
  void shuffle() {
    final before = _order.map((w) => w.id).join();
    for (var attempt = 0; attempt < 5; attempt++) {
      _order.shuffle(random);
      if (_order.length < 2 || _order.map((w) => w.id).join() != before) break;
    }
    shuffles++;
  }

  /// Vuelve al orden de la grilla principal.
  void restoreOrder() => _order = [...words];

  /// Canta una palabra al azar que aún no salió; null si ya salieron todas.
  Word? callNext() {
    final pending = words.where((w) => !called.contains(w.id)).toList();
    if (pending.isEmpty) return null;
    final word = pending[random.nextInt(pending.length)];
    called.add(word.id);
    return word;
  }

  Word? get lastCalled => called.isEmpty ? null : words.firstWhere((w) => w.id == called.last);

  /// Todas las palabras del cartón ya se cantaron.
  bool get allCalled => called.length == words.length;

  /// Lo que se canta va en el idioma que no se ve en el cartón.
  String callText(Word w) => face == CardFace.spanish ? w.english : w.spanish;

  /// Marcadas que no se cantaron (solo si ya se cantó alguna).
  Set<String> get wrongMarks => called.isEmpty ? {} : marked.where((id) => !called.contains(id)).toSet();

  /// Cantadas que faltan por marcar.
  Set<String> get missingMarks => called.where((id) => !marked.contains(id)).toSet();

  /// Todas las líneas posibles del cartón.
  List<BingoLine> get _allLines {
    final c = shape.columns;
    final r = shape.rows;
    return [
      for (var row = 0; row < r; row++) BingoLine('Fila', row + 1, [for (var col = 0; col < c; col++) row * c + col]),
      for (var col = 0; col < c; col++) BingoLine('Columna', col + 1, [for (var row = 0; row < r; row++) row * c + col]),
      if (c == r) ...[
        BingoLine('Diagonal', 1, [for (var i = 0; i < c; i++) i * c + i]),
        BingoLine('Diagonal', 2, [for (var i = 0; i < c; i++) i * c + (c - 1 - i)]),
      ],
    ];
  }

  /// Líneas completas: todas sus casillas con palabra están marcadas (las
  /// vacías cuentan como libres) y tienen al menos una palabra.
  List<BingoLine> get completedLines => [
        for (final line in _allLines)
          if (line.cells.any((i) => at(i) != null) &&
              line.cells.every((i) => at(i) == null || marked.contains(at(i)!.id)))
            line,
      ];

  /// Todas las palabras del cartón marcadas.
  bool get fullCard => words.isNotEmpty && words.every((w) => marked.contains(w.id));

  Set<int> get winningCells => {for (final l in completedLines) ...l.cells};

  /// Con palabras cantadas, la partida se califica.
  bool get graded => called.isNotEmpty;

  GameResult result() {
    final lines = completedLines.length;
    final headline = fullCard ? '¡BINGO!' : (lines > 0 ? '¡Línea!' : null);
    if (!graded) {
      return GameResult(
        mode: GameMode.cardBingo,
        score: marked.length * 10 + lines * 50 + (fullCard ? 200 : 0),
        stars: fullCard ? 3 : (lines > 0 ? 2 : 1),
        correct: marked.length,
        total: words.length,
        bestStreak: 0,
        duration: _clock.elapsed,
        headline: headline ?? 'Partida libre',
        graded: false,
      );
    }
    final right = marked.where(called.contains).toSet();
    final wrong = wrongMarks;
    final missing = missingMarks;
    final total = called.length + wrong.length;
    final accuracy = total == 0 ? 0.0 : right.length / total;
    return GameResult(
      mode: GameMode.cardBingo,
      score: max(0, right.length * 100 + lines * 50 - wrong.length * 25),
      stars: wrong.isEmpty && missing.isEmpty ? 3 : starsForAccuracy(accuracy),
      correct: right.length,
      total: total,
      bestStreak: 0,
      missed: [for (final w in words) if (wrong.contains(w.id) || missing.contains(w.id)) w],
      rightIds: right,
      duration: _clock.elapsed,
      headline: headline,
    );
  }
}
