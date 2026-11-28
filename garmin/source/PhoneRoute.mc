import Toybox.Application;
import Toybox.Lang;
import Toybox.System;

//! Die Route vom Handy (Konzept-Garmin 2 und 3, G2). Beim Start und auf
//! die Frage `q` meldet sich die Uhr mit `{t: "hi", v, id, bad}` — `id`
//! ist [currentId] (fehlt ohne Route vom Handy), `bad` eine Route, die die
//! App zweimal abstürzen ließ ([CrashGuard]). Die Route kommt in Stücken
//! (`lib/features/garmin/watch_route.dart`, `WatchRoute.parts`),
//! Protokoll 4 (gepackt seit #449, 2026-11-05; Speicher im „hallo", `nv`, `nn` seit #659/#671/#672):
//!
//!   t    "r"
//!   id   Kennung der Route
//!   p, n Laufnummer und Anzahl der Stücke
//!   v, np, o, e0, sec   der Kopf, nur im ersten Stück: Protokoll, Anzahl
//!        der Punkte, erster Punkt [lat, lon] in 1e-5°, erste Höhe (fehlt
//!        ohne Höhen), die Trails [[von, bis, sGrad, Name], …]
//!   nm, len, hm   Name, Meter und bergauf (Protokoll 3, #672: das
//!        Startmenü nennt die letzte Route damit)
//!   pts  je Punkt `(dLat << 16) | dLon` gegen den Vorgänger ([unpackHi],
//!        [unpackLo]); der erste Punkt der Route gegen `o`
//!   ele  die Höhendifferenzen dazu, zwei je Zahl, oder fehlt
//!   br   die Stummel der Punkte dieses Stücks: [Punkt, gepackt(dLat,
//!        dLon), …] (Punktnummern der ganzen Linie), oder fehlt
//!
//! Jedes Stück geht geprüft sofort in den Speicher der Uhr
//! (`Application.Storage`) — nur `[pts, ele, br]`, nicht die ganze
//! Nachricht — und nicht in den Arbeitsspeicher: Die alte Route läuft
//! weiter, bis die neue ganz da ist. Zwei Fächer „a" und „b": Die neue
//! füllt das Fach, das die laufende nicht belegt; erst wenn alle Stücke da
//! sind, zeigt `cur` darauf. Eine abgebrochene Übertragung lässt die
//! gespeicherte Route also heil. `NavRoute` liest später Stück für Stück
//! ([RouteParts]) — die ganze Route liegt nie roh im Arbeitsspeicher. Nur
//! die Route liegt im Speicher, keine Position, keine Fahrt (A3).
//!
//! Geht etwas schief, steht der Grund in [lastError] ("bad", "mem",
//! "store", "crash"), und die App sagt es dem Handy (`{t: "x", id, c}`).
//! `try/catch` fängt nur `Lang.Exception` (dazu gehört
//! `StorageFullException`) — „Out of Memory", Watchdog und ein Index
//! außerhalb beenden die App ohne Fang. Deshalb wird vorher geprüft.
module PhoneRoute {
    //! Fassung des Protokolls (`kWatchProtocol` in Dart; ein Test der App
    //! liest diese Zeile).
    const PROTOCOL = 4;
    //! Mehr Stücke nimmt die Uhr nicht an (800 Punkte gepackt in Stücken
    //! zu 800 Zahlen: 2; Luft für kleinere Stücke).
    const MAX_PARTS = 30;
    //! Mehr Punkte nimmt die Uhr nicht an (die App schickt höchstens 800,
    //! `kWatchMaxPoints`; schon 1750 passen nicht in den Speicher — die
    //! Grenze hier ist nur ein Riegel gegen Unsinn).
    const MAX_POINTS = 4000;
    //! So viele Zahlen je Stück höchstens: Je Wert nimmt der Speicher
    //! 8 KB, eine Zahl sind ~5 Byte (Handy: 800).
    const MAX_PART_INTS = 1400;
    const MAX_LIVE_INTS = 400;
    //! So viel Arbeitsspeicher muss frei sein, bevor ein Stück in den
    //! Speicher geht: Grundbetrag plus je Zahl — das Ablegen braucht das
    //! Zwei- bis Dreifache des Werts (Forenberichte, im Simulator nicht
    //! nachzustellen).
    const FREE_BASE = 4096;
    const FREE_PER_INT = 16;

