import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/i18n/translations.g.dart';

/// Every text of the Swift app, with its placeholders alike.
Set<String> _swiftTexts() {
  final catalog = jsonDecode(File('../Sources/kinhin-app/Resources/Localizable.xcstrings').readAsStringSync()) as Map;
  return {for (final text in (catalog['strings'] as Map).keys) _shape(text as String)};
}

String _shape(String text) => text.replaceAll(RegExp(r'%(\d+\$)?(@|lld)'), '%');

void main() {
  test('what warns of less isolation, or asks for it, has the words of the Swift app', () {
    final t = AppLocale.en.buildSync();
    final isolation = t.isolation;
    final texts = [
      isolation.banner.ownUserAllowed,
      isolation.ownUser.text,
      isolation.accounts.refused,
      isolation.accounts.trust,
      isolation.runners.strictShared,
      isolation.users.missingBanner,
      isolation.users.brokenBanner,
      isolation.host.warning,
      isolation.host.refused(route: '%'),
      isolation.engine.missing,
      t.runtimesPage.addRoute.consentMac,
      t.runtimesPage.addRoute.problem.consentMac,
      t.tasks.form.consent,
      t.tasks.form.noneWarning,
      t.tasks.form.sandboxUserHelp,
      t.settings.sandbox.confirmTitle,
      t.settings.sandbox.confirmMessage,
      t.settings.reset.sandboxToo.title,
      t.settings.reset.sandboxToo.message,
      t.settings.reset.sandboxToo.confirm,
      t.settings.daemon.confirmMessage,
    ];
    final swift = _swiftTexts();
    expect([
      for (final text in texts)
        if (!swift.contains(_shape(text))) text,
    ], isEmpty);
  });
}
