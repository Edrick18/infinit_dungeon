class_name BossBau
extends RefCounted
## Figuren der großen Bosse (STIL-3D.md 7n): verbindet die Baupläne
## scripts/stil3d/bosse/<gestalt>.gd mit Gliederpuppe, FigurenBau und
## Kampfbühne. Ein Bauplan hat GROESSE, ANIM (Profil aus Gliederpuppe.PROFILE)
## oder ein eigenes PROFIL (heißt dann "boss_<gestalt>"), wahlweise POSEN
## (Format von Gliederpuppe.POSEN je Profil) und bauen(pu, k). Fehlt der
## Bauplan, steht die Figur des Grundtyps da.

const ORDNER := "res://scripts/stil3d/bosse/%s.gd"
## Combatant.boss_figur: die zehn Bosse (GrosseBosse.REIHE) und ihre
## Nebengestalten.
const ARTEN: Array[StringName] = [&"ahnin", &"koenig", &"schmied", &"wurm", &"glocke", &"wurzel", &"zwillinge",
	&"hirsch", &"weberin", &"torwaechter", &"diener", &"zwilling_frost", &"kokon", &"schildarm", &"schlagarm"]
## Nebengestalt » Boss, dessen Leitfarbe sie trägt.
const GEHOERT := {&"diener": &"koenig", &"zwilling_frost": &"zwillinge", &"kokon": &"weberin",
	&"schildarm": &"torwaechter", &"schlagarm": &"torwaechter"}
## Eigene Leitfarbe (PAL) statt der des Bosses.
const EIGENE_FARBE := {&"zwilling_frost": "hoehle_funke"}
## Gestalt ohne eigenes PROFIL » Gestalt, deren PROFIL sie seitenverkehrt
## spielt (deren POSEN unverändert).
const GESPIEGELT := {&"zwilling_frost": &"zwillinge"}
## Archetyp ohne Bauplan (die zehn Bosse nehmen GrosseBosse "basis").
const ERSATZ := {&"diener": &"skelett", &"zwilling_frost": &"demonenkonig", &"kokon": &"spinne",
	&"schildarm": &"golem", &"schlagarm": &"golem"}
## Weitere Körper neben dem Boss im Dungeon (reine Optik, DungeonWelt3D):
## Boss » [Gestalt, Versatz vom Boss, dreht sich mit ihm].
const NEBEN_DEM_BOSS := {
	&"zwillinge": [[&"zwilling_frost", Vector3(-0.5, 0, -2.1), false]],
	&"torwaechter": [[&"schildarm", Vector3(-1.7, 0, 0.5), true], [&"schlagarm", Vector3(1.7, 0, 0.5), true]],
}
## Begleiter im Kampf: Gestalt » [höchster Anteil an der sichtbaren Höhe des
## Bosses (KampfBuehne3D), feste Seite neben ihm (KampfUi.gegner_einreihen):
## -1 links, 1 rechts, 0 = wo weniger stehen].
const GEFOLGE := {&"diener": [0.5, 0], &"kokon": [0.45, 0], &"schildarm": [0.48, -1], &"schlagarm": [0.48, 1]}
## Blickneigungen (Tangens), für die masse() die äußersten Eckpunkte merkt: an
## der Oberkante der Figur schaut die Kampfkamera flacher als am Fußpunkt.
const NEIGUNG_OBEN: Array[float] = [0.25, 0.36, 0.5]
const NEIGUNG_UNTEN := 0.65
## Grenzen je Figur (grafik_selftest): Dreiecke mit Hülle, Zeichenaufrufe.
const DREIECKE_MAX := 12000
const AUFRUFE_MAX := 12

## Gestalt » geladener Bauplan bzw. null, Profilname » PROFIL bzw. POSEN.
static var _skripte: Dictionary = {}
static var _profile: Dictionary = {}
static var _posen: Dictionary = {}
## Gestalt und Größe » masse().
static var _masse: Dictionary = {}


## Bauplan einer Gestalt; null, wenn die Datei fehlt oder nicht lädt.
static func bauplan(gestalt: StringName) -> GDScript:
	if not _skripte.has(gestalt):
		var pfad := ORDNER % String(gestalt)
		var skript: GDScript = null
		if gestalt in ARTEN and ResourceLoader.exists(pfad):
			skript = load(pfad) as GDScript
		if skript != null and not skript.can_instantiate():
			skript = null
		_skripte[gestalt] = skript
	return _skripte[gestalt]


