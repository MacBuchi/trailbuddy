import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../garmin/watch_buddies.dart'
    show decodeVoiceWatch, kVoiceWatchMessagePrefix;
import '../garmin/watch_providers.dart';
import '../../core/app_colors.dart';
import '../../core/geo.dart';
import '../../core/platform_support.dart';
import '../../core/connectivity.dart';
import '../../core/picture_in_picture.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/safety_note.dart';
import '../../models/start_point.dart';
import '../../models/trail.dart';
import '../coach/coach.dart';
import '../feedback/feedback_dialog.dart';
import '../help/map_tour.dart';
import '../help/tab_tours.dart' show startWelcomeTour;
import '../highlights/highlight_sheet.dart' show maybeShowHighlights;
import '../nearby/buddy_map_layer.dart';
import '../nearby/nearby_core.dart' show BuddyMapEntry;
import '../nearby/nearby_providers.dart';
import '../nearby/nearby_widgets.dart' show LiveShareButton;
import '../rides/airtime_live.dart';
import '../rides/airtime_live_window.dart';
import '../rides/climb_limit_row.dart'
    show offerClimbLimitAfter, takePendingClimbLimit;
import '../../core/screen_awake.dart';
import '../rides/mark_name_dialog.dart';
import '../rides/ride_mark_name.dart';
import '../rides/ride_providers.dart';
import '../rides/ride_split_sheet.dart';
import '../rides/ride_task_handler.dart';
import '../rides/ride_track.dart';
import '../routing/loop_planner.dart' show LoopEndMode, LoopOutcome;
import '../routing/loop_edit_bars.dart';
import '../routing/loop_entry_sheet.dart';
import '../routing/loop_planner_controller.dart';
import '../routing/loop_planner_providers.dart';
import '../routing/loop_planner_sheet.dart';
import '../routing/loop_tool_rail.dart';
import '../routing/map_panel.dart';
import '../routing/route_gpx_import.dart';
import '../routing/route_band.dart';
import '../routing/nav_notice.dart'
    show kNavMessageLeft, kNavMessageOpen, kNavMessageStop;
import '../routing/nav_providers.dart';
import '../routing/nav_service.dart';
import '../routing/nav_sections.dart';
import '../routing/nav_view.dart';
import '../routing/route_progress.dart'
    show
        followCenter,
        glideBearing,
        kNavGlide,
        kNavMinFollowZoom,
        kNavPipZoom,
        kNavZoom,
        pipAheadPx,
        settledBearing,
        turnDeg;
import '../routing/route_elevation.dart'
    show RouteCursorSymbol, routeProfileCursorProvider;
import '../routing/route_profile.dart' show RiderProfile, RoutePrefs;
import '../routing/route_via_providers.dart';
import '../routing/route_vias.dart';
import '../routing/routing_bake.dart'
    show routingBakeOnStartProvider, routingBakeProvider;
import '../routing/via_handles.dart';
import '../routing/trail_head_providers.dart';
import '../trails/trail_navigation.dart' show navigateToPoint;
import '../official/official_trails.dart';
import '../official/official_trails_layer.dart';
import '../official/official_trails_source.dart';
import '../offline_areas/area_draw.dart';
import '../offline_areas/area_draw_overlay.dart';
import '../offline_areas/area_overlay.dart';
import '../offline_areas/area_plan.dart';
import '../offline_areas/area_providers.dart';
import '../offline_areas/area_store.dart';
import '../offline_areas/offline_tool_rail.dart';
import '../trails/grade_shield.dart' show trailColorOf, trailLineStyleOf;
import '../../data/outbox.dart';
import '../../data/providers.dart' show currentUserIdProvider;
import '../../data/trail_cache.dart';
import '../../l10n/l10n.dart';
import '../trails/merge_proposal_card.dart' show mapComparePairProvider;
import '../trails/outbox_providers.dart';
import '../trails/trail_list.dart';
import '../trails/trail_providers.dart';
import '../trails/trail_sheet.dart';
import '../update/update_banner.dart';
import 'map_buttons.dart';
import 'map_search.dart' show kMapSearchFlyZoom, kMapSearchPinDuration;
import 'map_search_panel.dart';
import 'place.dart';
import 'map_legend.dart';
import 'contour_layer.dart' show groundResolution;
import 'contour_providers.dart';
import 'map_view/map_hit_test.dart' show kMapTapSlopPx;
import 'map_view/map_view.dart';
import 'poi.dart';
import 'line_smoothing.dart';
import 'poi_layer.dart';
import 'trail_badges.dart';
import 'trail_hotspots.dart';
import 'trail_quick_card.dart';
import 'position_provider.dart';
import 'poi_source.dart';
import 'start_point_layer.dart';
import 'start_point_sheet.dart';

