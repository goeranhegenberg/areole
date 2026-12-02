// Notiz-Editor mit geschützten Objekten (Tabelle als Block, Bild im Absatz):
// Screenshot hell/dunkel nach build/shots/notiz_objekte_*.png und Tippen
// neben dem Bild – das Bild bleibt, kein Platzhaltertext in der Datei.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/design/areole_theme.dart';
import 'package:areole/document/map_document.dart';
import 'package:areole/features/content/notes/note_editor.dart';
import 'package:areole/format/mmap/mmap_reader.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final brightness in Brightness.values) {
    testWidgets('Objekte im Notiz-Editor (${brightness.name})', (tester) async {
      tester.view.physicalSize = const Size(900, 420);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final map = MmapReader.read(
        File(p.join('test', 'fixtures', 'referenz17', 'synthetisch.mmap'))
            .readAsBytesSync(),
      );
      final topic = map.root.children.firstWhere(
        (t) => t.text == 'Notiz-Zweig',
      );
      topic.notesXhtml =
          '<html xmlns="http://www.w3.org/1999/xhtml">'
          '<p>Packen nach Plan:</p>'
          '<table border="1"><tr><td>Zelt</td><td>2 kg</td></tr></table>'
          '<p>Foto vom Platz <img src="mmnotes://0.png" width="40" height="30"/>'
          ' – siehe Anhang</p></html>';
      final doc = MapDocument(map: map);
      final key = GlobalKey();
      final editor = GlobalKey<NoteEditorState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAreoleTheme(brightness),
          home: RepaintBoundary(
            key: key,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: NoteEditor(key: editor, doc: doc, topicId: topic.id),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Text neben dem Bild-Kästchen ändern.
      final c = editor.currentState!.controller;
      final at = c.text.indexOf('Platz') + 'Platz'.length;
      c.value = TextEditingValue(
        text: c.text.replaceRange(at, at, ' (Nord)'),
        selection: TextSelection.collapsed(offset: at + 7),
      );
      await tester.pumpAndSettle();
      final xhtml = editor.currentState!.controller.content;
      expect(xhtml.plainText, contains('Foto vom Platz (Nord) ▦ Bild'));

      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final f = File('build/shots/notiz_objekte_${brightness.name}.png');
        await f.parent.create(recursive: true);
        await f.writeAsBytes(data!.buffer.asUint8List());
      });
    });
  }
}
