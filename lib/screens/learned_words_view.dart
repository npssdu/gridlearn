import 'package:flutter/material.dart';

import '../plans/learning_progress.dart';
import '../plans/plan_catalog.dart';
import '../services/vocabulary_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/dialogs.dart';

/// Palabras que el usuario ya aprendió (acertadas en una evaluación perfecta),
/// de la más reciente a la más antigua, con el plan y la lección de donde vienen.
class LearnedWordsView extends StatefulWidget {
  const LearnedWordsView({super.key, required this.progress, this.catalog, this.bottomPadding = 0});

  final LearningProgress progress;

  /// Para pruebas; si es null se carga el catálogo empaquetado.
  final Future<PlanCatalog>? catalog;
  final double bottomPadding;

  @override
  State<LearnedWordsView> createState() => _LearnedWordsViewState();
}

class _LearnedWordsViewState extends State<LearnedWordsView> {
  late final Future<PlanCatalog> _catalog = widget.catalog ?? PlanCatalog.load();

  @override
  void initState() {
    super.initState();
    widget.progress.load();
  }

  Future<void> _forget(String id, PlanWord word) async {
    try {
      await widget.progress.forget([id]);
      if (mounted) showMessage(context, '"${word.english}" vuelve a estar por aprender en su lección.');
    } on RepositoryException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PlanCatalog>(
      future: _catalog,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('No se pudieron cargar los planes.'));
        }
        final catalog = snapshot.data;
        if (catalog == null) return const Center(child: CircularProgressIndicator());
        return ListenableBuilder(
          listenable: widget.progress,
          builder: (context, _) {
            final index = <String, ({LearningPlan plan, PlanLesson lesson, PlanWord word})>{};
            for (final plan in catalog.plans) {
              for (final lesson in plan.lessons) {
                for (final word in lesson.words) {
                  index[planWordId(plan.id, word.key)] = (plan: plan, lesson: lesson, word: word);
                }
              }
            }
            final entries = [
              for (final e in widget.progress.learned)
                if (index[e.id] != null) (id: e.id, at: e.learnedAt, ref: index[e.id]!),
            ];
            if (entries.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.school_outlined, size: 40, color: AppColors.slate400),
                      SizedBox(height: 12),
                      Text(
                        'Aún no tienes palabras aprendidas.\n'
                        'Agrega palabras de una lección a la grilla y acierta todas en una evaluación.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.slate600),
                      ),
                    ],
                  ),
                ),
              );
            }
            return ListView.separated(
              padding: EdgeInsets.only(bottom: widget.bottomPadding),
              itemCount: entries.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      entries.length == 1 ? '1 palabra aprendida' : '${entries.length} palabras aprendidas',
                      style: AppTheme.heading(18),
                    ),
                  );
                }
                final e = entries[i - 1];
                final w = e.ref.word;
                return Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadii.tile),
                    border: Border.all(color: AppColors.teal.withValues(alpha: 0.6)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_rounded, color: AppColors.teal),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(TextSpan(children: [
                              TextSpan(text: w.english, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                              if (w.phonetic.isNotEmpty)
                                TextSpan(
                                  text: '  ${w.phonetic}',
                                  style: const TextStyle(fontSize: 13, color: AppColors.brand700, fontStyle: FontStyle.italic),
                                ),
                            ])),
                            Text(w.spanish, style: const TextStyle(color: AppColors.slate700, fontWeight: FontWeight.w600)),
                            Text(
                              '${e.ref.plan.title} · ${e.ref.lesson.title}',
                              style: const TextStyle(fontSize: 11, color: AppColors.slate500, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Volver a estudiar',
                        onPressed: () => _forget(e.id, w),
                        icon: const Icon(Icons.replay_rounded, color: AppColors.slate500),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
