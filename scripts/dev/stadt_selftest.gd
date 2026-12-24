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
## Kein Knopf des Platzes nimmt den Tastatur-Fokus. Dazu der Willkommenstext, die
## Trank-Zeile am Tor (auch als Co-op-Gast), der Fünferkauf beim Händler,
## „Fehlendes Material kaufen“ in der Schmiede und der Scrollstand langer Listen
## nach einem Neuaufbau (UiTheme.fokus_retten). Doppeldruck nach „Auf die Bank“,
## „In die Party“, nach dem Löschen und Kopieren eines Spielstands, nach dem letzten Trank
## der Alchemie, nach Materialkauf und Schmieden: kostet, schreibt und löscht nichts.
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
		# Ohne Fenster ist das Bild quadratisch: hier zählt die echte Höhe (Scroll-Listen).
		var fenster_vorher := root.size
		root.size = Vector2i(1280, 720)
		await _bilder(2)
		_check(root.get_visible_rect().size == Vector2(1280, 720), "Bild 1280×720 (%s)" % root.get_visible_rect().size)
		await _test_willkommen(gs)
		await _test_traenke_zeile(gs)
		await _test_haendler_kauf(gs)
		await _test_haendler_preis(gs)
		await _test_doppeldruck_alchemie(gs)
		await _test_doppeldruck_medaillen(gs)
		await _test_schmiede_material(gs)
		await _test_doppeldruck_schmiede(gs)
		await _test_fokus_in_listen(gs)
		await _test_doppeldruck_taverne(gs)
		await _test_doppeldruck_spielstaende(gs)
		root.size = fenster_vorher
		await _test_start_im_dungeon(gs)
		await _test_lagerfeuer()
		await _test_stadt_menue()
		await _test_mitspieler()
		await _test_kopf_tafel()
		await _test_hinweis_haelt_an()
		await _test_boss_wahl(gs)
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


## Willkommenstext: Bedienung und die fünf Orte in rund 45 Wörtern, einmal je
## Spielstand, ganz im Bild.
func _test_willkommen(gs: Node) -> void:
	print("Willkommenstext:")
	var sprache := Loc.language
	for s in ["de", "en"]:
		Loc.set_language(s)
		gs.hints_seen.erase("menu")
		change_scene_to_file(STADT)
		await _bilder(6)
		var stadt: Node = current_scene
		var text: String = stadt.willkommen_text()
		var woerter := text.replace("\n", " ").replace("·", " ").split(" ", false).size()
		_check(woerter <= 50 and not text.contains("Loop") and not text.contains("%"), "%s: %d Wörter" % [s, woerter])
		var fehlend: Array[String] = []
		for teil in ["WASD", "[E]", Loc.pick("DUNGEON-TOR", "DUNGEON GATE"), Loc.pick("TAVERNE", "TAVERN"),
				Loc.pick("HÄNDLER", "MERCHANT"), Loc.pick("SCHMIEDE", "SMITHY"), Loc.pick("LAGERFEUER", "CAMPFIRE")]:
			if not text.contains(teil):
				fehlend.append(teil)
		_check(fehlend.is_empty(), "%s: Laufen, E und alle fünf Orte — fehlend: %s" % [s, fehlend])
		var bild := root.get_visible_rect()
		var ok := _knopf(stadt, "OK")
		_check(_zeilen(stadt).has(text) and ok != null and bild.encloses(ok.get_global_rect()) and _raus(stadt, bild).is_empty(),
			"%s: der Hinweis steht ganz im Bild %s" % [s, _raus(stadt, bild)])
		if ok != null:
			ok.pressed.emit()
		await _bilder(2)
	Loc.set_language(sprache)
	change_scene_to_file(STADT)
	await _bilder(6)
	_check(not current_scene.hinweis_offen(), "zweiter Besuch: kein Willkommen mehr")


## Einstiegsfenster: Tränke je eigenem Helden und im Vorrat. Der Host zählt die Kopie
## eines Gast-Helden nicht mit, der Gast nur den mitgebrachten Helden.
func _test_traenke_zeile(gs: Node) -> void:
	print("Trank-Zeile am Dungeon-Tor:")
	if gs.party.size() < 2:
		gs.recruit("Zweite Probe", load("res://scripts/data/hero_library.gd").STARTER_LOADOUTS.keys()[0])
	var net: Node = root.get_node("Net")
	var erster: Combatant = gs.party[0]
	var zweiter: Combatant = gs.party[1]
	var items_vorher := [erster.items.duplicate(), zweiter.items.duplicate()]
	var vorrat_vorher: Dictionary = gs.consumables.duplicate()
	erster.items.assign([&"heiltrank", &"heiltrank", &"manatrank"])
	zweiter.items.clear()
	gs.consumables.clear()
	gs.add_consumable(&"heiltrank", 5)
	gs.add_consumable(&"gegengift", 1)
	change_scene_to_file(STADT)
	await _bilder(4)
	var stadt: Node = current_scene
	var kopf := Loc.pick("Tränke im Inventar: ", "Potions in inventory: ")
	var vorrat := Loc.pick("Vorrat:\u00a06", "Stock:\u00a06")
	var beide := "%s%s\u00a03  ·  %s\u00a00  ·  %s" % [kopf, erster.display_name, zweiter.display_name, vorrat]
	_vor_ort_e(stadt, &"portal")
	await _bilder(2)
	_check(stadt.eigenes_fenster_offen() and _zeilen(stadt._fenster).has(beide), "das Einstiegsfenster zeigt „%s“" % beide)
	stadt._esc()
	await _bilder(1)
	zweiter.set_meta(&"guest_peer", 5)
	_check(stadt.traenke_zeile() == "%s%s\u00a03  ·  %s" % [kopf, erster.display_name, vorrat], "Host: ohne den Helden des Gasts")
	zweiter.remove_meta(&"guest_peer")
	var rolle_vorher: int = net.role
	var name_vorher: String = net._my_hero_name
	var angebot_vorher: Dictionary = net._offener_dungeon
	net.role = net.Role.GUEST
	net._my_hero_name = zweiter.display_name
	net._offener_dungeon = {"host": "Aldric", "ebene": 6, "in_portal": false}
	stadt._unhandled_input(_taste_e())
	net.role = rolle_vorher
	net._my_hero_name = name_vorher
	net._offener_dungeon = angebot_vorher
	_check(stadt.eigenes_fenster_offen() and _zeilen(stadt._fenster).has("%s%s\u00a00  ·  %s" % [kopf, zweiter.display_name, vorrat]),
		"Gast: der mitgebrachte Held und der eigene Vorrat %s" % [_zeilen(stadt._fenster) if stadt.eigenes_fenster_offen() else []])
	stadt._esc()
	await _bilder(1)
	erster.items.assign(items_vorher[0])
	zweiter.items.assign(items_vorher[1])
	gs.consumables.clear()
	gs.consumables.merge(vorrat_vorher)


