extends SceneTree
## Headless-Selbsttest „Begehbare Stadt“ (Paket 6a, Stufe b 2026-11-09):
## Die Stadt ist das Hub. Die Szene lädt; Taverne, Händler, Schmiede,
## Dungeon-Tor und Lagerfeuer stehen auf dem Platz, Türpunkte sind begehbar,
## Gebäude, Feuer und Brunnen blockieren, WASD läuft und gleitet an Wänden
## entlang, das Schild erscheint nur vor einem Ort. E vor einem Gebäude öffnet
## sein Menü, Zurück führt vor dieselbe Tür. Das Dungeon-Tor öffnet das
## Einstiegsfenster (tiefster Boss, letzter Lauf, Wahl der Einstiegsebene per
## A/D, ‹ › oder Sprungknopf; ein laufender Dungeon wird nur im Dungeon mit
## Esc verlassen und endet damit), das Lagerfeuer die
## Wahl Werkstatt/Ausrüstung; zurück steht der Held wieder dort. Esc öffnet
## das Stadt-Menü (hält den Helden an); das Lexikon kehrt an dieselbe
## Stelle zurück. Das alte Hub ist eine Weiche (Taverne/Gast-Ansicht/Stadt).
## Kein Knopf des Platzes nimmt den Tastatur-Fokus.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/stadt_selftest.gd
##
## Szenen greifen auf Autoloads zu: erst nach dem ersten Bild per load()
## laden. Speichern ist gesperrt, Wegwerf-Slot 99.

const STADT := "res://scenes/hub/stadt.tscn"
const HUB := "res://scenes/main.tscn"
const ZIELE := {
	&"taverne": "res://scenes/hub/tavern.tscn",
	&"haendler": "res://scenes/hub/shop_scene.tscn",
	&"schmiede": "res://scenes/hub/smith.tscn",
}
const DUNGEON := "res://scenes/dungeon/dungeon_scene.tscn"
const WERKSTATT := "res://scenes/workshop/skill_workshop.tscn"
const INVENTAR := "res://scenes/inventory/inventory_scene.tscn"
const LEXIKON := "res://scenes/hub/lexicon.tscn"

var failures := 0


func _initialize() -> void:
	await process_frame
	var waechter := FehlerWaechter.anmelden()
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs != null:
		gs.slot_gesperrt = true
		SaveManager.active_slot = 99
		for hinweis in ["menu", "schmiede", "haendler", "taverne", "inventar", "werkstatt", "lexikon", "dungeon", "portal"]:
			gs.first_time(hinweis)
		gs.lade_hinweis = {}
		if gs.party.is_empty():
			gs.recruit("Probe", load("res://scripts/data/hero_library.gd").STARTER_LOADOUTS.keys()[0])
		_test_geometrie()
		_test_trophaeen()
		_test_weiche()
		_test_stand_zeile(gs)
		await _test_szene()
		await _test_rundgang()
		await _test_portal(gs)
		await _test_einstieg(gs)
		await _test_gast_tor(gs)
		await _test_start_im_dungeon(gs)
		await _test_lagerfeuer()
		await _test_stadt_menue()
		await _test_mitspieler()
		await _test_kopf_tafel()
		await _test_hinweis_haelt_an()
		_test_quelltext()
		gs.clear_run()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Stadt-Tests bestanden")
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


func _bilder(anzahl: int) -> void:
	for i in anzahl:
		await process_frame


func _taste_e() -> InputEventAction:
	var e := InputEventAction.new()
	e.action = &"interact"
	e.pressed = true
	return e


func _knopf(wurzel: Node, text: String) -> Button:
	for k in wurzel.find_children("*", "Button", true, false):
		if (k as Button).text.begins_with(text) and (k as Button).is_visible_in_tree():
			return k
	return null


## Held vor einen Ort stellen und E drücken.
func _vor_ort_e(stadt: Node, id: StringName) -> void:
	stadt.held_pos = stadt._kulisse.tuer(id)
	stadt.laufen(Vector2.ZERO, 0.016)
	stadt._unhandled_input(_taste_e())


## Platz-Logik ohne Szene: Türen frei und erreichbar, Orte/Brunnen fest.
func _test_geometrie() -> void:
	print("Platz: Orte, Türen, Kollision:")
	var stadt_skript = load("res://scripts/ui/stadt_scene.gd")
	var kulisse_skript = load("res://scripts/stil3d/stadt_kulisse.gd")
	var orte: Dictionary = kulisse_skript.ORTE
	_check(orte.size() == 5 and orte.has(&"taverne") and orte.has(&"haendler") and orte.has(&"schmiede")
		and orte.has(&"portal") and orte.has(&"lagerfeuer"), "drei Gebäude, Dungeon-Tor und Lagerfeuer %s" % [orte.keys()])
	for id in orte:
		var tuer: Vector2 = kulisse_skript.tuer(id)
		_check(stadt_skript.frei(tuer), "Türpunkt %s ist begehbar %s" % [id, tuer])
		if orte[id]["fest"]:
			_check(not stadt_skript.frei(orte[id]["pos"]), "%s: Mitte blockiert" % id)
		for anderer in orte:
			if anderer != id:
				_check(tuer.distance_to(kulisse_skript.tuer(anderer)) > 2.0 * stadt_skript.NAH,
					"Schilder von %s und %s überlappen nicht" % [id, anderer])
	_check(not stadt_skript.frei(kulisse_skript.BRUNNEN), "Brunnen blockiert")
	_check(not stadt_skript.frei(Vector2(0, stadt_skript.LAUF_RADIUS + 0.2)), "Platzrand blockiert")
	# Die Kamera schaut von Süden: das Dungeon-Tor steht nördlich seiner Tür, nicht davor.
	_check((orte[&"portal"]["pos"] as Vector2).y < kulisse_skript.tuer(&"portal").y,
		"Dungeon-Tor steht hinter seiner Tür (verdeckt den Helden nicht)")


