import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Test;

//! Der Ablauf der Uhr als Ereignis-Skripte (#508, Prüfleiter S2): Tasten,
//! Menüs, Fristen und Nachrichten gegen [WatchCore] mit einem erfundenen
//! Wirt. Die Uhr des Tests springt, statt zu warten. Alle Fixe liegen
//! erfunden am Äquator.

//! Der Wirt im Test: merkt sich, was der Ablauf tut.
(:test)
class FakeHost {
    var t as Number = 1000;
    var link as Boolean = false;
    var sent as Array<Dictionary>;
    var kinds as Array<Number>;
    var menus as Array<Symbol>;
    var buzz as Number = 0;
    var longBuzz as Number = 0;
    var exited as Boolean = false;
    var gpsOn as Boolean = false;
    var paceMs as Number = 0;
    //! Freier Speicher, wie ihn [freeMemory] meldet.
    var mem as Number = 100000;
    //! Die Route ohne eine vom Handy; null = freie Fahrt (Store-Bau).
    var fallbackDict as Dictionary?;

    function initialize() {
        sent = [] as Array<Dictionary>;
        kinds = [] as Array<Number>;
        menus = [] as Array<Symbol>;
        fallbackDict = TestRoutes.straight();
    }

    function now() as Number { return t; }
    function pace(ms as Number) as Void { paceMs = ms; }
    function connected() as Boolean { return link; }
    function freeMemory() as Number { return mem; }
    function send(msg as Dictionary, kind as Number) as Void {
        sent.add(msg);
        kinds.add(kind);
    }
    function vibrate(long as Boolean) as Void {
        if (long) { longBuzz++; } else { buzz++; }
    }
    function menu(kind as Symbol) as Void { menus.add(kind); }
    function hasTestRoute() as Boolean { return fallbackDict != null; }
    function exit() as Void { exited = true; }
    function gps(on as Boolean, free as Boolean) as Void { gpsOn = on; }
    function fallback() as NavRoute? {
        var d = fallbackDict;
        return d == null ? null : NavRoute.fromDict(d);
    }
    function newView(c as WatchCore) as NavView { return new NavView(c.route, c.stats, c.log); }
    function compass() as Float? { return null; }

    //! Die Arten der gesendeten Nachrichten, zusammen: "hi,rs,rp".
    function types() as String {
        var s = "";
        for (var i = 0; i < sent.size(); i++) { s += (i > 0 ? "," : "") + sent[i]["t"]; }
        return s;
    }

    //! Die letzte gesendete Nachricht der Art [t].
    function last(t as String) as Dictionary? {
        for (var i = sent.size() - 1; i >= 0; i--) {
            if (t.equals(sent[i]["t"])) { return sent[i]; }
        }
        return null;
    }

    function lastMenu() as Symbol? {
        return menus.size() == 0 ? null : menus[menus.size() - 1];
    }
}

(:test)
module TestCore {
//! Ein frischer Ablauf mit leerem Speicher, gestartet.
function fresh(h as FakeHost) as WatchCore {
    TestRoutes.wipe();
    TestRoutes.wipeRides();
    var c = new WatchCore(h);
    c.start();
    return c;
}

//! Die Uhr um [ms] vorstellen, im Takt von 250 ms.
function run(c as WatchCore, h as FakeHost, ms as Number) as Void {
    for (var e = 0; e < ms; e += 250) {
        h.t += 250;
        c.tick();
    }
}

//! Ohne Handy gestartet, die Route ist geladen (wie nach dem Laden der
//! Testroute); danach ist das Handy da.
function loaded(h as FakeHost) as WatchCore {
    var c = fresh(h);
    // Ohne Handy das Startmenü (#672): die letzte Route, hier die Testroute.
    Test.assert(c.wait == WatchCore.WAIT_MENU);
    c.startChoice(:last);
    h.menus = [] as Array<Symbol>;
    run(c, h, 500);
    Test.assert(c.route.isReady() && !c.loading && c.wait == 0);
    h.link = true;
    return c;
}

//! Fix [i] einer erfundenen Fahrt nach Norden (55 m je Fix, alle 5 s).
function fix(c as WatchCore, h as FakeHost, i as Number) as Void {
    h.t += 5000;
    c.ownFix(i * 0.0005d, 0.001d, Position.QUALITY_GOOD, null, 5.0, 400.0 + i, null, null, 1000000 + i * 5);
}

function fixes(c as WatchCore, h as FakeHost, from as Number, to as Number) as Void {
    for (var i = from; i < to; i++) { fix(c, h, i); }
}

//! Eine neue Linie [id] vom Handy, ganz (zwei Stücke).
function newLine(c as WatchCore, id as String) as Void {
    var msgs = TestRoutes.parts(TestRoutes.v2(id, false, [0, 0, 0, 300, 0, 300, 0, 300], null, null, null), 2);
    for (var i = 0; i < msgs.size(); i++) { c.handle(msgs[i]); }
}

function done() as Void {
    TestRoutes.wipe();
    TestRoutes.wipeRides();
    Application.Storage.deleteValue("wf");
}

//! Eine erfundene Fahrt aus [n] Stücken wartet (7 = drei Nachrichten zu 3 Stücken, #666).
function longRide(n as Number) as Void {
    for (var k = 0; k < n; k++) {
        Application.Storage.setValue(RideLog.key("lang", k), [k * 3000, 100, 1000000 + k * 300, 4000, 0, 50 << 16, 5 << 16]);
    }
    RideLog.enqueue("lang", n, n * 2);
}

//! Die Teile `p` der gesendeten Nachrichten `w`, zusammen: "0,1,1,2".
function parts(h as FakeHost) as String {
    var s = "";
    for (var i = 0; i < h.sent.size(); i++) {
        if ("w".equals(h.sent[i]["t"])) { s += (s.length() > 0 ? "," : "") + h.sent[i]["p"]; }
    }
    return s;
}

//! Eine Route [id] für die Ablage (#515), zwei Stücke; [rp] ersetzt eine,
//! [upto] Stücke gehen (2 = alle).
function shelfLine(c as WatchCore, id as String, rp as String?, upto as Number) as Void {
    var msgs = TestRoutes.parts(TestRoutes.v2(id, false, [0, 0, 0, 300, 0, 300, 0, 300], null, null, null), 2);
    var m0 = msgs[0];
    m0["sh"] = 1;
    m0["nm"] = "Runde " + id;
    m0["len"] = 12340;
    m0["hm"] = 450;
    if (rp != null) { m0["rp"] = rp; }
    msgs[1]["sh"] = 1;
    for (var i = 0; i < upto && i < msgs.size(); i++) { c.handle(msgs[i]); }
}

//! Die Kennungen der Ablage, zusammen: "A,B".
function shelfIds() as String {
    var l = PhoneRoute.shelf();
    var s = "";
    for (var i = 0; i < l.size(); i++) { s += (i > 0 ? "," : "") + (l[i] as Array)[0]; }
    return s;
}
}

//! 489.1: START beginnt die Aufzeichnung, erst dann zählen die Zahlen; das
//! Handy hört `rs`.
(:test)
function coreStartBeginsRecording(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    Test.assert(!c.stats.counting);
    TestCore.fixes(c, h, 0, 3);
    Test.assertEqual(c.log.state(), RideLog.IDLE);
    Test.assert(!c.stats.counting);
    c.startKey();
    Test.assertEqual(c.log.state(), RideLog.RECORDING);
    Test.assert(c.stats.counting);
    Test.assert(h.last("rs") != null);
    Test.assertEqual(h.buzz, 1);
    TestCore.done();
    return true;
}

//! 489.2: LAP vor dem ersten Fix setzt keine Marke und fragt nichts.
(:test)
function coreLapWaitsForGps(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    c.backKey();
    Test.assert(!c.log.trailOpen());
    Test.assertEqual(h.menus.size(), 0);
    Test.assertEqual(h.buzz, 1); // nur START
    TestCore.done();
    return true;
}

//! 489.3 und 489.4: LAP markiert Beginn und Ende, dann das Menü; Behalten
//! lässt das Paar stehen und sagt es dem Handy (`rt`), Verwerfen nimmt
//! genau das letzte Paar.
(:test)
function coreLapMarksTrail(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    TestCore.fixes(c, h, 0, 10);
    c.backKey();
    Test.assert(c.log.trailOpen());
    Test.assertEqual(h.menus.size(), 0);
    TestCore.fixes(c, h, 10, 20);
    c.backKey();
    Test.assert(!c.log.trailOpen());
    Test.assert(h.lastMenu() == :trail);
    c.trailChoice(false);
    Test.assert(c.log.lastTrail() == null);
    Test.assert(h.last("rt") == null);
    TestCore.fixes(c, h, 20, 30);
    c.backKey();
    TestCore.fixes(c, h, 30, 40);
    c.backKey();
    c.trailChoice(true);
    Test.assert(c.log.lastTrail() != null);
    Test.assert(h.last("rt") != null);
    TestCore.done();
    return true;
}

//! 489.5: START in der Aufzeichnung hält an und zeigt das Menü (`rp`);
//! Weiter zeichnet und zählt wieder (`rr`); ZURÜCK in der Pause zeigt das
//! Menü noch einmal, statt eine Marke zu setzen.
(:test)
function corePauseAndResume(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    TestCore.fixes(c, h, 0, 5);
    c.startKey();
    Test.assertEqual(c.log.state(), RideLog.PAUSED);
    Test.assert(!c.stats.counting);
    Test.assert(h.lastMenu() == :pause);
    Test.assert(h.last("rp") != null);
    c.backKey();
    Test.assertEqual(h.menus.size(), 2);
    Test.assert(h.lastMenu() == :pause);
    Test.assert(!c.log.trailOpen());
    c.pauseChoice(:resume);
    Test.assertEqual(c.log.state(), RideLog.RECORDING);
    Test.assert(c.stats.counting);
    Test.assert(h.last("rr") != null);
    TestCore.done();
    return true;
}

