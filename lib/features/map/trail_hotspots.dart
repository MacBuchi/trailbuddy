import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../core/app_colors.dart';
import '../../core/app_theme.dart';
import '../../l10n/l10n.dart';
import '../../models/trail.dart';
import 'map_view/map_hit_test.dart' show kMercatorMaxLat;
import 'map_view/map_view.dart';

const kTrailDetailZoom = 12.0;
const _cellSize = 64.0;

/// Der kleinste Ring (ein Trail): die Tippfläche von 44 dp.
const kHotspotMinSize = 44.0;

/// Der größte Ring, erreicht ab [kHotspotFullCount] Trails — so breit wie
/// eine Zelle des Rasters, damit sich Nachbarn nicht überdecken.
const kHotspotMaxSize = _cellSize;
const kHotspotFullCount = 50;

/// Der Durchmesser eines Rings mit [count] Trails (#645): logarithmisch,
/// damit 2 gegen 1 sichtbar ist und 200 gegen 50 die Karte nicht zudeckt.
double hotspotSizeFor(int count) {
  if (count <= 1) return kHotspotMinSize;
  final t = math.log(count) / math.log(kHotspotFullCount);
  return (kHotspotMinSize + (kHotspotMaxSize - kHotspotMinSize) * t).clamp(
    kHotspotMinSize,
    kHotspotMaxSize,
  );
}

class TrailHotspot {
  const TrailHotspot(this.center, this.counts, this.count);

  final LatLng center;
  // S0 to S5, followed by trails without a grade. The ring combines S3–S5.
  final List<int> counts;
  final int count;

  List<int> get ringCounts => [
    ...counts.take(3),
    counts[3] + counts[4] + counts[5],
    counts[6],
  ];
}

/// A world-anchored grid in 256-pixel Web Mercator zoom levels. Camera
/// movement within a zoom band can reuse the same markers and hit targets.
class TrailHotspotCache {
  List<Trail>? _trails;
  int? _zoom;
  List<MapViewMarker> _markers = const [];

  List<MapViewMarker> markers(List<Trail> trails, double zoom) {
    final band = zoom.floor();
    if (_zoom == band && listEquals(_trails, trails)) return _markers;
    _zoom = band;
    _trails = trails;
    final cellsAcross = (256 ~/ _cellSize) * (1 << band.clamp(0, 19));
    final counts = <(int, int), List<int>>{};
    final centers = <(int, int), LatLng>{};
    for (final trail in trails) {
      if (trail.pending || trail.points.length < 2) continue;
      final start = trail.start;
      final lat = start.latitude.clamp(-kMercatorMaxLat, kMercatorMaxLat);
      final sin = math.sin(lat * math.pi / 180);
      final x = (start.longitude + 180) / 360 * cellsAcross;
      final y =
          (0.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi)) * cellsAcross;
      final cell = (x.floor(), y.floor());
      final grades = counts.putIfAbsent(cell, () => List.filled(7, 0));
      grades[trail.grade?.clamp(0, 5) ?? 6]++;
      centers.putIfAbsent(cell, () => start);
    }
    return _markers = [
      for (final MapEntry(key: cell, value: grades) in counts.entries)
        _marker(cell, cellsAcross, grades, centers[cell]!),
    ];
  }
}

MapViewMarker _marker(
  (int, int) cell,
  int cellsAcross,
  List<int> counts,
  LatLng focus,
) {
  final (x, y) = cell;
  final mercator = math.pi * (1 - 2 * (y + 0.5) / cellsAcross);
  final point = LatLng(
    (2 * math.atan(math.exp(mercator)) - math.pi / 2) * 180 / math.pi,
    (x + 0.5) / cellsAcross * 360 - 180,
  );
  final hotspot = TrailHotspot(
    focus,
    List.unmodifiable(counts),
    counts.fold(0, (total, count) => total + count),
  );
  final size = hotspotSizeFor(hotspot.count);
  return MapViewMarker(
    key: ValueKey(('trail-hotspot', cellsAcross, cell)),
    point: point,
    width: size,
    height: size,
    hitValue: hotspot,
    child: _HotspotBadge(hotspot),
  );
}

class _HotspotBadge extends StatelessWidget {
  const _HotspotBadge(this.hotspot);

  final TrailHotspot hotspot;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: context.l10n.trailHotspotCount(hotspot.count),
      excludeSemantics: true,
      child: CustomPaint(
        painter: _Ring(hotspot),
        child: Center(
          child: SizedBox(
            // Die Lime-Mitte hat den Ring abgezogen (9 dp je Seite).
            width: hotspotSizeFor(hotspot.count) - 16,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${hotspot.count}',
                style: AppFonts.numbers(
                  const TextStyle(
                    color: AppColors.onBrand,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.hotspot);

  final TrailHotspot hotspot;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final paint = Paint()..color = AppColors.light.surface;
    canvas.drawCircle(center, radius, paint);
    paint.color = AppColors.light.brandMark;
    canvas.drawCircle(center, radius - 1.5, paint);
    paint.color = AppColors.light.surface;
    canvas.drawCircle(center, radius - 3, paint);
    paint.color = AppColors.brand;
    canvas.drawCircle(center, radius - 9, paint);
    final arc = Rect.fromCircle(center: center, radius: radius - 5.5);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    final counts = hotspot.ringCounts;
    final segmented = counts.where((count) => count > 0).length > 1;
    var angle = -math.pi / 2;
    for (var i = 0; i < counts.length; i++) {
      final sweep = 2 * math.pi * counts[i] / hotspot.count;
      if (sweep == 0) continue;
      paint.color = AppColors.mapGrades.of(i == 4 ? null : i);
      final gap = segmented ? math.min(0.05, sweep / 3) : 0.0;
      canvas.drawArc(arc, angle + gap / 2, sweep - gap, false, paint);
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(_Ring oldDelegate) => hotspot != oldDelegate.hotspot;
}
