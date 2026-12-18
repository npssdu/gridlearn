import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../images/word_images.dart';
import '../layout/breakpoints.dart';
import '../logic/grid_builder.dart';
import '../logic/row_cover.dart';
import '../services/grid_exporter.dart';
import '../state/vocab_controller.dart';
import '../theme/app_theme.dart';
import '../theme/row_colors.dart';

/// Grilla del bingo (5 columnas x 6 filas por defecto; ver `VocabController.shape`).
/// El alto de las casillas y el tamaño del texto dependen del [ScreenSize].
///
/// A la izquierda de cada fila hay un botón para **practicarla**: difuminar u
/// ocultar el inglés o el español de esa fila. Los botones no salen al imprimir;
/// las palabras tapadas sí (sirve como hoja de práctica).
///
/// Si se pasa [captureKey], la grilla queda dentro de un `RepaintBoundary`
/// para poder exportarla tal cual se ve (impresión / PDF).
///
/// Con [images], cada casilla muestra en el centro la imagen propia de la
/// palabra o su icono (según el modo elegido); las casillas crecen un poco para
/// que quepa. Mantener pulsada una casilla llama a [onLongPressSlot].
class BingoGrid extends StatelessWidget {
  const BingoGrid({
    super.key,
    required this.controller,
    required this.size,
    this.captureKey,
    this.images,
    this.onLongPressSlot,
  });

  final VocabController controller;
  final ScreenSize size;
  final GlobalKey? captureKey;
  final WordImages? images;
  final ValueChanged<GridSlot>? onLongPressSlot;

  /// Alto extra de las casillas cuando se ven imágenes.
  static double imageExtra(ScreenSize size) => size.isCompact ? 34 : 44;

  @override
  Widget build(BuildContext context) {
    final images = this.images;
    if (images == null) return _build(context);
    return ListenableBuilder(listenable: images, builder: (context, _) => _build(context));
  }

  Widget _build(BuildContext context) {
    final grid = controller.grid;
    final shape = controller.shape;
    final title = controller.title.trim();
    final images = this.images;
    final showImages = images?.visible ?? false;
    final cellHeight = size.cellHeight + (showImages ? imageExtra(size) : 0);
    final gap = size.gridGap;

    Widget cell(GridSlot slot) => _BingoCell(
          slot: slot,
          size: size,
          cover: controller.rowCover(slot.row),
          image: slot.isPlaceholder ? null : images?.imageFor(slot.english, source: slot.source),
          onLongPress: slot.isPlaceholder || onLongPressSlot == null ? null : () => onLongPressSlot!(slot),
        );

    final rows = <Widget>[
      for (var r = 0; r < shape.rows; r++) ...[
        if (r > 0) SizedBox(height: gap),
        SizedBox(
          height: cellHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Fuera del papel: se esconde al imprimir o exportar.
              ValueListenableBuilder<bool>(
                valueListenable: GridExporter.capturing,
                builder: (context, capturing, _) => capturing
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: EdgeInsets.only(right: gap),
                        child: _RowCoverButton(
                          row: r,
                          cover: controller.rowCover(r),
                          compact: size.isCompact,
                          enabled: grid.skip(r * shape.columns).take(shape.columns).any((s) => !s.isPlaceholder),
                          onSelected: (cover) => controller.setRowCover(r, cover),
                        ),
                      ),
              ),
              for (var c = 0; c < shape.columns; c++) ...[
                if (c > 0) SizedBox(width: gap),
                Expanded(child: cell(grid[r * shape.columns + c])),
              ],
            ],
          ),
        ),
      ],
    ];

    return RepaintBoundary(
      key: captureKey,
      // Fondo blanco propio para que la captura no salga con huecos transparentes.
      child: ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: EdgeInsets.all(gap),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // El título (opcional) forma parte de lo que se exporta.
              if (title.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(bottom: gap + 4),
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: AppTheme.heading(20 * size.cellTextScale),
                  ),
                ),
              ...rows,
            ],
          ),
        ),
      ),
    );
  }
}

/// Botón de cada fila: elegir si se difumina u oculta el inglés o el español.
class _RowCoverButton extends StatelessWidget {
  const _RowCoverButton({
    required this.row,
    required this.cover,
    required this.compact,
    required this.enabled,
    required this.onSelected,
  });

