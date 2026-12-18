extends Control
## Optionen in vier Tabs: Audio (Gesamt/Musik/Effekte, stumm im Hintergrund),
## Anzeige (Fenstermodus, Auflösung, VSync, FPS-Grenze), Spiel (Sprache,
## Kampftempo, Bildschirmwackeln, Zeiger merken) und Steuerung (frei belegbare
## Hotkeys).
## Alles landet in user://settings.json (Settings-Autoload) — getrennt vom
## Spielstand.

const MAIN_SCENE := "res://scenes/main.tscn"
const TABS := [&"audio", &"anzeige", &"spiel", &"steuerung"]

## Zuletzt offener Tab — übersteht das Neuladen nach dem Sprachwechsel.
static var _tab: StringName = &"audio"

var _rebinding_action: StringName = &""
var _keybind_buttons: Dictionary = {}
var _resolution_select: OptionButton
var _tab_knoepfe: Dictionary = {}
var _inhalt: VBoxContainer


func _ready() -> void:
	theme = UiTheme.get_theme()
	Music.play(&"menu")
	_build_layout()


## Zurück dorthin, wo die Optionen geöffnet wurden (Titelbildschirm oder Hub).
## Das Ziel bleibt bis dahin stehen — auch über das Neuladen beim Sprachwechsel.
func _zurueck() -> void:
	var ziel := GameState.ui_return_scene
	GameState.ui_return_scene = ""
	Blende.zu(MAIN_SCENE if ziel.is_empty() else ziel, Blende.Art.MENUE)


static func _zurueck_name() -> String:
	return Loc.pick("Menü", "Menu") if GameState.ui_return_scene.is_empty() \
		else Loc.pick("Hauptmenü", "Main menu")


