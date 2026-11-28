import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

//! Die Route auf der Uhr (Konzept-Garmin 2). Kommt in Stücken
//! ([RouteParts]) mit einem Kopf (`PhoneRoute.headOf`): vom Handy aus dem
//! Speicher der Uhr, die Testroute (G1) als ein Stück aus `route.json` —
//! dieselbe Form, Protokoll 2 (`PhoneRoute`): je Punkt eine gepackte Zahl
//! `(dLat << 16) | dLon` in 1e-5° gegen den Vorgänger, Höhendifferenzen
//! zu zweit in einer Zahl, je Stummel `[Punkt, gepackt(dLat, dLon)]`.
//!
//! Gespeichert wird in Metern um den ersten Punkt (x Ost, y Nord): Für
//! die Abstände, um die es geht, reicht die flache Näherung, und Float
//! spart gegenüber Double die Hälfte.
//!
//! **Speicher** (#449, 2026-11-05): Die Felder `xs/ys/cum/climb` stehen
//! von Anfang an in voller Länge (`np` aus dem Kopf), und [decodeStep]
//! holt die Stücke einzeln — die rohe Route liegt nie ganz im
//! Arbeitsspeicher, nur ein Stück. Vorher lagen rohe Daten und Felder
//! kurz zusammen; ab 3000 Punkten hieß das „Out of Memory" beim Laden.
//! Passt ein Stück nicht (fehlt, falsche Form, mehr oder weniger Punkte als
//! `np`), steht [failed] — die App nimmt dann die Testroute, statt
//! abzustürzen.
//!
//! Die fēnix 5 bricht jedes Ereignis nach 120 000 Bytecode-Schritten ab
//! (Watchdog, `simulator.json`). Deshalb dekodiert [decodeStep] in
//! Häppchen, und Zeichnen und Suche gehen über Blöcke zu [BLOCK] Punkten
//! mit ihrer Hülle: Was weit weg liegt, kostet einen Vergleich je Block.
class NavRoute {
    //! Meter je Grad Breite (Kugel mit 6371 km, wie `geo.dart`).
    static const K_LAT = 111194.9;
    static const HEADING_LOOK_M = 50.0;
    static const ARRIVE_M = 30.0;
    static const CLIMB_HYSTERESIS_M = 10.0;
    static const BLOCK = 32;

    var id as String;
    var relative as Boolean;
    var lat0 as Double = 0.0d;
    var lon0 as Double = 0.0d;
    var kLon as Float = K_LAT;
    var xs as Array<Float>;
    var ys as Array<Float>;
    var cum as Array<Float>;
    //! Bis zu jedem Punkt gestiegene Höhenmeter (Hysterese 10 m wie
    //! `kClimbHysteresisM`); null ohne Höhen.
    var climb as Array<Float>? = null;
    //! Hülle je Block: Punkte b·BLOCK … b·BLOCK+BLOCK.
    var bMinX as Array<Float> = [] as Array<Float>;
    var bMaxX as Array<Float> = [] as Array<Float>;
    var bMinY as Array<Float> = [] as Array<Float>;
    var bMaxY as Array<Float> = [] as Array<Float>;
    //! Die Abzweigungen: Punkt der Route und Ende des Stummels in Metern.
    var brAt as Array<Number> = [] as Array<Number>;
    var brX as Array<Float> = [] as Array<Float>;
    var brY as Array<Float> = [] as Array<Float>;
    var secFrom as Array<Number> = [] as Array<Number>;
    var secTo as Array<Number> = [] as Array<Number>;
    var secGrade as Array<Number> = [] as Array<Number>;
    var secName as Array<String> = [] as Array<String>;
    var lengthM as Float = 0.0;
    var isLoop as Boolean = false;
    var progressive as Boolean = false;
    var lastRefinement as Number = -1;
    hidden var _base as Array?;
    hidden var _detail as Array<RefinedInterval> = [] as Array<RefinedInterval>;
    hidden var _dropAnchor as Number = 0;
    hidden var _totalClimb as Float? = null;
    hidden var _startClimb as Float = 0.0;

    //! Ein Stück passte nicht: Die Route ist unbrauchbar (nie [isReady]).
    var failed as Boolean = false;

