class_name GegenstandIcons
extends RefCounted
## 3D-Icons für Ausrüstung (Inventar-Raster, Slots) im STIL-3D-Look: je
## Basis-Item eine kleine Figur aus Grundkörpern, die PortraitStudio einmal
## in eine Textur rendert. Das Bild hängt an Basis, Stufe und Seltenheit
## (GegenstandLook): die Stufe färbt Metall, Leder und Holz, die Seltenheit
## setzt Steine, Zierleisten, Dornen und leuchtende Runen dazu.
##
## Icon-Pass (Befund I1–I13): ähnliche Items unterscheiden sich über die
## SILHOUETTE, nicht über die Größe (PortraitStudio rahmt jedes Icon auf
## seine Ausdehnung im Kamerablick ein, Meta "icon_rand"): Zweihandschwert
## mit langem Griff, breiter Parierstange und Parierhaken, Dolch mit
## Blattklinge und kleinerem Maßstab; Zweihandaxt mit Doppelblatt wie die
## Figur; Stäbe mit großem Kopf nach den Figurenstäben (Kristallgabel bzw.
## Ring mit Perlen). Waffen liegen diagonal (−40…−45°), flache Teile
## (Schild, Buch, Rüstung, Helm) leicht gedreht.


static func schluessel(base: ItemBase, stufe := 1, selten := 0) -> String:
	return "item|%s|%d|%d" % [base.id, stufe, selten]


static func textur(studio: PortraitStudio, base: ItemBase, stufe := 1, selten := 0) -> Texture2D:
	return studio.textur(schluessel(base, stufe, selten), func() -> Node3D: return bauen(base, stufe, selten))


## Bild eines konkreten Gegenstands (Stufe und Seltenheit sichtbar).
static func textur_item(studio: PortraitStudio, item: ItemInstance) -> Texture2D:
	return textur(studio, item.base, GegenstandLook.stufe(item.item_level), int(item.rarity))


## Stellvertreter-Icon je Schmiede-/Händler-Kategorie (Smith.KATEGORIEN).
const KATEGORIE_BASIS := {&"nahkampf": &"schwert", &"fernkampf": &"bogen", &"staebe": &"offensivstab",
	&"nebenhand": &"schild", &"ruestung": &"ruestung_mittel", &"schmuck": &"ring"}


static func kategorie(studio: PortraitStudio, kategorie_id: StringName) -> Texture2D:
	var base := ItemLibrary.get_base(KATEGORIE_BASIS.get(kategorie_id, &"schwert"))
	return textur(studio, base) if base != null else null


## Stofffarben der Roben je Stufe 1..5.
static var ROBE_SCHADEN: Array[Color] = [Color("8a58b4"), Color("6c3a9e"), Color("4a2f8c"), Color("6e2150"),
	Color("2a1650")]
static var ROBE_HEIL: Array[Color] = [Color("c9b794"), Color("ece2c8"), Color("cfe4f4"), Color("f2d98c"),
	Color("f6f2ff")]
static var ROBE_KAMPF: Array[Color] = [Color("4a6ea8"), Color("2f5590"), Color("2b7390"), Color("23574a"),
	Color("23264f")]


static func _p(name: String) -> Color:
	return Stil3D.farbe(name)


static func bauen(base: ItemBase, stufe := 1, selten := 0) -> Node3D:
	var n := Node3D.new()
	var rand := PortraitStudio.ICON_RAND
	var s := GegenstandLook.farben(stufe)
	var r := clampi(selten, 0, 4)
	if r >= 4:  # Legendär: Schneiden und Kanten glühen
		s = s.duplicate()
		s["kante"] = GegenstandLook.selten_farbe(r).lightened(0.12)
		s["kante_glanz"] = 0.8
	match base.id:
		&"schwert": _schwert(n, s, r, 0.66, 0.13, 0.2, 0.38, false)
		&"zweihandschwert": _schwert(n, s, r, 0.82, 0.17, 0.44, 0.58, true)
		&"dolch":
			_dolch(n, s, r)
			rand *= 1.16  # kurze Waffe: sichtbar kleiner in der Kachel
		&"axt": _axt(n, s, r, false)
		&"zweihandaxt": _axt(n, s, r, true)
		&"knueppel": _knueppel(n, s, r)
		&"kriegshammer": _hammer(n, s, r)
		&"bogen": _bogen(n, s, r)
		&"armbrust": _armbrust(n, s, r)
		&"offensivstab": _kristallstab(n, s, r)
		&"heiligstab": _ringstab(n, s, r)
		&"schild": _schild_rund(n, s, r)
		&"turmschild": _turmschild(n, s, r)
		&"zauberbuch": _buch(n, s, r, stufe)
		&"kristallfokus": _fokus(n, s, r, stufe)
		&"relikt": _relikt(n, s, r)
		&"heiligkreuz": _kreuz(n, s, r)
		&"koecher": _koecher(n, s, r)
		&"ruestung_leicht": _ruestung(n, s, r, 0)
		&"ruestung_mittel": _ruestung(n, s, r, 1)
		&"ruestung_schwer": _ruestung(n, s, r, 2)
		&"robe_schaden": _robe(n, s, r, ROBE_SCHADEN[clampi(stufe, 1, 5) - 1])
		&"robe_heil": _robe(n, s, r, ROBE_HEIL[clampi(stufe, 1, 5) - 1])
		&"robe_kampf": _robe(n, s, r, ROBE_KAMPF[clampi(stufe, 1, 5) - 1])
		&"helm_leicht": _helm_leicht(n, s, r)
		&"helm_schwer": _helm_schwer(n, s, r)
		&"handschuhe_leicht": _handschuh(n, s, r, false)
		&"handschuhe_schwer": _handschuh(n, s, r, true)
		&"stiefel_leicht": _stiefel(n, s, r, false)
		&"stiefel_schwer": _stiefel(n, s, r, true)
		&"ring": _ring(n, s, r)
		&"amulett": _amulett(n, s, r)
		_:
			Stil3D.teil(n, Stil3D.box(0.5, 0.5, 0.5), s["metall"], Vector3(0, 0.3, 0))
	_funken(n, r)
	n.set_meta("icon_rand", rand)
	return n


# --- Hilfen ------------------------------------------------------------------

## Funkelsterne in den freien Ecken: Episch zwei, Legendär vier.
static func _funken(n: Node3D, r: int) -> void:
	if r < 3:
		return
	var box := FigurenBau.umriss_lokal(n)
	var farbe := GegenstandLook.selten_farbe(r).lightened(0.3)
	var g := maxf(box.size.x, box.size.y) * (0.075 if r >= 4 else 0.055)
	var orte: Array = [Vector2(0.06, 0.9), Vector2(0.94, 0.1), Vector2(0.2, 0.68), Vector2(0.82, 0.34)]
	for i in (4 if r >= 4 else 2):
		var o: Vector2 = orte[i]
		var pos := Vector3(box.position.x + box.size.x * o.x, box.position.y + box.size.y * o.y, box.end.z)
		var gross := g * (1.0 if i < 2 else 0.68)
		_box(n, Vector3(gross * 0.2, gross * 2.0, 0.01), farbe, pos, Vector3.ZERO, false, farbe)
		_box(n, Vector3(gross * 2.0, gross * 0.2, 0.01), farbe, pos, Vector3.ZERO, false, farbe)
		_box(n, Vector3(gross * 0.6, gross * 0.6, 0.012), farbe, pos, Vector3(0, 0, 45), false, farbe)

## Drehgelenk (Grad) unter n: Waffen kippen diagonal, Flaches dreht sich.
static func _gelenk(n: Node3D, rot_grad: Vector3, pos := Vector3.ZERO) -> Node3D:
	var k := Node3D.new()
	k.rotation_degrees = rot_grad
	k.position = pos
	n.add_child(k)
	return k


static func _gekippt(n: Node3D, winkel: float) -> Node3D:
	return _gelenk(n, Vector3(0, 0, winkel))


static func _box(k: Node3D, groesse: Vector3, farbe: Color, pos: Vector3, rot := Vector3.ZERO, kontur := true,
		leuchten := Color.BLACK) -> MeshInstance3D:
	return Stil3D.teil(k, Stil3D.box(groesse.x, groesse.y, groesse.z), farbe, pos, rot, kontur, leuchten)


## Kapsel von a nach z (Bogenarme, Gabeln, Krallen, Sehnen).
static func _strebe(k: Node3D, a: Vector3, z: Vector3, r: float, farbe: Color, kontur := true,
		leuchten := Color.BLACK) -> void:
	var d := z - a
	var mi := Stil3D.teil(k, Stil3D.kapsel(r, d.length() + r * 2.0, 12), farbe, (a + z) * 0.5,
		Vector3.ZERO, kontur, leuchten)
	var y := d.normalized()
	var x := Vector3.BACK.cross(y)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized()
	mi.basis = Basis(x, y, x.cross(y))


## Dorn/Zacke von fuss nach spitze.
static func _zacke(k: Node3D, fuss: Vector3, spitze: Vector3, r: float, farbe: Color,
		leuchten := Color.BLACK) -> void:
	var d := spitze - fuss
	var mi := Stil3D.teil(k, Stil3D.kegel(r, d.length(), 8), farbe, (fuss + spitze) * 0.5, Vector3.ZERO, true, leuchten)
	var y := d.normalized()
	var x := Vector3.BACK.cross(y)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT
	x = x.normalized()
	mi.basis = Basis(x, y, x.cross(y))


