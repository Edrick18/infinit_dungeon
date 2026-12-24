extends Node2D
## Begehbarer Dungeon: Top-Down-Ansicht, WASD/Pfeiltasten zum Laufen.
## Gegner sind sichtbar — Berührung startet den Rundenkampf, danach geht es
## an derselben Stelle weiter (das Layout kommt deterministisch aus dem
## Karten-Seed, der Fortschritt liegt im GameState.current_run).
## Dieselbe Szene zeigt den Haupt-Dungeon und die Portal-Karten: Dort ist
## floor_index die Ebene der Portal-Karte, und der Haupt-Lauf wartet auf dem
## Stapel des Laufs (GameState.portal_betreten / portal_verlassen).

const BATTLE_SCENE := "res://scenes/battle/battle_scene.tscn"
const COOP_BATTLE_SCENE := "res://scenes/battle/coop_battle_scene.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"
const INVENTORY_SCENE := "res://scenes/inventory/inventory_scene.tscn"
const WORKSHOP_SCENE := "res://scenes/workshop/skill_workshop.tscn"
const DUNGEON_SCENE_PATH := "res://scenes/dungeon/dungeon_scene.tscn"
const FeldFenster := preload("res://scripts/ui/feld_fenster.gd")

const SPEED := 170.0
const PLAYER_HALF := 11.0
const ENEMY_HALF := 10.0
const CONTACT_DIST := 26.0
## [E]-Ereignisse (Schreine, Opferstein) reagieren schon aus einem Feld
## Abstand (Spieltest 2026-10-23: nur direkt darauf ging es).
const EREIGNIS_DIST := 48.0  ## ein Feld (32 px) auch schräg (45 px)
const VIEW_MARGIN_CELLS := 3

## Wahrnehmungsreichweite in Pixeln je Temperament — außerhalb dessen
## ignoriert ein Gegner den Spieler komplett.
const AWARENESS_RANGE := {
	Enums.Temperament.AGGRESSIVE: 260.0,
	Enums.Temperament.TERRITORIAL: 150.0,
	Enums.Temperament.SKITTISH: 220.0,
}
## Felder zwischen einer neuen Arena-Welle und jedem Spieler: weiter, als
## Gegner sehen (AWARENESS_RANGE, höchstens 8 Felder).
const WELLEN_ABSTAND := 10
## Verfolgung: Gegner geben auf, wenn der Spieler weiter als Wahrnehmung ×
## AUFGEBEN_FAKTOR weg ist oder nach Sichtverlust die letzte bekannte
## Position abgesucht ist (SUCH_DAUER). Hysterese: anspringen erst wieder,
## wenn der Spieler in die normale Wahrnehmungsreichweite kommt.
const AUFGEBEN_FAKTOR := 1.6
const SUCH_DAUER := 1.2
## Kurventrägheit: Gegner drehen höchstens DREH_TEMPO (rad/s) und werden in
## Kurven langsamer (bis KURVEN_TEMPO_MIN) — so kann man sie um Säulen und
## Ecken herum abhängen ("Looping"), auf Geraden bleiben sie gefährlich.
const DREH_TEMPO := 2.6
const KURVEN_TEMPO_MIN := 0.45
## Jäger (Agilität ab JAEGER_AB_AGILITAET) sind auf Geraden SCHNELLER als
## der Spieler — wegrennen reicht nicht, man muss sie per Looping/Ecken
## abhängen. Brocken darunter bleiben gemütlich (alte Formel).
const JAEGER_AB_AGILITAET := 7
const JAEGER_TEMPO_PRO_AGI := 0.04  ## Anteil von SPEED je Agilität über 6
const JAEGER_TEMPO_MAX := 1.25      ## Deckel: max. 125 % Spielertempo
## Wie lange "!" (entdeckt) und "?" (aufgegeben) über dem Gegner stehen.
const MARKER_DAUER := 0.9
## Wie viele Kartenstufen die Party dem Dungeon-Level voraus sein muss,
## damit SKITTISH/TERRITORIAL-Gegner die Flucht ergreifen.
const FLEE_LEVEL_THRESHOLD := 3

## Überlegenheit (DQ): Party DungeonGenerator.UEBERLEGEN_AB Level über den
## Gegnern » alle fliehen, Berühren = Sofortsieg mit halber XP und halbem
## Gold, ohne Items.
const SOFORTSIEG_ANTEIL := 0.5

## Umherwandern, solange kein Sichtkontakt besteht — macht den Dungeon
## lebendig statt starrer Wächter-Statuen.
const WANDER_LEASH := 90.0
const WANDER_INTERVAL_MIN := 1.5
const WANDER_INTERVAL_MAX := 3.5
const WANDER_SPEED := 30.0


const DECO_DENSITY := 0.03  ## Anteil der Bodenzellen mit Dekoration

## Gegner-/Truhen-IDs sind pro Ebene eindeutig: floor * FLOOR_ID_OFFSET + id.
const FLOOR_ID_OFFSET := 1000

var map: DungeonMap
var card: DungeonCard
var floor_index := 0
var player_pos := Vector2.ZERO
## Blickrichtung des Helden auf der Karte (letzte Laufrichtung) — für Hinterhalte.
var _blick := Vector2(0, 1)

## Lebende Gegner/ungeöffnete Truhen: {"id", "pos": Vector2, ("gold")}
var _enemies: Array[Dictionary] = []
## Dynamische Gegner: Höchstzahl gleichzeitig, Würfel und Zeit bis zum Nachrücken.
var _gegner_max := 0
var _nachschub_rng := RandomNumberGenerator.new()
var _nachschub_timer := 0.0
var _chests: Array[Dictionary] = []
## Unbenutzte Dungeon-Events: {"id", "pos": Vector2, "type": EventType}
var _events: Array[Dictionary] = []
## Opferstein in Reichweite (leer = keiner) — [E] löst ihn aus.
## Ereignis direkt vor dem Helden, das [E] auslöst (Opferstein, Schreine).
var _ereignis_nah: Dictionary = {}
var _hinweis_faellig := false  ## Hinweis zu _ereignis_nah steht noch aus
var _hinweis_text := ""  ## zuletzt gezeigter Ereignis-Hinweis
var _meldung_nr := 0  ## nur der Timer der neuesten Meldung räumt sie ab
var _boss_alive := true
## Ebenen-Ziel Tresor: {} = keiner (oder schon geöffnet), sonst {"pos": Vector2}.
var _tresor: Dictionary = {}
var _tresor_nah := false
## Co-op-Abstimmung: Treppe/Boss lösen erst nach Verlassen der Stelle erneut aus.
var _treppe_nah := false
var _boss_nah := false
var _abstimmungs_tafel: PanelContainer
var _abstimmung_freigeben: Callable
var _entering_battle := false
## Das Abschlussfenster nach dem Boss (für die KI-Brücke lesbar).
var _abschluss: Control = null
## Rückfrage „Dungeon verlassen?“ (Esc) oder null; hält Held und Welt an.
var _verlassen_fenster: Control = null
var _verlassen_freigeben: Callable
## Rückfrage vor der Treppe (nur wenn noch Bekanntes liegt) oder null; hält Held und Welt an.
var _treppe_fenster: Control = null
var _treppe_freigeben: Callable
## Rückfrage am Wunschbrunnen (Münze werfen?) oder null; hält Held und Welt an.
var _brunnen_fenster: Control = null
var _brunnen_freigeben: Callable
var _brunnen_event: Dictionary = {}
## Rückfrage „Portal betreten?“ oder null; hält Held und Welt an.
var _portal_fenster: Control = null
var _portal_freigeben: Callable
var _portal_event: Dictionary = {}
var _portal_gemeldet := false  ## „Portal entdeckt“ ist auf dieser Ebene erledigt
var _kehrt_zurueck := false  ## Rückkehr aus dem Portal läuft (gegen Doppeldruck)
## Ruhe nach der Rückkehr aus einem Portal: so lange löst kein Gegner einen
## Kampf aus, solange der Held bei _ruhe_ort steht (_portal_ruhe_beginnen).
var _ruhe_zeit := 0.0
var _ruhe_ort := Vector2.ZERO
## Nur Tests: fester Zufall für Risiko-Truhe, bewachte Truhe und Wunschbrunnen (-1 = echter Zufall).
var _zufall_seed := -1
var _held_steht := true  ## dieser Frame ohne Bewegung (KI-Denkpause)
## Offenes Taschen-voll-Fenster (TaschenVoll) oder null.
var _taschen_fenster: CanvasLayer = null
## Offenes Händler-Fenster (HaendlerFenster) oder null.
var _haendler_fenster: CanvasLayer = null
## Offenes Fenster der Raststätte (RaststaetteFenster) oder null.
var _raststaette_fenster: CanvasLayer = null
## Offenes Feldfenster (Tränke & Feldzauber, FeldFenster) oder null.
var _feld_fenster: CanvasLayer = null

var _welt: DungeonWelt3D  ## 3D-Darstellung (reine Anzeige, siehe STIL-3D.md)
var _hud: DungeonHud
var _hud_layer: CanvasLayer
var _minimap: Minimap

## Zellen im aktuellen Bildausschnitt (Vector2i » true), neu, sobald sich
## der Zellbereich der Kamera ändert (_sicht_bereich = zuletzt geschrieben).
var _visible_cells: Dictionary = {}
var _sicht_bereich: Array[int] = []
## Boss-Figur der Ebene (fest aus Karte + Ebene), null = noch nicht gewürfelt.
var _boss_id_cache: Variant = null
## Jemals im Bild gewesene Zellen dieser Ebene (Minimap) — dieselbe
## Dictionary-Referenz wie in
## GameState.current_run["explored_by_floor"][floor_index], damit sie einen
## Szenenwechsel (z.B. Kampf) übersteht statt jedes Mal leer zu starten.
var _explored_cells: Dictionary = {}

# Dekorationen (rein visuell, deterministisch aus dem Seed)
var _decorations: Array[Dictionary] = []  ## {"cell": Vector2i, "art": String}
var _remote_display: Dictionary = {}  ## Co-op: Helden-Name » angezeigte Position (geglättet)


func _ready() -> void:
	if GameState.current_run.is_empty():
		# Szene direkt gestartet (F6): Lauf ab Ebene 1.
		GameState.start_run(0)
	if not GameState.current_run.get("card") is DungeonCard:
		# Beschädigter Lauf: aus dem Portal heraus, die Karte der Haupt-Ebene neu.
		GameState.portal_verlassen(false)
		if not GameState.current_run.get("card") is DungeonCard:
			GameState.current_run["card"] = GameState.ebenen_karte_bauen(GameState.haupt_ebene())
	card = GameState.current_run["card"]
	floor_index = GameState.current_run.get("floor", 0)
	map = DungeonGenerator.generate(card, floor_index, -1, -1, int(GameState.current_run.get("run_seed", 0)))
	# Kampfregel der aktuellen Tiefe (ab Ebene 11), fest aus Seed und Tiefe;
	# in Portal-Karten keine (ihre Ebenen zählen ab 1).
	card.tiefen_regel = Sonderregeln.tiefen_regel_fuer(card, floor_index)
	# Boss-Ebene: eigene Stimmung; nach dem Bosssieg läuft der Sieg-Track
	# aus dem Kampf einfach weiter (gleicher Track = keine neue Fanfare).
	Music.play(Music.ebenen_track(card.biome, map.has_boss,
		bool(GameState.current_run.get("boss_defeated", false))))
	# Luft des Bioms, leise unter der Musik; sie blendet aus, sobald diese
	# Szene geht (Kampf, Menü). Auf Waldboden klingen die Schritte weicher.
	Atmo.ort(self, {Atmo.biom_schicht(card.biome): 1.0}, card.biome == Enums.Biome.FOREST)

	var saved: Vector2 = GameState.current_run["player_pos"]
	player_pos = saved if saved != Vector2.ZERO else DungeonMap.cell_center_px(map.spawn)

	if not GameState.current_run.has("tresore"):
		GameState.current_run["tresore"] = []
	if map.tresor_cell.x >= 0 and floor_index not in GameState.current_run["tresore"]:
		_tresor = {"pos": DungeonMap.cell_center_px(map.tresor_cell)}
	# Arena: Treppe und Beute-Truhe gibt es erst nach dem Sieg über die dritte Welle.
	EbenenArten.ausgang_anwenden(map, GameState.current_run["defeated"], GameState.current_run["opened"],
		floor_index, FLOOR_ID_OFFSET)
	# Steht der Held beim Laden schon auf der Treppe, die erst jetzt erscheint (letzte
	# Welle nahe der Treppe besiegt), steigt er nicht von selbst hinab: erst absteigen
	# und wieder betreten.
	if map.ebenen_art == DungeonGenerator.EbenenArt.ARENA and map.stairs_cell.x >= 0:
		_treppe_nah = player_pos.distance_to(DungeonMap.cell_center_px(map.stairs_cell)) < CONTACT_DIST
	# Gegner-Bestand der Ebene (dynamisch: kommen und gehen, siehe GegnerNachschub).
	_gegner_max = map.enemies.size()
	_nachschub_rng.randomize()
	_nachschub_timer = GegnerNachschub.nachschub_zeit(_nachschub_rng)
	var bestand := GegnerNachschub.bestand(GameState.current_run, map, floor_index, FLOOR_ID_OFFSET)
	# Arena: die nächste Welle rückt nach (der Host; Gäste bekommen den Bestand von ihm).
	if not GameState.coop_guest_run and _welle_nachruecken(bestand):
		_notify_coop_state()
	for eintrag in bestand:
		_gegner_hinzufuegen(int(eintrag[0]), Vector2i(int(eintrag[1]), int(eintrag[2])))
	for chest in map.chests:
		if _floor_id(chest["id"]) in GameState.current_run["opened"]:
			continue
		_chests.append({"id": chest["id"], "gold": chest["gold"],
			"rarity": chest.get("rarity", Enums.Rarity.COMMON),
			"pos": DungeonMap.cell_center_px(chest["cell"])})
	# Ältere Spielstände kennen die Event-Liste noch nicht.
	if not GameState.current_run.has("events_used"):
		GameState.current_run["events_used"] = []
	for event in map.events:
		if _floor_id(event["id"]) in GameState.current_run["events_used"]:
			continue
		# Händler, Gefangener und Raststätte gibt es nur im eigenen Spielstand
		# (nicht im Koop).
		if (DungeonEreignisse.ist_sonderereignis(event["type"])
				or event["type"] == DungeonGenerator.EventType.RASTSTAETTE) \
				and (Net.is_online() or GameState.coop_guest_run):
			continue
		_events.append({"id": event["id"], "type": event["type"],
			"pos": DungeonMap.cell_center_px(event["cell"])})
	_boss_alive = map.has_boss and not GameState.current_run["boss_defeated"]
	_portal_ruhe_beginnen()
	if GameState.im_portal() and floor_index == 0 and not GameState.current_run.has("hinweise"):
		# Eben betreten: Das Ergebnisfenster misst die Dauer ab hier.
		var start: Variant = GameState.current_run["portal"].get("bilanz_start")
		if start is Dictionary:
			start["start_s"] = GameState.spielzeit_s

	# Fog-of-War-Fortschritt kommt aus dem GameState (dieselbe Dictionary-
	# Referenz!) — so bleibt er nach einem Kampf erhalten. Neu ist er nur
	# bei einer frischen Ebene (neue Karte hier) oder einem neuen Run
	# (GameState.start_run() baut current_run komplett neu auf).
	if not GameState.current_run.has("explored_by_floor"):
		GameState.current_run["explored_by_floor"] = {}
	var explored_by_floor: Dictionary = GameState.current_run["explored_by_floor"]
	if not explored_by_floor.has(floor_index):
		explored_by_floor[floor_index] = {}
	_explored_cells = explored_by_floor[floor_index]

	# Co-op: Gäste bekommen Welt-Updates des Hosts live eingespielt; der
	# Host schickt seinen Stand (frisch nach Kämpfen/Truhen) an alle Gäste.
	if GameState.coop_guest_run:
		Net.held_abgleichen()  # z. B. nach Inventar/Werkstatt: Host kennt den neuen Stand
		Net.run_updated.connect(_apply_remote_run_state)
		Net.coop_battle_started.connect(_on_coop_battle_started)
		Net.coop_battle_ended.connect(_on_coop_battle_ended)
		# Lief der Kampf schon los, während ich woanders war (Inventar,
		# Treppe): direkt hinein — der Host wartet auf meine Wahl.
		if not Net.laufender_kampf.is_empty():
			_on_coop_battle_started.call_deferred(Net.laufender_kampf)
		# Gemeinsam ins Portal: Net hat den Lauf schon gewechselt.
		Net.portal_gestartet.connect(_auf_portal_gestartet)
		Net.portal_beendet.connect(_benutzte_portale_entfernen)
	elif Net.role == Net.Role.HOST:
		Net.notify_run_update()
		# Gäste dürfen Kämpfe anfordern (Gegner-Berührung in ihrer Ansicht).
		Net.message_received.connect(_on_net_message)
		Net.portal_gestartet.connect(_auf_portal_gestartet)

	# Onboarding: Steuerung + Ziel beim allerersten Dungeon-Besuch.
	if not GameState.coop_guest_run and GameState.first_time("dungeon"):
		UiTheme.show_hint(self, Loc.pick("Dein erster Dungeon", "Your first dungeon"),
			Loc.pick("Laufen mit WASD oder den Pfeiltasten. Gegner berühren startet den Kampf, Truhen öffnen sich im Vorbeigehen. Schreine und andere Orte benutzt du mit [%s]. Die Treppe führt eine Ebene tiefer.\n\nGegner sehen nur nach vorn. Wer den anderen von hinten erwischt, schlägt zuerst zu (Erstschlag oder Hinterhalt).\n\nNach einem Kampf bleiben HP und MP, wie sie sind; ein Levelaufstieg füllt beide. Eine Niederlage beendet den Lauf, XP und Beute bleiben.",
			"Move with WASD or the arrow keys. Touching an enemy starts a battle, chests open in passing. [%s] uses shrines and other places. The stairs lead one floor down.\n\nEnemies only look ahead. Whoever catches the other from behind strikes first (preemptive strike or ambush).\n\nAfter a battle HP and MP stay as they are; a level-up fills both. A defeat ends the run, XP and loot are kept.")
			% Settings.key_name(&"interact"))

	var style := DungeonWelt3D.karten_stil(card)
	DungeonGenerator.tiefen_licht_anwenden(style, DungeonGenerator.tiefe(floor_index))
	EbenenArten.licht_anwenden(style, map.ebenen_art)
	_generate_decorations(style["deco"])
	_welt = DungeonWelt3D.new()
	add_child(_welt)
	_welt.aufbauen(map, style, _decorations, player_pos)
	# Figuren aller Gegnerarten der Ebene (auch Nachschub), Boss und Held vorab
	# backen — kein Hänger, wenn sie ins Bild kommen (STIL-3D.md 7g).
	var arten: Array = []
	for archetyp in _gegner_pool():
		arten.append(archetyp.id)
	for gegner in _enemies:
		var arch: EnemyArchetype = gegner.get("archetype")
		if arch != null and arch.id not in arten:
			arten.append(arch.id)
	_welt.figuren_vorwaermen(arten, _boss_archetyp_id() if _boss_alive else &"", held_kaempfer())
	_build_hud()
	_update_visibility()
	_ebenen_hinweis()
	_gefangene_pruefen()
	_bewachte_truhe_pruefen()
	_arena_melden()
	# Sofortsieg über die letzte Gruppe der Arena: seine Meldung überlebt das Neuladen.
	var mitgebracht := String(GameState.current_run.get("meldung_nach_laden", ""))
	GameState.current_run.erase("meldung_nach_laden")
	if not mitgebracht.is_empty():
		_show_message(mitgebracht)
	var schluessel := _schluessel_text()
	if not schluessel.is_empty():
		Sfx.play(&"seltener_fund")
		_show_message(schluessel)
	if GameState.current_run.get("portal_abgebrochen", false):
		GameState.current_run.erase("portal_abgebrochen")
		_show_message(Loc.pick("Portal-Karte verlassen.", "Portal map left."))
	if Net.is_online():
		Net.abstimmung_geaendert.connect(_abstimmung_anzeigen)
		Net.abstimmung_beendet.connect(_abstimmung_ende)
		if not Net.abstimmung.is_empty():
			_abstimmung_anzeigen(Net.abstimmung)

	# Autosave: jedes Betreten/Fortsetzen des Dungeons sichert Fortschritt
	# (Gold/Materialien aus Truhen, besiegte Gegner, Fog of War, Position).
	GameState.current_run["player_pos"] = player_pos
	if not GameState.save_game():
		_show_message(Loc.pick("Der Spielstand konnte nicht gespeichert werden.", "The game could not be saved."))

	# Rastlager bzw. Ende der Portal-Karte: nur auf Boss-Ebenen — auf den
	# anderen gibt es keinen Boss, dort ist _boss_alive immer false.
	if map.has_boss and not _boss_alive:
		_show_completion()
	# Nach dem Abschlussfenster und dessen Start-Fokus: sonst sperrte es die
	# Knöpfe des Taschen-Fensters bzw. griffe nach einem gesperrten Knopf.
	_boss_wahl_pruefen.call_deferred()


