extends RefCounted
## Die Weberin (großer Boss, Ebene 135): Spinnenleib mit aufrechtem,
## verschleiertem Oberkörper, statt eines Gesichts eine Porzellanmaske mit
## sechs Lichtpunkten, hinter der Kapuze ein Nadelfächer mit Netz; zwei feine
## Puppenarme mit Spindel und Faden. Arena: Netzhalle.
##
## Silhouette: breiter Kranz aus acht Nadelbeinen, darüber schmale Gestalt mit
## Netzfächer. Glieder: beine_a, beine_b, ober > arm_l, arm_r. Die Taille
## steckt in einem Rock, der fest auf dem Vorderleib sitzt.

const GROESSE := 1.05
const ANIM := "boss_weberin"

const PROFIL := {
	"beine_a": {"idle": [1, 1.6, 0.9, 0.0, 0], "geh": [1, 8.0, 4.0, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.18, Vector3(0, -5, 0)], [0.32, Vector3(0, 6, 0)], [0.55, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.06, Vector3(0, 6, 0)], [0.15, Vector3(0, -4, 0)], [0.38, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(0, 7, 0)], [0.9, Vector3(0, 7, 0)], [1.3, Vector3.ZERO]]},
	"beine_b": {"idle": [1, -1.6, 0.9, 0.0, 0], "geh": [1, -8.0, 4.0, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.18, Vector3(0, 5, 0)], [0.32, Vector3(0, -6, 0)], [0.55, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.06, Vector3(0, -6, 0)], [0.15, Vector3(0, 4, 0)], [0.38, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(0, -7, 0)], [0.9, Vector3(0, -7, 0)], [1.3, Vector3.ZERO]]},
	"ober": {"idle": [2, 2.0, 0.28, 0.0, 0], "geh": [0, 2.0, 4.0, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(-9, 0, 0)], [0.32, Vector3(15, 0, 0)], [0.42, Vector3(15, 0, 0)],
			[0.65, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(-9, 6, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-10, 0, 0)], [0.9, Vector3(-10, 0, 0)], [1.3, Vector3.ZERO]]},
	# Weben: die Hände heben und senken sich gegenläufig. Rechts kleinere
	# Ausschläge, dort hängt der Spindelfaden starr am Arm.
	"arm_l": {"idle": [0, 7.0, 0.55, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(-48, 0, -14)], [0.32, Vector3(14, 0, 8)], [0.42, Vector3(14, 0, 8)],
			[0.65, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-24, 0, 14)], [0.42, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-52, 0, -30)], [0.9, Vector3(-52, 0, -30)], [1.3, Vector3.ZERO]]},
	"arm_r": {"idle": [0, 7.0, 0.55, PI, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(-24, 0, 8)], [0.32, Vector3(14, 0, -6)], [0.42, Vector3(14, 0, -6)],
			[0.65, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-20, 0, -14)], [0.42, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-18, 0, 20)], [0.9, Vector3(-18, 0, 20)], [1.3, Vector3.ZERO]]},
	"hub": {"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(0.03, 0, 0.03)], [0.32, Vector3(0, 0.03, -0.04)],
			[0.55, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(0, 0.04, -0.06)], [0.34, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(0.05, 0, 0.05)], [0.9, Vector3(0.05, 0, 0.05)], [1.3, Vector3.ZERO]]},
}

## Schutzhaltung: beide Arme vor den Leib. Woge, Ruf und Segen spielen "phase".
const POSEN := {"panzer": {
	"ober": [[0.0, Vector3.ZERO], [0.25, Vector3(6, 0, 0)], [0.95, Vector3(6, 0, 0)], [1.25, Vector3.ZERO]],
	"arm_l": [[0.0, Vector3.ZERO], [0.25, Vector3(-8, 34, 0)], [0.95, Vector3(-8, 34, 0)], [1.25, Vector3.ZERO]],
	"arm_r": [[0.0, Vector3.ZERO], [0.25, Vector3(-10, -16, 0)], [0.95, Vector3(-10, -16, 0)], [1.25, Vector3.ZERO]]}}

