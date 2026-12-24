extends SceneTree
## Headless-Selbsttest „Durchlauf“: spielt einen Lauf durch die ECHTEN Szenen
## und ihre Übergaben. Die Einzelteile haben eigene Tests (Kampfszene,
## Rastlager, Speichern); hier geht es um das Zusammenspiel:
##   Stadt » Dungeon-Tor » Einstiegsfenster » Dungeon » Gegnerkontakt »
##   Kampfszene » Ergebnisfenster » zurück in den Dungeon,
## dazu Speichern und Laden mitten im Lauf, Treppe, Laufen mit Brand/Gift/
## Blutung, Boss » Rastlager » „Weiter hinab“ bzw. „Zurück in die Stadt“,
## Portal » Rückfrage » Portal-Karte » Portal-Boss » Ergebnis » zurück ans
## Portal, neuer Einstieg am tiefsten Stand; Esc » Verlassen und Niederlage im
## Haupt-Dungeon und in der Portal-Karte, Flucht, Raststätte (brauen, speichern,
## laden). Geprüft wird vor allem die Regel
## „keine Heilung nach dem Kampf“: HP, MP, Zustände und Tränke kommen so im
## Dungeon an, wie der Kampf sie hinterlassen hat.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/durchlauf_selftest.gd
##
## Die Kämpfe sind entschieden, bevor sie beginnen: eine übermächtige Party
## (Stärke und Geschick weit über den Gegnern) siegt, eine chancenlose (1 HP)
## verliert. Der Haupt-Dungeon ist bei jedem gleich, der Lauf-Seed (Portale)
## fest gewählt, kein Blick auf die Uhr; Lesepausen der Kampfszene laufen mit
## TEMPO und werden weggedrückt. Tor, Fenster und Portal bedient der Test mit
## echten Tasten (E, A, D, Esc).
## Szenen greifen auf Autoloads zu: erst nach dem ersten Bild laden. Der Test
## speichert wirklich (Wegwerf-Slot 97) und löscht den Slot am Ende.
## Am Ende vergleicht er die Nachbauten der Verschleiß-Messung
## (balance_sim.gd) mit dem Spiel.
##
## Bekannte Abweichungen des Spiels von seiner Regel stehen als eigene Zeile
## „BEKANNT: …“ in der Ausgabe (_bekannt): Der Testlauf bleibt grün, der Fund
## sichtbar. Ist der Fehler behoben, meldet dieselbe Stelle „ok“, und die
## Kennzeichnung kann zu einer normalen Prüfung werden.

const STADT := "res://scenes/hub/stadt.tscn"
const HUB := "res://scenes/main.tscn"
const DUNGEON := "res://scenes/dungeon/dungeon_scene.tscn"
const KAMPF := "res://scenes/battle/battle_scene.tscn"
const TEST_SLOT := 97
const TEMPO := 20.0
## Level der Test-Party auf den ersten Ebenen (Gegnerstufe 1): hoch genug, dass
## kein Sieg einen Aufstieg bringt (der heilte voll), und unter der Grenze, ab
## der Gegner kampflos aufgeben (DungeonGenerator.UEBERLEGEN_AB).
const PARTY_LEVEL := 8

var failures := 0
var bekannte := 0
var _treppe_gefragt := false  ## die Treppe hat nachgefragt und wurde mit „Hinabsteigen“ genommen
var _portal_ebene := -1       ## Ebenen-Index mit einem Portal im Lauf _portal_seed
var _portal_seed := 0
var _wahl_in_datei := ""      ## offene Boss-Wahlen im Spielstand, während das Sieg-Fenster offen ist


func _initialize() -> void:
	await process_frame
	var waechter := FehlerWaechter.anmelden()
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs != null:
		_vorbereiten(gs)
		await _test_lauf(gs)
		await _test_verlassen(gs)
		await _test_portal_verlassen(gs)
		await _test_niederlage(gs)
		await _test_portal_niederlage(gs)
		await _test_flucht(gs)
		await _test_raststaette(gs)
		await _test_bewachte_truhe(gs)
		await _test_wunschbrunnen(gs)
		await _test_besondere_ebenen(gs)
		await _test_sim_nachbauten(gs)
		_aufraeumen(gs)
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Durchlauf-Tests bestanden (bekannte Abweichungen: %d)" % bekannte)
		quit(0)
	else:
		print("SELFTEST FEHLGESCHLAGEN — %d Fehler" % failures)
		quit(1)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		failures += 1
		printerr("  FEHLER: " + label)


## Prüfung, deren Scheitern ein bekannter, gemeldeter Fehler im Spielcode ist
## (`fund`: was abweicht und wo). Zählt nicht als Fehlschlag.
func _bekannt(condition: bool, label: String, fund: String) -> void:
	if condition:
		print("  ok: %s (war als bekannte Abweichung geführt: Kennzeichnung kann entfallen)" % label)
	else:
		bekannte += 1
		print("  BEKANNT: " + fund)


func _bilder(anzahl: int) -> void:
	for i in anzahl:
		await process_frame


# --- Fahrhilfen -------------------------------------------------------------------

## Frischer Stand im Wegwerf-Slot: Hinweisfenster gesehen, der Lauf mit dem
## Portal ausgesucht.
func _vorbereiten(gs: Node) -> void:
	gs.slot_gesperrt = true
	SaveManager.active_slot = TEST_SLOT
	SaveManager.delete_save(SaveManager.path_for_slot(TEST_SLOT))
	gs.reset_to_new_game()
	for hinweis in ["menu", "schmiede", "haendler", "taverne", "inventar", "werkstatt", "lexikon",
			"dungeon", "portal", "kampf"]:
		gs.first_time(hinweis)
	gs.lade_hinweis = {}
	_portal_lauf_suchen()
	gs.party = _party(true)
	gs.slot_gesperrt = false


## Der erste Lauf-Seed mit einem Portal auf Ebene 4 (oder 5), dessen Portal-Karte
## zwei normale Ebenen hat, aber weder Affixe noch eine Sonderregel: Hier geht
## es um den Weg, nicht um die Regeln der Karte.
func _portal_lauf_suchen() -> void:
	for ebene in [DungeonPortale.AB_EBENE, DungeonPortale.AB_EBENE + 1]:
		var karte := HauptDungeon.karte_fuer(ebene)
		for run_seed in range(1, 4000):
			if not DungeonPortale.hat_portal(ebene, run_seed):
				continue
			var ziel := PortalKarte.fuer_portal(run_seed, ebene)
			if ziel.portal_ebenen != 2 or not ziel.card_affix_ids.is_empty() or ziel.sonderregel != &"":
				continue
			var map := DungeonGenerator.generate(karte, ebene, -1, -1, run_seed)
			if map.events.any(func(e: Dictionary) -> bool: return e["type"] == DungeonGenerator.EventType.PORTAL):
				_portal_ebene = ebene
				_portal_seed = run_seed
				return


func _aufraeumen(gs: Node) -> void:
	Engine.time_scale = 1.0
	for taste: StringName in [&"move_left", &"move_right"]:
		Input.action_release(taste)
	gs.clear_run()
	gs.slot_gesperrt = true
	SaveManager.delete_save(SaveManager.path_for_slot(TEST_SLOT))


## Vier Helden auf PARTY_LEVEL. stark: Jeder Hieb fällt einen Gegner, und die
## Party ist vor ihnen dran; der zweite Held zuerst (er reicht den Trank).
func _party(stark: bool) -> Array[Combatant]:
	var party: Array[Combatant] = TestContent.make_party()
	for i in party.size():
		var held := party[i]
		while held.level < PARTY_LEVEL:
			held.gain_xp(held.xp_to_next() - held.xp)
		if stark:
			held.stats.strength = 9000
			held.stats.agility = 9000 if i == 1 else 5000
		held.reset_for_battle(true)
	return party


## Wartet auf die Szene `pfad` (nicht `alte`, eine frühere Instanz derselben
## Szene; ohne Typ, denn nach einem Tastendruck kann sie schon frei sein).
## null, wenn sie nicht kommt.
func _szene(pfad: String, alte: Variant = null) -> Node:
	for i in 240:
		await process_frame
		var szene := current_scene
		if szene != null and not (is_instance_valid(alte) and szene == alte) and szene.scene_file_path == pfad and szene.is_node_ready():
			await process_frame
			return current_scene
	return null


func _knopf(wurzel: Node, text: String, genau := false) -> Button:
	for k in wurzel.find_children("*", "Button", true, false):
		var knopf := k as Button
		if knopf.is_visible_in_tree() and (knopf.text == text if genau else knopf.text.begins_with(text)):
			return knopf
	return null


## Zahl aus einer sichtbaren Zeile „+123 <wort>“ (−1: keine solche Zeile).
func _zeilen_zahl(wurzel: Node, wort: String) -> int:
	for knoten in wurzel.find_children("*", "Label", true, false):
		var zeile := (knoten as Label).text.get_slice("\n", 0)
		if zeile.begins_with("+") and zeile.ends_with(" " + wort):
			return zeile.trim_prefix("+").trim_suffix(" " + wort).to_int()
	return -1


## Stand der Party zum Vergleichen: je Held HP, MP, XP, Level, Tränke und
## (mit_leiden) die Stacks von Brand, Gift und Blutung.
func _stand(party: Array, mit_leiden := true) -> Array:
	var stand: Array = []
	for held: Combatant in party:
		var eintrag := {"name": held.display_name, "hp": held.hp, "mp": held.mp, "xp": held.xp, "level": held.level,
			"items": held.items.duplicate()}
		if mit_leiden:
			eintrag["leiden"] = _leiden(held)
		stand.append(eintrag)
	return stand


## Stacks von Brand, Gift und Blutung eines Helden: {Status: Stacks}.
func _leiden(held: Combatant) -> Dictionary:
	var leiden := {}
	for status in Combatant.BLEIBENDE_DOTS:
		if held.has_status(status):
			leiden[status] = int(held.get_status(status)["potency"])
	return leiden


func _esc() -> InputEventKey:
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	return esc


## Taste drücken und loslassen, zugestellt wie von der Tastatur.
func _taste(code: Key) -> void:
	for gedrueckt in [true, false]:
		var ereignis := InputEventKey.new()
		ereignis.keycode = code
		ereignis.physical_keycode = code
		ereignis.pressed = gedrueckt
		Input.parse_input_event(ereignis)
		Input.flush_buffered_events()
		await process_frame
	await process_frame


## Text des Knopfs mit dem Tastatur-Fokus (leer: keiner).
func _fokus_text() -> String:
	var fokus := root.gui_get_focus_owner() as Button
	return fokus.text if fokus != null else ""


## Sichtbare Zeilen (Labels) unter `wurzel`.
func _zeilen(wurzel: Node) -> Array[String]:
	var texte: Array[String] = []
	for knoten in wurzel.find_children("*", "Label", true, false):
		if (knoten as Label).is_visible_in_tree():
			texte.append((knoten as Label).text)
	return texte


## Den Lauf auf dieser Haupt-Ebene (Index) beginnen und in die Dungeon-Szene
## wechseln. Alle Einstiege bis dorthin sind frei, die Party ist geheilt.
func _lauf_starten(gs: Node, ebene := 0, run_seed := 1) -> Node:
	var einstieg := ebene - ebene % DungeonGenerator.BOSS_ALLE
	gs.tiefste_ebene = maxi(gs.tiefste_ebene, einstieg)
	gs.start_run(einstieg, run_seed)
	if ebene != einstieg:
		gs.ebene_wechseln(ebene)
	var alte := current_scene
	change_scene_to_file(DUNGEON)
	return await _szene(DUNGEON, alte)


## Die Gruppen der Ebene gelten im Lauf als besiegt, auch nach jedem Neuladen der
## Szene. Sonst stehen sie nach einem Kampf oder dem Laden wieder da, und eine dicht
## beim Helden beginnt je nach Bildrate sofort ihren Kampf (Szene weg).
func _ebene_raeumen(gs: Node, dungeon: Node) -> void:
	for gruppe: Dictionary in dungeon._enemies:
		gs.current_run["defeated"].append(dungeon._floor_id(gruppe["id"]))
	dungeon._enemies.clear()
	dungeon._gegner_max = 0


## Held auf einen Gegner stellen: Die Dungeon-Szene meldet den Kontakt und
## wechselt in die Kampfszene.
func _kontakt(dungeon: Node, ort: Vector2) -> Node:
	dungeon.player_pos = ort
	return await _szene(KAMPF)


## Spielt die Kampfszene über ihre Befehlsphase: `plan` liefert je Held den
## Befehl (Dictionary wie battle_scene._plans). Endet mit dem Kampf.
func _kampf_spielen(kampf: Node, plan: Callable) -> void:
	var battle: Battle = kampf.battle
	battle.rng.seed = 4711
	for i in 20000:
		if not is_instance_valid(kampf) or not kampf.is_inside_tree() or battle.is_over:
			break
		Engine.time_scale = TEMPO
		if not kampf._resolving and not kampf._pending_local.is_empty():
			var held: Combatant = kampf._pending_local[0]
			kampf._set_plan(held, plan.call(held, battle))
		else:
			kampf._weiter_gedrueckt = true  # Lesepause der Runde wegdrücken
		await process_frame
	Engine.time_scale = 1.0


func _angriff(_held: Combatant, battle: Battle) -> Dictionary:
	for gegner in battle.enemies:
		if gegner.is_alive():
			return {"kind": "attack", "target": gegner}
	return {"kind": "defend"}


