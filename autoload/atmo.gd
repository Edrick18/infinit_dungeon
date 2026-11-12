extends Node
## Autoload "Atmo": leise Umgebungsschicht unter der Musik — Feuerknistern und
## Brunnen in der Stadt, je Biom eine eigene Luft im Dungeon — und der Takt
## der Schritte. Wie Sfx und Music ohne Audio-Dateien: jede Schicht ist eine
## kurze, im Code erzeugte Schleife (AudioStreamWAV, LOOP_FORWARD), gerendert
## in einem Hintergrund-Thread (Stadt zuerst).
##
## Nutzung: Atmo.ort(self, {&"hoehle": 1.0}) beim Betreten eines Ortes; die
## Stadt stellt beim Laufen Atmo.abstand(&"lagerfeuer", meter) nach. Verlässt
## die Szene den Baum (Menü, Kampf, Ebenenwechsel), blenden alle Schichten
## weich aus — im Kampf schweigt die Atmo, dort sind Musik und Effekte dicht
## genug. Schritte: Atmo.schritt_takt(hopser_vorher, hopser_nachher) aus der
## Lauf-Animation. Alles läuft über den Bus "Effekte".

const MIX_RATE := 22050
const BUS := &"Effekte"
## Sekunden für den ganzen Weg stumm » voll (Szenenwechsel, Kampfbeginn).
const BLENDZEIT := 0.5
## Ein Bild zählt höchstens so viel: nach einem Laderuckler springt die
## Lautstärke nicht, sie blendet hörbar weiter (wie Blende.SCHRITT_MAX).
const SCHRITT_MAX := 0.05
## Pegel jeder Schleife in der Datei (Effektivwert) und Deckel für Spitzen;
## die Lautstärke im Spiel bestimmt allein "db" der Schicht.
const PEGEL := 0.1
const SPITZE_MAX := 0.8
## Überhang, der beim Schließen der Schleife in den Anfang blendet.
const UEBERHANG := 0.3
## So lange nach dem Betreten eines Ortes klingt kein Schritt: die Figur
## setzt beim Erscheinen einmal auf (ihr Hopser läuft kurz an), ohne zu gehen.
const ANKUNFT_MS := 500

## Schichten: Länge der Schleife, Lautstärke bei voller Stärke und fester
## Zufall (jede Schleife klingt bei jedem Start gleich). Mit PEGEL -20 dB
## in der Datei liegt eine Schicht bei "db" -15 um -35 dB: rund 22 dB unter
## der Musik (Effektivwert etwa -13 dB) — hörbar in ihren Pausen, nie davor;
## Spitzen bleiben unter dem Knopf-Klick. Die Höhle ist leiser angesetzt,
## weil ihre Tropfen als Spitzen herausragen. "voll"/"stumm": Abstand in
## Welteinheiten, bis zu dem die Quelle voll klingt bzw. ab dem sie schweigt
## (nur Quellen mit festem Ort).
const SCHICHTEN := {
	&"lagerfeuer": {"dauer": 5.0, "db": -14.0, "seed": 41, "voll": 1.3, "stumm": 7.5},
	&"brunnen": {"dauer": 4.0, "db": -15.0, "seed": 53, "voll": 1.4, "stumm": 7.0},
	&"wald": {"dauer": 8.0, "db": -15.0, "seed": 61},
	&"hoehle": {"dauer": 9.0, "db": -19.0, "seed": 71},
	&"ruinen": {"dauer": 8.0, "db": -16.0, "seed": 83},
	&"gruft": {"dauer": 9.0, "db": -15.0, "seed": 97},
	&"glut": {"dauer": 6.0, "db": -15.0, "seed": 103},
}
## Reihenfolge = Wichtigkeit: die Stadt kommt nach dem Titel zuerst.
const REIHENFOLGE: Array[StringName] = [&"lagerfeuer", &"brunnen", &"wald", &"hoehle",
	&"ruinen", &"gruft", &"glut"]

var enabled := true

