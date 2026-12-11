class_name TiefeKulisse
extends Node3D
## Tiefe unter dem Dungeon: Felsunterseiten der Insel, schwebende Brocken mit
## Biom-Bewuchs in zwei Lagen und ein Dunstschleier dazwischen. Reine Optik —
## alles liegt unter dem Boden, die Lage folgt dem Zell-Hash (kein Zufall der
## Spiellogik).

## Unterkante der Wandsockel: dort setzt der Fels an.
const KANTE := -0.15
const FELS_VARIANTEN := 3
## Höchstens ein Brocken je BLOCK×BLOCK Felder, RAND Felder über die Karte hinaus.
const BLOCK := 4
const RAND := 14
## Lagen: Höhe der Oberseite, Mitlauf mit der Kamera (0 = fest, wirkt je
## größer desto ferner), Helligkeit, Anteil belegter Blöcke, Abstand zur Insel.
const LAGEN := [
	{"hoehe": -1.6, "mitlauf": 0.08, "hell": 0.8, "anteil": 55, "abstand": 1},
	{"hoehe": -2.9, "mitlauf": 0.3, "hell": 0.65, "anteil": 45, "abstand": 0},
]
const DUNST_HOEHE := -1.25
## Adern im Fels leuchten in der Fugenfarbe (je Biom unterschiedlich stark).
const ADERN := {
	Enums.Biome.FOREST: 0.12, Enums.Biome.CAVE: 0.7, Enums.Biome.RUINS: 0.12,
	Enums.Biome.CRYPT: 0.55, Enums.Biome.INFERNAL: 1.0,
}
## Widerschein von unten (Glut, Kristalle, Irrlicht) auf den Felsflanken.
const SCHEIN := {
	Enums.Biome.CAVE: 0.1, Enums.Biome.CRYPT: 0.08, Enums.Biome.INFERNAL: 0.3,
}

