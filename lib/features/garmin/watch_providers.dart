// Route und Bestwerte an die Uhr (docs/konzept-garmin.md, Abschnitte 2,
// 3 und 9.2). Die Karte ruft [WatchSync.follow] beim Start der
// Navigation mit dem Schalter „Auf der Uhr zeigen"; ab da folgt die Uhr
// der Navigation, bis sie endet (Betreiber 2026-11-04): Das Handy stößt
// die Uhr-App an (`openApplication`), sendet, sobald sie läuft, und jede
// neue Route der Navigation geht von selbst hinterher. Startet die
// Uhr-App (oder verbindet die Uhr neu), meldet sie sich mit der Kennung
// ihrer Route (`hi`); weicht die ab, geht die aktuelle. „Auf der Uhr"
// gilt erst mit ihrem „gespeichert" — Garmin Connect meldet `SUCCESS`
// auch, wenn die Uhr-App zu ist und die Nachricht verwirft. Nach dem
// „gespeichert" geht jeder neue Bestwert der Erkennung (#36) hinterher,
// bis die Fahrt endet. Nichts davon wird gespeichert (A3).
//
// Die Abzweigungen (`br`) rechnet ein eigener Rechen-Isolate auf dem
// Graphen des Korridors unter der Linie ([loadWatchBranches]): Beim Start
// der Navigation liegt kein Wegegraph im Speicher, und eine Fahrt aus
// „Meine Fahrten" hatte nie einen.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../core/errors.dart';
import '../../core/line_geometry.dart' show LatBox;
import '../../core/settings.dart';
import '../../core/stall_watch.dart';
import '../../models/trail.dart';
import '../profile/profile_providers.dart' show riderProfileProvider;
import '../rides/airtime_live.dart';
import '../nearby/buddy_map_layer.dart' show nearbyBuddyNameProvider;
import '../nearby/nearby_core.dart' show BuddySighting, buddyMapEntries;
import '../rides/ride_providers.dart' show rideProvider;
import '../rides/sensor_fusion.dart' show FusionEvent, FusionLive;
import '../routing/nav_providers.dart'
    show navigationProvider, navReplanOfferDistanceProvider;
import '../routing/loop_plan_runner.dart' show loopPlanRunnerFactoryProvider;
import '../routing/loop_planner.dart' show LoopPrefs;
import '../routing/nav_sections.dart';
import '../routing/route_progress.dart' show climbAfter;
import '../routing/planning_graph.dart' show loadPlanningGraph;
import '../routing/road_graph_loader.dart' show tilesAlong;
import '../trails/terrain_heights.dart';
import '../trails/trail_elevation.dart' show ElevationProfile;
import '../trails/trail_providers.dart' show trailsProvider;
import 'garmin_bridge.dart';
import 'watch_free.dart' show nearestTrailLine, freeSections;
import 'watch_ride_inbox.dart';
import 'watch_branches.dart';
import 'watch_buddies.dart';
import 'watch_route.dart';

/// So lange wartet das Senden auf die Höhen; danach geht die Route ohne.
const kWatchHeightsWait = Duration(seconds: 5);

/// So lange wartet das Senden auf die Abzweigungen (Kacheln lesen,
/// Graph bauen); danach geht die Route ohne Stummel. Startwert bis zur
/// Messung am Gerät (8.2).
const kWatchBranchesWait = Duration(seconds: 15);

/// So lange wartet das Handy nach dem Senden auf „gespeichert"; danach
/// sagt die Leiste, die Uhr habe nicht geantwortet. Eine spätere Antwort
/// (oder ein `hi`) zählt trotzdem.
const kWatchAckWait = Duration(seconds: 15);

/// Wartet das Handy auf die Uhr („gefragt" oder ohne „gespeichert"),
/// fragt es nach so langen Pausen noch einmal `q` — ein verlorenes `hi`
/// holte sonst erst das nächste Wiederverbinden nach. Kein Abfragen im
/// Takt: drei Mal, dann wartet es still auf die Uhr.
const kWatchNudges = [
  Duration(seconds: 5),
  Duration(seconds: 15),
  Duration(seconds: 45),
];

/// Bricht die Übertragung mittendrin ab (Garmin Connect, Bluetooth), gehen
/// nach dieser Pause die übrigen Stücke noch einmal — die Uhr hat die
/// angekommenen schon abgelegt. Höchstens [kWatchResumes] Mal.
const kWatchResumePause = Duration(seconds: 2);
const kWatchResumes = 2;

/// Fehler, nach denen die übrigen Stücke noch einmal gehen.
const _resumable = {'FAILURE_DURING_TRANSFER', 'FAILURE_TIMEOUT'};

/// Der Fehler im Zustand, wenn die Uhr die Route auch mit halb so vielen
/// Punkten nicht nehmen konnte (Speicher, Absturz).
const kWatchTooBig = 'WATCH_TOO_BIG';

/// So oft geht die Position des Handys an die Uhr, solange die Uhr kein
/// eigenes GPS meldet (Betreiber 2026-11-05) …
const kWatchPositionEvery = Duration(seconds: 10);

/// … und höchstens so lange nach dem „gespeichert": Die Uhr navigiert
/// allein (A8), die Position des Handys ist nur ein Vorsprung beim Start.
const kWatchPositionFor = Duration(minutes: 3);

/// Der Korridor um die Linie, dessen Kacheln der Graph der Abzweigungen
/// liest — ein Stummel ist 40 m lang, der Rest ist Luft für den Rand.
const kWatchBranchCorridorM = 100.0;

/// Die Stummel entlang einer Linie — die Naht für Tests.
final watchBranchesLoaderProvider =
    Provider<Future<List<WatchBranch>> Function(List<LatLng> line)>(
      (ref) =>
          (line) => loadWatchBranches(ref, line),
    );

/// Liest die Kacheln unter [line] (wie der Planer: Bereiche, vorgebackene
/// Stücke, mit Empfang und Schalter vom Host), baut den Graphen in einem
/// eigenen Rechen-Isolate und rechnet dort die Stummel. Ohne Kachel keine.
Future<List<WatchBranch>> loadWatchBranches(Ref ref, List<LatLng> line) async {
  if (line.length < 2) return const [];
  final profile = ref.read(riderProfileProvider);
  final prefs = LoopPrefs.parse(
    ref.read(settingsProvider).loopPlannerPrefs,
    profile,
  );
  final loaded = await StallWatch.time(
    'watch.graph',
    () => loadPlanningGraph(
      ref,
      LatBox.of(line),
      fillOnline: prefs.fillOnline,
      only: tilesAlong(line, kWatchBranchCorridorM),
    ),
  );
  final input = loaded.input;
  if (input == null) return const [];
  final runner = ref.read(loopPlanRunnerFactoryProvider)();
  try {
    final report = await runner.build(input);
    unawaited(loaded.keep(report)); // neu gebackene Stücke (#380)
    return await StallWatch.time(
      'watch.branches',
      () => runner.run(WatchBranchesJob(line)),
    );
  } finally {
    runner.dispose();
  }
}

