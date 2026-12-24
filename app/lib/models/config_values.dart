import 'package:kinhin_schema/kinhin_schema.dart';

/// Whether a switch of `config.yaml` is on: YAML also has words for it. [otherwise] when the file does not say.
bool isOn(Toggle? toggle, {bool otherwise = false}) => switch (toggle?.value) {
  null => otherwise,
  final bool value => value,
  final value => const {'true', 'yes', 'on'}.contains('$value'.toLowerCase()),
};