## Blättert das Ergebnisfenster durch und drückt den letzten Knopf. `letzter`
## = dessen Anfang. Der Boss zerfällt vorher: so lange gibt es keinen Knopf.
func _ergebnis_schliessen(kampf: Node, letzter: String) -> bool:
	for i in 2000:
		if not is_instance_valid(kampf) or not kampf.is_inside_tree():
			return false
		Engine.time_scale = TEMPO
		var weiter := _knopf(kampf, Loc.pick("Weiter »", "Next »"), true)
		var ende := _knopf(kampf, letzter)
		if weiter != null:
			weiter.pressed.emit()
		elif ende != null:
			Engine.time_scale = 1.0
			ende.pressed.emit()
			return true
		await process_frame
	Engine.time_scale = 1.0
	return false


## Wartet, bis das Ergebnisfenster seinen ersten Knopf zeigt.
func _ergebnis_abwarten(kampf: Node) -> void:
	for i in 2000:
		Engine.time_scale = TEMPO
		if _knopf(kampf, Loc.pick("Weiter", "Continue")) != null or _knopf(kampf, Loc.pick("Weiter »", "Next »")) != null \
				or _knopf(kampf, Loc.pick("Zurück in die Stadt", "Back to town")) != null:
			break
		await process_frame
	Engine.time_scale = 1.0
	# Das Fenster setzt seinen Startfokus am Ende des Bilds: erst danach ist es
	# bedienbar (niemand drückt im selben Bild).
	await _bilder(2)


## Läuft auf der Stelle hin und her (die Szene zählt das als Laufen), bis sie
## `ticks` Ticks von Brand/Gift/Blutung gezählt hat. Gezählt wird an ihrer
## Uhr (_dot_zeit beginnt nach jedem Tick neu), nicht an der Systemzeit.
## Rückgabe: gezählte Ticks.
func _laufen(dungeon: Node, ticks: int) -> int:
	Engine.time_scale = TEMPO
	var gezaehlt := 0
	var uhr := float(dungeon._dot_zeit)
	for bild in 20000:
		if gezaehlt >= ticks or current_scene != dungeon:
			break
		Input.action_release(&"move_left")
		Input.action_release(&"move_right")
		Input.action_press(&"move_left" if (bild / 6) % 2 == 0 else &"move_right")
		await process_frame
		if float(dungeon._dot_zeit) < uhr:
			gezaehlt += 1
		uhr = float(dungeon._dot_zeit)
	Input.action_release(&"move_left")
	Input.action_release(&"move_right")
	Engine.time_scale = 1.0
	return gezaehlt


## Steht still, `sekunden` Spielzeit lang.
func _stehen(sekunden: float) -> void:
	Engine.time_scale = TEMPO
	await create_timer(sekunden).timeout
	Engine.time_scale = 1.0


## Treppe nehmen: nächste Ebene (neue Instanz der Dungeon-Szene).
func _treppe(dungeon: Node) -> Node:
	dungeon.player_pos = DungeonMap.cell_center_px(dungeon.map.stairs_cell)
	# Liegt noch Bekanntes da, fragt die Treppe nach: mit „Hinabsteigen“ bestätigen.
	for i in 30:
		await process_frame
		if not is_instance_valid(dungeon) or current_scene != dungeon:
			break
		if dungeon.treppe_offen():
			var weiter := _knopf(dungeon._treppe_fenster, Loc.pick("Hinabsteigen", "Go down"))
			if weiter != null:
				_treppe_gefragt = true
				weiter.pressed.emit()
			break
	return await _szene(DUNGEON, dungeon)


## Treppe mit Rückfrage: nur wenn der Held Bekanntes liegen lässt (gesehene
## Truhen, Tresor mit Schlüssel). Am Ende liegt eine gesehene Truhe auf der
## Ebene, damit der folgende Treppen-Durchlauf über „Hinabsteigen“ läuft.
func _test_treppe_frage(dungeon: Node) -> void:
	print("Treppe: Rückfrage bei bekannter Beute:")
	var stelle: Vector2 = DungeonMap.cell_center_px(dungeon.map.stairs_cell)
	var spawn: Vector2 = dungeon.player_pos
	var ebene: int = dungeon.floor_index
	dungeon._chests.clear()
	dungeon._tresor = {}
	_check(dungeon._treppe_offenes().is_empty(), "nichts Bekanntes offen: keine Rückfrage")
	# Eine Truhe, die der Held nie im Bild hatte, zählt nicht.
	dungeon._chests.append({"id": 9998, "gold": 1, "rarity": Enums.Rarity.COMMON,
		"pos": Vector2(-3200, -3200)})
	_check(dungeon._treppe_offenes().is_empty(), "eine ungesehene Truhe zählt nicht")
	# Eine gesehene Truhe zählt. Sie liegt abseits: Eine Truhe an der Treppe würde
	# schon die Berührung öffnen.
	var abseits := Vector2(-3000, -3000)
	dungeon._chests.append({"id": 9999, "gold": 1, "rarity": Enums.Rarity.COMMON, "pos": abseits})
	dungeon._explored_cells[dungeon._pos_to_cell(abseits)] = true
	_check(dungeon._treppe_offenes().size() == 1, "eine gesehene Truhe ist offen")
	# Auf der Treppe: Rückfrage statt Abstieg, die Welt steht.
	dungeon.player_pos = stelle
	await _bilder(3)
	_check(dungeon.treppe_offen() and current_scene == dungeon and int(dungeon.floor_index) == ebene,
		"die Treppe fragt nach, der Abstieg wartet")
	if not dungeon.treppe_offen():
		return
	_check(dungeon._held_steht, "solange gefragt wird, steht der Held")
	var zurueck := _knopf(dungeon._treppe_fenster, Loc.pick("Zurück", "Back"))
	_check(zurueck != null and _knopf(dungeon._treppe_fenster, Loc.pick("Hinabsteigen", "Go down")) != null,
		"die Rückfrage bietet „Zurück“ und „Hinabsteigen“")
	dungeon._unhandled_input(_esc())
	await _bilder(2)
	_check(not dungeon.treppe_offen() and current_scene == dungeon and int(dungeon.floor_index) == ebene,
		"Esc nimmt die Frage zurück, der Held bleibt auf der Ebene")
	await _bilder(3)
	_check(not dungeon.treppe_offen(), "auf der Treppe stehend fragt sie nicht noch einmal")
	# Weggehen und wiederkommen: sie fragt neu.
	dungeon.player_pos = spawn
	await _bilder(3)
	dungeon.player_pos = stelle
	await _bilder(3)
	_check(dungeon.treppe_offen(), "nach dem Weggehen fragt die Treppe wieder")
	dungeon._unhandled_input(_esc())
	await _bilder(2)
	dungeon.player_pos = spawn
	await _bilder(3)


## Bosskampf der Ebene bis zur Dungeon-Szene mit dem Abschlussfenster (Rastlager
## oder Ergebnis der Portal-Karte). null, wenn die Kette reißt.
func _boss_bis_rastlager(dungeon: Node) -> Node:
	# Kein Aufstieg im Bosskampf: Der heilte voll und verdeckte, ob das Lager heilt.
	for held: Combatant in dungeon.get_tree().root.get_node(^"GameState").party:
		held.xp = 0
	var kampf: Node = await _kontakt(dungeon, DungeonMap.cell_center_px(dungeon.map.boss_cell))
	_check(kampf != null and kampf.battle.has_boss(), "Boss-Raum: die Kampfszene beginnt mit dem Boss")
	if kampf == null:
		return null
	await _kampf_spielen(kampf, _angriff)
	await _ergebnis_abwarten(kampf)
	_check(kampf.battle.is_over and not kampf.battle._living(kampf.battle.players).is_empty(), "die Party besiegt den Boss")
	_wahl_in_datei = JSON.stringify(SaveManager.lesen(SaveManager.path_for_slot(TEST_SLOT))["daten"].get("boss_wahlen", []))
	if not await _ergebnis_schliessen(kampf, Loc.pick("Weiter", "Continue")):
		_check(false, "Ergebnisfenster des Bosskampfs schließt mit „Weiter“")
		return null
	return await _szene(DUNGEON)


# --- Der Lauf ----------------------------------------------------------------------