/// Was die Uhr weiß — gefragt, wenn das Startblatt der Navigation
/// aufgeht. Auf einer Plattform ohne Uhr (Web, Test) fragt niemand.
final watchStatusProvider = FutureProvider.autoDispose<WatchStatus>((
  ref,
) async {
  final bridge = ref.watch(garminBridgeProvider);
  if (!bridge.supported) return WatchStatus.none;
  // iOS (#644 Paket 4): Nach „Uhr verbinden" kommt die Wahl aus Garmin
  // Connect zurück — dann neu fragen, damit der Schalter erscheint.
  final picked = bridge.picked.listen((_) => ref.invalidateSelf());
  ref.onDispose(picked.cancel);
  final status = await bridge.status();
  // Eine Uhr mit unserer App: ab jetzt beim Start lauschen, und gleich
  // auch — sie hält vielleicht schon Fahrten (#484).
  if (status.canShow) {
    final settings = ref.read(settingsProvider);
    if (!settings.watchSeen) unawaited(settings.setWatchSeen(true));
    unawaited(ref.read(watchRideInboxProvider.notifier).start());
  }
  return status;
});

enum WatchSyncPhase {
  idle,

  /// Höhen und Abzweigungen werden gerechnet, oder die Stücke gehen.
  sending,

  /// Die Uhr fragt „TrailBuddy öffnen?" — die Route geht mit ihrem `hi`.
  prompted,

  /// Gesendet, „gespeichert" steht aus.
  sent,

  /// Die Uhr hat die Route bestätigt.
  stored,

  /// Gesendet, aber in [kWatchAckWait] kein „gespeichert".
  unconfirmed,
  failed,
}

class WatchSyncState {
  const WatchSyncState({
    this.phase = WatchSyncPhase.idle,
    this.routeId,
    this.parts = 0,
    this.error,
    this.cutM,
  });

  final WatchSyncPhase phase;
  final String? routeId;

  /// In so vielen Stücken ging die Route (Messung 8.2).
  final int parts;

  /// Der Fehler des SDK beim Senden, oder null.
  final String? error;

  /// Die Route passte nur bis hierher auf die Uhr (m, #671); null: ganz.
  final double? cutM;
}

class WatchSync extends Notifier<WatchSyncState> {
  StreamSubscription<Object?>? _answers;
  StreamSubscription<void>? _reconnects;
  Map<String, Object>? _lastBests;
  bool _bests = false;

  /// Solange die Uhr „Erkennung an" hat: prüft alle 2 s, ob die Takte
  /// ausbleiben — ohne neuen Takt käme sonst kein „aus" (#514).
  Timer? _detectTimer;

  /// Der jüngste Beginn eines Ereignisses, das schon betrachtet wurde, und
  /// wann (Uhr der Erkennung, µs) der letzte Hinweis hinging (#514).
  int _cueSeenUs = 0;
  int _cueAtUs = 0;

  /// Folgt die Uhr dem Handy ([follow])? An heißt: Diese Uhr bekommt Routen
  /// — die der Navigation, oder in der freien Fahrt die nächste Linie (#484).
  bool _follow = false;

  //! Die Route, die die Uhr hat (aus ihrem „hallo“). null, wenn sie keine
  //! hat — dann fragt sie nach einer (#484, freie Fahrt).
  String? _watchRouteId;

  /// Die Linie der Navigation, für die zuletzt gerechnet wurde.
  List<LatLng>? _line;

  /// Die Route, die auf die Uhr gehört, fertig in Stücken rechenbar; null,
  /// solange gerechnet wird.
  WatchRoute? _route;

  /// Woraus [_route] entstand — für eine kleinere, wenn die Uhr sie nicht
  /// nehmen kann ([_shrink]).
  ({
    List<LatLng> points,
    NavSections sections,
    ElevationProfile? heights,
    List<WatchBranch> branches,
    String name,
  })?
  _inputs;

  /// Diese Linie ging schon einmal mit halb so vielen Punkten — dann gilt
  /// dieses Budget statt des gemeldeten.
  bool _shrunk = false;
  int? _shrunkTo;

  /// Das Budget der Uhr in Punkten (#671): das größte aus einem „hallo"
  /// dieser Uhr (`tm` gleich) — ein „hallo" mitten in der Fahrt meldet
  /// weniger frei, als ein Wechsel hergibt. Null, solange sich keine Uhr
  /// mit Speicher gemeldet hat; dann gilt [kWatchDefaultPoints], und mit
  /// dem „hallo" geht die Route im eigenen Budget hinterher.
  int? _budget;
  int? _watchTotal;

  /// Das Budget für Routen, die nicht navigiert werden (Ablage, #515).
  int? get budget => _budget;

  /// Die Werte des Handys für die Uhr (#659): wann sie zuletzt gingen und
  /// für welchen Abschnitt (`k`, `o`).
  DateTime? _navValuesAt;
  (int, int)? _navValuesKey;

  /// Ein `hi`, das kam, während noch gerechnet wurde.
  ({String? id, String? bad})? _early;

  WatchWindowPlan? _windowPlan;
  WatchWindowBase? _base;
  String? _previousBase;
  double? _storedCutM;
  final _detail = <int, WatchWindowDetail>{};
  WatchWindowDetail? _pendingDetail;
  Timer? _detailTimer;
  int _detailRetries = 0;
  int _sequence = 0;
  int _droppedThrough = 0;
  int? _freeBytes;
  int _watchAlong = 0;
  bool _preparingDetail = false;
  bool _checkDetailSequence = false;
  bool _detailBlocked = false;

  /// Die Uhr hat eigenes GPS ([kWatchHasGps]); bis dahin geht die Position
  /// des Handys im Takt [kWatchPositionEvery].
  bool _gps = false;
  //! Der Stand, den die Uhr zuletzt meldete (#484, freie Fahrt).
  LatLng? _watchFix;
  //! Eine Linie für die freie Fahrt ging schon raus — nicht jede Nachricht
  //! der Uhr rechnet neu.
  bool _freeLine = false;
  //! Welcher Trail der Uhr in der freien Fahrt zuletzt ging — derselbe
  //! bleibt, auch wenn die Uhr weiter driftet.
  String? _freeTrailId;
  Timer? _positionTimer;
  int _positionTicks = 0;

  /// Die Route, deren Stücke gerade hinübergehen — ein „hallo" währenddessen
  /// (etwa auf das Nachfassen `q`) schickt sie nicht noch einmal (gemessen
  /// 2026-11-06: dieselbe Route zweimal, 13 s umsonst).
  String? _sendingId;

