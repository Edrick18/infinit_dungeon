# Mapbound Depths — Design-Dokument (Stand: 2026-12-19)

Klassenloses, rundenbasiertes JRPG mit prozedural erzeugten Dungeons, einer Party aus bis zu
vier Helden und freiem Skill-Bau aus Klötzen. Ausrüstung, Waffen-Training und selbst gebaute
Skills bestimmen die Rolle eines Helden. Solo-Hobbyprojekt, Godot 4.7, GDScript.

Dieses Dokument beschreibt den **Ist-Stand**. Zahlen-Details und Messwerte stehen bei den
Systemen; die Entwicklungsgeschichte steht im Vault-Entwicklungslog.

---

## 0. Design-Säulen

Jede neue Idee muss mindestens eine Säule stärken und darf keine verletzen.

1. **Baue deine eigenen Skills.** Der Klotz-Baukasten ist der Kern. Keine fertigen Muster als
   Klotz, jede Eigenschaft hat einen Preis, keine Abklingzeiten — nur Mana.
2. **Jeder Kampf ist eine kleine Frage.** Gegner verlangen unterschiedliche Antworten (Element,
   Schadensart, Kontrolle, Heilung). Was ein Gegner vorhat, zeigt das Spiel nicht an — Raten und
   Lernen gehören dazu. Ausnahme: besonders starke Boss-Angriffe werden angekündigt.
3. **Bosse sind gefährlich.** Auf gleichem Level kann jeder fallen, auch Magier und Heiler mit
   einem Schlag. Der Tank beschützt, Wiederbeleben gehört dazu.
4. **Unendlicher, ehrlicher Fortschritt.** Kein Level-Cap, keine Karten-Obergrenze. Früh schnell,
   ab Stufe 50 Grind; Wiedergeburt statt Deckel.
5. **Respektiere die Zeit des Spielers.** Weniger, dafür lohnendere Kämpfe; kein Kartenverlust bei
   Niederlage; Umbauen überall außer im Kampf.

### Feste Entscheidungen (nicht wieder vorschlagen)
- Keine Abklingzeiten (DQ-Prinzip: jeder Skill jeden Zug, solange das Mana reicht).
- Keine Gegner-Absichtsanzeige; nur Boss-Aufladungen werden angekündigt.
- Kein Taktik-/Auto-Kampf.
- Keine Fallen in Dungeons.
- Keine Unikate/Sets als reine Zufallsdrops.
- Kein Permadeath.
- Keine Heilung nach dem Kampf (2026-11-09): HP/MP bleiben, Gefallene bleiben gefallen bis
  zur Wiederbelebung; Brand/Gift/Blutung bleiben und ticken beim Laufen im Dungeon (alle 2 s,
  nie tödlich). Voll geheilt wird nur beim Start und beim Ende eines Laufs (`start_run`/`clear_run`:
  Rückkehr aus dem Rastlager, Niederlage, Dungeon verlassen) und beim Level-Up. Schreine 40 %; das
  Rastlager heilt nicht.
- Verlassen ist verlassen (Lutz 2026-11-12): Esc im Dungeon fragt nach und beendet dann den Lauf
  (`clear_run`, Ausgang „beendet“). Es gibt kein „Dungeon fortsetzen“ aus der Stadt; die Karte beginnt
  im Kartenlager neu, auf Wunsch ab dem gesicherten Fortschritt (letzter besiegter Boss). Inventar
  und Werkstatt aus dem Dungeon führen dorthin zurück. Wird das Spiel im Dungeon beendet, bleibt der
  Lauf gespeichert, und der nächste Start führt über die Weiche (`main_menu.gd`) wieder in den
  Dungeon — auch bei alten Ständen mit pausiertem Lauf.
- Helden-Inventar (Lutz 2026-11-12): Jeder Held (aktiv, Bank, Co-op-Gast) trägt ein eigenes Inventar
  mit 10 Plätzen (`Combatant.items`, `ITEM_PLAETZE`), 1 Platz = 1 Trank, nur Verbrauchsgüter. Der
  Vorrat (`GameState.consumables`, unbegrenzt) ist davon getrennt und liegt in der Stadt: Händler und
  Alchemist füllen ihn, umgepackt wird nur in der Stadt (`vorrat_erreichbar`). Im Dungeon und im Kampf
  zählen nur die Inventare: Im Kampf nutzt ein Held nur das eigene, außerhalb wirkt ein Trank aus
  jedem Inventar auf jeden eigenen Helden, und Tränke lassen sich zwischen Helden geben. Der fahrende
  Händler füllt freie Plätze oder sperrt das Angebot. An der Raststätte braut man aus Materialien
  direkt in ein Inventar. Nichts füllt sich von selbst auf.
- Weniger Handgriffe (Lutz 2026-12-20):
  - **Gepackter Stand** (`Combatant.gepackt`): das Ziel von „Wie gepackt auffüllen“ (Inventar »
    Tränke & Feldzauber, `GameState.auffuellen`). Er ändert sich NUR, wenn der Spieler in der Stadt
    von Hand umpackt — nicht durch Verbrauch, Aufbruch, Funde oder das Auffüllen. Er gilt je
    Trank-Sorte: Einpacken hebt ihn auf die getragene Zahl (nie darunter), Herausnehmen senkt ihn um
    eins (ein Überschuss geht zuerst). Zusammen höchstens 10; wird mehr gepackt, weichen fehlende
    Stücke anderer Sorten. Stände ohne das Feld übernehmen beim Laden das getragene Inventar, die
    Startausstattung gilt als gepackt. Aufgefüllt wird nur auf Knopfdruck, entfernt wird nichts.
  - **Feldfenster** (Taste Q, `feld_fenster.gd`): im Dungeon über der Karte HP/MP/Leiden aller
    eigenen Helden, Tränke und Feldzauber auf das gewählte Ziel, ohne Szenenwechsel. WASD + E,
    Esc oder Q schließt; solange es offen ist, steht der Held (allein auch die Welt). Nicht für
    Co-op-Gäste. Eine alte Belegung, die Q schon nutzt, behält ihre Taste (das Feldfenster nimmt
    dann die erste freie aus R, F, T, G, H).
- Spieltexte nur sachlich: Klötze, Lexikon, Banner sagen, was etwas tut — keine Warnungen, keine Tipps.

---

## 1. Technik & Präsentation
- **Engine:** Godot 4.7, GDScript, Renderer gl_compatibility. Windows-EXE-Export.
- **Release-EXE ohne KI (Lutz, 2026-11-01):** Die EXE enthält nur das Spiel. KI-Brücke
  (`autoload/ki_bruecke.gd`) und Dev-Werkzeuge (`scripts/dev/`) sind per `exclude_filter`
  ausgeschlossen; die Brücke ist kein Autoload, GameState hängt sie nur im Editor-Build mit
  `--ki` ein (`godot --path . -- --ki`). Keine Umgebungsvariable mehr.
- **Grafik:** 3D-Spielzeug-Diorama aus Code-Grundkörpern (Kugel, Box, Zylinder/Kegel, Kapsel,
  Prisma) — keine Modelle, Bilddateien oder Sprites (Bilder wie die Minimap entstehen zur Laufzeit im
  Code). Verbindliche Regeln in `STIL-3D.md`.
  - **Optik-Runde 2026-11:** Wände, die den Helden oder ein Ziel verdecken, senken sich auf einen
    dunklen Stumpf (vorher Punktraster-Glas; STIL-3D.md 7). Tafeln haben einen ruhigen Grund, Fenster
    eine Kopfzone für den Titel, die Schrift feste Stufen ab 11 px — auch im Kampf- und Dungeon-HUD
    (STIL-3D.md 7e).
- **Szenenübergänge:** Jeder Szenenwechsel läuft über das Autoload `Blende` (`Blende.zu(pfad, art)`,
  `Blende.neu_laden(art)`). Der Wechsel selbst bleibt sofort; darüber blendet ein Standbild der
  alten Szene ab und die neue ein: Menü-Bildschirme 0,12 s + 0,15 s, Titel/Stadt/Dungeon/
  Ebenenwechsel/Kampfende 0,25 s + 0,25 s, Kampfbeginn als Irisblende zur Bildmitte (0,22 s + 0,2 s).
  Echtzeit unabhängig vom Kampftempo; während der Blende kommen keine Eingaben in der neuen Szene an.
  Kein Schalter in den Optionen. Headless und in Selbsttests ohne Blende. Details: STIL-3D.md 7l.
- **Audio:** komplett prozedural, keine Audio-Dateien. **Klangbild (Lutz 2026-12-20): düster und
  wuchtig** — tiefer Körper und Gewölbe-Hall, dazu klare eigene Signale für Menü, Fund und
  Level-Aufstieg. Eigene Melodien, nichts aus anderen Spielen nachgebaut (die frühere Siegfanfare
  entsprach einer bekannten fremden und wurde ersetzt).
  - Musik = ausgeschriebene Partituren in `autoload/music.gd` (Akkorde, eigene Melodie je Teil,
    wechselnde Besetzung je Durchgang), Streicher, Chor, Orgel, Blech, Holz, Zupfsaiten, Glocken und
    Pauken; Stereo, Gewölbe-Hall, nach Lautheit ausgesteuert (Kampf rund -16, Erkundung rund -18
    LUFS), im Hintergrund-Thread gerendert (16 Tracks rund 45 s; das Menü zuerst in Kurzfassung nach
    rund 3 s). Gespielt wie von Menschen (Runde 2): versetzte Einsätze, Anschlagstärke je Note,
    Phrasenbögen, spätes unregelmäßiges Vibrato, Bogen-, Atem- und Zupfgeräusche, mehrere Fassungen
    je Ton und Schlag, Wiederholungen anders besetzt. Tracks: menu, stadt,
    wald, hoehle, ruinen, krypta, hoelle, Kampf je Biom (kampf = Wald, kampf_hoehle, kampf_ruinen,
    kampf_krypta, kampf_hoelle; `Music.kampf_track`), boss_ebene (Gang zum Boss), boss, sieg
    (Fanfare + Schleife), niederlage. Nach dem Bosssieg läuft auf der Boss-Ebene der Sieg-Track
    weiter (`Music.ebenen_track`). Noch nicht gerenderte Varianten spielen bis dahin ihren
    Grund-Track (`Music.ERSATZ`). Erkundungsstücke (`Music.FORTSETZEN`: menu, stadt, Biome,
    boss_ebene) setzen nach einer Unterbrechung an der Stelle fort, an der sie ausgeblendet wurden;
    Kampf, Boss, Sieg und Niederlage beginnen immer von vorn. Wichtige Effekte senken die Musik kurz
    ab (`Music.ducken`).
  - Effekte in `autoload/sfx.gd` (geschichtet: Anschlag, Körper, Ausklang; schwingende Körper aus
    Einzeltönen je Material, Instrumente für die Oberflächen-Signale; 32 kHz; Bus „Effekte“),
    im Hintergrund-Thread erzeugt, Varianten für häufige Klänge, Lautheit nach Gruppen (Oberfläche
    leiser, Boss und Level-Aufstieg am stärksten), Drosselung 45 ms; jedes Kampf-Ereignis hat seinen
    Klang (`Sfx.klang_fuer`). Der Sound-Selbsttest gleicht alle im Spielcode gespielten Klangnamen
    mit dem Katalog ab. WAV-Export aller Klänge zum Anhören: `scripts/dev/klang_export.gd`.
  - Atmo in `autoload/atmo.gd` (Autoload `Atmo`, Bus „Effekte“): leise Schleifen (10–12 s, fester
    Zufall, nahtlos, im Hintergrund-Thread, Lautstärke schwankt im Spiel), dazu kurze Tupfer
    (Tropfen, Böen, Rascheln, Hauchen, Zischen) zu zufälliger Zeit, Höhe und Lautstärke und seltene
    Einzelklänge in je 3 Fassungen (Uhu, Kette, Steinschlag …, alle 6–28 s), rund 20 dB unter der
    Musik. Stadt: Lagerfeuer und Brunnen, Lautstärke nach Abstand
    des Helden (`Atmo.abstand`). Dungeon je Biom (`Atmo.biom_schicht`): Wald, Höhle, Ruinen, Krypta
    (gruft), Höllenschlund (glut). Eine Szene meldet sich mit `Atmo.ort(self, …)` an; verlässt sie
    den Baum, blendet die Atmo in 0,5 s aus (Echtzeit). Im Kampf und in Menüs schweigt sie.
  - Schritte: sehr leise, im Takt des Lauf-Hopsers (`Atmo.schritt_takt`, Landung = Schritt; `schritt`
    auf Stein/Pflaster, `schritt_weich` auf Waldboden), nur für den eigenen Helden.
