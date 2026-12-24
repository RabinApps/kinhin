import 'package:kinhin_schema/kinhin_schema.dart';

import '../../schema/config_file.dart';
import 'runtime_settings.dart';

/// The numbers that wait for Apply, with their place in `config.yaml` and their limits.
enum CapacityField {
  /// The most instances at once.
  maxRunners('max_runners', 1, 32, 2),

  /// The fewest kept ready.
  minRunners('min_runners', 0, 16, 0),

  /// Jobs per VM.
  runnersPerVm('runners_per_vm', 1, 8, 1),

  /// Seconds between two looks for jobs.
  pollInterval('poll_interval', 5, 300, 20),

  /// Cores of a VM.
  vmCpus('vm.cpu', 1, 16, 4),

  /// Memory of a VM.
  vmMemory('vm.memory_gb', 2, 64, 8),

  /// Cores left to the machine.
  reserveCpus('reserve.cpu', 0, 12, 2),

  /// Memory left to the machine.
  reserveMemory('reserve.memory_gb', 0, 32, 4),

  /// Disk left to the machine.
  reserveDisk('reserve.disk_gb', 0, 500, 10),

  /// Idle runners on the default Tart image.
  imageMinIdle('image_min_idle', 0, 32, 0),

  /// Warm VMs of the default Tart image.
  warmPool('warm_pool', 0, 16, 0),

  /// Idle runners in Apple container.
  containerMinIdle('container.min_idle', 0, 32, 0),

  /// The most Docker containers at once.
  dockerMaxSlots('docker.max_slots', 1, 64, 8),

  /// Idle runners in Docker.
  dockerMinIdle('docker.min_idle', 0, 32, 0),

  /// Idle runners on a named image.
  namedImageMinIdle('min_idle', 0, 32, 0),

  /// Warm VMs of a named image.
  namedImageWarmPool('warm_pool', 0, 8, 0);

  const CapacityField(this.key, this.min, this.max, this.usual);

  /// Its key in the file, or in the entry of a named image.
  final String key;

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
  autoResume('auto_resume', false),

  /// A fresh VM for every job.
  ephemeral('vm.ephemeral', true);

  const CapacitySwitch(this.key, this.usual);

  /// Its key in the file.
  final String key;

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
  int number(CapacityField field, {String? image}) {
    Object? value = image == null ? _json : _imageNamed(image);
    for (final name in field.key.split('.')) {
      value = (value as Map?)?[name];
    }
    return value as int? ?? field.usual;
  }

  /// A checkbox; the default when the file leaves it out.
  bool flag(CapacitySwitch field) => isOn(switch (field) {
    CapacitySwitch.autoResume => config.autoResume,
    CapacitySwitch.ephemeral => config.vm?.ephemeral,
  }, orElse: field.usual);

  Map<String, Object?>? _imageNamed(String name) =>
      (_json['images'] as List?)?.cast<Map<String, Object?>>().where((image) => '${image['name']}' == name).firstOrNull;

  /// Whether the file has the image or the section that [field] is about.
  bool _hasPlaceFor(CapacityField field, String? image) =>
      image == null ? !field._needsSection || _json[field.key.split('.').first] != null : _imageNamed(image) != null;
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

  /// What [current] does not have yet. A change for an image or a section that is gone is left out.
  Iterable<({String? image, String key, Object value})> _changesOf(CapacityValues current) => [
    for (final MapEntry(key: (field, image), :value) in _numbers.entries)
      if (current._hasPlaceFor(field, image) && current.number(field, image: image) != value)
        (image: image, key: field.key, value: value),
    for (final MapEntry(key: field, :value) in _switches.entries)
      if (current.flag(field) != value) (image: null, key: field.key, value: value),
  ];

  /// The edits that bring [current] to what is on the page, one for each change.
  List<ConfigEdit> editsFor(CapacityValues current) => [
    for (final (:image, :key, :value) in _changesOf(current))
      image == null ? SetValues({key: value}) : UpdateEntry(ConfigList.images, image, {key: value}),
  ];

  /// The settings of [current] with every change, to check them before they are sent.
  Config stagedOn(CapacityValues current) {
    final staged = CapacityValues(current.config);
    for (final (:image, :key, :value) in _changesOf(current)) {
      var section = image == null ? staged._json : staged._imageNamed(image)!;
      final names = key.split('.');
      for (final name in names.take(names.length - 1)) {
        section = section.putIfAbsent(name, () => <String, Object?>{})! as Map<String, Object?>;
      }
      section[names.last] = value;
    }
    return Config.fromJson(staged._json);
  }
}