## Violetter Dunst, grünliche Fäden, Staub und Spinnweben.
const STIL := {
	"misch": {"ambient": ["lila", 0.22], "licht": ["fell_hell", 0.5], "laterne": ["fell_hell", 0.35],
		"fuge": ["seele", 0.75], "funke": ["seele", 0.6], "nebel": ["lila_dunkel", 0.55], "tief": ["schatten", 0.35],
		"boden": ["schatten", 0.22], "wand": ["schatten", 0.3], "deckel": ["schatten", 0.3], "moos": ["fell_hell", 0.5]},
	"mal": {"fackel_anteil": 0.5, "partikel_menge": 1.3, "laterne_energie": 1.05},
	"plus": {"streu_anteil": 0.14, "risse": 0.12, "vignette_plus": 0.08},
	"setze": {"partikel": "staub", "saeule": "gruftpfeiler", "kronen": ["bruchkante", "saeulenstumpf"],
		"deko_varianten": {"pilz": ["spinnweben", "truemmer"], "felsbrocken": ["truemmer", "spinnweben"],
			"knochen": ["knochenhaufen", "spinnweben"], "grabstein": ["sarkophag", "spinnweben"],
			"amboss": ["truemmer", "spinnweben"], "fass": ["spinnweben", "truemmer"]}},
	"streu": ["spinnweben", "spinnweben", "spinnweben", "knochenhaufen"],
}

## Beine je Seite von vorn nach hinten: Hüfte, Knie, Ferse, Spitze (x > 0).
const _BEINE := [
	[Vector3(0.14, 0.5, 0.17), Vector3(0.4, 0.84, 0.44), Vector3(0.58, 0.42, 0.7), Vector3(0.66, 0.0, 0.8)],
	[Vector3(0.18, 0.5, 0.08), Vector3(0.56, 0.9, 0.2), Vector3(0.84, 0.44, 0.31), Vector3(0.97, 0.0, 0.36)],
	[Vector3(0.18, 0.5, -0.02), Vector3(0.58, 0.9, -0.16), Vector3(0.86, 0.44, -0.27), Vector3(0.99, 0.0, -0.32)],
	[Vector3(0.14, 0.5, -0.1), Vector3(0.52, 0.86, -0.48), Vector3(0.72, 0.42, -0.78), Vector3(0.8, 0.0, -0.9)],
]


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


