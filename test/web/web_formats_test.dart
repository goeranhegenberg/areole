// Web: Formate und File System Access (Chromium) – Öffnen mit Schreib-Handle,
// Strg+S schreibt in die Datei zurück statt herunterzuladen, „Speichern unter"
// über den Browser-Dialog, Drag & Drop erkennt am Inhalt, Start der
// installierten Web-App mit einer Datei.

import 'dart:typed_data';

import 'package:areole/document/map_document.dart';
import 'package:areole/document/map_file_hooks.dart';
import 'package:areole/features/files/files_feature.dart';
import 'package:areole/features/shell/status_bar.dart';
import 'package:areole/features/shell/workspace.dart';
import 'package:areole/features/web/web_feature.dart';
import 'package:areole/features/web/web_file_service.dart';
import 'package:areole/format/browser_files.dart';
import 'package:areole/format/formats.dart';
import 'package:areole/format/mmap/mmap_template.dart';
import 'package:areole/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Nachbildung der File System Access API.
class _FakeAccess {
  final Map<Object, Uint8List> disk = {};
  ({String name, Uint8List bytes})? nextOpen;
  String? nextSaveName;
  int handles = 0;

  WebFileAccess get access => WebFileAccess(
        available: true,
        pickOpen: (accept, {description = ''}) async {
          final f = nextOpen;
          if (f == null) return null;
          final h = 'handle-${handles++}';
          disk[h] = f.bytes;
          return (name: f.name, bytes: f.bytes, handle: h as Object);
        },
        pickSave: (name, {required description, required mimeType, required extensions}) async {
          final chosen = nextSaveName ?? name;
          final h = 'handle-${handles++}';
          disk[h] = Uint8List(0);
          return (name: chosen, handle: h as Object);
        },
        write: (handle, bytes) async => disk[handle] = bytes,
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BrowserFiles files;
  late _FakeAccess fake;
  late List<String> downloads;
  late WebMapFileService service;
  final areole = MapFormats.instance.native;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    files = BrowserFiles();
    fake = _FakeAccess();
    downloads = [];
    service = WebMapFileService(
      files: files,
      download: (name, bytes, mime) async => downloads.add(name),
      pick: (_) async => null,
      access: fake.access,
      preview: (_) async => null,
    )..install();
  });

  tearDown(() {
    MapFileHooks.onOpenRequested = null;
    MapFileHooks.onSaveRequested = null;
    MapFileHooks.onPickSavePath = null;
    MapFileHooks.onPickOpenPath = null;
    MapFileHooks.saveInPlace = null;
    RecentFiles.isAvailable = null;
    RecentFiles.describeLocation = null;
    StatusBar.describePath = null;
  });

  test('Öffnen mit Handle: Strg+S schreibt in die Datei zurück', () async {
    fake.nextOpen = (
      name: 'Ideen.areole',
      bytes: areole.write(MmapTemplate.newMap(rootText: 'Ideen')),
    );
    final path = await MapFileHooks.onPickOpenPath!();
    expect(service.writesBack(path!), isTrue);
    final doc = await MapDocument.open(path);
    doc.insertSubtopic(text: 'Zelt', edit: false);
    await doc.save();
    expect(downloads, isEmpty, reason: 'kein Download nötig');
    final written = fake.disk['handle-0']!;
    expect(areole.read(written).root.children.single.text, 'Zelt');
  });

  test('„Speichern unter" über den Browser-Dialog, Name vom Browser', () async {
    final doc = MapDocument(map: MmapTemplate.newMap(rootText: 'Plan'), title: 'Plan');
    fake.nextSaveName = 'Plan 2027.areole';
    final target = await MapFileHooks.onPickSavePath!(doc, 'Plan.areole');
    expect(BrowserFiles.nameOf(target!), 'Plan 2027.areole');
    await doc.save(asPath: target);
    expect(doc.title, 'Plan 2027');
    expect(MapFormats.instance.detect(fake.disk['handle-0']!)?.id, 'areole');
    expect(downloads, isEmpty);
  });

  test('Drag & Drop erkennt am Inhalt; Start mit Datei behält das Handle', () async {
    final ws = createWorkspace();
    registerFilesFeature(ws, service: service, lifecycle: false);
    final web = registerWebFeature(ws, service, browser: false);
    final bytes = areole.write(MmapTemplate.newMap(rootText: 'Ohne Endung'));
    final rejected = await web.openDropped([
      (name: 'anhang', bytes: bytes),
      (name: 'foto.png', bytes: Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0, 0])),
    ]);
    expect(rejected, ['foto.png']);
    expect(ws.tabs.single.document.map.root.text, 'Ohne Endung');

    await web.openLaunched([(name: 'Start.areole', bytes: bytes, handle: 'h-start')]);
    final path = ws.current!.document.path!;
    expect(service.writesBack(path), isTrue);
    expect(StatusBar.describePath!(path), contains('schreibt in die Datei'));
  });
}
