extends RefCounted
## Schildarm des Torwächters (Ebene 150): riesiger Steinunterarm, der einen
## Torflügel als Schild vor sich hält. Silhouette: hohe Platte mit rundem
## Kopf, über deren Oberkante die Finger greifen.

const Torwaechter := preload("res://scripts/stil3d/bosse/torwaechter.gd")
const Schlagarm := preload("res://scripts/stil3d/bosse/schlagarm.gd")
const GRAD := PI / 180.0
const GROESSE := 0.78
const ANIM := "boss_schildarm"

## Der Schild stößt vor; bei Treffern federt er, in der Phase rammt er auf.
const PROFIL := {
	"arm": {"idle": [0, 1.6, 0.3, 0.0, 0], "geh": [0, 2.5, 0.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-13, 0, 0)], [0.3, Vector3(-13, 0, 0)], [0.42, Vector3(21, 0, 0)],
			[0.55, Vector3(19, 0, 0)], [0.85, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(-9, 0, 0)], [0.2, Vector3(3, 0, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-12, 0, 0)], [0.7, Vector3(-12, 0, 0)], [0.84, Vector3(9, 0, 0)],
			[1.3, Vector3.ZERO]]},
}
const POSEN := {"panzer": "phase", "segen": "phase"}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	pu.meta("wippen", 0.0).meta("drehung", 0.0).meta("hat_krone", true)
	var leit: Color = k.get("leit", _p("treppe_licht"))
	var f := Torwaechter.farben()
	var stein: Color = f["stein"]
	var dunkel: Color = f["dunkel"]
	var kante: Color = f["kante"]
	var eisen: Color = f["eisen"]
	Torwaechter.truemmer(KreaturenBau.S.new(pu.rumpf), 0.5, 9, 0.82, f)
	var fuss := Vector3(0, 0, -0.04)
	var a := KreaturenBau.S.new(pu.glied("arm", fuss), fuss)
	# Der Arm steht hinter der Platte
	var hinten := KreaturenBau.S.new(a.b, a.o + Vector3(0, 0, 0.14))
	Schlagarm.unterarm(hinten, f, leit)
	a.fasen(Vector3(0.6, 0.44, 0.34), stein, Vector3(0, 1.05, -0.16), Vector3.ZERO, true, 0.0, 0.08)
	# Torflügel: Platte mit rundem Kopf, Steinrahmen, Eisenbänder, Leuchtrune
	var v := 0.26
	a.fasen(Vector3(1.06, 0.8, 0.14), dunkel, Vector3(0, 0.52, v), Vector3.ZERO, true, 0.0, 0.03)
	a.t(Stil3D.zylinder(0.5, 0.5, 0.12, 16), dunkel, Vector3(0, 0.9, v), Vector3(90, 0, 0), false)
	for s: float in [-1.0, 1.0]:
		a.fasen(Vector3(0.13, 0.8, 0.2), kante, Vector3(0.5 * s, 0.52, v), Vector3.ZERO, true, 0.0, 0.03)
	a.fasen(Vector3(1.13, 0.13, 0.2), kante, Vector3(0, 0.16, v), Vector3.ZERO, true, 0.0, 0.03)
	for i in 7:
		var w := (12.9 + i * 25.7) * GRAD
		var aus := Vector3(cos(w), sin(w), 0)
		a.fasen(Vector3(0.13, 0.245, 0.2), kante if i % 2 == 0 else stein, Vector3(0, 0.9, v) + aus * 0.5, Vector3(0, 0, rad_to_deg(w)),
			true, 0.0, 0.03)
	for y: float in [0.36, 0.78]:
		a.t(Stil3D.box(0.88, 0.085, 0.05), eisen, Vector3(0, y, v + 0.085), Vector3.ZERO, false)
		for x: float in [-0.34, 0.34]:
			a.t(Stil3D.kugel(0.045, -1.0, 6), eisen * 1.5, Vector3(x, y, v + 0.115), Vector3.ZERO, false)
	# Rune: Ring mit Schlüsselloch
	a.ring(0.17, 0.03, leit, Vector3(0, 0.57, v + 0.1), Vector3.BACK, false, 1.0)
	a.t(Stil3D.kugel(0.065, -1.0, 8), leit, Vector3(0, 0.6, v + 0.08), Vector3.ZERO, false, 1.0)
	a.t(Stil3D.box(0.055, 0.13, 0.03), leit, Vector3(0, 0.53, v + 0.09), Vector3.ZERO, false, 1.0)
	# Finger über der Oberkante
	for i in 4:
		var x := -0.255 + i * 0.17
		var y := 1.4 - absf(i - 1.5) * 0.035
		a.fasen(Vector3(0.155, 0.17, 0.52), stein * 1.06, Vector3(x, y, 0.1), Vector3(6, 0, 0), true, 0.0, 0.045)
		a.fasen(Vector3(0.15, 0.27, 0.15), kante, Vector3(x, y - 0.12, v + 0.17), Vector3(-6, 0, 0), true, 0.0, 0.045)
	a.fasen(Vector3(0.62, 0.36, 0.24), stein, Vector3(0, 1.27, -0.13), Vector3.ZERO, true, 0.0, 0.07)
	pu.meta("anker_kopf", Vector3(0, 1.52, 0.1)).meta("anker_ruecken", Vector3(0, 0.8, -0.44))
	pu.meta("brust_y", 0.7).meta("ring_faktor", 0.85)