- **Optionen:** Tabs Audio (Gesamt/Musik/Effekte, stumm im Hintergrund), Anzeige (Fenstermodus,
  Auflösung, VSync, FPS-Grenze), Spiel (Sprache DE/EN, Kampftempo 1–3× über `Engine.time_scale`
  nur im Kampf, Bildschirmwackeln, Zeiger merken: im Kampf sind je Held der letzte Befehl, der
  letzte Skill, das letzte Item und das letzte Ziel vorgewählt), Steuerung (Hotkeys). „Standard
  wiederherstellen“ lässt Hotkeys in Ruhe. Gespeichert in `user://settings.json`, getrennt vom
  Spielstand.
- **Tooltips per Tastatur (Fokus-Tafel):** Der Tooltip eines Elements erscheint auch bei Tastatur-
  und Gamepad-Fokus, nach 0,3 s als Pergament-Tafel neben dem Element (zentral in `UiTheme`, kein
  Fenster, Ebene 95) — nur wenn die letzte Eingabe eine Taste war; Mausklick, Mausrad und
  Mausbewegung schalten zurück auf den Maus-Tooltip. Ein Tooltip, der nur die Beschriftung
  wiederholt, erscheint nur bei gekürzter Beschriftung. Gesperrte Knöpfe sind nicht fokussierbar und
  nennen ihren Grund sichtbar in der Zeile (Inventar » Tränke & Feldzauber). Regel für neue
  Bildschirme: `tooltip_text` genügt; eigene Tastatur-Anzeigen (Item-Karte) setzen keinen
  `tooltip_text`. Wunschplatz der Tafel je Bereich: `UiTheme.fokus_tafel_platz`.
- **Spielstände:** 5 Slots, Autosave an vielen Punkten (Menü, Ebenenwechsel, Hub-Aktionen).
- **Co-op:** LAN/IP über ENet (`autoload/net.gd`), Karten-Beitritt, Welt- und Kampf-Sync.
- **Tests:** 43 Headless-Selbsttests (`scripts/dev/*_selftest.gd`, Stand 2026-11-13) + Skript-Check
  (`scripts/dev/skript_check.tscn`, lädt alle Skripte mit Autoloads) + Balance-Simulation
  (`scripts/dev/balance_sim.gd`, Modi per Umgebungsvariable).
  - **Testlauf:** `tests-laufen.bat` (Doppelklick) ruft `tests-laufen.ps1`. Das Skript findet die
    Selbsttests selbst, startet erst den Skript-Check und dann alle Tests nacheinander (sie teilen
    sich Testdateien, die Slots 96–99 und einen Netzwerk-Port). Schalter: `-Schnell` lässt die
    langen Tests aus, `-Nur combat,save` startet einzelne. Je Test eine Zeile mit Laufzeit, am Ende
    das Gesamtergebnis; Exitcode ungleich 0 bei jedem Fehlschlag. Logs: `build\testlauf\logs`.
  - **Wann ein Test besteht:** nur mit „SELFTEST OK“ in der Ausgabe, Exitcode 0 und ohne Zeile
    `SCRIPT ERROR` oder `Parse Error`. Ein Laufzeitfehler bricht in GDScript nur die laufende
    Funktion ab; die Selbsttests melden deshalb den `FehlerWaechter` an
    (`scripts/dev/fehler_waechter.gd`), der solche Fehler als Fehlschlag zählt.
  - **Durchlauftest (`durchlauf_selftest`):** spielt einen Lauf durch die echten Szenen und ihre
    Übergaben: Stadt » Portal » Kartenlager » Dungeon » Gegnerkontakt » Kampfszene » Ergebnisfenster »
    Dungeon, dazu Speichern und Laden mitten im Lauf, Treppe, Ticks beim Laufen, Boss » Rastlager
    (weiter hinab bzw. zurück in die Stadt), Esc » Verlassen, Niederlage und Flucht. Die Kämpfe sind
    vorab entschieden (übermächtige bzw. chancenlose Party), gespeichert wird in Slot 97. Bekannte
    Abweichungen des Spiels von seiner Regel stehen als Zeile „BEKANNT: …“ in der Ausgabe und machen
    den Lauf nicht rot; Stand 2026-11-13 eine: Speichern und Laden kuriert Brand, Gift und Blutung.
  - **Verschleiß-Messung (`balance_sim.gd` mit `VERSCHLEISS=1`):** Seit „keine Heilung nach dem
    Kampf“ entscheidet, was beim Boss noch da ist. Die Messung spielt deshalb ganze Abschnitte (zwei
    Ebenen, dann der Boss) ohne Auffrischen: Gruppen, Wege und Schreine aus der echten Karte, XP,
    Aufstieg, Ticks beim Laufen, Feldzauber und Tränke aus dem Spielcode, Tränke nur aus den
    Helden-Inventaren (Ausstattungen „leer“, „standard“, „voll“), dazu „Weiter hinab“ ohne Stadt.
    Je Kartenstufe und Ausstattung: Anteil der Läufe bis zum Boss, HP und MP beim Boss-Start,
    Boss-Sieg, verbrauchte Tränke, Level-Ups, Gefallene, geschaffte Bosse in Folge. Das Modell und
    seine Lücken (keine Flucht, keine Sonderregeln, keine Mimics, kein Händler, Materialien nur aus
    Kämpfen) stehen im Kopf des
    Abschnitts in `balance_sim.gd`. `URSACHE=1` zerlegt die Niederlagen vor dem Boss: Merkmale
    der tödlichen Gruppen gegen alle Gruppen, Verlauf, MP-Verbrauch, dazu dieselben Läufe mit
    Flucht bzw. ohne Stärken in Alltagskämpfen (Anteil der Sim-Spielweise).
    **Ziele von Lutz (2026-11-13)**, Ausstattung „standard“, alle Gruppen bekämpft, ein Abschnitt:
    Boss erreichen rund 95 / 85 / 70 % auf Stufe 30 / 50 / 100, Boss besiegen aus diesem Stand
    rund 90 / 70 / 50 %; Stufe 10 bleibt leicht, Bosse bleiben gefährlich.
    **Seit 2026-12-20** gilt für den Boss-Sieg ab Stufe 30: richtig gespielt (brechen, ansparen)
    7 bis 8 von 10, wer nur draufhaut höchstens 2 von 10 (vorher seit 2026-12-19: klug 40 bis
    50 %). Die folgenden Messstände stammen von vor den zäheren Kämpfen, den neuen
    Gruppen-Rollen und den harten Bossen (Abschnitt 5) und sind neu zu messen.
    **Ursache der Niederlagen vor dem Boss** (Messung vor dem Gruppen-Deckel): Die Party stirbt
    nicht an einem einzelnen Schlag, sondern mit leerem Mana. Rund 77 % der tödlichen Kämpfe
    beginnen mit unter 30 % MP (alle Kämpfe: 4 bis 10 %), sie dauern 7,5 Runden statt 3.
    Überrepräsentiert sind Gruppen mit viel HP: mindestens doppelt so viel wie die Party (Faktor
    2,3 bis 3,2), Fünfergruppen (2,6 bis 4,1), zwei Auren-Träger (3,2 auf Stufe 100).
    **Messstand 2026-11-13 nach dem Gruppen-Deckel** (60 Läufe je Zeile, „standard“, alle
    Gruppen; in Klammern vorher): Boss erreicht 100 (100) / 100 (95) / 85 (62) / 58 (30) % auf
    Stufe 10 / 30 / 50 / 100, Boss-Sieg 100 (100) / 97 (91) / 73 (70) / 40 (33) %, MP beim Boss
    84 / 81 / 73 / 42 %. Stufe 30 und 50 treffen die Ziele, **Stufe 100 verfehlt sie** (58 statt
    70, 40 statt 50): Mehr gibt das Dämpfen der Gruppen nicht her (Deckel 2,5 statt 3: 62 / 41 %),
    der Party geht dort das Mana aus (kaum Aufstiege, die auffüllen).
    **Messstand 2026-11-13 mit der Raststätte** (60 Läufe je Zeile, „standard“, alle Gruppen; in
    Klammern ohne sie, `RASTSTAETTE=0`): Boss erreicht 100 (100) / 100 (100) / 95 (85) / 77 (58) %
    auf Stufe 10 / 30 / 50 / 100, Boss-Sieg 100 (100) / 97 (97) / 89 (73) / 59 (40) %, MP beim Boss
    85 / 88 / 83 / 69 %. Die Messung führt seitdem die Materialien der Kampfbeute mit
    (`LootGenerator.roll_battle_loot`, Startbestand 0) und braut an der Raststätte am Ende jeder
    normalen Ebene reihum Mana- und Heiltränke, je den größten, den die Kräuter hergeben, solange
    Plätze frei sind (`Raststaette.brauen`). Im ersten Abschnitt fallen auf Stufe 100 im Mittel
    52 Heilkraut, 39 Manablüten und 40 Reinigungssalz (Stufe 30: 38 / 28 / 28); daraus werden
    7,7 Manatränke (6,6 große) und 9,9 Heiltränke (8,7 große), die Kräuter begrenzen, nicht die
    Plätze. Mit 10 Kräutern je Art als Startbestand (`KRAEUTER=10`): 95 / 93 % auf Stufe 50,
    82 / 65 % auf Stufe 100. **Stufe 100:** „Boss erreicht“ liegt am oberen Rand des Ziels (77 statt
    70), der Boss-Sieg 9 Punkte darüber (59 statt 50); **Stufe 50 liegt über dem Ziel** (95 / 89
    statt 85 / 70). Offene Entscheidung, ob das so bleibt.
    Der `balance_selftest` prüft Stufe 30 und 50 als Ziel-Korridore, alle übrigen Kennzahlen als
    Ist-Werte vom 2026-11-13 mit Toleranz; für Stufe 100 druckt er einen Abstand zum Ziel von mehr
    als 7 Punkten als Zeile „OFFEN: …“. Korridore und Ist-Werte bilden noch die Ziele und Regeln
    vor den zäheren Kämpfen und harten Bossen ab.
  - **Benutzerordner-Umleitung:** Die Godot-Prozesse des Testlaufs bekommen ein eigenes `APPDATA`
    (`build\testlauf\benutzer`, vor jedem Lauf geleert). `user://` liegt damit dort; die echten
    Spielstände und Einstellungen bleiben unberührt.
  - **Release-Schranke:** `EXE-bauen.bat` startet vor dem Export den vollen Testlauf und baut nur
    bei grünem Ergebnis (`EXE-bauen.bat schnell` oder `ohne-tests` für bewusste Schnell-Builds, in
    der Ausgabe als solche gekennzeichnet). Nach dem Export durchsucht `release-pruefen.ps1` die
    fertige EXE: KI-Brücke und Dev-Werkzeuge dürfen nicht vorkommen (Verbotsliste), Spielinhalt muss
    vorkommen (Pflichtliste als Gegenprobe). Was nicht in die EXE gehört, steht im `exclude_filter`
    von `export_presets.cfg`.

---

## 2. Helden & Charakteraufbau
- **Party:** bis zu 4 aktive Helden; in der Taverne bis zu 10 eigene Helden (Name, Farbe,
  Startwaffe aus 8 Ausstattungen). Alle starten gleich: Level 1, 5 Punkte auf jedem Attribut.
- **Attribute:** STR / INT / VIT / SPI / AGI / LCK, linear (1 Punkt = fester Bonus). Je Level 5
  frei verteilbare Punkte. Glück → Krit mit abnehmendem Ertrag (Asymptote 45 %).
- **Ausrüstung:** Waffe, Nebenhand/Schild, Helm, Rüstung, Handschuhe, Stiefel, 2 Ringe, Amulett.
  Zweihänder sperren die Nebenhand. Zweites Waffenset, frei wechselbar im Kampf.
- **Skill-Slots:** 2 + 1 je 5 Level (seit 2026-12-09, vorher 1 + 1 je 5) (höchstes je erreichtes Level zählt). Weitere Bauten liegen im
  Rezeptbuch.
- **Rolle** entsteht nur aus Ausrüstung, Punkten, Waffen-Training und Skills — keine Klassen.

### Waffen-Training & Meisterschaft
- Je Level +2 Trainingspunkte (auf Level 50 und 100 je +1) = genau zwei volle Bäume bis Level 100.
- 81 Waffen-Klötze, 7–12 je Waffe, Schwellen 3 bis 100, nur mit der Waffe nutzbar; der höchste
  jedes Baums ist Kern (★). Dazu %-Passive an den Zwischen-Schwellen.
