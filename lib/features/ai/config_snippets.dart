// Fertige Konfig-Schnipsel für KI-Programme (Dialog „KI verbinden",
// docs/mcp.md). Reines Dart.

import 'dart:convert';

class McpSnippet {
  const McpSnippet(this.id, this.title, this.hint, this.text);
  final String id;
  final String title;

  /// Wo der Schnipsel hingehört bzw. was er bewirkt.
  final String hint;
  final String text;
}

const _indent = JsonEncoder.withIndent('  ');

/// Schnipsel für den eingebauten Server ([url], [token]) und das
/// Konsolen-Hilfsprogramm ([cliPath]).
List<McpSnippet> mcpConfigSnippets({
  required String url,
  required String token,
  required String cliPath,
}) {
  final auth = 'Bearer $token';
  String q(String s) => s.contains(' ') ? '"$s"' : s;
  return [
    McpSnippet(
      'claude-code-http',
      'Claude Code (geöffnete Maps)',
      'Im Terminal ausführen. Areole muss laufen und der KI-Zugriff an sein; '
          'Änderungen erscheinen sofort in der App (Strg+Z macht sie rückgängig).',
      'claude mcp add --transport http areole $url --header "Authorization: $auth"',
    ),
    McpSnippet(
      'claude-code-stdio',
      'Claude Code (Dateien, ohne App)',
      'Arbeitet direkt auf .mmap-Dateien, auch wenn Areole nicht läuft. In Areole '
          'geöffnete Dateien sind dann nur lesbar (Sperrdatei).',
      'claude mcp add areole -- ${q(cliPath)}',
    ),
    McpSnippet(
      'claude-desktop',
      'Claude Desktop',
      'In claude_desktop_config.json (Einstellungen → Entwickler → Konfiguration '
          'bearbeiten) eintragen und Claude Desktop neu starten. Startet Areole ohne '
          'Fenster und arbeitet auf Dateien.',
      _indent.convert({
        'mcpServers': {
          'areole': {'command': cliPath, 'args': <String>[]},
        },
      }),
    ),
    McpSnippet(
      'claude-desktop-http',
      'Claude Desktop (geöffnete Maps)',
      'Alternative über den eingebauten Server; braucht Node.js (npx) für die '
          'Brücke „mcp-remote".',
      _indent.convert({
        'mcpServers': {
          'areole': {
            'command': 'npx',
            'args': ['-y', 'mcp-remote', url, '--header', 'Authorization:$auth'],
          },
        },
      }),
    ),
    McpSnippet(
      'cursor',
      'Cursor',
      'In ~/.cursor/mcp.json (oder .cursor/mcp.json im Projekt) eintragen.',
      _indent.convert({
        'mcpServers': {
          'areole': {
            'url': url,
            'headers': {'Authorization': auth},
          },
        },
      }),
    ),
    McpSnippet(
      'vscode',
      'VS Code und andere',
      'VS Code: .vscode/mcp.json. Andere Programme: Streamable HTTP mit dieser '
          'Adresse und der Kopfzeile Authorization.',
      _indent.convert({
        'servers': {
          'areole': {
            'type': 'http',
            'url': url,
            'headers': {'Authorization': auth},
          },
        },
      }),
    ),
  ];
}
