extends SceneTree
## Headless-Selbsttest „Weniger Handgriffe“: der selbst gepackte Stand und das
## Auffüllen (Regeln, Spielstand, Knopf im Inventar), das Feldfenster im
## Dungeon (Taste Q, WASD + E) und alte Belegungen, die Q schon nutzen.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/handgriffe_selftest.gd
##
## Szenen und UI-Skripte hängen an Autoloads: erst nach dem ersten Bild per
## load() laden. Speichern ist gesperrt (Wegwerf-Slot 97), alles im Speicher.

var failures := 0


func _initialize() -> void:
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	await process_frame
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs == null:
		_ende()
		return
	gs.slot_gesperrt = true
	SaveManager.active_slot = 97
	var waechter := FehlerWaechter.anmelden()
	_test_gepackt()
	_test_auffuellen()
	_test_spielstand()
	_test_tasten()
	await _test_inventar(gs)
	await _test_feldfenster(gs)
	await _test_funde_gross()
	failures += waechter.fehler_melden()
	_ende()


func _ende() -> void:
	if failures == 0:
		print("SELFTEST OK — alle Handgriff-Tests bestanden")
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


func _held(name: String) -> Combatant:
	var stats := StatBlock.new()
	stats.vitality = 8
	stats.spirit = 6
	return Combatant.create(name, stats, true)


## Stadt mit zwei Helden und vollem Vorrat, ohne Autoload.
func _stadt() -> Node:
	var state: Node = load("res://autoload/game_state.gd").new()
	state.party.append(_held("A"))
	state.party.append(_held("B"))
	for id in [&"heiltrank", &"manatrank", &"gegengift"]:
		state.add_consumable(id, 30)
	return state


## „3h 1m“ — Heiltränke und Manatränke in einer Liste.
func _zahl(liste: Array[StringName]) -> String:
	return "%dh %dm" % [liste.count(&"heiltrank"), liste.count(&"manatrank")]


func _test_gepackt() -> void:
	print("Gepackter Stand — ändert sich nur beim Umpacken von Hand in der Stadt:")
	var state := _stadt()
	var a: Combatant = state.party[0]
	var b: Combatant = state.party[1]
	for i in 3:
		state.in_inventar_legen(a, &"heiltrank")
	state.in_inventar_legen(a, &"manatrank")
	_check(_zahl(a.gepackt) == "3h 1m" and b.gepackt.is_empty(), "Einpacken: gepackt %s" % _zahl(a.gepackt))
	a.item_nehmen(&"heiltrank")
	a.item_nehmen(&"heiltrank")
	_check(_zahl(a.gepackt) == "3h 1m" and a.gepackt_fehlt() == ([&"heiltrank", &"heiltrank"] as Array[StringName]),
		"Verbrauch ändert ihn nicht, zwei Heiltränke fehlen")
	state.start_run(CardFactory.make_starter_card())
	var beim_start := _zahl(a.gepackt)
	a.item_nehmen(&"manatrank")
	a.item_einstecken(&"gegengift")
	a.item_einstecken(&"manatrank")
	state.trank_geben(a, 0, b)
	_check(beim_start == "3h 1m" and _zahl(a.gepackt) == "3h 1m" and b.gepackt.is_empty(),
		"Aufbruch, Funde und Umpacken im Dungeon ändern ihn nicht (%s)" % _zahl(a.gepackt))
	state.clear_run()
	_check(_zahl(a.gepackt) == "3h 1m", "auch das Laufende nicht")

	# Von Hand in der Stadt, je Sorte.
	a.items.assign([&"heiltrank"])
	a.gepackt.assign([&"heiltrank", &"heiltrank", &"heiltrank", &"manatrank"])
	b.items.clear()
	state.in_inventar_legen(a, &"heiltrank")
	_check(_zahl(a.gepackt) == "3h 1m", "Nachlegen unter dem Stand: unverändert (%s)" % _zahl(a.gepackt))
	state.in_vorrat_legen(a, 0)
	_check(_zahl(a.gepackt) == "2h 1m", "Herausnehmen: eins weniger (%s)" % _zahl(a.gepackt))
	a.items.assign([&"heiltrank", &"heiltrank", &"heiltrank"])
	state.in_vorrat_legen(a, 0)
	_check(_zahl(a.gepackt) == "2h 1m", "ein Überschuss geht zuerst (%s)" % _zahl(a.gepackt))
	state.in_inventar_legen(a, &"heiltrank")
	_check(_zahl(a.gepackt) == "3h 1m", "mehr gepackt als zuvor: die neue Zahl gilt (%s)" % _zahl(a.gepackt))
	a.items.assign([&"heiltrank", &"heiltrank"])
	a.gepackt.assign([&"heiltrank", &"heiltrank"])
	state.trank_geben(a, 0, b)
	_check(_zahl(a.gepackt) == "1h 0m" and _zahl(b.gepackt) == "1h 0m",
		"Geben in der Stadt wandert mit (%s | %s)" % [_zahl(a.gepackt), _zahl(b.gepackt)])

	# Nie mehr als die Plätze: Fehlendes anderer Sorten weicht.
	a.items.clear()
	a.gepackt.clear()
	for i in 10:
		state.in_inventar_legen(a, &"heiltrank")
	a.items.clear()
	for i in 4:
		state.in_inventar_legen(a, &"manatrank")
	_check(a.gepackt.size() == Combatant.ITEM_PLAETZE and _zahl(a.gepackt) == "6h 4m",
		"volle Liste: für neu Gepacktes weicht Fehlendes (%s)" % _zahl(a.gepackt))

	var neu: Node = load("res://autoload/game_state.gd").new()
	neu.reset_to_new_game()
	neu.recruit("Erste", &"krieger")
	var erste: Combatant = neu.party[0]
	_check(not erste.items.is_empty() and erste.gepackt == erste.items, "die Startausstattung gilt als gepackt")
	state.free()
	neu.free()


