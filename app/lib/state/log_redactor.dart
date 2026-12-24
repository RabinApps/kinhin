import 'dart:convert';

/// What stands in the log for a credential.
const _mask = '[REDACTED]';

/// Keeps credentials out of the log: tokens by their shape, and the ones the user typed by their value. The rules are
/// those of `LogRedactor` in the Swift app, in its order; a test compares the two.
final class LogRedactor {
  final Set<String> _secrets = {};

  /// Anything shorter would mangle ordinary text.
  static const _shortest = 8;

  /// Stands for a known secret while the rules run, so that they still see a value there. Nothing else says this.
  static const _marker = '90142637185023641708253614072531';

  /// Hides [secret] from now on, also in the forms in which a server repeats it.
  void hide(String secret) {
    final value = secret.trim();
    if (value.length < _shortest) return;
    _secrets.addAll([value, ..._encoded(value), ..._insideBase64(value)].where((form) => form.length >= _shortest));
  }

  /// [text] without its credentials.
  String redact(String text) {
    var result = _markSecrets(text);
    for (final rule in credentialShapes) {
      result = result.replaceAllMapped(rule, (match) {
        final before = match.groupCount > 0 ? match[1]! : '';
        final after = match.groupCount > 1 ? match[2]! : '';
        return '$before$_mask$after';
      });
    }
    return result.replaceAll(_marker, _mask);
  }

  /// Secrets that overlap become one mark, so that no piece of either is left.
  String _markSecrets(String text) {
    final found = [
      for (final secret in _secrets)
        for (var at = text.indexOf(secret); at >= 0; at = text.indexOf(secret, at + 1)) (at, at + secret.length),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final result = StringBuffer();
    var end = 0;
    for (final (from, to) in found) {
      if (from >= end) result.write('${text.substring(end, from)}$_marker');
      if (to > end) end = to;
    }
    return '$result${text.substring(end)}';
  }

  /// Percent-encoded, with the digits in capitals or not, and only as far as a query needs it.
  static Iterable<String> _encoded(String secret) {
    final usual = Uri.encodeComponent(secret);
    final strict = usual.replaceAllMapped(
      RegExp("[!*'()]"),
      (match) => '%${match[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}',
    );
    return [
      usual,
      strict,
      strict.replaceAllMapped(RegExp('%[0-9A-F]{2}'), (match) => match[0]!.toLowerCase()),
      Uri.encodeFull(secret),
    ];
  }

  /// In a `Basic user:token` header the user before the token shifts it by 0, 1 or 2 bytes against base64's groups of
  /// 3. For each shift, these are the characters that depend on the token alone.
  static Iterable<String> _insideBase64(String secret) sync* {
    for (var shift = 0; shift < 3; shift++) {
      final bytes = [...List.filled(shift, 0), ...utf8.encode(secret)];
      final core = base64.encode(bytes).substring((shift * 8 + 5) ~/ 6, bytes.length * 8 ~/ 6);
      yield core;
      yield core.replaceAll('+', '-').replaceAll('/', '_');
    }
  }
}

/// The shapes of credentials. What the first group matches stays before the mask, and the second after it.
final List<RegExp> credentialShapes = [
  RegExp(
    r'-----BEGIN [A-Z0-9 ]{0,30}PRIVATE KEY(?: BLOCK)?-----.*?(?:-----END [A-Z0-9 ]{0,30}PRIVATE KEY(?: BLOCK)?-----|$)',
    dotAll: true,
  ),
  RegExp(r'''(https?://hooks\.slack\.com/(?:services|workflows|triggers)/)[^\s'"<>)]+''', caseSensitive: false),
  RegExp(
    r'''(https?://(?:[a-z0-9-]+\.)?discord(?:app)?\.com/api(?:/v\d+)?/webhooks/)[^\s'"<>)]+''',
    caseSensitive: false,
  ),
  RegExp(r'''(https?://[^\s'"<>/]+/(?:[^\s'"<>]{0,200}?/)?webhooks?[a-z0-9]*/)[^\s'"<>)]+''', caseSensitive: false),
  RegExp(
    r'''(https?://(?:ntfy\.sh|webhook\.site|hc-ping\.com|hooks\.zapier\.com|hooks\.airtable\.com)/)[^\s'"<>?#)]+''',
    caseSensitive: false,
  ),
  RegExp(r'''(api\.telegram\.org/bot)[^/\s'"]+''', caseSensitive: false),
  RegExp(r'''([?&](?:sig|signature|auth)=)[^&\s'"<>]+''', caseSensitive: false),
  RegExp(r'\beyJ[A-Za-z0-9_-]{5,}\.eyJ[A-Za-z0-9_-]{5,}(?:\.[A-Za-z0-9_-]+)?'),
  RegExp(r'\b(?:AKIA|ASIA)[0-9A-Z]{16}\b'),
  RegExp(r'\bsk-[A-Za-z0-9_-]{20,}'),
  RegExp(r'\b[sr]k_(?:live|test)_[A-Za-z0-9]{16,}'),
  RegExp(r'\bnpm_[A-Za-z0-9]{30,}'),
  RegExp(r'\bxox[abposr]-[A-Za-z0-9-]{10,}'),
  RegExp(r'\bgh[pousr]_[A-Za-z0-9]{20,}'),
  RegExp(r'\bgithub_pat_[A-Za-z0-9_]{20,}'),
  RegExp(r'\bgl(?:pat|rt|cbt|ptt|oas)-[A-Za-z0-9_-]{10,}'),
  RegExp(r'\bAT(?:CTT|ATT)[A-Za-z0-9_=.-]{20,}'),
  RegExp(r'\bbkua_[A-Za-z0-9]{20,}'),
  RegExp(r'''(private-token:?\s*)[^\s'"]+''', caseSensitive: false),
  RegExp(r'''(authorization["']?[:=]?\s*["']?(?:token|bearer|basic)(?:\s|%20|\+)+)[^\s'"]+''', caseSensitive: false),
  RegExp(r'''(--(?:token|pat|password)[\s=]+)(?:'[^']*'|"[^"]*"|[^\s'"]+)''', caseSensitive: false),
  RegExp(r'\b(bearer(?:\s|%20|\+)+)[A-Za-z0-9._~+/=%-]{16,}', caseSensitive: false),
  RegExp(r'\bATBB[A-Za-z0-9]{20,}'),
  RegExp(r'\bGR1[0-9a-f]{20,}'),
  RegExp(r'(://[^/\s:@]{1,128}:)(?!\d+(?:/|$|\s))(?:(?!://)[^@\s]){1,1024}(@)'),
  RegExp(
    r'''((?:\b|(?<=[A-Za-z0-9][_-]))(?:access_?token|api[_-]?key|password|secret_?(?:access_?)?key|secret|token|pat)["']?\s*[=:]\s*)(?:'[^']*'|"[^"]*"|[^\s,;'"}]+)''',
    caseSensitive: false,
  ),
];