var _spieler: Dictionary = {}  ## Schicht » AudioStreamPlayer
var _soll: Dictionary = {}     ## Schicht » gewünschte Stärke 0..1
var _ist: Dictionary = {}      ## Schicht » hörbare Stärke 0..1 (läuft dem Soll nach)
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
		var player := AudioStreamPlayer.new()
		player.bus = BUS
		add_child(player)
		_spieler[name] = player
		_soll[name] = 0.0
		_ist[name] = 0.0
	set_process(false)
	_thread = Thread.new()
	_thread.start(_alle_rendern)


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
	if enabled and _sfx != null and schritt_faellig(vorher, nachher) 			and Time.get_ticks_msec() >= _schritte_ab:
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


# --- Blenden -----------------------------------------------------------------------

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
		else:
			player.volume_db = pegel_db(name, wert)
			if not player.playing:
				player.play(randf() * player.stream.get_length())
		if wert != ziel:
			ruhig = false
	if ruhig:
		set_process(false)


# --- Rendern (Hintergrund-Thread) ----------------------------------------------------

func _alle_rendern() -> void:
	for name in REIHENFOLGE:
		if _abbrechen:
			return
		call_deferred("_fertig", name, schleife(name))


func _fertig(name: StringName, stream: AudioStreamWAV) -> void:
	(_spieler[name] as AudioStreamPlayer).stream = stream
	set_process(true)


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
# Aufbau überall gleich: ein Rauschbett mit Überhang, das _schliessen zur
# Schleife macht (Effektivwert 1), darauf einzelne Ereignisse (Knistern,
# Tropfen), die über das Ende hinaus am Anfang weiterklingen.

