extends SceneTree
## Headless-Selbsttest für das Autoload „Blende“ (weiche Szenenübergänge):
##  • Jeder Szenenwechsel des Spiels läuft über Blende.zu / Blende.neu_laden.
##  • Im Testmodus (headless, Hauptschleife mit Skript) wechselt die Szene
##    sofort: keine Blende, keine Eingabesperre, keine Wartezeit.
##  • Derselbe Wunsch zweimal im selben Bild baut die Szene nur einmal.
##  • Mit Blende: Der Wechsel bleibt sofort; solange die Blende deckt, kommen
##    Tasten nicht in der Szene an, der Startfokus sitzt trotzdem. Ein zweiter
##    Wunsch während der Blende lässt nichts hängen. Die Dauer ist Echtzeit,
##    auch bei Engine.time_scale 3 (Kampftempo), und ein Laderuckler
##    überspringt die Blende nicht.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/blende_selftest.gd
##
## Zwei kleine Testszenen entstehen in user:// (der Testlauf leitet den
## Benutzerordner um) und werden am Ende gelöscht.

const SZENE_A := "user://blende_selftest_a.tscn"
const SZENE_B := "user://blende_selftest_b.tscn"
const OPTIONEN := "res://scenes/hub/options.tscn"
const TITEL := "res://scenes/title.tscn"
const ZAEHLER := &"blende_selftest_gebaut"
## Ordner mit Spielskripten (Dev-Werkzeuge und Tests wechseln Szenen selbst).
const SPIEL_ORDNER := ["res://autoload", "res://scripts"]
const AUSGENOMMEN := ["res://scripts/dev", "res://autoload/blende.gd"]

var failures := 0
var _blende: Node
var _horcher: Node
var _waechter: FehlerWaechter


func _initialize() -> void:
	await process_frame
	var gs: Node = root.get_node_or_null(^"GameState")
	_blende = root.get_node_or_null(^"Blende")
	_check(gs != null, "GameState-Autoload vorhanden")
	_check(_blende != null, "Blende-Autoload vorhanden")
	if gs == null or _blende == null:
		_ende()
		return
	# Nie den echten Spielstand schreiben: Speichern sperren, Wegwerf-Slot.
	gs.slot_gesperrt = true
	SaveManager.active_slot = 97
	for hinweis in ["menu"]:
		gs.first_time(hinweis)
	_waechter = FehlerWaechter.anmelden()
	_szene_schreiben(SZENE_A, "TestA")
	_szene_schreiben(SZENE_B, "TestB")
	_horcher = _horcher_bauen()
	_test_projekt()
	_test_aufrufstellen()
	_test_kurve()
	await _test_sofort()
	await _test_doppelt_im_bild()
	await _test_wechsel_bleibt_sofort()
	await _test_eingabesperre()
	await _test_zweiter_wunsch()
	await _test_echtzeit()
	await _test_ruckler()
	await _test_neu_laden()
	await _test_fokus()
	await _test_spielstart()
	await _test_anhalten()
	# Aufräumen: Zustand wie im Testmodus, Testszenen weg.
	_blende.sofort = true
	_blende.halt_bei = -1.0
	Engine.time_scale = 1.0
	if current_scene != null:
		unload_current_scene()
	_horcher.queue_free()
	await _bilder(2)
	for pfad in [SZENE_A, SZENE_B]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(pfad))
	_check(not root.gui_disable_input, "am Ende: Eingaben des Fensters frei")
	failures += _waechter.fehler_melden()
	_ende()


func _ende() -> void:
	if failures == 0:
		print("SELFTEST OK — alle Blende-Tests bestanden")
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


## Testszene: ein Knoten, dessen Skript jeden Bau zählt (auch einen, der nie
## in den Baum kommt — so fällt eine doppelt gebaute Szene auf).
func _szene_schreiben(pfad: String, knoten_name: String) -> void:
	var skript := GDScript.new()
	skript.source_code = "extends Control\n\nfunc _init() -> void:\n\tEngine.set_meta(&\"%s\", int(Engine.get_meta(&\"%s\", 0)) + 1)\n" % [ZAEHLER, ZAEHLER]
	skript.reload()
	var knoten := Control.new()
	knoten.name = knoten_name
	knoten.set_script(skript)
	var szene := PackedScene.new()
	szene.pack(knoten)
	_check(ResourceSaver.save(szene, pfad) == OK, "Testszene %s geschrieben" % pfad.get_file())
	knoten.free()


