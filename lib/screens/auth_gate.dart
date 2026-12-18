import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../images/word_images.dart';
import '../plans/learning_progress.dart';
import '../plans/progress_repository.dart';
import '../services/auth/auth_service.dart';
import '../services/draft_storage.dart';
import '../services/vocabulary_repository.dart';
import '../state/vocab_controller.dart';
import 'auth_screen.dart';
import 'home_screen.dart';
import 'password_recovery_screen.dart';

/// Decide qué pantalla mostrar según la sesión: inicio de sesión, cambio de
/// contraseña (enlace del correo) o la app con los datos del usuario.
class AuthGate extends StatelessWidget {
  const AuthGate({
    super.key,
    required this.auth,
    required this.prefs,
    required this.repositoryFor,
    required this.progressRepositoryFor,
  });

  final AuthService auth;
  final SharedPreferences prefs;

  /// Crea el repositorio de vocabularios del usuario con sesión.
  final VocabularyRepository Function(AppUser user) repositoryFor;

  /// Crea el repositorio de progreso (palabras aprendidas) del usuario.
  final ProgressRepository Function(AppUser user) progressRepositoryFor;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SessionState>(
      stream: auth.changes,
      initialData: auth.state,
      builder: (context, snapshot) {
        final state = snapshot.data ?? auth.state;
        final user = state.user;
        if (user == null) return AuthScreen(auth: auth);
        if (state.passwordRecovery) return PasswordRecoveryScreen(auth: auth);
        return _Workspace(
          // Otro usuario = otro controlador: nunca se mezclan datos entre cuentas.
          key: ValueKey(user.id),
          auth: auth,
          user: user,
          prefs: prefs,
          repository: repositoryFor(user),
          progressRepository: progressRepositoryFor(user),
        );
      },
    );
  }
}

class _Workspace extends StatefulWidget {
  const _Workspace({
    super.key,
    required this.auth,
    required this.user,
    required this.prefs,
    required this.repository,
    required this.progressRepository,
  });

  final AuthService auth;
  final AppUser user;
  final SharedPreferences prefs;
  final VocabularyRepository repository;
  final ProgressRepository progressRepository;

  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  late final VocabController _controller = VocabController(
    repository: widget.repository,
    draft: DraftStorage(widget.prefs, scope: widget.user.id),
  );

  late final LearningProgress _progress = LearningProgress(widget.progressRepository);

  /// Iconos del catálogo e imágenes propias de las palabras (en este dispositivo).
  late final WordImages _images = WordImages(widget.prefs, scope: widget.user.id);

  @override
  void dispose() {
    _progress.dispose();
    _images.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HomeScreen(
      controller: _controller,
      progress: _progress,
      images: _images,
      auth: widget.auth,
      user: widget.user,
    );
  }
}
