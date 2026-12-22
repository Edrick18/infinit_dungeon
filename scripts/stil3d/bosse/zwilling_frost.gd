extends RefCounted
## Der Frostzwilling (zu den Zwillingen, Ebene 105): derselbe Leib wie der
## Glutzwilling, gespiegelt in der Haltung, aus Eis und Raureif. Statt Flammen
## trägt er eine Mähne aus Eiszapfen und einen Eisstern in der Hand.

const Zwillinge := preload("res://scripts/stil3d/bosse/zwillinge.gd")
const GRAD := PI / 180.0
const GROESSE := 1.0
const ANIM := "boss_zwilling_frost"

## Spiegelbild von Zwillinge.PROFIL: Arme getauscht, y und z umgekehrt.
const PROFIL := {
	"arm_l": {"idle": [0, 4.0, 0.55, 0.0, 0], "geh": [0, 9.0, 1.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(-38, 0, -12)], [0.28, Vector3(-38, 0, -12)], [0.4, Vector3(46, 0, 14)],
			[0.75, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-16, 0, -12)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-34, 0, 8)], [0.9, Vector3(-34, 0, 8)], [1.3, Vector3.ZERO]]},
	"arm_r": {"idle": [0, 3.0, 0.55, 1.6, 0], "geh": [0, 18.0, 1.9, 3.1, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(28, 0, 10)], [0.28, Vector3(28, 0, 10)], [0.42, Vector3(-52, 0, -8)],
			[0.75, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-14, 0, 14)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-120, 0, 22)], [0.9, Vector3(-120, 0, 22)], [1.3, Vector3.ZERO]]},
	"kopf": {"idle": [1, -8.0, 0.17, 0.0, 0], "geh": [0, 3.0, 1.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-10, 0, 0)], [0.4, Vector3(14, 0, 0)], [0.75, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-12, -8, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-22, 0, 0)], [0.9, Vector3(-22, 0, 0)], [1.3, Vector3.ZERO]]},
	"schwanz": {"idle": [1, -12.0, 0.33, 0.0, 0], "geh": [1, -16.0, 1.0, 0.0, 0],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(0, -24, 0)], [0.6, Vector3(0, 24, 0)], [0.9, Vector3(0, -24, 0)],
			[1.3, Vector3.ZERO]]},
	"wurzel": {"geh": [0, 2.0, 1.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.22, Vector3(-6, 0, 0)], [0.4, Vector3(11, 0, 0)], [0.75, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(-6, 0, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-6, 0, 0)], [0.9, Vector3(-6, 0, 0)], [1.3, Vector3.ZERO]]},
	"hub": {"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(0.05, -0.03, 0.05)], [0.9, Vector3(0.05, -0.03, 0.05)],
		[1.3, Vector3.ZERO]]},
}
const POSEN := {"woge": "phase", "ruf": "phase"}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	var licht: Color = k.get("leit", _p("hoehle_funke"))
	var f := {"kruste": _p("wasser"), "dunkel": _p("wasser").lerp(_p("mitternacht"), 0.5), "hell": _p("geist"),
		"kern": licht.lerp(_p("kristall"), 0.6), "ader": _p("kristall"), "horn": _p("geist_tief"), "spitze": _p("weiss")}
	var t := Zwillinge.leib(pu, f, -1.0)
	var kopf: KreaturenBau.S = t["kopf"]
	var hand: KreaturenBau.S = t["hand"]
	var kralle: KreaturenBau.S = t["kralle"]
	var hinten: Vector3 = t["hinterkopf"]
	# Mähne aus Eiszapfen, starr nach hinten oben
	for m: Array in [[Vector3(0.02, 0.08, 0.0), Vector3(0.05, 0.52, -0.2), 0.08], [Vector3(-0.08, 0.06, 0.0), Vector3(-0.24, 0.4, -0.2), 0.07],
			[Vector3(0.05, 0.03, -0.05), Vector3(0.14, 0.3, -0.4), 0.075], [Vector3(-0.05, -0.02, -0.06), Vector3(-0.16, 0.14, -0.42), 0.07]]:
		kopf.strebe(hinten + (m[0] as Vector3), hinten + (m[1] as Vector3), m[2], 0.0, _p("kristall").lerp(_p("weiss"), 0.25), true, false, 0.35)
	# Eisstern
	var o: Vector3 = t["griff"]
	hand.t(Stil3D.kugel(0.085, -1.0, 8), _p("weiss"), o + Vector3(0, 0.03, 0), Vector3.ZERO, true, 0.8)
	for i in 6:
		var w := (i * 60.0 + 30.0) * GRAD
		var aus := Vector3(sin(w), cos(w), 0.0)
		hand.strebe(o + Vector3(0, 0.03, 0) + aus * 0.05, o + Vector3(0, 0.03, 0) + aus * 0.22, 0.045, 0.0, licht, true, false, 0.7)
	# Eiszapfen am hängenden Unterarm
	for i in 3:
		var p := Vector3(0.49 + i * 0.012, 0.82 - i * 0.08, 0.0 + i * 0.05)
		kralle.strebe(p, p + Vector3(0.1, -0.13, -0.05), 0.036, 0.0, _p("geist"), true)
