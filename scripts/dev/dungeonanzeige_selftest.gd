extends SceneTree
## Headless-Selbsttest „Dungeon-Anzeige“, in der echten Dungeon-Szene:
##  • Risiko-Truhe: öffnet nicht bei Berührung, nennt ihr Risiko und öffnet mit
##    [E] (Beute oder Mimic mit Hinterhalt), als Host und als Co-op-Gast.
##  • Meldungen: [E]-Hinweise stehen, solange der Held in Reichweite ist; andere
##    Meldungen stehen nach ihrer Länge.
##  • Erstes Portal: seine Erklärung wartet nicht hinter einem [E]-Hinweis.
##  • Tastenleiste: [E] Benutzen, freie Punkte an Inventar und Werkstatt.
##  • Rastlager: Knöpfe zu Inventar und Werkstatt, Vorfokus bei Gefallenen.
##  • Hinweis zum ersten Dungeon und Raststätte: was heilt und was nicht.
##  • Arena im Co-op: Wellen, Treppe und Beute-Truhe beim Gast, egal ob er vor
##    oder nach dem Host aus dem Kampf zurückkommt.
##  • Arena kampflos: Geben Gruppen auf, kommen die nächste Welle, Treppe und
##    Truhe trotzdem, mit Abstand zu allen Spielern; allein und als Host.
##  • Risiko-Truhe eines Gasts bleibt zu, solange der Host keinen Mimic-Kampf
##    annehmen kann (andere Ebene, Menü, Kampf).
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/dungeonanzeige_selftest.gd
## Szenen greifen auf Autoloads zu: erst nach dem ersten Bild laden. Der Test
## speichert wirklich (Wegwerf-Slot 97) und löscht den Slot am Ende.

const DUNGEON := "res://scenes/dungeon/dungeon_scene.tscn"
const KAMPF := "res://scenes/battle/battle_scene.tscn"
const WERKSTATT := "res://scenes/workshop/skill_workshop.tscn"
const INVENTAR := "res://scenes/inventory/inventory_scene.tscn"
const TEST_SLOT := 97
const KOOP_PORT := 34690  ## net_selftest nimmt 34567 aufwärts
const WARTE_MS := 3000

var failures := 0
var _host: Node      ## zweites Netz: der Host der Koop-Arena
var _host_gs: Node   ## sein eigener Spielstand
var _gegenseite: Node  ## das zweite Netz, das _bis bedient (null: allein)


func _initialize() -> void:
	# Prüfbild fest 1280×720 (das Spiel selbst füllt breitere Fenster per „expand“).
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	await process_frame
	var waechter := FehlerWaechter.anmelden()
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs != null:
		_vorbereiten(gs)
		await _test_risiko_truhe(gs)
		await _test_risiko_truhe_koop(gs)
		await _test_meldungen(gs)
		await _test_erstes_portal(gs)
		await _test_tastenleiste(gs)
		await _test_rastlager(gs)
		await _test_hinweis_texte(gs)
		await _test_arena_kampflos(gs)
		await _test_arena_koop(gs)
		await _test_arena_kampflos_host(gs)
		gs.clear_run()
		gs.slot_gesperrt = true
		SaveManager.delete_save(SaveManager.path_for_slot(TEST_SLOT))
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Tests der Dungeon-Anzeige bestanden")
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


# --- Fahrhilfen -------------------------------------------------------------------

func _vorbereiten(gs: Node) -> void:
	gs.slot_gesperrt = true
	SaveManager.active_slot = TEST_SLOT
	SaveManager.delete_save(SaveManager.path_for_slot(TEST_SLOT))
	gs.reset_to_new_game()
	for hinweis in ["menu", "schmiede", "haendler", "taverne", "inventar", "werkstatt", "lexikon",
			"dungeon", "portal", "kampf"]:
		gs.first_time(hinweis)
	gs.lade_hinweis = {}
	gs.party = TestContent.make_party()
	gs.slot_gesperrt = false


func _bilder(anzahl: int) -> void:
	for i in anzahl:
		await process_frame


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


func _szene(pfad: String, alte: Variant = null) -> Node:
	for i in 240:
		await process_frame
		var szene := current_scene
		if szene != null and not (is_instance_valid(alte) and szene == alte) and szene.scene_file_path == pfad and szene.is_node_ready():
			await process_frame
			return current_scene
	return null


## Lauf auf dieser Haupt-Ebene (Index) beginnen, ohne Gegner und Nachschub.
func _lauf_starten(gs: Node, ebene: int) -> Node:
	var einstieg := ebene - ebene % DungeonGenerator.BOSS_ALLE
	gs.tiefste_ebene = maxi(gs.tiefste_ebene, einstieg)
	gs.start_run(einstieg, 1)
	if ebene != einstieg:
		gs.ebene_wechseln(ebene)
	return await _dungeon_oeffnen()


func _dungeon_oeffnen() -> Node:
	var alte := current_scene
	change_scene_to_file(DUNGEON)
	var dungeon: Node = await _szene(DUNGEON, alte)
	if dungeon == null:
		_check(false, "die Dungeon-Szene lädt")
		return null
	dungeon._enemies.clear()
	dungeon._gegner_max = 0
	return dungeon


## Ein Ereignis allein auf der Ebene, genau unter dem Helden.
func _ereignis_stellen(dungeon: Node, typ: int, id: int) -> Dictionary:
	var event := {"id": id, "type": typ, "pos": dungeon.player_pos}
	dungeon._chests.clear()
	dungeon._events.assign([event])
	return event


## Seed, dessen erster Wurf den Mimic (true) oder die Beute (false) bringt.
func _risiko_seed(mimic: bool) -> int:
	for s in 200:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		if (rng.randf() < DungeonGenerator.RISIKO_MIMIC) == mimic:
			return s
	return -1


func _fokus_text() -> String:
	var fokus := root.gui_get_focus_owner() as Button
	return fokus.text if fokus != null else ""


func _texte(wurzel: Node, klasse := "Label") -> Array[String]:
	var texte: Array[String] = []
	for knoten in wurzel.find_children("*", klasse, true, false):
		if (knoten as Control).is_visible_in_tree():
			texte.append(String(knoten.get("text")).strip_edges())
	return texte


