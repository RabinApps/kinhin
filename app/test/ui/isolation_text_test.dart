import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/i18n/translations.g.dart';
import 'package:kinhin_app/models/isolation_overview.dart';
import 'package:kinhin_app/ui/pages/isolation/isolation_text.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

void main() {
  final t = AppLocale.en.buildSync();

  test('every forge has a name, and one from a newer daemon keeps its own', () {
    const forges = ConfigAccountForge.known;
    expect({for (final forge in forges) t.isolationForge(forge)}, hasLength(forges.length));
    expect(t.isolationForge(const ConfigAccountForge('sourcehut')), 'sourcehut');
    expect(t.isolationForge(null), '');
  });

  test('says what sharing a VM leads to, and who prevents it', () {
    String? text(Map<String, Object?> config, {bool hasTart = true}) =>
        t.runnerSharingText(IsolationOverview(Config.fromJson({'runners_per_vm': 2, ...config}), hasTart: hasTart));
    expect(text(const {'runners_per_vm': 1}), isNull);
    expect(text(const {'isolation': 'shared'}), startsWith('Runners share each VM.'));
    expect(text(const {}), startsWith('Jobs share each strict macOS VM'));
    expect(text(const {}, hasTart: false), startsWith('Held at 1: strict shares only macOS VMs.'));
    expect(
      text(const {
        'accounts': [
          {'name': 'acct', 'forge': 'gitlab', 'scope': 'acme'},
        ],
      }),
      startsWith("Held at 1: acct (GitLab) can't share"),
    );
  });

  test('says why gVisor cannot be turned on', () {
    String reason(bool? installed, {bool onMac = true}) => t.gvisorReason(installed: installed, onMac: onMac);
    expect({reason(null), reason(true), reason(false), reason(false, onMac: false)}, hasLength(4));
  });

  test('names Keychain and Simulator only on a Mac', () {
    expect(t.hostSandboxBlocks(onMac: true), hasLength(5));
    expect(t.hostSandboxBlocks(onMac: false).join(), isNot(anyOf(contains('Keychain'), contains('Simulator'))));
  });

  test('every state of the sandbox users has a word', () {
    expect({for (final state in SandboxUsersState.values) t.sandboxUsersWord(state)}, hasLength(3));
  });
}