func _test_lauf(gs: Node) -> void:
	print("Stadt » Dungeon-Tor » Einstiegsfenster » Dungeon:")
	_check(_portal_ebene >= 0, "ein Lauf mit Portal auf Ebene %d ist gefunden (Seed %d)" % [_portal_ebene + 1, _portal_seed])
	if _portal_ebene < 0:
		return
	change_scene_to_file(STADT)
	var stadt: Node = await _szene(STADT)
	_check(stadt != null, "die Stadt lädt")
	if stadt == null:
		return
	# Vor dem Lauf verwundet: der Start heilt (und nur er).
	gs.party[0].hp = 1
	stadt.held_pos = stadt._kulisse.tuer(&"portal")
	stadt.laufen(Vector2.ZERO, 0.016)
	await _taste(KEY_E)
	_check(stadt.eigenes_fenster_offen() and gs.current_run.is_empty(), "E am Dungeon-Tor öffnet das Einstiegsfenster")
	if not stadt.eigenes_fenster_offen():
		return
	_check(_fokus_text() == Loc.pick("Betreten ab Ebene 1", "Enter from floor 1"), "der Fokus liegt auf „Betreten ab Ebene 1“")
	await _taste(KEY_E)
	var dungeon: Node = await _szene(DUNGEON)
	_check(dungeon != null and gs.eigener_lauf_aktiv() and int(gs.current_run["floor"]) == 0
		and int(dungeon.floor_index) == 0 and int(gs.current_run["card"].haupt_ebene) == 0, "E startet den Lauf auf Ebene 1")
	if dungeon == null:
		return
	# Der Lauf-Seed entscheidet über die Portale; vor Ebene 4 gibt es keine.
	gs.current_run["run_seed"] = _portal_seed
	var karte: DungeonCard = gs.current_run["card"]
	_check(gs.party.all(func(h: Combatant) -> bool: return h.hp == h.max_hp and h.mp == h.max_mp),
		"der Start des Laufs heilt die Party")
	# Ein erbeuteter Tresor-Schlüssel bleibt, auch ohne besiegten Träger.
	_check(not dungeon.hat_schluessel(), "beim Start: kein Tresor-Schlüssel")
	gs.current_run["schluessel"] = [int(dungeon.floor_index)]
	_check(dungeon.hat_schluessel(), "gemerkter Schlüssel der Ebene zählt")
	gs.current_run.erase("schluessel")

	print("Dungeon » Gegnerkontakt » Kampfszene:")
	# Wunden, Leiden und Tränke, mit denen die Party in den Kampf geht.
	var party: Array[Combatant] = gs.party
	party[0].hp = party[0].max_hp / 2
	party[1].add_status(Enums.Status.POISON_DOT, -1, 5)
	party[2].hp = party[2].max_hp * 3 / 5
	party[2].add_status(Enums.Status.BURN, -1, 64)
	party[3].mp = party[3].max_mp / 2
	party[3].add_status(Enums.Status.BLEED, -1, 4)
	var heiltrank: StringName = &"heiltrank"
	var manatrank: StringName = &"manatrank"
	var traenke_1: Array[StringName] = [heiltrank, heiltrank, manatrank]
	var traenke_2: Array[StringName] = [heiltrank]
	party[1].items = traenke_1.duplicate()
	party[2].items = traenke_2.duplicate()
	var vor_kampf := _stand(party)
	_check(not dungeon._enemies.is_empty(), "auf der Ebene stehen Gegner")
	if dungeon._enemies.is_empty():
		return
	var gegner: Dictionary = dungeon._enemies[0]
	var gegner_id: int = dungeon._floor_id(gegner["id"])
	var erwartet_rng := RandomNumberGenerator.new()
	erwartet_rng.seed = EnemyFactory.encounter_seed(karte, 0, int(gegner["id"]))
	var erwartet := EnemyFactory.make_encounter(karte, erwartet_rng, false, 0)
	var kampf: Node = await _kontakt(dungeon, gegner["pos"])
	_check(kampf != null, "Berührung wechselt in die Kampfszene")
	if kampf == null:
		return
	var battle: Battle = kampf.battle
	var namen := func(liste: Array) -> Array:
		return liste.map(func(k: Combatant) -> String: return "%s Lv%d %dHP" % [k.display_name, k.level, k.max_hp])
	_check(gs.pending_battle.is_empty() and int(kampf._dungeon_context.get("enemy_id", -2)) == gegner_id
		and not bool(kampf._dungeon_context.get("is_boss", true)), "die Übergabe nennt den berührten Gegner (kein Boss)")
	_check(namen.call(battle.enemies) == namen.call(erwartet),
		"im Kampf steht die Gruppe dieses Gegners: %s" % [namen.call(battle.enemies)])
	_check(battle.players == party, "es kämpfen die Helden der Party (dieselben Objekte)")
	_check(_stand(party) == vor_kampf, "HP, MP, Brand/Gift/Blutung und Tränke kommen unverändert im Kampf an")

	print("Kampf » Ergebnisfenster » zurück in den Dungeon:")
	var gold_vorher: int = gs.gold
	var beute_vorher: int = gs.inventory.size() + gs.beute_warteliste.size()
	var bilanz_xp_vorher := int(gs.current_run["bilanz"]["xp"])
	# Der zweite Held reicht dem ersten einmal einen Heiltrank aus dem EIGENEN
	# Inventar, die anderen schlagen zu.
	var trank := [false]
	await _kampf_spielen(kampf, func(held: Combatant, kampf_battle: Battle) -> Dictionary:
		if held == party[1] and not trank[0]:
			trank[0] = true
			return {"kind": "item", "def": ConsumableLibrary.get_def(heiltrank), "target": party[0]}
		return _angriff(held, kampf_battle))
	await _ergebnis_abwarten(kampf)
	var sieg := battle.is_over and not battle._living(battle.players).is_empty()
	_check(sieg and _knopf(kampf, Loc.pick("Weiter", "Continue"), true) != null, "Sieg: das Ergebnisfenster zeigt „Weiter“")
	if not sieg:
		return
	var nach_kampf := _stand(party)
	var xp_zeile := _zeilen_zahl(kampf, "XP")
	var gold_zeile := _zeilen_zahl(kampf, "Gold")
	var xp_erhalten := 0
	for i in party.size():
		xp_erhalten += int(nach_kampf[i]["xp"]) - int(vor_kampf[i]["xp"])
	_check(xp_zeile > 0 and xp_erhalten == xp_zeile and int(gs.current_run["bilanz"]["xp"]) - bilanz_xp_vorher == xp_zeile,
		"XP sind angekommen: Fenster +%d, Helden +%d" % [xp_zeile, xp_erhalten])
	_check(gold_zeile > 0 and gs.gold - gold_vorher == gold_zeile,
		"Gold ist angekommen: Fenster +%d, Stand +%d" % [gold_zeile, gs.gold - gold_vorher])
	var beute_bilanz := 0
	for anzahl in (gs.current_run["bilanz"]["items"] as Dictionary).values():
		beute_bilanz += int(anzahl)
	_check(gs.inventory.size() + gs.beute_warteliste.size() - beute_vorher == beute_bilanz,
		"Beute liegt in den Taschen (%d Gegenstände wie in der Bilanz)" % beute_bilanz)
	_check(party.all(func(h: Combatant) -> bool: return h.level == PARTY_LEVEL), "kein Aufstieg (der heilte voll)")
	_check(party[1].items == ([heiltrank, manatrank] as Array[StringName]) and party[2].items == traenke_2,
		"der Heiltrank fehlt im Inventar des Helden, der ihn benutzt hat, die anderen Inventare sind unberührt")
	var heilung: int = ConsumableLibrary.get_def(heiltrank).heal_amount(party[0])
	_check(int(nach_kampf[0]["hp"]) > int(vor_kampf[0]["hp"]) and int(nach_kampf[0]["hp"]) <= int(vor_kampf[0]["hp"]) + heilung,
		"der Trank hat den ersten Helden geheilt (%d » %d HP)" % [vor_kampf[0]["hp"], nach_kampf[0]["hp"]])
	_check(await _ergebnis_schliessen(kampf, Loc.pick("Weiter", "Continue")), "„Weiter“ schließt das Ergebnisfenster")
	dungeon = await _szene(DUNGEON)
	_check(dungeon != null, "nach dem Sieg wieder die Dungeon-Szene")
	if dungeon == null:
		return
	_check(gegner_id in gs.current_run["defeated"]
		and not dungeon._enemies.any(func(e: Dictionary) -> bool: return dungeon._floor_id(e["id"]) == gegner_id),
		"der besiegte Gegner ist weg (und im Lauf als besiegt vermerkt)")
	_check(_stand(party) == nach_kampf, "HP, MP, Leiden und Tränke im Dungeon wie am Kampfende")
	_check(party[0].hp < party[0].max_hp and party[2].hp < party[2].max_hp and party[3].mp < party[3].max_mp,
		"HP und MP sind NICHT aufgefüllt")
	_check(party[1].has_status(Enums.Status.POISON_DOT) and party[3].has_status(Enums.Status.BLEED),
		"Gift und Blutung bestehen nach dem Kampf weiter")

	print("Speichern mitten im Lauf und Laden:")
	_check(not dungeon._chests.is_empty(), "auf der Ebene stehen Truhen")
	if dungeon._chests.is_empty():
		return
	var truhe: Dictionary = dungeon._chests[0]
	var truhen_id: int = dungeon._floor_id(truhe["id"])
	dungeon.player_pos = truhe["pos"]
	await _bilder(3)
	_check(truhen_id in gs.current_run["opened"], "die Truhe ist geöffnet")
	gs.current_run["serie"] = 2
	_check(gs.save_game(), "der Stand wird gespeichert (Slot %d)" % TEST_SLOT)
	var leiden_gespeichert: Array = gs.party.map(_leiden)
	var gespeichert := {"stand": _stand(gs.party, false), "gold": gs.gold, "ebene": int(gs.current_run["floor"]),
		"besiegt": (gs.current_run["defeated"] as Array).duplicate(), "truhen": (gs.current_run["opened"] as Array).duplicate(),
		"serie": gs.serie(), "ort": dungeon.player_pos}
	gs.reset_to_new_game()
	_check(gs.party.is_empty() and gs.current_run.is_empty(), "Neustart im Speicher: kein Lauf, keine Party")
	_check(gs.load_game(), "der gespeicherte Stand lädt")
	change_scene_to_file(HUB)
	dungeon = await _szene(DUNGEON, dungeon)
	_check(dungeon != null, "nach dem Laden führt der Weg zurück in den Dungeon")
	if dungeon == null:
		return
	party = gs.party
	_check(int(dungeon.floor_index) == int(gespeichert["ebene"]) and gs.current_run["card"].seed == karte.seed
		and int(gs.current_run["run_seed"]) == _portal_seed, "dieselbe Welt, dieselbe Ebene, derselbe Lauf-Seed")
	_check(_stand(party, false) == gespeichert["stand"], "HP, MP, XP und Inventare der Helden wie gespeichert")
	_check(party.map(_leiden) == leiden_gespeichert, "Brand, Gift und Blutung wie gespeichert (%s)" % [party.map(_leiden)])
	# Für den Rest des Laufs die Leiden wie vor dem Speichern.
	for i in party.size():
		for status: Enums.Status in leiden_gespeichert[i]:
			if not party[i].has_status(status):
				party[i].add_status(status, -1, int(leiden_gespeichert[i][status]))
	_check(gs.current_run["defeated"] == gespeichert["besiegt"]
		and not dungeon._enemies.any(func(e: Dictionary) -> bool: return dungeon._floor_id(e["id"]) == gegner_id),
		"der besiegte Gegner bleibt weg")
	_check(gs.current_run["opened"] == gespeichert["truhen"]
		and not dungeon._chests.any(func(c: Dictionary) -> bool: return dungeon._floor_id(c["id"]) == truhen_id),
		"die geöffnete Truhe bleibt geöffnet")
	_check(gs.serie() == 2 and gs.gold == int(gespeichert["gold"]), "Serie und Gold wie gespeichert")
	_check((dungeon.player_pos as Vector2).distance_to(gespeichert["ort"]) < 1.0, "der Held steht an derselben Stelle")
	gs.current_run["serie"] = 0

	print("Treppe » nächste Ebene » Boss-Ebene:")
	var vor_treppe := _stand(party)
	await _test_treppe_frage(dungeon)
	dungeon = await _treppe(dungeon)
	_check(_treppe_gefragt, "„Hinabsteigen“ in der Rückfrage führt hinab")
	_check(dungeon != null and int(dungeon.floor_index) == 1 and (gs.current_run["defeated"] as Array).is_empty(),
		"die Treppe führt auf Ebene 2, die Daten der alten Ebene fallen weg")
	if dungeon == null:
		return
	dungeon = await _treppe(dungeon)
	_check(dungeon != null and int(dungeon.floor_index) == 2 and dungeon.map.has_boss and gs.serie() == 0,
		"die dritte Ebene ist die Boss-Ebene; Treppen erhöhen die Serie nicht")
	if dungeon == null:
		return
	_check(_stand(party) == vor_treppe, "Treppen heilen nicht")

	print("Laufen mit Gift: tickt beim Laufen, nicht im Stehen, nie tödlich:")
	var vergifteter: Combatant = party[1]
	for held in party:
		if held != vergifteter:
			held.statuses.clear()
	vergifteter.hp = vergifteter.max_hp / 2
	var hp_start := vergifteter.hp
	await _stehen(3.0 * float(dungeon.DOT_TAKT))
	_check(vergifteter.hp == hp_start and is_zero_approx(float(dungeon._dot_zeit)), "im Stehen tickt nichts")
	var tick := Battle.dot_tick(vergifteter.get_status(Enums.Status.POISON_DOT), vergifteter)
	_check(await _laufen(dungeon, 1) == 1 and tick > 0 and vergifteter.hp == hp_start - tick,
		"beim Laufen kostet das Gift je Tick %d HP (%d » %d)" % [tick, hp_start, vergifteter.hp])
	vergifteter.hp = 2
	_check(await _laufen(dungeon, 3) == 3 and vergifteter.hp == 1 and vergifteter.is_alive()
		and vergifteter.has_status(Enums.Status.POISON_DOT), "drei Ticks bei 2 HP: 1 HP bleibt (nie tödlich), das Gift auch")
	_check(current_scene == dungeon, "beim Laufen auf der Boss-Ebene beginnt kein Kampf")
	vergifteter.hp = vergifteter.max_hp / 2

	print("Boss » Rastlager » „Weiter hinab“:")
	dungeon = await _boss_bis_rastlager(dungeon)
	_check(dungeon != null and dungeon._abschluss != null and bool(gs.current_run["boss_defeated"]),
		"nach dem Bosssieg öffnet im Dungeon das Rastlager")
	if dungeon == null or dungeon._abschluss == null:
		return
	dungeon = await _test_boss_wahl(gs, dungeon)
	if dungeon == null or dungeon._abschluss == null:
		return
	party = gs.party
	vergifteter = party[1]
	_check(gs.tiefste_ebene == 3 and gs.echo_siege(1) == 1 and gs.einstiegs_ebenen() == ([0, 3] as Array[int]),
		"der Einstieg ab Ebene 4 ist gesichert, das Echo des ersten Bosses steigt")
	var lager_zeilen := _zeilen(dungeon._abschluss)
	_check(lager_zeilen.has(Loc.pick("Boss der Ebene 3 besiegt.", "Boss of floor 3 defeated."))
		and lager_zeilen.has(Loc.pick("Neuer tiefster Boss.", "New deepest boss."))
		and lager_zeilen.has(Loc.pick("Einstieg bis Ebene 4 möglich.", "Entry up to floor 4 available.")),
		"das Rastlager nennt Boss, Rekord und neuen Einstieg")
	var im_lager := _stand(party)
	_check(vergifteter.hp < vergifteter.max_hp and vergifteter.has_status(Enums.Status.POISON_DOT)
		and party[0].hp < party[0].max_hp, "das Rastlager heilt nicht")
	var hinab := _knopf(dungeon._abschluss, Loc.pick("Weiter hinab", "Descend further"))
	_check(hinab != null, "das Rastlager bietet „Weiter hinab“")
	if hinab == null:
		return
	hinab.pressed.emit()
	dungeon = await _szene(DUNGEON, dungeon)
	_check(dungeon != null and int(dungeon.floor_index) == 3 and not dungeon.map.has_boss,
		"„Weiter hinab“ führt auf Ebene 4")
	if dungeon == null:
		return
	_check(gs.serie() == 1 and not bool(gs.current_run["boss_defeated"]), "Serie +1")
	_check(_stand(party) == im_lager, "„Weiter hinab“ heilt nicht")

	# Bis zur Ebene mit dem Portal (Ebene 4 oder 5).
	while int(dungeon.floor_index) < _portal_ebene:
		dungeon = await _treppe(dungeon)
		if dungeon == null:
			_check(false, "die Treppe führt zur Ebene mit dem Portal")
			return
	dungeon = await _test_portal_weg(gs, dungeon)
	if dungeon == null:
		return
	party = gs.party

	print("Zweiter Boss » Rastlager » „Zurück in die Stadt“:")
	while dungeon != null and int(dungeon.floor_index) < 5:
		dungeon = await _treppe(dungeon)
	_check(dungeon != null and int(dungeon.floor_index) == 5 and dungeon.map.has_boss, "Ebene 6 ist die nächste Boss-Ebene")
	if dungeon == null:
		return
	dungeon = await _boss_bis_rastlager(dungeon)
	_check(dungeon != null and dungeon._abschluss != null, "Rastlager nach dem zweiten Boss")
	if dungeon == null or dungeon._abschluss == null:
		return
	# Mit vollen Taschen folgt auf die Wahl das Taschen-Fenster; danach reagiert das Rastlager wieder.
	var teil: ItemInstance = gs.boss_wahlen[0]["teil"] if gs.boss_wahlen.size() == 1 else null
	var taschen: Array[ItemInstance] = gs.inventory.duplicate()
	while gs.inventory.size() < gs.TASCHEN_LIMIT:
		gs.inventory.append(ItemLibrary.make_item(&"schwert", 1))
	await _sperre_abwarten(dungeon)
	await _taste(KEY_E)
	_check(teil != null and gs.boss_wahlen.is_empty() and gs.beute_warteliste == ([teil] as Array[ItemInstance]),
		"auch hier eine Wahl: E nimmt das Teil, bei vollen Taschen wartet es")
	var verkaufen := Loc.pick("Gewöhnliche verkaufen", "Sell commons")
	_check(is_instance_valid(dungeon._taschen_fenster) and _fokus_text().begins_with(verkaufen), "das Taschen-Fenster steht da („%s“)" % _fokus_text())
	await _zweiter_druck(dungeon)
	_check(_fokus_text().begins_with(verkaufen), "ein zweiter E-Druck gleich danach drückt darin nichts („%s“)" % _fokus_text())
	await _taste(KEY_S)
	await _taste(KEY_S)
	await _taste(KEY_E)
	await _taste(KEY_E)
	_check(gs.beute_warteliste.is_empty() and not is_instance_valid(dungeon._taschen_fenster), "„Liegen lassen“ schließt es")
	await _zweiter_druck(dungeon)
	if not is_instance_valid(dungeon) or current_scene != dungeon:
		_check(false, "ein zweiter E-Druck nach dem Taschen-Fenster löst im Rastlager nichts aus")
		return
	gs.inventory = taschen
	_check(gs.tiefste_ebene == 6, "der Einstieg ab Ebene 7 ist gesichert")
	# Mit der Tastatur auf „Zurück in die Stadt“ und bestätigen.
	var heim := Loc.pick("Zurück in die Stadt", "Back to town")
	_check(_fokus_text().begins_with(Loc.pick("Weiter hinab", "Descend further")), "der Fokus liegt auf „Weiter hinab“")
	await _taste(KEY_D)
	_check(_fokus_text().begins_with(heim), "D führt zu „Zurück in die Stadt“")
	if not _fokus_text().begins_with(heim):
		return
	await _taste(KEY_E)
	stadt = await _szene(STADT)
	_check(stadt != null and gs.current_run.is_empty() and not gs.eigener_lauf_aktiv(), "der Lauf endet in der Stadt")
	_check(party.all(func(h: Combatant) -> bool: return h.hp == h.max_hp and h.mp == h.max_mp and h.statuses.is_empty()),
		"die Party ist geheilt (HP, MP, keine Leiden)")
	_check(gs.letzter_lauf.get("ausgang") == gs.AUSGANG_SIEG and int(gs.letzter_lauf.get("ebene", 0)) == 6
		and int(gs.letzter_lauf.get("serie", 0)) == 1 and int(gs.letzter_lauf.get("einstieg", 0)) == 1
		and int(gs.letzter_lauf.get("portale", 0)) == 1,
		"letzter Lauf: Einstieg Ebene 1, Boss auf Ebene 6 besiegt, Serie 1, eine Portal-Karte (%s)" % [gs.lauf_zeilen(gs.letzter_lauf)])
	if stadt == null:
		return

	print("Neuer Einstieg am tiefsten Stand:")
	stadt.held_pos = stadt._kulisse.tuer(&"portal")
	stadt.laufen(Vector2.ZERO, 0.016)
	await _taste(KEY_E)
	_check(stadt.eigenes_fenster_offen(), "das Einstiegsfenster öffnet sich")
	if not stadt.eigenes_fenster_offen():
		return
	_check(_zeilen(stadt._fenster).has(Loc.pick("Portal-Karten: 1", "Portal maps: 1")), "der letzte Lauf steht darin, samt Portal-Karte")
	for i in 3:
		await _taste(KEY_A)
	_check(_fokus_text() == Loc.pick("Betreten ab Ebene 1", "Enter from floor 1"), "A geht zurück bis Ebene 1")
	for i in 3:
		await _taste(KEY_D)
	_check(_fokus_text() == Loc.pick("Betreten ab Ebene 7", "Enter from floor 7"), "D geht vor bis zum tiefsten Einstieg (Ebene 7)")
	await _taste(KEY_E)
	dungeon = await _szene(DUNGEON)
	_check(dungeon != null and int(dungeon.floor_index) == 6 and not dungeon.map.has_boss and gs.serie() == 0
		and int(gs.current_run["bilanz"]["kaempfe"]) == 0, "der neue Lauf beginnt auf Ebene 7, Serie und Bilanz von vorn")
	gs.clear_run()


