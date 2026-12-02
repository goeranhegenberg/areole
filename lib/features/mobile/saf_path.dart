// Pfade für Dateien aus dem Android-Speicherzugriffs-Framework (SAF).
//
// Die Shell arbeitet mit Pfad-Strings (Titel = letzter Pfadteil ohne Endung,
// `MapFileHooks.isNative` prüft die Endung). Eine content://-URI enthält den
// Dateinamen aber oft nicht (`…/document/msf%3A1000000123`). Deshalb hängt
// Areole den Anzeigenamen an:
//
//   content://com.android.externalstorage.documents/document/primary%3ADownload%2Fx.mmap#/2025_X.mmap
//
// So zeigen Titel, Tabs und „Zuletzt geöffnet" den echten Namen, ohne dass
// die Shell SAF kennen muss. `#/` kommt in content://-URIs nicht vor (sie
// sind prozentkodiert und haben kein Fragment).

/// Eine Datei hinter einer content://-URI.
class SafPath {
  const SafPath(this.uri, this.name);

  /// Die echte URI (ohne angehängten Namen).
  final String uri;

  /// Anzeigename mit Endung, z. B. `2025_Winter_Schweden.mmap`.
  final String name;

  static const _sep = '#/';

  /// Ist [path] eine Areole-SAF-Adresse (oder rohe content://-URI)?
  static bool isSaf(String? path) =>
      path != null && path.startsWith('content://');

  /// Zerlegt [path]; null, wenn es keine content://-Adresse ist.
  static SafPath? tryParse(String? path) {
    if (!isSaf(path)) return null;
    final i = path!.lastIndexOf(_sep);
    if (i < 0) return SafPath(path, _nameFromUri(path));
    return SafPath(path.substring(0, i), path.substring(i + _sep.length));
  }

  /// Adresse für die Shell (URI + Anzeigename).
  String get path => '$uri$_sep${name.replaceAll(RegExp(r'[\\/]'), '_')}';

  @override
  bool operator ==(Object other) => other is SafPath && other.uri == uri;

  @override
  int get hashCode => uri.hashCode;

  @override
  String toString() => path;

  /// Name aus der URI raten (letzter Teil der Dokument-ID).
  static String _nameFromUri(String uri) {
    final segs = Uri.tryParse(uri)?.pathSegments ?? const <String>[];
    if (segs.isEmpty) return 'Map';
    final last = segs.last;
    final slash = last.lastIndexOf('/');
    final colon = last.lastIndexOf(':');
    final cut = slash > colon ? slash : colon;
    return cut >= 0 ? last.substring(cut + 1) : last;
  }

  /// Ort für „Zuletzt geöffnet", z. B. „Interner Speicher › Download".
  String get location => locationOf(uri);

  static String locationOf(String uri) {
    final u = Uri.tryParse(uri);
    if (u == null) return 'Android';
    final authority = u.authority;
    final segs = u.pathSegments;
    final docIdx = segs.lastIndexOf('document');
    final docId = docIdx >= 0 && docIdx + 1 < segs.length
        ? segs[docIdx + 1]
        : null;
    switch (authority) {
      case 'com.android.externalstorage.documents':
        if (docId == null) return 'Gerätespeicher';
        final colon = docId.indexOf(':');
        final volume = colon < 0 ? '' : docId.substring(0, colon);
        final rel = colon < 0 ? docId : docId.substring(colon + 1);
        final dirs = rel.split('/')..removeLast();
        final root = volume == 'primary' ? 'Interner Speicher' : 'SD-Karte';
        return [root, ...dirs].join(' › ');
      case 'com.android.providers.downloads.documents':
        return 'Downloads';
      case 'com.android.providers.media.documents':
        return 'Medien';
      case 'com.google.android.apps.docs.storage':
      case 'com.google.android.apps.docs.storage.legacy':
        return 'Google Drive';
    }
    if (authority.contains('nextcloud')) return 'Nextcloud';
    if (authority.contains('dropbox')) return 'Dropbox';
    if (authority.contains('onedrive') || authority.contains('skydrive')) {
      return 'OneDrive';
    }
    if (authority.contains('whatsapp')) return 'WhatsApp';
    return authority.isEmpty ? 'Android' : authority;
  }
}