## Lagerfeuer: dunkles Fauchen der Glut, das leicht flackert, darüber dichtes,
## helles Knistern.
static func _lagerfeuer(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n + _ueberhang()
	var bett := _rauschen(rng, m, 0.05)
	var zischen := _rauschen(rng, m, 0.35)
	var flackern := _woge(rng, n, [2, 3, 7])
	for i in m:
		bett[i] = (bett[i] * 0.8 + zischen[i] * 0.2) * (0.65 + 0.35 * flackern[i % n])
	var out := _pegeln(_schliessen(bett, n), 1.0)
	_knistern(out, rng, int(n / float(MIX_RATE) * 9.0), 5.0, 0.7)
	return out


## Brunnen: Rauschen durch ein Band, dessen Mitte ständig springt (das
## Gluckern), dazu einzelne helle Tropfen ins Becken.
static func _brunnen(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n + _ueberhang()
	var bett := PackedFloat32Array()
	bett.resize(m)
	var tief := 0.0
	var band := 0.0
	var mitte := 1400.0
	var ziel := 1400.0
	var dunkel := 0.0
	for i in m:
		if i % 400 == 0:  # etwa alle 18 ms eine neue Tonlage
			ziel = rng.randf_range(600.0, 2600.0)
		mitte += 0.004 * (ziel - mitte)
		var f := 2.0 * sin(PI * mitte / MIX_RATE)
		var x := rng.randf_range(-1.0, 1.0)
		band += f * (x - tief - 0.35 * band)
		tief += f * band
		dunkel += 0.2 * (x - dunkel)
		bett[i] = band + dunkel * 0.8
	var out := _pegeln(_schliessen(bett, n), 1.0)
	for k in int(n / float(MIX_RATE) * 4.5):
		_blubb(out, rng.randi_range(0, n - 1), rng.randf_range(600.0, 1500.0), 1.5,
			rng.randf_range(0.03, 0.07), rng.randf_range(0.6, 1.8))
	return out


## Wald: Wind in den Blättern — helles Rauschen ohne Tiefen, das in Böen
## an- und abschwillt und im Laub zittert, darunter ein ruhiger Luftzug.
static func _wald(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n + _ueberhang()
	var laub := _rauschen(rng, m, 0.4)
	var grund := _rauschen(rng, m, 0.03)
	var boee := _woge(rng, n, [1, 2, 3, 5])
	var zittern := _woge(rng, n, [13, 19, 29])
	var tief := 0.0
	for i in m:
		tief += 0.05 * (laub[i] - tief)
		var b := boee[i % n]
		laub[i] = (laub[i] - tief) * (0.15 + 0.85 * b * b) * (0.7 + 0.3 * zittern[i % n]) \
			+ grund[i] * 0.45 * (0.5 + 0.5 * b)
	return _pegeln(_schliessen(laub, n), 1.0)


## Höhle: fast stille, dumpfe Luft; einzelne Tropfen mit Nachhall von den Wänden.
static func _hoehle(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var out := _pegeln(_schliessen(_rauschen(rng, n + _ueberhang(), 0.03), n), 0.3)
	var tropfen := 8
	for k in tropfen:
		# Jeder Tropfen in seinem eigenen Zeitfenster: unregelmäßig, nie gehäuft.
		var start := int((k + rng.randf_range(0.15, 0.85)) * n / tropfen)
		_tropfen_mit_hall(out, start, rng.randf_range(750.0, 1500.0), rng.randf_range(1.6, 3.2), 14.0)
	return out


## Ruinen: Wind, der durch Mauerlücken zieht — zwei hohle Bänder, deren
## Tonhöhe mit den Böen steigt und fällt.
static func _ruinen(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n + _ueberhang()
	var out := _rauschen(rng, m, 0.03)
	var boee := _woge(rng, n, [1, 2, 3])
	var zug := _woge(rng, n, [2, 5])
	var tief1 := 0.0
	var band1 := 0.0
	var tief2 := 0.0
	var band2 := 0.0
	for i in m:
		var b := boee[i % n]
		var x := rng.randf_range(-1.0, 1.0)
		var f1 := 2.0 * sin(PI * (240.0 + 260.0 * b) / MIX_RATE)
		band1 += f1 * (x - tief1 - 0.22 * band1)
		tief1 += f1 * band1
		var f2 := 2.0 * sin(PI * (520.0 + 380.0 * zug[i % n]) / MIX_RATE)
		band2 += f2 * (x - tief2 - 0.3 * band2)
		tief2 += f2 * band2
		out[i] = (band1 + band2 * 0.4) * (0.2 + 0.8 * b) + out[i] * 0.12
	return _pegeln(_schliessen(out, n), 1.0)


## Gruft: tiefes Grollen, das langsam atmet, mit einem hohlen Ton darin;
## selten ein ferner, dunkler Tropfen. Kein Zischen, keine Höhen.
static func _gruft(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n + _ueberhang()
	var out := _rauschen(rng, m, 0.02)
	var atem := _woge(rng, n, [1, 2])
	var tief := 0.0
	var band := 0.0
	for i in m:
		var a := atem[i % n]
		var f := 2.0 * sin(PI * (95.0 + 30.0 * a) / MIX_RATE)
		band += f * (rng.randf_range(-1.0, 1.0) - tief - 0.15 * band)
		tief += f * band
		out[i] = (out[i] + band * 1.6) * (0.55 + 0.45 * a)
	out = _pegeln(_schliessen(out, n), 1.0)
	_tropfen_mit_hall(out, int(n * 0.31), 430.0, 1.6, 9.0)
	_tropfen_mit_hall(out, int(n * 0.78), 370.0, 1.2, 9.0)
	return out


## Höllenschlund: bebendes Grollen der Tiefe, Zischen in Schwällen, dumpfes
## Knacken der Glut und träge Blasen in der Lava.
static func _glut(rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var m := n + _ueberhang()
	var out := _rauschen(rng, m, 0.025)
	var zisch := _rauschen(rng, m, 0.5)
	var beben := _woge(rng, n, [3, 5, 8])
	var schwall := _woge(rng, n, [1, 2])
	var tief := 0.0
	for i in m:
		tief += 0.1 * (zisch[i] - tief)
		var s := schwall[i % n]
		out[i] = out[i] * (0.6 + 0.4 * beben[i % n]) + (zisch[i] - tief) * 0.22 * s * s * s
	out = _pegeln(_schliessen(out, n), 1.0)
	_knistern(out, rng, int(n / float(MIX_RATE) * 3.5), 3.0, 0.3)
	var blasen := 7
	for k in blasen:
		_blubb(out, int((k + rng.randf_range(0.1, 0.9)) * n / blasen), rng.randf_range(60.0, 95.0),
			1.35, rng.randf_range(0.14, 0.2), rng.randf_range(1.2, 2.0))
	return out


# --- Bausteine -----------------------------------------------------------------------

static func _ueberhang() -> int:
	return int(UEBERHANG * MIX_RATE)


## Rauschen mit Tiefpass (helligkeit 0..1: klein = dumpf), Effektivwert 1.
static func _rauschen(rng: RandomNumberGenerator, anzahl: int, helligkeit: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(anzahl)
	# Ein Pol dämpft weißes Rauschen (Varianz 1/3) um a / (2 - a).
	var gain := sqrt(3.0 * (2.0 - helligkeit) / helligkeit)
	var y := 0.0
	for i in anzahl:
		y += helligkeit * (rng.randf_range(-1.0, 1.0) - y)
		out[i] = y * gain
	return out


## Langsame Schwankung 0..1 aus Sinuswellen mit ganzer Wellenzahl je Schleife:
## wiederholt sich nach `anzahl` Abtastwerten exakt (Böen, Flackern, Atmen).
static func _woge(rng: RandomNumberGenerator, anzahl: int, wellen: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(anzahl)
	var phasen: Array[float] = []
	for w in wellen:
		phasen.append(rng.randf() * TAU)
	var schritt := TAU / anzahl
	for i in anzahl:
		var summe := 0.0
		for j in wellen.size():
			summe += sin(i * schritt * wellen[j] + phasen[j])
		out[i] = 0.5 + 0.5 * summe / wellen.size()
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


## Knistern: kurze Rauschstöße (3–12 ms) an zufälligen Stellen, die meisten
## leise, wenige laut. helligkeit klein = dumpfes Knacken.
static func _knistern(out: PackedFloat32Array, rng: RandomNumberGenerator, anzahl: int,
		staerke: float, helligkeit: float) -> void:
	var n := out.size()
	for k in anzahl:
		var start := rng.randi_range(0, n - 1)
		var laenge := int(rng.randf_range(0.003, 0.012) * MIX_RATE)
		var amp := staerke * (0.08 + 0.92 * pow(rng.randf(), 3.0))
		var y := 0.0
		for i in laenge:
			y += helligkeit * (rng.randf_range(-1.0, 1.0) - y)
			out[(start + i) % n] += y * amp * exp(-5.0 * i / laenge)


## Tropfen: Sinus, dessen Tonhöhe im Aufschlag kurz abfällt, dann ausklingt.
static func _tropfen(out: PackedFloat32Array, start: int, hz: float, amp: float, abkling: float) -> void:
	var n := out.size()
	var laenge := int(0.45 * MIX_RATE)
	var phase := 0.0
	for i in laenge:
		var zeit := float(i) / MIX_RATE
		phase += hz * (1.0 + 0.6 * exp(-zeit * 45.0)) / MIX_RATE
		var huelle := minf(1.0, zeit / 0.002) * exp(-zeit * abkling) * (1.0 - float(i) / laenge)
		out[(start + i) % n] += sin(TAU * phase) * amp * huelle


## Tropfen mit drei leiser werdenden Echos (Felswände).
static func _tropfen_mit_hall(out: PackedFloat32Array, start: int, hz: float, amp: float,
		abkling: float) -> void:
	_tropfen(out, start, hz, amp, abkling)
	_tropfen(out, start + int(0.11 * MIX_RATE), hz, amp * 0.4, abkling)
	_tropfen(out, start + int(0.23 * MIX_RATE), hz, amp * 0.2, abkling)
	_tropfen(out, start + int(0.37 * MIX_RATE), hz, amp * 0.1, abkling)


## Blase/Plätschern: kurzer Sinus, der um `steigung` nach oben gleitet und
## weich an- und abschwillt.
static func _blubb(out: PackedFloat32Array, start: int, hz: float, steigung: float, dauer: float,
		amp: float) -> void:
	var n := out.size()
	var laenge := int(dauer * MIX_RATE)
	var phase := 0.0
	for i in laenge:
		var t := float(i) / laenge
		phase += hz * lerpf(1.0, steigung, t) / MIX_RATE
		var huelle := sin(PI * t)
		out[(start + i) % n] += sin(TAU * phase) * amp * huelle * huelle


## Fertige Abtastwerte » 16-Bit-Mono-Schleife mit festem Pegel.
static func _als_schleife(samples: PackedFloat32Array) -> AudioStreamWAV:
	_pegeln(samples, PEGEL)
	var spitze := 0.0
	for v in samples:
		spitze = maxf(spitze, absf(v))
	var faktor := minf(1.0, SPITZE_MAX / maxf(spitze, 0.000001))
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(samples[i] * faktor * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples.size()
	return wav
