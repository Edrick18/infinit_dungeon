extends RefCounted
## Wurzelvater (Gelehrten-Boss, Ebene 90) und seine Arena, der tote Riesenbaum.
##
## Ein lebender Baumstumpf, breiter als hoch: Er läuft auf seinen Wurzeln, das
## Gesicht sitzt in der Rinde (Wurzelbart, Moos in der Leitfarbe), oben die
## Schnittfläche mit Jahresringen und eine Krone aus kahlen Ästen. Links eine
## Wurzelklaue, rechts ein ganzer Stamm als Rammbock.

const GROESSE := 1.0
const ANIM := "boss_wurzel"

## Drehpunkt des Stumpfs über den Wurzelbeinen.
const HUEFTE := Vector3(0.0, 0.3, 0.0)

## Wurzelbeine: Winkel (0 = vorn, Grad), Reichweite, Dicke.
const BEINE := [[34.0, 0.8, 0.13], [-38.0, 0.84, 0.14], [82.0, 0.98, 0.15], [-86.0, 0.96, 0.14], [132.0, 0.88, 0.13],
	[-134.0, 0.9, 0.14], [180.0, 0.78, 0.12]]

## Äste der Krone: Dicke, Punkte, Zweige [Nummer des Punkts, Spitze].
const AESTE := [
	[0.095, [Vector3(-0.27, 0.88, -0.08), Vector3(-0.52, 1.08, -0.12), Vector3(-0.68, 1.32, -0.1), Vector3(-0.64, 1.58, -0.04)],
		[[1, Vector3(-0.92, 1.18, 0.02)], [2, Vector3(-0.93, 1.5, -0.12)]]],
	[0.09, [Vector3(0.27, 0.88, -0.08), Vector3(0.48, 1.12, -0.14), Vector3(0.73, 1.28, -0.12), Vector3(0.8, 1.54, -0.04)],
		[[1, Vector3(0.47, 1.45, -0.2)], [2, Vector3(1.04, 1.3, 0.02)]]],
	[0.075, [Vector3(-0.12, 0.88, -0.27), Vector3(-0.2, 1.16, -0.36), Vector3(-0.1, 1.38, -0.42), Vector3(-0.2, 1.6, -0.4)],
		[[1, Vector3(-0.42, 1.42, -0.42)]]],
	[0.07, [Vector3(0.13, 0.88, -0.28), Vector3(0.12, 1.14, -0.4), Vector3(0.24, 1.36, -0.42), Vector3(0.2, 1.52, -0.36)],
		[[1, Vector3(0.0, 1.36, -0.3)]]],
]

const PROFIL := {
	"rumpf": {"idle": [2, 2.0, 0.4, 0.0, 0], "geh": [2, 6.0, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.26, Vector3(-6, -24, 0)], [0.34, Vector3(-6, -24, 0)], [0.46, Vector3(12, 26, 0)],
			[0.56, Vector3(12, 26, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-8, 0, 5)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-14, 0, 0)], [0.5, Vector3(-14, 0, 5)], [0.65, Vector3(-14, 0, -5)],
			[0.8, Vector3(-14, 0, 4)], [0.95, Vector3(12, 0, 0)], [1.3, Vector3.ZERO]]},
	"krone": {"idle": [2, 2.5, 0.4, 0.9, 0], "geh": [2, 5.0, 0.9, 1.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.26, Vector3(-6, 0, 0)], [0.48, Vector3(12, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-10, 0, 6)], [0.2, Vector3(6, 0, -4)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.4, Vector3(-8, 0, 0)], [0.52, Vector3(-8, 0, 12)], [0.64, Vector3(-8, 0, -12)],
			[0.76, Vector3(-8, 0, 12)], [0.95, Vector3(12, 0, 0)], [1.3, Vector3.ZERO]]},
	"arm_r": {"idle": [0, 3.0, 0.4, 0.5, 0], "geh": [0, 10.0, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.26, Vector3(26, 0, 6)], [0.34, Vector3(26, 0, 6)], [0.46, Vector3(-38, -14, 0)],
			[0.56, Vector3(-38, -14, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(0, 0, 12)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-80, 0, 14)], [0.8, Vector3(-80, 0, 14)], [0.95, Vector3(10, 0, 0)],
			[1.3, Vector3.ZERO]]},
	"arm_l": {"idle": [0, 4.0, 0.4, 3.6, 0], "geh": [0, 14.0, 0.9, PI, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.26, Vector3(-34, 0, -8)], [0.46, Vector3(18, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(0, 0, -14)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-110, 0, -16)], [0.8, Vector3(-110, 0, -16)], [0.95, Vector3(14, 0, 0)],
			[1.3, Vector3.ZERO]]},
	"wurzel": {"geh": [2, 3.0, 0.9, 1.4, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.26, Vector3(-3, 0, 0)], [0.46, Vector3(6, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-4, 0, 0)], [0.4, Vector3.ZERO]]},
	"hub": {"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(0.03, -0.02, 0.05)], [0.8, Vector3(0.03, -0.02, 0.05)],
		[0.95, Vector3(0.0, 0.05, -0.07)], [1.3, Vector3.ZERO]]},
}