# --- Risiko-Truhe -----------------------------------------------------------------

func _test_risiko_truhe(gs: Node) -> void:
	print("Risiko-Truhe: Hinweis bei Berührung, öffnet erst mit [E]:")
	var dungeon: Node = await _lauf_starten(gs, 3)
	if dungeon == null:
		return
	var ort: Vector2 = dungeon.player_pos
	var event := _ereignis_stellen(dungeon, DungeonGenerator.EventType.RISK_CHEST, 990)
	var id: int = dungeon._floor_id(990)
	var gold: int = gs.gold
	await _bilder(5)
	var text: String = dungeon.ereignis_text(event)
	_check(current_scene == dungeon and event in dungeon._events and id not in gs.current_run["events_used"] and gs.gold == gold,
		"der Held steht auf der Truhe: sie bleibt zu, kein Kampf")
	_check(dungeon._ereignis_nah == event and dungeon._hud.meldung() == text
		and text.begins_with(Loc.pick("Risiko-Truhe [E]", "Risk chest [E]")) and text.contains("Mimic") and text.contains("50"),
		"der Hinweis nennt Taste und Risiko („%s“)" % text)
	await create_timer(3.0).timeout
	await _bilder(2)
	_check(dungeon._hud.meldung() == text, "der Hinweis steht nach 3 s noch")
	dungeon.player_pos = ort + Vector2(96, 0)
	await _bilder(2)
	_check(dungeon._hud.meldung() == "" and dungeon._ereignis_nah.is_empty(), "außer Reichweite verschwindet er")
	dungeon.player_pos = ort
	await _bilder(2)
	_check(dungeon._hud.meldung() == text, "zurück an der Truhe steht er wieder da")
	dungeon._zufall_seed = _risiko_seed(false)
	await _taste(KEY_E)
	_check(current_scene == dungeon and event not in dungeon._events and id in gs.current_run["events_used"] and gs.gold > gold
		and dungeon._ereignis_nah.is_empty(), "[E] öffnet sie: Beute (+%d Gold), die Truhe ist verbraucht" % (gs.gold - gold))
	_check(dungeon._hud.meldung().begins_with(Loc.pick("Risiko-Truhe: +", "Risk chest: +")),
		"die Meldung nennt die Beute („%s“)" % dungeon._hud.meldung())
	_ereignis_stellen(dungeon, DungeonGenerator.EventType.RISK_CHEST, 991)
	dungeon._zufall_seed = _risiko_seed(true)
	dungeon._show_message("")  # die Beute-Meldung soll den Hinweis nicht aufhalten
	await _bilder(3)
	await _taste(KEY_E)
	await _mimic_kampf(gs, "mit [E] beginnt der Mimic-Kampf mit einem Hinterhalt")


## Die Kampfszene mit dem Mimic; danach endet der Lauf.
func _mimic_kampf(gs: Node, label: String) -> void:
	var kampf: Node = await _szene(KAMPF)
	_check(kampf != null and (kampf.battle.enemies[0] as Combatant).archetype_id == &"mimic"
		and int(kampf._dungeon_context.get("ueberraschung", -1)) == Battle.HINTERHALT, label)
	gs.clear_run()


## Gast und Host, je in einem Zug geprüft: Über Bilder hinweg würde die Szene
## den Gast ohne Verbindung aus dem Lauf werfen.
func _test_risiko_truhe_koop(gs: Node) -> void:
	print("Risiko-Truhe im Koop: der Gast öffnet sie ebenso, der Mimic wird beim Host gekämpft:")
	var dungeon: Node = await _lauf_starten(gs, 3)
	if dungeon == null:
		return
	gs.coop_guest_run = true
	var event := _ereignis_stellen(dungeon, DungeonGenerator.EventType.RISK_CHEST, 990)
	dungeon._check_contacts()
	var zu: bool = event in dungeon._events and dungeon._ereignis_nah == event and dungeon._hud.meldung() == dungeon.ereignis_text(event)
	var gold: int = gs.gold
	dungeon._zufall_seed = _risiko_seed(false)
	dungeon.ereignis_benutzen()
	var beute: bool = event not in dungeon._events and gs.gold > gold
	event = _ereignis_stellen(dungeon, DungeonGenerator.EventType.RISK_CHEST, 991)
	dungeon._check_contacts()
	dungeon._zufall_seed = _risiko_seed(true)
	dungeon.ereignis_benutzen()
	var gemeldet: bool = event not in dungeon._events and not dungeon._entering_battle and dungeon._hud.meldung().contains("Host")
	var meldung: String = dungeon._hud.meldung()
	gs.coop_guest_run = false
	_check(zu, "Gast: Berühren zeigt nur den Hinweis")
	_check(beute, "Gast: Öffnen gibt ihm eigene Beute")
	_check(gemeldet, "Gast: beim Mimic beginnt kein eigener Kampf, der Host wird gerufen („%s“)" % meldung)
	dungeon._on_net_message(1, "guest_mimic", {"id": 991, "floor": dungeon.ort_id()})
	await _mimic_kampf(gs, "Host: die Nachricht des Gasts startet den Mimic-Kampf")


# --- Meldungen --------------------------------------------------------------------

