import 'dart:io';
import 'dart:typed_data';
Future<void> main() async {
  final path = '/tmp/peer.sock';
  final srv = await RawServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
  srv.listen((c) {
    try { final r = c.getRawOption(RawSocketOption(1, 17, Uint8List(12))); final d = ByteData.sublistView(r); print('dart SO_PEERCRED uid=${d.getUint32(4, Endian.host)}'); }
    catch (e) { print('dart peercred failed: $e'); }
    c.close(); srv.close();
  });
  final cl = await RawSocket.connect(InternetAddress(path, type: InternetAddressType.unix), 0);
  await Future.delayed(Duration(milliseconds: 300)); cl.close();
  final p = await Process.start('/bin/sh', ['-c', 'sleep 30 & echo \$!; wait']);
  final gc = int.parse(String.fromCharCodes(await p.stdout.first).trim());
  p.kill(ProcessSignal.sigkill); await p.exitCode; await Future.delayed(Duration(milliseconds: 300));
  final st = File('/proc/$gc/stat'); final alive = st.existsSync() && !st.readAsStringSync().contains(') Z ');
  print('dart: grandchild survives Process.kill: $alive'); if (alive) Process.killPid(gc, ProcessSignal.sigkill);
  exit(0);
}
