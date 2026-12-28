import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'secret_box.dart';

final class _Blob extends Struct {
  @Uint32()
  external int size;
  external Pointer<Uint8> data;
}

typedef _CryptNative = Int32 Function(Pointer<_Blob>, Pointer<Void>,
    Pointer<Void>, Pointer<Void>, Pointer<Void>, Uint32, Pointer<_Blob>);
typedef _Crypt = int Function(Pointer<_Blob>, Pointer<Void>, Pointer<Void>,
    Pointer<Void>, Pointer<Void>, int, Pointer<_Blob>);

/// Windows data protection (DPAPI): the key belongs to the Windows account.
/// Holds nothing itself, so that it can be sent to another isolate.
class WindowsSecretBox implements SecretBox {
  static const _noInterface = 0x1;

  static final _Crypt _protect = DynamicLibrary.open('crypt32.dll')
      .lookupFunction<_CryptNative, _Crypt>('CryptProtectData');
  static final _Crypt _unprotect = DynamicLibrary.open('crypt32.dll')
      .lookupFunction<_CryptNative, _Crypt>('CryptUnprotectData');
  static final Pointer<Void> Function(Pointer<Void>) _free =
      DynamicLibrary.open('kernel32.dll').lookupFunction<
          Pointer<Void> Function(Pointer<Void>),
          Pointer<Void> Function(Pointer<Void>)>('LocalFree');

  @override
  Uint8List seal(Uint8List clear) => _run(_protect, clear);

  @override
  Uint8List open(Uint8List sealed) => _run(_unprotect, sealed);

  Uint8List _run(_Crypt function, Uint8List input) => using((arena) {
        final bytes = arena<Uint8>(input.isEmpty ? 1 : input.length);
        bytes.asTypedList(input.length).setAll(0, input);
        final source = arena<_Blob>()
          ..ref.size = input.length
          ..ref.data = bytes;
        final target = arena<_Blob>();
        final done = function(source, nullptr, nullptr, nullptr, nullptr,
            _noInterface, target);
        if (done == 0) throw const SecretBoxException();
        final result =
            Uint8List.fromList(target.ref.data.asTypedList(target.ref.size));
        _free(target.ref.data.cast());
        return result;
      });
}
