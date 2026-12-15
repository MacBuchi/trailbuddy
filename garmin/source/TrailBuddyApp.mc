import Toybox.Application;
import Toybox.Attention;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

//! TrailBuddy auf der Uhr (docs/konzept-garmin.md). Der Ablauf — Route
//! vom Handy, Warten beim Start, die Frage nach einer neuen Linie, die
//! Aufzeichnung an den Tasten, das Beenden und die Fahrt ans Handy — steht
//! in [WatchCore] (#508) und ist dort Unit-Test. Diese Klasse ist nur der
//! Wirt: ein Timer, GPS und Sensoren, Garmin Connect, Vibration, Menüs und
//! die Ansicht.
//!
//! Eigenes GPS, keine Garmin-Aktivität (kein ActivityRecording, Konzept
//! 4), kein Netz. Ohne Route vom Handy im Entwicklerbau die erfundene
//! Testroute aus der Ressource (G1), im Store-Bau die freie Fahrt (#484,
//! `tool/garmin_build.sh --store`).
class TrailBuddyApp extends Application.AppBase {
    var core as WatchCore;
    hidden var _view as NavView?;
    //! Der eine Timer des Ablaufs ([WatchCore.pace]).
    hidden var _timer as Timer.Timer?;
    //! Die erste Ansicht steht: ab da wechselt [newView] sie aus.
    hidden var _shown as Boolean = false;

    function initialize() {
        AppBase.initialize();
        if (self has :benchWipe) { benchWipe(); }
        core = new WatchCore(self);
    }

    function onStart(state as Dictionary?) as Void {
        // Der Puls vom Handgelenk für die Seite „Fahrt" (bleibt auf der Uhr).
        if (Sensor has :setEnabledSensors) {
            Sensor.setEnabledSensors([Sensor.SENSOR_HEARTRATE]);
        }
        if (Communications has :registerForPhoneAppMessages) {
            Communications.registerForPhoneAppMessages(method(:onPhone));
        }
        core.start();
    }

    function onStop(state as Dictionary?) as Void {
        pace(0);
        core.stop();
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        _shown = true;
        var v = _view as NavView;
        return [v, new NavDelegate()];
    }

    // --- Der Wirt des Ablaufs ([WatchCore]) ---------------------------------

    (:nobench)
    function now() as Number {
        return System.getTimer();
    }

    //! Der Takt des Ablaufs: alle [ms] ein [WatchCore.tick], 0 = keiner.
    function pace(ms as Number) as Void {
        var t = _timer;
        if (t != null) { t.stop(); }
        _timer = null;
        if (ms <= 0) { return; }
        t = new Timer.Timer();
        _timer = t;
        t.start(method(:onTick), ms, true);
    }

    (:nobench)
    function onTick() as Void {
        core.tick();
    }

    //! Im Kettenstand misst jeder Takt den Speicher mit — die Spitze liegt
    //! mitten im Dekodieren und beim Routenwechsel, nicht dann, wenn der
    //! Treiber fragt (#510).
    (:bench)
    function onTick() as Void {
        core.tick();
        benchPeak();
    }

    //! Ein Handy, das Nachrichten nehmen kann: Sonst füllte jede Nachricht
    //! die Warteschlange („transmit queue full").
    function connected() as Boolean {
        return (Communications has :registerForPhoneAppMessages) && System.getDeviceSettings().phoneConnected;
    }

    //! Freier Speicher der App, vor jedem Teil der Fahrt.
    function freeMemory() as Number {
        return System.getSystemStats().freeMemory;
    }

    //! An das Handy: einfach, „beendet" ([WatchCore.SEND_END]) oder ein
    //! Stück der Fahrt ([WatchCore.SEND_RIDE]) — die beiden melden zurück.
    (:nobench)
    function send(msg as Dictionary, kind as Number) as Void {
        transmit(msg, ackFor(kind));
    }

    hidden function ackFor(kind as Number) as Communications.ConnectionListener {
        return kind == WatchCore.SEND_END ? new EndAck()
            : (kind == WatchCore.SEND_RIDE ? new RideAck() : new PhoneAck());
    }

    //! Auf der Uhr und im Store-Paket über Garmin Connect.
    (:nosim)
    hidden function transmit(msg as Dictionary, ack as Communications.ConnectionListener) as Void {
        Communications.transmit(msg, null, ack);
    }

    //! Im Simulator (`--test`, `--demo`, `--run`) nichts: Er meldet ein
    //! verbundenes Handy, und ohne ADB öffnete der erste `transmit` bei
    //! jedem Lauf den Dialog „There is no data connection" (Betreiber
    //! 2026-11-07). Es gilt als gescheitert: Das Beenden wartet dann nicht,
    //! und eine Fahrt bleibt in der Warteschlange.
    (:sim)
    hidden function transmit(msg as Dictionary, ack as Communications.ConnectionListener) as Void {
        ack.onError();
    }

