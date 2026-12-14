import 'package:hive/hive.dart';

part 'todo_hive_model.g.dart';

@HiveType(typeId: 1)
class TodoHiveModel {
  @HiveField(0)
  final int id;

  @HiveField(1)
  final String title;

  @HiveField(2)
  final bool isCompleted;

  @HiveField(3)
  final DateTime? dueAt;

  // Sync fields; null only on records created before they existed (backfilled at init).
  @HiveField(4)
  final String? uid;

  @HiveField(5)
  final DateTime? updatedAt;

  /// Tombstone: set instead of removing the row so deletes can sync.
  @HiveField(6)
  final DateTime? deletedAt;

  const TodoHiveModel({
    required this.id,
    required this.title,
    required this.isCompleted,
    required this.dueAt,
    this.uid,
    this.updatedAt,
    this.deletedAt,
  });

  TodoHiveModel stamped({String? uid, DateTime? updatedAt, DateTime? deletedAt}) =>
      TodoHiveModel(
        id: id,
        title: title,
        isCompleted: isCompleted,
        dueAt: dueAt,
        uid: uid ?? this.uid,
        updatedAt: updatedAt ?? this.updatedAt,
        deletedAt: deletedAt ?? this.deletedAt,
      );
}
