import 'package:flutter/material.dart';

import '../images/word_images.dart';
import '../layout/breakpoints.dart';
import '../logic/grid_builder.dart';
import '../models/word.dart';
import '../plans/learning_progress.dart';
import '../services/auth/auth_service.dart';
import '../services/vocabulary_repository.dart';
import '../state/vocab_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/account_menu.dart';
import '../widgets/app_background.dart';
import '../widgets/app_navigation.dart';
import '../widgets/bingo_grid.dart';
import '../widgets/brand_logo.dart';
import '../widgets/dialogs.dart';
import '../widgets/export_menu.dart';
import '../widgets/grid_size_picker.dart';
import '../widgets/game/game_dialog.dart';
import '../widgets/section_card.dart';
import '../widgets/vocabulary_bar.dart';
import '../widgets/word_image_sheet.dart';
import '../widgets/word_form.dart';
import '../widgets/word_list.dart';
import 'plans_screens.dart';
import 'saved_vocabularies_screen.dart';

/// Pantalla principal, organizada en secciones que se eligen desde la
/// navegación (las mismas en todos los tamaños):
///
/// * **Grilla**: el título del vocabulario y el cartón de bingo.
/// * **Palabras**: agregar, editar y borrar palabras.
/// * **Evaluar**: abre los juegos de evaluación (no es una pestaña).
/// * **Planes**: estrategias de vocabulario ya preparadas y el progreso.
/// * **Guardados**: los bingos guardados y, aparte, las palabras aprendidas.
///
/// En móvil y tablet la navegación es una **barra flotante inferior**; en web
/// y escritorio, un **riel lateral**. En web la sección Grilla muestra además
/// el formulario y el listado al lado, para trabajar sin cambiar de sección.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.progress,
    required this.auth,
    required this.user,
    this.images,
  });

  final VocabController controller;

  /// Iconos e imágenes propias en las casillas (opcional).
  final WordImages? images;

  /// Palabras aprendidas en los planes de aprendizaje.
  final LearningProgress progress;
  final AuthService auth;
  final AppUser user;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  AppDestination _tab = AppDestination.grid;
  final _gridScroll = ScrollController();
  final _wordsScroll = ScrollController();

  /// Identifica la grilla para capturarla al imprimir o exportar a PDF.
  final _gridKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // El estado de las palabras de los planes (en uso / aprendidas) se usa al
    // evaluar y al quitar palabras, no solo en Planes.
    widget.progress.load();
    widget.images?.loadIcons();
  }

  /// Poner o quitar la imagen propia de una palabra.
  void _editImage(Word word) {
    final images = widget.images;
    if (images == null) return;
    showWordImageSheet(context, word: word, images: images);
  }

  void _editSlotImage(GridSlot slot) {
    for (final w in widget.controller.words) {
      if (w.id == slot.slotId) return _editImage(w);
    }
  }

  @override
  void dispose() {
    _gridScroll.dispose();
    _wordsScroll.dispose();
    super.dispose();
  }

  void _select(AppDestination destination, ScreenSize size) {
    if (destination == AppDestination.quiz) {
      _openQuiz(size);
      return;
    }
    if (destination == _tab) {
      _scrollToTop();
      return;
    }
    setState(() => _tab = destination);
  }

  void _goTo(AppDestination destination) => setState(() => _tab = destination);

  void _scrollToTop() {
    for (final c in [_gridScroll, _wordsScroll]) {
      if (c.hasClients) c.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    }
  }

  void _startEditing(Word word) {
    widget.controller.startEditing(word);
    // El formulario está arriba de la sección.
    _scrollToTop();
  }

  void _openQuiz(ScreenSize size) {
    showQuiz(context, widget.controller.words, size, onLearned: _onLearned, shape: widget.controller.shape);
  }

  /// Evaluación perfecta: las palabras que vienen de un plan pasan a aprendidas.
  int _onLearned(List<Word> words) {
    final ids = {for (final w in words) if (w.fromPlan) w.source};
    if (ids.isEmpty) return 0;
    widget.progress.markLearned(ids).catchError((Object e) {
      if (mounted) showMessage(context, e is RepositoryException ? e.message : 'No se pudo guardar tu progreso.');
    });
    return ids.length;
  }

  /// Las palabras de un plan que se quitan de la grilla sin aprenderlas vuelven
  /// a quedar libres en su lección.
  void _release(Iterable<Word> removed) {
    final ids = {for (final w in removed) if (w.fromPlan) w.source};
    if (ids.isEmpty) return;
    widget.progress.release(ids).catchError((Object e) {
      if (mounted) showMessage(context, e is RepositoryException ? e.message : 'No se pudo guardar tu progreso.');
    });
  }

  void _removeWord(Word word) {
    widget.controller.removeWord(word.id);
    _release([word]);
  }

  Future<void> _clearGrid() async {
    final count = widget.controller.words.length;
    if (count == 0) return;
    final ok = await confirmDialog(
      context,
      title: 'Limpiar la grilla',
      message: '¿Quitar ${count == 1 ? 'la palabra' : 'las $count palabras'} de la grilla? '
          'Las de los planes que aún no aprendiste vuelven a quedar libres en sus lecciones. '
          'Tus bingos guardados no cambian.',
      confirmLabel: 'Limpiar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    _release(widget.controller.clearWords());
    showMessage(context, 'Grilla limpia. Agrega palabras nuevas desde Planes o Palabras.');
  }

  Future<void> _signOut() async {
    final controller = widget.controller;
    if (!await confirmDiscardChanges(context, controller, action: 'cerrar sesión')) return;
    try {
      await widget.auth.signOut();
      // El borrador local no debe quedar en un equipo compartido.
      await controller.discardDraft();
    } on AuthFailure catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = ScreenSize.of(constraints.maxWidth);
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) => size.isExpanded ? _buildWithRail(size) : _buildWithBottomBar(size),
        );
      },
    );
  }

  /// Móvil y tablet: el contenido pasa por detrás de la barra flotante.
  Widget _buildWithBottomBar(ScreenSize size) {
    return Scaffold(
      extendBody: true,
      body: AppBackground(
        child: Builder(
          // Con extendBody, el relleno inferior ya incluye la altura de la barra.
          builder: (context) {
            final bottom = MediaQuery.paddingOf(context).bottom + 16;
            return SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: _section(size, bottomPadding: bottom),
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: FloatingNavBar(
          current: _tab,
          wordCount: widget.controller.words.length,
          onSelect: (d) => _select(d, size),
        ),
      ),
    );
  }

  /// Web y escritorio: riel lateral fijo y contenido a la derecha.
  Widget _buildWithRail(ScreenSize size) {
    final pad = size.pagePadding;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(pad),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SideNavRail(
                  current: _tab,
                  wordCount: widget.controller.words.length,
                  onSelect: (d) => _select(d, size),
                ),
                SizedBox(width: pad),
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: ScreenSize.maxContentWidth),
                      child: _section(size, bottomPadding: 0),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(ScreenSize size, {required double bottomPadding}) {
    switch (_tab) {
      case AppDestination.grid:
      case AppDestination.quiz:
        return size.isExpanded ? _gridExpanded(size) : _gridStacked(size, bottomPadding);
      case AppDestination.words:
        return _words(size, bottomPadding);
      case AppDestination.plans:
        return _panel(
          size,
          title: 'Planes de aprendizaje',
          subtitle: 'Estrategias de vocabulario listas para estudiar y tu progreso.',
          child: PlansScreen(
            controller: widget.controller,
            progress: widget.progress,
            embedded: true,
            bottomPadding: bottomPadding,
            onStudy: () => _goTo(AppDestination.grid),
          ),
        );
      case AppDestination.saved:
        return _panel(
          size,
          title: 'Guardados',
          subtitle: 'Tus bingos guardados para repetirlos y, aparte, las palabras que ya aprendiste.',
          child: SavedVocabulariesScreen(
            controller: widget.controller,
            progress: widget.progress,
            embedded: true,
            bottomPadding: bottomPadding,
            onDone: (action) {
              _goTo(AppDestination.grid);
              if (action == SavedAction.evaluate) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _openQuiz(size);
                });
              }
            },
          ),
        );
    }
  }

  // --- Encabezado de cada sección ---------------------------------------------

  Widget _header(ScreenSize size, {required String title, String? subtitle}) {
    final account = AccountMenu(
      user: widget.user,
      requiresLogin: widget.auth.requiresLogin,
      onSignOut: _signOut,
      compact: size.isCompact,
    );
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTheme.heading(size.isCompact ? 24 : 28)),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(color: AppColors.slate600, fontWeight: FontWeight.w600)),
        ],
      ],
    );
    if (!size.isExpanded) {
      // Móvil y tablet: sin logo, para dejar más espacio a la grilla.
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Expanded(child: titleBlock), const SizedBox(width: 12), account],
      );
    }
    // Web y escritorio: el icono y el logo arriba, con la cuenta a la derecha.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: BrandLockup(markSize: 36, fontSize: 26),
              ),
            ),
            const Spacer(),
            account,
          ],
        ),
        const SizedBox(height: 14),
        titleBlock,
      ],
    );
  }

  /// Sección con encabezado y un contenido que ocupa el resto del alto
  /// (Planes y Guardados, que tienen su propia lista con desplazamiento).
  Widget _panel(ScreenSize size, {required String title, String? subtitle, required Widget child}) {
    final pad = size.isExpanded ? 0.0 : size.pagePadding;
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(size, title: title, subtitle: subtitle),
          const SizedBox(height: 16),
          Expanded(child: child),
        ],
      ),
    );
  }

  // --- Grilla -------------------------------------------------------------------

  static const _gridTitle = 'Bingo de Vocabulario';
  static const _gridSubtitle = 'Pulsa Evaluar para jugar al Bingo con tu cartón o ponerte a prueba.';

  Widget _gridStacked(ScreenSize size, double bottomPadding) {
    final pad = size.pagePadding;
    return SingleChildScrollView(
      controller: _gridScroll,
      padding: EdgeInsets.fromLTRB(pad, pad, pad, bottomPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(size, title: _gridTitle, subtitle: _gridSubtitle),
          const SizedBox(height: 16),
          SectionCard(child: VocabularyBar(controller: widget.controller)),
          const SizedBox(height: 14),
          // En móvil, menos margen interior para que las casillas (y su letra) sean más grandes.
          SectionCard(padding: size.isCompact ? 8 : 16, child: _gridSection(size)),
        ],
      ),
    );
  }

  Widget _gridExpanded(ScreenSize size) {
    final controller = widget.controller;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: SingleChildScrollView(
            controller: _gridScroll,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(size, title: _gridTitle, subtitle: _gridSubtitle),
                const SizedBox(height: 16),
                SectionCard(child: VocabularyBar(controller: controller)),
                const SizedBox(height: 16),
                SectionCard(child: _gridSection(size)),
              ],
            ),
          ),
        ),
        SizedBox(width: size.pagePadding),
        SizedBox(
          width: 380,
          child: Column(
            children: [
              SectionCard(child: _addWord(size)),
              const SizedBox(height: 16),
              Expanded(
                child: SizedBox(
                  width: double.infinity,
                  child: SectionCard(
                    child: WordList(
                      words: controller.words.reversed.toList(),
                      scrollable: true,
                      onEdit: controller.startEditing,
                      onDelete: _removeWord,
                      images: widget.images,
                      onImage: widget.images == null ? null : _editImage,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _gridSection(ScreenSize size) {
    final count = widget.controller.words.length;
    final shape = widget.controller.shape;
    final overflow = count > shape.size;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.all(size.isCompact ? 6 : 0),
          child: Builder(builder: (context) {
            final title = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Grilla ${shape.label}', style: AppTheme.heading(20)),
                Text(
                  overflow
                      ? '$count palabra(s) guardada(s) · ${shape.size} en la grilla'
                      : '$count palabra(s) guardada(s)',
                  style: const TextStyle(fontSize: 12, color: AppColors.slate500),
                ),
              ],
            );
            final actions = [
              GridSizeButton(controller: widget.controller, compact: size.isCompact),
              if (widget.images != null) GridImagesMenu(images: widget.images!, compact: size.isCompact),
              _ClearButton(enabled: count > 0, compact: size.isCompact, onPressed: _clearGrid),
              ExportMenu(gridKey: _gridKey, enabled: count > 0, compact: size.isCompact),
            ];
            // En móvil y tablet los botones van en su propia fila, para no apretar el título.
            if (!size.isExpanded) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.end, children: actions),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: title),
                for (final a in actions) ...[const SizedBox(width: 8), a],
              ],
            );
          }),
        ),
        const SizedBox(height: 10),
        if (count == 0) ...[
          _EmptyGridCallout(
            onOpenPlans: () => _goTo(AppDestination.plans),
            onAddWords: () => _goTo(AppDestination.words),
            showAddWords: !size.isExpanded,
          ),
          const SizedBox(height: 12),
        ],
        BingoGrid(
          controller: widget.controller,
          size: size,
          captureKey: _gridKey,
          images: widget.images,
          onLongPressSlot: widget.images == null ? null : _editSlotImage,
        ),
        if (widget.controller.hasRowCovers)
          Center(
            child: TextButton.icon(
              onPressed: widget.controller.clearRowCovers,
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('Mostrar todas las filas'),
            ),
          ),
        if (count > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              widget.images == null
                  ? 'Usa el botón de cada fila para ocultar el inglés o el español y practicar.'
                  : 'Usa el botón de cada fila para ocultar el inglés o el español y practicar. '
                      'Mantén pulsada una casilla para ponerle tu propia imagen.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.slate500.withValues(alpha: 0.9)),
            ),
          ),
      ],
    );
  }

  // --- Palabras -----------------------------------------------------------------

  Widget _addWord(ScreenSize size) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: AppColors.teal, borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.add_rounded, color: AppColors.navy),
            ),
            const SizedBox(width: 10),
            Text('Agregar palabra', style: AppTheme.heading(19)),
          ],
        ),
        const SizedBox(height: 12),
        WordForm(controller: widget.controller, horizontal: size.isMedium),
      ],
    );
  }

  Widget _words(ScreenSize size, double bottomPadding) {
    final controller = widget.controller;
    final pad = size.isExpanded ? 0.0 : size.pagePadding;
    final count = controller.words.length;
    return SingleChildScrollView(
      controller: _wordsScroll,
      padding: EdgeInsets.fromLTRB(pad, pad, pad, bottomPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(
            size,
            title: 'Palabras',
            subtitle: count == 0
                ? 'Agrega las palabras de tu vocabulario: aparecerán en la grilla.'
                : '$count ${count == 1 ? 'palabra' : 'palabras'} en este vocabulario.',
          ),
          const SizedBox(height: 16),
          SectionCard(child: _addWord(size)),
          const SizedBox(height: 14),
          SectionCard(
            child: SizedBox(
              width: double.infinity,
              child: WordList(
                words: controller.words.reversed.toList(),
                columns: size.isCompact ? 1 : (size.isMedium ? 2 : 3),
                onEdit: _startEditing,
                onDelete: _removeWord,
                images: widget.images,
                onImage: widget.images == null ? null : _editImage,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Limpiar": quita todas las palabras de la grilla (pide confirmación).
class _ClearButton extends StatelessWidget {
  const _ClearButton({required this.enabled, required this.compact, required this.onPressed});

  final bool enabled;
  final bool compact;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final style = OutlinedButton.styleFrom(
      foregroundColor: AppColors.danger,
      side: BorderSide(color: enabled ? AppColors.danger.withValues(alpha: 0.6) : AppColors.slate200),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.control)),
    );
    const icon = Icon(Icons.cleaning_services_outlined, size: 18);
    return Tooltip(
      message: 'Quitar todas las palabras de la grilla',
      child: compact
          ? OutlinedButton(
              onPressed: enabled ? onPressed : null,
              style: style.copyWith(padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12))),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [icon, SizedBox(width: 4), Text('Limpiar')]),
            )
          : OutlinedButton.icon(
              onPressed: enabled ? onPressed : null,
              style: style,
              icon: icon,
              label: const Text('Limpiar'),
            ),
    );
  }
}

/// Grilla vacía: cómo empezar (escribir palabras o usar un plan).
class _EmptyGridCallout extends StatelessWidget {
  const _EmptyGridCallout({required this.onOpenPlans, required this.onAddWords, required this.showAddWords});

  final VoidCallback onOpenPlans;
  final VoidCallback onAddWords;
  final bool showAddWords;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.sky50,
        borderRadius: BorderRadius.circular(AppRadii.card - 4),
        border: Border.all(color: AppColors.sky100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('¿No quieres escribir las palabras?', style: AppTheme.heading(17)),
          const SizedBox(height: 2),
          const Text(
            'Empieza con un plan: 1000 esenciales, Oxford por nivel (A1 a C1), NGSL, académico, '
            'TOEIC o negocios. Abre una lección, elige las palabras y agrégalas a la grilla.',
            style: TextStyle(color: AppColors.slate600, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: onOpenPlans,
                icon: const Icon(Icons.school_outlined, size: 18),
                label: const Text('Ver planes'),
              ),
              if (showAddWords)
                OutlinedButton.icon(
                  onPressed: onAddWords,
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: const Text('Escribir mis palabras'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
