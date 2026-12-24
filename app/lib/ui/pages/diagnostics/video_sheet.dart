import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../desktop/desktop.dart';
import '../../../i18n/translations.g.dart';
import '../../../schema/background_job.dart';
import '../../../schema/video_project.dart';
import '../../../state/jobs_controller.dart';
import '../../../state/videos_controller.dart';
import '../../components/app_dialog.dart';
import '../../components/app_row.dart';
import '../../components/app_sheet.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/fields.dart';
import '../../components/job_panel.dart';
import '../../components/run_action.dart';
import '../../theme/colors.dart';
import 'pane_frame.dart';

/// Makes a video of a repository, and finds music for it. A build goes on when the sheet closes.
class VideoSheet extends StatefulWidget {
  /// Creates the sheet.
  const VideoSheet({super.key});

  @override
  State<VideoSheet> createState() => _VideoSheetState();
}

class _VideoSheetState extends State<VideoSheet> {
  /// The key of the build in the [JobsController].
  static const _place = 'video';

  String _newName = '';
  String _query = '';

  VideosController get _videos => context.read<VideosController>();

  Future<void> _chooseRepository() async {
    final videos = _videos;
    final folder = await context.read<Desktop>().chooseFolder();
    if (folder == null || !mounted) return;
    await runAction(context, () => videos.open(folder), failureTitle: context.t.diagnostics.video.readFailed);
  }

  Future<void> _create() async {
    final done = await runAction(
      context,
      () => _videos.create(_newName),
      failureTitle: context.t.diagnostics.video.createFailed,
    );
    if (done && mounted) setState(() => _newName = '');
  }

  Future<void> _search() =>
      runAction(context, () => _videos.searchMusic(_query), failureTitle: context.t.diagnostics.video.searchFailed);

  Future<void> _showFolder(String folder) async {
    final t = context.t.diagnostics;
    if (await context.read<Desktop>().openPath(folder) || !mounted) return;
    await showFailure(
      context,
      title: t.video.readFailed,
      message: t.logs.notOpened(path: folder),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t.diagnostics;
    final videos = context.watch<VideosController>();
    final projects = videos.projects;
    return AppSheet(
      title: t.tools.videoTitle,
      subtitle: projects?.repository ?? t.tools.videoSubtitle,
      actions: [AppButton(context.t.common.close, onPressed: () => Navigator.pop(context))],
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppButton(
            projects == null ? t.video.chooseRepository : t.video.changeRepository,
            onPressed: videos.isBusy ? null : _chooseRepository,
          ),
        ),
        if (projects == null)
          Note(t.video.pick)
        else ...[
          ..._choice(videos, projects),
          ..._build(videos, projects),
          ..._music(videos),
        ],
        Note(t.video.hint),
      ],
    );
  }

  List<Widget> _choice(VideosController videos, VideoProjects projects) {
    final t = context.t.diagnostics.video;
    return [
      if (projects.videos.isEmpty)
        Labelled(label: t.videos, child: Note(t.none))
      else
        AppSelect<String>(
          label: t.videos,
          value: videos.video,
          options: {for (final name in projects.videos) name: name},
          onChanged: (video) => videos.video = video,
        ),
      _FieldWithButton(
        field: AppTextField(
          label: '',
          semanticLabel: t.newName,
          hint: t.newName,
          value: _newName,
          onChanged: (name) => setState(() => _newName = name),
          onSubmitted: (_) => _create(),
        ),
        button: AppButton(t.create, onPressed: videos.isBusy ? null : _create),
      ),
    ];
  }

  List<Widget> _build(VideosController videos, VideoProjects projects) {
    final t = context.t.diagnostics.video;
    final jobs = context.watch<JobsController>();
    final job = jobs[_place];
    final running = job?.isRunning ?? false;
    return [
      Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // A checkbox takes all the room there is, and Build goes beside it.
          IntrinsicWidth(
            child: AppCheckbox(t.fast, value: videos.fast, onChanged: running ? null : (fast) => videos.fast = fast),
          ),
          AppButton(
            t.build,
            kind: ButtonKind.primary,
            onPressed: running || videos.video == null
                ? null
                : () => runAction(context, () => jobs.start(_place, videos.request), failureTitle: t.buildFailed),
          ),
          if (job?.state == JobState.succeeded)
            AppButton(
              daemonOnMac(context) ? t.showMac : t.showMachine,
              onPressed: () => _showFolder(projects.outputFolder),
            ),
        ],
      ),
      const JobPanel(_place),
    ];
  }

  List<Widget> _music(VideosController videos) {
    final t = context.t.diagnostics.video;
    final music = videos.music;
    return [
      _FieldWithButton(
        field: AppTextField(
          label: t.music,
          hint: t.searchMusic,
          value: _query,
          onChanged: (query) => setState(() => _query = query),
          onSubmitted: (_) => _search(),
        ),
        button: AppButton(t.search, onPressed: videos.isBusy ? null : _search),
      ),
      if (videos.added case final added?)
        Semantics(
          liveRegion: true,
          child: SelectableText(switch (added.snippet) {
            final snippet? => t.saved(title: added.title, snippet: snippet),
            null => t.added(title: added.title, video: videos.video!),
          }, style: Theme.of(context).textTheme.bodySmall),
        ),
      if (music != null) ...[
        if (music.warning case final warning?) Note(warning, color: context.colors.warn),
        Column(
          children: [
            for (final track in music.tracks)
              AppRow(
                title: track.title,
                lines: [
                  [
                    ?track.creator,
                    if (track.duration case final length?)
                      '${length.inMinutes}:${'${length.inSeconds % 60}'.padLeft(2, '0')}',
                    track.source ?? t.builtIn,
                    track.license,
                  ].join(' · '),
                ],
                buttons: [
                  AppButton(
                    t.add,
                    small: true,
                    onPressed: videos.isBusy || videos.video == null
                        ? null
                        : () => runAction(context, () => videos.addMusic(track), failureTitle: t.addFailed),
                  ),
                ],
              ),
          ],
        ),
        if (music.tracks.isNotEmpty) Note(t.licenses),
      ],
    ];
  }
}

/// A field with its button at its end.
class _FieldWithButton extends StatelessWidget {
  const _FieldWithButton({required this.field, required this.button});

  final Widget field;
  final Widget button;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 8,
    children: [
      Expanded(child: field),
      button,
    ],
  );
}
