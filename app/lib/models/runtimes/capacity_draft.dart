import 'package:kinhin_schema/kinhin_schema.dart';

import '../../schema/config_file.dart';
import 'runtime_settings.dart';

/// The numbers that wait for Apply, with their place in `config.yaml` and their limits.
enum CapacityField {
  /// The most instances at once.
  maxRunners(['max_runners'], 1, 32, 2),

  /// The fewest kept ready.
  minRunners(['min_runners'], 0, 16, 0),

  /// Jobs per VM.
  runnersPerVm(['runners_per_vm'], 1, 8, 1),

  /// Seconds between two looks for jobs.
  pollInterval(['poll_interval'], 5, 300, 20),

  /// Cores of a VM.
  vmCpus(['vm', 'cpu'], 1, 16, 4),

  /// Memory of a VM.
  vmMemory(['vm', 'memory_gb'], 2, 64, 8),

  /// Cores left to the machine.
  reserveCpus(['reserve', 'cpu'], 0, 12, 2),

  /// Memory left to the machine.
  reserveMemory(['reserve', 'memory_gb'], 0, 32, 4),

  /// Disk left to the machine.
  reserveDisk(['reserve', 'disk_gb'], 0, 500, 10),

  /// Idle runners on the default Tart image.
  imageMinIdle(['image_min_idle'], 0, 32, 0),

  /// Warm VMs of the default Tart image.
  warmPool(['warm_pool'], 0, 16, 0),

  /// Idle runners in Apple container.
  containerMinIdle(['container', 'min_idle'], 0, 32, 0),

  /// The most Docker containers at once.
  dockerMaxSlots(['docker', 'max_slots'], 1, 64, 8),

  /// Idle runners in Docker.
  dockerMinIdle(['docker', 'min_idle'], 0, 32, 0),

  /// Idle runners on a named image.
  namedImageMinIdle(['min_idle'], 0, 32, 0),

  /// Warm VMs of a named image.
  namedImageWarmPool(['warm_pool'], 0, 8, 0);

  const CapacityField(this.path, this.min, this.max, this.usual);

  /// The names that lead to it, in the file or in the entry of a named image.
  final List<String> path;

  /// The least the page offers.
  final int min;

  /// The most the page offers.
  final int max;

  /// The daemon's default.
  final int usual;

  /// The section it needs: these runtimes are set up on their card, not by a number.
  bool get _needsSection => this == containerMinIdle || this == dockerMaxSlots || this == dockerMinIdle;
}

/// The checkboxes that wait for Apply.
enum CapacitySwitch {
  /// Resumes when the queue is empty.
  autoResume(['auto_resume'], false),

  /// A fresh VM for every job.
  ephemeral(['vm', 'ephemeral'], true);

  const CapacitySwitch(this.path, this.usual);

  /// The names that lead to it.
  final List<String> path;

  /// The daemon's default.
  final bool usual;
}

/// The numbers and checkboxes of one version of the file.
final class CapacityValues {
  /// Reads them from [config].
  CapacityValues(this.config) : _json = configJson(config);

  /// Where they come from.
  final Config config;
  final Map<String, Object?> _json;

  /// A number; the default when the file leaves it out.
  int number(CapacityField field, {String? image}) =>
      _pathOf(field, image) == null ? field.usual : _valueAt(_pathOf(field, image)!) as int? ?? field.usual;

  /// A checkbox; the default when the file leaves it out.
  bool flag(CapacitySwitch field) => isOn(switch (field) {
    CapacitySwitch.autoResume => config.autoResume,
    CapacitySwitch.ephemeral => config.vm?.ephemeral,
  }, orElse: field.usual);

  /// Null when the image or the section is not in the file.
  List<Object>? _pathOf(CapacityField field, String? image) {
    if (image != null) {
      final index = (config.images ?? const []).indexWhere((entry) => '${entry.name?.value}' == image);
      return index < 0 ? null : ['images', index, ...field.path];
    }
    return field._needsSection && _json[field.path.first] == null ? null : field.path;
  }

  Object? _valueAt(List<Object> path) {
    Object? value = _json;
    for (final step in path) {
      value = value is List ? value[step as int] : (value as Map?)?[step];
    }
    return value;
  }
}

/// What the user changed on the page and did not apply yet. It knows only the changes: the rest is always what the file
/// says now, so a file that changes meanwhile shows through.
final class CapacityDraft {
  final Map<(CapacityField, String?), int> _numbers = {};
  final Map<CapacitySwitch, bool> _switches = {};

  /// Changes a number to [value], within its limits. [image] names the Tart image for the fields that are about one.
  void set(CapacityField field, int value, {String? image}) =>
      _numbers[(field, image)] = value.clamp(field.min, field.max);

  /// Ticks or unticks a checkbox.
  void setSwitch(CapacitySwitch field, {required bool on}) => _switches[field] = on;

  /// Forgets every change.
  void clear() {
    _numbers.clear();
    _switches.clear();
  }

  /// The changes that [current] does not have yet. A change for an image or a section that is gone is left out.
  List<SetValue> editsFor(CapacityValues current) => [
    for (final MapEntry(key: (field, image), :value) in _numbers.entries)
      if (current._pathOf(field, image) case final path?)
        if (current.number(field, image: image) != value) SetValue(path, value),
    for (final MapEntry(key: field, :value) in _switches.entries)
      if (current.flag(field) != value) SetValue(field.path, value),
  ];
}
