import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// The user that the app runs as. macOS and Linux only.
int userId() => DynamicLibrary.process().lookupFunction<Uint32 Function(), int Function()>('getuid')();

/// Whether the user may write into the folder at [path]. macOS and Linux only.
bool canWrite(String path) {
  const write = 2;
  final access = DynamicLibrary.process()
      .lookupFunction<Int32 Function(Pointer<Utf8>, Int32), int Function(Pointer<Utf8>, int)>('access');
  final name = path.toNativeUtf8();
  try {
    return access(name, write) == 0;
  } finally {
    malloc.free(name);
  }
}
