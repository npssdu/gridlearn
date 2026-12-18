import 'package:flutter/material.dart';

import '../plans/learning_progress.dart';
import '../plans/plan_catalog.dart';
import '../services/vocabulary_repository.dart';
import '../state/vocab_controller.dart';
import '../theme/app_theme.dart';
import '../theme/row_colors.dart';
import '../widgets/app_background.dart';
import '../widgets/dialogs.dart';
import '../widgets/section_card.dart';

/// Color de la ficha de cada nivel (paleta del logo).
Color levelColor(String? level) {
  switch (level) {
    case 'A1':
      return AppColors.sky;
    case 'A2':
      return AppColors.teal;
    case 'B1':
      return AppColors.amber;
    case 'B2':
      return AppColors.orange;
    case 'C1':
      return AppColors.periwinkle;
    default:
      return AppColors.rose;
  }
}

/// Planes de aprendizaje: estrategias de vocabulario ya preparadas para quien
/// no quiere escribir las palabras a mano. Muestra el progreso de cada plan.
class PlansScreen extends StatefulWidget {
  const PlansScreen({
    super.key,
    required this.controller,
    required this.progress,
    this.catalog,
    this.embedded = false,
    this.bottomPadding = 0,
    this.onStudy,
  });

  final VocabController controller;
  final LearningProgress progress;

  /// Sin Scaffold ni botón "volver": va como pestaña de la pantalla principal.
  final bool embedded;

  /// Espacio libre al final (para la barra flotante).
  final double bottomPadding;

  /// Se llama después de cargar una lección en la grilla.
  final VoidCallback? onStudy;

  /// Para pruebas; si es null se carga el catálogo empaquetado.
  final Future<PlanCatalog>? catalog;

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  late Future<PlanCatalog> _catalog = widget.catalog ?? PlanCatalog.load();

  @override
  void initState() {
    super.initState();
    widget.progress.load();
  }