  final int row;
  final RowCover cover;
  final bool compact;
  final bool enabled;
  final ValueChanged<RowCover> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = rowPalette[row % rowPalette.length];
    final active = cover != RowCover.none;
    final IconData icon = !active
        ? Icons.visibility_outlined
        : cover.blur
            ? Icons.blur_on_rounded
            : Icons.visibility_off_outlined;
    return PopupMenuButton<RowCover>(
      enabled: enabled,
      tooltip: 'Practicar la fila ${row + 1}: ocultar inglés o español',
      initialValue: cover,
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final option in RowCover.values)
          CheckedPopupMenuItem(value: option, checked: option == cover, child: Text(option.label)),
      ],
      child: Container(
        width: compact ? 26 : 34,
        decoration: BoxDecoration(
          color: active ? colors.marked : colors.tint,
          borderRadius: BorderRadius.circular(AppRadii.tile - 4),
          border: Border.all(color: enabled ? colors.border : colors.border.withValues(alpha: 0.4)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: compact ? 16 : 20,
              color: enabled ? AppColors.navy : AppColors.slate300,
            ),
            if (cover.short != null) ...[
              const SizedBox(height: 2),
              Text(
                cover.short!,
                style: TextStyle(fontSize: compact ? 9 : 11, fontWeight: FontWeight.w900, color: AppColors.navy),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BingoCell extends StatelessWidget {
  const _BingoCell({
    required this.slot,
    required this.size,
    this.image,
    this.onLongPress,
    this.cover = RowCover.none,
  });

  /// Si la fila está tapada para practicar.
  final RowCover cover;
  final GridSlot slot;
  final ScreenSize size;
  final CellImage? image;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final scale = size.cellTextScale;
    final colors = rowPalette[slot.row % rowPalette.length];
    final Color background;
    final Color border;
    final double borderWidth;
    if (slot.isPlaceholder) {
      // Celda vacía: solo el contorno, como las celdas vacías del logo.
      background = Colors.transparent;
      border = colors.border.withValues(alpha: 0.75);
      borderWidth = 2;
    } else {
      background = colors.tint;
      border = colors.border;
      borderWidth = 1.5;
    }
    final radius = BorderRadius.circular(AppRadii.tile);

    // Las casillas no se marcan aquí: para jugar y marcar está el juego "Bingo"
    // de la evaluación. Mantener pulsada una casilla abre su imagen.
    return Semantics(
      label: '${cover.english ? 'inglés oculto' : slot.english}, ${cover.spanish ? 'español oculto' : slot.spanish}',
      child: Material(
        color: background,
        borderRadius: radius,
        child: InkWell(
          onLongPress: onLongPress,
          borderRadius: radius,
          hoverColor: colors.marked.withValues(alpha: 0.35),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: border, width: borderWidth),
            ),
            padding: EdgeInsets.all(size.isCompact ? 4 : 8),
            child: slot.isPlaceholder
                ? _EmptyCell(number: slot.index + 1, color: colors.strong, scale: scale)
                : _content(scale),
          ),
        ),
      ),
    );
  }

  Widget _content(double scale) {
    final english = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _FitLines(
          text: slot.english.toUpperCase(),
          style: TextStyle(
            fontSize: 11 * scale,
            fontWeight: FontWeight.w800,
            height: 1.15,
            color: AppColors.slate900,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          slot.phonetic.isEmpty ? '-' : slot.phonetic,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10 * scale,
            fontStyle: FontStyle.italic,
            color: AppColors.navySoft,
          ),
        ),
      ],
    );
    final spanish = _FitLines(
      text: slot.spanish,
      style: TextStyle(
        fontSize: 10 * scale,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: AppColors.slate700,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cover.english ? _Covered(blur: cover.blur, scale: scale, label: 'EN', child: english) : english,
        if (image == null)
          const Spacer()
        else
          Expanded(child: _CellPicture(image: image!)),
        cover.spanish ? _Covered(blur: cover.blur, scale: scale, label: 'ES', child: spanish) : spanish,
      ],
    );
  }
}

/// Texto tapado para practicar: difuminado (se intuye la forma, no se lee) u
/// oculto (una franja con puntos en su lugar).
class _Covered extends StatelessWidget {
  const _Covered({required this.blur, required this.scale, required this.label, required this.child});

  final bool blur;
  final double scale;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (blur) {
      return ExcludeSemantics(
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 4 * scale, sigmaY: 4 * scale),
          child: child,
        ),
      );
    }
    // Ocupa el mismo lugar que el texto, para que la casilla no cambie de forma.
    return ExcludeSemantics(
      child: Stack(
        children: [
          Opacity(opacity: 0, child: child),
          Positioned.fill(
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '• • •',
                  style: TextStyle(fontSize: 11 * scale, fontWeight: FontWeight.w900, color: AppColors.navySoft),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Imagen o icono en el centro de la casilla. Los iconos de categoría (aproximados)
/// se ven más pequeños y suaves que los de la palabra misma.
class _CellPicture extends StatelessWidget {
  const _CellPicture({required this.image});

  final CellImage image;

  @override
  Widget build(BuildContext context) {
    final bytes = image.bytes;
    final Widget child;
    if (bytes != null) {
      child = ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true, semanticLabel: 'Imagen propia'),
      );
    } else {
      child = FractionallySizedBox(
        heightFactor: image.specific ? 1 : 0.72,
        child: Opacity(
          opacity: image.specific ? 1 : 0.55,
          child: FittedBox(
            fit: BoxFit.contain,
            child: Text(image.emoji!, style: const TextStyle(fontSize: 48, height: 1.1)),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Center(child: child),
    );
  }
}

/// Casilla libre: muestra solo su número, para ver dónde irá la próxima palabra.
class _EmptyCell extends StatelessWidget {
  const _EmptyCell({required this.number, required this.color, required this.scale});

  final int number;
  final Color color;
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: Text(
        '$number',
        style: TextStyle(
          fontSize: 11 * scale,
          fontWeight: FontWeight.w700,
          color: color.withValues(alpha: 0.45),
        ),
      ),
    );
  }
}

/// Muestra hasta dos líneas, una por palabra, reduciendo la letra cuando una
/// palabra no cabe en el ancho de la casilla (evita cortes en pantallas chicas).
class _FitLines extends StatelessWidget {
  const _FitLines({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final lines = words.length <= 2
        ? words
        : [words.first, words.skip(1).join(' ')];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in lines)
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(line, maxLines: 1, style: style),
            ),
          ),
      ],
    );
  }
}