func _process(delta: float) -> void:
	if _entering_battle:
		return
	# Co-op-Gast: Session weg oder Host hat die Karte geschlossen » sauber
	# zurück ins eigene Menü (der Run gehörte nie diesem Spielstand).
	if GameState.coop_guest_run and (not Net.is_online() or Net.coop_run_closed):
		GameState.koop_lauf_beenden()  # eigener Run (falls einer lief) zurück
		Net.coop_run_closed = false
		Blende.zu(MAIN_SCENE, Blende.Art.ORT)
		return
	if GameState.im_portal() and not ist_portal_karte():
		# Der Lauf ist schon im Portal, die Szene zeigt noch die Haupt-Ebene.
		_entering_battle = true
		Blende.neu_laden(Blende.Art.ORT)
		return
	if Net.is_online():
		Net.update_presence(player_pos, ort_id())
		_smooth_remote_players(delta)
	# Ruckler (Laden, Fenster ziehen): Schritte begrenzen, sonst läuft man bei
	# großem delta durch 1 Feld dicke Wände (Prüfung 2026-11-09).
	delta = minf(delta, MAX_SCHRITT_DELTA)
	# Hinweis-Fenster (Einstieg u. a.) halten wie Taschen/Händler den Helden an.
	var fenster_offen := _fenster_vor_der_welt()
	# Fenster im Hintergrund (allein): die Welt steht still.
	var pausiert := _fokus_weg and not Net.is_online()
	if fenster_offen or pausiert:
		_held_steht = true  # WASD bedient gerade das Fenster
	else:
		_move_player(delta)
		if not _held_steht:
			_dots_beim_laufen(delta)
		# Position laufend im Run: Fenster-X speichert sonst eine alte Stelle.
		GameState.current_run["player_pos"] = player_pos
	# KI-Brücke: Denkpause — steht der Held, steht auch die Welt. Ebenso
	# hinter dem Taschen-Fenster, außer im Koop (die Welt gehört allen).
	if not pausiert and not (_held_steht and _ki_denkpause()) and not (fenster_offen and not Net.is_online()):
		_move_enemies(delta)
		_portal_ruhe_ablaufen(delta)
		if not GameState.coop_guest_run:
			_gegner_nachschub(delta)
	_update_visibility()
	_check_contacts()
	if _entering_battle:
		return  # Szenenwechsel läuft — Welt nicht mehr anfassen
	_portal_melden()
	if ist_portal_karte() and map.has_boss and not _boss_alive and not _fenster_vor_der_welt():
		# Co-op-Gast: Der Host hat den Portal-Boss besiegt, während dieser
		# Spieler die Karte vor sich hatte. Sonst öffnet _ready das Fenster.
		_show_completion()
		return
	_welt.aktualisieren(delta, self)
	_hud_aktualisieren()


## Kopfzeile, Party-Leiste und Minimap. Steht die Szene (Fenster nach dem
## Boss), ruft _process das nicht mehr: _show_completion füllt sie einmal.
func _hud_aktualisieren() -> void:
	_hud.aktualisieren(card.display_name, {
		"stufe": Loc.pick("Gegnerstufe %d", "Enemy tier %d") % _stufe(),
		"ebene": _ebenen_chip(),
		"ziel": DungeonGenerator.boss_ziel_text(floor_index, map.has_boss, card),
		"portal": _portal_chip(),
		"serie": DungeonGenerator.serien_chip(GameState.serie()),
		"gegner": Loc.pick("Gegner %d", "Enemies %d") % (_enemies.size() + (1 if _boss_alive else 0)),
		"gold": "Gold %d" % GameState.gold,
		"regel": Sonderregeln.name_von(card),
		"tresor": "" if _tresor.is_empty() else (Loc.pick("Tresor: Schlüssel da", "Vault: key found")
			if hat_schluessel() else Loc.pick("Tresor: Schlüssel fehlt", "Vault: key missing")),
		"segen": _segen_text(),
	}, GameState.party)
	if _minimap != null:
		_minimap.aktualisieren()


## Wo die Party steht, eindeutig fürs Netz: Haupt-Ebene = ihr Index,
## Portal-Karte = Net.PORTAL_ORT_BASIS + Nummer (GameState.ort_id_aktuell).
func ort_id() -> int:
	return GameState.ort_id_aktuell()


## Zeigt die Szene gerade eine Portal-Karte (statt des Haupt-Dungeons)?
func ist_portal_karte() -> bool:
	return card != null and card.portal_ebenen > 0


## Ebenen-Chip: „Ebene 4 · Arena · Welle 2/3“, in einer Portal-Karte
## „Ebene 1/3“ und „Boss-Ebene 3/3“.
func _ebenen_chip() -> String:
	var text: String
	if ist_portal_karte():
		text = (Loc.pick("Boss-Ebene %d/%d", "Boss floor %d/%d") if map.has_boss
			else Loc.pick("Ebene %d/%d", "Floor %d/%d")) % [floor_index + 1, PortalKarte.ebenen_gesamt(card)]
	else:
		text = DungeonGenerator.ebenen_text(floor_index, map.has_boss)
	if map.ebenen_art != DungeonGenerator.EbenenArt.NORMAL:
		text += " · " + EbenenArten.chip(map, GameState.current_run["defeated"], floor_index, FLOOR_ID_OFFSET)
	return text


## Arena: beim Wellenwechsel (und nach dem Sieg) eine kurze Meldung; die erste
## Welle steht schon im Hinweis beim Betreten der Ebene.
func _arena_melden() -> void:
	var text := _arena_meldung()
	if not text.is_empty():
		_show_message(text)


## Der Text dazu, einmal je Wechsel (leer: nichts Neues).
func _arena_meldung() -> String:
	if map.ebenen_art != DungeonGenerator.EbenenArt.ARENA:
		return ""
	var defeated: Array = GameState.current_run["defeated"]
	var aktuelle := EbenenArten.welle(map, defeated, floor_index, FLOOR_ID_OFFSET)
	if not GameState.current_run.has("arena_gemeldet"):
		GameState.current_run["arena_gemeldet"] = {}
	var gemeldet: Dictionary = GameState.current_run["arena_gemeldet"]
	var schluessel := str(floor_index)
	var zuletzt := int(gemeldet.get(schluessel, 0))
	if aktuelle == zuletzt:
		return ""
	gemeldet[schluessel] = aktuelle
	return EbenenArten.wellen_meldung(map, defeated, floor_index, FLOOR_ID_OFFSET)


## Host: Ist eine Welle besiegt, kommt die nächste in den Bestand, mit Abstand zu
## allen Spielern auf der Ebene. true = etwas kam dazu.
func _welle_nachruecken(bestand: Array) -> bool:
	var spieler: Array[Vector2i] = [_pos_to_cell(player_pos)]
	for wer in Net.remote_players:
		if int(Net.remote_players[wer]["floor"]) == ort_id():
			spieler.append(_pos_to_cell(Net.remote_players[wer]["pos"]))
	var standen := bestand.size()
	if not EbenenArten.nachruecken(map, bestand, GameState.current_run["defeated"], floor_index, FLOOR_ID_OFFSET):
		return false
	for i in range(standen, bestand.size()):
		var cell := _wellen_platz(Vector2i(int(bestand[i][1]), int(bestand[i][2])), bestand, i, spieler)
		bestand[i][1] = cell.x
		bestand[i][2] = cell.y
	return true


## Feld für Gruppe `nr` einer neuen Welle: das aus dem Generator oder das nächste
## daran mit WELLEN_ABSTAND zu allen Spielern (geht das nirgends: das fernste).
## Zu anderen Gruppen und zur Treppe gilt der Abstand des Generators.
func _wellen_platz(wunsch: Vector2i, bestand: Array, nr: int, spieler: Array[Vector2i]) -> Vector2i:
	var bestes := wunsch
	var bester_wert := -INF
	for feld in map.floor_cells():
		if absi(feld.x - map.arena_treppe.x) + absi(feld.y - map.arena_treppe.y) < 5:
			continue
		var frei := true
		for i in bestand.size():
			if i != nr and Vector2(feld - Vector2i(int(bestand[i][1]), int(bestand[i][2]))).length() < DungeonGenerator.ARENA_ABSTAND:
				frei = false
				break
		if not frei:
			continue
		var abstand := INF
		for stelle in spieler:
			abstand = minf(abstand, Vector2(feld - stelle).length())
		var wert := minf(abstand, WELLEN_ABSTAND) * 100.0 - Vector2(feld - wunsch).length()
		if wert > bester_wert:
			bester_wert = wert
			bestes = feld
	return bestes


## Arena geschafft, und die Szene steht schon: Treppe und Beute-Truhe baut nur
## _ready, also neu laden. true = sie lädt neu.
func _arena_ausgang_laden() -> bool:
	if map.stairs_cell == map.arena_treppe \
			or not EbenenArten.geschafft(map, GameState.current_run["defeated"], floor_index, FLOOR_ID_OFFSET):
		return false
	_entering_battle = true
	FeldFenster.schliessen(_feld_fenster)  # Co-op: die Welt läuft weiter
	GameState.current_run["player_pos"] = player_pos
	Blende.neu_laden(Blende.Art.ORT)
	return true


## Chip für den Schrein-Segen, der auf den nächsten Kampf wartet (leer:
## keiner). Der Kampf verbraucht ihn beim Start — beim Host. Ein Koop-Gast
## erfährt davon nichts, sein eigener Eintrag bliebe für den ganzen Lauf
## stehen: bei ihm kein Chip (die Meldung am Schrein bekommt er weiter).
func _segen_text() -> String:
	if GameState.coop_guest_run:
		return ""
	var segen: StringName = GameState.current_run.get("blessing", &"")
	if segen == &"":
		return ""
	return Loc.pick("Segen: %s", "Blessing: %s") % DungeonGenerator.segen_wirkung(segen)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	if hinweis_offen():
		return  # der Hinweis schließt mit OK; darunter öffnet nichts
	# Händler-Fenster offen: Esc schließt es, sonst bedient die Tastatur das Fenster.
	if HaendlerFenster.ist_offen(_haendler_fenster):
		if event.keycode == KEY_ESCAPE:
			HaendlerFenster.schliessen(_haendler_fenster)
			get_viewport().set_input_as_handled()
		return
	if RaststaetteFenster.ist_offen(_raststaette_fenster):
		if event.keycode == KEY_ESCAPE:
			RaststaetteFenster.schliessen(_raststaette_fenster)
			get_viewport().set_input_as_handled()
		return
	# Feldfenster: Esc oder seine eigene Taste schließt es.
	if FeldFenster.ist_offen(_feld_fenster):
		if event.keycode == KEY_ESCAPE or event.is_action_pressed(&"open_feld"):
			FeldFenster.schliessen(_feld_fenster)
			get_viewport().set_input_as_handled()
		return
	# Rückfrage offen: Esc nimmt sie zurück, sonst bedient die Tastatur das Fenster.
	if verlassen_offen():
		if event.keycode == KEY_ESCAPE:
			_verlassen_schliessen()
			get_viewport().set_input_as_handled()
		return
	if treppe_offen():
		if event.keycode == KEY_ESCAPE:
			_treppe_schliessen()
			get_viewport().set_input_as_handled()
		return
	if brunnen_offen():
		if event.keycode == KEY_ESCAPE:
			_brunnen_schliessen()
			get_viewport().set_input_as_handled()
		return
	if portal_offen():
		if event.keycode == KEY_ESCAPE:
			_portal_schliessen()
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE:
		if GameState.coop_guest_run and not (ist_portal_karte() and is_instance_valid(_abschluss)):
			# Gast verlässt den Dungeon des Hosts — der Run wird verworfen. Nur im
			# Ergebnisfenster einer Portal-Karte wählt Esc wie sonst den Knopf vor.
			Net.leave_map()
			Blende.zu(MAIN_SCENE, Blende.Art.ORT)
		elif is_instance_valid(_abschluss):
			# Im Rastlager steht die Rückkehr in die Stadt schon als Knopf da
			# (der letzte), nach einer Portal-Karte die auf die Haupt-Ebene: Esc
			# wählt ihn vor, E bestätigt.
			_abschluss_zurueck_vorwaehlen()
		elif not _entering_battle and not is_instance_valid(_taschen_fenster) and Net.abstimmung.is_empty():
			# Verlassen beendet den Lauf (in einer Portal-Karte nur diese): erst
			# nachfragen. Taschen-Fenster und eine laufende Abstimmung wollen
			# zuerst ihre Antwort.
			_verlassen_fragen()
	elif event.is_action_pressed(&"open_inventory"):
		_menue_oeffnen(INVENTORY_SCENE)
	elif event.is_action_pressed(&"open_workshop") and not GameState.coop_guest_run:
		_menue_oeffnen(WORKSHOP_SCENE)
	elif event.is_action_pressed(&"open_feld"):
		get_viewport().set_input_as_handled()
		_feld_oeffnen()
	elif event.is_action_pressed(&"interact"):
		# Steht der Hinweis noch aus, zeigt [E] ihn erst: ein zweiter schneller
		# Druck löst so nichts Ungesehenes aus (Opferstein neben Schrein).
		if _hinweis_faellig and not _ereignis_nah.is_empty():
			_hinweis_zeigen()
		else:
			ereignis_benutzen()


## Inventar oder Werkstatt mitten im Dungeon (auch aus dem Rastlager); zurück
## geht es an dieselbe Stelle. Skills umbauen geht überall außer im Kampf.
func _menue_oeffnen(pfad: String) -> void:
	if _abstimmung_sperrt():
		return
	GameState.current_run["player_pos"] = player_pos
	GameState.ui_return_scene = DUNGEON_SCENE_PATH
	_abwesend_melden("menue")
	Blende.zu(pfad, Blende.Art.MENUE)


## Host: Er geht in ein Menü oder einen Kampf, sein Held bleibt auf der Ebene.
## Gäste sehen daran, dass er gerade keinen Kampf annimmt (_truhe_ohne_host).
## Zurück in der Szene meldet ihn _process wieder ohne Grund.
func _abwesend_melden(grund: String) -> void:
	if Net.role == Net.Role.HOST:
		Net.update_presence(player_pos, ort_id(), 0.0, grund)


func _fenster_vor_der_welt() -> bool:
	return (is_instance_valid(_taschen_fenster) and not _taschen_fenster.is_queued_for_deletion()) \
		or BossWahlFenster.offenes(self) != null \
		or HaendlerFenster.ist_offen(_haendler_fenster) or RaststaetteFenster.ist_offen(_raststaette_fenster) \
		or FeldFenster.ist_offen(_feld_fenster) \
		or hinweis_offen() or verlassen_offen() or treppe_offen() or brunnen_offen() or portal_offen()


# --- Bewegung -----------------------------------------------------------------

func _move_player(delta: float) -> void:
	_held_steht = true
	var dir := Vector2.ZERO
	if Input.is_action_pressed(&"move_left") or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_action_pressed(&"move_right") or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_action_pressed(&"move_up") or Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_action_pressed(&"move_down") or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	if dir != Vector2.ZERO:
		# 45°-Kamera: "W" heißt "nach oben im Bild", nicht "Karten-Norden".
		dir = _welt.bildschirm_zu_karte(dir)
		_ki_autopilot_abbrechen()  # Tastatur übernimmt sofort
	else:
		dir = _ki_autopilot()  # schon in Kartenkoordinaten
	if dir == Vector2.ZERO:
		return
	_held_steht = false
	_blick = dir.normalized()
	var motion := dir.normalized() * SPEED * delta
	# Achsen getrennt bewegen, damit man an Wänden entlanggleitet.
	var next_x := player_pos + Vector2(motion.x, 0)
	if _fits(next_x):
		player_pos = next_x
	var next_y := player_pos + Vector2(0, motion.y)
	if _fits(next_y):
		player_pos = next_y


