// Registriert den Bereich „Ansichten" in der Shell: Gliederung, Folien,
// Analyse, Filter (Power-Filter, gespeicherte Abfragen, Filter ignorieren),
// Suchen & Ersetzen, Auswählen, Fokus/Drill-down, Ein-/Ausblenden,
// Map-Statistik, Fenster teilen, Mini-Ansicht, Präsentation, Rechtschreibung.
// Aufruf in `createWorkspace()` (lib/main.dart): `registerViewFeatures(ws)`.
//
// Kürzel laut Referenz §6: F3 Zweig fokussieren, F4 Zweig allein /
// andere einblenden, Alt+Strg+Umschalt+A Filter entfernen, Strg+F Suchen,
// Strg+G Suchtext eingeben, Strg+H Ersetzen, F7 Rechtschreibung.
// Präsentation wie die Referenz: Umschalt+F9 (abspielen) und F8 (Walk
// Through). Areole-Ergänzungen (die Referenz hat dafür kein Kürzel):
// Strg+Umschalt+M/O Map/Gliederung, Strg+Umschalt+L Filter-Register.
// Im Suchfeld: Enter/F3 nächster, Umschalt+Enter/Umschalt+F3 voriger Treffer.
// Umschalt+F3 „Unterzweige auswählen" liegt in features/input.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../canvas/canvas_controller.dart';
import '../../canvas/map_canvas.dart';
import '../../design/areole_theme.dart';
import '../../design/tokens.dart';
import '../../document/map_document.dart' show MarkerKind;
import '../filter/filter_bar.dart';
import '../filter/filter_controller.dart';
import '../filter/filter_engine.dart' show toggleIgnoreFilters;
import '../filter/filter_panel.dart';
import '../filter/topic_filter.dart';
import '../../model/mind_map.dart' show MapElementClass, QueryDate;
import '../markers/marker_menu.dart';
import '../outline/outline_view.dart';
import '../present/presentation_view.dart';
import '../present/slide_actions.dart';
import '../present/slides_view.dart';
import '../search/search_bar.dart';
import '../search/search_controller.dart';
import '../search/spell/spell_check_dialog.dart';
import '../search/spell/spell_service.dart';
import '../select/register_select.dart';
import '../analysis/register_analysis.dart';
import '../shell/commands.dart';
import '../shell/sidebar_panels.dart';
import '../shell/workspace.dart';
import 'element_visibility.dart';
import 'map_statistics.dart';
import 'map_view_state.dart';
import 'mini_view.dart';
import 'split_view.dart';
import 'view_registry.dart';
import 'view_widgets.dart';

typedef _K = LogicalKeyboardKey;

/// ID der Gliederungsansicht.
const kOutlineViewId = 'outline';

SingleActivator _key(
  LogicalKeyboardKey k, {
  bool ctrl = false,
  bool shift = false,
  bool alt = false,
}) => SingleActivator(k, control: ctrl, shift: shift, alt: alt);

MapViewState _view(CommandContext c) => MapViewState.of(c.tab!);
FilterController _filter(CommandContext c) => FilterController.of(c.tab!);
MapSearchController _search(CommandContext c) => MapSearchController.of(c.tab!);

bool _isView(CommandContext c, String id) =>
    c.hasDoc && c.workspace.views.activeId(c.tab!) == id;

