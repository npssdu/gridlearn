import 'game_result.dart';

/// Decide qué palabras quedan aprendidas a lo largo de una evaluación.
///
/// * Una partida **perfecta** (sin errores) deja aprendidas las palabras que se
///   acertaron en ella.
/// * Si hubo errores, no se aprende ninguna todavía: las acertadas quedan a la
///   espera. Si luego se **repasan las falladas** y el repaso sale perfecto, se
///   aprenden las del repaso y también las que esperaban.
/// * Empezar una partida nueva (que no sea un repaso) descarta lo que esperaba.
class MasteryTracker {
  final Set<String> _pending = {};

  /// Llamar al empezar cada partida. [review]: repaso de las falladas.
  void startRound({required bool review}) {
    if (!review) _pending.clear();
  }

  /// Llamar al terminar la partida. Devuelve los ids aprendidos (vacío si la
  /// partida no fue perfecta).
  Set<String> finishRound(GameResult result) {
    if (result.perfect) {
      final learned = {..._pending, ...result.rightIds};
      _pending.clear();
      return learned;
    }
    final missed = result.missed.map((w) => w.id).toSet();
    _pending.addAll(result.rightIds.where((id) => !missed.contains(id)));
    return {};
  }
}
