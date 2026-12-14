import '../model/todo_hive_model.dart';

abstract class TodoLocalDataSource {
  /// Fires after any write to the todo box (local edits and synced changes alike).
  Stream<void> get changes;
  List<TodoHiveModel> getAll();
  List<TodoHiveModel> getAllWithDeleted();

  /// Applies a change pulled from the sync server, matched by uid.
  /// Returns the stored record, or null if the local one is as new or newer.
  Future<TodoHiveModel?> upsertFromSync(TodoHiveModel remote);
  Future<void> save(TodoHiveModel todo);
  Future<void> update(int id, TodoHiveModel todo);
  Future<void> delete(int id);
}
