extends RefCounted
## Seidenkokon der Weberin (eigenes Ziel der Kampfregel „Gelege“): stehendes
## Seidenei mit umlaufenden Wickelfäden, am Boden mit Spannfäden verankert.
## Vorn klafft ein Schlitz, dahinter pulsiert ein schwacher Kern.
##
## Das Leuchten selbst ist fest eingebacken. Den Puls macht das Glied „kern“:
## es hängt am Zipfel und schwingt vor und zurück, so tritt mal mehr, mal
## weniger Licht aus dem Schlitz. Dazu atmet die Hülle leicht („hub“).

const GROESSE := 0.95
const ANIM := "boss_kokon"

const PROFIL := {
	"kern": {"idle": [0, 6.0, 0.45, 0.0, 0],
		"treffer": [[0.0, Vector3.ZERO], [0.06, Vector3(7, 0, 0)], [0.18, Vector3(-7, 0, 0)], [0.4, Vector3.ZERO]],
		"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(-9, 0, 0)], [0.5, Vector3.ZERO]]},
	"wurzel": {"idle": [2, 1.5, 1.1, 0.0, 3, 2.8, 0.9],
		"angriff": [[0.0, Vector3.ZERO], [0.1, Vector3(0, 0, 5)], [0.2, Vector3(0, 0, -5)], [0.3, Vector3(0, 0, 4)],
			[0.5, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(-6, 0, 3)], [0.2, Vector3(3, 0, -2)], [0.42, Vector3.ZERO]]},
	"hub": {"idle": [1, 0.022, 0.45, 0.0, 0],
		"angriff": [[0.0, Vector3.ZERO], [0.2, Vector3(0, 0.07, -0.05)], [0.5, Vector3.ZERO]],
		"treffer": [[0.0, Vector3.ZERO], [0.07, Vector3(0, 0.07, -0.1)], [0.3, Vector3.ZERO]]},
}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


## Gerader Faden ohne Kontur (dünner Balken von a nach z).
static func _faden(s: KreaturenBau.S, a: Vector3, z: Vector3, dicke: float, farbe: Color) -> void:
	s.tb(Stil3D.box(dicke, a.distance_to(z), dicke), farbe, KreaturenBau._zu(z - a), (a + z) * 0.5, false)


## Punkt auf dem Seidenei (Halbachsen rx, ry): Winkel w um die Hochachse
## (0 = vorn), Höhe y über der Mitte, `ab` = Abstand nach außen.
static func _auf_ei(rx: float, ry: float, w: float, y: float, ab: float) -> Vector3:
	var r := rx * sqrt(maxf(0.0, 1.0 - (y * y) / (ry * ry))) + ab
	return Vector3(sin(w) * r, y, cos(w) * r)


static func bauen(pu: Gliederpuppe, k: Dictionary) -> void:
	pu.meta("wippen", 0.0).meta("drehung", 10.0).meta("hat_krone", true).meta("hoerner", true)
	var leit: Color = k.get("leit", _p("seele"))
	var seide := _p("fell_hell")
	var falte := _p("fell")
	var r := KreaturenBau.S.new(pu.rumpf)
	# Seidenei auf einem flachen Fuß, oben zu einem Zipfel gedreht.
	var c := Vector3(0, 0.37, 0)
	var rx := 0.25
	var ry := 0.36
	r.t(Stil3D.kugel(rx, ry * 2.0, 14), seide, c)
	r.t(Stil3D.kugel(0.29, 0.16, 12), seide * 0.84, Vector3(0, 0.02, 0))
	for v: Vector3 in [Vector3(0.24, 0.0, 0.15), Vector3(-0.25, 0.0, 0.06), Vector3(0.05, 0.0, -0.27)]:
		r.t(Stil3D.kugel(0.17, 0.09, 8), seide * 0.76, v, Vector3.ZERO, false)
	r.strebe(Vector3(0, 0.68, 0), Vector3(0.04, 0.82, -0.03), 0.08, 0.022, seide)
	# Wickelfaden: läuft in viereinhalb Windungen um das Ei; vor dem Schlitz
	# ist er gerissen.
	var stufen := 54
	for i in stufen:
		var wa := PI + TAU * 4.5 * float(i) / float(stufen)
		var wz := PI + TAU * 4.5 * float(i + 1) / float(stufen)
		var ya := lerpf(0.3, -0.27, float(i) / float(stufen))
		var yz := lerpf(0.3, -0.27, float(i + 1) / float(stufen))
		if cos(wa) > 0.75 and cos(wz) > 0.75 and absf(ya) < 0.17:
			continue
		_faden(r, c + _auf_ei(rx, ry, wa, ya, 0.004), c + _auf_ei(rx, ry, wz, yz, 0.004), 0.034, falte)
	# Schlitz: dunkle Höhle, davor drei letzte Fäden.
	r.t(Stil3D.kugel(0.09, 0.38, 10), _p("schatten"), c + Vector3(0, 0, 0.185), Vector3.ZERO, false)
	for v: Vector3 in [Vector3(0.1, 0.05, 0.0), Vector3(-0.02, 0.01, 0.0), Vector3(-0.12, -0.08, 0.0)]:
		var mitte := c + Vector3(0.0, (v.x + v.y) * 0.5, 0.31)
		_faden(r, c + _auf_ei(rx, ry, -0.5, v.x, 0.0), mitte, 0.02, seide)
		_faden(r, mitte, c + _auf_ei(rx, ry, 0.5, v.y, 0.0), 0.02, seide)
	# Flacher Netzkranz: neun Spannfäden von der unteren Hälfte zum Boden,
	# mit zwei Querfäden verbunden.
	var oben: Array[Vector3] = []
	var unten: Array[Vector3] = []
	for i in 9:
		var w := TAU * float(i) / 9.0 + 0.09 * float(i % 2)
		oben.append(c + _auf_ei(rx, ry, w, -0.13 + 0.05 * float(i * 2 % 3), -0.01))
		unten.append(Vector3(sin(w), 0, cos(w)) * (0.5 + 0.06 * float(i * 2 % 3)) + Vector3(0, 0.01, 0))
	for i in 9:
		var j := (i + 1) % 9
		_faden(r, oben[i], unten[i], 0.018, seide)
		_faden(r, oben[i].lerp(unten[i], 0.38), oben[j].lerp(unten[j], 0.38), 0.013, seide)
		_faden(r, oben[i].lerp(unten[i], 0.72), oben[j].lerp(unten[j], 0.72), 0.013, seide)
	# Kern: hängt am Zipfel, schwingt durch den Schlitz.
	var kg := Vector3(0, 0.67, 0.12)
	var kern := KreaturenBau.S.new(pu.glied("kern", kg), kg)
	kern.t(Stil3D.kugel(0.07, 0.25, 10), leit, c + Vector3(0, -0.01, 0.222), Vector3.ZERO, false, 0.75)
	kern.t(Stil3D.kugel(0.036, 0.11, 8), leit.lerp(_p("weiss"), 0.6), c + Vector3(0, 0.0, 0.262), Vector3.ZERO, false, 0.9)

	pu.meta("anker_kopf", Vector3(0.03, 0.8, -0.02)).meta("anker_ruecken", c + Vector3(0, 0.05, -0.25))
	pu.meta("brust_y", 0.0)