## Panzer-Pose: der Rammbock legt sich quer vor das Gesicht, die Klaue dazu.
const POSEN := {"panzer": {
	"rumpf": [[0.0, Vector3.ZERO], [0.25, Vector3(6, 0, 0)], [0.95, Vector3(6, 0, 0)], [1.25, Vector3.ZERO]],
	"arm_r": [[0.0, Vector3.ZERO], [0.25, Vector3(0, -58, 0)], [0.95, Vector3(0, -58, 0)], [1.25, Vector3.ZERO]],
	"arm_l": [[0.0, Vector3.ZERO], [0.25, Vector3(-38, 44, 0)], [0.95, Vector3(-38, 44, 0)], [1.25, Vector3.ZERO]],
	"hub": [[0.0, Vector3.ZERO], [0.25, Vector3(-0.02, 0.04, -0.06)], [0.95, Vector3(-0.02, 0.04, -0.06)],
		[1.25, Vector3.ZERO]]}}

## Toter Riesenbaum: überwucherter dunkler Waldboden, Moos auf Wänden und
## Deckeln, grünes Irrlicht; Wurzeln, Farn und Pilze am Boden.
const STIL := {
	"plus": {"risse": 0.2, "moos_wand": 0.4, "moos_deckel": 0.4, "bewuchs": 0.6, "streu_anteil": 0.1, "vignette_plus": 0.08},
	"misch": {"boden": ["leder", 0.4], "wand": ["leder", 0.4], "deckel": ["wald_moos", 0.35], "moos": ["moos", 0.5],
		"fuge": ["moos", 0.7], "tief": ["wald_tief", 0.7], "nebel": ["wald_nebel", 0.75], "funke": ["wald_funke", 0.7],
		"licht": ["farn", 0.12], "ambient": ["wald_moos", 0.2]},
	"mal": {"licht_energie": 0.92, "fackel_anteil": 0.6, "partikel_menge": 1.2},
	"setze": {"partikel": "irrlicht"},
	"streu": ["wurzel", "wurzel", "farn", "pilzgruppe", "wurzel"],
}


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	pu.meta("wippen", 0.008).meta("drehung", 8.0).meta("hat_krone", true)
	var leit: Color = k.get("leit", Stil3D.farbe("moos"))
	var rinde := Stil3D.farbe("braun").lerp(Stil3D.farbe("stein_dunkel"), 0.3) * 0.86
	var dunkel := rinde.darkened(0.3)
	var kern := Stil3D.farbe("holz_hell").lerp(Stil3D.farbe("knochen"), 0.4)
	_beine(pu, rinde, dunkel)
	_stumpf(pu, rinde, dunkel, kern, leit)
	_krone(pu, rinde, dunkel, leit)
	_klaue(pu, rinde, dunkel, leit)
	_ramme(pu, rinde, dunkel, kern, leit)
	pu.meta("anker_kopf", Vector3(0, 0.98, 0.0) - HUEFTE).meta("anker_kopf_glied", "rumpf")
	pu.meta("anker_ruecken", Vector3(0, 0.7, -0.5)).meta("brust_y", 0.3).meta("ring_faktor", 1.35)


