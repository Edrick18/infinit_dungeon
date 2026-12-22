class_name StadtKulisse
extends MenueKulisse
## Begehbare Stadt (Paket 6a): derselbe schwebende Spielbrett-Stil wie das
## Lager-Diorama des Hauptmenüs (Sternen-Nebel, Glühwürmchen, Schleier,
## Vignette — alles aus MenueKulisse geerbt), nur größer: ein gepflasterter
## Platz mit Brunnen, drei erkennbar verschiedenen Gebäuden, dem Portal zu
## den Karten und einem Lagerfeuer. Der erste Held der Party läuft darauf; die Kamera folgt ihm
## schräg von vorn (Blick nach -Z: „W“ heißt nach oben im Bild).
##
## Nur Darstellung — Laufen, Kollision und Türen regelt StadtSzene über
## ORTE und held_pos. Anders als die Menü-Kulisse rendert die Stadt jedes
## Bild (sie wird gesteuert, nicht nur angeschaut).

## Orte am Platz: Mitte (x, z), Drehung um Y in Grad (die Front zeigt nach
## lokal +Z), halbe Grundfläche (x, z), ob sie den Weg versperren und die
## Höhe des Namensschilds über dem Boden.
const ORTE := {
	&"taverne": {"pos": Vector2(0.0, -4.6), "dreh": 0.0, "halb": Vector2(2.35, 1.65), "fest": true, "schild": 4.0},
	&"haendler": {"pos": Vector2(-4.6, -1.2), "dreh": 60.0, "halb": Vector2(2.3, 1.15), "fest": true, "schild": 3.5},
	&"schmiede": {"pos": Vector2(4.6, -1.2), "dreh": -60.0, "halb": Vector2(1.85, 1.5), "fest": true, "schild": 3.5},
	# Stadt als Hub (Stufe b, 2026-11-09): Portal zu den Karten im Westen,
	# Lagerfeuer (Werkstatt, Ausrüstung) im Südosten. Die Kamera schaut von
	# Süden auf den Helden: vor (südlich) einer Tür darf nichts Hohes stehen,
	# das Portal steht deshalb nordwestlich seiner Tür, schräg zur Kamera.
	&"portal": {"pos": Vector2(-6.0, 2.8), "dreh": 45.0, "halb": Vector2(1.25, 0.4), "fest": true, "schild": 3.8},
	&"lagerfeuer": {"pos": Vector2(3.6, 4.4), "dreh": -140.0, "halb": Vector2(1.35, 0.75), "fest": true, "schild": 1.5},
}
## Höhe einer Figur samt Hut (Mitspieler: samt Namensschild) — dort steht
## kein Gebäudeschild.
const FIGUR_HOEHE := 1.7
const MITSPIELER_HOEHE := 1.9

## Nach jeder Kamera-Nachführung (die Stadt setzt ihre Namensschilder).
signal kamera_bewegt
## Abstand des Türpunkts vor der Front.
const TUER_ABSTAND := 0.8
const BRUNNEN := Vector2(0.0, 1.4)
const BRUNNEN_RADIUS := 1.0
const PLATZ_RADIUS := 8.3
## Kamera und Blickpunkt relativ zum Anker: weit genug, dass die Häuser ganz
## im Bild stehen.
const STADT_KAMERA := Vector3(0.0, 10.1, 13.1)
const STADT_BLICK := Vector3(0.0, 0.8, 0.0)
## Der Anker liegt zwischen Platzmitte und Held: Die Stadt bleibt als Ganzes
## zu sehen, die Kamera geht nur ein Stück mit.
const STADT_MITTE := Vector2(0.0, -0.3)
const STADT_MITLAUF := 0.45
## Rand des Platzes (außerhalb der Laufwege): Laternen und Bäume, in Grad
## (0 = Osten, -90 = Norden), und welche Laternen eine Wimpelkette verbindet.
const LATERNEN := [-150.0, -112.0, -68.0, -30.0, 6.0, 166.0]
const WIMPEL := [[0, 1], [2, 3], [3, 4], [5, 0]]
const BAEUME := [-132.0, -48.0, -170.0, -9.0]
const SCHMUCK_RADIUS := 7.85

