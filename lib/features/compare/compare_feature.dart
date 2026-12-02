// Befehl „Maps vergleichen …" (Ansicht, Palette).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'compare_view.dart';

/// Kandidaten: geöffnete Maps (mit ungespeicherten Änderungen) und zuletzt
/// verwendete Dateien.
List<CompareCandidate> compareCandidates(Workspace ws) {
  final out = <CompareCandidate>[];
  final seen = <String>{};
  for (final t in ws.tabs) {
    final d = t.document;
    out.add(CompareCandidate(name: d.title, path: d.path, map: d.map));
    if (d.path != null) seen.add(p.normalize(d.path!).toLowerCase());
  }
  for (final path in ws.recent.paths) {
    final key = p.normalize(path).toLowerCase();
    if (!key.endsWith('.mmap') || !seen.add(key)) continue;
    // Dokument-URIs (Android content://, Web browser://) sind keine Dateien.
    if (path.contains('://')) continue;
    if (File(path).existsSync()) {
      out.add(CompareCandidate(name: p.basenameWithoutExtension(path), path: path));
    }
  }
  return out;
}

Future<void> compareMapsCommand(CommandContext c) async {
  final ws = c.workspace;
  final candidates = compareCandidates(ws);
  final current = ws.showingStart ? null : ws.current?.document;
  CompareCandidate? fresh;
  CompareCandidate? old;
  if (current != null) {
    fresh = candidates.firstWhere((x) => identical(x.map, current.map));
    final prev = current.path == null ? null : previousYearSibling(current.path!);
    if (prev != null) {
      old = candidates.where((x) =>
          x.path != null && p.equals(x.path!, prev)).firstOrNull;
      if (old == null) {
        old = CompareCandidate(name: p.basenameWithoutExtension(prev), path: prev);
        candidates.insert(1, old);
      }
    }
  }
  old ??= candidates.where((x) => !identical(x, fresh)).firstOrNull;
  final picked = await showCompareSetup(c.context,
      candidates: candidates, initialOld: old, initialNew: fresh);
  if (picked == null || !c.context.mounted) return;
  try {
    final a = await picked.$1.load();
    final b = await picked.$2.load();
    if (!c.context.mounted) return;
    await Navigator.of(c.context).push(MaterialPageRoute<void>(
      builder: (_) => CompareView(old: a, fresh: b),
    ));
  } catch (e) {
    c.toast('Vergleich nicht möglich: $e');
  }
}

void registerCompareFeature(Workspace ws) {
  ws.commands.register(AreoleCommand(
    id: 'view.compare',
    label: 'Maps vergleichen …',
    menu: CommandMenu.view,
    icon: Icons.compare_arrows_rounded,
    group: 'Vergleichen',
    order: 300,
    scope: CommandScope.global,
    keywords: 'unterschiede diff vorjahr packliste was hatte ich dabei',
    run: compareMapsCommand,
  ));
}