## Trophäen der großen Bosse: eine gebackene Terrasse außerhalb des Platzes, je
## besiegtem Boss ein eigenes Zeichen, sonst ein leerer Sockel.
func _test_trophaeen() -> void:
	print("Trophäen neben dem Dungeon-Tor:")
	var stadt_skript = load("res://scripts/ui/stadt_scene.gd")
	var kulisse_skript = load("res://scripts/stil3d/stadt_kulisse.gd")
	var mitte: Vector2 = kulisse_skript.TROPHAEEN_POS
	var halb: Vector2 = kulisse_skript.TROPHAEEN_HALB
	var drehung := deg_to_rad(float(kulisse_skript.TROPHAEEN_DREH))
	var x_achse := Vector2(cos(drehung), -sin(drehung))
	var z_achse := Vector2(sin(drehung), cos(drehung))
	var naechster := INF
	for sx in 21:
		for sz in 21:
			var punkt := mitte + x_achse * halb.x * (sx / 10.0 - 1.0) + z_achse * halb.y * (sz / 10.0 - 1.0)
			naechster = minf(naechster, punkt.length())
	_check(naechster >= kulisse_skript.PLATZ_RADIUS and naechster > stadt_skript.LAUF_RADIUS,
		"die Terrasse liegt außerhalb des Platzes und der Laufwege (%.2f)" % naechster)
	_check(mitte.distance_to(kulisse_skript.ORTE[&"portal"]["pos"]) < 4.0, "sie steht beim Dungeon-Tor")
	var leer: Bausatz = kulisse_skript.trophaeen_bausatz({})
	var alle := {}
	var ohne_zeichen: Array[String] = []
	for id in GrosseBosse.REIHE:
		alle[id] = {"zeit": 1, "level": 1}
		var einer: Bausatz = kulisse_skript.trophaeen_bausatz({id: alle[id]})
		if einer.dreiecke() <= leer.dreiecke():
			ohne_zeichen.append(String(id))
	_check(ohne_zeichen.is_empty() and alle.size() == 10, "jeder der zehn hat ein Zeichen %s" % [ohne_zeichen])
	var voll: Bausatz = kulisse_skript.trophaeen_bausatz(alle)
	_check(leer.dreiecke() > 0 and voll.dreiecke() <= 9000, "Dreiecke mit Hülle: leer %d, alle zehn %d" % [leer.dreiecke(), voll.dreiecke()])
	var kasten := voll.mesh().get_aabb()
	_check(kasten.end.y <= 2.0 and absf(kasten.position.x) <= halb.x + 0.3 and kasten.end.x <= halb.x + 0.3,
		"nichts ragt weit über die Platte hinaus (%s)" % kasten)
	var knoten: Node3D = kulisse_skript.trophaeen_knoten(alle)
	var knoten_leer: Node3D = kulisse_skript.trophaeen_knoten({})
	_check(knoten.get_child_count() == 2 and (knoten.get_child(0) as MeshInstance3D).mesh != (knoten_leer.get_child(0) as MeshInstance3D).mesh,
		"ein Objekt mit Körper und Hülle, nach einem Sieg neu gebacken")
	knoten.free()
	knoten_leer.free()


## Das alte Hub leitet weiter: ohne Helden Taverne, sonst Stadt (auch Gäste).
func _test_weiche() -> void:
	print("Weiche im alten Hub:")
	var menue = load("res://scripts/ui/main_menu.gd")
	_check(menue.weiche_ziel(true, false) == ZIELE[&"taverne"], "ohne Helden » Taverne")
	_check(menue.weiche_ziel(true, true) == ZIELE[&"taverne"], "ohne Helden (auch als Gast) » Taverne")
	_check(menue.weiche_ziel(false, true) == STADT, "Co-op-Gast » Stadt (gemeinsamer Platz)")
	_check(menue.weiche_ziel(false, false) == STADT, "sonst » Stadt")
	# Verlassen ist verlassen: Ein laufender eigener Lauf (Spiel im Dungeon
	# beendet, alter Stand mit pausiertem Lauf) führt zurück in den Dungeon.
	_check(menue.weiche_ziel(false, false, true) == DUNGEON, "laufender eigener Lauf » Dungeon")
	_check(menue.weiche_ziel(false, true, true) == STADT, "Co-op-Gast mit eigenem Lauf » Stadt (der Lauf wartet)")
	_check(menue.weiche_ziel(true, false, true) == ZIELE[&"taverne"], "ohne Helden » Taverne, auch mit Lauf")


## Stand der Kopftafel: Gold, tiefster Boss, Medaillen; nichts mehr von Karten.
func _test_stand_zeile(gs: Node) -> void:
	print("Stand-Zeile:")
	var stadt_skript = load("res://scripts/ui/stadt_scene.gd")
	var tiefste_vorher: int = gs.tiefste_ebene
	gs.tiefste_ebene = 0
	_check(stadt_skript.stand_text().contains(Loc.pick("Noch kein Boss besiegt", "No boss defeated yet")),
		"ohne Boss (%s)" % stadt_skript.stand_text())
	gs.tiefste_ebene = 27
	var text: String = stadt_skript.stand_text()
	_check(text.contains(Loc.pick("Tiefster Boss: Ebene 27", "Deepest boss: floor 27"))
		and text.contains("Gold %d" % gs.gold) and not text.contains(Loc.pick("Karten", "maps")),
		"nach dem Boss auf Ebene 27 (%s)" % text)
	gs.tiefste_ebene = tiefste_vorher


