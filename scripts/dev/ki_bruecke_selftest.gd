extends SceneTree
## Headless-Selbsttest der KI-Brücke (autoload/ki_bruecke.gd): Zustand und
## Zielbefehle in Stadt, Haupt-Dungeon und Portal-Karte, an den ECHTEN Szenen.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/ki_bruecke_selftest.gd
##
## Die Brücke startet nur mit `--ki`. Hier hängt der Test sie selbst ein: ohne
## Server (kein Port), aber eingeschaltet, damit Autopilot und Denkpause laufen.
## Jeder Zustand geht wie beim Mod erst durch JSON (Zahlen sind danach
## Kommazahlen). Der Test speichert in den Wegwerf-Slot 96 und löscht ihn am Ende.
## Die Knopfliste des Inventars prüft inventar_selftest.gd.

const STADT := "res://scenes/hub/stadt.tscn"
const DUNGEON := "res://scenes/dungeon/dungeon_scene.tscn"
const GEBAEUDE := {"taverne": "res://scenes/hub/tavern.tscn", "haendler": "res://scenes/hub/shop_scene.tscn",
	"schmiede": "res://scenes/hub/smith.tscn"}
const TEST_SLOT := 96
const TEMPO := 10.0
const PORTAL_EBENE := 3  ## Index der Haupt-Ebene, auf der das Portal steht (Ebene 4)

var failures := 0
var _ki: Node


func _initialize() -> void:
	await process_frame
	var waechter := FehlerWaechter.anmelden()
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs != null:
		_vorbereiten(gs)
		_test_ohne_szene()
		await _test_stadt(gs)
		await _test_haupt_ebene(gs)
		await _test_portal(gs)
		await _test_boss_ebenen(gs)
		await _test_risiko_truhe(gs)
		await _test_haendler_fenster(gs)
		await _test_boss_wahl(gs)
		_aufraeumen(gs)
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle KI-Brücken-Tests bestanden")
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
	Loc.set_language("de")
	for hinweis in ["menu", "schmiede", "haendler", "taverne", "inventar", "werkstatt", "lexikon",
			"dungeon", "portal", "kampf"]:
		gs.first_time(hinweis)
	gs.lade_hinweis = {}
	gs.party = TestContent.make_party()
	gs.slot_gesperrt = false
	_check(root.get_node_or_null(^"KiBruecke") == null, "ohne --ki hängt keine Brücke im Spiel")
	_ki = load("res://autoload/ki_bruecke.gd").new()
	_ki.name = "KiBruecke"
	root.add_child(_ki)
	_check(not _ki.aktiv and _ki._server == null and not _ki.is_processing(), "ohne --ki öffnet sie keinen Port und bleibt aus")
	_ki.aktiv = true


func _aufraeumen(gs: Node) -> void:
	Engine.time_scale = 1.0
	Loc.set_language("de")
	gs.clear_run()
	gs.slot_gesperrt = true
	SaveManager.delete_save(SaveManager.path_for_slot(TEST_SLOT))
	_ki.free()


func _bilder(anzahl: int) -> void:
	for i in anzahl:
		await process_frame


## Wartet auf die Szene `pfad`; `alte` ist die Instanz-ID einer früheren
## Instanz derselben Szene. null, wenn sie nicht kommt.
func _szene(pfad: String, alte := 0) -> Node:
	for i in 300:
		await process_frame
		var szene := current_scene
		if szene != null and szene.get_instance_id() != alte and szene.scene_file_path == pfad and szene.is_node_ready():
			await _bilder(3)
			return current_scene
	return null


## Dungeon-Szene zum laufenden Lauf, ohne Gegner: Niemand hält den
## Autopiloten auf, und keiner rückt nach.
func _dungeon_laden() -> Node:
	var alte := current_scene.get_instance_id() if current_scene != null else 0
	change_scene_to_file(DUNGEON)
	var dungeon: Node = await _szene(DUNGEON, alte)
	_gegner_weg(dungeon)
	return dungeon


func _gegner_weg(dungeon: Node) -> void:
	if dungeon != null:
		dungeon._enemies.clear()
		dungeon._gegner_max = 0


## Zustand, wie ihn der Mod liest: durch JSON. Die Brücke verfolgt die Szene
## sonst in _process, und eine frische gilt erst nach kurzer Ruhe als bereit.
func _zustand() -> Dictionary:
	_ki._szene_verfolgen()
	_ki._szene_seit_ms = -_ki.SZENE_RUHE_MS
	var gelesen: Variant = JSON.parse_string(JSON.stringify(_ki.zustand(0)))
	if not gelesen is Dictionary:
		_check(false, "der Zustand ist als JSON lesbar")
		return {}
	return gelesen