## Zählt Tastendrücke, die im Baum ankommen (_input wie jede Szene).
func _horcher_bauen() -> Node:
	var skript := GDScript.new()
	skript.source_code = "extends Node\n\nvar gezaehlt := 0\n\nfunc _input(event: InputEvent) -> void:\n\tif event is InputEventKey and event.pressed:\n\t\tgezaehlt += 1\n"
	skript.reload()
	var knoten: Node = skript.new()
	knoten.name = "BlendeHorcher"
	root.add_child(knoten)
	return knoten


func _taste_druecken() -> void:
	for gedrueckt in [true, false]:
		var ereignis := InputEventKey.new()
		ereignis.keycode = KEY_E
		ereignis.physical_keycode = KEY_E
		ereignis.pressed = gedrueckt
		root.push_input(ereignis)


func _gebaut() -> int:
	return int(Engine.get_meta(ZAEHLER, 0))


## Wartet in Echtzeit, bis `bedingung` gilt (höchstens `grenze_s`). Gibt die
## gewartete Zeit in Sekunden zurück.
func _warten_bis(bedingung: Callable, grenze_s := 3.0) -> float:
	var start := Time.get_ticks_usec()
	while not bedingung.call() and (Time.get_ticks_usec() - start) < int(grenze_s * 1000000.0):
		await process_frame
	return (Time.get_ticks_usec() - start) / 1000000.0


func _blende_abwarten() -> void:
	await _warten_bis(func() -> bool: return not _blende.laeuft())


func _test_projekt() -> void:
	print("Projekt:")
	_check(String(ProjectSettings.get_setting("autoload/Blende", "")) == "*res://autoload/blende.gd",
		"Blende ist als Autoload eingetragen")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check(not presets.contains("autoload/blende.gd"), "der Export schließt die Blende nicht aus")
	_check(_blende.sofort, "Testmodus (headless, Hauptschleife mit Skript): sofort ist an")
	_check(not _blende.laeuft() and not _blende.sperrt(), "nach dem Start läuft keine Blende")


## Kein Spielskript wechselt die Szene am Helfer vorbei.
func _test_aufrufstellen() -> void:
	print("Aufrufstellen:")
	var vorbei: Array[String] = []
	var ueber_helfer := 0
	for ordner: String in SPIEL_ORDNER:
		for pfad in _skripte(ordner):
			var text := FileAccess.get_file_as_string(pfad)
			if text.contains("Blende.zu(") or text.contains("Blende.neu_laden(") or text.contains("Blende.zu.call_deferred(") \
					or text.contains("blende.zu("):
				ueber_helfer += 1
			for zeile in text.split("\n"):
				var code := zeile.get_slice("#", 0)
				if code.contains("change_scene_to_file") or code.contains("change_scene_to_packed") \
						or code.contains("reload_current_scene") or code.contains("change_scene_to_node"):
					vorbei.append(pfad.get_file())
					break
	_check(vorbei.is_empty(), "kein Szenenwechsel am Helfer vorbei %s" % [vorbei])
	_check(ueber_helfer >= 15, "die Szenen wechseln über die Blende (%d Skripte)" % ueber_helfer)


func _skripte(ordner: String) -> Array[String]:
	var out: Array[String] = []
	if ordner in AUSGENOMMEN:
		return out
	for datei in DirAccess.get_files_at(ordner):
		var pfad := ordner.path_join(datei)
		if datei.ends_with(".gd") and not pfad in AUSGENOMMEN:
			out.append(pfad)
	for unter in DirAccess.get_directories_at(ordner):
		out.append_array(_skripte(ordner.path_join(unter)))
	return out


func _test_kurve() -> void:
	print("Schleier:")
	var skript: GDScript = _blende.get_script()
	var aus: int = _blende.Phase.AUS
	var ein: int = _blende.Phase.EIN
	_check(is_zero_approx(skript.deckung(aus, 0.0)) and is_equal_approx(skript.deckung(aus, 1.0), 1.0),
		"AUS: von frei bis ganz gedeckt")
	_check(is_equal_approx(skript.deckung(ein, 0.0), 1.0) and is_zero_approx(skript.deckung(ein, 1.0)),
		"EIN: von ganz gedeckt bis frei")
	var steigt := true
	for i in 20:
		steigt = steigt and skript.deckung(aus, (i + 1) / 20.0) >= skript.deckung(aus, i / 20.0) \
			and skript.deckung(ein, (i + 1) / 20.0) <= skript.deckung(ein, i / 20.0)
	_check(steigt, "ohne Sprung zurück (monoton)")
	for art: int in [_blende.Art.MENUE, _blende.Art.ORT, _blende.Art.KAMPF]:
		var dauer: Array = _blende.DAUER[art]
		_check(float(dauer[0]) > 0.0 and float(dauer[0]) + float(dauer[1]) <= 0.5,
			"Art %d: zusammen höchstens eine halbe Sekunde (%.2f s)" % [art, float(dauer[0]) + float(dauer[1])])
	var menue: Array = _blende.DAUER[_blende.Art.MENUE]
	_check(float(menue[0]) + float(menue[1]) <= 0.3, "Menü-Bildschirme: unter 0,3 s")