    //! Kurz für „neue Route da", Tasten und Marken; lang einmal beim
    //! Abkommen (Entscheidung 3) — deutlich verschieden, kein Ton.
    function vibrate(long as Boolean) as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([long ? new Attention.VibeProfile(100, 700) : new Attention.VibeProfile(50, 200)]);
        }
    }

    hidden function str(id as ResourceId) as String {
        return WatchUi.loadResource(id) as String;
    }

    //! Die Menüs: `:pause` Weiter · Speichern · Verwerfen, `:trail` nach
    //! „Trail endet" Behalten · Verwerfen, `:quit` beenden?, `:discard`
    //! Fahrt verwerfen? (ersetzt das Menü der Pause), `:action` das
    //! Aktionsmenü (langes HOCH, #513), `:zoom` die Zoomstufen.
    (:nobench)
    function menu(kind as Symbol) as Void {
        if (kind == :start) {
            startMenu();
            return;
        }
        if (kind == :close) {
            // Das Startmenü geht, weil eine Route vom Handy kommt (#672).
            if (_startOpen) {
                _startOpen = false;
                WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            }
            return;
        }
        if (kind == :action) {
            actionMenu();
            return;
        }
        if (kind == :zoom) {
            zoomMenu();
            return;
        }
        if (kind == :shelf) {
            shelfMenu();
            return;
        }
        if (kind == :discard) {
            WatchUi.switchToView(new WatchUi.Confirmation(str(Rez.Strings.DiscardRide)),
                new DiscardDelegate(), WatchUi.SLIDE_IMMEDIATE);
            return;
        }
        if (kind == :quit) {
            WatchUi.pushView(new WatchUi.Confirmation(str(core.free ? Rez.Strings.AppQuit : Rez.Strings.Quit)),
                new QuitDelegate(), WatchUi.SLIDE_IMMEDIATE);
            return;
        }
        var m;
        if (kind == :trail) {
            m = new WatchUi.Menu2({:title => str(Rez.Strings.TrailEnd)});
            m.addItem(new WatchUi.MenuItem(str(Rez.Strings.Keep), null, :keep, null));
            m.addItem(new WatchUi.MenuItem(str(Rez.Strings.Discard), null, :drop, null));
            WatchUi.pushView(m, new MenuDelegate(:trail), WatchUi.SLIDE_IMMEDIATE);
            return;
        }
        m = new WatchUi.Menu2({:title => str(Rez.Strings.RecPaused)});
        m.addItem(new WatchUi.MenuItem(str(Rez.Strings.Resume), null, :resume, null));
        m.addItem(new WatchUi.MenuItem(str(Rez.Strings.Save), core.free ? null : str(Rez.Strings.EndsNav), :save, null));
        m.addItem(new WatchUi.MenuItem(str(Rez.Strings.Discard), null, :discard, null));
        WatchUi.pushView(m, new MenuDelegate(:pause), WatchUi.SLIDE_IMMEDIATE);
    }

    //! Das Startmenü steht noch (#672) — das Handy kann es wegnehmen.
    hidden var _startOpen as Boolean = false;
    function startClosed() as Void { _startOpen = false; }

    //! Das Startmenü (#672): Freie Fahrt · Letzte Route (Name, km) · die
    //! Routen der Ablage. START nimmt, ZURÜCK heißt freie Fahrt. Im
    //! Vorführmodus gleich die letzte Route (die Testroute), sonst sähen
    //! die Bilder nur das Menü.
    (:nobench)
    hidden function startMenu() as Void {
        if (self has :startDemo) {
            core.startChoice(:last);
            return;
        }
        var m = new WatchUi.Menu2({:title => str(Rez.Strings.AppName)});
        m.addItem(new WatchUi.MenuItem(str(Rez.Strings.StartFree), null, :free, null));
        var last = core.lastRoute();
        if (last != null || (PhoneRoute.currentId() == null && hasTestRoute())) {
            m.addItem(new WatchUi.MenuItem(last != null ? last[0] as String : str(Rez.Strings.StartLast),
                last != null ? routeLabel(last[1], last[2]) : null, :last, null));
        }
        var l = PhoneRoute.shelf();
        for (var k = 0; k < l.size(); k++) {
            var e = l[k] as Array;
            m.addItem(new WatchUi.MenuItem(e[2] as String, routeLabel(e[3], e[4]), k, null));
        }
        _startOpen = true;
        WatchUi.pushView(m, new MenuDelegate(:start), WatchUi.SLIDE_IMMEDIATE);
    }

    //! „12,4 km · 640 hm" aus Metern und Höhenmetern.
    (:nobench)
    hidden function routeLabel(len as Object?, hm as Object?) as String {
        var km = (len instanceof Number ? len : 0) / 100;
        return km / 10 + str(Rez.Strings.DecimalSep) + km % 10 + " km · " + (hm instanceof Number ? hm : 0) + " hm";
    }

    //! Das Aktionsmenü (#513): nur die Punkte, die gerade gehen
    //! ([WatchCore.actions]).
    (:nobench)
    hidden function actionMenu() as Void {
        var m = new WatchUi.Menu2({:title => str(Rez.Strings.AppName)});
        var a = core.actions();
        for (var i = 0; i < a.size(); i++) {
            if (a[i] == :zoom) {
                m.addItem(new WatchUi.MenuItem(str(Rez.Strings.Zoom), zoomLabel(core.ui.zoomMode()), :zoom, null));
            } else if (a[i] == :shelf) {
                m.addItem(new WatchUi.MenuItem(str(Rez.Strings.Shelf), null, :shelf, null));
            } else if (a[i] == :endRoute) {
                m.addItem(new WatchUi.MenuItem(str(Rez.Strings.EndRoute), null, :endRoute, null));
            }
        }
        addDiagnosis(m);
        WatchUi.pushView(m, new MenuDelegate(:action), WatchUi.SLIDE_IMMEDIATE);
    }

    (:diag)
    hidden function addDiagnosis(m as WatchUi.Menu2) as Void {
        m.addItem(new WatchUi.MenuItem(str(Rez.Strings.Diagnosis), null, :diagnosis, null));
    }

    (:nodiag)
    hidden function addDiagnosis(m as WatchUi.Menu2) as Void {}

    (:diag)
    function showDiagnosis() as Void {
        WatchUi.switchToView(new ShelfDiagnosisView(), new ShelfDiagnosisDelegate(), WatchUi.SLIDE_IMMEDIATE);
    }

    (:nodiag)
    function showDiagnosis() as Void {}

    //! Von selbst · 135 m · 203 m · 540 m; die jetzige Wahl hat den Fokus.
    (:nobench)
    hidden function zoomMenu() as Void {
        var m = new WatchUi.Menu2({:title => str(Rez.Strings.Zoom)});
        for (var z = NavView.ZOOM_AUTO; z < NavView.ZOOM_MPP.size(); z++) {
            m.addItem(new WatchUi.MenuItem(zoomLabel(z), null, z, null));
        }
        m.setFocus(core.ui.zoomMode() - NavView.ZOOM_AUTO);
        WatchUi.switchToView(m, new MenuDelegate(:zoom), WatchUi.SLIDE_IMMEDIATE);
    }

    //! Die Ablage (#515): je Route Name, darunter km und hm aus dem Eintrag
    //! — nichts wird dafür dekodiert. Die Kennung ist die Stelle.
    (:nobench)
    hidden function shelfMenu() as Void {
        var m = new WatchUi.Menu2({:title => str(Rez.Strings.Shelf)});
        var l = PhoneRoute.shelf();
        for (var k = 0; k < l.size(); k++) {
            var e = l[k] as Array;
            m.addItem(new WatchUi.MenuItem(e[2] as String, routeLabel(e[3], e[4]), k, null));
        }
        WatchUi.switchToView(m, new MenuDelegate(:shelf), WatchUi.SLIDE_IMMEDIATE);
    }

    //! Eine Stufe heißt nach dem, was die Karte voraus zeigt (135 px):
    //! „135 m", „203 m", „540 m" — Zahlen statt Wörter sparen Texte.
    hidden function zoomLabel(z as Number) as String {
        return z < 0 ? str(Rez.Strings.ZoomAuto) : (135 * NavView.ZOOM_MPP[z]).toNumber() + " m";
    }

    function exit() as Void {
        System.exit();
    }

    //! GPS an (Route fertig geladen, auch in der freien Fahrt) oder aus
    //! (Wechsel, Ende). Der Vorführmodus spielt statt GPS seine Szenen.
    function gps(on as Boolean, free as Boolean) as Void {
        if ((self has :startDemo) && !free) {
            if (on) { startDemo(); }
            return;
        }
        Position.enableLocationEvents(on ? Position.LOCATION_CONTINUOUS : Position.LOCATION_DISABLE,
            method(:onPosition));
    }

    //! Gibt es eine Testroute (Entwicklerbau)? Das Startmenü bietet sie als
    //! letzte Route an, ohne sie zu laden (#672).
    (:testroute)
    function hasTestRoute() as Boolean { return true; }
    (:store)
    function hasTestRoute() as Boolean { return false; }

    //! Ohne Route vom Handy, im Entwicklerbau: die erfundene Testroute.
    (:testroute)
    function fallback() as NavRoute? {
        return NavRoute.fromDict(WatchUi.loadResource(Rez.JsonData.Route) as Dictionary);
    }

    //! Ohne Route vom Handy, im Store-Bau: keine erfundene Runde um die
    //! eigene Position, sondern die freie Fahrt (#484). Die Testroute
    //! liegt gar nicht im Paket (`tool/garmin_build.sh --store`).
    (:store)
    function fallback() as NavRoute? {
        // Nur für den Simulator: am Gerät ist die Konsole still.
        System.println("Store-Bau: freie Fahrt, keine Route im Paket (#484)");
        return null;
    }

    //! Die Ansicht zur Route des Ablaufs; nach dem Start tritt sie an die
    //! Stelle der alten.
    function newView(c as WatchCore) as NavView {
        var v = new NavView(c.route, c.stats, c.log);
        _view = v;
        if (_shown) { WatchUi.switchToView(v, new NavDelegate(), WatchUi.SLIDE_IMMEDIATE); }
        return v;
    }

    function compass() as Float? {
        var sensor = Sensor.getInfo();
        return sensor has :heading ? sensor.heading : null;
    }

    // --- Ereignisse an den Ablauf -------------------------------------------

    //! Eine Nachricht vom Handy.
    (:nobench)
    function onPhone(msg as Communications.PhoneAppMessage) as Void {
        var d = msg.data;
        if (d instanceof Dictionary) { core.handle(d); }
    }

    //! Ein eigener Fix: Höhe vom Barometer, sonst vom GPS; Kompass und Puls.
    function onPosition(info as Position.Info) as Void {
        var loc = info.position;
        var deg = loc != null ? loc.toDegrees() : null;
        var sensor = Sensor.getInfo();
        var alt = sensor has :altitude && sensor.altitude != null ? sensor.altitude : info.altitude;
        core.ownFix(deg != null ? deg[0].toDouble() : null, deg != null ? deg[1].toDouble() : 0.0d,
            info.accuracy, info.heading, info.speed, alt,
            sensor has :heartRate ? sensor.heartRate : null, compass(), Time.now().value());
    }

    // --- Der Kettenstand (S5, #527, nur `tool/garmin_build.sh --bench`) -----
    //
    // Der Simulator lässt sich von außen nicht an den Tasten drücken und
    // hat ohne abgespielte Spur kein GPS. Im Bench-Bau nimmt die Uhr deshalb
    // über den normalen Kanal Ereignisse für den Ablaufkern an und meldet
    // danach ihren Stand. Alles andere — Garmin Connect über adb, die
    // Brücke, die App am Handy — ist echt. Der normale Bau schließt
    // `(:bench)` aus (monkey.jungle), dort gelten die `(:nobench)`-Fassungen.
    //
    //   `{t: "_k", k}`        Taste oder Menüpunkt: start, back, resume,
    //                         save, discard, keep, drop, yes, no; langes
    //                         HOCH `menu`, im Aktionsmenü `zoom`,
    //                         `end_route`, in den Zoomstufen `z-1` … `z2`
    //   `{t: "_f", la, lo, dt, sp}`  eigene Fixe (1e-5°), je dt Sekunden
    //   `{t: "_t", ms}`       die Uhr des Ablaufs springt vor, dann ein Takt
    //   `{t: "_x", drop}`     Nachrichten dieser Art nicht senden (der
    //                         gewollte Bruch: „die Uhr antwortet nie ok")
    //   `{t: "_e", p, n}`     die nächsten n Sendungen von Teil p der Fahrt
    //                         scheitern (`onError`, #666)
    //   `{t: "_l", n}`        eine erfundene Fahrt aus n Stücken wartet
    //                         (7 Stücke = 3 Nachrichten, #666)
    //   `{t: "_s"}`           nur den Stand melden
    //   `{t: "_r"}`           der nächste Start (binnen 2 min) behält den
    //                         Speicher (der Treiber startet neu, #510)
    //   `{t: "_z"}`           ein echter Absturz (Index außerhalb, „IQ!"),
    //                         ohne onStop; der nächste Start behält den
    //                         Speicher — der Absturz-Ring kommt im „hallo"
    //
    // Antwort auf jedes Ereignis: `{t: "_s", rec, wait, free, ready, id,
    // ask, closing, q, menu, fx, pend?, mem, peak, tot}` — `fx` Fixe, die
    // noch anstehen (auf `_f` erst, wenn alle verarbeitet sind), `mem`
    // belegter Speicher, `peak` die Spitze seit dem Start (je Takt
    // gemessen), `tot` der ganze (#510).

    (:bench) hidden var _shift as Number = 0;
    (:bench) hidden var _fixT as Number = 0;
    (:bench) hidden var _drop as String? = null;
    (:bench) hidden var _failP as Number = -1;
    (:bench) hidden var _failN as Number = 0;
    //! Das Menü, das die Uhr gerade zeigen würde ("" keins).
    (:bench) hidden var _benchMenu as String = "";
    (:bench) hidden var _fixTimer as Timer.Timer?;
    (:bench) hidden var _fixLa as Array? = null;
    (:bench) hidden var _fixLo as Array? = null;
    (:bench) hidden var _fixI as Number = 0;
    (:bench) hidden var _fixDt as Number = 5;
    (:bench) hidden var _fixSp as Float = 5.0;
    (:bench) hidden var _peak as Number = 0;

    (:bench)
    hidden function benchPeak() as Void {
        var m = System.getSystemStats().usedMemory;
        if (m > _peak) { _peak = m; }
    }

    //! Der Simulator behält den Speicher der Uhr zwischen Läufen: Eine
    //! Fahrt aus einem abgebrochenen Lauf kam als laufende Aufzeichnung
    //! zurück, START hieß dann Pause (2026-11-11). Jeder Lauf beginnt leer.
    (:bench)
    function benchWipe() as Void {
        // Nur ein frischer Merker (2 min): Einer aus einem abgebrochenen
        // Lauf ließ sonst den nächsten Lauf mit altem Speicher beginnen.
        var keep = Application.Storage.getValue("benchKeep");
        Application.Storage.deleteValue("benchKeep");
        if (keep instanceof Number && Time.now().value() - keep < 120) {
            System.println("bench keep");
            return;
        }
        Application.Storage.clearValues();
        System.println("bench wipe");
    }

    (:bench)
    function now() as Number {
        return System.getTimer() + _shift;
    }

    (:bench)
    function send(msg as Dictionary, kind as Number) as Void {
        var t = msg["t"];
        var drop = _drop;
        if (drop != null && drop.equals(t)) {
            System.println("bench drop " + t);
            return;
        }
        if (_failN > 0 && "w".equals(t) && msg["p"] == _failP) {
            _failN--;
            System.println("bench fail w " + _failP);
            ackFor(kind).onError();
            return;
        }
        System.println("bench tx " + t + ("w".equals(t) ? " " + msg["p"] : ""));
        transmit(msg, ackFor(kind));
    }

    //! Kein Menü auf dem Bildschirm: Der Treiber wählt mit `_k`, und `_s`
    //! sagt ihm, welches stünde.
    (:bench)
    function menu(kind as Symbol) as Void {
        if (kind == :close) {
            if ("start".equals(_benchMenu)) { _benchMenu = ""; }
            return;
        }
        _benchMenu = kind == :pause ? "pause" : (kind == :trail ? "trail" : (kind == :quit ? "quit"
            : (kind == :action ? "action" : (kind == :zoom ? "zoom" : (kind == :shelf ? "shelf"
            : (kind == :start ? "start" : "discard"))))));
        System.println("bench menu " + _benchMenu);
    }

    (:bench)
    function onPhone(msg as Communications.PhoneAppMessage) as Void {
        var d = msg.data;
        if (!(d instanceof Dictionary)) { return; }
        var t = d["t"];
        System.println("bench rx " + t);
        if (t instanceof String && t.length() == 2 && "_".equals(t.substring(0, 1))) {
            bench(t, d);
            return;
        }
        core.handle(d);
    }

    (:bench)
    hidden function bench(t as String, d as Dictionary) as Void {
        if ("_k".equals(t)) {
            var k = d["k"];
            if (k instanceof String) { benchKey(k); }
        } else if ("_f".equals(t)) {
            // Der Stand kommt, wenn der letzte Fix verarbeitet ist.
            benchFixes(d);
            return;
        } else if ("_t".equals(t)) {
            var ms = d["ms"];
            if (ms instanceof Number) { _shift += ms; }
            core.tick();
        } else if ("_x".equals(t)) {
            var x = d["drop"];
            _drop = x instanceof String ? x : null;
        } else if ("_e".equals(t)) {
            var fp = d["p"];
            var fn = d["n"];
            _failP = fp instanceof Number ? fp : -1;
            _failN = fn instanceof Number ? fn : 0;
        } else if ("_l".equals(t)) {
            var n = d["n"];
            if (n instanceof Number) { benchLongRide(n); }
        } else if ("_r".equals(t) || "_z".equals(t)) {
            Application.Storage.setValue("benchKeep", Time.now().value());
            if ("_z".equals(t)) {
                System.println("bench crash");
                var a = [] as Array<Number>;
                a[d.size()] = 0;
            }
        }
        benchState();
    }

    //! Eine erfundene Fahrt aus [n] vollen Stücken nach Norden, am Äquator
    //! (keine echte Spur, A7), wie [RideLog] sie ablegt.
    (:bench)
    hidden function benchLongRide(n as Number) as Void {
        var id = "bench" + n;
        var t0 = Time.now().value() - n * RideLog.CHUNK_POINTS * RideLog.EVERY_S;
        for (var k = 0; k < n; k++) {
            var c = [k * 3000, 100, t0 + k * RideLog.CHUNK_POINTS * RideLog.EVERY_S, 4000, 0] as Array<Number>;
            for (var i = 1; i < RideLog.CHUNK_POINTS; i++) {
                c.add(50 << 16);
                c.add(RideLog.EVERY_S << 16);
            }
            Application.Storage.setValue(RideLog.key(id, k), c);
        }
        RideLog.enqueue(id, n, n * RideLog.CHUNK_POINTS);
        System.println("bench long ride " + id);
    }

    (:bench)
    hidden function benchKey(k as String) as Void {
        var c = core;
        var m = _benchMenu;
        if ("start".equals(k)) {
            c.startKey();
        } else if ("back".equals(k)) {
            c.backKey();
        } else if ("up".equals(k) || "down".equals(k)) {
            c.pageKey("up".equals(k));
        } else if ("resume".equals(k) || "save".equals(k) || "discard".equals(k)) {
            _benchMenu = "";
            c.pauseChoice("resume".equals(k) ? :resume : ("save".equals(k) ? :save : :discard));
        } else if ("keep".equals(k) || "drop".equals(k)) {
            _benchMenu = "";
            c.trailChoice("keep".equals(k));
        } else if ("yes".equals(k)) {
            _benchMenu = "";
            if ("quit".equals(m)) { c.quit(); } else if ("discard".equals(m)) { c.discardRide(); }
        } else if ("no".equals(k)) {
            _benchMenu = "";
            c.confirmNo();
        } else if ("menu".equals(k)) {
            c.menuKey();
        } else if ("free".equals(k) || "last".equals(k)) {
            // Das Startmenü (#672).
            _benchMenu = "";
            c.startChoice("free".equals(k) ? :free : :last);
        } else if ("zoom".equals(k) || "end_route".equals(k) || "shelf".equals(k)) {
            _benchMenu = "";
            c.actionChoice("zoom".equals(k) ? :zoom : ("shelf".equals(k) ? :shelf : :endRoute));
        } else if (k.length() > 1 && "s".equals(k.substring(0, 1))) {
            // `s<k>`: Route k der Ablage (#515).
            var sk = k.substring(1, null).toNumber();
            if ("start".equals(m)) { c.startChoice(sk); } else { c.shelfChoice(sk); }
            _benchMenu = "";
        } else if (k.length() > 1 && "z".equals(k.substring(0, 1))) {
            _benchMenu = "";
            var z = k.substring(1, null).toNumber();
            if (z != null) { c.actionChoice(z); }
        }
    }

    //! Eigene Fixe wie vom GPS, gute Qualität, je `dt` Sekunden später —
    //! auch die Uhr des Ablaufs geht so weit vor. Einer je Ereignis wie am
    //! Gerät (ein eigener Takt, 50 ms): alle in einem Ereignis brachen den
    //! Watchdog (`NavTracker.update` über die ganze Linie, 2026-11-11).
    (:bench)
    hidden function benchFixes(d as Dictionary) as Void {
        var la = d["la"];
        var lo = d["lo"];
        if (!(la instanceof Array) || !(lo instanceof Array) || la.size() != lo.size()) { return; }
        _fixLa = la;
        _fixLo = lo;
        _fixI = 0;
        _fixDt = d["dt"] instanceof Number ? d["dt"] as Number : 5;
        _fixSp = d["sp"] instanceof Number ? (d["sp"] as Number).toFloat() : 5.0;
        if (_fixT == 0) { _fixT = Time.now().value(); }
        var t = _fixTimer;
        if (t == null) {
            t = new Timer.Timer();
            _fixTimer = t;
        }
        t.start(method(:benchFixStep), 50, true);
    }

    (:bench)
    function benchFixStep() as Void {
        var la = _fixLa as Array;
        var lo = _fixLo as Array;
        if (_fixI >= la.size()) {
            (_fixTimer as Timer.Timer).stop();
            benchState();
            return;
        }
        _fixT += _fixDt;
        _shift += _fixDt * 1000;
        core.ownFix((la[_fixI] as Number).toDouble() / 100000.0d, (lo[_fixI] as Number).toDouble() / 100000.0d,
            Position.QUALITY_GOOD, null, _fixSp, null, null, null, _fixT);
        _fixI++;
    }

    (:bench)
    hidden function benchState() as Void {
        var c = core;
        var m = {"t" => "_s", "rec" => c.log.state(), "wait" => c.wait, "free" => c.free,
            "ready" => c.route.isReady(), "id" => c.route.id, "ask" => c.pendingId != null && c.swapAt != 0,
            "closing" => c.closing, "q" => RideLog.queue().size(), "menu" => _benchMenu,
            "fx" => _fixLa == null ? 0 : (_fixLa as Array).size() - _fixI} as Dictionary;
        m["np"] = c.route.size();
        m["br"] = c.route.brAt.size();
        m["k"] = c.route.lastRefinement;
        m["p"] = Math.round(c.tracker.alongM()).toNumber();
        // Speicher (#510): jetzt, die Spitze seit dem Start, das Ganze.
        benchPeak();
        var st = System.getSystemStats();
        m["mem"] = st.usedMemory;
        m["peak"] = _peak;
        m["tot"] = st.totalMemory;
        var p = c.pendingId;
        if (p != null) { m["pend"] = p; }
        transmit(m, new PhoneAck());
    }

    (:demo) hidden var _demoTimer as Timer.Timer?;
    (:demo) hidden var _demoScene as Number = 0;
    (:demo) hidden var _demoMs as Number = 0;
    (:demo) hidden var _demoLastId as String = "";
    (:demo) hidden var _demoAsked as String = "";

    //! Der Empfang im Vorführmodus: nächstes Stück, -1 ohne Empfang.
    (:demo) hidden var _demoRx as Number = -1;
    (:demo) hidden var _demoRound as Number = 0;
    //! Gerade, damit die Höhen-Paare aufgehen. So bleibt Platz für
    //! Höhen und Stummel neben der geladenen Route im Simulator.
    (:demo) static const DEMO_PART_POINTS = 200;

    //! Der Simulator behält seinen Speicher zwischen Läufen: ohne diese
    //! Runde sähe das Szenario die Routen und Fahrten des letzten.
    (:demo)
    function demoWipe() as Void {
        PhoneRoute.clear("a");
        PhoneRoute.clear("b");
        Application.Storage.deleteValue("cur");
        Application.Storage.deleteValue("bad");
        Application.Storage.deleteValue("risk");
        var q = RideLog.queue();
        for (var i = 0; i < q.size(); i++) { RideLog.drop(q[i][0] as String, q[i][1] as Number); }
        var wo = Application.Storage.getValue("wo");
        if (wo instanceof Array && wo.size() == 3 && wo[0] instanceof String && wo[1] instanceof Number) {
            RideLog.drop(wo[0] as String, (wo[1] as Number) + 1);
        }
        Application.Storage.deleteValue("rq");
        Application.Storage.deleteValue("wo");
    }

    (:demo)
    function startDemo() as Void {
        if (_demoTimer != null) { return; } // nach einem Wechsel läuft er schon
        demoWipe();
        _demoTimer = new Timer.Timer();
        // Das erste Bild ohne Fix: die Übersicht, wie am Gerät vor dem GPS
        // (dort brach sie den Watchdog, CIQ_LOG.YML 2026-11-05).
        (_demoTimer as Timer.Timer).start(method(:demoTick), 4000, true);
    }

    //! Was nur die Ansicht zeigen kann: die Szenen (Anfahrt, Trail,
    //! abseits, angekommen, weitab), der Speicher je Bild, der Empfang in
    //! Stücken und die Frage nach der neuen Linie. Die Abläufe selbst
    //! prüfen die Unit-Tests des Ablaufkerns (#508).
    (:demo)
    function demoTick() as Void {
        var c = core;
        var route = c.route;
        // Jeder Wechsel auf die Konsole: ohne ihn sähe man ihn nur, wenn
        // zufällig ein Rahmen dazwischen fällt.
        if (route.isReady() && !route.id.equals(_demoLastId)) {
            _demoLastId = route.id;
            System.println("demo Linie jetzt " + route.id + ", " + route.size() + " pts");
        }
        var pid = c.pendingId;
        if (pid != null && c.ui.asking() && !pid.equals(_demoAsked)) {
            _demoAsked = pid;
            System.println("demo 501 Frage steht, Linie " + route.id + ", neue wartet als " + pid);
        }
        if (_demoRx >= 0) {
            demoFeed();
            return;
        }
        if (!route.isReady()) { return; } // lädt gerade (nach dem Wechsel)
        System.println("demo frame " + route.size() + " pts, Linie " + route.id
            + (c.ui.asking() ? ", Frage nach neuer Linie steht" : ""));
        var scenes = DemoScenes.scenes(route);
        var sc = scenes[_demoScene % scenes.size()];
        _demoScene++;
        if (_demoScene % scenes.size() == 1) {
            c.tracker = new NavTracker(route); // „angekommen" bleibt sonst stehen
        }
        var tracker = c.tracker;
        var stats = c.stats;
        // Vor jeder Szene auf der Linie ein Fix mitten im Trail davor, damit
        // die Zusammenfassung befahrene Trails hat.
        if (route.secFrom.size() > 0) {
            var k = route.nextSection(sc[0]);
            k = k < 0 ? route.secFrom.size() - 1 : (k > 0 ? k - 1 : 0);
            var cum = route.cum;
            var q = route.pointAt((cum[route.secFrom[k]] + cum[route.secTo[k]]) / 2);
            stats.update(q[0], q[1], _demoMs, 0.0, null, null, k);
        }
        var along = sc[0];
        var h = route.bearingAt(along);
        var p = route.pointAt(along);
        // Quer nach rechts der Fahrtrichtung.
        var x = p[0] + sc[1] * Math.cos(h).toFloat();
        var y = p[1] - sc[1] * Math.sin(h).toFloat();
        var s = tracker.update(x - 3 * Math.sin(h).toFloat(), y - 3 * Math.cos(h).toFloat(), h, 6.0, null);
        s = tracker.update(x, y, h, 6.0, null);
        var view = _view as NavView;
        // #498 und #500 im Simulator: welche Ansicht die Szene nimmt und ob
        // die Uhr dem Handy ihren Stand melden würde, sagt die Konsole.
        var drift = tracker.driftM(view.reachM());
        System.println("demo Szene " + (_demoScene - 1) + ": "
            + (s.offRoute ? "abseits " : "auf der Linie ") + Math.round(s.offM) + " m, Sicht "
            + view.reachM() + " m → "
            + (NavView.beyondView(s.offM, view.reachM()) ? "eingepasste Übersicht" : "Kartenausschnitt")
            + (drift == null ? ", keine Meldung" : ", Meldung d " + Math.round(drift) + " m"));
        // Zahlen für die Seiten: erfundene Höhe (steigt stetig) und Puls.
        _demoMs += 4000;
        var demoAlt = 700.0 + _demoMs / 1000.0 * 0.5;
        stats.update(x, y, _demoMs, 6.0, demoAlt, 128 + _demoScene % 20,
            s.offRoute ? -1 : route.sectionAt(s.alongM));
        // Strecke und Fahrzeit wie bis zu dieser Stelle gefahren (die Szenen
        // springen, aus den Fixen käme nichts zusammen).
        stats.distanceM = sc[0];
        stats.movingS = sc[0] / 5.0;
        view.setState(s, 6.0, false);
        // #558: Bestwerte und in zwei Szenen ein Hinweis vom „Handy", damit
        // die Bilder die Zeichen zeigen (Seite „Sprünge" mit Wheelie,
        // Hinweise mit Flugzeug und Stoppie) — sonst sah sie nur das Abbild. Nicht in Szene 0 und nur
        // auf der Karte: Von dort blättert `garmin_sim.sh shots` auf die
        // Zahlenseiten, ein Hinweis läge 3 s über ihren Zellen.
        c.handle({"t" => "b", "on" => 1, "jn" => 7, "ja" => 1200, "wn" => 4, "wl" => 123, "wa" => 38});
        var cueK = (_demoScene - 1) % scenes.size();
        if ((cueK == 1 || cueK == 2) && view.page() == 0) {
            // #612: Der Flug in Szene 1 trägt eine Kennung — `trail` zeigt die
            // Antwortfelder an HOCH und RUNTER. In Szene 2 „antwortet" der
            // Fahrer darauf (`pageKey`), sonst hielte der Hinweis den
            // nächsten 8 s zurück und stünde über „angekommen".
            if (cueK == 2) { c.pageKey(false); }
            c.handle({"t" => "c", "k" => cueK == 1 ? "air" : "st", "v" => cueK == 1 ? 1200 : 800,
                "s" => cueK == 1 ? "1" : null});
        }
        // #519: drei Buddys — nah, weit (am Rand), alt (Ring). Die
        // Testroute liegt am Äquator um 0/0. Die Schilder von #525/#526
        // stehen nicht hier: Die Karte zeigen nur Szene 0–2, und die haben
        // ihre Hinweise schon (auf „angekommen" zeigt die Uhr keins).
        c.handle({"t" => "u", "l" => [[q2(p[1], 40), q2(p[0], 30), "M", 0], [q2(p[1], -900), q2(p[0], 600), "L", 0],
            [q2(p[1], 20), q2(p[0], -60), "A", 300]]});
        c.showBuddies(false);
        // Für die Messung 8.1: Speicher nach jedem Bild in die Konsole.
        var st = System.getSystemStats();
        System.println("demo " + route.size() + " pts scene " + (_demoScene - 1) % scenes.size()
            + " used " + st.usedMemory + " total " + st.totalMemory);
        // Nach den ersten beiden Runden der Szenen kommt dieselbe Route noch
        // einmal „vom Handy", mit neuer Kennung: Empfang, Ablegen, Frage,
        // Wechsel, Dekodieren aus dem Speicher — ohne Bluetooth, mit den
        // Grenzen der fēnix 5.
        if (_demoScene % scenes.size() == 0 && _demoRound < 2) {
            _demoRx = 0;
            _demoRound++;
        }
    }

    //! Meter [m] der Testroute plus [d] m als 1e-5 Grad (am Äquator gut
    //! 1,11 m je Einheit) — für die Buddys des Vorführmodus.
    (:demo)
    hidden function q2(m as Float, d as Number) as Number {
        return ((m + d) / 1.11).toNumber();
    }

    //! Ein Stück der Testroute, wie `WatchRoute.parts` es schickte. Die
    //! Ressource liegt dabei kurz ganz im Speicher — die Messung ist also
    //! strenger als der echte Empfang.
    (:demo)
    function demoFeed() as Void {
        var d = WatchUi.loadResource(Rez.JsonData.Route) as Dictionary;
        var np = d["np"] as Number;
        var k = DEMO_PART_POINTS;
        var n = (np + k - 1) / k;
        var a = _demoRx * k;
        var b = a + k < np ? a + k : np;
        var msg = {"t" => "r", "id" => "demo-" + _demoRound, "p" => _demoRx, "n" => n,
            "pts" => (d["pts"] as Array).slice(a, b)} as Dictionary;
        var ele = d["ele"] as Array?;
        if (ele != null) { msg["ele"] = ele.slice(a / 2, (b + 1) / 2); }
        var br = d["br"] as Array<Number>?;
        if (br != null) {
            var mine = [] as Array<Number>;
            for (var i = 0; i + 1 < br.size(); i += 2) {
                if (br[i] >= a && br[i] < b) { mine.add(br[i]); mine.add(br[i + 1]); }
            }
            if (mine.size() > 0) { msg["br"] = mine; }
        }
        if (_demoRx == 0) {
            msg["v"] = d["v"];
            msg["np"] = np;
            msg["o"] = d["o"];
            if (d["e0"] != null) { msg["e0"] = d["e0"]; }
            if (d["sec"] != null) { msg["sec"] = d["sec"]; }
        }
        d = null;
        ele = null;
        br = null;
        var p = _demoRx;
        _demoRx = p + 1 < n ? p + 1 : -1;
        core.handle(msg);
        var st = System.getSystemStats();
        System.println("demo rx " + p + "/" + n + " err " + PhoneRoute.lastError
            + " used " + st.usedMemory + " total " + st.totalMemory);
    }
}

