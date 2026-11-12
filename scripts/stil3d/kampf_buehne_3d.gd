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
const HIT_STOP := 0.06
const QUETSCH_DAUER := 0.4
## Boss-Tod statt des schnellen Verpuffens: Der Boss steht noch einen
## Augenblick (der tödliche Treffer schlägt erst ein), wankt und glüht auf,
## dann zerfällt er langsam. Erst danach zeigt die Kampfszene das Ergebnis
## (boss_tod_rest).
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
##             "blitz_mat", "blitz_tween", "stopp", "quetsch"}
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
## Kampf-Effekte (Elemente, Treffer, Projektile) — siehe KampfEffekte.
var effekte: KampfEffekte
var _stoss := 0.0
var _ruck := Vector2.ZERO
## Halle (KampfHalle.bauen): Umgebung, Lichter, Siegel, Untergrund.
var _halle: Dictionary = {}
var _stil: Dictionary = {}
var _fackel_faktor := 1.0
var _boss_schluessel: Variant = null
var _boss_phase := 0
var _stimmung_tween: Tween
var _proben: Array[Node] = []
## Ein Schatten-Material für alle Figuren; der Zielring (ein Knoten) wandert
## unter das gewählte Ziel (ziel_markieren).
var _schatten_mat: ShaderMaterial
var _zielring: MeshInstance3D
var _ziel: Variant = null


## stil = BiomStil.fuer(biom) (leer = Wald).
func aufbauen(stil: Dictionary = {}) -> void:
	_stil = stil if not stil.is_empty() else BiomStil.fuer(Enums.Biome.FOREST)
	_halle = KampfHalle.bauen(self, _stil)
	_fackeln = _halle["fackeln"]
	get_viewport().msaa_3d = Viewport.MSAA_4X
	get_viewport().use_debanding = true  # dunkle Verläufe (Nebel, Lichtinsel) ohne Treppen
	WeltMaterial.vignette(self, 0.4 + float(_stil.get("vignette_plus", 0.0)))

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
	_proben.append_array(effekte.vorwaermen(ort))
	# Boss-Spot und Randlicht ebenso kurz gezählt (Energie 0 zählt nicht, s.
	# vorwaermen).
	var boss_spot: SpotLight3D = _halle["boss_spot"]
	var boss_rand: SpotLight3D = _halle["boss_rand"]
	for licht: SpotLight3D in [boss_spot, boss_rand]:
		if licht.light_energy <= 0.0:
			licht.light_energy = KampfEffekte.VORWAERM_ENERGIE
	var aufraeumen := create_tween()
	aufraeumen.tween_interval(0.4)
	aufraeumen.tween_callback(func() -> void:
		for probe in _proben:
			if is_instance_valid(probe):
				probe.queue_free()
		_proben.clear()
		effekte.vorwaermen_ende()
		if _boss_phase == 0:  # Boss-Auftritt hat die Lichter schon übernommen
			boss_spot.light_energy = 0.0
			boss_rand.light_energy = 0.0)


## Figur an einen UI-Platzhalter binden. lebt() entscheidet über Verpuffen.
func anmelden(schluessel: Variant, platzhalter: Control, figur: Node3D, lebt: Callable) -> void:
	abmelden(schluessel)
	add_child(figur)
	# Figurteile auf die Figuren-Ebene: der rote Boss-Spot trifft nur die
	# Halle, das Randlicht nur die Figuren (KampfHalle.FIGUR_EBENE).
	for teil in figur.find_children("*", "GeometryInstance3D", true, false):
		(teil as GeometryInstance3D).layers = KampfHalle.FIGUR_EBENE
	var hoehe := maxf(0.3, PortraitStudio._umriss(figur).end.y)  # bei Skala 1
	var koerper := koerper_umriss(figur)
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
		"rueck": 0.0, "status": {},
		"phase": float(absi(hash(str(schluessel))) % 628) / 100.0, "teile": teile, "overlay": vorher,
		"blitz_mat": null, "blitz_tween": null, "stopp": 0.0, "quetsch": QUETSCH_DAUER,
		"aktion": -1.0, "treffer_t": -1.0, "phase_t": -1.0, "puls_alt": 1.0}