- **Meisterschaft:** Baum auf 100 → Rolle im Meisterschafts-Slot, wirkt mit jeder Waffe und
  stapelt mit der eigenen (Klingenmeister +20 % Parade, Schattentänzer +1 Hieb, Schlächter ×1,5
  unter 50 % HP, Erdbrecher +15 % Betäubung, Adlerauge Krit ×2,5, Belagerer +30 % Durchschlag,
  Erzmagier/Heiliger +50 % Signatur/Heilung, Bollwerk +25 % Block).

### Wiedergeburt
- Ab Level 100 zurück auf Level 1. Es bleiben: Waffen-Training, Meisterschaft, freie Skillpunkte,
  Skills, Ausrüstung und alle Freischaltungen (sie hängen am höchsten je erreichten Level).
- Je Wiedergeburt +10 % auf alle Werte; nach der ersten +1 Sockel pro Skill. Kein XP-Bonus.
- **Taverne-Training nach Wiedergeburt (Lutz 2026-11-12):** bleibt möglich, ist aber eine Goldsenke.
  Level unter 100 kosten × 10^Wiedergeburten (Deckel ×10^9, `GameState.training_aufpreis`), Level ab
  100 den Grundpreis; Helden ohne Wiedergeburt zahlen unverändert. Kein neues Speicherfeld: Es zählt
  der Zähler im Moment des Kaufs. Zielgröße auf Karte 105: 1→100 kostet das Gold von ~145 normalen
  Kämpfen nach der ersten, ~1.450 nach der zweiten Wiedergeburt (ohne Aufpreis ~15; ohne
  Itemverkauf gerechnet, Modellrechnung mit 16 Gruppen je Ebene). Die Taverne zeigt den Aufpreis als
  Zeile am Helden, Preise mit Tausendertrennung, und kauft bei einem Preis mit Aufpreis erst beim zweiten Druck. Das
  kostenlose Mittraining der Bank bleibt unverändert, auch für Wiedergeborene.

### XP & Grind
- XP wird auf die Helden im Kampf geteilt (Gefallene bekommen ihren Anteil).
- **Nachzügler-Bonus:** bei unterschiedlichen Leveln bekommt der niedrigste Held 50 %, die anderen
  teilen sich den Rest. Level-Faktor: −8 %/Level unter dem Gegner (min. 10 %), +5 %/Level darüber
  (max. +50 %).
- **Bank:** 10 % Mittraining bis 5 Level unter dem Schwächsten der Party; Taverne-Training gegen
  Gold auf dieselbe Grenze (für Wiedergeborene Level unter 100 ×10 je Wiedergeburt, siehe
  Wiedergeburt). Wer einen Helden gezielt leveln will, setzt die anderen auf die Bank.
- XP-Bedarf = quadratische Grundkurve × max(0,22; 0,42 × (Level/10)^1,15) × früher Aufschlag.
- **Gleichmäßiger leveln am Anfang (Lutz 2026-12-09):** Level 1 bis 34 kosten mehr XP
  (`Combatant.XP_FRUEH`: ×2,6 bis ×4,3 bis Level 10, läuft bis Level 35 auf ×1 aus). Vorher stieg die
  Party bis Stufe 20 rund 2,5 bis 3,7 Level je Abschnitt, jetzt rund 1,5 (Stufe 10 1,4 · 30 1,4 mit
  jeder 2. Gruppe). Die Zahlen für Stufe 10 und 30 im nächsten Punkt sind der Stand davor. Offen:
  Skill-Plätze und Sockel früher freischalten, damit der langsamere Anfang nicht zäh wird.
- **Ziel-Tempo:** bis ~Stufe 45 hält man mit den Belohnungskarten mit, ab Stufe 50 beginnt der Grind.
  Level pro Lauf auf eigener Stufe (4er-Party, jede 2. Gruppe): Stufe 10 ~3,7 · 30 ~3,2 · 50 ~2,0 ·
  100 ~0,7 (Wächter `balance_selftest`). Diese Ziele gelten für das Modell vor den endlosen Ebenen
  (ein Lauf = 1 bis 5 Ebenen je Kartenstufe, ohne Boss, XP von Hand nachgerechnet). Im Endlosmodell
  bringt ein Abschnitt (jede 2. Gruppe zweier Ebenen und der Boss, mit den XP-Funktionen des Spiels
  gerechnet): Stufe 10 3,1 · 30 1,6 · 50 0,9 · 100 0,3 Level (Ist 2026-11-13, als Wächter
  festgeschrieben, kein Ziel). Ziele für das Endlosmodell stehen aus. Die Spielzeit in Stunden muss nach der Umstellung auf
  weniger Gegner (2026-10-17) neu gemessen werden — vorher lagen auf hohen Stufen 60+ Gruppen pro Ebene.

---

## 3. Skill-Bau (Kern)

### Grundidee
Jeder baut seine Skills selbst — begrenzt durch Sockel und Freischaltungen. Keine fertigen
Muster als Klotz (Streuung, Hagel, Kette …) und kein reiner „+Schaden“-Klotz: Muster entstehen aus
Grundbausteinen, jede Eigenschaft hat einen Preis. **Der Schaden steckt in der Waffe**, Klötze
bestimmen nur, *wie* er geliefert wird.

### Klotz-Kategorien
1. **Quelle** (mind. 1): **Waffenangriff** (physisch, Schaden + Schadensart + Besonderheit der
   Waffe) oder **Zauber** (Zauberschaden der Waffe + INT). Hybrid Waffe + Zauber ist erlaubt
   (zwei Treffer, beide Kosten). Dritte Quelle **Körper** (ab Level 3, MP wie Waffenangriff):
   gegen Gegner stumpfer Treffer aus `Max-HP × 0,09 + Rüstung × 0,08` (Rammstoß), mit
   Selbst/Verbündeter/Aura nur Effekte, Prozent-Effekte skalieren dann mit VIT statt SPI.
   Körper kombiniert sich mit keiner anderen Quelle und beschwört nicht.
   **Quell-gebundene Klötze** (`SkillBlock.quelle_noetig`, Tabelle `BlockLibrary.NUR_QUELLE`):
   nur Körper (und nur mit Selbst/Verbündeter/Aura) — Schutzwall, Deckung, Provozieren, Eiserne
   Abwehr, Lebensgabe, Innere Ruhe, Zorn · nur Waffenangriff — Manaraub, Rückschlag · nur Zauber —
   Wiederbeleben, Schweigen, Zauberspiegel. Alles andere geht mit jeder Quelle (Waffenangriff +
   Selbst-Heilung/-Stärkung über Anwender-Effekte bleibt möglich, wie in DQ). Alte Skills, die die
   Regel verletzen, sind gesperrt (Grund steht dran) und lassen sich in der Werkstatt reparieren.
2. **Element** (max. 1): Feuer, Eis, Blitz, Gift, Heilig, Dunkel, Wasser (ab Level 8), Erde (ab
   Level 12) — am Zauber voll, an der Waffe als halber Zusatztreffer.
3. **Form** (max. 1): Alle Gegner / Verbündeter / Aura / Selbst / Beschwörung; Zielwahl
   (Zufallsziel, Wechselziel) zählt als Form. Waffenangriffe nur mit „Alle Gegner“.
4. **Effekte** (je einmal): Buffs, Debuffs, Schutz, Wiederbeleben, Betäuben … Ziel ist das
   Trefferziel oder (Figuren-Marke) Anwender, Party bzw. alle Gegner. Klötze wirken in Prozent
   (Schild = % Max-HP, Regeneration = % Max-HP/Zug, Wappnen = +% Rüstung).
5. **Eigenschaften:** Zusatztreffer (stapelbar, alle Treffer teilen sich 1 + 15 % je Zusatztreffer;
   mit Zufallsziel = Hagel, Wechselziel = Kette, Überschlag = Überschuss trifft den Nächsten).
   Mit Preis: Präzision, Wucht, Flinkheit, Aufladen, Sparsam, Blutpreis, Alles oder nichts,
   Durchschlag, Schwachstelle suchen, Überladung. Kombos: Ausnutzen, Entzünden, Nachsetzen,
   Zermalmen, Duell, Hinrichtung, Rache. Vollheilung (Kern, ab Level 25).
- **Treffer-Arten:** Krit ×1,5 · Schwachstelle ×2 · beides = Volltreffer ×4.

### Bauregeln
- **Sockel:** 3 auf Level 1, je +1 auf Level 4 / 18 / 30 / 50 (der erste seit 2026-12-09 auf 4 statt 8) und nach der ersten Wiedergeburt
  → max. 8. Gegner haben kein Sockel-Limit.
- Keine Werte-Anforderungen. Jeder Klotz einmal pro Skill (außer Zusatztreffer).
- **Gruppen (◆):** je höchstens ein Klotz (Quellen, Form/Zielwahl, Element, Varianten-Gruppen —
  `BlockLibrary.REGELN/GRUPPEN`). **Kern (★):** höchstens einer pro Skill.
- Regelwidrige alte Skills bleiben gespeichert und werden mit Grund gesperrt.

### Kosten statt Abklingzeit
`Kosten = (Σ Klotz-Grundkosten + Stat-Anteil je Quelle) × Form-Faktor × Π Kostenfaktoren`.
Effekte addieren flach, Eigenschaften multiplizieren und tragen einen Schadensfaktor.
- Waffen-Skills: 1 MP + 3 % der Max-MP, Schaden ×1,2 gegenüber dem freien Angriff.
- Zauber: 3 MP + 15 % INT. Ihre Stärke: Formen, Heilung/Support, volle Element-Signatur,
  magisch statt gegen Rüstung.

### Freischaltung
- **49 universelle Klötze** über das Charakter-Level — Level 1 das Fundament (Waffenangriff,
  Zauber, Selbst, Zusatztreffer, Feuer, Heilig), Level 2–20 jedes Level einer, danach alle 1–4
  Level bis Blutpreis auf 40. Reinigen (29) und Beschwörung (32) liegen seit „Beute und Fortschritt“
  dazwischen (vorher 50 und 60). Der Level-up nennt sie.
- **81 Waffen-Klötze** über das Waffen-Training (s. o.).

### Werkstatt (UI)
- Sockel-Grid mit Drag & Drop oder Klick; jeder Klotz hat ein 3D-Icon; Sockel färben sich beim
  Ziehen grün/rot (Grund im Tooltip). Regeln in `WerkstattLogik` (getestet).
- Live-Vorschau gegen eine Puppe, ausführlich über „Testen“. 22 Vorlagen, Reparieren alter Skills.
- Rezeptbuch mit beliebig vielen Bauten pro Held. Werkstatt öffnet auch im Dungeon (Taste K).

### Waffen-Besonderheiten
Gelten für jeden Waffenangriff: Dolch trifft doppelt (je 60 %) · Axt höchster Grundschaden und ×2,
danach erschöpft (Klotz „Unermüdlich“ hebt das auf, dann kein ×2) · Bogen 15 % Schwachstelle
(+Glück/3), Pfeile je 60 % · Armbrust durchschlägt 70 % Rüstung (20 % Waffe + 50 % Gattung) +
zweites Ziel mit 40 % · Schwert 20 % Parade · Hammer 15 % Betäubung · Offensivstab
Element-Signaturen +50 % · Heiligstab Heilung +50 % · Schild 25 % Block. Dolch-Kern
„Serienschlag“: +3 Treffer, jeder aufs selbe Ziel stärker.

---

## 4. Kampf
- Rundenbasiert wie Dragon Quest: **Befehlsphase** (alle Helden planen), dann handeln alle nach
  Zugreihenfolge (Geschick + Würfel). Zugleiste, Kampflog, Schadensvorschau, Typ-Chips.
- Aktionen: Angriff, Skills, Verteidigen, Konzentrieren, Waffenset wechseln, Fliehen.
- **Konzentrieren:** der nächste direkte Treffer macht +100 % je Zug (bis +200 %), die Wucht gilt für
  jeden Treffer der Aktion. Außer bei Bossen hebt er zusätzlich EINE Sache auf, mit jeder Waffe und
  jedem Element: seine Gruppen-Rolle, hat er keine, seine Eigenheit (die bringt ihn auch aus dem
  Tritt). Das gilt nur für das Hauptziel der Aktion, den ersten Gegner, den ein direkter Treffer
  trifft (das gewählte Ziel oder sein Beschützer, bei Zufallszielen der erste Getroffene), und nur
  einmal je Aktion, auch bei mehreren Hieben (Dolch, Bogen). Weitere Ziele (Blitz-Sprung,
  Armbrust-Durchschuss, Überschlag, andere Zufallsziele) und Flächentreffer heben nichts auf. Die
  Gegenwege über die Treffer-Art (Eigenheiten, z. B. Feuer gegen eine Eigenheit) wirken unabhängig
  davon bei jedem getroffenen Gegner.
