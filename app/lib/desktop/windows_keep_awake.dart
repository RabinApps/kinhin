import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'keep_awake.dart';

/// Keeps Windows awake with a power request. Unlike `SetThreadExecutionState` it belongs to the process and not to a
/// thread, which Dart may change, and Windows ends it with the process. Every line here calls the system, so no test can
/// run it: it is left out of the coverage gate (coverage-exclusions.json).
final class WindowsKeepAwake implements KeepAwake {
  static final _kernel = DynamicLibrary.open('kernel32.dll');
  static final _create = _kernel.lookupFunction<_CreateNative, _Create>('PowerCreateRequest');
  static final _set = _kernel.lookupFunction<_ChangeNative, _Change>('PowerSetRequest');
  static final _close = _kernel.lookupFunction<_CloseNative, _Close>('CloseHandle');

  /// `PowerRequestSystemRequired`: the screen may turn off.
  static const _systemRequired = 1;
  static const _invalidHandle = -1;

  int? _request;

  @override
  void hold(String reason) {
    if (_request != null) return;
    final request = using((arena) {
      final context = arena<_ReasonContext>();
      // POWER_REQUEST_CONTEXT_VERSION, POWER_REQUEST_CONTEXT_SIMPLE_STRING.
      context.ref
        ..version = 0
        ..flags = 1
        ..reason = reason.toNativeUtf16(allocator: arena);
      return _create(context);
    });
    if (request == _invalidHandle) return;
    _set(request, _systemRequired);
    _request = request;
  }

  /// Closing the request also ends what it asked for.
  @override
  void release() {
    if (_request case final request?) _close(request);
    _request = null;
  }
}

typedef _CreateNative = IntPtr Function(Pointer<_ReasonContext> context);
typedef _Create = int Function(Pointer<_ReasonContext> context);
typedef _ChangeNative = Int32 Function(IntPtr request, Int32 type);
typedef _Change = int Function(int request, int type);
typedef _CloseNative = Int32 Function(IntPtr handle);
typedef _Close = int Function(int handle);

/// `REASON_CONTEXT`. Its last part is a union: a string, or the longer form that [rest] leaves room for.
final class _ReasonContext extends Struct {
  @Uint32()
  external int version;

  @Uint32()
  external int flags;

  external Pointer<Utf16> reason;

  @Array(2)
  external Array<IntPtr> rest;
}
