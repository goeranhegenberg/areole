import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'design/areole_theme.dart';
import 'features/about/about_feature.dart';
import 'features/ai/ai_feature.dart';
import 'features/brainstorm/brainstorm_feature.dart';
import 'features/markers/markers_feature.dart';
import 'features/packing/packing_feature.dart';
import 'features/planning/planning_feature.dart';
import 'features/compare/compare_feature.dart';
import 'features/export/export_feature.dart';
import 'features/content/content_commands.dart';
import 'features/files/files_feature.dart';
import 'features/files/window_bridge.dart';
import 'features/formulas/formulas_feature.dart';
import 'features/gestaltung/gestaltung_feature.dart';
import 'features/index/index_feature.dart';
import 'features/input/input_feature.dart';
import 'features/index/long_text.dart';
import 'features/library/library_feature.dart';
import 'features/library/suggestions_view.dart';
import 'features/mobile/android_file_service.dart';
import 'features/mobile/mobile_back_scope.dart';
import 'features/mobile/mobile_feature.dart';
import 'features/review/review_feature.dart';
import 'features/shell/areole_shell.dart';
import 'features/shell/core_commands.dart';
import 'features/shell/placeholder_panels.dart';
import 'features/shell/workspace.dart';
import 'features/tasks/tasks_feature.dart';
import 'features/structure/structure_feature.dart';
import 'features/templates/templates_feature.dart';
import 'features/views/register_views.dart';
import 'features/web/web_feature.dart';
import 'features/web/web_file_service.dart';

/// [args]: Dateien zum Öffnen (`areole.exe "<pfad>.mmap"`, Explorer „Öffnen mit").
void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  final ws = createWorkspace();
  // Android: Dateien über das Storage Access Framework (content://-URIs).
  final android = !kIsWeb && Platform.isAndroid ? AndroidMapFileService() : null;
  // Web: Dateien als Bytes (Auswahl/Drag & Drop, Speichern = Download).
  final web = kIsWeb ? WebMapFileService() : null;
  final files = registerFilesFeature(ws, service: android ?? web);
  final mobile = registerMobileFeature(ws, service: android);
  if (web != null) registerWebFeature(ws, web);
  ws.recent.load();
  runApp(AreoleApp(workspace: ws));
  mobile.start();
  if (args.isNotEmpty) {
    WidgetsBinding.instance.addPostFrameCallback((_) => files.openPaths(args));
  }
}

/// Arbeitsbereich mit allen registrierten Befehlen und Registern.
///
/// Erweiterungen (Welle 1 ff.) hängen sich hier ein, z. B.
/// `registerNotesFeature(ws)` – siehe CLAUDE.md „Shell erweitern".
Workspace createWorkspace() {
  final ws = Workspace();
  registerCoreCommands(ws);
  registerPlaceholderPanels(ws.panels);
  registerMarkersFeature(ws);
  registerTasksFeature(ws);
  registerPackingFeature(ws);
  registerContentFeature(ws);
  registerStructureFeature(ws);
  registerExportFeature(ws);
  registerTemplatesFeature(ws);
  registerCompareFeature(ws);
  registerViewFeatures(ws);
  registerPlanningFeature(ws);
  registerFormulasFeature(ws);
  registerBrainstormFeature(ws);
  registerLibraryFeature(ws);
  registerIndexFeature(ws);
  registerLongTextFeature(ws);
  registerSuggestionsFeature(ws);
  registerAboutFeature(ws);
  registerAiFeature(ws);
  registerGestaltungFeature(ws);
  registerReviewFeature(ws);
  registerInputFeature(ws);
  return ws;
}

class AreoleApp extends StatelessWidget {
  const AreoleApp({super.key, required this.workspace});
  final Workspace workspace;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: workspace.theme,
      builder: (context, _) {
        // macOS: Titelleiste hell/dunkel wie die App.
        syncWindowAppearance(workspace.themeMode);
        return MaterialApp(
          title: 'Areole',
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: workspace.messengerKey,
          navigatorKey: workspace.navigatorKey,
          theme: buildAreoleTheme(Brightness.light),
          darkTheme: buildAreoleTheme(Brightness.dark),
          themeMode: workspace.themeMode,
          // Zurück-Taste/-Geste (Android): Editor → Startseite → beenden.
          home: MobileBackScope(
            workspace: workspace,
            child: AreoleShell(workspace: workspace),
          ),
        );
      },
    );
  }
}
