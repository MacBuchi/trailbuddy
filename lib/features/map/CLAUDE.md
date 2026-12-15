# TrailBuddy — Arbeitsregeln für `lib/features/map/`

Teil der Root-`CLAUDE.md`, ausgelagert, damit dieses Wissen nur geladen
wird, wenn hier gearbeitet wird. Was überall gilt (Workflow, Version
Guard, Konventionen, Tests) steht weiter dort, ebenso der Index aller
Teildateien. Die Blöcke sind wörtlich übernommen; Verweise wie „siehe
oben“ können in eine andere Teildatei zeigen — der Index sagt, in welche.

## Technik-Notizen

- **Orte auf der Karte** (#12, `lib/features/map/poi*.dart`): seit
  0.18.0 als fertige Dateien vom EIGENEN Kartenhost (Konzept
  `docs/konzept-offline-karten.md` 3.4, Weg 3 — Betreiber, 2026-09-28),
  vorher live von `overpass-api.de`. `poi-data.yml` (monatlich am 2.,
  von Hand mit `plan`/`publish`) liest die Geofabrik-Extrakte aller
  Länder im Kartenrahmen (seit #73: DACH, Liechtenstein, Norditalien,
  Ostfrankreich, Benelux, Dänemark, Südschweden, Tschechien, Polen,
  Slowakei, Ungarn, Slowenien, Kroatien) mit `osmium`, filtert jedes
  gleich nach dem Download vor (eins nach dem anderen, sonst reicht die
  Platte nicht), `tool/poi_extract.py` behält die 15 Arten IM RAHMEN
  (`--bbox`, `POI_BBOX` = `DACH_BBOX` der Karte = Rahmen der Übersicht,
  ein Test hält alle drei zusammen) und schreibt je Rasterzelle und Gruppe EINE Datei
  (`pois-<build>/<zeile>_<spalte>.<gruppe>.json`) plus das Manifest
  `pois.json`, das den Bau und die Zellen mit Inhalt nennt; Upload nach
  R2 neben das Archiv, dann Rücklesen der öffentlichen Kopie mit
  Origin-Header und Byte-Vergleich je Gruppe. Fünf Dinge, die man wissen
  muss:
  - **Warum nicht aus den Kacheln:** Protomaps schreibt Hütte,
    Gasthaus, Trinkwasser & Co. erst ab Zoom 15 in die Kacheln (in der
    Quelle nachgelesen, 2026-09-28), unser Archiv endet bei 13, und der
    Stil zeigte sie ohnehin erst ab 16 und nur als Text. Ein
    Zoom-15-Archiv wäre ein Vielfaches je gespeichertem Bereich.
  - **Die Arten stehen ZWEIMAL** — `PoiKind` in `poi.dart` und
    `tool/pois/kinds.json` für das Werkzeug; `test/map/poi_test.dart`
    hält Reihenfolge, Regeln und Gruppen zusammen. Die ERSTE passende
    Art gewinnt (Biergarten vor Gasthaus: `biergarten=yes`); Parkplätze
    ohne `access=private/no`; Ladesäulen nur mit `bicycle=yes`.
  - **Das Manifest gilt 24 h (seit 0.192.2, `PoiManifests`, vorher je
    App-Lauf), eine Zelle je Gruppe wird einmal gefragt und danach auf
    dem Gerät behalten** (#596 H4, unten), und nur, wenn das Manifest sie nennt — eine leere Zelle
    kostet keine Anfrage. Erst ab Zoom 12, Raster 0,1° × 0,15° (dasselbe
    `floor()` auf denselben Doubles in Dart und Python); der Filter ist
    gerätelokal (`Settings.poiGroups`, Vorgabe nur „Wasser"). Ist alles
    aus, geht KEINE Anfrage raus. **Im Edge-Cache liegen sie seit der
    Cache-Regel H1** (2026-11-20, `docs/konzept-traffic.md`; vorher
    `DYNAMIC`, Cloudflare cacht `.json` ab Werk nicht; Manifeste 300 s,
    gebaute Dateien `immutable` — ein Workflow, der den
    `Cache-Control`-Header vergisst, fällt still aus dem Cache); kein neues
    Netzziel, der Host steht schon in der Datenschutzerklärung.
  - **Ohne veröffentlichten Bau gibt es keine Orte**: 404 auf das
    Manifest heißt „Orte gerade nicht erreichbar", bis `poi-data.yml`
    einmal auf `main` gelaufen ist. Ein Bau mit unter 100 000 Orten
    wird nicht veröffentlicht (kaputter Extrakt); der vorige Bau bleibt
    einen Lauf lang liegen.
  - Der Test-Harness hängt `FakePoiSource` ein, weil die Karte beim
    Einpassen auf einen Trail über Zoom 12 liegt. Die Nadeln liegen über
    den Trail-Linien (Fassade) und tragen nie eine der Trail-Farben; das
    Kuchenstück ist gezeichnet (`PoiGlyph`). Der Detailfilter
    (`Settings.poiHiddenKinds`) blendet nur aus, geladen wird je Gruppe.
- **Glatte Linien und Namen am Trail** (seit 0.44.0, Betreiber
  2026-09-29): Die Trail-Linien werden fürs BILD mit Chaikin geglättet
  (`line_smoothing.dart`, drei Durchgänge, NUR an Ecken ab 12° und
  Abschnitten ab 2 m, Anfang und Ende fest, einmal je Trail im
  Karten-Screen gemerkt); Abgleich, Länge, Höhen, Deckung und
  Zerlegung rechnen weiter mit den Originalpunkten, die Trefferprüfung
  mit der geglätteten Linie. MapLibre zeichnet Linien mit runden Ecken
  (`RoundPolylineLayer` — das Paket setzt kein `line-join`, spitz auf
  Gehrung sah jede Kehre wie ein Knick aus). Der Name steht ab Zoom 14
  (`kLineLabelMinZoom`, 256er; seit 0.74.2 dieselbe Stufe wie die
  Schilder, #184) AUF der Mittellinie (seit 0.74.2, #181 — daneben las
  er sich wie der Name des Nachbarwegs; kein `text-offset`; der weiße Saum
  `kLineLabelHaloWidth`, 2,5 px statt 1,5, hält ihn auf jeder
  Linienfarbe lesbar — beide Engines lesen die Zahl): MapLibre als Symbol-Ebene
  `symbol-placement: line` über allen Linien (`LineLabelLayer`, Kollision
  und Wiederholung macht MapLibre), **Schrift `noto-sans-medium`** — der
  Glyphen-Ordner, nicht „Noto Sans Medium" (der Stil wird umgeschrieben,
  diese Ebene nicht; der falsche Name lässt den Text still weg, ein Test
  prüft den Ordner). flutter_map kann keinen Text auf einem Pfad: einmal
  in der Mitte, gedreht, nie kopfüber (`lineLabelAnchor`).
  **Flüssig bleibt es, weil nichts unnötig übertragen wird** (gemessen
  2026-09-29, 200 Trails à 2 km): Das Glätten sind wenige ms einmal je
  Laden; teuer war die Übertragung an MapLibre (GeoJSON-Text, 30–60 ms auf
  dem Rechner), und die lief bei JEDEM Neuaufbau des Karten-Screens —
  jede Positionsmeldung, jeder Kamera-Stillstand. `MapLibreLineCache`
  gibt für eine unveränderte Gruppe (Stil, DIESELBEN Punktlisten, Namen)
  die alten Ebenen-Objekte zurück, das Paket überträgt dann nichts
  (0,2 ms). Die Glättung nur an Ecken hält die Punkte beim 2,5-Fachen
  statt beim 7,7-Fachen. Wer die Punktlisten je Aufbau neu anlegt, hebt
  den Cache aus — der Test in `trail_line_look_test.dart` hält es fest.
  Seit 0.82.1 hängt die Glättung an der PUNKTLISTE, nicht am Trail, und
  die Ebenen gleicht `keyed_layers.dart` ab (siehe „Speichern ohne
  Neuladen des Netzes").
- **Kein NMEA, kein Binder-Aufruf beim Abmelden** (#586, seit 0.189.3):
  `geolocator_android` bis 5.2.0 meldete bei JEDEM Strom und Fix einen
  NMEA-Listener und GNSS-Status-Callback auf dem Main-Thread an und ab;
  hing der Standortdienst (Emulator, Android 16: Verklemmung in
  system_server zwischen `stopNmea` und `reportNmea`), stand die App im
  ANR. Seit 5.2.1 nur mit `useMSLAltitude` — das die App deshalb nie
  setzt. Das Paket ist direkt in `pubspec.yaml` festgeschrieben,
  `test/dependency_floor_test.dart` wacht über die Untergrenze; wer ein
  Plattformpaket wegen einer Absturz- oder ANR-Korrektur anhebt, trägt
  es dort ein.
- **Eigene Position** (`lib/features/map/position_provider.dart`,
  PilzBuddy-Muster): Der Strom (`positionStreamProvider`) fragt NIE nach
  der Berechtigung, nur der Knopf „Meine Position" über
  `positionFixProvider` — kein Systemdialog beim Start (Play: Prominent
  Disclosure). **Im Browser eigener Fix** (#400, seit 0.135.2,
  `_webFix`): `geolocator_web` 4.1.4 meldet in `requestPermission` jeden
  Fehler (auch Zeitüberschreitung) als `deniedForever`, wartet ohne Limit
  einen Tag und gibt `timeLimit` als Mikro- statt Millisekunden weiter —
  deshalb direkt `getCurrentPosition` (der Browser fragt dabei selbst)
  mit Dart-`timeout` 30 s. Hat der Browser gesperrt, nennt die Leiste die
  Adressleiste (`locationBlockedProvider`, außerhalb des Webs immer
  nein). **Läuft der Strom, gilt er** (seit 0.137.1,
  `currentPositionProvider` — alle Stellen, die auf Bitte einen Standort
  brauchen, lesen ihn statt `positionFixProvider`): Neben einem laufenden
  `watchPosition` beantwortet Chromium `getCurrentPosition` erst mit der
  nächsten NEUEN Position; wer stillstand, sah 30 s nichts und dann
  „Position nicht verfügbar" unter dem eigenen Punkt (in der Vorschau mit
  Playwright nachgestellt; `maximumAge` hilft nur, solange die letzte
  Meldung jünger ist). `positionFixProvider` bleibt die Naht, die der
  Harness ersetzt. Nur Vordergrund (`ACCESS_FINE/COARSE_LOCATION`, kein
  Background); die Position verlässt das Gerät nicht. Punkt in
  `MapPalette.ride` (nicht Blau — Blau heißt S1), Punkt und
  Kreis fangen keine Tipps ab. Gesten drehen die Karte nie
  (`InteractiveFlag.rotate` aus, MapLibre `rotate: false`); gedreht wird
  nur über `MapViewController.move(bearing:)` in der Folgeansicht der
  Navigation (#232, `lib/features/routing/CLAUDE.md`), und JEDE andere
  Bewegung und jedes Einpassen nordet wieder ein. Gedreht meldet
  flutter_map ein größeres Sichtfenster (die Hülle des gedrehten
  Rechtecks), die gerechnete Zoomstufe liegt dann bis etwa eine Stufe
  zu tief — für Orte und offizielle Trails egal, für Taps nicht: Die
  sind in der Folgeansicht aus. Der Harness hängt `fakePosition` /
  `FakePositionFix` ein, für Fixe nacheinander `positionStream`
  (Broadcast — `ref.invalidate` abonniert neu).
- **Karten-Engine und Fassade** (#31 Schritt 1, `lib/features/map/map_view/`,
  seit 0.16.0; PilzBuddy als Vorlage): `MapScreen` beschreibt nur noch,
  WAS die Karte zeigt (`MapViewLayers`: Kreise < Linien < Marker), und
  greift über `MapViewController` auf die Kamera zu. WIE gerendert wird,
  entscheidet `mapViewBuilderProvider`: **Android MapLibre** (nativer
  GPU-Renderer, `maplibre` exakt gepinnt, seit 0.3.7+1), **Web flutter_map** —
  ohne Schalter, `kIsWeb` ist eine Kompilierzeit-Konstante. Web sieht
  `package:maplibre` nie (bedingter Import, ein Test hält es fest).
  `flutter_map_view.dart` bleibt im Android-Build: Baut der
  MapLibre-Style nicht, fällt die Ansicht darauf zurück — ohne Style
  lieber die alte Karte als gar keine. Sechs Dinge, die man wissen muss:
  - **Tipps löst die FASSADE auf, nicht die Engine**
    (`map_hit_test.dart`, pur). TrailBuddys Inhalt sind Linien, und die
    beiden Engines treffen Linien verschieden. EINE Rechnung in Dart
    (Web-Mercator ohne Drehung, 12 px plus halbe Strichbreite) gibt auf
    beiden dieselbe Antwort: Linien zuerst (oberste gewinnt: Netz über
    offiziellen Trails), dann Marker. Die Nadeln tragen deshalb KEINEN
    `GestureDetector` mehr; `hitValue` ist ein `Trail`, `OfficialTrail`
    oder `Poi`, die Fahrt und der Positionspunkt haben keinen.
  - **Marker liegen immer ÜBER den Linien** — MapLibre kann Widgets nur
    über Style-Ebenen zeichnen, flutter_map folgt, damit beide Engines
    dasselbe Bild zeigen. Was ein Tipp trifft, entscheidet trotzdem die
    Prüfung, nicht die Zeichenreihenfolge (Abweichung von „Nadeln unter
    den Linien" aus #12).
  - **Die Kamera setzt MapLibre nur über `moveCamera`** (#68, seit
    0.26.1): `fitBounds` und `animateCamera` des Pakets laufen auf
    Android über `MapLibreMap.animateCamera`, und das WIRFT bei einer
    Dauer ≤ 0 ms („Null duration passed into animateCamera") — so kam
    jedes Einpassen von 0.17 bis 0.26 als Fehlerbericht an. Eingepasst
    wird mit `cameraToFit` (pur, `map_hit_test.dart`, Mitte in Mercator,
    Obergrenze in EINEM Schritt), dieselbe Rechnung fährt der Fake.
    `test/map/maplibre_camera_test.dart` hält am Quelltext fest, dass
    die Engine weder `fitBounds` noch `animateCamera` noch
    `Duration.zero` benutzt. Wer eine Animation will: Dauer > 0.
  - **Die Zoomstufe wird GERECHNET, nie gemeldet** (`MapViewCamera.zoom`
    aus Fenster und Pixelbreite, 256er-Web-Mercator). MapLibre zählt in
    512er-Kacheln, flutter_map in 256ern; dieselbe Zahl hieße zwei
    Maßstäbe (PilzBuddy 1.98.0). Orte (ab 12) und offizielle Trails
    (ab 8) hängen an der gerechneten. Die MapLibre-Seite rechnet an
    `initZoom`/`minZoom`/`maxZoom` und in `zoom` je eins um.
  - **Orte und offizielle Trails laden bei Kamera-STILLSTAND**
    (`onCameraIdle` → `_camera` im Screen → `poiCellsFor` /
    `officialViewFor`, pur), kurz verzögert, je Ausschnitt EIN Versuch.
    Sie sind keine Ebenen innerhalb der Engine mehr (`MapCamera.of` gibt
    es in MapLibre nicht).
  - **MapLibre trägt Farbe, Breite und Strich am LAYER**, deshalb
    gruppiert `polylineLayers` nach Stil (ein Netz kann hunderte Trails
    haben; PilzBuddy legt eine Ebene je Linie an, das trägt hier nicht);
    ein Rand wird zu einer breiteren Ebene darunter, ein Strichmuster in
    Bildpunkten zu Vielfachen der Breite. Der Genauigkeitskreis ist ein
    Polygon in Metern — `circle-radius` wäre ein Pixelmaß. `alignment`
    wird gespiegelt (PilzBuddy #409: bei `topCenter` hängt die Nadel
    sonst 40 px unter ihrem Ort). Marker werden bei Idle auf das
    Sichtfenster plus 25 % gefiltert (`visibleMarkers`), weil
    `WidgetLayer` jeden Marker in jedem Frame positioniert.
  - **Durchsichtig heißt Linie UND Rand zusammen** (#295, seit 0.117.0,
    `MapViewPolyline.opacity`/`pass`/`arrows`): MapLibre zeichnet den
    Rand dann NEBEN die Linie (`FadedLineLayer`, `line-gap-width` =
    Breite) statt als breitere Ebene darunter, beide mit `line-opacity`;
    flutter_map teilt die Linien in Läufe (`polylineRuns`: neue Deckkraft,
    neuer `pass`, nach Pfeilen) und legt einen durchsichtigen Lauf als
    EINE Fläche in `Opacity`. Ob sich Linien gleichen Stils an einer
    Überlappung mischen, ist je Engine anders (flutter_map: nie, eine
    Fläche). Das Routenband hat offene Schnittenden: MapLibre nimmt die
    Deckkraft je Feature und zeichnet Rand und Band einer Gruppe zusammen.
    flutter_map malt jede zusammenhängende Durchfahrt mit runden Ecken
    und wendet den Verlauf auf Rand und Füllung gemeinsam an.
    Pfeile: MapLibre „›“ entlang der Linie, flutter_map Winkel alle
    90 px (`lineArrowPlaces`). Breite 0 heißt kein Strich (Pfeil-Linien,
    Tippziele). Durchsichtiges Band mit Rand: `route_band_render_test`.
  - **Die Onlinekarte ist EIN Archiv auf dem eigenen Host** (#31
    Schritt 2, seit 0.17.0; `online_map.dart`, `map_providers.dart`):
    DACH als Protomaps-Basiskarte bis Zoom 13 auf Cloudflare R2 hinter
    `tiles.mcbuchi.de/trailbuddy/`, geschnitten, geprüft und
    hochgeladen von `map-data.yml` (monatlich und von Hand;
    `tool/map_tiles.py` prüft den Auszug gegen die Quelle UND die
    öffentliche Kopie über Range-Anfragen wie die App). Die App holt
    erst `dach.json` (den Zeiger auf `dach-<build>.pmtiles`) und liest
    dann kachelweise per Range — im Web `PmTilesArchive.fromUri`, in
    MapLibre `pmtiles://https://…`. Dateien mit Datum sind unveränderlich,
    nur der Zeiger wechselt: Eine Sitzung merkt sich Verzeichnisse, und
    ein überschriebenes Archiv ließe die Versätze in eine andere Datei
    zeigen; der vorige Stand bleibt einen Lauf lang liegen. Kein
    OSM-Raster mehr, auf keiner Plattform. Ohne Empfang wird das Manifest
    gar nicht erst geholt; ohne Manifest (Host weg, Datei kaputt) ist die
    Übersicht die Karte — still, und nur ein Fehler, der nicht nach
    Funkloch aussieht, wird gemeldet. **Das Manifest hat eine Frist**
    (#183, `kMapManifestTimeout`, 10 s), und der MapLibre-Stil wartet
    darauf nur `kMapManifestPatience` (1,5 s, `withinOrNull` in
    `lib/core/patience.dart`), dann zeichnet er die Übersicht und baut bei
    spätem Manifest neu — bei „Netz gemeldet, nichts kommt durch" stand
    die Karte vorher leer, bis das System den Abruf abbrach. Beobachtet
    wird dort `mapManifestProvider.future`, nicht der Zustand: Ein
    Zustandswechsel mitten im ersten Aufbau ließ dessen `.future` ohne
    Zuhörer nie fertig werden. Die Adresse ist eine KONSTANTE, keine
    Konfiguration: `test/release_workflow_test.dart` hält
    `kMapTilesBase` und `PUBLIC_BASE` im Workflow zusammen,
    `test/privacy_policy_test.dart` die Erklärung. R2-Zugang: die drei
    Secrets `R2_*` (API-Token, Object Read & Write auf den Bucket);
    fehlen sie, sagt es die Run-Summary. Bucket `buddy-tiles` mit
    Präfix je App — PilzBuddy kann später denselben Host nutzen. **Der
    Bucket hat EU-Jurisdiktion, und sein S3-Endpunkt heißt deshalb
    `<account>.eu.r2.cloudflarestorage.com`** — ohne `.eu` findet der
    Upload den Bucket nicht (Betreiber, 2026-09-28). **Bot Fight Mode
    ist für die Zone `mcbuchi.de` AUS** (#55): Im Free-Plan gilt er
    zonenweit ohne Ausnahme je Hostname und stellte dem Runner eine
    Managed Challenge (`403`, `cf-mitigated: challenge`), die kein
    Client der App lösen kann; der Verify-Schritt nennt sie seither mit
    Ray-ID. DDoS-Schutz ist davon unberührt. Was bleibt, ist ein
    Kostenrisiko (das Archiv ist zu groß für den Edge-Cache, jede
    Range-Anfrage ist eine R2-Class-B-Operation) — die Rate-Limiting-
    Regel und die Nutzungsbenachrichtigung stehen in #55, die Zahlen in
    `docs/konzept-offline-karten.md` Abschnitt 7.
  - **Der Stil ist ERZEUGT, die Übersicht auch** (`assets/map_style/`,
    `assets/offline_maps/overview_dach.pmtiles`, Zoom 0–7, ~9 MB;
    Glyphs `assets/map_glyphs/`, SIL OFL). `tool/transform_map_style.py`
    (u. a. `emphasize_paths`: Forstwege und Pfade als eigene Ebenen —
    Trails SIND die Wege) muss ein Fixpunkt bleiben;
    `tool/generated_assets.py --check` prüft Prüfsummen und Fixpunkt in
    CI, nach echtem Neu-Erzeugen `--update` im selben Commit. Die
    Übersicht liegt unter der Onlinekarte, sobald kein Empfang besteht
    ODER es keine Onlinekarte gibt (beide Engines dieselbe Regel); seit
    Schritt 2 ist das derselbe Stil aus demselben Format, PilzBuddys
    #137 (zwei Kartenstile nebeneinander) gilt hier nicht mehr. Auf dem
    Telefon aus einer materialisierten Datei, im Browser aus dem
    Speicher (`fromBytes`). `latlong2` 0.9 und `archive` 3.x, weil
    `pmtiles` 1.x daran hängt.
  Widget-Tests fahren `FakeMapView` (`test/fakes/fake_map_view.dart`):
  Marker-Kinder in einem `Wrap`, Kamera synchron simuliert, Tipps über
  DIESELBE Trefferprüfung (`tapMapAt`, `fakeMapLayers`);
  `useRealMap: true` pumpt die flutter_map-Engine für deren Interna. Die
  MapLibre-Platform-View ist im Widget-Test nicht renderbar — ihr Gate
  ist das Gerät, geprüft sind Composer, Style-Provider, Trefferprüfung
  und die Textzusagen (`test/map/`).
- **Die Tastatur überlagert, sie schiebt nicht** (seit 0.82.1, Feldbericht
  2026-10-02 „abgestürzt beim Eintragen von Trail-Details"; PilzBuddy
  #397): `resizeToAvoidBottomInset: false` an der Hülle (`router.dart`)
  UND am Scaffold der Karte. Die Karte hat kein Textfeld, alle liegen in
  Dialogen und Blättern darüber; ausweichend schrumpfte sie Bild für Bild
  der Tastatur-Animation, und mit ihr die native Fläche von MapLibre. Im
  Digest 2026-W40 stand dazu ein ANR aus 0.82.0 (Haupt-Thread in einem
  Systemaufruf, RSS 868 MB) — der Zusammenhang ist möglich, nicht
  belegt, und Sterne öffnen keine Tastatur (siehe darüber). Ein neues Textfeld IM Body der Karte müsste sein Inset selbst
  einrechnen. `test/flows/keyboard_inset_flow_test.dart` (Gegenprobe
  ohne die Zeile: rot).
- **Die Legende auf der Karte** (#182, seit 0.77.0,
  `lib/features/map/map_legend.dart`; Feldwunsch „ausklappbar, aber kaum
  sichtbar"): zu eine 16 dp schmale Lasche links mittig (Trefferfläche
  44 dp), auf die Proben untereinander. Vier Dinge, die man wissen muss:
  - **Eine Liste** (`legendSamples`) mit denselben Farben und Mustern
    wie die Karte (`mapGrades`, `mapLines`, `kLineDash*`,
    `kHaloDashExpert`) — ändert sich dort ein Muster, zieht sie mit. Auf
    dem Landton der Karte, auch in der dunklen App. **Wörter = Bedeutung**
    (#231, seit 0.83.5, Betreiber: Variante A): Gruppen-Überschriften
    (`legendGroupTitle`), beim Zustand die Wörter des Melde-Dialogs statt
    des Aussehens. Tour-Schritt 3 und „Die Karte lesen" verbinden beides
    („bröckelig heißt ausgefahren"); `map_tour_flow_test` hält Legende
    und Tour zusammen.
  - **Auf oder zu merkt das Gerät** (`Settings.mapLegendOpen`,
    `map_legend_open`, Vorgabe zu; `FakeSettings` ebenso).
  - **Eine offene Leiste hat den Platz** (Offline-Karten, Planer) und
    ein scharfes Zeichenwerkzeug auch; danach steht die Legende wieder,
    wie sie war.
  - **124 dp breit, weil die Blase der Tour daneben passen muss**
    (Schritt 3 leuchtet sie aus; die Blase braucht 200 dp, auf einem
    360-dp-Telefon). `test/flows/map_legend_flow_test.dart` misst sie
    hochkant und quer.
- **Die Ebene „Wege"** (#212 PR 2, seit 0.89.0, `way_layer.dart`;
  Aussehen `docs/design/README.md` 5a): Forstweg-Güte und
  Pfad-Schwierigkeit aus OSM, ein drittes Archiv vom eigenen Host
  (`ways.json` → `ways-<build>.pmtiles`, gebaut von `way-data.yml` /
  `tool/way_archive.py`). Ab Werk an, Schalter „Wege" in „Kartenebenen"
  (`Settings.wayLayerEnabled`, `way_layer_enabled`). Fünf Dinge, die man
  wissen muss:
  - **Das Format steht zweimal** — `kWaysFormat`/`kWaysZoom`/
    `kWaysLayer`/`kWaysKey` hier, `FORMAT`/`ZOOM`/`LAYER`/`KEY` und die
    Klassen-Codes im Werkzeug; `test/release_workflow_test.dart` und
    `test/map/way_layer_test.dart` halten beide Seiten zusammen. Ein
    fremdes Format lehnt das Manifest ab ⇒ keine Ebene. **Seit 0.91.0
    Format 2** (#213): 7 „Forstweg sehr schlecht" (grade5, `smoothness`
    ab bad, `surface=mud`) und 8 „Pfad sehr schwer" (ab S4/T4), an
    Pfaden `u` = `mtb:scale:uphill` für das Routing; 1–6 behielten ihre
    Codes. Deshalb zeichnet die App alte Bereichs-Archive (Format 1,
    0.90.0) unverändert richtig, nur gröber — die werden beim Öffnen
    nicht geprüft. Umgekehrt sehen Apps bis 0.90.0 nach dem Neubau von
    `way-data.yml` keine Ebene mehr (Manifest abgelehnt, still).
  - **Nur Zoom 13 im Archiv**: Darunter zeigt keine Engine etwas
    (MapLibre-Quelle min = max = 13, vector_map_tiles liefert unter dem
    `minimumZoom` des Providers leere Kacheln), darüber wird
    hochskaliert. Keine Ersatzkachel (`maximumTileSubstitutionDifference: 0`).
  - **Über ALLEN Kartenquellen, unter den Trails** — auch über den
    gespeicherten Bereichen, deren deckende `earth`-Fläche sie sonst
    zudeckte. MapLibre: `MapStyleOverlay` im Composer nach allen
    Vektorquellen; flutter_map: eigene `VectorTileLayer` nach der der
    Bereiche. `area_layer_order_test` und `maplibre_style_provider_test`
    halten beide fest. **Unter den Namen der Karte** (MapLibre seit
    0.99.1, Feldbericht 0.98.0 — der gedeckte Mittelstreifen strich jeden
    Namen durch): Der Composer hebt die Symbol-Ebenen der Online-Karte und
    der Bereiche hinter die Overlays (`MapStyleSource.labelsOnTop`; nicht
    die der Übersicht, deren Zoom-7-Namen gestreckt über der Detailkarte
    stünden); gleiche Namen aus zwei Quellen verdrängt MapLibres
    Kollisionsprüfung. **flutter_map noch nicht**: Dort bräuchte es eine
    zweite Kachelschicht nur für Namen. Seit dem Kachelspeicher im Browser
    (#155, 0.101.0) liest sie liegende Kacheln aus dem Speicher; beim
    ersten Ansehen fragten beide Schichten den Host — das braucht noch
    ein Zusammenlegen gleichzeitiger Anfragen im Lieferanten.
  - **Zwei Fassungen derselben Tabelle** (`wayStyleLayers(dashes:)`):
    MapLibre mit Band und Strich, flutter_map ohne Strich, weil
    `vector_tile_renderer` `line-dasharray` verwirft — dort trägt die
    Helligkeit (`webColor`). Wer eine Klasse ändert, prüft beide und die
    Breite gegen die Basislinie (Test liest den Stil). **Forstwege sind
    seit 0.98.0 eine Doppellinie** (#263): ein heller, deckender
    Mittelstreifen (`kWayTrackCore`, `kWayCoreShare`) auf dem Strich, in
    BEIDEN Engines — `vector_tile_renderer` kennt weder `line-offset`
    noch `line-opacity`, zwei versetzte oder halb durchsichtige Linien
    gingen dort nicht.
  - **Das Wege-Manifest wartet so lange wie das der Karte** und
    gleichzeitig (`patiently` in `maplibre_style_provider.dart`); kommt es
    später, baut der Stil neu. 404 (noch kein Bau), fremdes Format und
    Funkloch gehen still durch, damit nicht jede Installation im Digest
    steht, solange `way-data.yml` nicht veröffentlicht hat. Der Harness
    hängt `waysManifestLoaderProvider` auf null — ohne die Zeile fragte
    jeder Kartentest den Host. Offline kommen die Wege aus den
    gespeicherten Bereichen (seit 0.90.0, `lib/features/offline_areas/CLAUDE.md`),
    als oberste Wege-Quelle in beiden Engines.
- **Gesehenes bleibt liegen** (#155, seit 0.99.0 auf Android; Konzept
  `docs/konzept-offline-karten.md` 3.2): Was MapLibre vom Host geladen
  hat (Karte UND Wege), bleibt in SEINEM Ambient Cache
  (`mbgl-offline.db` in `filesDir`, Backup-Ausschluss), höchstens
  `kSeenTilesCacheBytes` (100 MB, gemessen), die älteste Kachel zuerst.
  Kein eigener Kachel-Lieferant — MapLibre hat keinen. Vier Dinge, die
  man wissen muss:
  - **Erst MapLibre Native 13.3 speichert PMTiles-Bereiche**
    (maplibre-native #4290: Schlüssel `url?_mlnRange=a-b`). Das Plugin
    0.3.5 verlangt `13.0.+`; `android/app/build.gradle.kts` erzwingt
    13.5.3 per `resolutionStrategy.force`, `android_manifest_test` hält
    es fest, solange das Plugin 0.3.5 ist. Geprüft (2026-10-08): Die
    jnigen-Bindungen von 0.3.5 lösen in 13.0 und 13.5.3 dieselben 1603
    MapLibre-Methoden auf. Wer das Plugin hebt, nimmt die Zeile heraus.
  - **Ohne Empfang muss die Quelle im Stil STEHEN**, sonst fragt
    MapLibre seinen Cache nie. Der Stil merkt sich deshalb das letzte
    frische Manifest von Karte und Wegen (`Settings.seenMapManifest`,
    `seenWaysManifest`, nur bei Änderung geschrieben) und nimmt es, wenn
    keins kommt (Funkloch, Balken ohne Daten, Host weg) — dann über der
    Übersicht, die durchscheint, wo nichts liegt. Frisch heißt wie
    bisher: keine Übersicht. Seit 0.193.0 heißt „frisch" auch „vom Host,
    höchstens 24 h alt" (#596 H4, „Manifeste einmal am Tag" unten). Ein gemerktes Wege-Manifest fremden Formats
    gilt als keins. `mapManifestProvider` bleibt „frisch oder null" —
    Bereiche, Planer und „Meine Bereiche" brauchen das Netz ohnehin.
  - **MapLibre liefert auch abgelaufene Kacheln**: Unsere Antworten
    tragen kein `Cache-Control: must-revalidate`, `isUsable()` ist also
    wahr; mit Netz fragt MapLibre trotzdem nach (eine Class-B-Operation
    je Kachel wie vorher, #55).
  - **Die Grenze setzt die MapLibre-Ansicht einmal je Lauf**
    (`OfflineManager.setMaximumAmbientCacheSize`); scheitert das, gilt
    MapLibres Vorgabe (50 MB). Im Widget-Test nicht prüfbar (Platform
    View), Gate ist das Gerät.
  **Im Browser seit 0.101.0** (`seen_tiles.dart`, flutter_map): ein
  eigener Speicher in IndexedDB, weil flutter_map keinen hat. Fünf Dinge,
  die man wissen muss:
  - **Erst der Speicher, dann der Host — auch mit Netz.** Der Schlüssel
    ist `<archiv>/z/x/y`, und Archive mit Datum sind unveränderlich; eine
    liegende Kachel ist nie veraltet, und jede gesparte Range-Anfrage ist
    eine R2-Class-B-Operation weniger (#55). Ein neuer Bau hat neue
    Schlüssel, die alten werden nicht mehr gebraucht und gehen zuerst.
  - **Abgelegt wird KOMPRIMIERT** (`PmTilesVectorTileProvider.rawTile`,
    gzip wie im Archiv), damit die 100 MB dasselbe heißen wie die Messung
    an den Archivgrößen; ausgepackt wird beim Liefern, mit demselben
    `GZipDecoder` wie `pmtiles` im Web. Achtung im Test: `writePmTiles`
    legt Kacheln ab, wie sie kommen — gzip also VORHER.
  - **Der Index liegt im Speicher** (Größe, Zeit, gzip je Kachel, als
    Text — keine Typfragen beim Zurücklesen), beim ersten Zugriff einmal
    ganz gelesen: Ein Fehlgriff kostet danach nichts, geräumt wird aus
    ihm heraus (über der Grenze bis 90 %). „Zuletzt gebraucht" wird
    höchstens stündlich neu geschrieben. Zwei Tabs führen je ihren Index;
    das kostet höchstens eine Kachel, nie eine falsche.
  - **Dieselbe Regel wie im MapLibre-Stil**, an EINER Stelle
    (`openHostArchive`): frisches Manifest ⇒ Host plus Speicher, und es
    wird gemerkt; keins (Funkloch, Host weg, Archiv geht nicht auf) ⇒ das
    gemerkte, nur der Speicher (`seenOnly`), und darunter die Übersicht
    (`seenOnlyProviders` in `flutter_map_view.dart`). Die Wege nur,
    solange ihr Schalter an ist.
  - **Nur im Browser** (`seenTileStoreProvider`, bedingter Import): Auf
    Android und auf der Test-VM gibt es keinen Speicher, und der
    flutter_map-Rückfall bleibt, wie er war. Geprüft auf der VM mit
    `newIdbFactoryMemory()` (`test/map/seen_tiles_test.dart`) und in einer
    ECHTEN IndexedDB unter dart2js (`test/web/`, CI-Schritt „Web-Test auf
    dart2js", `idbFactoryBrowser.persistent` als Nachweis). Ein privater
    Modus ohne IndexedDB ist ein leerer Speicher, kein Fehler.
- **Höhenlinien** (#271, seit 0.100.0, `contours.dart` = PilzBuddys
  Maschine Zeile für Zeile, `contour_layer.dart` pur, `contour_providers.dart`;
  Aussehen `docs/design/README.md` 5b): aus den Höhenkacheln, die Planer,
  Trail-Profil und Navigation ohnehin lesen — offline aus den Bereichen,
  online vom Host über `OnlineHeights` und den Sitzungsspeicher. Kein
  neues Netzziel, kein Asset. Schalter „Höhenlinien" in „Kartenebenen"
  (`Settings.contourLayerEnabled`, `contour_layer_enabled`, Vorgabe aus;
  `FakeSettings` ebenso). Sieben Dinge, die man wissen muss:
  - **Das Fenster IST eine Menge von z13-Kacheln** (alle, die der
    Ausschnitt berührt, plus die Nachbarin, wenn der Rand näher als 1,5
    Proben an einer Kante liegt), und die Proben liegen auf EINEM
    Weltraster (`gx = Kachel-x · 48 + Spalte`). Schieben innerhalb
    derselben Kacheln liest und rechnet nichts neu (`contourInputOf`,
    Maßstab auf Achtelstufen gerastert; Flow-Test zählt die Lesungen).
  - **Geglättet wird über das ganze Fenster, behalten nur das Innere**
    (`contourFieldFrom`): Am äußersten Ring hinge das 3 × 3 davon ab, wo
    das Fenster endet, und die Linien sprängen am alten Rand, sobald eine
    Kachelreihe dazukommt. Test: jede verbleibende Probe hat in jedem
    Fenster denselben Wert (Gegenprobe ohne den Schnitt: rot).
  - **Glätten ist an, und das ist angesehen** (2026-10-08, echte Kacheln
    vom Host, Brandenburg, Pfälzerwald, Innsbruck): Das Geländemodell ist
    ein Oberflächenmodell, Waldkanten machen 10–20-m-Stufen, ungeglättet
    104 statt 59 Linien im Flachen, die Mehrzahl Störringe. In den Alpen
    kostet es wenig Form.
  - **Die Regeln sind PilzBuddys** (Äquidistanz aus dem 75. Perzentil des
    Reliefs, ≥ 20 px zwischen Nachbarlinien, Schwellen in Pixeln und
    Metern je Pixel, nie Zoomstufen), mit drei Abweichungen: 10 m als
    feinste Stufe (ganze Meter statt 20-m-Stufen), Hauptlinien höchstens
    jede zweite (in den Alpen war sonst alles kräftig), und zwei
    Grenzen: über `kContourMaxMetersPerPixel` (40) oder
    `kContourMaxTiles` (64, eine KOSTENgrenze — jede Kachel ohne Bereich
    ist online eine R2-Class-B-Anfrage, #55) heißt es „Erst näher
    heranzoomen", ohne eine Kachel zu lesen.
  - **Die Reihenfolge der Prüfungen in `contourStateProvider` IST die
    Zusage**: erst der Schalter, dann die Grenzen, dann die Kacheln.
    Beobachten ist laden; Gegenprobe ohne die Schalter-Zeile: zwei
    Flow-Tests rot.
  - **In MapLibre ein EIGENER Abgleich unter der Wege-Ebene**
    (`KeyedLayerSync(firstSlot: kContourFirstSlot)`, `below:`): Die
    übrigen eigenen Ebenen liegen zuoberst, die Höhenlinien gehören unter
    Wege und Namen. Der Anker ist die erste Ebene der Folge aus Wegen,
    Symbolen und Rastern am Ende des Stils (`contourAnchorIn`), also über
    den deckenden Flächen der Bereiche (#82) — vor UND nach #272 (Namen
    über den Wegen). Fehlt er, unter die unterste eigene Ebene, nie
    zuoberst. Eigene Plätze ab 2^20, weil die Kennungen aus dem Platz
    kommen. `ContourLineLayer` statt `ml.PolylineLayer`: Das Paket nimmt
    die Breite nur ganzzahlig. Die Ebenen bleiben dieselben Objekte,
    solange `TerrainContours.key` gleich ist — sonst übertrüge jeder
    Neuaufbau das GeoJSON neu.
  - **In flutter_map** eine `PolylineLayer` VOR den Wege-Schichten, die
    Zahlen als gedrehte Marker gleich dahinter (`ContourLabelText`); kein
    Text entlang der Linie (`contourLabels` rechnet die Plätze). Gerechnet
    wird mit `compute` (Web inline); der Harness ersetzt die Naht
    `contourComputeProvider`, weil ein echter Isolate in der Test-Zone nie
    antwortet. Gemessen im JIT: 9 Kacheln Alpen 16 ms, 4 Kacheln 7–8 ms;
    auf dem Gerät noch nicht.
- **Regionen des Kartenhosts** (#220 Schritt 3, seit 0.104.0,
  `map_regions.dart`; Konzept `docs/konzept-regionen.md` §5): Welche
  Regionen es außer DACH gibt, sagt `regions.json` auf dem Host
  (`mapRegionsProvider`, gemerkt in `Settings.seenRegions`); jede Ebene
  wählt ihre Region nach der Lage. Sechs Dinge, die man wissen muss:
  - **DACH kommt aus dem Binary** (`kDachRegion`), nie aus dem Index —
    für DACH bleiben `mapManifestProvider`, `waysManifestProvider`,
    `heightsManifestProvider` und die `area…ManifestLoader` die Quelle,
    die Familien (`regionMapManifestProvider` & Co.) reichen für DACH nur
    an sie durch. Ohne Index (der Harness hat keinen) ist die App 0.103:
    jeder Bestandstest lief ohne Änderung.
  - **Der Index ist streng** (`parseRegionIndex`): Pfade genau
    `<id>/<ebene>.json`, Ordner `<id>/`, keine Überlappung; eine falsche
    Zeile verwirft den ganzen Index. Die Manifeste prüfen den Ordner
    (`checkRegionDir`) und den Namen (`dach-…` an der Wurzel, `map-…` im
    Ordner, nie über Kreuz) — beides wird Teil einer Adresse.
  - **Index und Manifeste anderer Regionen haben dieselbe Geduld wie das
    DACH-Manifest** (`regionsPatiently`, #183): Kommt der Index nicht in
    1,5 s, zeichnet der Stil mit den gemerkten Regionen, und ein später,
    ANDERER Index baut ihn neu. DACH startet vorher und wartet nie.
  - **MapLibre: eine Quelle je Region mit `bounds`** (`online`,
    `online-<id>`, Wege `ways-region-<id>` — der Präfix `ways` hält den
    Anker der Höhenlinien). **flutter_map: EINE Quelle**
    (`RegionTileProvider`), die je Kachel die erste Region fragt, deren
    Rahmen sie schneidet; mit nur einer bekannten Region deren Archiv
    selbst (`regionSource`). `seenOnlyProviders` schaut hinein.
  - **Begleitebenen nach Lage**: Orte je Zelle (`HostPoiSource`, je Region
    ein Manifest im Speicher), Höhen je Kachel (`RegionHeights` hinter
    `onlineHeightsFactoryProvider`), der Planer nach dem Rahmen der
    Planung (`onlineFillFactoryProvider(box)`). Außerhalb aller Regionen
    fragt keine Ebene; eine Region ohne Ebene im Index auch nicht.
  - **Kein Netz in Tests**: Der Harness setzt `regionsLoaderProvider` und
    `regionManifestLoaderProvider` auf null. Wer einen `ProviderContainer`
    ohne Harness baut und Karte, Orte, Höhen oder Bereiche liest, setzt
    `regionsLoaderProvider` selbst — sonst fragt der Test den echten
    Host (beim Bau mit einer Netz-Probe in den Ladern gesucht).
- **Gemerkte Startpunkte auf der Karte** (#543 Schritt 2, seit 0.182.0;
  Konzept `docs/konzept-startpunkte.md`, Daten in `lib/data/CLAUDE.md`,
  Aussehen Design-README 17; `start_point_layer.dart`,
  `start_point_sheet.dart`). Drei Dinge, die man wissen muss:
  - **Die 30-m-Regel ist pur** (`shownStartPoints`): Ein eigener Punkt
    verdeckt einen fremden am selben Platz, zwei fremde bleiben beide —
    keine Zusammenführung, kein Zähler (A1). Der Planer (Schritt 3)
    nimmt dieselbe Funktion für seine Liste.
  - **Ein Weg zum Anlegen** (`rememberStartPoint`): Ort-Blatt, langer
    Druck (fünfter Eintrag) und der fremde Pin enden im selben Dialog;
    der Name eines Ortes übernimmt nur Name und Lage, keine OSM-Kennung.
  - **Rückrufe aus dem Blatt laufen im Kontext der KARTE**: Das Blatt
    schließt vor der Aktion, und ein Dialog aus seinem Kontext käme nie
    zurück (`context.mounted` falsch, nichts gespeichert — im Test
    gefunden). Deshalb `onStart`/`onTarget`/`onRemember` wie beim
    Ort-Blatt; die Navi-App wird VOR dem Schließen gefragt.
  `test/flows/start_point_map_flow_test.dart` (Gegenproben: ohne
  30-m-Regel, ohne Zoomgrenze, Schalter ohne Wirkung — jede rot).
- **Suche auf der Karte** (#576 Stufe 1, seit 0.191.0, `map_search.dart`
  pur, `map_search_panel.dart`; Entscheidungen des Betreibers
  2026-11-19 in #576). Die Lupe steht oben in der Knopfspalte (Anker
  `MapCoach.search`), das Feld liegt oben über Bannern und Glühbirne.
  Vier Dinge, die man wissen muss:
  - **Gesucht wird nur im Bekannten** (A1): Trails des eigenen Netzes
    (`trailSearchTexts` wie die Liste), gemerkte Startpunkte
    (`shownStartPoints`, Name und Buddy) und die Orte der Zelle der
    Kartenmitte samt acht Nachbarn (`mapSearchPoiCells`, ~33 × 33 km)
    über Name UND Art in der Sprache der Oberfläche. Kein Suchdienst,
    kein neues Netzziel. Dazu seit 0.192.0 die Ortsnamen (Stufe 2,
    unten).
  - **Orte ALLER Gruppen**: Die Suche fragt `PoiController.ensure` mit
    `PoiGroup.values` — „Radladen" findet auch, wer „Rad-Service" auf der
    Karte aus hat; die Karte zeichnet weiter nur ihre Gruppen
    (`inCells(…, groups)`). Derselbe Weg wie die Karte: gespeicherter
    Bereich zuerst, sonst der Host; ohne beides sagt die Suche es.
  - **Geraten wird über ALLE Abschnitte**: Teiltreffer haben Abstand 0;
    gibt es irgendwo einen, gelten nur sie, sonst der kleinste
    Tippfehler-Abstand über Trails, Startpunkte und Orte zusammen
    („Meintest du …?"). Je Abschnitt nach Entfernung zur Mitte (ein
    Trail nach seinem nächsten Punkt), gekappt auf 20/10/20.
  - **Ein Treffer ist ein Tipp auf die Karte** (`_pickSearchHit`): Trail
    eingepasst und ausgewählt (Schnellkarte), Ort und Startpunkt in die
    Mitte (mindestens `kMapSearchFlyZoom`) und ihr Blatt
    (`_showPoi`/`_showStartPoint`, dieselben wie beim Tipp); wartet der
    Planer auf einen Punkt, ist der Treffer dieser Punkt. Zurück schließt
    das Feld (`PopScope`).
  Tests: `test/map/map_search_test.dart`,
  `test/flows/map_search_flow_test.dart` (Gegenproben 2026-11-19: nur
  eingeschaltete Gruppen, ohne `PopScope`, Trail ohne Auswahl, Raten je
  Abschnitt, ohne Art als Suchtext — je rot).
  **Stufe 2, Ortsnamen** (seit 0.192.0, `place.dart`, `place_source.dart`):
  Ortschaften (Stadt bis Weiler), Gipfel, Pässe/Sättel und Hütten,
  nur benannte, gebaut im selben Lauf wie die Orte (`poi-data.yml`,
  `tool/poi_extract.py`, Arten in `tool/pois/places.json`). Fünf Dinge,
  die man wissen muss:
  - **Zwei Formen derselben Einträge** im Präfix `pois-<build>/`: je
    Zelle `<z>_<s>.places.json` (im Bündel, kommt mit jedem Bereich mit:
    `_poiNames` im Downloader) und je Namensschlüssel
    `names/<schlüssel>.json`. Das Manifest nennt beides unter `places`
    (`PoiManifest.placeCells`/`placeNames`); alte Apps lesen nichts davon
    (unbekannte Gruppen und Felder fallen still weg, das Bündel legt die
    Zellen ungelesen ab). Bestehende Bereiche bekommen die Ortsnamen erst
    beim nächsten Speichern/Fortsetzen.
  - **Der Schlüssel**: Jedes Wort eines Namens (und von `name:de`,
    `alt`) legt den Eintrag unter seinen ersten zwei gefalteten
    Buchstaben ab; eine Datei über `NAME_SPLIT` (1500) Einträgen wird
    nach dem nächsten Buchstaben geteilt, bis `NAME_KEY_MAX` (4) — Wörter,
    die genau der Schlüssel sind, bleiben in seiner Datei. Gemessen am
    ersten DACH-Plan-Lauf (2026-11-19, 330 735 Ortsnamen): bis drei
    Buchstaben war „sch" 1,1 MB groß. Die App nimmt das LÄNGSTE getippte
    Wort und davon den längsten Anfang, den das Manifest nennt
    (`placeNameKey`, 4 → 3 → 2).
    **Nur dieser Schlüssel geht an den Host** — steht so in der
    Datenschutzerklärung.
  - **Faltung zweimal**: `fold()`/`name_words()` in Python und
    `foldSearchText`/`placeNameWords` in Dart müssen gleich falten, sonst
    liegt ein Name unter einem Schlüssel, den die App nie fragt.
    `places.json` trägt `fold_cases`/`word_cases`, beide Seiten prüfen
    sie (`--self-test`, `test/map/place_test.dart`).
  - **Online nur nach Tipp** (seit 0.192.2, #596 H5, siehe unten);
    **ohne Netz** (oder ein Bau ohne `places`): die Ortsnamen-Zellen
    aller gespeicherten Bereiche (`StoredArea.poiFiles`), gefiltert auf
    Wörter mit denselben zwei Buchstaben, je Lauf gemerkt; die Suche sagt
    „Ohne Netz: … nur aus deinen gespeicherten Bereichen". Region nach
    der Kartenmitte (#220).
  - **Ein Treffer fliegt** auf `PlaceKind.flyZoom` (Stadt 12 … Gipfel
    15, wer näher ist, bleibt); eine Hütte ist zugleich ein Ort der Karte
    (`asPoi`) und öffnet ihr Blatt, steht sie schon unter den Orten, fehlt
    sie unter den Ortsnamen. Die Karte zeichnet Ortsnamen nicht — die
    Grundkarte trägt sie. Der Harness hängt `FakePlaceSource` ein.
  Tests: `test/map/place_test.dart`, Flow „Ortsnamen" in
  `map_search_flow_test.dart`, Bereich in `area_downloader_test.dart`
  (Gegenproben 2026-11-19: Zellen nicht im Bereich, Hütte ohne Blatt,
  doppelte Hütte, kein Rückfall offline, ungeprüfter Schlüssel, kein
  Offline-Hinweis, Python-Faltung ohne `ss` — je rot).
- **Anfragen an den Kartenhost zählen** (#596 H7, seit 0.192.1,
  `host_requests.dart`, `HostRequestCounter.kt`; Konzept
  `docs/konzept-traffic.md`). Profil → „Entwicklung" (`/profile/dev`,
  `dev_screen.dart`) zeigt je Art (Karte, Wege, Höhen, Manifeste, Orte,
  Ortsnamen, Sonstiges), was seit Start oder „Zurücksetzen" ans Netz
  ging — nur in Dev-App und Web-Vorschau (`devToolsVisibleProvider`).
  Vier Dinge, die man wissen muss:
  - **Jeder Abruf beim Host geht über `hostClient()`, `hostGet()` oder
    `openHostPmTiles()`**, nie über `http.Client()`/`http.get`/
    `PmTilesArchive.fromUri` direkt — `host_requests_test` sucht in
    `lib/` danach (Ausnahmen: andere Hosts, mit Grund in der Liste).
    Kein `runWithClient`: Flutter garantiert die Zone von Rückrufen
    nicht, die Zählung wäre still lückenhaft.
  - **Eine Range-Anfrage mit 200 fragt der Client neu** (seit 0.209.2,
    `kHostRangeRetries` = 2): Der Host beantwortete am 2026-12-15 die
    ERSTE Anfrage an ein kaltes Archiv teils mit 200 und dem ganzen
    Archiv, jede weitere mit 206; `pmtiles` wirft dann „Unexpected status
    code: 200" (W47: „Höhen online nachladen", „Online-Karte öffnen").
    Der Körper wird nicht gelesen (abbestellt), jede Wiederholung zählt.
    MapLibre auf Android liest die Basiskarte nativ und wiederholt NICHT —
    die Ursache gehört auf die Seite von Cloudflare/R2. Dieselbe Regel in
    `tool/map_tiles.py` (`RANGE_RETRIES`) und den Proben von
    `map-data.yml`, `way-data.yml`, `height-data.yml` (mit Warnung).
  - **Die Archive teilen EINEN Client, der nie schließt**:
    `PmTilesArchive.fromUri(client:)` schließt einen übergebenen Client
    nicht, einer je Archiv bliebe offen liegen (`HttpAt` mit
    `closeClient` ist nur `@visibleForTesting` exportiert).
  - **Karte und Wege auf Android lädt MapLibre selbst** (OkHttp). Die
    Dev-App hängt vor dessen HTTP einen eigenen `Call.Factory`
    (`HttpRequestUtil.setOkHttpClient`, Dispatcher wie MapLibres
    Vorgabe: 20 je Host), der je Pfad zählt; Dart holt die Pfade über
    `de.mcbuchi.trailbuddy/host_requests` und teilt sie mit DERSELBEN
    Regel ein (`hostRequestKindOfPath`). OkHttp ist nur `compileOnly`,
    zur Laufzeit kommt MapLibres Fassung. Die echte App installiert
    nichts (`packageName.endsWith(".dev")`, `android_manifest_test`).
    **Vorher `MapLibre.getInstance`**: `setOkHttpClient` lädt
    `HttpRequestImpl`, dessen statischer Teil den Kontext von MapLibre
    liest — in `onCreate` ist das Plugin noch nicht da, die Dev-App
    0.192.1/0.192.2 brach bei jedem Start ab (0.192.3). CI sieht das
    nicht (kein Gerät); eine Änderung hier gehört einmal aufs Pixel.
  - **Auf iOS zählt `HostRequestCounter.swift`** (#644, seit 0.204.0,
    nur Debug-Build, derselbe Kanal; `ios/CLAUDE.md`).
  - **Gezählt wird, was ans Netz geht**: Was MapLibres Ambient Cache
    oder der Kachelspeicher bedient, erreicht weder OkHttp noch den
    Client. Ob MapLibre mit Netz abgelaufene Kacheln neu fragt, zeigt
    damit erst die Messung am Gerät.
- **Suche offline zuerst und Gesehenes für kleine Dateien** (#596 H5 und
  H4, seit 0.192.2; Konzept `docs/konzept-traffic.md`, Betreiber
  2026-11-20: „Erst nach Tipp weiter suchen"). Fünf Dinge, die man wissen
  muss:
  - **`PlaceSource.lookup(online:)`**: Ohne sucht die Quelle nur in den
    Ortsnamen-Zellen der Bereiche und in der GEMERKTEN Namensdatei des
    Schlüssels (das gemerkte Manifest jeden Alters nennt den Schlüssel) —
    keine Anfrage, auch kein Manifest. Die Zeile
    `map-search-places-online` schaltet `_online` im Feld an, bis es
    zugeht; jedes neue Feld fängt offline an. `offline: true` heißt nur
    noch „online gewollt, nicht erreicht".
  - **Laufende Abrufe werden geteilt** (`_inflight` je Namensdatei, je
    Orte-Zelle, je Manifest). **`whenComplete(() => map.remove(k))` hängt
    für immer**: `remove` gibt die Future selbst zurück, und
    `whenComplete` wartet auf das, was der Rückruf liefert — auf sich
    selbst. Immer ein Block ohne Rückgabe (beim Bau so gefunden, jeder
    Test lief in den 30-s-Timeout).
  - **`PoiManifests` gehört Karte UND Suche** (`poiManifestsProvider`):
    im Speicher je Lauf, gemerkt in `SeenHostFiles`, neu gefragt erst
    nach `kHostManifestMaxAge` (24 h); ohne Netz gilt das gemerkte jeden
    Alters. Das Schreiben des Manifests wird abgewartet (einmal am Tag),
    das der Zellen und Namensdateien nicht. Der Bereichs-Download fragt
    weiter frisch (`fetchPoiManifest`).
  - **Die Ablage** (`lib/data/seen_host_files.dart`): Schlüssel = Pfad
    unter dem Host (mit Bau), 20 MB, älteste nach Ablagezeit zuerst (kein
    „zuletzt gebraucht" — die Zeit ist zugleich das Alter des Manifests).
    Android eine Datei je Schlüssel in `seen_host/` (Name kodiert, flach;
    Backup-Ausschluss), Browser IndexedDB (`browser_db.dart` v5), der
    Harness `MemorySeenHostFiles`. Reihenfolge je Datei: Bereich →
    Ablage → Host.
  - **Treffer: genau, „beginnt mit", ein Wort, Rest** (`matchRank`), erst
    danach nach Entfernung — in jedem Abschnitt. Ein Ortsname setzt am Ziel
    `kMapSearchPinDuration` (6 s) die Nadel `map-search-pin`; ein Tipp auf
    die Karte (`_onMapTap`, `_onHit`) nimmt sie.
  - **Rang nur in der Nähe** (seit 0.193.0, Fund der Grundlinie):
    `_nearestFirst` nimmt den Rang nur bis `kMapSearchRankNearM` (30 km);
    weiter weg zählt nur die Entfernung. Zwei gleichnamige Orte in 110
    und 360 km standen sonst vor dem Ort mit Zusatz in 4 km.
  Tests: `place_test` (ohne Tipp, gesehen, geteilt), `poi_test`
  („Gesehenes"), `seen_host_files_test`, `test/web/seen_host_files_browser_test.dart`,
  `map_search_test`, Flow „Ortsnamen" in `map_search_flow_test`.
  Gegenproben 2026-11-20 (elf, je rot): online ohne Tipp im Feld und in
  der Quelle, Zelle nicht aus der Ablage, Manifest ohne 24 h, ohne altes
  Manifest offline, Namensdatei und Zelle nicht geteilt, Rang aus, keine
  Nadel, Nadel bleibt beim Tipp, gemerkte Namensdatei offline nicht
  gelesen.
- **Manifeste einmal am Tag** (#596 H4, seit 0.193.0,
  `host_manifests.dart`). Karte, Wege, Höhen, Regionen-Index und die
  Manifeste der übrigen Regionen laden über `HostManifests.load`, das
  Orte-Manifest weiter über `PoiManifests` (dieselbe Regel). Vier Dinge,
  die man wissen muss:
  - **Gemerkt wird erst, was sich lesen ließ**: `load(uri, parse)` prüft
    die frische Antwort mit dem Parser der Ebene, bevor sie in die Ablage
    geht. Ein gemerktes Manifest, das diese Fassung nicht liest (neues
    Format), gilt wie keins. 404 ist null und wird nicht gemerkt; für
    Karte, Wege und Höhen bleibt es ein `ClientException` wie vorher.
  - **Ein Netzfehler bleibt ein Fehler**, kein Rückfall auf ein altes
    Manifest: Was ohne Netz gilt, entscheidet jede Ebene selbst
    (`Settings.seenMapManifest` & Co.). Ein altes Manifest jeden Alters
    liest nur `remembered` (ohne Anfrage), etwa
    `rememberedHeightsManifest` für die Höhen ohne Netz.
  - **„Aktualisieren" in „Meine Bereiche" ruft `expire()`** und
    invalidiert die Manifest-Provider der Region (`planRegionRefresh`):
    Danach fragt jedes Manifest einmal frisch, erkannt an `_sinceExpire`
    je Schlüssel, nicht an einer Uhrzeit (eine Zeitmarke gleich der
    Ablagezeit hielt das Alte für neu, beim Bau so gefunden).
  - **`seenHostFilesProvider` wohnt hier** (vorher `poi_source.dart`, dort
    weiter exportiert). Die Lader-Nähte (`mapManifestLoaderProvider` &
    Co.) lesen `hostManifestsProvider`; der Harness setzt sie weiter auf
    null bzw. Fakes. Wer einen `ProviderContainer` ohne Harness baut und
    einen Lader liest, überschreibt `hostManifestsProvider` mit einem
    `get:` — sonst fragt der Test den echten Host.
  **Höhenkacheln** gehen seit 0.193.0 denselben Weg (`OnlineHeights.seen`,
  Schlüssel `<archiv>/13/x/y`, Base64 der ausgepackten Kachel):
  Trail-Profil, Export, Import und Höhenlinien lesen erst die Ablage,
  auch ohne Netz (`TerrainHeights` baut die Host-Quelle dann trotzdem,
  sobald es eine Ablage gibt; ihr Manifest ist offline null, der Schlüssel
  kommt aus dem gemerkten). Ein `ProviderContainer` ohne Harness, der
  offline Höhen liest, setzt `seenHostFilesProvider` auf null — sonst
  wartet die Quelle auf Regionen, während der Test abräumt
  (`nav_replan_test`, beim Bau so gefunden).
  Der Planer behält seine Kacheln weiter im Halter „Unterwegs geladen".
  Tests: `test/map/host_manifests_test.dart`, `online_fill_test`
  („Gesehenes"), `terrain_heights_test` („ohne Netz aus dem Gesehenen"),
  `offline_areas_flow_test` (`expire`). Gegenproben 2026-11-20 (alle rot):
  kein junges Manifest, `expire` leer, Abruf ungeteilt, gemerkt vor der
  Prüfung, „Aktualisieren" ohne `expire`, Höhen nicht gelesen bzw. nicht
  abgelegt, Fabrik ohne Ablage, offline ohne Host-Quelle, ohne gemerktes
  Höhen-Manifest, Rang ohne 30-km-Grenze.
- **Im Bereich keine Online-Ebenen** (#596 H3, seit 0.193.1, nur
  Android; `map_view/online_layers.dart`, Deckung
  `offline_areas/area_coverage.dart`). Deckt der Kachelspeicher den
  Ausschnitt bei Stillstand ganz, nimmt `OnlineLayerSwitch` die Ebenen
  der Online-Karte (`online`, `online-<region>`) und der Online-Wege
  (`ways`, `ways-region-<region>`) aus dem Stil; MapLibre lädt dann
  nichts mehr von dort. Beim Verlassen kommen sie an ihre Stelle zurück.
  Fünf Dinge, die man wissen muss:
  - **Raus und rein, keine Sichtbarkeit**: `maplibre` 0.3.7+1 hat am
    `StyleController` nur `addLayer`/`removeLayer`. Zurück kommt eine
    Ebene aus dem JSON des angewandten Stils (`styleLayerFromJson`), unter
    die nächste Ebene DES STILS danach, die liegt, sonst unter die
    unterste eigene der App (`_layerSync.bottomLayerId`). Was liegt,
    führt der Schalter selbst: `getLayerIds()` ist im Paket
    `@visibleForTesting`. `setStyle` wäre die Alternative gewesen und
    überträgt das ganze Trail-Netz neu.
  - **Gedeckt heißt: aus den FORMEN der fertigen Bereiche** (`coverAreasOf`:
    `complete`, kein Altbestand, kein Halter „Unterwegs geladen"), bei
    der Kachelstufe, die MapLibre fragt (`vectorTileZoom`: 256er-Zoom
    minus eins, abgerundet, gedeckelt bei 13). Unter Zoom 8 bleibt die
    Karte online. Wege zählen nur ab `kWaysZoom` und nur aus Bereichen mit
    Wegen; darunter bleibt ihr Stand. Ein Ausschnitt, der den Rahmen
    eines `RectShape` gar nicht berührt, gilt als ungedeckt, auch wenn er
    in dessen Randkachel liegt (`tilesWithin` prüft zuerst die
    Überschneidung) — die vorsichtige Richtung.
  - **Schwelle gegen Flackern**: Gehen erst, wenn der Speicher den
    Ausschnitt plus die Hälfte je Seite deckt (`kOnlineHideMargin`),
    zurück, sobald nicht einmal ein Viertel mehr gedeckt ist
    (`kOnlineShowMargin`). Entschieden wird nur bei Stillstand; wer
    während einer Geste weit hinauszoomt, sieht kurz den Landton.
  - **Der Anker der Höhenlinien kann eine Online-Beschriftung sein**:
    `_contourAnchor` weicht dann auf die nächste liegende Ebene aus
    (`presentAnchor`). Nach `setStyle` hat der neue Stil alles wieder:
    `reset`, dann VOR dem Abgleich der eigenen Ebenen neu entscheiden.
  - **Ein Fehler beim Umschalten setzt alles zurück** (gemeldet, die
    Online-Ebenen kommen wieder): lieber Anfragen als Löcher.
  Im Browser gilt das ohnehin schon (der Speicher kommt vor dem Host).
  Tests: `test/map/online_layers_test.dart` gegen den echten Composer und
  den mitschreibenden Stil (`test/fakes/recording_style.dart`).
  Gegenproben 2026-11-20 (alle rot): keine Schwelle, zurück immer nach
  oben, Wege der Bereiche mit hinaus, Fehler ohne Rückbau, ohne Deckel
  13, Anker nicht ausgewichen, halbe Bereiche zählen. Am Gerät geprüft
  (Pixel XL, 2026-11-20): MapLibre nimmt die Ausdrücke des
  Protomaps-Stils über `addLayer` an, die Reihenfolge stimmt, und der
  Zähler bleibt im Bereich bei 0 (Zahlen in `docs/konzept-traffic.md`
  H3).
- **Trail-Hotspots (#620)**: Unter Zoom 12 der gemeinsamen 256er-Skala
  ersetzt die Übersicht die Trail-Linien durch Ringe. Ein festes
  Web-Mercator-Raster mit 64 dp pro ganzzahliger Zoomstufe zählt jeden
  durchgelassenen Trail am gerichteten Start genau einmal. Der
  Ring steht in der Zellenmitte, sein Tipp zoomt zum Start eines Trails
  in der Zelle. Cache-Schlüssel sind die ganzzahlige Zoomstufe und die
  gefilterte Trail-Liste. Bei Kamerabewegung innerhalb der Stufe bleiben
  die Marker gleich. Der Planer, die Navigation und die Trail-Auswahl
  behalten die Linien, ebenso wartende Aufzeichnungen aus dem Ausgangskorb.
  Beide Engines verwenden dieselben Marker und dieselbe Trefferprüfung.
  Die Anzahl steht auf Lime. Der Ring fasst S3 bis S5 in einem Segment
  zusammen, die Detailkarte behält den gestrichelten Saum für S4/S5.
  flutter_map meldet Sprünge von `MapController` als `MapEventMove`;
  sie melden ebenfalls Stillstand, damit ein Tipp sofort neu gruppiert.
