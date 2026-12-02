// Screenshots der ganzen App aus Widget-Tests (RepaintBoundary um die App).

import 'dart:io';
import 'dart:ui' as ui;

import 'package:areole/features/shell/workspace.dart';
import 'package:areole/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

final GlobalKey appShotKey = GlobalKey(debugLabel: 'AppShot');

/// App mit Screenshot-Rahmen.
Widget shotApp(Workspace ws) => RepaintBoundary(
  key: appShotKey,
  child: AreoleApp(workspace: ws),
);

/// Schreibt die App als PNG nach `build/shots/<name>.png`.
Future<void> captureApp(WidgetTester tester, String name) async {
  final boundary =
      appShotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(
      pixelRatio: tester.view.devicePixelRatio,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final f = File('build/shots/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
}
