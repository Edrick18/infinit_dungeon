extends Node
## Autoload "Blende": weiche Szenenübergänge, zentral. Jeder Szenenwechsel des
## Spiels läuft über `Blende.zu(pfad, art)` bzw. `Blende.neu_laden(art)`.
##
## Der Wechsel selbst passiert SOFORT, genau wie SceneTree.change_scene_to_file:
## die alte Szene ist im selben Aufruf aus dem Baum, die neue steht am Ende des
## Bildes. Daran hängen Spielstand, Kampfstart und die Reihenfolge der
## Netz-Meldungen, deshalb verzögert die Blende nichts. Weich wird es nur fürs
## Auge: ein Standbild des letzten Bildes liegt über allem und dunkelt ab
## (Phase AUS), dann gibt der Schleier die neue Szene frei (Phase EIN).
##
## Zeit: Echtzeit über Time.get_ticks_usec, nicht über delta. Das Kampftempo
## (Engine.time_scale bis 3x) macht die Blende so weder kürzer noch länger.
## Solange die Blende deckt, erreichen Tasten und Maus die neue Szene nicht.
## Headless und in Selftests (Hauptschleife trägt ein Skript) gibt es keine
## Blende und keine Sperre: `sofort`.

enum Art {
	OHNE,   ## kein eigener Übergang; eine laufende Blende läuft weiter (Weichen)
	MENUE,  ## Menü-Bildschirme: kurz
	ORT,    ## Titel, Stadt, Dungeon, Ebenenwechsel, Kampfende: etwas länger
	KAMPF,  ## Kampfbeginn: Irisblende zur Bildmitte
}

enum Phase { RUHE, AUS, EIN }

## Dauer [aus, ein] in Sekunden Echtzeit.
const DAUER := {
	Art.MENUE: [0.12, 0.15],
	Art.ORT: [0.25, 0.25],
	Art.KAMPF: [0.22, 0.2],
}
## Einblenden beim Spielstart (nur Phase EIN, aus dem Dunkel).
const START_EIN := 0.35
## Ab diesem Anteil der Phase EIN ist die Szene klar zu sehen: Eingaben frei.
const SPERRE_BIS := 0.6
## Ein Bild zählt höchstens so viel: nach einem Laderuckler springt die Blende
## nicht ans Ende, sondern läuft sichtbar weiter.
const SCHRITT_MAX := 0.05
## Über allen Fenstern (Net-Anfragen 90, Fokus-Tafel 95).
const EBENE := 120
## Kampfbeginn: das Standbild rückt beim Schließen der Iris leicht heran.
const KAMPF_ZOOM := 0.08
const KAMPF_SCHLEIER := 0.35

const _SHADER := "shader_type canvas_item;
uniform vec4 farbe : source_color = vec4(0.07, 0.04, 0.03, 1.0);
uniform float deckung = 0.0;
uniform float iris = 0.0;
uniform float seiten = 1.78;
const float WEICH = 0.14;
void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(seiten, 1.0);
	float ecke = length(vec2(seiten, 1.0)) * 0.5;
	float radius = (1.0 - iris) * (ecke + WEICH);
	float ring = smoothstep(radius - WEICH, radius, length(p));
	COLOR = vec4(farbe.rgb, max(deckung, ring));
}"

## true = Wechsel ohne Blende und ohne Eingabesperre (Tests, headless).
var sofort := false
## Dev (layout_pruefung --blende): Fortschritt 0..1 über beide Phasen, an dem
## die Blende stehen bleibt (für Bilder mitten im Übergang); < 0 = läuft durch.
var halt_bei := -1.0

var _phase := Phase.RUHE
var _art := Art.MENUE
var _zeit := 0.0           ## Sekunden in der laufenden Phase
var _aus := 0.0            ## Dauer der Phase AUS dieser Blende
var _ein := 0.0            ## Dauer der Phase EIN dieser Blende
var _letzte_usec := 0
var _gesperrt := false
var _wartend := ""         ## zuletzt angeforderter Szenenpfad …
var _wartend_bild := -1    ## … und das Bild, in dem er angefordert wurde

