// Fensterkanal (lib/features/files/window_bridge.dart): macOS hebt Dateien aus
// dem Finder auf, bis Dart mit `ready` zuhört – sonst blieben sie auf der
// Startseite liegen (der erste `setTitle` kommt erst bei einer Änderung).

import 'package:areole/features/files/window_bridge.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('areole/window');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  List<String> callsFor(TargetPlatform platform, List<List<String>> opened) {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    debugDefaultTargetPlatformOverride = platform;
    try {
      WindowBridge().listen(opened.add);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    return calls;
  }

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('macOS: listen meldet ready, Dateien aus dem Finder kommen an',
      () async {
    final opened = <List<String>>[];
    final calls = callsFor(TargetPlatform.macOS, opened);
    expect(calls, ['ready']);
    await messenger.handlePlatformMessage(
      'areole/window',
      const StandardMethodCodec().encodeMethodCall(
          const MethodCall('openFiles', ['/tmp/a.mmap'])),
      (_) {},
    );
    expect(opened, [
      ['/tmp/a.mmap']
    ]);
  });

  test('Windows/Linux: kein ready (dort startet ein zweiter Prozess)', () {
    expect(callsFor(TargetPlatform.windows, []), isEmpty);
    expect(callsFor(TargetPlatform.linux, []), isEmpty);
  });

  test('ohne native Gegenstelle kein Fehler', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      WindowBridge().listen((_) {});
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    await Future<void>.delayed(Duration.zero);
  });
}
