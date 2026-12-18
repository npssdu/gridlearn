/// Cómo se tapa una fila de la grilla para practicarla: se difumina (blur) u
/// oculta la palabra en inglés (con su fonética) o la traducción al español.
enum RowCover {
  none('Mostrar todo'),
  blurEnglish('Difuminar inglés'),
  hideEnglish('Ocultar inglés'),
  blurSpanish('Difuminar español'),
  hideSpanish('Ocultar español');

  const RowCover(this.label);

  /// Texto para el menú de la fila.
  final String label;

  /// Tapa la palabra en inglés y su fonética.
  bool get english => this == blurEnglish || this == hideEnglish;

  /// Tapa la traducción al español.
  bool get spanish => this == blurSpanish || this == hideSpanish;

  /// Difumina (true) en lugar de ocultar.
  bool get blur => this == blurEnglish || this == blurSpanish;

  /// Texto corto para el botón de la fila ("EN", "ES").
  String? get short => english ? 'EN' : (spanish ? 'ES' : null);
}