func _aktion(befehl: Dictionary) -> String:
	_ki._szene_verfolgen()
	# Auch der Befehl kommt als JSON an.
	return _ki._aktion(JSON.parse_string(JSON.stringify(befehl)))


## Nummer des Knopfs mit genau dieser Beschriftung (0 = nicht in der Liste).
func _knopf_nr(zustand: Dictionary, text: String) -> int:
	for eintrag in zustand.get("knoepfe", []):
		if String(eintrag["text"]) == text:
			return int(eintrag["nr"])
	return 0


func _knopf_texte(zustand: Dictionary) -> Array:
	return zustand.get("knoepfe", []).map(func(eintrag: Dictionary) -> String: return String(eintrag["text"]))


## Holt den Zustand und drückt den Knopf mit dieser Beschriftung.
func _druecken(text: String) -> bool:
	var nr := _knopf_nr(_zustand(), text)
	return nr > 0 and _aktion({"art": "knopf", "nr": nr}).begins_with("ok")


## Wartet, bis der Autopilot steht.
func _ankommen() -> void:
	Engine.time_scale = TEMPO
	for i in 6000:
		await process_frame
		if _ki._ziel.is_empty():
			break
	Engine.time_scale = 1.0


# --- Ohne Szene, Stadt ---------------------------------------------------------------

func _test_ohne_szene() -> void:
	print("Ohne Szene:")
	var zustand := _zustand()
	_check(zustand["szene"] == "laedt" and not zustand["bereit"] and not zustand.has("dungeon"), "Zustand meldet „laedt“ und nicht bereit")
	_check(_aktion({"art": "gehe", "ziel": "portal"}).begins_with("Fehler: weder im Dungeon noch in der Stadt"),
		"„gehe“ braucht Dungeon oder Stadt")
	_check(_aktion({"art": "gibtsnicht"}).begins_with("Fehler:") and _aktion({}).begins_with("Fehler:"), "unbekannte art ist ein Fehler")