//! Der Vorführmodus (`tool/garmin_build.sh --demo`, nur Simulator): statt
//! GPS spielt er reihum die Zustände der Ansicht durch — Anfahrt, auf dem
//! Trail, abseits, angekommen —, je zwei Fixe, alle 4 s ein Bild. Im
//! normalen Build schließt monkey.jungle `(:demo)` aus.
(:demo)
class DemoScenes {
    //! [Meter ab Start, Abstand quer zur Linie]
    static function scenes(r as NavRoute) as Array<[Float, Float]> {
        var out = [] as Array<[Float, Float]>;
        var c = r.cum;
        if (r.secFrom.size() > 1) {
            out.add([c[r.secFrom[0]] - 250.0, 0.0]);
            var mid = (c[r.secFrom[1]] + c[r.secTo[1]]) / 2;
            out.add([mid, 0.0]);
            out.add([(c[r.secTo[1]] + c[r.secFrom[r.secFrom.size() > 2 ? 2 : 1]]) / 2, 55.0]);
        } else {
            out.add([r.lengthM * 0.3, 0.0]);
            out.add([r.lengthM * 0.5, 55.0]);
        }
        out.add([r.lengthM - 5.0, 0.0]);
        // #498: weitab von der Linie — zeigt im Simulator die eingefasste
        // Übersicht (weiter als `_reach`, deshalb `drawFit`).
        out.add([r.lengthM * 0.5, 1200.0]);
        return out;
    }
}

