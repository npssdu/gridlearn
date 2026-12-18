import 'package:flutter/material.dart';

import '../logic/grid_builder.dart';
import '../state/vocab_controller.dart';
import '../theme/app_theme.dart';

/// Botón "5 x 6" sobre la grilla: abre el selector de dimensiones.
class GridSizeButton extends StatelessWidget {
  const GridSizeButton({super.key, required this.controller, this.compact = false});

  final VocabController controller;
  final bool compact;

  Future<void> _open(BuildContext context) async {
    final picked = await showGridSizeDialog(context, current: controller.shape, wordCount: controller.words.length);
    if (picked != null) controller.setShape(picked);
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Tamaño de la grilla',
      child: OutlinedButton.icon(
        onPressed: () => _open(context),
        icon: const Icon(Icons.grid_on_rounded, size: 18),
        label: Text(controller.shape.label),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.slate700,
          side: const BorderSide(color: AppColors.slate300),
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.control)),
        ),
      ),
    );
  }
}

/// Elige columnas x filas. Devuelve null si se cancela.
Future<GridShape?> showGridSizeDialog(BuildContext context, {required GridShape current, int wordCount = 0}) {
  return showDialog<GridShape>(
    context: context,
    builder: (_) => _GridSizeDialog(current: current, wordCount: wordCount),
  );
}

class _GridSizeDialog extends StatefulWidget {
  const _GridSizeDialog({required this.current, required this.wordCount});

  final GridShape current;
  final int wordCount;

  @override
  State<_GridSizeDialog> createState() => _GridSizeDialogState();
}

class _GridSizeDialogState extends State<_GridSizeDialog> {
  late int _columns = widget.current.columns;
  late int _rows = widget.current.rows;

  GridShape get _shape => GridShape(_columns, _rows);

  void _pick(GridShape shape) => setState(() {
        _columns = shape.columns;
        _rows = shape.rows;
      });

  @override
  Widget build(BuildContext context) {
    final shape = _shape;
    final left = widget.wordCount - shape.size;
    return AlertDialog(
      title: const Text('Tamaño de la grilla'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Columnas x filas', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in GridShape.presets)
                  ChoiceChip(
                    label: Text(preset.isStandard ? '${preset.label} (predeterminada)' : preset.label),
                    selected: preset == shape,
                    onSelected: (_) => _pick(preset),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('O a tu medida', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _NumberField(
                    label: 'Columnas',
                    value: _columns,
                    min: GridShape.minColumns,
                    max: GridShape.maxColumns,
                    onChanged: (v) => setState(() => _columns = v),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10),
                  child: Text('x', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                Expanded(
                  child: _NumberField(
                    label: 'Filas',
                    value: _rows,
                    min: GridShape.minRows,
                    max: GridShape.maxRows,
                    onChanged: (v) => setState(() => _rows = v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${shape.size} casillas',
              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.slate600),
            ),
            if (left > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  left == 1
                      ? '1 palabra no cabrá en la grilla: seguirá en el listado.'
                      : '$left palabras no cabrán en la grilla: seguirán en el listado.',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.danger),
                ),
              ),
          ],
        ),
      ),
      actions: [
        if (!shape.isStandard)
          TextButton(
            onPressed: () => _pick(GridShape.standard),
            child: const Text('Volver a 5 x 6'),
          ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.of(context).pop(shape), child: const Text('Aplicar')),
      ],
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      initialValue: value,
      key: ValueKey('$label-$value'),
      decoration: InputDecoration(labelText: label),
      items: [for (var n = min; n <= max; n++) DropdownMenuItem(value: n, child: Text('$n'))],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}
