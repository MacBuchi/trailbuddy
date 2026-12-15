// Die Fahrten der Uhr kommen an (#484, docs/konzept-garmin.md 2a): Die
// Uhr-App zeichnet selbst auf und hält jede Fahrt, bis das Handy sie
// quittiert. Hier wird gelauscht, zusammengesetzt, abgelegt und erst dann
// quittiert — scheitert das Ablegen, bleibt die Fahrt auf der Uhr und
// kommt beim nächsten Mal wieder.
//
// Gelauscht wird ab dem Start der App, sobald einmal eine Uhr mit unserer
// App gefunden wurde (`Settings.watchSeen`, Betreiber 2026-11-07); die Uhr
// wird dabei nicht geöffnet (Konzept 2, „Kein Anstoßen beim Start").
//
// Dieselbe Leitung hört, wenn an der Uhr aufgezeichnet wird (Betreiber
// 2026-11-07): START an der Uhr startet die Aufzeichnung hier mit, wenn
// keine läuft; ein behaltener Trail der Uhr wird hier eine Marke; Speichern
// oder Verwerfen an der Uhr beendet eine Aufzeichnung, die die Uhr begann,
// genauso. Ob Android das aus dem Hintergrund erlaubt, ist zu messen
// (Konzept-Garmin 8.7): Kommt in [kWatchRecordCheck] kein Punkt, nimmt
// das Handy die Aufzeichnung still zurück.
import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/settings.dart';
import '../profile/profile_providers.dart' show riderProfileProvider;
import '../rides/ride_providers.dart'
    show rideProvider, ridesProvider, RideStartResult, WatchRideSave;
import '../rides/ride_track.dart' show RideMark;
import 'garmin_bridge.dart';
import 'new_watch_rides.dart';
import 'watch_event_store.dart';
import 'watch_events.dart';
import 'watch_ride.dart';
import 'watch_route.dart' show watchHelloOf;

/// So lange wartet eine halbe Fahrt auf ihre übrigen Nachrichten; danach
/// fängt sie von vorn an (die Uhr schickt sie beim nächsten Mal ganz).
const kWatchRidePartWait = Duration(minutes: 2);

/// So lange darf eine Aufzeichnung, die die Uhr anstieß, ohne Punkt sein;
/// danach war es wohl der Hintergrund (Android lässt dort keinen Dienst
/// mit Standort starten), und sie wird zurückgenommen.
const kWatchRecordCheck = Duration(seconds: 45);

/// Zählt die Fahrten der Uhr, die in dieser Sitzung abgelegt wurden — die
/// Hülle zeigt bei jeder neuen eine Leiste (`WatchRideListener`).
class WatchRideInbox extends Notifier<int> {
  StreamSubscription<Object?>? _messages;
  final _incoming = <String, _Incoming>{};
  final _saving = <String>{};

  /// Die laufende Aufzeichnung begann auf START der Uhr.
  bool _byWatch = false;
  Timer? _check;

  /// Die Frist ohne Punkt (Test).
  @visibleForTesting
  Duration recordCheck = kWatchRecordCheck;

  /// Die Uhr der Fristen (Test).
  @visibleForTesting
  DateTime Function() now = DateTime.now;

  @override
  int build() {
    ref.onDispose(() {
      _messages?.cancel();
      _check?.cancel();
    });
    return 0;
  }

  /// Lauschen, wenn schon einmal eine Uhr da war. Beim Start der App.
  Future<void> startIfKnown() async {
    if (!ref.read(settingsProvider).watchSeen) return;
    await start();
  }

  /// Eine Uhr ist gefunden (Startblatt) oder bekannt: auf ihre Nachrichten
  /// hören. Gefragt wird die Uhr nicht — ihre App meldet sich bei jedem
  /// Start mit „hallo" samt den wartenden Fahrten, und beim Beenden schickt
  /// sie selbst. Ohne Navigation mit „Auf der Uhr zeigen" geht so nichts
  /// an die Uhr außer `wq` und `wk`.
  Future<void> start() async {
    final bridge = ref.read(garminBridgeProvider);
    if (!bridge.supported || _messages != null) return;
    _messages = bridge.messages.listen((m) => unawaited(_onMessage(m)));
    await bridge.listen();
  }

