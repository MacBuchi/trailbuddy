// Die Nachrichten an die Uhr (#449 G2, docs/konzept-garmin.md 2): dieselbe
// Form wie `tool/garmin_route.py` und `garmin/source/NavRoute.mc`, Stücke,
// die sich wieder zusammensetzen, höchstens kWatchMaxPoints Punkte, die Trails als
// Abschnitte, die Bestwerte der Erkennung.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:trailbuddy/features/garmin/garmin_bridge.dart';
import 'package:trailbuddy/features/garmin/garmin_bridge_io.dart'
    show kGarminChannel;
import 'package:trailbuddy/features/garmin/watch_route.dart';
import 'package:trailbuddy/features/offline_areas/height_tiles.dart'
    show hysteresisClimb, kClimbHysteresisM;
import 'package:trailbuddy/features/rides/sensor_fusion.dart';
import 'package:trailbuddy/features/rides/trail_values.dart';
import 'package:trailbuddy/features/routing/nav_sections.dart';
import 'package:trailbuddy/features/trails/trail_elevation.dart';

// Erfunden, am Äquator (nie echte Koordinaten im Repo).
const _line = [
  LatLng(0, 0),
  LatLng(0.0003, 0.0002),
  LatLng(0.0006, 0),
  LatLng(0.0009, 0.0002),
];

NavTrailSection _trail(
  double from,
  double to, {
  int? grade,
  bool uphill = false,
  bool beyond = false,
  String name = 'X',
}) => NavTrailSection(
  startM: from,
  endM: to,
  trailId: name,
  name: name,
  grade: grade,
  uphill: uphill,
  beyondRoute: beyond,
);