func _test_meldungen(gs: Node) -> void:
	print("Meldungen: Lesezeit nach Länge, Hinweise bleiben stehen:")
	var dungeon: Node = await _lauf_starten(gs, 3)
	if dungeon == null:
		return
	var sieben := "eins zwei drei vier fünf sechs sieben"
	_check(is_equal_approx(dungeon.meldung_dauer("Kurz"), 2.5) and is_equal_approx(dungeon.meldung_dauer(sieben), 2.5)
		and is_equal_approx(dungeon.meldung_dauer(sieben + "\nacht"), 2.75)
		and is_equal_approx(dungeon.meldung_dauer(" ".join([sieben, sieben, sieben])), 6.0)
		and is_equal_approx(dungeon.meldung_dauer("Wort ".repeat(100)), 12.0),
		"2,5 s, ab dem achten Wort 0,25 s je Wort mehr, höchstens 12 s")
	dungeon._chests.clear()
	dungeon._events.clear()
	await _bilder(2)
	var lang := sieben + " acht neun zehn elf zwölf dreizehn vierzehn"
	dungeon._show_message(lang)
	await create_timer(3.0).timeout
	_check(dungeon._hud.meldung() == lang, "eine Meldung mit 14 Wörtern steht nach 3 s noch")
	await create_timer(1.6).timeout
	_check(dungeon._hud.meldung() == "", "nach 4,6 s ist sie weg")

	# Heilschrein bei voller Party: [E] sagt, warum nichts geschieht; danach steht der Hinweis wieder da.
	var schrein := _ereignis_stellen(dungeon, DungeonGenerator.EventType.SHRINE_HEAL, 992)
	for held: Combatant in gs.party:
		held.hp = held.max_hp
	await _bilder(3)
	var text: String = dungeon.ereignis_text(schrein)
	_check(dungeon._hud.meldung() == text, "am Heilschrein steht sein Hinweis")
	await _taste(KEY_E)
	_check(dungeon._hud.meldung() == Loc.pick("Die Party hat volle HP.", "The party is at full HP.") and schrein in dungeon._events,
		"[E] bei voller Party meldet den Grund")
	await create_timer(2.8).timeout
	await _bilder(2)
	_check(dungeon._hud.meldung() == text, "danach steht der Hinweis wieder da")
	(gs.party[0] as Combatant).hp = 1
	await _taste(KEY_E)
	_check(schrein not in dungeon._events and (gs.party[0] as Combatant).hp > 1, "der nächste Druck auf [E] benutzt den Schrein sofort")

	# Hinter einem Fenster steht der Hinweis nicht, danach wieder.
	schrein = _ereignis_stellen(dungeon, DungeonGenerator.EventType.SHRINE_HEAL, 993)
	dungeon._show_message("")
	await _bilder(3)
	_check(dungeon._hud.meldung() == text, "neuer Schrein: Hinweis steht")
	await _taste(KEY_ESCAPE)
	_check(dungeon.verlassen_offen() and dungeon._hud.meldung() == "", "hinter der Rückfrage steht er nicht")
	await _taste(KEY_ESCAPE)
	await _bilder(2)
	_check(not dungeon.verlassen_offen() and dungeon._hud.meldung() == text, "nach dem Schließen steht er wieder da")
	gs.clear_run()


# --- Portal -----------------------------------------------------------------------

func _test_erstes_portal(gs: Node) -> void:
	print("Portal: Erklärung beim ersten Mal, sonst eine Meldung:")
	gs.hints_seen.erase("portal")
	var dungeon: Node = await _lauf_starten(gs, 3)
	if dungeon == null:
		return
	var marke := -1 - int(dungeon.floor_index)
	var hinweise: Array = gs.current_run["hinweise"]
	dungeon._show_message("")
	var ort: Vector2 = dungeon.player_pos
	var portal := _ereignis_stellen(dungeon, DungeonGenerator.EventType.PORTAL, 994)
	dungeon._portal_gemeldet = false
	hinweise.erase(marke)
	await _bilder(3)
	_check(dungeon.hinweis_offen() and "portal" in gs.hints_seen, "direkt am ersten Portal öffnet sich die Erklärung")
	await _taste(KEY_E)
	await _bilder(3)
	_check(not dungeon.hinweis_offen() and dungeon._hud.meldung() == dungeon.ereignis_text(portal), "danach steht der Hinweis des Portals")
	dungeon._portal_gemeldet = false
	hinweise.erase(marke)
	await _bilder(3)
	_check(marke in hinweise and dungeon._hud.meldung() == dungeon.ereignis_text(portal),
		"steht der Held schon am Portal, verdrängt keine Meldung den Hinweis")
	# Portal im Bild, der Held steht an einem Schrein: Die Meldung wartet, bis er weitergeht.
	var schrein := {"id": 995, "type": DungeonGenerator.EventType.SHRINE_WARD, "pos": ort + Vector2(-140, 0)}
	dungeon._events.assign([portal, schrein])
	dungeon.player_pos = schrein["pos"]
	await _bilder(2)
	dungeon._portal_gemeldet = false
	hinweise.erase(marke)
	await _bilder(3)
	_check(dungeon._hud.meldung() == dungeon.ereignis_text(schrein) and marke not in hinweise, "am Schrein bleibt dessen Hinweis stehen")
	dungeon.player_pos = ort + Vector2(-70, 0)
	await _bilder(3)
	_check(dungeon._hud.meldung() == Loc.pick("Portal entdeckt.", "Portal discovered.") and marke in hinweise,
		"danach folgt „Portal entdeckt.“ („%s“)" % dungeon._hud.meldung())
	gs.clear_run()


# --- Tastenleiste -----------------------------------------------------------------

func _test_tastenleiste(gs: Node) -> void:
	print("Tastenleiste: [E] Benutzen, freie Punkte an Inventar und Werkstatt:")
	var dungeon: Node = await _lauf_starten(gs, 0)
	if dungeon == null:
		return
	var party: Array[Combatant] = gs.party
	for held in party:
		held.stat_points = 0
		held.skill_points = 0
	await _bilder(2)
	var texte := _texte(dungeon._hud._tasten)
	_check(texte.has("E") and texte.has(Loc.pick("Benutzen", "Use")) and texte.has(Loc.pick("Inventar & Tränke", "Inventory & potions"))
		and texte.has(Loc.pick("Werkstatt", "Workshop")), "ohne freie Punkte: %s" % [texte])
	party[0].stat_points = 5
	party[1].stat_points = 2
	party[1].skill_points = 1
	await _bilder(2)
	texte = _texte(dungeon._hud._tasten)
	_check(texte.has(Loc.pick("Inventar (7 Punkte)", "Inventory (7 points)")) and texte.has(Loc.pick("Werkstatt (1 Punkt)", "Workshop (1 point)")),
		"mit freien Punkten: %s" % [texte])
	gs.coop_guest_run = true
	var gast_hud: Control = load("res://scripts/ui/dungeon_hud.gd").new()
	gs.coop_guest_run = false
	root.add_child(gast_hud)
	gast_hud.aktualisieren("Test", {}, party)
	texte = _texte(gast_hud._tasten)
	_check(texte.has(Loc.pick("Benutzen", "Use")) and texte.has(Loc.pick("Inventar (7 Punkte)", "Inventory (7 points)"))
		and not texte.has("K"), "Koop-Gast: Inventar mit Punkten, keine Werkstatt (sie öffnet sich ihm im Dungeon nicht): %s" % [texte])
	gast_hud.queue_free()
	gs.clear_run()


