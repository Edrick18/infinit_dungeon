extends RefCounted
## Die Blinde Ahnin (großer Boss, Ebene 15): uralter bleicher Höhlenmolch
## ohne Augen. Langer S-förmiger Leib, erhobene Brust, breiter flacher Kopf
## zwischen zwei leuchtenden Kiemenfächern; auf dem Rücken sind Kristalle
## eingewachsen. Arena: Kristallsee, Mittelstück Kristalldruse am Wasserfall.
##
## Silhouette: Fächerkranz um einen glatten Kopf, dahinter der weite Bogen
## des Schwanzes. Glieder: kopf > kiefer, kiemen_l, kiemen_r; schwanz.
## Blässe und Wasser stehen vorn, Kristall ist nur Akzent (Abgrenzung zur
## Kristallkönigin).

const GROESSE := 1.25
const ANIM := "boss_ahnin"
const GRAD := PI / 180.0

## Ruhe: tastet blind umher, die Fächer atmen. Angriff: bäumt sich auf und
## schnappt zu; Phase: Fächer weit auf, Maul offen (Ruf der Flut).
const PROFIL := {
	"kopf": {"idle": [1, 7.0, 0.16, 0.0, 0], "geh": [1, 6.0, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-24, 0, 0)], [0.34, Vector3(20, 0, 0)], [0.44, Vector3(20, 0, 0)],
			[0.72, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(-14, 10, 0)], [0.2, Vector3(6, -8, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-28, 0, 0)], [0.85, Vector3(-28, 0, 0)], [1.3, Vector3.ZERO]]},
	"kiefer": {"idle": [0, 5.0, 0.16, 0.0, 1],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(30, 0, 0)], [0.31, Vector3(34, 0, 0)], [0.37, Vector3(-3, 0, 0)],
			[0.6, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(18, 0, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(32, 0, 0)], [0.85, Vector3(32, 0, 0)], [1.1, Vector3.ZERO]]},
	"kiemen_l": {"idle": [1, 7.0, 0.4, 0.0, 0], "geh": [1, 9.0, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(0, 26, 8)], [0.34, Vector3(0, -34, 0)], [0.72, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(0, -30, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(0, 30, -10)], [0.5, Vector3(0, 22, -6)], [0.65, Vector3(0, 32, -10)],
			[0.85, Vector3(0, 28, -8)], [1.3, Vector3.ZERO]]},
	"kiemen_r": {"idle": [1, 7.0, 0.4, PI, 0], "geh": [1, 9.0, 0.9, PI, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(0, -26, -8)], [0.34, Vector3(0, 34, 0)], [0.72, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(0, 30, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(0, -30, 10)], [0.5, Vector3(0, -22, 6)], [0.65, Vector3(0, -32, 10)],
			[0.85, Vector3(0, -28, 8)], [1.3, Vector3.ZERO]]},
	"schwanz": {"idle": [1, 6.0, 0.2, 0.6, 0], "geh": [1, 11.0, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(0, 12, 0)], [0.36, Vector3(0, -16, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.1, Vector3(0, -9, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(0, -18, 0)], [0.85, Vector3(0, 14, 0)], [1.3, Vector3.ZERO]]},
	"wurzel": {"geh": [1, 4.0, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-3, 0, 0)], [0.34, Vector3(3, 0, 0)], [0.72, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(-3, 0, 0)], [0.4, Vector3.ZERO]]},
	"hub": {"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(0, -0.03, 0.05)], [0.85, Vector3(0, -0.03, 0.05)],
		[1.3, Vector3.ZERO]]},
}

const POSEN := {"woge": "phase", "ruf": "phase", "segen": "phase", "heulen": "phase",
	# Eingerollt: Kopf tief, die Fächer legen sich davor.
	"panzer": {
		"kopf": [[0.0, Vector3.ZERO], [0.25, Vector3(26, 0, 0)], [0.95, Vector3(26, 0, 0)], [1.25, Vector3.ZERO]],
		"kiemen_l": [[0.0, Vector3.ZERO], [0.25, Vector3(0, 52, 0)], [0.95, Vector3(0, 52, 0)], [1.25, Vector3.ZERO]],
		"kiemen_r": [[0.0, Vector3.ZERO], [0.25, Vector3(0, -52, 0)], [0.95, Vector3(0, -52, 0)], [1.25, Vector3.ZERO]],
		"schwanz": [[0.0, Vector3.ZERO], [0.25, Vector3(0, -14, 0)], [0.95, Vector3(0, -14, 0)], [1.25, Vector3.ZERO]]}}

