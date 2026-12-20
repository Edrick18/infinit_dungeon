extends Node
## Autoload "Settings": Geräte-Einstellungen — Lautstärken (Gesamt, Musik,
## Effekte), Anzeige (Fenstermodus, Auflösung, VSync, FPS-Grenze), Spiel
## (Kampftempo, Bildschirmwackeln, Zeiger merken) und frei belegbare Hotkeys. Liegt bewusst NICHT im Spielstand,
## sondern in einer eigenen Datei (user://settings.json).

const SETTINGS_PATH := "user://settings.json"
## Datei, in die save_settings schreibt. Selbsttests, die Knöpfe mit
## Speicherwirkung drücken, stellen sie auf einen eigenen Pfad.
var speicher_pfad := SETTINGS_PATH

## Frei belegbare Aktionen: id » {Anzeigename DE/EN, Standard-Taste}.
const ACTIONS := {
	&"move_up": {"de": "Nach oben", "en": "Move up", "key": KEY_W},
	&"move_down": {"de": "Nach unten", "en": "Move down", "key": KEY_S},
	&"move_left": {"de": "Nach links", "en": "Move left", "key": KEY_A},
	&"move_right": {"de": "Nach rechts", "en": "Move right", "key": KEY_D},
	&"interact": {"de": "Interagieren (Opferstein …)", "en": "Interact (sacrifice stone …)",
		"key": KEY_E},
	&"open_inventory": {"de": "Inventar öffnen", "en": "Open inventory", "key": KEY_I},
	&"open_workshop": {"de": "Skill-Werkstatt öffnen", "en": "Open skill workshop", "key": KEY_K},
	&"open_feld": {"de": "Tränke & Zauber im Dungeon", "en": "Potions & spells in the dungeon",
		"key": KEY_Q},
}

## Ausweichtasten für Aktionen, die es beim Speichern noch nicht gab.
const AUSWEICH_TASTEN: Array[int] = [KEY_Q, KEY_R, KEY_F, KEY_T, KEY_G, KEY_H]

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1600, 900),
	Vector2i(1920, 1080), Vector2i(2560, 1440),
]

## Fenstermodi: 0 = Fenster, 1 = randloses Vollbild, 2 = exklusives Vollbild.
enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN }

## Kampftempo-Stufen (Faktor auf Engine.time_scale während eines Kampfes).
const KAMPF_TEMPI: Array[float] = [1.0, 1.5, 2.0, 3.0]
## FPS-Grenzen; 0 = unbegrenzt.
const FPS_GRENZEN: Array[int] = [30, 60, 120, 144, 0]
## Größe der Oberfläche: Faktor auf alles Flache (Schrift, Fenster, Knöpfe);
## die 3D-Welt bleibt unberührt.
const UI_GROESSEN: Array[float] = [1.0, 1.15, 1.3]
## Helligkeit von Dungeon, Stadt und Menü-Kulisse: Faktor auf die Belichtung (Dunkler,
## Normal, Heller). Der Index steht in den Einstellungen, Normal = 1.
const HELLIGKEITEN: Array[float] = [0.8, 1.0, 1.35]

const STANDARD := {
	"master_volume": 0.8, "music_volume": 0.7, "sfx_volume": 0.8,
	"window_mode": 0, "resolution": [1280, 720], "vsync": true, "fps_limit": 0,
	"kampf_tempo": 1.0, "bildschirm_wackeln": true, "hintergrund_stumm": false,
	"zeiger_merken": true, "ui_groesse": 1.0, "helligkeit": 1, "fensterbewegung": true,
}

var master_volume := 0.8          ## 0.0 – 1.0
var music_volume := 0.7           ## 0.0 - 1.0 (eigener Musik-Bus)
var sfx_volume := 0.8             ## 0.0 - 1.0 (eigener Effekte-Bus)
var window_mode: WindowMode = WindowMode.WINDOWED
var resolution := Vector2i(1280, 720)
var vsync := true
var fps_limit := 0                ## 0 = unbegrenzt
var ui_groesse := 1.0             ## einer aus UI_GROESSEN
var helligkeit := 1               ## Index in HELLIGKEITEN (1 = Normal)
var fensterbewegung := true       ## Fenster und Tafeln ploppen auf und schrumpfen weg (Bewegung)
## Auto-Verkauf von Beute (BeuteFilter): bleibt beim „Standard wiederherstellen“ erhalten.
var beute_filter: Dictionary = BeuteFilter.standard()
var kampf_tempo := 1.0            ## einer aus KAMPF_TEMPI
var bildschirm_wackeln := true    ## Kamerastoß bei kritischen Treffern
var hintergrund_stumm := false    ## stumm, solange das Fenster keinen Fokus hat
## Kampfmenüs starten auf der letzten Wahl des Helden (Befehl, Skill, Ziel).
var zeiger_merken := true
var keybinds: Dictionary = {}     ## Aktion » Keycode (int)
## Sprache ("de"/"en"; "" = noch nie selbst gewählt » es gilt der Spielstand,
## ohne Spielstand die Systemsprache — Loc.sprache_waehlen).
var language := ""
## Aktiver Spielstand-Slot (1..SaveManager.SLOT_COUNT) — liegt bewusst in
## den Einstellungen, nicht im Spielstand selbst.
var save_slot := 1


