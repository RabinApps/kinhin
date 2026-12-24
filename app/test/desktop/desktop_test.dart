import 'dart:ffi' show Abi;

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/desktop/fake_desktop.dart';
import 'package:kinhin_app/desktop/system_desktop.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

final class _Launcher extends Fake with MockPlatformInterfaceMixin implements UrlLauncherPlatform {
  final List<String> urls = [];
  bool hasApp = true;
  bool fails = false;

  @override
  Future<bool> canLaunch(String url) async => hasApp;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    if (fails) throw PlatformException(code: 'open_error');
    urls.add(url);
    return true;
  }
}

final class _Selector extends Fake with MockPlatformInterfaceMixin implements FileSelectorPlatform {
  List<XTypeGroup>? groups;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    groups = acceptedTypeGroups;
    return XFile('/a/build.yml');
  }

  @override
  Future<String?> getDirectoryPathWithOptions(FileDialogOptions options) async => '/a';

  @override
  Future<String?> getDirectoryPath({String? initialDirectory, String? confirmButtonText}) async => '/a';
}

void main() {
  test('opens links and paths through the system', () async {
    final launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    const desktop = SystemDesktop();
    expect(await desktop.openLink(Uri.parse('https://kinhin.dev')), isTrue);
    expect(await desktop.openPath('/tmp/a b'), isTrue);
    expect(launcher.urls.first, 'https://kinhin.dev');
    expect(launcher.urls.last, startsWith('file:///'));
  });

  test('says when nothing could open a target', () async {
    final launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    const desktop = SystemDesktop();
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(await desktop.openPath('/tmp/a'), isTrue);
    launcher.hasApp = false;
    expect(await desktop.openPath('/tmp/a'), isFalse);
    // Windows knows no app for a file's address, and opens it all the same.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(await desktop.openPath('/tmp/a'), isTrue);
    launcher.fails = true;
    expect(await desktop.openPath('/tmp/a'), isFalse);
  });

  test('knows the processor of the machine', () {
    expect(const SystemDesktop().architecture, Abi.current().toString().endsWith('arm64') ? 'arm64' : 'amd64');
  });

  test('chooses files of a kind, and folders', () async {
    final selector = _Selector();
    FileSelectorPlatform.instance = selector;
    const desktop = SystemDesktop();
    expect(await desktop.chooseFile(extensions: ['yml', 'yaml']), '/a/build.yml');
    expect(selector.groups!.single.extensions, ['yml', 'yaml']);
    expect(selector.groups!.single.label, '*.yml, *.yaml');
    await desktop.chooseFile();
    expect(selector.groups, isEmpty);
    expect(await desktop.chooseFolder(), '/a');
  });

  test('the fake notes what was opened', () async {
    final desktop = FakeDesktop()..choice = '/b';
    await desktop.openLink(Uri.parse('https://kinhin.dev'));
    desktop.canOpen = false;
    expect(await desktop.openPath('/b'), isFalse);
    expect(desktop.opened, ['https://kinhin.dev', '/b']);
    expect((await desktop.chooseFile(), await desktop.chooseFolder()), ('/b', '/b'));
  });
}