    // Stand des Dekodierens: Phase 0 Punkte samt Höhen und Stummeln, 2
    // Blöcke, 3 fertig.
    hidden var _parts as RouteParts?;
    hidden var _part as Array?;
    hidden var _k as Number = 0;
    hidden var _j as Number = 0;
    hidden var _hasEle as Boolean = false;
    hidden var _h as Number = 0;
    hidden var _phase as Number = 0;
    hidden var _i as Number = 0;
    hidden var _dLat as Number = 0;
    hidden var _dLon as Number = 0;
    hidden var _gain as Float = 0.0;
    hidden var _ref as Float = 0.0;
    hidden var _extreme as Float = 0.0;
    hidden var _dir as Number = 0;

    //! Legt die Route an: [head] wie `PhoneRoute.headOf` (`[np, lat0, lon0,
    //! mitHöhen, e0, sec]`, geprüft), [parts] die Stücke. Fertig ist sie erst,
    //! wenn [decodeStep] true liefert (oder gleich mit [decoded]).
    function initialize(routeId as String, rel as Boolean, head as Array, parts as RouteParts) {
        id = routeId;
        relative = rel;
        var n = head[0] as Number;
        if (head.size() == 9 && head[6] instanceof Number) {
            progressive = true;
            lengthM = (head[6] as Number).toFloat();
            if (head[7] instanceof Number && (head[7] as Number) > 0) {
                _totalClimb = (head[7] as Number).toFloat();
            }
            if (head[8] instanceof Number) { _startClimb = (head[8] as Number).toFloat(); }
        }
        lat0 = (head[1] as Number).toDouble() / 100000.0d;
        lon0 = (head[2] as Number).toDouble() / 100000.0d;
        kLon = (K_LAT * Math.cos(Math.toRadians(lat0))).toFloat();
        xs = new Array<Float>[n];
        ys = new Array<Float>[n];
        cum = new Array<Float>[n];
        _hasEle = head[3] == true;
        _h = head[4] as Number;
        if (_hasEle) {
            climb = new Array<Float>[n];
        }
        var sec = head[5] as Array<Array>;
        for (var i = 0; i < sec.size(); i++) {
            var s = sec[i];
            secFrom.add(s[0] as Number);
            secTo.add(s[1] as Number);
            secGrade.add(s[2] as Number);
            secName.add(s[3] as String);
        }
        _parts = parts;
    }

    //! Aus einem Dictionary in der Form von `route.json` (ein Stück): die
    //! Testroute und die Tests. Passt es nicht, eine Route, die gleich
    //! [failed] ist.
    static function fromDict(d as Dictionary) as NavRoute {
        var head = PhoneRoute.headOf(d);
        var part = PhoneRoute.partOf(d);
        var id = d["id"] instanceof String ? d["id"] as String : "-";
        if (head == null || part == null) {
            var r = new NavRoute(id, false, [2, 0, 0, false, 0, []], new RouteParts(null, [], 0));
            r.failed = true;
            return r;
        }
        return new NavRoute(id, d["rel"] == true, head, new RouteParts(null, [part], 1));
    }

    //! Für Tests und kleine Routen: alles in einem Zug.
    static function decoded(d as Dictionary) as NavRoute {
        var r = fromDict(d);
        while (!r.decodeStep(100000)) {}
        return r;
    }

    function isReady() as Boolean {
        return _phase >= 3 && !failed;
    }

    //! Wie weit das Dekodieren ist, 0…1.
    function progress() as Float {
        var n = xs.size().toFloat();
        if (_phase >= 3) { return 1.0; }
        return ((_phase == 0 ? 0 : n) + _i) / (2 * n);
    }

