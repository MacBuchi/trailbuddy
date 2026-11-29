// ERZEUGT von tool/watch_talks.py aus docs/watch_cases.json (`gespraeche`)
// — nie von Hand ändern: Gespräch im Katalog ändern, dann
// `python3 tool/watch_talks.py` und `python3 tool/generated_assets.py --update`.
// Die Seite der Uhr (#509, Prüfleiter S3); der Spieler ist `TestTalk` in
// CoreTests.mc, die Seite des Handys test/garmin/watch_talks_test.dart.
import Toybox.Lang;
import Toybox.Test;

//! Die Uhr-App startet, das Handy navigiert: grobe Route in einem Stück, ok, Bestwerte; nach dem Neustart „deine ist aktuell“; Ende am Handy
(:test)
function talk_hallo_neue_route(logger as Logger) as Boolean {
    return TestTalk.play("hallo-neue-route", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0"}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}, "dann" => ["startmenue"]},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a"]},
        {"von" => "handy", "msg" => {"t" => "p", "la" => 4750090, "lo" => 1150000}},
        {"von" => "handy", "msg" => {"t" => "b", "jn" => 1, "ja" => 600}, "dann" => ["bestwerte"]},
        {"von" => "uhr", "tu" => "restart", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0", "id" => "$a"}, "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "k", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a"]},
        {"von" => "handy", "msg" => {"t" => "p", "la" => 4750090, "lo" => 1150000}},
        {"von" => "handy", "msg" => {"t" => "e", "id" => "$a"}, "dann" => ["zu"]}
    ] as Array<Dictionary>);
}

//! Sprung und Wheelie an der Uhr (#514): Erkennung an, ein Sprung als Hinweis samt Bestwert, dann bleiben die Takte aus
(:test)
function talk_sprung_hinweis(logger as Logger) as Boolean {
    return TestTalk.play("sprung-hinweis", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.6.0"}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}, "dann" => ["startmenue"]},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a", "erkennt_nicht"]},
        {"von" => "handy", "msg" => {"t" => "b", "on" => 1, "jn" => 0}, "gleich" => ["on", "jn"], "dann" => ["erkennt"]},
        {"von" => "handy", "msg" => {"t" => "c", "k" => "air", "v" => 900}, "gleich" => ["k", "v"], "dann" => ["hinweis"]},
        {"von" => "handy", "msg" => {"t" => "b", "on" => 1, "jn" => 1, "ja" => 900}, "gleich" => ["on", "jn", "ja"], "dann" => ["erkennt", "bestwerte"]},
        {"von" => "handy", "msg" => {"t" => "b", "on" => 0, "jn" => 1}, "gleich" => ["on", "jn"], "dann" => ["erkennt_nicht"]}
    ] as Array<Dictionary>);
}

//! Sprung in der Tasche ohne Route (#612): Die Uhr schickt den Ereignisbeginn mit der Antwort zurück
(:test)
function talk_sprung_antwort(logger as Logger) as Boolean {
    return TestTalk.play("sprung-antwort", ["ohne_route", "handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.10.0"}, "gleich" => ["v"], "nach_ms" => 8500, "dann" => ["frei"]},
        {"von" => "handy", "msg" => {"t" => "b", "on" => 1, "jn" => 0}, "gleich" => ["on", "jn"], "dann" => ["erkennt"]},
        {"von" => "handy", "msg" => {"t" => "c", "k" => "air", "v" => 900, "s" => "$sprung"}, "gleich" => ["k", "v"], "dann" => ["hinweis"]},
        {"von" => "uhr", "tu" => "down", "msg" => {"t" => "ca", "k" => "air", "s" => "$sprung", "y" => 0}, "gleich" => ["k", "y"]}
    ] as Array<Dictionary>);
}