## Konstante aus dem Bauplan, sonst der Ersatzwert.
static func konstante(gestalt: StringName, name: StringName, sonst: Variant) -> Variant:
	var skript := bauplan(gestalt)
	return skript.get_script_constant_map().get(name, sonst) if skript != null else sonst


## Hat der Bauplan diese Funktion? (mittelstueck gibt es nur bei Bossen.)
static func hat_funktion(gestalt: StringName, name: String) -> bool:
	var skript := bauplan(gestalt)
	if skript == null:
		return false
	for eintrag: Dictionary in skript.get_script_method_list():
		if String(eintrag["name"]) == name:
			return true
	return false


static func leitfarbe(gestalt: StringName) -> Color:
	if EIGENE_FARBE.has(gestalt):
		return Stil3D.farbe(EIGENE_FARBE[gestalt])
	return Stil3D.farbe(GrosseBosse.farbe(GEHOERT.get(gestalt, gestalt)))


## Figur einer Gestalt aus dem Mesh-Cache; ohne Bauplan die des Grundtyps.
static func gegner(gestalt: StringName, massstab := 1.0) -> Node3D:
	if bauplan(gestalt) == null:
		return _ersatzfigur(gestalt, massstab)
	var g := _groesse(gestalt) * massstab
	return Gliederpuppe.gebacken(schluessel(gestalt, massstab), func() -> Gliederpuppe: return puppe(gestalt, g))


## Schlüssel im Mesh-Cache der Gliederpuppe.
static func schluessel(gestalt: StringName, massstab := 1.0) -> String:
	return "boss:%s|%.3f" % [String(gestalt), _groesse(gestalt) * massstab]


static func puppe(gestalt: StringName, g: float) -> Gliederpuppe:
	var pu := Gliederpuppe.new(String(gestalt).capitalize(), g)
	var leit := leitfarbe(gestalt)
	pu.meta("anim", anim(gestalt)).meta("wippen", 0.012).meta("drehung", 0.0).meta("hat_krone", true)
	pu.meta("boss_gestalt", String(gestalt)).meta("leit", leit)
	var skript := bauplan(gestalt)
	if skript != null:
		skript.call(&"bauen", pu, {"leit": leit, "boss": true})
	return pu


## Name des Animationsprofils einer Gestalt.
static func anim(gestalt: StringName) -> String:
	var eigen := "boss_" + String(gestalt)
	var ersatz := eigen if konstante(gestalt, &"PROFIL", null) is Dictionary else "golem"
	return String(konstante(gestalt, &"ANIM", ersatz))


## Eigenes Profil zu "boss_<gestalt>" (Gliederpuppe.profil fragt hier nach);
## {} = keins.
static func profil(name: String) -> Dictionary:
	if not _profile.has(name):
		_profile[name] = _tabelle(name, &"PROFIL")
	return _profile[name]


## Sonderposen zu "boss_<gestalt>" (Name » Spur, wie Gliederpuppe.POSEN).
static func posen(name: String) -> Dictionary:
	if not _posen.has(name):
		_posen[name] = _tabelle(name, &"POSEN")
	return _posen[name]


static func _tabelle(name: String, konst: StringName) -> Dictionary:
	var gestalt := StringName(name.trim_prefix("boss_"))
	var wert: Variant = konstante(gestalt, konst, null)
	if wert == null and GESPIEGELT.has(gestalt):
		wert = konstante(GESPIEGELT[gestalt], konst, null)
		if wert is Dictionary and konst == &"PROFIL":
			return spiegeln(wert)
	return wert if wert is Dictionary else {}


## Animationsprofil seitenverkehrt: Glieder "…_l" und "…_r" tauschen,
## Drehungen um y und z kehren sich um ("hub" ist keine Drehung und bleibt).
static func spiegeln(tabelle: Dictionary) -> Dictionary:
	var neu := {}
	for glied: String in tabelle:
		var ziel := glied
		if glied.ends_with("_l"):
			ziel = glied.trim_suffix("_l") + "_r"
		elif glied.ends_with("_r"):
			ziel = glied.trim_suffix("_r") + "_l"
		var eintrag: Dictionary = (tabelle[glied] as Dictionary).duplicate(true)
		neu[ziel] = eintrag
		if glied == "hub":
			continue
		for art: String in eintrag:
			var spur: Array = eintrag[art]
			if art == "idle" or art == "geh":
				if int(spur[0]) != 0:
					spur[1] = -float(spur[1])
				continue
			for bild: Array in spur:
				bild[1] = (bild[1] as Vector3) * Vector3(1, -1, -1)
	return neu


