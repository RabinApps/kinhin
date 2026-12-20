import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

Map<String, Object> record(int i) => {
  'id': 'kinhin-1797000000-${i.toRadixString(16).padLeft(8, '0')}', 'phase': 'busy', 'createdAt': 819347862.5, 'updatedAt': 819347999.25,
  'runnerName': 'runner-$i', 'ip': '192.168.64.${i % 250}', 'runtime': 'tart', 'job': 'build — acme/web', 'cpus': 4, 'memoryGB': 8, 'repos': ['acme/web', 'acme/api'],
};
final big = jsonEncode({'jobs': List.generate(12000, record)});

Future<String?> handle(Map<String, dynamic> req) async {
  switch (req['method']) {
    case 'ping': return jsonEncode({'pong': true, 'protocol': 1});
    case 'status': return jsonEncode({'running': true, 'records': List.generate(20, record)});
    case 'status500': return await Isolate.run(() => jsonEncode({'running': true, 'records': List.generate(500, record)}));
    case 'spawn':
      final f = Platform.environment['FIXTURE']!;
      return await Isolate.run(() async => jsonEncode({'count': (jsonDecode((await Process.run('/bin/cat', [f])).stdout as String) as List).length}));
    case 'heavy': { final b = big; return await Isolate.run(() => jsonEncode({'count': (jsonDecode(b)['jobs'] as List).length})); }
  }
  return null;
}

Future<void> main(List<String> args) async {
  final server = await ServerSocket.bind(InternetAddress(args[0], type: InternetAddressType.unix), 0, backlog: 128);
  server.listen((sock) {
    sock.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter()).first.then((line) async {
      final req = jsonDecode(line) as Map<String, dynamic>;
      final body = await handle(req);
      sock.write('${jsonEncode({'id': req['id'], 'ok': body != null, if (body != null) 'payload': base64Encode(utf8.encode(body))})}\n');
      await sock.flush();
      await sock.close();
    }).catchError((_) { sock.destroy(); });
  });
}