func _test_szene() -> void:
	print("Stadt-Szene:")
	var stadt: Node = load(STADT).instantiate()
	root.add_child(stadt)
	await _bilder(3)
	var kulisse: Node = stadt._kulisse
	_check(kulisse != null and kulisse.get_parent() == stadt, "Kulisse hängt in der Szene")
	var gebaut := 0
	for id in [&"taverne", &"haendler", &"schmiede", &"portal", &"lagerfeuer"]:
		var knoten: Node = kulisse.find_child(String(id), true, false)
		if knoten != null and knoten.get_child_count() > 6:
			gebaut += 1
	_check(gebaut == 5, "fünf Orte gebaut (%d)" % gebaut)
	_check(kulisse.find_child("Trophaeen", true, false) != null, "die Terrasse für die Trophäen steht")
	_check(kulisse._held != null and kulisse._held.is_inside_tree(), "Held steht auf dem Platz")
	_check(stadt.held_pos.distance_to(kulisse.tuer(&"portal")) < 0.01, "ohne Herkunft: Ankunft am Dungeon-Tor")
	_check(stadt._nah == &"portal" and stadt._schild.visible
		and stadt._schild.text.contains(Loc.pick("Dungeon-Tor", "Dungeon Gate"))
		and stadt._schild.text.contains(Loc.pick("Dungeon betreten", "Enter the dungeon")),
		"Schild „Dungeon-Tor“ mit „Dungeon betreten“ (%s)" % stadt._schild.text.replace("\n", " | "))
	_check(stadt._info.text == stadt.stand_text(), "Stand unter dem Titel (%s)" % stadt._info.text)

	var fokus_knoepfe := 0
	for k in stadt.find_children("*", "BaseButton", true, false):
		if (k as BaseButton).focus_mode != Control.FOCUS_NONE:
			fokus_knoepfe += 1
	_check(fokus_knoepfe == 0, "kein Stadt-Knopf nimmt den Tastatur-Fokus (%d)" % fokus_knoepfe)
	var fokus_autoload := root.get_node_or_null(^"Fokus")
	_check(fokus_autoload == null or fokus_autoload.bester_knopf(stadt) == null,
		"Fokus-Netz findet nichts zum Greifen — WASD bleibt beim Laufen")

	# WASD: S läuft nach Süden (+z), das Schild verschwindet abseits der Türen.
	stadt.held_pos = Vector2(-1.5, 2.8)
	var start: Vector2 = stadt.held_pos
	for i in 30:
		stadt.laufen(Vector2(0, 1), 1.0 / 60.0)
	_check(stadt.held_pos.y > start.y + 1.0 and absf(stadt.held_pos.x - start.x) < 0.001,
		"S läuft nach unten im Bild (%s → %s)" % [start, stadt.held_pos])
	_check(stadt._nah.is_empty() and not stadt._schild.visible, "abseits der Türen kein Schild")
	await _bilder(2)
	_check(kulisse._held.position.distance_to(Vector3(stadt.held_pos.x, 0, stadt.held_pos.y)) < 0.2,
		"Figur folgt der Position")
	# Gegen den Brunnen: schräg laufen gleitet an ihm entlang statt zu stecken.
	stadt.held_pos = Vector2(0.3, 3.0)
	for i in 120:
		stadt.laufen(Vector2(0.4, -1), 1.0 / 60.0)
	_check(stadt.frei(stadt.held_pos), "Held steht nie im Brunnen")
	_check(stadt.held_pos.y < 1.4, "gleitet am Brunnen vorbei (%s)" % stadt.held_pos)
	_check(stadt._klick_ziel_fuer(kulisse.ORTE[&"schmiede"]["pos"]) == kulisse.tuer(&"schmiede"),
		"Klick aufs Gebäude zielt auf seine Tür")
	_check(stadt._klick_ziel_fuer(kulisse.ORTE[&"lagerfeuer"]["pos"]) == kulisse.tuer(&"lagerfeuer"),
		"Klick aufs Lagerfeuer zielt davor")
	stadt.queue_free()
	await _bilder(2)


## Stadt → Gebäude (E) → Zurück → Stadt, Held vor derselben Tür.
func _test_rundgang() -> void:
	print("Rundgang: E öffnet das Menü, Zurück führt vor dieselbe Tür:")
	change_scene_to_file(STADT)
	await _bilder(4)
	for id in ZIELE:
		var stadt: Node = current_scene
		_check(stadt != null and stadt.scene_file_path == STADT, "%s: in der Stadt" % id)
		if stadt == null or stadt.scene_file_path != STADT:
			return
		stadt.held_pos = stadt._kulisse.tuer(id)
		stadt.laufen(Vector2.ZERO, 0.016)
		_check(stadt._nah == id and stadt._schild.visible, "%s: Schild vor der Tür" % id)
		_check(stadt._schild.text.begins_with(stadt.ort_name(id)), "%s: Schild nennt den Ort (%s)"
			% [id, stadt._schild.text.replace("\n", " | ")])
		stadt._unhandled_input(_taste_e())
		await _bilder(4)
		var menue: Node = current_scene
		_check(menue != null and menue.scene_file_path == ZIELE[id], "%s: E öffnet %s" % [id, ZIELE[id].get_file()])
		if menue == null or menue.scene_file_path != ZIELE[id]:
			return
		var zurueck: Button = null
		var reiter := 0
		for k in menue.find_children("*", "Button", true, false):
			var text := (k as Button).text
			if text.begins_with("‹ "):
				zurueck = k
			if text in [Loc.pick("Taverne", "Tavern"), Loc.pick("Händler & Alchemist", "Merchant & alchemist"),
					Loc.pick("Schmiede", "Smithy")]:
				reiter += 1
		_check(reiter == 0, "%s: keine Stadt-Reiter mehr" % id)
		_check(zurueck != null and zurueck.text == "‹ " + Loc.pick("Stadt", "Town"), "%s: Zurück heißt „Stadt“" % id)
		if zurueck == null:
			return
		zurueck.pressed.emit()
		await _bilder(4)
		var wieder: Node = current_scene
		_check(wieder != null and wieder.scene_file_path == STADT, "%s: Zurück führt in die Stadt" % id)
		if wieder == null or wieder.scene_file_path != STADT:
			return
		_check(wieder.held_pos.distance_to(wieder._kulisse.tuer(id)) < 0.01 and wieder._nah == id,
			"%s: Held steht vor der Tür, aus der er kam" % id)
	# Esc in einem Menü führt ebenfalls in die Stadt (EscWaechter = Zurück).
	current_scene.held_pos = current_scene._kulisse.tuer(&"taverne")
	current_scene._betreten(&"taverne")
	await _bilder(4)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await _bilder(4)
	_check(current_scene != null and current_scene.scene_file_path == STADT
		and current_scene._nah == &"taverne", "Esc in der Taverne: zurück vor die Taverne")
	_check(load("res://scripts/ui/stadt_scene.gd").herkunft == &"", "Herkunft nach dem Betreten wieder leer")


## Texte aller sichtbaren Zeilen (Labels) eines Fensters.
func _zeilen(wurzel: Node) -> Array[String]:
	var texte: Array[String] = []
	for l in wurzel.find_children("*", "Label", true, false):
		if (l as Label).is_visible_in_tree():
			texte.append((l as Label).text)
	return texte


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


## Sichtbare Knöpfe eines Fensters in Lesereihenfolge.
func _knopf_texte(wurzel: Node) -> Array[String]:
	var texte: Array[String] = []
	for k in wurzel.find_children("*", "Button", true, false):
		if (k as Button).is_visible_in_tree():
			texte.append((k as Button).text)
	return texte


