extends RefCounted
## Glockenwächter (Gelehrten-Boss, Ebene 75) und seine Arena, der Glockenhof.
##
## Eine gewaltige, gesprungene Bronzeglocke hängt an einem Balkenjoch und geht
## auf kurzen Steinbeinen. Das Joch ist zugleich die Schulter: daran hängen die
## dünnen langen Arme. Durch den Riss leuchtet der Klöppel in der Leitfarbe,
## das Gesicht sitzt als Relief auf der Glocke, der Mund auf ihrem Rand.

const GROESSE := 1.0
const ANIM := "boss_glocke"

## Drehpunkt der Glocke am Joch.
const JOCH := Vector3(0.0, 1.3, 0.0)

## Glockenprofil von unten nach oben: Höhe, Halbmesser.
const PROFIL_G := [[0.32, 0.67], [0.45, 0.645], [0.6, 0.545], [0.95, 0.44], [1.07, 0.37], [1.16, 0.22]]

const PROFIL := {
	"glocke": {"idle": [2, 4.0, 0.5, 0.0, 0], "geh": [2, 9.0, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.24, Vector3(16, 0, 0)], [0.32, Vector3(16, 0, 0)], [0.44, Vector3(-26, 0, 0)],
			[0.62, Vector3(10, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(12, 0, 5)], [0.22, Vector3(-7, 0, -3)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.22, Vector3(0, 0, 22)], [0.48, Vector3(0, 0, -24)], [0.74, Vector3(0, 0, 20)],
			[1.0, Vector3(0, 0, -12)], [1.3, Vector3.ZERO]]},
	"kloeppel": {"idle": [2, 7.0, 0.5, 2.2, 0], "geh": [2, 12.0, 0.9, 2.2, 0],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(0, 0, -14)], [0.56, Vector3(0, 0, 14)], [0.82, Vector3(0, 0, -12)],
			[1.3, Vector3.ZERO]]},
	"arm_r": {"idle": [0, 3.0, 0.5, 0.6, 0], "geh": [0, 14.0, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.24, Vector3(-120, 0, -10)], [0.32, Vector3(-120, 0, -10)],
			[0.44, Vector3(-30, 0, 14)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-10, 0, 16)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-150, 0, 16)], [0.9, Vector3(-150, 0, 16)], [1.3, Vector3.ZERO]]},
	"arm_l": {"idle": [0, 3.0, 0.5, 3.7, 0], "geh": [0, 14.0, 0.9, PI, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.24, Vector3(24, 0, -12)], [0.44, Vector3(-24, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-10, 0, -16)], [0.45, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-150, 0, -16)], [0.9, Vector3(-150, 0, -16)], [1.3, Vector3.ZERO]]},
	"wurzel": {"geh": [2, 3.0, 0.9, 1.2, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.24, Vector3(-5, 0, 0)], [0.44, Vector3(9, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-5, 0, 0)], [0.4, Vector3.ZERO]]},
	"hub": {"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(0.05, -0.02, 0.03)], [0.9, Vector3(0.05, -0.02, 0.03)],
		[1.05, Vector3(0.0, 0.05, -0.06)], [1.3, Vector3.ZERO]]},
}

## Panzer-Pose: beide Arme vor Gesicht und Riss.
const POSEN := {"panzer": {
	"arm_r": [[0.0, Vector3.ZERO], [0.25, Vector3(-52, 0, -34)], [0.95, Vector3(-52, 0, -34)], [1.25, Vector3.ZERO]],
	"arm_l": [[0.0, Vector3.ZERO], [0.25, Vector3(-52, 0, 34)], [0.95, Vector3(-52, 0, 34)], [1.25, Vector3.ZERO]],
	"hub": [[0.0, Vector3.ZERO], [0.25, Vector3(-0.02, 0.05, -0.06)], [0.95, Vector3(-0.02, 0.05, -0.06)],
		[1.25, Vector3.ZERO]]}}