# --- Rastlager --------------------------------------------------------------------

func _test_rastlager(gs: Node) -> void:
	print("Rastlager: Inventar und Werkstatt per Knopf, Vorfokus:")
	var dungeon: Node = await _lauf_starten(gs, 2)
	if dungeon == null:
		return
	gs.current_run["boss_defeated"] = true
	gs.boss_besiegt(2)
	gs.boss_wahlen.clear()  # die Wahl davor prüft durchlauf_selftest
	dungeon = await _dungeon_oeffnen()
	if dungeon == null:
		return
	await _bilder(3)
	var inventar := "[I] " + Loc.pick("Inventar (7 Punkte)", "Inventory (7 points)")
	var werkstatt := "[K] " + Loc.pick("Werkstatt (1 Punkt)", "Workshop (1 point)")
	var hinab := Loc.pick("Weiter hinab", "Descend further")
	var heim := Loc.pick("Zurück in die Stadt", "Back to town")
	_check(_fokus_text().begins_with(hinab), "alle Helden stehen: der Vorfokus liegt auf „Weiter hinab“ („%s“)" % _fokus_text())
	await _taste(KEY_W)
	_check(_fokus_text() == inventar, "W führt zum Inventar („%s“)" % _fokus_text())
	await _taste(KEY_D)
	_check(_fokus_text() == werkstatt, "D führt zur Werkstatt („%s“)" % _fokus_text())
	await _taste(KEY_E)
	var offen: Node = await _szene(WERKSTATT)
	_check(offen != null and gs.ui_return_scene == DUNGEON, "E öffnet die Werkstatt, zurück geht es in den Dungeon")
	(gs.party[1] as Combatant).hp = 0
	dungeon = await _dungeon_oeffnen()
	if dungeon == null:
		return
	await _bilder(3)
	_check(dungeon._abschluss != null and _fokus_text().begins_with(heim),
		"danach steht das Rastlager wieder da; ein Held liegt am Boden: Vorfokus auf „Zurück in die Stadt“ („%s“)" % _fokus_text())
	await _taste(KEY_A)
	_check(_fokus_text().begins_with(hinab), "A führt zu „Weiter hinab“")
	await _taste(KEY_D)
	_check(_fokus_text().begins_with(heim), "D führt zurück zu „Zurück in die Stadt“")
	gs.coop_guest_run = true
	var reihe: Control = dungeon._rastlager_menues()
	gs.coop_guest_run = false
	_check(reihe.get_child_count() == 1 and (reihe.get_child(0) as Button).text == inventar, "Koop-Gast: nur das Inventar")
	reihe.free()
	(gs.party[1] as Combatant).hp = (gs.party[1] as Combatant).max_hp
	gs.clear_run()


# --- Texte ------------------------------------------------------------------------

func _test_hinweis_texte(gs: Node) -> void:
	print("Hinweis zum ersten Dungeon und Raststätte:")
	var sprache_vorher := Loc.language
	for groesse: float in [1.0, 1.3]:
		root.content_scale_factor = groesse
		for sprache in ["de", "en"]:
			Loc.set_language(sprache)
			var wer := "%s, %d %%" % [sprache, roundi(groesse * 100.0)]
			gs.hints_seen.erase("dungeon")
			var dungeon: Node = await _lauf_starten(gs, 0)
			if dungeon == null:
				continue
			await _bilder(3)
			_check(dungeon.hinweis_offen(), "%s: der Hinweis zum ersten Dungeon steht" % wer)
			var tafel: Control = null
			var text := ""
			for knoten in dungeon.find_children("*", "Label", true, false):
				if (knoten as Label).text.contains("WASD"):
					text = (knoten as Label).text
					tafel = knoten.get_parent().get_parent()
			var woerter := text.replace("\n", " ").split(" ", false).size()
			_check(text.contains("[E]") and text.contains(Loc.pick("ein Levelaufstieg füllt beide", "a level-up fills both")) and woerter <= 70,
				"%s: er nennt [E] und was HP und MP füllt (%d Wörter)" % [wer, woerter])
			_check(tafel != null and root.get_visible_rect().encloses(tafel.get_global_rect()),
				"%s: sein Fenster liegt im Bild (%s)" % [wer, tafel.get_global_rect() if tafel != null else Rect2()])
			await _taste(KEY_E)
			_check(not dungeon.hinweis_offen(), "%s: E schließt ihn" % wer)
			dungeon._raststaette_oeffnen()
			await _bilder(3)
			var zeile := ""
			var hoehe := 0
			for knoten in dungeon._raststaette_fenster.find_children("*", "Label", true, false):
				if (knoten as Label).text.begins_with(Loc.pick("Heilt nicht.", "Does not heal.")):
					zeile = (knoten as Label).text
					hoehe = (knoten as Label).get_line_count()
			_check(not zeile.is_empty() and hoehe == 1, "%s: die Raststätte sagt in einer Zeile, dass sie nicht heilt („%s“)" % [wer, zeile])
			await _taste(KEY_ESCAPE)
			gs.clear_run()
	root.content_scale_factor = 1.0
	Loc.set_language(sprache_vorher)
	gs.first_time("dungeon")


# --- Arena im Koop ----------------------------------------------------------------

