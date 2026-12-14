// Taskee sync server. No dependencies; run on the server, bound to its Tailscale IP:
//   dart server/sync_server.dart <tailscale-ip> [port=8787] [file=taskee_sync.json]
// No auth of its own: anyone who can reach the port can read and write everything,
// so bind it to the Tailscale address, never 0.0.0.0 on a public host.
import 'dart:convert';
import 'dart:io';

/// Last-write-wins store keyed by "kind:uid"; `seq` orders changes for pulls.
class SyncStore {
  int seq = 0;
  final Map<String, Map<String, dynamic>> items = {};

  /// Applies a client request `{since, changes:[...]}`; returns `{seq, changes:[...]}`.
  /// Throws FormatException on malformed input.
  Map<String, dynamic> sync(Map<String, dynamic> req) {
    final since = req['since'];
    final changes = req['changes'];
    if (since is! int || changes is! List) throw const FormatException('bad request');

    final accepted = <String>{};
    for (final c in changes) {
      if (c is! Map<String, dynamic> ||
          (c['kind'] != 'todo' && c['kind'] != 'note') ||
          c['uid'] is! String ||
          (c['uid'] as String).isEmpty ||
          c['updatedAt'] is! int ||
          (c['deletedAt'] != null && c['deletedAt'] is! int) ||
          c['data'] is! Map) {
        throw const FormatException('bad change');
      }
      final key = '${c['kind']}:${c['uid']}';
      final old = items[key];
      if (old != null && (c['updatedAt'] as int) <= (old['updatedAt'] as int)) continue;
      items[key] = {...c, 'seq': ++seq};
      accepted.add(key);
    }

    return {
      'seq': seq,
      // Skip what this client just pushed; it already has it.
      'changes': [
        for (final e in items.entries)
          if ((e.value['seq'] as int) > since && !accepted.contains(e.key)) e.value,
      ],
    };
  }

  Map<String, dynamic> toJson() => {'seq': seq, 'items': items};

  void load(Map<String, dynamic> json) {
    seq = json['seq'] as int;
    items
      ..clear()
      ..addAll((json['items'] as Map).cast<String, Map<String, dynamic>>());
  }
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('usage: dart server/sync_server.dart <host> [port] [file]');
    exit(64);
  }
  final file = File(args.length > 2 ? args[2] : 'taskee_sync.json');
  final store = SyncStore();
  if (file.existsSync()) store.load(jsonDecode(file.readAsStringSync()));

  final server = await HttpServer.bind(args[0], int.parse(args.length > 1 ? args[1] : '8787'));
  print('Taskee sync listening on ${server.address.address}:${server.port}');

  await for (final req in server) {
    try {
      if (req.method != 'POST' || req.uri.path != '/sync') {
        req.response.statusCode = 404;
      } else if (req.contentLength > 5 * 1024 * 1024) {
        req.response.statusCode = 413;
      } else {
        final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map<String, dynamic>;
        final before = store.seq;
        final result = store.sync(body);
        if (store.seq != before) {
          // Write-then-rename so a crash never leaves a half-written file.
          final tmp = File('${file.path}.tmp')..writeAsStringSync(jsonEncode(store.toJson()));
          tmp.renameSync(file.path);
        }
        req.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(result));
      }
    } on FormatException {
      req.response.statusCode = 400;
    } catch (e) {
      stderr.writeln('error: $e');
      req.response.statusCode = 500;
    }
    await req.response.close();
  }
}
