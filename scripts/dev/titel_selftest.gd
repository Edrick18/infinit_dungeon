extends SceneTree
## Headless-Selbsttest Titelbildschirm (Feedback: „direkt ins Spiel
## reingeworfen, kein Hauptmenü im klassischen Sinne“):
##  • Startszene ist der Titelbildschirm, der Export schließt ihn nicht aus.
##  • Ohne Helden: kein Fortsetzen/Co-op, „Neues Spiel“ führt in den Hub zur
##    Heldenerstellung; mit Helden: Fortsetzen zuerst und fokussiert,
##    „Neues Spiel“ führt zu den Spielständen (nichts wird ersetzt).
##  • Spielstände und Optionen kehren zum Titel zurück, wenn sie von dort
##    geöffnet wurden, sonst in den Hub; Laden führt immer in den Hub.
##  • Hub: Ecken-Leiste nur noch Speichern + Hauptmenü (auch in der
##    Heldenerstellung der Weg zurück).
##  • Sprache: Wahl aus den Optionen vor Spielstand vor Systemsprache; der
##    Sprachknopf am Titel schaltet sofort um, speichert die Wahl und legt
##    ohne Helden keinen Spielstand an (auch der Knopf in den Optionen nicht).
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/titel_selftest.gd
##
## Szenen hängen an Autoloads: erst nach dem ersten Bild per load() laden.
## Speichern ist gesperrt (Wegwerf-Slot 99), alles im Speicher — außer in den
## Sprachknopf-Tests: Sie geben Slot 99 frei, um zu sehen, ob eine Datei
## entsteht, und räumen ihn danach ab.

const TITEL := "res://scenes/title.tscn"
const OPTIONEN := "res://scenes/hub/options.tscn"
const SPRACHKNOPF := "Deutsch / English"


## Der Knopf neben dem Sprachschalter (öffnet die GitHub-Issues); er folgt der Sprache.
func _rueckmeldung_knopf() -> String:
	return Loc.pick("Rückmeldung geben", "Give feedback")

## Eigene Einstellungsdatei — nie die settings.json des Spielers.
const TEST_EINSTELLUNGEN := "user://selftest_titel_settings.json"
const HUB := "res://scenes/main.tscn"
const TAVERNE := "res://scenes/hub/tavern.tscn"
const STADT := "res://scenes/hub/stadt.tscn"
const SPIELSTAENDE := "res://scenes/hub/saves.tscn"

var failures := 0


func _initialize() -> void:
	# Prüfbild fest 1280×720 (das Spiel selbst füllt breitere Fenster per „expand“).
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	await process_frame
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs == null:
		_ende()
		return
	gs.slot_gesperrt = true
	SaveManager.active_slot = 99
	for hinweis in ["menu", "dungeon", "portal"]:
		gs.first_time(hinweis)
	gs.lade_hinweis = {}
	var settings: Node = root.get_node_or_null(^"Settings")
	_check(settings != null, "Settings-Autoload vorhanden")
	if settings == null:
		_ende()
		return
	var sprache_gewaehlt: String = settings.language
	settings.speicher_pfad = TEST_EINSTELLUNGEN
	settings.language = ""
	gs.language = "de"
	var waechter := FehlerWaechter.anmelden()
	_test_sprachwahl(gs, settings)
	_test_projekt()
	gs.reset_to_new_game()
	gs.slot_gesperrt = true
	await _test_ohne_helden(gs)
	gs.recruit("Probe", HeroLibrary.STARTER_LOADOUTS.keys()[0])
	await _test_mit_helden(gs)
	await _test_rueckkehr(gs)
	await _test_hub_ecke(gs)
	await _test_sprachknopf(gs, settings)
	await _test_sprachknopf_optionen(gs, settings)
	failures += waechter.fehler_melden()
	settings.language = sprache_gewaehlt
	settings.speicher_pfad = settings.SETTINGS_PATH
	for rest in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(TEST_EINSTELLUNGEN + rest):
			DirAccess.remove_absolute(TEST_EINSTELLUNGEN + rest)
	_ende()


func _ende() -> void:
	if failures == 0:
		print("SELFTEST OK — alle Titelbildschirm-Tests bestanden")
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


func _knopf_texte(szene: Node) -> Array[String]:
	var texte: Array[String] = []
	for b in szene.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree():
			texte.append((b as Button).text)
	return texte


func _knopf_mit_text(szene: Node, text: String) -> Button:
	for b in szene.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and (b as Button).text == text and not b.is_queued_for_deletion():
			return b
	return null