func _test_auffuellen() -> void:
	print("Auffüllen — nur aus dem Vorrat, nur in der Stadt, nimmt nichts heraus:")
	var state := _stadt()
	var a: Combatant = state.party[0]
	var b: Combatant = state.party[1]
	a.gepackt.assign([&"heiltrank", &"heiltrank", &"heiltrank", &"manatrank"])
	a.items.assign([&"heiltrank", &"gegengift"])
	b.gepackt.assign([&"heiltrank"])
	state.consumables = {&"heiltrank": 2, &"manatrank": 0}
	var plan: Array = state.auffuell_plan()
	_check(plan[0]["nehmen"].size() == 2 and plan[0]["vorrat_fehlt"] == {&"manatrank": 1}
		and plan[1]["nehmen"].is_empty() and plan[1]["vorrat_fehlt"] == {&"heiltrank": 1},
		"Plan: der Vorrat wird in Party-Reihenfolge geteilt, Fehlendes genannt")
	_check(a.items.size() == 2 and state.consumable_count(&"heiltrank") == 2, "der Plan ändert nichts")
	_check(state.auffuellen() == 2 and _zahl(a.items) == "3h 0m" and &"gegengift" in a.items
		and state.consumable_count(&"heiltrank") == 0 and b.items.is_empty(),
		"zwei Heiltränke eingesteckt, das Gegengift bleibt")
	_check(_zahl(a.gepackt) == "3h 1m" and a.gepackt.size() == 4, "Auffüllen ändert den gepackten Stand nicht")
	a.items.clear()
	while a.items_frei() > 1:
		a.item_einstecken(&"gegengift")
	state.consumables = {&"heiltrank": 9, &"manatrank": 9}
	plan = state.auffuell_plan()
	_check(plan[0]["nehmen"].size() == 1 and plan[0]["platz_fehlt"] == {&"heiltrank": 2, &"manatrank": 1},
		"ohne freien Platz wird das genannt %s" % [plan[0]["platz_fehlt"]])
	a.items.clear()
	state.current_run = {"card": CardFactory.make_starter_card(), "floor": 0}
	_check(state.auffuellen() == 0 and a.items.is_empty(), "im Dungeon füllt nichts auf")
	state.free()


