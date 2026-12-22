class_name KampfBuehne3D
extends Node3D
## 3D-Arena hinter der Kampf-Oberfläche (STIL-3D.md, Abschnitt 7c).
## Die UI bleibt Herr über Layout, Klicks und Tooltips: Jeder Gegner hat im
## Panel einen unsichtbaren Platzhalter. Seine 3D-Figur stellt sich jedes
## Bild genau darauf — Strahl durch den Fußpunkt des Platzhalters auf den
## Arena-Boden, Höhe = Platzhalterhöhe — und übernimmt dessen Animationen:
## scale-Puls » Ausfallschritt Richtung Kamera, rotation » Taumeln.
## Die Halle selbst (Säulen, Kulisse, Boden, Licht) baut KampfHalle; die
## Bühne tweent ihre Stimmung (Boss-Auftritt, Phasen) und spielt das
## Treffer-Feedback (Fresnel-Blitz, Squash, Hit-Stop, Kamera-Ruck). Jede
## Figur steht auf einem weichen Kontaktschatten; das Ziel der Zielwahl trägt
## einen Ring am Boden. Der Boss stirbt mit eigener Inszenierung.

const FOV := 38.0
## Steil genug, dass die Gegner-Panels (oberes Bilddrittel) den Boden VOR
## den Säulen treffen — sonst stehen die Figuren dahinter.
const KAMERA_POS := Vector3(0.0, 6.0, 8.5)
const KAMERA_ZIEL := Vector3(0.0, 0.2, -1.5)
## Treffer: kurzer Hit-Stop (nur Krit/Volltreffer) und Squash der Figur.
const HIT_STOP := 0.11
const QUETSCH_DAUER := 0.4
## Boss-Tod statt des schnellen Verpuffens: Der Boss steht noch einen
## Augenblick (der tödliche Treffer schlägt erst ein), wankt und glüht auf,
## dann zerfällt er langsam. Erst danach zeigt die Kampfszene das Ergebnis
## (boss_tod_rest).
## Gegner stehen größer auf der Bühne als ihr Platz in der Oberfläche (Helden
## nicht). Passt die Reihe so nicht, wachsen sie nur so weit, wie Platz ist
## (_reihe_eng); Deckel und Rahmung begrenzen sie zusätzlich.
const GEGNER_GROESSE := 1.32
const WUCHS_STUFEN: Array[float] = [GEGNER_GROESSE, 1.24, 1.16, 1.08, 1.0]
const DECKEL_LUFT := 4.0  ## Abstand des Scheitels zum Meldungsfenster
## Große Bosse füllen den Platz darunter nach ihren Eckpunkten; so viel Luft
## (Faktor) bleibt fürs Atmen und Wippen.
const BOSS_LUFT := 1.03
## So weit (Bildpunkte bei 720 Zeilen) rückt ein großer Boss höchstens nach
## hinten, damit seine vorderen Füße nicht im Schild stehen (_bosse_heben). In
## höheren Bildern wird er größer und rückt um die halbe Mehrhöhe weiter.
const HEBEN_MAX := 40.0
## Treffer: jeder Schlag hält die Figur kurz an, ein kritischer länger.
const HIT_STOP_KURZ := 0.045
## Ein fallender Gegner schwillt kurz an, ehe er zerplatzt (Sekunden).
const PLATZ_VORLAUF := 0.22
## So lange wartet ein gefallener Gegner auf zerplatzen(), ehe er einfach
## verblasst (der tödliche Treffer soll erst noch zu sehen sein).
const PLATZ_GEDULD := 1.6
const BOSS_TOD_VORLAUF := 0.25
const BOSS_TOD_WANKEN := 0.95
const BOSS_TOD_ZERFALL := 0.75
## Kontaktschatten und Zielring liegen knapp über den Bodenplatten und dem
## Siegel (KampfHalle._boden); Durchmesser je Einheit Körperbreite.
const BODEN_HOEHE := 0.125
const SCHATTEN_BREITE := 1.35
const ZIELRING_BREITE := 1.2
## Der Zielring bleibt dezent: nie größer, auch unter breiten Schwingen.
const ZIELRING_MAX := 1.9

