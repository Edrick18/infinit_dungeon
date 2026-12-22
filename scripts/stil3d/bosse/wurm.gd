extends RefCounted
## Schlundwurm (Gelehrten-Boss, Ebene 60) und seine Arena, der Einsturztrichter.
##
## Nur der Vorderleib ragt aus dem Loch: ein dicker Hals mit Ringfalten, davor
## das Maul aus fünf aufgeklappten Lappen mit Zahnreihen, im Schlund glüht die
## Leitfarbe. Links und rechts tauchen zwei Leibschlaufen auf und wieder ab.
## Das Maul geht bewusst in die Breite (hohe Figuren deckelt die Kampfbühne).

const GROESSE := 1.0
const ANIM := "boss_wurm"

## Maulmitte, Neigung der Maulachse nach oben (Grad), Radius des Schlundrands.
const MAUL := Vector3(0.0, 0.8, 0.3)
const MAUL_HOCH := 24.0
const SCHLUND := 0.3

## Lappen: Glied, Winkel um die Maulachse (0 = rechts, 90 = oben), Länge,
## Breite, Öffnung (Grad gegen die Achse). Die seitlichen sind die längsten.
const LAPPEN := [
	["lappen_o", 90.0, 0.34, 0.23, 36.0],
	["lappen_r", 14.0, 0.54, 0.24, 46.0],
	["lappen_r", -52.0, 0.38, 0.2, 42.0],
	["lappen_l", 166.0, 0.54, 0.24, 46.0],
	["lappen_l", 232.0, 0.38, 0.2, 42.0],
]