    //! So viele Routen liegen höchstens in der Ablage (#515, E3: bis zur
    //! Messung 8.6 drei). Fächer gibt es eins mehr ([SHELF_SLOTS]): Eine
    //! neue Route füllt immer ein freies, und erst wenn sie ganz da ist,
    //! geht die, die sie ersetzt ([take] mit `rp`) — eine halbe Übertragung
    //! lässt die Ablage heil, wie bei der Navigation.
    const SHELF_MAX = 3;
    const SHELF_SLOTS = 4;

    //! Der Grund, warum das letzte [take] nichts nahm, oder null.
    var lastError as String? = null;
    //! Das letzte vollständige [take] ging in die Ablage (`sh`), nicht in
    //! die Navigation — der Kern wechselt dann nicht.
    var lastShelf as Boolean = false;

    //! Die oberen 16 Bit mit Vorzeichen (`watchPack` in Dart). Mit Maske,
    //! damit es nicht darauf ankommt, ob `>>` das Vorzeichen mitnimmt.
    function unpackHi(v as Number) as Number {
        var h = (v >> 16) & 0xFFFF;
        return h >= 0x8000 ? h - 0x10000 : h;
    }

    function unpackLo(v as Number) as Number {
        var l = v & 0xFFFF;
        return l >= 0x8000 ? l - 0x10000 : l;
    }

    //! Gegenstück (für die Tests und den Vorführmodus).
    function pack(hi as Number, lo as Number) as Number {
        return ((hi & 0xFFFF) << 16) | (lo & 0xFFFF);
    }

    //! Ein Stück aus [msg] ablegen. Liefert die Kennung, sobald die Route
    //! vollständig ist (und damit gilt), sonst null — dann steht in
    //! [lastError], ob etwas schiefging (null: Stück angenommen, es fehlen
    //! noch welche).
    function take(msg as Dictionary) as String? {
        lastError = null;
        lastShelf = msg["sh"] == 1;
        var id = msg["id"];
        var p = msg["p"];
        var n = msg["n"];
        if (!(id instanceof String) || !(p instanceof Number) || !(n instanceof Number)
                || n < 1 || n > MAX_PARTS || p < 0 || p >= n) {
            return fail("bad");
        }
        var bad = Storage.getValue("bad");
        if (bad instanceof String && bad.equals(id)) { return fail("crash"); }
        var progressive = msg["w"] == 1;
        if (progressive && !lastShelf && id.equals(currentId())) { return id; }
        if (progressive && (lastShelf || n != 1 || !validBasis(msg))) { return fail("bad"); }
        if (!progressive && msg["am"] != null) { return fail("bad"); }
        var part = partOf(msg);
        // Je Wert nimmt der Speicher nur ~8 KB — die Grenze gilt für
        // Stücke vom Handy, nicht für die Testroute aus der Ressource.
        if (part == null || (part[0] as Array).size() + (part[1] as Array).size()
                + (part[2] as Array).size() > MAX_PART_INTS) {
            return fail("bad");
        }
        if (progressive && msg["e0"] != null && (part[1] as Array).size() == 0) { return fail("bad"); }
        var head = null;
        if (p == 0) {
            head = headOf(msg);
            if (head == null) { return fail("bad"); }
        }
        var slot = freeSlot();
        if (lastShelf) {
            // Liegt sie schon in der Ablage, ist nichts zu tun.
            if (shelfAt(id) >= 0) { return id; }
            slot = shelfSlotFor(id, msg["rp"]);
            if (slot == null) { return fail("full"); }
        }
        // Eine neue Kennung (oder eine andere Länge) beginnt das Fach von vorn.
        // Zeichenketten mit `equals`: `==` vergleicht in Monkey C die Objekte.
        if (!id.equals(Storage.getValue(slot + "id")) || Storage.getValue(slot + "n") != n) {
            clear(slot);
            if (!store(slot + "id", id) || !store(slot + "n", n) || !store(slot + "mask", 0)) {
                clear(slot);
                return fail("store");
            }
        }
        var ints = (part[0] as Array).size() + (part[1] as Array).size() + (part[2] as Array).size()
            + (part[3] as Array).size();
        if (System.getSystemStats().freeMemory < FREE_BASE + FREE_PER_INT * ints) {
            clear(slot);
            return fail("mem");
        }
        if ((head != null && !store(slot + "h", head)) || !store(slot + p, part)
                || (p == 0 && !store(slot + "m", metaOf(msg)))) {
            clear(slot);
            return fail("store");
        }
        var mask = (Storage.getValue(slot + "mask") as Number) | (1 << p);
        if (!store(slot + "mask", mask)) {
            clear(slot);
            return fail("store");
        }
        if (mask != (1 << n) - 1) { return null; }
        if (lastShelf) { return shelve(id, slot); }
        var old = Storage.getValue("cur") as String?;
        if (!store("cur", slot)) {
            clear(slot);
            return fail("store");
        }
        if (old != null) { release(old); }
        return id;
    }