func _test_stadt(gs: Node) -> void:
	print("Stadt:")
	gs.tiefste_ebene = 6
	change_scene_to_file(STADT)
	var stadt: Node = await _szene(STADT)
	_check(stadt != null, "die Stadt lädt")
	if stadt == null:
		return
	# Erst hier geladen: Die Kulisse nennt Net beim Namen, das es beim Übersetzen
	# dieses Skripts (-s) noch nicht gibt.
	var kulisse: GDScript = load("res://scripts/stil3d/stadt_kulisse.gd")
	var zustand := _zustand()
	_check(zustand["szene"] == "menue" and zustand["bereit"] and not zustand.has("dungeon"), "Zustand: Menü, bereit, kein Dungeon")

	# Ungültige Ziele, auch die des Dungeons und das frühere Kartenlager.
	var falsch: Array[String] = []
	for ziel in ["", "kartenlager", "gegner", "treppe", "Portal", "lexikon"]:
		var meldung := _aktion({"art": "gehe", "ziel": ziel})
		if not meldung.begins_with("Fehler:") or not meldung.contains(", ".join(_ki.STADT_ZIELE)):
			falsch.append("%s: %s" % [ziel, meldung])
	_check(falsch.is_empty() and not stadt.fenster_offen() and current_scene == stadt,
		"ungültige Ziele: Fehler mit der Liste der erlaubten, nichts öffnet sich %s" % [falsch])
	_check(_ki.STADT_ZIELE.all(func(ziel: String) -> bool: return kulisse.ORTE.has(StringName(ziel))),
		"jedes erlaubte Ziel ist ein Ort der Stadt")

	# Lagerfeuer: Auswahlfenster.
	_check(_aktion({"art": "gehe", "ziel": "lagerfeuer"}) == "ok: lagerfeuer" and stadt.fenster_offen(), "„gehe lagerfeuer“ öffnet die Auswahl")
	zustand = _zustand()
	_check(_knopf_nr(zustand, "Skill-Werkstatt") > 0 and _knopf_nr(zustand, "Ausrüstung & Inventar") > 0
		and _knopf_nr(zustand, "Zurück (Esc)") > 0, "ihre Knöpfe stehen in der Liste")
	_check(_aktion({"art": "gehe", "ziel": "portal"}).begins_with("Fehler: portal lässt sich gerade nicht öffnen"),
		"solange ein Fenster offen ist, geht kein anderer Ort auf")
	_check(_druecken("Zurück (Esc)") and not stadt.fenster_offen(), "„Zurück“ schließt es")
	await _bilder(30)

	# Dungeon-Tor: Einstiegsfenster.
	_check(_aktion({"art": "gehe", "ziel": "portal"}) == "ok: portal" and stadt.fenster_offen(), "„gehe portal“ öffnet das Einstiegsfenster")
	# Zwischen zwei Befehlen des Mods liegt immer mindestens ein Bild; darin
	# bekommt der Start-Knopf den Fokus.
	await _bilder(2)
	_check(stadt.held_pos == kulisse.tuer(&"portal"), "der Held steht vor dem Tor")
	_check(root.gui_get_focus_owner() == stadt._einstieg_knopf, "der Start-Knopf hat den Fokus")
	zustand = _zustand()
	_check(_knopf_nr(zustand, "Betreten ab Ebene %d" % (gs.einstieg_vorgabe() + 1)) > 0 and _knopf_nr(zustand, "Ebene 1") > 0
		and _knopf_nr(zustand, "Tiefster Einstieg (7)") > 0 and _knopf_nr(zustand, "Zurück (Esc)") > 0,
		"Knöpfe des Einstiegsfensters: %s" % [_knopf_texte(zustand)])
	_check(String(zustand["texte"]).contains("Tiefster besiegter Boss: Ebene 6"), "der Bildschirmtext nennt den tiefsten Boss")
	_check(_druecken("Ebene 1") and _knopf_nr(_zustand(), "Betreten ab Ebene 1") > 0, "Sprung auf Ebene 1")
	_check(_druecken("Tiefster Einstieg (7)") and _knopf_nr(_zustand(), "Betreten ab Ebene 7") > 0, "Sprung auf den tiefsten Einstieg")
	_check(_druecken("‹") and _knopf_nr(_zustand(), "Betreten ab Ebene 4") > 0, "ein Abschnitt zurück")
	_check(_druecken("Betreten ab Ebene 4"), "der Start-Knopf lässt sich drücken")
	var dungeon: Node = await _szene(DUNGEON)
	_check(dungeon != null, "danach steht die Party im Dungeon")
	zustand = _zustand()
	_check(zustand["szene"] == "dungeon" and zustand["dungeon"]["ort"] == "haupt" and zustand["dungeon"]["ebene"] == "4",
		"auf der gewählten Ebene")
	gs.clear_run()

	# Gebäude: Szenenwechsel; dort gibt es kein „gehe“.
	for ziel: String in GEBAEUDE:
		change_scene_to_file(STADT)
		await _szene(STADT)
		var ok := _aktion({"art": "gehe", "ziel": ziel}) == "ok: " + ziel
		var gebaeude: Node = await _szene(GEBAEUDE[ziel])
		_check(ok and gebaeude != null, "„gehe %s“ führt hinein" % ziel)
		_check(_aktion({"art": "gehe", "ziel": "portal"}).begins_with("Fehler: weder im Dungeon noch in der Stadt")
			and _zustand()["szene"] == "menue", "%s: von drinnen geht „gehe“ nicht" % ziel)


# --- Haupt-Dungeon --------------------------------------------------------------------

## Lauf-Seed, bei dem auf der Ebene ein Portal steht, möglichst weit vom
## Eingang: Der Held darf es nicht schon beim Betreten sehen.
## Rückgabe: [Lauf-Seed, Zelle].
func _portal_suchen(ebene: int) -> Array:
	var bestes := [0, Vector2i(-1, -1)]
	var weiteste := -1.0
	var gefunden := 0
	for run_seed in range(1, 1500):
		if not DungeonPortale.hat_portal(ebene, run_seed):
			continue
		var map := DungeonGenerator.generate(HauptDungeon.karte_fuer(ebene), ebene, -1, -1, run_seed)
		for ereignis in map.events:
			if ereignis["type"] == DungeonGenerator.EventType.PORTAL:
				var abstand := Vector2(ereignis["cell"] - map.spawn).length()
				if abstand > weiteste:
					weiteste = abstand
					bestes = [run_seed, ereignis["cell"]]
		gefunden += 1
		if gefunden >= 40:
			break
	return bestes


