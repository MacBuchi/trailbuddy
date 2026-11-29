// Die Feldbefunde der Uhr gegen den gemessenen Kanal (#509, Prüfleiter S3,
// T3): Laufzeit je Nachricht, eine geschlossene Uhr-App, Verlust und Abbruch
// (`WatchChannel` in test/fakes/fake_garmin.dart). Jeder Test stellt einen
// Befund aus `docs/konzept-garmin.md` 8 nach; `docs/watch_cases.json` nennt
// ihn unter 509.2–509.6. Die Uhr-App ist hier die einfache am Kanal: Sie
// sagt `ok`, sobald eine Route ganz angekommen ist (`autoStore`).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:trailbuddy/features/garmin/garmin_bridge.dart' show WatchOpen;
import 'package:latlong2/latlong.dart';
import 'package:trailbuddy/features/garmin/watch_branches.dart'
    show WatchBranch;
import 'package:trailbuddy/features/garmin/watch_providers.dart';
import 'package:trailbuddy/features/garmin/watch_route.dart'
    show kWatchPointBytes, kWatchReserveBytes, kWatchProtocol;
import 'package:trailbuddy/features/garmin/watch_ride_inbox.dart'
    show kWatchRecordCheck;
import 'package:trailbuddy/features/rides/ride_providers.dart'
    show rideProvider;

import '../fakes/fake_garmin.dart';
import 'watch_phone.dart';

/// Das Handy am Kanal, mit einer Uhr der Zeit, die mit dem Test läuft.
class _Bench {
  _Bench(
    this.tester, {
    bool appOpen = true,
    Future<List<WatchBranch>> Function(List<LatLng>)? branches,
  }) {
    channel = WatchChannel(appOpen: appOpen);
    bridge = FakeGarminBridge.connected(
      channel: channel,
      now: () => _t0.add(elapsed),
    )..autoStore = true;
    phone = WatchPhone(bridge: bridge, branches: branches);
  }

  final WidgetTester tester;
  late final WatchChannel channel;
  late final FakeGarminBridge bridge;
  late final WatchPhone phone;
  static final _t0 = DateTime.utc(2026, 11, 12);
  Duration elapsed = Duration.zero;

  /// Die Zeit des Tests seit dem Aufbau.
  DateTime get now => _t0.add(elapsed);

  /// [d] in Schritten zu 100 ms — die Ankunftszeiten in
  /// [FakeGarminBridge.delivered] stimmen so auf 100 ms.
  Future<void> run(Duration d) async {
    const step = Duration(milliseconds: 100);
    for (var t = Duration.zero; t < d; t += step) {
      elapsed += step;
      await tester.pump(step);
    }
  }

  /// Laufen lassen, bis [done] gilt, höchstens [limit].
  Future<bool> until(
    bool Function() done, {
    Duration limit = const Duration(minutes: 3),
  }) async {
    final end = elapsed + limit;
    while (!done() && elapsed < end) {
      await run(const Duration(milliseconds: 500));
    }
    return done();
  }

  WatchSyncState get sync => phone.sync;

  /// Die Stücke der Route [id], die die Uhr-App erreichten (`p`).
  List<int> partsDelivered(String id) => [
    for (final d in bridge.delivered)
      if (d.msg['t'] == 'r' && d.msg['id'] == id) d.msg['p'] as int,
  ];

  Future<void> close() async {
    phone.c.dispose();
    await run(const Duration(minutes: 3));
  }
}