func _test_sofort() -> void:
	print("Testmodus: sofortiger Wechsel:")
	_blende.sofort = true
	var start := Time.get_ticks_usec()
	_check(_blende.zu(SZENE_A, _blende.Art.ORT) == OK, "zu() meldet OK")
	_check(current_scene == null, "die alte Szene ist im selben Aufruf weg")
	_check(not _blende.laeuft() and not _blende.sperrt() and not root.gui_disable_input,
		"keine Blende, keine Eingabesperre")
	await process_frame
	_check(current_scene != null and current_scene.scene_file_path == SZENE_A, "ein Bild später steht die neue Szene")
	_check((Time.get_ticks_usec() - start) < 500000, "ohne Wartezeit")
	# Die Lademeldungen der Engine für die unbekannte Szene sind hier gewollt.
	var fehler_vorher := _waechter.anzahl
	_check(_blende.zu("res://gibt_es_nicht.tscn") != OK, "unbekannte Szene: Fehler wird durchgereicht")
	_check(_waechter.anzahl > fehler_vorher, "die Engine meldet den Ladefehler")
	_waechter.anzahl = fehler_vorher
	_check(not _blende.laeuft(), "nach einem Fehler läuft keine Blende")
	_check(current_scene != null and current_scene.scene_file_path == SZENE_A, "nach einem Fehler bleibt die Szene")
	_horcher.gezaehlt = 0
	_taste_druecken()
	_check(_horcher.gezaehlt == 1, "Tasten kommen an")


func _test_doppelt_im_bild() -> void:
	print("Doppelte Auslösung im selben Bild:")
	for mit_blende: bool in [false, true]:
		_blende.sofort = not mit_blende
		var wie := "mit Blende" if mit_blende else "sofort"
		await _bilder(1)
		var vorher := _gebaut()
		_blende.zu(SZENE_B, _blende.Art.MENUE)
		_check(_blende.zu(SZENE_B, _blende.Art.MENUE) == OK, "%s: zweiter gleicher Wunsch meldet OK" % wie)
		await _bilder(2)
		_check(_gebaut() - vorher == 1, "%s: die Szene wurde einmal gebaut (%d)" % [wie, _gebaut() - vorher])
		_check(current_scene != null and current_scene.scene_file_path == SZENE_B, "%s: die Szene steht" % wie)
		# Zwei verschiedene Ziele im selben Bild: das letzte gilt.
		_blende.zu(SZENE_A, _blende.Art.MENUE)
		_blende.zu(SZENE_B, _blende.Art.ORT)
		await _bilder(2)
		_check(current_scene != null and current_scene.scene_file_path == SZENE_B, "%s: zwei Ziele, das letzte gilt" % wie)
		# In einem späteren Bild ist derselbe Pfad ein neuer Wunsch.
		vorher = _gebaut()
		_blende.zu(SZENE_B, _blende.Art.MENUE)
		await _bilder(2)
		_check(_gebaut() - vorher == 1, "%s: derselbe Pfad später lädt neu" % wie)
		await _blende_abwarten()
	_blende.sofort = true


func _test_wechsel_bleibt_sofort() -> void:
	print("Mit Blende: der Wechsel selbst wartet nicht:")
	_blende.sofort = false
	_blende.zu(SZENE_A, _blende.Art.ORT)
	_check(current_scene == null, "die alte Szene ist im selben Aufruf weg")
	_check(_blende.laeuft() and _blende.phase() == _blende.Phase.AUS, "die Blende läuft (Phase AUS)")
	_check(_blende._ebene.visible and _blende._ebene.layer > 95, "die Ebene liegt über allen Fenstern")
	await process_frame
	_check(current_scene != null and current_scene.scene_file_path == SZENE_A, "ein Bild später steht die neue Szene")
	_check(_blende.laeuft(), "die Blende läuft darüber weiter")
	await _blende_abwarten()
	_check(not _blende.laeuft() and not _blende._ebene.visible, "danach ist die Ebene wieder weg")
	_blende.sofort = true


