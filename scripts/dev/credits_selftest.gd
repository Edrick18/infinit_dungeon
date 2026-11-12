extends SceneTree
## Headless-Selbsttest für „Credits & Lizenzen“ (Optionen): Der Text nennt in
## beiden Sprachen die Bausteine, die mit dem Spiel ausgeliefert werden — die
## Komponenten der Engine samt Urhebern und Lizenztexten sowie die Schrift —,
## und das Fenster zeigt genau diesen Text, scrollbar per Tastatur.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/credits_selftest.gd
##
## Die Optionen-Szene hängt an Autoloads: Sie wird erst nach dem ersten Bild
## per load() geladen, sonst kompiliert dieser Test im -s-Modus nicht.

const OPTIONEN_SKRIPT := "res://scripts/ui/options_scene.gd"
const OPTIONEN_SZENE := "res://scenes/hub/options.tscn"
## Komponenten, für die die Engine-Dokumentation einen Hinweis im Spiel verlangt,
## und die Schrift, in der alle Texte gesetzt sind.
const PFLICHT := ["FreeType", "ENet", "mbed", "Open Sans"]

var failures := 0


func _initialize() -> void:
	await process_frame
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs == null:
		_ende()
		return
	# Nie den echten Spielstand schreiben: Speichern sperren, Wegwerf-Slot.
	gs.slot_gesperrt = true
	SaveManager.active_slot = 98
	var waechter := FehlerWaechter.anmelden()
	var sprache := Loc.language
	_test_text()
	_test_lizenzdatei()
	await _test_fenster()
	Loc.language = sprache
	failures += waechter.fehler_melden()
	_ende()


func _ende() -> void:
	if failures == 0:
		print("SELFTEST OK — alle Credits-Tests bestanden")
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


## Lizenzkürzel eines Eintrags: „Expat and Zlib“ » [Expat, Zlib].
func _kuerzel(lizenz: String) -> PackedStringArray:
	return lizenz.replace(" and ", "|").replace(" or ", "|").split("|", false)


func _test_text() -> void:
	var optionen: GDScript = load(OPTIONEN_SKRIPT)
	var texte := {}
	for sprache: String in ["de", "en"]:
		print("Credits-Text (%s):" % sprache)
		Loc.language = sprache
		var text: String = optionen._credits_text()
		texte[sprache] = text
		_check(not text.strip_edges().is_empty(), "Text ist nicht leer")
		for wort: String in PFLICHT:
			_check(text.findn(wort) >= 0, "nennt „%s“" % wort)
		# Die Komponentenliste führt Open Sans nur als eine Schrift unter
		# mehreren: Welche das Spiel nutzt, sagt der eigene Abschnitt.
		var schrift := text.get_slice(Loc.pick("— Schrift —", "— Font —"), 1).get_slice("\n", 1)
		_check(schrift.contains("Open Sans") and schrift.contains("OFL-1.1")
				and schrift.contains("The Open Sans Project Authors"),
			"eigener Abschnitt zur Schrift mit Lizenz und Urhebern")
		_check(text.contains("Kenney"), "Kenney-Kacheln genannt, solange sie im Paket liegen")
		var version := str(ProjectSettings.get_setting("application/config/version", ""))
		_check(version.is_empty() or text.get_slice("\n", 0).contains(version),
			"Kopfzeile nennt die Spielversion „%s“" % version)
		_check(text.contains(Engine.get_license_text().strip_edges()), "Lizenztext der Engine selbst")

		# Jede Komponente der Engine mit allen Urheberzeilen, jede dabei
		# genannte Lizenz im Wortlaut.
		var fehlende_namen: Array[String] = []
		var fehlende_rechte := 0
		var genannt := {}
		for komponente: Dictionary in Engine.get_copyright_info():
			if not text.contains(str(komponente["name"])):
				fehlende_namen.append(str(komponente["name"]))
			for teil: Dictionary in komponente["parts"]:
				for zeile: String in teil["copyright"]:
					if not text.contains(zeile):
						fehlende_rechte += 1
				for name in _kuerzel(str(teil["license"])):
					genannt[name] = true
		_check(fehlende_namen.is_empty(), "alle Komponenten der Engine genannt (fehlen: %s)"
			% ", ".join(fehlende_namen.slice(0, 5)))
		_check(fehlende_rechte == 0, "alle Urheberzeilen der Komponenten (fehlen: %d)" % fehlende_rechte)
		var lizenzen := Engine.get_license_info()
		var fehlende_texte: Array[String] = []
		for name: String in genannt:
			if lizenzen.has(name) and not text.contains(str(lizenzen[name]).strip_edges()):
				fehlende_texte.append(name)
		_check(fehlende_texte.is_empty(), "Wortlaut aller %d genannten Lizenzen (fehlen: %s)"
			% [genannt.size(), ", ".join(fehlende_texte.slice(0, 5))])
		print("  Länge: %d Zeichen" % text.length())
	_check(texte["de"] != texte["en"], "Deutsch und Englisch unterscheiden sich")