func abmelden(schluessel: Variant) -> void:
	if _eintraege.has(schluessel):
		for teil in ["fig", "schatten"]:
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
func boss_intro(schluessel: Variant) -> void:
	if not _eintraege.has(schluessel):
		return
	_boss_schluessel = schluessel
	_boss_phase = maxi(_boss_phase, 1)
	_stimmung(KampfHalle.stimmung(_stil, _boss_phase), 1.3)
	_aufgluehen(schluessel)


## Boss-Phasenwechsel: kurzer Lichtblitz (Spot und Umgebung schlagen hell-
## rot auf), dann färbt sich die Halle dauerhaft röter; Beben + Aufglühen
## wie beim Auftritt. Zeigt nur die Phase, nie eine Absicht.
func boss_phase(schluessel: Variant, phase: int) -> void:
	if not _eintraege.has(schluessel):
		return
	_boss_schluessel = schluessel
	_boss_phase = maxi(_boss_phase, maxi(2, phase))
	_eintraege[schluessel]["phase_t"] = 0.0  # Gliederpuppe: Phasen-Pose (nur Optik)
	_lichtblitz(Color(1.0, 0.8, 0.75), 0.8)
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


## Stirbt diese Figur mit der Boss-Inszenierung (statt zu verpuffen)? Dann
## spielt die Bühne Klang und Effekte selbst, sobald sie fällt.
func stirbt_als_boss(schluessel: Variant) -> bool:
	return _boss_schluessel != null and is_same(schluessel, _boss_schluessel) and _eintraege.has(schluessel)


## Sekunden, bis der gefallene Boss zerfallen ist (0 = kein Boss, er lebt,
## oder alles vorbei) — so lange wartet das Ergebnisfenster.
func boss_tod_rest() -> float:
	if _boss_schluessel == null or not _eintraege.has(_boss_schluessel):
		return 0.0
	var e: Dictionary = _eintraege[_boss_schluessel]
	if e["lebt"].call():
		return 0.0
	return maxf(0.0, BOSS_TOD_WANKEN + BOSS_TOD_ZERFALL - float(e.get("abgang", -BOSS_TOD_VORLAUF)))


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


## Beben und zweimaliges Aufglühen des Bosses (Auftritt und Phasen).
func _aufgluehen(schluessel: Variant) -> void:
	stoss(2.2)
	blitz(schluessel, false)
	var tween := create_tween()
	tween.tween_interval(0.55)
	tween.tween_callback(func() -> void:
		stoss(1.4)
		blitz(schluessel, false))


## Körpermitte einer Figur in der Welt (Ziel für Effekte und Projektile).
func figur_mitte(schluessel: Variant) -> Variant:
	if not _eintraege.has(schluessel):
		return null
	var figur: Node3D = _eintraege[schluessel]["fig"]
	if not figur.visible:
		return null
	return figur.global_position + Vector3(0, float(_eintraege[schluessel]["hoehe"]) * figur.scale.y * 0.5, 0)


## Treffer: Figur weicht kurz von der Kamera weg (klingt in ~0.25 s ab) und
## wird gestaucht (Squash, federt in QUETSCH_DAUER aus).
func rueckstoss(schluessel: Variant, staerke := 1.0) -> void:
	if _eintraege.has(schluessel):
		_eintraege[schluessel]["rueck"] = maxf(float(_eintraege[schluessel]["rueck"]), staerke)
		_eintraege[schluessel]["quetsch"] = 0.0
		_eintraege[schluessel]["treffer_t"] = 0.0


## Hit-Stop (nur Krit/Volltreffer): die getroffene Figur friert ~60 ms ein —
## lokal, nicht über Engine.time_scale (Netz-Timer und Tweens laufen weiter).
func trefferstopp(schluessel: Variant) -> void:
	if _eintraege.has(schluessel):
		_eintraege[schluessel]["stopp"] = HIT_STOP


## Leichter Kamera-Ruck (Krit/Volltreffer): ein kurzer Stoß nach unten,
## federt sofort zurück — kein Wackeln.
func ruck(staerke := 1.0) -> void:
	if not Settings.bildschirm_wackeln:
		return
	_ruck = Vector2(randf_range(-0.35, 0.35), -1.0).normalized() * 0.07 * staerke