## Punkt rund um die Hochachse: Winkel in Grad (0 = vorn), Abstand, Höhe.
static func _rund(winkel: float, r: float, y: float) -> Vector3:
	var w := deg_to_rad(winkel)
	return Vector3(sin(w) * r, y, cos(w) * r)


## Wurzelbeine: dick aus dem Stumpf, Knie nach oben, Spitze in den Boden.
static func _beine(pu: Gliederpuppe, rinde: Color, dunkel: Color) -> void:
	var r := KreaturenBau.S.new(pu.rumpf)
	r.t(_gerade(Stil3D.zylinder(0.46, 0.4, 0.2, 12)), dunkel, Vector3(0, 0.24, 0))
	for i in BEINE.size():
		var w := float(BEINE[i][0])
		var weit := float(BEINE[i][1])
		var dick := float(BEINE[i][2])
		var knie := _rund(w + 5.0, weit * 0.66, 0.27)
		var farbe := rinde if i % 2 == 0 else rinde.darkened(0.12)
		_strebe(r, _rund(w, 0.34, 0.3), knie, dick * 1.15, dick * 0.9, farbe)
		r.t(Stil3D.kugel(dick * 0.98, -1.0, 8), farbe, knie)
		_strebe(r, knie, _rund(w - 3.0, weit, 0.035), dick * 0.88, dick * 0.36, farbe)
		_strebe(r, _rund(w - 3.0, weit * 0.96, 0.05), _rund(w - 14.0, weit * 1.16, 0.0), dick * 0.4, 0.012, farbe)
		_strebe(r, _rund(w + 3.0, weit * 0.84, 0.1), _rund(w + 17.0, weit * 1.02, 0.0), dick * 0.36, 0.012, dunkel)


