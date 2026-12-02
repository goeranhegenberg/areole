// Feature „Überprüfen" (Referenz 17): Kommentare an Zweigen und
// Zusammenfassungen an Umrandungen.
//
// Befehle:
//   Strg+F11          Neuer Kommentar (Register „Kommentare", Eingabe)
//   –                 Kommentare entfernen, Vorheriger/Nächster Kommentar
//   –                 Einfügen → Zusammenfassung (Klammer + Zweig)
//
// Die Referenz hat zusätzlich „Überarbeitung starten/beenden" (Änderungen
// nachverfolgen, `ap:ReviewGroup`); die Daten bleiben beim Speichern
// erhalten, die Nachverfolgung selbst baut Areole nicht nach.

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shell/commands.dart';
import '../shell/workspace.dart';
import 'comments_panel.dart';
import 'review_actions.dart';
import 'review_ids.dart';

void registerReviewFeature(Workspace ws) {
  ws.panels.register(commentsPanel());
  CommentAuthor.load(
    systemName: kIsWeb
        ? null
        : Platform.environment['USERNAME'] ?? Platform.environment['USER'],
  );

  ws.commands.registerAll([
    AreoleCommand(
      id: 'review.comment.new',
      label: 'Neuer Kommentar',
      menu: CommandMenu.insert,
      group: 'Kommentare',
      icon: Icons.add_comment_outlined,
      order: 260,
      keywords: 'kommentar feedback überprüfen review notiz',
      description: 'Kommentar am Zweig schreiben (Register „Kommentare")',
      shortcuts: const [SingleActivator(LogicalKeyboardKey.f11, control: true)],
      isEnabled: (c) => c.hasSelection,
      run: (c) {
        c.workspace.sidebarPanel = commentsPanelId;
        // Erst nach dem Aufbau des Registers ins Eingabefeld.
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => commentInputRequest.value++,
        );
      },
    ),
    AreoleCommand(
      id: 'review.comment.remove',
      label: 'Kommentare entfernen',
      menu: CommandMenu.insert,
      group: 'Kommentare',
      icon: Icons.speaker_notes_off_outlined,
      order: 261,
      keywords: 'kommentar löschen entfernen',
      isEnabled: (c) =>
          c.hasSelection && c.doc!.selectedTopics.any((t) => t.comments.isNotEmpty),
      run: (c) => CommentActions.deleteAll(c.doc!, c.doc!.selection),
    ),
    for (final forward in [false, true])
      AreoleCommand(
        id: forward ? 'review.comment.next' : 'review.comment.previous',
        label: forward ? 'Nächster Kommentar' : 'Vorheriger Kommentar',
        menu: CommandMenu.view,
        group: 'Kommentare',
        icon: forward
            ? Icons.keyboard_arrow_down_rounded
            : Icons.keyboard_arrow_up_rounded,
        order: forward ? 13 : 12,
        keywords: 'kommentar weiter zurück springen',
        isEnabled: (c) =>
            c.hasDoc && CommentActions.commented(c.doc!.map).isNotEmpty,
        run: (c) {
          final t = CommentActions.step(c.doc!, forward: forward);
          if (t == null) return;
          c.doc!.select(t.id);
          c.canvas?.revealTopic(t.id);
          c.workspace.sidebarPanel = commentsPanelId;
        },
      ),
    AreoleCommand(
      id: 'insert.summary',
      label: 'Zusammenfassung',
      menu: CommandMenu.insert,
      icon: Icons.data_array_rounded,
      order: 42,
      keywords: 'zusammenfassung summary klammer umrandung',
      description: 'Klammer um den Zweig mit zusammenfassendem Zweig',
      isEnabled: (c) {
        final d = c.doc;
        final t = d?.primary;
        return c.hasSelection &&
            t != null &&
            !d!.isRoot(t) &&
            !d.isSummary(t) &&
            d.parentOf(t) != null;
      },
      run: (c) => c.doc!.insertSummary(),
    ),
  ]);
}
