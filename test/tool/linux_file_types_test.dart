// Linux-Dateizuordnung (.deb, tar.gz, Snap) passt zur Format-Registry:
// MIME-XML (`tool/linux/com.intsode.areole.mime.xml.in`), `.desktop`
// (`MimeType=`) und AppStream (`<provides>`) nennen dieselben Typen, jede
// lesbare Endung (ohne reinen Text und Map-Teile) hat einen Typ, und die
// Magic für .areole trifft echte .areole-Dateien (Eintrag `mimetype` ab
// Byte 30, MIME-Typ ab Byte 38).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:areole/format/areole/areole_format.dart';
import 'package:areole/format/codec/map_formats.dart';
import 'package:areole/format/mmap/format_ids.dart';
import 'package:areole/model/mind_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

/// Typen, die Ubuntu 24.04 (shared-mime-info 2.4) für diese Endungen schon
/// kennt – die MIME-XML definiert sie nicht neu. Wert: Typ + Aliase.
const _systemTypes = {
  'opml': ('text/x-opml+xml', {'text/x-opml'}),
  'md': ('text/markdown', {'text/x-markdown'}),
  'markdown': ('text/markdown', {'text/x-markdown'}),
};

/// Lesbare Endungen ohne Linux-Zuordnung: reiner Text (sonst stünde Areole
/// bei jeder .txt-Datei unter „Öffnen mit"), Map-Teile (Bibliothek) und
/// Dokumente anderer Programme, die Areole nur importiert (Word, Project-XML,
/// MPX) – sonst stünde Areole bei jedem .docx/.xml unter „Öffnen mit".
const _withoutType = {'txt', 'mmmp', 'docx', 'xml', 'mpx'};

/// Eigener Untertyp statt des allgemeinen Typs des Formats.
const _subtypes = {'application/x-jsoncanvas': 'application/json'};

List<int> _unescape(String v) {
  final out = <int>[];
  for (var i = 0; i < v.length; i++) {
    if (v[i] == r'\' && i + 3 < v.length && RegExp(r'^[0-7]{3}$').hasMatch(v.substring(i + 1, i + 4))) {
      out.add(int.parse(v.substring(i + 1, i + 4), radix: 8));
      i += 3;
    } else {
      out.addAll(utf8.encode(v[i]));
    }
  }
  return out;
}

/// `<match type="string">` mit Unter-Matches (UND) auf [bytes] anwenden.
bool _matches(XmlElement m, Uint8List bytes) {
  expect(m.getAttribute('type'), 'string');
  final value = _unescape(m.getAttribute('value')!);
  final off = m.getAttribute('offset')!.split(':').map(int.parse).toList();
  final from = off.first, to = off.length > 1 ? off[1] : off.first;
  var hit = false;
  for (var o = from; o <= to && o + value.length <= bytes.length; o++) {
    var ok = true;
    for (var k = 0; k < value.length; k++) {
      if (bytes[o + k] != value[k]) {
        ok = false;
        break;
      }
    }
    if (ok) {
      hit = true;
      break;
    }
  }
  if (!hit) return false;
  final subs = m.childElements.where((e) => e.name.local == 'match').toList();
  return subs.isEmpty || subs.any((s) => _matches(s, bytes));
}

bool _magic(XmlElement type, Uint8List bytes) {
  final magic = type.childElements.where((e) => e.name.local == 'magic');
  return magic.any((mg) => mg.childElements
      .where((e) => e.name.local == 'match')
      .any((m) => _matches(m, bytes)));
}