## LICENSES.txt liegt dem Spiel bei und muss dieselben Bausteine nennen wie die
## Credits; für die vollständige Liste verweist sie auf das Fenster im Spiel.
func _test_lizenzdatei() -> void:
	print("LICENSES.txt:")
	var datei := FileAccess.get_file_as_string("res://LICENSES.txt")
	_check(not datei.is_empty(), "Datei lesbar")
	for wort: String in PFLICHT + ["Kenney", "OFL-1.1", "Godot Engine"]:
		_check(datei.findn(wort) >= 0, "nennt „%s“" % wort)
	_check(datei.contains("Optionen » Credits & Lizenzen") and datei.contains("Options » Credits & licenses"),
		"verweist in beiden Sprachen auf das Credits-Fenster")


## Text aller Textflächen unter `knoten`, in Baumreihenfolge.
func _fenster_text(knoten: Node) -> String:
	var teile: Array[String] = []
	for kind in knoten.find_children("*", "RichTextLabel", true, false):
		teile.append((kind as RichTextLabel).text)
	return "\n".join(teile)


func _test_fenster() -> void:
	print("Credits-Fenster:")
	Loc.language = "de"
	var szene = load(OPTIONEN_SZENE).instantiate()
	root.add_child(szene)
	await process_frame
	var start := Time.get_ticks_msec()
	szene._show_credits()
	await process_frame
	await process_frame
	var dauer := Time.get_ticks_msec() - start
	print("  Aufbau samt zwei Bildern: %d ms" % dauer)
	var ebene: CanvasLayer = null
	for kind in szene.get_children():
		if kind is CanvasLayer:
			ebene = kind
	_check(ebene != null, "Fenster liegt auf einer eigenen Ebene")
	if ebene == null:
		szene.queue_free()
		return
	var gezeigt := _fenster_text(ebene)
	for wort: String in PFLICHT:
		_check(gezeigt.findn(wort) >= 0, "Fenster zeigt „%s“" % wort)
	var text: String = szene._credits_text()
	_check(gezeigt.replace("\n", "") == text.replace("\n", ""), "Fenster zeigt den ganzen Credits-Text")
	_check(dauer < 3000, "Fenster steht in unter 3 s (gemessen %d ms)" % dauer)

	var listen := ebene.find_children("*", "ScrollContainer", true, false)
	_check(listen.size() == 1 and listen[0].has_method(&"laeuft_ueber") and listen[0].laeuft_ueber()
			and listen[0].focus_mode == Control.FOCUS_ALL,
		"Textfläche läuft über und ist per Tastatur erreichbar")
	var schliessen: Button = null
	for kind in ebene.find_children("*", "Button", true, false):
		if (kind as Button).text == Loc.pick("Schließen", "Close"):
			schliessen = kind
	_check(schliessen != null and schliessen.has_focus(), "Fokus startet auf „Schließen“")
	if listen.size() == 1 and schliessen != null:
		var flaeche: ScrollContainer = listen[0]
		_check(root.get_node(schliessen.get_path()).find_valid_focus_neighbor(SIDE_TOP) == flaeche,
			"von „Schließen“ nach oben liegt die Textfläche")
		flaeche.grab_focus()
		var taste := InputEventAction.new()
		taste.action = &"ui_down"
		taste.pressed = true
		flaeche._gui_input(taste)
		_check(flaeche.scroll_vertical > 0, "Taste „nach unten“ scrollt den Text")
		schliessen.grab_focus()
		schliessen.pressed.emit()
		await process_frame
		await process_frame
		_check(not is_instance_valid(ebene), "„Schließen“ räumt das Fenster ab")
	szene.queue_free()
	await process_frame