## Host und Gast in einem Prozess, über eine echte Verbindung: Der Gast spielt mit
## den Autoloads Net und GameState in der echten Dungeon-Szene, der Host ist ein
## zweites Netz mit eigenem Spielstand (wie in net_selftest).
func _test_arena_koop(gs: Node) -> void:
	print("Arena im Koop: Wellen, Treppe und Beute-Truhe beim Gast:")
	var ebene := _arena_ebene()
	_check(ebene >= 0, "im Haupt-Dungeon gibt es eine Arena (Ebene %d)" % (ebene + 1))
	if ebene < 0:
		return
	var net: Node = root.get_node(^"Net")
	_host_gs = load("res://autoload/game_state.gd").new()
	_host_gs.party.append(Combatant.from_dict({"name": "Wirt", "level": 6}))
	_host = load("res://autoload/net.gd").new()
	_host._gs = _host_gs
	_host.autosave = false
	_gegenseite = _host
	await _leere_szene()
	_check(_host.host_game(KOOP_PORT, false) and net.join_game("127.0.0.1", KOOP_PORT, gs.party[0])
		and await _bis(func() -> bool: return net.roster.size() == 2), "der Gast ist in der Welt des Hosts")
	for gast_zuerst: bool in [true, false]:
		await _arena_lauf(gs, net, ebene, gast_zuerst)
		await _leere_szene()
		net.leave_map()
	await _risiko_truhe_ohne_host(gs, net)
	await _leere_szene()
	net.leave_map()
	net.stop()
	_host.stop()
	_gegenseite = null
	_host.free()
	_host_gs.free()


## Erste Arena des Haupt-Dungeons (Ebenen-Index), -1 = keine.
func _arena_ebene() -> int:
	for i in 1000:
		if DungeonGenerator.ebenen_art(HauptDungeon.karte_fuer(i), i) == DungeonGenerator.EbenenArt.ARENA:
			return i
	return -1


## Bilder abwarten und dabei die Gegenseite bedienen, bis `fertig` gilt (false: Zeit um).
func _bis(fertig: Callable, limit_ms := WARTE_MS) -> bool:
	var ende := Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < ende:
		await process_frame
		if _gegenseite != null:
			_gegenseite._process(0.016)
		if fertig.call():
			return true
	return false


## Steht für die Kampfansicht: Der Gast ist nicht im Dungeon.
func _leere_szene() -> void:
	var knoten := Node.new()
	var leer := PackedScene.new()
	leer.pack(knoten)
	knoten.free()
	change_scene_to_packed(leer)
	await _bilder(3)


func _im_dungeon() -> bool:
	return current_scene != null and current_scene.scene_file_path == DUNGEON and current_scene.is_node_ready()


## Was die Dungeon-Szene des Hosts beim Start meldet (dungeon_scene._ready): die
## nächste Welle, dann den ganzen Stand.
func _host_im_dungeon() -> void:
	var run: Dictionary = _host_gs.current_run
	var ebene := int(run["floor"])
	var map := DungeonGenerator.generate(run["card"], ebene, -1, -1, int(run["run_seed"]))
	var bestand := GegnerNachschub.bestand(run, map, ebene, _host.EBENEN_ID_FAKTOR)
	if EbenenArten.nachruecken(map, bestand, run["defeated"], ebene, _host.EBENEN_ID_FAKTOR):
		_host.notify_run_update()
	_host.notify_run_update()
	_host.update_presence(Vector2(96, 64), _host_gs.ort_id_aktuell())


## Ein Koop-Lauf durch alle drei Wellen. `gast_zuerst`: Der Gast schließt das
## Sieg-Fenster jedes Mal vor dem Host, sonst danach.
func _arena_lauf(gs: Node, net: Node, ebene: int, gast_zuerst: bool) -> void:
	var wer := "Gast zuerst" if gast_zuerst else "Host zuerst"
	var einstieg := ebene - ebene % DungeonGenerator.BOSS_ALLE
	_host_gs.tiefste_ebene = einstieg
	_host_gs.start_run(einstieg, 1)
	if ebene != einstieg:
		_host_gs.ebene_wechseln(ebene)
	_host_im_dungeon()
	net.request_dungeon_join()
	_check(await _bis(_im_dungeon), "%s: der Gast tritt dem Lauf bei" % wer)
	if not _im_dungeon():
		return
	# Die Szene fragt beim ersten Bild den Stand an: die Antwort abwarten, sonst
	# käme sie erst nach dem ersten Sieg und verriete ihn zu früh.
	await _bis(func() -> bool: return false, 200)
	var dungeon := current_scene
	_check(dungeon.map.ebenen_art == DungeonGenerator.EbenenArt.ARENA and int(dungeon.floor_index) == ebene
		and dungeon._enemies.size() == EbenenArten.WELLEN_GRUPPEN[0] and dungeon.map.stairs_cell.x < 0
		and dungeon._chests.is_empty(), "%s: Welle 1 steht, keine Treppe, keine Truhe" % wer)
	var wellen: Array = dungeon.map.arena_wellen
	for w in EbenenArten.WELLEN:
		await _leere_szene()
		for gegner: Dictionary in wellen[w]:
			_host_gs.current_run["defeated"].append(ebene * _host.EBENEN_ID_FAKTOR + int(gegner["id"]))
		var besiegt: int = _host_gs.current_run["defeated"].size()
		var stand_da := func() -> bool: return (gs.current_run["defeated"] as Array).size() == besiegt
		if not gast_zuerst:
			_host_im_dungeon()
			_check(await _bis(stand_da), "%s: Welle %d besiegt, der Stand des Hosts ist da" % [wer, w + 1])
		change_scene_to_file(DUNGEON)
		_check(await _bis(_im_dungeon), "%s: der Gast ist nach Welle %d zurück im Dungeon" % [wer, w + 1])
		if not _im_dungeon():
			return
		dungeon = current_scene
		var ort: Vector2 = dungeon.player_pos
		if gast_zuerst:
			_check(not stand_da.call() and dungeon._enemies.size() == EbenenArten.WELLEN_GRUPPEN[w] and dungeon.map.stairs_cell.x < 0,
				"%s: Er sieht noch den Stand vor dem Sieg" % wer)
			ort = DungeonMap.cell_center_px(dungeon.map.arena_treppe) + Vector2(4, 0)
			dungeon.player_pos = ort
			await _bis(func() -> bool: return false, 100)
			_host_im_dungeon()
			_check(await _bis(stand_da), "%s: Der Stand des Hosts nach Welle %d kommt an" % [wer, w + 1])
			if w + 1 < EbenenArten.WELLEN:
				_check(current_scene == dungeon, "%s: Welle %d erscheint, ohne die Szene neu zu laden" % [wer, w + 2])
		if w + 1 < EbenenArten.WELLEN:
			_check(dungeon._enemies.size() == EbenenArten.WELLEN_GRUPPEN[w + 1] and dungeon.map.stairs_cell.x < 0
				and dungeon._chests.is_empty() and dungeon._ebenen_chip().contains("%d/%d" % [w + 2, EbenenArten.WELLEN]),
				"%s: Welle %d steht (%d Gruppen, %s), noch ohne Treppe und Truhe" % [wer, w + 2, dungeon._enemies.size(), dungeon._ebenen_chip()])
		else:
			await _bis(func() -> bool:
				return _im_dungeon() and current_scene.map.stairs_cell == current_scene.map.arena_treppe, 1500)
			dungeon = current_scene
			_check(dungeon.map.stairs_cell == dungeon.map.arena_treppe, "%s: Arena geschafft, die Treppe ist da" % wer)
			_check(dungeon._chests.size() == 1 and dungeon._enemies.is_empty(),
				"%s: die Beute-Truhe steht da (%d), kein Gegner mehr (%d)" % [wer, dungeon._chests.size(), dungeon._enemies.size()])
			_check(dungeon.player_pos.distance_to(ort) < 1.0 and gs.coop_guest_run and int(gs.current_run["floor"]) == ebene,
				"%s: der Held steht noch an seiner Stelle" % wer)
			if gast_zuerst:
				_check(dungeon._treppe_nah and net.abstimmung.is_empty(), "%s: er steht auf der neuen Treppe, das löst keine Abstimmung aus" % wer)
		var meldung: String = EbenenArten.wellen_meldung(dungeon.map, gs.current_run["defeated"], ebene, _host.EBENEN_ID_FAKTOR)
		_check(dungeon._hud.meldung() == meldung, "%s: Meldung „%s“ (zu sehen: „%s“)" % [wer, meldung, dungeon._hud.meldung()])
	if dungeon._chests.is_empty():
		return
	await _arena_truhe(gs, dungeon, wer)


