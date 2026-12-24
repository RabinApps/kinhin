final _statusCode = RegExp('(?<![0-9])(401|403)(?![0-9])');

/// Whether [message], the fleet's words about an account, is an answer that only a new token fixes. The rule of
/// `looksLikeAuthFailure` in the Swift engine; change both together.
bool looksLikeAuthFailure(String message) {
  final text = message.toLowerCase();
  // A rate limit also answers 403, and fixes itself.
  if (text.contains('rate limit')) return false;
  if (const ['unauthorized', 'forbidden', 'bad credentials', 'authentication'].any(text.contains)) return true;
  // Status codes only as whole numbers: "14031" or a port is not a 401 or 403.
  return _statusCode.hasMatch(text);
}