## KI-Brücke (nur mit Startschalter --ki aktiv): Laufrichtung des Autopiloten
## in Kartenkoordinaten — ZERO, wenn keiner läuft.
func _ki_autopilot() -> Vector2:
	var ki := get_node_or_null(^"/root/KiBruecke")
	return ki.autopilot_richtung(self) if ki != null else Vector2.ZERO


func _ki_denkpause() -> bool:
	var ki := get_node_or_null(^"/root/KiBruecke")
	return ki != null and ki.denkpause()


func _ki_autopilot_abbrechen() -> void:
	var ki := get_node_or_null(^"/root/KiBruecke")
	if ki != null and ki.aktiv:
		ki.autopilot_stoppen()


func _fits(center: Vector2) -> bool:
	for offset in [Vector2(-PLAYER_HALF, -PLAYER_HALF), Vector2(PLAYER_HALF, -PLAYER_HALF),
			Vector2(-PLAYER_HALF, PLAYER_HALF), Vector2(PLAYER_HALF, PLAYER_HALF)]:
		if not map.is_walkable_px(center + offset):
			return false
	return true


## Gegner sehen den Spieler nur per Sichtlinie (Wände blockieren komplett)
## und nur in Wahrnehmungsreichweite. Einmal entdeckt, jagen sie ihn —
## verlieren sie den Sichtkontakt (Spieler biegt um die Ecke), suchen sie
## kurz die letzte bekannte Stelle ab und geben dann auf; ebenso, wenn der
## Spieler zu weit weg ist. Kurven kosten Tempo (siehe DREH_TEMPO).
func _move_enemies(delta: float) -> void:
	var avg_level := _average_party_level()
	var level_diff := _stufe() - avg_level  # positiv: Dungeon ist der Party voraus
	var player_cell := _pos_to_cell(player_pos)
	var ueberlegen := _ueberlegen()
	for enemy in _enemies:
		enemy["marker_zeit"] = maxf(0.0, enemy.get("marker_zeit", 0.0) - delta)
		var archetype: EnemyArchetype = enemy.get("archetype")
		if archetype == null:
			continue
		var enemy_pos: Vector2 = enemy["pos"]
		var distance := enemy_pos.distance_to(player_pos)
		var awareness: float = AWARENESS_RANGE.get(archetype.temperament, 200.0)
		var sieht := distance <= awareness * AUFGEBEN_FAKTOR \
			and map.has_line_of_sight(_pos_to_cell(enemy_pos), player_cell)
		var jagd: bool = enemy.get("jagd", false)

		if not jagd:
			if sieht and distance <= awareness and _bemerkt(enemy, enemy_pos, distance):
				enemy["jagd"] = true
				enemy["such_zeit"] = SUCH_DAUER
				_setze_marker(enemy, "!")
			else:
				_wander(enemy, delta)
				continue
		elif distance > awareness * AUFGEBEN_FAKTOR:
			_aufgeben(enemy)
			_wander(enemy, delta)
			continue

		var ziel := player_pos
		if sieht:
			enemy["zuletzt_gesehen"] = player_pos
			enemy["such_zeit"] = SUCH_DAUER
		else:
			# Kein Sichtkontakt mehr: zur letzten bekannten Stelle, dann aufgeben.
			ziel = enemy.get("zuletzt_gesehen", player_pos)
			enemy["such_zeit"] = enemy.get("such_zeit", SUCH_DAUER) - delta
			if enemy["such_zeit"] <= 0.0 or enemy_pos.distance_to(ziel) < 6.0:
				_aufgeben(enemy)
				_wander(enemy, delta)
				continue

		var should_flee := false
		match archetype.temperament:
			Enums.Temperament.SKITTISH, Enums.Temperament.TERRITORIAL:
				should_flee = level_diff < -FLEE_LEVEL_THRESHOLD
			Enums.Temperament.AGGRESSIVE:
				should_flee = false
		if ueberlegen:
			should_flee = true  # vor einer weit stärkeren Party flieht jeder

		var wunsch := (ziel - enemy_pos).normalized()
		if should_flee:
			wunsch = -wunsch
		var speed := _jagd_tempo(archetype)
		if should_flee:
			speed *= 1.25  # Flucht ist etwas schneller als Verfolgung.
		_steuern(enemy, wunsch, speed, delta)


## Höchsttempo auf Geraden: Jäger leicht über Spielertempo, Brocken langsam.
static func _jagd_tempo(archetype: EnemyArchetype) -> float:
	var agi := archetype.base_stats.agility
	if agi >= JAEGER_AB_AGILITAET:
		return SPEED * minf(JAEGER_TEMPO_MAX, 1.0 + (agi - 6) * JAEGER_TEMPO_PRO_AGI)
	return 40.0 + agi * 6.0


## Kurventräge Bewegung: der Kurs dreht nur begrenzt schnell zur Wunsch-
## richtung, und je schärfer die Kurve, desto langsamer (Looping-Prinzip).
func _steuern(enemy: Dictionary, wunsch: Vector2, speed: float, delta: float) -> void:
	if wunsch == Vector2.ZERO:
		return
	var kurs: Vector2 = enemy.get("kurs", wunsch)
	var winkel := kurs.angle_to(wunsch)
	var max_dreh := DREH_TEMPO * delta
	kurs = kurs.rotated(clampf(winkel, -max_dreh, max_dreh)).normalized()
	enemy["kurs"] = kurs
	var gerade := clampf(kurs.dot(wunsch), 0.0, 1.0)
	var tempo := speed * lerpf(KURVEN_TEMPO_MIN, 1.0, gerade * gerade)
	_enemy_schritt(enemy, kurs * tempo * delta)


## Schritt mit Wand-Gleiten: geht der volle Schritt nicht, wenigstens
## entlang einer Achse — sonst kleben Gegner in Kurven an Ecken fest.
func _enemy_schritt(enemy: Dictionary, schritt: Vector2) -> void:
	var pos: Vector2 = enemy["pos"]
	for versuch in [schritt, Vector2(schritt.x, 0.0), Vector2(0.0, schritt.y)]:
		if versuch != Vector2.ZERO and _enemy_fits(pos + versuch):
			enemy["pos"] = pos + versuch
			return


func _aufgeben(enemy: Dictionary) -> void:
	enemy["jagd"] = false
	enemy["wander_target"] = enemy["home"]  # trottet zurück zu seinem Revier
	enemy["wander_timer"] = randf_range(WANDER_INTERVAL_MAX, WANDER_INTERVAL_MAX * 1.5)
	_setze_marker(enemy, "?")


## „!“ = bemerkt (einmal je Jagdbeginn), „?“ = Spur verloren — je mit Klang.
func _setze_marker(enemy: Dictionary, zeichen: String) -> void:
	enemy["marker"] = zeichen
	enemy["marker_zeit"] = MARKER_DAUER
	Sfx.play(&"alarm" if zeichen == "!" else &"entwarnung")


## Ziellos in der Nähe des Spawnpunkts umherlaufen, solange der Spieler
## außer Sicht ist — wechselt alle paar Sekunden das Ziel.
func _wander(enemy: Dictionary, delta: float) -> void:
	enemy["wander_timer"] = enemy.get("wander_timer", 0.0) - delta
	if enemy["wander_timer"] <= 0.0:
		enemy["wander_timer"] = randf_range(WANDER_INTERVAL_MIN, WANDER_INTERVAL_MAX)
		var home: Vector2 = enemy["home"]
		for attempt in 6:
			var candidate := home + Vector2(
				randf_range(-WANDER_LEASH, WANDER_LEASH),
				randf_range(-WANDER_LEASH, WANDER_LEASH))
			if _enemy_fits(candidate):
				enemy["wander_target"] = candidate
				break
	var target: Vector2 = enemy.get("wander_target", enemy["home"])
	var enemy_pos: Vector2 = enemy["pos"]
	var to_target := target - enemy_pos
	if to_target.length() < 4.0:
		return
	# Kurs mitführen, damit der Übergang ins Jagen nicht ruckt.
	enemy["kurs"] = to_target.normalized()
	_enemy_schritt(enemy, to_target.normalized() * WANDER_SPEED * delta)


func _pos_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / DungeonMap.TILE_SIZE), floori(pos.y / DungeonMap.TILE_SIZE))


func _enemy_fits(center: Vector2) -> bool:
	for offset in [Vector2(-ENEMY_HALF, -ENEMY_HALF), Vector2(ENEMY_HALF, -ENEMY_HALF),
			Vector2(-ENEMY_HALF, ENEMY_HALF), Vector2(ENEMY_HALF, ENEMY_HALF)]:
		if not map.is_walkable_px(center + offset):
			return false
	return true


func _average_party_level() -> float:
	if GameState.party.is_empty():
		return 1.0
	var total := 0
	for member in GameState.party:
		total += member.level
	return float(total) / GameState.party.size()


# --- Interaktion ----------------------------------------------------------------

func _check_contacts() -> void:
	# Truhen, Tresor und Events sind PRO SPIELER (DQ9-Grotten): jeder nutzt
	# sie selbst und bekommt eigene Beute (_lokale_kontakte). Kämpfe fordern
	# Gäste beim Host an (_check_guest_contacts).
	if _lokale_kontakte():
		return
	if GameState.coop_guest_run:
		_check_guest_contacts()
		return
	for enemy in _enemies:
		if _ruhe_zeit > 0.0:
			break  # eben aus einem Portal zurück
		# Flucht-Schonfrist: der Gegner, vor dem wir gerade geflohen sind,
		# schnappt erst wieder zu, wenn die Party auf Abstand war.
		if _floor_id(enemy["id"]) == GameState.flee_grace_enemy:
			if not GameState.schonfrist_aktiv(player_pos.distance_to(enemy["pos"]),
					CONTACT_DIST, Time.get_ticks_msec(), GameState.flee_grace_bis_ms):
				GameState.flee_grace_enemy = -1
			else:
				continue
		if player_pos.distance_to(enemy["pos"]) < CONTACT_DIST:
			if _ueberlegen():
				_sofortsieg(enemy)
			else:
				_start_battle(enemy["id"], false, _ueberraschung_fuer(enemy))
			return
	var am_boss := _boss_alive \
		and player_pos.distance_to(DungeonMap.cell_center_px(map.boss_cell)) < CONTACT_DIST + 8
	if am_boss and not _boss_nah:
		_boss_nah = true
		if Net.abstimmung_starten("boss", ort_id()):
			_show_message(Loc.pick("Abstimmung: Boss angreifen …", "Vote: attack the boss …"))
		else:
			_start_battle(-1, true)
		return
	_boss_nah = am_boss
	_treppe_pruefen()


## Treppe: eine Ebene tiefer (die letzte führt zur Boss-Ebene). Mit Mitspielern auf
## der Ebene stimmen alle ab und gehen gemeinsam.
func _treppe_pruefen() -> void:
	var an_treppe := map.stairs_cell.x >= 0 \
		and player_pos.distance_to(DungeonMap.cell_center_px(map.stairs_cell)) < CONTACT_DIST
	if an_treppe and not _treppe_nah and not _treppe_ohne_host():
		var offen := _treppe_offenes()
		if offen.is_empty():
			_treppe_nehmen()
		else:
			_treppe_fragen(offen)
	_treppe_nah = an_treppe


## Ein Co-op-Gast nimmt die Treppe nur mit dem Host zusammen: Der Lauf und
## seine Ebene gehören dem Host. true (mit Meldung) = der Host ist nicht hier.
func _treppe_ohne_host() -> bool:
	if not GameState.coop_guest_run or Net.host_am_ort(ort_id()):
		return false
	Sfx.play(&"fehler")
	_show_message(Loc.pick("Der Host ist nicht auf dieser Ebene.", "The host is not on this floor."))
	return true


## Risiko-Truhe eines Gasts: Ein Mimic wird beim Host gekämpft. Ist der nicht hier
## oder gerade in einem Menü oder Kampf, bleibt sie zu (true, mit Meldung).
func _truhe_ohne_host() -> bool:
	if _treppe_ohne_host():
		return true
	if not GameState.coop_guest_run or not Net.remote_players.values().any(func(info: Dictionary) -> bool:
			return bool(info["daten"].get("host", false)) and info["drin"] != ""):
		return false
	Sfx.play(&"fehler")
	_show_message(Loc.pick("Der Host ist in einem Menü oder im Kampf. Die Truhe bleibt zu.",
		"The host is in a menu or in battle. The chest stays closed."))
	return true


## Treppe nehmen: im Koop stimmen alle ab, sonst geht es sofort hinab.
func _treppe_nehmen() -> void:
	if _treppe_ohne_host():
		return
	if Net.abstimmung_starten("treppe", ort_id()):
		_show_message(Loc.pick("Abstimmung: Treppe nach unten …", "Vote: take the stairs down …"))
	else:
		_ebene_runter()


func treppe_offen() -> bool:
	return is_instance_valid(_treppe_fenster) and not _treppe_fenster.is_queued_for_deletion()


## Was der Held auf dieser Ebene schon kennt und noch nicht geholt hat: Truhen,
## die schon im Bild waren (es gibt keinen Nebel des Krieges, „gesehen“ heißt
## „war im Bild“), ein Tresor, dessen Schlüssel er trägt, und ein Portal. Leer:
## Die Treppe nimmt er ohne Rückfrage.
func _treppe_offenes() -> Array[String]:
	var zeilen: Array[String] = []
	var truhen := 0
	for chest in _chests:
		if _explored_cells.has(_pos_to_cell(chest["pos"])):
			truhen += 1
	if truhen == 1:
		zeilen.append(Loc.pick("1 Truhe", "1 chest"))
	elif truhen > 1:
		zeilen.append(Loc.pick("%d Truhen", "%d chests") % truhen)
	if not _tresor.is_empty() and hat_schluessel():
		zeilen.append(Loc.pick("Tresor (Schlüssel gefunden)", "Vault (key found)"))
	if not _bekanntes_portal().is_empty():
		zeilen.append(Loc.pick("1 Portal", "1 portal"))
	return zeilen


func _ebene_runter() -> void:
	# Szenenwechsel: die alte Szene ist sofort aus dem Baum, _process darf die
	# Welt/HUD danach nicht mehr anfassen (sonst Fehler ohne Viewport).
	_entering_battle = true
	Sfx.play(&"treppe")
	# Die Daten der alten Ebene fallen weg (es geht nie zurück nach oben).
	GameState.ebene_wechseln(floor_index + 1)
	Blende.neu_laden(Blende.Art.ORT)


## Truhen, Tresor, Schreine, Risiko-Truhen, Opferstein — für Host UND Gäste,
## jeder mit eigener Beute. true = ein Mimic-Kampf beginnt (Host).
func _lokale_kontakte() -> bool:
	for chest in _chests.duplicate():
		if player_pos.distance_to(chest["pos"]) < CONTACT_DIST:
			if randf() < Sonderregeln.mimic_chance(card):
				GameState.current_run["opened"].append(_floor_id(chest["id"]))
				_chests.erase(chest)
				_start_mimic_battle({"id": MIMIC_TRUHEN_ID + int(chest["id"])})
				if _entering_battle:
					return true
				continue
			_open_chest(chest)
	var am_tresor := not _tresor.is_empty() and player_pos.distance_to(_tresor["pos"]) < CONTACT_DIST
	if am_tresor and not _tresor_nah:
		if hat_schluessel():
			_tresor_oeffnen()
		else:
			_show_message(Loc.pick("Der Tresor ist verschlossen. Ein Gegner dieser Ebene trägt den Schlüssel.",
				"The vault is locked. An enemy on this floor carries the key."))
	_tresor_nah = am_tresor
	# Dungeon-Events: alle verlangen [E] (Spieltest 2026-10-22: im Vorbeigehen
	# verbrauchte Mana-Schreine bei voller MP), auch die Risiko-Truhe: ihr
	# Hinweis nennt das Risiko, bevor sie sich öffnet.
	var nah: Dictionary = {}
	var nah_abstand := EREIGNIS_DIST  # bei mehreren in Reichweite gilt das nächste
	for event in _events:
		var abstand := player_pos.distance_to(event["pos"])
		if abstand < nah_abstand:
			nah = event
			nah_abstand = abstand
	if nah != _ereignis_nah:
		_hinweis_faellig = true
	_ereignis_nah = nah
	_hinweis_pflegen()
	return false


## Der Hinweis steht, solange der Held in Reichweite ist. Er wartet, bis eine
## andere Meldung abgelaufen ist (sonst war ein Ergebnis wie „Die Taverne ist
## voll“ sofort weg), und kommt danach wieder; einen Hinweis ersetzt er sofort.
## Hinter einem offenen Fenster steht er nicht.
func _hinweis_pflegen() -> void:
	if _ereignis_nah.is_empty():
		_hinweis_faellig = false
	if _ereignis_nah.is_empty() or _fenster_vor_der_welt():
		if _hinweis_steht():
			_hud.meldung_zeigen("")
	elif _hud.meldung() == "" or (_hinweis_faellig and _hinweis_steht()):
		_hinweis_zeigen()


## Ohne Zeitgeber: _hinweis_pflegen räumt ihn ab, wenn der Held weggeht.
func _hinweis_zeigen() -> void:
	var neu := _hinweis_faellig
	_hinweis_faellig = false
	_hinweis_text = ereignis_text(_ereignis_nah)
	_meldung_nr += 1  # der Zeitgeber einer früheren Meldung lässt ihn stehen
	_hud.meldung_zeigen(_hinweis_text)
	if neu:
		_ki_melden(_hinweis_text)


## Steht in der Meldungszeile gerade der Hinweis zu einem Ereignis?
func _hinweis_steht() -> bool:
	return _hinweis_text != "" and _hud.meldung() == _hinweis_text


## Hinweis vor einem [E]-Ereignis: was es tut.
func ereignis_text(event: Dictionary) -> String:
	return DungeonGenerator.ereignis_hinweis(event["type"], Settings.key_name(&"interact"))