## Händler: Satz zum Vorrat, 1× und 5× je Trank, alles per Tastatur. Der Fokus bleibt
## bei der gekauften Ware, auch wenn das Gold für die Menge nicht mehr reicht.
func _test_haendler_kauf(gs: Node) -> void:
	print("Händler: Tränke einzeln und zu fünft:")
	var gold_vorher: int = gs.gold
	var vorrat_vorher: Dictionary = gs.consumables.duplicate()
	var ware := &"grosser_heiltrank"
	var preis: int = gs.trank_preis(ConsumableLibrary.get_def(ware))
	gs.consumables.clear()
	gs.gold = preis * 6 + 1
	change_scene_to_file(ZIELE[&"haendler"])
	await _bilder(6)
	var shop: Node = current_scene
	_check("\n".join(_zeilen(shop)).contains(Loc.pick("Gekauftes liegt im Vorrat.", "Purchases go into the stock.")),
		"der Satz zum Vorrat steht über den Tränken")
	var knoepfe: Array = shop._kauf_knoepfe[ware]
	_check(knoepfe.size() == 2 and knoepfe[0].text == Loc.pick("1× kaufen (%s G)", "Buy 1× (%s G)") % Loc.ganzzahl(preis)
		and knoepfe[1].text == Loc.pick("5× kaufen (%s G)", "Buy 5× (%s G)") % Loc.ganzzahl(preis * 5),
		"zwei Knöpfe mit Preis %s" % [knoepfe.map(func(k: Button) -> String: return k.text)])
	knoepfe[0].grab_focus()
	await _taste(KEY_D)
	_check(root.gui_get_focus_owner() == knoepfe[1], "D führt auf „5×“")
	await _taste(KEY_E)
	await _bilder(3)
	knoepfe = shop._kauf_knoepfe[ware]
	_check(gs.gold == preis + 1 and gs.consumable_count(ware) == 5, "E kauft fünf auf einmal (%d Gold übrig)" % gs.gold)
	_check(knoepfe[1].disabled and root.gui_get_focus_owner() == knoepfe[0], "5× zu teuer: der Fokus geht auf „1×“ derselben Ware")
	await _taste(KEY_E)
	await _bilder(3)
	knoepfe = shop._kauf_knoepfe[ware]
	_check(gs.gold == 1 and gs.consumable_count(ware) == 6 and knoepfe[0].disabled and root.gui_get_focus_owner() == knoepfe[0],
		"danach reicht es für keinen mehr: der Fokus bleibt bei der Ware")
	await _taste(KEY_E)
	await _bilder(2)
	_check(gs.gold == 1 and gs.consumables == {ware: 6}, "ein weiterer Druck kauft nichts anderes %s" % [gs.consumables])
	await _taste(KEY_W)
	var fokus := root.gui_get_focus_owner() as Button
	_check(fokus != null and fokus != knoepfe[0] and not fokus.disabled, "W führt vom gesperrten Knopf weg (%s)" % (fokus.text if fokus != null else "-"))
	gs.gold = preis * 5 - 1
	shop._refresh()
	await _bilder(2)
	(shop._kauf_knoepfe[ware][1] as Button).pressed.emit()
	_check(gs.gold == preis * 5 - 1 and gs.consumable_count(ware) == 6, "alles oder nichts: ein Gold zu wenig kauft keinen")
	# Zuunterst in der Liste: Der Knopf bleibt nach dem Kauf sichtbar.
	gs.gold = 10000000
	shop._refresh()
	await _bilder(2)
	var unten: StringName = ConsumableLibrary.buyable_defs().back().id
	(shop._kauf_knoepfe[unten][1] as Button).grab_focus()
	await _bilder(4)
	await _taste(KEY_E)
	await _bilder(4)
	var liste: ScrollContainer = shop._sections[&"kaufen"]
	fokus = root.gui_get_focus_owner() as Button
	_check(liste.get_v_scroll_bar().max_value > liste.get_v_scroll_bar().page + 100.0, "die Trank-Liste scrollt bei 720 Pixeln Höhe")
	_check(gs.consumable_count(unten) == 5 and fokus == shop._kauf_knoepfe[unten][1]
		and liste.get_global_rect().grow(1.0).encloses(fokus.get_global_rect()),
		"letzte Ware der Liste: Fokus bleibt und ist im Bild (%s in %s)" % [fokus.get_global_rect() if fokus != null else "-", liste.get_global_rect()])
	shop._open_section(&"alchemie")
	await _bilder(2)
	var satz: String = shop.vorrat_satz()
	var texte := "\n".join(_zeilen(shop))
	_check(texte.contains(Loc.pick("Gebrautes liegt im Vorrat.", "Brews go into the stock.") + " " + satz), "Alchemie: derselbe Satz zum Vorrat")
	# Werkstoffe: derselbe Ablauf (auch dort sprang der Fokus zur nächsten Ware).
	shop._open_section(&"materialien")
	var erz_vorher: int = gs.material_count(&"eisenerz")
	var erz_preis: int = Haendler.material_preis(&"eisenerz", gs.preisstufe())
	gs.gold = erz_preis * 5
	shop._refresh()
	await _bilder(2)
	(shop._kauf_knoepfe[&"eisenerz"][1] as Button).grab_focus()
	await _taste(KEY_E)
	await _bilder(3)
	_check(gs.gold == 0 and gs.material_count(&"eisenerz") == erz_vorher + 5
		and root.gui_get_focus_owner() == shop._kauf_knoepfe[&"eisenerz"][0], "Werkstoffe: fünf gekauft, Fokus bleibt beim Eisenerz")
	gs.add_material(&"eisenerz", -5)
	await _breiten_pruefen(gs, &"haendler", func(szene: Node) -> void: szene._open_section(&"kaufen"))
	await _breiten_pruefen(gs, &"haendler", func(szene: Node) -> void: szene._open_section(&"alchemie"), "Alchemie")
	gs.gold = gold_vorher
	gs.consumables.clear()
	gs.consumables.merge(vorrat_vorher)


## Der Preis ändert sich, während der Laden offen steht (im Koop hebt oder senkt ein
## neuer Mitspieler den Party-Schnitt): Der Druck kauft nichts und zeigt den neuen Preis.
func _test_haendler_preis(gs: Node) -> void:
	print("Händler: Preis geändert, während der Laden offen steht:")
	var gold: int = gs.gold
	var vorrat: Dictionary = gs.consumables.duplicate()
	var material: Dictionary = gs.materials.duplicate()
	var stufen: Array = gs.party.map(func(h: Combatant) -> int: return h.level)
	var trank := &"heiltrank"
	var trank_preis := func() -> int: return gs.trank_preis(ConsumableLibrary.get_def(trank))
	var erz_preis := func() -> int: return Haendler.material_preis(&"eisenerz", gs.preisstufe())
	for fall: Array in [[&"kaufen", trank, trank_preis, 10, 30], [&"kaufen", trank, trank_preis, 30, 10], [&"materialien", &"eisenerz", erz_preis, 10, 30]]:
		var preis: Callable = fall[2]
		gs.consumables.clear()
		gs.materials.clear()
		for held: Combatant in gs.party:
			held.level = fall[3]
		var alt: int = preis.call()
		gs.gold = alt * 5 + 45
		change_scene_to_file(ZIELE[&"haendler"])
		await _bilder(6)
		var shop: Node = current_scene
		shop._open_section(fall[0])
		await _bilder(2)
		(shop._kauf_knoepfe[fall[1]][1] as Button).grab_focus()
		for held: Combatant in gs.party:
			held.level = fall[4]
		var neu: int = preis.call()
		await _taste(KEY_E)
		await _bilder(3)
		var name := "%s, Stück %d » %d Gold" % [fall[1], alt, neu]
		_check(alt != neu and gs.gold == alt * 5 + 45 and gs.consumables.is_empty() and gs.materials.is_empty(),
			"%s: „5×“ kauft nichts, auch keinen Teil (%d Gold, %s%s)" % [name, gs.gold, gs.consumables, gs.materials])
		var knoepfe: Array = shop._kauf_knoepfe[fall[1]]
		_check(knoepfe[1].text == Loc.pick("5× kaufen (%s G)", "Buy 5× (%s G)") % Loc.ganzzahl(neu * 5) and root.gui_get_focus_owner() in knoepfe,
			"%s: der neue Preis steht da, der Fokus bleibt bei der Ware (%s)" % [name, _fokus_text()])
	for i in gs.party.size():
		gs.party[i].level = stufen[i]
	gs.gold = gold
	gs.consumables.clear()
	gs.consumables.merge(vorrat)
	gs.materials.clear()
	gs.materials.merge(material)


