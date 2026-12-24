import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../i18n/translations.g.dart';
import '../../rpc/rpc_failure.dart';
import '../../state/host_controller.dart';
import '../../state/setup_controller.dart';
import '../../state/shell_model.dart';
import '../components/line_icon.dart';
import '../pages/accounts/accounts_page.dart';
import '../pages/diagnostics/diagnostics_page.dart';
import '../pages/fleet/fleet_page.dart';
import '../pages/isolation/isolation_page.dart';
import '../pages/runtimes/runtimes_page.dart';
import '../pages/settings/settings_page.dart';
import '../pages/setup/setup_wizard.dart';
import '../pages/tasks/tasks_page.dart';
import '../pages/toolchains/toolchains_page.dart';
import '../theme/colors.dart';
import '../theme/width_class.dart';
import 'navigation.dart';

/// The window: the navigation in the shape that fits, and the page beside or under it.
class AppShell extends StatelessWidget {
  /// Creates the shell.
  const AppShell({super.key});

  /// The smallest window. The native runners enforce it (`flutter-design.md`, "Window size").
  static const minimumSize = Size(350, 500);

  @override
  Widget build(BuildContext context) => const _AtLeast(minimumSize, child: _Shell());
}

/// Lays [child] out no smaller than [size] and clips what does not fit. Some window managers ignore a minimum size.
class _AtLeast extends StatelessWidget {
  const _AtLeast(this.size, {required this.child});

  final Size size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    final room = Size(
      window.width < size.width ? size.width : window.width,
      window.height < size.height ? size.height : window.height,
    );
    return ClipRect(
      child: OverflowBox(
        alignment: AlignmentDirectional.topStart,
        minWidth: room.width,
        maxWidth: room.width,
        minHeight: room.height,
        maxHeight: room.height,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(size: room),
          child: child,
        ),
      ),
    );
  }
}

class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  final _scaffold = GlobalKey<ScaffoldState>();

  /// What the sidebar's shortcut does in a narrow window.
  void _toggleDrawer() {
    final scaffold = _scaffold.currentState!;
    scaffold.isDrawerOpen ? scaffold.closeDrawer() : scaffold.openDrawer();
  }

  @override
  Widget build(BuildContext context) {
    final widthClass = WidthClass.of(MediaQuery.sizeOf(context).width);
    // While setup is unfinished the wizard is the whole window. A daemon that cannot say is set up, and one that has no
    // methods for the wizard must not lock the user in it.
    final needsSetup = context.select((HostController host) => host.value?.setupComplete == false);
    if (needsSetup && !context.select((SetupController setup) => setup.failure is DaemonTooOld)) {
      return SetupWizard(widthClass: widthClass);
    }
    final folded = context.select((ShellModel shell) => shell.sidebarFolded);
    final onMac = defaultTargetPlatform == TargetPlatform.macOS;
    return CallbackShortcuts(
      bindings: {
        if (widthClass.hasSidebar || widthClass.isNarrow)
          SingleActivator(LogicalKeyboardKey.keyS, meta: onMac, control: !onMac, alt: true): widthClass.isNarrow
              ? _toggleDrawer
              : context.read<ShellModel>().toggleSidebar,
        // On macOS it belongs to the row in the app's menu.
        if (!onMac)
          const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
              context.read<ShellModel>().select(Section.settings),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          key: _scaffold,
          drawer: widthClass.isNarrow ? const _NavigationDrawer() : null,
          drawerScrimColor: context.colors.scrim,
          // One Flex for all widths, so that the page keeps its state across the breakpoints.
          body: Flex(
            direction: widthClass.isNarrow ? Axis.vertical : Axis.horizontal,
            // A page that is shorter than the window starts at the top.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widthClass.isNarrow)
                const _NarrowHeader()
              else
                SizedBox(
                  width: widthClass.hasSidebar && !folded ? 208 : 56,
                  child: Navigation(
                    iconsOnly: !widthClass.hasSidebar || folded,
                    toggle: SidebarToggle(folded: folded, hasRoom: widthClass.hasSidebar),
                  ),
                ),
              Expanded(child: _Page(widthClass)),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavigationDrawer extends StatelessWidget {
  const _NavigationDrawer();

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): Scaffold.of(context).closeDrawer},
    child: FocusScope(
      autofocus: true,
      child: Drawer(
        width: 264,
        shape: const RoundedRectangleBorder(),
        child: Navigation(onSelected: Scaffold.of(context).closeDrawer),
      ),
    ),
  );
}

class _NarrowHeader extends StatelessWidget {
  const _NarrowHeader();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final section = context.select((ShellModel shell) => shell.section);
    // An open task or the gallery is a level deeper: the way back takes the place of the navigation.
    final gallery = context.t.tasks.gallery.title;
    final deeper = context.select(
      (ShellModel shell) =>
          shell.section == Section.tasks ? shell.openTask ?? (shell.galleryOpen ? gallery : null) : null,
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsetsDirectional.only(start: 4, end: 12),
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: Row(
        spacing: 6,
        children: [
          IconButton(
            onPressed: deeper == null ? Scaffold.of(context).openDrawer : context.read<ShellModel>().backToTasks,
            tooltip: deeper == null ? context.t.shell.openNavigation : context.t.common.back,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            icon: LineIconView(deeper == null ? LineIcon.menu : LineIcon.back, color: colors.text),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(deeper ?? sectionName(context.t, section), style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
          if (section == Section.fleet) const FleetStateBadge(),
        ],
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page(this.widthClass);

  final WidthClass widthClass;

  @override
  Widget build(BuildContext context) {
    final section = context.select((ShellModel shell) => shell.section);
    return KeyedSubtree(
      key: ValueKey(section),
      child: switch (section) {
        Section.fleet => FleetPage(widthClass: widthClass),
        Section.tasks => TasksPage(widthClass: widthClass),
        Section.runtimes => RuntimesPage(widthClass: widthClass),
        Section.accounts => AccountsPage(widthClass: widthClass),
        Section.toolchains => ToolchainsPage(widthClass: widthClass),
        Section.isolation => IsolationPage(widthClass: widthClass),
        Section.diagnostics => DiagnosticsPage(widthClass: widthClass),
        Section.settings => SettingsPage(widthClass: widthClass),
      },
    );
  }
}
