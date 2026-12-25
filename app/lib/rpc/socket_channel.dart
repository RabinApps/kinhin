import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:kinhin_schema/kinhin_schema.dart';

import 'rpc_channel.dart';
import 'rpc_failure.dart';

/// Calls the daemon over its Unix socket: one connection, one JSON line each way (`docs/rpc-protocol.md`).
final class SocketChannel implements RpcChannel {
  /// Creates a channel to the socket at [path]. Nothing connects until the first call.
  SocketChannel(
    this.path, {
    this.maxAnswerBytes = 16 * 1024 * 1024,
    this.retryDelay = const Duration(milliseconds: 100),
  });

  /// How long a call may take unless it says otherwise.
  static const defaultDeadline = Duration(seconds: 60);

  /// The longest path every system accepts: macOS has 104 bytes, one of them for the closing zero.
  static const maxPathBytes = 103;

  /// The socket.
  final String path;

  /// The largest answer to read, so that a broken daemon cannot fill the memory.
  final int maxAnswerBytes;

  /// The wait before the second try to connect.
  final Duration retryDelay;

  int _lastId = 0;

  @override
  Future<Object?> call(RpcMethod method, {Object? payload, Duration deadline = defaultDeadline}) async {
    if (utf8.encode(path).length > maxPathBytes) throw SocketPathTooLong(path);
    final request = RpcRequest(
      id: ++_lastId,
      method: method,
      payload: payload == null ? null : Base64Json.encode(payload),
      // The app has buttons. Where only a command helps, it shows that itself. An older daemon ignores this.
      withoutCommands: true,
    );
    final socket = await _connect();
    final (RpcResponse, Object?) answer;
    try {
      answer = await _exchange(socket, request).timeout(deadline);
    } on TimeoutException {
      throw DaemonTimedOut(deadline);
    } on Exception catch (error) {
      throw UnreadableAnswer(error is FormatException ? error.message : 'the connection broke');
    } finally {
      socket.destroy();
    }
    final (response, result) = answer;
    // Before the id: the refusal of a request the daemon could not read has the id -1.
    if (!response.ok) throw RpcFailure.refused(response.error ?? 'no reason given');
    if (response.id != request.id) throw const UnreadableAnswer('the answer belongs to another request');
    return result;
  }

  /// Connects, trying twice: the daemon's listen queue is short, so a busy moment also refuses. Nothing was sent yet,
  /// so the second try cannot repeat an action.
  Future<Socket> _connect() async {
    final address = InternetAddress(path, type: InternetAddressType.unix);
    try {
      return await Socket.connect(address, 0);
    } on SocketException {
      await Future<void>.delayed(retryDelay);
    }
    try {
      return await Socket.connect(address, 0);
    } on SocketException {
      throw const DaemonNotRunning();
    }
  }

  /// Sends [request] and reads the answer with its payload.
  Future<(RpcResponse, Object?)> _exchange(Socket socket, RpcRequest request) async {
    // A failed write also fails the read below, which reports it.
    socket.done.ignore();
    socket.write('${jsonEncode(request.toJson())}\n');
    final line = BytesBuilder(copy: false);
    await for (final chunk in socket) {
      final end = chunk.indexOf(0x0A);
      line.add(end < 0 ? chunk : Uint8List.sublistView(chunk, 0, end));
      if (line.length > maxAnswerBytes) throw const FormatException('the answer is too large');
      if (end >= 0) {
        final response = RpcResponse.fromJson(jsonDecode(utf8.decode(line.takeBytes())));
        return (response, response.payload?.decode());
      }
    }
    throw const FormatException('the connection closed before an answer');
  }
}
