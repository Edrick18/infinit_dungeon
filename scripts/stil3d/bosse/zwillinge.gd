extends RefCounted
## Die Zwillingsglut, Ebene 105: der Glutzwilling. Schlanke gehörnte Gestalt aus
## erkaltender Schlacke, deren offene Rippen den glühenden Kern zeigen.
##
## Beide Zwillinge teilen sich den Leib (leib()): nur EIN großes Horn, das
## zweite ist abgebrochen, und eine erhobene Hand. innen = Seite dieser Hand
## (+1 = +X). Der Frostzwilling ist das Spiegelbild: Nebeneinander heben sie die
## Hände zueinander, und ihre Hörner ergeben zusammen ein Paar.

const GRAD := PI / 180.0
const GROESSE := 1.0
const ANIM := "boss_zwillinge"

## Beide holen mit der erhobenen Hand aus und stoßen das Element nach vorn; in
## der Phase reißen sie beide Arme hoch. Drehungen um y und z laufen beim
## Frostzwilling gespiegelt.
const PROFIL := {
	"arm_r": {"idle": [0, 4.0, 0.55, 0.0, 0], "geh": [0, 9.0, 1.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(-38, 0, 12)], [0.28, Vector3(-38, 0, 12)], [0.4, Vector3(46, 0, -14)],
			[0.75, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-16, 0, 12)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-34, 0, -8)], [0.9, Vector3(-34, 0, -8)], [1.3, Vector3.ZERO]]},
	"arm_l": {"idle": [0, 3.0, 0.55, 1.6, 0], "geh": [0, 18.0, 1.9, 3.1, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(28, 0, -10)], [0.28, Vector3(28, 0, -10)], [0.42, Vector3(-52, 0, 8)],
			[0.75, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-14, 0, -14)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-120, 0, -22)], [0.9, Vector3(-120, 0, -22)], [1.3, Vector3.ZERO]]},
	"kopf": {"idle": [1, 8.0, 0.17, 0.0, 0], "geh": [0, 3.0, 1.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-10, 0, 0)], [0.4, Vector3(14, 0, 0)], [0.75, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-12, 8, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-22, 0, 0)], [0.9, Vector3(-22, 0, 0)], [1.3, Vector3.ZERO]]},
	"schwanz": {"idle": [1, 12.0, 0.33, 0.0, 0], "geh": [1, 16.0, 1.0, 0.0, 0],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(0, 24, 0)], [0.6, Vector3(0, -24, 0)], [0.9, Vector3(0, 24, 0)],
			[1.3, Vector3.ZERO]]},
	"wurzel": {"geh": [0, 2.0, 1.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-6, 0, 0)], [0.4, Vector3(11, 0, 0)], [0.75, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-6, 0, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-6, 0, 0)], [0.9, Vector3(-6, 0, 0)], [1.3, Vector3.ZERO]]},
	"hub": {"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(0.05, -0.03, 0.05)], [0.9, Vector3(0.05, -0.03, 0.05)],
		[1.3, Vector3.ZERO]]},
}
const POSEN := {"woge": "phase", "ruf": "phase"}

