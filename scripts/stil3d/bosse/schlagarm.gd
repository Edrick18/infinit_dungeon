extends RefCounted
## Schlagarm des Torwächters (Ebene 150): riesiger Steinunterarm mit geballter
## Faust, der neben ihm aus dem Boden ragt; Leuchtrunen am Arm und auf den
## Knöcheln. Silhouette: dicker Stiel, übergroße Faust.

const Torwaechter := preload("res://scripts/stil3d/bosse/torwaechter.gd")
const GRAD := PI / 180.0
const GROESSE := 0.78
const ANIM := "boss_schlagarm"

## Ausholen nach hinten, dann hämmert die Faust nach vorn.
const PROFIL := {
	"arm": {"idle": [2, 2.6, 0.3, 0.0, 0], "geh": [0, 3.0, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.24, Vector3(-24, 0, 0)], [0.32, Vector3(-24, 0, 0)], [0.42, Vector3(56, 0, 0)],
			[0.54, Vector3(52, 0, 0)], [0.9, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-10, 0, 5)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-14, 0, 0)], [0.5, Vector3(-14, 0, 6)], [0.7, Vector3(-14, 0, -6)],
			[0.9, Vector3(-14, 0, 0)], [1.3, Vector3.ZERO]]},
	"faust": {"idle": [1, 5.0, 0.21, 0.8, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.24, Vector3(-16, 0, 0)], [0.42, Vector3(18, 0, 0)], [0.9, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-8, 0, 0)], [0.4, Vector3.ZERO]]},
}
const POSEN := {"woge": "phase"}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	pu.meta("wippen", 0.0).meta("drehung", 0.0).meta("hat_krone", true)
	var leit: Color = k.get("leit", _p("treppe_licht"))
	var f := Torwaechter.farben()
	var stein: Color = f["stein"]
	var kante: Color = f["kante"]
	Torwaechter.truemmer(KreaturenBau.S.new(pu.rumpf), 0.46, 8, 0.82, f)
	var fuss := Vector3(0, 0, -0.04)
	var a := KreaturenBau.S.new(pu.glied("arm", fuss), fuss)
	unterarm(a, f, leit)
	# Faust: Handblock, vier eingeschlagene Finger, Daumen quer davor
	var hg := Vector3(0, 0.84, 0.0)
	var h := KreaturenBau.S.new(pu.glied("faust", hg, Vector3.ZERO, "arm"), hg)
	h.fasen(Vector3(0.72, 0.54, 0.46), stein, Vector3(0, 1.13, -0.04), Vector3.ZERO, true, 0.0, 0.09)
	for i in 4:
		var x := -0.285 + i * 0.19
		var y := 1.19 + 0.02 * float(i == 1 or i == 2)
		h.fasen(Vector3(0.175, 0.24, 0.24), kante, Vector3(x, y + 0.13, 0.2), Vector3(-14, 0, 0), true, 0.0, 0.05)
		h.fasen(Vector3(0.17, 0.27, 0.17), stein * 1.06, Vector3(x, y - 0.1, 0.29), Vector3(8, 0, 0), true, 0.0, 0.045)
		# Rune auf jedem Knöchel
		h.t(Stil3D.box(0.075, 0.075, 0.03), leit, Vector3(x, y + 0.15, 0.318), Vector3(-14, 0, 45), false, 1.0)
	h.fasen(Vector3(0.46, 0.17, 0.18), kante, Vector3(0.12, 0.96, 0.34), Vector3(4, -10, 8), true, 0.0, 0.05)
	h.fasen(Vector3(0.17, 0.32, 0.26), stein, Vector3(0.38, 1.0, 0.12), Vector3(0, 0, -10), true, 0.0, 0.05)
	pu.meta("anker_kopf", Vector3(0, 1.46, 0.1) - hg).meta("anker_kopf_glied", "faust")
	pu.meta("anker_ruecken", Vector3(0, 0.8, -0.32)).meta("brust_y", 0.75).meta("ring_faktor", 0.8)


## Unterarm beider Arme bis zum Handgelenk (y 0.86): zwei Blöcke, Eisenschelle
## mit Kettenrest, Runenband auf der Vorderseite.
static func unterarm(a: KreaturenBau.S, f: Dictionary, leit: Color) -> void:
	var stein: Color = f["stein"]
	var dunkel: Color = f["dunkel"]
	var kante: Color = f["kante"]
	var eisen: Color = f["eisen"]
	a.t(Stil3D.zylinder(0.3, 0.36, 0.5, 8), dunkel, Vector3(0, 0.24, -0.04))
	a.t(Stil3D.zylinder(0.22, 0.34, 0.46, 8), stein, Vector3(0, 0.6, -0.04))
	a.fasen(Vector3(0.34, 0.5, 0.12), kante, Vector3(0, 0.48, 0.25), Vector3(-10, 0, 0), true, 0.0, 0.04)
	a.t(Stil3D.zylinder(0.27, 0.28, 0.13, 10), eisen, Vector3(0, 0.82, -0.04))
	for s: float in [-1.0, 1.0]:
		a.t(Stil3D.kugel(0.045, -1.0, 6), eisen * 1.4, Vector3(0.17 * s, 0.82, 0.18), Vector3.ZERO, false)
		a.t(Stil3D.box(0.035, 0.26, 0.03), leit, Vector3(0.31 * s, 0.42, 0.1), Vector3(0, 60.0 * s, 16.0 * s), false, 0.9)
	# Drei Runen: Raute, Balken, Winkel
	a.t(Stil3D.box(0.1, 0.1, 0.03), leit, Vector3(0, 0.62, 0.293), Vector3(-10, 0, 45), false, 1.0)
	a.t(Stil3D.box(0.19, 0.045, 0.03), leit, Vector3(0, 0.49, 0.315), Vector3(-10, 0, 0), false, 1.0)
	for s: float in [-1.0, 1.0]:
		a.t(Stil3D.box(0.14, 0.045, 0.03), leit, Vector3(0.045 * s, 0.37, 0.335), Vector3(-10, 0, 38.0 * s), false, 1.0)
	for i in 3:
		a.ring(0.06, 0.02, eisen * 1.3, Vector3(-0.3 - i * 0.02, 0.76 - i * 0.1, -0.02 + i * 0.02), Vector3(1, 0, 0.3) if i % 2 == 0 else Vector3(0.3, 0, 1))
