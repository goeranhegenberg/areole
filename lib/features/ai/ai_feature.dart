// KI-Funktionen der App:
// - „Als Markdown kopieren (für KI)" (ganze Map bzw. gewählter Zweig) – überall,
//   auch auf Android und im Web;
// - „KI-Zugriff (MCP)" und „KI verbinden …" mit eingebautem Server – nur
//   auf dem Desktop (Windows/Linux/macOS);
// - Statushinweis in der Statusleiste („KI verbunden", „KI hat … geändert").

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/areole_theme.dart';
import '../../format/markdown/ai_markdown.dart';
import '../shell/commands.dart';
import '../shell/workspace.dart';
import '../views/view_registry.dart';
import 'ai_access.dart';
import 'connect_dialog.dart';

/// Markdown für KI der Map in [c] – mit [branch] nur der gewählte Zweig.
String aiMarkdownFor(CommandContext c, {required bool branch}) {
  final d = c.doc!;
  if (d.editingId != null) d.commitEdit();
  final t = branch ? d.primary : null;
  return AiMarkdownExport.export(
    d.map,
    branch: t == null || d.isRoot(t) ? null : t,
    title: d.title,
  );
}

Future<void> _copy(CommandContext c, {required bool branch}) async {
  final d = c.doc!;
  final md = aiMarkdownFor(c, branch: branch);
  final t = branch ? d.primary : null;
  try {
    await Clipboard.setData(ClipboardData(text: md));
  } catch (e) {
    c.toast('Zwischenablage nicht verfügbar: $e');
    return;
  }
  final what = t == null || d.isRoot(t) ? 'Map „${d.title}"' : 'Zweig „${t.text}"';
  c.toast('$what als Markdown für KI kopiert (${md.length} Zeichen).');
}

/// Registriert die KI-Funktionen; liefert den KI-Zugriff (Desktop) bzw. null.
AiAccess? registerAiFeature(Workspace ws, {bool loadSettings = true}) {
  ws.commands.registerAll([
    AreoleCommand(
      id: 'ai.copyMarkdown',
      label: 'Als Markdown kopieren (für KI)',
      menu: CommandMenu.export,
      icon: Icons.auto_awesome_outlined,
      group: 'KI',
      order: 60,
      scope: CommandScope.global,
      keywords: 'ki ai chatgpt claude llm zwischenablage markdown kopieren prompt',
      description: 'Ganze Map vollständig als Markdown in die Zwischenablage',
      isEnabled: (c) => c.hasDoc,
      run: (c) => _copy(c, branch: false),
    ),
    AreoleCommand(
      id: 'ai.copyMarkdownBranch',
      label: 'Zweig als Markdown kopieren (für KI)',
      menu: CommandMenu.export,
      icon: Icons.auto_awesome_outlined,
      group: 'KI',
      order: 61,
      inMenu: false,
      inContextMenu: true,
      keywords: 'ki ai chatgpt claude llm zwischenablage markdown kopieren zweig',
      description: 'Gewählter Zweig samt Unterzweigen als Markdown',
      isEnabled: (c) => c.hasDoc && c.doc!.primary != null,
      run: (c) => _copy(c, branch: true),
    ),
  ]);
  if (!aiServerSupported) return null;
  final access = AiAccess(ws);
  AiAccess.attach(ws, access);
  ws.commands.registerAll([
    AreoleCommand(
      id: 'ai.access',
      label: 'KI-Zugriff (MCP)',
      menu: CommandMenu.file,
      icon: Icons.hub_outlined,
      group: 'KI',
      order: 80,
      scope: CommandScope.global,
      keywords: 'ki ai mcp claude cursor chatgpt server zugriff assistent',
      description: 'KI-Programme auf diesem PC dürfen die offenen Maps lesen und bearbeiten',
      isChecked: (_) => access.enabled,
      run: (c) async {
        final on = !access.enabled;
        await access.setEnabled(on);
        if (!on) {
          c.toast('KI-Zugriff aus.');
        } else if (access.error != null) {
          c.toast('KI-Zugriff: ${access.error}.');
        } else if (c.context.mounted) {
          await showAiConnectDialog(c.context, access, toast: c.toast);
        }
      },
    ),
    AreoleCommand(
      id: 'ai.connect',
      label: 'KI verbinden …',
      menu: CommandMenu.file,
      icon: Icons.cable_rounded,
      group: 'KI',
      order: 81,
      scope: CommandScope.global,
      keywords: 'ki ai mcp claude desktop code cursor konfiguration token einstellungen',
      run: (c) => showAiConnectDialog(c.context, access, toast: c.toast),
    ),
  ]);
  ws.views.registerStatusItem(StatusItem(
    id: 'ai',
    order: 5,
    builder: (context, ctx, tab) => !access.enabled
        ? null
        : ListenableBuilder(
            listenable: access,
            builder: (context, _) => _AiStatus(
              access: access,
              onTap: () => showAiConnectDialog(context, access, toast: ws.toast),
            ),
          ),
  ));
  if (loadSettings) access.load();
  return access;
}

class _AiStatus extends StatelessWidget {
  const _AiStatus({required this.access, required this.onTap});
  final AiAccess access;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = access.statusText ?? '';
    final active = text.startsWith('KI hat') || text.startsWith('KI verbunden');
    return Tooltip(
      message: 'KI verbinden …',
      child: InkWell(
        onTap: onTap,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.hub_outlined,
              size: 13,
              color: access.error != null
                  ? p.warning
                  : active
                      ? p.accent
                      : p.textMuted),
          const SizedBox(width: 5),
          Text(
            text,
            key: const ValueKey('status-ai'),
            style: TextStyle(fontSize: 12, color: active ? p.text : p.textMuted),
          ),
        ]),
      ),
    );
  }
}