//! 489.6: Verwerfen in der Pause fragt erst; Nein lässt die Fahrt
//! angehalten stehen, Ja verwirft sie — sie liegt nicht in der
//! Warteschlange, das Handy hört `re` mit k false.
(:test)
function corePauseDiscard(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    TestCore.fixes(c, h, 0, 30);
    c.startKey();
    c.pauseChoice(:discard);
    Test.assert(h.lastMenu() == :discard);
    // „Fahrt verwerfen?" Nein: nichts geschieht.
    Test.assertEqual(c.log.state(), RideLog.PAUSED);
    Test.assert(!c.closing);
    Test.assertEqual(RideLog.queue().size(), 0);
    // Ja.
    c.discardRide();
    Test.assert(c.closing);
    Test.assertEqual(RideLog.queue().size(), 0);
    var re = h.last("re");
    Test.assert(re != null && re["k"] == false);
    TestCore.done();
    return true;
}

//! 489.6, Gegenstück: Speichern in der Pause legt die Fahrt in die
//! Warteschlange, und ohne Handy-Navigation geht sie gleich hinüber.
(:test)
function corePauseSave(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    TestCore.fixes(c, h, 0, 30);
    c.startKey();
    c.pauseChoice(:save);
    Test.assert(c.closing);
    Test.assertEqual(RideLog.queue().size(), 1);
    var re = h.last("re");
    Test.assert(re != null && re["k"] == true);
    Test.assert(h.last("w") != null);
    TestCore.done();
    return true;
}

//! 501.1 und 501.4: Eine neue Linie während der Fahrt fragt; wer nichts
//! tut, nimmt sie nach ASK_MS, vorher bleibt die alte.
(:test)
function coreAsksThenTakesAfterDeadline(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.newLine(c, "neu");
    Test.assert("neu".equals(c.pendingId));
    Test.assert(c.ui.asking());
    Test.assertEqual(h.buzz, 1);
    Test.assert(h.last("ok") != null);
    TestCore.run(c, h, WatchCore.ASK_MS - 500);
    Test.assert("t".equals(c.route.id));
    while (c.pendingId != null) { TestCore.run(c, h, 250); }
    Test.assert("neu".equals(c.route.id));
    // Im Takt des Wechsels wird noch nicht dekodiert: Die alte Ansicht hält
    // bis zum nächsten die alte Route (sonst Out of Memory, 2026-11-11).
    Test.assert(c.loading && c.route.progress() == 0.0);
    TestCore.run(c, h, 500);
    Test.assert(c.route.isReady());
    Test.assert(h.gpsOn);
    TestCore.done();
    return true;
}

//! 671.1: Das hallo nennt den Speicher — frei, gesamt und die Punkte der
//! geladenen Route (die gibt sie beim Wechsel frei).
(:test)
function coreHelloCarriesMemory(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.handle({"t" => "q"});
    var hi = h.last("hi") as Dictionary;
    Test.assert(hi["m"] instanceof Number && (hi["m"] as Number) > 0);
    Test.assert(hi["tm"] instanceof Number && (hi["tm"] as Number) >= (hi["m"] as Number));
    Test.assertEqual(hi["lp"], c.route.size());
    Test.assertEqual(hi["v"], PhoneRoute.PROTOCOL);
    TestCore.done();
    return true;
}

//! 673.7: Das Detailstück verändert die Linie unter dem Fahrer. Tracker,
//! Fahrt und der Stand in Originalmetern gehören weiter zur selben Fahrt.
(:test)
function refinementKeepsRiderProgress(logger as Logger) as Boolean {
    var h = new FakeHost();
    h.link = true;
    var c = TestCore.fresh(h);
    c.handle({"t" => "r", "id" => "w", "v" => PhoneRoute.PROTOCOL, "w" => 1, "p" => 0, "n" => 1,
        "np" => 3, "o" => [0, 100], "pts" => [0, PhoneRoute.pack(600, 0), PhoneRoute.pack(600, 0)],
        "am" => [0, 750, 1500], "len" => 1500, "e0" => 400, "ele" => [20, PhoneRoute.pack(40, 0)],
        "sec" => [[1, 2, 1, "Trail"]]});
    TestCore.run(c, h, 1000);
    Test.assertEqual((h.last("ok") as Dictionary)["id"], "w");
    TestCore.fix(c, h, 9);
    var tracker = c.tracker;
    var stats = c.stats;
    var progress = tracker.alongM();
    Test.assert(progress > 500.0);
    var remainingClimb = c.route.climbLeft(progress);
    var d = {"t" => "f", "id" => "w", "k" => 0, "a" => 0, "z" => 1,
        "pts" => [0, PhoneRoute.pack(300, 8), PhoneRoute.pack(300, -8)],
        "am" => [0, 375, 750]} as Dictionary;
    c.handle(d);
    Test.assertEqual((h.last("fa") as Dictionary)["k"], 0);
    Test.assert(c.tracker == tracker && c.stats == stats);
    Test.assertEqual(tracker.alongM(), progress);
    var after = c.route.climbLeft(progress) as Float;
    var before = remainingClimb as Float;
    Test.assert(after > before - 0.1 && after < before + 0.1);
    Test.assertEqual(c.route.secFrom[0], 2);
    Test.assertEqual(c.route.cum[2], 750.0);
    Test.assertEqual(c.route.lengthM, 1500.0);
    TestCore.done();
    return true;
}

//! 659.1: Die Werte des Handys gelten, solange sie frisch sind und der
//! eigene Stand denselben Abschnitt nennt; die Meter laufen mit.
(:test)
function corePhoneValuesWhileFresh(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    // Vor dem Trail (Kopf bei ~333 m): nächster Kopf 0, auf keinem Trail.
    var nv = {"t" => "nv", "id" => "t", "k" => 0, "o" => -1, "d" => 300, "c" => 15, "r" => 1000, "g" => 40};
    c.handle(nv);
    h.t += 1000;
    c.ownFix(0.0d, 0.001d, Position.QUALITY_GOOD, null, 5.0, 400.0, null, null, 1000000);
    var v = c.ui.phoneVals as Array;
    // 111 m gefahren seit dem Empfang: 300 − 111 bis zum Kopf.
    Test.assert((v[2] as Float) > 185.0 && (v[2] as Float) < 193.0);
    Test.assertEqual(v[3], 15);
    Test.assertEqual(v[5], 40);
    // Ein anderer Abschnitt (das Handy sieht schon den Trail): eigene Werte.
    c.handle({"t" => "nv", "id" => "t", "k" => -1, "o" => 0, "d" => 300, "c" => 0, "r" => 600, "g" => 20});
    c.ownFix(0.0d, 0.001d, Position.QUALITY_GOOD, null, 5.0, 400.0, null, null, 1000001);
    Test.assert(c.ui.phoneVals == null);
    // Eine andere Route zählt nicht.
    nv["id"] = "andere";
    c.handle(nv);
    c.ownFix(0.0d, 0.001d, Position.QUALITY_GOOD, null, 5.0, 400.0, null, null, 1000002);
    Test.assert(c.ui.phoneVals == null);
    // Passend, dann 31 s nichts Neues: die Uhr rechnet selbst.
    nv["id"] = "t";
    c.handle(nv);
    c.ownFix(0.0d, 0.001d, Position.QUALITY_GOOD, null, 5.0, 400.0, null, null, 1000003);
    Test.assert(c.ui.phoneVals != null);
    h.t += 31000;
    c.ownFix(0.0d, 0.001d, Position.QUALITY_GOOD, null, 5.0, 400.0, null, null, 1000040);
    Test.assert(c.ui.phoneVals == null);
    TestCore.done();
    return true;
}

//! 672.1–672.3: Das Startmenü steht, bevor eine Route lädt — ohne Handy,
//! nach nn, nach der Frist; eine Route vom Handy nimmt es weg.
(:test)
function coreStartMenuChoices(logger as Logger) as Boolean {
    // Ohne Handy: das Menü, nichts geladen; ZURÜCK/Freie Fahrt fährt frei.
    var h = new FakeHost();
    var c = TestCore.fresh(h);
    Test.assert(c.wait == WatchCore.WAIT_MENU && h.lastMenu() == :start);
    Test.assert("-".equals(c.route.id));
    c.startChoice(:free);
    TestCore.run(c, h, 500);
    Test.assert(c.free && c.wait == 0 && h.gpsOn);
    // Nichts zur Wahl (Store-Bau, keine Route, keine Ablage): gleich frei.
    h = new FakeHost();
    h.fallbackDict = null;
    c = TestCore.fresh(h);
    Test.assert(c.free && c.wait == 0 && h.lastMenu() == null);
    // Mit Handy: nn statt 8 s Warten.
    h = new FakeHost();
    h.link = true;
    c = TestCore.fresh(h);
    Test.assert(c.wait == WatchCore.WAIT_ANSWER);
    c.handle({"t" => "nn"});
    Test.assert(c.wait == WatchCore.WAIT_MENU && h.lastMenu() == :start);
    // Die Navigation beginnt doch: das Menü geht, der Lader zählt.
    c.handle({"t" => "n", "id" => "neu", "np" => 2});
    Test.assert(c.wait == WatchCore.WAIT_ROUTE && h.lastMenu() == :close);
    // Ohne Antwort: nach der Frist das Menü, nicht still die alte Route.
    h = new FakeHost();
    h.link = true;
    c = TestCore.fresh(h);
    TestCore.run(c, h, WatchCore.ANSWER_MS + 500);
    Test.assert(c.wait == WatchCore.WAIT_MENU && h.lastMenu() == :start);
    // Eine ganze Route, während das Menü steht: still genommen, ohne Frage.
    TestCore.newLine(c, "neu");
    Test.assert(!c.ui.asking());
    TestCore.run(c, h, 1000);
    Test.assert("neu".equals(c.route.id) && c.route.isReady() && c.wait == 0);
    Test.assert(h.lastMenu() == :close);
    TestCore.done();
    return true;
}