## Glutsee: dunkles Glas, Lava in Lachen und Fugen, dazwischen kühles Licht.
const STIL := {
	"misch": {"boden": ["obsidian", 0.55], "wand": ["obsidian", 0.6], "deckel": ["obsidian", 0.65],
		"moos": ["hoelle_moos", 0.9], "fuge": ["hoelle_fuge", 0.95], "laterne": ["flamme", 0.5],
		"tief": ["hoelle_tief", 0.9], "nebel": ["hoelle_nebel", 0.75], "funke": ["hoelle_funke", 0.9],
		"ambient": ["geist_tief", 0.35], "licht": ["laterne", 0.5]},
	"mal": {"partikel_menge": 1.5, "fackel_anteil": 0.6, "licht_energie": 1.05},
	"plus": {"risse": 0.35, "pfuetzen": 0.75, "wand_zacken": 0.35, "streu_anteil": 0.07},
	"setze": {"partikel": "glut", "pfuetze_farbe": "flamme", "muster": 1, "saeule": "hoellenpfeiler",
		"kronen": ["obsidianzacken", "obsidianzacken", "kristalle", "glutschlot"],
		"deko_varianten": {"felsbrocken": ["obsidiangruppe", "lavaspalt", "kristallgruppe"],
			"knochen": ["knochenhaufen", "lavaspalt"], "grabstein": ["obsidiangruppe", "kristallgruppe"],
			"pilz": ["obsidiangruppe", "lavaspalt"], "amboss": ["obsidiangruppe"], "fass": ["lavaspalt", "obsidiangruppe"]}},
	"streu": ["obsidiangruppe", "lavaspalt"],
}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	var glut: Color = k.get("leit", _p("glut"))
	var lava := _p("flamme")
	var f := {"kruste": _p("hoelle_wand"), "dunkel": _p("hoelle_deckel"), "hell": _p("hoelle_boden") * 1.15,
		"kern": glut, "ader": lava, "horn": _p("schwarz").lerp(_p("knochen"), 0.35), "spitze": lava}
	var t := leib(pu, f, 1.0)
	var kopf: KreaturenBau.S = t["kopf"]
	var hand: KreaturenBau.S = t["hand"]
	var hinten: Vector3 = t["hinterkopf"]
	# Flammenmähne
	for m in [[Vector3(0.0, 0.08, 0.02), 26.0, -10.0, 0.38, 0.09], [Vector3(0.07, 0.07, 0.0), 40.0, -34.0, 0.34, 0.075],
			[Vector3(-0.05, 0.06, -0.02), 50.0, 8.0, 0.3, 0.07], [Vector3(0.05, -0.02, -0.04), 78.0, -30.0, 0.28, 0.065]]:
		Gliederpuppe.kette(kopf.b, Transform3D(Basis.from_euler(Vector3(-float(m[1]), 0, float(m[2])) * GRAD),
			hinten + (m[0] as Vector3) - kopf.o), 3, m[3], m[4], 0.02, Vector3(14, 0, -10), lava, glut, 1.0)
	# Feuerkugel
	var o: Vector3 = t["griff"]
	hand.t(Stil3D.kugel(0.12, -1.0, 12), glut, o, Vector3.ZERO, true, 1.0)
	for z: Array in [[Vector3(0.0, 0.05, 0.0), Vector3(0.04, 0.34, -0.03), 0.1], [Vector3(-0.06, 0.04, 0.0), Vector3(-0.13, 0.22, -0.02), 0.06],
			[Vector3(0.06, 0.03, 0.0), Vector3(0.15, 0.18, 0.0), 0.055]]:
		hand.strebe(o + (z[0] as Vector3), o + (z[1] as Vector3), z[2], 0.0, lava, true, false, 0.9)


