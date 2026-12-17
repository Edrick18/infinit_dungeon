class_name HeldenTeile
extends RefCounted
## Bauteile nur für die Helden (STIL-3D.md 7h): ernstes Gesicht, Ausrüstung,
## die man sieht (Helm, Handschuhe, Stiefel, Amulett), Umhang und Kleinzeug.
## Oberkörper-Teile in kb.ob-Maßen (Rumpf y 0.33–0.63), Kopfteile um kz
## (Kopf r 0.21), Handteile im Arm-Glied um die Handmitte.

const HAUT_TON := 0.93  ## Heldenhaut: etwas wettergegerbt

## Werkstoff des gerade gebauten Stücks (GegenstandLook.farben); leer = die
## Grundfarben. Der Aufrufer setzt ihn und leert ihn danach wieder.
static var werkstoff: Dictionary = {}


static func _p(n: String) -> Color:
	return Stil3D.farbe(n)


## Gedeckte Fassung der gewählten Heldenfarbe: weniger bunt und etwas tiefer,
## dunkle Farben bleiben (sonst wird die Figur ein Klecks).
static func ton(farbe: Color) -> Color:
	var v := farbe.v if farbe.v < 0.45 else 0.45 + (farbe.v - 0.45) * 0.55
	return Color.from_hsv(farbe.h, farbe.s * 0.76, v)


static func haut() -> Color:
	return _p("haut") * Color(HAUT_TON, HAUT_TON * 0.97, HAUT_TON * 0.95)


static func stahl() -> Color:
	if werkstoff.is_empty():
		return _p("eisen") * 0.95
	return (werkstoff["metall"] as Color).lerp(_p("eisen"), 0.3).lightened(0.06)


static func leder() -> Color:
	return werkstoff.get("leder", _p("leder"))


static func beschlag() -> Color:
	return werkstoff.get("beschlag", _p("messing"))


# --- Glanz seltener Stücke -----------------------------------------------------

## Leuchtender Stein an der Lage t (ab Selten, mit der Seltenheit größer).
static func juwel(b: Bausatz, t: Transform3D, selten: int, groesse := 0.032) -> void:
	if selten < 2:
		return
	var farbe := GegenstandLook.selten_farbe(selten)
	var g := groesse * (1.0 + 0.2 * (selten - 2))
	for s: float in [1.0, -1.0]:
		b.teil_t(Stil3D.prisma(g * 1.3, g * 0.8, g), farbe,
			t * Transform3D(Basis.from_euler(Vector3(0 if s > 0.0 else PI, 0, 0)), Vector3(0, g * 0.4 * s, 0)), false,
			GegenstandLook.glut(selten))


## Leuchtende Runen von..bis in Maßen der Lage t (ab Episch, Legendär dichter).
static func runen(b: Bausatz, t: Transform3D, von: Vector3, bis: Vector3, selten: int, groesse := 0.022) -> void:
	if selten < 3:
		return
	var farbe := GegenstandLook.selten_farbe(selten)
	var n := 5 if selten >= 4 else 3
	for i in n:
		b.teil_t(Stil3D.box(groesse, groesse, 0.008), farbe,
			t * Transform3D(Basis.from_euler(Vector3(0, 0, PI / 4.0 if i % 2 == 0 else 0.0)), von.lerp(bis, float(i) / (n - 1))),
			false, GegenstandLook.glut(selten))


## Funkelstern neben legendären Stücken.
static func funke(b: Bausatz, t: Transform3D, pos: Vector3, selten: int, groesse := 0.04) -> void:
	if selten < 4:
		return
	var farbe := GegenstandLook.selten_farbe(selten).lightened(0.35)
	for mass: Vector3 in [Vector3(groesse * 0.2, groesse * 2.0, 0.006), Vector3(groesse * 2.0, groesse * 0.2, 0.006)]:
		b.teil_t(Stil3D.box(mass.x, mass.y, mass.z), farbe, t * Transform3D(Basis(), pos), false, 1.0)


