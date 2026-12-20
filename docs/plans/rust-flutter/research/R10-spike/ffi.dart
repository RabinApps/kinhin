import 'dart:ffi';
import 'dart:io';
final libc = DynamicLibrary.process();
final malloc = libc.lookupFunction<Pointer<Uint8> Function(IntPtr), Pointer<Uint8> Function(int)>('malloc');
final open = libc.lookupFunction<Int32 Function(Pointer<Uint8>, Int32, VarArgs<(Int32,)>), int Function(Pointer<Uint8>, int, int)>('open');
final flock = libc.lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>('flock');
Pointer<Uint8> cstr(String s) { final p = malloc(s.length + 1); p.asTypedList(s.length + 1)..setAll(0, s.codeUnits)..[s.length] = 0; return p; }
void main(List<String> a) {
  final p = cstr(a[0]); // O_RDWR|O_CREAT on macOS
  final fd1 = open(p, 0x42, 384), fd2 = open(p, 0x42, 384);
  print('ffi flock first=${flock(fd1, 6)} second in same process=${flock(fd2, 6)} (0 = got it, -1 = refused); mode=${FileStat.statSync(a[0]).modeString()}');
}
