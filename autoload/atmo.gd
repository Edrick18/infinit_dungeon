extends Node
## Autoload "Atmo": leise Umgebungsschicht unter der Musik — Feuer und Brunnen
## in der Stadt, je Biom eine eigene Luft im Dungeon — und der Takt der
## Schritte. Wie Sfx und Music ohne Audio-Dateien, alles im Code erzeugt.
##
## Je Schicht klingen übereinander:
## - die Schleife (AudioStreamWAV, LOOP_FORWARD): dichtes Gewebe aus vielen
##   kleinen Körnern (Knistern, Blasen, Laub), unregelmäßig schwankend,
## - "Tupfer": kurze Klänge (Tropfen, Knacken, Rascheln …) zu zufälliger Zeit,
##   in zufälliger Höhe und Lautstärke,
## - selten ein Einzelklang (Uhu, Steinschlag, Kette …), jede Sorte in mehreren
##   Fassungen,
## - "Böen": Lautstärke und Tempo der Schleife wandern im Spiel zufällig, damit
##   keine Runde der vorigen gleicht.
## Alles wird in einem Hintergrund-Thread gerendert (erst die Schleifen, Stadt
## zuerst, dann die Tupfer, dann die Einzelklänge).
##
## Nutzung: Atmo.ort(self, {&"hoehle": 1.0}) beim Betreten eines Ortes; die
## Stadt stellt beim Laufen Atmo.abstand(&"lagerfeuer", meter) nach. Verlässt
## die Szene den Baum (Menü, Kampf, Ebenenwechsel), blenden alle Schichten
## weich aus — im Kampf schweigt die Atmo, dort sind Musik und Effekte dicht
## genug. Schritte: Atmo.schritt_takt(hopser_vorher, hopser_nachher) aus der
## Lauf-Animation. Alles läuft über den Bus "Effekte".

const MIX_RATE := 22050
## Grollen, Wind, Wasser, Tupfer und Einzelklänge sind dunkel: sie werden mit
## halber Rate gerechnet (halbe Rechenzeit), die Schleifen danach hochgerechnet.
const TIEF_RATE := 11025
const BUS := &"Effekte"
## Sekunden für den ganzen Weg stumm » voll (Szenenwechsel, Kampfbeginn).
const BLENDZEIT := 0.5
## Ein Bild zählt höchstens so viel: nach einem Laderuckler springt die
## Lautstärke nicht, sie blendet hörbar weiter (wie Blende.SCHRITT_MAX).
const SCHRITT_MAX := 0.05
## Pegel jeder Schleife in der Datei (Effektivwert); die Lautstärke im Spiel
## bestimmt allein "db" der Schicht.
const PEGEL := 0.1
## Weicher Deckel für Spitzen: bis KNIE unverändert, darüber gestaucht, nie
## über SPITZE_MAX. Gilt auch für Tupfer und Einzelklänge.
const KNIE := 0.24
const SPITZE_MAX := 0.4
## Überhang, der beim Schließen der Schleife in den Anfang blendet.
const UEBERHANG := 0.6
## So lange nach dem Betreten eines Ortes klingt kein Schritt: die Figur
## setzt beim Erscheinen einmal auf (ihr Hopser läuft kurz an), ohne zu gehen.
const ANKUNFT_MS := 500
## Takt von Tupfern, Böen und Einzelklängen (Sekunden).
const TAKT := 0.05
## So viele Tupfer einer Schicht klingen höchstens gleichzeitig.
const STIMMEN := 4
## Fassungen je Schicht bzw. je Sorte Einzelklang.
const TUPFER_VARIANTEN := 6
const VARIANTEN := 3

## Schichten: Länge der Schleife (ganze Sekunden, verschieden lang, damit sich
## Feuer und Brunnen nicht im Gleichschritt wiederholen), Lautstärke bei voller
## Stärke und fester Zufall (jede Schleife klingt bei jedem Start gleich). Mit
## PEGEL -20 dB in der Datei liegt eine Schicht bei "db" -19 um -39 dB: rund
## 20 dB unter der Musik — hörbar in ihren Pausen, nie davor; Spitzen bleiben
## unter dem Knopf-Klick. "voll"/"stumm": Abstand in Welteinheiten, bis zu dem
## die Quelle voll klingt bzw. ab dem sie schweigt (nur Quellen mit festem Ort).
const SCHICHTEN := {
	&"lagerfeuer": {"dauer": 11.0, "db": -19.0, "seed": 41, "voll": 1.3, "stumm": 7.5},
	&"brunnen": {"dauer": 10.0, "db": -20.0, "seed": 53, "voll": 1.4, "stumm": 7.0},
	&"wald": {"dauer": 12.0, "db": -19.0, "seed": 61},
	&"hoehle": {"dauer": 12.0, "db": -20.0, "seed": 71},
	&"ruinen": {"dauer": 11.0, "db": -20.0, "seed": 83},
	&"gruft": {"dauer": 12.0, "db": -19.0, "seed": 97},
	&"glut": {"dauer": 11.0, "db": -19.0, "seed": 103},
}
## Tupfer je Schicht: Pause (Sekunden, von … bis; kurze sind häufiger) und wie
## viele dB leiser als voll einer höchstens gewürfelt wird (nah oder fern).
const TUPFER := {
	&"lagerfeuer": {"pause": Vector2(0.3, 3.2), "leiser": 10.0},
	&"brunnen": {"pause": Vector2(0.3, 2.4), "leiser": 9.0},
	&"wald": {"pause": Vector2(1.0, 6.0), "leiser": 9.0},
	&"hoehle": {"pause": Vector2(0.5, 5.0), "leiser": 14.0},
	&"ruinen": {"pause": Vector2(2.5, 11.0), "leiser": 10.0},
	&"gruft": {"pause": Vector2(3.0, 12.0), "leiser": 12.0},
	&"glut": {"pause": Vector2(0.4, 3.2), "leiser": 10.0},
}
## Seltene Einzelklänge je Schicht: Sorten und Pause (Sekunden, von … bis)
## zwischen zwei davon.
const EREIGNISSE := {
	&"lagerfeuer": {"pause": Vector2(6.0, 16.0), "arten": [&"knacken", &"scheit", &"aufflammen"]},
	&"brunnen": {"pause": Vector2(8.0, 20.0), "arten": [&"gluckern", &"platschen"]},
	&"wald": {"pause": Vector2(9.0, 24.0), "arten": [&"uhu", &"knarren", &"ferner_ruf", &"zweig"]},
	&"hoehle": {"pause": Vector2(9.0, 22.0), "arten": [&"steine", &"grollen", &"plumps"]},
	&"ruinen": {"pause": Vector2(10.0, 24.0), "arten": [&"boee", &"steine", &"knarren"]},
	&"gruft": {"pause": Vector2(11.0, 28.0), "arten": [&"stoehnen", &"kette", &"schlag"]},
	&"glut": {"pause": Vector2(8.0, 20.0), "arten": [&"ausbruch", &"dampf", &"blasen"]},
}
## Böen: um so viele dB sinkt die Schleife im Spiel höchstens ab (und steigt
## um bis zu 40 % davon).
const BOEEN := {
	&"lagerfeuer": 2.5, &"brunnen": 1.2, &"wald": 6.0, &"hoehle": 2.5,
	&"ruinen": 6.0, &"gruft": 3.0, &"glut": 3.0,
}
## Reihenfolge = Wichtigkeit: die Stadt kommt nach dem Titel zuerst.
const REIHENFOLGE: Array[StringName] = [&"lagerfeuer", &"brunnen", &"wald", &"hoehle",
	&"ruinen", &"gruft", &"glut"]

var enabled := true

var _spieler: Dictionary = {}  ## Schicht » AudioStreamPlayer der Schleife
var _rufer: Dictionary = {}    ## Schicht » AudioStreamPlayer der Einzelklänge
var _stimmen: Dictionary = {}  ## Schicht » AudioStreamPlayer der Tupfer (Array)
var _rufe: Dictionary = {}     ## Schicht » je Sorte ein Array der Fassungen
var _tupfer: Dictionary = {}   ## Schicht » gerenderte Tupfer (Array)
var _warten: Dictionary = {}   ## Schicht » Sekunden bis zum nächsten Einzelklang
var _tupf_in: Dictionary = {}  ## Schicht » Sekunden bis zum nächsten Tupfer
var _zuletzt: Dictionary = {}  ## Schicht » zuletzt gespielte Sorte (Index)
var _boee: Dictionary = {}     ## Schicht » Böe jetzt (dB)
var _boee_ziel: Dictionary = {}
var _boee_in: Dictionary = {}  ## Schicht » Sekunden bis zum nächsten Böen-Ziel
var _soll: Dictionary = {}     ## Schicht » gewünschte Stärke 0..1
var _ist: Dictionary = {}      ## Schicht » hörbare Stärke 0..1 (läuft dem Soll nach)
var _uhr: Timer                ## läuft nur, solange eine Schicht hörbar ist
var _besitzer_id := 0          ## Szene, der die Schichten gerade gehören
var _weicher_boden := false
var _schritte_ab := 0          ## Zeitpunkt (ms), ab dem Schritte klingen
var _sfx: Node
var _thread: Thread
var _abbrechen := false
var _letzte_usec := 0


func _ready() -> void:
	# Blenden laufen auch hinter pausierenden Hinweisen zu Ende.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sfx = get_node_or_null(^"/root/Sfx")
	if AudioServer.get_bus_index(BUS) == -1:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
	for name in REIHENFOLGE:
		_spieler[name] = _neuer_spieler()
		_rufer[name] = _neuer_spieler()
		var stimmen: Array[AudioStreamPlayer] = []
		for k in STIMMEN:
			stimmen.append(_neuer_spieler())
		_stimmen[name] = stimmen
		var sorten: Array = []
		for art in EREIGNISSE[name]["arten"]:
			sorten.append([])
		_rufe[name] = sorten
		_tupfer[name] = []
		for buch in [_warten, _tupf_in, _boee, _boee_ziel, _boee_in, _soll, _ist]:
			buch[name] = 0.0
	_uhr = Timer.new()
	_uhr.wait_time = TAKT
	_uhr.timeout.connect(_ticken.bind(TAKT))
	add_child(_uhr)
	set_process(false)
	_thread = Thread.new()
	_thread.start(_alle_rendern, Thread.PRIORITY_LOW)


func _neuer_spieler() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = BUS
	add_child(player)
	return player


func _exit_tree() -> void:
	_abbrechen = true
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


# --- Schnittstelle ---------------------------------------------------------------

