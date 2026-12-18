extends Control
## Titelbildschirm (Startszene): Fortsetzen, Neues Spiel, Spielstände, Co-op,
## Optionen, Beenden und der Sprachschalter — Holztafel-Spalte links wie im
## Hub, rechts das Lagerfeuer-Diorama. Der Spielstand des aktiven Slots ist zu
## diesem Zeitpunkt schon geladen (GameState._ready); „Fortsetzen“ führt über
## die Weiche (scenes/main.tscn) in die Stadt — oder zurück in den Dungeon,
## wenn das Spiel dort beendet wurde.

const SPALTE_BREITE := 470
const SCHRIFTZUG_GROESSE := 52
const KULISSE_VERSATZ := -1.75
## Ist das Bild niedriger (Oberfläche sehr groß gestellt), rückt die Tafel
## zusammen.
const NIEDRIG := 600.0

const HUB_SCENE := "res://scenes/main.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"
const OPTIONS_SCENE := "res://scenes/hub/options.tscn"
const COOP_SCENE := "res://scenes/hub/coop.tscn"
const SAVES_SCENE := "res://scenes/hub/saves.tscn"
## Ziel des Knopfs „Rückmeldung geben“ (öffnet den Browser).
const FEEDBACK_URL := "https://github.com/Edrick18/infinit_dungeon/issues"

## Beschriftung des Sprachschalters: in beiden Sprachen gleich, damit ihn auch
## findet, wer die gerade gezeigte Sprache nicht liest.
const SPRACHEN := "Deutsch / English"

var _spalte: Control
var _sprach_knopf: Button


func _ready() -> void:
	theme = UiTheme.get_theme()
	Music.play(&"menu")
	add_child(UiTheme.make_background(&"lager", false, KULISSE_VERSATZ))
	_spalte_bauen()

	# Fußzeile wie im Hub: Version unten links.
	var version := Label.new()
	version.text = "v" + str(ProjectSettings.get_setting("application/config/version", "dev"))
	version.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
	version.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.5))
	version.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)  # vor add_child
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	version.offset_left = Bildschirm.RAND
	version.offset_top = -Bildschirm.RAND
	version.offset_bottom = -Bildschirm.RAND
	add_child(version)

	UiTheme.focus_first_button(self)
	_lade_hinweis_zeigen()


## Die Tafel mit allen Knöpfen. Eigene Funktion, weil der Sprachschalter sie
## in der neuen Sprache noch einmal baut.
func _spalte_bauen() -> void:
	var spalte := CenterContainer.new()
	spalte.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	spalte.offset_left = Bildschirm.RAND * 2
	spalte.offset_right = Bildschirm.RAND * 2 + SPALTE_BREITE
	spalte.offset_top = Bildschirm.RAND
	spalte.offset_bottom = -Bildschirm.RAND
	add_child(spalte)
	_spalte = spalte

	var box := VBoxContainer.new()
	# Mit Fortsetzen, Co-op, Sprachschalter und einer umgebrochenen Slot-Zeile
	# muss die Tafel bei 720 Pixeln Höhe über der Versionszeile enden.
	box.add_theme_constant_override("separation", 8 if _niedrig() else 14)
	box.custom_minimum_size = Vector2(SPALTE_BREITE - 2 * Bildschirm.RAND, 0)
	spalte.add_child(Bildschirm.tafel(box, Bildschirm.RAND))
	Bewegung.auf(spalte, Bewegung.VON_TAFEL)

	# Schriftzug in der Kopfzone der Tafel (Holzleiste mit Messingfaden), mit
	# tiefem Schatten unter der Kontur: Er steht plastisch vor dem Holz.
	var title := Bildschirm.fenster_titel("Mapbound Depths")
	title.add_theme_font_size_override("font_size", 42 if _niedrig() else SCHRIFTZUG_GROESSE)
	title.add_theme_color_override("font_shadow_color", Color(UiTheme.KERBE, 0.85))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 5)
	title.add_theme_constant_override("shadow_outline_size", 10)
	box.add_child(title)
	# Luft zwischen Kopfzone und erstem Knopf (dessen Fokusschein).
	var luft := Control.new()
	luft.custom_minimum_size.y = 4
	box.add_child(luft)

	# Fortsetzen nur mit vorhandenem Helden — sonst wartet im Hub erst die
	# Heldenerstellung, und das ist „Neues Spiel“.
	if hat_spielstand():
		var weiter := _knopf(box, Loc.pick("Fortsetzen", "Continue"))
		weiter.pressed.connect(func() -> void: _wechseln(HUB_SCENE))
		var info := Label.new()
		info.text = _slot_zeile()
		info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		info.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.6))
		box.add_child(info)

	var neu := _knopf(box, Loc.pick("Neues Spiel", "New game"))
	neu.pressed.connect(func() -> void: _wechseln(neues_spiel_ziel(), true))
	var staende := _knopf(box, Loc.pick("Spielstände", "Save games"))
	staende.pressed.connect(func() -> void: _wechseln(SAVES_SCENE, true))
	# Co-op braucht eine Party (die Co-op-Szene kehrt in den Hub zurück).
	if hat_spielstand():
		var coop := _knopf(box, Loc.pick("Co-op", "Co-op"))
		coop.pressed.connect(func() -> void: _wechseln(COOP_SCENE))
	var optionen := _knopf(box, Loc.pick("Optionen", "Options"))
	optionen.pressed.connect(func() -> void: _wechseln(OPTIONS_SCENE, true))
	var beenden := _knopf(box, Loc.pick("Beenden", "Quit"))
	beenden.pressed.connect(_beenden)

	# Sprachschalter: klein und zuletzt, damit der Startfokus auf dem ersten
	# Menüknopf bleibt. Verzögert verbunden — der Knopf verschwindet beim
	# Umschalten samt seiner Spalte.
	_sprach_knopf = Button.new()
	_sprach_knopf.text = SPRACHEN
	_sprach_knopf.custom_minimum_size = Vector2(200, 32)
	_sprach_knopf.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sprach_knopf.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_UNTER)
	_sprach_knopf.pressed.connect(_sprache_wechseln, CONNECT_DEFERRED)
	# Sprachschalter und Rückmeldung teilen sich eine Zeile: Eine eigene Zeile
	# schob die Tafel mit vier Helden über die Versionszeile.
	var fuss := HBoxContainer.new()
	fuss.alignment = BoxContainer.ALIGNMENT_CENTER
	fuss.add_theme_constant_override("separation", 12)
	box.add_child(fuss)
	fuss.add_child(_sprach_knopf)
	# Rückmeldung: öffnet die GitHub-Issues im Browser (Lutz 2026-12-09).
	var feedback := Button.new()
	feedback.text = Loc.pick("Rückmeldung geben", "Give feedback")
	feedback.tooltip_text = Loc.pick("Öffnet die GitHub-Issues des Spiels im Browser.",
		"Opens the game's GitHub issues in the browser.")
	feedback.custom_minimum_size = Vector2(200, 32)
	feedback.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	feedback.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_UNTER)
	feedback.pressed.connect(func() -> void: OS.shell_open(FEEDBACK_URL))
	fuss.add_child(feedback)


