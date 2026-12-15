# TrailBuddy — Arbeitsregeln für `lib/features/rides/`

Teil der Root-`CLAUDE.md`, ausgelagert, damit dieses Wissen nur geladen
wird, wenn hier gearbeitet wird. Was überall gilt (Workflow, Version
Guard, Konventionen, Tests) steht weiter dort, ebenso der Index aller
Teildateien. Die Blöcke sind wörtlich übernommen; Verweise wie „siehe
oben“ können in eine andere Teildatei zeigen — der Index sagt, in welche.

## Technik-Notizen

- **Fahrt aufzeichnen** (#28, `lib/features/rides/`, seit 0.13.0): die
  Pilztour aus PilzBuddy (#338/#342/#465 dort) ohne Leergang-Logik.
  Foreground-Service vom Typ `location` (`flutter_foreground_task`),
  **gemessen wird im Service-Isolate** (`ride_task_handler.dart`,
  `recordRideTick`), nicht im Main-Isolate — der stirbt beim Wegwischen,
  der Service nicht. JSON Lines unter `rides/` (Backup-Ausschluss),
  angehängt je Takt (5 s); Beenden benennt `active.jsonl` in
  `<id>.jsonl` um — die Fahrt bleibt als Ganzes auf dem Gerät, gelöscht
  wird nur auf Wunsch („Meine Fahrten" im Profil). Fünf Dinge, die man
  wissen muss:
  - **`initRideCommunication()` in `main()` ist die Rückrichtung.** Ohne
    sie meldet der Service jeden Punkt ins Leere, still, und die Karte
    kennt nur den ersten Fix — PilzBuddy #465, vier Wochen unbemerkt.
    `test/rides/ride_live_bridge_test.dart` prüft Rundlauf, Gegenprobe
    UND die Zeile.
  - **Die Brücke ist SharedPreferences** (`ride_dir`, `ride_uid`,
    `ride_active`): flache Werte, in beiden Isolaten lesbar. Der Pfad
    wird einmal drüben aufgelöst; im Service-Isolate gibt es kein
    Riverpod und keinen `ErrorSink`, `recordRideTick` fängt deshalb
    alles.
  - **Seit 0.19.0 ein Verbraucher von zweien** (`lib/features/keep_alive/`,
    PilzBuddys Koordinator #264/#338): Die Fahrt (`location`, mit Takt)
    und der Bereichs-Download (`dataSync`, ohne Takt) teilen sich den
    EINEN Service über den `KeepAliveCoordinator` — zwei `stop()` auf
    einem Service waren die Falle. Ändert sich die Typmenge, startet er
    den Service neu (`updateService` kann Typen nicht ändern); der Takt
    gehört dem Service-Isolate und gilt seit 0.96.0 je Melder — die
    Navigation misst dort ebenfalls (`lib/features/routing/CLAUDE.md`,
    „Die Navigation im Dienst"), mit demselben Fix wie die Fahrt. Das
    Manifest deklariert `dataSync|location` als Obermenge, genannt wird
    je Start nur, was der Lauf braucht. `test/keep_alive_test.dart`.
  - **Die GPS-Höhe wird ROH mitgeschrieben** (`RidePoint.altM`) und
    nirgends angezeigt: Ob sie als Höhenquelle taugt, wird gemessen,
    bevor eine Zahl daraus wird; Dateihöhen bleiben die Quelle.
  - **Kein Web.** `rideRecordingAvailableProvider` (Android und seit
    0.205.0 iOS) versteckt den Knopf; ein Tab im Hintergrund bekommt
    keine Positionen. **Auf iOS** derselbe Dienst als zweite Engine, wach
    gehalten vom Standortstrom (`ride_location.dart`), endet aber mit dem
    Wegwischen (`ios/CLAUDE.md`, #644). Liegt beim Wiederaufnehmen der
    letzte Punkt über `kRideGapNotice` zurück, nennt die Karte die Lücke
    — auf beiden Plattformen. Nur ungefährer Standort startet keine Fahrt
    (`RideStartResult.reducedAccuracy`). Der Service-Import ist bedingt (`keep_alive_stub`).
  Manifest: `FOREGROUND_SERVICE(_LOCATION|_DATA_SYNC)`,
  `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` entfernt, Service-Typ
  `dataSync|location`, Symbol `ic_notification.xml` (nur Alphakanal,
  PilzBuddy #331) über den Meta-Data-Namen
  `keepAliveNotificationIconMetaData` — der Manifest-Test hält alles
  zusammen. Ausdrücklich kein `ACCESS_BACKGROUND_LOCATION`:
  die Dauerbenachrichtigung ist die Offenlegung. Der Harness hängt
  `FakeRideStore`, `FakeRideFix`, `FakeRideServiceBridge` und
  `FakeRideService` ein, sonst ginge jeder Kartentest über `restore()`
  an `path_provider`.
- **Fahrt von der Uhr** (#484, seit 0.160.0, `lib/features/garmin/watch_ride.dart`
  pur, `watch_ride_inbox.dart`, `watch_ride_listener.dart`; Konzept-Garmin
  2a): Die Garmin-Uhr zeichnet selbst auf und schickt die Fahrt in
  Stücken; das Handy legt sie über `RidesNotifier.saveFromWatch` als
  übernommene Fahrt ab (`RideStore.saveImported` mit `source: watch`,
  ohne Namen; `Ride.fromWatch`, Zeile „Von der Uhr", Uhr-Symbol).
  Doppelt heißt: dieselbe Startsekunde (`rideOnDevice`) oder eine eigene
  gemessene Fahrt über ≥ 50 % der Zeit (`rideOverlaps`, Betreiber: „Uhr
  nimmt immer auf, Handy prüft") — dann bleibt die vorhandene. Das `wk`
  an die Uhr geht NUR nach `saved`/`existed`/`overlap`; ohne Anmeldung
  oder bei `failed` bleibt die Fahrt auf der Uhr (Gegenprobe 2026-11-07:
  ohne die Regel zwei Tests in `test/garmin/watch_ride_test.dart` rot,
  ohne `rideOverlaps` einer). Gelauscht wird ab dem Start, sobald
  `Settings.watchSeen` (gesetzt von `watchStatusProvider`); die Leiste
  „Fahrt von der Uhr übernommen" zeigt `WatchRideListener` in `app.dart`.
  Seit 0.162.0 (Konzept-Garmin 0.6): Die Uhr zeichnet erst ab START auf;
  ihre Trail-Marken (LAP) kommen als `m` mit und gehen über
  `saveFromWatch(marks:)` → `saveImported(marks:)` als Markenzeilen in
  die Datei. `rs` (START an der Uhr) startet hier `RideNotifier.start`,
  wenn keine Fahrt läuft; `rt` hängt Beginn und Ende per `addMarks` an;
  `re` beendet nur eine Fahrt, die `rs` begann (verworfen ⇒ löschen).
  Ohne Punkt nach `kWatchRecordCheck` (45 s) wird sie zurückgenommen —
  im Hintergrund darf der Dienst mit Standort nicht starten (Messung 8.7,
  Logcat `TB-GARMIN rs:`). Gegenprobe: drei Tests in
  `watch_ride_test.dart`, einer in `ride_store_test.dart`.
  **Neu bis zum Neustart** (#677, seit 0.213.0,
  `garmin/new_watch_rides.dart`): Die Inbox merkt nach `saved` die
  Startzeit (UTC, nicht die Kennung — der Fake vergibt andere als die
  Ablage). Zahl an `ProfileNavIcon` und der Zeile „Meine Fahrten", bis
  `RidesScreen` offen war (`seen()` im `listenManual`, per Mikroaufgabe:
  der Rückruf kommt mitten im Aufbau); Punkt `ride-new-<id>` an der
  Fahrt bis zum Neustart. Gegenproben 2026-12-15: ohne `add` in der
  Inbox und ohne `seen()` je ein Test rot
  (`new_watch_ride_flow_test.dart`, `watch_ride_test.dart`).
- **Bildschirm an während der Fahrt** (#445, seit 0.156.0): Sonnen-Knopf
  über der Fahne (`ride-screen-button`, nur mit `ScreenAwake.supported`),
  gemerkt in `Settings.rideKeepScreenOn`, **ab Werk aus** (in der Tasche
  kostet er Akku und fängt Berührungen — anders als die Navigation, die
  vorne liegt). Navigation und Fahrt teilen den Bildschirm über
  `ScreenHolds` (`lib/core/screen_awake.dart`): an, solange EINER hält;
  vorher schaltete das Ende der Navigation ihn auch für eine laufende
  Fahrt aus. Die Karte hält über `rideHoldsScreenProvider`
  (`listenManual`, `fireImmediately`), auch nach dem Wiederaufnehmen.
- **Bestätigen durch Fahren** (#116, seit 0.52.0, `ride_confirm.dart`
  pur, `ride_confirm_notify.dart`, Wächter in `ride_task_handler.dart`):
  Wer aufzeichnet und AUF einen Trail mit unbestätigter Meldung oder
  unbestätigtem Zustand kommt, bekommt sofort eine lokale
  Benachrichtigung — Trailname, was gemeldet ist, Knöpfe „Stimmt",
  „Trail ist frei" (nur bei einer warnenden Meldung), „Ändern…". Kein
  Schema (Betreiber, 2026-09-30): Die Antwort IST eine bestätigte
  Meldung des Fahrers mit demselben Wert, über `report_trail` mit
  `on_site` — der Dienst hat ihn auf der Linie gesehen. Sechs Dinge,
  die man wissen muss:
  - **Eine Fahrt ohne Antwort bestätigt nichts** fremdes; Schritt 8 von
    `contribute_recording` (die EIGENE Meldung auf „offen") bleibt.
  - **Die App legt die Ziele ab, der Dienst liest sie**
    (`rides/confirm_targets.json`, mit Konto, per `.part` + `rename`):
    `confirmTargetsOf` nimmt dieselbe Regel wie die Anzeige
    (`shownReportsOf`, auch eigene), geschrieben beim Start, bei jedem
    Laden der Trails (Karte) und leer beim Beenden. Der Dienst liest nur
    neu, wenn sich die Datei ändert — nie die ganze `network.json` je
    Takt.
  - **Gefragt wird auf der Linie, nicht daneben** (`confirmPromptFor`):
    zwei aufeinanderfolgende Fixe ≤ 30 m Genauigkeit, beide ≤ 20 m von
    der Linie, ≥ 25 m auseinander — wer quert oder steht, wird nicht
    gefragt. Enger als „vor Ort" (200 m) mit Absicht.
  - **Fragen und Antworten stehen als Zeilen IN der Fahrt**
    (`ConfirmAsked` mit dem Wert von damals, `ConfirmAnswered`;
    `RidePoint.fromJson` lässt sie liegen). Je Trail und Fahrt einmal —
    auch über einen Neustart des Isolates, der Wächter liest die
    gestellten Fragen aus der Datei. Eine Antwort trägt den Beginn der
    Fahrt im Payload und landet nie in einer anderen.
  - **Zwei Wege für eine Antwort**: Knöpfe ohne Oberfläche laufen im
    Hintergrund-Isolate des Pakets (`rideConfirmBackgroundResponse`,
    `vm:entry-point`), „Ändern…" und der Tipp auf die Benachrichtigung
    im Main-Isolate (`rideConfirmTapsProvider`, `PushListener` öffnet
    `/trail/<id>`). Beide schreiben über `handleConfirmResponse` in die
    Datei. Gesendet wird beim Beenden (`RideNotifier.stop`, vor dem
    Blatt), je Trail die letzte Antwort, mit ihrer Zeit — ohne Netz in
    den Ausgangskorb. „Ändern…" und Unbeantwortetes schreiben nichts —
    die fragt das Zerlege-Blatt (seit 0.53.0, `splitQuestionFor`,
    `split_confirm_row.dart`): an der Zeile des wieder gefahrenen
    Trails, nur was VOR der Fahrt gemeldet war, nur mit Zeitstempeln,
    gesendet SOFORT beim Tipp mit der Zeit der Fahrt am Trail (nicht
    mit „Speichern" — die Antwort hängt nicht am Beisteuern). Wer
    unterwegs geantwortet hat, wird nicht noch einmal gefragt: Seine
    Meldung ist die jüngste bestätigte (auch wartend im Korb), die
    unbestätigte damit überholt.
  - **Kanal `trailbuddy_meldungen`** (IMPORTANCE_HIGH, derselbe wie
    Push) — die Dauerbenachrichtigung der Fahrt ist leise und zeigte
    kein Banner. `flutter_local_notifications` braucht Desugaring
    (`build.gradle.kts`), den `ActionBroadcastReceiver` im Manifest
    (ohne tut ein Knopf nichts, still) und bringt `VIBRATE` mit; der
    Manifest-Test hält alles zusammen. Der Harness überschreibt
    `rideConfirmTapsProvider` und `rideNoticePermissionProvider`.
    **Auf iOS** (#644 Paket 3b) dieselben Mitteilungen mit Kategorien für
    die Knöpfe (`ride_notice_darwin.dart`) und der Frage nach der
    Erlaubnis erst beim Start einer Fahrt — Einzelheiten in `ios/CLAUDE.md`.
- **Das Zerlege-Blatt** (#29, Konzept 5.1, `ride_split.dart` pur,
  `road_index.dart`, `ride_split_sheet.dart`, seit 0.20.0): nach der
  Aufzeichnung, aus „Meine Fahrten" (Schere) und aus dem GPX-Import für
  Fahrten — EIN Blatt, EIN `SplitRequest`. Neun Dinge, die man wissen
  muss:
  - **Bekannt heißt: mit den Schwellen des Abgleichs gedeckt** (15 m,
    0,8, beidseitig, `kMatch*`), das Stück der Fahrt im Korridor wird
    als Aufzeichnung beigesteuert („wieder gefahren"), ohne Namen und
    ohne Beitrag — der Trail hat schon einen. Kein Fréchet auf dem
    Gerät: Verschmelzen tut der Server; was das Blatt „bekannt" nennt,
    soll er auch verschmelzen, sonst legte er still einen Trail daneben.
  - **Kandidaten brauchen die Wege, und die kommen NUR aus gespeicherten
    Bereichen** (`loadRoads`: z13-Kacheln der Fahrt, Ebene `roads`,
    Straße = `highway`/`major_road`/`medium_road`/`minor_road`/`other`
    plus `path`+`track`; Pfade, Fußwege, Schienen nicht). Jede Kachel
    muss in einem Bereich liegen — `partial` heißt unbekannt, kein halber
    Kandidat. Ohne Wege keine Kandidaten (Betreiber, 2026-09-28: keine
    Gefälle-allein-Regel), das Blatt sagt es und nennt den Weg.
    `vector_tile` ist dafür direkte Abhängigkeit (es steckt ohnehin in
    `vector_map_tiles`).
  - **Das Gefälle kommt aus der GPS-Höhe** (Median über 7 Punkte,
    Abfahrt von Gipfel bis Talsohle, Ende bei 15 m Gegenanstieg,
    mindestens 30 Hm und die Mindestlänge eines Trails, `kTrailMinLengthM`; > 70 % der 5-m-Abtastpunkte abseits;
    Enden auf die Straße gestutzt). Beigesteuert wird die GPS-Höhe
    NICHT (`SplitRequest.stripElevation`, #28-Regel); Dateihöhen einer
    GPX-Fahrt schon. Ein Höhengitter gibt es in TrailBuddy nicht — das
    Konzept sagt „Höhengitter, offline", gebaut ist die Höhe der Spur.
  - **Unscharfe Fixe (> 30 m) fallen vor allem weg** und werden gezählt;
    ein 15-m-Korridor gegen einen ±40-m-Fix ist Rauschen.
  - **Die Karte zeichnet die Vorschau** (`rideSplitPreviewProvider`,
    Fahrt blass, bekannt grün, Kandidat `MapPalette.candidate`, abgewählt
    gestrichelt); die Griffe sind ein `RangeSlider` je Kandidat, die
    Linie folgt. Aufgeräumt wird NACH dem `await` des Blatts, nicht im
    `dispose` (dort ist `ref` tot). Die Knöpfe stehen fest unter der
    faulen Liste — im Test muss man das Blatt hochziehen, bevor ein
    Kandidat gebaut ist (`sheetScrollTo`).
  - **Name, S-Grad und Charakter gehen in EINEM Schreibvorgang** in den
    eigenen Beitrag (`adoptDetails`, auch im Ausgangskorb:
    `ContributeJob.grade`/`.traits`; ein Auftrag von vor 0.35.0 hat
    keine `traits` und liest sich leer).
    Heimzone (300 m) ist ein Hinweis am Kandidaten, kein Riegel — und er
    folgt den Griffen (`homeZoneOf`), nicht dem gefundenen Stück.
  - **„Stück selbst wählen"** (#104, seit 0.47.0, `manualSection`): ein
    Kandidat über die ganze Fahrt, ohne Wege und ohne Höhen, für alles,
    was die Abfahrts-Suche nicht findet. Vorgewählt ohne die ersten und
    letzten 300 m (Heimzone); ist die Fahrt dafür zu kurz, die ganze.
    Kein Merkmal „neu" oder „selbst gebaut" (Konzept 7).
  - **Marken während der Aufnahme** (#105, seit 0.57.0, `RideMark`,
    `markedRanges`): ein 44-dp-Knopf über der Aufnahme, nur während der
    Fahrt (Fahne, dann Zielflagge mit Rand — `markedTrailOpen`, EINE
    Regel für Knopf und Blatt). Vier Dinge, die man wissen muss:
    - **Die Marke trägt NUR die Zeit**; das Blatt nimmt den zeitlich
      nächsten Punkt. Kein eigener Fix beim Tippen — den Ort misst der
      Takt ohnehin.
    - **Geschrieben aus dem Main-Isolate** (`appendMark`), nicht über
      den Service wie der Punkt (Abweichung von Rework 5.2): Getippt
      wird dort, und die Datei nimmt schon die Antworten aus #116 von
      dort an; ein Umweg über den Service könnte still verloren gehen.
      Der Zustand trägt die Marke erst, wenn die Datei sie genommen hat
      — sonst zeigte der Knopf eine Marke, die das Blatt nie sieht.
    - **Paare in zeitlicher Reihenfolge**: Beginn öffnet, Ende schließt,
      ein zweiter Beginn schließt den offenen dort, ein Ende ohne Beginn
      zählt nicht, offen gilt bis zum letzten Punkt. Ohne Zeiten keine.
    - **Die Marke schlägt die Heuristik**, wo sie sich überschneiden,
      und weicht nur einem bekannten Trail, der ≥ 0,8 des Stücks deckt
      (sonst ginge dieselbe Strecke zweimal hinaus). Kandidat mit
      `marked`, vorangehakt, Griffe über die ganze Fahrt (`spansRide`),
      ohne Wege und ohne Höhen.
  - **Name beim Ende und zweimal gefahren** (#486, seit 0.161.0,
    `mark_name_dialog.dart`, `ride_mark_name.dart` pur): Nach „Trail
    endet" geht das Namensfeld von selbst auf (Betreiber 2026-11-07).
    Vier Dinge, die man wissen muss:
    - **Nachträge sind eigene Zeilen** (`label`, `discard`), die mit
      ihrer Zeit auf das Ende zeigen — die Datei wird nur angehängt. Eine
      App bis 0.160 überliest sie (unbekannte Art ⇒ `fromJson` null).
      `foldRideMarks` macht daraus Beginn/Ende mit Namen; ALLE lesen
      gefaltet (Store, Fake, `markedTrailOpen`, `markedRanges`).
      Verwerfen nimmt das Ende UND den Beginn davor.
    - **„Speichern, nächster beginnt"** ist Name plus ein neuer Beginn
      per `toggleMark` — keine eigene Regel.
    - **Der Vorschlag** (`suggestMarkName`): erst das sichtbare Netz
      (`knownTrailSectionsOf` auf dem Stück, deckt ≥ 0,8 seiner Länge,
      Trail mit Namen), dann ein früher in der Fahrt benanntes Stück mit
      `sameStretch`. Mit Vorschlag geht die Tastatur nicht auf.
    - **Zweimal gefahren** (`_dropRepeats`, Schritt 5 von `splitRide`):
      `knownTrailSectionsOf` nimmt je Trail nur EINEN Durchgang; ein
      zweiter wurde vorher Kandidat neben dem bekannten Trail. Jetzt
      fällt ein Kandidat weg, der mit `sameStretch` (beidseitig, 15 m,
      0,8) auf einem bekannten Trail oder einem früheren Kandidaten liegt
      (markierte vor gefundenen), und zählt dort in `rides` mit („2×
      gefahren"); ein Name wandert zum behaltenen. Gegenproben
      2026-11-07: ohne Regel, ohne den Vergleich mit bekannten Trails,
      ohne Namenswanderung — je rot in `ride_split_test`.
- **„Meine Fahrten" aufräumen** (#228, #227, seit 0.85.0,
  `rides_screen.dart`, `ride_profile_guess.dart` pur): das Rad je
  Fahrt als Chip mit Menü, nach links wischen löscht, langer Druck
  wählt mehrere (Rad setzen, löschen). Vier Dinge, die man wissen muss:
  - **Das Rad ist Eingabe der Kalibrierung**: Falsch eingeordnet lernt
    eine Fahrt dem falschen Profil eine falsche Steigrate bei. Umstellen
    schreibt nur die KOPFZEILE der Datei neu (`RideStore.setProfile`,
    `.part` + `rename`, Rest Byte für Byte); gelernt wird weiter auf
    Knopfdruck, die SnackBar bietet „Neu lernen" an. Geplante Fahrten
    bleiben (ihre Dauer ist mit dem Profil gerechnet) und haben keinen
    Chip.
  - **Gelöscht wird nur nach Nachfrage** — Menü, Wischen und Auswahl
    teilen EINEN Dialog (`confirmRideDelete`); die Fahrt liegt nur hier.
    Weggewischte Fahrten stehen bis zum Neulesen in `_gone`, sonst wäre
    das `Dismissible` nach dem Wischen noch im Baum. Zurück beendet
    zuerst die Auswahl (`PopScope`, #175).
  - **Der Vorschlag beim GPX-Import gilt JE FAHRT** (Betreiber,
    2026-10-07): Median der Steigraten aller Aufstiege (dieselben
    `ascentSections` wie die Kalibrierung, ohne Wegegraph — soll ohne
    Bereich gehen), gegen die Grenze √(Bio · E) der Bezugsraten
    √(Forstweg · Pfad) aus den GELERNTEN Werten. Im Band ±10 % um die
    Grenze, ohne Aufstieg oder ohne Höhen: kein Vorschlag, es gilt der
    Knopf („Ohne Vorschlag gefahren mit"); haben alle einen, steht der
    Knopf nicht da. In der Liste wird der Vorschlag für Fahrten ohne
    Profil nur angezeigt, nie von selbst gesetzt.
  - **Im Test liegt die vierte Fahrt unter dem Rand**: Die Zeilen sind
    mit Chip höher, und `ListView` baut faul — `scrollTo` vor jedem
    Tipp auf eine spätere Zeile.
- **Sensor-Rohdaten** (#36, seit 0.142.0, `sensor_log.dart`): das
  Mess-Werkzeug des Airtime-Konzepts (`docs/konzept-airtime.md` 8, 9),
  KEINE Erkennung. Vier Dinge, die man wissen muss:
  - **Seit 0.148.0 auch in der offiziellen App** (Betreiber 2026-10-31,
    vorher nur Dev-App): `sensorLogAvailableProvider` (= kein Web); der
    Schalter unter „Über TrailBuddy" („Wheelie, Sprung und Stoppie
    erkennen (Test)", ab Werk aus) und „Sensordaten teilen" im Menü einer
    Fahrt hängen daran, und `sensorLogProvider` ist außerhalb aus, auch
    wenn `Settings.sensorLogEnabled` einmal gesetzt war. Tests
    überschreiben den Provider.
  - **Über die Brücke** (`ride_sensor_log`, beim `arm` der Fahrt): Der
    Schalter gilt ab der NÄCHSTEN Fahrt. `serviceTick` ruft
    `sensorLogTick`, das den Logger beim ersten Takt startet; das Ende
    merkt der Logger selbst beim Schreiben (alle 2 s liest er die
    Brücke) — beendet die Fahrt den Takt, während der Dienst für einen
    Download weiterläuft, käme sonst kein Takt mehr. `onDestroy` stoppt
    ihn auch.
  - **Datei** `rides/sensors/<Fahrt-ID>.csv` (dieselbe Kennung,
    `rideIdFor`), Zeilen `a|w|g,<µs>,…`, Kopf mit den Spalten; gelesen
    von `tool/airtime_measure.py`. Gelöscht mit der Fahrt
    (`RideStore.delete`), geteilt per Pfad (`sensorLogShareProvider`,
    `XFile(path)` — nicht in den Speicher lesen, ~30 MB je Stunde).
  - **Zeit des Ereignisses**: `sensors_plus` meldet Systemstart +
    Zeitstempel des Sensors in µs; der Kanal liefert in Schüben, die
    Ankunftszeit taugt nicht. 100 Hz ohne
    `HIGH_SAMPLING_RATE_SENSORS` (erst ab 200 Hz nötig), keine neue
    Berechtigung. Ob der Sensor bei ausgeschaltetem Bildschirm im Dienst
    weiterliefert (Wakelock `allowWakeLock`), zeigt erst die Datei vom
    Gerät. Erste Fahrt (2026-10-30, 17 min): 111 Hz, eine Lücke über
    100 ms — er liefert; ob der Bildschirm aus war, ist nicht notiert.
  - **Licht und Nähe** (#491, seit 0.194.0, Datei v4, Zeilen `b` und
    `x`): Plugin `packages/tb_ambient` (Java wie `tb_voice`, damit es auch
    in der Engine des Dienstes hängt — ein Kanal in MainActivity fehlte
    dort). Nur mitgeschrieben, Merkmale für das Modell „Tasche/Lenker"
    (Plan in #491), noch keine Regel. Optional: ohne Sensor endet der
    Strom sofort, die Zeilen fehlen — fehlend heißt „unbekannt", nie
    „hell" oder „fern". Viele Näherungssensoren melden nur 0 oder den
    größten Abstand, deshalb steht der in jeder Zeile mit.
- **Wheelie, Sprung und Stoppie mit Rückmeldung** (#36, Wheelie seit
  0.143.0, Fusion und Sprung seit 0.144.0, Stoppie seit 0.145.0, hängt
  am Rohdaten-Schalter): `SensorFusion`
  (`sensor_fusion.dart`, reine Rechnung, `tool/sensor_fusion.py` in
  Dart — Halterung, Mahony, Ereignisse; Konzept 3a, Recherche Abschnitte
  8 und 9) bekommt im Logger jede Beschleunigung, jeden Kreisel-Wert und
  jedes GPS-Tempo; ein fertiger Wheelie wird Zeile `e`, ein Sprung Zeile
  `j`, ein Stoppie Zeile `s`, jedes ein Banner (`wheelie_notify.dart`),
  die stehende Benachrichtigung hat „Wheelie verpasst", „Sprung
  verpasst" und „Stoppie verpasst" — drei Knöpfe, mehr zeigt Android
  nicht; ein viertes Ereignis braucht einen anderen Weg. Sieben Fallen:
  - **EIN Hintergrund-Empfänger je App**: `flutter_local_notifications`
    merkt sich genau einen (`rideConfirmBackgroundResponse`). Die
    Wheelie- und Sprung-Knöpfe laufen deshalb durch ihn —
    `handleWheelieResponse` fragt zuerst und sagt `true` für alles mit
    Wheelie-Payload (Schlüssel `w`), auch den Tipp ohne Knopf; dasselbe
    in `_platformTaps`. Ein zweites `initialize` mit eigenem Empfänger
    ersetzte den der Trail-Frage. Auf iOS gilt dasselbe; der Empfänger läuft
    dort in einer eigenen Engine des Pakets, und die Knöpfe stehen in den
    Kategorien `tb.wheelie`/`tb.jump`/`tb.stoppie`/`tb.missed`.
  - **Zwei Isolates hängen an dieselbe Datei**: der Logger im Dienst,
    die Antwort im Isolate des Pakets — je eine kurze Zeile mit
    `FileMode.append`; für ein Mess-Werkzeug reicht das, eine Sperre
    gibt es nicht.
  - **Gerechnet wird mit Verzug, aber wie das Werkzeug**: ein Wert erst,
    wenn ein GPS-Punkt 1,5 s nach ihm da ist (dv/dt schaut voraus);
    Beschleunigung und Kreisel kommen in Schüben, die Fusion mischt nach
    der Zeit des Sensors. Bleibt ein Sensor aus, wartet sie höchstens
    1 s auf ihn, ohne GPS höchstens 30 s. Banner 2–3 s nach dem
    Ereignis, ein Sprung nach den 3 s Tempo hinter der Landung.
  - **Dart = Werkzeug ist geprüft, nicht angenommen**: dieselbe
    synthetische Fahrt (Zufall `Noise`, in beiden Sprachen bitgleich;
    `test/rides/sensor_fusion_test.dart`) und `tool/fusion_replay.dart`
    gegen `airtime_measure.py --fused --list` auf echten Dateien. Wer
    eine Regel ändert, ändert sie in BEIDEN und vergleicht neu — eine
    Rundung reichte schon einmal für einen falschen 15-s-Wheelie.
  - **Keine Zeitgrenzen bei Wheelies**: Der Weg hält still, solange die
    Front oben ist (nur aus 3 s Ruhe), verrutscht ist die Halterung erst
    nach fünf Sekunden normalen Fahrens gekippt (Bremsen, Antreten,
    Kurve), gemeldet wird ein Wheelie erst mit der Front unten, und fällt
    vorher die Halterung weg, war er keiner. Langsamer werden mit der
    Front oben beendet ihn nicht.
  - **Ein Stoppie ist der Wheelie mit der Front unten, plus Bremse**
    (GPS-dv/dt ≤ −1 m/s² an einem seiner Takte, 0,3–3 s, Tempo nur eine
    Sekunde VOR dem Beginn — er endet oft im Stehen). Ohne die Bremse
    wäre jedes Drop-in einer (die Synthetik bei 110 s). Die Landespitze
    zählt ab dem Wert NACH dem auslösenden Takt — wie `bisect_right` im
    Werkzeug —, bis 0,5 s nach dem Ende; der Stoppie wird erst danach
    gemeldet.
  - **Die Halterung der letzten Fahrt** liegt in
    `rides/sensors/mount.json` (geschrieben alle 60 s und beim Stopp,
    seit 0.153.1 nur eine belastbare: `solidMount` — mitgebracht und nie
    verworfen, oder neu gelernt mit `kMountSolidSamples` Proben, davon
    `kMountSolidBrakes` vom Bremsen; „vorn" selbst gilt erst mit einer
    Brems-Probe, `_fwdMinBrakes`. Am 2026-11-01 lernten neun Kurven in
    den letzten 15 s „vorn" um 57° verdreht, gespeichert maß die App 91°
    als 35°. Nachspielen mit den Kopfzeilen `# mount` der Dateien und dem
    Tempo, Bestätigung beim Start prüft nur „oben") und steht als `# mount,…` im Kopf der neuen Datei;
    der Messbereich (`# range,…`) kommt über den Kanal
    `de.mcbuchi.trailbuddy/sensors` in `MainActivity.kt` — gelesen im
    Main-Isolate beim `arm` (`kRideDataSensorRange`), denn im Dienst gibt
    es den Kanal der Activity nicht.
- **Handy in der Tasche** (#491, seit 0.171.0, `pocket_watch.dart` pur;
  Recherche Sensorfusion 11). Vier Dinge, die man wissen muss:
  - **Die Regel ist die des Werkzeugs, bitgleich**: `PocketWatch` =
    `windows` + `classify` aus `tool/pocket_measure.py` (10-s-Fenster in
    Fahrt, ruhig = Streuung |a| < 4 m/s², Tasche = Median der Drehung der
    letzten 12 ruhigen Fenster > 0,35 rad/s). Die Synthetik zieht in
    beiden Sprachen dasselbe `Noise` in ganzen Mikrosekunden;
    `pocket_watch_test` vergleicht neun Stellen mit
    `pocket_measure.py --fingerprint`. Wer die Regel ändert, ändert beide
    und druckt die Zahlen neu. Ein Fenster schließt erst, wenn beide
    Sensoren UND ein GPS-Punkt hinter seinem Ende liegen.
  - **Die Fusion bleibt unberührt** (Dart = Werkzeug, oben): Die Tasche
    filtert im Logger (`pocketKeeps`: kein Wheelie, kein Stoppie, Sprung
    nur mit Landung ≥ 3,5 g) — weder Zeile noch Banner noch Nachricht.
    Die Rohdaten bleiben vollständig; `# pocket` im Kopf (angegeben) und
    die Zeile `o,<µs>,1|0` (erkannt) sagen dem Werkzeug, was galt.
  - **Halterung**: angegeben ⇒ keine geladen, keine gespeichert; erkannt
    ⇒ ab da keine gespeichert, und hatte diese Fahrt schon eine
    geschrieben, kommt die mitgebrachte zurück (ohne mitgebrachte wird
    die Datei gelöscht). Diesen letzten Weg deckt KEIN Test — eine
    belastbare neu gelernte Halterung braucht Bremsproben, die die
    Synthetik der Logger-Tests nicht hat.
  - **Die App erfährt es über `air:pocket:`** bei jedem Schreiben (2 s),
    nicht nur beim Wechsel — die Ansicht kann mitten in der Fahrt
    aufgehen. `AirtimeLiveState.pocket` blendet Wheelie und Stoppie in
    den Kacheln aus und setzt die Stand-Zeile auf „Tasche: nur Sprünge".
    Die Angabe reist als `kRideDataPhonePocket` über die Brücke (nur mit
    Erkennung), gilt also ab der nächsten Fahrt.
  Tests: `pocket_watch_test`, `sensor_log_test` (angegeben, erkannt).
  Gegenproben 2026-11-13: ohne Filter, mit geladener Halterung, ohne die
  Speichersperre, ohne den Ruhe-Filter — je rot.
- **Die Live-Ansicht** (#36 Schritt 4c, seit 0.148.0,
  `airtime_message.dart`, `airtime_live.dart`, `airtime_live_window.dart`):
  ein kleines Fenster unter der Fahrt-Karte oben auf der Karte — Fully von
  der Seite, Winkel, Zustand, laufende Zeit mit Spitze, offene Fragen mit
  „Stimmt"/„War keiner", Menü „… verpasst". Fünf Dinge, die man wissen
  muss:
  - **Der Dienst schickt, die Karte hört mit**: Der Logger kodiert je
    Schub die Takte (`air:live:`) und jedes Ereignis (`air:event:`) als
    Text über `sendDataToMain` — denselben Port wie die Punkte der Fahrt;
    `_onRideTick` gibt sie VOR `decodeRideTick` an
    `airtimeLiveProvider`. Ist die App zu, verwirft der Kanal still; die
    Banner bleiben der Weg.
  - **Die Fusion liest nur mit**: `keepLive` sammelt je Takt (10 Hz) ein
    `FusionLive` aus dem, was `_tick` ohnehin hat (Pitch gegen den Weg,
    Beginn und Spitze des laufenden Wheelies/Stoppies, Flugbeginn). Die
    Ereignisse bleiben bitgleich zum Werkzeug — der Test vergleicht mit
    und ohne. Ohne `keepLive` sammelt sich nichts an.
  - **Abgespielt wird nach der Zeit der Takte, mit Verzug**: Die Fusion
    rechnet je GPS-Punkt eine Sekunde auf einmal, 1,5 s hinter der Uhr
    (ohne GPS bis 30 s). `lagUs` reicht bis zum ältesten Takt jedes Schubs
    plus 0,2 s, wird nur langsam kleiner. **Gezeigt wird seit 0.152.3
    aber die Lage jetzt** (Betreiber 2026-11-04, 2,7 s waren zu viel):
    `SensorFusion.preview()` dreht die letzte Lage der Rechnung mit den
    wartenden Kreisel-Werten bis zum neuesten weiter, ohne Korrektur,
    und lässt den Weg auf einer Kopie mitlaufen wie in `_tick` (ohne das
    stand er nach „Front runter" bis 9° daneben). Der Logger schickt sie
    alle 100 ms als `air:now:`, nur mit einem neuen Kreisel-Wert; frisch
    (≤ 0,5 s, `kAirtimeNowFreshUs`) schlägt sie den abgespielten Takt,
    „Verzug" ist dann ihr Alter (~0,1 s). Phase, Beginn und Spitze
    bleiben die der Rechnung — der Zustand kommt also weiter 1,5 s
    später als der Winkel. Synthetik: höchstens 2,9° gegen den späteren
    Takt, außer am Sprung der Halterung bei 150 s (ohne Drehung, die der
    Kreisel sähe). Nur Anzeige: Werkzeug und Ereignisse kennen sie
    nicht. Die Sensorzeit ist Unix-Zeit (wie die Zeilen der Rohdaten),
    die Uhr `airtimeClockProvider` dieselbe Achse.
  - **Der Ticker läuft nur, solange noch Takte vor dem Abspielpunkt
    liegen** — sonst käme kein Widget-Test zur Ruhe, und ein Fenster, das
    immer zeichnet, kostete Akku. Der Flow-Test prüft
    `hasScheduledFrame` am Ende (Gegenprobe ohne das `stop`: rot).
  - **Das Live-Fenster und die Garmin-Uhr antworten wie das Banner**
    (ab Uhr-App 1.10.0 schlägt `WatchSync` das Ereignis der laufenden Fahrt
    nach Art und Beginn nach)
    (`answerAirtimeInApp`: `handleWheelieResponse`, dann das Banner mit
    seiner Kennung weg); antwortet man doch zweimal, nimmt das Werkzeug
    die letzte (Wörterbuch je Beginn). Offen bleiben höchstens fünf
    Fragen; „Fahrt zu Ende" leert das Fenster. Das Rad
    (`BikeSideView`) ist ein Bild, `assets/airtime/bike_side.png` (vom
    Betreiber mit Gemini erzeugt, freigestellt: Alpha aus der Helligkeit,
    512 px), eingefärbt mit `srcIn`; es dreht um die Hinterachse bei Front
    hoch, um die Vorderachse bei Front runter. Die Achsen stehen in
    Bildpixeln in `BikeSideView` (an den Reifen gemessen) — wer das Bild
    tauscht, misst sie neu. Über etwa 60° schneidet der Rand ab.
- **Trail-Werte in der App** (#36 Schritt 5, seit 0.149.0,
  `trail_values.dart` rein; Konzept Airtime 9 Punkt 5): Airtime, Max G,
  Wheelie und Stoppie je Trail-Stück, hinter dem Test-Schalter, alles
  lokal. Vier Dinge, die man wissen muss:
  - **Die Quelle ist `rides/sensors/<id>.events.csv`**
    (`sensorEventsPath`), nicht die Rohdaten (30 MB je Stunde) und nicht
    die Fahrt-Datei: Der Logger schreibt dort jedes Ereignis (dieselben
    Zeilen `e`/`j`/`s`), `handleWheelieResponse` jede Antwort
    `l`/`k`/`p` (kein „verpasst"). `RideStore.airtimeLog(id)` liest sie,
    `delete` nimmt sie mit. Die Gegenprobe ohne das Schreiben dort ist in
    `sensor_log_test` rot.
  - **Gezählt wird nach der Zeit**: Ereignisse beginnen auf der Achse der
    Sensoren (Unix-µs), Fixe und Punkte tragen dieselbe Zeit. Folgeansicht
    ab `NavController.trailSince` (Einfahrt laut `NavTrailWatch`), „Trail
    geschafft" von der Einfahrt bis `endedAt`, Zerlege-Blatt von Punkt zu
    Punkt der Zeile, „Meine Fahrten" die ganze Fahrt
    (`rideAirtimeProvider`). Ein Ereignis kommt 2–4 s nach der Landung
    an — das Blatt „Trail geschafft" rechnet deshalb nach, solange es
    steht.
  - **Die App kennt alles über `airtimeLiveProvider.log`**: Kanal-
    Ereignisse, Antworten im Fenster, und beim ersten Schub einer Datei
    das, was dort schon stand (die App kann mitten in der Fahrt
    aufgehen). Ohne Schub (`active` falsch) zeigt die Ansicht nichts,
    auch keine Nullen. Die Benachrichtigung der Navigation liest im
    Dienst `sensorLogEvents()` — dort fehlen die Antworten.
  - **Max G ist über 40 ms gemittelt** (`_flightSample`, `landing_axis`
    im Werkzeug): dasselbe Fenster und dieselbe Summenfolge wie der
    Betrag, damit Dart und Werkzeug bitgleich bleiben (2,9813512729506604 g
    auf der Synthetik). Gegenprobe mit dem Rohwert: der Test „ein
    einzelner Ausreißer" sieht 9,0 g statt unter 5.
- **Airtime unter Buddys** (#36 Schritt 6, seit 0.158.0, Patch 029;
  `airtime_share.dart` pur, `airtime_providers.dart`,
  `airtime_widgets.dart`, `lib/data/airtime_repository.dart`; Konzept
  Airtime 4/5, Design 16). Fünf Dinge, die man wissen muss:
  - **Die Fahrten sind der Korb**: kein Auftrag im Ausgangskorb.
    `AirtimeSync.run` rechnet alles neu (`computeAirtimeShare`: je Fahrt
    `knownTrailSectionsOf` gegen das sichtbare Netz, `TrailValues.of` je
    Stück) und schickt alle Bestwerte in einem Aufruf plus den Zähler;
    Fehler werden geloggt, der nächste Anstoß schickt alles noch einmal.
    Angestoßen von `AirtimeSyncTrigger` in der Hülle (Start, jede Änderung
    von `ridesProvider`) und beim Einschalten. Läuft nie doppelt.
  - **Gemessen heißt: es gibt Sensordaten** (`sensorLogPath != null`) —
    ohne sie wäre eine leere Liste „Bodenpersonal". Geplante und
    übernommene Fahrten zählen nie.
  - **Wer nicht teilt, sieht nichts**: `airtimeBoardProvider` ist null,
    solange `airtimeShareProvider` aus ist (und der hängt am Test-Schalter).
    Ausschalten löscht ZUERST auf dem Server und schaltet erst dann um —
    ohne Netz bleibt der Schalter an, mit Leiste.
  - **`ref.invalidate(airtimeBoardProvider)` nicht aus dem
    `AirtimeShareNotifier`**: Der Board-Provider hängt an ihm, das ist in
    Riverpod ein `CircularDependencyError` (im Flow-Test gefunden). Er
    lädt über `watch` von selbst neu.
  - **Das 30-Tage-Fenster des Betrachters im Kalender**
    (`airtimeCounterFresh`: `DateTime(y, m, d - 30)`), nicht mit
    `subtract`: über die Zeitumstellung im Oktober lag die Grenze eine
    Stunde neben Mitternacht (`airtime_share_test`).
  Tests: `test/rides/airtime_share_test.dart` (pur),
  `test/flows/airtime_share_flow_test.dart` (Gegenproben: ohne Abgleich
  beim Start, Anzeige ohne Teilen, Ausschalten ohne Löschen — je rot),
  RLS in `matcher_check.sql` Block 32, Rechte in `grants_check.sql`.
