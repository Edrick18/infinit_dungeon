# Mapbound Depths

Version 0.1.0 · Windows · Deutsch und Englisch · [English version below](#english)

## Deutsch

Mapbound Depths ist ein klassenloses, rundenbasiertes JRPG mit einem endlosen, prozedural erzeugten Dungeon und einer Party aus bis zu vier Helden. Die Skills baut man selbst aus Klötzen; Ausrüstung, Waffen-Training und die eigenen Skills bestimmen, welche Rolle ein Held spielt.

Ein Solo-Hobbyprojekt, gebaut mit der Godot Engine 4.7.

### Was im Spiel steckt

- **Skill-Bau aus Klötzen:** Quelle, Element, Form, Effekte und Eigenschaften werden in Sockel gesetzt. Es gibt keine Abklingzeiten, Skills kosten nur Mana.
- **Rundenkampf mit Befehlsphase:** Erst planen alle Helden, dann handeln alle nach Zugreihenfolge. Was ein Gegner vorhat, zeigt das Spiel nicht an; nur besonders starke Boss-Angriffe werden angekündigt.
- **Ein endloser Dungeon:** Er ist für alle Spieler gleich, wird mit der Tiefe stärker und wechselt alle zehn Ebenen den Abschnitt. Jede dritte Ebene ist eine Boss-Ebene. Neue Läufe beginnen auf Ebene 1 oder direkt nach einem schon besiegten Boss.
- **Portale:** Auf manchen Ebenen steht ein Portal zu einer kurzen Portal-Karte mit eigenem Biom, eigener Seltenheit und manchmal einer Sonderregel. Danach geht der Lauf auf derselben Ebene weiter.
- **Fortschritt ohne Obergrenze:** kein Level-Cap, ab Level 100 Wiedergeburt. Kein Permadeath; nach einer Niederlage bleiben XP, Beute und die erreichten Einstiegsebenen.
- **Raststätten:** Auf jeder normalen Ebene steht eine Raststätte. Dort braut man aus gesammelten Materialien Tränke und packt Tränke zwischen den Helden um. Sie heilt nicht.
- **Stadt:** Taverne (Helden anlegen, Bank, Training), Händler & Alchemist, Schmiede.
- **Koop:** bis zu vier Spieler über LAN oder direkte IP; jeder Gast bringt einen eigenen Helden aus seinem Spielstand mit.
- **Alles aus Code:** Figuren und Kulissen sind 3D aus Grundformen, Musik und Soundeffekte werden im Spiel erzeugt.

### Steuerung

| Taste | Funktion |
|---|---|
| W A S D oder Pfeiltasten | Bewegen; in Menüs die Auswahl bewegen |
| E | Interagieren (Schreine, Opferstein, Raststätte, Portal); in Menüs bestätigen (auch Enter und Leertaste) |
| I | Inventar öffnen (im Dungeon) |
| K | Skill-Werkstatt öffnen (im Dungeon) |
| Q | Fenster für Tränke und Feldzauber öffnen (im Dungeon) |
| Esc | Zurück; im Dungeon: Dungeon verlassen (nach Rückfrage, der Lauf endet); in einer Portal-Karte zurück in den Haupt-Dungeon |

Die Tasten für Bewegen, Interagieren, Inventar, Werkstatt und Tränke/Zauber lassen sich unter Optionen » Steuerung neu belegen. Menüs sind auch mit der Maus bedienbar. Die Sprache stellt man unter Optionen » Spiel um.

### Systemanforderungen

- Windows, 64 Bit (x86_64)
- Grafikkarte mit OpenGL 3.3 (das Spiel nutzt den Kompatibilitäts-Renderer von Godot)
- Standardfenster 1280 × 720; Auflösung und Fenstermodus stehen in den Optionen

### Starten

ZIP entpacken und `MapboundDepths.exe` starten; eine Installation gibt es nicht.

Die EXE ist nicht signiert. Windows SmartScreen meldet beim ersten Start deshalb „Der Computer wurde durch Windows geschützt“. Über „Weitere Informationen“ und dann „Trotzdem ausführen“ startet das Spiel.

### Spielstände

Spielstände (fünf Slots, `savegame*.json`) und Einstellungen (`settings.json`) liegen in

```
%APPDATA%\Godot\app_userdata\Infinit Dungeon\
```

### Koop

Der Host öffnet einen Port (Standard 7777, UDP), Gäste verbinden sich über die IP-Adresse des Hosts. Im LAN genügt das. Für Spiele über das Internet versucht das Spiel, den Port per UPnP am Router freizugeben; gelingt das nicht, muss der Port (UDP) von Hand weitergeleitet werden.

### Rückmeldungen

Fehler und Rückmeldungen bitte über die GitHub-Issues: https://github.com/Edrick18/infinit_dungeon/issues

### Lizenzen

Die Lizenzen der verwendeten Bausteine stehen in `LICENSES.txt` und im Spiel unter Optionen » Credits & Lizenzen.

### Entwicklung

Das Projekt ist in GDScript für Godot 4.7 geschrieben; das Design-Dokument ist `DESIGN.md`.

#### Testen

`tests-laufen.bat` (Doppelklick) startet den Skript-Check und danach alle Selbsttests aus `scripts/dev/*_selftest.gd`, nacheinander und ohne Fenster. Am Ende stehen eine Zeile je Test und das Gesamtergebnis; die Logs liegen in `build\testlauf\logs`. Der Lauf leitet den Benutzerordner nach `build\testlauf\benutzer` um, die eigenen Spielstände und Einstellungen bleiben unberührt. `tests-laufen.bat -Schnell` lässt die langen Tests aus, `tests-laufen.bat -Nur combat,save` startet einzelne Tests.

#### Bauen

`EXE-bauen.bat` (Doppelklick) startet zuerst den vollen Testlauf und baut nur, wenn alle Tests bestehen; danach liegen `build\MapboundDepths.exe` und die ZIP zum Weitergeben im Ordner `build`. Nach dem Export prüft `release-pruefen.ps1`, dass die EXE weder die KI-Brücke noch Entwicklerwerkzeuge enthält. Für bewusste Schnell-Builds gibt es `EXE-bauen.bat schnell` (verkürzter Testlauf) und `EXE-bauen.bat ohne-tests`. Gebraucht werden die portable Godot-Engine 4.7 im Ordner `godot\` und die Export-Vorlagen 4.7.

---

## English

Mapbound Depths is a classless, turn-based JRPG with procedurally generated dungeons and a party of up to four heroes. You build your skills yourself from blocks; equipment, weapon training and your own skills decide which role a hero plays.

A solo hobby project, made with Godot Engine 4.7.

### What is in the game

- **Skill building from blocks:** source, element, shape, effects and properties go into sockets. There are no cooldowns; skills only cost mana.
- **Turn-based combat with a command phase:** all heroes plan first, then everyone acts in turn order. The game does not show what an enemy is about to do; only especially strong boss attacks are announced.
- **One endless dungeon:** it is the same for every player, grows stronger with depth and changes its section every ten floors. Every third floor is a boss floor. New runs start on floor 1 or right after a boss you have already defeated.
- **Portals:** some floors hold a portal to a short portal map with its own biome, its own rarity and sometimes a special rule. Afterwards the run continues on the same floor.
- **Progress without a ceiling:** no level cap, rebirth from level 100. No permadeath; after a defeat you keep XP, loot and the entry floors you have reached.
- **Rest sites:** every normal floor has a rest site. There you brew potions from collected materials and move potions between heroes. It does not heal.
- **Town:** tavern (create heroes, bench, training), merchant & alchemist, smithy.
- **Co-op:** up to four players over LAN or direct IP; every guest brings a hero from their own save.
- **Everything from code:** characters and scenery are 3D built from basic shapes, music and sound effects are generated in the game.

### Controls

| Key | Function |
|---|---|
| W A S D or arrow keys | Move; move the selection in menus |
| E | Interact (shrines, sacrifice stone, rest site, portal); confirm in menus (also Enter and Space) |
| I | Open the inventory (in the dungeon) |
| K | Open the skill workshop (in the dungeon) |
| Esc | Back; in the dungeon: leave the dungeon (after a confirmation, the run ends); in a portal map back to the main dungeon |

The keys for moving, interacting, inventory and workshop can be rebound under Options » Controls. Menus also work with the mouse. The language is switched under Options » Game.

### System requirements

- Windows, 64-bit (x86_64)
- Graphics card with OpenGL 3.3 (the game uses Godot's compatibility renderer)
- Default window 1280 × 720; resolution and window mode are in the options

### Starting the game

Unpack the ZIP and run `MapboundDepths.exe`; there is no installer.

The EXE is not signed. Windows SmartScreen therefore reports "Windows protected your PC" on first start. "More info" and then "Run anyway" starts the game.

### Save files

Save files (five slots, `savegame*.json`) and settings (`settings.json`) are stored in

```
%APPDATA%\Godot\app_userdata\Infinit Dungeon\
```

### Co-op

The host opens a port (default 7777, UDP), guests connect to the host's IP address. That is all a LAN needs. For games over the internet the game tries to open the port on the router via UPnP; if that fails, the port (UDP) has to be forwarded by hand.

### Feedback

Please report bugs and feedback through the GitHub issues: https://github.com/Edrick18/infinit_dungeon/issues

### Licenses

The licenses of the components used are listed in `LICENSES.txt` and in the game under Options » Credits & licenses.

### Development

The project is written in GDScript for Godot 4.7; the design document is `DESIGN.md` (German).

#### Testing

`tests-laufen.bat` (double-click) runs the script check and then all self-tests from `scripts/dev/*_selftest.gd`, one after another and without a window. It ends with one line per test and the overall result; the logs are in `build\testlauf\logs`. The run redirects the user folder to `build\testlauf\benutzer`, so your own save files and settings stay untouched. `tests-laufen.bat -Schnell` skips the long tests, `tests-laufen.bat -Nur combat,save` runs single tests.

#### Building

`EXE-bauen.bat` (double-click) first runs the full test run and only builds if every test passes; afterwards `build\MapboundDepths.exe` and the ZIP for sharing are in the `build` folder. After the export, `release-pruefen.ps1` checks that the EXE contains neither the AI bridge nor developer tools. For deliberate quick builds there are `EXE-bauen.bat schnell` (shortened test run) and `EXE-bauen.bat ohne-tests` (no tests). It needs the portable Godot Engine 4.7 in the `godot\` folder and the 4.7 export templates.
