extends SceneTree
## Headless-Selbsttest für Einstellungen (Lautstärke/Fenster/Hotkeys) und
## Feld-Aktionen (Tränke + Heilzauber außerhalb des Kampfs):
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/settings_selftest.gd

## Eigener Testpfad — nie die settings.json des Spielers.
const TEST_SETTINGS_PATH := "user://selftest_settings.json"

var failures := 0
## Zählt Laufzeitfehler vom ersten bis zum letzten Test: Sie brechen nur die laufende
## Testfunktion ab, ohne ihn bliebe der Test danach trotzdem grün.
var _waechter: FehlerWaechter


func _init() -> void:
	_waechter = FehlerWaechter.anmelden()
	_test_settings_roundtrip()
	_test_neue_einstellungen()
	_test_keybinds()
	_test_belegung_und_sprache()
	_test_falsch_geformte_datei()
	_test_field_healing_rules()


## Der Stick-Test braucht die Autoloads (StatAllocator) und laufende Bilder —
## beides gibt es erst nach _init.
func _initialize() -> void:
	await process_frame
	await _test_stick_wiederholt_nicht()
	await _test_optionen_zeiger_merken()
	failures += _waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Einstellungs-/Feld-Tests bestanden")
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


func _make_settings() -> Node:
	return load("res://autoload/settings.gd").new()


func _test_settings_roundtrip() -> void:
	print("Einstellungen (Serialisierungs-Rundweg, ohne Datei-I/O):")
	var settings: Node = _make_settings()
	for action in settings.ACTIONS:
		settings.keybinds[action] = settings.ACTIONS[action]["key"]
	settings.master_volume = 0.35
	settings.window_mode = 2  # exklusives Vollbild
	settings.resolution = Vector2i(1920, 1080)
	settings.keybinds[&"interact"] = KEY_F
	settings.save_slot = 4
	settings.ui_groesse = 1.15
	settings.helligkeit = 2
	settings.fensterbewegung = false
	settings.beute_filter = BeuteFilter.normalisieren({"an": true, "seltenheit": [0, 1],
		"arten": ["schwert", "ring"], "stufe": 5, "werte": ["luck"], "besonderes": false})

	var restored: Node = _make_settings()
	for action in restored.ACTIONS:
		restored.keybinds[action] = restored.ACTIONS[action]["key"]
	restored.apply_dict(settings.to_dict())
	_check(is_equal_approx(restored.master_volume, 0.35), "Lautstärke übersteht den Rundweg")
	_check(int(restored.window_mode) == 2, "Fenstermodus übersteht den Rundweg")
	_check(restored.resolution == Vector2i(1920, 1080), "Auflösung übersteht den Rundweg")
	_check(restored.keybinds[&"interact"] == KEY_F, "umbelegter Hotkey übersteht den Rundweg")
	_check(restored.keybinds[&"move_up"] == KEY_W, "unveränderte Hotkeys behalten den Standard")
	_check(restored.save_slot == 4, "aktiver Spielstand-Slot übersteht den Rundweg")
	_check(restored.ui_groesse == 1.15, "Größe der Oberfläche übersteht den Rundweg")
	_check(not restored.fensterbewegung, "Fensterbewegung (aus) übersteht den Rundweg")
	_check(restored.beute_filter == settings.beute_filter and bool(restored.beute_filter["an"])
		and restored.beute_filter["seltenheit"] == [0, 1], "Beute-Filter übersteht den Rundweg")
	for kaputt: Variant in [[], "nein", null, 7]:
		restored.apply_dict({"beute_filter": kaputt})
		_check(restored.beute_filter == BeuteFilter.standard(), "Beute-Filter %s » Standard (aus, nichts angehakt)" % str(kaputt))
	restored.apply_dict(settings.to_dict())
	for kaputt: Variant in [[], "nein", null]:
		restored.apply_dict({"fensterbewegung": kaputt})
		_check(restored.fensterbewegung, "Fensterbewegung %s » an" % str(kaputt))
	restored.apply_dict(settings.to_dict())
	_check(restored.helligkeit == 2 and is_equal_approx(restored.helligkeit_faktor(), restored.HELLIGKEITEN[2]),
		"Helligkeit übersteht den Rundweg")
	for kaputt: Variant in [7, -1, "hell", null]:
		restored.apply_dict({"helligkeit": kaputt})
		_check(restored.helligkeit == 1 and is_equal_approx(restored.helligkeit_faktor(), 1.0),
			"Helligkeit %s » Normal" % str(kaputt))
	restored.apply_dict(settings.to_dict())
	# Unbekannte Werte aus der Datei fallen auf 100 % zurück.
	for kaputt: Variant in [2.5, 0.0, "gross", null]:
		restored.apply_dict({"ui_groesse": kaputt})
		_check(restored.ui_groesse == 1.0, "Größe %s » 100 %%" % str(kaputt))
	# Anwenden vergrößert die 2D-Ansicht (und zurück).
	var vorher := root.content_scale_factor
	restored.ui_groesse = 1.3
	restored.apply_groesse(root)
	_check(is_equal_approx(root.content_scale_factor, 1.3), "Größe wirkt auf die Ansicht")
	root.content_scale_factor = vorher
	settings.free()
	restored.free()


