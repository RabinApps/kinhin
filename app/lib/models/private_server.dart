/// The host of [address], the `instance:` of an account, when that is plainly on this machine or a private network: a private address, any IPv6
/// address, a name without a dot or one with a local suffix. A public name that leads to such an address is not seen.
///
/// This is the daemon's own rule (`private_host` in `crates/kinhin-fleet/src/settings/network.rs`). Null is
/// the forge's own service, which is public.
String? privateHost(Object? address) {
  if (address == null) return null;
  final rest = '$address'.split('://').last;
  final host = rest.split('/').first.toLowerCase();
  // More than one colon, or a bracket, is IPv6.
  if (host.startsWith('[')) return host;
  final name = host.split(':').first;
  return _isPrivate(name) ? name : null;
}

/// Suffixes of names that no public name server knows.
const _localSuffixes = ['.localhost', '.local', '.lan', '.internal', '.home.arpa'];

final _address = RegExp(r'^(\d{1,3})\.(\d{1,3})\.\d{1,3}\.\d{1,3}$');

bool _isPrivate(String host) {
  if (_address.firstMatch(host) case final address?) {
    final second = int.parse(address[2]!);
    return switch (int.parse(address[1]!)) {
      0 || 10 || 127 || >= 224 => true,
      // The addresses that providers and Tailscale share out.
      100 => second >= 64 && second <= 127,
      169 => second == 254,
      172 => second >= 16 && second <= 31,
      192 => second == 168,
      _ => false,
    };
  }
  // `127.1` and `0x7f000001` are addresses too, and nobody writes a public one like that.
  final isOddAddress = host.split('.').last.startsWith(RegExp(r'\d'));
  return isOddAddress || !host.contains('.') || _localSuffixes.any(host.endsWith);
}
