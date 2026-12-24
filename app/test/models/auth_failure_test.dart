import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/models/auth_failure.dart';

void main() {
  test('an answer that only a new token fixes', () {
    for (final message in [
      'HTTP 401 Bad credentials',
      'HTTP 403 Forbidden',
      "account 'work': GitLab rejected the access token (401): expired, revoked, or wrong instance",
      'status 403',
      'UNAUTHORIZED',
      'bad credentials',
      'Authentication failed',
    ]) {
      expect(looksLikeAuthFailure(message), isTrue, reason: message);
    }
  });

  test('an answer that has another cause', () {
    for (final message in [
      '',
      'connection refused',
      'timed out fetching registration token',
      'cannot reach 10.0.0.1:14031',
      'HTTP 403 rate limit exceeded',
      '401 Rate Limit',
      'job 4012 failed',
      'disk pressure: 25 GB free, a new docker instance needs 10 GB + 20 GB reserve — holding spawns',
    ]) {
      expect(looksLikeAuthFailure(message), isFalse, reason: message);
    }
  });
}