## Glockenhof: kühler, heller Stein, Grünspan auf Wänden und Kronen, warme
## Lichter und Messing in den Fugen; Säulentrommeln und Trümmer am Boden.
const STIL := {
	"plus": {"risse": 0.18, "moos_wand": 0.2, "moos_deckel": 0.25, "streu_anteil": 0.05, "vignette_plus": 0.05},
	"misch": {"boden": ["marmor", 0.4], "wand": ["stein", 0.45], "deckel": ["stein", 0.4], "moos": ["krypta_moos", 0.7],
		"fuge": ["messing_hell", 0.8], "nebel": ["mitternacht", 0.35], "funke": ["messing_hell", 0.75], "licht": ["stern", 0.25],
		"laterne": ["laterne", 0.6]},
	"mal": {"fackel_anteil": 1.2, "partikel_menge": 0.7},
	"setze": {"partikel": "staub"},
	"kronen": ["saeulenstumpf", "bruchkante"],
	"streu": ["saeulentrommel", "truemmer", "saeulentrommel"],
}


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	pu.meta("wippen", 0.01).meta("drehung", 10.0).meta("hat_krone", true)
	var leit: Color = k.get("leit", Stil3D.farbe("messing_hell"))
	var bronze := Stil3D.farbe("ui_bronze").lerp(Stil3D.farbe("messing"), 0.3) * 0.86
	var dunkel := Stil3D.farbe("messing_dunkel")
	var stein := Stil3D.farbe("stein")
	var holz := Stil3D.farbe("holz") * 0.72
	var eisen := Stil3D.farbe("eisen") * 0.8
	var r := KreaturenBau.S.new(pu.rumpf)
	# Steinbeine: kurz, breit, bis in die Glocke hinein
	for s: float in [-1.0, 1.0]:
		r.fasen(Vector3(0.3, 0.12, 0.38), stein * 0.82, Vector3(0.23 * s, 0.06, 0.06))
		r.fasen(Vector3(0.24, 0.36, 0.26), stein * 0.95, Vector3(0.21 * s, 0.28, 0.0))
		for i in 3:
			r.t(Stil3D.kugel(0.05, 0.07, 8), stein * 1.08, Vector3(0.23 * s + 0.09 * float(i - 1), 0.05, 0.25))
	# Joch: Eichenbalken mit Eisenbändern, zugleich die Schultern
	r.fasen(Vector3(1.36, 0.17, 0.24), holz, JOCH + Vector3(0, 0.03, 0))
	for s: float in [-1.0, 1.0]:
		r.fasen(Vector3(0.09, 0.21, 0.28), eisen, JOCH + Vector3(0.26 * s, 0.03, 0), Vector3.ZERO, true, 0.0, 0.02)
		r.fasen(Vector3(0.1, 0.23, 0.3), eisen, JOCH + Vector3(0.63 * s, 0.03, 0), Vector3.ZERO, true, 0.0, 0.02)
	_glocke(pu, bronze, dunkel, leit)
	for s: float in [-1.0, 1.0]:
		_arm(pu, s, dunkel, eisen, stein, leit)


## Halbmesser der Glocke in Höhe y.
static func _halb(y: float) -> float:
	for i in PROFIL_G.size() - 1:
		var a: Array = PROFIL_G[i]
		var z: Array = PROFIL_G[i + 1]
		if y <= float(z[0]):
			return lerpf(float(a[1]), float(z[1]), clampf((y - float(a[0])) / (float(z[0]) - float(a[0])), 0.0, 1.0))
	return float(PROFIL_G[PROFIL_G.size() - 1][1])


## Punkt auf der Glockenwand: x quer (Bogenlänge vorn), Höhe, Abstand davor.
static func _wand(x: float, y: float, vor := 0.0) -> Vector3:
	var r := _halb(y)
	var w := x / r
	return Vector3(sin(w) * (r + vor), y, cos(w) * (r + vor))


## Lage flach auf der Glockenwand an (x, y): +Z zeigt nach außen.
static func _anliegend(x: float, y: float) -> Vector3:
	var steil := rad_to_deg(atan2(_halb(y - 0.04) - _halb(y + 0.04), 0.08))
	return Vector3(-steil, rad_to_deg(x / _halb(y)), 0)