func _ready() -> void:
	# Standard-Belegung, dann gespeicherte Werte drüber.
	for action in ACTIONS:
		keybinds[action] = ACTIONS[action]["key"]
	load_settings()
	# WICHTIG: läuft vor GameState._ready (Autoload-Reihenfolge), damit der
	# richtige Slot geladen wird.
	SaveManager.active_slot = save_slot
	apply_all()


func apply_all() -> void:
	apply_volume()
	apply_music_volume()
	apply_sfx_volume()
	apply_window()
	apply_anzeige()
	apply_groesse()
	apply_keybinds()


func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(clampf(master_volume, 0.0001, 1.0)))
	AudioServer.set_bus_mute(0, master_volume <= 0.001 or _im_hintergrund())


## Effekte-Bus regeln — entsteht im Sfx-Autoload, daher null-tolerant.
func apply_sfx_volume() -> void:
	var idx := AudioServer.get_bus_index("Effekte")
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(sfx_volume, 0.0001, 1.0)))
	AudioServer.set_bus_mute(idx, sfx_volume <= 0.001)


## VSync und FPS-Grenze.
func apply_anzeige() -> void:
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = fps_limit


## Belichtungsfaktor für Dungeon, Stadt und Menü-Kulisse (Daemmerung).
func helligkeit_faktor() -> float:
	return HELLIGKEITEN[clampi(helligkeit, 0, HELLIGKEITEN.size() - 1)]


## Größe der Oberfläche anwenden (`fenster`: Standard ist das Spielfenster).
func apply_groesse(fenster: Window = null) -> void:
	if fenster == null and is_inside_tree():
		fenster = get_tree().root
	if fenster != null:
		fenster.content_scale_factor = ui_groesse


## Kampftempo an/aus — die Kampfszenen rufen das beim Betreten (true) und
## Verlassen (false) auf. Außerhalb von Kämpfen läuft das Spiel immer 1×.
func kampf_tempo_anwenden(im_kampf: bool) -> void:
	Engine.time_scale = kampf_tempo if im_kampf else 1.0


var _fokus_weg := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_fokus_weg = true
		apply_volume()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_fokus_weg = false
		apply_volume()


func _im_hintergrund() -> bool:
	return hintergrund_stumm and _fokus_weg


## Alle Einstellungen außer Hotkeys, Spielstand-Slot und Beute-Filter zurück auf Standard.
func standard_wiederherstellen(speichern := true) -> void:
	var slot := save_slot
	var binds := keybinds.duplicate()
	var filter := beute_filter.duplicate(true)
	apply_dict(STANDARD)
	save_slot = slot
	keybinds = binds
	beute_filter = filter
	if speichern:
		apply_all()
		save_settings()


## Musik-Bus regeln — der Bus entsteht erst im Music-Autoload, daher
## null-tolerant (und von dort nach dem Anlegen einmal aufgerufen).
func apply_music_volume() -> void:
	var idx := AudioServer.get_bus_index("Musik")
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(music_volume, 0.0001, 1.0)))
	AudioServer.set_bus_mute(idx, music_volume <= 0.001)


func apply_window() -> void:
	match window_mode:
		WindowMode.WINDOWED:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			_fenster_einpassen()
		WindowMode.BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		WindowMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)