  Future<void> _onMessage(Object? message) async {
    final hello = watchHelloOf(message);
    if (hello.hello) {
      // Nach einem Absturz der Uhr-App reist ihr Protokoll mit (#510).
      final crash = watchEventsOf((message as Map)['ev']);
      if (crash != null) {
        await ref
            .read(watchEventStoreProvider)
            .add(WatchEventLog(at: now(), fromCrash: true, events: crash));
      }
      // Woran die Fahrt zuletzt scheiterte (#666) — nur Zähler, fürs
      // Systemprotokoll am Gerät.
      final failed = watchRideFailureOf(message);
      if (failed != null) {
        debugPrint(
          'TB-GARMIN w: Stück ${failed.part}/${failed.of} kam nicht an '
          '(${failed.silent
              ? 'keine Antwort'
              : failed.memory
              ? 'Speicher der Uhr'
              : 'Fehler'})',
        );
      }
      if (hello.rides.isNotEmpty) {
        await ref.read(garminBridgeProvider).send([watchRidePull]);
      }
      return;
    }
    final record = watchRecordOf(message);
    if (record != null) return _onRecord(record);
    final part = watchRidePartOf(message);
    if (part == null) return;
    final t = now();
    _incoming.removeWhere(
      (_, i) => t.difference(i.touched) > kWatchRidePartWait,
    );
    var inc = _incoming[part.id];
    if (inc == null || inc.n != part.n) {
      inc = _incoming[part.id] = _Incoming(part.n);
    }
    inc.parts[part.p] = part.chunks;
    if (part.p == 0) {
      inc.marks = part.marks;
      // Das Protokoll der Uhr (#510) reist mit der ersten Nachricht.
      inc.events = watchEventsOf((message as Map)['ev']);
    }
    inc.touched = t;
    // Nur Zähler, nie Inhalt — fürs Systemprotokoll am Gerät (#644).
    debugPrint(
      'TB-GARMIN w: Stück ${part.p + 1}/${part.n}, da ${inc.parts.length}',
    );
    if (inc.parts.length < inc.n) return;
    _incoming.remove(part.id);
    if (!_saving.add(part.id)) return;
    try {
      await _save(part.id, [
        for (var p = 0; p < inc.n; p++) ...inc.parts[p]!,
      ], inc.marks);
      final ev = inc.events;
      if (ev != null) {
        await ref
            .read(watchEventStoreProvider)
            .add(WatchEventLog(at: t, fromCrash: false, events: ev));
      }
    } finally {
      _saving.remove(part.id);
    }
  }

  Future<void> _save(
    String id,
    List<List<int>> chunks,
    List<RideMark> marks,
  ) async {
    final bridge = ref.read(garminBridgeProvider);
    final points = decodeWatchRide(chunks);
    if (points == null || points.length < 2) {
      // Unlesbar wird sie auch beim nächsten Mal nicht: quittieren, sonst
      // käme sie bei jedem Start wieder und belegte die Uhr für immer.
      logError(
        'Fahrt der Uhr unlesbar',
        StateError('${chunks.length} Stücke'),
        StackTrace.current,
      );
      await bridge.send([watchRideAckOf(id)]);
      return;
    }
    final profile = ref.read(riderProfileProvider).name;
    final result = await ref
        .read(ridesProvider.notifier)
        .saveFromWatch(points, profile: profile, marks: marks);
    debugPrint('TB-GARMIN w: ${points.length} Punkte, $result');
    if (result == WatchRideSave.failed) return;
    await bridge.send([watchRideAckOf(id)]);
    if (result == WatchRideSave.saved) {
      ref.read(newWatchRidesProvider.notifier).add(points.first.at);
      state = state + 1;
    }
  }
}

extension on WatchRideInbox {
  Future<void> _onRecord(
    ({
      WatchRecordEvent event,
      RideMark? trailStart,
      RideMark? trailEnd,
      bool? keep,
    })
    r,
  ) async {
    final rides = ref.read(rideProvider.notifier);
    if (r.event == WatchRecordEvent.pause ||
        r.event == WatchRecordEvent.resume) {
      // Die Pause an der Uhr betrifft nur die Uhr: Das Handy zeichnet weiter
      // (#499 zeigt sie dem Nutzer; ob es mitstoppt, ist eine eigene Frage).
      return;
    }
    if (r.event == WatchRecordEvent.start) {
      if (rides.isRunning) {
        debugPrint('TB-GARMIN rs: Handy nimmt schon auf');
        return;
      }
      final result = await rides.start();
      debugPrint('TB-GARMIN rs: $result');
      if (result != RideStartResult.started) return;
      _byWatch = true;
      _check?.cancel();
      _check = Timer(recordCheck, () => unawaited(_checkRecording()));
      return;
    }
    final s = r.trailStart, e = r.trailEnd;
    if (s != null && e != null) {
      if (rides.isRunning) await rides.addMarks([s, e]);
      return;
    }
    // Das Ende an der Uhr: nur eine Aufzeichnung, die die Uhr begann.
    if (!_byWatch) return;
    _byWatch = false;
    _check?.cancel();
    if (!rides.isRunning) return;
    final ride = await rides.stop();
    if (ride == null) return;
    debugPrint(
      'TB-GARMIN re: ${r.keep == false ? 'verworfen' : 'gespeichert'}, ${ride.points.length} Punkte',
    );
    if (r.keep == false || ride.points.length < 2) {
      await ref.read(ridesProvider.notifier).delete(ride.id);
    } else {
      ref.invalidate(ridesProvider);
    }
  }

  /// Kam kein Punkt, lief der Dienst nicht (Hintergrund): zurücknehmen —
  /// die Uhr zeichnet ohnehin auf.
  Future<void> _checkRecording() async {
    final rides = ref.read(rideProvider.notifier);
    final current = ref.read(rideProvider);
    if (!_byWatch || current == null || current.points.isNotEmpty) return;
    _byWatch = false;
    debugPrint(
      'TB-GARMIN rs: kein Punkt in ${recordCheck.inSeconds} s, zurückgenommen',
    );
    final ride = await rides.stop();
    if (ride != null) await ref.read(ridesProvider.notifier).delete(ride.id);
  }
}

class _Incoming {
  _Incoming(this.n);

  final int n;
  final parts = <int, List<List<int>>>{};
  List<RideMark> marks = const [];
  List<int>? events;
  DateTime touched = DateTime.fromMillisecondsSinceEpoch(0);
}

final watchRideInboxProvider = NotifierProvider<WatchRideInbox, int>(
  WatchRideInbox.new,
);