## Geschliffener Stein in der Farbe der Seltenheit, in Fassung. Nichts bei
## gewöhnlichen Stücken.
static func _stein(k: Node3D, pos: Vector3, groesse: float, r: int, fassung: Color) -> void:
	if r <= 0:
		return
	var farbe := GegenstandLook.selten_farbe(r)
	var g := groesse * (1.18 + 0.1 * (r - 1))
	_box(k, Vector3(g * 1.5, g * 1.5, g * 0.5), fassung, pos, Vector3(0, 0, 45))
	var glanz := farbe * GegenstandLook.glut(r)
	Stil3D.teil(k, Stil3D.prisma(g * 1.3, g * 0.8, g * 0.9), farbe, pos + Vector3(0, g * 0.4, g * 0.25),
		Vector3.ZERO, false, glanz)
	Stil3D.teil(k, Stil3D.prisma(g * 1.3, g * 0.8, g * 0.9), farbe, pos + Vector3(0, -g * 0.4, g * 0.25),
		Vector3(180, 0, 0), false, glanz)


## Leuchtende Runen von a nach z (erst ab Episch; Legendär dichter).
static func _runen(k: Node3D, a: Vector3, z: Vector3, r: int, groesse := 0.04) -> void:
	if r < 3:
		return
	var farbe := GegenstandLook.selten_farbe(r)
	var n := 5 if r >= 4 else 3
	for i in n:
		var p := a.lerp(z, float(i) / float(n - 1))
		_box(k, Vector3(groesse, groesse, 0.012), farbe, p, Vector3(0, 0, 45 if i % 2 == 0 else 0), false,
			farbe * GegenstandLook.glut(r))


