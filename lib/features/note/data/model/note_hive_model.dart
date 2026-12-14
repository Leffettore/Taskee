import 'package:hive/hive.dart';

part 'note_hive_model.g.dart';

@HiveType(typeId: 2)
class NoteHiveModel {
  @HiveField(0)
  final int id;

  @HiveField(1)
  final String note;

  @HiveField(2)
  final DateTime createdAt;

  // Sync fields; null only on records created before they existed (backfilled at init).
  @HiveField(3)
  final String? uid;

  @HiveField(4)
  final DateTime? updatedAt;

  /// Tombstone: set instead of removing the row so deletes can sync.
  @HiveField(5)
  final DateTime? deletedAt;

  const NoteHiveModel({
    required this.id,
    required this.note,
    required this.createdAt,
    this.uid,
    this.updatedAt,
    this.deletedAt,
  });

  NoteHiveModel stamped({String? uid, DateTime? updatedAt, DateTime? deletedAt}) =>
      NoteHiveModel(
        id: id,
        note: note,
        createdAt: createdAt,
        uid: uid ?? this.uid,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );
}
