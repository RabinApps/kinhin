import 'package:flutter_test/flutter_test.dart';
import 'package:kinhin_app/state/shell_model.dart';

void main() {
  test('starts on Fleet, and tells of real changes only', () {
    var changes = 0;
    final shell = ShellModel()..addListener(() => changes++);
    addTearDown(shell.dispose);
    expect(shell.section, Section.fleet);
    shell.select(Section.fleet);
    expect(changes, 0);
    shell.select(Section.tasks);
    expect((shell.section, changes), (Section.tasks, 1));
    shell.toggleSidebar();
    expect((shell.sidebarFolded, changes), (true, 2));
  });

  test('goes straight to a task or a part of Diagnostics', () {
    final shell = ShellModel();
    var changes = 0;
    shell.addListener(() => changes++);
    shell.showTask('nightly-backup');
    expect((shell.section, shell.openTask), (Section.tasks, 'nightly-backup'));
    shell.select(Section.fleet);
    expect(shell.openTask, 'nightly-backup', reason: 'coming back finds the same task');
    shell
      ..select(Section.tasks)
      ..select(Section.tasks);
    expect(shell.openTask, isNull);
    shell.backToTasks();
    expect(changes, 4);
    shell.showDiagnostics(DiagnosticsPane.logs);
    expect((shell.section, shell.diagnosticsPane), (Section.diagnostics, DiagnosticsPane.logs));
  });
}