## Physische Tasten einer Aktion (Gamepad-Ereignisse zählen nicht mit).
func _tasten(action: StringName) -> Array[int]:
	var tasten: Array[int] = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			tasten.append(int((ev as InputEventKey).physical_keycode))
	return tasten


## Anzahl der Gamepad-Ereignisse einer Aktion (Steuerkreuz, Stick).
func _pad_ereignisse(action: StringName) -> int:
	var anzahl := 0
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			anzahl += 1
	return anzahl


func _test_keybinds() -> void:
	print("Hotkeys » InputMap:")
	# Belegung ab Werk, unabhängig von früheren apply_keybinds-Läufen.
	InputMap.load_from_project_settings()
	var pad_ab_werk := _pad_ereignisse(&"ui_up")
	_check(pad_ab_werk >= 1, "ab Werk: ui_up hat Steuerkreuz/Stick (%d Ereignisse)" % pad_ab_werk)
	var settings: Node = _make_settings()
	for action in settings.ACTIONS:
		settings.keybinds[action] = settings.ACTIONS[action]["key"]
	settings.apply_keybinds()
	_check(InputMap.has_action(&"move_up") and InputMap.has_action(&"interact")
		and InputMap.has_action(&"open_inventory"),
		"alle Aktionen sind in der InputMap registriert")
	settings.keybinds[&"open_inventory"] = KEY_TAB
	settings.apply_keybinds()
	var events := InputMap.action_get_events(&"open_inventory")
	_check(events.size() == 1 and (events[0] as InputEventKey).physical_keycode == KEY_TAB,
		"Umbelegen ersetzt das Tasten-Event (I » Tab)")
	_check(settings.key_name(&"open_inventory") == OS.get_keycode_string(KEY_TAB),
		"key_name zeigt die neue Taste")
	# Bewegungs-Tasten spiegeln sich in die UI-Navigation (Menüs mit WASD).
	var ui_tasten := _tasten(&"ui_up")
	_check(ui_tasten.size() == 2 and ui_tasten.has(KEY_UP), "ui_up hat Pfeiltaste UND Bewegungs-Taste")
	_check(ui_tasten.has(int(settings.keybinds[&"move_up"])),
		"die konfigurierte Nach-oben-Taste navigiert auch Menüs")
	# Steuerkreuz und Stick der ui_*-Aktionen bleiben: apply_keybinds ersetzt
	# nur die Tasten, sonst kann ein Gamepad Menüs nicht mehr navigieren.
	_check(_pad_ereignisse(&"ui_up") == pad_ab_werk,
		"ui_up behält die Gamepad-Belegung (%d von %d)" % [_pad_ereignisse(&"ui_up"), pad_ab_werk])
	settings.keybinds[&"move_up"] = KEY_T
	settings.apply_keybinds()
	ui_tasten = _tasten(&"ui_up")
	_check(ui_tasten.size() == 2 and ui_tasten.has(KEY_UP) and ui_tasten.has(KEY_T),
		"Neubelegung ersetzt nur die eigenen Tasten (Pfeil + T, kein W mehr)")
	var richtungen_ok := true
	for ui_action in [&"ui_up", &"ui_down", &"ui_left", &"ui_right"]:
		richtungen_ok = richtungen_ok and _tasten(ui_action).size() == 2 and _pad_ereignisse(ui_action) >= 1
	_check(richtungen_ok, "alle vier Richtungen: zwei Tasten und weiterhin Gamepad")
	settings.free()