void main() {
  test(
    'dieselbe Kodierung wie tool/garmin_route.py (Protokoll 2, gerechnet 2026-11-05)',
    () {
      // python3 -c "import garmin_route as g; print(g.encode([(0,0),(0.0003,0.0002),
      //   (0.0006,0),(0.0009,0.0002)], ele=[700.2,712.8,705.1,690.3], sections=[[1,3,2,'X']]))"
      final heights = ElevationProfile.of(_line, [700.2, 712.8, 705.1, 690.3])!;
      final route = watchRouteOf(
        _line,
        NavSections([_trail(36, 110, grade: 2)]),
        heights: heights,
      )!;
      expect(route.pts, [
        0,
        0,
        30,
        20,
        30,
        -20,
        30,
        20,
      ], reason: 'lesbar bleibt die Linie, wie sie war');
      expect(route.ele, [700, 713, 705, 690]);
      final json = route.toJson();
      expect(json['pts'], [0, 1966100, 2031596, 1966100]);
      expect(json['np'], 4);
      expect(json['o'], [0, 0]);
      expect(json['e0'], 700);
      expect(json['ele'], [13, -458767]);
      expect(json['sec'], [
        [1, 3, 2, 'X'],
      ]);
      expect(json['v'], kWatchProtocol);
      expect(json['rel'], false);
    },
  );

  test('Packen: 16 Bit mit Vorzeichen je Hälfte, immer eine 32-Bit-Zahl', () {
    for (final (hi, lo) in [
      (0, 0),
      (1, -1),
      (-1, 1),
      (32767, -32768),
      (-32768, 32767),
      (-300, 450),
    ]) {
      final v = watchPack(hi, lo);
      expect(watchUnpack(v), (hi, lo));
      expect(
        v,
        inInclusiveRange(-0x80000000, 0x7fffffff),
        reason: 'sonst käme es in Kotlin als Long an',
      );
    }
    expect(watchPack(1, 300), 65836, reason: 'wie PhoneRoute.pack auf der Uhr');
    expect(watchPack(-1, 300), -65236);
  });

  test('ein Schritt über 16 Bit bekommt Zwischenpunkte auf der Geraden', () {
    // 100 km gerade nach Osten am Äquator: 0.9° sind 90 000 Einheiten zu
    // 1e-5°, in 16 Bit passen 32 767.
    final far = [const LatLng(0, 0), const LatLng(0, 0.9)];
    final route = watchRouteOf(
      far,
      NavSections([_trail(0, 100000, grade: 1)]),
    )!;
    expect(
      route.pointCount,
      4,
      reason: '90 000 Einheiten in drei Schritten zu 30 000',
    );
    for (var i = 1; i < route.pointCount; i++) {
      expect(route.pts[2 * i + 1].abs(), lessThanOrEqualTo(kWatchMaxDelta));
    }
    expect(
      route.pts.skip(2).fold<int>(0, (a, b) => a + b),
      90000,
      reason: 'das Ende bleibt, wo es war',
    );
    expect(route.sec.single.take(2), [
      0,
      3,
    ], reason: 'der Trail reicht über die neuen Punkte');
  });

  test(
    'Kuppen auf gerader Linie: die Uhr zählt dieselben Höhenmeter wie das Handy (#449, 2026-11-05)',
    () {
      // Gerade nach Norden, 2 km, alle 10 m ein Punkt — Douglas-Peucker
      // behielte nur Anfang und Ende. Drei Kuppen zu 60 m, dazwischen Rauschen
      // unter der Hysterese.
      final line = [for (var i = 0; i <= 200; i++) LatLng(i * 0.00009, 0)];
      final ele = [
        for (var i = 0; i <= 200; i++)
          500 +
              60 * math.sin(i / 200 * 3 * math.pi).abs() +
              (i.isEven ? 2.0 : 0.0),
      ];
      final heights = ElevationProfile.of(line, ele)!;
      final route = watchRouteOf(
        line,
        NavSections(const []),
        heights: heights,
      )!;
      final (phone, _) = hysteresisClimb(heights.eleM, kClimbHysteresisM);
      // So zählt die Uhr (`climbAt` in NavRoute.mc): dieselbe Hysterese über
      // die Höhen IHRER Punkte.
      final (watch, _) = hysteresisClimb([
        for (final h in route.ele!) h.toDouble(),
      ], kClimbHysteresisM);
      expect(phone, closeTo(180, 3));
      expect(
        watch,
        closeTo(phone, 3),
        reason: 'Gipfel und Senken bleiben beim Vereinfachen stehen',
      );
      expect(
        route.pointCount,
        lessThan(20),
        reason: 'nur die Wendepunkte kommen dazu, nicht jede Zacke',
      );
    },
  );

  test(
    'die Stücke setzen sich in ihrer Reihenfolge wieder zur Route zusammen',
    () {
      final line = [
        for (var i = 0; i < 700; i++) LatLng(i * 0.0003, i.isEven ? 0 : 0.0003),
      ];
      final heights = ElevationProfile.of(line, [
        for (var i = 0; i < 700; i++) 500.0 + i,
      ])!;
      final route = watchRouteOf(
        line,
        NavSections([_trail(100, 900, grade: 1)]),
        heights: heights,
        maxPoints: 700,
      )!;
      expect(
        route.pointCount,
        700,
        reason: 'jede Ecke ist 30 m weit — nichts zu vereinfachen',
      );
      final parts = route.parts(maxInts: 300);
      expect(parts.length, greaterThan(1));
      final pts = <int>[], ele = <int>[];
      for (final (i, p) in parts.indexed) {
        expect(p['t'], kWatchRoutePart);
        expect(p['id'], route.id);
        expect(p['p'], i);
        expect(p['n'], parts.length);
        final k = (p['pts'] as List).length;
        expect(
          (p['ele'] as List).length,
          (k + 1) ~/ 2,
          reason: 'zwei Höhen je Zahl, wie die Uhr prüft',
        );
        expect(
          k + (p['ele'] as List).length + (i == 0 ? 13 : 0),
          lessThanOrEqualTo(300),
          reason: 'Kopf und Trail zählen im ersten Stück mit',
        );
        for (final key in ['v', 'np', 'o', 'e0', 'sec']) {
          expect(
            p.containsKey(key),
            i == 0,
            reason: 'Kopf und Trails nur im ersten Stück',
          );
        }
        // Ausgepackt wie auf der Uhr: Schritte gegen den Vorgänger, die
        // Höhen je Stück paarweise ab dessen erstem Punkt.
        for (var j = 0; j < k; j++) {
          final (a, b) = watchUnpack((p['pts'] as List<int>)[j]);
          pts.addAll(
            pts.isEmpty ? [...(parts.first['o'] as List<int>)] : [a, b],
          );
          final (eHi, eLo) = watchUnpack((p['ele'] as List<int>)[j ~/ 2]);
          final d = j.isEven ? eHi : eLo;
          ele.add(ele.isEmpty ? parts.first['e0'] as int : ele.last + d);
        }
      }
      expect(pts, route.pts);
      expect(ele, route.ele);
      // Gepackt halb so viele Zahlen wie vorher (drei je Punkt mit Höhen).
      final ints = parts.fold<int>(
        0,
        (n, p) => n + (p['pts'] as List).length + (p['ele'] as List).length,
      );
      expect(ints, lessThanOrEqualTo(route.pointCount * 3 ~/ 2 + parts.length));
    },
  );

  // #659: die Werte des Handys, mit den Stellen der Trails in `sec`.
  test('nv: Stellen in sec, Meter und Höhenmeter bis Ende, Kopf und Ziel', () {
    final line = [
      for (var i = 0; i <= 30; i++) LatLng(i * 0.001, i.isEven ? 0 : 0.0002),
    ];
    final a = _trail(1000, 1500, grade: 1), b = _trail(2200, 2800, grade: 2);
    final route = watchRouteOf(line, NavSections([a, b]), maxPoints: 900)!;
    expect(route.secOf, [a, b]);
    // Profil: 10 m Anstieg je 100 m bis 2 km, dann flach.
    final dist = [for (var m = 0.0; m <= 3300; m += 100) m];
    final ele = [for (final m in dist) 500.0 + (m < 2000 ? m / 10 : 200)];
    Map<String, Object> at(double m) =>
        watchNavValuesOf(route, m, 3300, climbDistM: dist, climbEleM: ele);
    final before = at(400);
    expect(before['id'], route.id);
    expect((before['k'], before['o']), (0, -1));
    expect(before['d'], 600, reason: 'bis zum Kopf des ersten');
    expect(before['c'], 60);
    expect((before['r'], before['g']), (2900, 160));
    final on = at(1200);
    expect((on['k'], on['o'], on['d']), (1, 0, 300), reason: 'Rest des Trails');
    final last = at(3000);
    expect((last['k'], last['o'], last['d'], last['c']), (-1, -1, 300, -1));
    expect(
      watchNavValuesOf(route, 400, 3300)['g'],
      -1,
      reason: 'ohne Profil keine Höhenmeter',
    );
  });

  // #671: Das Budget kommt aus dem „hallo", die Linie nutzt es ganz.
  group('Budget aus dem Speicher der Uhr', () {
    test('das hallo nennt frei, gesamt und die geladenen Punkte', () {
      final free = kWatchReserveBytes + 900 * kWatchPointBytes;
      final h = watchHelloOf({'t': 'hi', 'v': 3, 'm': free, 'tm': 126784});
      expect(h.budget, 900);
      expect(h.totalB, 126784);
      // Eine geladene Route gibt ihre Punkte beim Wechsel frei.
      final loaded = watchHelloOf({
        't': 'hi',
        'v': 3,
        'm': free - 400 * kWatchPointBytes,
        'lp': 400,
      });
      expect(loaded.budget, 900);
      expect(
        watchHelloOf({'t': 'hi', 'v': 3}).budget,
        isNull,
        reason: 'ohne Speicher kein Budget',
      );
      expect(watchBudgetOf(0, 0), kWatchMinPoints);
    });

    // Zickzack mit 8 m Ausschlag: Bei 5 m bliebe jeder Punkt.
    final zigzag = [
      for (var i = 0; i < 5000; i++) LatLng(i * 0.0001, i.isEven ? 0 : 0.0001),
    ];

    test('budget N: genau N Punkte, nicht ein Viertel weniger', () {
      for (final n in [300, 700, 1234]) {
        final route = watchRouteOf(zigzag, NavSections.none, maxPoints: n)!;
        expect(route.pointCount, n, reason: 'Budget $n');
        expect(route.pts.take(2).toList(), [0, 0], reason: 'Anfang bleibt');
        expect(route.cutM, isNull);
      }
    });

    test('nicht genauer als 5 m: eine einfache Linie spart', () {
      final straight = [for (var i = 0; i < 500; i++) LatLng(i * 0.0001, 0)];
      final route = watchRouteOf(straight, NavSections.none, maxPoints: 900)!;
      expect(route.pointCount, 2);
      expect(route.tolM, kWatchSimplifyM);
    });

    test('feste Punkte (Stummel, Höhen-Wendepunkte) bleiben', () {
      final line = [
        for (var i = 0; i < 2000; i++)
          LatLng(i * 0.00005, i.isEven ? 0 : 0.0001),
      ];
      final branches = [
        for (final i in [101, 777, 1503])
          (
            index: i,
            at: line[i],
            end: LatLng(line[i].latitude, line[i].longitude + 0.0003),
          ),
      ];
      final s = watchSimplify(line, {101, 777, 1503}, maxPoints: 50);
      expect(s.kept, containsAll([0, 101, 777, 1503, 1999]));
      expect(s.kept, hasLength(50));
      final route = watchRouteOf(
        line,
        NavSections.none,
        branches: branches,
        maxPoints: 400,
      )!;
      expect(route.br.length ~/ 3, 3, reason: 'jeder Stummel hat seinen Punkt');
      // Die Stummel kosten mit: 3 × 3/4 Punkt.
      expect(route.pointCount, lessThanOrEqualTo(400));
    });

    test('673.8 die Ablage reicht bis zum Ziel', () {
      final line = [
        for (var i = 0; i <= 400; i++)
          LatLng(i * 0.0001, i.isEven ? 0 : 0.0006),
      ];
      const budget = 100;
      final live = WatchWindowPlan(
        line,
        NavSections.none,
      ).base(maxPoints: budget)!;
      expect(live.route.cutM, isNotNull);
      final saved = watchRouteOf(
        line,
        NavSections.none,
        maxPoints: budget,
        allowCut: false,
      )!;
      expect(saved.cutM, isNull);
      expect(saved.pointCount, lessThanOrEqualTo(budget));
      expect(saved.lengthM, closeTo(live.route.lengthM, 1));
    });

    test('über 25 m Abweichung: abgeschnitten, wo es noch passt', () {
      // 5000 Zacken à 11 m: Mit 100 Punkten bliebe nur eine Gerade durch
      // alle Zacken — die Uhr sagte überall „abseits".
      final wide = [
        for (var i = 0; i < 5000; i++)
          LatLng(i * 0.0001, i.isEven ? 0 : 0.0006),
      ];
      final route = watchRouteOf(wide, NavSections.none, maxPoints: 300)!;
      expect(route.cutM, isNotNull);
      expect(route.tolM, lessThanOrEqualTo(kWatchMaxTolM));
      expect(route.pointCount, lessThanOrEqualTo(300));
      // Je Zacke ein Punkt: Etwa 300 von 5000 passen, gut 6 % der Linie.
      final whole = watchRouteOf(wide, NavSections.none, maxPoints: 4000)!;
      expect(
        whole.cutM,
        isNotNull,
        reason: '5000 Zacken auch für 4000 zu viel',
      );
      expect(route.cutM!, lessThan(whole.cutM! * 0.1));
      expect(route.lengthM, closeTo(route.cutM!, 1));
    });
  });

  test(
    'Abschnitte: Grad 0–3 (ab S3 schwarz), Uphill und ohne Grad -1, der Trail hinter dem Ende fehlt',
    () {
      final route = watchRouteOf(
        _line,
        NavSections([
          _trail(0, 36, grade: 5, name: 'A'),
          _trail(36, 72, uphill: true, grade: 1, name: 'B'),
          _trail(72, 110, name: 'Ein sehr langer Name für einen Trail'),
          _trail(110, 110, grade: 0, beyond: true, name: 'Kopf'),
        ]),
      )!;
      expect(route.sec.map((s) => s[2]), [3, -1, -1]);
      expect(route.sec.map((s) => s[3]), [
        'A',
        'B',
        'Ein sehr langer Name fü…',
      ]);
      expect(route.sec.map((s) => [s[0], s[1]]), [
        [0, 1],
        [1, 2],
        [2, 3],
      ]);
      expect(route.ele, isNull, reason: 'ohne Höhen kein `ele`');
      expect(route.toJson().containsKey('ele'), isFalse);
    },
  );

  test('die Kennung hängt nur an den Zahlen der Linie', () {
    final a = watchRouteOf(_line, NavSections.none)!;
    final b = watchRouteOf(_line, NavSections([_trail(0, 50, grade: 1)]))!;
    final c = watchRouteOf(_line.reversed.toList(), NavSections.none)!;
    expect(a.id, b.id);
    expect(a.id, isNot(c.id));
    expect(a.id, matches(RegExp(r'^[0-9a-f]{8}$')));
  });

  test(
    'Bestwerte: nur Zahlen, ohne „War keiner" und ohne unplausible Sprünge',
    () {
      expect(watchBestsOf(AirtimeLog.empty), isNull);
      const w1 = WheelieEvent(
        startUs: 1,
        duration: Duration(seconds: 3),
        lengthM: 18.4,
        maxTiltDeg: 31,
      );
      const w2 = WheelieEvent(
        startUs: 2,
        duration: Duration(seconds: 5),
        lengthM: 40,
        maxTiltDeg: 55,
      );
      const j1 = JumpEvent(
        startUs: 3,
        duration: Duration(milliseconds: 620),
        landingG: 3,
        upright: true,
        plausible: true,
      );
      const j2 = JumpEvent(
        startUs: 4,
        duration: Duration(milliseconds: 1900),
        landingG: 1,
        upright: true,
        plausible: false,
      );
      final log = const AirtimeLog(
        events: [w1, w2, j1, j2],
      ).withAnswer(w2, yes: false);
      expect(watchBestsOf(log), {
        't': kWatchBests,
        'on': 0,
        'jn': 1,
        'ja': 620,
        'wn': 1,
        'wl': 18,
        'wa': 31,
        'sn': 0,
      });
    },
  );

  test('die Antwort der Uhr: nur „gespeichert" mit Kennung', () {
    expect(watchStoredId({'t': 'ok', 'id': 'abc'}), 'abc');
    expect(watchStoredId({'t': 'b', 'id': 'abc'}), isNull);
    expect(watchStoredId('ok'), isNull);
  });

  test(
    'der Schalter steht nur mit verbundener Uhr, auf der unsere App nicht sicher fehlt',
    () {
      expect(WatchStatus.fromChannel({'connect': false}).canShow, isFalse);
      expect(WatchStatus.fromChannel({'connect': true}).canShow, isFalse);
      expect(
        WatchStatus.fromChannel({
          'connect': true,
          'device': 'fēnix 5',
          'app': 'installed',
        }).canShow,
        isTrue,
      );
      expect(
        WatchStatus.fromChannel({
          'connect': true,
          'device': 'fēnix 5',
          'app': 'unknown',
        }).canShow,
        isTrue,
      );
      expect(
        WatchStatus.fromChannel({
          'connect': true,
          'device': 'fēnix 5',
          'app': 'not_installed',
        }).canShow,
        isFalse,
      );
      expect(WatchStatus.fromChannel(null).canShow, isFalse);
    },
  );

  test('iOS: „Uhr verbinden" nur mit Garmin Connect und ohne Uhr (#644)', () {
    // GarminBridge.swift: ohne gewählte (oder erreichbare) Uhr `pick: true`.
    final pick = WatchStatus.fromChannel({'connect': true, 'pick': true});
    expect(pick.canPick, isTrue);
    expect(pick.canShow, isFalse);
    // Ohne Garmin Connect nichts anzubieten; Android sagt nie `pick`.
    expect(
      WatchStatus.fromChannel({'connect': false, 'pick': true}).canPick,
      isFalse,
    );
    expect(WatchStatus.fromChannel({'connect': true}).canPick, isFalse);
    // Mit Uhr steht der Schalter, nicht die Wahl.
    final chosen = WatchStatus.fromChannel({
      'connect': true,
      'pick': true,
      'device': 'fēnix 6S',
      'app': 'installed',
    });
    expect(chosen.canShow, isTrue);
    expect(chosen.canPick, isFalse);
  });

  test(
    'App-Kennung, Kanal und Grenzen stehen gleich in Uhr, Kotlin und Dart',
    () {
      final manifest = File('garmin/manifest.xml').readAsStringSync();
      expect(manifest, contains('id="$kWatchAppId"'));
      final kotlin = File(
        'android/app/src/main/kotlin/de/mcbuchi/trailbuddy/GarminBridge.kt',
      ).readAsStringSync();
      expect(kotlin, contains('"$kGarminChannel"'));
      final app = File('garmin/source/PhoneRoute.mc').readAsStringSync();
      expect(app, contains('PROTOCOL = $kWatchProtocol'));
      expect(manifest, contains('<iq:uses-permission id="Communications"/>'));
    },
  );

  test(
    '#449: „hallo", Frage und Öffnen sprechen Uhr, Kotlin und Dart gleich',
    () {
      (bool, String?, String?, int?, String?) hi(Object m) {
        final h = watchHelloOf(m);
        return (h.hello, h.id, h.bad, h.v, h.ver);
      }

      final watch = File('garmin/source/WatchCore.mc').readAsStringSync();
      expect(watch, contains('"t" => "$kWatchHello"'));
      // Die Fassung der Uhr-App (#500): gebaut aus garmin/VERSION.
      expect(watch, contains('"ver" => TbVersion.VERSION'));
      expect(watch, contains('"$kWatchQuery".equals(t)'));
      // Die Antwort auf „hallo" beim Start (Betreiber 2026-11-06).
      expect(watch, contains('"$kWatchAnnounce".equals(t)'));
      expect(watch, contains('"$kWatchCurrent".equals(t)'));
      expect(watchAnnounceOf('ab12', 2), {'t': 'n', 'np': 2, 'id': 'ab12'});
      expect(watchAnnounceOf(null, 0), {'t': 'n', 'np': 0});
      expect(watchCurrentOf('ab12'), {'t': 'k', 'id': 'ab12'});
      // Navigation beendet, in beide Richtungen.
      expect(watch, contains('"$kWatchEnd".equals(t)'));
      expect(watch, contains('{"t" => "$kWatchEnd", "id" => id}'));
      expect(watchEndOf('ab12'), {'t': 'e', 'id': 'ab12'});
      expect(watchEndedId({'t': 'e', 'id': 'ab12'}), 'ab12');
      expect(watchEndedId({'t': 'e'}), isNull);
      final kotlin = File(
        'android/app/src/main/kotlin/de/mcbuchi/trailbuddy/GarminBridge.kt',
      ).readAsStringSync();
      expect(kotlin, contains('"open" ->'));
      // Kotlin reicht den Namen aus `IQDeviceStatus` weiter, Dart hört auf CONNECTED.
      expect(kotlin, contains('invokeMethod("device", status.name)'));
      final io = File(
        'lib/features/garmin/garmin_bridge_io.dart',
      ).readAsStringSync();
      expect(
        io,
        contains("call.method == 'device' && call.arguments == 'CONNECTED'"),
      );
      expect(watchQuery, {'t': 'q'});
      expect(hi({'t': 'hi', 'id': 'ab12', 'v': 2}), (
        true,
        'ab12',
        null,
        2,
        null,
      ));
      expect(hi({'t': 'hi', 'v': 2}), (true, null, null, 2, null));
      expect(hi({'t': 'hi', 'v': 2, 'bad': 'cd34'}), (
        true,
        null,
        'cd34',
        2,
        null,
      ));
      // Die Fassung der Uhr-App reist mit (#500).
      expect(hi({'t': 'hi', 'v': 2, 'ver': '1.3.0-dev'}), (
        true,
        null,
        null,
        2,
        '1.3.0-dev',
      ));
      expect(watchHelloOf({'t': 'hi', 'v': 2}).rides, isEmpty);
      expect(watchHelloOf({'t': 'hi'}).v, isNull);
      expect(watchHelloOf({'t': 'ok', 'id': 'ab12'}).hello, isFalse);
      expect(watchErrorOf({'t': 'x', 'id': 'ab12', 'c': 'mem'}), (
        id: 'ab12',
        code: kWatchErrMemory,
      ));
      expect(watchErrorOf({'t': 'x', 'id': 'ab12'}), isNull);
      expect(watchErrorWantsSmaller(kWatchErrCrash), isTrue);
      expect(watchErrorWantsSmaller(kWatchErrBad), isFalse);
      // Die Uhr schickt dieselben Zeichen.
      expect(watch, contains('"t" => "$kWatchError"'));
      expect(watch, contains('msg["bad"] = bad'));
      final phoneRoute = File('garmin/source/PhoneRoute.mc').readAsStringSync();
      for (final code in [
        kWatchErrMemory,
        kWatchErrStorage,
        kWatchErrCrash,
        kWatchErrBad,
      ]) {
        expect(phoneRoute, contains('fail("$code")'));
      }
      // Position vom Handy und „habe GPS" von der Uhr — dieselben Zeichen.
      expect(watch, contains('"$kWatchPhonePosition".equals(t)'));
      expect(watch, contains('phoneFix(d["la"], d["lo"])'));
      expect(watch, contains('toPhone({"t" => "$kWatchHasGps"'));
      // Seit #500 meldet die Uhr ihren ersten Fix mit — dieselbe Schreibweise
      // wie die Position des Handys, in 1e-5 Grad.
      expect(watch, contains('"la" => Math.round(lat * 100000.0)'));
      expect(watchPositionOf(const LatLng(47.123456, 11.5)), {
        't': 'p',
        'la': 4712346,
        'lo': 1150000,
      });
      expect(watchHasGps({'t': 'g'}), isTrue);
      expect(watchHasGps({'t': 'ok'}), isFalse);
      expect(
        watchFixOf({'t': 'g', 'la': 4712346, 'lo': 1150000}),
        const LatLng(47.12346, 11.5),
        reason: 'die Uhr sendet 1e-5 Grad, mehr Genauigkeit hat sie nicht',
      );
      expect(
        watchFixOf({'t': 'g'}),
        isNull,
        reason: 'eine alte Uhr-App sagt nur „habe GPS"',
      );
      expect(watchFixOf({'t': 'ok', 'la': 1, 'lo': 2}), isNull);
      expect(
        WatchOpen.fromChannel('PROMPT_SHOWN_ON_DEVICE'),
        WatchOpen.prompted,
      );
      expect(
        WatchOpen.fromChannel('APP_IS_ALREADY_RUNNING'),
        WatchOpen.running,
      );
      expect(
        WatchOpen.fromChannel('APP_IS_NOT_INSTALLED'),
        WatchOpen.notInstalled,
      );
      expect(WatchOpen.fromChannel('TIMEOUT'), WatchOpen.unknown);
    },
  );
}