# --- Gesicht ------------------------------------------------------------------

## Kantiger Kopf: schmaler Schädel und ein breiter, eckiger Unterkiefer, der
## unten als Kontur vorsteht.
static func kopf(b: Bausatz, kz: Vector3) -> void:
	var h := haut()
	b.teil_t(Stil3D.kugel(0.205), h, Transform3D(Basis.from_scale(Vector3(0.9, 1.0, 0.97)), kz + Vector3(0, 0.014, -0.006)))
	b.fasenbox(Vector3(0.296, 0.128, 0.236), 0.034, h, Transform3D(Basis(), kz + Vector3(0, -0.112, 0.062)))


## Kleine Augen unter schweren Brauen, langer Nasenrücken, harter Mund.
## art: 0 glatt, 1 Narbe, 2 Kriegsbemalung. tuch = Mund bedeckt, brauen =
## false unter einem Helmrand.
static func gesicht(b: Bausatz, kz: Vector3, winkel: float, art: int, haar: Color, tuch := false,
		brauen := true) -> void:
	var h := haut()
	for s: float in [-1.0, 1.0]:
		Gliederpuppe.auge(b, kz + Vector3(0.072 * s, 0.006, 0.175), 0.034,
			{"seite": s, "hoch": 0.62, "iris": _p("braun") * 0.35, "iris_r": 0.76})
		b.teil(Stil3D.box(0.08, 0.02, 0.034), h * 0.68, kz + Vector3(0.074 * s, 0.03, 0.194),
			Vector3(0, 0, 10.0 * s), false)
		if brauen:
			Gliederpuppe.braue(b, kz + Vector3(0.076 * s, 0.058, 0.2), 0.094, s, winkel + 3.0, haar * 0.5)
	if art == 1:  # Narbe über das linke Auge
		var narbe := h.lerp(_p("mund"), 0.45)
		b.teil(Stil3D.box(0.012, 0.06, 0.01), narbe, kz + Vector3(-0.088, 0.07, 0.2), Vector3(0, 0, -24), false)
		b.teil(Stil3D.box(0.012, 0.07, 0.01), narbe, kz + Vector3(-0.064, -0.045, 0.19), Vector3(0, 0, -24), false)
	elif art == 2:  # Kriegsbemalung
		for s: float in [-1.0, 1.0]:
			b.teil(Stil3D.box(0.08, 0.018, 0.01), _p("daemon_dunkel"), kz + Vector3(0.09 * s, -0.04, 0.186),
				Vector3(0, 24.0 * s, 12.0 * s), false)
	if tuch:
		return
	b.teil(Stil3D.prisma(0.046, 0.1, 0.05), h * 0.9, kz + Vector3(0, -0.03, 0.212), Vector3(-5, 0, 0), false)
	b.teil(Stil3D.box(0.086, 0.01, 0.012), h.lerp(_p("mund"), 0.55) * 0.66, kz + Vector3(0, -0.108, 0.182),
		Vector3.ZERO, false)


# --- Helme (sichtbar, wenn angelegt) --------------------------------------------

