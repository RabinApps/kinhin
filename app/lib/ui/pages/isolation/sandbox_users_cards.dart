import 'package:kinhin_schema/kinhin_schema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/isolation_overview.dart';
import '../../../state/isolation_controller.dart';
import '../../components/app_banner.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/code_box.dart';
import '../../components/copy_button.dart';
import '../../components/run_action.dart';
import '../../components/sandbox_removal.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import 'isolation_text.dart';

/// Whether tasks may run in the sandbox as the user themselves, with a switch when the daemon can change that. An
/// administrator has to agree each time, so it shows what is so and not what was asked for.
class OwnUserCard extends StatelessWidget {
  /// Creates the card.
  const OwnUserCard({super.key, required this.isAllowed, required this.canChange, required this.widthClass});

  /// Whether they may.
  final bool isAllowed;

  /// Whether the daemon can change it.
  final bool canChange;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.ownUser;
    final jobs = context.t.isolation.jobs;
    final controller = context.watch<IsolationController>();
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      children: [
        AppRow(
          title: t.allow,
          lines: [t.keys.withoutTicks],
          trailing: canChange
              ? AppSwitch(
                  label: t.allow,
                  value: isAllowed,
                  onChanged: controller.canAct
                      ? (allowed) => runAction(
                          context,
                          () => controller.allowOwnUser(allowed: allowed),
                          failureTitle: t.failed,
                        ).ignore()
                      : null,
                )
              : AppBadge(isAllowed ? jobs.on : jobs.off),
        ),
        if (controller.pending != null)
          Semantics(liveRegion: true, child: Note(t.waiting, color: context.colors.accentText))
        else
          Note(canChange ? t.text.withoutTicks : t.fixed),
      ],
    );
  }
}

/// The macOS users that strict sandboxed tasks run as, or how to install them.
class SandboxUsersCard extends StatelessWidget {
  /// Creates the card.
  const SandboxUsersCard(this.users, {super.key, required this.widthClass});

  /// The users.
  final IsolationUsers users;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.users;
    final colors = context.colors;
    final state = users.state;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.text.withoutTicks,
      children: [
        AppRow(
          title: t.status,
          trailing: AppBadge(
            context.t.sandboxUsersWord(state),
            color: switch (state) {
              SandboxUsersState.ready => colors.ok,
              SandboxUsersState.notInstalled => null,
              SandboxUsersState.needsAttention => colors.warn,
            },
          ),
        ),
        if (state == SandboxUsersState.ready)
          ..._ready(context)
        else ...[
          const SizedBox(height: 10),
          SandboxUsersNotice(users, widthClass: widthClass),
        ],
      ],
    );
  }

  List<Widget> _ready(BuildContext context) {
    final t = context.t.isolation.users;
    final colors = context.colors;
    final (detail, badge) = switch (users.perTaskUsers) {
      true => (t.perTaskYes, AppBadge(t.available, color: colors.ok)),
      false => (t.perTaskNo, AppBadge(t.notAvailable)),
      null => (t.perTaskUnknown, AppBadge(t.notChecked)),
    };
    return [
      for (final user in users.users)
        AppRow(
          title: user.name,
          lines: [t.uid(uid: user.uid)],
          trailing: user.busy ? AppBadge(t.busy, color: colors.accentText) : AppBadge(t.idle),
        ),
      AppRow(title: t.perTask, lines: [detail], trailing: badge),
      SandboxUsersRemoval(why: t.removeHint),
    ];
  }
}

/// Why strict sandboxed tasks are refused, and the command that puts it right. The Isolation page and the form of a task
/// show it. The users are not ready.
class SandboxUsersNotice extends StatelessWidget {
  /// Creates the notice.
  const SandboxUsersNotice(this.users, {super.key, required this.widthClass});

  /// The users.
  final IsolationUsers users;

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.users;
    final missing = users.state == SandboxUsersState.notInstalled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppBanner(
          missing ? t.missingBanner : t.brokenBanner,
          widthClass: widthClass,
          color: context.colors.warn,
          action: switch (users.fix) {
            final command? => CopyButton(command, label: context.t.isolation.engine.copyCommand),
            null => null,
          },
        ),
        for (final problem in users.allProblems) Note(problem, color: context.colors.error),
        if (users.fix case final command?) ...[
          Note(missing ? t.installCommand : t.repairCommand),
          CodeBox(command),
          Note(t.installHint),
        ],
      ],
    );
  }
}