# --- Status-Anzeige an den Figuren ------------------------------------------------
# Solange ein Zustand wirkt, sieht man ihn: Flammen (Brand), Blasen (Gift),
# Tropfen (Blutung), Eispanzer (gefroren), Sterne (betäubt), Blase (Schild/
# Schutzwall), Ringe am Boden (gestärkt, gewappnet, verlangsamt), Zeichen über
# dem Kopf (markiert, verflucht). Teile hängen an der Figur (wachsen mit).

## Setzt die sichtbaren Zustände einer Figur (Liste von Enums.Status).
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
		if not aktiv.has(id):
			# Teile hängen an der Figur: Höhe in IHREN Maßstab umrechnen (große
			# Figuren tragen schon eine Eigen-Skalierung).
			var basis: Vector3 = e["basis"]
			var knoten := _status_knoten(id, float(e["hoehe"]) / maxf(0.01, basis.y))
			if knoten != null:
				(e["fig"] as Node3D).add_child(knoten)
				aktiv[id] = knoten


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
		Enums.Status.SHIELD, Enums.Status.PROTECT:
			var blase := _vfx_teil(n, Stil3D.kugel(maxf(0.55, hoehe * 0.6)),
				Color(0.5, 0.75, 1.0, 0.3 if id == Enums.Status.SHIELD else 0.18), Vector3(0, hoehe * 0.5, 0))
			blase.set_meta("pulsieren", true)
		Enums.Status.ATK_UP, Enums.Status.DEF_UP, Enums.Status.SLOW:
			var farbe: Color = {Enums.Status.ATK_UP: Color("ff9a3a"), Enums.Status.DEF_UP: Color("9fb0d0"),
				Enums.Status.SLOW: Color("6f7fd0")}[id]
			var torus := TorusMesh.new()
			torus.inner_radius = 0.42
			torus.outer_radius = 0.48
			var ring := _vfx_teil(n, torus, farbe, Vector3(0, 0.04 + 0.03 * (id % 3), 0))
			ring.set_meta("pulsieren", true)
		Enums.Status.MARKED, Enums.Status.CURSED:
			var zeichen := _vfx_teil(n, Stil3D.prisma(0.18, 0.22, 0.05),
				Color("ff5a5a") if id == Enums.Status.MARKED else Color("a066f0"),
				Vector3(0, hoehe + 0.05, 0))
			zeichen.rotation.x = PI
			zeichen.set_meta("drehen", true)
		_:
			n.free()
			return null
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
				elif kind.get_meta("drehen", false):
					kind.rotation.y = _zeit * 2.0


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
		var grund := _grund_skala(e, figur, rect, true) if rect.size.y >= 2.0 and ph.is_visible_in_tree() else []
		if grund.is_empty():
			figur.visible = false
			(e["schatten"] as Node3D).visible = false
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
		var pos := boden + zur_kamera * ((puls - 1.0) * 2.4 - float(e["rueck"]) * 0.35)
		var lebendig: bool = e["lebt"].call()
		var wanken := 0.0
		if not lebendig and (e.has("abgang") or stirbt_als_boss(schluessel)):
			e["tot"] = _boss_tod_takt(schluessel, e, figur, delta)
			# Wanken: schwillt an, solange der Boss noch steht, und legt sich im Zerfall.
			var t := float(e["abgang"])
			if t > 0.0:
				wanken = sin(_zeit * 41.0) * 0.05 * skala * minf(1.0, t / BOSS_TOD_WANKEN) * (1.0 - float(e["tot"]))
		else:
			e["tot"] = 0.0 if lebendig else minf(1.0, float(e["tot"]) + delta * 3.0)
			e.erase("abgang")
		var rest := 1.0 - float(e["tot"])
		figur.visible = rest > 0.01
		var phase: float = e["phase"]
		var hoehe := (float(figur.get_meta("schwebt", 0.0))
			+ sin(_zeit * 2.2 + phase) * float(figur.get_meta("wippen", 0.0))) * skala
		figur.position = pos + Vector3(wanken, hoehe, 0)
		_boden_zeichen(schluessel, e, figur, pos, skala * rest)
		var basis: Vector3 = e["basis"]
		var s := basis * skala * puls * rest
		var quetsch := float(figur.get_meta("quetschen", 0.0))
		if quetsch > 0.0 and lebendig:
			var q := sin(_zeit * 3.0 + phase) * quetsch
			s *= Vector3(1.0 - q * 0.5, 1.0 + q, 1.0 - q * 0.5)
		# Treffer-Squash: erst gestaucht, dann federnd zurück.
		if float(e["quetsch"]) < QUETSCH_DAUER:
			e["quetsch"] = float(e["quetsch"]) + delta
			var t := float(e["quetsch"])
			var qs := exp(-t * 9.0) * cos(t * 26.0) * 0.2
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
		figur.rotation = Vector3(wurzel.x,
			atan2(kamera_pos.x - boden.x, kamera_pos.z - boden.z) + drehung + (1.0 - rest) * 6.0,
			-ph.rotation * 1.4 + wurzel.z)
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
func _grund_skala(e: Dictionary, figur: Node3D, rect: Rect2, mit_rahmen: bool) -> Array:
	var bild_h := get_viewport().get_visible_rect().size.y
	var halb_fov := tan(deg_to_rad(FOV * 0.5))
	var kamera_pos := _kamera.global_position
	var blick := -_kamera.global_transform.basis.z
	var fuss := Vector2(rect.get_center().x, rect.end.y)
	var o := _kamera.project_ray_origin(fuss)
	var n := _kamera.project_ray_normal(fuss)
	if n.y > -0.001:
		return []
	var boden := o + n * (-o.y / n.y)
	var tiefe := (boden - kamera_pos).dot(blick)
	var welt_pro_px := 2.0 * tiefe * halb_fov / bild_h
	var skala := rect.size.y * welt_pro_px * 1.0
	# Deckel: Riesen (Bosse) dürfen nicht in die Zugleiste ragen.
	if deckel != null and is_instance_valid(deckel):
		var platz_px := fuss.y - deckel.get_global_rect().end.y - 6.0
		var figur_px := skala * float(e["hoehe"]) / welt_pro_px
		if platz_px > 24.0 and figur_px > platz_px:
			skala *= platz_px / figur_px
	if mit_rahmen and rahmen_oben > 0.0:
		skala *= _rahmen_faktor(e, figur, boden, fuss.y, skala)
	return [boden, skala]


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
		_eng = bool(reihe_messung()["eng"])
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
		var grund := _grund_skala(e, e["fig"], Rect2(mitte - ph.size * 0.5, ph.size), false)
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
	var kamera_pos := _kamera.global_position
	var seite := -1.0 if boden.x > 0.0 else 1.0
	var drehung := deg_to_rad(float(figur.get_meta("drehung", 0.0))) * seite
	var gier := atan2(kamera_pos.x - boden.x, kamera_pos.z - boden.z) + drehung
	var basis: Vector3 = e["basis"]
	var t := Transform3D(Basis.from_euler(Vector3(0.0, gier, 0.0)) * Basis.from_scale(basis * skala), boden)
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
		var ruhe := _grund_skala(e, figur, Rect2(mitte - ph.size * 0.5, ph.size), true)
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
## UI-Platz); fällt der Boss, erlöschen beide.
func _boss_spot_folgen(delta: float) -> void:
	if _boss_schluessel == null or _halle.is_empty():
		return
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
	spot.look_at_from_position(fuss + Vector3(0, 9.0, 3.5), fuss + Vector3(0, 0.5, 0))
	# Randlicht schräg von hinten oben (Kicker): trifft Flanken und Oberseiten,
	# nie die Vorderseite — Höhe nach der sichtbaren Figurhöhe.
	var mitte := float(e["hoehe"]) * figur.scale.y * 0.55
	var seite := -1.0 if fuss.x > 0.0 else 1.0  # von der Bildmitte weg
	rand.look_at_from_position(fuss + Vector3(1.8 * seite, mitte + 1.5, -2.6), fuss + Vector3(0, mitte, 0))
