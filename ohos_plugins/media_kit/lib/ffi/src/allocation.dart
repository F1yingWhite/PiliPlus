import 'dart:ffi';
import 'dart:io' show Platform;

typedef _CallocNative = Pointer<Void> Function(IntPtr num, IntPtr size);
typedef _CallocDart = Pointer<Void> Function(int num, int size);
typedef _FreeNative = Void Function(Pointer<Void> ptr);
typedef _FreeDart = void Function(Pointer<Void> ptr);

class _CallocAllocator implements Allocator {
  const _CallocAllocator();

  static _CallocDart? _callocFn;
  static _FreeDart? _freeFn;
  static bool _resolved = false;

  static void _ensureResolved() {
    if (_resolved) return;
    _resolved = true;
    try {
      final lib = Platform.isWindows
          ? DynamicLibrary.open('ucrtbase.dll')
          : DynamicLibrary.process();
      _callocFn = lib.lookupFunction<_CallocNative, _CallocDart>('calloc');
      _freeFn = lib.lookupFunction<_FreeNative, _FreeDart>('free');
    } catch (_) {
      _callocFn = null;
      _freeFn = null;
    }
  }

  @override
  Pointer<T> allocate<T extends NativeType>(int byteCount, {int? alignment}) {
    _ensureResolved();
    final fn = _callocFn;
    if (fn == null || byteCount <= 0) {
      return nullptr.cast<T>();
    }
    return fn(byteCount, 1).cast<T>();
  }

  @override
  void free(Pointer pointer) {
    if (pointer == nullptr) return;
    _ensureResolved();
    _freeFn?.call(pointer.cast<Void>());
  }
}

/// Zero-initialized native memory allocator compatible with `media_kit/ffi`.
const Allocator calloc = _CallocAllocator();
