import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/install_source.dart';

void main() {
  test('the path tells who installed it, when anybody did', () {
    for (final (path, source) in [
      ('/usr/local/bin/kinhin', null),
      ('/opt/homebrew/Cellar/kinhin-cli/1.0/bin/kinhin', 'brew formula'),
      ('/usr/local/lib/node_modules/@kinhin/cli/bin/kinhin', 'npm'),
      ('/usr/local/lib/node_modules/kinhin-cli/bin/kinhin', 'npm'),
      ('/usr/local/lib/node_modules/other/bin/kinhin', null),
      ('/work/node_modules/x/lib/node_modules/@kinhin/cli/bin/kinhin', null),
      ('/home/me/lib/node_modules/.pnpm/x/@kinhin/cli/bin/kinhin', null),
      ('/home/me/.kinhin/kinhin/versions/1.2.0/kinhin', 'managed CLI'),
      ('/home/me/kinhin/versions/kinhin', null),
    ]) {
      expect(installerOf(path), source, reason: path);
    }
  });
}
