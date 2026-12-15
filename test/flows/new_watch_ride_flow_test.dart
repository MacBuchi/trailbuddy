// Neue Fahrten von der Uhr (#677): eine Zahl am Reiter „Profil" und an
// „Meine Fahrten", bis die Liste offen war; ein Punkt an der Fahrt, bis die
// App neu startet. Nur im Speicher. Koordinaten erfunden.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trailbuddy/features/garmin/new_watch_rides.dart';
import 'package:trailbuddy/features/rides/ride_track.dart';

import '../fakes/fake_backend.dart';
import '../fakes/fake_rides.dart';
import '../fakes/test_app.dart';

void main() {
  final t0 = DateTime.utc(2026, 11, 28, 9);
  final t1 = DateTime.utc(2026, 11, 27, 9);

  RidePoint pt(DateTime at, int i) => RidePoint(
    lat: 1.0 + i / 1000,
    lng: 2.0,
    at: at.add(Duration(minutes: i)),
    accuracyM: 5,
  );

  Ride ride(String id, DateTime at, {required bool watch}) => Ride(
    id: id,
    startedAt: at,
    endedAt: at.add(const Duration(minutes: 2)),
    points: [pt(at, 0), pt(at, 1), pt(at, 2)],
    imported: watch,
    source: watch ? kRideSourceWatch : null,
  );

  testWidgets('Zahl bis die Liste offen war, Punkt an der neuen Fahrt', (
    tester,
  ) async {
    final backend = FakeBackend();
    final annaId = backend.addUser(username: 'anna').id;
    backend.signInAs(annaId);
    final store = FakeRideStore()..uid = annaId;
    store.rides.addAll([
      ride('neu', t0, watch: true),
      ride('alt', t1, watch: true),
    ]);
    await pumpApp(tester, backend, rideStore: store);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(NavigationBar)),
    );
    expect(find.byKey(const Key('profile-new-rides-badge')), findsNothing);

    // Die Uhr hat eine Fahrt abgelegt (WatchRideInbox).
    container.read(newWatchRidesProvider.notifier).add(t0);
    await settle(tester);
    expect(find.byKey(const Key('profile-new-rides-badge')), findsOneWidget);

    await openTab(tester, 'Profil');
    expect(find.byKey(const ValueKey('profile-rides-badge')), findsOneWidget);
    await tester.tap(find.text('Meine Fahrten'));
    await settle(tester);
    expect(find.byKey(const ValueKey('ride-new-neu')), findsOneWidget);
    // Die ältere Fahrt der Uhr kam nicht in dieser Sitzung.
    expect(find.byKey(const ValueKey('ride-new-alt')), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Neu von der Uhr',
      ),
      findsOneWidget,
    );

    // Offen gesehen: die Zahl geht, der Punkt bleibt.
    expect(container.read(newWatchRidesProvider).unseen, 0);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byKey(const ValueKey('profile-rides-badge')), findsNothing);
    expect(find.byKey(const Key('profile-new-rides-badge')), findsNothing);
    await tester.tap(find.text('Meine Fahrten'));
    await settle(tester);
    expect(find.byKey(const ValueKey('ride-new-neu')), findsOneWidget);

    // Kommt eine an, während die Liste offen ist, gibt es keine Zahl.
    container.read(newWatchRidesProvider.notifier).add(t1);
    await settle(tester);
    expect(find.byKey(const ValueKey('ride-new-alt')), findsOneWidget);
    expect(container.read(newWatchRidesProvider).unseen, 0);
  });

  test('nur im Speicher, dieselbe Fahrt zählt einmal', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final n = c.read(newWatchRidesProvider.notifier);
    n.add(t0);
    n.add(t0.toLocal());
    expect(c.read(newWatchRidesProvider).unseen, 1);
    expect(
      c.read(newWatchRidesProvider).isNew(ride('a', t0, watch: true)),
      isTrue,
    );
    // Eine Fahrt des Handys mit derselben Zeit ist nie „von der Uhr".
    expect(
      c.read(newWatchRidesProvider).isNew(ride('b', t0, watch: false)),
      isFalse,
    );
  });
}
