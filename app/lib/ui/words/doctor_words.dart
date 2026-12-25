import '../../i18n/translations.g.dart';
import '../../schema/doctor_report.dart';

/// The words for what a daemon does not check.
extension DoctorWords on Translations {
  /// The parts that the daemon of [report] did not look at. A part that only a Mac has is left out [onMac] false.
  List<String> skippedParts(DoctorReport report, {required bool onMac}) => [
    for (final name in report.reply.notChecked)
      if (onMac || !DoctorPart(name).isMacOnly)
        if (!_isInChecks(DoctorPart(name), report)) _part(DoctorPart(name)),
  ];

  /// Whether the section of [part] is missing, and yet its checks are there.
  static bool _isInChecks(DoctorPart part, DoctorReport report) => switch (part) {
    DoctorPart.appleContainer => report.containerChecks.isNotEmpty,
    DoctorPart.softnet => report.hasSoftnet || report.tartChecks.isNotEmpty,
    DoctorPart.tart || DoctorPart.baseImage => report.tartChecks.isNotEmpty,
    _ => false,
  };

  String _part(DoctorPart part) {
    final checks = diagnostics.checks;
    return switch (part) {
      DoctorPart.alerts => checks.parts.alerts,
      DoctorPart.commandLineTools => checks.clt,
      DoctorPart.appleContainer => checks.container,
      DoctorPart.hostRuntime => checks.parts.hostRuntime,
      DoctorPart.unusedImages => checks.unusedImages,
      DoctorPart.images => checks.images,
      DoctorPart.install => checks.parts.install,
      DoctorPart.sandbox => diagnostics.posture.engine,
      DoctorPart.sandboxUsers => checks.parts.sandboxUsers,
      DoctorPart.security => checks.isolation,
      DoctorPart.storage => checks.parts.storage,
      DoctorPart.softnet => 'Softnet',
      DoctorPart.tart => checks.tart,
      DoctorPart.baseImage => checks.baseImage,
      DoctorPart.toolchainCache => checks.toolchainCache,
      // A newer daemon has parts that this version has no words for.
      _ => part.raw,
    };
  }
}