static func _stumpf(pu: Gliederpuppe, rinde: Color, dunkel: Color, kern: Color, leit: Color) -> void:
	var s := KreaturenBau.S.new(pu.glied("rumpf", HUEFTE), HUEFTE)
	var schwarz := Stil3D.farbe("schwarz")
	s.t(_gerade(Stil3D.zylinder(0.47, 0.54, 0.7, 14)), rinde, Vector3(0, 0.6, 0))
	# Rindenrippen: hinten und seitlich, die Enden stehen als Splitter hoch
	for i in 10:
		var w := 62.0 + 236.0 * float(i) / 9.0
		var hoch := 0.98 + 0.05 * float((i * 3) % 4)
		var farbe := rinde if i % 2 == 0 else rinde.darkened(0.14)
		_strebe(s, _rund(w, 0.52, 0.2), _rund(w + 4.0, 0.44, hoch - 0.12), 0.135, 0.11, farbe)
		_strebe(s, _rund(w + 4.0, 0.44, hoch - 0.13), _rund(w + 5.0, 0.45, hoch + 0.07), 0.11, 0.0, farbe)
	# Schnittfläche mit Jahresringen
	for i in 4:
		var ring_r := 0.43 - 0.11 * float(i)
		s.t(_gerade(Stil3D.zylinder(ring_r, ring_r, 0.03, 14)), kern if i % 2 == 0 else kern.darkened(0.25),
			Vector3(0.0, 0.955 + 0.006 * float(i), 0.0), Vector3.ZERO, false)
	# Gesicht: Stirnwulst, Höhlenaugen, Nasenknorren, Maul
	for v: float in [-1.0, 1.0]:
		s.auge(Vector3(0.19 * v, 0.72, 0.46), 0.095, {"hohl": true, "iris": leit, "iris_leuchten": 0.95, "seite": v,
			"glanz": false})
		_strebe(s, Vector3(0.05 * v, 0.76, 0.54), Vector3(0.37 * v, 0.88, 0.42), 0.075, 0.05, dunkel)
		# Schnurrbart aus zwei Wurzeln
		_strebe(s, Vector3(0.03 * v, 0.57, 0.6), Vector3(0.24 * v, 0.55, 0.58), 0.05, 0.045, rinde.lightened(0.1))
		_strebe(s, Vector3(0.23 * v, 0.555, 0.58), Vector3(0.4 * v, 0.38, 0.55), 0.045, 0.012, rinde.lightened(0.1))
	s.t(Stil3D.kugel(0.085, 0.2, 10), rinde.lightened(0.1), Vector3(0, 0.65, 0.55))
	s.t(Stil3D.kugel(0.25, 0.2, 12), schwarz, Vector3(0, 0.46, 0.37), Vector3.ZERO, false)
	for i in 5:  # Splitterzähne
		var x := -0.16 + 0.08 * float(i)
		s.t(_gerade(Stil3D.kegel(0.03, 0.1, 5)), kern,
			Vector3(x, 0.42 + 0.01 * float(i % 2), 0.6 - 1.2 * x * x), Vector3.ZERO, false)
	# Unterlippe und Moosbart: hinten eine dunkle, vorn eine helle Reihe
	s.strebe(Vector3(-0.24, 0.385, 0.5), Vector3(0.24, 0.385, 0.5), 0.05, 0.05, rinde.lightened(0.05), true, true)
	for i in 9:
		var x := -0.28 + 0.07 * float(i)
		var vorn := i % 2 == 1
		var lang := (0.33 if vorn else 0.37) - 2.2 * x * x
		s.t(_gerade(Stil3D.kegel(0.085, lang, 7)), leit.darkened(0.14 if vorn else 0.38), Vector3(x, 0.38 - lang * 0.5,
			(0.555 if vorn else 0.51) - 0.9 * x * x), Vector3(172, 0, 0), not vorn)
	# Rindenfurchen neben dem Gesicht
	for q: Array in [[-50.0, 0.3, 0.62], [-43.0, 0.5, 0.82], [47.0, 0.34, 0.6], [41.0, 0.24, 0.44], [54.0, 0.55, 0.84]]:
		_strebe(s, _rund(float(q[0]), 0.535, float(q[1])), _rund(float(q[0]) + 2.0, 0.505, float(q[2])), 0.016, 0.008, dunkel,
			false)
	# Moospolster auf dem Rand
	for q: Array in [[-70.0, 0.98, 0.15], [-110.0, 0.96, 0.12], [100.0, 1.0, 0.13], [160.0, 1.02, 0.15], [55.0, 0.93, 0.1]]:
		s.t(Stil3D.kugel(float(q[2]), float(q[2]) * 0.6, 8), leit.darkened(0.1), _rund(float(q[0]), 0.45, float(q[1])))


## Krone aus kahlen Ästen: zwei große seitlich, zwei kleinere hinten.
static func _krone(pu: Gliederpuppe, rinde: Color, dunkel: Color, leit: Color) -> void:
	var kg := Vector3(0, 0.95, -0.12)
	var s := KreaturenBau.S.new(pu.glied("krone", kg, Vector3.ZERO, "rumpf"), kg)
	for i in AESTE.size():
		var ast: Array = AESTE[i]
		var punkte: Array = ast[1]
		var r0 := float(ast[0])
		var farbe := rinde if i < 2 else dunkel
		for j in punkte.size() - 1:
			var ra := r0 * (1.0 - 0.27 * float(j))
			var ende := j == punkte.size() - 2
			_strebe(s, punkte[j], punkte[j + 1], ra, 0.01 if ende else r0 * (1.0 - 0.27 * float(j + 1)), farbe)
		for z: Array in ast[2]:  # Zweige: Ansatz (Nummer des Punkts), Spitze
			var spitze: Vector3 = z[1]
			_strebe(s, punkte[int(z[0])], spitze, r0 * 0.5, 0.01, farbe)
			s.t(Stil3D.kugel(0.034, -1.0, 6), leit, spitze, Vector3.ZERO, false, 0.6)