## Alchemie: Reichen die Kräuter für keinen weiteren Trank, bleibt der Fokus auf dem
## gesperrten „Craften“ dieses Tranks. Ein weiterer Druck braut keinen anderen.
func _test_doppeldruck_alchemie(gs: Node) -> void:
	print("Alchemie: Doppeldruck nach dem letzten möglichen Trank:")
	var vorrat: Dictionary = gs.consumables.duplicate()
	var material: Dictionary = gs.materials.duplicate()
	gs.consumables.clear()
	gs.materials.clear()
	gs.add_material(&"heilkraut", 4)
	gs.add_material(&"manabluete", 10)
	gs.add_material(&"reinigungssalz", 10)
	change_scene_to_file(ZIELE[&"haendler"])
	await _bilder(6)
	var shop: Node = current_scene
	shop._open_section(&"alchemie")
	await _bilder(2)
	_brau_knopf(shop, &"heiltrank").grab_focus()
	await _taste(KEY_E)
	await _bilder(3)
	_check(gs.consumables == {&"heiltrank": 1} and root.gui_get_focus_owner() == _brau_knopf(shop, &"heiltrank"), "der erste Druck braut, der Fokus bleibt beim Heiltrank")
	await _taste(KEY_E)
	await _bilder(3)
	var knopf := _brau_knopf(shop, &"heiltrank")
	_check(gs.consumables == {&"heiltrank": 2} and gs.material_count(&"heilkraut") == 0 and knopf.disabled, "der zweite verbraucht das letzte Heilkraut")
	_check(root.gui_get_focus_owner() == knopf, "der Fokus bleibt auf dem gesperrten Knopf")
	await _taste(KEY_E)
	await _bilder(3)
	await _taste(KEY_E)
	await _bilder(3)
	_check(gs.consumables == {&"heiltrank": 2} and gs.material_count(&"manabluete") == 10 and gs.material_count(&"reinigungssalz") == 10,
		"zwei weitere Drücke brauen nichts anderes (%s, %s)" % [gs.consumables, gs.materials])
	await _taste(KEY_S)
	var fokus := root.gui_get_focus_owner() as Button
	_check(fokus != null and fokus != knopf and not fokus.disabled, "S führt vom gesperrten Knopf weg")
	gs.consumables.clear()
	gs.consumables.merge(vorrat)
	gs.materials.clear()
	gs.materials.merge(material)


## Medaillen-Tausch: Reichen die Medaillen nicht mehr für dasselbe Angebot, bleibt der
## Fokus auf dessen gesperrtem Knopf. Ein weiterer Druck gibt keine Medaillen für ein anderes aus.
func _test_doppeldruck_medaillen(gs: Node) -> void:
	print("Medaillen-Tausch: Doppeldruck:")
	var vorher := {"medals": gs.medals, "gesamt": gs.medaillen_gesamt, "stufen": gs.medaillen_stufen, "gold": gs.gold}
	var material: Dictionary = gs.materials.duplicate()
	var taschen: Array = gs.inventory.duplicate()
	gs.medals = 12
	gs.medaillen_gesamt = 0
	gs.medaillen_stufen = 0
	change_scene_to_file(ZIELE[&"haendler"])
	await _bilder(6)
	var shop: Node = current_scene
	shop._open_section(&"medaillen")
	await _bilder(2)
	(shop._medaillen_knoepfe[&"tausch_8"][0] as Button).grab_focus()
	for druck in 3:
		await _taste(KEY_E)
		await _bilder(3)
	var knopf: Button = shop._medaillen_knoepfe[&"tausch_8"][0]
	_check(gs.medals == 4 and gs.inventory.size() == taschen.size() + 1, "drei Drücke tauschen genau einmal (%d Medaillen übrig)" % gs.medals)
	_check(knopf.disabled and root.gui_get_focus_owner() == knopf, "der Fokus bleibt auf dem gesperrten Angebot")
	await _taste(KEY_S)
	var fokus := root.gui_get_focus_owner() as Button
	await _taste(KEY_W)
	var zurueck := root.gui_get_focus_owner() as Button
	_check((fokus != null and fokus != knopf) or (zurueck != null and zurueck != knopf), "W oder S führt vom gesperrten Knopf weg")
	gs.medals = 4
	gs.medaillen_gesamt = load("res://scripts/data/medaillen_stufen.gd").schwelle(0)
	shop._refresh()
	await _bilder(3)
	(shop._medaillen_knoepfe[&"medaillen_stufe"][0] as Button).grab_focus()
	for druck in 3:
		await _taste(KEY_E)
		await _bilder(3)
	_check(gs.medaillen_stufen == 1 and gs.medals >= 4, "Abholen: drei Drücke holen eine Stufe ab und geben keine Medaillen aus (%d Stufen, %d Medaillen)"
		% [gs.medaillen_stufen, gs.medals])
	_check(root.gui_get_focus_owner() == shop._medaillen_knoepfe[&"medaillen_stufe"][0], "der Fokus bleibt auf „Abholen“")
	gs.medals = vorher["medals"]
	gs.medaillen_gesamt = vorher["gesamt"]
	gs.medaillen_stufen = vorher["stufen"]
	gs.gold = vorher["gold"]
	gs.materials.clear()
	gs.materials.merge(material)
	gs.inventory.assign(taschen)


func _brau_knopf(shop: Node, trank: StringName) -> Button:
	var name := ConsumableLibrary.get_def(trank).display_name + "  ·"
	for zeile in shop._craft_list.get_children():
		if not zeile.is_queued_for_deletion() and "\n".join(_zeilen(zeile)).contains(name):
			return zeile.find_children("*", "Button", true, false)[0]
	return null


## Schmiede: Reicht das Gold nach dem Materialkauf nicht mehr, oder fehlt nach dem
## Schmieden Material, bleibt der Fokus auf dem gesperrten „Schmieden“.
func _test_doppeldruck_schmiede(gs: Node) -> void:
	print("Schmiede: Doppeldruck nach Materialkauf und Schmieden:")
	var gold: int = gs.gold
	var material: Dictionary = gs.materials.duplicate()
	var taschen: Array = gs.inventory.duplicate()
	var stufen: Array = gs.party.map(func(h: Combatant) -> int: return h.level)
	for held: Combatant in gs.party:
		held.level = 20
	gs.inventory.clear()
	var kaufen_text := Loc.pick("Fehlendes Material kaufen (", "Buy missing material (")
	var schmieden_text := Loc.pick("Schmieden  —  ", "Forge  —  ")
	for rune: StringName in [&"", MaterialLibrary.RUNEN_RARITAET.keys()[0]]:
		var name := "ohne Rune" if rune == &"" else "mit Rune im Vorrat"
		gs.materials.clear()
		if rune != &"":
			gs.add_material(rune, 1)
		change_scene_to_file(ZIELE[&"schmiede"])
		await _bilder(4)
		var schmiede: Node = current_scene
		schmiede._kategorie = &"nahkampf"
		schmiede._stufe = 1
		schmiede._level = 5
		var kosten: Dictionary = schmiede._kosten()
		# 1. Ein Gold zu wenig zum Schmieden, das Material ist noch bezahlbar.
		gs.gold = int(Haendler.fehlendes_material(gs, kosten)["preis"]) + int(kosten["gold"]) - 1
		schmiede._refresh()
		await _bilder(3)
		_knopf(schmiede, kaufen_text).grab_focus()
		await _taste(KEY_E)
		await _bilder(3)
		var bestand: Dictionary = gs.materials.duplicate()
		var knopf := _knopf(schmiede, schmieden_text)
		_check(gs.gold == int(kosten["gold"]) - 1 and _knopf(schmiede, kaufen_text) == null and knopf.disabled, "%s: Material gekauft, ein Gold fehlt zum Schmieden" % name)
		_check(root.gui_get_focus_owner() == knopf, "%s: Fokus auf dem gesperrten „Schmieden“ (%s)" % [name, _fokus_text()])
		await create_timer(0.5, true, false, true).timeout  # nach der Doppelklick-Sperre
		await _taste(KEY_E)
		await _bilder(3)
		_check(schmiede._level == 5 and schmiede._stufe == 1 and schmiede._rune == &"" and gs.gold == int(kosten["gold"]) - 1
			and gs.materials == bestand and gs.inventory.is_empty() and _offene_listen(schmiede) == 0,
			"%s: ein weiterer Druck ändert weder Auswahl noch Bestand (Level %d)" % [name, schmiede._level])
		# 2. Genug Gold für mehrere: Nach dem Schmieden rückt „Fehlendes Material kaufen“ nach.
		gs.gold = 1000000
		schmiede._refresh()
		await _bilder(3)
		_knopf(schmiede, schmieden_text).grab_focus()
		await _taste(KEY_E)
		await _bilder(3)
		var danach: int = gs.gold
		bestand = gs.materials.duplicate()
		_check(gs.inventory.size() == 1 and _knopf(schmiede, kaufen_text) != null and root.gui_get_focus_owner() == _knopf(schmiede, schmieden_text),
			"%s: geschmiedet, Fokus weiter auf „Schmieden“ (%s)" % [name, _fokus_text()])
		await create_timer(0.5, true, false, true).timeout
		await _taste(KEY_E)
		await _bilder(3)
		_check(gs.gold == danach and gs.materials == bestand and gs.inventory.size() == 1,
			"%s: ein weiterer Druck kauft kein Material (%d Gold)" % [name, danach - gs.gold])
		await _taste(KEY_W)
		_check(root.gui_get_focus_owner() == _knopf(schmiede, kaufen_text), "%s: W führt auf „Fehlendes Material kaufen“ (%s)" % [name, _fokus_text()])
		gs.inventory.clear()
	for i in gs.party.size():
		gs.party[i].level = stufen[i]
	gs.gold = gold
	gs.materials.clear()
	gs.materials.merge(material)
	gs.inventory.assign(taschen)