func _test_haupt_ebene(gs: Node) -> void:
	print("Haupt-Ebene, Portal suchen und ansteuern:")
	var fund := _portal_suchen(PORTAL_EBENE)
	var portal: Vector2i = fund[1]
	_check(portal.x >= 0, "Lauf mit Portal auf Ebene %d gefunden (Seed %d)" % [PORTAL_EBENE + 1, fund[0]])
	gs.start_run(PORTAL_EBENE, int(fund[0]))
	var dungeon: Node = await _dungeon_laden()
	_check(dungeon != null, "die Dungeon-Szene lädt")
	if dungeon == null:
		return
	var zustand := _zustand()
	var daten: Dictionary = zustand["dungeon"]
	_check(zustand["szene"] == "dungeon" and zustand["bereit"], "Zustand: Dungeon, bereit")
	_check(daten["ort"] == "haupt" and daten["ebene"] == str(PORTAL_EBENE + 1) and not daten.has("ruecksprung_ebene"),
		"Ort „haupt“, Ebene ab 1 gezählt, keine Rücksprung-Ebene")
	_check(int(daten["stufe"]) == HauptDungeon.stufe(PORTAL_EBENE) and int(daten["stufe"]) == dungeon._stufe()
		and daten["karte"] == HauptDungeon.karte_fuer(PORTAL_EBENE).display_name,
		"Stufe %d und Abschnitt „%s“ wie im Spiel" % [daten["stufe"], daten["karte"]])

	# Noch nicht gesehen: kein Hinweis auf das Portal, auch nicht über einen Umweg.
	_check(not dungeon._explored_cells.has(portal), "Vorbedingung: Das Portal ist beim Betreten nicht im Bild")
	_check(int(daten["portal_weg"]) == -1 and daten["ereignisse"].all(func(e: Dictionary) -> bool: return e["typ"] != "PORTAL"),
		"unerkundetes Portal: portal_weg -1, nicht unter den Ereignissen")
	var hier: Vector2 = dungeon.player_pos
	for ziel in ["portal", "treppe", "boss", "tresor", "truhe", "gegner", "ereignis", "kartenlager", ""]:
		if ziel == "treppe" and dungeon._explored_cells.has(dungeon.map.stairs_cell):
			continue
		_check(_aktion({"art": "gehe", "ziel": ziel}).begins_with("Fehler:") and _ki._ziel.is_empty(),
			"„gehe %s“ ohne bekanntes Ziel: Fehler, kein Autopilot" % ziel)
	_check(_aktion({"art": "gehe", "ziel": "kartenlager"}).contains(", ".join(_ki.DUNGEON_ZIELE)), "der Fehler nennt die erlaubten Ziele, auch das Portal")
	Loc.set_language("en")
	_check(_aktion({"art": "gehe", "ziel": "portal"}).begins_with("Error:"), "auf Englisch „Error:“")
	Loc.set_language("de")
	await _bilder(5)
	_check(dungeon.player_pos == hier, "der Held bleibt dabei stehen")

	# Portal kommt ins Bild (am Portal vorbei), dann zurück zum Eingang.
	dungeon.player_pos = DungeonMap.cell_center_px(_freies_feld_bei(dungeon.map, portal, 3))
	await _bilder(10)
	dungeon.player_pos = hier
	await _bilder(10)
	zustand = _zustand()
	daten = zustand["dungeon"]
	var weg: Dictionary = dungeon.map.distances_from(dungeon._pos_to_cell(hier))
	_check(dungeon._explored_cells.has(portal) and int(daten["portal_weg"]) == int(weg[portal]) and int(daten["portal_weg"]) > 0,
		"erkundetes Portal: portal_weg %d ist die Weglänge" % daten["portal_weg"])
	_check(daten["ereignisse"].any(func(e: Dictionary) -> bool:
		return e["typ"] == "PORTAL" and int(e["weg"]) == int(daten["portal_weg"])), "es steht auch unter den Ereignissen")

	# Hinlaufen und [E].
	_check(_aktion({"art": "gehe", "ziel": "portal"}).begins_with("ok:") and _ki._ziel["art"] == "portal", "„gehe portal“ läuft los")
	zustand = _zustand()
	_check(not zustand["bereit"] and zustand["dungeon"]["unterwegs_zu"] == "portal", "unterwegs: nicht bereit")
	await _ankommen()
	zustand = _zustand()
	daten = zustand["dungeon"]
	_check(current_scene == dungeon and dungeon._pos_to_cell(dungeon.player_pos) == portal and int(daten["portal_weg"]) == 0,
		"der Held steht am Portal (%s)" % zustand.get("autopilot", ""))
	_check(zustand["bereit"] and daten.get("ereignis_nah", {}).get("typ", "") == "PORTAL"
		and String(daten.get("ereignis_nah", {}).get("text", "")).begins_with("Portal ["), "ereignis_nah meldet es mit seinem Hinweis")
	_check(not gs.im_portal() and not dungeon.portal_offen(), "Ankommen allein löst nichts aus")
	_check(await _portal_fragen(dungeon), "„interagieren“ öffnet die Rückfrage")
	zustand = _zustand()
	var karte := PortalKarte.fuer_portal(int(fund[0]), PORTAL_EBENE)
	var texte := String(zustand.get("texte", ""))
	_check(texte.contains("Gegnerstufe %d" % DungeonGenerator.gegner_stufe(karte, karte.portal_ebenen))
		and texte.contains(CardFactory.biome_name(karte.biome)) and texte.contains("Rückkehr zu Ebene %d" % (PORTAL_EBENE + 1)),
		"der Bildschirmtext nennt Stufe, Biom und Rückkehr: %s" % texte.replace("\n", " | "))
	_check(_knopf_nr(zustand, "Portal betreten") > 0, "Knöpfe: %s" % [_knopf_texte(zustand)])


