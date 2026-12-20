extends Node
## Autoload "Sfx": prozedural synthetisierte Soundeffekte — komplett ohne
## Audio-Assets. Charakter düster und wuchtig, möglichst natürlich: angeschlagene
## Körper mit vielen unharmonischen Teiltönen (Holz, Metall, Stein, Glas,
## Münzen, Glocken), gezupfte Saiten, Stimmen aus Formanten, Hörner, Körner,
## Blasen und bewegte Luft, dazu ein eingerechneter Gewölbe-Hall. Menü, Fund
## und Level-Aufstieg haben eigene Motive.
##
## Nutzung: Sfx.play(&"treffer") — unbekannte Namen sind bewusst still.
## Sieg und Niederlage klingen als Musik (Music.play), nicht hier.
## Alle Buttons im Spiel bekommen automatisch einen Klick-Sound (node_added);
## antwortet der Knopf selbst mit einem Klang (ERSETZT_KLICK), entfällt er.
## Eigener Bus "Effekte" (Lautstärke in den Optionen), an den Master geroutet.
##
## Die Klänge entstehen beim Start in einem Hintergrund-Thread; wird einer
## früher gebraucht, baut play() genau diesen sofort.

const MIX_RATE := 32000
## Der Hall ist dunkel und rechnet mit halber Rate.
const HALL_RATE := 16000
const PLAYER_POOL_SIZE := 16
const MASTER_VOLUME_DB := -6.0
const BUS := &"Effekte"
## Derselbe Klang höchstens alle 45 ms — ein Flächenangriff auf vier Ziele
## soll nicht viermal übereinander knallen.
const MIN_ABSTAND_MS := 45
## Diese Klänge variieren leicht in der Tonhöhe (gegen Monotonie).
const VARIIERT: Array[StringName] = [&"treffer", &"treffer_fern", &"krit", &"block", &"ui_klick",
	&"dot", &"pfeil", &"gold", &"feuer", &"eis", &"blitz", &"gift", &"dunkel", &"magie",
	&"wasser", &"erde",
	&"gegner_besiegt", &"schmiede", &"widerstand", &"ausweichen", &"schritt", &"schritt_weich"]
const TONHOEHE_STREUUNG := 0.045
## Dieselben Klänge auch in der Lautstärke nie ganz gleich (dB, nur leiser).
const PEGEL_STREUUNG_DB := 1.5
## Schritte liegen weit unter jedem anderen Klang: man hört sie über Minuten,
## sie dürfen nie auffallen.
const SCHRITT_DB := -10.0
## Nichts übersteuert: weiche Begrenzung ab KNIE, nie über MAX (-1 dBFS).
const SPITZE_KNIE := 0.6
const SPITZE_MAX := 0.89

## Lautheit je Gruppe: Effektivwert des lautesten 50-ms-Fensters in dBFS (in
## der Datei; im Spiel kommt MASTER_VOLUME_DB dazu). Der Feinpegel je Klang
## (KATALOG) bleibt innerhalb von ±1,5 dB.
const GRUPPEN_DB := {
	&"leise": -29.0,        # Fokus, Schritte
	&"oberflaeche": -20.0,  # Menü, Laden, Inventar, Signale
	&"welt": -16.0,         # Dungeon-Ereignisse
	&"kampf": -13.0,
	&"wucht": -9.5,         # Boss, Level-Aufstieg, seltener Fund
}

## Name » [Dauer in s, Gruppe, Feinpegel in dB, Varianten]. Bauplan je Klang:
## die Funktion _k_<name>. Die Reihenfolge ist die Reihenfolge im Thread.
const KATALOG := {
	# --- Oberfläche ---
	&"ui_klick": [0.09, &"oberflaeche", 0.0, 5],
	&"fokus": [0.045, &"leise", -1.0, 3],
	&"zurueck": [0.24, &"oberflaeche", -0.5, 2],
	&"menue": [0.55, &"oberflaeche", -0.5, 3],
	&"bestaetigen": [0.6, &"oberflaeche", 0.0, 3],
	&"fehler": [0.34, &"oberflaeche", 0.5, 2],
	&"kaufen": [0.7, &"oberflaeche", 0.0, 2],
	&"ausruesten": [0.45, &"oberflaeche", 0.5, 3],
	&"tuer": [0.9, &"oberflaeche", 1.0, 2],
	&"zug": [0.55, &"oberflaeche", -0.5, 3],
	&"gold": [0.45, &"oberflaeche", 0.0, 5],
	&"erfahrung": [0.9, &"oberflaeche", -1.0, 2],
	&"trank": [0.6, &"oberflaeche", 0.0, 2],
	&"treppe": [0.85, &"oberflaeche", 0.0, 3],
	&"alarm": [0.29, &"oberflaeche", 1.0, 1],
	&"entwarnung": [0.28, &"oberflaeche", -1.0, 1],
	# --- Schritte ---
	&"schritt": [0.09, &"leise", 0.0, 8],
	&"schritt_weich": [0.096, &"leise", 0.0, 8],
	# --- Kampf: Waffen ---
	&"kampf_start": [1.1, &"kampf", 0.5, 1],
	&"hinterhalt": [0.38, &"kampf", 1.0, 1],
	&"treffer": [0.42, &"kampf", 0.5, 6],
	&"treffer_fern": [0.38, &"kampf", 0.0, 4],
	&"pfeil": [0.34, &"kampf", -1.0, 4],
	&"krit": [0.75, &"kampf", 1.5, 4],
	&"block": [0.75, &"kampf", 0.0, 4],
	&"widerstand": [0.38, &"kampf", -0.5, 2],
	&"ausweichen": [0.28, &"kampf", -1.5, 4],
	# --- Kampf: Magie und Zustände ---
	&"zauber": [0.8, &"kampf", -0.5, 3],
	&"magie": [0.8, &"kampf", 0.0, 3],
	&"feuer": [0.95, &"kampf", 0.0, 3],
	&"eis": [1.0, &"kampf", 0.0, 3],
	&"blitz": [0.95, &"kampf", 0.5, 3],
	&"gift": [0.8, &"kampf", -0.5, 3],
	&"heilig": [1.4, &"kampf", -0.5, 1],
	&"dunkel": [1.25, &"kampf", 0.0, 2],
	&"wasser": [0.8, &"kampf", -0.5, 3],
	&"erde": [1.0, &"kampf", 0.5, 3],
	&"dot": [0.18, &"kampf", -1.5, 4],
	&"heilung": [1.15, &"kampf", -1.0, 2],
	&"buff": [0.8, &"kampf", -0.5, 2],
	&"debuff": [0.75, &"kampf", -0.5, 2],
	&"schutzwall": [1.0, &"kampf", 0.5, 1],
	&"verteidigen": [0.38, &"kampf", -1.5, 3],
	&"beschwoerung": [1.35, &"kampf", 0.0, 1],
	&"tod": [1.4, &"kampf", 0.5, 1],
	&"gegner_besiegt": [0.55, &"kampf", -0.5, 4],
	&"wiederbelebung": [1.7, &"kampf", 0.0, 1],
	&"aufladung": [0.9, &"kampf", -0.5, 1],
	&"bannwelle": [1.2, &"kampf", 0.5, 1],
	&"flucht": [0.52, &"kampf", -1.5, 2],
	# --- Dungeon und Beute ---
	&"truhe": [0.95, &"welt", 0.0, 2],
	&"schrein": [1.7, &"welt", 0.0, 1],
	&"opferstein": [1.4, &"welt", 0.5, 1],
	&"rastlager": [1.15, &"welt", -1.5, 1],
	&"mimic": [0.85, &"welt", 1.5, 1],
	&"schmiede": [0.8, &"welt", 0.5, 3],
	# --- Höhepunkte ---
	&"vernichtend": [1.4, &"wucht", 0.5, 2],
	&"entfesselt": [1.35, &"wucht", 0.5, 1],
	&"boss_phase": [1.7, &"wucht", 0.5, 1],
	&"boss_auftritt": [1.35, &"wucht", 0.0, 1],
	&"boss_tod": [2.8, &"wucht", 1.0, 1],
	&"level_up": [2.0, &"wucht", 0.0, 1],
	&"seltener_fund": [2.0, &"wucht", -1.0, 1],
	&"schatzkarte": [1.5, &"wucht", -1.5, 1],
}

## Diese Klänge warten bis zum Bildende und entfallen, wenn im selben Bild ein
## Klang aus ERSETZT_KLICK lief (kein Doppelklang).
const NACHRANGIG: Array[StringName] = [&"ui_klick", &"zurueck"]
const ERSETZT_KLICK: Array[StringName] = [&"bestaetigen", &"fehler", &"kaufen", &"ausruesten",
	&"menue", &"tuer", &"treppe", &"gold", &"trank", &"schmiede", &"heilung", &"level_up",
	&"seltener_fund", &"truhe", &"schrein", &"opferstein", &"rastlager", &"zauber", &"flucht",
	&"schatzkarte", &"kampf_start", &"mimic"]
## Wichtige Effekte: die Musik tritt kurz zurück. Name » [dB, Sekunden].
const DUCKEN := {
	&"level_up": [-9.0, 1.7], &"seltener_fund": [-8.0, 1.5], &"schatzkarte": [-7.0, 1.2],
	&"boss_auftritt": [-8.0, 1.4], &"boss_phase": [-7.0, 1.4], &"boss_tod": [-9.0, 2.3],
	&"vernichtend": [-6.0, 0.8], &"entfesselt": [-6.0, 0.9], &"krit": [-3.0, 0.3],
	&"wiederbelebung": [-6.0, 1.2], &"tod": [-5.0, 0.9], &"mimic": [-6.0, 0.7],
	&"hinterhalt": [-5.0, 0.5], &"kampf_start": [-4.0, 0.7],
}
const NAVI_AKTIONEN: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right",
	&"ui_focus_next", &"ui_focus_prev"]

var enabled := true
## Nur für Tests: Ersatz für den Autoload "Music" beim Absenken.
var musik_knoten: Node = null

var _vorrat: Dictionary = {}  ## "name#variante" » AudioStreamWAV
var _schloss := Mutex.new()
var _thread: Thread = null
var _abbrechen := false
var _tafel := PackedFloat32Array()  ## festes Rauschen für alle Klänge
var _zufall := RandomNumberGenerator.new()  ## rührt den Spielzufall nicht an
var _letzte_varianten: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0
var _zuletzt: Dictionary = {}
var _antwort_bild := -1
var _vormerk_bild := -1
var _vorgemerkt: StringName = &""
var _vorgemerkt_db := 0.0
var _navi_bild := -1
var _esc_bild := -1


func _ready() -> void:
	bus_anlegen()
	var settings := get_node_or_null(^"/root/Settings")
	if settings != null:
		settings.apply_sfx_volume()
	for i in PLAYER_POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.volume_db = MASTER_VOLUME_DB
		player.bus = BUS
		add_child(player)
		_players.append(player)
	# Jeder Button im ganzen Spiel bekommt automatisch Klick-Feedback.
	get_tree().node_added.connect(_on_node_added)
	get_viewport().gui_focus_changed.connect(_auf_fokus)
	_tafel_bereit()
	_thread = Thread.new()
	_thread.start(_alle_erzeugen, Thread.PRIORITY_LOW)


func _exit_tree() -> void:
	_abbrechen = true
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


func play(name: StringName, lautstaerke_db := 0.0) -> void:
	if not enabled or not KATALOG.has(name) or _players.is_empty():
		return
	if name in NACHRANGIG:
		_vormerken(name, lautstaerke_db)
		return
	if name in ERSETZT_KLICK:
		_antwort_bild = Engine.get_process_frames()
	_abspielen(name, lautstaerke_db)


func hat(name: StringName) -> bool:
	return KATALOG.has(name)


## Ein Schritt des Helden (Takt: Atmo.schritt_takt). Waldboden klingt weicher
## als Stein und Pflaster.
func schritt(weicher_boden := false) -> void:
	play(&"schritt_weich" if weicher_boden else &"schritt", SCHRITT_DB)


## Ein Fenster schließt (Bewegung.zu): hörbar nur, wenn Esc es war.
func fenster_zu() -> void:
	if _esc_bild == Engine.get_process_frames():
		play(&"zurueck")


func _abspielen(name: StringName, lautstaerke_db: float) -> void:
	if not _drossel_frei(name):
		return
	var player := _freier_player()
	player.stream = _waehlen(name)
	player.volume_db = MASTER_VOLUME_DB + lautstaerke_db
	player.pitch_scale = 1.0
	if name in VARIIERT:
		player.pitch_scale = _zufall.randf_range(1.0 - TONHOEHE_STREUUNG, 1.0 + TONHOEHE_STREUUNG)
		player.volume_db -= _zufall.randf() * PEGEL_STREUUNG_DB
	player.play()
	if DUCKEN.has(name):
		_musik_ducken(DUCKEN[name])


## Freien Spieler nehmen (lange Ausklänge nicht abschneiden), sonst reihum.
func _freier_player() -> AudioStreamPlayer:
	for i in _players.size():
		var stelle := (_next_player + i) % _players.size()
		if not _players[stelle].playing:
			_next_player = (stelle + 1) % _players.size()
			return _players[stelle]
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	return player


## Zufällige Variante; keine der letzten beiden wiederholt sich.
func _waehlen(name: StringName) -> AudioStreamWAV:
	var anzahl: int = KATALOG[name][3]
	var v := 0
	if anzahl > 1:
		var zuletzt: Array = _letzte_varianten.get(name, [])
		var frei: Array[int] = []
		for i in anzahl:
			# Noch nicht gebaute fehlen, bis der Thread sie geliefert hat.
			if i not in zuletzt and _fertig(name, i) != null:
				frei.append(i)
		if not frei.is_empty():
			v = frei[_zufall.randi() % frei.size()]
		zuletzt.push_front(v)
		zuletzt.resize(mini(zuletzt.size(), mini(2, anzahl - 1)))
		_letzte_varianten[name] = zuletzt
	return _klang(name, v)


func _vormerken(name: StringName, lautstaerke_db: float) -> void:
	var offen := _vorgemerkt != &""
	# Zurück (Esc) schlägt den Klick.
	if not offen or name == &"zurueck":
		_vorgemerkt = name
		_vorgemerkt_db = lautstaerke_db
	_vormerk_bild = Engine.get_process_frames()
	if not offen:
		_vorgemerktes_abspielen.call_deferred()


func _vorgemerktes_abspielen() -> void:
	var name := _vorgemerkt
	_vorgemerkt = &""
	if name != &"" and _antwort_bild != _vormerk_bild:
		_abspielen(name, _vorgemerkt_db)