## Maße einer Boss-Gestalt in Ruhelage aus ihren Eckpunkten: Wie hoch sie im
## Bild steht, hängt auch davon ab, was vor und hinter dem Fußpunkt liegt
## (Geweih, Beine). Einmal je Gestalt und Größe gemessen; {} für jede andere
## Figur.
##   "koerper"  AABB ohne Bodenschmuck, "hoehe" ihr Scheitel
##   "oben"     Eckpunkte, die im Kampfbild am höchsten stehen können
##   "unten"    ebenso am tiefsten
static func masse(figur: Node3D) -> Dictionary:
	var gestalt := String(figur.get_meta("boss_gestalt", ""))
	if gestalt.is_empty():
		return {}
	var art := "%s|%.3f" % [gestalt, float(figur.get_meta("groesse", 1.0))]
	if not _masse.has(art):
		_masse[art] = _messen(eckpunkte(figur), deg_to_rad(float(figur.get_meta("drehung", 0.0))))
	return _masse[art]


## Maße einer Gestalt, ohne dass eine Figur dafür stehen bleibt.
static func gegner_masse(gestalt: StringName, massstab := 1.0) -> Dictionary:
	var figur := gegner(gestalt, massstab)
	var wahr := masse(figur)
	figur.free()
	return wahr


## Höchster Anteil eines Begleiters an der Höhe des Bosses, 0 = kein Begleiter.
static func gefolge_anteil(figur: Node3D) -> float:
	var eintrag: Array = GEFOLGE.get(StringName(String(figur.get_meta("boss_gestalt", ""))), [0.0])
	return float(eintrag[0])


## Eckpunkte aller Meshes (Körper und Kontur-Hülle) ohne Bodenschmuck im Raum
## der Figur-Wurzel.
static func eckpunkte(figur: Node3D) -> PackedVector3Array:
	var punkte := PackedVector3Array()
	var boden: Array = figur.get_meta("boden_teile", [])
	for kind in figur.find_children("*", "MeshInstance3D", true, false):
		var mi := kind as MeshInstance3D
		if mi.mesh == null:
			continue
		var weg := boden.has(mi)
		var t := mi.transform
		var p := mi.get_parent()
		while p != figur and p is Node3D:
			weg = weg or boden.has(p)
			t = (p as Node3D).transform * t
			p = p.get_parent()
		if weg:
			continue
		for i in mi.mesh.get_surface_count():
			var ecken: PackedVector3Array = mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			punkte.append_array(t * ecken)
	return punkte


static func _messen(punkte: PackedVector3Array, drehung: float) -> Dictionary:
	if punkte.is_empty():
		return {}
	var klein := punkte[0]
	var gross := punkte[0]
	for p in punkte:
		klein = klein.min(p)
		gross = gross.max(p)
	var oben := PackedVector3Array()
	var unten := PackedVector3Array()
	# Die Bühne dreht Figuren zur Bildmitte, je nach Seite nach links oder rechts.
	for gier: float in ([0.0] if is_zero_approx(drehung) else [drehung, -drehung]):
		var zurueck := Basis(Vector3.UP, -gier)
		for neigung in NEIGUNG_OBEN:
			oben.append(_aeusserster(punkte, zurueck * Vector3(0, 1, -neigung)))
		unten.append(_aeusserster(punkte, zurueck * Vector3(0, -1, NEIGUNG_UNTEN)))
	return {"koerper": AABB(klein, gross - klein), "hoehe": gross.y, "oben": oben, "unten": unten}


static func _aeusserster(punkte: PackedVector3Array, richtung: Vector3) -> Vector3:
	var bester := punkte[0]
	var weit := bester.dot(richtung)
	for p in punkte:
		var w := p.dot(richtung)
		if w > weit:
			weit = w
			bester = p
	return bester


static func _groesse(gestalt: StringName) -> float:
	return float(konstante(gestalt, &"GROESSE", 1.0))


static func _ersatzfigur(gestalt: StringName, massstab: float) -> Node3D:
	var boss := GrosseBosse.gibt_es(gestalt)
	var art: StringName = GrosseBosse.BOSSE[gestalt]["basis"] if boss else ERSATZ.get(gestalt, &"golem")
	var figur := FigurenBau.fuer_archetyp(art, {"boss": boss, "massstab": massstab})
	figur.set_meta(&"leit", leitfarbe(gestalt))
	return figur