## Linker Arm: gewundene Wurzel mit vier Fingern.
static func _klaue(pu: Gliederpuppe, rinde: Color, dunkel: Color, leit: Color) -> void:
	var sg := Vector3(-0.5, 0.74, 0.08)
	var s := KreaturenBau.S.new(pu.glied("arm_l", sg, Vector3.ZERO, "rumpf"), sg)
	var ellbogen := Vector3(-0.88, 0.66, 0.16)
	var hand := Vector3(-0.92, 0.36, 0.38)
	s.t(Stil3D.kugel(0.13, -1.0, 8), rinde, sg)
	_strebe(s, sg, ellbogen, 0.115, 0.09, rinde)
	s.t(Stil3D.kugel(0.105, -1.0, 8), rinde.darkened(0.12), ellbogen)
	_strebe(s, ellbogen, hand, 0.09, 0.075, rinde.darkened(0.06))
	s.t(Stil3D.kugel(0.105, -1.0, 8), rinde, hand)
	s.t(Stil3D.kugel(0.09, 0.08, 8), leit.darkened(0.1), ellbogen + Vector3(0, 0.08, 0), Vector3.ZERO, false)
	for i in 4:
		var x := -0.105 + 0.07 * float(i)
		var f := hand + Vector3(x, -0.05, 0.06)
		var g := f + Vector3(x * 0.9, -0.08, 0.1)
		_strebe(s, f, g, 0.042, 0.034, dunkel)
		_strebe(s, g, g + Vector3(x * 0.1, -0.14, 0.03), 0.034, 0.006, dunkel)


## Rechter Arm: ein abgesägter Stamm als Rammbock, Schnittfläche nach vorn.
static func _ramme(pu: Gliederpuppe, rinde: Color, dunkel: Color, kern: Color, leit: Color) -> void:
	var sg := Vector3(0.52, 0.72, 0.04)
	var s := KreaturenBau.S.new(pu.glied("arm_r", sg, Vector3.ZERO, "rumpf"), sg)
	var hinten := Vector3(0.94, 0.7, -0.2)
	var vorn := Vector3(0.88, 0.42, 0.62)
	var d := (vorn - hinten).normalized()
	s.t(Stil3D.kugel(0.15, -1.0, 8), rinde, sg)
	_strebe(s, sg, Vector3(0.88, 0.66, 0.02), 0.14, 0.15, rinde.darkened(0.08))
	s.tb(_gerade(Stil3D.zylinder(0.24, 0.18, hinten.distance_to(vorn), 12)), rinde, KreaturenBau._zu(d), (hinten + vorn) * 0.5)
	s.tb(_gerade(Stil3D.zylinder(0.275, 0.275, 0.1, 12)), dunkel, KreaturenBau._zu(d), vorn - d * 0.12)
	for i in 3:
		var ring_r := 0.215 - 0.07 * float(i)
		s.tb(_gerade(Stil3D.zylinder(ring_r, ring_r, 0.03, 12)), kern if i % 2 == 0 else kern.darkened(0.25),
			KreaturenBau._zu(d), vorn + d * (0.018 + 0.006 * float(i)), false)
	s.tb(_gerade(Stil3D.kegel(0.15, 0.2, 7)), rinde.darkened(0.14), KreaturenBau._zu(-d), hinten - d * 0.09)
	_strebe(s, Vector3(0.98, 0.72, 0.1), Vector3(1.12, 0.92, 0.16), 0.05, 0.03, dunkel)  # Aststumpf
	s.t(Stil3D.kugel(0.13, 0.1, 8), leit.darkened(0.1), Vector3(0.92, 0.82, -0.02), Vector3(18, 0, 0), false)


## Zylinder und Kegel ohne Zwischenring: die Mantelfläche ist gerade, das
## spart ein Drittel der Dreiecke, zu sehen ist nichts.
static func _gerade(m: CylinderMesh) -> CylinderMesh:
	m.rings = 0
	return m


## Wie KreaturenBau.S.strebe (r0 bei a, r1 bei z), aber mit _gerade.
static func _strebe(s: KreaturenBau.S, a: Vector3, z: Vector3, r0: float, r1: float, farbe: Color, kontur := true) -> void:
	s.tb(_gerade(Stil3D.zylinder(r1, r0, a.distance_to(z), 8 if maxf(r0, r1) > 0.03 else 6)), farbe, KreaturenBau._zu(z - a),
		(a + z) * 0.5, kontur)


# --- Mittelstück -------------------------------------------------------------------

