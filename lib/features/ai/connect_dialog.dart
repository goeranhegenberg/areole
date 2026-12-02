// Dialog „KI verbinden": KI-Zugriff (MCP) ein/aus, nur lesen, Port, Token
// und fertige Konfig-Schnipsel für Claude Code, Claude Desktop, Cursor …

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../export/dialog_frame.dart';
import 'ai_access.dart';
import 'config_snippets.dart';

/// Pfad des Konsolen-Hilfsprogramms neben der laufenden App (macOS: im
/// App-Paket unter `Contents/Helpers/areole-mcp/`, tool/macos/package.sh).
String mcpCliPath() {
  final dir = p.dirname(Platform.resolvedExecutable);
  if (Platform.isMacOS) {
    return p.normalize(
      p.join(dir, '..', 'Helpers', 'areole-mcp', 'bin', 'areole_mcp'),
    );
  }
  return p.join(dir, Platform.isWindows ? 'areole-mcp.exe' : 'areole-mcp');
}

Future<void> showAiConnectDialog(BuildContext context, AiAccess access,
    {void Function(String message)? toast}) {
  return showDialog<void>(
    context: context,
    useSafeArea: !isCompact(context),
    builder: (_) => AiConnectDialog(access: access, toast: toast),
  );
}

class AiConnectDialog extends StatefulWidget {
  const AiConnectDialog({super.key, required this.access, this.toast});
  final AiAccess access;
  final void Function(String message)? toast;

  @override
  State<AiConnectDialog> createState() => _AiConnectDialogState();
}

class _AiConnectDialogState extends State<AiConnectDialog> {
  late final _port = TextEditingController(text: '${widget.access.port}');
  bool _showToken = false;
  String _snippet = 'claude-code-http';

  AiAccess get a => widget.access;

  @override
  void dispose() {
    _port.dispose();
    super.dispose();
  }

  Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    widget.toast?.call('$what in die Zwischenablage kopiert.');
  }

  Future<void> _applyPort() async {
    final v = int.tryParse(_port.text.trim());
    if (v == null || v < 1024 || v > 65535) {
      widget.toast?.call('Port muss eine Zahl zwischen 1024 und 65535 sein.');
      return;
    }
    await a.setPort(v);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.palette;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final snippets = mcpConfigSnippets(
          url: a.url,
          token: a.token.isEmpty ? '<Token erscheint nach dem Einschalten>' : a.token,
          cliPath: mcpCliPath(),
        );
        final current = snippets.firstWhere((s) => s.id == _snippet,
            orElse: () => snippets.first);
        final muted = TextStyle(fontSize: 12.5, color: pal.textMuted, height: 1.4);
        final status = !a.enabled
            ? 'Aus – KI-Programme können Areole nicht erreichen.'
            : a.error != null
                ? a.error!
                : 'Läuft auf ${a.url} (nur dieser PC)${a.readOnly ? ' · nur lesen' : ''}';
        final settings = ListView(
          padding: const EdgeInsets.all(AreoleSpace.l),
          children: [
            OptionSection(title: 'KI-Zugriff (MCP)', children: [
              SwitchRow(
                key: const ValueKey('ai.enabled'),
                label: 'KI-Zugriff einschalten',
                subtitle: 'Eingebauter Server nur auf 127.0.0.1, mit Token',
                value: a.enabled,
                onChanged: (v) => a.setEnabled(v),
              ),
              SwitchRow(
                key: const ValueKey('ai.readOnly'),
                label: 'Nur lesen',
                subtitle: 'KI darf Maps lesen, aber nichts ändern, speichern oder exportieren',
                value: a.readOnly,
                onChanged: (v) => a.setReadOnly(v),
              ),
              const SizedBox(height: AreoleSpace.s),
              Text(status,
                  key: const ValueKey('ai.status'),
                  style: muted.copyWith(color: a.error != null ? pal.warning : pal.textMuted)),
            ]),
            OptionSection(title: 'Port', children: [
              Row(children: [
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _port,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(isDense: true),
                    onSubmitted: (_) => _applyPort(),
                  ),
                ),
                const SizedBox(width: AreoleSpace.s),
                TextButton(onPressed: _applyPort, child: const Text('Übernehmen')),
              ]),
            ]),
            OptionSection(title: 'Token', children: [
              SelectableText(
                a.token.isEmpty
                    ? '(wird beim Einschalten erzeugt)'
                    : _showToken
                        ? a.token
                        : '•' * 24,
                style: const TextStyle(fontFamily: 'Consolas', fontSize: 12.5),
              ),
              const SizedBox(height: AreoleSpace.xs),
              Wrap(spacing: AreoleSpace.xs, children: [
                TextButton(
                  onPressed: a.token.isEmpty ? null : () => setState(() => _showToken = !_showToken),
                  child: Text(_showToken ? 'Verbergen' : 'Anzeigen'),
                ),
                TextButton(
                  onPressed: a.token.isEmpty ? null : () => _copy(a.token, 'Token'),
                  child: const Text('Kopieren'),
                ),
                TextButton(
                  onPressed: () async {
                    await a.regenerateToken();
                    widget.toast?.call('Neues Token – eingerichtete KI-Programme neu verbinden.');
                  },
                  child: const Text('Neu erzeugen'),
                ),
              ]),
            ]),
            Text(
              'Die KI arbeitet auf den geöffneten Maps: jede Änderung ist ein Undo-Schritt '
              'und bleibt ungespeichert, bis du speicherst oder die KI save_map aufruft. '
              'Es werden keine Daten an Areole oder Dritte gesendet – nur das KI-Programm '
              'auf diesem PC verbindet sich.',
              style: muted,
            ),
          ],
        );
        final snippetPane = Container(
          color: pal.chromeRaised,
          padding: const EdgeInsets.all(AreoleSpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AreoleSpace.xs,
                runSpacing: AreoleSpace.xs,
                children: [
                  for (final s in snippets)
                    ChoiceChip(
                      key: ValueKey('ai.snippet.${s.id}'),
                      label: Text(s.title),
                      selected: s.id == current.id,
                      onSelected: (_) => setState(() => _snippet = s.id),
                    ),
                ],
              ),
              const SizedBox(height: AreoleSpace.m),
              Text(current.hint, style: muted),
              const SizedBox(height: AreoleSpace.s),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: pal.chrome,
                    border: Border.all(color: pal.chromeLine),
                    borderRadius: BorderRadius.circular(AreoleRadius.m),
                  ),
                  padding: const EdgeInsets.all(AreoleSpace.m),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      current.text,
                      key: const ValueKey('ai.snippet.text'),
                      style: const TextStyle(
                        fontFamily: 'Consolas',
                        fontFamilyFallback: ['Courier New', 'monospace'],
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AreoleSpace.s),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  key: const ValueKey('ai.snippet.copy'),
                  onPressed: () => _copy(current.text, current.title),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Kopieren'),
                ),
              ),
            ],
          ),
        );
        final compact = isCompact(context);
        return AreoleDialogFrame(
          title: 'KI verbinden',
          subtitle: 'Claude, Cursor & Co. über MCP',
          icon: Icons.hub_outlined,
          maxWidth: 1000,
          maxHeight: 660,
          body: compact
              ? Column(children: [
                  Expanded(child: settings),
                  SizedBox(height: 320, child: snippetPane),
                ])
              : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: 340, child: settings),
                  VerticalDivider(width: 1, color: pal.chromeLine),
                  Expanded(child: snippetPane),
                ]),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fertig'),
            ),
          ],
          leadingFooter: Text('Anleitung: docs/mcp.md', style: muted),
        );
      },
    );
  }
}