    //! Dekodiert bis zu [budget] Punkte; true, wenn fertig (oder [failed]).
    function decodeStep(budget as Number) as Boolean {
        if (failed) { return true; }
        var n = xs.size();
        if (_phase == 0) {
            var done = 0;
            while (done < budget && _i < n) {
                var part = _part;
                if (part == null) {
                    part = (_parts as RouteParts).get(_k);
                    if (!partFits(part)) { return fail(); }
                    _part = part;
                    _j = 0;
                }
                var p = part as Array;
                var pts = p[0] as Array<Number>;
                var ele = p[1] as Array<Number>;
                var am = p[3] as Array<Number>;
                var m = pts.size();
                var j = _j;
                var i = _i;
                while (j < m && i < n && done < budget) {
                    var v = pts[j];
                    // Ausgepackt wie PhoneRoute.unpackHi/Lo, hier ohne Aufruf.
                    var hi = (v >> 16) & 0xFFFF;
                    var lo = v & 0xFFFF;
                    _dLat += hi >= 0x8000 ? hi - 0x10000 : hi;
                    _dLon += lo >= 0x8000 ? lo - 0x10000 : lo;
                    var x = _dLon * kLon / 100000.0;
                    var y = _dLat * K_LAT / 100000.0;
                    xs[i] = x;
                    ys[i] = y;
                    if (progressive) {
                        cum[i] = am[j].toFloat();
                    } else if (i == 0) {
                        cum[0] = 0.0;
                    } else {
                        var dx = x - xs[i - 1];
                        var dy = y - ys[i - 1];
                        cum[i] = cum[i - 1] + Math.sqrt(dx * dx + dy * dy).toFloat();
                    }
                    if (_hasEle) {
                        var e = ele[j / 2];
                        var d = j % 2 == 0 ? (e >> 16) & 0xFFFF : e & 0xFFFF;
                        _h += d >= 0x8000 ? d - 0x10000 : d;
                        climbAt(_h.toFloat(), i);
                    }
                    j++;
                    i++;
                    done++;
                }
                _j = j;
                _i = i;
                if (j < m) {
                    // Mehr Punkte im Stück als `np`: Die Route passt nicht.
                    if (i >= n) { return fail(); }
                    return false;
                }
                // Das Stück ist durch: seine Stummel, dann das nächste.
                branchesOf(p[2] as Array<Number>, i);
                _part = null;
                _k++;
            }
            if (_i < n) { return false; }
            if (_k != (_parts as RouteParts).size()) { return fail(); }
            _parts = null;
            if (!progressive) { lengthM = cum[n - 1]; }
            var ex = xs[n - 1];
            var ey = ys[n - 1];
            isLoop = Math.sqrt(ex * ex + ey * ey) <= ARRIVE_M;
            _phase = 2;
            _i = 0;
            return false;
        }
        if (_phase == 2) {
            var end = _i + budget;
            var i = _i;
            for (; i < n - 1 && i < end; i += BLOCK) {
                addBlock(xs, ys, i, bMinX, bMaxX, bMinY, bMaxY);
            }
            _i = i;
            if (_i < n - 1) { return false; }
            _phase = 3;
        }
        return true;
    }

    //! Hat [p] die Form `[pts, ele, br]`, mit Höhen für jeden Punkt, wenn
    //! der Kopf welche ankündigt? Die Zahlen selbst prüfte `PhoneRoute`
    //! beim Empfang (die Testroute schreibt das Werkzeug).
    hidden function partFits(p as Array?) as Boolean {
        if (p == null || p.size() != 4) { return false; }
        var pts = p[0];
        var ele = p[1];
        if (!(pts instanceof Array) || pts.size() == 0 || !(ele instanceof Array) || !(p[2] instanceof Array)) {
            return false;
        }
        if (progressive && (!(p[3] instanceof Array) || !PhoneRoute.validMeters(p[3] as Array, pts.size()))) {
            return false;
        }
        return !_hasEle || ele.size() >= (pts.size() + 1) / 2;
    }

    //! Die Stummel eines Stücks: nur an schon dekodierten Punkten (`< n`).
    hidden function branchesOf(br as Array<Number>, n as Number) as Void {
        for (var k = 0; k + 1 < br.size(); k += 2) {
            var at = br[k];
            if (at < 0 || at >= n) { continue; }
            var v = br[k + 1];
            brAt.add(at);
            brX.add(xs[at] + PhoneRoute.unpackLo(v) * kLon / 100000.0);
            brY.add(ys[at] + PhoneRoute.unpackHi(v) * K_LAT / 100000.0);
        }
    }

    hidden function fail() as Boolean {
        failed = true;
        _parts = null;
        _part = null;
        return true;
    }