    // --- Die Ablage (#515, E3) ----------------------------------------------
    //
    // „sl" hält je Route `[id, Fach, Name, Meter, bergauf]` — die Liste an
    // der Uhr und das „hallo" brauchen nichts zu dekodieren. Die Stücke
    // liegen in den Fächern „s0" … „s3" wie die der Navigation. Gestartet
    // wird über `cur` ([useShelf]): Die Navigation liest dann aus dem Fach
    // der Ablage, und keine neue Route vom Handy räumt es weg ([release]).

    //! Die Ablage (höchstens [SHELF_MAX] Einträge).
    function shelf() as Array {
        var l = Storage.getValue("sl");
        return l instanceof Array ? l : [];
    }

    //! Die Stelle von [id] in der Ablage, oder -1.
    function shelfAt(id as String?) as Number {
        if (id == null) { return -1; }
        var l = shelf();
        for (var i = 0; i < l.size(); i++) {
            if (id.equals((l[i] as Array)[0])) { return i; }
        }
        return -1;
    }

    //! Liegt in [slot] ein Eintrag der Ablage?
    function listed(slot as String) as Boolean {
        var l = shelf();
        for (var i = 0; i < l.size(); i++) {
            if (slot.equals((l[i] as Array)[1])) { return true; }
        }
        return false;
    }

    //! Das Fach für [id]: das, das sie schon zur Hälfte hält, sonst ein
    //! freies (nicht gelistet, nicht die laufende Route). Ist die Ablage
    //! voll und ersetzt sie nichts ([rp]), null.
    //! Nur das erste Stück trägt `rp` — ein späteres findet sein Fach über
    //! die Kennung, bevor „voll" zählt.
    function shelfSlotFor(id as String, rp as Object?) as String? {
        var cur = Storage.getValue("cur");
        var free = null;
        for (var k = 0; k < SHELF_SLOTS; k++) {
            var s = "s" + k;
            if (listed(s) || s.equals(cur)) { continue; }
            if (id.equals(Storage.getValue(s + "id"))) { return s; }
            if (free == null) { free = s; }
        }
        if (shelf().size() >= SHELF_MAX && shelfAt(rp instanceof String ? rp : null) < 0) { return null; }
        return free;
    }

    //! Was die Liste zeigt, aus dem ersten Stück: `[Name, Meter, bergauf,
    //! ersetzt]`, geprüft (ohne Namen „Route", ohne Ersatz "").
    function metaOf(msg as Dictionary) as Array {
        var nm = msg["nm"];
        var len = msg["len"];
        var hm = msg["hm"];
        var rp = msg["rp"];
        return [nm instanceof String ? nm : "Route", len instanceof Number ? len : 0, hm instanceof Number ? hm : 0,
            rp instanceof String ? rp : ""];
    }

    //! Die Route [id] in [slot] ist ganz da: in die Ablage, und die, die sie
    //! ersetzt (`rp` des ersten Stücks), erst jetzt hinaus.
    function shelve(id as String, slot as String) as String? {
        var m = Storage.getValue(slot + "m");
        if (!(m instanceof Array) || m.size() != 4) { m = ["Route", 0, 0, ""]; }
        var rp = m[3];
        var l = [] as Array;
        var gone = null;
        var old = shelf();
        for (var i = 0; i < old.size(); i++) {
            var e = old[i] as Array;
            if (rp instanceof String && rp.equals(e[0])) {
                gone = e[1];
            } else {
                l.add(e);
            }
        }
        l.add([id, slot, m[0], m[1], m[2]]);
        if (!store("sl", l)) {
            clear(slot);
            return fail("store");
        }
        Storage.deleteValue(slot + "m");
        if (gone != null) { release(gone); }
        return id;
    }

