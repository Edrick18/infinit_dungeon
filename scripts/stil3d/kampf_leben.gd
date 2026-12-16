class_name KampfLeben
extends RefCounted
## Leben der Figuren auf der Kampfbühne: Auftritt zu Kampfbeginn, Hüpfen im
## Stand und Blinzeln. Die Zustände liegen im Eintrag der Figur
## (KampfBuehne3D._eintraege).

const AUFTRITT_DAUER := 0.55
## Abstand zwischen den Auftritten zweier Gegner (Sekunden).
const AUFTRITT_VERSATZ := 0.14
const AUFTRITT_HOEHE := 2.8  ## Fallhöhe (× Figurgröße)
const HUEPF_DAUER := 0.4
const HUEPF_HOEHE := 0.24
const LANDE_DAUER := 0.22
## Atmen der Lebenden (Streckung in der Höhe) und leichtes Wiegen der Gegner.
const ATEM_HUB := 0.045
const ATEM_HUB_HELD := 0.018
const WIEGEN := 0.035
const BLINZEL_DAUER := 0.13

## Auftritt und Hüpfen. Tests, die die ruhende Bühne messen, schalten es ab.
static var bewegt := true


## Neuer Eintrag: `nummer` staffelt die Auftritte.
static func anlegen(e: Dictionary, nummer: int, held: bool) -> void:
	e["held"] = held
	e["auftritt"] = 0.0 if held else -AUFTRITT_VERSATZ * mini(nummer, 7)
	if not bewegt:
		e["auftritt"] = AUFTRITT_DAUER + LANDE_DAUER
	e["huepf_in"] = randf_range(0.6, 2.4)
	e["huepf_t"] = -1.0
	e["blink_in"] = randf_range(0.8, 4.0)
	e["lider"] = null


## Auftritt: x = Höhe (× Figurgröße), y = Größenfaktor (0 = noch nicht da),
## z = Stauchung beim Aufsetzen. Helden kommen ohne Fall (x = Anlauf nach vorn).
static func auftritt(e: Dictionary, delta: float) -> Vector3:
	var t := float(e["auftritt"])
	if t >= AUFTRITT_DAUER + LANDE_DAUER:
		return Vector3(0, 1, 0)
	t += delta
	e["auftritt"] = t
	if t < 0.0:
		return Vector3.ZERO
	var k := clampf(t / AUFTRITT_DAUER, 0.0, 1.0)
	if e["held"]:
		return Vector3((1.0 - k) * (1.0 - k), 1, 0)
	if k < 1.0:
		return Vector3(AUFTRITT_HOEHE * (1.0 - k * k), minf(1.0, 0.35 + k * 1.3), 0)
	var l := clampf((t - AUFTRITT_DAUER) / LANDE_DAUER, 0.0, 1.0)
	return Vector3(0, 1, sin(l * PI) * 0.26)


## Kleiner Sprung im Stand (x = Höhe × Figurgröße, y = Stauchung). `darf` =
## lebt, steht am Boden und ist gerade nicht in einer Aktion.
static func huepfen(e: Dictionary, delta: float, darf: bool) -> Vector2:
	var t := float(e["huepf_t"])
	if t < 0.0:
		if not darf or not bewegt:
			return Vector2.ZERO
		e["huepf_in"] = float(e["huepf_in"]) - delta
		if float(e["huepf_in"]) > 0.0:
			return Vector2.ZERO
		e["huepf_in"] = randf_range(1.2, 3.2)
		t = 0.0
	t += delta
	if t >= HUEPF_DAUER + LANDE_DAUER or not darf:
		e["huepf_t"] = -1.0
		return Vector2.ZERO
	e["huepf_t"] = t
	if t < HUEPF_DAUER:
		return Vector2(sin(PI * t / HUEPF_DAUER) * HUEPF_HOEHE, 0)
	return Vector2(0, sin(PI * (t - HUEPF_DAUER) / LANDE_DAUER) * 0.1)


## Atmen und Wiegen im Stand: x = Streckung in der Höhe (±), y = Neigung zur
## Seite (rad). Jede Figur in ihrem eigenen Takt (`versatz`).
static func atem(e: Dictionary, zeit: float, versatz: float) -> Vector2:
	if not bewegt:
		return Vector2.ZERO
	var hub := ATEM_HUB_HELD if e["held"] else ATEM_HUB
	var wiegen := 0.0 if e["held"] else sin(zeit * 1.4 + versatz * 1.7) * WIEGEN
	return Vector2(sin(zeit * 2.7 + versatz) * hub, wiegen)


## Lider für die Augen der Figur (Meta "augen", Gliederpuppe): kurz sichtbar
## beim Blinzeln, bei Gefallenen dauerhaft geschlossen. Hohle Augen (Schädel,
## Konstrukte) haben keine Lider.
static func blinzeln(e: Dictionary, figur: Node3D, delta: float, zu: bool) -> void:
	e["blink_in"] = float(e["blink_in"]) - delta
	var offen := float(e["blink_in"]) > 0.0
	if float(e["blink_in"]) < -BLINZEL_DAUER:
		e["blink_in"] = randf_range(2.0, 5.5)
		offen = true
	var schliessen := zu or not offen
	if e["lider"] == null:
		if not schliessen:
			return
		e["lider"] = _lider_bauen(figur)
	for lid: Node3D in e["lider"]:
		if is_instance_valid(lid):
			lid.visible = schliessen