## Die Beute-Truhe gibt es genau einmal, auch nach weiteren Ständen des Hosts und
## neuem Laden der Szene. Der Host behält seine eigene.
func _arena_truhe(gs: Node, dungeon: Node, wer: String) -> void:
	var id: int = dungeon._floor_id(int(dungeon._chests[0]["id"]))
	await _truhe_nehmen(gs, dungeon, wer)
	var danach: int = gs.gold
	for i in 2:
		_host_im_dungeon()
		await _bis(func() -> bool: return false, 200)
	_check(current_scene == dungeon and dungeon._chests.is_empty() and gs.gold == danach,
		"%s: weitere Stände des Hosts bringen sie nicht zurück und laden nichts neu" % wer)
	await _leere_szene()
	change_scene_to_file(DUNGEON)
	await _bis(_im_dungeon)
	await _bis(func() -> bool: return false, 200)
	dungeon = current_scene
	_check(dungeon._chests.is_empty() and gs.gold == danach and dungeon.map.stairs_cell == dungeon.map.arena_treppe
		and (gs.current_run["opened"] as Array).count(id) == 1, "%s: auch nach neuem Laden bleibt sie weg, die Treppe bleibt" % wer)
	_check((_host_gs.current_run["opened"] as Array).is_empty(), "%s: die Truhe des Hosts bleibt unberührt" % wer)


func _truhe_nehmen(gs: Node, dungeon: Node, wer: String) -> void:
	var truhe: Dictionary = dungeon._chests[0]
	var id: int = dungeon._floor_id(int(truhe["id"]))
	var gold: int = gs.gold
	# Ab Stufe 3 ist jede 20. Truhe ein Mimic (Zufall): Hier zählt die Karte als Stufe 2.
	var karte: DungeonCard = dungeon.card
	dungeon.card = karte.duplicate()
	dungeon.card.tier = Sonderregeln.MIMIC_AB_STUFE - 1
	dungeon.player_pos = truhe["pos"]
	var auf: bool = await _bis(func() -> bool: return dungeon._chests.is_empty())
	dungeon.card = karte
	_check(auf and gs.gold > gold and (gs.current_run["opened"] as Array).count(id) == 1,
		"%s: die Truhe zahlt aus (+%d Gold)" % [wer, gs.gold - gold])


# --- Arena kampflos ---------------------------------------------------------------

const STARK := 40     ## so weit über den Gegnern geben sie auf
const SCHWACH := 1
const SICHTWEITE := 260.0  ## so weit sehen Gegner höchstens (dungeon_scene.AWARENESS_RANGE)


func _party_level(gs: Node, level: int) -> void:
	for held: Combatant in gs.party:
		held.level = level


## Lauf in die Arena, mit ihren Gegnern (anders als _lauf_starten).
func _arena_betreten(gs: Node, ebene: int) -> Node:
	var einstieg := ebene - ebene % DungeonGenerator.BOSS_ALLE
	gs.tiefste_ebene = maxi(gs.tiefste_ebene, einstieg)
	gs.start_run(einstieg, 1)
	if ebene != einstieg:
		gs.ebene_wechseln(ebene)
	return await _dungeon_neu()


## Nummer der aktuellen Szene (0 = keine). In Lambdas statt der Szene selbst: Die
## kann schon freigegeben sein.
func _szenen_id() -> int:
	return current_scene.get_instance_id() if current_scene != null else 0


func _dungeon_neu() -> Node:
	var alte := _szenen_id()
	change_scene_to_file(DUNGEON)
	await _bis(func() -> bool: return _im_dungeon() and _szenen_id() != alte)
	return current_scene if _im_dungeon() else null


