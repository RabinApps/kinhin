import 'package:flutter_test/flutter_test.dart';

import '../../tool/translations_to_review.dart';

/// The plural forms that slang asks a text for, by language.
const _forms = {
  'ar': {'zero', 'one', 'two', 'few', 'many', 'other'},
  'de': {'one', 'other'},
  'es': {'one', 'many', 'other'},
  'fr': {'one', 'many', 'other'},
  'he': {'one', 'two', 'many', 'other'},
  'it': {'one', 'many', 'other'},
  'ja': {'other'},
};

/// Names, units and the words of a forge's own pages. They are the same in every language.
const _names = {
  ...{'access', 'Agent', 'All', 'API', 'Apple', 'B', 'CLI', 'Command', 'container', 'CPU', 'Daemon', 'Docker', 'GB'},
  ...{'Go', 'Homebrew', 'HTTPS', 'Info', 'JavaScript', 'KB', 'kinhin', 'Line', 'Linux', 'macOS', 'MB', 'Node'},
  ...{'org-slug/cluster', 'Organization', 'RAM', 'repo', 'repositories', 'Repository', 'REST', 'Scope', 'scopes'},
  ...{'amd64', 'Stacks', 'Tart', 'tart', 'Toolchains', 'TTL', 'uid', 'URL', 'vCPU', 'VM', 'VMs', 'Windows', 'Xcode'},
};

/// The words that a language writes as English does. A text of nothing but these and [_names] may equal the English one.
const _alike = {
  'ar': {'agent', 'Boot', 'name', 'pool', 'Tools', 'Warnings'},
  'de': {
    ...{'Accounts', 'Benchmarks', 'Boot', 'Cloud', 'Container', 'CPUs', 'Exit', 'Feedback', 'Forge', 'Format', 'h'},
    ...{'Host', 'Image', 'in', 'Installation', 'Isolation', 'Job', 'Kernel', 'Labels', 'latest', 'live', 'Logs'},
    ...{'min', 'Name', 'OK', 'optional', 'Pause', 'Pipeline', 'Pools', 'Repos', 'Route', 'Runner', 'Runtime'},
    ...{'Runtimes', 's', 'Sandbox', 'Secret', 'Setup', 'Status', 'Token', 'Tool', 'Tools', 'Updates', 'Video'},
    ...{'Volumes', 'Workflow', 'Workload'},
  },
  'es': {
    ...{'Benchmarks', 'Experimental', 'h', 'Host', 'Kernel', 'latest', 'manual', 'min', 'No', 'OK', 'Pipeline'},
    ...{'pool', 'Pools', 'Runner', 'runner', 'runners', 's', 'Sandbox', 'Token', 'Video', 'Workflow', 'workflow'},
  },
  'fr': {
    ...{'Architecture', 'Benchmarks', 'cap', 'Cloud', 'Forge', 'Format', 'h', 'Image', 'Installation', 'instance'},
    ...{
      'Instances',
      'instances',
      'Isolation',
      'Job',
      'Labels',
      'min',
      'OK',
      'Pause',
      'Pipeline',
      'pool',
      'Pools',
      'Route',
    },
    ...{'Routes', 'Runner', 'runner', 'runners', 'Runtimes', 's', 'Secret', 'Secrets', 'Volumes', 'Workflow'},
    ...{'workflow'},
  },
  'he': {
    ...{'brew', 'Forge', 'Host', 'install', 'latest', 'Pipeline', 'pool', 'Pools', 'runner', 'runners', 'Setup'},
    ...{'Tools', 'workflow', 'Workflow'},
  },
  'it': {
    ...{'account', 'Casual', 'Cloud', 'Feedback', 'Forge', 'h', 'Host', 'in', 'Job', 'Kernel', 'Log', 'min', 'No'},
    ...{'OK', 'On', 'Pipeline', 'pool', 'Reset', 'Runner', 'runner', 'Runtime', 's', 'Sandbox', 'Timeout'},
    ...{'timeout', 'Token', 'Tools', 'Video', 'Workflow', 'workflow'},
  },
  'ja': {'brew', 'install', 'OK'},
};

