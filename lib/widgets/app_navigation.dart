import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Secciones principales de la app. [quiz] no es una pestaña: abre la evaluación.
enum AppDestination { grid, words, quiz, plans, saved }

class _Item {
  const _Item(this.destination, this.label, this.icon, this.selectedIcon, this.color, this.tooltip);

  final AppDestination destination;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Color de la ficha cuando está seleccionada (paleta del logo).
  final Color color;
  final String tooltip;
}

const _items = [
  _Item(AppDestination.grid, 'Grilla', Icons.grid_view_outlined, Icons.grid_view_rounded, AppColors.sky,
      'Tu cartón de bingo'),
  _Item(AppDestination.words, 'Palabras', Icons.edit_note_outlined, Icons.edit_note_rounded, AppColors.teal,
      'Agregar y editar palabras'),
  _Item(AppDestination.quiz, 'Evaluar', Icons.emoji_events_outlined, Icons.emoji_events_outlined, AppColors.orange,
      'Comenzar evaluación'),
  _Item(AppDestination.plans, 'Planes', Icons.school_outlined, Icons.school_rounded, AppColors.amber,
      'Planes de aprendizaje'),
  _Item(AppDestination.saved, 'Guardados', Icons.folder_open_outlined, Icons.folder_rounded, AppColors.periwinkle,
      'Mis vocabularios guardados'),
];

/// Barra flotante inferior (móvil y tablet): 4 secciones y, en el centro, el
/// botón destacado para evaluar.
class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.current,
    required this.onSelect,
    this.wordCount = 0,
  });

  final AppDestination current;
  final ValueChanged<AppDestination> onSelect;

  /// Se muestra como insignia en "Palabras".
  final int wordCount;

  static const height = 74.0;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            height: height,
            decoration: BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.circular(AppRadii.card),
              boxShadow: [
                BoxShadow(color: AppColors.navy.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 8)),
              ],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                for (final item in _items)
                  Expanded(
                    child: item.destination == AppDestination.quiz
                        ? _QuizButton(item: item, onTap: () => onSelect(item.destination))
                        : _BarItem(
                            item: item,
                            selected: item.destination == current,
                            badge: item.destination == AppDestination.words && wordCount > 0 ? '$wordCount' : null,
                            onTap: () => onSelect(item.destination),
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

class _BarItem extends StatelessWidget {
  const _BarItem({required this.item, required this.selected, required this.onTap, this.badge});

  final _Item item;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: item.tooltip,
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.tile),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _IconTile(item: item, selected: selected, badge: badge, width: 48, height: 32),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  item.label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                    color: selected ? Colors.white : AppColors.slate300,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ficha del ícono: llena con el color de la sección cuando está seleccionada,
/// como las fichas del logo.
class _IconTile extends StatelessWidget {
  const _IconTile({required this.item, required this.selected, required this.width, required this.height, this.badge});

  final _Item item;
  final bool selected;
  final double width;
  final double height;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: selected ? item.color : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          child: Icon(
            selected ? item.selectedIcon : item.icon,
            size: 22,
            color: selected ? AppColors.navy : AppColors.slate300,
          ),
        ),
        if (badge != null)
          Positioned(
            right: -2,
            top: -6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              constraints: const BoxConstraints(minWidth: 18),
              decoration: BoxDecoration(
                color: AppColors.orange,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(color: AppColors.navy, width: 2),
              ),
              child: Text(
                badge!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white),
              ),
            ),
          ),
      ],
    );
  }
}

/// Botón central "Evaluar": círculo naranja que sobresale de la barra.
class _QuizButton extends StatelessWidget {
  const _QuizButton({required this.item, required this.onTap});

  final _Item item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: item.tooltip,
      child: Semantics(
        button: true,
        label: item.tooltip,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          // Stack sin recorte: el círculo sobresale por encima de la barra sin
          // desbordar el alto disponible.
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(
                top: -16,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: AppColors.orange,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.navy, width: 4),
                    boxShadow: [
                      BoxShadow(color: AppColors.orange.withValues(alpha: 0.45), blurRadius: 14, offset: const Offset(0, 4)),
                    ],
                  ),
                  child: Icon(item.icon, color: Colors.white, size: 28),
                ),
              ),
              Positioned(
                left: 2,
                right: 2,
                bottom: 9,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Riel de navegación lateral (web y escritorio): el mismo menú que la barra
/// inferior del móvil, en vertical. El logo va en el encabezado de cada sección.
class SideNavRail extends StatelessWidget {
  const SideNavRail({
    super.key,
    required this.current,
    required this.onSelect,
    this.wordCount = 0,
  });

  final AppDestination current;
  final ValueChanged<AppDestination> onSelect;
  final int wordCount;

  static const width = 104.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(AppRadii.card),
        boxShadow: [
          BoxShadow(color: AppColors.navy.withValues(alpha: 0.25), blurRadius: 24, offset: const Offset(0, 8)),
        ],
      ),
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (final item in _items) ...[
              if (item.destination == AppDestination.quiz)
                _RailQuizButton(item: item, onTap: () => onSelect(item.destination))
              else
                _RailItem(
                  item: item,
                  selected: item.destination == current,
                  badge: item.destination == AppDestination.words && wordCount > 0 ? '$wordCount' : null,
                  onTap: () => onSelect(item.destination),
                ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({required this.item, required this.selected, required this.onTap, this.badge});

  final _Item item;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: item.tooltip,
      preferBelow: false,
      child: Semantics(
        button: true,
        selected: selected,
        label: item.label,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadii.tile),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                _IconTile(item: item, selected: selected, badge: badge, width: 56, height: 36),
                const SizedBox(height: 5),
                Text(
                  item.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                    color: selected ? Colors.white : AppColors.slate300,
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

class _RailQuizButton extends StatelessWidget {
  const _RailQuizButton({required this.item, required this.onTap});

  final _Item item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: item.tooltip,
      preferBelow: false,
      child: Semantics(
        button: true,
        label: item.tooltip,
        excludeSemantics: true,
        child: Material(
          color: AppColors.orange,
          borderRadius: BorderRadius.circular(AppRadii.tile + 4),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadii.tile + 4),
            child: SizedBox(
              width: 80,
              height: 76,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(item.icon, color: Colors.white, size: 28),
                  const SizedBox(height: 4),
                  Text(
                    item.label,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
