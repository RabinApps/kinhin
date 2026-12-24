import 'package:kinhin_schema/kinhin_schema.dart';

import '../schema/config_file.dart';
import 'config_values.dart';

/// One webhook of `alerts:`.
final class Webhook {
  const Webhook._(this._entry, {required this.name, required this.minSeverity});

  final ConfigAlertsWebhook _entry;

  /// Its name, which no other webhook has.
  final String name;

  /// The least severe problem it receives, its own or the one for all webhooks.
  final ConfigAlertsMinSeverity minSeverity;

  /// The least severe problem it receives; null when it follows the one for all webhooks.
  ConfigAlertsMinSeverity? get ownMinSeverity => _entry.minSeverity;

  /// The shape of the message.
  ConfigAlertsWebhookFormat get format => _entry.format ?? ConfigAlertsWebhookFormat.generic;

  /// The kinds of problems it receives, in the order of the list; null for all of them.
  List<ConfigAlertsWebhookEvent>? get events => _entry.events == null ? null : _inOrder(_entry.events!.toSet());

  /// Where its token is stored; null when it has none.
  String? get account => _entry.headersKeychain?.value.toString();

  /// Where it sends to: `https://hooks.slack.com`. The rest of the address is often a secret, so nothing shows it.
  String get endpoint => switch (Uri.tryParse(_entry.url ?? '')) {
    Uri(:final scheme, :final host) when host.isNotEmpty => '$scheme://$host',
    _ => '?',
  };
}

/// What a sheet for a webhook has in its fields.
final class WebhookDraft {
  /// The fields of a new webhook, or of [webhook].
  WebhookDraft([Webhook? webhook])
    : original = webhook?.name,
      name = webhook?.name ?? '',
      format = webhook?.format ?? ConfigAlertsWebhookFormat.generic,
      minSeverity = webhook?.ownMinSeverity,
      allEvents = webhook?.events == null,
      events = {...webhook?.events ?? ConfigAlertsWebhookEvent.known};

  /// The name of the webhook that is edited; null for a new one.
  final String? original;

  /// The name.
  String name;

  /// The address. Empty while editing keeps the one in the file, which the sheet never shows.
  String url = '';

  /// The shape of the message.
  ConfigAlertsWebhookFormat format;

  /// A new token. Empty keeps the stored one, if there is one.
  String token = '';

  /// The least severe problem to send; null for the setting of all webhooks.
  ConfigAlertsMinSeverity? minSeverity;

  /// Whether it receives every kind of problem.
  bool allEvents;

  /// The kinds it receives when that is not all of them.
  final Set<ConfigAlertsWebhookEvent> events;

  /// Whether it would receive nothing.
  bool get lacksEvents => !allEvents && events.isEmpty;
}

/// `alerts:` of `config.yaml`, and the edits that change it. The daemon checks the result.
final class AlertSettings {
  /// Reads [config].
  factory AlertSettings(Config config) {
    final alerts = config.alerts;
    Webhook webhook(ConfigAlertsWebhook entry) => Webhook._(
      entry,
      // The single `webhook:` of an older file has no name, and the daemon calls it this.
      name: entry.name?.value.toString() ?? 'default',
      minSeverity: entry.minSeverity ?? alerts?.minSeverity ?? ConfigAlertsMinSeverity.warning,
    );
    return AlertSettings._(isOn(alerts?.enabled), [
      if (alerts?.webhook case final entry? when entry.url != null) webhook(entry),
      for (final entry in alerts?.webhooks ?? const <ConfigAlertsWebhook>[]) webhook(entry),
    ]);
  }

  const AlertSettings._(this.enabled, this.webhooks);

  /// Whether kinhin sends anything.
  final bool enabled;

  /// Where to, in the order of the file.
  final List<Webhook> webhooks;

  /// Turns all alerts on or off.
  static ConfigEdit enable({required bool on}) => SetValues({'alerts.enabled': on});

  /// Removes the webhook [name].
  static ConfigEdit remove(String name) => RemoveEntry(ConfigList.webhooks, name);

  /// Writes [draft], and says under which account its token goes; null when none was typed. An address that was not typed
  /// is not sent: the app only knows it with its secret cut out.
  (List<ConfigEdit>, {String? account}) save(WebhookDraft draft) {
    final existing = webhooks.where((webhook) => webhook.name == draft.original).firstOrNull;
    final name = draft.name.trim();
    final url = draft.url.trim();
    final account = draft.token.trim().isEmpty ? null : existing?.account ?? _freeAccount(name);
    final events = draft.allEvents ? null : [for (final event in _inOrder(draft.events)) event.raw];
    if (existing == null) {
      final values = {
        'url': url,
        'format': draft.format.raw,
        'min_severity': ?draft.minSeverity?.raw,
        'events': ?events,
        'headers_keychain': ?account,
      };
      return ([AddEntry(ConfigList.webhooks, name, values)], account: account);
    }
    final newName = name == existing.name ? null : name;
    final values = {
      if (url.isNotEmpty) 'url': url,
      if (draft.format != existing.format) 'format': draft.format.raw,
      if (draft.minSeverity != existing.ownMinSeverity) 'min_severity': draft.minSeverity?.raw,
      if ('$events' != '${existing.events?.map((event) => event.raw).toList()}') 'events': events,
      if (account != existing.account) 'headers_keychain': ?account,
    };
    return (
      [
        if (values.isNotEmpty || newName != null)
          UpdateEntry(ConfigList.webhooks, existing.name, values, newName: newName),
      ],
      account: account,
    );
  }

  /// An account that no webhook reads its token from. A renamed webhook keeps its old account, so the name alone is not
  /// enough: a new webhook of that name would overwrite the token.
  String _freeAccount(String name) {
    final taken = {for (final webhook in webhooks) webhook.account};
    var account = name;
    for (var suffix = 2; taken.contains(account); suffix++) {
      account = '$name-$suffix';
    }
    return account;
  }
}

/// The kinds in the order of the documentation, and after them those this version does not know.
List<ConfigAlertsWebhookEvent> _inOrder(Set<ConfigAlertsWebhookEvent> events) => [
  ...ConfigAlertsWebhookEvent.known.where(events.contains),
  ...events.where((event) => !event.isKnown),
];