## Kristallsee: Boden fast ganz unter Wasser, blaues Licht, kaum Fackeln.
const STIL := {
	"misch": {"boden": ["wasser", 0.3], "wand": ["hoehle_wand", 0.6], "deckel": ["hoehle_deckel", 0.6],
		"moos": ["hoehle_moos", 0.7], "fuge": ["kristall", 0.75], "funke": ["geist", 0.6], "nebel": ["hoehle_nebel", 0.75],
		"tief": ["hoehle_tief", 0.8], "laterne": ["stern", 0.45], "licht": ["stern", 0.75], "ambient": ["mana", 0.28]},
	"mal": {"licht_energie": 1.04, "ambient_energie": 1.08, "fackel_anteil": 0.3, "partikel_menge": 1.6},
	"plus": {"pfuetzen": 1.0, "streu_anteil": 0.1, "wand_zacken": 0.2, "moos_wand": 0.1},
	"setze": {"partikel": "tropfen", "pfuetze_farbe": "wasser", "saeule": "tropfstein"},
	"kronen": ["tropfsteine", "tropfsteine", "kristalle"],
	"streu": ["pfuetze", "pfuetze", "tropfstein_klein", "kristallgruppe"],
}

## Leib von der Kehle bis zur Hüfte, Schwanz ab der Hüfte (Mitte, Radius).
const LEIB := [[Vector3(0.0, 0.7, 0.36), 0.165], [Vector3(0.0, 0.5, 0.24), 0.215], [Vector3(0.05, 0.3, -0.06), 0.275],
	[Vector3(-0.05, 0.255, -0.42), 0.25], [Vector3(-0.33, 0.205, -0.68), 0.2]]