## Menütaste drücken und loslassen (wie WASD/E über die ui_*-Aktionen).
func _aktion(aktion: StringName) -> void:
	for gedrueckt in [true, false]:
		var ev := InputEventAction.new()
		ev.action = aktion
		ev.pressed = gedrueckt
		root.push_input(ev)
	await _bilder(3)


func _fokus_text() -> String:
	var fokus := root.gui_get_focus_owner()
	return (fokus as Button).text if fokus is Button else ""


## Sprache aus der Test-Einstellungsdatei ("?" = Datei fehlt oder unlesbar).
func _gespeicherte_sprache() -> String:
	if not FileAccess.file_exists(TEST_EINSTELLUNGEN):
		return "?"
	var daten: Variant = JSON.parse_string(FileAccess.get_file_as_string(TEST_EINSTELLUNGEN))
	return String(daten.get("language", "?")) if daten is Dictionary else "?"


## Die Tafel mit allen Knöpfen und Texten liegt im Bild (1280×720), die
## Knöpfe überdecken sich nicht, und jede Beschriftung passt in ihren Knopf.
func _titel_layout(titel: Node, fall: String) -> void:
	var bild := root.get_visible_rect()
	_check(bild.size == Vector2(1280, 720), "%s: Prüfbild 1280×720 (%s)" % [fall, bild.size])
	var raus: Array[String] = []
	var knoepfe: Array[Button] = []
	var tafel := Rect2()
	var daneben: Array[Control] = []
	for knoten in titel.find_children("*", "Control", true, false):
		var c := knoten as Control
		if not (c is Button or c is Label or c is PanelContainer) or not c.is_visible_in_tree() 				or c.is_queued_for_deletion():
			continue
		if not bild.grow(1.0).encloses(c.get_global_rect()):
			raus.append("%s %s" % [c.get("text") if c.get("text") != null else c.get_class(), c.get_global_rect()])
		if c is PanelContainer:
			tafel = c.get_global_rect()
		elif c is Label and c.get_parent() == titel:
			daneben.append(c)
		if c is Button:
			knoepfe.append(c)
	_check(raus.is_empty() and tafel.size.y > 0.0, "%s: Tafel, Knöpfe und Texte im Bild (Tafel %s) %s" % [fall, tafel, raus])
	# Die Versionszeile steht unten links neben der Tafel, nicht darunter.
	for label in daneben:
		_check(not tafel.intersects(label.get_global_rect()),
			"%s: „%s“ bleibt frei von der Tafel (%s)" % [fall, label.get("text"), label.get_global_rect()])
	_check(not daneben.is_empty(), "%s: Versionszeile gefunden" % fall)
	var eng: Array[String] = []
	for i in knoepfe.size():
		var knopf := knoepfe[i]
		var schrift := knopf.get_theme_font("font")
		var breite := schrift.get_string_size(knopf.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			knopf.get_theme_font_size("font_size")).x
		if breite > knopf.size.x - 8.0:
			eng.append("'%s' %d > %d" % [knopf.text, breite, knopf.size.x])
		for j in range(i + 1, knoepfe.size()):
			if knopf.get_global_rect().intersects(knoepfe[j].get_global_rect()):
				eng.append("'%s' über '%s'" % [knopf.text, knoepfe[j].text])
	_check(eng.is_empty(), "%s: Beschriftungen passen, kein Knopf über dem anderen %s" % [fall, eng])
	var sprache := _knopf_mit_text(titel, SPRACHKNOPF)
	var erster := knoepfe[0] if not knoepfe.is_empty() else null
	_check(sprache != null and erster != null and sprache.size.y < erster.size.y and sprache.size.x < erster.size.x,
		"%s: der Sprachknopf ist kleiner als die Menüknöpfe" % fall)