## Ein Ort übernimmt die Atmo: `schichten` = Schicht » Stärke 0..1, alle
## anderen blenden aus. Verlässt `besitzer` den Baum, blendet alles aus.
## `weicher_boden`: Schritte klingen nach Waldboden statt nach Stein.
func ort(besitzer: Node, schichten: Dictionary, weicher_boden := false) -> void:
	_besitzer_id = besitzer.get_instance_id()
	var abschied := _verlassen.bind(_besitzer_id)
	if not besitzer.tree_exiting.is_connected(abschied):
		besitzer.tree_exiting.connect(abschied, CONNECT_ONE_SHOT)
	_weicher_boden = weicher_boden
	_schritte_ab = Time.get_ticks_msec() + ANKUNFT_MS
	for name in _soll:
		_soll[name] = clampf(float(schichten.get(name, 0.0)), 0.0, 1.0)
	set_process(true)


## Stärke einer Schicht nachstellen (0..1). Je Bild erlaubt: ohne Änderung
## passiert nichts.
func staerke(name: StringName, wert: float) -> void:
	wert = clampf(wert, 0.0, 1.0)
	if not _soll.has(name) or _soll[name] == wert:
		return
	_soll[name] = wert
	set_process(true)


## Stärke einer Quelle mit festem Ort aus dem Abstand des Helden.
func abstand(name: StringName, meter: float) -> void:
	var schicht: Dictionary = SCHICHTEN[name]
	staerke(name, naehe(meter, float(schicht["voll"]), float(schicht["stumm"])))


## Schritt-Takt aus der Lauf-Animation: der Hopser landet bei jeder ganzen
## Zahl seiner Phase (WeltBau.naechster_hopser) — genau dann klingt ein Schritt.
func schritt_takt(vorher: float, nachher: float) -> void:
	if enabled and _sfx != null and schritt_faellig(vorher, nachher) \
			and Time.get_ticks_msec() >= _schritte_ab:
		_sfx.schritt(_weicher_boden)


static func schritt_faellig(vorher: float, nachher: float) -> bool:
	return floorf(nachher) > floorf(vorher)


## Stärke 0..1 aus dem Abstand: voll bis `voll`, danach quadratisch fallend
## (Schall verliert sich schneller, als der Weg wächst), stumm ab `stumm`.
static func naehe(meter: float, voll: float, stumm: float) -> float:
	var rest := clampf((stumm - meter) / maxf(stumm - voll, 0.001), 0.0, 1.0)
	return rest * rest


## Atmo-Schicht eines Bioms (Enums.Biome) — fällt auf "wald" zurück.
static func biom_schicht(biome: int) -> StringName:
	match biome:
		Enums.Biome.CAVE:
			return &"hoehle"
		Enums.Biome.RUINS:
			return &"ruinen"
		Enums.Biome.CRYPT:
			return &"gruft"
		Enums.Biome.INFERNAL:
			return &"glut"
	return &"wald"


## Gewünschte bzw. gerade hörbare Stärke einer Schicht (0..1).
func soll(name: StringName) -> float:
	return float(_soll.get(name, 0.0))


func ist(name: StringName) -> float:
	return float(_ist.get(name, 0.0))


## Lautstärke des Spielers einer Schicht bei Stärke `wert` (dB).
static func pegel_db(name: StringName, wert: float) -> float:
	return float(SCHICHTEN[name]["db"]) + linear_to_db(maxf(wert, 0.0001))


# --- Blenden ---------------------------------------------------------------------------

func _verlassen(id: int) -> void:
	if id != _besitzer_id:
		return  # der nächste Ort hat schon übernommen
	_besitzer_id = 0
	for name in _soll:
		_soll[name] = 0.0
	set_process(true)


## Läuft nur, solange eine Schicht ihrem Soll nachläuft. Echtzeit statt delta:
## das Kampftempo (Engine.time_scale) verkürzt keine Blende.
func _process(_delta: float) -> void:
	var jetzt := Time.get_ticks_usec()
	var dt := minf((jetzt - _letzte_usec) / 1000000.0, SCHRITT_MAX)
	_letzte_usec = jetzt
	_blenden(dt)


## Ein Blendschritt: jede Schicht nähert sich ihrem Soll, startet leise an
## zufälliger Stelle und hält an, sobald sie stumm ist.
func _blenden(dt: float) -> void:
	var ruhig := true
	for name in _spieler:
		var player: AudioStreamPlayer = _spieler[name]
		if player.stream == null:
			continue  # noch nicht gerendert: _fertig weckt das Blenden wieder
		var ziel: float = _soll[name] if enabled else 0.0
		var wert: float = move_toward(_ist[name], ziel, dt / BLENDZEIT)
		_ist[name] = wert
		if wert <= 0.0:
			if player.playing:
				player.stop()
			_rufer[name].stop()
			for stimme: AudioStreamPlayer in _stimmen[name]:
				stimme.stop()
			_boee[name] = 0.0
			_boee_ziel[name] = 0.0
		else:
			_pegel_setzen(name)
			if not player.playing:
				player.pitch_scale = 1.0
				player.play(randf() * player.stream.get_length())
				# Nicht gleich beim Betreten rufen.
				var pause: Vector2 = EREIGNISSE[name]["pause"]
				_warten[name] = randf_range(pause.x, pause.y) * 0.5
				_tupf_in[name] = randf_range(0.2, 1.2)
				_boee_in[name] = 0.0
				if _uhr.is_stopped():
					_uhr.start()
		if wert != ziel:
			ruhig = false
	if ruhig:
		set_process(false)


## Lautstärke aller Spieler einer Schicht aus Stärke, Böe und je Klang
## gewürfeltem Abschlag.
func _pegel_setzen(name: StringName) -> void:
	var grund := pegel_db(name, float(_ist[name]))
	(_spieler[name] as AudioStreamPlayer).volume_db = grund + float(_boee[name])
	var rufer: AudioStreamPlayer = _rufer[name]
	rufer.volume_db = grund + float(rufer.get_meta(&"dazu", 0.0))
	for stimme: AudioStreamPlayer in _stimmen[name]:
		stimme.volume_db = grund + float(stimme.get_meta(&"dazu", 0.0))


# --- Böen, Tupfer, Einzelklänge -----------------------------------------------------

func _ticken(sekunden: float) -> void:
	var hoerbar := false
	for name in REIHENFOLGE:
		if float(_ist[name]) <= 0.0:
			continue
		hoerbar = true
		_wehen(name, sekunden)
		_tupf_in[name] = float(_tupf_in[name]) - sekunden
		if float(_tupf_in[name]) <= 0.0:
			var takt: Vector2 = TUPFER[name]["pause"]
			_tupf_in[name] = lerpf(takt.x, takt.y, pow(randf(), 1.8))
			_tupfen(name)
		_warten[name] = float(_warten[name]) - sekunden
		if float(_warten[name]) <= 0.0:
			var pause: Vector2 = EREIGNISSE[name]["pause"]
			_warten[name] = randf_range(pause.x, pause.y)
			_rufen(name)
	if not hoerbar:
		_uhr.stop()


## Böe: Lautstärke und (kaum merklich) Tempo der Schleife gleiten zu immer neu
## gewürfelten Werten, in ungleichen Abständen.
func _wehen(name: StringName, sekunden: float) -> void:
	_boee_in[name] = float(_boee_in[name]) - sekunden
	if float(_boee_in[name]) <= 0.0:
		var weite: float = BOEEN[name]
		_boee_ziel[name] = randf_range(-weite, weite * 0.4)
		_boee_in[name] = randf_range(0.7, 4.5)
	_boee[name] = lerpf(_boee[name], _boee_ziel[name], 1.0 - exp(-sekunden / 0.8))
	var player: AudioStreamPlayer = _spieler[name]
	player.volume_db = pegel_db(name, float(_ist[name])) + float(_boee[name])
	player.pitch_scale = 1.0 + float(_boee[name]) * 0.004


## Spielt einen Tupfer auf einer freien Stimme (sind alle belegt, fällt er aus:
## nichts wird abgeschnitten).
func _tupfen(name: StringName) -> void:
	var klaenge: Array = _tupfer[name]
	if klaenge.is_empty():
		return  # noch nicht gerendert
	for stimme: AudioStreamPlayer in _stimmen[name]:
		if not stimme.playing:
			_abspielen(stimme, klaenge[randi() % klaenge.size()], name, 0.16, float(TUPFER[name]["leiser"]))
			return


## Spielt einen Einzelklang: nie zweimal dieselbe Sorte hintereinander, eine
## der Fassungen, Tonhöhe und Entfernung gestreut.
func _rufen(name: StringName) -> void:
	var sorten: Array = _rufe[name]
	var bereit: Array[int] = []
	for i in sorten.size():
		if not (sorten[i] as Array).is_empty() and i != int(_zuletzt.get(name, -1)):
			bereit.append(i)
	if bereit.is_empty():
		return  # noch nicht gerendert
	var sorte: int = bereit[randi() % bereit.size()]
	_zuletzt[name] = sorte
	var fassungen: Array = sorten[sorte]
	_abspielen(_rufer[name], fassungen[randi() % fassungen.size()], name, 0.1, 5.0)


## `hoehe`: Streuung der Tonhöhe (±), `leiser`: größter gewürfelter Abschlag (dB).
func _abspielen(player: AudioStreamPlayer, stream: AudioStream, name: StringName,
		hoehe: float, leiser: float) -> void:
	player.stream = stream
	player.pitch_scale = randf_range(1.0 - hoehe, 1.0 + hoehe)
	player.set_meta(&"dazu", -randf() * leiser)
	player.volume_db = pegel_db(name, float(_ist[name])) + float(player.get_meta(&"dazu"))
	player.play()


# --- Rendern (Hintergrund-Thread) ----------------------------------------------------

func _alle_rendern() -> void:
	for name in REIHENFOLGE:
		if _abbrechen:
			return
		call_deferred("_fertig", name, schleife(name))
	for name in REIHENFOLGE:
		for variante in TUPFER_VARIANTEN:
			if _abbrechen:
				return
			call_deferred("_tupfer_fertig", name, tupfer(name, variante))
	# Erst von jeder Sorte eine Fassung, dann die weiteren.
	for variante in VARIANTEN:
		for name in REIHENFOLGE:
			var arten: Array = EREIGNISSE[name]["arten"]
			for sorte in arten.size():
				if _abbrechen:
					return
				call_deferred("_ruf_fertig", name, sorte, ereignis(name, arten[sorte], variante))


func _fertig(name: StringName, stream: AudioStreamWAV) -> void:
	(_spieler[name] as AudioStreamPlayer).stream = stream
	set_process(true)