- **Blitzsieg:** ein gewöhnlicher Kampf (kein Boss), gewonnen bis einschließlich Runde 2, gibt +30 %
  Gold (`Battle.blitzsieg_gold`), keine zusätzliche Erfahrung; das Ergebnisfenster nennt den Bonus.
- **Bedienung der Befehlsphase:** Jedes Menü (Befehle, Skills, Items, Ziele) startet mit Fokus. Die
  Abbrechen-Taste löst in Untermenü und Zielwahl „Zurück“ aus, in der Befehlsebene „Befehl ändern“;
  während der Runde und im Ergebnisfenster tut sie nichts. **Zeiger-Gedächtnis:** Je Held sind der
  letzte Befehl, Skill, Trank und das letzte Ziel (Gegner und Verbündeter getrennt) vorgewählt — nur
  der Startfokus, jeder Befehl wird weiter bestätigt. Geht der gemerkte Skill oder Trank gerade nicht
  (MP, falsche Waffe, verstummt, aufgebraucht), startet der Fokus auf „Angriff“; ist das gemerkte
  Ziel gefallen, auf dem ersten lebenden. Schalter „Zeiger merken“ (Optionen » Spiel, Standard an);
  das Gedächtnis beginnt in jedem Kampf leer. Host und Koop-Gast bedienen sich gleich.
- **Lesepause:** Vor jeder Aktion 0,9 s, am Rundenende 0,54 s (läuft mit dem Kampftempo). Die
  Bestätigen-Taste kürzt sie ab — getippt die nächste, gehalten jede —, solange kein Gast
  mitkämpft; die Effekte laufen immer ganz. Die Befehlsleiste nennt das während der Runde („E
  halten: Ablauf beschleunigen“). Danach verbraucht die Kampfszene die Taste 250 ms lang,
  in der Befehlsphase und im Ergebnisfenster: Der Druck, der noch eine Pause wegdrücken wollte,
  bestätigt nichts.
- **Erstschlag/Hinterhalt:** Kontakt mit dem Rücken eines Gegners → in Runde 1 handelt nur die
  Party; wird man von hinten erwischt, nur die Gegner. Mimics immer Hinterhalt.
- **Überlegenheit:** Party ≥ 8 Level über Karte → normale Gegner fliehen; Berühren = Sofortsieg mit
  halber XP und halbem Gold, ohne Items.
- **Niederlage:** zurück in die Stadt; XP, Beute und die Karte bleiben, nur der Besuch endet. Der
  Bildschirm sagt das in sachlichen Zeilen (was bleibt, „Wiedereinstieg ab Ebene N“ bei gesichertem
  Fortschritt, dass die Party geheilt wird) und zeigt erreichte Ebene und Lauf-Bilanz; Knopf „Zurück in die
  Stadt“. Der Gast im Co-op liest, dass der Besuch mit der Rückkehr des Hosts endet.

### Schaden & Verteidigung
- Achsen: physisch (Stich/Schnitt/Stumpf von der Waffe), magisch (Zauber ohne Element),
  elementar.
- **Rüstung prozentual:** Minderung = Wert ÷ (Wert + K), K = 8 × (Angreifer-Level + 5) × Weltkurve,
  max. 90 %. Tank (schwer) ~50 %, Robe ~20 %.
- **Magieschutz der Helden** = Σ Rüstung × Klassenfaktor (Robe ×4, Leder ×1,2, Kette ×0,6,
  Platte ×0,4).
- **Gegner-Rüstungsklassen:** Fell (Hieb ×1,25 / Stich ×0,6 / Stumpf ×1), Knochen (1 / 1,5 / 0,5),
  Kette, Platte, Leder — Anzeige z. B. „Rüstung −8-16 % (Stich ▲)“.
- **SPI = Support-Wert:** Heilung und Prozent-Effekte × (1 + SPI_roh ÷ (SPI_roh + 60)), max. ×2.

### Elemente & Signaturen
- Feuer: 70 % sofort als magischer Direktschaden (Magieresistenz, Krit, Konzentration wirken; Signatur
  zur Hälfte wie bei Eis/Blitz), 30 % der Stack-Zahl als Brand (Schaden = Stacks, danach halbieren;
  ignoriert Magieresistenz). `Battle.FEUER_TREFFER_ANTEIL` / `FEUER_BRAND_ANTEIL`.
- Gift: halbe Stärke von Feuer (Klotz ×0,5); davon 30 % sofort als magischer Direktschaden, 70 % als
  Stacks, die bis zur Kur bleiben (Tick ≤ 3 % Max-HP; Blutung ebenso). `Battle.GIFT_TREFFER_ANTEIL` /
  `GIFT_STACK_ANTEIL`. Gesteinskörper: weder Treffer noch Stacks.
- Feuer und Gift: Affix „+% Stacks“ wirkt nur auf den Stack-Teil; Konzentration, Stärken, Fluch und
  Markiert wirken nur auf den Direktteil. Konzentration wird von beiden verbraucht.
- Eis: Einfrieren oder Verlangsamen, Direktschaden ×1,3.
- Blitz: springt auf Nachbarn, Betäubungs-Chance, Direktschaden ×1,25.
- Heilig: Bonus gegen Untote, heilt Verbündete. Dunkel: Lebensraub + Fluch.
- **Wasser (2026-11-11):** magischer Direktschaden ×0,8 (`Battle.WASSER_SCHADEN`, Signatur zur Hälfte
  wie bei Eis/Blitz), legt 2 Züge „Durchnässt“ (`Enums.Status.DURCHNAESST`, heilbar: Trockentuch,
  Allheilmittel, Reinigen). Auf Durchnässte: Blitz-Direktschaden ×1,5, Einfrier-Chance ×2, Erde
  verlangsamt 2 Züge um 30 % („Schlamm“), Feuer legt nur 50 % Brand. Jeder Wassertreffer halbiert den
  Brand am Ziel. Wasser bleibt ein Angriffselement; auf Verbündete wirkt nur Heilig.
- **Erde (2026-11-11):** einziger Zauber, dessen Direktschaden gegen RÜSTUNG rechnet (Schadensart
  Stumpf, `Combatant.armor_against(BLUNT)`: Platte und Knochen ×0,5), Faktor ×1,0. Jeder Treffer
  zertrümmert 10 % Rüstung × Signatur im Zähler der Stumpf-Waffen (`armor_shred`, gemeinsamer Deckel
  50 %, `Combatant.ZERTRUEMMERN_MAX`). Es gilt, was an der Rüstung hängt (Durchschlag, Wappnen,
  Rüstungsriss, Schild-Block, Eiserne Abwehr, Zerschmettern von Eingefrorenen), und was am Zauber
  hängt (Zauberkraft, Element-Resistenz, Elementschutz/-schwäche, Zauberspiegel, Schweigen). Es gilt
  nicht: Magieresistenz, Magieschild/Magiebruch, Parade, Konter-Haltung, Stumpf-Eigenheit der Waffe
  und die Gegner-Eigenheiten gegen Waffen (Flatterhaft, Körperlos, Schildwall, Stachelpanzer, stumpfe
  Gegenwege; der Steinpanzer des Golems braucht weiter eine stumpfe Waffe).
- Gegner und die neuen Elemente: je 8 Schwächen und 8 Resistenzen in `EnemyLibrary.SCHWAECHEN`
  (Gepanzerte und Skelette sind über ihre Rüstungsklasse erdanfällig, nicht über die Tabelle). Nur
  ein Gegner-Skill nutzt sie (Blindolm „Wasserschwall“ ab Stufe 12). Erde wirkt kein Gegner: das
  Zertrümmern träfe die Heldenrüstung. Element-Schicht und Elementarsturm bleiben bei den
  bisherigen Elementen. Feuerseele: Gegenweg Eis
  oder Wasser.
- Element-Signatur additiv: Stab +50 %, Erzmagier +50 %, Element-Fokus +100 % = ×3.
- **Schwächen/Resistenzen** je Grundtyp ×1,5 / ×0,5 (`EnemyLibrary.SCHWAECHEN`); werden erst
  nach dem ersten Treffer sichtbar und dauerhaft im Bestiarium gespeichert.
- Brand auf Helden ≤ 10 % Max-HP pro Tick.

### Buffs & Debuffs (DQ9-Stufen)
Stärken, Wappnen, Magieschild, Elementschutz, Schwächen, Rüstungsriss, Verlangsamen, Magiebruch,
Elementschwäche stapeln zweimal (Stufe 2 = doppelt), danach nur Auffrischen. Deckel: Stärken 60 %,
Wappnen 100 %, Schilde 50 % (auch der Schild aus Überheilung, seit 2026-10-22).

### Schutzwall
Fängt alle Angriffe auf Verbündete ab, bei Flächen jeden Treffer einzeln; der Beschützer kann
daran sterben. Hält nur die Runde, in der er eingesetzt wird, keine Abklingzeit. Nur mit Körper
(früher Zauber).

**Rundenschutz (Schutzwall, Deckung, Eiserne Abwehr):** In der Befehlsphase geplant, stehen alle
drei ab Rundenbeginn, auch wenn der Wirker langsam ist. Bezahlt wird im eigenen Zug; fällt der Zug
aus oder scheitert der Skill (gefallen, betäubt, zu wenig MP, verstummt, etwas anderes getan),
fällt der vorab gestellte Schutz wieder weg. Aufgeladene Skills stellen ihren Schutz erst im
Folgezug.

### DQ9-Körper-Klötze (Stand 2026-10-19)
| Klotz | Herkunft | Wirkung |
|---|---|---|
| Deckung | Schild 8 | fängt in der Einsatzrunde alle Angriffe auf EINEN Verbündeten ab (geplant ab Rundenbeginn) |
| Provozieren | Level 5 | Gegner richten Einzelangriffe (Skills + Standardangriff) auf dich, 2 Runden |
| Lebensgabe | Level 13 | gibt 25 % deiner Max-HP (×VIT-Faktor) an einen Verbündeten, du behältst ≥ 1 HP |
| Eile | Level 15 | Stufen-Buff +25 % Tempo (Deckel 50 %), jede Quelle |
| Innere Ruhe | Level 17 | heilt 20 % Max-HP (×VIT-Faktor) und entfernt Leiden |
| Schweigen | Level 21 | Ziel kann keine Zauber-Skills einsetzen (Kontrolle: halbe Chance gegen Bosse) |
| Eiserne Abwehr | Schild 26 | −75 % physischer Schaden in der Einsatzrunde (geplant ab Rundenbeginn) |
| Zauberspiegel | Offensivstab 26 | gegnerische Zauber prallen auf den Zaubernden zurück (Effekte entfallen) |
| Rückschlag | Level 27 | Waffenangriff ×1,5, 25 % des Schadens treffen dich selbst |
| Manaraub | Bogen 12 | 12 % des Schadens kommen als MP zurück |
| Zorn | Axt 48 | jeder erlittene Treffer gibt eine Stufe Stärken (+15 %) |

Bewusst weggelassen: Sofort-Tod und Blenden/Treffsicherheit (passen nicht zu den Bosskämpfen).

---

## 5. Gegner & Bosse

### Aufbau (geschichtet)
- **33 Grundtypen** über 4 Biome (`scripts/data/enemy_library.gd`), plus Mimic (nur Risiko-Truhe).
- Schichten: 4 Regionsvarianten, 5 Element-Schichten (ab Stufe 2/3/5/7/9), 17 Klassenvarianten,
  6 Elite-Modifikatoren (Elite 25 %), Champion (8 % ab Stufe 5), 4 Anführer-Affixe (stärken jeden
  Zug ihre Gruppe, ×1,5 Beute/XP; Gegenmittel Klotz „Entzaubern“).