  void _retry() {
    final next = widget.catalog ?? PlanCatalog.load();
    setState(() {
      _catalog = next;
    });
    widget.progress.load(force: true);
  }

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: 'Planes de aprendizaje',
      embedded: widget.embedded,
      child: FutureBuilder<PlanCatalog>(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _Message(
              icon: Icons.error_outline,
              text: 'No se pudieron cargar los planes.',
              action: FilledButton(onPressed: _retry, child: const Text('Reintentar')),
            );
          }
          final catalog = snapshot.data;
          if (catalog == null) return const Center(child: CircularProgressIndicator());
          return ListenableBuilder(
            listenable: widget.progress,
            builder: (context, _) {
              final progress = widget.progress;
              final total = catalog.plans.fold<int>(0, (sum, p) => sum + p.wordCount);
              final learned = catalog.plans.fold<int>(0, (sum, p) => sum + progress.learnedIn(p.id, p.words));
              return ListView(
                padding: EdgeInsets.only(bottom: 24 + widget.bottomPadding),
                children: [
                  const Text(
                    'Elige un plan, abre una lección y escoge las palabras que quieres llevar a la grilla. '
                    'Se marcan como aprendidas cuando las aciertas todas en una evaluación.',
                    style: TextStyle(color: AppColors.slate600, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 14),
                  if (progress.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ErrorBanner(
                        text: progress.error is RepositoryException
                            ? (progress.error as RepositoryException).message
                            : 'No se pudo cargar tu progreso.',
                        onRetry: _retry,
                      ),
                    ),
                  _SummaryCard(learned: learned, total: total, loading: progress.loading),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoColumns = constraints.maxWidth >= 700;
                      final width = twoColumns ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final plan in catalog.plans)
                            SizedBox(
                              width: width,
                              child: _PlanCard(
                                plan: plan,
                                learned: progress.learnedIn(plan.id, plan.words),
                                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                  builder: (_) => PlanDetailScreen(
                                    plan: plan,
                                    controller: widget.controller,
                                    progress: widget.progress,
                                    onStudy: widget.onStudy,
                                  ),
                                )),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

String _wordsLabel(int n) => n == 1 ? '1 palabra' : '$n palabras';

/// Un plan: sus lecciones (hasta 30 palabras, un cartón) con el avance de cada una.
class PlanDetailScreen extends StatelessWidget {
  const PlanDetailScreen({
    super.key,
    required this.plan,
    required this.controller,
    required this.progress,
    this.onStudy,
  });

  final LearningPlan plan;
  final VocabController controller;
  final LearningProgress progress;
  final VoidCallback? onStudy;

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: plan.title,
      child: ListenableBuilder(
        listenable: progress,
        builder: (context, _) {
          final learned = progress.learnedIn(plan.id, plan.words);
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _LevelTile(level: plan.level),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Fuente: ${plan.source}',
                            style: const TextStyle(color: AppColors.slate500, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(plan.description, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    _ProgressLine(learned: learned, total: plan.wordCount, color: levelColor(plan.level)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text('${plan.lessons.length} lecciones', style: AppTheme.heading(18)),
              const SizedBox(height: 8),
              for (final lesson in plan.lessons)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _LessonTile(
                    lesson: lesson,
                    learned: progress.learnedIn(plan.id, lesson.words),
                    used: progress.usedIn(plan.id, lesson.words),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => LessonScreen(
                        plan: plan,
                        lesson: lesson,
                        controller: controller,
                        progress: progress,
                        onStudy: onStudy,
                      ),
                    )),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Una lección: el usuario elige las palabras que quiere estudiar y las agrega
/// a la grilla. Solo se toman palabras de esta lección.
///
/// * **Por aprender**: se pueden seleccionar.
/// * **En uso**: ya se agregaron a un bingo, pero aún no se aprenden (se pueden
///   volver a seleccionar si ya no están en la grilla).
/// * **Aprendidas**: se acertaron en una evaluación perfecta. Van al final.
///
/// La lección se completa (✓) cuando todas sus palabras están aprendidas.
class LessonScreen extends StatefulWidget {
  const LessonScreen({
    super.key,
    required this.plan,
    required this.lesson,
    required this.controller,
    required this.progress,
    this.onStudy,
  });

  final LearningPlan plan;
  final PlanLesson lesson;
  final VocabController controller;
  final LearningProgress progress;

  /// Lleva a la grilla (botón "Ver grilla" tras agregar).
  final VoidCallback? onStudy;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  /// Claves de las palabras seleccionadas, en el orden de la lección.
  final Set<String> _selected = {};

  LearningPlan get _plan => widget.plan;
  PlanLesson get _lesson => widget.lesson;

  bool _inGrid(PlanWord w) => widget.controller.hasWord(w.english);
  bool _selectable(PlanWord w) => !widget.progress.isLearned(_plan.id, w.key) && !_inGrid(w);

  void _toggle(PlanWord w) {
    setState(() {
      if (!_selected.remove(w.key)) _selected.add(w.key);
    });
  }

  void _toggleAll(List<PlanWord> selectable) {
    setState(() {
      if (selectable.every((w) => _selected.contains(w.key))) {
        _selected.clear();
      } else {
        _selected.addAll(selectable.take(widget.controller.freeSlots).map((w) => w.key));
      }
    });
  }

  Future<void> _addToGrid(List<PlanWord> chosen) async {
    final controller = widget.controller;
    final added = controller.addWords([
      for (final w in chosen)
        (english: w.english, spanish: w.spanish, phonetic: w.phonetic, source: planWordId(_plan.id, w.key)),
    ]);
    setState(() => _selected.clear());
    try {
      await widget.progress.markUsed(added.map((w) => w.source));
    } on RepositoryException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('${_wordsLabel(added.length)} en la grilla. '
            'Se marcarán como aprendidas cuando aciertes todas en una evaluación.'),
        action: SnackBarAction(
          label: 'Ver grilla',
          onPressed: () {
            if (!mounted) return;
            Navigator.of(context).popUntil((route) => route.isFirst);
            widget.onStudy?.call();
          },
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    return _Page(
      title: _lesson.title,
      subtitle: _plan.title,
      child: ListenableBuilder(
        listenable: Listenable.merge([widget.progress, widget.controller]),
        builder: (context, _) {
          final progress = widget.progress;
          final pending = <PlanWord>[];
          final used = <PlanWord>[];
          final learned = <PlanWord>[];
          for (final w in _lesson.words) {
            switch (progress.statusOf(_plan.id, w.key)) {
              case WordStatus.learned:
                learned.add(w);
              case WordStatus.used:
                used.add(w);
              case null:
                pending.add(w);
            }
          }
          // Lo que ya no se puede elegir (aprendida o ya en la grilla) sale de la selección.
          _selected.removeWhere((k) => !_lesson.words.any((w) => w.key == k && _selectable(w)));
          final selectable = [...pending, ...used].where(_selectable).toList();
          final chosen = [for (final w in _lesson.words) if (_selected.contains(w.key)) w];
          final free = widget.controller.freeSlots;
          final tooMany = chosen.length > free;
          final complete = learned.length == _lesson.words.length;

          Widget tile(PlanWord word) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _WordTile(
                  key: ValueKey(word.key),
                  word: word,
                  status: progress.statusOf(_plan.id, word.key),
                  inGrid: _inGrid(word),
                  selected: _selected.contains(word.key),
                  onToggle: _selectable(word) ? () => _toggle(word) : null,
                ),
              );

          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ProgressLine(learned: learned.length, total: _lesson.words.length, color: levelColor(_plan.level)),
                    if (used.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '${_wordsLabel(used.length)} en uso, por aprender',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.slate500),
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (complete)
                      const _Note(
                        icon: Icons.emoji_events_rounded,
                        color: AppColors.teal,
                        text: '¡Lección completa! Aprendiste todas sus palabras. Las encuentras en Guardados.',
                      )
                    else ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: chosen.isEmpty || tooMany ? null : () => _addToGrid(chosen),
                            icon: const Icon(Icons.add_box_rounded, size: 18),
                            label: Text(chosen.isEmpty
                                ? 'Agregar a la grilla'
                                : 'Agregar ${_wordsLabel(chosen.length)} a la grilla'),
                            style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
                          ),
                          if (selectable.isNotEmpty && free > 0)
                            TextButton(
                              onPressed: () => _toggleAll(selectable),
                              child: Text(selectable.every((w) => _selected.contains(w.key))
                                  ? 'Quitar selección'
                                  : 'Seleccionar todas'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tooMany
                            ? 'Elegiste ${chosen.length}, pero en la grilla solo quedan $free casillas libres.'
                            : free == 0
                                ? 'La grilla está llena. Usa "Limpiar" en la grilla para empezar otra.'
                                : 'Elige las palabras que quieres estudiar. Casillas libres en la grilla: $free.',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: tooMany || free == 0 ? AppColors.danger : AppColors.slate600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (pending.isNotEmpty) ...[
                _GroupHeader(icon: Icons.flag_outlined, text: 'Por aprender · ${pending.length}'),
                for (final w in pending) tile(w),
              ],
              if (used.isNotEmpty) ...[
                if (pending.isNotEmpty) const SizedBox(height: 10),
                _GroupHeader(icon: Icons.grid_view_rounded, text: 'En uso · ${used.length}', color: AppColors.orange),
                for (final w in used) tile(w),
              ],
              if (learned.isNotEmpty) ...[
                if (pending.isNotEmpty || used.isNotEmpty) const SizedBox(height: 10),
                _GroupHeader(icon: Icons.check_circle_outline, text: 'Aprendidas · ${learned.length}', color: AppColors.teal),
                for (final w in learned) tile(w),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.icon, required this.text, this.color = AppColors.navySoft});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 2),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.tile),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700))),
        ],
      ),
    );
  }
}

// --- Piezas comunes ---------------------------------------------------------

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.child, this.subtitle, this.embedded = false});

  final String title;
  final String? subtitle;
  final Widget child;

  /// Incrustada: solo el contenido (la pantalla principal pone el título).
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    if (embedded) return child;
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back),
                          tooltip: 'Volver',
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (subtitle != null)
                                Text(subtitle!, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.slate500)),
                              Text(title, style: AppTheme.heading(24)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.learned, required this.total, required this.loading});

  final int learned;
  final int total;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(AppRadii.card),
      ),
      child: Row(
        children: [
          const Icon(Icons.school_rounded, color: AppColors.amber, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  loading ? 'Cargando tu progreso…' : '$learned palabras aprendidas',
                  style: AppTheme.heading(20, color: Colors.white),
                ),
                Text(
                  'de $total en todos los planes',
                  style: const TextStyle(color: AppColors.sky100, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  child: LinearProgressIndicator(
                    value: total == 0 ? 0 : learned / total,
                    minHeight: 8,
                    backgroundColor: AppColors.navySoft,
                    color: AppColors.amber,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.learned, required this.onTap});

  final LearningPlan plan;
  final int learned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = levelColor(plan.level);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadii.card - 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.card - 4),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.card - 4),
            border: Border.all(color: color.withValues(alpha: 0.7), width: 2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LevelTile(level: plan.level),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(plan.title, style: AppTheme.heading(18, weight: FontWeight.w900)),
                        Text(
                          '${plan.wordCount} palabras · ${plan.lessons.length} lecciones',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.slate500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                plan.description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: AppColors.slate600, fontWeight: FontWeight.w600, height: 1.25),
              ),
              const SizedBox(height: 10),
              _ProgressLine(learned: learned, total: plan.wordCount, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({required this.level});

  final String? level;

  @override
  Widget build(BuildContext context) {
    final label = level ?? '—';
    return Container(
      constraints: const BoxConstraints(minWidth: 48),
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: levelColor(level), borderRadius: BorderRadius.circular(AppRadii.tile)),
      child: Text(
        label,
        style: TextStyle(fontSize: label.length > 2 ? 13 : 18, fontWeight: FontWeight.w900, color: AppColors.navy),
      ),
    );
  }
}