const SCHWANZ := [[Vector3(-0.33, 0.205, -0.68), 0.2], [Vector3(-0.68, 0.17, -0.68), 0.165],
	[Vector3(-0.96, 0.135, -0.42), 0.13], [Vector3(-1.04, 0.1, -0.04), 0.095], [Vector3(-0.9, 0.068, 0.3), 0.06],
	[Vector3(-0.66, 0.05, 0.5), 0.02]]


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	var leit: Color = k.get("leit", _p("kristall"))
	var haut := _p("haut").lerp(_p("geist"), 0.74) * 0.86
	var falte := haut.lerp(_p("rosenquarz"), 0.3) * 0.8
	var bauch := _p("weiss") * 0.96
	var saum := _p("geist_tief").lerp(_p("rosenquarz"), 0.3) * 0.82
	var kruste := _p("hoehle_wand")
	pu.meta("wippen", 0.01).meta("drehung", 26.0).meta("hat_krone", true)
	var r := KreaturenBau.S.new(pu.rumpf)
	_schlauch(r, LEIB, haut)
	_kamm(r, LEIB, 1, saum, 0.12)
	# Helle Kehle und Brust, Hautringe am Hals
	r.t(Stil3D.kugel(0.17, 0.42, 12), bauch, Vector3(0, 0.51, 0.31), Vector3(-26, 0, 0), false)
	for i in 2:
		var m := Vector3(0, 0.65 - i * 0.09, 0.335 - i * 0.055)
		r.ring(0.177 + i * 0.02, 0.017, falte, m, Vector3(0, 0.86, 0.5), false)
	# Beine: dünn, alt, drei Zehen
	_bein(r, Vector3(0.17, 0.44, 0.24), Vector3(0.43, 0.34, 0.26), Vector3(0.47, 0.045, 0.44), 0.075, haut, falte)
	_bein(r, Vector3(-0.17, 0.44, 0.24), Vector3(-0.43, 0.32, 0.3), Vector3(-0.42, 0.045, 0.53), 0.075, haut, falte)
	_bein(r, Vector3(0.1, 0.25, -0.46), Vector3(0.4, 0.27, -0.52), Vector3(0.5, 0.04, -0.34), 0.08, haut, falte)
	_bein(r, Vector3(-0.28, 0.2, -0.5), Vector3(-0.47, 0.24, -0.34), Vector3(-0.5, 0.04, -0.12), 0.075, haut, falte)
	# Kalkkruste längs des Rückgrats, darin eingewachsene Kristalle
	for platte in [[Vector3(-0.09, 0.61, 0.09), Vector3(-0.5, 1.0, -0.3), 0.1], [Vector3(0.17, 0.5, -0.05), Vector3(0.6, 1.0, 0.0), 0.15],
			[Vector3(-0.11, 0.49, -0.27), Vector3(-0.45, 1.0, -0.1), 0.16], [Vector3(0.05, 0.45, -0.52), Vector3(0.35, 1.0, -0.4), 0.13],
			[Vector3(-0.27, 0.375, -0.66), Vector3(-0.1, 1.0, -0.4), 0.11]]:
		var dick: float = platte[2]
		r.tb(Stil3D.kugel(dick, dick * 0.62, 7), kruste, KreaturenBau._zu(platte[1]), platte[0])
	for fleck in [[Vector3(0.17, 0.5, -0.05), Vector3(0.5, 1.0, 0.05), 0.078, 0.36],
			[Vector3(-0.11, 0.49, -0.27), Vector3(-0.4, 1.0, -0.25), 0.088, 0.42],
			[Vector3(0.06, 0.45, -0.52), Vector3(0.35, 1.0, -0.5), 0.062, 0.27]]:
		var fuss: Vector3 = fleck[0]
		var richtung: Vector3 = (fleck[1] as Vector3).normalized()
		var dick: float = fleck[2]
		var lang: float = fleck[3]
		_kristall(r, fuss, richtung, dick, lang, leit)
		_kristall(r, fuss + Vector3(dick * 0.9, 0, -dick * 0.6), (richtung + Vector3(0.5, 0, -0.3)).normalized(), dick * 0.6,
			lang * 0.55, leit.lerp(_p("mana"), 0.4))
	# Altersflecken auf Rücken und Hüfte
	for fleck in [[Vector3(-0.13, 0.44, 0.14), 0.095], [Vector3(-0.155, 0.4, -0.09), 0.075], [Vector3(0.13, 0.41, -0.33), 0.1],
			[Vector3(-0.24, 0.355, -0.45), 0.09], [Vector3(0.19, 0.44, 0.1), 0.07]]:
		r.t(Stil3D.kugel(fleck[1], -1.0, 6), falte * 0.94, fleck[0], Vector3.ZERO, false)
	# Leuchtflecken an der Flanke
	for fleck in [Vector3(0.29, 0.36, 0.06), Vector3(0.315, 0.31, -0.08), Vector3(0.275, 0.33, -0.22), Vector3(-0.2, 0.4, 0.1),
			Vector3(-0.235, 0.33, -0.02), Vector3(-0.255, 0.35, -0.16)]:
		r.t(Stil3D.kugel(0.03, -1.0, 6), leit, fleck, Vector3.ZERO, false, 0.6)
	_kopf(pu, leit, haut, falte, bauch, saum)
	# Schwanz: weiter Bogen nach vorn, hoher Flossensaum
	var sg: Vector3 = SCHWANZ[0][0]
	var sw := KreaturenBau.S.new(pu.glied("schwanz", sg), sg)
	_schlauch(sw, SCHWANZ, haut, 1)  # die Hüftkugel sitzt am Rumpf
	_kamm(sw, SCHWANZ, 0, saum, 0.17)
	pu.meta("anker_ruecken", Vector3(0, 0.55, -0.3)).meta("brust_y", 0.5).meta("ring_faktor", 1.45)


