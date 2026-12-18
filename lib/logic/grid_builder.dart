import '../models/word.dart';

/// Tamaño predeterminado de la grilla: 5 columnas x 6 filas.
const gridColumns = 5;
const gridRows = 6;
const gridSize = gridColumns * gridRows;

/// Dimensiones de la grilla (columnas x filas) que elige el usuario.
class GridShape {
  const GridShape(this.columns, this.rows)
      : assert(columns >= minColumns && columns <= maxColumns),
        assert(rows >= minRows && rows <= maxRows);

  /// 5 columnas x 6 filas (30 casillas).
  static const standard = GridShape(gridColumns, gridRows);

  static const minColumns = 3;
  static const maxColumns = 6;
  static const minRows = 3;
  static const maxRows = 8;

  /// Tamaños rápidos que se ofrecen al usuario.
  static const presets = [
    GridShape(3, 3),
    GridShape(4, 4),
    GridShape(4, 5),
    GridShape(5, 5),
    standard,
    GridShape(6, 6),
  ];

  final int columns;
  final int rows;

  /// Casillas de la grilla.
  int get size => columns * rows;

  bool get isStandard => this == standard;

  /// "5 x 6".
  String get label => '$columns x $rows';

  /// Lee "5x6"; null si no es válido.
  static GridShape? tryParse(String? text) {
    final m = RegExp(r'^(\d+)x(\d+)$').firstMatch(text ?? '');
    if (m == null) return null;
    final c = int.parse(m[1]!);
    final r = int.parse(m[2]!);
    if (c < minColumns || c > maxColumns || r < minRows || r > maxRows) return null;
    return GridShape(c, r);
  }

  String encode() => '${columns}x$rows';

  @override
  bool operator ==(Object other) => other is GridShape && other.columns == columns && other.rows == rows;

  @override
  int get hashCode => Object.hash(columns, rows);

  @override
  String toString() => 'GridShape($label)';
}

/// Una casilla del bingo. Las casillas vacías esperan una palabra nueva.
class GridSlot {
  const GridSlot({
    required this.slotId,
    required this.index,
    this.row = 0,
    this.english = '',
    this.spanish = '',
    this.phonetic = '',
    this.source = '',
    this.isPlaceholder = false,
  });

  final String slotId;

  /// Posición de la casilla en la grilla (0 a casillas - 1).
  final int index;

  /// Fila de la grilla a la que pertenece (empieza en 0).
  final int row;
  final String english;
  final String spanish;
  final String phonetic;

  /// Origen de la palabra (`plan|clave`), para buscar su icono.
  final String source;
  final bool isPlaceholder;
}

/// Coloca cada palabra en una sola casilla, siguiendo el orden en que se
/// agregaron: la primera palabra ocupa la primera casilla y cada palabra nueva
/// va a la siguiente casilla libre. Las casillas sobrantes quedan vacías.
///
/// [words] va en orden de llegada. Si hay más palabras que casillas, las que no
/// caben quedan fuera de la grilla pero siguen en el listado.
List<GridSlot> buildGrid(List<Word> words, [GridShape shape = GridShape.standard]) {
  return List.generate(shape.size, (i) {
    final row = i ~/ shape.columns;
    if (i >= words.length) {
      return GridSlot(slotId: 'empty-$i', index: i, row: row, isPlaceholder: true);
    }
    final word = words[i];
    return GridSlot(
      slotId: word.id,
      index: i,
      row: row,
      english: word.english,
      spanish: word.spanish,
      phonetic: word.phonetic,
      source: word.source,
    );
  });
}