## Wahl beim ersten Sieg über dem Rastlager: gesichert, bevor das Sieg-Fenster zu ist,
## nach dem Laden dieselben Angebote, keine Taste führt daran vorbei.
func _test_boss_wahl(gs: Node, dungeon: Node) -> Node:
	var skript = load("res://scripts/ui/boss_wahl_fenster.gd")
	var fenster = skript.offenes(dungeon)
	_check(fenster != null and gs.boss_wahlen.size() == 1 and int(gs.boss_wahlen[0]["ebene"]) == 2, "darüber steht die Wahl für den Boss der Ebene 3")
	if fenster == null:
		return dungeon
	# Über JSON wie aus der Datei (Zahlen als Kommazahlen).
	var angebote := JSON.stringify(JSON.parse_string(JSON.stringify(BossWahl.liste_schreiben(gs.boss_wahlen))))
	_check(_wahl_in_datei == angebote, "im Spielstand lag sie schon, als das Sieg-Fenster noch offen war")
	await _sperre_abwarten(dungeon)
	for taste in [KEY_ESCAPE, KEY_I, KEY_K, KEY_ESCAPE]:
		await _taste(taste)
	_check(skript.offenes(dungeon) == fenster and current_scene == dungeon and gs.boss_wahlen.size() == 1 and fenster.is_ancestor_of(root.gui_get_focus_owner()),
		"Esc, Inventar- und Werkstatt-Taste führen nicht daran vorbei")
	# Prozess weg, neu geladen: dieselben Angebote.
	gs.reset_to_new_game()
	_check(gs.boss_wahlen.is_empty() and gs.load_game()
		and JSON.stringify(JSON.parse_string(JSON.stringify(BossWahl.liste_schreiben(gs.boss_wahlen)))) == angebote,
		"nach dem Laden dieselben drei Angebote")
	change_scene_to_file(DUNGEON)
	dungeon = await _szene(DUNGEON, dungeon)
	fenster = skript.offenes(dungeon) if dungeon != null else null
	_check(fenster != null and dungeon._abschluss != null, "das Fenster steht wieder über dem Rastlager")
	if fenster == null:
		return dungeon
	# Co-op: Eine Abstimmung der anderen verdeckt die Wahl nur und bleibt bedienbar.
	var ich: String = root.get_node(^"Net").my_hero_name()
	dungeon._abstimmung_anzeigen({"id": 1, "art": "verlassen", "floor": 2, "von": "Lyra", "teilnehmer": ["Lyra", ich], "ja": ["Lyra"]})
	await _bilder(3)
	_check(skript.offenes(dungeon) == null and _fokus_text() == Loc.pick("Bereit", "Ready") and gs.boss_wahlen.size() == 1,
		"eine Abstimmung nimmt den Platz des Fensters, der Fokus liegt auf „Bereit“ („%s“)" % _fokus_text())
	dungeon._abstimmung_ende({"id": 1, "art": "verlassen", "floor": 2, "teilnehmer": ["Lyra", ich], "ok": false, "nein": "Lyra"})
	await _bilder(3)
	fenster = skript.offenes(dungeon)
	_check(fenster != null and fenster.is_ancestor_of(root.gui_get_focus_owner())
		and JSON.stringify(JSON.parse_string(JSON.stringify(BossWahl.liste_schreiben(gs.boss_wahlen)))) == angebote,
		"nach der Abstimmung steht dieselbe Wahl wieder da")
	if fenster == null:
		return dungeon
	await _sperre_abwarten(dungeon)
	var runen: int = gs.material_count(&"rune_selten")
	await _taste(KEY_S)
	await _taste(KEY_E)
	_check(gs.material_count(&"rune_selten") == runen + 1 and gs.boss_wahlen.is_empty() and skript.offenes(dungeon) == null,
		"S und E: eine Rune, das Fenster ist zu")
	_check(current_scene == dungeon and _fokus_text().begins_with(Loc.pick("Zurück in die Stadt", "Back to town")),
		"nach Abstimmung und Wahl liegt der Fokus im Rastlager („%s“)" % _fokus_text())
	var geladen: Node = load("res://autoload/game_state.gd").new()
	_check(geladen.load_game(SaveManager.path_for_slot(TEST_SLOT)) and geladen.boss_wahlen.is_empty()
		and geladen.material_count(&"rune_selten") == runen + 1, "sofort gespeichert: ein Neustart gibt sie nicht noch einmal")
	geladen.free()
	await _zweiter_druck(dungeon)
	var bleibt: bool = is_instance_valid(dungeon) and current_scene == dungeon
	_check(bleibt and _fokus_text().begins_with(Loc.pick("Zurück in die Stadt", "Back to town")),
		"ein zweiter E-Druck gleich danach löst im Rastlager nichts aus, der Fokus bleibt")
	if not bleibt:
		return null
	# Scheitert eine Abstimmung, an der man nicht beteiligt war, bleibt der Fokus stehen.
	var fremd := {"id": 2, "art": "treppe", "floor": 4, "teilnehmer": ["Lyra", "Mika"], "ok": false, "nein": "Mika"}
	_knopf(dungeon._abschluss, Loc.pick("Weiter hinab", "Descend further")).grab_focus()
	dungeon._abstimmung_ende(fremd)
	await _bilder(2)
	_check(_fokus_text().begins_with(Loc.pick("Weiter hinab", "Descend further")),
		"gescheiterte Abstimmung anderer: der Fokus bleibt auf „Weiter hinab“ („%s“)" % _fokus_text())
	root.gui_release_focus()
	dungeon._abstimmung_ende(fremd)
	await _bilder(2)
	_check(_fokus_text().begins_with(Loc.pick("Zurück in die Stadt", "Back to town")), "hat kein Knopf den Fokus, bekommt ihn die Rückkehr")
	return dungeon


## Drückt E, solange die Sperre nach einem eben geschlossenen Fenster gilt (sie wird dafür
## festgehalten, sonst hinge die Prüfung an der Bildrate), und hebt sie danach auf.
func _zweiter_druck(szene: Node) -> void:
	var sperren := szene.get_children().filter(func(k: Node) -> bool: return k is DruckSperre)
	for sperre: DruckSperre in sperren:
		sperre._bis += 60000
	await _taste(KEY_E)
	for sperre: Variant in sperren:
		if is_instance_valid(sperre):
			sperre._bis = 0
	await _bilder(2)


## Wartet die Eingabesperre des offenen Wahl-Fensters ab.
func _sperre_abwarten(szene: Node) -> void:
	var fenster = load("res://scripts/ui/boss_wahl_fenster.gd").offenes(szene)
	while fenster != null and Time.get_ticks_msec() < fenster._gesperrt_bis:
		await process_frame


# --- Portal ------------------------------------------------------------------------

func _portal_event(dungeon: Node) -> Dictionary:
	return _ereignis_der_art(dungeon, DungeonGenerator.EventType.PORTAL)


## Ans Portal treten und warten, bis sein Hinweis in der Meldungszeile steht:
## Steht dort noch „Portal entdeckt.“, zeigt das erste [E] nur den Hinweis.
func _ans_portal(dungeon: Node, event: Dictionary) -> void:
	dungeon._enemies.clear()
	dungeon._gegner_max = 0
	dungeon.player_pos = event["pos"] + Vector2(0, 24)
	Engine.time_scale = TEMPO
	for i in 600:
		await process_frame
		if dungeon._hud.meldung() == dungeon.ereignis_text(event):
			break
	Engine.time_scale = 1.0
	await process_frame


## Mit [E] und der Rückfrage in die Portal-Karte. null, wenn es nicht klappt.
func _portal_hinein(dungeon: Node) -> Node:
	var event := _portal_event(dungeon)
	if event.is_empty():
		return null
	await _ans_portal(dungeon, event)
	await _taste(KEY_E)
	if not dungeon.portal_offen():
		return null
	await _taste(KEY_D)
	if _fokus_text() != Loc.pick("Portal betreten", "Enter the portal"):
		return null
	await _taste(KEY_E)
	return await _szene(DUNGEON, dungeon)