//! Der Ablauf hinter den Tasten und Menüs ([WatchCore]).
function watchCore() as WatchCore {
    return (Application.getApp() as TrailBuddyApp).core;
}

//! Ein zweites Menu2 neben der laufenden Karte sprengte den Speicher der
//! fēnix 5. Die Diagnose zeichnet deshalb nur vier Zeilen.
(:diag)
class ShelfDiagnosisView extends WatchUi.View {
    function initialize() { View.initialize(); }

    function onUpdate(dc as Graphics.Dc) as Void {
        var app = Application.getApp() as TrailBuddyApp;
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var font = Graphics.FONT_XTINY;
        var justify = Graphics.TEXT_JUSTIFY_CENTER;
        dc.setColor(TbColors.TEXT_ON_FIELD, TbColors.FIELD);
        dc.clear();
        dc.setColor(TbColors.ROUTE, TbColors.FIELD);
        dc.drawText(cx, cy - 50, Graphics.FONT_SMALL, WatchUi.loadResource(Rez.Strings.Diagnosis) as String, justify);
        dc.setColor(TbColors.TEXT_ON_FIELD, TbColors.FIELD);
        dc.drawText(cx, cy - 20, font, "v" + TbVersion.VERSION + " · BT " + (app.connected() ? "+" : "-"), justify);
        dc.drawText(cx, cy + 2, font, (WatchUi.loadResource(Rez.Strings.DiagnosisPart) as String) + ": " + app.core.shelfDiagPart, justify);
        dc.drawText(cx, cy + 24, font, PhoneRoute.shelf().size() + " · " + app.core.shelfDiagResult, justify);
    }
}

