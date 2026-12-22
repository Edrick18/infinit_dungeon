extends RefCounted
## Der Kettenschmied (großer Boss, Ebene 45): gedrungener Basaltriese, schief
## auf seinen Hammerarm gestützt. Im Bauch brennt die Esse, ein Amboss ist
## die Schulterplatte, links hält ein kurzer Greifarm die Glutkette.
## Arena: Schmiedekrater, Mittelstück Esse mit Schlot und Ketten.
##
## Silhouette: Hammerblock am Boden rechts, Amboss oben links, dazwischen das
## runde Feuerloch. Glieder: kopf, arm_r (Hammer), arm_l > kette.

const GROESSE := 1.12
const ANIM := "boss_schmied"
const GRAD := PI / 180.0

## Angriff: Hammer über Kopf und auf den Boden; Phase: Amboss-Schlag mit
## Nachbeben. Die Kette pendelt gegen den Greifarm.
const PROFIL := {
	"kopf": {"idle": [1, 5.0, 0.22, 0.0, 0], "geh": [2, 4.0, 1.2, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.3, Vector3(-12, 0, 0)], [0.46, Vector3(12, 0, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-10, 0, -8)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-16, 0, 0)], [0.7, Vector3(-16, 0, 0)], [0.82, Vector3(14, 0, 0)],
			[1.3, Vector3.ZERO]]},
	"arm_r": {"geh": [0, 5.0, 1.2, 0.0, 1],
		"angriff": [[0.0, Vector3.ZERO], [0.3, Vector3(-150, 0, -8)], [0.37, Vector3(-150, 0, -8)], [0.46, Vector3(-9, 0, 0)],
			[0.58, Vector3(-9, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-5, 0, 5)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-162, 0, 0)], [0.7, Vector3(-162, 0, 0)], [0.82, Vector3(-9, 0, 0)],
			[1.0, Vector3(-9, 0, 0)], [1.3, Vector3.ZERO]]},
	"arm_l": {"idle": [0, 3.0, 0.45, 0.0, 0], "geh": [0, 7.0, 1.2, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.3, Vector3(14, 0, 0)], [0.46, Vector3(-26, 0, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-8, 0, -12)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-46, 0, -8)], [0.7, Vector3(-46, 0, -8)], [0.82, Vector3(6, 0, 0)],
			[1.3, Vector3.ZERO]]},
	"kette": {"idle": [2, 7.0, 0.45, 0.9, 0], "geh": [0, 14.0, 1.2, 0.6, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.3, Vector3(-22, 0, 0)], [0.46, Vector3(34, 0, 0)], [0.64, Vector3(-14, 0, 0)],
			[0.9, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.1, Vector3(16, 0, 14)], [0.28, Vector3(-9, 0, -8)], [0.5, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(42, 0, 0)], [0.7, Vector3(46, 0, 0)], [0.86, Vector3(-24, 0, 0)],
			[1.08, Vector3(10, 0, 0)], [1.35, Vector3.ZERO]]},
	"wurzel": {"geh": [2, 3.0, 1.2, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.3, Vector3(-4, 0, 3)], [0.46, Vector3(5, 0, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-3, 0, 0)], [0.4, Vector3.ZERO]]},
	"hub": {"phase": [[0.0, Vector3.ZERO], [0.7, Vector3(0.05, 0, 0.02)], [0.83, Vector3(-0.02, 0.05, -0.07)],
		[1.1, Vector3.ZERO]]},
}

const POSEN := {"woge": "phase", "ruf": "phase", "segen": "phase",
	# Hammerblock und Greifarm vor das Feuerloch.
	"panzer": {
		"arm_r": [[0.0, Vector3.ZERO], [0.28, Vector3(-32, 0, -34)], [0.95, Vector3(-32, 0, -34)], [1.25, Vector3.ZERO]],
		"arm_l": [[0.0, Vector3.ZERO], [0.28, Vector3(-20, 28, 0)], [0.95, Vector3(-20, 28, 0)], [1.25, Vector3.ZERO]],
		"kette": [[0.0, Vector3.ZERO], [0.28, Vector3(20, 0, 0)], [0.95, Vector3(20, 0, 0)], [1.25, Vector3.ZERO]],
		"kopf": [[0.0, Vector3.ZERO], [0.28, Vector3(14, 0, 0)], [0.95, Vector3(14, 0, 0)], [1.25, Vector3.ZERO]]}}