//! Ansagen und Buddys an der Uhr (#525, #526, #519): ein Trail-Moment und „Max unterwegs“ als Hinweis, dann die Buddys mit genauer Position
(:test)
function talk_buddys_uhr(logger as Logger) as Boolean {
    return TestTalk.play("buddys-uhr", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.8.0"}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}, "dann" => ["startmenue"]},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a"]},
        {"von" => "handy", "msg" => {"t" => "c", "k" => "tr", "n" => "Talweg", "g" => 2}, "gleich" => ["k", "n", "g"], "dann" => ["hinweis"]},
        {"von" => "handy", "msg" => {"t" => "c", "k" => "bn", "n" => "Max"}, "gleich" => ["k", "n"], "dann" => ["hinweis"]},
        {"von" => "handy", "msg" => {"t" => "u", "l" => [[4750000, 1150000, "M", 0]]}, "gleich" => ["l"]}
    ] as Array<Dictionary>);
}

//! Die Uhr nimmt die Route nicht (zweimal abgestürzt): das Handy versucht eine kleinere Basis
(:test)
function talk_kleiner_nach_absturz(logger as Logger) as Boolean {
    return TestTalk.play("kleiner-nach-absturz", ["geladen", "bad:$a"] as Array<String>, [
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "msg" => {"t" => "x", "id" => "$a", "c" => "crash"}, "gleich" => ["c"]},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$b", "w" => 1}},
        {"von" => "uhr", "dann" => ["fragt"]},
        {"von" => "uhr", "tu" => "startKey", "nach_ms" => 500},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$b"}, "dann" => ["route:$b"]}
    ] as Array<Dictionary>);
}

//! Navigation an der Uhr beendet: das Handy beendet seine auch
(:test)
function talk_ende_an_der_uhr(logger as Logger) as Boolean {
    return TestTalk.play("ende-an-der-uhr", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0"}},
        {"von" => "handy", "msg" => {"t" => "nn"}, "dann" => ["startmenue"]},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a"]},
        {"von" => "uhr", "tu" => "quit", "msg" => {"t" => "e", "id" => "$a"}, "dann" => ["zu"]}
    ] as Array<Dictionary>);
}

//! START an der Uhr: das Handy nimmt mit auf; Trail behalten, Pause, Weiter, Speichern, die Fahrt hinüber
(:test)
function talk_aufzeichnung(logger as Logger) as Boolean {
    return TestTalk.play("aufzeichnung", ["geladen"] as Array<String>, [
        {"von" => "uhr", "tu" => "startKey", "msg" => {"t" => "rs"}, "dann" => ["nimmt_auf"]},
        {"von" => "uhr", "tu" => "fixes", "fa" => 0, "fb" => 10, "msg" => {"t" => "g", "la" => 0, "lo" => 100}},
        {"von" => "uhr", "tu" => "back"},
        {"von" => "uhr", "tu" => "fixes", "fa" => 10, "fb" => 20},
        {"von" => "uhr", "tu" => "back"},
        {"von" => "uhr", "tu" => "keep", "msg" => {"t" => "rt", "s" => 1700000050, "e" => 1700000100}},
        {"von" => "uhr", "tu" => "startKey", "msg" => {"t" => "rp"}, "dann" => ["pause"]},
        {"von" => "uhr", "tu" => "resume", "msg" => {"t" => "rr"}, "dann" => ["nimmt_auf"]},
        {"von" => "uhr", "tu" => "fixes", "fa" => 20, "fb" => 30},
        {"von" => "uhr", "tu" => "startKey", "msg" => {"t" => "rp"}},
        {"von" => "uhr", "tu" => "save", "msg" => {"t" => "re", "k" => true}, "gleich" => ["k"], "dann" => ["zu"]},
        {"von" => "uhr", "msg" => {"t" => "w", "id" => "$f", "p" => 0, "n" => 1, "c" => "*"}},
        {"von" => "handy", "msg" => {"t" => "wk", "id" => "$f"}, "dann" => ["keine_fahrt"]}
    ] as Array<Dictionary>);
}

//! Eine Fahrt wartet auf der Uhr: hallo mit `rq`, das Handy sagt „schick“, die Fahrt geht nach dem Warten hinüber
(:test)
function talk_fahrt_wartet(logger as Logger) as Boolean {
    return TestTalk.play("fahrt-wartet", ["handy", "fahrt"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0", "rq" => ["$f"]}, "dann" => ["wartet", "fahrt_wartet"]},
        {"von" => "handy", "msg" => {"t" => "wq"}, "nach_ms" => 9000},
        {"von" => "uhr", "msg" => {"t" => "w", "id" => "$f", "p" => 0, "n" => 1, "c" => "*"}},
        {"von" => "handy", "msg" => {"t" => "wk", "id" => "$f"}, "dann" => ["keine_fahrt"]}
    ] as Array<Dictionary>);
}