func _freies_feld_bei(map: DungeonMap, zelle: Vector2i, schritte: int) -> Vector2i:
	var weg := map.distances_from(zelle)
	for feld: Vector2i in weg:
		if int(weg[feld]) == schritte:
			return feld
	return zelle


## [E] vor dem Portal. Steht der Hinweis noch aus, zeigt der erste Druck ihn.
func _portal_fragen(dungeon: Node) -> bool:
	for i in 3:
		if _aktion({"art": "taste", "taste": "interagieren"}) != "ok":
			return false
		await _bilder(3)
		if dungeon.portal_offen():
			return true
	return false


# --- Portal-Karte -------------------------------------------------------------------------

## Schließt an _test_haupt_ebene an: Die Rückfrage am Portal ist offen.
func _test_portal(gs: Node) -> void:
	print("Portal-Karte:")
	var alte := current_scene.get_instance_id()
	_check(_druecken("Portal betreten"), "„Portal betreten“ drücken")
	var dungeon: Node = await _szene(DUNGEON, alte)
	_check(dungeon != null and gs.im_portal(), "die Party ist in der Portal-Karte")
	if dungeon == null:
		return
	_gegner_weg(dungeon)
	var zustand := _zustand()
	var daten: Dictionary = zustand["dungeon"]
	var karte: DungeonCard = gs.current_run["card"]
	_check(daten["ort"] == "portal" and daten["ebene"] == "1" and int(daten["ruecksprung_ebene"]) == PORTAL_EBENE + 1,
		"Ort „portal“, eigene Ebenenzählung, Rücksprung auf Ebene %d" % (PORTAL_EBENE + 1))
	_check(daten["karte"] == karte.display_name and int(daten["stufe"]) == DungeonGenerator.gegner_stufe(karte, 0)
		and daten["sonderregel"] == Sonderregeln.name_von(karte), "Name, Stufe und Sonderregel der Portal-Karte (%s)" % daten["karte"])
	_check(int(daten["portal_weg"]) == -1 and _aktion({"art": "gehe", "ziel": "portal"}).begins_with("Fehler:"),
		"im Portal gibt es kein weiteres")

	# Esc: Rückfrage, dann zurück auf die Haupt-Ebene.
	alte = dungeon.get_instance_id()
	_check(_aktion({"art": "taste", "taste": "esc"}) == "ok", "Esc")
	await _bilder(3)
	_check(_druecken("Portal-Karte verlassen"), "Rückfrage: „Portal-Karte verlassen“")
	dungeon = await _szene(DUNGEON, alte)
	_check(dungeon != null and not gs.im_portal(), "die Party ist zurück im Haupt-Dungeon")
	if dungeon == null:
		return
	_gegner_weg(dungeon)
	zustand = _zustand()
	daten = zustand["dungeon"]
	_check(daten["ort"] == "haupt" and daten["ebene"] == str(PORTAL_EBENE + 1) and not daten.has("ruecksprung_ebene"),
		"auf der Ebene des Portals")
	_check(int(daten["portal_weg"]) == -1 and not daten.has("ereignis_nah") and _aktion({"art": "gehe", "ziel": "portal"}).begins_with("Fehler:"),
		"das benutzte Portal ist weg")


