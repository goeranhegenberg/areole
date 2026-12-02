// Betriebssystem, auf dem die App wirklich läuft (nicht
// `defaultTargetPlatform`, das Tests und Bedienweisen umstellen).

import 'host_os_stub.dart' if (dart.library.io) 'host_os_io.dart' as impl;

/// Läuft unter Windows (dort gibt es „Segoe UI" als Systemschrift).
bool get hostIsWindows => impl.hostIsWindows;

/// Läuft auf Android oder iOS (Systemdienste wie die Rechtschreibprüfung).
bool get hostIsMobile => impl.hostIsMobile;
