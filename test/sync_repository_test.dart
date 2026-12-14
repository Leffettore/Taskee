import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskee/features/note/data/datasource/hive_note_local_datasource.dart';
import 'package:taskee/features/sync/sync_repository.dart';
import 'package:taskee/features/todo/data/datasource/hive_todo_local_datasource.dart';
import 'package:taskee/features/todo/data/datasource/notification_service.dart';
import 'package:taskee/features/todo/data/model/todo_hive_model.dart';

import '../server/sync_server.dart';

void main() {
  test('pushes local todos, pulls remote ones and deletions', () async {
    final store = SyncStore();
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((req) async {
      final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
      req.response.write(jsonEncode(store.sync(body)));
      await req.response.close();
    });

    Hive.init(Directory.systemTemp.createTempSync().path);
    final todos = HiveTodoLocalDataSource();
    final notes = HiveNoteLocalDatasource();
    await todos.initialize();
    await notes.initialize();
    SharedPreferences.setMockInitialValues({});
    final repo = SyncRepository(
        todos, notes, NotificationService(), await SharedPreferences.getInstance());
    await repo.setUrl('http://127.0.0.1:${server.port}/');

    // Local todo reaches the server.
    await todos.save(const TodoHiveModel(id: 0, title: 'local', isCompleted: false, dueAt: null));
    expect(await repo.sync(), isFalse);
    final pushed = store.items.values.single;
    expect(pushed['data']['title'], 'local');

    // Another device adds a todo and a note; they arrive here.
    final later = DateTime.now().millisecondsSinceEpoch + 1000;
    store.sync({'since': 0, 'changes': [
      {'kind': 'todo', 'uid': 'remote-1', 'updatedAt': later, 'deletedAt': null,
       'data': {'title': 'remote', 'isCompleted': true, 'dueAt': null}},
      {'kind': 'note', 'uid': 'remote-2', 'updatedAt': later, 'deletedAt': null,
       'data': {'note': 'hello', 'createdAt': later}},
    ]});
    expect(await repo.sync(), isTrue);
    expect(todos.getAll().map((t) => t.title), containsAll(['local', 'remote']));
    expect(notes.getAll().single.note, 'hello');

    // The other device deletes the local todo; it disappears here.
    store.sync({'since': 0, 'changes': [
      {'kind': 'todo', 'uid': pushed['uid'], 'updatedAt': later + 1000, 'deletedAt': later + 1000,
       'data': pushed['data']},
    ]});
    expect(await repo.sync(), isTrue);
    expect(todos.getAll().map((t) => t.title), ['remote']);

    // Nothing new: no change reported.
    expect(await repo.sync(), isFalse);
    await server.close(force: true);
  });
}