func _musik_ducken(werte: Array) -> void:
	# Bei stummen Effekten gibt es nichts, dem die Musik Platz machen müsste.
	var bus := AudioServer.get_bus_index(BUS)
	if bus >= 0 and AudioServer.is_bus_mute(bus):
		return
	var musik := musik_knoten
	if musik == null and is_inside_tree():
		musik = get_node_or_null(^"/root/Music")
	if musik != null and musik.has_method(&"ducken"):
		musik.call(&"ducken", werte[0], werte[1])


## Drosselung: true = darf jetzt spielen (und merkt sich den Zeitpunkt).
func _drossel_frei(name: StringName) -> bool:
	var jetzt := Time.get_ticks_msec()
	if jetzt - int(_zuletzt.get(name, -100000)) < MIN_ABSTAND_MS:
		return false
	_zuletzt[name] = jetzt
	return true


static func bus_anlegen() -> void:
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)


# --- Kampf-Klänge -------------------------------------------------------------

## Stärkungen (Buff-Klang); alle anderen Status klingen als Schwächung.
const GUTE_STATUS: Array[Enums.Status] = [Enums.Status.SHIELD, Enums.Status.DEF_UP,
	Enums.Status.ATK_UP, Enums.Status.REGEN, Enums.Status.MANA_REGEN, Enums.Status.COUNTER,
	Enums.Status.THORNS, Enums.Status.FIRST_STRIKE, Enums.Status.MAGIE_SCHUTZ,
	Enums.Status.ELEMENT_SCHUTZ, Enums.Status.FOCUS, Enums.Status.CLEANSE,
	Enums.Status.EILE, Enums.Status.EISERNE_ABWEHR, Enums.Status.ZORN,
	Enums.Status.ZAUBERSPIEGEL, Enums.Status.PROVOKATION]
const ELEMENT_KLAENGE := {
	Enums.Element.FIRE: &"feuer", Enums.Element.ICE: &"eis", Enums.Element.LIGHTNING: &"blitz",
	Enums.Element.POISON: &"gift", Enums.Element.HOLY: &"heilig", Enums.Element.DARK: &"dunkel",
	Enums.Element.WATER: &"wasser", Enums.Element.EARTH: &"erde",
}


## Klang eines Kampf-Ereignisses (leer = still).
static func klang_fuer(e: Dictionary) -> StringName:
	match StringName(str(e.get("art", ""))):
		&"waffe":
			# Hieb ins Leere (KampfEffekte.verfehlte_markieren): kein
			# Trefferklang, das Ausweichen klingt selbst.
			if e.get("verfehlt", false):
				return &""
			return &"treffer_fern" if e.get("fern", false) else &"treffer"
		&"magie":
			return &"magie"
		&"element":
			if int(e.get("element", -1)) == Enums.Element.HOLY and e.get("heilt", false):
				return &"heilung"
			return ELEMENT_KLAENGE.get(int(e.get("element", -1)), &"magie")
		&"heilung":
			return &"heilung"
		&"krit":
			return &"vernichtend" if e.get("vernichtend", false) else &"krit"
		&"block":
			return &"block"
		&"widerstand":
			return &"widerstand"
		&"ausweichen":
			return &"ausweichen"
		&"dot":
			return &"dot"
		&"beschwoerung":
			return &"beschwoerung"
		&"status":
			var status := int(e.get("status", -1))
			if status == Enums.Status.PROTECT:
				return &"schutzwall"
			# Verteidigen ist eine eigene Schutzhaltung, keine Schwächung.
			if status == Enums.Status.GUARD:
				return &"verteidigen"
			return &"buff" if status in GUTE_STATUS else &"debuff"
		&"aufladung":
			return &"aufladung"
		&"entfesselt":
			return &"entfesselt"
		&"bannwelle":
			return &"bannwelle"
		&"phase":
			return &"boss_phase"
	return &""


# --- Oberfläche: Klick, Fokus, Esc ----------------------------------------------

func _on_node_added(node: Node) -> void:
	if node is Button:
		# Umgehängte Knöpfe kommen erneut hier an (z. B. Bildschirm.liste_einbauen:
		# Punkte-Knöpfe wandern in die Scroll-Liste des Sieg-Fensters) — nur
		# einmal verbinden, sonst meldet Godot „already connected“.
		if not node.pressed.is_connected(_auf_knopf):
			node.pressed.connect(_auf_knopf)


func _auf_knopf() -> void:
	play(&"ui_klick")


## Merkt sich, in welchem Bild per Taste/Stick navigiert oder Esc gedrückt
## wurde: nur dann klingen Fokuswechsel bzw. Fensterschluss.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_esc_bild = Engine.get_process_frames()
	for aktion in NAVI_AKTIONEN:
		if event.is_action_pressed(aktion, true):
			_navi_bild = Engine.get_process_frames()
			return


func _auf_fokus(_ziel: Control) -> void:
	if _navi_bild == Engine.get_process_frames():
		play(&"fokus")


# --- Katalog -----------------------------------------------------------------

## Erzeugt je Name den ersten Klang (weitere: varianten). Als eigene Funktion
## testbar (Headless, ohne Baum).
func generate_all() -> Dictionary:
	var s := {}
	for name: StringName in KATALOG:
		s[name] = _klang(name, 0)
	return s


## Alle Varianten eines Klangs (die erste ist die aus generate_all).
func varianten(name: StringName) -> Array[AudioStreamWAV]:
	var out: Array[AudioStreamWAV] = []
	for v in int(KATALOG[name][3]):
		out.append(_klang(name, v))
	return out


## Erst jeden Klang einmal, danach Runde um Runde die weiteren Varianten.
func _alle_erzeugen() -> void:
	var runden := 0
	for name: StringName in KATALOG:
		runden = maxi(runden, int(KATALOG[name][3]))
	for v in runden:
		for name: StringName in KATALOG:
			if _abbrechen:
				return
			if v < int(KATALOG[name][3]):
				_klang(name, v)


func _fertig(name: StringName, v: int) -> AudioStreamWAV:
	_schloss.lock()
	var stream: AudioStreamWAV = _vorrat.get("%s#%d" % [name, v])
	_schloss.unlock()
	return stream


## Aus dem Vorrat, sonst jetzt bauen (beide Threads dürfen das).
func _klang(name: StringName, v: int) -> AudioStreamWAV:
	var stream := _fertig(name, v)
	if stream != null:
		return stream
	_tafel_bereit()
	var eintrag: Array = KATALOG[name]
	var spur := Spur.new()
	spur.anlegen(eintrag[0], _tafel, String(name).hash() + v * 977)
	call("_k_" + name, spur, v)
	stream = spur.fertig(float(GRUPPEN_DB[eintrag[1]]) + float(eintrag[2]))
	_schloss.lock()
	_vorrat["%s#%d" % [name, v]] = stream
	_schloss.unlock()
	return stream


## Rauschtafel mit festem Zufall (nur im Hauptthread, vor dem Start des Threads).
func _tafel_bereit() -> void:
	if not _tafel.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261
	_tafel.resize(65536)
	for i in _tafel.size():
		_tafel[i] = rng.randf() * 2.0 - 1.0


static func _hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


# --- Baupläne: Oberfläche -------------------------------------------------------
# Klangkörper statt Oszillatoren: Holz, Metall, Glas, Stein, Münzen, Saiten,
# Glocken, Stimmen. Jede Variante würfelt Teiltöne, Zeitpunkte und Körner neu.
# Eigene Motive: Bestätigen = steigende Quinte (A–E), Menü = D–A, Zug = A–D,
# Fund = D–A–Fis–H–E, Level-Aufstieg = A–D–E–A in den D-Dur-Akkord.

## Kurzes „Tok“ auf Holz.
func _k_ui_klick(s: Spur, _v: int) -> void:
	var f := s.zw(430.0, 570.0)
	s.kontakt(0.0, s.zw(2400.0, 3800.0), 0.004, 0.45)
	s.koerper(0.0, &"holz", f, 0.5, s.zw(0.048, 0.07), 0.88)
	s.ton(0.0, 0.045, f * 0.42, f * 0.29, 0.22, 0.001, 0.04)
	s.hall(0.16, 0.22, 0.5, 0.004)


func _k_fokus(s: Spur, _v: int) -> void:
	s.koerper(0.0, &"holz", s.zw(1000.0, 1300.0), 0.3, 0.028, 0.45, 0.0015)
	s.kontakt(0.0, 3200.0, 0.004, 0.05)


## Zwei Holz-Tipper abwärts.
func _k_zurueck(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 2200.0, 0.004, 0.18)
	s.koerper(0.0, &"holz", s.zw(420.0, 455.0), 0.4, 0.09, 0.5)
	var t := s.zw(0.058, 0.075)
	s.kontakt(t, 1400.0, 0.006, 0.18)
	s.koerper(t, &"holz", s.zw(295.0, 322.0), 0.55, 0.14, 0.42)
	s.korn(0.0, 0.09, 14, 900.0, 3200.0, 0.003, 0.008, 0.08)
	s.hall(0.25, 0.4, 0.4)


## Pergament, darüber zwei Lautensaiten D–A.
func _k_menue(s: Spur, _v: int) -> void:
	s.korn(0.0, 0.17, 40, 1400.0, 5200.0, 0.003, 0.012, 0.11)
	s.rauschen(0.0, 0.18, 0.05, Spur.BAND, 900.0, 2800.0, 0.8, 0.08, 0.14, 0.6)
	s.koerper(0.0, &"holz", s.zw(118.0, 140.0), 0.22, 0.12, 0.3)
	s.saite(s.zw(0.028, 0.045), _hz(62), 0.4, 0.62, 0.45, s.zw(0.14, 0.24))
	s.saite(s.zw(0.11, 0.135), _hz(69), 0.38, 0.55, 0.45, s.zw(0.14, 0.24))
	s.hall(0.35, 0.8, 0.45)


func _k_bestaetigen(s: Spur, _v: int) -> void:
	s.kontakt(0.0, s.zw(2600.0, 3600.0), 0.004, 0.14)
	s.koerper(0.0, &"holz", s.zw(200.0, 245.0), 0.24, 0.09, 0.5)
	var t := s.zw(0.068, 0.086)
	s.saite(0.0, _hz(69), 0.42, 0.56, 0.6, s.zw(0.13, 0.22))
	s.saite(t, _hz(76), 0.45, 0.6, 0.62, s.zw(0.13, 0.22))
	s.koerper(t, &"stab", _hz(88), 0.055, 0.32, 0.7)
	s.hall(0.35, 0.75, 0.5)


## Zweimal dumpf auf Holz, abwärts, mit erstickter Saite.
func _k_fehler(s: Spur, _v: int) -> void:
	for note: Array in [[0.0, 175.0], [s.zw(0.09, 0.108), 147.0]]:
		var t: float = note[0]
		var f: float = note[1]
		s.kontakt(t, s.zw(600.0, 850.0), 0.012, 0.28)
		s.koerper(t, &"holz", f * s.streu(0.02), 0.55, 0.13, 0.22)
		s.saite(t, f * 0.5, 0.4, 0.13, 0.15, 0.3)
		s.ton(t, 0.1, f * 0.62, f * 0.45, 0.3)
	s.hall(0.2, 0.35, 0.35)


## Münzen auf den Holztresen.
func _k_kaufen(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 900.0, 0.01, 0.18)
	s.koerper(0.0, &"holz", s.zw(140.0, 165.0), 0.3, 0.12, 0.3)
	_muenzen(s, 0.012, 6, 0.2, 0.28)
	s.saite(0.2, _hz(74), 0.18, 0.45, 0.5)
	s.koerper(s.zw(0.26, 0.29), &"stab", _hz(81), 0.14, 0.42, 0.5)
	s.hall(0.25, 0.6, 0.55)


## Leder knarzt, die Schnalle klirrt zweimal.
func _k_ausruesten(s: Spur, _v: int) -> void:
	s.korn(0.0, 0.16, 42, 500.0, 2400.0, 0.004, 0.016, 0.18)
	s.knarren(0.01, 0.13, s.zw(60.0, 90.0), s.zw(90.0, 140.0), 0.12, s.zw(480.0, 720.0))
	s.ton(0.0, 0.12, s.zw(125.0, 145.0), 72.0, 0.35)
	var t := s.zw(0.075, 0.11)
	s.kontakt(t, 5000.0, 0.002, 0.18)
	s.koerper(t, &"metall", s.zw(1450.0, 1950.0), 0.14, 0.13, 0.8)
	t += s.zw(0.035, 0.062)
	s.kontakt(t, 4200.0, 0.002, 0.14)
	s.koerper(t, &"metall", s.zw(1150.0, 1650.0), 0.12, 0.17, 0.7)
	s.hall(0.22, 0.4, 0.45)


## Schwere Holztür: Riegel, Schlag, Knarren, Zufallen.
func _k_tuer(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 2500.0, 0.004, 0.2)
	s.koerper(0.0, &"metall", s.zw(820.0, 980.0), 0.13, 0.07, 0.8)
	s.koerper(s.zw(0.045, 0.065), &"metall", s.zw(700.0, 790.0), 0.09, 0.05, 0.6)
	s.trommel(0.06, s.zw(66.0, 76.0), 0.45, 0.25)
	s.koerper(0.06, &"holz", s.zw(92.0, 106.0), 0.55, 0.3, 0.3)
	s.knarren(0.16, 0.46, s.zw(26.0, 36.0), s.zw(70.0, 95.0), 0.32, s.zw(540.0, 700.0))
	var zu := s.zw(0.6, 0.64)
	s.kontakt(zu, 650.0, 0.02, 0.3)
	s.koerper(zu, &"holz", s.zw(78.0, 90.0), 0.5, 0.22, 0.3)
	s.hall(0.3, 0.75, 0.35)


## Ein Held ist am Zug: zwei Holzschlägel A–D (nach dem Klick).
func _k_zug(s: Spur, _v: int) -> void:
	s.trommel(0.07, s.zw(94.0, 104.0), 0.18, 0.15)
	s.kontakt(0.07, 1500.0, 0.005, 0.1)
	s.koerper(0.07, &"holz", _hz(69), 0.42, 0.3, 0.3)
	var t := 0.07 + s.zw(0.088, 0.104)
	s.kontakt(t, 1800.0, 0.005, 0.1)
	s.koerper(t, &"holz", _hz(74), 0.5, 0.36, 0.3)
	s.hall(0.3, 0.6, 0.45)


