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
  List<TodoHiveModel> getAll() =>
      _todoBox.values.where((t) => t.deletedAt == null).toList();

  @override
  Future<void> save(TodoHiveModel todo) async {
    final latestId = _lastIdBox.get(_latestIdName, defaultValue: 0) ?? 0;
    final newLatestId = latestId + 1;
    final entity = TodoHiveModel(
      id: newLatestId,
      title: todo.title,
      isCompleted: todo.isCompleted,
      dueAt: todo.dueAt,
      uid: newUid(),
      updatedAt: DateTime.now(),
    );
    await _todoBox.put(entity.id, entity);
    await _lastIdBox.put(_latestIdName, newLatestId);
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