//! Freie Fahrt: der erste eigene Fix geht ans Handy, es schickt den Trail in Reichweite, die Uhr nimmt ihn still
(:test)
function talk_freie_fahrt_linie(logger as Logger) as Boolean {
    return TestTalk.play("freie-fahrt-linie", ["handy", "ohne_route"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0"}, "nach_ms" => 9000, "dann" => ["frei"]},
        {"von" => "handy", "msg" => {"t" => "nn"}, "dann" => ["frei"]},
        {"von" => "uhr", "tu" => "fixes", "fa" => 0, "fb" => 3, "msg" => {"t" => "g", "la" => 4800500, "lo" => 900010}},
        {"von" => "handy", "msg" => {"t" => "n", "id" => "$a", "np" => 1}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a"}},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a"]}
    ] as Array<Dictionary>);
}

//! Die Uhr fährt weit neben ihrer Linie: `d`, das Handy rechnet ab ihr um, die Uhr fragt vor der neuen
(:test)
function talk_abseits_umplanen(logger as Logger) as Boolean {
    return TestTalk.play("abseits-umplanen", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0"}},
        {"von" => "handy", "msg" => {"t" => "nn"}, "dann" => ["startmenue"]},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a"]},
        {"von" => "uhr", "tu" => "fixes", "fa" => 0, "fb" => 1, "msg" => {"t" => "g", "la" => 4750090, "lo" => 1150000}},
        {"von" => "uhr", "tu" => "fixes", "fa" => 1, "fb" => 40, "msg" => {"t" => "d", "la" => 4750630, "lo" => 1150399, "off" => 300}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$b", "w" => 1}},
        {"von" => "uhr", "dann" => ["fragt"]},
        {"von" => "handy", "nach_ms" => 8500},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$b"}, "dann" => ["route:$b"]}
    ] as Array<Dictionary>);
}

//! Die Uhr fragt vor einer neuen Linie, START heißt ja: sie kommt sofort, nicht erst nach der Frist (#513)
(:test)
function talk_frage_start_ja(logger as Logger) as Boolean {
    return TestTalk.play("frage-start-ja", ["geladen"] as Array<String>, [
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "dann" => ["fragt"]},
        {"von" => "uhr", "tu" => "startKey", "nach_ms" => 1000},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "dann" => ["route:$a"]}
    ] as Array<Dictionary>);
}

//! „Route beenden“ an der Uhr: das Handy beendet seine Navigation, die Uhr fährt frei weiter (#513)
(:test)
function talk_route_beenden(logger as Logger) as Boolean {
    return TestTalk.play("route-beenden", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0"}},
        {"von" => "handy", "msg" => {"t" => "nn"}, "dann" => ["startmenue"]},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a"]},
        {"von" => "uhr", "tu" => "endRoute", "msg" => {"t" => "e", "id" => "$a"}, "dann" => ["frei"]}
    ] as Array<Dictionary>);
}

//! Die Route geht verloren: kein ok, das Handy fragt nach (`q`), das hallo holt sie
(:test)
function talk_nachfragen(logger as Logger) as Boolean {
    return TestTalk.play("nachfragen", ["geladen"] as Array<String>, [
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}, "verloren" => true},
        {"von" => "handy", "msg" => {"t" => "q"}},
        {"von" => "uhr", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0"}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "dann" => ["fragt"]},
        {"von" => "handy", "nach_ms" => 8500},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "dann" => ["route:$a"]}
    ] as Array<Dictionary>);
}

//! Die Route geht in der freien Fahrt verloren: nach 30 s fragt die Uhr wieder (`hi`), dann kommt sie an
(:test)
function talk_frei_fragt_wieder(logger as Logger) as Boolean {
    return TestTalk.play("frei-fragt-wieder", ["handy", "ohne_route"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0"}, "nach_ms" => 9000, "dann" => ["frei"]},
        {"von" => "handy", "msg" => {"t" => "nn"}, "dann" => ["frei"]},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}, "verloren" => true},
        {"von" => "uhr", "tu" => "fixes", "fa" => 0, "fb" => 7, "msg" => {"t" => "g", "la" => 0, "lo" => 100}},
        {"von" => "uhr", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.3.0"}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a"]}
    ] as Array<Dictionary>);
}

