import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../i18n/translations.g.dart';
import '../../state/shell_model.dart';
import '../../state/update_controller.dart';
import '../components/basics.dart';
import '../components/line_icon.dart';
import '../sheets/support_sheet.dart';
import '../theme/colors.dart';

/// A section's name.
String sectionName(Translations t, Section section) => switch (section) {
  Section.fleet => t.sections.fleet,
  Section.tasks => t.sections.tasks,
  Section.runtimes => t.sections.runtimes,
  Section.accounts => t.sections.accounts,
  Section.toolchains => t.sections.toolchains,
  Section.isolation => t.sections.isolation,
  Section.diagnostics => t.sections.diagnostics,
  Section.settings => t.sections.settings,
};

LineIcon _iconOf(Section section) => switch (section) {
  Section.fleet => LineIcon.fleet,
  Section.tasks => LineIcon.tasks,
  Section.runtimes => LineIcon.runtimes,
  Section.accounts => LineIcon.accounts,
  Section.toolchains => LineIcon.toolchains,
  Section.isolation => LineIcon.isolation,
  Section.diagnostics => LineIcon.diagnostics,
  Section.settings => LineIcon.settings,
};

/// The list of sections: the sidebar, the rail of icons, and the content of the drawer.
class Navigation extends StatelessWidget {
  /// Creates the list. [iconsOnly] makes it a rail, where the names are tooltips. [onSelected] runs after a choice.
  /// [toggle] is the button that folds the sidebar, which the drawer has not.
  const Navigation({super.key, this.iconsOnly = false, this.onSelected, this.toggle});

  /// Whether to leave out the names.
  final bool iconsOnly;

  /// Folds the sidebar or opens it: beside the app's name, and in its place in the rail.
  final Widget? toggle;

  /// Runs after the user chose a section.
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selected = context.select((ShellModel shell) => shell.section);
    final newer = context.select((UpdateController updates) => updates.pendingVersion);
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        border: BorderDirectional(end: BorderSide(color: colors.line)),
      ),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(8),
              children: [
                Padding(
                  padding: toggle == null
                      ? const EdgeInsets.fromLTRB(6, 6, 6, 12)
                      : EdgeInsetsDirectional.fromSTEB(iconsOnly ? 5 : 6, 1, iconsOnly ? 5 : 0, 7),
                  child: Row(
                    spacing: 8,
                    mainAxisAlignment: iconsOnly ? MainAxisAlignment.center : MainAxisAlignment.start,
                    children: [
                      if (!iconsOnly || toggle == null)
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.accentText, width: 2.6),
                          ),
                        ),
                      if (!iconsOnly) Expanded(child: Text('kinhin', style: Theme.of(context).textTheme.titleMedium)),
                      // The same button in both shapes, so that it keeps the focus.
                      if (toggle case final toggle?) KeyedSubtree(key: const ValueKey('toggle'), child: toggle),
                    ],
                  ),
                ),
                for (final section in Section.values)
                  _Destination(
                    name: sectionName(context.t, section),
                    icon: _iconOf(section),
                    selected: section == selected,
                    iconOnly: iconsOnly,
                    onTap: () {
                      context.read<ShellModel>().select(section);
                      onSelected?.call();
                    },
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (newer != null)
                  _UpdateBadge(
                    version: newer,
                    iconOnly: iconsOnly,
                    onTap: () {
                      context.read<ShellModel>().select(Section.settings);
                      onSelected?.call();
                    },
                  ),
                _Destination(
                  name: context.t.settings.support.title,
                  icon: LineIcon.star,
                  iconOnly: iconsOnly,
                  onTap: () {
                    onSelected?.call();
                    showSupport(context).ignore();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Folds the sidebar to its icons, or opens it again.
class SidebarToggle extends StatelessWidget {
  /// Creates the button. It is disabled, and says why, where the window has no room for the sidebar.
  const SidebarToggle({super.key, required this.folded, required this.hasRoom});

  /// Whether only the icons are on screen.
  final bool folded;

  /// Whether the window is wide enough for the names.
  final bool hasRoom;

  @override
  Widget build(BuildContext context) {
    final t = context.t.shell;
    final colors = context.colors;
    return IconButton(
      onPressed: hasRoom ? context.read<ShellModel>().toggleSidebar : null,
      tooltip: !hasRoom ? t.sidebarNeedsRoom : (folded ? t.showSidebar : t.hideSidebar),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 28, height: 28),
      style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      icon: LineIconView(LineIcon.sidebar, color: hasRoom ? colors.textMuted : colors.textMuted.withValues(alpha: 0.5)),
    );
  }
}

/// Says that a newer release waits, and leads to Settings.
class _UpdateBadge extends StatelessWidget {
  const _UpdateBadge({required this.version, required this.iconOnly, required this.onTap});

  final String version;
  final bool iconOnly;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t.settings.updates;
    final color = context.colors.accentText;
    final hint = t.badgeHint(version: version);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Tooltip(
        message: hint,
        excludeFromSemantics: true,
        child: Semantics(
          label: hint,
          button: true,
          excludeSemantics: true,
          onTap: onTap,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(11),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: iconOnly ? 0 : 10, vertical: iconOnly ? 6 : 2),
              child: iconOnly
                  ? Center(child: LineIconView(LineIcon.update, color: color))
                  : AppBadge(t.badge, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

class _Destination extends StatelessWidget {
  const _Destination({
    required this.name,
    required this.icon,
    required this.iconOnly,
    required this.onTap,
    this.selected = false,
  });

  final String name;
  final LineIcon icon;
  final bool selected;
  final bool iconOnly;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = selected ? colors.accentText : null;
    final icon = LineIconView(this.icon, color: color);
    final destination = Semantics(
      label: iconOnly ? name : null,
      selected: selected,
      button: true,
      child: Material(
        color: selected ? colors.accent.withValues(alpha: 0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: iconOnly ? 0 : 10, vertical: 6),
            child: iconOnly
                ? Center(child: icon)
                : Row(
                    spacing: 8,
                    children: [
                      icon,
                      Expanded(
                        child: Text(name, style: Theme.of(context).textTheme.labelLarge!.copyWith(color: color)),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: iconOnly ? Tooltip(message: name, excludeFromSemantics: true, child: destination) : destination,
    );
  }
}