## [E] vor einem Ereignis. Schreine wirken nur, wenn sie etwas bringen —
## sonst bleiben sie stehen.
func ereignis_benutzen() -> void:
	if _ereignis_nah.is_empty() or _entering_battle:
		return
	var event := _ereignis_nah
	if event["type"] == DungeonGenerator.EventType.SACRIFICE:
		_do_sacrifice(event)
		return
	if event["type"] == DungeonGenerator.EventType.RISK_CHEST:
		if not _truhe_ohne_host():
			_open_risk_chest(event)
		return
	if event["type"] == DungeonGenerator.EventType.HAENDLER:
		_haendler_oeffnen(event)
		return
	if event["type"] == DungeonGenerator.EventType.RASTSTAETTE:
		_raststaette_oeffnen()
		return
	if event["type"] == DungeonGenerator.EventType.GEFANGENER:
		if _waechter_besiegt(event):
			_gefangenen_befreien(event)
		else:
			_waechter_kampf(event)
		return
	if event["type"] == DungeonGenerator.EventType.WAECHTER_TRUHE:
		if _waechter_besiegt(event):
			_bewachte_truhe_oeffnen(event)
		else:
			_waechter_kampf(event)
		return
	if event["type"] == DungeonGenerator.EventType.BRUNNEN:
		_brunnen_fragen(event)
		return
	if event["type"] == DungeonGenerator.EventType.PORTAL:
		_portal_fragen(event)
		return
	var grund := _schrein_nutzlos(event)
	if not grund.is_empty():
		Sfx.play(&"fehler")
		_show_message(grund)
		return
	_ereignis_nah = {}
	_use_shrine(event)


## Leer = der Schrein bringt etwas; sonst der Grund, warum nicht.
func _schrein_nutzlos(event: Dictionary) -> String:
	match event["type"]:
		DungeonGenerator.EventType.SHRINE_HEAL:
			for member in GameState.party:
				if member.is_alive() and member.hp < member.max_hp:
					return ""
			return Loc.pick("Die Party hat volle HP.", "The party is at full HP.")
		DungeonGenerator.EventType.SHRINE_MANA:
			for member in GameState.party:
				if member.is_alive() and member.mp < member.max_mp:
					return ""
			return Loc.pick("Die Party hat volle MP.", "The party is at full MP.")
		DungeonGenerator.EventType.SHRINE_POWER:
			if GameState.current_run.get("blessing", &"") == &"segen_kraft":
				return Loc.pick("Dieser Segen liegt schon auf der Party.", "This blessing is already on the party.")
		DungeonGenerator.EventType.SHRINE_WARD:
			if GameState.current_run.get("blessing", &"") == &"segen_schutz":
				return Loc.pick("Dieser Segen liegt schon auf der Party.", "This blessing is already on the party.")
	return ""


# --- Co-op --------------------------------------------------------------------

var _guest_hint_ms := 0
## Drossel für Kampf-Anforderungen an den Host (kein Nachrichten-Spam).
var _contact_sent_ms := 0


## Truhe öffnen — für Host UND Gäste: Truhen sind PRO SPIELER (Spieltest-
## Wunsch: beide dürfen öffnen, ohne sie dem anderen wegzunehmen). Die
## Beute landet im eigenen Spielstand; "opened" ist nur noch lokal.
func _open_chest(chest: Dictionary) -> void:
	var truhen_gold := _serien_gold(chest["gold"])
	GameState.gold += truhen_gold
	GameState.bilanz_add("gold", truhen_gold)
	GameState.current_run["opened"].append(_floor_id(chest["id"]))
	_chests.erase(chest)
	var rarity: Enums.Rarity = chest["rarity"]
	var message := DungeonGenerator.truhen_meldung(rarity, truhen_gold)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# Jede Truhe enthält genau EIN Item — die Truhen-Rarität bestimmt
	# dessen Rarität (nicht die Häufigkeit).
	var item := LootGenerator.roll_item_with_rarity(_stufe(), rarity, rng)
	message += "  %s!" % item.get_display_name()
	var icons: Array = [{"symbol": &"gold"}, {"base": item.base, "item": item}]
	GameState.bilanz_item(item.rarity)
	var weg := GameState.beute_aufnehmen(item)
	if weg == GameState.BeuteWeg.VERKAUFT:
		message += Loc.pick("  (automatisch verkauft, +%d Gold)", "  (sold automatically, +%d gold)") \
			% LootGenerator.sell_price(item)
	elif weg == GameState.BeuteWeg.WARTET:
		message += Loc.pick("  (Taschen voll, wartet)", "  (bags full, waiting)")
	# Selten liegt eine Mini-Medaille obendrauf (Händler-Tauschware). Der Wurf
	# fällt immer, damit die folgenden gleich bleiben.
	if rng.randf() < 0.12 and _medaille_moeglich():
		GameState.medaille()
		message += Loc.pick("  +1 Mini-Medaille!", "  +1 mini medal!")
		icons.append({"symbol": &"medaille"})
	# Truhen enthalten oft zusätzlich Crafting-Materialien.
	if rng.randf() < 0.5:
		var material := MaterialLibrary.roll(rng, _stufe())
		var amount := rng.randi_range(1, 2)
		GameState.add_material(material, amount)
		GameState.bilanz_add("materialien", amount)
		message += "  +%d %s!" % [amount, MaterialLibrary.display_name(material)]
		icons.append({"material": material})
	Sfx.play(&"truhe")
	_beute_zeigen(chest["pos"], item)
	_show_message(message, icons)
	_taschen_pruefen()


## Beute-Inszenierung am Fundort: eine Lichtsäule in der Seltenheitsfarbe
## (höher und länger je seltener; gewöhnliche Funde ohne Säule) und ein
## Namensschild, das darüber aufsteigt. Behaltene Funde bekommen Marken aufs
## Schild und die Item-Karte mit dem Vergleich (nach beute_aufnehmen rufen).
const BEUTE_SAEULE := {
	Enums.Rarity.MAGIC: [0.9, 2.2], Enums.Rarity.RARE: [1.3, 3.0], Enums.Rarity.EPIC: [1.7, 3.6],
	Enums.Rarity.LEGENDARY: [2.2, 4.2],
}


func _beute_zeigen(pos: Vector2, item: ItemInstance) -> void:
	var farbe: Color = LootGenerator.RARITY_COLORS[item.rarity]
	if BEUTE_SAEULE.has(item.rarity):
		var stufe: Array = BEUTE_SAEULE[item.rarity]
		_welt.truhen_schein(pos, farbe, float(stufe[0]), float(stufe[1]))
	if _hud != null:
		# Stehen noch Schilder früherer Funde, rückt das neue darüber.
		var davor := _hud.find_children("*", "BeuteSchild", false, false).size()
		var behalten := item in GameState.inventory or item in GameState.beute_warteliste
		var helden := GameState.eigene_helden()
		BeuteSchild.zeigen(_hud, item.get_display_name(), farbe,
			func() -> Vector2: return _welt.bildschirm_punkt_karte(pos, 1.3), davor,
			BeuteMarken.zeile(BeuteMarken.marken(item, helden)) if behalten else "",
			_hud.beute_ausweichen)
		if behalten:
			_hud.fund_karte_zeigen(item, BeuteMarken.vergleich(item, helden))


## Gast-Kontaktprüfung: Truhen öffnet der Gast selbst (eigene Beute),
## Gegner-Berührung FORDERT den Kampf beim Host an (der zieht alle Mitspieler
## derselben Ebene hinein) — Spieltest: „Gäste sollen Kämpfe auslösen und
## Truhen öffnen können“. Für Boss und Treppe stimmen alle ab.
func _check_guest_contacts() -> void:
	var now := Time.get_ticks_msec()
	if now - _contact_sent_ms > 1500 and _ruhe_zeit <= 0.0:
		for enemy in _enemies:
			if player_pos.distance_to(enemy["pos"]) < CONTACT_DIST:
				_contact_sent_ms = now
				Net.send_to_host("guest_contact",
					{"enemy": enemy["id"], "floor": ort_id()})
				_show_message(Loc.pick("Kampf angefordert — der Host zieht euch hinein …",
					"Battle requested — the host pulls you in …"))
				break
	var am_boss := _boss_alive and player_pos.distance_to(
		DungeonMap.cell_center_px(map.boss_cell)) < CONTACT_DIST + 8
	if am_boss and not _boss_nah and Net.abstimmung_starten("boss", ort_id()):
		_show_message(Loc.pick("Abstimmung: Boss angreifen …", "Vote: attack the boss …"))
	_boss_nah = am_boss
	_treppe_pruefen()


## Host: Ein Gast hat einen Gegner berührt — Kampf starten, wenn der Host
## auf DERSELBEN Ebene ist (Kämpfe ziehen nur Ebenen-Genossen hinein).
func _on_net_message(_peer_id: int, type: String, data: Dictionary) -> void:
	if _entering_battle or int(data.get("floor", -99)) != ort_id():
		return
	if type == "guest_mimic":
		# Die Risiko-/Schatzfieber-Truhe des Gastes war ein Mimic — gekämpft
		# wird beim Host (die eigene Truhe des Hosts bleibt unberührt).
		_start_mimic_battle({"id": int(data.get("id", 0))})
		return
	if type != "guest_contact":
		return  # einen Bosskampf beginnt nur die Abstimmung
	var enemy_id := int(data.get("enemy", -1))
	for enemy in _enemies:
		if int(enemy["id"]) == enemy_id:
			_start_battle(enemy_id, false)
			return


## Welt-Update vom Host: besiegte Gegner, geleerte Truhen und verbrauchte
## Events auch lokal ausblenden.
func _apply_remote_run_state() -> void:
	if not is_inside_tree():
		return  # Szenenwechsel läuft: Die nächste Szene liest den Stand selbst.
	for enemy in _enemies.duplicate():
		if _floor_id(enemy["id"]) in GameState.current_run["defeated"]:
			_enemies.erase(enemy)
	# Dynamische Gegner: Bestand des Hosts übernehmen (Neue rein, Gegangene raus).
	var bestand := _gegner_bestand()
	var ids := {}
	for eintrag in bestand:
		ids[int(eintrag[0])] = eintrag
	for enemy in _enemies.duplicate():
		if not ids.has(int(enemy["id"])):
			_enemies.erase(enemy)
		else:
			ids.erase(int(enemy["id"]))
	for id in ids:
		_gegner_hinzufuegen(id, Vector2i(int(ids[id][1]), int(ids[id][2])))
	for chest in _chests.duplicate():
		if _floor_id(chest["id"]) in GameState.current_run["opened"]:
			_chests.erase(chest)
	_boss_alive = map.has_boss and not GameState.current_run["boss_defeated"]
	_benutzte_portale_entfernen()
	# Der Gast kann schon hier stehen, wenn die Arena geschafft ist: Er hat das
	# Sieg-Fenster vor dem Host geschlossen, oder die Gruppe gab kampflos auf.
	if not _arena_ausgang_laden():
		_arena_melden()


## Portale gelten im Co-op für alle (anders als Schreine und Truhen): Hat der
## Host eines benutzt, verschwindet es auch hier.
func _benutzte_portale_entfernen(_ort := -1) -> void:
	for event in _events.duplicate():
		if event["type"] == DungeonGenerator.EventType.PORTAL \
				and _floor_id(event["id"]) in GameState.current_run.get("events_used", []):
			_events.erase(event)


## Host-Seite: nach jeder Welt-Änderung den Stand an alle Gäste schicken.
func _notify_coop_state() -> void:
	if Net.role == Net.Role.HOST:
		Net.notify_run_update()


## Netz-Positionen kommen ~12×/s — die Anzeige gleitet mit Spieler-Tempo
## hinterher, damit Mitspieler flüssig laufen statt zu teleportieren.
func _smooth_remote_players(delta: float) -> void:
	for who in Net.remote_players:
		var target: Vector2 = Net.remote_players[who]["pos"]
		var current: Vector2 = _remote_display.get(who, target)
		if current.distance_to(target) > 120.0:
			current = target  # Ebenenwechsel/Teleport: nicht quer laufen
		else:
			current = current.move_toward(target, SPEED * 1.3 * delta)
		_remote_display[who] = current
	for who in _remote_display.keys():
		if not Net.remote_players.has(who):
			_remote_display.erase(who)


## Gast: Der Host hat einen Kampf begonnen — kämpft mein Held mit?
func _on_coop_battle_started(data: Dictionary) -> void:
	var host_name := String(data.get("host", "?"))
	var fighters: Array = data.get("fighters", [])
	if Net.my_hero_name() in fighters:
		# Mein Held kämpft mit » eigene Kampfansicht öffnen: Der Gast wählt
		# die Aktionen seines Helden selbst (Kommandophase beim Host).
		GameState.current_run["player_pos"] = player_pos
		GameState.coop_battle = data
		Blende.zu(COOP_BATTLE_SCENE, Blende.Art.KAMPF)
	else:
		_show_message(Loc.pick("%s kämpft auf einer anderen Ebene — du bist nicht dabei.",
			"%s is fighting on another floor — you are not part of it.") % host_name)


func _on_coop_battle_ended(data: Dictionary) -> void:
	if bool(data.get("victory", false)):
		_show_message(Loc.pick("Der Kampf ist gewonnen!", "The battle is won!"))
	elif bool(data.get("fled", false)):
		_show_message(Loc.pick("Die Party ist geflohen.", "The party fled."))
	else:
		_show_message(Loc.pick("Die Party wurde besiegt …", "The party was defeated …"))


# --- Dungeon-Events ---------------------------------------------------------------

## Event als verbraucht markieren (überlebt Kämpfe und Speichern/Laden).
func _consume_event(event: Dictionary) -> void:
	GameState.current_run["events_used"].append(_floor_id(event["id"]))
	_events.erase(event)
	_notify_coop_state()


func _use_shrine(event: Dictionary) -> void:
	_consume_event(event)
	match event["type"]:
		DungeonGenerator.EventType.SHRINE_HEAL:
			for member in GameState.party:
				if member.is_alive():
					member.heal(roundi(member.max_hp * DungeonGenerator.SCHREIN_HEIL_ANTEIL))
		DungeonGenerator.EventType.SHRINE_MANA:
			for member in GameState.party:
				if member.is_alive():
					member.mp = mini(member.max_mp, member.mp + roundi(member.max_mp * DungeonGenerator.SCHREIN_MANA_ANTEIL))
		DungeonGenerator.EventType.SHRINE_POWER:
			GameState.current_run["blessing"] = &"segen_kraft"
		DungeonGenerator.EventType.SHRINE_WARD:
			GameState.current_run["blessing"] = &"segen_schutz"
	_show_message(DungeonGenerator.schrein_ergebnis(event["type"]))
	if GameState.coop_guest_run:
		var arten := {DungeonGenerator.EventType.SHRINE_HEAL: "heilung",
			DungeonGenerator.EventType.SHRINE_MANA: "mana", DungeonGenerator.EventType.SHRINE_POWER: "kraft",
			DungeonGenerator.EventType.SHRINE_WARD: "schutz"}
		Net.send_to_host("guest_event", {"art": arten.get(event["type"], "")})
	Sfx.play(&"schrein")
	GameState.save_game()


## Risiko-Truhe: dicke Beute — oder ein Mimic schnappt zu (RISIKO_MIMIC). Per [E], auch
## im Koop: Jeder öffnet seine eigene; ein Mimic wird beim Host gekämpft.
func _open_risk_chest(event: Dictionary) -> void:
	_consume_event(event)
	_ereignis_nah = {}
	var rng := _ereignis_rng()
	if rng.randf() < DungeonGenerator.RISIKO_MIMIC:
		_start_mimic_battle(event)
		return
	var stufe := _stufe()
	var gold := _serien_gold(roundi((30 + stufe * 15 + rng.randi_range(0, 20)) * 2.0 * Scaling.factor(stufe)))
	GameState.gold += gold
	var item := LootGenerator.roll_item(stufe, rng)
	GameState.beute_aufnehmen(item)
	_beute_zeigen(event["pos"], item)
	var material := MaterialLibrary.roll(rng, stufe)
	GameState.add_material(material, 2)
	var icons: Array = [{"symbol": &"gold"}, {"base": item.base, "item": item}]
	if _medaille_moeglich():
		GameState.medaille()  # Risiko belohnt: garantierte Mini-Medaille
		icons.append({"symbol": &"medaille"})
	icons.append({"material": material})
	GameState.bilanz_add("gold", gold)
	GameState.bilanz_item(item.rarity)
	GameState.bilanz_add("materialien", 2)
	GameState.save_game()
	Sfx.play(&"seltener_fund" if item.rarity >= Enums.Rarity.EPIC else &"truhe")
	_show_message(DungeonGenerator.risiko_truhe_meldung(gold, item), icons)
	_taschen_pruefen()


func _start_mimic_battle(event: Dictionary) -> void:
	if _entering_battle:
		return
	if GameState.coop_guest_run:
		Sfx.play(&"mimic")
		_show_message(DungeonGenerator.mimic_meldung() + Loc.pick(" Der Host zieht euch hinein …",
			" The host pulls you in …"))
		Net.send_to_host("guest_mimic", {"id": event["id"], "floor": ort_id()})
		return
	_entering_battle = true
	FeldFenster.schliessen(_feld_fenster)  # Co-op: die Welt läuft weiter
	GameState.current_run["player_pos"] = player_pos
	Sfx.play(&"mimic")
	_show_message(DungeonGenerator.mimic_meldung())
	var rng := RandomNumberGenerator.new()
	rng.seed = card.seed + floor_index * 31337 + (event["id"] + 500) * 7919
	_abwesend_melden("kampf")
	var mimic := EnemyFactory.build(EnemyLibrary.get_archetype(&"mimic"), _stufe() + 1, rng)
	mimic.loot_mult = 2.5
	var foes: Array[Combatant] = [mimic]
	GameState.pending_battle = {
		# Junk-ID weit außerhalb der Gegner-IDs: der Sieg-Pfad hakt sie in
		# "defeated" ab, ohne je mit einem echten Gegner zu kollidieren.
		"enemy_id": 900000 + _floor_id(event["id"]),
		"is_boss": false, "enemies": foes,
		"ueberraschung": Battle.HINTERHALT,  # die Truhe schnappt zu
	}
	Blende.zu(BATTLE_SCENE, Blende.Art.KAMPF)


# --- Seltene Ereignisse: Händler und Gefangener (DungeonEreignisse) -----------------

func _haendler_schluessel(event: Dictionary) -> String:
	return str(_floor_id(event["id"]))