const FELS_CODE := """
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec4 tief : source_color = vec4(0.03, 0.03, 0.09, 1.0);
uniform vec4 ader : source_color = vec4(1.0, 0.5, 0.2, 1.0);
uniform float ader_staerke = 0.0;
uniform float schein = 0.0;
uniform float oben = -0.15;
uniform float weite = 3.0;
varying vec3 wpos;
varying vec3 wnormal;
""" + WeltMaterial.RAUSCHEN + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnormal);
	// Festes Licht: Ostflächen hell, Südflächen halb, Rest im Schatten.
	float licht = 0.42 + 0.7 * max(dot(n, normalize(vec3(0.9, 0.55, 0.35))), 0.0);
	vec2 f = vec2(wpos.x + wpos.z * 0.7, wpos.y);
	float korn = 0.82 + 0.36 * vnoise(f * 2.6);
	// Gesteinsschichten: waagrechte Bänder.
	float schicht = 0.9 + 0.1 * step(0.5, fract(wpos.y * 2.4 + vnoise(f * 0.8) * 0.8));
	vec3 c = COLOR.rgb * licht * korn * schicht;
	float t = smoothstep(0.0, 1.0, clamp((oben - wpos.y) / weite, 0.0, 1.0));
	c = mix(c, tief.rgb, t * 0.82);
	c += ader.rgb * schein * t * (0.35 + 0.65 * max(-n.y, 0.0));
	float riss = smoothstep(0.035, 0.0, abs(vnoise(f * 1.7 + 7.3) - 0.5));
	riss *= step(0.62, vnoise(f * 0.55 + 3.1)) * ader_staerke * (1.0 - t * 0.6);
	c += ader.rgb * riss * (0.75 + 0.25 * sin(TIME * 1.3 + wpos.x));
	// Leuchtteile des Biom-Bewuchses (Kristalle, Glut) tragen Alpha < 1.
	c += COLOR.rgb * (1.0 - COLOR.a) * 0.7;
	ALBEDO = c;
}
"""

const DUNST_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 farbe : source_color = vec4(0.22, 0.2, 0.5, 1.0);
uniform float deckkraft = 0.5;
uniform vec2 kamera = vec2(0.0);
varying vec3 wpos;
""" + WeltMaterial.RAUSCHEN + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (wpos.xz - kamera * 0.12) * 0.22;
	float a = fbm3(p + vec2(TIME * 0.03, TIME * 0.012));
	float b = fbm3(p * 2.1 - vec2(TIME * 0.022, 0.0) + a);
	ALBEDO = farbe.rgb * (0.85 + 0.5 * b);
	ALPHA = smoothstep(0.46, 0.82, a * 0.6 + b * 0.4) * deckkraft;
}
"""

static var _shader_fels: Shader
static var _shader_dunst: Shader

var _lagen: Array[Node3D] = []
var _dunst_mat: ShaderMaterial
var _start := Vector3.ZERO


static func ist_gebaut(map: DungeonMap, c: Vector2i) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if map.is_floor(c + Vector2i(dx, dy)):
				return true
	return false


func aufbauen(map: DungeonMap, stil: Dictionary, start: Vector3) -> void:
	_start = start
	var fels: Array[ArrayMesh] = []  ## Randzapfen: oben genau ein Feld
	var brocken: Array[ArrayMesh] = []
	var deckel: Array[ArrayMesh] = []  ## Deckplatte im Umriss ihres Brockens
	for i in FELS_VARIANTEN:
		fels.append(_fels_mesh(i, _umriss(i, 0.0)))
		var umriss := _umriss(i + 11, 0.42)
		brocken.append(_fels_mesh(i + 11, umriss))
		deckel.append(_platte_mesh(umriss))
	var mat := _fels_material(stil)
	_kiele_bauen(map, stil, fels, mat)
	for nr in LAGEN.size():
		var lage := Node3D.new()
		add_child(lage)
		_lagen.append(lage)
		_brocken_bauen(lage, nr, map, stil, brocken, deckel, mat)
	_dunst_bauen(map, stil)


## Jedes Bild: die Brocken-Lagen laufen ein Stück mit dem Blickpunkt mit.
func nachfuehren(blick: Vector3) -> void:
	for i in _lagen.size():
		var weg: Vector3 = (blick - _start) * float(LAGEN[i]["mitlauf"])
		_lagen[i].position = Vector3(weg.x, 0.0, weg.z)
	_dunst_mat.set_shader_parameter("kamera", Vector2(blick.x, blick.z))


func _fels_material(stil: Dictionary) -> ShaderMaterial:
	if _shader_fels == null:
		_shader_fels = Shader.new()
		_shader_fels.code = FELS_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _shader_fels
	# Der Fels versinkt im Nebelton, nicht im Schwarz: die Umrisse bleiben lesbar.
	mat.set_shader_parameter("tief", (stil["tief"] as Color).lerp(stil["nebel"], 0.45))
	mat.set_shader_parameter("ader", stil["fuge"])
	mat.set_shader_parameter("ader_staerke", float(ADERN.get(int(stil.get("biom", 0)), 0.2)))
	mat.set_shader_parameter("schein", float(SCHEIN.get(int(stil.get("biom", 0)), 0.0)))
	mat.set_shader_parameter("oben", KANTE)
	mat.set_shader_parameter("weite", 5.0)
	return mat


## Fels unter jeder Randzelle: die sichtbaren Flanken der Insel.
func _kiele_bauen(map: DungeonMap, stil: Dictionary, fels: Array[ArrayMesh], mat: Material) -> void:
	var lagen: Array = []
	for i in fels.size():
		lagen.append([])
	var grund: Color = stil["wand"]
	for y in map.height:
		for x in map.width:
			var c := Vector2i(x, y)
			if not ist_gebaut(map, c):
				continue
			var frei := 0
			for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1)]:
				if not ist_gebaut(map, c + d):
					frei += 1
			if frei == 0:
				continue
			var h := absi(hash(c * 17 + Vector2i(5, 11)))
			var laenge := 0.7 + float(h % 100) * 0.011 + 0.2 * float(frei)
			if h % 9 == 0:
				laenge += 1.1
			var dreh := Basis(Vector3.UP, float(h / 100 % 4) * PI * 0.5)
			var t := Transform3D(dreh.scaled(Vector3(1.0, laenge, 1.0)), Vector3(x + 0.5, KANTE, y + 0.5))
			lagen[h / 7 % fels.size()].append([t, grund * (0.95 + float(h / 13 % 7) * 0.06)])
	for i in fels.size():
		_stapel(self, fels[i], mat, lagen[i])


## Schwebende Brocken: Fels, Deckplatte und darauf die Wandkronen des Bioms.
func _brocken_bauen(lage: Node3D, nr: int, map: DungeonMap, stil: Dictionary,
		fels: Array[ArrayMesh], deckel: Array[ArrayMesh], mat: Material) -> void:
	var daten: Dictionary = LAGEN[nr]
	var hell := float(daten["hell"])
	var arten: Array = (stil.get("kulisse", {}) as Dictionary).get("kronen", [])
	var unten: Array = []
	for i in fels.size():
		unten.append([])
	var platten: Array = []
	for i in fels.size():
		platten.append([])
	var bewuchs := {}  ## Art » Array[[Transform3D, Farbe]]
	var oben: Color = stil["moos"] if float(stil.get("moos_deckel", 0.0)) > 0.3 else stil["deckel"]
	var gy := -RAND
	while gy < map.height + RAND:
		var gx := -RAND
		while gx < map.width + RAND:
			var h := absi(hash(Vector3i(gx, gy, nr * 31 + 7)))
			var feld := Vector2i(gx + h / 100 % BLOCK, gy + h / 1000 % BLOCK)
			gx += BLOCK
			if h % 100 >= int(daten["anteil"]):
				continue
			var breite := 0.9 + float(h / 7 % 100) * 0.017
			if not _frei(map, feld, int(daten["abstand"]), breite):
				continue
			var y := float(daten["hoehe"]) - float(h / 11 % 100) * 0.008
			var ort := Vector3(feld.x + 0.5, y, feld.y + 0.5)
			var dreh := Basis(Vector3.UP, float(h % 628) * 0.01)
			var tiefe := 0.8 + float(h / 17 % 100) * 0.012
			unten[h % fels.size()].append([Transform3D(dreh.scaled(Vector3(breite, tiefe, breite)), ort),
				(stil["wand"] as Color) * hell])
			platten[h % fels.size()].append([Transform3D(dreh.scaled(Vector3(breite, 1.0, breite)), ort),
				oben * hell])
			if arten.is_empty():
				continue
			var stueck := 1 + int(breite > 1.5) + int(breite > 2.1)
			for k in stueck:
				var hk := absi(hash(Vector3i(h % 100003, k, 3)))
				var art: String = arten[hk % arten.size()]
				var weg := Vector3(float(hk / 7 % 100) * 0.01 - 0.5, 0.0, float(hk / 701 % 100) * 0.01 - 0.5)
				if not bewuchs.has(art):
					bewuchs[art] = []
				var s := 0.95 + float(hk / 13 % 7) * 0.12
				bewuchs[art].append([Transform3D(Basis(Vector3.UP, float(hk % 628) * 0.01).scaled(Vector3.ONE * s),
					ort + weg * breite * 0.5 + Vector3(0, 0.12, 0)), Color(hell, hell, hell)])
		gy += BLOCK
	for i in fels.size():
		_stapel(lage, fels[i], mat, unten[i])
		_stapel(lage, deckel[i], mat, platten[i])
	for art in bewuchs:
		_stapel(lage, BiomKulisse.krone(art, stil).mesh(), mat, bewuchs[art])


## Liegt der Brocken mit `abstand` Feldern Luft neben der Insel? (0 = egal,
## die ferne Lage darf auch darunter liegen.)
func _frei(map: DungeonMap, feld: Vector2i, abstand: int, breite: float) -> bool:
	if abstand <= 0:
		return true
	var r := abstand + int(ceil(breite * 0.5))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if map.is_floor(feld + Vector2i(dx, dy)):
				return false
	return true


func _stapel(eltern: Node3D, mesh: Mesh, mat: Material, eintraege: Array) -> void:
	if eintraege.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = eintraege.size()
	for i in eintraege.size():
		mm.set_instance_transform(i, eintraege[i][0])
		var farbe: Color = eintraege[i][1]
		farbe.a = 1.0
		mm.set_instance_color(i, farbe)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	eltern.add_child(mmi)


func _dunst_bauen(map: DungeonMap, stil: Dictionary) -> void:
	if _shader_dunst == null:
		_shader_dunst = Shader.new()
		_shader_dunst.code = DUNST_CODE
	_dunst_mat = ShaderMaterial.new()
	_dunst_mat.shader = _shader_dunst
	_dunst_mat.set_shader_parameter("farbe", (stil["nebel"] as Color).lerp(stil["fuge"], 0.18))
	var ebene := PlaneMesh.new()
	ebene.size = Vector2(map.width + RAND * 4, map.height + RAND * 4)
	var mi := MeshInstance3D.new()
	mi.mesh = ebene
	mi.material_override = _dunst_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(map.width * 0.5, DUNST_HOEHE, map.height * 0.5)
	add_child(mi)


## Acht Punkte um das Feld (1×1); zackig > 0 zieht sie unterschiedlich weit
## nach innen oder außen.
static func _umriss(nr: int, zackig: float) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5501 + nr
	var rand: Array[Vector3] = []
	for p in [Vector2(-0.5, -0.5), Vector2(0.0, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.0),
			Vector2(0.5, 0.5), Vector2(0.0, 0.5), Vector2(-0.5, 0.5), Vector2(-0.5, 0.0)]:
		var r := rng.randf_range(1.0 - zackig, 1.0 + zackig * 0.4) if zackig > 0.0 else 1.0
		rand.append(Vector3(p.x * r, 0.0, p.y * r))
	return rand


## Felszapfen: oben der Umriss, darunter ein gezackter Ring und eine Spitze bei
## y = -1. Flache Facetten.
static func _fels_mesh(nr: int, rand: Array[Vector3]) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9173 + nr
	var mitte: Array[Vector3] = []
	for ecke in rand:
		var r := rng.randf_range(0.55, 1.0)
		mitte.append(Vector3(ecke.x * r, -rng.randf_range(0.25, 0.62), ecke.z * r))
	var spitze := Vector3(rng.randf_range(-0.18, 0.18), -1.0, rng.randf_range(-0.18, 0.18))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rand.size():
		var j := (i + 1) % rand.size()
		_dreieck(st, rand[i], rand[j], mitte[j])
		_dreieck(st, rand[i], mitte[j], mitte[i])
		_dreieck(st, mitte[i], mitte[j], spitze)
		_dreieck(st, Vector3.ZERO, rand[j], rand[i])
	return st.commit()


## Flache Deckplatte (0.12 hoch) im selben Umriss.
static func _platte_mesh(rand: Array[Vector3]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hoch := Vector3(0, 0.12, 0)
	for i in rand.size():
		var j := (i + 1) % rand.size()
		_dreieck(st, hoch, rand[i] + hoch, rand[j] + hoch)
		_dreieck(st, rand[i], rand[j], rand[j] + hoch)
		_dreieck(st, rand[i], rand[j] + hoch, rand[i] + hoch)
	return st.commit()


## Ein Dreieck mit flacher Normale nach außen (weg von der Zapfenmitte).
static func _dreieck(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.dot((a + b + c) / 3.0 - Vector3(0, -0.35, 0)) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	# Godot: Vorderseite im Uhrzeigersinn » Reihenfolge a, c, b.
	for v in [a, c, b]:
		st.set_normal(n)
		st.add_vertex(v)