## Der ganze Weg durch ein Portal, mitten im Lauf der Party samt Wunden, Leiden
## und Serie. Gibt die Dungeon-Szene der Haupt-Ebene danach zurück (oder null).
func _test_portal_weg(gs: Node, dungeon: Node) -> Node:
	print("Portal auf Ebene %d: Rückfrage:" % (_portal_ebene + 1))
	var event := _portal_event(dungeon)
	_check(not event.is_empty(), "das Portal steht auf der Ebene")
	if event.is_empty():
		return null
	var portal_id: int = dungeon._floor_id(event["id"])
	gs.party[0].hp = gs.party[0].max_hp / 2
	gs.party[1].add_status(Enums.Status.POISON_DOT, -1, 5)
	await _ans_portal(dungeon, event)
	_check(dungeon._hud.meldung() == dungeon.ereignis_text(event) and dungeon._portal_chip() == Loc.pick("Portal entdeckt", "Portal discovered"),
		"am Portal steht der Hinweis, der Chip meldet es („%s“)" % dungeon._hud.meldung().replace("\n", " | "))
	var stelle: Vector2 = dungeon.player_pos
	var vorher := _stand(gs.party)
	await _taste(KEY_E)
	_check(dungeon.portal_offen() and _fokus_text() == Loc.pick("Zurück (Esc)", "Back (Esc)"),
		"[E] öffnet die Rückfrage, der Fokus liegt auf „Zurück“")
	if not dungeon.portal_offen():
		return null
	var ziel := PortalKarte.fuer_portal(_portal_seed, _portal_ebene)
	var zeilen := _zeilen(dungeon._portal_fenster)
	_check(zeilen.has(CardFactory.karten_kopf(ziel)) and zeilen.has(Loc.pick("Die Party wird nicht geheilt.", "The party is not healed."))
		and zeilen.has(Loc.pick("Rückkehr zu Ebene %d. Eine Niederlage beendet den ganzen Lauf.",
			"Return to floor %d. A defeat ends the whole run.") % (_portal_ebene + 1)),
		"sie nennt die Portal-Karte, dass sie nicht heilt, den Rückweg und was eine Niederlage kostet %s" % [zeilen])
	# Solange sie offen ist, stehen Held und Welt.
	Input.action_press(&"move_right")
	await _bilder(5)
	Input.action_release(&"move_right")
	_check(dungeon.player_pos == stelle, "offene Rückfrage: der Held steht")
	await _taste(KEY_E)
	_check(not dungeon.portal_offen() and current_scene == dungeon and not gs.im_portal(),
		"ein zweites [E] trifft „Zurück“: nichts betreten, das Fenster bleibt zu")
	await _bilder(3)
	await _taste(KEY_E)
	_check(dungeon.portal_offen(), "[E] öffnet sie wieder")
	await _taste(KEY_ESCAPE)
	_check(not dungeon.portal_offen() and not dungeon.verlassen_offen() and current_scene == dungeon,
		"Esc schließt die Rückfrage, ohne nach dem Verlassen zu fragen")

	print("Portal-Karte: betreten, speichern, laden:")
	var haupt_serie: int = gs.serie_gespeichert()
	_check(haupt_serie == 1, "der Haupt-Lauf hat eine Serie (1)")
	var portal: Node = await _portal_hinein(dungeon)
	_check(portal != null and gs.im_portal() and portal.ist_portal_karte() and int(portal.floor_index) == 0,
		"D und [E] betreten die Portal-Karte")
	if portal == null:
		return null
	_check(portal.card.seed == ziel.seed and portal.card.tier == ziel.tier and portal.card.biome == ziel.biome
		and int(portal.card.biome) != HauptDungeon.biom_fuer(_portal_ebene), "es ist die Karte aus der Rückfrage, in fremdem Biom")
	_check(gs.haupt_ebene() == _portal_ebene and gs.serie() == 0 and gs.serie_gespeichert() == haupt_serie,
		"der Haupt-Lauf wartet auf Ebene %d, seine Serie ruht" % (_portal_ebene + 1))
	_check(_stand(gs.party) == vorher, "das Portal heilt nicht")
	_check(portal._ebenen_chip().contains("1/3") and portal._portal_chip().contains(str(_portal_ebene + 1)),
		"die Chips nennen Ebene 1/3 und den Rückweg (%s · %s)" % [portal._ebenen_chip(), portal._portal_chip()])
	_check(not portal._enemies.is_empty(), "die Portal-Karte hat eigene Gegner")
	_check(gs.save_game(), "der Stand wird in der Portal-Karte gespeichert")
	var leiden: Array = gs.party.map(_leiden)
	gs.reset_to_new_game()
	_check(gs.load_game() and gs.im_portal(), "der Stand lädt, die Party ist in der Portal-Karte")
	change_scene_to_file(HUB)
	portal = await _szene(DUNGEON, portal)
	_check(portal != null and portal.ist_portal_karte() and portal.card.seed == ziel.seed and gs.haupt_ebene() == _portal_ebene
		and gs.serie_gespeichert() == haupt_serie and gs.party.map(_leiden) == leiden,
		"nach dem Laden: dieselbe Portal-Karte, der Haupt-Lauf wartet noch")
	if portal == null:
		return null

	print("Portal-Karte: Treppen » Portal-Boss » Ergebnisfenster:")
	for ebene in [1, 2]:
		portal = await _treppe(portal)
		_check(portal != null and int(portal.floor_index) == ebene and gs.im_portal() and portal.ist_portal_karte(),
			"die Treppe führt auf Ebene %d/3 der Portal-Karte" % (ebene + 1))
		if portal == null:
			return null
	_check(portal.map.has_boss and portal._ebenen_chip().contains("3/3"), "die letzte Ebene ist die Boss-Ebene (%s)" % portal._ebenen_chip())
	var bosse_vorher: int = gs.chronik_wert("bosse")
	var echo_vorher: Dictionary = gs.echo.duplicate()
	portal = await _boss_bis_rastlager(portal)
	_check(portal != null and portal._abschluss != null and gs.im_portal(), "nach dem Portal-Boss steht das Ergebnisfenster, noch in der Portal-Karte")
	if portal == null or portal._abschluss == null:
		return null
	_check(gs.tiefste_ebene == 3 and gs.echo == echo_vorher and gs.chronik_wert("bosse") == bosse_vorher + 1,
		"der Portal-Boss zählt in der Chronik, aber nicht für Einstieg und Echo")
	var praemie: Dictionary = gs.portal_praemie(portal.card)
	var gold_vorher: int = gs.gold
	var material_vorher: int = gs.material_count(praemie["material_id"])
	var portale_vorher: int = gs.chronik_wert("portale")
	# Neustart, solange das Ergebnis steht: Es steht wieder da, nichts ist gebucht.
	portal = await _neu_laden(portal)
	_check(portal != null and portal._abschluss != null and gs.gold == gold_vorher and gs.chronik_wert("portale") == portale_vorher,
		"neu geladen: das Ergebnisfenster steht wieder da, die Prämie ist noch nicht gebucht")
	if portal == null or portal._abschluss == null:
		return null
	await _bilder(2)
	zeilen = _zeilen(portal._abschluss)
	_check(zeilen.has(Loc.pick("Portal-Karte abgeschlossen", "Portal map completed"))
		and zeilen.any(func(z: String) -> bool: return z.contains("+%d Gold" % int(praemie["gold"])) or z.contains("+%d gold" % int(praemie["gold"]))),
		"es nennt die Abschlussprämie (+%d Gold)" % int(praemie["gold"]))
	_check(_fokus_text() == Loc.pick("Zurück zu Ebene %d", "Back to floor %d") % (_portal_ebene + 1), "der Fokus liegt auf „Zurück zu Ebene %d“" % (_portal_ebene + 1))
	vorher = _stand(gs.party)
	_check(gs.party[0].hp < gs.party[0].max_hp and gs.party[1].has_status(Enums.Status.POISON_DOT), "der Portal-Boss heilt die Party nicht")

	print("Zurück am Portal-Platz:")
	await _taste(KEY_E)
	dungeon = await _szene(DUNGEON, portal)
	_check(dungeon != null and not gs.im_portal() and not dungeon.ist_portal_karte() and int(dungeon.floor_index) == _portal_ebene,
		"„Zurück“ führt auf Ebene %d des Haupt-Dungeons" % (_portal_ebene + 1))
	if dungeon == null:
		return null
	_check((dungeon.player_pos as Vector2).distance_to(stelle) < 1.0, "der Held steht an der Stelle, von der er das Portal betrat")
	# Ein Gegner steht direkt neben dem Helden: Er greift nicht sofort an.
	_check(not dungeon._enemies.is_empty(), "auf der Haupt-Ebene stehen wieder Gegner")
	if dungeon._enemies.is_empty():
		return null
	var gegner: Dictionary = dungeon._enemies[0]
	var gegner_id: int = dungeon._floor_id(gegner["id"])
	gegner["pos"] = dungeon.player_pos + Vector2(6, 0)
	await _bilder(20)
	_check(current_scene == dungeon and not dungeon._entering_battle, "kein Kampf im Augenblick der Rückkehr, obwohl ein Gegner am Helden steht")
	_check(_stand(gs.party) == vorher, "die Rückkehr heilt nicht")
	_check(gs.gold == gold_vorher + int(praemie["gold"]) and gs.material_count(praemie["material_id"]) == material_vorher + int(praemie["material_menge"])
		and gs.chronik_wert("portale") == portale_vorher + 1 and int(gs.current_run["bilanz"].get("portale", 0)) == 1,
		"die Prämie ist genau einmal gebucht: +%d Gold, +%d %s" % [int(praemie["gold"]), int(praemie["material_menge"]), praemie["material_id"]])
	_check(portal_id in gs.current_run["events_used"] and _portal_event(dungeon).is_empty() and dungeon._portal_chip() == "",
		"das Portal ist verbraucht")
	_check(gs.serie() == haupt_serie, "die Serie des Haupt-Laufs gilt wieder (%d)" % gs.serie())
	# Nach der Ruhe gelten Gegner wieder: Bleibt der Held stehen, beginnt der Kampf.
	Engine.time_scale = TEMPO
	var kampf: Node = null
	for i in 1200:
		if current_scene != dungeon:
			break
		if not dungeon._entering_battle:
			gegner["pos"] = dungeon.player_pos + Vector2(6, 0)
		await process_frame
	Engine.time_scale = 1.0
	kampf = await _szene(KAMPF)
	_check(kampf != null, "nach %.0f Sekunden Ruhe greift derselbe Gegner an" % float(dungeon.PORTAL_RUHE if is_instance_valid(dungeon) else 4.0))
	if kampf == null:
		return null
	await _kampf_spielen(kampf, _angriff)
	await _ergebnis_abwarten(kampf)
	if not await _ergebnis_schliessen(kampf, Loc.pick("Weiter", "Continue")):
		_check(false, "das Ergebnisfenster schließt mit „Weiter“")
		return null
	dungeon = await _szene(DUNGEON)
	_check(dungeon != null and gegner_id in gs.current_run["defeated"] and int(dungeon.floor_index) == _portal_ebene,
		"danach geht der Lauf auf der Haupt-Ebene weiter")
	return dungeon


## Esc in der Portal-Karte: Nur sie endet. Keine Prämie, das Portal ist
## verbraucht, der Lauf geht auf der Haupt-Ebene ohne Heilung weiter.
func _test_portal_verlassen(gs: Node) -> void:
	print("Esc in der Portal-Karte » zurück auf die Haupt-Ebene:")
	gs.party = _party(true)
	var dungeon: Node = await _lauf_starten(gs, _portal_ebene, _portal_seed)
	_check(dungeon != null, "ein neuer Lauf beginnt auf Ebene %d" % (_portal_ebene + 1))
	if dungeon == null:
		return
	gs.party[0].hp = 3
	gs.current_run["serie"] = 2
	var event := _portal_event(dungeon)
	var portal_id: int = dungeon._floor_id(event["id"]) if not event.is_empty() else -1
	var portal: Node = await _portal_hinein(dungeon)
	_check(portal != null and gs.im_portal(), "die Party ist in der Portal-Karte")
	if portal == null:
		gs.clear_run()
		return
	portal._enemies.clear()
	portal._gegner_max = 0
	var gold: int = gs.gold
	var portale: int = gs.chronik_wert("portale")
	await _taste(KEY_ESCAPE)
	_check(portal.verlassen_offen() and _fokus_text() == Loc.pick("Zurück (Esc)", "Back (Esc)"), "Esc fragt nach, Fokus auf „Zurück“")
	if not portal.verlassen_offen():
		gs.clear_run()
		return
	var zeilen := _zeilen(portal._verlassen_fenster)
	_check(zeilen.has(Loc.pick("Portal-Karte verlassen?", "Leave the portal map?"))
		and not "\n".join(zeilen).contains(Loc.pick("Der Lauf endet", "The run ends")), "die Frage gilt nur der Portal-Karte %s" % [zeilen])
	await _taste(KEY_ESCAPE)
	_check(not portal.verlassen_offen() and gs.im_portal() and current_scene == portal, "Esc nimmt sie zurück, die Party bleibt")
	await _taste(KEY_ESCAPE)
	await _taste(KEY_D)
	_check(_fokus_text() == Loc.pick("Portal-Karte verlassen", "Leave the portal map"), "D führt zu „Portal-Karte verlassen“")
	await _taste(KEY_E)
	dungeon = await _szene(DUNGEON, portal)
	_check(dungeon != null and not gs.im_portal() and gs.eigener_lauf_aktiv() and int(dungeon.floor_index) == _portal_ebene,
		"der Lauf geht auf Ebene %d weiter" % (_portal_ebene + 1))
	if dungeon == null:
		return
	_check(gs.gold == gold and gs.chronik_wert("portale") == portale and int(gs.current_run["bilanz"].get("portale", 0)) == 0,
		"keine Prämie, keine abgeschlossene Portal-Karte")
	_check(portal_id in gs.current_run["events_used"] and _portal_event(dungeon).is_empty(), "das Portal ist trotzdem verbraucht")
	_check(gs.party[0].hp == 3 and gs.serie_gespeichert() == 2, "ohne Heilung, die Serie des Haupt-Laufs bleibt")
	await _bilder(3)
	_check(dungeon._hud.meldung() == Loc.pick("Portal-Karte verlassen.", "Portal map left."), "eine Meldung bestätigt es („%s“)" % dungeon._hud.meldung())
	gs.clear_run()


## Tod in der Portal-Karte: Der ganze Lauf endet, nicht nur die Karte.
func _test_portal_niederlage(gs: Node) -> void:
	print("Niederlage in der Portal-Karte » Stadt:")
	gs.party = _party(false)
	var dungeon: Node = await _lauf_starten(gs, _portal_ebene, _portal_seed)
	_check(dungeon != null, "ein neuer Lauf beginnt auf Ebene %d" % (_portal_ebene + 1))
	if dungeon == null:
		return
	var tiefste: int = gs.tiefste_ebene
	var portal: Node = await _portal_hinein(dungeon)
	_check(portal != null and gs.im_portal() and not portal._enemies.is_empty(), "die Party ist in der Portal-Karte")
	if portal == null or portal._enemies.is_empty():
		gs.clear_run()
		return
	var party: Array[Combatant] = gs.party
	for held in party:
		held.stats.agility = 0
		held.hp = 1
	var kampf: Node = await _kontakt(portal, portal._enemies[0]["pos"])
	_check(kampf != null, "Berührung wechselt in die Kampfszene")
	if kampf == null:
		return
	await _kampf_spielen(kampf, func(_held: Combatant, _battle: Battle) -> Dictionary: return {"kind": "focus"})
	await _ergebnis_abwarten(kampf)
	var zeilen := _zeilen(kampf)
	_check(zeilen.has(Loc.pick("Niederlage …", "Defeat …"))
		and zeilen.has(Loc.pick("Die Portal-Karte endet mit dem Lauf.", "The portal map ends with the run."))
		and zeilen.has(Loc.pick("Wiedereinstieg bis Ebene %d.", "Re-entry up to floor %d.") % (tiefste + 1)),
		"das Niederlage-Fenster sagt, dass Lauf und Portal-Karte enden")
	_check(await _ergebnis_schliessen(kampf, Loc.pick("Zurück in die Stadt", "Back to town")), "es schließt mit „Zurück in die Stadt“")
	var stadt: Node = await _szene(STADT)
	_check(stadt != null and gs.current_run.is_empty() and not gs.im_portal(), "der ganze Lauf ist beendet")
	_check(gs.letzter_lauf.get("ausgang") == gs.AUSGANG_NIEDERLAGE and int(gs.letzter_lauf.get("ebene", 0)) == _portal_ebene + 1,
		"letzter Lauf: Niederlage, gemerkt mit der Haupt-Ebene %d" % int(gs.letzter_lauf.get("ebene", 0)))
	_check(gs.tiefste_ebene == tiefste and party.all(func(h: Combatant) -> bool: return h.hp == h.max_hp),
		"die Einstiege bleiben, die Party ist geheilt")


