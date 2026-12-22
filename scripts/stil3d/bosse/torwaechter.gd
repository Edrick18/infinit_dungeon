extends RefCounted
## Der Torwächter (großer Boss, Ebene 150): Steinkoloss, bis zur Hüfte im
## Boden, der einen leuchtenden Torbogen auf den Schultern trägt. Seine Arme
## sind abgebrochen und kämpfen als eigene Figuren (schildarm, schlagarm);
## geblieben sind Stümpfe mit glühender Bruchfläche und gerissenen Ketten.
## Arena: offene Kathedrale unter Sternen.
##
## Silhouette: breiter Steinblock, dahinter ein heller Torbogen wie ein Kranz, davor der
## Helm. Glieder: koerper > kopf, torbogen; ruhende Trümmer im Rumpf.

const GRAD := PI / 180.0
const GROESSE := 1.05
const ANIM := "boss_torwaechter"

## Schwer und langsam: Angriff = der ganze Leib stürzt vor; Phase = er
## stemmt sich hoch, der Bogen ruckt.
const PROFIL := {
	"koerper": {"idle": [0, 1.3, 0.24, 0.0, 0], "geh": [2, 2.0, 0.8, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.28, Vector3(-9, 0, 0)], [0.36, Vector3(-9, 0, 0)], [0.48, Vector3(17, 0, 0)],
			[0.6, Vector3(15, 0, 0)], [0.95, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-4, 0, 2)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-9, 0, 0)], [0.5, Vector3(-9, 0, 3)], [0.65, Vector3(-9, 0, -3)],
			[0.8, Vector3(-9, 0, 3)], [0.95, Vector3(-9, 0, 0)], [1.4, Vector3.ZERO]]},
	"kopf": {"idle": [1, 11.0, 0.09, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.28, Vector3(-10, 0, 0)], [0.48, Vector3(12, 0, 0)], [0.95, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-8, 10, 0)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(-20, 0, 0)], [0.95, Vector3(-20, 0, 0)], [1.4, Vector3.ZERO]]},
	"torbogen": {"idle": [0, 0.8, 0.24, 1.2, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.3, Vector3(3, 0, 0)], [0.5, Vector3(-4, 0, 0)], [0.62, Vector3(2, 0, 0)],
			[0.95, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.4, Vector3(0, 0, 2)], [0.55, Vector3(0, 0, -2)], [0.7, Vector3(0, 0, 2)],
			[0.85, Vector3(0, 0, -2)], [1.4, Vector3.ZERO]]},
	"hub": {"phase": [[0.0, Vector3.ZERO], [0.35, Vector3(0.0, 0.0, 0.05)], [0.95, Vector3(0.0, 0.0, 0.05)],
		[1.4, Vector3.ZERO]]},
}
const POSEN := {"woge": "phase", "ruf": "phase"}

## Nachtblauer Marmor unter Sternen: kaltes Licht, ruhige Luft, kaum Fackeln.
const STIL := {
	"misch": {"boden": ["geist_tief", 0.35], "wand": ["marmor", 0.3], "deckel": ["geist_tief", 0.35],
		"moos": ["mitternacht", 0.5], "fuge": ["treppe_licht", 0.85], "laterne": ["stern", 0.6],
		"tief": ["nacht", 0.7], "nebel": ["mitternacht", 0.75], "funke": ["stern", 0.9],
		"ambient": ["stern", 0.45], "licht": ["stern", 0.7]},
	"mal": {"licht_energie": 1.1, "fackel_anteil": 0.3, "partikel_menge": 1.2},
	"plus": {"risse": 0.2, "streu_anteil": 0.06, "vignette_plus": 0.05},
	"setze": {"partikel": "irrlicht", "laterne_flackern": 0.0, "muster": 2, "saeule": "saeule",
		"kronen": ["saeulenstumpf", "bruchkante", "zinnen"],
		"deko_varianten": {"felsbrocken": ["saeulentrommel", "truemmer"], "knochen": ["truemmer", "kerzen"],
			"grabstein": ["saeulentrommel", "kerzen"], "pilz": ["truemmer"], "amboss": ["saeulentrommel"],
			"fass": ["saeulentrommel", "truemmer"]}},
	"streu": ["truemmer"],
}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