    //! Ein Schritt der Hysterese von `hysteresisClimb` (height_tiles.dart);
    //! der laufende Anstieg zählt schon mit, damit die Zahl nie springt.
    hidden function climbAt(h as Float, i as Number) as Void {
        if (i == 0) {
            _ref = h;
            _extreme = h;
            (climb as Array<Float>)[0] = 0.0;
            return;
        }
        var t = CLIMB_HYSTERESIS_M;
        if (_dir == 0) {
            if (h - _ref >= t) {
                _dir = 1;
                _extreme = h;
            } else if (_ref - h >= t) {
                _dir = -1;
                _extreme = h;
            }
        } else if (_dir == 1) {
            if (h > _extreme) {
                _extreme = h;
            } else if (_extreme - h >= t) {
                _gain += _extreme - _ref;
                _ref = _extreme;
                _dir = -1;
                _extreme = h;
            }
        } else {
            if (h < _extreme) {
                _extreme = h;
            } else if (h - _extreme >= t) {
                _ref = _extreme;
                _dir = 1;
                _extreme = h;
            }
        }
        (climb as Array<Float>)[i] = _gain + (_dir == 1 ? _extreme - _ref : 0.0);
    }

    //! Ein Fenster ändert die Zeichnung und Projektion gemeinsam. Die
    //! ursprünglichen Anker und ihre Meter bleiben über alle Updates fest.
    function refine(d as Dictionary, freeMemory as Number) as String? {
        if (!progressive || !isReady()) { return "bad"; }
        var k = d["k"];
        if (!(k instanceof Number) || k < 0) { return "bad"; }
        if (k <= lastRefinement) { return null; }
        // Das Handy wartet auf das ACK, bevor es das nächste Stück schickt.
        if (k != lastRefinement + 1) { return "bad"; }
        var b = _base;
        if (b == null) {
            b = [xs, ys, cum, climb, brAt, brX, brY, secFrom, secTo, bMinX, bMaxX, bMinY, bMaxY];
        }
        var bx = b[0] as Array<Float>;
        var by = b[1] as Array<Float>;
        var bm = b[2] as Array<Float>;
        var a = d["a"];
        var z = d["z"];
        var cut = d["drop"];
        if (cut == null) { cut = _dropAnchor; }
        if (!(a instanceof Number) || !(z instanceof Number) || a < 0 || a > z || z >= bx.size()
                || !(cut instanceof Number) || cut < _dropAnchor || cut >= bx.size()
                || (a != z && cut > a)) { return "bad"; }
        var p = d["pts"];
        var m = d["am"];
        var br = d["br"];
        if (br == null) { br = [] as Array<Number>; }
        if (!(p instanceof Array) || !(m instanceof Array) || !(br instanceof Array)
                || p.size() + m.size() + br.size() > PhoneRoute.MAX_LIVE_INTS
                || !PhoneRoute.numbers(p) || !PhoneRoute.validMeters(m, p.size())
                || br.size() % 2 != 0 || !PhoneRoute.numbers(br)) { return "bad"; }
        if (a == z) {
            if (p.size() != 0 || br.size() != 0) { return "bad"; }
        } else if (p.size() < 2 || p[0] != 0 || m[0] != bm[a] || m[m.size() - 1] != bm[z]) {
            return "bad";
        }
        for (var j = 0; j < br.size(); j += 2) {
            if (br[j] < 0 || br[j] >= p.size()) { return "bad"; }
        }
        var next = [] as Array<RefinedInterval>;
        var n = bx.size();
        var branchCount = (b[4] as Array).size() + br.size() / 2;
        for (var j = 0; j < _detail.size(); j++) {
            var old = _detail[j];
            if (old.z <= cut || (a <= old.a && old.z <= z)) { continue; }
            if (a < old.z && old.a < z && a != z) { return "bad"; }
            next.add(old);
            n += old.extra();
            branchCount += old.br.size() / 2;
        }
        var needed = 5000 + 24 * (n + (a == z ? 0 : p.size() - (z - a + 1)))
            + 20 * p.size() + 24 * branchCount;
        if (a == z && next.size() == 0) {
            // Ohne Feinstücke genügt ein Zeigertausch, auch bei knapper
            // Reserve. Die Basis samt Hüllen ist bereits dekodiert.
            xs = bx;
            ys = by;
            cum = bm;
            climb = b[3] as Array<Float>?;
            brAt = b[4] as Array<Number>;
            brX = b[5] as Array<Float>;
            brY = b[6] as Array<Float>;
            secFrom = b[7] as Array<Number>;
            secTo = b[8] as Array<Number>;
            bMinX = b[9] as Array<Float>;
            bMaxX = b[10] as Array<Float>;
            bMinY = b[11] as Array<Float>;
            bMaxY = b[12] as Array<Float>;
            _base = null;
            _detail = next;
            _dropAnchor = cut;
            lastRefinement = k;
            return null;
        }
        if (freeMemory < needed) { return "mem"; }
        if (a != z) {
            var piece = new RefinedInterval(a, z, p as Array<Number>, m as Array<Number>, br as Array<Number>,
                bx[a], by[a], kLon);
            // Vergleiche gepackte Gitterpunkte, nicht Float-Meter.
            if (Math.round((piece.x[p.size() - 1] - bx[z]) * 100000.0 / kLon) != 0
                    || Math.round((piece.y[p.size() - 1] - by[z]) * 100000.0 / K_LAT) != 0) {
                return "bad";
            }
            piece.x[p.size() - 1] = bx[z];
            piece.y[p.size() - 1] = by[z];
            var i = 0;
            while (i < next.size() && next[i].a < a) { i++; }
            next.add(piece);
            for (var j = next.size() - 1; j > i; j--) { next[j] = next[j - 1]; }
            next[i] = piece;
            n += piece.extra();
        }
        installDetail(b, next, n);
        _base = b;
        _detail = next;
        _dropAnchor = cut;
        lastRefinement = k;
        return null;
    }