## Fahrender Händler: Fenster mit seinen Angeboten (je eines einmal) und seinen
## Waren gegen Gold (höchstens eine). Er zieht weiter, wenn nichts mehr zu holen ist.
func _haendler_oeffnen(event: Dictionary) -> void:
	if HaendlerFenster.ist_offen(_haendler_fenster):
		return
	if not GameState.current_run.has("haendler_genutzt"):
		GameState.current_run["haendler_genutzt"] = {}
	var alle: Dictionary = GameState.current_run["haendler_genutzt"]
	var schluessel := _haendler_schluessel(event)
	if not alle.has(schluessel):
		alle[schluessel] = []
	var genutzt: Array = alle[schluessel]
	var gekauft_vorher := DungeonEreignisse.gekauft(genutzt)
	var waren := DungeonEreignisse.waren(card, floor_index, int(event["id"]), int(GameState.current_run.get("run_seed", 0)))
	_haendler_fenster = HaendlerFenster.oeffnen(self, DungeonEreignisse.angebote(card, floor_index, int(event["id"])),
			waren, genutzt, func(ausverkauft: bool) -> void:
		_haendler_fenster = null
		if ausverkauft and event in _events:
			_consume_event(event)
			_ereignis_nah = {}
			_show_message(Loc.pick("Der Händler zieht weiter.", "The merchant moves on."))
		GameState.save_game()
		if DungeonEreignisse.gekauft(genutzt) != gekauft_vorher:
			_taschen_pruefen())  # passte das Teil nicht hinein, wartet es


## Raststätte: Fenster mit ihren Funktionen (Brauen, Umpacken). Sie bleibt
## stehen und ist beliebig oft benutzbar.
func _raststaette_oeffnen() -> void:
	if RaststaetteFenster.ist_offen(_raststaette_fenster):
		return
	_raststaette_fenster = RaststaetteFenster.oeffnen(self, func() -> void:
		_raststaette_fenster = null
		GameState.save_game())


## Tränke und Feldzauber über der Karte, ohne ins Inventar zu wechseln. Nicht
## für Co-op-Gäste: Was ihr Held außerhalb des Kampfs benutzt, kommt beim Host
## nicht an.
func _feld_oeffnen() -> void:
	if GameState.coop_guest_run or _entering_battle or GameState.eigene_helden().is_empty() \
			or is_instance_valid(_abschluss) or is_instance_valid(_taschen_fenster):
		return
	if _abstimmung_sperrt():
		return
	_feld_fenster = FeldFenster.oeffnen(self, func() -> void: _feld_fenster = null)


## Gefangener: Junk-ID seiner Wächter (in run["defeated"] nach dem Sieg).
func _waechter_id(event: Dictionary) -> int:
	return DungeonEreignisse.WAECHTER_ID + _floor_id(event["id"])


func _waechter_besiegt(event: Dictionary) -> bool:
	return _waechter_id(event) in GameState.current_run.get("defeated", [])


## Kampf gegen die Wächter (eine Gruppe dieser Ebene, fest je Karte).
func _waechter_kampf(event: Dictionary) -> void:
	if _entering_battle:
		return
	_entering_battle = true
	FeldFenster.schliessen(_feld_fenster)
	_ereignis_nah = {}
	GameState.current_run["player_pos"] = player_pos
	var rng := RandomNumberGenerator.new()
	rng.seed = EnemyFactory.encounter_seed(card, floor_index, 700 + int(event["id"]))
	var foes := EnemyFactory.make_encounter(card, rng, false, floor_index)
	_show_message(Loc.pick("Die Wächter greifen an!", "The guards attack!"))
	GameState.pending_battle = {
		"enemy_id": _waechter_id(event), "is_boss": false, "enemies": foes,
		"ueberraschung": Battle.KEINE_UEBERRASCHUNG,
	}
	Blende.zu(BATTLE_SCENE, Blende.Art.KAMPF)


## Nach dem Sieg über die Wächter (Rückkehr aus dem Kampf): befreien.
func _gefangene_pruefen() -> void:
	for event in _events.duplicate():
		if event["type"] == DungeonGenerator.EventType.GEFANGENER and _waechter_besiegt(event):
			_gefangenen_befreien(event)


## Nach dem Sieg über die Wächter einer bewachten Truhe: die Truhe öffnet sich.
func _bewachte_truhe_pruefen() -> void:
	for event in _events.duplicate():
		if event["type"] == DungeonGenerator.EventType.WAECHTER_TRUHE and _waechter_besiegt(event):
			_bewachte_truhe_oeffnen(event)


## Die bewachte Truhe öffnet sich sicher (kein Mimic): Gold, ein Gegenstand ab
## Selten, Materialien. Die Seltenheit steht in der Meldung.
func _bewachte_truhe_oeffnen(event: Dictionary) -> void:
	_consume_event(event)
	_ereignis_nah = {}
	var rng := _ereignis_rng()
	var stufe := _stufe()
	var gold := _serien_gold(DungeonEreignisse.truhe_gold(stufe, rng))
	GameState.gold += gold
	GameState.bilanz_add("gold", gold)
	var item := LootGenerator.roll_item_with_rarity(stufe, DungeonEreignisse.truhe_seltenheit(rng), rng)
	GameState.bilanz_item(item.rarity)
	var material := MaterialLibrary.roll(rng, stufe)
	GameState.add_material(material, DungeonEreignisse.TRUHE_MATERIAL)
	GameState.bilanz_add("materialien", DungeonEreignisse.TRUHE_MATERIAL)
	var message := Loc.pick("Bewachte Truhe: +%d Gold, %s (%s) und %d× %s!",
		"Guarded chest: +%d gold, %s (%s) and %d× %s!") % [gold, item.get_display_name(),
		LootGenerator.rarity_name(item.rarity), DungeonEreignisse.TRUHE_MATERIAL, MaterialLibrary.display_name(material)]
	var weg := GameState.beute_aufnehmen(item)
	if weg == GameState.BeuteWeg.VERKAUFT:
		message += Loc.pick("  (automatisch verkauft, +%d Gold)", "  (sold automatically, +%d gold)") \
			% LootGenerator.sell_price(item)
	elif weg == GameState.BeuteWeg.WARTET:
		message += Loc.pick("  (Taschen voll, wartet)", "  (bags full, waiting)")
	Sfx.play(&"seltener_fund" if item.rarity >= Enums.Rarity.EPIC else &"truhe")
	_beute_zeigen(event["pos"], item)
	_show_message(message, [{"symbol": &"gold"}, {"base": item.base, "item": item}, {"material": material}])
	GameState.save_game()
	_taschen_pruefen()


## Zufall für Risiko-Truhe, bewachte Truhe und Brunnen; mit gesetztem _zufall_seed (nur Tests) fest.
func _ereignis_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if _zufall_seed >= 0:
		rng.seed = _zufall_seed
	else:
		rng.randomize()
	return rng


# --- Wunschbrunnen -----------------------------------------------------------------

func brunnen_offen() -> bool:
	return is_instance_valid(_brunnen_fenster) and not _brunnen_fenster.is_queued_for_deletion()


## [E] am Brunnen: erst die Rückfrage mit Preis und möglichen Ergebnissen
## („Zurück“ hat den Vorfokus); solange sie offen ist, stehen Held und (allein) die Welt.
func _brunnen_fragen(event: Dictionary) -> void:
	if brunnen_offen():
		return
	var preis := DungeonEreignisse.brunnen_preis(_stufe())
	var zeilen: Array[String] = [
		Loc.pick("Eine Münze kostet %s Gold.", "A coin costs %s gold.") % Loc.ganzzahl(preis),
		Loc.pick("Mögliche Ergebnisse: Segen, Tränke, ein Gegenstand oder nichts.",
			"Possible results: blessing, potions, an item or nothing."),
		Loc.pick("Du hast %s Gold.", "You have %s gold.") % Loc.ganzzahl(GameState.gold)]
	_brunnen_event = event
	var frage := _rueckfrage_bauen(Loc.pick("Wunschbrunnen", "Wishing well"), zeilen,
		Loc.pick("Münze werfen (%s G)", "Throw a coin (%s G)") % Loc.ganzzahl(preis),
		_brunnen_bestaetigt, _brunnen_schliessen)
	_brunnen_fenster = frage[0]
	_brunnen_freigeben = frage[1]


func _brunnen_schliessen() -> void:
	if brunnen_offen():
		Bewegung.zu(_brunnen_fenster)
		if _brunnen_freigeben.is_valid():
			_brunnen_freigeben.call()
	_brunnen_fenster = null
	_brunnen_freigeben = Callable()


func _brunnen_bestaetigt() -> void:
	var event := _brunnen_event
	_brunnen_event = {}
	_brunnen_schliessen()
	if event.is_empty() or not _events.has(event):
		return
	var stufe := _stufe()
	var preis := DungeonEreignisse.brunnen_preis(stufe)
	if GameState.gold < preis:
		Sfx.play(&"fehler")
		_show_message(Loc.pick("Nicht genug Gold: eine Münze kostet %s.", "Not enough gold: a coin costs %s.")
			% Loc.ganzzahl(preis))
		return
	GameState.gold -= preis
	_consume_event(event)
	_ereignis_nah = {}
	var rng := _ereignis_rng()
	var ausgang := DungeonEreignisse.brunnen_wurf(rng)
	match ausgang:
		DungeonEreignisse.BRUNNEN_SEGEN:
			var segen: StringName = [&"segen_kraft", &"segen_schutz"][rng.randi_range(0, 1)]
			GameState.current_run["blessing"] = segen
			Sfx.play(&"schrein")
			_show_message(Loc.pick("Der Brunnen leuchtet: Der nächste Kampf beginnt mit %s (%s)!",
				"The well glows: the next battle starts with %s (%s)!")
				% [DungeonGenerator.segen_wirkung(segen), DungeonGenerator.segen_runden_text()])
		DungeonEreignisse.BRUNNEN_TRAENKE_WURF:
			var sorten := ConsumableLibrary.buyable_defs()
			var def: ConsumableDef = sorten[rng.randi_range(0, sorten.size() - 1)]
			GameState.add_consumable(def.id, DungeonEreignisse.BRUNNEN_TRAENKE)
			Sfx.play(&"trank")
			_show_message(Loc.pick("Aus dem Wasser steigen %d× %s.", "%d× %s rise from the water.")
				% [DungeonEreignisse.BRUNNEN_TRAENKE, def.display_name])
		DungeonEreignisse.BRUNNEN_FUND:
			var item := LootGenerator.roll_item_with_rarity(stufe, DungeonEreignisse.brunnen_seltenheit(rng), rng)
			GameState.bilanz_item(item.rarity)
			var message := Loc.pick("Auf dem Grund liegt %s (%s)!", "At the bottom lies %s (%s)!") \
				% [item.get_display_name(), LootGenerator.rarity_name(item.rarity)]
			var weg := GameState.beute_aufnehmen(item)
			if weg == GameState.BeuteWeg.VERKAUFT:
				message += Loc.pick("  (automatisch verkauft, +%d Gold)", "  (sold automatically, +%d gold)") \
					% LootGenerator.sell_price(item)
			elif weg == GameState.BeuteWeg.WARTET:
				message += Loc.pick("  (Taschen voll, wartet)", "  (bags full, waiting)")
			Sfx.play(&"truhe")
			var pos: Vector2 = event["pos"]
			_beute_zeigen(pos, item)
			_show_message(message, [{"base": item.base, "item": item}])
			_taschen_pruefen()
		_:
			Sfx.play(&"menue")
			_show_message(Loc.pick("Die Münze versinkt. Der Brunnen bleibt still.",
				"The coin sinks. The well stays silent."))
	GameState.save_game()


## Befreit den Gefangenen: er wartet auf der Taverne-Bank. Bei vollem
## Heldenbestand bleibt er hier, bis ein Platz frei ist.
func _gefangenen_befreien(event: Dictionary) -> void:
	if GameState.hero_count() >= HeroLibrary.MAX_HEROES:
		Sfx.play(&"fehler")
		_show_message(Loc.pick("Die Taverne ist voll (%d Helden). Der Gefangene wartet hier, bis ein Platz frei ist.",
			"The tavern is full (%d heroes). The captive waits here until there is room.") % HeroLibrary.MAX_HEROES)
		return
	var vergeben: Array = []
	for held in GameState.party + GameState.reserve:
		vergeben.append(held.display_name)
	# Level = Gegnerstufe der Ebene, höchstens das höchste Party-Level.
	var ziel := clampi(_stufe(), 1, GameState.highest_party_level())
	var neu := DungeonEreignisse.held_erzeugen(card, floor_index, int(event["id"]), ziel, vergeben)
	GameState.reserve.append(neu)
	_consume_event(event)
	_ereignis_nah = {}
	Sfx.play(&"seltener_fund")
	_show_message(Loc.pick("Befreit: %s (Lv %d, %s) wartet in der Taverne auf der Bank.",
		"Freed: %s (Lv %d, %s) waits on the tavern bench.")
		% [neu.display_name, neu.level, HeroLibrary.loadout_label(DungeonEreignisse.loadout_von(neu))])
	GameState.save_game()


## Opferstein: jeder lebende Held zahlt 15% Max-HP (OPFER_ANTEIL, überlebt garantiert),
## dafür gibt es Gold und Materialien — Risiko gegen Belohnung, keine Falle.
func _do_sacrifice(event: Dictionary) -> void:
	_consume_event(event)
	_ereignis_nah = {}
	for member in GameState.party:
		if member.is_alive():
			member.hp = maxi(1, member.hp - roundi(member.max_hp * DungeonGenerator.OPFER_ANTEIL))
	if GameState.coop_guest_run:
		Net.send_to_host("guest_event", {"art": "opfer"})
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# Gold und Materialien folgen der Gegnerstufe der Ebene.
	var stufe := _stufe()
	var gold := _serien_gold(roundi((40 + stufe * 12 + rng.randi_range(0, 25)) * Scaling.factor(stufe)))
	GameState.gold += gold
	GameState.add_material(MaterialLibrary.roll(rng, stufe), 2)
	GameState.add_material(MaterialLibrary.roll(rng, stufe), 1)
	GameState.bilanz_add("gold", gold)
	GameState.bilanz_add("materialien", 3)
	GameState.save_game()
	Sfx.play(&"opferstein")
	_show_message(DungeonGenerator.opfer_meldung(gold))


func _start_battle(enemy_id: int, is_boss: bool,
		ueberraschung := Battle.KEINE_UEBERRASCHUNG) -> void:
	if _entering_battle:
		return
	_entering_battle = true
	FeldFenster.schliessen(_feld_fenster)  # Co-op: die Welt läuft weiter
	GameState.current_run["player_pos"] = player_pos
	# Encounter deterministisch aus Karten-Seed + Ebene + Gegner-ID: dieselbe
	# Karte liefert beim Farmen immer dieselben Gruppen. Tiefere Ebenen
	# sind stärker (+1 Stufe pro Ebene — DQ9-Prinzip).
	var rng := RandomNumberGenerator.new()
	rng.seed = EnemyFactory.encounter_seed(card, floor_index, enemy_id)
	var foes := EnemyFactory.make_encounter(card, rng, is_boss, floor_index)
	GameState.pending_battle = {
		"enemy_id": _floor_id(enemy_id) if enemy_id >= 0 else -1,
		"is_boss": is_boss, "enemies": foes, "ueberraschung": ueberraschung,
	}
	_abwesend_melden("kampf")
	Blende.zu(BATTLE_SCENE, Blende.Art.KAMPF)


## Sichtfeld/Rücken-Geometrie: siehe Anschleichen (headless getestet).
func _bemerkt(enemy: Dictionary, enemy_pos: Vector2, distance: float) -> bool:
	# Sonderregel Wachsamkeit: Gegner sehen rundum.
	return Sonderregeln.rundumsicht(card) or Anschleichen.bemerkt(player_pos, enemy, enemy_pos, distance)


func _ueberraschung_fuer(enemy: Dictionary) -> int:
	# Sonderregel Wachsamkeit: kein Erstschlag.
	return Sonderregeln.ueberraschung_anpassen(card, Anschleichen.ueberraschung(player_pos, _blick, enemy))


## Ist die Party den Gegnern dieser Ebene weit überlegen (DQ: schwache
## Monster fliehen)? Gegnerstufe = DungeonGenerator.gegner_stufe.
func _ueberlegen() -> bool:
	return _average_party_level() - _stufe() >= DungeonGenerator.UEBERLEGEN_AB