var _ebene: CanvasLayer
var _bild: TextureRect     ## Standbild der alten Szene
var _schleier: ColorRect
var _material: ShaderMaterial


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # auch hinter pausierenden Hinweisen
	sofort = DisplayServer.get_name() == "headless" or get_tree().get_script() != null
	_ebene = CanvasLayer.new()
	_ebene.layer = EBENE
	_ebene.visible = false
	add_child(_ebene)
	_bild = TextureRect.new()
	_bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bild.stretch_mode = TextureRect.STRETCH_SCALE
	_bild.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bild.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bild.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ebene.add_child(_bild)
	var shader := Shader.new()
	shader.code = _SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter(&"farbe", Color(UiTheme.KERBE, 1.0))
	_schleier = ColorRect.new()
	_schleier.material = _material
	_schleier.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_schleier.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ebene.add_child(_schleier)
	set_process(false)
	_start_einblenden.call_deferred()


func _exit_tree() -> void:
	_sperre(false)


## Szene wechseln (wie SceneTree.change_scene_to_file, gleicher Rückgabewert).
## Derselbe Wunsch ein zweites Mal im selben Bild wird übergangen.
func zu(pfad: String, art: Art = Art.MENUE) -> Error:
	if _schon_unterwegs(pfad):
		return OK
	var fehler := get_tree().change_scene_to_file(pfad)
	if fehler == OK:
		_merken(pfad)
		_starten(art)
	return fehler


## Laufende Szene neu laden (Ebenenwechsel, Sprachwechsel).
func neu_laden(art: Art = Art.MENUE) -> Error:
	var szene := get_tree().current_scene
	if szene == null:
		# Schon unterwegs (zweiter Wunsch im selben Bild)? Sonst gibt es nichts zu laden.
		return OK if _wartend_bild == Engine.get_process_frames() else ERR_UNCONFIGURED
	var pfad := szene.scene_file_path
	var fehler := get_tree().reload_current_scene()
	if fehler == OK:
		_merken(pfad)
		_starten(art)
	return fehler


## Läuft gerade ein Übergang?
func laeuft() -> bool:
	return _phase != Phase.RUHE


## Hält die Blende Tasten und Maus gerade von der Szene fern?
func sperrt() -> bool:
	return _gesperrt


func phase() -> Phase:
	return _phase


## Sekunden, bis die neue Szene zu sehen ist (0 = jetzt): So lange warten
## Fenster mit ihrer Bewegung (Bewegung.auf).
func verdeckt_noch() -> float:
	if _phase != Phase.AUS:
		return 0.0
	return maxf(_aus - _zeit, 0.0) + _ein * 0.25


## Fortschritt 0..1 über beide Phasen (0 = alte Szene, 1 = neue Szene frei).
func fortschritt() -> float:
	match _phase:
		Phase.AUS:
			return 0.5 * _anteil(_aus)
		Phase.EIN:
			return 0.5 + 0.5 * _anteil(_ein)
	return 1.0


## Deckkraft des Schleiers für Phase und Anteil (0..1) — ohne Iris.
static func deckung(in_phase: Phase, anteil: float) -> float:
	var t := smoothstep(0.0, 1.0, clampf(anteil, 0.0, 1.0))
	match in_phase:
		Phase.AUS:
			return t
		Phase.EIN:
			return 1.0 - t
	return 0.0


func _schon_unterwegs(pfad: String) -> bool:
	return _wartend == pfad and _wartend_bild == Engine.get_process_frames() \
		and get_tree().current_scene == null


func _merken(pfad: String) -> void:
	_wartend = pfad
	_wartend_bild = Engine.get_process_frames()


func _starten(art: Art) -> void:
	if sofort or art == Art.OHNE:
		return
	if _phase == Phase.AUS:
		return  # das Standbild deckt noch: die laufende Blende trägt auch diesen Wechsel
	# Läuft gerade das Einblenden, enthält das neue Standbild den Schleier
	# schon: die neue Blende setzt dort an, ohne Sprung.
	var standbild := _standbild()
	_art = art
	_aus = float(DAUER[art][0])
	_ein = float(DAUER[art][1])
	_bild.texture = standbild
	_bild.visible = standbild != null
	_phase = Phase.AUS
	_zeit = 0.0
	_anlaufen()