## Aufgeklappte Auswahllisten eines Fensters; klappt sie zu.
func _offene_listen(wurzel: Node) -> int:
	var offen := 0
	for auswahl in wurzel.find_children("*", "OptionButton", true, false):
		if (auswahl as OptionButton).get_popup().visible:
			offen += 1
			(auswahl as OptionButton).get_popup().hide()
	return offen


## Schmiede: „Fehlendes Material kaufen“ steht nur da, wenn der Händler alles Fehlende
## führt, kauft genau das, und der Fokus rückt auf „Schmieden“.
func _test_schmiede_material(gs: Node) -> void:
	print("Schmiede: fehlendes Material kaufen:")
	var gold_vorher: int = gs.gold
	var material_vorher: Dictionary = gs.materials.duplicate()
	var taschen_vorher: Array = gs.inventory.duplicate()
	var text := Loc.pick("Fehlendes Material kaufen (", "Buy missing material (")
	var schmieden_text := Loc.pick("Schmieden  —  ", "Forge  —  ")
	gs.materials.clear()
	gs.add_material(&"eisenerz", 1)
	change_scene_to_file(ZIELE[&"schmiede"])
	await _bilder(4)
	var schmiede: Node = current_scene
	schmiede._kategorie = &"nahkampf"
	schmiede._level = 1
	var kosten: Dictionary = schmiede._kosten()
	var preis: int = 2 * Haendler.material_preis(&"eisenerz", gs.preisstufe()) + Haendler.material_preis(&"lederreste", gs.preisstufe())
	gs.gold = preis + int(kosten["gold"])
	schmiede._refresh()
	await _bilder(3)
	var kaufen := _knopf(schmiede, text)
	_check(kaufen != null and not kaufen.disabled and kaufen.text.contains(Loc.ganzzahl(preis)),
		"Knopf mit dem Preis der fehlenden Stücke, 2 Eisenerz und 1 Leder (%s)" % (kaufen.text if kaufen != null else "-"))
	if kaufen != null:
		var ab := _knopf(schmiede, schmieden_text)
		_check(ab != null and ab.disabled, "ohne Material ist „Schmieden“ gesperrt")
		# Per Tastatur vom ersten Reiter aus erreichbar.
		var erreicht := false
		for i in 12:
			await _taste(KEY_S)
			if root.gui_get_focus_owner() == kaufen:
				erreicht = true
				break
		_check(erreicht and root.get_visible_rect().encloses(kaufen.get_global_rect()), "S führt vom Reiter bis auf den Knopf, er ist im Bild")
		kaufen.grab_focus()
		await _taste(KEY_E)
		schmiede._schmieden()  # Doppeldruck: zu früh
		_check(gs.gold == int(kosten["gold"]) and gs.materials == {&"eisenerz": 3, &"lederreste": 1}
			and gs.inventory.size() == taschen_vorher.size(), "E kauft genau das Fehlende, ein Doppeldruck schmiedet nicht (%d Gold, %s)" % [gs.gold, gs.materials])
		await _bilder(2)
		ab = _knopf(schmiede, schmieden_text)
		_check(_knopf(schmiede, text) == null and ab != null and not ab.disabled and root.gui_get_focus_owner() == ab,
			"danach ist der Knopf weg und der Fokus auf „Schmieden“")
		await create_timer(0.5, true, false, true).timeout
		await _taste(KEY_E)
		await _bilder(2)
		_check(gs.gold == 0 and gs.materials.is_empty() and gs.inventory.size() == taschen_vorher.size() + 1, "E schmiedet mit dem gekauften Material")
	gs.materials.clear()
	gs.gold = Haendler.material_preis(&"eisenerz", gs.preisstufe())
	schmiede._refresh()
	await _bilder(2)
	kaufen = _knopf(schmiede, text)
	_check(kaufen != null and kaufen.disabled, "zu wenig Gold: der Knopf ist gesperrt")
	if kaufen != null:
		schmiede._material_kaufen()
		_check(gs.materials.is_empty() and gs.gold == Haendler.material_preis(&"eisenerz", gs.preisstufe()), "auch erzwungen: alles oder nichts")
	# Große Oberfläche: Die Seite scrollt, der Fokus bleibt auch nach dem Kauf im Bild.
	root.content_scale_factor = 1.3
	gs.gold = 10000000
	schmiede._refresh()
	await _bilder(4)
	kaufen = _knopf(schmiede, text)
	if kaufen != null:
		var seite := _rollen(kaufen)[0]
		_check(seite.get_v_scroll_bar().max_value > seite.get_v_scroll_bar().page + 100.0, "130 %: die Seite scrollt")
		kaufen.grab_focus()
		await _bilder(4)
		var feld: Rect2 = seite.get_global_rect().grow(1.0)
		_check(feld.encloses(kaufen.get_global_rect()), "130 %: der Knopf scrollt ins Bild")
		await _taste(KEY_E)
		await _bilder(4)
		var jetzt := root.gui_get_focus_owner() as Button
		_check(jetzt != null and jetzt == _knopf(schmiede, schmieden_text) and feld.encloses(jetzt.get_global_rect()),
			"130 %%: nach dem Kauf ist „Schmieden“ fokussiert und im Bild (%s in %s)" % [jetzt.get_global_rect() if jetzt != null else "-", feld])
	root.content_scale_factor = 1.0
	gs.materials.clear()
	schmiede._stufe = 2
	schmiede._refresh()
	await _bilder(2)
	_check(_knopf(schmiede, text) == null, "Stahl führt der Händler nicht: kein Knopf")
	schmiede._stufe = 1
	schmiede._kategorie = &"fernkampf"
	schmiede._level = 1
	schmiede._refresh()
	await _bilder(2)
	var ab_level: int = Smith.kleinstes_level(&"fernkampf")
	var grau := _knopf(schmiede, schmieden_text)
	_check(ab_level > 1 and _knopf(schmiede, text) == null, "nichts zu schmieden auf diesem Level: auch kein Material-Knopf")
	_check(grau != null and grau.disabled and grau.text == Loc.pick("Schmieden  —  erst ab Item-Level %d", "Forge  —  from item level %d") % ab_level,
		"der gesperrte Knopf nennt den Grund (%s)" % (grau.text if grau != null else "-"))
	schmiede._level = ab_level
	schmiede._refresh()
	await _bilder(2)
	grau = _knopf(schmiede, schmieden_text)
	_check(grau != null and grau.text.contains(" G"), "ab Level %d steht dort wieder der Preis (%s)" % [ab_level, grau.text if grau != null else "-"])
	await _breiten_pruefen(gs, &"schmiede", func(szene: Node) -> void:
		gs.materials.clear()
		szene._kategorie = &"ruestung"
		szene._stufe = 1
		szene._refresh())
	await _breiten_pruefen(gs, &"schmiede", func(szene: Node) -> void:
		szene._kategorie = &"fernkampf"
		szene._stufe = 1
		szene._level = 1
		szene._refresh(), "Fernkampf auf Level 1")
	gs.gold = gold_vorher
	gs.materials.clear()
	gs.materials.merge(material_vorher)
	gs.inventory.assign(taschen_vorher)


