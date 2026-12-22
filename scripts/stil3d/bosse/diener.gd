extends RefCounted
## Diener des Throns (Hofstaat des Leeren Königs): kleine, gebeugte leere
## Rüstung in verblichenem Hofgewand. Stahl, Gold und Rot des Königs, nur
## matter; im Helm glimmt dasselbe Gold. Trägt ihm auf einem Kissen einen
## Splitter der Krone nach.
##
## Silhouette: Buckel mit Hermelinkragen, tief hängender Topfhelm, Kissen auf
## vorgestreckten Armen. Glieder: kopf, arme (mit Kissen).

const GROESSE := 0.82
const ANIM := "boss_diener"
const GRAD := PI / 180.0

## Angriff: rammt mit dem Kissen vor; Treffer: zuckt zusammen; Phase: hebt den
## Splitter hoch.
const PROFIL := {
	"kopf": {"idle": [0, 3.0, 0.5, 0.0, 0], "geh": [2, 5.0, 1.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.18, Vector3(4, 0, 0)], [0.28, Vector3(-14, 0, 0)], [0.52, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(-22, 0, 9)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-38, 0, 0)], [0.8, Vector3(-38, 0, 0)], [1.2, Vector3.ZERO]]},
	"arme": {"idle": [0, 2.0, 0.5, 0.7, 0], "geh": [0, 3.0, 1.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.18, Vector3(20, 0, 0)], [0.28, Vector3(-13, 0, 0)], [0.52, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(-12, 0, -5)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-17, 0, 0)], [0.8, Vector3(-17, 0, 0)], [1.2, Vector3.ZERO]]},
	"wurzel": {"geh": [2, 3.0, 1.9, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.18, Vector3(-9, 0, 0)], [0.28, Vector3(13, 0, 0)], [0.52, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(-9, 0, 0)], [0.4, Vector3.ZERO]],
		"phase": [[0.0, Vector3.ZERO], [0.3, Vector3(-9, 0, 0)], [0.8, Vector3(-9, 0, 0)], [1.2, Vector3.ZERO]]},
	"hub": {"treffer": [[0.0, Vector3.ZERO], [0.08, Vector3(0, 0.04, -0.06)], [0.4, Vector3.ZERO]]},
}

