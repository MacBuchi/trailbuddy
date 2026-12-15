// Die Größe der Ringe nach Anzahl (#645).
import 'package:flutter_test/flutter_test.dart';
import 'package:trailbuddy/features/map/trail_hotspots.dart';

void main() {
  test('ein Trail ist die Tippfläche, ab 50 die Breite einer Zelle', () {
    expect(hotspotSizeFor(1), kHotspotMinSize);
    expect(kHotspotMinSize, 44);
    expect(hotspotSizeFor(kHotspotFullCount), kHotspotMaxSize);
    expect(hotspotSizeFor(500), kHotspotMaxSize);
  });

  test('mehr Trails, größerer Ring — aber nicht linear', () {
    final sizes = [
      for (final n in [1, 2, 5, 10, 25, 50]) hotspotSizeFor(n),
    ];
    for (var i = 1; i < sizes.length; i++) {
      expect(sizes[i], greaterThan(sizes[i - 1]));
    }
    // Der Schritt von 1 auf 2 ist sichtbar (mehr als 3 dp), der von 25 auf
    // 50 kleiner als der von 1 auf 5.
    expect(sizes[1] - sizes[0], greaterThan(3));
    expect(sizes[5] - sizes[4], lessThan(sizes[2] - sizes[0]));
  });
}
