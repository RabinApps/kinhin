import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_config_client.dart';
import 'package:kinhin_app/client/fake/fake_connection.dart';
import 'package:kinhin_app/models/alert_settings.dart';
import 'package:kinhin_app/models/config_values.dart';
import 'package:kinhin_app/schema/config_file.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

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
    await apply([...edits, ...AlertSettings.enable(on: true)]);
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
    await apply(now.remove('a'));
    expect((await read()).webhooks.single.name, 'c');
  });

  test('the single webhook of an older file moves to the list when it is saved', () async {
    file.settings = {
      'version': 1,
      'alerts': {
        'webhook': {'url': 'not an address'},
        'webhooks': [
          {'url': 'https://b.example.com'},
        ],
      },
    };
    final before = await read();
    expect(
      [for (final webhook in before.webhooks) (webhook.name, webhook.endpoint)],
      [('default', '?'), ('default', 'https://b.example.com')],
    );
    await apply(before.save(WebhookDraft(before.webhooks.first)..name = 'first').$1);
    expect([for (final webhook in (await read()).webhooks) webhook.name], ['default', 'first']);
    expect((await alerts())!.containsKey('webhook'), isFalse);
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