## Portal-Fläche: drei Spiralarme um einen hellen Kern, nie ganz weiß.
const WIRBEL_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 aussen : source_color = vec4(0.37, 0.23, 0.61, 1.0);
uniform vec4 innen : source_color = vec4(0.56, 0.37, 0.85, 1.0);
uniform vec4 funke : source_color = vec4(0.49, 1.0, 0.69, 1.0);

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.58, 2.3);
	float r = length(p * vec2(1.0, 0.72));
	float w = atan(p.y, p.x);
	float arm = sin(w * 3.0 + r * 11.0 - TIME * 2.0) * 0.5 + 0.5;
	float ring = sin(r * 21.0 - TIME * 3.2) * 0.5 + 0.5;
	float nah = 1.0 - smoothstep(0.15, 0.85, r);
	vec3 c = mix(aussen.rgb * 0.55, innen.rgb, smoothstep(0.35, 0.9, arm) * nah);
	c += funke.rgb * smoothstep(0.85, 1.0, ring * arm) * nah * 0.5;
	c = mix(c, mix(innen.rgb, vec3(1.0), 0.35), 1.0 - smoothstep(0.0, 0.2, r));
	ALBEDO = c;
}
"""

## Bodenposition des Helden (x, z) — setzt StadtSzene jedes Bild.
var held_pos := Vector2.ZERO
var _held: Node3D
var _letzte := Vector2.ZERO
var _hopser := 0.0
var _blick := Vector3.ZERO
## Co-op: Mitspieler auf dem Platz — Name » {"fig", "schild", "pos", "aus_key"}.
var _mitspieler: Dictionary = {}
var _welt_knoten: Node3D
## Bewohner an den Ständen: [Figur, Zeitversatz, Takt der Arbeit (0 = steht)].
var _bewohner: Array = []
## Schwebende Felsen um den Platz: [Knoten, Grundhöhe, Phase].
var _felsen: Array = []
static var _wirbel_shader: Shader
## Anzeige gleitet etwas schneller als der Held läuft (Netz ~12 Meldungen/s);
## weiter weg (Betreten/Teleport) springt sie.
const MITSPIELER_TEMPO := 3.6 * 1.3
const MITSPIELER_SPRUNG := 3.0


func _init() -> void:
	super(&"stadt", false)


## Türpunkt eines Ortes: mittig vor der Front.
static func tuer(id: StringName) -> Vector2:
	var o: Dictionary = ORTE[id]
	return (o["pos"] as Vector2) + front(id) * ((o["halb"] as Vector2).y + TUER_ABSTAND)


## Blickrichtung der Front (x, z).
static func front(id: StringName) -> Vector2:
	var winkel := deg_to_rad(float(ORTE[id]["dreh"]))
	return Vector2(sin(winkel), cos(winkel))


## Held sofort an eine Stelle setzen (Betreten der Stadt), Blick nach `blick`.
func springen(pos: Vector2, blick: Vector2) -> void:
	held_pos = pos
	_letzte = pos
	if _held != null:
		_held.position = Vector3(pos.x, 0.0, pos.y)
		_held.rotation.y = atan2(blick.x, blick.y)
	_kamera_folgen(1.0)


## Punkt in dieser Kulisse (Bildschirm) zu einem Weltpunkt — null, wenn er
## hinter der Kamera liegt.
func bild_punkt(welt: Vector3) -> Variant:
	if _kamera == null or not is_inside_tree() or _kamera.is_position_behind(welt) \
			or _vp.size.x <= 0 or _vp.size.y <= 0:
		return null
	return _kamera.unproject_position(welt) * (size / Vector2(_vp.size))


## Bildschirm-Rechtecke der Figuren: eigener Held und Mitspieler.
func figuren_rechtecke() -> Array[Rect2]:
	var figuren: Array = [[held_pos, FIGUR_HOEHE, 0.35]]
	for wer in _mitspieler:
		figuren.append([_mitspieler[wer]["pos"], MITSPIELER_HOEHE, 0.6])
	var rechtecke: Array[Rect2] = []
	for f in figuren:
		var p: Vector2 = f[0]
		var unten: Variant = bild_punkt(Vector3(p.x, 0.0, p.y))
		var oben: Variant = bild_punkt(Vector3(p.x, float(f[1]), p.y))
		if unten == null or oben == null:
			continue
		var hoehe: float = (unten as Vector2).y - (oben as Vector2).y
		var halb := hoehe * float(f[2])
		rechtecke.append(Rect2((oben as Vector2).x - halb, (oben as Vector2).y, halb * 2.0, hoehe))
	return rechtecke


## Bodenpunkt (x, z) unter einem Bildschirmpunkt — null, wenn der Strahl
## den Boden nicht trifft.
func boden_punkt(bildschirm: Vector2) -> Variant:
	if _kamera == null or not is_inside_tree():
		return null
	var start := _kamera.project_ray_origin(bildschirm)
	var richtung := _kamera.project_ray_normal(bildschirm)
	if richtung.y > -0.01:
		return null
	var t := -start.y / richtung.y
	var treffer := start + richtung * t
	return Vector2(treffer.x, treffer.z)


func _szene_bauen() -> void:
	var welt := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Stil3D.farbe("hoehle_tief").srgb_to_linear()
	Stil3D.umgebung(env, Stil3D.farbe("stern").lerp(Stil3D.farbe("lila"), 0.35), float(Daemmerung.STADT["ambient"]))
	Daemmerung.stadt_umgebung(env)
	welt.environment = env
	_vp.add_child(welt)
	_nebel()
	var mond := DirectionalLight3D.new()
	mond.rotation_degrees = Vector3(-50, 35, 0)
	mond.light_color = Stil3D.farbe("stern")
	mond.light_energy = float(Daemmerung.STADT["mond"])
	mond.shadow_enabled = true
	mond.directional_shadow_max_distance = 30.0
	_vp.add_child(mond)
	var aufheller := DirectionalLight3D.new()
	aufheller.rotation_degrees = Vector3(-25, 0, 0)
	aufheller.light_color = Stil3D.farbe("laterne")
	aufheller.light_energy = float(Daemmerung.STADT["aufheller"])
	_vp.add_child(aufheller)

	var w := Node3D.new()
	_vp.add_child(w)
	_platz(w)
	_brunnen(w)
	_taverne_haus(_ort_knoten(w, &"taverne"))
	_haendler_stand(_ort_knoten(w, &"haendler"))
	_schmiede_haus(_ort_knoten(w, &"schmiede"))
	_portal(_ort_knoten(w, &"portal"))
	_trophaeen(w)
	_lagerfeuer(_ort_knoten(w, &"lagerfeuer"))
	_schmuck(w)
	_umland(w)

	# Eigener Held: im Co-op der mitgebrachte (Gast), sonst der erste der Party.
	var eigener: Combatant = Net.mein_held() if Net.is_online() else null
	if eigener == null and not GameState.party.is_empty():
		eigener = GameState.party[0]
	_held = FigurenBau.held_aus(eigener) if eigener != null else FigurenBau.held()
	w.add_child(_held)
	_welt_knoten = w

	_kamera = Camera3D.new()
	_kamera.fov = 38.0
	_kamera.far = 260.0
	_vp.add_child(_kamera)
	springen(tuer(&"portal"), front(&"portal"))
	# Gesteuerte Szene: jedes Bild rendern statt gedrosselt.
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Knoten eines Ortes: an seiner Mitte, Front gedreht.
func _ort_knoten(w: Node3D, id: StringName) -> Node3D:
	var o: Dictionary = ORTE[id]
	var n := Node3D.new()
	n.name = String(id)
	var pos: Vector2 = o["pos"]
	n.position = Vector3(pos.x, 0.0, pos.y)
	n.rotation_degrees.y = float(o["dreh"])
	w.add_child(n)
	return n


## Flackerndes Punktlicht (ohne Schatten — die Esse hat den einzigen).
func _licht(eltern: Node3D, pos: Vector3, energie: float, reichweite: float) -> OmniLight3D:
	var licht := OmniLight3D.new()
	licht.light_color = Stil3D.farbe("laterne")
	licht.light_energy = energie
	licht.omni_range = reichweite
	licht.omni_attenuation = Stil3D.PUNKTLICHT_ABFALL
	licht.position = pos
	licht.set_meta("basis", energie)
	eltern.add_child(licht)
	_flackern.append(licht)
	return licht


## Runder Stadtplatz: Pflaster in Ringen wie die Lager-Insel, Poller am Rand,
## etwas Kleinkram außerhalb der Laufwege.
func _platz(w: Node3D) -> void:
	Stil3D.teil(w, Stil3D.zylinder(PLATZ_RADIUS, PLATZ_RADIUS - 0.4, 0.7), Stil3D.farbe("fuge"), Vector3(0, -0.42, 0))
	Stil3D.teil(w, Stil3D.zylinder(PLATZ_RADIUS - 0.5, 2.6, 3.2), Stil3D.farbe("hoehle_tief").lerp(
		Stil3D.farbe("stein_dunkel"), 0.4), Vector3(0, -2.35, 0), Vector3.ZERO, false)
	for ring in 9:
		var anzahl := 1 if ring == 0 else ring * 6
		for i in anzahl:
			var winkel := TAU * i / anzahl + ring * 0.37
			var r := ring * 0.95
			var hell := 0.82 + float((ring * 5 + i * 3) % 7) * 0.025
			Stil3D.teil(w, Stil3D.box(0.92, 0.14, 0.92), Stil3D.farbe("ruinen_boden") * hell * 0.9,
				Vector3(cos(winkel) * r, -0.07, sin(winkel) * r), Vector3(0, -rad_to_deg(winkel), 0), false)
	for i in 24:
		var winkel := TAU * i / 24.0
		Stil3D.teil(w, Stil3D.box(0.3, 0.5, 0.3), Stil3D.farbe("stein_dunkel"),
			Vector3(cos(winkel) * (PLATZ_RADIUS - 0.3), 0.25, sin(winkel) * (PLATZ_RADIUS - 0.3)),
			Vector3(0, -rad_to_deg(winkel), 0))
	_deko(w, [["pilz", Vector3(7.3, 0, 2.9)], ["fass", Vector3(-3.0, 0, -6.9)],
		["felsbrocken", Vector3(3.4, 0, -6.8)],
		["pilz", Vector3(-5.6, 0, 5.0)], ["fass", Vector3(5.8, 0, 4.6)]])


## Brunnen in der Platzmitte: Steinring mit Wasser, Holzgestell mit Dach.
func _brunnen(w: Node3D) -> void:
	var n := Node3D.new()
	n.position = Vector3(BRUNNEN.x, 0, BRUNNEN.y)
	w.add_child(n)
	Stil3D.teil(n, Stil3D.zylinder(0.95, 1.0, 0.6), Stil3D.farbe("stein"), Vector3(0, 0.3, 0))
	Stil3D.teil(n, Stil3D.zylinder(0.98, 0.98, 0.08), Stil3D.farbe("stein_hell"), Vector3(0, 0.62, 0))
	Stil3D.teil(n, Stil3D.zylinder(0.78, 0.78, 0.04), Stil3D.farbe("wasser"), Vector3(0, 0.55, 0),
		Vector3.ZERO, false, Stil3D.farbe("wasser") * 0.25)
	for x in [-0.8, 0.8]:
		Stil3D.teil(n, Stil3D.box(0.12, 1.5, 0.12), Stil3D.farbe("holz"), Vector3(x, 1.15, 0))
	Stil3D.teil(n, Stil3D.prisma(0.9, 0.45, 2.0), Stil3D.farbe("braun"), Vector3(0, 2.1, 0), Vector3(0, 90, 0))
	Stil3D.teil(n, Stil3D.zylinder(0.05, 0.05, 1.6), Stil3D.farbe("holz_hell"), Vector3(0, 1.6, 0), Vector3(0, 0, 90))
	Stil3D.teil(n, Stil3D.zylinder(0.13, 0.11, 0.2), Stil3D.farbe("holz_hell"), Vector3(0.25, 1.2, 0))
	Stil3D.teil(n, Stil3D.zylinder(0.14, 0.14, 0.03), Stil3D.farbe("eisen"), Vector3(0.25, 1.28, 0),
		Vector3.ZERO, false)


## Taverne: Fachwerkhaus mit rotem Satteldach, warm leuchtenden Fenstern,
## Krug-Schild über der Tür, Fackeln, Fässern und einer Bank.
func _taverne_haus(t: Node3D) -> void:
	var holz := Stil3D.farbe("holz")
	var balken := holz * 0.7
	var putz := Stil3D.farbe("weiss") * 0.84
	Stil3D.teil(t, Stil3D.box(4.8, 0.3, 3.4), Stil3D.farbe("stein_dunkel"), Vector3(0, 0.15, 0))
	Stil3D.teil(t, Stil3D.box(4.5, 1.8, 3.1), putz, Vector3(0, 1.2, 0))
	# Fachwerk der Front: Ständer, Riegel, Streben.
	for x in [-2.2, -0.62, 0.62, 2.2]:
		Stil3D.teil(t, Stil3D.box(0.14, 1.8, 0.08), balken, Vector3(x, 1.2, 1.57))
	for y in [0.36, 2.04]:
		Stil3D.teil(t, Stil3D.box(4.5, 0.14, 0.08), balken, Vector3(0, y, 1.58))
	for seite in [-1.0, 1.0]:
		Stil3D.teil(t, Stil3D.box(0.1, 1.15, 0.06), balken, Vector3(1.85 * seite, 1.2, 1.59), Vector3(0, 0, 38 * seite))
		Stil3D.teil(t, Stil3D.box(0.08, 1.8, 3.1), balken, Vector3(2.26 * seite, 1.2, 0))
	Stil3D.teil(t, Stil3D.prisma(3.7, 1.5, 5.1), Stil3D.farbe("umhang") * 0.75, Vector3(0, 2.86, 0), Vector3(0, 90, 0))
	Stil3D.teil(t, Stil3D.box(0.45, 1.1, 0.45), Stil3D.farbe("stein"), Vector3(1.4, 3.3, -0.6))
	# Tür, Fenster, Schild
	Stil3D.teil(t, Stil3D.box(0.9, 1.35, 0.06), holz * 0.55, Vector3(0, 0.98, 1.58))
	Stil3D.teil(t, Stil3D.kugel(0.04), Stil3D.farbe("messing"), Vector3(0.3, 0.95, 1.62))
	for x in [-1.42, 1.42]:
		Stil3D.teil(t, Stil3D.box(0.72, 0.56, 0.05), Stil3D.farbe("glut"), Vector3(x, 1.22, 1.57),
			Vector3.ZERO, false, Stil3D.farbe("flamme") * 0.9)
		Stil3D.teil(t, Stil3D.box(0.05, 0.56, 0.07), balken, Vector3(x, 1.22, 1.59), Vector3.ZERO, false)
		Stil3D.teil(t, Stil3D.box(0.72, 0.05, 0.07), balken, Vector3(x, 1.22, 1.59), Vector3.ZERO, false)
	Stil3D.teil(t, Stil3D.box(1.3, 0.42, 0.06), Stil3D.farbe("holz_hell"), Vector3(0, 2.3, 1.62))
	Stil3D.teil(t, Stil3D.zylinder(0.09, 0.08, 0.22), Stil3D.farbe("messing"), Vector3(-0.05, 2.3, 1.72))
	Stil3D.teil(t, Stil3D.box(0.05, 0.13, 0.04), Stil3D.farbe("messing"), Vector3(0.08, 2.3, 1.72), Vector3.ZERO, false)
	Stil3D.teil(t, Stil3D.zylinder(0.075, 0.075, 0.03), Stil3D.farbe("weiss"), Vector3(-0.05, 2.42, 1.72),
		Vector3.ZERO, false)
	for seite in [-1.0, 1.0]:
		var fackel := FigurenBau.fackel(true, true)
		t.add_child(fackel)
		fackel.position = Vector3(0.82 * seite, 1.55, 1.66)
		var licht: OmniLight3D = fackel.get_meta("licht")
		licht.light_energy = 0.6
		licht.set_meta("basis", 0.6)
		_flackern.append(licht)
	# Bank und Fässer vor dem Haus
	Stil3D.teil(t, Stil3D.box(1.2, 0.08, 0.34), Stil3D.farbe("holz_hell"), Vector3(1.55, 0.42, 1.95))
	for x in [1.05, 2.05]:
		Stil3D.teil(t, Stil3D.box(0.08, 0.4, 0.3), holz, Vector3(x, 0.2, 1.95))
	_deko(t, [["fass", Vector3(-1.75, 0, 1.95)], ["fass", Vector3(-2.15, 0, 1.75)], ["fass", Vector3(-1.95, 0.4, 1.85)]])


## Händler & Alchemist: offener Marktstand mit gestreifter Markise,
## Trankregal, Tresen mit Münzen, Truhe, Kisten und einem dampfenden Kessel.
func _haendler_stand(h: Node3D) -> void:
	var holz := Stil3D.farbe("holz")
	Stil3D.teil(h, Stil3D.box(3.3, 0.12, 2.3), holz * 0.8, Vector3(0, 0.06, 0))
	for x in [-1.5, 1.5]:
		Stil3D.teil(h, Stil3D.zylinder(0.07, 0.08, 2.0), holz, Vector3(x, 1.0, 1.0))
		Stil3D.teil(h, Stil3D.zylinder(0.07, 0.08, 2.5), holz, Vector3(x, 1.25, -1.0))
	for i in 6:
		var farbe: Color = Stil3D.farbe("umhang") if i % 2 == 0 else Stil3D.farbe("weiss") * 0.92
		Stil3D.teil(h, Stil3D.box(0.56, 0.06, 2.45), farbe, Vector3(-1.4 + i * 0.56, 2.28, 0.05), Vector3(11, 0, 0))
	for i in 6:
		Stil3D.teil(h, Stil3D.prisma(0.5, 0.2, 0.04), Stil3D.farbe("umhang") if i % 2 == 0 else Stil3D.farbe("weiss") * 0.92,
			Vector3(-1.4 + i * 0.56, 1.92, 1.27), Vector3(180, 0, 0), false)
	# Rückwand mit Trankregal (wie der Händlertresen im Menü)
	Stil3D.teil(h, Stil3D.box(3.0, 1.9, 0.12), holz * 0.75, Vector3(0, 1.05, -1.0))
	var farben := ["umhang", "schleim", "kristall", "lila", "moos", "gold", "pilz_rot"]
	for reihe in 2:
		var y := 0.95 + reihe * 0.6
		Stil3D.teil(h, Stil3D.box(3.0, 0.06, 0.35), holz, Vector3(0, y, -0.85))
		for i in 5:
			var f: Color = Stil3D.farbe(farben[(i + reihe * 3) % farben.size()])
			var p := Vector3(-1.1 + i * 0.55, y + 0.15, -0.82)
			Stil3D.teil(h, Stil3D.kugel(0.11, 0.2), f, p, Vector3.ZERO, true, f * 0.35)
			Stil3D.teil(h, Stil3D.zylinder(0.035, 0.045, 0.1), Stil3D.farbe("weiss") * 0.9, p + Vector3(0, 0.14, 0))
	# Tresen mit Münzstapeln
	Stil3D.teil(h, Stil3D.box(2.6, 0.82, 0.55), holz * 0.9, Vector3(0, 0.47, 0.72))
	Stil3D.teil(h, Stil3D.box(2.8, 0.08, 0.66), Stil3D.farbe("holz_hell"), Vector3(0, 0.92, 0.72))
	for i in 3:
		for hoehe in 3 - i:
			Stil3D.teil(h, Stil3D.zylinder(0.09, 0.09, 0.035), Stil3D.farbe("gold"),
				Vector3(-0.9 + i * 0.25, 0.98 + hoehe * 0.04, 0.75), Vector3.ZERO, false, Stil3D.farbe("gold") * 0.25)
	var truhe := FigurenBau.truhe(Stil3D.farbe("gold"))
	h.add_child(truhe)
	truhe.position = Vector3(1.85, 0, 0.55)
	truhe.rotation.y = -0.4
	Stil3D.teil(h, Stil3D.box(0.5, 0.5, 0.5), Stil3D.farbe("holz_hell"), Vector3(1.9, 0.25, -0.45), Vector3(0, 12, 0))
	_bewohner_setzen(h, Stil3D.farbe("moos"), {"bekannt": true, "ruestung": 0, "haar": 4, "element": "gift"},
		Vector3(-1.9, 0.0, 1.05), 25.0, 1.3, 0.0)
	# Alchemie-Kessel neben dem Stand
	Stil3D.teil(h, Stil3D.zylinder(0.34, 0.27, 0.42), Stil3D.farbe("eisen") * 0.6, Vector3(-1.95, 0.32, 0.5))
	Stil3D.teil(h, Stil3D.zylinder(0.3, 0.3, 0.04), Stil3D.farbe("schleim"), Vector3(-1.95, 0.52, 0.5),
		Vector3.ZERO, false, Stil3D.farbe("schleim") * 0.8)
	for winkel in [0.0, 2.1, 4.2]:
		Stil3D.teil(h, Stil3D.box(0.06, 0.14, 0.06), Stil3D.farbe("stein_dunkel"),
			Vector3(-1.95 + cos(winkel) * 0.22, 0.07, 0.5 + sin(winkel) * 0.22))
	var dampf := CPUParticles3D.new()
	dampf.amount = 14
	dampf.lifetime = 2.2
	dampf.mesh = Stil3D.kugel(0.05)
	dampf.material_override = Stil3D.material(Stil3D.farbe("schleim_hell"), -1, Stil3D.farbe("schleim") * 0.6)
	dampf.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dampf.emission_sphere_radius = 0.18
	dampf.direction = Vector3.UP
	dampf.spread = 12.0
	dampf.initial_velocity_min = 0.25
	dampf.initial_velocity_max = 0.45
	dampf.gravity = Vector3.ZERO
	dampf.scale_amount_min = 0.6
	dampf.scale_amount_max = 1.4
	dampf.position = Vector3(-1.95, 0.6, 0.5)
	h.add_child(dampf)
	# Laterne unter der Markise
	Stil3D.teil(h, Stil3D.kugel(0.1), Stil3D.farbe("glut"), Vector3(0, 1.85, 1.0), Vector3.ZERO, true,
		Stil3D.farbe("glut") * 1.5)
	_licht(h, Vector3(0, 1.7, 1.3), 1.1, 5.0)
	# Abholbare Belohnungen (Aufträge, Medaillen, Bestiarium): Zeichen über dem Stand.
	if GameState.abholbar_anzahl() > 0:
		var zeichen := Label3D.new()
		zeichen.name = "Abholbar"
		zeichen.text = "!"
		zeichen.font_size = 120
		zeichen.pixel_size = 0.006
		zeichen.outline_size = 24
		zeichen.modulate = Stil3D.farbe("gold")
		zeichen.outline_modulate = Stil3D.farbe("nacht")
		zeichen.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		zeichen.position = Vector3(0, 3.0, 0.2)
		h.add_child(zeichen)


## Schmiede: gedrungenes Steinhaus, vorn offen, Pultdach, rauchender
## Schornstein, glühende Esse innen, Amboss, Klingenständer und Banner.
func _schmiede_haus(s: Node3D) -> void:
	var stein := Stil3D.farbe("stein")
	var dunkel := Stil3D.farbe("stein_dunkel")
	Stil3D.teil(s, Stil3D.box(3.7, 0.2, 3.0), dunkel, Vector3(0, 0.1, 0))
	Stil3D.teil(s, Stil3D.box(3.6, 2.2, 0.35), stein, Vector3(0, 1.3, -1.3))
	for seite in [-1.0, 1.0]:
		Stil3D.teil(s, Stil3D.box(0.35, 2.2, 2.8), stein, Vector3(1.65 * seite, 1.3, -0.05))
		for stock in 3:
			Stil3D.teil(s, Stil3D.box(0.42, 0.32, 0.42), Stil3D.farbe("stein_hell"),
				Vector3(1.65 * seite, 0.45 + stock * 0.72, 1.2))
	Stil3D.teil(s, Stil3D.box(4.0, 0.16, 3.3), dunkel * 0.75, Vector3(0, 2.55, 0.05), Vector3(10, 0, 0))
	# Schornstein mit Rauch
	Stil3D.teil(s, Stil3D.zylinder(0.3, 0.38, 1.7), dunkel, Vector3(-1.1, 3.1, -1.1))
	var rauch := CPUParticles3D.new()
	rauch.amount = 16
	rauch.lifetime = 3.0
	rauch.mesh = Stil3D.kugel(0.12)
	rauch.material_override = Stil3D.material(Stil3D.farbe("stein_dunkel"))
	rauch.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	rauch.emission_sphere_radius = 0.15
	rauch.direction = Vector3.UP
	rauch.spread = 14.0
	rauch.initial_velocity_min = 0.35
	rauch.initial_velocity_max = 0.6
	rauch.gravity = Vector3(0.05, 0, 0)
	rauch.scale_amount_min = 0.7
	rauch.scale_amount_max = 1.8
	rauch.position = Vector3(-1.1, 4.0, -1.1)
	s.add_child(rauch)
	# Esse mit Glut (wie im Schmiede-Menü), Amboss davor
	Stil3D.teil(s, Stil3D.box(1.2, 0.85, 0.9), dunkel, Vector3(-0.75, 0.62, -0.65))
	Stil3D.teil(s, Stil3D.box(1.3, 0.1, 1.0), Stil3D.farbe("stein_hell"), Vector3(-0.75, 1.08, -0.65))
	Stil3D.teil(s, Stil3D.box(0.7, 0.32, 0.06), Stil3D.farbe("glut"), Vector3(-0.75, 0.6, -0.19),
		Vector3.ZERO, false, Stil3D.farbe("flamme") * 1.8)
	_feuer(s, Vector3(-0.75, 1.18, -0.65), 0.5, 2.0)
	var amboss := FigurenBau.deko("amboss")
	s.add_child(amboss)
	amboss.position = Vector3(0.45, 0.2, 0.45)
	amboss.rotation.y = 0.4
	_bewohner_setzen(s, Stil3D.farbe("holz"), {"bekannt": true, "waffe": "kriegshammer", "haar": 8},
		Vector3(-0.25, 0.2, 0.95), 105.0, 0.0, 1.9)
	# Klingenständer an der Rückwand
	Stil3D.teil(s, Stil3D.box(1.2, 0.08, 0.2), Stil3D.farbe("holz"), Vector3(0.75, 1.35, -1.0))
	for i in 3:
		var x := 0.35 + i * 0.4
		Stil3D.teil(s, Stil3D.box(0.08, 0.95, 0.03), Stil3D.farbe("eisen") * 1.25, Vector3(x, 1.0, -0.98), Vector3(0, 0, 6))
		Stil3D.teil(s, Stil3D.box(0.22, 0.05, 0.06), Stil3D.farbe("gold"), Vector3(x + 0.02, 1.5, -0.98))
	var banner := FigurenBau.banner(Stil3D.farbe("banner"))
	s.add_child(banner)
	banner.position = Vector3(1.65, 2.15, 1.43)
	_deko(s, [["fass", Vector3(-1.1, 0.2, 0.95)]])


## Portal (Westen): Steinbogen auf einem Sockel, darin eine leuchtende
## Fläche mit Wirbel, lila Licht und aufsteigenden Funken. Front = lokal +Z.
func _portal(p: Node3D) -> void:
	var stein := Stil3D.farbe("stein")
	Stil3D.teil(p, Stil3D.box(2.6, 0.2, 0.9), Stil3D.farbe("stein_dunkel"), Vector3(0, 0.1, 0))
	for x in [-1.0, 1.0]:
		Stil3D.teil(p, Stil3D.box(0.42, 2.6, 0.55), stein, Vector3(x, 1.4, 0))
		Stil3D.teil(p, Stil3D.box(0.55, 0.22, 0.65), Stil3D.farbe("stein_hell"), Vector3(x, 0.32, 0))
	Stil3D.teil(p, Stil3D.box(2.7, 0.45, 0.65), Stil3D.farbe("stein_hell"), Vector3(0, 2.9, 0))
	Stil3D.teil(p, Stil3D.kugel(0.2, -1.0, 12), Stil3D.farbe("kristall"), Vector3(0, 3.3, 0.05),
		Vector3.ZERO, false, Stil3D.farbe("kristall") * 1.4)
	var lila := Stil3D.farbe("lila")
	Stil3D.teil(p, Stil3D.box(1.58, 2.3, 0.06), Stil3D.farbe("lila_dunkel"), Vector3(0, 1.38, 0),
		Vector3.ZERO, false)
	_wirbel(p, Vector3(0, 1.38, 0.045))
	var licht := OmniLight3D.new()
	licht.light_color = lila
	licht.light_energy = 0.8
	licht.omni_range = 4.5
	licht.omni_attenuation = Stil3D.PUNKTLICHT_ABFALL
	licht.position = Vector3(0, 1.4, 0.8)
	licht.set_meta("basis", 0.8)
	p.add_child(licht)
	_flackern.append(licht)
	var funken := CPUParticles3D.new()
	funken.amount = 20
	funken.lifetime = 2.4
	funken.mesh = Stil3D.kugel(0.03, -1.0, 8)
	funken.material_override = Stil3D.material(Stil3D.farbe("seele"), -1, Stil3D.farbe("seele") * 2.0)
	funken.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	funken.emission_box_extents = Vector3(0.7, 1.0, 0.05)
	funken.direction = Vector3(0, 1, 0.4)
	funken.spread = 25.0
	funken.initial_velocity_min = 0.2
	funken.initial_velocity_max = 0.5
	funken.gravity = Vector3.ZERO
	funken.position = Vector3(0, 1.4, 0.1)
	p.add_child(funken)


func _wirbel(p: Node3D, pos: Vector3) -> void:
	if _wirbel_shader == null:
		_wirbel_shader = Shader.new()
		_wirbel_shader.code = WIRBEL_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _wirbel_shader
	mat.set_shader_parameter("aussen", Stil3D.farbe("lila_dunkel"))
	mat.set_shader_parameter("innen", Stil3D.farbe("lila"))
	mat.set_shader_parameter("funke", Stil3D.farbe("seele"))
	var flaeche := QuadMesh.new()
	flaeche.size = Vector2(1.58, 2.3)
	var mi := MeshInstance3D.new()
	mi.mesh = flaeche
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	p.add_child(mi)


# --- Trophäen der großen Bosse ---------------------------------------------------

## Schwebende Terrasse links vor dem Dungeon-Tor, außerhalb des Platzes und
## damit der Laufwege: Mitte (x, z), Drehung um Y in Grad (lokal +Z zeigt zur
## Kamera, wenn der Held am Tor steht) und halbe Grundfläche.
const TROPHAEEN_POS := Vector2(-8.68, 4.8)
const TROPHAEEN_DREH := 32.0
const TROPHAEEN_HALB := Vector2(1.55, 0.95)
## Zwei Reihen zu fünf Sockeln: Abstand nebeneinander, Lage der Reihen und
## Höhe der hinteren Stufe.
const TROPHAEEN_JE_REIHE := 5
const TROPHAEEN_ABSTAND := 0.62
const TROPHAEEN_REIHE_Z := [0.5, -0.45]
const TROPHAEEN_STUFE := 0.5
const SOCKEL_HOEHE := 0.36
## Zuletzt gebackene Terrasse: [Schlüssel, Körper, Hülle]. Die Stadt entsteht
## bei jedem Betreten neu, die Trophäen ändern sich selten.
static var _trophaeen_mesh: Array = []


## Zehn Sockel in der Reihenfolge der Ebenen; wer besiegt ist, dessen Zeichen
## steht darauf.
func _trophaeen(w: Node3D) -> void:
	var n := trophaeen_knoten(GameState.grosse_bosse)
	n.position = Vector3(TROPHAEEN_POS.x, 0.0, TROPHAEEN_POS.y)
	n.rotation_degrees.y = TROPHAEEN_DREH
	w.add_child(n)


## Terrasse mit den Trophäen als ein gebackenes Objekt (zwei Zeichenaufrufe).
## besiegt: Boss-IDs als Schlüssel (GameState.grosse_bosse).
static func trophaeen_knoten(besiegt: Dictionary) -> Node3D:
	var schluessel := ""
	for id in GrosseBosse.REIHE:
		schluessel += "1" if besiegt.has(id) else "0"
	if _trophaeen_mesh.is_empty() or String(_trophaeen_mesh[0]) != schluessel:
		var b := trophaeen_bausatz(besiegt)
		_trophaeen_mesh = [schluessel, b.mesh(), b.huelle()]
	return Bausatz.knoten_aus("Trophaeen", _trophaeen_mesh[1], _trophaeen_mesh[2])


static func trophaeen_bausatz(besiegt: Dictionary) -> Bausatz:
	var b := Bausatz.new()
	b.sparsam = true
	var stein := Stil3D.farbe("stein")
	var hell := Stil3D.farbe("stein_hell")
	var dunkel := Stil3D.farbe("stein_dunkel")
	var fuge := Stil3D.farbe("fuge")
	var fels := Stil3D.farbe("hoehle_tief").lerp(dunkel, 0.6)
	# Platte mit Fels darunter, hinten eine Stufe höher.
	b.teil(Stil3D.box(TROPHAEEN_HALB.x * 2.0, 0.24, TROPHAEEN_HALB.y * 2.0), dunkel, Vector3(0, -0.12, 0))
	b.teil(Stil3D.box(TROPHAEEN_HALB.x * 2.0 - 0.1, TROPHAEEN_STUFE, 0.88), stein, Vector3(0, TROPHAEEN_STUFE * 0.5, -0.47))
	b.teil(Stil3D.zylinder(0.8, 0.25, 1.1, 7), fels, Vector3(-0.62, -0.78, 0), Vector3(0, 12, 6))
	b.teil(Stil3D.zylinder(0.78, 0.2, 0.9, 7), fels, Vector3(0.66, -0.68, 0), Vector3(0, 40, -8))
	for i in GrosseBosse.REIHE.size():
		var id: StringName = GrosseBosse.REIHE[i]
		var hinten := i >= TROPHAEEN_JE_REIHE
		var ort := Vector3((i % TROPHAEEN_JE_REIHE - 2) * TROPHAEEN_ABSTAND, TROPHAEEN_STUFE if hinten else 0.0,
			float(TROPHAEEN_REIHE_Z[1 if hinten else 0]))
		b.teil(Stil3D.box(0.38, SOCKEL_HOEHE - 0.06, 0.38), stein, ort + Vector3(0, (SOCKEL_HOEHE - 0.06) * 0.5, 0))
		b.teil(Stil3D.box(0.46, 0.06, 0.46), hell, ort + Vector3(0, SOCKEL_HOEHE - 0.03, 0))
		if besiegt.has(id):
			b.teil(Stil3D.box(0.28, 0.12, 0.03), Stil3D.farbe(GrosseBosse.farbe(id)), ort + Vector3(0, 0.16, 0.2), Vector3.ZERO, false)
			_trophaee(b, id, ort + Vector3(0, SOCKEL_HOEHE, 0))
		else:
			b.teil(Stil3D.box(0.28, 0.02, 0.28), fuge, ort + Vector3(0, SOCKEL_HOEHE, 0), Vector3.ZERO, false)
	return b


## Zeichen eines großen Bosses auf seinem Sockel (o = Mitte der Oberseite),
## höchstens 0,7 hoch und 0,6 breit, Vorderseite +Z.
static func _trophaee(b: Bausatz, id: StringName, o: Vector3) -> void:
	var farbe := Stil3D.farbe(GrosseBosse.farbe(id))
	match id:
		&"ahnin":  # Kristallfächer
			for i in 5:
				var w := (i - 2) * 0.43
				var lang := 0.62 - absf(i - 2) * 0.1
				b.teil(Stil3D.kegel(0.075, lang, 6), farbe, o + Vector3(sin(w) * lang * 0.5, 0.02 + cos(w) * lang * 0.5, 0),
					Vector3(0, 0, -rad_to_deg(w)), true, 0.35)
			b.teil(Stil3D.kugel(0.12, 0.16, 8), Stil3D.farbe("stein_dunkel"), o + Vector3(0, 0.03, 0.03))
		&"koenig":  # gebrochene Krone auf einem Kissen, vorn fehlt ein Stück
			b.teil(Stil3D.box(0.42, 0.1, 0.42), Stil3D.farbe("umhang"), o + Vector3(0, 0.05, 0))
			for i in 8:
				if i == 1:
					continue
				var a := TAU * i / 8.0
				var zacke := 0.12 if i == 0 or i == 2 else 0.26
				var rand := Vector3(sin(a) * 0.2, 0.0, cos(a) * 0.2)
				b.teil(Stil3D.box(0.18, 0.15, 0.05), farbe, o + rand + Vector3(0, 0.18, 0), Vector3(0, rad_to_deg(a), 0))
				b.teil(Stil3D.kegel(0.07, zacke, 4), farbe, o + rand + Vector3(0, 0.24 + zacke * 0.5, 0), Vector3(0, rad_to_deg(a), 0))
			b.teil(Stil3D.kegel(0.06, 0.2, 4), farbe, o + Vector3(0.12, 0.05, 0.25), Vector3(0, 20, 80))
		&"schmied":  # Hammer, Schlagflächen glühen
			b.teil(Stil3D.zylinder(0.045, 0.05, 0.46, 8), Stil3D.farbe("holz"), o + Vector3(0, 0.23, 0))
			b.teil(Stil3D.box(0.4, 0.24, 0.24), Stil3D.farbe("eisen"), o + Vector3(0, 0.54, 0))
			for seite in [-1.0, 1.0]:
				b.teil(Stil3D.box(0.08, 0.28, 0.28), farbe, o + Vector3(0.23 * seite, 0.54, 0), Vector3.ZERO, true, 0.6)
		&"wurm":  # Zahnring
			var ring := TorusMesh.new()
			ring.inner_radius = 0.18
			ring.outer_radius = 0.29
			ring.rings = 16
			ring.ring_segments = 6
			b.teil(ring, farbe, o + Vector3(0, 0.32, 0), Vector3(90, 0, 0))
			b.teil(Stil3D.zylinder(0.21, 0.21, 0.04, 14), Stil3D.farbe("mund"), o + Vector3(0, 0.32, -0.02), Vector3(90, 0, 0), false)
			for i in 8:
				var a := TAU * i / 8.0
				b.teil(Stil3D.kegel(0.05, 0.15, 5), Stil3D.farbe("knochen"), o + Vector3(sin(a) * 0.15, 0.32 + cos(a) * 0.15, 0.04),
					Vector3(0, 0, 180.0 - rad_to_deg(a)))
		&"glocke":  # Glocke im Joch
			for seite in [-1.0, 1.0]:
				b.teil(Stil3D.box(0.06, 0.62, 0.1), Stil3D.farbe("holz"), o + Vector3(0.24 * seite, 0.31, 0))
			b.teil(Stil3D.box(0.6, 0.09, 0.13), Stil3D.farbe("holz"), o + Vector3(0, 0.63, 0))
			b.teil(Stil3D.kugel(0.11, -1.0, 10), farbe, o + Vector3(0, 0.46, 0))
			b.teil(Stil3D.zylinder(0.11, 0.17, 0.26, 12), farbe, o + Vector3(0, 0.33, 0))
			b.teil(Stil3D.zylinder(0.17, 0.21, 0.07, 12), farbe, o + Vector3(0, 0.17, 0))
			b.teil(Stil3D.kugel(0.055, -1.0, 8), Stil3D.farbe("messing_dunkel"), o + Vector3(0, 0.1, 0))
		&"wurzel":  # Wurzelarm mit gespreizten Fingern
			var rinde := Stil3D.farbe("braun")
			b.teil(Stil3D.zylinder(0.08, 0.15, 0.24, 8), rinde, o + Vector3(0, 0.12, 0))
			b.teil(Stil3D.zylinder(0.07, 0.08, 0.2, 8), rinde, o + Vector3(0.04, 0.31, 0), Vector3(0, 0, -20))
			for i in 4:
				var w := -0.85 + i * 0.6
				b.teil(Stil3D.kegel(0.045, 0.3, 6), rinde, o + Vector3(0.07 + sin(w) * 0.16, 0.39 + cos(w) * 0.16, 0),
					Vector3(0, 0, -rad_to_deg(w)))
			for fleck: Vector3 in [Vector3(-0.09, 0.07, 0.09), Vector3(0.1, 0.22, 0.05), Vector3(0.0, 0.38, 0.05)]:
				b.teil(Stil3D.kugel(0.08, 0.11, 8), farbe, o + fleck)
		&"zwillinge":  # Glut- und Eis-Splitter
			for seite in [-1.0, 1.0]:
				var splitter := farbe if seite < 0.0 else Stil3D.farbe("kristall")
				b.teil(Stil3D.kegel(0.12, 0.64, 5), splitter, o + Vector3(0.15 * seite, 0.32, 0), Vector3(0, 0, -9.0 * seite), true, 0.5)
				b.teil(Stil3D.kegel(0.07, 0.3, 5), splitter, o + Vector3(0.07 * seite, 0.15, 0.12), Vector3(14, 0, 10.0 * seite), true, 0.5)
		&"hirsch":  # Geweih, dazwischen eine Laterne
			var horn := Stil3D.farbe("knochen")
			b.teil(Stil3D.kugel(0.1, 0.14, 8), horn, o + Vector3(0, 0.05, 0))
			for seite in [-1.0, 1.0]:
				b.teil(Stil3D.zylinder(0.035, 0.045, 0.3, 6), horn, o + Vector3(0.14 * seite, 0.15, 0), Vector3(0, 0, -52.0 * seite))
				b.teil(Stil3D.kegel(0.038, 0.42, 6), horn, o + Vector3(0.26 * seite, 0.44, 0), Vector3(0, 0, 0))
				b.teil(Stil3D.kegel(0.03, 0.2, 5), horn, o + Vector3(0.2 * seite, 0.36, 0), Vector3(0, 0, 40.0 * seite))
			b.teil(Stil3D.box(0.15, 0.18, 0.15), farbe, o + Vector3(0, 0.3, 0), Vector3.ZERO, true, 0.8)
			b.teil(Stil3D.prisma(0.22, 0.1, 0.22), Stil3D.farbe("eisen"), o + Vector3(0, 0.44, 0))
			b.teil(Stil3D.zylinder(0.03, 0.03, 0.12, 6), Stil3D.farbe("eisen"), o + Vector3(0, 0.17, 0))
		&"weberin":  # Maske mit sechs Augen und Spinnenbeinen
			var bein := Stil3D.farbe("schatten")
			var maske := Stil3D.farbe("weiss")
			for seite in [-1.0, 1.0]:
				for i in 3:
					b.teil(Stil3D.kegel(0.035, 0.27, 5), bein, o + Vector3(0.2 * seite, 0.22 + i * 0.14, -0.04),
						Vector3(0, 0, (-110.0 + i * 32.0) * seite))
			b.teil(Stil3D.zylinder(0.2, 0.2, 0.1, 14), maske, o + Vector3(0, 0.42, 0), Vector3(90, 0, 0))
			b.teil(Stil3D.prisma(0.36, 0.36, 0.1), maske, o + Vector3(0, 0.2, 0), Vector3(0, 0, 180))
			for seite in [-1.0, 1.0]:
				b.teil(Stil3D.kugel(0.05, -1.0, 8), farbe, o + Vector3(0.08 * seite, 0.38, 0.05), Vector3.ZERO, false, 0.9)
				b.teil(Stil3D.kugel(0.032, -1.0, 6), farbe, o + Vector3(0.12 * seite, 0.48, 0.05), Vector3.ZERO, false, 0.9)
				b.teil(Stil3D.kugel(0.032, -1.0, 6), farbe, o + Vector3(0.04 * seite, 0.5, 0.05), Vector3.ZERO, false, 0.9)
		&"torwaechter":  # Torbogen mit Licht dahinter
			var stein := Stil3D.farbe("stein_hell")
			b.teil(Stil3D.box(0.3, 0.46, 0.04), farbe, o + Vector3(0, 0.25, 0), Vector3.ZERO, false, 0.8)
			for seite in [-1.0, 1.0]:
				b.teil(Stil3D.box(0.12, 0.38, 0.18), stein, o + Vector3(0.21 * seite, 0.19, 0))
			for i in 5:
				var a := (i - 2) * PI / 5.0
				b.teil(Stil3D.box(0.15, 0.12, 0.18), stein, o + Vector3(sin(a) * 0.21, 0.4 + cos(a) * 0.21, 0),
					Vector3(0, 0, -rad_to_deg(a)))


## Ein Bewohner an seinem Platz. Er steht auf gesperrter Fläche, der Held
## läuft nicht hindurch; takt > 0 = er schlägt in diesem Abstand zu.
func _bewohner_setzen(eltern: Node3D, farbe: Color, aus: Dictionary, pos: Vector3, dreh: float,
		versatz: float, takt: float) -> void:
	var fig := FigurenBau.held_mit(farbe, aus)
	eltern.add_child(fig)
	fig.position = pos
	fig.rotation_degrees.y = dreh
	_bewohner.append([fig, versatz, takt])


## Laternen, Wimpelketten und Bäume am Platzrand.
func _schmuck(w: Node3D) -> void:
	var holz := Stil3D.farbe("holz") * 0.7
	var spitzen: Array[Vector3] = []
	for grad: float in LATERNEN:
		var fuss := _rand_punkt(grad, SCHMUCK_RADIUS)
		Stil3D.teil(w, Stil3D.zylinder(0.07, 0.1, 2.1, 10), holz, fuss + Vector3(0, 1.05, 0))
		Stil3D.teil(w, Stil3D.box(0.26, 0.3, 0.26), Stil3D.farbe("glut"), fuss + Vector3(0, 2.25, 0),
			Vector3.ZERO, true, Stil3D.farbe("flamme") * 0.8)
		Stil3D.teil(w, Stil3D.prisma(0.4, 0.2, 0.4), holz, fuss + Vector3(0, 2.5, 0))
		spitzen.append(fuss + Vector3(0, 2.05, 0))
	var farben := ["umhang", "gold", "kristall", "moos"]
	for paar in WIMPEL:
		var von: Vector3 = spitzen[paar[0]]
		var bis: Vector3 = spitzen[paar[1]]
		var teile := maxi(4, int(von.distance_to(bis) / 0.45))
		var dreh := -rad_to_deg(atan2(bis.z - von.z, bis.x - von.x))
		for i in teile + 1:
			var t := float(i) / float(teile)
			var ort := von.lerp(bis, t) - Vector3(0, sin(PI * t) * 0.45, 0)
			Stil3D.teil(w, Stil3D.kugel(0.025, -1.0, 6), holz, ort, Vector3.ZERO, false)
			if i == 0 or i == teile:
				continue
			Stil3D.teil(w, Stil3D.prisma(0.24, 0.3, 0.03), Stil3D.farbe(farben[i % farben.size()]),
				ort - Vector3(0, 0.17, 0), Vector3(180, dreh, 0), false)
	var wald := BiomStil.fuer(Enums.Biome.FOREST)
	for i in BAEUME.size():
		var baum := BiomKulisse.krone("laubbaum" if i % 2 == 0 else "tanne", wald).knoten("Baum")
		w.add_child(baum)
		baum.position = _rand_punkt(BAEUME[i], SCHMUCK_RADIUS - 0.2)
		baum.rotation.y = float(i) * 1.9
		baum.scale = Vector3.ONE * (2.1 + 0.2 * float(i % 3))


static func _rand_punkt(grad: float, radius: float) -> Vector3:
	var a := deg_to_rad(grad)
	return Vector3(cos(a) * radius, 0.0, sin(a) * radius)


## Schwebende Felsen rund um den Platz, wie die Brocken unter dem Dungeon.
func _umland(w: Node3D) -> void:
	var wald := BiomStil.fuer(Enums.Biome.FOREST)
	var fels := Stil3D.farbe("hoehle_tief").lerp(Stil3D.farbe("stein"), 0.55)
	var gras := Stil3D.farbe("moos") * 0.55
	# [Grad, Abstand, Höhe, Breite]
	var stellen := [[-163.0, 12.5, -1.4, 2.6], [-128.0, 14.5, -0.2, 3.2], [-52.0, 14.0, 0.2, 2.8],
		[-17.0, 12.8, -1.8, 3.0], [14.0, 14.5, -2.6, 2.2], [172.0, 15.0, -2.8, 2.4]]
	for i in stellen.size():
		var d: Array = stellen[i]
		var knoten := Node3D.new()
		knoten.position = _rand_punkt(d[0], d[1]) + Vector3(0, d[2], 0)
		w.add_child(knoten)
		var umriss := TiefeKulisse.umriss(i + 3, 0.42)
		var breite: float = d[3]
		for teil: Array in [[TiefeKulisse.fels_mesh(i + 3, umriss), fels, Vector3(breite, breite * 0.8, breite)],
				[TiefeKulisse.platte_mesh(umriss), gras, Vector3(breite, 1.4, breite)]]:
			var mi := MeshInstance3D.new()
			mi.mesh = teil[0]
			mi.material_override = Stil3D.material(teil[1])
			mi.scale = teil[2]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			knoten.add_child(mi)
		var baum := BiomKulisse.krone("tanne" if i % 2 == 0 else "laubbaum", wald).knoten("Baum")
		knoten.add_child(baum)
		baum.position = Vector3(0.2, 0.15, -0.1)
		baum.scale = Vector3.ONE * (1.2 + 0.25 * float(i % 3))
		_felsen.append([knoten, float(d[2]), float(i) * 1.7])


## Lagerfeuer (Südosten): Steinring, Holzscheite, Feuer mit Funken, zwei
## Sitzstämme quer zum Feuer — wie das Lager-Diorama im Kleinen.
func _lagerfeuer(f: Node3D) -> void:
	for i in 8:
		var winkel := TAU * i / 8.0
		Stil3D.teil(f, Stil3D.kugel(0.16, 0.2, 12), Stil3D.farbe("stein_dunkel"),
			Vector3(cos(winkel) * 0.55, 0.07, sin(winkel) * 0.55))
	for i in 3:
		Stil3D.teil(f, Stil3D.zylinder(0.06, 0.07, 0.8), Stil3D.farbe("holz"),
			Vector3(0, 0.13, 0), Vector3(72, i * 60.0, 0))
	_feuer(f, Vector3(0, 0.4, 0), 1.0, 1.6)
	for winkel: float in SITZ_WINKEL:
		_sitzstamm(f, winkel)


## Lage der Sitzstämme ums Feuer (Grad, 0 = +x des Lagerfeuers).
const SITZ_WINKEL := [-20.0, 200.0]
const SITZ_ABSTAND := 1.12
const SITZ_RADIUS := 0.085
const SITZ_LAENGE := 0.8


## Ein Sitzstamm quer zum Feuer (tangential): Rinde, helle Schnittflächen
## mit Jahresring, ein Aststummel.
func _sitzstamm(f: Node3D, winkel: float) -> void:
	var a := deg_to_rad(winkel)
	var mitte := Vector3(cos(a) * SITZ_ABSTAND, SITZ_RADIUS, sin(a) * SITZ_ABSTAND)
	var stamm := Node3D.new()
	stamm.position = mitte
	stamm.rotation_degrees = Vector3(0, -winkel - 90.0, 0)  # Längsachse x = tangential
	f.add_child(stamm)
	var rinde := Stil3D.farbe("holz").darkened(0.3)
	Stil3D.teil(stamm, Stil3D.zylinder(SITZ_RADIUS, SITZ_RADIUS * 1.08, SITZ_LAENGE, 12), rinde,
		Vector3.ZERO, Vector3(0, 0, 90))
	for ende: float in [-1.0, 1.0]:
		var x := ende * (SITZ_LAENGE * 0.5 + 0.004)
		Stil3D.teil(stamm, Stil3D.zylinder(SITZ_RADIUS * 0.9, SITZ_RADIUS * 0.9, 0.01, 12),
			Stil3D.farbe("holz_hell"), Vector3(x, 0, 0), Vector3(0, 0, 90), false)
		Stil3D.teil(stamm, Stil3D.zylinder(SITZ_RADIUS * 0.4, SITZ_RADIUS * 0.4, 0.012, 10),
			Stil3D.farbe("holz"), Vector3(x, 0, 0), Vector3(0, 0, 90), false)
	Stil3D.teil(stamm, Stil3D.zylinder(0.02, 0.03, 0.12, 8), rinde,
		Vector3(0.15, SITZ_RADIUS + 0.03, 0.02), Vector3(25, 0, -20))


## Blickrichtung des eigenen Helden (Rad) — geht im Co-op mit der Position raus.
func blick() -> float:
	return _held.rotation.y if _held != null else 0.0


## Co-op: Mitspieler setzen. `ziele`: Name » {"pos": Vector2 (Welt x/z),
## "blick", "aus" (Ausrüstung), "tile", "text" (Schild)}. Neue Figuren
## entstehen mit Ausrüstung, Fehlende verschwinden; alle gleiten ans Ziel,
## drehen sich in Blickrichtung und laufen mit Gliederpuppe.
func mitspieler_setzen(ziele: Dictionary, delta: float) -> void:
	if _welt_knoten == null:
		return
	for wer in ziele:
		var z: Dictionary = ziele[wer]
		var aus: Dictionary = z.get("aus", {})
		var aus_key := JSON.stringify([aus, int(z.get("tile", -1))])
		var m: Dictionary = _mitspieler.get(wer, {})
		if m.is_empty() or m["aus_key"] != aus_key:
			if not m.is_empty():
				(m["fig"] as Node3D).queue_free()
				(m["schild"] as Node3D).queue_free()
			var farbe := FigurenBau.held_farbe_aus(int(z.get("tile", -1)), String(wer))
			var fig := FigurenBau.held_mit(farbe, aus)
			_welt_knoten.add_child(fig)
			var schild := Label3D.new()
			schild.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			schild.font_size = 40
			schild.pixel_size = 0.005
			schild.outline_size = 10
			schild.modulate = Color(0.75, 0.9, 1.0)
			schild.no_depth_test = true
			_welt_knoten.add_child(schild)
			var start: Vector2 = z.get("pos", Vector2.ZERO)
			m = {"fig": fig, "schild": schild, "pos": start, "aus_key": aus_key}
			_mitspieler[wer] = m
			fig.rotation.y = float(z.get("blick", 0.0))
		var fig_n: Node3D = m["fig"]
		var ziel: Vector2 = z.get("pos", m["pos"])
		var vorher: Vector2 = m["pos"]
		var jetzt := ziel if vorher.distance_to(ziel) > MITSPIELER_SPRUNG \
			else vorher.move_toward(ziel, MITSPIELER_TEMPO * delta)
		m["pos"] = jetzt
		var laeuft := jetzt.distance_to(vorher) > 0.0005
		fig_n.position = Vector3(jetzt.x, 0.0, jetzt.y)
		fig_n.rotation.y = lerp_angle(fig_n.rotation.y, float(z.get("blick", fig_n.rotation.y)), minf(1.0, delta * 14.0))
		if fig_n.has_meta("glieder"):
			var wurzel := Gliederpuppe.beleben(fig_n, _zeit, -1.0, -1.0, laeuft)
			fig_n.rotation.x = wurzel.x
			fig_n.rotation.z = wurzel.z
		var schild_n: Label3D = m["schild"]
		schild_n.text = String(z.get("text", wer))
		schild_n.position = fig_n.position + Vector3(0, 1.5, 0)
	for wer in _mitspieler.keys():
		if not ziele.has(wer):
			(_mitspieler[wer]["fig"] as Node3D).queue_free()
			(_mitspieler[wer]["schild"] as Node3D).queue_free()
			_mitspieler.erase(wer)


## Co-op: angezeigte Mitspieler (Name » aktuelle Anzeigeposition) — für Tests.
func mitspieler_positionen() -> Dictionary:
	var result := {}
	for wer in _mitspieler:
		result[wer] = _mitspieler[wer]["pos"]
	return result


func _kamera_folgen(gewicht: float) -> void:
	var anker := STADT_MITTE.lerp(held_pos, STADT_MITLAUF)
	var ziel := Vector3(anker.x, 0.0, anker.y)
	_blick = _blick.lerp(ziel, clampf(gewicht, 0.0, 1.0))
	var pos := _blick + STADT_KAMERA
	_kamera.transform = Transform3D(Basis.looking_at(_blick + STADT_BLICK - pos, Vector3.UP), pos)
	kamera_bewegt.emit()


func _process(delta: float) -> void:
	_zeit += delta
	if _held != null:
		var schritt := held_pos - _letzte
		var laeuft := schritt.length() > 0.0005
		if laeuft:
			_held.rotation.y = lerp_angle(_held.rotation.y, atan2(schritt.x, schritt.y), minf(1.0, delta * 14.0))
		var hopser_vorher := _hopser
		_hopser = WeltBau.naechster_hopser(_hopser, laeuft, delta)
		Atmo.schritt_takt(hopser_vorher, _hopser)
		_held.position = Vector3(held_pos.x, absf(sin(_hopser * PI)) * WeltBau.HOPSER_HOEHE, held_pos.y)
		if _held.has_meta("glieder"):  # Figuren 2.0: Gehen bzw. Idle der Glieder
			var wurzel := Gliederpuppe.beleben(_held, _zeit, -1.0, -1.0, laeuft)
			_held.rotation.x = wurzel.x
			_held.rotation.z = wurzel.z
		_letzte = held_pos
	for b in _bewohner:
		var fig: Node3D = b[0]
		if not fig.has_meta("glieder"):
			continue
		var t: float = _zeit + float(b[1])
		var schlag := -1.0
		if float(b[2]) > 0.0 and fmod(t, float(b[2])) < 0.9:
			schlag = fmod(t, float(b[2]))
		var wurzel := Gliederpuppe.beleben(fig, t, schlag, -1.0, false)
		fig.rotation.x = wurzel.x
		fig.rotation.z = wurzel.z
	for f in _felsen:
		(f[0] as Node3D).position.y = float(f[1]) + sin(_zeit * 0.5 + float(f[2])) * 0.14
	_kamera_folgen(delta * 6.0)
	for i in _flackern.size():
		var licht := _flackern[i]
		var basis: float = licht.get_meta("basis", 0.55)
		# In der Dämmerung leuchten Feuer, Fackeln und Laternen etwas kräftiger.
		licht.light_energy = basis * Stil3D.PUNKTLICHT_AUSGLEICH * float(Daemmerung.STADT["licht"]) \
			* (0.86 + 0.14 * sin(_zeit * 11.0 + i * 2.1) * sin(_zeit * 6.7 + i))