func _test_arena_kampflos(gs: Node) -> void:
	print("Arena kampflos: Gibt eine Gruppe auf, geht es ohne Umweg weiter:")
	var ebene := _arena_ebene()
	if ebene < 0:
		return
	# Wellen, deren erste Gruppe wirklich kämpft.
	for echte: Array in [[], [1], [0, 2]]:
		var wer := "allein, nur Sofortsiege" if echte.is_empty() else "allein, echte Kämpfe in Welle %s" % " und ".join(
			echte.map(func(w: int) -> String: return str(w + 1)))
		await _arena_durchspielen(gs, ebene, echte, wer)
		gs.clear_run()
	_party_level(gs, SCHWACH)


## Alle drei Wellen: Der Held steht jedes Mal dort, wo die nächste erscheinen
## soll, und der Gegner läuft ihm dort hinein. `gast`: zweites Netz als Gast.
func _arena_durchspielen(gs: Node, ebene: int, echte: Array, wer: String, gast: Node = null) -> void:
	_party_level(gs, STARK)
	var dungeon: Node = await _arena_betreten(gs, ebene)
	if dungeon == null:
		_check(false, "%s: die Arena lädt" % wer)
		return
	if gast != null:
		gast.request_dungeon_join()
		_check(await _bis(func() -> bool: return gast._gs.coop_guest_run and gast.host_ort == ebene), "%s: der Gast ist dabei" % wer)
	var wellen: Array = dungeon.map.arena_wellen
	_check(dungeon._ueberlegen() and dungeon._enemies.size() == EbenenArten.WELLEN_GRUPPEN[0], "%s: Welle 1 steht, die Party ist weit überlegen" % wer)
	for w in EbenenArten.WELLEN:
		var naechste: Array = wellen[mini(w + 1, EbenenArten.WELLEN - 1)]
		var ort := DungeonMap.cell_center_px(naechste[0]["cell"])
		var gast_ort := DungeonMap.cell_center_px(naechste.back()["cell"])
		if gast != null:
			gast.update_presence(gast_ort, ebene)
			await _bis(func() -> bool: return false, 150)
		var kampf_offen: bool = w in echte
		for versuch in 6:
			if dungeon._enemies.is_empty() or EbenenArten.welle(dungeon.map, gs.current_run["defeated"], ebene, 1000) != w:
				break
			var bisher: int = gs.current_run["defeated"].size()
			_party_level(gs, SCHWACH if kampf_offen else STARK)
			dungeon.player_pos = ort
			dungeon._enemies[0]["pos"] = ort
			if kampf_offen:
				kampf_offen = false
				var gegner: int = dungeon._floor_id(int(dungeon._enemies[0]["id"]))
				var kampf: Node = await _szene(KAMPF)
				_check(kampf != null and gs.current_run["defeated"].size() == bisher, "%s: Welle %d beginnt einen echten Kampf" % [wer, w + 1])
				_party_level(gs, STARK)
				gs.current_run["defeated"].append(gegner)
				dungeon = await _dungeon_neu()
			else:
				var szene := _szenen_id()
				await _bis(func() -> bool: return gs.current_run["defeated"].size() > bisher)
				# Nach der letzten Gruppe darf die Szene neu laden.
				await _bis(func() -> bool: return _im_dungeon() and _szenen_id() != szene, 300)
				dungeon = current_scene
		if w + 1 < EbenenArten.WELLEN:
			await _welle_pruefen(gs, dungeon, ebene, w + 1, ort, wer, gast, gast_ort)
			if dungeon._enemies.is_empty():
				return
	await _bis(func() -> bool: return _im_dungeon() and current_scene.map.stairs_cell == current_scene.map.arena_treppe, 1000)
	dungeon = current_scene
	_check(dungeon.map.stairs_cell == dungeon.map.arena_treppe and dungeon._chests.size() == 1 and dungeon._enemies.is_empty(),
		"%s: nach Welle 3 sind Treppe und Beute-Truhe da" % wer)
	_check(dungeon._hud.meldung().contains(Loc.pick("geben auf", "give up")) and dungeon._hud.meldung().contains(Loc.pick("Arena geschafft", "Arena cleared")),
		"%s: Meldung „%s“" % [wer, dungeon._hud.meldung().replace("\n", " / ")])
	if dungeon._chests.is_empty():
		return
	if gast != null:
		_check(await _bis(func() -> bool: return EbenenArten.geschafft(dungeon.map, gast._gs.current_run["defeated"], ebene, 1000)),
			"%s: auch beim Gast ist die Arena geschafft" % wer)
	await _truhe_nehmen(gs, dungeon, wer)
	var gold: int = gs.gold
	dungeon = await _dungeon_neu()
	await _bis(func() -> bool: return false, 200)
	_check(dungeon._chests.is_empty() and gs.gold == gold and dungeon.map.stairs_cell == dungeon.map.arena_treppe,
		"%s: nach neuem Laden bleibt die Truhe weg, die Treppe bleibt" % wer)


