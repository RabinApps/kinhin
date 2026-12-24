import '../../schema/config_file.dart';
import 'runtime_settings.dart';

/// What is wrong with the form of a container pool.
enum PoolProblem {
  /// It has no name.
  noName,

  /// The name does not fit in a label.
  badName,

  /// Another pool has the name.
  takenName,

  /// The cores are no number.
  badCpus,

  /// The memory is no number.
  badMemory,

  /// The most at once is no number.
  badMax,

  /// The idle floor is no number.
  badIdle,

  /// The idle floor is over the most at once.
  idleOverMax,
}

/// The form of one container pool, as text. A blank field takes over what the `container:` section says.
final class ContainerPoolDraft {
  /// An empty form.
  ContainerPoolDraft();

  /// The form of [pool], with only what the file says about it.
  ContainerPoolDraft.of(ContainerPool pool)
    : name = pool.name,
      labels = pool.writtenLabels.join(', '),
      cpus = '${pool.written.cpus ?? ''}',
      memory = '${pool.written.memoryGb ?? ''}',
      max = '${pool.written.max ?? ''}',
      minIdle = '${pool.written.minIdle ?? ''}',
      docker = pool.writtenDocker,
      image = '${pool.written.image?.value ?? ''}',
      baseImage = '${pool.written.baseImage?.value ?? ''}',
      flags = pool.writtenFlags.join('\n'),
      isDefault = pool.isMarked;

  /// The name.
  String name = '';

  /// Labels, separated by commas or spaces.
  String labels = '';

  /// Cores of a container.
  String cpus = '';

  /// Memory of a container in GB.
  String memory = '';

  /// The most at once.
  String max = '';

  /// Idle runners.
  String minIdle = '';

  /// Whether jobs can use Docker; null to follow the section.
  bool? docker;

  /// The image.
  String image = '';

  /// What the image is built on.
  String baseImage = '';

  /// Flags for the container command, one per line.
  String flags = '';

  /// Whether it takes the jobs that no pool's labels claim.
  bool isDefault = false;

  /// The first thing that is wrong; null when it can be saved in [section]. [original] is the pool being edited.
  PoolProblem? problemIn(ContainerSettings section, {ContainerPool? original}) {
    final name = this.name.trim();
    if (name.isEmpty) return PoolProblem.noName;
    // It becomes part of a runner's label.
    if (name.length > 32 || !RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?$').hasMatch(name)) return PoolProblem.badName;
    if (name != original?.name && section.pools.any((pool) => pool.name == name)) return PoolProblem.takenName;
    if (!_isNumber(cpus, atLeast: 1)) return PoolProblem.badCpus;
    if (!_isNumber(memory, atLeast: 1)) return PoolProblem.badMemory;
    if (!_isNumber(max, atLeast: 1)) return PoolProblem.badMax;
    if (!_isNumber(minIdle, atLeast: 0)) return PoolProblem.badIdle;
    if (_number(max) case final max? when (_number(minIdle) ?? section.minIdle) > max) return PoolProblem.idleOverMax;
    return null;
  }

  static int? _number(String text) => int.tryParse(text.trim());

  static bool _isNumber(String text, {required int atLeast}) =>
      text.trim().isEmpty || (_number(text) ?? atLeast - 1) >= atLeast;

  /// The changes that save it in [section]. What the form does not show, such as the platform, stays as it is, also
  /// under a new name.
  List<ConfigEdit> editsFor(ContainerSettings section, {ContainerPool? original}) {
    final name = this.name.trim();
    final path = ['container', 'pools', name];
    final renamed = original != null && original.name != name;
    // Docker's own settings only mean something while the pool itself switches it on.
    final keepsDocker = docker == original?.writtenDocker;
    final fields = <String, Object?>{
      'cpus': _number(cpus),
      'memory_gb': _number(memory),
      'max': _number(max),
      'min_idle': _number(minIdle),
      'labels': _list(labels, RegExp(r'[,\s]+')),
      'image': _text(image),
      'base_image': _text(baseImage),
      'flags': _list(flags, RegExp(r'\r?\n')),
      if (!keepsDocker) 'docker': docker,
      'default': isDefault ? true : null,
    };
    final kept = original == null ? const <String, Object?>{} : poolJson(original);
    return [
      if (isDefault)
        for (final pool in section.pools)
          if (pool.isMarked && pool.name != original?.name) RemoveValue(['container', 'pools', pool.name, 'default']),
      if (original == null || renamed) ...[
        SetValue(path, {
          for (final MapEntry(:key, :value) in {...kept, ...fields}.entries) key: ?value,
        }),
        if (renamed) RemoveValue(['container', 'pools', original.name]),
      ] else
        for (final MapEntry(:key, :value) in fields.entries)
          if (value != null && '$value' != '${kept[key]}')
            SetValue([...path, key], value)
          else if (value == null && kept.containsKey(key))
            RemoveValue([...path, key]),
    ];
  }

  static String? _text(String text) => text.trim().isEmpty ? null : text.trim();

  static List<String>? _list(String text, Pattern separator) {
    final items = [
      for (final item in text.split(separator))
        if (item.trim().isNotEmpty) item.trim(),
    ];
    return items.isEmpty ? null : items;
  }
}

/// The changes that mark [pool] as the default one, or take the mark away. There is one mark at most.
List<ConfigEdit> defaultPoolEdits(ContainerSettings section, String pool, {required bool on}) => [
  for (final other in section.pools)
    if (other.isMarked && other.name != pool) RemoveValue(['container', 'pools', other.name, 'default']),
  on ? SetValue(['container', 'pools', pool, 'default'], true) : RemoveValue(['container', 'pools', pool, 'default']),
];

/// The changes that remove [pool]. The last one leaves its image to the section, which is then the only pool and may
/// not be without one.
List<ConfigEdit> removePoolEdits(ContainerSettings section, ContainerPool pool) => [
  if (section.pools.length == 1 && !section.namesImage) ...[
    SetValue(const ['container', 'image'], pool.image),
    if (pool.written.baseImage case final base?) SetValue(const ['container', 'base_image'], '${base.value}'),
    if (pool.written.platform case final platform?) SetValue(const ['container', 'platform'], platform),
  ],
  RemoveValue(section.pools.length == 1 ? const ['container', 'pools'] : ['container', 'pools', pool.name]),
];