## Kopf mit Kiefer, Bartfäden und den beiden Kiemenfächern. Wo Augen säßen,
## liegen zwei flache, zugewachsene Mulden unter schweren Knochenwülsten.
static func _kopf(pu: Gliederpuppe, leit: Color, haut: Color, falte: Color, bauch: Color, saum: Color) -> void:
	var kg := Vector3(0, 0.74, 0.37)
	var h := KreaturenBau.S.new(pu.glied("kopf", kg), kg)
	var kc := kg + Vector3(0, 0.08, 0.15)
	h.tb(Stil3D.kugel(0.25, 0.31, 12), haut, Basis.from_scale(Vector3(1.18, 1, 1.05)), kc)
	h.tb(Stil3D.kugel(0.215, 0.19, 12), haut, Basis.from_scale(Vector3(1.3, 1, 1.0)), kc + Vector3(0, -0.025, 0.21))
	for s: float in [-1.0, 1.0]:
		h.t(Stil3D.kugel(0.075, 0.06, 8), falte * 0.62, kc + Vector3(0.158 * s, 0.048, 0.222), Vector3(42, 0, -22.0 * s), false)
		h.tb(Stil3D.kugel(0.05, 0.07, 8), haut, Basis.from_euler(Vector3(16, 34.0 * s, 9.0 * s) * GRAD) * Basis.from_scale(
			Vector3(2.0, 1.1, 1.2)), kc + Vector3(0.145 * s, 0.083, 0.18), false)  # Knochenwulst
		h.t(Stil3D.kugel(0.017, -1.0, 6), _p("schwarz"), kc + Vector3(0.06 * s, 0.0, 0.415), Vector3.ZERO, false)
		# breites Maul, Winkel nach unten
		h.strebe(kc + Vector3(0, -0.062, 0.424), kc + Vector3(0.17 * s, -0.072, 0.357), 0.016, 0.016, _p("schwarz"), false)
		h.strebe(kc + Vector3(0.17 * s, -0.072, 0.357), kc + Vector3(0.268 * s, -0.118, 0.225), 0.016, 0.009, _p("schwarz"), false)
		for i in 3:  # Nadelzähne
			h.t(Stil3D.prisma(0.026, 0.055, 0.02), bauch, kc + Vector3((0.05 + i * 0.062) * s, -0.092 - 0.004 * i, 0.408 - 0.03 * i),
				Vector3(180, 24.0 * s, 0), false)
		# lange Bartfäden
		for faden in [[Vector3(0.21, -0.07, 0.29), Vector3(0.15, -0.06, 0.09), Vector3(0.03, -0.27, -0.01), 0.026],
				[Vector3(0.12, -0.11, 0.3), Vector3(0.05, -0.12, 0.07), Vector3(0.02, -0.17, -0.02), 0.02]]:
			var dick: float = faden[3]
			var seitlich := Vector3(s, 1, 1)
			var a := kc + (faden[0] as Vector3) * seitlich
			var m := a + (faden[1] as Vector3) * seitlich
			var e := m + (faden[2] as Vector3) * seitlich
			h.strebe(a, m, dick, dick * 0.8, falte)
			h.strebe(m, e, dick * 0.8, dick * 0.3, falte)
			h.t(Stil3D.kugel(dick * 1.2, -1.0, 6), leit, e, Vector3.ZERO, false, 0.45)
	var ug := kc + Vector3(0, -0.1, 0.02)
	var kiefer := KreaturenBau.S.new(pu.glied("kiefer", ug, Vector3(4, 0, 0), "kopf"), ug)
	kiefer.tb(Stil3D.kugel(0.2, 0.13, 12), bauch * 0.94, Basis.from_scale(Vector3(1.24, 1, 1.06)), ug + Vector3(0, -0.025, 0.155))
	kiefer.tb(Stil3D.kugel(0.168, 0.06, 10), _p("mitternacht") * 0.6, Basis.from_scale(Vector3(1.24, 1, 1.06)),
		ug + Vector3(0, 0.022, 0.145), false)
	kiefer.t(Stil3D.kugel(0.075, 0.05, 8), leit, ug + Vector3(0, 0.045, 0.12), Vector3.ZERO, false, 0.6)  # Glimmen im Schlund
	for s: float in [-1.0, 1.0]:
		var fg := kc + Vector3(0.22 * s, 0.03, -0.07)
		var f := KreaturenBau.S.new(pu.glied("kiemen_l" if s < 0.0 else "kiemen_r", fg, Vector3.ZERO, "kopf"), fg)
		for ast in [[76.0, 0.5, 10.0], [44.0, 0.62, 9.0], [12.0, 0.6, 8.0], [-20.0, 0.42, 4.0]]:
			_kiemenast(f, fg, s, ast[0], ast[1], ast[2], saum, leit)
	pu.meta("anker_kopf", kc + Vector3(0, 0.17, 0) - kg).meta("anker_kopf_glied", "kopf")


