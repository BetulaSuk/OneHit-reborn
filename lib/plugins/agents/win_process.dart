import 'dart:ffi';
import 'dart:io';

final _kernel = DynamicLibrary.open('kernel32.dll');
final _open = _kernel
    .lookupFunction<
      IntPtr Function(Uint32, Int32, Uint32),
      int Function(int, int, int)
    >('OpenProcess');
final _close = _kernel
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
final _times = _kernel
    .lookupFunction<
      Int32 Function(
        IntPtr,
        Pointer<Uint64>,
        Pointer<Uint64>,
        Pointer<Uint64>,
        Pointer<Uint64>,
      ),
      int Function(
        int,
        Pointer<Uint64>,
        Pointer<Uint64>,
        Pointer<Uint64>,
        Pointer<Uint64>,
      )
    >('GetProcessTimes');
final _heap = _kernel.lookupFunction<IntPtr Function(), int Function()>(
  'GetProcessHeap',
);
final _alloc = _kernel
    .lookupFunction<
      Pointer<Uint64> Function(IntPtr, Uint32, IntPtr),
      Pointer<Uint64> Function(int, int, int)
    >('HeapAlloc');
final _free = _kernel
    .lookupFunction<
      Int32 Function(IntPtr, Uint32, Pointer<Uint64>),
      int Function(int, int, Pointer<Uint64>)
    >('HeapFree');

final _shellExecute = DynamicLibrary.open('shell32.dll')
    .lookupFunction<
      IntPtr Function(
        IntPtr,
        Pointer<Uint16>,
        Pointer<Uint16>,
        Pointer<Uint16>,
        Pointer<Uint16>,
        Int32,
      ),
      int Function(
        int,
        Pointer<Uint16>,
        Pointer<Uint16>,
        Pointer<Uint16>,
        Pointer<Uint16>,
        int,
      )
    >('ShellExecuteW');

void openWindowsUrl(Uri url) {
  if (!Platform.isWindows) throw const OSError('Windows is required');
  final verb = 'open'.codeUnits;
  final address = url.toString().codeUnits;
  final heap = _heap();
  final block = _alloc(heap, 8, (verb.length + address.length + 2) * 2);
  if (block == nullptr) throw const OSError('Allocation failed');
  try {
    final text = block.cast<Uint16>();
    final target = text + verb.length + 1;
    text.asTypedList(verb.length).setAll(0, verb);
    target.asTypedList(address.length).setAll(0, address);
    final result = _shellExecute(0, text, target, nullptr, nullptr, 1);
    if (result <= 32) throw OSError('ShellExecuteW failed', result);
  } finally {
    _free(heap, 0, block);
  }
}

String? windowsProcessStart(int pid) {
  if (!Platform.isWindows || pid <= 0 || pid > 0xffffffff) return null;
  final handle = _open(0x1000, 0, pid); // PROCESS_QUERY_LIMITED_INFORMATION
  if (handle == 0) return null;
  try {
    final heap = _heap();
    final block = _alloc(heap, 0, 4 * sizeOf<Uint64>());
    if (block == nullptr) return null;
    try {
      if (_times(handle, block, block + 1, block + 2, block + 3) == 0 ||
          block[1] != 0) {
        return null;
      }
      return block.value.toString();
    } finally {
      _free(heap, 0, block);
    }
  } finally {
    _close(handle);
  }
}