func _build_layout() -> void:
	var b := Bildschirm.bauen(self, Loc.pick("Optionen", "Options"), &"lager",
		_zurueck, _zurueck_name())
	var leiste := HBoxContainer.new()
	leiste.add_theme_constant_override("separation", 6)
	b.inhalt.add_child(leiste)
	var namen := {
		&"audio": Loc.pick("Audio", "Audio"), &"anzeige": Loc.pick("Anzeige", "Display"),
		&"spiel": Loc.pick("Spiel", "Game"), &"steuerung": Loc.pick("Steuerung", "Controls"),
	}
	for id in TABS:
		var knopf := Button.new()
		knopf.text = namen[id]
		knopf.custom_minimum_size = Vector2(140, 36)
		knopf.pressed.connect(func() -> void:
			_tab = id
			_refresh())
		leiste.add_child(knopf)
		_tab_knoepfe[id] = knopf
	# Eine Tafel in einer Scroll-Fläche, damit bei kleinen Fenstern nichts verschwindet.
	var scroll := ScrollContainer.new()
	Bildschirm.kanten(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	b.inhalt.add_child(scroll)
	_inhalt = VBoxContainer.new()
	_inhalt.add_theme_constant_override("separation", 12)
	var tafel := Bildschirm.tafel(_inhalt)
	tafel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tafel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	scroll.add_child(tafel)

	var standard := Button.new()
	standard.text = Loc.pick("Standard wiederherstellen", "Restore defaults")
	standard.tooltip_text = Loc.pick("Setzt Audio, Anzeige und Spiel auf die Standardwerte. Hotkeys bleiben.",
		"Resets audio, display and game to their defaults. Hotkeys stay.")
	standard.pressed.connect(func() -> void:
		Settings.standard_wiederherstellen()
		Sfx.play(&"bestaetigen")
		_refresh())
	b.kopf_info.add_child(standard)
	# Credits & Lizenzen — für den öffentlichen Release Pflicht (Godot MIT).
	var credits := Button.new()
	credits.text = Loc.pick("Credits & Lizenzen", "Credits & licenses")
	credits.pressed.connect(_show_credits)
	b.kopf_info.add_child(credits)
	_refresh()


func _refresh() -> void:
	_rebinding_action = &""
	_keybind_buttons.clear()
	for id in _tab_knoepfe:
		UiTheme.als_aktiv(_tab_knoepfe[id], id == _tab)
	for kind in _inhalt.get_children():
		_inhalt.remove_child(kind)
		kind.queue_free()
	match _tab:
		&"audio":
			_baue_audio()
		&"anzeige":
			_baue_anzeige()
		&"spiel":
			_baue_spiel()
		_:
			_baue_steuerung()
	UiTheme.focus_first_button(self)


# --- Tabs ---------------------------------------------------------------------------

func _baue_audio() -> void:
	_inhalt.add_child(Bildschirm.ueberschrift(Loc.pick("Lautstärke", "Volume")))
	_regler(Loc.pick("Gesamt", "Master"), Settings.master_volume, func(wert: float) -> void:
		Settings.master_volume = wert
		Settings.apply_volume(), &"ui_klick")
	_regler(Loc.pick("Musik", "Music"), Settings.music_volume, func(wert: float) -> void:
		Settings.music_volume = wert
		Settings.apply_music_volume(), &"")
	_regler(Loc.pick("Effekte", "Effects"), Settings.sfx_volume, func(wert: float) -> void:
		Settings.sfx_volume = wert
		Settings.apply_sfx_volume(), &"treffer")
	_schalter(Loc.pick("Stumm im Hintergrund", "Mute in background"),
		Loc.pick("Kein Ton, solange das Spielfenster nicht im Vordergrund ist.",
			"No sound while the game window is not in focus."),
		Settings.hintergrund_stumm, func(an: bool) -> void:
			Settings.hintergrund_stumm = an
			Settings.apply_volume())


func _baue_anzeige() -> void:
	_inhalt.add_child(Bildschirm.ueberschrift(Loc.pick("Anzeige", "Display")))
	var mode_select := OptionButton.new()
	mode_select.add_item(Loc.pick("Fenster", "Windowed"))
	mode_select.add_item(Loc.pick("Randloses Vollbild", "Borderless fullscreen"))
	mode_select.add_item(Loc.pick("Exklusives Vollbild", "Exclusive fullscreen"))
	mode_select.select(int(Settings.window_mode))
	mode_select.item_selected.connect(func(index: int) -> void:
		Settings.window_mode = index as Settings.WindowMode
		Settings.apply_window()
		Settings.save_settings()
		_resolution_select.disabled = index != Settings.WindowMode.WINDOWED)
	_zeile(Loc.pick("Fenstermodus", "Window mode"), mode_select)

	_resolution_select = OptionButton.new()
	for res in Settings.RESOLUTIONS:
		_resolution_select.add_item("%d × %d" % [res.x, res.y])
	_resolution_select.select(maxi(0, Settings.RESOLUTIONS.find(Settings.resolution)))
	_resolution_select.disabled = Settings.window_mode != Settings.WindowMode.WINDOWED
	_resolution_select.item_selected.connect(func(index: int) -> void:
		Settings.resolution = Settings.RESOLUTIONS[index]
		Settings.apply_window()
		Settings.save_settings())
	_zeile(Loc.pick("Auflösung (Fenster)", "Resolution (windowed)"), _resolution_select)

	var groesse := OptionButton.new()
	var namen := [Loc.pick("Normal", "Normal"), Loc.pick("Groß", "Large"), Loc.pick("Sehr groß", "Very large")]
	for i in Settings.UI_GROESSEN.size():
		groesse.add_item("%s (%d %%)" % [namen[i], roundi(Settings.UI_GROESSEN[i] * 100.0)])
	groesse.select(maxi(0, Settings.UI_GROESSEN.find(Settings.ui_groesse)))
	groesse.tooltip_text = Loc.pick("Schrift, Fenster und Knöpfe.", "Text, windows and buttons.")
	groesse.item_selected.connect(func(index: int) -> void:
		Settings.ui_groesse = Settings.UI_GROESSEN[index]
		Settings.apply_groesse()
		Settings.save_settings())
	_zeile(Loc.pick("Größe der Oberfläche", "Interface size"), groesse)

	var hell := OptionButton.new()
	for eintrag in [Loc.pick("Dunkler", "Darker"), Loc.pick("Normal", "Normal"), Loc.pick("Heller", "Brighter")]:
		hell.add_item(eintrag)
	hell.select(clampi(Settings.helligkeit, 0, Settings.HELLIGKEITEN.size() - 1))
	hell.tooltip_text = Loc.pick("Belichtung von Dungeon, Stadt und Menü-Hintergrund. Wirkt beim nächsten Betreten.",
		"Exposure of dungeon, town and menu backdrop. Applies the next time you enter.")
	hell.item_selected.connect(func(index: int) -> void:
		Settings.helligkeit = index
		Settings.save_settings())
	_zeile(Loc.pick("Helligkeit der Spielwelt", "World brightness"), hell)

	_schalter(Loc.pick("VSync", "VSync"),
		Loc.pick("Bildaufbau im Takt des Monitors.", "Frames are synced to the monitor refresh."),
		Settings.vsync, func(an: bool) -> void:
			Settings.vsync = an
			Settings.apply_anzeige())

	var fps := OptionButton.new()
	for grenze in Settings.FPS_GRENZEN:
		fps.add_item(Loc.pick("Unbegrenzt", "Unlimited") if grenze == 0 else "%d FPS" % grenze)
	fps.select(maxi(0, Settings.FPS_GRENZEN.find(Settings.fps_limit)))
	fps.item_selected.connect(func(index: int) -> void:
		Settings.fps_limit = Settings.FPS_GRENZEN[index]
		Settings.apply_anzeige()
		Settings.save_settings())
	_zeile(Loc.pick("Bildrate-Grenze", "Frame rate limit"), fps)

	var embed_hint := Label.new()
	embed_hint.text = Loc.pick("Im eingebetteten Editor-Fenster wirken Fenstermodus und Auflösung nicht.",
		"Window mode and resolution have no effect in the embedded editor window.")
	embed_hint.modulate = UiTheme.BLASS
	embed_hint.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	embed_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inhalt.add_child(embed_hint)


func _baue_spiel() -> void:
	_inhalt.add_child(Bildschirm.ueberschrift(Loc.pick("Spiel", "Game")))
	var language_button := Button.new()
	language_button.text = Loc.language_name()
	language_button.pressed.connect(func() -> void:
		GameState.sprache_wechseln()
		Blende.neu_laden(Blende.Art.MENUE))
	_zeile("Sprache / Language", language_button)

	var tempo := OptionButton.new()
	for faktor in Settings.KAMPF_TEMPI:
		tempo.add_item((Loc.zahl(faktor, 1) + "×").replace(",0×", "×").replace(".0×", "×"))
	tempo.select(maxi(0, Settings.KAMPF_TEMPI.find(Settings.kampf_tempo)))
	tempo.tooltip_text = Loc.pick("Geschwindigkeit der Animationen im Kampf.",
		"Speed of the animations in battle.")
	tempo.item_selected.connect(func(index: int) -> void:
		Settings.kampf_tempo = Settings.KAMPF_TEMPI[index]
		Settings.save_settings())
	_zeile(Loc.pick("Kampftempo", "Battle speed"), tempo)

	_schalter(Loc.pick("Bildschirmwackeln", "Screen shake"),
		Loc.pick("Kamerastoß bei kritischen Treffern und Boss-Angriffen, Taumeln getroffener Gegner und Schütteln der Helden-Karten.",
			"Camera shake on critical hits and boss attacks, staggering of enemies that are hit and shaking of the hero cards."),
		Settings.bildschirm_wackeln, func(an: bool) -> void:
			Settings.bildschirm_wackeln = an)

	_schalter(Loc.pick("Fensterbewegung", "Window animation"),
		Loc.pick("Fenster und Tafeln ploppen beim Öffnen auf und schrumpfen beim Schließen. Aus: sie sind sofort da und sofort weg.",
			"Windows and panels pop up when opened and shrink away when closed. Off: they appear and vanish at once."),
		Settings.fensterbewegung, func(an: bool) -> void:
			Settings.fensterbewegung = an)

	_schalter(Loc.pick("Zeiger merken", "Remember cursor"),
		Loc.pick("Im Kampf sind je Held der letzte Befehl, der letzte Skill, das letzte Item und das letzte Ziel vorgewählt.",
			"In battle, each hero's last command, last skill, last item and last target are preselected."),
		Settings.zeiger_merken, func(an: bool) -> void:
			Settings.zeiger_merken = an)


func _baue_steuerung() -> void:
	_inhalt.add_child(Bildschirm.ueberschrift(Loc.pick("Hotkeys (klicken, dann Taste drücken)",
		"Hotkeys (click, then press a key)")))
	for action in Settings.ACTIONS:
		var button := Button.new()
		button.text = Settings.key_name(action)
		button.pressed.connect(_begin_rebind.bind(action))
		_zeile(Settings.action_label(action), button)
		_keybind_buttons[action] = button
	var reset := Button.new()
	reset.text = Loc.pick("Hotkeys zurücksetzen", "Reset hotkeys")
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(func() -> void:
		Settings.reset_keybinds()
		_refresh_keybind_buttons())
	_inhalt.add_child(reset)


# --- Bausteine ------------------------------------------------------------------------

## Zeile: Beschriftung links, Bedienelement rechts.
func _zeile(text: String, element: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_inhalt.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(260, 0)
	row.add_child(label)
	element.custom_minimum_size = Vector2(maxf(element.custom_minimum_size.x, 260), 36)
	row.add_child(element)
	return row


## Lautstärke-Regler 0–100 % mit Prozentanzeige; `probe` klingt nach dem Ziehen.
func _regler(text: String, wert: float, setzen: Callable, probe: StringName) -> void:
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = roundf(wert * 100)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := _zeile(text, slider)
	var prozent := Label.new()
	prozent.text = "%d %%" % int(slider.value)
	prozent.custom_minimum_size = Vector2(60, 0)
	row.add_child(prozent)
	# Wirkt sofort; gespeichert wird beim Loslassen (bzw. bei Tastatur/Mausrad
	# sofort) — nicht dutzendfach pro Ziehen.
	slider.drag_started.connect(func() -> void: slider.set_meta(&"zieht", true))
	slider.value_changed.connect(func(v: float) -> void:
		prozent.text = "%d %%" % int(v)
		setzen.call(v / 100.0)
		if not slider.get_meta(&"zieht", false):
			Settings.save_settings())
	slider.drag_ended.connect(func(_changed: bool) -> void:
		slider.set_meta(&"zieht", false)
		Settings.save_settings()
		if probe != &"":
			Sfx.play(probe))


## An/Aus-Schalter mit Erklärung darunter.
func _schalter(text: String, erklaerung: String, wert: bool, setzen: Callable) -> void:
	var knopf := CheckButton.new()
	knopf.button_pressed = wert
	knopf.text = Loc.pick("An", "On") if wert else Loc.pick("Aus", "Off")
	knopf.toggled.connect(func(an: bool) -> void:
		knopf.text = Loc.pick("An", "On") if an else Loc.pick("Aus", "Off")
		setzen.call(an)
		Settings.save_settings())
	_zeile(text, knopf)
	var hinweis := Label.new()
	hinweis.text = erklaerung
	hinweis.modulate = UiTheme.BLASS
	hinweis.add_theme_font_size_override("font_size", 12)
	hinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inhalt.add_child(hinweis)


## Vollflächiges Credits-Overlay: Wer hat's gemacht, welche Bausteine
## stecken drin — samt den Komponenten der Engine mit Urhebern und Lizenztexten,
## die deren Lizenzen im ausgelieferten Spiel zugänglich verlangen.
func _show_credits() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 80
	add_child(layer)
	# Merksatz: Anker VOR dem Einhängen setzen.
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.KERBE, 0.75)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var root := VBoxContainer.new()
	root.theme = UiTheme.get_theme()
	root.add_theme_constant_override("separation", 10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 80
	root.offset_right = -80
	root.offset_top = 30
	root.offset_bottom = -30
	layer.add_child(root)

	var head := Label.new()
	head.text = Loc.pick("Credits & Lizenzen", "Credits & licenses")
	head.add_theme_font_size_override("font_size", 28)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(head)

	# Nur Text: die Fläche selbst ist per W/S scrollbar (Fokus von „Schließen“ mit W).
	var scroll := Bildschirm.TastenScroll.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	# Eine Textfläche je Abschnitt statt einer einzigen für rund 90 000 Zeichen:
	# Was außerhalb des Bildes liegt, wird dann gar nicht erst gezeichnet.
	var spalte := VBoxContainer.new()
	spalte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spalte.add_theme_constant_override("separation", 18)
	scroll.add_child(spalte)
	for abschnitt in _credits_abschnitte():
		var text := RichTextLabel.new()
		text.fit_content = true
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Erst einhängen, dann füllen: Andersherum wird der Text beim Einhängen
		# ein zweites Mal gesetzt (gemessen fast die doppelte Aufbauzeit).
		spalte.add_child(text)
		text.text = abschnitt

	var close := Button.new()
	close.text = Loc.pick("Schließen", "Close")
	close.custom_minimum_size = Vector2(240, 44)
	var freigeben := UiTheme.fokus_einsperren(root)
	close.pressed.connect(func() -> void:
		freigeben.call()
		Bewegung.zu(layer))
	root.add_child(close)
	close.grab_focus()
	Bewegung.ebene_auf(layer)


static func _credits_text() -> String:
	return "\n\n".join(_credits_abschnitte())


## Die Credits in Abschnitten: Kopfzeile, je einer pro Überschrift, danach je
## einer pro Lizenztext der Engine-Komponenten.
static func _credits_abschnitte() -> Array[String]:
	var kopf := "MAPBOUND DEPTHS"
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	if not version.is_empty():
		kopf += "  ·  Version " + version
	var abschnitte: Array[String] = [
		kopf + Loc.pick("  ·  ein Spiel von Lutz", "  ·  a game by Lutz"),
		"\n".join([
			Loc.pick("— Grafik —", "— Art —"),
			Loc.pick("Figuren, Gegner und Kulissen entstehen im Code: 3D aus Grundformen (Eigenwerk).",
				"Characters, enemies and scenery are built in code: 3D from basic shapes (original work)."),
			Loc.pick("Im Spielpaket liegen außerdem die Kacheln „Tiny Dungeon“ von Kenney (kenney.nl) — Creative Commons Zero (CC0). Danke, Kenney!",
				"The game package also contains the \"Tiny Dungeon\" tiles by Kenney (kenney.nl) — Creative Commons Zero (CC0). Thanks, Kenney!"),
		]),
		"\n".join([
			Loc.pick("— Klang —", "— Audio —"),
			Loc.pick("Alle Soundeffekte und Musik werden prozedural im Spiel erzeugt.",
				"All sound effects and music are generated procedurally in-game."),
		]),
		"\n".join([
			Loc.pick("— Schrift —", "— Font —"),
			Loc.pick("Open Sans, die Standardschrift der Godot Engine — © 2020 The Open Sans Project Authors, SIL Open Font License 1.1 (OFL-1.1). Der Lizenztext steht unten.",
				"Open Sans, the default font of Godot Engine — © 2020 The Open Sans Project Authors, SIL Open Font License 1.1 (OFL-1.1). The license text is below."),
		]),
		"\n".join([
			"— Engine —",
			Loc.pick("Erstellt mit Godot Engine (godotengine.org), Version %s. Lizenz: MIT (in der Liste unten „Expat“).",
				"Made with Godot Engine (godotengine.org), version %s. License: MIT (listed below as \"Expat\").")
				% Engine.get_version_info()["string"],
			"",
			Engine.get_license_text().strip_edges(false, true),
		]),
	]
	abschnitte.append_array(_engine_bestandteile())
	return abschnitte


## Komponentenliste der Engine (Name, Lizenz, Urheber) und danach der Wortlaut
## jeder dabei genannten Lizenz. Beides liefert die Engine selbst, damit die
## Angaben zur ausgelieferten Engine-Version passen.
static func _engine_bestandteile() -> Array[String]:
	var zeilen: Array[String] = [
		Loc.pick("— Bestandteile der Engine —", "— Engine components —"),
		Loc.pick("Die Godot Engine enthält Komponenten Dritter. Die Liste stammt aus der Engine und nennt alle, auch solche für andere Plattformen: Name, Lizenz, darunter die Urheber.",
			"Godot Engine contains third-party components. The list comes from the engine and names all of them, including those for other platforms: name, license, and the copyright holders below."),
		# Diesen Satz verlangt die FreeType-Lizenz ausdrücklich.
		Loc.pick("Die Software beruht in Teilen auf der Arbeit des FreeType-Teams (www.freetype.org).",
			"This software is based in part on the work of the FreeType Team (www.freetype.org)."),
		"",
	]
	var genannt := {}
	for komponente: Dictionary in Engine.get_copyright_info():
		var lizenzen: Array[String] = []
		var urheber: Array[String] = []
		for teil: Dictionary in komponente["parts"]:
			var lizenz := str(teil["license"])
			if not lizenzen.has(lizenz):
				lizenzen.append(lizenz)
			# „Expat and Zlib“, „Unlicense or MIT-0“: jede einzelne zählt.
			for kuerzel in lizenz.replace(" and ", "|").replace(" or ", "|").split("|", false):
				genannt[kuerzel] = true
			for zeile: String in teil["copyright"]:
				if not urheber.has(zeile):
					urheber.append(zeile)
		zeilen.append("%s — %s" % [komponente["name"], ", ".join(lizenzen)])
		for zeile in urheber:
			zeilen.append("    © " + zeile)
	var abschnitte: Array[String] = [
		"\n".join(zeilen),
		"\n".join([
			Loc.pick("— Lizenztexte —", "— License texts —"),
			Loc.pick("Wortlaut der oben genannten Lizenzen.", "Full text of the licenses named above."),
		]),
	]
	var texte := Engine.get_license_info()
	for kuerzel: String in texte:
		if genannt.has(kuerzel):
			abschnitte.append("— %s —\n\n%s" % [kuerzel, str(texte[kuerzel]).strip_edges(false, true)])
	return abschnitte


func _begin_rebind(action: StringName) -> void:
	_rebinding_action = action
	_keybind_buttons[action].text = Loc.pick("Taste drücken …", "Press a key …")


## Wartet eine Neubelegung, fängt _input JEDE Taste vor der GUI ab — auch
## Pfeile/WASD, E, Enter und Leertaste (die sonst Fokus bzw. Knopf bedienten
## und die Belegung hängen ließen, Prüfung 2026-11-09).
func _input(event: InputEvent) -> void:
	if _rebinding_action == &"" or not (event is InputEventKey and event.pressed) or event.is_echo():
		return
	var key_event := event as InputEventKey
	if key_event.physical_keycode == KEY_ESCAPE:
		# Esc bricht die Neubelegung ab (und bleibt selbst unbelegbar).
		_keybind_buttons[_rebinding_action].text = Settings.key_name(_rebinding_action)
	else:
		Settings.rebind(_rebinding_action, key_event.physical_keycode)
		_refresh_keybind_buttons()  # ein getauschter Konflikt ändert zwei Knöpfe
		Sfx.play(&"bestaetigen")
	_rebinding_action = &""
	get_viewport().set_input_as_handled()


func _refresh_keybind_buttons() -> void:
	for action in _keybind_buttons:
		_keybind_buttons[action].text = Settings.key_name(action)