func _test_boss_ebenen(gs: Node) -> void:
	print("Boss-Ebenen:")
	gs.ebene_wechseln(5)
	var dungeon: Node = await _dungeon_laden()
	var daten: Dictionary = _zustand()["dungeon"]
	_check(daten["ort"] == "haupt" and daten["ebene"] == "Boss" and int(daten["stufe"]) == dungeon._stufe()
		and not daten.has("ruecksprung_ebene"), "Haupt-Dungeon: „Boss“ statt einer Zahl")
	dungeon._explored_cells[dungeon.map.boss_cell] = true
	_check(int(_zustand()["dungeon"].get("boss_weg", -1)) > 0, "gesehener Boss: boss_weg")

	gs.ebene_wechseln(PORTAL_EBENE)
	var karte := TestContent.portal_karte(6, 4711, 1)
	gs.portal_betreten(karte, PORTAL_EBENE * 1000 + 5, PORTAL_EBENE)
	gs.ebene_wechseln(karte.portal_ebenen)
	dungeon = await _dungeon_laden()
	daten = _zustand()["dungeon"]
	_check(daten["ort"] == "portal" and daten["ebene"] == "Boss" and int(daten["ruecksprung_ebene"]) == PORTAL_EBENE + 1
		and int(daten["stufe"]) == DungeonGenerator.gegner_stufe(karte, karte.portal_ebenen), "Portal-Karte: „Boss“, Rücksprung und Stufe %d" % daten["stufe"])
	# Boss besiegt: Das Ergebnisfenster ist bedienbar und führt zurück.
	gs.current_run["boss_defeated"] = true
	dungeon = await _dungeon_laden()
	var zustand := _zustand()
	var praemie: Dictionary = gs.portal_praemie(karte)
	_check(zustand["bereit"] and String(zustand.get("texte", "")).contains("Portal-Karte abgeschlossen")
		and String(zustand["texte"]).contains("Abschlussprämie: +%d Gold" % praemie["gold"]), "Ergebnisfenster im Bildschirmtext")
	_check(not zustand["dungeon"].has("boss_weg"), "der besiegte Boss ist kein Ziel mehr")
	var gold_vorher: int = gs.gold
	var alte := dungeon.get_instance_id()
	_check(_druecken("Zurück zu Ebene %d" % (PORTAL_EBENE + 1)), "Knopf „Zurück zu Ebene %d“" % (PORTAL_EBENE + 1))
	dungeon = await _szene(DUNGEON, alte)
	daten = _zustand()["dungeon"]
	_check(dungeon != null and daten["ort"] == "haupt" and daten["ebene"] == str(PORTAL_EBENE + 1)
		and gs.gold == gold_vorher + int(praemie["gold"]), "danach Haupt-Ebene %d, die Prämie ist gebucht" % (PORTAL_EBENE + 1))


# --- Risiko-Truhe --------------------------------------------------------------------------

## Risiko-Truhen öffnen nur per [E]: Der Autopilot läuft über eine hinweg, ohne
## etwas auszulösen, und bleibt an der angesteuerten stehen.
func _test_risiko_truhe(gs: Node) -> void:
	print("Risiko-Truhe: ansteuern und mit „interagieren“ öffnen:")
	gs.clear_run()
	gs.start_run(PORTAL_EBENE, 1)
	var dungeon: Node = await _dungeon_laden()
	_check(dungeon != null, "die Dungeon-Szene lädt")
	if dungeon == null:
		return
	# Ziel 8 Schritte weiter, auf halbem Weg eine zweite Truhe.
	var start: Vector2i = dungeon._pos_to_cell(dungeon.player_pos)
	var weg: Dictionary = dungeon.map.distances_from(start)
	var ziel := Vector2i(-1, -1)
	for feld: Vector2i in weg:
		if int(weg[feld]) == 8 and dungeon._explored_cells.has(feld):
			ziel = feld
			break
	_check(ziel.x >= 0, "ein sichtbares Feld liegt 8 Schritte entfernt")
	if ziel.x < 0:
		return
	var halb := ziel
	while int(weg[halb]) > 4:
		for schritt: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if int(weg.get(halb + schritt, 99)) == int(weg[halb]) - 1:
				halb += schritt
				break
	var typ := DungeonGenerator.EventType.RISK_CHEST
	var truhe := {"id": 990, "type": typ, "pos": DungeonMap.cell_center_px(ziel)}
	var andere := {"id": 991, "type": typ, "pos": DungeonMap.cell_center_px(halb)}
	dungeon._chests.clear()
	dungeon._events.assign([truhe, andere])
	var gesperrt: Dictionary = _ki._ausloese_felder(dungeon, Vector2i(-1, -1))
	_check(not gesperrt.has(ziel) and not gesperrt.has(halb), "der Autopilot meidet Risiko-Truhen nicht mehr")
	var gold: int = gs.gold
	_check(_aktion({"art": "gehe", "ziel": "ereignis", "id": 990}).begins_with("ok:"), "„gehe ereignis“ läuft los")
	await _ankommen()
	var nah: Dictionary = _zustand()["dungeon"].get("ereignis_nah", {})
	_check(current_scene == dungeon and dungeon._pos_to_cell(dungeon.player_pos) == ziel, "der Held steht an der Truhe")
	_check(dungeon._events.size() == 2 and gs.gold == gold, "Ankommen und Vorbeilaufen öffnen keine der beiden")
	_check(nah.get("typ", "") == "RISK_CHEST" and String(nah.get("text", "")).contains("Mimic"),
		"ereignis_nah nennt sie samt Risiko („%s“)" % nah.get("text", ""))
	for s in 200:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		if rng.randf() >= DungeonGenerator.RISIKO_MIMIC:
			dungeon._zufall_seed = s  # Beute statt Mimic
			break
	_check(_aktion({"art": "taste", "taste": "interagieren"}) == "ok", "„interagieren“ geht durch")
	await _bilder(3)
	_check(current_scene == dungeon and dungeon._events == [andere] and gs.gold > gold, "die Truhe ist offen (+%d Gold), die andere bleibt zu" % (gs.gold - gold))
	gs.clear_run()