## Prüfung 2026-11-09: Doppelbelegung wird getauscht; die Sprache gehört zu
## den Optionen (settings.json), nicht zum Spielstand.
func _test_belegung_und_sprache() -> void:
	print("Tastenbelegung tauschen, Sprache in den Optionen:")
	var skript: GDScript = load("res://autoload/settings.gd")
	var binds := {&"inventar": KEY_I, &"werkstatt": KEY_K}
	skript.belegung_tauschen(binds, &"inventar", KEY_K)
	_check(int(binds[&"inventar"]) == KEY_K and int(binds[&"werkstatt"]) == KEY_I,
		"belegte Taste: die andere Aktion bekommt die alte Taste (Tausch)")
	skript.belegung_tauschen(binds, &"inventar", KEY_J)
	_check(int(binds[&"inventar"]) == KEY_J and int(binds[&"werkstatt"]) == KEY_I, "freie Taste: nur die eine Aktion ändert sich")
	var s: Node = _make_settings()
	s.language = "en"
	var daten: Dictionary = s.to_dict()
	var t: Node = _make_settings()
	t.apply_dict(daten)
	_check(t.language == "en", "Sprache übersteht den settings.json-Rundweg")
	t.apply_dict({"language": "xx"})
	_check(t.language == "", "unbekannte Sprache wird verworfen")
	s.free()
	t.free()