## Steinfarben, geteilt mit den beiden Armen.
static func farben() -> Dictionary:
	return {"stein": _p("stein").lerp(_p("geist_tief"), 0.22), "dunkel": _p("stein_dunkel").lerp(_p("mitternacht"), 0.3),
		"kante": _p("stein_hell").lerp(_p("geist"), 0.3), "eisen": _p("eisen").darkened(0.25)}


## Aufgebrochener Boden: dunkler Grund und ein Kranz gekippter Platten (steht
## still, auch wenn sich die Figur bewegt).
static func truemmer(r: KreaturenBau.S, radius: float, zahl: int, groesse: float, f: Dictionary) -> void:
	var dunkel: Color = f["dunkel"]
	var stein: Color = f["stein"]
	r.t(Stil3D.zylinder(radius * 0.86, radius, 0.05, 12), _p("nacht"), Vector3(0, 0.025, 0), Vector3.ZERO, false)
	for i in zahl:
		var w := TAU * i / float(zahl) + 0.2
		var weit := radius * (1.0 + 0.08 * float(i % 3))
		r.fasen(Vector3(0.3 + 0.05 * float(i % 2), 0.13, 0.26) * groesse, dunkel if i % 2 == 0 else stein * 0.85,
			Vector3(sin(w) * weit, (0.12 + 0.03 * float(i % 3)) * groesse, cos(w) * weit * 0.78),
			Vector3(-26.0 - 6.0 * float(i % 3), rad_to_deg(w), 6.0 * float(i % 3 - 1)))


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	pu.meta("wippen", 0.0).meta("drehung", 0.0).meta("hat_krone", true)
	var leit: Color = k.get("leit", _p("treppe_licht"))
	var hell := leit.lerp(_p("weiss"), 0.3)
	var f := farben()
	var stein: Color = f["stein"]
	var dunkel: Color = f["dunkel"]
	var kante: Color = f["kante"]
	var eisen: Color = f["eisen"]
	var tief := _p("nacht")
	truemmer(KreaturenBau.S.new(pu.rumpf), 0.82, 11, 1.0, f)
	# Leib aus wenigen großen Blöcken
	var fuss := Vector3(0, 0.0, -0.02)
	var l := KreaturenBau.S.new(pu.glied("koerper", fuss), fuss)
	l.fasen(Vector3(0.98, 0.42, 0.64), dunkel, Vector3(0, 0.2, 0.0), Vector3.ZERO, true, 0.0, 0.07)
	l.fasen(Vector3(1.24, 0.56, 0.72), stein, Vector3(0, 0.66, 0.02), Vector3(-4, 0, 0), true, 0.0, 0.1)
	# Tor in der Brust: zwei Flügel, durch den Spalt dringt Licht
	l.fasen(Vector3(0.66, 0.6, 0.12), kante, Vector3(0, 0.58, 0.36), Vector3(-4, 0, 0), true, 0.0, 0.03)
	l.t(Stil3D.box(0.54, 0.5, 0.05), hell, Vector3(0, 0.58, 0.415), Vector3(-4, 0, 0), false, 1.0)
	for s: float in [-1.0, 1.0]:
		l.fasen(Vector3(0.215, 0.5, 0.06), dunkel, Vector3(0.15 * s, 0.58, 0.45), Vector3(-4, 0, 0), true, 0.0, 0.015)
		l.t(Stil3D.box(0.215, 0.05, 0.03), eisen, Vector3(0.15 * s, 0.73, 0.475), Vector3(-4, 0, 0), false)
		l.t(Stil3D.box(0.215, 0.05, 0.03), eisen, Vector3(0.15 * s, 0.43, 0.495), Vector3(-4, 0, 0), false)
	# Schulterblöcke und Armstümpfe
	for s: float in [-1.0, 1.0]:
		l.fasen(Vector3(0.54, 0.46, 0.68), stein * 1.06, Vector3(0.72 * s, 1.0, -0.02), Vector3(0, 0, -8.0 * s), true, 0.0, 0.09)
		l.fasen(Vector3(0.6, 0.12, 0.74), kante, Vector3(0.71 * s, 1.24, -0.02), Vector3(0, 0, -8.0 * s), true, 0.0, 0.03)
		var st := Vector3(0.98 * s, 0.93, 0.05)
		var zug := Vector3(1.0 * s, -0.28, 0.12).normalized()
		l.tb(Stil3D.zylinder(0.215, 0.245, 0.3, 10), dunkel, KreaturenBau._zu(zug), st + zug * 0.1)
		l.tb(Stil3D.zylinder(0.13, 0.175, 0.05, 10), leit, KreaturenBau._zu(zug), st + zug * 0.265, false, 1.0)
		for i in 5:
			var w := (10.0 + i * 72.0) * GRAD
			var aus := Vector3(0, cos(w), sin(w)) * 0.18
			l.strebe(st + zug * 0.2 + aus, st + zug * (0.33 + 0.07 * float(i % 2)) + aus, 0.06, 0.0, dunkel if i % 2 == 0 else stein)
		# Eisenring und gerissene Kette
		l.ring(0.25, 0.04, eisen, st + zug * 0.03, zug, true)
		for i in 5:
			var p := st + Vector3((0.05 + 0.025 * i) * s, -0.27 - i * 0.11, 0.2 + 0.012 * i)
			l.ring(0.066, 0.022, eisen * 1.3, p, Vector3(1, 0, 0.3) if i % 2 == 0 else Vector3(0.3, 0, 1), false, 0.0)
		# Risse in Leitfarbe über Schulter und Brust
		l.t(Stil3D.box(0.035, 0.24, 0.03), leit, Vector3(0.68 * s, 1.04, 0.33), Vector3(0, 0, 28.0 * s), false, 1.0)
		l.t(Stil3D.box(0.035, 0.17, 0.03), leit, Vector3(0.76 * s, 0.9, 0.335), Vector3(0, 0, -34.0 * s), false, 1.0)
		l.t(Stil3D.box(0.035, 0.2, 0.03), leit, Vector3(0.5 * s, 0.72, 0.39), Vector3(-4, 0, -18.0 * s), false, 0.9)
	# Kopf: Helm wie ein Wehrturm, Sehschlitz in Kreuzform
	var kg := Vector3(0, 1.0, 0.14)
	var kopf := KreaturenBau.S.new(pu.glied("kopf", kg, Vector3.ZERO, "koerper"), kg)
	var kz := kg + Vector3(0, 0.26, 0.12)
	kopf.fasen(Vector3(0.34, 0.2, 0.3), dunkel, kg + Vector3(0, 0.03, 0.02))
	kopf.fasen(Vector3(0.52, 0.52, 0.46), kante, kz, Vector3.ZERO, true, 0.0, 0.08)
	kopf.t(Stil3D.box(0.4, 0.11, 0.03), tief, kz + Vector3(0, 0.03, 0.222), Vector3.ZERO, false)
	kopf.t(Stil3D.box(0.09, 0.34, 0.03), tief, kz + Vector3(0, -0.06, 0.222), Vector3.ZERO, false)
	kopf.fasen(Vector3(0.58, 0.09, 0.14), stein, kz + Vector3(0, 0.13, 0.2), Vector3(10, 0, 0))
	for s: float in [-1.0, 1.0]:
		kopf.t(Stil3D.box(0.13, 0.075, 0.03), hell, kz + Vector3(0.105 * s, 0.03, 0.232), Vector3.ZERO, false, 1.0)
		kopf.fasen(Vector3(0.13, 0.16, 0.44), stein, kz + Vector3(0.23 * s, 0.29, 0.0))
	kopf.fasen(Vector3(0.14, 0.16, 0.13), stein, kz + Vector3(0, 0.29, 0.155))
	# Torbogen auf den Schultern, wie ein Kranz hinter dem Kopf: Fußsteine,
	# Keilsteine, Leuchtband; darin steht der Nachthimmel hinter dem Tor
	var tg := Vector3(0, 1.22, -0.16)
	var tor := KreaturenBau.S.new(pu.glied("torbogen", tg, Vector3.ZERO, "koerper"), tg)
	var mitte := Vector3(0, 1.35, -0.18)
	var rund := 0.86
	for s: float in [-1.0, 1.0]:
		tor.fasen(Vector3(0.38, 0.14, 0.44), kante, Vector3(0.84 * s, 1.31, -0.18), Vector3(0, 0, -8.0 * s))
	for i in 9:
		var w := (10.0 + i * 20.0) * GRAD
		var aus := Vector3(cos(w), sin(w), 0)
		var schluss := i == 4
		tor.fasen(Vector3(0.36 if schluss else 0.27, 0.33, 0.4 if schluss else 0.32), kante if i % 2 == 0 else stein,
			mitte + aus * (rund + (0.05 if schluss else 0.0)), Vector3(0, 0, rad_to_deg(w)))
		tor.t(Stil3D.box(0.075, 0.33, 0.36), hell, mitte + aus * 0.705, Vector3(0, 0, rad_to_deg(w)), false, 1.0)
	tor.t(Stil3D.kugel(0.1, 0.24, 8), leit, mitte + Vector3(0, rund + 0.04, 0.2), Vector3.ZERO, false, 1.0)
	tor.t(Stil3D.zylinder(0.72, 0.72, 0.08, 18), _p("mitternacht").lerp(tief, 0.35), mitte, Vector3(90, 0, 0), false, 0.25)
	for st: Array in [[-0.44, 0.36, 0.044], [-0.28, 0.53, 0.028], [0.03, 0.58, 0.036], [0.37, 0.42, 0.048], [0.54, 0.24, 0.03],
			[-0.55, 0.18, 0.028], [0.22, 0.58, 0.022], [-0.12, 0.5, 0.022]]:
		tor.t(Stil3D.kugel(st[2], -1.0, 6), _p("stern"), mitte + Vector3(st[0], st[1], 0.05), Vector3.ZERO, false, 1.0)
		tor.t(Stil3D.kugel(st[2], -1.0, 6), _p("stern"), mitte + Vector3(st[0], st[1], -0.05), Vector3.ZERO, false, 1.0)
	pu.meta("anker_kopf", kz + Vector3(0, 0.4, 0) - kg).meta("anker_kopf_glied", "kopf")
	pu.meta("anker_ruecken", Vector3(0, 0.95, -0.42)).meta("brust_y", 0.75).meta("ring_faktor", 1.0)