## Welle `w` steht: vollzählig, gemeldet, außer Sicht aller Spieler, und wer
## stehen bleibt, fällt nicht in den nächsten Kampf.
func _welle_pruefen(gs: Node, dungeon: Node, ebene: int, w: int, ort: Vector2, wer: String, gast: Node, gast_ort: Vector2) -> void:
	var soll: int = EbenenArten.WELLEN_GRUPPEN[w]
	_check(dungeon._enemies.size() == soll and dungeon.map.stairs_cell.x < 0 and dungeon._chests.is_empty(),
		"%s: Welle %d steht (%d von %d Gruppen), noch ohne Treppe und Truhe" % [wer, w + 1, dungeon._enemies.size(), soll])
	if dungeon._enemies.is_empty():
		return
	_check(dungeon._hud.meldung().contains(Loc.pick("Welle %d von 3", "wave %d of 3") % (w + 1)),
		"%s: Meldung „%s“" % [wer, dungeon._hud.meldung().replace("\n", " / ")])
	var spieler: Array[Vector2] = [dungeon.player_pos]
	if gast != null:
		spieler.append(gast_ort)
	var naechster := INF
	for enemy: Dictionary in dungeon._enemies:
		for stelle in spieler:
			naechster = minf(naechster, stelle.distance_to(enemy["home"]))
	_check(naechster > SICHTWEITE, "%s: die nächste Gruppe erscheint %d px entfernt (Sichtweite %d)" % [wer, roundi(naechster), roundi(SICHTWEITE)])
	# Schwache Party: Jeder Gegner in Sicht jagte jetzt den stehenden Helden.
	_party_level(gs, SCHWACH)
	var besiegt: int = gs.current_run["defeated"].size()
	var szene := _szenen_id()
	await _bis(func() -> bool: return _szenen_id() != szene, 1500)
	_check(_szenen_id() == szene and dungeon._enemies.size() == soll and gs.current_run["defeated"].size() == besiegt
		and dungeon.player_pos.distance_to(ort) < 1.0, "%s: Der Held bleibt stehen, 1,5 s lang beginnt kein Kampf" % wer)
	_party_level(gs, STARK)
	if gast != null:
		var stand: Dictionary = gast._gs.current_run
		_check((stand["defeated"] as Array).size() == besiegt
			and str(stand["gegner_by_floor"].get(str(ebene))) == str(gs.current_run["gegner_by_floor"].get(str(ebene))),
			"%s: Der Gast hat denselben Stand (Welle %d an denselben Stellen)" % [wer, w + 1])


## Der Host spielt mit den Autoloads in der echten Szene, der Gast ist das zweite Netz.
func _test_arena_kampflos_host(gs: Node) -> void:
	print("Arena kampflos als Host, mit einem Gast auf der Ebene:")
	var ebene := _arena_ebene()
	if ebene < 0:
		return
	var net: Node = root.get_node(^"Net")
	gs.party = TestContent.make_party().slice(0, 2)
	var gast_gs: Node = load("res://autoload/game_state.gd").new()
	gast_gs.party.append(Combatant.from_dict({"name": "Lyra", "level": STARK}))
	var gast: Node = load("res://autoload/net.gd").new()
	gast._gs = gast_gs
	gast.autosave = false
	_gegenseite = gast
	await _leere_szene()
	_check(net.host_game(KOOP_PORT + 1, false) and gast.join_game("127.0.0.1", KOOP_PORT + 1, gast_gs.party[0])
		and await _bis(func() -> bool: return gast.roster.size() == 3), "ein Gast ist in der Welt des Hosts")
	await _arena_durchspielen(gs, ebene, [], "Host", gast)

	# Menü auf und zu: Der Gast erfährt, dass der Host gerade keinen Kampf annimmt.
	var abwesend := func() -> bool:
		for name: String in gast.remote_players:
			if gast.remote_players[name]["daten"].get("host", false):
				return gast.remote_players[name]["drin"] != ""
		return false
	if _im_dungeon():
		current_scene._menue_oeffnen(INVENTAR)
		_check(await _bis(abwesend), "der Host öffnet das Inventar: Der Gast sieht ihn als beschäftigt")
		await _dungeon_neu()
		_check(await _bis(func() -> bool: return not abwesend.call()), "zurück im Dungeon ist er wieder ansprechbar")
	await _leere_szene()
	gs.clear_run()
	net.stop()
	gast.stop()
	_gegenseite = null
	gast.free()
	gast_gs.free()
	gs.party = TestContent.make_party()


# --- Risiko-Truhe ohne Host -------------------------------------------------------

## Der Gast steht an einer Risiko-Truhe (immer ein Mimic), der Host ist woanders,
## in einem Menü, dann wieder da.
func _risiko_truhe_ohne_host(gs: Node, net: Node) -> void:
	print("Risiko-Truhe eines Gasts, wenn der Host keinen Kampf annehmen kann:")
	_host_gs.start_run(3, 1)
	_host_im_dungeon()
	net.request_dungeon_join()
	_check(await _bis(_im_dungeon), "der Gast ist auf Ebene 4")
	if not _im_dungeon():
		return
	await _bis(func() -> bool: return false, 200)
	var dungeon := current_scene
	var gerufen: Array = []
	_host.message_received.connect(func(_wer: int, art: String, _daten: Dictionary) -> void: gerufen.append(art))
	var event := _ereignis_stellen(dungeon, DungeonGenerator.EventType.RISK_CHEST, 996)
	var id: int = dungeon._floor_id(996)
	dungeon._zufall_seed = _risiko_seed(true)
	var ort: int = _host_gs.ort_id_aktuell()
	for fall: Array in [["auf einer anderen Ebene", ort + 1, "", Loc.pick("Der Host ist nicht auf dieser Ebene.", "The host is not on this floor.")],
			["in einem Menü", ort, "menue", Loc.pick("Der Host ist in einem Menü oder im Kampf. Die Truhe bleibt zu.",
			"The host is in a menu or in battle. The chest stays closed.")]]:
		_host.update_presence(Vector2(96, 64), int(fall[1]), 0.0, String(fall[2]))
		await _bis(func() -> bool: return false, 300)
		await _taste(KEY_E)
		var meldung: String = dungeon._hud.meldung()
		await _bis(func() -> bool: return false, 100)
		_check(event in dungeon._events and id not in gs.current_run["events_used"] and gerufen.is_empty(),
			"Host %s: [E] öffnet die Truhe nicht" % fall[0])
		_check(meldung == fall[3], "Host %s: Meldung „%s“" % [fall[0], meldung])
		if event not in dungeon._events:
			event = _ereignis_stellen(dungeon, DungeonGenerator.EventType.RISK_CHEST, 996)
			gs.current_run["events_used"].erase(id)
			gerufen.clear()
			await _bilder(3)
	_host.update_presence(Vector2(96, 64), ort)
	await _bis(func() -> bool: return false, 300)
	await _taste(KEY_E)
	_check(await _bis(func() -> bool: return gerufen == ["guest_mimic"]) and event not in dungeon._events,
		"Host wieder da: [E] öffnet sie, der Mimic wird bei ihm gekämpft")
