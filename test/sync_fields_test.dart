import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:taskee/features/todo/data/datasource/hive_todo_local_datasource.dart';
import 'package:taskee/features/todo/data/model/todo_hive_model.dart';

void main() {
  test('migrates old todos, tombstones deletes, keeps uid on update', () async {
    Hive.init(Directory.systemTemp.createTempSync().path);
    Hive.registerAdapter(TodoHiveModelAdapter());
    // Record written before sync fields existed.
    final box = await Hive.openBox<TodoHiveModel>('todoBox');
    await box.put(
      1,
      const TodoHiveModel(id: 1, title: 'old', isCompleted: false, dueAt: null),
    );
    await box.close();
    // The real app keeps this counter in step with the box.
    final ids = await Hive.openBox<int>('latestIdBox');
    await ids.put('_latestId', 1);
    await ids.close();

    final ds = HiveTodoLocalDataSource();
    await ds.initialize();

    final old = ds.getAll().single;
    expect(old.uid, isNotNull);
    expect(old.updatedAt, isNotNull);

    await ds.update(1, TodoHiveModel(id: 1, title: 'new', isCompleted: true, dueAt: null));
    final updated = ds.getAll().single;
    expect(updated.uid, old.uid);
    expect(updated.title, 'new');

    await ds.save(const TodoHiveModel(id: 0, title: 'b', isCompleted: false, dueAt: null));
    expect(ds.getAll().map((t) => t.uid).toSet().length, 2);

    await ds.delete(1);
    expect(ds.getAll().map((t) => t.title), ['b']);
  });
}