## Münzen: kleine Scheiben, die nachprallen.
func _muenzen(s: Spur, ab: float, anzahl: int, spanne: float, amp: float) -> void:
	for i in anzahl:
		var t := ab if i == 0 else ab + pow(s.rng.randf(), 1.3) * spanne
		var f := s.zw(1900.0, 3400.0)
		var a := amp * s.zw(0.5, 1.1)
		for prall in 1 + s.rng.randi() % 3:
			s.kontakt(t, s.zw(5000.0, 8500.0), 0.002, a * 0.5)
			s.koerper(t, &"muenze", f, a, s.zw(0.06, 0.16), 0.85)
			t += s.zw(0.022, 0.055)
			f *= s.zw(0.99, 1.015)
			a *= s.zw(0.35, 0.6)


func _k_gold(s: Spur, v: int) -> void:
	_muenzen(s, 0.0, 3 + v % 3, s.zw(0.09, 0.15), 0.3)
	s.koerper(0.0, &"holz", s.zw(200.0, 300.0), 0.07, 0.05, 0.4)
	s.hall(0.18, 0.4, 0.7)


## Erfahrung: Harfenlauf aufwärts.
func _k_erfahrung(s: Spur, _v: int) -> void:
	var t := 0.0
	var i := 0
	for note: int in [62, 69, 74, 76, 81, 83, 86, 88]:
		s.saite(t, _hz(note), 0.2 + i * 0.014, 0.5, 0.55, s.zw(0.12, 0.3))
		t += s.zw(0.042, 0.062)
		i += 1
	s.korn(0.1, 0.5, 30, 4200.0, 8500.0, 0.002, 0.006, 0.04)
	s.rauschen(0.0, 0.6, 0.035, Spur.BAND, 1500.0, 6000.0, 1.5, 0.35, 0.3, 0.6)
	s.hall(0.35, 0.9, 0.6)


## Korken, Glas, drei Schlucke.
func _k_trank(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 1800.0, 0.006, 0.2)
	s.koerper(0.0, &"holz", s.zw(560.0, 680.0), 0.3, 0.05, 0.7)
	s.ton(0.0, 0.045, 480.0, 920.0, 0.25)
	s.koerper(0.022, &"glas", s.zw(2050.0, 2450.0), 0.11, 0.2, 0.6)
	for i in 3:
		var t := 0.1 + i * s.zw(0.092, 0.108)
		s.ton(t, 0.075, s.zw(185.0, 245.0), s.zw(410.0, 570.0), 0.38, 0.014, 0.1)
		s.blasen(t, 0.045, 3, 480.0, 1400.0, 0.1)
		s.rauschen(t, 0.055, 0.05, Spur.BAND, 750.0, 480.0, 2.0, 0.012)
	s.rauschen(0.38, 0.17, 0.06, Spur.BAND, 1500.0, 600.0, 1.2, 0.05, 0.14, 0.8)
	s.hall(0.18, 0.4, 0.45)


## Drei Schritte auf Steinstufen: Ferse, Sohle, Sand.
func _k_treppe(s: Spur, _v: int) -> void:
	var t := 0.0
	for i in 3:
		var a := 1.0 - i * 0.14
		s.kontakt(t, s.zw(900.0, 1500.0), 0.012, 0.3 * a)
		s.koerper(t, &"stein", s.zw(180.0, 270.0), 0.22 * a, 0.06, 0.4)
		s.ton(t, 0.09, s.zw(105.0, 125.0), 56.0, 0.45 * a)
		s.rauschen(t + s.zw(0.018, 0.03), 0.05, 0.22 * a, Spur.TIEF, 1500.0, 340.0, 0.8, 0.004, 0.05, 0.8)
		s.korn(t + 0.008, 0.07, 11, 2000.0, 5200.0, 0.002, 0.005, 0.07 * a)
		t += s.zw(0.165, 0.19)
	s.hall(0.5, 0.9, 0.35)


## Entdeckt: Hornruf, Quarte aufwärts.
func _k_alarm(s: Spur, _v: int) -> void:
	s.trommel(0.0, 108.0, 0.4, 0.1)
	s.blech(0.0, 0.1, _hz(69), 0.36, 0.008)
	s.trommel(0.09, 128.0, 0.35, 0.12)
	s.blech(0.09, 0.19, _hz(74), 0.42, 0.01)
	s.blech(0.096, 0.185, _hz(74) * 1.006, 0.2, 0.016)
	s.hall(0.18, 0.25, 0.5)


## Verfolgung aufgegeben: eine leise Holzflöte sinkt ab.
func _k_entwarnung(s: Spur, _v: int) -> void:
	s.floete(0.0, 0.27, _hz(67), _hz(62), 0.42, 0.04, 0.32)
	s.koerper(0.0, &"holz", _hz(55), 0.08, 0.12, 0.3, 0.004)
	s.hall(0.2, 0.35, 0.35)


# --- Baupläne: Schritte -----------------------------------------------------------

## Stiefel auf Stein: Ferse, dann die Sohle im Sand.
func _k_schritt(s: Spur, _v: int) -> void:
	var j := s.streu(0.16)
	s.kontakt(0.0, s.zw(2200.0, 3700.0), 0.006, 0.14)
	s.rauschen(0.0, 0.07, 0.2, Spur.BAND, 2700.0 * j, 1400.0, 0.9, 0.003, 0.045, 0.6)
	s.ton(0.0, 0.06, 118.0 * j, 60.0, 0.5, 0.003, 0.055)
	s.koerper(0.002, &"stein", s.zw(230.0, 440.0), 0.07, 0.035, 0.4)
	s.korn(s.zw(0.01, 0.03), 0.05, 5 + s.rng.randi() % 7, 1800.0, 6000.0, 0.0015, 0.005, 0.12)


## Waldboden: weicher Tritt, ein paar Blätter.
func _k_schritt_weich(s: Spur, _v: int) -> void:
	var j := s.streu(0.16)
	s.rauschen(0.0, 0.086, 0.3, Spur.TIEF, 520.0 * j, 200.0, 0.7, 0.016, 0.075, 0.7)
	s.ton(0.0, 0.07, 92.0 * j, 54.0, 0.42, 0.008, 0.065)
	s.korn(s.zw(0.006, 0.03), 0.055, 4 + s.rng.randi() % 5, 600.0, 1300.0, 0.004, 0.01, 0.02)


# --- Baupläne: Kampf, Waffen --------------------------------------------------------

## Kriegstrommeln, die Klinge wird gezogen, Hörner.
func _k_kampf_start(s: Spur, _v: int) -> void:
	for schlag: Array in [[0.0, 0.65], [s.zw(0.16, 0.18), 1.0]]:
		var t: float = schlag[0]
		var a: float = schlag[1]
		s.kontakt(t, 1600.0, 0.008, 0.25 * a)
		s.trommel(t, 58.0, 0.9 * a, 0.45)
	s.rauschen(0.04, 0.34, 0.12, Spur.BAND, 2500.0, 6500.0, 3.0, 0.24, 0.14, 0.7)
	s.koerper(0.3, &"metall", 1450.0, 0.1, 0.55, 0.8)
	s.blech(0.18, 0.82, _hz(38), 0.24, 0.1)
	s.blech(0.19, 0.8, _hz(45), 0.2, 0.12)
	s.blech(0.2, 0.76, _hz(50), 0.15, 0.13)
	s.hall(0.32, 1.2, 0.4)


## Dumpfer Schlag aus dem Nichts.
func _k_hinterhalt(s: Spur, _v: int) -> void:
	s.hieb(0.0, 0.07, 0.26, 300.0, 1200.0, 1900.0, 1.2, 0.8)
	s.trommel(0.048, 52.0, 0.65, 0.28)
	s.kontakt(0.048, 900.0, 0.012, 0.45)
	s.rauschen(0.048, 0.1, 0.35, Spur.TIEF, 950.0, 140.0, 0.8, 0.001, 0.1, 0.8)
	s.koerper(0.05, &"metall", 2300.0, 0.045, 0.09, 0.9)
	s.korn(0.06, 0.08, 9, 600.0, 2500.0, 0.004, 0.012, 0.16)
	s.verzerren(0.6)
	s.hall(0.2, 0.3, 0.3, 0.008)


## Nahkampf: Luft, Klatschen auf Leder, Körper, je nach Variante Klinge,
## stumpfe Wucht oder Schnitt.
func _k_treffer(s: Spur, v: int) -> void:
	var j := s.streu(0.14)
	var t := s.zw(0.012, 0.032)
	s.hieb(0.0, t + 0.02, s.zw(0.1, 0.2), 900.0, 2600.0 * j, 1700.0, 1.4, 0.85)
	s.kontakt(t, s.zw(2200.0, 3800.0), 0.006, 0.55)
	s.rauschen(t, 0.052, 0.55, Spur.BAND, 1800.0 * j, 520.0, 0.9, 0.001, 0.046, 0.9)
	s.rauschen(t + s.zw(0.006, 0.017), 0.09, 0.3, Spur.TIEF, 1150.0 * j, 230.0, 0.8, 0.003, 0.085, 0.8)
	s.ton(t + 0.002, 0.2, 150.0 * j, 48.0, 0.75, 0.002, 0.18, 0.09)
	s.koerper(t, &"holz", s.zw(150.0, 240.0), 0.16, 0.07, 0.3)
	match v % 3:
		0:
			s.koerper(t, &"metall", s.zw(1700.0, 2500.0), 0.08, s.zw(0.09, 0.17), 0.75)
		1:
			s.koerper(t, &"stein", s.zw(125.0, 195.0), 0.24, 0.1, 0.35)
		2:
			s.rauschen(t, 0.1, 0.28, Spur.BAND, 4400.0 * j, 900.0, 1.3, 0.002, 0.09, 0.7)
	s.korn(t + 0.008, s.zw(0.05, 0.09), 8 + s.rng.randi() % 8, 500.0, 3300.0, 0.002, 0.01, 0.2)
	s.verzerren(0.5)
	s.hall(0.2, 0.55, 0.35)


## Pfeil oder Bolzen schlägt ein: Holz, der Schaft zittert.
func _k_treffer_fern(s: Spur, _v: int) -> void:
	s.kontakt(0.0, s.zw(3400.0, 5000.0), 0.004, 0.5)
	s.koerper(0.0, &"holz", s.zw(270.0, 380.0), 0.5, s.zw(0.09, 0.13), 0.7)
	s.ton(0.0, 0.12, 200.0 * s.streu(0.12), 80.0, 0.55)
	s.rauschen(0.0, 0.05, 0.22, Spur.TIEF, 1900.0, 400.0, 0.7, 0.001, 0.05, 0.8)
	var f := s.zw(105.0, 155.0)
	s.saite(0.012, f, 0.2, 0.22, 0.3, 0.45)
	s.saite(0.014, f * s.zw(1.012, 1.03), 0.14, 0.2, 0.3, 0.4)
	s.korn(0.004, 0.05, 7, 900.0, 3600.0, 0.002, 0.007, 0.13)
	s.hall(0.2, 0.5, 0.4)


## Sehne schnellt, der Bogen knackt, der Pfeil faucht davon.
func _k_pfeil(s: Spur, _v: int) -> void:
	var f := s.zw(125.0, 170.0)
	s.saite(0.0, f, 0.95, 0.17, 0.8, s.zw(0.08, 0.16))
	s.saite(0.0, f * s.zw(1.9, 2.1), 0.16, 0.08, 0.7, 0.2)
	s.kontakt(0.0, 2300.0, 0.006, 0.2)
	s.koerper(0.0, &"holz", s.zw(480.0, 720.0), 0.2, 0.05, 0.7)
	s.hieb(0.018, 0.3, 0.19, s.zw(800.0, 1100.0), s.zw(3600.0, 4800.0), 2100.0, 2.2, s.zw(0.22, 0.4), 0.7)
	s.hall(0.13, 0.4, 0.5)


## Kritisch: Anflug, Krachen, mehrere Knackser, Klinge.
func _k_krit(s: Spur, _v: int) -> void:
	var j := s.streu(0.09)
	s.hieb(0.0, 0.045, 0.18, 800.0, 3200.0, 2200.0, 1.3, 0.85)
	var t := s.zw(0.026, 0.038)
	s.kontakt(t, 3200.0, 0.01, 0.85)
	s.rauschen(t, 0.085, 0.62, Spur.BAND, 3000.0 * j, 600.0, 0.9, 0.001, 0.078, 0.8)
	s.trommel(t, 48.0 * j, 0.65, 0.34)
	s.ton(t, 0.4, 140.0 * j, 38.0, 0.45, 0.001, 0.38, 0.15)
	var tk := t
	for i in 3:
		tk += s.zw(0.01, 0.026)
		s.kontakt(tk, s.zw(1400.0, 2700.0), 0.004, 0.55 - i * 0.11)
		s.koerper(tk, &"stein", s.zw(480.0, 950.0), 0.22, 0.04, 0.8)
	s.korn(t + 0.02, 0.15, 18, 400.0, 2700.0, 0.003, 0.012, 0.22)
	s.verzerren(0.9)
	s.koerper(t, &"metall", s.zw(920.0, 1300.0), 0.13, s.zw(0.42, 0.56), 0.7)
	s.hall(0.28, 1.0, 0.4)


## Klinge auf Schild, sie prallt nach und schabt.
func _k_block(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 4200.0, 0.005, 0.75)
	s.koerper(0.0, &"metall", s.zw(1100.0, 1450.0), 0.22, s.zw(0.48, 0.62), 0.85)
	s.koerper(0.0, &"metall", s.zw(380.0, 480.0), 0.24, s.zw(0.38, 0.5), 0.55)
	s.koerper(0.0, &"holz", s.zw(125.0, 175.0), 0.34, 0.1, 0.3)
	s.ton(0.0, 0.1, 160.0 * s.streu(0.08), 72.0, 0.45)
	var t := s.zw(0.028, 0.058)
	s.kontakt(t, 5000.0, 0.004, 0.3)
	s.koerper(t, &"metall", s.zw(1500.0, 2150.0), 0.085, 0.2, 0.9)
	s.rauschen(t, 0.075, 0.1, Spur.BAND, s.zw(4600.0, 5800.0), 3300.0, 4.0, 0.01, 0.07, 0.9)
	s.hall(0.22, 0.85, 0.55)


## Der Wille hält stand: gedämpfte Trommel, ein Summen, kein Metall.
func _k_widerstand(s: Spur, _v: int) -> void:
	var j := s.streu(0.06)
	s.trommel(0.0, s.zw(86.0, 102.0), 0.55, 0.28)
	s.stimme(0.0, 0.34, _hz(45) * j, _hz(52) * j, 0.32, &"o", 0.015, 0.45)
	s.stimme(0.0, 0.34, _hz(45) * j * 1.022, _hz(52) * j * 1.022, 0.2, &"u", 0.02, 0.45)
	s.hieb(0.0, 0.2, 0.18, 400.0, 1100.0, 600.0, 2.5, 0.35)
	s.hall(0.25, 0.4, 0.3)