## Dungeon-Tor ohne besiegten Boss: das Einstiegsfenster hat nichts zu wählen.
## Verlassen ist verlassen: Esc im Dungeon fragt nach und beendet den Lauf;
## danach stehen seine Zeilen im Einstiegsfenster.
func _test_portal(gs: Node) -> void:
	print("Dungeon-Tor:")
	gs.clear_run()
	gs.letzter_lauf = {}
	gs.tiefste_ebene = 0
	change_scene_to_file(STADT)
	await _bilder(4)
	var stadt: Node = current_scene
	stadt.held_pos = stadt._kulisse.tuer(&"portal")
	stadt.laufen(Vector2.ZERO, 0.016)
	await _taste(KEY_E)
	await _bilder(2)
	_check(current_scene == stadt and stadt.eigenes_fenster_offen(), "ohne Dungeon: E öffnet das Einstiegsfenster")
	if not stadt.fenster_offen():
		return
	var start: String = stadt.einstieg_knopf_text(0)
	var zurueck_text := Loc.pick("Zurück (Esc)", "Back (Esc)")
	_check(_knopf_texte(stadt._fenster) == ([start, zurueck_text] as Array[String]),
		"ohne besiegten Boss: nur Start ab Ebene 1 und Zurück %s" % [_knopf_texte(stadt._fenster)])
	var erste_zeilen := _zeilen(stadt._fenster)
	_check(erste_zeilen.has(Loc.pick("Noch kein Boss besiegt.", "No boss defeated yet."))
		and erste_zeilen.has(stadt.einstieg_vorschau_text(0)) and erste_zeilen.has(Loc.pick("Dungeon-Tor", "Dungeon Gate")),
		"Zeilen: Titel, „Noch kein Boss besiegt.“, Vorschau %s" % [erste_zeilen])
	_check(not "\n".join(erste_zeilen).contains(Loc.pick("Letzter Lauf", "Last run")), "ohne letzten Lauf keine Zeile dazu")
	_check(root.gui_get_focus_owner() == _knopf(stadt._fenster, start), "Fokus auf dem Start-Knopf")
	await _taste(KEY_D)
	_check(stadt.einstieg_ebene == 0, "D ohne Auswahl: es bleibt bei Ebene 1")
	await _taste(KEY_ESCAPE)
	_check(not stadt.fenster_offen() and gs.current_run.is_empty() and current_scene == stadt,
		"Esc schließt das Fenster, kein Lauf gestartet")
	# Verlassen ist verlassen: In der Stadt gibt es keinen laufenden Dungeon.
	# Steht hier doch einer (Randfall: nach einer Co-op-Sitzung als Gast), führt
	# das Tor ohne Wahl in ihn zurück — verlassen wird er dort mit Esc.
	if gs.party.size() < 2:
		gs.recruit("Zweite Probe", load("res://scripts/data/hero_library.gd").STARTER_LOADOUTS.keys()[0])
	_check(gs.party.size() >= 2, "zwei Helden für den Party-Zustand")
	if gs.party.size() < 2:
		return
	gs.first_time("dungeon")
	gs.start_run()
	gs.ebene_wechseln(1)
	gs.bilanz_add("xp", 40)
	var wunder: Combatant = gs.party[0]
	var gefallener: Combatant = gs.party[1]
	wunder.hp = maxi(1, wunder.max_hp / 2)
	gefallener.hp = 0
	_check(gs.eigener_lauf_aktiv(), "ein eigener Lauf läuft")
	_vor_ort_e(stadt, &"portal")
	await _bilder(6)
	var dungeon: Node = current_scene
	_check(dungeon != null and dungeon.scene_file_path == DUNGEON,
		"laufender Lauf: das Tor führt ohne Wahl zurück in den Dungeon")
	if dungeon == null or dungeon.scene_file_path != DUNGEON:
		return
	_check(wunder.hp < wunder.max_hp and not gefallener.is_alive(), "der Weg zurück in den Dungeon heilt nicht")
	# Esc im Dungeon: erst die Rückfrage, der Lauf läuft noch.
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	dungeon._unhandled_input(esc)
	await _bilder(2)
	_check(dungeon.verlassen_offen() and not gs.current_run.is_empty() and current_scene == dungeon,
		"Esc im Dungeon: Rückfrage statt Szenenwechsel, der Lauf läuft noch")
	if not dungeon.verlassen_offen():
		return
	var bleiben := _knopf(dungeon._verlassen_fenster, Loc.pick("Zurück", "Back"))
	var gehen := _knopf(dungeon._verlassen_fenster, Loc.pick("Dungeon verlassen", "Leave the dungeon"))
	_check(bleiben != null and gehen != null and dungeon.get_viewport().gui_get_focus_owner() == bleiben,
		"Rückfrage: „Zurück“ (Vorfokus) und „Dungeon verlassen“")
	var texte := _zeilen(dungeon._verlassen_fenster)
	var fehlend: Array[String] = []
	for zeile in gs.lauf_ende_zeilen():
		if not texte.has(zeile):
			fehlend.append(zeile)
	_check(fehlend.is_empty() and texte.has(Loc.pick("Die Party wird geheilt.", "The party is healed."))
		and "\n".join(texte).contains(Loc.pick("Der Lauf endet.", "The run ends.")),
		"Rückfrage sagt sachlich, was das Verlassen bedeutet — fehlend: %s" % [fehlend])
	_check(not "\n".join(texte).contains(Loc.pick("Serie", "Streak")), "ohne Serie keine Zeile zur Serie")
	# Solange die Rückfrage offen ist, steht der Held.
	var stelle: Vector2 = dungeon.player_pos
	Input.action_press(&"move_right")
	dungeon._process(0.05)
	Input.action_release(&"move_right")
	_check(dungeon.player_pos == stelle, "offene Rückfrage: der Held steht")
	dungeon._unhandled_input(esc)
	await _bilder(2)
	_check(not dungeon.verlassen_offen() and current_scene == dungeon and not gs.current_run.is_empty()
		and wunder.hp < wunder.max_hp, "Esc in der Rückfrage: zurück ins Spiel, Lauf und Wunden bleiben")
	dungeon._unhandled_input(esc)
	await _bilder(2)
	_check(dungeon.verlassen_offen(), "Esc öffnet die Rückfrage erneut")
	if not dungeon.verlassen_offen():
		return
	_knopf(dungeon._verlassen_fenster, Loc.pick("Dungeon verlassen", "Leave the dungeon")).pressed.emit()
	_check(gs.current_run.is_empty() and wunder.hp == wunder.max_hp and gefallener.is_alive(),
		"„Dungeon verlassen“ beendet den Lauf über clear_run: Party geheilt")
	_check(String(gs.letzter_lauf.get("ausgang", "")) == "abbruch" and int(gs.letzter_lauf.get("ebene", 0)) == 2,
		"der verlassene Lauf ist als letzter Lauf gemerkt (Ausgang „beendet“, Ebene 2)")
	await _bilder(8)  # über die Weiche in die Stadt
	stadt = current_scene
	_check(stadt != null and stadt.scene_file_path == STADT and stadt._nah == &"portal",
		"danach steht der Held in der Stadt am Dungeon-Tor")
	if stadt == null or stadt.scene_file_path != STADT:
		return
	_vor_ort_e(stadt, &"portal")
	await _bilder(2)
	# Ohne laufenden Dungeon: die Zeilen des letzten Laufs über dem Start-Knopf.
	_check(stadt.fenster_offen(), "das Einstiegsfenster zeigt den letzten Lauf")
	if not stadt.fenster_offen():
		return
	texte = _zeilen(stadt._fenster)
	var letzter: Array[String] = gs.lauf_zeilen(gs.letzter_lauf)
	fehlend = []
	for zeile in letzter.slice(1):
		if not texte.has(zeile):
			fehlend.append(zeile)
	_check(fehlend.is_empty() and texte.has(Loc.pick("Letzter Lauf: ", "Last run: ") + letzter[0])
		and letzter[0] == Loc.pick("Einstieg ab Ebene 1", "Entered at floor 1") and "\n".join(texte).contains("+40 XP"),
		"letzter Lauf mit Einstieg, Ebene, Ausgang und Bilanz — fehlend: %s" % [fehlend])
	_check(_held_frei(stadt), "Einstiegsfenster verdeckt den Helden nicht")
	_check(not stadt._info.text.contains("HP"), "die Kopftafel bleibt beim Stand (kein Party-Zustand)")
	# Fenster hält den Helden an und schluckt E.
	var vorher: Vector2 = stadt.held_pos
	stadt._process(0.5)
	stadt._unhandled_input(_taste_e())
	_check(stadt.held_pos == vorher and stadt.fenster_offen(), "offenes Fenster: Held steht, E am Platz wirkt nicht")
	_check(_knopf(stadt._fenster, Loc.pick("Dungeon fortsetzen", "Resume dungeon")) == null
		and _knopf(stadt._fenster, Loc.pick("Lauf beenden", "End run")) == null, "kein „Fortsetzen“, kein „Lauf beenden“")
	# Ein Stand aus der Zeit der Karten nennt keinen Einstieg.
	stadt._esc()
	await _bilder(1)
	gs.letzter_lauf = {"ebene": 7, "ausgang": "niederlage", "bilanz": {}, "karte": "Alte Karte", "ende_s": 0.0}
	_vor_ort_e(stadt, &"portal")
	await _bilder(2)
	texte = _zeilen(stadt._fenster) if stadt.fenster_offen() else ([] as Array[String])
	_check(texte.has(Loc.pick("Letzter Lauf", "Last run")) and "\n".join(texte).contains(Loc.pick("Erreicht: Ebene 7", "Reached: floor 7"))
		and not "\n".join(texte).contains("Alte Karte"), "Lauf aus einem alten Stand: ohne Einstieg und Kartenname %s" % [texte])
	stadt._esc()
	await _bilder(1)
	gs.clear_run()
	gs.letzter_lauf = {}


