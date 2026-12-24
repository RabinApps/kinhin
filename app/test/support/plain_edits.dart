import 'package:kinhin_app/schema/config_file.dart';

/// [edits] as plain values, to be compared: the values of settings, or the action, the list, the name, the values and the
/// new name of an entry.
List<Object?> plainEdits(Iterable<ConfigEdit> edits) => [
  for (final edit in edits)
    switch (edit) {
      SetValues(:final values) => values,
      AddEntry(:final list, :final name, :final values) => ['add', list.raw, name, values],
      UpdateEntry(:final list, :final name, :final values, :final newName) => [
        'update',
        list.raw,
        name,
        values,
        ?newName,
      ],
      RemoveEntry(:final list, :final name) => ['remove', list.raw, name],
    },
];
