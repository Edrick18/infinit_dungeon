extends RefCounted
## Der Leere König (großer Boss, Ebene 30): riesige Königsrüstung ohne Kopf.
## Aus dem Halsloch glimmt Gold, darüber kreisen die Splitter der zerbrochenen
## Krone. Hermelin, bodenlanger Mantel, Großschwert mit der Spitze am Boden.
## Arena: eingestürzter Thronsaal, Mittelstück gespaltener Thron.
##
## Silhouette: breite Schultern über einer Mantelglocke, stehender Kragen um
## eine leere Mitte. Glieder: umhang, krone (Orbit), arm_r (Schwert), arm_l.

const GROESSE := 1.15
const ANIM := "boss_koenig"
const GRAD := PI / 180.0

## Angriff: Überkopfhieb mit dem Großschwert; Phase: Schwert und Hand hoch,
## die Kronensplitter wirbeln.
const PROFIL := {
	"umhang": {"idle": [0, 1.4, 0.35, 0.0, 0], "geh": [0, 3.5, 1.1, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.28, Vector3(-3, 0, 0)], [0.44, Vector3(7, 0, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.1, Vector3(4, 0, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(9, 0, 0)], [0.85, Vector3(9, 0, 0)], [1.3, Vector3.ZERO]]},
	"krone": {"idle": [1, 22.0, 0.0, 0.0, 2],
		"angriff": [[0.0, Vector3.ZERO], [0.28, Vector3(-10, 0, 0)], [0.44, Vector3(14, 0, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-14, 0, 10)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.9, Vector3(0, 200, 0)], [1.3, Vector3(0, 360, 0)]]},
	"arm_r": {"idle": [0, 0.5, 0.35, 0.0, 0], "geh": [0, 3.0, 1.1, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.28, Vector3(-152, 0, -10)], [0.35, Vector3(-152, 0, -10)],
			[0.44, Vector3(-18, 0, -6)], [0.56, Vector3(-18, 0, -6)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-6, 0, 7)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-160, 0, 0)], [0.85, Vector3(-160, 0, 0)], [1.3, Vector3.ZERO]]},
	"arm_l": {"idle": [0, 2.5, 0.35, 0.8, 0], "geh": [0, 5.0, 1.1, PI, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.28, Vector3(-18, 0, -8)], [0.44, Vector3(22, 0, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(0, 0, -12)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-62, 0, -14)], [0.85, Vector3(-62, 0, -14)], [1.3, Vector3.ZERO]]},
	"wurzel": {"geh": [2, 1.6, 1.1, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.28, Vector3(-4, 0, 0)], [0.44, Vector3(7, 0, 0)], [0.8, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-3, 0, 0)], [0.4, Vector3.ZERO]]},
	"hub": {"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(0.05, 0, 0.02)], [0.85, Vector3(0.05, 0, 0.02)],
		[1.3, Vector3.ZERO]]},
}

const POSEN := {"ruf": "phase", "segen": "phase", "woge": "phase",
	# Schwert quer vor die Brust, freie Hand davor.
	"panzer": {
		"arm_r": [[0.0, Vector3.ZERO], [0.25, Vector3(-34, 0, -30)], [0.95, Vector3(-34, 0, -30)], [1.25, Vector3.ZERO]],
		"arm_l": [[0.0, Vector3.ZERO], [0.25, Vector3(-16, 46, 0)], [0.95, Vector3(-16, 46, 0)], [1.25, Vector3.ZERO]],
		"umhang": [[0.0, Vector3.ZERO], [0.25, Vector3(-5, 0, 0)], [0.95, Vector3(-5, 0, 0)], [1.25, Vector3.ZERO]]}}

