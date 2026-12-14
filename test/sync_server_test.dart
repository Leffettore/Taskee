import 'package:flutter_test/flutter_test.dart';

import '../server/sync_server.dart';

Map<String, dynamic> change(String uid, int updatedAt, {String title = 't', int? deletedAt}) => {
      'kind': 'todo',
      'uid': uid,
      'updatedAt': updatedAt,
      'deletedAt': deletedAt,
      'data': {'title': title},
    };

void main() {
  test('last write wins, pulls only newer, no echo, tombstones propagate', () {
    final s = SyncStore();
    var r = s.sync({'since': 0, 'changes': [change('a', 10, title: 'one')]});
    expect(r['changes'], isEmpty); // pusher doesn't get its own change back

    // Other device pulls it.
    r = s.sync({'since': 0, 'changes': []});
    expect((r['changes'] as List).single['data']['title'], 'one');
    final seq = r['seq'] as int;

    // Stale write is ignored, newer one is accepted.
    s.sync({'since': seq, 'changes': [change('a', 5, title: 'stale')]});
    expect(s.sync({'since': seq, 'changes': []})['changes'], isEmpty);
    s.sync({'since': seq, 'changes': [change('a', 20, title: 'two', deletedAt: 20)]});
    final pulled = s.sync({'since': seq, 'changes': []})['changes'] as List;
    expect(pulled.single['deletedAt'], 20);
  });

  test('rejects malformed input', () {
    expect(() => SyncStore().sync({'since': 'x', 'changes': []}), throwsFormatException);
    expect(() => SyncStore().sync({'since': 0, 'changes': [{'kind': 'x'}]}), throwsFormatException);
  });
}