## Chor einer offenen Kathedrale: drei Spitzbogenfenster auf Bündelpfeilern,
## im mittleren leuchtet eine Rose; der rechte Bogen ist eingestürzt.
static func mittelstueck(_stil: Dictionary) -> Bausatz:
	var b := Bausatz.new()
	var s := KreaturenBau.S.new(b)
	var marmor := _p("marmor").lerp(_p("geist_tief"), 0.5)
	var schatten := marmor * 0.72
	var leit := _p("treppe_licht")
	var hell := leit.lerp(_p("weiss"), 0.4)
	for i in 2:
		s.fasen(Vector3(6.6 - i * 0.9, 0.22, 1.9 - i * 0.5), schatten if i == 0 else marmor * 0.86, Vector3(0, 0.11 + i * 0.22, 0.1 - i * 0.12),
			Vector3.ZERO, true, 0.0, 0.05)
	# Pfeiler: die inneren hoch, außen niedriger, rechts außen gebrochen
	for n: Array in [[-1.15, 3.0], [1.15, 3.0], [-2.75, 2.1], [2.75, 1.25]]:
		var x: float = n[0]
		var h: float = n[1]
		s.fasen(Vector3(0.62, 0.3, 0.62), schatten, Vector3(x, 0.55, -0.3))
		s.t(Stil3D.zylinder(0.2, 0.22, h, 10), marmor, Vector3(x, 0.6 + h * 0.5, -0.3))
		for v: float in [-1.0, 1.0]:
			s.t(Stil3D.zylinder(0.075, 0.075, h, 6), marmor * 1.1, Vector3(x + 0.19 * v, 0.6 + h * 0.5, -0.14))
		if x < 2.0:
			s.fasen(Vector3(0.62, 0.2, 0.6), marmor * 1.1, Vector3(x, 0.66 + h, -0.3))
	_bogen(s, Vector3(0, 3.72, -0.3), 1.15, 1.35, 6, 0.27, marmor, hell)
	_bogen(s, Vector3(-1.95, 2.82, -0.3), 0.8, 1.0, 5, 0.2, marmor, leit)
	# Eingestürzter Bogen rechts: nur der Ansatz steht noch, der Rest liegt da
	for i in 2:
		s.fasen(Vector3(0.3, 0.36, 0.3), marmor if i == 0 else schatten, Vector3(1.38 + i * 0.14, 3.0 + i * 0.3, -0.3), Vector3(0, 0, 16.0 + i * 16.0))
	s.strebe(Vector3(2.62, 1.75, -0.3), Vector3(2.72, 2.15, -0.34), 0.2, 0.05, marmor)
	for t: Array in [[2.1, 0.5, 0.5, 24.0], [2.5, 0.34, 0.95, -38.0], [1.75, 0.32, 0.9, 62.0], [3.05, 0.16, 0.75, 10.0]]:
		s.fasen(Vector3(0.42, 0.3, 0.32), marmor * 0.9, Vector3(t[0], t[1], t[2]), Vector3(8, t[3], 14))
	s.t(Stil3D.zylinder(0.2, 0.2, 0.8, 10), marmor, Vector3(-2.35, 0.42, 0.95), Vector3(0, 24, 90))
	# Rose im Mittelfenster: Ring, Speichen und Lichtkern
	var rose := Vector3(0, 3.7, -0.3)
	s.ring(0.74, 0.085, marmor * 1.1, rose, Vector3.BACK, true)
	s.ring(0.63, 0.035, leit, rose, Vector3.BACK, false, 1.0)
	s.t(Stil3D.kugel(0.2, 0.4, 10), hell, rose, Vector3.ZERO, true, 1.0)
	for i in 8:
		var w := (i * 45.0 + 22.5) * GRAD
		var aus := Vector3(cos(w), sin(w), 0)
		s.strebe(rose + aus * 0.18, rose + aus * 0.7, 0.04, 0.05, marmor, true)
		s.t(Stil3D.kugel(0.075, -1.0, 6), leit, rose + Vector3(cos(w + PI / 8.0), sin(w + PI / 8.0), 0) * 0.44, Vector3.ZERO, false, 1.0)
	# Schlanke Stäbe unter der Rose, Lichtband auf der Stufe
	for x: float in [-0.4, 0.4]:
		s.strebe(Vector3(x, 0.44, -0.3), Vector3(x, 3.08, -0.3), 0.055, 0.055, marmor)
	s.t(Stil3D.box(1.6, 0.04, 0.08), leit, Vector3(0, 0.45, 0.52), Vector3.ZERO, false, 1.0)
	return b