const POSEN := {"ruf": "phase", "segen": "phase", "woge": "phase", "panzer": {
	"kopf": [[0.0, Vector3.ZERO], [0.2, Vector3(9, 0, 0)], [0.9, Vector3(9, 0, 0)], [1.15, Vector3.ZERO]],
	"arme": [[0.0, Vector3.ZERO], [0.2, Vector3(12, 0, 0)], [0.9, Vector3(12, 0, 0)], [1.15, Vector3.ZERO]]}}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	var leit: Color = k.get("leit", _p("gold"))
	var stahl := _p("eisen").lerp(_p("mitternacht"), 0.2) * 0.88
	var gold := _p("messing") * 0.92
	var rot := _p("banner").lerp(_p("stein"), 0.24)
	var aermel := rot.darkened(0.24)
	var fell := _p("pergament_dunkel")
	var leer := _p("schwarz")
	var glimm := _p("glut").lerp(leit, 0.3)
	pu.meta("wippen", 0.01).meta("drehung", 16.0).meta("hat_krone", true)
	var r := KreaturenBau.S.new(pu.rumpf)
	# Schuhe und Hofrock, vorn offen
	for s: float in [-1.0, 1.0]:
		r.fasen(Vector3(0.15, 0.09, 0.25), stahl, Vector3(0.12 * s, 0.045, 0.12), Vector3(0, 12.0 * s, 0), true, 0.0, 0.025)
		r.strebe(Vector3(0.12 * s, 0.09, 0.06), Vector3(0.11 * s, 0.32, 0.02), 0.055, 0.07, stahl)
	r.tb(Stil3D.zylinder(0.2, 0.34, 0.44, 10), rot, Basis.from_scale(Vector3(1, 1, 0.8)), Vector3(0, 0.35, -0.07))
	r.tb(Stil3D.zylinder(0.325, 0.345, 0.045, 10), gold, Basis.from_scale(Vector3(1, 1, 0.8)), Vector3(0, 0.145, -0.07))
	r.fasen(Vector3(0.15, 0.38, 0.04), aermel, Vector3(0, 0.36, 0.165), Vector3(-17, 0, 0), true, 0.0, 0.01)
	for i in 5:  # zerschlissener Saum
		var w := deg_to_rad(-110.0 + i * 55.0)
		r.t(Stil3D.prisma(0.15, 0.09, 0.03), rot * 0.86, Vector3(sin(w) * 0.325, 0.095, cos(w) * 0.26 - 0.07),
			Vector3(180, rad_to_deg(w), 0))
	# Gebeugter Rücken: Brustpanzer nach vorn geneigt, Buckel dahinter
	r.t(Stil3D.zylinder(0.205, 0.205, 0.06, 10), gold, Vector3(0, 0.565, -0.04), Vector3(16, 0, 0))
	r.tb(Stil3D.zylinder(0.25, 0.185, 0.27, 10), stahl, Basis.from_euler(Vector3(26, 0, 0) * GRAD) * Basis.from_scale(
		Vector3(1, 1, 0.85)), Vector3(0, 0.71, 0.02))
	r.t(Stil3D.kugel(0.25, 0.38, 12), rot, Vector3(0, 0.83, -0.05), Vector3(24, 0, 0))
	r.tb(Stil3D.zylinder(0.16, 0.275, 0.1, 10), fell, Basis.from_euler(Vector3(40, 0, 0) * GRAD), Vector3(0, 0.92, 0.09))
	for i in 3:  # Wirbel aus Gold auf dem Buckel
		r.t(Stil3D.kugel(0.036, -1.0, 6), gold, Vector3(0, 1.0 - i * 0.095, -0.15 - i * 0.055))
	for s: float in [-1.0, 1.0]:  # kleine Schulterkappen
		r.t(Stil3D.kugel(0.115, 0.17, 10), stahl, Vector3(0.285 * s, 0.83, 0.06), Vector3(18, 0, -18.0 * s))
		r.ring(0.108, 0.018, gold, Vector3(0.295 * s, 0.795, 0.075), Vector3(0.3 * s, 1, 0.25), false)
	# Topfhelm, hängt vor der Brust; dunkler Sehschlitz mit Goldglut
	var kg := Vector3(0, 0.93, 0.17)
	var kopf := KreaturenBau.S.new(pu.glied("kopf", kg, Vector3(6, 0, 0)), kg)
	var kc := kg + Vector3(0, 0.07, 0.13)
	kopf.t(Stil3D.zylinder(0.14, 0.17, 0.24, 10), stahl, kc)
	kopf.t(Stil3D.kugel(0.142, 0.15, 10), stahl, kc + Vector3(0, 0.115, 0))
	kopf.t(Stil3D.zylinder(0.176, 0.18, 0.04, 10), gold, kc + Vector3(0, -0.107, 0))
	kopf.t(Stil3D.zylinder(0.15, 0.15, 0.012, 10), leer, kc + Vector3(0, -0.126, 0), Vector3.ZERO, false)  # hohl
	kopf.fasen(Vector3(0.036, 0.06, 0.2), gold, kc + Vector3(0, 0.18, 0), Vector3.ZERO, true, 0.0, 0.012)
	kopf.t(Stil3D.box(0.25, 0.062, 0.05), leer, kc + Vector3(0, 0.03, 0.135), Vector3.ZERO, false)
	for s: float in [-1.0, 1.0]:
		kopf.t(Stil3D.kugel(0.03, -1.0, 8), glimm, kc + Vector3(0.058 * s, 0.03, 0.156), Vector3.ZERO, false, 1.0)
		for i in 2:  # Atemlöcher
			kopf.t(Stil3D.box(0.016, 0.055, 0.02), leer, kc + Vector3((0.035 + i * 0.04) * s, -0.045, 0.158 - i * 0.012),
				Vector3.ZERO, false)
	# Arme tragen das Kissen mit dem Kronensplitter
	var ag := Vector3(0, 0.8, 0.08)
	var arme := KreaturenBau.S.new(pu.glied("arme", ag), ag)
	var kissen := Vector3(0, 0.57, 0.5)
	for s: float in [-1.0, 1.0]:
		var ellbogen := Vector3(0.32 * s, 0.61, 0.17)
		var hand := Vector3(0.17 * s, 0.515, 0.42)
		arme.strebe(Vector3(0.28 * s, 0.79, 0.07), ellbogen, 0.05, 0.045, aermel)
		arme.t(Stil3D.kugel(0.055, -1.0, 8), stahl, ellbogen)
		arme.strebe(ellbogen, hand, 0.045, 0.062, stahl)
		arme.fasen(Vector3(0.1, 0.055, 0.15), stahl, hand + Vector3(-0.01 * s, -0.005, 0.045), Vector3(0, 0, 0), true, 0.0, 0.018)
	arme.fasen(Vector3(0.38, 0.09, 0.27), _p("banner") * 1.15, kissen, Vector3.ZERO, true, 0.0, 0.035)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			arme.t(Stil3D.kugel(0.03, -1.0, 6), gold, kissen + Vector3(0.19 * sx, 0.0, 0.135 * sz))
	var stueck := kissen + Vector3(0, 0.095, 0)
	arme.fasen(Vector3(0.18, 0.075, 0.04), leit, stueck, Vector3(-12, 0, 7), true, 0.35, 0.012)
	arme.t(Stil3D.prisma(0.12, 0.15, 0.036), leit, stueck + Vector3(-0.014, 0.105, -0.02), Vector3(-12, 0, 7), true, 0.35)
	arme.t(Stil3D.kugel(0.03, -1.0, 8), _p("drachenblut") * 1.25, stueck + Vector3(0, 0.005, 0.026), Vector3.ZERO, false, 0.35)
	arme.t(Stil3D.box(0.02, 0.068, 0.044), glimm, stueck + Vector3(0.092, 0.012, 0), Vector3(-12, 0, 7), false, 1.0)
	pu.meta("anker_kopf", kc + Vector3(0, 0.2, 0) - kg).meta("anker_kopf_glied", "kopf")
	pu.meta("anker_ruecken", Vector3(0, 0.85, -0.28)).meta("brust_y", 0.55).meta("ring_faktor", 1.0)