## Gerader Faden ohne Kontur (dünner Balken von a nach z).
static func _faden(s: KreaturenBau.S, a: Vector3, z: Vector3, dicke: float, farbe: Color, leuchten := 0.0) -> void:
	s.tb(Stil3D.box(dicke, a.distance_to(z), dicke), farbe, KreaturenBau._zu(z - a), (a + z) * 0.5, false, leuchten)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	pu.meta("wippen", 0.01).meta("drehung", 20.0).meta("hat_krone", true).meta("hoerner", true)
	var leit: Color = k.get("leit", _p("seele"))
	var panzer := _p("schatten").lerp(_p("robe_lila"), 0.25)
	var bein := _p("obsidian")
	var robe := _p("robe_lila").lerp(_p("schatten"), 0.35)
	var schleier := _p("lila").lerp(_p("robe_lila"), 0.75)
	var seide := _p("fell_hell")
	var porzellan := _p("weiss")
	var nadel := _p("silber")

	# Hinterleib: große helle Bänder und eine Reihe leuchtender Rauten.
	var r := KreaturenBau.S.new(pu.rumpf)
	var hl := Vector3(0, 0.74, -0.55)
	var kipp := Basis(Vector3.RIGHT, deg_to_rad(-72.0))  # Längsachse nach hinten oben
	r.tb(Stil3D.kugel(0.4, 0.98, 14), panzer, kipp, hl)
	for i in 3:
		var y := -0.12 + 0.17 * float(i)
		var rr := 0.4 * sqrt(1.0 - (y * y) / (0.49 * 0.49))
		r.ring(rr, 0.02, seide, hl + kipp * Vector3(0, y, 0), kipp * Vector3.UP, false)
	for i in 4:
		var y := -0.2 + 0.17 * float(i)
		var rr := 0.4 * sqrt(1.0 - (y * y) / (0.49 * 0.49))
		var g := 0.085 - 0.012 * absf(float(i) - 1.0)
		var normal := Vector3(0, y / (0.49 * 0.49), rr / 0.16).normalized()
		r.tb(Stil3D.box(g, 0.03, g), leit, kipp * KreaturenBau._zu(normal) * Basis(Vector3.UP, PI * 0.25),
			hl + kipp * Vector3(0, y, rr), false, 0.9)
	for s: float in [-1.0, 1.0]:  # Spinnwarzen
		r.tb(Stil3D.kegel(0.04, 0.14, 8), seide * 0.8, KreaturenBau._zu(Vector3(0.25 * s, 0.1, -1.0)),
			hl + Vector3(0.05 * s, 0.13, -0.5))
	r.t(Stil3D.kugel(0.15, 0.26, 10), panzer * 0.85, Vector3(0, 0.58, -0.2))  # Stiel
	# Vorderleib, darüber fest der Rock: die Taille steckt in ihm.
	r.t(Stil3D.kugel(0.25, 0.36, 12), panzer, Vector3(0, 0.5, 0.05))
	r.t(Stil3D.zylinder(0.14, 0.285, 0.26, 14), robe, Vector3(0, 0.66, 0.06))
	r.ring(0.285, 0.024, schleier, Vector3(0, 0.535, 0.06), Vector3.UP, true)
	r.ring(0.145, 0.026, seide, Vector3(0, 0.79, 0.06), Vector3.UP, true)

	# Beine: Schenkel hoch zum Knie, Schiene hinab, Spitze wie eine Nadel.
	var bg := Vector3(0, 0.5, 0.03)
	var beine_a := KreaturenBau.S.new(pu.glied("beine_a", bg), bg)
	var beine_b := KreaturenBau.S.new(pu.glied("beine_b", bg), bg)
	for s: float in [-1.0, 1.0]:
		for i in 4:
			var ziel := beine_a if (i % 2 == 0) == (s < 0.0) else beine_b
			var lage: Array = _BEINE[i]
			var spiegel := Vector3(s, 1, 1)
			var huefte: Vector3 = lage[0] * spiegel
			var knie: Vector3 = lage[1] * spiegel
			var ferse: Vector3 = lage[2] * spiegel
			var spitze: Vector3 = lage[3] * spiegel
			ziel.strebe(huefte, knie, 0.05, 0.036, bein)
			ziel.t(Stil3D.kugel(0.05, -1.0, 6), panzer, knie)
			ziel.strebe(knie, ferse, 0.036, 0.028, bein)
			ziel.strebe(ferse, spitze, 0.03, 0.008, seide)
			ziel.ring(0.043, 0.013, leit, knie.lerp(ferse, 0.3), ferse - knie, false, 0.8)

	# Oberkörper: Gelenkkugel im Rockbund, schmaler Leib, Schleiermantel.
	var og := Vector3(0, 0.77, 0.06)
	var o := KreaturenBau.S.new(pu.glied("ober", og), og)
	o.t(Stil3D.kugel(0.12, -1.0, 10), robe, og)
	o.strebe(og, Vector3(0, 1.08, 0.07), 0.1, 0.125, robe)
	o.t(Stil3D.kugel(0.2, 0.26, 12), schleier, Vector3(0, 1.1, 0.06))
	o.t(Stil3D.zylinder(0.13, 0.235, 0.15, 12), schleier, Vector3(0, 1.04, 0.06))
	o.ring(0.232, 0.018, seide, Vector3(0, 0.97, 0.06), Vector3.UP, false)
	for i in 3:  # Stickerei auf dem Leib
		o.t(Stil3D.box(0.042 - 0.008 * float(i), 0.042 - 0.008 * float(i), 0.02), leit,
			Vector3(0, 0.93 - 0.052 * float(i), 0.18 - 0.006 * float(i)), Vector3(0, 0, 45), false, 0.8)
	# Kapuze mit Saum; der Schleier fällt über Rücken und Schultern.
	var c := Vector3(0, 1.37, 0.09)
	o.t(Stil3D.kugel(0.2, 0.44, 12), schleier, c)
	o.tb(Stil3D.kegel(0.17, 0.42, 10), schleier, KreaturenBau._zu(Vector3(0, -0.8, -0.55)), c + Vector3(0, -0.15, -0.16))
	for s: float in [-1.0, 1.0]:
		o.dreieck(Vector3(0.11 * s, 1.3, -0.07), Vector3(0.36 * s, 0.76, -0.12), Vector3(0.02 * s, 0.84, -0.25), 0.02, robe)
	var saum := Basis.from_scale(Vector3(0.9, 1, 1)) * KreaturenBau._zu(Vector3(0, 0.08, 1))
	var tor := TorusMesh.new()
	tor.inner_radius = 0.165
	tor.outer_radius = 0.203
	tor.rings = 16
	tor.ring_segments = 5
	o.tb(tor, seide, saum, c + Vector3(0, -0.01, 0.12), false)
	# Porzellanmaske: spitzes Oval, sechs Lichter in dunklen Höhlen, ein Sprung.
	var flach := Basis.from_scale(Vector3(1, 1, 0.55))
	var m := c + Vector3(0, 0.005, 0.15)
	o.tb(Stil3D.kugel(0.155, 0.36, 12), _p("schwarz"), Basis.from_scale(Vector3(1, 1, 0.6)), c + Vector3(0, -0.01, 0.12), false)
	o.tb(Stil3D.kugel(0.136, 0.31, 14), porzellan, flach, m)
	o.tb(Stil3D.kegel(0.12, 0.13, 10), porzellan, Basis.from_scale(Vector3(1, 1, 0.7)) * Basis(Vector3.RIGHT, PI),
		m + Vector3(0, -0.138, 0))
	for v: Vector3 in [Vector3(0.056, -0.008, 0.035), Vector3(0.034, 0.078, 0.02), Vector3(0.092, 0.056, 0.021)]:
		for s: float in [-1.0, 1.0]:
			var vorn := 0.075 * sqrt(1.0 - v.x * v.x / 0.0185 - v.y * v.y / 0.024)
			var mitte := m + Vector3(v.x * s, v.y, vorn)
			o.t(Stil3D.kugel(v.z * 0.92, v.z * 2.7, 8 if v.z > 0.03 else 6), _p("schwarz"), mitte + Vector3(0, 0, -0.012),
				Vector3(0, 0, -28.0 * s), false)
			o.t(Stil3D.kugel(v.z * 0.6, -1.0, 6), leit, mitte + Vector3(0, 0, v.z * 0.42), Vector3.ZERO, false, 1.0)
	_faden(o, m + Vector3(-0.045, 0.136, 0.029), m + Vector3(-0.012, 0.086, 0.064), 0.012, _p("schatten"))
	_faden(o, m + Vector3(-0.012, 0.086, 0.064), m + Vector3(-0.03, 0.036, 0.073), 0.01, _p("schatten"))
	_faden(o, m + Vector3(-0.012, 0.086, 0.064), m + Vector3(0.014, 0.062, 0.071), 0.009, _p("schatten"))
	# Nadelfächer hinter der Kapuze, dazwischen ein Netz.
	var fg := c + Vector3(0, 0.04, -0.1)
	var ebene := Basis(Vector3.RIGHT, deg_to_rad(-14.0))
	var strahlen: Array[Vector3] = []
	for i in 7:
		var w := deg_to_rad(-81.0 + 27.0 * float(i))
		var d := ebene * Vector3(sin(w), cos(w), 0)
		var lang := 0.52 - 0.025 * absf(float(i) - 3.0)
		strahlen.append(d)
		o.tb(Stil3D.zylinder(0.006, 0.019, lang - 0.12, 6), nadel, KreaturenBau._zu(d), fg + d * (lang + 0.12) * 0.5)
		o.t(Stil3D.kugel(0.024, -1.0, 6), leit, fg + d * lang, Vector3.ZERO, false, 1.0)
	for i in 6:
		for rad: float in [0.29, 0.39]:
			_faden(o, fg + strahlen[i] * rad, fg + strahlen[i + 1] * rad, 0.014, leit, 0.7)

	# Puppenarme: links ein Stickrahmen mit Netz, rechts die Spindel am Faden.
	for s: float in [-1.0, 1.0]:
		var schulter := Vector3(0.19 * s, 1.1, 0.08)
		var ellbogen := Vector3(0.43 * s, 0.95, 0.15)
		var hand := Vector3(0.27, 1.11, 0.42) if s > 0.0 else Vector3(-0.32, 1.0, 0.44)
		var arm := KreaturenBau.S.new(pu.glied("arm_l" if s < 0.0 else "arm_r", schulter, Vector3.ZERO, "ober"), schulter)
		arm.t(Stil3D.kugel(0.062, -1.0, 8), schleier, schulter)
		arm.strebe(schulter, ellbogen, 0.036, 0.029, porzellan)
		arm.t(Stil3D.kugel(0.04, -1.0, 6), nadel, ellbogen)
		arm.strebe(ellbogen, hand, 0.031, 0.022, porzellan)
		arm.t(Stil3D.kugel(0.036, -1.0, 6), porzellan, hand)
		for i in 3:
			var fd := Vector3((-0.15 + 0.35 * float(i)) * -s, 0.25 - 0.3 * float(i), 0.9)
			arm.tb(Stil3D.kegel(0.015, 0.11, 6), porzellan, KreaturenBau._zu(fd), hand + fd.normalized() * 0.07,
				false)
		if s > 0.0:
			var unten := hand + Vector3(0.0, -0.36, 0.09)
			_faden(arm, hand + Vector3(0, 0, 0.09), unten, 0.014, leit, 0.7)
			arm.strebe(unten + Vector3(0, 0.05, 0), unten + Vector3(0, -0.19, 0), 0.015, 0.006, nadel)
			arm.t(Stil3D.kugel(0.058, 0.13, 8), leit, unten + Vector3(0, -0.05, 0), Vector3.ZERO, true, 0.75)
		else:
			var mr := hand + Vector3(-0.03, 0.15, 0.07)
			var blick := Vector3(-0.25, 0.25, 1).normalized()
			arm.ring(0.13, 0.016, seide, mr, blick, true)
			var zur := KreaturenBau._zu(blick)
			for i in 3:
				var w := PI * float(i) / 3.0
				var q := zur * Vector3(sin(w), 0, cos(w)) * 0.125
				_faden(arm, mr - q, mr + q, 0.011, leit, 0.7)

	pu.meta("anker_kopf", c + Vector3(0, 0.24, 0) - og).meta("anker_kopf_glied", "ober")
	pu.meta("anker_ruecken", hl + Vector3(0, 0.36, -0.05)).meta("brust_y", 0.5).meta("ring_faktor", 1.35)