(:diag)
class ShelfDiagnosisDelegate extends WatchUi.BehaviorDelegate {
    function initialize() { BehaviorDelegate.initialize(); }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        return true;
    }
}

//! Die Tasten wie bei Garmin (Betreiber 2026-11-07, Konzept-Garmin 1),
//! eine Taste eine Bedeutung (#513, E2): START beginnt die Aufzeichnung
//! bzw. hält sie an (Menü) und heißt bei einer Frage ja, ZURÜCK ist LAP
//! (Trail beginnt / endet; vor START beenden) und bei einer Frage nein,
//! hoch/runter blättern die Seiten, langes HOCH (MENU) öffnet das
//! Aktionsmenü.
class NavDelegate extends WatchUi.BehaviorDelegate {
    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onPreviousPage() as Boolean {
        watchCore().pageKey(true);
        return true;
    }

    function onNextPage() as Boolean {
        watchCore().pageKey(false);
        return true;
    }

    function onSelect() as Boolean {
        watchCore().startKey();
        return true;
    }

    function onMenu() as Boolean {
        watchCore().menuKey();
        return true;
    }

    //! Beim Zugehen (die Fahrt geht ans Handy) schließt ZURÜCK sofort, sie
    //! wartet dann ([WatchCore.backKey]).
    function onBack() as Boolean {
        watchCore().backKey();
        return true;
    }
}

