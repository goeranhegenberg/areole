// Lädt die echten Schriften (Inter + Material Icons) in Widget-Tests, damit
// Textmessung und Screenshots der App entsprechen.

import 'dart:io';

import 'package:flutter/services.dart';

bool _loaded = false;

Future<ByteData> _bytes(String path) async {
  final b = await File(path).readAsBytes();
  return ByteData.view(b.buffer);
}

Future<void> loadAppFonts() async {
  if (_loaded) return;
  _loaded = true;
  final inter = FontLoader('Inter');
  for (final f in [
    'Regular',
    'Italic',
    'Medium',
    'SemiBold',
    'Bold',
    'BoldItalic',
  ]) {
    inter.addFont(_bytes('assets/fonts/Inter-$f.ttf'));
  }
  await inter.load();
  // Ersatz für Segoe UI außerhalb von Windows (gebündelt).
  final selawik = FontLoader('Selawik');
  for (final f in ['Regular', 'Semibold', 'Bold']) {
    selawik.addFont(_bytes('assets/fonts/Selawik-$f.ttf'));
  }
  await selawik.load();
  final root = Platform.environment['FLUTTER_ROOT'] ?? r'P:\programs\flutter';
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
  );
  if (icons.existsSync()) {
    final mi = FontLoader('MaterialIcons')..addFont(_bytes(icons.path));
    await mi.load();
  }
  // Windows-Systemschriften aus .mmap-Dateien (Segoe UI …), damit
  // Messung und Screenshots wie in der echten App aussehen.
  if (Platform.isWindows) {
    const system = {
      'Segoe UI': ['segoeui', 'segoeuib', 'segoeuii', 'segoeuiz', 'seguisb'],
      'Georgia': ['georgia', 'georgiab', 'georgiai', 'georgiaz'],
      'Verdana': ['verdana', 'verdanab', 'verdanai', 'verdanaz'],
    };
    for (final e in system.entries) {
      final files = [for (final n in e.value) File('C:/Windows/Fonts/$n.ttf')]
          .where((f) => f.existsSync())
          .toList();
      if (files.isEmpty) continue;
      final loader = FontLoader(e.key);
      for (final f in files) {
        loader.addFont(_bytes(f.path));
      }
      await loader.load();
    }
  }
}