  /// Die Uhr-App hat sich in diesem Lauf gemeldet — erst dann gehen
  /// Hinweise und Buddys hin (#525, #526, #519); eine geschlossene Uhr-App
  /// verwürfe sie ohnehin.
  bool _heard = false;

  /// Was die App gerade von den Buddys weiß (#519) — gesetzt von
  /// [buddiesChanged]; kein `listen`, denn der Provider hängt an der
  /// Anmeldung, und die Uhr kommt ohne sie aus.
  List<BuddySighting> _sightings = const [];

  /// Die Buddy-Liste, die zuletzt hinging, und wann (#519).
  String? _lastBuddies;
  DateTime? _buddiesAt;
  Timer? _buddiesTimer;

  /// Eine Umplan-Rechnung für die Uhr läuft schon.
  bool _replanRunning = false;

  /// Jede Route, die in diesem Folgen an die Uhr ging: Nur deren
  /// „Navigation beendet" beendet die Navigation des Handys.
  final _sentIds = <String>{};

  /// Die Uhr hat die Navigation beendet — dann geht kein „beendet" zurück.
  bool _endedByWatch = false;

  /// Zählt jede neue Route; eine Rechnung für eine alte fällt weg.
  int _gen = 0;

  /// Es läuft eine Übertragung; eine weitere wartet in [_again] — zwei
  /// zugleich mischten ihre Stücke, und die Uhr finge bei jeder neuen
  /// Kennung von vorn an.
  bool _pushing = false;
  bool _again = false;
  Timer? _ackTimer;
  Timer? _nudgeTimer;

  /// Höhen und Abzweigungen, angestoßen, als das Startblatt die Uhr fand
  /// ([prepare]) — „Los" wartet dann nicht noch einmal von vorn.
  _Prepared? _prepared;

  /// Wie oft Höhen und Abzweigungen angestoßen wurden (Test).
  @visibleForTesting
  int loads = 0;

  @override
  WatchSyncState build() {
    ref.onDispose(() {
      _answers?.cancel();
      _reconnects?.cancel();
      _ackTimer?.cancel();
      _nudgeTimer?.cancel();
      _detailTimer?.cancel();
      _positionTimer?.cancel();
      _detectTimer?.cancel();
      _buddiesTimer?.cancel();
    });

    // Jeder neue Bestwert und jeder Wechsel der Erkennung geht hinterher,
    // bei geladener Route oder frei nach dem Hallo.
    // Ein neues Ereignis kommt zuerst als Hinweis. Am Fahrtende: aus.
    ref.listen(airtimeLiveProvider, (previous, next) {
      final cue = identical(previous?.log, next.log) ? null : _cueOf(next);
      _sendBests(cue: cue);
    });
    ref.listen(rideProvider, (previous, next) {
      if (previous != null && next == null) {
        _sendBests(off: true);
        _bests = false;
        _detectTimer?.cancel();
        _detectTimer = null;
        _lastBests = null;
        _cueSeenUs = 0;
        _cueAtUs = 0;
      }
    });
    // Die Uhr redet auch ohne Navigation: in der freien Fahrt fragt sie nach
    // einer Linie (#484), und das Handy antwortet mit dem Trail in Reichweite.
    _answers ??= ref.read(garminBridgeProvider).messages.listen(_onAnswer);
    // Jede neue Linie der Navigation geht hinterher; das Ende der
    // Navigation beendet das Folgen.
    ref.listen(navigationProvider, (_, next) {
      if (next == null) {
        _sendEnd();
        _release();
      } else if (_follow && !identical(next.route.points, _line)) {
        unawaited(_show(next.route.points, next.sections, name: next.title));
      } else {
        _sendNavValues();
      }
    });
    return const WatchSyncState();
  }

  /// Vor dem Start einer Navigation: Soll die Uhr ihr folgen? An heißt:
  /// Die Route dieser (und jeder folgenden) Navigation geht an die Uhr; aus
  /// lässt die Uhr in Ruhe, auch wenn sie der vorigen folgte.
  void follow(bool on) {
    if (!on) {
      _release();
      return;
    }
    _follow = true;
    final bridge = ref.read(garminBridgeProvider);
    _answers ??= bridge.messages.listen(_onAnswer);
    _reconnects ??= bridge.connected.listen((_) => _onReconnect());
  }

  /// Das Startblatt hat eine Uhr gefunden: Höhen und Abzweigungen für
  /// [points] schon jetzt rechnen, solange gelesen wird. Ein Blatt ohne
  /// „Los" oder eine andere Linie verwirft das Ergebnis ([discardPrepared],
  /// [_show]); laufen lassen kostet nur die Rechnung, nichts geht hin.
  void prepare(List<LatLng> points) {
    if (points.length < 2) return;
    final ready = _prepared;
    if (ready != null && _sameLine(ready.line, points)) return;
    loads++;
    _prepared = _Prepared(points, WatchWindowPlan(points, NavSections.none));
  }

  void discardPrepared() => _prepared = null;

  Future<ElevationProfile?> _heightsOf(List<LatLng> points) {
    loads++;
    return ref.read(terrainHeightsProvider).profile(points).catchError((
      Object e,
      StackTrace s,
    ) {
      logError('Höhen für die Uhr', e, s);
      return null;
    });
  }

  Future<List<WatchBranch>> _branchesOf(List<LatLng> points) => ref
      .read(watchBranchesLoaderProvider)(points)
      .catchError((Object e, StackTrace s) {
        logError('Abzweigungen für die Uhr', e, s);
        return const <WatchBranch>[];
      });

  /// Die Navigation endet auf dem Handy: Die Uhr-App schließt sich, wenn
  /// sie eine Route dieser Navigation zeigt ([kWatchEnd]).
  void _sendEnd() {
    final id = _route?.id ?? state.routeId;
    final byWatch = _endedByWatch;
    _endedByWatch = false;
    if (!_follow || byWatch || id == null) return;
    unawaited(ref.read(garminBridgeProvider).send([watchEndOf(id)]));
  }

  void _release() {
    _follow = false;
    _sendingId = null;
    _sentIds.clear();
    _gen++;
    _line = null;
    _route = null;
    _windowPlan = null;
    _base = null;
    _previousBase = null;
    _storedCutM = null;
    _clearDetails();
    _inputs = null;
    _early = null;
    _prepared = null;
    _again = false;
    _gps = false;
    _watchFix = null;
    _freeLine = false;
    _freeTrailId = null;
    _watchRouteId = null;
    _ackTimer?.cancel();
    _nudgeTimer?.cancel();
    _stopPositions();
    if (state.phase != WatchSyncPhase.idle) state = const WatchSyncState();
  }