## Fenstermodus: gewählte Auflösung, aber nie größer als der nutzbare
## Bereich des Bildschirms (ohne Taskleiste, mit Titelleiste und Rahmen) —
## sonst lägen Titelleiste, Zurück-Knöpfe oder die Party-Leiste außerhalb
## (Layout-Pass 2026-11: 1920×1080 im Fenster auf einem 1080p-Monitor,
## 2560×1440 auf jedem kleineren). Zu groß » im Seitenverhältnis verkleinert;
## dann mittig in den nutzbaren Bereich. Die Einstellung selbst bleibt.
func _fenster_einpassen() -> void:
	var nutzbar := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	DisplayServer.window_set_size(resolution)
	if nutzbar.size.x <= 0 or nutzbar.size.y <= 0:
		return  # ohne Bildschirm (headless)
	var rahmen := (DisplayServer.window_get_size_with_decorations()
		- DisplayServer.window_get_size()).clamp(Vector2i.ZERO, Vector2i(64, 128))
	var ziel := fenster_rechteck(resolution, nutzbar, rahmen)
	if ziel.size != resolution:
		DisplayServer.window_set_size(ziel.size)
	# Was window_set_position genau meint (Inhalt oder Rahmen), misst der
	# Versatz nach dem ersten Setzen.
	DisplayServer.window_set_position(ziel.position)
	var versatz := DisplayServer.window_get_position_with_decorations() - ziel.position
	if versatz != Vector2i.ZERO:
		DisplayServer.window_set_position(ziel.position - versatz)


## Reine Rechnung (testbar): Inhaltsgröße und Lage der linken oberen Ecke
## MIT Rahmen. Passt die Auflösung samt Rahmen nicht in `nutzbar`, wird sie
## im Seitenverhältnis verkleinert; das ganze Fenster liegt mittig darin.
static func fenster_rechteck(aufloesung: Vector2i, nutzbar: Rect2i, rahmen: Vector2i) -> Rect2i:
	var groesse := aufloesung
	var platz := nutzbar.size - rahmen
	if groesse.x > platz.x or groesse.y > platz.y:
		var f := minf(float(platz.x) / groesse.x, float(platz.y) / groesse.y)
		groesse = Vector2i(floori(groesse.x * f), floori(groesse.y * f))
	var ecke := nutzbar.position + (nutzbar.size - (groesse + rahmen)) / 2
	return Rect2i(ecke, groesse)


## Bewegungs-Tasten spiegeln sich in die UI-Navigation (Menüs mit WASD
## bedienbar) — die Pfeiltasten bleiben zusätzlich immer aktiv.
const UI_MIRROR := {
	&"move_up": [&"ui_up", KEY_UP], &"move_down": [&"ui_down", KEY_DOWN],
	&"move_left": [&"ui_left", KEY_LEFT], &"move_right": [&"ui_right", KEY_RIGHT],
}


## Baut die InputMap aus den Hotkeys neu (Aktionen anlegen, Events ersetzen).
func apply_keybinds() -> void:
	for action in keybinds:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var event := InputEventKey.new()
		event.physical_keycode = keybinds[action]
		InputMap.action_add_event(action, event)
	for action in UI_MIRROR:
		var ui_action: StringName = UI_MIRROR[action][0]
		# Nur die Tasten ersetzen: Steuerkreuz und Stick (Godot-Standard der
		# ui_*-Aktionen) bleiben, sonst navigiert ein Gamepad keine Menüs mehr.
		for vorhanden in InputMap.action_get_events(ui_action):
			if vorhanden is InputEventKey:
				InputMap.action_erase_event(ui_action, vorhanden)
		var arrow := InputEventKey.new()
		arrow.physical_keycode = UI_MIRROR[action][1]
		InputMap.action_add_event(ui_action, arrow)
		var mirror := InputEventKey.new()
		mirror.physical_keycode = keybinds.get(action, UI_MIRROR[action][1])
		InputMap.action_add_event(ui_action, mirror)
	_accept_spiegeln()


## Für eigene Handler der ui_*-Richtungen (Punkte verteilen, Liste scrollen).
## Tasten wiederholen beim Halten über ihr Echo. Der Stick dagegen meldet
## jede kleine Bewegung jenseits der Totzone als „gedrückt“, und das oft
## mehrmals im selben Bild — er zählt deshalb nur mit dem einen Ereignis,
## das die Totzone verlässt.
static func richtung_gedrueckt(event: InputEvent, action: StringName) -> bool:
	if event is InputEventJoypadMotion:
		return Input.is_action_just_pressed_by_event(action, event)
	return event.is_action_pressed(action, true)


## Die Interagieren-Taste (Standard E) bestätigt zusätzlich in allen Menüs
## (ui_accept) — Enter und Leertaste bleiben.
var _accept_spiegel: InputEventKey