- **Gruppen-Deckel (2026-11-13, „Ausreißer-Gruppen dämpfen“):** In einer normalen Gruppe zählt
  jeder Gegner 1, mal die HP-Faktoren seiner Elite-Merkmale, Champion mal 1,5. Liegt die Summe
  über 3 (`EnemyFactory.GRUPPEN_DECKEL_HP`), sinken die HP aller Mitglieder im Verhältnis 3 zur
  Summe (vier gewöhnliche Gegner je ×0,75, fünf je ×0,6). Schaden, Größe, Merkmale und Züge
  bleiben; Bosse, ihre Begleiter und Metallschleime sind ausgenommen. Grund: Die Party verlor vor
  dem Boss gegen Gruppen, deren HP sich aus Größe, Champion und Merkmalen aufschichteten (lange
  Kämpfe, die das Mana aufzehren; Messung `balance_sim.gd` mit `URSACHE=1`).
- **Zähe normale Kämpfe (Lutz 2026-12-19):** weniger Gruppen je Ebene, dafür hält jeder normale
  Gegner mehr aus. Normale Gruppen haben ×0,9 HP und ×0,8 Schaden (`NORMAL_HP`, `NORMAL_SCHADEN`),
  dazu kommt der Zäh-Faktor bis ×2 HP und ×0,6 Schaden (`ZAEH_HP`, `ZAEH_SCHADEN`): Stufe 1 und 2
  ohne, danach linear, voll ab Stufe 8. Gegner mit fester HP-Zahl (Metallschleim) bekommen keinen
  HP-Zuschlag; von Gegnern im Kampf gerufene oder abgespaltene bekommen keinen Zäh-Faktor. Bosse
  und ihre Begleiter sind nicht betroffen.
- **Gruppen-Rollen (`scripts/combat/gruppen_rollen.gd`, Stand „Kampf, zweiter Teil“):** ab Stufe 4 hat
  eine normale Gruppe ab 2 Gegnern mit 65 % Chance genau ein Mitglied mit Rolle (steht im Namen,
  ×1,2 Beute). Gegenweg jeder Rolle: den Träger ausschalten (auch mit dem einfachen Angriff) oder die
  Rolle mit einem konzentrierten Treffer aufheben.
  - Leibwache: fängt mit 60 % einen Einzeltreffer auf jeden anderen Verbündeten ab (ohne
    HP-Schwelle); ein abgefangener Treffer richtet nur 50 % an. Flächen werden nicht umgelenkt.
  - Feldscher: heilt zu Zugbeginn den am schwersten Verletzten unter 80 % HP um 30 % seiner Max-HP.
  - Rufer: holt ab Runde 2 zu seinem Zugbeginn und danach alle zwei Runden einen Gegner seiner Art
    (so zäh wie die Gruppe, halbe Beute und XP), solange weniger als 5 Gegner stehen; insgesamt
    höchstens zweimal (`RUFER_MAX_RUFE`, sonst ließen sich XP und Beute endlos holen).
  - Parierer: dieselbe Angriffsart (Waffe oder Zauber) zweimal hintereinander macht beim
    Folgetreffer nur 40 % Schaden; gezählt wird jeder Treffer, auch innerhalb eines Mehrfachangriffs.
  - Schirmträger: solange er lebt, richten Flächen-Skills gegen seine Gruppe nur 50 % an.
  - Trommler: stärkt zu Zugbeginn die ganze Gruppe (Stärken 30 %, zweite Stufe 60 %); die
    Stärkung endet, wenn er fällt oder aus dem Kampf verschwindet (Stärkungen aus anderen Quellen
    bleiben); wer aussetzt, trommelt nicht.
  - Jäger (Lutz 2026-12-20): wo die KI ein Ziel wählt (freier Angriff, Skills mit gewähltem
    Einzelziel), ist es der lebende Held mit dem kleinsten HP-Anteil (Anteil, nicht Zahl;
    Gleichstand zufällig; Beschwörungen zählen nicht). Bei Skills mit wechselndem Ziel gilt das nur
    für den ersten Hieb; Flächen, Zufallsziel-Skills und alle anderen Entscheidungen der KI bleiben. Das Ziel
    ist vorhersehbar, die Gegenwege wirken wie bei jedem Einzelangriff, weil sie nach der Zielwahl
    greifen: Provozieren (Status Provokation geht vor), Deckung und Schutzwall (Schutz-Vormerken,
    `_apply_protection`), den Schwächsten heilen (das Ziel wechselt zum nächsten), den Jäger zuerst
    ausschalten oder seine Rolle mit einem konzentrierten Einzeltreffer aufheben. Angezeigt wird nur
    der Rollenname im Gegnernamen, keine Absicht. Der Jäger hat keinen Schadenszuschlag: gemessen
    ändert die reine Zielwahl die Zahl der Gefallenen um das 1,4- bis 1,9-Fache (siehe Messstand).
  - Messstand „Kampf aufbrechen“ (Kette von 10 normalen Kämpfen ohne Tränke, 80 Läufe, Stufe
    8/15/30/50): festes Muster (Tank greift an, Axt und Magier Skill 1, Heiler heilt unter 50 %,
    erstes Ziel) 6,5/7,0/6,0/6,3 von 10, Spielweise mit Rollenträger zuerst und Gegenwegen
    8,1/9,4/9,0/9,4, abwechselnd Konzentrieren und Angreifen 8,8/9,2/7,9/7,9. Einzelkampf mit dem
    festen Muster weiter 98 bis 100 %. „Rollenträger zuerst“ ändert die Rundenzahl deutlich nur beim
    Feldscher (−32 bis −42 %) und Rufer (−18 bis −21 %); Parierer, Schirmträger und Trommler liegen
    unter dem Richtwert von 25 %.
  - Messstand „Kampf, zweiter Teil“ (gleiche Kette, mit Jäger und der Konzentrieren-Regel „eine
    Sache“): Stufe 8 mit 200 Läufen festes Muster 6,7, kluges Spiel 8,4, abwechselnd Konzentrieren
    und Angreifen 8,4; Stufe 8/30 mit 80 Läufen festes Muster 6,8/6,4, klug 8,3/8,9, Konzentrieren
    im Wechsel 8,3/7,7. Das feste Muster liegt damit 1,5 bis 2,5 unter dem klugen Spiel,
    Konzentrieren im Wechsel nicht darüber. Einzelkämpfe mit dem festen Muster: 98,5/99,0 % Sieg.
    Die Gegenwege gegen den Jäger (Kämpfe mit mindestens einem Gefallenen, Start mit 50 % HP, 250
    Gruppen, Stufe 8/30/50): ohne Jäger 6,0/4,0/9,6 % (kluges Spiel), mit Jäger ignoriert
    11,2/5,6/14,4 %, Schwächsten heilen 8,8/5,6/14,4 %, Jäger zuerst ausschalten 8,8/5,6/14,0 %,
    Tank mit Schutzwall 2,8/1,6/4,4 %. Von den Gegenwegen wirkt „deutlich“ nur der Schutzwall; in den
    kurzen Kämpfen (2 bis 4 Runden) bleibt dem Heilen und Zuerst-Ausschalten wenig Zeit. Ein
    Schadenszuschlag von 40 % auf den Jäger (nur zur Probe, nicht eingebaut) hob die Spreizung
    zwischen Ignorieren und Behandeln nur leicht und machte das feste Muster auf Stufe 50 deutlich
    gefährlicher (32,8 statt 19,6 % der Kämpfe mit Gefallenen).
- **Sondergegner:** Güldener 3 % (Gold ×6, XP ×1,5), Strahlender 3 % (XP ×8), Kartenhüter 1 % ab
  Stufe 4 (Schatzkarte episch/legendär).
- **Untot-Tag** (Skelett, Kultist, Geist, Nekromant) → Heilig-Bonus.
- 50 Grund-Skills + 56 Kombo-Skills, alle aus dem Klotz-System der Spieler gebaut.
- **KI:** gemeinsame Routine (heilen unter 50 %, sonst Buff/Beschwörung, sonst Angriff) mit
  schlauer Zielwahl (Hinrichtung auf wenig HP, Elemente auf Schwächen).
- **Eigenheiten (2026-10-17):** jeder normale Grundtyp hat eine eigene Kampfregel
  (`scripts/combat/eigenheiten.gd`, 30 Stück, z. B. Rudel, Taschendieb, Teilung, Flatterhaft, Netz,
  Gesteinskörper, Wiederkehr, Körperlos, Totenruf, Feuerseele, Neun Leben, Fluchspiegel). Keine
  Vorab-Anzeige; nach dem ersten Auslösen im Tooltip und Bestiarium (`GameState.eigenheit_wissen`).
- **Gegenwege (2026-11-02):** jede Eigenheit hat einen Gegenweg über Schadensart, Waffe oder Element
  (`Eigenheiten.KONTER`): ein Helden-Treffer der passenden Art hebt sie für den Kampf auf (Feuer » Rudel,
  Stumpf » Gesteinskörper, Schnitt » Schildwall, Fernkampf » Taschendieb …), einige tragen ihn in der
  Regel selbst (Flatterhaft, Regeneration, Wiederkehr, Stachelpanzer). Text im Tooltip/Bestiarium.
- **Aus dem Tritt:** jedes Aufheben steht im Log (auch bei noch unentdeckter Eigenheit, die damit
  entdeckt ist; für den Händler-Auftrag „Eigenheit auslösen“ zählt das Aufheben nicht) und als
  Wort über der Figur; der Gegner nimmt ab der folgenden Aktion bis zum Ende
  der nächsten Runde +30 % Schaden aus direkten Treffern (`Battle.TRITT_PROZENT`, Zustandszeichen
  über dem Kopf). Nicht für Bosse.
- **Höhlen-Familie (2026-11-02):** Grubenratte (Seuchenbiss), Kristallkäfer (Kristallpanzer: Zauber
  halb), Blindolm (Häutung) und die Kristallkönigin als Höhlen-Boss (Gefolge aus Kristallkäfern).
- **Gegner-Schere:** zusätzlich zur Weltkurve ab Stufe 25 (`BRUTAL_RAMPEN`), wirkt voll auf HP,
  halb auf Schaden.
- Dynamischer Bestand: Gegner ziehen nach 2–4 min weiter, freie Plätze werden weit weg neu besetzt.

### Bosse
- **Frühe Bosse als Hürde (Lutz 2026-12-09), kürzer statt zäher (2026-12-11):**
  `EnemyFactory.BOSS_FRUEH` führt je Stufe getrennt einen HP- und einen Schadensfaktor (Stufe 3 bis
  39). Weniger Boss-HP (×0,55 bis ×1,15), mehr Boss-Schaden (×1,7 bis ×2,76): Ein früher Bosskampf
  dauert rund 10 bis 12 statt 14 bis 19 Runden. Ziel unter Stufe 30 bleibt rund 90 % Boss-Sieg über
  einen Abschnitt mit Tränken (gemessen 85 bis 100 %). Ohne Tränke im Einzelkampf: Stufe 10 rund
  36 %, Stufe 30 rund 65 % (vor den harten Bossen). Sofort-Tode von Nicht-Tanks aus voller HP: auf
  Stufe 50 und 100 jetzt 14 bis 19 % der Treffer (Grenze im Test 20 %). Stufe 1 und 2 bleiben leicht.
- **Harte Bosse (Lutz 2026-12-19):** ab Stufe 30 haben Bosse deutlich mehr HP und Schaden (der
  Anstieg beginnt schon darunter). `EnemyFactory.BOSS_HAERTE` führt Stützstellen je Stufe mit
  getrenntem HP- und Schadensfaktor (dazwischen linear, darüber gleich). `BOSS_TYP_SCHADEN` gleicht
  den Schaden je Boss-Typ aus, `BOSS_TYP_LEBEN` die HP (nur Schattenbestie); beides voll ab Stufe
  30, bis Stufe 20 ohne Wirkung.
- **Messstand 2026-12-20** (Einzelkampf, Befehle vor der Runde, Standard-Tränke): Stufe 30 auf
  gleichem Level richtig gespielt 68 %, nur stärkster Angriff plus Heilen 14 %; mit zwei Leveln mehr
  (Stand nach einem Abschnitt) 68 gegen 27 %; Stufe 50 mit einem Level mehr 78 gegen 30 %. Ein
  Kampf dauert 10 bis 12 Runden. Der Abschnitts-Simulator entscheidet erst im eigenen Zug und
  kommt auf Stufe 30 und 50 auf rund 90 %.
- 12 Grundtypen können Boss sein, 3 nur als Boss (Schleimgott, Todesmeister, Dämonen-König).
- **Signaturen** ab Stufe 3: Wut (Bär), Steinpanzer (Golem), Regeneration (Troll), Beschwören
  (Kultist, Nekromant), Gefolge (Hexenmeisterin, Verfluchter Bock, Kristallkönigin: Phase 2 ein,
  Phase 3 zwei Begleiter), Haltung (Schattenbestie), Verschlingen (Schleimgott).