static func _glocke(pu: Gliederpuppe, bronze: Color, dunkel: Color, leit: Color) -> void:
	var g := KreaturenBau.S.new(pu.glied("glocke", JOCH), JOCH)
	for i in PROFIL_G.size() - 1:
		var a: Array = PROFIL_G[i]
		var z: Array = PROFIL_G[i + 1]
		var h := float(z[0]) - float(a[0])
		g.t(_gerade(Stil3D.zylinder(float(z[1]), float(a[1]), h, 24)), bronze * (1.0 if i != 1 else 0.93),
			Vector3(0, float(a[0]) + h * 0.5, 0))
	# Zierringe liegen auf den Stößen: Höhe, Dicke, Überstand, Anteil Leitfarbe
	for q: Array in [[0.45, 0.06, 0.03, 0.6], [0.6, 0.05, 0.028, 0.15], [0.95, 0.055, 0.028, 0.6],
			[1.07, 0.05, 0.026, 0.15]]:
		var hr := _halb(float(q[0])) + float(q[2])
		g.t(_gerade(Stil3D.zylinder(hr - 0.006, hr + 0.006, float(q[1]), 24)), dunkel.lerp(leit, float(q[3])),
			Vector3(0, float(q[0]), 0), Vector3.ZERO, false)
	# Hohler Bauch und Henkel um das Joch
	g.t(_gerade(Stil3D.zylinder(0.6, 0.6, 0.02, 18)), Stil3D.farbe("schwarz"), Vector3(0, 0.312, 0), Vector3.ZERO, false)
	for s: float in [-1.0, 1.0]:
		g.ring(0.15, 0.035, dunkel, JOCH + Vector3(0.1 * s, -0.02, 0), Vector3.RIGHT, true)
	# Grünspan: Flecken unter den Ringen, von denen es herunterläuft
	var span := Stil3D.farbe("krypta_moos").lerp(Stil3D.farbe("hoehle_moos"), 0.35)
	for q: Array in [[-0.36, 0.88, 0.09], [-0.42, 0.52, 0.1], [0.42, 0.84, 0.07], [0.52, 0.53, 0.08], [0.95, 0.86, 0.1],
			[-0.95, 0.8, 0.12], [1.35, 0.55, 0.12], [-1.2, 0.54, 0.1], [0.18, 1.02, 0.06]]:
		var lage := Basis.from_euler(_anliegend(float(q[0]), float(q[1])) * Gliederpuppe.GRAD)
		var gr := float(q[2])
		g.tb(Stil3D.kugel(gr, 0.03, 8), span, lage * Basis(Vector3.RIGHT, PI * 0.5), _wand(float(q[0]), float(q[1])), false)
		g.tb(Stil3D.kapsel(gr * 0.24, gr * 2.1, 6), span * 0.92, lage,
			_wand(float(q[0]) + gr * 0.4, float(q[1]) - gr * 0.85), false)
	_gesicht(g, bronze, dunkel, leit)
	# Klöppel: im Riss sichtbar, hängt am Glockenscheitel
	var kg := Vector3(0, 1.05, 0.0)
	var kl := KreaturenBau.S.new(pu.glied("kloeppel", kg, Vector3.ZERO, "glocke"), kg)
	kl.strebe(Vector3(0, 0.93, 0.455), Vector3(0, 0.7, 0.5), 0.022, 0.032, leit * 0.85, false, false, 0.5)
	kl.t(Stil3D.kugel(0.12, 0.25, 12), leit, Vector3(0, 0.65, 0.485), Vector3.ZERO, false, 0.8)
	kl.t(Stil3D.kapsel(0.05, 0.17, 8), leit * 0.9, Vector3(0, 0.51, 0.62), Vector3(-12, 0, 0), false, 0.6)
	pu.meta("anker_kopf", Vector3(0, 0.14, 0)).meta("anker_kopf_glied", "glocke")
	pu.meta("anker_ruecken", Vector3(0, 0.85, -0.45)).meta("brust_y", 0.3).meta("ring_faktor", 1.3)


## Der Riss liegt vor den Zierringen, sonst liefen sie über ihn hinweg.
const RISS_VOR := 0.035


