import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/client/fake/fake_kinhin_client.dart';
import 'package:kinhin_app/state/videos_controller.dart';
import 'package:kinhin_app/state/workflow_controller.dart';
import 'package:kinhin_app/ui/components/app_sheet.dart';
import 'package:kinhin_app/ui/pages/diagnostics/video_sheet.dart';
import 'package:kinhin_app/ui/pages/diagnostics/workflow_sheet.dart';
import 'package:kinhin_app/ui/shell/app_shell.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../support/app_driver.dart';

void main() {
  Future<void> show(WidgetTester tester, Future<void> Function(BuildContext) prepare, Widget sheet) async {
    final context = tester.element(find.byType(AppShell));
    await prepare(context);
    if (context.mounted) showSheet<void>(context, (_) => sheet).ignore();
    await tester.pumpAndSettle();
  }

  testLayout(
    'the workflow sheet',
    () => FakeKinhinClient(DemoFleet.running),
    open: (tester) => show(
      tester,
      (context) => context.read<WorkflowController>().open('/Users/me/acme/web/.github/workflows/build.yml'),
      const WorkflowSheet(),
    ),
  );

  testLayout(
    'the video sheet',
    () => FakeKinhinClient(DemoFleet.running),
    open: (tester) => show(tester, (context) async {
      final videos = context.read<VideosController>();
      await videos.open('/Users/me/acme/web');
      await videos.create('');
      await videos.searchMusic('calm');
      await videos.addMusic(videos.music!.tracks.last);
    }, const VideoSheet()),
  );
}