func _test_spielstand() -> void:
	print("Spielstand — Feld „gepackt“ je Held:")
	var held := _held("S")
	held.items.assign([&"heiltrank"])
	held.gepackt.assign([&"heiltrank", &"heiltrank", &"manatrank"])
	var zurueck := Combatant.from_dict(held.to_dict())
	_check(zurueck.gepackt == held.gepackt and zurueck.items == held.items, "Rundweg erhält beides")
	held.gepackt.clear()
	zurueck = Combatant.from_dict(held.to_dict())
	_check(zurueck.gepackt.is_empty() and zurueck.items.size() == 1, "bewusst leer bleibt leer")
	var alt := held.to_dict()
	alt.erase("gepackt")
	zurueck = Combatant.from_dict(alt)
	_check(zurueck.gepackt == zurueck.items and zurueck.items.size() == 1,
		"alter Stand ohne Feld: das getragene Inventar gilt als gepackt")
	alt["gepackt"] = ["unbekannt", "manatrank"]
	_check(Combatant.from_dict(alt).gepackt == ([&"manatrank"] as Array[StringName]), "Unbekanntes fällt weg")


func _belegung(gespeichert: Dictionary) -> int:
	var settings: Node = load("res://autoload/settings.gd").new()
	for action in settings.ACTIONS:
		settings.keybinds[action] = settings.ACTIONS[action]["key"]
	settings.apply_dict({"keybinds": gespeichert})
	var taste: int = settings.keybinds[&"open_feld"]
	settings.free()
	return taste


func _test_tasten() -> void:
	print("Taste Q — alte Belegungen behalten ihre Taste:")
	_check(_belegung({}) == KEY_Q and _belegung({"interact": KEY_E, "move_up": KEY_W}) == KEY_Q,
		"ohne Kollision: Q")
	_check(_belegung({"interact": KEY_Q}) == KEY_R, "Q war schon Interagieren: das Feldfenster nimmt R")
	_check(_belegung({"move_left": KEY_Q, "interact": KEY_R}) == KEY_F, "Q und R belegt: F")
	_check(_belegung({"interact": KEY_E, "open_feld": KEY_T}) == KEY_T, "eine gespeicherte Wahl bleibt")


# --- Inventar ------------------------------------------------------------------

func _knopf_mit(wurzel: Node, meta: StringName, wert: String) -> Button:
	for knoten in wurzel.find_children("*", "Button", true, false):
		if not knoten.is_queued_for_deletion() and String(knoten.get_meta(meta, "")) == wert:
			return knoten as Button
	return null


func _texte(wurzel: Node) -> String:
	var teile: Array[String] = []
	for knoten in wurzel.find_children("*", "Label", true, false):
		if not knoten.is_queued_for_deletion():
			teile.append((knoten as Label).text)
	return "\n".join(teile)


func _geister(wurzel: Node) -> int:
	var anzahl := 0
	for knoten in wurzel.find_children("*", "Panel", true, false):
		if not knoten.is_queued_for_deletion() and knoten.has_meta(&"fehlt"):
			anzahl += 1
	return anzahl


func _party(gs: Node) -> Array[Combatant]:
	gs.reset_to_new_game()
	for hinweis in ["dungeon", "kampf", "menu", "werkstatt", "inventar", "schmiede", "haendler", "taverne"]:
		gs.first_time(hinweis)  # ein neuer Stand zeigte sie wieder
	gs.consumables.clear()
	gs.party.assign(TestContent.make_party())
	for held: Combatant in gs.party:
		held.items.clear()
		held.gepackt.clear()
	return gs.party


