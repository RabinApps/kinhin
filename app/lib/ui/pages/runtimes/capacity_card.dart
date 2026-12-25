import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../models/runtimes/capacity_draft.dart';
import '../../../models/runtimes/idle_floors.dart';
import '../../../schema/host_info.dart';
import '../../../state/capacity_controller.dart';
import '../../../state/host_controller.dart';
import '../../components/app_card.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/default_button.dart';
import '../../components/fields.dart';
import '../../components/on_mac.dart';
import '../../components/selectable.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';
import '../../words/runtimes_text.dart';

/// A number that waits for Apply.
class CapacityStepper extends StatelessWidget {
  /// Creates the stepper of [field], for the Tart image [image] if the field is about one.
  const CapacityStepper(this.field, {super.key, required this.label, this.image, this.help, this.floors = const {}});

  /// Which number.
  final CapacityField field;

  /// Its name.
  final String label;

  /// The named Tart image.
  final String? image;

  /// A line under it.
  final String? help;

  /// The rules whose problems belong under it.
  final Set<IdleFloor> floors;

  @override
  Widget build(BuildContext context) {
    final capacity = context.watch<CapacityController>();
    final issue = capacity.issueOf(floors, name: image);
    return AppStepper(
      label: label,
      value: capacity.number(field, image: image),
      min: field.min,
      max: field.max,
      help: help,
      error: issue == null ? null : context.t.idleProblem(issue, onMac: context.onMac),
      onChanged: capacity.canEdit ? (value) => capacity.set(field, value, image: image) : null,
    );
  }
}

/// How many instances there are, how large they are, and what is left to the machine.
class CapacityCard extends StatelessWidget {
  /// Creates the card.
  const CapacityCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t.runtimesPage.capacity;
    final capacity = context.watch<CapacityController>();
    final onMac = context.select((HostController host) => host.value?.system) == HostSystem.macos;
    // As wide as its words, so that both share a line where there is room.
    Widget check(CapacitySwitch field, String label) => IntrinsicWidth(
      child: AppCheckbox(
        label,
        value: capacity.flag(field),
        onChanged: capacity.canEdit ? (on) => capacity.setSwitch(field, on: on) : null,
      ),
    );
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        const SizedBox(height: 12),
        FieldGrid(
          minWidth: 120,
          children: [
            // The floors of all runtimes add up against this one.
            CapacityStepper(
              CapacityField.maxRunners,
              label: onMac ? t.maxRunners : t.maxRunnersMachine,
              floors: const {IdleFloor.total},
            ),
            CapacityStepper(CapacityField.minRunners, label: t.minRunners),
            CapacityStepper(CapacityField.runnersPerVm, label: onMac ? t.runnersPerVm : t.runnersPerVmMachine),
            CapacityStepper(
              CapacityField.pollInterval,
              label: widthClass == WidthClass.regular ? t.pollInterval : t.pollIntervalShort,
            ),
          ],
        ),
        if (capacity.sharing case final sharing?)
          Note(context.t.strictSharingText(sharing, onMac: onMac), color: context.colors.warn),
        const SizedBox(height: 12),
        Wrap(
          spacing: 40,
          runSpacing: 6,
          children: [
            check(CapacitySwitch.autoResume, t.autoResume),
            check(CapacitySwitch.ephemeral, onMac ? t.ephemeral : t.ephemeralMachine),
          ],
        ),
        _Group(onMac ? t.eachVm : t.eachVmMachine, widthClass, [
          CapacityStepper(CapacityField.vmCpus, label: t.cpuCores),
          CapacityStepper(CapacityField.vmMemory, label: t.memory),
        ]),
        _Group(onMac ? t.keepFreeMac : t.keepFreeOther, widthClass, [
          CapacityStepper(CapacityField.reserveCpus, label: t.cpu),
          CapacityStepper(CapacityField.reserveMemory, label: t.memory),
          CapacityStepper(CapacityField.reserveDisk, label: t.disk),
        ]),
      ],
    );
  }
}

/// Steppers under a common title, in the columns of the grid above them.
class _Group extends StatelessWidget {
  const _Group(this.title, this.widthClass, this.steppers);

  final String title;
  final WidthClass widthClass;
  final List<Widget> steppers;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelMedium!.copyWith(color: context.colors.textMuted)),
        // Four places, so that the columns line up with those of the first row. In Narrow that row has two lines.
        FieldGrid(
          minWidth: 120,
          children: [
            ...steppers,
            if (!widthClass.isNarrow)
              for (var place = steppers.length; place < 4; place++) const SizedBox(),
          ],
        ),
      ],
    ),
  );
}

/// The bar that stays in view under the page: what waits, and Revert and Apply.
class ApplyBar extends StatelessWidget {
  /// Creates the bar.
  const ApplyBar({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final colors = context.colors;
    final capacity = context.watch<CapacityController>();
    final (text, color) = switch (capacity) {
      CapacityController(:final failure?) => (
        t.runtimesPage.apply.notApplied(reason: t.failureReason(failure)),
        colors.error,
      ),
      CapacityController(issues: [final issue, ...]) => (
        t.runtimesPage.apply.notApplied(reason: t.idleProblemWithName(issue, onMac: context.onMac)),
        colors.error,
      ),
      CapacityController(hasPending: true, :final pendingCount) => (
        t.runtimesPage.apply.pending(n: pendingCount),
        colors.warn,
      ),
      CapacityController(applied: true) => (t.runtimesPage.apply.applied, colors.ok),
      _ => (t.runtimesPage.apply.none, null),
    };
    final words = Semantics(
      liveRegion: true,
      child: Selectable(
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: color ?? colors.textMuted)),
      ),
    );
    final buttons = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        AppButton(t.common.revert, onPressed: capacity.hasPending ? capacity.revert : null),
        DefaultButton(
          AppButton(
            t.common.apply,
            kind: ButtonKind.primary,
            onPressed: capacity.canApply ? () => capacity.apply().ignore() : null,
          ),
        ),
      ],
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: color?.withValues(alpha: 0.5) ?? colors.line),
        borderRadius: BorderRadius.circular(10),
      ),
      child: widthClass.isNarrow
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [words, buttons])
          : Row(
              spacing: 12,
              children: [
                Expanded(child: words),
                buttons,
              ],
            ),
    );
  }
}