## Aktion weit unten in einer langen Liste: Der Fokus-Knopf bleibt im Bild, die Liste
## springt nicht an den Anfang und folgt danach weiter (UiTheme.fokus_retten).
## Spielstände: nur der Neuaufbau, keine Datei wird geschrieben.
func _test_fokus_in_listen(gs: Node) -> void:
	print("Lange Listen nach einem Neuaufbau:")
	var party: Array = gs.party.duplicate()
	var bank: Array = gs.reserve.duplicate()
	var taschen: Array = gs.inventory.duplicate()
	var vorrat: Dictionary = gs.consumables.duplicate()
	var material: Dictionary = gs.materials.duplicate()
	var gold: int = gs.gold
	gs.party.clear()
	gs.reserve.clear()
	for i in 10:
		gs.recruit("Listenheld %d" % i, &"heiligstab")
	for held in gs.party:
		held.level = 40
		held.recompute_derived()
		held.hp = 1
		held.mp = held.max_mp
		held.items.clear()
		while held.skills.size() < held.skill_slots():
			held.skills.append(held.skills[0])
	gs.gold = 2000000000
	for id in MaterialLibrary.MATERIALS:
		gs.add_material(id, 500)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	gs.inventory.clear()
	for i in 60:
		gs.inventory.append(LootGenerator.roll_item_with_rarity(40, Enums.Rarity.RARE, rng))

	for groesse in [1.0, 1.3]:
		root.content_scale_factor = groesse
		var name := "%d %%" % roundi(groesse * 100.0)
		change_scene_to_file(ZIELE[&"taverne"])
		await _bilder(6)
		var taverne: Node = current_scene
		await _nach_neuaufbau("Taverne, Farbwahl, " + name, _letzter(taverne._reserve_box, "", "OptionButton"),
			func(k: Button) -> void: (k as OptionButton).item_selected.emit(2))
		await _nach_neuaufbau("Taverne, Training, " + name, _letzter(taverne._reserve_box, Loc.pick("Training", "Train")),
			func(k: Button) -> void: k.pressed.emit())

		root.content_scale_factor = groesse * 2.0  # leere Zeilen sind niedrig: erst so scrollt die Liste
		change_scene_to_file("res://scenes/hub/saves.tscn")
		await _bilder(6)
		var staende: Node = current_scene
		await _nach_neuaufbau("Spielstände, " + name, _letzter(staende._slot_list), func(_k: Button) -> void: staende._refresh())
		root.content_scale_factor = groesse

		change_scene_to_file(INVENTAR)
		await _bilder(6)
		var inventar: Node = current_scene
		inventar._tab = &"traenke"
		inventar._refresh()
		await _bilder(4)
		await _nach_neuaufbau("Inventar, Feldzauber, " + name, _letzter(inventar._inventory_list, Loc.pick("Wirken", "Cast")),
			func(k: Button) -> void: k.pressed.emit())
		for held in gs.party:
			held.items.assign([&"heiltrank", &"heiltrank", &"manatrank"])
		inventar._refresh()
		await _bilder(4)
		await _nach_neuaufbau("Inventar, Trank wählen, " + name, _letzter(inventar._inventory_list),
			func(k: Button) -> void: k.pressed.emit())
		_check(String(root.gui_get_focus_owner().get_meta(inventar.TRANK_KNOPF, "")).begins_with("aktion:"),
			"Inventar, Trank wählen, %s: der Fokus steht auf einer Aktion" % name)

		change_scene_to_file(ZIELE[&"haendler"])
		await _bilder(6)
		var shop: Node = current_scene
		shop._open_section(&"alchemie")
		await _bilder(4)
		await _nach_neuaufbau("Händler, Alchemie, " + name, _letzter(shop._craft_list), func(k: Button) -> void: k.pressed.emit())

		change_scene_to_file(ZIELE[&"schmiede"])
		await _bilder(6)
		var schmiede: Node = current_scene
		schmiede._kategorie = schmiede.ZERLEGEN
		schmiede._refresh()
		await _bilder(4)
		await _nach_neuaufbau("Schmiede, Zerlegen (Liste in der Seite), " + name,
			_letzter(schmiede._links, Loc.pick("Zerlegen", "Dismantle")), func(k: Button) -> void: k.pressed.emit())
	root.content_scale_factor = 1.0
	gs.party.assign(party)
	gs.reserve.assign(bank)
	gs.inventory.assign(taschen)
	gs.consumables.clear()
	gs.consumables.merge(vorrat)
	gs.materials.clear()
	gs.materials.merge(material)
	gs.gold = gold


