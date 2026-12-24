import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../components/app_card.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import 'pane_frame.dart';
import 'video_sheet.dart';
import 'workflow_sheet.dart';

/// Tools for the user's own repositories: try a workflow before it is pushed, and make a video.
class ToolsPane extends StatelessWidget {
  /// Creates the pane.
  const ToolsPane(this.frame, {super.key});

  /// The page around it.
  final PaneFrame frame;

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics.tools;
    return frame.cards(
      context,
      columns: [
        [
          AppCard(
            widthClass: frame.widthClass,
            title: t.workflowTitle,
            subtitle: t.workflowSubtitle,
            children: [
              const SizedBox(height: 10),
              AppButton(t.chooseWorkflow, onPressed: () => showSheet<void>(context, (_) => const WorkflowSheet())),
            ],
          ),
        ],
        [
          AppCard(
            widthClass: frame.widthClass,
            title: t.videoTitle,
            subtitle: t.videoSubtitle,
            children: [
              const SizedBox(height: 10),
              AppButton(t.makeVideo, onPressed: () => showSheet<void>(context, (_) => const VideoSheet())),
              Note(t.videoHint),
            ],
          ),
        ],
      ],
    );
  }
}
