import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../game/card_bingo_session.dart';
import '../../game/game_result.dart';
import '../../logic/grid_builder.dart';
import '../../models/word.dart';
import '../../theme/app_theme.dart';
import '../../theme/row_colors.dart';
import 'game_effects.dart';

/// Juego "Bingo": el cartón con todas las palabras de la grilla principal.
/// Se marcan casillas, se mezclan, se cantan palabras al azar, se comprueba el
/// cartón y se celebran las líneas y el cartón lleno. Ver [CardBingoSession].
class CardBingoView extends StatefulWidget {
  const CardBingoView({
    super.key,
    required this.words,
    required this.onFinished,
    required this.onExit,
    this.shape = GridShape.standard,
    this.random,
  });

  final List<Word> words;
  final GridShape shape;
  final ValueChanged<GameResult> onFinished;
  final VoidCallback onExit;
  final Random? random;

  @override
  State<CardBingoView> createState() => _CardBingoViewState();
}

class _CardBingoViewState extends State<CardBingoView> {
  late final CardBingoSession _s = CardBingoSession(widget.words, shape: widget.shape, random: widget.random);

  /// Se pulsó "Comprobar" y no se cambió nada después.
  bool _checked = false;

  /// Aviso de la última jugada ("¡Línea! Fila 2").
  String? _notice;
  int _shakeWrong = 0;

  void _update(VoidCallback change) {
    final linesBefore = _s.completedLines.map((l) => l.label).toSet();
    final fullBefore = _s.fullCard;
    setState(() {
      change();
      _checked = false;
      final newLines = _s.completedLines.where((l) => !linesBefore.contains(l.label)).toList();
      if (_s.fullCard && !fullBefore) {
        _notice = '¡BINGO! Cartón lleno';
        HapticFeedback.heavyImpact();
      } else if (newLines.isNotEmpty) {
        _notice = '¡Línea! ${newLines.map((l) => l.label).join(', ')}';
        HapticFeedback.mediumImpact();
      }
    });
  }

  void _toggle(Word w) {
    HapticFeedback.selectionClick();
    _update(() => _s.toggle(w.id));
  }

  void _shuffle() => _update(() {
        _s.shuffle();
        _notice = 'Cartón mezclado';
      });

  void _call() {
    setState(() {
      final w = _s.callNext();
      _checked = false;
      _notice = w == null ? 'Ya se cantaron todas las palabras' : null;
    });
  }

  void _check() {
    setState(() {
      _checked = true;
      final wrong = _s.wrongMarks.length;
      final missing = _s.missingMarks.length;
      if (wrong == 0 && missing == 0) {
        _notice = '¡Todo correcto! Marcaste justo las palabras cantadas.';
      } else {
        _shakeWrong++;
        _notice = [
          if (wrong > 0) '$wrong ${wrong == 1 ? 'marca no se cantó' : 'marcas no se cantaron'}',
          if (missing > 0) '$missing ${missing == 1 ? 'cantada falta' : 'cantadas faltan'} por marcar',
        ].join(' · ');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final lines = _s.completedLines;
    final winning = _s.winningCells;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: widget.onExit,
                  tooltip: 'Volver al menú',
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                Expanded(child: Text('Bingo', style: AppTheme.heading(24))),
                FilledButton.icon(
                  onPressed: () => widget.onFinished(_s.result()),
                  icon: const Icon(Icons.flag_rounded, size: 18),
                  label: const Text('Terminar'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _Toolbar(
              session: _s,
              onShuffle: _shuffle,
              onFace: (face) => setState(() => _s.face = face),
              onCall: _call,
              onCheck: _check,
              onClear: () => _update(_s.clearMarks),
              onRestore: () => _update(() {
                _s.restoreOrder();
                _notice = 'Orden de la grilla';
              }),
            ),
            if (_s.called.isNotEmpty) ...[
              const SizedBox(height: 10),
              _CallCard(session: _s),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Marcadas: ${_s.marked.length} de ${_s.words.length}'
                    '${lines.isEmpty ? '' : ' · ${lines.length == 1 ? '1 línea' : '${lines.length} líneas'}'}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.slate600),
                  ),
                ),
              ],
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _notice == null
                  ? const SizedBox(height: 4)
                  : Padding(
                      key: ValueKey(_notice),
                      padding: const EdgeInsets.only(top: 6),
                      child: PopIn(child: _Notice(text: _notice!, bingo: _s.fullCard)),
                    ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: GridView.builder(
                    key: ValueKey('board${_s.shuffles}-${_s.face.name}'),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _s.cellCount,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: widget.shape.columns,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                      mainAxisExtent: _s.face == CardFace.both ? 70 : 58,
                    ),
                    itemBuilder: (context, i) {
                      final w = _s.at(i);
                      final wrong = _checked && w != null && _s.wrongMarks.contains(w.id);
                      return Shake(
                        shakes: wrong ? _shakeWrong : 0,
                        child: _Cell(
                          word: w,
                          row: i ~/ widget.shape.columns,
                          face: _s.face,
                          marked: w != null && _s.isMarked(w.id),
                          winning: winning.contains(i),
                          wrong: wrong,
                          missing: _checked && w != null && _s.missingMarks.contains(w.id),
                          onTap: w == null ? null : () => _toggle(w),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_s.fullCard) const Positioned.fill(child: IgnorePointer(child: Confetti())),
      ],
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.session,
    required this.onShuffle,
    required this.onFace,
    required this.onCall,
    required this.onCheck,
    required this.onClear,
    required this.onRestore,
  });

  final CardBingoSession session;
  final VoidCallback onShuffle;
  final ValueChanged<CardFace> onFace;
  final VoidCallback onCall;
  final VoidCallback onCheck;
  final VoidCallback onClear;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final s = session;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: s.allCalled ? null : onCall,
          icon: const Icon(Icons.campaign_rounded, size: 18),
          label: Text(s.called.isEmpty ? 'Cantar palabra' : 'Cantar otra'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.orange),
        ),
        OutlinedButton.icon(
          onPressed: s.words.length < 2 ? null : onShuffle,
          icon: const Icon(Icons.shuffle_rounded, size: 18),
          label: const Text('Mezclar'),
        ),
        OutlinedButton.icon(
          onPressed: s.called.isEmpty ? null : onCheck,
          icon: const Icon(Icons.fact_check_outlined, size: 18),
          label: const Text('Comprobar'),
        ),
        PopupMenuButton<String>(
          tooltip: 'Más opciones',
          onSelected: (v) {
            if (v == 'clear') onClear();
            if (v == 'restore') onRestore();
          },
          itemBuilder: (context) => [
            PopupMenuItem(value: 'clear', enabled: s.marked.isNotEmpty, child: const Text('Borrar marcas')),
            PopupMenuItem(value: 'restore', enabled: s.shuffles > 0, child: const Text('Volver al orden de la grilla')),
          ],
          icon: const Icon(Icons.more_horiz_rounded),
        ),
        SegmentedButton<CardFace>(
          segments: [for (final f in CardFace.values) ButtonSegment(value: f, label: Text(f.label))],
          selected: {s.face},
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          onSelectionChanged: (v) => onFace(v.first),
        ),
      ],
    );
  }
}