## Taverne: Nach dem Wechsel steht der Fokus auf dem Gegenknopf desselben Helden. Ein
## zweiter Druck macht den Wechsel rückgängig, statt das Training nebenan zu kaufen.
func _test_doppeldruck_taverne(gs: Node) -> void:
	print("Taverne: Doppeldruck beim Wechsel zwischen Party und Bank:")
	var party: Array = gs.party.duplicate()
	var bank: Array = gs.reserve.duplicate()
	var gold: int = gs.gold
	gs.party.clear()
	gs.reserve.clear()
	for i in 6:
		gs.recruit("Wechselheld %d" % i, &"schwert_schild")
	for held in gs.party:
		held.level = 40  # die Bank liegt weit zurück: überall steht ein Training
	gs.gold = 2000000000
	var auf_die_bank := Loc.pick("Auf die Bank", "To the bench")
	var in_die_party := Loc.pick("In die Party", "Into the party")
	change_scene_to_file(ZIELE[&"taverne"])
	await _bilder(6)
	var taverne: Node = current_scene
	_check(_letzter(taverne._reserve_box, Loc.pick("Training", "Train")) != null, "auf der Bank steht ein bezahlbares Training")

	var vorher: Array = gs.party.duplicate()
	var stufen: Array = (gs.party + gs.reserve).map(func(h: Combatant) -> int: return h.level)
	var held: Combatant = gs.party.back()
	_letzter(taverne._party_box, auf_die_bank).grab_focus()
	await _taste(KEY_E)
	await _bilder(4)
	_check(held in gs.reserve and _fokus_bei(held, in_die_party), "„Auf die Bank“: Fokus auf „In die Party“ desselben Helden (%s)" % _fokus_text())
	await _taste(KEY_E)
	await _bilder(4)
	_check(gs.gold == 2000000000 and gs.party == vorher and gs.reserve.size() == 2
		and (gs.party + gs.reserve).map(func(h: Combatant) -> int: return h.level) == stufen,
		"zweiter Druck: Gold, Party und Level wie vorher (%d Gold)" % gs.gold)
	_check(_fokus_bei(held, auf_die_bank), "danach wieder „Auf die Bank“ (%s)" % _fokus_text())

	gs.bench_hero(gs.party.back())
	taverne._refresh()
	await _bilder(4)
	vorher = gs.party.duplicate()
	held = gs.reserve[0]
	_knopf(taverne._reserve_box, in_die_party).grab_focus()
	await _taste(KEY_E)
	await _bilder(4)
	_check(held in gs.party and _fokus_bei(held, auf_die_bank), "„In die Party“: Fokus auf „Auf die Bank“ desselben Helden (%s)" % _fokus_text())
	await _taste(KEY_E)
	await _bilder(4)
	_check(gs.gold == 2000000000 and gs.party == vorher and held in gs.reserve and held.level == 1,
		"zweiter Druck: Gold und Party wie vorher, kein Training (%d Gold)" % gs.gold)

	# Gegenknopf gesperrt (Party voll): die Farbwahl desselben Helden.
	for kandidat: Combatant in gs.reserve.duplicate():
		if kandidat.level == 40:
			gs.activate_hero(kandidat)  # sonst wäre das Ziel-Level 1 und kein Training da
	vorher = gs.party.duplicate()
	held = gs.reserve.back()
	taverne._wechsel_fokus = held
	(_letzter(taverne._party_box, auf_die_bank)).grab_focus()
	taverne._refresh()
	await _bilder(4)
	_check(held.level == 1 and _letzter(taverne._reserve_box, Loc.pick("Training", "Train")) != null, "Party voll: Training steht daneben")
	_check(gs.party.size() == 4 and root.gui_get_focus_owner() is OptionButton and _fokus_bei(held, ""), "Party voll: Fokus auf der Farbwahl des Helden")
	await _taste(KEY_E)
	await _bilder(4)
	_check(gs.gold == 2000000000 and gs.party == vorher and held.level == 1, "Party voll, zweiter Druck: Gold und Party unverändert (%d Gold, Party gleich: %s, Level %d)" % [gs.gold, gs.party == vorher, held.level])
	for auswahl in taverne.find_children("*", "OptionButton", true, false):
		(auswahl as OptionButton).get_popup().hide()
	gs.party.assign(party)
	gs.reserve.assign(bank)
	gs.gold = gold


## Steht der Fokus in der Zeile von `held`, auf einem Knopf, der mit `text` beginnt?
func _fokus_bei(held: Combatant, text: String) -> bool:
	var fokus := root.gui_get_focus_owner() as Button
	if fokus == null or not fokus.text.begins_with(text):
		return false
	var zeile: Node = fokus
	while zeile != null and not (zeile.get_parent() is VBoxContainer and zeile is HBoxContainer):
		zeile = zeile.get_parent()
	return zeile != null and "\n".join(_zeilen(zeile)).contains(held.display_name)


func _fokus_text() -> String:
	var fokus := root.gui_get_focus_owner() as Button
	return fokus.text.replace("\n", " / ") if fokus != null else "-"


## Liegt user:// im Ordner von tests-laufen.ps1? Nur dort gehören die Slots 1 bis 5 niemandem.
func _benutzerordner_umgeleitet() -> bool:
	var testordner := ProjectSettings.globalize_path("res://build/testlauf").replace("\\", "/").to_lower()
	return OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(testordner + "/")


## Spielstände: Nach dem Löschen und nach „Hierher speichern“ steht der Fokus auf „Zurück“.
## Drei weitere Drücke auf E ändern keinen anderen Slot, die Liste bleibt stehen, und W wie S
## führen wieder zu den Slots. Echte Dateien, nur im umgeleiteten Benutzerordner.
func _test_doppeldruck_spielstaende(gs: Node) -> void:
	print("Spielstände: weitere Drücke nach Löschen und Kopieren:")
	if not _benutzerordner_umgeleitet():
		print("  ÜBERSPRUNGEN: echter Benutzerordner — nur über tests-laufen.ps1, damit kein Slot überschrieben wird")
		return
	var party: Array = gs.party.duplicate()
	var bank: Array = gs.reserve.duplicate()
	var gold: int = gs.gold
	var lauf: Dictionary = gs.current_run
	var stand_hash: int = gs._stand_hash
	var einstellungen: Node = root.get_node(^"Settings")
	var gemerkt: int = einstellungen.save_slot
	gs.current_run = {}
	gs.party.clear()
	gs.reserve.clear()
	for i in 4:
		gs.recruit("Slotheld %d" % i, &"schwert_schild")
	# Löschen: [Slot, Größe, drei Drücke? sonst W und S]
	_slots_anlegen(gs, [1, 2, 3, 4, 5])
	for fall: Array in [[3, 1.0, true], [5, 1.3, true], [4, 1.3, false], [2, 1.0, false]]:
		var slot: int = fall[0]
		var name := "Slot %d gelöscht, %d %%" % [slot, roundi(float(fall[1]) * 100.0)]
		root.content_scale_factor = fall[1]
		var staende := await _spielstaende_oeffnen()
		var liste := _rollen(staende._slot_list)[0]
		_letzter(staende._slot_list.get_child(slot - 1), Loc.pick("Löschen", "Delete")).grab_focus()
		await _taste(KEY_E)
		await _bilder(4)
		var scroll := liste.scroll_vertical
		await _taste(KEY_E)
		await _bilder(6)
		_check(not FileAccess.file_exists(SaveManager.path_for_slot(slot)) and root.gui_get_focus_owner() == staende._zurueck_knopf,
			"%s: Fokus auf Zurück (%s)" % [name, _fokus_text()])
		var balken := liste.get_v_scroll_bar()
		var ende := int(balken.max_value - balken.page)
		_check(absi(liste.scroll_vertical - mini(scroll, ende)) <= 2 and (fall[1] == 1.0 or liste.scroll_vertical > 0),
			"%s: die Liste bleibt stehen (%d, danach %d von höchstens %d)" % [name, scroll, liste.scroll_vertical, ende])
		if fall[2]:
			await _drei_druecke(gs, staende, name, 1)
			continue
		for taste: Key in [KEY_W, KEY_S]:
			staende._zurueck_knopf.grab_focus()
			await _taste(taste)
			await _bilder(4)
			var fokus := root.gui_get_focus_owner()
			_check(fokus != null and staende._slot_list.is_ancestor_of(fokus) and liste.get_global_rect().grow(1.0).encloses(fokus.get_global_rect()),
				"%s: %s führt von Zurück zu den Slots (%s)" % [name, OS.get_keycode_string(taste), _fokus_text()])
	root.content_scale_factor = 1.0
	# Kopieren von Slot 1 aus: [belegte Slots, Ziel]. Ein belegtes Ziel fragt erst nach.
	for fall: Array in [[[1], 3], [[1, 2], 3], [[1, 2, 3], 2]]:
		var belegt: Array = fall[0]
		var ziel: int = fall[1]
		_slots_anlegen(gs, belegt)
		var staende := await _spielstaende_oeffnen()
		_letzter(staende._slot_list.get_child(ziel - 1), Loc.pick("Hierher speichern", "Save here")).grab_focus()
		for i in (2 if ziel in belegt else 1):
			await _taste(KEY_E)
			await _bilder(4)
		var name := "Belegt %s, nach Slot %d gespeichert" % [belegt, ziel]
		_check(SaveManager.active_slot == ziel and FileAccess.file_exists(SaveManager.path_for_slot(ziel))
			and root.gui_get_focus_owner() == staende._zurueck_knopf, "%s: Fokus auf Zurück (%s)" % [name, _fokus_text()])
		await _drei_druecke(gs, staende, name, ziel)
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		SaveManager.delete_save(SaveManager.path_for_slot(slot))
	einstellungen.save_slot = gemerkt  # „Hierher speichern“ merkt sich den Slot
	einstellungen.save_settings()
	SaveManager.active_slot = 99
	gs.slot_gesperrt = true
	gs.current_run = lauf
	gs._stand_hash = stand_hash
	gs.party.assign(party)
	gs.reserve.assign(bank)
	gs.gold = gold