    //! [id] aus der Ablage nehmen (das Handy, ein Absturz, eine Route, die
    //! sich nicht dekodieren ließ). Läuft sie gerade, bleiben ihre Stücke,
    //! bis die nächste kommt.
    function unshelve(id as String?) as Void {
        var k = shelfAt(id);
        if (k < 0) { return; }
        var l = shelf();
        var slot = (l[k] as Array)[1] as String;
        l.remove(l[k]);
        store("sl", l);
        if (!slot.equals(Storage.getValue("cur"))) { clear(slot); }
    }

    //! Route [k] der Ablage starten: `cur` zeigt auf ihr Fach. Liefert ihre
    //! Kennung, oder null.
    function useShelf(k as Number) as String? {
        var l = shelf();
        if (k < 0 || k >= l.size()) { return null; }
        var e = l[k] as Array;
        var slot = e[1] as String;
        var old = Storage.getValue("cur") as String?;
        if (!store("cur", slot)) { return null; }
        if (old != null && !old.equals(slot)) { release(old); }
        return e[0] as String;
    }

    //! Die Ablage fürs Handy (`sh` im „hallo" und als Antwort): je Route
    //! `[id, Name, Meter, bergauf]`.
    function shelfOut() as Array {
        var l = shelf();
        var out = [];
        for (var i = 0; i < l.size(); i++) {
            var e = l[i] as Array;
            out.add([e[0], e[2], e[3], e[4]]);
        }
        return out;
    }

    //! Ein Fach, das die Route nicht mehr braucht: leeren — außer, die
    //! Ablage hält es.
    function release(slot as String) as Void {
        if (!listed(slot)) { clear(slot); }
    }

    function fail(why as String) as Null {
        lastError = why;
        return null;
    }

    //! Ein Wert in den Speicher; false, wenn der ihn nicht nahm.
    function store(key as String, value as Application.PropertyValueType) as Boolean {
        try {
            Storage.setValue(key, value);
        } catch (e instanceof Lang.Exception) {
            return false;
        }
        return true;
    }

    //! Die Zahlen eines Stücks, geprüft: `[pts, ele, br]` (fehlende als
    //! leeres Array), oder null, wenn etwas nicht passt.
    function partOf(msg as Dictionary) as Array? {
        var pts = msg["pts"];
        var ele = msg["ele"];
        var br = msg["br"];
        var am = msg["am"];
        if (!(pts instanceof Array) || pts.size() < 1) { return null; }
        if (ele == null) {
            ele = [] as Array<Number>;
        } else if (!(ele instanceof Array) || ele.size() != (pts.size() + 1) / 2) {
            return null;
        }
        if (br == null) {
            br = [] as Array<Number>;
        } else if (!(br instanceof Array) || br.size() % 2 != 0) {
            return null;
        }
        if (!numbers(pts) || !numbers(ele) || !numbers(br)) { return null; }
        return [pts, ele, br, am instanceof Array ? am : []];
    }

    //! Originalmeter dürfen sich durch Rundung auf ganze Meter wiederholen.
    function validMeters(am as Array, n as Number) as Boolean {
        if (am.size() != n) { return false; }
        var last = 0;
        for (var i = 0; i < n; i++) {
            var m = am[i];
            if (!(m instanceof Number) || m < last) { return false; }
            last = m;
        }
        return true;
    }

    function validBasis(msg as Dictionary) as Boolean {
        var am = msg["am"];
        var pts = msg["pts"];
        var len = msg["len"];
        var br = msg["br"];
        var ele = msg["ele"];
        var sec = msg["sec"];
        if (!(pts instanceof Array) || pts.size() < 2 || pts[0] != 0 || msg["np"] != pts.size()
                || !(am instanceof Array) || !validMeters(am, pts.size())
                || !(len instanceof Number) || am[am.size() - 1] > len) { return false; }
        var ints = pts.size() + am.size();
        if (br instanceof Array) { ints += br.size(); }
        if (ele instanceof Array) { ints += ele.size(); }
        if (sec instanceof Array) { ints += 3 * sec.size(); }
        return ints <= MAX_LIVE_INTS;
    }