# --- Esc » Verlassen --------------------------------------------------------------

func _test_verlassen(gs: Node) -> void:
	print("Esc » Rückfrage » Dungeon verlassen:")
	gs.party = _party(true)
	var dungeon: Node = await _lauf_starten(gs)
	_check(dungeon != null, "ein neuer Lauf beginnt")
	if dungeon == null:
		return
	var party: Array[Combatant] = gs.party
	party[0].hp = 1
	party[1].add_status(Enums.Status.BLEED, -1, 3)
	dungeon._unhandled_input(_esc())
	await _bilder(2)
	_check(dungeon.verlassen_offen() and gs.eigener_lauf_aktiv() and current_scene == dungeon,
		"Esc öffnet die Rückfrage, der Lauf läuft noch")
	if not dungeon.verlassen_offen():
		return
	var gehen := _knopf(dungeon._verlassen_fenster, Loc.pick("Dungeon verlassen", "Leave the dungeon"))
	_check(gehen != null, "die Rückfrage bietet „Dungeon verlassen“")
	if gehen == null:
		return
	gehen.pressed.emit()
	var stadt: Node = await _szene(STADT)
	_check(stadt != null and gs.current_run.is_empty(), "Verlassen endet in der Stadt, der Lauf ist beendet")
	if stadt == null:
		return
	_check(gs.letzter_lauf.get("ausgang") == gs.AUSGANG_ABBRUCH, "letzter Lauf: Ausgang „beendet“ (abbruch)")
	_check(party[0].hp == party[0].max_hp and party[1].statuses.is_empty(), "die Party ist geheilt")
	# Kein „Dungeon fortsetzen“: kein Lauf, kein solcher Knopf, das Dungeon-Tor
	# führt nicht zurück, sondern zum Einstiegsfenster.
	var fortsetzen := false
	for knoten in stadt.find_children("*", "Button", true, false):
		var text := (knoten as Button).text.to_lower()
		fortsetzen = fortsetzen or text.contains("fortsetzen") or text.contains("continue") or text.contains("resume")
	_check(not gs.eigener_lauf_aktiv() and not fortsetzen, "kein „Dungeon fortsetzen“ in der Stadt")
	stadt.held_pos = stadt._kulisse.tuer(&"portal")
	stadt.laufen(Vector2.ZERO, 0.016)
	await _taste(KEY_E)
	await _bilder(6)
	_check(current_scene == stadt and stadt.eigenes_fenster_offen() and gs.current_run.is_empty(),
		"das Dungeon-Tor zeigt das Einstiegsfenster statt des alten Laufs")


# --- Niederlage -------------------------------------------------------------------

func _test_niederlage(gs: Node) -> void:
	print("Niederlage » Niederlage-Fenster » Stadt:")
	gs.party = _party(false)
	var dungeon: Node = await _lauf_starten(gs)
	_check(dungeon != null and not dungeon._enemies.is_empty(), "ein neuer Lauf beginnt")
	if dungeon == null or dungeon._enemies.is_empty():
		return
	var party: Array[Combatant] = gs.party
	# Chancenlos: 1 HP, langsamer als jeder Gegner, und niemand wehrt sich.
	for held in party:
		held.stats.agility = 0
		held.hp = 1
	var kampf: Node = await _kontakt(dungeon, dungeon._enemies[0]["pos"])
	_check(kampf != null, "Berührung wechselt in die Kampfszene")
	if kampf == null:
		return
	await _kampf_spielen(kampf, func(_held: Combatant, _battle: Battle) -> Dictionary: return {"kind": "focus"})
	await _ergebnis_abwarten(kampf)
	var titel := false
	for knoten in kampf.find_children("*", "Label", true, false):
		titel = titel or ((knoten as Label).text == Loc.pick("Niederlage …", "Defeat …") and (knoten as Label).is_visible_in_tree())
	_check(titel and party.all(func(h: Combatant) -> bool: return not h.is_alive()), "alle gefallen: das Niederlage-Fenster erscheint")
	_check(gs.eigener_lauf_aktiv(), "der Lauf besteht, solange das Fenster offen ist")
	_check(await _ergebnis_schliessen(kampf, Loc.pick("Zurück in die Stadt", "Back to town")),
		"das Fenster schließt mit „Zurück in die Stadt“")
	var stadt: Node = await _szene(STADT)
	_check(stadt != null and gs.current_run.is_empty(), "die Niederlage endet in der Stadt, der Lauf ist beendet")
	_check(gs.letzter_lauf.get("ausgang") == gs.AUSGANG_NIEDERLAGE, "letzter Lauf: Niederlage")
	_check(party.all(func(h: Combatant) -> bool: return h.hp == h.max_hp), "die Party steht geheilt in der Stadt")


# --- Flucht -----------------------------------------------------------------------

func _test_flucht(gs: Node) -> void:
	print("Flucht » zurück im Dungeon:")
	gs.party = _party(true)
	var dungeon: Node = await _lauf_starten(gs)
	_check(dungeon != null and not dungeon._enemies.is_empty(), "ein neuer Lauf beginnt")
	if dungeon == null or dungeon._enemies.is_empty():
		return
	var party: Array[Combatant] = gs.party
	party[0].hp = party[0].max_hp / 2
	var vorher := _stand(party)
	var gegner: Dictionary = dungeon._enemies[0]
	var gegner_id: int = dungeon._floor_id(gegner["id"])
	var kampf: Node = await _kontakt(dungeon, gegner["pos"])
	_check(kampf != null, "Berührung wechselt in die Kampfszene")
	if kampf == null:
		return
	# Jeder Held versucht es (höchstens 95 % je Versuch): Einer kommt durch.
	await _kampf_spielen(kampf, func(_held: Combatant, _battle: Battle) -> Dictionary: return {"kind": "flee"})
	dungeon = await _szene(DUNGEON)
	_check(dungeon != null, "nach der Flucht wieder die Dungeon-Szene")
	if dungeon == null:
		return
	_check(gs.eigener_lauf_aktiv() and not gegner_id in gs.current_run["defeated"]
		and dungeon._enemies.any(func(e: Dictionary) -> bool: return dungeon._floor_id(e["id"]) == gegner_id),
		"der Gegner bleibt stehen (nicht besiegt)")
	var xp_gleich := true
	for i in party.size():
		xp_gleich = xp_gleich and party[i].xp == int(vorher[i]["xp"]) and party[i].level == int(vorher[i]["level"])
	_check(xp_gleich and int(gs.current_run["bilanz"]["xp"]) == 0, "0 XP für die Flucht")
	_check(party[0].hp <= int(vorher[0]["hp"]), "die Flucht heilt nicht")
	await _bilder(5)
	_check(current_scene == dungeon and int(gs.flee_grace_enemy) == gegner_id,
		"Schonfrist: der Gegner greift nicht sofort wieder an")
	gs.clear_run()


# --- Raststätte: brauen im Lauf, speichern, laden ------------------------------------

func _raststaette(dungeon: Node) -> Dictionary:
	for event: Dictionary in dungeon._events:
		if event["type"] == DungeonGenerator.EventType.RASTSTAETTE:
			return event
	return {}


## Erste normale Ebene des Haupt-Dungeons (Index), auf der `art` steht. Die Welt
## ist fest, also immer dieselbe; -1 ohne Fund.
func _ebene_mit_ereignis(art: int) -> int:
	for ebene in 400:
		var karte := HauptDungeon.karte_fuer(ebene)
		if DungeonGenerator.ist_boss_ebene(karte, ebene) or DungeonGenerator.ebenen_art(karte, ebene) != DungeonGenerator.EbenenArt.NORMAL:
			continue
		for event in DungeonGenerator.generate(karte, ebene).events:
			if int(event["type"]) == art:
				return ebene
	return -1


func _ereignis_der_art(dungeon: Node, art: int) -> Dictionary:
	for event: Dictionary in dungeon._events:
		if event["type"] == art:
			return event
	return {}


## Ein Seed, mit dem der Brunnen genau diesen Ausgang würfelt.
func _brunnen_seed(ausgang: StringName) -> int:
	for s in 2000:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		if DungeonEreignisse.brunnen_wurf(rng) == ausgang:
			return s
	return -1


## Erste Ebene des Haupt-Dungeons (Index) dieser Art; -1 ohne Fund.
func _ebene_mit_art(art: int) -> int:
	for ebene in 1000:
		if DungeonGenerator.ebenen_art(HauptDungeon.karte_fuer(ebene), ebene) == art:
			return ebene
	return -1


## Szene neu laden, wie nach jedem Kampf.
func _neu_laden(dungeon: Node) -> Node:
	var alte := dungeon
	change_scene_to_file(DUNGEON)
	return await _szene(DUNGEON, alte)


func _wellen_besiegen(gs: Node, dungeon: Node, welle: int) -> void:
	for gegner: Dictionary in dungeon.map.arena_wellen[welle]:
		gs.current_run["defeated"].append(dungeon._floor_id(int(gegner["id"])))


## Besondere Ebenen in der echten Szene: Arena (drei Wellen, Treppe und
## Beute-Truhe erst nach dem Sieg), Labyrinth (große Truhe), Schatzebene,
## Dunkle Ebene (Stufe +1), jede dort, wo sie im Haupt-Dungeon zuerst vorkommt.
func _test_besondere_ebenen(gs: Node) -> void:
	print("Besondere Ebenen: Arena mit drei Wellen, Labyrinth, Schatzebene, Dunkle Ebene:")
	var Art := DungeonGenerator.EbenenArt
	var ebene := _ebene_mit_art(Art.ARENA)
	_check(ebene >= 0, "im Haupt-Dungeon gibt es eine Arena")
	if ebene < 0:
		return
	gs.party = _party(true)
	var dungeon: Node = await _lauf_starten(gs, ebene)
	_check(dungeon != null, "der Lauf beginnt auf der Arena-Ebene (Ebene %d)" % (ebene + 1))
	if dungeon == null:
		return
	_check(dungeon.map.ebenen_art == Art.ARENA and dungeon._enemies.size() == EbenenArten.WELLEN_GRUPPEN[0],
		"Welle 1: %d Gruppen stehen in der Halle" % EbenenArten.WELLEN_GRUPPEN[0])
	_check(dungeon.map.stairs_cell.x < 0 and dungeon._chests.is_empty(), "vor dem Sieg: keine Treppe, keine Truhe")
	_check(dungeon._ebenen_chip().contains("Arena") and dungeon._ebenen_chip().contains("1/3"), "der Chip nennt die Welle (%s)" % dungeon._ebenen_chip())
	# Auf dem (verborgenen) Treppenfeld passiert nichts.
	dungeon.player_pos = DungeonMap.cell_center_px(dungeon.map.arena_treppe)
	await _bilder(5)
	_check(int(gs.current_run["floor"]) == ebene, "auf dem verborgenen Treppenfeld geht es nicht hinab")
	for welle in 2:
		_wellen_besiegen(gs, dungeon, welle)
		dungeon = await _neu_laden(dungeon)
		_check(dungeon != null, "nach Welle %d lädt die Szene neu" % (welle + 1))
		if dungeon == null:
			gs.clear_run()
			return
		_check(dungeon._enemies.size() == EbenenArten.WELLEN_GRUPPEN[welle + 1]
			and dungeon.map.stairs_cell.x < 0 and dungeon._chests.is_empty(),
			"Welle %d: %d Gruppen, Treppe und Truhe fehlen noch" % [welle + 2, EbenenArten.WELLEN_GRUPPEN[welle + 1]])
		_check(dungeon._ebenen_chip().contains("%d/3" % (welle + 2)), "der Chip nennt Welle %d" % (welle + 2))
	_wellen_besiegen(gs, dungeon, 2)
	dungeon = await _neu_laden(dungeon)
	_check(dungeon != null, "nach Welle 3 lädt die Szene neu")
	if dungeon == null:
		gs.clear_run()
		return
	_check(dungeon._enemies.is_empty() and dungeon.map.stairs_cell == dungeon.map.arena_treppe and dungeon._chests.size() == 1,
		"alle Wellen besiegt: keine Gegner, die Treppe ist da, die Beute-Truhe steht bereit")
	_check(dungeon._ebenen_chip().contains(Loc.pick("geschafft", "cleared")), "der Chip meldet: geschafft")
	_check(int(gs.current_run["floor"]) == ebene and dungeon._treppe_nah,
		"der Held steht beim Laden auf der neuen Treppe und steigt nicht von selbst hinab")
	dungeon._enemies.clear()
	dungeon._gegner_max = 5
	dungeon._nachschub_timer = 0.0
	await _bilder(30)
	_check(dungeon._enemies.is_empty(), "in der Arena rückt kein Nachschub nach")
	# Beute-Truhe öffnen: mindestens episch, Gold, dann ist sie weg und bleibt weg.
	var truhe: Dictionary = dungeon._chests[0]
	var gold_vorher: int = gs.gold
	var items_vorher: int = gs.inventory.size() + gs.beute_warteliste.size()
	# Ab Stufe 3 ist jede 20. Truhe ein Mimic (Zufall ohne Seed): dann begänne
	# hier ein Kampf. Für diesen Kontakt zählt die Karte als Stufe 2.
	var echte_karte: DungeonCard = dungeon.card
	dungeon.card = echte_karte.duplicate()
	dungeon.card.tier = Sonderregeln.MIMIC_AB_STUFE - 1
	dungeon.player_pos = truhe["pos"]
	await _bilder(3)
	dungeon.card = echte_karte
	_check(dungeon._chests.is_empty() and gs.gold > gold_vorher and gs.inventory.size() + gs.beute_warteliste.size() > items_vorher,
		"die Beute-Truhe gibt Gold und einen Gegenstand")
	dungeon = await _neu_laden(dungeon)
	_check(dungeon != null, "nach dem Öffnen lädt die Szene neu")
	if dungeon != null:
		_check(dungeon._chests.is_empty(), "nach dem Neuladen: die Truhe bleibt weg (offen: %s, Truhen: %s)"
			% [gs.current_run["opened"], dungeon._chests.map(func(c: Dictionary) -> int: return int(c["id"]))])
		_check(dungeon.map.stairs_cell == dungeon.map.arena_treppe, "nach dem Neuladen: die Treppe bleibt")
	if dungeon == null:
		gs.clear_run()
		return
	# Treppe: weiter zur nächsten Ebene.
	dungeon.player_pos = DungeonMap.cell_center_px(dungeon.map.arena_treppe)
	dungeon = await _szene(DUNGEON, dungeon)
	_check(dungeon != null and int(gs.current_run["floor"]) == ebene + 1, "die Treppe führt hinab (Ebene %d)" % (ebene + 2))
	gs.clear_run()

	# Labyrinth: die große Truhe steht auf der Ebene.
	ebene = _ebene_mit_art(Art.LABYRINTH)
	_check(ebene >= 0, "im Haupt-Dungeon gibt es eine Ebene mit Labyrinth")
	if ebene >= 0:
		dungeon = await _lauf_starten(gs, ebene)
		_check(dungeon != null and dungeon.map.ebenen_art == Art.LABYRINTH and dungeon._ebenen_chip().contains("Labyrinth"),
			"Labyrinth lädt, der Chip nennt es")
		if dungeon != null:
			var grosse := 0
			for t: Dictionary in dungeon._chests:
				if int(t["rarity"]) >= int(Enums.Rarity.RARE):
					grosse += 1
			_check(grosse >= 1, "im Labyrinth wartet eine große Truhe (mindestens Selten)")
		gs.clear_run()

	# Schatzebene: viele Truhen.
	ebene = _ebene_mit_art(Art.SCHATZ)
	_check(ebene >= 0, "im Haupt-Dungeon gibt es eine Ebene voller Schätze")
	if ebene >= 0:
		dungeon = await _lauf_starten(gs, ebene)
		_check(dungeon != null and dungeon.map.ebenen_art == Art.SCHATZ and dungeon._chests.size() >= 6
			and dungeon._ebenen_chip().contains(Loc.pick("Schatzebene", "Treasure floor")),
			"Schatzebene lädt: viele Truhen (%d), der Chip nennt sie" % (dungeon._chests.size() if dungeon != null else 0))
		gs.clear_run()

	# Dunkle Ebene: Gegner eine Stufe höher als die Ebene davor.
	ebene = _ebene_mit_art(Art.DUNKEL)
	_check(ebene >= 0, "im Haupt-Dungeon gibt es eine Ebene ohne Licht")
	if ebene >= 0:
		dungeon = await _lauf_starten(gs, ebene)
		_check(dungeon != null and dungeon.map.ebenen_art == Art.DUNKEL
			and dungeon._stufe() == HauptDungeon.stufe(ebene) + 1,
			"Dunkle Ebene lädt, Gegnerstufe %d (+1)" % (dungeon._stufe() if dungeon != null else 0))
		gs.clear_run()