void registerViewFeatures(Workspace ws) {
  registerSelectFeature(ws);
  registerAnalysisFeature(ws);
  ws.views.bodyWrappers.add(splitBody);
  ws.canvasOverlays.add(
    (context, ctx, tab, mobile) => Positioned(
      left: mobile ? 12 : 16,
      bottom: mobile ? 64 : 16,
      child: MiniView(tab: tab, compact: mobile),
    ),
  );

  // ---------------------------------------------------------- Schnellfilter
  // Rechtsklick auf eine Markierung am Zweig → „Zweige mit dieser
  // Markierung anzeigen/ausblenden" (Referenz: „Schnellfilter ▸").
  FilterController? filterOf(MapCanvasController canvas) {
    for (final t in ws.tabs) {
      if (t.canvas == canvas) return FilterController.of(t);
    }
    return null;
  }

  MarkerQuickFilter.instance = MarkerQuickFilter(
    apply: (canvas, kind, value, {required hide}) {
      filterOf(canvas)?.quick((f) {
        switch (kind) {
          case MarkerKind.icon:
            f.icons.add(value as String);
          case MarkerKind.progress:
            f.progress.add(value as int);
          case MarkerKind.priority:
            f.priorities.add(value as int);
        }
      }, mode: hide ? FilterMode.hide : FilterMode.show);
      ws.refresh();
    },
    clear: (canvas) {
      filterOf(canvas)?.clear();
      ws.refresh();
    },
    isFiltered: (canvas) => filterOf(canvas)?.isFiltered ?? false,
  );

  // ---------------------------------------------------------- Ansichten
  ws.views.register(
    DocumentView(
      id: kOutlineViewId,
      label: 'Gliederung',
      icon: Icons.format_list_bulleted_rounded,
      order: 10,
      shortcut: keysText('Strg+Umschalt+O'),
      builder: (context, ctx, tab) => OutlineView(ctx: ctx, tab: tab),
    ),
  );

  ws.views.register(
    DocumentView(
      id: kSlidesViewId,
      label: 'Folien',
      icon: Icons.slideshow_outlined,
      order: 12,
      builder: (context, ctx, tab) => SlidesView(ctx: ctx, tab: tab),
    ),
  );

  ws.views
    ..registerOverlay(
      ViewOverlay(
        id: 'drill',
        slot: OverlaySlot.topStart,
        listenable: (tab) => MapViewState.of(tab),
        builder: (context, ctx, tab) =>
            MapViewState.of(tab).isDrilled ? DrillBreadcrumb(tab: tab) : null,
      ),
    )
    ..registerOverlay(
      ViewOverlay(
        id: 'filter',
        slot: OverlaySlot.topCenter,
        listenable: (tab) =>
            Listenable.merge([FilterController.of(tab), tab.document]),
        builder: (context, ctx, tab) {
          final f = FilterController.of(tab);
          return f.isFiltered || !f.criteria.isEmpty
              ? FilterBar(ctx: ctx, tab: tab)
              : null;
        },
      ),
    )
    ..registerOverlay(
      ViewOverlay(
        id: 'search',
        slot: OverlaySlot.topEnd,
        listenable: (tab) => MapSearchController.of(tab),
        builder: (context, ctx, tab) => MapSearchController.of(tab).isOpen
            ? MapSearchBar(key: ObjectKey(tab), ctx: ctx, tab: tab)
            : null,
      ),
    )
    ..registerStatusItem(
      StatusItem(
        id: 'filter',
        order: 10,
        builder: (context, ctx, tab) {
          final f = FilterController.of(tab);
          if (!f.isFiltered) return null;
          return _StatusFilter(
            hidden: f.hiddenCount,
            faded: f.fadedCount,
            onTap: () => openFilterPanel(ctx),
          );
        },
      ),
    )
    ..registerStatusItem(
      StatusItem(
        id: 'elements',
        order: 12,
        builder: (context, ctx, tab) {
          if (!tab.document.map.views.visibility.isCustomized) return null;
          return _StatusHint(
            key: const Key('status-elements'),
            icon: Icons.visibility_off_outlined,
            label: 'Ein-/Ausblenden ist aktiv',
            onTap: () => showElementVisibility(context, tab.document),
          );
        },
      ),
    )
    ..registerStatusItem(
      StatusItem(
        id: 'views',
        order: 20,
        builder: (context, ctx, tab) => ViewSwitch(ctx: ctx, tab: tab),
      ),
    );

  ws.panels.register(
    SidebarPanel(
      id: kFilterPanelId,
      label: 'Filter',
      icon: Icons.filter_alt_outlined,
      order: 60,
      builder: (context, ctx) => FilterPanel(ctx: ctx),
    ),
  );

  // Rechtschreibprüfung im Inline-Editor der Map.
  MapCanvas.editorSpellCheck = AreoleSpelling.configuration;
  MapCanvas.editorContextMenu = AreoleSpelling.buildContextMenu;

  ws.commands.registerAll([
    AreoleCommand(
      id: 'view.mode.map',
      label: 'Mapansicht',
      menu: CommandMenu.view,
      group: 'Ansichten',
      icon: Icons.hub_outlined,
      order: 2,
      keywords: 'map karte ansicht',
      shortcuts: [_key(_K.keyM, ctrl: true, shift: true)],
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => _isView(c, ViewRegistry.mapId),
      run: (c) => c.workspace.views.activate(c.tab!, ViewRegistry.mapId),
    ),
    AreoleCommand(
      id: 'view.mode.outline',
      label: 'Gliederung',
      menu: CommandMenu.view,
      group: 'Ansichten',
      icon: Icons.format_list_bulleted_rounded,
      order: 3,
      keywords: 'outline liste gliederungsansicht',
      shortcuts: [_key(_K.keyO, ctrl: true, shift: true)],
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => _isView(c, kOutlineViewId),
      run: (c) => c.workspace.views.activate(c.tab!, kOutlineViewId),
    ),
    AreoleCommand(
      id: 'view.mode.slides',
      label: 'Folien',
      menu: CommandMenu.view,
      group: 'Ansichten',
      icon: Icons.slideshow_outlined,
      order: 3,
      keywords: 'folienansicht präsentation',
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => _isView(c, kSlidesViewId),
      run: (c) => c.workspace.views.activate(
        c.tab!,
        _isView(c, kSlidesViewId) ? ViewRegistry.mapId : kSlidesViewId,
      ),
    ),
    AreoleCommand(
      id: 'slides.fromTopic',
      label: 'Folie von Zweig erstellen',
      menu: CommandMenu.view,
      group: 'Ansichten',
      icon: Icons.add_to_queue_rounded,
      order: 4,
      inContextMenu: true,
      keywords: 'folie neu präsentation',
      isEnabled: (c) => c.hasSelection,
      run: (c) {
        final s = createSlide(c.doc!, c.doc!.primaryId!);
        SlidesViewState.of(c.tab!).select(s.id);
        final n = c.doc!.map.views.slides.length;
        c.toast('Folie $n „${s.name}" erstellt');
      },
    ),
    AreoleCommand(
      id: 'slides.auto',
      label: 'Folien automatisch erstellen',
      menu: CommandMenu.view,
      group: 'Ansichten',
      order: 4,
      inMenu: false,
      keywords: 'folie hauptzweige präsentation',
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        final n = autoCreateSlides(c.doc!);
        c.toast(n == 0 ? 'Keine neuen Folien' : '$n Folien erstellt');
      },
    ),
    AreoleCommand(
      id: 'slides.deleteAll',
      label: 'Alle Folien löschen',
      menu: CommandMenu.view,
      group: 'Ansichten',
      order: 4,
      inMenu: false,
      isEnabled: (c) => c.hasDoc && c.doc!.map.views.slides.isNotEmpty,
      run: (c) => deleteAllSlides(c.doc!),
    ),
    AreoleCommand(
      id: 'present.start',
      label: 'Präsentation abspielen',
      menu: CommandMenu.view,
      group: 'Ansichten',
      icon: Icons.slideshow_rounded,
      order: 4,
      keywords: 'walk-through vortrag vollbild',
      // Referenz: Umschalt+F9 „Präsentation abspielen“, F8 „Walk Through“.
      shortcuts: [_key(_K.f9, shift: true), _key(_K.f8)],
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      run: (c) => startPresentation(c.context, c.tab!),
    ),
    AreoleCommand(
      id: 'present.fromTopic',
      label: 'Präsentation ab aktuellem Zweig',
      menu: CommandMenu.view,
      group: 'Ansichten',
      order: 5,
      keywords: 'walk-through vortrag',
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) =>
          startPresentation(c.context, c.tab!, startId: c.doc!.primaryId),
    ),

    // -------------------------------------------------------- Suchen
    AreoleCommand(
      id: 'search.find',
      label: 'Suchen …',
      menu: CommandMenu.view,
      group: 'Suchen',
      icon: Icons.search_rounded,
      order: 6,
      keywords: 'finden',
      shortcuts: [_key(_K.keyF, ctrl: true), _key(_K.keyG, ctrl: true)],
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        _search(c).openBar();
        c.workspace.views.refresh();
      },
    ),
    AreoleCommand(
      id: 'search.replace',
      label: 'Ersetzen …',
      menu: CommandMenu.view,
      group: 'Suchen',
      icon: Icons.find_replace_rounded,
      order: 7,
      shortcuts: [_key(_K.keyH, ctrl: true)],
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        _search(c).openBar(replace: true);
        c.workspace.views.refresh();
      },
    ),
    AreoleCommand(
      id: 'search.previous',
      label: 'Voriger Suchtreffer',
      menu: CommandMenu.navigate,
      // Kein Kürzel: Umschalt+F3 ist in der Referenz „Unterzweige auswählen“;
      // im Suchfeld gilt Umschalt+Enter.
      isEnabled: (c) => c.hasDoc && _search(c).isOpen,
      run: (c) => _search(c).previous(),
    ),
    AreoleCommand(
      id: 'search.selectAll',
      label: 'Alles suchen',
      menu: CommandMenu.view,
      group: 'Suchen',
      icon: Icons.select_all_rounded,
      order: 7,
      keywords: 'alle treffer auswählen fernglas',
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        final s = _search(c);
        if (!s.isOpen || s.query.isEmpty) {
          s.openBar();
          c.workspace.views.refresh();
          return;
        }
        final n = s.selectAllHits();
        c.toast(n == 1 ? '1 Zweig ausgewählt' : '$n Zweige ausgewählt');
      },
    ),
    AreoleCommand(
      id: 'spell.check',
      label: 'Rechtschreibung …',
      menu: CommandMenu.view,
      group: 'Suchen',
      icon: Icons.spellcheck_rounded,
      order: 8,
      keywords: 'rechtschreibprüfung tippfehler',
      shortcuts: [_key(_K.f7)],
      isEnabled: (c) => c.hasDoc,
      run: runSpellCheck,
    ),
    AreoleCommand(
      id: 'spell.live',
      label: 'Rechtschreibung beim Tippen prüfen',
      menu: CommandMenu.view,
      group: 'Suchen',
      order: 9,
      keywords: 'wellenlinie',
      scope: CommandScope.global,
      isChecked: (_) => AreoleSpelling.enabled.value,
      run: (_) => AreoleSpelling.enabled.value = !AreoleSpelling.enabled.value,
    ),
    for (final l in SpellLanguage.values)
      AreoleCommand(
        id: 'spell.lang.${l.name}',
        label: 'Rechtschreibung: ${l.label}',
        menu: CommandMenu.view,
        group: 'Suchen',
        order: 9,
        inMenu: false,
        keywords: 'sprache festlegen',
        scope: CommandScope.global,
        isChecked: (_) => AreoleSpelling.languages.value.contains(l),
        run: (_) {
          final s = {...AreoleSpelling.languages.value};
          if (!s.remove(l)) s.add(l);
          if (s.isNotEmpty) AreoleSpelling.languages.value = s;
        },
      ),

    // -------------------------------------------------------- Fokus
    // Ersetzt den Grundbefehl: F3 springt bei offener Suche zum nächsten
    // Treffer, sonst „Zweig fokussieren" wie in der Referenz.
    AreoleCommand(
      id: 'view.focusTopic',
      label: 'Zweig fokussieren',
      menu: CommandMenu.view,
      group: 'Fokus',
      icon: Icons.center_focus_strong_outlined,
      order: 16,
      shortcuts: [_key(_K.f3)],
      isEnabled: (c) => c.hasSelection || (c.hasDoc && _search(c).isOpen),
      run: (c) {
        final s = _search(c);
        if (s.isOpen && s.query.isNotEmpty) {
          s.next();
          return;
        }
        final id = c.doc!.primaryId;
        if (id == null) return;
        c.doc!.focusTopic(id);
        c.canvas!.centerOnTopic(id);
      },
    ),
    AreoleCommand(
      id: 'view.branchAlone',
      label: 'Zweig allein einblenden',
      menu: CommandMenu.view,
      group: 'Fokus',
      icon: Icons.filter_center_focus_rounded,
      order: 17,
      inContextMenu: true,
      keywords: 'drill down nur dieser zweig fokus',
      shortcuts: [_key(_K.f4)],
      isEnabled: (c) => c.hasDoc && (_view(c).isDrilled || c.hasNonRootSelection),
      isChecked: (c) => c.hasDoc && _view(c).isDrilled,
      run: (c) {
        final v = _view(c);
        final sel = c.doc!.primary;
        // F4 wie in der Referenz: allein einblenden bzw. andere wieder zeigen.
        if (v.isDrilled && (sel == null || sel.id == v.drillRootId)) {
          v.showOtherBranches();
        } else if (sel != null && !c.doc!.isRoot(sel)) {
          v.showBranchAlone(sel.id);
        } else {
          v.showOtherBranches();
        }
      },
    ),
    AreoleCommand(
      id: 'view.branchUp',
      label: 'Eine Ebene höher einblenden',
      menu: CommandMenu.view,
      group: 'Fokus',
      order: 18,
      isEnabled: (c) => c.hasDoc && _view(c).isDrilled,
      run: (c) => _view(c).showLevelUp(),
    ),
    AreoleCommand(
      id: 'view.otherBranches',
      label: 'Andere Zweige einblenden',
      menu: CommandMenu.view,
      group: 'Fokus',
      order: 19,
      isEnabled: (c) => c.hasDoc && _view(c).isDrilled,
      run: (c) => _view(c).showOtherBranches(),
    ),
    AreoleCommand(
      id: 'view.showAll',
      label: 'Alles einblenden',
      menu: CommandMenu.view,
      group: 'Fokus',
      icon: Icons.unfold_more_double_rounded,
      order: 19,
      keywords: 'filter ebenen drill zurücksetzen',
      isEnabled: (c) => c.hasDoc,
      run: (c) {
        _view(c).showOtherBranches();
        _filter(c).clear();
        c.doc!.expandAll();
      },
    ),

    AreoleCommand(
      id: 'view.miniView',
      label: 'Mini-Ansicht',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.picture_in_picture_alt_outlined,
      order: 24,
      keywords: 'übersicht overview navigator zoom',
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) => c.hasDoc && MiniViewState.of(c.tab!).visible,
      run: (c) {
        final m = MiniViewState.of(c.tab!);
        m.visible = !m.visible;
      },
    ),

    // -------------------------------------------------------- Fenster
    AreoleCommand(
      id: 'view.split.horizontal',
      label: 'Fenster teilen: übereinander',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.horizontal_split_outlined,
      order: 25,
      keywords: 'aufteilen horizontal zwei ansichten',
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) =>
          c.hasDoc &&
          SplitViewState.of(c.tab!).mode == SplitMode.horizontal,
      run: (c) => SplitViewState.of(c.tab!).split(
        SplitViewState.of(c.tab!).mode == SplitMode.horizontal
            ? SplitMode.none
            : SplitMode.horizontal,
      ),
    ),
    AreoleCommand(
      id: 'view.split.vertical',
      label: 'Fenster teilen: nebeneinander',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.vertical_split_outlined,
      order: 26,
      keywords: 'aufteilen vertikal zwei ansichten',
      isEnabled: (c) => c.hasDoc,
      isChecked: (c) =>
          c.hasDoc && SplitViewState.of(c.tab!).mode == SplitMode.vertical,
      run: (c) => SplitViewState.of(c.tab!).split(
        SplitViewState.of(c.tab!).mode == SplitMode.vertical
            ? SplitMode.none
            : SplitMode.vertical,
      ),
    ),
    AreoleCommand(
      id: 'view.split.off',
      label: 'Teilung aufheben',
      menu: CommandMenu.view,
      group: 'Fenster',
      icon: Icons.crop_square_rounded,
      order: 27,
      isEnabled: (c) => c.hasDoc && SplitViewState.isSplit(c.tab!),
      run: (c) => SplitViewState.of(c.tab!).split(SplitMode.none),
    ),

    // -------------------------------------------------------- Detail
    AreoleCommand(
      id: 'view.elements',
      label: 'Ein-/Ausblenden …',
      menu: CommandMenu.view,
      group: 'Detail',
      icon: Icons.layers_outlined,
      order: 30,
      keywords:
          'elemente symbole tags bilder aufgabeninfo notizen links '
          'verbindungen anmerkungen ausblenden einblenden',
      isEnabled: (c) => c.hasDoc,
      run: (c) => showElementVisibility(c.context, c.doc!),
    ),
    for (final e in MapElementClass.values)
      AreoleCommand(
        id: 'view.element.${e.name}',
        label: '${e.label} anzeigen',
        menu: CommandMenu.view,
        group: 'Detail',
        order: 31,
        inMenu: false,
        keywords: 'ein-/ausblenden elementklasse',
        isEnabled: (c) => c.hasDoc,
        isChecked: (c) =>
            c.hasDoc && c.doc!.map.views.visibility.isVisible(e),
        run: (c) => setElementHidden(
          c.doc!,
          e,
          c.doc!.map.views.visibility.isVisible(e),
        ),
      ),
    AreoleCommand(
      id: 'view.elements.reset',
      label: 'Einblenden/Ausblenden auf Vorgabe zurücksetzen',
      menu: CommandMenu.view,
      group: 'Detail',
      order: 32,
      inMenu: false,
      isEnabled: (c) =>
          c.hasDoc && c.doc!.map.views.visibility.isCustomized,
      run: (c) => resetElementVisibility(c.doc!),
    ),
    AreoleCommand(
      id: 'view.statistics',
      label: 'Map-Statistiken …',
      menu: CommandMenu.view,
      group: 'Detail',
      icon: Icons.query_stats_rounded,
      order: 33,
      keywords: 'anzahl zweige wörter notizen links zählen überprüfen',
      isEnabled: (c) => c.hasDoc,
      run: (c) =>
          showMapStatistics(c.context, c.doc!.map, title: c.doc!.title),
    ),

    // -------------------------------------------------------- Filter
    AreoleCommand(
      id: 'filter.panel',
      label: 'Filter …',
      menu: CommandMenu.view,
      group: 'Filter',
      icon: Icons.filter_alt_outlined,
      order: 41,
      keywords: 'power-filter einblenden ausblenden abblenden',
      shortcuts: [_key(_K.keyL, ctrl: true, shift: true)],
      scope: CommandScope.global,
      isEnabled: (c) => c.hasDoc,
      run: openFilterPanel,
    ),
    AreoleCommand(
      id: 'filter.clear',
      label: 'Filter entfernen',
      menu: CommandMenu.view,
      group: 'Filter',
      icon: Icons.filter_alt_off_outlined,
      order: 42,
      shortcuts: [_key(_K.keyA, ctrl: true, alt: true, shift: true)],
      scope: CommandScope.global,
      isEnabled: (c) =>
          c.hasDoc && (_filter(c).isFiltered || !_filter(c).criteria.isEmpty),
      run: (c) => _filter(c).clear(),
    ),
    AreoleCommand(
      id: 'filter.hideSelection',
      label: 'Ausgewählte Zweige ausblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      icon: Icons.visibility_off_outlined,
      order: 43,
      inContextMenu: true,
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => _filter(c).hideSelected(),
    ),
    AreoleCommand(
      id: 'filter.showSelection',
      label: 'Nur ausgewählte Zweige einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      icon: Icons.visibility_outlined,
      order: 44,
      isEnabled: (c) => c.hasNonRootSelection,
      run: (c) => _filter(c).showOnlySelected(),
    ),
    AreoleCommand(
      id: 'filter.ignore',
      label: 'Filter ignorieren',
      menu: CommandMenu.view,
      group: 'Filter',
      icon: Icons.filter_alt_off_outlined,
      order: 44,
      inContextMenu: true,
      keywords: 'optionen immer sichtbar nicht filtern',
      isEnabled: (c) => c.hasNonRootSelection,
      isChecked: (c) {
        if (!c.hasNonRootSelection) return false;
        final sel = c.doc!.selectedTopics.where((t) => !c.doc!.isRoot(t));
        return sel.every((t) => t.ignoreFilters);
      },
      run: (c) => toggleIgnoreFilters(c.doc!),
    ),
    AreoleCommand(
      id: 'filter.quick.notStarted',
      label: 'Nicht gestartete einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 45,
      inMenu: false,
      keywords: 'sofortfilter 0 offen aufgaben',
      isEnabled: (c) => c.hasDoc,
      run: (c) =>
          _filter(c).quick((f) => f.progress.add(0), mode: FilterMode.show),
    ),
    AreoleCommand(
      id: 'filter.quick.inProgress',
      label: 'In Bearbeitung befindliche einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 45,
      inMenu: false,
      keywords: 'sofortfilter angefangen aufgaben',
      isEnabled: (c) => c.hasDoc,
      run: (c) => _filter(
        c,
      ).quick((f) => f.progress.addAll({25, 50, 75}), mode: FilterMode.show),
    ),
    AreoleCommand(
      id: 'filter.quick.today',
      label: 'Heute fällige einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 46,
      inMenu: false,
      keywords: 'sofortfilter fällig heute',
      isEnabled: (c) => c.hasDoc,
      run: (c) =>
          _filter(c).quick((f) => f.end = QueryDate.today, mode: FilterMode.show),
    ),
    AreoleCommand(
      id: 'filter.quick.tomorrow',
      label: 'Morgen fällige einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 46,
      inMenu: false,
      keywords: 'sofortfilter fällig morgen',
      isEnabled: (c) => c.hasDoc,
      run: (c) => _filter(
        c,
      ).quick((f) => f.end = QueryDate.tomorrow, mode: FilterMode.show),
    ),
    AreoleCommand(
      id: 'filter.quick.nextWeek',
      label: 'Nächste Woche fällige einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 47,
      inMenu: false,
      keywords: 'sofortfilter fällig woche',
      isEnabled: (c) => c.hasDoc,
      run: (c) => _filter(
        c,
      ).quick((f) => f.end = QueryDate.nextWeek, mode: FilterMode.show),
    ),
    AreoleCommand(
      id: 'filter.quick.milestones',
      label: 'Meilensteine einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 47,
      inMenu: false,
      keywords: 'sofortfilter meilenstein',
      isEnabled: (c) => c.hasDoc,
      run: (c) =>
          _filter(c).quick((f) => f.milestone = true, mode: FilterMode.show),
    ),
    AreoleCommand(
      id: 'filter.quick.hideDone',
      label: 'Erledigte ausblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      icon: Icons.task_alt_rounded,
      order: 45,
      keywords: 'gepackt abgehakt 100 sofortfilter',
      isEnabled: (c) => c.hasDoc,
      run: (c) =>
          _filter(c).quick((f) => f.progress.add(100), mode: FilterMode.hide),
    ),
    AreoleCommand(
      id: 'filter.quick.overdue',
      label: 'Überfällige einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 46,
      keywords: 'fällig sofortfilter aufgaben',
      isEnabled: (c) => c.hasDoc,
      run: (c) => _filter(c)
          .quick((f) => f.due.add(DueFilter.overdue), mode: FilterMode.show),
    ),
    AreoleCommand(
      id: 'filter.quick.thisWeek',
      label: 'Diese Woche fällige einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 47,
      keywords: 'fällig heute woche sofortfilter',
      isEnabled: (c) => c.hasDoc,
      run: (c) => _filter(c).quick(
        (f) => f.due.addAll({
          DueFilter.overdue,
          DueFilter.today,
          DueFilter.thisWeek,
        }),
        mode: FilterMode.show,
      ),
    ),
    AreoleCommand(
      id: 'filter.quick.priority1',
      label: 'Priorität 1 einblenden',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 48,
      keywords: 'wichtig sofortfilter',
      isEnabled: (c) => c.hasDoc,
      run: (c) =>
          _filter(c).quick((f) => f.priorities.add(1), mode: FilterMode.show),
    ),
    AreoleCommand(
      id: 'filter.quick.sameMarkers',
      label: 'Schnellfilter: Zweige mit diesen Markierungen',
      menu: CommandMenu.view,
      group: 'Filter',
      order: 49,
      inContextMenu: true,
      keywords: 'symbol tag markierung',
      isEnabled: (c) {
        final t = c.hasSelection ? c.doc!.primary : null;
        return t != null &&
            (t.icons.isNotEmpty ||
                t.tags.isNotEmpty ||
                t.task.priority != null);
      },
      run: (c) {
        final t = c.doc!.primary!;
        _filter(c).quick((f) {
          f.icons.addAll(t.icons);
          f.tags.addAll(t.tags);
          if (t.task.priority != null) f.priorities.add(t.task.priority!);
          f.matchAll = false;
        }, mode: FilterMode.show);
      },
    ),
  ]);
}

class _StatusFilter extends StatelessWidget {
  const _StatusFilter({
    required this.hidden,
    required this.faded,
    required this.onTap,
  });
  final int hidden;
  final int faded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      key: const Key('status-filter'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(AreoleRadius.s),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.filter_alt_rounded, size: 14, color: p.accent),
          const SizedBox(width: 4),
          Text(
            hidden > 0
                ? 'Gefiltert · $hidden ausgeblendet'
                : 'Gefiltert · $faded abgeblendet',
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: p.accent,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusHint extends StatelessWidget {
  const _StatusHint({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AreoleRadius.s),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: p.accent),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: kAreoleFont,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: p.accent,
            ),
          ),
        ],
      ),
    );
  }
}
