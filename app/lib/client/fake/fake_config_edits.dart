import '../../rpc/rpc_failure.dart';
import '../../schema/config_file.dart';
import 'config_keys.dart';

typedef _Map = Map<String, Object?>;

/// Makes [edits] in [settings] by the daemon's rules (`crates/kinhin-config/src/edit/entries.rs`), and refuses what it
/// refuses, in its words. [settings] can be half changed then.
void applyEdits(Map<String, Object?> settings, List<ConfigEdit> edits) {
  for (final edit in edits) {
    switch (edit) {
      case SetValues(:final values):
        _set(settings, values);
      case AddEntry(:final list, :final name, :final values):
        _Entries(settings, list).add(name, values);
      case UpdateEntry(:final list, :final name, :final values, :final newName):
        _Entries(settings, list).update(name, values, newName ?? name);
      case RemoveEntry(:final list, :final name):
        _Entries(settings, list).remove(name);
    }
  }
}

const _noContainer = DaemonRefused("Apple container isn't enabled in config.yaml");

void _set(_Map settings, _Map values) {
  for (final MapEntry(:key, :value) in values.entries) {
    final kind = _kindOf(null, key);
    final [section, ...rest] = key.split('.');
    if (settings[section] == null && rest.isNotEmpty && const {'container', 'docker'}.contains(section)) {
      if (key == '$section.enabled' && value != null) {
        if (value == true) settings[section] = _usual(section);
        continue;
      }
      throw section == 'container' ? _noContainer : const DaemonRefused("Docker isn't enabled in config.yaml");
    }
    _write(settings, kind, key, value);
  }
}

/// The section of a runtime that is switched on for the first time.
_Map _usual(String section) => {
  'image': 'kinhin-ci-linux',
  if (section == 'container') ...{'cpus': 4, 'memory_gb': 8} else ...{'cpus': 2, 'memory_gb': 4, 'max_slots': 8},
};

KeyKind _kindOf(ConfigList? list, String key) =>
    editableKeys[list]![key] ?? (throw DaemonRefused("'$key' is no setting that can be edited here"));

/// Writes [key], whose dots lead to it from [place], or removes it.
void _write(_Map place, KeyKind kind, String key, Object? value) {
  if (value != null) _check(kind, key, value);
  final names = key.split('.');
  _Map? section = place;
  for (final name in names.take(names.length - 1)) {
    section = (value == null ? section![name] : section!.putIfAbsent(name, () => <String, Object?>{})) as _Map?;
    if (section == null) return;
  }
  if (value == null) {
    section!.remove(names.last);
  } else {
    section![names.last] = value;
  }
}

void _check(KeyKind kind, String key, Object value) {
  final fits = switch (kind) {
    KeyKind.flag => value is bool,
    KeyKind.number => value is int,
    KeyKind.text || KeyKind.word => value is String,
    KeyKind.address => value is String && value.trim().isNotEmpty,
    KeyKind.texts || KeyKind.words || KeyKind.labels => value is List<String>,
    KeyKind.shares => value is Map<String, double>,
    KeyKind.toolchains || KeyKind.section => false,
  };
  if (!fits) throw DaemonRefused('$key must be ${kind.expected}');
  if (value case final List<String> labels when kind == KeyKind.labels && labels.isEmpty) {
    throw DaemonRefused('$key must not be empty');
  }
  if ('$value'.contains(ConfigFile.mask)) throw maskRefused;
}

/// The refusal of a value that the daemon had cut a secret out of.
const maskRefused = DaemonRefused(
  '${ConfigFile.mask} stands for a secret that was cut out, so it cannot be a new value. Type the value itself',
);

/// The entries of one list.
final class _Entries {
  _Entries(this.settings, this.list) : _keys = _places[list]!;

  final _Map settings;
  final ConfigList list;
  final (String?, String, {String entry}) _keys;