func _accept_spiegeln() -> void:
	if not InputMap.has_action(&"ui_accept"):
		return
	if _accept_spiegel != null:
		InputMap.action_erase_event(&"ui_accept", _accept_spiegel)
	_accept_spiegel = InputEventKey.new()
	_accept_spiegel.physical_keycode = keybinds.get(&"interact", KEY_E)
	InputMap.action_add_event(&"ui_accept", _accept_spiegel)


## Belegt `action` mit `keycode`. Hatte eine andere Aktion diese Taste, bekommt
## sie die bisherige Taste von `action` (Tausch statt Doppelbelegung).
func rebind(action: StringName, keycode: Key) -> void:
	belegung_tauschen(keybinds, action, keycode)
	apply_keybinds()
	save_settings()


## Eine Aktion, die in der gespeicherten Belegung noch fehlt (neu im Spiel),
## nimmt keiner selbst gewählten Belegung die Taste weg: Ist ihre Standard-Taste
## schon vergeben, bekommt sie die erste freie Ausweichtaste.
static func neue_tasten_ausweichen(binds: Dictionary, gespeichert: Dictionary) -> void:
	var bekannt := {}
	for name in gespeichert:
		bekannt[StringName(str(name))] = true
	for action in binds:
		if bekannt.has(action) or not _taste_vergeben(binds, action, int(binds[action])):
			continue
		for taste in AUSWEICH_TASTEN:
			if not _taste_vergeben(binds, action, taste):
				binds[action] = taste
				break


## Hat eine andere Aktion als `ausser` diese Taste?
static func _taste_vergeben(binds: Dictionary, ausser: StringName, taste: int) -> bool:
	for andere in binds:
		if andere != ausser and int(binds[andere]) == taste:
			return true
	return false


## Reine Belegungslogik: `action` bekommt `keycode`; eine andere Aktion mit
## derselben Taste bekommt die bisherige Taste von `action`.
static func belegung_tauschen(binds: Dictionary, action: StringName, keycode: int) -> void:
	var bisher: int = int(binds.get(action, KEY_NONE))
	for andere in binds:
		if andere != action and int(binds[andere]) == keycode:
			binds[andere] = bisher
	binds[action] = keycode


func action_label(action: StringName) -> String:
	var info: Dictionary = ACTIONS[action]
	return Loc.pick(info["de"], info["en"])


## Name der Taste im Tastaturlayout des Spielers (belegt werden physische
## Tasten — auf QWERTZ heißt die Taste dann „Z“, nicht „Y“).
func key_name(action: StringName) -> String:
	var physisch: Key = keybinds.get(action, KEY_NONE)
	if DisplayServer.get_name() == "headless":
		return OS.get_keycode_string(physisch)  # ohne Fenster kein Layout
	var logisch := DisplayServer.keyboard_get_keycode_from_physical(physisch)
	return OS.get_keycode_string(logisch if logisch != KEY_NONE else physisch)


func reset_keybinds() -> void:
	for action in ACTIONS:
		keybinds[action] = ACTIONS[action]["key"]
	apply_keybinds()
	save_settings()


# --- Persistenz -----------------------------------------------------------------

func to_dict() -> Dictionary:
	var binds := {}
	for action in keybinds:
		binds[String(action)] = keybinds[action]
	return {
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"window_mode": int(window_mode),
		"resolution": [resolution.x, resolution.y],
		"vsync": vsync,
		"fps_limit": fps_limit,
		"kampf_tempo": kampf_tempo,
		"bildschirm_wackeln": bildschirm_wackeln,
		"hintergrund_stumm": hintergrund_stumm,
		"zeiger_merken": zeiger_merken,
		"ui_groesse": ui_groesse,
		"helligkeit": helligkeit,
		"fensterbewegung": fensterbewegung,
		"beute_filter": beute_filter,
		"keybinds": binds,
		"save_slot": save_slot,
		"language": language,
	}


## Fenstergrößen außerhalb dieser Grenzen (von Hand bearbeitete Datei) gelten
## als ungültig.
const AUFLOESUNG_MIN := Vector2i(640, 360)
const AUFLOESUNG_MAX := Vector2i(7680, 4320)


## Zahl aus der Einstellungsdatei. Die Datei kann von Hand bearbeitet oder
## von einer anderen Version sein: Ein Wert mit falschem Typ wird einzeln
## durch den Standard ersetzt und bricht das Laden der übrigen nicht ab.
static func _zahl(data: Dictionary, schluessel: String, standard: float) -> float:
	var wert: Variant = data.get(schluessel)
	return float(wert) if wert is float or wert is int else standard


