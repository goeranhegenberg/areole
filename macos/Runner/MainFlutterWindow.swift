import Cocoa
import FlutterMacOS

// Hauptfenster (Gegenstück zu windows/runner/flutter_window.cpp und
// linux/runner/my_application.cc).
//
// Kanal `areole/window` (lib/features/files/window_bridge.dart):
//   Dart → nativ: `setTitle(String)`, `setFullscreen(bool)` (Präsentation),
//                 `setAppearance('light'|'dark'|'system')` (Hell/Dunkel des Rahmens),
//                 `startDrag` (Fenster an der Werkzeugleiste ziehen),
//                 `titleBarDoubleClick` (wie Doppelklick auf eine Mac-Titelleiste).
//   nativ → Dart: `openFiles(List<String>)` – Finder „Öffnen mit", Ziehen aufs
//                 Dock-Symbol, `open -a Areole <datei>`;
//                 `fullscreenChanged(bool)` – im Vollbild keine Ampelknöpfe, die
//                 Leiste braucht dann keinen Platz links.
// Dateien, die vor dem Start von Dart ankommen, warten, bis Dart mit `ready`
// meldet, dass es zuhört (WindowBridge.listen) – ein `setTitle` gilt ebenso.
//
// Rahmen wie Mac-Programme mit Werkzeugleiste: der Inhalt reicht bis unter die
// (unsichtbare) Titelleiste, die Ampelknöpfe sitzen mittig in der Befehlsleiste
// von Areole (48 pt, `kToolbarHeight`), hinter Flutter liegt eine Vibrancy-Fläche
// (Material „Seitenleiste"), durch die durchscheinenden Leisten von Areole
// schimmert so der Schreibtisch (lib/design/mac_chrome.dart).
class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private let kToolbarHeight: CGFloat = 48
  private let kTrafficLightsX: CGFloat = 18
  private var channel: FlutterMethodChannel?
  private var dartReady = false
  private var pendingFiles: [String] = []

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    flutterViewController.backgroundColor = .clear
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    self.styleMask.insert(.fullSizeContentView)
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.isOpaque = false
    self.backgroundColor = .clear
    self.tabbingMode = .disallowed
    self.title = "Areole"
    self.minSize = NSSize(width: 640, height: 420)  // darunter Handy-Layout (useMobileLayout)
    self.delegate = self

    // Vibrancy hinter der Flutter-Fläche (folgt dem Aktiv-Zustand: inaktive
    // Fenster werden wie überall auf dem Mac ruhig grau).
    let effect = NSVisualEffectView(frame: flutterViewController.view.bounds)
    effect.material = .sidebar
    effect.blendingMode = .behindWindow
    effect.state = .followsWindowActiveState
    effect.autoresizingMask = [.width, .height]
    flutterViewController.view.addSubview(effect, positioned: .below, relativeTo: nil)

    // Größe und Position wie beim letzten Mal; beim ersten Start groß und mittig.
    if !self.setFrameUsingName("AreoleMainWindow") {
      let screen = self.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
        ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
      self.setContentSize(NSSize(width: min(1280, screen.width * 0.9),
                                 height: min(820, screen.height * 0.9)))
      self.center()
    }
    self.setFrameAutosaveName("AreoleMainWindow")

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(
      name: "areole/window", binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(nil) }
      switch call.method {
      case "setTitle":
        if let title = call.arguments as? String { self.title = title }
        self.markDartReady()
        result(nil)
      case "ready":
        // Dart hört jetzt auf `openFiles` (WindowBridge.listen).
        self.markDartReady()
        result(nil)
      case "setAppearance":
        switch call.arguments as? String {
        case "dark": self.appearance = NSAppearance(named: .darkAqua)
        case "light": self.appearance = NSAppearance(named: .aqua)
        default: self.appearance = nil
        }
        result(nil)
      case "setFullscreen":
        let on = (call.arguments as? Bool) ?? false
        if self.styleMask.contains(.fullScreen) != on { self.toggleFullScreen(nil) }
        result(true)
      case "startDrag":
        if let event = NSApp.currentEvent { self.performDrag(with: event) }
        result(nil)
      case "titleBarDoubleClick":
        self.titleBarDoubleClick()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel

    super.awakeFromNib()
    placeTrafficLights()
  }

  // MARK: Ampelknöpfe in der Befehlsleiste

  /// Setzt den Knopf-Bereich der Titelleiste senkrecht mittig in die
  /// Befehlsleiste und rückt die Knöpfe etwas ein (wie bei einheitlicher
  /// Werkzeugleiste). AppKit legt ihn bei Größenänderung neu an → nach jedem
  /// Layout erneut.
  private func placeTrafficLights() {
    guard !styleMask.contains(.fullScreen),
      let close = standardWindowButton(.closeButton),
      let mini = standardWindowButton(.miniaturizeButton),
      let zoom = standardWindowButton(.zoomButton),
      let container = close.superview?.superview
    else { return }
    let h = container.frame.height
    let y = frame.height - h - (kToolbarHeight - h) / 2
    if abs(container.frame.origin.y - y) > 0.5 {
      container.setFrameOrigin(NSPoint(x: container.frame.origin.x, y: y))
    }
    let gap = mini.frame.origin.x - close.frame.origin.x
    for (i, b) in [close, mini, zoom].enumerated() {
      let x = kTrafficLightsX + CGFloat(i) * gap
      if abs(b.frame.origin.x - x) > 0.5 { b.setFrameOrigin(NSPoint(x: x, y: b.frame.origin.y)) }
    }
  }

  override func layoutIfNeeded() {
    super.layoutIfNeeded()
    placeTrafficLights()
  }

  func windowDidResize(_ notification: Notification) { placeTrafficLights() }
  func windowDidBecomeKey(_ notification: Notification) { placeTrafficLights() }
  func windowDidExitFullScreen(_ notification: Notification) {
    placeTrafficLights()
    channel?.invokeMethod("fullscreenChanged", arguments: false)
  }
  func windowWillEnterFullScreen(_ notification: Notification) {
    channel?.invokeMethod("fullscreenChanged", arguments: true)
  }
  func windowWillExitFullScreen(_ notification: Notification) {
    channel?.invokeMethod("fullscreenChanged", arguments: false)
  }

  /// Doppelklick auf die Leiste wie auf eine Titelleiste: Systemeinstellung
  /// „Doppelklick auf Titelleiste" (Zoomen, Im Dock ablegen, Nichts).
  private func titleBarDoubleClick() {
    let action = UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")
    switch action {
    case "Minimize": performMiniaturize(nil)
    case "None": break
    default: performZoom(nil)
    }
  }

  // MARK: Dateien aus dem Finder

  /// Dateien aus dem Finder an Dart geben (oder bis zum Start aufheben).
  func openFiles(_ paths: [String]) {
    guard !paths.isEmpty else { return }
    if dartReady {
      channel?.invokeMethod("openFiles", arguments: paths)
    } else {
      pendingFiles.append(contentsOf: paths)
    }
    NSApp.activate(ignoringOtherApps: true)
    makeKeyAndOrderFront(nil)
  }

  private func markDartReady() {
    guard !dartReady else { return }
    dartReady = true
    if !pendingFiles.isEmpty {
      let paths = pendingFiles
      pendingFiles.removeAll()
      channel?.invokeMethod("openFiles", arguments: paths)
    }
  }

  // Schließen-Knopf = Programm beenden: so fragt Dart vorher nach
  // ungespeicherten Änderungen (AppLifecycleListener.onExitRequested) und kann
  // abbrechen, statt dass das Fenster schon weg ist.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    NSApp.terminate(sender)
    return false
  }
}
