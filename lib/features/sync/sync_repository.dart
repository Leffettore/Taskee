import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskee/features/note/data/datasource/note_local_datasource.dart';
import 'package:taskee/features/note/data/model/note_hive_model.dart';
import 'package:taskee/features/todo/data/datasource/notification_service.dart';
import 'package:taskee/features/todo/data/datasource/todo_local_datasource.dart';
import 'package:taskee/features/todo/data/model/todo_hive_model.dart';

const syncUrlKey = 'sync_url';
const _seqKey = 'sync_seq';
const _lastPushKey = 'sync_last_push';

int? _ms(DateTime? d) => d?.millisecondsSinceEpoch;
DateTime? _dt(int? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);

/// Syncs todos and notes with the Taskee sync server (server/sync_server.dart).
class SyncRepository {
  SyncRepository(this._todos, this._notes, this._notifications, this._prefs);

  final TodoLocalDataSource _todos;
  final NoteLocalDatasource _notes;
  final NotificationService _notifications;
  final SharedPreferences _prefs;
  bool _busy = false;

  // Saved URL wins; otherwise the build-time default (--dart-define=SYNC_URL=http://host:8787).
  String? get url => _prefs.getString(syncUrlKey) ?? const String.fromEnvironment('SYNC_URL');

  Future<void> setUrl(String url) async {
    await _prefs.setString(syncUrlKey, url.trim().replaceAll(RegExp(r'/+$'), ''));
  }

  /// Pushes local changes, pulls remote ones. Returns true if local data changed.
  /// Does nothing (false) without a configured URL or while another sync runs.
  /// Throws on network or server errors; callers decide whether that matters.
  Future<bool> sync() async {
    final base = url;
    if (base == null || base.isEmpty || _busy) return false;
    _busy = true;
    try {
      final startedAt = DateTime.now().millisecondsSinceEpoch;
      final lastPush = _prefs.getInt(_lastPushKey) ?? 0;

      final changes = [
        for (final t in _todos.getAllWithDeleted())
          if (t.updatedAt!.millisecondsSinceEpoch > lastPush)
            {
              'kind': 'todo',
              'uid': t.uid,
              'updatedAt': _ms(t.updatedAt),
              'deletedAt': _ms(t.deletedAt),
              'data': {'title': t.title, 'isCompleted': t.isCompleted, 'dueAt': _ms(t.dueAt)},
            },
        for (final n in _notes.getAllWithDeleted())
          if (n.updatedAt!.millisecondsSinceEpoch > lastPush)
            {
              'kind': 'note',
              'uid': n.uid,
              'updatedAt': _ms(n.updatedAt),
              'deletedAt': _ms(n.deletedAt),
              'data': {'note': n.note, 'createdAt': _ms(n.createdAt)},
            },
      ];

      final res = await _post('$base/sync', {'since': _prefs.getInt(_seqKey) ?? 0, 'changes': changes});

      var changed = false;
      for (final c in res['changes'] as List) {
        changed |= await _apply(c as Map<String, dynamic>);
      }
      // Only advance after everything applied, so a failure retries the same pull.
      await _prefs.setInt(_seqKey, res['seq'] as int);
      await _prefs.setInt(_lastPushKey, startedAt);
      return changed;
    } finally {
      _busy = false;
    }
  }

  Future<bool> _apply(Map<String, dynamic> c) async {
    final d = c['data'] as Map<String, dynamic>;
    final uid = c['uid'] as String;
    final updatedAt = _dt(c['updatedAt'] as int);
    final deletedAt = _dt(c['deletedAt'] as int?);

    if (c['kind'] == 'todo') {
      final saved = await _todos.upsertFromSync(TodoHiveModel(
        id: 0,
        title: d['title'] as String,
        isCompleted: d['isCompleted'] as bool,
        dueAt: _dt(d['dueAt'] as int?),
        uid: uid,
        updatedAt: updatedAt,
        deletedAt: deletedAt,
      ));
      if (saved == null) return false;
      // Keep reminders in step with the pulled state.
      await _notifications.cancelNotification(saved.id);
      if (saved.deletedAt == null && !saved.isCompleted && saved.dueAt != null) {
        await _notifications.scheduleNotification(
            id: saved.id, title: saved.title, dueAt: saved.dueAt!);
      }
      return true;
    }
    final saved = await _notes.upsertFromSync(NoteHiveModel(
      id: 0,
      note: d['note'] as String,
      createdAt: _dt(d['createdAt'] as int)!,
      uid: uid,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    ));
    return saved != null;
  }

  Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> body) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await client.postUrl(Uri.parse(url));
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final res = await req.close().timeout(const Duration(seconds: 15));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode != 200) throw HttpException('sync server answered ${res.statusCode}');
      return jsonDecode(text) as Map<String, dynamic>;
    } finally {
      client.close(force: true);
    }
  }
}
