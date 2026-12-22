extends RefCounted
## Der Laternenhirsch (großer Boss, Ebene 120): hoher, schlanker Hirsch mit
## Knochenmaske; das Geweih ist doppelt so breit wie der Körper, an seinen
## Enden hängen leuchtende Laternen. Arena: Steinkreis im Mondlicht, der
## einzige helle, kühle Bosskampf.
##
## Silhouette: weite Geweihschale mit vier Lichtern über einem schmalen
## Körper. Glieder: koerper > kopf > laterne_l, laterne_r; dazu schwanz.

const GROESSE := 1.12
const ANIM := "boss_hirsch"

## Angriff: Geweih senken und stoßen; Phase: aufbäumen. Die Laternen pendeln
## gegen die Kopfneigung, damit sie ungefähr senkrecht hängen.
const PROFIL := {
	"koerper": {"idle": [0, 1.2, 0.5, 0.0, 0], "geh": [0, 2.5, 1.6, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.16, Vector3(-7, 0, 0)], [0.3, Vector3(7, 0, 0)], [0.42, Vector3(7, 0, 0)],
			[0.65, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(-4, 0, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-13, 0, 0)], [0.7, Vector3(-13, 0, 0)], [0.84, Vector3(4, 0, 0)],
			[1.3, Vector3.ZERO]]},
	"kopf": {"idle": [1, 5.0, 0.18, 0.0, 0], "geh": [0, 4.0, 1.6, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.16, Vector3(-9, 0, 0)], [0.3, Vector3(36, 0, 0)], [0.42, Vector3(36, 0, 0)],
			[0.65, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(0, 12, 0)], [0.18, Vector3(0, -7, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-14, 0, 0)], [0.7, Vector3(-14, 0, 0)], [0.84, Vector3(12, 0, 0)],
			[1.3, Vector3.ZERO]]},
	"laterne_l": {"idle": [2, 5.0, 0.42, 0.0, 0], "geh": [0, 9.0, 1.6, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.16, Vector3(16, 0, 0)], [0.32, Vector3(-52, 0, 0)], [0.46, Vector3(-34, 0, 0)],
			[0.62, Vector3(14, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.1, Vector3(8, 0, 20)], [0.26, Vector3(-5, 0, -12)], [0.5, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(27, 0, 0)], [0.7, Vector3(27, 0, 0)], [0.88, Vector3(-24, 0, 0)],
			[1.1, Vector3(8, 0, 0)], [1.4, Vector3.ZERO]]},
	"laterne_r": {"idle": [2, 5.0, 0.38, 1.3, 0], "geh": [0, 9.0, 1.6, 0.6, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.16, Vector3(16, 0, 0)], [0.32, Vector3(-52, 0, 0)], [0.46, Vector3(-34, 0, 0)],
			[0.62, Vector3(14, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.1, Vector3(8, 0, 14)], [0.26, Vector3(-5, 0, -16)], [0.5, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(27, 0, 0)], [0.7, Vector3(27, 0, 0)], [0.88, Vector3(-24, 0, 0)],
			[1.1, Vector3(8, 0, 0)], [1.4, Vector3.ZERO]]},
	"schwanz": {"idle": [1, 9.0, 0.7, 0.0, 0], "geh": [0, 8.0, 1.6, 0.0, 0]},
	"wurzel": {"geh": [2, 1.8, 1.6, 0.0, 0]},
	"hub": {"angriff": [[0.0, Vector3.ZERO], [0.16, Vector3(0.0, 0.02, -0.03)], [0.3, Vector3(0.02, 0, 0)],
			[0.65, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.7, Vector3(0.02, 0, 0.02)], [0.86, Vector3(0, 0.06, -0.07)],
			[1.15, Vector3.ZERO]]},
}