## Schneide: heller Streifen, ab Mithril mit eigenem Schimmer.
static func _schneide(k: Node3D, s: Dictionary, groesse: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var glanz: float = s.get("kante_glanz", s["glanz"])
	_box(k, groesse, s["kante"], pos, rot, false, (s["kante"] as Color) * glanz)


## Wickelringe am Griff.
static func _wickel(k: Node3D, von: float, bis: float, radius: float, farbe: Color, anzahl := 4) -> void:
	for i in anzahl:
		var y := lerpf(von, bis, (i + 0.5) / float(anzahl))
		Stil3D.teil(k, Stil3D.zylinder(radius, radius, 0.022, 10), farbe, Vector3(0, y, 0), Vector3.ZERO, false)


static func _ringmesh(innen: float, aussen: float, ringe := 32, seiten := 8) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = innen
	t.outer_radius = aussen
	t.rings = ringe
	t.ring_segments = seiten
	return t


static func _halbkugel(r: float, hoehe: float) -> SphereMesh:
	var m := Stil3D.kugel(r, hoehe)
	m.is_hemisphere = true
	return m


# --- Klingen -------------------------------------------------------------------

## Schwert: geschwungene Parierstange, Knauf, Blutrinne und helle Schneiden;
## Zweihänder mit langem Griff, Lederfehlschärfe und Parierhaken. Ab Selten
## Goldband, ab Episch Flügel an der Parierstange, Legendär Runenklinge.
static func _schwert(n: Node3D, s: Dictionary, r: int, l: float, b: float, griff: float, parier: float,
		zweihand: bool) -> void:
	var k := _gekippt(n, -40.0 if zweihand else -45.0)
	var metall: Color = s["metall"]
	var beschlag: Color = s["beschlag"]
	var leder: Color = s["leder"]
	Stil3D.teil(k, Stil3D.zylinder(0.043, 0.048, griff), leder, Vector3(0, -griff * 0.5, 0))
	_wickel(k, -griff + 0.02, -0.02, 0.055, leder * 0.62, 5 if zweihand else 3)
	var knauf := 0.082 if zweihand else 0.066
	Stil3D.teil(k, Stil3D.kugel(knauf, knauf * 1.7, 8), beschlag, Vector3(0, -griff - 0.05, 0))
	_zacke(k, Vector3(0, -griff - 0.09, 0), Vector3(0, -griff - 0.19, 0), 0.032, beschlag)
	_box(k, Vector3(parier * 0.82, 0.075, 0.11), beschlag, Vector3.ZERO)
	for seite: float in [-1.0, 1.0]:  # nach unten geschwungene Enden
		_box(k, Vector3(parier * 0.24, 0.058, 0.085), beschlag, Vector3(parier * 0.47 * seite, -0.028, 0),
			Vector3(0, 0, -34.0 * seite))
		Stil3D.teil(k, Stil3D.kugel(0.042, -1, 8), beschlag, Vector3(parier * 0.56 * seite, -0.07, 0))
	var fuss := 0.04
	if zweihand:  # Fehlschärfe mit Lederwicklung und Parierhaken
		_box(k, Vector3(b * 0.8, 0.2, 0.07), leder, Vector3(0, fuss + 0.1, 0))
		for seite: float in [-1.0, 1.0]:
			Stil3D.teil(k, Stil3D.prisma(0.14, 0.12, 0.05), beschlag, Vector3((b * 0.5 + 0.05) * seite, fuss + 0.23, 0),
				Vector3(0, 0, -90.0 * seite))
	_box(k, Vector3(b, l, 0.045), metall, Vector3(0, fuss + l * 0.5, 0))
	Stil3D.teil(k, Stil3D.prisma(b, b * 1.5, 0.045), metall, Vector3(0, fuss + l + b * 0.75, 0))
	for seite: float in [-1.0, 1.0]:
		_schneide(k, s, Vector3(0.022, l, 0.052), Vector3((b * 0.5 - 0.012) * seite, fuss + l * 0.5, 0))
	_box(k, Vector3(b * 0.2, l * 0.84, 0.056), metall * 0.66, Vector3(0, fuss + l * 0.45, 0), Vector3.ZERO, false)
	if r >= 2:  # Goldband an der Parierstange
		_box(k, Vector3(parier * 0.84, 0.022, 0.125), _p("gold"), Vector3(0, 0.03, 0), Vector3.ZERO, false)
	if r >= 3:  # Flügel
		for seite: float in [-1.0, 1.0]:
			_zacke(k, Vector3(parier * 0.3 * seite, 0.02, 0), Vector3(parier * 0.66 * seite, 0.2, 0), 0.045, beschlag)
			_zacke(k, Vector3(parier * 0.22 * seite, 0.02, 0), Vector3(parier * 0.36 * seite, 0.16, 0), 0.032, beschlag)
	_stein(k, Vector3(0, 0, 0.066), 0.052, r, _p("gold"))
	_runen(k, Vector3(0, fuss + l * 0.14, 0.036), Vector3(0, fuss + l * 0.8, 0.036), r, b * 0.34)


## Dolch: kurze breite Blattklinge mit Grat, geschwungener Parier.
static func _dolch(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gekippt(n, -50.0)
	var metall: Color = s["metall"]
	var beschlag: Color = s["beschlag"]
	var leder: Color = s["leder"]
	Stil3D.teil(k, Stil3D.zylinder(0.043, 0.048, 0.18), leder, Vector3(0, -0.09, 0))
	_wickel(k, -0.17, -0.02, 0.055, leder * 0.62, 3)
	Stil3D.teil(k, Stil3D.kugel(0.062, 0.1, 8), beschlag, Vector3(0, -0.22, 0))
	_box(k, Vector3(0.2, 0.068, 0.095), beschlag, Vector3.ZERO)
	for seite: float in [-1.0, 1.0]:
		_zacke(k, Vector3(0.08 * seite, 0.0, 0), Vector3(0.17 * seite, 0.08, 0), 0.034, beschlag)
	_box(k, Vector3(0.15, 0.2, 0.045), metall, Vector3(0, 0.13, 0))
	Stil3D.teil(k, Stil3D.prisma(0.15, 0.28, 0.045), metall, Vector3(0, 0.37, 0))
	for seite: float in [-1.0, 1.0]:
		_schneide(k, s, Vector3(0.02, 0.22, 0.052), Vector3(0.064 * seite, 0.13, 0))
		_schneide(k, s, Vector3(0.018, 0.29, 0.052), Vector3(0.037 * seite, 0.37, 0), Vector3(0, 0, 14.5 * seite))
	_box(k, Vector3(0.028, 0.36, 0.058), metall * 0.66, Vector3(0, 0.21, 0), Vector3.ZERO, false)
	if r >= 3:
		for seite: float in [-1.0, 1.0]:
			_zacke(k, Vector3(0.06 * seite, 0.18, 0), Vector3(0.15 * seite, 0.3, 0), 0.028, metall)
	_stein(k, Vector3(0, 0, 0.058), 0.045, r, _p("gold"))
	_runen(k, Vector3(0, 0.1, 0.036), Vector3(0, 0.38, 0.036), r, 0.045)


## Axt: Bartblatt mit heller Schneide, Dorn hinten, Nieten; Zweihandaxt mit
## DOPPELblatt, längerem Stiel und Spitze oben.
static func _axt(n: Node3D, s: Dictionary, r: int, gross: bool) -> void:
	var k := _gekippt(n, -40.0)
	var metall: Color = s["metall"]
	var beschlag: Color = s["beschlag"]
	var l := 1.15 if gross else 0.95
	var f := 1.18 if gross else 1.0
	var kopf := l - 0.2
	Stil3D.teil(k, Stil3D.zylinder(0.045, 0.05, l), s["holz"], Vector3(0, l * 0.5, 0))
	_wickel(k, 0.02, 0.3, 0.06, s["leder"], 5)
	Stil3D.teil(k, Stil3D.kugel(0.065, -1, 8), beschlag, Vector3(0, 0.0, 0))
	_box(k, Vector3(0.14, 0.28 * f, 0.13), metall * 0.82, Vector3(0, kopf, 0))
	for y: float in [-0.11, 0.11]:
		_box(k, Vector3(0.155, 0.028, 0.145), beschlag, Vector3(0, kopf + y * f, 0), Vector3.ZERO, false)
	var seiten: Array = [1.0, -1.0] if gross else [1.0]
	for seite: float in seiten:
		Stil3D.teil(k, Stil3D.prisma(0.46 * f, 0.34 * f, 0.07), metall, Vector3(0.22 * f * seite, kopf, 0),
			Vector3(0, 0, 90.0 * seite))
		Stil3D.teil(k, Stil3D.prisma(0.2 * f, 0.22 * f, 0.062), metall, Vector3(0.3 * f * seite, kopf - 0.24 * f, 0),
			Vector3(0, 0, (180.0 - 25.0) * seite))  # Bart
		_schneide(k, s, Vector3(0.038, 0.46 * f, 0.082), Vector3(0.39 * f * seite, kopf, 0))
		_runen(k, Vector3(0.24 * f * seite, kopf - 0.11, 0.046), Vector3(0.24 * f * seite, kopf + 0.11, 0.046), r)
	if gross:
		_zacke(k, Vector3(0, l - 0.02, 0), Vector3(0, l + 0.2, 0), 0.055, metall)
	else:
		_zacke(k, Vector3(-0.06, kopf, 0), Vector3(-0.27, kopf, 0), 0.055, metall)
	if r >= 2:
		Stil3D.teil(k, Stil3D.zylinder(0.062, 0.062, 0.04, 12), _p("gold"), Vector3(0, kopf - 0.2 * f, 0),
			Vector3.ZERO, false)
	if r >= 3:
		for seite: float in [-1.0, 1.0]:
			_zacke(k, Vector3(0.05 * seite, kopf + 0.12 * f, 0), Vector3(0.17 * seite, kopf + 0.3 * f, 0), 0.034,
				beschlag)
	_stein(k, Vector3(0, kopf, 0.078), 0.055, r, _p("gold"))


## Knüppel: knorriger Holzkolben, Metallbänder, Dornen, Lederschlaufe.
static func _knueppel(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gekippt(n, -40.0)
	var metall: Color = s["metall"]
	var holz: Color = s["holz"]
	Stil3D.teil(k, Stil3D.zylinder(0.17, 0.062, 0.95, 9), holz, Vector3(0, 0.475, 0))
	_wickel(k, 0.02, 0.28, 0.078, s["leder"], 4)
	Stil3D.teil(k, _ringmesh(0.03, 0.07, 12, 6), s["leder"], Vector3(0, -0.05, 0), Vector3(90, 0, 0))
	Stil3D.teil(k, Stil3D.zylinder(0.15, 0.142, 0.07), metall, Vector3(0, 0.66, 0))
	Stil3D.teil(k, Stil3D.zylinder(0.176, 0.17, 0.08), metall, Vector3(0, 0.84, 0))
	for i in 6:
		var w := TAU * i / 6.0 + 0.3
		var rund := Vector3(sin(w), 0, cos(w))
		_zacke(k, rund * 0.15 + Vector3(0, 0.75, 0), rund * 0.27 + Vector3(0, 0.77, 0), 0.045, s["kante"],
			(s["kante"] as Color) * float(s["glanz"]))
	Stil3D.teil(k, Stil3D.kugel(0.165, 0.13, 9), holz * 0.85, Vector3(0, 0.95, 0))
	_box(k, Vector3(0.022, 0.19, 0.012), holz * 0.55, Vector3(-0.045, 0.45, 0.108), Vector3(-6, 0, 8), false)
	_box(k, Vector3(0.018, 0.14, 0.012), holz * 0.55, Vector3(0.05, 0.55, 0.12), Vector3(-6, 0, -12), false)
	if r >= 2:
		Stil3D.teil(k, Stil3D.zylinder(0.18, 0.178, 0.022), _p("gold"), Vector3(0, 0.885, 0), Vector3.ZERO, false)
	if r >= 3:
		_zacke(k, Vector3(0, 0.98, 0), Vector3(0, 1.17, 0), 0.06, s["beschlag"])
	_stein(k, Vector3(0, 0.84, 0.178), 0.055, r, _p("gold"))
	_runen(k, Vector3(0, 0.36, 0.1), Vector3(0, 0.6, 0.135), r, 0.045)


## Kriegshammer: gefaster Metallkopf mit Schlagflächen, Dornaufsatz und
## Schaftbändern.
static func _hammer(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gekippt(n, -40.0)
	var metall: Color = s["metall"]
	var beschlag: Color = s["beschlag"]
	Stil3D.teil(k, Stil3D.zylinder(0.045, 0.05, 1.08), s["holz"], Vector3(0, 0.54, 0))
	_wickel(k, 0.02, 0.32, 0.062, s["leder"], 5)
	Stil3D.teil(k, Stil3D.kugel(0.066, -1, 8), beschlag, Vector3(0, 0.0, 0))
	_box(k, Vector3(0.026, 0.26, 0.11), beschlag, Vector3(0, 0.74, 0), Vector3.ZERO, false)
	_box(k, Vector3(0.52, 0.28, 0.27), metall, Vector3(0, 1.0, 0))
	for seite: float in [-1.0, 1.0]:
		_box(k, Vector3(0.07, 0.34, 0.32), metall * 0.8, Vector3(0.29 * seite, 1.0, 0))
		_schneide(k, s, Vector3(0.024, 0.34, 0.33), Vector3(0.33 * seite, 1.0, 0))
		for y: float in [-0.085, 0.085]:
			Stil3D.teil(k, Stil3D.kugel(0.022, -1, 6), beschlag, Vector3(0.19 * seite, 1.0 + y, 0.145), Vector3.ZERO, false)
	_box(k, Vector3(0.11, 0.3, 0.29), beschlag, Vector3(0, 1.0, 0))
	_zacke(k, Vector3(0, 1.13, 0), Vector3(0, 1.32, 0), 0.05, metall)
	if r >= 2:
		for y: float in [-0.155, 0.155]:
			_box(k, Vector3(0.53, 0.024, 0.285), _p("gold"), Vector3(0, 1.0 + y, 0), Vector3.ZERO, false)
	if r >= 3:
		for seite: float in [-1.0, 1.0]:
			_zacke(k, Vector3(0.22 * seite, 1.13, 0), Vector3(0.33 * seite, 1.27, 0), 0.04, beschlag)
	_stein(k, Vector3(0, 1.0, 0.152), 0.055, r, _p("gold"))
	_runen(k, Vector3(-0.19, 1.0, 0.142), Vector3(0.19, 1.0, 0.142), r, 0.042)


# --- Fernkampf -------------------------------------------------------------------

## Reflexbogen: geschwungene Arme, Hornspitzen, Griffwicklung, Sehne.
static func _bogen(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gekippt(n, -40.0)
	var holz: Color = (s["holz"] as Color).lightened(0.22)
	var beschlag: Color = s["beschlag"]
	for seite: float in [-1.0, 1.0]:
		var p0 := Vector3(0, 0.14 * seite, 0)
		var p1 := Vector3(-0.11, 0.44 * seite, 0)
		var p2 := Vector3(-0.22, 0.64 * seite, 0)
		var p3 := Vector3(-0.17, 0.77 * seite, 0)
		_strebe(k, p0, p1, 0.058, holz)
		_strebe(k, p1, p2, 0.05, holz)
		_strebe(k, p2, p3, 0.038, holz)
		_zacke(k, p3, p3 + Vector3(0.05, 0.13 * seite, 0), 0.042, s["metall"])
		Stil3D.teil(k, Stil3D.zylinder(0.068, 0.068, 0.05, 10), beschlag, p1, Vector3(0, 0, 18.0 * seite), false)
		if r >= 3:  # Klingenfinnen
			_zacke(k, p1 + Vector3(-0.02, 0, 0), p1 + Vector3(-0.2, 0.06 * seite, 0), 0.045, s["metall"],
				(s["kante"] as Color) * float(s["glanz"]))
		_runen(k, p0 + Vector3(0, 0.05 * seite, 0.062), p1 + Vector3(0, 0, 0.062), r, 0.04)
	Stil3D.teil(k, Stil3D.zylinder(0.074, 0.074, 0.3, 10), s["leder"], Vector3.ZERO)
	_wickel(k, -0.14, 0.14, 0.08, (s["leder"] as Color) * 0.62, 5)
	var sehne: Color = s["kante"]
	_strebe(k, Vector3(-0.215, 0.66, 0), Vector3(-0.215, -0.66, 0), 0.02, sehne, false,
		sehne * float(s["glanz"]))
	if r >= 2:
		for y: float in [-0.155, 0.155]:
			Stil3D.teil(k, Stil3D.zylinder(0.084, 0.084, 0.03, 10), _p("gold"), Vector3(0, y, 0), Vector3.ZERO, false)
	_stein(k, Vector3(0, 0, 0.088), 0.052, r, _p("gold"))


## Armbrust: Schaft mit Beschlägen, Querbogen mit Sehne, Bolzen, Steigbügel.
static func _armbrust(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gekippt(n, -40.0)
	var metall: Color = s["metall"]
	var beschlag: Color = s["beschlag"]
	var holz: Color = s["holz"]
	_box(k, Vector3(0.13, 0.86, 0.1), holz, Vector3(0, -0.08, 0))
	_box(k, Vector3(0.19, 0.26, 0.12), holz, Vector3(0, -0.5, 0))
	_box(k, Vector3(0.2, 0.035, 0.13), beschlag, Vector3(0, -0.62, 0), Vector3.ZERO, false)
	_box(k, Vector3(0.04, 0.13, 0.05), metall, Vector3(0.09, -0.26, 0), Vector3(0, 0, -16))
	_box(k, Vector3(0.15, 0.1, 0.115), beschlag, Vector3(0, 0.26, 0))
	for seite: float in [-1.0, 1.0]:
		_strebe(k, Vector3(0, 0.3, 0.02), Vector3(0.3 * seite, 0.24, 0.02), 0.047, metall)
		_strebe(k, Vector3(0.3 * seite, 0.24, 0.02), Vector3(0.5 * seite, 0.12, 0.02), 0.038, metall)
		_zacke(k, Vector3(0.5 * seite, 0.12, 0.02), Vector3(0.58 * seite, 0.02, 0.02), 0.04, beschlag)
		_strebe(k, Vector3(0.5 * seite, 0.12, 0.04), Vector3(0, -0.06, 0.07), 0.014, s["kante"], false,
			(s["kante"] as Color) * float(s["glanz"]))
		if r >= 3:
			_zacke(k, Vector3(0.3 * seite, 0.26, 0.02), Vector3(0.38 * seite, 0.43, 0.02), 0.038, metall)
	_box(k, Vector3(0.05, 0.66, 0.05), metall * 1.15, Vector3(0, 0.17, 0.07), Vector3.ZERO, false)
	Stil3D.teil(k, Stil3D.prisma(0.11, 0.15, 0.05), s["kante"], Vector3(0, 0.57, 0.07))
	Stil3D.teil(k, _ringmesh(0.055, 0.095, 12, 6), metall, Vector3(0, 0.44, -0.02), Vector3(90, 0, 0))
	if r >= 2:
		for y: float in [-0.36, 0.06]:
			_box(k, Vector3(0.145, 0.028, 0.115), _p("gold"), Vector3(0, y, 0), Vector3.ZERO, false)
	_stein(k, Vector3(0, 0.26, 0.11), 0.048, r, _p("gold"))
	_runen(k, Vector3(0, -0.5, 0.068), Vector3(0, -0.14, 0.062), r, 0.045)


# --- Stäbe -----------------------------------------------------------------------

## Offensivstab: Gabel, die ein leuchtendes Doppelprisma hält; ab Episch
## schweben Splitter um den Kristall.
static func _kristallstab(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gekippt(n, -35.0)
	var holz: Color = s["holz"]
	var beschlag: Color = s["beschlag"]
	Stil3D.teil(k, Stil3D.zylinder(0.05, 0.058, 1.0), holz, Vector3(0, 0.5, 0))
	_wickel(k, 0.3, 0.56, 0.064, s["leder"], 5)
	_zacke(k, Vector3(0, 0.02, 0), Vector3(0, -0.14, 0), 0.055, s["metall"])
	for y: float in [0.26, 0.84]:
		Stil3D.teil(k, Stil3D.zylinder(0.068, 0.068, 0.05), beschlag, Vector3(0, y, 0), Vector3.ZERO, false)
	for seite: float in [-1.0, 1.0]:
		_strebe(k, Vector3(0, 0.98, 0), Vector3(0.21 * seite, 1.2, 0), 0.047, holz)
		_strebe(k, Vector3(0.21 * seite, 1.2, 0), Vector3(0.12 * seite, 1.48, 0), 0.036, s["metall"])
		_zacke(k, Vector3(0.22 * seite, 1.2, 0), Vector3(0.36 * seite, 1.25, 0), 0.036, beschlag)
	var licht := _p("kristall")
	Stil3D.teil(k, Stil3D.prisma(0.28, 0.34, 0.2), licht, Vector3(0, 1.43, 0), Vector3(0, 30, 0), true,
		licht * 0.55)
	Stil3D.teil(k, Stil3D.prisma(0.28, 0.22, 0.2), licht, Vector3(0, 1.15, 0), Vector3(180, -30, 0), true,
		licht * 0.55)
	if r >= 2:
		Stil3D.teil(k, _ringmesh(0.07, 0.11, 16, 6), _p("gold"), Vector3(0, 0.94, 0))
	if r >= 3:
		var farbe := GegenstandLook.selten_farbe(r)
		var orte: Array = [Vector3(-0.33, 1.47, 0), Vector3(0.34, 1.53, 0), Vector3(0.02, 1.76, 0)]
		for i in (3 if r >= 4 else 2):
			var p: Vector3 = orte[i]
			Stil3D.teil(k, Stil3D.prisma(0.09, 0.13, 0.06), farbe, p, Vector3(0, 0, 20 - i * 25), true,
				farbe * GegenstandLook.glut(r))
	_stein(k, Vector3(0, 0.99, 0.07), 0.05, r, _p("gold"))
	_runen(k, Vector3(0, 0.62, 0.06), Vector3(0, 0.8, 0.06), r, 0.038)


## Heiligstab: Ring mit Perlen um eine leuchtende Kugel; ab Episch ein
## Strahlenkranz.
static func _ringstab(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gekippt(n, -35.0)
	var beschlag: Color = s["beschlag"]
	var holz: Color = (s["holz"] as Color).lightened(0.25)
	Stil3D.teil(k, Stil3D.zylinder(0.05, 0.058, 1.0), holz, Vector3(0, 0.5, 0))
	_wickel(k, 0.3, 0.56, 0.064, s["leder"], 5)
	Stil3D.teil(k, Stil3D.kugel(0.07, -1, 8), beschlag, Vector3(0, -0.02, 0))
	Stil3D.teil(k, Stil3D.zylinder(0.072, 0.072, 0.06), beschlag, Vector3(0, 1.0, 0), Vector3.ZERO, false)
	var mitte := Vector3(0, 1.31, 0)
	Stil3D.teil(k, _ringmesh(0.23, 0.29), beschlag, mitte, Vector3(90, 0, 0))
	for i in 8:
		var w := TAU * i / 8.0
		var richtung := Vector3(sin(w), cos(w), 0)
		Stil3D.teil(k, Stil3D.kugel(0.066, -1, 8), beschlag, mitte + richtung * 0.26 + Vector3(0, 0, 0.01))
		if r >= 3 and i % (1 if r >= 4 else 2) == 0:
			_zacke(k, mitte + richtung * 0.3, mitte + richtung * 0.47, 0.035, _p("gold"),
				GegenstandLook.selten_farbe(r) * GegenstandLook.glut(r))
	var kern := _p("glut") if r == 0 else GegenstandLook.selten_farbe(r)
	Stil3D.teil(k, Stil3D.kugel(0.13, -1, 10), kern.lightened(0.15), mitte, Vector3.ZERO, true, kern * 0.6)
	if r >= 2:
		Stil3D.teil(k, _ringmesh(0.072, 0.11, 16, 6), _p("gold"), Vector3(0, 0.92, 0))
	_runen(k, Vector3(0, 0.62, 0.06), Vector3(0, 0.82, 0.06), r, 0.038)


# --- Schilde und Nebenhand -------------------------------------------------------

## Rundschild: Holzscheibe (ab Mithril Metall), Nietenrand, Wappenbalken und
## Buckel; ab Episch Randdornen.
static func _schild_rund(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gelenk(n, Vector3(0, -28, 0))
	var metall: Color = s["metall"]
	var beschlag: Color = s["beschlag"]
	var flaeche: Color = (s["holz"] as Color) if (s["glanz"] as float) <= 0.0 else metall * 0.85
	Stil3D.teil(k, Stil3D.zylinder(0.5, 0.5, 0.08, 24), flaeche, Vector3.ZERO, Vector3(90, 0, 0))
	Stil3D.teil(k, _ringmesh(0.45, 0.55, 32, 8), metall, Vector3(0, 0, 0.02), Vector3(90, 0, 0))
	for i in 8:
		var w := TAU * i / 8.0 + 0.4
		Stil3D.teil(k, Stil3D.kugel(0.035, -1, 6), beschlag, Vector3(sin(w) * 0.5, cos(w) * 0.5, 0.075), Vector3.ZERO, false)
		if r >= 3 and i % 2 == 0:
			_zacke(k, Vector3(sin(w) * 0.52, cos(w) * 0.52, 0), Vector3(sin(w) * 0.7, cos(w) * 0.7, 0), 0.055, metall)
	var wappen := _p("umhang") if (s["glanz"] as float) < 0.6 else _p("robe_lila")
	_box(k, Vector3(0.18, 0.88, 0.02), wappen, Vector3(0, 0, 0.045), Vector3(0, 0, 40), false)
	_box(k, Vector3(0.045, 0.9, 0.03), beschlag, Vector3(0, 0, 0.055), Vector3(0, 0, -50), false)
	Stil3D.teil(k, Stil3D.kugel(0.15, 0.13, 10), beschlag, Vector3(0, 0, 0.055))
	_schneide(k, s, Vector3(0.07, 0.07, 0.05), Vector3(0, 0, 0.12), Vector3(0, 0, 45))
	if r >= 2:
		Stil3D.teil(k, _ringmesh(0.19, 0.225, 24, 6), _p("gold"), Vector3(0, 0, 0.05), Vector3(90, 0, 0), false)
	_stein(k, Vector3(0, 0, 0.14), 0.07, r, _p("gold"))
	_runen(k, Vector3(-0.3, -0.2, 0.06), Vector3(-0.3, 0.2, 0.06), r, 0.05)


## Turmschild: gewölbte Fläche mit Metallrand, Kreuz, Nieten und Spitze.
static func _turmschild(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gelenk(n, Vector3(0, -24, 0))
	var metall: Color = s["metall"]
	var beschlag: Color = s["beschlag"]
	var feld := _p("ruestung_dunkel") if (s["glanz"] as float) <= 0.0 else metall * 0.62
	_box(k, Vector3(0.66, 1.0, 0.08), feld, Vector3.ZERO)
	_box(k, Vector3(0.75, 1.08, 0.05), metall, Vector3(0, 0, -0.03))
	Stil3D.teil(k, Stil3D.prisma(0.75, 0.2, 0.07), metall, Vector3(0, -0.64, -0.01), Vector3(180, 0, 0))
	_box(k, Vector3(0.11, 0.76, 0.03), beschlag, Vector3(0, -0.02, 0.05), Vector3.ZERO, false)
	_box(k, Vector3(0.48, 0.11, 0.03), beschlag, Vector3(0, 0.14, 0.05), Vector3.ZERO, false)
	for x: float in [-0.28, 0.28]:
		for y: float in [-0.43, 0.0, 0.43]:
			Stil3D.teil(k, Stil3D.kugel(0.038, -1, 6), beschlag, Vector3(x, y, 0.045), Vector3.ZERO, false)
		_schneide(k, s, Vector3(0.022, 1.02, 0.02), Vector3(x * 1.25, 0, 0.02))
	if r >= 2:
		for y: float in [-0.49, 0.49]:
			_box(k, Vector3(0.66, 0.03, 0.02), _p("gold"), Vector3(0, y, 0.05), Vector3.ZERO, false)
	if r >= 3:
		for x: float in [-0.3, 0.0, 0.3]:
			_zacke(k, Vector3(x, 0.52, 0), Vector3(x, 0.72 if x == 0.0 else 0.66, 0), 0.065, metall)
	_stein(k, Vector3(0, 0.14, 0.08), 0.075, r, _p("gold"))
	_runen(k, Vector3(0, -0.36, 0.07), Vector3(0, -0.04, 0.07), r, 0.055)


## Zauberbuch: dicker Band mit Rückenbünden, Ecken, Schließe und Lesezeichen.
static func _buch(n: Node3D, s: Dictionary, r: int, stufe: int) -> void:
	var k := _gelenk(n, Vector3(8, -32, 0))
	var einbaende := [_p("daemon_dunkel"), _p("braun") * 0.72, _p("ruestung_dunkel"), (s["leder"] as Color) * 1.25,
		_p("schatten")]
	var deckel: Color = einbaende[clampi(stufe, 1, 5) - 1]
	var beschlag: Color = s["beschlag"]
	for z: float in [-0.13, 0.13]:
		_box(k, Vector3(0.58, 0.76, 0.05), deckel, Vector3(0, 0, z))
	_box(k, Vector3(0.53, 0.7, 0.22), _p("knochen"), Vector3(0.02, 0, 0))
	Stil3D.teil(k, Stil3D.zylinder(0.15, 0.15, 0.76, 12), deckel, Vector3(-0.27, 0, 0))
	for y: float in [-0.26, 0.0, 0.26]:
		Stil3D.teil(k, Stil3D.zylinder(0.162, 0.162, 0.045, 12), beschlag, Vector3(-0.27, y, 0), Vector3.ZERO, false)
	for x: float in [-0.19, 0.22]:
		for y: float in [-0.31, 0.31]:
			Stil3D.teil(k, Stil3D.prisma(0.13, 0.13, 0.025), beschlag, Vector3(x + 0.02 * signf(x), y, 0.165),
				Vector3(0, 0, -45.0 * signf(x) if y > 0.0 else -135.0 * signf(x)), false)
	_box(k, Vector3(0.14, 0.07, 0.34), s["leder"], Vector3(0.29, 0, 0))
	_box(k, Vector3(0.04, 0.09, 0.05), beschlag, Vector3(0.355, 0, 0.14))
	_box(k, Vector3(0.06, 0.2, 0.02), _p("umhang"), Vector3(0.1, -0.45, 0.02), Vector3(0, 0, 8))
	Stil3D.teil(k, Stil3D.zylinder(0.13, 0.13, 0.03, 12), beschlag, Vector3(0.02, 0, 0.165), Vector3(90, 0, 0))
	if r == 0:
		Stil3D.teil(k, Stil3D.kugel(0.085, -1, 10), _p("kristall"), Vector3(0.02, 0, 0.19), Vector3.ZERO, true,
			_p("kristall") * 0.6)
	_stein(k, Vector3(0.02, 0, 0.19), 0.078, r, _p("gold"))
	if r >= 3:
		for y: float in [-0.37, 0.37]:
			_zacke(k, Vector3(0.28, y, 0), Vector3(0.4, y * 1.25, 0), 0.05, beschlag)
	_runen(k, Vector3(-0.1, -0.22, 0.17), Vector3(0.14, -0.22, 0.17), r, 0.045)
	_runen(k, Vector3(-0.1, 0.22, 0.17), Vector3(0.14, 0.22, 0.17), r, 0.045)


## Kristallfokus: leuchtende Kugel in einer Metallkralle auf kurzem Griff.
static func _fokus(n: Node3D, s: Dictionary, r: int, stufe: int) -> void:
	var k := _gekippt(n, -12.0)
	var beschlag: Color = s["beschlag"]
	Stil3D.teil(k, Stil3D.zylinder(0.055, 0.065, 0.34), s["holz"], Vector3(0, 0.17, 0))
	_wickel(k, 0.06, 0.28, 0.072, s["leder"], 4)
	_zacke(k, Vector3(0, 0.02, 0), Vector3(0, -0.14, 0), 0.06, s["metall"])
	Stil3D.teil(k, Stil3D.zylinder(0.18, 0.07, 0.14, 10), beschlag, Vector3(0, 0.38, 0))
	var kerne := [_p("kristall"), _p("kristall").lightened(0.3), _p("seele"), _p("moos"), _p("lila")]
	var licht: Color = kerne[clampi(stufe, 1, 5) - 1]
	Stil3D.teil(k, Stil3D.kugel(0.245, -1, 12), licht, Vector3(0, 0.66, 0), Vector3.ZERO, true, licht * 0.45)
	for i in 3:
		var w := TAU * i / 3.0 + 0.5
		var aussen := Vector3(sin(w) * 0.24, 0.6, cos(w) * 0.24)
		_strebe(k, Vector3(sin(w) * 0.15, 0.44, cos(w) * 0.15), aussen, 0.035, beschlag)
		_strebe(k, aussen, Vector3(sin(w) * 0.17, 0.82, cos(w) * 0.17), 0.028, beschlag)
		if r >= 3:
			_zacke(k, aussen, Vector3(sin(w) * 0.42, 0.66, cos(w) * 0.42), 0.035, beschlag)
	Stil3D.teil(k, Stil3D.kugel(0.052, -1, 8), _p("weiss"), Vector3(-0.08, 0.76, 0.18), Vector3.ZERO, false,
		_p("weiss") * 0.5)
	_stein(k, Vector3(0, 0.38, 0.14), 0.055, r, _p("gold"))
	if r >= 3:
		var farbe := GegenstandLook.selten_farbe(r)
		for i in (3 if r >= 4 else 2):
			Stil3D.teil(k, Stil3D.prisma(0.08, 0.12, 0.05), farbe, [Vector3(-0.34, 0.92, 0), Vector3(0.35, 0.86, 0),
				Vector3(0.04, 1.06, 0)][i], Vector3(0, 0, 25 - i * 30), true, farbe * GegenstandLook.glut(r))


## Relikt: Reliquiar mit Ecksäulen, Giebeldach, leuchtendem Fenster und Kreuz.
static func _relikt(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gelenk(n, Vector3(0, -30, 0))
	var schrein: Color = s["beschlag"]
	var dach: Color = (s["metall"] as Color) if r < 2 else _p("gold")
	_box(k, Vector3(0.7, 0.1, 0.46), schrein * 0.6, Vector3(0, 0.05, 0))
	_box(k, Vector3(0.52, 0.36, 0.34), schrein, Vector3(0, 0.28, 0))
	for x: float in [-0.29, 0.29]:
		Stil3D.teil(k, Stil3D.zylinder(0.045, 0.045, 0.4, 8), schrein * 0.8, Vector3(x, 0.3, 0.16))
		_zacke(k, Vector3(x, 0.5, 0.16), Vector3(x, 0.66, 0.16), 0.05, dach)
	var fenster := _p("daemon") if r == 0 else GegenstandLook.selten_farbe(r)
	_box(k, Vector3(0.2, 0.2, 0.02), fenster, Vector3(0, 0.27, 0.175), Vector3.ZERO, false, fenster * 0.75)
	Stil3D.teil(k, Stil3D.prisma(0.2, 0.09, 0.02), fenster, Vector3(0, 0.415, 0.175), Vector3.ZERO, false,
		fenster * 0.75)
	_box(k, Vector3(0.025, 0.2, 0.025), schrein * 0.55, Vector3(0, 0.27, 0.19), Vector3.ZERO, false)
	_box(k, Vector3(0.3, 0.04, 0.03), schrein * 0.75, Vector3(0, 0.15, 0.175), Vector3.ZERO, false)
	Stil3D.teil(k, Stil3D.prisma(0.66, 0.24, 0.44), dach, Vector3(0, 0.58, 0))
	_box(k, Vector3(0.06, 0.24, 0.06), schrein, Vector3(0, 0.82, 0))
	_box(k, Vector3(0.16, 0.06, 0.06), schrein, Vector3(0, 0.86, 0))
	_stein(k, Vector3(0, 0.57, 0.23), 0.052, r, _p("gold"))
	_runen(k, Vector3(-0.2, 0.05, 0.235), Vector3(0.2, 0.05, 0.235), r, 0.04)


## Heiliges Kreuz mit verbreiterten Enden und Stein; ab Episch Strahlenring.
static func _kreuz(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gelenk(n, Vector3(0, -22, 0))
	var metall: Color = s["beschlag"]
	var glanz := _p("glut") * (0.12 + 0.05 * r)
	_box(k, Vector3(0.14, 0.9, 0.1), metall, Vector3(0, 0.45, 0), Vector3.ZERO, true, glanz)
	_box(k, Vector3(0.56, 0.14, 0.1), metall, Vector3(0, 0.62, 0), Vector3.ZERO, true, glanz)
	for e: Array in [[Vector3(0, 0.92, 0), 0.0], [Vector3(-0.3, 0.62, 0), 90.0], [Vector3(0.3, 0.62, 0), -90.0]]:
		Stil3D.teil(k, Stil3D.prisma(0.24, 0.13, 0.1), metall, e[0], Vector3(0, 0, 180.0 + float(e[1])), true, glanz)
	_wickel(k, 0.02, 0.26, 0.09, s["leder"], 4)
	Stil3D.teil(k, Stil3D.kugel(0.065, -1, 8), metall, Vector3(0, -0.04, 0))
	if r >= 3:
		var farbe := GegenstandLook.selten_farbe(r)
		Stil3D.teil(k, _ringmesh(0.2, 0.245, 24, 6), farbe, Vector3(0, 0.62, -0.03), Vector3(90, 0, 0), true,
			farbe * GegenstandLook.glut(r))
	if r == 0:
		Stil3D.teil(k, Stil3D.kugel(0.075, -1, 10), _p("umhang"), Vector3(0, 0.62, 0.06), Vector3.ZERO, true,
			_p("umhang") * 0.4)
	_stein(k, Vector3(0, 0.62, 0.065), 0.066, r, _p("gold"))
	_runen(k, Vector3(0, 0.34, 0.056), Vector3(0, 0.5, 0.056), r, 0.042)


## Köcher: genähte Lederröhre mit Beschlägen, Riemen und gefiederten Pfeilen.
static func _koecher(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gekippt(n, -18.0)
	var beschlag: Color = s["beschlag"]
	var leder: Color = s["leder"]
	Stil3D.teil(k, Stil3D.zylinder(0.17, 0.135, 0.78, 12), leder, Vector3(0, 0.39, 0))
	for y: float in [0.1, 0.42, 0.74]:
		Stil3D.teil(k, Stil3D.zylinder(0.18, 0.172, 0.05, 12), beschlag, Vector3(0, y, 0), Vector3.ZERO, false)
	Stil3D.teil(k, Stil3D.kugel(0.135, 0.12, 10), leder * 0.75, Vector3(0, 0.01, 0))
	_strebe(k, Vector3(0.13, 0.72, 0.09), Vector3(0.3, 0.42, 0.09), 0.025, leder * 0.7)
	_strebe(k, Vector3(0.3, 0.42, 0.09), Vector3(0.12, 0.14, 0.09), 0.025, leder * 0.7)
	var federn := _p("weiss") if r == 0 else GegenstandLook.selten_farbe(r)
	for i in 4:
		var x := -0.09 + i * 0.06
		var hoch := 0.05 * float(i % 2)
		Stil3D.teil(k, Stil3D.zylinder(0.016, 0.016, 0.3, 6), s["holz"], Vector3(x, 0.9 + hoch, 0.02))
		Stil3D.teil(k, Stil3D.prisma(0.1, 0.17, 0.02), federn, Vector3(x, 1.07 + hoch, 0.02), Vector3(0, 30 - i * 20, 0),
			true, federn * (GegenstandLook.glut(r) * 0.5))
	if r >= 2:
		Stil3D.teil(k, Stil3D.zylinder(0.185, 0.182, 0.022, 12), _p("gold"), Vector3(0, 0.78, 0), Vector3.ZERO, false)
	_stein(k, Vector3(0, 0.42, 0.175), 0.058, r, _p("gold"))
	_runen(k, Vector3(0, 0.18, 0.158), Vector3(0, 0.32, 0.165), r, 0.04)


# --- Rüstungen -----------------------------------------------------------------------

## Brustpanzer mit Halskragen, Taille, gestaffelten Schultern, Gürtel und
## Schößen. art 0 = Leder (Schnürung, Nähte), 1 = Kette (Ringraster,
## Wappenstreifen), 2 = Platte (Brustgrat, Nieten, Plattenschöße).
static func _ruestung(n: Node3D, s: Dictionary, r: int, art: int) -> void:
	var k := _gelenk(n, Vector3(0, -22, 0))
	var metall: Color = s["metall"]
	var beschlag: Color = s["beschlag"]
	var leder: Color = s["leder"]
	var farbe: Color = [leder * 1.15, metall * 0.78, metall][art]
	var schulter := [0.15, 0.17, 0.2][art] as float
	_box(k, Vector3(0.64, 0.42, 0.32), farbe, Vector3(0, 0.66, 0))
	_box(k, Vector3(0.52, 0.32, 0.28), farbe * 0.86, Vector3(0, 0.34, 0))
	for seite: float in [-1.0, 1.0]:
		_box(k, Vector3(schulter * 1.7, schulter * 1.0, 0.4), farbe * 0.96, Vector3(0.39 * seite, 0.86, 0),
			Vector3(0, 0, -20.0 * seite))
		_box(k, Vector3(schulter * 1.35, schulter * 0.6, 0.35), farbe * 0.76, Vector3(0.43 * seite, 0.73, 0),
			Vector3(0, 0, -28.0 * seite))
		if art == 2 or r >= 2:
			_box(k, Vector3(schulter * 1.72, 0.03, 0.42), _p("gold") if r >= 2 else beschlag,
				Vector3(0.4 * seite, 0.815, 0), Vector3(0, 0, -20.0 * seite), false)
		if r >= 3:
			_zacke(k, Vector3(0.4 * seite, 0.92, 0), Vector3(0.62 * seite, 1.13, 0), 0.06, metall)
			_zacke(k, Vector3(0.49 * seite, 0.86, 0), Vector3(0.74 * seite, 0.96, 0), 0.045, metall)
	_box(k, Vector3(0.3, 0.09, 0.3), farbe * 0.7, Vector3(0, 0.91, 0))  # Halskragen
	Stil3D.teil(k, Stil3D.prisma(0.24, 0.17, 0.02), _p("schwarz"), Vector3(0, 0.8, 0.165), Vector3(180, 0, 0), false)
	_box(k, Vector3(0.56, 0.085, 0.31), leder * 0.66, Vector3(0, 0.22, 0))
	_box(k, Vector3(0.11, 0.11, 0.03), beschlag, Vector3(0, 0.22, 0.165))
	_box(k, Vector3(0.05, 0.05, 0.02), leder * 0.5, Vector3(0, 0.22, 0.185), Vector3.ZERO, false)
	for seite: float in [-1.0, 1.0]:  # Schöße
		_box(k, Vector3(0.22, 0.2, 0.05), farbe * 0.9, Vector3(0.16 * seite, 0.09, 0.13), Vector3(-8, 0, 6.0 * seite))
	match art:
		0:  # Leder: Schnürung, Nähte, Schulterschnallen
			for i in 3:
				var y := 0.52 + i * 0.085
				_box(k, Vector3(0.14, 0.016, 0.012), _p("knochen"), Vector3(0, y, 0.167), Vector3(0, 0, 22), false)
				_box(k, Vector3(0.14, 0.016, 0.012), _p("knochen"), Vector3(0, y, 0.167), Vector3(0, 0, -22), false)
			for x: float in [-0.22, 0.22]:
				_box(k, Vector3(0.024, 0.36, 0.012), leder * 1.6, Vector3(x, 0.62, 0.164), Vector3.ZERO, false)
				_box(k, Vector3(0.07, 0.06, 0.03), beschlag, Vector3(x, 0.82, 0.17))
		1:  # Kette: Ringraster und Wappenstreifen
			var ring := _ringmesh(0.024, 0.047, 10, 4)
			for reihe in 4:
				var y := 0.32 + reihe * 0.13
				var breite := 0.21 if reihe == 0 else 0.26
				var x := -breite
				while x <= breite + 0.001:
					if absf(x) > 0.08:
						Stil3D.teil(k, ring, metall * 1.25, Vector3(x, y, 0.163 if reihe > 0 else 0.145), Vector3(90, 0, 0), false)
					x += 0.085
			_box(k, Vector3(0.13, 0.62, 0.02), _p("umhang"), Vector3(0, 0.46, 0.172))
		2:  # Platte: Brustgrat, Nieten, Bauchreifen
			_box(k, Vector3(0.055, 0.34, 0.06), s["kante"], Vector3(0, 0.6, 0.17))
			for x: float in [-0.24, 0.24]:
				for y: float in [0.52, 0.8]:
					Stil3D.teil(k, Stil3D.kugel(0.028, -1, 6), beschlag, Vector3(x, y, 0.165), Vector3.ZERO, false)
			for y: float in [0.45, 0.34]:
				_box(k, Vector3(0.6 if y > 0.4 else 0.54, 0.04, 0.33), metall * 0.6, Vector3(0, y, 0), Vector3.ZERO, false)
	if r >= 2:
		for seite: float in [-1.0, 1.0]:
			_box(k, Vector3(0.17, 0.02, 0.012), _p("gold"), Vector3(0.11 * seite, 0.74, 0.182), Vector3(0, 0, 28.0 * seite), false)
	_stein(k, Vector3(0, 0.68, 0.19), 0.065, r, _p("gold"))
	_runen(k, Vector3(-0.2, 0.55, 0.176), Vector3(-0.2, 0.75, 0.176), r, 0.045)
	_runen(k, Vector3(0.2, 0.55, 0.176), Vector3(0.2, 0.75, 0.176), r, 0.045)


## Robe: ausgestellter Rock, Kragen, Kapuze, Trompeten-Ärmel, Saum, Schärpe
## und Mittelband; Stofffarbe je Stufe, Saum in der Beschlagfarbe.
static func _robe(n: Node3D, s: Dictionary, r: int, stoff: Color) -> void:
	var k := _gelenk(n, Vector3(0, -18, 0))
	var saum: Color = s["beschlag"]
	Stil3D.teil(k, Stil3D.zylinder(0.2, 0.42, 0.86, 14), stoff, Vector3(0, 0.43, 0))
	Stil3D.teil(k, Stil3D.kugel(0.25, 0.3, 12), stoff, Vector3(0, 0.85, 0))
	Stil3D.teil(k, Stil3D.kugel(0.17, -1, 10), stoff * 0.7, Vector3(0, 0.98, -0.11))
	for seite: float in [-1.0, 1.0]:
		Stil3D.teil(k, Stil3D.zylinder(0.07, 0.135, 0.42, 10), stoff, Vector3(0.29 * seite, 0.68, 0.02),
			Vector3(0, 0, 24 * seite))
		Stil3D.teil(k, Stil3D.zylinder(0.14, 0.14, 0.04, 10), saum, Vector3(0.375 * seite, 0.49, 0.02),
			Vector3(0, 0, 24 * seite), false)
		Stil3D.teil(k, Stil3D.prisma(0.17, 0.26, 0.04), stoff * 0.72, Vector3(0.16 * seite, 1.02, -0.02),
			Vector3(0, 0, -28.0 * seite))  # Stehkragen
		if r >= 3:
			_zacke(k, Vector3(0.22 * seite, 0.9, 0), Vector3(0.45 * seite, 1.06, 0), 0.05, saum)
	Stil3D.teil(k, Stil3D.zylinder(0.43, 0.43, 0.05, 14), saum, Vector3(0, 0.03, 0), Vector3.ZERO, false)
	Stil3D.teil(k, Stil3D.zylinder(0.31, 0.315, 0.08, 14), stoff * 0.55, Vector3(0, 0.48, 0))
	_box(k, Vector3(0.09, 0.12, 0.03), saum, Vector3(0, 0.48, 0.32))
	_box(k, Vector3(0.11, 0.44, 0.02), stoff * 0.5, Vector3(0, 0.23, 0.352), Vector3(-14.5, 0, 0), false)
	for x: float in [-0.062, 0.062]:
		_box(k, Vector3(0.02, 0.44, 0.022), saum, Vector3(x, 0.23, 0.355), Vector3(-14.5, 0, 0), false)
	_box(k, Vector3(0.08, 0.28, 0.02), saum, Vector3(0, 0.67, 0.262), Vector3(-14.5, 0, 0), false)
	if r >= 2:
		Stil3D.teil(k, Stil3D.zylinder(0.405, 0.41, 0.02, 14), _p("gold"), Vector3(0, 0.1, 0), Vector3.ZERO, false)
	_stein(k, Vector3(0, 0.77, 0.27), 0.065, r, _p("gold"))
	_runen(k, Vector3(0, 0.12, 0.392), Vector3(0, 0.34, 0.335), r, 0.055)


# --- Kopf, Hände, Füße, Schmuck ---------------------------------------------------

## Leichter Helm: Lederkappe mit Randband, Nieten, Wangenklappen und
## Nackenschutz.
static func _helm_leicht(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gelenk(n, Vector3(0, -40, 0))
	var leder: Color = (s["leder"] as Color) * 1.2
	var beschlag: Color = s["beschlag"]
	Stil3D.teil(k, _halbkugel(0.34, 0.36), leder, Vector3(0, 0.2, 0))
	Stil3D.teil(k, Stil3D.zylinder(0.35, 0.35, 0.07, 14), leder * 0.65, Vector3(0, 0.22, 0), Vector3.ZERO, false)
	for i in 7:
		var w := (i - 3) * 0.42
		Stil3D.teil(k, Stil3D.kugel(0.025, -1, 6), beschlag, Vector3(sin(w) * 0.355, 0.22, cos(w) * 0.355), Vector3.ZERO,
			false)
	for seite: float in [-1.0, 1.0]:
		_strebe(k, Vector3(0.3 * seite, 0.2, 0.08), Vector3(0.27 * seite, -0.08, 0.14), 0.07, leder * 0.9)
		_box(k, Vector3(0.045, 0.14, 0.02), beschlag, Vector3(0.27 * seite, -0.02, 0.215), Vector3(0, 0, -6.0 * seite),
			false)
		if r >= 3:
			_zacke(k, Vector3(0.3 * seite, 0.34, 0), Vector3(0.52 * seite, 0.62, 0), 0.06, s["metall"])
	_box(k, Vector3(0.46, 0.22, 0.07), leder * 0.9, Vector3(0, 0.1, -0.3), Vector3(-14, 0, 0))
	_box(k, Vector3(0.055, 0.045, 0.66), beschlag, Vector3(0, 0.558, 0.0), Vector3.ZERO, false)
	if r >= 2:
		Stil3D.teil(k, Stil3D.zylinder(0.358, 0.358, 0.022, 14), _p("gold"), Vector3(0, 0.265, 0), Vector3.ZERO, false)
	_stein(k, Vector3(0, 0.34, 0.32), 0.052, r, _p("gold"))
	_runen(k, Vector3(-0.17, 0.3, 0.3), Vector3(-0.08, 0.47, 0.27), r, 0.035)


## Schwerer Helm wie an der Figur: Kalotte mit Stirnband, Nasenschutz,
## spitze Wangenplatten und gezackter Kamm.
static func _helm_schwer(n: Node3D, s: Dictionary, r: int) -> void:
	var k := _gelenk(n, Vector3(0, -34, 0))
	var metall: Color = s["metall"]
	var beschlag: Color = s["beschlag"]
	Stil3D.teil(k, _halbkugel(0.34, 0.33), metall, Vector3(0, 0.36, 0))
	Stil3D.teil(k, Stil3D.zylinder(0.352, 0.356, 0.085, 14), metall * 0.68, Vector3(0, 0.38, 0))
	_box(k, Vector3(0.075, 0.26, 0.05), metall * 1.1, Vector3(0, 0.26, 0.36))
	for seite: float in [-1.0, 1.0]:
		_box(k, Vector3(0.09, 0.27, 0.2), metall, Vector3(0.29 * seite, 0.2, 0.13), Vector3(0, 14.0 * seite, 0))
		Stil3D.teil(k, Stil3D.prisma(0.2, 0.13, 0.09), metall * 0.82, Vector3(0.29 * seite, 0.01, 0.13),
			Vector3(180, 90, 0))
		for w: float in [0.55, 1.15]:
			Stil3D.teil(k, Stil3D.kugel(0.026, -1, 6), beschlag, Vector3(sin(w) * 0.358 * seite, 0.38, cos(w) * 0.358),
				Vector3.ZERO, false)
		if r >= 3:  # Hörner
			_zacke(k, Vector3(0.3 * seite, 0.46, 0), Vector3(0.54 * seite, 0.6, 0), 0.075, _p("knochen"))
			_zacke(k, Vector3(0.52 * seite, 0.59, 0), Vector3(0.58 * seite, 0.83, 0), 0.045, _p("knochen"))
	_box(k, Vector3(0.5, 0.2, 0.06), metall * 0.82, Vector3(0, 0.24, -0.32), Vector3(-14, 0, 0))
	var kamm := _p("umhang") if (s["glanz"] as float) < 0.6 else _p("lila")
	for i in 5:
		var w := deg_to_rad(40.0 - i * 26.0)
		Stil3D.teil(k, Stil3D.prisma(0.13, 0.17 - absf(i - 2) * 0.02, 0.05), kamm,
			Vector3(0, 0.36 + cos(w) * 0.37, sin(w) * 0.37), Vector3(rad_to_deg(w), 0, 0), true,
			kamm * float(s["glanz"]) * 0.6)
	if r >= 2:
		Stil3D.teil(k, Stil3D.zylinder(0.362, 0.362, 0.022, 14), _p("gold"), Vector3(0, 0.428, 0), Vector3.ZERO, false)
	_stein(k, Vector3(0, 0.44, 0.355), 0.055, r, _p("gold"))
	_runen(k, Vector3(-0.2, 0.52, 0.27), Vector3(-0.08, 0.6, 0.26), r, 0.038)


## Handschuh: gegliederte Finger, Daumen, ausgestellte Stulpe, Knöchel;
## schwer = Metallplatten, leicht = Leder mit Naht.
static func _handschuh(n: Node3D, s: Dictionary, r: int, schwer: bool) -> void:
	var k := _gelenk(n, Vector3(0, -20, 0))
	var farbe: Color = (s["metall"] as Color) if schwer else (s["leder"] as Color) * 1.2
	var beschlag: Color = s["beschlag"]
	_box(k, Vector3(0.42, 0.38, 0.18), farbe, Vector3(0, 0.45, 0))
	for i in 4:
		var x := -0.156 + i * 0.104
		var l: float = [0.12, 0.15, 0.16, 0.11][i]
		_box(k, Vector3(0.088, l, 0.14), farbe, Vector3(x, 0.66 + l * 0.5, 0))
		_box(k, Vector3(0.08, 0.1, 0.13), farbe * 0.86, Vector3(x, 0.66 + l + 0.04, 0))
		if schwer:
			if r >= 3:
				_zacke(k, Vector3(x, 0.66, 0.08), Vector3(x, 0.7, 0.2), 0.035, s["kante"])
			else:
				Stil3D.teil(k, Stil3D.kugel(0.03, -1, 6), beschlag, Vector3(x, 0.645, 0.095), Vector3.ZERO, false)
	_box(k, Vector3(0.11, 0.2, 0.13), farbe, Vector3(0.27, 0.48, 0), Vector3(0, 0, -40))
	_box(k, Vector3(0.09, 0.11, 0.12), farbe * 0.86, Vector3(0.35, 0.6, 0), Vector3(0, 0, -30))
	Stil3D.teil(k, Stil3D.zylinder(0.28, 0.2, 0.24, 12), farbe * 0.82, Vector3(0, 0.15, 0))
	Stil3D.teil(k, Stil3D.zylinder(0.29, 0.29, 0.045, 12), beschlag, Vector3(0, 0.27, 0), Vector3.ZERO, false)
	if schwer:
		_box(k, Vector3(0.44, 0.06, 0.2), farbe * 0.68, Vector3(0, 0.62, 0), Vector3.ZERO, false)
		_schneide(k, s, Vector3(0.05, 0.3, 0.03), Vector3(0, 0.44, 0.095))
	else:
		_box(k, Vector3(0.3, 0.022, 0.012), farbe * 1.5, Vector3(0, 0.34, 0.093), Vector3.ZERO, false)
		_box(k, Vector3(0.42, 0.055, 0.19), farbe * 0.66, Vector3(0, 0.6, 0), Vector3.ZERO, false)
	if r >= 2:
		Stil3D.teil(k, Stil3D.zylinder(0.215, 0.215, 0.035, 12), _p("gold"), Vector3(0, 0.05, 0), Vector3.ZERO, false)
	_stein(k, Vector3(0, 0.46, 0.115), 0.068, r, _p("gold"))
	_runen(k, Vector3(-0.1, 0.13, 0.245), Vector3(0.1, 0.13, 0.245), r, 0.045)


## Stiefelpaar im Profil: Schaft, Fuß, Sohle, Riemen; schwer = Metall mit
## Kniebuckel, leicht = Leder mit Umschlag.
static func _stiefel(n: Node3D, s: Dictionary, r: int, schwer: bool) -> void:
	var paar := _gelenk(n, Vector3(0, -62, 0))
	var farbe: Color = (s["metall"] as Color) if schwer else (s["leder"] as Color) * 1.2
	var beschlag: Color = s["beschlag"]
	for nr in 2:
		var k := _gelenk(paar, Vector3.ZERO, Vector3(0.3, 0, -0.12) * nr)
		var f := farbe * (1.0 if nr == 0 else 0.84)
		_box(k, Vector3(0.26, 0.5, 0.27), f, Vector3(0, 0.42, 0))
		_box(k, Vector3(0.27, 0.18, 0.4), f, Vector3(0, 0.12, 0.12))
		Stil3D.teil(k, Stil3D.kugel(0.135, 0.18, 8), f, Vector3(0, 0.12, 0.3))
		_box(k, Vector3(0.29, 0.055, 0.57), (s["leder"] as Color) * 0.55, Vector3(0, 0.02, 0.1))
		for y: float in [0.29, 0.45]:
			_box(k, Vector3(0.28, 0.045, 0.29), (s["leder"] as Color) * 0.75, Vector3(0, y, 0), Vector3.ZERO, false)
			_box(k, Vector3(0.03, 0.065, 0.07), beschlag, Vector3(0.14, y, 0.05), Vector3.ZERO, false)
		if schwer:
			_box(k, Vector3(0.31, 0.07, 0.32), beschlag, Vector3(0, 0.66, 0), Vector3.ZERO, false)
			_box(k, Vector3(0.18, 0.18, 0.09), f * 1.1, Vector3(0, 0.66, 0.17), Vector3(0, 0, 45))
			_schneide(k, s, Vector3(0.04, 0.36, 0.02), Vector3(0, 0.36, 0.14))
		else:
			_box(k, Vector3(0.31, 0.14, 0.32), f * 0.75, Vector3(0, 0.66, 0))
		if r >= 2:
			_box(k, Vector3(0.315, 0.025, 0.325), _p("gold"), Vector3(0, 0.6, 0), Vector3.ZERO, false)
		if r >= 3:
			_zacke(k, Vector3(0, 0.68, 0.18), Vector3(0, 0.88, 0.34), 0.055, s["metall"])
			_zacke(k, Vector3(0, 0.16, -0.12), Vector3(0, 0.26, -0.33), 0.045, s["metall"])
		if nr == 0:
			_stein(k, Vector3(0.155, 0.6, 0.02), 0.055, r, _p("gold"))


## Ring mit Krallenfassung; die Seltenheit färbt und vergrößert den Stein.
static func _ring(n: Node3D, s: Dictionary, r: int) -> void:
	var metall: Color = s["beschlag"]
	Stil3D.teil(n, _ringmesh(0.24, 0.35), metall, Vector3(0, 0.35, 0), Vector3(70, 0, 0))
	Stil3D.teil(n, _ringmesh(0.31, 0.335), (s["metall"] as Color), Vector3(0, 0.35, 0.012), Vector3(70, 0, 0), false)
	Stil3D.teil(n, Stil3D.zylinder(0.12, 0.08, 0.1, 10), metall, Vector3(0, 0.68, 0.06), Vector3(-20, 0, 0))
	var stein := _p("daemon") if r == 0 else GegenstandLook.selten_farbe(r)
	var g := 0.12 + 0.012 * r
	Stil3D.teil(n, Stil3D.kugel(g, -1, 8), stein, Vector3(0, 0.77, 0.08), Vector3.ZERO, true,
		stein * (0.45 + 0.12 * r))
	for seite: float in [-1.0, 1.0]:
		_zacke(n, Vector3(0.11 * seite, 0.68, 0.08), Vector3(0.09 * seite, 0.86, 0.1), 0.03, metall)
		if r >= 3:
			_zacke(n, Vector3(0.2 * seite, 0.62, 0.05), Vector3(0.38 * seite, 0.8, 0.05), 0.045, metall)
	_runen(n, Vector3(-0.2, 0.19, 0.3), Vector3(0.2, 0.19, 0.3), r, 0.042)


## Amulett: Anhänger in Metallfassung mit Kette; ab Episch Strahlenkranz.
static func _amulett(n: Node3D, s: Dictionary, r: int) -> void:
	var metall: Color = s["beschlag"]
	var stein := _p("kristall") if r == 0 else GegenstandLook.selten_farbe(r)
	Stil3D.teil(n, Stil3D.zylinder(0.24, 0.24, 0.07, 16), metall, Vector3(0, 0.36, 0), Vector3(90, 0, 0))
	Stil3D.teil(n, Stil3D.kugel(0.155, -1, 10), stein, Vector3(0, 0.36, 0.07), Vector3.ZERO, true,
		stein * (0.45 + 0.1 * r))
	Stil3D.teil(n, Stil3D.prisma(0.14, 0.16, 0.06), metall, Vector3(0, 0.07, 0), Vector3(180, 0, 0))
	Stil3D.teil(n, _ringmesh(0.035, 0.07, 16, 6), metall, Vector3(0, 0.64, 0), Vector3(0, 90, 0))
	for i in 4:
		var w := TAU * i / 4.0 + TAU / 8.0
		var richtung := Vector3(sin(w), cos(w), 0)
		_zacke(n, Vector3(0, 0.36, 0) + richtung * 0.2, Vector3(0, 0.36, 0) + richtung * (0.3 + 0.03 * r), 0.042, metall)
	if r >= 2:
		Stil3D.teil(n, _ringmesh(0.17, 0.2, 20, 6), _p("gold"), Vector3(0, 0.36, 0.05), Vector3(90, 0, 0), false)
	if r >= 3:
		for seite: float in [-1.0, 1.0]:
			_zacke(n, Vector3(0.2 * seite, 0.36, 0), Vector3(0.42 * seite, 0.36, 0), 0.05, stein, stein * GegenstandLook.glut(r))
	for seite: float in [-1.0, 1.0]:
		for i in 4:
			var x: float = (0.09 + i * 0.085) * seite
			var y := 0.7 + pow(absf(x) / 0.36, 0.75) * 0.34
			Stil3D.teil(n, Stil3D.kugel(0.042, -1, 8), metall, Vector3(x, y, 0))