## Schmiedekrater: dunkler Basalt, Glutadern, dichte Funken.
const STIL := {
	"misch": {"boden": ["hoelle_boden", 0.7], "wand": ["hoelle_wand", 0.75], "deckel": ["hoelle_deckel", 0.75],
		"moos": ["hoelle_moos", 0.8], "fuge": ["flamme", 0.9], "funke": ["glut", 0.55], "nebel": ["hoelle_nebel", 0.8],
		"tief": ["hoelle_tief", 0.8], "laterne": ["flamme", 0.35], "licht": ["flamme", 0.34], "ambient": ["hoelle_nebel", 0.22]},
	"mal": {"licht_energie": 1.05, "ambient_energie": 0.95, "fackel_anteil": 1.3, "partikel_menge": 1.9},
	"plus": {"risse": 0.34, "streu_anteil": 0.1, "wand_zacken": 0.2, "laterne_flackern": 0.35, "vignette_plus": 0.08},
	"setze": {"partikel": "glut", "saeule": "hoellenpfeiler"},
	"kronen": ["glutschlot", "obsidianzacken"],
	"streu": ["lavaspalt", "lavaspalt", "truemmer"],
}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	var leit: Color = k.get("leit", _p("flamme"))
	var kern := _p("glut")
	var stein := _p("hoelle_wand").lerp(_p("stein_dunkel"), 0.12)
	var eisen := _p("eisen") * 0.72
	var dunkel := _p("eisen") * 0.46
	var leder := _p("leder") * 0.95
	var messing := _p("messing") * 0.92
	var leer := _p("schwarz")
	pu.meta("wippen", 0.008).meta("drehung", 0.0).meta("hat_krone", true)
	var r := KreaturenBau.S.new(pu.rumpf)
	# Beine: kurz und breit, eisenbeschlagene Stiefel
	for s: float in [-1.0, 1.0]:
		var x := 0.27 * s
		r.fasen(Vector3(0.31, 0.17, 0.42), dunkel, Vector3(x, 0.085, 0.07), Vector3(0, 13.0 * s, 0), true, 0.0, 0.045)
		r.fasen(Vector3(0.27, 0.05, 0.1), messing, Vector3(x + 0.035 * s, 0.13, 0.245), Vector3(0, 13.0 * s, 0), false, 0.0, 0.015)
		r.strebe(Vector3(x, 0.15, 0.02), Vector3(0.2 * s, 0.46, 0), 0.15, 0.17, stein)
	# Rumpf, aus der Hüfte auf den Hammer geneigt
	var huefte := Vector3(0, 0.42, 0)
	var neig := Basis.from_euler(Vector3(5, 0, -7) * GRAD)
	var teil := pu.teilsatz()
	var t := KreaturenBau.S.new(teil, huefte)
	t.tb(Stil3D.zylinder(0.47, 0.4, 0.46, 12), eisen, Basis.from_scale(Vector3(1, 1, 0.88)), Vector3(0, 0.7, 0))
	t.tb(Stil3D.zylinder(0.485, 0.485, 0.07, 12), messing, Basis.from_scale(Vector3(1, 1, 0.88)), Vector3(0, 0.93, 0))
	t.tb(Stil3D.zylinder(0.43, 0.43, 0.08, 12), leder, Basis.from_scale(Vector3(1, 1, 0.88)), Vector3(0, 0.47, 0))
	t.t(Stil3D.kugel(0.52, 0.62, 12), stein, Vector3(0, 1.05, -0.06), Vector3(12, 0, 0))
	# Schürze unter dem Feuerloch
	t.fasen(Vector3(0.44, 0.3, 0.05), leder, Vector3(0, 0.35, 0.4), Vector3(-8, 0, 0), true, 0.0, 0.015)
	for s: float in [-1.0, 1.0]:
		t.fasen(Vector3(0.22, 0.26, 0.05), leder * 0.86, Vector3(0.3 * s, 0.37, 0.32), Vector3(-8, 42.0 * s, 0), true, 0.0, 0.015)
	# Feuerloch mit Gitter
	var esse := Vector3(0, 0.72, 0.4)
	t.t(Stil3D.zylinder(0.25, 0.25, 0.09, 14), leer, esse, Vector3(84, 0, 0), false)
	t.t(Stil3D.kugel(0.222, 0.09, 12), leit, esse + Vector3(0, 0, 0.03), Vector3(84, 0, 0), false, 0.45)
	t.t(Stil3D.kugel(0.14, 0.1, 10), kern, esse + Vector3(0, -0.055, 0.045), Vector3(84, 0, 0), false, 1.0)
	t.ring(0.25, 0.045, dunkel, esse + Vector3(0, 0, 0.05), Vector3(0, 0.1, 1), true)
	for i in 3:
		var x := (i - 1) * 0.12
		var h := 0.44 if i == 1 else 0.37
		t.strebe(esse + Vector3(x, -h * 0.5, 0.09), esse + Vector3(x, h * 0.5, 0.08), 0.022, 0.022, dunkel, true)
	for i in 6:  # Nieten
		var w := TAU * i / 6.0 + 0.52
		t.t(Stil3D.kugel(0.028, -1.0, 6), messing, esse + Vector3(cos(w) * 0.25, sin(w) * 0.25, 0.09), Vector3.ZERO, false)
	# Amboss als Schulterplatte, mit Riemen über die Brust
	var am := Vector3(-0.55, 1.36, -0.03)
	var kipp := Vector3(0, 8, 13)
	var ab := Basis.from_euler(kipp * GRAD)
	t.fasen(Vector3(0.34, 0.09, 0.32), eisen, am + ab * Vector3(0, -0.16, 0), kipp, true, 0.0, 0.025)
	t.fasen(Vector3(0.2, 0.12, 0.2), dunkel, am + ab * Vector3(0, -0.07, 0), kipp, true, 0.0, 0.025)
	t.fasen(Vector3(0.5, 0.15, 0.29), eisen * 1.2, am + ab * Vector3(0.02, 0.05, 0), kipp, true, 0.0, 0.025)
	t.tb(Stil3D.kegel(0.095, 0.32, 8), eisen * 1.2, ab * KreaturenBau._zu(Vector3(-1, 0.12, 0)), am + ab * Vector3(-0.37, 0.05, 0))
	t.fasen(Vector3(0.3, 0.02, 0.09), leit, am + ab * Vector3(0.05, 0.13, 0), kipp, false, 0.45, 0.006)  # glühendes Eisen
	# Kurzer Schlot auf dem Rücken
	var so := Vector3(0.17, 1.42, -0.32)
	var sb := Basis.from_euler(Vector3(-16, 0, -10) * GRAD)
	t.tb(Stil3D.zylinder(0.115, 0.15, 0.42, 10), dunkel, sb, so)
	t.tb(Stil3D.zylinder(0.15, 0.15, 0.07, 10), messing, sb, so + sb * Vector3(0, 0.2, 0))
	t.tb(Stil3D.zylinder(0.095, 0.095, 0.02, 10), kern, sb, so + sb * Vector3(0, 0.235, 0), false, 1.0)
	pu.uebernehmen(teil, Transform3D(neig, huefte))
	# Kopf: Schmiedemaske mit Glutschlitz, Bart aus Ketten
	var kg := huefte + neig * (Vector3(0, 1.2, 0.3) - huefte)
	var kopf := KreaturenBau.S.new(pu.glied("kopf", kg), kg)
	var kc := kg + Vector3(0, 0.1, 0.15)
	kopf.t(Stil3D.kugel(0.2, 0.36, 12), eisen, kc + Vector3(0, 0.03, -0.05))
	kopf.fasen(Vector3(0.33, 0.27, 0.16), eisen * 1.15, kc + Vector3(0, -0.01, 0.07), Vector3(8, 0, 0), true, 0.0, 0.05)
	kopf.fasen(Vector3(0.38, 0.06, 0.16), dunkel, kc + Vector3(0, 0.105, 0.1), Vector3(8, 0, 0), true, 0.0, 0.02)
	kopf.t(Stil3D.box(0.25, 0.062, 0.03), leer, kc + Vector3(0, 0.035, 0.146), Vector3(8, 0, 0), false)
	for s: float in [-1.0, 1.0]:
		kopf.t(Stil3D.box(0.085, 0.036, 0.03), kern, kc + Vector3(0.062 * s, 0.034, 0.155), Vector3(8, 0, 12.0 * s), false, 1.0)
		kopf.t(Stil3D.kugel(0.03, -1.0, 6), messing, kc + Vector3(0.165 * s, 0.03, 0.09), Vector3.ZERO, false)
	for i in 3:
		var x := (i - 1) * 0.1
		var reihen := 2 if i == 1 else 1
		for j in reihen:
			kopf.ring(0.045, 0.018, eisen * 1.3, kc + Vector3(x, -0.165 - j * 0.064, 0.14 + 0.01 * j),
				Vector3.BACK if j % 2 == 0 else Vector3(1, 0, 0.35), true)
	# Hammerarm: der Block steht am Boden
	var gr := huefte + neig * (Vector3(0.53, 1.1, 0.0) - huefte)
	var ar := KreaturenBau.S.new(pu.glied("arm_r", gr), gr)
	var er := gr + Vector3(0.24, -0.26, 0.02)
	var hm := Vector3(1.0, 0.25, 0.16)
	var quer := Vector3(0, 58, 0)  # Kopf schräg gestellt: von vorn und oben als Hammer zu lesen
	var hb := Basis.from_euler(quer * GRAD)
	var stiel := hm + Vector3(-0.03, 0.2, -0.02)
	ar.t(Stil3D.kugel(0.225, 0.38, 12), stein, gr + Vector3(0.04, 0.02, 0), Vector3(0, 0, -20))
	ar.strebe(gr + Vector3(0.05, -0.05, 0), er, 0.15, 0.13, stein)
	ar.strebe(er, stiel, 0.145, 0.105, eisen)
	ar.ring(0.135, 0.035, messing, er.lerp(stiel, 0.12), stiel - er, true)
	ar.fasen(Vector3(0.4, 0.44, 0.56), eisen, hm + Vector3(0, -0.01, 0), quer, true, 0.0, 0.06)
	ar.fasen(Vector3(0.43, 0.07, 0.24), messing, hm + Vector3(0, 0.205, 0), quer, true, 0.0, 0.02)
	for s: float in [-1.0, 1.0]:  # Schlagflächen und glühende Kerben davor
		ar.fasen(Vector3(0.5, 0.5, 0.18), dunkel, hm + hb * Vector3(0, 0, 0.35 * s), quer, true, 0.0, 0.055)
		ar.t(Stil3D.box(0.425, 0.455, 0.045), leit, hm + hb * Vector3(0, -0.005, 0.19 * s), quer, false, 0.45)
		for zug in [[-0.05, 0.05, 40.0, 0.24], [0.07, -0.05, -48.0, 0.17]]:  # Glutriss in der Fläche
			ar.tb(Stil3D.box(zug[3], 0.05, 0.02), leit, hb * Basis.from_euler(Vector3(0, 0, zug[2]) * GRAD),
				hm + hb * Vector3(zug[0], zug[1], 0.437 * s), false, 0.5)
	# Greifarm mit Zange
	var gl := huefte + neig * (Vector3(-0.53, 1.06, 0.06) - huefte)
	var al := KreaturenBau.S.new(pu.glied("arm_l", gl), gl)
	var el := gl + Vector3(-0.22, -0.2, 0.08)
	var hl := gl + Vector3(-0.17, -0.29, 0.38)
	al.strebe(gl, el, 0.14, 0.115, stein)
	al.t(Stil3D.kugel(0.125, -1.0, 10), messing, el)
	al.strebe(el, hl, 0.09, 0.115, eisen)
	for i in 3:
		var w := deg_to_rad(90.0 + i * 120.0)
		var raus := Vector3(cos(w), sin(w), 0)
		al.strebe(hl + raus * 0.07, hl + raus * 0.13 + Vector3(0, 0, 0.11), 0.04, 0.034, dunkel)
		al.strebe(hl + raus * 0.13 + Vector3(0, 0, 0.11), hl + raus * 0.045 + Vector3(0, 0, 0.22), 0.034, 0.014, dunkel)
	# Glutkette: oben Eisen, unten weißglühend, Haken über dem Boden
	var kk := hl + Vector3(0, -0.01, 0.13)
	var ke := KreaturenBau.S.new(pu.glied("kette", kk, Vector3.ZERO, "arm_l"), kk)
	var y := kk.y
	var glieder_zahl := 6
	for i in glieder_zahl:
		var an := float(i) / (glieder_zahl - 1)
		ke.ring(0.062, 0.023, (eisen * 1.2).lerp(leit, an), Vector3(kk.x, y - 0.03 - i * 0.084, kk.z),
			Vector3.BACK if i % 2 == 0 else Vector3.RIGHT, true, an * 0.45)
	var ende := y - 0.03 - glieder_zahl * 0.084 - 0.045
	ke.t(Stil3D.kugel(0.095, 0.17, 10), leit, Vector3(kk.x, ende, kk.z), Vector3.ZERO, true, 0.55)
	for i in 4:
		var w := TAU * i / 4.0 + 0.4
		ke.tb(Stil3D.kegel(0.036, 0.1, 6), leit, KreaturenBau._zu(Vector3(sin(w), 0.1, cos(w))),
			Vector3(kk.x + sin(w) * 0.12, ende, kk.z + cos(w) * 0.12), true, 0.45)
	pu.meta("anker_kopf", kc + Vector3(0, 0.24, 0) - kg).meta("anker_kopf_glied", "kopf")
	pu.meta("anker_ruecken", Vector3(0.05, 1.05, -0.5)).meta("brust_y", 0.75).meta("ring_faktor", 1.5)