## Treffer-Blitz: farbiger Fresnel-Rand statt Vollfarbe (die Figur bleibt
## lesbar), dazu ein schwacher Kern. Ein Material je Figur, wiederverwendet.
const BLITZ_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_back, shadows_disabled, depth_draw_never;
uniform vec4 farbe : source_color = vec4(1.0, 0.3, 0.3, 0.0);
void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rand = smoothstep(0.2, 0.85, f);
	ALBEDO = farbe.rgb * farbe.a * (0.14 + rand * 1.9);
}
"""

static var _blitz_shader: Shader

var _kamera: Camera3D
## Schlüssel » {"ph": Control, "fig": Node3D, "basis": Vector3, "lebt": Callable,
##             "tot": float, "phase": float, "teile": Array (Meshes ohne Hüllen),
##             "blitz_mat", "blitz_tween", "stopp", "quetsch",
##             "status" (Körperzeichen), "kopf"/"kopf_spalten"/"kopfreihe" (Kopfzeichen),
##             nur Gestalten großer Bosse: "oben"/"unten" (BossBau.masse),
##             "heben" und "sohle" (_bosse_heben), "gefolge" (Größenfaktor
##             eines Begleiters, _gefolge_messen)}
var _eintraege: Dictionary = {}
var _fackeln: Array[Node3D] = []
var _zeit := 0.0
## Optional: Figuren ragen nie über die Unterkante dieses Controls (Zugleiste).
var deckel: Control
## Boss-Auftritt: Unterkante der oberen Letterbox (Bildpunkte, 0 = keine;
## KampfUi.boss_banner setzt und tweent sie). Solange sie steht, rahmt die
## Bühne jede Figur nach ihrer echten Höhe (Umriss inkl. Krone/Geweih, ins Bild
## projiziert) so, dass sie ganz im freien Bildbereich darunter steht.
var rahmen_oben := 0.0
const RAHMEN_LUFT := 10.0
## Gegnerreihe zu eng (Figuren ragen über den Bildrand oder überlappen):
## Abstand der Figuren zum Bildrand beim Verkleinern (_breiten_faktoren).
const BREITE_RAND := 4.0
## Ab diesem Überlappungsanteil (der schmaleren von zwei Nachbarfiguren) gilt
## die Gegnerreihe als zu eng (_reihe_eng).
const UEBERLAPP_TOLERANZ := 0.3
## Wechsel mitten im Kampf (Teilung, Zerfall, Verstärkung, Umbruch der
## Reihe): Zeitkonstante (s), mit der die Platzbreite zum neuen Wert gleitet
## (nach ~3 · GLEIT_ZEIT angekommen).
const GLEIT_ZEIT := 0.12
## Glieder, die um die Figur kreisen (Orbit des Schleimgotts und des
## Todesmeisters): zählen wie der Bodenschmuck nicht zur Körperbreite.
const UMLAUF_GLIEDER := ["orbit"]
## Gemessen (_reihe_eng): die Gegnerreihe passt nicht — neu gemessen nur,
## wenn sich die Reihe ändert (Fingerabdruck _eng_abdruck).
var _eng := false
var _eng_abdruck: Array = []
## Vergrößerung der Gegner für diese Reihe (Ziel und gleitender Ist-Wert).
var _wuchs := GEGNER_GROESSE
var _wuchs_glatt := GEGNER_GROESSE
## Kampf-Effekte (Elemente, Treffer, Projektile) — siehe KampfEffekte.
var effekte: KampfEffekte
var _stoss := 0.0
var _ruck := Vector2.ZERO
## Halle (KampfHalle.bauen): Umgebung, Lichter, Siegel, Untergrund.
var _halle: Dictionary = {}
var _halle_knoten: Node3D  ## alles aus KampfHalle.bauen (boss_arena tauscht es aus)
var _grund_stil: Dictionary = {}  ## Stil aus aufbauen(), ohne spätere boss_arena
var _stil: Dictionary = {}
var _vignette: CanvasLayer
var _fackel_faktor := 1.0
var _boss_schluessel: Variant = null
var _boss_phase := 0
## Gleitender Lichtpunkt bei mehreren Boss-Körpern (_boss_spot_folgen).
var _boss_licht_ort: Variant = null
var _stimmung_tween: Tween
var _proben: Array[Node] = []
## Ein Schatten-Material für alle Figuren; der Zielring (ein Knoten) wandert
## unter das gewählte Ziel (ziel_markieren).
var _schatten_mat: ShaderMaterial
var _zielring: MeshInstance3D
var _ziel: Variant = null


## stil = BiomStil.fuer(biom) (leer = Wald), beim großen Boss
## BossArena.stil(…). Kennt die Szene den Boss erst später: boss_arena().
func aufbauen(stil: Dictionary = {}) -> void:
	_grund_stil = stil if not stil.is_empty() else BiomStil.fuer(Enums.Biome.FOREST)
	_stil = _grund_stil
	_halle_bauen()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	get_viewport().use_debanding = true  # dunkle Verläufe (Nebel, Lichtinsel) ohne Treppen
	_vignette = WeltMaterial.vignette(self, _vignette_staerke())
	_fackel_faktor = float(KampfHalle.stimmung(_stil, 0)["fackeln"])

	_kamera = Camera3D.new()
	_kamera.fov = FOV
	add_child(_kamera)
	_kamera.look_at_from_position(KAMERA_POS, KAMERA_ZIEL)
	_kamera.make_current()
	effekte = KampfEffekte.new()
	effekte.kamera = _kamera
	effekte.buehne = self
	add_child(effekte)
	_schatten_mat = WeltMaterial.material("blob", {"deckkraft": 0.5})
	_zielring = WeltMaterial.blob(1.0, WeltMaterial.material("blob", {"deckkraft": 0.8, "ring": 1.0}))
	_zielring.visible = false
	add_child(_zielring)
	_vorwaermen()


## Halle zu _stil unter einem eigenen Knoten; eine ältere weicht vorher
## (zwei WorldEnvironments gelten nicht zugleich).
func _halle_bauen() -> void:
	if is_instance_valid(_halle_knoten):
		if _stimmung_tween != null and _stimmung_tween.is_valid():
			_stimmung_tween.kill()  # hält Lichter der alten Halle
		remove_child(_halle_knoten)
		_halle_knoten.queue_free()
	_halle_knoten = Node3D.new()
	_halle_knoten.name = "Halle"
	add_child(_halle_knoten)
	_halle = KampfHalle.bauen(_halle_knoten, _stil)
	_fackeln = _halle["fackeln"]


func _vignette_staerke() -> float:
	return 0.55 + float(_stil.get("vignette_plus", 0.0))


## Arena eines großen Bosses nachträglich setzen (Koop-Gast: der Boss steht
## erst mit dem ersten Stand des Hosts fest); &"" = zurück zur Biom-Halle.
## Gleiche ID: nichts zu tun. Figuren und Effekte bleiben stehen.
func boss_arena(boss_id: StringName) -> void:
	if _halle.is_empty() or not is_inside_tree():
		return
	var neu := BossArena.stil(_grund_stil, boss_id)
	if StringName(neu.get("boss_id", &"")) == StringName(_stil.get("boss_id", &"")):
		return
	_stil = neu
	_halle_bauen()
	if not _proben.is_empty():
		_boss_lichter_vorwaermen()  # das Vorwärmen läuft noch
	((_vignette.get_child(0) as ColorRect).material as ShaderMaterial).set_shader_parameter("staerke",
		_vignette_staerke())
	_fackel_faktor = float(KampfHalle.stimmung(_stil, 0)["fackeln"])
	if _boss_phase > 0:
		_stimmung(KampfHalle.stimmung(_stil, _boss_phase), 0.6)


## Shader vorwärmen: Compatibility übersetzt einen Shader erst beim ersten
## Zeichnen — der erste Zauber, Treffer-Blitz, Schweif oder Goldglanz kostete
## sonst einen Hänger. Winzige Proben unter dem Arenaboden (verdeckt, aber
## gezeichnet), nach ein paar Bildern wieder weg.
func _vorwaermen() -> void:
	var ort := KampfHalle.MITTE + Vector3(0, -0.2, 0)
	if _blitz_shader == null:
		_blitz_shader = Shader.new()
		_blitz_shader.code = BLITZ_CODE
	var blitz_mat := ShaderMaterial.new()
	blitz_mat.shader = _blitz_shader
	var mats: Array[Material] = [Stil3D.gold(Stil3D.material(Stil3D.farbe("stein"), 0)),
		Schweif.material(Color.WHITE), WeltMaterial.material("funke"), WeltMaterial.material("saeule"),
		WeltMaterial.material("lichtfleck")]
	for mat in mats:
		var probe := MeshInstance3D.new()
		probe.mesh = Stil3D.box(0.02, 0.02, 0.02)
		probe.material_override = mat
		probe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(probe)
		probe.position = ort
		_proben.append(probe)
	_proben[0].material_overlay = blitz_mat
	# Kopfzeichen: eigener Shader ohne Tiefentest — die Probe läge sichtbar über
	# dem Boden, deshalb kleiner als ein Bildpunkt.
	var zeichen := MeshInstance3D.new()
	zeichen.mesh = zeichen_mesh(Enums.Status.GUARD)
	zeichen.material_override = _zeichen_material()
	add_child(zeichen)
	zeichen.position = ort
	zeichen.scale = Vector3.ONE * 0.001
	_proben.append(zeichen)
	_proben.append_array(effekte.vorwaermen(ort))
	_boss_lichter_vorwaermen()
	var aufraeumen := create_tween()
	aufraeumen.tween_interval(0.4)
	aufraeumen.tween_callback(func() -> void:
		for probe in _proben:
			if is_instance_valid(probe):
				probe.queue_free()
		_proben.clear()
		effekte.vorwaermen_ende()
		if _boss_phase == 0:  # Boss-Auftritt hat die Lichter schon übernommen
			(_halle["boss_spot"] as SpotLight3D).light_energy = 0.0
			(_halle["boss_rand"] as SpotLight3D).light_energy = 0.0)


## Boss-Spot und Randlicht kurz mitzählen lassen (Energie 0 zählt nicht, s.
## _vorwaermen).
func _boss_lichter_vorwaermen() -> void:
	for licht: SpotLight3D in [_halle["boss_spot"], _halle["boss_rand"]]:
		if licht.light_energy <= 0.0:
			licht.light_energy = KampfEffekte.VORWAERM_ENERGIE


## Figur an einen UI-Platzhalter binden. lebt() entscheidet über Verpuffen.
func anmelden(schluessel: Variant, platzhalter: Control, figur: Node3D, lebt: Callable) -> void:
	abmelden(schluessel)
	add_child(figur)
	# Figurteile auf die Figuren-Ebene: der rote Boss-Spot trifft nur die
	# Halle, das Randlicht nur die Figuren (KampfHalle.FIGUR_EBENE).
	for teil in figur.find_children("*", "GeometryInstance3D", true, false):
		(teil as GeometryInstance3D).layers = KampfHalle.FIGUR_EBENE
	# Bei Skala 1; Gestalten großer Bosse nach ihren Eckpunkten.
	var wahr := BossBau.masse(figur)
	var hoehe := maxf(0.3, PortraitStudio._umriss(figur).end.y if wahr.is_empty() else float(wahr["hoehe"]))
	var koerper: AABB = koerper_umriss(figur) if wahr.is_empty() else wahr["koerper"]
	figur.visible = false  # erst zeigen, wenn der Platzhalter Layout hat
	# Kontaktschatten: eigener Knoten am Boden (die Figur wippt, schwebt und
	# dreht sich darüber), so breit wie der Körper.
	var schatten := WeltMaterial.blob(1.0, _schatten_mat)
	schatten.visible = false
	add_child(schatten)
	# Teile für den Treffer-Blitz einmal merken (ohne Kontur-Hüllen; Status-
	# Teile kommen später dazu und blitzen nicht mit).
	var teile: Array[MeshInstance3D] = []
	var vorher: Array[Material] = []
	for mi in figur.find_children("*", "MeshInstance3D", true, false):
		if not Stil3D.ist_kontur((mi as MeshInstance3D).material_override):
			teile.append(mi)
			vorher.append((mi as MeshInstance3D).material_overlay)
	_eintraege[schluessel] = {"ph": platzhalter, "fig": figur, "hoehe": hoehe, "schatten": schatten,
		"basis": figur.scale, "koerper": koerper, "breite_faktor": 1.0, "platz_glatt": -1.0, "lebt": lebt, "tot": 0.0,
		"rueck": 0.0, "status": {}, "kopf": [] as Array[int], "kopf_spalten": 1, "kopfreihe": null,
		"phase": float(absi(hash(str(schluessel))) % 628) / 100.0, "teile": teile, "overlay": vorher,
		"blitz_mat": null, "blitz_tween": null, "stopp": 0.0, "quetsch": QUETSCH_DAUER,
		"aktion": -1.0, "treffer_t": -1.0, "phase_t": -1.0, "puls_alt": 1.0}
	if not wahr.is_empty():
		_eintraege[schluessel]["oben"] = wahr["oben"]
		_eintraege[schluessel]["unten"] = wahr["unten"]
	var gegner := 0
	for anderer: Dictionary in _eintraege.values():
		gegner += 0 if anderer.get("held", false) else 1
	KampfLeben.anlegen(_eintraege[schluessel], maxi(0, gegner - 1), figur.has_meta(&"held"))


## Ein Gegner ist gefallen: Die Figur schwillt kurz an und zerplatzt in Brocken
## (KampfEffekte.tod mit demselben Vorlauf — auch wenn die Figur inzwischen
## abgemeldet ist).
func zerplatzen(schluessel: Variant) -> void:
	var mitte: Variant = figur_mitte(schluessel)
	if mitte == null:
		return
	_eintraege[schluessel]["platz_t"] = 0.0
	effekte.tod(mitte, figur_farbe(schluessel))


## Hauptfarbe der Figur (Brocken beim Zerplatzen).
func figur_farbe(schluessel: Variant) -> Color:
	if not _eintraege.has(schluessel) or not is_instance_valid(_eintraege[schluessel]["fig"]):
		return Stil3D.farbe("stein_hell")
	return KampfLeben.hauptfarbe(_eintraege[schluessel]["fig"])


func abmelden(schluessel: Variant) -> void:
	if _eintraege.has(schluessel):
		for teil in ["fig", "schatten", "kopfreihe"]:
			var knoten: Variant = _eintraege[schluessel][teil]
			if is_instance_valid(knoten):
				(knoten as Node).queue_free()
		if _ziel != null and is_same(schluessel, _ziel):
			ziel_markieren(null)
		_eintraege.erase(schluessel)


func hat(schluessel: Variant) -> bool:
	return _eintraege.has(schluessel)


## Boss-Auftritt: die Halle dunkelt ab, Fackeln flackern herunter, rot-
## violettes Umgebungslicht, roter Spot auf den Boss — dazu Beben und
## zweimaliges Aufglühen. (Eine Kamerafahrt passt nicht: die Figuren stehen
## jedes Bild unter ihren UI-Plätzen, nur die Arena würde zoomen.)
## Mehrere Boss-Körper (Zwillinge): ein Aufruf für einen genügt, die übrigen
## erkennt die Bühne selbst (_ist_boss_koerper) und lässt sie mit aufglühen.
func boss_intro(schluessel: Variant) -> void:
	if not _eintraege.has(schluessel):
		return
	_boss_schluessel = schluessel
	_boss_phase = maxi(_boss_phase, 1)
	_stimmung(KampfHalle.stimmung(_stil, _boss_phase), 1.3)
	_aufgluehen(schluessel, true)


## Boss-Phasenwechsel: kurzer Lichtblitz (Spot und Umgebung schlagen hell-
## rot auf), dann färbt sich die Halle dauerhaft röter; Beben + Aufglühen
## wie beim Auftritt. Zeigt nur die Phase, nie eine Absicht.
func boss_phase(schluessel: Variant, phase: int) -> void:
	if not _eintraege.has(schluessel):
		return
	_boss_schluessel = schluessel
	_boss_phase = maxi(_boss_phase, maxi(2, phase))
	_eintraege[schluessel]["phase_t"] = 0.0  # Gliederpuppe: Phasen-Pose (nur Optik)
	_lichtblitz(BossArena.licht(_stil["leit"], 0.3) if _stil.has("leit") else Color(1.0, 0.8, 0.75), 0.8)
	_aufgluehen(schluessel)


## Lichtblitz der Halle (Phasenwechsel, Boss-Tod): Spot und Umgebung schlagen
## kurz hell auf, dann blendet die Halle in `dauer` s in die Stimmung der
## aktuellen Phase (_boss_phase; 0 = gewöhnliche Halle).
func _lichtblitz(farbe: Color, dauer: float) -> void:
	if _halle.is_empty():
		return
	var env: Environment = _halle["env"]
	var spot: SpotLight3D = _halle["spot"]
	if _stimmung_tween != null and _stimmung_tween.is_valid():
		_stimmung_tween.kill()
	var aufschlag := create_tween().set_parallel(true)
	aufschlag.tween_property(spot, "light_energy", 5.5, 0.06)
	aufschlag.tween_property(spot, "light_color", farbe, 0.06)
	aufschlag.tween_property(env, "ambient_light_energy", 1.0, 0.06)
	aufschlag.chain().tween_callback(func() -> void:
		_stimmung(KampfHalle.stimmung(_stil, _boss_phase), dauer))


## Boss-Körper dieses Kampfs: der Boss des Auftritts und jede weitere Figur
## mit Boss-Schmuck (Meta "boss_koerper": Zwillinge). Arme, Diener und Kokons
## tragen keinen und fallen wie gewöhnliche Gegner.
func _ist_boss_koerper(schluessel: Variant) -> bool:
	if _boss_schluessel == null or not _eintraege.has(schluessel):
		return false
	var fig: Variant = _eintraege[schluessel]["fig"]
	return is_same(schluessel, _boss_schluessel) \
		or (is_instance_valid(fig) and (fig as Node3D).has_meta(&"boss_koerper"))


## Lebende Boss-Körper außer `ohne` (Schlüssel).
func _lebende_bosse(ohne: Variant = null) -> Array:
	var liste := []
	for schluessel in _eintraege:
		if (ohne == null or not is_same(schluessel, ohne)) and _ist_boss_koerper(schluessel) \
				and bool(_eintraege[schluessel]["lebt"].call()):
			liste.append(schluessel)
	return liste


## Stirbt diese Figur mit der Boss-Inszenierung (statt zu verpuffen)? Dann
## spielt die Bühne Klang und Effekte selbst, sobald sie fällt. Nur der letzte
## Boss-Körper: solange ein anderer lebt, zerplatzt sie wie jeder Gegner und
## steht wieder da, sobald sie wieder lebt.
func stirbt_als_boss(schluessel: Variant) -> bool:
	return _ist_boss_koerper(schluessel) and _lebende_bosse(schluessel).is_empty()


## Sekunden, bis der gefallene Boss zerfallen ist (0 = kein Boss, einer lebt
## noch, oder alles vorbei) — so lange wartet das Ergebnisfenster.
func boss_tod_rest() -> float:
	if _boss_schluessel == null or not _lebende_bosse().is_empty():
		return 0.0
	var rest := 0.0
	for schluessel in _eintraege:
		if _ist_boss_koerper(schluessel) and not _schon_zerplatzt(_eintraege[schluessel]):
			rest = maxf(rest, BOSS_TOD_WANKEN + BOSS_TOD_ZERFALL
				- float(_eintraege[schluessel].get("abgang", -BOSS_TOD_VORLAUF)))
	return rest


## Gefallen, während ein anderer Boss-Körper noch lebte (zerplatzen bzw.
## Verblassen) — der Boss-Tod holt die Figur nicht zurück.
func _schon_zerplatzt(e: Dictionary) -> bool:
	return not e.has("abgang") and (e.has("platz_t") or float(e["tot"]) > 0.0)


## Ein Bild des Boss-Tods; liefert den Zerfall (0 = steht noch, 1 = weg).
## Beim Start: Klang, Lichtblitz und Effekte (KampfEffekte.boss_tod), die
## Halle kehrt aus der Boss-Stimmung zurück, die Figur glüht zweimal auf.
func _boss_tod_takt(schluessel: Variant, e: Dictionary, figur: Node3D, delta: float) -> float:
	var vorher := float(e.get("abgang", -BOSS_TOD_VORLAUF))
	var t := vorher + delta
	e["abgang"] = t
	if vorher < 0.0 and t >= 0.0:
		_boss_phase = 0
		_lichtblitz(Color(1.0, 0.92, 0.82), BOSS_TOD_WANKEN + BOSS_TOD_ZERFALL)
		_aufgluehen(schluessel)
		effekte.boss_tod(figur.global_position + Vector3(0, float(e["hoehe"]) * figur.scale.y * 0.5, 0),
			BOSS_TOD_WANKEN)
	# Langsam anlaufender Zerfall: erst sackt die Figur, dann löst sie sich auf.
	var zerfall := clampf((t - BOSS_TOD_WANKEN) / BOSS_TOD_ZERFALL, 0.0, 1.0)
	return zerfall * zerfall


## Markiert das Ziel der Zielwahl mit einem Ring am Boden unter seiner Figur
## (null = kein Ziel). farbe: Paletten-Name (Tastatur-Fokus bzw. Maus).
func ziel_markieren(schluessel: Variant, farbe := "fokus") -> void:
	_ziel = schluessel
	if schluessel != null:
		(_zielring.material_override as ShaderMaterial).set_shader_parameter("farbe", Stil3D.farbe(farbe))
	else:
		_zielring.visible = false


## Sonderpose einer Fähigkeit (KampfEffekte, Battle-Ereignis "faehigkeit"):
## Heulen, Panzer, Stachelpanzer, Segen, Woge, Ruf … ersetzt den Angriff
## dieses Zugs, wenn das Profil der Figur eine passende Pose kennt
## (Gliederpuppe.pose_fuer). Reine Anzeige — zeigt, was gerade gewirkt wird,
## nie eine Absicht.
func faehigkeit(schluessel: Variant, skill: String, form: int, zauber: bool) -> void:
	if not _eintraege.has(schluessel):
		return
	var e: Dictionary = _eintraege[schluessel]
	var fig: Node3D = e["fig"]
	var pose := Gliederpuppe.pose_fuer(String(fig.get_meta("anim", "")), skill, form, zauber)
	if pose.is_empty():
		return
	e["pose"] = pose
	e["pose_t"] = 0.0
	e["aktion"] = -1.0


## Zurück zur normalen Hallen-Stimmung (Co-op: neuer Kampf in derselben Szene).
func stimmung_normal() -> void:
	_boss_schluessel = null
	_boss_licht_ort = null
	_boss_phase = 0
	_stimmung(KampfHalle.stimmung(_stil, 0), 0.6)


## Stimmung der Halle weich überblenden (Werte aus KampfHalle.stimmung).
func _stimmung(werte: Dictionary, dauer: float) -> void:
	if _halle.is_empty():
		return
	if _stimmung_tween != null and _stimmung_tween.is_valid():
		_stimmung_tween.kill()
	var env: Environment = _halle["env"]
	var sonne: DirectionalLight3D = _halle["sonne"]
	var spot: SpotLight3D = _halle["spot"]
	var siegel: ShaderMaterial = _halle["siegel"]
	var untergrund: ShaderMaterial = _halle["untergrund"]
	var t := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	t.tween_property(env, "ambient_light_color", werte["ambient"], dauer)
	t.tween_property(env, "ambient_light_energy", werte["ambient_energie"], dauer)
	t.tween_property(sonne, "light_color", werte["sonne"], dauer)
	t.tween_property(sonne, "light_energy", werte["sonne_energie"], dauer)
	t.tween_property(spot, "light_color", werte["spot"], dauer)
	t.tween_property(spot, "light_energy", werte["spot_energie"], dauer)
	t.tween_property(self, "_fackel_faktor", werte["fackeln"], dauer)
	t.tween_property(_halle["boss_spot"], "light_energy", werte["boss_spot"], dauer * 0.7)
	t.tween_property(_halle["boss_rand"], "light_energy", werte["boss_rand"], dauer * 0.7)
	t.tween_method(func(c: Color) -> void: siegel.set_shader_parameter("farbe", c),
		siegel.get_shader_parameter("farbe"), werte["siegel"], dauer)
	t.tween_method(func(k: float) -> void: siegel.set_shader_parameter("staerke", k),
		float(siegel.get_shader_parameter("staerke")), werte["siegel_staerke"], dauer)
	t.tween_method(func(c: Color) -> void: untergrund.set_shader_parameter("schimmer", c),
		untergrund.get_shader_parameter("schimmer"), werte["schimmer"], dauer)
	_stimmung_tween = t


## Beben und zweimaliges Aufglühen des Bosses (Auftritt und Phasen); alle =
## auch die übrigen Boss-Körper.
func _aufgluehen(schluessel: Variant, alle := false) -> void:
	var koerper: Array = [schluessel]
	if alle:
		koerper.append_array(_lebende_bosse(schluessel))
	stoss(2.2)
	for k in koerper:
		blitz(k, false)
	var tween := create_tween()
	tween.tween_interval(0.55)
	tween.tween_callback(func() -> void:
		stoss(1.4)
		for k in koerper:
			blitz(k, false))


## Körpermitte einer Figur in der Welt (Ziel für Effekte und Projektile), null
## für verschwundene Gefallene. Wer gerade aufsteht oder erst erscheint, lebt
## schon, ist aber noch nicht zu sehen: Für ihn gilt sein Platz in Ruhe.
func figur_mitte(schluessel: Variant) -> Variant:
	if not _eintraege.has(schluessel):
		return null
	var e: Dictionary = _eintraege[schluessel]
	var figur: Node3D = e["fig"]
	if figur.visible:
		return figur.global_position + Vector3(0, float(e["hoehe"]) * figur.scale.y * 0.5, 0)
	if not bool(e["lebt"].call()):
		return null
	var ruhe := _ruhelage(e, true)
	if ruhe.is_empty():
		return null
	var hoch := float(figur.get_meta("schwebt", 0.0)) + float(e["hoehe"]) * (e["basis"] as Vector3).y * 0.5
	return (ruhe[0] as Vector3) + Vector3(0, hoch * float(ruhe[1]), 0)


## Treffer: Figur weicht kurz von der Kamera weg (klingt in ~0.25 s ab) und
## wird gestaucht (Squash, federt in QUETSCH_DAUER aus).
func rueckstoss(schluessel: Variant, staerke := 1.0) -> void:
	if _eintraege.has(schluessel):
		_eintraege[schluessel]["rueck"] = maxf(float(_eintraege[schluessel]["rueck"]), staerke)
		_eintraege[schluessel]["quetsch"] = 0.0
		_eintraege[schluessel]["treffer_t"] = 0.0


## Hit-Stop: die getroffene Figur friert kurz ein (Krit länger) —
## lokal, nicht über Engine.time_scale (Netz-Timer und Tweens laufen weiter).
func trefferstopp(schluessel: Variant, dauer := HIT_STOP) -> void:
	if _eintraege.has(schluessel):
		_eintraege[schluessel]["stopp"] = maxf(float(_eintraege[schluessel]["stopp"]), dauer)


## Kamera-Ruck beim Treffer (Krit stärker): ein kurzer Stoß nach unten,
## federt sofort zurück — kein Wackeln.
func ruck(staerke := 1.0) -> void:
	if not Settings.bildschirm_wackeln:
		return
	var stoss_neu := Vector2(randf_range(-0.35, 0.35), -1.0).normalized() * 0.1 * staerke
	if stoss_neu.length() > _ruck.length():
		_ruck = stoss_neu


# --- Status-Anzeige an den Figuren ------------------------------------------------
# Solange eine Figur einen Zustand trägt, sieht man ihn (STIL-3D.md 7f) — in
# zwei Arten. Körperzeichen hängen an der Figur und wachsen mit ihr: Flammen
# (Brand), Blasen (Gift), Tropfen (Blutung), aufsteigende Funken
# (Regeneration), Eispanzer (gefroren), Sterne (betäubt), Blase (Schild).
# Kopfzeichen sind kleine Formen in der Statusfarbe, die als Reihe über dem
# Scheitel stehen — im Bild immer gleich groß, ob Ratte oder Boss. Betäubung,
# Brand, Gift, Blutung und Regeneration tragen beides: Ihre Sterne, Funken und
# Tropfen sind fein und verschwinden hinter breiten Hüten oder der Kopfreihe.
# Gezeigt wird nur, was die Figur trägt, nie eine Absicht.

## Körperzeichen: Teile an der Figur (_status_knoten).
const KOERPER_ZEICHEN: Array[Enums.Status] = [Enums.Status.STUN, Enums.Status.BURN,
	Enums.Status.POISON_DOT, Enums.Status.BLEED, Enums.Status.REGEN, Enums.Status.FROZEN,
	Enums.Status.SHIELD]
## Kopfzeichen in der Reihenfolge, in der sie über der Figur stehen (Leiden,
## Haltungen, Stärkungen) — derselbe Zustand steht so immer an derselben Stelle.
const KOPF_ZEICHEN: Array[Enums.Status] = [Enums.Status.STUN, Enums.Status.BURN, Enums.Status.POISON_DOT,
	Enums.Status.BLEED, Enums.Status.SCHWEIGEN, Enums.Status.EXHAUSTED,
	Enums.Status.MARKED, Enums.Status.CURSED, Enums.Status.WEAKEN, Enums.Status.ARMOR_BREAK,
	Enums.Status.MAGIE_BRUCH, Enums.Status.ELEMENT_SCHWAECHE, Enums.Status.SLOW,
	Enums.Status.DURCHNAESST, Enums.Status.AUS_DEM_TRITT,
	Enums.Status.GUARD, Enums.Status.PROTECT, Enums.Status.DECKUNG, Enums.Status.EISERNE_ABWEHR,
	Enums.Status.PROVOKATION, Enums.Status.REGEN, Enums.Status.MANA_REGEN,
	Enums.Status.ATK_UP, Enums.Status.DEF_UP, Enums.Status.MAGIE_SCHUTZ,
	Enums.Status.ELEMENT_SCHUTZ, Enums.Status.EILE, Enums.Status.FOCUS, Enums.Status.FIRST_STRIKE,
	Enums.Status.COUNTER, Enums.Status.THORNS, Enums.Status.ZORN, Enums.Status.ZAUBERSPIEGEL]
## Kein Dauerzeichen: Diese Einträge aus Enums.Status wirken beim Anwenden
## sofort (Lebensraub, Reinigen, Wiederbeleben, Entzaubern, Lebensgabe, Innere
## Ruhe, Manaraub) und hängen nie an einer Figur.
const OHNE_ZEICHEN: Array[Enums.Status] = [Enums.Status.LIFESTEAL, Enums.Status.CLEANSE,
	Enums.Status.REVIVE, Enums.Status.ENTZAUBERN, Enums.Status.LEBENSGABE,
	Enums.Status.INNERE_RUHE, Enums.Status.MANARAUB]

## Kopfzeichen im Bild (Bildpunkte): Kantenlänge eines Zeichens, kleinste
## Größe bei vielen Zeichen, Teilung (Abstand der Mitten in Zeichengrößen) und
## Luft zu Scheitel, Zugleiste und Bildrand.
const KOPF_PX := 36.0
const KOPF_PX_MIN := 15.0
const KOPF_TEILUNG := 1.1
const KOPF_LUFT := 4.0
## Der Scheitel wird leicht übermessen: Hüte und Hörner ragen zur Kamera und
## stehen im Bild höher als der gemessene Umriss.
const KOPF_SCHEITEL := 1.05
## So viele Zeichen stehen höchstens in einer Reihe (sie werden dafür
## kleiner), mehr verteilen sich auf zwei Reihen.
const KOPF_JE_REIHE := 8
## Platz der Reihe, wenn der Platzhalter keine Höchstbreite trägt (KampfUi
## setzt &"max_breite" in der Gegnerreihe): seine Breite plus diese Zugabe.
const KOPF_ZUGABE := 40.0

## Kopfzeichen sind aus Grundformen im Einheitsquadrat gebaut (Kantenlänge 1 =
## ein Zeichen) und zu einem Mesh je Zustand verschmolzen: dunkle Kontur um
## jedes Teil, darüber die Flächen. Ohne Tiefentest gezeichnet — sie liegen
## über Figur und Effekten, die Reihenfolge im Mesh ersetzt die Tiefe.
const ZEICHEN_RAND := 0.065
const ZEICHEN_WARN := Color("ff7a70")
const ZEICHEN_AUFHELLUNG := 0.3
## Töne eines Teils: Statusfarbe, deren heller Ton, dunkel (Augen, Fugen —
## ohne Kontur), Warnrot (Strich durch die Sprechblase).
const TON_FARBE := 0
const TON_HELL := 1
const TON_DUNKEL := 2
const TON_WARN := 3
const ZEICHEN_CODE := """
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, depth_draw_never, depth_test_disabled;
void fragment() {
	// Festes Licht von oben: Kugeln bleiben als Körper lesbar.
	ALBEDO = COLOR.rgb * (1.0 + 0.14 * NORMAL.y);
	ALPHA = COLOR.a;
}
"""

## Ein Mesh je Zustand und ein Material für alle Kopfzeichen — einmal gebaut,
## von allen Figuren und Kämpfen geteilt.
static var _zeichen_meshes: Dictionary = {}
static var _zeichen_mat: ShaderMaterial


## Hat dieser Zustand ein Dauerzeichen an der Figur (Körper- oder Kopfzeichen)?
static func hat_zeichen(id: int) -> bool:
	return id in KOERPER_ZEICHEN or id in KOPF_ZEICHEN


## Setzt die sichtbaren Zustände einer Figur (Liste von Enums.Status). Gebaut
## wird nur, was sich geändert hat: ein neues Körperzeichen, eine andere
## Kopfreihe. Bleiben die Zustände gleich, bleibt jeder Knoten, wie er ist.
func status_setzen(schluessel: Variant, ids: Array) -> void:
	if not _eintraege.has(schluessel):
		return
	var e: Dictionary = _eintraege[schluessel]
	var aktiv: Dictionary = e["status"]
	var gewuenscht := {}
	for id in ids:
		gewuenscht[int(id)] = true
	for id in aktiv.keys():
		if not gewuenscht.has(id):
			(aktiv[id] as Node3D).queue_free()
			aktiv.erase(id)
	for id in gewuenscht:
		if id in KOERPER_ZEICHEN and not aktiv.has(id):
			# Teile hängen an der Figur: Höhe in IHREN Maßstab umrechnen (große
			# Figuren tragen schon eine Eigen-Skalierung).
			var basis: Vector3 = e["basis"]
			var knoten := _status_knoten(id, float(e["hoehe"]) / maxf(0.01, basis.y))
			(e["fig"] as Node3D).add_child(knoten)
			aktiv[id] = knoten
	# Helden tragen keine Kopfzeichen (ihr Zustand steht auf der Karte).
	var kopf: Array[int] = []
	for id in KOPF_ZEICHEN:
		if gewuenscht.has(int(id)) and not e["held"]:
			kopf.append(int(id))
	if kopf != e["kopf"]:
		_kopfreihe_bauen(e, kopf)


## Kopfreihe einer Figur neu ordnen: Zeichen, die bleiben, behalten ihren
## Knoten und rücken nur an ihren Platz; ein neues springt kurz auf. Die Reihe
## ist ein eigener Knoten der Bühne (wie der Kontaktschatten) — _kopfreihe_stellen
## setzt sie jedes Bild über den Scheitel.
func _kopfreihe_bauen(e: Dictionary, kopf: Array[int]) -> void:
	var reihe: Node3D = e["kopfreihe"]
	if reihe == null:
		reihe = Node3D.new()
		reihe.visible = false
		add_child(reihe)
		e["kopfreihe"] = reihe
	var alt := {}
	for kind in reihe.get_children():
		var art := int(kind.get_meta("art"))
		if art in kopf:
			alt[art] = kind
		else:
			reihe.remove_child(kind)
			kind.queue_free()
	var spalten := kopf.size() if kopf.size() <= KOPF_JE_REIHE else ceili(kopf.size() / 2.0)
	for i in kopf.size():
		var zeichen: MeshInstance3D = alt.get(kopf[i])
		if zeichen == null:
			zeichen = MeshInstance3D.new()
			zeichen.mesh = zeichen_mesh(kopf[i])
			zeichen.material_override = _zeichen_material()
			zeichen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			zeichen.set_meta("art", kopf[i])
			reihe.add_child(zeichen)
			zeichen.scale = Vector3.ONE * 0.3
			zeichen.create_tween().tween_property(zeichen, "scale", Vector3.ONE, 0.22) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		# Zweite Reihe über der ersten, jede Reihe für sich mittig.
		@warning_ignore("integer_division")
		var zeile := i / spalten
		var in_zeile := mini(spalten, kopf.size() - zeile * spalten)
		zeichen.position = Vector3(((i % spalten) - (in_zeile - 1) * 0.5) * KOPF_TEILUNG,
			(zeile + 0.5) * KOPF_TEILUNG, 0.0)
	e["kopf"] = kopf
	e["kopf_spalten"] = maxi(1, spalten)


## Kopfreihe über den Scheitel der Figur stellen. Gerechnet wird im Bild: Die
## Zeichen sind immer gleich groß (bei vielen kleiner, damit die Reihe auf den
## Platz der Figur passt), bleiben unter der Zugleiste und im Bild und stehen
## dann an der Stelle der Welt, die genau dort erscheint. Je Bild nur diese
## eine Umrechnung — gebaut wird allein in status_setzen.
func _kopfreihe_stellen(e: Dictionary, figur: Node3D, ph: Control, skala: float) -> void:
	var reihe: Node3D = e["kopfreihe"]
	if reihe == null:
		return
	var anzahl: int = (e["kopf"] as Array).size()
	reihe.visible = figur.visible and anzahl > 0
	if not reihe.visible:
		return
	var bild := get_viewport().get_visible_rect().size
	var scheitel := figur.position + Vector3(0, float(e["hoehe"]) * KOPF_SCHEITEL * skala, 0)
	var punkt := _kamera.unproject_position(scheitel)
	var spalten := int(e["kopf_spalten"])
	var platz := float(ph.get_meta(&"max_breite", ph.size.x + KOPF_ZUGABE))
	var px := clampf((platz - 2.0 * KOPF_LUFT) / (spalten * KOPF_TEILUNG), KOPF_PX_MIN, KOPF_PX)
	var halb := spalten * px * KOPF_TEILUNG * 0.5
	var hoch := ceili(float(anzahl) / spalten) * px * KOPF_TEILUNG
	# Die Reihe folgt dem Kopf, bleibt aber in der Spalte ihres Platzes — so
	# überlappt sie nie die Reihe des Nachbarn (Figuren am Rand neigen sich im
	# Bild nach außen, große Köpfe ragen über den Platz).
	var mitte := (ph.get_global_transform() * (ph.size * 0.5)).x
	var spiel := maxf(0.0, platz * 0.5 - KOPF_LUFT - halb)
	var x := clampf(punkt.x, mitte - spiel, mitte + spiel)
	x = clampf(x, halb + KOPF_LUFT, maxf(halb + KOPF_LUFT, bild.x - halb - KOPF_LUFT))
	# Oben begrenzt der Bildrand — unter der Zugleiste deren Felder (die
	# Oberfläche liegt über der Bühne und würde die Zeichen verdecken).
	var oben := _deckel_unterkante(x - halb, x + halb) + KOPF_LUFT
	var unterkante := maxf(punkt.y - KOPF_LUFT, oben + hoch)
	var blick := _kamera.global_transform.basis
	var tiefe := (scheitel - _kamera.global_position).dot(-blick.z)
	var welt_pro_px := 2.0 * tiefe * tan(deg_to_rad(FOV * 0.5)) / bild.y
	reihe.global_transform = Transform3D(blick.scaled(Vector3.ONE * px * welt_pro_px),
		_kamera.project_position(Vector2(x, unterkante), tiefe))


## Bildrechteck der Kopfreihe einer Figur (ohne Fläche = keine zu sehen) —
## für Tests und Prüfwerkzeuge.
func kopfreihe_bild(schluessel: Variant) -> Rect2:
	if not _eintraege.has(schluessel):
		return Rect2()
	var e: Dictionary = _eintraege[schluessel]
	var reihe: Node3D = e["kopfreihe"]
	if reihe == null or not reihe.visible:
		return Rect2()
	var unten := _kamera.unproject_position(reihe.global_position)
	var px := unten.distance_to(_kamera.unproject_position(reihe.global_transform * Vector3.RIGHT))
	var spalten := int(e["kopf_spalten"])
	var breite := spalten * px * KOPF_TEILUNG
	var hoch := ceili(float((e["kopf"] as Array).size()) / spalten) * px * KOPF_TEILUNG
	return Rect2(unten.x - breite * 0.5, unten.y - hoch, breite, hoch)


## Unterkante dessen, was vom Deckel (Zugleiste) über dem Bildstreifen
## links–rechts steht: nur die Felder, die ihn wirklich überdecken (0 = nichts).
func _deckel_unterkante(links: float, rechts: float) -> float:
	if deckel == null or not is_instance_valid(deckel):
		return 0.0
	var felder: Array[Node] = deckel.get_children()
	if felder.is_empty():
		felder = [deckel]
	var unten := 0.0
	for knoten in felder:
		var feld := knoten as Control
		if feld == null or feld.is_queued_for_deletion() or not feld.is_visible_in_tree():
			continue
		var r := feld.get_global_rect()
		if rechts > r.position.x and links < r.end.x:
			unten = maxf(unten, r.end.y)
	return unten


static func _zeichen_material() -> ShaderMaterial:
	if _zeichen_mat == null:
		var shader := Shader.new()
		shader.code = ZEICHEN_CODE
		_zeichen_mat = ShaderMaterial.new()
		_zeichen_mat.shader = shader
		_zeichen_mat.render_priority = 1  # nach den Effekten: Funken verdecken kein Zeichen
	return _zeichen_mat


## Das Mesh eines Kopfzeichens (einmal gebaut, dann geteilt): je Ebene erst
## alle Konturen, dann die Flächen in Listenfolge. Farben stehen an den Ecken.
static func zeichen_mesh(id: int) -> ArrayMesh:
	if _zeichen_meshes.has(id):
		return _zeichen_meshes[id]
	var farbe: Color = KampfEffekte.STATUS_FARBEN.get(id, KampfEffekte.MAGIE_FARBE)
	# Aufgehellt: Die Halle zeichnet mit filmischer Tonwertkurve, die mittlere
	# Töne abdunkelt — die Statusfarbe soll im Bild als sie selbst ankommen.
	var toene: Array[Color] = [farbe.lerp(Color.WHITE, ZEICHEN_AUFHELLUNG), farbe.lerp(Color.WHITE, 0.8),
		Stil3D.KONTUR, ZEICHEN_WARN]
	var teile := zeichen_teile(id)
	var daten := {"ecken": PackedVector3Array(), "normalen": PackedVector3Array(),
		"farben": PackedColorArray(), "index": PackedInt32Array()}
	for ebene in 2:
		for teil: Array in teile:
			if int(teil[7]) == ebene and int(teil[6]) != TON_DUNKEL:
				_teil_dazu(daten, teil, Stil3D.KONTUR, ZEICHEN_RAND)
		for teil: Array in teile:
			if int(teil[7]) == ebene:
				_teil_dazu(daten, teil, toene[int(teil[6])], 0.0)
	var felder := []
	felder.resize(Mesh.ARRAY_MAX)
	felder[Mesh.ARRAY_VERTEX] = daten["ecken"]
	felder[Mesh.ARRAY_NORMAL] = daten["normalen"]
	felder[Mesh.ARRAY_COLOR] = daten["farben"]
	felder[Mesh.ARRAY_INDEX] = daten["index"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, felder)
	_zeichen_meshes[id] = mesh
	return mesh


## Hängt eine Grundform an die Mesh-Daten: flach in die Bildebene gelegt (die
## Normalen bleiben, damit eine Kugel rund wirkt), um `rand` nach außen
## vergrößert (Kontur), gedreht und verschoben.
static func _teil_dazu(daten: Dictionary, teil: Array, farbe: Color, rand: float) -> void:
	var form: StringName = teil[0]
	var a := float(teil[3])
	var b := float(teil[4])
	var mesh: PrimitiveMesh
	var vor := Basis.IDENTITY  # dreht die Form zur Kamera (Ring)
	var mitte := Vector2.ZERO  # um diesen Punkt wächst die Kontur
	var wuchs := Vector2.ONE
	match form:
		&"box":
			mesh = Stil3D.box(a, b, 0.1)
			wuchs = Vector2((a + 2.0 * rand) / a, (b + 2.0 * rand) / b)
		&"kreis":
			mesh = Stil3D.kugel(a, -1.0, 14)
			wuchs = Vector2.ONE * ((a + rand) / a)
		&"ring":
			var torus := TorusMesh.new()
			torus.inner_radius = a - b - rand
			torus.outer_radius = a + rand
			torus.rings = 20
			torus.ring_segments = 6
			mesh = torus
			vor = Basis(Vector3.RIGHT, PI * 0.5)
		_:
			# Dreieck (Spitze oben; _l/_r: rechter Winkel links/rechts unten).
			# Die Kontur wächst um den Inkreis-Mittelpunkt — überall gleich breit.
			var prisma := Stil3D.prisma(a, b, 0.1)
			var spitze := 0.5 if form == &"dreieck" else (0.0 if form == &"dreieck_l" else 1.0)
			prisma.left_to_right = spitze
			mesh = prisma
			var ecken: Array[Vector2] = [Vector2(-a * 0.5, -b * 0.5), Vector2(a * 0.5, -b * 0.5),
				Vector2((spitze - 0.5) * a, b * 0.5)]
			var seiten: Array[float] = [ecken[1].distance_to(ecken[2]), ecken[2].distance_to(ecken[0]), a]
			var umfang := seiten[0] + seiten[1] + seiten[2]
			mitte = (ecken[0] * seiten[0] + ecken[1] * seiten[1] + ecken[2] * seiten[2]) / umfang
			var inkreis := a * b / umfang
			wuchs = Vector2.ONE * ((inkreis + rand) / inkreis)
	var felder := mesh.get_mesh_arrays()
	var ecken_roh: PackedVector3Array = felder[Mesh.ARRAY_VERTEX]
	var normalen_roh: PackedVector3Array = felder[Mesh.ARRAY_NORMAL]
	var index_roh: PackedInt32Array = felder[Mesh.ARRAY_INDEX]
	var lage := Basis(Vector3.BACK, deg_to_rad(float(teil[5])))
	var ort := Vector3(float(teil[1]), float(teil[2]), 0.0)
	var ecken: PackedVector3Array = daten["ecken"]
	var normalen: PackedVector3Array = daten["normalen"]
	var farben: PackedColorArray = daten["farben"]
	var index: PackedInt32Array = daten["index"]
	var start := ecken.size()
	var linear := farbe.srgb_to_linear()
	for i in ecken_roh.size():
		var p := vor * ecken_roh[i]
		if rand > 0.0 and form != &"ring":
			p.x = mitte.x + (p.x - mitte.x) * wuchs.x
			p.y = mitte.y + (p.y - mitte.y) * wuchs.y
		p.z = 0.0
		ecken.append(lage * p + ort)
		normalen.append(lage * (vor * normalen_roh[i]))
		farben.append(linear)
	# Nur was zur Kamera zeigt (Ecken im Uhrzeigersinn): Rückseiten und die
	# flachgedrückten Seitenflächen fallen weg.
	for i in range(0, index_roh.size(), 3):
		var p0 := ecken[start + index_roh[i]]
		var p1 := ecken[start + index_roh[i + 1]]
		var p2 := ecken[start + index_roh[i + 2]]
		if (p1.x - p0.x) * (p2.y - p0.y) - (p1.y - p0.y) * (p2.x - p0.x) < -0.0000001:
			index.append(start + index_roh[i])
			index.append(start + index_roh[i + 1])
			index.append(start + index_roh[i + 2])
	daten["ecken"] = ecken
	daten["normalen"] = normalen
	daten["farben"] = farben
	daten["index"] = index


## Ein Teil eines Kopfzeichens: Form (&"box" Breite a × Höhe b · &"kreis"
## Radius a · &"dreieck"/&"dreieck_l"/&"dreieck_r" Breite a × Höhe b · &"ring"
## Außenradius a, Stärke b), Mitte x/y, Drehung in Grad (gegen den Uhrzeiger),
## Ton, Ebene (1 = liegt mit eigener Kontur über Ebene 0).
static func _t(form: StringName, x: float, y: float, a: float, b: float, grad := 0.0,
		ton := TON_FARBE, ebene := 0) -> Array:
	return [form, x, y, a, b, grad, ton, ebene]


## Teile als Gruppe um ihren Ursprung drehen, skalieren und verschieben.
static func _gruppe(teile: Array, dx: float, dy: float, grad := 0.0, skala := 1.0) -> Array:
	var aus: Array = []
	for teil: Array in teile:
		var p := Vector2(teil[1], teil[2]).rotated(deg_to_rad(grad)) * skala
		aus.append([teil[0], p.x + dx, p.y + dy, float(teil[3]) * skala, float(teil[4]) * skala,
			float(teil[5]) + grad, teil[6], teil[7]])
	return aus


## Symbol mit Pfeil rechts daneben: hoch = Stärkung, runter = Schwächung.
static func _mit_pfeil(symbol: Array, hoch: bool) -> Array:
	var pfeil := [_t(&"dreieck", 0.0, 0.11, 0.38, 0.28, 0.0, TON_HELL),
		_t(&"box", 0.0, -0.13, 0.15, 0.24, 0.0, TON_HELL)]
	return _gruppe(symbol, -0.17, 0.0, 0.0, 0.88) \
		+ _gruppe(pfeil, 0.3, 0.2 if hoch else -0.2, 0.0 if hoch else 180.0)


static func _schwert() -> Array:
	return [_t(&"box", 0.0, 0.1, 0.16, 0.5), _t(&"dreieck", 0.0, 0.43, 0.16, 0.16),
		_t(&"box", 0.0, -0.36, 0.11, 0.26), _t(&"box", 0.0, -0.2, 0.44, 0.11, 0.0, TON_HELL)]


static func _schild() -> Array:
	return [_t(&"box", 0.0, 0.2, 0.64, 0.38), _t(&"dreieck", 0.0, -0.2, 0.64, 0.46, 180.0),
		_t(&"kreis", 0.0, 0.1, 0.1, 0.0, 0.0, TON_HELL)]


static func _hut() -> Array:
	return [_t(&"dreieck", 0.0, 0.12, 0.5, 0.64), _t(&"box", 0.0, -0.26, 0.86, 0.14),
		_t(&"box", 0.0, -0.13, 0.4, 0.09, 0.0, TON_HELL)]


static func _kristall() -> Array:
	return [_t(&"dreieck", 0.0, 0.22, 0.56, 0.36), _t(&"dreieck", 0.0, -0.18, 0.56, 0.46, 180.0),
		_t(&"dreieck", -0.08, 0.2, 0.2, 0.2, 0.0, TON_HELL)]


static func _tropfen() -> Array:
	return [_t(&"kreis", 0.0, -0.12, 0.2, 0.0), _t(&"dreieck", 0.0, 0.14, 0.35, 0.36)]


## Die Teile des Kopfzeichens eines Zustands — jedes mit eigenem Umriss, damit
## es auch klein von den anderen zu unterscheiden ist:
## Stärkung/Schwächung eines Werts = Symbol + Pfeil (Schwert Angriff, Schild
## Rüstung, Hut Magie, Kristall Element); der Rest steht für sich.
static func zeichen_teile(id: int) -> Array:
	match id:
		Enums.Status.ATK_UP:
			return _mit_pfeil(_schwert(), true)
		Enums.Status.WEAKEN:
			return _mit_pfeil(_schwert(), false)
		Enums.Status.DEF_UP:
			return _mit_pfeil(_schild(), true)
		Enums.Status.ARMOR_BREAK:
			# Gesprungenes Schild: zwei Hälften, gegeneinander versetzt, dazwischen
			# der Riss.
			var links := [_t(&"box", -0.17, 0.2, 0.3, 0.38), _t(&"dreieck_l", -0.17, -0.2, 0.3, 0.46, 180.0)]
			var rechts := [_t(&"box", 0.17, 0.2, 0.3, 0.38), _t(&"dreieck_r", 0.17, -0.2, 0.3, 0.46, 180.0)]
			var riss := [_t(&"box", 0.03, 0.27, 0.07, 0.26, -24.0, TON_DUNKEL),
				_t(&"box", 0.02, 0.07, 0.07, 0.26, 28.0, TON_DUNKEL),
				_t(&"box", 0.03, -0.14, 0.07, 0.26, -22.0, TON_DUNKEL)]
			return _mit_pfeil(_gruppe(links, -0.04, 0.05, 5.0) + _gruppe(rechts, 0.05, -0.05, -5.0) + riss, false)
		Enums.Status.MAGIE_SCHUTZ:
			return _mit_pfeil(_hut(), true)
		Enums.Status.MAGIE_BRUCH:
			return _mit_pfeil(_hut(), false)
		Enums.Status.ELEMENT_SCHUTZ:
			return _mit_pfeil(_kristall(), true)
		Enums.Status.ELEMENT_SCHWAECHE:
			return _mit_pfeil(_kristall(), false)
		Enums.Status.EILE:
			# Vorlauf: zwei Pfeilspitzen nach rechts.
			return [_t(&"dreieck", -0.2, 0.0, 0.64, 0.42, -90.0), _t(&"dreieck", 0.21, 0.0, 0.64, 0.42, -90.0)]
		Enums.Status.SLOW:
			# Sanduhr.
			return [_t(&"dreieck", 0.0, 0.19, 0.54, 0.4, 180.0), _t(&"dreieck", 0.0, -0.19, 0.54, 0.4),
				_t(&"box", 0.0, 0.42, 0.7, 0.11, 0.0, TON_HELL), _t(&"box", 0.0, -0.42, 0.7, 0.11, 0.0, TON_HELL)]
		Enums.Status.SCHWEIGEN:
			# Durchgestrichene Sprechblase.
			return [_t(&"box", 0.0, 0.12, 0.86, 0.54, 0.0, TON_HELL),
				_t(&"dreieck_l", -0.16, -0.24, 0.26, 0.24, 180.0, TON_HELL),
				_t(&"box", 0.0, 0.03, 1.02, 0.13, 38.0, TON_WARN, 1)]
		Enums.Status.EXHAUSTED:
			# Zwei Schweißtropfen.
			return _gruppe(_tropfen(), -0.15, -0.1, 14.0, 1.2) + _gruppe(_tropfen(), 0.28, 0.2, -16.0, 0.7)
		Enums.Status.BURN:
			# Flamme mit drei Zungen und hellem Kern.
			return [_t(&"dreieck", -0.23, 0.02, 0.27, 0.44, 24.0), _t(&"dreieck", 0.23, 0.02, 0.27, 0.44, -24.0),
				_t(&"dreieck", 0.0, 0.2, 0.38, 0.62), _t(&"kreis", 0.0, -0.2, 0.31, 0.0),
				_t(&"dreieck", 0.0, -0.04, 0.2, 0.32, 0.0, TON_HELL), _t(&"kreis", 0.0, -0.24, 0.15, 0.0, 0.0, TON_HELL)]
		Enums.Status.POISON_DOT:
			# Giftblasen.
			return [_t(&"kreis", -0.15, -0.18, 0.27, 0.0), _t(&"kreis", 0.24, 0.04, 0.19, 0.0),
				_t(&"kreis", -0.04, 0.32, 0.13, 0.0), _t(&"kreis", -0.23, -0.1, 0.07, 0.0, 0.0, TON_HELL),
				_t(&"kreis", 0.19, 0.1, 0.05, 0.0, 0.0, TON_HELL)]
		Enums.Status.DURCHNAESST:
			# Tropfen über einer Wellenlinie (Blutung: ein großer Tropfen allein,
			# Erschöpft: zwei Tropfen, Mana-Fluss: zwei Wellen ohne Tropfen).
			var nass := [_t(&"box", -0.3, 0.0, 0.3, 0.13, 32.0), _t(&"box", -0.1, 0.0, 0.3, 0.13, -32.0),
				_t(&"box", 0.1, 0.0, 0.3, 0.13, 32.0), _t(&"box", 0.3, 0.0, 0.3, 0.13, -32.0)]
			return _gruppe(_tropfen(), 0.0, 0.2, 0.0, 1.05) + _gruppe(nass, 0.0, -0.34, 0.0, 1.15) \
				+ [_t(&"kreis", -0.07, 0.04, 0.05, 0.0, 0.0, TON_HELL)]
		Enums.Status.BLEED:
			# Ein großer Blutstropfen.
			return _gruppe(_tropfen(), 0.0, 0.0, 0.0, 1.6) + [_t(&"kreis", -0.12, -0.24, 0.07, 0.0, 0.0, TON_HELL)]
		Enums.Status.REGEN:
			# Heilkreuz.
			return [_t(&"box", 0.0, 0.0, 0.32, 0.88), _t(&"box", 0.0, 0.0, 0.88, 0.32),
				_t(&"box", 0.0, 0.0, 0.1, 0.56, 0.0, TON_HELL), _t(&"box", 0.0, 0.0, 0.56, 0.1, 0.0, TON_HELL)]
		Enums.Status.MANA_REGEN:
			# Zwei Wellen (Mana-Fluss).
			var welle := [_t(&"box", -0.3, 0.0, 0.3, 0.13, 32.0), _t(&"box", -0.1, 0.0, 0.3, 0.13, -32.0),
				_t(&"box", 0.1, 0.0, 0.3, 0.13, 32.0), _t(&"box", 0.3, 0.0, 0.3, 0.13, -32.0)]
			return _gruppe(welle, 0.0, 0.2) + _gruppe(welle, 0.0, -0.2)
		Enums.Status.FOCUS:
			# Zwei vierzackige Funken (groß und klein).
			var funke := [_t(&"dreieck", 0.0, 0.26, 0.27, 0.5), _t(&"dreieck", 0.0, -0.26, 0.27, 0.5, 180.0),
				_t(&"dreieck", 0.21, 0.0, 0.27, 0.42, -90.0), _t(&"dreieck", -0.21, 0.0, 0.27, 0.42, 90.0),
				_t(&"kreis", 0.0, 0.0, 0.1, 0.0, 0.0, TON_HELL)]
			return _gruppe(funke, -0.1, -0.08, 0.0, 0.84) + _gruppe(funke, 0.32, 0.3, 0.0, 0.4)
		Enums.Status.STUN:
			# Fünfzackiger Stern (wie die kreisenden Sterne am Kopf).
			var stern: Array = []
			for k in 5:
				stern += _gruppe([_t(&"dreieck", 0.0, 0.3, 0.32, 0.38)], 0.0, 0.0, 72.0 * k)
			stern.append(_t(&"kreis", 0.0, 0.0, 0.16, 0.0, 0.0, TON_HELL))
			return stern
		Enums.Status.MARKED:
			# Fadenkreuz.
			return [_t(&"ring", 0.0, 0.0, 0.36, 0.1), _t(&"box", 0.0, 0.4, 0.1, 0.22),
				_t(&"box", 0.0, -0.4, 0.1, 0.22), _t(&"box", 0.4, 0.0, 0.22, 0.1),
				_t(&"box", -0.4, 0.0, 0.22, 0.1), _t(&"kreis", 0.0, 0.0, 0.09, 0.0)]
		Enums.Status.CURSED:
			# Schädel.
			return [_t(&"kreis", 0.0, 0.1, 0.37, 0.0), _t(&"box", 0.0, -0.27, 0.38, 0.26),
				_t(&"kreis", -0.15, 0.08, 0.1, 0.0, 0.0, TON_DUNKEL), _t(&"kreis", 0.15, 0.08, 0.1, 0.0, 0.0, TON_DUNKEL),
				_t(&"box", -0.07, -0.31, 0.045, 0.17, 0.0, TON_DUNKEL), _t(&"box", 0.07, -0.31, 0.045, 0.17, 0.0, TON_DUNKEL)]
		Enums.Status.COUNTER:
			# Gekreuzte Klingen.
			return _gruppe(_schwert(), 0.0, 0.0, 42.0, 0.96) + _gruppe(_schwert(), 0.0, 0.0, -42.0, 0.96)
		Enums.Status.THORNS:
			# Umkehrpfeil: Schaden geht zurück.
			return [_t(&"box", -0.22, -0.08, 0.16, 0.72), _t(&"box", 0.0, 0.33, 0.6, 0.16),
				_t(&"box", 0.22, 0.14, 0.16, 0.3), _t(&"dreieck", 0.22, -0.2, 0.46, 0.36, 180.0)]
		Enums.Status.FIRST_STRIKE:
			# Blitz.
			return [_t(&"box", 0.02, 0.25, 0.21, 0.56, -30.0), _t(&"box", 0.0, 0.02, 0.46, 0.15),
				_t(&"dreieck", 0.05, -0.25, 0.27, 0.56, 150.0)]
		Enums.Status.ZORN:
			# Gehörntes Gesicht mit Zornfalte.
			return [_t(&"dreieck", -0.25, 0.3, 0.22, 0.38, 20.0), _t(&"dreieck", 0.25, 0.3, 0.22, 0.38, -20.0),
				_t(&"kreis", 0.0, -0.09, 0.37, 0.0),
				_t(&"box", -0.15, 0.0, 0.27, 0.085, -22.0, TON_DUNKEL), _t(&"box", 0.15, 0.0, 0.27, 0.085, 22.0, TON_DUNKEL),
				_t(&"box", 0.0, -0.25, 0.27, 0.075, 0.0, TON_DUNKEL)]
		Enums.Status.ZAUBERSPIEGEL:
			# Handspiegel.
			return [_t(&"box", 0.0, -0.34, 0.15, 0.32), _t(&"kreis", 0.0, 0.13, 0.36, 0.0),
				_t(&"kreis", 0.0, 0.13, 0.25, 0.0, 0.0, TON_HELL), _t(&"box", -0.02, 0.15, 0.3, 0.08, 45.0)]
		Enums.Status.AUS_DEM_TRITT:
			# Gekippter Kegel über der Standlinie: aus dem Gleichgewicht.
			return [_t(&"dreieck", 0.1, 0.06, 0.5, 0.74, -38.0), _t(&"box", 0.0, -0.4, 0.9, 0.11, 0.0, TON_HELL),
				_t(&"box", -0.34, 0.24, 0.26, 0.09, 24.0, TON_HELL), _t(&"box", -0.36, 0.0, 0.2, 0.09, 0.0, TON_HELL)]
		Enums.Status.PROVOKATION:
			# Wimpel.
			return [_t(&"box", -0.27, 0.0, 0.11, 0.98), _t(&"dreieck", 0.08, 0.23, 0.46, 0.6, -90.0)]
		Enums.Status.PROTECT:
			# Zinnenmauer (Schutzwall).
			return [_t(&"box", 0.0, -0.17, 0.9, 0.42), _t(&"box", -0.33, 0.17, 0.23, 0.28),
				_t(&"box", 0.0, 0.17, 0.23, 0.28), _t(&"box", 0.33, 0.17, 0.23, 0.28),
				_t(&"box", 0.0, -0.17, 0.9, 0.04, 0.0, TON_DUNKEL)]
		Enums.Status.DECKUNG:
			# Dach über einer Gestalt (gedeckt).
			return [_t(&"box", -0.2, 0.2, 0.6, 0.14, 35.0), _t(&"box", 0.2, 0.2, 0.6, 0.14, -35.0),
				_t(&"kreis", 0.0, -0.22, 0.18, 0.0, 0.0, TON_HELL)]
		Enums.Status.EISERNE_ABWEHR:
			# Turmschild mit Eisenbändern.
			return [_t(&"box", 0.0, 0.0, 0.62, 0.9), _t(&"box", 0.0, 0.22, 0.62, 0.1, 0.0, TON_HELL),
				_t(&"box", 0.0, -0.22, 0.62, 0.1, 0.0, TON_HELL), _t(&"kreis", 0.0, 0.0, 0.085, 0.0, 0.0, TON_HELL)]
		Enums.Status.GUARD:
			# Rundschild (Verteidigen).
			return [_t(&"kreis", 0.0, 0.0, 0.44, 0.0, 0.0, TON_HELL), _t(&"kreis", 0.0, 0.0, 0.33, 0.0),
				_t(&"kreis", 0.0, 0.0, 0.12, 0.0, 0.0, TON_HELL)]
	return []


## Körperzeichen eines Zustands (nur KOERPER_ZEICHEN): hängt an der Figur.
func _status_knoten(id: int, hoehe: float) -> Node3D:
	var n := Node3D.new()
	n.set_meta("art", id)
	match id:
		Enums.Status.BURN:
			for i in 3:
				var w := TAU * i / 3.0
				var flamme := _vfx_teil(n, Stil3D.kegel(0.09, 0.32), Color("ff8a2a"),
					Vector3(cos(w) * 0.32, 0.16, sin(w) * 0.32))
				flamme.set_meta("flackern", float(i))
		Enums.Status.POISON_DOT:
			n.add_child(_dauer_partikel(Color("8fe04a"), Vector3(0, hoehe * 0.5, 0), Vector3(0, 0.6, 0)))
		Enums.Status.BLEED:
			n.add_child(_dauer_partikel(Color("e0505e"), Vector3(0, hoehe * 0.6, 0), Vector3(0, -2.0, 0)))
		Enums.Status.REGEN:
			n.add_child(_dauer_partikel(Color("7dffa0"), Vector3(0, 0.1, 0), Vector3(0, 0.8, 0)))
		Enums.Status.FROZEN:
			for i in 6:
				var w := TAU * i / 6.0
				var kristall := _vfx_teil(n, Stil3D.prisma(0.16, hoehe * 0.7, 0.16), Color("7fe8ff"),
					Vector3(cos(w) * 0.3, hoehe * 0.3, sin(w) * 0.3))
				kristall.rotation = Vector3(sin(w) * 0.3, w, cos(w) * 0.3)
		Enums.Status.STUN:
			for i in 3:
				var w := TAU * i / 3.0
				_vfx_teil(n, Stil3D.kugel(0.06), Color("ffe45a"),
					Vector3(cos(w) * 0.28, hoehe * 0.9, sin(w) * 0.28))
			n.set_meta("kreisen", true)
		Enums.Status.SHIELD:
			var blase := _vfx_teil(n, Stil3D.kugel(maxf(0.55, hoehe * 0.6)),
				Color(0.5, 0.75, 1.0, 0.3), Vector3(0, hoehe * 0.5, 0))
			blase.set_meta("pulsieren", true)
	return n


func _vfx_teil(eltern: Node3D, mesh: Mesh, farbe: Color, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = effekte._material(farbe)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	eltern.add_child(mi)
	return mi


func _dauer_partikel(farbe: Color, pos: Vector3, schwerkraft: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 10
	p.lifetime = 0.9
	var mesh := SphereMesh.new()
	mesh.radius = 0.05
	mesh.height = 0.1
	mesh.radial_segments = 6
	mesh.rings = 3
	p.mesh = mesh
	p.material_override = effekte._material(farbe)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	p.direction = Vector3.UP
	p.spread = 30.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.3
	p.gravity = schwerkraft
	var kurve := Curve.new()
	kurve.add_point(Vector2(0, 1))
	kurve.add_point(Vector2(1, 0))
	p.scale_amount_curve = kurve
	p.position = pos
	return p


## Status-Teile animieren: Flammen flackern, Sterne kreisen, Blasen pulsieren.
func _status_beleben(e: Dictionary, _skala: float) -> void:
	for knoten: Node3D in e["status"].values():
		if knoten.get_meta("kreisen", false):
			knoten.rotation.y = _zeit * 3.0
		for kind in knoten.get_children():
			if kind is MeshInstance3D:
				if kind.has_meta("flackern"):
					var f := float(kind.get_meta("flackern"))
					kind.scale = Vector3(1.0, 0.8 + 0.35 * absf(sin(_zeit * 9.0 + f * 2.1)), 1.0)
				elif kind.get_meta("pulsieren", false):
					kind.scale = Vector3.ONE * (1.0 + 0.06 * sin(_zeit * 4.0))


## Kurzer Kamerastoß (Krits, schwere Treffer).
func stoss(staerke := 1.0) -> void:
	if not Settings.bildschirm_wackeln:
		return
	_stoss = maxf(_stoss, 0.18 * staerke)


## Treffer (rot) oder Heilung (grün): farbiger Fresnel-Rand um die Figur.
## Ein Material je Figur (beim ersten Blitz angelegt, danach wiederverwendet);
## Kontur-Hüllen blitzen nicht mit, eigene Overlays (Glanz der Strahlenden)
## kommen danach zurück — auch wenn Treffer schnell aufeinander folgen.
func blitz(schluessel: Variant, heilung: bool) -> void:
	if not _eintraege.has(schluessel):
		return
	var e: Dictionary = _eintraege[schluessel]
	if e["blitz_mat"] == null:
		if _blitz_shader == null:
			_blitz_shader = Shader.new()
			_blitz_shader.code = BLITZ_CODE
		var neu := ShaderMaterial.new()
		neu.shader = _blitz_shader
		e["blitz_mat"] = neu
	var mat: ShaderMaterial = e["blitz_mat"]
	var alt: Variant = e["blitz_tween"]
	if alt != null and (alt as Tween).is_valid():
		(alt as Tween).kill()
	var teile: Array[MeshInstance3D] = e["teile"]
	for mi in teile:
		if is_instance_valid(mi):
			mi.material_overlay = mat
	var grund := Color(0.45, 1.0, 0.55) if heilung else Color(1.0, 0.36, 0.24)
	var setzen := func(a: float) -> void:
		mat.set_shader_parameter("farbe", Color(grund.r, grund.g, grund.b, a))
	var vorher: Array[Material] = e["overlay"]
	var aufraeumen := func() -> void:
		for i in teile.size():
			if is_instance_valid(teile[i]):
				teile[i].material_overlay = vorher[i]
	setzen.call(1.0)
	var tween := create_tween()
	tween.tween_interval(maxf(0.0, float(e["stopp"])))  # hält während des Hit-Stops
	tween.tween_method(setzen, 1.0, 0.0, 0.34)
	tween.tween_callback(aufraeumen)
	e["blitz_tween"] = tween


func _process(delta: float) -> void:
	_zeit += delta
	var kamera_pos := _kamera.global_position
	_eng = _reihe_eng()
	# Beim Erscheinen sofort, mitten im Kampf (Teilung, Verstärkung) gleitend.
	_wuchs_glatt = _wuchs if _zeit < 1.0 else lerpf(_wuchs_glatt, _wuchs, 1.0 - exp(-delta / GLEIT_ZEIT))
	for schluessel in _eintraege.keys():
		var e: Dictionary = _eintraege[schluessel]
		# Erst untypisiert prüfen: eine typisierte Zuweisung einer schon
		# freigegebenen Instanz bricht _process ab (Fackeln, Kamerastoß, alle
		# späteren Figuren blieben stehen).
		if not is_instance_valid(e["ph"]) or not is_instance_valid(e["fig"]):
			abmelden(schluessel)
			continue
		var ph: Control = e["ph"]
		var figur: Node3D = e["fig"]
		if float(e["stopp"]) > 0.0:
			e["stopp"] = float(e["stopp"]) - delta  # Hit-Stop: Figur steht still
			continue
		var rect := ph.get_global_rect()
		var grund := _grund_skala(e, figur, rect, true, _wuchs_glatt) \
			if rect.size.y >= 2.0 and ph.is_visible_in_tree() else []
		if grund.is_empty():
			figur.visible = false
			(e["schatten"] as Node3D).visible = false
			if e["kopfreihe"] != null:
				(e["kopfreihe"] as Node3D).visible = false
			continue
		var boden: Vector3 = grund[0]
		var skala: float = grund[1]
		# Gegnerreihe zu eng (gemessen, _reihe_eng): Figur höchstens so breit
		# wie ihr Platz und ganz im Bild (_breite_im_bild).
		if ph.has_meta(&"max_breite"):
			e["breite_faktor"] = _breite_im_bild(e, figur, ph, boden, skala, delta)
			skala *= float(e["breite_faktor"])

		# Animationen des Platzhalters übernehmen.
		var puls := ph.scale.x
		var zur_kamera := Vector3(kamera_pos.x - boden.x, 0.0, kamera_pos.z - boden.z).normalized()
		e["rueck"] = maxf(0.0, float(e["rueck"]) - delta * 4.0)
		# Helden stehen vorn und blicken nach hinten: ihr Ausfallschritt geht
		# vom Bild weg, der Treffer schiebt sie zum Bild hin.
		var held: bool = e["held"]
		var zug := (puls - 1.0) * 2.4 - float(e["rueck"]) * 0.6
		var pos := boden + zur_kamera * (-zug if held else zug)
		var auf := KampfLeben.auftritt(e, delta)
		if held:
			pos += zur_kamera * auf.x * 1.2
		var lebendig: bool = e["lebt"].call()
		var wanken := 0.0
		var schwellen := 1.0
		if not lebendig and (e.has("abgang") or (not _schon_zerplatzt(e) and stirbt_als_boss(schluessel))):
			e["tot"] = _boss_tod_takt(schluessel, e, figur, delta)
			# Wanken: schwillt an, solange der Boss noch steht, und legt sich im Zerfall.
			var t := float(e["abgang"])
			if t > 0.0:
				wanken = sin(_zeit * 41.0) * 0.05 * skala * minf(1.0, t / BOSS_TOD_WANKEN) * (1.0 - float(e["tot"]))
		elif held or not KampfLeben.bewegt:
			e["tot"] = 0.0 if lebendig else minf(1.0, float(e["tot"]) + delta * 3.0)
			e.erase("abgang")
			if lebendig:
				e.erase("platz_t")
		else:
			# Ein gefallener Gegner bleibt stehen, bis zerplatzen() ihn holt: Er
			# schwillt an, zittert und ist dann auf einen Schlag weg.
			e.erase("abgang")
			if lebendig:
				e["tot"] = 0.0
				e.erase("platz_t")
				e.erase("warten")
			elif e.has("platz_t"):
				e["platz_t"] = float(e["platz_t"]) + delta
				if float(e["platz_t"]) >= PLATZ_VORLAUF:
					e["tot"] = 1.0
				else:
					var k := float(e["platz_t"]) / PLATZ_VORLAUF
					schwellen = 1.0 + 0.22 * k * k
					wanken = sin(_zeit * 70.0) * 0.06 * skala
			else:
				e["warten"] = float(e.get("warten", 0.0)) + delta
				if float(e["warten"]) >= PLATZ_GEDULD:
					e["tot"] = minf(1.0, float(e["tot"]) + delta * 3.0)
		# Gefallene Helden bleiben liegen, Gegner zerfallen.
		var kippen := float(e["tot"]) if held else 0.0
		var rest := 1.0 if held else 1.0 - float(e["tot"])
		figur.visible = rest > 0.01 and auf.y > 0.01
		var phase: float = e["phase"]
		var hoehe := (float(figur.get_meta("schwebt", 0.0))
			+ sin(_zeit * 2.2 + phase) * float(figur.get_meta("wippen", 0.0))) * skala
		var sprung := KampfLeben.huepfen(e, delta, not held and lebendig and e["aktion"] < 0.0
			and absf(puls - 1.0) < 0.01 and float(figur.get_meta("schwebt", 0.0)) <= 0.0
			and _boss_schluessel == null and float(e["auftritt"]) >= KampfLeben.AUFTRITT_DAUER)
		var fall := 0.0 if held else auf.x
		if not held and KampfLeben.bewegt and auf.z > 0.0 and not e.get("gelandet", false):
			e["gelandet"] = true
			var breit := maxf((e["koerper"] as AABB).size.x, (e["koerper"] as AABB).size.z) \
				* (e["basis"] as Vector3).x * skala
			effekte.landung(Vector3(pos.x, BODEN_HOEHE, pos.z), breit)
			stoss(0.9)
		figur.position = pos + Vector3(wanken, hoehe + (sprung.x + fall) * skala * float(e["hoehe"]), 0)
		_boden_zeichen(schluessel, e, figur, pos, skala * rest * auf.y)
		var basis: Vector3 = e["basis"]
		var s := basis * skala * puls * rest * maxf(auf.y, 0.001)
		var stauch := auf.z + sprung.y
		s *= Vector3(1.0 + stauch * 0.8, 1.0 - stauch, 1.0 + stauch * 0.8)
		var atem := KampfLeben.atem(e, _zeit, phase) if lebendig else Vector2.ZERO
		s *= Vector3(1.0 - atem.x * 0.5, 1.0 + atem.x, 1.0 - atem.x * 0.5) * schwellen
		var quetsch := float(figur.get_meta("quetschen", 0.0))
		if quetsch > 0.0 and lebendig:
			var q := sin(_zeit * 3.0 + phase) * quetsch
			s *= Vector3(1.0 - q * 0.5, 1.0 + q, 1.0 - q * 0.5)
		# Treffer-Squash: erst gestaucht, dann federnd zurück.
		if float(e["quetsch"]) < QUETSCH_DAUER:
			e["quetsch"] = float(e["quetsch"]) + delta
			var t := float(e["quetsch"])
			var qs := exp(-t * 9.0) * cos(t * 26.0) * 0.32
			s *= Vector3(1.0 + qs * 0.8, 1.0 - qs, 1.0 + qs * 0.8)
		figur.scale = s
		if figur.has_meta("boden_teile"):
			FigurenBau.boden_halten(figur, hoehe, s.y)  # Rang-Ringe, Boss-Siegel am Boden
		# Zur Kamera blicken; Figuren mit Meta "drehung" (Vierbeiner & Co.)
		# stehen in 3/4-Ansicht, jeweils zur Bildmitte gewandt.
		var seite := -1.0 if boden.x > 0.0 else 1.0
		var drehung := deg_to_rad(float(figur.get_meta("drehung", 0.0))) * seite
		_status_beleben(e, skala)
		var wurzel := Vector3.ZERO
		if figur.has_meta("glieder"):
			wurzel = _glieder_beleben(e, figur, puls, delta)
		var blickwinkel := atan2(kamera_pos.x - boden.x, kamera_pos.z - boden.z)
		if held:
			# Rücken zum Bild, leicht zur Mitte gedreht (3/4-Ansicht).
			drehung = PI - seite * deg_to_rad(28.0)
		figur.rotation = Vector3(wurzel.x + kippen * 1.45,
			blickwinkel + drehung + (1.0 - rest) * 6.0,
			-ph.rotation * 1.4 + wurzel.z + atem.y)
		KampfLeben.blinzeln(e, figur, delta, kippen > 0.5)
		_kopfreihe_stellen(e, figur, ph, skala * rest)
	var wackeln := Vector2.ZERO
	if _stoss > 0.0:
		_stoss = maxf(0.0, _stoss - delta)
		wackeln = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _stoss * 0.35
	_ruck *= exp(-delta * 22.0)
	_kamera.h_offset = wackeln.x + _ruck.x
	_kamera.v_offset = wackeln.y + _ruck.y
	# Fackeln: im Bosskampf heruntergeflackert (Faktor < 1, unruhiger).
	var unruhe := 0.12 + 0.3 * (1.0 - clampf(_fackel_faktor, 0.0, 1.0))
	for i in _fackeln.size():
		var licht: OmniLight3D = _fackeln[i].get_meta("licht")
		licht.light_energy = 0.55 * Stil3D.PUNKTLICHT_AUSGLEICH * _fackel_faktor \
			* (1.0 - unruhe + unruhe * sin(_zeit * 13.0 + i) * sin(_zeit * 7.3 + i * 2.0))
	_boss_spot_folgen(delta)


## Kontaktschatten unter der Figur (so breit wie ihr Körper; schwebende
## Figuren werfen ihn kleiner) und — ist sie das Ziel der Zielwahl — der Ring.
func _boden_zeichen(schluessel: Variant, e: Dictionary, figur: Node3D, pos: Vector3, skala: float) -> void:
	var koerper: AABB = e["koerper"]
	var basis: Vector3 = e["basis"]
	var breite := maxf(koerper.size.x, koerper.size.z) * basis.x * skala
	var ort := Vector3(pos.x, BODEN_HOEHE, pos.z)
	var schatten: MeshInstance3D = e["schatten"]
	schatten.visible = figur.visible
	schatten.position = ort
	schatten.scale = Vector3.ONE * breite * SCHATTEN_BREITE / (1.0 + float(figur.get_meta("schwebt", 0.0)))
	if _ziel != null and is_same(schluessel, _ziel):
		_zielring.visible = figur.visible and bool(e["lebt"].call())
		_zielring.position = ort + Vector3(0, 0.005, 0)
		_zielring.scale = Vector3.ONE * clampf(breite * ZIELRING_BREITE, 0.9, ZIELRING_MAX)


## Fußpunkt des Platzhalters » Strahl » Arena-Boden, dazu die Grundskala
## (eine Standardfigur, 1 Einheit hoch, füllt den Platzhalter; die Eigengröße
## der Figur — Troll 1.4, Katze 0.8 — wirkt zusätzlich), Deckel und — mit_rahmen
## — Letterbox des Boss-Auftritts. Leer, wenn der Strahl den Boden verfehlt.
func _grund_skala(e: Dictionary, figur: Node3D, rect: Rect2, mit_rahmen: bool, wuchs: float) -> Array:
	var bild_h := get_viewport().get_visible_rect().size.y
	var halb_fov := tan(deg_to_rad(FOV * 0.5))
	var kamera_pos := _kamera.global_position
	var blick := -_kamera.global_transform.basis.z
	var fuss := Vector2(rect.get_center().x, rect.end.y - float(e.get("heben", 0.0)))
	var o := _kamera.project_ray_origin(fuss)
	var n := _kamera.project_ray_normal(fuss)
	if n.y > -0.001:
		return []
	var boden := o + n * (-o.y / n.y)
	var tiefe := (boden - kamera_pos).dot(blick)
	var welt_pro_px := 2.0 * tiefe * halb_fov / bild_h
	var skala := rect.size.y * welt_pro_px * (1.0 if e.get("held", false) else wuchs)
	var gross: bool = e.has("oben")  # Gestalt eines großen Bosses: perspektivisch genau
	# Deckel: Riesen (Bosse, Golems) ragen nie unter das Meldungsfenster —
	# gemessen an der ins Bild projizierten Höhe samt Eigengröße der Figur.
	if deckel != null and is_instance_valid(deckel):
		var platz_px := fuss.y - deckel.get_global_rect().end.y - DECKEL_LUFT
		var basis: Vector3 = e["basis"]
		var oben := (float(e["hoehe"]) + float(figur.get_meta("schwebt", 0.0))) * skala * basis.y
		var figur_px := fuss.y - _kamera.unproject_position(boden + Vector3(0, oben, 0)).y
		if platz_px > 24.0 and gross:
			skala = minf(skala, _skala_bis(e, figur, boden, "oben", fuss.y - platz_px))
		elif platz_px > 24.0 and figur_px > platz_px:
			skala *= platz_px / figur_px
	if mit_rahmen and rahmen_oben > 0.0:
		if not gross:
			skala *= _rahmen_faktor(e, figur, boden, fuss.y, skala)
		elif fuss.y - rahmen_oben - RAHMEN_LUFT >= 24.0:
			skala = minf(skala, _skala_bis(e, figur, boden, "oben", rahmen_oben + RAHMEN_LUFT))
	if e.has("sohle"):
		skala = minf(skala, _skala_bis(e, figur, boden, "unten", rect.end.y + float(e["sohle"])))
	if e.has("gefolge"):
		skala *= float(e["gefolge"])
	return [boden, skala]


## Größte Skala, mit der die Gestalt eines großen Bosses unter der Bildzeile
## zeile_px bleibt (kante "oben") bzw. über ihr ("unten"), perspektivisch genau
## aus ihren äußersten Eckpunkten (BossBau.masse) samt Drehung und Schweben.
func _skala_bis(e: Dictionary, figur: Node3D, boden: Vector3, kante: String, zeile_px: float) -> float:
	var sicht := _kamera.global_transform.basis
	var zeile := (1.0 - 2.0 * zeile_px / get_viewport().get_visible_rect().size.y) * tan(deg_to_rad(FOV * 0.5))
	# Ebene durch Kamera (samt Beben) und Bildzeile: Punkte mit Abstand > 0
	# lägen jenseits.
	var ebene := (sicht.y + sicht.z * zeile) * (1.0 if kante == "oben" else -1.0)
	var frei := -(boden - _kamera.get_camera_transform().origin).dot(ebene)
	var stand := _ruhe_basis(e, figur, boden, 1.0)
	var schweben := Vector3(0, float(figur.get_meta("schwebt", 0.0)), 0)
	var weit := 0.0
	for p: Vector3 in e[kante]:
		weit = maxf(weit, (stand * p + schweben).dot(ebene))
	if weit <= 0.0 or frei <= 0.0:
		return INF
	return frei / (weit * (BOSS_LUFT if kante == "oben" else 1.0))


## Drehung und Größe, mit der eine Gegnerfigur in Ruhe an ihrem Platz steht.
func _ruhe_basis(e: Dictionary, figur: Node3D, boden: Vector3, skala: float) -> Basis:
	var kamera_pos := _kamera.global_position
	var seite := -1.0 if boden.x > 0.0 else 1.0
	var drehung := deg_to_rad(float(figur.get_meta("drehung", 0.0))) * seite
	var gier := atan2(kamera_pos.x - boden.x, kamera_pos.z - boden.z) + drehung
	var basis: Vector3 = e["basis"]
	return Basis.from_euler(Vector3(0.0, gier, 0.0)) * Basis.from_scale(basis * skala)


## [Fußpunkt, Skala] einer Figur in Ruhe, ohne Letterbox; leer, solange sie
## keinen Platz hat. mit_breite: samt Verkleinern in einer zu engen Reihe.
func _ruhelage(e: Dictionary, mit_breite: bool) -> Array:
	if not is_instance_valid(e["ph"]) or not is_instance_valid(e["fig"]):
		return []
	var ph: Control = e["ph"]
	if not ph.is_visible_in_tree() or ph.size.y < 2.0:
		return []
	var mitte := ph.get_global_transform() * (ph.size * 0.5)
	var grund := _grund_skala(e, e["fig"], Rect2(mitte - ph.size * 0.5, ph.size), false, _wuchs)
	if mit_breite and _eng and not grund.is_empty() and ph.has_meta(&"max_breite"):
		var f := _breiten_faktoren(e, e["fig"], grund[0], grund[1], float(ph.get_meta(&"max_breite")))
		grund[1] = float(grund[1]) * minf(f.x, f.y)
	return grund


## Oberster und unterster Punkt einer Gestalt großer Bosse im Bild (Bild-y, in
## Ruhe); ZERO, solange sie keinen Platz hat.
func _sicht(e: Dictionary, mit_breite: bool) -> Vector2:
	var grund := _ruhelage(e, mit_breite)
	if grund.is_empty():
		return Vector2.ZERO
	var boden: Vector3 = grund[0]
	var stand := _ruhe_basis(e, e["fig"], boden, float(grund[1]))
	var oben := INF
	var unten := -INF
	for p: Vector3 in e["oben"]:
		oben = minf(oben, _kamera.unproject_position(boden + stand * p).y)
	for p: Vector3 in e["unten"]:
		unten = maxf(unten, _kamera.unproject_position(boden + stand * p).y)
	return Vector2(oben, unten)


## Was vor dem Fußpunkt steht (Beine, Trümmer), liegt im Bild tiefer als er.
## Reicht es bei einem großen Boss bis ins Schild (Meta &"luft" am Platzhalter:
## Bildpunkte bis dorthin), rückt die Figur nach hinten ("heben"). Genügt das
## nicht (hohe Fenster), begrenzt "sohle" ihre Größe (_grund_skala). Begleiter
## stehen vorn, für sie gilt nur "sohle".
func _bosse_heben() -> void:
	var weit := HEBEN_MAX + maxf(0.0, get_viewport().get_visible_rect().size.y - 720.0) * 0.5
	for e: Dictionary in _eintraege.values():
		if not e.has("oben") or not is_instance_valid(e["fig"]) or not is_instance_valid(e["ph"]) \
				or not (e["ph"] as Control).has_meta(&"luft"):
			continue
		var ph: Control = e["ph"]
		var luft := float(ph.get_meta(&"luft"))
		var schild := (ph.get_global_transform() * (ph.size * 0.5)).y + ph.size.y * 0.5 + luft
		e["heben"] = 0.0
		e.erase("sohle")
		for i in (0 if BossBau.gefolge_anteil(e["fig"]) > 0.0 else 6):
			# Weiter hinten ist unter dem Meldungsfenster weniger Platz: Die Figur
			# wird dabei auch kleiner, der nächste Schritt darf zurückgehen.
			var neu := clampf(float(e["heben"]) + _sicht(e, true).y - schild, 0.0, weit)
			if absf(neu - float(e["heben"])) < 0.5:
				break
			e["heben"] = neu
		e["sohle"] = luft


## Begleiter eines großen Bosses (BossBau.GEFOLGE) stehen höchstens so hoch im
## Bild wie ihr Anteil an seinem Körper: Ihn begrenzen das Meldungsfenster und
## in einer engen Reihe seine Breite, sie nicht. Ohne Boss-Körper auf der Bühne
## bleibt der letzte Faktor.
func _gefolge_messen() -> void:
	var boss_px := 0.0
	var gefolge: Array[Dictionary] = []
	for e: Dictionary in _eintraege.values():
		if not e.has("oben") or not is_instance_valid(e["fig"]):
			continue
		if BossBau.gefolge_anteil(e["fig"]) > 0.0:
			gefolge.append(e)
		else:
			var sicht := _sicht(e, true)
			boss_px = maxf(boss_px, sicht.y - sicht.x)
	if boss_px <= 0.0:
		return
	for e in gefolge:
		e["gefolge"] = 1.0
		var sicht := _sicht(e, false)
		if sicht.y > sicht.x:
			e["gefolge"] = minf(1.0, boss_px * BossBau.gefolge_anteil(e["fig"]) / (sicht.y - sicht.x))


## Passt die Gegnerreihe (Platzhalter mit Meta &"max_breite", KampfUi) nicht
## mehr? Gemessen in Ruhe — ohne Puls, Wackeln, Treffer-Squash und Letterbox
## (Idle-Quetschen der Schleime vorgehalten), damit Ausfallschritt und
## Boss-Auftritt nicht hin- und herschalten: zu eng, wenn
## ein Körper-Umriss (ohne Bodenschmuck und Orbit) über den Bildrand ragt
## (BREITE_RAND) oder Nachbarn mehr als UEBERLAPP_TOLERANZ überlappen —
## unabhängig von der Gegnerzahl. Wo heute alles passt, bleibt jede Figur
## unverändert (Faktor 1).
func _reihe_eng() -> bool:
	# Fingerabdruck der Ruhelage (Plätze, Größen, Bild, Deckel): Ausfallschritt
	# und Wackeln ändern ihn nicht, Teilung/Verstärkung/Umbruch schon.
	var abdruck: Array = [get_viewport().get_visible_rect().size]
	if deckel != null and is_instance_valid(deckel):
		abdruck.append(deckel.get_global_rect().end.y)
	for schluessel in _eintraege:
		var ph: Variant = _eintraege[schluessel]["ph"]
		if is_instance_valid(ph) and (ph as Control).has_meta(&"max_breite"):
			var c := ph as Control
			abdruck.append((c.get_global_transform() * (c.size * 0.5)).round())
			abdruck.append(c.size)
			abdruck.append(c.is_visible_in_tree())
	if abdruck != _eng_abdruck:
		_eng_abdruck = abdruck
		# Gemessen wird ohne Kamerabeben: Das Ergebnis gilt bis zur nächsten
		# Änderung der Reihe, nicht nur für dieses Bild.
		var beben := Vector2(_kamera.h_offset, _kamera.v_offset)
		_kamera.h_offset = 0.0
		_kamera.v_offset = 0.0
		# Größte Vergrößerung, mit der die Reihe noch passt. Passt sie auch
		# ungewachsen nicht, begrenzt _breite_im_bild jede Figur einzeln.
		for stufe in WUCHS_STUFEN:
			_wuchs = stufe
			_eng = false
			_bosse_heben()
			_gefolge_messen()
			_eng = bool(reihe_messung()["eng"])
			if not _eng:
				break
		if _eng:
			_wuchs = GEGNER_GROESSE
			_bosse_heben()
			_gefolge_messen()
		_kamera.h_offset = beben.x
		_kamera.v_offset = beben.y
	return _eng


## Messung zu _reihe_eng (auch für Tests und Prüfwerkzeuge): "eng",
## "ueberlapp" (größter Anteil zweier Nachbarn), "links"/"rechts" (kleinster
## Abstand zum Bildrand, Bildpunkte), "anzahl" (gemessene Figuren).
func reihe_messung() -> Dictionary:
	var bild_b := get_viewport().get_visible_rect().size.x
	var spannen: Array[Vector3] = []
	for schluessel in _eintraege:
		var e: Dictionary = _eintraege[schluessel]
		if not is_instance_valid(e["ph"]) or not is_instance_valid(e["fig"]):
			continue
		var ph: Control = e["ph"]
		if not ph.has_meta(&"max_breite") or not ph.is_visible_in_tree() or ph.size.y < 2.0:
			continue
		# Ruhelage: Puls und Wackeln skalieren/drehen um die Mitte (Pivot).
		var mitte := ph.get_global_transform() * (ph.size * 0.5)
		var grund := _grund_skala(e, e["fig"], Rect2(mitte - ph.size * 0.5, ph.size), false, _wuchs)
		if not grund.is_empty():
			var x := _umriss_x(e, e["fig"], grund[0], grund[1])
			# Idle-Quetschen (Schleime) macht die Figur zeitweise breiter.
			var reserve := 1.0 + 0.5 * float((e["fig"] as Node3D).get_meta("quetschen", 0.0))
			spannen.append(Vector3(x.x, x.x - (x.x - x.y) * reserve, x.x + (x.z - x.x) * reserve))
	spannen.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
	var links := INF
	var rechts := INF
	var ueber := 0.0
	for i in spannen.size():
		var a := spannen[i]
		links = minf(links, a.y)
		rechts = minf(rechts, bild_b - a.z)
		if i + 1 < spannen.size():
			var b := spannen[i + 1]
			ueber = maxf(ueber, (a.z - b.y) / maxf(1.0, minf(a.z - a.y, b.z - b.y)))
	var eng := not spannen.is_empty() and (links < BREITE_RAND or rechts < BREITE_RAND
		or ueber > UEBERLAPP_TOLERANZ)
	return {"eng": eng, "ueberlapp": ueber, "links": links, "rechts": rechts, "anzahl": spannen.size()}


## Körper-Umriss (ohne Bodenschmuck und Orbit), so gedreht, wie die Figur
## gleich steht, ins Bild projiziert: Vector3(Fuß-x, linker, rechter Rand).
## Ohne Puls/Squash — Ausfallschritt und Treffer-Federn bleiben wie gehabt.
func _umriss_x(e: Dictionary, figur: Node3D, boden: Vector3, skala: float) -> Vector3:
	var box: AABB = e["koerper"]
	var t := Transform3D(_ruhe_basis(e, figur, boden, skala), boden)
	var m := box.get_center()
	var fuss_x := _kamera.unproject_position(boden).x
	var links := fuss_x
	var rechts := fuss_x
	for p: Vector3 in [Vector3(box.position.x, m.y, m.z), Vector3(box.end.x, m.y, m.z),
			Vector3(m.x, m.y, box.position.z), Vector3(m.x, m.y, box.end.z)]:
		var x := _kamera.unproject_position(t * p).x
		links = minf(links, x)
		rechts = maxf(rechts, x)
	return Vector3(fuss_x, links, rechts)


## Rahmung beim Boss-Auftritt: Faktor (≤ 1), mit dem der Scheitel der Figur
## (Umriss-Höhe samt Schweben, perspektivisch projiziert) unter der Letterbox
## bleibt. Leicht übermessen (+4 %), damit Wippen und Puls nicht hineinragen.
func _rahmen_faktor(e: Dictionary, figur: Node3D, boden: Vector3, fuss_y: float, skala: float) -> float:
	var basis: Vector3 = e["basis"]
	var oben := (float(e["hoehe"]) * 1.04 + float(figur.get_meta("schwebt", 0.0))) * skala * basis.y
	var hoch_px := fuss_y - _kamera.unproject_position(boden + Vector3(0, oben, 0)).y
	var platz_px := fuss_y - rahmen_oben - RAHMEN_LUFT
	if platz_px < 24.0 or hoch_px <= platz_px:
		return 1.0
	return platz_px / hoch_px


## Gegnerreihe zu eng (Meta &"max_breite" am Platzhalter, _reihe_eng): die
## Faktoren (≤ 1), mit denen die Figur — Körper-Umriss ohne Bodenschmuck und
## Orbit, so gedreht, wie sie gleich steht, ins Bild projiziert — je Seite
## höchstens den halben Platz braucht (x) bzw. ganz im Bild bleibt (y, 4 px
## Rand). Ohne Puls/Squash gemessen: Ausfallschritt und Treffer-Federn
## bleiben wie gehabt.
func _breiten_faktoren(e: Dictionary, figur: Node3D, boden: Vector3, skala: float, max_breite: float) -> Vector2:
	var x := _umriss_x(e, figur, boden, skala)
	var fuss_x := x.x
	var links := fuss_x - x.y
	var rechts := x.z - fuss_x
	# Je Seite höchstens der halbe Platz (Vierbeiner in 3/4-Ansicht stehen
	# schief über ihrem Fußpunkt) und nie über den Bildrand.
	var bild_b := get_viewport().get_visible_rect().size.x
	# Idle-Quetschen (Schleime) macht die Figur zeitweise breiter: vorhalten.
	var reserve := 1.0 + 0.5 * float(figur.get_meta("quetschen", 0.0))
	var platz := 1.0
	var rand := 1.0
	if links > 0.0:
		platz = minf(platz, max_breite * 0.5 / reserve / links)
		rand = minf(rand, maxf(0.0, fuss_x - BREITE_RAND) / reserve / links)
	if rechts > 0.0:
		platz = minf(platz, max_breite * 0.5 / reserve / rechts)
		rand = minf(rand, maxf(0.0, bild_b - BREITE_RAND - fuss_x) / reserve / rechts)
	return Vector2(clampf(platz, 0.05, 1.0), clampf(rand, 0.05, 1.0))


## Breitenfaktor einer Figur der Gegnerreihe in diesem Bild. Zu eng: der
## Bildrand wirkt sofort (die Figur bleibt immer ganz im Bild), die
## Platzbreite gleitet (Eintrag "platz_glatt", Bildpunkte): bei Teilung,
## Verstärkung oder Zerfall wandert sie in ~0.35 s (GLEIT_ZEIT) von der alten
## zur neuen Breite — beim ersten Eng-Werden von der vollen Figurbreite aus,
## beim Wieder-Passen zurück, bis der Faktor genau 1 ist. Rückt die ganze
## Reihe nur nach oben/unten (Befehls- vs. Rundenphase), bleibt die Breite
## gleich und der Faktor folgt sofort. Ausfallschritt und Wackeln wirken wie
## gehabt (Faktor aus dem aktuellen Bild).
func _breite_im_bild(e: Dictionary, figur: Node3D, ph: Control, boden: Vector3, skala: float,
		delta: float) -> float:
	var glatt := float(e["platz_glatt"])  # < 0: frei (Faktor 1)
	if not _eng and glatt < 0.0:
		return 1.0  # passt: unverändert
	var max_breite := float(ph.get_meta(&"max_breite"))
	var ziel := max_breite
	if not _eng or glatt < 0.0:
		# Volle Figurbreite in Ruhe (ohne Puls/Wackeln): Start- bzw. Zielwert.
		var voll := max_breite
		var mitte := ph.get_global_transform() * (ph.size * 0.5)
		var ruhe := _grund_skala(e, figur, Rect2(mitte - ph.size * 0.5, ph.size), true, _wuchs)
		if not ruhe.is_empty():
			var x := _umriss_x(e, figur, ruhe[0], ruhe[1])
			var reserve := 1.0 + 0.5 * float(figur.get_meta("quetschen", 0.0))
			voll = 2.0 * maxf(x.x - x.y, x.z - x.x) * reserve
		if glatt < 0.0:
			glatt = maxf(voll, max_breite) if figur.visible else max_breite  # erstes Erscheinen: gleich richtig
		if not _eng:
			ziel = voll
	glatt = lerpf(glatt, ziel, 1.0 - exp(-delta / GLEIT_ZEIT))
	if absf(glatt - ziel) < 0.5:
		glatt = ziel
	if not _eng and glatt >= ziel:
		e["platz_glatt"] = -1.0
		return 1.0
	e["platz_glatt"] = glatt
	var f := _breiten_faktoren(e, figur, boden, skala, glatt)
	return f.x if not _eng else minf(f.x, f.y)


## Bildrechteck des Körpers (Umriss ohne Bodenschmuck, in Breite und Höhe
## durch die Mitte projiziert) — für Tests und Prüfwerkzeuge.
func bild_umriss(schluessel: Variant) -> Rect2:
	if not _eintraege.has(schluessel):
		return Rect2()
	var figur: Node3D = _eintraege[schluessel]["fig"]
	var box: AABB = _eintraege[schluessel]["koerper"]
	var m := box.get_center()
	var t := figur.global_transform
	var r := Rect2(_kamera.unproject_position(t * Vector3(box.position.x, m.y, m.z)), Vector2.ZERO)
	for p: Vector3 in [Vector3(box.end.x, m.y, m.z), Vector3(m.x, m.y, box.position.z),
			Vector3(m.x, m.y, box.end.z), Vector3(m.x, box.position.y, m.z), Vector3(m.x, box.end.y, m.z)]:
		r = r.expand(_kamera.unproject_position(t * p))
	return r


## Umriss aller Meshes ohne Bodenschmuck (Meta "boden_teile": Ringe und
## Siegel) und ohne kreisende Glieder (UMLAUF_GLIEDER: Orbit) — beide dürfen
## breiter sein als die Figur — im Raum der Figur-Wurzel.
static func koerper_umriss(figur: Node3D) -> AABB:
	var boden: Array = figur.get_meta("boden_teile", []).duplicate()
	var glieder: Dictionary = figur.get_meta("glieder", {})
	for glied_name: String in UMLAUF_GLIEDER:
		if glieder.has(glied_name):
			boden.append(glieder[glied_name])
	var box := AABB()
	var erste := true
	for kind in figur.find_children("*", "MeshInstance3D", true, false):
		var mi := kind as MeshInstance3D
		var weg := boden.has(mi)
		var t := mi.transform
		var p := mi.get_parent()
		while p != figur and p is Node3D:
			weg = weg or boden.has(p)
			t = (p as Node3D).transform * t
			p = p.get_parent()
		if weg:
			continue
		var teil := t * mi.get_aabb()
		box = teil if erste else box.merge(teil)
		erste = false
	return box if not erste else AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 0.8, 0.6))


## Gliederpuppen (STIL-3D.md 7g) beleben (Gliederpuppe.kampf_takt): der
## Angriff startet an der steigenden Flanke des Platzhalter-Pulses
## (Ausfallschritt), der Treffer mit dem Rückstoß, die Phasen-Pose beim
## Boss-Phasenwechsel; sonst Idle. Im Hit-Stop wird nichts belebt (Eintrag
## übersprungen) — die Pose friert ein. Liefert den Euler-Versatz der Wurzel.
func _glieder_beleben(e: Dictionary, figur: Node3D, puls: float, delta: float) -> Vector3:
	return Gliederpuppe.kampf_takt(e, figur, _zeit + float(e["phase"]), puls, delta)


## Der rote Boss-Spot (Boden um den Boss) und das rote Randlicht (von hinten
## auf die Figur) folgen der Boss-Figur (sie steht jedes Bild unter ihrem
## UI-Platz); fällt der Boss, erlöschen beide. Bei mehreren Boss-Körpern
## stehen sie zwischen den lebenden und gleiten zum letzten.
func _boss_spot_folgen(delta: float) -> void:
	if _boss_schluessel == null or _halle.is_empty():
		return
	var lebende := _lebende_bosse()
	if not lebende.is_empty() and not lebende.any(func(k: Variant) -> bool: return is_same(k, _boss_schluessel)):
		_boss_schluessel = lebende[0]
	var spot: SpotLight3D = _halle["boss_spot"]
	var rand: SpotLight3D = _halle["boss_rand"]
	if not _eintraege.has(_boss_schluessel):
		spot.light_energy = 0.0
		rand.light_energy = 0.0
		return
	var e: Dictionary = _eintraege[_boss_schluessel]
	var figur: Node3D = e["fig"]
	if float(e["tot"]) > 0.0 or not figur.visible:
		spot.light_energy = maxf(0.0, spot.light_energy - delta * 8.0)
		rand.light_energy = maxf(0.0, rand.light_energy - delta * 8.0)
		return
	var fuss := figur.global_position
	if lebende.size() > 1:
		fuss = Vector3.ZERO
		for k in lebende:
			fuss += (_eintraege[k]["fig"] as Node3D).global_position / float(lebende.size())
		if _boss_licht_ort == null:
			_boss_licht_ort = fuss
	if _boss_licht_ort != null:
		fuss = (_boss_licht_ort as Vector3).lerp(fuss, 1.0 - exp(-delta * 5.0))
		_boss_licht_ort = fuss
	spot.spot_angle = KampfHalle.BOSS_SPOT_WINKEL * (1.5 if lebende.size() > 1 else 1.0)
	spot.look_at_from_position(fuss + Vector3(0, 9.0, 3.5), fuss + Vector3(0, 0.5, 0))
	# Randlicht schräg von hinten oben (Kicker): trifft Flanken und Oberseiten,
	# nie die Vorderseite — Höhe nach der sichtbaren Figurhöhe.
	var mitte := float(e["hoehe"]) * figur.scale.y * 0.55
	var seite := -1.0 if fuss.x > 0.0 else 1.0  # von der Bildmitte weg
	rand.look_at_from_position(fuss + Vector3(1.8 * seite, mitte + 1.5, -2.6), fuss + Vector3(0, mitte, 0))