//! Eine spätere Antwort über die bereits gespeicherte passende Route
//! schließt das Startmenü und der Handy-Fix gilt bis zum eigenen GPS.
(:test)
function coreCurrentClosesExpiredStartMenu(logger as Logger) as Boolean {
    var h = new FakeHost();
    TestCore.done();
    var msgs = TestRoutes.parts(TestRoutes.v2("aktuell", false, [0, 100, 300, 0, 300, 0], null, null, null), 2);
    for (var i = 0; i < msgs.size(); i++) { PhoneRoute.take(msgs[i]); }
    h.link = true;
    var c = new WatchCore(h);
    c.start();
    TestCore.run(c, h, WatchCore.ANSWER_MS + 500);
    Test.assert(h.lastMenu() == :start && c.wait == WatchCore.WAIT_MENU);
    c.handle({"t" => "k", "id" => "aktuell"});
    TestCore.run(c, h, 500);
    Test.assert(h.lastMenu() == :close && c.wait == 0 && c.route.isReady());
    Test.assert("aktuell".equals(c.route.id));
    c.handle({"t" => "p", "la" => 400, "lo" => 100});
    Test.assert(c.tracker.alongM() > 400.0 && h.last("g") == null);
    TestCore.fix(c, h, 10);
    var own = c.tracker.alongM();
    Test.assert(own > 500.0 && h.last("g") != null);
    c.handle({"t" => "p", "la" => 200, "lo" => 100});
    Test.assertEqual(c.tracker.alongM(), own);
    TestCore.done();
    return true;
}

//! 513.1: START heißt bei der Frage ja (#513, E2) — die neue Linie kommt
//! gleich, nicht erst nach der Frist, und START beginnt dabei KEINE
//! Aufzeichnung.
(:test)
function coreStartTakesNewLine(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.newLine(c, "neu");
    Test.assert(c.asking());
    c.startKey();
    Test.assert(!c.asking() && !c.ui.asking());
    Test.assertEqual(c.log.state(), RideLog.IDLE);
    Test.assert(h.last("rs") == null);
    TestCore.run(c, h, 250);
    Test.assert("neu".equals(c.route.id));
    TestCore.run(c, h, 500);
    Test.assert(c.route.isReady());
    Test.assertEqual(c.log.state(), RideLog.IDLE);
    TestCore.done();
    return true;
}

//! 501.3: ZURÜCK heißt nein — die alte Linie bleibt, die neue liegt nicht
//! im Speicher, und es fragt nicht nach dem Beenden.
(:test)
function coreBackDeclinesNewLine(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.newLine(c, "neu");
    c.backKey();
    Test.assert(c.pendingId == null && c.swapAt == 0);
    Test.assert(PhoneRoute.currentId() == null);
    Test.assertEqual(h.menus.size(), 0);
    TestCore.run(c, h, WatchCore.ASK_MS + 1000);
    Test.assert("t".equals(c.route.id));
    Test.assertEqual(c.log.state(), RideLog.IDLE);
    TestCore.done();
    return true;
}

//! 513.2: Die erste Frage nach dem Update sagt groß „START = JA", die
//! nächste nicht mehr.
(:test)
function coreAskHintOnce(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    Application.Storage.deleteValue("askSeen");
    TestCore.newLine(c, "neu");
    Test.assert(c.ui.askBig());
    c.backKey();
    TestCore.newLine(c, "neu2");
    Test.assert(c.asking());
    Test.assert(!c.ui.askBig());
    Application.Storage.deleteValue("askSeen");
    TestCore.done();
    return true;
}

//! 513.3: Langes HOCH öffnet das Aktionsmenü — nicht, solange eine Frage
//! steht (die Frage bleibt), und nicht im Lader.
(:test)
function coreMenuKeyOpensActions(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.menuKey();
    Test.assert(h.lastMenu() == :action);
    TestCore.newLine(c, "neu");
    c.menuKey();
    Test.assertEqual(h.menus.size(), 1);
    Test.assert(c.asking());
    c.actionChoice(:zoom);
    Test.assert(h.lastMenu() == :zoom);
    c.actionChoice(2);
    Test.assertEqual(c.ui.zoomMode(), 2);
    Test.assertEqual(c.ui.zoom(), 2);
    c.actionChoice(NavView.ZOOM_AUTO);
    Test.assertEqual(c.ui.zoomMode(), NavView.ZOOM_AUTO);
    TestCore.done();
    return true;
}

//! 513.4: Im Aktionsmenü steht nur, was gerade geht: mit Route Zoom und
//! „Route beenden", in der freien Fahrt nur Zoom.
(:test)
function coreActionsOnlyWhatWorks(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    var a = c.actions();
    Test.assertEqual(a.size(), 2);
    Test.assert(a[0] == :zoom && a[1] == :endRoute);
    h = new FakeHost();
    h.fallbackDict = null;
    c = TestCore.fresh(h);
    TestCore.run(c, h, 250);
    Test.assert(c.free);
    a = c.actions();
    Test.assertEqual(a.size(), 1);
    Test.assert(a[0] == :zoom);
    TestCore.done();
    return true;
}

//! 513.5: „Route beenden" — die Navigation endet (das Handy hört `e`, die
//! gespeicherte Route ist weg), die Aufzeichnung läuft weiter, die Uhr
//! fährt frei, und Strecke und Zeit bleiben.
(:test)
function coreEndRouteKeepsRecording(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.newLine(c, "neu");
    c.startKey();
    TestCore.run(c, h, 1000);
    Test.assert("neu".equals(c.route.id) && c.route.isReady());
    c.startKey();
    Test.assertEqual(c.log.state(), RideLog.RECORDING);
    TestCore.fixes(c, h, 0, 6);
    var km = c.stats.distanceM;
    Test.assert(km > 100.0);
    c.actionChoice(:endRoute);
    Test.assert(c.free && !c.closing);
    Test.assertEqual(c.log.state(), RideLog.RECORDING);
    var e = h.last("e");
    Test.assert(e != null && "neu".equals(e["id"]));
    Test.assert(h.last("re") == null);
    Test.assert(PhoneRoute.currentId() == null);
    Test.assert(h.gpsOn);
    Test.assertEqual(c.stats.distanceM, km);
    Test.assertEqual(c.actions().size(), 1);
    TestCore.fixes(c, h, 6, 9);
    Test.assert(c.stats.distanceM > km);
    Test.assert(!h.exited);
    TestCore.done();
    return true;
}

//! 501.11: Dieselbe Linie noch einmal — keine Frage, nichts bereit.
(:test)
function coreSameLineStaysQuiet(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    var msgs = TestRoutes.parts(TestRoutes.straight(), 2);
    for (var i = 0; i < msgs.size(); i++) { c.handle(msgs[i]); }
    Test.assert(h.last("ok") != null);
    Test.assert(c.pendingId == null && c.swapAt == 0);
    Test.assert(!c.ui.asking());
    Test.assertEqual(h.buzz, 0);
    TestCore.done();
    return true;
}

//! 484.22: Ohne Route die freie Fahrt — Spur und Zahlen laufen ohne START,
//! gespeichert wird nichts. Eine Linie vom Handy nimmt sie still (#502).
(:test)
function coreFreeRide(logger as Logger) as Boolean {
    var h = new FakeHost();
    h.fallbackDict = null;
    var c = TestCore.fresh(h);
    TestCore.run(c, h, 250);
    Test.assert(c.free && h.gpsOn);
    TestCore.fixes(c, h, 0, 6);
    Test.assertEqual(c.log.trackCount, 6);
    Test.assert(c.stats.counting);
    Test.assertEqual(c.log.state(), RideLog.IDLE);
    Test.assertEqual(RideLog.queue().size(), 0);
    h.link = true;
    TestCore.newLine(c, "nah-1");
    Test.assert(!c.ui.asking());
    TestCore.run(c, h, 500);
    Test.assert("nah-1".equals(c.route.id));
    Test.assert(!c.free);
    TestCore.done();
    return true;
}

//! Mit Handy wartet der Start auf dessen Antwort; ohne Antwort in
//! ANSWER_MS lädt er die gespeicherte Route.
(:test)
function coreNoAnswerLoadsStored(logger as Logger) as Boolean {
    var h = new FakeHost();
    TestRoutes.wipe();
    TestRoutes.wipeRides();
    var msgs = TestRoutes.parts(TestRoutes.v2("alt", false, [0, 0, 0, 300, 0, 300], null, null, null), 2);
    for (var i = 0; i < msgs.size(); i++) { PhoneRoute.take(msgs[i]); }
    Test.assert("alt".equals(PhoneRoute.currentId()));
    h.link = true;
    var c = new WatchCore(h);
    c.start();
    Test.assertEqual(c.wait, WatchCore.WAIT_ANSWER);
    Test.assert(h.last("hi") != null && "alt".equals(h.last("hi")["id"]));
    TestCore.run(c, h, WatchCore.ANSWER_MS - 500);
    Test.assertEqual(c.wait, WatchCore.WAIT_ANSWER);
    TestCore.run(c, h, 1000);
    // Ohne Antwort das Startmenü (#672), die letzte Route erst auf Wahl.
    Test.assertEqual(c.wait, WatchCore.WAIT_MENU);
    Test.assert(h.lastMenu() == :start);
    c.startChoice(:last);
    Test.assertEqual(c.wait, 0);
    Test.assert("alt".equals(c.route.id));
    TestCore.run(c, h, 500);
    Test.assert(c.route.isReady());
    TestCore.done();
    return true;
}