## Einstieg wählen, wenn Bosse besiegt sind: A/D auf dem Start-Knopf, ‹ › für
## die Maus, Sprünge an beide Enden; überall gelten nur erlaubte Einstiege.
## Der Start beginnt den Lauf genau dort, mit voller Party.
func _test_einstieg(gs: Node) -> void:
	print("Einstiegsfenster mit Auswahl:")
	gs.letzter_lauf = {}
	gs.tiefste_ebene = 9
	gs.grosse_bosse = {}
	change_scene_to_file(STADT)
	await _bilder(4)
	var stadt: Node = current_scene
	_vor_ort_e(stadt, &"portal")
	await _bilder(2)
	_check(stadt.fenster_offen(), "das Einstiegsfenster ist offen")
	if not stadt.fenster_offen():
		return
	var tief := Loc.pick("Tiefster Einstieg (10)", "Deepest entry (10)")
	var knoepfe := _knopf_texte(stadt._fenster)
	_check(knoepfe == (["‹", stadt.einstieg_knopf_text(gs.einstieg_vorgabe()), "›", Loc.pick("Ebene 1", "Floor 1"), tief,
		Loc.pick("Zurück (Esc)", "Back (Esc)")] as Array[String]), "Auswahl, Sprünge und Zurück %s" % [knoepfe])
	_check(_zeilen(stadt._fenster).has(Loc.pick("Tiefster besiegter Boss: Ebene 9", "Deepest boss defeated: floor 9")),
		"der tiefste besiegte Boss steht da")
	_check(_zeilen(stadt._fenster).has(Loc.pick("Nächster großer Boss: Ebene 15 · Die Blinde Ahnin", "Next great boss: floor 15 · The Blind Ancestress")),
		"der nächste große Boss steht da")
	# Vorgabe: der tiefste Einstieg, dessen Gegnerstufe der Party-Schnitt trägt.
	var schnitt: int = gs.average_party_level()
	var erwartet := 0
	for ebene in [0, 3, 6, 9]:
		if HauptDungeon.stufe(ebene) <= schnitt:
			erwartet = ebene
	_check(stadt.einstieg_ebene == erwartet, "Vorgabe nach dem Party-Schnitt %d: Ebene %d" % [schnitt, stadt.einstieg_ebene + 1])
	var start: Button = stadt._einstieg_knopf
	_check(root.gui_get_focus_owner() == start, "Fokus auf dem Start-Knopf")
	# A bis über den Anfang hinaus, dann D durch alle Einstiege und übers Ende.
	for i in 4:
		await _taste(KEY_A)
	_check(stadt.einstieg_ebene == 0 and root.gui_get_focus_owner() == start, "A am Anfang: bleibt bei Ebene 1, Fokus bleibt")
	var reihe: Array[int] = []
	var passt := true
	for i in 5:
		await _taste(KEY_D)
		reihe.append(stadt.einstieg_ebene)
		passt = passt and start.text == stadt.einstieg_knopf_text(stadt.einstieg_ebene) \
			and stadt._einstieg_vorschau.text == stadt.einstieg_vorschau_text(stadt.einstieg_ebene) \
			and root.gui_get_focus_owner() == start
	_check(reihe == ([3, 6, 9, 9, 9] as Array[int]), "D geht je einen Abschnitt weiter und hält am tiefsten Einstieg %s" % [reihe])
	_check(passt, "Knopf und Vorschau ziehen mit, der Fokus bleibt auf dem Start-Knopf")
	_check(stadt._einstieg_vorschau.text.contains(Loc.pick("Gegnerstufe %d", "Enemy tier %d") % HauptDungeon.stufe(9))
		and stadt._einstieg_vorschau.text.contains(Loc.pick("Boss auf Ebene 12", "boss on floor 12")),
		"Vorschau nennt Gegnerstufe und nächsten Boss (%s)" % stadt._einstieg_vorschau.text)
	_knopf(stadt._fenster, "‹").pressed.emit()
	_check(stadt.einstieg_ebene == 6, "‹ geht einen Einstieg zurück")
	_knopf(stadt._fenster, "›").pressed.emit()
	_check(stadt.einstieg_ebene == 9, "› geht einen Einstieg weiter")
	await _taste(KEY_S)
	_check(root.gui_get_focus_owner() == _knopf(stadt._fenster, Loc.pick("Ebene 1", "Floor 1"))
		or root.gui_get_focus_owner() == _knopf(stadt._fenster, tief), "S führt zu den Sprungknöpfen")
	_knopf(stadt._fenster, Loc.pick("Ebene 1", "Floor 1")).pressed.emit()
	await _bilder(1)
	_check(stadt.einstieg_ebene == 0 and root.gui_get_focus_owner() == start, "„Ebene 1“ springt an den Anfang, Fokus zurück auf Start")
	_knopf(stadt._fenster, tief).pressed.emit()
	await _bilder(1)
	_check(stadt.einstieg_ebene == 9 and root.gui_get_focus_owner() == start, "„Tiefster Einstieg“ springt ans Ende")
	await _taste(KEY_A)
	_check(stadt.einstieg_ebene == 6 and _held_frei(stadt), "A zurück auf Ebene 7; das Fenster verdeckt den Helden nicht")
	# E startet genau dort; der Start heilt.
	gs.party[0].hp = 1
	await _taste(KEY_E)
	await _bilder(6)
	_check(current_scene != null and current_scene.scene_file_path == DUNGEON
		and int(gs.current_run.get("floor", -1)) == 6 and int(current_scene.get("floor_index")) == 6,
		"E startet den Lauf auf Ebene 7")
	_check(gs.party[0].hp == gs.party[0].max_hp and gs.tiefste_ebene == 9, "der Start heilt und lässt den tiefsten Einstieg stehen")
	# Für die KI-Brücke: an den Ort stellen und öffnen, was E dort öffnet.
	gs.clear_run()
	gs.letzter_lauf = {}
	change_scene_to_file(STADT)
	await _bilder(4)
	stadt = current_scene
	stadt.held_pos = Vector2(-1.5, 2.8)
	_check(not stadt.ki_gehe_zu(&"burg") and not stadt.fenster_offen(), "KI-Brücke: unbekannter Ort abgelehnt")
	_check(stadt.ki_gehe_zu(&"portal") and stadt.eigenes_fenster_offen() and stadt._nah == &"portal",
		"KI-Brücke: ans Dungeon-Tor stellen öffnet das Einstiegsfenster")
	_check(not stadt.ki_gehe_zu(&"taverne"), "KI-Brücke: bei offenem Fenster abgelehnt")
	stadt._esc()
	await _bilder(1)
	# Zeilen zu den großen Bossen und die Vorschau auf ihre Ebenen.
	gs.tiefste_ebene = 72
	_check(stadt.grosse_bosse_zeilen() == ([Loc.pick("Nächster großer Boss: Ebene 75 · Der Glockenwächter", "Next great boss: floor 75 · The Bell Warden"),
		Loc.pick("Offen: Ebene 15, 30, 45, 60", "Open: floors 15, 30, 45, 60")] as Array[String]),
		"tiefer Einstieg ohne Siege: nächster und offene davor %s" % [stadt.grosse_bosse_zeilen()])
	_check(stadt.einstieg_vorschau_text(72).contains(Loc.pick("Großer Boss auf Ebene 75", "great boss on floor 75"))
		and stadt.einstieg_vorschau_text(75).ends_with(Loc.pick("  Boss auf Ebene 78", "  boss on floor 78")),
		"Vorschau nennt den großen Boss (%s)" % stadt.einstieg_vorschau_text(72))
	for id in [&"ahnin", &"koenig", &"schmied"]:
		gs.grosse_bosse[id] = {"zeit": 1, "level": 1}
	_check(stadt.grosse_bosse_zeilen().size() == 2 and stadt.grosse_bosse_zeilen()[1] == Loc.pick("Offen: Ebene 60", "Open: floor 60"),
		"nur noch einer davor offen")
	for id in GrosseBosse.REIHE:
		gs.grosse_bosse[id] = {"zeit": 1, "level": 1}
	_check(stadt.grosse_bosse_zeilen().is_empty(), "alle zehn besiegt: keine Zeile")
	gs.grosse_bosse = {}
	gs.tiefste_ebene = 0


