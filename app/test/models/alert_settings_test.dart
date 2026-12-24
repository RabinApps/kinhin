import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_config_client.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/models/alert_settings.dart';
import 'package:kinhin_app/models/config_values.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/plain_edits.dart';

void main() {
  late FakeConfigClient file;
  setUp(() => file = FakeConfigClient(FakeConnection()));

  Future<AlertSettings> read() async => AlertSettings((await file.read()).config!);
  Future<void> apply(List<ConfigEdit> edits) async => file.edit((await file.read()).revision, edits);
  Future<Map<String, Object?>?> alerts() async =>
      (await file.read()).config!.toJson()['alerts'] == null ? null : (await file.read()).config!.alerts!.toJson();

  test('YAML has words for a switch', () {
    expect([isOn(null), isOn(null, otherwise: true)], [false, true]);
    expect([isOn(const Toggle.ofBool(true)), isOn(const Toggle.ofBool(false))], [true, false]);
    expect([isOn(const Toggle.ofText('Yes')), isOn(const Toggle.ofText('off'))], [true, false]);
  });

  test('starts off and empty, and a new webhook makes the section', () async {
    file.settings = {'version': 1};
    expect(((await read()).enabled, (await read()).webhooks.length), (false, 0));
    final (edits, :account) = (await read()).save(
      WebhookDraft()
        ..name = ' ops '
        ..url = ' https://hooks.example.com/secret ',
    );
    await apply([...edits, AlertSettings.enable(on: true)]);
    final now = await read();
    expect((now.enabled, account), (true, null));
    expect((now.webhooks.single.name, now.webhooks.single.endpoint), ('ops', 'https://hooks.example.com'));
    expect((now.webhooks.single.events, now.webhooks.single.minSeverity.raw), (null, 'warning'));
  });

  test('an edit keeps the address and the keys that the sheet does not show', () async {
    file.settings = {
      'version': 1,
      'alerts': {
        'min_severity': 'critical',
        'webhooks': [
          {'name': 'a', 'url': 'https://a.example.com/1'},
          {
            'name': 'b',
            'url': 'https://b.example.com/2',
            'format': 'slack',
            'events': ['queue', 'from-the-future', 'disk'],
            'headers_keychain': 'old',
            'notify_on_resolve': false,
          },
        ],
      },
    };
    final webhook = (await read()).webhooks.last;
    expect([for (final event in webhook.events!) event.raw], ['disk', 'queue', 'from-the-future']);
    expect((webhook.minSeverity.raw, webhook.ownMinSeverity), ('critical', null));
    final draft = WebhookDraft(webhook);
    expect((draft.url, draft.token, draft.allEvents, draft.lacksEvents), ('', '', false, false));
    draft
      ..name = 'c'
      ..minSeverity = ConfigAlertsMinSeverity.warning
      ..token = 'secret'
      ..allEvents = true;
    final (edits, :account) = (await read()).save(draft);
    expect(account, 'old');
    await apply(edits);
    final now = await read();
    expect([for (final webhook in now.webhooks) webhook.name], ['a', 'c']);
    final entry = (await alerts())!['webhooks']! as List;
    expect((entry.last as ConfigAlertsWebhook).toJson(), {
      'name': 'c',
      'url': 'https://b.example.com/2',
      'format': 'slack',
      'min_severity': 'warning',
      'headers_keychain': 'old',
      'notify_on_resolve': false,
    });
    await apply([AlertSettings.remove('a')]);
    expect((await read()).webhooks.single.name, 'c');
  });

  test('only what was changed is sent, and never the address that the daemon hid', () async {
    file.settings = {
      'version': 1,
      'alerts': {
        'webhooks': [
          {
            'name': 'a',
            'url': 'https://hooks.example.com/[REDACTED]',
            'format': 'slack',
            'events': ['queue', 'disk'],
            'headers_keychain': 'a',
          },
        ],
      },
    };
    final alerts = await read();
    final webhook = alerts.webhooks.single;
    expect(webhook.endpoint, 'https://hooks.example.com');
    expect(alerts.save(WebhookDraft(webhook)).$1, isEmpty);
    final (edits, :account) = alerts.save(WebhookDraft(webhook)..token = 'secret');
    expect((edits.length, account), (0, 'a'), reason: 'only the stored token changes');
    final draft = WebhookDraft(webhook)
      ..format = ConfigAlertsWebhookFormat.discord
      ..events.removeWhere((event) => event.raw == 'queue');
    expect(plainEdits(alerts.save(draft).$1), [
      [
        'update',
        'webhooks',
        'a',
        {
          'format': 'discord',
          'events': ['disk'],
        },
      ],
    ]);
    draft.url = 'https://new.example.com';
    await apply(alerts.save(draft).$1);
    expect((await read()).webhooks.single.endpoint, 'https://new.example.com');
  });

  test('the single webhook of an older file moves to the list with a new name', () async {
    const old = {
      'webhook': {'url': 'not an address'},
    };
    file.settings = {'version': 1, 'alerts': old};
    final before = await read();
    final webhook = before.webhooks.single;
    expect((webhook.name, webhook.endpoint), ('default', '?'));
    await apply(before.save(WebhookDraft(webhook)..minSeverity = ConfigAlertsMinSeverity.critical).$1);
    expect((await alerts())!['webhooks'], isNull, reason: 'it can stay where it is');
    await apply(before.save(WebhookDraft(webhook)..name = 'first').$1);
    expect([for (final webhook in (await read()).webhooks) webhook.name], ['first']);
    expect((await alerts())!.containsKey('webhook'), isFalse);
    file.settings = {'version': 1, 'alerts': old};
    await apply([AlertSettings.remove('default')]);
    expect((await read()).webhooks, isEmpty);
  });

  test('a new webhook never takes the token of another one', () async {
    file.settings = {
      'version': 1,
      'alerts': {
        'webhooks': [
          {'name': 'renamed', 'url': 'https://a.example.com', 'headers_keychain': 'ops'},
          {'name': 'other', 'url': 'https://b.example.com', 'headers_keychain': 'ops-2'},
        ],
      },
    };
    final (_, :account) = (await read()).save(
      WebhookDraft()
        ..name = 'ops'
        ..token = 'secret',
    );
    expect(account, 'ops-3');
  });

  test('a webhook without a kind of problem receives nothing', () {
    final draft = WebhookDraft()..events.clear();
    expect(draft.lacksEvents, isFalse);
    expect((draft..allEvents = false).lacksEvents, isTrue);
  });
}