func _tupfer_fertig(name: StringName, stream: AudioStreamWAV) -> void:
	(_tupfer[name] as Array).append(stream)


func _ruf_fertig(name: StringName, sorte: int, stream: AudioStreamWAV) -> void:
	(_rufe[name][sorte] as Array).append(stream)


## Erzeugt die Schleife einer Schicht. Statisch und mit festem Zufall:
## testbar ohne Baum, bei jedem Start derselbe Klang.
static func schleife(name: StringName) -> AudioStreamWAV:
	var schicht: Dictionary = SCHICHTEN[name]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(schicht["seed"])
	var n := int(float(schicht["dauer"]) * MIX_RATE)
	var samples: PackedFloat32Array
	match name:
		&"lagerfeuer":
			samples = _lagerfeuer(rng, n)
		&"brunnen":
			samples = _brunnen(rng, n)
		&"hoehle":
			samples = _hoehle(rng, n)
		&"ruinen":
			samples = _ruinen(rng, n)
		&"gruft":
			samples = _gruft(rng, n)
		&"glut":
			samples = _glut(rng, n)
		_:
			samples = _wald(rng, n)
	return _als_schleife(samples)


# --- Die Schleifen -------------------------------------------------------------------
# Aufbau überall gleich: Rauschen und Körner bei TIEF_RATE (Rauschen als
# Schleife geschlossen, Körner laufen über das Ende am Anfang weiter), alle
# Schwankungen unregelmäßig (_zufall) statt aus Sinuswellen, Hall im Kreis
# (klingt über die Naht), dann auf MIX_RATE hochgerechnet; nur Helles (Laub,
# Knistern) kommt danach. `n` zählt Abtastwerte bei MIX_RATE, `m` bei TIEF_RATE.
# Die Schwankungen sind kurz und flach (_wellig): nichts darin ragt heraus,
# woran man die nächste Runde erkennen könnte. Große Böen, Schwälle und alles
# andere Auffällige sind Tupfer und Einzelklänge, die nie im Takt der Schleife
# kommen.