## Stränge des Riesenbaums: Dicke am Anfang und Ende, Punkte. Zuerst die zwei
## Wurzelbögen (gehen neben dem Kreis in den Boden), dann die kahlen Äste.
const STRAENGE := [
	[0.42, 0.24, [Vector3(-0.8, 1.25, -0.4), Vector3(-1.75, 1.85, 0.0), Vector3(-2.65, 1.5, 0.4), Vector3(-3.0, 0.65, 0.75),
		Vector3(-3.05, -0.15, 0.95)]],
	[0.4, 0.22, [Vector3(0.8, 1.1, -0.4), Vector3(1.6, 1.6, 0.05), Vector3(2.45, 1.38, 0.45), Vector3(2.85, 0.6, 0.75),
		Vector3(2.95, -0.15, 0.9)]],
	[0.48, 0.05, [Vector3(-0.35, 2.05, -1.0), Vector3(-1.15, 2.85, -0.95), Vector3(-2.15, 3.2, -0.75), Vector3(-2.75, 3.8, -0.6),
		Vector3(-3.2, 3.95, -0.5)]],
	[0.44, 0.05, [Vector3(0.4, 2.0, -1.0), Vector3(1.05, 2.95, -1.05), Vector3(1.95, 3.35, -0.9), Vector3(2.5, 4.1, -0.8)]],
	[0.2, 0.03, [Vector3(-1.15, 2.85, -0.95), Vector3(-1.2, 3.6, -0.85), Vector3(-0.8, 4.2, -0.8)]],
	[0.17, 0.03, [Vector3(-2.15, 3.2, -0.75), Vector3(-2.75, 2.95, -0.35), Vector3(-3.25, 3.15, -0.1)]],
	[0.19, 0.03, [Vector3(1.95, 3.35, -0.9), Vector3(2.75, 3.2, -0.55), Vector3(3.2, 3.55, -0.35)]],
	[0.15, 0.03, [Vector3(1.05, 2.95, -1.05), Vector3(0.75, 3.65, -0.9), Vector3(1.05, 4.2, -0.85)]],
]