## Co-op-Gast am Dungeon-Tor: ohne Dungeon des Hosts ein Hinweis, mit Dungeon
## der Beitritt; ist der Host in einer Portal-Karte, geht der Beitritt nicht.
func _test_gast_tor(gs: Node) -> void:
	print("Dungeon-Tor als Co-op-Gast:")
	var net: Node = root.get_node("Net")
	change_scene_to_file(STADT)
	await _bilder(4)
	var stadt: Node = current_scene
	stadt.held_pos = stadt._kulisse.tuer(&"portal")
	stadt.laufen(Vector2.ZERO, 0.016)
	var rolle_vorher: int = net.role
	var angebot_vorher: Dictionary = net._offener_dungeon
	for fall in [["leer", {}], ["offen", {"host": "Aldric", "ebene": 6, "in_portal": false}],
			["portal", {"host": "Aldric", "ebene": 6, "in_portal": true}]]:
		net.role = net.Role.GUEST
		net._offener_dungeon = fall[1]
		stadt._unhandled_input(_taste_e())
		net.role = rolle_vorher
		var offen: bool = stadt.eigenes_fenster_offen()
		var knoepfe := _knopf_texte(stadt._fenster) if offen else ([] as Array[String])
		var zeilen := "\n".join(_zeilen(stadt._fenster)) if offen else ""
		var beitreten := Loc.pick("Dungeon von Aldric beitreten", "Join Aldric's dungeon")
		match fall[0]:
			"leer":
				_check(offen and knoepfe.size() == 1 and zeilen.contains(Loc.pick("keinen Dungeon geöffnet", "no dungeon open")),
					"ohne Dungeon des Hosts: Hinweis, nur Zurück")
			"offen":
				_check(offen and knoepfe.has(beitreten) and zeilen.contains(Loc.pick("Ebene 7", "Floor 7")),
					"Dungeon des Hosts offen: Beitritt auf Ebene 7 %s" % [knoepfe])
			"portal":
				_check(offen and not knoepfe.has(beitreten) and knoepfe.size() == 1
					and zeilen.contains(Loc.pick("Portal-Karte", "portal map")), "Host in einer Portal-Karte: kein Beitritt, mit Grund")
		stadt._esc()
		await _bilder(1)
	net._offener_dungeon = angebot_vorher
	_check(gs.current_run.is_empty(), "als Gast startet das Tor keinen eigenen Lauf")