## Lagerfeuer: flackerndes Fauchen mit tiefem Körper, dicht knisternde Glut.
static func _lagerfeuer(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n >> 1
	var flackern := _zufall(rng, m, 0.11)
	var atem := _wellig(rng, m, 0.8, 0.45)
	var bett := _rauschen(rng, m, 300.0)
	var koerper := _rauschen(rng, m, 70.0)
	var flamme := _band(rng, m, 350.0, 1300.0)
	for i in m:
		var f := flackern[i]
		var a := atem[i]
		bett[i] = bett[i] * (0.2 + 0.35 * a + 0.55 * f * a) + koerper[i] * (0.12 + 0.2 * a) \
			+ flamme[i] * (0.1 + 0.45 * f * f * a)
	var out := _hoch(bett, n)
	for k in 360:
		_korn(out, rng, rng.randi_range(0, n - 1), rng.randi_range(8, 70), rng.randf_range(0.3, 0.85),
			0.35 + 5.0 * pow(rng.randf(), 5.0))
	# Harzblasen und Holzfasern: winzige klingende Ticks.
	for k in 45:
		_klick(out, rng.randi_range(0, n - 1), rng.randf_range(900.0, 3200.0),
			rng.randf_range(500.0, 1500.0), 0.2 + 1.3 * pow(rng.randf(), 3.0), MIX_RATE)
	return out


## Brunnen: viele Blasen verschiedener Größe, darunter das Becken und leise der
## Strahl.
static func _brunnen(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n >> 1
	var lauf := _wellig(rng, m, 0.5, 0.3)
	var bett := _rauschen(rng, m, 160.0)
	var strahl := _band(rng, m, 600.0, 2200.0)
	for i in m:
		bett[i] = bett[i] * 0.09 + strahl[i] * (0.04 + 0.14 * lauf[i])
	for k in int(m / float(TIEF_RATE) * 120.0):
		var start := rng.randi_range(0, m - 1)
		var hz := 380.0 * pow(7.0, rng.randf())
		_blase(bett, start, hz, (0.1 + pow(rng.randf(), 3.0)) * (0.3 + lauf[start]) * sqrt(500.0 / hz), 0.1)
	for k in int(m / float(TIEF_RATE) * 8.0):
		_blase(bett, rng.randi_range(0, m - 1), rng.randf_range(180.0, 430.0),
			0.15 + 0.9 * pow(rng.randf(), 2.0), 0.14, 1.5)
	return _hoch(bett, n)


## Wald: ruhiger Wind und Laub aus lauter einzelnen Blättchen, dazu fern ein
## Sausen in den Wipfeln.
static func _wald(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n >> 1
	var boee := _wellig(rng, m, 0.9, 0.3)
	var fein := _zufall(rng, m, 0.35)
	var wind := _wind(rng, m, 150.0, 800.0, boee)
	var sausen := _pfeifen(rng, m, 260.0, 520.0, 0.14, _zufall(rng, m, 0.9))
	var wipfel := _wellig(rng, m, 0.8, 0.3)
	var fern := _leer(m)
	for i in m:
		var b := boee[i]
		wind[i] *= 0.14 + 0.24 * b * b + 0.1 * fein[i]
		fern[i] = sausen[i] * 0.07 * wipfel[i] * wipfel[i]
	var hall := _hall(fern, 1.8, 0.45, true)
	for i in m:
		wind[i] += fern[i] * 0.5 + hall[i] * 0.8
	var out := _hoch(wind, n)
	for k in 5200:
		var start := rng.randi_range(0, n - 1)
		var b := boee[start >> 1]
		if rng.randf() < 0.05 + b * b * (0.3 + 0.7 * fein[start >> 1]):
			_korn(out, rng, start, rng.randi_range(40, 320), rng.randf_range(0.16, 0.45),
				1.2 + 6.0 * pow(rng.randf(), 4.0))
	return out


## Höhle: Luft, die in einem großen Raum arbeitet (drei wandernde Resonanzen
## statt stehender Töne), fern und sehr leise Tropfen.
static func _hoehle(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n >> 1
	var z1 := _wellig(rng, m, 1.1, 0.35)
	var z2 := _wellig(rng, m, 0.8, 0.3)
	var z3 := _wellig(rng, m, 0.6, 0.25)
	var tief := _pfeifen(rng, m, 55.0, 90.0, 0.35, _zufall(rng, m, 1.3))
	var mitte := _pfeifen(rng, m, 105.0, 180.0, 0.3, _zufall(rng, m, 1.0))
	var hohl := _pfeifen(rng, m, 210.0, 350.0, 0.25, _zufall(rng, m, 0.8))
	var kalt := _band(rng, m, 400.0, 1100.0)
	for i in m:
		var a := z1[i]
		var b := z2[i]
		var c := z3[i]
		tief[i] = tief[i] * (0.14 + 0.26 * a) + mitte[i] * (0.14 + 0.34 * b * b) \
			+ hohl[i] * (0.06 + 0.22 * c * c) + kalt[i] * (0.025 + 0.06 * c * c)
	var fern := _leer(m)
	for k in 14:
		_blase(fern, rng.randi_range(0, m - 1), rng.randf_range(700.0, 1900.0),
			0.15 + 0.6 * pow(rng.randf(), 3.0), 0.18, 0.8)
	var send := _leer(m)
	for i in m:
		send[i] = fern[i] + tief[i] * 0.12
	var hall := _hall(send, 3.0, 0.3, true)
	for i in m:
		tief[i] += fern[i] * 0.15 + hall[i] * 1.1
	return _hoch(tief, n)


## Ruinen: Wind, der durch Mauerlücken drückt und dort leise pfeift, tiefes
## Wummern, rieselnder Schutt, Hall leerer Hallen.
static func _ruinen(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n >> 1
	var boee := _wellig(rng, m, 0.9, 0.3)
	var zug := _wellig(rng, m, 0.7, 0.25)
	var wind := _wind(rng, m, 180.0, 950.0, boee)
	var unten := _pfeifen(rng, m, 230.0, 470.0, 0.14, _zufall(rng, m, 0.9))
	var oben := _pfeifen(rng, m, 520.0, 820.0, 0.16, _zufall(rng, m, 0.7))
	var bett := _rauschen(rng, m, 90.0)
	for i in m:
		var b := boee[i]
		var z := zug[i]
		wind[i] = wind[i] * (0.12 + 0.45 * b * b) + unten[i] * 0.24 * b * b * b + oben[i] * 0.12 * z * z * z
		bett[i] *= 0.12 + 0.14 * b
	var schutt := _leer(m)
	for k in 14:
		var start := rng.randi_range(0, m - 1)
		for j in rng.randi_range(1, 4):
			start += rng.randi_range(100, 900)
			_anschlag(schutt, rng, start, rng.randf_range(0.08, 0.4), rng.randi_range(6, 30))
	var send := _leer(m)
	for i in m:
		send[i] = wind[i] * 0.5 + schutt[i]
	var hall := _hall(send, 2.4, 0.4, true)
	for i in m:
		bett[i] += wind[i] * 0.75 + schutt[i] + hall[i] * 0.8
	return _hoch(bett, n)


## Gruft: Grollen aus wandernden Resonanzen und ein kaum hörbares Raunen, fern
## ein Tropfen — alles in langem, dumpfem Hall.
static func _gruft(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n >> 1
	var z1 := _wellig(rng, m, 1.2, 0.35)
	var z2 := _wellig(rng, m, 0.9, 0.3)
	var z3 := _wellig(rng, m, 0.7, 0.25)
	var bett := _rauschen(rng, m, 65.0)
	var tief := _pfeifen(rng, m, 48.0, 72.0, 0.26, _zufall(rng, m, 1.4))
	var mitte := _pfeifen(rng, m, 92.0, 132.0, 0.24, _zufall(rng, m, 1.1))
	var hohl := _pfeifen(rng, m, 150.0, 220.0, 0.2, _zufall(rng, m, 0.9))
	var mund := _pfeifen(rng, m, 280.0, 620.0, 0.3, _zufall(rng, m, 0.6))
	var raunen := _leer(m)
	for i in m:
		var a := z1[i]
		var b := z2[i]
		var c := z3[i]
		bett[i] = bett[i] * (0.14 + 0.2 * a) + tief[i] * (0.16 + 0.26 * a) + mitte[i] * (0.12 + 0.34 * b * b) \
			+ hohl[i] * (0.06 + 0.24 * c * c)
		raunen[i] = mund[i] * 0.05 * b * c
	var tropfen := _leer(m)
	for k in 5:
		_blase(tropfen, rng.randi_range(0, m - 1), rng.randf_range(350.0, 620.0),
			rng.randf_range(0.3, 0.8), 0.18, 0.8)
	var send := _leer(m)
	for i in m:
		send[i] = tropfen[i] + raunen[i] + bett[i] * 0.12
	var hall := _hall(send, 3.6, 0.5, true)
	for i in m:
		bett[i] += tropfen[i] * 0.15 + raunen[i] * 0.4 + hall[i] * 1.0
	return _hoch(bett, n)


## Höllenschlund: unruhig bebendes Grollen, zäh quellende Lava voller Blasen,
## leises Zischen, dumpfes Knacken.
static func _glut(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n >> 1
	var beben := _zufall(rng, m, 0.07)
	var schwall := _wellig(rng, m, 0.8, 0.35)
	var quellen := _zufall(rng, m, 0.3)
	var bett := _rauschen(rng, m, 130.0)
	var brei := _pfeifen(rng, m, 130.0, 430.0, 0.3, _zufall(rng, m, 0.22))
	var zisch := _band(rng, m, 700.0, 2000.0)
	for i in m:
		var s := schwall[i]
		bett[i] = bett[i] * (0.14 + 0.18 * s + 0.4 * beben[i] * s) + brei[i] * (0.14 + 0.3 * quellen[i]) \
			+ zisch[i] * 0.08 * s * s
	var dauer := m / float(TIEF_RATE)
	for k in int(dauer * 6.0):
		_blase(bett, rng.randi_range(0, m - 1), 60.0 * pow(3.3, rng.randf()),
			0.3 + 1.3 * pow(rng.randf(), 2.0), 0.25, 2.2)
	for k in int(dauer * 9.0):
		_blase(bett, rng.randi_range(0, m - 1), rng.randf_range(180.0, 500.0),
			0.1 + 0.7 * pow(rng.randf(), 2.0), 0.2, 1.5)
	var hall := _hall(bett, 1.6, 0.5, true)
	for i in m:
		bett[i] += hall[i] * 0.25
	var out := _hoch(bett, n)
	for k in 100:
		_korn(out, rng, rng.randi_range(0, n - 1), rng.randi_range(30, 200), rng.randf_range(0.14, 0.3),
			0.5 + 3.5 * pow(rng.randf(), 4.0))
	return out


# --- Die Tupfer ----------------------------------------------------------------------

## Ein Klang über der Schleife (Mono, TIEF_RATE). Fester Zufall je Schicht und
## Fassung; gerade und ungerade Fassungen sind verschiedene Arten.
static func tupfer(name: StringName, variante: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(SCHICHTEN[name]["seed"]) * 10000 + 9000 + variante
	var zweite := variante % 2 == 1
	var b: PackedFloat32Array
	var spitze := 0.2
	var nachhall := 0.0
	var dumpf := 0.4
	match name:
		&"lagerfeuer":
			if zweite:  # die Flamme faucht kurz auf
				b = _zeit(rng.randf_range(0.9, 1.6))
				_schwall(b, rng, 0.0, b.size() / float(TIEF_RATE), 110.0, rng.randf_range(600.0, 1100.0), 1.0)
				for k in rng.randi_range(8, 24):
					_korn(b, rng, rng.randi_range(0, b.size() - 200), rng.randi_range(10, 50),
						rng.randf_range(0.4, 0.9), rng.randf_range(0.2, 1.2))
				spitze = 0.19
			else:  # ein Scheit knackt
				b = _zeit(0.6)
				_holz(b, rng, 100, rng.randf_range(0.6, 1.0))
				for k in rng.randi_range(0, 5):
					_korn(b, rng, rng.randi_range(300, 4000), rng.randi_range(10, 50), rng.randf_range(0.4, 0.9),
						rng.randf_range(0.3, 1.6))
				spitze = 0.3
		&"brunnen":
			b = _zeit(0.9)
			if zweite:  # ein Spritzer aus vielen kleinen Blasen
				for k in rng.randi_range(14, 30):
					_blase(b, int(pow(rng.randf(), 1.5) * 0.5 * TIEF_RATE), rng.randf_range(500.0, 2200.0),
						rng.randf_range(0.1, 0.8), 0.12)
				spitze = 0.15
			else:  # einzelne Gluckser
				var t := 100
				for k in rng.randi_range(1, 4):
					_blase(b, t, rng.randf_range(220.0, 950.0), rng.randf_range(0.4, 1.0), 0.14)
					t += rng.randi_range(300, 1600)
				spitze = 0.18
		&"wald":
			if zweite:  # eine Bö geht durch die Kronen
				b = _zeit(rng.randf_range(2.6, 4.6))
				_boe(b, rng, 250.0, rng.randf_range(900.0, 1400.0), 0.0)
				for k in b.size() / 90:
					var t := rng.randf()
					_korn(b, rng, int(t * (b.size() - 200)), rng.randi_range(20, 150), rng.randf_range(0.3, 0.85),
						pow(sin(PI * t), 2.0) * (0.05 + 0.6 * pow(rng.randf(), 3.0)))
				spitze = 0.2
			else:  # Rascheln im Laub
				b = _zeit(1.3)
				var dauer := rng.randf_range(0.4, 1.2)
				for k in int(dauer * 110.0):
					var t := rng.randf()
					_korn(b, rng, int(t * dauer * TIEF_RATE), rng.randi_range(20, 150), rng.randf_range(0.3, 0.85),
						sin(PI * t) * (0.2 + 1.5 * pow(rng.randf(), 3.0)))
				spitze = 0.15
		&"hoehle":  # ein naher Tropfen
			b = _zeit(0.6)
			_tropf(b, rng, 100, rng.randf_range(600.0, 1700.0))
			_reflexionen(b)
			nachhall = 2.2
			dumpf = 0.3
			spitze = 0.2
		&"ruinen":
			if zweite:  # eine Bö, die in den Lücken aufheult
				b = _zeit(rng.randf_range(2.6, 4.2))
				_boe(b, rng, 180.0, rng.randf_range(700.0, 1100.0), rng.randf_range(0.6, 1.4))
				nachhall = 1.6
				spitze = 0.2
			else:  # ein Steinchen springt
				b = _zeit(1.2)
				_steine(b, rng, rng.randi_range(1, 2), 0.3)
				nachhall = 1.8
				spitze = 0.17
		&"gruft":
			if zweite:  # ein Hauchen wie aus einer Kehle
				b = _zeit(rng.randf_range(1.6, 2.8))
				_hauch(b, rng)
				nachhall = 3.2
				dumpf = 0.45
				spitze = 0.1
			else:  # ein dunkler Tropfen
				b = _zeit(0.6)
				_tropf(b, rng, 100, rng.randf_range(330.0, 700.0))
				_reflexionen(b)
				nachhall = 3.0
				dumpf = 0.45
				spitze = 0.15
		&"glut":
			if zweite:  # Gas zischt aus einem Spalt
				b = _zeit(rng.randf_range(1.2, 2.4))
				_schwall(b, rng, 0.0, b.size() / float(TIEF_RATE), 500.0, rng.randf_range(1400.0, 2200.0), 1.0)
				for k in rng.randi_range(5, 15):
					_korn(b, rng, rng.randi_range(0, b.size() - 200), rng.randi_range(10, 80),
						rng.randf_range(0.3, 0.6), rng.randf_range(0.1, 0.8))
				spitze = 0.14
			else:  # eine Blase platzt
				b = _zeit(1.0)
				var hz := rng.randf_range(80.0, 240.0)
				_blase(b, 150, hz, 1.0, 0.35, 2.0)
				var platzt := rng.randi_range(1100, 2000)
				_korn(b, rng, platzt, rng.randi_range(200, 700), rng.randf_range(0.2, 0.45),
					rng.randf_range(1.0, 2.4))
				for k in rng.randi_range(2, 6):
					_blase(b, platzt + rng.randi_range(0, 2500), rng.randf_range(250.0, 700.0),
						rng.randf_range(0.1, 0.4), 0.2, 1.5)
				spitze = 0.3
		_:
			push_error("Atmo: keine Tupfer für %s" % name)
			b = _zeit(0.4)
	if nachhall > 0.0:
		b = _mit_hall(b, nachhall, dumpf)
	return _als_ereignis(b, spitze)


# --- Die Einzelklänge ----------------------------------------------------------------

## Erzeugt einen Einzelklang (Mono, TIEF_RATE, ohne Schleife). Fester Zufall je
## Schicht, Sorte und Fassung.
static func ereignis(name: StringName, art: StringName, variante := 0) -> AudioStreamWAV:
	var arten: Array = EREIGNISSE[name]["arten"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(SCHICHTEN[name]["seed"]) * 10000 + arten.find(art) * 100 + variante
	var b: PackedFloat32Array
	var spitze := 0.2       # Spitze in der Datei: so laut ist der Klang gegen die Schleife
	var nachhall := 0.0     # Sekunden; 0 = trocken
	var dumpf := 0.4
	match art:
		&"knacken":
			b = _zeit(1.3)
			var t := 200
			for k in rng.randi_range(3, 6):
				_holz(b, rng, t, rng.randf_range(0.3, 1.0))
				for j in rng.randi_range(1, 5):
					_korn(b, rng, t + rng.randi_range(0, 900), rng.randi_range(10, 60),
						rng.randf_range(0.4, 0.9), rng.randf_range(0.3, 1.5))
				t += rng.randi_range(250, 1800)
			spitze = 0.26
		&"scheit":
			b = _zeit(2.0)
			var schlag := _zeit(2.0)
			_anschlag(schlag, rng, 100, 1.0, 60)
			_dazu(b, _moden(schlag, [Vector3(rng.randf_range(75.0, 105.0), 22.0, 1.0),
				Vector3(rng.randf_range(150.0, 210.0), 35.0, 0.6),
				Vector3(rng.randf_range(310.0, 410.0), 60.0, 0.3)]), 0.5)
			_schwall(b, rng, 0.0, 0.6, 60.0, 450.0, 0.7)
			for k in 24:
				var t := 0.04 + pow(rng.randf(), 1.8) * 1.4
				_holz(b, rng, int(t * TIEF_RATE), rng.randf_range(0.1, 0.45) * (1.6 - t))
			spitze = 0.3
		&"aufflammen":
			b = _zeit(2.0)
			_schwall(b, rng, 0.0, 2.0, 110.0, 800.0, 1.0)
			for k in 70:
				var t := rng.randf()
				_korn(b, rng, int(t * 1.9 * TIEF_RATE), rng.randi_range(10, 60), rng.randf_range(0.4, 0.9),
					sin(PI * t) * 1.6 * pow(rng.randf(), 2.0))
			spitze = 0.2
		&"gluckern":
			b = _zeit(1.8)
			var t := 0.05
			for k in rng.randi_range(9, 17):
				_blase(b, int(t * TIEF_RATE), rng.randf_range(160.0, 520.0), rng.randf_range(0.2, 1.0), 0.14)
				t += rng.randf_range(0.015, 0.09) + (0.12 if rng.randf() < 0.2 else 0.0)
				if t > 1.3:
					break
			spitze = 0.2
		&"platschen":
			b = _zeit(1.4)
			_schwall(b, rng, 0.0, 0.4, 500.0, 2000.0, 0.5)
			for k in 70:
				var t := pow(rng.randf(), 1.7) * 0.8
				_blase(b, int(t * TIEF_RATE), 350.0 * pow(6.0, rng.randf()),
					rng.randf_range(0.1, 0.7) * (1.0 - t), 0.12)
			spitze = 0.2
		&"uhu":
			b = _zeit(2.2)
			var hz := rng.randf_range(310.0, 370.0)
			var zweiter := rng.randf_range(0.4, 0.62)
			_eule(b, rng, 0.05, rng.randf_range(0.18, 0.28), hz, 0.6)
			_eule(b, rng, 0.05 + zweiter, rng.randf_range(0.45, 0.72), hz * rng.randf_range(0.95, 1.01), 1.0)
			if variante == 1:
				_eule(b, rng, 1.45, 0.4, hz * 0.93, 0.45)
			nachhall = 2.2
			spitze = 0.14
		&"knarren":
			b = _zeit(1.9)
			_knarren(b, rng, 0.05, rng.randf_range(0.8, 1.7))
			nachhall = 1.4
			spitze = 0.18
		&"ferner_ruf":
			b = _zeit(3.0)
			_jaulen(b, rng, 0.05, rng.randf_range(1.8, 2.9), rng.randf_range(270.0, 320.0),
				rng.randf_range(390.0, 470.0))
			nachhall = 2.6
			spitze = 0.12
		&"zweig":
			b = _zeit(0.7)
			var t := 120
			for k in rng.randi_range(2, 4):
				_holz(b, rng, t, rng.randf_range(0.3, 1.0))
				t += rng.randi_range(200, 1400)
			nachhall = 1.2
			spitze = 0.21
		&"steine":
			b = _zeit(2.4)
			_steine(b, rng, rng.randi_range(3, 5), 2.2)
			nachhall = 2.4
			spitze = 0.24
		&"grollen":
			b = _zeit(3.2)
			_rumpeln(b, rng, 0.0, 3.2, 95.0, 1.0, 0.35)
			for k in 18:
				_anschlag(b, rng, rng.randi_range(9000, 30000), rng.randf_range(0.02, 0.12),
					rng.randi_range(6, 24))
			nachhall = 2.2
			spitze = 0.3
		&"plumps":
			b = _zeit(1.2)
			_blase(b, 150, rng.randf_range(150.0, 240.0), 1.0, 0.35, 1.2)
			_schwall(b, rng, 0.0, 0.25, 400.0, 1800.0, 0.25)
			for k in rng.randi_range(6, 12):
				_blase(b, rng.randi_range(900, 5500), rng.randf_range(500.0, 1400.0),
					rng.randf_range(0.08, 0.35), 0.18)
			_reflexionen(b)
			nachhall = 3.0
			dumpf = 0.3
			spitze = 0.25
		&"boee":
			b = _zeit(3.6)
			_heulwind(b, rng, 3.6, rng.randf_range(230.0, 320.0), rng.randf_range(520.0, 720.0))
			nachhall = 2.0
			spitze = 0.22
		&"stoehnen":
			b = _zeit(3.0)
			_stoehnen(b, rng, 0.05, rng.randf_range(2.0, 2.8), rng.randf_range(92.0, 112.0),
				rng.randf_range(64.0, 80.0))
			nachhall = 3.4
			dumpf = 0.5
			spitze = 0.15
		&"kette":
			b = _zeit(2.2)
			_kette(b, rng)
			nachhall = 3.0
			dumpf = 0.45
			spitze = 0.15
		&"schlag":
			b = _zeit(2.0)
			var stoss := _zeit(2.0)
			_anschlag(stoss, rng, 100, 1.0, 90)
			_dazu(b, _moden(stoss, [Vector3(rng.randf_range(44.0, 58.0), 3.5, 1.0),
				Vector3(rng.randf_range(71.0, 94.0), 5.0, 0.6),
				Vector3(rng.randf_range(130.0, 175.0), 9.0, 0.35),
				Vector3(rng.randf_range(250.0, 340.0), 18.0, 0.15)]), 0.25)
			_rumpeln(b, rng, 0.0, 1.4, 260.0, 0.6, 0.02)
			for k in 14:
				_anschlag(b, rng, rng.randi_range(3000, 16000), rng.randf_range(0.02, 0.1),
					rng.randi_range(5, 20))
			nachhall = 3.5
			dumpf = 0.5
			spitze = 0.32
		&"ausbruch":
			b = _zeit(3.2)
			_rumpeln(b, rng, 0.0, 3.0, 150.0, 1.0, 0.04)
			_schwall(b, rng, 0.05, 2.6, 600.0, 1900.0, 0.25)
			for k in 22:
				_blase(b, int(rng.randf_range(0.1, 2.4) * TIEF_RATE), rng.randf_range(65.0, 230.0),
					rng.randf_range(0.15, 0.6), 0.3, 2.0)
			for k in 45:
				_korn(b, rng, int(pow(rng.randf(), 1.5) * 2.4 * TIEF_RATE), rng.randi_range(20, 120),
					rng.randf_range(0.2, 0.5), rng.randf_range(0.2, 1.4))
			nachhall = 1.8
			spitze = 0.34
		&"dampf":
			b = _zeit(2.2)
			_schwall(b, rng, 0.0, 2.2, 550.0, 1700.0, 1.0)
			for k in 30:
				var t := rng.randf()
				_korn(b, rng, int(t * 2.1 * TIEF_RATE), rng.randi_range(10, 80), rng.randf_range(0.3, 0.6),
					sin(PI * t) * rng.randf_range(0.2, 1.0))
			nachhall = 1.2
			spitze = 0.14
		&"blasen":
			b = _zeit(2.6)
			var t := 0.05
			for k in rng.randi_range(5, 8):
				_blase(b, int(t * TIEF_RATE), rng.randf_range(65.0, 160.0), rng.randf_range(0.5, 1.0), 0.3, 2.0)
				_korn(b, rng, int((t + 0.12) * TIEF_RATE), rng.randi_range(150, 500),
					rng.randf_range(0.2, 0.4), rng.randf_range(0.3, 1.2))
				t += rng.randf_range(0.08, 0.27)
			nachhall = 1.4
			spitze = 0.26
		_:
			push_error("Atmo: unbekannter Einzelklang %s" % art)
			b = _zeit(0.4)
	if nachhall > 0.0:
		b = _mit_hall(b, nachhall, dumpf)
	return _als_ereignis(b, spitze)


# --- Bausteine: Betten und Schwankungen ------------------------------------------------

static func _leer(anzahl: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(anzahl)
	return out


## Leerer Puffer von rund `sekunden` Länge bei TIEF_RATE (gerade Anzahl).
static func _zeit(sekunden: float) -> PackedFloat32Array:
	return _leer((int(sekunden * TIEF_RATE) >> 1) << 1)


static func _dazu(ziel: PackedFloat32Array, quelle: PackedFloat32Array, anteil: float) -> void:
	for i in mini(ziel.size(), quelle.size()):
		ziel[i] += quelle[i] * anteil


## Unregelmäßige Schwankung 0..1: Zufallswerte in ungleichen Abständen (im
## Mittel `sekunden`), weich verbunden; am Ende wieder beim Anfangswert, damit
## die Schleife schließt. Kein Takt wie bei Sinuswellen.
static func _zufall(rng: RandomNumberGenerator, anzahl: int, sekunden: float,
		rate := TIEF_RATE) -> PackedFloat32Array:
	var out := _leer(anzahl)
	var weite := sekunden * rate
	var stellen: Array[int] = [0]
	var werte: Array[float] = [rng.randf()]
	var stelle := int(weite * rng.randf_range(0.35, 1.65))
	while stelle < anzahl - int(weite * 0.35):
		stellen.append(stelle)
		werte.append(rng.randf())
		stelle += maxi(1, int(weite * rng.randf_range(0.35, 1.65)))
	stellen.append(anzahl)
	werte.append(werte[0])
	for k in stellen.size() - 1:
		var ab := stellen[k]
		var laenge := stellen[k + 1] - ab
		var a := werte[k]
		var hub := werte[k + 1] - a
		for i in laenge:
			var t := float(i) / laenge
			out[ab + i] = a + hub * t * t * (3.0 - 2.0 * t)
	return out


## Flache Schwankung um 0.5 (Hub `hub` nach beiden Seiten) für die Schleifen:
## unregelmäßig wie _zufall, aber nie so groß, dass man sie wiedererkennt.
static func _wellig(rng: RandomNumberGenerator, anzahl: int, sekunden: float, hub: float) -> PackedFloat32Array:
	var out := _zufall(rng, anzahl, sekunden)
	for i in anzahl:
		out[i] = 0.5 + (out[i] - 0.5) * 2.0 * hub
	return out


## Rauschbett als Schleife: zweipoliger Tiefpass bei `hz`, Effektivwert 1.
static func _rauschen(rng: RandomNumberGenerator, anzahl: int, hz: float) -> PackedFloat32Array:
	var out := _leer(anzahl + int(UEBERHANG * TIEF_RATE))
	var a := 1.0 - exp(-TAU * hz / TIEF_RATE)
	var y1 := 0.0
	var y2 := 0.0
	for i in out.size():
		y1 += a * (rng.randf_range(-1.0, 1.0) - y1)
		y2 += a * (y1 - y2)
		out[i] = y2
	return _pegeln(_schliessen(out, anzahl), 1.0)


## Rauschen zwischen `unten` und `oben` Hz als Schleife, Effektivwert 1.
static func _band(rng: RandomNumberGenerator, anzahl: int, unten: float, oben: float) -> PackedFloat32Array:
	var out := _leer(anzahl + int(UEBERHANG * TIEF_RATE))
	var a := 1.0 - exp(-TAU * oben / TIEF_RATE)
	var b := 1.0 - exp(-TAU * unten / TIEF_RATE)
	var y1 := 0.0
	var y2 := 0.0
	var tief := 0.0
	for i in out.size():
		y1 += a * (rng.randf_range(-1.0, 1.0) - y1)
		y2 += a * (y1 - y2)
		tief += b * (y2 - tief)
		out[i] = y2 - tief
	return _pegeln(_schliessen(out, anzahl), 1.0)


## Wind: Rauschen, das mit der Böe (0..1) heller wird (Grenze `von` … `bis` Hz).
static func _wind(rng: RandomNumberGenerator, anzahl: int, von: float, bis: float,
		boee: PackedFloat32Array) -> PackedFloat32Array:
	var out := _leer(anzahl + int(UEBERHANG * TIEF_RATE))
	var a := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var tief := 0.0
	for i in out.size():
		if i % 32 == 0:
			a = 1.0 - exp(-TAU * lerpf(von, bis, boee[i % anzahl]) / TIEF_RATE)
		y1 += a * (rng.randf_range(-1.0, 1.0) - y1)
		y2 += a * (y1 - y2)
		tief += 0.03 * (y2 - tief)
		out[i] = y2 - tief
	return _pegeln(_schliessen(out, anzahl), 1.0)


## Resonanz: Rauschen durch ein Band, dessen Mitte mit `steuer` (0..1, Länge
## `anzahl`) zwischen `von` und `bis` Hz wandert. Schleife, Effektivwert 1.
static func _pfeifen(rng: RandomNumberGenerator, anzahl: int, von: float, bis: float,
		daempfung: float, steuer: PackedFloat32Array) -> PackedFloat32Array:
	var out := _leer(anzahl + int(UEBERHANG * TIEF_RATE))
	var tief := 0.0
	var band := 0.0
	var f := 0.0
	for i in out.size():
		if i % 32 == 0:
			f = 2.0 * sin(PI * lerpf(von, bis, steuer[i % anzahl]) / TIEF_RATE)
		band += f * (rng.randf_range(-1.0, 1.0) - tief - daempfung * band)
		tief += f * band
		out[i] = band
	return _pegeln(_schliessen(out, anzahl), 1.0)


# --- Bausteine: Körner und Anschläge ---------------------------------------------------
# Alle laufen über das Ende des Puffers hinaus am Anfang weiter (Schleifen);
# Tupfer und Einzelklänge geben sich Puffer, in die ihr Inhalt passt.

## Ein Korn: kurzer Rauschstoß ohne Tiefen, weich angeschlagen (Knistern,
## Blatt, Splitter). helligkeit klein = dumpf.
static func _korn(ziel: PackedFloat32Array, rng: RandomNumberGenerator, start: int, laenge: int,
		helligkeit: float, amp: float) -> void:
	var n := ziel.size()
	var y := 0.0
	var tief := 0.0
	var huelle := amp
	var abfall := exp(-5.0 / laenge)
	for i in laenge:
		y += helligkeit * (rng.randf_range(-1.0, 1.0) - y)
		tief += 0.08 * (y - tief)
		ziel[(start + i) % n] += (y - tief) * huelle * minf(1.0, i / 10.0)
		huelle *= abfall


## Winziger klingender Tick: ein Sinus, der in Millisekunden verklingt.
static func _klick(ziel: PackedFloat32Array, start: int, hz: float, abkling: float, amp: float,
		rate: int) -> void:
	var n := ziel.size()
	var schritt := TAU * hz / rate
	var huelle := amp
	var abfall := exp(-abkling / rate)
	for i in int(5.0 / abkling * rate):
		ziel[(start + i) % n] += sin(i * schritt) * huelle
		huelle *= abfall


## Wasserblase (nach van den Doel): gedämpfter Ton, dessen Höhe beim Ausklingen
## steigt (`anstieg`); kleine Blasen klingen hoch und kurz.
static func _blase(ziel: PackedFloat32Array, start: int, hz: float, amp: float, anstieg: float,
		daempfung := 1.0) -> void:
	var n := ziel.size()
	var d := (0.043 * hz + 0.0014 * pow(hz, 1.5)) * daempfung
	var laenge := mini(int(4.5 / d * TIEF_RATE), n)
	var abfall := exp(-d / TIEF_RATE)
	var huelle := amp
	var phase := 0.0
	for i in laenge:
		phase += TAU * hz * (1.0 + anstieg * d * i / TIEF_RATE) / TIEF_RATE
		ziel[(start + i) % n] += sin(phase) * huelle * minf(1.0, i / 18.0) * (1.0 - float(i) / laenge)
		huelle *= abfall


## Tropfen: feiner Aufschlag, dann die Blase, manchmal ein zweiter hinterher.
static func _tropf(ziel: PackedFloat32Array, rng: RandomNumberGenerator, start: int, hz: float) -> void:
	_anschlag(ziel, rng, start, 0.2, 14)
	_blase(ziel, start + 25, hz, 1.0, 0.22, 0.7)
	if rng.randf() < 0.4:
		_blase(ziel, start + rng.randi_range(600, 1400), hz * rng.randf_range(1.15, 1.4), 0.35, 0.22, 0.9)


## Anschlag: ein sehr kurzer, runder Rauschstoß (regt Resonanzen an).
static func _anschlag(ziel: PackedFloat32Array, rng: RandomNumberGenerator, start: int, amp: float,
		weich: int) -> void:
	var n := ziel.size()
	for i in weich:
		ziel[(start + i) % n] += rng.randf_range(-1.0, 1.0) * amp * sin(PI * (i + 1.0) / (weich + 1.0))


## Die Anschläge durch Eigenschwingungen (Vector3: Hz, Abklingen/s, Anteil) —
## so klingt ein Körper aus Holz, Stein oder Eisen.
static func _moden(anregung: PackedFloat32Array, moden: Array) -> PackedFloat32Array:
	var n := anregung.size()
	var out := _leer(n)
	for mode: Vector3 in moden:
		var r := exp(-mode.y / TIEF_RATE)
		var w := TAU * mode.x / TIEF_RATE
		var c := 2.0 * r * cos(w)
		var r2 := r * r
		var gain := sin(w) * mode.z
		var y1 := 0.0
		var y2 := 0.0
		for i in n:
			var y := anregung[i] * gain + c * y1 - r2 * y2
			y2 = y1
			y1 = y
			out[i] += y
	return out


## Knackendes Holz: ein bis drei Anschläge dicht hintereinander auf einem Stück
## mit eigenen, zufälligen Eigentönen.
static func _holz(ziel: PackedFloat32Array, rng: RandomNumberGenerator, start: int, amp: float) -> void:
	var schlag := _zeit(0.16)
	var t := 0
	for k in rng.randi_range(1, 3):
		_anschlag(schlag, rng, t, amp * rng.randf_range(0.4, 1.0), rng.randi_range(4, 20))
		t += rng.randi_range(30, 300)
	var hz := rng.randf_range(190.0, 620.0)
	var klang := _moden(schlag, [Vector3(hz, rng.randf_range(55.0, 120.0), 1.0),
		Vector3(hz * rng.randf_range(2.1, 2.6), rng.randf_range(100.0, 180.0), 0.7),
		Vector3(hz * rng.randf_range(3.6, 4.4), rng.randf_range(150.0, 260.0), 0.5)])
	var n := ziel.size()
	for i in klang.size():
		ziel[(start + i) % n] += klang[i] + schlag[i] * 0.35


## Fallende Steine: jeder springt mit kürzer werdenden Abständen aus und hat
## seine eigenen Töne; dazu etwas Grus. `breite`: Zeit, über die sie losfallen.
static func _steine(ziel: PackedFloat32Array, rng: RandomNumberGenerator, anzahl: int, breite: float) -> void:
	var n := ziel.size()
	for s in anzahl:
		var schlaege := _zeit(1.0)
		var t := 0.0
		var abstand := rng.randf_range(0.1, 0.22)
		var amp := rng.randf_range(0.4, 1.0)
		while abstand > 0.015 and t < 0.75:
			_anschlag(schlaege, rng, int(t * TIEF_RATE), amp, rng.randi_range(4, 16))
			t += abstand * rng.randf_range(0.85, 1.2)
			abstand *= rng.randf_range(0.55, 0.8)
			amp *= rng.randf_range(0.55, 0.85)
		for k in 10:
			_anschlag(schlaege, rng, rng.randi_range(int(t * 0.5 * TIEF_RATE), int(0.9 * TIEF_RATE)),
				rng.randf_range(0.02, 0.12), rng.randi_range(3, 8))
		var hz := rng.randf_range(320.0, 1300.0)
		var klang := _moden(schlaege, [Vector3(hz, 140.0, 1.0),
			Vector3(hz * rng.randf_range(1.6, 2.5), 210.0, 0.8),
			Vector3(minf(hz * rng.randf_range(2.9, 4.1), 4800.0), 320.0, 0.6)])
		var von := int(rng.randf_range(0.0, breite * 0.5) * TIEF_RATE)
		for i in klang.size():
			ziel[(von + i) % n] += klang[i] + schlaege[i] * 0.75


## Kette: Häufchen kleiner Schläge auf zweierlei Glieder, aus der Ferne.
static func _kette(ziel: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var n := ziel.size()
	var glieder: Array[PackedFloat32Array] = [_leer(n), _leer(n)]
	var t := 0.04
	for haufen in rng.randi_range(5, 8):
		var kraft := rng.randf_range(0.3, 1.0)
		for k in rng.randi_range(3, 9):
			_anschlag(glieder[rng.randi() % 2], rng, int((t + rng.randf_range(0.0, 0.08)) * TIEF_RATE),
				kraft * rng.randf_range(0.2, 1.0), rng.randi_range(2, 7))
		t += rng.randf_range(0.07, 0.3)
		if t > 1.7:
			break
	var summe := _leer(n)
	for schlaege in glieder:
		var moden: Array = []
		var hz := rng.randf_range(430.0, 680.0)
		for faktor: float in [1.0, 1.62, 2.43, 3.3, 4.71, 6.2]:
			moden.append(Vector3(minf(hz * faktor * rng.randf_range(0.92, 1.08), 4600.0),
				rng.randf_range(35.0, 95.0), 1.0 / (1.0 + faktor * 0.25)))
		_dazu(summe, _moden(schlaege, moden), 1.0)
		_dazu(summe, schlaege, 0.35)
	var y := 0.0
	for i in n:
		y += 0.65 * (summe[i] - y)
		ziel[i] += y


## Knarrendes Holz: ruckendes Haften und Gleiten (unregelmäßige Anschläge,
## etwas Reiben) auf einem Balken.
static func _knarren(ziel: PackedFloat32Array, rng: RandomNumberGenerator, ab: float, dauer: float) -> void:
	var laenge := int(dauer * TIEF_RATE)
	var schlaege := _zeit(dauer + 0.15)
	var tempo := rng.randf_range(10.0, 18.0)
	var phase := 0.0
	for i in laenge:
		var welle := sin(PI * i / laenge)
		phase += (tempo + 32.0 * welle * welle) / TIEF_RATE
		if phase >= 1.0:
			phase -= 1.0 + rng.randf_range(-0.35, 0.35)
			_anschlag(schlaege, rng, i, rng.randf_range(0.3, 1.0) * welle, rng.randi_range(3, 12))
		schlaege[i] += rng.randf_range(-1.0, 1.0) * 0.03 * welle
	var hz := rng.randf_range(210.0, 320.0)
	var klang := _moden(schlaege, [Vector3(hz, 45.0, 1.0),
		Vector3(hz * rng.randf_range(2.1, 2.4), 70.0, 0.6),
		Vector3(hz * rng.randf_range(3.5, 3.9), 100.0, 0.45),
		Vector3(hz * rng.randf_range(5.6, 6.3), 160.0, 0.25)])
	var start := int(ab * TIEF_RATE)
	for i in klang.size():
		ziel[(start + i) % ziel.size()] += klang[i]


# --- Bausteine: Schwälle und Stimmen ---------------------------------------------------

## An- und abschwellendes, unruhiges Rauschen zwischen `unten` und `oben` Hz.
static func _schwall(ziel: PackedFloat32Array, rng: RandomNumberGenerator, ab: float, dauer: float,
		unten: float, oben: float, amp: float) -> void:
	var roh := _zeit(dauer)
	var a := 1.0 - exp(-TAU * oben / TIEF_RATE)
	var b := 1.0 - exp(-TAU * unten / TIEF_RATE)
	var y1 := 0.0
	var y2 := 0.0
	var tief := 0.0
	for i in roh.size():
		y1 += a * (rng.randf_range(-1.0, 1.0) - y1)
		y2 += a * (y1 - y2)
		tief += b * (y2 - tief)
		roh[i] = y2 - tief
	_pegeln(roh, 0.4 * amp)
	var flackern := _zufall(rng, roh.size(), 0.12)
	var start := int(ab * TIEF_RATE)
	for i in roh.size():
		var huelle := sin(PI * i / roh.size())
		ziel[(start + i) % ziel.size()] += roh[i] * huelle * huelle * (0.35 + 0.9 * flackern[i])


## Grollen: tiefes Rauschen, das in `anstieg` (Anteil) einsetzt und unruhig
## ausrollt.
static func _rumpeln(ziel: PackedFloat32Array, rng: RandomNumberGenerator, ab: float, dauer: float,
		hz: float, amp: float, anstieg: float) -> void:
	var roh := _zeit(dauer)
	var a := 1.0 - exp(-TAU * hz / TIEF_RATE)
	var y1 := 0.0
	var y2 := 0.0
	var tief := 0.0
	for i in roh.size():
		y1 += a * (rng.randf_range(-1.0, 1.0) - y1)
		y2 += a * (y1 - y2)
		tief += 0.015 * (y2 - tief)
		roh[i] = y2 - tief
	_pegeln(roh, 0.4 * amp)
	var unruhe := _zufall(rng, roh.size(), 0.13)
	var start := int(ab * TIEF_RATE)
	for i in roh.size():
		var t := float(i) / roh.size()
		var rest := 1.0 - t
		ziel[(start + i) % ziel.size()] += roh[i] * minf(1.0, t / anstieg) * rest * sqrt(rest) \
			* (0.35 + 1.2 * unruhe[i])


## Eine einzelne Bö: Wind, der anschwillt (heller wird) und wieder nachlässt;
## `pfeifen` > 0 lässt ihn in einer Lücke aufheulen.
static func _boe(ziel: PackedFloat32Array, rng: RandomNumberGenerator, unten: float, oben: float,
		pfeifen: float) -> void:
	var laenge := ziel.size()
	var unruhe := _zufall(rng, laenge, 0.35)
	var gipfel := rng.randf_range(0.3, 0.6)
	var mitte := rng.randf_range(280.0, 420.0)
	var a := 0.0
	var f := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var tief := 0.0
	var band := 0.0
	var grund := 0.0
	for i in laenge:
		var t := float(i) / laenge
		var h := t / gipfel if t < gipfel else (1.0 - t) / (1.0 - gipfel)
		var g := h * h * (3.0 - 2.0 * h) * (0.5 + 0.8 * unruhe[i])
		if i % 32 == 0:
			a = 1.0 - exp(-TAU * lerpf(unten, oben, minf(g, 1.0)) / TIEF_RATE)
			f = 2.0 * sin(PI * (mitte + 320.0 * g) / TIEF_RATE)
		var x := rng.randf_range(-1.0, 1.0)
		y1 += a * (x - y1)
		y2 += a * (y1 - y2)
		tief += 0.03 * (y2 - tief)
		band += f * (x - grund - 0.07 * band)
		grund += f * band
		ziel[i] += (y2 - tief + band * pfeifen * 0.05) * g


## Hauchen: Atemrauschen durch zwei Mundformanten, zögernd an- und abschwellend.
static func _hauch(ziel: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var laenge := ziel.size()
	var unruhe := _zufall(rng, laenge, 0.25)
	var r := exp(-PI * 140.0 / TIEF_RATE)
	var c1 := 2.0 * r * cos(TAU * rng.randf_range(330.0, 520.0) / TIEF_RATE)
	var c2 := 2.0 * r * cos(TAU * rng.randf_range(750.0, 1050.0) / TIEF_RATE)
	var a1 := 0.0
	var a2 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	for i in laenge:
		var x := rng.randf_range(-1.0, 1.0) * (1.0 - r)
		var a := x + c1 * a1 - r * r * a2
		a2 = a1
		a1 = a
		var b := x + c2 * b1 - r * r * b2
		b2 = b1
		b1 = b
		var welle := sin(PI * i / laenge)
		ziel[i] += (a + 0.5 * b) * welle * welle * (0.3 + 1.1 * unruhe[i])


## Heulende Bö: Wind, aus dem sich ein Ton hebt, der unruhig steigt und fällt.
static func _heulwind(ziel: PackedFloat32Array, rng: RandomNumberGenerator, dauer: float,
		von: float, gipfel: float) -> void:
	var laenge := mini(int(dauer * TIEF_RATE), ziel.size())
	var unruhe := _zufall(rng, laenge, 0.45)
	var tief := 0.0
	var band := 0.0
	var luft := 0.0
	var f := 0.0
	for i in laenge:
		var welle := sin(PI * i / laenge)
		if i % 32 == 0:
			f = 2.0 * sin(PI * lerpf(von, gipfel, welle * (0.3 + 0.7 * unruhe[i])) / TIEF_RATE)
		var x := rng.randf_range(-1.0, 1.0)
		band += f * (x - tief - 0.09 * band)
		tief += f * band
		luft += 0.14 * (x - luft)
		ziel[i] += (band * 0.15 + luft * 0.55) * welle * welle * (0.4 + unruhe[i])


## Ruf eines Nachtvogels: runder Ton mit Atemluft, Zittern und leichtem
## Schwanken der Höhe.
static func _eule(ziel: PackedFloat32Array, rng: RandomNumberGenerator, ab: float, dauer: float,
		hz: float, amp: float) -> void:
	var n := ziel.size()
	var start := int(ab * TIEF_RATE)
	var laenge := int(dauer * TIEF_RATE)
	var r := exp(-PI * 70.0 / TIEF_RATE)
	var c := 2.0 * r * cos(TAU * hz / TIEF_RATE)
	var y1 := 0.0
	var y2 := 0.0
	var phase := 0.0
	var wackeln := 0.0
	var wohin := 0.0
	var beben := rng.randf_range(6.0, 8.5)
	for i in laenge:
		var zeit := float(i) / TIEF_RATE
		var t := float(i) / laenge
		if i % 280 == 0:
			wohin = rng.randf_range(-1.0, 1.0)
		wackeln += 0.012 * (wohin - wackeln)
		phase += TAU * hz * (1.0 + 0.05 * sin(PI * t) - 0.05 * t + 0.009 * wackeln
			+ 0.008 * sin(TAU * beben * zeit)) / TIEF_RATE
		var y := rng.randf_range(-1.0, 1.0) * (1.0 - r) + c * y1 - r * r * y2
		y2 = y1
		y1 = y
		var huelle := minf(1.0, zeit / 0.08) * minf(1.0, (dauer - zeit) / 0.16) \
			* (1.0 + 0.2 * wackeln + 0.1 * sin(TAU * beben * zeit))
		ziel[(start + i) % n] += (sin(phase) + 0.13 * sin(2.0 * phase) + 0.04 * sin(3.0 * phase) + 1.6 * y) \
			* amp * huelle


## Fernes Jaulen: eine Kehle, die ansteigt, hält und absinkt, mit Obertönen,
## Atem und wachsendem Zittern.
static func _jaulen(ziel: PackedFloat32Array, rng: RandomNumberGenerator, ab: float, dauer: float,
		von: float, gipfel: float) -> void:
	var n := ziel.size()
	var start := int(ab * TIEF_RATE)
	var laenge := int(dauer * TIEF_RATE)
	var r := exp(-PI * 160.0 / TIEF_RATE)
	var c := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var phase := 0.0
	var wackeln := 0.0
	var wohin := 0.0
	for i in laenge:
		var zeit := float(i) / TIEF_RATE
		var t := float(i) / laenge
		var hz := gipfel * (1.0 - 0.06 * t)
		if t < 0.28:
			hz = lerpf(von, hz, sin(0.5 * PI * t / 0.28))
		elif t > 0.66:
			hz = lerpf(hz, von * 0.86, (t - 0.66) / 0.34)
		if i % 300 == 0:
			wohin = rng.randf_range(-1.0, 1.0)
		wackeln += 0.01 * (wohin - wackeln)
		if i % 64 == 0:
			c = 2.0 * r * cos(TAU * hz * 2.0 / TIEF_RATE)
		phase += TAU * hz * (1.0 + 0.016 * wackeln + 0.022 * t * sin(TAU * 5.3 * zeit)) / TIEF_RATE
		var y := rng.randf_range(-1.0, 1.0) * (1.0 - r) + c * y1 - r * r * y2
		y2 = y1
		y1 = y
		var huelle := minf(1.0, zeit / 0.3) * minf(1.0, (dauer - zeit) / (dauer * 0.35)) \
			* (1.0 + 0.25 * wackeln)
		ziel[(start + i) % n] += (sin(phase) + 0.4 * sin(2.0 * phase) + 0.18 * sin(3.0 * phase)
			+ 0.07 * sin(4.0 * phase) + 2.0 * y) * huelle


## Stöhnen ohne Worte: rauer Stimmton mit Hauch durch drei Mundformanten, die
## sich von "u" nach "a" öffnen und wieder schließen.
static func _stoehnen(ziel: PackedFloat32Array, rng: RandomNumberGenerator, ab: float, dauer: float,
		von: float, bis: float) -> void:
	var n := ziel.size()
	var start := int(ab * TIEF_RATE)
	var laenge := int(dauer * TIEF_RATE)
	var r1 := exp(-PI * 90.0 / TIEF_RATE)
	var r2 := exp(-PI * 120.0 / TIEF_RATE)
	var r3 := exp(-PI * 200.0 / TIEF_RATE)
	var c1 := 0.0
	var c2 := 0.0
	var c3 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var d1 := 0.0
	var d2 := 0.0
	var phase := 0.0
	var glatt := 0.0
	var wackeln := 0.0
	var wohin := 0.0
	for i in laenge:
		var zeit := float(i) / TIEF_RATE
		var t := float(i) / laenge
		var offen := sin(PI * t)
		if i % 250 == 0:
			wohin = rng.randf_range(-1.0, 1.0)
		wackeln += 0.015 * (wohin - wackeln)
		if i % 64 == 0:
			c1 = 2.0 * r1 * cos(TAU * lerpf(340.0, 680.0, offen) / TIEF_RATE)
			c2 = 2.0 * r2 * cos(TAU * lerpf(700.0, 1100.0, offen) / TIEF_RATE)
			c3 = 2.0 * r3 * cos(TAU * lerpf(2250.0, 2550.0, offen) / TIEF_RATE)
		phase = fmod(phase + lerpf(von, bis, t) * (1.0 + 0.03 * wackeln + 0.022 * t * sin(TAU * 4.8 * zeit))
			/ TIEF_RATE, 1.0)
		glatt += 0.35 * (2.0 * phase - 1.0 - glatt)
		var x := glatt + rng.randf_range(-0.22, 0.22)
		var a := x * (1.0 - r1) + c1 * a1 - r1 * r1 * a2
		a2 = a1
		a1 = a
		var b := x * (1.0 - r2) + c2 * b1 - r2 * r2 * b2
		b2 = b1
		b1 = b
		var d := x * (1.0 - r3) + c3 * d1 - r3 * r3 * d2
		d2 = d1
		d1 = d
		var huelle := offen * sqrt(offen) * (1.0 + 0.2 * wackeln - 0.1 * sin(TAU * 4.2 * zeit))
		ziel[(start + i) % n] += (a + 0.6 * b + 0.15 * d) * huelle


# --- Bausteine: Hall, Mischen, Ablegen -------------------------------------------------

## Die ersten Wände: ein paar gedämpfte, ungleich verzögerte Echos.
static func _reflexionen(ziel: PackedFloat32Array) -> void:
	var n := ziel.size()
	var quelle := ziel.duplicate()
	var y := 0.0
	for i in n:
		y += 0.5 * (quelle[i] - y)
		quelle[i] = y
	for echo: Vector2 in [Vector2(0.017, 0.45), Vector2(0.029, 0.33), Vector2(0.047, 0.26), Vector2(0.071, 0.18)]:
		var versatz := int(echo.x * TIEF_RATE)
		for i in n - versatz:
			ziel[i + versatz] += quelle[i] * echo.y


## Diffuser Gewölbe-Hall: drei Allpässe verschmieren die Eingabe, dann vier
## rückgekoppelte Laufzeiten, die sich gegenseitig mischen (kein metallisches
## Klingeln). Gerechnet mit halber TIEF_RATE; liefert nur den Nachhall, gleich
## lang wie `ein` (gerade Anzahl). `nachhall`: Sekunden bis -60 dB; `dumpf`
## 0..1: wie schnell die Höhen sterben. `kreis`: die Eingabe ist eine Schleife
## — der Hall läuft sich an ihrem Ende ein und klingt nahtlos über die Naht.
static func _hall(ein: PackedFloat32Array, nachhall: float, dumpf: float, kreis: bool) -> PackedFloat32Array:
	var n := ein.size()
	var m := n >> 1
	var rate := TIEF_RATE * 0.5
	var klein := _leer(m)
	for i in m:
		klein[i] = 0.5 * (ein[i + i] + ein[i + i + 1])
	var aus := _leer(m)
	var p1 := _leer(73)
	var p2 := _leer(113)
	var p3 := _leer(197)
	var k1 := _leer(353)
	var k2 := _leer(449)
	var k3 := _leer(563)
	var k4 := _leer(691)
	var g1 := pow(0.001, k1.size() / (nachhall * rate))
	var g2 := pow(0.001, k2.size() / (nachhall * rate))
	var g3 := pow(0.001, k3.size() / (nachhall * rate))
	var g4 := pow(0.001, k4.size() / (nachhall * rate))
	var s1 := 0.0
	var s2 := 0.0
	var s3 := 0.0
	var s4 := 0.0
	var vorlauf := mini(m, int(nachhall * rate)) if kreis else 0
	var versatz := int(0.03 * rate)  # erste Wand
	for t in vorlauf + m:
		var j := t - vorlauf
		var x := klein[(j + m) % m]
		var q := t % 73
		var v := x + p1[q] * 0.62
		x = p1[q] - v * 0.62
		p1[q] = v
		q = t % 113
		v = x + p2[q] * 0.62
		x = p2[q] - v * 0.62
		p2[q] = v
		q = t % 197
		v = x + p3[q] * 0.62
		x = p3[q] - v * 0.62
		p3[q] = v
		var i1 := t % 353
		var i2 := t % 449
		var i3 := t % 563
		var i4 := t % 691
		var y1 := k1[i1]
		var y2 := k2[i2]
		var y3 := k3[i3]
		var y4 := k4[i4]
		s1 = y1 + (s1 - y1) * dumpf
		s2 = y2 + (s2 - y2) * dumpf
		s3 = y3 + (s3 - y3) * dumpf
		s4 = y4 + (s4 - y4) * dumpf
		var a := s1 * g1 + s2 * g2
		var b := s1 * g1 - s2 * g2
		var c := s3 * g3 + s4 * g4
		var d := s3 * g3 - s4 * g4
		k1[i1] = x + 0.5 * (a + c)
		k2[i2] = x + 0.5 * (b + d)
		k3[i3] = x + 0.5 * (a - c)
		k4[i4] = x + 0.5 * (b - d)
		if j >= 0 and (kreis or j + versatz < m):
			aus[(j + versatz) % m] = (y1 - y2 + y3 - y4) * 0.5
	return _hoch(aus, n)


## Hängt Platz für den Nachhall an und mischt ihn dazu.
static func _mit_hall(trocken: PackedFloat32Array, nachhall: float, dumpf: float) -> PackedFloat32Array:
	var voll := trocken.duplicate()
	voll.resize(trocken.size() + ((int(nachhall * 0.55 * TIEF_RATE) >> 1) << 1))
	var hall := _hall(voll, nachhall, dumpf, false)
	for i in voll.size():
		voll[i] += hall[i] * 1.1
	return voll


## Halbe Rate » ganze (Zwischenwerte gemittelt, über die Naht hinweg).
static func _hoch(tief: PackedFloat32Array, anzahl: int) -> PackedFloat32Array:
	var out := _leer(anzahl)
	var vorher := tief[0]
	var i := 0
	for j in range(1, tief.size() + 1):
		var naechster := tief[j % tief.size()]
		out[i] = vorher
		out[i + 1] = 0.5 * (vorher + naechster)
		vorher = naechster
		i += 2
	return out


## Macht aus `anzahl` + Überhang Abtastwerten eine Schleife: der Überhang
## blendet in den Anfang. Auf den letzten Abtastwert folgt damit genau der,
## der im Rohsignal auf ihn folgte — kein Sprung an der Naht. Gewichte mit
## gleicher Leistung, weil beide Stücke unabhängiges Rauschen sind.
static func _schliessen(roh: PackedFloat32Array, anzahl: int) -> PackedFloat32Array:
	var ueber := roh.size() - anzahl
	var out := roh.slice(0, anzahl)
	for i in ueber:
		var t := 0.5 * PI * i / ueber
		out[i] = roh[i] * sin(t) + roh[anzahl + i] * cos(t)
	return out


## Auf einen Effektivwert bringen.
static func _pegeln(samples: PackedFloat32Array, rms: float) -> PackedFloat32Array:
	var summe := 0.0
	for v in samples:
		summe += v * v
	var faktor := rms / maxf(sqrt(summe / maxi(1, samples.size())), 0.000001)
	for i in samples.size():
		samples[i] *= faktor
	return samples


## Fertige Abtastwerte » 16-Bit-Mono-Schleife: ohne Gleichanteil, mit festem
## Pegel und weich gedeckelten Spitzen.
static func _als_schleife(samples: PackedFloat32Array) -> AudioStreamWAV:
	var mittel := 0.0
	for v in samples:
		mittel += v
	mittel /= samples.size()
	for i in samples.size():
		samples[i] -= mittel
	_pegeln(samples, PEGEL)
	var rest := SPITZE_MAX - KNIE
	for i in samples.size():
		var v := samples[i]
		if v > KNIE:
			samples[i] = KNIE + rest * tanh((v - KNIE) / rest)
		elif v < -KNIE:
			samples[i] = -KNIE - rest * tanh((-v - KNIE) / rest)
	var wav := _als_wav(samples, MIX_RATE)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples.size()
	return wav


## Tupfer und Einzelklang: weich ein- und ausgeblendet (kein Knacks), auf
## `spitze` gebracht.
static func _als_ereignis(samples: PackedFloat32Array, spitze: float) -> AudioStreamWAV:
	var n := samples.size()
	var ein := mini(60, n)
	for i in ein:
		samples[i] *= float(i) / ein
	var aus := mini(int(0.25 * TIEF_RATE), n >> 2)
	for i in aus:
		samples[n - 1 - i] *= float(i) / aus
	var hoechste := 0.0
	for v in samples:
		hoechste = maxf(hoechste, absf(v))
	var faktor := minf(spitze, SPITZE_MAX) / maxf(hoechste, 0.000001)
	for i in n:
		samples[i] *= faktor
	return _als_wav(samples, TIEF_RATE)


static func _als_wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(samples[i] * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	return wav