- **Boss-Ruf (2026-11-02):** Begleiter passend zum Boss aus dem Biom (`EnemyFactory.BOSS_RUF`),
  höchstens 8 Gegner, eine Logzeile je Begleiter.
- **Boss-Aufstieg (2026-11-02):** ab Kartenstufe 50 je Schwelle (50/100/150/200, dann alle 50)
  eine Stärke aus dem Baukasten, je Karte fest: vierte Phase (15 %), Kombo aus dem Biom, zweite
  Signatur-Stufe oder Aufladung alle 3 Züge. Sim (N=200, gleiches Level): 50 » 87→86 %,
  100 » 73→67 %, 150 » 64→58 %, 200 » 80→74 %; unter 50 unverändert.
- **Brechen und entladen (Lutz 2026-12-20):** Ein Bosskampf soll Entscheidungen verlangen, nicht nur
  dauern; nur auf die Aufladung zu verteidigen ist Reagieren, keine Strategie, und kein Boss darf
  neue Skills voraussetzen. Jeder Boss hat **Standfestigkeit** (`Battle.STAND_PUNKTE` = 12): jeder
  direkte Treffer nimmt 1, eine Element-Schwäche 2, Brand/Gift/Blutung nichts. Solange er steht,
  erleidet er oberhalb von Stufe 10 weniger Schaden (gleitend bis ×0,5 ab Stufe 30). Bei 0 verfällt
  seine Aufladung, und in der **nächsten** Runde taumelt er: kein Zug, ×3 Schaden. Danach ist die
  Leiste wieder voll. Weil das Fenster erst mit der nächsten Runde beginnt, steht es beim Befehlen
  fest und gibt jedem Helden genau einen Zug. **Konzentrieren** gibt dafür +100 % je Zug (bis +200 %,
  vorher +50 %). Die Entscheidung je Runde: brechen, ansparen oder heilen.
- **Aufladung:** alle 4 eigenen Züge ein angekündigter Flächenangriff (×1,25), Betäuben oder Brechen
  verhindert ihn.
- **Bannwelle** ab Stufe 20: hebt Helden-Buffs auf und Boss-Debuffs ab, sobald sich das lohnt.
  Konzentration lässt sie stehen und zählt nicht als Anlass.
- **Vernichtende Treffer:** +10 % Krit, Krit ×2. Kontrolle: halbe Chance, +50 % Resistenz je Erfolg.
- Nachschub-Wellen bei 66 % und 33 % HP.
- Werte: HP ×6 (Rampe +1,2 %/Stufe von 10 bis 60), Schaden ×1,9 (Rampe bis ×2,5 auf 60), dazu die
  Faktoren aus `BOSS_FRUEH`, `BOSS_HAERTE` und `BOSS_TYP_SCHADEN`.
- **Messstand 2026-10-16** (Sim, gleiches Level, vor den harten Bossen): Sieg 80–98 %, Tod in
  45–90 % der Kämpfe, Wiederbelebung 0,6–2,4/Kampf, One-Shots Magier 2–12 %, Heiler 0–4 %, Tank 1–6 %; Tank fängt
  55–63 %; 7–15 Runden. Rückstand: Stufe 50 mit Lv 45 ~42 %, Stufe 100 mit Lv 95 ~62 %.

---

## 6. Dungeons & Karten
- **Weniger Gruppen (Lutz 2026-12-11, erneut 2026-12-19):** je Ebene 4 + 2 je Größenstufe, also
  4–12 (`DungeonGenerator.GRUPPEN_BASIS`; bis 2026-12-19 6 + 2, bis 2026-12-11 8 + 2). XP, Gold und
  Beute je Ebene bleiben (`DungeonGenerator.beute_faktor`); die normalen Kämpfe sind dafür zäher
  (Abschnitt 5).
- **Auftakt:** Auf der Startkarte stehen auf Ebene 1 und 2 nur 3 Gruppen mit entsprechend mehr Ertrag.
- **Wiedereinstieg:** Wer eine Boss-Ebene erreicht hat, steigt nach einer Niederlage auf ihr wieder
  ein (nur Karten im eigenen Lager).
- **Nächstes Ziel sichtbar:** Die Dungeon-Kopfzeile nennt die nächste Boss-Ebene, der Level-Aufstieg
  die Klötze der nächsten Freischaltung.
- **Karten** sind gespeicherte, wiederholbare Dungeons: Stufe = Gegnerlevel, Biom, Rarität
  (5 Stufen), 0–2 Karten-Affixe (Reich, Bevölkert, Schatz, Elitär, Uralt, Gefährlich), fester
  Seed. Legendäre Karten mit mitwachsendem Boss, Schatzkarten.
- **Legacy-Boss (`DungeonCard.LEGACY_*`, Deckel 2026-12-21):** Jeder besiegte Boss der legendären
  Karte (`times_completed`) macht ihre Bosse +2 Stufen stärker (`LEGACY_STUFEN_PRO_ABSCHLUSS`, Deckel
  +40) und gibt ihm +15 % Beute (`loot_mult`: Gold, Fund- und Materialchance) und +10 % XP
  (`LEGACY_BEUTE_PRO_ABSCHLUSS`, `LEGACY_XP_PRO_ABSCHLUSS`). Alles wächst nur bis
  `LEGACY_BELOHNUNG_DECKEL` = 20 besiegten Bossen, dem Stand, an dem auch der Stufenbonus +40
  erreicht (Beute ×4, XP ×3); danach bleibt der Boss, wie er ist. `legacy_beute_faktor()` und
  `legacy_xp_faktor()` rechnen das, `EnemyFactory.make_encounter` setzt sie. Vorher (0,20 / 0,15 ohne
  Deckel) stieg die Belohnung bei gleich starkem Boss unbegrenzt (100 Bosse: ×21 Beute, ×16 XP) und
  ließ sich auf derselben Karte farmen. Der Beute-Deckel je Kampf (`FUND_DECKEL`) fängt das nicht ab:
  Gold und Material wachsen mit `loot_mult` linear, und Teile mit Boss-, Regelbruch- oder
  Wandel-Affix (`BeuteFilter.ist_besonders`) wandelt er nie in Gold um. Messung `balance_sim.gd`
  mit `LEGACY=1` (Mittel über 24 Karten, Boss auf Ebene 3, Helden auf der Gegnerstufe): besondere
  Teile je Boss bei 0 / 10 / 20 / 100 Bossen vorher 0,85 / 1,5 / 2,3 / 8,2, jetzt 0,85 / 1,35 / 1,9 /
  1,9; Gold des Bosses auf Stufe 30 bei 100 Bossen vorher 80 000 (3,7 normale Kämpfe), jetzt
  17 000 (0,8); XP-Anteil des Bosses am Abschnitt (Stufe 10) 74 % auf 47 %. Die Beute-Schritte sind
  auf höchstens rund 2 besondere Teile je Boss am Deckel gewählt. Dass der Boss auf einer
  niedrigen Karte schon bei 20 Bossen fast die Hälfte der Abschnitts-XP trägt, liegt am Stufenbonus
  (+40 Stufen, XP wächst mit dem Gegnerlevel) und den Begleitern, nicht am XP-Faktor: ohne
  ihn (gerechnet) bliebe der Anteil bei 37 %. Je Held bringt ein Boss auf dem eigenen Level am Deckel 3 bis 9 %
  einer Stufe (Stufe 60 bis 10).
- Nach einem Abschluss gibt es eine neue Karte (Stufe ±, steigt ~2,5 Stufen pro Lauf).
- **Kartenlager:** 25 Plätze, gegen Gold erweiterbar (+5), Favoriten, Notizen, Archiv (15).
- **Biome:** Wald ab 1, Höhle ab 3, Ruinen ab 5, Krypta ab 7, Höllenschlund ab 20 — alle bleiben im Pool.
- **Höllenschlund** (2026-11-02, `Enums.Biome.INFERNAL` = 4, hinten angehängt): Endspiel-Biom der
  Dämonen (Region +8 % HP, +8 % INT). Grundtypen: Klein-Dämon (auch weiter in der Krypta),
  Dämonenjäger, Dämonenbeschwörer, neu Peiniger (Nachtjäger, ab Stufe 1, damit Wunsch-Karten
  Gegner haben) und Aschekoloss (Stachelpanzer, ab Stufe 8, auch Boss mit Gefolge); Bosse
  Dämonen-König und Aschekoloss (Boss-Beute aus dem Pool des Dämonen-Königs). Orte Schlund/
  Krater/Kessel, eigene Musik (`hoelle`, `kampf_hoelle`), Werkstoffe Erz/Kristall beim Händler.
  Eigener Biom-Wurf aus dem Karten-Seed (`CardFactory.SPAETE_BIOME`): die Würfelfolge der vier
  Grund-Biome bleibt je Seed gleich, ab Stufe 20 wird etwa jede 5. Karte zum Höllenschlund.
- **Karten-Varianten** (2026-11-02): Präfix, Suffix und Seed wandeln die Optik ab (STIL-3D.md 5b),
  der Ort neigt den Grundriss — nur Anzeige bzw. nur neue Karten (`grundriss_version` 1).
- **Ebenen:** Stufe 1–4 eine, je 4 Stufen eine mehr (max. 5) normale Ebenen. Dahinter liegt eine eigene
  **Boss-Ebene** (seit 2026-10-24): ein 3 Felder breiter Gang (28 nach rechts, 10 nach oben, in Stufen) mündet in einen 9×9-Raum, in dem der Boss
  steht. Sonst nichts darauf: keine Gegner, Truhen, Events, Tresor, Deko, kein Nachschub. 3 Ebenen = 3 normale + Boss-Ebene.
  Optik (reine Darstellung, Grundriss unverändert): Arena mit Bodensiegel, Feuerschalen und Boss-Aura,
  Fackeln und Banner im Gang (STIL-3D.md 5b).
  Der Boss behält das Level der tiefsten normalen Ebene (`EnemyFactory.make_encounter` kappt den Ebenen-Bonus).
  Die Figur im Raum ist immer der Boss des Kampfs (`EnemyFactory.boss_figur_id`, gleiche Stufe und Fallback).
  Phasenwechsel (66 %/33 %): Beben, Aufglühen, Banner „Phase 2/3“ und eigener Klang, auch bei Co-op-Gästen.
  Bosskampf-Optik (STIL-3D.md 7c): Boss-Banner als Letterbox (oben Name, unten Eigenheiten), die
  Kampfhalle dunkelt ab, roter Spot auf dem Boss; jede Phase schlägt kurz hell auf und färbt die
  Halle röter — reine Stimmung, nie eine Absichtsanzeige.
- **Serie (Lutz 2026-11-12, `DungeonGenerator.SERIE_*`, `GameState.serie`):** Zahl der Bosse dieses
  Laufs, nach denen die Party im Rastlager „Weiter hinab“ gewählt hat (`current_run["serie"]`,
  gespeichert, alte Stände 0). Je Stufe +10 % XP und Beute (Gold, Item- und Material-Chance besiegter
  Gegner, Gold aus Truhen, Tresor, Risiko-Truhe, Opferstein), Deckel +50 % ab Serie 5; gezählt wird
  weiter. Unberührt: Medaillen, Runen, Boss-Affix-Chance, garantierte Boss-Items, Legacy.
  Belohnungskarte: je Stufe fällt die schlechteste Kartenstufe weg, gerechnet ab der Gegnerstufe der
  besiegten Boss-Ebene (ohne Serie wie bisher −2 bis +5 um die Kartenstufe); die Höchststufe bleibt
  +5, die Seltenheit würfelt wie bisher. Ein Boss zählt nicht, wenn der stärkste Held im Kampf den
  Gegnern der Ebene 8 oder mehr Level voraus war (`UEBERLEGEN_AB`; beim Bosssieg entschieden und als
  `boss_zaehlt` im Lauf gemerkt) — die Serie bleibt dann stehen. Sie endet mit dem Lauf (Stadt,
  Niederlage, Verlassen) und ruht im Co-op (kein Bonus, kein Chip, kein Zählen). Anzeige: HUD-Chip,
  Zeile im Rastlager, im Sieg-Fenster und bei der Belohnungskarte; Niederlage und Verlassen nennen
  das Ende. Bekannte Grenzen: Fenster-X im laufenden Bosskampf und eine Slot-Kopie sichern die
  Serie; mit hoher Serie lässt sich auf einer Ebene beliebig lange weiterkämpfen (Nachschub).
