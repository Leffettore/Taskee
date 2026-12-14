import 'dart:async';

import 'package:hive_flutter/hive_flutter.dart';

import '../../../../app/helper/uid.dart';
import '../model/todo_hive_model.dart';
import 'todo_local_datasource.dart';

const String _todoBoxName = 'todoBox';
const String _latestIdBoxName = "latestIdBox";
const String _latestIdName = "_latestId";

class HiveTodoLocalDataSource implements TodoLocalDataSource {
  late final Box<TodoHiveModel> _todoBox;
  late final Box<int> _lastIdBox;

  Future<void> initialize() async {
    if (!Hive.isAdapterRegistered(1)) Hive.registerAdapter(TodoHiveModelAdapter());

    _todoBox = await Hive.openBox<TodoHiveModel>(_todoBoxName);
    _lastIdBox = await Hive.openBox<int>(_latestIdBoxName);

    // Migration: give pre-sync records a uid and timestamp.
    final now = DateTime.now();
    for (final todo in _todoBox.values.where((t) => t.uid == null).toList()) {
      await _todoBox.put(
        todo.id,
        todo.stamped(uid: newUid(), updatedAt: now),
      );
    }
  }

  @override
  Stream<void> get changes => _todoBox.watch();

  @override
  List<TodoHiveModel> getAll() =>
      _todoBox.values.where((t) => t.deletedAt == null).toList();

  @override
  List<TodoHiveModel> getAllWithDeleted() => _todoBox.values.toList();

  // Must stay synchronous: the blocs don't await save() and re-read the list
  // right away, so the record has to hit the box before the first await.
  int _nextId() {
    final id = (_lastIdBox.get(_latestIdName, defaultValue: 0) ?? 0) + 1;
    unawaited(_lastIdBox.put(_latestIdName, id)); // in-memory value updates immediately
    return id;
  }

  @override
  Future<TodoHiveModel?> upsertFromSync(TodoHiveModel remote) async {
    final local = _todoBox.values.where((t) => t.uid == remote.uid).firstOrNull;
    if (local != null && !remote.updatedAt!.isAfter(local.updatedAt!)) return null;
    if (local == null && remote.deletedAt != null) return null; // nothing to hide
    final merged = TodoHiveModel(
      id: local?.id ?? _nextId(),
      title: remote.title,
      isCompleted: remote.isCompleted,
      dueAt: remote.dueAt,
      uid: remote.uid,
      updatedAt: remote.updatedAt,
      deletedAt: remote.deletedAt,
    );
    await _todoBox.put(merged.id, merged);
    return merged;
  }

  @override
  Future<void> save(TodoHiveModel todo) async {
    final newLatestId = _nextId();
    final entity = TodoHiveModel(
      id: newLatestId,
      title: todo.title,
      isCompleted: todo.isCompleted,
      dueAt: todo.dueAt,
      uid: newUid(),
      updatedAt: DateTime.now(),
    );
    await _todoBox.put(entity.id, entity);
  }

  @override
  Future<void> update(int id, TodoHiveModel todo) => _todoBox.put(
        id,
        todo.stamped(uid: _todoBox.get(id)?.uid ?? newUid(), updatedAt: DateTime.now()),
      );

  @override
  Future<void> delete(int id) async {
    final now = DateTime.now();
    final todo = _todoBox.get(id);
    if (todo != null) await _todoBox.put(id, todo.stamped(deletedAt: now, updatedAt: now));
  }
}
