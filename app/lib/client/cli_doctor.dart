import 'dart:convert';

import 'package:kinhin_schema/kinhin_schema.dart';

import '../rpc/rpc_failure.dart';
import '../schema/doctor_report.dart';
import 'cli_runner.dart';

/// Has the CLI check the machine, which needs no daemon. It prints what a daemon answers to `doctor`; the Swift one
/// prints another document, which is an [UnreadableAnswer].
Future<DoctorReport> runDoctor(CliRunner cli) async {
  final result = await cli.run(
    const ['doctor', '--json'],
    timeLimit: const Duration(minutes: 1),
    // It exits with 1 when something needs attention, and a failure is a document too.
    allows: (result) => result.output.startsWith('{'),
  );
  try {
    final document = jsonDecode(result.output);
    if (document case {'error': final String reason}) throw DaemonRefused(reason);
    return DoctorReport(DoctorReply.fromJson(document));
  } on FormatException catch (error) {
    throw UnreadableAnswer('doctor: ${error.message}');
  }
}
