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
}