## Toter Riesenbaum: gespaltener Stamm mit dunkler Höhle, zwei Wurzelbögen
## links und rechts, oben abgebrochen, kahle Äste. Die Rinde kommt aus der
## Wandfarbe der Karte, der Bewuchs aus ihrem Moos.
static func mittelstueck(stil: Dictionary) -> Bausatz:
	var b := Bausatz.new()
	var s := KreaturenBau.S.new(b)
	var leit := _stilfarbe(stil, "leit", "moos")
	var rinde := _stilfarbe(stil, "wand", "leder").lerp(Stil3D.farbe("braun"), 0.5) * 0.74
	var hell := rinde.lightened(0.09)
	var moos := _stilfarbe(stil, "moos", "moos_dunkel").lerp(leit, 0.35)
	var schwarz := Stil3D.farbe("schwarz")
	var mitte := Vector3(0, 0, -0.95)
	s.t(_gerade(BiomKulisse._zyl(0.88, 1.3, 2.5, 14)), rinde, mitte + Vector3(0, 1.25, 0))
	# Brettwurzeln und Rindenrippen; vorn bleibt der Spalt frei, hinten sieht
	# sie niemand
	for i in 8:
		var w := 40.0 + 31.0 * float(i % 4) if i < 4 else -40.0 - 31.0 * float(i % 4)
		var weit := 1.95 + 0.22 * float((i * 2) % 3)
		var farbe := rinde if i % 2 == 0 else hell
		_strebe(s, mitte + _rund(w, weit, -0.12), mitte + _rund(w + 3.0, 1.14, 0.95), 0.2, 0.36, farbe)
		_strebe(s, mitte + _rund(w + 3.0, 1.14, 0.9), mitte + _rund(w + 6.0, 0.8, 2.4), 0.36, 0.24, farbe)
		if i % 2 == 0:  # abgebrochener Rand: hohe Splitter
			_strebe(s, mitte + _rund(w + 6.0, 0.8, 2.35), mitte + _rund(w + 8.0, 0.74, 2.8 + 0.25 * float(i % 3)), 0.25, 0.02,
				farbe)
	# Spalt: Höhle mit grünem Schimmer am Grund, von zwei Wülsten eingefasst
	for q: Array in [[Vector3(0.74, 1.05, 0.24), Vector3(0, 0.88, 0.24), schwarz, 0.0],
			[Vector3(0.56, 0.6, 0.24), Vector3(0, 0.6, 0.28), leit.lerp(schwarz, 0.55), 0.3],
			[Vector3(0.5, 0.88, 0.24), Vector3(0, 1.03, 0.32), schwarz, 0.0]]:
		b.teil_t(BiomKulisse._kugel(1.0, 2.0, 10), q[2],
			Transform3D(Basis.from_scale(q[0] as Vector3), q[1] as Vector3), false, float(q[3]))
	for v: float in [-1.0, 1.0]:
		_strebe(s, Vector3(0.98 * v, -0.12, 0.62), Vector3(0.74 * v, 1.05, 0.32), 0.26, 0.23, hell)
		_strebe(s, Vector3(0.74 * v, 1.0, 0.32), Vector3(0.08 * v, 2.05, 0.02), 0.23, 0.17, hell)
	for i in STRAENGE.size():
		_strang(s, STRAENGE[i], rinde if i % 2 == 0 else hell)
	# Moos: Polster auf Bögen und Ästen, Bärte darunter
	for p: Vector3 in [Vector3(-1.75, 2.22, 0.0), Vector3(-2.65, 1.77, 0.4), Vector3(1.6, 1.95, 0.05), Vector3(2.45, 1.66, 0.45),
			Vector3(-1.2, 3.25, -0.95), Vector3(1.95, 3.6, -0.9)]:
		b.teil_t(BiomKulisse._kugel(0.36, 0.3, 8), moos, Transform3D(Basis(), p), false)
	for p: Vector3 in [Vector3(-1.45, 1.42, 0.0), Vector3(-1.85, 1.56, 0.12), Vector3(-2.3, 1.42, 0.28), Vector3(1.4, 1.3, 0.05),
			Vector3(1.85, 1.35, 0.2), Vector3(-1.7, 2.78, -0.85), Vector3(1.55, 2.95, -0.95), Vector3(2.35, 3.12, -0.75)]:
		var lang := 0.6 + 0.35 * absf(sin(p.x * 7.0))
		s.t(_gerade(Stil3D.kegel(0.13, lang, 5)), moos.darkened(0.12), p - Vector3(0, lang * 0.5, 0), Vector3(180, 0, 0), false)
	# Baumpilze am Stamm, schwach leuchtend
	for q: Array in [[Vector3(-0.72, 1.95, -0.12), 0.3], [Vector3(-0.86, 1.55, 0.05), 0.24], [Vector3(0.68, 2.05, -0.16), 0.26]]:
		b.teil_t(BiomKulisse._kugel(float(q[1]), 0.16, 8), Stil3D.farbe("kerze").lerp(leit, 0.45),
			Transform3D(Basis(), q[0] as Vector3), true, 0.35)
	return b


## Ein Strang aus Kegelstümpfen mit runden Gelenken: [Dicke, Dicke, Punkte].
static func _strang(s: KreaturenBau.S, strang: Array, farbe: Color) -> void:
	var punkte: Array = strang[2]
	var n := punkte.size() - 1
	for i in n:
		var ra := lerpf(float(strang[0]), float(strang[1]), float(i) / float(n))
		var rb := lerpf(float(strang[0]), float(strang[1]), float(i + 1) / float(n))
		_strebe(s, punkte[i], punkte[i + 1], ra, rb, farbe)
		if i > 0:
			s.t(BiomKulisse._kugel(ra * 1.02, -1.0, 8 if ra > 0.25 else 6), farbe, punkte[i], Vector3.ZERO, false)


## Farbe aus dem Arena-Stil; fehlt sie, die Palettenfarbe.
static func _stilfarbe(stil: Dictionary, schluessel: String, ersatz: String) -> Color:
	var f: Variant = stil.get(schluessel)
	return f if f is Color else Stil3D.farbe(ersatz)