## Spiel im Dungeon beendet (oder alter Stand mit pausiertem Lauf): „Titel »
## Fortsetzen“ und „Spielstand laden“ führen über das alte Hub — die Weiche
## bringt den Spieler zurück in den Dungeon statt mit offenem Lauf in die Stadt.
func _test_start_im_dungeon(gs: Node) -> void:
	print("Start mit laufendem Dungeon:")
	gs.first_time("dungeon")
	gs.start_run()
	gs.ebene_wechseln(1)
	var held: Combatant = gs.party[0]
	held.hp = maxi(1, held.max_hp / 2)
	change_scene_to_file(HUB)
	await _bilder(8)
	_check(current_scene != null and current_scene.scene_file_path == DUNGEON and int(current_scene.get("floor_index")) == 1,
		"laufender Lauf: das Hub führt in den Dungeon (Ebene 2)")
	_check(held.hp < held.max_hp and not gs.current_run.is_empty(), "ohne Heilung, der Lauf läuft weiter")
	gs.clear_run()
	gs.letzter_lauf = {}
	change_scene_to_file(HUB)
	await _bilder(8)
	_check(current_scene != null and current_scene.scene_file_path == STADT, "ohne Lauf: das Hub führt in die Stadt")


## Lagerfeuer: Wahl Werkstatt / Ausrüstung, zurück steht der Held am Feuer.
func _test_lagerfeuer() -> void:
	print("Lagerfeuer:")
	for paar in [[Loc.pick("Skill-Werkstatt", "Skill workshop"), WERKSTATT],
			[Loc.pick("Ausrüstung & Inventar", "Equipment & inventory"), INVENTAR]]:
		change_scene_to_file(STADT)
		await _bilder(4)
		var stadt: Node = current_scene
		_vor_ort_e(stadt, &"lagerfeuer")
		await _bilder(2)
		_check(stadt.fenster_offen(), "E am Lagerfeuer: Wahlfenster")
		if not stadt.fenster_offen():
			return
		_check(_held_frei(stadt), "Wahlfenster verdeckt den Helden nicht")
		var knopf := _knopf(stadt._fenster, paar[0])
		_check(knopf != null, "Wahl enthält „%s“" % paar[0])
		if knopf == null:
			return
		knopf.pressed.emit()
		await _bilder(4)
		_check(current_scene != null and current_scene.scene_file_path == paar[1], "„%s“ öffnet %s" % [paar[0], paar[1].get_file()])
		if current_scene == null or current_scene.scene_file_path != paar[1]:
			return
		var zurueck := _knopf(current_scene, "‹ ")
		_check(zurueck != null and zurueck.text == "‹ " + Loc.pick("Stadt", "Town"), "%s: Zurück heißt „Stadt“" % paar[1].get_file())
		if zurueck == null:
			return
		zurueck.pressed.emit()
		await _bilder(6)
		_check(current_scene != null and current_scene.scene_file_path == STADT and current_scene._nah == &"lagerfeuer",
			"%s » Zurück: Held steht am Lagerfeuer" % paar[1].get_file())


## Die Tafel des offenen Fensters (oder null).
func _tafel(stadt: Node) -> Control:
	var tafel: Control = null
	for kind in stadt._fenster.get_children():
		if kind is PanelContainer:
			tafel = kind
	return tafel


## Der Held (Kopf bis Füße auf dem Bildschirm) liegt außerhalb der Fenstertafel.
func _held_frei(stadt: Node) -> bool:
	var tafel := _tafel(stadt)
	if tafel == null:
		return false
	var rahmen: Rect2 = tafel.get_global_rect()
	var kulisse: Control = stadt._kulisse
	kulisse.springen(kulisse.held_pos, Vector2(0, 1))  # Kamera ohne Nachlauf
	var kamera: Camera3D = kulisse._kamera
	var vp: SubViewport = kulisse._vp
	var massstab := kulisse.size / Vector2(vp.size)
	var fuss := Vector3(kulisse.held_pos.x, 0.0, kulisse.held_pos.y)
	for hoehe in [0.0, 0.5, 1.0]:
		var punkt := kulisse.global_position + kamera.unproject_position(fuss + Vector3(0, hoehe, 0)) * massstab
		if rahmen.has_point(punkt):
			return false
	return true


## Kopfzeile: Titel und Stand auf einer Holztafel, Tafel endet vor dem Menü-Knopf.
func _test_kopf_tafel() -> void:
	print("Kopftafel:")
	change_scene_to_file(STADT)
	await _bilder(4)
	var stadt: Node = current_scene
	var tafel: PanelContainer = stadt._kopf_tafel
	_check(tafel != null and stadt._info.get_parent().get_parent() == tafel, "Stand liegt auf der Kopftafel")
	if tafel == null:
		return
	_check(tafel.size.x < stadt.get_viewport().get_visible_rect().size.x * 0.5,
		"Kopftafel nur so breit wie ihr Text (%d px)" % tafel.size.x)