func _test_eingabesperre() -> void:
	print("Eingabesperre:")
	_blende.sofort = false
	_horcher.gezaehlt = 0
	_blende.zu(SZENE_B, _blende.Art.ORT)
	_check(_blende.sperrt() and root.gui_disable_input, "mit dem Wechsel gesperrt")
	_taste_druecken()
	await process_frame
	_taste_druecken()
	_check(_horcher.gezaehlt == 0, "Tasten während der Blende kommen nicht an")
	# Freigabe, sobald die Szene klar zu sehen ist — vor dem Ende der Blende.
	var bis_frei := await _warten_bis(func() -> bool: return not _blende.sperrt())
	var dauer: Array = _blende.DAUER[_blende.Art.ORT]
	var soll := float(dauer[0]) + float(dauer[1]) * float(_blende.SPERRE_BIS)
	_check(_blende.laeuft() and _blende.phase() == _blende.Phase.EIN, "frei noch im Einblenden")
	_check(absf(bis_frei - soll) < 0.12, "Sperre dauert %.2f s (Soll %.2f s)" % [bis_frei, soll])
	_check(not root.gui_disable_input, "Eingaben des Fensters wieder frei")
	_taste_druecken()
	_check(_horcher.gezaehlt == 1, "danach kommen Tasten wieder an")
	await _blende_abwarten()
	_blende.sofort = true


func _test_zweiter_wunsch() -> void:
	print("Zweiter Wunsch während der Blende:")
	_blende.sofort = false
	# In der Phase AUS: das Standbild deckt, die laufende Blende trägt den Wechsel.
	_blende.zu(SZENE_A, _blende.Art.ORT)
	await _warten_bis(func() -> bool: return _blende.fortschritt() > 0.2)
	var stand: float = _blende.fortschritt()
	_blende.zu(SZENE_B, _blende.Art.MENUE)
	_check(_blende.phase() == _blende.Phase.AUS and _blende.fortschritt() >= stand - 0.001,
		"Phase AUS: die Blende läuft weiter, ohne neu anzusetzen")
	await process_frame
	_check(current_scene != null and current_scene.scene_file_path == SZENE_B, "das neue Ziel steht")
	# In der Phase EIN: neue Blende vom aktuellen Bild aus.
	await _warten_bis(func() -> bool: return _blende.phase() == _blende.Phase.EIN and not _blende.sperrt())
	_check(_blende.phase() == _blende.Phase.EIN, "Phase EIN erreicht")
	_blende.zu(SZENE_A, _blende.Art.MENUE)
	_check(_blende.phase() == _blende.Phase.AUS and _blende.sperrt() and root.gui_disable_input,
		"Phase EIN: neue Blende, wieder gesperrt")
	await process_frame
	_check(current_scene != null and current_scene.scene_file_path == SZENE_A, "das neue Ziel steht")
	# OHNE (Weiche): keine eigene Blende, eine laufende bleibt.
	_blende.zu(SZENE_B, _blende.Art.OHNE)
	_check(_blende.laeuft(), "OHNE: die laufende Blende bleibt")
	var gewartet := await _warten_bis(func() -> bool: return not _blende.laeuft())
	_check(not _blende.laeuft() and gewartet < 1.0, "die Blende endet (%.2f s)" % gewartet)
	_check(not _blende.sperrt() and not root.gui_disable_input, "danach frei")
	_blende.zu(SZENE_A, _blende.Art.OHNE)
	_check(not _blende.laeuft() and not _blende.sperrt(), "OHNE in Ruhe: kein Übergang, keine Sperre")
	await _bilder(2)
	_check(current_scene != null and current_scene.scene_file_path == SZENE_A, "OHNE wechselt die Szene trotzdem")
	_blende.sofort = true


func _test_echtzeit() -> void:
	print("Echtzeit trotz Engine.time_scale:")
	_blende.sofort = false
	var dauer: Array = _blende.DAUER[_blende.Art.ORT]
	var soll := float(dauer[0]) + float(dauer[1])
	var gemessen := {}
	for tempo: float in [1.0, 3.0]:
		Engine.time_scale = tempo
		_blende.zu(SZENE_B if tempo > 1.0 else SZENE_A, _blende.Art.ORT)
		gemessen[tempo] = await _warten_bis(func() -> bool: return not _blende.laeuft())
		_check(absf(float(gemessen[tempo]) - soll) < 0.12,
			"Tempo %.0fx: %.2f s (Soll %.2f s)" % [tempo, float(gemessen[tempo]), soll])
	Engine.time_scale = 1.0
	_check(absf(float(gemessen[1.0]) - float(gemessen[3.0])) < 0.1, "bei 1x und 3x gleich lang")
	_blende.sofort = true