const PROFIL := {
	"koerper": {"idle": [2, 2.5, 0.45, 0.0, 0], "geh": [2, 5.0, 1.0, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-12, 0, 0)], [0.3, Vector3(-12, 0, 0)], [0.42, Vector3(20, 0, 0)],
			[0.5, Vector3(20, 0, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-8, 0, 4)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-14, 0, 0)], [0.55, Vector3(-14, 0, 5)], [0.7, Vector3(-14, 0, -5)],
			[0.85, Vector3(-14, 0, 4)], [1.0, Vector3(6, 0, 0)], [1.3, Vector3.ZERO]]},
	"kopf": {"idle": [0, 3.0, 0.45, 1.2, 0], "geh": [0, 4.0, 1.0, 0.8, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-14, 0, 0)], [0.3, Vector3(-14, 0, 0)], [0.42, Vector3(12, 0, 0)],
			[0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-10, 6, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-20, 0, 0)], [0.55, Vector3(-20, 8, 0)], [0.7, Vector3(-20, -8, 0)],
			[0.85, Vector3(-20, 5, 0)], [1.0, Vector3(6, 0, 0)], [1.3, Vector3.ZERO]]},
	"lappen_o": {"idle": [0, 5.0, 0.45, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-16, 0, 0)], [0.36, Vector3(-16, 0, 0)], [0.44, Vector3(52, 0, 0)],
			[0.54, Vector3(52, 0, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(26, 0, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.2, Vector3(40, 0, 0)], [0.4, Vector3(-18, 0, 0)], [0.9, Vector3(-18, 0, 0)],
			[1.3, Vector3.ZERO]]},
	"lappen_l": {"idle": [1, 5.0, 0.45, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(0, -14, 0)], [0.36, Vector3(0, -14, 0)], [0.44, Vector3(0, 50, 0)],
			[0.54, Vector3(0, 50, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(0, 26, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.2, Vector3(0, 40, 0)], [0.4, Vector3(0, -16, 0)], [0.9, Vector3(0, -16, 0)],
			[1.3, Vector3.ZERO]]},
	"lappen_r": {"idle": [1, -5.0, 0.45, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(0, 14, 0)], [0.36, Vector3(0, 14, 0)], [0.44, Vector3(0, -50, 0)],
			[0.54, Vector3(0, -50, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(0, -26, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.2, Vector3(0, -40, 0)], [0.4, Vector3(0, 16, 0)], [0.9, Vector3(0, 16, 0)],
			[1.3, Vector3.ZERO]]},
	"hub": {"phase": [[0.0, Vector3.ZERO], [0.4, Vector3(0.0, -0.03, 0.08)], [0.9, Vector3(0.0, -0.03, 0.08)],
		[1.0, Vector3(0.0, 0.05, -0.06)], [1.3, Vector3.ZERO]]},
}

## Panzer-Pose: das Maul klappt zu, der Hals duckt sich.
const POSEN := {"panzer": {
	"koerper": [[0.0, Vector3.ZERO], [0.25, Vector3(8, 0, 0)], [0.95, Vector3(8, 0, 0)], [1.25, Vector3.ZERO]],
	"lappen_o": [[0.0, Vector3.ZERO], [0.25, Vector3(56, 0, 0)], [0.95, Vector3(56, 0, 0)], [1.25, Vector3.ZERO]],
	"lappen_l": [[0.0, Vector3.ZERO], [0.25, Vector3(0, 54, 0)], [0.95, Vector3(0, 54, 0)], [1.25, Vector3.ZERO]],
	"lappen_r": [[0.0, Vector3.ZERO], [0.25, Vector3(0, -54, 0)], [0.95, Vector3(0, -54, 0)], [1.25, Vector3.ZERO]],
	"hub": [[0.0, Vector3.ZERO], [0.25, Vector3(-0.02, 0.05, -0.08)], [0.95, Vector3(-0.02, 0.05, -0.08)],
		[1.25, Vector3.ZERO]]}}

## Einsturztrichter: aufgerissener, staubiger Boden, die Fugen glimmen in der
## Leitfarbe; Geröll und Bohrschutt, in jedem Biom gleich zu lesen.
const STIL := {
	"plus": {"risse": 0.6, "wand_zacken": 0.45, "streu_anteil": 0.1, "vignette_plus": 0.06},
	"misch": {"boden": ["braun", 0.34], "wand": ["braun", 0.22], "deckel": ["braun", 0.3], "fuge": ["bernstein", 0.75],
		"tief": ["schwarz", 0.4], "nebel": ["ui_bronze_tief", 0.55], "funke": ["bernstein", 0.7], "licht": ["laterne", 0.4],
		"laterne": ["bernstein", 0.4]},
	"mal": {"fackel_anteil": 0.7, "partikel_menge": 1.3},
	"setze": {"partikel": "staub"},
	"kronen": ["bruchkante", "bruchkante", "bruchkante"],
	"streu": ["truemmer", "felsgruppe", "truemmer", "felsgruppe"],
}


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	pu.meta("wippen", 0.008).meta("drehung", 14.0).meta("hat_krone", true)
	var leit: Color = k.get("leit", Stil3D.farbe("bernstein"))
	var haut := Stil3D.farbe("rosenquarz").lerp(Stil3D.farbe("braun"), 0.62)
	var falte := haut.darkened(0.42)
	var bauch := haut.lerp(Stil3D.farbe("knochen"), 0.4)
	var fleisch := Stil3D.farbe("mund").lerp(Stil3D.farbe("rosenquarz"), 0.3)
	var platte := Stil3D.farbe("leder").darkened(0.25)
	_loch(pu, haut, platte)
	# Vorderleib: steigt hinten aus dem Loch und beugt sich nach vorn über.
	var kg := Vector3(0, 0.05, -0.12)
	var kk := KreaturenBau.S.new(pu.glied("koerper", kg), kg)
	var punkte := [Vector3(0, 0.05, -0.12), Vector3(0, 0.27, -0.19), Vector3(0, 0.49, -0.17), Vector3(0, 0.69, -0.06)]
	var radien := [0.32, 0.31, 0.3, 0.3]
	for i in punkte.size():
		var pos: Vector3 = punkte[i]
		var rad: float = radien[i]
		var vor: Vector3 = punkte[mini(i + 1, punkte.size() - 1)]
		var zurueck: Vector3 = punkte[maxi(i - 1, 0)]
		var achse := (vor - zurueck).normalized()
		var vorn := Vector3.RIGHT.cross(achse).normalized()  # Bauchseite
		kk.tb(Stil3D.kugel(rad, rad * 1.35, 12), haut.darkened(0.08 * float(i % 2)), KreaturenBau._zu(achse), pos)
		kk.t(Stil3D.kugel(rad * 0.62, rad * 0.72, 8), bauch, pos + vorn * rad * 0.52, Vector3.ZERO, false)
		# Rückenplatte: flach anliegend, die Spitze steht nach hinten ab
		kk.tb(_gerade(Stil3D.kegel(0.1, 0.24, 6)), platte, KreaturenBau._zu(achse * 0.55 - vorn), pos - vorn * (rad + 0.03))
	# Kopf: Schlundwulst, dunkle Tiefe, Glut
	var hals := Vector3(0, 0.74, 0.0)
	var kp := KreaturenBau.S.new(pu.glied("kopf", hals, Vector3.ZERO, "koerper"), hals)
	var nach_vorn := _maul(0.0, 0.0, 1.0) - MAUL
	kp.tb(Stil3D.kugel(0.35, 0.5, 12), haut, KreaturenBau._zu(nach_vorn), _maul(0.0, 0.0, -0.18))
	kp.ring(SCHLUND + 0.03, 0.05, falte, MAUL, nach_vorn)
	kp.tb(Stil3D.kugel(SCHLUND, 0.1, 12), Stil3D.farbe("schwarz"), KreaturenBau._zu(nach_vorn), _maul(0.0, 0.0, 0.03),
		false)
	kp.t(Stil3D.kugel(0.1, 0.14, 10), leit, _maul(0.0, 0.0, 0.07), Vector3.ZERO, false, 0.9)
	for i in 9:  # innerer Zahnring
		var w := 40.0 * float(i) + 10.0
		var d := _maul(w, 1.0, 0.0) - MAUL
		kp.tb(_gerade(Stil3D.kegel(0.036, 0.16, 5)), Stil3D.farbe("knochen"), KreaturenBau._zu(nach_vorn * 0.35 - d),
			_maul(w, SCHLUND - 0.09, 0.1), false)
	# Augen oben neben dem oberen Lappen, frech zusammengekniffen
	for s: float in [-1.0, 1.0]:
		var ap := _maul(90.0 - 40.0 * s, SCHLUND + 0.23, -0.04)
		kp.strebe(_maul(90.0 - 40.0 * s, 0.22, -0.16), ap - nach_vorn * 0.07, 0.12, 0.1, haut.darkened(0.12), false)
		kp.t(Stil3D.kugel(0.12, -1.0, 8), haut.darkened(0.12), ap - nach_vorn * 0.06)
		kp.auge(ap + nach_vorn * 0.02, 0.09, {"iris": leit, "iris_leuchten": 0.8, "iris_r": 0.78, "pupille": "schlitz",
			"weiss": Stil3D.farbe("schwarz"), "blick": nach_vorn, "seite": s})
		kp.fasen(Vector3(0.2, 0.055, 0.1), haut.darkened(0.3), ap + nach_vorn * 0.05 + Vector3(0, 0.07, 0),
			Vector3(-MAUL_HOCH, 0, 22.0 * s), true, 0.0, 0.02)
	# Lappen
	var glieder := {}
	for l: Array in LAPPEN:
		var glied_name := String(l[0])
		if not glieder.has(glied_name):
			var mitte := 90.0 if glied_name == "lappen_o" else (-16.0 if glied_name == "lappen_r" else 196.0)
			var g := _maul(mitte, SCHLUND, 0.0)
			glieder[glied_name] = KreaturenBau.S.new(pu.glied(glied_name, g, Vector3.ZERO, "kopf"), g)
		_lappen(glieder[glied_name], l, haut, fleisch, leit)
	pu.meta("anker_kopf", _maul(90.0, 0.52, 0.1) - hals).meta("anker_kopf_glied", "kopf")
	pu.meta("anker_ruecken", Vector3(0, 0.55, -0.5)).meta("brust_y", 0.3).meta("ring_faktor", 1.3)


## Punkt im Maul: Winkel um die Maulachse, Abstand von ihr, Weg nach vorn.
static func _maul(winkel: float, radial: float, vor: float) -> Vector3:
	var w := deg_to_rad(winkel)
	var h := deg_to_rad(MAUL_HOCH)
	var hoch := Vector3(0, cos(h), -sin(h))
	return MAUL + (Vector3.RIGHT * cos(w) + hoch * sin(w)) * radial + Vector3(0, sin(h), cos(h)) * vor


## Ein Lappen aus drei flachen Gliedern, die sich nach außen wölben: außen
## Haut, innen rotes Fleisch mit zwei Zahnreihen, vorn eine Hornklaue.
static func _lappen(s: KreaturenBau.S, l: Array, haut: Color, fleisch: Color, leit: Color) -> void:
	var winkel := float(l[1])
	var laenge := float(l[2])
	var breite := float(l[3])
	var d := _maul(winkel, 1.0, 0.0) - MAUL
	var achse := _maul(0.0, 0.0, 1.0) - MAUL
	var quer := achse.cross(d).normalized()
	var p := _maul(winkel, SCHLUND, 0.0)
	var knochen := Stil3D.farbe("knochen")
	for i in 3:
		var offen := deg_to_rad(float(l[4]) + 17.0 * float(i))
		var weg := d * sin(offen) + achse * cos(offen)
		var innen := achse * sin(offen) - d * cos(offen)
		var r := breite * (1.0 - 0.21 * float(i))
		var c := p + weg * laenge * 0.16
		var lage := Basis(quer * 1.2, innen, quer.cross(innen))  # breiter als lang
		s.tb(Stil3D.kugel(r, 0.14, 9 if i < 2 else 8), haut.darkened(0.08 * float(i % 2)), lage, c)
		s.tb(Stil3D.kugel(r * 0.8, 0.09, 8), fleisch.lerp(haut, 0.18 * float(i)), lage, c + innen * 0.042, false)
		for seite: float in [-1.0, 1.0]:
			s.tb(_gerade(Stil3D.kegel(0.034, 0.17 - 0.02 * float(i), 5)), knochen,
				KreaturenBau._zu(innen - quer * seite * 0.5 - weg * 0.2), c + quer * seite * r * 0.92 + innen * 0.07, false)
		p += weg * laenge * 0.36
		if i == 2:
			s.tb(Stil3D.kugel(0.04, 0.04, 6), leit, lage, c + innen * 0.09, false, 0.85)
			s.tb(_gerade(Stil3D.kegel(0.06, 0.22, 8)), knochen, KreaturenBau._zu(weg + innen * 0.9), p + weg * 0.02)


## Schollenring um das Loch und die zwei Leibschlaufen.
static func _loch(pu: Gliederpuppe, haut: Color, platte: Color) -> void:
	var r := KreaturenBau.S.new(pu.rumpf)
	var erde := Stil3D.farbe("braun") * 0.7
	for i in 9:
		var w := TAU * float(i) / 9.0
		r.fasen(Vector3(0.27, 0.12 + 0.06 * float(i % 2), 0.2), erde * (1.0 + 0.12 * float(i % 3)),
			Vector3(sin(w) * 0.44, 0.045, -0.1 + cos(w) * 0.42), Vector3(-14, rad_to_deg(w), 9.0 - 6.0 * float(i % 3)))
	r.t(Stil3D.kugel(0.38, 0.1, 12), Stil3D.farbe("schwarz"), Vector3(0, 0.02, -0.1), Vector3.ZERO, false)
	for s: float in [-1.0, 1.0]:
		var hoch := 0.42 if s < 0.0 else 0.33
		var tiefe := -0.3 if s < 0.0 else 0.02
		for i in 6:
			var w := deg_to_rad(12.0 + 31.0 * float(i))
			var pos := Vector3((0.73 - cos(w) * 0.25) * s, sin(w) * hoch - 0.05, tiefe + 0.024 * float(i))
			var achse := Vector3(sin(w) * 0.25 * s, cos(w) * hoch, 0.04).normalized()
			r.tb(Stil3D.kugel(0.135, 0.25, 8), haut.darkened(0.09 * float(i % 2)), KreaturenBau._zu(achse), pos)
			if i == 2:
				r.t(_gerade(Stil3D.kegel(0.055, 0.14, 6)), platte, pos + Vector3(0.03 * s, 0.17, 0), Vector3(0, 0, -4.0 * s))
		for v: Vector3 in [Vector3(0.5, 0.03, 0.16), Vector3(0.78, 0.03, 0.2), Vector3(0.95, 0.03, 0.12),
				Vector3(0.93, 0.02, -0.12)]:
			r.fasen(Vector3(0.2, 0.1, 0.15), erde * (0.95 + 0.3 * absf(v.z)), Vector3(v.x * s, v.y, tiefe + v.z),
				Vector3(-12, 60.0 * v.x * s, 6))


## Zylinder und Kegel ohne Zwischenring: die Mantelfläche ist gerade, das
## spart ein Drittel der Dreiecke, zu sehen ist nichts.
static func _gerade(m: CylinderMesh) -> CylinderMesh:
	m.rings = 0
	return m


# --- Mittelstück -------------------------------------------------------------------

## Bohrlöcher im Trichterwall: Mitte, Halbmesser, Drehung zur Seite, Neigung
## der Öffnung nach oben (Grad).
const BOHRLOECHER := [
	[Vector3(0.15, 1.52, -0.2), 0.86, 0.0, 24.0],
	[Vector3(-2.0, 0.95, 0.0), 0.6, 14.0, 28.0],
	[Vector3(2.1, 1.02, -0.05), 0.64, -14.0, 26.0],
]

## Hochgekippte Bodenplatten: Fuß, Maße (breit, hoch, dick), Neigung, Drehung,
## Rolle (Grad). Neigung > 0 = Oberkante nach vorn.
const PLATTEN := [
	[Vector3(-1.05, 0.7, -1.0), Vector3(1.3, 2.2, 0.28), -16.0, 10.0, 15.0],
	[Vector3(1.25, 0.8, -1.05), Vector3(1.2, 2.75, 0.28), -12.0, -8.0, -8.0],
	[Vector3(0.05, 1.1, -1.35), Vector3(1.25, 2.0, 0.28), -16.0, 0.0, -5.0],
	[Vector3(-2.15, 0.15, -0.85), Vector3(1.1, 2.3, 0.26), -20.0, 24.0, 15.0],
	[Vector3(2.35, 0.2, -0.9), Vector3(1.0, 1.75, 0.26), -20.0, -24.0, -19.0],
	[Vector3(-2.75, -0.1, 0.75), Vector3(0.9, 0.95, 0.24), -34.0, 40.0, 10.0],
	[Vector3(2.7, -0.1, 0.8), Vector3(0.95, 0.75, 0.24), -38.0, -40.0, -12.0],
]


## Trichterwall hinter dem Kreis: ein Erdwall mit drei Bohrlöchern, aus denen
## es glimmt, davor und darüber die hochgekippten Bodenplatten der Karte.
static func mittelstueck(stil: Dictionary) -> Bausatz:
	var b := Bausatz.new()
	var leit := _stilfarbe(stil, "leit", "bernstein")
	var boden := _stilfarbe(stil, "boden", "stein")
	var wand := _stilfarbe(stil, "wand", "stein_dunkel")
	var erde := (Stil3D.farbe("braun") * 0.62).lerp(wand, 0.3)
	# Erdwall: drei flachgedrückte Hügel (Halbkugeln: unten nichts, was im
	# Dungeon aus dem Podest ragt)
	var huegel := BiomKulisse._kugel(1.0, 1.0, 14)
	huegel.is_hemisphere = true
	for h: Array in [[Vector3(0.1, 0, -0.95), Vector3(2.2, 2.35, 1.1)], [Vector3(-2.0, 0, -0.55), Vector3(1.25, 1.5, 0.95)],
			[Vector3(2.1, 0, -0.6), Vector3(1.2, 1.65, 0.95)]]:
		b.teil_t(huegel, erde, Transform3D(Basis.from_scale(h[1] as Vector3), h[0] as Vector3))
	for i in BOHRLOECHER.size():
		_bohrloch(b, BOHRLOECHER[i], erde, leit, i)
	for i in PLATTEN.size():
		var p: Array = PLATTEN[i]
		var masse: Vector3 = p[1]
		var lage := Basis.from_euler(Vector3(float(p[2]), float(p[3]), float(p[4])) * Gliederpuppe.GRAD)
		var fuss: Vector3 = p[0]
		var farbe := boden.darkened(0.08 * float(i % 3))
		# Unten ganz, oben schräg abgebrochen: ein schmaler Rest steht noch
		var seite := -1.0 if i % 2 == 0 else 1.0
		b.fasenbox(Vector3(masse.x, masse.y * 0.72, masse.z), 0.07, farbe,
			Transform3D(lage, fuss + lage * Vector3(0, masse.y * 0.36, 0)))
		b.fasenbox(Vector3(masse.x * 0.56, masse.y * 0.5, masse.z * 0.92), 0.07, farbe,
			Transform3D(lage * Basis(Vector3.BACK, 0.14 * seite), fuss + lage * Vector3(masse.x * 0.19 * seite, masse.y * 0.72, 0)))
		# Fugen der alten Pflasterung, bei jeder dritten glimmt es nach
		var glimmt := i % 3 == 0
		var fuge := leit if glimmt else Stil3D.farbe("fuge")
		for q: Array in [[Vector3(masse.x * 0.92, 0.05, 0.02), Vector3(0, masse.y * 0.42, masse.z * 0.5)],
				[Vector3(0.05, masse.y * 0.27, 0.02), Vector3(-masse.x * 0.14 * seite, masse.y * 0.56, masse.z * 0.5)]]:
			var strich: Vector3 = q[0]
			b.teil_t(Stil3D.box(strich.x, strich.y, strich.z), fuge, Transform3D(lage, fuss + lage * (q[1] as Vector3)), false,
				0.45 if glimmt else 0.0)
	# Bruchstücke am Fuß des Walls
	for i in 9:
		var x := -3.0 + 0.75 * float(i)
		var g := 0.24 + 0.09 * float((i * 5) % 4)
		var liegt := Basis.from_euler(Vector3(12.0 * float(i % 3), 47.0 * float(i), 9.0) * Gliederpuppe.GRAD)
		b.fasenbox(Vector3(g * 1.5, g, g * 1.2), 0.05, (boden if i % 2 == 0 else erde).darkened(0.12),
			Transform3D(liegt, Vector3(x, g * 0.35, 0.95 - 0.045 * x * x + 0.12 * float(i % 2))))
	return b


## Ein Bohrloch: Kranz aus Schollen, dunkle Röhre, tief drin ein Glimmen.
static func _bohrloch(b: Bausatz, loch: Array, erde: Color, leit: Color, nr: int) -> void:
	var r := float(loch[1])
	var lage := Transform3D(Basis.from_euler(Vector3(-float(loch[3]), float(loch[2]), 0) * Gliederpuppe.GRAD),
		loch[0] as Vector3)
	var flach := Basis(Vector3.RIGHT, PI * 0.5)  # +Y des Grundkörpers zeigt aus dem Loch
	b.teil_t(_gerade(BiomKulisse._zyl(r * 1.04, r * 1.3, 0.5, 14)), erde.darkened(0.2),
		lage * Transform3D(flach, Vector3(0, 0, -0.1)))
	# Glutsichel am unteren Rand: Scheibe in der Leitfarbe, die Tiefe liegt darüber
	var schwarz := Stil3D.farbe("schwarz")
	for q: Array in [[1.0, 0.0, 0.16, schwarz, 0.0], [0.8, -0.12, 0.17, leit.lerp(Stil3D.farbe("ui_bronze_tief"), 0.55), 0.3],
			[0.72, -0.02, 0.18, schwarz, 0.0]]:
		b.teil_t(_gerade(BiomKulisse._zyl(r * float(q[0]), r * float(q[0]), 0.04, 14)), q[3], lage * Transform3D(flach,
			Vector3(0, r * float(q[1]), float(q[2]))), false, float(q[4]))
	var n := 11 if r > 0.8 else 9
	for i in n:
		var w := TAU * (float(i) + 0.3 * float(nr)) / float(n)
		var dick := r * (0.34 + 0.08 * float((i * 3 + nr) % 4))
		b.fasenbox(Vector3(r * 0.52, dick, 0.42), 0.06, erde * (1.0 + 0.13 * float((i + nr) % 3)), lage * Transform3D(
			Basis(Vector3.BACK, w + 0.12 * float(i % 2)), Vector3(-sin(w), cos(w), 0) * r * 1.08 + Vector3(0, 0, 0.12)))


## Farbe aus dem Arena-Stil; fehlt sie, die Palettenfarbe.
static func _stilfarbe(stil: Dictionary, schluessel: String, ersatz: String) -> Color:
	var f: Variant = stil.get(schluessel)
	return f if f is Color else Stil3D.farbe(ersatz)