//! Ohne Handy kein Lader: Die gespeicherte Route lädt gleich (F2).
(:test)
function coreWithoutPhoneLoadsStored(logger as Logger) as Boolean {
    var h = new FakeHost();
    TestRoutes.wipe();
    TestRoutes.wipeRides();
    var msgs = TestRoutes.parts(TestRoutes.v2("alt", false, [0, 0, 0, 300, 0, 300], null, null, null), 2);
    for (var i = 0; i < msgs.size(); i++) { PhoneRoute.take(msgs[i]); }
    var c = new WatchCore(h);
    c.start();
    // Ohne Handy das Startmenü (#672); „letzte Route" lädt die gespeicherte.
    Test.assertEqual(c.wait, WatchCore.WAIT_MENU);
    Test.assert(!"alt".equals(c.route.id));
    c.startChoice(:last);
    Test.assertEqual(c.wait, 0);
    Test.assert("alt".equals(c.route.id));
    Test.assert(h.sent.size() == 0);
    TestCore.run(c, h, 500);
    Test.assert(c.route.isReady() && h.gpsOn);
    TestCore.done();
    return true;
}

//! `n` (eine Route kommt) verlängert das Warten auf INCOMING_MS; kommt
//! kein Stück, gilt danach die gespeicherte. `k` lädt sie sofort.
(:test)
function coreAnnouncedRouteTimesOut(logger as Logger) as Boolean {
    var h = new FakeHost();
    h.link = true;
    var c = TestCore.fresh(h);
    c.handle({"t" => "n", "id" => "kommt", "np" => 2});
    Test.assertEqual(c.wait, WatchCore.WAIT_ROUTE);
    TestCore.run(c, h, WatchCore.INCOMING_MS - 500);
    Test.assertEqual(c.wait, WatchCore.WAIT_ROUTE);
    TestCore.run(c, h, 1000);
    // Kam sie nicht, fragt das Startmenü (#672).
    Test.assertEqual(c.wait, WatchCore.WAIT_MENU);
    c.startChoice(:last);
    Test.assert("t".equals(c.route.id));
    // `k` beim Start: sofort die gespeicherte.
    var h2 = new FakeHost();
    h2.link = true;
    var c2 = TestCore.fresh(h2);
    c2.handle({"t" => "k"});
    Test.assertEqual(c2.wait, 0);
    Test.assert(c2.loading);
    TestCore.done();
    return true;
}

//! Die Fahrt beim Beenden: Garmin Connect nimmt die Nachricht ab, aber
//! das `wk` des Handys bleibt aus — nach RIDE_WAIT_MS geht die App zu, die
//! Fahrt wartet. Mit `wk` ist sie weg.
(:test)
function coreRideUploadWaitsForAck(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    TestCore.fixes(c, h, 0, 30);
    c.quit();
    Test.assertEqual(RideLog.queue().size(), 1);
    Test.assert(h.kinds[h.kinds.size() - 1] == WatchCore.SEND_RIDE);
    c.rideSent(true);
    TestCore.run(c, h, WatchCore.RIDE_WAIT_MS - 500);
    Test.assert(!h.exited);
    TestCore.run(c, h, 1000);
    Test.assert(h.exited);
    Test.assertEqual(RideLog.queue().size(), 1);
    // Ein später `wk` löscht sie.
    c.handle({"t" => "wk", "id" => RideLog.queuedIds()[0]});
    Test.assertEqual(RideLog.queue().size(), 0);
    TestCore.done();
    return true;
}

//! #666: Scheitert ein Teil der Fahrt, geht nach PART_RETRY_MS derselbe
//! Teil wieder — nicht von vorn und nicht gar nicht mehr.
(:test)
function coreRidePartRetries(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.longRide(7);
    c.handle({"t" => "wq"});
    c.rideSent(true);
    c.rideSent(false);
    Test.assertEqual(TestCore.parts(h), "0,1");
    TestCore.run(c, h, WatchCore.PART_RETRY_MS - 500);
    Test.assertEqual(TestCore.parts(h), "0,1");
    TestCore.run(c, h, 1000);
    Test.assertEqual(TestCore.parts(h), "0,1,1");
    c.rideSent(false);
    TestCore.run(c, h, WatchCore.PART_RETRY_MS + 250);
    c.rideSent(true);
    c.rideSent(true);
    Test.assertEqual(TestCore.parts(h), "0,1,1,1,2");
    c.handle({"t" => "wk", "id" => "lang"});
    Test.assertEqual(RideLog.queue().size(), 0);
    TestCore.done();
    return true;
}

//! #666: Nach PART_TRIES Wiederholungen gibt die Uhr auf und sagt im
//! nächsten „hallo", welcher Teil wie scheiterte; nach `wq` ist es weg,
//! und die Fahrt geht von vorn.
(:test)
function coreRidePartReportsFailure(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.longRide(7);
    c.handle({"t" => "wq"});
    c.rideSent(true);
    c.rideSent(true);
    for (var i = 0; i <= WatchCore.PART_TRIES; i++) {
        c.rideSent(false);
        TestCore.run(c, h, WatchCore.PART_RETRY_MS + 250);
    }
    Test.assertEqual(TestCore.parts(h), "0,1,2,2,2,2");
    Test.assert(c.tx == null);
    c.handle({"t" => "q"});
    var wf = (h.last("hi") as Dictionary)["wf"] as Array;
    Test.assertEqual(wf[0], 3);
    Test.assertEqual(wf[1], 3);
    Test.assert("e".equals(wf[2]));
    c.handle({"t" => "wq"});
    Test.assertEqual(TestCore.parts(h), "0,1,2,2,2,2,0");
    c.handle({"t" => "q"});
    Test.assert((h.last("hi") as Dictionary)["wf"] == null);
    TestCore.done();
    return true;
}

//! #666: Kommt von Garmin Connect gar keine Antwort auf einen Teil, sagt
//! es das nächste „hallo" als `s`.
(:test)
function coreRidePartSilentReported(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.longRide(7);
    c.handle({"t" => "wq"});
    c.rideSent(true);
    TestCore.run(c, h, WatchCore.RIDE_WAIT_MS - 500);
    c.handle({"t" => "q"});
    Test.assert((h.last("hi") as Dictionary)["wf"] == null);
    TestCore.run(c, h, 1000);
    c.handle({"t" => "q"});
    var wf = (h.last("hi") as Dictionary)["wf"] as Array;
    Test.assertEqual(wf[0], 2);
    Test.assert("s".equals(wf[2]));
    TestCore.done();
    return true;
}

//! Feld 2026-11-29 (fēnix 6S, Out Of Memory in `sendRidePart`): Beim
//! Beenden geht die Route aus dem Speicher, BEVOR die Fahrt hinübergeht.
(:test)
function coreQuitReleasesRouteBeforeRide(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    TestCore.fixes(c, h, 0, 30);
    Test.assert("t".equals(c.route.id));
    c.quit();
    Test.assert(h.kinds[h.kinds.size() - 1] == WatchCore.SEND_RIDE);
    Test.assert("-".equals(c.route.id));
    Test.assert(c.tracker.route == c.route);
    // Der Rest des Zugehens läuft auf dem Platzhalter weiter.
    c.rideSent(true);
    c.handle({"t" => "wk", "id" => RideLog.queuedIds()[0]});
    TestCore.run(c, h, WatchCore.ENDED_SHOW_MS + 500);
    Test.assert(h.exited);
    TestCore.done();
    return true;
}

//! Ist zu wenig Speicher frei, wartet ein Teil der Fahrt wie nach einem
//! Fehler, statt die Uhr abstürzen zu lassen; reicht er wieder, geht
//! derselbe Teil. Bleibt er knapp, sagt das nächste „hallo" `m`.
(:test)
function coreRidePartWaitsForMemory(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.longRide(7);
    h.mem = RideLog.need(0) - 1;
    c.handle({"t" => "wq"});
    Test.assertEqual(TestCore.parts(h), "");
    Test.assert(c.tx != null);
    h.mem = 100000;
    TestCore.run(c, h, WatchCore.PART_RETRY_MS + 250);
    Test.assertEqual(TestCore.parts(h), "0");
    c.rideSent(true);
    Test.assertEqual(TestCore.parts(h), "0,1");
    // Teil 3 findet nie genug.
    h.mem = RideLog.need(2) - 1;
    c.rideSent(true);
    for (var i = 0; i < WatchCore.PART_TRIES; i++) {
        TestCore.run(c, h, WatchCore.PART_RETRY_MS + 250);
    }
    Test.assertEqual(TestCore.parts(h), "0,1");
    Test.assert(c.tx == null);
    Test.assertEqual(RideLog.queue().size(), 1);
    c.handle({"t" => "q"});
    var wf = (h.last("hi") as Dictionary)["wf"] as Array;
    Test.assertEqual(wf[0], 3);
    Test.assertEqual(wf[1], 3);
    Test.assert("m".equals(wf[2]));
    TestCore.done();
    return true;
}

//! `e` vom Handy für eine fremde Kennung ändert nichts; für die eigene
//! Route endet die App.
(:test)
function coreEndOnlyForOwnRoute(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.handle({"t" => "e", "id" => "fremd"});
    Test.assert(!c.closing);
    c.handle({"t" => "e", "id" => "t"});
    Test.assert(c.closing);
    TestCore.done();
    return true;
}