    //! Erzeugt genau eine nutzbare Linie. Das Ende eines Stücks wird erst
    //! beim nächsten Abschnitt geschrieben; benachbarte Stücke teilen so
    //! denselben Anker, und ein Stummel des groben Stücks bleibt nie doppelt.
    hidden function installDetail(b as Array, detail as Array<RefinedInterval>, n as Number) as Void {
        var baseX = b[0] as Array<Float>;
        var baseY = b[1] as Array<Float>;
        var baseM = b[2] as Array<Float>;
        var baseC = b[3] as Array<Float>?;
        var nx = new Array<Float>[n];
        var ny = new Array<Float>[n];
        var nm = new Array<Float>[n];
        var nc = baseC == null ? null : new Array<Float>[n];
        var map = new Array<Number>[baseX.size()];
        var covered = new Array<Boolean>[baseX.size()];
        var nbAt = [] as Array<Number>;
        var nbX = [] as Array<Float>;
        var nbY = [] as Array<Float>;
        var i = 0;
        var start = 0;
        for (var j = 0; j < detail.size(); j++) {
            var part = detail[j];
            while (start < part.a) {
                nx[i] = baseX[start];
                ny[i] = baseY[start];
                nm[i] = baseM[start];
                if (nc != null && baseC != null) { nc[i] = baseC[start]; }
                map[start] = i;
                start++;
                i++;
            }
            var pAt = i;
            var baseAt = part.a;
            for (var t = 0; t < part.m.size() - 1; t++) {
                var m = part.m[t].toFloat();
                nx[i] = part.x[t];
                ny[i] = part.y[t];
                nm[i] = m;
                while (baseAt < part.z && baseM[baseAt] <= m) {
                    covered[baseAt] = true;
                    map[baseAt] = i;
                    baseAt++;
                }
                if (baseC != null && nc != null) {
                    var left = baseAt > part.a ? baseAt - 1 : part.a;
                    var span = baseM[baseAt] - baseM[left];
                    nc[i] = span <= 0 ? baseC[left]
                        : baseC[left] + (baseC[baseAt] - baseC[left]) * (m - baseM[left]) / span;
                }
                i++;
            }
            // Ein Zwischenanker kann in feineren Geometrien fehlen.
            while (baseAt < part.z) {
                covered[baseAt] = true;
                map[baseAt] = i;
                baseAt++;
            }
            covered[part.z] = true;
            for (var t = 0; t < part.br.size(); t += 2) {
                var k = part.br[t];
                var v = part.br[t + 1];
                nbAt.add(pAt + k);
                nbX.add(part.x[k] + PhoneRoute.unpackLo(v) * kLon / 100000.0);
                nbY.add(part.y[k] + PhoneRoute.unpackHi(v) * K_LAT / 100000.0);
            }
            start = part.z;
        }
        while (start < baseX.size()) {
            nx[i] = baseX[start];
            ny[i] = baseY[start];
            nm[i] = baseM[start];
            if (nc != null && baseC != null) { nc[i] = baseC[start]; }
            map[start] = i;
            start++;
            i++;
        }
        var oldBr = b[4] as Array<Number>;
        for (var j = 0; j < oldBr.size(); j++) {
            var at = oldBr[j];
            if (covered[at] == true) { continue; }
            nbAt.add(map[at]);
            nbX.add((b[5] as Array<Float>)[j]);
            nbY.add((b[6] as Array<Float>)[j]);
        }
        var minX = [] as Array<Float>;
        var maxX = [] as Array<Float>;
        var minY = [] as Array<Float>;
        var maxY = [] as Array<Float>;
        for (var j = 0; j < n - 1; j += BLOCK) {
            addBlock(nx, ny, j, minX, maxX, minY, maxY);
        }
        var from = b[7] as Array<Number>;
        var to = b[8] as Array<Number>;
        var nf = [] as Array<Number>;
        var nt = [] as Array<Number>;
        for (var j = 0; j < from.size(); j++) {
            nf.add(map[from[j]]);
            nt.add(map[to[j]]);
        }
        xs = nx;
        ys = ny;
        cum = nm;
        climb = nc;
        bMinX = minX;
        bMaxX = maxX;
        bMinY = minY;
        bMaxY = maxY;
        brAt = nbAt;
        brX = nbX;
        brY = nbY;
        secFrom = nf;
        secTo = nt;
    }