func _niedrig() -> bool:
	return get_viewport_rect().size.y < NIEDRIG


## Sprache umschalten: gilt sofort (die Spalte entsteht neu beschriftet) und
## steht danach in den Einstellungen. Der Fokus bleibt auf dem Schalter.
func _sprache_wechseln() -> void:
	GameState.sprache_wechseln()
	var platz := _spalte.get_index()
	remove_child(_spalte)
	_spalte.queue_free()
	_spalte_bauen()
	move_child(_spalte, platz)
	_sprach_knopf.grab_focus()


## Gibt es im aktiven Slot ein spielbares Spiel (mindestens einen Helden)?
static func hat_spielstand() -> bool:
	return not GameState.party.is_empty()


## „Neues Spiel“: Ist der aktive Slot noch leer (und lesbar), beginnt die
## Heldenerstellung direkt im Hub; sonst wird unter „Spielstände“ ein freier
## Slot gewählt — ein bestehendes Spiel wird nie stillschweigend ersetzt.
static func neues_spiel_ziel() -> String:
	if GameState.party.is_empty() and not GameState.slot_gesperrt:
		return HUB_SCENE
	return SAVES_SCENE


func _slot_zeile() -> String:
	var namen: Array[String] = []
	for member in GameState.party:
		namen.append(member.display_name)
	return Loc.pick("Slot %d: %s", "Slot %d: %s") % [SaveManager.active_slot, ", ".join(namen)]


## Szene wechseln; Spielstände und Optionen kehren hierher zurück.
func _wechseln(pfad: String, zurueck_zum_titel := false) -> void:
	GameState.ui_return_scene = TITLE_SCENE if zurueck_zum_titel and pfad != HUB_SCENE else ""
	# Ins Spiel (Stadt) etwas länger, Spielstände und Optionen kurz wie jedes Menü.
	Blende.zu(pfad, Blende.Art.ORT if pfad == HUB_SCENE else Blende.Art.MENUE)


## Spiel beenden: speichert vorher wie der Fenster-X (Co-op-Gast nie).
func _beenden() -> void:
	if hat_spielstand() and not Net.is_guest() and not GameState.coop_guest_run:
		GameState.save_game()
	if Net.is_online():
		Net.stop()
	get_tree().quit()


## Meldung vom Laden (Sicherung geladen / Datei unlesbar), einmal anzeigen.
func _lade_hinweis_zeigen() -> void:
	var text := GameState.lade_hinweis_text()
	if text.is_empty():
		return
	GameState.lade_hinweis = {}
	UiTheme.show_hint(self, Loc.pick("Spielstand", "Save game"), text)


func _knopf(box: VBoxContainer, label: String) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(340, 40 if _niedrig() else 50)
	button.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MENUE)
	box.add_child(button)
	return button
