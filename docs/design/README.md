# TrailBuddy — Design

*Stand 2026-09-29. Quelle: das Design-Projekt des Betreibers in Claude
Design („TrailBuddy Design", Turns 1–4), abgelegt in diesem Ordner. Hier
steht, was davon gilt und wo es im Code umgesetzt ist.*

Die Reihenfolge der Umsetzung (je ein PR) steht am Ende. Was hier steht,
ist verbindlich wie das Konzept: Wer im Code davon abweicht, ändert diese
Datei im selben PR. **Die Entwurfsdatei ist die Vorlage, diese Datei die
Entscheidung** — wo beide sich widersprechen (etwa Text in `#4F8A10` auf
Hell), gilt diese hier.

## 0. Die Vorlage in diesem Ordner

Das Design-Projekt, so unverändert wie möglich (Stand des letzten Syncs
2026-09-29 06:54 UTC):

| Datei | Was | Herkunft |
|---|---|---|
| `TrailBuddy Design.dc.html` | der Entwurf, alle vier Turns auf einer Leinwand | unverändert aus dem Projekt |
| `support.js` | die Laufzeit von Claude Design, die die Datei rendert | unverändert |
| `github.md` | die Sync-Notiz von Claude Design (welche Repo-Dateien es gelesen hat) | unverändert |
| `web/favicon.png`, `web/icons/Icon-512.png`, `web/icons/Icon-maskable-512.png` | die damaligen App-Symbole, die Claude Design aus dem Repo kopiert hatte (noch das Flutter-Standardsymbol) | byte-gleich aus Commit `8e10007` |
| `notification_icon_512.png`, `notification_icon_96.png` | das Statusleisten-Symbol (1f): weiß, Alpha, 12 % Rand | **neu gerendert** mit `tool/brand_icons.py` (`symbol_svg(px, NOTIFICATION_SCALE, None, 0, color="#FFFFFF", size="M")`) — das Original kam nur als Text über die Schnittstelle, byte-genau war es nicht zu übernehmen; seit Turn 1h bzw. C3 die neue Form, ohne die Herkunftsdaten (C2PA) des Originals |

**`navi/`** ist der zweite Entwurf: „Mountainbike-Navigation optimieren"
(Sync 2026-10-12, Turn 0 = Ist-Zustand aus `nav_view.dart`, Turn 1 =
der neue Modus; Abschnitt 13). So abgelegt, wie das Handoff-Bündel aus
Claude Design kam (`README.md` des Bündels, `project/Navigation.dc.html`,
`support.js`, `github.md`, die Kopie des Logos); nicht übernommen das
Vorschaubild, und die sechs Schriften im Bündel sind byte-gleich mit
`assets/fonts/` — dort liegen Symlinks statt 650 KB Kopie.

**`trailbuddy-logo/`** ist der Handoff des Logos „Serpentine C3"
(2026-10-01), so abgelegt, wie er aus Claude Design kam: `README.md`
(Anweisungen), `reference/TrailBuddy Logo C3.dc.html` (die Leinwand mit
der parametrischen Form, `build()`), `flutter/trailbuddy_logo.dart`
(Widgets mit den abgetasteten Stichproben), fertige PNGs und SVGs. Die
App nimmt davon NUR die Stichproben — sie stehen in
`tool/brand/logo_c3.json`, und `tool/brand_icons.py` erzeugt daraus alle
Symbole und `lib/core/widgets/trailbuddy_logo_geometry.dart`. Die
fertigen Bilder des Handoffs sind Vergleich, nicht Quelle (Abschnitt 4).

Nicht übernommen: `.thumbnail`, das Vorschaubild, das Claude Design selbst
für die Projektübersicht erzeugt.

**Ansehen:** `TrailBuddy Design.dc.html` im Browser öffnen (sie lädt
`support.js` daneben). Die Datei holt Schriften und Symbole von Google
Fonts und React von unpkg.com — das betrifft nur die Vorlage beim Ansehen,
nie die App. Namen, Trails und die Mailadresse darin sind Beispiele.

## 1. Grundidee

Sportlich und kartografisch: ein Signal-Lime als Marke, Mono-Ziffern für
Länge, Höhenmeter und S-Grad, schmale Großbuchstaben für Titel. Hell und
dunkel. **Die Farbe eines Trails sagt seine Schwierigkeit** — in
Pistenfarben, auf der Karte, im Streifen der Liste und im Schild
(Betreiber, 2026-09-29: „nicht nach Buddy / mein Trail, sondern nach den
Schwierigkeitsstufen"). Der Entwurf hatte es umgekehrt (Farbe =
Beziehung, Schwierigkeit nur als Form und als Schalter „Pisten-Brille");
das gilt seit 0.42.0 nicht mehr. Wem ein Trail gehört, sagt nur noch das
Wort („MEIN", „JAN, MIRA", „Du und 2 Buddys") — farblich gar nicht. Der
Charakter bleibt Symbol, nie Farbe: Eine Linie trägt nur eine Farbe, ein
Trail bis zu zwei Merkmale.

## 2. Farben (Turn 1a, 4a) — `lib/core/app_colors.dart`

| Token | Dunkel | Hell |
|---|---|---|
| Grund | `#0E1411` | `#F3F2EC` |
| Fläche | `#161E19` | `#FFFFFF` |
| Fläche 2 | `#1F2923` | `#ECEBE4` (nicht im Entwurf) |
| Linie | `#2A3630` | `#E4E3DB` |
| Text | `#F2F4EF` | `#131A16` |
| gedämpft | `#9AA69D` | `#5E6B62` |
| Knopf | `#B6F04A`, Schrift `#0E1411` | derselbe |
| Marke als Zeichen (Logo) | `#B6F04A` | `#4F8A10` („Marke auf Hell") |
| Marke als Text | `#B6F04A` | `#3D6E0B` ¹ |
| Hinweis als Text | `#FFD23F` | `#7A5C00` ¹ |

¹ Abweichung vom Entwurf, der `#4F8A10` auch für Text zeigt: Als Text
erreicht es auf Weiß nur 4,2:1, verlangt sind 4,5:1. Dasselbe für Warnung
(`#A94510`) und Buddy (`#0A7299`) als Text, und für das Hinweis-Gelb
(`#F2B600`, 1,9:1) als Wort in der Liste („NEUER HINWEIS", seit 0.38.0;
seit 0.147.0 „NEUE MELDUNG", #433).
`test/core/app_theme_test.dart` prüft jedes Paar.

**Trail-Farben = Schwierigkeit** (Linie, Streifen, Schild;
`GradePalette`, seit 0.42.0):

| Stufe | Dunkel | Hell (auch Karte) | Form auf der Karte |
|---|---|---|---|
| S0 | `#4CC46E` | `#1F7A3A` | durchgezogen |
| S1 | `#5A9BF0` | `#1F6FD1` | durchgezogen |
| S2 | `#F0605C` | `#C62828` | durchgezogen |
| S3 | `#F2F4EF` | `#131A16` | durchgezogen |
| S4, S5 | `#F2F4EF` | `#131A16` | Saum gestrichelt (seit 0.51.0; davor die Linie) |
| ohne Einschätzung | `#9AA69D` | `#6B756F` | durchgezogen |
| **Uphill** (schlägt die Stufe) | `#E060D0` | `#B0279C` | durchgezogen; im Schild ein Pfeil ↗ statt der Form |

**Uphill** (Betreiber, 2026-09-29: „hier macht Symbol und Farbe Sinn"):
Die Pistenfarben beschreiben eine Abfahrt; ein Trail, unter dessen
angezeigten zwei Merkmalen Uphill ist (dieselbe Lesart wie die Filter),
trägt Magenta statt seiner Stufe — auf der Karte, im Streifen und im
Schild. Das Schild behält den Grad („↗ S2"): Er sagt, wie technisch die
Auffahrt ist. EINE Regel für alle drei Stellen: `trailColorOf` in
`grade_shield.dart`. Magenta seit 0.77.2 (#195, Betreiber): Das Petrol
davor (`#00796B`) lag im Farbton 35° neben S0-Grün und sah auf der Karte
gleich aus; Violett heißt „offiziell". Ein Test verlangt ≥ 40° Abstand im
Farbton zu S0–S2, offiziell, Marke und Buddy (`app_theme_test.dart`). Das
Rosa der Kandidaten liegt nah, steht aber nur in der Vorschau des
Zerlege-Blatts.

Die Töne des Entwurfs (S0 `#2E9E4F`, S2 `#D6322F`) sind nachgedunkelt:
Auf ihnen steht im Schild weiße Schrift, verlangt sind 4,5:1. Im Dunklen
hellere Töne mit dunkler Schrift, und „schwarz" ist dort die Textfarbe —
ein schwarzer Streifen auf dunkler Karte verschwände. Jede Stufe hat
≥ 3:1 auf Fläche, Grund und dem Landton der Karte (Test).

**Der Zustand eines Trails (#101, Rework E9) ist die Art der Linie**,
nie eine Farbe — Farbe heißt Schwierigkeit (`trailLineStyleOf` in
`grade_shield.dart`, eine Regel für beide Engines):

| Zustand | Linie |
|---|---|
| 5 top gepflegt, 4 gut, keiner | durchgezogen |
| 3 ausgefahren | bröckelig (lange Striche, kurze Lücken, 10/3) |
| 2 abgerockt | gestrichelt (5/5) |
| 1 kaum fahrbar | gestrichelt und verblasst (45 %) |

Nur ein BESTÄTIGTER Zustand zählt; ein unbestätigter steht verblasst im
Blatt. Weil die Linie den Zustand trägt, wandern **S4/S5 auf den Saum**:
der weiße Rand gestrichelt (6/4). Der Saum ist auf beiden Engines eine
eigene, breitere Linie darunter (in flutter_map eigens gezeichnet, weil
dessen Rand sonst das Muster der Linie teilt). Mit Warn- oder
Hinweis-Rand ist der farbige Rand gestrichelt. Wartend (#30) bleibt
gestrichelt (12/8) und blass.

**Zustände liegen als Rand UM die Linie, nie auf ihr:**

| Bedeutung | Dunkel | Hell | Form |
|---|---|---|---|
| Gesperrt / Warnung | `#FF8A3D` | `#D9591A` | Leuchtrand (schlägt den Hinweis); als Wort in der Liste |
| Neue Meldung (frischer Text eines Buddys; bis 0.146 „neuer Hinweis") | `#FFD23F` | `#F2B600` | Leuchtrand; Kartenrand in der Liste |

**Andere Linien** (keine Trails des Netzes, keine Stufenfarbe):

| Bedeutung | Dunkel | Hell | Form |
|---|---|---|---|
| Mein Trail / Von Buddy | `#B6F04A` / `#5AD0F0` | `#4F8A10` / `#0B84B0` | nur noch Symbole und Vorschau „bekannt" im Zerlege-Blatt, keine Trail-Linie |
| Offiziell | `#B58CFF` | `#7B4FD6` | gestrichelt |
| Kandidat | `#FF6BA8` | `#D1336F` | „eine Frage" |
| Meine Fahrt / Position | `#E8ECE6` | `#2A332E` | |
| Geplante Route (#295) | — | Band `#B6F04A`, Rand `#4F8A10`, Pfeile `#3D6E0B` | siehe unten |

**Die geplante Route ist ein Band, „B+"** (#295, Betreiber 2026-10-11,
nach sechs Skizzen): Lime 12 px mit einem Rand in Moos (1,5 px je
Seite), beide ZUSAMMEN durchsichtig — 55 % in der Vorschau (Runde,
„Zum Trailkopf", „Route hierher"), in der Folgeansicht am aktuellen Stand 90 %, über 500 Routenmeter auf
35 % verblassend. An Kreuzungen läuft die früheste noch kommende Spur
mit ihrem Rand durch. In der Vorschau zählt die Reihenfolge ab Start.
Ein gemeinsamer Hin- und Rückweg trägt ein Band und versetzte Richtungspfeile.
Leicht gerundete Übergänge verbinden die Abschnitte. Das Band liegt unter
den Schwierigkeitsfarben des Trail-Netzes. Wanderwege tragen eine gestrichelte
Mittellinie. Gefahrene Route und laufende GPS-Spur treten auf 3 px bei 25 %
zurück. **Warum Lime, obwohl die Marke sonst
keine Bedeutungsfarbe der Karte ist** (Abschnitt 12, Ring): Lime heißt
„mein" (eigener Avatar, eigene Spur), und eine geplante Route ist meine.
Lime mit schwarzer Kontur (Skizze A) sah aus wie ein ausgewählter Trail,
deshalb der Rand in Moos.

**Die Karte ist hell** (Turn 4: „Die Karte (Protomaps light) ist hell, und
in praller Sonne liest sich dunkel schlechter"). Turn 1 zeigte noch eine
dunkle „Nacht-Karte"; Turn 4 hat das ersetzt. Deshalb zeichnet die Karte
in BEIDEN App-Modi den hellen Satz mit weißem Saum (Breite + 4):
`AppColors.mapLines`. Der dunkle Satz färbt Symbole und Streifen auf den
dunklen Flächen der App.

## 3. Schriften — `lib/core/app_theme.dart`, `assets/fonts/`

- **Barlow Condensed** 700/800 — Titel, gern in Großbuchstaben
  („TRAILS", „ROSSKOPF SÜD").
- **Barlow** 400–600 — Text.
- **JetBrains Mono** 500 — ALLE Zahlen: km, Hm, S-Grad, Zähler
  (`AppFonts.numbers`).

Als Assets gebündelt (SIL OFL), nie `google_fonts` — die App muss offline
gleich aussehen. Barlow hat keine Pfeile (↑ ↓ → ←) und kein ✓; das Theme
nimmt dafür JetBrains Mono als Ersatzschrift (`fontFamilyFallback`), sonst
holt Flutter Web eine aus dem Netz und zeigt offline Kästchen (#338).
Ein Zeichen in den ARB-Texten, das keine der beiden hat, macht
`test/font_glyphs_test.dart` rot.

## 4. Logo (Turn 1b, Form seit C3) — `lib/core/widgets/trailbuddy_logo.dart`, `tool/brand_icons.py`

Die **Serpentine C3 — zwei Kehren mit Anliegern, am Ende auslaufende
Striche**, als gefüllte FLÄCHE im 100er-Raster (keine Linie mit
Strichstärke):

```
Kehren      r 13 (oben) und r 16 (unten), über eine gemeinsame Tangente
Breite      11 → 8 entlang der Strecke; die Anlieger nur nach außen breiter
L ≥ 32 px   zwei Endstriche (Breite 6 / 4)       — App-Symbole, Login, Splash, Loader
M 20–28 px  ein Endstrich (Breite 8)             — Statusleiste, Knopf, Kopfzeile
S ≤ 18 px   keiner, längerer Auslauf             — Favicon, kleine Bilder
Hülle (L)   x 14…86, y 17…83 — Mitte des Rasters, fernster Punkt 48,5
```

Die Form steht als Stichproben der Mittellinie in
`tool/brand/logo_c3.json` (je Größe 241 Stück `[x, y, nx, ny,
halbeBreiteLinks, halbeBreiteRechts]` plus Endstriche). **Ein Abschnitt
a…b der Strecke ist eine Fläche** (`LogoGeometry.range` in Dart,
`outline()` im Skript, dieselbe Rechnung): linker Rand, runde Kappe in
der Streckenbreite, rechter Rand zurück, Kappe — dazu die Endstriche im
Abschnitt als Pillen. Daraus kommen Logo (`range(0, total)`), das Einzeichnen
des Loaders und das Zeichnen im Splash. Die optische Größe wählt
`logoSizeFor` nach der Kantenlänge (≥ 30 px L, ≥ 19 px M, sonst S).

- App-Symbol: dunkles Zeichen (`#0E1411`) auf Lime. Adaptiv mit 0,66
  der Kante (fernster Punkt 34,6 dp, im Kreis einer runden Maske mit
  36 dp), Altformat 0,80, Web 0,90, maskable 0,80 (Kreis mit 40 %).
- Zeichen in der App: EINE Farbe, die Marke des Modus (`brandMark`:
  Lime auf Dunkel, Moos auf Hell). Die zweite Farbe der Endstriche aus
  1g/1h ist weg — C3 ist eine Fläche.
- Statusleiste: Größe M, weiß, nur Alphakanal, 0,88 der Kante
  (`ic_notification`, für Push UND die Dauerbenachrichtigung der Fahrt).
- Startschirm ab Android 12: das Zeichen in `@color/brand_mark` (Moos
  hell, Lime dunkel) ohne Lime-Scheibe, 0,60 von 288 dp
  (`ic_splash`) — danach zeichnet der Splash der App dasselbe Zeichen.
- Favicon: Größe S; `favicon.svg` Moos im Hellen, Lime im Dunklen
  (`prefers-color-scheme`), `favicon.png` Moos als Rückfall.
- Wortmarke: „TRAIL" in Textfarbe + „BUDDY" in der Marke, Barlow
  Condensed 800.

**Abweichungen vom Handoff** (`trailbuddy-logo/README.md`):

- **Kein `flutter_launcher_icons`, kein `flutter_native_splash`**, keine
  kopierten PNGs: Alle Symbole erzeugt weiter `tool/brand_icons.py` aus
  der einen Geometrie (Regel dieses Repos). Die Maßstäbe sind aus den
  Bildern des Handoffs abgelesen; maskable ist pixelgleich, die übrigen
  unterscheiden sich nur in den abgerundeten Ecken.
- **Statusleiste als Vektor** (`ic_notification.xml`) statt
  `ic_stat_trailbuddy.png` je Dichte — dieselbe Form auf jedem Gerät.
- **`theme_color` bleibt `#0E1411`**, nicht Lime: Die PWA färbt ihre
  Systemleisten danach, und auf Lime wären helle Statussymbole
  unlesbar (siehe `web/index.html`).
- **Vor Android 12** bleibt das Startfenster der Grund des Modus ohne
  Zeichen; der Splash der App folgt sofort.
- Die Widgets des Handoffs sind nicht wörtlich übernommen:
  `TrailBuddyMark`, `LogoPainter` und die Geometrie ja (API wie dort,
  Farben aus der Palette), Loader und Splash bleiben `TrailLoader` und
  `StartSplash` mit reduzierter Bewegung und Tippen zum Überspringen
  (Abschnitt 9).

**C3 (Betreiber, 2026-10-01)** folgt auf Turn 1h, bevor 1h ausgeliefert
war: 1h (Strich 14, zwei ungleiche Kehren, zwei dünner werdende
Endstriche) behielt die gleichmäßige Strichstärke, und die Striche in
Strichdicke blieben in kleinen Größen Krümel. C3 zeichnet den Weg als
Fläche — Anlieger in den Kehren, schmaler werdende Strecke — und gibt
jeder Größe ihre eigene Form, statt eine Form zu skalieren. Davor
(Turn 1h, 2026-09-30): Die Form aus 1b — zwei gleiche, waagerechte
Kehren mit Punkt in Strichdicke am Linienende — las sich als „2.",
nicht als Trail; nicht genommen wurden dort A (nur das Ende geändert),
C (drei Kehren — in 24 dp zu dicht) und D (um 12° geneigt).

Die Richtungen 1c (zwei Spuren), 1d (Monogramm TB) und 1e (Stollen) sind
verworfen (1d noch einmal bestätigt am 2026-09-30: gutes App-Symbol,
schlechtes Zeichen — in der Statusleiste zu eng, und zwei Zeichen wären
eine halbe Marke); 1e bleibt eine Idee für Hintergründe.

**Alle Symbole kommen aus EINEM Skript**: `python3 tool/brand_icons.py`
(braucht `rsvg-convert`) schreibt Android adaptiv + Altformat, Web,
maskable, beide Favicons, das Statusleisten-Symbol, das Zeichen des
Startschirms und die Dart-Geometrie; `python3 tool/generated_assets.py
--update` danach. In CI: `brand_icons.py --check` (Textdateien sind
Fixpunkt), `--self-test` und die Prüfsummen der PNGs;
`test/brand_icons_test.dart` hält Dart und JSON zusammen.

## 5. Offline-Kacheln (Turn 2) — eine Regel statt neuer Farbe

**Helligkeit = was auf dem Gerät liegt. Schraffur + gestrichelter Rand =
offene Änderung.** Die Schraffur hat immer die Gegenhelligkeit ihres
Grunds, deshalb reicht eine Regel für beide Richtungen. Kein Grün mehr —
Lime bleibt „mein Trail".

| Zustand | Grund | Schraffur | Rand |
|---|---|---|---|
| Nicht offline | abgedunkelt | — | — |
| Offline | hell | — | durchgehend um den ganzen Bestand |
| Kommt dazu | dunkel | hell | gestrichelt |
| Fällt weg | hell | dunkel | gestrichelt |

Variante A (die Leiste bearbeitet den ganzen Bestand) ist gebaut; der
Speichern-Dialog nennt beide Seiten und die betroffenen Bereiche beim
Namen (2c). Schraffur als **gerechnete Linien** je zusammengefasstem
Kachelrechteck über die `MapViewPolyline`-Fassade, Abstand in
Bildschirm-Pixeln (7 px), kein Füllmuster im Stil. Rückfall 2e: halbe
Tönung, nur die Randfarbe unterscheidet (hell = dazu, dunkel = weg) — er
greift, wenn die Schraffur über `kAreaHatchMaxLines` Linien bräuchte; auf
MapLibre selbst tragen die Linien.

Umgesetzt in `area_overlay.dart` (Maske, `offlineCoverage` mit dem Rand
um den Bestand in der Textfarbe des Modus, `tileOutline`) und
`area_draw.dart` (`draftLayers`, `kAreaInkLight`/`kAreaInkDark`). Auch
der Strich beim Zeichnen folgt der Regel.

## 5a. Wege nach Güte und Schwierigkeit (#212) — `lib/features/map/way_layer.dart`

**Nur Strich und Breite, in den Grau-Braun-Tönen der Basiskarte, nie
eine Trail-Farbe** (Betreiber, 2026-10-08). Die Ebene liegt über der
Basiskarte und unter den Trails; ab Werk an, Schalter „Wege" in
„Kartenebenen". Daten aus OSM (`tracktype`, beim Forstweg dazu
`smoothness` ab „bad" und `surface=mud`; `mtb:scale`, sonst
`sac_scale`), vom eigenen Kartenhost, nur Zoom 13 — darunter zeigt keine
Engine die Ebene, darüber wird hochskaliert.

**Eine Regel für beide Wegarten: je durchbrochener und blasser, desto
rauer.**

| Klasse | MapLibre (Android) | Web (ohne Strich) | Breite z15 |
|---|---|---|---|
| Forstweg gut | durchgezogen `#7f6649` | dasselbe | 3,0 |
| Forstweg mittel | Band `#d3c5b3`, Strich `#a58a6a` [3, 1,5] | `#a58a6a` | 2,8 |
| Forstweg schlecht (grade4) | Band `#ddd2c4`, Punkte `#a58a6a` [1, 2] | `#c7b49d` | 2,6 |
| Forstweg sehr schlecht (grade5, holprig, Matsch) | Band `#e4dbcf`, Punkte `#b39c80` [1, 3,5] | `#d3c4b1` | 2,4 |
| Pfad leicht | durchgezogen `#8f7860` | dasselbe | 1,4 |
| Pfad mittelschwer | Band `#d8ccbd`, Strich `#a8907a` [3, 1,5] | `#b6a08a` | 1,1 |
| Pfad schwer (S3 / T3) | Band `#e0d6ca`, Punkte `#a8907a` [1, 2] | `#cdbfae` | 1,0 |
| Pfad sehr schwer (ab S4 / T4) | Band `#e6ded4`, Punkte `#b5a08b` [1, 3,5] | `#d9cdbf` | 0,9 |

Drei Dinge, die die Tabelle erklären:

- **Jede Breite liegt über der Basislinie** (Forstweg 1,4, Pfad 0,8 bei
  z15, `tool/transform_map_style.py`). Schmaler, und die Basislinie
  stünde neben der Ebene.
- **Das Band** unter einem gestrichelten Strich deckt die Striche der
  Basiskarte ab — sonst schienen sie durch die Lücken, und aus „gepunktet"
  würde ein Muster, das es nicht gibt. Erst alle Bänder, dann alle
  Striche.
- **Im Web gibt es keinen Strich** (`vector_tile_renderer` verwirft
  `line-dasharray`), dort tragen Breite und Helligkeit allein; die Web-Farbe
  ist deshalb eine eigene Spalte. „Mittel" sieht dort aus wie ein
  ungetaggter Weg, nur breiter — die Aussage tragen „gut" und „schlecht".

**Forstwege sind eine Doppellinie, Pfade eine Linie** (#263, Betreiber
2026-10-08: Variante „Topo-Karte" aus dreien). Auf dem Strich liegt ein
Mittelstreifen `#f3f1ec`, 55 % der Breite, durchgezogen; übrig bleiben
zwei schmale Spuren in Farbe und Muster der Güte. Deckend statt halb
durchsichtig, weil `vector_tile_renderer` `line-opacity` nicht liest —
und eine breite Linie mit hellem Kern statt zweier versetzter, weil es
dort auch kein `line-offset` gibt: so sieht das Web dieselbe Doppellinie.
Reihenfolge: Bänder, Forstwege, ihre Mittelstreifen, dann die Pfade —
ein Pfad, der einen Forstweg kreuzt, liegt über dem Streifen. Die Legende zeigt die acht Proben unter „Forstweg" und „Pfad",
gezeichnet wie MapLibre (`paintWayStroke`), nur solange die Ebene an ist.

## 5b. Höhenlinien (#271) — `lib/features/map/contour_layer.dart`

**Dezent, kühl, unter allem, was man fährt** (Betreiber, 2026-10-08:
„relativ dezent", Schalter in „Kartenebenen", kein eigener Knopf). Ab
Werk aus.

| | Farbe | Deckkraft | Breite (px, jede Zoomstufe) |
|---|---|---|---|
| Linie | `#5b6b7a` (`AppColors.contourLine`) | 0,35 | 0,8 |
| Hauptlinie | dasselbe | 0,55 | 1,2 |
| Zahl | `#44515c` (`AppColors.contourLabel`), weißer Hof 1,4 | — | 10,5 pt |

- **Graublau, weil Braun und Blau vergeben sind**: Braun heißt „Weg"
  (5a), Blau heißt S1. Die Farbe ist PilzBuddys.
- **Schmaler als jeder Pfad** (0,9 bei z15): Eine Höhenlinie darf nie wie
  ein Weg aussehen. Dezent wird es über Deckkraft und Breite, nicht über
  eine blassere Farbe — die verschwände auf Waldgrün.
- **Reihenfolge**: über den Flächen der Karte (auch der Bereiche), unter
  Wegen, Namen und Trails — in beiden Engines.
- **Hauptlinien mindestens alle 100 m und höchstens jede zweite** (10 →
  100, 50 → 100, 100 → 200). Mit „jede Linie ab 100 m" waren in den Alpen
  alle Linien kräftig und beschriftet. Die Zahlen setzt MapLibre entlang
  der Linie, flutter_map gedreht in die Linie (selten, ~420 px Abstand).
- Die Legende zeigt zwei Proben unter „Höhenlinien" mit dem Abstand, der
  gerade gilt — nur, solange welche liegen.

## 6. Karte mit zwei Leisten (Turn 3, Spezifikation 3e)

- **Rechts unten — immer:** Aufnahme 60 px (Lime; läuft die Fahrt: Orange
  mit Stop-Quadrat), darüber 44 px: Position, Runde planen (seit 0.72.0,
  #158 Schritt 5 — ein eigener Knopf, nicht die Glühbirne),
  Offline-Karten, Kartenebenen (seit 0.75.0 zwei Knöpfe, #190: die
  Ebenen öffnen ihr Blatt direkt, Offline-Karten die linke Leiste),
  zuoberst die Lupe (seit 0.191.0, #576): Sie öffnet ein Suchfeld als
  Karte oben über der Karte, 12 px Rand, höchstens 560 px breit, darunter
  die Treffer in vier Abschnitten (Trails mit Schild, Startpunkte mit
  Pin, Orte mit ihrer Nadel, seit 0.192.0 „Ortschaften & Gipfel" mit
  gedämpftem Symbol der Art und Art · Höhe darunter; Entfernung rechts
  in Mono). Seit 0.192.2 (#596) steht unter den Treffern die Zeile
  „Weitere Orte online suchen" (Symbol und Text in `accentText`), solange
  das Feld noch nicht online sucht; nach einem Ortsnamen steht am Ziel
  6 s lang dieselbe Nadel in der Marke wie beim langen Druck (36 px,
  Spitze auf dem Ort), ein Tipp auf die Karte nimmt sie früher. Offen trägt die
  Lupe den Rand in der Marke; das Feld liegt über Bannern und Glühbirne.
- **Rechts oben — immer:** die Glühbirne, 44 px (seit 0.75.0, #180;
  Betreiber: abgesetzt vom Menü). Die Banner oben halten rechts immer
  52 px frei (`kBannerRightInset`), auch ohne Banner — so liegt nichts
  unter ihr und nichts springt.
  Ein offenes Menü markiert seinen Knopf mit Rand in der Marke. Nur wo
  die Spalte nicht mehr hinpasst (kleines Telefon quer, 360 px hoch),
  skaliert sie als Ganzes herunter; hochkant gelten die 44 px.
  Während einer Fahrt steht direkt über der Aufnahme ein weiterer
  44-px-Knopf für die Marken (#105, E12): Fahne „Trail beginnt", dann
  Zielflagge „Trail endet" mit Rand in der Marke, solange ein markierter
  Trail läuft. Bewusst kein Pin und keine Trail-Farbe — nicht zu
  verwechseln mit den Start-/Ende-Marken der Trails (#96).
- **Links mittig — nur mit Menü:** 52 px breit, Knöpfe 44 px
  (Handschuh, Mindest-Trefferfläche), Gruppen durch 8 px Luft statt
  Trennlinien. Aktives Werkzeug = helle Fläche. Hauptaktion (Speichern) =
  Lime, der +/−-Zähler in Mono direkt darunter.
- **Links mittig — ohne Menü: die Legende** (seit 0.77.0, #182;
  Feldwunsch „ausklappbar, aber kaum sichtbar"). Zu eine Lasche am Rand,
  16 × 56 px sichtbar (Fläche, feiner Rand, die vier Pistenfarben als
  kleine Balken), Trefferfläche 44 × 64. Auf: 124 px breit, auf dem
  Landton der Karte (`mapBackground`, auch dunkel — der weiße Saum der
  Proben stünde sonst auf Schwarz), Kopfzeile „Legende" mit Pfeil nach
  links zum Zuklappen, darunter die Proben in vier Gruppen mit 8 px
  Luft: Schwierigkeit, Zustand, Rand, offiziell — dieselben Farben und
  Muster wie die Karte (`map_legend.dart`). Seit 0.83.5 (#231) mit
  Überschriften in Versalien (Barlow, `muted`): „Schwierigkeit",
  „Zustand", „Am Trail" (Rand und offiziell darunter). Jede Probe nennt,
  was sie bedeutet, nicht wie sie aussieht: „ausgefahren", „abgerockt",
  „kaum fahrbar", „Warnung", „neue Meldung", „offizieller Trail" (bis
  0.146 „Meldung" und „neuer Hinweis"; seit #433 ist „Meldung" der ganze
  Eintrag). 124 px, weil die Blase der
  Tour daneben passen muss (200 px auf einem 360-px-Telefon). Mit
  offener Leiste ist sie weg; auf oder zu merkt sich das Gerät. Die offene
  Fläche ist leicht durchscheinend (`mapBackground` mit 92 % Deckkraft);
  ein Tipp im Feld klappt sie zu, ein vertikaler Zug scrollt die Proben.
- **Oben:** ein Satz, was der nächste Strich tut; verschwindet, sobald kein
  Werkzeug scharf ist.
- **Unten links:** Maßstab + Quelle, rückt neben die linke Leiste.
- **Schließen:** X, Knopf „Offline-Karten", Zurück — mit Rückfrage bei
  offenem Entwurf.
- Der Filter (Orte, offizielle Trails, welche Trails) steht seit 0.75.0
  NICHT mehr in der Leiste (#190, Betreiber: „genested ist UX-Gift"),
  sondern hinter dem eigenen Knopf „Kartenebenen" als Blatt; bis 0.74.x
  war er der erste Knopf der Leiste (3c). Dasselbe Muster später für die Fahrt (3d: Folgen, Hinweis
  hier; Foto ist #37).
- **Reiterleiste:** Grund-Farbe, aktiver Reiter als Lime-Pill. Nur auf der
  Karte liegt sie über dem Kartenbild (`ground` mit 86 % Deckkraft); in den
  anderen Reitern bleibt sie deckend. Bei geöffnetem Blatt oder Planer endet
  der Kartenreiter oberhalb der Leiste, damit keine Bedienelemente unter ihr
  liegen. Die runden Kartenknöpfe zeigen die
  Karte mit 88 % Flächendeckung hindurch. Die Aufnahmeaktion bleibt deckend
  Lime bzw. Warnfarbe.

**Trail-Hotspots (#620).** Unter Zoom 12 bündelt die Übersicht die
gefilterten Trails in Ringen mit der Anzahl in der Mitte. Die Größe
wächst logarithmisch mit der Anzahl (#645): 44 dp für einen Trail (die
Tippfläche), 64 dp ab 50 (die Breite einer Rasterzelle, Nachbarn
überdecken sich nicht).
Die Anzahl steht in Mono auf Lime, der Außenrand in Moos mit weißem Saum.
Die Segmente folgen der Kartenpalette: S0, S1, S2, S3–S5 gemeinsam in
Schwarz und „ohne Einschätzung“.
Ein Tipp zoomt hinein. Ab Zoom 12 stehen wieder die
einzelnen Linien auf der Karte, ab Zoom 14 wie gewohnt die Schilder.

## 7. Schwierigkeit und Charakter (Turn 4)

**S-Grad als Form** — im Entwurf farblos, schwarzes Schild mit weißer
Form und „S3"; seit 0.42.0 in der Stufenfarbe (siehe Abschnitt 2):

| S0 | S1 | S2 | S3 | S4 | S5 |
|---|---|---|---|---|---|
| ○ fester, ebener Weg | ● kleine Wurzeln, Steine | ■ Stufen, lose, enge Kurven | ◆ Blockfelder, Spitzkehren | ◆◆ steil, verblockt, Umsetzen | ◆◆▮ extrem, Sprünge Pflicht |

(Die Beschreibungen in der App bleiben die eigenen aus
`singletrail_scale.dart`.) Auf der Karte am Trailanfang (Entwurf: erst ab
Zoom 13), in Liste und Blatt neben dem Namen.

**Gebaut in 0.42.0 für Liste, Blatt und Erklärblatt** (`grade_shield.dart`:
`GradeShield`, Formen gezeichnet, nicht als Zeichen aus der Schrift —
◆ und ▮ fehlen in Barlow wie der Pfeil). Das Schild trägt die
Stufenfarbe des Modus (`palette.grade`), Form und Zahl in
`GradePalette.ink`. Gezeigt wird der Median (`Trail.grade`), wie in
der Kachel; ohne Einschätzung kein Schild. In der Liste steht es rechts
oben über den Charakter-Symbolen, und „S2" fällt aus der Zahlenzeile —
zweimal dieselbe Angabe. Der Bildschirmleser hört „Schwierigkeit S3:
verblockt, hohe Stufen, enge Kehren".

**Auf der Karte seit 0.43.0** (`trail_badges.dart`, Schritt 6b): ab der
gerechneten Zoomstufe 14 (`kTrailBadgeMinZoom`; bis 0.74.1 13, eine
Stufe zu früh — #184, Feldbericht; jetzt zusammen mit den Namen an der
Linie) ein Schild je Trail am
Anfang in Trail-Richtung (`trailStart`: bei einer gegen die Richtung
aufgenommenen besten Linie deren Ende), mit Grad und den angezeigten
Merkmalen wie im Entwurf 4c, in der Farbe der Linie (`AppColors.mapGrades`,
die Karte ist immer hell). Abweichung vom Entwurf: Das Schild steht auf
der Seite, von der die Linie WEGführt (`trailHeadsNorth`, gemessen an
einem Punkt ~30 m weiter) — über dem Anfang lag es sonst auf der Linie.
Kein Schild ohne Grad und ohne Merkmale, keins für wartende Trails. Ein
Tipp wählt den Trail aus (`hitValue`); die Trefferprüfung fragt Linien vor
Markern, am Anfang treffen beide denselben Trail.

**Auswählen statt öffnen seit 0.74.0** (#178, `trail_quick_card.dart`):
Ein Tipp legt einen Leuchtrand in der Marke unter die Linie — seit
0.77.2 (#195) deckendes Lime, 16 px, mit 2 px dunkler Kontur
(`onBrand`, 70 %) je Seite: Jeder Trail trägt schon einen weißen Saum,
und das halbdurchsichtige Lime davor (55 %, 12 px) war darin kaum zu
sehen — und zeigt unten links, neben der Knopfspalte, die
Schnellkarte — Schild, Name, Länge, Sterne, das Navi-Symbol (#176), ein
Pfeil und ein X. Ein Tipp auf sie oder ein zweiter auf den Trail öffnet
das Blatt; ein Tipp ins Leere, das X oder Zurück heben auf. Ein langer
Druck auf die Karte setzt eine Nadel in der Marke und öffnet das Menü
„Route ab hier / Route bis hier / Mit der Navi-App hierher" (#177). Seit
#356 „Start hier / Route bis hier / Zwischenpunkt hier / Mit der
Navi-App hierher", seit 0.172.0 (#516) „Ziel hier" statt „Route bis
hier", seit 0.182.0 (#543) als fünfter Eintrag „Als Startpunkt
merken" (Abschnitt 17).

**Die Leiste des Planers seit 0.74.0** (`loop_tool_rail.dart`): derselbe
Look wie die Leiste „Ebenen" (52 dp, Knöpfe 44 dp, aktives Werkzeug in
Gegenhelligkeit, „Rechnen" Lime, die Zahl der gewählten Trails in Mono
darunter), am selben Platz und nie mit ihr zugleich. Der Runden-Knopf
rechts trägt dann den Rand in der Marke. Gewählte Trails leuchten in der
Marke — seit 0.83.3 (#233) deckend, 12 px, mit dunkler Kontur (2 px,
Pflicht 3,5 px deckend) unter der Linie wie der Leuchtrand (#195); 55 %
ohne Kontur ging im weißen Saum unter. Der getippte Start ist eine Fahne
in der Marke mit dunkler Kontur und Schein (`LoopStartFlag`).
**Seit 0.172.0 (#516, Konzept-Routing 12.6/12.7)** trägt die Leiste nur
Punkt, Gebiet und Liste, je mit einem Wort in `labelSmall` unter dem
Symbol (Gebiet scharf: darunter zwei 44-dp-Knöpfe dazu/weg, A13). Oben steht
der Kopf als Karte bei den Bannern — zwei Zeilen „Start" / „Ziel" mit
der Fahne in kleiner Größe (20 px) davor, darunter das Budget in Mono
mit „Anpassen", rechts das X; über einem Ergebnis nur eine Zeile
„Start → Ziel" mit X. Unten links neben der Knopfspalte die
Auswahlzeile: Zahl in Mono, „Leeren", darunter EIN Knopf in Lime über
die ganze Breite („Runde rechnen" / „Route rechnen"). Die Fahnen stehen
immer, auch am Standort.
Die im Höhenprofil gewählte Stelle (#332, seit 0.122.0) ist eine
Scheibe in der Marke (30 px) mit dunklem Rand und Mountainbike
(`RouteCursorSymbol`, seit 0.137.2 gezeichnet: `MtbGlyphPainter` —
dicke Reifen, abfallendes Oberrohr, Federgabel, breiter Lenker; Material
kennt nur Stadt- und E-Rad) — keine Nadel (die gehört den Orten), keine Fahne
(die dem Start); die Kamera bleibt stehen, nur das Symbol wandert. Im
Profil selbst ein senkrechter Strich mit Punkt, Strecke und Höhe in der
freien oberen Ecke.

**Anfang und Richtung seit 0.66.0** (#96, `trail_end_marks.dart`,
Schritt 6c): je Trail eine Scheibe (14 px) in der Trail-Farbe mit weißem
Pfeil, gedreht auf die Peilung der ersten ~30 m (`trailStartBearing`),
mit weißem Saum wie die Linie. Das Quadrat am Ende (die Zielmarke) ist
seit 0.74.2 weg (#179, Feldbericht: „überflüssig und eher störend") —
wo der Trail endet, zeigt die Linie selbst. Dieselbe Zoomstufe wie die
Schilder (unter 14
lägen sie übereinander, und MapLibre setzt jeden Widget-Marker in jedem
Bild neu), keine für wartende Trails, auch für Trails ohne Schild. Nicht
antippbar: Ein Tipp dort trifft die Linie. Kein Pin und keine Fahne — die
Fahne gehört dem Marken-Knopf (Abschnitt 6), die Nadel den Orten. Der
Anfang kommt aus `Trail.start` in Trail-Richtung; das
Schild liegt über der Startmarke und bleibt das Antippbare.

**Charakter** — Mehrfachwahl je Beitrag, wie der Grad von Buddys
vergeben; angezeigt die höchstens 2 häufigsten, als Symbol:
Flowig (Wellen, Anlieger, Rhythmus), Jump-Line (Kicker, Drops, Tables),
Verblockt (Steine, Wurzeln, Stufen), Steil (anhaltendes Gefälle), Uphill
(Auffahrt, auch bergauf fahrbar). **Gebaut seit 0.34.0 (#72)** und um
Naturtrail und Verbindung aus der früheren „Art" erweitert (Betreiber,
2026-09-29: der Charakter ERSETZT die Art, sieben Merkmale): Auswahl als
Chips im Beitrag, im Blatt „Flowig · 3", in der Liste als Symbole
(`trail_traits.dart`, Symbole farblos), seit 0.35.0 auch je Kandidat im
Zerlege-Blatt.

**Pisten-Brille** — im Entwurf ein Schalter unter Ebenen, „Farbe nach
Schwierigkeit", mit der Breite als Beziehung (meiner 5, nur Buddy 3,5).
**Entfällt seit 0.42.0:** Die Pistenfarben sind der Normalzustand, und
die Beziehung zeigt die Karte gar nicht mehr (Betreiber, 2026-09-29) —
alle Trails gleich breit.

Liste (4e): Filter-Chips „Alle", „bis S2", „Flowig", „Jumps" (Suche, „Alle/Meine/Von Buddys", „bis S2" und die Sortierung gibt es seit 0.32.0, #66; seit 0.84.0 ist „bis S2" ein einstellbarer S-Grad-Bereich und „Auf der Karte" filtert die Liste nach dem Kartenausschnitt, #222 — `trail_list.dart`; der Filter gilt seit 0.33.0 auch auf der Karte, `TrailFilterChips` im Blatt „Ebenen"; „Flowig"/„Jumps" seit 0.34.0, #72 — sie filtern über die angezeigten zwei Merkmale, nicht über jede einzelne Nennung); Zeile als
Karte mit Farbstreifen links, Zahlen in Mono, Schild und Symbole rechts.
Blatt (4f): Name, „Du und 2 Buddys", Charakter-Chips mit Anzahl, drei
Kacheln Länge / Höhe / S-Grad oder Spanne, „Deine Einschätzung".
**Seit 0.49.0 (#101, Rework E8)** darunter eine zweite Reihe BEWERTUNG
(Sterne in der Marke, Median und Anzahl; verblasst, solange der eigene
Trail nicht bewertet ist) und ZUSTAND (Wort und Alter; eine jüngere
unbestätigte Angabe verblasst mit „zu bestätigen"), je mit Tipp auf die
Einzelstimmen. Eine unbestätigte Meldung steht als verblasster Chip
neben der bestätigten; unten „Melden" (Lime, seit 0.147.0 EIN Knopf in
ganzer Breite, #433 — vorher „Hinweis schreiben" und „Melden"
nebeneinander), „Karte" darunter. Ein Tipp auf ZUSTAND öffnet seit
0.147.0 immer das Blatt mit der eigenen Angabe 1–5 obendrauf. **Liste seit 0.50.0:** die Sterne unter
den Zahlen (13 px, blass bei „Bewertung offen"), Sortierung „Bewertung";
hinter Meldung und Hinweis der Zustand 1–2 als Wort („ABGEROCKT",
„KAUM FAHRBAR") in der Textfarbe — ohne eigene Farbe, die gehört der
Schwierigkeit (E9) —, eine unbestätigte Meldung gedämpft mit „?"
(„GESPERRT?"). Die Linienart auf der Karte: Abschnitt 2 (seit 0.51.0).

## 8. Screens (Turn 1g–1l)

- **Login (1g):** Logo, Wortmarke, „Trails teilen — nur mit deinen
  Buddys.", linksbündig.
- **Trail-Blatt (1i):** Titel in Großbuchstaben, drei Kennzahl-Kacheln,
  Höhenprofil in Trail-Richtung, Hinweis eines Buddys als gelb umrandete
  Karte, unten „Hinweis schreiben" (Lime) + „Karte" (seit 0.147.0
  „Melden" in ganzer Breite, eine Liste „MELDUNGEN", #433). **Gebaut seit
  0.39.0** (`trail_sheet.dart`: `_MetricTiles`, `_Panel`;
  `trail_notes.dart`). Unter dem Titel die Beziehung („Du und 2 Buddys
  (Jan, Mira).", 4f). Kacheln LÄNGE / HÖHE (↓ Hm) / S-GRAD (Median in der
  Marke, darunter Spanne und Anzahl „S1–S3 · 4×"); der ganze Satz
  („↓ 420 Hm · ↑ 35 Hm", „S2 · S1–S3 · 4 Einschätzungen") steht als
  Beschriftung für Bildschirmleser an der Kachel, die S-Grad-Kachel
  öffnet wie der frühere Chip die Einschätzungen. Das Ø-Gefälle steht
  im Profil-Untertitel. Charakter und Meldung bleiben Chips über den
  Kacheln. „Mein Beitrag" steht als Textknopf unter „Deine
  Einschätzung" (4f bearbeitet den Beitrag direkt im Blatt; der Dialog
  kann mehr — Name, Status, Sichtbarkeit). Das S-Grad-Schild neben dem
  Titel (4f) steht seit 0.42.0 (Schritt 6a). Rechts im Kopf seit 0.83.0
  das Navi-Symbol („Anfahrt", #224) und ein X (#215); unten stehen nur
  noch „Zum Trailkopf" und „Karte" nebeneinander. Das Blatt ist auf dem
  ganzen Inhalt ziehbar (geht mit drei Vierteln der Höhe auf, nach unten
  gezogen schließt es).
- **Trail-Liste (1j):** Karten mit 14 px Radius, Farbstreifen links =
  Beziehung (seit 0.42.0: Schwierigkeit), rechts ein Wort in der Farbe (NEUER HINWEIS, MEIN, GESPERRT,
  AUSGANGSKORB …), Zahlen in Mono. **Gebaut seit 0.38.0**
  (`trails_screen.dart`, Regel `trailRowTags` in `trail_list.dart`), mit
  drei Abweichungen: Das Wort steht unter den Zahlen, nicht rechts —
  rechts stehen seit 4e Schild und Charakter-Symbole, beides zusammen
  liefe auf 360 dp über. Seit 0.74.0 steht LINKS davon das Navi-Symbol
  (#176); das Schild bleibt am rechten Rand. Ein Zustand (wartet, gemeldet, neuer Hinweis)
  schlägt die Beziehung; nur ohne Zustand steht „MEIN · 2 BUDDYS" bzw.
  die Namen (höchstens zwei, Alias vor Name). Die Karten sind flach
  (`elevation: 0`) mit Rand in der Linienfarbe; der gelbe Rahmen trägt
  den neuen Hinweis, eine Tönung der Zeile gibt es nicht mehr. Die
  Abschnitte „Meine Trails" / „Von Buddys" bleiben (der Entwurf hat
  keine) — im Stil der Abschnitte aus 1k. Kopf: „TRAILS" groß, rechts
  „Anzahl · Gesamtlänge" in Mono.
- **Buddys (1k):** Nach dem Annehmen eine Karte „Mit Jan verbunden" mit
  drei Zahlen (gemeinsam / neu von / neu für) statt einer Leiste;
  Avatare als abgerundetes Quadrat (12 px).
  Gebaut in 0.40.0 (`friends_screen.dart`) mit vier Abweichungen: Die
  Karte bleibt, bis man sie schließt (eine Leiste war nach acht Sekunden
  weg). „vor 2 Stunden" an der Anfrage fehlt — die App kennt den
  Zeitpunkt einer Anfrage nicht. Statt des Chevrons stehen rechts Alias
  und Entfernen: Eine Seite je Buddy gibt es nicht, ein Pfeil ins Leere
  wäre eine falsche Zusage. Das Einladen, im Entwurf nicht zu sehen,
  steht oben rechts (ohne Buddys zusätzlich als Knopf in der Liste).
  „n gemeinsam" zählt dieselben Trails wie „gemeinsam" in der Karte
  (`sharedTrailCounts`). Die Avatarflächen (`AppColors.avatarFills`:
  Blau, Gelb, Pink, Lila, fest je Nutzer-id) tragen dunkle Schrift in
  beiden Modi; Lime bleibt dem eigenen Avatar, denn Lime heißt „mein".
  Seit #615 steht bei bestätigten Buddys der gewählte MTB-Avatar in derselben
  Form, auch im Chatkopf. Der Live-Marker einer Gruppenfahrt setzt das
  Porträt in die vorhandene weiße Umrandung. Die grobe Homie-Zelle behält
  den Umriss und die Initialen. Bei älteren Profilen oder fehlender gültiger
  Auswahl erscheinen Initialen. Bis 32 dp zeichnet das Porträt kräftigere
  Konturen und weniger kleine Details. Die klare Brille hat zwei
  durchsichtige Gläser mit kurzem Steg, die Sportbrille eine getönte
  Scheibe mit Bügeln, die Goggles ein breites Band und ein klares, leicht
  getöntes oder verspiegeltes Glas. „Avatar bearbeiten“ im Profil zeigt
  eine feste Vorschau, MTB-Vorlagen und Würfeln. Einzeloptionen und
  Zurücksetzen erscheinen, sobald ein Porträt im Entwurf steht. Die zwölf
  Frisuren und neun Bartoptionen zeigen eine kleine Vorschau ohne Helm
  und Brille. Die Farbe
  der Kopfbedeckung wird angezeigt, solange eine Kopfbedeckung gewählt ist.
- **Profil (1l):** Kopf mit Avatar und drei Zahlen, darunter Zeilen mit
  Wert rechts (Benachrichtigungen, Erscheinungsbild …).
  Gebaut in 0.41.0 (`profile_screen.dart`): Die Zeilen sind Karten mit
  Symbol auf eigener Fläche, der Wert steht UNTER dem Titel wie im
  Entwurf. Benachrichtigungen, Erscheinungsbild und Konto sind eigene
  Unterseiten (`/profile/notifications`, `appearance`, `account`); dazu
  kommt eine siebte Zeile „Über TrailBuddy" (`/profile/about`), die der
  Entwurf nicht hat — Datenschutzerklärung, Impressum und Lizenzen
  müssen aus der App erreichbar bleiben. Abmelden steht oben rechts,
  „Konto löschen" am Ende der Seite „Konto". Die drei Zahlen zählen
  eigene Trails (belegt oder wartend), angenommene Buddys und Fahrten
  auf dem Gerät; was nicht geladen ist, fällt weg statt als 0
  dazustehen, im Web gibt es keine Fahrten.

- **Summe im Ergebnis des Planers** (#517, Skalen seit 0.174.0, #516;
  `loop_planner_sheet.dart`: `_SummaryTile`, `LoopBudgetScale`): vier
  Kacheln Strecke / Bergauf / Trails / Zeit, Beschriftung `labelSmall`,
  Zahl in Mono. Eine Runde trägt unter „Strecke" (seit 0.195.0, das
  Distanz-Limit), „Bergauf" und „Zeit" eine
  **Skala, keinen Ring** (Konzept-Routing 12.5a): 4 px hoch, Spur in
  `line`, Füllung in `brandMark`, ein 2 px breiter Strich in `text` am
  Limit bzw. an der gewählten Zeit; bei der Zeit das Fenster ± 30 min
  als Feld in `brandMark` mit 30 % Deckung. Über dem Erlaubten (Limit,
  Fensterende — getunt oder mit Pflicht-Trails) ist die Füllung
  `warningText`, und der Strich steht mitten in ihr: Form UND Farbe.
  Das Limit steht seit 0.195.0 als Zahl am rechten Ende der Skala
  (Mono 10, „800", „60"), die Zeit knapp als „3:10 h" mit „ca." klein
  rechts in der Beschriftungszeile — bis dahin „von 800" und
  „ca. 3 h 10 min" in derselben Zeile, auf dem Pixel XL abgeschnitten
  bzw. kleiner skaliert als die übrigen Kacheln (15l9). Zahl und Einheit
  tragen in Sätzen ein geschütztes Leerzeichen (`keepUnits`). Eine Route
  zu einem Ziel hat keine Skala.
  **Seit 0.179.0 (#549, Konzept-Routing 12.10 A, Entwurf
  `docs/design/planer-zeitskala/`) ist die Zeit-Skala einer Runde die
  Leiste „andere Runden"** (`loop_state_strip.dart`) über die ganze
  Breite unter den Kacheln; die Kachel „Zeit" trägt nur die Zahl. Eine
  Karte wie die Kacheln (`surfaceContainerHighest`, Radius 12), Kopf
  „ANDERE RUNDEN" in Barlow Condensed `muted` (bis 0.195.0 mit
  „· HÖHE = TRAIL-ANTEIL" — auf dem Pixel XL neben Ziel und
  „Vergleichen" bei „HÖHE =…" abgeschnitten; den Anteil nennt die Zeile
  unter der Leiste), rechts „Ziel 3 h ± 30". Die Fläche (46 dp) reicht von Zeit − 2 × bis
  Zeit + 2 × Fenster (bis zum Vorschlag, wenn er darunter liegt): Fenster
  als Feld in `brandMark` 14 %, die Zeit als 2-dp-Strich in `text` 50 %,
  Grundlinie `line`, darunter halbe oder ganze Stunden in Mono. Je Stand
  ein 2-dp-Stiel (`muted` 60 %, der gezeigte `accentText`), Höhe = Anteil
  zwischen dem kleinsten und größten der Leiste; der Kopf ist
  `GradeShape` (11 dp) des höchsten Grads in der Stufenfarbe, der
  gezeigte im 1,5-dp-Rahmen in `accentText`, über dem Vorschlag
  „VORSCHLAG" (Condensed 10, `accentText`). Darunter „ca. 3 h 05 · 38 %
  Trail · bis [Schild]" und einzeilig in `muted` „Kürzer: ohne …" /
  „Länger: zusätzlich …" / „Vorschlag des Planers · zuletzt dazu: …".
  Über der Summe steht bei einem anderen Stand „Andere Runde: n Trails"
  statt „Vorschlag: …". Abweichungen von der Skizze: Farben aus
  `AppPalette` (die Skizze ist fest dunkel), die vier Kacheln bleiben
  die der App (Trail-Meter statt Zahl der Trails), die Fläche 46 statt
  84 dp, und das Höhenprofil steht mit Leiste UNTER den Knöpfen — sonst
  lag „Fahrt starten" auf dem Pixel XL eingeklappt 124 px unter dem
  Rand (12.10: „rückt das Profil unter die Knöpfe, nicht die Leiste").
  **Seit 0.180.0 B, „Runden im Vergleich"** (`loop_compare_view.dart`):
  geöffnet über „Vergleichen" (`open_in_full` 14 dp + Text in
  `accentText`) rechts im Kopf der Leiste — ein Tipp auf die Leiste
  rastet ja schon ein. Ein Blatt über dem Ergebnis (92 % hoch): Kopf
  „RUNDEN IM VERGLEICH" (Condensed, `accentText`), darunter „Etwa 3 h ·
  Limit 800 hm", rechts Schließen. Die Grafik (180 dp statt 220 der
  Skizze — auf 360 dp Breite stand die Karte sonst unter dem Rand) in
  einer Karte wie die Leiste: y = echter Trail-Anteil in 5- oder
  10-%-Schritten mit Gitter in `line`, Fenster und Zeit wie in der
  Leiste, die Kette als 1,5-dp-Linie in `muted`. Je Punkt ein Ring
  (30 dp, Spur `line`, gefüllt in `brandMark` bis zum Anteil am Limit,
  darüber `warningText`) mit `GradeShape` (10 dp) in der Stufenfarbe;
  Gipfel und gezeigter Punkt voll, die übrigen 50 %, der gezeigte mit
  2-dp-Rahmen in `text`, „VORSCHLAG" darüber. „Auch über dem Limit" ist
  ein `FilterChip`; seine Punkte haben einen gestrichelten Ring und einen
  gestrichelten Kern in `warningText`, ihre Kette ist gestrichelt.
  Darunter die Karte des gezeigten Punkts („+ Trail" mit Schild, rechts
  „lohnt sich: Anteil steigt" / „Anteil fällt – Verbindung lang" /
  „… hm über dem Limit" in `warningText`; Zeit, Trail, Bergauf mit
  `LoopBudgetScale`, Bis mit Schild) und unten „Diese Runde nehmen" bzw.
  „Limit auf … hm anheben", darunter „Zurück zum Vorschlag". Abweichung:
  Beim Vorschlag heißt der Knopf auch „Diese Runde nehmen", nicht „Fahrt
  starten" — gestartet wird im Ergebnis mit seinen Chips (#517).
- **Kurzanleitung** (#131, seit 0.59.0, `help_screen.dart`): kein
  Entwurf im Turn; gebaut im Stil der Profil-Unterseiten. Oben die
  Kachel des Sicherheitshinweises (Warnton 10 % auf der Fläche, Rand
  `line`, Symbol `warning_amber_outlined` in `warningText` — kein Emoji),
  darunter sechs Abschnitte mit dem ECHTEN Symbol links in einem
  40-dp-Rahmen (Material-Symbole in `accentText`, für die Karte das
  `GradeShield`), Titel `titleMedium`, Text `bodyMedium`. Der
  Sicherheitshinweis beim ersten Start ist ein `AlertDialog` „Kurz vorweg"
  mit einem gefüllten „Verstanden". Der leere Kartenzustand trägt rechts
  ein `help_outline` und ist als Ganzes tippbar; die übrigen Leerzustände
  bekommen einen Textknopf „Kurzanleitung".

## 9. Bewegung (Turn 1p–1t)

Jede Animation ist aus, wenn das System es will
(`MediaQuery.disableAnimations`).

| | Was | Dauer (Entwurf) |
|---|---|---|
| 1p Splash („Splash B", C3) | das Zeichen zeichnet sich in 1,3 s linear ein, Spitze in Streckenbreite; ab 1,26 s baut sich die Wortmarke daneben von links nach rechts auf, weiche Kante 14 % der Breite, 0,52 s `easeOutQuad` | einmal, 1,78 s |
| 1q Loader (C3) | das Logo als Spur (`line`), darauf zeichnet sich das ganze Zeichen in der Marke ein (`easeInOut`, über die Lücken in die Endstriche), steht und blendet zurück in die Spur — nie ein halbes Zeichen beim Ausblenden (seit 0.65.1; vorher ein Läufer von 40 Einheiten, der nie das ganze Zeichen zeigte, Betreiber 2026-10-01: „recht langsam und nicht vollständig") | 0,85 s Zeichnen + 0,2 s Stehen + 0,35 s Ausblenden, Schleife |
| 1r Fahrt läuft | Ring um den Positionspunkt skaliert 1 → 3,2 und blendet von 0,7 aus; die Spur wächst | 1,6 s, Schleife |
| 1s Buddy verbunden | zwei Spuren laufen zu einer zusammen, dann der Punkt | 3 s |
| 1t Neuer Hinweis | der gelbe Leuchtrand atmet (2 → 6/14 px Schein) | 1,8 s, nur solange ungesehen |
| 1u Tour-Ring | Lime-Ring um das Gemeinte pulsiert 3 → 7 px (Abschnitt 12) | 1,8 s, Schleife, solange die Tour läuft |
| 1v Tour-Hand | herankommen, drücken, abheben (Wischen: rechts nach links) | 1,8 s, Schleife |
| 1w Startseiten-Bild | ein Punkt fährt die Serpentine ab: Moment am Start, weich die Linie entlang, Moment am Ziel (`introDriftAt`) | 4 s, Schleife; ohne Takt der Punkt am Ziel |
| 1x Folgeansicht dreht | die Karte dreht über den kürzeren Weg auf den neuen GPS-Kurs, linear; Änderungen unter 4° drehen nicht, ein Finger auf der Karte hält sie an; die Position springt je Fix (#676, `kNavGlide`) | 0,8 s je Fix; ohne Takt sofort |

Gebaut in 0.45.0 (`lib/core/widgets/motion.dart`, `start_splash.dart`;
die Keyframes stehen je als pure Funktion daneben — `splashAt`,
`loaderAt` (seit 0.65.1, vorher `loaderRunAt` und `loaderSegments`), `ridePulseAt`, `connectMergeAt`, `glowAt` — und sind
ohne Pixel geprüft, `test/core/motion_test.dart`). Bei reduzierter
Bewegung steht überall das Endbild, kein Takt läuft. Fünf Abweichungen:

- **1p liegt ÜBER der App, nicht vor ihr**: Anmeldung, Karte und Trails
  laden darunter schon, der Splash kostet also keine eigene Wartezeit
  (1,78 s, dann steht das ganze Bild 0,6 s und blendet über 1 s aus —
  seit 0.83.1, #235; einmal je Start). Seine Uhr geht je Bild höchstens
  50 ms weiter: Hält die Startarbeit ein Bild auf, wartet die Zeichnung,
  statt zu springen (#217); die App darunter zeichnet erst, wenn er
  ausblendet. Ein Tipp überspringt ihn (0,25 s); bei reduzierter Bewegung gibt es ihn gar nicht — ein stehendes
  Logo vor der App wäre nur eine Pause. Grund ist der des Modus, nicht
  immer das Dunkel des Entwurfs. Der Test-Harness schaltet ihn ab
  (`startSplashEnabledProvider`).
- **1q ersetzt nur die ganzseitigen Kreisel.** In Knöpfen und Zeilen
  bleibt der kleine Kreisel: Eine Serpentine in 16 px liest niemand.
- **1r**: Der Ring hat die Farbe des Positionspunkts; die Markerfläche
  wächst während der Fahrt auf das 3,2-Fache, sonst würde er
  beschnitten. „Die Spur wächst" tat sie schon — mit jedem Punkt.
- **1s läuft einmal**, 3 s, wenn die Karte „Mit … verbunden" erscheint:
  erst auseinander, dann eine Spur, dann der Punkt. Die Vorschau im
  Entwurf läuft hin und her, das wäre auf einer Karte, die man liest,
  Unruhe. Zusammen trägt die Spur die Marke (Lime heißt „mein").
- **1t atmet nur in der Liste**, auf der Karte steht der Rand still:
  Eine atmende Linie hieße in MapLibre, die Linien in jedem Bild neu zu
  übertragen — genau die Last, die 0.44.0 abgeschafft hat.

## 10. Nicht bauen

Nachrichten (1m, #34 Rest), Fahrt-Zusammenfassung mit Airtime (1n, #36)
und Routing zum Trailkopf (1o, #35) sind Entwürfe für später; vor dem
Routing kommt die Übergabe an eine Navi-App (#151, Konzept 9). Die
Trail-Werte aus Sensoren im Navigations-Entwurf (Abschnitt 13) gehören
ebenfalls zu #36.

## 11. Umsetzung

| PR | Inhalt | Version |
|---|---|---|
| #74 | Tokens, Theme hell/dunkel, Schriften, „Erscheinungsbild" | 0.28.0 |
| 2 | Logo, App-Symbole, Statusleisten-Symbol, Login | 0.29.0 |
| 3 | Hülle und Karte (Turn 3) | 0.30.0 |
| 4 | Offline-Kacheln: eine Regel (Turn 2) | 0.31.0 |
| 5a | Trail-Liste (1j, 4e ohne Schild) | 0.38.0 |
| 5b | Trail-Blatt (1i, 4f ohne Schild) | 0.39.0 |
| 5c | Buddys (1k) | 0.40.0 |
| 5d | Profil (1l) | 0.41.0 |
| 6 | S-Grad als Form, Charakter, Pisten-Brille (Turn 4, Schema) | Charakter 0.34.0 (#72) |
| 6a | S-Grad-Schild, Farbe = Schwierigkeit (Karte, Liste, Schild) | 0.42.0 |
| 6b | Schild mit Charakter am Trailanfang auf der Karte | 0.43.0 |
| 6c | Start- und Endmarke mit Richtung auf der Karte (#96; Endmarke seit 0.74.2 weg, #179) | 0.66.0 |
| 6c | Glatte Linien, Name entlang der Linie (Betreiber-Wunsch) | 0.44.0 |
| 7 | Animationen (Turn 1p–1t) | 0.45.0 |
| E1 | Einführung: Kurzanleitung, Sicherheitshinweis (#131) | 0.59.0 |
| E2 | Hinweis-Maschine, Karten-Tour aus der Kurzanleitung (#132) | 0.60.0 |
| E3 | Karten-Tour beim ersten Start mit Startseite (#133) | 0.61.0 |
| E4 | Tour im Zerlege-Blatt (#134) | 0.62.0 |
| E5 | Touren für Trails und Buddys, Beispiele (#136) | 0.63.0 |
| E6 | Neuheiten-Blatt, „Entdecken", „Zeig es mir" (#135) | 0.64.0 |
| W1 | Wege nach Güte und Schwierigkeit (#212, Abschnitt 5a) | 0.89.0 |
| N1 | Navigation nach Abschnitten: Anfahrt, Trailkopf, Trail, Routenband (#312, Abschnitt 13) | 0.114.0 |
| N2 | „Trail geschafft" am Trail-Ende (#312, Abschnitt 13) | 0.115.0 |
| N3 | Bild-im-Bild 3:4 mit Abschnitt, „Minimieren“, zweizeilige Benachrichtigung (#312, Abschnitt 13) | 0.116.0 |

## 12. Einführung: Hinweis-Maschine und Touren (#126)

Plan `docs/konzept-onboarding.md` Abschnitt 6; gebaut ab 0.60.0
(`lib/features/coach/coach.dart`, Kopie von PilzBuddy #596).

- **Abdunkelung** Schwarz mit 65 %, Aussparung in der Form des
  Elements, 2 px Luft, Radius 12. Kein Vergrößern — der Fehler der
  ersten PilzBuddy-Tour, die runde Löcher je Knopf schnitt.
- **Ring = Marke**: außen Weiß 90 % 5 px, innen Lime 3 px, pulsiert
  3 → 7 px in 1,8 s. Der Ring heißt „hier, für dich" und ist nie eine
  Bedeutungsfarbe der Karte — mit EINER Ausnahme: die geplante Route
  (Abschnitt 2, #295), weil Lime dort „mein" heißt. Lime kollidiert nicht: S0 ist ein anderes
  Grün, und „mein" ist seit 0.42.0 ein Wort. Orange, Gelb, Magenta,
  Violett und Blau bleiben den Linien.
- **Hand** gezeichnet (`FingerPainter`), Ärmel und Druckpunkt in der
  Marke, Kontur fast schwarz (`onBrand` — PilzBuddy: Pilzbraun); heran,
  drücken, abheben, Keyframes pur (`FingerMotion`).
- **Blase** auf `surface` mit Rand `line`, Radius 12, Pfeil zum Ziel;
  Titel `titleLarge` (Barlow Condensed), Text `bodyMedium`, Zähler
  „2 von 7" in JetBrains Mono, gedämpft; „Überspringen" als Text,
  „Weiter"/„Los geht's" gefüllt in Lime. Erst messen, dann setzen: neben
  ein hohes schmales Ziel, ins Bild geschoben ohne Pfeil.
- **Illustration** (TrailBuddys Erweiterung): ein Bild unter dem Text,
  wo nichts auszusparen ist. Bis 0.76.x stand dort die Mini-Legende;
  seit 0.77.0 (#182) zeigt die Tour die Legende auf der Karte selbst
  (Abschnitt 6, „Links mittig — ohne Menü").
- **Reduzierte Bewegung**: Ring steht, Hand steht in der Druckstellung.
  Während einer Tour blendet die Maschine alles darunter für TalkBack
  aus; die Blase ist eine Live-Region.
- **Startseite** (seit 0.61.0, `tour_intro_art.dart`): Karte mit Radius
  24 auf `surface` mit Rand `line`, darin das Bild 240 × 150 (Radius 20,
  schrumpft mit dem Schirm auf bis zu 80 px Höhe), Titel
  `headlineSmall`, zwei Sätze `bodyLarge`, die Wahl „Nicht jetzt" /
  „Tour starten" (aus der Kurzanleitung „Zeig's mir"; in der Kette ab
  #136 „Später" / „Weiter"). Nur der Inhalt scrollt, die Wahl bleibt im
  Bild. Bilder: `welcomeArt` — das Logo (L) in `brandMark` auf dem
  Grund des Modus, die Endstriche halb durchsichtig, ein Punkt in
  Textfarbe mit Kern in der Marke fährt sie ab; `mapArt` — drei
  Linienstücke S0/S1/S2 mit weißem Saum auf dem Landton der Karte und
  ein S1-Schild. Kein Foto, kein Lottie, keine Emojis.
  `splitArt` (seit 0.62.0, Zerlege-Tour): eine Fahrt als blasse Linie in
  `ride` mit weißem Saum auf dem Landton, darin ein bekanntes Stück in
  `mine` und ein Kandidat in `candidate` mit zwei weißen Griffen —
  dieselben Farben wie die Vorschau auf der Karte. Steht still.
  `trailsArt` (seit 0.63.0): drei Zeilen wie in der Liste — Streifen
  S1/S2/S0, ein gedämpfter Balken als Name, rechts das `GradeShield` —
  auf dem Grund des Modus. `buddysArt`: zwei Spuren (`mine`, `buddy`)
  laufen zu einer in der Marke zusammen, dann der Punkt — das Motiv von
  1s, stehend.
- **Neuheiten und „Entdecken"** (seit 0.64.0, `lib/features/highlights/`):
  Bild je Eintrag (`HighlightArt`) — das echte Symbol der Funktion in
  `accentText` auf einer Scheibe `surface2` mit Rand `line`, unten rechts
  das Logo auf `surface`; steht still, kein Screenshot, kein Lottie. Das
  Blatt nach einem Update ist EINE Seite: Titel `headlineSmall` („Neu in
  TrailBuddy" / „Das kann TrailBuddy inzwischen"), die Einträge als Zeilen
  untereinander, unten „N weitere entdecken", „Alle Änderungen" und „Fertig"
  (gefüllt in Lime). „Entdecken" gruppiert nach Reiter in der Reihenfolge
  der Leiste (Karte, Trails, Buddys, Profil), je Eintrag Bild, Titel,
  zwei, drei Sätze in `bodySmall`, Schilder „Neu" (Lime auf `onBrand`) und
  „Tipp" (gedämpft auf `surface2`), Radius 8; darunter „Zeig es mir" und
  „Ausprobieren". Der Neu-Punkt an der Profilzeile ist die Zahl in Lime.
- **Beispiel-Schild** (seit 0.63.0, `TourExampleBadge`): „Beispiel" in
  `labelSmall` auf `tertiaryContainer`, Radius 8, an Beispiel-Zeile,
  -Blatt und -Buddy; dazu steht „Beispiel:" im Namen, damit es auch der
  Bildschirmleser hört. Die Beispiele sind wie die echten Zeilen gebaut
  (Karte mit Streifen, Schild, Mono-Zahlen), die Knöpfe sehen aktiv aus,
  tun aber nichts.

## 13. Navigation nach Abschnitten (Entwurf `navi/`, 1a–1e) — `lib/features/routing/nav_view.dart`

*Betreiber, 2026-10-13: Die Folgeansicht aus #232 war „banal und nicht
auf Mountainbiker zugeschnitten". Der Entwurf „Mountainbike-Navigation
optimieren" (Sync 2026-10-12) stellt die Frage um: **„Was kommt als
Nächstes?" statt „Wie weit noch?"** — ein Biker fährt von Trail zu
Trail. Konzept-Routing 9.9 beschreibt das Modell, hier steht das
Aussehen. Issue #312, drei gestapelte PRs (N1–N3 in Abschnitt 11).*

**Alle Flächen der Folgeansicht sind dunkel, in beiden Modi** (Annahme
des Entwurfs, übernommen): Sie liegen über der hellen Karte, in praller
Sonne liest sich Lime auf Dunkel. Im Code ist das der dunkle Satz
`AppColors.dark` fest statt `AppPalette.of` — Fläche `#0E1411`, Rand
`#2A3630`, Text `#F2F4EF`, gedämpft `#9AA69D`, Marke `#B6F04A`, Warnung
`#FF8A3D`, Hinweis `#FFD23F`, Stufenfarben des dunklen Satzes (S2
`#F0605C`). Karten mit Radius 14, 1 px Rand, Schatten; die runden
Knöpfe tragen `dark: true` (`MapRoundButton`), „Fahrt beenden" ist
eine Lime-Pille (seit 0.171.0, #517; nimmt den Rest der Knopfzeile und
verkleinert die Schrift, statt auf 360 dp über den Rand zu laufen).
**Die Reiterleiste ist weg, solange navigiert wird** (Vollbild) —
„Fahrt beenden" bringt sie zurück. Über der Knopfzeile die Stand-Zeile
(„Aufnahme · Uhr · Sprünge an", 13 px, Text mit Schatten auf der Karte)
und rechts „Trail beginnt"/„Trail endet" als Pille mit Wort: dunkel mit
Rand, während ein markierter Trail läuft in Lime.

**Oben steht der Abschnitt** (1a, je ein Zustand):

| Zustand | Karte | Schlüssel |
|---|---|---|
| Anfahrt | „BIS ZUM TRAILKOPF" (ohne Trail voraus: „BIS ZUM ZIEL"), rechts Schild + Name in Versalien; km 44 px Mono, ↑hm in Lime; Mini-Profil 40 px (Fläche `surface2`, Linie Lime, Rampe ab 12 % in Warnfarbe, Punkt am Stand); Zeile: die Wege der Anfahrt („Forstweg, dann 300 m Wanderweg") und „■ Rampe 14 % in 1,1 km" | `nav-approach` |
| Abseits (schlägt alles) | 2 px Rand in Warnfarbe, Pfeil 44 px zur Linie gedreht gegen die Karte, „NEBEN DER ROUTE", Abstand 36 px Mono, „Der Pfeil zeigt zur Linie." | `nav-off` |
| Am Trailkopf | „AM TRAILKOPF" in Lime, Schild + Name 26 px, Chips (Länge, ↓hm, Charakter, „Zustand gut · vor 2 Tagen") auf `surface2`, der jüngste Hinweis eines Buddys im gelb umrandeten Kasten („HINWEIS · JAN · VOR 3 TAGEN") | `nav-head` |
| Auf dem Trail | schmal: Schild + Name 20 px, rechts Rest und ↓hm 20 px Mono, Balken 6 px in Stufenfarbe (gefahrener Anteil), darunter der Hinweis als Zeile („Jan: Baum quer …") | `nav-trail` |
| Angekommen | wie bisher, dunkel | `nav-arrived` |

**Unten das Routenband** (`nav-band`): Kopf „RUNDE · 2 TRAILS" (Strecke:
„ROUTE · …"), rechts „noch 12,6 km · ↑490 hm" in Mono; Segmente 8 px
nach Länge — Anfahrten `#E8ECE6`, gefahrene Anfahrt `#2A3630`, Trails
in Stufenfarbe, der Stand als 4-px-Strich in Lime; darunter die Namen
der Trails, wo ≥ 40 px Platz ist, rechts „Ziel". Dann die Knopfzeile
(Kompass, Bildschirm, „Fahrt beenden"); abseits darüber „Zurück zur
Route" als dunkle Pille mit Lime-Text. Das Start-Blatt (1e) bekommt den
Untertitel „2 Trails · 18,6 km". **Seit 0.171.0 (#517) ist das Ergebnis
des Planers selbst der Start**: vier Kacheln (Strecke, Bergauf, Trails
bzw. Bergab, Zeit; Fläche `surfaceContainerHighest`, Radius 12, Zahl in
Mono), Profil, die Schalter als kompakte `FilterChip`s ohne Haken —
eingeschaltet mit Lime-Fläche (`brand` 40 %) und `accentText`-Rand, sonst
sahen an und aus gleich aus (seit 0.195.1) —, „Fahrt starten"
als volle Taste; Speichern und GPX als Textknöpfe darunter. Das
Start-Blatt bleibt für „Meine Fahrten" mit denselben Chips.

**Abweichungen vom Entwurf, bewusst:**

- **Kein gelber Punkt im Balken, kein „in 300 m":** Ein Hinweis
  (`TrailNote`) hat keinen Ort. Die Zeile nennt Autor und Text, sobald
  man auf dem Trail ist; ein Ort am Hinweis wäre ein Schema-Thema.
- **Trail-Werte (Airtime, Max G, Manual), AIR-Toast, Werte-Kacheln, der
  Schalter „Trail-Werte messen" und die Halterungswahl im Start-Blatt
  kommen mit #36** (Betreiber, 2026-10-13) — sie brauchen Sensorik im
  Dienst und gemessene Schwellen.
- **Trail-Ende (1a, „TRAIL GESCHAFFT") ist N2** (seit 0.115.0), ohne
  Sensor-Kacheln und ohne Buddy-Rang: drei Kacheln statt sechs —
  BERGAB, TOP-SPEED (GPS), LÄNGE —, die Zeit rechts im Kopf, vier
  Zustände (Top, Gut, Ausgefahren, Abgerockt; „kaum fahrbar" fragt das
  Blatt nicht, das ist ein Fall für die Meldung), „Weiter" als
  Lime-Pille mit dem nächsten Abschnitt. Das Blatt liegt über Band und
  Knöpfen, die Karte oben bleibt. Die Zustände fragt es nur
  angemeldet; Knöpfe 44 px hoch statt der 34 px des Entwurfs.
- **Bild-im-Bild (1b/1c) und Benachrichtigung (1d) sind N3** (seit
  0.116.0): Im Fenster liegt unten über die volle Breite eine dunkle
  Zeile (keine schwebende Karte mit Rand — bei ~150 dp wäre der Rand
  Platz für nichts), das Band 5 px ohne Namen; abseits ein Warnrand
  oben. **Seit 0.138.2 (#415) weicht die Zeile vom Entwurf ab**: statt
  Schild, Name, km und hm nur EIN Zeichen und EINE Zahl, 28 % der
  Fensterhöhe, die Zahl nach der Fensterbreite (Schild + km, „LOS" am
  Kopf, oranger Pfeil + Abstand abseits, Zielflagge) — der Abschnitt
  des Entwurfs war bei 132 dp unlesbar; dazu eine eigene Kamera
  (Konzept-Routing 9.6). „Minimieren" ist ein runder dunkler Knopf neben
  „Bildschirm", nur wo das Gerät PiP kann. Die Benachrichtigung hat
  Titel und Text als die zwei Zeilen des Entwurfs; das
  Android-16-Live-Update mit Segmenten baut `flutter_foreground_task`
  nicht, „Pausieren" gibt es im Modus nicht (Konzept 9).
- Die Beschriftungen in Versalien sind Text in Versalien
  (`toUpperCase`), nicht Kapitälchen; der Bildschirmleser hört sie wie
  geschrieben.

## 14. Live-Ansicht der Erkennung (#36, 4c) — `lib/features/rides/airtime_live_window.dart`

*Betreiber, 2026-10-31: „kleines Fenster über der Karte", ein Fully wie
Orbea Rise oder Rocky Mountain Altitude, Seitenansicht mit Winkel und
laufender Zeit.* Eine `Card` 260 dp breit unter der Fahrt-Karte, Flächen
und Text aus `AppPalette.of` (folgt dem Modus der App, anders als die
Folgeansicht in 13 — sie ist ein Test-Werkzeug, kein Fahr-Bildschirm).
Das Rad ist ein Bild (`assets/airtime/bike_side.png`): eine
E-Fully-Silhouette, die der Betreiber am 2026-10-31 mit Gemini erzeugt hat,
freigestellt und auf 512 px verkleinert. Es wird eingefärbt: in `text`,
solange keine Phase läuft, in `accentText` während einer Phase (Front
oben/unten, in der Luft). Eine selbst gezeichnete Fassung war „etwas
räudig" (Betreiber). Der Winkel
in JetBrains Mono 28, in `accentText` während einer Phase. Die Fragen:
„War keiner" als `OutlinedButton`, „Stimmt" als `FilledButton`, je die
halbe Breite. Verkleinert ein `IconButton.filled` (48 dp, A13) mit dem
Sensor-Symbol und der Zahl offener Fragen als `Badge`.

## 15. Die Uhr (fēnix 5, #449) — `garmin/source/NavView.mc`

*Entwurf im Designer am 2026-11-04 („Uhr-Ansicht: Stand G1 und
Vorschlag"), Konzept `docs/konzept-garmin.md` Abschnitt 1.* Die
Folgeansicht aus Abschnitt 13, geschnitten für 240 × 240 Pixel MIP mit
64 Farben und ohne Glättung: **Karte hell** (weißer Grund, Band „B+" mit
Rand in Moos, voraus in drei Stufen verblasst (#660, MIP hat keine
Deckkraft: bis 150 m voll, bis 400 m `AAFFAA` mit Rand in Lime, 10/6 px,
dahinter 4 px Lime; von hinten nach vorn gezeichnet), Trails in ihrer Stufenfarbe, gefahrener Teil als dünne
Linie in Moos, Abzweigungen als graue Stummel von 40 m, Schild als Form am
Trailkopf voraus), **Infofläche schwarz** ab y 160 (seit #555; 168 ließ der Zahlenzeile am runden Rand zu wenig Breite) mit dem dunklen Satz
(Schild + Name des nächsten Trails, Weg und Anstieg in Lime; auf dem
Trail Name und Rest; abseits die ganze Fläche in Warnfarbe; passt die Zeile nicht in die
Sehne, erst die kleinere Schrift, ohne Handy dann „ABSEITS · SOLO“, #661). Ab 10 km
ohne Nachkomma („123 km") — „123,5 km ▲2345" passt unten nicht in den
Kreis (#555).
Position bei y 128, „N" am Rand. **Der Ring** (Entwurf „Ring und
Seiten", 2026-11-04, `garmin/source/Ring.mc`): 8 px auf Radius 114 in
einem schwarzen Rand ab r 107 — die ganze Route im Uhrzeigersinn ab
oben, gefahren Lime, voraus `555555`, Trails im dunklen Stufensatz,
Marke weiß mit schwarzem Saum; auf allen Seiten. **Zahlenseiten**
„Fahrt" und „Berg" schwarz: Einheit klein in Grau, Zahl groß, darunter
vier Zellen in zwei Spalten 54 px links und rechts der Mitte (bei 36 px
liefen „HÖHE" und „ZUM TRAIL" auf der Uhr ineinander; Name grau, Wert weiß; der Puls ganz in Grau, „dezent";
Anstieg mit gezeichnetem Pfeil in Lime). Ein Trailname, der auf
seiner Höhe nicht in den Kreis passt, nimmt die kleinere Schrift, erst
dann „…". **Vor dem ersten Fix** die Übersicht: die Route genordet und
eingepasst auf der hellen Karte, Start als schwarzer Punkt mit weißem
Saum, darunter „Warte auf GPS" mit Länge und Anstieg, oben klein in
`555555` der Build-Stempel (Commit · Datum des Builds). **Davor der
Lader** (seit 0.155.0): solange die Uhr aufs Handy wartet oder eine
Route dekodiert, schwarz mit dem Logo (C3, Größe L, 1,5 px je Einheit)
als Spur in `555555`, darauf zeichnet es sich in Lime `AAFF55` ein wie
1q (0,85 s weich ein und aus), steht und springt nach 1,4 s zurück auf
die Spur — MIP kennt kein Ausblenden, so steht nie ein halb
ausgeblendetes Zeichen. Darunter klein in Grau „Lade Route", „Route
kommt · 1/2" oder „Lade Route 40 %". Beendet: das ganze Zeichen in Lime
ohne Spur, darunter „Navigation beendet", bis die App zugeht; dann
„Fahrt geht ans Handy · 1/2", „Fahrt ist auf dem Handy" oder zweizeilig
„Fahrt gespeichert / wartet aufs Handy" (zweizeilige Texte höher, y 150,
damit der Kreis die zweite Zeile nicht anschneidet). **Ohne Route die
freie Fahrt** (#484, nur im Store-Paket, das keine Testroute hat): die
helle Karte gedreht wie in der Navigation, die eigene Spur der letzten
25 min dünn in Moos (wie der gefahrene Teil einer Route), „N" und der
Pfeil; unten schwarz klein „FREIE FAHRT · 9:59 h" (voll: nur „SPEICHER
VOLL", das auf den Zahlenseiten nicht mehr steht) und darunter Strecke
und Anstieg wie die Zeile „bis zum Ziel"; kein Ring.
Vor dem ersten Fix dort „Warte auf GPS". **Die Aufzeichnung**
(Konzept-Garmin 1, Entscheidung 6, seit 0.162.0) als Schild in
`FONT_XTINY`, auf der Karte bei y 44 (höher schneidet der Kreis es ab),
auf den Zahlenseiten bei y 214: „TRAIL" schwarz auf Lime, sonst nur
ein roter Punkt (`S2`) mit weißem Saum. **Seit 1.7.0 (#558) Zeichen statt
Wörter**, Designer-Canvas „TrailBuddy Uhr – Symbole statt Wörter" vom
2026-11-16: vor START nur ein Dreieck in Lime auf Schwarz rechts oben an
der START-Taste (dort, wo bei einer Frage „JA" steht; Karte und
Zahlenseiten gleich), in der Pause zwei Balken weiß auf Warnfarbe. Der
Satz — Stoppuhr (Fahrzeit), Uhr (Uhrzeit), Maß zwischen zwei Marken
(Strecke), Herz (Puls, grau), zwei Gipfel (Höhe), Wegweiser (zum Trail),
Fahne (zum Ziel), Winkel (Steigung), Flugzeug beim Abheben mit Bodenlinie
(Airtime), Wheelie und Stoppie als Rad auf einem Rad über der Bodenlinie
— ist 16 px hoch (12 zu klein, 8 ein Fleck), nur aus Fläche, Kreis, Linie
und Vieleck, ohne Bilddatei; die Geometrie steht in
`tool/watch_layout.json` (`symbols`), `tool/watch_layout.py` erzeugt
`garmin/source/Symbols.mc`. Auf den Zahlenseiten eine Zeile je Zelle:
Zeichen, Wert in `FONT_MEDIUM`, Einheit klein und grau auf derselben
Grundlinie; hinter dem Anstiegspfeil entfällt das „m" („zum Trail",
„zum Ziel"), ab vier Stellen auch bei der Höhe. „Sprünge": Wheelie-Weite
oben, links der Sprung (Flugzeit groß, Anzahl klein darunter), rechts der
Wheelie (Winkel, Anzahl). Wörter bleiben, wo ein Zeichen nichts sagt:
„TRAIL", „ANGEKOMMEN", „KM/H", Fragen und Warnungen. Einblendungen („Trail beginnt",
„Aufzeichnung läuft") 2,5 s („Trail beginnt",
„Aufzeichnung läuft") 2,5 s als schwarzes Schild in `FONT_SMALL` bei y 82
bzw. 176; die Menüs (Pause, Trail endet) sind `Menu2` der Uhr.
**Seit 1.10.0 (#612)** erscheinen beim Sensorschild 8 s lang zwei
Antworten am linken Rand: Pfeil nach oben mit Haken neben UP (Lime),
Pfeil nach unten mit Kreuz neben DOWN (Dunkelgrau).
Die Routenfrage hat Vorrang.
**Seit 1.8.0 (#525, #526, #519)** dasselbe schwarze Schild als Hinweis
für 4 s mit Schild als Form und Trailname (Ansage: Trail voraus, beginnt,
geschafft) oder mit der Scheibe eines Buddys und „Max unterwegs" — Name
in `FONT_TINY`, zu lang erst `FONT_XTINY`, dann „…" wie die Infofläche;
auf „angekommen" kein Schild (es läge über der Zusammenfassung). **Buddys
auf der Karte** als Scheibe (A13: Form, nicht Farbe) — `00AAFF`, die
nächste MIP-Farbe zu `mapLines.buddy`, weißer Saum, Anfangsbuchstabe weiß
in `FONT_XTINY`, r 10; weiter weg, als die Karte reicht, klein (r 7) am
Rand in seiner Richtung; älter als 2 min als grauer Ring mit schwarzem
Buchstaben. Die Zelle eines Homies zeigt die Uhr nicht (5 km passen
nicht auf eine Karte von 300 m). Der
Build-Stempel der Übersicht steht deshalb bei y 56. Die Punkte entlang der Mittellinie
(volle Kreise, kein Polygon) schreibt `tool/brand_icons.py` nach
`garmin/resources/logo/`. Angekommen: eine schwarze
Zusammenfassung mit den Schildern der befahrenen Trails (sie zählen
selbst, die Zeile „8 Trails" ist weg) und darunter in einer Zeile den
Bestwerten (Flugzeug 1,2 s, Wheelie 123 m, weiß; die Fahrzeit mit
Stoppuhr ohne „h"; #558). Der Frist-Balken
einer Frage ist 128 px breit und endet vor „NEIN". Die Farben sind je
die nächste MIP-Farbe zur App-Farbe (`garmin/source/Colors.mc`, geprüft
von `tool/garmin_route.py --self-test`); am Gerät in der Sonne prüfen.

## 16. Airtime unter Buddys (#36 Schritt 6) — `lib/features/rides/airtime_widgets.dart`

*Entwurf 2026-11-07 im Designer („Airtime unter Buddys", zwei Varianten).
Gebaut ist **Variante A „Zeile"**; B „Podest" (Podest im Trail-Blatt,
Balken je Buddy relativ zum Spitzenreiter, „Noch 0,8 s bis Jan") fiel an
zwei Stellen gegen das Konzept: Balken sind eine Bestenliste über den
Zähler, und „noch … bis" ist der Anreiz zum Überbieten
(`konzept-airtime.md` 1.3, 5, 10).*

- **Trail-Blatt**: ein Panel wie das Höhenprofil (`_Panel`), Kopf „AIRTIME
  UNTER BUDDYS", darunter „Spiel, kein Rekord" in `muted`. Je Zeile Platz
  (Mono), Name (Alias vor Name, „Du" für sich), Monat (`MMM`), Wert in Mono
  rechts; die eigene Zeile hinterlegt mit Lime 18 % und Platz in
  `accentText`. Höchstens die ersten drei und der eigene Platz; darunter
  „Airtime je Durchfahrt · dein längster Sprung 0,9 s". Ohne Wert steht
  kein Panel, auch kein leeres. Die drei Kennzahl-Kacheln bleiben drei.
- **„Trail geschafft"** (dunkel wie die Folgeansicht): unter den Werte-
  Kacheln eine Karte `surface` mit Rand `line`: „#2 hinter Jan (5,1 s)"
  bzw. „#1 unter deinen Buddys", darunter klein „Neuer Bestwert · Spiel,
  kein Rekord". Kein „noch … bis".
- **Buddys-Reiter**: oben die eigene Karte „DEINE AIRTIME · LETZTE 30 TAGE"
  (Wert 28 px Mono, daneben die Zahl der Sprünge, darunter die eigenen
  Titel); an jeder Buddy-Zeile unter „n gemeinsam" „Airtime 30 Tage 42,0 s"
  (mit „Stand 28.10.", wenn nicht von heute) und die Titel. **Titel sind
  Text-Chips** (`surface2`, 11 px, Versalien, `buddyText`, die eigenen in
  `accentText`) — kein Symbol, kein Abzeichen am Avatar: liest sich ohne
  Legende und für Bildschirmleser.
- Max G steht nur in den Kacheln des Fahrers (Schritt 5), nie in einer
  Rangliste und nie bei Buddys.

## 17. Gemerkte Startpunkte (#543) — `lib/features/map/start_point_layer.dart`

Konzept `docs/konzept-startpunkte.md` 5.2 überlässt das Aussehen diesem
Abschnitt (Schritt 2, 0.182.0).

- **Pin: eine Fahne auf einer Scheibe**, 30 px. Keine Nadel (die gehört
  den Orten), kein „P" (sähe aus wie ein Parkplatz der Karte), keine
  gezeichnete Fahne mit Schein (die ist der Start des Planers,
  `LoopStartFlag`) — das Material-Symbol `flag` auf einer runden Fläche.
- **Eigene gefüllt, fremde als Ring** (A13: die Form trägt den
  Unterschied, nicht nur die Farbe): eigener Punkt `mapLines.mine` mit
  weißem Rand 2 px und weißer Fahne; Punkt eines Buddys weiß mit Ring
  3,5 px und Umriss-Fahne (`outlined_flag`) in `mapLines.buddy`. Die
  Karte ist immer hell, also immer der helle Satz. Leichter Schatten wie
  die Nadeln.
- **Wartend** (Ausgangskorb) halb durchsichtig (55 %), wie eine Linie,
  die noch nicht beim Server ist.
- **Ab Zoom 10** (gerechnet) — früher als die Orte (12): Der Parkplatz
  soll in der Talübersicht stehen, in der man eine Runde plant.
- **Stapelung**: über den Orten, unter Anfang/Richtung und Schildern der
  Trails.
- **Das Blatt** wie das Ort-Blatt: Pin und Name, darunter „von <Buddy>"
  in `buddyText` bzw. die Sichtbarkeit; „Als Start" (gefüllt), „Als
  Ziel", „Mit der Navi-App hierher" (umrandet, 48 dp); am eigenen Punkt
  nach einer Linie der Schalter „Buddys sehen ihn", „Umbenennen",
  „Löschen" (Fehlerfarbe, mit Rückgängig); am fremden „Als Startpunkt
  merken".