## Umhang und Luft: der Hieb geht vorbei.
func _k_ausweichen(s: Spur, _v: int) -> void:
	var j := s.streu(0.2)
	s.hieb(0.0, 0.27, 0.45, 350.0 * j, s.zw(1700.0, 3100.0), 900.0, 1.6, s.zw(0.42, 0.66), 0.55)
	s.hieb(s.zw(0.02, 0.055), 0.2, 0.12, 2200.0, 5200.0 * j, 3000.0, 0.9, 0.5, 0.7)
	s.korn(0.03, 0.14, 16, 700.0, 2200.0, 0.004, 0.012, 0.05)


# --- Baupläne: Kampf, Magie und Zustände --------------------------------------------

## Zauber löst sich: Luftwirbel, Chor, gläserne Funken.
func _k_zauber(s: Spur, v: int) -> void:
	var j := 1.0 + (v - 1) * 0.06
	s.hieb(0.0, 0.64, 0.3, 260.0 * j, 2600.0 * j, 1600.0, 2.8, 0.78, 0.7)
	s.hieb(0.05, 0.6, 0.13, 700.0, 5200.0 * j, 3800.0, 2.0, 0.8, 0.9)
	s.stimme(0.0, 0.64, _hz(50) * j, _hz(57) * j, 0.22, &"o", 0.35, 1.0, 0.0, 0.3)
	s.stimme(0.0, 0.64, _hz(57) * j, _hz(64) * j, 0.15, &"a", 0.4, 1.0, 0.0, 0.3)
	s.ton(0.0, 0.45, 68.0, 140.0, 0.3, 0.15, 0.5)
	var t := 0.1
	for i in 10:
		t += s.zw(0.025, 0.06)
		s.koerper(t, &"glas", s.zw(1700.0, 4200.0) * j, s.zw(0.025, 0.065), s.zw(0.08, 0.22), 0.6)
	s.hall(0.4, 1.1, 0.55)


## Arkaner Einschlag: Splitter, ein Aufschrei der Stimmen, Wucht.
func _k_magie(s: Spur, _v: int) -> void:
	var j := s.streu(0.08)
	s.hieb(0.0, 0.05, 0.2, 1500.0, 4000.0, 3000.0, 1.2, 0.7)
	var t := 0.03
	s.trommel(t, 62.0 * j, 0.42, 0.25)
	s.kontakt(t, s.zw(2200.0, 3200.0), 0.008, 0.35)
	s.stimme(t, 0.46, _hz(58) * j, _hz(55) * j, 0.28, &"a", 0.008, 0.45)
	s.stimme(t, 0.46, _hz(64) * j, _hz(61) * j, 0.2, &"e", 0.012, 0.45)
	for i in 13:
		var tk := t + pow(s.rng.randf(), 1.6) * 0.22
		s.koerper(tk, &"glas", s.zw(900.0, 3700.0), s.zw(0.04, 0.11), s.zw(0.06, 0.24), 0.65)
	s.hall(0.38, 1.0, 0.5)


## Feuerstoß: Fauchen, flackerndes Lodern, Prasseln.
func _k_feuer(s: Spur, v: int) -> void:
	var j := 1.0 + (v - 1) * 0.09
	s.hieb(0.0, 0.62, 0.5, 240.0, 1500.0 * j, 500.0, 0.9, s.zw(0.15, 0.26), 0.9)
	s.rauschen(0.03, 0.85, 0.4, Spur.TIEF, 950.0 * j, 320.0, 0.8, 0.1, 0.8, 1.3, 0.07)
	s.rauschen(0.02, 0.7, 0.12, Spur.BAND, 2600.0, 1200.0, 0.8, 0.05, 0.6, 1.3, 0.1)
	s.ton(0.0, 0.7, 90.0 * j, 52.0, 0.3, 0.06, 0.75)
	s.knister(0.03, 0.75, 52, 0.3)
	s.verzerren(0.5)
	s.hall(0.2, 0.8, 0.45)


## Eis: Bersten, Splitterregen, knackendes Eis, kalter Wind.
func _k_eis(s: Spur, v: int) -> void:
	var j := 1.0 + (v - 1) * 0.06
	s.kontakt(0.0, 6000.0, 0.006, 0.75)
	s.kontakt(s.zw(0.012, 0.024), 4000.0, 0.005, 0.45)
	s.trommel(0.0, 70.0, 0.4, 0.18)
	s.knarren(0.0, 0.16, 90.0, 260.0, 0.2, 2300.0 * j)
	for i in 24:
		var t := pow(s.rng.randf(), 1.7) * 0.28
		s.koerper(t, &"glas", s.zw(1400.0, 4800.0), s.zw(0.03, 0.1), s.zw(0.03, 0.22), 0.75)
		if i % 3 == 0:
			s.kontakt(t, s.zw(4000.0, 9000.0), 0.002, 0.22)
	s.koerper(0.02, &"glas", _hz(89) * j, 0.11, 0.8, 0.4)
	s.rauschen(0.02, 0.7, 0.09, Spur.HOCH, 6500.0, 3000.0, 0.8, 0.03, 0.55, 1.0)
	s.hall(0.42, 1.3, 0.7)


## Blitz: Knall, reißende Entladung, rollender Donner.
func _k_blitz(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 2500.0, 0.012, 1.0)
	s.rauschen(0.0, 0.03, 0.6, Spur.HOCH, 1100.0, 900.0, 0.7, 0.0002, 0.03)
	var t := 0.002
	while t < 0.22:
		var f := s.zw(1200.0, 7000.0)
		s.rauschen(t, s.zw(0.002, 0.009), s.zw(0.2, 0.65), Spur.BAND, f, f * 0.7, 1.2, 0.0002)
		t += s.zw(0.004, 0.019)
	s.rauschen(0.0, 0.24, 0.24, Spur.BAND, 3600.0, 1500.0, 1.2, 0.001, 0.22, 1.4)
	s.knarren(0.0, 0.18, 260.0, 90.0, 0.13, s.zw(1200.0, 1900.0))
	s.rauschen(0.07, 0.85, 0.48, Spur.TIEF, 520.0, 80.0, 0.8, 0.03, 0.8, 1.4, 0.05)
	s.trommel(0.02, 40.0, 0.55, 0.5)
	s.verzerren(0.5)
	s.hall(0.32, 1.3, 0.45)


## Gift: blubbernde Blasen, Zischen, ein nasser Klatscher.
func _k_gift(s: Spur, v: int) -> void:
	s.rauschen(0.0, 0.18, 0.3, Spur.BAND, 650.0, 300.0, 2.5, 0.008, 0.17, 0.9)
	s.blasen(0.0, 0.55, 30, 170.0 + v * 30.0, 900.0, 0.3)
	s.rauschen(0.0, 0.72, 0.11, Spur.BAND, 4200.0, 2200.0, 2.0, 0.03, 0.6, 1.2)
	s.knister(0.05, 0.6, 32, 0.09)
	s.ton(0.0, 0.5, 95.0, 68.0, 0.28, 0.035, 0.5)
	s.hall(0.22, 0.65, 0.4)


## Heilig: Chor (D-Dur) und Glocken.
func _k_heilig(s: Spur, _v: int) -> void:
	s.trommel(0.0, 73.0, 0.3, 0.25)
	for note: Array in [[62, 0.2], [69, 0.18], [74, 0.15], [78, 0.11]]:
		var f := _hz(note[0])
		s.stimme(s.zw(0.0, 0.035), 1.3, f, f, note[1], &"a", s.zw(0.08, 0.15), 1.6)
	s.koerper(0.0, &"glocke", _hz(74), 0.17, 1.2, 0.55)
	s.koerper(s.zw(0.08, 0.11), &"glocke", _hz(81), 0.11, 1.0, 0.55)
	s.rauschen(0.0, 0.8, 0.025, Spur.HOCH, 5000.0, 8500.0, 0.7, 0.25, 0.5, 0.8)
	s.hall(0.55, 1.8, 0.6)


## Dunkel: Sog, Absturz, ein Chor aus der Tiefe, Flüstern.
func _k_dunkel(s: Spur, v: int) -> void:
	var j := 1.0 - v * 0.05
	s.hieb(0.0, 0.16, 0.36, 190.0, 900.0 * j, 1500.0, 2.0, 0.85)
	var t := 0.12
	s.trommel(t, 40.0 * j, 0.55, 0.7)
	s.ton(t, 0.95, 115.0 * j, 36.0, 0.25, 0.004, 0.95, 0.5)
	s.stimme(t + 0.02, 0.95, _hz(52) * j, _hz(49) * j, 0.22, &"o", 0.05, 1.0, 0.3, 0.3)
	s.stimme(t, 1.0, _hz(40) * j, _hz(38) * j, 0.36, &"u", 0.03, 1.1, 0.5, 0.2)
	s.stimme(t, 1.0, _hz(41) * j, _hz(39) * j, 0.28, &"o", 0.04, 1.1, 0.4, 0.2)
	s.stimme(t + 0.05, 0.85, 110.0, 90.0, 0.2, &"e", 0.1, 0.8, 0.0, 1.0)
	s.verzerren(0.6)
	s.hall(0.45, 1.6, 0.3)


## Wasser: Schwall, viele Blasen, nachfallende Tropfen.
func _k_wasser(s: Spur, v: int) -> void:
	var j := 1.0 + (v - 1) * 0.1
	s.rauschen(0.0, 0.18, 0.5, Spur.BAND, 2600.0 * j, 650.0, 0.8, 0.008, 0.17, 0.9)
	s.rauschen(0.02, 0.5, 0.22, Spur.TIEF, 1900.0 * j, 330.0, 0.9, 0.025, 0.45, 1.2)
	s.blasen(0.01, 0.5, 34, 260.0, 1500.0, 0.25)
	s.ton(0.01, 0.2, 330.0 * j, 110.0, 0.35, 0.007, 0.2)
	for i in 7:
		var f := s.zw(900.0, 2300.0)
		s.ton(s.zw(0.2, 0.62), 0.03, f, f * 1.7, s.zw(0.04, 0.13), 0.002, 0.03)
	s.hall(0.3, 0.95, 0.5)


## Erde: Fels schlägt auf, Brocken und Geröll.
func _k_erde(s: Spur, v: int) -> void:
	var j := 1.0 + (v - 1) * 0.08
	s.trommel(0.0, 44.0 * j, 0.6, 0.5)
	s.kontakt(0.0, 1400.0, 0.015, 0.55)
	s.rauschen(0.0, 0.22, 0.42, Spur.TIEF, 950.0 * j, 150.0, 1.0, 0.001, 0.2, 0.9)
	s.koerper(0.0, &"stein", s.zw(90.0, 125.0), 0.38, 0.25, 0.45)
	for i in 24:
		var t := 0.02 + pow(s.rng.randf(), 1.5) * 0.55
		s.koerper(t, &"stein", s.zw(160.0, 1100.0), s.zw(0.1, 0.34) * (1.0 - t), s.zw(0.03, 0.09), 0.6)
		if i % 2 == 0:
			s.kontakt(t, s.zw(700.0, 2600.0), 0.004, 0.14)
	s.korn(0.05, 0.65, 48, 300.0, 2200.0, 0.004, 0.02, 0.22, 0.8)
	s.verzerren(0.7)
	s.hall(0.24, 0.95, 0.3)


## Schaden je Zug: ein kurzes Brodeln mit dumpfem Puls.
func _k_dot(s: Spur, _v: int) -> void:
	s.trommel(0.0, 90.0 * s.streu(0.14), 0.45, 0.12)
	s.blasen(0.0, 0.08, 5, 300.0, 950.0, 0.24)
	s.knister(0.0, 0.09, 9, 0.2)
	s.koerper(0.0, &"holz", s.zw(340.0, 500.0), 0.1, 0.05, 0.4)
	s.hall(0.15, 0.2, 0.35, 0.006)


## Heilung: Harfe (G-Dur), summende Stimmen, Funken.
func _k_heilung(s: Spur, _v: int) -> void:
	var t := 0.0
	for note: int in [67, 71, 74, 79]:
		s.saite(t, _hz(note), 0.3, 0.95, 0.4, s.zw(0.14, 0.3))
		s.koerper(t, &"stab", _hz(note + 12), 0.04, 0.5, 0.45)
		t += s.zw(0.075, 0.1)
	s.stimme(0.0, 1.05, _hz(55), _hz(55), 0.16, &"u", 0.3, 1.2, 0.0, 0.3)
	s.stimme(0.0, 1.05, _hz(62), _hz(62), 0.11, &"o", 0.35, 1.2, 0.0, 0.3)
	s.korn(0.15, 0.7, 26, 4500.0, 9000.0, 0.002, 0.006, 0.035)
	s.hall(0.48, 1.4, 0.55)


## Stärkung: Trommel und zwei Hörner, die sich aufschwingen.
func _k_buff(s: Spur, _v: int) -> void:
	s.trommel(0.0, 73.0, 0.45, 0.25)
	s.blech(0.0, 0.52, _hz(50), 0.27, 0.07, _hz(57))
	s.blech(s.zw(0.005, 0.02), 0.5, _hz(57) * 1.004, 0.2, 0.09, _hz(64))
	s.hieb(0.0, 0.45, 0.14, 500.0, 4200.0, 3000.0, 1.8, 0.7)
	s.saite(s.zw(0.23, 0.25), _hz(76), 0.19, 0.42, 0.6)
	s.saite(s.zw(0.3, 0.33), _hz(81), 0.19, 0.4, 0.6)
	s.hall(0.32, 0.95, 0.5)


## Schwächung: sinkende, wankende Stimmen und eine verstimmte Saite.
func _k_debuff(s: Spur, _v: int) -> void:
	var j := s.streu(0.04)
	s.trommel(0.0, 50.0, 0.3, 0.3)
	s.stimme(0.0, 0.62, _hz(58) * j, _hz(46) * j, 0.32, &"o", 0.02, 0.8, 0.35, 0.25)
	s.stimme(0.0, 0.62, _hz(52) * j, _hz(39) * j, 0.3, &"u", 0.03, 0.8, 0.35, 0.25)
	s.saite(0.0, _hz(57) * j, 0.2, 0.4, 0.3)
	s.saite(s.zw(0.015, 0.03), _hz(57) * j * 0.94, 0.18, 0.4, 0.3)
	s.hieb(0.0, 0.5, 0.16, 3000.0, 900.0, 350.0, 2.5, 0.15, 0.7)
	s.hall(0.35, 0.85, 0.3)