## Bewachte Truhe in der echten Szene: [E] startet den Wächterkampf, nach dem
## Sieg öffnet sich die Truhe von selbst (Gold, Gegenstand ab Selten, Materialien),
## das Ereignis ist verbraucht und bleibt es nach Speichern und Laden.
func _test_bewachte_truhe(gs: Node) -> void:
	print("Bewachte Truhe: Wächterkampf, Öffnen, Speichern und Laden:")
	var ebene := _ebene_mit_ereignis(DungeonGenerator.EventType.WAECHTER_TRUHE)
	_check(ebene >= 0, "im Haupt-Dungeon gibt es eine Ebene mit bewachter Truhe (Ebene %d)" % (ebene + 1))
	if ebene < 0:
		return
	gs.party = _party(true)
	var dungeon: Node = await _lauf_starten(gs, ebene)
	_check(dungeon != null, "ein neuer Lauf beginnt")
	if dungeon == null:
		return
	var event := _ereignis_der_art(dungeon, DungeonGenerator.EventType.WAECHTER_TRUHE)
	_check(not event.is_empty(), "die bewachte Truhe steht auf der Ebene")
	if event.is_empty():
		gs.clear_run()
		return
	_ebene_raeumen(gs, dungeon)  # eine Gruppe steht 30 Punkte neben der Truhe
	var id: int = dungeon._floor_id(event["id"])
	var wachen_id: int = dungeon._waechter_id(event)
	var stufe := int(dungeon._stufe())
	dungeon._zufall_seed = 4242
	dungeon.player_pos = event["pos"] + Vector2(0, 24)
	await _bilder(3)
	_check(not dungeon._ereignis_nah.is_empty() and dungeon._ereignis_nah["type"] == DungeonGenerator.EventType.WAECHTER_TRUHE,
		"in der Nähe zeigt sich die Truhe als bedienbares Ereignis")
	var gold_vorher: int = gs.gold
	var beute_vorher: int = gs.inventory.size() + gs.beute_warteliste.size()
	dungeon.ereignis_benutzen()
	var kampf: Node = await _szene(KAMPF)
	_check(kampf != null, "[E] vor der verschlossenen Truhe startet den Wächterkampf")
	if kampf == null:
		gs.clear_run()
		return
	_check(int(kampf._dungeon_context.get("enemy_id", -2)) == wachen_id and not bool(kampf._dungeon_context.get("is_boss", true)),
		"der Kampf läuft gegen die Wächter dieser Truhe (kein Boss)")
	_check(id not in gs.current_run["events_used"], "vor dem Sieg ist die Truhe noch nicht verbraucht")
	await _kampf_spielen(kampf, _angriff)
	await _ergebnis_abwarten(kampf)
	var sieg: bool = kampf.battle.is_over and not kampf.battle._living(kampf.battle.players).is_empty()
	_check(sieg, "die Party besiegt die Wächter")
	if not sieg:
		gs.clear_run()
		return
	var kampf_gold: int = gs.gold - gold_vorher
	var selten_vorher := _seltene_in_bilanz(gs)
	_check(await _ergebnis_schliessen(kampf, Loc.pick("Weiter", "Continue")), "„Weiter“ schließt das Ergebnisfenster")
	dungeon = await _szene(DUNGEON)
	_check(dungeon != null, "nach dem Sieg wieder die Dungeon-Szene")
	if dungeon == null:
		return
	await _bilder(3)
	_check(wachen_id in gs.current_run["defeated"], "die Wächter sind als besiegt vermerkt")
	_check(id in gs.current_run["events_used"] and _ereignis_der_art(dungeon, DungeonGenerator.EventType.WAECHTER_TRUHE).is_empty(),
		"die Truhe hat sich geöffnet: Ereignis verbraucht, Figur weg")
	var truhe_gold: int = gs.gold - gold_vorher - kampf_gold
	_check(truhe_gold >= DungeonEreignisse.truhe_gold(stufe, _rng_mit(0)) / 2 and truhe_gold > 0,
		"die Truhe hat Gold gegeben (+%d)" % truhe_gold)
	_check(_seltene_in_bilanz(gs) - selten_vorher >= 1,
		"die Truhe hat einen Gegenstand ab Selten gegeben (%s)" % [gs.current_run["bilanz"]["items"]])
	_check(gs.inventory.size() + gs.beute_warteliste.size() > beute_vorher, "der Gegenstand liegt in den Taschen")
	# Speichern und Laden: die Truhe öffnet sich nicht noch einmal.
	var gold_nach: int = gs.gold
	_check(gs.save_game(), "der Stand wird gespeichert")
	gs.reset_to_new_game()
	_check(gs.load_game(), "der Stand lädt")
	change_scene_to_file(HUB)
	dungeon = await _szene(DUNGEON, dungeon)
	_check(dungeon != null, "nach dem Laden führt der Weg zurück in den Dungeon")
	if dungeon == null:
		return
	await _bilder(3)
	_check(_ereignis_der_art(dungeon, DungeonGenerator.EventType.WAECHTER_TRUHE).is_empty() and gs.gold == gold_nach,
		"nach dem Laden bleibt die Truhe weg, das Gold ändert sich nicht")
	gs.clear_run()


## Anzahl der Gegenstände ab Selten in der Bilanz des Laufs.
func _seltene_in_bilanz(gs: Node) -> int:
	var summe := 0
	var items: Dictionary = gs.current_run["bilanz"]["items"]
	for seltenheit in items:
		if int(seltenheit) >= int(Enums.Rarity.RARE):
			summe += int(items[seltenheit])
	return summe