  /// Die Route an die Uhr: vereinfacht, mit Höhen, falls sie in
  /// [kWatchHeightsWait] kommen, und den Abzweigungen, falls sie in
  /// [kWatchBranchesWait] kommen (beides zugleich; schon beim Startblatt
  /// angestoßen, wenn es dieselbe Linie war — [prepare]). Derweil stößt das
  /// Handy die Uhr-App an; läuft sie, gehen die Stücke, sonst warten sie
  /// auf ihr `hi`.
  Future<void> _show(
    List<LatLng> points,
    NavSections sections, {
    String name = '',
  }) async {
    final gen = ++_gen;
    _line = points;
    _route = null;
    _windowPlan = null;
    _base = null;
    _previousBase = null;
    _storedCutM = null;
    _clearDetails();
    _inputs = null;
    _shrunk = false;
    _shrunkTo = null;
    _navValuesAt = null;
    _navValuesKey = null;
    _early = null;
    _ackTimer?.cancel();
    _nudgeTimer?.cancel();
    final bridge = ref.read(garminBridgeProvider);
    state = const WatchSyncState(phase: WatchSyncPhase.sending);
    // Die Frage auf der Uhr gleich: Bis jemand bestätigt, ist die Route
    // gerechnet.
    final opening = bridge.open();
    // Vorbereitet gilt nur für dieselbe Linie, und nur einmal: Jede
    // spätere Route der Navigation rechnet selbst.
    final ready = _prepared;
    _prepared = null;
    final same = ready != null && _sameLine(ready.line, points);
    if (_freeLine) {
      final branchesSoon = _branchesOf(
        points,
      ).timeout(kWatchBranchesWait, onTimeout: () => const <WatchBranch>[]);
      final heights = await _heightsOf(
        points,
      ).timeout(kWatchHeightsWait, onTimeout: () => null);
      final branches = await branchesSoon;
      if (gen != _gen) return;
      _inputs = (
        points: points,
        sections: sections,
        heights: heights,
        branches: branches,
        name: name,
      );
    } else {
      if (!same) loads++;
      final nav = ref.read(navigationProvider);
      final climb = climbAfter(nav?.climbDistM, nav?.climbEleM, 0);
      final plan = same
          ? ready.plan
          : WatchWindowPlan(points, NavSections.none);
      _windowPlan = plan.forRoute(
        sections,
        name: name,
        climbM: climb?.round() ?? 0,
        heightDistances: nav?.climbDistM,
        heights: nav?.climbEleM,
      );
    }
    final open = await opening;
    if (gen != _gen) return;
    final route = _build();
    if (route == null) {
      state = const WatchSyncState(
        phase: WatchSyncPhase.failed,
        error: 'EMPTY',
      );
      return;
    }
    _route = route;
    if (open == WatchOpen.notInstalled) {
      state = WatchSyncState(
        phase: WatchSyncPhase.failed,
        routeId: route.id,
        error: 'APP_IS_NOT_INSTALLED',
      );
      return;
    }
    final early = _early;
    _early = null;
    if (early != null) {
      return _onHello(early.id, early.bad, null, null);
    }
    if (open == WatchOpen.prompted) {
      state = WatchSyncState(phase: WatchSyncPhase.prompted, routeId: route.id);
      _nudge(0);
      return;
    }
    await _push();
  }

  /// Die Route aus [_inputs] fürs Budget der Uhr (#671); nach einer
  /// Ablehnung das halbierte.
  WatchRoute? _build() {
    final plan = _windowPlan;
    if (plan != null) {
      _base = plan.base(
        fromM: _base?.alongM.first.toDouble() ?? 0,
        maxPoints: _shrunkTo ?? _budget ?? kWatchBasePoints,
      );
      return _base?.route;
    }
    final i = _inputs;
    if (i == null) return null;
    return watchRouteOf(
      i.points,
      i.sections,
      heights: i.heights,
      branches: i.branches,
      maxPoints: _shrunkTo ?? _budget ?? kWatchDefaultPoints,
      name: i.name,
    );
  }

  /// Die Stücke der Route an die Uhr, eine Übertragung nach der anderen:
  /// Kommt währenddessen eine neue Route (oder ein `hi`, das eine andere
  /// will), geht danach die dann aktuelle.
  Future<void> _push() async {
    if (_pushing) {
      _again = true;
      return;
    }
    _pushing = true;
    try {
      do {
        _again = false;
        final route = _route;
        if (route == null || !_follow) return;
        _sendingId = route.id;
        try {
          await _pushOnce(route);
        } finally {
          _sendingId = null;
        }
      } while (_again);
    } finally {
      _pushing = false;
      _fillWindow();
    }
  }

  /// Eine Übertragung; danach wartet das Handy auf „gespeichert",
  /// höchstens [kWatchAckWait].
  Future<void> _pushOnce(WatchRoute route) async {
    final gen = _gen;
    final base = _base;
    final loadedCutM = _previousBase == null ? route.cutM : _storedCutM;
    final parts = base == null
        ? route.parts()
        : [base.part(previousId: _previousBase)];
    _nudgeTimer?.cancel();
    state = WatchSyncState(
      phase: WatchSyncPhase.sending,
      routeId: route.id,
      parts: parts.length,
      cutM: loadedCutM,
    );
    final bridge = ref.read(garminBridgeProvider);
    // Die navigierbare Basis ist bei Live-Routen die erste Nachricht.
    // Mehrteilige Übertragungen kündigen ihre Stückzahl weiterhin an.
    if (base == null) {
      unawaited(bridge.send([watchAnnounceOf(route.id, parts.length)]));
    }
    _sentIds.add(route.id);
    var result = await bridge.send(parts);
    // Mittendrin abgebrochen: die übrigen Stücke noch einmal, die Uhr hat
    // die angekommenen schon abgelegt.
    var done = 0;
    for (
      var k = 0;
      k < kWatchResumes && !result.ok && _resumable.contains(result.status);
      k++
    ) {
      done += result.sent;
      if (done >= parts.length) break;
      await Future<void>.delayed(kWatchResumePause);
      if (gen != _gen || _route?.id != route.id) return;
      final rest = await bridge.send(parts.sublist(done));
      result = WatchSendResult(
        rest.status,
        rest.ok ? parts.length - done : rest.sent,
      );
    }
    if (gen != _gen) return;
    // „Gespeichert" kann vor dem Ende von `send` kommen.
    if (state.phase == WatchSyncPhase.stored && state.routeId == route.id) {
      return;
    }
    if (!result.ok) {
      state = WatchSyncState(
        phase: WatchSyncPhase.failed,
        routeId: route.id,
        parts: parts.length,
        error: result.status,
      );
      return;
    }
    state = WatchSyncState(
      phase: WatchSyncPhase.sent,
      routeId: route.id,
      parts: parts.length,
      cutM: loadedCutM,
    );
    _ackTimer?.cancel();
    _ackTimer = Timer(kWatchAckWait, () {
      if (gen == _gen && state.phase == WatchSyncPhase.sent) {
        state = WatchSyncState(
          phase: WatchSyncPhase.unconfirmed,
          routeId: route.id,
          parts: parts.length,
          cutM: loadedCutM,
        );
        _nudge(0);
      }
    });
  }

