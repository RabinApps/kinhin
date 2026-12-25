import '../../desktop/app_menu.dart';
import '../../i18n/translations.g.dart';

/// What the rows of the menus do that macOS does not answer itself.
typedef AppMenuActions = ({
  void Function() openSettings,
  void Function() openSetup,
  void Function() openSupport,
  void Function() quit,
});

/// The menus of macOS, the same as `installMainMenu` in the Swift app.
List<AppMenuSection> appMenus(Translations t, AppMenuActions actions) {
  final menu = t.menu;
  return [
    AppMenuSection('Kinhin', [
      AppMenuRow.system(menu.app.about, SystemCommand.about),
      const AppMenuLine(),
      AppMenuRow(t.tray.settings, onChosen: actions.openSettings, shortcut: ','),
      AppMenuRow(t.tray.setup, onChosen: actions.openSetup),
      const AppMenuLine(),
      AppMenuRow.system(menu.app.hide, SystemCommand.hide, shortcut: 'h'),
      AppMenuRow.system(menu.app.hideOthers, SystemCommand.hideOthers, shortcut: 'h', withOption: true),
      AppMenuRow.system(menu.app.showAll, SystemCommand.showAll),
      const AppMenuLine(),
      AppMenuRow(menu.app.quit, onChosen: actions.quit, shortcut: 'q'),
    ]),
    // Without these rows the shortcuts would not work in the system's own panels.
    AppMenuSection(menu.edit.title, [
      AppMenuRow.system(menu.edit.undo, SystemCommand.undo, shortcut: 'z'),
      AppMenuRow.system(menu.edit.redo, SystemCommand.redo, shortcut: 'z', withShift: true),
      const AppMenuLine(),
      AppMenuRow.system(menu.edit.cut, SystemCommand.cut, shortcut: 'x'),
      AppMenuRow.system(menu.edit.copy, SystemCommand.copy, shortcut: 'c'),
      AppMenuRow.system(menu.edit.paste, SystemCommand.paste, shortcut: 'v'),
      AppMenuRow.system(menu.edit.selectAll, SystemCommand.selectAll, shortcut: 'a'),
    ]),
    AppMenuSection(menu.window.title, [
      AppMenuRow.system(menu.window.minimize, SystemCommand.minimize, shortcut: 'm'),
      AppMenuRow.system(menu.window.close, SystemCommand.close, shortcut: 'w'),
    ], role: AppMenuRole.window),
    AppMenuSection(menu.help.title, [
      AppMenuRow(t.tray.support, onChosen: actions.openSupport),
    ], role: AppMenuRole.help),
  ];
}