//! Der Spieler des Gesprächskatalogs (#509, Prüfleiter S3): spielt die
//! Seite der Uhr eines Gesprächs aus `docs/watch_cases.json` gegen den
//! Ablaufkern. Die Gespräche stehen erzeugt in GeneratedTalks.mc
//! (`tool/watch_talks.py`); die Form in `gespraeche_form` der Falldatei.
//! Schritt der Uhr: Handlung [act], dann muss die Nachricht unter dem
//! stehen, was die Uhr seit dem letzten Treffer schickte. Schritt des
//! Handys: Die Nachricht kommt an ([deliver]), außer sie ging verloren.
(:test)
module TestTalk {
var _h as FakeHost?;
var _c as WatchCore?;
var _vars as Dictionary = {};
var _np as Dictionary = {};
var _cursor as Number = 0;
var _where as String = "";

function play(id as String, setup as Array<String>, steps as Array<Dictionary>) as Boolean {
    TestRoutes.wipe();
    TestRoutes.wipeRides();
    _vars = {};
    _np = {};
    _cursor = 0;
    _where = id;
    var h = new FakeHost();
    _h = h;
    // Erst was vor dem Start im Speicher liegt, dann die Uhr.
    if (inList(setup, "fahrt")) {
        var log = new RideLog();
        log.start();
        TestRoutes.ride(log, 1700000000, 30, 5);
        log.finish();
    }
    if (inList(setup, "ohne_route")) { h.fallbackDict = null; }
    if (inList(setup, "geladen")) {
        var c = new WatchCore(h);
        c.start();
        // Ohne Handy steht das Startmenü (#672): die Testroute als letzte.
        c.startChoice(:last);
        TestCore.run(c, h, 500);
        Test.assertMessage(c.route.isReady() && c.wait == 0, id + ": die Testroute lud nicht");
        h.link = true;
        _c = c;
    } else {
        h.link = inList(setup, "handy");
        _c = new WatchCore(h);
    }
    for (var i = 0; i < setup.size(); i++) {
        var s = setup[i];
        if (s.find("bad:") == 0) { Application.Storage.setValue("bad", value(s.substring(4, s.length()))); }
    }
    for (var n = 0; n < steps.size(); n++) {
        _where = id + " Schritt " + (n + 1);
        step(steps[n]);
    }
    TestCore.done();
    return true;
}

function inList(a as Array<String>, s as String) as Boolean {
    for (var i = 0; i < a.size(); i++) {
        if (s.equals(a[i])) { return true; }
    }
    return false;
}

function step(s as Dictionary) as Void {
    var h = _h as FakeHost;
    var msg = s["msg"] as Dictionary?;
    var wait = s["nach_ms"] instanceof Number ? s["nach_ms"] as Number : 0;
    if ("uhr".equals(s["von"])) {
        var before = h.sent.size();
        if (s["tu"] != null) { act(s); }
        if (msg != null) { expectSent(msg, s["gleich"] as Array?, s["spaete_quittung"] == true); }
        run(wait);
        if (s["still"] == true) { Test.assertMessage(h.sent.size() == before, _where + ": die Uhr sollte still sein"); }
    } else {
        if (msg != null && s["verloren"] != true && s["still"] != true) { deliver(msg); }
        // Eine Basis quittiert die Uhr erst nach dem Entpacken.
        if (msg != null && msg["t"].equals("r") && msg["w"] == 1 && s["verloren"] != true) {
            wait += 500;
        }
        run(wait);
    }
    var dann = s["dann"] as Array?;
    if (dann != null) {
        for (var i = 0; i < dann.size(); i++) { check(dann[i] as String); }
    }
}

//! Die Uhr um [ms] vorstellen, im Takt, den der Kern beim Wirt verlangt
//! (50 ms beim Laden und Warten, 250 ms für eine Frist, sonst keiner) —
//! wie auf der Uhr. Feste 250 ms ließen eine Route länger halb geladen.
function run(ms as Number) as Void {
    var h = _h as FakeHost;
    var end = h.t + ms;
    while (end - h.t > 0) {
        var p = h.paceMs;
        if (p <= 0) {
            h.t = end;
            return;
        }
        h.t += end - h.t < p ? end - h.t : p;
        (_c as WatchCore).tick();
    }
}

//! Eine Handlung an der Uhr (Kennungen aus `tool/watch_talks.py`).
function act(s as Dictionary) as Void {
    var h = _h as FakeHost;
    var c = _c as WatchCore;
    var tu = s["tu"] as String;
    if ("start".equals(tu)) {
        c.start();
    } else if ("restart".equals(tu)) {
        c.stop();
        c = new WatchCore(h);
        _c = c;
        c.start();
    } else if ("startKey".equals(tu)) {
        c.startKey();
    } else if ("back".equals(tu)) {
        c.backKey();
    } else if ("up".equals(tu) || "down".equals(tu)) {
        c.pageKey("up".equals(tu));
    } else if ("resume".equals(tu)) {
        c.pauseChoice(:resume);
    } else if ("save".equals(tu)) {
        c.pauseChoice(:save);
    } else if ("discard".equals(tu)) {
        c.pauseChoice(:discard);
    } else if ("discardYes".equals(tu)) {
        c.discardRide();
    } else if ("keep".equals(tu)) {
        c.trailChoice(true);
    } else if ("quit".equals(tu)) {
        c.quit();
    } else if ("endRoute".equals(tu)) {
        c.actionChoice(:endRoute);
    } else if ("shelf0".equals(tu)) {
        c.shelfChoice(0);
    } else if ("menuFree".equals(tu)) {
        c.startChoice(:free);
    } else if ("menuLast".equals(tu)) {
        c.startChoice(:last);
    } else if ("menuShelf0".equals(tu)) {
        c.startChoice(0);
    } else if ("disconnect".equals(tu)) {
        h.link = false;
    } else if ("fixes".equals(tu)) {
        TestCore.fixes(c, h, s["fa"] as Number, s["fb"] as Number);
    } else {
        Test.assertMessage(false, _where + ": unbekannte Handlung " + tu);
    }
}

//! `$name`: was eine Seite festlegte, ungebunden der Name selbst.
function value(v as Object?) as Object? {
    if (v instanceof String && v.find("$") == 0) {
        var name = v.substring(1, v.length());
        var bound = _vars[name];
        return bound != null ? bound : name;
    }
    if (v instanceof Array) {
        var out = [] as Array;
        for (var i = 0; i < v.size(); i++) { out.add(value(v[i])); }
        return out;
    }
    return v;
}

function same(a as Object?, b as Object?) as Boolean {
    if (a == null || b == null) { return a == b; }
    if (a instanceof String) { return a.equals(b); }
    return a == b;
}

//! Passen die gebundenen Platzhalter von [want] zu [got]?
function fits(want as Dictionary, got as Dictionary) as Boolean {
    var keys = want.keys();
    for (var i = 0; i < keys.size(); i++) {
        var v = want[keys[i]];
        if (v instanceof String && v.find("$") == 0) {
            var bound = _vars[v.substring(1, v.length())];
            if (bound != null && !same(bound, got[keys[i]])) { return false; }
        }
    }
    return true;
}

//! Die Platzhalter von [want] an die Werte der gesendeten Nachricht binden
//! (auch der erste einer Liste, `rq`).
function bind(want as Dictionary, got as Dictionary) as Void {
    var keys = want.keys();
    for (var i = 0; i < keys.size(); i++) {
        var v = want[keys[i]];
        var g = got[keys[i]];
        if (v instanceof Array && v.size() > 0 && g instanceof Array && g.size() > 0) {
            v = v[0];
            g = g[0];
        }
        if (v instanceof String && v.find("$") == 0 && g != null) {
            var name = v.substring(1, v.length());
            if (_vars[name] == null) { _vars[name] = g; }
        }
    }
}

//! Die Uhr muss [want] gesendet haben — gesucht ab dem letzten Treffer.
function expectSent(want as Dictionary, gleich as Array?, keepEarlier as Boolean) as Void {
    var h = _h as FakeHost;
    var t = want["t"] as String;
    for (var i = _cursor; i < h.sent.size(); i++) {
        var got = h.sent[i];
        if (!t.equals(got["t"]) || !fits(want, got)) { continue; }
        var keys = want.keys();
        for (var k = 0; k < keys.size(); k++) {
            Test.assertMessage(got.hasKey(keys[k]), _where + ": `" + t + "` ohne Schlüssel `" + keys[k] + "`");
        }
        if (gleich != null) {
            for (var k = 0; k < gleich.size(); k++) {
                var key = gleich[k];
                Test.assertMessage(same(got[key], want[key]), _where + ": `" + t + "." + key + "` ist " + got[key]);
            }
        }
        bind(want, got);
        if (!keepEarlier) { _cursor = i + 1; }
        return;
    }
    var c = _c as WatchCore;
    Test.assertMessage(false, _where + ": die Uhr sendete kein `" + t + "` " + want + " — gesendet: " + h.types()
        + ", zuletzt " + h.last(t) + "; Kern: route " + c.route.id + " bereit " + c.route.isReady()
        + " wait " + c.wait + " frei " + c.free + " zu " + c.closing);
}

//! Eine Nachricht des Handys kommt an. `r` heißt: die ganze Route in den
//! Stücken, die das `n` davor ankündigte (sonst zwei); die übrigen
//! Schlüssel des Schritts (`v`) gelten für jedes Stück.
function deliver(want as Dictionary) as Void {
    var c = _c as WatchCore;
    var m = {} as Dictionary;
    var keys = want.keys();
    for (var i = 0; i < keys.size(); i++) { m[keys[i]] = value(want[keys[i]]); }
    bind(want, m);
    var t = m["t"] as String;
    if ("n".equals(t) && m["id"] != null) { _np[m["id"]] = m["np"]; }
    if (!"r".equals(t) || m.hasKey("p")) {
        c.handle(m);
        return;
    }
    var id = m["id"] as String;
    var np = m["w"] == 1 ? 1
        : (_np[id] instanceof Number && (_np[id] as Number) > 0 ? _np[id] as Number : 2);
    var route = TestRoutes.v2(id, false, [0, 0, 0, 300, 0, 300, 0, 300], null, null, null);
    if (m["w"] == 1) {
        route["w"] = 1;
        route["am"] = [0, 334, 668, 1002];
        route["len"] = 1002;
    }
    var parts = TestRoutes.parts(route, (4 + np - 1) / np);
    for (var p = 0; p < parts.size(); p++) {
        var part = parts[p];
        if (route["w"] == 1) {
            part["am"] = route["am"];
            part["len"] = route["len"];
        }
        for (var i = 0; i < keys.size(); i++) {
            var k = keys[i];
            if (!"t".equals(k) && !"id".equals(k)) { part[k] = m[k]; }
        }
        c.handle(part);
    }
}

//! Ein Stand der Uhr (`gespraeche_form.staende_uhr`).
function h() as FakeHost { return _h as FakeHost; }

function check(st as String) as Void {
    var c = _c as WatchCore;
    var ok;
    if (st.find("route:") == 0) {
        var id = value(st.substring(6, st.length()));
        ok = same(c.route.id, id);
        st += " (ist " + c.route.id + ")";
    } else if (st.find("punkte:") == 0) {
        ok = c.route.isReady() && c.route.xs.size() == st.substring(7, st.length()).toNumber();
    } else if (st.find("stummel:") == 0) {
        ok = c.route.brAt.size() == st.substring(8, st.length()).toNumber();
    } else if (st.find("stummel-ab:") == 0) {
        var at = st.substring(11, st.length()).toNumber();
        ok = c.route.brAt.size() > 0 && c.route.brAt[0] >= at;
    } else if (st.find("ziel:") == 0) {
        ok = c.route.isReady() && c.route.lengthM.toNumber() == st.substring(5, st.length()).toNumber();
    } else if (st.find("reichweite:") == 0) {
        ok = c.route.isReady() && c.route.coverageEnd().toNumber() == st.substring(11, st.length()).toNumber();
    } else if (st.find("weiter:") == 0) {
        ok = c.tracker.alongM() > st.substring(7, st.length()).toNumber();
    } else if (st.find("ablage:") == 0) {
        ok = PhoneRoute.shelf().size() == st.substring(7, st.length()).toNumber();
        st += " (ist " + PhoneRoute.shelf().size() + ")";
    } else if ("wartet".equals(st)) {
        ok = c.wait == WatchCore.WAIT_ANSWER;
    } else if ("route_kommt".equals(st)) {
        ok = c.wait == WatchCore.WAIT_ROUTE;
    } else if ("startmenue".equals(st)) {
        ok = c.wait == WatchCore.WAIT_MENU && h().lastMenu() == :start;
    } else if ("werte_handy".equals(st)) {
        ok = c.ui.phoneVals != null;
    } else if ("werte_uhr".equals(st)) {
        ok = c.ui.phoneVals == null;
    } else if ("frei".equals(st)) {
        ok = c.free;
    } else if ("fragt".equals(st)) {
        ok = c.ui.asking();
    } else if ("nimmt_auf".equals(st)) {
        ok = c.log.state() == RideLog.RECORDING;
    } else if ("pause".equals(st)) {
        ok = c.log.state() == RideLog.PAUSED;
    } else if ("zu".equals(st)) {
        ok = c.closing;
    } else if ("keine_fahrt".equals(st)) {
        ok = RideLog.queue().size() == 0;
    } else if ("fahrt_wartet".equals(st)) {
        ok = RideLog.queue().size() > 0;
    } else if ("bestwerte".equals(st)) {
        ok = c.stats.bests != null;
    } else if ("erkennt".equals(st)) {
        ok = c.stats.best("on") == 1;
    } else if ("erkennt_nicht".equals(st)) {
        ok = c.stats.best("on") != 1;
    } else if ("hinweis".equals(st)) {
        ok = c.ui.toastText() != null;
    } else {
        ok = false;
        st = "unbekannt: " + st;
    }
    Test.assertMessage(ok, _where + ": Stand der Uhr " + st);
}
}