  /// Nach [kWatchNudges] ein `q`, solange die Uhr nicht bestätigt hat.
  void _nudge(int step) {
    _nudgeTimer?.cancel();
    if (step >= kWatchNudges.length) return;
    final gen = _gen;
    _nudgeTimer = Timer(kWatchNudges[step], () {
      final waiting =
          state.phase == WatchSyncPhase.prompted ||
          state.phase == WatchSyncPhase.unconfirmed;
      if (gen != _gen || !_follow || !waiting) return;
      if (!_pushing) {
        unawaited(ref.read(garminBridgeProvider).send([watchQuery]));
      }
      _nudge(step + 1);
    });
  }

  void _onAnswer(Object? message) {
    final firstMessage = message is Map && !_heard;
    if (firstMessage) _heard = true;
    if (message is Map && message['t'] == kWatchHello) {
      final hello = watchHelloOf(message);
      _onHello(hello.id, hello.bad, hello.budget, hello.totalB);
      if (firstMessage) _sendBuddies();
      return;
    }
    if (firstMessage) _sendBuddies();
    if (message is Map && message['id'] == _base?.route.id) {
      if (message['t'] == kWatchDetailProgress) {
        _windowProgress(message);
        return;
      }
      if (message['t'] == kWatchDetailAck) {
        _detailAcknowledged(message);
        return;
      }
    }
    final cueAnswer = watchCueAnswerOf(message);
    if (cueAnswer != null) {
      final live = ref.read(airtimeLiveProvider);
      if (live.file == null) return;
      for (final event in live.log.events) {
        if (event.startUs == cueAnswer.startUs &&
            watchSensorKind(event) == cueAnswer.kind) {
          unawaited(
            ref
                .read(airtimeLiveProvider.notifier)
                .answer(event, yes: cueAnswer.yes),
          );
          return;
        }
      }
      return;
    }
    // #501 (Konzept 2, was der Alarm auslöst): Weicht die Uhr ab, rechnet
    // das Handy die Linie ab ihrem Stand neu und schickt sie; die Uhr fragt
    // kurz, ob sie sie nimmt.
    final drift = watchDriftOf(message);
    if (drift != null) {
      _replanForWatch(drift.at, drift.offM);
      return;
    }
    final ended = watchEndedId(message);
    if (ended != null) {
      // Auf der Uhr beendet: die Navigation des Handys auch — die
      // Aufzeichnung läuft weiter (NavController.stop).
      if (!_follow || !_sentIds.contains(ended)) return;
      _endedByWatch = true;
      ref.read(navigationProvider.notifier).stop();
      return;
    }
    if (watchHasGps(message)) {
      _gps = true;
      _watchFix = watchFixOf(message);
      _stopPositions();
      _offerFreeLine(_watchFix);
      return;
    }
    final error = watchErrorOf(message);
    if (error != null) {
      if (!_follow || error.id != _route?.id) return;
      if (message is Map && message['k'] is int) {
        _detailFailed(message['k'] as int, error.code);
        return;
      }
      return watchErrorWantsSmaller(error.code)
          ? _shrink()
          : _failed('WATCH_${error.code}');
    }
    final id = watchStoredId(message);
    // Nur die Bestätigung der Route, die gerade auf die Uhr gehört.
    if (id == null || !_follow || id != _route?.id) return;
    if (message is Map && _base != null) {
      final free = message['m'], progress = message['p'];
      if (free is int) _freeBytes = free;
      if (progress is int) _watchAlong = math.max(progress, _watchAlong);
    }
    _stored(id);
  }

  /// Das Hallo meldet die gespeicherte Route und ihr Speicherbudget.
  /// Läuft dieselbe Basis, gleichen wir den Detailstand ab. Eine frisch
  /// gestartete Uhr-App hat ihr eigenes GPS noch nicht.
  void _onHello(String? id, String? bad, int? budget, int? totalB) {
    if (budget != null) {
      final same = totalB == _watchTotal && _budget != null;
      _watchTotal = totalB;
      _budget = same ? math.max(_budget!, budget) : budget;
    }
    final bridge = ref.read(garminBridgeProvider);
    if (!_follow) {
      // Keine Navigation auf dem Handy: Die Uhr zeigt ihr Startmenü (#672).
      // Nur die Uhr ohne Linie bekommt eine — die nächste in Reichweite
      // (#484). Sensorwerte folgen auch ohne Linie.
      _watchRouteId = id;
      if (ref.read(navigationProvider) == null) {
        unawaited(bridge.send([watchNoNav]));
      }
      if (ref.read(airtimeLiveProvider).file != null) {
        _lastBests = null;
        _sendBests();
      }
      if (id == null) _offerFreeLine(_watchFix);
      return;
    }
    _watchRouteId = id;
    _gps = false;
    // Ein laufendes Fenster bleibt stabil, wenn die Uhr ihren Speicher
    // nachmeldet. Eine neue Basis nutzt das neue Budget.
    final old = _route;
    if (old != null && _base == null && !_pushing) {
      final fresh = _build();
      if (fresh != null && fresh.id != old.id) _route = fresh;
    }
    final route = _route;
    if (route == null) {
      _early = (id: id, bad: bad);
      // Die Uhr wartet beim Start auf eine Antwort: Es kommt eine, nur
      // noch nicht fertig gerechnet.
      unawaited(bridge.send([watchAnnounceOf(null, 0)]));
      // Hat die Uhr gar keine Route und das Handy keine Navigation, fährt
      // sie frei: der nächste Trail in Reichweite geht an sie (#484).
      if (id == null) _offerFreeLine(_watchFix);
      return;
    }
    if (id == route.id) {
      _checkDetailSequence = true;
      _detailBlocked = false;
      unawaited(bridge.send([watchCurrentOf(id!)]));
      return _stored(id);
    }
    if (_base != null && state.phase == WatchSyncPhase.prompted) {
      // Die Uhr wurde gerade auf unsere Frage geöffnet. Die Basis kann
      // länger als die 8-s-Startfrist brauchen, die kleine Antwort nicht.
      unawaited(bridge.send([watchAnnounceOf(route.id, 1)]));
    }
    // Die Uhr-App stürzte mit dieser Route zweimal ab und hat sie
    // verworfen: Noch einmal dieselbe hieße noch ein Absturz.
    if (bad == route.id) return _shrink();
    // Sie geht gerade hinüber (das „hallo" kam auf das Nachfassen): nicht
    // noch einmal.
    if (_pushing && _sendingId == route.id) return;
    _clearDetails();
    unawaited(_push());
  }