## Reine Ableitung (Locale als Text übergeben, unabhängig vom Rechner) und die
## Reihenfolge im GameState: Optionen vor Spielstand vor Systemsprache.
func _test_sprachwahl(gs: Node, settings: Node) -> void:
	print("Sprachwahl (Optionen vor Spielstand vor Systemsprache):")
	_check(gs.start_locale() == "", "Selbsttest (godot -s): die Systemsprache wird nicht befragt")
	_check(Loc.language == "de" and gs.language == "de", "Selbsttest startet in der Quellsprache Deutsch")
	for locale in ["de", "de_DE", "de-AT", "DE_ch", " de_DE "]:
		_check(Loc.sprache_aus_locale(locale) == "de", "Locale „%s“ » Deutsch" % locale)
	for locale in ["en", "en_US", "en-GB", "fr_FR", "ja", "pl_PL", "den", "C"]:
		_check(Loc.sprache_aus_locale(locale) == "en", "Locale „%s“ » Englisch" % locale)
	_check(Loc.sprache_waehlen("", "", "en_US") == "en", "leere Einstellung, Locale en » Englisch")
	_check(Loc.sprache_waehlen("", "", "de_DE") == "de", "leere Einstellung, Locale de » Deutsch")
	_check(Loc.sprache_waehlen("", "", "") == "de", "Systemsprache nicht befragt » Quellsprache Deutsch")
	_check(Loc.sprache_waehlen("de", "en", "en_US") == "de" and Loc.sprache_waehlen("en", "de", "de_DE") == "en",
		"gespeicherte Wahl gewinnt vor Spielstand und Systemsprache")
	_check(Loc.sprache_waehlen("", "de", "en_US") == "de" and Loc.sprache_waehlen("", "en", "de_DE") == "en",
		"Spielstand-Sprache gewinnt vor Systemsprache")

	# Start ohne Spielstand: Die Ableitung gilt, wird aber nicht gespeichert.
	settings.language = ""
	gs.sprache_ohne_spielstand("en_US")
	_check(gs.language == "en" and Loc.language == "en", "Start ohne Wahl und ohne Spielstand, Locale en » Englisch")
	_check(settings.language == "" and not FileAccess.file_exists(TEST_EINSTELLUNGEN),
		"die abgeleitete Sprache wird nicht gespeichert")
	gs.sprache_ohne_spielstand("de_DE")
	_check(gs.language == "de", "Start ohne Wahl und ohne Spielstand, Locale de » Deutsch")
	settings.language = "de"
	gs.sprache_ohne_spielstand("en_US")
	_check(gs.language == "de", "Start ohne Spielstand: gespeicherte Wahl Deutsch gewinnt vor Locale en")
	settings.language = "en"
	gs.sprache_ohne_spielstand("de_DE")
	_check(gs.language == "en", "Start ohne Spielstand: gespeicherte Wahl Englisch gewinnt vor Locale de")

	# Spielstand laden: Sein Wert gilt, solange in den Optionen nichts gewählt ist.
	gs.reset_to_new_game()
	var stand: Dictionary = gs.to_save_dict()
	settings.language = ""
	for sprache in ["de", "en"]:
		var anders := "en" if sprache == "de" else "de"
		gs.sprache_ohne_spielstand(anders)  # so käme es aus der Systemsprache
		stand["language"] = sprache
		gs.apply_save_dict(stand)
		_check(gs.language == sprache, "Spielstand in „%s“ bleibt „%s“, auch wenn das System „%s“ spricht" % [sprache, sprache, anders])
	stand.erase("language")
	gs.language = "en"
	gs.apply_save_dict(stand)
	_check(gs.language == "de", "alter Spielstand ohne Sprachfeld bleibt Deutsch")
	settings.language = "en"
	stand["language"] = "de"
	gs.apply_save_dict(stand)
	_check(gs.language == "en", "gespeicherte Wahl gewinnt vor der Sprache des Spielstands")
	settings.language = ""
	gs.language = "de"
	gs.reset_to_new_game()
	gs.slot_gesperrt = true