//! Die Menüs der Uhr in einer Klasse (#513 — jede Klasse kostet Speicher
//! neben der Route): [_kind] `:pause` Weiter · Speichern · Verwerfen
//! (ZURÜCK lässt die Aufzeichnung angehalten, Verwerfen ersetzt das Menü
//! durch die Rückfrage), `:trail` nach „Trail endet" Behalten · Verwerfen
//! (ZURÜCK behält), `:action` das Aktionsmenü („Zoom" ersetzt es durch die
//! Stufen), `:zoom` die Stufen (die Kennung ist die Stufe).
class MenuDelegate extends WatchUi.Menu2InputDelegate {
    hidden var _kind as Symbol;

    function initialize(kind as Symbol) {
        Menu2InputDelegate.initialize();
        _kind = kind;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (_kind == :action && id == :diagnosis) {
            (Application.getApp() as TrailBuddyApp).showDiagnosis();
            return;
        }
        if (id != :discard && id != :zoom && id != :shelf) { WatchUi.popView(WatchUi.SLIDE_IMMEDIATE); }
        var c = watchCore();
        if (_kind == :start) {
            (Application.getApp() as TrailBuddyApp).startClosed();
            c.startChoice(id);
        } else if (_kind == :pause) {
            c.pauseChoice(id);
        } else if (_kind == :trail) {
            c.trailChoice(id != :drop);
        } else if (_kind == :shelf) {
            c.shelfChoice(id);
        } else {
            c.actionChoice(id);
        }
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        if (_kind == :trail) { watchCore().trailChoice(true); }
        // ZURÜCK im Startmenü heißt freie Fahrt (#672).
        if (_kind == :start) {
            (Application.getApp() as TrailBuddyApp).startClosed();
            watchCore().startChoice(:free);
        }
    }
}