## Co-op: Mitspieler auf dem Platz — Figur erscheint, gleitet, zeigt das
## Gebäude im Schild und verschwindet, wenn er den Platz verlässt.
func _test_mitspieler() -> void:
	print("Co-op: Mitspieler in der Stadt:")
	change_scene_to_file(STADT)
	await _bilder(4)
	var stadt: Node = current_scene
	var net: Node = root.get_node("Net")
	var px: float = net.STADT_PX
	net.remote_players["Mira"] = {"pos": Vector2(2.0, 3.0) * px, "floor": net.ORT_STADT, "tile": -1,
		"blick": 0.5, "aus": {}, "drin": ""}
	var kulisse: Node = stadt._kulisse
	kulisse.mitspieler_setzen(stadt.mitspieler_ziele(), 0.016)
	var pos: Dictionary = kulisse.mitspieler_positionen()
	_check(pos.has("Mira") and (pos["Mira"] as Vector2).is_equal_approx(Vector2(2.0, 3.0)),
		"Mitspieler erscheint an seiner Stelle (%s)" % [pos])
	net.remote_players["Mira"]["pos"] = Vector2(2.5, 3.0) * px
	kulisse.mitspieler_setzen(stadt.mitspieler_ziele(), 0.05)
	var x: float = (kulisse.mitspieler_positionen()["Mira"] as Vector2).x
	_check(x > 2.0 and x < 2.5, "er gleitet zum neuen Ziel statt zu springen (x = %.2f)" % x)
	net.remote_players["Mira"]["drin"] = "schmiede"
	kulisse.mitspieler_setzen(stadt.mitspieler_ziele(), 0.016)
	var schild: Label3D = kulisse._mitspieler["Mira"]["schild"]
	_check(schild.text == "Mira · " + stadt.ort_name(&"schmiede"), "Schild zeigt das Gebäude („%s“)" % schild.text)
	net.remote_players["Mira"]["floor"] = 0  # jetzt im Dungeon
	kulisse.mitspieler_setzen(stadt.mitspieler_ziele(), 0.016)
	_check(kulisse.mitspieler_positionen().is_empty(), "verlässt er den Platz, verschwindet die Figur")
	net.remote_players.clear()
	unload_current_scene()
	await _bilder(2)


## Stadt-Menü (Esc): hält an, Lexikon kehrt an dieselbe Stelle zurück.
func _test_stadt_menue() -> void:
	print("Stadt-Menü:")
	change_scene_to_file(STADT)
	await _bilder(4)
	var stadt: Node = current_scene
	stadt.held_pos = Vector2(1.5, 3.5)
	stadt.laufen(Vector2.ZERO, 0.016)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await _bilder(2)
	_check(stadt.fenster_offen(), "Esc öffnet das Stadt-Menü")
	if not stadt.fenster_offen():
		return
	var texte: Array[String] = []
	for k in stadt._fenster.find_children("*", "Button", true, false):
		texte.append((k as Button).text)
	_check(" | ".join(texte) == " | ".join([Loc.pick("Lexikon", "Encyclopedia"), Loc.pick("Speichern", "Save"),
		Loc.pick("Hauptmenü", "Main menu"), Loc.pick("Zurück (Esc)", "Back (Esc)")]), "Knöpfe %s" % [texte])
	var speichern := _knopf(stadt._fenster, Loc.pick("Speichern", "Save"))
	speichern.pressed.emit()
	_check(speichern.text == Loc.pick("Fehler!", "Failed!") and stadt.fenster_offen(),
		"Speichern meldet sich im Knopf (gesperrter Test-Slot: Fehler), Fenster bleibt")
	root.push_input(esc)
	await _bilder(2)
	_check(not stadt.fenster_offen(), "Esc schließt das Stadt-Menü wieder")
	stadt.stadt_menue_zeigen()
	await _bilder(1)
	_knopf(stadt._fenster, Loc.pick("Lexikon", "Encyclopedia")).pressed.emit()
	await _bilder(4)
	_check(current_scene != null and current_scene.scene_file_path == LEXIKON, "Lexikon öffnet sich")
	if current_scene == null or current_scene.scene_file_path != LEXIKON:
		return
	var lex_zurueck := _knopf(current_scene, "‹ ")
	_check(lex_zurueck != null and lex_zurueck.text == "‹ " + Loc.pick("Stadt", "Town"), "Lexikon: Zurück heißt „Stadt“")
	lex_zurueck.pressed.emit()
	await _bilder(6)
	_check(current_scene != null and current_scene.scene_file_path == STADT
		and current_scene.held_pos.distance_to(Vector2(1.5, 3.5)) < 0.01, "zurück aus dem Lexikon: dieselbe Stelle")


## Ein Hinweis (Willkommen, Laden) hält den Helden an; Esc öffnet nichts darunter.
func _test_hinweis_haelt_an() -> void:
	print("Hinweis hält den Helden an:")
	change_scene_to_file(STADT)
	await _bilder(4)
	var stadt: Node = current_scene
	stadt.held_pos = Vector2(-1.5, 2.8)
	stadt.laufen(Vector2.ZERO, 0.016)
	load("res://scripts/ui/ui_theme.gd").show_hint(stadt, "Test", "Hinweis")
	await _bilder(2)
	_check(stadt.hinweis_offen() and stadt.fenster_offen(), "Hinweis zählt als offenes Fenster")
	var vorher: Vector2 = stadt.held_pos
	Input.action_press(&"move_down")
	stadt._process(0.5)
	Input.action_release(&"move_down")
	_check(stadt.held_pos == vorher, "WASD läuft nicht hinter dem Hinweis")
	stadt._esc()
	await _bilder(1)
	_check(not is_instance_valid(stadt._fenster), "Esc öffnet kein Stadt-Menü unter dem Hinweis")
	var ok := _knopf(stadt, "OK")
	_check(ok != null, "Hinweis hat einen OK-Knopf")
	if ok == null:
		return
	ok.pressed.emit()
	await _bilder(2)
	_check(not stadt.hinweis_offen(), "OK schließt den Hinweis")
	Input.action_press(&"move_down")
	stadt._process(0.5)
	Input.action_release(&"move_down")
	_check(stadt.held_pos.y > vorher.y, "danach läuft der Held wieder (%s → %s)" % [vorher, stadt.held_pos])


## Quelltext: Stadt-Reiter entfernt, Gast-Ansicht hat weiter den Stadt-Knopf.
func _test_quelltext() -> void:
	print("Quelltext:")
	var ui_theme := FileAccess.get_file_as_string("res://scripts/ui/ui_theme.gd")
	_check(not ui_theme.contains("func town_tabs"), "UiTheme.town_tabs entfernt")
	for pfad in ["res://scripts/ui/tavern_scene.gd", "res://scripts/ui/shop_scene.gd", "res://scripts/ui/smith_scene.gd"]:
		var text := FileAccess.get_file_as_string(pfad)
		_check(not text.contains("town_tabs") and text.contains("StadtSzene.zurueck("),
			"%s: ohne Reiter, Zurück in die Stadt" % pfad.get_file())
	var menue := FileAccess.get_file_as_string("res://scripts/ui/main_menu.gd")
	_check(menue.contains("weiche_ziel") and not menue.contains("_build_hero_creation")
		and not menue.contains("_menu_button"), "altes Hub ist nur noch die Weiche (keine tote Gast-Ansicht)")