## Sofortsieg über eine weit unterlegene Gruppe: kein Kampf, halbe XP und
## halbes Gold, keine Items — spart beim Farmen Zeit, lohnt aber nicht mehr.
func _sofortsieg(enemy: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = EnemyFactory.encounter_seed(card, floor_index, int(enemy["id"]))
	var foes := EnemyFactory.make_encounter(card, rng, false, floor_index)
	var serie := DungeonGenerator.serien_faktor(GameState.serie())
	var xp_basis := LootGenerator.xp_fuer(foes, false, card.card_affix_ids, -1, serie)
	var loot_rng := RandomNumberGenerator.new()
	loot_rng.randomize()
	var gold := roundi(LootGenerator.roll_battle_loot(foes, _stufe(), false, loot_rng, 0, false, serie)["gold"]
		* SOFORTSIEG_ANTEIL * (1.6 if &"reich" in card.card_affix_ids else 1.0))
	GameState.gold += gold
	GameState.bilanz_add("gold", gold)
	GameState.note_kills(foes.size())
	for foe in foes:
		GameState.record_kill(foe.archetype_id)
	# XP wie nach einem Kampf: eigene Helden + Gäste auf dieser Ebene.
	var gaeste: Array = Net.guests_on_floor(ort_id()) if Net.role == Net.Role.HOST else []
	var aufstiege: Array[String] = []
	# Geteilt wie nach einem Kampf: auf alle Helden dieser Ebene.
	var dabei: Array[Combatant] = []
	for member in GameState.party:
		if member.has_meta(&"guest_peer") and int(member.get_meta(&"guest_peer")) not in gaeste:
			continue
		dabei.append(member)
	# Nachzügler-Bonus wie nach einem Kampf (vor allen Level-Ups berechnet).
	var xp_je_held := LootGenerator.xp_fuer_helden(foes, false, card.card_affix_ids, dabei, serie)
	var gast_xp := {}
	for member in dabei:
		if member.has_meta(&"guest_peer"):
			gast_xp[int(member.get_meta(&"guest_peer"))] = roundi(xp_je_held[member] * SOFORTSIEG_ANTEIL)
	var xp_gesamt := 0
	for member in dabei:
		var vorher := member.level
		var peak_vorher := member.peak_level
		var xp := roundi(int(xp_je_held[member]) * SOFORTSIEG_ANTEIL)
		if not member.has_meta(&"guest_peer"):
			xp_gesamt += xp
		var gained := member.gain_xp(xp)
		if not member.has_meta(&"guest_peer"):
			GameState.bilanz_add("level_auf", gained)
		if gained > 0:
			aufstiege.append("%s Lv %d" % [member.display_name, member.level])
			var neu := BlockLibrary.aufstieg_text(vorher, member.level, member.rebirths, peak_vorher)
			if not neu.is_empty():
				aufstiege[-1] += " (%s)" % neu
	aufstiege.append_array(GameState.bank_mittraining(roundi(xp_basis * SOFORTSIEG_ANTEIL)))
	GameState.bilanz_add("xp", xp_gesamt)
	for peer_id in gaeste:
		Net.award_guest(peer_id, {"xp": int(gast_xp.get(peer_id, 1)), "gold": gold,
			"materials": {}, "items": []})
	GameState.current_run["defeated"].append(_floor_id(enemy["id"]))
	_enemies.erase(enemy)
	# Ohne Kampf lädt die Szene nicht neu: Die nächste Welle der Arena kommt hier dazu.
	var bestand := _gegner_bestand()
	var standen := bestand.size()
	if _welle_nachruecken(bestand):
		for eintrag: Array in bestand.slice(standen):
			_gegner_hinzufuegen(int(eintrag[0]), Vector2i(int(eintrag[1]), int(eintrag[2])))
	_notify_coop_state()
	var schluessel := _schluessel_text()
	GameState.save_game()
	Sfx.play(&"level_up" if not aufstiege.is_empty() else &"bestaetigen")
	var text := Loc.pick("Die Gegner geben auf: +%d XP, +%d Gold.", "The enemies give up: +%d XP, +%d gold.") \
		% [xp_gesamt, gold]
	if not schluessel.is_empty():
		text += "  " + schluessel
	if not aufstiege.is_empty():
		text += Loc.pick("  Aufstieg: %s — Punkte im Inventar (%s), Klötze in der Werkstatt (%s)",
			"  Level up: %s — points in the inventory (%s), blocks in the workshop (%s)") \
			% [", ".join(aufstiege), Settings.key_name(&"open_inventory"), Settings.key_name(&"open_workshop")]
	var welle_text := _arena_meldung()
	if not welle_text.is_empty():
		text += "\n" + welle_text
	if _arena_ausgang_laden():
		GameState.current_run["meldung_nach_laden"] = text
		return
	_show_message(text)


# --- Dynamische Gegner -----------------------------------------------------------

func _gegner_hinzufuegen(id: int, cell: Vector2i) -> void:
	var start_pos := DungeonMap.cell_center_px(cell)
	_enemies.append({
		"id": id,
		"pos": start_pos,
		"home": start_pos,
		"wander_target": start_pos,
		"wander_timer": randf_range(WANDER_INTERVAL_MIN, WANDER_INTERVAL_MAX),
		"archetype": _archetype_for_enemy(id),
		"leben": GegnerNachschub.lebenszeit(_nachschub_rng),
		"schluessel": id == map.schluessel_id and not _tresor.is_empty() and not hat_schluessel(),
	})


func _gegner_bestand() -> Array:
	return GegnerNachschub.bestand(GameState.current_run, map, floor_index, FLOOR_ID_OFFSET)


## Gegner gehen nach ihrer Lebenszeit (nie, solange sie jagen oder man sie
## sieht); freie Plätze füllt nach kurzer Zeit ein Neuer, weit weg vom Helden.
func _gegner_nachschub(delta: float) -> void:
	if _entering_battle or map.has_boss or map.ebenen_art == DungeonGenerator.EbenenArt.ARENA:
		return  # Boss-Ebene: kein Nachschub, der Boss wartet allein; Arena: nur die Wellen
	var geaendert := false
	var bereich := _visible_cell_range()
	for enemy in _enemies.duplicate():
		if enemy.get("jagd", false) or enemy.get("schluessel", false):
			continue
		enemy["leben"] = enemy.get("leben", GegnerNachschub.LEBENSZEIT_MAX) - delta
		var zelle := _pos_to_cell(enemy["pos"])
		var sichtbar := zelle.x >= bereich[0] and zelle.x < bereich[2] \
			and zelle.y >= bereich[1] and zelle.y < bereich[3]
		if enemy["leben"] <= 0.0 and not sichtbar:
			_enemies.erase(enemy)
			_aus_bestand(int(enemy["id"]))
			geaendert = true
	if _enemies.size() >= _gegner_max:
		_nachschub_timer = GegnerNachschub.nachschub_zeit(_nachschub_rng)
	else:
		_nachschub_timer -= delta
		if _nachschub_timer <= 0.0:
			_nachschub_timer = GegnerNachschub.nachschub_zeit(_nachschub_rng)
			var bestand := _gegner_bestand()
			var belegt: Array = []
			for eintrag in bestand:
				belegt.append(Vector2i(int(eintrag[1]), int(eintrag[2])))
			var cell := GegnerNachschub.spawn_zelle(map, _nachschub_rng, _pos_to_cell(player_pos), belegt,
				_visible_cell_range())
			var id := GegnerNachschub.neue_id(bestand, GameState.current_run["defeated"], floor_index,
				map.enemies.size(), FLOOR_ID_OFFSET)
			if cell.x >= 0 and id >= 0:
				bestand.append([id, cell.x, cell.y])
				_gegner_hinzufuegen(id, cell)
				geaendert = true
	if geaendert:
		_notify_coop_state()


func _aus_bestand(id: int) -> void:
	var bestand := _gegner_bestand()
	for eintrag in bestand.duplicate():
		if int(eintrag[0]) == id:
			bestand.erase(eintrag)


## Ebenen-eindeutige ID für die Fortschrittslisten im GameState.
func _floor_id(local_id: int) -> int:
	return floor_index * FLOOR_ID_OFFSET + local_id


## Deterministisch aus derselben Seed-Formel wie _start_battle() — welcher
## Archetyp für diesen Gegner-Marker steht, fürs Sprite und Temperament.
func _archetype_for_enemy(local_id: int) -> EnemyArchetype:
	var rng := RandomNumberGenerator.new()
	rng.seed = EnemyFactory.encounter_seed(card, floor_index, local_id)
	var pool := _gegner_pool()
	if pool.is_empty():
		return null
	return pool[rng.randi_range(0, pool.size() - 1)]


## Gegnerarten dieser Ebene. Pool-Stufe MUSS make_encounter entsprechen (inkl.
## Raritäts-Bonus), sonst zeigen Marker und Kampf verschiedene Monster.
func _gegner_pool() -> Array[EnemyArchetype]:
	return EnemyLibrary.archetypes_for_biome(card.biome, false, _stufe())


## KEIN Fog of War (Lutz' Designentscheidung): alles, was auf dem Bildschirm
## ist, ist sichtbar — keine Überraschungen. "Erkundet" heißt nur noch
## "war schon mal auf dem Bildschirm" und füttert die Minimap.
## (Die Sichtlinie gilt weiter — aber nur für GEGNER, siehe _move_enemies.)
func _update_visibility() -> void:
	var view := _visible_cell_range()
	if view == _sicht_bereich:
		return  # gleicher Zellbereich » gleiche Zellen, nichts neu schreiben
	_sicht_bereich = view
	_visible_cells.clear()
	# Labyrinth: nur die Umgebung des Helden zählt als gesehen, sonst zeigte die
	# Minimap kleiner Karten das ganze Labyrinth schon beim Start.
	var nah := map.ebenen_art == DungeonGenerator.EbenenArt.LABYRINTH
	var held_zelle := _pos_to_cell(player_pos)
	for y in range(view[1], view[3]):
		for x in range(view[0], view[2]):
			var cell := Vector2i(x, y)
			if nah and maxi(absi(x - held_zelle.x), absi(y - held_zelle.y)) > DungeonGenerator.LABYRINTH_SICHT:
				continue
			_visible_cells[cell] = true
			_explored_cells[cell] = true


## Verstreut Dekorations-Tiles auf freien Bodenzellen — deterministisch aus
## dem Karten-Seed, rein visuell (keine Kollision, kein Gameplay).
func _generate_decorations(deco_tiles: Array) -> void:
	_decorations.clear()
	if map.has_boss:
		return  # Boss-Ebene: nur Gang, Raum und Boss
	var rng := RandomNumberGenerator.new()
	rng.seed = card.seed + floor_index * 4271
	var blocked := {}
	blocked[map.spawn] = true
	blocked[map.boss_cell] = true
	blocked[map.stairs_cell] = true
	if map.tresor_cell.x >= 0:
		blocked[map.tresor_cell] = true  # die Tresor-Figur steht in der Zellmitte
	for enemy in map.enemies:
		blocked[enemy["cell"]] = true
	for chest in map.chests:
		blocked[chest["cell"]] = true
	for event in map.events:
		blocked[event["cell"]] = true
	for cell in map.floor_cells():
		if blocked.has(cell) or rng.randf() > DECO_DENSITY:
			continue
		_decorations.append({"cell": cell,
			"art": String(deco_tiles[rng.randi_range(0, deco_tiles.size() - 1)])})


## Der eigene Held (Farbwahl + Ausrüstung bestimmen seine 3D-Figur).
func held_kaempfer() -> Combatant:
	if GameState.coop_guest_run:
		return Net.my_local_hero()
	return GameState.party[0] if not GameState.party.is_empty() else null


## Welcher Boss unten wartet — für die Figur. Dieselbe Funktion und Seed-
## Formel wie der Kampf (_start_battle mit enemy_id -1), inkl. Raritäts-,
## Legacy-Bonus und Fallback.
func _boss_archetyp_id() -> StringName:
	# Fest pro Karte und Ebene — einmal würfeln statt in jedem Bild.
	if _boss_id_cache == null:
		_boss_id_cache = EnemyFactory.boss_figur_id(card, floor_index)
	return _boss_id_cache


# --- Endlose Ebenen: Stufe, Anzeige, Tiefe ----------------------------------------

## Gegnerstufe dieser Ebene (auch für Truhen, Tresor und Mimics).
func _stufe() -> int:
	return DungeonGenerator.gegner_stufe(card, floor_index)


## Mini-Medaillen aus Truhen und Tresor nur auf Ebenen, denen die Party nicht
## weit überlegen ist (dieselbe Grenze wie Sofortsieg und Serie).
func _medaille_moeglich() -> bool:
	return not GameState.partei_ueberlegen(_stufe())


## Gold aus Truhen, Tresor, Risiko-Truhe und Opferstein mit dem Bonus der
## Serie (im Co-op ruht sie: Gäste bekommen dort ihr eigenes Gold ohne Bonus).
func _serien_gold(gold: int) -> int:
	var serie := GameState.serie()
	return gold if serie <= 0 else roundi(gold * DungeonGenerator.serien_faktor(serie))


# --- Nach dem Boss: Rastlager bzw. Ende der Portal-Karte ------------------------------

## Fenster nach dem Boss. Im Haupt-Dungeon das Rastlager (Bilanz, Zustand der
## Party und die Wahl „Weiter hinab“ ohne Heilung oder „Zurück in die Stadt“),
## in einer Portal-Karte ihr Ergebnis mit dem Rückweg auf die Haupt-Ebene.
## Gebucht wird hier nichts: Der Bosssieg steht schon im Lauf
## (GameState.boss_besiegt), die Prämie des Portals bucht erst die Rückkehr
## (portal_verlassen). Nach einem Neustart erscheint das Fenster darum
## unverändert wieder.
func _show_completion() -> void:
	_entering_battle = true  # Steuerung einfrieren
	_hud_aktualisieren()
	Sfx.play(&"rastlager")
	# Fenster der Bildschirm-Vorlage (wie die Kampf-Ergebnisse).
	var fenster := Bildschirm.fenster(_hud_layer)
	var center: CenterContainer = fenster["mitte"]
	_abschluss = center
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	fenster["tafel"].add_child(box)
	if ist_portal_karte():
		_portal_ergebnis(center, box)
		return

	box.add_child(Bildschirm.fenster_titel(Loc.pick("Rastlager", "Rest camp")))
	# Was zusammengehört, steht enger: So passt das Fenster auch bei 130 % ins Bild.
	var kopf := _fenster_gruppe(box, 4)
	_fenster_zeile(kopf, DungeonGenerator.boss_besiegt_text(floor_index,
		GameState.coop_guest_run or GameState.grosse_bosse.has(GrosseBosse.auf_ebene(floor_index))))
	if GameState.current_run.get("neuer_rekord", false):
		_fenster_zeile(kopf, Loc.pick("Neuer tiefster Boss.", "New deepest boss.")) \
			.add_theme_color_override("font_color", UiTheme.GUT)
	# Der Fortschritt eines Co-op-Gasts steht in seiner eigenen Welt.
	if GameState.tiefste_ebene > 0 and not GameState.coop_guest_run:
		_fenster_zeile(kopf, Loc.pick("Einstieg bis Ebene %d möglich.", "Entry up to floor %d available.")
			% (GameState.tiefste_ebene + 1))
	_bilanz_und_party(box, GameState.current_run.get("bilanz", {}))

	# Koop bleibt außen vor (eigene Abstimmung fehlt): dort nur zurück, und
	# die Serie ruht.
	var mit_abstieg := not Net.is_online() and not GameState.coop_guest_run
	if mit_abstieg:
		var serie := _fenster_gruppe(box, 4)
		for zeile in rastlager_serie_zeilen():
			var serie_label := Label.new()
			serie_label.text = zeile
			serie_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			serie_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			serie_label.add_theme_color_override("font_color", UiTheme.INFO)
			serie.add_child(serie_label)

	var wahl := _fenster_gruppe(box, 8)
	wahl.add_child(_rastlager_menues())
	var knoepfe := HBoxContainer.new()
	knoepfe.alignment = BoxContainer.ALIGNMENT_CENTER
	knoepfe.add_theme_constant_override("separation", 12)
	wahl.add_child(knoepfe)
	var weiter: Button = null
	if mit_abstieg:
		weiter = Button.new()
		weiter.text = Loc.pick("Weiter hinab (Ebene %d) — ohne Heilung",
			"Descend further (floor %d) — no healing") % (floor_index + 2)
		weiter.pressed.connect(_weiter_hinab)
		knoepfe.add_child(weiter)
	var back := Button.new()
	back.text = Loc.pick("Zurück in die Stadt — Party wird geheilt", "Back to town — party is healed")
	back.pressed.connect(func() -> void:
		GameState.clear_run()
		Blende.zu(MAIN_SCENE, Blende.Art.ORT))
	knoepfe.add_child(back)
	_reihe_verbinden(knoepfe)
	UiTheme.fokus_einsperren(center)
	# Tastatur: sofort bestätigbar. Liegt ein Held am Boden, steht der Vorfokus
	# auf dem Weg in die Stadt.
	var gefallen := GameState.party.any(func(held: Combatant) -> bool: return not held.is_alive())
	(back if weiter == null or gefallen else weiter).grab_focus.call_deferred()


## Knöpfe „[I] Inventar“ und „[K] Werkstatt“ mit den freien Punkten: die Tasten
## gelten auch im Rastlager. Danach steht das Fenster wieder da. Ein Co-op-Gast
## hat im Dungeon keine Werkstatt.
func _rastlager_menues() -> Control:
	var reihe := HBoxContainer.new()
	reihe.alignment = BoxContainer.ALIGNMENT_CENTER
	reihe.add_theme_constant_override("separation", 12)
	var helden := GameState.eigene_helden()
	var inventar := Button.new()
	inventar.text = "[%s] %s" % [Settings.key_name(&"open_inventory"), DungeonHud.inventar_text(helden)]
	inventar.pressed.connect(_menue_oeffnen.bind(INVENTORY_SCENE))
	reihe.add_child(inventar)
	if not GameState.coop_guest_run:
		var werkstatt := Button.new()
		werkstatt.text = "[%s] %s" % [Settings.key_name(&"open_workshop"), DungeonHud.werkstatt_text(helden)]
		werkstatt.pressed.connect(_menue_oeffnen.bind(WORKSHOP_SCENE))
		reihe.add_child(werkstatt)
	_reihe_verbinden(reihe)
	return reihe


## A und D bleiben in der Knopfreihe: Sonst springt der Fokus in die Reihe
## darunter oder darüber, wenn sie näher liegt als der Knopf nebenan.
func _reihe_verbinden(reihe: Control) -> void:
	var knoepfe := reihe.get_children()
	for i in knoepfe.size():
		var knopf := knoepfe[i] as Button
		knopf.focus_neighbor_left = knopf.get_path_to(knoepfe[maxi(i - 1, 0)])
		knopf.focus_neighbor_right = knopf.get_path_to(knoepfe[mini(i + 1, knoepfe.size() - 1)])


## Mittige Textzeile in einem Fenster.
func _fenster_zeile(box: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return label


## Gruppe von Zeilen in einem Fenster, enger als dessen Abschnitte.
func _fenster_gruppe(box: Control, abstand: int) -> VBoxContainer:
	var gruppe := VBoxContainer.new()
	gruppe.add_theme_constant_override("separation", abstand)
	box.add_child(gruppe)
	return gruppe


## Bilanz (alte Stände ohne Bilanz: Teil-Bilanz bzw. nichts) und Zustand der
## Party, direkt über den Knöpfen: Weder „Weiter hinab“ noch der Rückweg aus
## einem Portal heilt, die Party geht so weiter, wie sie hier steht.
func _bilanz_und_party(box: Control, bilanz: Dictionary) -> void:
	for zeile in GameState.bilanz_zeilen(bilanz, GameState.spielzeit_s):
		_fenster_zeile(box, zeile).modulate = UiTheme.HALB
	var zustand := _fenster_gruppe(box, 4)
	for zeile in PartyZustand.zeilen(GameState.party):
		_fenster_zeile(zustand, zeile)


## Zeilen des Rastlagers zur Serie, über den Knöpfen: was „Weiter hinab“
## bringt und — mit laufender Serie — was die Rückkehr in die Stadt kostet.
func rastlager_serie_zeilen() -> Array[String]:
	var zeilen: Array[String] = []
	var jetzt := GameState.serie_gespeichert()
	var danach := GameState.serie_nach_abstieg()
	if danach > jetzt:
		zeilen.append(Loc.pick("Weiter hinab: Serie %d  ·  +%d %% XP und Beute",
			"Descend further: streak %d  ·  +%d%% XP and loot")
			% [danach, DungeonGenerator.serien_prozent(danach)])
	else:
		zeilen.append(Loc.pick("Weiter hinab: Serie bleibt %d. Dieser Boss zählt nicht (Party %d oder mehr Level über den Gegnern).",
			"Descend further: streak stays %d. This boss does not count (party %d or more levels above the enemies).")
			% [jetzt, DungeonGenerator.UEBERLEGEN_AB])
	if jetzt > 0:
		zeilen.append(Loc.pick("Zurück in die Stadt: Serie %d endet.", "Back to town: streak %d ends.") % jetzt)
	return zeilen


## Rastlager » nächste Ebene: Daten der Boss-Ebene fallen weg. Keine Heilung
## (Lutz 2026-11-09) — die Party geht mit ihren Wunden weiter.
func _weiter_hinab() -> void:
	Sfx.play(&"treppe")
	GameState.ebene_wechseln(floor_index + 1)
	GameState.save_game()
	Blende.neu_laden(Blende.Art.ORT)


# --- Portale --------------------------------------------------------------------------

## Das Portal dieser Ebene, wenn der Held es schon gesehen und noch nicht
## benutzt hat, sonst leer.
func _bekanntes_portal() -> Dictionary:
	for event in _events:
		if event["type"] == DungeonGenerator.EventType.PORTAL and _explored_cells.has(_pos_to_cell(event["pos"])):
			return event
	return {}


## HUD-Chip: auf der Haupt-Ebene ein gesehenes, unbenutztes Portal, in der
## Portal-Karte die Ebene, auf die sie zurückführt.
func _portal_chip() -> String:
	if GameState.im_portal():
		return Loc.pick("Portal-Karte · zurück zu Ebene %d", "Portal map · back to floor %d") \
			% (GameState.haupt_ebene() + 1)
	if ist_portal_karte():
		return Loc.pick("Portal-Karte", "Portal map")
	return "" if _bekanntes_portal().is_empty() else Loc.pick("Portal entdeckt", "Portal discovered")


## Kommt das Portal zum ersten Mal ins Bild: beim allerersten Portal ein
## Hinweis, danach eine Meldung. Sie wartet, bis die Meldungszeile frei ist.
## Der stehende Hinweis eines Ereignisses hält die Erklärung zum ersten Portal
## nicht auf; steht der Held schon am Portal, entfällt die Meldung.
## Gemerkt je Ebene in "hinweise" (−1 − Ebene, neben den Ebenen selbst).
func _portal_melden() -> void:
	if _portal_gemeldet or ist_portal_karte() or _bekanntes_portal().is_empty() or _fenster_vor_der_welt():
		return
	var erstes := not GameState.coop_guest_run and "portal" not in GameState.hints_seen
	var am_portal: bool = _hinweis_steht() \
		and _ereignis_nah.get("type", -1) == DungeonGenerator.EventType.PORTAL
	if _hud.meldung() != "" and not am_portal and not (erstes and _hinweis_steht()):
		return
	_portal_gemeldet = true
	if not GameState.current_run.has("hinweise"):
		GameState.current_run["hinweise"] = []
	var marke := -1 - floor_index
	if marke in GameState.current_run["hinweise"]:
		return
	GameState.current_run["hinweise"].append(marke)
	if am_portal and not erstes:
		return
	Sfx.play(&"seltener_fund")
	if erstes:
		GameState.first_time("portal")
		UiTheme.show_hint(self, "Portal",
			Loc.pick("Ein Portal führt in eine eigene Portal-Karte mit eigenen Gegnern und eigener Beute. Nach dem Abschluss steht die Party wieder auf der Ebene, auf der das Portal liegt. Eine Niederlage beendet den ganzen Lauf.",
			"A portal leads to a portal map of its own with its own enemies and loot. After completion the party stands on the floor where the portal lies. A defeat ends the whole run."))
	else:
		_show_message(Loc.pick("Portal entdeckt.", "Portal discovered."))


func portal_offen() -> bool:
	return is_instance_valid(_portal_fenster) and not _portal_fenster.is_queued_for_deletion()


## Die Karte hinter dem Portal dieser Ebene (Vorschau und Betreten: dieselbe).
func _portal_ziel() -> DungeonCard:
	return PortalKarte.fuer_portal(int(GameState.current_run.get("run_seed", 0)), GameState.haupt_ebene())


## [E] am Portal: Rückfrage mit den Daten der Portal-Karte. „Zurück“ hat den
## Vorfokus; solange sie offen ist, stehen Held und (allein) die Welt.
func _portal_fragen(event: Dictionary) -> void:
	if portal_offen() or ist_portal_karte():
		return
	if _abstimmung_sperrt():
		return
	var ziel := _portal_ziel()
	var zeilen: Array[String] = [CardFactory.karten_kopf(ziel),
		Loc.pick("Gegnerstufe %d  ·  %s  ·  %d Ebenen", "Enemy tier %d  ·  %s  ·  %d floors") % [
			DungeonGenerator.gegner_stufe(ziel, ziel.portal_ebenen), CardFactory.biome_name(ziel.biome),
			PortalKarte.ebenen_gesamt(ziel)]]
	var affixe := CardFactory.affix_texte(ziel)
	if not affixe.is_empty():
		zeilen.append("  ·  ".join(affixe))
	var regeln := Sonderregeln.zeile(ziel)
	if not regeln.is_empty():
		zeilen.append(regeln)
	zeilen.append(Loc.pick("Die Party wird nicht geheilt.", "The party is not healed."))
	zeilen.append(Loc.pick("Rückkehr zu Ebene %d. Eine Niederlage beendet den ganzen Lauf.",
		"Return to floor %d. A defeat ends the whole run.") % (GameState.haupt_ebene() + 1))
	var frage := _rueckfrage_bauen(Loc.pick("Portal betreten?", "Enter the portal?"), zeilen,
		Loc.pick("Portal betreten", "Enter the portal"), _portal_bestaetigt, _portal_schliessen)
	_portal_event = event
	_portal_fenster = frage[0]
	_portal_freigeben = frage[1]


func _portal_schliessen() -> void:
	if portal_offen():
		Bewegung.zu(_portal_fenster)
		if _portal_freigeben.is_valid():
			_portal_freigeben.call()
	_portal_fenster = null
	_portal_freigeben = Callable()
	_portal_event = {}


## Bestätigt: Mit Mitspielern am Ort stimmen erst alle ab (dann führt Net alle
## zusammen hinein), sonst betritt die Party das Portal sofort.
func _portal_bestaetigt() -> void:
	var event := _portal_event
	_portal_schliessen()
	if _entering_battle or event.is_empty() or event not in _events:
		return
	if Net.is_online():
		var antwort: int = Net.portal_anfragen(ort_id(), _floor_id(event["id"]))
		if antwort == Net.PORTAL_ABSTIMMUNG:
			_show_message(Loc.pick("Abstimmung: Portal betreten …", "Vote: enter the portal …"))
			return
		if antwort == Net.PORTAL_HOST_FEHLT:
			Sfx.play(&"fehler")
			_show_message(Loc.pick("Der Host ist nicht auf dieser Ebene.", "The host is not on this floor."))
			return
	_portal_betreten(event)


## Die Stelle am Portal kommt vor dem Wechsel in den Haupt-Lauf: Dort steht
## der Held nach der Rückkehr. Je Haupt-Ebene gibt es höchstens ein Portal,
## ihr Index dient als seine Nummer.
func _portal_betreten(event: Dictionary) -> void:
	GameState.current_run["player_pos"] = player_pos
	if not GameState.portal_betreten(_portal_ziel(), _floor_id(event["id"]), GameState.haupt_ebene()):
		return
	_entering_battle = true
	Sfx.play(&"schatzkarte")
	GameState.save_game()
	Blende.neu_laden(Blende.Art.ORT)


## Co-op nach der Abstimmung: Net hat den Lauf ins Portal gewechselt (Host und
## Gäste), die Szene zeigt noch die Haupt-Ebene.
func _auf_portal_gestartet(_ort: int) -> void:
	if _entering_battle or ist_portal_karte():
		return
	_entering_battle = true
	Sfx.play(&"schatzkarte")
	Blende.neu_laden(Blende.Art.ORT)


## Ergebnis der Portal-Karte (Inhalt des Fensters aus _show_completion): was
## in ihr geschah, die Abschlussprämie und ein Knopf zurück auf die Haupt-Ebene.
func _portal_ergebnis(fenster: Control, box: Control) -> void:
	box.add_child(Bildschirm.fenster_titel(Loc.pick("Portal-Karte abgeschlossen", "Portal map completed")))
	_fenster_zeile(box, CardFactory.karten_kopf(card))
	var im_portal := GameState.im_portal()
	if im_portal:
		var praemie := GameState.portal_praemie(card)
		_fenster_zeile(box, Loc.pick("Abschlussprämie: +%d Gold  ·  +%d %s",
			"Completion reward: +%d gold  ·  +%d %s") % [int(praemie["gold"]), int(praemie["material_menge"]),
			MaterialLibrary.display_name(praemie["material_id"])]) \
			.add_theme_color_override("font_color", UiTheme.BELOHNUNG)
	_bilanz_und_party(box, _portal_bilanz())
	var zurueck := Button.new()
	if im_portal:
		_fenster_zeile(box, Loc.pick("Die Party wird nicht geheilt.", "The party is not healed."))
		zurueck.text = Loc.pick("Zurück zu Ebene %d", "Back to floor %d") % (GameState.haupt_ebene() + 1)
	else:
		# Portal-Karte ohne Haupt-Lauf (nur direkt gestartet): kein Rückweg.
		zurueck.text = Loc.pick("Zurück in die Stadt — Party wird geheilt", "Back to town — party is healed")
	zurueck.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	zurueck.pressed.connect(_portal_rueckkehr.bind(true))
	box.add_child(zurueck)
	UiTheme.fokus_einsperren(fenster)
	zurueck.grab_focus.call_deferred()


## Bilanz nur dieser Portal-Karte: Stand des Laufs minus Stand beim Betreten.
func _portal_bilanz() -> Dictionary:
	var gesamt: Dictionary = GameState.current_run.get("bilanz", {})
	var portal: Variant = GameState.current_run.get("portal")
	var start: Variant = portal.get("bilanz_start") if portal is Dictionary else null
	if gesamt.is_empty() or not start is Dictionary:
		return gesamt
	var teil := gesamt.duplicate(true)
	for schluessel in ["gold", "xp", "medaillen", "materialien", "kaempfe", "level_auf", "portale"]:
		teil[schluessel] = int(gesamt.get(schluessel, 0)) - int(start.get(schluessel, 0))
	var items_start: Dictionary = start.get("items", {})
	var items := {}
	for rarity in gesamt.get("items", {}):
		items[rarity] = int(gesamt["items"][rarity]) - int(items_start.get(rarity, 0))
	teil["items"] = items
	teil["start_s"] = start.get("start_s", GameState.spielzeit_s)
	teil["teilweise"] = false
	return teil


## Zurück an das Portal der Haupt-Ebene. portal_verlassen bucht die Prämie
## (erfolg) und verbraucht das Portal in einem Schritt, danach wird gespeichert:
## Davor zeigt ein Neustart wieder das Ergebnisfenster, danach die Haupt-Ebene.
## Im Co-op ruft das jeder Spieler für sich; der Host meldet es beim Neuladen.
func _portal_rueckkehr(erfolg: bool) -> void:
	if _kehrt_zurueck:
		return
	_kehrt_zurueck = true
	_entering_battle = true
	if GameState.im_portal():
		GameState.portal_verlassen(erfolg)
		if not erfolg:
			GameState.current_run["portal_abgebrochen"] = true  # Meldung auf der Haupt-Ebene
		GameState.save_game()
	elif GameState.current_run.get("card") == card and not GameState.coop_guest_run:
		_lauf_verlassen()  # Portal-Karte ohne Haupt-Lauf
		return
	Sfx.play(&"treppe")
	Blende.neu_laden(Blende.Art.ORT)


## So lange löst nach der Rückkehr kein Gegner einen Kampf aus, solange der
## Held am Portal bleibt: Die Gegner der Ebene stehen beim Laden wieder an
## ihren Plätzen, einer davon womöglich neben dem Portal.
const PORTAL_RUHE := 4.0


## Erkannt am benutzten Portal neben dem Helden, nicht an einem Merker: So gilt
## die Ruhe auch, wenn das Spiel gleich nach der Rückkehr neu geladen wird.
func _portal_ruhe_beginnen() -> void:
	for event in map.events:
		if event["type"] != DungeonGenerator.EventType.PORTAL \
				or _floor_id(event["id"]) not in GameState.current_run["events_used"]:
			continue
		var ort := DungeonMap.cell_center_px(event["cell"])
		if player_pos.distance_to(ort) < EREIGNIS_DIST:
			_ruhe_zeit = PORTAL_RUHE
			_ruhe_ort = ort
			# Liegt die Treppe direkt daneben, steigt der Held nicht von selbst hinab.
			if map.stairs_cell.x >= 0:
				_treppe_nah = player_pos.distance_to(DungeonMap.cell_center_px(map.stairs_cell)) < CONTACT_DIST
			return


## Läuft nur, solange sich die Welt bewegt. Wer sich vom Portal entfernt,
## beendet die Ruhe vorher.
func _portal_ruhe_ablaufen(delta: float) -> void:
	if _ruhe_zeit <= 0.0:
		return
	_ruhe_zeit -= delta
	if player_pos.distance_to(_ruhe_ort) > EREIGNIS_DIST * 2.0:
		_ruhe_zeit = 0.0


# --- Dungeon verlassen (Esc) ---------------------------------------------------------

func verlassen_offen() -> bool:
	return is_instance_valid(_verlassen_fenster) and not _verlassen_fenster.is_queued_for_deletion()


## Verlassen ist verlassen (Lutz 2026-11-12): Esc beendet den Lauf, es gibt
## kein Fortsetzen aus der Stadt. Deshalb erst die Rückfrage mit dem, was das
## Ende bedeutet; der Vorfokus liegt auf „Zurück“. Solange sie offen ist,
## stehen Held und (allein) die Welt. In einer Portal-Karte endet nur diese:
## Der Lauf geht auf der Haupt-Ebene weiter.
func _verlassen_fragen() -> void:
	var titel := Loc.pick("Dungeon verlassen?", "Leave the dungeon?")
	var zeilen: Array[String] = []
	var weiter := Loc.pick("Dungeon verlassen", "Leave the dungeon")
	if GameState.im_portal():
		titel = Loc.pick("Portal-Karte verlassen?", "Leave the portal map?")
		zeilen = [Loc.pick("Die Portal-Karte endet. XP und Beute bleiben.",
				"The portal map ends. XP and loot are kept."),
			Loc.pick("Rückkehr zu Ebene %d, ohne Heilung.", "Return to floor %d, no healing.")
				% (GameState.haupt_ebene() + 1)]
		weiter = Loc.pick("Portal-Karte verlassen", "Leave the portal map")
	else:
		zeilen = GameState.lauf_ende_zeilen()
	var frage := _rueckfrage_bauen(titel, zeilen, weiter, _verlassen_bestaetigt, _verlassen_schliessen)
	_verlassen_fenster = frage[0]
	_verlassen_freigeben = frage[1]


## Gemeinsamer Bau der Rückfragen (Verlassen, Treppe, Portal): Titel, Textzeilen und
## zwei Knöpfe, „Zurück“ mit dem Vorfokus. Gibt [Fenster, Fokus-Freigabe] zurück.
func _rueckfrage_bauen(titel: String, zeilen: Array[String], weiter_text: String,
		weiter: Callable, zurueck: Callable) -> Array:
	Sfx.play(&"menue")
	var fenster := Bildschirm.fenster(_hud_layer)
	var mitte: Control = fenster["mitte"]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	fenster["tafel"].add_child(box)
	box.add_child(Bildschirm.fenster_titel(titel))
	for zeile in zeilen:
		var label := Label.new()
		label.text = zeile
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(label)
	var knoepfe := HBoxContainer.new()
	knoepfe.alignment = BoxContainer.ALIGNMENT_CENTER
	knoepfe.add_theme_constant_override("separation", 12)
	box.add_child(knoepfe)
	var bleiben := Button.new()
	bleiben.text = Loc.pick("Zurück (Esc)", "Back (Esc)")
	bleiben.pressed.connect(zurueck)
	knoepfe.add_child(bleiben)
	var gehen := Button.new()
	gehen.text = weiter_text
	gehen.pressed.connect(weiter)
	knoepfe.add_child(gehen)
	var freigeben := UiTheme.fokus_einsperren(mitte)
	bleiben.grab_focus.call_deferred()
	return [mitte, freigeben]


# --- Treppe mit Rückfrage ------------------------------------------------------------

## Liegt noch Bekanntes da, fragt die Treppe nach (die Ebene fällt danach weg).
## „Zurück“ hat den Vorfokus; solange das Fenster offen ist, stehen Held und
## (allein) die Welt.
func _treppe_fragen(offen: Array[String]) -> void:
	var zeilen: Array[String] = [Loc.pick("Auf dieser Ebene bleibt liegen:", "Left behind on this floor:")]
	zeilen.append_array(offen)
	zeilen.append(Loc.pick("Die Ebene lässt sich in diesem Lauf nicht mehr betreten.",
		"The floor cannot be entered again in this run."))
	var frage := _rueckfrage_bauen(Loc.pick("Treppe hinab?", "Take the stairs down?"), zeilen,
		Loc.pick("Hinabsteigen", "Go down"), _treppe_bestaetigt, _treppe_schliessen)
	_treppe_fenster = frage[0]
	_treppe_freigeben = frage[1]


func _treppe_schliessen() -> void:
	if treppe_offen():
		Bewegung.zu(_treppe_fenster)
		if _treppe_freigeben.is_valid():
			_treppe_freigeben.call()
	_treppe_fenster = null
	_treppe_freigeben = Callable()


func _treppe_bestaetigt() -> void:
	_treppe_schliessen()
	_treppe_nehmen()


func _verlassen_schliessen() -> void:
	if verlassen_offen():
		Bewegung.zu(_verlassen_fenster)
		if _verlassen_freigeben.is_valid():
			_verlassen_freigeben.call()
	_verlassen_fenster = null
	_verlassen_freigeben = Callable()


## Bestätigt: Mit Mitspielern im Dungeon stimmen erst alle ab (der Host
## schließt den Dungeon für alle), sonst endet der Lauf sofort. In einer
## Portal-Karte ebenso, aber zurück auf die Haupt-Ebene.
func _verlassen_bestaetigt() -> void:
	_verlassen_schliessen()
	if GameState.im_portal():
		if Net.abstimmung_starten("portal_zurueck", ort_id()):
			_show_message(Loc.pick("Abstimmung: Portal verlassen …", "Vote: leave the portal …"))
		else:
			_portal_rueckkehr(false)
		return
	if Net.abstimmung_starten("verlassen", ort_id()):
		_show_message(Loc.pick("Abstimmung: Dungeon verlassen …", "Vote: leave the dungeon …"))
		return
	_lauf_verlassen()


## Beendet den Lauf und führt in die Stadt: clear_run merkt ihn als letzten
## Lauf (Ausgang „beendet“), heilt und schließt im Co-op den Dungeon für Gäste.
func _lauf_verlassen() -> void:
	_entering_battle = true  # Szenenwechsel: Welt nicht mehr anfassen
	GameState.clear_run(GameState.AUSGANG_ABBRUCH)
	GameState.autosave()
	Blende.zu(MAIN_SCENE, Blende.Art.ORT)


# --- Darstellung: siehe DungeonWelt3D ---------------------------------------

## Sichtbarer Zellbereich um die Kamera (mit Rand), auf die Kartengrenzen
## begrenzt — [x0, y0, x1, y1) als Halboffen-Intervall für range().
func _visible_cell_range() -> Array[int]:
	return _welt.sichtbarer_bereich(VIEW_MARGIN_CELLS)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	add_child(_hud_layer)
	var hud_root := Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.theme = UiTheme.get_theme()
	_hud_layer.add_child(hud_root)
	# Titel + Chips, Party-Karten, Tasten, Meldungen (DungeonHud).
	_hud = DungeonHud.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.add_child(_hud)
	if GameState.im_portal() and not GameState.coop_guest_run:
		_hud.set_esc_text(Loc.pick("Zurück zu Ebene %d", "Back to floor %d") % (GameState.haupt_ebene() + 1))

	# Minimap oben rechts: erkundete Zellen, Spieler, Treppe/Boss, Truhen.
	_minimap = Minimap.new()
	_minimap.dungeon = self
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	var minimap_groesse: Vector2 = Minimap.masse(map)["groesse"]
	_minimap.offset_left = -(minimap_groesse.x + 12)
	_minimap.offset_right = -12
	_minimap.offset_top = 12
	_minimap.offset_bottom = 12 + minimap_groesse.y
	hud_root.add_child(_minimap)


const MAX_SCHRITT_DELTA := 0.05
var _fokus_weg := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_fokus_weg = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_fokus_weg = false


## Offener Hinweis (UiTheme.show_hint hängt eine eigene Ebene an die Szene).
func hinweis_offen() -> bool:
	for kind in get_children():
		if kind is CanvasLayer and not kind.is_queued_for_deletion() \
				and (kind as CanvasLayer).layer == UiTheme.HINWEIS_EBENE:
			return true
	return false


## Brand, Gift und Blutung ticken beim LAUFEN weiter (im Stehen nicht), alle
## DOT_TAKT Sekunden — nie tödlich (Battle.feld_tick, Lutz 2026-11-09). Der
## Schaden steht als Zahl an der Party-Karte (DungeonHud.schaden_zeigen),
## nicht in der Meldungszeile: dort verdrängte er alle zwei Sekunden die
## Meldungen von Truhen und Ereignissen. Die KI-Brücke liest keine Karten
## und bekommt die Zeile weiter gemeldet.
const DOT_TAKT := 2.0
var _dot_zeit := 0.0


func _dots_beim_laufen(delta: float) -> void:
	_dot_zeit += delta
	if _dot_zeit < DOT_TAKT:
		return
	_dot_zeit = 0.0
	var teile: Array[String] = []
	var staerkstes := 0
	var leiden := Enums.Status.BURN
	for held in GameState.eigene_helden():
		# Vor dem Tick: welches Leiden gleich am meisten kostet (Brand halbiert sich danach).
		if held.is_alive():
			for eintrag in held.statuses:
				var einzeln := Battle.dot_tick(eintrag, held)
				if einzeln > staerkstes:
					staerkstes = einzeln
					leiden = eintrag["status"]
		var schaden := Battle.feld_tick(held)
		if schaden > 0:
			teile.append("%s −%d" % [held.display_name, schaden])
			_hud.schaden_zeigen(held, schaden)
	if not teile.is_empty():
		# Rückmeldung an der Figur: sie blitzt in der Farbe des stärksten Leidens
		# auf; der Klang bleibt leise, er kommt alle DOT_TAKT Sekunden.
		_welt.held_blitz(PartyZustand.LEIDEN_FARBEN.get(leiden, Stil3D.farbe("warnrot")))
		Sfx.play(&"dot", -8.0)
		_ki_melden(Loc.pick("Brand/Gift/Blutung: %s", "Burn/poison/bleed: %s") % ", ".join(teile))


## KI-Brücke (nur mit Startschalter --ki vorhanden): Zeile fürs KI-Log.
func _ki_melden(text: String) -> void:
	var ki := get_node_or_null(^"/root/KiBruecke")
	if ki != null:
		ki.melden(text)


## `icons`: Icon-Zeile über dem Text (siehe DungeonHud.meldung_zeigen).
func _show_message(text: String, icons: Array = []) -> void:
	_hud.meldung_zeigen(text, icons)
	_ki_melden(text)
	_meldung_nr += 1
	_meldung_ablaufen(text, _meldung_nr)


## Räumt die Meldung nach ihrer Lesezeit ab. Die Zeit zählt erst, wenn die
## Szene zu sehen ist: Der Hinweis zur Ebene entsteht noch hinter der Blende.
func _meldung_ablaufen(text: String, nr: int) -> void:
	if not is_inside_tree():
		return
	while Blende.laeuft():
		await get_tree().process_frame
		if nr != _meldung_nr or not is_inside_tree():
			return
	await get_tree().create_timer(meldung_dauer(text)).timeout
	if nr == _meldung_nr and is_instance_valid(_hud) and _hud.meldung() == text:
		_hud.meldung_zeigen("")


## Lesezeit einer Meldung in Sekunden: 2,5 s, ab dem achten Wort 0,25 s je Wort
## mehr, höchstens 12 s.
static func meldung_dauer(text: String) -> float:
	var woerter := text.replace("\n", " ").split(" ", false).size()
	return minf(2.5 + 0.25 * maxi(0, woerter - 7), 12.0)


# --- Besondere Dungeons: Sonderregel-Hinweis, Tresor ---------------------------

## Truhen-Mimics (Schatzfieber) bekommen eigene IDs neben den Risiko-Truhen.
const MIMIC_TRUHEN_ID := 500


func hat_schluessel() -> bool:
	# Einmal erbeutet bleibt erbeutet, auch wenn eine neu erzeugte Ebene einen
	# anderen Träger bestimmt.
	if floor_index in (GameState.current_run.get("schluessel", []) as Array):
		return true
	return map.schluessel_id >= 0 \
		and _floor_id(map.schluessel_id) in GameState.current_run["defeated"]


## Schlüsselträger besiegt (Kampf oder Sofortsieg): einmal melden.
## Liefert den Text (leer = nichts Neues) und merkt sich die Ebene.
func _schluessel_text() -> String:
	if _tresor.is_empty() or not hat_schluessel():
		return ""
	if not GameState.current_run.has("schluessel"):
		GameState.current_run["schluessel"] = []
	if floor_index in GameState.current_run["schluessel"]:
		return ""
	GameState.current_run["schluessel"].append(floor_index)
	return Loc.pick("Tresor-Schlüssel erbeutet! Der Tresor dieser Ebene lässt sich jetzt öffnen.",
		"Vault key obtained! The vault on this floor can be opened now.")


## Beim Betreten einer Ebene: Sonderregel (erste Ebene einer Portal-Karte; die
## Haupt-Ebenen haben keine), Kampfregel der Tiefe, Ebenen-Art und Tresor
## nennen. Nur beim ersten Mal, nicht nach jedem Kampf.
func _ebenen_hinweis() -> void:
	if not GameState.current_run.has("hinweise"):
		GameState.current_run["hinweise"] = []
	if floor_index in GameState.current_run["hinweise"]:
		return
	GameState.current_run["hinweise"].append(floor_index)
	var zeilen: Array[String] = []
	if ist_portal_karte() and floor_index == 0 and card.sonderregel != &"":
		zeilen.append(Sonderregeln.zeile(card))
	# Neue Tiefe (oder Einstieg mitten in einer): ihre Kampfregel nennen.
	var tiefe := DungeonGenerator.tiefe(floor_index)
	if card.tiefen_regel != &"" and int(GameState.current_run.get("tiefe_gezeigt", 0)) != tiefe:
		GameState.current_run["tiefe_gezeigt"] = tiefe
		zeilen.append(DungeonGenerator.tiefen_hinweis(card, floor_index))
	var art_hinweis := EbenenArten.hinweis(map.ebenen_art)
	if not art_hinweis.is_empty():
		zeilen.append(art_hinweis)
	if not _tresor.is_empty() and not hat_schluessel():
		zeilen.append(Loc.pick("Auf dieser Ebene steht ein Tresor. Ein Gegner trägt den Schlüssel.",
			"There is a vault on this floor. An enemy carries the key."))
	if not zeilen.is_empty():
		_show_message("\n".join(zeilen))


## Tresor: garantiert episch (20 % legendär), viel Gold und eine Mini-Medaille
## (_medaille_moeglich).
const TRESOR_LEGENDAER := 0.2
const TRESOR_GOLD := 5


func _tresor_oeffnen() -> void:
	GameState.current_run["tresore"].append(floor_index)
	var tresor_pos: Vector2 = _tresor.get("pos", player_pos)
	_tresor = {}
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var rarity := Enums.Rarity.LEGENDARY if rng.randf() < TRESOR_LEGENDAER else Enums.Rarity.EPIC
	var stufe := _stufe()
	var item := LootGenerator.roll_item_with_rarity(stufe, rarity, rng)
	GameState.beute_aufnehmen(item)
	_beute_zeigen(tresor_pos, item)
	GameState.bilanz_item(item.rarity)
	var gold := _serien_gold(roundi((20 + stufe * 10 + rng.randi_range(0, 15)) * TRESOR_GOLD * Scaling.factor(stufe)))
	GameState.gold += gold
	GameState.bilanz_add("gold", gold)
	var text := Loc.pick("Tresor geöffnet: %s (%s), +%d Gold", "Vault opened: %s (%s), +%d gold") \
		% [item.get_display_name(), LootGenerator.rarity_name(item.rarity), gold]
	var icons: Array = [{"base": item.base, "item": item}, {"symbol": &"gold"}]
	if _medaille_moeglich():
		GameState.medaille()
		text += Loc.pick(", +1 Mini-Medaille", ", +1 mini medal")
		icons.append({"symbol": &"medaille"})
	GameState.save_game()
	Sfx.play(&"seltener_fund")
	_show_message(text + "!", icons)
	_notify_coop_state()
	_taschen_pruefen()


## Taschen voll: Fenster mit der wartenden Beute (nur lokal, auch im Koop).
## Solange es offen ist, steht der Held — allein steht auch die Welt.
func _taschen_pruefen() -> void:
	_taschen_fenster = TaschenVoll.pruefen(self, func() -> void:
		GameState.current_run["player_pos"] = player_pos
		TaschenVoll.inventar_oeffnen(get_tree(), DUNGEON_SCENE_PATH))


## Offene Wahl nach einem ersten Sieg (BossWahlFenster), danach die Taschen: Das
## gewählte Teil kann sie füllen. Eine laufende Abstimmung geht vor.
func _boss_wahl_pruefen() -> void:
	if not Net.abstimmung.is_empty() or BossWahlFenster.pruefen(self, _taschen_pruefen) == null:
		_taschen_pruefen()


# --- Co-op: Bereit-Abstimmung ----------------------------------------------------

const ABSTIMMUNGS_TITEL := {
	"treppe": ["Treppe nach unten", "Take the stairs down"],
	"boss": ["Boss angreifen", "Attack the boss"],
	"verlassen": ["Dungeon verlassen", "Leave the dungeon"],
	"portal": ["Portal betreten", "Enter the portal"],
	"portal_zurueck": ["Portal verlassen", "Leave the portal"],
}


## Solange abgestimmt wird, öffnet sich kein anderes Menü (true = mit Meldung
## abgelehnt): Nur diese Szene setzt das Ergebnis um. Im Inventar verpasste der
## Host sonst „Dungeon verlassen“, und nur die Gäste gingen.
func _abstimmung_sperrt() -> bool:
	if Net.abstimmung.is_empty():
		return false
	Sfx.play(&"fehler")
	_show_message(Loc.pick("Eine Abstimmung läuft.", "A vote is in progress."))
	return true


func _abstimmung_anzeigen(daten: Dictionary) -> void:
	if _abstimmungs_tafel != null and is_instance_valid(_abstimmungs_tafel):
		_abstimmungs_tafel.queue_free()
		_abstimmungs_tafel = null
	if _abstimmung_freigeben.is_valid():
		_abstimmung_freigeben.call()
		_abstimmung_freigeben = Callable()
	var ich := Net.my_hero_name()
	if daten.is_empty() or ich not in daten.get("teilnehmer", []):
		return
	FeldFenster.schliessen(_feld_fenster)  # die Abstimmung braucht die Tastatur
	BossWahlFenster.schliessen(self)
	_portal_schliessen()
	var titel: Array = ABSTIMMUNGS_TITEL.get(String(daten.get("art", "")), ["?", "?"])
	var tafel := PanelContainer.new()
	tafel.theme = UiTheme.get_theme()
	# Anker VOR dem Einhängen setzen (sonst Größe 0).
	tafel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	tafel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tafel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_hud_layer.add_child(tafel)
	_abstimmungs_tafel = tafel
	_abstimmung_freigeben = UiTheme.fokus_einsperren(tafel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	tafel.add_child(box)
	var kopf := Label.new()
	kopf.text = Loc.pick(titel[0], titel[1]) + "?"
	kopf.add_theme_font_size_override("font_size", 20)
	kopf.add_theme_color_override("font_color", UiTheme.GOLD)
	kopf.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(kopf)
	var offen: Array = []
	for name in daten.get("teilnehmer", []):
		if name not in daten.get("ja", []):
			offen.append(name)
	var info := Label.new()
	info.text = Loc.pick("Vorschlag von %s\nBereit: %s\nWarte auf: %s", "Proposed by %s\nReady: %s\nWaiting for: %s") % [
		String(daten.get("von", "?")), ", ".join(daten.get("ja", [])), ", ".join(offen)]
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	var zeile := HBoxContainer.new()
	zeile.alignment = BoxContainer.ALIGNMENT_CENTER
	zeile.add_theme_constant_override("separation", 12)
	box.add_child(zeile)
	if ich in daten.get("ja", []):
		var nein := Button.new()
		nein.text = Loc.pick("Abbrechen", "Cancel")
		nein.pressed.connect(func() -> void: Net.abstimmung_antworten(false))
		zeile.add_child(nein)
		return
	var ja := Button.new()
	ja.text = Loc.pick("Bereit", "Ready")
	ja.pressed.connect(func() -> void: Net.abstimmung_antworten(true))
	zeile.add_child(ja)
	var nein := Button.new()
	nein.text = Loc.pick("Nicht bereit", "Not ready")
	nein.pressed.connect(func() -> void: Net.abstimmung_antworten(false))
	zeile.add_child(nein)
	ja.grab_focus.call_deferred()


## Warum aus einer Abstimmung nichts wurde, obwohl niemand abgelehnt hat (die
## Gründe setzt Net); leer = kein besonderer Grund.
func _abstimmung_grund(grund: String) -> String:
	match grund:
		"host_fehlt":
			return Loc.pick("Der Host ist nicht auf dieser Ebene.", "The host is not on this floor.")
		"portal_weg":
			return Loc.pick("Das Portal ist schon benutzt.", "The portal has already been used.")
		"host_schweigt", "karte":
			return Loc.pick("Das Portal wurde nicht betreten: keine Portal-Karte vom Host erhalten.",
				"The portal was not entered: no portal map received from the host.")
		"kampf":
			return Loc.pick("Abstimmung beendet: Der Host kämpft.", "Vote ended: the host is in battle.")
	return ""


## Fokus auf die Rückkehr, den letzten Knopf von Rastlager oder Portal-Abschluss.
func _abschluss_zurueck_vorwaehlen() -> void:
	var knoepfe := _abschluss.find_children("*", "Button", true, false)
	if not knoepfe.is_empty():
		(knoepfe.back() as Button).grab_focus()


func _abstimmung_ende(daten: Dictionary) -> void:
	_abstimmung_anzeigen({})
	var ich := Net.my_hero_name()
	var dabei: bool = ich in daten.get("teilnehmer", [])
	if not bool(daten.get("ok", false)):
		# Den Fokus hatte die Abstimmung nur bei ihren Teilnehmern.
		if is_instance_valid(_abschluss) and (dabei or get_viewport().gui_get_focus_owner() == null):
			_abschluss_zurueck_vorwaehlen()
		BossWahlFenster.pruefen(self, _taschen_pruefen)  # sonst folgt eine Szene, die selbst prüft
	if not dabei:
		return
	if not bool(daten.get("ok", false)):
		var grund := _abstimmung_grund(String(daten.get("grund", "")))
		if not grund.is_empty():
			Sfx.play(&"fehler")
			_show_message(grund)
			return
		var nein := String(daten.get("nein", ""))
		_show_message(Loc.pick("Abstimmung beendet: %s ist nicht bereit.", "Vote ended: %s is not ready.") % nein
			if nein != "" else Loc.pick("Abstimmung beendet.", "Vote ended."))
		return
	match String(daten.get("art", "")):
		"treppe":
			if int(daten.get("floor", -1)) == ort_id():
				_ebene_runter()
		"portal":
			pass  # Net führt alle hinein und meldet portal_gestartet
		"portal_zurueck":
			if int(daten.get("floor", -1)) == ort_id():
				_portal_rueckkehr(map.has_boss and not _boss_alive)
		"boss":
			if not GameState.coop_guest_run and int(daten.get("floor", -1)) == ort_id():
				_start_battle(-1, true)
		"verlassen":
			if GameState.coop_guest_run:
				Net.leave_map()
				Blende.zu(MAIN_SCENE, Blende.Art.ORT)
			else:
				_lauf_verlassen()
