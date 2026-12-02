// Mac-Bedienung: ⌘ statt Strg, Mac-Schreibweise der Kürzel
// (lib/design/platform_keys.dart, CommandRegistry.handleKey).

import 'package:areole/features/shell/commands.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  const save = SingleActivator(LogicalKeyboardKey.keyS, control: true);
  const saveAs = SingleActivator(
    LogicalKeyboardKey.keyS,
    control: true,
    shift: true,
  );
  const clear = SingleActivator(LogicalKeyboardKey.space, control: true);

  test('außerhalb des Mac bleibt alles bei Strg', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(macShortcuts, isFalse);
    expect(formatShortcut(saveAs), 'Strg+Umschalt+S');
    expect(keysText('Rückgängig mit Strg+Z.'), 'Rückgängig mit Strg+Z.');
    final b = platformBindings({save: () {}});
    expect(b.length, 1);
  });

  test('Mac: Strg wird ⌘, Anzeige in Mac-Schreibweise', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(macShortcuts, isTrue);
    expect(formatShortcut(save), '⌘S');
    expect(formatShortcut(saveAs), '⇧⌘S');
    expect(
      formatShortcut(
        const SingleActivator(
          LogicalKeyboardKey.arrowUp,
          control: true,
          alt: true,
        ),
      ),
      '⌥⌘↑',
    );
    expect(formatShortcut(const SingleActivator(LogicalKeyboardKey.enter)), '↩');
    // ⌘Leertaste gehört Spotlight: bleibt ⌃.
    expect(macCommandVariant(clear), isNull);
    expect(formatShortcut(clear), '⌃Leertaste');
    expect(macCommandVariant(saveAs)!.meta, isTrue);
    expect(macCommandVariant(saveAs)!.control, isFalse);
  });

  test('Mac: Kürzel in Texten', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(keysText('Rückgängig mit Strg+Z.'), 'Rückgängig mit ⌘Z.');
    expect(keysText('Seitenleiste (Strg+Umschalt+F1)'), 'Seitenleiste (⇧⌘F1)');
    expect(keysText('Gantt (Strg+Alt+G)'), 'Gantt (⌥⌘G)');
    expect(keysText('Formatierung löschen (Strg+Leertaste)'),
        'Formatierung löschen (⌃Leertaste)');
    expect(keysText('Neue Map (Strg+N)'), 'Neue Map (⌘N)');
  });

  test('Mac: Bindungen bekommen das ⌘-Gegenstück, Strg bleibt', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final b = platformBindings({save: () {}, clear: () {}});
    expect(b.length, 3);
    expect(
      b.keys.whereType<SingleActivator>().where((a) => a.meta).single.trigger,
      LogicalKeyboardKey.keyS,
    );
  });

  test('Mac: angezeigtes Kürzel überspringt die Einfg-Taste', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final c = AreoleCommand(
      id: 'test.insert',
      label: 'Unterthema',
      menu: CommandMenu.insert,
      shortcuts: const [
        SingleActivator(LogicalKeyboardKey.insert),
        SingleActivator(LogicalKeyboardKey.tab),
      ],
      run: (_) {},
    );
    expect(c.shortcutLabel, '⇥');
  });
}