## Thronsaal: heller, warmer Stein, Goldadern, Staub im Lichtkegel.
const STIL := {
	"misch": {"boden": ["marmor", 0.42], "wand": ["marmor", 0.3], "deckel": ["ruinen_deckel", 0.4],
		"fuge": ["gold", 0.9], "funke": ["glut", 0.8], "nebel": ["messing_dunkel", 0.45], "tief": ["ruinen_tief", 0.7],
		"laterne": ["kerze", 0.4], "licht": ["laterne", 0.75], "ambient": ["mitternacht", 0.16]},
	"mal": {"licht_energie": 1.16, "ambient_energie": 0.9, "fackel_anteil": 0.8, "partikel_menge": 1.4},
	"plus": {"risse": 0.3, "streu_anteil": 0.09, "wand_zacken": 0.22, "vignette_plus": 0.06},
	"setze": {"partikel": "staub", "saeule": "saeule"},
	"kronen": ["bruchkante", "saeulenstumpf"],
	"streu": ["truemmer", "saeulentrommel", "muenzen"],
}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	var leit: Color = k.get("leit", _p("gold"))
	var stahl := _p("eisen").lerp(_p("mitternacht"), 0.3) * 0.84
	var dunkel := stahl.darkened(0.42)
	var gold := _p("gold") * 0.9
	var rot := _p("drachenblut") * 0.92
	var futter := _p("banner") * 0.5
	var fell := _p("knochen")
	var leer := _p("schwarz")
	var glimm := _p("glut").lerp(leit, 0.3)
	pu.meta("wippen", 0.006).meta("drehung", 0.0).meta("hat_krone", true)
	var r := KreaturenBau.S.new(pu.rumpf)
	# Beine und Wappenrock
	for s: float in [-1.0, 1.0]:
		r.fasen(Vector3(0.23, 0.13, 0.36), stahl, Vector3(0.18 * s, 0.065, 0.13), Vector3(0, 9.0 * s, 0))
		r.strebe(Vector3(0.18 * s, 0.13, 0.06), Vector3(0.17 * s, 0.4, 0.05), 0.095, 0.125, stahl)
		r.t(Stil3D.kugel(0.085, 0.13, 8), gold, Vector3(0.175 * s, 0.4, 0.13))
		r.fasen(Vector3(0.2, 0.3, 0.05), stahl, Vector3(0.25 * s, 0.53, 0.15), Vector3(-14, 30.0 * s, 9.0 * s))
		r.fasen(Vector3(0.21, 0.045, 0.06), gold, Vector3(0.272 * s, 0.395, 0.195), Vector3(-14, 30.0 * s, 9.0 * s), true,
			0.0, 0.012)
	r.fasen(Vector3(0.23, 0.5, 0.035), rot, Vector3(0, 0.44, 0.245), Vector3(-5, 0, 0), true, 0.0, 0.01)
	r.fasen(Vector3(0.23, 0.05, 0.045), gold, Vector3(0, 0.2, 0.267), Vector3(-5, 0, 0), false, 0.0, 0.01)
	for i in 3:  # Kronenzeichen
		r.t(Stil3D.prisma(0.05, 0.1 if i == 1 else 0.075, 0.02), gold, Vector3((i - 1) * 0.052, 0.4, 0.27),
			Vector3.ZERO, false)
	# Brustpanzer: leer, der Riss zeigt die Glut
	r.t(Stil3D.zylinder(0.27, 0.27, 0.08, 12), gold, Vector3(0, 0.7, 0.03))
	r.tb(Stil3D.zylinder(0.37, 0.25, 0.4, 10), stahl, Basis.from_scale(Vector3(1, 1, 0.78)), Vector3(0, 0.91, 0.04))
	r.fasen(Vector3(0.11, 0.3, 0.05), leer, Vector3(0, 0.92, 0.295), Vector3(9, 0, 0), false, 0.0, 0.02)
	for teil in [[Vector3(0.018, 1.02, 0.334), 20.0, 0.13], [Vector3(-0.004, 0.925, 0.32), -26.0, 0.11],
			[Vector3(0.006, 0.84, 0.305), 18.0, 0.1]]:
		r.t(Stil3D.box(0.034, teil[2], 0.02), glimm, teil[0], Vector3(9, 0, teil[1]), false, 1.0)
	# Hermelin und Halsberge; innen glimmt es
	r.tb(Stil3D.zylinder(0.27, 0.47, 0.17, 12), fell, Basis.from_scale(Vector3(1, 1, 0.8)), Vector3(0, 1.12, 0.0))
	for i in 7:
		var w := deg_to_rad(-78.0 + i * 26.0)
		var y := 1.105 if i % 2 == 0 else 1.145
		var ab := 0.41 if i % 2 == 0 else 0.35
		r.tb(Stil3D.kegel(0.022, 0.085, 6), leer, KreaturenBau._zu(Vector3(-sin(w) * 0.5, 0.8, -cos(w) * 0.4)),
			Vector3(sin(w) * ab, y, cos(w) * ab * 0.8), false)
	var hals := Vector3(10, 0, 0)  # Halsloch leicht nach vorn geneigt
	r.t(Stil3D.zylinder(0.215, 0.24, 0.1, 12), stahl, Vector3(0, 1.225, 0.0), hals)
	r.ring(0.215, 0.036, gold, Vector3(0, 1.275, 0.01), Vector3(0, 0.985, 0.174), true)
	r.t(Stil3D.zylinder(0.19, 0.19, 0.012, 12), leer, Vector3(0, 1.281, 0.01), hals, false)
	r.t(Stil3D.kugel(0.14, 0.06, 12), glimm, Vector3(0, 1.288, 0.01), hals, false, 1.0)
	for teil in [[Vector3(0.04, 1.38, 0.02), 0.03], [Vector3(-0.05, 1.46, 0.0), 0.023], [Vector3(0.02, 1.55, -0.02), 0.017]]:
		r.t(Stil3D.kugel(teil[1], -1.0, 6), glimm, teil[0], Vector3.ZERO, false, 1.0)
	# Schleppe am Boden
	for i in 5:
		var w := deg_to_rad(-62.0 + i * 31.0)
		var quer := Vector3(cos(w), 0, sin(w)) * 0.2
		var spitze := Vector3(sin(w) * 0.62, 0.02, -0.34 - cos(w) * 0.62)
		var fuss := Vector3(sin(w) * 0.3, 0.05, -0.24 - cos(w) * 0.2)
		r.dreieck(fuss + quer, fuss - quer, spitze, 0.03, rot if i % 2 == 0 else rot * 0.82)
	# Mantel: Glocke mit dunklem Futter, Hermelinsaum vorn, stehender Kragen
	var ug := Vector3(0, 1.08, -0.1)
	var um := KreaturenBau.S.new(pu.glied("umhang", ug), ug)
	var flach := Basis.from_scale(Vector3(1, 1, 0.5))
	um.tb(Stil3D.zylinder(0.36, 0.64, 1.04, 12), rot, flach, Vector3(0, 0.55, -0.24))
	um.tb(Stil3D.zylinder(0.29, 0.555, 1.0, 12), futter, flach, Vector3(0, 0.545, -0.17), false)
	for s: float in [-1.0, 1.0]:
		um.strebe(Vector3(0.36 * s, 1.05, -0.12), Vector3(0.615 * s, 0.06, -0.14), 0.05, 0.062, fell)
	for i in 3:  # Falten und Goldsaum hinten
		var x := (i - 1) * 0.5
		um.strebe(Vector3(x * 0.55, 1.0, -0.43 + absf(x) * 0.09), Vector3(x, 0.12, -0.55 + absf(x) * 0.2), 0.03, 0.06,
			rot * 0.74, false)
	for i in 5:
		var w := deg_to_rad(-84.0 + i * 42.0)
		var hoch := 0.27 - 0.035 * absf(i - 2.0)
		var raus := Vector3(sin(w), 0, -cos(w))
		var quer := Vector3(cos(w), 0, sin(w)) * 0.135
		var fuss := raus * 0.24 + Vector3(0, 1.16, -0.02)
		um.dreieck(fuss + quer, fuss - quer, fuss + raus * 0.2 + Vector3(0, hoch, 0), 0.035, rot)
		um.t(Stil3D.kugel(0.032, -1.0, 6), gold, fuss + raus * 0.2 + Vector3(0, hoch, 0))
	# Zerbrochene Krone: vier Stücke im Kreis, eins weggekippt
	var kg := Vector3(0, 1.66, 0.0)
	var kr := KreaturenBau.S.new(pu.glied("krone", kg), kg)
	for teil in [[0.0, 0.0, 0.0, 4.0], [68.0, 0.045, -9.0, 8.0], [140.0, -0.02, 11.0, 4.0], [212.0, 0.03, -7.0, 10.0],
			[287.0, -0.075, 30.0, 26.0]]:
		var lage := Transform3D(Basis.from_euler(Vector3(0, teil[0], 0) * GRAD), kg - kr.o + Vector3(0, teil[1], 0)) \
			* Transform3D(Basis.from_euler(Vector3(teil[3], 0, teil[2]) * GRAD), Vector3(0, 0, 0.235))
		kr.b.fasenbox(Vector3(0.2, 0.08, 0.04), 0.012, gold, lage, true, 0.18)
		kr.b.teil_t(Stil3D.prisma(0.13, 0.15, 0.035), gold, lage * Transform3D(Basis(), Vector3(0, 0.11, 0)), true, 0.18)
		kr.b.teil_t(Stil3D.kugel(0.032, -1.0, 8), _p("drachenblut") * 1.25, lage * Transform3D(Basis(), Vector3(0, 0.02, 0.025)),
			false, 0.35)
		kr.b.teil_t(Stil3D.box(0.018, 0.07, 0.045), glimm, lage * Transform3D(Basis(), Vector3(0.1, 0, 0)), false, 1.0)
	# Arme: rechts das Großschwert, links die gebietende Hand
	for s: float in [-1.0, 1.0]:
		var gel := Vector3(0.49 * s, 1.08, 0.0)
		var arm := KreaturenBau.S.new(pu.glied("arm_l" if s < 0.0 else "arm_r", gel), gel)
		arm.tb(Stil3D.kugel(0.215, 0.33, 12), stahl, Basis.from_euler(Vector3(0, 0, -16.0 * s) * GRAD),
			gel + Vector3(0.045 * s, 0.04, 0))
		arm.ring(0.2, 0.03, gold, gel + Vector3(0.065 * s, -0.03, 0), Vector3(0.28 * s, 1, 0), true)
		arm.fasen(Vector3(0.05, 0.16, 0.36), gold, gel + Vector3(0.07 * s, 0.17, 0), Vector3(0, 0, -16.0 * s), true, 0.0, 0.02)
		var ellbogen := gel + (Vector3(0.12, -0.27, 0.05) if s > 0.0 else Vector3(-0.18, -0.24, 0.06))
		var hand := gel + (Vector3(0.1, -0.33, 0.33) if s > 0.0 else Vector3(-0.12, -0.27, 0.38))
		arm.strebe(gel + Vector3(0.05 * s, -0.08, 0), ellbogen, 0.09, 0.08, dunkel)
		arm.t(Stil3D.kugel(0.095, -1.0, 8), gold, ellbogen)
		arm.strebe(ellbogen, hand, 0.075, 0.105, stahl)
		if s > 0.0:
			arm.fasen(Vector3(0.15, 0.14, 0.16), dunkel, hand + Vector3(0, 0, 0.05))
			_schwert(arm, hand + Vector3(0, 0, 0.07), glimm, gold)
		else:
			var teller := hand + Vector3(0.0, 0.0, 0.06)
			arm.fasen(Vector3(0.16, 0.075, 0.15), dunkel, teller)
			for i in 4:
				var x := (i - 1.5) * 0.045
				arm.strebe(teller + Vector3(x, 0.01, 0.06), teller + Vector3(x * 1.7, 0.015, 0.16), 0.024, 0.021, stahl)
				arm.strebe(teller + Vector3(x * 1.7, 0.015, 0.16), teller + Vector3(x * 1.9, -0.05, 0.215), 0.021, 0.008, stahl)
			arm.strebe(teller + Vector3(0.07, 0, 0.0), teller + Vector3(0.14, -0.02, 0.07), 0.024, 0.012, stahl)
	pu.meta("anker_kopf", Vector3(0, 1.8, 0)).meta("anker_ruecken", Vector3(0, 0.95, -0.5))
	pu.meta("brust_y", 0.85).meta("ring_faktor", 1.35)