  /// Die Uhr hat keine Linie, das Handy keine Navigation: die nächste
  /// Trail-Linie in Reichweite geht an sie (#484, Konzept 2). Liegt nichts
  /// da, bleibt die Uhr bei ihrer eigenen Spur — und eine neue Linie bringt
  /// erst die Navigation oder die Driftmeldung der Uhr.
  void _offerFreeLine(LatLng? at) {
    if (at == null || _freeLine || _route != null || _pushing) return;
    if (_watchRouteId != null) return; // Die Uhr hat schon eine Linie.
    // Das Handy versorgt diese Uhr von nun an mit Linien.
    if (ref.read(navigationProvider) != null) return;
    final trails = ref.read(trailsProvider).valueOrNull ?? const <Trail>[];
    final found = nearestTrailLine(trails, at);
    if (found == null) return;
    _follow = true;
    _freeLine = true;
    _freeTrailId = found.trail.id;
    unawaited(
      _show(
        found.points,
        freeSections(found.trail, found.points),
        name: found.trail.name ?? '',
      ),
    );
  }

  /// #501 (Konzept 2): Die Uhr meldet, dass sie neben ihrer Linie fährt. Das
  /// Handy rechnet sie ab ihrem Stand um (wie Route umplanen, #464) und
  /// schickt die neue Linie — die Uhr-App ab 1.3.0 fragt vorher, ob sie sie
  /// nimmt; eine ältere nähme sie still, und die ließ man bisher in Ruhe.
  /// Gerechnet wird erst ab der Schwelle der Seite Navigation im Profil.
  void _replanForWatch(LatLng at, double offM) {
    if (!_follow || _replanRunning) return;
    if (ref.read(navigationProvider) == null) {
      // Freiheit statt Navigation: die Uhr fährt ohne Ziel. Liegt neben
      // ihrer Linie ein anderer Trail, geht der an sie (#484).
      _watchFix = at;
      final trails = ref.read(trailsProvider).valueOrNull ?? const <Trail>[];
      final found = nearestTrailLine(trails, at);
      if (found == null || found.trail.id == _freeTrailId) return;
      _freeTrailId = found.trail.id;
      unawaited(
        _show(
          found.points,
          freeSections(found.trail, found.points),
          name: found.trail.name ?? '',
        ),
      );
      return;
    }
    if (offM < ref.read(navReplanOfferDistanceProvider)) return;
    _replanRunning = true;
    unawaited(
      ref
          .read(navigationProvider.notifier)
          .replan(from: at)
          .then((_) => _replanRunning = false),
    );
  }

  /// Die Uhr kann die Route nicht nehmen (Speicher, Absturz): einmal mit
  /// halb so vielen Punkten neu rechnen und schicken, sonst aufgeben. Eine
  /// stärker vereinfachte Linie hat eine andere Kennung.
  void _shrink() {
    final route = _route, inputs = _inputs;
    if (route == null) return;
    if (_shrunk || (inputs == null && _windowPlan == null)) {
      return _failed(kWatchTooBig);
    }
    _shrunk = true;
    _shrunkTo = math.max(2, route.pointCount ~/ 2);
    _clearDetails();
    final smaller = _build();
    if (smaller == null || smaller.id == route.id) return _failed(kWatchTooBig);
    _route = smaller;
    unawaited(_push());
  }

  void _failed(String error) {
    _ackTimer?.cancel();
    _nudgeTimer?.cancel();
    state = WatchSyncState(
      phase: WatchSyncPhase.failed,
      routeId: _route?.id,
      parts: state.parts,
      error: error,
    );
  }

  /// Die Uhr ist wieder da: Läuft ihre App, sagt ihr `hi`, ob die Route
  /// noch stimmt — kein Abfragen im Takt.
  void _onReconnect() {
    if (!_follow || _route == null || _pushing) return;
    unawaited(ref.read(garminBridgeProvider).send([watchQuery]));
  }

  void _stored(String id) {
    _storedCutM = _route?.cutM;
    _ackTimer?.cancel();
    _nudgeTimer?.cancel();
    state = WatchSyncState(
      phase: WatchSyncPhase.stored,
      routeId: id,
      parts: state.parts,
      cutM: _storedCutM,
    );
    _startPositions();
    // Die Bestwerte gehen erst jetzt: Vorher verwarf eine geschlossene
    // Uhr-App sie. Startete die Uhr-App neu, hat sie sie vergessen.
    _bests = true;
    _lastBests = null;
    _sendBests();
    // Die Werte des Handys gleich, nicht erst mit dem nächsten Fix (#659).
    _navValuesAt = null;
    _sendNavValues();
    _fillWindow();
  }

  void _clearDetails() {
    _detailTimer?.cancel();
    _detail.clear();
    _pendingDetail = null;
    _sequence = 0;
    _droppedThrough = 0;
    _freeBytes = null;
    _watchAlong = 0;
    _preparingDetail = false;
    _checkDetailSequence = false;
    _detailBlocked = false;
  }

  void _windowProgress(Map<dynamic, dynamic> message) {
    final p = message['p'], free = message['m'], sequence = message['k'];
    if (p is! int || free is! int || sequence is! int) return;
    _watchAlong = math.max(p, _watchAlong);
    _freeBytes = free;
    final reconciling = _checkDetailSequence;
    if (reconciling) {
      _checkDetailSequence = false;
      if (sequence < _sequence - 1) {
        // Ein Neustart der Uhr behält die gespeicherte Basis.
        _detailTimer?.cancel();
        _pendingDetail = null;
        _detail.clear();
        _droppedThrough = 0;
        _sequence = sequence + 1;
      } else if (sequence >= _sequence && _pendingDetail == null) {
        _sequence = sequence + 1;
      }
    }
    if (_pendingDetail != null && sequence == _sequence) {
      _detailAcknowledged({'k': sequence, 'm': free});
    } else if (reconciling &&
        _pendingDetail != null &&
        _detailRetries > kWatchResumes) {
      _detailRetries = 0;
      unawaited(_sendDetail());
    }
    _detailBlocked = false;
    _fillWindow();
  }

  void _detailAcknowledged(Map<dynamic, dynamic> message) {
    final pending = _pendingDetail;
    if (pending == null || message['k'] != _sequence) return;
    final free = message['m'];
    if (free is! int) return;
    _detailTimer?.cancel();
    _freeBytes = free;
    final drop = pending.message['drop']! as int;
    _droppedThrough = drop;
    _detail.removeWhere((_, span) => span.end <= drop);
    final start = pending.message['a']! as int;
    if (start < pending.end) _detail[start] = pending;
    _pendingDetail = null;
    _sequence++;
    _fillWindow();
  }

