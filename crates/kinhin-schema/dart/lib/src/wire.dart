import 'dart:convert';

/// Reads one value from decoded JSON, or throws a [FormatException].
typedef Reader<T> = T Function(Object? json);

T _read<T>(Object? json, String expected) =>
    json is T ? json : throw FormatException('expected $expected, found ${_kind(json)}');

// Names the kind and not the value, which may be a token.
String _kind(Object? json) => switch (json) {
  null => 'null',
  bool() => 'a Boolean',
  num() => 'a number',
  String() => 'text',
  List() => 'a list',
  _ => 'an object',
};

/// Reads a Boolean.
bool readBool(Object? json) => _read(json, 'a Boolean');

/// Reads a whole number; `4.0` is not one.
int readInt(Object? json) => _read(json, 'a whole number');

/// Reads any number.
double readDouble(Object? json) => _read<num>(json, 'a number').toDouble();

/// Reads text.
String readString(Object? json) => _read(json, 'text');

/// Reads an object.
Map<String, Object?> readObject(Object? json) => _read(json, 'an object');

/// Reads a list of what [reader] reads.
Reader<List<T>> listOf<T>(Reader<T> reader) => (json) {
  final list = _read<List<Object?>>(json, 'a list');
  return [for (final (index, value) in list.indexed) _at('[$index]', () => reader(value))];
};

/// Reads an object used as a map from text to what [reader] reads.
Reader<Map<String, T>> mapOf<T>(Reader<T> reader) =>
    (json) => {for (final MapEntry(:key, :value) in readObject(json).entries) key: _at(key, () => reader(value))};

/// Reads null as null and anything else with [reader].
Reader<T?> nullable<T>(Reader<T> reader) =>
    (json) => json == null ? null : reader(json);

/// Reads a key that must be there.
T readField<T>(Map<String, Object?> object, String key, Reader<T> reader) {
  if (!object.containsKey(key)) throw FormatException('$key: missing');
  return _at(key, () => reader(object[key]));
}

/// Reads a key that may be absent or null.
T? readOptional<T>(Map<String, Object?> object, String key, Reader<T> reader) =>
    _at(key, () => nullable(reader)(object[key]));

/// Puts the place in front of the error, so the message reads `records: [0]: phase: expected text, found null`.
T _at<T>(String place, T Function() read) {
  try {
    return read();
  } on FormatException catch (error) {
    throw FormatException('$place: ${error.message}');
  }
}

/// A date as Swift encodes it by default: a JSON number of seconds since 2001-01-01T00:00:00Z.
extension type const ReferenceDate(double seconds) {
  /// Reads the JSON form.
  factory ReferenceDate.fromJson(Object? json) => ReferenceDate(readDouble(json));

  /// The date as this type.
  factory ReferenceDate.fromDateTime(DateTime date) =>
      ReferenceDate(date.difference(_epoch).inMicroseconds / Duration.microsecondsPerSecond);

  static final DateTime _epoch = DateTime.utc(2001);

  /// The date in UTC, to the microsecond.
  DateTime toDateTime() => _epoch.add(Duration(microseconds: (seconds * Duration.microsecondsPerSecond).round()));
}

/// A date as ISO 8601 text in UTC with whole seconds. On the wire only `bench_status` uses it.
extension type const Iso8601Date._(String text) {
  /// Reads the JSON form, such as `2026-12-20T16:41:32Z`.
  factory Iso8601Date.fromJson(Object? json) {
    final text = readString(json);
    if (!_form.hasMatch(text)) throw const FormatException('expected a date such as 2026-12-20T16:41:32Z');
    return Iso8601Date._(text);
  }

  static final RegExp _form = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$');

  /// The date in UTC.
  DateTime toDateTime() => DateTime.parse(text);
}

/// An envelope's payload: a JSON document that crosses the wire as base64 text, not as a nested object.
extension type const Base64Json._(String text) {
  /// Reads the JSON form of the envelope's field.
  factory Base64Json.fromJson(Object? json) {
    final text = readString(json);
    base64.decode(text);
    return Base64Json._(text);
  }

  /// Encodes a document: anything `jsonEncode` takes.
  factory Base64Json.encode(Object? document) => Base64Json._(base64.encode(utf8.encode(jsonEncode(document))));

  /// The decoded document. Throws a [FormatException] when it is not JSON.
  Object? decode() => jsonDecode(utf8.decode(base64.decode(text)));
}

/// Any scalar, for a config key that takes text: `name: 123` is the name `123`. [value] is a bool, num or String.
extension type const Scalar._(Object value) {
  /// Wraps a bool.
  const Scalar.ofBool(bool value) : this._(value);

  /// Wraps a number.
  const Scalar.ofNumber(num value) : this._(value);

  /// Wraps text.
  const Scalar.ofText(String value) : this._(value);

  /// Reads the JSON form.
  factory Scalar.fromJson(Object? json) => switch (json) {
    bool() || num() || String() => Scalar._(json!),
    _ => throw FormatException('expected one value, found ${_kind(json)}'),
  };
}

/// A Boolean config key's value: a bool, or text such as `yes`, `no`, `on` and `off`.
extension type const Toggle._(Object value) {
  /// Wraps a bool.
  const Toggle.ofBool(bool value) : this._(value);

  /// Wraps text.
  const Toggle.ofText(String value) : this._(value);

  /// Reads the JSON form.
  factory Toggle.fromJson(Object? json) => switch (json) {
    bool() || String() => Toggle._(json!),
    _ => throw FormatException('expected a Boolean, found ${_kind(json)}'),
  };
}
