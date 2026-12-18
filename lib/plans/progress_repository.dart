import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/vocabulary_repository.dart';
import 'learning_progress.dart';

/// Dónde se guarda el progreso de las palabras de los planes (en uso o
/// aprendidas). Las claves son [planWordId] (`plan|palabra`).
abstract class ProgressRepository {
  Future<Map<String, WordProgress>> load();
  Future<void> upsert(Map<String, WordProgress> items);
  Future<void> remove(Iterable<String> ids);
}

/// Progreso en este dispositivo (modo local), separado por usuario.
class LocalProgressRepository implements ProgressRepository {
  LocalProgressRepository(this._prefs, {required String scope}) : _key = 'gridlearn.progress.v2.$scope';

  final SharedPreferences _prefs;
  final String _key;

  Map<String, WordProgress> _read() {
    final raw = _prefs.getString(_key);
    if (raw == null) return {};
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in json.entries)
          e.key: WordProgress(
            (e.value as List)[0] == 'learned' ? WordStatus.learned : WordStatus.used,
            DateTime.fromMillisecondsSinceEpoch(((e.value as List)[1] as num).toInt()),
          ),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> _write(Map<String, WordProgress> items) => _prefs.setString(
        _key,
        jsonEncode({
          for (final e in items.entries) e.key: [e.value.status.name, e.value.updatedAt.millisecondsSinceEpoch],
        }),
      );

  @override
  Future<Map<String, WordProgress>> load() async => _read();

  @override
  Future<void> upsert(Map<String, WordProgress> items) => _write(_read()..addAll(items));

  @override
  Future<void> remove(Iterable<String> ids) => _write(_read()..removeWhere((k, _) => ids.contains(k)));
}

/// Progreso en Supabase (tabla `plan_word_progress`, protegida por RLS).
class SupabaseProgressRepository implements ProgressRepository {
  SupabaseProgressRepository(this._client);

  final SupabaseClient _client;

  /// PostgREST devuelve como máximo 1000 filas por petición.
  static const _page = 1000;
  static const _chunk = 500;
  static const _table = 'plan_word_progress';

  @override
  Future<Map<String, WordProgress>> load() {
    return _guard(() async {
      final items = <String, WordProgress>{};
      for (var from = 0;; from += _page) {
        final rows = await _client
            .from(_table)
            .select('plan_id, word_id, status, updated_at')
            .order('plan_id')
            .order('word_id')
            .range(from, from + _page - 1);
        for (final r in rows) {
          items[planWordId(r['plan_id'] as String, r['word_id'] as String)] = WordProgress(
            r['status'] == 'learned' ? WordStatus.learned : WordStatus.used,
            DateTime.parse(r['updated_at'] as String).toLocal(),
          );
        }
        if (rows.length < _page) break;
      }
      return items;
    });
  }

  @override
  Future<void> upsert(Map<String, WordProgress> items) {
    return _guard(() async {
      final rows = [
        for (final e in items.entries)
          {
            'plan_id': splitPlanWordId(e.key).planId,
            'word_id': splitPlanWordId(e.key).key,
            'status': e.value.status.name,
            'updated_at': e.value.updatedAt.toUtc().toIso8601String(),
          },
      ];
      for (var i = 0; i < rows.length; i += _chunk) {
        await _client.from(_table).upsert(rows.skip(i).take(_chunk).toList(), onConflict: 'user_id,plan_id,word_id');
      }
    });
  }

  @override
  Future<void> remove(Iterable<String> ids) {
    return _guard(() async {
      final byPlan = <String, List<String>>{};
      for (final id in ids) {
        final ref = splitPlanWordId(id);
        byPlan.putIfAbsent(ref.planId, () => []).add(ref.key);
      }
      for (final e in byPlan.entries) {
        for (var i = 0; i < e.value.length; i += _chunk) {
          await _client
              .from(_table)
              .delete()
              .eq('plan_id', e.key)
              .inFilter('word_id', e.value.skip(i).take(_chunk).toList());
        }
      }
    });
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PostgrestException catch (e) {
      if (e.code == '42501' || e.code == 'PGRST301') {
        throw const RepositoryException('Tu sesión expiró. Inicia sesión de nuevo.');
      }
      throw const RepositoryException('No se pudo guardar tu progreso. Inténtalo de nuevo.');
    } on AuthException {
      throw const RepositoryException('Tu sesión expiró. Inicia sesión de nuevo.');
    } catch (_) {
      throw const RepositoryException('No se pudo conectar. Revisa tu conexión e inténtalo de nuevo.');
    }
  }
}
