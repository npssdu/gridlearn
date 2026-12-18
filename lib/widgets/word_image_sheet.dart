import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../images/word_images.dart';
import '../models/word.dart';
import '../theme/app_theme.dart';
import 'dialogs.dart';

/// Abre el selector de archivos del dispositivo y devuelve la imagen elegida.
typedef ImagePickerFn = Future<Uint8List?> Function();

Future<Uint8List?> pickImageFromDevice() async {
  final file = await FilePicker.pickFile(type: FileType.image, dialogTitle: 'Elige una imagen');
  return file?.readAsBytes();
}

/// Hoja para poner, cambiar o quitar la imagen propia de [word]. La imagen se
/// guarda solo en este dispositivo y se ve en el centro de su casilla.
Future<void> showWordImageSheet(
  BuildContext context, {
  required Word word,
  required WordImages images,
  ImagePickerFn pickImage = pickImageFromDevice,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => _WordImageSheet(word: word, images: images, pickImage: pickImage),
  );
}

class _WordImageSheet extends StatefulWidget {
  const _WordImageSheet({required this.word, required this.images, required this.pickImage});

  final Word word;
  final WordImages images;
  final ImagePickerFn pickImage;

  @override
  State<_WordImageSheet> createState() => _WordImageSheetState();
}

class _WordImageSheetState extends State<_WordImageSheet> {
  bool _busy = false;

  Future<void> _pick() async {
    setState(() => _busy = true);
    try {
      final bytes = await widget.pickImage();
      if (bytes == null) return; // canceló
      await widget.images.setUserImage(widget.word.english, bytes);
      if (mounted) showMessage(context, 'Imagen guardada para "${widget.word.english}".');
    } on WordImageException catch (e) {
      if (mounted) showMessage(context, e.message);
    } catch (_) {
      if (mounted) showMessage(context, 'No se pudo abrir la imagen. Inténtalo con otro archivo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    await widget.images.removeUserImage(widget.word.english);
    if (mounted) showMessage(context, 'Se quitó tu imagen de "${widget.word.english}".');
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    final word = widget.word;
    return ListenableBuilder(
      listenable: images,
      builder: (context, _) {
        final own = images.userImage(word.english);
        final icon = images.iconFor(word.english, source: word.source);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Imagen de "${word.english}"', style: AppTheme.heading(20)),
                const SizedBox(height: 4),
                const Text(
                  'Se ve en el centro de su casilla. Tu imagen se guarda solo en este dispositivo '
                  'y vale para esta palabra en todos tus bingos.',
                  style: TextStyle(color: AppColors.slate600, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Container(
                    width: 120,
                    height: 120,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.slate50,
                      borderRadius: BorderRadius.circular(AppRadii.tile),
                      border: Border.all(color: AppColors.slate200),
                    ),
                    child: own != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadii.tile),
                            child: Image.memory(own, fit: BoxFit.contain, semanticLabel: 'Tu imagen'),
                          )
                        : icon != null
                            ? Text(icon.emoji, style: const TextStyle(fontSize: 64))
                            : const Icon(Icons.image_not_supported_outlined, size: 40, color: AppColors.slate400),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  own != null
                      ? 'Tu imagen'
                      : icon == null
                          ? 'Esta palabra no tiene icono: puedes poner una imagen tuya.'
                          : icon.specific
                              ? 'Icono de la palabra'
                              : 'Icono de su categoría (aproximado)',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: AppColors.slate500, fontWeight: FontWeight.w700),
                ),
                if (!images.visible) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () => images.setMode(GridImageMode.wordOnly),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('Las imágenes están ocultas: mostrarlas en la grilla'),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _pick,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.add_photo_alternate_outlined, size: 18),
                  label: Text(own == null ? 'Elegir imagen del dispositivo' : 'Cambiar imagen'),
                  style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
                ),
                if (own != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _remove,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(icon == null ? 'Quitar mi imagen' : 'Quitar mi imagen (volver al icono)'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Menú "Imágenes" sobre la grilla: ocultarlas o elegir cuáles se ven.
class GridImagesMenu extends StatelessWidget {
  const GridImagesMenu({super.key, required this.images, this.compact = false});

  final WordImages images;
  final bool compact;

  static const _labels = {
    GridImageMode.all: 'Mostrar todos los iconos',
    GridImageMode.wordOnly: 'Solo iconos de la palabra y mis imágenes',
    GridImageMode.off: 'Sin imágenes (solo texto)',
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: images,
      builder: (context, _) => PopupMenuButton<GridImageMode>(
        tooltip: 'Imágenes en la grilla',
        initialValue: images.mode,
        onSelected: images.setMode,
        itemBuilder: (context) => [
          for (final mode in [GridImageMode.all, GridImageMode.wordOnly, GridImageMode.off])
            CheckedPopupMenuItem(value: mode, checked: images.mode == mode, child: Text(_labels[mode]!)),
        ],
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(color: AppColors.slate300),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                images.visible ? Icons.image_outlined : Icons.hide_image_outlined,
                size: 18,
                color: AppColors.slate700,
              ),
              if (!compact) ...[
                const SizedBox(width: 6),
                const Text('Imágenes', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.slate700)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
