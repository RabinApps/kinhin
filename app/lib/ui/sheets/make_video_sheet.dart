import 'dart:async';

import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../desktop/desktop.dart';
import '../../i18n/translations.g.dart';
import '../../schema/background_job.dart';
import '../../schema/host_info.dart';
import '../../state/host_controller.dart';
import '../../state/job_places.dart';
import '../../state/jobs_controller.dart';
import '../../state/sheet_controllers.dart';
import '../../state/video_controller.dart';
import '../components/app_dialog.dart';
import '../components/app_row.dart';
import '../components/app_sheet.dart';
import '../components/basics.dart';
import '../components/choices.dart';
import '../components/fields.dart';
import '../components/job_panel.dart';
import '../components/run_action.dart';
import '../theme/colors.dart';
import '../words/common_words.dart';
import '../words/pipeline_words.dart';

/// Opens "Make a video": builds a video of a repository, and finds music for it.
Future<void> showMakeVideo(BuildContext context) => showSheet<void>(
  context,
  (_) => ChangeNotifierProvider(
    create: (context) => context.read<SheetControllers>().video(),
    child: const _MakeVideoSheet(),
  ),
);

class _MakeVideoSheet extends StatefulWidget {
  const _MakeVideoSheet();

  @override
  State<_MakeVideoSheet> createState() => _MakeVideoSheetState();
}

class _MakeVideoSheetState extends State<_MakeVideoSheet> {
  late final JobsController _jobs = context.read();
  late bool _building = _isBuilding;
  bool _showWhenDone = true;
  String _newName = '';
  String _query = '';

  bool get _isBuilding => _jobs[JobPlaces.video]?.isRunning ?? false;

  @override
  void initState() {
    super.initState();
    _jobs.addListener(_onJob);
    unawaited(context.read<VideoController>().resume());
  }

  @override
  void dispose() {
    _jobs.removeListener(_onJob);
    super.dispose();
  }

  void _onJob() {
    final ended = _building && !_isBuilding;
    setState(() => _building = _isBuilding);
    if (ended && _showWhenDone && _jobs[JobPlaces.video]?.state == JobState.succeeded) unawaited(_showResult());
  }

  Future<void> _showResult() async {
    final path = context.read<VideoController>().folder?.outputPath;
    final title = context.t.tools.video.showFailed;
    if (path == null || await context.read<Desktop>().openPath(path) || !mounted) return;
    await showFailure(context, title: title, message: path);
  }

  Future<void> _choose() async {
    final controller = context.read<VideoController>();
    final path = await context.read<Desktop>().chooseFolder();
    if (path == null || !mounted) return;
    await runAction(context, () => controller.open(path), failureTitle: context.t.tools.video.openFailed);
  }