/// Die Karte: hinter der Fassade `map_view/` (MapLibre auf Android,
/// flutter_map im Web), darüber die Trails des eigenen Netzes als Linien.
/// Eigene grün, nur von Buddys belegte blau, gesperrte oder zerstörte in
/// Warnfarbe — die Farbe sagt, was ICH damit zu tun habe, nicht, wie gut
/// der Trail ist. Ein gelber Rand heißt: Ein Buddy hat in den letzten
/// Tagen einen Hinweis dazu geschrieben (#7). Auf Wunsch Orte aus
/// OpenStreetMap als Stecknadeln (#12); gestrichelt die offiziellen
/// Trails (#13), eine eigene Ebene aus Behördendaten. Und die eigene
/// Fahrt (#28): die laufende Spur, unter den Trails.
///
/// **Was ein Tipp trifft, entscheidet die Fassade**, nicht die
/// Zeichenreihenfolge: Linien zuerst (das Netz liegt über den
/// offiziellen Trails), dann die Nadeln. Die Fahrt und die eigene
/// Position sind Kulisse und melden nichts.
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen>
    with SingleTickerProviderStateMixin {
  // Beim Aufbau gegriffen: Im `dispose` ist `ref` nicht mehr zu lesen.
  late final ScreenHolds _screen = ref.read(screenHoldsProvider);
  static const _rideScreenHold = #ride;

  static const _dachCenter = LatLng(48.8, 10.5);
  static const _initialZoom = 6.0;
  final _trailHotspots = TrailHotspotCache();
  NavRequest? _importedRoute;
  bool _pickingRouteFile = false;

  final _controller = MapViewController(
    initialCenter: _dachCenter,
    initialZoom: _initialZoom,
  );
  bool _fittedOnce = false;

  /// Das Scaffold der Karte: Die Routen-Blätter hängen sich als Persistent
  /// Bottom Sheet daran (`map_panel.dart`) — die Karte darüber bleibt
  /// bedienbar.
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  /// Der ausgewählte Trail (#178): leuchtet, unten steht seine
  /// Schnellkarte. Null: keiner.
  String? _selectedTrailId;

  /// Wo der lange Druck lag (#177), solange sein Menü offen ist.
  LatLng? _pressedPoint;

  /// Ein Fokus-Wunsch (`mapFocusTrailProvider`) auf einen Trail, der
  /// noch nicht in der Liste ist — etwa aus einer Push-Benachrichtigung
  /// beim Kaltstart, bevor die Trails geladen sind. Eingelöst, sobald er
  /// kommt; ein Wunsch auf einen Trail, den man nie sieht, verfällt.
  String? _pendingFocus;

  /// Das Suchfeld oben (#576), geöffnet von der Lupe.
  bool _searchOpen = false;

  /// Die kurze Nadel am Ziel eines Ortsnamens (#596, Fund aus dem Test
  /// von #576): Die Grundkarte trägt den Namen, aber nicht, WO genau.
  /// Weg nach [kMapSearchPinDuration] oder beim nächsten Tipp.
  LatLng? _searchPin;
  Timer? _searchPinTimer;

  /// Die Kamera beim letzten Stillstand — daran hängen Orte und
  /// offizielle Trails (welche Zellen, welcher Ausschnitt).
  MapViewCamera? _camera;

  Timer? _loadDebounce;

  /// Was die Auswahlzeile des Planers gerade meldet (#516): ein Tipp auf
  /// einen Trail oder „Leeren", mit Rückgängig — für ein paar Sekunden.
  LoopBarNote? _loopNote;
  Timer? _loopNoteTimer;
  String? _requestedPois;
  String? _requestedOfficial;

  /// Die Szenen der Karten-Tour (#132) — abgemeldet in [dispose].
  final _coachScenes = <VoidCallback>[];

  /// Der Trail, dessen Schild und Blatt die Tour zeigt: der erste
  /// gezeichnete mit Schild, sonst der erste gezeichnete. Gesetzt bei
  /// jedem Aufbau, gelesen von der Szene [MapCoach.trailSheet].
  Trail? _coachTrail;

  /// Nachladen kurz verzögert, damit ein Wischen über die Karte nicht
  /// zehn Abfragen auslöst.
  static const _loadDelay = Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    // Eine Fahrt, die der Prozess-Kill unterbrochen hat, läuft weiter
    // (#28): Der Service hat derweil in die Datei geschrieben — auf iOS
    // nicht (#644), dann sagt die Leiste, was fehlt.
    unawaited(_restoreRide());
    // Bildschirm an, solange eine Fahrt läuft und ihr Knopf an ist (#445).
    ref.listenManual<bool>(
      rideHoldsScreenProvider,
      (_, on) => _screen.set(_rideScreenHold, on),
      fireImmediately: true,
    );
    // Ebenso eine Navigation, die der Dienst weitergeführt hat (#232,
    // 9.5) — ohne Rückfrage, sie lief ja.
    unawaited(_restoreNavigation());
    // Die Rückrichtung vom Service-Isolate: jeder Messpunkt kommt auf
    // die Karte, solange die App lebt. Der Port dafür entsteht in
    // `main()` (`initRideCommunication`).
    FlutterForegroundTask.addTaskDataCallback(_onRideTick);
    // Bild-im-Bild (#232, 9.6): klein oder groß, und „Beenden" im Fenster.
    ref
        .read(pictureInPictureProvider)
        .listen(
          onMode: _onPipMode,
          onStop: () {
            if (mounted) ref.read(navigationProvider.notifier).stop();
          },
        );
    _registerCoachScenes();
    // Ein Fokus-Wunsch, der VOR dem Aufbau gestellt wurde (Route
    // `/trail/<id>` aus einer Push): `ref.listen` sieht nur Änderungen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _takeFocusWish();
      unawaited(_firstStart());
      // Stücke für den Planer, die beim Start fehlen (#410): Bereiche von
      // vor 0.137.0, ein abgebrochenes Backen. Still, wenn alles liegt.
      if (ref.read(routingBakeOnStartProvider)) {
        unawaited(ref.read(routingBakeProvider.notifier).bakeStored());
      }
    });
  }

  /// Was beim ersten Start über der Karte liegt: erst der
  /// Sicherheitshinweis (#131), dann — IM SELBEN Start — die
  /// Willkommensseite mit der Karten-Tour (#133). PilzBuddy legt einen
  /// Start dazwischen; der Betreiber will „Hinweis vor der ersten Tour",
  /// nicht „einen Start dazwischen" (Plan 3.3). Hier und nicht in der
  /// App-Hülle, weil die Karte nur angemeldet gebaut wird und hinter
  /// einer Update-Sperre gar nicht.
  ///
  /// Gemerkt wird der Hinweis VOR dem Zeigen: Der Dialog ist nicht
  /// wegtippbar, der einzige Ausgang ist „Verstanden"; stirbt die App mit
  /// offenem Dialog, kommt er nicht bei jedem Start wieder. Die Tour
  /// dagegen erst an ihrem Ende oder bei „Nicht jetzt" (#417).
  Future<void> _firstStart() async {
    var shownNote = false;
    if (!ref.read(safetyNoteSeenProvider)) {
      shownNote = true;
      ref.read(safetyNoteSeenProvider.notifier).set(true);
      await showSafetyNoteDialog(context);
      if (!mounted) return;
    }
    // Läuft schon etwas (aus der Kurzanleitung gestartet), nicht
    // dazwischenfahren.
    var overlayShown = shownNote;
    if (!ref.read(mapTourSeenProvider) &&
        !ref.read(coachProvider.notifier).busy) {
      startWelcomeTour(context.l10n, ref, GoRouter.of(context));
      overlayShown = true;
    }
    // Die Neuheiten (#135): gerechnet wird immer — eine frische Installation
    // merkt ihre Version schon jetzt —, gezeigt nur in einem ruhigen Start.
    await maybeShowHighlights(context, ref, mayShow: !overlayShown);
  }

  /// Die Szenen der Karten-Tour (#132): Das Skript sagt WAS geöffnet
  /// wird, hier steht WIE — und wie es wieder zugeht. Direkt geöffnet,
  /// nicht über [_closeTools], das bei einem Entwurf nachfragte; die Tour
  /// beginnt ihn leer und verwirft ihn wieder.
  void _registerCoachScenes() {
    final coach = ref.read(coachRegistryProvider);
    Future<VoidCallback> sheet(Future<void> Function() show) async {
      final navigator = Navigator.of(context);
      var open = true;
      unawaited(show().whenComplete(() => open = false));
      return () {
        if (open) navigator.pop();
      };
    }

    _coachScenes
      ..add(
        coach.registerScene(MapCoach.rail, () async {
          final wasOpen = ref.read(offlineOverlayProvider);
          if (!wasOpen) _openTools();
          return () {
            if (wasOpen || !mounted) return;
            ref.read(areaDraftProvider.notifier).discard();
            ref.read(offlineOverlayProvider.notifier).state = false;
          };
        }),
      )
      ..add(
        coach.registerScene(
          MapCoach.layersSheet,
          () => sheet(() => showMapLayersSheet(context)),
        ),
      )
      // Die Legende (#182): aufklappen, und zu, wenn sie zu war.
      ..add(
        coach.registerScene(MapCoach.legend, () async {
          final legend = ref.read(mapLegendOpenProvider.notifier);
          final wasOpen = ref.read(mapLegendOpenProvider);
          if (!wasOpen) legend.set(true);
          return () {
            if (!wasOpen && mounted) legend.set(false);
          };
        }),
      )
      // Der Planer ist seit 0.74.0 ein Modus mit Leiste: Die Szene öffnet
      // ihn und schließt ihn wieder, wenn sie ihn geöffnet hat.
      ..add(
        coach.registerScene(MapCoach.loopRail, () async {
          final wasOpen = ref.read(loopPlannerProvider).open;
          if (!wasOpen) await _openLoopPlanner();
          return () {
            if (!wasOpen && mounted) {
              ref.read(loopPlannerProvider.notifier).close();
            }
          };
        }),
      )
      // Das Einstiegsblatt (#516): ein frischer Planer mit dem Blatt.
      ..add(
        coach.registerScene(MapCoach.loopEntry, () async {
          final wasOpen = ref.read(loopPlannerProvider).open;
          if (!wasOpen) await _openLoopPlanner(entry: true);
          return () {
            if (!wasOpen && mounted) {
              ref.read(loopPlannerProvider.notifier).close();
            }
          };
        }),
      )
      ..add(
        coach.registerScene(MapCoach.hotspots, () async {
          final trail = _coachTrail;
          if (trail == null) return () {};
          final center = _controller.center;
          final zoom = _controller.zoom;
          _controller.move(trail.start, kTrailDetailZoom - 0.5);
          return () {
            if (mounted) _controller.move(center, zoom);
          };
        }),
      )
      ..add(
        coach.registerScene(MapCoach.trailSheet, () async {
          final trail = _coachTrail;
          // Ohne Trail nichts zu öffnen — der Schritt fällt über `unless`
          // ohnehin weg; ein leerer Schließer hält die Kette trotzdem.
          if (trail == null) return () {};
          return sheet(
            () => showTrailSheet(
              context,
              ref.read(trailByIdProvider(trail.id)) ?? trail,
            ),
          );
        }),
      );
  }

  void _takeFocusWish() {
    final id = ref.read(mapFocusTrailProvider);
    if (id == null) return;
    ref.read(mapFocusTrailProvider.notifier).state = null;
    if (!_focusOn(id)) _pendingFocus = id;
  }

  /// Die Werkzeugleiste „Offline-Karten" öffnen (seit 0.27.0): abdunkeln, was
  /// nicht gespeichert ist, und einen leeren Entwurf beginnen.
  void _openTools() {
    ref.read(areaDraftProvider.notifier).start();
    ref.read(offlineOverlayProvider.notifier).state = true;
  }

  /// Schließen — über X, Knopf „Offline-Karten" oder Zurück. Steht etwas im
  /// Entwurf, wird gefragt; „Weiter bearbeiten" lässt alles offen.
  Future<void> _closeTools() async {
    final draft = ref.read(areaDraftProvider.notifier);
    if (draft.hasChanges && !await confirmDiscardDraft(context)) return;
    if (!mounted) return;
    draft.discard();
    ref.read(offlineOverlayProvider.notifier).state = false;
  }

  /// Der „Schnappschuss": die Kacheln des Ausschnitts in den Entwurf.
  void _addViewport() {
    final camera = _camera;
    if (camera == null) return;
    final b = camera.bounds;
    final keys = tilesInBounds(
      AreaBounds(south: b.south, west: b.west, north: b.north, east: b.east),
    );
    if (keys == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.mapViewportTooLarge)));
      return;
    }
    ref.read(areaDraftProvider.notifier).addAll(keys);
  }

  /// Die Kacheln entlang der eigenen Trails in den Entwurf.
  void _addTrails() {
    final trails = ref.read(trailsProvider).valueOrNull ?? const <Trail>[];
    final along = AreaShape.alongLines([for (final t in trails) t.points]);
    if (along != null) ref.read(areaDraftProvider.notifier).addAll(along.keys);
  }

  /// Speichern: der Dialog misst, fragt und führt aus; danach ist der
  /// Entwurf leer, die Leiste bleibt offen und zeigt den neuen Bestand.
  Future<void> _saveDraft(AreaDraft draft) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final saved = await showSaveDraftDialog(context, draft);
    if (!saved || !mounted) return;
    ref.read(areaDraftProvider.notifier).clear();
    final area = draft.adds.isEmpty
        ? null
        : ref.read(areaDownloadProvider).result;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          area == null
              ? l.mapAreaChangesSaved
              : l.mapAreaSaved(area.name, formatBytes(area.bytes)),
        ),
      ),
    );
  }

  /// Ein fertiger Strich (Stufe C): seine Kacheln in den Entwurf — oder,
  /// wenn er zu groß war, ein Satz statt einer Rechnung, die hängt.
  void _onStroke(Set<int>? keys) {
    final draft = ref.read(areaDraftProvider.notifier);
    if (keys == null) {
      draft.disarm();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.mapStrokeTooLarge)));
      return;
    }
    draft.applyStroke(keys);
  }

  /// Auf den Trail zoomen, wenn er da ist. `false`, wenn nicht.
  ///
  /// Direkt aus der Liste, nicht über `trailByIdProvider`: Im Listener
  /// von `trailsProvider` ist die Familie noch nicht nachgezogen und
  /// antwortete mit dem alten Stand (gemessen: null, obwohl die Liste
  /// den Trail trug).
  bool _focusOn(String id) {
    final t = ref
        .read(trailsProvider)
        .valueOrNull
        ?.where((x) => x.id == id)
        .firstOrNull;
    if (t == null) return false;
    // Blendet der Filter (#66) genau diesen Trail aus, fällt er — sonst
    // führte eine Push-Meldung auf eine leere Stelle. Und die App sagt es.
    final filter = ref.read(trailListFilterProvider);
    if (!passesTrailFilter(
      t,
      filter,
      seenNotes: ref.read(seenNotesProvider),
      snoozed: ref.read(stillValidSnoozesProvider),
    )) {
      ref.read(trailListFilterProvider.notifier).state =
          const TrailListFilter();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          key: const ValueKey('filter-reset-for-focus'),
          content: Text(context.l10n.mapFilterResetForFocus),
        ),
      );
    }
    _fittedOnce = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fitTo([t]);
    });
    return true;
  }

  void _onRideTick(Object data) {
    // „Navigation beenden" in der Benachrichtigung, ein Tipp darauf (#232).
    if (data == kNavMessageStop) {
      ref.read(navigationProvider.notifier).stop();
      return;
    }
    // Der Dienst sah es zuerst (#464): weit neben der Route.
    if (data is String && data.startsWith(kNavMessageLeft)) {
      ref
          .read(navigationProvider.notifier)
          .leave(double.tryParse(data.substring(kNavMessageLeft.length)) ?? 0);
      return;
    }
    if (data == kNavMessageOpen) {
      if (ref.read(navigationProvider) != null) GoRouter.of(context).go('/');
      return;
    }
    // Ein Moment der Ansagen (#525) für die Uhr: Der Dienst spricht, die
    // Brücke zur Uhr lebt hier.
    if (data is String && data.startsWith(kVoiceWatchMessagePrefix)) {
      ref.read(watchSyncProvider.notifier).sendCues(decodeVoiceWatch(data));
      return;
    }
    // Die Erkennung (#36): Takte und Ereignisse für das Fenster.
    if (ref.read(airtimeLiveProvider.notifier).accept(data)) return;
    final point = decodeRideTick(data);
    if (point == null) return;
    ref.read(rideProvider.notifier).acceptTick(point);
    unawaited(ref.read(rideProvider.notifier).stopIfExpired());
  }

  /// Klein geworden: auf die Karte (die Navigation kann auf einem anderen
  /// Reiter weiterlaufen) und die Kamera auf die neue Höhe; groß
  /// geworden: dasselbe zurück.
  void _onPipMode(bool inPip) {
    if (!mounted) return;
    ref.read(pipModeProvider.notifier).state = inPip;
    if (ref.read(navigationProvider) == null) return;
    // Das Fenster hat seinen eigenen Zoom (#415); groß gilt wieder der
    // von vorher.
    if (inPip) {
      _zoomBeforePip = _controller.zoom;
    } else {
      _navZoom = _zoomBeforePip;
    }
    if (inPip) GoRouter.of(context).go('/');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _follow();
    });
  }

  @override
  void dispose() {
    _screen.set(_rideScreenHold, false);
    for (final unregister in _coachScenes) {
      unregister();
    }
    FlutterForegroundTask.removeTaskDataCallback(_onRideTick);
    _loadDebounce?.cancel();
    _loopNoteTimer?.cancel();
    _searchPinTimer?.cancel();
    _glide?.dispose();
    super.dispose();
  }

  /// Geglättete Punkte je Trail, einmal gerechnet: Die Karte baut bei
  /// jeder Kamerabewegung neu, die Trails ändern sich nur mit dem Laden.
  static final _smoothCache = Expando<List<LatLng>>('smoothed');
  // An der PUNKTLISTE, nicht am Trail: Ein Trail-Objekt entsteht neu,
  // sobald sich ein Stern ändert, seine Linie nicht. Dieselbe geglättete
  // Liste heißt für MapLibre „nichts zu übertragen" (`MapLibreLineCache`).
  List<LatLng> _smoothed(Trail t) =>
      _smoothCache[t.points] ??= chaikinSmooth(t.points);

  /// Die Linie trägt die Schwierigkeit (seit 0.42.0), nicht mehr die
  /// Beziehung; eine Meldung liegt als Leuchtrand darum ([_borderOf]).
  Color _colorOf(Trail t) => trailColorOf(t, AppColors.mapGrades);

  /// Der Rand um die Linie sagt den Zustand: gemeldet orange (die
  /// Warnung schlägt den Hinweis — meist kommt beides zusammen, und die
  /// Liste nennt beide Wörter), neuer Hinweis eines Buddys gelb, sonst
  /// der weiße Saum.
  (Color, double) _borderOf(Trail t, Set<String> seenNotes) {
    const c = AppColors.mapLines;
    if (t.status.warns) return (c.warning, 4);
    if (t.hasFreshNote(seen: seenNotes)) return (c.note, 4);
    return (c.halo!, c.haloBorderWidth);
  }

  void _onCameraIdle(MapViewCamera camera) {
    if (!mounted) return;
    setState(() => _camera = camera);
    ref.read(mapVisibleBoundsProvider.notifier).state = camera.bounds;
    // Der Maßstab der Höhenlinien (#271) — in Metern je Pixel, nie als
    // Zoomstufe (die beiden Engines zählen Zoom verschieden).
    final b = camera.bounds;
    ref.read(contourViewProvider.notifier).state = (
      bounds: b,
      metersPerPixel: groundResolution(
        west: b.west,
        east: b.east,
        south: b.south,
        north: b.north,
        widthPixels: camera.size.width,
      ),
    );
  }

  /// Orte und offizielle Trails für den Ausschnitt nachladen — je
  /// Ausschnitt EIN Versuch: Ohne Netz änderte sonst jede Antwort den
  /// Zustand, der Neuaufbau fragte wieder — alle halbe Sekunde.
  void _scheduleLoads({
    required List<PoiCell>? cells,
    required Set<PoiGroup> groups,
    required ({double s, double w, double n, double e})? officialView,
  }) {
    final poiKey = cells == null
        ? null
        : '${cells.join(';')}|${groups.map((g) => g.name).join(',')}';
    final officialKey = officialView == null
        ? null
        : '${officialView.s},${officialView.w},${officialView.n},${officialView.e}';
    final poisDue = poiKey != null && poiKey != _requestedPois;
    final officialDue =
        officialKey != null && officialKey != _requestedOfficial;
    if (poiKey == null) _requestedPois = null;
    if (officialKey == null) _requestedOfficial = null;
    if (!poisDue && !officialDue) return;
    if (poisDue) _requestedPois = poiKey;
    if (officialDue) _requestedOfficial = officialKey;
    _loadDebounce?.cancel();
    _loadDebounce = Timer(_loadDelay, () {
      if (!mounted) return;
      if (poisDue) {
        unawaited(
          ref.read(poiControllerProvider.notifier).ensure(cells!, groups),
        );
      }
      if (officialDue) {
        unawaited(
          ref
              .read(officialTrailsControllerProvider.notifier)
              .ensure(officialView!),
        );
      }
    });
  }

  /// Ein Tipp ins Leere: Wartet der Planer auf seinen Start, ist der Tipp
  /// der Start; sonst hebt er die Auswahl eines Trails auf (#178).
  void _onMapTap(MapTap tap) {
    _clearSearchPin();
    if (_takeLoopStart(tap)) return;
    if (_selectedTrailId != null) setState(() => _selectedTrailId = null);
  }

  /// Wartet der Planer auf seinen Start oder sein Ziel (#331), ist der
  /// Tipp dieser Punkt.
  bool _takeLoopStart(MapTap tap) => _takeLoopPick(tap.point);

  /// Ein Tipp für Start, Ziel oder Zwischenpunkt. Steht danach im
  /// Einstieg eine Route bereit (#516, Konzept-Routing 12.3: mit
  /// gesetztem Ziel gleich das Ergebnis), wird gerechnet.
  bool _takeLoopPick(LatLng p) {
    final notifier = ref.read(loopPlannerProvider.notifier);
    if (!notifier.takePick(p)) return false;
    if (notifier.entryRouteReady) unawaited(_computeLoop());
    return true;
  }

  /// Der Planer als Modus (seit 0.74.0): Leiste links, Tipps wählen
  /// Trails. Die Leiste „Offline-Karten" geht dafür zu — zwei Leisten links passen
  /// nicht nebeneinander.
  Future<void> _openLoopPlanner({LatLng? start, bool entry = false}) async {
    if (ref.read(offlineOverlayProvider)) {
      await _closeTools();
      if (!mounted || ref.read(offlineOverlayProvider)) return;
    }
    setState(() => _selectedTrailId = null);
    ref.read(loopPlannerProvider.notifier).open(start: start, entry: entry);
  }

  /// Der Trailkopf als Start oder Ziel (#331 Schritt 2), aus dem
  /// Trail-Blatt: Planer auf, Punkt gesetzt, der Trail eingepasst — das
  /// Blatt kann aus der Liste kommen, und die Karte stand woanders.
  Future<void> _planFromTrailHead(LoopTrailHeadRequest request) async {
    final trail = ref.read(trailByIdProvider(request.trailId));
    if (trail == null) return;
    await _openLoopPlanner();
    if (!mounted || !ref.read(loopPlannerProvider).open) return;
    ref
        .read(loopPlannerProvider.notifier)
        .takeTrailHead(trail, asTarget: request.asTarget);
    _fittedOnce = true;
    _fitTo([trail]);
  }

  /// Ein Ort als Start, Zwischenpunkt oder Ziel (#331 Schritte 3 und 4),
  /// aus seinem Blatt: Er liegt schon im Bild, also nichts einpassen.
  Future<void> _planFromPlace(
    LatLng at,
    LoopPlaceRole role, {
    String? name,
  }) async {
    if (!ref.read(loopPlannerProvider).open) await _openLoopPlanner();
    if (!mounted || !ref.read(loopPlannerProvider).open) return;
    ref.read(loopPlannerProvider.notifier).takePlace(at, role, name: name);
  }

  /// Ein gemerkter Startpunkt als Start aus seinem Blatt (#543): wie ein
  /// Ort, mit Namen, und er ist der zuletzt gewählte.
  Future<void> _planFromStartPoint(StartPoint p) async {
    if (!ref.read(loopPlannerProvider).open) await _openLoopPlanner();
    if (!mounted || !ref.read(loopPlannerProvider).open) return;
    ref.read(loopPlannerProvider.notifier).takeStartPoint(p, asTarget: false);
  }

  /// Ein Tipp auf einen vorab gesetzten Zwischenpunkt nimmt ihn weg — mit
  /// Rückgängig, wie auf der Linie.
  void _removeWaypoint(int k) {
    final notifier = ref.read(loopPlannerProvider.notifier);
    final before = ref.read(loopPlannerProvider).waypoints;
    notifier.removeWaypoint(k);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('loop-waypoint-removed'),
          content: Text(context.l10n.mapViaRemoved),
          action: SnackBarAction(
            label: context.l10n.commonUndo,
            onPressed: () => notifier.setWaypoints(before),
          ),
          persist: false,
        ),
      );
  }

  /// Eine Meldung in der Auswahlzeile des Planers (#516), mit Rückgängig;
  /// die nächste ersetzt sie, nach ein paar Sekunden ist sie weg.
  void _showLoopNote(String text, VoidCallback undo) {
    _loopNoteTimer?.cancel();
    setState(
      () => _loopNote = (
        text: text,
        undo: () {
          undo();
          _clearLoopNote();
        },
      ),
    );
    _loopNoteTimer = Timer(kLoopNoteDuration, _clearLoopNote);
  }

  void _clearLoopNote() {
    _loopNoteTimer?.cancel();
    _loopNoteTimer = null;
    if (mounted && _loopNote != null) setState(() => _loopNote = null);
  }

  /// „Leeren" in der Auswahlzeile: Trails, Sterne und Zwischenpunkte
  /// heraus — mit Rückgängig statt Rückfrage.
  void _clearLoopSelection() {
    final notifier = ref.read(loopPlannerProvider.notifier);
    final before = ref.read(loopPlannerProvider);
    notifier
      ..clearSelection()
      ..setWaypoints(const []);
    _showLoopNote(context.l10n.loopBarCleared, () {
      notifier
        ..restoreSelection(before.selected, before.mandatory)
        ..setWaypoints(before.waypoints);
    });
  }

  /// Schließen: Ergebnis-Blatt zu, Modus aus, aufgeräumt (Konzept-Routing
  /// 10.5). War etwas gesetzt, kommt eine Meldung mit „Rückgängig" statt
  /// einer Rückfrage; [undo] falsch, wenn nicht der Nutzer schließt
  /// (Navigation startet).
  LoopClosed? _closeLoopPlanner({bool undo = true}) {
    if (_loopPanelOpen) closeMapPanel();
    _clearLoopNote();
    final closed = ref.read(loopPlannerProvider.notifier).close();
    if (closed == null || !undo) return closed;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('loop-closed'),
          content: Text(context.l10n.loopClosed),
          action: SnackBarAction(
            label: context.l10n.commonUndo,
            onPressed: () => unawaited(_restoreLoop(closed)),
          ),
          // Seit Flutter 3.47 bliebe eine Leiste mit Aktion stehen (#371).
          persist: false,
        ),
      );
    return closed;
  }

  /// „Rückgängig" nach dem Schließen: Planer, Auswahl und — wenn eins da
  /// war — das Ergebnis-Blatt wieder, ohne neu zu rechnen. Nach dem Ende
  /// der Navigation ([quick]) führt von dort EIN Schritt zur normalen
  /// Karte (Konzept-Routing 10.5).
  Future<void> _restoreLoop(LoopClosed closed, {bool? quick}) async {
    if (ref.read(offlineOverlayProvider)) {
      await _closeTools();
      if (!mounted || ref.read(offlineOverlayProvider)) return;
    }
    setState(() => _selectedTrailId = null);
    ref.read(loopPlannerProvider.notifier).restore(closed, quick: quick);
    if (!closed.hasResult || _loopPanelOpen) return;
    await _showLoopResult(compute: false);
  }

  /// „Runde vorschlagen" im Einstieg (#516 Schritt 4).
  Future<void> _suggestLoop() async {
    if (_loopPanelOpen) {
      unawaited(ref.read(loopPlannerProvider.notifier).suggest());
      return;
    }
    await _showLoopResult(suggest: true);
  }

  Future<void> _computeLoop() async {
    if (_loopPanelOpen) {
      unawaited(ref.read(loopPlannerProvider.notifier).compute());
      return;
    }
    await _showLoopResult();
  }

  Future<void> _importGpxRoute() async {
    if (_pickingRouteFile) return;
    _pickingRouteFile = true;
    final NavRequest? route;
    try {
      route = await pickGpxRoute(context, ref);
    } finally {
      _pickingRouteFile = false;
    }
    if (!mounted || route == null || !ref.read(loopPlannerProvider).entry) {
      return;
    }
    final scaffold = _scaffoldKey.currentState;
    if (scaffold == null) return;
    _closeLoopPlanner(undo: false);
    setState(() => _importedRoute = route);
    final closed = showGpxRoutePanel(scaffold, route);
    try {
      await closed;
    } finally {
      if (mounted && identical(_importedRoute, route)) {
        setState(() => _importedRoute = null);
      }
    }
  }

  /// Das Ergebnis-Blatt, bis es zu ist. Kam der Planer über einen
  /// Einstieg mit fertigem Auftrag und hat sich nichts geändert, schließt
  /// das Blatt den ganzen Planer (Schnell zu, Konzept-Routing 10.4) — und
  /// ein Trail, der vorher ausgewählt war, ist es wieder.
  Future<void> _showLoopResult({
    bool compute = true,
    bool suggest = false,
  }) async {
    final scaffold = _scaffoldKey.currentState;
    if (scaffold == null) return;
    final shown = showLoopResultPanel(
      scaffold,
      compute: compute,
      suggest: suggest,
    );
    _loopPanel = shown;
    await shown;
    if (!identical(_loopPanel, shown)) return;
    _loopPanel = null;
    if (!mounted) return;
    final s = ref.read(loopPlannerProvider);
    if (!s.open || !s.quick) return;
    final back = _quickReturnTrailId;
    // Ein frischer Auftrag hat nichts, was „Rückgängig" holen müsste; eine
    // gebaute Runde, die nach der Navigation wieder dasteht, schon.
    _closeLoopPlanner(undo: s.selected.isNotEmpty || s.waypoints.isNotEmpty);
    if (back != null && ref.read(trailByIdProvider(back)) != null) {
      setState(() => _selectedTrailId = back);
    }
  }

  Future<void>? _loopPanel;
  bool get _loopPanelOpen => _loopPanel != null;

  /// Der Trail, der vor einem Einstieg mit fertigem Auftrag ausgewählt
  /// war — „Schnell zu" wählt ihn wieder (Konzept-Routing 10.5).
  String? _quickReturnTrailId;

  /// Die Planung, aus deren Ergebnis die laufende Navigation kam: Nach
  /// ihrem Ende steht sie wieder da (Konzept-Routing 10.5).
  LoopClosed? _navReturn;

  /// Ein Einstieg mit fertigem Auftrag (#356 PR 7, Konzept-Routing 10.3):
  /// „Als Ziel" im Trail-Blatt, das Navi-Symbol, „Ziel hier", „Als Ziel"
  /// im Ort-Blatt — ohne offenen Planer ([_routeTo]). Ein frischer Planer
  /// mit Ziel, gerechnet wird sofort. Bei offenem Planer ist jeder dieser
  /// Einstiege seit #516 das Ziel DIESER Planung; die Rückfrage „Planung
  /// ersetzen?" (bis 0.171.0) gibt es damit nicht mehr.
  Future<void> _planRoute(
    LatLng target, {
    String? trailId,
    RouteMode? style,
    String? name,
    bool saved = false,
  }) async {
    final returnTo = _selectedTrailId;
    if (ref.read(offlineOverlayProvider)) {
      await _closeTools();
      if (!mounted || ref.read(offlineOverlayProvider)) return;
    }
    setState(() => _selectedTrailId = null);
    _quickReturnTrailId = returnTo;
    ref
        .read(loopPlannerProvider.notifier)
        .beginRoute(
          target,
          trailId: trailId,
          style: style,
          targetName: name,
          targetSaved: saved,
        );
    await _showLoopResult();
  }

  /// „Ziel hier" und „Als Ziel" (bis #516 „Route bis hier", „Route
  /// hierher", „Zum Trailkopf"): Bei offenem Planer ist der Punkt — oder
  /// der Kopf von [trail] — das Ziel DIESER Planung (#418) — Auswahl, Sterne, Start und
  /// Zwischenpunkte bleiben, also keine Rückfrage, und gerechnet wird
  /// sofort. Am Pixel stand der Planer auf „Kein Ziel gesetzt", und „Route
  /// bis hier" wollte den gewählten Trail verwerfen. Ohne Planer ein
  /// fertiger Auftrag wie bisher.
  Future<void> _routeTo(
    LatLng target, {
    Trail? trail,
    String? name,
    bool saved = false,
  }) async {
    if (!ref.read(loopPlannerProvider).open) {
      return _planRoute(target, trailId: trail?.id, name: name, saved: saved);
    }
    final planner = ref.read(loopPlannerProvider.notifier);
    if (trail != null) {
      planner.takeTrailHead(trail, asTarget: true);
    } else {
      planner.takePlace(target, LoopPlaceRole.target, name: name, saved: saved);
    }
    if (_loopPanelOpen) {
      unawaited(planner.compute());
      return;
    }
    await _showLoopResult();
  }

  /// Ein Tipp auf einen Zwischenpunkt nimmt ihn weg — mit Rückgängig.
  void _removeVia(ViaRef r) {
    final notifier = ref.read(routeViaProvider.notifier);
    final before = ref.read(routeViaProvider)?.vias;
    if (before == null) return;
    notifier.remove(r);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('via-removed'),
          content: Text(context.l10n.mapViaRemoved),
          action: SnackBarAction(
            label: context.l10n.commonUndo,
            onPressed: () => notifier.set(before),
          ),
          persist: false,
        ),
      );
  }

  void _onHit(Object hit, MapTap tap) {
    _clearSearchPin();
    // Auch ein Tipp auf eine Linie ist ein Punkt, solange der Planer
    // seinen Start sucht — ein Trailkopf ist ein guter Start. Ein Ort
    // gibt seine Lage, nicht die des Fingers (#331 Schritt 3).
    if (_takeLoopPick(switch (hit) {
      final Poi p => p.position,
      final StartPoint p => p.position,
      _ => tap.point,
    })) {
      return;
    }
    switch (hit) {
      case final TrailHotspot hotspot:
        _controller.move(
          hotspot.center,
          (tap.camera.zoom.floor() + 2)
              .clamp(0, kTrailDetailZoom + 0.1)
              .toDouble(),
        );
      // Ein Tipp auf die Verbindung eines Ergebnisses: ein Zwischenpunkt
      // (#234), solange sein Ergebnis die Punkte annimmt.
      case final RouteLegHit h:
        ref.read(routeViaProvider.notifier).insert(h, tap.point);
      case LoopWaypointHit(:final index):
        _removeWaypoint(index);
      // Eine Fahne öffnet dieselbe Wahl wie ihre Zeile im Kopf (#516).
      case LoopFlagHit.start:
        unawaited(showLoopStartChoice(context, ref));
      case LoopFlagHit.target:
        unawaited(showLoopTargetChoice(context, ref));
      case final Trail t:
        // Im Planer wählt ein Tipp den Trail an oder ab (#178).
        if (ref.read(loopPlannerProvider).open) {
          final planner = ref.read(loopPlannerProvider.notifier);
          final before = ref.read(loopPlannerProvider);
          final result = planner.toggle(t);
          final l = context.l10n;
          final name = t.displayName(l);
          switch (result) {
            case LoopToggle.connector || LoopToggle.pending:
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(
                  SnackBar(
                    key: const ValueKey('loop-not-pickable'),
                    content: Text(
                      result == LoopToggle.connector
                          ? l.mapLoopConnector(name)
                          : l.mapLoopPending(name),
                    ),
                  ),
                );
            // Jeder Tipp sagt, was er geändert hat, mit Rückgängig (#375) —
            // seit #516 in der Auswahlzeile: Als Leiste verdeckte es die
            // Leiste und „Meine Position".
            case LoopToggle.selected || LoopToggle.deselected:
              _showLoopNote(
                result == LoopToggle.selected
                    ? l.mapLoopAdded(name)
                    : l.mapLoopRemoved(name),
                () =>
                    planner.restoreSelection(before.selected, before.mandatory),
              );
          }
          return;
        }
        // Sonst: auswählen — er leuchtet, unten die Schnellkarte; ein
        // zweiter Tipp auf DENSELBEN Trail öffnet gleich das Blatt.
        if (_selectedTrailId == t.id) {
          _openSelected();
        } else {
          setState(() => _selectedTrailId = t.id);
        }
      case final OfficialTrail o:
        showOfficialTrailSheet(context, o);
      case final Poi p:
        _showPoi(p);
      // Ein gemerkter Startpunkt (#543): wie ein Ort, mit Navi-App.
      case final StartPoint p:
        _showStartPoint(p);
      // Ein Buddy (#519): wer, wie genau, wie alt.
      case final BuddyMapHit b:
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              key: const ValueKey('buddy-map-hit'),
              content: Text(buddyMapHitText(context.l10n, b)),
              persist: false,
            ),
          );
    }
  }

  void _showPoi(Poi p) => showPoiSheet(
    context,
    p,
    onPlan: (role) => unawaited(_planFromPlace(p.position, role, name: p.name)),
    onRoute: () => unawaited(_routeTo(p.position, name: p.name)),
    onRemember: () => unawaited(
      rememberStartPoint(
        context,
        ref,
        p.position,
        name: p.name ?? p.kind.label(context.l10n),
      ),
    ),
  );

  void _showStartPoint(StartPoint p) => showStartPointSheet(
    context,
    p,
    onStart: () => unawaited(_planFromStartPoint(p)),
    onTarget: () {
      ref.read(loopPlannerProvider.notifier).noteStartPointChosen(p);
      unawaited(_routeTo(p.position, name: p.name, saved: true));
    },
    onRemember: (p) =>
        unawaited(rememberStartPoint(context, ref, p.position, name: p.name)),
  );

  /// Ein Treffer der Suche (#576): wie ein Tipp auf die Karte. Ein Trail
  /// wird eingepasst und leuchtet (unten die Schnellkarte), ein Ort oder
  /// Startpunkt kommt in die Mitte, und sein Blatt geht auf — wartet der
  /// Planer auf einen Punkt, ist der Treffer dieser Punkt.
  void _pickSearchHit(Object hit) {
    setState(() => _searchOpen = false);
    switch (hit) {
      case final Trail t:
        if (_focusOn(t.id)) setState(() => _selectedTrailId = t.id);
      case final Poi p:
        _flyTo(p.position);
        if (!_takeLoopPick(p.position)) _showPoi(p);
      case final StartPoint p:
        _flyTo(p.position);
        if (!_takeLoopPick(p.position)) _showStartPoint(p);
      // Ein Ortsname (#576 Stufe 2): hin, so nah wie seine Art es will;
      // eine Hütte ist zugleich ein Ort der Karte und öffnet ihr Blatt.
      // Die übrigen tragen ihren Namen schon in der Grundkarte.
      case final Place p:
        _flyTo(p.position, zoom: p.kind.flyZoom);
        if (_takeLoopPick(p.position)) return;
        _showSearchPin(p.position);
        if (p.asPoi case final poi?) _showPoi(poi);
    }
  }

  void _showSearchPin(LatLng at) {
    _searchPinTimer?.cancel();
    setState(() => _searchPin = at);
    _searchPinTimer = Timer(kMapSearchPinDuration, _clearSearchPin);
  }

  void _clearSearchPin() {
    _searchPinTimer?.cancel();
    _searchPinTimer = null;
    if (_searchPin != null && mounted) setState(() => _searchPin = null);
  }

  /// Nah genug heran, dass man den Ort in seiner Umgebung sieht — wer
  /// schon näher ist, bleibt dort.
  void _flyTo(LatLng at, {double zoom = kMapSearchFlyZoom}) {
    _fittedOnce = true;
    _controller.move(at, math.max(_controller.zoom, zoom));
  }

  /// „Meine Position": eine der Stellen, die nach der Berechtigung
  /// fragen (`currentPositionProvider`; läuft der Punkt schon, gilt er).
  /// Danach läuft der Punkt mit.
  Future<void> _locateMe() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final fix = await ref.read(currentPositionProvider)();
    if (!mounted) return;
    if (fix == null) {
      final blocked = await ref.read(locationBlockedProvider)();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            blocked ? l.mapPositionBlockedInBrowser : l.mapPositionUnavailable,
          ),
        ),
      );
      return;
    }
    _fittedOnce = true;
    final zoom = _controller.zoom;
    _controller.move(
      LatLng(fix.latitude, fix.longitude),
      zoom < 14 ? 15 : zoom,
    );
    ref.invalidate(positionStreamProvider);
  }

  /// Navigation starten (#232, Konzept-Routing 9.4): erst fragen
  /// (Aufzeichnen, Bildschirm), dann der Standort — die einzige Stelle,
  /// die dafür nach der Berechtigung fragt, ist wie bei „Meine Position"
  /// der Fix. Ohne Standort keine Folgeansicht.
  Future<void> _startNavigation(NavRequest request) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final rides = ref.read(rideProvider.notifier);
    final canRecord =
        ref.read(rideRecordingAvailableProvider) && !rides.isRunning;
    // Eine Fahrt kennt ihre Trails nicht: die Karte leitet sie aus dem
    // Netz ab (9.9), mit der Korridor-Regel des Zerlege-Blatts.
    if (request.sections == null) {
      final trails = ref.read(trailsProvider).valueOrNull ?? const <Trail>[];
      request = NavRequest(
        points: request.points,
        title: request.title,
        startAlongM: request.startAlongM,
        sections: navSectionsOfLine(context.l10n, request.points, trails),
        fromPlanner: request.fromPlanner,
        profile: request.profile,
        routePrefs: request.routePrefs,
        start: request.start,
      );
    }
    final watchSync = ref.read(watchSyncProvider.notifier);
    // Aus dem Ergebnis des Planers ist schon gewählt (#517): kein zweites
    // Blatt. Sonst fragt das Start-Blatt mit denselben Chips.
    final chosen = request.start;
    final choice = chosen != null
        ? NavStartChoice(
            record: canRecord && chosen.record,
            watch: chosen.watch,
          )
        : await showNavStartSheet(
            context,
            title: request.title,
            canRecord: canRecord,
            summary: navStartSummary(l, request),
            onWatchFound: () => watchSync.prepare(request.points),
          );
    if (choice == null || !choice.watch) watchSync.discardPrepared();
    if (choice == null || !mounted) return;
    // Der erste Fix kann dauern (kalter Empfänger): Die Leiste sagt es,
    // bis er da ist (Konzept-Routing 10.6).
    final searching = messenger.showSnackBar(
      SnackBar(
        key: const ValueKey('nav-searching'),
        duration: const Duration(minutes: 2),
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(l.mapNavSearching)),
          ],
        ),
      ),
    );
    Position? fix;
    try {
      fix = await ref.read(currentPositionProvider)();
    } finally {
      searching.close();
    }
    if (!mounted) return;
    if (fix == null) {
      final blocked = await ref.read(locationBlockedProvider)();
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            blocked ? l.mapNavBlockedInBrowser : l.mapNavNoPosition,
          ),
        ),
      );
      return;
    }
    // Die Karte gehört jetzt der Route: Blätter, Planer und Auswahl zu.
    if (ref.read(offlineOverlayProvider)) {
      await _closeTools();
      if (!mounted || ref.read(offlineOverlayProvider)) return;
    }
    closeMapPanel();
    final closed = ref.read(loopPlannerProvider).open
        ? _closeLoopPlanner(undo: false)
        : null;
    _navReturn = request.fromPlanner ? closed : null;
    setState(() => _selectedTrailId = null);
    if (choice.record) {
      final result = await rides.start();
      if (!mounted) return;
      if (result != RideStartResult.started) {
        // Die Navigation läuft trotzdem — nur ohne Aufzeichnung.
        messenger.showSnackBar(SnackBar(content: Text(l.mapNavRecordFailed)));
      }
    }
    final nav = ref.read(navigationProvider.notifier);
    // Vor dem Start: Die Uhr folgt dieser Navigation (die Route geht, sobald
    // sie steht) — oder, mit dem Schalter aus, keiner mehr.
    ref.read(watchSyncProvider.notifier).follow(choice.watch);
    if (!_beginNavigation(
      request.points,
      request.title,
      request.startAlongM,
      request.sections,
      profile: request.profile,
      routePrefs: request.routePrefs,
    )) {
      return;
    }
    nav.onFix(
      LatLng(fix.latitude, fix.longitude),
      headingDeg: fix.heading,
      speedMps: fix.speed,
      at: fix.timestamp,
    );
    _follow();
  }

  bool _beginNavigation(
    List<LatLng> points,
    String title,
    double startAlongM,
    NavSections? sections, {
    RiderProfile? profile,
    RoutePrefs? routePrefs,
  }) {
    if (!ref
        .read(navigationProvider.notifier)
        .start(
          points,
          title,
          startAlongM: startAlongM,
          sections: sections,
          profile: profile,
          routePrefs: routePrefs,
        )) {
      return false;
    }
    _fittedOnce = true;
    _navZoom = kNavZoom;
    ref.invalidate(positionStreamProvider);
    return true;
  }

  /// Die App startet neu, während der Dienst navigiert (weggewischt, vom
  /// System beendet): weiter ab seinem Stand. Die Kamera folgt mit dem
  /// ersten Fix des Positionsstroms.
  Future<void> _restoreNavigation() async {
    final route = await ref.read(navServiceBridgeProvider).restore();
    if (route == null || !mounted || ref.read(navigationProvider) != null) {
      return;
    }
    _beginNavigation(
      route.points,
      route.title,
      route.startAlongM,
      route.sections,
    );
  }

  /// Der Zoom der Folgeansicht: [kNavZoom] beim Start, danach der, den die
  /// zwei Finger gelassen haben — gelesen beim nächsten Fix.
  double? _navZoom;

  /// Der Zoom der Folgeansicht, bevor das Bild-im-Bild seinen nahm.
  double? _zoomBeforePip;

  /// Die Höhe, für die [_follow] zuletzt gerechnet hat.
  double? _followHeight;

  /// Die Kamera auf den letzten Fix: gedreht nach dem Kurs, die Position
  /// im unteren Drittel. Mit „Norden" genordet und mittig.
  ///
  /// Die Position springt mit jedem Fix (ein paar Pixel; der Punkt bleibt
  /// so genau auf seinem Platz), die DREHUNG gleitet über [kNavGlide] auf
  /// den neuen Kurs (#676). Liegt ein Finger auf der Karte, bleibt die
  /// Kamera, wo die Hand sie hat — das Gleiten setzte sie sonst Bild für
  /// Bild zurück, und zwei Finger kämen nie zum Zoomen.
  void _follow() {
    final session = ref.read(navigationProvider);
    final state = session?.state;
    if (session == null || state == null) return;
    if (_pointersOnMap > 0) {
      _glide?.stop();
      return;
    }
    final pip = ref.read(pipModeProvider);
    final camera = _controller.zoom;
    final zoom = pip
        ? kNavPipZoom
        : _navZoom ?? (camera < kNavMinFollowZoom ? kNavZoom : camera);
    if (!pip) _navZoom = null;
    // Die Höhe des Fensters, nicht die der letzten Kamera: Gleich nach dem
    // Wechsel ins Bild-im-Bild meldet die noch das Vollbild, und die
    // Position lag 120 dp voraus unter einem 176 dp hohen Fenster (#415).
    final height = MediaQuery.sizeOf(context).height;
    _followHeight = height;
    final shown = _shownBearing;
    final target = session.north
        ? 0.0
        : settledBearing(_glideTo ?? shown, session.bearingDeg);
    _followFrame = (
      position: state.position,
      zoom: zoom,
      height: height,
      aheadPx: pip ? pipAheadPx(height) : null,
      north: session.north,
    );
    _glide?.stop();
    // Erster Fix, „Norden", Bild-im-Bild, reduzierte Bewegung: sofort,
    // ohne Fahrt (Design-README 9).
    if (shown == null ||
        session.north ||
        pip ||
        MediaQuery.disableAnimationsOf(context)) {
      _glideFrom = _glideTo = target;
      _followAt(target);
      return;
    }
    _glideFrom = shown;
    _glideTo = target;
    _followAt(shown);
    if (turnDeg(shown, target).abs() > 0.1) {
      (_glide ??= createTicker(_onGlide)).start();
    }
  }

  void _fingerOff() {
    if (_pointersOnMap > 0) _pointersOnMap--;
  }

  /// Wohin die Karte gerade zeigt (null: keine Folgeansicht).
  double? _shownBearing;
  double? _glideFrom;
  double? _glideTo;
  Ticker? _glide;

  /// Was der letzte Fix für die Kamera festgelegt hat — das Gleiten dreht
  /// nur noch.
  ({LatLng position, double zoom, double height, double? aheadPx, bool north})?
  _followFrame;

  /// Finger auf der Karte (zwei zum Zoomen); solange einer liegt, folgt
  /// die Kamera nicht.
  int _pointersOnMap = 0;

  void _onGlide(Duration elapsed) {
    final from = _glideFrom;
    final to = _glideTo;
    if (from == null ||
        to == null ||
        _pointersOnMap > 0 ||
        ref.read(navigationProvider) == null) {
      _glide?.stop();
      return;
    }
    final t = elapsed.inMicroseconds / kNavGlide.inMicroseconds;
    _followAt(glideBearing(from, to, t));
    if (t >= 1) _glide?.stop();
  }

  void _followAt(double bearing) {
    final f = _followFrame;
    if (f == null) return;
    _shownBearing = bearing;
    final center = f.north
        ? f.position
        : followCenter(
            f.position,
            bearing,
            f.zoom,
            f.height,
            aheadPx: f.aheadPx,
          );
    _controller.move(center, f.zoom, bearing: bearing);
  }

  /// Nach der Navigation: kein Gleiten mehr, die nächste fängt ohne Kurs an.
  void _endFollow() {
    _glide?.stop();
    _shownBearing = _glideFrom = _glideTo = null;
    _followFrame = null;
  }

  void _fitTo(List<Trail> trails) =>
      _fitPoints([for (final t in trails) ...t.points]);

  /// Einpassen — in die Fläche ÜBER einem offenen Routen-Blatt
  /// (`mapPanelInsetProvider`), sonst läge, was gezeigt werden soll,
  /// darunter (Feldbericht 0.73.0).
  ///
  /// Höchstens 55 % der Höhe gelten als verdeckt: Ist das Blatt ganz
  /// aufgezogen, passt die Karte lieber hinter den Rand ein als in einen
  /// Streifen, der die Runde auf Länderzoom zeigt.
  void _fitPoints(List<LatLng> pts) {
    final inset = ref.read(mapPanelInsetProvider);
    final cap = MediaQuery.sizeOf(context).height * 0.55;
    _controller.fit(
      pts,
      padding: 40,
      maxZoom: 15,
      bottomInset: inset < cap ? inset : cap,
    );
  }

  /// Holt eine unterbrochene Fahrt zurück und nennt die Lücke (#644).
  Future<void> _restoreRide() async {
    final gap = await ref.read(rideProvider.notifier).restore();
    if (gap == null || !mounted) return;
    final local = MaterialLocalizations.of(context);
    String clock(DateTime at) =>
        local.formatTimeOfDay(TimeOfDay.fromDateTime(at.toLocal()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text(
          context.l10n.rideGapNotice(clock(gap.from), clock(gap.to)),
        ),
      ),
    );
  }

  /// Fahrt aufzeichnen oder beenden (#28). Beim Beenden ist die Fahrt
  /// gespeichert, BEVOR das Blatt aufgeht — wer es wegwischt, behält.
  Future<void> _toggleRide() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final notifier = ref.read(rideProvider.notifier);
    if (!notifier.isRunning) {
      final result = await notifier.start();
      if (!mounted) return;
      final text = switch (result) {
        // iOS (#644): Wegwischen beendet die Aufzeichnung — gesagt wird es
        // bei jedem Start, nicht erst, wenn es passiert ist.
        RideStartResult.started => isIosApp ? l.rideStartedIos : l.rideStarted,
        RideStartResult.noPermission => l.rideNoPermission,
        RideStartResult.reducedAccuracy => l.rideReducedAccuracy,
        RideStartResult.noService => l.rideNoService,
        RideStartResult.failed => l.rideStartFailed,
      };
      messenger.showSnackBar(
        SnackBar(
          duration: Duration(seconds: isIosApp ? 8 : 4),
          content: Text(text),
        ),
      );
      return;
    }
    await _endRide();
  }

  /// Die Aufzeichnung beenden, dann das Zerlege-Blatt — vom Knopf auf der
  /// Karte und von „Fahrt beenden" in der Folgeansicht (#517).
  Future<void> _endRide() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final ride = await ref.read(rideProvider.notifier).stop();
    if (!mounted) return;
    if (ride == null) return;
    if (ride.points.length < 2) {
      // Nichts gemessen: nichts zu behalten, und ein leeres Blatt wäre
      // eine Frage ohne Gegenstand.
      await ref.read(ridesProvider.notifier).delete(ride.id);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(l.rideEndedEmpty)));
      return;
    }
    _fittedOnce = true;
    _fitPoints([for (final p in ride.points) LatLng(p.lat, p.lng)]);
    // Höhenmeter über dem Limit des Rads? EINE Zeile im Blatt (#516
    // Schritt 6, Konzept-Routing 12.5a).
    final climbOffer = offerClimbLimitAfter(ref, ride);
    final discard = await showRideSplitSheet(
      context,
      SplitRequest.fromRide(ride),
      offerDiscard: true,
      climbOffer: climbOffer,
    );
    if (!mounted || !discard) return;
    // Eine verworfene Fahrt fragt auch im Planer nichts mehr.
    if (climbOffer != null) takePendingClimbLimit(ref);
    await ref.read(ridesProvider.notifier).delete(ride.id);
  }

  /// „Trail beginnt" / „Trail endet" (#105): eine Marke in der laufenden
  /// Fahrt. Die Leiste sagt, was gesetzt wurde — mit Handschuh auf dem
  /// Trail sieht man den Rand am Knopf nicht immer. Nach dem Ende geht
  /// das Namensfeld auf (#486), mit einem Vorschlag, wenn die App die
  /// Strecke kennt.
  /// „Fahrt beenden" in der Folgeansicht (#517, Konzept-Routing 9.4): EIN
  /// Ende. Läuft eine Aufzeichnung mit, fragt ein Blatt, ob nur die
  /// Navigation enden soll; sonst endet sie ohne Frage.
  Future<void> _endFromNav() async {
    final nav = ref.read(navigationProvider.notifier);
    if (!ref.read(rideProvider.notifier).isRunning) {
      nav.stop();
      return;
    }
    final end = await showNavEndSheet(context);
    if (!mounted || end == null) return;
    nav.stop();
    if (end == NavEnd.all) await _endRide();
  }

  Future<void> _toggleMark() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final rides = ref.read(rideProvider.notifier);
    void say(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
    final mark = await rides.toggleMark();
    if (!mounted) return;
    if (mark == null) return say(l.rideMarkFailed);
    if (mark.kind == RideMarkKind.start) {
      // In der Folgeansicht sagt es der Knopf selbst („Trail endet", #517) —
      // die Leiste läge dort über „Fahrt beenden".
      if (ref.read(navigationProvider) == null) say(l.rideMarkStart);
      return;
    }
    final ride = ref.read(rideProvider);
    final suggestion = ride == null
        ? null
        : suggestMarkName(
            points: ride.points,
            marks: ride.marks,
            trails: ref.read(trailsProvider).value ?? const [],
          );
    messenger.clearSnackBars();
    final choice = await showMarkNameDialog(context, suggestion: suggestion);
    if (!mounted) return;
    switch (choice) {
      case MarkNameLater():
        say(l.rideMarkEnd);
      case MarkNameDiscarded():
        say(
          await rides.annotateMark(mark, discard: true)
              ? l.rideMarkDiscarded
              : l.rideMarkFailed,
        );
      case MarkNameSaved(:final name, :final next):
        if (!await rides.annotateMark(mark, name: name)) {
          if (mounted) say(l.rideMarkFailed);
          return;
        }
        if (!next) return say(l.rideMarkNamed(name));
        final started = await rides.toggleMark();
        if (!mounted) return;
        say(
          started?.kind == RideMarkKind.start
              ? l.rideMarkNamedNext(name)
              : l.rideMarkFailed,
        );
    }
  }

  /// Das große Blatt des ausgewählten Trails (#178: der zweite Schritt).
  void _openSelected() {
    final id = _selectedTrailId;
    if (id == null) return;
    final trail = ref.read(trailByIdProvider(id));
    if (trail == null) return;
    unawaited(showTrailSheet(context, trail));
  }

  /// „Zum Trailkopf" (#158 Schritt 4) und das Navi-Symbol (#176): der
  /// Planer mit dem Trailkopf als Ziel (#356 PR 7); der Trail kommt frisch
  /// aus der Liste, der Wunsch trägt nur die Kennung.
  void _openTrailHead(TrailHeadRequest request) {
    final trail = ref.read(trailByIdProvider(request.trailId));
    if (trail == null) return;
    // „Als Ziel" bei offenem Planer: das Ziel DIESER Planung, wie „Ziel
    // hier" (#516, Konzept-Routing 12.6) — keine Frage, Auswahl bleibt.
    if (ref.read(loopPlannerProvider).open) {
      unawaited(_routeTo(trail.start, trail: trail));
      return;
    }
    unawaited(_planRoute(trail.start, trailId: trail.id, style: request.mode));
  }

  /// Langer Druck (#177): eine Nadel am Punkt und ein kleines Menü —
  /// Start hier, Ziel hier (rechnet sofort; bis #516 „Route bis hier"),
  /// Zwischenpunkt hier (alle im Planer, #356 PR 7), oder die Navi-App.
  Future<void> _onLongPress(MapTap tap) async {
    if (_takeLoopStart(tap)) return;
    final box = context.findRenderObject() as RenderBox?;
    final at = box?.localToGlobal(tap.screenPoint) ?? tap.screenPoint;
    setState(() {
      _pressedPoint = tap.point;
      _selectedTrailId = null;
    });
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final l = context.l10n;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        at & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          key: const ValueKey('map-menu-from'),
          value: 'from',
          child: ListTile(
            leading: const Icon(Icons.trip_origin),
            title: Text(l.mapMenuStartHere),
          ),
        ),
        PopupMenuItem(
          key: const ValueKey('map-menu-to'),
          value: 'to',
          child: ListTile(
            leading: const Icon(Icons.place_outlined),
            title: Text(l.mapMenuRouteTo),
          ),
        ),
        PopupMenuItem(
          key: const ValueKey('map-menu-via'),
          value: 'via',
          child: ListTile(
            leading: const Icon(Icons.add_location_alt_outlined),
            title: Text(l.mapMenuViaHere),
          ),
        ),
        PopupMenuItem(
          key: const ValueKey('map-menu-external'),
          value: 'external',
          child: ListTile(
            leading: const Icon(Icons.directions_outlined),
            title: Text(l.mapMenuExternalNav),
          ),
        ),
        // Fünfter Eintrag (#543, Konzept Startpunkte 4): ohne Namen.
        PopupMenuItem(
          key: const ValueKey('map-menu-remember'),
          value: 'remember',
          child: ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: Text(l.startPointRemember),
          ),
        ),
      ],
    );
    if (!mounted) return;
    setState(() => _pressedPoint = null);
    switch (choice) {
      case 'from':
        await _openLoopPlanner(start: tap.point);
      case 'to':
        await _routeTo(tap.point);
      case 'via':
        await _openLoopPlanner();
        if (!mounted || !ref.read(loopPlannerProvider).open) return;
        ref.read(loopPlannerProvider.notifier).takeWaypoint(tap.point);
      case 'external':
        await navigateToPoint(context, tap.point);
      case 'remember':
        await rememberStartPoint(context, ref, tap.point);
    }
  }

  /// „Fahrt zerlegen" aus „Meine Fahrten" oder dem GPX-Import (#29):
  /// die Spur einpassen, das Blatt öffnen.
  void _openSplit(SplitRequest request) {
    _fittedOnce = true;
    _fitPoints([for (final p in request.track.points) LatLng(p.lat, p.lon)]);
    unawaited(showRideSplitSheet(context, request));
  }

  @override
  Widget build(BuildContext context) {
    final trailsAsync = ref.watch(trailsProvider);
    final trails = trailsAsync.valueOrNull ?? const <Trail>[];
    final seenNotes = ref.watch(seenNotesProvider);
    final snoozed = ref.watch(stillValidSnoozesProvider);
    // Derselbe Filter wie in der Liste (#66, seit 0.33.0). Er wirkt NUR
    // auf das, was gezeichnet und getroffen wird — „Entlang meiner
    // Trails", Einpassen und Fokus rechnen weiter mit allen.
    final trailFilter = ref.watch(trailListFilterProvider);
    final shownTrails = trailFilter.isActive
        ? [
            for (final t in trails)
              if (passesTrailFilter(
                t,
                trailFilter,
                seenNotes: seenNotes,
                snoozed: snoozed,
              ))
                t,
          ]
        : trails;
    _coachTrail =
        shownTrails.where(hasTrailBadge).firstOrNull ?? shownTrails.firstOrNull;
    final groups = ref.watch(poiGroupsProvider);
    final hidden = ref.watch(poiHiddenKindsProvider);
    final poiState = ref.watch(poiControllerProvider);
    final poiUnavailable = groups.isNotEmpty && poiState.unavailable;
    final startPointsOn = ref.watch(startPointLayerEnabledProvider);
    final startPoints = startPointsOn
        ? ref.watch(startPointsProvider)
        : const <StartPoint>[];
    final myId = ref.watch(currentUserIdProvider);
    final officialOn = ref.watch(officialTrailsEnabledProvider);
    final position = ref.watch(positionStreamProvider).valueOrNull;
    final official = ref.watch(officialTrailsControllerProvider);
    final ride = ref.watch(rideProvider);
    final focusRide = ref.watch(mapFocusRideProvider);
    final splitPreview = ref.watch(rideSplitPreviewProvider);
    // „Beide ansehen" (#107 Schritt 3): zwei Trails, die vielleicht einer
    // sind — beide leuchten, oben steht, welche es sind.
    final comparePair = ref.watch(mapComparePairProvider);
    Trail? compareFind(String id) =>
        trails.where((t) => t.id == id).firstOrNull ??
        trails.where((t) => t.answersTo(id)).firstOrNull;
    final compare = comparePair == null
        ? null
        : (
            duplicate: compareFind(comparePair.duplicate),
            target: compareFind(comparePair.target),
          );
    final loop = ref.watch(loopPlannerProvider);
    final loopPicking = loop.open && loop.picking;
    final loopPlan = loop.open ? loop.plan : null;
    final loopLine =
        loopPlan != null &&
            loopPlan.outcome == LoopOutcome.ok &&
            loopPlan.points.length >= 2
        ? loopPlan.points
        : null;
    // Die Fahnen stehen immer (#516, Konzept-Routing 12.6): die Startfahne
    // auch am Standort, solange nichts getippt und nichts gerechnet ist.
    final loopStartPin = !loop.open
        ? null
        : loop.start ??
              loopLine?.first ??
              (position == null
                  ? null
                  : LatLng(position.latitude, position.longitude));
    final loopEndPin = !loop.open
        ? null
        : loopLine != null
        ? (loop.planEnd == LoopEndMode.loop ? null : loopLine.last)
        : (loop.prefs.endMode == LoopEndMode.target ? loop.target : null);
    // Zwischenpunkte (#234), solange ihr Ergebnis auf der Karte liegt.
    final viaEdit = ref.watch(routeViaProvider);
    final vias = switch (viaEdit) {
      ViaEdit(owner: ViaOwner.loop, :final vias) when loopPlan != null => vias,
      _ => null,
    };
    final panelInset = ref.watch(mapPanelInsetProvider);
    // Die im Höhenprofil des Ergebnisses gewählte Stelle (#332) — nur
    // solange ein Ergebnis auf der Karte liegt; das Blatt räumt sie erst
    // beim Abbau weg, und das kann nach dem Schließen des Planers sein.
    final profileCursor = loopPlan != null
        ? ref.watch(routeProfileCursorProvider)
        : null;
    // Der ausgewählte Trail (#178) — weg, wenn er nicht mehr gezeigt wird
    // (Filter, gelöscht).
    final selected = _selectedTrailId == null
        ? null
        : trails.where((t) => t.id == _selectedTrailId).firstOrNull;
    final canRecord = ref.watch(rideRecordingAvailableProvider);
    // Die Folgeansicht der Navigation (#232): Solange sie läuft, gehört
    // die Karte der Route — keine Taps, keine Leisten, keine Knöpfe.
    final nav = ref.watch(navigationProvider);
    // Ins Bild-im-Bild meldet Android erst den Modus, dann die neue Größe;
    // die Kamera rechnete sonst bis zum nächsten Fix mit der alten Höhe,
    // und im Stand kommt keiner (#415).
    if (nav != null &&
        _followHeight != null &&
        MediaQuery.sizeOf(context).height != _followHeight) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _follow();
      });
    }

    // Einmal auf das Netz zoomen, sobald es da ist; danach nie wieder
    // von selbst — wer die Karte verschoben hat, will nicht zurückgeholt
    // werden.
    // Die Uhr (Konzept-Garmin 3): „auf der Uhr" erst mit ihrem
    // „gespeichert"; die Navigation hier läuft in jedem Fall weiter.
    ref.listen(watchSyncProvider, (previous, next) {
      // Ein anderer Fehler in derselben Phase ist ein neuer Stand (#449:
      // erst die Uhr-App veraltet, dann die App).
      if (previous?.phase == next.phase && previous?.error == next.error) {
        return;
      }
      final l = context.l10n;
      final (key, text) = switch (next.phase) {
        WatchSyncPhase.stored => ('map-watch-stored', l.mapWatchStored),
        WatchSyncPhase.prompted => ('map-watch-prompted', l.mapWatchPrompted),
        WatchSyncPhase.unconfirmed => (
          'map-watch-unconfirmed',
          l.mapWatchUnconfirmed,
        ),
        WatchSyncPhase.failed when next.error == 'APP_IS_NOT_INSTALLED' => (
          'map-watch-missing',
          l.mapWatchMissing,
        ),
        WatchSyncPhase.failed when next.error == kWatchTooBig => (
          'map-watch-too-big',
          l.mapWatchTooBig,
        ),
        WatchSyncPhase.failed => ('map-watch-failed', l.mapWatchFailed),
        _ => (null, null),
      };
      if (key == null || text == null) return;
      // Der neue Stand ersetzt den alten, statt sich hinten anzustellen.
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(key: ValueKey(key), content: Text(text)));
    });
    ref.listen(trailsProvider, (_, next) {
      final list = next.valueOrNull;
      // Während einer Fahrt fragt der Dienst zu unbestätigten Meldungen
      // (#116); seine Liste folgt dem, was die App gerade sieht.
      if (list != null) {
        unawaited(ref.read(rideProvider.notifier).syncConfirmTargets());
      }
      // Ein wartender Fokus-Wunsch geht vor dem Einpassen auf das Netz.
      final pending = _pendingFocus;
      if (pending != null && list != null && _focusOn(pending)) {
        _pendingFocus = null;
      }
      if (!_fittedOnce && list != null && list.isNotEmpty) {
        _fittedOnce = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fitTo(list);
        });
      }
    });
    ref.listen(mapFocusTrailProvider, (_, id) {
      if (id == null) return;
      _takeFocusWish();
    });
    // „Beide ansehen" (#107): auf beide einpassen, nach dem Bild — der
    // Wunsch kommt aus einem Blatt, das gerade schließt.
    ref.listen(mapComparePairProvider, (_, pair) {
      if (pair == null) return;
      final list = ref.read(trailsProvider).valueOrNull ?? const <Trail>[];
      final both = [
        for (final id in [pair.duplicate, pair.target])
          ?list.where((t) => t.answersTo(id)).firstOrNull,
      ];
      if (both.isEmpty) return;
      _fittedOnce = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitTo(both);
      });
    });
    // „Zum Trailkopf" (#158 Schritt 4): Das Trail-Blatt stellt den Wunsch,
    // die Karte rechnet und zeigt — die Vorschau gehört hierher. Nach dem
    // Bild, nicht im Listener: Der Wunsch kommt aus einem Blatt, das
    // gerade schließt, und der Reiter wechselt im selben Zug.
    ref.listen(trailHeadRequestProvider, (_, request) {
      if (request == null) return;
      ref.read(trailHeadRequestProvider.notifier).state = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openTrailHead(request);
      });
    });
    // Der Trailkopf als Start oder Ziel des Planers (#331): wie oben nach
    // dem Bild — das Blatt schließt und der Reiter wechselt im selben Zug.
    ref.listen(loopTrailHeadRequestProvider, (_, request) {
      if (request == null) return;
      ref.read(loopTrailHeadRequestProvider.notifier).state = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_planFromTrailHead(request));
      });
    });
    // Ein Routen-Blatt bittet ums Einpassen — wenn es soweit ist, also
    // nach dem Einklappen (`map_panel.dart`); eingepasst wird darüber.
    ref.listen(mapFitRequestProvider, (_, points) {
      if (points == null) return;
      ref.read(mapFitRequestProvider.notifier).state = null;
      if (points.isEmpty) return;
      _fittedOnce = true;
      _fitPoints(points);
    });
    ref.listen(mapFocusRideProvider, (_, r) {
      if (r == null) return;
      _fittedOnce = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _fitPoints([for (final p in r.points) LatLng(p.lat, p.lng)]);
        }
      });
    });
    ref.listen(mapSplitRequestProvider, (_, request) {
      if (request == null) return;
      ref.read(mapSplitRequestProvider.notifier).state = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openSplit(request);
      });
    });
    // „Auf der Karte zeigen" aus „Meine Bereiche" (Konzept-Schritt 3).
    // Ein Zwischenpunkt, durch den kein Weg geht, springt zurück (#234).
    ref.listen(routeViaProvider, (prev, next) {
      if (prev == null || next == null || next.rejections <= prev.rejections) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            key: const ValueKey('via-rejected'),
            content: Text(context.l10n.mapViaRejected),
          ),
        );
    });
    // „Navigieren" aus einem Ergebnis-Blatt oder aus „Meine Fahrten".
    ref.listen(navRequestProvider, (_, request) {
      if (request == null) return;
      ref.read(navRequestProvider.notifier).state = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_startNavigation(request));
      });
    });
    // Weit neben der Route endete die Navigation von selbst (#464): Die
    // Leiste sagt es, „Weiter navigieren" holt „zuletzt navigiert".
    ref.listen(navLeftProvider, (_, offM) {
      if (offM == null) return;
      ref.read(navLeftProvider.notifier).state = null;
      final l = context.l10n;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            key: const ValueKey('nav-left'),
            persist: false,
            // Auf dem Rad schaut man nicht gleich hin (Gerätetest 2026-11-07:
            // nach 10 s war sie weg, bevor der Finger kam).
            duration: const Duration(seconds: 30),
            content: Text(
              ref.read(rideProvider.notifier).isRunning
                  ? l.navLeftRouteRecording(formatMeters(offM))
                  : l.navLeftRoute(formatMeters(offM)),
            ),
            action: SnackBarAction(
              key: const ValueKey('nav-left-resume'),
              label: l.navLeftResume,
              onPressed: () {
                final last = ref.read(lastNavProvider);
                if (last != null) {
                  ref.read(navRequestProvider.notifier).state = last;
                }
              },
            ),
          ),
        );
    });
    // Jeder Fix rückt den Stand weiter und die Kamera nach.
    ref.listen(positionStreamProvider, (_, next) {
      final p = next.valueOrNull;
      if (p == null || !ref.read(navigationProvider.notifier).isRunning) return;
      ref
          .read(navigationProvider.notifier)
          .onFix(
            LatLng(p.latitude, p.longitude),
            headingDeg: p.heading,
            speedMps: p.speed,
            at: p.timestamp,
          );
      _follow();
    });
    // „Norden" sofort, nicht erst beim nächsten Fix; nach dem Ende wieder
    // genordet — außerhalb der Folgeansicht dreht die Karte nie.
    ref.listen(navigationProvider, (prev, next) {
      // Ins Fenster nur, solange navigiert wird (9.6).
      if ((prev == null) != (next == null)) {
        unawaited(ref.read(pictureInPictureProvider).allow(next != null));
      }
      if (prev != null && next == null) {
        _endFollow();
        _controller.move(_controller.center, _controller.zoom);
        // Kam sie aus einem Ergebnis des Planers, steht es wieder da —
        // eingeklappt, ein Schritt bis zur normalen Karte (10.5).
        final back = _navReturn;
        _navReturn = null;
        if (back != null && !ref.read(loopPlannerProvider).open) {
          _quickReturnTrailId = null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) unawaited(_restoreLoop(back, quick: true));
          });
        }
      } else if (prev != null && next != null && prev.north != next.north) {
        _follow();
      }
    });
    ref.listen(mapFocusAreaProvider, (_, area) {
      if (area == null) return;
      _fittedOnce = true;
      final b = area.bounds;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _fitPoints([LatLng(b.south, b.west), LatLng(b.north, b.east)]);
        }
      });
      ref.read(mapFocusAreaProvider.notifier).state = null;
    });

    // Was der Ausschnitt braucht — und was davon fehlt, wird nachgeladen.
    final camera = _camera;
    final trailZoom = camera?.zoom ?? _initialZoom;
    final clusterTrails =
        trailZoom < kTrailDetailZoom &&
        !loop.open &&
        nav == null &&
        selected == null;
    final detailTrails = clusterTrails
        ? shownTrails.where((trail) => trail.pending)
        : shownTrails;
    final hotspots = clusterTrails
        ? _trailHotspots.markers(shownTrails, trailZoom)
        : const <MapViewMarker>[];
    final coachHotspot = camera == null
        ? null
        : hotspots
              .where((marker) => camera.bounds.contains(marker.point))
              .firstOrNull;
    final cells = poiCellsFor(camera, groups);
    final officialView = officialViewFor(camera, official, enabled: officialOn);
    _scheduleLoads(cells: cells, groups: groups, officialView: officialView);

    // Offline-Karten: Solange die Werkzeugleiste offen ist, liegt die
    // Abdunkelung unter allem — gespeicherte Kacheln sind die Löcher.
    // Beobachtet werden die Bereiche nur dann; sonst kostet jeder
    // Kamera-Stillstand eine Rechnung, die niemand sieht.
    final overlayOn = ref.watch(offlineOverlayProvider);
    final overlayAreas = overlayOn
        ? visibleAreas(
            ref.watch(storedAreasProvider).valueOrNull ?? const <StoredArea>[],
          )
        : null;
    // Um den Bestand ein durchgehender Rand in der Textfarbe des Modus
    // (Design Turn 2: dunkel hell, hell #131A16).
    final coverage = overlayAreas != null && camera != null
        ? offlineCoverage(
            overlayAreas,
            camera.bounds,
            outlineColor: AppPalette.of(context).text,
          )
        : null;
    final mask = coverage?.mask;
    // Offene Änderungen über der Abdunkelung — Schraffur in der
    // Gegenhelligkeit ihres Grunds und ein gestrichelter Rand: „kommt
    // dazu" hell auf dunkel, „fällt weg" dunkel auf hell und gespiegelt;
    // nur mit Werkzeugleiste.
    final toolsOpen = overlayOn;
    final draft = overlayOn ? ref.watch(areaDraftProvider) : null;
    final drawTool = draft?.tool;
    final pending = draft != null && camera != null
        ? draftLayers(draft, camera)
        : null;

    // Die Höhenlinien (#271): nur, solange der Schalter an ist — der
    // Provider liest vorher nichts. Im Bild-im-Bild-Fenster keine (zu
    // klein, Konzept-Routing 9.6).
    final contourState = ref.watch(contourStateProvider).valueOrNull;
    final contours = contourState?.contours;
    final showContours =
        contours != null &&
        contours.lines.isNotEmpty &&
        !ref.watch(pipModeProvider);
    final buddies = ref.watch(pipModeProvider)
        ? const <BuddyMapEntry>[]
        : ref.watch(buddyMapEntriesProvider);
    final layers = MapViewLayers(
      contours: showContours
          ? MapViewContours(
              key: contours.key,
              lines: contours.lines,
              labels: ref.watch(contourLabelsProvider),
            )
          : null,
      polygons: [
        ?mask,
        ...?pending?.polygons,
        // Homies (#519): das Quadrat der Zelle — grob, ehrlich grob.
        ...buddyCellPolygons(buddies),
      ],
      circles: [
        if (position != null && position.accuracy > 0)
          MapViewCircle(
            center: LatLng(position.latitude, position.longitude),
            radiusM: position.accuracy,
            fillColor: AppColors.mapLines.ride.withValues(alpha: 0.12),
            borderColor: AppColors.mapLines.ride.withValues(alpha: 0.35),
            borderWidth: 1,
          ),
      ],
      polylines: [
        // Ganz unten der Rand des Bestands und die Schraffur offener
        // Änderungen (ohne Kennung, ein Tipp geht hindurch); dann die
        // offiziellen Trails, darüber die Fahrt, oben das Netz — ein Tipp
        // trifft zuerst das Netz.
        ...?coverage?.outline,
        ...?pending?.lines,
        if (officialOn && camera != null && camera.zoom >= kOfficialMinZoom)
          ...officialPolylines(official),
        // Während das Zerlege-Blatt offen ist, zeichnet es die Fahrt
        // selbst — in Abschnitten, mit den Griffen.
        if (splitPreview.isNotEmpty)
          ...splitPreview
        else if (focusRide != null)
          _ridePolyline(focusRide.points),
        // Die geplante Runde (#158 Schritt 5), solange ihr Blatt offen ist.
        // Im Planer: die gewählten Trails leuchten — liegt eine Runde auf
        // der Karte, zeigt sie, was dabei ist.
        if (loop.open && loopPlan == null) ...loopSelectionLines(trails, loop),
        if (loopPlan != null)
          ...loopPreviewLines(loopPlan, zoom: camera?.zoom ?? 16),
        if (_importedRoute case final route?)
          ...routeBandLines(
            route.points,
            zoom: camera?.zoom ?? 16,
            opacity: kRoutePreviewOpacity,
          ),
        // Der ausgewählte Trail leuchtet (#178) — unter dem Netz, die
        // Linie selbst behält ihre Farbe. Deckendes Lime mit dunkler
        // Kontur (#195): Jeder Trail trägt schon einen weißen Saum, und
        // Lime allein hebt sich vom hellen Kartengrund kaum ab.
        // Der Vergleich (#107): der behaltene in Marke, der andere in der
        // Farbe der Kandidaten — beide unter dem Netz, die Linien selbst
        // behalten ihre Farbe.
        for (final (t, glow) in [
          (compare?.target, AppColors.brand),
          (compare?.duplicate, AppColors.mapLines.candidate),
        ])
          if (t != null && t.points.length >= 2)
            MapViewPolyline(
              points: _smoothed(t),
              color: glow,
              width: kSelectionGlowWidth,
              borderColor: AppColors.onBrand.withValues(alpha: 0.7),
              borderWidth: kSelectionGlowBorder,
            ),
        if (selected != null && selected.points.length >= 2)
          MapViewPolyline(
            points: _smoothed(selected),
            color: AppColors.brand,
            width: kSelectionGlowWidth,
            borderColor: AppColors.onBrand.withValues(alpha: 0.7),
            borderWidth: kSelectionGlowBorder,
          ),
        if (ride != null && ride.points.length >= 2)
          _ridePolyline(ride.points, navigating: nav != null),
        // Die Route der Navigation unter dem Netz: Trails auf ihr behalten
        // ihre Farbe (Konzept-Routing 9.2).
        if (nav != null) ...navRouteLines(nav, zoom: camera?.zoom ?? 16),
        for (final t in detailTrails)
          MapViewPolyline(
            // Geglättet für das Bild (`line_smoothing.dart`) — gerechnet
            // wird überall sonst mit den Originalpunkten.
            points: _smoothed(t),
            // Der Name fließt entlang der Linie (ab Zoom 14).
            label: t.pending ? null : t.displayName(context.l10n),
            // Farbe = Schwierigkeit, Linienart = Zustand, Saum ab S4
            // gestrichelt (`trailLineStyleOf`, Rework E9) — schwarz allein
            // unterschiede S3 nicht von S5. Wartend (#30) gestrichelt und
            // blass.
            color: _colorOf(
              t,
            ).withValues(alpha: _colorOf(t).a * trailLineStyleOf(t).opacity),
            width: 4,
            dash: trailLineStyleOf(t).dash,
            borderColor: _borderOf(t, seenNotes).$1,
            borderWidth: _borderOf(t, seenNotes).$2,
            borderDash: trailLineStyleOf(t).haloDash,
            hitValue: t,
            // Im Planer ändert ein Treffer die Auswahl: nur auf der Linie
            // selbst (#375).
            hitSlop: loop.open ? kLoopTapSlopPx : kMapTapSlopPx,
          ),
      ],
      markers: [
        if (camera != null && cells != null)
          ...poiMarkers(poiState, camera, cells, groups, hidden),
        // Gemerkte Startpunkte (#543) über den Orten, unter den Zeichen
        // des Netzes — eigene verdecken fremde am selben Platz.
        if (startPointsOn)
          ...startPointMarkers(
            shownStartPoints(startPoints, myId),
            camera,
            myId,
          ),
        // Anfang, Richtung und Ende (#96) und das Schild am Trailanfang
        // (Design 4c) — über den Orten, weil sie zum Netz gehören; das
        // Schild zuoberst, es ist das Antippbare.
        for (final hotspot in hotspots)
          if (identical(hotspot, coachHotspot))
            MapViewMarker(
              key: hotspot.key,
              point: hotspot.point,
              width: hotspot.width,
              height: hotspot.height,
              hitValue: hotspot.hitValue,
              child: CoachAnchor(id: MapCoach.hotspots, child: hotspot.child),
            )
          else
            hotspot,
        ...trailEndMarkers(detailTrails, camera, coachTrailId: _coachTrail?.id),
        ...trailBadgeMarkers(
          detailTrails,
          camera,
          coachTrailId: _coachTrail?.id,
        ),
        // Start und Ziel des Planers (#331): getippt, sonst — sobald ein
        // Ergebnis liegt — wo es wirklich beginnt und endet.
        if (loopStartPin != null)
          MapViewMarker(
            key: const ValueKey('loop-start-pin'),
            point: loopStartPin,
            width: 32,
            height: 32,
            alignment: Alignment.topCenter,
            hitValue: LoopFlagHit.start,
            child: const LoopStartFlag(),
          ),
        if (loopEndPin != null)
          MapViewMarker(
            key: const ValueKey('loop-end-pin'),
            point: loopEndPin,
            width: 32,
            height: 32,
            alignment: Alignment.topCenter,
            hitValue: LoopFlagHit.target,
            child: const LoopStartFlag(finish: true),
          ),
        // Vorab gesetzte Zwischenpunkte (#331 Schritt 4), nummeriert in der
        // Folge des Setzens; ein Tipp nimmt einen weg.
        if (loop.open)
          for (var k = 0; k < loop.waypoints.length; k++)
            MapViewMarker(
              key: ValueKey('loop-waypoint-$k'),
              point: loop.waypoints[k],
              width: LoopWaypointPin.size,
              height: LoopWaypointPin.size,
              hitValue: LoopWaypointHit(k),
              child: LoopWaypointPin(number: k + 1),
            ),
        // Die Zwischenpunkte der Route (#234) — angefasst über die Griffe.
        if (vias != null) ...viaMarkers(vias),
        // Die im Höhenprofil gewählte Stelle (#332).
        if (profileCursor != null)
          MapViewMarker(
            key: const ValueKey('route-profile-cursor'),
            point: profileCursor.point,
            width: RouteCursorSymbol.size,
            height: RouteCursorSymbol.size,
            child: const RouteCursorSymbol(),
          ),
        // Das Ziel eines Ortsnamens aus der Suche (#596), kurz.
        if (_searchPin != null)
          MapViewMarker(
            key: const ValueKey('map-search-pin'),
            point: _searchPin!,
            width: 36,
            height: 36,
            alignment: Alignment.topCenter,
            child: const Icon(
              Icons.location_on,
              size: 36,
              color: AppColors.brand,
            ),
          ),
        // Die Nadel des langen Drucks (#177), solange sein Menü offen ist.
        if (_pressedPoint != null)
          MapViewMarker(
            key: const ValueKey('map-press-pin'),
            point: _pressedPoint!,
            width: 36,
            height: 36,
            alignment: Alignment.topCenter,
            child: const Icon(
              Icons.location_on,
              size: 36,
              color: AppColors.brand,
            ),
          ),
        // Buddys (#519) unter der eigenen Position.
        ...buddyMarkers(
          buddies,
          ref.watch(nearbyBuddyNameProvider),
          avatars: ref.watch(nearbyBuddyAvatarsProvider),
        ),
        if (position != null)
          MapViewMarker(
            key: const ValueKey('my-position'),
            point: LatLng(position.latitude, position.longitude),
            // Während einer Fahrt pulst ein Ring um den Punkt (1r); die
            // Fläche wächst mit, damit er nicht beschnitten wird.
            width: ride != null ? kRidePulseExtent : 22,
            height: ride != null ? kRidePulseExtent : 22,
            child: _PositionDot(pulsing: ride != null),
          ),
      ],
    );

    return PopScope(
      // Offen gilt: Zurück schließt die Werkzeugleiste (mit Rückfrage),
      // statt die App zu verlassen; wartet der Planer auf einen Tipp,
      // bricht Zurück das Tippen ab.
      canPop: !toolsOpen && !loop.open && selected == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (loop.open) {
          // Stufenweise (Konzept-Routing 10.5): Tippen abbrechen oder
          // Zeichnen ablegen, dann das Ergebnis zu, dann der Planer. Das
          // Blatt nimmt Zurück NICHT selbst: `canPop: false` geht vor
          // seinem lokalen Verlauf — bis 0.127.4 schloss Zurück deshalb
          // mit offenem Ergebnis gleich den ganzen Planer (#356).
          final notifier = ref.read(loopPlannerProvider.notifier);
          if (loop.picking) {
            notifier.cancelStartPick();
          } else if (loop.drawTool != null) {
            notifier.disarmDraw();
          } else if (_loopPanelOpen) {
            closeMapPanel();
          } else {
            _closeLoopPlanner();
          }
          return;
        }
        if (selected != null) {
          setState(() => _selectedTrailId = null);
          return;
        }
        unawaited(_closeTools());
      },
      child: Scaffold(
        key: _scaffoldKey,
        // Die Tastatur ÜBERLAGERT die Karte, sie schiebt sie nicht — wie in
        // der Hülle (`router.dart`) und in PilzBuddy (#397). Dieser Body
        // hat kein einziges Textfeld; die Felder stecken in Dialogen und
        // Blättern ÜBER der Karte („Mein Beitrag", Zerlege-Blatt). Ab Werk
        // schrumpfte der Scaffold trotzdem um die Tastatur, und zwar Bild
        // für Bild ihrer Animation: Die native Fläche von MapLibre wurde
        // dabei bei jedem Bild neu bemessen — unnötige Arbeit, gefunden beim
        // Feldbericht 2026-10-02 (Hänger beim Eintragen der Details). Der
        // größere Teil lag beim Speichern (CLAUDE.md, „Speichern ohne
        // Neuladen des Netzes"); die Wirkung dieser Zeile hält
        // `keyboard_inset_flow_test` fest.
        resizeToAvoidBottomInset: false,
        body: Stack(
          children: [
            Listener(
              // Zählt nur mit, fängt nichts ab (#676, [_follow]).
              onPointerDown: (_) => _pointersOnMap++,
              onPointerUp: (_) => _fingerOff(),
              onPointerCancel: (_) => _fingerOff(),
              child: MapView(
                config: MapViewConfig(
                  initialCenter: _dachCenter,
                  initialZoom: _initialZoom,
                  // OSM liefert Kacheln nur bis Zoom 19; unten reicht 3.
                  minZoom: 3,
                  maxZoom: 19,
                  backgroundColor: AppColors.mapBackground,
                  // Die Quellen der offiziellen Trails, solange die Ebene an
                  // ist und eine ihrer Regionen geladen.
                  bottomLeftInset: toolsOpen || loop.open ? kRailWidth + 8 : 0,
                  attributions: [
                    if (officialOn)
                      for (final src in official.loadedSources)
                        '${src.attribution} (${src.license})',
                  ],
                  // In der Folgeansicht tun Taps nichts: Die Trefferprüfung
                  // rechnet ohne Drehung (Konzept-Routing 9.2).
                  onHit: nav == null ? _onHit : null,
                  onTap: nav == null ? _onMapTap : null,
                  onLongPress: nav == null ? _onLongPress : null,
                  onCameraIdle: _onCameraIdle,
                ),
                controller: _controller,
                layers: layers,
              ),
            ),
            // Nicht positioniert, wie die Leisten unten: Seine SafeAreas
            // spannen den Stack auf, auch wo die Karte das nicht tut.
            if (nav != null)
              NavOverlay(
                session: nav,
                compact: ref.watch(pipModeProvider),
                onStop: _endFromNav,
                onMark: ride != null && canRecord ? _toggleMark : null,
                markOpen: ride != null && markedTrailOpen(ride.marks),
              ),
            if (nav == null) ...[
              // Solange ein Werkzeug auf seinen Strich wartet, liegt die
              // Zeichenfläche über der Karte und hält sie fest.
              if (drawTool != null && camera != null)
                Positioned.fill(
                  child: AreaDrawOverlay(
                    camera: camera,
                    tool: drawTool,
                    onStroke: _onStroke,
                  ),
                ),
              // Der Planer zeichnet ein Gebiet: Trails darin dazu oder weg.
              if (loop.open && loop.drawTool != null && camera != null)
                Positioned.fill(
                  child: AreaDrawOverlay(
                    key: const ValueKey('loop-draw'),
                    camera: camera,
                    tool: loop.drawTool!,
                    hint: loop.drawTool == AreaDrawTool.add
                        ? context.l10n.mapLoopDrawAdd
                        : context.l10n.mapLoopDrawRemove,
                    onRing: (ring) {
                      final n = ref
                          .read(loopPlannerProvider.notifier)
                          .applyRing(ring);
                      ScaffoldMessenger.of(context)
                        ..clearSnackBars()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(
                              n == 0
                                  ? context.l10n.mapLoopDrawNone
                                  : loop.drawTool == AreaDrawTool.add
                                  ? context.l10n.mapLoopDrawAdded(n)
                                  : context.l10n.mapLoopDrawRemoved(n),
                            ),
                          ),
                        );
                    },
                  ),
                ),
              // Die Griffe der Zwischenpunkte (#234): nur sie fangen
              // Berührungen, der Rest geht zur Karte durch.
              if (vias != null &&
                  camera != null &&
                  drawTool == null &&
                  loop.drawTool == null)
                Positioned.fill(
                  child: ViaHandles(
                    key: const ValueKey('via-handles'),
                    camera: camera,
                    vias: vias,
                    onMove: (r, p) =>
                        ref.read(routeViaProvider.notifier).move(r, p),
                    onRemove: _removeVia,
                  ),
                ),
              if (trailsAsync.isLoading && trails.isEmpty)
                const CenteredTrailLoader(),
              // Solange ein Werkzeug scharf ist, gehört der Platz oben der
              // Zeile, was der nächste Strich tut.
              if (trailsAsync.hasValue && trails.isEmpty && drawTool == null)
                const _EmptyHint(),
              // Die Banner oben untereinander, nicht übereinander: Update,
              // Ausgangskorb und — solange einer gilt — der Trail-Filter.
              // Rechts halten sie IMMER Platz für die Glühbirne frei (#180),
              // auch ohne Banner — sonst spränge nichts, aber ein Banner
              // läge unter ihr.
              SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(right: kBannerRightInset),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const UpdateBanner(),
                        const _OutboxBanner(),
                        const _CachedNotice(),
                        // Der Kopf des Planers (#516): Start, Ziel, Budget, X —
                        // wie es geht, sagt die Auswahlzeile unten. Solange ein
                        // Ergebnis offen ist, nur eine Zeile (`compact`).
                        if (loop.open && !loop.entry)
                          LoopEditHeader(
                            compact: panelInset > 0,
                            onAdjust: () =>
                                unawaited(showLoopParamsSheet(context)),
                            onClose: _closeLoopPlanner,
                          ),
                        // Der Planer wartet auf seinen Start (#158 Schritt 5).
                        if (loopPicking)
                          Card(
                            key: const ValueKey('loop-pick-banner'),
                            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.touch_app_outlined),
                              title: Text(
                                loop.pickingTarget
                                    ? context.l10n.mapLoopPickTarget
                                    : loop.pickingWaypoint
                                    ? context.l10n.mapLoopPickWaypoint
                                    : context.l10n.mapLoopPickStart,
                              ),
                              trailing: TextButton(
                                key: const ValueKey('loop-pick-cancel'),
                                onPressed: () => ref
                                    .read(loopPlannerProvider.notifier)
                                    .cancelStartPick(),
                                child: Text(context.l10n.commonCancel),
                              ),
                            ),
                          ),
                        if (compare != null &&
                            (compare.duplicate != null ||
                                compare.target != null))
                          Card(
                            key: const ValueKey('merge-compare-banner'),
                            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: ListTile(
                              dense: true,
                              leading: const Icon(Icons.merge_type),
                              title: Text(
                                context.l10n.mapCompareTitle(
                                  compare.duplicate?.displayName(
                                        context.l10n,
                                      ) ??
                                      '–',
                                  compare.target?.displayName(context.l10n) ??
                                      '–',
                                ),
                              ),
                              subtitle: Text(context.l10n.mapCompareSubtitle),
                              trailing: IconButton(
                                key: const ValueKey('merge-compare-close'),
                                tooltip: context.l10n.mapCompareClose,
                                icon: const Icon(Icons.close),
                                onPressed: () =>
                                    ref
                                            .read(
                                              mapComparePairProvider.notifier,
                                            )
                                            .state =
                                        null,
                              ),
                            ),
                          ),
                        if (trailFilter.isActive)
                          _TrailFilterBanner(
                            filter: trailFilter,
                            shown: shownTrails.length,
                            total: trails.length,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // Die Glühbirne (#180, Betreiber 2026-10-02): oben rechts, abgesetzt
              // von den Knöpfen unten — melden kann man immer, also steht sie
              // immer da, neben den Bannern.
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 8, 12, 0),
                    child: CoachAnchor(
                      id: MapCoach.feedback,
                      child: MapRoundButton(
                        key: const ValueKey('feedback-button'),
                        tooltip: context.l10n.mapFeedbackTooltip,
                        icon: Icons.lightbulb_outline,
                        onPressed: () => showFeedbackFlow(context, ref),
                      ),
                    ),
                  ),
                ),
              ),
              // Das Suchfeld (#576) liegt über Bannern und Glühbirne — solange
              // es offen ist, ist es das, was oben zählt.
              if (_searchOpen)
                SafeArea(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: MapSearchPanel(
                          center: _controller.center,
                          onPick: _pickSearchHit,
                          onClose: () => setState(() => _searchOpen = false),
                        ),
                      ),
                    ),
                  ),
                ),
              if (ride != null || focusRide != null)
                SafeArea(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 72, 16, 0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (ride != null) _RideStatusCard(ride),
                          // Was die Erkennung sieht (#36), nur mit ihrem
                          // Schalter — leer, bis der Dienst etwas schickt.
                          if (ride != null) const AirtimeLiveWindow(),
                          if (focusRide != null) _FocusRideCard(focusRide),
                        ],
                      ),
                    ),
                  ),
                ),
              // Die Werkzeugleiste „Offline-Karten" (seit 0.27.0) links, mittig:
              // unten liegen Maßstab und Quellenhinweis, oben die Banner —
              // beide bleiben frei. Scrollt, wenn der Schirm zu kurz ist.
              if (toolsOpen)
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 56, 0, 64),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SingleChildScrollView(
                        child: CoachAnchor(
                          id: MapCoach.rail,
                          child: OfflineToolRail(
                            onSnapshot: _addViewport,
                            onTrails: trails.isEmpty ? null : _addTrails,
                            onManage: () => context.go('/profile/areas'),
                            onSave: _saveDraft,
                            onClose: _closeTools,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              // Die Leiste des Planers (seit 0.74.0) — derselbe Platz wie die
              // Leiste „Offline-Karten"; beide sind nie zugleich offen. Seit
              // #516 steht oben der Kopf und unten die Auswahlzeile: Die
              // Leiste hält zu beiden Abstand und scrollt, wenn es eng wird.
              if (loop.open && !loop.entry)
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      8,
                      kLoopRailTopInset,
                      0,
                      kLoopRailBottomInset,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SingleChildScrollView(
                        child: CoachAnchor(
                          id: MapCoach.loopRail,
                          child: LoopToolRail(
                            onList: () => showLoopListSheet(context, ref),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              // Die Legende (#182): links am Rand, zu eine schmale Lasche. Eine
              // offene Leiste hat den Platz; solange ein Werkzeug zeichnet,
              // gehört die Karte dem Strich.
              if (!toolsOpen && !loop.open && drawTool == null)
                const SafeArea(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(0, 56, 0, 64),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: CoachAnchor(
                        id: MapCoach.legend,
                        child: MapLegend(),
                      ),
                    ),
                  ),
                ),
              // Die Schnellkarte des ausgewählten Trails (#178): unten links,
              // neben der Knopfspalte; ein offenes Routen-Blatt geht vor.
              if (selected != null && panelInset == 0)
                SafeArea(
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 76, 12),
                      child: TrailQuickCard(
                        trail: selected,
                        onOpen: _openSelected,
                        onClose: () => setState(() => _selectedTrailId = null),
                      ),
                    ),
                  ),
                ),
              // Die Auswahlzeile des Planers (#516): unten links neben der
              // Knopfspalte, wo danach das Ergebnis steht — solange es offen
              // ist, rechnet dessen „Neu rechnen". Solange ein Strich oder ein
              // Tipp erwartet wird, gehört die Karte ihm (wie bei der Legende).
              // Der Einstieg (#516, Konzept-Routing 12.3) an derselben Stelle,
              // solange er fragt; ein Tipp auf die Karte blendet ihn aus.
              if (loop.open && loop.entry && panelInset == 0 && !loopPicking)
                SafeArea(
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 76, 12),
                      child: LoopEntrySheet(
                        onCompute: () => unawaited(_computeLoop()),
                        onSuggest: () => unawaited(_suggestLoop()),
                        onImportRoute: () => unawaited(_importGpxRoute()),
                        onClose: _closeLoopPlanner,
                      ),
                    ),
                  ),
                ),
              if (loop.open &&
                  !loop.entry &&
                  panelInset == 0 &&
                  loop.drawTool == null &&
                  !loopPicking)
                SafeArea(
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 76, 12),
                      child: LoopSelectionBar(
                        note: _loopNote,
                        onCompute: () {
                          _clearLoopNote();
                          unawaited(_computeLoop());
                        },
                        onClear: _clearLoopSelection,
                      ),
                    ),
                  ),
                ),
              // Die Knöpfe rechts (seit 0.27.0; vorher links, wo jetzt die
              // Werkzeugleiste und — auf beiden Engines — Maßstab und
              // Quellenhinweis stehen). Die Glühbirne steht seit 0.75.0 oben
              // rechts (#180).
              SafeArea(
                child: Align(
                  alignment: Alignment.bottomRight,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (officialOn && official.unavailable)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Text(context.l10n.mapOfficialUnavailable),
                            ),
                          ),
                        if (poiUnavailable)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: Text(context.l10n.mapPoisUnavailable),
                            ),
                          ),
                        // Von oben nach unten (seit 0.75.0, #190): Kartenebenen,
                        // Offline-Karten, Runde, Position — und unten, am Daumen,
                        // die Aufnahme.
                        const SizedBox(height: 4),
                        // Die Knopfspalte als EIN Anker (#132): Die Tour spart
                        // sie ganz aus und legt den Ring auf den gemeinten Knopf.
                        // Mit dem fünften Knopf (0.72.0) passt sie auf einem
                        // kleinen Telefon QUER (360 px hoch) nicht mehr: Dort
                        // skaliert sie herunter, statt unten abgeschnitten zu
                        // werden — hochkant bleiben es 44 px (`map_shell_test`).
                        // `Flexible` gibt der FittedBox die Höhe, die übrig ist;
                        // ohne sie bekäme sie „unendlich" und skalierte nie.
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.bottomRight,
                            child: CoachAnchor(
                              id: MapCoach.buttons,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  // Suchen (#576): oben in der Spalte, sie öffnet
                                  // das Feld oben auf der Karte.
                                  CoachAnchor(
                                    id: MapCoach.search,
                                    child: MapRoundButton(
                                      key: const ValueKey('search-button'),
                                      tooltip: context.l10n.mapSearchTooltip,
                                      icon: Icons.search,
                                      active: _searchOpen,
                                      onPressed: () => setState(
                                        () => _searchOpen = !_searchOpen,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  // Kartenebenen (#190): EIN Blatt, direkt — welche
                                  // Trails, offizielle Trails, Orte. Es liegt über
                                  // jeder Leiste und ändert an ihr nichts.
                                  CoachAnchor(
                                    id: MapCoach.layers,
                                    child: MapRoundButton(
                                      key: const ValueKey('layers-button'),
                                      tooltip: context.l10n.mapLayersTooltip,
                                      icon: Icons.layers_outlined,
                                      onPressed: () =>
                                          showMapLayersSheet(context),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  // Offline-Karten: die Leiste links mit den
                                  // Werkzeugen für Bereiche. Öffnet und schließt sie —
                                  // dasselbe wie ihr X und die Zurück-Taste. Offen:
                                  // Rand in der Marke, die Leiste gehört zu diesem Knopf.
                                  CoachAnchor(
                                    id: MapCoach.offline,
                                    child: MapRoundButton(
                                      key: const ValueKey('offline-button'),
                                      tooltip: context.l10n.mapOfflineTooltip,
                                      icon: Icons.download_for_offline_outlined,
                                      active: toolsOpen,
                                      onPressed: toolsOpen
                                          ? _closeTools
                                          : () {
                                              if (loop.open) {
                                                _closeLoopPlanner();
                                              }
                                              _openTools();
                                            },
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  // Der Rundenplaner (#158 Schritt 5): eigener Knopf,
                                  // nicht die Glühbirne (Entscheidung 8.7).
                                  CoachAnchor(
                                    id: MapCoach.loop,
                                    child: MapRoundButton(
                                      key: const ValueKey('loop-button'),
                                      tooltip: context.l10n.mapLoopTooltip,
                                      icon: Icons.alt_route,
                                      // Öffnet und schließt den Planer — wie der
                                      // Knopf „Offline-Karten" seine Leiste.
                                      active: loop.open,
                                      onPressed: () => loop.open
                                          ? _closeLoopPlanner()
                                          : unawaited(
                                              _openLoopPlanner(entry: true),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  CoachAnchor(
                                    id: MapCoach.locate,
                                    child: MapRoundButton(
                                      key: const ValueKey('locate-button'),
                                      tooltip: context.l10n.mapLocateTooltip,
                                      icon: Icons.my_location,
                                      onPressed: _locateMe,
                                    ),
                                  ),
                                  // Die Marke über der Aufnahme, nur während einer
                                  // Fahrt (#105, E12): Fahne für „beginnt",
                                  // Zielflagge für „endet"; läuft ein markierter
                                  // Trail, Rand in der Marke.
                                  // Bildschirm an während der Fahrt (#445): aus ab
                                  // Werk, gemerkt; derselbe Knopf wie in der Navigation.
                                  if (canRecord &&
                                      ride != null &&
                                      _screen.supported) ...[
                                    const SizedBox(height: 14),
                                    MapRoundButton(
                                      key: const ValueKey('ride-screen-button'),
                                      tooltip:
                                          ref.watch(rideKeepScreenOnProvider)
                                          ? context.l10n.navScreenOffTooltip
                                          : context.l10n.navScreenTitle,
                                      icon: ref.watch(rideKeepScreenOnProvider)
                                          ? Icons.light_mode
                                          : Icons.light_mode_outlined,
                                      active: ref.watch(
                                        rideKeepScreenOnProvider,
                                      ),
                                      onPressed: () => ref
                                          .read(
                                            rideKeepScreenOnProvider.notifier,
                                          )
                                          .set(
                                            !ref.read(rideKeepScreenOnProvider),
                                          ),
                                    ),
                                  ],
                                  // Live mit Buddys (#519): je Fahrt, ab Werk aus.
                                  if (canRecord && ride != null)
                                    const LiveShareButton(),
                                  if (canRecord && ride != null) ...[
                                    const SizedBox(height: 14),
                                    MapRoundButton(
                                      key: const ValueKey('ride-mark-button'),
                                      tooltip: markedTrailOpen(ride.marks)
                                          ? context.l10n.rideMarkEndTooltip
                                          : context.l10n.rideMarkStartTooltip,
                                      icon: markedTrailOpen(ride.marks)
                                          ? Icons.sports_score
                                          : Icons.flag_outlined,
                                      active: markedTrailOpen(ride.marks),
                                      onPressed: _toggleMark,
                                    ),
                                  ],
                                  if (canRecord) ...[
                                    const SizedBox(height: 14),
                                    CoachAnchor(
                                      id: MapCoach.record,
                                      child: RecordButton(
                                        key: const ValueKey('ride-button'),
                                        recording: ride != null,
                                        onPressed: _toggleRide,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// „2 warten auf Übertragung" — antippen schickt sie los (#30). Steht
/// unter dem Update-Banner, damit sich beide nicht überdecken.
/// Ohne Empfang kommt das Netz aus der Kopie (#32). Das gehört gesagt,
/// sonst hält man den Stand für aktuell — oben bei den anderen Bannern,
/// nicht in der Knopfspalte, wo es mitten auf der Karte stand (#397).
/// „Das Netz antwortet noch" erst nach [kTrailsSlowNoticeDelay]: Meist
/// kommt der frische Stand vorher, und dann blitzte es nur auf. „Kein
/// Empfang" gleich — das ist kein Zwischenstand.
class _CachedNotice extends ConsumerStatefulWidget {
  const _CachedNotice();

  @override
  ConsumerState<_CachedNotice> createState() => _CachedNoticeState();
}

class _CachedNoticeState extends ConsumerState<_CachedNotice> {
  Timer? _delay;
  bool _slowShown = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual<bool>(trailsAwaitNetworkProvider, (_, waiting) {
      _delay?.cancel();
      _delay = null;
      if (!waiting) {
        if (_slowShown) setState(() => _slowShown = false);
        return;
      }
      _delay = Timer(kTrailsSlowNoticeDelay, () {
        if (mounted) setState(() => _slowShown = true);
      });
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cachedAt = ref.watch(trailsCachedAtProvider);
    if (cachedAt == null) return const SizedBox.shrink();
    final offline =
        ref.watch(noConnectivityProvider) ||
        !ref.watch(trailsAwaitNetworkProvider);
    if (!offline && !_slowShown) return const SizedBox.shrink();
    final at = formatCachedAt(cachedAt);
    return Card(
      key: const ValueKey('cached-notice'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: ListTile(
        dense: true,
        leading: Icon(
          offline ? Icons.cloud_off_outlined : Icons.hourglass_empty,
        ),
        title: Text(
          offline
              ? context.l10n.mapCachedOffline(at)
              : context.l10n.mapCachedSlow(at),
        ),
      ),
    );
  }
}

class _OutboxBanner extends ConsumerWidget {
  const _OutboxBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(pendingJobCountProvider);
    final failed = ref.watch(failedJobCountProvider);
    if (count == 0) return const SizedBox.shrink();
    // Wo man über Abgelehntes entscheidet: Trail-Aufträge in der Liste,
    // Feedback (#218) bei der Glühbirne — es hängt an keinem Trail.
    final rejected = [
      for (final j
          in ref.watch(outboxJobsProvider).valueOrNull ?? const <OutboxJob>[])
        if (j.failure != null) j,
    ];
    final l = context.l10n;
    final decideTrails = rejected.any((j) => j is! FeedbackJob);
    final decideFeedback = rejected.any((j) => j is FeedbackJob);
    final decide = decideTrails && decideFeedback
        ? l.outboxDecideBoth
        : decideFeedback
        ? l.outboxDecideFeedback
        : l.outboxDecideTrails;
    final waiting = count - failed;
    // Nur im Browser (#153): Er darf seinen Speicher unter Druck räumen,
    // und anders als bei der Kopie des Netzes wäre hier das Original weg.
    // Verschwiegen wäre das der schlechteste Ausgang. Auf Android sagt
    // die Datei immer „zugesichert", die Zeile erscheint dort nie.
    final notDurable = ref.watch(outboxDurableProvider).valueOrNull == false;
    final text = [
      if (waiting > 0) l.outboxWaiting(waiting),
      if (failed > 0) l.outboxRejected(failed),
    ].join(' · ');
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Card(
          key: const ValueKey('outbox-banner'),
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: ListTile(
            dense: true,
            leading: Icon(failed > 0 ? Icons.error_outline : Icons.schedule),
            title: Text(text),
            subtitle: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(failed > 0 && waiting == 0 ? decide : l.outboxTapToSend),
                if (notDurable)
                  Text(
                    l.outboxNotDurable,
                    key: const ValueKey('outbox-not-durable'),
                    style: TextStyle(color: AppPalette.of(context).warningText),
                  ),
              ],
            ),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final r = await ref.read(trailsProvider.notifier).sendOutbox();
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    r.sent > 0 ? l.outboxSent(r.sent) : l.outboxNoNetwork,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Ein aktiver Trail-Filter meldet sich auf der Karte (#66; PilzBuddy
/// #154): Eine Karte, die still ausblendet, sieht aus, als fehlten
/// Trails. Das X setzt ihn zurück — für Liste und Karte.
class _TrailFilterBanner extends ConsumerWidget {
  const _TrailFilterBanner({
    required this.filter,
    required this.shown,
    required this.total,
  });

  final TrailListFilter filter;
  final int shown;
  final int total;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    key: const ValueKey('map-filter-banner'),
    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: ListTile(
      dense: true,
      leading: const Icon(Icons.filter_alt_outlined),
      title: Text(
        context.l10n.mapFilterBannerTitle(filter.describe(context.l10n)),
      ),
      subtitle: Text(context.l10n.mapFilterBannerCount(shown, total)),
      trailing: IconButton(
        key: const ValueKey('map-filter-reset'),
        tooltip: context.l10n.mapFilterReset,
        icon: const Icon(Icons.close),
        onPressed: () => ref.read(trailListFilterProvider.notifier).state =
            const TrailListFilter(),
      ),
    ),
  );
}

/// „28.9., 10:12" — Tag und Uhrzeit des zwischengespeicherten Stands.
String formatCachedAt(DateTime at) {
  final l = at.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.day}.${l.month}., ${two(l.hour)}:${two(l.minute)}';
}

/// Die Fahrt: Kulisse ohne Kennung — ein Tipp gilt weiter dem Trail.
MapViewPolyline _ridePolyline(
  List<RidePoint> points, {
  bool navigating = false,
}) => MapViewPolyline(
  points: [for (final p in thinnedRide(points)) LatLng(p.lat, p.lng)],
  color: AppColors.mapLines.ride.withValues(alpha: navigating ? 0.25 : 0.75),
  width: navigating ? 3 : 4,
  borderColor: navigating ? null : AppColors.mapLines.halo,
  borderWidth: AppColors.mapLines.haloBorderWidth,
);

/// „Fahrt läuft · 1,2 km · 12 min" — die Rückmeldung, dass aufgezeichnet
/// wird, auch wenn die Linie noch kurz ist.
class _RideStatusCard extends StatelessWidget {
  const _RideStatusCard(this.ride);

  final RecordedRide ride;

  @override
  Widget build(BuildContext context) {
    final length = rideLengthM(ride.points);
    final duration = DateTime.now().toUtc().difference(ride.startedAt);
    return Card(
      key: const ValueKey('ride-status'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.fiber_manual_record,
              size: 14,
              color: AppColors.mapLines.warning,
            ),
            const SizedBox(width: 8),
            Text(
              context.l10n.rideRunningStatus(
                formatMeters(length),
                rideDurationLabel(duration),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Eine gespeicherte Fahrt auf der Karte, bis sie weggetippt wird.
class _FocusRideCard extends ConsumerWidget {
  const _FocusRideCard(this.ride);

  final Ride ride;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    key: const ValueKey('focus-ride'),
    child: Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.l10n.rideFocusStatus(
              formatMeters(ride.lengthM),
              rideDurationLabel(ride.duration),
            ),
          ),
          IconButton(
            tooltip: context.l10n.rideFocusHide,
            icon: const Icon(Icons.close, size: 18),
            onPressed: () =>
                ref.read(mapFocusRideProvider.notifier).state = null,
          ),
        ],
      ),
    ),
  );
}

/// Leuchten um den ausgewählten Trail (#178, #195): 16 px Lime unter der
/// Linie (4 px plus weißer Saum, zusammen 8) — also 4 px Lime je Seite —
/// und 2 px dunkle Kontur je Seite außen.
const kSelectionGlowWidth = 16.0;
const kSelectionGlowBorder = 2.0;

/// Größe der Markerfläche, solange der Ring pulst: Punkt 22 px, Ring bis
/// zum 3,2-Fachen (Design 1r).
const kRidePulseExtent = 22.0 * kRidePulseScale;
const kRidePulseScale = 3.2;

class _PositionDot extends StatelessWidget {
  const _PositionDot({this.pulsing = false});

  /// Eine Fahrt läuft: der Ring um den Punkt pulst (Design 1r).
  final bool pulsing;

  @override
  Widget build(BuildContext context) {
    final dot = SizedBox.square(
      dimension: 22,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.mapLines.ride,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black38)],
        ),
      ),
    );
    return Semantics(
      label: pulsing
          ? context.l10n.mapPositionDotRecording
          : context.l10n.mapPositionDot,
      child: pulsing
          ? Stack(
              alignment: Alignment.center,
              children: [const RidePulse(), dot],
            )
          : dot,
    );
  }
}

/// Der Ring um den Positionspunkt, solange eine Fahrt läuft (Design 1r):
/// wächst in 1,6 s vom Punkt auf das 3,2-Fache und blendet von 0,7 aus.
/// Bei reduzierter Bewegung steht nur ein ruhiger Ring da — die Aussage
/// „es wird aufgezeichnet" bleibt.
class RidePulse extends StatefulWidget {
  const RidePulse({super.key});

  static const period = Duration(milliseconds: 1600);

  @override
  State<RidePulse> createState() => _RidePulseState();
}

class _RidePulseState extends State<RidePulse>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: RidePulse.period,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller
        ..stop()
        ..value = 0.35;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox.square(
      key: const ValueKey('ride-pulse'),
      dimension: kRidePulseExtent,
      child: CustomPaint(painter: _PulsePainter(_controller)),
    ),
  );
}

/// Radius und Deckkraft des Rings bei [t] (0…1), `ease-out` wie im
/// Entwurf. Pur, damit der Test ohne Pixel prüfen kann.
({double scale, double opacity}) ridePulseAt(double t) {
  final e = Curves.easeOut.transform(t.clamp(0, 1));
  return (scale: 1 + (kRidePulseScale - 1) * e, opacity: 0.7 * (1 - e));
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final r = ridePulseAt(animation.value);
    canvas.drawCircle(
      size.center(Offset.zero),
      11 * r.scale,
      Paint()..color = AppColors.mapLines.ride.withValues(alpha: r.opacity),
    );
  }

  @override
  bool shouldRepaint(_PulsePainter old) => false;
}

/// Der leere Kartenzustand (#131): sagt, wie Trails hierher kommen, und
/// führt auf Tipp in die Kurzanleitung. Er verschwindet mit dem ersten
/// Trail von selbst — das Verschwinden IST die Rückmeldung.
class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: CoachAnchor(
          id: MapCoach.empty,
          child: Card(
            key: const ValueKey('map-empty-hint'),
            margin: const EdgeInsets.all(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => context.push('/profile/help'),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.l10n.mapEmptyHint,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.help_outline,
                      color: AppPalette.of(context).accentText,
                      semanticLabel: context.l10n.mapQuickGuide,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