func _test_inventar(gs: Node) -> void:
	print("Inventar: „Wie gepackt auffüllen“:")
	var party := _party(gs)
	party[0].items.assign([&"heiltrank"])
	party[0].gepackt.assign([&"heiltrank", &"heiltrank", &"heiltrank"])
	party[1].gepackt.assign([&"manatrank"])
	gs.add_consumable(&"heiltrank", 5)
	var szene: Node = load("res://scenes/inventory/inventory_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._tab = &"traenke"
	szene._refresh()
	await _bilder(3)
	var knopf := _knopf_mit(szene._vorrat_kopf, &"trank_knopf", "auffuellen:")
	var text := _texte(szene._vorrat_kopf).replace("\u00a0", " ")
	_check(knopf != null and not knopf.disabled, "Knopf bedienbar")
	_check(text.contains("2× Heiltrank, 1× Manatrank") and text.contains(Loc.pick("Nicht im Vorrat: %s",
		"Not in stock: %s") % "1× Manatrank"), "nennt, was fehlt und was der Vorrat nicht hat")
	_check(_geister(szene._inventory_list) == 3, "drei fehlende Tränke blass in den Plätzen")
	_check(party[0].items.size() == 1 and party[1].items.is_empty(), "von selbst füllt sich nichts")
	_check(root.get_visible_rect().encloses(knopf.get_global_rect()), "Knopf im Bild")
	knopf.grab_focus()
	await _taste(KEY_E)
	await _bilder(3)
	knopf = _knopf_mit(szene._vorrat_kopf, &"trank_knopf", "auffuellen:")
	var fokus := root.gui_get_focus_owner()
	_check(party[0].items.size() == 3 and gs.consumable_count(&"heiltrank") == 3 and _geister(szene._inventory_list) == 1,
		"E füllt auf, was der Vorrat hergibt")
	_check(knopf != null and knopf.disabled and fokus != null and szene.is_ancestor_of(fokus)
		and party[0].gepackt.size() == 3, "danach gesperrt, Fokus bleibt im Fenster, gepackter Stand unverändert")
	var kennung := String(fokus.get_meta(&"trank_knopf", "")) if fokus != null else ""
	_check(not kennung.begins_with("vorrat:") and not kennung.begins_with("platz:"),
		"der Fokus liegt nicht auf einer Einpack-Zeile (%s)" % kennung)
	var stand := [party[0].items.size(), party[0].gepackt.size(), gs.consumable_count(&"heiltrank")]
	await _taste(KEY_E)
	await _bilder(3)
	_check([party[0].items.size(), party[0].gepackt.size(), gs.consumable_count(&"heiltrank")] == stand,
		"ein weiterer E-Druck packt nichts ein und ändert den gepackten Stand nicht")
	# Im Dungeon: weder Knopf noch blasse Plätze.
	gs.current_run = {"card": CardFactory.make_starter_card(), "floor": 0}
	szene._refresh()
	await _bilder(2)
	_check(not szene._vorrat_tafel.visible and _geister(szene._inventory_list) == 0,
		"im Dungeon nichts davon")
	gs.current_run = {}
	szene.queue_free()
	await _bilder(2)


# --- Feldfenster ---------------------------------------------------------------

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


func _fokus_kennung() -> String:
	var fokus := root.gui_get_focus_owner()
	return "" if fokus == null else String(fokus.get_meta(&"feld_knopf", ""))


## Jedes sichtbare bedienbare oder beschriftete Element liegt im Bild (oder in
## einer Liste, die selbst im Bild liegt).
func _im_bild(wurzel: Node) -> bool:
	var bild := root.get_visible_rect().grow(1.0)
	for knoten in wurzel.find_children("*", "Control", true, false):
		var c := knoten as Control
		if not (c is BaseButton or c is Label) or not c.is_visible_in_tree():
			continue
		var pruefen: Control = c
		var oben := c.get_parent()
		while oben != null:
			if oben is ScrollContainer:
				pruefen = oben
			oben = oben.get_parent()
		if not bild.encloses(pruefen.get_global_rect()):
			printerr("  außerhalb: %s %s" % [c.get_class(), pruefen.get_global_rect()])
			return false
	return true


func _test_feldfenster(gs: Node) -> void:
	print("Feldfenster im Dungeon:")
	var party := _party(gs)
	var heilung := Skill.new()
	heilung.display_name = "Heilung"
	for id in [&"src_spell", &"elem_holy", &"form_ally"]:
		heilung.blocks.append(BlockLibrary.get_block(id))
	party[2].skills.assign([heilung])
	party[0].items.assign([&"heiltrank", &"heiltrank", &"heiltrank"])
	party[1].items.assign([&"manatrank"])
	party[0].gepackt.assign(party[0].items)
	gs.start_run(CardFactory.make_starter_card())
	party[0].hp = party[0].max_hp - 5
	party[1].hp = 1
	party[1].mp = 0

	var dungeon: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(dungeon)
	current_scene = dungeon
	await _bilder(5)
	dungeon._enemies.clear()
	dungeon._gegner_max = 0
	dungeon._boss_alive = false
	_check(_texte(dungeon._hud).contains(Loc.pick("Tränke & Zauber", "Potions & spells")),
		"das HUD nennt die Taste")

	await _taste(KEY_Q)
	var fenster = load("res://scripts/ui/feld_fenster.gd")
	var layer: CanvasLayer = dungeon._feld_fenster
	_check(fenster.ist_offen(layer) and dungeon._fenster_vor_der_welt(), "Q öffnet, die Welt hält an")
	if not fenster.ist_offen(layer):
		return
	_check(layer.get_meta(&"ziel") == party[1] and _fokus_kennung() == "trank:heiltrank",
		"Ziel ist der am schwersten Verletzte, Fokus auf dem Heiltrank (%s)" % _fokus_kennung())
	_check(_texte(layer).contains("Ziel: Mira") or _texte(layer).contains("Target: Mira"), "das Ziel steht da")
	_check(_im_bild(layer), "alles im Bild")

	var ort: Vector2 = dungeon.player_pos
	var druck := InputEventKey.new()
	druck.keycode = KEY_S
	druck.physical_keycode = KEY_S
	druck.pressed = true
	Input.parse_input_event(druck)
	await _bilder(6)
	var los := druck.duplicate() as InputEventKey
	los.pressed = false
	Input.parse_input_event(los)
	await _bilder(2)
	_check(dungeon.player_pos == ort, "WASD bewegt das Fenster, nicht den Helden")

	_knopf_mit(layer, &"feld_knopf", "trank:heiltrank").grab_focus()
	var hp: int = party[1].hp
	await _taste(KEY_E)
	await _bilder(2)
	_check(party[1].hp > hp and party[0].items.size() == 2 and fenster.ist_offen(layer),
		"E benutzt den Trank (von Aldric) auf Mira, das Fenster bleibt")
	_check(_fokus_kennung() != "" and party[0].gepackt.size() == 3,
		"Fokus bleibt im Fenster (%s), der gepackte Stand bleibt" % _fokus_kennung())

	# Zielwahl per Tastatur: W zur Heldenzeile, A/D wechselt, E wählt.
	for i in 8:
		if _fokus_kennung().begins_with("held:"):
			break
		await _taste(KEY_W)
	var zeile := _fokus_kennung()
	await _taste(KEY_A)
	if _fokus_kennung() == zeile:
		await _taste(KEY_D)
	var nachbar := _fokus_kennung()
	await _taste(KEY_E)
	await _bilder(2)
	_check(zeile.begins_with("held:") and nachbar.begins_with("held:") and nachbar != zeile
		and layer.get_meta(&"ziel") == party[int(nachbar.get_slice(":", 1))],
		"W/A/D/E wählen ein anderes Ziel (%s » %s)" % [zeile, nachbar])

	# Feldzauber auf den verletzten Aldric.
	_knopf_mit(layer, &"feld_knopf", "held:0").pressed.emit()
	await _bilder(2)
	var zauber := _knopf_mit(layer, &"feld_knopf", "zauber:2:0")
	_check(zauber != null and not zauber.disabled, "Feldzauber bedienbar")
	if zauber != null:
		zauber.grab_focus()
		var mp: int = party[2].mp
		await _taste(KEY_E)
		await _bilder(2)
		_check(party[0].hp == party[0].max_hp and party[2].mp < mp, "E wirkt den Zauber")
		zauber = _knopf_mit(layer, &"feld_knopf", "zauber:2:0")
		_check(zauber.disabled and zauber.text.contains(FeldZauber.ohne_wirkung("Aldric")),
			"volle HP: gesperrt mit Grund im Text")
		_check(_fokus_kennung().begins_with("held:") or _fokus_kennung() == "zu",
			"Fokus weicht auf einen Held oder „Schließen“ aus (%s)" % _fokus_kennung())

	await _taste(KEY_ESCAPE)
	await _bilder(2)
	_check(dungeon._feld_fenster == null and not dungeon.verlassen_offen(), "Esc schließt nur das Fenster")
	await _taste(KEY_Q)
	var offen: bool = fenster.ist_offen(dungeon._feld_fenster)
	await _taste(KEY_Q)
	_check(offen and dungeon._feld_fenster == null, "Q öffnet und schließt")

	# Fokus nach dem Benutzen: nie auf eine Aktion, die etwas verbraucht.
	for held in party:
		held.items.clear()
	party[2].items.assign([&"grosser_heiltrank"])
	party[1].items.assign([&"manatrank"])
	party[0].hp = party[0].max_hp / 2
	party[0].mp = 0
	await _taste(KEY_Q)
	await _bilder(3)
	layer = dungeon._feld_fenster
	_knopf_mit(layer, &"feld_knopf", "held:0").pressed.emit()
	await _bilder(3)
	_check(_fokus_kennung().begins_with("held:"),
		"Klick auf einen Helden: der Fokus bleibt in der Heldenzeile (%s)" % _fokus_kennung())
	_knopf_mit(layer, &"feld_knopf", "trank:grosser_heiltrank").grab_focus()
	await _taste(KEY_E)
	await _bilder(3)
	_check(party[0].hp == party[0].max_hp and _knopf_mit(layer, &"feld_knopf", "trank:manatrank") != null
			and not _knopf_mit(layer, &"feld_knopf", "trank:manatrank").disabled,
		"letzter Heiltrank benutzt, der Manatrank wäre noch benutzbar")
	_check(_fokus_kennung().begins_with("held:") or _fokus_kennung() == "zu",
		"danach liegt der Fokus nicht auf dem Manatrank (%s)" % _fokus_kennung())
	await _taste(KEY_E)
	await _bilder(2)
	_check(party[1].items == ([&"manatrank"] as Array[StringName]) and party[0].mp == 0,
		"ein weiterer E-Druck verbraucht nichts")
	await _taste(KEY_ESCAPE)

	# Voll bepackt, lange Namen, große Oberfläche.
	var alle := ConsumableLibrary.all_defs()
	var nr := 0
	for held in party:
		held.display_name = "Wolfgang-Maximilian %d" % nr
		held.items.clear()
		for i in Combatant.ITEM_PLAETZE:
			held.item_einstecken(alle[(nr * 4 + i) % alle.size()].id)
		held.skills.assign([heilung])
		held.add_status(Enums.Status.POISON_DOT, 3, 5)
		nr += 1
	root.content_scale_factor = 1.3
	await _bilder(2)
	await _taste(KEY_Q)
	await _bilder(5)
	_check(fenster.ist_offen(dungeon._feld_fenster) and _im_bild(dungeon._feld_fenster),
		"vier volle Inventare bei großer Oberfläche: alles im Bild")
	root.content_scale_factor = 1.0
	await _taste(KEY_ESCAPE)

	gs.coop_guest_run = true
	dungeon._feld_oeffnen()
	_check(dungeon._feld_fenster == null, "Co-op-Gast: das Fenster öffnet nicht")
	gs.coop_guest_run = false
	current_scene = null
	dungeon.queue_free()
	await _bilder(2)
	gs.clear_run()


## Rechteck in Bildkoordinaten (die Oberfläche eingerechnet), mit der Skalierung
## des Knotens selbst.
func _rect(c: Control) -> Rect2:
	return Rect2(c.global_position, c.size * c.scale)


## Große Oberfläche (1,3): Fund-Karte, Namensschild und Meldung im Dungeon
## überdecken weder die Party-Karten noch einander.
func _test_funde_gross() -> void:
	print("Funde bei großer Oberfläche (Dungeon):")
	root.content_scale_factor = 1.3
	var hud: Control = load("res://scripts/ui/dungeon_hud.gd").new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(hud)
	var party := TestContent.make_party()
	var werte := {"stufe": "Stufe 12", "ebene": "Ebene 1", "ziel": "Boss auf Ebene 3", "gegner": "Gegner 7",
		"gold": "Gold 12495"}
	for i in 4:
		hud.aktualisieren("Zerklüfteter Pfad der Qual", werte, party)
		await _bilder(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var fund := LootGenerator.roll_item_with_rarity(60, Enums.Rarity.LEGENDARY, rng)
	hud.meldung_zeigen("Legendäre Truhe: +12345 Gold!  %s!" % fund.get_display_name())
	hud.fund_karte_zeigen(fund, {"held": party[0], "teil": null})
	var schild_klasse = load("res://scripts/ui/beute_schild.gd")  # untypisiert: hängt an Autoloads
	var schild: Control = schild_klasse.zeigen(hud, "Beschlagene leichte Handschuhe der Feuerabwehr", Color.WHITE,
		func() -> Vector2: return Vector2(420, 140), 0, "Neu  ·  Besser für Aldric, Mira, Talin, Runa",
		hud.beute_ausweichen)
	await _hud_laufen(hud, werte, party, 1.3)
	var bild := root.get_visible_rect().grow(1.0)
	var karte := _rect(hud._fund_karte)
	var leiste := _rect(hud._party_leiste)
	var meldung := _rect(hud._meldung_tafel)
	var schild_rect := _rect(schild)
	_check(bild.encloses(karte) and karte.end.y <= leiste.position.y + 1.0,
		"die Fund-Karte endet über den Party-Karten (%s | %s)" % [karte, leiste])
	_check(not hud._fund_karte.visible == meldung.intersects(karte),
		"die Karte bleibt weg, solange die Meldung auf ihr läge (Meldung %s, Karte %s)" % [meldung, karte])
	_check(not schild_rect.intersects(meldung), "das Schild liegt nicht auf der Meldung (%s | %s)" % [schild_rect, meldung])
	var minimap := Rect2(root.get_visible_rect().size.x - 232.0, 12.0, 220.0, 220.0)
	_check(not schild_rect.intersects(minimap), "das Schild liegt nicht auf der Minimap (%s)" % schild_rect)
	hud.meldung_zeigen("")
	await _hud_laufen(hud, werte, party, 1.3)  # die Karte erscheint, das Schild rückt weich zur Seite
	schild_rect = _rect(schild)
	_check(hud._fund_karte.visible and not schild_rect.intersects(_rect(hud._fund_karte)),
		"nach der Meldung steht die Karte da, das Schild weicht ihr aus (%s | %s)" % [schild_rect, _rect(hud._fund_karte)])
	hud.queue_free()
	root.content_scale_factor = 1.0
	await _bilder(2)


## Das HUD läuft wie in der Dungeon-Szene: jedes Bild aktualisieren, `sekunden` lang.
func _hud_laufen(hud: Control, werte: Dictionary, party: Array, sekunden: float) -> void:
	var ende := Time.get_ticks_msec() + int(sekunden * 1000.0)
	while Time.get_ticks_msec() < ende:
		hud.aktualisieren("Zerklüfteter Pfad der Qual", werte, party)
		await process_frame