  static const _places = <ConfigList, (String?, String, {String entry})>{
    ConfigList.accounts: (null, 'accounts', entry: 'account'),
    ConfigList.images: (null, 'images', entry: 'image'),
    ConfigList.containerPools: ('container', 'pools', entry: 'container pool'),
    ConfigList.routes: ('runtimes', 'routes', entry: 'route'),
    ConfigList.webhooks: ('alerts', 'webhooks', entry: 'webhook'),
  };

  String get _nameKey => list == ConfigList.routes ? 'pattern' : 'name';

  /// What holds the list.
  _Map get _parent => switch (_keys.$1) {
    null => settings,
    final section => settings.putIfAbsent(section, () => <String, Object?>{})! as _Map,
  };

  /// A container pool has its name as its key, and is not in a list.
  _Map get _pools => _parent[_keys.$2] as _Map? ?? const {};

  List<Object?> get _items => _parent[_keys.$2] as List<Object?>? ?? const [];

  void _push(_Map entry) => _parent[_keys.$2] = [..._items, entry];

  bool get _arePools => list == ConfigList.containerPools;

  _Map? _find(String name) => _arePools
      ? _pools[name] as _Map?
      : _items.cast<_Map>().where((entry) => entry[_nameKey] == name).firstOrNull ??
            (list == ConfigList.webhooks && name == 'default' ? _parent['webhook'] as _Map? : null);

  _Map _entry(String name) => _find(name) ?? (throw DaemonRefused("no ${_keys.entry} named '$name' in config.yaml"));

  void _checkNew(String name) {
    if (name.contains(ConfigFile.mask)) throw maskRefused;
    if (_find(name) == null) return;
    final article = const {ConfigList.accounts, ConfigList.images}.contains(list) ? 'an' : 'a';
    throw DaemonRefused("$article ${_keys.entry} named '$name' already exists");
  }

  /// The loader takes the single webhook of an older file or the list.
  void _moveOldWebhook() {
    if (list != ConfigList.webhooks) return;
    if (_parent.remove('webhook') case final _Map old) _push({'name': 'default', ...old});
  }

  void add(String name, _Map values) {
    if (_arePools && settings['container'] == null) throw _noContainer;
    _checkNew(name);
    _moveOldWebhook();
    final entry = <String, Object?>{if (!_arePools) _nameKey: name};
    _arePools ? _parent[_keys.$2] = {..._pools, name: entry} : _push(entry);
    _writeAll(name, entry, values);
  }

  void update(String name, _Map values, String newName) {
    _entry(name);
    if (newName != name) {
      _checkNew(newName);
      if (name == 'default') _moveOldWebhook();
      if (_arePools) {
        // In its place.
        final pools = {for (final MapEntry(:key, :value) in _pools.entries) key == name ? newName : key: value};
        _parent[_keys.$2] = pools;
      } else {
        _entry(name)[_nameKey] = newName;
      }
    }
    _writeAll(newName, _entry(newName), values);
  }

  void _writeAll(String name, _Map entry, _Map values) {
    for (final MapEntry(:key, :value) in values.entries) {
      final kind = _kindOf(list, key);
      if (_arePools && value == true) {
        if (key == 'docker' && entry[key] is Map) continue;
        if (key == 'default') {
          for (final other in _pools.values) {
            (other! as _Map).remove(key);
          }
        }
      }
      _write(entry, kind, key, value);
    }
  }

  void remove(String name) {
    final entry = _entry(name);
    if (_arePools) {
      _pools.remove(name);
      if (_pools.isNotEmpty) return;
      _parent.remove(_keys.$2);
      // The section is the only pool now, which needs an image.
      if (_parent['image'] == null) {
        for (final key in const ['image', 'base_image', 'platform']) {
          if (entry[key] ?? (key == 'image' ? 'kinhin-ci-linux' : null) case final value?) _parent[key] = value;
        }
      }
    } else if (identical(entry, _parent['webhook'])) {
      _parent.remove('webhook');
    } else {
      _parent[_keys.$2] = [..._items.where((other) => !identical(other, entry))];
    }
    if (!_arePools && _items.isEmpty) _parent.remove(_keys.$2);
  }
}