/// What warns of less isolation or of a loss, or asks for consent to it. No language may show these in English.
const _safety = [
  'diagnostics.checks.isolationRefused',
  'diagnostics.healing',
  'diagnostics.posture.sharedGuestsDetail',
  'diagnostics.posture.softnetOff',
  'fleet.lane.hostWarning',
  'isolation.accounts.refused',
  'isolation.accounts.trust',
  'isolation.banner',
  'isolation.engine.missing',
  'isolation.engine.notReady',
  'isolation.host',
  'isolation.levels.none',
  'isolation.levels.sandboxed.kernel',
  'isolation.levels.sandboxed.kernelMachine',
  'isolation.ownUser.text',
  'isolation.reach',
  'isolation.runners.help',
  'isolation.runners.shared',
  'isolation.runners.strictShared',
  'isolation.users.brokenBanner',
  'isolation.users.missingBanner',
  'isolation.users.unknown',
  'runtimesPage.addRoute.consentMac',
  'runtimesPage.addRoute.consentOther',
  'runtimesPage.addRoute.problem',
  'runtimesPage.docker.windowsNotice',
  'runtimesPage.host',
  'settings.daemon.confirmMessage',
  'settings.reset',
  'settings.sandbox',
  'tasks.form.consent',
  'tasks.form.noneWarning',
  'tasks.form.noneWarningOther',
  'tasks.form.problems.noConsent',
  'tasks.form.sandboxUserHelp',
  'tasks.form.sandboxYouHelp',
  'tasks.form.secretEnvNone',
  'tasks.form.secretEnvOther',
];

final _hole = RegExp(r'\{(\w+)\}');
final _code = RegExp('`[^`]*`');

/// What a translation has to keep as it is: commands, files and settings.
final _literal = RegExp(
  r'https?://[^\s)]+[^\s).,]|config\.yaml|\.kinhin/config\.yml|~/\.ssh|_kinhinsb\*|isolation strict|isolation: none|'
  r'kinhin (doctor|daemon install|sandbox setup)|[a-z]+_[a-z_]+|\.gitconfig|sudoers',
);

Set<String> _matches(RegExp pattern, String text) => {for (final match in pattern.allMatches(text)) match[0]!};

/// The key without its plural form, and that form.
(String, String?) _split(String key) {
  final dot = key.lastIndexOf('.');
  final form = key.substring(dot + 1);
  return _forms['ar']!.contains(form) ? (key.substring(0, dot), form) : (key, null);
}

void main() {
  final english = readTexts('en');
  // A text called `other` is a plural form only where its group has nothing beside such forms.
  final plurals = {
    for (final key in english.keys)
      if (_split(key) case (final group, 'other')
          when !english.keys.any((other) => other.startsWith('$group.') && _split(other).$1 != group))
        group,
  };

  for (final locale in locales) {
    group(locale, () {
      final texts = readTexts(locale);

      /// The English text of [key], for a plural form that of `other`.
      String source(String key) {
        final (group, form) = _split(key);
        return plurals.contains(group) && form != 'other' ? english['$group.other']! : english[key]!;
      }

      test('has every text, no other, and every plural form', () {
        expect(texts.keys.toSet(), {
          for (final key in english.keys)
            if (_split(key) case (final group, _) when plurals.contains(group))
              for (final form in _forms[locale]!) '$group.$form'
            else
              key,
        });
      });

      test('keeps placeholders, commands and names of settings', () {
        expect([
          for (final MapEntry(:key, :value) in texts.entries)
            if (source(key) case final text)
              if (!_sameHoles(text, value, _split(key).$2) ||
                  !_matches(_code, value).containsAll(_matches(_code, text)) ||
                  '`'.allMatches(value).length != '`'.allMatches(text).length ||
                  !_matches(_literal, text).every(value.contains))
                '$key: $value',
        ], isEmpty);
      });

      test('has no text in English by mistake', () {
        final words = {..._names, ..._alike[locale]!};
        final word = RegExp(r'[A-Za-z][\w./-]*');
        String bare(String text) => text.replaceAll(RegExp(r'https?://\S+|\{\w+\}'), '');
        expect([
          for (final MapEntry(:key, :value) in texts.entries)
            if (value.trim().isEmpty || value == english[key] && !words.containsAll(_matches(word, bare(value))))
              '$key: $value',
        ], isEmpty);
      });

      test('says in its own words what a person agrees to or loses', () {
        for (final part in _safety) {
          final keys = [
            for (final key in english.keys)
              if (key == part || key.startsWith('$part.')) key,
          ];
          expect(keys, isNotEmpty, reason: part);
          for (final key in keys) {
            expect(texts[key], isNotNull, reason: key);
            // A sentence. One or two words, such as "Host" or "Reset", can be alike.
            if (english[key]!.split(' ').length > 3) expect(texts[key], isNot(english[key]), reason: key);
          }
        }
      });
    });
  }
}

/// Whether both texts have the same placeholders. A form for none, one or two may say the number in words.
bool _sameHoles(String english, String translated, String? form) {
  final wanted = _matches(_hole, english);
  final given = _matches(_hole, translated);
  final inWords = const {'zero', 'one', 'two'}.contains(form) ? const {'{n}'} : const <String>{};
  return wanted.containsAll(given) && given.union(inWords).containsAll(wanted);
}