  void _detailFailed(int sequence, String error) {
    final pending = _pendingDetail;
    if (pending == null || sequence != _sequence) return;
    _detailTimer?.cancel();
    _pendingDetail = null;
    // Auf einen frischen Speicherstand warten. Die bestätigte Basis bleibt
    // auch dann nutzbar, wenn ein Detail endgültig ausfällt.
    _detailBlocked = true;
    if (error == kWatchErrMemory) {
      final drop = pending.message['drop']! as int;
      final freed = _detail.values.any((span) => span.end <= drop);
      if (freed) _sendDrop(drop);
    }
  }

  void _sendDrop(int drop) {
    final id = _base?.route.id;
    if (id == null) return;
    _pendingDetail = WatchWindowDetail(
      {
        't': kWatchDetail,
        'id': id,
        'k': _sequence,
        'a': drop,
        'z': drop,
        'drop': drop,
        'pts': <int>[],
        'am': <int>[],
      },
      drop,
      0,
    );
    _detailRetries = 0;
    unawaited(_sendDetail());
  }

  Future<void> _sendDetail() async {
    final pending = _pendingDetail;
    if (pending == null) return;
    final bridge = ref.read(garminBridgeProvider);
    await bridge.send([pending.message]);
    if (!identical(pending, _pendingDetail)) return;
    _detailTimer?.cancel();
    _detailTimer = Timer(kWatchAckWait, () {
      if (!identical(pending, _pendingDetail)) return;
      if (_detailRetries++ < kWatchResumes) {
        unawaited(_sendDetail());
      } else {
        // Die Uhr kann das Stück auch angenommen haben, als ihr ACK verloren
        // ging. Dieselbe Laufnummer darf erst nach ihrem Stand weitergehen.
        _detailBlocked = true;
      }
    });
  }

  void _fillWindow() {
    final plan = _windowPlan, base = _base, free = _freeBytes;
    if (plan == null ||
        base == null ||
        free == null ||
        _pushing ||
        _pendingDetail != null ||
        _preparingDetail ||
        _detailBlocked ||
        state.phase != WatchSyncPhase.stored) {
      return;
    }
    final along = base.alongM;
    final cut = base.route.cutM;
    if (cut != null && along.last - _watchAlong <= kWatchWindowAheadM) {
      final next = plan.base(
        fromM: math
            .max(along.first + 1, _watchAlong - kWatchWindowBehindM)
            .toDouble(),
        maxPoints: _budget ?? kWatchBasePoints,
      );
      if (next != null && next.alongM.last > along.last) {
        _previousBase = base.route.id;
        _base = next;
        _route = next.route;
        _clearDetails();
        unawaited(_push());
        return;
      }
    }
    var drop = _droppedThrough;
    for (final span in _detail.values) {
      if (along[span.end] <= _watchAlong - kWatchWindowBehindM) {
        drop = math.max(drop, span.end);
      }
    }
    for (var start = 0; start + 1 < along.length;) {
      final end = plan.detailEnd(base, start);
      if (along[start] >= _watchAlong + kWatchWindowAheadM) break;
      if (along[end] > _watchAlong && !_detail.containsKey(start)) {
        unawaited(_prepareDetail(plan, base, start, end, drop));
        return;
      }
      start = end;
    }
    if (drop > _droppedThrough) _sendDrop(drop);
  }

  Future<void> _prepareDetail(
    WatchWindowPlan plan,
    WatchWindowBase base,
    int start,
    int end,
    int drop,
  ) async {
    _preparingDetail = true;
    final gen = _gen;
    final branches = await _branchesOf(
      plan.detailLine(base, start, end),
    ).timeout(kWatchBranchesWait, onTimeout: () => const <WatchBranch>[]);
    if (gen != _gen || !identical(_base, base)) return;
    _preparingDetail = false;
    if (_pendingDetail != null) return;
    final free = _freeBytes ?? 0;
    // Die Uhr baut den verfeinerten Abschnitt neben der laufenden Linie.
    // Bei knappem Speicher zuerst die abgefahrenen Details freigeben.
    final retained = _detail.values.where((span) => span.end > drop);
    final occupied = retained.fold(
      base.route.pointCount * kWatchPointBytes,
      (int bytes, span) => bytes + span.extraBytes,
    );
    final coarsePoints = end - start + 1;
    final residentLimit = (_budget ?? kWatchDefaultPoints) * kWatchPointBytes;
    // Konservativ: aktive Kopie, Eingabedaten und atomarer Neuaufbau zählen
    // gleichzeitig, auch wenn ein Stück gerade alte Details wegräumt.
    final scratch =
        7000 + occupied * 24 ~/ kWatchPointBytes + 20 * coarsePoints;
    final available = math.min(
      residentLimit - occupied,
      (free - scratch) * kWatchPointBytes ~/ 48,
    );
    final pending = plan.detail(
      base,
      start: start,
      sequence: _sequence,
      drop: drop,
      end: end,
      branches: branches,
      maxExtraBytes: available,
    );
    if (pending == null) {
      if (drop > _droppedThrough) _sendDrop(drop);
      return;
    }
    _pendingDetail = pending;
    _detailRetries = 0;
    unawaited(_sendDetail());
  }

  /// Erkennt das Handy gerade? Der jüngste Takt
  /// ist der abgespielte oder die Lage jetzt, was neuer ist.
  bool _detecting() {
    final live = ref.read(airtimeLiveProvider);
    FusionLive? latest = live.ticks.isEmpty ? null : live.ticks.last;
    final now = live.now;
    if (now != null && (latest == null || now.tUs > latest.tUs)) latest = now;
    return watchDetecting(latest, ref.read(airtimeClockProvider)());
  }

  /// Bestwerte samt `on` an die Uhr, wenn sie sich geändert haben — mit
  /// [cue] davor in derselben Sendung. [off]: Die Fahrt ist zu Ende, die
  /// Erkennung aus, egal was die Takte sagen.
  void _sendBests({Map<String, Object>? cue, bool off = false}) {
    if (!_bests && !_heard) return;
    final on = !off && _detecting();
    var bests = watchBestsOf(ref.read(airtimeLiveProvider).log, on: on);
    // Nach einem „an" geht auch das „aus", ohne Ereignis mit lauter Nullen.
    if (bests == null && _lastBests?['on'] == 1) {
      bests = {
        't': kWatchBests,
        'on': 0,
        'jn': 0,
        'ja': 0,
        'wn': 0,
        'wl': 0,
        'wa': 0,
        'sn': 0,
      };
    }
    if (on && !off) {
      _detectTimer ??= Timer.periodic(
        const Duration(seconds: 2),
        (_) => _sendBests(),
      );
    } else {
      _detectTimer?.cancel();
      _detectTimer = null;
    }
    final changed = bests != null && !_same(bests, _lastBests);
    if (changed) _lastBests = bests;
    final out = [?cue, if (changed) bests];
    if (out.isEmpty) return;
    unawaited(ref.read(garminBridgeProvider).send(out));
  }