// --- Der Ereignis-Rekorder (#510, T4) ----------------------------------------

//! Ein aufgezeichneter Ring gegen einen frischen Kern — dasselbe, was
//! `tool/garmin_events.py` als Skript ausgibt. Eingaben (Taste, Menüpunkt,
//! Nachricht vom Handy, Ergebnis einer Übertragung, Fix) werden gespielt;
//! Folgen (Nachricht ans Handy, Stand, Frist) wartet die Wiedergabe ab, im
//! Takt von 250 ms, höchstens bis zur nächsten Sekunde. Zwischen den
//! Ereignissen kommt alle 5 s ein Fix der zuletzt gesehenen Klasse: auf
//! der Linie, abseits (1,1 km östlich) oder keiner. Eine Route vom Handy
//! (`r`) wird [TestCore.newLine], eine Fahrt zum Quittieren die erste der
//! Warteschlange.
(:test)
module TestReplay {
var _cls as Number = -1;
var _fixAt as Number = 0;
var _i as Number = 0;

function kind(e as Number) as Number { return (e >> 27) & 0x1F; }
function detail(e as Number) as Number { return (e >> 24) & 7; }
function sec(e as Number) as Number { return e & 0xFFFFFF; }

//! Art und Detail des Rings, ohne Zeit: "0.1,9.1,1.0".
function shape(ev as Array<Number>) as String {
    var s = "";
    for (var i = 0; i < ev.size(); i++) { s += (i > 0 ? "," : "") + kind(ev[i]) + "." + detail(ev[i]); }
    return s;
}

function play(h as FakeHost, ev as Array<Number>) as WatchCore {
    var boot = ev.size() > 0 && kind(ev[0]) == 0;
    h.link = boot && detail(ev[0]) == 1;
    var c = TestCore.fresh(h);
    // Ein Handy war da, wenn je eine Nachricht ging oder kam.
    for (var i = 0; i < ev.size(); i++) {
        var k = kind(ev[i]);
        if (k >= 3 && k <= 7) { h.link = true; }
    }
    var t0 = h.t - (boot || ev.size() == 0 ? 0 : sec(ev[0]) * 1000);
    var base = EventLog.total - (boot ? 1 : 0);
    _cls = -1;
    _fixAt = h.t;
    _i = 0;
    for (var i = boot ? 1 : 0; i < ev.size(); i++) {
        var e = ev[i];
        var k = kind(e);
        var d = detail(e);
        var at = t0 + sec(e) * 1000;
        // Folgen: Nachricht ans Handy (5, 6), Stand (8), Frist (10).
        if (k == 5 || k == 6 || k == 8 || k == 10) {
            while (EventLog.total - base <= i && h.t < at + 1000) { step(c, h); }
            continue;
        }
        while (h.t < at) { step(c, h); }
        input(c, h, k, d, i > 0 && kind(ev[i - 1]) == 3 && detail(ev[i - 1]) == 7);
    }
    return c;
}

function step(c as WatchCore, h as FakeHost) as Void {
    h.t += 250;
    c.tick();
    if (_cls >= 0 && h.t - _fixAt >= 5000) { fix(c, h); }
}

function fix(c as WatchCore, h as FakeHost) as Void {
    _fixAt = h.t;
    _i++;
    if (_cls == 0) {
        c.ownFix(null, 0.0d, Position.QUALITY_NOT_AVAILABLE, null, null, null, null, null, 1000000 + _i * 5);
        return;
    }
    c.ownFix(_i * 0.0005d, _cls == 2 ? 0.01d : 0.001d, Position.QUALITY_GOOD, null, 5.0, 400.0 + _i, null, null,
        1000000 + _i * 5);
}

function input(c as WatchCore, h as FakeHost, k as Number, d as Number, afterRoute as Boolean) as Void {
    if (k == 1) {
        if (d == 0) { c.startKey(); } else if (d == 1) { c.backKey(); } else { c.menuKey(); }
    } else if (k == 2) {
        if (d <= 2) {
            c.pauseChoice([:resume, :save, :discard][d]);
        } else if (d == 3) {
            if (h.lastMenu() == :discard) { c.discardRide(); } else { c.quit(); }
        } else if (d == 4) {
            c.confirmNo();
        } else if (d <= 6) {
            c.trailChoice(d == 5);
        } else {
            c.endRoute();
        }
    } else if (k == 3) {
        var t = EventLog.IN_T.substring(d * 3 + 1, d * 3 + 3) as String;
        if (t.find(" ") != null) { t = t.substring(0, 1); }
        if (d == 7) {
            if (!afterRoute) { TestCore.newLine(c, "replay"); }
        } else if (d == 2) {
            var ids = RideLog.queuedIds();
            if (ids.size() > 0) { c.handle({"t" => t, "id" => ids[0]}); }
        } else if (d == 3) {
            c.handle({"t" => t, "la" => 100, "lo" => 100});
        } else if (d == 4) {
            c.handle({"t" => t, "id" => "replay", "np" => 2});
        } else if (d == 6) {
            c.handle({"t" => t, "id" => c.route.id});
        } else {
            c.handle({"t" => t});
        }
    } else if (k == 4) {
        if (d == 0) { c.handle({"t" => "b"}); }
    } else if (k == 7) {
        if (d <= 1) { c.endAcked(d == 0); } else { c.rideSent(d == 2); }
    } else if (k == 12 && d > 0) {
        // Das Startmenü (#672): die Wahl; „gezeigt" ist eine Folge.
        c.startChoice(d == 1 ? :free : (d == 2 ? :last : 0));
    } else if (k == 9) {
        _cls = d;
        fix(c, h);
    }
}
}

//! #510: Der Ring wächst nie — 500 Ereignisse, 120 bleiben, die jüngsten.
(:test)
function eventsRingHolds120(logger as Logger) as Boolean {
    TestRoutes.wipe();
    EventLog.boot(0, false);
    for (var i = 1; i <= 500; i++) { EventLog.rec(8 + i % 3, i * 1000); }
    var ev = EventLog.list();
    Test.assertEqual(ev.size(), EventLog.SIZE);
    Test.assertEqual(TestReplay.sec(ev[0]), 381);
    Test.assertEqual(TestReplay.sec(ev[119]), 500);
    Test.assertEqual(TestReplay.detail(ev[119]), 500 % 3);
    Test.assertEqual(TestReplay.kind(ev[119]), 1);
    Test.assertEqual(EventLog.total, 501);
    TestCore.done();
    return true;
}

//! #510, Abnahme: Pause → Verwerfen → Nein, aufgezeichnet und gegen einen
//! frischen Kern gespielt, endet gleich — in der Pause, das Menü
//! „verwerfen?" zuletzt, dieselben Nachrichten ans Handy, derselbe Ring.
(:test)
function eventsReplayPauseDiscardNo(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    TestCore.fixes(c, h, 0, 6);
    c.startKey();
    c.pauseChoice(:discard);
    c.confirmNo();
    var ev = EventLog.list();
    var types = h.types();
    Test.assertEqual(c.log.state(), RideLog.PAUSED);
    Test.assert(h.lastMenu() == :discard);

    var h2 = new FakeHost();
    var c2 = TestReplay.play(h2, ev);
    Test.assertEqual(c2.log.state(), RideLog.PAUSED);
    Test.assert(!c2.closing);
    Test.assert(h2.lastMenu() == :discard);
    Test.assertEqual(h2.types(), types);
    Test.assertEqual(TestReplay.shape(EventLog.list()), TestReplay.shape(ev));
    TestCore.done();
    return true;
}

