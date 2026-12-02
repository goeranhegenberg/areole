// Link-Ziele, wie die Referenz sie in `ap:Hyperlink Url` ablegt.
//
// - Webadresse: `https://…` (Absolute="true")
// - Datei/Ordner: Pfad, relativ zum Ordner der Map oder absolut
// - Zweig in dieser Map:
//   `#xpointer(/descendant-or-self::ap:Topic[@OId='<OId>'])` (Absolute="false",
//   so erzeugt es Referenz 17 per COM `CreateHyperlinkToTopicByGuid`)
// - E-Mail: `mailto:adresse?subject=…`

import 'package:path/path.dart' as p;

import '../../model/mind_map.dart';

enum LinkKind { web, file, folder, topic, email }

abstract final class LinkTarget {
  static final _xpointer = RegExp(
    r"^(.*)#xpointer\(/descendant-or-self::ap:Topic\[@OId='([^']+)'\]\)$",
  );
  static final _oid = RegExp(r'^(.*)#oid=\{?([^}]+)\}?$');

  /// URL für einen Zweig in derselben Map.
  static String topicUrl(String topicId) =>
      "#xpointer(/descendant-or-self::ap:Topic[@OId='$topicId'])";

  /// Zweig-ID eines Links in dieselbe Map, sonst null.
  static String? topicIdOf(String url) {
    final m = _xpointer.firstMatch(url) ?? _oid.firstMatch(url);
    if (m == null) return null;
    // Mit Dateipfad davor zeigt der Link in eine andere Map.
    if (m.group(1)!.isNotEmpty) return null;
    return m.group(2);
  }

  static bool isWeb(String url) {
    final u = url.trim().toLowerCase();
    return u.startsWith('http://') ||
        u.startsWith('https://') ||
        u.startsWith('ftp://') ||
        u.startsWith('www.');
  }

  static LinkKind kindOf(String url) {
    final u = url.trim();
    if (topicIdOf(u) != null) return LinkKind.topic;
    if (u.toLowerCase().startsWith('mailto:')) return LinkKind.email;
    if (isWeb(u)) return LinkKind.web;
    final last = u.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty);
    if (u.endsWith('/') ||
        u.endsWith(r'\') ||
        last.isEmpty ||
        !last.last.contains('.')) {
      return LinkKind.folder;
    }
    return LinkKind.file;
  }

  /// Webadresse ergänzen (`intsode.com` → `https://intsode.com`).
  static String normalizeWeb(String input) {
    final t = input.trim();
    if (t.isEmpty) return t;
    if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(t)) return t;
    return 'https://$t';
  }

  /// `mailto:`-URL aus Adresse und Betreff.
  static String mailto(String address, {String subject = ''}) {
    final a = address.trim();
    if (subject.trim().isEmpty) return 'mailto:$a';
    return 'mailto:$a?subject=${Uri.encodeComponent(subject.trim())}';
  }

  /// Adresse und Betreff aus einer `mailto:`-URL.
  static (String, String) parseMailto(String url) {
    final rest = url.substring('mailto:'.length);
    final q = rest.indexOf('?');
    if (q < 0) return (Uri.decodeComponent(rest), '');
    final params = Uri.splitQueryString(rest.substring(q + 1));
    return (Uri.decodeComponent(rest.substring(0, q)), params['subject'] ?? '');
  }

  /// Absoluter Pfad eines Datei-/Ordnerlinks (relativ zum Ordner der Map).
  static String resolvePath(String url, {String? mapPath}) {
    var path = url.trim();
    if (path.toLowerCase().startsWith('file:')) {
      path = Uri.parse(path).toFilePath();
    }
    if (p.isAbsolute(path) || mapPath == null) return p.normalize(path);
    // Unter Windows angelegte relative Links trennen mit „\" – auf Linux/
    // Android (POSIX-Pfade) als Ordnertrenner lesen.
    if (p.style == p.Style.posix && !p.windows.isAbsolute(path)) {
      path = path.replaceAll(r'\', '/');
    }
    return p.normalize(p.join(p.dirname(mapPath), path));
  }

  /// Pfad für die Datei: relativ zum Ordner der Map, wenn gewünscht und
  /// möglich (gleiches Laufwerk), sonst absolut. Liefert (Pfad, absolut?).
  static (String, bool) storePath(
    String absolute, {
    String? mapPath,
    required bool relative,
  }) {
    if (!relative || mapPath == null) return (absolute, true);
    final dir = p.dirname(mapPath);
    if (p.rootPrefix(dir).toLowerCase() !=
        p.rootPrefix(absolute).toLowerCase()) {
      return (absolute, true);
    }
    return (p.relative(absolute, from: dir), false);
  }

  /// Kurzbeschreibung für Vorschau und Seitenleiste.
  static String describe(Hyperlink link, MindMap map) {
    final url = link.url;
    switch (kindOf(url)) {
      case LinkKind.topic:
        final id = topicIdOf(url)!;
        final t = map.findById(id);
        return t == null
            ? 'Zweig (nicht mehr in dieser Map)'
            : '„${t.text.isEmpty ? '(ohne Text)' : t.text}"';
      case LinkKind.email:
        final (a, s) = parseMailto(url);
        return s.isEmpty ? a : '$a – $s';
      case LinkKind.web:
      case LinkKind.file:
      case LinkKind.folder:
        return url;
    }
  }

  static String kindLabel(LinkKind k) => switch (k) {
    LinkKind.web => 'Webadresse',
    LinkKind.file => 'Datei',
    LinkKind.folder => 'Ordner',
    LinkKind.topic => 'Zweig in dieser Map',
    LinkKind.email => 'E-Mail',
  };
}