static func _schalter(data: Dictionary, schluessel: String, standard: bool) -> bool:
	var wert: Variant = data.get(schluessel)
	return bool(wert) if wert is bool or wert is float or wert is int else standard


static func _aufloesung(wert: Variant) -> Vector2i:
	var standard := Vector2i(STANDARD["resolution"][0], STANDARD["resolution"][1])
	if not (wert is Array) or wert.size() < 2:
		return standard
	for achse in 2:
		var teil: Variant = wert[achse]
		if not (teil is float or teil is int) or teil < AUFLOESUNG_MIN[achse] or teil > AUFLOESUNG_MAX[achse]:
			return standard
	return Vector2i(int(wert[0]), int(wert[1]))


func apply_dict(data: Dictionary) -> void:
	master_volume = clampf(_zahl(data, "master_volume", 0.8), 0.0, 1.0)
	music_volume = clampf(_zahl(data, "music_volume", 0.7), 0.0, 1.0)
	window_mode = clampi(int(_zahl(data, "window_mode", 0)), 0, 2) as WindowMode
	resolution = _aufloesung(data.get("resolution"))
	sfx_volume = clampf(_zahl(data, "sfx_volume", 0.8), 0.0, 1.0)
	vsync = _schalter(data, "vsync", true)
	fps_limit = int(_zahl(data, "fps_limit", 0))
	if not FPS_GRENZEN.has(fps_limit):
		fps_limit = 0
	kampf_tempo = _zahl(data, "kampf_tempo", 1.0)
	if not KAMPF_TEMPI.has(kampf_tempo):
		kampf_tempo = 1.0
	bildschirm_wackeln = _schalter(data, "bildschirm_wackeln", true)
	hintergrund_stumm = _schalter(data, "hintergrund_stumm", false)
	zeiger_merken = _schalter(data, "zeiger_merken", true)
	ui_groesse = _zahl(data, "ui_groesse", 1.0)
	if not UI_GROESSEN.has(ui_groesse):
		ui_groesse = 1.0
	fensterbewegung = _schalter(data, "fensterbewegung", true)
	beute_filter = BeuteFilter.normalisieren(data.get("beute_filter"))
	helligkeit = int(_zahl(data, "helligkeit", 1))
	if helligkeit < 0 or helligkeit >= HELLIGKEITEN.size():
		helligkeit = 1
	save_slot = clampi(int(_zahl(data, "save_slot", 1)), 1, SaveManager.SLOT_COUNT)
	var sprache: Variant = data.get("language")
	language = String(sprache) if sprache is String and sprache in ["de", "en"] else ""
	var belegung: Variant = data.get("keybinds")
	if belegung is Dictionary:
		for action_str in belegung:
			var action := StringName(str(action_str))
			var taste: Variant = belegung[action_str]
			# Erst zur ganzen Zahl: 0.5 ist größer 0, als Tastencode aber 0 (keine Taste).
			if ACTIONS.has(action) and (taste is float or taste is int) and int(taste) > 0:
				keybinds[action] = int(taste)
		neue_tasten_ausweichen(keybinds, belegung)


## Sicher schreiben (wie SaveManager.save): erst .tmp, prüfen, dann tauschen;
## die alte Datei bleibt als .bak. Vorher leerte WRITE die Datei sofort — ein
## Absturz dabei setzte u. a. den aktiven Spielstand-Slot auf 1 zurück.
func save_settings() -> bool:
	var tmp := speicher_pfad + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(to_dict(), "\t"))
	var fehler := file.get_error()
	file.close()
	if fehler != OK:
		DirAccess.remove_absolute(tmp)
		return false
	var bak := speicher_pfad + ".bak"
	if FileAccess.file_exists(speicher_pfad):
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		DirAccess.rename_absolute(speicher_pfad, bak)
	return DirAccess.rename_absolute(tmp, speicher_pfad) == OK


func load_settings(path := SETTINGS_PATH) -> void:
	# Fehlt die Datei oder ist sie unlesbar, gilt die Sicherung (.bak).
	for pfad in [path, path + ".bak"]:
		if not FileAccess.file_exists(pfad):
			continue
		var file := FileAccess.open(pfad, FileAccess.READ)
		if file == null:
			continue
		# JSON-Instanz statt parse_string (wie SaveManager): eine kaputte Datei
		# soll still als unlesbar gelten, nicht als Engine-Fehler erscheinen.
		var json := JSON.new()
		if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
			apply_dict(json.data)
			return
