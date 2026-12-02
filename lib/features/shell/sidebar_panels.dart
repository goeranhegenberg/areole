// Register der rechten Seitenleiste (Eigenschaften des ausgewählten Themas).
//
// Wie Befehle sind Register in einer Registry, damit Welle-1-Agenten ihre
// Inhalte (Notiz-Editor, Marker-Palette, Aufgaben-Formular …) einhängen,
// indem sie ein Register gleicher ID neu registrieren:
//
//   workspace.panels.register(SidebarPanel(
//     id: SidebarPanels.notes, label: 'Notiz', icon: Icons.notes_rounded,
//     order: 10, builder: (context, ctx) => NotesEditor(ctx: ctx)));

import 'package:flutter/material.dart';

import 'commands.dart';

typedef SidebarPanelBuilder = Widget Function(
  BuildContext context,
  CommandContext ctx,
);

class SidebarPanel {
  const SidebarPanel({
    required this.id,
    required this.label,
    required this.icon,
    required this.builder,
    this.order = 100,
    this.title,
  });

  final String id;
  final String label;

  /// Überschrift über dem Inhalt (z. B. „Link · Anhänge · Bild"), sonst
  /// [label]. Die Register selbst zeigen nur das Symbol mit Tooltip.
  final String? title;
  final IconData icon;
  final int order;
  final SidebarPanelBuilder builder;
}

/// IDs der Standard-Register.
abstract final class SidebarPanels {
  static const notes = 'notes';
  static const markers = 'markers';
  static const task = 'task';
  static const link = 'link';
  static const format = 'format';
}

class SidebarRegistry extends ChangeNotifier {
  final Map<String, SidebarPanel> _panels = {};

  List<SidebarPanel> get panels =>
      _panels.values.toList()..sort((a, b) => a.order.compareTo(b.order));

  SidebarPanel? operator [](String id) => _panels[id];

  void register(SidebarPanel p) {
    _panels[p.id] = p;
    notifyListeners();
  }

  void unregister(String id) {
    if (_panels.remove(id) != null) notifyListeners();
  }
}