# --- Fenster vor der Welt --------------------------------------------------------------------

## Text und Knopf auf einer eigenen Ebene, um zu sehen, was die Brücke davon meldet.
func _marke(eltern: Node, name: String, ebene: int) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = ebene
	var box := VBoxContainer.new()
	var text := Label.new()
	text.text = "Text " + name
	var knopf := Button.new()
	knopf.text = "Knopf " + name
	box.add_child(text)
	box.add_child(knopf)
	layer.add_child(box)
	eltern.add_child(layer)
	return layer


## Wartet wie der Mod mit warten=1, bis die Brücke „bereit“ meldet (höchstens 2 s).
func _auf_bereit() -> bool:
	for i in 100:
		if _zustand()["bereit"]:
			return true
		await create_timer(0.02, true, false, true).timeout
	return false


func _test_haendler_fenster(gs: Node) -> void:
	print("Fahrender Händler: Fenster lesen, abwarten und kaufen:")
	gs.start_run(PORTAL_EBENE, 1)
	gs.gold = 1 << 40
	var dungeon: Node = await _dungeon_laden()
	_check(dungeon != null, "die Dungeon-Szene lädt")
	if dungeon == null:
		return
	var event := {"id": 990, "type": DungeonGenerator.EventType.HAENDLER, "pos": dungeon.player_pos}
	dungeon._events.append(event)
	var dahinter := _marke(dungeon, "dahinter", 10)
	var darueber := _marke(root, "darüber", 90)
	_check(_knopf_nr(_zustand(), "Knopf dahinter") > 0, "ohne Fenster steht der Knopf der Szene in der Liste")
	dungeon._haendler_oeffnen(event)
	var zustand := _zustand()
	_check(not zustand["bereit"], "gerade geöffnet: noch nicht bereit")
	_check(await _auf_bereit(), "nach der Sperre des Fensters bereit")
	_check(_druecken("Ausrüstung") and not _zustand()["bereit"], "Reiter „Ausrüstung“: das Fenster sperrt wieder kurz")
	_check(await _auf_bereit(), "danach bereit")
	zustand = _zustand()
	var waren: Array = dungeon._haendler_fenster.get_meta(&"waren")
	var teil: ItemInstance = waren[0]["teil"]
	var verdeckt: ItemInstance = waren[1]["teil"]
	var texte := String(zustand.get("texte", ""))
	var erwartet: Array[String] = [teil.get_display_name(), LootGenerator.rarity_name(teil.rarity), "Stufe %d" % teil.item_level]
	var info: GDScript = load("res://scripts/ui/item_info.gd")
	for i in teil.affixes.size():
		erwartet.append(info.affix_text(teil, i))
	for wert: Array in info.werte(teil):
		if int(wert[2]) != 0:
			erwartet.append("+%d" % int(wert[2]))
	var fehlt := erwartet.filter(func(e: String) -> bool: return not texte.contains(e))
	_check(erwartet.size() > 6 and fehlt.is_empty(), "Name, Seltenheit, Stufe und Werte des offenen Teils stehen im Text %s" % [fehlt])
	_check(not texte.contains(verdeckt.get_display_name()) and texte.contains("Verdecktes Teil"), "das verdeckte bleibt verdeckt")
	var knoepfe := _knopf_texte(zustand)
	_check(not texte.contains("Text dahinter") and "Knopf dahinter" not in knoepfe, "was das Fenster verdeckt, fehlt")
	_check(texte.contains("Text darüber") and "Knopf darüber" in knoepfe, "was über dem Fenster liegt, bleibt")
	knoepfe.erase("Knopf darüber")
	var preis := int(waren[0]["preis"])
	_check(knoepfe == ["Tausch", "Kaufen für %d Gold" % preis, "Kaufen für %d Gold" % int(waren[1]["preis"]), "Schließen"],
		"sonst nur seine eigenen Knöpfe %s" % [knoepfe])
	_check(_druecken("Kaufen für %d Gold" % preis) and not _zustand()["bereit"], "die Rückfrage sperrt kurz")
	_check(await _auf_bereit() and _druecken("Wirklich kaufen? (%d Gold)" % preis) and gs.inventory.back() == teil,
		"sobald „bereit“ kommt, zählt der bestätigende Druck")
	_check(await _auf_bereit() and String(_zustand()["texte"]).contains("Gekauft: " + teil.get_display_name()), "das Ergebnis steht im Text")
	_check(_druecken("Schließen"), "„Schließen“")
	await _bilder(2)
	zustand = _zustand()
	_check(dungeon._haendler_fenster == null and zustand["bereit"] and not zustand.has("texte") and _knopf_nr(zustand, "Knopf dahinter") > 0,
		"danach wieder die Szene")
	dahinter.queue_free()
	darueber.queue_free()
	gs.inventory.clear()
	await _bilder(2)