# --- Mittelstück -------------------------------------------------------------------

## Esse: Herd mit breitem Feuermaul, Rauchfang und Schlot; links und rechts
## Galgen mit Ketten und glühenden Barren, davor zwei Glutrinnen.
static func mittelstueck(stil: Dictionary) -> Bausatz:
	var b := Bausatz.new()
	b.sparsam = true
	var s := KreaturenBau.S.new(b)
	var leit: Color = stil.get("leit", _p("flamme"))
	var kern := _p("glut")
	var stein: Color = _p("hoelle_boden").lerp(stil.get("wand", _p("hoelle_wand")), 0.4) * 0.86
	var tief := stein.darkened(0.35)
	var eisen := _p("eisen") * 0.6
	var messing := _p("messing") * 0.85
	var leer := _p("schwarz")
	# Sockel und Herd
	s.fasen(Vector3(4.6, 0.4, 2.3), tief, Vector3(0, 0.2, -0.1), Vector3.ZERO, true, 0.0, 0.08)
	for q: float in [-1.0, 1.0]:
		s.fasen(Vector3(0.95, 2.1, 1.7), stein, Vector3(1.6 * q, 1.4, -0.35), Vector3(0, 0, -2.0 * q), true, 0.0, 0.1)
		s.fasen(Vector3(1.08, 0.26, 1.85), tief, Vector3(1.6 * q, 0.55, -0.32), Vector3.ZERO, true, 0.0, 0.06)
		s.fasen(Vector3(0.2, 1.7, 0.12), eisen, Vector3(1.22 * q, 1.45, 0.54), Vector3(0, 0, -2.0 * q), true, 0.0, 0.03)
	# Feuermaul
	s.t(Stil3D.box(2.4, 1.9, 0.1), leer, Vector3(0, 1.4, -0.75), Vector3.ZERO, false)
	s.t(Stil3D.box(2.3, 0.36, 1.2), eisen, Vector3(0, 0.78, -0.2))
	for i in 7:  # Kohlen
		var x := (i - 3) * 0.33
		s.t(Stil3D.kugel(0.24 - 0.03 * (i % 2), -1.0, 8), kern if i % 2 == 0 else leit,
			Vector3(x, 1.03 + 0.05 * (i % 3), -0.1 - 0.12 * (i % 2)),
			Vector3(i * 40.0, i * 25.0, 0), false, 0.7 if i % 2 == 0 else 0.4)
	for flamme in [[-0.75, 0.75, 9.0, 0.2], [-0.32, 1.15, -6.0, 0.27], [0.18, 0.95, 5.0, 0.24], [0.7, 0.7, -9.0, 0.19]]:
		s.t(Stil3D.kegel(flamme[3], flamme[1], 8), leit, Vector3(flamme[0], 1.1 + flamme[1] * 0.5, -0.4), Vector3(0, 0, flamme[2]),
			false, 0.45)
		s.t(Stil3D.kegel(flamme[3] * 0.55, flamme[1] * 0.62, 8), kern, Vector3(flamme[0], 1.1 + flamme[1] * 0.33, -0.22),
			Vector3(0, 0, flamme[2]), false, 1.0)
	# Sturz, Rauchfang, Schlot
	s.fasen(Vector3(3.9, 0.42, 1.95), eisen, Vector3(0, 2.6, -0.32), Vector3.ZERO, true, 0.0, 0.08)
	for i in 5:
		s.t(Stil3D.kugel(0.09, -1.0, 6), messing, Vector3((i - 2) * 0.8, 2.6, 0.67))
	var viereck := Basis.from_euler(Vector3(0, 45, 0) * GRAD)
	s.tb(Stil3D.zylinder(0.72, 1.75, 1.15, 4), stein, Basis.from_scale(Vector3(1.25, 1, 0.68)) * viereck, Vector3(0, 3.36, -0.35))
	s.tb(Stil3D.zylinder(0.6, 0.72, 1.3, 4), tief, Basis.from_scale(Vector3(1.25, 1, 0.9)) * viereck, Vector3(0, 4.45, -0.4))
	s.fasen(Vector3(1.4, 0.22, 1.05), eisen, Vector3(0, 4.98, -0.4), Vector3.ZERO, true, 0.0, 0.05)
	s.t(Stil3D.box(0.9, 0.08, 0.6), leit, Vector3(0, 5.1, -0.4), Vector3.ZERO, false, 1.0)
	for riss in [[-0.35, 3.45, 24.0, 0.7], [-0.16, 3.95, -20.0, 0.5], [0.42, 3.2, -30.0, 0.5]]:
		s.t(Stil3D.box(0.08, riss[3], 0.12), leit, Vector3(riss[0], riss[1], 0.52 - (riss[1] - 2.9) * 0.62),
			Vector3(-36, 0, riss[2]), false, 0.45)
	# Glutrinnen vom Herd nach vorn
	for q: float in [-1.0, 1.0]:
		s.fasen(Vector3(0.5, 0.2, 1.5), eisen, Vector3(0.75 * q, 0.47, 0.75), Vector3(12, 10.0 * q, 0), true, 0.0, 0.04)
		s.fasen(Vector3(0.3, 0.12, 1.52), leit, Vector3(0.75 * q, 0.54, 0.77), Vector3(12, 10.0 * q, 0), false, 0.45, 0.03)
		s.t(Stil3D.zylinder(0.52, 0.58, 0.07, 12), leit, Vector3(0.95 * q, 0.035, 1.55), Vector3.ZERO, false, 0.45)
		s.t(Stil3D.zylinder(0.32, 0.32, 0.08, 10), kern, Vector3(0.95 * q, 0.045, 1.58), Vector3.ZERO, false, 0.95)
	# Galgen mit Ketten; links ein glühender Barren, rechts ein Haken
	for q: float in [-1.0, 1.0]:
		var x := 3.12 * q
		var z := 0.35
		var hoch := 3.35 if q < 0.0 else 2.9
		s.fasen(Vector3(0.6, 0.3, 0.6), tief, Vector3(x, 0.15, z), Vector3.ZERO, true, 0.0, 0.06)
		s.strebe(Vector3(x, 0.2, z), Vector3(x, hoch, z), 0.13, 0.11, eisen)
		s.strebe(Vector3(x + 0.22 * q, hoch - 0.05, z), Vector3(x - 0.7 * q, hoch - 0.05, z + 0.12), 0.1, 0.08, eisen)
		s.strebe(Vector3(x, hoch - 0.7, z), Vector3(x - 0.45 * q, hoch - 0.1, z + 0.08), 0.06, 0.06, eisen)
		var kette := Vector3(x - 0.58 * q, hoch - 0.2, z + 0.12)
		var zahl := 7
		for i in zahl:
			var an := clampf((float(i) - 2.0) / 4.0, 0.0, 1.0)
			s.ring(0.1, 0.034, (eisen * 1.4).lerp(leit, an), kette + Vector3(0, -i * 0.145, 0),
				Vector3.BACK if i % 2 == 0 else Vector3.RIGHT, true, an * 0.45)
		var unten := kette + Vector3(0, -zahl * 0.145, 0)
		if q < 0.0:
			s.fasen(Vector3(0.62, 0.2, 0.24), leit, unten + Vector3(0, -0.06, 0), Vector3(0, 12, -8), true, 0.5, 0.05)
		else:
			var haken := [Vector3(0, 0.05, 0), Vector3(0, -0.18, 0), Vector3(0.2, -0.25, 0), Vector3(0.27, -0.05, 0)]
			for i in 3:
				var a: Vector3 = haken[i]
				var e: Vector3 = haken[i + 1]
				s.strebe(unten + a, unten + e, 0.055, 0.055 if i < 2 else 0.0, leit, true, false, 0.45)
	return b