## Ein Kiemenast: gebogener Stiel in der Fächerebene (leicht nach hinten) mit
## großen, gestuften Fiederblättern — vier Dreiecke statt vieler Fransen.
static func _kiemenast(f: KreaturenBau.S, fuss: Vector3, s: float, winkel: float, lang: float, biegung: float,
		stiel: Color, leit: Color) -> void:
	var w0 := deg_to_rad(winkel)
	var w1 := deg_to_rad(winkel + biegung)
	var d0 := Vector3(cos(w0) * s, sin(w0), -0.34).normalized()
	var d1 := Vector3(cos(w1) * s, sin(w1), -0.16).normalized()
	var mitte := fuss + d0 * lang * 0.5
	var ende := mitte + d1 * lang * 0.5
	f.strebe(fuss, mitte, 0.05, 0.036, stiel)
	f.strebe(mitte, ende, 0.036, 0.014, stiel, false)
	var quer := Vector3(-sin(w1) * s, cos(w1), 0.0)
	var hinten := Vector3(0, 0, -0.012)
	var hell := leit.lerp(_p("geist"), 0.22) * 0.96
	for seite: float in [-1.0, 1.0]:
		var unten := fuss.lerp(mitte, 0.42) + hinten - f.o
		var knick := mitte + d1 * lang * 0.1 + hinten - f.o
		var spitze := ende + d1 * lang * 0.12 + hinten - f.o
		f.b.dreieck(unten, knick, mitte + d1 * lang * 0.08 + quer * seite * lang * 0.25 + hinten - f.o, 0.026,
			leit.lerp(_p("mana"), 0.22) * 0.94, true, 0.2)
		f.b.dreieck(mitte - d0 * lang * 0.02 + hinten - f.o, spitze, ende - d1 * lang * 0.04 + quer * seite * lang * 0.2 + hinten - f.o,
			0.022, hell, true, 0.26)


## Schlauch durch Stützpunkte [Mitte, Radius]: Kegelstümpfe, ab Stützpunkt
## `ab` mit Kugelgelenken.
static func _schlauch(s: KreaturenBau.S, punkte: Array, farbe: Color, ab := 0) -> void:
	for i in punkte.size():
		var a: Vector3 = punkte[i][0]
		var ra: float = punkte[i][1]
		var seg := 12 if ra > 0.2 else (10 if ra > 0.1 else 8)
		if i >= ab:
			s.t(Stil3D.kugel(ra, -1.0, seg), farbe, a)
		if i + 1 < punkte.size():
			var z: Vector3 = punkte[i + 1][0]
			var rz: float = punkte[i + 1][1]
			var m := Stil3D.zylinder(rz, ra, a.distance_to(z), seg)
			m.cap_top = false  # offene Enden: sonst zieht die Hülle Ringe über den Leib
			m.cap_bottom = false
			s.tb(m, farbe, KreaturenBau._zu(z - a), (a + z) * 0.5)


## Gezackter Flossensaum auf dem Schlauch, ab Stützpunkt `ab`.
static func _kamm(s: KreaturenBau.S, punkte: Array, ab: int, farbe: Color, hoch: float) -> void:
	for i in range(ab, punkte.size() - 1):
		var a: Vector3 = punkte[i][0]
		var z: Vector3 = punkte[i + 1][0]
		var oben_a := a + Vector3(0, float(punkte[i][1]) * 0.9, 0)
		var oben_z := z + Vector3(0, float(punkte[i + 1][1]) * 0.9, 0)
		s.b.dreieck(oben_a - s.o, oben_z - s.o, oben_a.lerp(oben_z, 0.8) + Vector3(0, hoch, 0) - s.o, 0.026, farbe, true, 0.1)