## Schwerer Helm: Kalotte, Stirnband in der Heldenfarbe, Nasen-, Wangen- und
## Nackenschutz, gezackter Kamm.
static func helm_schwer(b: Bausatz, kz: Vector3, farbe: Color) -> void:
	var eisen := stahl()
	var dom := Stil3D.kugel(0.238, 0.205, 10)
	dom.is_hemisphere = true
	b.teil(dom, eisen, kz + Vector3(0, 0.085, -0.012))
	b.teil(Stil3D.zylinder(0.244, 0.248, 0.046, 12), eisen * 0.72, kz + Vector3(0, 0.094, -0.012), Vector3.ZERO, false)
	b.teil(Stil3D.box(0.032, 0.13, 0.03), eisen * 1.15, kz + Vector3(0, 0.038, 0.228), Vector3(-6, 0, 0), false)
	for s: float in [-1.0, 1.0]:
		b.teil(Stil3D.box(0.045, 0.19, 0.12), eisen, kz + Vector3(0.212 * s, -0.038, 0.055), Vector3(0, 12.0 * s, 0))
		b.teil(Stil3D.prisma(0.12, 0.07, 0.042), eisen * 0.85, kz + Vector3(0.214 * s, -0.162, 0.06),
			Vector3(180, 90, 0))
		for z: float in [0.11, -0.04]:
			b.teil(Stil3D.box(0.022, 0.022, 0.022), _p("messing"), kz + Vector3(0.238 * s, 0.094, z), Vector3(0, 45, 0),
				false)
	b.teil(Stil3D.box(0.36, 0.13, 0.045), eisen * 0.85, kz + Vector3(0, -0.045, -0.212), Vector3(-14, 0, 0))
	for i in 5:
		var w := deg_to_rad(36.0 - i * 24.0)
		var dreh := Basis.from_euler(Vector3(w, 0, 0))
		b.teil_t(Stil3D.prisma(0.075, 0.1 - absf(i - 2) * 0.012, 0.03), farbe,
			Transform3D(dreh, kz + Vector3(0, 0.09, -0.012) + dreh * Vector3(0, 0.232, 0)))


## Leichter Helm: Lederkappe mit Band, Nieten und Ohrenklappen.
static func helm_leicht(b: Bausatz, kz: Vector3, farbe: Color) -> void:
	var leder := leder() * 0.8
	b.teil(ZweibeinerBau._halbkugel(0.232, 0.18), leder, kz + Vector3(0, 0.078, -0.016), Vector3(-6, 0, 0))
	b.teil(ZweibeinerBau._ring(0.203, 0.242, 18, 5), leder * 1.35, kz + Vector3(0, 0.096, -0.016), Vector3(-6, 0, 0),
		false)
	b.teil(Stil3D.box(0.04, 0.03, 0.42), farbe, kz + Vector3(0, 0.255, -0.03), Vector3(-6, 0, 0), false)
	for i in 3:
		var w := deg_to_rad((i - 1) * 34.0)
		b.teil(Stil3D.box(0.022, 0.022, 0.022), beschlag(), kz + Vector3(sin(w) * 0.24, 0.11, cos(w) * 0.24 - 0.016),
			Vector3(0, rad_to_deg(w), 45), false)
	for s: float in [-1.0, 1.0]:
		b.teil(Stil3D.box(0.042, 0.17, 0.11), leder, kz + Vector3(0.21 * s, -0.02, 0.01))
		b.teil(Stil3D.box(0.02, 0.1, 0.02), leder * 0.7, kz + Vector3(0.19 * s, -0.14, 0.05), Vector3(0, 0, -18.0 * s),
			false)


# --- Handschuhe, Stiefel, Amulett -----------------------------------------------

## Handschuh am Arm-Glied (hand = Handmitte). Die Handfarbe setzt der Aufrufer
## (handschuh_farbe).
static func handschuh(b: Bausatz, hand: Vector3, art: String) -> void:
	if art == "schwer":
		var eisen := stahl()
		b.teil(Stil3D.zylinder(0.076, 0.054, 0.1, 10), eisen, hand + Vector3(0, 0.085, 0))
		b.teil(Stil3D.zylinder(0.080, 0.080, 0.02, 10), beschlag(), hand + Vector3(0, 0.135, 0), Vector3.ZERO, false)
		for i in 3:
			b.teil(Stil3D.box(0.022, 0.022, 0.022), eisen * 1.35, hand + Vector3(-0.026 + i * 0.026, -0.004, 0.052),
				Vector3(45, 0, 0), false)
	elif art == "leicht":
		var leder := leder() * 0.8
		b.teil(Stil3D.zylinder(0.060, 0.056, 0.085, 10), leder, hand + Vector3(0, 0.075, 0))
		b.teil(Stil3D.zylinder(0.064, 0.064, 0.018, 10), leder * 1.4, hand + Vector3(0, 0.118, 0), Vector3.ZERO, false)