## Gemeinsamer Leib. f: Farben kruste, dunkel, hell, kern, ader, horn, spitze.
static func leib(pu: Gliederpuppe, f: Dictionary, innen: float) -> Dictionary:
	pu.meta("wippen", 0.01).meta("drehung", 14.0).meta("hat_krone", true).meta("hoerner", true)
	var kruste: Color = f["kruste"]
	var dunkel: Color = f["dunkel"]
	var hell: Color = f["hell"]
	var kern: Color = f["kern"]
	var ader: Color = f["ader"]
	var horn: Color = f["horn"]
	var r := KreaturenBau.S.new(pu.rumpf)
	# Lange Läufe: Knie vor, Ferse hoch, das äußere Bein einen Schritt voraus
	for s: float in [-1.0, 1.0]:
		var vor := -0.05 if s == innen else 0.06
		var knie := Vector3(0.2 * s, 0.45, 0.13 + vor)
		var ferse := Vector3(0.18 * s, 0.21, -0.09 + vor)
		var ballen := Vector3(0.23 * s, 0.06, 0.08 + vor)
		r.strebe(Vector3(0.09 * s, 0.68, 0), knie, 0.1, 0.066, kruste)
		r.strebe(knie, ferse, 0.062, 0.044, dunkel)
		r.strebe(ferse, ballen, 0.046, 0.066, dunkel)
		r.t(Stil3D.kugel(0.078, 0.13, 8), hell, knie + Vector3(0, 0.01, 0.015))
		r.strebe(ferse, ferse + Vector3(0.0, 0.07, -0.12), 0.036, 0.0, horn)
		for i in 3:
			var w := (-28.0 + i * 28.0 + 14.0 * s) * GRAD
			r.strebe(ballen, ballen + Vector3(sin(w) * 0.17, -0.045, cos(w) * 0.17), 0.042, 0.0, horn)
	# Becken mit Schlackenschurz, glühende Taille
	r.t(Stil3D.kugel(0.15, 0.2, 10), dunkel, Vector3(0, 0.68, 0))
	r.strebe(Vector3(0, 0.7, 0), Vector3(0, 0.88, 0.0), 0.095, 0.12, ader, true, false, 0.5)
	for i in 5:
		var w := -72.0 + i * 36.0
		var lang := 0.3 if i == 2 else 0.2
		r.t(Stil3D.prisma(0.13, lang, 0.035), hell if i % 2 == 0 else kruste, Vector3(sin(w * GRAD) * 0.16, 0.68 - lang * 0.4,
			cos(w * GRAD) * 0.15), Vector3(188, w, 0))
	# Brustkorb: dunkle Rückenschale, davor der offene Kern hinter Rippen
	r.t(Stil3D.kugel(0.23, 0.44, 12), kruste, Vector3(0, 0.98, -0.06))
	r.t(Stil3D.kugel(0.185, 0.34, 12), kern, Vector3(0, 0.97, 0.05), Vector3.ZERO, false, 1.0)
	for s: float in [-1.0, 1.0]:
		for i in 3:
			var y := 1.08 - i * 0.09
			r.strebe(Vector3((0.225 - i * 0.015) * s, y, 0.02), Vector3((0.05 + i * 0.012) * s, y - 0.045, 0.225), 0.031, 0.02,
				dunkel)
	# Glutrisse auf den Schenkeln und dem Rücken
	for s: float in [-1.0, 1.0]:
		r.t(Stil3D.box(0.022, 0.15, 0.02), ader, Vector3(0.155 * s, 0.57, 0.15 if s != innen else 0.1), Vector3(-10, 0, 24.0 * s),
			false, 0.8)
		r.t(Stil3D.box(0.03, 0.2, 0.03), ader, Vector3(0.08 * s, 1.0, -0.275), Vector3(6, 0, 28.0 * s), false, 0.8)
	r.fasen(Vector3(0.42, 0.09, 0.24), kruste, Vector3(0, 1.15, 0.0), Vector3(-6, 0, 0))
	# Schultern: außen die große Schlackenplatte, innen eine kleine
	for s: float in [-1.0, 1.0]:
		var aussen := s != innen
		var g := 1.0 if aussen else 0.78
		var sch := Vector3(0.3 * s, 1.15, 0.0)
		r.t(Stil3D.kugel(0.165 * g, 0.2 * g, 10), hell, sch, Vector3(0, 0, -14.0 * s))
		r.strebe(sch + Vector3(0.06 * s, 0.05, 0), sch + Vector3(0.24 * s, 0.24, -0.03) * g, 0.06 * g, 0.0, kruste)
		r.strebe(sch + Vector3(0.09 * s, 0.0, 0), sch + Vector3(0.3 * s, 0.05, -0.02) * g, 0.05 * g, 0.0, kruste)
	# Kopf
	var kg := Vector3(0, 1.2, 0.03)
	var kopf := KreaturenBau.S.new(pu.glied("kopf", kg), kg)
	var kz := kg + Vector3(0, 0.22, 0.07)
	kopf.strebe(kg + Vector3(0, -0.04, 0), kz, 0.075, 0.07, dunkel)
	kopf.t(Stil3D.kugel(0.185, 0.34, 12), kruste, kz)
	kopf.t(Stil3D.zylinder(0.155, 0.04, 0.23, 6), hell, kz + Vector3(0, -0.13, 0.06), Vector3(-14, 0, 0))
	for s: float in [-1.0, 1.0]:
		kopf.t(Stil3D.box(0.13, 0.085, 0.03), kern, kz + Vector3(0.08 * s, -0.024, 0.182), Vector3(0, 20.0 * s, 24.0 * s), false,
			1.0)
		kopf.t(Stil3D.box(0.18, 0.05, 0.08), dunkel, kz + Vector3(0.085 * s, 0.064, 0.16), Vector3(8, 20.0 * s, 24.0 * s))
	# Hörner
	Gliederpuppe.kette(kopf.b, Transform3D(Basis.from_euler(Vector3(-8, 0, 84.0 * innen) * GRAD),
		kz + Vector3(-0.12 * innen, 0.06, 0) - kg), 6, 0.84, 0.105, 0.024, Vector3(0, 0, -23.0 * innen), horn, f["spitze"], 0.7)
	kopf.strebe(kz + Vector3(0.1 * innen, 0.06, 0), kz + Vector3(0.28 * innen, 0.13, 0), 0.096, 0.078, horn)
	kopf.strebe(kz + Vector3(0.27 * innen, 0.127, 0), kz + Vector3(0.292 * innen, 0.135, 0), 0.055, 0.055, kern, false, false, 1.0)
	# Erhobene Hand innen
	var si := Vector3(0.31 * innen, 1.12, 0.0)
	var hand := KreaturenBau.S.new(pu.glied("arm_r" if innen > 0.0 else "arm_l", si), si)
	var ell := Vector3(0.5 * innen, 0.95, 0.1)
	var gelenk := Vector3(0.56 * innen, 1.22, 0.26)
	hand.strebe(si, ell, 0.07, 0.055, dunkel)
	hand.t(Stil3D.kugel(0.062, -1.0, 8), ader, ell, Vector3.ZERO, true, 0.5)
	hand.strebe(ell, gelenk, 0.055, 0.085, kruste)
	for i in 4:
		var w := (45.0 + i * 90.0) * GRAD
		var aus := Vector3(sin(w), 0, cos(w))
		hand.strebe(gelenk + aus * 0.05, gelenk + aus * 0.13 + Vector3(0, 0.12, 0), 0.034, 0.012, hell)
	# Gesenkte Krallenhand außen
	var sa := Vector3(-0.31 * innen, 1.12, 0.0)
	var kralle := KreaturenBau.S.new(pu.glied("arm_l" if innen > 0.0 else "arm_r", sa), sa)
	var ell_a := Vector3(-0.47 * innen, 0.86, -0.05)
	var gel_a := Vector3(-0.52 * innen, 0.6, 0.12)
	kralle.strebe(sa, ell_a, 0.07, 0.055, dunkel)
	kralle.t(Stil3D.kugel(0.062, -1.0, 8), ader, ell_a, Vector3.ZERO, true, 0.5)
	kralle.strebe(ell_a, gel_a, 0.055, 0.09, kruste)
	for i in 4:
		var w := (-42.0 + i * 28.0) * GRAD
		kralle.strebe(gel_a + Vector3(sin(w) * 0.05, -0.02, 0.02), gel_a + Vector3(sin(w) * 0.16, -0.22, 0.12), 0.036, 0.0, horn)
	# Schweif
	var sw := Vector3(0, 0.68, -0.1)
	var schweif := KreaturenBau.S.new(pu.glied("schwanz", sw), sw)
	var punkte := [sw, Vector3(-0.1 * innen, 0.42, -0.3), Vector3(-0.32 * innen, 0.2, -0.4), Vector3(-0.56 * innen, 0.24, -0.34)]
	for i in 3:
		schweif.strebe(punkte[i], punkte[i + 1], 0.055 - i * 0.013, 0.042 - i * 0.013, kruste)
	schweif.strebe(punkte[3], Vector3(-0.72 * innen, 0.42, -0.26), 0.055, 0.0, f["spitze"], true, false, 0.7)
	pu.meta("anker_kopf", kz + Vector3(0, 0.24, 0) - kg).meta("anker_kopf_glied", "kopf")
	pu.meta("anker_ruecken", Vector3(0, 1.0, -0.3)).meta("brust_y", 0.75).meta("ring_faktor", 1.0)
	return {"rumpf": r, "kopf": kopf, "hand": hand, "kralle": kralle, "schweif": schweif,
		"griff": gelenk + Vector3(0, 0.17, 0), "hinterkopf": kz + Vector3(0, 0.02, -0.09)}