## Schutzhaltung: Geweih quer nach vorn. Woge, Ruf und Segen spielen "phase".
const POSEN := {"panzer": {
	"koerper": [[0.0, Vector3.ZERO], [0.25, Vector3(4, 0, 0)], [0.95, Vector3(4, 0, 0)], [1.25, Vector3.ZERO]],
	"kopf": [[0.0, Vector3.ZERO], [0.25, Vector3(27, 0, 0)], [0.95, Vector3(27, 0, 0)], [1.25, Vector3.ZERO]],
	"laterne_l": [[0.0, Vector3.ZERO], [0.28, Vector3(-31, 0, 0)], [0.95, Vector3(-31, 0, 0)], [1.35, Vector3.ZERO]],
	"laterne_r": [[0.0, Vector3.ZERO], [0.28, Vector3(-31, 0, 0)], [0.95, Vector3(-31, 0, 0)], [1.35, Vector3.ZERO]]}}

## Nachtblau und Mondlicht: hell, kühl, kaum Fackeln.
const STIL := {
	"misch": {"ambient": ["stern", 0.62], "licht": ["stern", 0.85], "laterne": ["stern", 0.7],
		"fuge": ["stern", 0.8], "funke": ["stern", 0.75], "nebel": ["mitternacht", 0.6], "tief": ["mitternacht", 0.3],
		"boden": ["geist_tief", 0.34], "wand": ["geist_tief", 0.3], "deckel": ["geist_tief", 0.22],
		"moos": ["hoehle_moos", 0.45]},
	"mal": {"ambient_energie": 1.3, "licht_energie": 1.28, "belichtung": 1.1, "fackel_anteil": 0.35,
		"partikel_menge": 1.3},
	"plus": {"bewuchs": 0.3, "moos_wand": 0.12, "risse": 0.08, "streu_anteil": 0.08, "vignette_plus": -0.12},
	"setze": {"partikel": "gluehwuermchen", "laterne_flackern": 0.0, "saeule": "baum",
		"kronen": ["tanne", "tanne_paar", "bruchkante"],
		"deko_varianten": {"pilz": ["farn", "pilzgruppe"], "felsbrocken": ["felsgruppe", "farn"], "knochen": ["farn"],
			"grabstein": ["felsgruppe", "farn"], "amboss": ["felsgruppe"], "fass": ["farn", "felsgruppe"]}},
	"streu": ["farn", "felsgruppe"],
}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


## Ast oder Bein durch mehrere Punkte: verjüngte Streben, Kugeln in den Knicken.
static func _zug(s: KreaturenBau.S, punkte: Array, radien: Array, farbe: Color) -> void:
	for i in punkte.size() - 1:
		var a: Vector3 = punkte[i]
		var z: Vector3 = punkte[i + 1]
		var ra: float = radien[i]
		var rz: float = radien[i + 1]
		s.strebe(a, z, ra, rz, farbe)
		if i > 0:
			s.t(Stil3D.kugel(ra * 1.05, -1.0, 6), farbe, a, Vector3.ZERO, false)


