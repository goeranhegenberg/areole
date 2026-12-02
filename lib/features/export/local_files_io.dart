// Desktop/Android: verknüpfte Dateien für Pack & Go lesen.

import 'dart:io';
import 'dart:typed_data';

Future<Uint8List?> readLocalFile(String path) async {
  try {
    final f = File(path);
    if (!await f.exists()) return null;
    return await f.readAsBytes();
  } on FileSystemException {
    return null;
  }
}

Future<int?> localFileSize(String path) async {
  try {
    final f = File(path);
    return await f.exists() ? await f.length() : null;
  } on FileSystemException {
    return null;
  }
}
