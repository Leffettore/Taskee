import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:taskee/features/note/data/datasource/hive_note_local_datasource.dart';
import 'package:taskee/features/note/data/model/note_hive_model.dart';
import 'package:taskee/features/todo/data/datasource/hive_todo_local_datasource.dart';
import 'package:taskee/features/todo/data/model/todo_hive_model.dart';

// The blocs call save() without awaiting and re-read the list right away,
// so a saved item must be visible synchronously.
void main() {
  test('saved note and todo are readable without awaiting save', () async {
    Hive.init(Directory.systemTemp.createTempSync().path);
    final notes = HiveNoteLocalDatasource();
    final todos = HiveTodoLocalDataSource();
    await notes.initialize();
    await todos.initialize();

    final fired = expectLater(notes.changes, emits(anything)); // drives sync-after-save
    notes.save(NoteHiveModel(id: 0, note: 'n', createdAt: DateTime.now()));
    todos.save(const TodoHiveModel(id: 0, title: 't', isCompleted: false, dueAt: null));

    expect(notes.getAll(), hasLength(1));
    expect(todos.getAll(), hasLength(1));
    await fired;
  });
}