## Großschwert, senkrecht, Spitze am Boden; griff = Mitte der Faust.
static func _schwert(arm: KreaturenBau.S, griff: Vector3, glimm: Color, gold: Color) -> void:
	var klinge := _p("silber")
	var x := griff.x
	var z := griff.z
	arm.strebe(griff + Vector3(0, -0.13, 0), griff + Vector3(0, 0.17, 0), 0.03, 0.03, _p("leder"))
	arm.t(Stil3D.kugel(0.055, -1.0, 8), gold, griff + Vector3(0, 0.2, 0))
	var y := griff.y - 0.15
	arm.fasen(Vector3(0.36, 0.065, 0.085), gold, Vector3(x, y, z), Vector3.ZERO, true, 0.0, 0.015)
	for s: float in [-1.0, 1.0]:
		arm.t(Stil3D.prisma(0.07, 0.12, 0.07), gold, Vector3(x + 0.18 * s, y - 0.05, z), Vector3(180, 0, 14.0 * s))
	var unten := 0.17
	arm.fasen(Vector3(0.175, y - unten, 0.04), klinge, Vector3(x, (y + unten) * 0.5, z), Vector3.ZERO, true, 0.0, 0.012)
	arm.t(Stil3D.prisma(0.175, unten - 0.012, 0.04), klinge, Vector3(x, (unten + 0.012) * 0.5, z), Vector3(180, 0, 0))
	arm.t(Stil3D.box(0.032, y - 0.13, 0.05), glimm, Vector3(x, (y + 0.13) * 0.5, z), Vector3.ZERO, false, 0.9)


