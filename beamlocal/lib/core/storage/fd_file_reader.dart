import 'dart:ffi';
import 'dart:io';

/// Opens a detached Android SAF descriptor as an independently owned file.
///
/// The descriptor comes from `FastFlowNativeBridge.openContentUriFd`. Opening
/// `/proc/self/fd/N` re-opens the underlying file with this app's own
/// credentials (it is NOT a `dup`), after which this helper closes the
/// detached descriptor to avoid leaking it.
///
/// Known limitation: because the file is re-opened, the open can be refused
/// for content another app's provider shares through a URI grant (private
/// app files, some cloud-backed providers), and the result may not be
/// seekable. Verify on Android 11, 13 and 14 with Downloads, Drive and
/// third-party providers. If it fails, read the descriptor natively (for
/// example `read` via FFI on the original fd) instead of re-opening it.
final class FdFileReader {
  FdFileReader._();

  static final DynamicLibrary _libc = DynamicLibrary.open('libc.so');
  static final int Function(int) _closeFd = _libc
      .lookupFunction<Int32 Function(Int32), int Function(int)>('close');

  static Future<RandomAccessFile> open(int fileDescriptor) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('Detached SAF file descriptors are supported on Android only.');
    }
    if (fileDescriptor < 0) {
      throw RangeError.value(fileDescriptor, 'fileDescriptor', 'Must be a non-negative fd.');
    }

    RandomAccessFile? openedFile;
    Object? openFailure;
    try {
      openedFile = await File('/proc/self/fd/$fileDescriptor').open(mode: FileMode.read);
    } catch (error) {
      openFailure = error;
      rethrow;
    } finally {
      final closeResult = _closeFd(fileDescriptor);
      if (closeResult != 0 && openFailure == null) {
        await openedFile?.close();
        throw FileSystemException(
          'Could not close the detached SAF descriptor.',
          '/proc/self/fd/$fileDescriptor',
        );
      }
    }
    return openedFile;
  }

  static void closeDetached(int fileDescriptor) {
    if (!Platform.isAndroid) {
      throw UnsupportedError('Detached SAF file descriptors are supported on Android only.');
    }
    if (fileDescriptor < 0) throw RangeError.value(fileDescriptor, 'fileDescriptor');
    if (_closeFd(fileDescriptor) != 0) {
      throw FileSystemException('Could not close the detached SAF descriptor.');
    }
  }
}