//! Die Ablage (#515): das Handy legt eine Route auf die Uhr, ohne Navigation; die Uhr startet sie ohne Handy; das Handy nimmt sie wieder weg
(:test)
function talk_ablage(logger as Logger) as Boolean {
    return TestTalk.play("ablage", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0, "ver" => "1.9.0"}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$s", "sh" => 1, "nm" => "Hausrunde"}, "gleich" => ["sh"]},
        {"von" => "uhr", "msg" => {"t" => "sh", "id" => "$s", "l" => [["$s", "Hausrunde", 2500, 0]]}, "nach_ms" => 9000, "dann" => ["ablage:1", "startmenue"]},
        {"von" => "uhr", "tu" => "shelf0", "still" => true, "nach_ms" => 2000, "dann" => ["route:$s"]},
        {"von" => "handy", "msg" => {"t" => "sd", "id" => "$s"}},
        {"von" => "uhr", "msg" => {"t" => "sh", "l" => []}, "dann" => ["ablage:0", "route:$s"]}
    ] as Array<Dictionary>);
}

//! Die Uhr-App startet, das Handy navigiert nicht (#672): nn statt Schweigen, das Startmenü, die freie Fahrt
(:test)
function talk_startmenue_ohne_navigation(logger as Logger) as Boolean {
    return TestTalk.play("startmenue-ohne-navigation", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}, "dann" => ["startmenue"]},
        {"von" => "uhr", "tu" => "menuFree", "nach_ms" => 500, "dann" => ["frei"]}
    ] as Array<Dictionary>);
}

//! Das hallo geht verloren (#672): nach 8 s das Startmenü, die letzte Route lädt erst auf Wahl
(:test)
function talk_startmenue_ohne_antwort(logger as Logger) as Boolean {
    return TestTalk.play("startmenue-ohne-antwort", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0}, "verloren" => true, "dann" => ["wartet"]},
        {"von" => "handy", "still" => true, "nach_ms" => 8500, "dann" => ["startmenue"]},
        {"von" => "uhr", "tu" => "menuLast", "nach_ms" => 500, "dann" => ["route:t"]}
    ] as Array<Dictionary>);
}

//! Die grobe Route kommt in einem Stück ohne Stummel; ab dem ok navigiert die Uhr bis zum Ziel
(:test)
function talk_fenster_grobe_route(logger as Logger) as Boolean {
    return TestTalk.play("fenster-grobe-route", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "p" => 0, "n" => 1, "w" => 1, "v" => 4, "np" => 4, "o" => [0, 100], "pts" => [0, 39321600, 39321600, 68550656], "am" => [0, 668, 1336, 2600], "len" => 2600}, "gleich" => ["p", "n", "w", "v"]},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a", "punkte:4", "stummel:0", "ziel:2600"]}
    ] as Array<Dictionary>);
}

//! Feine Punkte ersetzen die Strecke zwischen zwei Ankern; dort ist ein Abzweig zu sehen
(:test)
function talk_fenster_verfeinern(logger as Logger) as Boolean {
    return TestTalk.play("fenster-verfeinern", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "p" => 0, "n" => 1, "w" => 1, "v" => 4, "np" => 4, "o" => [0, 100], "pts" => [0, 39321600, 39321600, 68550656], "am" => [0, 668, 1336, 2500], "len" => 2500}, "gleich" => ["p", "n", "w", "v"]},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a", "punkte:4", "stummel:0", "ziel:2500"]},
        {"von" => "uhr", "msg" => {"t" => "fp", "id" => "$a", "m" => 30000, "p" => 0, "k" => -1}, "gleich" => ["k"]},
        {"von" => "handy", "msg" => {"t" => "f", "id" => "$a", "k" => 0, "a" => 0, "z" => 1, "pts" => [0, 19660808, 19726328], "am" => [0, 334, 668], "br" => [1, 41]}, "gleich" => ["k"]},
        {"von" => "uhr", "msg" => {"t" => "fa", "id" => "$a", "k" => 0, "m" => 30000}, "gleich" => ["k"], "dann" => ["punkte:5", "stummel:1", "ziel:2500"]}
    ] as Array<Dictionary>);
}