void main() {
  testWidgets(
    '673.9 nach Bestätigung kommt die Ankündigung vor der Startfrist',
    (tester) async {
      final b = _Bench(tester, appOpen: false);
      b.bridge.openResult = WatchOpen.prompted;
      await b.phone.open();
      b.phone.navigate();
      await tester.pump();
      expect(b.sync.phase, WatchSyncPhase.prompted);
      expect(b.bridge.delivered, isEmpty);

      // START auf der Frage von Garmin Connect, mit einer älteren Route im
      // Speicher der Uhr. Das kleine Hallo braucht über den Funk 3,5 Sekunden.
      final started = b.now;
      b.channel.appOpen = true;
      b.bridge.fromWatch({
        't': 'hi',
        'id': '00000000',
        'v': kWatchProtocol,
        'm': 40000,
        'tm': 126784,
        'lp': 0,
      });
      await b.run(const Duration(seconds: 8));
      expect(b.bridge.deliveredTypes, ['n']);
      expect(
        b.bridge.delivered.single.at.difference(started),
        lessThan(const Duration(seconds: 8)),
      );
      expect(b.bridge.delivered.single.msg, containsPair('np', 1));
      expect(
        await b.until(() => b.sync.phase == WatchSyncPhase.stored),
        isTrue,
      );
      expect(b.partsDelivered(b.sync.routeId!), [0]);
      expect(
        await b.until(() => b.bridge.deliveredTypes.contains('p')),
        isTrue,
      );
      await b.close();
    },
  );

  testWidgets('673.10 frühes ok löst den Handy-Fix sofort aus', (tester) async {
    final b = _Bench(tester);
    final gate = Completer<void>();
    b.bridge
      ..channel = null
      ..sendGate = gate
      ..autoStore = false;
    await b.phone.open();
    b.phone.navigate();
    await tester.pump();
    final part = b.bridge.routeParts.single;
    expect(part['t'], 'r');

    // Die Uhr ist fertig, während das SDK seinen Sendeaufruf noch hält.
    b.bridge.answer({'t': 'ok', 'id': part['id']});
    await tester.pump();
    final fix = phoneM(0, 100);
    try {
      expect(b.sync.phase, WatchSyncPhase.stored);
      expect(
        b.bridge.sent.expand((batch) => batch).where((m) => m['t'] == 'p'),
        [
          {
            't': 'p',
            'la': (fix.latitude * 1e5).round(),
            'lo': (fix.longitude * 1e5).round(),
          },
        ],
      );
    } finally {
      gate.complete();
      await b.close();
    }
  });

  testWidgets('8.2 die geschlossene App schluckt die Route, nur ok zählt', (
    tester,
  ) async {
    final b = _Bench(tester, appOpen: false);
    await b.phone.open();
    b.phone.navigate();
    // Garmin Connect nimmt alles mit SUCCESS ab — angekommen ist nichts.
    expect(
      await b.until(() => b.sync.phase == WatchSyncPhase.sent),
      isTrue,
      reason: 'die Route ging nicht hinaus',
    );
    final id = b.sync.routeId!;
    expect(b.bridge.delivered, isEmpty);
    expect(b.partsDelivered(id), isEmpty);
    // Ohne `ok` gilt sie nicht als gespeichert: Das Handy wartet und fragt nach.
    await b.run(kWatchAckWait + const Duration(seconds: 1));
    expect(b.sync.phase, WatchSyncPhase.unconfirmed);
    final queries = b.bridge.queries;
    await b.run(kWatchNudges.first + const Duration(seconds: 1));
    expect(
      b.bridge.queries,
      greaterThan(queries),
      reason: 'kein Nachfragen nach der verfallenen Route',
    );
    // Die App geht auf und meldet sich ohne Route: Jetzt kommt sie an.
    b.channel.appOpen = true;
    b.bridge.fromWatch({
      't': 'hi',
      'v': kWatchProtocol,
      'lp': 0,
      'm': 40000,
      'tm': 126784,
      'ver': '1.3.0',
    });
    expect(
      await b.until(() => b.sync.phase == WatchSyncPhase.stored),
      isTrue,
      reason: 'nach dem hallo nie gespeichert',
    );
    expect(b.partsDelivered(id), isNotEmpty);
    await b.close();
  });

  testWidgets('8.8 die erste Basis kommt auch nach der Startfrist an', (
    tester,
  ) async {
    final b = _Bench(tester);
    await b.phone.open();
    b.phone.navigate();
    await b.run(const Duration(seconds: 8));
    expect(b.bridge.delivered, isEmpty);
    // Die Runde kommt trotzdem an.
    expect(
      await b.until(() => b.sync.phase == WatchSyncPhase.stored),
      isTrue,
      reason: 'die Runde kam nie an',
    );
    expect(b.partsDelivered(b.sync.routeId!), [0]);
    expect(b.bridge.delivered.first.msg['t'], 'r');
    await b.close();
  });

  testWidgets(
    '8.7 rs kommt an, kein Fix in 45 s, die Aufzeichnung wird zurückgenommen',
    (tester) async {
      final b = _Bench(tester);
      await b.phone.open();
      // Im Hintergrund startet Android den Dienst mit Standort nicht: kein Fix.
      b.phone.fix.next = null;
      b.bridge.fromWatch({'t': 'rs'});
      await b.run(const Duration(seconds: 5));
      expect(
        b.phone.c.read(rideProvider),
        isNotNull,
        reason: 'rs startete die Aufzeichnung nicht',
      );
      await b.run(kWatchRecordCheck);
      expect(
        b.phone.c.read(rideProvider),
        isNull,
        reason: 'die Aufzeichnung ohne Punkt blieb stehen',
      );
      await b.close();
    },
  );

  testWidgets('eine abgebrochene Basis wird einzeln wiederholt', (
    tester,
  ) async {
    final b = _Bench(tester, branches: longPhoneBranches);
    b.channel.failRouteAfter = 0;
    await b.phone.open();
    // Die Uhr meldet Platz für mehr als die Vorgabe (#671): Linie und
    // Stummel brauchen dann zwei Stücke.
    b.bridge.hello(null, free: kWatchReserveBytes + 2000 * kWatchPointBytes);
    await tester.pump();
    b.phone.navigate(route: longPhoneRoute());
    expect(
      await b.until(() => b.sync.phase == WatchSyncPhase.stored),
      isTrue,
      reason: 'nach dem Abbruch nie gespeichert',
    );
    final id = b.sync.routeId!;
    expect(b.bridge.routeParts.where((m) => m['id'] == id), hasLength(2));
    expect(b.partsDelivered(id), [0]);
    await b.close();
  });

  testWidgets('ein verlorenes Stück holt das Nachfragen nach', (tester) async {
    final b = _Bench(tester, branches: longPhoneBranches);
    // Die Basis ist die erste Nachricht.
    b.channel.lose.add(0);
    await b.phone.open();
    b.phone.navigate(route: longPhoneRoute());
    expect(
      await b.until(() => b.sync.phase == WatchSyncPhase.unconfirmed),
      isTrue,
    );
    // Die Uhr hat nur einen Teil — auf das `q` sagt sie „hallo" ohne Route.
    expect(
      await b.until(() => b.bridge.queries > 0),
      isTrue,
      reason: 'kein Nachfragen',
    );
    b.bridge.fromWatch({
      't': 'hi',
      'v': kWatchProtocol,
      'lp': 0,
      'm': 40000,
      'tm': 126784,
      'ver': '1.3.0',
    });
    expect(
      await b.until(() => b.sync.phase == WatchSyncPhase.stored),
      isTrue,
      reason: 'das hallo holte sie nicht',
    );
    final id = b.sync.routeId!;
    expect(b.partsDelivered(id), [0]);
    await b.close();
  });

  testWidgets('ein spätes ok der alten Route zählt nicht für die neue', (
    tester,
  ) async {
    final b = _Bench(tester)..bridge.autoStore = false;
    await b.phone.open();
    b.phone.navigate();
    expect(await b.until(() => b.sync.phase == WatchSyncPhase.sent), isTrue);
    final old = b.sync.routeId!;
    // Eine andere Route (Runde neu geplant), dann kommt das `ok` der alten.
    b.phone.endNavigation();
    b.phone.navigate(
      route: [
        phoneM(0, 0),
        phoneM(60, 400),
        phoneM(0, 900),
        phoneM(60, 1300),
        phoneM(0, 1800),
      ],
    );
    expect(
      await b.until(
        () => b.sync.routeId != old && b.sync.phase == WatchSyncPhase.sent,
      ),
      isTrue,
    );
    b.bridge.fromWatch({'t': 'ok', 'id': old});
    await b.run(const Duration(seconds: 5));
    expect(
      b.sync.phase,
      isNot(WatchSyncPhase.stored),
      reason: 'das ok der alten Route galt für die neue',
    );
    await b.close();
  });
}