func _schreibe(pfad: String, text: String) -> void:
	var file := FileAccess.open(pfad, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## Eine von Hand bearbeitete oder versionsfremde settings.json bricht das
## Laden nicht ab. Vorher gingen alle Werte nach der kaputten Stelle verloren,
## u. a. der aktive Spielstand-Slot.
func _test_falsch_geformte_datei() -> void:
	print("Falsch geformte settings.json:")
	var waechter := FehlerWaechter.anmelden()
	var rest := {"master_volume": 0.3, "sfx_volume": 0.25, "language": "en", "save_slot": 4,
		"keybinds": {"interact": KEY_F}}
	for kaputt in [1920.0, "1920x1080", [], [1920], [1920, "hoch"], null, {"x": 1920}, [0, 0], [-1280, 720]]:
		var s: Node = _make_settings()
		for action in s.ACTIONS:
			s.keybinds[action] = s.ACTIONS[action]["key"]
		s.resolution = Vector2i(1920, 1080)
		var daten := rest.duplicate(true)
		daten["resolution"] = kaputt
		s.apply_dict(daten)
		_check(s.resolution == Vector2i(1280, 720) and is_equal_approx(s.master_volume, 0.3)
			and is_equal_approx(s.sfx_volume, 0.25) and s.language == "en" and s.save_slot == 4
			and s.keybinds[&"interact"] == KEY_F,
			"resolution = %s » Standard-Auflösung, der Rest der Datei kommt an" % str(kaputt))
		s.free()

	# Falscher Typ in jedem Feld: je Feld der Standard, kein Abbruch.
	var f: Node = _make_settings()
	for action in f.ACTIONS:
		f.keybinds[action] = f.ACTIONS[action]["key"]
	f.apply_dict({"master_volume": "laut", "music_volume": [0.5], "sfx_volume": null,
		"window_mode": "vollbild", "vsync": "ja", "fps_limit": [60], "kampf_tempo": {},
		"bildschirm_wackeln": [], "hintergrund_stumm": null, "zeiger_merken": "nein", "save_slot": "drei",
		"language": 5.0, "keybinds": [KEY_F]})
	_check(is_equal_approx(f.master_volume, 0.8) and is_equal_approx(f.music_volume, 0.7)
		and is_equal_approx(f.sfx_volume, 0.8), "Lautstärken mit falschem Typ » Standard")
	_check(int(f.window_mode) == 0 and f.vsync and f.fps_limit == 0 and is_equal_approx(f.kampf_tempo, 1.0)
		and f.bildschirm_wackeln and not f.hintergrund_stumm and f.zeiger_merken,
		"Anzeige und Spiel mit falschem Typ » Standard")
	_check(f.save_slot == 1 and f.language == "", "Slot und Sprache mit falschem Typ » Standard")
	_check(f.keybinds[&"interact"] == KEY_E and f.keybinds.size() == f.ACTIONS.size(),
		"Tastenbelegung als Liste » die Standard-Tasten bleiben")
	f.apply_dict({"keybinds": {"interact": "F", "move_up": null, "open_inventory": [KEY_TAB],
		"unbekannt": KEY_X, "open_workshop": KEY_J}})
	_check(f.keybinds[&"interact"] == KEY_E and f.keybinds[&"move_up"] == KEY_W
		and f.keybinds[&"open_inventory"] == KEY_I and f.keybinds[&"open_workshop"] == KEY_J
		and not f.keybinds.has(&"unbekannt"), "einzelne kaputte Tasten » Standard, gültige kommen an")
	f.free()
	# Bruchteil zwischen 0 und 1: als Zahl größer 0, als Tastencode aber 0
	# (keine Taste) — die Aktion wäre nicht mehr auslösbar.
	var b: Node = _make_settings()
	for action in b.ACTIONS:
		b.keybinds[action] = b.ACTIONS[action]["key"]
	b.apply_dict({"keybinds": {"interact": 0.5, "move_up": 0.99, "open_inventory": -3,
		"open_workshop": float(KEY_J)}})
	_check(b.keybinds[&"interact"] == KEY_E and b.keybinds[&"move_up"] == KEY_W
		and b.keybinds[&"open_inventory"] == KEY_I,
		"Tastenwert unter 1 (0.5, 0.99, −3) » die Standard-Taste bleibt (%s, %s)"
		% [b.keybinds[&"interact"], b.keybinds[&"move_up"]])
	_check(b.keybinds[&"open_workshop"] is int and b.keybinds[&"open_workshop"] == KEY_J,
		"ganze Zahl als Kommazahl (JSON) kommt als Taste an")
	b.free()

	# Über die echte Datei: Werte nach der kaputten Stelle kommen an.
	var pfad := TEST_SETTINGS_PATH
	_schreibe(pfad, JSON.stringify({"resolution": 1920, "music_volume": 0.4, "save_slot": 3, "language": "en"}))
	var t: Node = _make_settings()
	t.load_settings(pfad)
	_check(t.resolution == Vector2i(1280, 720) and is_equal_approx(t.music_volume, 0.4) and t.save_slot == 3
		and t.language == "en", "Datei mit resolution als Zahl: Slot, Sprache und Lautstärke kommen an")
	t.free()
	# Kein JSON-Objekt: die Sicherung gilt, ohne Fehlermeldung der Engine.
	_schreibe(pfad + ".bak", JSON.stringify({"save_slot": 5, "language": "de"}))
	for inhalt in ["{\"save_slot\": 2, \"lang", "[1, 2, 3]", ""]:
		_schreibe(pfad, inhalt)
		var u: Node = _make_settings()
		u.load_settings(pfad)
		_check(u.save_slot == 5 and u.language == "de", "Dateiinhalt „%s“ » die Sicherung (.bak) gilt" % inhalt)
		u.free()
	DirAccess.remove_absolute(pfad)
	DirAccess.remove_absolute(pfad + ".bak")
	_check(waechter.fehler_melden() == 0, "kein Skript-/Engine-Fehler bei falsch geformten Dateien")


func _stick(wert: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_LEFT_X
	ev.axis_value = wert
	return ev


## Ein Achsen-Ereignis, wie es vom Gamepad kommt: erst die Engine (Zustand
## der Aktionen), dann der Handler der Attribut-Zeile.
func _stick_auf_zeile(alloc: Variant, wert: float) -> void:
	var ev := _stick(wert)
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	alloc._zeilen_taste(ev, &"strength")


## Der Stick steht an ui_left/ui_right (apply_keybinds lässt ihn dort). Ein
## gehaltener Stick schickt bei jeder kleinen Bewegung ein Achsen-Ereignis,
## und jedes gilt als „gedrückt“: Ohne Bremse verteilte ein Ausschlag gleich
## mehrere Punkte. Tasten wiederholen weiter über ihr Echo.
func _test_stick_wiederholt_nicht() -> void:
	print("Stick auf einer Attribut-Zeile:")
	InputMap.load_from_project_settings()
	var settings: Node = _make_settings()
	for action in settings.ACTIONS:
		settings.keybinds[action] = settings.ACTIONS[action]["key"]
	settings.apply_keybinds()
	settings.free()
	_check(_stick(1.0).is_action_pressed(&"ui_right", true) and _stick(-1.0).is_action_pressed(&"ui_left", true),
		"Stick links/rechts gilt als ui_left/ui_right")
	var held := Combatant.create("Held", StatBlock.new(), true)
	held.stat_points = 9
	var skript: GDScript = load("res://scripts/ui/stat_allocator.gd")
	var alloc = skript.create(held)  # untypisiert: StatAllocator braucht Autoloads
	alloc.speichern = false
	var geplant := func() -> int: return int(alloc._pending.get(&"strength", 0))
	_stick_auf_zeile(alloc, 1.0)
	_check(geplant.call() == 1, "Ausschlag nach rechts: ein Punkt (%d)" % geplant.call())
	for wert in [0.95, 0.9, 1.0]:
		await process_frame
		_stick_auf_zeile(alloc, wert)
	_check(geplant.call() == 1,
		"gehaltener Stick, drei weitere Achsen-Ereignisse: weiter ein Punkt (%d)" % geplant.call())
	await process_frame
	_stick_auf_zeile(alloc, 0.0)
	await process_frame
	_stick_auf_zeile(alloc, 1.0)
	_check(geplant.call() == 2, "losgelassen und neu ausgelenkt: zweiter Punkt (%d)" % geplant.call())
	await process_frame
	_stick_auf_zeile(alloc, 0.0)
	await process_frame
	_stick_auf_zeile(alloc, -1.0)
	_check(geplant.call() == 1, "Ausschlag nach links nimmt einen Punkt weg (%d)" % geplant.call())
	await process_frame
	_stick_auf_zeile(alloc, 0.0)
	# Ein Gamepad meldet öfter, als das Spiel Bilder zeigt: ein schneller
	# Ausschlag kommt als mehrere Achsenwerte im selben Bild an. Nur der
	# erste davon zählt.
	await process_frame
	_stick_auf_zeile(alloc, 0.6)
	_stick_auf_zeile(alloc, 1.0)
	_check(geplant.call() == 2, "zwei Achsen-Ereignisse im selben Bild: ein Punkt (%d)" % geplant.call())
	await process_frame
	_stick_auf_zeile(alloc, 0.0)
	await process_frame
	_stick_auf_zeile(alloc, -0.6)
	_stick_auf_zeile(alloc, -1.0)
	_check(geplant.call() == 1, "ebenso nach links: ein Punkt weg (%d)" % geplant.call())
	await process_frame
	_stick_auf_zeile(alloc, 0.0)
	# Tastatur unverändert: die gehaltene Taste wiederholt über ihr Echo.
	for echo in [false, true, true]:
		var taste := InputEventKey.new()
		taste.physical_keycode = KEY_RIGHT
		taste.pressed = true
		taste.echo = echo
		alloc._zeilen_taste(taste, &"strength")
	_check(geplant.call() == 4, "gehaltene Taste: Druck und zwei Wiederholungen zählen (%d)" % geplant.call())
	# Der echte Weg des Ereignisses: Engine » Fenster » gui_input der
	# fokussierten Zeile (ohne den Handler selbst zu rufen).
	root.add_child(alloc)
	(alloc._rows[&"strength"]["label"] as Button).grab_focus()
	await process_frame
	for wert in [0.6, 1.0]:
		Input.parse_input_event(_stick(wert))
	Input.flush_buffered_events()
	_check(geplant.call() == 5,
		"über das Fenster zugestellt, zwei Ereignisse im selben Bild: ein Punkt (%d)" % geplant.call())
	await process_frame
	Input.parse_input_event(_stick(0.0))
	Input.flush_buffered_events()
	alloc.free()


func _test_field_healing_rules() -> void:
	print("Feldzauber-Regeln (nur Heilung/Kuren draußen — keine Buffs):")
	# Heilig + Verbündeter = feld-tauglich; reiner Buff (Regen-Aura) nicht.
	var heal := Skill.new()
	heal.blocks.append(BlockLibrary.get_block(&"src_spell"))
	heal.blocks.append(BlockLibrary.get_block(&"elem_holy"))
	heal.blocks.append(BlockLibrary.get_block(&"form_ally"))
	var buff := Skill.new()
	buff.blocks.append(BlockLibrary.get_block(&"src_spell"))
	buff.blocks.append(BlockLibrary.get_block(&"form_aura"))
	buff.blocks.append(BlockLibrary.get_block(&"eff_regen"))
	var attack := Skill.new()
	attack.blocks.append(BlockLibrary.get_block(&"src_spell"))
	attack.blocks.append(BlockLibrary.get_block(&"elem_fire"))

	# Die echte Regel (FeldZauber, auch vom Inventar benutzt).
	var heiler := Combatant.create("Feldheiler", StatBlock.new(), true)
	heiler.level = 20
	heiler.peak_level = 20
	_check(FeldZauber.ist_feldzauber(heal, heiler), "Heilig-Heilzauber ist draußen wirkbar")
	_check(not FeldZauber.ist_feldzauber(buff, heiler), "reine Buff-Aura ist draußen NICHT wirkbar")
	_check(not FeldZauber.ist_feldzauber(attack, heiler), "Angriffszauber ist draußen NICHT wirkbar")

	var revive := Skill.new()
	revive.blocks.append(BlockLibrary.get_block(&"src_spell"))
	revive.blocks.append(BlockLibrary.get_block(&"form_ally"))
	revive.blocks.append(BlockLibrary.get_block(&"eff_revive"))
	_check(FeldZauber.ist_feldzauber(revive, heiler), "Wiederbelebung ist draußen wirkbar")


## Optionen » Spiel: Der Schalter „Zeiger merken“ steht da und zeigt den Wert
## der Einstellungen. Umgeschaltet wird hier nicht: Das schriebe die
## settings.json.
func _test_optionen_zeiger_merken() -> void:
	print("Optionen » Spiel: Schalter „Zeiger merken“:")
	var einstellungen: Node = root.get_node(^"Settings")
	var vorher: bool = einstellungen.zeiger_merken
	for wert in [true, false]:
		einstellungen.zeiger_merken = wert
		var szene = load("res://scenes/hub/options.tscn").instantiate()
		root.add_child(szene)
		szene._tab = &"spiel"
		szene._refresh()
		await process_frame
		var schalter: CheckButton = null
		for zeile in szene._inhalt.get_children():
			if zeile is HBoxContainer and zeile.get_child_count() >= 2 and zeile.get_child(0) is Label \
					and (zeile.get_child(0) as Label).text == Loc.pick("Zeiger merken", "Remember cursor"):
				schalter = zeile.get_child(1) as CheckButton
		_check(schalter != null and schalter.button_pressed == wert,
			"Zeile vorhanden, Schalter zeigt „%s“" % ("an" if wert else "aus"))
		szene._tab = &"audio"
		szene.queue_free()
		await process_frame
	einstellungen.zeiger_merken = vorher


func _test_neue_einstellungen() -> void:
	print("Audio/Anzeige/Spiel-Einstellungen:")
	var settings: Node = _make_settings()
	for action in settings.ACTIONS:
		settings.keybinds[action] = settings.ACTIONS[action]["key"]
	settings.sfx_volume = 0.25
	settings.vsync = false
	settings.fps_limit = 144
	settings.kampf_tempo = 2.0
	settings.bildschirm_wackeln = false
	settings.hintergrund_stumm = true
	settings.zeiger_merken = false
	var restored: Node = _make_settings()
	restored.apply_dict(settings.to_dict())
	_check(is_equal_approx(restored.sfx_volume, 0.25), "Effekte-Lautstärke übersteht den Rundweg")
	_check(not restored.vsync and restored.fps_limit == 144, "VSync und FPS-Grenze überstehen den Rundweg")
	_check(is_equal_approx(restored.kampf_tempo, 2.0), "Kampftempo übersteht den Rundweg")
	_check(not restored.bildschirm_wackeln and restored.hintergrund_stumm,
		"Bildschirmwackeln und Hintergrund-Stumm überstehen den Rundweg")
	_check(not restored.zeiger_merken, "„Zeiger merken“ (aus) übersteht den Rundweg")
	# Kaputte Werte aus einer alten/manipulierten Datei fallen auf Standard zurück.
	restored.apply_dict({"kampf_tempo": 7.5, "fps_limit": 999, "sfx_volume": 4.0})
	_check(is_equal_approx(restored.kampf_tempo, 1.0) and restored.fps_limit == 0
		and is_equal_approx(restored.sfx_volume, 1.0), "ungültige Werte werden abgefangen")
	# Alte Einstellungsdatei ohne die neuen Felder: Standardwerte.
	var alt: Node = _make_settings()
	alt.apply_dict({"master_volume": 0.5})
	_check(is_equal_approx(alt.sfx_volume, 0.8) and alt.vsync and alt.bildschirm_wackeln
		and is_equal_approx(alt.kampf_tempo, 1.0), "alte Datei ohne neue Felder » Standardwerte")
	_check(alt.zeiger_merken, "alte Datei ohne „Zeiger merken“ » an")
	# Standard wiederherstellen: Hotkeys und Slot bleiben.
	settings.keybinds[&"interact"] = KEY_F
	settings.save_slot = 3
	settings.beute_filter = BeuteFilter.normalisieren({"an": true, "seltenheit": [0], "arten": ["schwert", "ring"]})
	settings.standard_wiederherstellen(false)
	_check(is_equal_approx(settings.kampf_tempo, 1.0) and settings.bildschirm_wackeln
		and is_equal_approx(settings.sfx_volume, 0.8), "Standard wiederherstellen setzt die Werte zurück")
	_check(settings.zeiger_merken, "Standard wiederherstellen schaltet „Zeiger merken“ wieder an")
	_check(bool(settings.beute_filter["an"]) and settings.beute_filter["arten"] == ["schwert", "ring"],
		"Standard wiederherstellen lässt den Beute-Filter in Ruhe")
	_check(settings.keybinds[&"interact"] == KEY_F and settings.save_slot == 3,
		"Standard wiederherstellen lässt Hotkeys und Spielstand-Slot in Ruhe")
	# Kampftempo wirkt nur im Kampf.
	settings.kampf_tempo = 3.0
	settings.kampf_tempo_anwenden(true)
	_check(is_equal_approx(Engine.time_scale, 3.0), "im Kampf: Engine läuft im Kampftempo")
	settings.kampf_tempo_anwenden(false)
	_check(is_equal_approx(Engine.time_scale, 1.0), "nach dem Kampf: wieder normales Tempo")
	settings.free()
	restored.free()
	alt.free()