//! Knappes Budget: Ein gefahrenes Detailstück und sein Stummel verschwinden, während vorn ein anderes Detailstück hinzukommt
(:test)
function talk_fenster_hinten_raeumen(logger as Logger) as Boolean {
    return TestTalk.play("fenster-hinten-raeumen", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "p" => 0, "n" => 1, "w" => 1, "v" => 4, "np" => 4, "o" => [0, 100], "pts" => [0, 39321600, 39321600, 68550656], "am" => [0, 668, 1336, 2500], "len" => 2500}, "gleich" => ["p", "n", "w", "v"]},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a", "punkte:4", "stummel:0", "ziel:2500"]},
        {"von" => "uhr", "msg" => {"t" => "fp", "id" => "$a", "m" => 30000, "p" => 0, "k" => -1}, "gleich" => ["k"]},
        {"von" => "handy", "msg" => {"t" => "f", "id" => "$a", "k" => 0, "a" => 0, "z" => 1, "pts" => [0, 19660808, 19726328], "am" => [0, 334, 668], "br" => [1, 40]}, "gleich" => ["k"]},
        {"von" => "uhr", "tu" => "fixes", "fa" => 10, "fb" => 24, "msg" => {"t" => "fp", "id" => "$a", "m" => 9050, "p" => 1700, "k" => 0}, "spaete_quittung" => true},
        {"von" => "uhr", "msg" => {"t" => "fa", "id" => "$a", "k" => 0, "m" => 30000}, "gleich" => ["k"], "dann" => ["punkte:5", "stummel:1"]},
        {"von" => "handy", "msg" => {"t" => "f", "id" => "$a", "k" => 1, "a" => 1, "z" => 2, "pts" => [0, 19660808, 19726328], "am" => [668, 1002, 1336], "br" => [1, 40], "drop" => 1}, "gleich" => ["k"]},
        {"von" => "uhr", "msg" => {"t" => "fa", "id" => "$a", "k" => 1, "m" => 30000}, "gleich" => ["k"], "dann" => ["punkte:5", "stummel:1", "stummel-ab:2", "ziel:2500"]}
    ] as Array<Dictionary>);
}

//! Die Quittung des ersten Detailstücks geht verloren; das Handy wiederholt nur dieses Stück, die Uhr ändert die Linie nur einmal
(:test)
function talk_fenster_stueck_wiederholen(logger as Logger) as Boolean {
    return TestTalk.play("fenster-stueck-wiederholen", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "p" => 0, "n" => 1, "w" => 1, "v" => 4, "np" => 4, "o" => [0, 100], "pts" => [0, 39321600, 39321600, 68550656], "am" => [0, 668, 1336, 2500], "len" => 2500}, "gleich" => ["p", "n", "w", "v"]},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a", "punkte:4", "stummel:0", "ziel:2500"]},
        {"von" => "uhr", "msg" => {"t" => "fp", "id" => "$a", "m" => 30000, "p" => 0, "k" => -1}, "gleich" => ["k"]},
        {"von" => "handy", "msg" => {"t" => "f", "id" => "$a", "k" => 0, "a" => 0, "z" => 1, "pts" => [0, 19660808, 19726328], "am" => [0, 334, 668], "br" => [1, 40]}, "gleich" => ["k"]},
        {"von" => "uhr", "msg" => {"t" => "fa", "id" => "$a", "k" => 0, "m" => 30000}, "gleich" => ["k"], "verloren" => true, "dann" => ["punkte:5", "stummel:1"]},
        {"von" => "handy", "msg" => {"t" => "f", "id" => "$a", "k" => 0, "a" => 0, "z" => 1, "pts" => [0, 19660808, 19726328], "am" => [0, 334, 668], "br" => [1, 40]}, "gleich" => ["k"]},
        {"von" => "uhr", "msg" => {"t" => "fa", "id" => "$a", "k" => 0, "m" => 30000}, "gleich" => ["k"], "dann" => ["punkte:5", "stummel:1"]}
    ] as Array<Dictionary>);
}

