import 'package:material_ui/material_ui.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/sandbox_status.dart';
import '../../components/app_banner.dart';
import '../../components/app_card.dart';
import '../../components/app_row.dart';
import '../../components/basics.dart';
import '../../components/choices.dart';
import '../../components/code_box.dart';
import '../../components/copy_button.dart';
import '../../components/fields.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import '../../words/common_words.dart';

/// What a sandboxed task may do under each profile.
class ProfileCard extends StatelessWidget {
  /// Creates the card.
  const ProfileCard(
    this.profiles, {
    super.key,
    required this.widthClass,
    required this.onMac,
    required this.chosen,
    required this.onChosen,
  });

  /// The profiles.
  final List<SandboxProfile> profiles;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the daemon runs on a Mac.
  final bool onMac;

  /// The name of the profile in view; null for the first one.
  final String? chosen;

  /// Called with the name of another profile.
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.profile;
    final colors = context.colors;
    final profile = profiles.firstWhere((profile) => profile.name == chosen, orElse: () => profiles.first);
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle.withoutTicks,
      children: [
        const SizedBox(height: 10),
        AppSegments(
          value: profile.name,
          options: {for (final profile in profiles) profile.name: profile.name},
          onChanged: onChosen,
        ),
        const SizedBox(height: 12),
        FieldGrid(
          minWidth: 240,
          children: [
            _Paths(t.canWrite, profile.writable),
            _Paths(t.cannotRead, [...profile.unreadable, t.otherRuns]),
          ],
        ),
        Note(t.stillReadable.withoutTicks),
        if (profile.opensSharedTemp) Note(t.sharedTemp),
        const SizedBox(height: 12),
        Text(t.hosts, style: Theme.of(context).textTheme.labelMedium!.copyWith(color: colors.textMuted)),
        if (profile.hosts.isEmpty) Note(t.noNetwork),
        for (final host in profile.hosts) AppRow(title: host),
        if (onMac) Note(t.noSimulator, color: colors.warn),
      ],
    );
  }
}

class _Paths extends StatelessWidget {
  const _Paths(this.title, this.paths);

  final String title;
  final List<String> paths;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(title, style: text.labelMedium!.copyWith(color: context.colors.textMuted)),
        Text(paths.join(' · '), style: text.bodySmall!.copyWith(color: context.colors.text)),
      ],
    );
  }
}

/// Says who gets the shared toolchain cache.
class CacheCard extends StatelessWidget {
  /// Creates the card.
  const CacheCard({super.key, required this.widthClass});

  /// The window's class.
  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) => AppCard(
    widthClass: widthClass,
    title: context.t.isolation.cache.title,
    subtitle: context.t.isolation.cache.text.withoutTicks,
  );
}

/// The programs the sandbox is built with, and how to install what is missing.
class EngineCard extends StatelessWidget {
  /// Creates the card.
  const EngineCard(this.sandbox, {super.key, required this.widthClass, required this.onMac});

  /// The sandbox.
  final SandboxStatus sandbox;

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the daemon runs on a Mac.
  final bool onMac;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation.engine;
    final colors = context.colors;
    return AppCard(
      widthClass: widthClass,
      title: t.title,
      subtitle: t.subtitle,
      children: [
        if (sandbox.engine.any((check) => !check.ok)) ...[
          const SizedBox(height: 10),
          AppBanner(
            t.missing,
            widthClass: widthClass,
            color: colors.warn,
            action: CopyButton(sandbox.engineInstallCommand, label: t.copyCommand),
          ),
          CodeBox(sandbox.engineInstallCommand),
        ],
        for (final check in sandbox.engine)
          AppRow(
            title: check.name,
            value: check.ok ? '${check.detail} ✓' : null,
            error: check.ok ? null : check.detail,
            lines: [if (check.minimum case final version?) t.minimum(version: version)],
          ),
        if (onMac) Note(t.seatbelt),
      ],
    );
  }
}

/// That the daemon cannot say whether the sandbox is ready, so that nobody takes the silence for a yes.
class UncheckedCard extends StatelessWidget {
  /// Creates the card.
  const UncheckedCard({super.key, required this.widthClass, required this.onMac});

  /// The window's class.
  final WidthClass widthClass;

  /// Whether the daemon runs on a Mac.
  final bool onMac;

  @override
  Widget build(BuildContext context) {
    final t = context.t.isolation;
    return AppCard(
      widthClass: widthClass,
      title: context.t.settings.sandbox.title,
      children: [
        for (final part in [
          t.engine.title,
          if (onMac) ...[t.ownUser.title, t.users.title],
        ])
          AppRow(
            title: part,
            trailing: AppBadge(t.users.notChecked, color: context.colors.warn),
          ),
        Note(t.unchecked, color: context.colors.warn),
      ],
    );
  }
}
