import '../desktop/bundled_cli.dart';
import '../rpc/rpc_failure.dart';
import '../schema/settings.dart';
import 'cli_runner.dart';

/// Asks the CLI what a reset of [scope] would remove. Without `--yes` it prints its plan and then asks; it has no input,
/// so it changes nothing.
Future<ResetPlan> planReset(CliRunner cli, ResetScope scope) async {
  final CliResult result;
  try {
    result = await cli.run(['reset', '--scope', scope.name], timeLimit: const Duration(minutes: 2));
  } on CliTooOld {
    // The Rust CLI has no reset yet. That of the daemon is what `daemon uninstall` does, in the words of the Swift one.
    if (scope != ResetScope.daemon) rethrow;
    return const ResetPlan(removes: ['stop the fleet (the running daemon)', 'remove the daemon']);
  }
  return resetPlanIn(result.output);
}

/// The plan in the output of `kinhin reset`. `ResetPlan.describe` in Swift.
ResetPlan resetPlanIn(String output) {
  final (removes, notes, problems) = (<String>[], <String>[], <String>[]);
  // The name of the scope comes first, and the question last.
  for (final text in output.split('\n').skip(1).takeWhile((line) => !line.startsWith('Proceed?'))) {
    final line = text.trim();
    // The dialog says the last line itself.
    if (line.isEmpty || line == 'this cannot be undone') continue;
    if (line.startsWith('warning: ')) {
      problems.add(line.substring('warning: '.length));
    } else if (line.startsWith('note: ')) {
      notes.add(line.substring('note: '.length));
    } else if (line.startsWith('(') && line.endsWith(')')) {
      notes.add(line.substring(1, line.length - 1));
    } else {
      removes.add(line);
    }
  }
  return ResetPlan(removes: removes, notes: notes, problems: problems);
}