## Bein: Schulter, Ellbogen, Fuß mit drei Zehen.
static func _bein(s: KreaturenBau.S, schulter: Vector3, knie: Vector3, fuss: Vector3, dick: float, farbe: Color,
		zehen: Color) -> void:
	s.strebe(schulter, knie, dick, dick * 0.78, farbe)
	s.t(Stil3D.kugel(dick * 0.82, -1.0, 6), farbe, knie)
	s.strebe(knie, fuss, dick * 0.74, dick * 0.6, farbe)
	s.t(Stil3D.kugel(dick * 0.85, 0.08, 6), farbe, fuss)
	var aussen := Vector3(fuss.x - schulter.x, 0, fuss.z - schulter.z).normalized()
	for i in 3:  # Schwimmzehen
		var d := aussen.rotated(Vector3.UP, (i - 1) * 0.66)
		var quer := Vector3(d.z, 0, -d.x) * 0.045
		var wurzel := fuss + d * 0.02 + Vector3(0, -0.02, 0)
		s.dreieck(wurzel + quer, wurzel - quer, fuss + d * 0.17 + Vector3(0, -0.03, 0), 0.03, zehen)


## Sechsseitiger Kristall mit Spitze, von `fuss` entlang `richtung`.
static func _kristall(s: KreaturenBau.S, fuss: Vector3, richtung: Vector3, dick: float, lang: float, farbe: Color,
		leuchten := 0.4) -> void:
	var basis := KreaturenBau._zu(richtung)
	s.tb(Stil3D.zylinder(dick, dick * 0.72, lang * 0.7, 6), farbe, basis, fuss + richtung * lang * 0.35, true, leuchten)
	s.tb(Stil3D.kegel(dick, lang * 0.3, 6), farbe.lerp(_p("weiss"), 0.3), basis, fuss + richtung * lang * 0.85, true, leuchten)


# --- Mittelstück -------------------------------------------------------------------