    function numbers(a as Array) as Boolean {
        for (var i = 0; i < a.size(); i++) {
            if (!(a[i] instanceof Number)) { return false; }
        }
        return true;
    }

    //! Der Kopf aus dem ersten Stück (oder `route.json`), geprüft:
    //! `[np, lat0, lon0, mitHöhen, e0, sec]`, oder null. Trails außerhalb
    //! der Linie oder in falscher Form fallen still weg — ein `von`
    //! hinter dem Ende hieße in jedem Bild ein Index außerhalb.
    function headOf(msg as Dictionary) as Array? {
        var np = msg["np"];
        var o = msg["o"];
        var e0 = msg["e0"];
        if (!(np instanceof Number) || np < 2 || np > MAX_POINTS) { return null; }
        if (!(o instanceof Array) || o.size() != 2 || !(o[0] instanceof Number) || !(o[1] instanceof Number)) {
            return null;
        }
        if (e0 != null && !(e0 instanceof Number)) { return null; }
        var sec = [] as Array<Array>;
        var raw = msg["sec"];
        if (raw instanceof Array) {
            for (var i = 0; i < raw.size(); i++) {
                var s = raw[i];
                if (s instanceof Array && s.size() >= 4 && s[0] instanceof Number && s[1] instanceof Number
                        && s[2] instanceof Number && s[3] instanceof String
                        && s[0] >= 0 && s[0] < s[1] && s[1] < np) {
                    sec.add([s[0], s[1], s[2], s[3]]);
                }
            }
        }
        return [np, o[0], o[1], e0 != null, e0 == null ? 0 : e0, sec,
            msg["w"] == 1 ? msg["len"] : null, msg["hm"], msg["hc"]];
    }

    //! Die gespeicherte Route, bereit zum Dekodieren (Stück für Stück aus
    //! dem Speicher), oder null. Was nicht lesbar ist — etwa eine Route
    //! aus Protokoll 1 ohne Kopf —, wird weggeräumt, statt Platz zu belegen.
    function route() as NavRoute? {
        var slot = Storage.getValue("cur");
        if (!(slot instanceof String)) { return null; }
        var id = Storage.getValue(slot + "id");
        var n = Storage.getValue(slot + "n");
        var head = Storage.getValue(slot + "h");
        if (!(id instanceof String) || !(n instanceof Number) || !(head instanceof Array) || head.size() != 9) {
            drop();
            return null;
        }
        return new NavRoute(id, false, head, new RouteParts(slot, null, n));
    }

    //! So viele Stücke der Route [id] liegen schon im freien Fach (für
    //! „Route kommt · 1/2" im Lader).
    function received(id as String) as Number {
        var slot = freeSlot();
        if (!id.equals(Storage.getValue(slot + "id"))) { return 0; }
        var mask = Storage.getValue(slot + "mask");
        var k = 0;
        if (mask instanceof Number) {
            for (var m = mask; m != 0; m = m >> 1) { k += m & 1; }
        }
        return k;
    }

    //! Die Kennung der gespeicherten Route, oder null (für „hallo").
    function currentId() as String? {
        var slot = Storage.getValue("cur");
        if (!(slot instanceof String)) { return null; }
        var id = Storage.getValue(slot + "id");
        return id instanceof String ? id : null;
    }

    //! Name, Meter und bergauf der gespeicherten Route (Protokoll 3: jeder
    //! Kopf trägt `nm`, `len`, `hm`) fürs Startmenü (#672), oder null.
    function currentMeta() as Array? {
        var slot = Storage.getValue("cur");
        if (!(slot instanceof String)) { return null; }
        var l = shelf();
        for (var i = 0; i < l.size(); i++) {
            var e = l[i] as Array;
            if (slot.equals(e[1])) { return [e[2], e[3], e[4]]; }
        }
        var m = Storage.getValue(slot + "m");
        return m instanceof Array && m.size() >= 3 ? m : null;
    }