## Spitzbogen aus Keilsteinen: fuss = Mitte in Kämpferhöhe, halb = halbe
## Breite, hoch = Scheitelhöhe; innen ein Leuchtband.
static func _bogen(s: KreaturenBau.S, fuss: Vector3, halb: float, hoch: float, zahl: int, dick: float, farbe: Color, licht: Color) -> void:
	# Kreis durch Kämpfer und Scheitel, Mitte auf Kämpferhöhe
	var r := (halb * halb + hoch * hoch) / (2.0 * halb)
	var voll := asin(hoch / r)
	for seite: float in [-1.0, 1.0]:
		var m := fuss + Vector3(-(r - halb) * seite, 0, 0)
		for i in zahl:
			var w := voll * (float(i) + 0.5) / float(zahl)
			var aus := Vector3(cos(w) * seite, sin(w), 0)
			s.fasen(Vector3(dick, r * voll / float(zahl) * 1.04, dick * 1.15), farbe if i % 2 == 0 else farbe * 0.84, m + aus * r,
				Vector3(0, 0, rad_to_deg(w) * seite))
			s.t(Stil3D.box(0.04, r * voll / float(zahl) * 1.02, dick * 0.6), licht, m + aus * (r - dick * 0.55), Vector3(0, 0, rad_to_deg(w) * seite),
				false, 0.9)
	s.fasen(Vector3(dick * 1.1, dick * 1.5, dick * 1.4), farbe * 1.1, fuss + Vector3(0, hoch + dick * 0.25, 0))