## Thron aus dunklem Glas, in der Mitte gespalten: links (-X) durchglüht mit
## Lavafluss, rechts (+X) vereist. Sitz und Lehne sind auf beide Seiten gleich
## verteilt, der Spalt leuchtet.
static func mittelstueck(_stil: Dictionary) -> Bausatz:
	var b := Bausatz.new()
	var s := KreaturenBau.S.new(b)
	var glas := _p("obsidian")
	# Stufen
	for i in 3:
		s.fasen(Vector3(5.6 - i * 1.0, 0.24, 2.6 - i * 0.5), glas * (0.72 + i * 0.12), Vector3(0, 0.12 + i * 0.24, 0.1 - i * 0.15),
			Vector3.ZERO, true, 0.0, 0.07)
	for seite: float in [-1.0, 1.0]:
		var warm := seite < 0.0
		var licht := _p("flamme") if warm else _p("kristall")
		var hell := _p("glut") if warm else _p("geist")
		var stein := glas.lerp(_p("hoelle_fuge"), 0.12) if warm else glas.lerp(_p("wasser"), 0.35)
		# Sitz und Armlehne
		s.fasen(Vector3(0.82, 0.5, 0.9), stein, Vector3(0.46 * seite, 0.97, 0.0), Vector3(0, 0, 0), true, 0.0, 0.06)
		s.fasen(Vector3(0.26, 0.42, 1.0), stein * 0.85, Vector3(0.98 * seite, 1.36, 0.04), Vector3.ZERO, true, 0.0, 0.06)
		s.t(Stil3D.kugel(0.2, 0.36, 8), licht, Vector3(0.98 * seite, 1.7, 0.42), Vector3.ZERO, true, 0.9)
		# Lehne aus Glasscherben, zur Mitte am höchsten
		var scherben := [[0.3, 3.7, 0.36, 3.0], [0.8, 3.0, 0.32, 11.0], [1.24, 2.3, 0.28, 21.0], [1.62, 1.6, 0.25, 33.0]]
		for i in scherben.size():
			var n: Array = scherben[i]
			var fuss := Vector3(float(n[0]) * seite, 0.7, -0.62 - 0.04 * i)
			var w := float(n[3]) * GRAD
			var auf := Vector3(sin(w) * seite, cos(w), -0.05)
			var knick := fuss + auf * float(n[1]) * (0.5 + 0.08 * float(i % 2))
			var ende := fuss + auf * float(n[1])
			var r: float = n[2]
			var ton := stein * (1.25 if i % 2 == 0 else 0.9)
			s.strebe(fuss, knick, r * 0.72, r, ton)
			s.strebe(knick, ende, r, 0.0, ton * 1.2)
			# Glühende bzw. vereiste Spitze und eine Ader auf der Vorderseite
			var ab := knick.lerp(ende, 0.55)
			s.strebe(ab, ende + auf * 0.03, r * 0.47, 0.0, licht, false, false, 0.8)
			s.strebe(fuss + Vector3(0, 0.5, r * 0.8), knick + Vector3(0, 0.0, r * 0.93), 0.02, 0.055, hell, false, false, 1.0)
			s.strebe(knick + Vector3(0, 0.0, r * 0.93), ab + Vector3(0, 0, r * 0.4), 0.055, 0.012, hell, false, false, 1.0)
			# Kleinere Scherbe im Zwischenraum davor
			if i < 3:
				var klein := fuss + Vector3((0.2 + i * 0.05) * seite, 0.0, 0.3)
				s.strebe(klein, klein + (auf + Vector3(0.14 * seite, 0, 0.05)) * float(n[1]) * 0.45, r * 0.55, 0.0, ton * 0.8)
		# Seitenfelsen: Schlacke mit Lavazungen links, Eisnadeln rechts
		for i in 4:
			var x := (2.0 + i * 0.34) * seite
			var h := 1.25 - i * 0.24 + (0.25 if i % 2 == 0 else 0.0)
			var z := -0.45 + 0.42 * float(i % 2)
			s.strebe(Vector3(x, 0, z), Vector3(x + 0.16 * seite, h, z), 0.27, 0.0 if not warm else 0.12, stein if warm else licht.lerp(hell, 0.35),
				true, false, 0.0 if warm else 0.3)
			if warm:
				s.t(Stil3D.kugel(0.13, 0.12, 8), hell, Vector3(x + 0.16 * seite, h, z), Vector3.ZERO, false, 1.0)
		# Fluss über die Stufen: Lava bzw. Eis
		for i in 3:
			var z := 1.4 - i * 0.4
			s.t(Stil3D.box(0.56 - i * 0.12, 0.3, 0.14), licht, Vector3(1.5 * seite, 0.13 + i * 0.24, z), Vector3(-8, 0, 0),
				false, 0.9 if warm else 0.35)
			s.t(Stil3D.box(0.56 - i * 0.12, 0.05, 0.42), licht, Vector3(1.5 * seite, 0.255 + i * 0.24, z - 0.16),
				Vector3.ZERO, false, 0.9 if warm else 0.35)
	# Spalt in der Mitte
	s.t(Stil3D.box(0.1, 0.54, 0.1), _p("weiss"), Vector3(0, 0.98, 0.42), Vector3.ZERO, false, 1.0)
	s.strebe(Vector3(0, 0.8, -0.5), Vector3(0, 3.5, -0.55), 0.16, 0.03, _p("weiss"), false, false, 1.0)
	return b