  /// Der Hinweis zum neuesten Ereignis, wenn es neu ist, frisch
  /// genug ([kWatchCueMaxAge]) und der letzte länger als [kWatchCueEvery]
  /// her ist; sonst null. Ein Ereignis wird nur einmal betrachtet.
  Map<String, Object>? _cueOf(AirtimeLiveState live) {
    if (!_bests && !_heard) return null;
    FusionEvent? newest;
    for (final e in live.log.events) {
      if (e.startUs > _cueSeenUs &&
          (newest == null || e.startUs > newest.startUs)) {
        newest = e;
      }
    }
    if (newest == null) return null;
    _cueSeenUs = newest.startUs;
    final now = ref.read(airtimeClockProvider)();
    if (_cueAtUs != 0 && now - _cueAtUs < kWatchCueEvery.inMicroseconds) {
      return null;
    }
    final cue = watchCueOf(newest, now, pocket: live.pocket);
    if (cue != null) _cueAtUs = now;
    return cue;
  }

  /// Die Werte des Handys an die Uhr (#659): solange sie die Route der
  /// Navigation hat, alle [kWatchNavValuesEvery] und sofort, wenn ein
  /// neuer Abschnitt beginnt (anderer Trail, anderer Kopf voraus). Die Uhr
  /// zeigt sie statt ihrer eigenen, solange sie frisch sind.
  void _sendNavValues() {
    final route = _route;
    final nav = ref.read(navigationProvider);
    final st = nav?.state;
    if (route == null ||
        nav == null ||
        st == null ||
        !_follow ||
        _pushing ||
        state.phase != WatchSyncPhase.stored ||
        state.routeId != route.id ||
        !identical(nav.route.points, _line)) {
      return;
    }
    final msg = watchNavValuesOf(
      route,
      st.alongM,
      nav.route.lengthM,
      climbDistM: nav.climbDistM,
      climbEleM: nav.climbEleM,
    );
    final key = (msg['k']! as int, msg['o']! as int);
    final now = DateTime.now();
    final at = _navValuesAt;
    if (key == _navValuesKey &&
        at != null &&
        now.difference(at) < kWatchNavValuesEvery) {
      return;
    }
    _navValuesAt = now;
    _navValuesKey = key;
    unawaited(ref.read(garminBridgeProvider).send([msg]));
  }

  /// Hinweise der Ansagen an die Uhr (#525), wenn sie sich gemeldet hat.
  void sendCues(List<Map<String, Object>> cues) {
    if (!_heard || cues.isEmpty) return;
    unawaited(ref.read(garminBridgeProvider).send(cues));
  }

  /// „[name] ist auch unterwegs" an die Uhr (#526) — dieselbe Meldung wie
  /// am Handy, einmal je Buddy und Fahrt.
  void buddyNear(String name) {
    final cue = watchBuddyNearOf(name);
    if (!_heard || cue == null) return;
    unawaited(ref.read(garminBridgeProvider).send([cue]));
  }

  /// Neue Sichtungen (`BuddySightingsNotifier.set`).
  void buddiesChanged(List<BuddySighting> sightings) {
    _sightings = sightings;
    _sendBuddies();
  }

  /// Die Buddys mit genauer Position an die Uhr (#519): bei jeder Änderung,
  /// höchstens alle [kWatchBuddiesEvery]; eine leere Liste geht einmal,
  /// damit die Uhr sie wegnimmt.
  void _sendBuddies() {
    if (!_heard) return;
    final at = _buddiesAt;
    final now = DateTime.now();
    if (at != null && now.difference(at) < kWatchBuddiesEvery) {
      _buddiesTimer ??= Timer(kWatchBuddiesEvery - now.difference(at), () {
        _buddiesTimer = null;
        _sendBuddies();
      });
      return;
    }
    final entries = buddyMapEntries(
      _sightings,
      homieOwners: const {},
      now: now,
    );
    // Nie gesehen, nichts zu sagen — und die Namen hängen an der Anmeldung.
    if (entries.isEmpty && _lastBuddies == null) return;
    final msg = watchBuddiesOf(entries, ref.read(nearbyBuddyNameProvider));
    final list = msg['l']! as List;
    // Verglichen ohne das Alter: Wie alt ein Stand wird, zählt die Uhr selbst.
    final key = [for (final b in list) (b as List).take(3).join(',')].join(';');
    if (key == _lastBuddies || (list.isEmpty && _lastBuddies == null)) return;
    _lastBuddies = key;
    _buddiesAt = now;
    unawaited(ref.read(garminBridgeProvider).send([msg]));
  }

  /// Die Position des Handys an die Uhr, gleich und dann alle
  /// [kWatchPositionEvery], bis die Uhr eigenes GPS meldet, die
  /// Navigation endet oder [kWatchPositionFor] um ist. Nach einem Neustart
  /// der Uhr bekommt sie gleich einen Fix, auch wenn der Takt schon läuft.
  void _startPositions() {
    if (_gps) return;
    _sendPosition();
    if (_positionTimer != null) return;
    _positionTicks = 0;
    _positionTimer = Timer.periodic(kWatchPositionEvery, (_) {
      _positionTicks++;
      if (_positionTicks * kWatchPositionEvery.inSeconds >=
          kWatchPositionFor.inSeconds) {
        _stopPositions();
        return;
      }
      _sendPosition();
    });
  }

  void _sendPosition() {
    // Die Bestätigung der Uhr zählt, auch wenn das SDK den Sendeaufruf
    // zur Basis noch nicht abgeschlossen hat. Die Brücke reiht den Fix ein.
    if (!_follow || _gps || state.phase != WatchSyncPhase.stored) {
      return;
    }
    final p = ref.read(navigationProvider)?.state?.position;
    if (p == null) return;
    unawaited(ref.read(garminBridgeProvider).send([watchPositionOf(p)]));
  }

  void _stopPositions() {
    _positionTimer?.cancel();
    _positionTimer = null;
  }

  /// Die Navigation kopiert die Punkte (`NavRoute.of`): gleich heißt
  /// Punkt für Punkt gleich.
  static bool _sameLine(List<LatLng> a, List<LatLng> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _same(Map<String, Object> a, Map<String, Object>? b) {
    if (b == null || a.length != b.length) return false;
    for (final k in a.keys) {
      if (a[k] != b[k]) return false;
    }
    return true;
  }
}

final watchSyncProvider = NotifierProvider<WatchSync, WatchSyncState>(
  WatchSync.new,
);

class _Prepared {
  _Prepared(this.line, this.plan);

  final List<LatLng> line;
  final WatchWindowPlan plan;
}