## Leert alle Slots und belegt die genannten (Gold 1000 + Slot); Slot 1 ist aktiv, seine
## Datei auf dem Stand des Spiels wie nach dem Laden. Speichern ist scharf: Gesperrt
## könnte ein falscher Druck gar nichts anrichten.
func _slots_anlegen(gs: Node, belegt: Array) -> void:
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		SaveManager.delete_save(SaveManager.path_for_slot(slot))
	gs.slot_gesperrt = false
	SaveManager.active_slot = 1
	var angelegt := true
	for i in range(belegt.size() - 1, -1, -1):
		gs.gold = 1000 + int(belegt[i])
		angelegt = gs.save_game(SaveManager.path_for_slot(belegt[i])) and angelegt
	gs._stand_hash = gs.inhalt_hash(gs.to_save_dict())
	_check(angelegt, "Slots %s angelegt, Slot 1 aktiv" % [belegt])


func _spielstaende_oeffnen() -> Node:
	change_scene_to_file("res://scenes/hub/saves.tscn")
	await _bilder(6)
	return current_scene


## Drei echte Drücke auf E, schnell hintereinander. Ohne Blende (Selbsttest) treffen der
## zweite und dritte die Stadt: Sie sichert wie immer den aktiven Slot; alle anderen
## Slot-Dateien bleiben Byte für Byte gleich.
func _drei_druecke(gs: Node, staende: Node, name: String, aktiv: int) -> void:
	var helden: Array = gs.party.duplicate()
	var vorher := _slot_texte()
	for i in 3:
		await _taste(KEY_E)
	await create_timer(0.5, true, false, true).timeout
	_check(current_scene != staende, "%s: „Zurück“ hat das Fenster verlassen" % name)
	var nachher := _slot_texte()
	nachher[aktiv - 1] = vorher[aktiv - 1]
	var anders := _slot_abweichungen(vorher, nachher)
	_check(anders.is_empty(), "%s: drei weitere Drücke, alle anderen Slots unverändert %s" % [name, anders])
	var info: Dictionary = SaveManager.slot_info(aktiv)
	_check(SaveManager.active_slot == aktiv and gs.gold == 1001 and gs.party == helden and int(info.get("gold", -1)) == 1001
		and (info.get("party", []) as Array).size() == helden.size(), "%s: Slot %d weiter aktiv, darin Gold und Party wie vorher" % [name, aktiv])
	gs.current_run = {}
	gs._stand_hash = gs.inhalt_hash(gs.to_save_dict())


## Inhalt je Slot-Datei (leer = keine Datei).
func _slot_texte() -> Array[String]:
	var texte: Array[String] = []
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		texte.append(FileAccess.get_file_as_string(SaveManager.path_for_slot(slot)) if FileAccess.file_exists(SaveManager.path_for_slot(slot)) else "")
	return texte


## „Slot 1: gold, party“ je geänderter Datei, mit den geänderten Feldern.
func _slot_abweichungen(vorher: Array[String], nachher: Array[String]) -> Array[String]:
	var liste: Array[String] = []
	for i in vorher.size():
		if vorher[i] == nachher[i]:
			continue
		var alt: Variant = JSON.parse_string(vorher[i]) if not vorher[i].is_empty() else {}
		var neu: Variant = JSON.parse_string(nachher[i]) if not nachher[i].is_empty() else {}
		var felder: Array[String] = []
		for feld: String in neu:
			if not alt.has(feld) or alt[feld] != neu[feld]:
				felder.append("%s %s » %s" % [feld, str(alt.get(feld)).left(60), str(neu[feld]).left(60)])
		liste.append("Slot %d: %s" % [i + 1, ", ".join(felder)])
	return liste


func _nach_neuaufbau(name: String, knopf: Button, aktion: Callable) -> void:
	_check(knopf != null, name + ": Knopf da")
	if knopf == null:
		return
	if root.gui_get_focus_owner() != null:
		root.gui_get_focus_owner().release_focus()
	knopf.grab_focus()
	await _bilder(8)
	var gescrollt := 0
	for rolle in _rollen(knopf):
		rolle.ensure_control_visible(knopf)
		await _bilder(2)
		gescrollt += rolle.scroll_vertical
	_check(gescrollt > 0, "%s: die Liste läuft über (%d gescrollt)" % [name, gescrollt])
	aktion.call(knopf)
	await _bilder(6)
	var fokus := root.gui_get_focus_owner()
	var fehler: Array[String] = []
	if fokus == null:
		fehler.append("kein Fokus")
	else:
		for rolle in _rollen(fokus):
			if not rolle.get_global_rect().grow(1.0).encloses(fokus.get_global_rect()):
				fehler.append("Knopf bei y %d, Liste %s, scroll %d" % [fokus.global_position.y, rolle.get_global_rect(), rolle.scroll_vertical])
			if not rolle.follow_focus:
				fehler.append("die Liste folgt dem Fokus nicht mehr")
	_check(fehler.is_empty(), "%s: Fokus im Bild, Liste folgt weiter %s" % [name, fehler])


## Letzter bedienbarer Knopf unter `wurzel`, dessen Text mit `text` beginnt.
func _letzter(wurzel: Node, text := "", klasse := "Button") -> Button:
	var treffer: Button = null
	for k in wurzel.find_children("*", klasse, true, false):
		var b := k as Button
		if b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion() and b.text.begins_with(text):
			treffer = b
	return treffer


## Scroll-Listen um einen Knopf, von innen nach außen.
func _rollen(knoten: Node) -> Array[ScrollContainer]:
	var liste: Array[ScrollContainer] = []
	while knoten != null:
		if knoten is ScrollContainer:
			liste.append(knoten)
		knoten = knoten.get_parent()
	return liste


## Knöpfe und Texte des Bildschirms ragen nirgends heraus: deutsch und englisch,
## 100 und 130 %, Preise auf Level 1 und 300. `vorbereiten(szene)` stellt die Seite ein.
func _breiten_pruefen(gs: Node, ort: StringName, vorbereiten: Callable, seite := "") -> void:
	var sprache := Loc.language
	var stufen: Array[int] = []
	for held in gs.party:
		stufen.append(held.level)
	gs.gold = 999999999999
	for stufe in [1, 300]:
		for held in gs.party:
			held.level = stufe
		for groesse in [1.0, 1.3]:
			root.content_scale_factor = groesse
			for s in ["de", "en"]:
				Loc.set_language(s)
				change_scene_to_file(ZIELE[ort])
				await _bilder(4)
				vorbereiten.call(current_scene)
				await _bilder(4)
				var fehler := _raus(current_scene, root.get_visible_rect())
				_check(fehler.is_empty(), "%s, %s, %d %%, Level %d: nichts ragt heraus %s" % [ort if seite.is_empty() else "%s (%s)" % [ort, seite], s, roundi(groesse * 100.0), stufe, fehler.slice(0, 4)])
	root.content_scale_factor = 1.0
	Loc.set_language(sprache)
	for i in stufen.size():
		gs.party[i].level = stufen[i]