//! #510: Keine Koordinaten im Ring — ein Fix ist nur seine Klasse, und sie
//! steht nur, wenn sie wechselt (auf der Linie, abseits, keiner).
(:test)
function eventsFixOnlyOnChange(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    var before = EventLog.total;
    // Zwei Fixe auf der Linie (die Testlinie ist kurz, der dritte läge
    // schon abseits): einmal „ich habe GPS" ans Handy, einmal die Klasse.
    TestCore.fixes(c, h, 0, 2);
    Test.assertEqual(EventLog.total - before, 2);
    Test.assert(TestReplay.shape(EventLog.list()).find("5.3,9.1") != null);
    // Der dritte liegt abseits: eine neue Klasse.
    TestCore.fixes(c, h, 2, 3);
    Test.assert(TestReplay.shape(EventLog.list()).find("9.1,9.2") != null);
    h.t += 5000;
    c.ownFix(null, 0.0d, Position.QUALITY_NOT_AVAILABLE, null, null, null, null, null, 1000100);
    var ev = EventLog.list();
    Test.assertEqual(TestReplay.kind(ev[ev.size() - 1]), 9);
    Test.assertEqual(TestReplay.detail(ev[ev.size() - 1]), 0);
    TestCore.done();
    return true;
}

//! #510: Der Ring reist mit der Fahrt (`ev` in ihrer ersten Nachricht) und
//! ist mit ihr weg, sobald das Handy sie quittiert.
(:test)
function eventsTravelWithRide(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    TestCore.fixes(c, h, 0, 30);
    c.startKey();
    c.pauseChoice(:save);
    var q = RideLog.queue();
    Test.assertEqual(q.size(), 1);
    var id = q[0][0] as String;
    var m = RideLog.message(q[0], 0);
    Test.assert(m["ev"] instanceof Array);
    var ev = m["ev"] as Array<Number>;
    Test.assertEqual(TestReplay.kind(ev[0]), 0);
    // Garmin Connect nimmt das Ende ab: Die Fahrt geht hinüber, mit Ring.
    c.endAcked(true);
    var w = h.last("w");
    Test.assert(w != null && (w as Dictionary)["ev"] instanceof Array);
    // Zuletzt „Speichern" und „geht zu".
    Test.assert(TestReplay.shape(ev).find("2.1,8.5") != null);
    c.handle({"t" => "wk", "id" => id});
    Test.assert(Application.Storage.getValue("ev_" + id) == null);
    TestCore.done();
    return true;
}

//! #510: Ging die App nicht zu (Absturz), reist der alte Ring mit dem
//! nächsten „hallo" (`ev`); nach einer Antwort des Handys ist er weg. Ein
//! sauberes Ende hinterlässt keinen.
(:test)
function eventsCrashRingInHello(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    // Kein stop(): die App „stürzt ab". Gespeichert hat schon die Taste.
    var h2 = new FakeHost();
    h2.link = true;
    var c2 = new WatchCore(h2);
    c2.start();
    var hi = h2.last("hi") as Dictionary;
    Test.assert(hi["ev"] instanceof Array);
    Test.assert(TestReplay.shape(hi["ev"] as Array<Number>).find("1.0") != null);
    c2.handle({"t" => "k"});
    Test.assert(EventLog.crashed(false) == null);
    c2.stop();

    var h3 = new FakeHost();
    h3.link = true;
    var c3 = new WatchCore(h3);
    c3.start();
    Test.assert((h3.last("hi") as Dictionary)["ev"] == null);
    c3.stop();
    TestCore.done();
    return true;
}

//! #510: Die Art einer Nachricht aus EINER Zeichenkette — jede Art der
//! Liste trifft ihre Stelle, eine fremde wird x.7.
(:test)
function eventsMessageCodes(logger as Logger) as Boolean {
    Test.assertEqual(EventLog.msgCode("q", false), 24);
    Test.assertEqual(EventLog.msgCode("wk", false), 26);
    Test.assertEqual(EventLog.msgCode("k", false), 29);
    Test.assertEqual(EventLog.msgCode("r", false), 31);
    Test.assertEqual(EventLog.msgCode("b", false), 32);
    Test.assertEqual(EventLog.msgCode("zz", false), 39);
    Test.assertEqual(EventLog.msgCode(null, false), 39);
    Test.assertEqual(EventLog.msgCode("hi", true), 40);
    Test.assertEqual(EventLog.msgCode("e", true), 45);
    Test.assertEqual(EventLog.msgCode("re", true), 47);
    Test.assertEqual(EventLog.msgCode("w", true), 51);
    Test.assertEqual(EventLog.msgCode("sd", false), 35);
    Test.assertEqual(EventLog.msgCode("sh", true), 52);
    Test.assertEqual(EventLog.msgCode("rq", true), 55);
    return true;
}

// --- Sprung und Wheelie an der Uhr (#514) ------------------------------------

//! 514.1: Ein Hinweis vom Handy steht 3 s; eine unbekannte Art bleibt still.
(:test)
function coreCueShows(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.handle({"t" => "c", "k" => "zz", "v" => 900});
    Test.assert(c.ui.toastText() == null);
    c.handle({"t" => "c", "k" => "air", "v" => 900});
    var t = c.ui.toastText();
    Test.assert(t != null && (t as String).find("0") != null);
    c.handle({"t" => "c", "k" => "wh", "v" => 12});
    t = c.ui.toastText();
    Test.assert(t != null && (t as String).find("12 m") != null);
    TestCore.done();
    return true;
}

//! 612.1: Beide Antworten treffen genau ihren Hinweis und blättern nicht.
(:test)
function coreAnswersSensorCue(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    c.startKey();
    c.handle({"t" => "c", "k" => "air", "v" => 900, "s" => "1700000000000000"});
    c.pageKey(true);
    var yes = h.last("ca") as Dictionary;
    Test.assertEqual(yes["y"], 1);
    Test.assertEqual(yes["s"], "1700000000000000");
    Test.assertEqual(c.ui.page(), 0);
    Test.assert(c.ui.toastText() == null);

    c.handle({"t" => "c", "k" => "wh", "v" => 12, "s" => "1700000010000000"});
    c.handle({"t" => "c", "k" => "tr", "n" => "Talweg"});
    c.pageKey(false);
    var no = h.last("ca") as Dictionary;
    Test.assertEqual(no["y"], 0);
    Test.assertEqual(no["k"], "wh");
    Test.assertEqual(no["s"], "1700000010000000");
    Test.assertEqual(c.ui.page(), 0);
    Test.assertEqual(c.log.state(), RideLog.RECORDING);

    c.handle({"t" => "c", "k" => "st", "v" => 700, "s" => "1700000020000000"});
    c.backKey();
    Test.assertEqual((h.last("ca") as Dictionary)["s"], "1700000010000000");
    c.handle({"t" => "c", "k" => "st", "v" => 700, "s" => "1700000020000000"});
    c.startKey();
    Test.assertEqual(c.log.state(), RideLog.PAUSED);
    Test.assertEqual((h.last("ca") as Dictionary)["s"], "1700000010000000");
    TestCore.done();
    return true;
}

//! 612.1: Nach 8 s wird wieder geblättert; eine Routenfrage bricht den Hinweis ab.
(:test)
function coreSensorCueExpires(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    var cue = {"t" => "c", "k" => "air", "v" => 900, "s" => "1700000000000000"};
    c.handle(cue);
    Test.assertEqual(h.paceMs, 250);
    TestCore.run(c, h, 8000);
    Test.assert(c.ui.toastText() == null);
    c.pageKey(false);
    Test.assertEqual(c.ui.page(), 1);
    Test.assert(h.last("ca") == null);

    c.handle(cue);
    TestCore.newLine(c, "neu");
    Test.assert(c.ui.asking());
    c.backKey();
    c.pageKey(false);
    Test.assert(h.last("ca") == null);
    TestCore.done();
    return true;
}

//! 514.2: Eine Frage geht vor — ein Hinweis während der Frage verfällt.
(:test)
function coreCueYieldsToAsk(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.newLine(c, "neu");
    Test.assert(c.ui.asking());
    c.handle({"t" => "c", "k" => "air", "v" => 900});
    Test.assert(c.ui.toastText() == null);
    TestCore.done();
    return true;
}

//! 514.3: `on` allein macht keine Seite „Sprünge" — erst ein Bestwert; nie
//! eine fünfte Seite.
(:test)
function coreDetectNoNewPage(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    var base = c.ui.pages();
    c.handle({"t" => "b", "on" => 1, "jn" => 0, "ja" => 0, "wn" => 0, "wl" => 0, "wa" => 0, "sn" => 0});
    Test.assertEqual(c.stats.best("on"), 1);
    Test.assertEqual(c.ui.pages(), base);
    c.handle({"t" => "b", "on" => 1, "jn" => 1, "ja" => 900, "wn" => 0, "wl" => 0, "wa" => 0, "sn" => 0});
    Test.assertEqual(c.ui.pages(), base + 1);
    c.handle({"t" => "b", "on" => 0, "jn" => 1, "ja" => 900, "wn" => 2, "wl" => 9, "wa" => 30, "sn" => 1});
    Test.assertEqual(c.stats.best("on"), 0);
    Test.assertEqual(c.ui.pages(), base + 1);
    TestCore.done();
    return true;
}

// --- Ansagen, Buddy unterwegs, Gruppenfahrt an der Uhr (#525, #526, #519) ----

