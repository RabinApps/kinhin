import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/rpc/support_directory.dart';

void main() {
  String socket(HostOs os, Map<String, String> environment) =>
      daemonSocketPath(os: os, environment: environment, workingDirectory: os == HostOs.windows ? r'C:\work' : '/work');

  test('names the system, and takes an unknown one for Linux', () {
    expect(HostOs.named('macos'), HostOs.macos);
    expect(HostOs.named('windows'), HostOs.windows);
    expect(HostOs.named('linux'), HostOs.linux);
    expect(HostOs.named('freebsd'), HostOs.linux);
  });

  test('macOS uses Application Support', () {
    expect(socket(HostOs.macos, {'HOME': '/Users/a'}), '/Users/a/Library/Application Support/Kinhin/daemon.sock');
  });

  test('Linux uses an absolute XDG_DATA_HOME, else ~/.local/share', () {
    const home = {'HOME': '/home/a'};
    expect(socket(HostOs.linux, home), '/home/a/.local/share/Kinhin/daemon.sock');
    expect(socket(HostOs.linux, {...home, 'XDG_DATA_HOME': '/data'}), '/data/Kinhin/daemon.sock');
    expect(socket(HostOs.linux, {...home, 'XDG_DATA_HOME': 'data'}), '/home/a/.local/share/Kinhin/daemon.sock');
    expect(socket(HostOs.linux, {...home, 'XDG_DATA_HOME': ''}), '/home/a/.local/share/Kinhin/daemon.sock');
  });

  test('Windows uses LOCALAPPDATA, else AppData in the profile', () {
    expect(socket(HostOs.windows, {'LOCALAPPDATA': r'D:\Local'}), r'D:\Local\Kinhin\daemon.sock');
    expect(socket(HostOs.windows, {'USERPROFILE': r'C:\Users\a'}), r'C:\Users\a\AppData\Local\Kinhin\daemon.sock');
  });

  test('KINHIN_SUPPORT_DIR wins, and counts from the working directory when it is relative', () {
    expect(socket(HostOs.linux, {'HOME': '/home/a', 'KINHIN_SUPPORT_DIR': '/s'}), '/s/daemon.sock');
    expect(socket(HostOs.linux, {'HOME': '/home/a', 'KINHIN_SUPPORT_DIR': 's'}), '/work/s/daemon.sock');
    expect(socket(HostOs.windows, {'KINHIN_SUPPORT_DIR': 's'}), r'C:\work\s\daemon.sock');
    expect(socket(HostOs.macos, {'HOME': '/U', 'KINHIN_SUPPORT_DIR': ''}), contains('Application Support'));
  });

  test('the socket is in the support directory', () {
    expect(
      supportDirectory(os: HostOs.linux, environment: {'HOME': '/home/a'}, workingDirectory: '/'),
      '/home/a/.local/share/Kinhin',
    );
  });
}