## Kristalldruse: aufgebrochene Felskuppel, innen Kristalle; Wasser läuft in
## ein Becken davor, Tropfsteine an beiden Seiten.
static func mittelstueck(stil: Dictionary) -> Bausatz:
	var b := Bausatz.new()
	b.sparsam = true
	var s := KreaturenBau.S.new(b)
	var leit: Color = stil.get("leit", _p("kristall"))
	var fels: Color = _p("hoehle_wand").lerp(stil.get("wand", _p("hoehle_wand")), 0.4) * 0.92
	var tief := _p("hoehle_nebel").lerp(_p("hoehle_wand"), 0.2)
	var kalk := _p("hoehle_boden").lerp(_p("knochen"), 0.18) * 0.88
	var wasser := _p("wasser").lerp(leit, 0.3)
	# Becken
	s.tb(Stil3D.zylinder(2.35, 2.5, 0.24, 16), fels, Basis.from_scale(Vector3(1, 1, 0.52)), Vector3(0, 0.12, 0.95))
	s.tb(Stil3D.zylinder(2.12, 2.12, 0.03, 16), wasser, Basis.from_scale(Vector3(1, 1, 0.5)), Vector3(0, 0.25, 0.95), false, 0.12)
	for i in 2:
		s.ring(0.42 + i * 0.4, 0.025, _p("geist"), Vector3(0, 0.27, 0.72), Vector3.UP, false, 0.25)
	# Felskuppel: Brocken im Bogen, dunkle Höhlung
	s.tb(Stil3D.kugel(1.75, 3.7, 14), tief, Basis.from_scale(Vector3(1, 1, 0.3)), Vector3(0, 1.87, -0.75), false)
	for i in 9:
		var w := deg_to_rad(-12.0 + i * 25.5)
		var dick := 1.0 + 0.22 * sin(i * 2.4)
		s.fasen(Vector3(1.05 * dick, 0.95 * dick, 1.25), fels if i % 2 == 0 else fels * 0.86,
			Vector3(cos(w) * 1.95, 1.72 + sin(w) * 1.9, -0.7),
			Vector3(8.0 * sin(i * 1.7), 12.0 * cos(i * 2.1), rad_to_deg(w) + 10.0 * sin(i * 3.1)), true, 0.0, 0.16)
	for q: float in [-1.0, 1.0]:  # Sims, aus dem die Kristalle wachsen
		s.fasen(Vector3(1.25, 0.85, 0.75), fels * 0.8, Vector3(1.02 * q, 0.6, -0.3), Vector3(0, -10.0 * q, 5.0 * q), true, 0.0, 0.14)
	# Kristalle aus der Höhlung, zur Mitte hin am größten
	for kr in [[0.0, 1.0, 0.0, 0.36, 2.0, 0], [-0.62, 0.95, -0.3, 0.28, 1.55, 1], [0.64, 0.95, 0.34, 0.29, 1.7, 1],
			[-0.36, 0.95, -0.2, 0.19, 1.05, 2], [0.38, 0.95, 0.2, 0.18, 0.9, 0], [-1.05, 1.05, -0.62, 0.2, 1.15, 0],
			[1.08, 1.05, 0.66, 0.2, 1.05, 2], [-1.25, 0.85, -1.2, 0.15, 0.7, 2], [1.28, 0.85, 1.25, 0.15, 0.7, 0]]:
		var farbe: Color = [leit, leit.lerp(_p("mana"), 0.45), leit.lerp(_p("geist"), 0.4)][int(kr[5])]
		var vorn := 0.4 if float(kr[4]) < 1.12 else 0.12
		_kristall(s, Vector3(kr[0], float(kr[1]) - 0.1, -0.2), Vector3(kr[2], 1.0, vorn).normalized(), kr[3], kr[4], farbe, 0.24)
	# Tropfsteine am oberen Rand der Höhlung
	for zapfen in [[-0.85, 3.05, 0.55], [-0.4, 3.3, 0.8], [0.12, 3.35, 0.6], [0.55, 3.25, 0.9], [0.95, 3.0, 0.5]]:
		s.t(Stil3D.kegel(0.13, zapfen[2], 8), kalk, Vector3(zapfen[0], float(zapfen[1]) - float(zapfen[2]) * 0.4, -0.12),
			Vector3(180, 0, 0))
	# Rinnsal ins Becken
	s.fasen(Vector3(0.62, 0.1, 0.6), wasser, Vector3(0, 0.92, -0.05), Vector3(16, 0, 0), false, 0.25, 0.03)
	s.fasen(Vector3(0.56, 0.72, 0.09), wasser.lerp(_p("geist"), 0.25), Vector3(0, 0.56, 0.3), Vector3(-10, 0, 0), false, 0.3, 0.03)
	s.fasen(Vector3(1.1, 0.7, 0.7), fels * 0.86, Vector3(0, 0.45, -0.15), Vector3.ZERO, true, 0.0, 0.12)
	# Stalagmiten links und rechts, gestaffelt
	for st in [[-2.75, -0.35, 3.1, 0.46], [-2.2, 0.75, 1.35, 0.3], [-3.1, 0.55, 1.0, 0.26], [2.7, -0.4, 2.5, 0.44],
			[3.08, 0.45, 1.6, 0.32], [2.3, 0.85, 0.95, 0.25]]:
		_stalagmit(s, Vector3(st[0], 0, st[1]), st[2], st[3], kalk)
	return b


## Stalagmit aus drei Kegelstümpfen, nasse helle Spitze.
static func _stalagmit(s: KreaturenBau.S, fuss: Vector3, hoch: float, dick: float, farbe: Color) -> void:
	var y := 0.0
	for teil in [[0.38, 1.0, 0.74], [0.34, 0.68, 0.42]]:
		var h: float = float(teil[0]) * hoch
		s.t(Stil3D.zylinder(dick * float(teil[2]), dick * float(teil[1]), h, 8), farbe, fuss + Vector3(0, y + h * 0.5, 0))
		y += h
	s.t(Stil3D.kegel(dick * 0.4, hoch - y, 8), farbe.lerp(_p("geist"), 0.35), fuss + Vector3(0, (y + hoch) * 0.5, 0))