func _test_boss_wahl(gs: Node) -> void:
	print("Boss-Wahl über dem Rastlager und in der Stadt:")
	var bw: GDScript = load("res://scripts/ui/boss_wahl_fenster.gd")
	var logik: GDScript = load("res://scripts/loot/boss_wahl.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var wahl: Dictionary = logik.angebote(5, gs.party, rng)
	gs.boss_wahlen.assign([wahl])
	gs.ebene_wechseln(5)
	gs.current_run["boss_defeated"] = true
	var dungeon: Node = await _dungeon_laden()
	var fenster: Node = bw.offenes(dungeon) if dungeon != null else null
	_check(fenster != null and dungeon._abschluss != null, "die Wahl steht über dem Rastlager")
	if fenster == null:
		return
	# Neu geöffnet, damit die Sperre sicher noch läuft.
	bw.schliessen(dungeon)
	await _bilder(2)
	_check(_knopf_texte(_zustand()).any(func(t: String) -> bool: return t.begins_with("Weiter hinab")), "ohne die Wahl: die Knöpfe des Rastlagers")
	fenster = bw.pruefen(dungeon)
	_check(not _zustand()["bereit"], "gerade geöffnet: noch nicht bereit")
	_check(await _auf_bereit(), "nach der Sperre bereit")
	var zustand := _zustand()
	var texte := String(zustand.get("texte", ""))
	var teil: ItemInstance = wahl["teil"]
	var info: GDScript = load("res://scripts/ui/item_info.gd")
	var erwartet: Array[String] = ["Belohnung wählen"]
	for i in teil.affixes.size():
		if teil.affixes[i].boss_id != &"":
			erwartet.append(info.affix_text(teil, i))
	for id: StringName in wahl["buendel"]:
		erwartet.append(("%d × %s" % [int(wahl["buendel"][id]), MaterialLibrary.display_name(id)]).replace(" ", "\u00a0"))
	var fehlt := erwartet.filter(func(e: String) -> bool: return not texte.contains(e))
	_check(erwartet.size() == 6 and fehlt.is_empty(), "Boss-Affix und Inhalt des Bündels stehen im Text %s" % [fehlt])
	var rune := "1 × " + MaterialLibrary.display_name(wahl["rune"])
	var knoepfe := _knopf_texte(zustand)
	_check(knoepfe.size() == 3 and String(knoepfe[0]).begins_with(teil.get_display_name()) and knoepfe[1] == rune
		and not texte.contains("Weiter hinab") and not texte.contains("Rastlager"), "nur die drei Angebote, nichts vom Rastlager dahinter %s" % [knoepfe])
	var runen: int = gs.material_count(wahl["rune"])
	_check(_druecken(rune) and gs.material_count(wahl["rune"]) == runen + 1 and gs.boss_wahlen.is_empty(), "sobald „bereit“ kommt, zählt der Druck")
	await _bilder(2)
	_check(_knopf_texte(_zustand()).any(func(t: String) -> bool: return t.begins_with("Weiter hinab")), "danach wieder das Rastlager")

	# In der Stadt (nach Abbruch oder Laden) genauso.
	gs.clear_run()
	gs.boss_wahlen.assign([logik.angebote(5, gs.party, rng)])
	change_scene_to_file(STADT)
	var stadt: Node = await _szene(STADT)
	await _bilder(3)
	_check(stadt != null and bw.offenes(stadt) != null and await _auf_bereit() and _knopf_texte(_zustand()).size() == 3
		and String(_zustand()["texte"]).begins_with("Belohnung wählen"), "Stadt: nur die drei Angebote %s" % [_knopf_texte(_zustand())])
	gs.boss_wahlen.clear()
	if stadt != null:
		bw.schliessen(stadt)
	await _bilder(2)
