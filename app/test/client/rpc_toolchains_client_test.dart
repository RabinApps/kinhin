import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/rpc_toolchains_client.dart';
import 'package:kinhin_app/rpc/rpc_failure.dart';
import 'package:kinhin_schema/kinhin_schema.dart';

import '../support/recorded_daemon.dart';

void main() {
  test('reads the overview, and waits long enough for the forges', () async {
    final daemon = RecordedDaemon.of({
      'toolchains_overview': {
        'payload': {
          'projectImages': true,
          'repos': [
            {
              'pattern': 'acme/web',
              'source': 'project',
              'specs': ['node@22'],
              'brew': <String>[],
              'stacks': <String>[],
              'shareCache': false,
              'baseImage': 'base',
              'images': [
                {'name': 'base-p1', 'contents': 'node@22', 'state': 'building'},
              ],
            },
          ],
          'repoFileImages': <Object>[],
          'baseImages': <Object>[],
          'catalog': <Object>[],
        },
      },
      'toolchains_inspect': {
        'payload': {'repos': <Object>[]},
      },
    });
    final client = RpcToolchainsClient(daemon);
    final overview = await client.overview();
    expect(overview.repos.single.images.single.state, ToolchainsImageState.building);
    expect(await client.inspectRepos(), isEmpty);
    expect(daemon.lastDeadline, greaterThan(const Duration(seconds: 100)));
    daemon.answers['toolchains_overview'] = {'payload': <String, Object?>{}};
    expect(client.overview(), throwsA(isA<UnreadableAnswer>()));
  });
}