## Schutzwall: Stein schiebt sich hoch, der Schild klingt.
func _k_schutzwall(s: Spur, _v: int) -> void:
	s.trommel(0.0, 46.0, 0.75, 0.36)
	s.kontakt(0.0, 900.0, 0.02, 0.4)
	s.rauschen(0.0, 0.5, 0.2, Spur.BAND, 500.0, 900.0, 1.4, 0.1, 0.5, 1.3, 0.12)
	s.korn(0.0, 0.45, 54, 200.0, 1200.0, 0.004, 0.016, 0.11)
	var t := 0.02
	for i in 6:
		s.koerper(t, &"stein", s.zw(110.0, 290.0), 0.22, 0.1, 0.45)
		t += s.zw(0.028, 0.055)
	s.stimme(0.05, 0.75, _hz(38), _hz(38), 0.22, &"o", 0.08, 0.9, 0.0, 0.2)
	s.koerper(0.25, &"metall", 392.0, 0.13, 0.75, 0.45)
	s.hall(0.38, 1.25, 0.45)


## Verteidigen: Schild hoch — Holz, Leder, ein leises Klirren.
func _k_verteidigen(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 1100.0, 0.012, 0.28)
	s.koerper(0.0, &"holz", s.zw(135.0, 175.0), 0.5, 0.12, 0.35)
	s.ton(0.0, 0.14, 140.0, 78.0, 0.45)
	s.knarren(0.01, 0.1, 70.0, 120.0, 0.1, s.zw(440.0, 660.0))
	s.koerper(s.zw(0.028, 0.055), &"metall", s.zw(690.0, 840.0), 0.09, 0.18, 0.6)
	s.verzerren(1.6)
	s.hall(0.18, 0.4, 0.4)


## Beschwörung: ein Grollen steigt herauf, eine Totenglocke.
func _k_beschwoerung(s: Spur, _v: int) -> void:
	s.hieb(0.0, 1.0, 0.28, 130.0, 1700.0, 900.0, 3.0, 0.65, 0.8)
	s.stimme(0.0, 1.0, _hz(34), _hz(38), 0.34, &"o", 0.25, 1.6, 0.5, 0.2)
	s.stimme(0.1, 0.9, _hz(46), _hz(50), 0.24, &"u", 0.3, 1.6, 0.3, 0.2)
	s.knister(0.3, 0.6, 26, 0.09)
	s.kontakt(0.85, 1200.0, 0.02, 0.2)
	s.koerper(0.85, &"glocke", _hz(50), 0.26, 0.5, 0.55)
	s.trommel(0.85, 46.0, 0.5, 0.36)
	s.hall(0.45, 1.5, 0.4)


## Ein Held fällt: Körper und Rüstung schlagen auf, ein Klagegesang.
func _k_tod(s: Spur, _v: int) -> void:
	s.trommel(0.0, 52.0, 0.75, 0.28)
	s.kontakt(0.0, 800.0, 0.02, 0.4)
	s.korn(0.0, 0.1, 12, 400.0, 1800.0, 0.004, 0.012, 0.18)
	s.ton(s.zw(0.1, 0.13), 0.2, 100.0, 45.0, 0.4)
	s.koerper(0.12, &"metall", 820.0, 0.07, 0.3, 0.6)
	s.stimme(0.05, 0.55, _hz(53), _hz(52), 0.24, &"o", 0.04, 0.9, 0.1, 0.25)
	s.stimme(0.06, 0.54, _hz(50), _hz(49), 0.22, &"o", 0.05, 0.9, 0.1, 0.25)
	s.stimme(0.45, 0.9, _hz(49), _hz(47), 0.28, &"u", 0.08, 1.1, 0.1, 0.3)
	s.stimme(0.46, 0.89, _hz(44), _hz(42), 0.26, &"u", 0.1, 1.1, 0.1, 0.3)
	s.hall(0.45, 1.4, 0.3)


## Gegner zerfällt: letzter Atem, Knochen, Staub.
func _k_gegner_besiegt(s: Spur, _v: int) -> void:
	var j := s.streu(0.14)
	s.hieb(0.0, 0.42, 0.34, 2200.0 * j, 900.0, 170.0, 1.2, 0.08, 1.0)
	s.trommel(s.zw(0.03, 0.065), 55.0 * j, 0.65, 0.3)
	s.stimme(0.0, 0.36, 170.0 * j, 70.0 * j, 0.22, &"o", 0.01, 0.4, 0.6, 0.5)
	for i in 10:
		var t := s.zw(0.03, 0.26)
		s.koerper(t, &"holz", s.zw(300.0, 1500.0), s.zw(0.04, 0.1), s.zw(0.03, 0.08), 0.5)
	s.korn(0.05, 0.3, 30, 600.0, 3200.0, 0.003, 0.012, 0.08)
	s.hall(0.28, 0.75, 0.35)


## Wiederbelebung: Chor setzt nacheinander ein, Harfe, Glocke.
func _k_wiederbelebung(s: Spur, _v: int) -> void:
	s.hieb(0.0, 1.1, 0.13, 300.0, 5200.0, 3500.0, 1.5, 0.7, 0.6)
	for note: Array in [[50, 0.0], [57, 0.15], [62, 0.3], [66, 0.45]]:
		var f := _hz(note[0])
		var t: float = note[1]
		s.stimme(t, 1.65 - t, f, f, 0.18, &"a", 0.12, 1.8, 0.0, 0.2)
	var tk := 0.1
	for n: int in [62, 66, 69, 74, 78, 81, 86]:
		s.saite(tk, _hz(n), 0.18, 1.0, 0.5, s.zw(0.14, 0.3))
		tk += s.zw(0.075, 0.098)
	s.koerper(0.75, &"glocke", _hz(74), 0.14, 0.9, 0.5)
	s.hall(0.5, 1.8, 0.55)


## Aufladung: ein anschwellender Gesang, Wirbel, immer dichteres Knistern.
func _k_aufladung(s: Spur, _v: int) -> void:
	s.stimme(0.0, 0.88, _hz(31), _hz(50), 0.4, &"o", 0.35, 2.0, 0.6, 0.15)
	s.stimme(0.0, 0.88, _hz(43), _hz(62), 0.22, &"a", 0.5, 2.0, 0.3, 0.2)
	s.hieb(0.0, 0.88, 0.26, 200.0, 3600.0, 3000.0, 3.5, 0.92, 1.0)
	s.knister(0.25, 0.62, 44, 0.15, 0.45)
	s.ton(0.0, 0.87, 55.0, 130.0, 0.14, 0.3, 2.0)
	s.hall(0.2, 0.6, 0.45)


## Bannwelle: Sog, dann die Welle mit Glockenschlag.
func _k_bannwelle(s: Spur, _v: int) -> void:
	s.hieb(0.0, 0.25, 0.26, 300.0, 1800.0, 2600.0, 3.0, 0.9)
	var t := 0.22
	s.trommel(t, 40.0, 0.75, 0.8)
	s.hieb(t, 0.85, 0.5, 2900.0, 900.0, 150.0, 1.6, 0.06, 0.8)
	s.ton(t, 0.85, 135.0, 34.0, 0.4, 0.004, 0.82, 0.4)
	s.koerper(t, &"glocke", _hz(61), 0.18, 0.85, 0.5)
	s.stimme(t, 0.65, 440.0, 196.0, 0.14, &"a", 0.01, 0.7)
	s.stimme(t, 0.65, 452.0, 203.0, 0.11, &"e", 0.01, 0.7)
	s.hall(0.45, 1.4, 0.4)


## Flucht: hastige Stiefel und Stoff, die sich entfernen.
func _k_flucht(s: Spur, _v: int) -> void:
	var t := 0.0
	for i in 4:
		var a := 1.0 - i * 0.19
		s.kontakt(t, s.zw(1200.0, 1900.0), 0.01, 0.28 * a)
		s.rauschen(t, 0.04, 0.3 * a, Spur.TIEF, 1700.0, 400.0, 0.8, 0.001, 0.038, 0.8)
		s.ton(t, 0.055, s.zw(125.0, 150.0), 68.0, 0.45 * a)
		s.korn(t, 0.04, 6, 2000.0, 5000.0, 0.002, 0.005, 0.08 * a)
		t += s.zw(0.07, 0.088)
	s.hieb(0.05, 0.45, 0.2, 2400.0, 1100.0, 330.0, 1.2, 0.2, 0.7)
	s.korn(0.0, 0.35, 34, 500.0, 2000.0, 0.004, 0.014, 0.06)
	s.hall(0.25, 0.55, 0.4)


# --- Baupläne: Dungeon und Beute --------------------------------------------------------

## Truhe: Riegel, knarrender Deckel, Anschlag, Münzen.
func _k_truhe(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 3500.0, 0.003, 0.18)
	s.koerper(0.0, &"metall", s.zw(1150.0, 1350.0), 0.09, 0.1, 0.8)
	s.knarren(0.04, 0.24, s.zw(30.0, 40.0), s.zw(65.0, 85.0), 0.3, s.zw(780.0, 980.0))
	var t := s.zw(0.26, 0.29)
	s.kontakt(t, 900.0, 0.014, 0.33)
	s.koerper(t, &"holz", s.zw(100.0, 122.0), 0.55, 0.22, 0.35)
	s.ton(t, 0.2, 130.0, 58.0, 0.35)
	_muenzen(s, t + 0.03, 4, 0.13, 0.09)
	s.koerper(t + 0.07, &"glocke", _hz(74), 0.1, 0.55, 0.5)
	s.saite(t + 0.08, _hz(81), 0.17, 0.55, 0.6)
	s.hall(0.38, 0.95, 0.5)


## Schrein: ferne Glocken und gesummter Grund.
func _k_schrein(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 900.0, 0.02, 0.1)
	s.koerper(0.0, &"glocke", _hz(50), 0.26, 1.5, 0.5)
	s.koerper(0.11, &"glocke", _hz(69), 0.13, 1.3, 0.45)
	s.koerper(0.24, &"glocke", _hz(76), 0.085, 1.1, 0.45)
	s.stimme(0.0, 1.5, _hz(50), _hz(50), 0.13, &"u", 0.45, 2.0, 0.0, 0.25)
	s.stimme(0.0, 1.5, _hz(57), _hz(57), 0.1, &"o", 0.55, 2.0, 0.0, 0.25)
	s.hall(0.55, 1.9, 0.5)


## Opferstein: Rahmentrommel, tiefer Sprechgesang, Flüstern.
func _k_opferstein(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 700.0, 0.02, 0.33)
	s.trommel(0.0, 55.0, 0.6, 0.5)
	s.koerper(0.0, &"stein", 165.0, 0.3, 0.25, 0.4)
	s.stimme(0.1, 1.2, _hz(38), _hz(37), 0.32, &"o", 0.3, 1.7, 0.25, 0.2)
	s.stimme(0.12, 1.18, _hz(44), _hz(43), 0.2, &"u", 0.35, 1.7, 0.2, 0.2)
	s.stimme(0.14, 1.15, _hz(50), _hz(49), 0.24, &"o", 0.4, 1.7, 0.2, 0.25)
	s.stimme(0.2, 1.0, 100.0, 95.0, 0.14, &"e", 0.4, 1.0, 0.0, 1.0)
	s.trommel(0.52, 49.0, 0.38, 0.4)
	s.hall(0.45, 1.6, 0.35)


## Rastlager: Lagerfeuer und ein paar Griffe auf der Laute.
func _k_rastlager(s: Spur, _v: int) -> void:
	s.rauschen(0.0, 1.1, 0.045, Spur.BAND, 350.0, 750.0, 0.8, 0.42, 1.2, 0.8, 0.08)
	s.knister(0.05, 1.0, 28, 0.06)
	s.saite(0.14, _hz(50), 0.26, 1.0, 0.35)
	s.saite(s.zw(0.19, 0.2), _hz(57), 0.21, 1.0, 0.35)
	s.saite(s.zw(0.24, 0.26), _hz(62), 0.19, 0.9, 0.35)
	s.saite(0.47, _hz(69), 0.14, 0.68, 0.4)
	s.saite(0.63, _hz(74), 0.13, 0.52, 0.4)
	s.hall(0.4, 1.2, 0.4)


## Mimic: der Deckel schnappt, Zähne klappern, Knurren.
func _k_mimic(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 1900.0, 0.012, 0.45)
	s.koerper(0.0, &"holz", 105.0, 0.65, 0.2, 0.4)
	s.ton(0.0, 0.2, 165.0, 52.0, 0.5)
	var t := 0.02
	for i in 4:
		s.kontakt(t, 4000.0, 0.003, 0.22)
		s.koerper(t, &"stein", s.zw(1300.0, 2400.0), 0.15, 0.04, 0.8)
		t += s.zw(0.027, 0.044)
	s.stimme(0.11, 0.64, 88.0, 58.0, 0.55, &"o", 0.05, 0.8, 1.0, 0.25)
	s.stimme(0.12, 0.62, 133.0, 87.0, 0.26, &"e", 0.06, 0.75, 1.0, 0.35)
	s.verzerren(0.8)
	s.hall(0.28, 0.75, 0.35)


## Schmiede: Hammer auf Amboss, der Hammer federt nach.
func _k_schmiede(s: Spur, v: int) -> void:
	var j := 1.0 + (v - 1) * 0.025
	s.kontakt(0.0, 3500.0, 0.006, 0.55)
	s.ton(0.0, 0.13, 205.0, 78.0, 0.4)
	s.koerper(0.0, &"metall", 820.0 * j, 0.3, 0.62, 0.75)
	s.koerper(0.0, &"stab", 1760.0 * j, 0.15, 0.55, 0.8)
	var t := s.zw(0.095, 0.14)
	s.kontakt(t, 4000.0, 0.004, 0.2)
	s.koerper(t, &"metall", 830.0 * j, 0.08, 0.3, 0.8)
	s.rauschen(0.02, 0.32, 0.035, Spur.HOCH, 6000.0, 4000.0, 0.7, 0.02, 0.3, 0.9)
	s.hall(0.26, 0.85, 0.65)


# --- Baupläne: Höhepunkte --------------------------------------------------------