  Future<void> _create() async {
    final controller = context.read<VideoController>();
    final created = await runAction(
      context,
      () => controller.create(_newName),
      failureTitle: context.t.tools.video.createFailed,
    );
    if (created && mounted) setState(() => _newName = '');
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<VideoController>();
    final onMac = context.select((HostController host) => (host.value?.system ?? HostSystem.macos) == HostSystem.macos);
    final t = context.t;
    final words = t.tools.video;
    final folder = controller.folder;
    final canBuild = controller.selected != null && !_building;
    return AppSheet(
      title: words.title,
      subtitle: folder?.repository ?? words.subtitle,
      maxWidth: 560,
      actions: [
        AppButton(
          words.make,
          kind: ButtonKind.primary,
          onPressed: canBuild ? () => runAction(context, controller.build, failureTitle: words.buildFailed) : null,
        ),
        AppButton(t.common.close, onPressed: () => Navigator.pop(context)),
      ],
      children: [
        _start(
          AppButton(
            folder == null ? words.chooseRepository : words.changeRepository,
            onPressed: _building ? null : _choose,
          ),
        ),
        if (folder == null)
          Note(words.repositoryHint)
        else ...[
          if (folder.videos.isEmpty)
            Note(words.none)
          else
            AppSelect<String>(
              label: words.video,
              value: controller.selected,
              options: {for (final video in folder.videos) video: video},
              onChanged: _building ? null : (video) => controller.selected = video,
            ),
          _FieldWithButton(
            hint: words.newName,
            value: _newName,
            button: words.create,
            onChanged: (name) => setState(() => _newName = name),
            onPressed: _create,
          ),
        ],
        _start(
          AppSegments<bool>(
            value: controller.fast,
            options: {true: words.fast, false: words.build},
            onChanged: _building ? null : (fast) => controller.fast = fast,
          ),
        ),
        AppCheckbox(
          onMac ? words.showWhenDone.mac : words.showWhenDone.other,
          value: _showWhenDone,
          onChanged: (show) => setState(() => _showWhenDone = show),
        ),
        Note(words.imageNote),
        if (folder != null) Note(words.reach(folder: folder.repository), color: context.colors.warn),
        const JobPanel(JobPlaces.video),
        if (folder != null && _jobs[JobPlaces.video]?.state == JobState.succeeded)
          _start(AppButton(onMac ? words.show.mac : words.show.other, onPressed: _showResult)),
        if (folder != null) ..._music(controller),
      ],
    );
  }

  Widget _start(Widget child) => Align(alignment: AlignmentDirectional.centerStart, child: child);

  List<Widget> _music(VideoController controller) {
    final t = context.t;
    final words = t.tools.video;
    return [
      _FieldWithButton(
        label: words.music,
        hint: words.searchHint,
        value: _query,
        button: words.search,
        onChanged: (query) => setState(() => _query = query),
        onPressed: controller.busyWithMusic ? null : () => controller.search(_query),
      ),
      if (controller.currentMusic case final track?) Note(words.current(track: track)),
      Note(words.searchNote),
      if (controller.notice case final notice?)
        switch (notice) {
          MusicWarning(:final text) => Note(text, color: context.colors.warn),
          MusicFailed(:final failure) => Note(t.failureReason(failure), color: context.colors.error),
          MusicAdded(:final title, :final video) => Note(words.added(title: title, video: video)),
          MusicSaved(:final title, :final lines) => Note(words.saved(title: title, lines: lines)),
        },
      if (controller.notice case MusicAdded(:final credit?) || MusicSaved(:final credit?))
        Note(words.credit(credit: credit), color: context.colors.warn),
      if (controller.tracks.isNotEmpty) ...[
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final track in controller.tracks)
              AppRow(
                title: track.title,
                lines: [_details(track)],
                buttons: [
                  AppButton(
                    words.addToVideo,
                    small: true,
                    onPressed: controller.selected == null || controller.busyWithMusic
                        ? null
                        : () => controller.addMusic(track),
                  ),
                ],
              ),
          ],
        ),
        Note(words.license),
      ],
    ];
  }

  String _details(VideoMusicTrack track) => [
    ?track.creator,
    if (track.durationSeconds case final seconds?) context.t.exactTime(Duration(seconds: seconds.round())),
    if (track.builtIn) context.t.tools.video.builtIn else track.source,
    track.license,
  ].join(' · ');
}

/// A field with the button that uses its text. Enter does the same.
class _FieldWithButton extends StatelessWidget {
  const _FieldWithButton({
    this.label = '',
    required this.hint,
    required this.value,
    required this.button,
    required this.onChanged,
    required this.onPressed,
  });

  final String label;
  final String hint;
  final String value;
  final String button;
  final ValueChanged<String> onChanged;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    spacing: 8,
    children: [
      Expanded(
        child: AppTextField(
          label: label,
          semanticLabel: hint,
          hint: hint,
          value: value,
          onChanged: onChanged,
          onSubmitted: (_) => onPressed?.call(),
        ),
      ),
      Flexible(child: AppButton(button, onPressed: onPressed)),
    ],
  );
}