func _rng_mit(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## Wunschbrunnen in der echten Szene: Rückfrage mit Preis, Esc und „Zurück“
## ändern nichts, zu wenig Gold verbraucht die Münze nicht, und jeder der vier
## Ausgänge (nichts, Segen, Tränke, Fund) wirkt wie beschrieben.
func _test_wunschbrunnen(gs: Node) -> void:
	print("Wunschbrunnen: Rückfrage, Münzwurf und alle vier Ausgänge:")
	var ebene := _ebene_mit_ereignis(DungeonGenerator.EventType.BRUNNEN)
	_check(ebene >= 0, "im Haupt-Dungeon gibt es eine Ebene mit Wunschbrunnen (Ebene %d)" % (ebene + 1))
	if ebene < 0:
		return
	gs.party = _party(true)
	var dungeon: Node = await _lauf_starten(gs, ebene)
	_check(dungeon != null, "ein neuer Lauf beginnt")
	if dungeon == null:
		return
	var event := _ereignis_der_art(dungeon, DungeonGenerator.EventType.BRUNNEN)
	_check(not event.is_empty(), "der Brunnen steht auf der Ebene")
	if event.is_empty():
		gs.clear_run()
		return
	dungeon._enemies.clear()
	dungeon._gegner_max = 0
	var preis := DungeonEreignisse.brunnen_preis(int(dungeon._stufe()))
	var id: int = dungeon._floor_id(event["id"])
	dungeon.player_pos = event["pos"] + Vector2(0, 24)
	await _bilder(3)
	_check(not dungeon._ereignis_nah.is_empty() and dungeon._ereignis_nah["type"] == DungeonGenerator.EventType.BRUNNEN,
		"in der Nähe zeigt sich der Brunnen als bedienbares Ereignis")

	# Zu wenig Gold: nichts verbraucht.
	gs.gold = preis - 1
	dungeon.ereignis_benutzen()
	await _bilder(3)
	_check(dungeon.brunnen_offen(), "[E] öffnet die Rückfrage")
	var fokus := root.gui_get_focus_owner()
	_check(fokus is Button and (fokus as Button).text.begins_with(Loc.pick("Zurück", "Back")),
		"der Fokus liegt auf „Zurück“ (versehentliches [E] wirft nichts)")
	var werfen := _knopf(dungeon, Loc.pick("Münze werfen", "Throw a coin"))
	_check(werfen != null and werfen.text.contains(Loc.ganzzahl(preis)), "der Knopf nennt den Preis (%d Gold)" % preis)
	if werfen != null:
		werfen.pressed.emit()
	await _bilder(3)
	_check(not dungeon.brunnen_offen() and gs.gold == preis - 1 and id not in gs.current_run["events_used"],
		"zu wenig Gold: die Münze bleibt, der Brunnen auch")

	# Esc schließt ohne Wurf; der Held steht, solange das Fenster offen ist.
	gs.gold = preis + 500
	dungeon.ereignis_benutzen()
	await _bilder(3)
	_check(dungeon.brunnen_offen(), "die Rückfrage öffnet sich wieder")
	dungeon._unhandled_input(_esc())
	await _bilder(3)
	_check(not dungeon.brunnen_offen() and not dungeon.verlassen_offen() and gs.gold == preis + 500
		and id not in gs.current_run["events_used"], "Esc schließt die Rückfrage: nichts geworfen, kein Verlassen-Fenster")

	# Die vier Ausgänge: je ein fester Zufall, jedes Mal ein frischer Brunnen.
	var ausgaenge: Array[StringName] = [DungeonEreignisse.BRUNNEN_NICHTS, DungeonEreignisse.BRUNNEN_SEGEN,
		DungeonEreignisse.BRUNNEN_TRAENKE_WURF, DungeonEreignisse.BRUNNEN_FUND]
	for ausgang in ausgaenge:
		var s := _brunnen_seed(ausgang)
		_check(s >= 0, "Seed für den Ausgang „%s“ gefunden" % ausgang)
		if s < 0:
			continue
		if _ereignis_der_art(dungeon, DungeonGenerator.EventType.BRUNNEN).is_empty():
			dungeon._events.append(event.duplicate())
			gs.current_run["events_used"].erase(id)
		gs.current_run.erase("blessing")
		gs.consumables.clear()
		gs.gold = preis + 500
		var gold_vorher: int = gs.gold
		var taschen_vorher: int = gs.inventory.size() + gs.beute_warteliste.size()
		dungeon._zufall_seed = s
		dungeon._ereignis_nah = event
		dungeon.ereignis_benutzen()
		await _bilder(3)
		_check(dungeon.brunnen_offen(), "%s: Rückfrage offen" % ausgang)
		var wurf := _knopf(dungeon, Loc.pick("Münze werfen", "Throw a coin"))
		if wurf == null:
			continue
		wurf.pressed.emit()
		await _bilder(3)
		_check(not dungeon.brunnen_offen() and gs.gold == gold_vorher - preis, "%s: genau der Preis (%d) ist weg" % [ausgang, preis])
		_check(id in gs.current_run["events_used"] and _ereignis_der_art(dungeon, DungeonGenerator.EventType.BRUNNEN).is_empty(),
			"%s: der Brunnen ist verbraucht" % ausgang)
		var tranksumme := 0
		for anzahl in gs.consumables.values():
			tranksumme += int(anzahl)
		var taschen_nachher: int = gs.inventory.size() + gs.beute_warteliste.size()
		match ausgang:
			DungeonEreignisse.BRUNNEN_NICHTS:
				_check(not gs.current_run.has("blessing") and tranksumme == 0 and taschen_nachher == taschen_vorher,
					"nichts: kein Segen, keine Tränke, kein Gegenstand")
			DungeonEreignisse.BRUNNEN_SEGEN:
				_check(gs.current_run.get("blessing", &"") in [&"segen_kraft", &"segen_schutz"] and tranksumme == 0
					and taschen_nachher == taschen_vorher, "Segen: ein Schrein-Segen liegt auf der Party")
			DungeonEreignisse.BRUNNEN_TRAENKE_WURF:
				_check(tranksumme == DungeonEreignisse.BRUNNEN_TRAENKE and not gs.current_run.has("blessing")
					and taschen_nachher == taschen_vorher, "Tränke: %d Tränke einer Sorte im Vorrat" % DungeonEreignisse.BRUNNEN_TRAENKE)
			DungeonEreignisse.BRUNNEN_FUND:
				_check(taschen_nachher == taschen_vorher + 1 and tranksumme == 0 and not gs.current_run.has("blessing"),
					"Fund: ein Gegenstand liegt in den Taschen")
	gs.clear_run()


## An der Raststätte der echten Ebene brauen (über die Knöpfe des Fensters),
## dann Spiel neu laden: Trank, Materialien und die Raststätte sind noch da,
## HP und MP hat sie nicht angefasst, der Vorrat bleibt, wie er war.
func _test_raststaette(gs: Node) -> void:
	print("Raststätte: brauen im Lauf, Speichern und Laden:")
	gs.party = _party(true)
	var ebene := _ebene_mit_ereignis(DungeonGenerator.EventType.RASTSTAETTE)
	_check(ebene >= 0, "im Haupt-Dungeon gibt es eine Raststätte (Ebene %d)" % (ebene + 1))
	if ebene < 0:
		return
	var dungeon: Node = await _lauf_starten(gs, ebene)
	_check(dungeon != null, "ein neuer Lauf beginnt")
	if dungeon == null:
		return
	var party: Array[Combatant] = gs.party
	var rast := _raststaette(dungeon)
	_check(not rast.is_empty(), "die Raststätte steht auf der Ebene")
	if rast.is_empty():
		gs.clear_run()
		return
	dungeon._enemies.clear()
	dungeon._gegner_max = 0
	# Zwei [E]-Ereignisse in Reichweite: das nähere gilt, egal in welcher Reihenfolge.
	var alle_ereignisse: Array = dungeon._events.duplicate()
	var schrein := {"id": 990, "type": DungeonGenerator.EventType.SHRINE_HEAL, "pos": rast["pos"] + Vector2(56, 0)}
	for reihe: Array in [[rast, schrein], [schrein, rast]]:
		dungeon._events.assign(reihe)
		for lage: Array in [[20.0, rast, "Raststätte"], [40.0, schrein, "Schrein"]]:
			dungeon.player_pos = rast["pos"] + Vector2(lage[0], 0)
			await _bilder(2)
			_check(dungeon._ereignis_nah == lage[1],
				"zwei Ereignisse in Reichweite (%s zuerst): %s ist näher und gilt" % ["Raststätte" if reihe[0] == rast else "Schrein", lage[2]])
	# Eine Meldung wird nicht vom Hinweis eines Ereignisses daneben verdrängt; der
	# Hinweis folgt, sobald sie abgelaufen ist. Ein Hinweis ersetzt den anderen sofort.
	dungeon._events.assign([rast])
	dungeon.player_pos = rast["pos"] + Vector2(96, 0)
	await _bilder(2)
	dungeon._show_message("Probe-Meldung")
	dungeon.player_pos = rast["pos"] + Vector2(20, 0)
	await _bilder(2)
	_check(dungeon._hud.meldung() == "Probe-Meldung", "eine Meldung bleibt neben einem Ereignis stehen")
	await create_timer(2.8).timeout
	await _bilder(2)
	_check(dungeon._hud.meldung() == dungeon.ereignis_text(rast), "danach erscheint der Hinweis")
	dungeon._events.assign([rast, schrein])
	dungeon.player_pos = rast["pos"] + Vector2(40, 0)
	await _bilder(2)
	_check(dungeon._hud.meldung() == dungeon.ereignis_text(schrein), "ein Hinweis ersetzt den anderen sofort")
	# Der Ablauf einer älteren, gleichlautenden Meldung löscht die neue nicht.
	dungeon._show_message("Zweimal")
	await create_timer(1.5).timeout
	dungeon._show_message("Zweimal")
	await create_timer(1.3).timeout
	_check(dungeon._hud.meldung() == "Zweimal", "die wiederholte Meldung steht ihre volle Zeit")
	# Steht der Hinweis noch aus, zeigt [E] ihn erst; der nächste Druck handelt.
	var druck := InputMap.action_get_events(&"interact")[0].duplicate() as InputEventKey
	druck.pressed = true
	var rast_fenster = load("res://scripts/ui/raststaette_fenster.gd")
	dungeon._events.assign([rast])
	dungeon.player_pos = rast["pos"] + Vector2(96, 0)
	await _bilder(2)
	dungeon._show_message("Probe-Meldung")
	dungeon.player_pos = rast["pos"] + Vector2(20, 0)
	await _bilder(2)
	dungeon._unhandled_input(druck)
	await _bilder(2)
	_check(dungeon._hud.meldung() == dungeon.ereignis_text(rast) and not rast_fenster.ist_offen(dungeon._raststaette_fenster),
		"[E] vor dem Hinweis zeigt ihn erst")
	dungeon._unhandled_input(druck)
	await _bilder(3)
	_check(rast_fenster.ist_offen(dungeon._raststaette_fenster), "das nächste [E] benutzt das Ereignis")
	rast_fenster.schliessen(dungeon._raststaette_fenster)
	await _bilder(2)
	# Ein ausstehender Hinweis läuft nicht hinter einem offenen Fenster ab.
	dungeon.player_pos = rast["pos"] + Vector2(96, 0)
	await _bilder(2)
	dungeon._show_message("Probe-Meldung")
	dungeon.player_pos = rast["pos"] + Vector2(20, 0)
	await _bilder(2)
	dungeon._verlassen_fragen()
	await create_timer(2.8).timeout
	_check(dungeon._hud.meldung() == "", "hinter dem Fenster wird kein Hinweis verbraucht")
	dungeon._unhandled_input(_esc())
	await _bilder(3)
	_check(dungeon._hud.meldung() == dungeon.ereignis_text(rast), "der Hinweis folgt nach dem Schließen des Fensters")
	dungeon._events.assign(alle_ereignisse)
	gs.materials.clear()
	gs.add_material(&"manabluete", 5)
	gs.add_consumable(&"manatrank", 2)
	party[0].items.clear()
	party[0].hp = maxi(1, party[0].max_hp / 2)
	party[0].mp = party[0].max_mp / 3
	party[1].items.assign([&"heiltrank", &"gegengift"])
	var werte := [party[0].hp, party[0].mp]
	dungeon.player_pos = rast["pos"] + Vector2(0, 24)
	await _bilder(3)
	dungeon.ereignis_benutzen()
	await _bilder(3)
	# Das Fenster-Skript hängt an Autoloads: erst zur Laufzeit laden.
	var rf = load("res://scripts/ui/raststaette_fenster.gd")
	var fenster: CanvasLayer = dungeon._raststaette_fenster
	_check(rf.ist_offen(fenster), "[E] an der Raststätte öffnet ihr Fenster")
	if not rf.ist_offen(fenster):
		gs.clear_run()
		return
	var fokus := root.gui_get_focus_owner()
	_check(fokus is Button and String(fokus.get_meta(&"rast_knopf", "")) == "rezept:manatrank",
		"der Fokus liegt auf dem ersten Rezept, das geht (Manatrank)")
	(fokus as Button).pressed.emit()
	await _bilder(3)
	(root.gui_get_focus_owner() as Button).pressed.emit()
	await _bilder(3)
	_check(party[0].items == ([&"manatrank", &"manatrank"] as Array[StringName]) and gs.material_count(&"manabluete") == 1,
		"zweimal gebraut: 2 Manatränke beim ersten Helden, 4 Manablüten verbraucht")
	_check(gs.consumable_count(&"manatrank") == 2, "der Vorrat ist unberührt")
	_check(party[0].hp == int(werte[0]) and party[0].mp == int(werte[1]), "die Raststätte heilt nicht und füllt kein Mana")
	# Umpacken über den zweiten Reiter: Heiltrank von Held 2 zu Held 1.
	rf.funktion_waehlen(fenster, &"umpacken")
	await _bilder(3)
	for knoten in fenster.find_children("*", "Button", true, false):
		if String(knoten.get_meta(&"rast_knopf", "")) == "trank:1:heiltrank" and not knoten.is_queued_for_deletion():
			(knoten as Button).pressed.emit()
	await _bilder(3)
	fokus = root.gui_get_focus_owner()
	_check(fokus is Button and String(fokus.get_meta(&"rast_knopf", "")) == "geben:0", "Trank gewählt: Fokus auf „Hierher“ beim ersten Helden")
	if fokus is Button:
		(fokus as Button).pressed.emit()
	await _bilder(3)
	_check(party[0].items == ([&"manatrank", &"manatrank", &"heiltrank"] as Array[StringName])
		and party[1].items == ([&"gegengift"] as Array[StringName]), "umgepackt: der Heiltrank liegt beim ersten Helden")
	dungeon._unhandled_input(_esc())
	await _bilder(3)
	_check(not rf.ist_offen(dungeon._raststaette_fenster) and not dungeon.verlassen_offen()
		and not _raststaette(dungeon).is_empty(), "Esc schließt das Fenster, die Raststätte bleibt")
	# Das Fenster hat nach jedem Schritt gespeichert: neu laden wie nach einem Neustart.
	var gespeichert := _stand(party, false)
	gs.reset_to_new_game()
	_check(gs.load_game(), "der Stand lädt")
	change_scene_to_file(HUB)
	dungeon = await _szene(DUNGEON, dungeon)
	_check(dungeon != null, "nach dem Laden führt der Weg zurück in den Dungeon")
	if dungeon != null:
		_check(_stand(gs.party, false) == gespeichert and gs.material_count(&"manabluete") == 1
			and gs.consumable_count(&"manatrank") == 2,
			"nach dem Laden: gebraute und umgepackte Tränke, Materialien und Vorrat wie zuvor")
		var wieder := _raststaette(dungeon)
		_check(not wieder.is_empty() and wieder["pos"] == rast["pos"], "die Raststätte steht nach dem Laden am selben Ort")
	gs.clear_run()


# --- Verschleiß-Messung: Nachbauten gegen das Spiel -----------------------------------

## balance_sim.gd rechnet ohne Szenen und Autoloads und baut deshalb vier
## Regeln der Dungeon-Szene und des GameState nach. Hier stehen beide
## nebeneinander: Weicht das Spiel ab, fällt es auf.
func _test_sim_nachbauten(gs: Node) -> void:
	print("Verschleiß-Messung: Nachbauten wie im Spiel:")
	var sim: GDScript = load("res://scripts/dev/balance_sim.gd")
	gs.party = _party(false)
	var dungeon: Node = await _lauf_starten(gs)
	_check(dungeon != null, "ein neuer Lauf beginnt")
	if dungeon == null:
		return
	var party: Array[Combatant] = gs.party
	_check(is_equal_approx(float(sim.LAUF_TEMPO), float(dungeon.SPEED)) and is_equal_approx(float(sim.DOT_TAKT), float(dungeon.DOT_TAKT))
		and is_equal_approx(float(sim.SOFORTSIEG_ANTEIL), float(dungeon.SOFORTSIEG_ANTEIL)),
		"Lauftempo, Tick-Takt und Sofortsieg-Anteil stimmen überein")
	var gleich := true
	for level in range(1, 16):
		for held in party:
			held.level = level
		gleich = gleich and bool(sim.ueberlegen(party, dungeon._stufe())) == bool(dungeon._ueberlegen())
		for stufe in range(1, 16):
			gleich = gleich and bool(sim.serien_boss_zaehlt(party, stufe)) == bool(gs.serien_boss_zaehlt(party, stufe))
	_check(gleich, "„weit überlegen“ und „Boss zählt für die Serie“ entscheiden gleich (Level 1 bis 15)")
	for held in party:
		held.level = PARTY_LEVEL
	for typ: int in [DungeonGenerator.EventType.SHRINE_HEAL, DungeonGenerator.EventType.SHRINE_MANA]:
		var verwundet: Array = []
		for i in party.size():
			party[i].hp = 0 if i == 3 else party[i].max_hp * (i + 1) / 5
			party[i].mp = party[i].max_mp * (i + 1) / 6
			verwundet.append([party[i].hp, party[i].mp])
		dungeon._use_shrine({"id": 900 + typ, "type": typ, "pos": Vector2.ZERO})
		var spiel := _stand(party)
		for i in party.size():
			party[i].hp = verwundet[i][0]
			party[i].mp = verwundet[i][1]
		sim.schrein_wirken(party, typ)
		_check(_stand(party) == spiel and (party[0].hp > int(verwundet[0][0]) or party[0].mp > int(verwundet[0][1])),
			"%s wirkt in der Messung wie im Spiel" % ("Heilschrein" if typ == DungeonGenerator.EventType.SHRINE_HEAL else "Manaschrein"))
	gs.clear_run()