## Riss und Relief: zwei Höhlenaugen unter schweren Brauen, auf dem Rand der
## Mund — der Riss geht mitten hindurch.
static func _gesicht(g: KreaturenBau.S, bronze: Color, dunkel: Color, leit: Color) -> void:
	var schwarz := Stil3D.farbe("schwarz")
	# Riss: gezackter Spalt vom Rand bis zur Schulter, in der Mitte weit offen
	var riss := [[0.322, -0.03, 0.05], [0.43, 0.04, 0.1], [0.54, -0.03, 0.12], [0.66, 0.02, 0.155], [0.77, -0.03, 0.1],
		[0.87, 0.04, 0.065], [0.95, -0.01, 0.035], [1.05, 0.06, 0.012]]
	for i in riss.size() - 1:
		var u: Array = riss[i]
		var o: Array = riss[i + 1]
		var ul := _wand(float(u[1]) - float(u[2]), float(u[0]), RISS_VOR)
		var ur := _wand(float(u[1]) + float(u[2]), float(u[0]), RISS_VOR)
		var ol := _wand(float(o[1]) - float(o[2]), float(o[0]), RISS_VOR)
		var oben_r := _wand(float(o[1]) + float(o[2]), float(o[0]), RISS_VOR)
		g.dreieck(ul, ur, oben_r, 0.02, schwarz, false)
		g.dreieck(ul, oben_r, ol, 0.02, schwarz, false)
	for s: float in [-1.0, 1.0]:
		g.auge(_wand(0.25 * s, 0.77, -0.02), 0.085, {"hohl": true, "iris": leit, "iris_leuchten": 0.9, "seite": s, "hoch": 0.9,
			"glanz": false})
		g.fasen(Vector3(0.28, 0.08, 0.11), bronze * 1.12, _wand(0.26 * s, 0.872, 0.02),
			_anliegend(0.26 * s, 0.872) + Vector3(0, 0, 20.0 * s), true, 0.0, 0.025)
		# Mund: dunkler Spalt zwischen Rand und Wulst, die Winkel nach oben gezogen
		var u0 := _wand(0.1 * s, 0.5, RISS_VOR)
		var o0 := _wand(0.1 * s, 0.6, RISS_VOR)
		var u1 := _wand(0.36 * s, 0.52, RISS_VOR)
		var o1 := _wand(0.36 * s, 0.615, RISS_VOR)
		var spitze := _wand(0.5 * s, 0.66, RISS_VOR - 0.005)
		g.dreieck(u0, u1, o1, 0.03, schwarz, false)
		g.dreieck(u0, o1, o0, 0.03, schwarz, false)
		g.dreieck(u1, spitze, o1, 0.03, schwarz, false)
		for i in 3:  # Zähne: Bronzezacken von unten
			var x := (0.17 + 0.09 * float(i)) * s
			g.tb(_gerade(Stil3D.kegel(0.036, 0.1, 4)), dunkel.lerp(leit, 0.75),
				Basis.from_euler(Vector3(-20, rad_to_deg(x / 0.6), 0) * Gliederpuppe.GRAD),
				_wand(x, 0.535 + 0.008 * float(i), RISS_VOR + 0.012), false)


## Dünner langer Arm am Jochende: Bronzestangen, Kugelgelenke, Steinpranke.
static func _arm(pu: Gliederpuppe, s: float, stange: Color, eisen: Color, stein: Color, leit: Color) -> void:
	var sg := JOCH + Vector3(0.71 * s, 0.03, 0.0)
	var a := KreaturenBau.S.new(pu.glied("arm_r" if s > 0.0 else "arm_l", sg), sg)
	var ellbogen := Vector3(0.96 * s, 0.84, 0.02)
	var hand := Vector3(0.88 * s, 0.34, 0.24)
	a.t(Stil3D.kugel(0.1, -1.0, 10), eisen, sg)
	a.strebe(sg, ellbogen, 0.05, 0.042, stange)
	a.t(Stil3D.kugel(0.075, -1.0, 10), leit * 0.85, ellbogen)
	a.strebe(ellbogen, hand, 0.042, 0.055, stange)
	a.t(Stil3D.kugel(0.12, 0.2, 10), stein, hand + Vector3(0, -0.02, 0))
	for i in 3:
		var f := hand + Vector3(0.07 * float(i - 1), -0.08, 0.07)
		a.strebe(f, f + Vector3(0.03 * float(i - 1), -0.13, 0.03), 0.042, 0.032, stein * 0.9)