func _test_projekt() -> void:
	print("Projekt und Export:")
	_check(ProjectSettings.get_setting("application/run/main_scene") == TITEL,
		"Startszene ist der Titelbildschirm")
	_check(ResourceLoader.exists(TITEL), "title.tscn vorhanden")
	var cfg := ConfigFile.new()
	_check(cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg lesbar")
	var filter := String(cfg.get_value("preset.0", "exclude_filter", ""))
	var ausgeschlossen := false
	for muster in filter.split(",", false):
		muster = muster.strip_edges()
		for pfad in ["scenes/title.tscn", "scripts/ui/title_scene.gd"]:
			if pfad.match(muster):
				ausgeschlossen = true
	_check(not ausgeschlossen, "Titelbildschirm nicht im Export-Ausschluss (%s)" % filter)


func _test_ohne_helden(gs: Node) -> void:
	print("Titel ohne Helden (frischer Slot):")
	var titel: Node = load(TITEL).instantiate()
	root.add_child(titel)
	await _bilder(3)
	var texte := _knopf_texte(titel)
	_check(not Loc.pick("Fortsetzen", "Continue") in texte, "kein Fortsetzen %s" % [texte])
	_check(not Loc.pick("Co-op", "Co-op") in texte, "kein Co-op ohne Party")
	_check(texte == [Loc.pick("Neues Spiel", "New game"), Loc.pick("Spielstände", "Save games"),
		Loc.pick("Optionen", "Options"), Loc.pick("Beenden", "Quit"), SPRACHKNOPF, _rueckmeldung_knopf()],
		"Neues Spiel, Spielstände, Optionen, Beenden, Sprachknopf %s" % [texte])
	# slot_gesperrt nur für die reine Abfrage lösen (schreibt nichts).
	gs.slot_gesperrt = false
	_check(titel.neues_spiel_ziel() == HUB, "Neues Spiel führt über das Hub zur Heldenerstellung")
	gs.slot_gesperrt = true  # unlesbarer Slot: leer, aber nicht überschreiben
	_check(titel.neues_spiel_ziel() == SPIELSTAENDE, "unlesbarer Slot: Neues Spiel führt zu den Spielständen")
	var fokus := titel.get_viewport().gui_get_focus_owner()
	_check(fokus is Button and (fokus as Button).text == texte[0], "Fokus auf dem ersten Knopf")
	titel.queue_free()
	await _bilder(2)
	# Ohne Helden leitet das Hub in die Taverne (erster Held), Zurück = Titel.
	change_scene_to_file(HUB)
	await _bilder(5)
	var taverne: Node = current_scene
	_check(taverne != null and taverne.scene_file_path == TAVERNE, "ohne Helden: das Hub leitet in die Taverne")
	if taverne != null:
		texte = _knopf_texte(taverne)
		_check(texte.has("‹ " + Loc.pick("Hauptmenü", "Main menu")), "Taverne ohne Helden: Zurück zum Hauptmenü %s" % [texte.slice(0, 2)])
		_check(taverne._msg_label.text.begins_with(Loc.pick("Erstelle deinen ersten Helden", "Create your first hero")),
			"Taverne ohne Helden: Hinweis auf den ersten Helden")
	unload_current_scene()
	await _bilder(2)


func _test_mit_helden(gs: Node) -> void:
	print("Titel mit Helden:")
	var titel: Node = load(TITEL).instantiate()
	root.add_child(titel)
	await _bilder(3)
	var texte := _knopf_texte(titel)
	_check(texte == [Loc.pick("Fortsetzen", "Continue"), Loc.pick("Neues Spiel", "New game"),
		Loc.pick("Spielstände", "Save games"), Loc.pick("Co-op", "Co-op"),
		Loc.pick("Optionen", "Options"), Loc.pick("Beenden", "Quit"), SPRACHKNOPF, _rueckmeldung_knopf()], "Knopf-Reihenfolge %s" % [texte])
	var fokus := titel.get_viewport().gui_get_focus_owner()
	_check(fokus is Button and (fokus as Button).text == Loc.pick("Fortsetzen", "Continue"),
		"Fokus auf Fortsetzen")
	_check(titel.neues_spiel_ziel() == SPIELSTAENDE,
		"Neues Spiel mit bestehendem Spiel führt zu den Spielständen")
	_check(not gs.party.is_empty() and titel.hat_spielstand(), "Spielstand erkannt")
	titel.queue_free()
	await _bilder(2)


func _test_rueckkehr(gs: Node) -> void:
	print("Rückkehr von Spielständen und Optionen:")
	for pfad in [SPIELSTAENDE, "res://scenes/hub/options.tscn"]:
		gs.ui_return_scene = TITEL
		var szene: Node = load(pfad).instantiate()
		root.add_child(szene)
		await _bilder(3)
		var texte := _knopf_texte(szene)
		_check(texte.any(func(t: String) -> bool: return t.contains(Loc.pick("Hauptmenü", "Main menu"))),
			"%s: Zurück heißt Hauptmenü %s" % [pfad.get_file(), texte.slice(0, 3)])
		szene.queue_free()
		await _bilder(2)
		gs.ui_return_scene = ""
		szene = load(pfad).instantiate()
		root.add_child(szene)
		await _bilder(3)
		texte = _knopf_texte(szene)
		_check(not texte.any(func(t: String) -> bool: return t.contains(Loc.pick("Hauptmenü", "Main menu"))),
			"%s: aus dem Hub geöffnet ohne Titel-Ziel" % pfad.get_file())
		szene.queue_free()
		await _bilder(2)


func _test_hub_ecke(_gs: Node) -> void:
	print("Stadt als Hub, Stadt-Menü (Esc):")
	change_scene_to_file(HUB)
	await _bilder(5)
	var stadt: Node = current_scene
	_check(stadt != null and stadt.scene_file_path == STADT, "mit Helden: das Hub leitet in die Stadt")
	if stadt == null or stadt.scene_file_path != STADT:
		return
	stadt.stadt_menue_zeigen()
	await _bilder(2)
	var texte := _knopf_texte(stadt._fenster)
	_check(" | ".join(texte.slice(0, 3)) == " | ".join([Loc.pick("Lexikon", "Encyclopedia"), Loc.pick("Speichern", "Save"),
		Loc.pick("Hauptmenü", "Main menu")]), "Stadt-Menü: Lexikon, Speichern, Hauptmenü %s" % [texte])
	for weg in [Loc.pick("Co-op", "Co-op"), Loc.pick("Spielstände", "Save games"),
			Loc.pick("Optionen", "Options"), Loc.pick("Beenden", "Quit")]:
		_check(not weg in texte, "„%s“ nicht im Stadt-Menü" % weg)
	var fokus := stadt.get_viewport().gui_get_focus_owner()
	_check(fokus is Button and (fokus as Button).text == Loc.pick("Lexikon", "Encyclopedia"),
		"Fokus im Stadt-Menü auf dem ersten Knopf")
	unload_current_scene()
	await _bilder(2)


## Der Sprachknopf am Titel: letzter in der Fokuskette (WASD + E), schaltet
## sofort um, speichert die Wahl in den Einstellungen und schreibt ohne Helden
## keinen Spielstand.
func _test_sprachknopf(gs: Node, settings: Node) -> void:
	print("Sprachknopf am Titel, ohne Helden:")
	var pfad := SaveManager.path_for_slot(99)
	SaveManager.delete_save(pfad)
	gs.reset_to_new_game()
	gs.slot_gesperrt = false  # Schreiben wäre möglich — der Knopf darf es nicht tun
	gs.lade_hinweis = {}
	settings.language = ""
	gs.language = "de"
	var titel: Node = load(TITEL).instantiate()
	root.add_child(titel)
	await _bilder(3)
	var knopf := _knopf_mit_text(titel, SPRACHKNOPF)
	_check(knopf != null and knopf.focus_mode == Control.FOCUS_ALL, "Sprachknopf „%s“ vorhanden und fokussierbar" % SPRACHKNOPF)
	if knopf == null:
		titel.queue_free()
		gs.slot_gesperrt = true
		await _bilder(2)
		return
	_check(_fokus_text() == "Neues Spiel", "Startfokus bleibt auf dem ersten Knopf (%s)" % _fokus_text())
	_titel_layout(titel, "de, ohne Helden")
	# Mit „nach unten“ durch die ganze Spalte: der Sprachknopf ist der letzte.
	var weg: Array[String] = []
	for i in 4:
		await _aktion(&"ui_down")
		weg.append(_fokus_text())
	_check(weg == ["Spielstände", "Optionen", "Beenden", SPRACHKNOPF], "WASD: nach unten bis zum Sprachknopf %s" % [weg])
	await _aktion(&"ui_up")
	_check(_fokus_text() == "Beenden", "WASD: vom Sprachknopf nach oben liegt Beenden")
	await _aktion(&"ui_down")
	await _aktion(&"ui_accept")
	_check(Loc.language == "en" and gs.language == "en", "E auf dem Sprachknopf schaltet auf Englisch")
	var texte := _knopf_texte(titel)
	_check(texte == ["New game", "Save games", "Options", "Quit", SPRACHKNOPF, _rueckmeldung_knopf()], "Titel sofort englisch beschriftet %s" % [texte])
	_check(settings.language == "en" and _gespeicherte_sprache() == "en",
		"Wahl steht in den Einstellungen und in der Einstellungsdatei (%s)" % _gespeicherte_sprache())
	_check(not FileAccess.file_exists(pfad) and gs.party.is_empty(), "ohne Helden entsteht kein Spielstand")
	_check(_fokus_text() == SPRACHKNOPF and root.gui_get_focus_owner().is_inside_tree(),
		"Fokus bleibt nach dem Umschalten auf dem Sprachknopf (%s)" % _fokus_text())
	_titel_layout(titel, "en, ohne Helden")
	await _aktion(&"ui_up")
	_check(_fokus_text() == "Quit", "WASD nach dem Umschalten: nach oben liegt Quit (%s)" % _fokus_text())
	await _aktion(&"ui_down")
	await _aktion(&"ui_accept")
	texte = _knopf_texte(titel)
	_check(Loc.language == "de" and settings.language == "de" and _gespeicherte_sprache() == "de"
		and texte.size() == 6 and texte[0] == "Neues Spiel", "zweiter Druck schaltet zurück auf Deutsch %s" % [texte])
	_check(not FileAccess.file_exists(pfad), "auch nach dem zweiten Druck kein Spielstand")
	titel.queue_free()
	await _bilder(2)

	print("Sprachknopf am Titel, vier Helden:")
	var kit: StringName = HeroLibrary.STARTER_LOADOUTS.keys()[0]
	var namen := ["Aldebaran der Standhafte", "Wilhelmina vom Eichenhain", "Bartholomäus Steinbrech", "Seraphina Morgenstern-Au"]
	for held in namen:
		gs.recruit(held, kit)
	_check(gs.party.size() == 4, "vier Helden mit langen Namen (%d)" % gs.party.size())
	titel = load(TITEL).instantiate()
	root.add_child(titel)
	await _bilder(3)
	_check(_fokus_text() == "Fortsetzen", "mit Helden: Startfokus bleibt auf Fortsetzen (%s)" % _fokus_text())
	_titel_layout(titel, "de, vier Helden")
	knopf = _knopf_mit_text(titel, SPRACHKNOPF)
	_check(knopf != null, "mit Helden: Sprachknopf vorhanden")
	if knopf != null:
		knopf.grab_focus()
		await _aktion(&"ui_accept")
		texte = _knopf_texte(titel)
		_check(Loc.language == "en" and texte == ["Continue", "New game", "Save games", "Co-op", "Options", "Quit", SPRACHKNOPF, _rueckmeldung_knopf()],
			"mit Helden: Titel sofort englisch beschriftet %s" % [texte])
		_titel_layout(titel, "en, vier Helden")
		var jetzt: Array = gs.party.map(func(h: Combatant) -> String: return h.display_name)
		_check(jetzt == namen, "mit Helden: die Party bleibt dieselbe %s" % [jetzt])
		_check(gs.lade_hinweis.is_empty() and not gs.slot_gesperrt, "mit Helden: Umschalten ohne Lade-Meldung")
		await _aktion(&"ui_accept")
		_check(Loc.language == "de" and settings.language == "de", "mit Helden: zurück auf Deutsch")
	titel.queue_free()
	await _bilder(2)
	SaveManager.delete_save(pfad)
	gs.slot_gesperrt = true
	gs.lade_hinweis = {}


## Der Sprachknopf in den Optionen nutzt dieselbe Funktion: ohne Helden kein
## leerer Spielstand, die Wahl steht trotzdem in den Einstellungen.
func _test_sprachknopf_optionen(gs: Node, settings: Node) -> void:
	print("Sprachknopf in den Optionen, ohne Helden:")
	var pfad := SaveManager.path_for_slot(99)
	SaveManager.delete_save(pfad)
	gs.reset_to_new_game()
	gs.slot_gesperrt = false
	settings.language = ""
	gs.language = "de"
	gs.ui_return_scene = TITEL
	load("res://scripts/ui/options_scene.gd")._tab = &"spiel"
	change_scene_to_file(OPTIONEN)
	await _bilder(5)
	var knopf := _knopf_mit_text(current_scene, "Deutsch") if current_scene != null else null
	_check(knopf != null, "Optionen, Reiter Spiel: Sprachknopf zeigt „Deutsch“")
	if knopf != null:
		knopf.pressed.emit()
		await _bilder(5)
		_check(Loc.language == "en" and settings.language == "en" and _gespeicherte_sprache() == "en",
			"Optionen: Sprachwechsel gilt und ist gespeichert")
		_check(current_scene != null and _knopf_mit_text(current_scene, "English") != null,
			"Optionen: neu geladen, Sprachknopf zeigt „English“")
		_check(not FileAccess.file_exists(pfad) and gs.party.is_empty(),
			"Optionen: ohne Helden entsteht kein leerer Spielstand")
	unload_current_scene()
	await _bilder(2)
	load("res://scripts/ui/options_scene.gd")._tab = &"audio"
	gs.ui_return_scene = ""
	SaveManager.delete_save(pfad)
	settings.language = ""
	gs.language = "de"
	gs.slot_gesperrt = true