## Netzhalle: ein gebrochener Steinbogen, darin ein großes Radnetz mit
## Tautropfen; vier Kokons hängen in den Fäden. 6,9 breit, 4,2 hoch.
static func mittelstueck(stil: Dictionary) -> Bausatz:
	var leit: Color = stil.get("leit", _p("seele"))
	var wand: Color = stil.get("wand", _p("stein"))
	var stein := wand.lerp(_p("stein_dunkel"), 0.4)
	var seide := _p("fell_hell")
	var faden := seide.lerp(leit, 0.35)
	var b := Bausatz.new()
	b.sparsam = true
	var s := KreaturenBau.S.new(b)
	# Pfeiler aus versetzten Quadern, auf Sockeln.
	for seite: float in [-1.0, 1.0]:
		s.fasen(Vector3(0.98, 0.34, 0.96), stein * 0.9, Vector3(2.92 * seite, 0.17, 0), Vector3(0, 4.0 * seite, 0), true, 0.0, 0.07)
		for i in 4:
			var ruck := 0.03 * float((i + (2 if seite > 0.0 else 1)) % 3 - 1)
			s.fasen(Vector3(0.78 - 0.02 * float(i % 2), 0.65, 0.74), stein * (0.96 + 0.05 * float(i % 3)),
				Vector3(2.92 * seite + ruck, 0.64 + 0.64 * float(i), ruck), Vector3(0, 5.0 * float(i % 3 - 1), 0), true, 0.0, 0.08)
	# Bogen: ein Stein fehlt, einer ist abgesackt.
	for i in 7:
		if i == 4:
			continue
		var w := PI * (float(i) + 0.5) / 7.0
		var tangente := atan2(1.1 * cos(w), -2.9 * sin(w))
		var tief := -0.1 if i == 3 else 0.0
		s.t(Stil3D.box(1.12 if absf(float(i) - 3.0) < 2.5 else 0.86, 0.5, 0.66), stein * (0.94 + 0.05 * float(i % 3)),
			Vector3(2.9 * cos(w), 2.85 + 1.1 * sin(w) + tief, 0), Vector3(0, 0, rad_to_deg(tangente) + (5.0 if i == 3 else 0.0)))
	# Radnetz: Speichen bis an Stein und Boden, Ringe mit Lücken.
	var n := Vector3(0.12, 1.55, 0.1)
	var enden: Array[Vector3] = [Vector3(2.55, 1.65, 0.1), Vector3(2.55, 2.6, 0.1), Vector3(1.75, 3.5, 0.1),
		Vector3(0.7, 3.72, 0.1), Vector3(-0.5, 3.68, 0.1), Vector3(-1.75, 3.4, 0.1), Vector3(-2.55, 2.6, 0.1),
		Vector3(-2.55, 1.65, 0.1), Vector3(-2.5, 0.7, 0.1), Vector3(-1.5, 0.0, 0.18), Vector3(-0.35, 0.0, 0.22),
		Vector3(0.75, 0.0, 0.22), Vector3(1.75, 0.0, 0.18), Vector3(2.5, 0.7, 0.1)]
	var anzahl := enden.size()
	for i in anzahl:
		_faden(s, n, enden[i], 0.042, faden, 0.35)
	for ring in 7:
		var t := 0.13 + 0.125 * float(ring)
		for i in anzahl:
			if (i * 5 + ring * 3) % 17 == 0:
				continue
			var a := n.lerp(enden[i], t + 0.012 * float(i % 3))
			var z := n.lerp(enden[(i + 1) % anzahl], t + 0.012 * float((i + 1) % anzahl % 3))
			_faden(s, a, z, 0.03, faden, 0.35)
			if (i * 3 + ring * 5) % 11 == 0:  # Tautropfen
				s.t(Stil3D.kugel(0.05, -1.0, 6), leit, a, Vector3.ZERO, false, 1.0)
	s.t(Stil3D.kugel(0.13, 0.13, 10), leit, n, Vector3(90, 0, 0), false, 0.9)
	# Kokons: [Lage, Radius, Höhe, Neigung]
	for v: Array in [[Vector3(-1.5, 1.85, 0.34), 0.27, 1.05, 4.0], [Vector3(1.4, 1.2, 0.36), 0.3, 1.15, -5.0],
			[Vector3(2.2, 2.3, 0.34), 0.2, 0.72, 3.0], [Vector3(-2.2, 0.62, 0.5), 0.24, 0.92, -7.0]]:
		var ort: Vector3 = v[0]
		var rad: float = v[1]
		var hoch: float = v[2]
		var dreh := Vector3(0, 0, v[3])
		var lage := Basis.from_euler(dreh * KreaturenBau.GRAD)
		s.t(Stil3D.kugel(rad, hoch, 10), seide * 0.88, ort, dreh)
		for i in 2:
			var y := (float(i) - 0.5) * hoch * 0.44
			var rr := rad * sqrt(1.0 - pow(y / (hoch * 0.5), 2.0))
			s.ring(rr + 0.006, 0.018, seide * 0.66, ort + lage * Vector3(0, y, 0), lage * Vector3(0.5 * float(i) - 0.25, 1, 0.15))
		s.t(Stil3D.kugel(rad * 0.4, hoch * 0.3, 8), leit, ort + lage * Vector3(0, 0.02, rad * 0.72), dreh, false, 0.6)
		_faden(s, ort + lage * Vector3(0, hoch * 0.46, 0), ort + Vector3(0.08, hoch * 0.5 + 0.7, -0.22), 0.05, faden, 0.2)
	# Seidenteppich am Fuß der Pfeiler und Spannfäden nach vorn.
	for seite: float in [-1.0, 1.0]:
		s.tb(Stil3D.kugel(0.72, 0.36, 12), seide * 0.72, Basis.from_scale(Vector3(1, 1, 0.8)), Vector3(2.72 * seite, 0.02, 0.35))
		for i in 3:
			_faden(s, Vector3(2.7 * seite, 1.3 + 0.5 * float(i), 0.36), Vector3((2.0 + 0.5 * float(i)) * seite, 0.02, 0.95),
				0.03, faden, 0.3)
	return b