## Vernichtender Treffer: Krachen, Bersten, Trümmer.
func _k_vernichtend(s: Spur, _v: int) -> void:
	s.hieb(0.0, 0.05, 0.24, 700.0, 3000.0, 2000.0, 1.2, 0.85)
	var t := 0.038
	s.kontakt(t, 1800.0, 0.03, 0.9)
	s.trommel(t, 34.0, 1.0, 0.9)
	s.ton(t, 1.1, 125.0, 27.0, 0.55, 0.002, 1.1, 0.5)
	s.rauschen(t, 0.62, 0.42, Spur.TIEF, 2400.0, 90.0, 0.8, 0.002, 0.6, 0.9)
	var tk := t
	for i in 3:
		tk += s.zw(0.012, 0.032)
		s.kontakt(tk, s.zw(1200.0, 3000.0), 0.005, 0.45)
		s.koerper(tk, &"stein", s.zw(250.0, 620.0), 0.28, 0.08, 0.7)
	s.koerper(t, &"metall", 520.0, 0.13, 0.9, 0.6)
	for i in 20:
		var td := t + 0.08 + pow(s.rng.randf(), 1.4) * 0.6
		s.koerper(td, &"stein", s.zw(150.0, 950.0), s.zw(0.05, 0.17), s.zw(0.03, 0.08), 0.5)
	s.korn(t + 0.05, 0.62, 40, 300.0, 2100.0, 0.004, 0.02, 0.13)
	s.trommel(t + 0.11, 30.0, 0.55, 0.55)
	s.verzerren(1.0)
	s.hall(0.4, 1.6, 0.32)


## Entfesselte Aufladung: Explosion mit Aufschrei.
func _k_entfesselt(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 2200.0, 0.022, 0.95)
	s.trommel(0.0, 36.0, 1.0, 0.9)
	s.ton(0.0, 1.1, 155.0, 27.0, 0.55, 0.002, 1.05, 0.4)
	s.hieb(0.0, 0.85, 0.55, 3600.0, 900.0, 100.0, 0.9, 0.03, 1.0)
	s.stimme(0.0, 0.55, 110.0, 48.0, 0.42, &"a", 0.005, 0.6, 1.0, 0.5)
	s.knister(0.0, 0.8, 70, 0.22)
	for i in 18:
		var t := 0.05 + pow(s.rng.randf(), 1.4) * 0.72
		s.koerper(t, &"stein", s.zw(120.0, 1200.0), s.zw(0.05, 0.15), s.zw(0.03, 0.09), 0.55)
	s.verzerren(1.3)
	s.hall(0.4, 1.6, 0.32)


## Phasenwechsel: Brüllen, dann ein Moll-Schlag der Hörner.
func _k_boss_phase(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 900.0, 0.02, 0.4)
	s.trommel(0.0, 40.0, 0.8, 0.42)
	s.stimme(0.02, 1.25, 62.0, 96.0, 0.62, &"o", 0.14, 1.9, 1.0, 0.25)
	s.stimme(0.03, 1.22, 93.0, 134.0, 0.38, &"a", 0.18, 1.9, 1.0, 0.35)
	s.stimme(0.05, 1.15, 124.0, 170.0, 0.17, &"e", 0.2, 1.6, 0.8, 0.6)
	for note: int in [50, 53, 57, 62]:
		s.blech(0.45 + s.zw(0.0, 0.022), 1.0, _hz(note), 0.17, 0.035)
	s.trommel(0.45, 37.0, 0.8, 0.55)
	s.koerper(0.45, &"metall", 230.0, 0.11, 1.0, 0.55)
	s.verzerren(0.6)
	s.hall(0.38, 1.6, 0.4)


## Boss-Auftritt: ein großer Gong, die hohen Teiltöne blühen erst auf.
func _k_boss_auftritt(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 500.0, 0.03, 0.33)
	s.ton(0.0, 0.32, 92.0, 55.0, 0.5)
	for t: Array in [[55.0, 0.3, 1.9, 0.004], [82.4, 0.4, 1.8, 0.004], [83.3, 0.28, 1.7, 0.006],
			[124.0, 0.3, 1.6, 0.01], [165.7, 0.27, 1.5, 0.02], [167.1, 0.18, 1.4, 0.03],
			[217.0, 0.25, 1.3, 0.05], [221.0, 0.15, 1.2, 0.07], [296.0, 0.21, 1.15, 0.08],
			[351.0, 0.13, 1.05, 0.1], [437.0, 0.14, 0.95, 0.12], [523.0, 0.09, 0.85, 0.13],
			[611.0, 0.1, 0.75, 0.14], [797.0, 0.07, 0.65, 0.15], [934.0, 0.06, 0.55, 0.16],
			[1290.0, 0.035, 0.45, 0.18]]:
		var mitten := 1.0 if float(t[0]) < 250.0 else 1.8
		s.mode(0.0, float(t[0]) * s.streu(0.004), float(t[1]) * mitten, t[2], t[3])
	s.rauschen(0.02, 0.55, 0.06, Spur.BAND, 900.0, 2200.0, 1.0, 0.15, 0.4, 0.8)
	s.stimme(0.06, 1.25, _hz(26), _hz(26), 0.18, &"o", 0.35, 2.0, 0.4, 0.1)
	s.verzerren(0.3)
	s.hall(0.45, 2.0, 0.35)


## Boss-Tod: Todesschrei, Einsturz, dann steigen Glocken und Chor auf.
func _k_boss_tod(s: Spur, _v: int) -> void:
	s.kontakt(0.0, 1500.0, 0.03, 0.85)
	s.trommel(0.0, 34.0, 1.0, 1.2)
	s.ton(0.0, 2.1, 175.0, 24.0, 0.55, 0.002, 2.2, 1.1)
	s.stimme(0.02, 1.3, 150.0, 45.0, 0.55, &"o", 0.03, 1.6, 1.0, 0.3)
	s.stimme(0.03, 1.2, 225.0, 70.0, 0.26, &"a", 0.04, 1.5, 0.8, 0.45)
	s.rauschen(0.0, 1.45, 0.4, Spur.TIEF, 2600.0, 70.0, 0.9, 0.002, 1.3, 1.0)
	for i in 36:
		var t := 0.05 + pow(s.rng.randf(), 1.3) * 1.25
		s.koerper(t, &"stein", s.zw(90.0, 800.0), s.zw(0.06, 0.19), s.zw(0.04, 0.12), 0.5)
		if i % 3 == 0:
			s.kontakt(t, s.zw(600.0, 2500.0), 0.006, 0.18)
	s.korn(0.1, 1.2, 64, 250.0, 1800.0, 0.004, 0.02, 0.09)
	s.trommel(0.48, 31.0, 0.6, 0.8)
	s.verzerren(0.8)
	var tg := 0.62
	for note: int in [62, 69, 74, 76, 81, 86]:
		s.koerper(tg, &"glocke", _hz(note), 0.07, 1.5, 0.4)
		tg += s.zw(0.11, 0.15)
	s.stimme(0.8, 1.9, _hz(62), _hz(62), 0.1, &"a", 0.7, 2.0, 0.0, 0.2)
	s.stimme(0.9, 1.8, _hz(69), _hz(69), 0.08, &"a", 0.7, 2.0, 0.0, 0.2)
	s.hall(0.45, 2.3, 0.4)


## Pauke mit Fell und Schlägel.
func _pauke(s: Spur, ab: float, amp: float) -> void:
	s.kontakt(ab, 900.0, 0.012, amp * 0.3)
	s.trommel(ab, _hz(38), amp, 0.55)


## Level-Aufstieg: Harfe und Hörner A–D–E–A, dann der D-Dur-Akkord mit Becken.
func _k_level_up(s: Spur, _v: int) -> void:
	_pauke(s, 0.0, 0.5)
	for n: Array in [[0.0, 57, 0.12], [0.13, 62, 0.12], [0.26, 64, 0.12], [0.39, 69, 0.27]]:
		var t: float = n[0]
		s.saite(t, _hz(n[1]), 0.3, 0.7, 0.65)
		s.blech(t, n[2], _hz(n[1]), 0.3, 0.018)
		s.blech(t + 0.012, n[2], _hz(n[1]) * 1.005, 0.18, 0.022)
	_pauke(s, 0.39, 0.42)
	_pauke(s, 0.68, 0.8)
	for note: int in [50, 62, 69, 74, 78]:
		s.blech(0.68 + s.zw(0.0, 0.02), 1.18, _hz(note), 0.17, 0.022)
	s.blech(0.695, 1.15, _hz(74) * 1.006, 0.1, 0.03)
	var ts := 0.68
	for note: int in [62, 69, 74, 78, 81]:
		s.saite(ts, _hz(note), 0.17, 1.2, 0.6)
		ts += s.zw(0.014, 0.022)
	s.rauschen(0.45, 0.23, 0.07, Spur.HOCH, 2500.0, 6000.0, 0.7, 0.22, 0.02, 0.8)
	s.becken(0.68, 0.16, 1.15)
	for glocke: Array in [[0.82, 81], [0.93, 86], [1.04, 90]]:
		s.koerper(glocke[0], &"stab", _hz(glocke[1]), 0.12, 0.85, 0.55)
	s.hall(0.32, 1.6, 0.55)


## Seltener Fund: große Glocke, Harfe und Glockenspiel D–A–Fis–H–E, Chor.
func _k_seltener_fund(s: Spur, _v: int) -> void:
	s.trommel(0.0, 55.0, 0.5, 0.38)
	s.koerper(0.0, &"glocke", _hz(50), 0.34, 1.9, 0.55)
	s.hieb(0.0, 0.46, 0.07, 400.0, 6500.0, 5000.0, 2.0, 0.9, 0.4)
	for note: Array in [[0.0, 74], [0.1, 81], [0.2, 78], [0.3, 83], [0.44, 88]]:
		s.saite(note[0], _hz(note[1]), 0.3, 1.3, 0.65, s.zw(0.14, 0.28))
		s.koerper(note[0], &"stab", _hz(note[1]), 0.11, 1.2, 0.55)
	for note: int in [50, 57, 64, 66]:
		s.stimme(0.44, 1.45, _hz(note), _hz(note), 0.11, &"a", 0.3, 1.8, 0.0, 0.25)
	for i in 24:
		s.koerper(s.zw(0.5, 1.5), &"glas", s.zw(2500.0, 5500.0), s.zw(0.008, 0.03), s.zw(0.08, 0.26), 0.6)
	s.hall(0.48, 2.0, 0.65)


## Schatzkarte: Pergament entrollt sich, rätselhaftes E–F–H auf der Laute.
func _k_schatzkarte(s: Spur, _v: int) -> void:
	s.korn(0.0, 0.24, 56, 1300.0, 4800.0, 0.003, 0.014, 0.13)
	s.rauschen(0.0, 0.22, 0.05, Spur.BAND, 900.0, 2400.0, 0.8, 0.08, 0.18, 0.9)
	for note: Array in [[0.24, 76, 0.34], [0.38, 77, 0.3], [0.53, 83, 0.34], [0.72, 64, 0.3],
			[0.735, 71, 0.24]]:
		s.saite(note[0], _hz(note[1]), note[2], 0.8, 0.55, s.zw(0.12, 0.25))
	s.trommel(0.72, _hz(40), 0.33, 0.3)
	s.koerper(0.72, &"glocke", _hz(64), 0.08, 0.75, 0.45)
	s.stimme(0.72, 0.76, _hz(40), _hz(40), 0.24, &"o", 0.05, 0.95, 0.0, 0.2)
	s.hall(0.48, 1.6, 0.5)


# --- Synthese ------------------------------------------------------------------