static func handschuh_farbe(art: String, sonst: Color) -> Color:
	match art:
		"schwer":
			return stahl()
		"leicht":
			return leder() * 0.88
	return sonst


## Stiefelteile auf den gebackenen Beinen: x = Beinabstand (0 = Robe, dann
## schauen nur die Spitzen unter dem Saum hervor).
static func stiefel(b: Bausatz, x: float, art: String) -> void:
	if art == "":
		return
	var schwer := art == "schwer"
	var farbe := stahl() * 0.85 if schwer else leder() * 0.7
	for s: float in [-1.0, 1.0]:
		if x <= 0.0:
			b.fasenbox(Vector3(0.088, 0.055, 0.12), 0.018, farbe, Transform3D(Basis(), Vector3(0.09 * s, 0.03, 0.3)))
			continue
		if schwer:
			b.teil(Stil3D.zylinder(0.077, 0.084, 0.24, 10), farbe, Vector3(x * s, 0.2, 0.006))
			b.teil(Stil3D.box(0.085, 0.085, 0.06), farbe * 1.3, Vector3(x * s, 0.33, 0.058), Vector3(0, 0, 45))
			b.teil(Stil3D.box(0.02, 0.2, 0.02), beschlag(), Vector3(x * s, 0.195, 0.09), Vector3.ZERO, false)
			b.teil(Stil3D.box(0.13, 0.05, 0.08), farbe * 1.15, Vector3(x * s, 0.075, 0.1), Vector3.ZERO, false)
		else:
			b.teil(Stil3D.zylinder(0.092, 0.074, 0.075, 10), farbe * 1.25, Vector3(x * s, 0.265, 0.004))
			b.teil(Stil3D.zylinder(0.08, 0.08, 0.022, 10), farbe * 0.7, Vector3(x * s, 0.13, 0.006), Vector3.ZERO, false)
			b.teil(Stil3D.box(0.028, 0.028, 0.012), beschlag(), Vector3(x * s, 0.13, 0.088), Vector3.ZERO, false)


## Amulett vor der Brust (z = Vorderkante der Kleidung).
static func amulett(ob: Bausatz, z: float, selten := 0) -> void:
	var gold: Color = werkstoff.get("beschlag", _p("gold"))
	for s: float in [-1.0, 1.0]:
		ob.teil(Stil3D.box(0.014, 0.125, 0.01), gold, Vector3(0.042 * s, 0.578, z), Vector3(0, 0, 36.0 * s), false)
	ob.teil(Stil3D.box(0.046, 0.046, 0.018), gold, Vector3(0, 0.522, z + 0.004), Vector3(0, 0, 45), false)
	ob.teil(Stil3D.prisma(0.034, 0.05, 0.022), _p("kristall") if selten < 2 else GegenstandLook.selten_farbe(selten),
		Vector3(0, 0.515, z + 0.014), Vector3(180, 0, 0), false, 0.7)
	juwel(ob, Transform3D(Basis(), Vector3(0, 0.522, z + 0.024)), selten, 0.018)
	funke(ob, Transform3D(), Vector3(0.09, 0.56, z + 0.03), selten, 0.028)


# --- Umhang und Kleinzeug --------------------------------------------------------