    hidden function addBlock(x as Array<Float>, y as Array<Float>, i as Number,
            minXs as Array<Float>, maxXs as Array<Float>, minYs as Array<Float>, maxYs as Array<Float>) as Void {
        var n = x.size() - 1;
        var last = i + BLOCK < n ? i + BLOCK : n;
        var minX = x[i];
        var maxX = minX;
        var minY = y[i];
        var maxY = minY;
        for (var k = i + 1; k <= last; k++) {
            var px = x[k];
            var py = y[k];
            if (px < minX) { minX = px; } else if (px > maxX) { maxX = px; }
            if (py < minY) { minY = py; } else if (py > maxY) { maxY = py; }
        }
        minXs.add(minX);
        maxXs.add(maxX);
        minYs.add(minY);
        maxYs.add(maxY);
    }

    function coverageEnd() as Float {
        return cum[cum.size() - 1];
    }

    function blockCount() as Number {
        return bMinX.size();
    }

    //! Quadrat der kleinsten Entfernung von (px, py) zur Hülle des Blocks.
    function blockDist2(b as Number, px as Float, py as Float) as Float {
        var dx = bMinX[b] - px;
        if (dx < 0) { dx = px - bMaxX[b]; if (dx < 0) { dx = 0.0; } }
        var dy = bMinY[b] - py;
        if (dy < 0) { dy = py - bMaxY[b]; if (dy < 0) { dy = 0.0; } }
        return dx * dx + dy * dy;
    }

    function size() as Number {
        return xs.size();
    }

    //! Verankert eine Testroute (rel) an der ersten Position: Ab da ist
    //! sie eine Route wie jede andere.
    function anchor(latDeg as Double, lonDeg as Double) as Void {
        lat0 = latDeg;
        lon0 = lonDeg;
        kLon = (K_LAT * Math.cos(Math.toRadians(lat0))).toFloat();
        relative = false;
    }

    //! Eine GPS-Position in Meter um den ersten Punkt.
    function toLocal(latDeg as Double, lonDeg as Double) as [Float, Float] {
        return [((lonDeg - lon0) * kLon).toFloat(), ((latDeg - lat0) * K_LAT).toFloat()];
    }

    //! Der Index des Abschnitts, in dem [m] liegt (sein Anfang).
    function segmentAt(m as Float) as Number {
        var lo = 0;
        var hi = cum.size() - 2;
        while (lo < hi) {
            var mid = (lo + hi + 1) / 2;
            if (cum[mid] <= m) {
                lo = mid;
            } else {
                hi = mid - 1;
            }
        }
        while (lo < cum.size() - 2 && cum[lo + 1] - cum[lo] <= 0) {
            lo++;
        }
        return lo;
    }

