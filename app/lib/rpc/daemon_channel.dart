import 'relay_channel.dart';
import 'rpc_channel.dart';
import 'socket_channel.dart';
import 'support_directory.dart';

/// The way to this user's daemon on [os]: straight to its socket at [path], or on Windows through the CLI at [cli].
RpcChannel daemonChannel({required HostOs os, required String path, required String? cli}) => switch (os) {
  HostOs.windows => RelayChannel(cli, path),
  HostOs.macos || HostOs.linux => SocketChannel(path),
};