- **„Dungeon abgeschlossen!“** zeigt die Bilanz des Laufs (`current_run["bilanz"]`): Kämpfe, XP, Gold,
  Items nach Seltenheit, Mini-Medaillen, Materialien, Level-Aufstiege, Dauer. Läufe aus älteren
  Ständen: Teil-Bilanz ab dem Laden.
  Erste Karten (Stufe 1–2) haben weder Eliten noch Boss-Merkmale noch Mimics.
  3 Layouts (Höhlen, Räume, Tunnel), Größe 48×36 wachsend bis 88×76.
- **Gegnerdichte:** Gruppen je Ebene siehe „Weniger Gruppen“, dazu Bevölkert +2 bzw. Weitläufig +2.
  Ausgleich `DungeonGenerator.beute_faktor`: XP, Gold und Drop-Chancen normaler Gegner steigen so,
  dass eine Ebene so viel abwirft wie früher mit 6 + Stufe + 2 je Größenstufe Gruppen, mindestens
  wie mit 8 + 2 je Größenstufe (Faktor ×2 auf Stufe 1, ×2,5 auf 10, ×5,7 ab 54). Drop-Chancen über
  100 % geben mehrere Drops. Bosse unverändert.
- **Besondere Ebenen (`scripts/dungeon/ebenen_arten.gd`):** ab Ebene 4 etwa jede 6. normale Ebene
  (fest je Karte, nie die Boss-Ebene): Schatzebene (dreifache Truhen, ein Drittel der Gruppen,
  mindestens 2), Arena (drei Wellen mit 1 / 2 / 3 Gruppen; Treppe und Beute-Truhe erst nach der
  letzten), Labyrinth (halb so viele Gruppen, mindestens 3, große Truhe abseits), Dunkle Ebene
  (Gegner eine Stufe höher, Truhen eine Seltenheit besser).
- **Ereignisse:** 4 Schreine (Heilung, Mana, Kraft, Schutz), Opferstein (15 % HP je Held für Beute) — alle per [E];
  Heil-/Manaschrein wirken nur, wenn jemandem HP/MP fehlen, sonst bleiben sie stehen (seit 2026-10-22),
  Risiko-Truhe (50 % Beute + Medaille, 50 % Mimic).
- **Seltene Ereignisse (2026-11-02, `scripts/dungeon/dungeon_ereignisse.gd`):** eigener Würfel je Ebene.
  Fahrender Händler (ab Stufe 3, 18 % je Ebene): 3–4 Tauschangebote nach Biom und Kartenstufe
  (Werkstoff 3:2, Veredeln 4:1, Kräuter gegen Tränke, ab 10 manchmal Belebungselixier), je eines
  einmal; Tränke gehen in freie Plätze der Helden-Inventare, sonst ist das Angebot gesperrt. Gefangener Held (ab Stufe 5, 6 % je Ebene): Wächter-Kampf (Gruppe der Ebene), danach
  prozeduraler Held (Name, Werte nach Loadout, Ausrüstung Magisch–Episch) auf der Bank, Level =
  Kartenstufe ≤ höchstes Party-Level; nicht bei 10 Helden. Beides nur im eigenen Spielstand.
- **Raststätte (Lutz 2026-11-13, `scripts/dungeon/raststaette.gd`, Fenster
  `scripts/ui/raststaette_fenster.gd`):** auf jeder normalen Ebene genau eine (nicht auf der
  Boss-Ebene), 3 bis 8 Wegfelder vor der Treppe, per [E]. Eigener Würfel je Ebene und hinten
  angehängt (`EventType.RASTSTAETTE`): Layout, Gegner, Truhen und alte Ereignisse bestehender Karten
  bleiben gleich (Prüfsumme im `dungeon_selftest`). Ein Ort mit mehreren Funktionen, je eine als
  Reiter (`RaststaetteFenster.funktionen()`; eine weitere Funktion ist ein weiterer Eintrag). Heute:
  **Brauen** (alle Rezepte des Alchemisten aus `GameState.materials`; der Trank geht in das Inventar
  eines Helden nach Wahl, ein voller Held ist kein Ziel; Zutaten-Tränke des Allheilmittels kommen aus
  den Helden-Inventaren, zuerst beim Ziel-Helden) und **Umpacken** (Tränke zwischen den Helden).
  Der Vorrat bleibt gesperrt (`vorrat_erreichbar`). Sie heilt nicht, füllt kein Mana, wird nicht
  verbraucht und hat keinen eigenen Zustand im Spielstand. Kein echtes Licht (Licht-Pool), nur
  Lichtsäule und Bodenglühen wie jedes Ziel. Nur im eigenen Spielstand, nicht im Koop. Nicht zu
  verwechseln mit dem Rastlager (Bildschirm nach dem Boss).
- **Besondere Dungeons (2026-10-17, `scripts/dungeon/sonderregeln.gd`):** ab Stufe 3 trägt eine Karte mit
  8–25 % (nach Rarität) eine Sonderregel: Elementarsturm (alle Gegner ein Element, +25 % Beute),
  Totenreich (alle untot, +15 % HP, +30 % XP), Jagdgebiet (Elite-Anführer, Champions ×2, +40 % Beute),
  Riesenwuchs (≤ 2 pro Gruppe, +80 % HP/XP/Beute, +25 % Schaden), Manaflut (MP-Kosten ×0,5 für alle),
  Schatzfieber (Truhen ×2, jede 4. ein Mimic).
- **Kampfregeln (2026-11-02):** Ausweglos (kein Fliehen, +20 % Beute, ab 15), Wachsamkeit (Rundumsicht,
  kein Erstschlag, +15 % XP, ab 20), Polarität (Schwäche ×2, Resistenz ×0,25, +15 % Beute, +10 % XP,
  ab 25), Kampfrausch (kein Verteidigen, Konzentrieren +100 %/Zug bis +300 %, +20 % XP, ab 30),
  Versiegelte Taschen (keine Items im Kampf, +25 % XP, +15 % Beute, ab 35), Nachschub (Gefallene mit
  40 % ersetzt, höchstens 2, nicht im Bosskampf, +15 % XP, ab 40). Ab Stufe 50 +15 % Regel-Chance
  (+0,2 %/Stufe, höchstens +30 %) und mit 25–45 % eine zweite Kampfregel (`sonderregel_2`).
- **Tresor (Ebenen-Ziel):** ab Stufe 2 auf ~25 % der Ebenen (Sonder-Dungeons 50 %), eigener Würfel. Ein
  Gegner der Ebene trägt den Schlüssel (schwebt über ihm, zieht nicht weiter); Sieg über ihn = Schlüssel.
  Inhalt: episch (20 % legendär), 5× Truhen-Gold, 1 Mini-Medaille.
- Anschleichen: ruhende Gegner sehen nur nach vorn (±110°) plus Hörradius.

---

## 7. Beute & Wirtschaft
- **Klotz-Affixe früher (2026-12-11):** Affixe, die auf früh verfügbare Klötze wirken, fallen ab
  Stufe 1 bis 8 (vorher 5 bis 10). Gemessen: auf jeder Stufe trägt rund jeder vierte Fund eines.
- **Items:** 32 Basen, 34 Affixe (16 Präfixe, 18 Suffixe), 5 Raritäten, Affix-Qualität.
  Affixe wirken in Prozent.
- **Tränke:** % der Max-HP/MP oder ein Festwert, je nachdem was höher ist. Keine Trank-Drops —
  Tränke kommen vom Händler/Alchemisten. Pro Leiden ein Kur-Trank, Allheilmittel aus allen fünf.
  16 Verbrauchsgüter. Start und Ende eines Laufs heilen voll.
- **Vorrat und Helden-Inventare (2026-11-12):** Kauf und Brauen füllen den Vorrat; mit in den Dungeon
  kommt nur, was die Helden tragen (10 Plätze je Held, siehe Feste Entscheidungen). Startausstattung
  (3 Heiltränke, 1 Manatrank) beim ersten Helden. Spielstand: Felder `items` und `gepackt` je Held,
  Dateiversion 2;
  ältere Stände behalten ihre Tränke im Vorrat, Überschuss und unbekannte IDs gehen in den Vorrat.
  Co-op: Der Gast-Held bringt sein Inventar mit (Protokoll 3); der Host zieht Kampf-Items an der Kopie
  ab und meldet es (`item_used`), der Gast zieht beim Original ab.
- **Werkstoffe:** Erz/Leder/Kristall in 5 Stufen (Eisen, Stahl, Mithril, Adamant, Sternen), Drop-
  Stufe nach Kartenstufe (ab 1/8/18/32/50); Kräuter; Runen (Boss, 25 %) garantieren beim Schmieden
  Selten/Episch/Legendär.
- **Schmiede:** Werkstoff + Item-Level + optionale Rune; Basis, Rarität, Affixe sind Zufall.
  Affixe neu würfeln (der gezielt gesetzte Affix bleibt, Boss-Affixe auch). Neun Reiter (Arten, Neu würfeln,
  Zerlegen, Affix setzen); die Leiste bricht um.
- **Affix-Splitter (2026-12-21):** Funde werden in der Schmiede zu Splittern zerlegt, mit denen sie gezielt
  einen Affix setzt, damit kein Fund tot ist. Material `splitter_1..5` (Eisen bis Sternen, Stufe wie die
  Werkstoffe nach Item-Level des zerlegten Teils: bis 12/26/42/62/darüber) in `materials`, nie Beute, nie in
  Aufträgen. Ertrag je Affix nach `Affix.rarity`: 1/2/3/5/8 (gewöhnlich bis legendär, Boss-Affix und
  Regelbrecher legendär). Graues, selbst Geschmiedetes, Gekauftes und Medaillen-Tausch geben 0
  (`ItemInstance.gemacht`, nur bei true gespeichert). Setzen: freie Wahl des zu ersetzenden Affixes (Boss-Affix,
  Regelbrecher und Wandel-Affixe nicht ersetzbar und nicht setzbar), Pool = Werte-, Prozent- und Skill-Affixe
  für Level und Slot ohne Konflikt (Wandel-Affixe bleiben reine Funde, `LootGenerator.affix_pool`); höchstens
  ein gezielter Affix je Item (`ItemInstance.gezielt_id`, nur bei
  gesetzt gespeichert), Güte neu gewürfelt. Kosten: 4/7/10/16/25 Splitter ab der Stufe des Item-Levels (edlere
  ersetzen niedrigere, die niedrigste passende zuerst) plus Neuwurf-Gold × (1 + Seltenheit). Kosten = Dreifaches
  des Ertrags: Zerlegen und neu Setzen behält höchstens ein Drittel. Messung Lv 20: 3,2 Splitter je Fund mit
  Affix, ein epischer Affix = 5 Funde. Beute-Deckel, Überschuss-Gold und Auto-Verkauf sind unverändert; der
  Filter verkauft weiterhin vor dem Zerlegen. Fenster `AffixWahlFenster` (WASD + E, Esc, zweiter Druck setzt; ein Druck unter 0,4 s nach der
  Rückfrage zählt nicht, ebenso beim Zerlegen). Zerlegen: Episch, besondere (Boss-Affix, Regelbrecher, Wandel)
  und gezielt gesetzte Teile erst nach Rückfrage; die Sammelknöpfe (magisch, selten) lassen diese Teile und die
  Behalten-Liste des Auto-Verkaufs aus, auch bei ausgeschaltetem Auto-Verkauf. Neu würfeln lässt den gezielten
  Affix stehen (`Smith.reroll_wuerfelt`); gibt es nichts zu würfeln, ist der Knopf gesperrt.
  Spielstand: kein Versionssprung; ältere Spiele verlören nur die beiden Markierungen. Co-op: lokal je Spieler.
- **Händler & Alchemist:** Tränke, Kräuter, Eisen-Werkstoffe, Ausrüstung gegen Gold (Art wählbar),
  Brauen, 3 wechselnde Aufträge (Liefern, Jagen, Biom säubern; seit 2026-11-02 auch Grundtyp jagen,
  Elite mit Merkmal, Eigenheit auslösen, bestimmter Boss eines Bioms ab Stufe N — Ziele aus den Biomen
  um den Party-Schnitt).