//! 525.1: Ein Moment der Ansagen vibriert kurz und zeigt Schild und Name;
//! ein Grad außerhalb S0–S3 heißt „ohne Grad", ohne Namen bleibt es still.
(:test)
function coreTrailCueShield(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    var buzz = h.buzz;
    c.handle({"t" => "c", "k" => "tr", "n" => "Hangweg", "g" => 2});
    Test.assertEqual(h.buzz, buzz + 1);
    Test.assertEqual(h.longBuzz, 0);
    Test.assertEqual(c.ui.toastText(), "Hangweg");
    Test.assertEqual(c.ui.cueMark()[0], 2);
    c.handle({"t" => "c", "k" => "tr", "n" => "Ohne", "g" => 7});
    Test.assertEqual(c.ui.cueMark()[0], -1);
    c.handle({"t" => "c", "k" => "tr", "n" => ""});
    Test.assertEqual(h.buzz, buzz + 2);
    // Ein Sprung danach ist wieder ein Zeichen, kein Schild.
    c.handle({"t" => "c", "k" => "air", "v" => 900});
    Test.assertEqual(c.ui.cueMark()[0], -2);
    TestCore.done();
    return true;
}

//! 526.1: Ein Buddy unterwegs — kurz vibrieren, Scheibe mit seinem
//! Buchstaben (groß) und der Name; eine Frage geht vor, auch das Vibrieren.
(:test)
function coreBuddyNearCue(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    var buzz = h.buzz;
    c.handle({"t" => "c", "k" => "bn", "n" => "max"});
    Test.assertEqual(h.buzz, buzz + 1);
    var t = c.ui.toastText();
    Test.assert(t != null && (t as String).find("max") == 0);
    Test.assertEqual(c.ui.cueMark()[1], "M");
    TestCore.newLine(c, "neu");
    Test.assert(c.ui.asking());
    buzz = h.buzz;
    c.handle({"t" => "c", "k" => "bn", "n" => "Lea"});
    Test.assertEqual(h.buzz, buzz);
    TestCore.done();
    return true;
}

//! 519.1: Buddys mit genauer Position erscheinen mit dem nächsten eigenen
//! Fix, blass ab 2 min, weg nach 15 min ohne neuen Stand; Unfug fällt weg.
(:test)
function coreBuddiesOnMap(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.fix(c, h, 0);
    c.handle({"t" => "u", "l" => [[10, 100, "M", 0], [20, 100, "L", 130], ["x", 1, "Q", 0], [1, 2]]});
    Test.assertEqual(c.ui.buddies.size(), 0);
    TestCore.fix(c, h, 1);
    Test.assertEqual(c.ui.buddies.size(), 2);
    h.t += 15 * 60 * 1000;
    TestCore.fix(c, h, 2);
    Test.assertEqual(c.ui.buddies.size(), 0);
    c.handle({"t" => "u", "l" => []});
    TestCore.fix(c, h, 3);
    Test.assertEqual(c.ui.buddies.size(), 0);
    TestCore.done();
    return true;
}

// --- Die Ablage auf der Uhr (#515) -------------------------------------------

//! 515.1: Eine Route für die Ablage legt sich hin, ohne die Navigation zu
//! stören — keine Frage, kein Wechsel, kein Vibrieren; die Uhr antwortet
//! mit der Ablage (`sh`), und das „hallo" nennt sie.
(:test)
function shelfTakesWithoutSwap(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.shelfLine(c, "A", null, 2);
    TestCore.run(c, h, 1000);
    Test.assert("t".equals(c.route.id) && c.pendingId == null && !c.ui.asking());
    Test.assertEqual(h.buzz, 0);
    Test.assert(h.last("ok") == null);
    var sh = h.last("sh");
    Test.assert(sh != null && "A".equals(sh["id"]));
    var e = (sh["l"] as Array)[0] as Array;
    Test.assert("A".equals(e[0]) && "Runde A".equals(e[1]));
    Test.assertEqual(e[2], 12340);
    Test.assertEqual(e[3], 450);
    c.handle({"t" => "q"});
    var hi = h.last("hi");
    Test.assert(hi != null && (hi["sh"] as Array).size() == 1);
    Test.assert(hi["id"] == null);
    TestCore.done();
    return true;
}

//! 515.2: Voll heißt `x full`, außer die neue ersetzt eine (`rp`); die
//! ersetzte geht erst, wenn die neue ganz da ist.
(:test)
function shelfFullAsksReplace(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.shelfLine(c, "A", null, 2);
    TestCore.shelfLine(c, "B", null, 2);
    TestCore.shelfLine(c, "C", null, 2);
    Test.assertEqual(TestCore.shelfIds(), "A,B,C");
    TestCore.shelfLine(c, "D", null, 2);
    var x = h.last("x");
    Test.assert(x != null && "D".equals(x["id"]) && "full".equals(x["c"]));
    Test.assertEqual(TestCore.shelfIds(), "A,B,C");
    TestCore.shelfLine(c, "D", "B", 1);
    Test.assertEqual(TestCore.shelfIds(), "A,B,C");
    TestCore.shelfLine(c, "D", "B", 2);
    Test.assertEqual(TestCore.shelfIds(), "A,C,D");
    Test.assert("t".equals(c.route.id));
    TestCore.done();
    return true;
}

//! 515.3: An der Uhr wählen und starten, ohne Handy: Aktionsmenü →
//! „Gespeicherte Routen" → die Route lädt im nächsten Takt, ohne Frage.
(:test)
function shelfStartsWithoutPhone(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.shelfLine(c, "A", null, 2);
    TestCore.shelfLine(c, "B", null, 2);
    h.link = false;
    var a = c.actions();
    Test.assert(a.size() == 3 && a[1] == :shelf);
    c.actionChoice(:shelf);
    Test.assert(h.lastMenu() == :shelf);
    var before = h.sent.size();
    c.shelfChoice(1);
    TestCore.run(c, h, 1000);
    Test.assert("B".equals(c.route.id) && c.route.isReady() && !c.free);
    Test.assert(!c.ui.asking());
    Test.assertEqual(h.sent.size(), before);
    Test.assertEqual(TestCore.shelfIds(), "A,B");
    TestCore.done();
    return true;
}

//! 515.4: Das Handy nimmt eine Route aus der Ablage (`sd`); die Antwort
//! sagt, was bleibt. Ohne Ablage fehlt der Punkt im Menü.
(:test)
function shelfRemoveFromPhone(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.shelfLine(c, "A", null, 2);
    c.handle({"t" => "sd", "id" => "A"});
    Test.assertEqual(TestCore.shelfIds(), "");
    var sh = h.last("sh");
    Test.assert(sh != null && (sh["l"] as Array).size() == 0);
    Test.assertEqual(c.actions().size(), 2);
    TestCore.done();
    return true;
}

//! 515.5: Eine gestartete Route der Ablage übersteht einen Neustart (sie
//! lädt wieder, die Ablage bleibt); stürzt sie zweimal ab, ist sie auch aus
//! der Ablage weg.
(:test)
function shelfSurvivesRestart(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.shelfLine(c, "A", null, 2);
    TestCore.shelfLine(c, "B", null, 2);
    c.shelfChoice(0);
    TestCore.run(c, h, 1000);
    Test.assert("A".equals(c.route.id));
    c.stop();
    h = new FakeHost();
    c = new WatchCore(h);
    c.start();
    c.startChoice(:last);
    TestCore.run(c, h, 1000);
    Test.assert("A".equals(c.route.id) && c.route.isReady());
    Test.assertEqual(TestCore.shelfIds(), "A,B");
    // Zweimal ohne sauberes Ende, solange sie neu ist.
    c.shelfChoice(1);
    TestCore.run(c, h, 1000);
    Test.assert("B".equals(c.route.id));
    c = new WatchCore(h);
    c.start();
    c.startChoice(:last);
    TestCore.run(c, h, 1000);
    c = new WatchCore(h);
    Test.assertEqual(TestCore.shelfIds(), "A");
    Test.assert(PhoneRoute.currentId() == null);
    TestCore.done();
    return true;
}

//! 515.6: Eine neue Route der Navigation löscht die Ablage nicht — auch
//! nicht die, die gerade lief; „Route beenden" auch nicht.
(:test)
function shelfSurvivesNavRoute(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.shelfLine(c, "A", null, 2);
    c.shelfChoice(0);
    TestCore.run(c, h, 1000);
    Test.assert("A".equals(c.route.id));
    TestCore.newLine(c, "neu");
    c.startKey();
    TestCore.run(c, h, 1000);
    Test.assert("neu".equals(c.route.id) && c.route.isReady());
    Test.assertEqual(TestCore.shelfIds(), "A");
    c.actionChoice(:endRoute);
    Test.assert(c.free);
    Test.assertEqual(TestCore.shelfIds(), "A");
    c.shelfChoice(0);
    TestCore.run(c, h, 1000);
    Test.assert("A".equals(c.route.id) && c.route.isReady() && !c.free);
    TestCore.done();
    return true;
}

//! 515.7: Startet man aus der Ablage, während eine Route vom Handy läuft,
//! hört das Handy „beendet" für die alte; abseits ohne Handy sagt die
//! Infofläche „ohne Handy".
(:test)
function shelfEndsPhoneRoute(logger as Logger) as Boolean {
    var h = new FakeHost();
    var c = TestCore.loaded(h);
    TestCore.newLine(c, "neu");
    c.startKey();
    TestCore.run(c, h, 1000);
    Test.assert("neu".equals(c.route.id));
    TestCore.shelfLine(c, "A", null, 2);
    c.shelfChoice(0);
    var e = h.last("e");
    Test.assert(e != null && "neu".equals(e["id"]));
    TestCore.run(c, h, 1000);
    Test.assert("A".equals(c.route.id));
    TestCore.fix(c, h, 1);
    Test.assert(!c.ui.noPhone);
    h.link = false;
    TestCore.fix(c, h, 2);
    Test.assert(c.ui.noPhone);
    TestCore.done();
    return true;
}
