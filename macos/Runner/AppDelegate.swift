import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationWillFinishLaunching(_ notification: Notification) {
    super.applicationWillFinishLaunching(notification)
    NSApp.mainMenu = AppDelegate.buildMainMenu()
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  // Finder „Öffnen mit", Doppelklick auf eine Map, Ziehen aufs Dock-Symbol –
  // beim Start und bei laufender App (macOS startet keine zweite Instanz).
  override func application(_ application: NSApplication, open urls: [URL]) {
    let paths = urls.filter { $0.isFileURL }.map { $0.path }
    let window = mainFlutterWindow as? MainFlutterWindow
      ?? NSApp.windows.compactMap { $0 as? MainFlutterWindow }.first
    window?.openFiles(paths)
  }

  @objc func openWebsite(_ sender: Any?) {
    if let url = URL(string: "https://areole.intsode.com") { NSWorkspace.shared.open(url) }
  }

  // Menüleiste auf Deutsch, nur mit den Systembefehlen. Die Areole-Befehle
  // stehen in der Leiste im Fenster; ihre Kürzel (⌘ statt Strg) wertet Dart
  // aus (lib/features/shell/commands.dart). Bearbeiten wirkt auf Textfelder
  // über die Responder-Kette; ohne Textfeld sind die Einträge aus und ⌘Z/⌘C …
  // gehen an Areole.
  static func buildMainMenu() -> NSMenu {
    let main = NSMenu(title: "Hauptmenü")

    func item(_ title: String, _ action: Selector?, _ key: String = "",
              _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
      let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
      i.keyEquivalentModifierMask = key.isEmpty ? [] : mods
      return i
    }
    func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
      let m = NSMenu(title: title)
      items.forEach { m.addItem($0) }
      let host = NSMenuItem(title: title, action: nil, keyEquivalent: "")
      host.submenu = m
      main.addItem(host)
      return m
    }

    let services = NSMenu(title: "Dienste")
    let servicesItem = item("Dienste", nil)
    servicesItem.submenu = services
    NSApp.servicesMenu = services
    _ = submenu("Areole", [
      item("Über Areole", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
      .separator(),
      servicesItem,
      .separator(),
      item("Areole ausblenden", #selector(NSApplication.hide(_:)), "h"),
      item("Andere ausblenden", #selector(NSApplication.hideOtherApplications(_:)), "h",
           [.command, .option]),
      item("Alle einblenden", #selector(NSApplication.unhideAllApplications(_:))),
      .separator(),
      item("Areole beenden", #selector(NSApplication.terminate(_:)), "q"),
    ])
    _ = submenu("Bearbeiten", [
      item("Widerrufen", Selector(("undo:")), "z"),
      item("Wiederholen", Selector(("redo:")), "z", [.command, .shift]),
      .separator(),
      item("Ausschneiden", #selector(NSText.cut(_:)), "x"),
      item("Kopieren", #selector(NSText.copy(_:)), "c"),
      item("Einsetzen", #selector(NSText.paste(_:)), "v"),
      item("Alles auswählen", #selector(NSText.selectAll(_:)), "a"),
    ])
    _ = submenu("Darstellung", [
      item("Vollbild", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
    ])
    let window = submenu("Fenster", [
      item("Im Dock ablegen", #selector(NSWindow.performMiniaturize(_:)), "m"),
      item("Zoomen", #selector(NSWindow.performZoom(_:))),
      .separator(),
      item("Alle nach vorne bringen", #selector(NSApplication.arrangeInFront(_:))),
    ])
    NSApp.windowsMenu = window
    let help = submenu("Hilfe", [
      item("Areole-Website", #selector(AppDelegate.openWebsite(_:))),
    ])
    NSApp.helpMenu = help
    return main
  }
}