## Laterne an kurzer Kette unter `haken`: bauchiges Licht mit schmaler Kappe,
## damit es auch von schräg oben leuchtet. m = Maß (1 = groß).
static func _laterne(s: KreaturenBau.S, haken: Vector3, faden: float, m: float, seg: int, leit: Color) -> void:
	var metall := _p("obsidian").lerp(_p("silber"), 0.25)
	var oben := haken + Vector3(0, -faden, 0)
	s.strebe(haken, oben, 0.012, 0.012, metall)
	s.t(Stil3D.kegel(0.075 * m, 0.08 * m, seg), metall, oben + Vector3(0, -0.03 * m, 0))
	var c := oben + Vector3(0, -0.165 * m, 0)
	s.t(Stil3D.kugel(0.105 * m, 0.22 * m, seg), leit, c, Vector3.ZERO, true, 0.9)
	for i in 4:  # Gitterstäbe
		var w := TAU * (float(i) + 0.5) / 4.0
		s.t(Stil3D.box(0.017 * m, 0.15 * m, 0.017 * m), metall, c + Vector3(sin(w), 0, cos(w)) * 0.1 * m,
			Vector3(0, rad_to_deg(w), 0), false)
	s.t(Stil3D.zylinder(0.07 * m, 0.045 * m, 0.045 * m, seg), metall, c + Vector3(0, -0.11 * m, 0))


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	pu.meta("wippen", 0.008).meta("drehung", 26.0).meta("hat_krone", true).meta("hoerner", true)
	var leit: Color = k.get("leit", _p("stern"))
	var fell := _p("mitternacht").lerp(_p("stein"), 0.42)
	var dunkel := _p("mitternacht").lerp(_p("schwarz"), 0.35)
	var hell := _p("geist")
	var horn := _p("knochen").lerp(_p("geist_tief"), 0.35)
	var maske := _p("knochen")
	var huf := _p("obsidian")

	# Beine (im Rumpf): vorn links einen halben Schritt vor.
	var r := KreaturenBau.S.new(pu.rumpf)
	for s: float in [-1.0, 1.0]:
		var vor := 0.08 if s < 0.0 else 0.0
		r.t(Stil3D.kugel(0.105, 0.36, 8), fell, Vector3(0.115 * s, 0.7, 0.19), Vector3(-10, 0, 0))  # Schulter
		_zug(r, [Vector3(0.125 * s, 0.6, 0.2), Vector3(0.13 * s, 0.36, 0.24 + vor), Vector3(0.13 * s, 0.09, 0.21 + vor)],
			[0.066, 0.042, 0.034], fell)
		r.strebe(Vector3(0.13 * s, 0.24, 0.227 + vor), Vector3(0.13 * s, 0.08, 0.21 + vor), 0.04, 0.041, dunkel, false)
		r.t(Stil3D.zylinder(0.042, 0.062, 0.08, 8), huf, Vector3(0.13 * s, 0.04, 0.225 + vor))
		r.t(Stil3D.kugel(0.12, 0.4, 8), fell, Vector3(0.12 * s, 0.7, -0.27), Vector3(-14, 0, 0))  # Keule
		_zug(r, [Vector3(0.135 * s, 0.56, -0.24), Vector3(0.14 * s, 0.36, -0.37), Vector3(0.14 * s, 0.09, -0.32)],
			[0.076, 0.043, 0.034], fell)
		r.strebe(Vector3(0.14 * s, 0.24, -0.35), Vector3(0.14 * s, 0.08, -0.32), 0.04, 0.041, dunkel, false)
		r.t(Stil3D.zylinder(0.042, 0.062, 0.08, 8), huf, Vector3(0.14 * s, 0.04, -0.306))

	# Rumpf: tiefe Brust, schmale Taille, runde Kruppe.
	var kg := Vector3(0, 0.74, -0.1)
	var kk := KreaturenBau.S.new(pu.glied("koerper", kg), kg)
	kk.t(Stil3D.kugel(0.2, 0.52, 14), fell, Vector3(0, 0.8, 0.17), Vector3(-12, 0, 0))
	kk.t(Stil3D.kugel(0.16, 0.72, 12), fell, Vector3(0, 0.83, -0.06), Vector3(90, 0, 0))
	kk.t(Stil3D.kugel(0.185, 0.4, 12), fell, Vector3(0, 0.82, -0.27), Vector3(10, 0, 0))
	# Hals mit heller Mähne: Zottenkragen auf der Brust, Kamm im Nacken.
	var hals_u := Vector3(0, 0.88, 0.22)
	var hals_m := Vector3(0, 1.08, 0.36)
	var hals_o := Vector3(0, 1.24, 0.4)
	_zug(kk, [hals_u, hals_m, hals_o], [0.155, 0.112, 0.09], fell)
	for i in 5:
		var w := deg_to_rad(-70.0 + 35.0 * float(i))
		var fuss := Vector3(sin(w) * 0.145, 0.99, 0.25 + cos(w) * 0.13)
		var d := Vector3(sin(w) * 0.55, -1.0, cos(w) * 0.42)
		kk.tb(Stil3D.kegel(0.085, 0.36 - 0.045 * absf(float(i) - 2.0), 8), hell, KreaturenBau._zu(d),
			fuss + d.normalized() * 0.08)
	for i in 4:
		var t := float(i) / 3.0
		kk.tb(Stil3D.kegel(0.078 - 0.006 * float(i), 0.27, 8), hell, KreaturenBau._zu(Vector3(0, -0.35 + 0.2 * t, -1.0)),
			hals_u.lerp(hals_o, 0.1 + 0.8 * t) + Vector3(0, 0.045, -0.15 + 0.03 * t))
	# Sternbild auf den Flanken.
	for s: float in [-1.0, 1.0]:
		for v: Vector3 in [Vector3(0.176, 0.9, 0.14), Vector3(0.152, 0.86, -0.02), Vector3(0.143, 0.91, -0.13),
				Vector3(0.18, 0.86, -0.25), Vector3(0.15, 0.94, -0.3)]:
			kk.t(Stil3D.kugel(0.022, -1.0, 6), leit, Vector3(v.x * s, v.y, v.z), Vector3.ZERO, false, 1.0)

	# Kopf: Knochenmaske über dunklem Schädel, hohle Augen.
	var h := KreaturenBau.S.new(pu.glied("kopf", hals_o, Vector3.ZERO, "koerper"), hals_o)
	var c := Vector3(0, 1.32, 0.46)
	h.t(Stil3D.kugel(0.142, 0.28, 10), dunkel, c + Vector3(0, -0.01, -0.04))
	h.t(Stil3D.kugel(0.138, 0.25, 12), maske, c + Vector3(0, 0.03, 0.035))
	var nase := c + Vector3(0, -0.15, 0.3)
	h.strebe(c + Vector3(0, 0.0, 0.09), nase, 0.112, 0.062, maske)
	h.t(Stil3D.kugel(0.064, 0.12, 8), maske, nase)
	h.strebe(c + Vector3(0, -0.09, 0.05), nase + Vector3(0, -0.05, -0.05), 0.075, 0.042, dunkel)  # Unterkiefer
	for s: float in [-1.0, 1.0]:
		h.auge(c + Vector3(0.094 * s, 0.035, 0.105), 0.054, {"hohl": true, "iris": leit, "iris_leuchten": 1.0,
			"seite": s, "blick": Vector3(0.6 * s, 0.1, 0.8), "glanz": false})
		h.t(Stil3D.kugel(0.017, 0.045, 6), _p("schwarz"), nase + Vector3(0.028 * s, 0.026, 0.046), Vector3(0, 0, -14.0 * s),
			false)
		# Blattohr, schräg nach außen
		h.tb(Stil3D.kugel(0.055, 0.24, 6), fell, KreaturenBau._zu(Vector3(1.0 * s, 0.1, -0.4)),
			c + Vector3(0.2 * s, 0.0, -0.08))
	h.t(Stil3D.box(0.052, 0.052, 0.02), leit, c + Vector3(0, 0.085, 0.158), Vector3(-26, 0, 45), false, 1.0)

	# Geweih: weite Schale, nach vorn offen; die Sprossen steigen nach außen an.
	for s: float in [-1.0, 1.0]:
		var p0 := Vector3(0.062 * s, 1.43, 0.44)
		var p1 := Vector3(0.2 * s, 1.55, 0.35)
		var p2 := Vector3(0.46 * s, 1.6, 0.32)
		var p3 := Vector3(0.7 * s, 1.67, 0.39)
		var p4 := Vector3(0.84 * s, 1.82, 0.49)
		_zug(h, [p0, p1, p2, p3, p4], [0.048, 0.045, 0.04, 0.034, 0.014], horn)
		h.t(Stil3D.zylinder(0.055, 0.064, 0.04, 8), horn * 0.85, p0 + Vector3(0, -0.005, 0))  # Rose
		var sprossen := [[p0.lerp(p1, 0.35), Vector3(0.11 * s, 1.55, 0.64), 0.03],
			[p1, Vector3(0.17 * s, 1.81, 0.37), 0.036], [p2, Vector3(0.41 * s, 1.93, 0.32), 0.036],
			[p2.lerp(p3, 0.6), Vector3(0.65 * s, 1.95, 0.35), 0.031]]
		for sp: Array in sprossen:
			var a: Vector3 = sp[0]
			var z: Vector3 = sp[1]
			var dicke: float = sp[2]
			h.strebe(a, z, dicke, 0.01, horn)
			h.t(Stil3D.kugel(0.021, -1.0, 6), leit, z, Vector3.ZERO, false, 1.0)
		h.t(Stil3D.kugel(0.021, -1.0, 6), leit, p4, Vector3.ZERO, false, 1.0)
		# Kleine Laterne innen (am Kopf), große außen (eigenes Glied).
		_laterne(h, p2 + Vector3(-0.02 * s, -0.03, 0.0), 0.06 if s < 0.0 else 0.11, 0.68, 8, leit)
		var haken := p3 + Vector3(0.02 * s, -0.02, 0.01)
		var la := KreaturenBau.S.new(pu.glied("laterne_l" if s < 0.0 else "laterne_r", haken, Vector3.ZERO, "kopf"), haken)
		_laterne(la, haken, 0.19 if s < 0.0 else 0.13, 1.1, 10, leit)

	# Schwanz: heller Wedel, hängt am Rumpfende.
	var sg := Vector3(0, 0.92, -0.42)
	var sw := KreaturenBau.S.new(pu.glied("schwanz", sg, Vector3.ZERO, "koerper"), sg)
	sw.tb(Stil3D.kugel(0.06, 0.26, 8), hell, KreaturenBau._zu(Vector3(0, -0.8, -0.6)), sg + Vector3(0, -0.07, -0.05))

	pu.meta("anker_kopf", c + Vector3(0, 0.14, 0) - hals_o).meta("anker_kopf_glied", "kopf")
	pu.meta("anker_ruecken", Vector3(0, 1.0, -0.14) - kg).meta("anker_ruecken_glied", "koerper")
	pu.meta("brust_y", 0.45).meta("ring_faktor", 1.1)