class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.learned, required this.total, required this.color});

  final int learned;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fraction = total == 0 ? 0.0 : learned / total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.pill),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 10,
            backgroundColor: AppColors.slate100,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$learned / $total aprendidas · ${(fraction * 100).round()} %',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.slate600),
        ),
      ],
    );
  }
}

class _LessonTile extends StatelessWidget {
  const _LessonTile({required this.lesson, required this.learned, required this.used, required this.onTap});

  final PlanLesson lesson;
  final int learned;

  /// Palabras agregadas a la grilla y aún no aprendidas.
  final int used;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final total = lesson.words.length;
    final done = learned == total;
    final colors = rowPalette[(lesson.number - 1) % rowPalette.length];
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadii.tile),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.tile),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.tile),
            border: Border.all(color: done ? colors.strong : AppColors.slate200, width: done ? 2 : 1),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: done ? colors.base : colors.tint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: done
                    ? const Icon(Icons.check_rounded, color: AppColors.navy)
                    : Text('${lesson.number}', style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.navy)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lesson.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    Text(
                      lesson.words.take(4).map((w) => w.english).join(', ') + (total > 4 ? '…' : ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.slate500, fontWeight: FontWeight.w600),
                    ),
                    if (used > 0)
                      Text(
                        '$used en uso',
                        style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w800),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('$learned/$total', style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.navySoft)),
              const Icon(Icons.chevron_right_rounded, color: AppColors.slate400),
            ],
          ),
        ),
      ),
    );
  }
}