## Zylinder und Kegel ohne Zwischenring: die Mantelfläche ist gerade, das
## spart ein Drittel der Dreiecke, zu sehen ist nichts.
static func _gerade(m: CylinderMesh) -> CylinderMesh:
	m.rings = 0
	return m


# --- Mittelstück -------------------------------------------------------------------

## Glockenstuhl: Balkengerüst auf einem Steinsockel. In der Mitte hängen nur
## noch zerrissene Ketten (dort hing der Wächter), links und rechts zwei
## kleinere Glocken; vom Dach fehlen Bretter.
static func mittelstueck(stil: Dictionary) -> Bausatz:
	var b := Bausatz.new()
	var s := KreaturenBau.S.new(b)
	var leit := _stilfarbe(stil, "leit", "messing_hell")
	var stein := _stilfarbe(stil, "wand", "stein")
	var platte := _stilfarbe(stil, "boden", "stein_hell")
	var holz := (Stil3D.farbe("holz") * 0.66).lerp(stein, 0.12)
	var hell := holz.lightened(0.1)
	var eisen := Stil3D.farbe("eisen") * 0.75
	# Sockel in zwei Stufen
	s.fasen(Vector3(6.3, 0.26, 2.3), platte.darkened(0.12), Vector3(0, 0.13, -0.1), Vector3.ZERO, true, 0.0, 0.06)
	s.fasen(Vector3(5.7, 0.24, 1.75), stein.lightened(0.08), Vector3(0, 0.37, -0.15), Vector3.ZERO, true, 0.0, 0.06)
	for x: float in [-2.55, -0.95, 0.95, 2.55]:
		for z: float in [-0.65, 0.4]:
			var aussen := absf(x) > 2.0
			var hoch := 2.4 if aussen else 2.8
			s.fasen(Vector3(0.46, 0.22, 0.46), stein.darkened(0.18), Vector3(x, 0.58, z), Vector3.ZERO, true, 0.0, 0.05)
			s.fasen(Vector3(0.27, hoch - 0.6, 0.27), holz if aussen else hell, Vector3(x, 0.6 + (hoch - 0.6) * 0.5, z))
	for z: float in [-0.65, 0.4]:
		# Längsbalken, Streben zu den Pfosten
		s.fasen(Vector3(6.2, 0.28, 0.25), hell, Vector3(0, 2.4, z), Vector3(0, 0, 0.8))
		s.fasen(Vector3(2.5, 0.26, 0.24), holz, Vector3(0, 2.87, z))
		for v: float in [-1.0, 1.0]:
			_balken(s, Vector3(2.5 * v, 1.5, z), Vector3(1.85 * v, 2.3, z), 0.17, holz)
			_balken(s, Vector3(0.98 * v, 1.65, z), Vector3(1.55 * v, 2.3, z), 0.17, holz)
			_balken(s, Vector3(0.95 * v, 2.0, z), Vector3(0.35 * v, 2.78, z), 0.16, holz)
	# Dach: Firstbalken, Bretter; rechts sind zwei herausgebrochen
	s.fasen(Vector3(0.2, 0.2, 2.1), hell, Vector3(0, 4.02, -0.12))
	for v: float in [-1.0, 1.0]:
		for z: float in [-0.65, 0.4]:
			_balken(s, Vector3(1.75 * v, 2.62, z), Vector3(0, 3.98, z), 0.18, holz)
		for i in 5:
			if v > 0.0 and i in [1, 3]:
				continue
			var kurz := 0.75 if (i + int(v)) % 3 == 0 else 1.0
			var z := -0.95 + 0.41 * float(i)
			var laenge := 2.45 * kurz
			var lage := Basis(Vector3.BACK, -v * 0.675)
			s.b.fasenbox(Vector3(laenge, 0.09, 0.37), 0.02, stein.lerp(holz, 0.55).darkened(0.07 * float((i * 2) % 3)),
				Transform3D(lage, Vector3(0, 4.16, z) + lage * Vector3(laenge * 0.5 * v, 0, 0)))
	# Zerrissene Ketten am leeren Platz
	for v: float in [-1.0, 1.0]:
		var glieder := 5 if v < 0.0 else 2
		s.fasen(Vector3(0.14, 0.34, 0.32), eisen, Vector3(0.45 * v, 2.4, 0.4), Vector3.ZERO, true, 0.0, 0.03)
		for i in glieder:
			s.ring(0.098, 0.032, eisen, Vector3(0.45 * v, 2.17 - 0.15 * float(i), 0.42),
				Vector3.RIGHT if i % 2 == 0 else Vector3.BACK, true)
	_kleine_glocke(s, Vector3(-1.75, 2.3, -0.12), 0.58, 5.0, leit)
	_kleine_glocke(s, Vector3(1.75, 2.3, -0.12), 0.48, -7.0, leit)
	# Laternen an den äußeren Pfosten
	var licht := _stilfarbe(stil, "laterne", "laterne")
	for v: float in [-1.0, 1.0]:
		var p := Vector3(2.55 * v, 1.65, 0.72)
		s.strebe(p + Vector3(0, 0.28, -0.2), p + Vector3(0, 0.28, 0.05), 0.03, 0.03, eisen)
		s.t(_gerade(Stil3D.zylinder(0.1, 0.12, 0.26, 6)), licht, p, Vector3.ZERO, true, 0.85)
		s.t(_gerade(Stil3D.kegel(0.17, 0.14, 6)), eisen, p + Vector3(0, 0.19, 0))
		s.t(_gerade(Stil3D.zylinder(0.13, 0.13, 0.05, 6)), eisen, p + Vector3(0, -0.15, 0))
	return b