func _test_ruckler() -> void:
	print("Laderuckler:")
	_blende.sofort = false
	_blende.zu(SZENE_A, _blende.Art.ORT)
	await process_frame
	OS.delay_msec(400)  # länger als die ganze Phase AUS
	await process_frame
	await process_frame
	_check(_blende.phase() == _blende.Phase.AUS, "nach einem langen Bild läuft die Phase AUS weiter")
	_check(_blende.fortschritt() < 0.3, "der Ruckler zählt nur als ein Schritt (%.2f)" % _blende.fortschritt())
	await _blende_abwarten()
	_blende.sofort = true


func _test_neu_laden() -> void:
	print("Neu laden:")
	_blende.sofort = false
	_blende.zu(SZENE_A, _blende.Art.OHNE)
	await _bilder(2)
	var alt := current_scene.get_instance_id()
	var vorher := _gebaut()
	_check(_blende.neu_laden(_blende.Art.ORT) == OK, "neu_laden() meldet OK")
	_check(_blende.neu_laden(_blende.Art.ORT) == OK, "zweiter Wunsch im selben Bild meldet OK")
	_check(_blende.laeuft(), "mit Blende")
	await _bilder(2)
	_check(current_scene != null and current_scene.scene_file_path == SZENE_A
		and current_scene.get_instance_id() != alt, "dieselbe Szene, neu gebaut")
	_check(_gebaut() - vorher == 1, "einmal gebaut (%d)" % (_gebaut() - vorher))
	await _blende_abwarten()
	_blende.sofort = true


## Der Startfokus der neuen Szene sitzt, auch solange die Blende noch sperrt.
func _test_fokus() -> void:
	print("Startfokus unter der Blende:")
	_blende.sofort = false
	_blende.zu(OPTIONEN, _blende.Art.ORT)
	await _bilder(3)
	var fokus := root.gui_get_focus_owner()
	_check(_blende.sperrt(), "die Blende sperrt noch")
	_check(current_scene != null and fokus is BaseButton and current_scene.is_ancestor_of(fokus),
		"Fokus sitzt auf einem Knopf der neuen Szene")
	await _blende_abwarten()
	_check(root.gui_get_focus_owner() == fokus, "nach der Blende unverändert")
	_blende.sofort = true


## Spielstart: nur die Hauptszene des Projekts kommt aus dem Dunkel.
func _test_spielstart() -> void:
	print("Spielstart:")
	_blende.sofort = false
	_blende._start_einblenden()
	_check(not _blende.laeuft(), "andere Szene (Dev): kein Einblenden")
	_blende.sofort = true
	_blende.zu(TITEL)
	await _bilder(3)
	_check(current_scene != null and current_scene.scene_file_path == TITEL, "Titelbildschirm geladen")
	_blende._start_einblenden()
	_check(not _blende.laeuft(), "Testmodus: kein Einblenden")
	_blende.sofort = false
	_blende._start_einblenden()
	_check(_blende.laeuft() and _blende.phase() == _blende.Phase.EIN, "Hauptszene: Einblenden aus dem Dunkel")
	var gewartet := await _warten_bis(func() -> bool: return not _blende.laeuft())
	_check(absf(gewartet - float(_blende.START_EIN)) < 0.12, "dauert %.2f s (Soll %.2f s)" % [gewartet, float(_blende.START_EIN)])
	_blende.sofort = true


## Dev-Schalter für Bilder mitten im Übergang.
func _test_anhalten() -> void:
	print("Anhalten (Dev):")
	_blende.sofort = false
	_blende.halt_bei = 0.25
	_blende.zu(SZENE_A, _blende.Art.ORT)
	await _warten_bis(func() -> bool: return false, 0.6)
	_check(_blende.laeuft() and _blende.phase() == _blende.Phase.AUS
		and absf(_blende.fortschritt() - 0.25) < 0.02, "bleibt bei 25 %% stehen (%.2f)" % _blende.fortschritt())
	_blende.halt_bei = -1.0
	await _blende_abwarten()
	_check(not _blende.laeuft() and not _blende.sperrt(), "läuft danach zu Ende")
	_blende.sofort = true