class _WordTile extends StatelessWidget {
  const _WordTile({
    super.key,
    required this.word,
    required this.status,
    required this.inGrid,
    required this.selected,
    required this.onToggle,
  });

  final PlanWord word;
  final WordStatus? status;

  /// Ya está en la grilla actual (no se puede volver a agregar).
  final bool inGrid;
  final bool selected;

  /// Null si no se puede seleccionar (aprendida o ya en la grilla).
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final learned = status == WordStatus.learned;
    final details = [
      if (word.partOfSpeech.isNotEmpty) word.partOfSpeech,
      if (word.level != null) word.level!,
    ].join(' · ');
    final Color border = learned
        ? AppColors.teal
        : selected
            ? AppColors.orange
            : AppColors.slate200;
    final (String? tag, Color tagColor) = learned
        ? ('Aprendida', AppColors.teal)
        : inGrid
            ? ('En la grilla', AppColors.sky)
            : status == WordStatus.used
                ? ('En uso', AppColors.orange)
                : (null, AppColors.slate200);
    return Material(
      color: learned
          ? AppColors.teal.withValues(alpha: 0.12)
          : selected
              ? AppColors.orange.withValues(alpha: 0.10)
              : Colors.white,
      borderRadius: BorderRadius.circular(AppRadii.tile),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(AppRadii.tile),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.tile),
            border: Border.all(color: border, width: selected ? 2 : 1),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: word.english, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          if (word.phonetic.isNotEmpty)
                            TextSpan(
                              text: '  ${word.phonetic}',
                              style: const TextStyle(fontSize: 13, color: AppColors.brand700, fontStyle: FontStyle.italic),
                            ),
                          if (word.sense != null)
                            TextSpan(
                              text: '  (${word.sense})',
                              style: const TextStyle(fontSize: 12, color: AppColors.slate500, fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ),
                    Text(word.spanish, style: const TextStyle(color: AppColors.slate700, fontWeight: FontWeight.w600)),
                    if (details.isNotEmpty)
                      Text(details, style: const TextStyle(fontSize: 11, color: AppColors.navySoft, fontStyle: FontStyle.italic)),
                  ],
                ),
              ),
              if (tag != null)
                Container(
                  margin: const EdgeInsets.only(left: 6, right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: tagColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(tag, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.navy)),
                ),
              if (learned)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.check_circle_rounded, color: AppColors.teal),
                )
              else
                Semantics(
                  label: selected ? 'Seleccionada' : 'Seleccionar',
                  child: Checkbox(
                    value: selected,
                    onChanged: onToggle == null ? null : (_) => onToggle!(),
                    activeColor: AppColors.orange,
                    checkColor: Colors.white,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadii.tile),
      ),
      child: Row(
        children: [
          Expanded(child: Text(text, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700))),
          TextButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: AppColors.slate400),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}
