import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

import '../plans/learning_progress.dart' show splitPlanWordId;
import '../plans/plan_catalog.dart';

/// Qué imágenes se ven en las casillas de la grilla.
enum GridImageMode {
  /// Solo texto, como antes.
  off,

  /// Imágenes propias del usuario e iconos de la palabra misma (house 🏠).
  wordOnly,

  /// Además, iconos de la categoría de la palabra (comunicación 💬…).
  all,
}

/// Icono de una palabra del catálogo.
@immutable
class WordIcon {
  const WordIcon(this.emoji, {required this.specific});

  final String emoji;

  /// true: representa la palabra misma; false: su campo de significado.
  final bool specific;
}

/// Lo que se dibuja en el centro de una casilla: una imagen propia o un icono.
@immutable
class CellImage {
  const CellImage.user(Uint8List this.bytes)
      : emoji = null,
        specific = true;
  CellImage.icon(WordIcon icon)
      : bytes = null,
        emoji = icon.emoji,
        specific = icon.specific;

  final Uint8List? bytes;
  final String? emoji;
  final bool specific;
}

class WordImageException implements Exception {
  const WordImageException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Imágenes de las palabras de la grilla (opcionales):
///
/// * **iconos del catálogo**: cada palabra de los planes trae un emoji
///   (`assets/plans/catalog.json`). Las palabras escritas a mano también lo
///   usan si coinciden con una del catálogo;
/// * **imágenes propias**: el usuario puede poner una imagen de su dispositivo a
///   cualquier palabra. Se reduce (máx. [maxSide] px) y se guarda **solo en este
///   dispositivo**, por usuario, asociada a la palabra en inglés. Tiene
///   prioridad sobre el icono.
///
/// [mode] decide qué se ve y se recuerda entre sesiones.
class WordImages extends ChangeNotifier {
  WordImages(this._prefs, {required String scope, Future<PlanCatalog>? catalog})
      : _imagesKey = 'gridlearn.wordImages.v1.$scope',
        _modeKey = 'gridlearn.gridImageMode.v1.$scope',
        _catalog = catalog {
    _mode = GridImageMode.values.asNameMap()[_prefs.getString(_modeKey)] ?? GridImageMode.all;
    _readUserImages();
  }

  /// Lado mayor de las imágenes propias, en píxeles.
  static const maxSide = 192;

  /// Máximo de imágenes propias (el almacenamiento local del navegador es limitado).
  static const maxUserImages = 150;

  final SharedPreferences _prefs;
  final String _imagesKey;
  final String _modeKey;
  final Future<PlanCatalog>? _catalog;

  late GridImageMode _mode;
  Map<String, String> _userImages = {}; // palabra -> base64
  final Map<String, Uint8List> _decoded = {};
  Map<String, WordIcon> _byKey = {};
  Map<String, WordIcon> _byEnglish = {};
  bool _iconsLoaded = false;

  GridImageMode get mode => _mode;
  bool get visible => _mode != GridImageMode.off;
  bool get iconsLoaded => _iconsLoaded;
  int get userImageCount => _userImages.length;

  static String _id(String english) => english.trim().toLowerCase();

  void setMode(GridImageMode mode) {
    if (mode == _mode) return;
    _mode = mode;
    _prefs.setString(_modeKey, mode.name);
    notifyListeners();
  }

  /// Carga (una vez) los iconos del catálogo.
  Future<void> loadIcons() async {
    if (_iconsLoaded) return;
    try {
      useCatalog(await (_catalog ?? PlanCatalog.load()));
    } catch (_) {
      // Sin catálogo no hay iconos; las imágenes propias siguen funcionando.
    }
  }