## Je Auge eine Kuppel in der Farbe der Umgebung mit dunklem Lidstrich.
static func _lider_bauen(figur: Node3D) -> Array[Node3D]:
	var lider: Array[Node3D] = []
	for auge: Array in figur.get_meta(&"augen", []):
		var eltern: Node3D = auge[0]
		if not is_instance_valid(eltern) or auge[4]:
			continue
		var r: float = auge[2]
		var blick: Vector3 = auge[3]
		var farbe := farbe_um(eltern, auge[1], r, blick)
		var b := Bausatz.new()
		b.teil(Stil3D.kugel(r * 1.22, r * 2.44 * 1.1, 10), farbe, Vector3.ZERO, Vector3.ZERO, false)
		b.teil(Stil3D.box(r * 1.7, r * 0.22, r * 0.2), Stil3D.farbe("schwarz"), blick * r * 1.22,
			Vector3.ZERO, false)
		var lid := Node3D.new()
		lid.position = auge[1]
		Bausatz.figur_meshes(lid, b.mesh(), null, false)
		eltern.add_child(lid)
		for teil in lid.get_children():
			(teil as GeometryInstance3D).layers = KampfHalle.FIGUR_EBENE
		lider.append(lid)
	return lider


static var _lidfarben: Dictionary = {}


## Farbe der Fläche neben einem Auge: von vorn auf acht Stellen ringsum
## gepeilt, die häufigste getroffene Farbe gewinnt. Je Mesh und Auge einmal.
static func farbe_um(eltern: Node3D, pos: Vector3, r: float, blick: Vector3) -> Color:
	var mesh: ArrayMesh = null
	for kind in eltern.get_children():
		if kind is MeshInstance3D:
			mesh = (kind as MeshInstance3D).mesh as ArrayMesh
			break  # der erste ist der Körper, danach die Kontur-Hülle
	if mesh == null:
		return Stil3D.farbe("schatten")
	var schluessel := [mesh.get_rid(), pos]
	if _lidfarben.has(schluessel):
		return _lidfarben[schluessel]
	var daten := mesh.surface_get_arrays(0)
	var ecken: PackedVector3Array = daten[Mesh.ARRAY_VERTEX]
	var farben: PackedColorArray = daten[Mesh.ARRAY_COLOR]
	var indizes: PackedInt32Array = daten[Mesh.ARRAY_INDEX]
	var nah: Array[int] = []  # Dreiecke in Augennähe
	for t in range(0, indizes.size(), 3):
		if ecken[indizes[t]].distance_squared_to(pos) < r * r * 100.0:
			nah.append(t)
	var quer := Vector3.UP.cross(blick).normalized()
	var hoch := blick.cross(quer).normalized()
	var zaehler := {}
	var beste: Color = Stil3D.farbe("schatten")
	var meiste := 0
	for k in 8:
		var w := TAU * k / 8.0
		var start := pos + (quer * cos(w) + hoch * sin(w)) * r * 1.7 + blick * r * 6.0
		var weite := INF
		var treffer := -1
		for t in nah:
			var punkt: Variant = Geometry3D.ray_intersects_triangle(start, -blick, ecken[indizes[t]],
				ecken[indizes[t + 1]], ecken[indizes[t + 2]])
			if punkt != null and start.distance_squared_to(punkt) < weite:
				weite = start.distance_squared_to(punkt)
				treffer = t
		if treffer < 0:
			continue
		var f := farben[indizes[treffer]]
		f.a = 1.0
		if f.get_luminance() > 0.93 or f.get_luminance() < 0.08:
			continue
		var farbwert := f.to_rgba32()
		zaehler[farbwert] = int(zaehler.get(farbwert, 0)) + 1
		if zaehler[farbwert] > meiste:
			meiste = zaehler[farbwert]
			beste = f
	_lidfarben[schluessel] = beste
	return beste


## Hauptfarbe einer Figur (für die Brocken beim Zerplatzen).
static func hauptfarbe(figur: Node3D) -> Color:
	var zaehler := {}
	var beste: Color = Stil3D.farbe("stein_hell")
	var meiste := 0
	for mi: MeshInstance3D in figur.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh as ArrayMesh
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var farben: Variant = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		if not farben is PackedColorArray:
			continue
		for i in range(0, (farben as PackedColorArray).size(), 7):
			var f: Color = farben[i]
			f.a = 1.0
			if f.get_luminance() < 0.12 or f.get_luminance() > 0.92:
				continue
			var k := f.to_rgba32()
			zaehler[k] = int(zaehler.get(k, 0)) + 1
			if zaehler[k] > meiste:
				meiste = zaehler[k]
				beste = f
	return beste