## Aufgehender Mond hinter einem Steinkreis: große leuchtende Scheibe, unten
## vom Hügel verdeckt, davor Hünensteine mit Runen (links ein Tor, rechts ein
## schiefer und ein gebrochener Stein). 7,0 breit, 3,4 hoch.
static func mittelstueck(stil: Dictionary) -> Bausatz:
	var leit: Color = stil.get("leit", _p("stern"))
	var wand: Color = stil.get("wand", _p("stein"))
	var moos: Color = stil.get("moos", _p("wald_moos"))
	var stein := wand.lerp(_p("stein"), 0.5)
	var gras := moos.lerp(_p("mitternacht"), 0.35)
	var b := Bausatz.new()
	b.sparsam = true
	var s := KreaturenBau.S.new(b)
	# Mond: flache Linse, leicht nach hinten geneigt, mit Hof und Meeren.
	var m := Vector3(0, 1.5, -0.75)
	var neigung := Basis(Vector3.RIGHT, deg_to_rad(-10.0))
	var r := 1.68
	s.tb(Stil3D.kugel(r, 0.5, 26), _p("geist").lerp(_p("geist_tief"), 0.3), neigung * Basis(Vector3.RIGHT, PI * 0.5), m,
		true, 0.32)
	for v: Vector3 in [Vector3(-0.62, 0.52, 0.42), Vector3(-0.2, 0.86, 0.25), Vector3(0.5, 0.3, 0.3),
			Vector3(0.86, 0.72, 0.17), Vector3(-0.98, -0.08, 0.22), Vector3(0.08, 0.2, 0.15), Vector3(0.3, 1.2, 0.14)]:
		var hoch := 0.25 * sqrt(1.0 - (v.x * v.x + v.y * v.y) / (r * r))
		s.tb(Stil3D.kugel(v.z, 0.05, 12), _p("geist_tief"), neigung * Basis(Vector3.RIGHT, PI * 0.5),
			m + neigung * Vector3(v.x, v.y, hoch), false, 0.2)
	var hof := TorusMesh.new()
	hof.inner_radius = 1.86
	hof.outer_radius = 1.9
	hof.rings = 40
	hof.ring_segments = 4
	s.tb(hof, leit, neigung * Basis(Vector3.RIGHT, PI * 0.5), m + Vector3(0, 0, -0.05), false, 0.7)
	# Hügel verdeckt den unteren Rand.
	var schmal := Basis.from_scale(Vector3(1, 1, 0.5))
	s.tb(Stil3D.kugel(2.0, 0.95, 18), gras, schmal, Vector3(0, 0, -0.45))
	s.tb(Stil3D.kugel(1.3, 0.6, 14), gras * 0.9, schmal, Vector3(-1.9, 0, -0.3))
	s.tb(Stil3D.kugel(1.2, 0.5, 14), gras * 0.92, schmal, Vector3(1.95, 0, -0.3))
	# Steine: [Fuß, Maß, Drehung, Rune]
	for st: Array in [[Vector3(-3.05, 0, 0.0), Vector3(0.52, 2.15, 0.44), Vector3(0, 14, 1.5), true],
			[Vector3(-1.98, 0, -0.12), Vector3(0.5, 2.15, 0.44), Vector3(0, 8, -1.5), true],
			[Vector3(2.12, 0, -0.05), Vector3(0.6, 2.7, 0.46), Vector3(0, -10, -6), true],
			[Vector3(3.08, 0, 0.12), Vector3(0.56, 1.25, 0.46), Vector3(0, -18, 4), false],
			[Vector3(-1.05, 0, 0.42), Vector3(0.44, 0.78, 0.36), Vector3(0, 6, 5), false],
			[Vector3(1.12, 0, 0.45), Vector3(0.46, 0.62, 0.36), Vector3(0, -8, -4), false]]:
		var fuss: Vector3 = st[0]
		var mass: Vector3 = st[1]
		var dreh: Vector3 = st[2]
		var lage := Basis.from_euler(dreh * KreaturenBau.GRAD)
		s.fasen(mass, stein, fuss + lage * Vector3(0, mass.y * 0.5 - 0.05, 0), dreh, true, 0.0, 0.09)
		if st[3]:  # Mondzeichen: Ring mit Raute, darunter drei abnehmende Punkte
			var mitte := fuss + lage * Vector3(0, mass.y * 0.66, mass.z * 0.5 + 0.004)
			s.ring(0.13, 0.024, leit, mitte, lage * Vector3.BACK, false, 0.9)
			for i in 4:
				var g := 0.085 if i == 0 else 0.075 - 0.014 * float(i)
				s.tb(Stil3D.box(g, g, 0.02), leit, lage * Basis(Vector3.BACK, PI * 0.25),
					mitte - lage * Vector3(0, 0.0 if i == 0 else 0.14 + 0.13 * float(i), 0), false, 0.9)
	s.fasen(Vector3(1.72, 0.4, 0.56), stein * 1.05, Vector3(-2.5, 2.27, -0.06), Vector3(0, 11, 1), true, 0.0, 0.09)
	# Gefallene Bruchstücke am Fuß.
	for v: Vector3 in [Vector3(2.62, 0.1, 0.62), Vector3(1.62, 0.08, 0.5), Vector3(-2.5, 0.08, 0.55)]:
		s.fasen(Vector3(0.36, 0.24, 0.3), stein * 0.92, v, Vector3(12, v.x * 40.0, 8), true, 0.0, 0.06)
	return b