  /// Indexa los iconos de [catalog] (por clave y por palabra en inglés).
  @visibleForTesting
  void useCatalog(PlanCatalog catalog) {
    final byKey = <String, WordIcon>{};
    final byEnglish = <String, WordIcon>{};
    for (final plan in catalog.plans) {
      for (final w in plan.words) {
        if (w.icon.isEmpty) continue;
        final icon = WordIcon(w.icon, specific: w.iconSpecific);
        byKey[w.key] = icon;
        final id = _id(w.english);
        // Si hay varias entradas iguales (bank "dinero" / "río"), gana un icono específico.
        if (!byEnglish.containsKey(id) || (icon.specific && !byEnglish[id]!.specific)) {
          byEnglish[id] = icon;
        }
      }
    }
    _byKey = byKey;
    _byEnglish = byEnglish;
    _iconsLoaded = true;
    notifyListeners();
  }

  /// Icono del catálogo para una palabra ([source]: `plan|clave` si vino de un plan).
  WordIcon? iconFor(String english, {String source = ''}) {
    if (source.contains('|')) {
      final byKey = _byKey[splitPlanWordId(source).key];
      if (byKey != null) return byKey;
    }
    return _byEnglish[_id(english)];
  }

  bool hasUserImage(String english) => _userImages.containsKey(_id(english));

  Uint8List? userImage(String english) {
    final id = _id(english);
    final b64 = _userImages[id];
    if (b64 == null) return null;
    return _decoded[id] ??= base64Decode(b64);
  }

  /// Lo que se ve en la casilla según [mode], o null si nada.
  CellImage? imageFor(String english, {String source = ''}) {
    if (_mode == GridImageMode.off || english.trim().isEmpty) return null;
    final own = userImage(english);
    if (own != null) return CellImage.user(own);
    final icon = iconFor(english, source: source);
    if (icon == null || (!icon.specific && _mode != GridImageMode.all)) return null;
    return CellImage.icon(icon);
  }

  /// Guarda [raw] (PNG, JPEG, GIF, WebP o BMP) como imagen propia de [english].
  /// Lanza [WordImageException] con un mensaje para el usuario si no se puede.
  Future<void> setUserImage(String english, Uint8List raw) async {
    final id = _id(english);
    if (!_userImages.containsKey(id) && _userImages.length >= maxUserImages) {
      throw const WordImageException(
        'Llegaste al máximo de $maxUserImages imágenes propias. Quita alguna para agregar otra.',
      );
    }
    final encoded = shrinkImage(raw);
    final next = {..._userImages, id: base64Encode(encoded)};
    if (!await _write(next)) {
      throw const WordImageException('No hay espacio para guardar la imagen en este dispositivo.');
    }
    _userImages = next;
    _decoded[id] = encoded;
    notifyListeners();
  }

  Future<void> removeUserImage(String english) async {
    final id = _id(english);
    if (!_userImages.containsKey(id)) return;
    final next = {..._userImages}..remove(id);
    await _write(next);
    _userImages = next;
    _decoded.remove(id);
    notifyListeners();
  }

  /// Reduce la imagen a [maxSide] px como mucho: JPEG si es opaca, PNG si tiene
  /// transparencia.
  static Uint8List shrinkImage(Uint8List raw) {
    img.Image? decoded;
    try {
      decoded = img.decodeImage(raw);
    } catch (_) {
      decoded = null; // archivo dañado o que no es una imagen
    }
    if (decoded == null) {
      throw const WordImageException('No se pudo leer la imagen. Prueba con un archivo PNG o JPG.');
    }
    var image = decoded;
    if (image.width > maxSide || image.height > maxSide) {
      image = image.width >= image.height
          ? img.copyResize(image, width: maxSide, interpolation: img.Interpolation.average)
          : img.copyResize(image, height: maxSide, interpolation: img.Interpolation.average);
    }
    return image.hasAlpha ? img.encodePng(image, level: 6) : img.encodeJpg(image, quality: 82);
  }

  void _readUserImages() {
    final raw = _prefs.getString(_imagesKey);
    if (raw == null) return;
    try {
      _userImages = (jsonDecode(raw) as Map<String, dynamic>).cast<String, String>();
    } catch (_) {
      _userImages = {};
    }
  }

  Future<bool> _write(Map<String, String> images) async {
    try {
      return await _prefs.setString(_imagesKey, jsonEncode(images));
    } catch (_) {
      return false;
    }
  }
}