## Vierkantbalken von a nach z.
static func _balken(s: KreaturenBau.S, a: Vector3, z: Vector3, dick: float, farbe: Color) -> void:
	s.b.fasenbox(Vector3(dick, (z - a).length() + dick, dick), 0.025, farbe,
		Transform3D(KreaturenBau._zu(z - a), (a + z) * 0.5))


## Kleine Glocke, hängt mit dem Henkel bei p am Balken; r = Randhalbmesser.
static func _kleine_glocke(s: KreaturenBau.S, p: Vector3, r: float, schief: float, leit: Color) -> void:
	var bronze := Stil3D.farbe("ui_bronze").lerp(Stil3D.farbe("messing"), 0.3) * 0.86
	var lage := Transform3D(Basis(Vector3.BACK, deg_to_rad(schief)), p)
	var y := -0.16 - r * 1.6
	for q: Array in [[1.0, 0.94, 0.2], [0.94, 0.72, 0.34], [0.72, 0.6, 0.62], [0.6, 0.3, 0.24]]:
		var h := float(q[2]) * r * 1.1
		s.b.teil_t(_gerade(BiomKulisse._zyl(r * float(q[1]), r * float(q[0]), h, 14)), bronze,
			lage * Transform3D(Basis(), Vector3(0, y + h * 0.5, 0)))
		y += h
		if float(q[2]) != 0.24:
			var rr := r * float(q[1]) + 0.035
			s.b.teil_t(_gerade(BiomKulisse._zyl(rr, rr, 0.07, 14)), Stil3D.farbe("messing_dunkel").lerp(leit, 0.6),
				lage * Transform3D(Basis(), Vector3(0, y, 0)), false)
	s.b.teil_t(_gerade(BiomKulisse._zyl(0.07, 0.07, 0.4, 8)), Stil3D.farbe("messing_dunkel"), lage)
	s.b.teil_t(BiomKulisse._kugel(r * 0.2, -1.0, 8), leit,
		lage * Transform3D(Basis(), Vector3(0, -0.2 - r * 1.68, 0)), true, 0.3)


## Farbe aus dem Arena-Stil; fehlt sie, die Palettenfarbe.
static func _stilfarbe(stil: Dictionary, schluessel: String, ersatz: String) -> Color:
	var f: Variant = stil.get(schluessel)
	return f if f is Color else Stil3D.farbe(ersatz)
