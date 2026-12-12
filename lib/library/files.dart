import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'io.dart';

/// Where an export was saved. [path] is null when the platform only hands back
/// a content URI (Android's "Create document" screen).
typedef SavedFile = ({Uri uri, String? path});

/// The system save and open dialogs for library files. The only place Maku
/// touches file_picker, so tests swap in [FakeLibraryFiles].
abstract class LibraryFiles {
  /// Largest file [open] reads. A library with thousands of titles is well
  /// under a megabyte.
  static const maxBytes = 20 * 1024 * 1024;

  /// Asks where to save [bytes] as [fileName]. Null when cancelled.
  Future<SavedFile?> save(String fileName, Uint8List bytes);

  /// Asks for a file and reads it. Null when cancelled. Throws
  /// [LibraryFormatException] for a file over [maxBytes].
  Future<String?> open();
}

class SystemLibraryFiles implements LibraryFiles {
  const SystemLibraryFiles();

  @override
  Future<SavedFile?> save(String fileName, Uint8List bytes) async {
    // Every desktop implementation writes the bytes itself and returns a file
    // URI; Android writes through the "Create document" screen.
    final uri = await FilePicker.saveFile(dialogTitle: 'Export library', fileName: fileName, bytes: bytes, mimeType: 'application/json');
    if (uri == null) return null;
    return (uri: uri, path: uri.scheme == 'file' ? uri.toFilePath() : null);
  }

  @override
  Future<String?> open() async {
    // Any type: some Android file managers don't tag .json and would grey it
    // out under an extension filter. The parser checks the content instead.
    final file = await FilePicker.pickFile(dialogTitle: 'Import library');
    if (file == null) return null;
    final length = await file.length();
    if (length != null && length > LibraryFiles.maxBytes) {
      throw const LibraryFormatException(LibraryFormatProblem.tooLarge);
    }
    final bytes = await file.readAsBytes();
    return decodeLibraryBytes(bytes);
  }
}

/// Decodes a picked file as UTF-8, refusing anything over the size limit.
String decodeLibraryBytes(Uint8List bytes) {
  if (bytes.length > LibraryFiles.maxBytes) throw const LibraryFormatException(LibraryFormatProblem.tooLarge);
  try {
    return const Utf8Decoder().convert(bytes);
  } on FormatException {
    throw const LibraryFormatException(LibraryFormatProblem.notLibrary);
  }
}

/// Records saves and serves a canned file to open, for tests.
class FakeLibraryFiles implements LibraryFiles {
  FakeLibraryFiles({this.toOpen, this.cancel = false});

  /// What [open] returns: a String, raw bytes (Uint8List), or null.
  Object? toOpen;
  bool cancel;
  final saved = <String, Uint8List>{};

  @override
  Future<SavedFile?> save(String fileName, Uint8List bytes) async {
    if (cancel) return null;
    saved[fileName] = bytes;
    final path = '/tmp/$fileName';
    return (uri: Uri.file(path), path: path);
  }

  @override
  Future<String?> open() async => switch (toOpen) {
    _ when cancel => null,
    final String text => text,
    final Uint8List bytes => decodeLibraryBytes(bytes),
    _ => null,
  };
}
