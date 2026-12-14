import 'dart:async';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:taskee/app/helper/uid.dart';
import 'package:taskee/features/note/data/datasource/note_local_datasource.dart';
import 'package:taskee/features/note/data/model/note_hive_model.dart';

const String _noteBoxName = 'noteBox';
const String _latestIdBoxName = "noteLatestIdBox";
const String _latestIdName = "_latestId";

class HiveNoteLocalDatasource implements NoteLocalDatasource {
  late final Box<NoteHiveModel> _noteBox;
  late final Box<int> _lastIdBox;

  Future<void> initialize() async {
    if (!Hive.isAdapterRegistered(2)) Hive.registerAdapter(NoteHiveModelAdapter());

    _noteBox = await Hive.openBox<NoteHiveModel>(_noteBoxName);
    _lastIdBox = await Hive.openBox<int>(_latestIdBoxName);

    // Migration: give pre-sync records a uid and timestamp.
    final now = DateTime.now();
    for (final note in _noteBox.values.where((n) => n.uid == null).toList()) {
      await _noteBox.put(note.id, note.stamped(uid: newUid(), updatedAt: now));
    }
  }

  @override
  Stream<void> get changes => _noteBox.watch();

  @override
  List<NoteHiveModel> getAll() =>
      _noteBox.values.where((n) => n.deletedAt == null).toList();

  @override
  List<NoteHiveModel> getAllWithDeleted() => _noteBox.values.toList();

  // Must stay synchronous: the blocs don't await save() and re-read the list
  // right away, so the record has to hit the box before the first await.
  int _nextId() {
    final id = (_lastIdBox.get(_latestIdName, defaultValue: 0) ?? 0) + 1;
    unawaited(_lastIdBox.put(_latestIdName, id)); // in-memory value updates immediately
    return id;
  }

  @override
  Future<NoteHiveModel?> upsertFromSync(NoteHiveModel remote) async {
    final local = _noteBox.values.where((n) => n.uid == remote.uid).firstOrNull;
    if (local != null && !remote.updatedAt!.isAfter(local.updatedAt!)) return null;
    if (local == null && remote.deletedAt != null) return null; // nothing to hide
    final merged = NoteHiveModel(
      id: local?.id ?? _nextId(),
      note: remote.note,
      createdAt: remote.createdAt,
      uid: remote.uid,
      updatedAt: remote.updatedAt,
      deletedAt: remote.deletedAt,
    );
    await _noteBox.put(merged.id, merged);
    return merged;
  }

  @override
  Future<void> save(NoteHiveModel note) async {
    final newLatestId = _nextId();
    final entity = NoteHiveModel(
      id: newLatestId,
      note: note.note,
      createdAt: note.createdAt,
      uid: newUid(),
      updatedAt: DateTime.now(),
    );

    await _noteBox.put(entity.id, entity);
  }

  @override
  Future<void> update(int id, NoteHiveModel note) => _noteBox.put(
        id,
        note.stamped(uid: _noteBox.get(id)?.uid ?? newUid(), updatedAt: DateTime.now()),
      );

  @override
  Future<void> delete(int id) async {
    final now = DateTime.now();
    final note = _noteBox.get(id);
    if (note != null) await _noteBox.put(id, note.stamped(deletedAt: now, updatedAt: now));
  }
}