## Sichtbare Knöpfe und Texte, die seitlich aus dem Bild ragen oder über einem Nachbarn
## in derselben Zeile liegen (senkrecht scrollen die Listen).
func _raus(wurzel: Node, bild: Rect2) -> Array[String]:
	var fehler: Array[String] = []
	for knoten in wurzel.find_children("*", "Control", true, false):
		var c := knoten as Control
		if not (c is Button or c is Label) or not c.is_visible_in_tree() or c.size.x < 2.0:
			continue
		var r := c.get_global_rect()
		if r.position.x < bild.position.x - 1.0 or r.end.x > bild.end.x + 1.0:
			fehler.append("„%s“ %s" % [String(c.get("text")).left(30), r])
		for nachbar in c.get_parent().get_children():
			if nachbar != c and (nachbar is Button or nachbar is Label) and (nachbar as Control).is_visible_in_tree() \
					and (nachbar as Control).get_global_rect().grow(-1.0).intersects(r.grow(-1.0)):
				fehler.append("„%s“ liegt auf „%s“" % [String(c.get("text")).left(20), String(nachbar.get("text")).left(20)])
	return fehler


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


## Offene Wahlen nach ersten Siegen (nach dem Laden, Abbruch, Koop): Die Stadt zeigt sie
## nacheinander, kein Weg führt daran vorbei, und jede gibt genau ein Ding.
func _test_boss_wahl(gs: Node) -> void:
	print("Wahl beim ersten Sieg in der Stadt:")
	var skript = load("res://scripts/ui/boss_wahl_fenster.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var inventar_vorher: Array[ItemInstance] = gs.inventory.duplicate()
	var material_vorher: Dictionary = gs.materials.duplicate()
	gs.inventory.clear()
	gs.materials.clear()
	gs.boss_wahlen.assign([BossWahl.angebote(2, gs.party, rng), BossWahl.angebote(5, gs.party, rng), BossWahl.angebote(47, gs.party, rng)])
	gs.boss_wahlen[1]["nur_einstieg"] = true  # als Gast über den Boss der Ebene 6 hinaus gewachsen
	var teil: ItemInstance = gs.boss_wahlen[0]["teil"]
	var buendel: Dictionary = (gs.boss_wahlen[2]["buendel"] as Dictionary).duplicate()
	# Ein Hinweis vom Laden steht zuerst.
	gs.lade_hinweis = {"slot": 1, "zustand": SaveManager.DEFEKT}
	var mit_hinweis: bool = not gs.lade_hinweis_text().is_empty()
	change_scene_to_file(STADT)
	await _bilder(4)
	var stadt: Node = current_scene
	_check(mit_hinweis and stadt.hinweis_offen() and skript.offenes(stadt) == null, "erst der Hinweis vom Laden")
	var ok := _knopf(stadt, "OK")
	if ok != null:
		ok.pressed.emit()
	await _bilder(3)
	var fenster = skript.offenes(stadt)
	_check(fenster != null and stadt.fenster_offen(), "danach die Wahl")
	if fenster == null:
		return
	var knoepfe: Array = fenster.find_children("*", "Button", true, false)
	_check(knoepfe.size() == 3 and root.gui_get_focus_owner() == knoepfe[0], "drei Knöpfe, der Fokus auf dem ersten")
	_check(_zeile_beginnt(fenster, Loc.pick("Erster Sieg auf Ebene 3: ", "First victory on floor 3: ")), "darüber der erste Sieg")
	# Sperre: Der Druck, der das Sieg-Fenster schloss, wählt nichts.
	fenster._gesperrt_bis = Time.get_ticks_msec() + skript.SPERRE_MS
	await _taste(KEY_E)
	_check(gs.boss_wahlen.size() == 3 and Time.get_ticks_msec() < fenster._gesperrt_bis and gs.inventory.is_empty(), "E in den ersten 0,4 s wählt nichts")
	knoepfe[0].pressed.emit()
	_check(gs.boss_wahlen.size() == 3, "auch kein anderer Druck")
	# Kein Weg daran vorbei: Esc, Laufen, Orte.
	await _sperre_abwarten(fenster)
	await _taste(KEY_ESCAPE)
	var vorher: Vector2 = stadt.held_pos
	Input.action_press(&"move_down")
	stadt._process(0.5)
	Input.action_release(&"move_down")
	_check(skript.offenes(stadt) == fenster and not is_instance_valid(stadt._fenster) and stadt.held_pos == vorher
		and gs.boss_wahlen.size() == 3 and not stadt.ki_gehe_zu(&"schmiede"), "Esc, Laufen und Orte: das Fenster bleibt, dahinter geschieht nichts")
	# Verlassen ohne Wahl (neue Szene, wie nach Abbruch und Laden): dieselbe steht wieder da.
	change_scene_to_file(STADT)
	await _bilder(4)
	stadt = current_scene
	fenster = skript.offenes(stadt)
	_check(fenster != null and gs.boss_wahlen.size() == 3 and is_same(gs.boss_wahlen[0]["teil"], teil), "neu betreten: dieselbe Wahl")
	if fenster == null:
		return
	await _sperre_abwarten(fenster)
	await _taste(KEY_E)
	_check(gs.inventory == ([teil] as Array[ItemInstance]) and gs.materials.is_empty() and gs.boss_wahlen.size() == 2, "E nimmt das gezeigte Teil, sonst nichts")
	_check(Time.get_ticks_msec() < fenster._gesperrt_bis and skript.offenes(stadt) == fenster, "die nächste Wahl folgt, wieder mit Sperre")
	fenster._gesperrt_bis += 60000
	await _taste(KEY_E)
	_check(gs.boss_wahlen.size() == 2 and gs.inventory.size() == 1, "ein zweiter Druck gleich danach nimmt daraus nichts")
	fenster._gesperrt_bis = 0
	_check(_zeile_beginnt(fenster, Loc.pick("Einstieg erreicht: Ebene 7", "Entry reached: floor 7"))
		and not _zeile_beginnt(fenster, Loc.pick("Erster Sieg", "First victory")), "Boss nicht selbst besiegt: Da steht nur der erreichte Einstieg")
	await _sperre_abwarten(fenster)
	await _taste(KEY_S)
	await _taste(KEY_E)
	_check(gs.materials == {&"rune_selten": 1} and gs.boss_wahlen.size() == 1, "S und E: die Rune")
	await _sperre_abwarten(fenster)
	await _taste(KEY_S)
	await _taste(KEY_S)
	await _taste(KEY_E)
	_check(gs.boss_wahlen.is_empty() and buendel.keys().all(func(id: StringName) -> bool: return gs.material_count(id) == int(buendel[id]))
		and gs.inventory.size() == 1, "zweimal S und E: das Bündel %s" % [buendel])
	# Der Held steht am Dungeon-Tor: Ein zweiter Druck gleich danach öffnet es nicht.
	var sperren := stadt.get_children().filter(func(k: Node) -> bool: return k is DruckSperre)
	for sperre: DruckSperre in sperren:
		sperre._bis += 60000
	await _taste(KEY_E)
	_check(stadt._nah == &"portal" and current_scene == stadt and not is_instance_valid(stadt._fenster),
		"ein zweiter Druck gleich danach öffnet das Dungeon-Tor nicht")
	for sperre: DruckSperre in sperren:
		sperre._bis = 0
	await _bilder(3)
	_check(stadt.get_children().all(func(k: Node) -> bool: return not k is DruckSperre), "die Sperre räumt sich weg")
	_check(skript.offenes(stadt) == null and not stadt.fenster_offen(), "alles gewählt: das Fenster ist zu")
	await _taste(KEY_E)
	_check(is_instance_valid(stadt._fenster), "danach öffnet E das Tor wie sonst")
	change_scene_to_file(STADT)
	await _bilder(4)
	_check(skript.offenes(current_scene) == null, "und kommt nicht wieder")
	gs.inventory = inventar_vorher
	gs.materials = material_vorher


func _zeile_beginnt(fenster: Node, anfang: String) -> bool:
	return fenster._mitte.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.text.begins_with(anfang))


func _sperre_abwarten(fenster: Node) -> void:
	while Time.get_ticks_msec() < fenster._gesperrt_bis:
		await process_frame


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
