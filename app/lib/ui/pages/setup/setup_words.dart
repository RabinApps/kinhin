import 'package:kinhin_schema/kinhin_schema.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/setup_plan.dart';
import '../../../state/accounts_form.dart';
import '../accounts/accounts_words.dart';

/// The words of the setup wizard.
extension SetupWords on Translations {
  /// The title of [step].
  String stepTitle(SetupStep step, {required bool onMac}) => switch (step) {
    SetupStep.connect => setup.steps.connect,
    SetupStep.machine => onMac ? setup.steps.machine.mac : setup.steps.machine.computer,
    SetupStep.review => setup.steps.review,
  };

  /// What [step] is for.
  String stepSubtitle(SetupStep step, {required bool onMac}) => switch (step) {
    SetupStep.connect => onMac ? setup.subtitles.connect.mac : setup.subtitles.connect.computer,
    SetupStep.machine => setup.subtitles.machine,
    SetupStep.review => setup.subtitles.review,
  };

  /// What still has to be done. [accounts] are the forges that the user picked.
  String blocker(SetupBlocker blocker, AccountsForm accounts, {required bool onMac}) => switch (blocker) {
    SetupBlocker.connect => setup.blockers.connect(
      forges: [
        for (final forge in accounts.cards.isEmpty ? ForgeId.known : accounts.cards.map((card) => card.forge))
          forgeName(forge),
      ].join(' / '),
    ),
    SetupBlocker.runtime => onMac ? setup.blockers.runtime : setup.blockers.runtimeDocker,
  };

  /// The name of something that runs Linux jobs.
  String linuxName(LinuxChoice choice) => switch (choice) {
    LinuxChoice.appleContainer => setup.linux.appleContainer,
    LinuxChoice.docker => setup.linux.docker,
    LinuxChoice.tart => setup.linux.tart,
  };

  /// The name of a runtime's tool.
  String toolName(RuntimeId runtime) => switch (runtime) {
    RuntimeId.appleContainer => setup.linux.appleContainer,
    RuntimeId.docker => setup.linux.docker,
    _ => setup.mac.tart,
  };

  /// How far [tool] is.
  String toolState(SetupToolStatus tool) => switch (tool) {
    // It is there and still cannot start a container, such as Apple container without a kernel.
    SetupToolStatus(state: SetupToolState.installed, :final problem?) => setup.tools.stoppedBecause(reason: problem),
    SetupToolStatus(state: SetupToolState.installed) => setup.tools.installed,
    SetupToolStatus(state: SetupToolState.stopped, :final problem?) => setup.tools.stoppedBecause(reason: problem),
    SetupToolStatus(state: SetupToolState.stopped) => setup.tools.stopped,
    SetupToolStatus(state: SetupToolState.missing, :final problem?) => setup.tools.missingBecause(reason: problem),
    SetupToolStatus(state: SetupToolState.missing) => setup.tools.missing,
    SetupToolStatus(:final problem) => setup.tools.unsupported(reason: problem ?? ''),
  };

  /// What the fleet will run on.
  String runsOn(SetupPlan plan, {required bool onMac}) {
    final tart = plan.tartReady || plan.buildingImage;
    final linux = [
      for (final runtime in plan.activeContainers) toolName(runtime),
      if (tart && plan.tartRunsLinux) setup.linux.tart,
    ].join(', ');
    return switch ((tart && !plan.tartRunsLinux, linux)) {
      (false, '') => setup.runsOn.nothing,
      (true, '') => setup.runsOn.mac,
      (true, _) => setup.runsOn.both(linux: linux),
      _ when onMac => setup.runsOn.linux(linux: linux),
      _ => setup.runsOn.linuxHost(linux: linux),
    };
  }

  /// How the machine is split; empty when nobody has split it.
  String capacity(SetupPlan plan) => plan.isSplit || plan.pools.length == 1
      ? [for (final MapEntry(:key, :value) in plan.shares.entries) '${toolName(key)} $value%'].join(' · ')
      : '';
}