## Spielstart: der Titelbildschirm kommt aus dem Dunkel. Nur beim echten
## Start (Hauptszene des Projekts), nicht bei Dev-Szenen.
func _start_einblenden() -> void:
	if sofort or _phase != Phase.RUHE:
		return
	var szene := get_tree().current_scene
	if szene == null or szene.scene_file_path != String(ProjectSettings.get_setting("application/run/main_scene", "")):
		return
	_art = Art.ORT
	_aus = 0.0
	_ein = START_EIN
	_bild.texture = null
	_bild.visible = false
	_phase = Phase.EIN
	_zeit = 0.0
	_anlaufen()


func _anlaufen() -> void:
	_letzte_usec = Time.get_ticks_usec()
	_ebene.visible = true
	_sperre(true)
	set_process(true)
	_zeichnen()


## Letztes fertiges Bild als Textur — null, wenn es keines gibt (headless,
## Fenster ohne Bild). Dann deckt der Schleier von Anfang an voll.
func _standbild() -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	var textur := get_viewport().get_texture()
	var bild := textur.get_image() if textur != null else null
	if bild == null or bild.is_empty():
		return null
	bild.convert(Image.FORMAT_RGB8)  # Alpha der 3D-Szene würde durchscheinen
	return ImageTexture.create_from_image(bild)


func _process(_delta: float) -> void:
	var jetzt := Time.get_ticks_usec()
	_zeit += minf((jetzt - _letzte_usec) / 1000000.0, SCHRITT_MAX)
	_letzte_usec = jetzt
	if halt_bei >= 0.0:
		_anhalten()
	if _phase == Phase.AUS and _zeit >= _aus:
		_zeit -= _aus
		_phase = Phase.EIN
		_bild.texture = null
		_bild.visible = false
	if _phase == Phase.EIN:
		if _gesperrt and _anteil(_ein) >= SPERRE_BIS:
			_sperre(false)
		if _zeit >= _ein:
			_beenden()
			return
	_zeichnen()


## Dev: an `halt_bei` stehen bleiben (Zeit zurückstellen statt weiterlaufen).
func _anhalten() -> void:
	var stelle := clampf(halt_bei, 0.0, 0.999)
	if stelle < 0.5 and _phase == Phase.AUS:
		_zeit = minf(_zeit, stelle * 2.0 * _aus)
	elif stelle >= 0.5 and _phase == Phase.EIN:
		_zeit = minf(_zeit, (stelle - 0.5) * 2.0 * _ein)


func _anteil(dauer: float) -> float:
	return 1.0 if dauer <= 0.0 else clampf(_zeit / dauer, 0.0, 1.0)


func _zeichnen() -> void:
	var flaeche := get_viewport().get_visible_rect().size
	_material.set_shader_parameter(&"seiten", flaeche.x / maxf(flaeche.y, 1.0))
	var iris := 0.0
	var schleier := 0.0
	var zoom := 1.0
	if _phase == Phase.AUS:
		var t := _anteil(_aus)
		if _bild.texture == null:
			schleier = 1.0
		elif _art == Art.KAMPF:
			iris = t * t
			schleier = KAMPF_SCHLEIER * t
			zoom = 1.0 + KAMPF_ZOOM * t * t
		else:
			schleier = deckung(Phase.AUS, t)
	elif _phase == Phase.EIN:
		schleier = deckung(Phase.EIN, _anteil(_ein))
	_material.set_shader_parameter(&"iris", iris)
	_material.set_shader_parameter(&"deckung", schleier)
	_bild.pivot_offset = flaeche * 0.5
	_bild.scale = Vector2(zoom, zoom)


func _beenden() -> void:
	_phase = Phase.RUHE
	_zeit = 0.0
	_bild.texture = null
	_ebene.visible = false
	_sperre(false)
	set_process(false)


## Eingaben des ganzen Fensters an- und abstellen: so erreicht kein Tasten-
## oder Mausereignis die neue Szene (auch nicht _input und Fenster darüber).
## Gehaltene Lauftasten wirken weiter, sie werden abgefragt, nicht gemeldet.
func _sperre(an: bool) -> void:
	if _gesperrt == an:
		return
	_gesperrt = an
	if is_inside_tree():
		get_tree().root.gui_disable_input = an