//! „Fahrt verwerfen?" — Nein lässt sie angehalten.
class DiscardDelegate extends WatchUi.ConfirmationDelegate {
    function initialize() {
        ConfirmationDelegate.initialize();
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            watchCore().discardRide();
        } else {
            watchCore().confirmNo();
        }
        return true;
    }
}

class QuitDelegate extends WatchUi.ConfirmationDelegate {
    function initialize() {
        ConfirmationDelegate.initialize();
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            watchCore().quit();
        } else {
            watchCore().confirmNo();
        }
        return true;
    }
}

//! Die Antwort an das Handy: Ob sie ankommt, ändert nichts — die Route
//! liegt ohnehin auf der Uhr; ein verlorenes „hallo" holt die nächste
//! Frage `q` nach.
class PhoneAck extends Communications.ConnectionListener {
    function initialize() {
        ConnectionListener.initialize();
    }

    function onComplete() as Void {}

    function onError() as Void {}
}

//! „Beendet" ist beim Handy (oder ging nicht): jetzt die Fahrt.
class EndAck extends Communications.ConnectionListener {
    function initialize() {
        ConnectionListener.initialize();
    }

    function onComplete() as Void {
        watchCore().endAcked(true);
    }

    function onError() as Void {
        watchCore().endAcked(false);
    }
}

//! Eine Nachricht der Fahrt ist bei Garmin Connect (oder nicht) — die
//! nächste geht erst dann ([WatchCore.rideSent]).
class RideAck extends Communications.ConnectionListener {
    function initialize() {
        ConnectionListener.initialize();
    }

    function onComplete() as Void {
        watchCore().rideSent(true);
    }

    function onError() as Void {
        watchCore().rideSent(false);
    }
}
