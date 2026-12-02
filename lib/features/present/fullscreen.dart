// Echtes Vollbild für die Präsentation: unter Windows wird das App-Fenster
// (nur das eigene Prozessfenster!) randlos über den ganzen Monitor gelegt, auf
// Android/iOS die Systemleisten ausgeblendet. Andere Plattformen: die
// Präsentation füllt das Fenster.

import 'fullscreen_stub.dart'
    if (dart.library.ffi) 'fullscreen_native.dart'
    as native;

abstract final class PresentationFullscreen {
  static bool _active = false;

  /// Vollbild an. Liefert true, wenn umgeschaltet wurde.
  static Future<bool> enter() async {
    if (_active) return true;
    return _active = await native.enterNativeFullscreen();
  }

  static Future<void> exit() async {
    if (!_active) return;
    _active = false;
    await native.exitNativeFullscreen();
  }
}