## Leinwand eines Klangs: Schichten werden addiert, am Ende Hall, Sättigung,
## Lautheit und 16 Bit. Alle Zeiten in Sekunden.
class Spur:
	const TIEF := 0
	const BAND := 1
	const HOCH := 2
	## Abfall einer Hüllkurve: so viele Zeitkonstanten bis -60 dB.
	const AB := 6.9078
	## Eigenschwingungen je Stoff: [Frequenzverhältnis, Stärke, Anteil am
	## Ausklang]. Unharmonisch, hohe Teiltöne sterben früher.
	const STOFFE := {
		&"metall": [[1.0, 1.0, 1.0], [1.593, 0.8, 0.9], [2.135, 0.9, 0.85], [2.295, 0.5, 0.8],
			[2.917, 0.7, 0.7], [3.598, 0.55, 0.6], [4.317, 0.5, 0.5], [5.405, 0.4, 0.42],
			[6.79, 0.3, 0.34], [8.31, 0.22, 0.26], [10.12, 0.16, 0.2]],
		&"glocke": [[0.5, 0.45, 1.0], [1.0, 0.9, 0.85], [1.183, 0.75, 0.7], [1.506, 0.45, 0.55],
			[2.0, 1.0, 0.5], [2.514, 0.35, 0.35], [2.662, 0.3, 0.32], [3.011, 0.3, 0.28],
			[4.166, 0.22, 0.2], [5.433, 0.14, 0.14]],
		&"holz": [[1.0, 1.0, 1.0], [2.572, 0.55, 0.5], [4.644, 0.35, 0.32], [6.984, 0.2, 0.22],
			[9.7, 0.1, 0.16]],
		&"stein": [[1.0, 1.0, 1.0], [1.37, 0.8, 0.8], [1.93, 0.7, 0.7], [2.41, 0.55, 0.6],
			[3.13, 0.4, 0.45], [3.92, 0.3, 0.35], [5.21, 0.2, 0.25]],
		&"glas": [[1.0, 1.0, 1.0], [2.32, 0.65, 0.7], [4.25, 0.45, 0.45], [6.63, 0.28, 0.3],
			[9.38, 0.18, 0.2]],
		&"muenze": [[1.0, 0.8, 1.0], [1.48, 0.5, 0.7], [1.93, 1.0, 0.85], [2.74, 0.7, 0.6],
			[3.41, 0.5, 0.45], [0.41, 0.3, 0.3]],
		&"fell": [[1.0, 1.0, 1.0], [1.593, 0.6, 0.6], [2.135, 0.45, 0.45], [2.295, 0.3, 0.4],
			[2.653, 0.3, 0.3], [2.917, 0.2, 0.3], [3.598, 0.15, 0.2]],
		&"stab": [[1.0, 1.0, 1.0], [2.756, 0.35, 0.45], [5.404, 0.15, 0.22], [8.933, 0.05, 0.12]],
	}
	## Formanten der Stimme: [Frequenz, Bandbreite, Stärke].
	const VOKALE := {
		&"a": [[730.0, 90.0, 1.0], [1090.0, 110.0, 0.55], [2440.0, 170.0, 0.28]],
		&"o": [[460.0, 80.0, 1.0], [820.0, 100.0, 0.45], [2830.0, 170.0, 0.08]],
		&"u": [[330.0, 70.0, 1.0], [710.0, 100.0, 0.28], [2530.0, 170.0, 0.05]],
		&"e": [[530.0, 80.0, 0.8], [1840.0, 120.0, 0.6], [2480.0, 170.0, 0.3]],
	}

	var d := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	var tafel := PackedFloat32Array()

	func anlegen(dauer: float, rauschtafel: PackedFloat32Array, saat: int) -> void:
		d.resize(maxi(1, int(dauer * MIX_RATE)))
		tafel = rauschtafel
		rng.seed = saat

	## Zufälliger Faktor um 1 (±anteil).
	func streu(anteil: float) -> float:
		return rng.randf_range(1.0 - anteil, 1.0 + anteil)

	func zw(a: float, b: float) -> float:
		return rng.randf_range(a, b)

	## Sinus, gleitet in `gleit` Sekunden von f0 auf f1 (0 = ganze Dauer): nur
	## für den Druck im Bass. `an` = Anstieg, `abk` = Abklingen (0 = Dauer).
	func ton(ab: float, dauer: float, f0: float, f1: float, amp: float, an := 0.002,
			abk := 0.0, gleit := 0.0) -> void:
		var start := int(ab * MIX_RATE)
		var n := mini(int(dauer * MIX_RATE), d.size() - start)
		if n <= 0:
			return
		var n_an := maxi(1, int(an * MIX_RATE))
		var n_aus := maxi(1, mini(n / 4, int(0.012 * MIX_RATE)))
		var faktor := exp(-AB / ((abk if abk > 0.0 else dauer) * MIX_RATE))
		var n_gleit := maxi(1, int((gleit if gleit > 0.0 else dauer) * MIX_RATE))
		var w := TAU * f0 / MIX_RATE
		var q := pow(f1 / f0, 1.0 / n_gleit)
		var ph := 0.0
		var huelle := amp
		for i in n:
			var a := huelle
			if i < n_an:
				a *= float(i) / n_an
			else:
				huelle *= faktor
			if i >= n - n_aus:
				a *= float(n - i) / n_aus
			d[start + i] += sin(ph) * a
			ph += w
			if i < n_gleit:
				w *= q

	## Eine gedämpfte Eigenschwingung mit zufälliger Phase.
	func mode(ab: float, hz: float, amp: float, abk: float, an := 0.0004) -> void:
		var start := int(ab * MIX_RATE)
		var n := mini(int(abk * MIX_RATE), d.size() - start)
		if n <= 2 or hz >= MIX_RATE * 0.46 or hz < 15.0:
			return
		var r := exp(-AB / (abk * MIX_RATE))
		var w := TAU * hz / MIX_RATE
		var k1 := 2.0 * r * cos(w)
		var k2 := r * r
		var phase := rng.randf_range(-0.6, 0.6)
		if rng.randf() < 0.5:
			phase += PI
		var y0 := amp * sin(phase)
		var y1 := amp * r * sin(w + phase)
		var n_an := maxi(2, int(an * MIX_RATE))
		for i in n:
			if i < n_an:
				d[start + i] += y0 * i / n_an
			else:
				d[start + i] += y0
			var y := k1 * y1 - k2 * y0
			y0 = y1
			y1 = y

	## Angeschlagener Körper aus einem Stoff: jeder Teilton mit eigener
	## Verstimmung, Stärke und Dauer, teils als schwebendes Paar. `haerte`
	## 0 = weicher Schlägel (dumpf), 1 = hart.
	func koerper(ab: float, stoff: StringName, grund: float, amp: float, abk: float,
			haerte := 0.6, an := 0.0004) -> void:
		var verstimmung := 0.006 if stoff == &"glocke" or stoff == &"stab" else 0.03
		if stoff == &"holz" and grund > 350.0:
			verstimmung = 0.012  # Schlägel-Töne bleiben in der Stimmung
		var teile: Array = STOFFE[stoff]
		for t: Array in teile:
			var verh: float = t[0]
			var streuung := verstimmung if verh != 1.0 else verstimmung * 0.2
			var f := grund * verh * rng.randf_range(1.0 - streuung, 1.0 + streuung)
			var a := amp * float(t[1]) * rng.randf_range(0.5, 1.25) * pow(verh, haerte - 1.0)
			var dauer := abk * float(t[2]) * rng.randf_range(0.75, 1.25)
			mode(ab, f, a, dauer, an)
			if rng.randf() < 0.4:
				mode(ab, f * rng.randf_range(1.002, 1.008), a * 0.45, dauer * 0.85, an)

	## Der Berührungsmoment: ein sehr kurzer Rauschimpuls.
	func kontakt(ab: float, hell_hz: float, dauer: float, amp: float) -> void:
		rauschen(ab, dauer, amp, BAND, hell_hz, hell_hz * 0.7, 0.8, dauer * 0.15)

	## Gefiltertes Rauschen (TIEF/BAND/HOCH), Grenzfrequenz gleitet f0 » f1.
	## `amp` = ungefähre Lautstärke, unabhängig von der Bandbreite. `flattern`
	## = unruhige Lautstärke (Turbulenz), `traege` klein = langsames Flackern.
	func rauschen(ab: float, dauer: float, amp: float, art: int, f0: float, f1: float,
			guete := 0.7, an := 0.001, abk := 0.0, flattern := 0.0, traege := 0.25) -> void:
		var start := int(ab * MIX_RATE)
		var n := mini(int(dauer * MIX_RATE), d.size() - start)
		if n <= 0:
			return
		var mitte := sqrt(f0 * f1)
		var band := mitte
		if art == BAND:
			band = mitte / guete * 1.57
		elif art == HOCH:
			band = MIX_RATE * 0.5 - mitte
		var pegel := amp * clampf(sqrt(MIX_RATE * 0.5 / maxf(40.0, band)), 1.0, 9.0)
		var k := 1.0 / guete
		var m0 := 1.0 if art == HOCH else 0.0
		var m1 := k if art == BAND else (-k if art == HOCH else 0.0)
		var m2 := 1.0 if art == TIEF else (-1.0 if art == HOCH else 0.0)
		var n_an := maxi(1, int(an * MIX_RATE))
		var n_aus := maxi(1, mini(n / 4, int(0.006 * MIX_RATE)))
		var faktor := exp(-AB / ((abk if abk > 0.0 else dauer) * MIX_RATE))
		var weich := an > 0.02  # langes Anschwellen beginnt sanft
		var fc := f0
		var fq := pow(f1 / f0, 32.0 / n)
		var off := rng.randi() & 65535
		var a1 := 0.0
		var a2 := 0.0
		var a3 := 0.0
		var ic1 := 0.0
		var ic2 := 0.0
		var fl := 0.0
		var unruhe := 1.0
		var huelle := pegel
		for i in n:
			if i & 31 == 0:
				var g := tan(PI * minf(fc, MIX_RATE * 0.45) / MIX_RATE)
				a1 = 1.0 / (1.0 + g * (g + k))
				a2 = g * a1
				a3 = g * a2
				fc *= fq
				if flattern > 0.0:
					fl += traege * (rng.randf_range(-1.0, 1.0) - fl)
					unruhe = maxf(0.0, 1.0 + flattern * fl * 2.0)
			var v0 := tafel[(off + i) & 65535]
			var v3 := v0 - ic2
			var v1 := a1 * ic1 + a2 * v3
			var v2 := ic2 + a2 * ic1 + a3 * v3
			ic1 = 2.0 * v1 - ic1
			ic2 = 2.0 * v2 - ic2
			var a := huelle * unruhe
			if i < n_an:
				var t := float(i) / n_an
				a *= t * t if weich else t
			else:
				huelle *= faktor
			if i >= n - n_aus:
				a *= float(n - i) / n_aus
			d[start + i] += (m0 * v0 + m1 * v1 + m2 * v2) * a

	## Bewegte Luft (Hieb, Wirbel): Band-Rauschen, dessen Höhe f0 » fm » f1
	## folgt und bei `gipfel` (0..1) am lautesten ist, mit Turbulenz.
	func hieb(ab: float, dauer: float, amp: float, f0: float, fm: float, f1: float,
			guete: float, gipfel := 0.6, flattern := 0.35) -> void:
		var start := int(ab * MIX_RATE)
		var n := mini(int(dauer * MIX_RATE), d.size() - start)
		if n <= 64:
			return
		var ng := clampi(int(n * gipfel), 1, n - 1)
		var q1 := pow(fm / f0, 32.0 / ng)
		var q2 := pow(f1 / fm, 32.0 / (n - ng))
		var pegel := amp * clampf(sqrt(MIX_RATE * 0.5 / maxf(40.0, fm / guete * 1.57)), 1.0, 9.0)
		var k := 1.0 / guete
		var fc := f0
		var off := rng.randi() & 65535
		var a1 := 0.0
		var a2 := 0.0
		var a3 := 0.0
		var ic1 := 0.0
		var ic2 := 0.0
		var fl := 0.0
		var unruhe := 1.0
		for i in n:
			if i & 31 == 0:
				var g := tan(PI * minf(fc, MIX_RATE * 0.45) / MIX_RATE)
				a1 = 1.0 / (1.0 + g * (g + k))
				a2 = g * a1
				a3 = g * a2
				fc *= q1 if i < ng else q2
				fl += 0.3 * (rng.randf_range(-1.0, 1.0) - fl)
				unruhe = maxf(0.0, 1.0 + flattern * fl * 2.0)
			var v3 := tafel[(off + i) & 65535] - ic2
			var v1 := a1 * ic1 + a2 * v3
			var v2 := ic2 + a2 * ic1 + a3 * v3
			ic1 = 2.0 * v1 - ic1
			ic2 = 2.0 * v2 - ic2
			var a := 0.0
			if i < ng:
				var t := float(i) / ng
				a = t * t
			else:
				var u := float(n - i) / (n - ng)
				a = u * sqrt(u)
			d[start + i] += k * v1 * a * pegel * unruhe

	## Körnung (Leder, Pergament, Sand, Geröll): viele winzige Rauschstöße.
	func korn(ab: float, dauer: float, anzahl: int, f_lo: float, f_hi: float, l_lo: float,
			l_hi: float, amp: float, dichte := 1.0) -> void:
		for i in anzahl:
			var t := pow(rng.randf(), dichte) * dauer
			var f := f_lo * pow(f_hi / f_lo, rng.randf())
			var l := rng.randf_range(l_lo, l_hi)
			rauschen(ab + t, l, amp * rng.randf_range(0.35, 1.0), BAND, f, f * rng.randf_range(0.8, 1.15),
				1.5, l * 0.15)

	## Prasseln: viele leise Knackser, wenige laute, manche doppelt.
	func knister(ab: float, dauer: float, anzahl: int, amp: float, dichte := 1.2) -> void:
		for i in anzahl:
			var t := ab + pow(rng.randf(), dichte) * dauer
			var f := 900.0 * pow(6.5, rng.randf())
			var a := amp * (0.12 + pow(rng.randf(), 2.4))
			rauschen(t, rng.randf_range(0.0012, 0.006), a, BAND, f, f, 1.8, 0.0002)
			if rng.randf() < 0.22:
				rauschen(t + rng.randf_range(0.004, 0.016), 0.002, a * 0.6, BAND, f * 1.4, f * 1.4,
					1.8, 0.0002)

	## Luftblasen in Flüssigkeit: jede steigt beim Zerplatzen in der Höhe.
	func blasen(ab: float, dauer: float, anzahl: int, f_lo: float, f_hi: float, amp: float) -> void:
		for i in anzahl:
			var t := rng.randf() * dauer
			var f := f_lo * pow(f_hi / f_lo, rng.randf())
			var l := 0.012 + 9.0 / f
			ton(ab + t, l, f, f * rng.randf_range(1.2, 1.7),
				amp * rng.randf_range(0.3, 1.0) * (1.0 - 0.5 * t / dauer), 0.0025, l)

	## Trommel: Fell mit fallender Tonhöhe und Schlägelgeräusch.
	func trommel(ab: float, hz: float, amp: float, abk: float) -> void:
		ton(ab, abk, hz * 1.7, hz, amp * 0.75, 0.002, abk, 0.045)
		koerper(ab, &"fell", hz * rng.randf_range(0.98, 1.03), amp * 0.3, abk * 0.75, 0.45, 0.002)
		rauschen(ab, 0.035, amp * 0.22, TIEF, 1200.0, 250.0, 0.8, 0.0006)

	## Becken: ein Gewirr unharmonischer Teiltöne und Zischen.
	func becken(ab: float, amp: float, abk: float) -> void:
		for i in 28:
			mode(ab, 420.0 * pow(17.0, rng.randf()), amp * rng.randf_range(0.04, 0.12),
				abk * rng.randf_range(0.35, 1.0), 0.002)
		rauschen(ab, abk, amp * 0.8, HOCH, 5500.0, 3200.0, 0.7, 0.002, abk * 0.85, 0.5)

	## Gezupfte Saite (Karplus-Strong): Laute und Harfe. `hell` 0..1,
	## `stelle` = Anrissstelle auf der Saite.
	func saite(ab: float, hz: float, amp: float, abk: float, hell := 0.5, stelle := 0.17) -> void:
		var start := int(ab * MIX_RATE)
		var n := mini(int(abk * MIX_RATE), d.size() - start)
		if n <= 0:
			return
		var daempf := 0.5 - 0.4 * hell
		var periode := MIX_RATE / hz
		var laenge := int(periode - daempf)
		var rest := periode - daempf - laenge
		if rest < 0.1:
			laenge -= 1
			rest += 1.0
		var c := (1.0 - rest) / (1.0 + rest)
		var roh := PackedFloat32Array()
		roh.resize(laenge)
		var off := rng.randi() & 65535
		var y := 0.0
		var offen := 0.15 + 0.8 * hell
		for i in laenge:
			y += offen * (tafel[(off + i) & 65535] - y)
			roh[i] = y
		var puffer := roh.duplicate()
		var abstand := maxi(1, int(stelle * laenge))
		var summe := 0.0
		for i in laenge:
			puffer[i] = roh[i] - roh[(i - abstand + laenge) % laenge]
			summe += puffer[i]
		var spitze := 0.0001
		for i in laenge:
			puffer[i] -= summe / laenge
			spitze = maxf(spitze, absf(puffer[i]))
		for i in laenge:
			puffer[i] *= amp / spitze
		var g := pow(10.0, -3.0 / (abk * hz))
		var n_aus := maxi(1, mini(n / 4, int(0.03 * MIX_RATE)))
		var p := 0
		var vorher := puffer[laenge - 1]
		var ax := 0.0
		var ay := 0.0
		for i in n:
			var aus := puffer[p]
			var tp := aus + (vorher - aus) * daempf
			vorher = aus
			var ap := c * (tp - ay) + ax
			ax = tp
			ay = ap
			puffer[p] = ap * g
			if i >= n - n_aus:
				aus *= float(n - i) / n_aus
			d[start + i] += aus
			p += 1
			if p == laenge:
				p = 0

	## Horn: Sägezahn, dessen Helligkeit mit dem Ansatz aufgeht, mit
	## Anschleifen, Vibrato, leisem Schwanken und Atem.
	func blech(ab: float, dauer: float, hz: float, amp: float, an: float, hz_ende := 0.0) -> void:
		var start := int(ab * MIX_RATE)
		var n := mini(int(dauer * MIX_RATE), d.size() - start)
		if n <= 0:
			return
		var ziel := hz_ende if hz_ende > 0.0 else hz
		var n_an := maxi(1, int(an * MIX_RATE))
		var n_aus := maxi(1, mini(n / 3, int(0.05 * MIX_RATE)))
		var faktor := exp(-AB / (dauer * 2.6 * MIX_RATE))
		var ph := rng.randf()
		var vib := rng.randf() * TAU
		var inc := hz / MIX_RATE
		var c := 0.0
		var y1 := 0.0
		var y2 := 0.0
		var huelle := amp
		for i in n:
			if i & 63 == 0:
				var zeit := float(i) / MIX_RATE
				var f := lerpf(hz, ziel, minf(1.0, 1.6 * i / n))
				f *= 1.0 - 0.035 * exp(-zeit / 0.03)
				f *= 1.0 + 0.005 * clampf((zeit - 0.18) / 0.25, 0.0, 1.0) * sin(vib + zeit * TAU * 5.3)
				inc = f * rng.randf_range(0.998, 1.002) / MIX_RATE
				var glanz := minf(1.0, float(i) / n_an) * (0.45 + 0.55 * exp(-zeit * 1.4))
				c = 1.0 - exp(-TAU * (hz * 1.5 + 2900.0 * glanz) / MIX_RATE)
			var v := 2.0 * ph - 1.0
			if ph < inc:
				var t := ph / inc
				v -= t + t - t * t - 1.0
			elif ph > 1.0 - inc:
				var t := (ph - 1.0) / inc
				v -= t * t + t + t + 1.0
			y1 += c * (v - y1)
			y2 += c * (y1 - y2)
			var a := huelle
			if i < n_an:
				a *= float(i) / n_an
			else:
				huelle *= faktor
			if i >= n - n_aus:
				a *= float(n - i) / n_aus
			d[start + i] += y2 * a
			ph += inc
			if ph >= 1.0:
				ph -= 1.0
		rauschen(ab, dauer * 0.8, amp * 0.035, BAND, hz * 4.0, ziel * 4.0, 1.0, an, dauer)

	## Holzflöte: Grundton, etwas Oktave und Atemgeräusch.
	func floete(ab: float, dauer: float, f0: float, f1: float, amp: float, an: float, abk: float) -> void:
		ton(ab, dauer, f0, f1, amp, an, abk)
		ton(ab, dauer, f0 * 2.004, f1 * 2.004, amp * 0.13, an, abk * 0.6)
		rauschen(ab, dauer, amp * 0.1, BAND, f0 * 2.0, f1 * 2.0, 6.0, an, abk, 0.6)

	## Stimme: unruhige Stimmlippen (Sägezahn) oder Hauch durch drei
	## Formanten. `rauh` = Knurren, `hauch` 1 = Flüstern.
	func stimme(ab: float, dauer: float, f0: float, f1: float, amp: float, vokal: StringName,
			an: float, abk: float, rauh := 0.0, hauch := 0.12) -> void:
		var start := int(ab * MIX_RATE)
		var n := mini(int(dauer * MIX_RATE), d.size() - start)
		if n <= 0:
			return
		var formen: Array = VOKALE[vokal]
		var k1 := [0.0, 0.0, 0.0]
		var k2 := [0.0, 0.0, 0.0]
		var st := [0.0, 0.0, 0.0]
		for i in 3:
			var freq: float = formen[i][0] * rng.randf_range(0.95, 1.05)
			var r := exp(-PI * float(formen[i][1]) / MIX_RATE)
			var w := TAU * freq / MIX_RATE
			k1[i] = 2.0 * r * cos(w)
			k2[i] = r * r
			st[i] = float(formen[i][2]) * (1.0 - r) * 2.0 * sin(w)
		var a1: float = k1[0]
		var a2: float = k1[1]
		var a3: float = k1[2]
		var b1: float = k2[0]
		var b2: float = k2[1]
		var b3: float = k2[2]
		var s1: float = st[0]
		var s2: float = st[1]
		var s3: float = st[2]
		var p1 := 0.0
		var p2 := 0.0
		var q1 := 0.0
		var q2 := 0.0
		var r1 := 0.0
		var r2 := 0.0
		var n_an := maxi(1, int(an * MIX_RATE))
		var n_aus := maxi(1, mini(n / 3, int(0.06 * MIX_RATE)))
		var faktor := exp(-AB / (abk * MIX_RATE))
		var vib := rng.randf() * TAU
		var vib_hz := rng.randf_range(4.6, 5.8)
		var grund := f0 / MIX_RATE
		var gleit := pow(f1 / f0, 64.0 / n)
		var inc := grund
		var ph := rng.randf()
		var zittern := 1.0
		var staerke := 1.0
		var ungerade := false
		var kipp := 0.0
		var off := rng.randi() & 65535
		var stimmhaft := 1.0 - hauch
		var luft := hauch * 0.9
		var huelle := amp * 3.0
		for i in n:
			if i & 63 == 0:
				grund *= gleit
				inc = grund * zittern * (1.0 + 0.008 * sin(vib + TAU * vib_hz * i / MIX_RATE))
			var v := 2.0 * ph - 1.0
			if ph < inc:
				var t := ph / inc
				v -= t + t - t * t - 1.0
			elif ph > 1.0 - inc:
				var t := (ph - 1.0) / inc
				v -= t * t + t + t + 1.0
			kipp += 0.4 * (v * staerke - kipp)
			var x := kipp * stimmhaft + tafel[(off + i) & 65535] * luft
			var y1 := s1 * x + a1 * p1 - b1 * p2
			p2 = p1
			p1 = y1
			var y2 := s2 * x + a2 * q1 - b2 * q2
			q2 = q1
			q1 = y2
			var y3 := s3 * x + a3 * r1 - b3 * r2
			r2 = r1
			r1 = y3
			var a := huelle
			if i < n_an:
				a *= float(i) / n_an
			else:
				huelle *= faktor
			if i >= n - n_aus:
				a *= float(n - i) / n_aus
			d[start + i] += (y1 + y2 + y3) * a
			ph += inc
			if ph >= 1.0:
				ph -= 1.0
				# Jede Schwingung ist etwas anders: so klingt es nicht nach Orgel.
				zittern = 1.0 + rng.randf_range(-0.012, 0.012) * (1.0 + rauh * 3.0)
				ungerade = not ungerade
				staerke = 1.0 + rng.randf_range(-0.12, 0.12)
				if rauh > 0.0:
					staerke += rauh * (rng.randf_range(-0.6, 0.4) - (0.55 if ungerade else 0.0))

	## Knarren: unregelmäßige Reibungsstöße (rate0 » rate1 je Sekunde) regen
	## eine Holz-Resonanz an.
	func knarren(ab: float, dauer: float, rate0: float, rate1: float, amp: float, resonanz: float) -> void:
		var start := int(ab * MIX_RATE)
		var n := mini(int(dauer * MIX_RATE), d.size() - start)
		if n <= 0:
			return
		var r := 0.988
		var w := TAU * resonanz / MIX_RATE
		var w2 := w * 1.73
		var k1 := 2.0 * r * cos(w)
		var k1b := 2.0 * r * cos(w2)
		var k2 := r * r
		var y1 := 0.0
		var y2 := 0.0
		var z1 := 0.0
		var z2 := 0.0
		var ph := 1.0
		for i in n:
			var x := 0.0
			ph += lerpf(rate0, rate1, float(i) / n) / MIX_RATE
			if ph >= 1.0:
				ph -= 1.0 + rng.randf_range(-0.4, 0.4)
				x = amp * rng.randf_range(0.4, 1.0)
			var y := k1 * y1 - k2 * y2 + x * sin(w)
			y2 = y1
			y1 = y
			var z := k1b * z1 - k2 * z2 + x * sin(w2) * 0.5
			z2 = z1
			z1 = z
			d[start + i] += (y + z) * sin(PI * i / n)

	## Weiche Sättigung (Druck und Gewicht): 0 -> 0, 1 -> 1, dazwischen voller.
	func verzerren(trieb: float) -> void:
		for i in d.size():
			var x := d[i]
			d[i] = x * (1.0 + trieb) / (1.0 + trieb * absf(x))

	## Gewölbe: frühe Reflexionen, Allpass-Streuung und ein gemischtes Netz aus
	## vier Verzögerungen (dicht, ohne metallisches Klingeln). t60 =
	## Nachhallzeit, hell = 0 (dumpf) bis 1.
	func hall(nass: float, t60: float, hell := 0.4, vorlauf := 0.012) -> void:
		var m := d.size() / 2
		var vor := int(vorlauf * HALL_RATE)
		if m <= vor + 2:
			return
		var ein := PackedFloat32Array()
		ein.resize(m)
		var lp := 0.0
		var offen := clampf(hell + 0.25, 0.05, 1.0)
		for i in range(vor, m):
			var j := (i - vor) * 2
			lp += offen * ((d[j] + d[j + 1]) * 0.5 - lp)
			ein[i] = lp
		var aus := PackedFloat32Array()
		aus.resize(m)
		for t: Array in [[0.0067, 0.5], [0.0113, -0.42], [0.0179, 0.37], [0.0251, -0.3],
				[0.0347, 0.24], [0.0461, -0.19]]:
			var vz := int(float(t[0]) * HALL_RATE)
			var g: float = t[1]
			for i in range(vz, m):
				aus[i] += ein[i - vz] * g
		var diffus := ein
		for verz: int in [79, 131, 211]:
			var neu := PackedFloat32Array()
			neu.resize(m)
			for i in mini(verz, m):
				neu[i] = -0.6 * diffus[i]
			for i in range(verz, m):
				neu[i] = diffus[i - verz] - 0.6 * diffus[i] + 0.6 * neu[i - verz]
			diffus = neu
		var z0 := PackedFloat32Array()
		var z1 := PackedFloat32Array()
		var z2 := PackedFloat32Array()
		var z3 := PackedFloat32Array()
		z0.resize(487)
		z1.resize(593)
		z2.resize(709)
		z3.resize(863)
		var dauer_proben := t60 * HALL_RATE
		var g0 := pow(10.0, -3.0 * 487.0 / dauer_proben) * 0.5
		var g1 := pow(10.0, -3.0 * 593.0 / dauer_proben) * 0.5
		var g2 := pow(10.0, -3.0 * 709.0 / dauer_proben) * 0.5
		var g3 := pow(10.0, -3.0 * 863.0 / dauer_proben) * 0.5
		var daempf := clampf(hell + 0.15, 0.1, 1.0)
		var t0 := 0.0
		var t1 := 0.0
		var t2 := 0.0
		var t3 := 0.0
		var p0 := 0
		var p1 := 0
		var p2 := 0
		var p3 := 0
		for i in m:
			var s0 := z0[p0]
			var s1 := z1[p1]
			var s2 := z2[p2]
			var s3 := z3[p3]
			t0 += daempf * (s0 - t0)
			t1 += daempf * (s1 - t1)
			t2 += daempf * (s2 - t2)
			t3 += daempf * (s3 - t3)
			var a := t0 + t1
			var b := t0 - t1
			var c := t2 + t3
			var e := t2 - t3
			var x := diffus[i]
			z0[p0] = x + (a + c) * g0
			z1[p1] = -x + (b + e) * g1
			z2[p2] = x + (a - c) * g2
			z3[p3] = -x + (b - e) * g3
			aus[i] += (s0 - s1 + s2 - s3) * 0.6
			p0 = p0 + 1 if p0 < 486 else 0
			p1 = p1 + 1 if p1 < 592 else 0
			p2 = p2 + 1 if p2 < 708 else 0
			p3 = p3 + 1 if p3 < 862 else 0
		var g := nass * 0.55
		for i in m - 1:
			var w := aus[i] * g
			d[i * 2] += w
			d[i * 2 + 1] += (w + aus[i + 1] * g) * 0.5

	## Gleichanteil weg, eine Spur Sättigung zum Verkleben, sanftes Ende, auf
	## die Ziel-Lautheit (lautestes 50-ms-Fenster in dBFS) bringen und weich
	## begrenzen.
	func fertig(ziel_db: float) -> AudioStreamWAV:
		var n := d.size()
		var r := 1.0 - TAU * 24.0 / MIX_RATE
		var x1 := 0.0
		var y1 := 0.0
		var hoch := 0.00001
		for i in n:
			var x := d[i]
			y1 = x - x1 + r * y1
			x1 = x
			d[i] = y1
			hoch = maxf(hoch, absf(y1))
		var norm := 1.3 / hoch
		for i in n:
			var x := d[i]
			d[i] = x * norm / (1.0 + 0.3 * absf(x) / hoch)
		var n_aus := mini(n, maxi(int(0.004 * MIX_RATE), int(n * 0.14)))
		for i in n_aus:
			d[n - 1 - i] *= float(i) / n_aus
		var fenster := int(MIX_RATE * 0.05)
		var bester := 0
		var energie := 0.0
		for start in range(0, n, fenster):
			var summe := 0.0
			for i in range(start, mini(n, start + fenster)):
				summe += d[i] * d[i]
			if summe > energie:
				energie = summe
				bester = start
		var ziel := db_to_linear(ziel_db)
		var gain := ziel / maxf(0.00001, sqrt(energie / fenster))
		# Die Begrenzung nimmt Spitzen weg: am lautesten Fenster nachregeln.
		for durchgang in 4:
			var summe := 0.0
			for i in range(bester, mini(n, bester + fenster)):
				var v := begrenzt(d[i] * gain)
				summe += v * v
			gain *= ziel / maxf(0.00001, sqrt(summe / fenster))
		var bytes := PackedByteArray()
		bytes.resize(n * 2)
		for i in n:
			bytes.encode_s16(i * 2, int(begrenzt(d[i] * gain) * 32767.0))
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = MIX_RATE
		stream.stereo = false
		stream.data = bytes
		return stream

	static func begrenzt(v: float) -> float:
		var b := absf(v)
		if b <= SPITZE_KNIE:
			return v
		var x := (b - SPITZE_KNIE) / (SPITZE_MAX - SPITZE_KNIE)
		return signf(v) * (SPITZE_KNIE + (SPITZE_MAX - SPITZE_KNIE) * x / (1.0 + x))
