class_name KampfEffekte
extends Node3D
## Kampf-Effekte im STIL-3D-Look (STIL-3D.md 7f): Elemente, Waffentreffer,
## Heilung, Buffs, Krits — alles aus Grundkörpern + leuchtendem Additiv-
## Shader, kurzlebig und selbst-aufräumend.
## Gegner stehen als 3D-Figuren in der Arena (Effekt in 3D), Helden sind die
## Party-Karten unten (Effekt in 2D über der Karte, sonst läge er HINTER der
## UI). Projektile fliegen in 3D vom Werfer zum Ziel.
##
## Ereignisse kommen von Battle.effekt (Dictionary mit "art", "von", "an",
## optional "element", "faktor", "status", "fern"); `ort_fuer(schluessel)`
## liefert {"welt": Vector3} für Arena-Figuren oder {"rect": Rect2} für Karten.
## Jedes Ereignis spielt beim Abflug und beim Einschlag seinen Klang (Sfx).
## Was an der Figur geschehen ist, steht dort auch als Schrift: der Name eines
## angelegten Leidens, „widersteht“, „ausgewichen“ (nie eine Absicht).

const FLUGZEIT := 0.22
const VFX_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec4 farbe : source_color = vec4(1.0);
uniform float staerke = 1.0;
void fragment() {
	// Satter Kern, heller Rand (Fresnel) — bleibt farbig auch auf hellem Boden.
	float rand = 1.0 - abs(dot(NORMAL, VIEW));
	ALBEDO = mix(farbe.rgb, vec3(1.0), rand * rand * 0.35) * 1.15;
	ALPHA = clamp(farbe.a * staerke * COLOR.a * (0.55 + rand * 0.45), 0.0, 1.0);
}
"""

const ELEMENT_FARBEN := Stil3D.ELEMENT_FARBEN
const MAGIE_FARBE := Color("c08cff")
const WAFFEN_FARBE := Color("f4f1ea")
const HEIL_FARBE := Color("7dffa0")
const BLUT_FARBE := Color("e0505e")
## Boss-Phasenwechsel (wie das Boss-Banner).
const PHASE_FARBE := Color("ff5a4a")
## Buffs (gut, blau/grün) und Debuffs (lila) als aufsteigende Ringe.
const SCHILD_FARBE := Color("7fb8ff")
const STATUS_FARBEN := {
	Enums.Status.SHIELD: Color("7fb8ff"), Enums.Status.PROTECT: Color("7fb8ff"),
	Enums.Status.DEF_UP: Color("9fb0d0"), Enums.Status.ATK_UP: Color("ff9a3a"),
	Enums.Status.REGEN: HEIL_FARBE, Enums.Status.MANA_REGEN: Color("6f9fff"),
	Enums.Status.COUNTER: Color("ffd25a"), Enums.Status.THORNS: Color("ffd25a"),
	Enums.Status.FIRST_STRIKE: Color("ffd25a"), Enums.Status.CLEANSE: Color("ffffff"),
	Enums.Status.WEAKEN: Color("8f5fd8"), Enums.Status.SLOW: Color("6f7fd0"),
	Enums.Status.MARKED: Color("ff5a5a"), Enums.Status.ARMOR_BREAK: Color("c08060"),
	Enums.Status.STUN: Color("ffe45a"), Enums.Status.CURSED: Color("8f5fd8"),
	Enums.Status.MAGIE_SCHUTZ: Color("b48cff"), Enums.Status.ELEMENT_SCHUTZ: Color("ffd27a"),
	Enums.Status.MAGIE_BRUCH: Color("8f5fd8"), Enums.Status.ELEMENT_SCHWAECHE: Color("e07a3a"),
	Enums.Status.ENTZAUBERN: Color("ffffff"),
	Enums.Status.DECKUNG: Color("7fb8ff"), Enums.Status.PROVOKATION: Color("ff5a5a"),
	Enums.Status.EISERNE_ABWEHR: Color("9fb0d0"), Enums.Status.ZORN: Color("ff6a2a"),
	Enums.Status.SCHWEIGEN: Color("8f8fa8"), Enums.Status.EILE: Color("7fe0ff"),
	Enums.Status.ZAUBERSPIEGEL: Color("d0b8ff"), Enums.Status.FROZEN: Color("7fe8ff"),
	Enums.Status.GUARD: Color("8fa6c8"), Enums.Status.FOCUS: Color("ffe9a0"),
	Enums.Status.EXHAUSTED: Color("a9b6cc"), Enums.Status.BURN: Color("ff8a2a"),
	Enums.Status.POISON_DOT: Color("8fe04a"), Enums.Status.BLEED: BLUT_FARBE,
	Enums.Status.DURCHNAESST: Color("3f7ff2"), Enums.Status.AUS_DEM_TRITT: Color("ffb347"),
}
## Abgewehrtes: Block, Widerstand gegen Kontrolle, Ausweichen.
const ABWEHR_FARBE := Color("9fc0ff")
## Leiden und Kontrolle, deren Name beim Anlegen über dem Ziel erscheint. In
## der Statuszeile stehen alle Zustände; an der Figur fehlte nur der Moment,
## in dem ein Leiden trifft. Stärkungen (oft auf die ganze Gruppe), Reinigung
## und Entzaubern bleiben ohne Schrift, Brand/Gift/Blutung zeigen ihre Stacks
## schon als eigenes Ereignis.
const LEIDEN_MIT_NAMEN: Array[Enums.Status] = [Enums.Status.STUN, Enums.Status.FROZEN,
	Enums.Status.SCHWEIGEN, Enums.Status.WEAKEN, Enums.Status.SLOW, Enums.Status.CURSED,
	Enums.Status.MARKED, Enums.Status.ARMOR_BREAK, Enums.Status.MAGIE_BRUCH,
	Enums.Status.ELEMENT_SCHWAECHE, Enums.Status.DURCHNAESST, Enums.Status.AUS_DEM_TRITT]
## Ereignisse, die nur Schrift an die Figur setzen (ohne eigenen Einschlag).
const NUR_SCHRIFT: Array[StringName] = [&"zustand", &"widerstand", &"ausweichen"]
## Diese Schrift kommt nach dem Treffer, dessen Popups noch stehen: reine
## Schrift im selben Schritt, ein Zustand mit eigenem Einschlag ("status")
## einen Schritt später. Sie rückt deshalb über alles, was die Aktion für das
## Ziel schon gezeigt hat (_popup_stufe).
const SCHRIFT_NACH_TREFFER: Array[StringName] = [&"status", &"zustand", &"widerstand", &"ausweichen"]

## Effekt-Lichter: ein fester Pool (Compatibility: 8 Lichter je Objekt —
## KampfHalle.LICHT_BUDGET). Ein neues Aufleuchten nimmt das schwächste.
const LICHT_POOL: int = KampfHalle.LICHT_BUDGET["effekte"]
## Treffer-Lichter auf das weiche Toon-Licht abgestimmt (Energie-Faktor,
## flacher Abfall): spürbar am Ziel, ohne den Boden zu fluten.
const LICHT_FAKTOR := 0.55
const LICHT_REICHWEITE := 3.6
## Partikel-Budget: so viele Funken dürfen gleichzeitig leben; darüber
## werden neue Ausbrüche ausgedünnt (Flächenzauber auf 6 Gegner + Status).
const PARTIKEL_BUDGET := 320

static var _shader: Shader
static var _punkt_tex: GradientTexture2D

var kamera: Camera3D
var ui: Control  ## Ebene für 2D-Effekte, Zahlen und Popups
var buehne: KampfBuehne3D  ## für Rückstoß der getroffenen Figur
var _lichter: Array[OmniLight3D] = []
var _licht_tweens: Array = []
var _partikel_aktiv := 0


func _ready() -> void:
	# Pool-Lichter stehen von Anfang an (Energie 0): kein Shader-Variant-
	# Hänger beim ersten Treffer, keine Überschreitung der Lichtgrenze.
	for i in LICHT_POOL:
		var licht := OmniLight3D.new()
		licht.light_energy = 0.0
		licht.omni_range = LICHT_REICHWEITE
		licht.omni_attenuation = Stil3D.PUNKTLICHT_ABFALL
		licht.shadow_enabled = false
		add_child(licht)
		licht.position = KampfHalle.MITTE + Vector3(0, 0.8, 0.6)
		_lichter.append(licht)
		_licht_tweens.append(null)


## Energie der Lichter während des Vorwärmens (unsichtbar, aber gezählt).
const VORWAERM_ENERGIE := 0.001


## Proben zum Vorwärmen (KampfBuehne3D._vorwaermen): Effekt-Shader auf einem
## winzigen Körper und als Partikel. Gibt die Knoten zum Aufräumen zurück.
func vorwaermen(ort: Vector3) -> Array[Node]:
	var proben: Array[Node] = []
	# Pool-Lichter kurz kaum merklich an und weit: Lichter mit Energie 0
	# zählen beim Zeichnen nicht — Figuren ohne Punktlicht hätten sonst beim
	# ersten Aufleuchten eine neue Shader-Variante gebraucht (gemessen mit
	# leerem Shader-Cache: ~22 ms Hänger beim ersten Zauber). vorwaermen_ende()
	# stellt sie zurück.
	for licht in _lichter:
		licht.light_energy = VORWAERM_ENERGIE
		licht.omni_range = 12.0
		licht.position = KampfHalle.MITTE + Vector3(0, 1.0, 0.6)
	var mi := MeshInstance3D.new()
	mi.mesh = Stil3D.box(0.02, 0.02, 0.02)
	mi.material_override = _material(Color.WHITE)
	add_child(mi)
	mi.global_position = ort
	proben.append(mi)
	var p := CPUParticles3D.new()
	p.amount = 2
	p.lifetime = 0.2
	var kugel := SphereMesh.new()
	kugel.radius = 0.01
	kugel.height = 0.02
	p.mesh = kugel
	p.material_override = _material(Color.WHITE)
	add_child(p)
	p.global_position = ort
	proben.append(p)
	return proben


## Ende des Vorwärmens: Pool-Lichter wieder aus (außer ein Effekt nutzt sie schon).
func vorwaermen_ende() -> void:
	for i in _lichter.size():
		var t: Variant = _licht_tweens[i]
		if t == null or not (t as Tween).is_valid():
			_lichter[i].light_energy = 0.0
			_lichter[i].omni_range = LICHT_REICHWEITE


static func element_farbe(element: int) -> Color:
	return ELEMENT_FARBEN.get(element, MAGIE_FARBE)


## Pause zwischen zwei Treffern eines Mehrfach-Skills (läuft mit dem Kampftempo).
const TREFFER_PAUSE := 0.16


## Spielt alle Ereignisse einer Aktion — Treffer für Treffer (Spieltest
## 2026-10-19: Mehrfachtreffer sollen mehrfach zu sehen sein, mit Zahl je
## Treffer und Gesamtschaden). Ein neuer Schritt beginnt, sobald ein schon
## getroffenes Ziel erneut drankommt; Flächentreffer bleiben gleichzeitig.
func abspielen(ereignisse: Array, ort_fuer: Callable) -> void:
	var rest: Array = []
	for e in ereignisse:
		e["art"] = StringName(str(e.get("art", "")))  # übers Netz kommt String
		if e["art"] == &"faehigkeit":
			_faehigkeit(e, ort_fuer)  # sofort: die Pose ersetzt den Angriffs-Puls
		else:
			rest.append(e)
	ereignisse = rest
	verfehlte_markieren(ereignisse)
	zahlen_merkmale(ereignisse)
	var schritte := in_schritte(ereignisse)
	var summen := {}  # Ziel » [Summe, Treffer]
	var gezeigt := {}  # Ziel » Popups dieser Aktion (für nachgereichte Schrift)
	for i in schritte.size():
		if i > 0:
			await get_tree().create_timer(TREFFER_PAUSE).timeout
		await _schritt(schritte[i], ort_fuer, summen, gezeigt)
	for ziel in summen:
		if int(summen[ziel][1]) >= 2:
			_zahl(ort_fuer.call(ziel), int(summen[ziel][0]), 0, true)


## Fähigkeit eines Kämpfers (Battle-Ereignis "faehigkeit", reine Anzeige):
## seine Figur auf der Bühne spielt die passende Sonderpose (Heulen, Panzer,
## Segen, Woge …), falls ihr Profil eine hat (Gliederpuppe.pose_fuer).
func _faehigkeit(e: Dictionary, ort_fuer: Callable) -> void:
	if buehne == null or e.get("von") == null:
		return
	var ort: Variant = ort_fuer.call(e.get("von"))
	if ort is Dictionary and (ort as Dictionary).has("schluessel"):
		buehne.faehigkeit(ort["schluessel"], String(e.get("skill", "")), int(e.get("form", 0)),
			bool(e.get("zauber", false)))


## Markiert die Hiebe, denen das Ziel ausgewichen ist ("verfehlt"): Battle
## meldet erst den Hieb, dann das Ausweichen. So ein Hieb trifft nicht — kein
## Rückstoß, kein Trefferklang (statisch, testbar).
static func verfehlte_markieren(ereignisse: Array) -> void:
	for i in ereignisse.size():
		var e: Dictionary = ereignisse[i]
		if e.get("art") != &"ausweichen":
			continue
		for k in range(i - 1, -1, -1):
			var hieb: Dictionary = ereignisse[k]
			if hieb.get("art") == &"waffe" and hieb.get("von") == e.get("von") \
					and hieb.get("an") == e.get("an"):
				hieb["verfehlt"] = true
				break


## Zerlegt die Ereignisse in Treffer-Schritte (statisch, testbar). Reine
## Schrift (NUR_SCHRIFT) beginnt keinen Schritt, sie gehört zum Treffer davor:
## Sonst zerfiele ein Flächentreffer an jedem Ziel, das dabei einen Zustand
## bekommt, in Einzeltreffer mit eigenem Flug. Ein ausgewichener Hieb schließt
## den Treffer ab wie eine Zahl — der nächste Hieb ist ein eigener Schritt.
static func in_schritte(ereignisse: Array) -> Array:
	var schritte: Array = []
	var aktuell: Array = []
	var getroffen := {}
	for e in ereignisse:
		var ziel: Variant = e.get("an")
		var art := StringName(str(e.get("art", "")))  # übers Netz kommt String
		if ziel != null and getroffen.has(ziel) and not aktuell.is_empty() and not (art in NUR_SCHRIFT):
			schritte.append(aktuell)
			aktuell = []
			getroffen.clear()
		aktuell.append(e)
		if (art == &"zahl" or art == &"ausweichen") and ziel != null:
			getroffen[ziel] = true
	if not aktuell.is_empty():
		schritte.append(aktuell)
	return schritte


## Ein Treffer-Schritt: Projektile (parallel), dann Einschläge, Popups, Zahlen.
func _schritt(ereignisse: Array, ort_fuer: Callable, summen: Dictionary, gezeigt: Dictionary) -> void:
	var flug := false
	var geflogen := {}
	for e in ereignisse:
		if not _hat_projektil(e):
			continue
		var paar := "%s>%s" % [str(e.get("von")), str(e.get("an"))]
		if geflogen.has(paar):
			continue
		geflogen[paar] = true
		var von: Variant = _punkt(ort_fuer.call(e["von"]))
		var an: Variant = _punkt(ort_fuer.call(e["an"]))
		if von == null or an == null:
			continue
		_kugel(von, _farbe_von(e), 0.55, 0.15)  # Mündungsblitz beim Werfer
		Sfx.play(&"pfeil" if e.get("art") == &"waffe" else &"zauber", -3.0)
		_projektil(von, an, _farbe_von(e), e.get("art") == &"waffe")
		flug = true
	if flug:
		await get_tree().create_timer(FLUGZEIT).timeout
	# Mehrere Popups auf demselben Ziel stapeln (Krit + sehr effektiv …).
	var stapel := {}
	for e in ereignisse:
		if e.get("art") == &"zahl":
			var wert := int(e.get("wert", 0))
			var bisher: Array = summen.get(e.get("an"), [0, 0])
			summen[e.get("an")] = [int(bisher[0]) + wert, int(bisher[1]) + 1]
			_zahl(ort_fuer.call(e.get("an")), wert, int(bisher[1]), false, e)
			continue
		var hoehe := _popup_stufe(e, stapel, gezeigt)
		var klang: StringName = Sfx.klang_fuer(e)
		if klang != &"":
			Sfx.play(klang)
		_einschlag(e, ort_fuer.call(e.get("an")), hoehe)


## Schadenszahl über dem Ziel: je Treffer leicht versetzt; die Gesamtzahl
## größer und golden, etwas später und höher. `merkmale` (zahlen_merkmale)
## bestimmt Farbe und Größe (zahl_stil).
func _zahl(ort: Variant, wert: int, nummer: int, gesamt: bool, merkmale: Dictionary = {}) -> void:
	if ui == null or not (ort is Dictionary):
		return
	var punkt: Vector2
	if ort.has("welt"):
		punkt = _bildpunkt(ort["welt"]) + Vector2(0, 60)  # auf dem Körper, nicht über dem Kopf
	elif ort.has("rect"):
		var r: Rect2 = ort["rect"]
		punkt = Vector2(r.get_center().x, r.position.y + 10.0)
	else:
		return
	var stil := zahl_stil(wert, {"gesamt": true} if gesamt else merkmale)
	var label := zahl_label(stil)
	label.z_index = 46 if gesamt else 44
	ui.add_child(label)
	label.reset_size()
	label.pivot_offset = label.size * 0.5
	var versatz := Vector2(((nummer % 3) - 1) * 26.0, -12.0 * (nummer % 4))
	if gesamt:
		versatz = Vector2(0, -50)
	var start := punkt - label.size * 0.5 + versatz
	label.global_position = start
	label.scale = Vector2.ONE * 0.5
	var tween := label.create_tween()
	if gesamt:
		tween.tween_interval(0.15)
	# Ein kritischer Treffer springt weiter auf, bevor er sich setzt.
	tween.tween_property(label, "scale", Vector2.ONE * (1.5 if stil["krit"] else 1.2), 0.1) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.08)
	tween.set_parallel(true)
	tween.tween_property(label, "global_position", start + Vector2(0, -36), 0.9 if gesamt else 0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.6).set_delay(0.6 if gesamt else 0.3)
	tween.chain().tween_callback(label.queue_free)


## Füllfarbe der Zahlen ohne Element (Waffentreffer), Aufhellung der Element-
## und Magiefarben (die satten Effektfarben wären als Schrift zu dunkel) und
## Vergrößerung eines kritischen Treffers.
const ZAHL_FARBE := Color(1.0, 0.92, 0.85)
const ZAHL_AUFHELLUNG := 0.3
const ZAHL_KRIT_FAKTOR := 1.35
## Kontur: Schaden immer dunkelrot, Heilung dunkelgrün — so bleibt auch ein
## Gift-Treffer (grüne Füllung) von einer Heilung zu unterscheiden. Dazu ein
## weicher Schatten, damit die Zahl vor heller wie dunkler Halle steht.
const ZAHL_SCHATTEN := Color(0.0, 0.0, 0.0, 0.6)


## Aussehen einer Kampfzahl (reine Funktion, testbar): {"text", "farbe",
## "kontur", "groesse", "krit"}. merkmale: "element" (Enums.Element, sonst
## -1), "magie", "blutung", "krit", "heilt", "gesamt". Die Farbe nennt die Art
## des Treffers, die Größe seine Wucht (dreistellig, kritisch mit „!“).
static func zahl_stil(wert: int, merkmale: Dictionary = {}) -> Dictionary:
	if merkmale.get("gesamt", false):
		return {"text": Loc.pick("Gesamt %d", "Total %d") % wert, "farbe": Stil3D.PAL["gold"],
			"kontur": Color(Stil3D.PAL["nacht"], 0.95), "groesse": 42, "krit": false}
	if merkmale.get("heilt", false):
		return {"text": "+%d" % wert, "farbe": Stil3D.PAL["ui_gut"],
			"kontur": Color(Stil3D.PAL["ui_heil_tief"], 0.95), "groesse": 34 if wert >= 100 else 29, "krit": false}
	var farbe := ZAHL_FARBE
	var element := int(merkmale.get("element", -1))
	if ELEMENT_FARBEN.has(element):
		farbe = (ELEMENT_FARBEN[element] as Color).lerp(Color.WHITE, ZAHL_AUFHELLUNG)
	elif merkmale.get("magie", false):
		farbe = MAGIE_FARBE.lerp(Color.WHITE, ZAHL_AUFHELLUNG)
	elif merkmale.get("blutung", false):
		farbe = BLUT_FARBE.lerp(Color.WHITE, ZAHL_AUFHELLUNG)
	var krit := bool(merkmale.get("krit", false))
	var groesse := 35 if wert >= 100 else 29
	if krit:
		groesse = roundi(groesse * ZAHL_KRIT_FAKTOR)
	return {"text": str(wert) + ("!" if krit else ""), "farbe": farbe,
		"kontur": Color(Stil3D.PAL["ui_schaden_tief"], 0.95), "groesse": groesse, "krit": krit}


## Label zu einem zahl_stil — auch für die Zahlen, die die Kampfszene selbst
## setzt (Heilung, Brand/Gift/Blutung am Zugbeginn): eine Schrift für alle.
static func zahl_label(stil: Dictionary) -> Label:
	var label := Label.new()
	label.text = stil["text"]
	label.add_theme_font_size_override("font_size", int(stil["groesse"]))
	label.add_theme_color_override("font_color", stil["farbe"])
	label.add_theme_constant_override("outline_size", 9 if stil["krit"] else 7)
	label.add_theme_color_override("font_outline_color", stil["kontur"])
	label.add_theme_color_override("font_shadow_color", ZAHL_SCHATTEN)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.add_theme_constant_override("shadow_outline_size", 11 if stil["krit"] else 9)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Trägt an jeder Zahl ein, was für ein Treffer sie war (statisch, testbar):
## Battle meldet erst die Art des Treffers (waffe/magie/element), bei einem
## kritischen dann "krit", zuletzt die Zahl. „Schwachstelle“ kommt als krit
## mit Flag schwach und ist keiner; ein heilender Heilig-Treffer färbt nicht.
static func zahlen_merkmale(ereignisse: Array) -> void:
	var offen := {}  # Ziel » Merkmale des laufenden Treffers
	for e: Dictionary in ereignisse:
		var ziel: Variant = e.get("an")
		match StringName(str(e.get("art", ""))):  # übers Netz kommt String
			&"waffe":
				offen[ziel] = {}
			&"magie":
				offen[ziel] = {"magie": true}
			&"element":
				if not e.get("heilt", false):
					offen[ziel] = {"element": int(e.get("element", -1))}
			&"krit":
				if not e.get("schwach", false):
					var merkmale: Dictionary = offen.get(ziel, {})
					merkmale["krit"] = true
					offen[ziel] = merkmale
			&"zahl":
				e.merge(offen.get(ziel, {}))
				offen.erase(ziel)


## Merkmale der Zahl eines Brand-, Gift- oder Blutungs-Ticks ("dot"-Ereignis).
static func dot_merkmale(e: Dictionary) -> Dictionary:
	var element := int(e.get("element", -1))
	return {"element": element} if element >= 0 else {"blutung": true}



static func _hat_popup(e: Dictionary) -> bool:
	match e.get("art"):
		&"krit", &"block", &"widerstand", &"ausweichen", &"luecke":
			return true
		&"element":
			return not is_equal_approx(float(e.get("faktor", 1.0)), 1.0)
		&"status", &"zustand":
			return int(e.get("schild", 0)) > 0 or int(e.get("status", -1)) in LEIDEN_MIT_NAMEN
	return false


## Stufe (Höhenversatz) für das Popup eines Ereignisses. `stapel` zählt die
## Popups je Ziel in diesem Schritt, `gezeigt` die der ganzen Aktion: Schrift,
## die nach dem Treffer kommt, setzt sich über dessen noch sichtbare Popups;
## Treffer-Popups späterer Schritte bleiben, wo sie immer standen.
static func _popup_stufe(e: Dictionary, stapel: Dictionary, gezeigt: Dictionary) -> int:
	var ziel := str(e.get("an"))
	var hoehe: int = stapel.get(ziel, 0)
	if not _hat_popup(e):
		return hoehe
	if e.get("art") in SCHRIFT_NACH_TREFFER:
		hoehe = maxi(hoehe, int(gezeigt.get(ziel, 0)))
	stapel[ziel] = hoehe + 1
	gezeigt[ziel] = maxi(int(gezeigt.get(ziel, 0)), hoehe + 1)
	return hoehe


func _hat_projektil(e: Dictionary) -> bool:
	if e.get("von") == null or e.get("von") == e.get("an"):
		return false
	match e.get("art"):
		&"element", &"magie":
			return true
		&"waffe":
			return bool(e.get("fern", false))
	return false


func _farbe_von(e: Dictionary) -> Color:
	match e.get("art"):
		&"element", &"dot":
			return element_farbe(int(e.get("element", -1))) if int(e.get("element", -1)) >= 0 else BLUT_FARBE
		&"magie":
			return MAGIE_FARBE
		&"heilung":
			return HEIL_FARBE
		&"status":
			return STATUS_FARBEN.get(int(e.get("status", -1)), MAGIE_FARBE)
	return WAFFEN_FARBE


## Weltpunkt eines Orts: Figuren direkt, Karten über den Boden unter ihnen
## (Projektile starten/landen dort sichtbar vor der Party).
func _punkt(ort: Variant) -> Variant:
	if ort is Dictionary:
		if ort.has("welt"):
			return ort["welt"]
		if ort.has("rect") and kamera != null:
			var r: Rect2 = ort["rect"]
			var px := Vector2(r.get_center().x, r.position.y - 10.0)
			var o := kamera.project_ray_origin(px)
			var n := kamera.project_ray_normal(px)
			if n.y < -0.001:
				return o + n * ((0.6 - o.y) / n.y)
	return null


# --- Einschläge ------------------------------------------------------------------

## Schadensarten, die das Ziel zurückstoßen und die Karte wackeln lassen
## (das Wackeln nur mit Settings.bildschirm_wackeln).
const SCHADEN_ARTEN: Array[StringName] = [&"element", &"waffe", &"magie", &"krit"]


func _einschlag(e: Dictionary, ort: Variant, stufe := 0) -> void:
	if not (ort is Dictionary):
		return
	var art: StringName = e.get("art", &"")
	var farbe := _farbe_von(e)
	var heilt: bool = art == &"element" and int(e.get("element", -1)) == Enums.Element.HOLY \
		and e.get("heilt", false)
	# Krit/Volltreffer: leichter Kamera-Ruck (nur diese, kein Dauerwackeln).
	# „Schwachstelle getroffen“ kommt auch als art krit (Flag schwach), ist
	# aber kein Krit — kein Ruck, kein Hit-Stop (die Bodenwelle bleibt).
	var echter_krit: bool = art == &"krit" and not e.get("schwach", false)
	if echter_krit and buehne != null:
		buehne.ruck(1.4 if e.get("voll", false) or e.get("vernichtend", false) else 1.0)
	if ort.has("rect"):
		_karten_effekt(ort, e, farbe, stufe)
		return
	var pos: Vector3 = ort["welt"]
	var boden := Vector3(pos.x, 0.05, pos.z)
	# Treffer stoßen die Figur kurz zurück und stauchen sie (Krit stärker,
	# dazu ein kurzer Hit-Stop).
	if art in SCHADEN_ARTEN and not heilt and not e.get("verfehlt", false) \
			and buehne != null and ort.has("schluessel"):
		buehne.rueckstoss(ort["schluessel"], 2.2 if art == &"krit" else 1.3)
		if echter_krit:
			buehne.trefferstopp(ort["schluessel"])
		else:
			buehne.trefferstopp(ort["schluessel"], KampfBuehne3D.HIT_STOP_KURZ)
			buehne.ruck(0.55)
		# Aufschlag-Blitz: kurz und hell am Trefferpunkt.
		if art != &"krit":
			_kugel(pos, Color(1.0, 0.97, 0.88), 0.75, 0.1)
			_funken(pos, farbe.lightened(0.25), 10, 4.2)
	match art:
		&"element":
			_element_3d(int(e.get("element", -1)), pos, boden, float(e.get("faktor", 1.0)))
		&"magie":
			_licht(pos, farbe, 2.5)
			_kugel(pos, farbe, 0.9, 0.35)
			_funken(pos, farbe, 16, 2.5)
		&"waffe":
			if e.get("verfehlt", false):
				_schnitt(pos)  # der Hieb geht ins Leere: kein Funkenschlag, kein Aufleuchten
			elif e.get("fern", false):
				_kugel(pos, farbe, 0.45, 0.2)
				_funken(pos, Color("ffe8b0"), 12, 3.0)
				_licht(pos, Color("ffe8b0"), 1.2, 0.15)
			else:
				_schnitt(pos)
				_funken(pos, Color("ffe8b0"), 12, 3.5)
				_licht(pos, Color("ffe8b0"), 1.2, 0.15)
		&"heilung":
			_licht(pos, HEIL_FARBE, 1.8, 0.4)
			_funken(pos, HEIL_FARBE, 22, 1.2, Vector3(0, 2.2, 0))
			_ring(boden, HEIL_FARBE, 1.3)
			_ring(boden, HEIL_FARBE, 0.8, true)
		&"status":
			_ring(boden, farbe, 1.0, true)
			_funken(pos, farbe, 8, 1.0, Vector3(0, 1.5, 0))
			if int(e.get("schild", 0)) > 0:
				_kugel(pos, SCHILD_FARBE, 1.1, 0.4)  # Schildblase baut sich auf
		&"dot":
			_kugel(pos, farbe, 0.4, 0.25)
			_funken(pos, farbe, 6, 1.0, Vector3(0, 1.0, 0))
		&"krit":
			_licht(pos, Color(1.0, 0.85, 0.6), 4.0, 0.2)
			_kugel(pos, Color(1.0, 0.95, 0.8), 1.4, 0.18)
			_bodenwelle(boden, Color(1.0, 0.85, 0.6))
		&"beschwoerung":
			_saeule(boden, MAGIE_FARBE, 0.8)
			_funken(pos, MAGIE_FARBE, 20, 2.0, Vector3(0, 1.5, 0))
		&"aufladung":
			_licht(pos, Color("ffe45a"), 3.5, 0.7)
			_ring(boden, Color("ffe45a"), 1.6)
			_funken(pos, Color("ffe45a"), 24, 1.2, Vector3(0, 2.0, 0))
		&"entfesselt":
			_licht(pos, Color("ff6a3a"), 4.5, 0.4)
			_bodenwelle(boden, Color("ff6a3a"))
			if buehne != null:
				buehne.stoss(1.8)
		&"bannwelle":
			_bodenwelle(boden, Color("b48cff"))
			_ring(boden, Color("b48cff"), 2.0, true)
		&"phase":
			# Boss-Phasenwechsel: rotes Aufglühen, Bodenwelle, aufsteigender Ring.
			_licht(pos, PHASE_FARBE, 5.0, 0.6)
			_bodenwelle(boden, PHASE_FARBE)
			_ring(boden, PHASE_FARBE, 2.2, true)
			_funken(pos, PHASE_FARBE, 30, 2.5, Vector3(0, 2.0, 0))
			if buehne != null:
				buehne.stoss(2.0)
	_popup(e, _bildpunkt(pos) - Vector2(0, 30 * stufe))


## Element-Signaturen in der Arena. Schwäche (faktor > 1) = größer + Bodenwelle.
func _element_3d(element: int, pos: Vector3, boden: Vector3, faktor := 1.0) -> void:
	var farbe := element_farbe(element)
	var gross := 1.25 if faktor > 1.0 else (0.75 if faktor < 1.0 else 1.0)
	_licht(pos, farbe, 3.0 * gross)
	if faktor > 1.0:
		_bodenwelle(boden, farbe)
	match element:
		Enums.Element.FIRE:
			_kugel(pos, farbe, 1.2 * gross, 0.4)
			_kugel(pos, Color("ffe08a"), 0.65 * gross, 0.25)
			_flammen(boden, farbe, gross)
			_funken(pos, farbe, 28, 3.2, Vector3(0, 2.5, 0))
		Enums.Element.ICE:
			_splitter(pos, farbe, roundi(7 * gross))
			_kugel(pos, Color("e8fbff"), 0.75 * gross, 0.3)
			_ring(boden, farbe, 1.1 * gross)
		Enums.Element.LIGHTNING:
			_blitzstrahl(pos + Vector3(0.4, 4.5, 0.3), pos, farbe)
			_blitzstrahl(pos + Vector3(-0.5, 4.2, -0.2), pos, Color("fff6c0"))
			_kugel(pos, farbe, 0.9 * gross, 0.2)
			_funken(pos, farbe, 20, 4.5)
		Enums.Element.POISON:
			_kugel(pos, farbe, 0.85 * gross, 0.35)
			_funken(pos, farbe, 22, 0.8, Vector3(0, 1.4, 0), 0.07)
			_ring(boden, Color("5a7a2c"), 1.2 * gross)
		Enums.Element.HOLY:
			_saeule(boden, farbe, 1.0 * gross)
			_saeule(boden, Color("ffffff"), 0.45 * gross)
			_funken(pos, farbe, 22, 1.0, Vector3(0, 2.5, 0))
		Enums.Element.DARK:
			_implosion(pos, farbe)
			_ring(boden, Color("3a2f4f"), 1.4 * gross)
			_funken(pos, farbe, 16, 1.8)
		Enums.Element.WATER:
			# Schwall: Wasserball mit hellem Kern, schwere Tropfen, Ring am Boden.
			_kugel(pos, farbe, 1.05 * gross, 0.32)
			_kugel(pos, Color("cfe4ff"), 0.55 * gross, 0.22)
			_funken(pos, farbe, 24, 2.6, Vector3(0, -9, 0), 0.06)
			_ring(boden, farbe, 1.25 * gross)
		Enums.Element.EARTH:
			# Brocken fliegen auseinander, Staub steigt vom Boden auf.
			_splitter(pos, farbe, roundi(6 * gross))
			_kugel(pos, Color("8a6a3c"), 0.7 * gross, 0.25)
			_funken(boden + Vector3(0, 0.2, 0), Color("d8c4a0"), 18, 1.2, Vector3(0, 0.6, 0), 0.08)
			_ring(boden, Color("6e5234"), 1.3 * gross)
		_:
			_kugel(pos, farbe, 0.8, 0.3)


## Gegner fällt: Er schwillt auf der Bühne kurz an (`vorlauf`, wie
## KampfBuehne3D.PLATZ_VORLAUF) und zerplatzt dann mit Lichtblitz und
## Bodenwelle in Brocken seiner Farbe, dazu Rauch und Funken.
func tod(pos: Vector3, farbe := Color(0.55, 0.52, 0.62), vorlauf := KampfBuehne3D.PLATZ_VORLAUF) -> void:
	if vorlauf <= 0.0 or not KampfLeben.bewegt:
		_zerplatzen(pos, farbe)
		return
	var warten := create_tween()
	warten.tween_interval(vorlauf)
	warten.tween_callback(_zerplatzen.bind(pos, farbe))


func _zerplatzen(pos: Vector3, farbe: Color) -> void:
	_licht(pos, Color(1.0, 0.93, 0.78), 5.0, 0.28)
	_kugel(pos, Color(1.0, 0.97, 0.9), 1.9, 0.2)
	_bodenwelle(Vector3(pos.x, 0.05, pos.z), farbe.lightened(0.35))
	for i in 24:
		var winkel := TAU * i / 24.0 + randf_range(-0.2, 0.2)
		var weit := Vector3(cos(winkel), 0, sin(winkel)) * randf_range(0.8, 2.3)
		var hoch := randf_range(0.8, 2.4)
		var groesse := randf_range(0.1, 0.27)
		var brocken := _teil(Stil3D.box(groesse, groesse, groesse), farbe, pos)
		brocken.rotation = Vector3(randf(), randf(), randf()) * TAU
		var flug := create_tween().set_parallel(true)
		# Wurfparabel: seitlich gleichmäßig, in der Höhe hinauf und wieder hinab.
		flug.tween_method(func(k: float) -> void:
			if is_instance_valid(brocken):
				brocken.global_position = pos + weit * k + Vector3.UP * hoch * 4.0 * k * (1.0 - k * 0.9),
			0.0, 1.0, 0.85)
		flug.tween_property(brocken, "rotation", brocken.rotation + Vector3(5, 7, 4), 0.85)
		_verblassen(brocken, 0.3, 0.55)
	_funken(pos, farbe.lightened(0.3), 30, 4.6)
	for i in 6:
		var versatz := Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.6), randf_range(-0.4, 0.4))
		var mi := _teil(Stil3D.kugel(0.3), Color(0.55, 0.52, 0.62), pos + versatz)
		mi.scale = Vector3.ONE * 0.4
		var tween := create_tween().set_parallel(true)
		tween.tween_property(mi, "scale", Vector3.ONE * randf_range(1.6, 2.4), 0.6).set_ease(Tween.EASE_OUT)
		tween.tween_property(mi, "global_position", pos + versatz + Vector3(0, 0.8, 0), 0.6)
		_verblassen(mi, 0.6)
	_funken(pos, Color("ffd25a"), 18, 3.0)
	if buehne != null:
		buehne.stoss(1.0)


## Auftritt: Ein Gegner schlägt auf — Staubring und Staubwölkchen ringsum,
## so breit wie sein Körper.
func landung(boden: Vector3, breite: float) -> void:
	var weit := clampf(breite, 0.6, 3.2)
	_ring(boden, Color(0.75, 0.66, 0.55), weit * 1.1)
	for i in 8:
		var winkel := TAU * i / 8.0 + randf_range(-0.3, 0.3)
		var richtung := Vector3(cos(winkel), 0, sin(winkel) * 0.6)
		var start := boden + richtung * weit * 0.3 + Vector3(0, 0.1, 0)
		var mi := _teil(Stil3D.kugel(0.16), Color(0.6, 0.54, 0.47), start)
		mi.scale = Vector3.ONE * 0.5
		var tween := create_tween().set_parallel(true)
		tween.tween_property(mi, "scale", Vector3.ONE * randf_range(1.2, 1.9), 0.45).set_ease(Tween.EASE_OUT)
		tween.tween_property(mi, "global_position", start + richtung * weit * 0.45 + Vector3(0, 0.22, 0), 0.45) \
			.set_ease(Tween.EASE_OUT)
		_verblassen(mi, 0.45)


## Licht des Boss-Tods (Ringe, Säule, Funken): warmes Gold nach dem Rot des Kampfs.
const BOSS_TOD_FARBE := Color("ffd9a0")
## So oft steigt ein Ring auf, während der Boss noch wankt.
const BOSS_TOD_RINGE := 3


## Boss-Tod: eigene Inszenierung statt der Rauchwolke (die Bühne lässt die
## Figur dazu wanken und lange zerfallen, KampfBuehne3D._boss_tod_takt).
## Zum Schlag Lichtblitz und Bodenwelle; während der Boss wankt, steigen
## Ringe und Funken auf; zum Zerfall (nach `zerfall_nach` s) Lichtsäule,
## Funkenregen und Rauch. Dieselben Bausteine wie beim Phasenwechsel; die
## Kamerastöße beachten Settings.bildschirm_wackeln (KampfBuehne3D.stoss).
func boss_tod(pos: Vector3, zerfall_nach: float) -> void:
	var boden := Vector3(pos.x, 0.05, pos.z)
	Sfx.play(&"boss_tod")
	_licht(pos, Color(1.0, 0.9, 0.8), 6.0, 0.5)
	_kugel(pos, Color(1.0, 0.95, 0.85), 2.4, 0.22)
	_bodenwelle(boden, PHASE_FARBE)
	_funken(pos, PHASE_FARBE, 30, 3.5)
	if buehne != null:
		buehne.stoss(2.4)
	var schritt := zerfall_nach / (BOSS_TOD_RINGE + 1)
	var ablauf := create_tween()
	for i in BOSS_TOD_RINGE:
		ablauf.tween_interval(schritt)
		ablauf.tween_callback(func() -> void:
			_ring(boden, BOSS_TOD_FARBE, 2.0 + 0.5 * i, true)
			_funken(pos, BOSS_TOD_FARBE, 14, 2.0, Vector3(0, 2.5, 0))
			_licht(pos, PHASE_FARBE, 2.5, 0.25))
	ablauf.tween_interval(schritt)
	ablauf.tween_callback(func() -> void:
		_licht(pos, BOSS_TOD_FARBE, 6.0, 0.7)
		_saeule(boden, BOSS_TOD_FARBE, 1.3)
		_saeule(boden, Color.WHITE, 0.6)
		_bodenwelle(boden, BOSS_TOD_FARBE)
		_funken(pos, BOSS_TOD_FARBE, 40, 4.5, Vector3(0, 1.5, 0), 0.06)
		tod(pos)
		if buehne != null:
			buehne.stoss(1.8))

# --- Bausteine (alle selbst-aufräumend) -------------------------------------------

func _material(farbe: Color) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = VFX_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("farbe", farbe)
	return mat


func _teil(mesh: Mesh, farbe: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(farbe)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	return mi


## Ausblenden + Aufräumen eines Effekt-Teils.
func _verblassen(mi: MeshInstance3D, dauer: float, verzoegerung := 0.0) -> Tween:
	var mat: ShaderMaterial = mi.material_override
	var tween := create_tween()
	tween.tween_interval(verzoegerung)
	tween.tween_method(func(a: float) -> void: mat.set_shader_parameter("staerke", a), 1.0, 0.0, dauer)
	tween.tween_callback(mi.queue_free)
	return tween


func _kugel(pos: Vector3, farbe: Color, groesse: float, dauer: float) -> void:
	var mi := _teil(Stil3D.kugel(0.5), farbe, pos)
	mi.scale = Vector3.ONE * 0.2
	var wachsen := create_tween()
	wachsen.tween_property(mi, "scale", Vector3.ONE * groesse, dauer).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_verblassen(mi, dauer)


func _implosion(pos: Vector3, farbe: Color) -> void:
	var mi := _teil(Stil3D.kugel(0.5), farbe, pos)
	mi.scale = Vector3.ONE * 1.6
	var schrumpfen := create_tween()
	schrumpfen.tween_property(mi, "scale", Vector3.ONE * 0.1, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_verblassen(mi, 0.2, 0.2)


func _ring(boden: Vector3, farbe: Color, groesse: float, aufsteigend := false) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.5
	var mi := _teil(torus, farbe, boden)
	mi.scale = Vector3.ONE * 0.5
	var tween := create_tween().set_parallel(true)
	tween.tween_property(mi, "scale", Vector3.ONE * groesse * 1.4, 0.5)
	if aufsteigend:
		tween.tween_property(mi, "global_position", boden + Vector3(0, 1.3, 0), 0.5)
	_verblassen(mi, 0.5)


func _saeule(boden: Vector3, farbe: Color, breite: float) -> void:
	var mi := _teil(Stil3D.zylinder(0.35 * breite, 0.45 * breite, 5.0), farbe, boden + Vector3(0, 2.5, 0))
	mi.scale = Vector3(0.2, 1.0, 0.2)
	var tween := create_tween()
	tween.tween_property(mi, "scale", Vector3.ONE, 0.12)
	_verblassen(mi, 0.45, 0.1)


func _schnitt(pos: Vector3) -> void:
	var mi := _teil(Stil3D.box(1.6, 0.06, 0.02), WAFFEN_FARBE, pos)
	mi.look_at(kamera.global_position if kamera != null else pos + Vector3.BACK)
	mi.rotate_object_local(Vector3.FORWARD, deg_to_rad(randf_range(25.0, 55.0) * (1 if randf() < 0.5 else -1)))
	mi.scale = Vector3(0.1, 1.0, 1.0)
	var tween := create_tween()
	tween.tween_property(mi, "scale", Vector3(1.0, 1.0, 1.0), 0.08)
	_verblassen(mi, 0.18, 0.06)


func _splitter(pos: Vector3, farbe: Color, anzahl := 7) -> void:
	for i in anzahl:
		var richtung := Vector3(randf_range(-1, 1), randf_range(-0.2, 1), randf_range(-1, 1)).normalized()
		var mi := _teil(Stil3D.prisma(0.12, 0.45, 0.12), farbe, pos)
		mi.look_at(pos + richtung, Vector3.UP if absf(richtung.y) < 0.95 else Vector3.RIGHT)
		mi.rotate_object_local(Vector3.RIGHT, -PI / 2.0)
		var tween := create_tween()
		tween.tween_property(mi, "global_position", pos + richtung * 1.1, 0.32).set_ease(Tween.EASE_OUT)
		_verblassen(mi, 0.32, 0.05)


## Aufleuchten: färbt Figur und Boden kurz in der Effektfarbe — aus dem
## festen Licht-Pool (das gerade schwächste Licht springt um).
func _licht(pos: Vector3, farbe: Color, energie: float, dauer := 0.3) -> void:
	if _lichter.is_empty():
		return
	var nr := 0
	for i in _lichter.size():
		if _lichter[i].light_energy < _lichter[nr].light_energy:
			nr = i
	var licht := _lichter[nr]
	var alt: Variant = _licht_tweens[nr]
	if alt != null and (alt as Tween).is_valid():
		(alt as Tween).kill()
	licht.light_color = farbe
	licht.light_energy = energie * LICHT_FAKTOR * Stil3D.PUNKTLICHT_AUSGLEICH
	licht.omni_range = LICHT_REICHWEITE
	licht.global_position = pos + Vector3(0, 0.6, 0.6)
	var tween := create_tween()
	tween.tween_property(licht, "light_energy", 0.0, dauer).set_ease(Tween.EASE_IN)
	_licht_tweens[nr] = tween


## Flache Druckwelle über den Boden (Krits, Schwächen).
func _bodenwelle(boden: Vector3, farbe: Color) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.46
	torus.outer_radius = 0.5
	var mi := _teil(torus, farbe, boden)
	mi.scale = Vector3(0.6, 0.2, 0.6)
	var tween := create_tween()
	tween.tween_property(mi, "scale", Vector3(4.0, 0.2, 4.0), 0.45).set_ease(Tween.EASE_OUT)
	_verblassen(mi, 0.45)


## Flammenzungen, die aus dem Boden schlagen (Feuer).
func _flammen(boden: Vector3, farbe: Color, gross := 1.0) -> void:
	for i in 6:
		var winkel := TAU * i / 6.0 + randf() * 0.5
		var stelle := boden + Vector3(cos(winkel), 0, sin(winkel)) * 0.45 * gross
		var mi := _teil(Stil3D.kegel(0.16 * gross, 0.6 * gross), farbe if i % 2 else Color("ffd25a"), stelle)
		mi.scale = Vector3(1.0, 0.1, 1.0)
		var tween := create_tween()
		tween.tween_interval(randf() * 0.08)
		tween.tween_property(mi, "scale", Vector3(1.0, randf_range(1.0, 1.6), 1.0), 0.14).set_ease(Tween.EASE_OUT)
		_verblassen(mi, 0.3, 0.12)


func _blitzstrahl(von: Vector3, nach: Vector3, farbe: Color) -> void:
	var punkte: Array[Vector3] = [von]
	for i in range(1, 6):
		var t := i / 6.0
		punkte.append(von.lerp(nach, t) + Vector3(randf_range(-0.35, 0.35), 0, randf_range(-0.35, 0.35)))
	punkte.append(nach)
	for i in punkte.size() - 1:
		var a := punkte[i]
		var b := punkte[i + 1]
		var mi := _teil(Stil3D.box(0.11, 0.11, a.distance_to(b)), farbe, (a + b) * 0.5)
		mi.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT)
		_verblassen(mi, 0.25)


func _funken(pos: Vector3, farbe: Color, menge: int, tempo: float, schwerkraft := Vector3(0, -6, 0),
		groesse := 0.045) -> void:
	menge = _budget(menge)
	if menge <= 0:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = menge
	p.lifetime = 0.6
	var mesh := SphereMesh.new()
	mesh.radius = groesse
	mesh.height = groesse * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	p.mesh = mesh
	p.material_override = _material(farbe)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = tempo * 0.5
	p.initial_velocity_max = tempo
	p.gravity = schwerkraft
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var kurve := Curve.new()
	kurve.add_point(Vector2(0, 1))
	kurve.add_point(Vector2(1, 0))
	p.scale_amount_curve = kurve
	add_child(p)
	p.global_position = pos
	p.emitting = true
	_budget_freigeben(p, menge)


## Partikel-Budget: liefert, wie viele Funken ein Ausbruch noch haben darf
## (über dem Budget ausgedünnt, mindestens ein paar, solange Platz ist).
func _budget(menge: int) -> int:
	var frei := PARTIKEL_BUDGET - _partikel_aktiv
	if frei <= 0:
		return 0
	var erlaubt := mini(menge, frei)
	if frei < PARTIKEL_BUDGET / 3:
		erlaubt = mini(erlaubt, maxi(4, menge / 3))
	_partikel_aktiv += erlaubt
	return erlaubt


## Gibt die Funken eines Ausbruchs nach seiner Lebenszeit frei (und räumt ihn auf).
## Schwache Referenz: der Ausbruch kann vorher mit seinem Projektil verschwinden;
## ein Tween der Effekt-Ebene (endet mit ihr, kein Aufruf ins Leere).
func _budget_freigeben(p: CPUParticles3D, menge: int) -> void:
	var ref: WeakRef = weakref(p)
	var tween := create_tween()
	tween.tween_interval(p.lifetime + 0.2)
	tween.tween_callback(func() -> void:
		_partikel_aktiv = maxi(0, _partikel_aktiv - menge)
		var knoten: Object = ref.get_ref()
		if knoten != null:
			(knoten as Node).queue_free())


## Projektil: leuchtender Kopf mit Band-Schweif (Schweif) statt einer
## Kugelkette; Zauber fliegen im Bogen und streuen ein paar Funken, Pfeile
## fliegen gerade mit schmalem hellem Schweif.
func _projektil(von: Vector3, nach: Vector3, farbe: Color, pfeil: bool) -> void:
	var mi := _teil(Stil3D.box(0.05, 0.05, 0.7) if pfeil else Stil3D.kugel(0.17), farbe, von)
	if pfeil:
		mi.look_at(nach, Vector3.UP)
	var schweif := Schweif.new(farbe.lerp(Color.WHITE, 0.35) if pfeil else farbe)
	schweif.kopf = mi
	schweif.kamera = kamera
	schweif.breite = 0.07 if pfeil else 0.34
	add_child(schweif)
	if not pfeil:
		var menge := _budget(14)
		if menge > 0:
			var funken := CPUParticles3D.new()
			funken.amount = menge
			funken.lifetime = 0.35
			funken.local_coords = false
			var kugel := SphereMesh.new()
			kugel.radius = 0.04
			kugel.height = 0.08
			kugel.radial_segments = 6
			kugel.rings = 3
			funken.mesh = kugel
			funken.material_override = _material(farbe.lerp(Color.WHITE, 0.3))
			funken.gravity = Vector3(0, -1.5, 0)
			funken.spread = 180.0
			funken.initial_velocity_min = 0.2
			funken.initial_velocity_max = 0.7
			var groesse := Curve.new()
			groesse.add_point(Vector2(0, 1))
			groesse.add_point(Vector2(1, 0))
			funken.scale_amount_curve = groesse
			var verlauf := Gradient.new()
			verlauf.set_color(0, Color(1, 1, 1, 1))
			verlauf.set_color(1, Color(1, 1, 1, 0))
			funken.color_ramp = verlauf
			mi.add_child(funken)
			_budget_freigeben(funken, menge)
	var bogen := von.lerp(nach, 0.5) + Vector3(0, 0.0 if pfeil else 0.8, 0)
	var fliegen := func(t: float) -> void:
		if is_instance_valid(mi):
			mi.global_position = von.lerp(bogen, t).lerp(bogen.lerp(nach, t), t)
	var tween := create_tween()
	tween.tween_method(fliegen, 0.0, 1.0, FLUGZEIT)
	tween.tween_callback(mi.queue_free)


# --- 2D: Party-Karten und Popups --------------------------------------------------

func _karten_effekt(ort: Dictionary, e: Dictionary, farbe: Color, stufe := 0) -> void:
	if ui == null:
		return
	var rect: Rect2 = ort["rect"]
	var art: StringName = e.get("art", &"")
	var schrift_punkt := rect.get_center() - Vector2(0, rect.size.y * 0.5 + 30 * stufe)
	if art in NUR_SCHRIFT:
		_popup(e, schrift_punkt)
		return
	if art in SCHADEN_ARTEN and not e.get("verfehlt", false):
		if art == &"waffe" and not e.get("fern", false):
			_krallen(rect)
		var karte: Control = ort.get("karte")
		if karte != null and is_instance_valid(karte):
			_karte_wackeln(karte, 1.6 if art == &"krit" else 1.0)
	if art == &"status" and int(e.get("status", -1)) == Enums.Status.GUARD:
		_karten_schild(rect, farbe)
	else:
		_karten_funken(rect, farbe, art == &"heilung")
	karten_blitz(rect, farbe)
	_popup(e, schrift_punkt)


## Funken über einer Party-Karte: fallen nach einem Treffer, steigen bei
## Heilung und Level-Up. `unter`: liegen unter diesem Knoten der Ebene (dem
## Ergebnisfenster) statt über allem.
func _karten_funken(rect: Rect2, farbe: Color, steigt: bool, unter: Node = null) -> void:
	var p := CPUParticles2D.new()
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 22
	p.lifetime = 0.55
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = rect.size * Vector2(0.4, 0.25)
	p.direction = Vector2.UP
	p.spread = 70.0
	p.initial_velocity_min = 60.0
	p.initial_velocity_max = 160.0
	p.gravity = Vector2(0, -60) if steigt else Vector2(0, 220)
	p.texture = _punkt_textur()
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.5
	var verlauf := Gradient.new()
	verlauf.set_color(0, Color(farbe, 1.0))
	verlauf.set_color(1, Color(farbe, 0.0))
	p.color_ramp = verlauf
	_auf_ebene(p, 40, unter)
	p.global_position = rect.get_center()
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.2).timeout.connect(p.queue_free)


## Verteidigen: ein Rundschild blendet kurz über der Karte auf und verblasst —
## dieselbe Form wie das Kopfzeichen, das eine 3D-Figur dafür trägt
## (KampfBuehne3D.zeichen_teile).
func _karten_schild(rect: Rect2, farbe: Color) -> void:
	var groesse := minf(rect.size.y * 0.6, 60.0)
	var kreis := PackedVector2Array()
	for i in 24:
		kreis.append(Vector2.from_angle(TAU * i / 24.0) * 0.5)
	var hell := farbe.lerp(Color.WHITE, 0.7)
	var schild := Node2D.new()
	for lage: Array in [[1.12, Color(Stil3D.KONTUR, 0.9)], [1.0, hell], [0.76, farbe], [0.28, hell]]:
		var flaeche := Polygon2D.new()
		flaeche.polygon = kreis
		flaeche.scale = Vector2.ONE * groesse * float(lage[0])
		flaeche.color = lage[1]
		schild.add_child(flaeche)
	_auf_ebene(schild, 41, null)
	schild.global_position = rect.get_center()
	schild.scale = Vector2.ONE * 0.5
	var tween := schild.create_tween()
	tween.tween_property(schild, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.2)
	tween.tween_property(schild, "modulate:a", 0.0, 0.3)
	tween.tween_callback(schild.queue_free)


## Kurzes farbiges Aufleuchten über einer Party-Karte (Treffer, Heilung,
## Level-Up).
func karten_blitz(rect: Rect2, farbe: Color, dauer := 0.3, deckkraft := 0.28, unter: Node = null) -> void:
	if ui == null:
		return
	var blitz := ColorRect.new()
	blitz.color = Color(farbe, deckkraft)
	blitz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_auf_ebene(blitz, 39, unter)
	blitz.global_position = rect.position
	blitz.size = rect.size
	var tween := blitz.create_tween()
	tween.tween_property(blitz, "color:a", 0.0, dauer)
	tween.tween_callback(blitz.queue_free)


## Hängt einen 2D-Effekt in die Ebene: über der Kampf-Oberfläche (z) oder —
## steht ein Fenster darüber — direkt unter diesem Fenster.
func _auf_ebene(knoten: CanvasItem, z: int, unter: Node) -> void:
	ui.add_child(knoten)
	if unter != null and is_instance_valid(unter) and unter.get_parent() == ui:
		ui.move_child(knoten, unter.get_index())
	else:
		knoten.z_index = z


## Level-Up (Sieg-Fenster): die Karte des aufgestiegenen Helden leuchtet
## zweimal golden auf, Funken steigen auf — unter dem Ergebnisfenster `unter`.
func aufstieg(rect: Rect2, unter: Node = null) -> void:
	if ui == null:
		return
	var gold: Color = Stil3D.PAL["glut"]
	karten_blitz(rect, gold, 0.45, 0.5, unter)
	_karten_funken(rect, gold, true, unter)
	var zweites := create_tween()
	zweites.tween_interval(0.45)
	zweites.tween_callback(func() -> void:
		karten_blitz(rect, gold, 0.7, 0.4, unter))


## Drei Krallenspuren quer über die Karte (Nahkampftreffer auf Helden).
func _krallen(rect: Rect2) -> void:
	var mitte := rect.get_center()
	for i in 3:
		var linie := Line2D.new()
		linie.width = 5.0
		linie.default_color = Color(1.0, 0.92, 0.85)
		linie.begin_cap_mode = Line2D.LINE_CAP_ROUND
		linie.end_cap_mode = Line2D.LINE_CAP_ROUND
		var versatz := Vector2((i - 1) * 22.0, 0)
		linie.add_point(mitte + versatz + Vector2(-38, -30))
		linie.add_point(mitte + versatz + Vector2(26, 30))
		linie.z_index = 41
		ui.add_child(linie)
		linie.scale = Vector2.ONE
		var tween := linie.create_tween()
		tween.tween_property(linie, "width", 1.0, 0.3).set_delay(0.05 + i * 0.03)
		tween.parallel().tween_property(linie, "modulate:a", 0.0, 0.3).set_delay(0.05 + i * 0.03)
		tween.tween_callback(linie.queue_free)


## Karte kurz schütteln (Rotation — Container setzen die Position zurück).
## Wie der Kamerastoß nur mit Settings.bildschirm_wackeln.
func _karte_wackeln(karte: Control, staerke := 1.0) -> void:
	if not Settings.bildschirm_wackeln:
		return
	karte.pivot_offset = karte.size * 0.5
	var tween := karte.create_tween()
	for winkel in [3.0, -3.0, 2.0, -1.0, 0.0]:
		tween.tween_property(karte, "rotation", deg_to_rad(winkel * staerke), 0.04)


## Weicher runder Lichtpunkt für 2D-Partikel (statt harter Quadrate).
static func _punkt_textur() -> GradientTexture2D:
	if _punkt_tex == null:
		var verlauf := Gradient.new()
		verlauf.set_color(0, Color(1, 1, 1, 1))
		verlauf.set_color(1, Color(1, 1, 1, 0))
		verlauf.add_point(0.45, Color(1, 1, 1, 0.85))
		_punkt_tex = GradientTexture2D.new()
		_punkt_tex.gradient = verlauf
		_punkt_tex.fill = GradientTexture2D.FILL_RADIAL
		_punkt_tex.fill_from = Vector2(0.5, 0.5)
		_punkt_tex.fill_to = Vector2(1.0, 0.5)
		_punkt_tex.width = 32
		_punkt_tex.height = 32
	return _punkt_tex


func _bildpunkt(pos: Vector3) -> Vector2:
	if kamera == null:
		return Vector2.ZERO
	return kamera.unproject_position(pos + Vector3(0, 0.7, 0))


## Große Texte über dem Ziel: „SEHR EFFEKTIV!“, „resistent — halbe Wirkung“, „KRITISCH!“, „Block!“.
## Kleiner (18 px) die Schrift für Geschehenes ohne Zahl: Name eines
## angelegten Leidens, „widersteht“, „ausgewichen“.
func _popup(e: Dictionary, punkt: Vector2) -> void:
	var text := ""
	var farbe := Color.WHITE
	var groesse := 20
	match e.get("art"):
		&"element":
			var faktor := float(e.get("faktor", 1.0))
			if faktor > 1.0:
				text = Loc.pick("SEHR EFFEKTIV!", "SUPER EFFECTIVE!")
				farbe = UiTheme.GOLD
				groesse = 26
			elif faktor < 1.0:
				text = Loc.pick("resistent — halbe Wirkung", "resistant — half effect")
				farbe = Color(0.7, 0.72, 0.82)
				groesse = 18
		&"krit":
			if e.get("vernichtend", false):
				text = Loc.pick("VERNICHTEND!", "DEVASTATING!")
				farbe = Color("ff4a3a")
				groesse = 32
			elif e.get("voll", false):
				text = Loc.pick("VOLLTREFFER!", "FULL HIT!")
				farbe = UiTheme.GOLD
				groesse = 32
			elif e.get("schwach", false):
				text = Loc.pick("SCHWACHSTELLE!", "WEAK SPOT!")
				farbe = Color("7fe8ff")
				groesse = 24
			else:
				text = Loc.pick("KRITISCH!", "CRITICAL!")
				farbe = Color("ff9a3a")
				groesse = 26
		&"block":
			text = Loc.pick("Block!", "Block!")
			farbe = ABWEHR_FARBE
		&"luecke":
			text = Loc.pick("RÜSTUNGSLÜCKE!", "ARMOR GAP!")
			farbe = UiTheme.GOLD
			groesse = 20
		&"widerstand":
			text = Loc.pick("widersteht", "resists")
			farbe = ABWEHR_FARBE
			groesse = 18
		&"ausweichen":
			text = Loc.pick("ausgewichen", "dodged")
			farbe = ABWEHR_FARBE
			groesse = 18
		&"status", &"zustand":
			var status := int(e.get("status", -1))
			if int(e.get("schild", 0)) > 0:
				text = Loc.pick("Schild %d", "Shield %d") % int(e["schild"])
				farbe = SCHILD_FARBE
				groesse = 22
			elif status in LEIDEN_MIT_NAMEN:
				text = Battle.status_display_name(status as Enums.Status)
				# Statusfarbe, aufgehellt: die dunklen Töne (Fluch, Verstummt)
				# wären als kleine Schrift vor der Halle schwer zu lesen.
				farbe = (STATUS_FARBEN.get(status, MAGIE_FARBE) as Color).lerp(Color.WHITE, 0.3)
				groesse = 18
	if text.is_empty() or ui == null:
		return
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", groesse)
	label.add_theme_color_override("font_color", farbe)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.08, 0.95))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 45
	ui.add_child(label)
	label.reset_size()
	label.pivot_offset = label.size * 0.5
	var start := punkt - label.size * 0.5 - Vector2(0, 24)
	label.global_position = start
	label.scale = Vector2.ONE * 0.4
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector2.ONE * 1.15, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.08)
	tween.tween_interval(0.5)
	tween.set_parallel(true)
	tween.tween_property(label, "global_position", start + Vector2(0, -28), 0.4)
	tween.tween_property(label, "modulate:a", 0.0, 0.4)
	tween.chain().tween_callback(label.queue_free)
