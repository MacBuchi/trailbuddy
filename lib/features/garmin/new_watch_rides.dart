// Fahrten der Uhr, die in DIESER Sitzung ankamen (#677): ein Punkt an der
// Fahrt in „Meine Fahrten", eine Zahl an „Profil" und an der Zeile „Meine
// Fahrten" — wie eine Nachricht eines Buddys. Nur im Speicher: Nach einem
// Neustart ist nichts mehr neu (Betreiber im Feedback, 2026-11-28).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../rides/ride_track.dart';

/// Was neu ist: die Startzeiten der neuen Fahrten (UTC — die Kennung der
/// Ablage hängt an ihr, `rideIdFor`) und wie viele davon noch niemand in
/// der Liste gesehen hat.
class NewWatchRides {
  const NewWatchRides({this.starts = const {}, this.unseen = 0});

  final Set<DateTime> starts;

  /// Die Zahl an „Profil" und „Meine Fahrten"; null, sobald die Liste
  /// offen war. Der Punkt an der Fahrt bleibt bis zum Neustart.
  final int unseen;

  bool isNew(Ride ride) =>
      ride.fromWatch && starts.contains(ride.startedAt.toUtc());
}

class NewWatchRidesNotifier extends Notifier<NewWatchRides> {
  @override
  NewWatchRides build() => const NewWatchRides();

  /// Eine Fahrt der Uhr wurde abgelegt (`WatchRideInbox`).
  void add(DateTime startedAt) {
    final start = startedAt.toUtc();
    if (state.starts.contains(start)) return;
    state = NewWatchRides(
      starts: {...state.starts, start},
      unseen: state.unseen + 1,
    );
  }

  /// „Meine Fahrten" ist offen: die Zahl geht, die Punkte bleiben.
  void seen() {
    if (state.unseen == 0) return;
    state = NewWatchRides(starts: state.starts);
  }
}

final newWatchRidesProvider =
    NotifierProvider<NewWatchRidesNotifier, NewWatchRides>(
      NewWatchRidesNotifier.new,
    );
