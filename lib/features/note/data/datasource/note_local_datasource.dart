import 'package:taskee/features/note/data/model/note_hive_model.dart';

abstract class NoteLocalDatasource {
  List<NoteHiveModel> getAll();
  List<NoteHiveModel> getAllWithDeleted();

  /// Applies a change pulled from the sync server, matched by uid.
  /// Returns the stored record, or null if the local one is as new or newer.
  Future<NoteHiveModel?> upsertFromSync(NoteHiveModel remote);
  Future<void> save(NoteHiveModel note);
  Future<void> update(int id, NoteHiveModel note);
  Future<void> delete(int id);
}
