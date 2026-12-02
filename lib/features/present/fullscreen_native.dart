// Vollbild auf nativen Plattformen: Windows legt das eigene Flutter-Fenster
// randlos auf Monitorgröße (nur Fenster des eigenen Prozesses – in Tests gibt
// es keins), Linux und macOS schalten das Fenster über den Kanal `areole/window`
// (`linux/runner/my_application.cc`, `macos/Runner/MainFlutterWindow.swift`)
// um, Android/iOS blenden die Systemleisten aus.

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:win32/win32.dart';

Future<bool> enterNativeFullscreen() async {
  if (Platform.isAndroid || Platform.isIOS) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    return true;
  }
  if (Platform.isLinux || Platform.isMacOS) return _setNative(true);
  return _enterWindows();
}

Future<void> exitNativeFullscreen() async {
  if (Platform.isAndroid || Platform.isIOS) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    return;
  }
  if (Platform.isLinux || Platform.isMacOS) {
    _setNative(false);
    return;
  }
  _exitWindows();
}

const _window = MethodChannel('areole/window');

/// Linux/macOS: Fenster ins Vollbild (GTK bzw. macOS-Vollbild). Nicht auf die Antwort warten – die
/// Präsentation startet sofort; ohne Runner (Tests) passiert nichts.
bool _setNative(bool on) {
  _window.invokeMethod<bool>('setFullscreen', on).then<void>(
    (_) {},
    onError: (Object _) {},
  );
  return true;
}

HWND? _hwnd;
int _style = 0;
Pointer<WINDOWPLACEMENT>? _placement;

HWND? _ownWindow() {
  final cls = 'FLUTTER_RUNNER_WIN32_WINDOW'.toPcwstr();
  final pid = calloc<Uint32>();
  try {
    final me = GetCurrentProcessId();
    HWND? after;
    for (var i = 0; i < 64; i++) {
      final h = FindWindowEx(null, after, cls, null).value;
      if (h.address == 0) return null;
      GetWindowThreadProcessId(h, pid);
      if (pid.value == me) return h;
      after = h;
    }
    return null;
  } finally {
    free(cls);
    calloc.free(pid);
  }
}

bool _enterWindows() {
  if (!Platform.isWindows) return false;
  try {
    final h = _ownWindow();
    if (h == null) return false;
    final placement = calloc<WINDOWPLACEMENT>()
      ..ref.length = sizeOf<WINDOWPLACEMENT>();
    GetWindowPlacement(h, placement);
    _placement = placement;
    _style = GetWindowLongPtr(h, GWL_STYLE).value;
    final info = calloc<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
    try {
      GetMonitorInfo(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), info);
      final r = info.ref.rcMonitor;
      SetWindowLongPtr(
        h,
        GWL_STYLE,
        (_style & ~WS_OVERLAPPEDWINDOW) | WS_POPUP | WS_VISIBLE,
      );
      SetWindowPos(
        h,
        null,
        r.left,
        r.top,
        r.right - r.left,
        r.bottom - r.top,
        SWP_NOOWNERZORDER | SWP_FRAMECHANGED,
      );
    } finally {
      calloc.free(info);
    }
    _hwnd = h;
    return true;
  } catch (_) {
    return false;
  }
}

void _exitWindows() {
  final h = _hwnd;
  if (h == null) return;
  _hwnd = null;
  try {
    SetWindowLongPtr(h, GWL_STYLE, _style);
    final p = _placement;
    if (p != null) {
      SetWindowPlacement(h, p);
      calloc.free(p);
      _placement = null;
    }
    SetWindowPos(
      h,
      null,
      0,
      0,
      0,
      0,
      SWP_NOOWNERZORDER |
          SWP_FRAMECHANGED |
          SWP_NOZORDER |
          SET_WINDOW_POS_FLAGS(0x0001 | 0x0002),
    );
  } catch (_) {
    // Fenster bleibt notfalls randlos – der Nutzer kann es maximieren.
  }
}