# --- Mittelstück -------------------------------------------------------------------

## Gespaltener Thron auf drei Stufen: der Spalt glüht, die rechte Hälfte ist
## abgebrochen und liegt daneben; goldene Banner an beiden Seiten.
static func mittelstueck(stil: Dictionary) -> Bausatz:
	var b := Bausatz.new()
	b.sparsam = true
	var s := KreaturenBau.S.new(b)
	var leit: Color = stil.get("leit", _p("gold"))
	var stein: Color = _p("marmor").lerp(stil.get("wand", _p("ruinen_wand")), 0.5) * 0.86
	var tief := stein.darkened(0.38)
	var gold := _p("gold") * 0.92
	var rot := _p("banner") * 1.1
	var glimm := _p("glut").lerp(leit, 0.3)
	# Stufen mit Läufer
	for i in 3:
		s.fasen(Vector3(5.2 - i * 0.95, 0.28, 2.7 - i * 0.5), stein if i % 2 == 0 else stein * 0.92,
			Vector3(0, 0.14 + i * 0.28, -0.12 * i), Vector3.ZERO, true, 0.0, 0.05)
		s.fasen(Vector3(1.25, 0.05, 0.3), rot, Vector3(0, 0.29 + i * 0.28, 1.2 - i * 0.37), Vector3.ZERO, false, 0.0, 0.01)
		s.fasen(Vector3(1.25, 0.28, 0.05), rot * 0.8, Vector3(0, 0.16 + i * 0.28, 1.36 - i * 0.37), Vector3.ZERO, false, 0.0, 0.01)
	# Sitz und Armlehnen
	s.fasen(Vector3(2.1, 0.6, 1.1), tief, Vector3(0, 1.14, -0.45), Vector3.ZERO, true, 0.0, 0.06)
	s.fasen(Vector3(1.4, 0.14, 0.95), rot, Vector3(0, 1.5, -0.4), Vector3.ZERO, true, 0.0, 0.05)
	for q: float in [-1.0, 1.0]:
		s.fasen(Vector3(0.36, 0.85, 1.15), stein, Vector3(1.05 * q, 1.4, -0.42), Vector3.ZERO, true, 0.0, 0.06)
		s.fasen(Vector3(0.44, 0.12, 1.25), gold, Vector3(1.05 * q, 1.87, -0.4), Vector3.ZERO, true, 0.0, 0.03)
		s.t(Stil3D.kugel(0.2, -1.0, 10), gold, Vector3(1.05 * q, 2.03, 0.12))
	# Lehne: linke Hälfte steht, rechte ist gebrochen und kippt weg
	s.fasen(Vector3(1.08, 2.9, 0.4), stein, Vector3(-0.72, 2.75, -0.95), Vector3(0, 0, 4.0), true, 0.0, 0.07)
	s.fasen(Vector3(0.72, 2.3, 0.08), tief, Vector3(-0.7, 2.65, -0.74), Vector3(0, 0, 4.0), false, 0.0, 0.03)
	s.fasen(Vector3(1.08, 1.75, 0.4), stein, Vector3(0.8, 2.15, -0.95), Vector3(0, 0, -9.0), true, 0.0, 0.07)
	s.fasen(Vector3(0.72, 1.35, 0.08), tief, Vector3(0.79, 2.1, -0.74), Vector3(0, 0, -9.0), false, 0.0, 0.03)
	for teil in [[0.62, 3.1, -26.0, 0.42], [0.98, 3.2, 8.0, 0.52], [1.3, 2.98, -18.0, 0.36]]:  # Bruchkante
		s.t(Stil3D.prisma(0.36, teil[3], 0.36), stein, Vector3(teil[0], teil[1], -0.95), Vector3(0, 0, teil[2]))
	# Glühender Spalt mit Splittern
	for teil in [[-0.06, 1.95, 8.0, 0.75], [0.03, 2.6, -14.0, 0.75], [0.02, 3.2, 12.0, 0.65]]:
		s.t(Stil3D.box(0.13, teil[3], 0.16), glimm, Vector3(teil[0], teil[1], -0.95), Vector3(0, 0, teil[2]), false, 0.9)
	for teil in [[0.2, 3.65, 0.16, 20.0], [0.45, 4.0, 0.12, -30.0], [0.1, 4.2, 0.09, 45.0]]:
		s.fasen(Vector3(teil[2], teil[2] * 1.4, teil[2]), stein, Vector3(teil[0], teil[1], -0.9), Vector3(20, 15, teil[3]), true,
			0.0, 0.02)
	# Halbes Kronenrad auf der stehenden Hälfte, Zinnen in Gold
	s.fasen(Vector3(1.24, 0.17, 0.5), gold, Vector3(-0.83, 4.24, -0.95), Vector3(0, 0, 4.0), true, 0.0, 0.03)
	for i in 3:
		s.t(Stil3D.prisma(0.32, 0.62 - 0.13 * i, 0.2), gold, Vector3(-1.23 + i * 0.4, 4.6 - i * 0.045, -0.95), Vector3(0, 0, 4.0))
		s.t(Stil3D.kugel(0.075, -1.0, 8), _p("drachenblut") * 1.2, Vector3(-1.22 + i * 0.4, 4.46 - i * 0.02, -0.82),
			Vector3.ZERO, false, 0.3)
	# Abgebrochenes Stück am Fuß der Stufen, mit der anderen Kronenhälfte
	s.fasen(Vector3(1.05, 1.3, 0.38), stein * 0.95, Vector3(2.1, 0.62, 0.75), Vector3(-58, 18, 12), true, 0.0, 0.07)
	s.fasen(Vector3(1.15, 0.16, 0.46), gold, Vector3(2.32, 0.42, 1.38), Vector3(-58, 18, 12), true, 0.0, 0.03)
	for i in 2:
		s.t(Stil3D.prisma(0.3, 0.45, 0.18), gold, Vector3(2.08 + i * 0.42, 0.3, 1.62 - i * 0.12), Vector3(58, 18, 12))
	# Banner an Stangen, unten zerschlissen
	for q: float in [-1.0, 1.0]:
		var x := 2.75 * q
		var hoch := 4.3 if q < 0.0 else 3.7
		s.strebe(Vector3(x, 0, -0.75), Vector3(x, hoch, -0.75), 0.07, 0.06, _p("messing_dunkel"))
		s.t(Stil3D.zylinder(0.24, 0.3, 0.16, 10), stein, Vector3(x, 0.08, -0.75))
		s.t(Stil3D.kegel(0.11, 0.32, 8), gold, Vector3(x, hoch + 0.14, -0.75))
		s.strebe(Vector3(x - 0.6, hoch - 0.2, -0.68), Vector3(x + 0.6, hoch - 0.2, -0.68), 0.045, 0.045, gold)
		var lang := hoch - 1.65
		s.fasen(Vector3(1.0, lang, 0.05), leit * 0.86, Vector3(x, hoch - 0.24 - lang * 0.5, -0.62), Vector3(-2, 0, 0), true, 0.0, 0.015)
		s.fasen(Vector3(0.6, lang * 0.98, 0.05), rot, Vector3(x, hoch - 0.24 - lang * 0.5, -0.6), Vector3(-2, 0, 0), false, 0.0, 0.015)
		var saum := hoch - 0.24 - lang
		for i in 3:
			s.t(Stil3D.prisma(0.34, 0.3 + 0.14 * ((i + 1) % 2), 0.05), leit * 0.86, Vector3(x + (i - 1) * 0.33, saum - 0.12, -0.62),
				Vector3(180, 0, 0))
		var zeichen := hoch - 0.24 - lang * 0.42
		for i in 3:
			s.t(Stil3D.prisma(0.17, 0.34 if i == 1 else 0.26, 0.05), leit, Vector3(x + (i - 1) * 0.17, zeichen, -0.575),
				Vector3.ZERO, false, 0.15)
		s.fasen(Vector3(0.5, 0.09, 0.05), leit, Vector3(x, zeichen - 0.19, -0.575), Vector3.ZERO, false, 0.15, 0.01)
	return b