    //! Der Punkt [m] Meter ab Start, auf die Linie geklemmt.
    function pointAt(m as Float) as [Float, Float] {
        var n = xs.size();
        if (m <= cum[0]) { return [xs[0], ys[0]]; }
        if (m >= coverageEnd()) { return [xs[n - 1], ys[n - 1]]; }
        var i = segmentAt(m);
        var seg = cum[i + 1] - cum[i];
        var t = seg <= 0 ? 0.0 : (m - cum[i]) / seg;
        return [xs[i] + (xs[i + 1] - xs[i]) * t, ys[i] + (ys[i + 1] - ys[i]) * t];
    }

    //! Die Richtung der Linie bei [m] in Bogenmaß ab Norden, über 50 m
    //! voraus gemessen (wie `NavRoute.bearingAt` der App).
    function bearingAt(m as Float) as Float {
        var from = m < 0 ? 0.0 : (m > lengthM ? lengthM : m);
        var a = pointAt(from);
        var b = pointAt(from + HEADING_LOOK_M);
        if (from + HEADING_LOOK_M > lengthM) {
            a = pointAt(lengthM - HEADING_LOOK_M);
            b = pointAt(lengthM);
        }
        return Math.atan2(b[0] - a[0], b[1] - a[1]).toFloat();
    }

    //! Höhenmeter bergauf ab [m] bis zum Ende; null ohne Höhen.
    function climbLeft(m as Float) as Float? {
        var c = climb;
        if (c == null) { return null; }
        var total = _totalClimb;
        var left = (total == null ? c[c.size() - 1] : total - _startClimb) - climbProgress(c, m);
        return left < 0 ? 0.0 : left;
    }

    //! Höhenmeter bergauf zwischen [fromM] und [toM]; null ohne Höhen.
    function climbBetween(fromM as Float, toM as Float) as Float? {
        var c = climb;
        if (c == null) { return null; }
        var d = climbProgress(c, toM) - climbProgress(c, fromM);
        return d < 0 ? 0.0 : d;
    }

    hidden function climbProgress(c as Array<Float>, m as Float) as Float {
        var i = segmentAt(m);
        if (!progressive) { return c[i]; }
        if (m <= cum[0]) { return c[0]; }
        if (m >= coverageEnd()) { return c[c.size() - 1]; }
        var span = cum[i + 1] - cum[i];
        return span <= 0 ? c[i] : c[i] + (c[i + 1] - c[i]) * (m - cum[i]) / span;
    }

    //! Der nächste Trail, dessen Kopf voraus liegt; -1 ohne.
    function nextSection(m as Float) as Number {
        var best = -1;
        for (var k = 0; k < secFrom.size(); k++) {
            var head = cum[secFrom[k]];
            if (head > m && (best < 0 || head < cum[secFrom[best]])) { best = k; }
        }
        return best;
    }

    //! Der Trail (Index in sec*), auf dem [m] liegt; -1 dazwischen.
    function sectionAt(m as Float) as Number {
        var i = segmentAt(m);
        for (var k = 0; k < secFrom.size(); k++) {
            if (i >= secFrom[k] && i < secTo[k]) { return k; }
        }
        return -1;
    }
}


//! Feindaten zwischen zwei festen Ankern der Basis, in deren Kartenrahmen.
class RefinedInterval {
    var a as Number;
    var z as Number;
    var x as Array<Float>;
    var y as Array<Float>;
    var m as Array<Number>;
    var br as Array<Number>;

    function initialize(start as Number, end as Number, pts as Array<Number>, meters as Array<Number>,
            branches as Array<Number>, ox as Float, oy as Float, kLon as Float) {
        a = start;
        z = end;
        m = meters;
        br = branches;
        x = new Array<Float>[pts.size()];
        y = new Array<Float>[pts.size()];
        var dx = 0;
        var dy = 0;
        for (var i = 0; i < pts.size(); i++) {
            dx += PhoneRoute.unpackLo(pts[i]);
            dy += PhoneRoute.unpackHi(pts[i]);
            x[i] = ox + dx * kLon / 100000.0;
            y[i] = oy + dy * NavRoute.K_LAT / 100000.0;
        }
    }

    function extra() as Number {
        return m.size() - (z - a + 1);
    }
}