- **Funde je Kampf (2026-12-20, `LootGenerator.funde_deckeln`):** in der Regel bleiben höchstens
  2 Teile Gegenstände, 3 bei Champion, güldenem Gegner oder Boss (die seltensten). Alle übrigen werden
  zum vollen Verkaufspreis Gold; Gewöhnliches ab Itemstufe 10 direkt. Nie umgewandelt werden
  Boss-Affixe, Regelbrecher, Wandel-Affixe und, bei eingeschaltetem Filter, Teile mit einem Wert aus seiner
  Behalten-Liste (auch gewöhnliche). Sie belegen die Plätze zuerst (mehr als der Deckel: alle
  bleiben); das seltenste andere Teil bleibt zusätzlich, wenn es seltener ist als jedes geschützte.
  Was der Filter trifft, verkauft er und zählt nicht zum Deckel; im Koop deckelt jeder mit seinem
  eigenen Filter. Die Drop-Würfe bleiben, so hebt die Tiefe die
  Qualität der gezeigten Funde. Truhen (je ein Teil) sind unverändert.
- **Fund-Marken (`BeuteMarken`):** „Neu“ = Basis, Boss-Affix, Regelbrecher oder Wandel-Affix noch nie gefunden
  (Spielstand-Feld `funde`; Stände ohne das Feld kennen nur ihren Besitz beim Laden; automatisch
  Verkauftes und Umgewandeltes zählt nicht als gefunden). „Besser für X“ nur bei gleicher Basis,
  gleichen Wandel-Affixen (sie zählen nicht in der Wertung) und nirgends weniger. Sieg-Fenster: Funde mit W/S anwählbar, daneben die Item-Karte mit Vergleich
  (`BeuteZeile`); Truhen: Marken auf dem Namensschild, Karte 6 s am linken Rand.
- **Boss-Mindestbeute:** alle Teile mindestens Magisch, eines mindestens Selten, beim großen Boss
  eines mindestens Episch (`LootGenerator.boss_mindestens`).
- **Boss-Beute (2026-11-02, `BossBeute`):** statt Unikaten trägt jedes Boss-Item mit 12 % (Legacy 20 %)
  einen Boss-Affix aus dem Pool seines Bosses (je zwei: eigener Effekt wie Wut, Jäger, Steinhaut,
  Verschlingen, Opfergabe, Lebensraub, Regeneration, Rache — oder Rider/Rüstung/Attribut/MP),
  zusätzlich, auf beliebiger Basis, Name „… des Schleimgotts“, Deckel über die ganze Ausrüstung.
- **Mini-Medaillen** (Truhen, Risiko-Truhen, Tresore, Bosse): Schmiede-Paket (3), Wunschkarte (5),
  garantiert episches Item (8).
- **Medaillen-Stufen (2026-10-17, `MedaillenStufen`):** feste Belohnung je Stufe für insgesamt GESAMMELTE
  Medaillen (`GameState.medaillen_gesamt`, Ausgeben zählt nicht): 5 Lager +5 · 10 Rune der Pracht ·
  20 Schatzkarte · 30 Regelrune · 50 Rune der Legenden · 75 Lager +5 · 100 Regelrune, danach alle 50.
- **Bestiarium-Stufen (2026-11, `BestiariumStufen`):** je 5 entdeckte Grundtypen (die letzte bei allen
  33) eine feste Belohnung beim Händler: abwechselnd Mini-Medaillen (1/2/2/3) oder Gold (Wert von
  10 Kämpfen auf Party-Level, ×1/×2/×3) UND eine neue Rüstungsfarbe (7 Sonderfarben, kosmetisch,
  in der Taverne für neue und vorhandene Helden wählbar; `GameState.farben_frei`).
- **Regelbrecher-Affixe:** nur auf legendären Items (3 % Glückswurf, garantiert mit der Rune der
  Regelbrecher; 2 % der Boss-Runen): des Baumeisters (+1 Sockel), des Doppelkerns (zwei Kern-Klötze),
  der Waffenfreiheit (Techniken mit jeder Waffe). Rollen nie im normalen Pool (`Affix.regelbruch`).
- **Affix-Arten (2026-11-02):** fest, prozentual (ab Stufe 10: Rüstung, Waffenschaden, Zauberkraft,
  STR/INT/VIT/SPI; Stufen 10/50/120 mit 8/12/16 % Grundwert, ×1,0–1,6) und Skill-Affix (23 Stück,
  wirkt auf gebaute Skills mit passendem Klotz/Gruppe/Technik/Element/Form: +% Schaden, −% MP,
  +1 Runde, +% Stacks, Zusatztreffer-Chance, Krit; `Combatant.skill_bonus`, je Skill einmal).
  Würfeln: je Platz mit 1/3 ein Skill-Affix. Pro Item entweder fest oder % derselben Größe
  (`Affix.konflikt`). Item-% addieren sich mit Trainings-% und wirken einmal. Item-Karte zeigt je
  Affix Spanne und Güte des Wurfs.
- **Wandel-Affixe (2026-12-21, `Wandel`, Katalog `ItemLibrary.WANDEL_AFFIXE`):** „Funde, die Skills
  verändern“. Sechs Stück, jeder mit festem Preis, nur die Zahl der Wirkung rollt (×1,0–1,6): der
  Weitergabe (Verlangsamung geht beim Tod weiter auf einen Nicht-Boss; Preis: Skills mit Verlangsamen
  1 Runde kürzer), der Bedachtheit (Verteidigen +100 % Konzentration, hebt wie Konzentrieren beim ersten
  Ziel Rolle oder Eigenheit auf; Preis: Tempo −15 % bis zur nächsten Runde, Haltung mindert nur 35 %), der Abwechslung (anderer Skill als zuletzt −15–24 % MP;
  Preis: derselbe Skill zweimal +25 % MP), des Aufschubs (Heilzauber als Regeneration über 3 Runden mit
  +20–32 % Menge; Preis: keine Sofortheilung; Entzaubern und Bannwelle heben die Regeneration auf), des Verglühens
  (Beschwörung bei Ablauf oder Tod: alle Gegner 150–240 % des höheren Angriffswerts der Beschwörung als Magieschaden; Preis: 1 Zug kürzer, −25 % HP),
  des Streifschusses (zweiter Gegner mit 30–48 % des Schadens; Preis: +15 % MP). Skill-Affixe mit
  Wandel-ID als `klotz_wirkung` (`Affix.ist_wandel`, Preis in `preis_art`/`preis_wert`), Bezüge
  `wandel:alle|einzel|heilung|bedacht` (`Skill.wandel_bezug`). Würfeln: ab Selten, 6 % je Platz
  (`LootGenerator.WANDEL_ANTEIL`, eigener Wurf vor dem Skill-Wurf), ab Kartenstufe 10, Verlangsamen
  ab 20, Beschwörung ab 32; höchstens ein Wandel je Item (`Affix.konflikt`), höchstens zwei Arten
  wirken je Held (`Wandel.wirksame`; bei mehr: die ersten nach der Reihenfolge der Ausrüstungsplätze,
  gleiche Art einmal mit dem besten Wurf; die Item-Karte zeigt keine Zusatzmarke). Nur Helden: Gegner, Bosse und Beschwörungen erben nichts.
  Ein Wandel löst keinen Wandel aus (wen er tötet, markiert `Battle._wandel_opfer`; gleichzeitige
  andere Tode laufen normal), Zusatzschaden geht nur über
  `take_damage` und `_stand_schaden` (Bosse verlieren keine Standfestigkeit), das Echo bekommt keine
  Wandel. Besondere Teile (der Deckel wandelt sie nie um; der Auto-Verkauf lässt sie stehen, solange
  „Besondere Teile behalten“ an ist), nicht per Splitter setzbar, Neuwürfeln würfelt sie mit neu.

---

## 8. Hub
Hauptmenü mit Kartenlager, Stadt, Skill-Werkstatt, Ausrüstung, Lexikon; in der
Ecke Co-op, Spielstände, Speichern, Optionen.
- **UI-Layout-Pass abgeschlossen (2026-11-01):** Hub-Bildschirme nutzen `Bildschirm.bauen`; das
  Hauptmenü dieselben Ränder (`Bildschirm.RAND`) mit dem Spiel-Loop als Holztafel-Spalte links
  (ohne Kopfzeile, es hat kein Zurück), rechts das Lagerfeuer-Diorama der eigenen Party
  (Grafik-Paket 5, Look: STIL-3D.md 7e); Kampf-Ergebnisseiten (Host + Gast) und „Dungeon abgeschlossen“
  sind `Bildschirm.fenster` mit `fenster_titel`. Fokus startet im Fenster und bleibt darin.
- **Stadt** (ein Ort, drei Tabs): Taverne (Helden anlegen, Bank, Training gegen Gold), Händler &
  Alchemist, Schmiede.
- **Portal-Fenster:** zeigt den letzten Lauf (`GameState.letzter_lauf`, gespeichert: Karte, Stufe,
  erreichte Ebene, Ausgang Boss besiegt/Niederlage/beendet, Serie, Bilanz) und den Knopf
  Kartenlager; gab es noch keinen Lauf, geht es direkt ins Kartenlager. Einen laufenden Dungeon gibt
  es in der Stadt nicht (verlassen ist verlassen, siehe Feste Entscheidungen). Die Kopftafel der
  Stadt zeigt keinen Party-Zustand.
- **Werkstatt** (Skill-Bau) und **Training** (Waffen-Bäume, Meisterschaft, Wiedergeburt).
- **Lexikon** (45 Einträge) mit Bestiarium (Fortschritt X/33, Element-Wissen) und Chronik (nur Zahlen,
  keine Belohnung: Dungeons, Bosse, höchste Kartenstufe, Kämpfe, Gegner, gefallene Helden,
  Wiedergeburten, höchstes Level, Gold, Medaillen, Spielzeit; `GameState.chronik`).
- Der Stadt-Knopf im Hub zählt Abholbares beim Händler: „Händler (2 abgebbar)“ = erfüllte Aufträge
  + erreichte Medaillen- und Bestiarium-Stufen (`GameState.abholbar_anzahl`).

---

## 9. Story & Setting
Klassisches High Fantasy, Story bewusst minimal — der Fokus liegt auf Bauen, Beute und Kampf.

---

## 10. Entscheidungen aus dem Design-Review (Lutz 2026-10-18)
- **Forschungstisch gestrichen.** Klötze kommen nur über Level und Waffen-Training. Alte Spielstände
  behalten früher erforschte Klötze (`GameState.researched` als Altbestand).
- **Keine festen Rekruten.** Helden erstellt der Spieler selbst (Taverne).
- **Co-op: Gäste gleichgestellt (Lutz 2026-10-18, „sonst fühlen sie sich als Sklaven des Hosts“):**
  Truhen, Schreine, Opfersteine, Risiko-Truhen und Tresore pro Spieler (DQ9-Grotten, eigene Beute);
  Gäste nehmen Tränke aus dem Inventar ihres Helden; Flucht nur, wenn ALLE Spieler im selben Zug Fliehen
  wählen; eigene Schatz-/Belohnungskarten und Boss-Medaillen; Bereit-Abstimmung für Treppe, Boss
  (Spieler der Ebene) und Verlassen durch den Host (alle im Dungeon). Mehrere Helden pro Gast: nicht gebaut.
- **Musik bleibt prozedural (Lutz 2026-11):** keine CC0-Tracks. Statt dessen wird das Partitur-System
  ausgebaut (Kampf-Varianten je Biom, eigene Boss-Ebene, Sieg-Track nach dem Boss).
- **Bestiarium mit Belohnung, Chronik ohne (Lutz 2026-11):** Bestiarium-Stufen geben Gold oder
  Mini-Medaillen plus kosmetische Rüstungsfarben; die Chronik zeigt nur Zahlen.

## 11. Fahrplan (Design-Review 2026-10-17)
1. Dieses Dokument auf den Ist-Stand bringen, Säulen festlegen. ✔
2. Eigene Verhaltensregeln je Gegnertyp (ohne Absichtsanzeige). ✔ (Eigenheiten)
3. Weniger Gegner pro Ebene, dafür mehr XP und Beute je Gegner. ✔
4. Besondere Dungeons: Karten mit Spielregel-Affixen und Nebenzielen pro Ebene. ✔ (Sonderregeln, Tresor)
5. Medaillen-Stufen und Regelbrecher-Affixe (gezielt über die Schmiede erreichbar). ✔
6. Spielrunde ab Neustart (2–3 h) mit Notizen — erst danach wieder Balance.
7. Musik: prozedural ausgebaut statt CC0-Tracks (Biom-Kampftracks, Boss-Ebene, Sieg nach dem Boss). ✔
8. Fortschritt sichtbar: Lauf-Bilanz, Chronik, Bestiarium-Stufen, Zahl am Stadt-Knopf. ✔