    //! Die gespeicherte Route verwerfen (sie ließ die App abstürzen, sie
    //! endet, sie wurde abgelehnt). Eine Route der Ablage bleibt dort —
    //! dafür nimmt [unshelve] sie heraus.
    function drop() as Void {
        var slot = Storage.getValue("cur") as String?;
        Storage.deleteValue("cur");
        if (slot != null) { release(slot); }
    }

    function freeSlot() as String {
        return "a".equals(Storage.getValue("cur")) ? "b" : "a";
    }

    function clear(slot as String) as Void {
        var n = Storage.getValue(slot + "n");
        if (n instanceof Number) {
            for (var p = 0; p < n && p < MAX_PARTS; p++) { Storage.deleteValue(slot + p); }
        }
        Storage.deleteValue(slot + "id");
        Storage.deleteValue(slot + "n");
        Storage.deleteValue(slot + "mask");
        Storage.deleteValue(slot + "h");
        Storage.deleteValue(slot + "m");
    }
}

//! Die Stücke einer Route für [NavRoute]: aus dem Speicher der Uhr (Fach
//! [slot]) oder, für die Testroute und die Tests, aus einer Liste. Immer
//! nur ein Stück zugleich im Arbeitsspeicher.
class RouteParts {
    hidden var _slot as String?;
    hidden var _list as Array<Array>?;
    hidden var _n as Number;

    function initialize(slot as String?, list as Array<Array>?, n as Number) {
        _slot = slot;
        _list = list;
        _n = n;
    }

    function size() as Number {
        return _n;
    }

    //! Stück [k] als `[pts, ele, br]`, oder null.
    function get(k as Number) as Array? {
        if (k < 0 || k >= _n) { return null; }
        var l = _list;
        if (l != null) { return l[k]; }
        var v = Storage.getValue((_slot as String) + k);
        return v instanceof Array ? v : null;
    }
}

//! Kein Absturz zweimal mit derselben Route (#449, 2026-11-05). Solange
//! eine Route neu ist — sie kommt gerade an, oder sie lädt und läuft noch
//! keine [CALM_MS] —, steht ihre Kennung unter „risk"; `onStop` und die
//! ruhige Minute löschen sie. Steht sie beim nächsten Start noch, endete
//! der Lauf nicht sauber. Beim [LIMIT]. Mal mit derselben Route wird sie
//! verworfen und als `bad` gemerkt: Die Uhr nimmt sie nicht mehr, „hallo"
//! nennt sie, und das Handy schickt sie mit halb so vielen Punkten.
module CrashGuard {
    const LIMIT = 2;
    const CALM_MS = 60000;

    //! Beim Start, vor dem Laden der Route.
    function atStart() as Void {
        var risk = Storage.getValue("risk");
        Storage.deleteValue("risk");
        if (!(risk instanceof String)) {
            // Der letzte Lauf endete sauber: Frühere Abstürze zählen nicht mehr.
            Storage.deleteValue("crashId");
            Storage.deleteValue("crashN");
            return;
        }
        var n = Storage.getValue("crashN");
        var c = risk.equals(Storage.getValue("crashId")) && n instanceof Number ? n + 1 : 1;
        if (c < LIMIT) {
            PhoneRoute.store("crashId", risk);
            PhoneRoute.store("crashN", c);
            return;
        }
        PhoneRoute.store("bad", risk);
        Storage.deleteValue("crashId");
        Storage.deleteValue("crashN");
        // Auch aus der Ablage (#515): sonst stürzte sie beim nächsten Start
        // aus dem Menü wieder ab.
        PhoneRoute.unshelve(risk);
        if (risk.equals(PhoneRoute.currentId())) { PhoneRoute.drop(); }
    }

    //! Die Route [id] ist neu (kommt an oder lädt).
    function risk(id as String) as Void {
        if (!id.equals(Storage.getValue("risk"))) { PhoneRoute.store("risk", id); }
    }

    //! Sauber beendet, oder eine Minute ruhig gelaufen.
    function calm() as Void {
        Storage.deleteValue("risk");
    }

    //! Die verworfene Route, oder null (für „hallo").
    function bad() as String? {
        var b = Storage.getValue("bad");
        return b instanceof String ? b : null;
    }
}