/// La palabra cantada (en el idioma que no se ve en el cartón) y las anteriores.
class _CallCard extends StatelessWidget {
  const _CallCard({required this.session});

  final CardBingoSession session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final last = s.lastCalled!;
    final previous = [
      for (final id in s.called.reversed.skip(1)) s.words.firstWhere((w) => w.id == id),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.sky50,
        borderRadius: BorderRadius.circular(AppRadii.card - 4),
        border: Border.all(color: AppColors.sky100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Palabra cantada ${s.called.length} de ${s.words.length} · búscala en tu cartón',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.navySoft),
          ),
          PopIn(
            key: ValueKey(last.id),
            child: Text(
              s.callText(last),
              textAlign: TextAlign.center,
              style: AppTheme.heading(26, weight: FontWeight.w900),
            ),
          ),
          if (previous.isNotEmpty) ...[
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  const Text('Antes: ', style: TextStyle(fontSize: 12, color: AppColors.slate500)),
                  for (final w in previous)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Chip(
                        label: Text(s.callText(w)),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.bingo});

  final String text;
  final bool bingo;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bingo ? AppColors.amber : AppColors.navy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadii.tile),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.w900, fontSize: bingo ? 18 : 13, color: AppColors.navy),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    required this.word,
    required this.row,
    required this.face,
    required this.marked,
    required this.winning,
    required this.wrong,
    required this.missing,
    required this.onTap,
  });

  final Word? word;
  final int row;
  final CardFace face;
  final bool marked;
  final bool winning;

  /// Marcada sin haberse cantado (tras "Comprobar").
  final bool wrong;

  /// Cantada y sin marcar (tras "Comprobar").
  final bool missing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = rowPalette[row % rowPalette.length];
    final radius = BorderRadius.circular(AppRadii.tile - 2);
    final w = word;
    if (w == null) {
      // Casilla vacía: cuenta como libre para las líneas.
      return Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: colors.border.withValues(alpha: 0.5), width: 2),
        ),
        child: Text(
          'LIBRE',
          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: colors.strong.withValues(alpha: 0.5)),
        ),
      );
    }
    final Color borderColor = wrong
        ? AppColors.danger
        : missing
            ? AppColors.orange
            : winning
                ? AppColors.navy
                : (marked ? colors.marked : colors.border);
    return Semantics(
      button: true,
      selected: marked,
      label: face == CardFace.spanish ? w.spanish : w.english,
      child: Material(
        color: marked ? colors.marked : colors.tint,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: borderColor, width: wrong || missing || winning ? 3 : 1.5),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (face != CardFace.spanish)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            w.english,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.navy),
                          ),
                        ),
                      if (face != CardFace.english)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            w.spanish,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: face == CardFace.both ? 11 : 14,
                              fontWeight: face == CardFace.both ? FontWeight.w600 : FontWeight.w800,
                              color: face == CardFace.both ? AppColors.slate700 : AppColors.navy,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (marked || wrong || missing)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Icon(
                      wrong
                          ? Icons.cancel_rounded
                          : missing
                              ? Icons.priority_high_rounded
                              : Icons.check_circle_rounded,
                      size: 14,
                      color: wrong ? AppColors.danger : (missing ? AppColors.orange : AppColors.navy),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
