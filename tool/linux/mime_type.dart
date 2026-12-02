// Gibt den MIME-Typ von .mmap aus (für .desktop/MIME-XML der Linux-Pakete).
// Der Wert steht nur zentral in lib/format/mmap/format_ids.dart.
//   dart run tool/linux/mime_type.dart
import 'dart:io';

import 'package:areole/format/mmap/format_ids.dart';

void main() => stdout.writeln(mmapMimeType);