//! Ohne Handy navigiert die Uhr über den feinen Abschnitt hinaus auf der groben Linie weiter
(:test)
function talk_fenster_ohne_handy(logger as Logger) as Boolean {
    return TestTalk.play("fenster-ohne-handy", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "p" => 0, "n" => 1, "w" => 1, "v" => 4, "np" => 4, "o" => [0, 100], "pts" => [0, 39321600, 39321600, 68550656], "am" => [0, 668, 1336, 2500], "len" => 2500}, "gleich" => ["p", "n", "w", "v"]},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a", "punkte:4", "stummel:0", "ziel:2500"]},
        {"von" => "uhr", "msg" => {"t" => "fp", "id" => "$a", "m" => 30000, "p" => 0, "k" => -1}, "gleich" => ["k"]},
        {"von" => "handy", "msg" => {"t" => "f", "id" => "$a", "k" => 0, "a" => 0, "z" => 1, "pts" => [0, 19660808, 19726328], "am" => [0, 334, 668], "br" => [1, 40]}, "gleich" => ["k"]},
        {"von" => "uhr", "msg" => {"t" => "fa", "id" => "$a", "k" => 0, "m" => 30000}, "gleich" => ["k"]},
        {"von" => "uhr", "tu" => "disconnect"},
        {"von" => "uhr", "tu" => "fixes", "fa" => 0, "fb" => 19, "dann" => ["route:$a", "punkte:5", "stummel:1", "weiter:668"]}
    ] as Array<Dictionary>);
}

//! Eine Route über das Budget hinaus: Das Ziel bleibt gleich, die nächste grobe Strecke beginnt am Ende der ersten
(:test)
function talk_fenster_naechste_grobe_strecke(logger as Logger) as Boolean {
    return TestTalk.play("fenster-naechste-grobe-strecke", ["handy"] as Array<String>, [
        {"von" => "uhr", "tu" => "start", "msg" => {"t" => "hi", "v" => 4, "m" => 40000, "tm" => 126784, "lp" => 0}, "gleich" => ["v"], "dann" => ["wartet"]},
        {"von" => "handy", "msg" => {"t" => "nn"}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "p" => 0, "n" => 1, "w" => 1, "v" => 4, "np" => 3, "o" => [0, 100], "pts" => [0, 39321600, 39321600], "am" => [0, 668, 1336], "len" => 4000}, "gleich" => ["p", "n", "w", "v"]},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a", "ziel:4000", "reichweite:1336"]},
        {"von" => "uhr", "tu" => "fixes", "fa" => 10, "fb" => 23, "msg" => {"t" => "fp", "id" => "$a", "m" => 40000, "p" => 1200, "k" => -1}},
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$b", "p" => 0, "n" => 1, "w" => 1, "v" => 4, "np" => 3, "o" => [1200, 100], "pts" => [0, 39321600, 39321600], "am" => [1336, 2004, 2672], "len" => 4000, "prev" => "$a"}, "gleich" => ["p", "n", "w", "v"]},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$b"}, "nach_ms" => 500, "dann" => ["route:$b", "ziel:4000", "reichweite:2672"]}
    ] as Array<Dictionary>);
}

//! Das Handy navigiert (#659): nach dem ok seine Werte, die Uhr zeigt sie; 30 s ohne neue rechnet sie selbst
(:test)
function talk_werte_vom_handy(logger as Logger) as Boolean {
    return TestTalk.play("werte-vom-handy", ["handy"] as Array<String>, [
        {"von" => "handy", "msg" => {"t" => "r", "id" => "$a", "w" => 1}},
        {"von" => "uhr", "msg" => {"t" => "ok", "id" => "$a"}, "nach_ms" => 500, "dann" => ["route:$a"]},
        {"von" => "handy", "msg" => {"t" => "nv", "id" => "$a", "k" => -1, "o" => -1, "d" => 2400, "c" => -1, "r" => 2400, "g" => -1}},
        {"von" => "uhr", "tu" => "fixes", "fa" => 0, "fb" => 2, "dann" => ["werte_handy"]},
        {"von" => "uhr", "tu" => "fixes", "fa" => 2, "fb" => 10, "dann" => ["werte_uhr"]}
    ] as Array<Dictionary>);
}
