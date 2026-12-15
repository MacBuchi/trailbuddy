# Konzept: Routing-Engine — Anforderungsprofil und Plan

*Entwurf vom 2026-10-01 für #35 (Messung) und #158 (Trail-zuerst-Planer).
Antwort auf die Betreiberfrage vom selben Tag: „Macht ein Zusatztool wie
BRouter Sinn? Besser wäre eine eigene Engine." — und auf die Auflage,
VOR dem Bauen einen sauberen Plan mit Anforderungsprofil zu machen.
Zahlen in diesem Dokument sind Vorschläge, solange Abschnitt 8 sie
nicht als entschieden führt; was die Messung (#35) klären muss, steht
in Abschnitt 6. Dieses Dokument ergänzt `konzept-trails.md` Abschnitt 9
und 13; bei Widerspruch gilt das Hauptkonzept.*

## 0. Die Entscheidung: eigene Engine, kein BRouter

Entschieden vom Betreiber am 2026-10-01. Die Gründe, damit die nächste
Diskussion nicht bei null beginnt:

- **BRouter ist eine zweite App.** Locus ruft sie über eine
  Schnittstelle; sie muss getrennt installiert und mit eigenen
  Segmentdateien (5°×5°, von brouter.de) versorgt werden. Für TrailBuddy
  hieße das: nur Android, ein neues Netzziel, ein zweiter Datenstand
  neben unseren Kacheln — ein Weg wäre auf der Karte da und im Router
  nicht, oder umgekehrt. Im Web gibt es BRouter nicht, und die Web-App
  soll gleich viel können.
- **BRouter beantwortet die falsche Frage.** Es rechnet von A nach B.
  Der Planer braucht die Aufstiege zwischen ALLEN Trail-Enden und
  verkettet sie unter einem Budget; „möglichst viele meiner Trails
  mitnehmen" kann kein BRouter-Profil ausdrücken. Als Zulieferer für die
  Einzelaufstiege wäre es hunderte Anfragen an eine fremde App.
- **Der Wegegraph liegt schon auf dem Gerät.** Die gespeicherten
  Bereiche tragen die Wege bis Zoom 13, und das Zerlege-Blatt liest sie
  (`road_index.dart`). Eine eigene Engine ist damit offline von Geburt
  an, läuft auf beiden Plattformen und braucht keinen neuen Host.
- **Was fehlt, ist überschaubar:** ein A* mit Kostenfunktion (einige
  hundert Zeilen Dart), ein Höhenmodell (Copernicus-DEM, ohne
  Bibliothek lesbar — am 2026-10-01 geprüft), und die Messung, ob die
  Kacheln als Wegenetz REICHEN (Abschnitt 6). Fällt die Messung durch,
  liegt die Antwort in der eigenen Pipeline (`map-data.yml`), nicht in
  einem Fremdprogramm.

Valhalla und jeder Server-Router scheiden aus demselben Grund aus wie
bisher: kostet Geld und ist im Funkloch tot, wo geroutet wird.

## 1. Was die Engine tun soll — und was nicht

Zwei Funktionen, eine Engine:

1. **Zum Trailkopf, offline** (#158 Schritt 4). Vom eigenen Standort
   oder einem getippten Punkt zum Anfang EINES Trails, als Aufstieg nach
   Wegklasse bewertet. Ergebnis: Linie auf der Karte, Länge, Höhenmeter,
   geschätzte Zeit, Anteil Wanderweg. Ersetzt die Übergabe an die
   Navi-App (#151) nicht, sondern ergänzt sie: Die Navi-App kennt die
   Straße zum Parkplatz, die Engine kennt den Forstweg vom Parkplatz zum
   Trailkopf.
2. **Die Trail-zuerst-Runde** (#158 Schritt 5). Start (und wahlweise
   Ziel = Start), Budget, Pool. Ergebnis: eine Runde, die möglichst viele
   sichtbare Trails BERGAB in ihrer Richtung mitnimmt, verbunden durch
   Aufstiege mit möglichst wenig verschenkter Höhe. Gespeichert als
   geplante Fahrt (`planned`, Konzept 5.2), exportiert als GPX (#150).

Seit #356 (Abschnitt 10) sind beide Funktionen EIN Planer mit dem Ziel
Runde oder Route; „Zum Trailkopf" ist eine Route mit leerer Auswahl.

Nicht-Ziele, damit sie nicht hineinwachsen:

- **Keine Abbiegehinweise; Sprachausgabe nur als Ansage der Momente**
  (Konzept 13; seit 2026-11-17 E7, #525 — Abschnitt 9.10). Die
  Runde geht als GPX an die Navi-App des Nutzers. **Erlaubt seit
  2026-10-05 (#232) ist ein Navigationsmodus, der nur ZEIGT:** Karte in
  Fahrtrichtung gedreht, eigene Position, Route und Abstand zur Linie,
  eine Dauerbenachrichtigung über den `location`-Dienst der Aufzeichnung
  und ein Bild-im-Bild-Fenster (Android PiP — nicht
  `SYSTEM_ALERT_WINDOW`, das Play nur eng zulässt). Die Regeln stehen in
  Abschnitt 9. Die Garmin-Uhr zeigt dieselbe Route und vibriert als
  einzige einmal beim Abkommen (`docs/konzept-garmin.md`, 2026-11-03).
- **Kein Routing über fremde Gegenden.** Gerechnet wird nur, wo ein
  gespeicherter Bereich liegt; ohne Bereich sagt das Blatt das und
  bietet die Übergabe an. Seit 0.74.0 über die Kacheln, die DA sind,
  auch wenn sie den Rahmen nicht ganz füllen (2.7) — die Wege außerhalb
  kennt die Engine offline weiter nicht. **Die eine Ausnahme seit
  0.78.0 (#187):** Mit Empfang ergänzt der Kartenhost die fehlenden
  Kacheln des Rahmens (2.7, letzter Punkt); dann geht eine Runde auch
  ganz ohne Bereich, und das Blatt sagt, wie viele Kacheln online kamen.
  „Fremd" heißt damit: ohne Bereich UND ohne Empfang — oder abgeschaltet.
- **Kein Urteil über Erlaubnis** (Konzept 7). Die Engine plant über
  Wanderwege, wenn der Aufschlag trotzdem gewinnt, und SAGT es. Sie
  sagt nie, dass ein Weg befahren werden darf.
- **Ein Wanderweg als Verbindung ist kein Trail.** Die Engine darf
  über Wanderwege verbinden, bergauf und — teurer — bergab (Betreiber:
  „auch bergab, wenn's Sinn macht"). Das Stück heißt im Ergebnis
  „Wanderweg", wird nie als Trail beigesteuert und bekommt keinen
  S-Grad; die Linie, die Konzept 7 nicht erzeugen will, entsteht nur,
  wenn jemand sie fährt und beisteuert — und das ist dann seine
  Entscheidung.
- **Keine Daten anderer Nutzer** (Konzept 12): Gerechnet wird über die
  sichtbaren Trails des Aufrufers, auf dem Gerät, nie auf dem Server.

## 2. Anforderungsprofil

### 2.1 Fahrerprofil: Bio-Bike oder E-Bike

**Zwei Profile nebeneinander, jedes mit eigenen Parametern** —
viele fahren beides (Betreiber, 2026-10-01). Gerätelokal: das aktive
Profil (`Settings.riderProfile`, Vorgabe **Bio-Bike**, umschaltbar im
Profil und im Planer-Blatt) und je Profil ein Parametersatz. Die Werte
beginnen mit den Vorgaben unten und **lernen aus den eigenen Fahrten**
(Abschnitt 5, Schritt 6): Jede Aufzeichnung merkt sich beim Start das
aktive Profil (`Ride.profile`), die Kalibrierung rechnet je Profil;
Fahrten ohne Profil (vor diesem Schritt) lernen nichts. Fahrten aus
anderen Apps übernimmt der GPX-Import mit einem gewählten Profil in
„Meine Fahrten" (seit 0.82.0, #188) — dann lernen sie mit, mit den
Höhen der Datei. Wer die
gelernten Werte nicht will, setzt sie im Profil auf die Vorgaben
zurück. Das Profil ändert drei Dinge und sonst nichts:

| | Bio-Bike | E-Bike |
|---|---|---|
| Steigrate Forstweg | 450 hm/h | 850 hm/h |
| Steigrate Pfad (fahrend) | 350 hm/h | 650 hm/h |
| Schieben/Tragen (Steig, Stufen) | 300 hm/h, 3 km/h | 220 hm/h, 2,5 km/h |
| Aufschlag Wanderweg bergauf | ×1,4 | ×2,0 |
| Vorgabe Höhenmeter-Budget | 800 hm | 1 400 hm |

Warum der E-Bike-Aufschlag höher ist: Das Rad wiegt 25 kg; was beim
Bio-Bike ein kurzes Schiebestück ist, ist beim E-Bike der Grund, die
Runde nicht noch einmal zu fahren. Das Profil ändert NICHT die
Wegerechte und NICHT die Trail-Seite: Bergab ist ein S2 ein S2.

Die Raten sind Startwerte (Konzept 9: „Aufstieg 400–600 hm/h, Abfahrt
nach Trail-Länge"). **Kalibriert werden sie aus den eigenen Fahrten auf
dem Gerät** (Abschnitt 5, Schritt 6): Die Fahrten tragen Zeit und
GPS-Höhe je Punkt; aus Aufstiegsabschnitten auf Forstwegen folgt die
eigene Steigrate. Nie aus Fahrten anderer.
**Gebaut (0.73.0) so:** auf Knopfdruck („Aus meinen Fahrten lernen"
unter „Fahrerprofil"), nicht nach jeder Fahrt — das Einordnen liest die
Kacheln der Bereiche. Je Fahrt mit Profil und Höhen die Aufstiege ab
100 hm am Stück (median-geglättet über 7 Punkte, Ende nach 15 m
Abfall — die Regel des Werkzeugs), je Aufstieg die dominante Wegklasse
unter der Spur (alle 5 m der nächste Weg in 15 m), die Rate nur über
fünf Minuten; dazu flache Stücke zwischen den Aufstiegen (≥ 500 m, An-
und Abstieg je unter 2 % der Länge, auf Forstweg oder Straße) als
Flachgeschwindigkeit. Gelernt wird der Median je Gruppe (Forstweg und
Straßen → Steigrate Forstweg; Wanderweg und Fußweg → Pfad; Stufen →
Schieben), erst ab drei Messungen und nur in einer plausiblen Spanne
(150–1 500 hm/h, 8–30 km/h); was fehlt, bleibt Vorgabe. Aufschläge und
Budget-Vorgabe lernen nicht. Eine Fahrt, deren Bereich fehlt, kann
nicht eingeordnet werden und lernt nichts — dafür baut der Loader
auch einen HALBEN Graphen (`requireComplete: false`, nur hier).

### 2.2 Zeitmodell

Die Zeit je Kante ist eine Summe aus Strecke und Höhe (nach dem Muster
der Wanderzeit-Formeln, nicht aus einer Geschwindigkeit allein — eine
Geschwindigkeit „12 km/h bergauf" ist am Hang falsch und im Flachen
auch):

    t = L / v(Klasse, Richtung) + max(0, Δh) / Steigrate(Profil, Klasse)

| Klasse / Lage | v (km/h) Bio | v (km/h) E-Bike |
|---|---|---|
| Forstweg, Nebenstraße, flach | 15 | 20 |
| Pfad bergauf (fahrend) | 8 | 10 |
| Steig, Stufen (schiebend) | 3 | 2,5 |
| Straße/Forstweg bergab | 25 | 25 |
| Trail bergab S0 / S1 / S2 / S3 / S4+ | 16 / 12 / 9 / 6 / 4 | gleich |
| Trail ohne Einschätzung bergab | 10 | 10 |

Bergab zählt nur die Strecke (kein Höhenterm), auf Trails über den
S-Grad des Medians (`Trail`-Anzeige, derselbe Wert wie das Schild). Der
Zeitwert ist eine Schätzung und wird so genannt („etwa 2 h 40").

### 2.3 Budget je Planung

Drei Regler im Planer-Blatt, jeder mit Vorgabe; der engste gewinnt:

| Regler | Vorgabe | Spanne | Schritt |
|---|---|---|---|
| Höchstens Zeit | 3 h | 1–6 h | 30 min |
| Höchstens Höhenmeter bergauf | 800 hm (Bio) / 1 400 hm (E) | 200–2 500 | 100 |
| Höchstens Distanz (seit 0.195.0, #516) | 60 km (Bio) / 90 km (E) | 10–200 km | 5 km |
| Höchstens Wanderweg (bergauf und bergab) | 2 km | 0–10 km („kein Wanderweg" = 0) | 0,5 km |

Dazu das Ende der Fahrt (Vorgabe: Runde) — zurück am Start, am Ende des
letzten Trails oder an einem getippten Zielpunkt (seit 0.123.0, #331).
Die Vorgaben merkt sich das Gerät mit der letzten Planung; den Zielpunkt
nicht, er gilt wie ein getippter Start nur für die Sitzung.
Die Zeit ist seit 0.174.0 ein Richtwert mit einem Fenster von ± 30 min
statt einer Grenze mit 10 % Reserve (12.5); die Schätzung kennt keine
Pausen, und das Ergebnis sagt es als Satz.

### 2.4 Wegklassen und Kosten

Die Engine kennt Kanten aus zwei Quellen: **Wege** aus der
`roads`-Ebene der Kacheln (`kind` + `kind_detail` + `access` +
`oneway`) und **Trails** aus dem sichtbaren Netz. Jede Wegekante bekommt
eine Klasse; die Klasse bestimmt Geschwindigkeit, Steigrate, Aufschlag
und ob die Kante überhaupt gilt.

| `kind` / `kind_detail` | Klasse | Aufschlag bergauf | Aufschlag bergab | Bemerkung |
|---|---|---|---|---|
| `path` / `track` | Forstweg | 1,0 | 1,0 | Grundlinie — „Schotter/Waldweg bevorzugt" |
| `path` / `cycleway` | Radweg | 1,0 | 1,0 | |
| `minor_road` / `unclassified`, `residential`, `living_street` | Nebenstraße | 1,2 | 1,2 | Asphalt, Verkehr |
| `minor_road` / `service` (ohne `driveway`, `parking_aisle`) | Zufahrt | 1,2 | 1,2 | Almzufahrten sind oft `service` |
| `path` / `path`, `bridleway` | Wanderweg | 1,4 (Bio) / 2,0 (E) | 2,0 (Bio) / 2,5 (E) | zählt in beide Richtungen gegen „höchstens Wanderweg" |
| `path` / `footway`, `pedestrian` | Fußweg | 2,0 | 2,5 | im Ort als Lücke brauchbar |
| `path` / `steps` | Stufen | 3,0, schiebend, + 60 s je Treppe | 3,0, schiebend | nur als letzte Brücke; bergauf wird getragen (#210) |
| `medium_road` (tertiary) | Landstraße | 1,6 | 1,6 | |
| `major_road` / `secondary` | Hauptstraße | 2,5 | 2,5 | |
| `major_road` / `primary` | Bundesstraße | 4,0 | 4,0 | nie ausgeschlossen (#158) |
| `highway` (motorway, trunk) | — | gesperrt | gesperrt | |
| `access` = `private`, `no` | — | gesperrt | gesperrt | |
| `other` (Rennstrecken, Pisten) | — | gesperrt | gesperrt | |
| `oneway` | — | nur auf Straßenklassen beachtet | | Forstwege und Pfade in beide Richtungen |

Wanderwege bergab sind erlaubt, „wenn's Sinn macht" (Betreiber): Der
Aufschlag ist so gesetzt, dass ein Forstweg mit der eineinhalbfachen
Länge gewinnt und erst ein deutlich längerer Umweg den Wanderweg
rechtfertigt. Bergab auf einem Wanderweg fährt man im Zeitmodell wie
auf einem Trail ohne Einschätzung (10 km/h), und der Abschnitt steht
im Ergebnis mit Richtung („1,2 km Wanderweg bergab").

Kosten einer Wegekante = geschätzte Zeit × Aufschlag. Der Aufschlag
drückt aus, was die Zeit nicht sagt: Eine Bundesstraße ist nicht
langsam, sie ist falsch. **Bergab auf Wegen kostet zusätzlich die
verschenkte Höhe**: Jeder Meter, den eine Wegekante bergab geht, muss
wieder erstiegen werden, bevor der nächste Trail kommt — er geht als
„verschenkte Höhenmeter" in den Vergleich zweier Pläne und ins Blatt
(„120 hm auf Forstweg verschenkt").

**Stufen bergauf kosten einen festen Aufschlag** (#210, seit 0.87.0,
Betreiber: „Treppen bergauf stark meiden — da wird getragen"): 60 s
Kosten je Stufen-Kante, die steigt, unabhängig von ihrer Länge — Tragen
ist ein Halt, kein langsameres Tempo, und eine kurze Treppe gewann bis
dahin gegen jeden Umweg unter 0,8 km Forstweg (Bio, 20 m mit 4 hm);
jetzt erst ab rund 1 km. Bergab und ohne Höhen nichts; „Wanderwege:
egal" macht ihn nicht billiger. Wird eine Kante geteilt (ein angehefteter
Trailkopf), teilt sich der Aufschlag nach Länge, sonst zählte eine
Treppe doppelt. Kosten, nicht Zeit; ob die Zahl trägt, zeigt die
Feldprüfung in #188.

**Steile Anstiege kosten extra** (#194 seit 0.80.0, seit 0.81.0 als
Kurve, #188; gemessen in `docs/routing-messung.md`): Jeder Höhenmeter
einer Kante kostet seine Steigzeit noch einmal, mal ein **Gewicht, das
mit der Steigung exponentiell wächst** (Betreiber: „sehr steil bergauf
wird exponentiell teurer") — unter **10 %** nichts, dann je fünf
Prozentpunkte etwa ×3 bis ×4: 0,14 bei 15 %, 0,57 bei 20 %, 1,9 bei
25 %, 5,7 bei 30 %, höchstens 30 (`steepWeightAt`). Die Steigung je
50-m-Schritt, Höhen und Positionen über drei Proben geglättet (sonst
ist es Rauschen des 90-m-Modells), in jeder Richtung für sich. Dazu mal
**3** unbefestigt (Forstweg, Wanderweg, Fußweg), mal **1** auf Asphalt
(Radweg, Straßen), auf Stufen nichts. Die Kacheln kennen keinen Belag;
die Klasse ist die Näherung. Uphill-Trails und Verbinder (#185) tragen
keinen Aufschlag. Er ist Kosten, nicht Zeit — die geschätzte Zeit und
die Kalibrierung bleiben unberührt. Bis 0.80.x zählten nur die Meter
über 15 % (ab da ein Sprung); die 15 % bleiben, was das Ergebnis
„steil" nennt: Es sagt es, wenn die Route trotzdem steile Stücke hat (ab
5 hm über der Grenze), ohne Zahl — gezählt ist nur, was über der Grenze
steigt, und „12 hm steil" läse sich wie die Länge der Rampe.

**Schlechte Wege kosten bergauf** (#213, seit 0.92.0, Vorschlag des
Betreibers 2026-10-02; gemessen in `docs/routing-messung.md`): Forstwege
und Wanderwege bekommen ihre Güte aus dem Wege-Archiv (#212, Format 2;
per Geometrie, 3 m, Mehrheit der Proben je 10 m), aus den Bereichen und
— für online nachgeladene Kacheln — vom Host. Abgestuft, nie ein
Schalter, Kosten, nicht Zeit:

| Weg | bergauf und eben | bergab |
|---|---|---|
| Forstweg gut / mittel / ohne Güte | wie bisher | wie bisher |
| Forstweg schlecht (grade4) | Steigteil ×1,3, Strecke ×1,15 | nichts |
| Forstweg sehr schlecht (grade5, holprig, Matsch) | Steigteil ×2, Strecke ×1,3 | nichts |
| Pfad schwer (S3/T3) | geschoben (`push_rate`, `v_push`) | nichts |
| Pfad sehr schwer (ab S4/T4) | doppelt geschoben | nichts |
| Pfad mit `mtb:scale:uphill` | 0–1 wie jeder Pfad, 2 Steigteil ×1,5, 3 geschoben, ab 4 doppelt | nichts |

`mtb:scale:uphill` geht vor der Klasse, wo es steht (nur 2 % der Pfade).
Unbekannt ist bei Pfaden der Normalfall und kostet, was es kostete. Die
eigenen Fahrten des Betreibers klettern zu 3 % auf schlechten Forstwegen,
die im Netz drumherum 19 % ausmachen; der Plan ohne Güte nahm 8–10 %,
mit ihr 4 %. Die Kosten der Fahrt gegen den Plan bleiben gleich (Median
1,37 → 1,36 Bio, 1,30 → 1,28 E). Ein vierter Schalter („schlechte Wege
egal") erst, wenn das Feld danach fragt.

**Verschenkte Höhe kostet** (seit 0.81.0, #188, Betreiber: „Bergab ist
teurer"): Ein Höhenmeter bergab auf einer Wegekante kostet **0,3**
seiner Steigzeit — er muss wieder hinauf, bevor der nächste Trail
kommt. Auf Trails und Verbindern nichts: Dafür sind sie da.

**Die Vorlieben** (seit 0.81.0, #188): drei Schalter in den Parametern
des Planers, gemerkt in `LoopPrefs`, gültig für die Runde UND den Weg
zum Trail — **Straßen meiden**, **Wanderwege bergauf meiden**, **steile
Rampen meiden**. Ab Werk alle an, also die Zahlen oben. Aus heißt „egal",
und das ist nie null: Von Straßen- und Wanderweg-Aufschlag bleibt der
Anteil über 1 zu **35 %** (Hauptstraße 1,525 statt 2,5, Wanderweg
bergauf Bio 1,14, E 1,35), vom Steil-Gewicht **30 %**. Mit null nähme
die Route bei gleicher Zeit die Hauptstraße statt des Forstwegs — die
Reihenfolge Forstweg/Radweg < Nebenstraße < Landstraße < Hauptstraße <
Bundesstraße bleibt immer. Die Grenze „höchstens Wanderweg" gilt
unabhängig davon. Gesetzt, nicht gemessen: Die eigenen Fahrten des
Betreibers passen mit „Straßen egal" am besten (Kosten der Fahrt / des
Plans im Median 1,38 statt 1,52), für eine Vorgabe für alle sind 15
Fälle eines Fahrers zu wenig („weiter optimieren kann man erst mit mehr
Fahrdaten").

**Der Stil „Bequem"** (#329, Feldwunsch 2026-10-13; Betreiber
2026-10-15/16: klein, nur die Anfahrt, Name „Bequem"). Kein drittes Rad:
Tempo, Steigraten und Kalibrierung bleiben die von Bio oder E-Bike, die
angezeigte Zeit auch. Der Stil ersetzt nur Kosten: Aufschläge je Klasse
in beide Richtungen — Radweg 0,8 (seit #651, Feldwunsch 2026-11-25:
Radwege bevorzugen; vorher 1,0 wie die Nebenstraße, und der MTB-Stil mit
Nebenstraße 1,2 bevorzugte Radwege stärker als „Bequem"), Nebenstraße,
Zufahrt 1,0; Forstweg 1,15;
Landstraße 1,3; Hauptstraße 2,0; Bundesstraße 4,0; Fußweg 2,5; Wanderweg
3,0; Stufen 6,0 —, jeder Höhenmeter kostet seine Steigzeit **1,5-mal**
noch einmal, steile Rampen zählen immer voll und auf Asphalt wie
unbefestigt (Faktor 3), die Wegegüte doppelt. „Straßen egal" gilt dort
nicht (es widerspräche dem Stil). Gesetzt mit dem Tirol-Lauf
(`docs/routing-messung.md`, „#329"): Mit Steilfaktor 1 auf Asphalt wich
der Stil auf steile Straßen aus und stieg MEHR als der MTB-Stil; erst
1,5 mit 3 steigt in allen drei Entfernungen weniger und nimmt trotzdem
mehr Asphalt. Der Planer rechnet weiter im MTB-Stil. **Ab #356 nicht mehr
nur die Anfahrt**: Eine Route im Stil Bequem mit gewählten Trails rechnet
auch die Verbindungen zwischen den Trails in diesem Stil, und eine Runde
tut es mit dem Schalter „Bergauf bequem" (10.2; Betreiber, 2026-10-17).

Trailkanten: nur in Trail-Richtung (`reversed` beachtet), nur bergab
gedacht, Kosten = Zeit nach S-Grad, Gewinn = Trail-Meter. Ein Trail mit
bestätigter warnender Meldung (`Trail.status.warns`) ist aus dem Pool,
solange der Nutzer ihn nicht ausdrücklich hineinnimmt; wartende und
„nur für mich"-Trails sind drin (es ist meine Planung). **Gesperrt und
zerstört** (#434, Betreiber 2026-10-31) sperren außerdem den Weg: Die
Kanten unter so einem Trail und unter einem gesperrten Abschnitt der
offiziellen Quelle (#41) sind in beide Richtungen zu, außer den
Stummeln um Kopf und Ende. Nimmt der Nutzer einen gesperrten Trail
selbst hinein, fährt die Runde ihn als Halt, und das Ergebnis sagt es;
„Verändert" (`changed`) sperrt nichts.

### 2.5 Was die Kacheln NICHT tragen — und was daraus folgt

Gemessen am 2026-10-01 an den Feldern der `roads`-Ebene (Protomaps
Basemap 4.14): es gibt `kind`, `kind_detail`, `access`, `oneway`,
`is_bridge`, `is_tunnel`, `service`, `ref`, Namen. Es gibt **keinen
Belag** (`surface`, `tracktype`), keine `mtb:scale`, keine `sac_scale`,
keine `incline`, keine `width`. Drei Folgen:

- **„Forstweg" ist eine Annahme**: `track` heißt in OSM „Wirtschaftsweg",
  das kann Schotter sein oder eine Wiesenspur. Für die Aufstiegsplanung
  trägt das: Die Sorte, die wir suchen (geschoben oder gefahren, aber
  breit), ist fast immer `track`.
- **„Wanderweg" ist eine Spanne** von der Forststraße mit
  `highway=path` bis zum Klettersteig. Ohne `sac_scale` lässt sich das
  nicht trennen. Deshalb der Regler „höchstens Wanderweg" und die
  Nennung im Ergebnis — und deshalb misst #35, wie oft die eigenen
  Fahrten überhaupt über `path` bergauf gehen.
- **Seit #212/#213 trägt das eigene Wege-Archiv** `tracktype`,
  `smoothness`, `surface=mud`, `sac_scale`, `mtb:scale` und
  `mtb:scale:uphill` als Klassen (`tool/way_archive.py`) — der Weg, den
  der nächste Punkt als „nächsten Schritt" beschrieb, als PMTiles statt
  JSON. Die Kosten in 2.4.
- **Wenn die Messung zeigt, dass es nicht reicht**, ist die Antwort
  unsere Pipeline: `map-data.yml` schneidet aus dem Protomaps-Planetbau
  und kann die Felder nicht ergänzen; eine eigene Datei je Region
  (`roads-<build>/<zelle>.json` wie die Orte, aus dem Geofabrik-Extrakt
  mit `surface`, `tracktype`, `sac_scale`, `mtb:scale`) wäre der
  nächste Schritt — auf dem eigenen Host, kein neues Netzziel. Nicht
  vorher bauen.

### 2.6 Höhen

Das Modell hat kein Höhengitter (CLAUDE.md). Die Trails tragen Höhen aus
Aufzeichnungen, die Wege tragen nichts. Zwei Kandidaten, beide aus dem
Copernicus-DEM GLO-90 (offen, ohne Konto, in CI lesbar — geprüft):

- **A — ein Gitter-Asset wie in PilzBuddy** (`elevation_grid.py`: 250-m-
  Waben, 20-m-Stufen, ~3,4 MB für DACH im APK). Offline, ohne neues
  Netzziel, sofort da. Risiko: Auf einer Forststraße in Kehren liegt die
  halbe Steigung in EINER Wabe; die Summe der Höhenmeter über viele
  Waben stimmt grob, die Kante einzeln nicht. Für ein Budget („etwa 800
  hm") reicht ±10 %; ob es das hält, ist Messfrage M3.
- **B — Höhenkacheln je Bereich** vom eigenen Host (1 Byte je 90-m-
  Zelle, ~3 KB je z13-Kachel gezippt), geladen mit dem Bereich wie die
  Orte-Zellen. Genauer, ein zweiter Dateityp, kein neues Netzziel.

Entschieden (Betreiber, 2026-10-01): **A zuerst, „vielleicht reicht es
fürs Routing"; genauer wie bei Locus, wenn nicht.** Locus rechnet mit
SRTM-Höhen in 3 Bogensekunden (~90 m) — das ist genau die Auflösung
von B, also der Weg, der dann offensteht.

**Gemessen am selben Tag (M3, Tirol-Hälfte, `docs/routing-messung.md`):
A reicht nicht.** Entlang der 168 offiziellen Trails mit Abstiegsangabe
trifft das DEM direkt (90 m) die Zahl der Quelle mit 5 % Medianfehler
und 67 % innerhalb ±10 %; das simulierte Gitter A (250-m-Waben, 20-m-
Stufen) liegt bei 42 % Medianfehler und überschätzt den Abstieg um ein
Viertel (Median 1,25) — die Stufen erzeugen entlang einer Linie Treppen,
die die Hysterese nicht wegbekommt. **Gebaut wird B**: Höhenkacheln je
Bereich vom eigenen Host. Die Höhe einer
Kante wird nicht an den Enden, sondern alle 50 m entlang der Linie
abgetastet und mit einer Hysterese von 10 m zu Anstieg/Abstieg summiert
(die 3 m der Trail-Höhen gelten für aufgezeichnete Höhen, nicht für ein
Gitter). **Seit 0.108.4 zählt dazu der Rest bis zum Ende der Kante**
(`edgeClimb`/`edge_climb`), so dass Anstieg minus Abstieg der
Höhenunterschied der Kante ist: Gemessen (M3) war die Hysterese über
ganze Trail-Linien; je Kante angewandt verschluckte sie jede Kante unter
10 m, und eine Route aus kurzen Kanten zwischen Kreuzungen stieg „0 hm"
neben einem Profil mit deutlichem Anstieg (Feldbericht 0.108.2). Die Trailkanten behalten ihre aufgezeichneten Höhen.

**Gebaut (Schritt 2, seit 0.69.0)** — und nicht als „1 Byte je Zelle",
das war die Schätzung: Ein Byte hielte in einer Alpenkachel mit 2 000 m
Relief nur 8-m-Stufen, also genau die Treppen, an denen A gescheitert
ist. Das Format (`tool/height_tiles.py`, Leser
`lib/features/offline_areas/height_tiles.dart`, Byte für Byte gegen
dieselben Konstanten geprüft):

- **Je z13-Kachel ein 49 × 49-Raster** in ganzen Metern (int16), bei den
  Kachelbrüchen i/48 — die Ränder eingeschlossen, Nachbarkacheln teilen
  ihre Randzeile, die bilineare Ablesung ist über die Grenze stetig.
  Das sind ~70 m zwischen den Proben bei 47° N; das DEM hat 90 m.
- **Delta-kodiert, dann gzip**; NODATA (−32768), wo kein DEM ist. **EIN
  PMTiles-Archiv** `heights-<build>.pmtiles` auf dem Kartenhost mit
  Manifest `heights.json`, gelesen über denselben Range-Weg wie die
  Karte — kein neues Netzziel, und 98 640 Kacheln als ein Objekt statt
  als 98 640 (die Orte sind je Zelle eine Datei, weil sie je Zelle
  geladen werden; Höhen kommen nur mit einem Bereich).
- **Gemessen** (2026-10-01, je eine 1°-Zelle): Alpen (Innsbruck) 2 420
  B je Kachel im Mittel, Flachland (Berlin) 1 361 B; ganz DACH also
  rund 180–240 MB auf dem Host. Ein Bereich „entlang meiner Trails"
  mit 300 z13-Kacheln trägt ~0,7 MB Höhen neben einigen Dutzend MB
  Karte. Der Bau ist CI-Sache (`height-data.yml`, numpy, rund 140
  DEM-Zellen à 5 MB; die Abtastung einer Zelle dauert 2–8 s).
- **Ein Bereich holt seine Höhenkacheln beim Speichern** (zweites
  Archiv neben dem Kartenarchiv, `StoredArea.heightTiles`); Bereiche von
  vor 0.69.0 bekommen sie über „Aktualisieren", und die Liste sagt es
  („Höhendaten verfügbar"). Ohne Höhen-Manifest kommt der Bereich ohne
  Höhen — das ist kein Fehler.
- **Sichtbar wird davon noch nichts**: Die Höhen braucht erst der Graph
  (Schritt 3). Deshalb gibt es dafür keinen Eintrag in „Entdecken";
  der kommt mit dem Planer.
- **Zweite Verwendung seit 0.79.0 (#186)**: das Höhenprofil eines Trails
  ohne aufgezeichnete Höhen, der GPX-Export dazu und die Prüfung der
  Datei-Höhen beim Import (`terrain_heights.dart`, `konzept-trails.md`
  Abschnitt 3). Vom Host über denselben Sitzungsspeicher wie die
  Planung (`OnlineHeights` in `online_fill.dart`), aber für jede
  Kachel — nicht nur für die, deren Wege nachgeladen wurden.

### 2.7 Daten und Offline

- **Der Graph entsteht aus gespeicherten Bereichen**, z13, Ebene
  `roads`, lesbar über denselben Weg wie `loadRoads`. Keine Kachel, kein
  Weg. **Geändert in 0.74.0** (Feldbericht: „teils hat es nicht
  funktioniert ohne sichtbaren Grund"): Bis dahin hieß `partial` „nicht
  planbar" — aber der Rahmen ist ein RECHTECK um Start und Trails, und
  ein Bereich „Entlang meiner Trails" (Kacheln in 1 km um die Trails)
  füllt ihn nie. Der Planer verweigerte damit fast immer, obwohl jeder
  Weg zwischen Start und Trails bekannt war. Jetzt plant die Suche über
  die gefundenen Kacheln (`planning_graph.dart`), und das Blatt sagt
  „Gerechnet über x von y Kacheln — ein Weg außerhalb deiner Bereiche
  kann kürzer sein". Ein halber Plan ist das nicht: Jede Linie liegt
  auf bekannten Wegen; nur ihre Optimalität ist auf den Bestand
  beschränkt. Ohne eine einzige Kachel bleibt es bei „kein Plan".
- **Mit Empfang kommen die fehlenden Kacheln vom Host** (seit 0.78.0,
  #187, `online_fill.dart`; Betreiber, 2026-10-01: „wenn ich online bin,
  kann er doch mit mehr Kacheln rechnen?"). Aus DEMSELBEN Archiv, aus
  dem die Bereiche geschnitten sind (`dach-<build>.pmtiles`, Ebene
  `roads`), dazu je Kachel die Höhenkachel aus `heights-<build>.pmtiles`
  — per Range-Anfrage wie beim Speichern eines Bereichs, also kein neues
  Netzziel. Fünf Regeln:
  - **Die letzte Quelle**: gefragt wird nur, was kein Bereich hat, die
    Kacheln nächst der Mitte des Rahmens zuerst, höchstens
    `kOnlineFillMaxTiles` (75) je Planung — jede Kachel ist eine
    R2-Class-B-Operation (#55), mit Höhen höchstens 150 Anfragen. Höhen
    nur für die nachgeladenen Kacheln; einem Bereich ohne Höhen (vor
    0.69.0) reicht das hier nichts nach.
  - **Behalten auf dem Gerät** (#478, seit 0.159.0; bis 0.158 nur für
    die Sitzung): Was kam, geht mit seinem Bau in den Kachelspeicher der
    Region, gehalten vom unsichtbaren Bereich „Unterwegs geladen"
    (`kept_tiles.dart`, `lib/features/offline_areas/CLAUDE.md`).
    Aktualisiert beim Nutzen (eine behaltene Kachel aus älterem Bau holt
    die nächste Planung mit Empfang neu, nur sie), verdrängt nach letzter
    Nutzung über 50 MB je Region, nie mit „Aktualisieren" der Region.
    Schritt 2 des Issues (Umkreis um Orte, an denen man war) erst nach
    Messung (`graph.online` je Planung).
  - **Ein Netzfehler beendet das Nachladen, nicht die Planung**: Jeder
    Schritt hat 10 s Frist; was bis dahin da ist, wird gerechnet, und
    das Blatt nennt den Grund für den Rest (Grenze, Abbruch, außerhalb
    der Karte — `planningCoverageNote`, EINE Fassung für Runde und Weg).
  - **Ohne Empfang ändert sich nichts** (`noConnectivityProvider`), und
    ohne Manifest auch nicht.
  - **Abschaltbar**: „Fehlende Wege online ergänzen" in den Parametern
    des Planers (`LoopPrefs.fillOnline`, Vorgabe an, gerätelokal), gilt
    auch für den Weg zum Trail — so lässt sich die Offline-Lage zu Hause
    prüfen.
- **Die Trails des Netzes liegen auf dem Graphen** (seit 0.74.0,
  `trail_overlay.dart`, #174/#185). Eine Kante, deren Proben zu ≥ 0,8 im
  15-m-Korridor eines sichtbaren Trails liegen (die Schwellen des
  Abgleichs), trägt dessen Richtung: Eine **Abfahrt** ist gegen ihre
  Richtung gesperrt (Feldbericht: „man sollte nie rückwärts über einen
  Trail fahren"), außer der Trail ist **„in beide Richtungen fahrbar"**
  (Patch 016, `trail_details.two_way`; gilt die eigene Angabe, sonst die
  Mehrheit der sichtbaren Beiträge, bei Gleichstand nein). Ein
  **Uphill-Trail** (Uphill unter den angezeigten Merkmalen) ist ein
  Verbinder in seiner Richtung, eine **Verbindung** einer in beide; ein
  Verbinder kostet Zeit × 0,6 statt Zeit × Aufschlag der Klasse
  (`kTrailConnectorFactor`, Startwert, nicht gemessen; bis 0.162.x 0,8 —
  Betreiber 2026-11-07: „Transferstrecken noch positiver bewerten") und
  zählt nicht als Wanderweg. **Seit #492 ist jeder Verbinder eine eigene
  Linie**, auch wo die Karte ihn kennt, mit Höhen aus den Kacheln (sonst
  seinen eigenen, nach Länge geteilt), angeschlossen an beiden Enden und
  überall, wo er einen Weg kreuzt, an ihn herankommt, ihn verlässt oder
  den Weg wechselt (Betreiber: „nicht nur Start- und Endpunkte, sondern
  die gesamte Linie"). Bis dahin nur, wenn 80 % von ihm neben keinem Weg
  lagen, und nur zwischen den Enden: Eine Lücke im Weg darunter machte
  ihn unfahrbar. **Lücken kosten** (#492): Ein Trail-Ende ist ein
  eigener Knoten mit je einer Lückenkante zum nächsten Punkt der bis zu
  vier nächsten Wege in 30 m (sonst zum nächsten in 200 m); eine Lücke
  zählt geschoben (1 m/s) in die Zeit und über 5 m mit 10 s je Meter in
  die Kosten (Betreiber: „da kann auch mal komplett nichts sein, Dornen
  oder Fels"). Bis dahin nahm das Ende den nächsten KNOTEN in 30 m, auch
  wenn der Transferweg 2 m daneben lag, und der Sprung kostete nichts.
  Uphill-Trails und Verbinder stehen deshalb nicht mehr im Pool der
  Abfahrten. Mehrfach befahren darf man Verbinder wie jeden Weg —
  Verbindungen wurden nie bestraft, nur eine zweite ABFAHRT bringt
  weniger (3). Gesperrte und zerstörte Trails sperren seit #434 ihre
  Kanten in beide Richtungen (2.4); bis dahin fielen gesperrte Verbinder
  nur weg, und gesperrte Abfahrten behielten ihre Richtung.
- **Gebaut wird je Planung** für den Rahmen Start ± Reichweite
  (Reichweite = Zeitbudget × 15 km/h / 2, höchstens 25 km) und für die
  Sitzung gemerkt (Schlüssel: Bereichs-Builds + Rahmen). Ein
  20-km-Rahmen sind rund 70 Kacheln und schätzungsweise 20 000
  Wegekanten — das baut ein Telefon in unter einer Sekunde (Messfrage
  M5). Gebaut wird seit 0.131.1 im Isolate des Planers, mit Grenze
  (10.6; bis dahin im UI-Isolate); GERECHNET wird die Runde seit 0.80.1
  in einem dauerhaften Rechen-Isolate — bis 0.131.0 bekam er den
  fertigen Graphen einmal geschickt, seither baut er ihn selbst aus den
  Kachel-Bytes (#188, #356 PR 8, gemessen in `docs/routing-messung.md`:
  an Ort und Stelle stand die Oberfläche bei 60 Trails 2,4 s, im Isolate
  einmal ~0,3 s für das Senden des Graphen — bei 62 600 Kanten 1,8 s —,
  seit dem Bau drüben ~25 ms für das Senden der Bytes, danach 11–31 ms
  Pause je Rechnung). Seit 0.80.2 behält der
  Isolate die Suchen je Trail-Ende für die nächste Rechnung auf
  demselben Graphen (`LoopSearchCache`): Abwählen, Pflicht, Höhen- und
  Wanderweg-Budget rechnen in Millisekunden; ein anderes Profil, ein
  anderes Zeitbudget oder ein neuer Start suchen neu. Die Trail-Enden
  im Rahmen werden beim Laden angeheftet, ein dazugewählter Trail aus
  dem Rahmen braucht deshalb weder neues Laden noch neue Suchen.
- **Seit 0.136.0 aus vorgebackenen Stücken** (#380, Abschnitt 11): Je
  z13-Kachel backt der Rechen-Isolate EINMAL das Stück des Graphen und
  legt es in den Kachelspeicher der Region; jede weitere Planung in
  denselben Kacheln liest nur noch die Stücke und setzt sie zusammen —
  auch nach einem Neustart und in einem anderen Rahmen.
  Vorgebackene Stücke je Kachel, aus denen der Planer nur noch
  zusammensetzt, plant Abschnitt 11 (#380, Entwurf).
- **Knoten — drei Regeln, gemessen (M1, `docs/routing-messung.md`)**:
  Jede Kachel wird auf ihren Rahmen zugeschnitten (der Puffer legte
  Wege doppelt). Zwei Linien teilen einen Knoten, wenn ihre Punkte auf
  dieselbe Kachelkoordinate fallen. Dann wird jedes tote Ende innerhalb
  von **2 m** an den nächsten anderen Weg gebunden — auch mitten in
  ein Segment, das ist der T-Knoten, den die Vereinfachung aus dem
  durchgehenden Weg entfernt hat — und jede **Kreuzung ohne
  gemeinsamen Knoten geteilt**, sofern beide Wege auf derselben Ebene
  liegen (`is_bridge`/`is_tunnel` aus den Kacheln). Ohne die beiden
  Reparaturen hält die größte Komponente 50–80 % der Kantenlänge, mit
  ihnen 95–98 %, und 93–100 % der Trail-Enden hängen an ihr. 10 m
  statt 2 m bringen nichts mehr.
- **Trail-Enden** werden an den nächsten Wegeknoten innerhalb von 30 m
  geheftet (die GPS-Unschärfe des Trailanfangs); liegt keiner da, wird
  der nächste Wegepunkt im Umkreis als Knoten eingefügt. Seit #394
  springen sie wie gesetzte Punkte (unten) bis 200 m auf den nächsten
  Weg: Ein Trailkopf mitten im Wald fiel vorher aus der Planung
  („Anfang oder Ende liegt an keinem Weg"), Feldbericht 0.133.3: „Ein
  Hinweis ist ok, aber kein Abbruch." Das Ergebnis nennt den Trail und
  den Abstand, die Linie springt dort vom Weg zum Trail. Die geteilte
  Kante gibt dabei Höhen (anteilig nach Länge), Trail und Sperre an
  BEIDE Hälften weiter — bis 0.73.0 verlor die zweite Hälfte ihre
  Höhen, und das Blatt sagte „nicht alle Wege haben Höhen", auch wenn
  alle da waren. Ein Trail ohne
  Anschluss an beiden Enden ist für den Planer „nicht erreichbar" und
  steht so im Blatt.
- **Gesetzte Punkte** — getippter Start, Ziel, vorab gesetzte
  Zwischenpunkte des Planers, auch der Standort als Start — springen
  weiter, bis 200 m auf den nächsten Weg (`kGraphSnapM`, #374): Ein
  Finger ist bei normalem Zoom leicht 30 m daneben, auf dem Pixel traf
  der Start erst bei hohem Zoom eine Straße. Liegen sie mehr als 30 m
  daneben, sagt es das Ergebnis („Start auf den nächsten Weg gelegt,
  120 m daneben"), und die Nadel springt mit; erst über 200 m bleibt
  der Fehler. Die gezogenen Gummipunkte (Abschnitt 4) bleiben bei
  30 m — die legt der Finger auf die Linie, und ein Griff, der still
  150 m daneben stünde, verwirrte.
- **Kein Netzziel, keine Berechtigung.** Alles kommt von Hosts, die
  die Datenschutzerklärung schon nennt, oder liegt im APK.

## 3. Algorithmus

1. **Aufstiege zwischen allen Trail-Enden** („Zum Trailkopf" ist der
   Sonderfall mit einem Ziel): Dijkstra von jedem Trail-Ende und vom
   Start, begrenzt durch das Budget (abgebrochen, sobald die Kosten das
   Budget übersteigen). Bei N Trails im Rahmen sind das 2N + 1 Läufe auf
   20 000 Kanten — Sekundenbruchteile. Ein A* mit Luftlinien-Heuristik
   für die Einzelanfrage „zum Trailkopf".
2. **Verkettung** (Orienteering-Problem, NP-schwer, hier klein):
   greedy einfügen nach „Trail-Meter je Kostenzuwachs", dann lokale
   Suche (Tausch, Entfernen und Einfügen) mit festem Zeitdeckel
   (300 ms). „Diese will ich heute" (Pflicht-Trails) werden zuerst
   eingefügt und nie entfernt.
   **Gebaut (0.72.0) mit zwei Festlegungen, die hier fehlten:** Das Maß
   im greedy Schritt ist Trail-Meter je ZEITzuwachs, nicht je
   Kostenzuwachs — die Zeit ist das Budget, die Kosten sind nur die
   Wahl des Wegs. Und das Budget „höchstens Wanderweg" ist keine
   Nachprüfung: Die günstigste Verbindung läuft oft über den
   Wanderweg (Faktor 1,4 auf 8 km/h schlägt 15 km/h auf dem dreimal
   längeren Forstweg); überschreitet die Runde das Budget, bekommt die
   Verbindung mit dem meisten Wanderweg ihre Fassung OHNE Wanderweg,
   Fußweg und Stufen (zweiter Dijkstra je Startknoten, `allow`), bis es
   passt — erst wenn keine Fassung mehr da ist, scheitert der Trail am
   Budget. Ohne die Regel ließ „kein Wanderweg" einen Trail aus, zu dem
   drei Seiten Forstweg führten (im Test gefunden).
3. **Zielfunktion**: zuerst mehr **Trail-Meter** (Länge der gefahrenen
   Trails — nicht Anzahl, sonst gewinnen drei kurze gegen einen langen),
   bei Gleichstand weniger Aufstiegs-Höhenmeter, dann weniger
   verschenkte Höhe. Alles unter den drei Budgets aus 2.3.
   **Ein Trail zweimal ist sehr teuer** (Betreiber, 2026-10-01): Die
   zweite Abfahrt bringt keine Trail-Meter — außer der Trail trägt eine
   Bewertung von 4 oder 5 Sternen (Median, wie angezeigt), dann noch
   30 %. Zeit und Aufstieg kostet sie voll. Ein Trail steht höchstens
   zweimal in einer Runde. So fällt ein zweiter Durchgang nur dort an,
   wo sonst nur Forstweg bergab bliebe, und bevorzugt auf dem Trail,
   den die Buddys mögen.
4. **Ergebnis**: Linie mit Abschnitten (Aufstieg nach Klasse, Trail),
   Summen (Länge, hm bergauf, hm Trail bergab, Zeit, Wanderweg-km,
   verschenkte hm), Liste der Trails in Reihenfolge, die Trails, die
   NICHT hineingepasst haben und warum (zu weit, Budget, nicht
   erreichbar).

Alles pur in Dart (`lib/features/routing/`: `road_graph.dart`,
`route_profile.dart`, `route_search.dart`, `loop_planner.dart`), ohne
Widgets, geprüft mit erzeugten Kacheln wie `road_index_test`. Das
Python-Werkzeug `tool/route_measure.py` ist die Referenz für die
Messung und spiegelt Kostentabelle und Zeitmodell; wie bei
`trail_match.py` kommen Werkzeug und Dart bei Änderungen im SELBEN PR.

## 4. Oberfläche

*Ab #356 gibt es EINEN Planer (Abschnitt 10): Das Ziel-Blatt des
Trail-Blatts, „Route bis hier" und das Navi-Symbol gehen in ihm auf.
Was hier steht, ist der Stand bis dahin; jeder PR aus #356 zieht es
nach. Seit 0.172.0 (#516) gilt für die Bearbeitungsansicht 12.6/12.7 —
Kopf mit Start und Ziel, Leiste mit Wort, Auswahlzeile mit einem
Knopf.*

*Geplant (#516, Abschnitt 12): ein Einstieg mit Vorschlag vor der Leiste,
Start und Ziel als zwei Zeilen im Kopf, die Zeit als Orientierung. Bis
die Schritte aus 12.9 gebaut sind, gilt, was hier steht.*

- **Die Blätter sind kein Modal** (seit 0.74.0, `map_panel.dart`;
  Feldbericht: „der erstellte Track war nicht wirklich sichtbar. Man
  musste das Planungsfenster nach unten ziehen, aber das beendet dann
  gleichzeitig die Routenplanung"). Ein Persistent Bottom Sheet am
  Scaffold der Karte: Die Karte darüber bleibt bedienbar, Runterziehen
  verkleinert bis auf den Kopf (`shouldCloseOnMinExtent: false` — sonst
  schließt das Scaffold es unten), geschlossen wird mit X oder Zurück.
  Beim Ergebnis klappt das Blatt auf ein Drittel ein, und die Karte
  passt die Route in die Fläche DARÜBER ein (`cameraToFit(bottomInset:)`,
  höchstens 55 % der Höhe gelten als verdeckt). Was die Planung aufhält,
  steht oben im Blatt; ein Fehler beim Rechnen ist ein Satz und ein
  Fehlerbericht, nie ein Kreisel, der stehen bleibt.
- **Trail-Blatt**: „Zum Trailkopf" neben „Anfahrt" (#151). Ergebnis
  als Vorschau auf der Karte (dieselbe Strecke wie das Zerlege-Blatt:
  Fahrt blass, Aufstieg nach Klasse), darunter die Summen und der
  Satz zum Wanderweg. „Als Fahrt speichern" (geplant) und „Als GPX".
  **Seit 0.74.0 „Direkt" oder „Spaßig"** (#176): Spaßig ist der Planer
  mit Ziel (`planLoop(end:)`, der Ziel-Trail selbst nicht im Pool) im
  Budget 1,6 × die direkte Zeit (mindestens + 20 min) und 1,5 × deren
  Höhenmeter (mindestens + 200) — Startwerte. In Frage kommen die
  Trails in einem Korridor um die Linie Start–Ziel (Umweg über ein Ende
  höchstens 6 km, die 30 mit dem kleinsten zuerst; seit 0.155.2, #468 —
  vorher nur in 12 km um den Start, die zweite Hälfte einer langen Route
  blieb leer). Passt kein Trail, steht der direkte Weg da, mit Satz. Dasselbe Blatt nimmt auch einen Punkt
  als Ziel („Route bis hier", #177). **Seit 0.127.0 dazu „Bequem"**
  (#329, Stil in 2.4): der direkte Weg mit den Kosten des Stils, ein
  Satz darunter sagt, was er bevorzugt.
- **Das Navi-Symbol an jedem Trail** (#176, Liste und Schnellkarte,
  `navigate_choice.dart`): Navi-App, direkt, spaßig oder (seit 0.127.0)
  bequem; „Als Standard
  merken" (`Settings.navDefault`), ein langer Druck fragt wieder.
- **Langer Druck auf die Karte** (#177): eine Nadel und das Menü „Route
  ab hier" (der Planer mit diesem Start), „Route bis hier" (das Blatt
  mit dem Punkt als Ziel), „Mit der Navi-App hierher".
- **Auswählen statt öffnen** (#178): Ein Tipp auf einen Trail hebt ihn
  hervor und zeigt die Schnellkarte; ein Tipp auf sie oder ein zweiter
  auf den Trail öffnet das Blatt. Im Planer wählt ein Tipp auf einen
  Trail ihn an oder ab, die gewählten leuchten.
- **Planer-Blatt** über einen EIGENEN Knopf (Betreiber: nicht der
  Idee-Knopf, der bleibt Feedback) — **gebaut in 0.72.0** auf der Karte,
  zwischen „Ebenen" und „Meine Position" (die Knopfspalte trägt ihn
  auch auf 360 × 740, `map_shell_test`). Drei Stufen, eine nach der
  anderen: Regler (Start: Standort oder auf der Karte getippt — das
  Blatt schließt sich, der nächste Tipp auf die Karte ist der Start, das
  Blatt kommt wieder; Profil; die drei Regler aus 2.3; „Start ist auch
  Ziel", sonst endet die Runde am letzten Trail), dann der Pool (alle
  sichtbaren Trails, deren beide Enden höchstens 12 km vom Start liegen
  — `kLoopReachM`; weiter entfernte werden nur gezählt; gemeldete stehen
  abseits und abgewählt, Entscheidung 8.8; Stern = Pflicht), dann das
  Ergebnis wie oben, dazu die ausgelassenen Trails mit Grund (zu weit,
  kein Weg am Ende, nicht erreichbar, Budget). Der Fix kommt erst beim
  Schritt zum Pool, nicht beim Öffnen. Ohne Bereich: ein Satz, der den
  Ebenen-Knopf nennt. Ein Zielpunkt ungleich Start kam mit 0.123.0
  (#331): drei Wahlen statt des Schalters — Runde, letzter Trail, Zum
  Ziel —, das Ziel ein Tipp auf die Karte wie der Start, mit eigenem
  Knopf in der Leiste. Was nicht am Start endet, heißt „Route". Seit
  0.124.0 ist auch ein Trailkopf Start oder Ziel: „Start im Planer" /
  „Ziel im Planer" im Trail-Blatt öffnen den Planer damit; als Start ist
  der Trail gewählt, als Ziel steht der Modus auf „Zum Ziel". Seit
  0.125.0 ebenso ein Ort der Ebene „Orte" aus seinem Blatt; ein Tipp auf
  einen Ort, während der Planer auf Start oder Ziel wartet, nimmt die
  Lage des Ortes. Seit 0.126.0 gibt es Zwischenpunkte VOR dem Planen
  (Knopf in der Leiste oder „Zwischenpunkt im Planer" im Ort-Blatt): Halte
  ohne Länge, die vor den Pflicht-Trails und auch über die Budgets hinaus
  in die Fahrt kommen; die Reihenfolge wählt der Planer (Betreiber,
  2026-10-16). Seit #395 reichen Zwischenpunkte allein, ohne Trail und
  ohne Ziel: Runde zurück zum Start oder Ende am letzten Punkt, ohne
  Budget wie die Route von A nach B — und damit auch navigierbar. Die Gummipunkte auf der fertigen Linie (4.6) bleiben davon
  unberührt.
  **Seit 0.74.0 kein Blatt mit Stufen mehr, sondern ein Modus mit Leiste
  links** (Betreiber: „zum Planen links ein Menü in der Art wie rechts,
  mit Planer-Optionen"; `loop_tool_rail.dart`, Zustand in
  `loop_planner_controller.dart`). Der Runden-Knopf öffnet und schließt
  ihn, wie der Ebenen-Knopf seine Leiste (beide nie zugleich). Von oben:
  Start (Standort, oder der nächste Tipp auf die Karte), Parameter (das
  Blatt mit Profil, den drei Reglern, „Start ist auch Ziel" und dem
  **Radius der Liste**, 2–30 km, Vorgabe 12), Liste (die wählbaren Trails
  im Radius, „Alle wählen", Stern = Pflicht), Gebiet dazu / weg (mit dem
  Finger umfahren, dieselbe Zeichenfläche wie bei den Bereichen; ein
  Trail zählt, wenn die Mehrheit seiner Punkte drin liegt), Auswahl
  leeren, Rechnen (mit der Zahl der gewählten Trails), Schließen. **Der
  wichtigste Weg ist die Karte selbst: ein Tipp auf einen Trail wählt ihn
  an (er leuchtet), ein zweiter ab.** Ab Werk ist nichts gewählt — die
  Runde besteht aus dem, was der Fahrer will, nicht aus allem im Umkreis.
  Der Radius begrenzt nur die Liste; was angetippt ist, gehört dazu.
  Uphill-Trails und Verbinder sind nicht wählbar (die Karte sagt es),
  wartende auch nicht. Das Ergebnis kommt als Blatt von unten (kein
  Modal); zu heißt Ergebnis weg, Leiste und Auswahl bleiben. Zurück geht
  stufenweise: Start-Tipp, Zeichnen, Planer.
  *Seit 0.172.0 (#516, 12.6/12.7):* Die Leiste trägt nur noch Punkt,
  Gebiet (ein Werkzeug, darunter der Umschalter dazu/weg, solange es
  scharf ist) und Liste, je mit Wort. Start, Ziel, Budget mit „Anpassen"
  und das X stehen im Kopf oben, Zahl, „Leeren" und „Runde rechnen" /
  „Route rechnen" in der Auswahlzeile unten; „Anpassen" ist zweistufig
  (Rad, Zeit, Höhenmeter; der Rest unter „Feinheiten"), „Start ist auch
  Ziel" bzw. „Ende der Fahrt" gibt es dort nicht mehr — das Ende ist die
  Zeile „Ziel".
- **Zwischenpunkte zum Ziehen** (#234, seit 0.93.0; Feldbericht 0.82.2:
  „Gummipunkte, die man ziehen kann, um die Wegführung manuell zu
  tunen"): In jedem Ergebnis — Runde, „Zum Trailkopf"/„Route hierher",
  direkt oder spaßig — setzt ein Tipp auf eine VERBINDUNG (nicht auf
  einen Trail) dort einen Punkt; Ziehen verschiebt ihn, ein Tipp auf ihn
  nimmt ihn weg (mit Rückgängig). Ein Punkt gehört zu einem Teilstück
  zwischen zwei festen Halten (Start, Trail-Ende, Trail-Anfang, Ziel)
  und liegt darin in Fahrtrichtung. Gerechnet wird je Abschnitt A*,
  Punkt für Punkt (`pathThrough`). **Bei der Runde steht die Folge der
  Trails dann fest** (`LoopTune`): Die Optimierung aus Abschnitt 3 läuft
  nicht mehr, nur die Teilstücke folgen den Punkten; Budgets prüft
  niemand, das Blatt sagt, wenn die Runde darüber liegt. „Zurücksetzen"
  rechnet frei, ebenso jede Änderung an Reglern, Auswahl, Profil oder
  Weg. Führt durch einen Punkt kein Weg (30 m ohne Weg, Einbahn, Insel),
  springt er zurück, und die Karte sagt es. Gespeichert und exportiert
  wird die fertige Linie, nicht die Punkte. Liegen zwei Teilstücke auf
  demselben Weg (hin und zurück), trifft der Tipp das zuletzt
  gezeichnete — der Punkt liegt auf beiden. Bewusst nicht: die Linie
  selbst ziehen, ohne vorher zu tippen — das nähme jedem Verschieben der
  Karte, das auf der Route beginnt, die Geste.
- **Gespeicherte Runde** = geplante Fahrt in „Meine Fahrten" (Konzept
  5.2; `Ride.planned`, mit Namen, Punkte ohne Zeit und Höhe, Dauer =
  Schätzung) — **ohne Schere**: Abweichung vom Satz oben. Zerlegt wird,
  was gefahren wurde, und das ist nach dem Fahren eine eigene
  Aufzeichnung; die geplante Linie zu zerlegen hieße, Trails zu
  belegen, die niemand gefahren ist. Auch der Weg „Zum Trailkopf" lässt
  sich so ablegen.
- Highlight-Eintrag und Vorführung je Schritt (PR-Vorlage). Die
  Kurzanleitung hat SECHS Abschnitte als Obergrenze (Onboarding 3.1),
  deshalb kein eigener Abschnitt „Runde planen": ein Satz im Abschnitt
  „Fahrt aufzeichnen und zerlegen".

## 5. Umsetzung in Schritten (je ein PR)

| Schritt | Inhalt | Issue | Bump |
|---|---|---|---|
| 0 | dieses Dokument; Konzept 9 und 11 nachziehen | #35 | — |
| 1 | `tool/route_measure.py` + `route-measure.yml`: Graph aus Kacheln, DEM, A*, Messung an Tirol (CI) und an den eigenen Fahrten (lokal), Bericht `docs/routing-messung.md` | #35 | — |
| 2 | Höhen: Höhenkacheln je Bereich vom eigenen Host (B — A ist in M3 durchgefallen), gebaut von `height-data.yml` als EIN Archiv, geladen mit dem Bereich — **gebaut, 0.69.0** (2.6) | #158/2 | feat |
| 3 | `road_graph.dart`, `route_profile.dart`, `route_search.dart`, Tests mit erzeugten Kacheln; Profil-Einstellung Bio/E — **gebaut, 0.70.0** (`lib/features/routing/`; `Ride.profile` seither im Dateikopf) | #158/3 | feat |
| 4 | „Zum Trailkopf" im Trail-Blatt, Vorschau, GPX — **gebaut, 0.71.0** (`trail_head_route.dart` pur, `trail_head_sheet.dart`; Start ist der eigene Standort — der getippte Punkt und „Als Fahrt speichern" kommen mit Schritt 5, weil beides die geplante Fahrt in „Meine Fahrten" braucht) | #158/4 | feat |
| 5 | `loop_planner.dart`, Planer-Blatt, Pool, Pflicht-Trails — **gebaut, 0.72.0** (`loop_planner.dart` pur, `loop_planner_sheet.dart`, `loop_planner_providers.dart`; geplante Fahrt in „Meine Fahrten", „Als Fahrt speichern" auch bei „Zum Trailkopf") | #158/5 | feat |
| 6 | Kalibrierung aus eigenen Fahrten, je Profil (Steigrate je Klasse, Flachgeschwindigkeit), im Profil sichtbar („Bio-Bike: 520 hm/h aus 14 Fahrten") und zurücksetzbar; `Ride.profile` kommt mit Schritt 3 — **gebaut, 0.73.0** (`ride_calibration.dart` pur als Spiegel von `ride_sections`/`class_mix_along` im Werkzeug, `ride_calibrator.dart`; auf Knopfdruck unter „Fahrerprofil", Median je Klassengruppe ab drei Aufstiegen, plausible Spanne; die Planer lesen `calibratedRiderProvider`); seit 0.82.0 auch aus Fahrten, die der GPX-Import mit Profil in „Meine Fahrten" übernimmt (#188) | #158 | feat |
| 7 | Rund machen nach dem ersten Feldeinsatz: Blätter ohne Modal und über der Karte eingepasst, Planung über den vorhandenen Teil der Kacheln, Trail-Richtung und Verbinder auf dem Graphen (Patch 016 „in beide Richtungen"), Direkt/Spaßig, Navi-Symbol, langer Druck, Auswählen statt öffnen — **gebaut, 0.74.0** | #174 #176 #177 #178 #185 | feat |
| 8 | Fehlende Wege- und Höhenkacheln mit Empfang vom eigenen Host, gedeckelt, abschaltbar (2.7) — **gebaut, 0.78.0**; seit 0.159.0 auf dem Gerät behalten (#478) | #187 | feat |
| 9 | Navigationsmodus: Folgeansicht (Karte dreht mit, Fortschritt, Abstand, „Zurück zur Route", Bildschirm an), Einstieg aus Ergebnis und „Meine Fahrten" (9.1–9.4) | #232 | feat |
| 10 | Dauerbenachrichtigung mit Fortschritt aus dem Dienst (9.5) | #232 | feat |
| 11 | Bild-im-Bild auf Android (9.6) | #232 | feat |
| 12 | Ein Planer für Runde und Route, Graph im Rechen-Isolate mit Grenze, Abnahme gegen Budgets (10) — zehn PRs | #356 | feat |

Schritt 1 entscheidet, ob 2–5 so gebaut werden oder ob vorher die
Pipeline (2.5, letzter Punkt) dran ist. Schritte 3–5 brauchen keine
anderen Nutzer und laufen parallel zur Abgleich-Arbeit (Fahrplan #156,
Stufe 3).

## 6. Messplan (#35, neu geschnitten)

Die alte Frage „welche Engine?" ist entschieden. Die Messung fragt
jetzt, ob **unsere Daten** die eigene Engine tragen. Fünf Fragen, jede
mit Schwelle — **Stand 2026-10-01: M1 bestanden (mit den drei
Graph-Regeln aus 2.7), M3 entschieden (Weg B), M5 ohne Befund in
Python; M2, M4 und die Kalibrierung an 47 eigenen Fahrten gemessen
(2026-10-02): Forstweg trägt die Aufstiege, Vorgaben und Tabelle
bleiben, M4 verfehlt die Schwelle und misst die falsche Frage**
(`docs/routing-messung.md`):

| | Frage | Daten | Schwelle |
|---|---|---|---|
| M1 | **Zusammenhang**: Teilen Wege an Kreuzungen bei z13 einen Knoten? Wie groß ist die größte Komponente, wie viele Trail-Enden hängen innerhalb von 30 m an ihr? | Tirol: 181 offizielle Trails (öffentlich, CI) + eigene Trails (lokal) | ≥ 90 % der Trail-Enden angeschlossen, größte Komponente ≥ 95 % der Kanten im Rahmen — **bestanden: 95 / 97 / 98 % und 98 / 93 / 100 % in drei Rahmen, nur mit Verbindung ≤ 2 m und Kreuzungsteilung** |
| M2 | **Wegklassen**: Wie oft führen die eigenen Aufstiege über `track`, `path`, Straße? Trägt die Tabelle 2.4 die Praxis? | eigene Fahrten (lokal; Zerlege-Logik kennt die Aufstiegsstücke) | Bericht, keine Schwelle — **Forstweg 36–55 %, Straßen und Wanderwege je um 15 %** |
| M3 | **Höhenfehler**: hm bergauf aus Gitter A gegen GPX-Höhen derselben Linie; je Kante und je Aufstieg | eigene Tracks (lokal), Tirol `up_m`/`down_m` (CI) | Aufstiegssumme ±10 %, sonst Höhenkacheln B — **Gitter A 42 % Medianfehler, DEM direkt 5 %: Weg B** |
| M4 | **Aufstiegstreue**: Vom Fahrtstart zum ersten Trailkopf — findet A* den Weg, den der Betreiber gefahren ist? Länge, hm, Klassenmix gegen die Fahrt | eigene Fahrten (lokal) | ≥ 70 % der Aufstiege „gleich" nach den Abgleich-Schwellen (15 m, 0,8), Rest erklärbar — **1 von 15 gleich; der Plan ist nach dem Modell nie langsamer als die Fahrt (Median 1,27-mal schneller), und kein Kostenaufschlag rückt ihn näher: Die Fahrt ist nicht das Optimum. Bewertet wird im Feld (#188)** |
| M5 | **Laufzeit**: Graph bauen + 2N+1 Dijkstra + Verkettung für einen 20-km-Rahmen | Tirol (CI), auf dem Telefon nach Schritt 3 | < 2 s auf dem Rechner, < 5 s auf dem Telefon — **Python 0,7–6 s je Rahmen (25 000 Wegstücke: Graph ~2 s, 22 Dijkstra 3,7 s); das Telefon misst Schritt 3** |

Dazu die **Kalibrierung** (kein Durchfallen möglich): Steigrate und
Flachgeschwindigkeit je Klasse aus den eigenen Fahrten, als Startwerte
für 2.1.

Zwei Läufe, ein Werkzeug: `python3 tool/route_measure.py tirol` liest
die z13-Kacheln aus dem Host-Archiv (Range, wie `map_tiles.py check`),
die offiziellen Trails aus dem Daten-Branch und das DEM aus dem offenen
Bucket — alles öffentlich, läuft in CI (`route-measure.yml`,
`workflow_dispatch`, Bericht in der Run-Summary). `python3
tool/route_measure.py rides --gpx <Sammlung> --rides <Export>` läuft
beim Betreiber: Fahrten verlassen das Gerät nie, also kommen sie als
GPX-Export (#150) auf seinen Rechner, und der Bericht nennt Kennzahlen,
keine Orte. Der CI-Lauf allein beantwortet M1, M3 (Tirol-Hälfte) und
M5; M2 und M4 nur der lokale.

## 7. Risiken, benannt

- **Die Kacheln sind für Karten gemacht, nicht für Graphen.** M1 war
  die Frage, an der es scheitern konnte — und sie ist bestanden, aber
  nur mit den drei Reparaturen aus 2.7. Ein Graph-Bauer, der sie
  vergisst, bekommt still einen Graphen in tausend Stücken; die
  Dart-Engine braucht dafür denselben Test wie das Werkzeug. Der
  Ausweg für den Belag (2.5) bleibt die eigene Pipeline.
- **Pfad ist nicht gleich Pfad.** Ohne `sac_scale` plant die Engine im
  Zweifel über einen Steig. Der Regler, die Nennung im Ergebnis und die
  Vorgabe 2 km begrenzen den Schaden; der Nutzer sieht die Linie, bevor
  er fährt.
- **Das Zeitmodell ist ohne Kalibrierung grob** (±30 %). Deshalb
  „etwa", deshalb Schritt 6, deshalb das Fenster um die Zeit (12.5;
  bis 0.173.0 eine Reserve von 10 %).
- **Große Pools.** Hundert Trails im Rahmen sind 201 Dijkstra-Läufe;
  die Budget-Grenze hält jeden klein. Über 150 Trails nimmt der Planer
  die nächsten 150 zum Start und sagt es.
- **Der Planer lädt zum Risiko ein** wie jedes Werkzeug, das eine Runde
  vorschlägt. Das Blatt trägt den Sicherheitshinweis (`kSafetyNote`),
  und die Nutzungsbedingungen (Entwurf, Abschnitt 4) gelten.

## 8. Entscheidungen des Betreibers (2026-10-01)

Alle entschieden; die Zahlen dahinter sind Startwerte und bleiben
Vorschläge, bis die Messung oder die eigenen Fahrten andere liefern.

1. **Zwei Profile, Bio-Bike und E-Bike, nebeneinander mit eigenen
   Parametern** („viele haben beides"), Vorgabe Bio-Bike, je Planung
   umschaltbar; die Parameter entweder feste Vorgaben oder aus den
   Fahrten gelernt — gebaut wird: Vorgaben zuerst, Lernen je Profil in
   Schritt 6 (2.1).
2. **Startwerte** aus 2.1–2.3 (Steigraten, Geschwindigkeiten, 3 h,
   800/1 400 hm, 2 km Wanderweg): so.
3. **Wanderwege auch bergab, wenn es Sinn macht** — als teure
   Verbindung, nie als Trail (1, 2.4).
4. **Hauptstraßen nie ausgeschlossen, nur teuer**; `motorway`/`trunk`
   und `access=private` bleiben gesperrt.
5. **Höhen: zuerst das Gitter wie in PilzBuddy**, „vielleicht reicht es
   fürs Routing"; genauer wie bei Locus (90 m, Weg B), wenn die Messung
   M3 es verlangt — sie verlangt es, am selben Tag gemessen (2.6):
   Weg B.
6. **Zielfunktion Trail-Meter** vor Anzahl; **ein Trail zweimal ist
   sehr teuer**, erst recht ohne 4–5 Sterne der Buddys (3).
7. **Eigener Knopf für den Planer**, nicht der Idee-Knopf (4).
8. **Trails mit warnender Meldung** aus dem Pool, einzeln hineinholbar.
9. **BRouter**: nein, keine Hintertür (0).
10. **Reihenfolge**: Schritt 1 (Messung) vor allem anderen; Schritte
    3–5 erst nach dem Bericht — die Regel aus #35.

## 9. Navigationsmodus (#232)

*Feldbericht 0.82.2 (2026-10-04): „einfacher Navigationsbildschirm, der
über anderen Apps überlagert dargestellt werden kann, als auch minimal
in der Statusleiste; die Karte dreht sich, zeigt die eigene Position
und die Wegstrecke." Zugelassen vom Betreiber am 2026-10-05,
einschließlich des schwebenden Fensters (Konzept 13 seither gelockert);
die drei offenen Fragen entschieden am 2026-10-08 (9.7). Dieser
Abschnitt kommt vor dem ersten Code, wie in 1 zugesagt.*

Der Modus ZEIGT eine Route, er führt nicht. Keine Abbiegehinweise,
und bis 2026-11-17 auch keine Sprachausgabe und kein Ton bei einer
Abweichung — seither gibt es die Ansagen als Schalter (9.10), die
Momente sagen, nie eine Richtung. Wer Anweisungen will,
nimmt die GPX-Übergabe an die eigene Navi-App (#150, #151). Was er
kann, ist die Frage beantworten, die man unterwegs stellt: „Bin ich
noch drauf, und wie weit ist es noch?"

### 9.1 Was navigiert wird

Jede Linie, die TrailBuddy selbst geplant hat oder als Fahrt kennt:

- das **Ergebnis im Blatt** — Runde, „Zum Trailkopf", „Route bis hier",
  direkt oder spaßig, auch nach dem Ziehen von Zwischenpunkten;
  Knopf „Navigieren" neben „Als Fahrt speichern",
- eine **geplante Fahrt** in „Meine Fahrten" (`Ride.planned`),
- eine **eigene oder importierte Fahrt** (dieselbe Runde noch einmal).

Ein Trail allein ist keine Route — dorthin führt „Zum Trailkopf", und
auf dem Trail selbst zeigt die Karte ihn ohnehin. Fremde Linien gibt es
nicht (Konzept 12): Navigiert wird, was auf dem Gerät liegt.

### 9.2 Die Folgeansicht

Eine eigene Ansicht über der Karte, kein neuer Bildschirm mit eigener
Karte — dieselbe `MapView`-Fassade, derselbe Stil, dieselben Bereiche
offline.

- **Die Karte dreht mit der Fahrtrichtung**, die eigene Position sitzt
  im unteren Drittel, Zoom 17 als Vorgabe (bis 0.213 16 — Feldbericht
  #676: „zu weit weg"; zwei Finger ändern ihn, die Drehung bleibt).
  Die Drehung gleitet in 0,8 s auf den neuen Kurs, unter 4° dreht sie
  nicht, und solange ein Finger auf der Karte liegt, folgt die Kamera
  nicht (#676: „flüssig"). Die Richtung kommt aus dem GPS-Kurs
  (`Position.heading`), nicht vom Kompass — der Kompass zittert am
  Lenker und braucht ein neues Paket. Unter 2 m/s gilt der letzte Kurs
  weiter (im Stand dreht der GPS-Kurs zufällig); vor dem ersten Kurs
  gilt die Richtung der Linie über 50 m voraus (ein kurzer Anschluss
  zurück an den Weg stellte die Karte sonst auf den Kopf). Ein Knopf
  „Norden" schaltet die Drehung für diese Navigation ab.
- **Die Route** als Band wie in der Vorschau (seit #295: Lime mit Moos-Rand, am Standort 90 %, nach 500 Routenmetern 35 %, statische Pfeile, an Kreuzungen die nächste Durchfahrt oben), der gefahrene Teil dünn und blass.
  Trails auf der Route behalten ihre Farbe (Schwierigkeit, Design 7).
- **Oben die Karte des Abschnitts** (seit 0.114.0, 9.9; bis dahin eine
  Leiste mit drei Zahlen über die ganze Route): die Anfahrt zum nächsten
  Trailkopf in km und hm, der Moment am Trailkopf, der Trail selbst.
  Abseits schlägt alles (Abstand zur Linie in Warnfarbe). Zahlen in
  JetBrains Mono, wie überall. Die geschätzte Restzeit nicht: Das
  Zeitmodell ist ±30 % (7), und eine Uhr, die beim Aufstieg nachgeht,
  liest man als Fehler. Der Rest der ganzen Route steht unten im
  Routenband.
- **Unten** das Routenband (9.9), „Zurück zur Route" (nur abseits, 9.3),
  „Norden", der Bildschirm-Schalter (9.4) und „Fahrt beenden". Solange
  navigiert wird, ist die Karte Vollbild — keine Reiterleiste (Design
  13; „Fahrt beenden" bringt sie zurück). Ohne Aufzeichnung fragt es
  nicht — aus Versehen beendet ist mit einem Tipp wieder an (dieselbe
  Route liegt noch als „zuletzt navigiert" oben in „Meine Fahrten");
  mit Aufzeichnung fragt es, ob nur die Navigation enden soll (9.4).
- **Taps auf die Karte tun in der Folgeansicht nichts.** Die
  Treffer-Prüfung (`map_hit_test.dart`) rechnet ohne Drehung; sie zu
  drehen lohnt erst, wenn jemand unterwegs einen Trail antippen will.
  Bis dahin ist das eine Abweichung, die man sieht, keine Falle.
- **Die Engines.** `MapViewCamera` bekommt eine Drehung (`bearing`),
  MapLibre setzt sie über `moveCamera` (die Regel aus #68 bleibt: Dauer
  > 0 oder gar keine Animation), flutter_map über
  `MapController.rotate`. Außerhalb der Folgeansicht bleibt die Karte
  genordet und `InteractiveFlag.rotate` aus (Notiz „Eigene Position").

### 9.3 Fortschritt und Abstand

- **Wo auf der Route man ist**, rechnet eine pure Funktion
  (`routeProgress`): die Position auf die Linie projiziert, gesucht nur
  in einem Fenster VORAUS vom letzten Stand (800 m), damit eine Runde,
  die denselben Weg hin und zurück nimmt, nicht auf die Rückfahrt
  springt. Erst wenn das Fenster nichts unter 30 m findet, wird die
  ganze Linie gesucht. Rest-km und Rest-hm sind Summen ab dort (hm aus
  den Höhen der Linie, wie im Ergebnis; ohne Höhen nur km).
- **Abseits** heißt mehr als 30 m neben der Linie, zwei Fixe in Folge
  (dieselben 30 m wie „kein Weg" bei den Zwischenpunkten, 4). Dann wird
  der Abstand in Warnfarbe gezeigt, und ein Pfeil am Rand zeigt zum
  nächsten Punkt der Linie voraus. Kein Ton, keine Vibration — in der
  App; die Garmin-Uhr vibriert bei derselben Regel einmal
  (`docs/konzept-garmin.md` 1).
- **„Zurück zur Route"** (Betreiber, 2026-10-08: zeigen plus Knopf,
  kein automatisches Neurechnen): ein A* vom Standort zum nächsten Punkt
  der Linie, der mindestens 200 m voraus liegt — offline, über
  denselben Graphen und dasselbe Profil wie die Planung. Das Stück
  erscheint gestrichelt vor der Route; ist man wieder drauf, fällt es
  weg. Findet sich kein Weg (kein Bereich, kein Empfang), sagt die
  Leiste es in einem Satz.
- **Am Ziel** (unter 30 m vom Ende, oder bei einer Runde der letzte
  Abschnitt erreicht) sagt die Leiste „Angekommen", und die Navigation
  endet nach einer Minute oder mit einem Tipp. Läuft die Aufzeichnung
  mit, läuft sie weiter — beendet wird sie wie immer selbst.

### 9.3a Route umplanen und Route verlassen (#464)

*Feldwunsch 2026-11-05 (0.153.0), Betreiber 2026-11-07: „Rest der Route
ab Standort", Anschluss am nächsten Trailkopf.* Seit 0.157.0. Die
Entscheidung aus 9.7 (kein automatisches Neurechnen) bleibt: Umplanen
ist ein Knopf; von selbst geschieht nur das Verlassen.

- **„Route umplanen"** steht neben „Zurück zur Route", sobald man
  abseits ist (9.3) UND mindestens so weit daneben wie die Schwelle der
  Seite „Navigation" im Profil (Vorgabe 100 m, Wahl 50–500 m). Er bleibt,
  bis man wieder auf der Linie ist — kein Flackern um die Schwelle.
- **Wohin**: zum Kopf des nächsten Trails voraus; ohne Trail voraus
  (Route von A nach B, nach dem letzten Trail, „Zum Trailkopf") zum Ende
  der Linie. Die Trails der Route bleiben alle drin, frei wird nur die
  Anfahrt. Der alte Weg zum Kopf liegt auf demselben Graphen: Ist er ab
  einer Stelle der günstigste, nimmt die Suche ihn dort von selbst wieder
  auf — eine eigene Suche nach dem „besten Anschluss" braucht es nicht.
  Gezogene Zwischenpunkte zwischen Standort und Kopf fallen dabei weg;
  die Navigation kennt nur die Linie. Geht der Weg zum Kopf nicht (Graph
  zu groß, kein Weg), trifft das neue Stück 1 km voraus auf die Linie,
  nie hinter dem Kopf; geht auch das nicht, sagt die Leiste es in einem
  Satz wie bei „Zurück zur Route".
- **Umkehren ist teuer, aber möglich**: zwei Suchen, eine ohne die Kanten,
  die am Standort mehr als 100° gegen den letzten GPS-Kurs führen, eine
  frei; die freie gewinnt nur, wenn sie um mehr als 180 s Kosten
  günstiger ist. Ohne Kurs (noch nie gefahren) gibt es kein „zurück".
- **Die neue Route ersetzt die alte** in der Folgeansicht, im Dienst
  (neue Routen-Datei, 9.5), in „zuletzt navigiert" und auf der Uhr
  (`docs/konzept-garmin.md`: jede neue Linie der Navigation geht
  hinterher) — ohne Ende dazwischen. Gerechnet wird wie „Zurück zur
  Route": im Rechen-Isolate, mit Rad und Stil der Route.
- **Route verlassen**: Ab der zweiten Schwelle (Vorgabe 500 m, Wahl
  200 m–2 km oder nie), zwei Fixe in Folge, endet die Navigation von
  selbst — aber erst, nachdem man einmal auf der Route war (eine Fahrt aus
  „Meine Fahrten" beginnt oft weit vor der Haustür). Die Aufzeichnung
  läuft weiter, eine Leiste sagt es mit „Weiter navigieren" („zuletzt
  navigiert"). Ist die App weggewischt, tut es der Dienst mit derselben
  Regel; die Schwelle steht dafür in der Routen-Datei.

Die Zahlen (100 m, 500 m, 180 s, 100°, 1 km) sind Startwerte wie in 9.7.

### 9.4 Aufzeichnen und Bildschirm

- **Ergebnis und Start in einem** (#517, seit 0.171.0; Konzept-Geräte
  5.2): Das Ergebnis des Planers trägt die Schalter als Chips —
  Aufzeichnen, Uhr, Bildschirm an, mit Erkennung dazu „Handy am Rad /
  in der Tasche" (#491) — und EINEN Knopf „Fahrt starten"; ein zweites
  Blatt gibt es von dort nicht mehr. Alle Chips sind gemerkt
  (`Settings.navRecord`, `navWatch`, `navKeepScreenOn`,
  `ridePhoneInPocket`). Wo kein Ergebnis davor steht („Meine Fahrten",
  „zuletzt navigiert"), fragt das Start-Blatt mit denselben Chips und
  demselben Knopf.
- **Aufzeichnen** (Betreiber, 2026-10-08: Schalter, Vorgabe an; seit
  0.171.0 gemerkt): Dann startet die Navigation
  die Aufzeichnung wie der Knopf auf der Karte — dieselbe Fahrt,
  derselbe Dienst, danach dasselbe Zerlege-Blatt. Ist schon eine
  Aufzeichnung an, gibt es keinen Chip, sie läuft einfach weiter.
- **Ein Ende** (#517, seit 0.171.0): Der Knopf der Folgeansicht heißt
  „Fahrt beenden". Läuft eine Aufzeichnung mit, fragt er: „Fahrt
  beenden" (Navigation und Aufzeichnung, danach das Zerlege-Blatt) oder
  „Nur Navigation beenden" (die Aufzeichnung läuft weiter und endet
  über den Knopf auf der Karte). Ohne Aufzeichnung fragt er nicht.
  Bis 0.170.0 hatten Navigation und Aufzeichnung getrennte Enden, und
  „Beenden" beendete nur die Navigation.
- **Der Stand unterwegs** (#517): Eine Zeile über den Knöpfen sagt, was
  läuft — „Aufnahme · Uhr · Sprünge an" (ohne gelernte Halterung
  „Halterung lernt", in der Tasche „Tasche: nur Sprünge") —, daneben
  „Trail beginnt"/„Trail endet" als Knopf mit Wort (die Fahne der
  Karte, #105). Die Leiste „Trail beginnt …" entfällt in der
  Folgeansicht: Sie läge über „Fahrt beenden", der Knopf sagt es selbst.
- **Bildschirm an** (Betreiber, 2026-10-08: Schalter, Vorgabe an,
  gemerkt in `Settings`): solange die Folgeansicht vorne ist. Android
  über `FLAG_KEEP_SCREEN_ON` am Fenster (ein Methodenkanal, kein
  Paket), im Web über die Screen-Wake-Lock-API, wo der Browser sie hat
  — sonst fehlt der Schalter. Im Bild-im-Bild und mit der App im
  Hintergrund gilt er nicht: Dann ist die Benachrichtigung die Anzeige.

### 9.5 Die Dauerbenachrichtigung

Der Dienst ist der vorhandene (`KeepAliveCoordinator`, Typ `location`,
`lib/features/rides/CLAUDE.md`) — kein zweiter Dienst, keine zweite
Benachrichtigung. Läuft eine Navigation, trägt seine Benachrichtigung
seit 0.116.0 den Abschnitt in zwei Zeilen (9.9): oben „2,4 km · ↑310
hm bis Rosskopf Süd", am Kopf „Am Trailkopf · Rosskopf Süd", auf dem
Trail „Rosskopf Süd · noch 1,8 km · ↓240 hm", ohne Trail „… bis zum
Ziel"; unten die Rampe, „auf der Route" bzw. „120 m neben der Route"
und „Fahrt wird aufgezeichnet", wenn sie mitläuft. Bis 0.115.0 war es
eine Zeile über die ganze Route („Noch 12,4 km · 640 hm · auf der
Route"). Die Texte kommen aus den ARB-Dateien über `serviceL10n()`.
Die Zahlen rechnet der Dienst-Isolate
mit derselben puren Funktion aus seinen eigenen Fixen (Takt 5 s,
`kRideTickInterval`), nicht die App — die kann weggewischt sein. Die
Route bekommt er wie die Bestätigungsziele: als Datei
(`rides/nav_route.json`, per `.part` + `rename`), geschrieben beim
Start, gelöscht beim Beenden. Ein Tipp auf die Benachrichtigung öffnet
die Folgeansicht; ein Knopf „Navigation beenden". Die Rückfrage zum
Trail-Zustand (Bestätigen durch Fahren) bleibt eine eigene Mitteilung
wie heute.

Ohne Aufzeichnung läuft der Dienst für die Navigation allein — Typ
`location`, dieselbe Offenlegung, weiter **kein**
`ACCESS_BACKGROUND_LOCATION`. Im Web gibt es keinen Dienst und keine
Benachrichtigung: Die Folgeansicht läuft, solange der Tab vorne ist.

### 9.6 Bild-im-Bild (Android)

Das „Überlagern" aus dem Feldbericht ist Android Picture-in-Picture,
nicht `SYSTEM_ALERT_WINDOW` — das verlangt eine Sonderfreigabe, die Play
nur eng gewährt; PiP braucht keine.

- **Manifest**: `android:supportsPictureInPicture="true"` an der
  Activity, `configChanges` um `screenSize|smallestScreenSize|
  screenLayout|orientation` (stehen schon). Der Manifest-Test hält es
  fest.
- **Hinein** geht es nur bei laufender Navigation: ab Android 12 über
  `setAutoEnterEnabled` (Wischen nach Hause), darunter über
  `onUserLeaveHint`. Ein Methodenkanal in `MainActivity`, kein Paket —
  es sind drei Aufrufe. Unter Android 8 (API 26) gibt es kein PiP; dann
  ist die Benachrichtigung alles.
- **Was im Fenster steht** (seit 0.138.2, #415): die Folgeansicht ohne
  Knöpfe und ohne Karten oben, mit EIGENER Kamera und unten EINE Zeile.
  Flutter rendert im Fenster dieselbe Activity; die App erfährt über
  den Kanal, dass sie klein ist, und baut die schmale Fassung.
  Seitenverhältnis 3:4 hochkant, auf dem Pixel XL 132 × 176 dp.
  - **Die Karte zeichnet im Fenster weiter**: Android pausiert die
    Activity im Bild-im-Bild und nimmt ihr den Fokus; Flutter hörte
    „inactive", und `maplibre_android` 0.3.5 hält bei jedem Zustand außer
    „resumed" die native Karte an (`MapView.onPause`/`onStop`). Das
    Fenster zeigte dann die eingefrorene Mitte des Vollbilds in voller
    Größe. `MainActivity` meldet Flutter im Fenster deshalb wieder
    „resumed" (`keepResumedInPip` nach `onPause`, Fokusverlust und dem
    Wechsel); geschlossen geht es über `onStop` wie immer nach „paused".
  - **Kamera**: nach dem Kurs gedreht wie groß, Zoom `kNavPipZoom` 14,5
    (das Fenster ist ein Drittel so breit, 1,5 Stufen weniger zeigen
    etwa denselben Boden), die Position im freien Teil über der Zeile
    bei 75 % seiner Höhe (`pipAheadPx`) — voraus dreimal so viel Route
    wie dahinter. Die Höhe kommt vom Fenster (`MediaQuery`), nicht von
    der letzten Kamera: Die meldete gleich nach dem Wechsel noch das
    Vollbild, und Android meldet erst den Modus, dann die Größe — die
    Kamera zieht deshalb nach, sobald sich die Höhe ändert, nicht erst
    beim nächsten Fix (im Stand käme keiner). Groß gilt wieder der Zoom
    von vorher.
  - **Die Zeile** nimmt 28 % der Höhe (`kNavPipBarShare`), die Zahl
    wächst mit dem Fenster: Anfahrt Schild des nächsten Trails und km
    bis zum Kopf (zum Ziel die Zielflagge), auf dem Trail Schild und
    Rest, am Kopf Schild und „LOS", abseits der Pfeil zur Linie
    (derselbe wie groß) und der Abstand mit Warnrand oben, angekommen
    die Flagge; darunter das Band ohne Namen. Keine Namen, keine hm,
    keine Beschriftung — die stehen in der Benachrichtigung (9.8).
  - **Keine Abbiegepfeile**: Auf einem Trail löste jede Kehre einen aus,
    und Kreuzungen kennt der Graph nicht verlässlich. Die gedrehte Karte
    mit dem Band ist das Navigationszeichen. Anderen Apps geht es ähnlich:
    Google Maps zeigt im Fenster einen großen Abbiegepfeil über einer
    Karte, die Tests für zu klein hielten; Androids Leitfaden zu PiP
    verlangt nur den Inhalt, keine Bedienung.
  - **Bis 0.138.1** stand unten der Abschnitt der Folgeansicht im
    Kleinen (Schild, Name, km, ↑hm, Balken; seit 0.116.0, davor drei
    Zahlen), jede Zeile per `FittedBox` geschrumpft, und die Kamera
    behielt Zoom 16 und schob die Mitte ein Sechstel der alten
    Vollbildhöhe voraus — gezeichnet wurde ohnehin nichts davon, weil
    die Karte angehalten war: Das Fenster zeigte ein Stück Karte ohne
    Position und ohne Route (Betreiber 2026-10-29: „komplett
    unbrauchbar").
- **Eine Aktion im Fenster**: „Beenden" als `RemoteAction`. Ein Tipp
  auf das Fenster holt die App zurück, wie bei jedem PiP.
- **„Minimieren"** (seit 0.116.0, Entwurf 1a): ein Knopf in der
  Knopfzeile geht sofort ins Fenster (Kanal-Methode `enter`, dieselben
  Parameter). Es gibt ihn nur, wo das Gerät PiP anbietet (`supported`);
  hat der Nutzer es für die App abgeschaltet, passiert nichts.
- **Play**: Kein neues Recht, aber ein Satz in `docs/play-console.md`
  (Funktionsbeschreibung) und im Datenschutz-Abschnitt zum Standort —
  der Standort bleibt auf dem Gerät, wie bei der Aufzeichnung.

### 9.7 Entscheidungen des Betreibers (2026-10-08)

1. **Aufzeichnen**: Schalter beim Start, Vorgabe an (9.4).
2. **Abseits**: zeigen plus Knopf „Zurück zur Route", kein
   automatisches Neurechnen (9.3). Seit #464 (2026-11-07) dazu ein
   zweiter Knopf „Route umplanen" und das Verlassen der Route von selbst
   (9.3a).
3. **Bildschirm an**: Schalter, Vorgabe an, nur in der Folgeansicht
   (9.4).

Die Zahlen (30 m, zwei Fixe, 800 m Fenster, 200 m voraus, Zoom 17,
2 m/s) sind Startwerte; sie ändert der Feldeinsatz, nicht dieses
Dokument allein.

### 9.8 Umsetzung (gestapelt, je ein PR, Schritte 9–11 in 5)

1. **Folgeansicht** (9.1–9.4), beim Bau in zwei PRs geschnitten:
   - **1a** (0.94.0): `routeProgress` pur mit Tests (Runde hin und
     zurück, abseits, Ziel), Drehung in der Fassade beider Engines,
     Ansicht, Einstieg aus Ergebnis und „Meine Fahrten", Aufzeichnen-
     und Bildschirm-Schalter. Läuft im Web genauso. — ☁️ · 📱 Abnahme
   - **1b** (0.95.0): „Zurück zur Route" (A* zum Punkt 200 m voraus,
     9.3) und „zuletzt navigiert" oben in „Meine Fahrten" (9.2) — nur
     im Speicher, weiter ab dem Stand beim Beenden (nach der Ankunft ab
     Start): Eine Route beginnt oft an der Haustür, und in den
     Einstellungen ginge sie mit in die Sicherung des Geräts. — ☁️ · 📱
2. **Benachrichtigung** (9.5, 0.96.0): Routen-Datei, Rechnung im
   Dienst, Knopf „Navigation beenden"; `keep_alive_test` für Navigation
   ohne Aufzeichnung. Beim Bau dazu: Fahrt und Navigation teilen EINEN
   Fix je Takt, der Takt gilt je Melder (das Ende der Fahrt nahm ihn
   sonst der Navigation); ist die App weggewischt, beendet der Dienst
   die Navigation selbst (Knopf, oder eine Minute nach „Angekommen"),
   und startet die App neu, während er navigiert, geht die Folgeansicht
   ohne Rückfrage ab seinem Stand weiter. — ☁️ · 📱
3. **Bild-im-Bild** (9.6, 0.97.0): Manifest, Kanal, schmale Fassung,
   `play-console.md`; Manifest-Test. Beim Bau dazu: Im Fenster fehlt
   auch die Reiterleiste, und es geht auf die Karte, falls die
   Navigation auf einem anderen Reiter weiterlief; endet die Navigation,
   während die App klein ist, schließt das Fenster
   (`moveTaskToBack`). — ☁️ · 📱

4. **Nach Abschnitten** (9.9, #312, gestapelt): **N1** (0.114.0)
   Abschnitte aus Planer, Trailkopf-Weg und Fahrt, Phasen, die Karten
   Anfahrt / Abseits / Trailkopf / Trail, Routenband, Reiterleiste weg;
   **N2** (0.115.0) „Trail geschafft" am Trail-Ende; **N3** (0.116.0) Bild-im-Bild 3:4 mit
   dem Abschnitt und die zweizeilige Benachrichtigung. — ☁️ · 📱

Jeder Schritt bringt seinen Neuheiten-Eintrag; die Kurzanleitung bekommt
keinen eigenen Abschnitt (Obergrenze sechs, 4), sondern einen Satz bei
„Fahrt aufzeichnen und zerlegen".

### 9.9 Nach Abschnitten (#312)

*Betreiber, 2026-10-13, aus dem Entwurf „Mountainbike-Navigation
optimieren" (`docs/design/navi/`, Design 13): „Was kommt als Nächstes?"
statt „Wie weit noch?" — ein Biker navigiert nicht von A nach B,
sondern von Trail zu Trail. Bergauf zählt, wie weit und wie viele hm es
bis zum nächsten Trailkopf sind und wie steil; bergab zählt der Trail
selbst, die Hinweise der Buddys am Ort, danach die Werte.*

- **Die Abschnitte** einer Route sind ihre Trails mit Lage auf der Linie
  (`NavTrailSection`, `nav_sections.dart`): aus einer **geplanten
  Runde** die Trail-Abschnitte des Planers; beim **Weg zum Trailkopf**
  liegt kein Trail auf der Linie, der Ziel-Trail steht hinter ihrem Ende
  (die Anfahrt zählt bis zum Kopf, am Ende steht „AM TRAILKOPF"); bei
  einer **Fahrt** aus „Meine Fahrten" findet die App die Trails auf der
  Linie über das Netz mit der Korridor-Regel des Zerlege-Blatts
  (`knownTrailSectionsOf`: 15 m, 80 % beidseitig gedeckt). Ohne Trail
  voraus zählt die Anfahrt bis zum Ziel. Was die Karten über den Trail
  sagen (Stufe, Charakter, bestätigter Zustand, der jüngste sichtbare
  Hinweis, ↓hm), kommt aus dem Netz zum Start der Navigation — nie
  nachgeladen unterwegs.
- **Die Phasen** (`navPhaseOf`, pur): **Anfahrt** bis zum nächsten
  Trailkopf — km, hm bergauf bis dorthin (dasselbe Profil wie 9.3), die
  erste Rampe ab 12 % voraus und die Wege der Anfahrt; **am Trailkopf**
  von 100 m davor bis 30 m dahinter, solange man steht (unter 2 m/s) —
  wer durchrollt, ist auf dem Trail; **auf dem Trail** der Rest des
  Trails und die hm bergab, die noch kommen; danach die nächste Anfahrt;
  **angekommen** wie in 9.3. Abseits (9.3) schlägt jede Phase.
- **Das Routenband** zeigt die ganze Route nach Länge: Anfahrten,
  Trails in Stufenfarbe, der Stand als Strich; rechts der Rest in km
  und hm — die Zahlen von vor 0.114.0, nur kleiner.
- **Ein Hinweis hat keinen Ort**: Der Entwurf zeigt „in 300 m — Baum
  quer"; die App zeigt Autor und Text, sobald man auf dem Trail ist.
  Ein Ort am Hinweis wäre ein Schema-Thema, nicht Teil dieses Schritts.
- **Trail-Ende** (N2, seit 0.115.0): Verlässt der Stand einen Trail,
  den man wirklich gefahren ist, steht kurz die Bilanz (Zeit ab der
  Einfahrt, ↓hm aus dem Profil — sonst der Wert des Trails —,
  Top-Speed aus dem GPS, Länge), ein Tipp für den Zustand (geht sofort
  als Meldung vor Ort zur Zeit des Trail-Endes hinaus, über den
  Ausgangskorb, wie im Zerlege-Blatt) und der nächste Abschnitt als
  Knopf; schließt nach 20 s von selbst. **Wirklich gefahren** heißt:
  zwischen Einfahrt und Ende (10 m davor genügen, die Ankunft auch)
  mindestens die Hälfte des Trails — wer mitten auf dem Trail
  einsteigt, bekommt keine Bilanz, wer vor den Kopf zurückfährt, fängt
  neu an. Trail-Werte aus Sensoren (Airtime, G, Manual) kommen mit
  #36, nicht hier.
- **Im Dienst** (N3, seit 0.116.0) rechnet dieselbe Funktion dieselbe
  Phase aus der Routen-Datei (Fassung 2 trägt die Abschnitte; eine
  Datei der Fassung 1 zählt bis zum Ziel); die Benachrichtigung sagt
  „2,4 km · ↑310 hm bis Rosskopf Süd", auf dem Trail „Rosskopf Süd ·
  noch 1,8 km · ↓240 hm" (9.5). Im kleinen Fenster steht die
  Abschnitts-Karte unter der Karte (3:4, 9.6), dazu der Knopf
  „Minimieren".

Die Zahlen (100 m, 30 m, 2 m/s, 12 %, 20 s, 50 %, 10 m) sind Startwerte wie in
9.7; sie ändert der Feldeinsatz.

### 9.10 Ansagen übers Ohr (#525)

*Betreiber, 2026-11-17, Entscheidung E7 in `konzept-geraete.md` (Feld-
szenarien F6/F7): „als Schalter, Vorgabe aus, ohne Abbiegeansagen, mit
frischer Buddy-Meldung zum Trail voraus". Ändert A12.*

Handy in der Tasche, Ohrhörer drin: Die Abschnitts-Karte aus 9.9 kommt
als kurzer Satz. Gebaut seit 0.185.0 (`voice_cues.dart` rein,
`voice_service.dart` im Dienst).

- **Die Momente** — je einer höchstens einmal, je Trail „voraus",
  „beginnt" und „geschafft" je einmal, auch über „Route umplanen" (9.3a)
  hinweg:
  - **Route verlassen** (dieselbe Regel wie die Leiste: > 30 m, zwei
    Fixe) und **wieder drauf** — erst, nachdem man einmal auf der Route
    war (dieselbe Bedingung wie „Route verlassen", 9.3a).
  - **Trail voraus** 200 m vor dem Kopf: „Trail Rosskopf Süd, S2, in 200
    Metern" (auf 50 m gerundet). Näher als 40 m kommt statt dessen die
    Ansage beim Einfahren.
  - **Trail beginnt**: Name und Grad. **Trail geschafft**: Zeit auf dem
    Trail, mit laufender Erkennung die Airtime (dieselben Werte wie in
    der Benachrichtigung, #36).
  - **Angekommen** — es schließt einen Trail, auf dem die Route endet.
  - **Freie Fahrt** (F7, ohne Navigation, mit Aufzeichnung): beim
    Einfahren in einen bekannten Trail Name und Grad. Einfahren heißt die
    Regel aus „Bestätigen durch Fahren" (#116): zwei scharfe Fixe ≤ 20 m
    von der Linie, ≥ 25 m auseinander. Die App legt die Trails dafür ab
    (`rides/voice_trails.json`) — nur mit eingeschalteten Ansagen.
  - **Die frische Meldung eines Buddys** zum Trail hängt an „voraus"
    (sonst an „beginnt"): „Max, vor 3 Tagen: Baum quer" — nicht älter als
    14 Tage, nie die eigene.
- **Bewusst nicht:** Abbiegeansagen. Der Graph kennt Kreuzungen nicht
  verlässlich, auf einem Trail löste jede Kehre eine aus — „du bist
  abgekommen" stimmt, „in 50 Metern links" stimmte oft nicht.
- **Wie:** Android `TextToSpeech` mit der Stimme des Geräts
  (eigenes Plugin `packages/tb_voice` in Java — `flutter_tts` baut unter
  AGP 9 nicht) — kein neuer Host (A6), ohne Netz (A8), keine neue
  Berechtigung (nur `<queries>` für `TTS_SERVICE`). Gesprochen wird im
  Dienst, also auch mit Bildschirm aus; Audio-Fokus „darf leiser
  machen" — Musik wird leiser, sie stoppt nicht. Die Sprache folgt der
  App. Nur Android (A9, wie die Aufzeichnung).
- **Der Schalter** „Ansagen" steht im Start der Navigation (Chip) und
  im Profil unter „Navigation" (dort, weil er auch die freie Fahrt
  meint). Der Dienst liest ihn je Takt — umschalten wirkt sofort.
- **Offen:** an der Uhr dieselben Momente als kurzes Vibrieren mit
  Namensschild, ohne Ton (#525, eigener Schritt mit dem Kettenstand).

## 10. Ein Planer, und er hält die Oberfläche nicht an (#356)

*Plan vom 2026-10-17 vor der Freigabe 🚀 A (Betreiber: „Mache einen
sauberen Plan für die Erhöhung der Performance / Robustheit vor dem
Promote … Ist das Bedienkonzept intuitiv und einfach? Sind logische
Fehler drin? Gefahr des Absturzes ausgeschlossen?"). Die Befunde und die
Reihenfolge der PRs stehen in #356; hier steht, wie es danach sein soll.
Bis der jeweilige PR gemergt ist, beschreiben Abschnitt 4 und 2.7 den
Stand.*

### 10.1 Warum

Seit 0.74.0 gibt es zwei Werkzeuge, die sich überlappen und Lücken
lassen: das Ziel-Blatt (`_RouteSheet`: „Zum Trailkopf", „Route bis
hier", das Navi-Symbol) startet immer am Standort und kennt keine
Auswahl; der Planer braucht mindestens einen Trail. Von A nach B ohne
Trail geht damit nicht, „Route ab hier" öffnet eine „Runde", und beide
können zugleich offen sein. **Entscheidung D2: Beide werden EIN Planer,
vor der Freigabe.** Der Kern bleibt Trail-zuerst (1, 3) — die Route von
A nach B ist der Fall mit leerer Auswahl, nicht ein zweites Werkzeug.

### 10.2 Ziel: Runde oder Route

Der Planer hat ein **Ziel**, seit 0.172.0 (#516, 12.6) gewählt über die
Zeile „Ziel" im Kopf (bis dahin oben in den Parametern und als Knopf der
Leiste):

- **Runde** — zurück zum Start; braucht mindestens einen gewählten
  Trail (sonst gibt es nichts zu fahren) und rechnet wie in 3.
- **Route** — zu einem Ziel: ein getippter Punkt, ein Trailkopf, ein
  Ort, oder „am letzten Trail" (die heutige dritte Wahl, mit Auswahl).
  Ohne gewählten Trail ist das der Weg von A nach B; mit Auswahl
  kommen die Trails auf dem Weg mit.

Im Ergebnis einer Route steht der **Stil** — Direkt, Bequem (Kosten aus
2.4), Spaßig — und bei beiden Zielen das **Rad** (Bio/E).
Beides rechnet beim Umschalten sofort (D3), ohne „Neu rechnen".

- **Spaßig ohne Auswahl** nimmt wie heute einen Umweg über passende
  Trails im Budget 1,6 × Zeit / 1,5 × hm der direkten Linie (4).
  **Spaßig mit Auswahl** rechnet mit den Budgets des Planers (2.3) —
  das ist das heutige „Zum Ziel" (D5).
- **Bequem mit Auswahl nimmt mit wie Spaßig** — die Auswahl unter den
  Budgets des Planers —, aber alle Verbindungen zwischen Start, Trails
  und Ziel rechnen mit den Kosten des Stils Bequem: bergauf Asphalt,
  Radweg, Nebenstraße und Forstweg vor Pfad und Wanderweg (Betreiber,
  2026-10-17: „Bequem kann schon mehr mitnehmen, aber bergauf können auch asphaltierte, Wege und Straße genutzt werden."). Die Trails bleiben Trails. Ohne
  Auswahl ist Bequem der direkte Weg im Stil, wie seit 0.127.0.
- **Direkt mit Auswahl** nimmt die Pflicht-Trails (Stern) und die
  Zwischenpunkte mit, auf kürzestem Weg, ohne Budget; die übrige Auswahl
  bleibt für Spaßig und Bequem (Betreiber, 2026-10-17: „Passt").
- **Auch die Runde kann bequem bergauf**: Schalter „Bergauf bequem" in
  den Parametern (Vorgabe aus, gemerkt wie die Regler); an, rechnen alle
  Verbindungen der Runde mit den Kosten des Stils Bequem (Betreiber,
  2026-10-17: „Passt").
- **Die Reihenfolge der Halte wählt der Planer** (D4), auch bei einer
  Route — Pflicht-Trails und Zwischenpunkte wie seit 0.126.0, nie in
  der Reihenfolge des Antippens.

*Stand 0.131.0 (#356 PR 6, 7a und 7b):* Gebaut wie beschrieben — die
Route mit und ohne Auswahl in allen drei Stilen, „Bergauf bequem" in den
Parametern. Der Schalter gilt für die Runde UND für „am letzten Trail"
(beide haben keinen Stil im Ergebnis); zu einem Ziel entscheidet der
Stil. Direkt mit Auswahl ohne Stern ist die Route von A nach B, und das
Blatt sagt, dass die übrige Auswahl bei Bequem und Spaßig mitkommt. Die
Wahl Runde | Route hieß in den Parametern bis 0.171.0 „Ende der Fahrt";
seit 0.172.0 ist sie die Zeile „Ziel" im Kopf (Zurück zum Start (Runde)
· Auf der Karte tippen · Ende am letzten Trail).

Gemerkt wird wie bisher (2.3): Ziel, Stil und Regler ja, der Zielpunkt
nicht. Öffnet der Planer mit „Route" ohne Zielpunkt, sagt die Zeile
„Ziel" „Noch nicht gesetzt — antippen", und das Ergebnis sagt „Kein Ziel
gesetzt" — bis 0.127.2 blieb der Modus gespeichert und das Ziel leer.

### 10.3 Einstiege

Alle Einstiege öffnen denselben Planer. Wer mit einem fertigen Auftrag
kommt („zu diesem Trail"), bekommt sofort das Ergebnis; wer bauen will,
die Leiste.

| Einstieg | bis 0.127 | künftig |
|---|---|---|
| Planer-Knopf | Planer, Runde | Planer mit dem zuletzt gewählten Ziel, Leiste |
| Trail-Blatt „Zum Trailkopf" | Ziel-Blatt ab Standort | Planer: Route, Start Standort, Ziel Trailkopf, Stil aus `navDefault` — rechnet sofort |
| Trail-Blatt „Start im Planer" / „Ziel im Planer" | Planer | unverändert |
| Navi-Symbol (Liste, Schnellkarte) | Navi-App / direkt / spaßig / bequem | Navi-App, oder der Planer wie „Zum Trailkopf" mit dem gewählten Stil |
| Langer Druck auf die Karte | „Route ab hier" (öffnete eine Runde), „Route bis hier" (Ziel-Blatt), „Mit der Navi-App hierher" | „Start hier", „Route bis hier" (rechnet sofort), „Zwischenpunkt hier", „Mit der Navi-App hierher" |
| Ort-Blatt | Start / Ziel / Zwischenpunkt im Planer | dazu „Route hierher" (rechnet sofort) |
| Navigation „Zurück zur Route" | eigener Graph je Tipp, im UI-Isolate | im Rechen-Isolate, mit Stil und Rad der Route (10.6) |

Das Ergebnis-Blatt ist für beide Ziele dasselbe — das des Planers, mit
seinen Schlüsseln `loop-*` (Betreiber, 2026-10-17: keine zwei Namen für
dieselbe Zeile; keine Tour zeigte auf das Ziel-Blatt): Summen,
Höhenprofil, Abschnitte, ziehbare Punkte (4), „Navigation starten",
„Als Fahrt speichern", „Als GPX", zu einem Ziel „Anfahrt" (die
Navi-App, auch wenn nichts zu rechnen ging).

*Stand 0.131.2 (#356 PR 7a, PR 9):* Alle Einstiege der Tabelle sind
gebaut; das Ziel-Blatt `_RouteSheet` ist weg.
Der Navi-Symbol-Einstieg und „Zum Trailkopf" nehmen den Stil aus
`navDefault`, ohne gemerkten den des Planers.

*Seit 0.133.1 (#373):* Ein fertiger Auftrag bei OFFENEM Planer behält
dessen getippten Start — es ist dieselbe Planung (10.4); „Start am
Standort" gilt nur, wenn keiner gesetzt ist. Ein Start allein löst keine
Rückfrage aus (nur Auswahl oder Zwischenpunkte). Auf dem Pixel begann
„Route bis hier" nach „Start hier" sonst am weit entfernten Standort.

*Seit 0.138.4 (#418):* Bei OFFENEM Planer sind „Route bis hier" und
„Route hierher" kein neuer Auftrag mehr, sondern das Ziel dieser
Planung (wie „Ziel" im Ort-Blatt, Modus „Zum Ziel"); Auswahl, Sterne,
Start und Zwischenpunkte bleiben, gerechnet wird sofort, gefragt wird
nicht. Am Pixel stand der Planer mit einem gewählten Trail auf „Kein
Ziel gesetzt", und „Route bis hier" bot an, den Trail zu verwerfen.
„Zum Trailkopf" und das Navi-Symbol bleiben ein neuer Auftrag — für
den Trail als Ziel der laufenden Planung gibt es „Ziel im Planer".

*Seit 0.172.0 (#516, 12.6):* Überall dieselben Wörter — langer Druck
„Start hier · Ziel hier · Zwischenpunkt hier · Mit der Navi-App
hierher", Trail-Blatt „Als Ziel · Als Start", Ort-Blatt „Als Ziel · Als
Start · Als Zwischenpunkt". „Als Ziel" ist der alte „Zum Trailkopf" bzw.
„Route hierher" und ersetzt „Ziel im Planer": ohne offenen Planer ein
fertiger Auftrag, der sofort rechnet; bei offenem Planer — auch über
das Navi-Symbol — das Ziel DIESER Planung, wie seit #418 „Route bis
hier". Ein fertiger Auftrag trifft damit nie mehr auf einen offenen
Planer: Die Rückfrage „Planung ersetzen?" (`loop-replace`) und das
Weiterreichen des getippten Starts (#373) sind weg; der Stil des
Navi-Symbols gilt nur für den neuen Auftrag.

### 10.4 Bedienregeln

- **Eine Änderung verwirft das Ergebnis, sie rechnet nicht neu** (D3).
  Ändert sich bei offenem Ergebnis Start, Ziel, Auswahl, Pflicht,
  Regler, Zwischenpunkt oder Gebiet, verschwindet die Linie, und das
  Blatt sagt „Auswahl geändert" mit dem Knopf „Neu rechnen". Bis
  0.127.2 blieb das Blatt im Zustand „Ergebnis" ohne Plan und meldete
  „Die Runde ließ sich nicht rechnen — ein Fehler, der gemeldet ist".
  Jede Änderung zählt die Generation hoch: Eine Rechnung, die vorher
  losgelaufen ist, schreibt ihr Ergebnis nicht mehr.
- **Zurück geht stufenweise**: Ergebnis → Leiste mit Auswahl → Planer
  zu (dazu wie bisher Start-Tipp und Zeichnen). **Schnell zu**: Kam
  man über einen Einstieg, der sofort rechnet, und hat nichts an der
  Auswahl geändert, schließt Zurück oder X am Ergebnis den ganzen
  Planer — sonst stünde man nach „Zum Trailkopf" in einer leeren
  Leiste.
- **Nie zwei Planungen zugleich.** Es gibt nur noch einen; ein Ziel bei
  offenem Planer ist kein neuer Auftrag, sondern das Ziel dieser
  Planung (10.3, #418; seit 0.172.0 jedes Ziel, also keine Rückfrage
  mehr — bis dahin ersetzten „Zum Trailkopf" und das Navi-Symbol den
  laufenden Auftrag, mit Auswahl nach einer Frage).
- **Das Fahrerprofil gilt sofort**: Eine neue Kalibrierung oder ein
  anderes Rad in den Einstellungen erreicht den offenen Planer, nicht
  erst den nächsten.
- **Ein Fehler ist ein Satz**, nie eine Linie vom letzten Mal: Scheitert
  eine Rechnung, ist die alte Linie weg.

### 10.5 Zurück zur normalen Karte

*Auftrag des Betreibers (2026-10-17, zu #358): „Zusätzlich mit
aufnehmen: die uxp Bedienung. Man sollte sinnvoll wieder zurückkommen in
das normale Menü."* Die normale Karte heißt hier: Knopfspalte rechts,
Reiterleiste unten, keine Leiste links, keine Nadel, keine Auswahl,
keine Planungslinie. Heute lässt „Navigation beenden" eine Karte ohne Route und ohne Planer
zurück (der Start der Navigation schließt beide), und mit EINEM Planer
stünde, wer über „Zum Trailkopf" kam, nach dem Schließen des Ergebnisses
in einer leeren Leiste. Die Regeln:

- **Jeder Zustand hat genau einen sichtbaren Weg zurück, und Zurück
  (Android) tut dasselbe.** Die Stufen, immer in dieser Reihenfolge:
  Tippen abbrechen (Start, Ziel, Zwischenpunkt) oder Zeichnen ablegen →
  Ergebnis zu → Planer zu → normale Karte. Ein Schritt mehr gibt es
  nicht; nach dem letzten verlässt Zurück die App wie bisher.
- **Der Weg zurück führt dahin, woher man kam.** Wer aus dem Trail-Blatt,
  dem Navi-Symbol, dem langen Druck oder dem Ort-Blatt kam und nichts an
  der Auswahl geändert hat, landet mit einem Schritt auf der normalen
  Karte (Schnell zu, 10.4) — mit dem Trail weiter ausgewählt, wenn er
  vorher ausgewählt war. Wer im Planer gebaut hat, landet erst in der
  Leiste.
- **Planer zu heißt aufgeräumt**: Leiste, Nadeln (Start, Ziel,
  Zwischenpunkte), Auswahl-Leuchten und Linie verschwinden, die
  Knopfspalte rechts und die Legende stehen wieder wie vorher, die
  Kamera bleibt, wo sie ist. Gemerkt bleiben nur die Regler (2.3). War
  eine Auswahl da, kommt eine Meldung mit „Rückgängig" statt einer
  Rückfrage — wer den Planer zu früh schließt, holt Auswahl und
  Ergebnis mit einem Tipp zurück.
- **Nach der Navigation zurück zum Ergebnis.** „Navigation beenden" (auch
  aus der Benachrichtigung) zeigt die Reiterleiste wieder und, wenn die
  Navigation aus einem Planer-Ergebnis kam, dieses Ergebnis — eingeklappt,
  zum Speichern oder Neu-Planen, mit einem Schritt zur normalen Karte. Kam
  sie aus „Meine Fahrten" oder „zuletzt navigiert", ist es die normale
  Karte. Eine Aufzeichnung läuft weiter und ist am Aufnahme-Knopf zu sehen
  (9.4).
- **Nadel und Auswahl sind vergänglich**: Die Nadel des langen Drucks
  geht mit dem Menü weg, wenn nichts gewählt wurde, und mit jedem Tipp
  auf die Karte; ein Tipp ins Leere hebt eine Trail-Auswahl auf.
- **Ein Reiterwechsel beendet nichts**: Wer während der Planung in
  „Trails" oder „Buddys" wechselt, findet den Planer bei der Rückkehr
  so vor, wie er war. Nur die Navigation blendet die Reiterleiste aus
  (9.2).

Geprüft wird das als Flow-Test je Einstieg aus 10.3: hinein, Ergebnis,
Zurück bis zur normalen Karte; am Ende stehen Knopfspalte, Reiterleiste
und keine Planer-Ebene.

### 10.6 Gebaut wird im Rechen-Isolate, mit Grenze

Seit 0.80.1 RECHNET der Planer im Isolate (2.7); bis 0.131.0 wurde der
Graph im UI-Isolate GEBAUT — auf Android seit Flutter 3.29 der
Haupt-Thread. Das war der ANR aus #354 (36 s in `findCrossings`).
**Gebaut seit 0.131.1 (#356 PR 8)** für den Planer, seit 0.131.2 (PR 9)
auch für Kalibrierung und „Zurück zur Route"; der Wert der Grenze kommt
mit der Messung am Pixel (PR 4/10):

- **Der UI-Isolate liest nur noch Bytes.** Er sammelt die Kacheln
  (Bereiche, online ergänzt) und die Trails als `GraphInput`; Dekodieren,
  `buildRoadGraph` samt Kreuzungen, Steigungen, Wegqualität, Trails
  auflegen, Anheften und die Höhen laufen im Isolate des Planers
  (`buildGraphFrom`), und der Graph bleibt dort für die Sitzung. Ein
  Test prüft strukturell, dass der Bau keinen Weg zurück in den
  UI-Isolate hat.
- **Eine Grenze vor dem Lesen**: Übersteigt der Rahmen
  `kPlanMaxTiles` Kacheln, sagt der Planer in unter einer Sekunde
  „Gebiet zu groß" mit dem Rat (Radius kleiner, weit entfernte Trails
  abwählen) — ohne eine Kachel gelesen zu haben. Der Wert kommt aus der
  Messung am Pixel (#356, `docs/routing-messung.md`): **120 Kacheln**
  (~36 × 36 km). 117 Kacheln bauten dort in 41–44 s und belegten bis
  1,76 GB ohne Absturz; die Grenze setzt der Speicher, nicht die Zeit
  (bis 0.131.x ein Wert vom Rechner, 300). **Seit 0.138.0 wieder 300**
  (~58 × 58 km, der größte Radius des Planers): Mit den gebackenen
  Stücken (11.8) kostet eine Kachel am Pixel ~1,2 MB statt ~7 MB, der
  Speicher begrenzt nicht mehr (Betreiber, 2026-10-29: „250 Kacheln
  sind ok, 300 eigentlich auch").
- **Ein Ladebalken** (Betreiber, 2026-10-18: „Wenn es einen Ladebalken
  gibt, ist eine längere Berechnungsdauer ok"): Bau und Runde melden
  ihren Anteil aus dem Rechen-Isolate (`plan_progress.dart`), das Blatt
  zeigt ihn mit Prozent; beim Bau der Satz, dass ein großes Gebiet eine
  Minute dauern kann.
- **Kleinere Rahmen**: Verbinder zählen nur in der Nähe von Start,
  Ziel, Zwischenpunkten und gewählten Trails, nicht alle im Radius (bis
  30 km); den Pool der spaßigen Trails nimmt nur Spaßig ohne Auswahl.
- **Kalibrierung und „Zurück zur Route" ebenso** (0.131.2): Die
  Kalibrierung liest je Fahrt nur die Kacheln eines Korridors um die
  Linie statt ihres ganzen Rahmens (`tilesAlong`), höchstens 20 Fahrten
  je Lauf (die jüngsten; der Satz danach nennt die übrigen), und baut und
  ordnet im Isolate des Planers ein (`CalibJob`); „Zurück zur Route"
  rechnet im Isolate (`TrailHeadJob`) mit Stil und Rad der Route, die der
  Planer an die Navigation mitgibt (bis 0.131.1: mit den Vorgaben; eine
  Fahrt aus „Meine Fahrten" oder eine nach Neustart wiederaufgenommene
  Navigation hat keins — dann das aktuelle Rad und die gemerkten
  Vorlieben), auf einem Rahmen mit 2 km Rand, den ein zweiter Tipp
  wiederverwendet. Beim Start der Navigation steht „Suche Standort …",
  bis der erste Fix da ist.
- **Im Web** gibt es keinen Isolate (2.7, `InlineLoopPlanRunner`) — dort
  gelten nur die Grenzen.
- **Seit 0.136.0 backt und setzt der Isolate zusammen** (#380, 11.8):
  Der UI-Isolate fragt je Kachel des Rahmens nur die Bauten im
  Kachelspeicher und liest frische Stücke statt Wege-Kacheln; Backen
  (`graph.bake`) und Zusammensetzen (`graph.stitch`) haben eigene
  Marken und Anteile am Ladebalken. Die neuen Stücke kommen als Bytes im
  Bericht zurück und gehen nach dem Bau in den Speicher, ohne die
  Rechnung aufzuhalten. `kPlanMaxTiles` bleibt 120, bis die Messung am
  Pixel (11.6) einen neuen Wert trägt.

### 10.7 Wann es fertig ist — die Budgets

Gemessen am Pixel mit dem Stall-Wächter (`--dart-define=STALL_WATCH=true`,
`TB-STALL` im Logcat) und neun Szenarien in `docs/routing-messung.md`;
die Abnahme ist der letzte PR in #356 und das Tor für 🚀 A:

| | Budget |
|---|---|
| längster Block im Haupt-Thread | ≤ 200 ms |
| ANR | 0 |
| erste Runde in dichter Gegend / jede weitere | < 5 s / < 1 s — mit Ladebalken darf die erste länger dauern (Betreiber, 2026-10-18) |
| Route direkt / spaßig | < 3 s / < 5 s |
| „Zurück zur Route" | < 2 s |
| „Gebiet zu groß" | < 1 s, ohne eine Kachel zu lesen |
| Kalibrierung aus 20 Fahrten | < 60 s, ohne Block |
| zusätzlicher Speicher (RSS) | < 300 MB |

Ein Test in CI wacht relativ über den Bau (schlägt erst bei mehr als
15-fach UND über 20 s an); das Messwerkzeug baut mit Kreuzungsteilung
(bis 0.127.2 ohne — #354 war darum nie gemessen).

### 10.8 Bewusst nicht

Kein Umbenennen von `LoopSession`/`loop_planner_*` (der Name „Loop"
bleibt im Code), kein Graph über Sitzungen hinweg, kein automatisches
Neurechnen, keine Zwischenpunkte in Tipp-Reihenfolge, kein Isolate im
Web, kein CI-Bau der Dev-App und keine Firebase-App für `.dev`, keine
Abbiegehinweise und kein automatisches Umplanen bei Abweichung (1, 9).

## 11. Vorgebackene Routing-Kacheln (#380)

*Entwurf vom 2026-10-18, mit Messung (`docs/routing-messung.md`, „#380").
Entschieden am 2026-10-18 (11.7); Weg B gebaut in 0.136.0, Weg C in
0.137.0 (11.8).*

### 11.1 Warum

Der Planer baut seinen Graphen je Planung aus Kacheln, die zum ZEICHNEN
gemacht sind (2.7): Wege je Kachel zugeschnitten, Knoten über gleiche
Koordinaten, tote Enden auf 2 m gebunden, Kreuzungen geometrisch
gesucht, die Wegegüte Probe für Probe aus dem Wege-Archiv, die Höhen aus
den Höhenkacheln. Am Pixel kostet das ~0,33 s je Kachel — 41–44 s für
120 Kacheln, davon allein die Wegegüte 15–17 s (#356). Die großen
Router (BRouter, GraphHopper, OSRM) machen diese Arbeit EINMAL vorab und
geben dem Gerät fertige Stücke.

### 11.2 Was in eine Routing-Kachel gehört — und was nicht

Je z13-Kachel das fertige Graphstück, gebaut von DERSELBEN Funktion wie
heute (`buildRoadGraphFrom` über die eine Kachel, Höhen und Wege-Archiv
der Nachbarn dazu):

- **Knoten** (Mikrograd) und **Kanten** mit Klasse, Einbahn, Ebene,
  Wegegüte und `uphill`, Anstieg/Abstieg, Steil-Metern und
  Steil-Gewicht, Trage-Anteil und den Linienpunkten;
- Kreuzungen geteilt und tote Enden IN der Kachel gebunden;
- **Randknoten**: tote Enden ≤ 2 m vom Kachelrand. Erst beim
  Zusammensetzen gebunden, mit derselben 2-m-Regel wie heute — mehr ist
  das Zusammensetzen nicht: Knoten gleicher Mikrograd sind einer
  (`RoadGraph.node`), danach nur noch die Randknoten.

**Nicht hinein:**

- **Kosten.** Rad, Stil, Vorlieben, Kalibrierung und jede Zahl in
  `route_profile.dart` bleiben auf dem Gerät und rechnen aus Klasse,
  Güte und Höhen wie heute. Eine neue Zahl im Kostenmodell braucht so
  keinen neuen Bau.
- **Trails, Start, Ziel, Zwischenpunkte.** `applyTrails` und das Anheften
  bleiben beim Planen auf dem Gerät. Die Kacheln enthalten nur
  öffentliche Daten Dritter (OSM, Copernicus) — sie sagen nichts über
  Nutzer (A1, A4), und eine Fahrt kommt nie hinein (A3).

### 11.3 Das Format (Vorschlag, gemessen als Prototyp)

Binär, Varints, je Kachel ein Stück (Prototyp:
`tool/routing_tiles_measure.dart`):

- Kopf: Formatnummer, Kachel x/y;
- Knoten als Mikrograd-Differenz zum vorigen; Randknoten als Nummern;
- je Kante ein Kopf (Klasse in 4 Bit, je ein Bit für Einbahn, Höhen und
  welche der seltenen Felder folgen), a und b als Differenzen, Anstieg
  und Abstieg in Zentimetern, dann nur, was gesetzt ist (Ebene, Güte,
  `uphill`, Steil-Werte in Dezimetern, Trage-Anteil);
- die inneren Linienpunkte in PIXELN der Kartenkachel (Ausmaß 4096): Sie
  liegen auf deren Raster, verlustfrei und kürzer als in Mikrograd;
  Punkte neben dem Raster (aus Teilungen) in Mikrograd.

**Eine Falle, gefunden beim Messen:** `edgeTimeS` nimmt die
Abfahrtsgeschwindigkeit, sobald der Abstieg den Anstieg übersteigt —
auch um Millimeter. Auf Dezimeter gerundet fuhren flache Straßen mit
9 mm Abstieg plötzlich flach, und Suchen wichen bis 2 % ab. Das Format
rundet deshalb auf Zentimeter und hält die Richtung von „bergab" fest.

Ergebnis an drei öffentlichen Rahmen zu je 121 Kacheln (Innsbruck,
Freiburg, Zürich): **1,4 / 2,4 / 4,1 MB gzip**, also 60–90 % der
Kartenkacheln derselben Kacheln (z13, alle Ebenen); je Kachel im Median
6–28 KB, höchstens 120 KB. Zusammengesetzt **8- bis 10-mal schneller**
als der Bau heute (am Rechner 0,16–0,52 s gegen 1,6–4,4 s), dieselben
Wege (Länge ±0,005 %, gleiche größte Komponente, Anstieg ±0,005 %), die
Kosten von 40 Suchen je Rahmen im Median 0,01–0,03 % daneben, höchstens
1,2 % (andere Bindung am Kachelrand).

### 11.4 Wer backt — drei Wege

Das Stück entsteht aus Kacheln, die das Gerät ohnehin hat. Dieselbe
Funktion kann darum an zwei Orten laufen:

- **A — im Workflow** (wie `height-data.yml`): je Region alle Kacheln
  gebacken, als Archiv auf dem eigenen Host neben Karte, Höhen und Wegen;
  ein Bereich lädt sie mit (vierte Ebene im Kachelspeicher,
  `konzept-offline-karten.md` 8.2). Kosten: geschätzt **0,8–1,2 GB für
  DACH** (z13 der Karte sind 1,34 GB, mal 60–90 %) und 0,5–0,8 GB für
  Kanada. Beim letzten Inventar lagen 6,2 von 10 GB im freien
  R2-Kontingent (#230); danach wären es 7,6–8,2 GB, und während eines
  Wechsels (der alte Bau bleibt 48 h, `r2-prune.yml`) bis 10,2 GB — das
  Kontingent risse genau dann. Jeder Bereich lädt rund 30–40 % mehr
  (die Karte geht über alle Zooms, die Routing-Kachel nur über z13).
  Rechenzeit: ~95 000 Landkacheln × 15–40 ms am Rechner — auf einem
  Kern 0,5–2 h, mit vier Isolates 10–30 min, dazu das Lesen der drei
  Archive.
- **B — auf dem Gerät, einmal je Kachel**: Der Planer backt im
  Rechen-Isolate jede Kachel, die noch kein Stück hat, und legt das
  Stück in den Kachelspeicher der Region (eigene Ebene, mit dem Bau der
  drei Quellkacheln und der Formatnummer). Die erste Planung in einer
  Gegend kostet so viel wie heute (am Rechner 1,2- bis 1,4-mal, weil je
  Kachel Höhen und Güte der Nachbarn mitgelesen werden — beim Bau im
  Planer lassen die sich teilen), jede weitere in denselben Kacheln setzt nur
  noch zusammen — auch nach einem Neustart, auch in einem anderen
  Rahmen. Kein Netzziel, kein R2, kein Workflow; offline wie heute
  (A8). Speicher auf dem Gerät: dasselbe wie A, aber nur für Kacheln,
  über die schon geplant wurde.
- **C — B, dazu nach dem Speichern eines Bereichs**: Ist ein Bereich
  geladen, backt ein Hintergrundlauf seine Kacheln (Android unter dem
  KeepAlive-Koordinator wie der Download). Die erste Planung ist dann
  auch schnell. Eine ganze Region (DACH: ~95 000 Kacheln) ist dafür zu
  groß — dort bleibt es bei B.

B ist in jedem Fall nötig: Online ergänzte Kacheln (#187), alte
Bereiche, Regionen ohne Archiv und das Web brauchen das Backen auf dem
Gerät, und weil es dieselbe Funktion ist, mischen sich gebackene und
geladene Stücke ohne Naht.

### 11.5 Versionen

- **Die Formatnummer** steht im Kopf; eine unbekannte heißt „nicht
  da" — das Gerät backt neu (B) bzw. nimmt die Kachel nicht (A).
- **Die Bauregeln** sind Teil der Fassung: M1-Regeln, 2 m, Kreuzungen
  je Ebene, Wegegüte (3 m, 10 m, Mehrheit), Höhenproben, die Kurve des
  Steil-Gewichts (`steepWeightAt`), die Klassen aus `classify`. Wer eine
  davon ändert, zählt `kRoutingTileVersion` hoch — ein Test hält die
  Liste der Konstanten fest, die das verlangen. Die KOSTEN (`edgeCostS`,
  Stil, Vorlieben) stehen nicht darauf.
- **Alter je Kachel** wie im Kachelspeicher (8.2): Ein Stück ist
  veraltet, wenn eine seiner Quellkacheln veraltet ist; „Aktualisieren"
  nimmt es mit.

### 11.6 Was am Gerät gemessen werden muss (📱)

Am Rechner gemessen ist das Verhältnis; das Telefon kann anders
gewichten (AOT statt JIT, langsamer Speicher). Vor dem Bau von A oder C:

- **Zusammensetzen am Pixel** in den Szenarien 2′ und 4 aus #356
  (24 und 117 Kacheln) gegen `graph.build`; erwartet grob ein Zehntel
  (4–5 s statt 41–44 s bei 120 Kacheln).
- **Spitzenspeicher**: Das Zusammensetzen dekodiert keine Kartenlinien
  und hat kein Gitter der Wegegüte — der Graph selbst bleibt gleich groß
  (#378: 33 MB). Ob das Budget „+300 MB" damit hält, sagt nur das Gerät.
- **Backen je Kachel am Pixel** — die Zahl für B und C.

### 11.7 Entscheidungen des Betreibers

1. **Wer backt?** A, B oder C. *Empfehlung:* **B zuerst, C danach;
   A nur, wenn das Gerät zeigt, dass die erste Planung in einer neuen
   Gegend das Problem bleibt.** Grund: A kostet 1,4–2 GB des freien
   R2-Kontingents (Betreiber 2026-10-08: „R2 free tier only"), reißt es
   beim Wechsel eines Baus und lädt 30–40 % mehr je Bereich; B nichts
   davon — und B wird ohnehin gebraucht (11.4).
2. **Genauigkeit**: gleiche Wege, Kosten im Median 0,01–0,03 %, höchstens
   1,2 % daneben — reicht das, oder müssen Pläne bitgleich zum Bau von
   heute sein? *Empfehlung:* reicht; der Graph ist nicht schlechter,
   er bindet nur am Kachelrand anders. Bitgleich ginge nur, wenn das
   Zusammensetzen den ganzen Bau wiederholt.
3. **Alte Bereiche**: Mit B nichts zu tun — gebacken wird beim ersten
   Planen. Mit A: Stücke erst beim nächsten „Aktualisieren", bis dahin
   B.
4. **Die Karte bleibt die Quelle für das Zeichnen**: Routing-Kacheln
   werden nie gezeichnet; die Linie einer Route kommt wie heute aus den
   Punkten ihrer Kanten. *Empfehlung:* so.
5. **Web**: B im Browser auf demselben Weg (an Ort und Stelle, 2.7),
   Stücke in IndexedDB neben den anderen Ebenen. *Empfehlung:* mit B
   zusammen bauen, sonst plant das Web langsamer als Android (A9).

**Entschieden (Betreiber, 2026-10-18):**

1. **B + C**: „Ja, ich finde es gut, dass man für alle offline Kacheln
   das so umsetzt auf dem Handy direkt." Kein Workflow, kein R2, kein
   neues Netzziel.
2. „Die Genauigkeit reicht."
3. Alte Bereiche: nichts zu tun, ihre Stücke entstehen beim ersten
   Planen oder im Hintergrund.
4. und 5. „Passt" — die Karte bleibt die Quelle für das Zeichnen, das
   Web bekommt dasselbe.
6. **Ganze Region: kein Backen im Hintergrund**, sie backt beim Planen
   (B) — „das passt". Bei geschätzt 0,15–0,4 s je Kachel am Pixel liefe
   DACH (~95 000 Kacheln) 4–10 h.

Geschnitten in zwei PRs (Betreiber, 2026-10-27): erst B, dann C.

### 11.8 Umsetzung (nach den Entscheidungen)

**Gebaut in 0.136.0 (B):** `routing_tile.dart` (Format, `bakeTiles`,
`stitchPieces`, gepackt mit gzip wie die übrigen Ebenen),
`TileLayer.routing` im Kachelspeicher (`konzept-offline-karten.md`
8.2), `routing_pieces.dart` sucht vor dem Lesen frische Stücke
(`TileStore.builds` je Kachel des Rahmens) und legt neu gebackene nach
dem Bau ab. Drei Regeln, die der Bau festgelegt hat:

- **Frisch heißt: derselbe Bau.** Ein Stück trägt
  `r<Format>.<Fassung>:<Karte>:<Höhen>:<Wege>` — die Bauten der drei
  Quellkacheln, `-` für eine fehlende. Kommen mit „Aktualisieren" neue
  Höhen oder Wege dazu, ist das Stück alt und wird beim nächsten Planen
  neu gebacken, ohne Netz.
- **Gespeichert wird nur, was aus dem Speicher kam.** Eine online
  ergänzte Kachel (#187) hat dort weder Bau noch Bereich; ihr Stück gilt
  nur für die Sitzung (gehängt an die Bytes aus `OnlineTileCache`).
- **Die Nachbarn gehören nicht zur Frische.** Gebacken wird mit den
  Höhen der Kachel selbst und dem Wege-Archiv der 3 × 3 Nachbarn, die
  da sind; ein Punkt auf der Kachelkante liest seine Höhe auch aus der
  eigenen Kachel (`heightTileCandidates`). Ein Stück am Rand eines
  Bereichs ist damit so genau wie der Bau eines Rahmens dort.

Die Kalibrierung baut weiter wie bisher (ohne Höhen, ohne Stücke): Sie
ordnet nur Klassen ein und liest keine Höhen — ein Stück aus ihr hätte
den Bau „ohne Höhen" und wäre neben gespeicherten Höhen sofort alt.
„Zurück zur Route" und der Planer nehmen den neuen Weg. Gemessen am
Gerät wird nach dem Merge (11.6).

**Gebaut in 0.137.0 (C):** `routing_bake.dart` backt nach dem
Speichern eines Bereichs und nach „Aktualisieren" einer Region (dann
alle Bereiche dieser Region — neue Karte, Höhen oder Wege machen ihre
Stücke alt). Fünf Regeln:

- **Block für Block, im eigenen Runner.** Je 4 × 4 Kacheln (im Browser
  2 × 2, dort backt der UI-Thread) fragt der Dienst wie der Lader nach
  frischen Stücken, liest nur den Rest — das Wege-Archiv eine Kachel
  darüber hinaus, damit ein Stück am Blockrand dieselbe Güte bekommt
  wie im Rahmen des Planers —, backt drüben (`LoopPlanRunner.bake`, auf
  Android ein eigener Rechen-Isolate neben dem des Planers) und legt
  jeden Block in einem Schreibvorgang ab.
- **Wiederaufnehmbar ohne eigene Buchführung.** Was liegt, ist frisch
  und wird übersprungen. Nach einem Abbruch oder Neustart macht das
  nächste Speichern oder Aktualisieren in der Region weiter (Speichern
  reiht nach dem neuen Bereich alle übrigen der Region ein); eine
  Planung dazwischen backt den Rest ihres Rahmens (B). **Seit 0.138.0
  prüft auch der Start der App jeden Bereich** (#410): Bereiche von vor
  0.137.0 hatten sonst nie Stücke, solange es nichts zu aktualisieren
  gab. Was frisch liegt, kostet je Block nur die Frage nach den Bauten;
  Dienst und Zeile in „Meine Bereiche" erscheinen erst, wenn ein Block
  wirklich backt. Ebenso backt „Aktualisieren", wenn nichts zu holen
  ist.
- **Gelesen wird je Region, wie im Planer.** Der Bau eines Stücks nennt
  Wege-Archiv und Höhen aus dem Speicher der Region — auch die eines
  anderen Bereichs. Der Dienst liest deshalb über alle Bereiche der
  Region und über den Höhenleser der Region; sonst trüge ein Bereich
  ohne Wege oder Höhen neben einem mit frische Stücke ohne Güte und
  flach.
- **Der Planer geht vor.** Vor jedem Block wartet der Dienst, solange
  der Planer rechnet.
- **Nicht im Hintergrund:** die ganze Region (Entscheidung 6),
  unvollständige und noch nicht übernommene Bereiche, Bereiche unter
  z13. Auf Android läuft es unter dem KeepAlive-Koordinator (Schlüssel
  `bake`, `dataSync`, Titel „Planer wird vorbereitet"); „Meine
  Bereiche" zeigt eine Zeile mit Fortschritt und Abbrechen, aber keinen
  Knopf zum Starten.

1. **Backen und Zusammensetzen in `lib/`** (`routing_tile.dart`, rein):
   das Format aus 11.3, `bakeTile`, `stitchTiles`; der Planer setzt aus
   gespeicherten Stücken zusammen und backt fehlende im Isolate, die
   Stücke gehen als Bytes zurück in den Kachelspeicher (eigene Ebene).
   Test: Rundreise des Formats, Stücke gegen Bau auf dem Testgitter
   (Fingerabdruck wie #378), unbekannte Fassung ⇒ neu backen. Danach
   die Messung 11.6 am Pixel — **ein PR**, feat.
2. **C**: Backen nach dem Speichern eines Bereichs, im Hintergrund — ein
   eigener PR (Betreiber, 2026-10-27: nicht erst nach 11.6), gebaut in
   0.137.0.
3. **A** nur auf eigene Entscheidung: `routing-data.yml`,
   `tool/routing_tiles.py bake` (ruft das Dart-Backen, damit es nur eine
   Fassung der Regeln gibt), Manifest `routing.json`, Ebene im Download.

**Bewusst nicht:** Kosten in den Kacheln, Trails oder irgendetwas aus
dem Netz der Nutzer in den Kacheln, eine zweite Fassung der Bauregeln in
Python, Contraction Hierarchies oder andere Vorab-Suchen (die Suche
hängt am Profil des Fahrers und an den gewählten Trails), Kacheln über
mehrere Zooms. Das Nachladen beim Suchen (#381) baut auf 1 auf.

## 12. Erst ein Vorschlag, dann bearbeiten (#516)

*Betreiber, 2026-11-13, zum Stand 0.171.0: „Aktuell ist das ein bisschen
verwirrend und nicht intuitiv, insbesondere die Optionen mit Startpunkt
und Endpunkt. Der Endpunkt erscheint auch erst nach Longpress …
Generell sind es vielleicht etwas zu viele Optionen … Zum Bearbeiten ist
es ok, aber für den initialen Vorschlag sollte es sehr einfach mit
wenigen Klicks gehen." Dieser Abschnitt ist der Plan dazu; gebaut ist
Schritt 1 aus 12.9 (0.172.0), Schritt 2 (0.173.0), Schritt 3
(0.174.0), Schritt 4 (0.175.0), Schritt 5 (0.176.0) und Schritt 6
(0.177.0). Er ersetzt den Entwurf „Planer" aus `konzept-geraete.md`
5.2 (Kopf mit „Runde | Route") und erweitert #516. Wo er 4, 10.2 und
10.3 widerspricht, gilt er, sobald der jeweilige Schritt aus 12.9 gebaut
ist — der PR zieht die Stelle dann nach.*

### 12.1 Was heute stört

- **Der Planer öffnet als Werkzeugkasten**: neun Symbole ohne Wort,
  nichts gewählt, „Rechnen" gesperrt. Dass man erst Trails antippen
  muss, sagt nichts auf dem Schirm.
- **Start und Ziel stehen an vier Stellen und heißen überall anders**:
  oberster Knopf der Leiste, „Ende der Fahrt" unten im Parameter-Blatt,
  das Menü des langen Drucks („Start hier", „Route bis hier"), die
  Blätter von Trail und Ort („Start im Planer", „Ziel im Planer", „Zum
  Trailkopf", „Route hierher").
- **Das Ziel ist versteckt**: Der Ziel-Knopf der Leiste erscheint erst,
  wenn im Parameter-Blatt „Zum Ziel" gewählt ist. Gefunden wird es
  praktisch nur über den langen Druck.
- **Die Fahnen sind nicht einheitlich**: Start nur, wenn getippt, nicht
  am Standort; Ziel nur im Ziel-Modus.
- **Alle Regler auf einer Ebene**: Das Parameter-Blatt ist drei Schirme
  lang und mischt, was man je Fahrt stellt (Zeit), mit dem, was man
  einmal stellt (Vorlieben, Online ergänzen).

Der Planer ist als Werkzeug zum Bearbeiten gebaut, und dafür trägt er.
Es fehlt die Stufe davor.

### 12.2 Leitgedanke

1. Die App fragt nach der **Absicht**, nicht nach Werkzeugen.
2. Nach zwei, drei Tipps liegt ein **fertiger Vorschlag** auf der Karte.
3. **Bearbeitet wird am Vorschlag** — die heutige Leiste ist die zweite
   Stufe, nicht der Einstieg.

Geführt, aber ohne Schirm für Schirm (Betreiber, 2026-11-13: ein Blatt,
die Fragen als Folge darin): Das Stufen-Blatt wurde mit 0.74.0
abgeschafft, weil es die Karte verdeckte (4). Der Einstieg ist EIN
kleines Blatt, kein Modal; sobald gerechnet wird, ist es weg.

### 12.3 Der Einstieg: geführt, in einem Blatt

*Betreiber, 2026-11-13, zum ersten Entwurf („Runde von hier"): „Warum
von hier? Das wäre ja ein folgender Schritt in der Führung je nach
Auswahl, von hier bzw. aktueller Standort oder auf Karte wählen. Und bei
Start/Ziel-Streckenplanung dasselbe."*

Der Planer-Knopf öffnet ein Blatt (Persistent Bottom Sheet wie das
Ergebnis, `map_panel.dart`). Es fragt von oben nach unten; jede Antwort
klappt die nächste Zeile auf, und jede Zeile ist vorbelegt — wer mit der
Vorgabe einverstanden ist, tippt nur den Knopf.

```
Was hast du vor?     [ Runde ]   [ Route ]  

Runde                               Route  
Start   (•) Mein Standort           Start   (•) Mein Standort
        ( ) Auf der Karte wählen            ( ) Auf der Karte wählen
Zeit    [ − ]  etwa 3 h  [ + ]      Ziel    ( ) Mein Standort
                                            (•) Auf der Karte wählen
[ Runde vorschlagen ]               [ Route rechnen ]
```

| Absicht | Fragen danach | Tipps mit Vorgaben |
|---|---|---|
| **Runde** | Start (Standort · Karte), Zeit (12.5) | Planer → Runde → „Runde vorschlagen": 3 |
| **Route** (von A nach B) | Start (Standort · Karte), Ziel (Standort · Karte) | Planer → Route → Tipp auf die Karte: 3 — mit gesetztem Ziel rechnet es sofort |

- **„Auf der Karte wählen"** klappt das Blatt auf den Kopf ein, oben
  steht „Tippe auf einen Trail, einen Ort oder eine Stelle" mit
  Abbrechen; der Tipp setzt die Fahne, das Blatt kommt wieder (bei der
  Route mit beidem gesetzt gleich das Ergebnis). Ein Tipp auf einen
  Trail nimmt dessen Kopf, auf einen Ort dessen Lage — wie heute
  (`takePick`, `takePlace`).
- **Ziel „Mein Standort"** ist der Weg zurück zu sich (vom Parkplatz,
  vom Trailende): Der Start springt dann auf „Auf der Karte wählen" —
  beides am Standort wäre eine Runde.
- **Die letzte Absicht steht aufgeklappt vorn**, die Zeit ist die
  letzte; wer immer Runden fährt, tippt Planer → „Runde vorschlagen".
- **„Selbst zusammenstellen"** als Textzeile unten: die
  Bearbeitungsansicht (12.7), leer wie heute.
- **Die Route** ist `beginRoute` (10.3): derselbe Weg wie „Zum
  Trailkopf", nur vom Planer-Knopf aus auffindbar. Der Stil (Direkt ·
  Bequem · Spaßig) bleibt im Ergebnis und rechnet dort sofort um (10.2).
- **Leere Fälle sagt das Blatt selbst**: kein Standort ⇒ „Mein
  Standort" ist grau mit dem Grund, „Auf der Karte wählen" ist
  vorgewählt; keine Trails im Umkreis ⇒ ein Satz und „Route"; kein
  Bereich ⇒ der Satz mit dem Ebenen-Knopf (4).
- Alle Einstiege aus 10.3 mit fertigem Auftrag (Trail-Blatt,
  Navi-Symbol, langer Druck, Ort-Blatt) überspringen das Blatt wie
  bisher. Zurück am Einstiegsblatt schließt den Planer (10.5).
- **Später: gemerkte Startpunkte** (#543, eigenes Thema; Betreiber:
  „favorisierte Startpunkte (Parkplätze) anlegen/auswählen, die ebenso
  geteilt werden können mit Buddys … vereinfacht das Von-wo"). Die Zeile
  „Start" bekommt dann eine dritte Wahl „Gemerkt"; Konzept in
  `konzept-startpunkte.md` (Betreiber 2026-11-16).

- **Route aus GPX** öffnet eine Spur oder Route aus einer Datei als
  Vorschau auf der Karte (A3, A5, A8, A9). Enthält der Import mehrere
  Linien, wählt man eine davon. Navigation und Garmin-Ablage verwenden
  die gewählte Linie in ihrer Originalrichtung. Der Import bleibt bis zur
  gewählten Aktion im Arbeitsspeicher.

### 12.4 Die vorgeschlagene Runde

*Betreiber, 2026-11-13: „Ja, der Planer darf selbst die Trails wählen.
Vielleicht auch sogar auf Basis meiner Präferenz? Also Trails, die ich da
schon oft gefahren bin. Aber kein hartes Ja-Nein-Kriterium."* Das ändert
die Regel aus 4 („ab Werk ist nichts gewählt"): Sie gilt nur noch für
„Selbst zusammenstellen".

- **Der Pool** sind alle wählbaren Abfahrten im Umkreis — dasselbe wie
  „Alle wählen" in der Liste, also kein neuer Rechenweg. Gemeldete
  bleiben draußen (8.8), wartende, Uphill-Trails und Verbinder wie
  bisher. Nur das eigene Netz (A1, A2): kein „beliebt", nichts von
  Fremden.
- **Der Umkreis folgt der Zeit**, kein Regler im Einstieg. Startwerte,
  vor dem Bau zu messen (12.8): 1 h → 5 km, 2 h → 8 km, 3 h → 12 km
  (`kLoopReachM`), darüber 15 km.
- **Die Limits sind die des Rads, fest** (Betreiber, 2026-11-20; bis
  0.194 skalierte der Vorschlag die Höhenmeter linear mit der Zeit —
  am Gerät standen dann drei Zahlen für dieselbe Runde, 500 / 800 /
  1 000): Höhenmeter UND Distanz aus 2.3, dieselben Zahlen wie beim
  Bearbeiten, in Kachel, Kopf und Vergleich. Die Zeit kommt aus der
  Steigleistung des Rads in hm/h (2.1, gelernt aus Fahrten) und dem
  Tempo — sie begrenzt die Runde als Richtwert, skaliert aber kein
  Limit. „Min aus beidem begrenzt quasi die max Strecke": Auf flachem
  Gelände bremst sonst nur die Zeit, und 6 h hießen 100 km und mehr.
- **Vorliebe, weich**: Ein Trail, den der Fahrer oft gefahren ist oder
  gut bewertet hat, zählt in der Zielfunktion (Trail-Meter je
  Zeitzuwachs, 3) mit einem Aufschlag auf seine Meter — nie als Filter.
  Ein nie gefahrener Trail bleibt wählbar und kommt mit, wenn er gut
  liegt. Vorschlag für die Startwerte: bis +30 % für die eigene
  Bewertung (5 Sterne), bis +30 % für die Häufigkeit (gesättigt ab fünf
  Befahrungen), zusammen höchstens +50 %; an eigenen Runden zu prüfen.
  **Seit 0.177.1 bis +60 % für die Häufigkeit, zusammen +80 %** (Messung
  im eigenen Netz, Betreiber 2026-11-14 — Schritt 5 in 12.9).
  - **Quelle der Häufigkeit sind die Fahrten auf dem Gerät** (A3: sie
    verlassen es nie): ein kleiner Zähler je Trail-Kennung, lokal,
    fortgeschrieben um jede Fahrt, die neu dazukam — nicht bei jeder
    Planung alle Fahrten lesen. Kein Feld in der Datenbank, nichts für
    Buddys. (Gebaut 0.176.0 als Datei je Fahrt statt Haken am
    Zerlege-Blatt und an der Bestätigung, siehe 12.9 Schritt 5.)
  - **Im Web** gibt es keine Fahrten (A9 nennt die Ausnahme
    „Aufzeichnen"): dort zählt nur die eigene Bewertung.
  - Die zweite Abfahrt eines 4–5-Sterne-Trails (3) bleibt, wie sie ist.
- **Das Ergebnis sagt, dass es ein Vorschlag ist**: „Vorschlag: 4 Trails
  in 12 km" über der Summe, und „Bearbeiten" (12.7) neben „Fahrt
  starten".

### 12.5 Die Zeit ist eine Orientierung, keine Obergrenze

*Betreiber, 2026-11-13: „Genaue Zeit ist hier der Parameter. Sollte aber
als Orientierung dienen und keine Obergrenze sein, dass bei einer Minute
Überschreitung z. B. ein Trail weggelassen wird. Wäre schade." — und zur
Toleranz: „bis eine halbe Stunde … Einfache Rechnung: Wenn in der halben
Stunde das Trail-zu-Strecken-Verhältnis ein Optimum findet, wäre das der
Vorschlagswert?"*

- **Eingabe**: die Zeit in Schritten von 30 min, 1–6 h (2.3), mit
  großen Tasten − / + und der Zahl in der Mitte (A13: kein Regler, den
  man mit Handschuh treffen muss); vorbelegt mit dem letzten Wert.
- **Bis 0.173.0** rechnete der Planer hart gegen 90 % der Zeit
  (`kLoopTimeReserve`, 2.3) — eine Runde von 2 h 43 bei 3 h war voll,
  und ein Trail, der sie auf 2 h 44 brächte, fiel weg.
- **Künftig ein Fenster um die Zeit, und darin gewinnt der Trail-
  Anteil** (`kLoopTimeWindowS`, 30 min): Der Planer baut die Runde wie
  bisher Trail für Trail auf, jetzt bis zur Zeit PLUS 30 min, und merkt
  sich jeden Stand, dessen Schätzung zwischen Zeit − 30 min und Zeit
  + 30 min liegt. **Der Vorschlag ist der Stand mit dem besten
  Verhältnis von Trail-Metern zur ganzen Strecke** (mit der Vorliebe aus
  12.4 gewichtet); bei Gleichstand der, der näher an der Zeit liegt. Bei
  3 h kann das 2 h 40 sein, wenn der nächste Trail nur über eine lange
  Verbindung zu haben wäre — oder 3 h 25, wenn er fast am Weg liegt.
  Die Reserve entfällt als Abzug.
  - Liegt kein Stand im Fenster (zu wenige Trails im Umkreis), gilt der
    längste darunter, und das Blatt sagt es: „Mehr Trails liegen nicht
    in 12 km" mit „Weiter suchen" (nächster Umkreis).
  - Zu prüfen an eigenen Runden (12.8): ob 30 min bei 1 h und 1,5 h zu
    viel sind. Wenn ja, dort höchstens ein Viertel der Zeit —
    Vorschlag, nicht entschieden.
- **Die Summe sagt die Schätzung**, nicht das Ziel: „ca. 3 h 10". Die
  Schätzung kennt weiter keine Pausen; das steht als Satz darunter,
  statt still in der Rechnung zu stecken.
- **Dieselbe Regel gilt beim Bearbeiten**: Der Regler heißt „Etwa 3 h"
  statt „Höchstens". Mit einer eigenen Auswahl gilt das Fenster ebenso —
  gewählte Trails fallen erst weg, wenn sie über Zeit + 30 min führen.
- **Höhenmeter und Wanderweg bleiben Obergrenzen** (Betreiber,
  2026-11-13: „passt") — was die Beine nicht hergeben, soll ein Fenster
  nicht überschreiten. Ist das Limit der engste Wert, nennt das Blatt
  den ausgelassenen Trail mit Grund wie heute.
- Pflicht-Trails (Stern) und Zwischenpunkte kommen wie bisher auch über
  jedes Budget hinaus mit.

### 12.5a Das Limit zeigen — und aus Fahrten anheben

*Betreiber, 2026-11-13: Das Limit „sollte dann aber angezeigt werden
(vielleicht sogar als Skala oder Ring, wie viel von seinem Limit man bei
der aktuellen Routenplanung hat). Wenn man selbst aufgezeichnet hat,
sollte das Limit basierend auf den Daten automatisch nach oben (nur nach
oben) angepasst werden, denn das hat man ja geschafft. Userbestätigung
wäre dafür aber schon notwendig. Wenn es eine Bio-Bike-Tour war,
vielleicht noch mit der Rückfrage, ob es evtl. eine E-Bike-Tour war …
Sollte generell wenig distracting sein, auf ein notwendiges Minimum und
nicht nach jeder Fahrt mehrere Fragen."*

*Betreiber, 2026-11-20: „Dann ist die max Höhe (ggfs noch die max
Distanz) eine Zahl die fix steht und bei Überschreiten aus Aufzeichnung
nach oben angepasst wird." — „Distanz und Höhenmeter geben ja das eigene
Limit an. Nur weil keine Höhenmeter da sind heißt nicht, dass ich 600 km
fahren kann."* Zwei Limits je Rad, beide fest, beide aus Fahrten
angehoben; die Zeit skaliert keines (12.4).

**Anzeige im Ergebnis.** Die Kacheln „Strecke", „Höhenmeter" und „Zeit"
der Summe (#517) tragen unter der Zahl eine schmale Skala:

- **Höhenmeter und Strecke**: gefüllt bis zum Anteil am Limit, die Zahl
  des Limits am Ende der Skala („800", „60" — seit 0.195.0; neben dem
  Namen schnitt „von 800" auf dem Pixel XL „Bergauf" ab). Voll heißt am
  Limit; die Skala läuft nie über, weil das Limit
  hält — außer nach dem Ziehen von Gummipunkten oder mit Pflicht-Trails:
  Dann ist sie in der Warnfarbe voll, mit einem Strich an der Stelle des
  Limits und der Zahl dazu (Form UND Farbe, A13).
- **Zeit**: dieselbe Skala mit einer Marke bei der gewählten Zeit und
  dem Fenster ± 30 min als hellerem Feld — man sieht, dass 3 h 10
  „im Rahmen" ist und keine Überschreitung.
- **Eine Skala, kein Ring** (Vorschlag): Sie passt unter die Zahl, ohne
  die Kachel zu vergrößern, und liest sich in der Sonne schneller; ein
  Ring bräuchte die Fläche der Zahl. Im Designer gegenzuprüfen
  (`docs/design/README.md` zieht nach).
- Ein Tipp auf die Kachel öffnet „Anpassen" an dieser Stelle.

**Das Limit wächst mit dem, was man gefahren ist — auf Nachfrage.**

- **Anlass**: eine selbst AUFGEZEICHNETE Fahrt (nicht geplant, nicht
  aus GPX übernommen), deren Anstieg das Höhenmeter-Limit ihres Rads um
  mindestens einen Schritt (100 hm) übertrifft — oder deren Länge das
  Distanz-Limit um einen Schritt (5 km). Gemessen wie im Zerlege-Blatt
  (`hysteresisClimb`, geglättet), auf 100 hm bzw. 5 km abgerundet; ohne
  Höhen fragt nur die Distanz.
- **Beide übertroffen, EINE Frage**: „1 100 hm und 70 km geschafft —
  Limits fürs Bio-Bike auf 1 100 hm und 70 km anheben?" Ja und Nein
  gelten für beide; ein „Nein" merkt sich je Limit seinen Wert.
- **Nur nach oben, nur mit Ja**: Die App schlägt vor, sie stellt nichts
  von selbst. „1 150 hm geschafft — Limit fürs Bio-Bike von 800 auf
  1 100 hm anheben?" mit „Anheben" und „Nein".
- **Wo**: als EINE Zeile im Blatt am Ende der Fahrt (#517), unter der
  Summe — kein Dialog, keine Benachrichtigung, nichts während der Fahrt.
  Wer das Blatt schließt, ohne zu antworten, findet dieselbe Zeile
  einmal im Einstieg des Planers wieder; danach ist sie weg.
- **Höchstens eine Frage je Fahrt, und selten**: Ein „Nein" gilt, bis
  eine Fahrt den abgelehnten Wert um einen weiteren Schritt übertrifft.
  Keine Frage, wenn das Limit schon darüber steht.
- **Bio oder E?** Sagt die Steigrate der Fahrt deutlich „E-Bike",
  während sie als Bio aufgezeichnet wurde (`guessRideProfile`,
  `ride_profile_guess.dart`, #227 — im Zweifel kein Vorschlag), ist DAS
  die eine Frage: „Sah nach E-Bike aus — war es eins?" Ein Ja ordnet
  die Fahrt um (Kopf der Datei, damit auch die Kalibrierung richtig
  lernt) und vergleicht mit dem E-Limit; ein Nein hebt das Bio-Limit
  an, ohne zweite Frage — die Antwort war die Bestätigung, die Zeile
  sagt es („Limit jetzt 1 100 hm · Rückgängig").
- **Die Zeit bekommt keine Frage**: Sie ist je Fahrt eine Wahl, kein
  Können. Die Steigrate und das Tempo lernt weiter die Kalibrierung
  (2.1), auf Knopfdruck.
- Alles lokal: Das Limit steht in `Settings.loopPlannerPrefs`, die
  Antwort („Nein bis …") ebenso (A3).

### 12.6 Start und Ziel: eine Darstellung, dieselben Wörter

In der Bearbeitungsansicht stehen Start und Ziel als zwei Zeilen im
Kopf, darunter das Budget:

```
●  Start   Mein Standort                     ›
⚑  Ziel    Zurück zum Start (Runde)          ›
           etwa 3 h · 800 hm · 60 km · Bio    Anpassen
```

- **Tipp auf „Start"**: „Mein Standort" · „Auf der Karte tippen".
- **Tipp auf „Ziel"**: „Zurück zum Start (Runde)" · „Auf der Karte
  tippen" · „Ende am letzten Trail".
- **„Runde | Route" ist keine eigene Einstellung mehr**, sie folgt aus
  dem Ziel: zurück zum Start heißt Runde, alles andere Route
  (`LoopEndMode` bleibt, wie es ist; nur die Stelle der Wahl ändert
  sich). „Ende der Fahrt" verschwindet aus dem Parameter-Blatt.
- **Die Fahnen stehen immer**: die Startfahne auch am Standort, die
  Zielfahne, sobald ein Ziel gesetzt ist, bei der Runde eine Fahne für
  beides. Ein Tipp auf eine Fahne öffnet dieselbe Auswahl wie ihre
  Zeile.
- **Überall dieselben Wörter** (Betreiber, 2026-11-13: „so wie du es
  besser findest") — „Start" und „Ziel", wie auf den Fahnen und wie
  „Fahrt starten" (#517):

  | Stelle | heute | künftig |
  |---|---|---|
  | Langer Druck | Start hier · Route bis hier · Zwischenpunkt hier · Mit der Navi-App hierher | **Start hier · Ziel hier · Zwischenpunkt hier** · Mit der Navi-App hierher |
  | Trail-Blatt | Zum Trailkopf · Start im Planer · Ziel im Planer | **Als Ziel** (rechnet sofort, wie „Zum Trailkopf") · **Als Start** |
  | Ort-Blatt | Route hierher · Start / Ziel / Zwischenpunkt im Planer | **Als Ziel** · **Als Start** · **Als Zwischenpunkt** |

  „Ziel hier" und „Als Ziel" verhalten sich wie heute „Route bis hier":
  ohne offenen Planer ein fertiger Auftrag, der sofort rechnet; bei
  offenem Planer das Ziel dieser Planung (10.3, #418). Damit fällt die
  Doppelung „Zum Trailkopf" / „Ziel im Planer" weg.
- **Start und Ziel verlassen die Leiste**; dort bleibt, was Trails und
  Halte wählt (12.7).

### 12.7 Bearbeiten: was wo steht

Die Bearbeitungsansicht ist der heutige Modus, aufgeräumt (#516):

- **Kopf** oben: die drei Zeilen aus 12.6 und das X.
- **Leiste** links, mit Wort unter jedem Symbol: Punkt · Gebiet · Liste.
  „Gebiet" ist ein Werkzeug mit Umschalter dazu/weg statt zwei Knöpfen.
- **Auswahlzeile** unten: „3 Trails gewählt · Leeren" und EIN Knopf mit
  Wort — „Runde rechnen" / „Route rechnen" —, dort, wo danach das
  Ergebnis steht. „… dazugenommen · Rückgängig" (#375) erscheint in
  dieser Zeile statt als Leiste, die Rail und „Meine Position" verdeckt.
- **„Anpassen"** in zwei Stufen: Rad, Zeit, Höhenmeter, Distanz sofort
  (seit 0.195.0; unter dem Rad seine Steigleistung, „Bergauf etwa
  450 hm/h — daraus kommt die Zeit, nicht das Limit", „aus deinen
  Fahrten", sobald gelernt); „Feinheiten" eingeklappt.

Jede Option hat genau eine Ebene:

| Ebene | Optionen |
|---|---|
| gefragt im Einstieg | Absicht; Start; Zeit (Runde) oder Ziel (Route) |
| sichtbar beim Bearbeiten | Start, Ziel, Zeit, Höhenmeter, Distanz, Rad; Auswahl, Pflicht, Zwischenpunkte |
| im Ergebnis | Stil (Route), Rad — rechnen sofort (10.2) |
| „Feinheiten", eingeklappt | Wanderweg-Budget, Radius der Liste, Bergauf bequem, Straßen / Wanderwege / steile Rampen meiden, Online ergänzen |

**Vom Vorschlag ins Bearbeiten**: „Bearbeiten" am Ergebnis öffnet die
Ansicht mit den Trails des Vorschlags als Auswahl (nicht dem ganzen
Pool) — ein Tipp auf einen Trail nimmt ihn heraus oder dazu, „Neu
rechnen" wie in 10.4. Die Regeln aus 10.4 und 10.5 bleiben; **„Schnell
zu"** gilt auch für den Vorschlag: Wer nichts geändert hat, ist mit
einem Schritt auf der normalen Karte.

### 12.8 Abgleich und was vorher zu messen ist

- **A1, A2**: Der Vorschlag nimmt nur sichtbare Trails; die Vorliebe
  rechnet nur mit Eigenem. **A3**: Der Zähler der Befahrungen ist lokal
  und keine Fahrt. **A8**: gerechnet wird aus den Bereichen, wie immer.
  **A10**: gemeldete Trails bleiben aus dem Vorschlag, wählbar sind sie
  beim Bearbeiten. **A12**: unberührt. **A13**: Kacheln und Tasten statt
  Regler im Einstieg. **A14**: jeder neue Text in beiden Sprachen.
- **Zu messen, bevor „Runde vorschlagen" gebaut wird** (💻, eigene
  Gegend; `perf_loop_planner_measure.dart`): Kacheln, Bauzeit und
  Rechenzeit, wenn der Pool „alles im Umkreis" ist, je Zeitstufe —
  gegen `kPlanMaxTiles` (300) und die Budgets aus 10.7. Daraus die
  Umkreise in 12.4. Dazu an drei, vier eigenen Runden: Was ändern
  Fenster und Vorliebe am Ergebnis, und liest es sich wie eine Runde,
  die man fahren würde?
- **Touren und Vorführungen**: Anker der Leiste (`loop-rail-params`,
  `loop-rail-compute`) ziehen um; die Vorführung `loop-planner` zeigt
  künftig den Einstieg.

### 12.9 Umsetzung (je ein PR)

1. **Bearbeitungsansicht** (#516): Kopf mit Start/Ziel/Budget, Leiste
   mit Wort, Auswahlzeile mit dem einen Knopf, „Anpassen" in zwei
   Stufen, Fahnen immer, die Wörter aus 12.6 — ☁️ bauen · 📱.
   **Gebaut, 0.172.0** (`loop_edit_bars.dart`, `loop_tool_rail.dart`).
   Beim Bau entschieden:
   - **Über einem Ergebnis ist der Kopf eine Zeile** („Start → Ziel" und
     das X): Die Karte passt die Route über dem Blatt ein, die drei
     Zeilen lagen über ihrem oberen Drittel (im Flow-Test: ein
     Gummipunkt war nicht mehr zu greifen). Budget und „Anpassen" gehören
     zur Bearbeitung — erst das Ergebnis zu (Tabelle in 12.7: im
     Ergebnis rechnen Stil und Rad). Die Auswahlzeile steht dann nicht.
   - **Die Auswahlzeile tritt zurück, solange ein Strich oder ein Tipp
     erwartet wird** (Gebiet, Start, Ziel, Punkt) — die Karte gehört dem
     Strich, wie bei der Legende; sie lag sonst unter dem Finger.
   - **„Leeren" nimmt Trails, Sterne UND Zwischenpunkte**, mit
     Rückgängig in derselben Zeile statt einer Rückfrage; die Zeile zählt
     beides („3 Trails gewählt · 1 Zwischenpunkt"). Einzelne Punkte nimmt
     weiter ein Tipp auf ihre Nummer weg; „Alle entfernen" im Blatt ist
     damit weg.
   - **Die Startfahne am Standort braucht den laufenden Standort** (den
     Strom, `positionStreamProvider`): Der Planer fragt beim Öffnen nicht
     nach der Berechtigung — erst „Meine Position" oder das Rechnen tun
     es, wie bisher.
   - **Die Meldung eines Tipps steht vier Sekunden** in der Zeile
     (`kLoopNoteDuration`), so lange wie eine Leiste ohne Aktion.
2. **Einstiegsblatt** (12.3) mit „Route" und „Selbst
   zusammenstellen"; „Runde" führt bis Schritt 4 mit Start und Zeit in
   die Bearbeitungsansicht — ☁️ bauen · 📱.
   **Gebaut, 0.173.0** (`loop_entry_sheet.dart`). Beim Bau entschieden:
   - **Eine Karte im Body, kein Persistent Bottom Sheet**: an der Stelle
     der Auswahlzeile, und solange ein Tipp erwartet wird, tritt sie
     zurück wie die Auswahlzeile — ein Blatt am Scaffold ginge dafür zu
     und wieder auf und meldete jedes Mal seine Höhe an die Karte.
   - **„Route" ohne Ziel wartet gleich auf den Tipp** — so sind es die
     drei Tipps aus der Tabelle. Öffnet der Planer mit der gemerkten
     Route, wartet er nicht; der Knopf „Route rechnen" fragt dann das
     Ziel.
   - **Der Knopf bei „Runde" heißt „Trails wählen"**, bis Schritt 4 den
     Vorschlag rechnet.
   - **Die Absicht ist ein eigenes gemerktes Feld** (`LoopPrefs.intentRoute`,
     `a`): `r` = 2 liest sich seit #356 als Runde. Wer den Einstieg
     verlässt, bekommt das Ende der Absicht (`leaveEntry`): Route ⇒ Ziel,
     Runde ⇒ zurück zum Start; ein gemerktes „Ende am letzten Trail"
     bleibt, und ein Ziel, das von außen kam („Ziel hier"), auch.
   - **Ein Trail, der angetippt wird, statt zu antworten**, ist „Selbst
     zusammenstellen" — die Bearbeitung mit ihm gewählt.
   - **„Mein Standort" als Ziel holt den Fix beim Wählen** (der Nutzer hat
     danach gefragt); ohne Fix sagt das Blatt es. Vom Leerfall-Absatz aus
     12.3 ist nur dieser gebaut: Ohne Standort als Start meldet es weiter
     das Ergebnis (`noPosition`) — vorab den Standort zu prüfen, hieße,
     beim Öffnen nach der Berechtigung zu fragen. „Keine Trails im
     Umkreis" kommt mit dem Pool in Schritt 4.
3. **Zeit als Orientierung** (12.5): Fenster ± 30 min statt Reserve,
   der Stand mit dem besten Trail-Anteil, „Etwa", Summe mit „ca.", der
   Satz zur zu kurzen Runde; die Skalen an Zeit und Höhenmetern (12.5a);
   Spiegel in `tool/route_measure.py`, falls dort gerechnet — ☁️ bauen ·
   💻 an eigenen Runden prüfen.
   **Gebaut, 0.174.0** (`loop_planner.dart`: `LoopBudget.windowS`,
   `chooseState`; `LoopBudgetScale` in `loop_planner_sheet.dart`; das
   Werkzeug rechnet keine Runden, also kein Spiegel). Beim Bau
   entschieden:
   - **Der Trail-Anteil ist Trail-Meter je Meter Strecke**, die zweite
     Abfahrt mit ihrem Anteil (wie in der Zielfunktion), die Strecke mit
     Trails und Verbindungen. Gleichstand heißt
     `kLoopShareTie` (0,5 Prozentpunkte).
   - **Gewählt wird unter den Ständen des Greedy**, danach tauscht die
     lokale Suche nur noch bis zur Zeit des gewählten Stands — sonst
     füllte sie die Runde wieder bis Zeit + 30 min auf, und der Anteil
     hätte nichts entschieden. Pflicht-Trails passen bis Zeit + 30 min.
   - **Ohne Fenster ist die Zeit eine Grenze** (`windowS: 0`): Das
     Budget des spaßigen Wegs (`funBudgetOf`) IST eine Grenze, kein
     Richtwert, und die direkte Route (`kRouteDirectBudget`) prüft
     ohnehin nichts. Die Teilung durch 0,9 dort fällt mit der Reserve.
   - **Skalen, „ca." und der Satz zu den Pausen nur an einer Runde**
     (Runde oder Ende am letzten Trail, mit Trail): Eine Route zu einem
     Ziel rechnet ohne Zeit als Richtwert. „von 800" steht rechts neben
     „Bergauf", die Zahl darunter bleibt kurz — „640 von 800 hm" als Zahl
     wäre in der Kachel auf 411 dp kaum lesbar.
   - **Der Satz zu den Pausen steht in der Zeile unter den Knöpfen**
     (`loop-details`), nicht unter der Summe: Eingeklappt müssen Profil
     und „Fahrt starten" ganz zu sehen sein (`lib/features/routing/
     CLAUDE.md`, „Reihenfolge im Blatt"). Ebenso „Kürzer als etwa 3 h …"
     (`loop-short`), wenn kein Stand im Fenster lag; „Weiter suchen"
     kommt mit dem Pool aus dem Umkreis (Schritt 4) — beim Bearbeiten
     ist der Pool die Auswahl, weiter suchen hieße mehr wählen.
   - **Nicht gebaut: ein Tipp auf die Kachel öffnet „Anpassen"** — über
     einem Ergebnis gibt es „Anpassen" nicht (Schritt 1); erst mit dem
     „Bearbeiten" am Vorschlag (Schritt 4) hat der Tipp ein Ziel.
   - Offen (💻): ob 30 min bei 1 h und 1,5 h zu viel sind. **Gemessen
     2026-11-14 im eigenen Netz** (`routing-messung.md`, „#516 — der
     Vorschlag im eigenen Netz"): Mit dem Viertel (seit 0.175.0) bleibt
     1 h bei 0 h 58, ± 30 min gäbe 0 h 44; bei 1,5 h kein Unterschied —
     das Viertel bleibt. Über 2 h liegt der Vorschlag meist am oberen
     Ende des Fensters (2 h → bis 2 h 26).
4. **„Runde vorschlagen"** (12.4) nach der Messung aus 12.8: Pool aus
   dem Umkreis, abgeleitete Höhenmeter, „Bearbeiten" am Ergebnis —
   💻 messen · ☁️ bauen · 📱.
   **Gemessen 2026-11-14** mit öffentlichen Daten (Innsbruck, offizielle
   Trails; `tool/loop_suggest_measure.dart`, `docs/routing-messung.md`
   „#516"): Die Umkreise aus 12.4 bleiben — ein voller Kreis von 15 km
   sind 110 Kacheln, Zusammensetzen und erste Rechnung je ≤ 0,3 s am
   Rechner. Offen: ein Stand UNTER dem Fenster mit deutlich besserem
   Anteil verliert (E 5 h: 5 h 25 mit 21 % statt 4 h 12 mit 28 %), und
   bei 1 h hebt ± 30 min die Runde auf 1 h 11; der Pool aus dem eigenen
   Netz ist noch nicht gemessen (💻).
   **Betreiber, 2026-11-14, nach der Messung**: Ein Stand unter dem
   Fenster gewinnt, wenn sein Anteil deutlich besser ist; unter 2 h ist
   das Fenster ein Viertel der Zeit („Für den initialen Vorschlag finde
   ich deine Lösung gut").
   **Gebaut, 0.175.0** (`loop_planner.dart`: `loopSuggestReachM`,
   `LoopPrefs.suggestBudget`, `loopWindowFor`, `chooseState`;
   `LoopPlannerNotifier.suggest`/`suggestWider`). Beim Bau entschieden:
   - **Der Umkreis** ist linear zwischen 1 h → 5 km, 2 h → 8 km, 3 h →
     12 km und 4 h → 15 km, darüber 15 km. „Weiter suchen" nimmt die
     nächste Stufe aus 5 · 8 · 12 · 15 · 20 km — im Ergebnis, wenn kein
     Stand im Fenster lag, und beim leeren Umkreis
     (`LoopBlocker.noTrailsInReach`, ein Satz mit „Route" als Rat).
   - ~~**Die Höhenmeter skalieren das gemerkte Limit**: `climbM × Zeit /
     3 h`~~ — seit 0.195.0 nicht mehr (12.4, Betreiber 2026-11-20): Der
     Vorschlag rechnet mit denselben festen Limits wie die Auswahl
     (`LoopPrefs.budget`, `suggestBudget` ist weg).
   - **Ein Stand unter dem Fenster gewinnt ab 5 Prozentpunkten mehr
     Anteil** (`kLoopShareBelow`), nicht unter Zeit − 2 × Fenster
     (`LoopBudget.floorTimeS`) — sonst gewänne bei 5 h eine 40-min-Runde
     mit einem Trail am Start. Das Blatt sagt es anders als „nichts
     passte mehr" (`LoopPlan.shortForShare`, `loop-short-share`).
     Messung danach: E-Bike 5 h 4 h 03 mit 29 % statt 5 h 25 mit 21 %.
   - **Das Fenster gilt auch beim Bearbeiten** (`LoopPrefs.budget`), wie
     12.5 es für die Zeit verlangt.
   - **Nach dem Vorschlag sind seine Trails die Auswahl** (ohne
     „geändert"); „Bearbeiten" schließt das Ergebnis, die Bearbeitung
     rechnet danach aus der Auswahl mit dem Regler der Bearbeitung.
     Rad und Stil im Ergebnis rechnen den Vorschlag neu, aus dem Umkreis.
   - **Nicht gebaut: ein Tipp auf die Kachel öffnet „Anpassen"** — er
     bleibt bei #549 (die Zeitskala mit den Ständen als Punkte), die
     ohnehin an dieser Stelle ansetzt.
5. **Vorliebe** (12.4): Zähler je Trail, Aufschlag in der Zielfunktion
   — ☁️ bauen · 💻 prüfen.
   **Gebaut, 0.176.0** (`loop_planner.dart`: `loopPreferenceWeight`,
   `PoolTrail.weight`; `trail_ride_counts.dart`,
   `trailRideCountsProvider`). Beim Bau entschieden:
   - **Das Gewicht** ist 1 + Sterne + Fahrten, höchstens 1,8 (bis
     0.177.0 1,5): 5 eigene Sterne +30 %, 4 Sterne +15 %, darunter
     nichts (eine schlechte Bewertung straft nicht ab, das wäre ein
     halber Filter); je Fahrt +12 % (bis 0.177.0 +6 %), voll ab fünf. Es zählt die EIGENE Bewertung
     (`Trail.myDetails`), nicht der Median.
   - **Es wirkt überall, wo die Zielfunktion wählt**: Greedy (Meter je
     Zeitzuwachs), lokale Suche (`_Route.beats`) und der Trail-Anteil
     des Stands (12.5) — beim Vorschlag, beim Bearbeiten und beim
     spaßigen Weg. Die Summe im Blatt zeigt echte Meter (`trailM`),
     gerechnet wird mit `valueM`.
   - **Der Zähler ist eine Datei je Fahrt** (`rides/trail_counts.json`,
     im Backup-Ausschluss wie die Fahrten): je Fahrt einmal die Trails,
     die sie nach der Regel des Zerlege-Blatts befährt
     (`knownTrailSectionsOf`). Die erste Planung danach rechnet nur die
     neuen Fahrten nach, gelöschte fallen heraus. So kommen auch die
     Fahrten von vor 0.176.0 mit, ohne Haken im Zerlege-Blatt oder in
     der Bestätigung (die beide nur sehen, was gerade gefahren wurde).
     Eine Fahrt bleibt bei dem Netz, gegen das sie gerechnet wurde: Ein
     später hinzugekommener Trail zählt alte Fahrten nicht mit. Ohne
     geladenes Netz wird nichts festgeschrieben.
   - **Kein Satz im Blatt**: Die Vorliebe ist kein Grund, den das Blatt
     nennen müsste; „Vorschlag" sagt schon, dass der Planer gewählt hat.
   - Offen (💻): an eigenen Runden, ob +30 % / +30 % / 50 % spürbar und
     nicht zu stark sind. **Gemessen 2026-11-14** (`routing-messung.md`,
     „#516 — der Vorschlag im eigenen Netz", ohne Sterne): kaum spürbar —
     in 1 von 11 Runden ein Trail anders. Dreifach (+18 % je Fahrt)
     ändert 4 von 11 Runden und hebt den Anteil gefahrener Trails, ohne
     den Trail-Anteil zu senken. Betreiber 2026-11-14: +12 % je Fahrt,
     zusammen höchstens +80 % — gebaut in 0.177.1.
6. **Limit aus Fahrten** (12.5a): die eine Zeile am Ende der Fahrt,
   Bio-oder-E-Frage, „Nein bis …" — ☁️ bauen · 📱 nach einer Fahrt.
   **Gebaut, 0.177.0** (`climb_limit_offer.dart` rein,
   `climb_limit_row.dart`; `LoopPrefs.climbBioM`/`climbEbikeM`,
   `declinedBioM`/`declinedEbikeM`, `Settings.climbLimitPending`). Beim
   Bau entschieden:
   - **Ein Limit je Rad** (Betreiber, 2026-11-14): Bis 0.176.0 merkte
     der Planer EINE Zahl, die beim Radwechsel nur mitsprang, solange sie
     auf der Vorgabe stand. Jetzt hat jedes Rad seins (`cb`, `ce`), der
     Regler stellt das des gewählten, der Wechsel holt das andere. Ein
     altes `c` gilt fürs Rad, das beim ersten Lesen gewählt ist; `c`
     wird für ältere Apps weiter geschrieben.
   - **Uhr-Fahrten fragen nicht** (Betreiber, 2026-11-14: „erst einmal
     nicht"): Sie kommen ohne das Blatt am Ende der Fahrt an. Ebenso
     geplante und aus GPX übernommene Fahrten und Fahrten ohne Rad im
     Kopf.
   - **Gemessen wie das Zerlege-Blatt**: GPS-Höhe im Median über sieben
     Punkte (`smoothElevation`), dann `hysteresisClimb` mit 10 m — der
     Median kappt den Gipfel um ein paar Meter. Abgerundet auf 100 hm,
     gefragt ab einem ganzen Schritt über dem Limit (und über einem
     „Nein"), angehoben höchstens bis zum Ende des Reglers (2 500 hm).
   - **Die E-Frage nur mit Anlass**: Sie kommt nur, wenn die Fahrt das
     Bio-Limit übertrifft — es bleibt bei einer Frage je Fahrt. „Ja"
     ordnet die Fahrt um (`RideStore.setProfile`) und hebt das E-Limit
     nur, wenn die Fahrt auch das übertrifft; „Nein" hebt das Bio-Limit.
   - **Die Antwort gilt sofort**, nicht erst mit „Behalten", und
     „Rückgängig" nimmt nur Limits und „Nein" zurück (`withLimitsOf`),
     nicht Regler, die inzwischen standen. Geschrieben wird über den
     Controller (`updateLimits`), sonst schriebe ein offener Planer die
     alten Limits zurück.
   - **Einmal im Einstieg**: Die unbeantwortete Frage liegt in
     `Settings.climbLimitPending`; der Einstieg liest und leert sie beim
     Aufgehen und zeigt sie nur, wenn das Limit nicht inzwischen darüber
     steht. Wer die Fahrt verwirft, wird auch dort nicht gefragt.
   - **Gemessen 2026-11-14** (`routing-messung.md`, „#516 — der
     Vorschlag im eigenen Netz"): Die eigenen Fahrten höben Bio von 800
     auf 1100 hm und E auf 2500 (eine Alpenfahrt); im eigenen Netz ändert
     das keinen Vorschlag — dort begrenzt die Zeit. Eine Fahrt mit Lift
     oder Shuttle höbe das Limit ebenso; dagegen steht das „Ja".

Gemerkte Startpunkte (#543) sind ein eigenes Thema mit eigenem Konzept
(`konzept-startpunkte.md`: neue Datenkategorie, Teilen unter Buddys) und
hängen nicht an diesen Schritten.

**Bewusst nicht:** ein Assistent mit mehreren Schirmen (die Führung
steht in EINEM Blatt); ein Limit, das sich ohne Ja ändert oder je
sinkt; mehr als eine Frage nach einer Fahrt; Vorschläge aus
Trails, die der Fahrer nicht sieht; eine Vorliebe als Filter; Zeit als
freie Minuteneingabe; die Fahnen mit dem Finger ziehen (Marker nehmen
keine Gesten an — wenn, dann als Griffe wie die Gummipunkte, eigener
Schritt).

### 12.10 Andere Runden auf der Zeit (#549)

*Betreiber, 2026-11-14 (beim Fenster aus 12.5): „Was hältst du von einer
Art Zeitskala mit einem größeren Plus-minus-Range, an denen die
einzelnen Routenvorschläge als Punkte oder so dargestellt werden können?
Es ist ja nicht so, dass es ein lineares Problem ist, sondern diskrete
Punkte bzw. Lösungen nur existieren mit entsprechender Trailquote. Dazu
noch die Information, wie weit diese Routenführung ans persönliche
Höhenmeter-Limit zum Beispiel geht und was der höchste
Schwierigkeitsgrad [ist] …" — zwei Entwürfe als Skizze (A Zeitleiste im
Ergebnis, B Anteil über der Zeit; Übergabe aus dem Designer in
`docs/design/planer-zeitskala/`), 2026-11-16: „Bin dacore" zur
Empfehlung A + B und zu den Vorschlägen unten.*

**Die Punkte gibt es schon.** Der Greedy (3, 12.5) baut die Runde Trail
für Trail und merkt jeden Stand; `chooseState` nimmt einen davon, die
übrigen fallen weg. Jeder Stand ist der vorige plus EIN Trail — ein
Punkt lässt sich also mit einem Satz sagen („Kürzer: ohne Hohlweg",
„Länger: zusätzlich Eichkopf"). Je Stand trägt der Punkt: geschätzte
Zeit, Trail-Anteil (`_Route.share`, der Wert, nach dem gewählt wird),
Höhenmeter am Limit, höchster S-Grad der Runde, Zahl der Trails, Länge.

**A — Zeitleiste im Ergebnis** (immer, wenn eine Runde mit Trail
gerechnet ist; dort, wo 12.5a die Zeit-Skala hat):

- Die Skala der Kachel „Zeit" wird zur Leiste über die ganze Breite
  unter den Kacheln; die Kachel behält nur die Zahl. Die Leiste reicht
  von Zeit − 2 × Fenster (`floorTimeS`, bis dahin schaut `chooseState`
  ohnehin) bis Zeit + 2 × Fenster; Fenster als helles Feld, die gewählte
  Zeit als Strich — wie bisher.
- Jeder Stand ist ein **Stiel**: Höhe = Trail-Anteil, Kopf = höchster
  S-Grad als Form und Farbe (Design 7). Der Vorschlag trägt das Wort
  „VORSCHLAG", der gezeigte einen Ring in der Marke.
- **Tippen oder waagrecht Ziehen rastet auf den nächsten Stand** —
  nicht einzelne Tippflächen: Zwei Stände liegen oft wenige Minuten
  auseinander (A13, Handschuh). Karte, Kacheln und Profil folgen dem
  Stand; die Zeile unter der Leiste sagt Zeit · Anteil · höchster Grad
  und den Satz „Kürzer: ohne …" / „Länger: zusätzlich …".
- Der Platz: Das eingeklappte Blatt wird etwa 90 dp höher. Profil und
  „Fahrt starten" müssen auf dem Pixel XL eingeklappt zu sehen bleiben
  (`lib/features/routing/CLAUDE.md`, „Reihenfolge im Blatt") — vor dem
  Bau messen; wenn es nicht passt, rückt das Profil unter die Knöpfe,
  nicht die Leiste.

**B — Anteil über der Zeit** (ein Tipp auf die Leiste oder das Blatt
ganz hochgezogen; dieselben Stände, keine zweite Rechnung):

- x = Zeit, y = Trail-Anteil; die Stände als Kette verbunden — man sieht,
  dass jeder Punkt die Runde davor plus einen Trail ist.
- **Ring um jeden Punkt = Höhenmeter am Limit** (der Ring aus 12.5a hat
  hier seinen Platz; in der Kachel bleibt die Skala). Form und Farbe im
  Ring = höchster Grad.
- **Gipfel stechen heraus**: ein Stand mit mehr Anteil als seine beiden
  Nachbarn voll, die übrigen blass — dort lohnt die Runde.
- Darunter eine Karte zum gezeigten Stand (der hinzugekommene Trail mit
  Schild, Zeit, Anteil, Höhenmeter mit Skala, höchster Grad) und „Diese
  Runde nehmen" / „Zurück zum Vorschlag".
- **„Auch über dem Limit"** (Schalter, aus): ein zweiter Greedy ohne
  Höhenmeter-Grenze zeigt die Stände, die nur mit mehr Höhenmetern
  gingen — hohl, gestrichelt in der Warnfarbe, „+80 hm über dem Limit".
  Die Höhenmeter bleiben eine Grenze (12.5): Ein solcher Stand ist
  nicht „Fahrt starten", sein Tipp führt zu „Limit anheben" (12.5a).

**Rechnen:**

- **Der Greedy läuft bis Zeit + 2 × Fenster** statt + Fenster, damit die
  Leiste rechts Punkte hat; `chooseState` wählt unverändert im Fenster.
  Gebaut in ZWEI Phasen: erst bis Zeit + Fenster wie bisher, dann vom
  letzten Stand weiter — sonst nähme der Greedy schon früher einen
  Trail, der nur mit der größeren Grenze passt, und der Vorschlag wäre
  ein anderer. Die Dijkstras rechnen gegen die größere Zeit; gemessen
  (`docs/routing-messung.md`, „#549"): +5 bis +60 % Rechenzeit, alles
  unter 0,35 s; 4 von 40 Vorschlägen anders, alle mit mehr Anteil (eine
  Verbindung, deren Kosten über der alten Grenze lagen, deren Zeit aber
  passt).
- **Die Stände sind roh, verfeinert wird beim Antippen**: Die lokale
  Suche läuft wie heute nur am Vorschlag. Ein getippter Stand wird mit
  seiner Zeit als `timeCap` nachgerechnet; bis dahin zeigen die Kacheln
  die rohen Zahlen des Stands (gebaut: Die Karte behält so lange die
  alte Linie — ein roher Stand trägt keine, siehe unten; das
  Nachrechnen dauert gemessen 0–25 ms), danach wandert der Punkt (Anteil
  und Zeit können sich ändern) — die Bewegung zeigt es, kein Spinner
  über der Leiste.
- Die Stände reisen mit dem `LoopPlan` aus dem Isolate (sendbar, ohne
  Linien — die Linie eines rohen Stands rechnet erst der Tipp).
- **Nur an einer Runde mit Trail**, wie Skalen und „ca." (12.5): Eine
  Route zu einem Ziel und Pflicht-Trails allein haben keine Leiste. Mit
  Pflicht-Trails und Zwischenpunkten zählen die Stände wie heute ab dem
  Stand, der sie schon enthält.

**Umsetzung** (je ein PR, nach dem Designer — `docs/design/README.md`
zieht nach):

1. Stände im `LoopPlan`, Greedy bis Zeit + 2 × Fenster, Messung —
   ☁️ bauen · 💻 messen. **Gebaut in 0.179.0 zusammen mit 2** (ein PR,
   Betreiber 2026-11-16), gemessen mit öffentlichen Daten.
2. A: Leiste im Ergebnis, Einrasten, Nachrechnen beim Tipp — ☁️ · 📱.
   **Gebaut in 0.179.0** (`loop_state_strip.dart`); das Profil steht mit
   Leiste unter den Knöpfen, das eingeklappte Blatt geht bis 0,65 statt
   0,6 auf (Pixel XL). 📱 offen.
3. B: die Ansicht mit Ring und Gipfeln — ☁️ · 📱. **Gebaut in 0.180.0
   zusammen mit 4** (`loop_compare_view.dart`). Beim Bau entschieden:
   - **Geöffnet über „Vergleichen" im Kopf der Leiste**, nicht über einen
     Tipp auf die Leiste (der rastet ein, 2) und nicht über das ganz
     hochgezogene Blatt (dort stehen Knöpfe und Profil).
   - **y ist der echte Trail-Anteil** (`trailShare`, beschriftet in %),
     nicht der mit der Vorliebe gewichtete, nach dem gewählt wird — eine
     Achse in Prozent muss die Zahl der Karte zeigen. Gipfel ebenso.
   - **„Diese Runde nehmen" schließt die Ansicht**; gestartet wird im
     Ergebnis mit seinen Chips (#517), auch beim Vorschlag.
4. „Auch über dem Limit" — ☁️ · 📱. **Gebaut in 0.180.0**: Der Schalter
   schickt beim ersten Einschalten EINE Rechnung
   (`LoopRequest.withOverLimit`, `_Planner.runOverLimit`): derselbe
   Greedy in zwei Phasen, Zwischenpunkte und Pflicht-Trails wie in
   `run`, nur ohne die Limits des Rads in `fits` (Höhenmeter, seit
   0.195.0 auch Distanz — `ignoreLimits`); zurück kommen die Stände über
   einem von beiden (`LoopPlan.over`), ohne lokale Suche und ohne Linie. Die
   Suchen liegen schon im Speicher des Isolates, die Rechnung ist der
   Greedy allein. Ein Tipp auf einen solchen Punkt rechnet nichts nach;
   sein Knopf „Limit auf … hm anheben" setzt das Limit des Rads auf
   seine Höhenmeter, aufgerundet auf 100, und rechnet neu. Seit 0.195.0
   je Limit, das der Stand übertrifft („Limit auf 70 km anheben", oder
   beide in einem Knopf), immer in den Zahlen des Rads — dieselben wie
   im Kopf („Limit 800 hm · 60 km"); bis dahin sprach der Knopf beim
   Vorschlag in der skalierten Einheit (607 hm → „auf 1 000 hm").