void main() {
  final xmlText = File('tool/linux/com.intsode.areole.mime.xml.in')
      .readAsStringSync()
      .replaceAll('@MIME@', mmapMimeType);
  final desktop =
      File('tool/linux/com.intsode.areole.desktop.in').readAsStringSync();
  final metainfo = File('tool/linux/com.intsode.areole.metainfo.xml.in')
      .readAsStringSync()
      .replaceAll('@MIME@', mmapMimeType)
      .replaceAll('@VERSION@', '1.0.0')
      .replaceAll('@DATE@', '2026-01-01');
  final doc = XmlDocument.parse(xmlText);
  final types = {
    for (final t in doc.rootElement.childElements
        .where((e) => e.name.local == 'mime-type'))
      t.getAttribute('type')!: t,
  };
  Set<String> globsOf(XmlElement t) => {
        for (final g in t.childElements.where((e) => e.name.local == 'glob'))
          g.getAttribute('pattern')!,
      };
  final desktopTypes = desktop
      .split('\n')
      .firstWhere((l) => l.startsWith('MimeType='))
      .trim()
      .substring('MimeType='.length)
      .replaceAll('@MIME@', mmapMimeType)
      .split(';')
      .where((s) => s.isNotEmpty)
      .toList();

  /// Linux-Typ je Endung (eigene Definition oder System).
  String? typeFor(String ext) {
    for (final e in types.entries) {
      if (globsOf(e.value).contains('*.$ext')) return e.key;
    }
    return _systemTypes[ext]?.$1;
  }

  test('MIME-XML: wohlgeformt, Namensraum, @MIME@ nur als Platzhalter', () {
    expect(doc.rootElement.name.local, 'mime-info');
    expect(doc.rootElement.getAttribute('xmlns'),
        'http://www.freedesktop.org/standards/shared-mime-info');
    expect(types.keys, contains(mmapMimeType));
    // Die Kennung des .mmap-Typs steht nicht im Klartext in der Vorlage.
    expect(File('tool/linux/com.intsode.areole.mime.xml.in').readAsStringSync(),
        isNot(contains(mmapMimeType)));
    for (final t in types.values) {
      expect(globsOf(t), isNotEmpty, reason: t.getAttribute('type'));
      expect(t.childElements.where((e) => e.name.local == 'comment'), isNotEmpty);
    }
  });

  test('Jede lesbare Endung hat einen Linux-Typ, passend zur Registry', () {
    for (final f in MapFormats.instance.readable) {
      for (final ext in f.extensions) {
        if (_withoutType.contains(ext)) continue;
        final t = typeFor(ext);
        expect(t, isNotNull, reason: '.$ext (${f.id}) ohne Linux-Typ');
        if (ext == 'mmat') {
          // Vorlagen tragen unter Linux den Typ von .mmap (gleiches ZIP).
          expect(t, mmapMimeType);
          continue;
        }
        final aliases = {
          t!,
          ...?_systemTypes[ext]?.$2,
          if (_subtypes[t] != null) _subtypes[t]!,
        };
        expect(f.mimeTypes.toSet().intersection(aliases), isNotEmpty,
            reason: '.$ext: Linux-Typ passt nicht zu den MIME-Typen von ${f.id}');
      }
    }
    // Gleiche Endungen wie Windows „Öffnen mit" (plus .areole).
    final ps1 = File('tool/install_windows.ps1').readAsStringSync();
    final line = ps1.split('\n').firstWhere((l) => l.contains(r'$openWithTypes ='));
    for (final m in RegExp(r"'\.([a-z0-9]+)'").allMatches(line)) {
      expect(typeFor(m.group(1)!), isNotNull, reason: '.${m.group(1)}');
    }
    expect(typeFor('areole'), areoleMimeType);
    expect(typeFor('mmap'), mmapMimeType);
  });

  test('.desktop und AppStream nennen genau die Typen', () {
    expect(desktopTypes.toSet().length, desktopTypes.length, reason: 'doppelt');
    final expected = {
      ...types.keys,
      for (final s in _systemTypes.values) s.$1,
    };
    expect(desktopTypes.toSet(), expected);
    expect(desktopTypes.first, areoleMimeType);
    final provides = XmlDocument.parse(metainfo)
        .findAllElements('mediatype')
        .map((e) => e.innerText)
        .toSet();
    expect(provides, expected);
  });

  test('.areole: Unterklasse von ZIP, eigenes Dateisymbol, Magic trifft', () {
    final t = types[areoleMimeType]!;
    expect(
        t.childElements
            .firstWhere((e) => e.name.local == 'sub-class-of')
            .getAttribute('type'),
        'application/zip');
    final icon = t.childElements
        .firstWhere((e) => e.name.local == 'icon')
        .getAttribute('name')!;
    expect(File('tool/icon/make_document_icon.py').readAsStringSync(),
        contains("LINUX_NAME = '$icon'"));
    expect(File('tool/linux/package.sh').readAsStringSync(),
        contains('make_document_icon.py" linux'));

    final fixture = File('test/fixtures/areole/feldtest.areole').readAsBytesSync();
    expect(_magic(t, fixture), isTrue);
    expect(ascii.decode(fixture.sublist(30, 38)), 'mimetype');
    final written = const AreoleFormat()
        .write(MindMap(root: Topic(id: 'r', text: 'Linux')));
    expect(_magic(t, written), isTrue);
    expect(ascii.decode(written.sublist(38, 38 + areoleMimeType.length)),
        areoleMimeType);
    // Andere ZIP-Formate treffen sie nicht.
    for (final other in [
      'test/fixtures/xmind/xmind27_sommerfest_gespeichert.xmind',
      'test/fixtures/simplemind/gartenfest.smmx',
      'test/fixtures/beispiele/feldtest.mmap',
    ]) {
      final f = File(other);
      if (f.existsSync()) expect(_magic(t, f.readAsBytesSync()), isFalse, reason: other);
    }
  });

  test('.mm: Magic erkennt FreeMind und Freeplane (Endung teilt sich mit Objective-C++)', () {
    final t = types['application/x-freemind']!;
    for (final f in [
      'test/fixtures/freeplane/freemind_1_0_1.mm',
      'test/fixtures/freeplane/freeplane_1_13.mm',
    ]) {
      expect(_magic(t, File(f).readAsBytesSync()), isTrue, reason: f);
    }
    expect(_magic(t, Uint8List.fromList(utf8.encode('#import <Foundation/Foundation.h>\n'))),
        isFalse);
  });

  test('tar.gz: install.sh/uninstall.sh registrieren und entfernen Typen und Symbole', () {
    final install = File('tool/linux/tgz/install.sh').readAsStringSync();
    final uninstall = File('tool/linux/tgz/uninstall.sh').readAsStringSync();
    expect(install, contains(r'share/mime/packages/$id.xml'));
    expect(install, contains('update-mime-database'));
    expect(install, contains('hicolor'));
    expect(uninstall, contains(r'mime/packages/$id.xml'));
    expect(uninstall, contains('application-vnd.intsode.areole+zip.png'));
  });
}