## Umhang mit ausgefranstem Saum (z = Rückenkante, laenge ab den Schultern).
static func umhang(ob: Bausatz, farbe: Color, breite: float, laenge: float, z: float) -> void:
	var mitte := 0.63 - laenge * 0.5
	var t := Transform3D(Basis.from_euler(Vector3(deg_to_rad(11.0), 0, 0)), Vector3(0, mitte, z - 0.012))
	ob.teil_t(Stil3D.box(breite, laenge, 0.028), farbe, t)
	for s: float in [-1.0, 1.0]:  # Falten
		ob.teil_t(Stil3D.box(0.035, laenge * 0.94, 0.028), farbe * 0.72,
			t * Transform3D(Basis(), Vector3(breite * 0.24 * s, -0.01, -0.012)), false)
	var zipfel := [0.13, 0.07, 0.11, 0.06, 0.12]
	for i in 5:
		var l: float = zipfel[i]
		ob.teil_t(Stil3D.prisma(breite * 0.2, l, 0.024), farbe,
			t * Transform3D(Basis.from_euler(Vector3(0, 0, PI)), Vector3(breite * (-0.4 + i * 0.2), -laenge * 0.5 - l * 0.5, 0)))
	for s: float in [-1.0, 1.0]:  # Schließen an den Schultern
		ob.teil(Stil3D.box(0.05, 0.05, 0.04), _p("messing"), Vector3(0.15 * s, 0.625, -z * 0.72), Vector3(0, 0, 45), false)


## Gürtelzeug: Tasche, Fläschchen, Riemenende (z = Vorderkante des Gürtels).
static func guertelzeug(ob: Bausatz, z: float, seite := 1.0) -> void:
	var leder := _p("leder") * 0.72
	ob.teil(Stil3D.box(0.085, 0.085, 0.055), leder, Vector3(0.14 * seite, 0.295, z - 0.05), Vector3(0, 28.0 * seite, 0))
	ob.teil(Stil3D.box(0.09, 0.028, 0.062), leder * 1.3, Vector3(0.14 * seite, 0.338, z - 0.048),
		Vector3(0, 28.0 * seite, 0), false)
	ob.teil(Stil3D.zylinder(0.024, 0.032, 0.075, 8), _p("daemon_dunkel"), Vector3(-0.13 * seite, 0.285, z - 0.03),
		Vector3(0, 0, -12.0 * seite), false, 0.15)
	ob.teil(Stil3D.box(0.02, 0.022, 0.02), _p("holz_hell"), Vector3(-0.122 * seite, 0.332, z - 0.03), Vector3.ZERO, false)


## Kantige Schulterplatte in zwei Lagen mit Messingkante und Dorn (s = Seite,
## x = Schulterabstand).
static func schulter(ob: Bausatz, s: float, x: float, farbe: Color, dorn := true, r := 0.12) -> void:
	var lage := func(pos: Vector3, grad: float) -> Transform3D:
		return Transform3D(Basis.from_euler(Vector3(0, 0, deg_to_rad(grad * s))), Vector3(pos.x * s, pos.y, pos.z))
	ob.fasenbox(Vector3(r * 1.7, r * 0.82, r * 1.8), r * 0.24, farbe, lage.call(Vector3(x, 0.638, 0), -16.0))
	ob.fasenbox(Vector3(r * 1.36, r * 0.52, r * 1.52), r * 0.18, farbe * 0.76, lage.call(Vector3(x + 0.022, 0.688, 0), -26.0))
	ob.teil_t(Stil3D.box(r * 1.76, 0.02, r * 1.86), _p("messing"), lage.call(Vector3(x + 0.012, 0.6, 0), -16.0), false)
	if dorn:
		ZweibeinerBau._dorn(ob, Vector3((x + 0.04) * s, 0.71, 0), Vector3((x + 0.14) * s, 0.84, -0.01), 0.032,
			farbe * 1.3)


## Kreuzriemen über der Brust mit Schnalle.
static func riemen(ob: Bausatz, z: float, seite := 1.0) -> void:
	var leder := _p("leder") * 0.65
	ob.teil(Stil3D.box(0.042, 0.4, 0.022), leder, Vector3(0, 0.48, z), Vector3(-5, 0, 34.0 * seite), false)
	ob.teil(Stil3D.box(0.052, 0.052, 0.024), _p("messing"), Vector3(0, 0.48, z + 0.012), Vector3(0, 0, 34.0 * seite), false)
