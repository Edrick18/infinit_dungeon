class_name StadtSzene
extends Control
## Begehbare Stadt = das Hub (Paket 6a, Stufe b 2026-11-09): ein Stadtplatz
## im Stil des Lager-Dioramas. Der erste Held der Party läuft mit WASD (oder
## per Mausklick, wie ein Ziel im Dungeon); steht er vor einem Ort, zeigt ein
## schlichtes Namensschild, wo er ist — E (bzw. Klick aufs Schild) öffnet,
## was dahinter liegt:
##   Taverne, Händler, Schmiede — ihre Menüs;
##   Dungeon-Tor (Ort `portal`) — das Einstiegsfenster: letzter Lauf und die
##   Ebene, ab der es losgeht;
##   Lagerfeuer — die Wahl Skill-Werkstatt oder Ausrüstung & Inventar.
## Esc öffnet das Stadt-Menü (Lexikon, Speichern, Hauptmenü). Zurück aus
## einem Menü steht der Held vor dem Ort, aus dem er kam (zurueck(), bzw.
## `herkunft` für Szenen, die über das alte Hub zurückkehren).
##
## Die Knöpfe des Platzes sind ohne Tastatur-Fokus: WASD läuft, statt einen
## Fokus zu wandern. Offene Fenster (Wahl, Stadt-Menü) halten den Helden an
## und sind mit WASD + E bedienbar.

const MAIN_SCENE := "res://scenes/main.tscn"
const STADT_SCENE := "res://scenes/hub/stadt.tscn"
const TITLE_SCENE := "res://scenes/title.tscn"
const DUNGEON_SCENE := "res://scenes/dungeon/dungeon_scene.tscn"
const WORKSHOP_SCENE := "res://scenes/workshop/skill_workshop.tscn"
const INVENTORY_SCENE := "res://scenes/inventory/inventory_scene.tscn"
const LEXICON_SCENE := "res://scenes/hub/lexicon.tscn"
## Gebäude mit eigenem Menü (Dungeon-Tor und Lagerfeuer öffnen ein Fenster).
const ZIELE := {
	&"taverne": "res://scenes/hub/tavern.tscn",
	&"haendler": "res://scenes/hub/shop_scene.tscn",
	&"schmiede": "res://scenes/hub/smith.tscn",
}
## Gebäude mit Tür (der Händler hat einen offenen Stand).
const TUEREN: Array[StringName] = [&"taverne", &"schmiede"]
const TEMPO := 3.6        ## Welt-Einheiten pro Sekunde
const HALB := 0.3         ## halbe Breite des Helden (Kollision)
const LAUF_RADIUS := 7.2  ## so weit vom Platzmittelpunkt darf er laufen
const NAH := 1.25         ## Abstand zum Türpunkt, ab dem das Schild erscheint
const SCHILD_RAND := 8.0  ## Namensschilder bleiben so weit vom Bildrand

## Ort, aus dessen Menü man zurückkommt (leer = am Dungeon-Tor ankommen).
static var herkunft: StringName = &""
## Genaue Stelle für die Rückkehr aus dem Stadt-Menü (Lexikon) — oder null.
static var rueck_pos: Variant = null

var held_pos := Vector2.ZERO
var _nah: StringName = &""
var _klick_ziel: Variant = null  ## Vector2 oder null
var _kulisse: StadtKulisse
var _schild: Button
var _ortsschilder: Dictionary = {}  ## Ort » Label (Name über dem Gebäude)
var _menue_knopf: Button
var _info: Label
var _kopf_tafel: PanelContainer  ## Holztafel hinter Titel und Stand
var _verlassen_laeuft := false
## Offenes Fenster (Wahl oder Stadt-Menü) oder null — hält den Helden an.
var _fenster: Control = null
var _fenster_lage: CanvasLayer
var _fenster_freigeben: Callable
## Gewählter Einstieg im Einstiegsfenster (Ebenen-Index ab 0, siehe
## GameState.einstiegs_ebenen). Auch für Tests und KI-Brücke.
var einstieg_ebene := 0
var _einstieg_knopf: Button = null    ## „Betreten ab Ebene N“ im offenen Einstiegsfenster
var _einstieg_vorschau: Label = null


## Aus einem Stadt-Menü zurück auf den Platz, vor die Tür von `von`.
## `_baum` bleibt für Aufrufer erhalten; den Wechsel macht die Blende.
static func zurueck(_baum: SceneTree, von: StringName) -> void:
	herkunft = von
	Blende.zu(STADT_SCENE, Blende.Art.MENUE)


func _ready() -> void:
	theme = UiTheme.get_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # Klicks auf den Platz kommen in _unhandled_input an
	Music.play(&"stadt")
	_kulisse = StadtKulisse.new()
	# Anker VOR dem Einhängen setzen (siehe UiTheme.make_background).
	_kulisse.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_kulisse.z_index = -1
	add_child(_kulisse)
	_oberflaeche_bauen()
	if rueck_pos is Vector2:
		_kulisse.springen(rueck_pos, Vector2(0, -1))
	elif StadtKulisse.ORTE.has(herkunft):
		_kulisse.springen(StadtKulisse.tuer(herkunft), StadtKulisse.front(herkunft))
	else:
		_kulisse.springen(StadtKulisse.tuer(&"portal"), StadtKulisse.front(&"portal"))
	herkunft = &""
	rueck_pos = null
	held_pos = _kulisse.held_pos
	_nah_pruefen()
	Atmo.ort(self, {})
	_atmo_nachstellen()
	# Co-op: Ankunft sofort melden (auch im Stand), Mitspieler gleich zeigen.
	Net.praesenz_erneuern()
	_koop_praesenz(0.0)
	# Autosave: jeder Aufenthalt in der Stadt sichert den Fortschritt — nur
	# wenn sich etwas geändert hat (Start und Laden schreiben nichts).
	GameState.autosave()
	# Onboarding: Bedienung und Orte (einmal pro Spielstand). Gibt es vom Laden
	# etwas zu melden, kommt er erst beim nächsten Besuch: Zwei Hinweise lägen
	# übereinander.
	if GameState.lade_hinweis_text().is_empty() and GameState.first_time("menu"):
		UiTheme.show_hint(self, Loc.pick("Willkommen in Mapbound Depths!",
			"Welcome to Mapbound Depths!"), willkommen_text())
	_lade_hinweis_zeigen()
	_boss_wahl_pruefen()


## Offene Wahl nach einem ersten Sieg (BossWahlFenster), hinter einem Hinweis
## erst, wenn der geschlossen ist.
func _boss_wahl_pruefen() -> void:
	var hinweis := _hinweis()
	if hinweis != null:
		hinweis.tree_exited.connect(_boss_wahl_pruefen, CONNECT_DEFERRED)
	else:
		BossWahlFenster.pruefen(self)


static func willkommen_text() -> String:
	return Loc.pick("WASD oder Pfeiltasten: laufen  ·  [%s]: betreten\n\nDUNGEON-TOR: in den Dungeon hinab\nTAVERNE: Helden anheuern\nHÄNDLER: Tränke, Material und Ausrüstung kaufen\nSCHMIEDE: Ausrüstung schmieden\nLAGERFEUER: Skills bauen, Ausrüstung anlegen, Tränke einpacken\n\nJede dritte Ebene ist eine Boss-Ebene.\nEsc: Stadt-Menü mit Lexikon und Speichern.",
		"WASD or arrow keys: walk  ·  [%s]: enter\n\nDUNGEON GATE: down into the dungeon\nTAVERN: recruit heroes\nMERCHANT: buy potions, material and equipment\nSMITHY: forge equipment\nCAMPFIRE: build skills, equip gear, pack potions\n\nEvery third floor is a boss floor.\nEsc: town menu with encyclopedia and saving.") \
		% Settings.key_name(&"interact")


## Meldung vom Laden (Sicherung geladen / Datei unlesbar), einmal anzeigen.
func _lade_hinweis_zeigen() -> void:
	var text := GameState.lade_hinweis_text()
	if text.is_empty():
		return
	GameState.lade_hinweis = {}
	UiTheme.show_hint(self, Loc.pick("Spielstand", "Save game"), text)


func _oberflaeche_bauen() -> void:
	# Namen über den Gebäuden — zuerst eingehängt, die Tafeln liegen darüber.
	for id in StadtKulisse.ORTE:
		var name_schild := Label.new()
		name_schild.text = ort_name(id, false)
		name_schild.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_schild.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_UNTER)
		name_schild.add_theme_stylebox_override("normal", UiHolz.chip_box(UiTheme.MESSING))
		name_schild.visible = false
		add_child(name_schild)
		_ortsschilder[id] = name_schild
	_kulisse.kamera_bewegt.connect(_ortsschilder_setzen)

	var rand := MarginContainer.new()
	rand.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	rand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for seite in ["margin_left", "margin_top", "margin_right"]:
		rand.add_theme_constant_override(seite, Bildschirm.RAND)
	add_child(rand)
	var kopf := HBoxContainer.new()
	kopf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rand.add_child(kopf)
	# Titel und Stand auf einer Holztafel — sonst laufen sie über Dächer und
	# Markisen der Kulisse (Händlerstand oben links) und sind schwer lesbar.
	var tafel := PanelContainer.new()
	tafel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tafel.add_theme_stylebox_override("panel", UiHolz.box_mit_rand("tafel", 12))
	tafel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	kopf.add_child(tafel)
	_kopf_tafel = tafel
	var links := VBoxContainer.new()
	links.mouse_filter = Control.MOUSE_FILTER_IGNORE
	links.add_theme_constant_override("separation", 0)
	tafel.add_child(links)
	var luecke := Control.new()
	luecke.mouse_filter = Control.MOUSE_FILTER_IGNORE
	luecke.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kopf.add_child(luecke)
	var titel := Label.new()
	titel.text = Loc.pick("Stadt", "Town")
	titel.add_theme_font_size_override("font_size", Bildschirm.TITEL_GROESSE)
	Bildschirm._eingraviert(titel)
	links.add_child(titel)
	# Kurzer Stand unter dem Titel (früher im Hub-Menü).
	_info = Label.new()
	_info.text = stand_text()
	_info.add_theme_font_size_override("font_size", 13)
	_info.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.85))
	links.add_child(_info)
	_menue_knopf = Button.new()
	_menue_knopf.text = Loc.pick("Menü (Esc)", "Menu (Esc)")
	_menue_knopf.custom_minimum_size = Vector2(120, 38)
	_menue_knopf.size_flags_vertical = Control.SIZE_SHRINK_BEGIN  # nicht so hoch wie die Kopftafel
	_menue_knopf.focus_mode = Control.FOCUS_NONE
	_menue_knopf.set_meta(&"nicht_zuerst", true)
	_menue_knopf.pressed.connect(stadt_menue_zeigen)
	kopf.add_child(_menue_knopf)

	# Namensschild unten in der Mitte — nur sichtbar vor einem Ort.
	_schild = Button.new()
	_schild.focus_mode = Control.FOCUS_NONE
	_schild.custom_minimum_size = Vector2(280, 64)
	_schild.add_theme_font_size_override("font_size", 18)
	_schild.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_schild.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_schild.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_schild.offset_bottom = -Bildschirm.RAND * 2
	_schild.visible = false
	_schild.pressed.connect(func() -> void: _betreten(_nah))
	add_child(_schild)

	_fenster_lage = CanvasLayer.new()
	_fenster_lage.layer = 5
	add_child(_fenster_lage)

	var esc := Bildschirm.EscWaechter.new()
	esc.aktion = _esc
	add_child(esc)


## „Gold 120 · Tiefster Boss: Ebene 27 · Mini-Medaillen 2“
static func stand_text() -> String:
	return Loc.pick("Gold %d   ·   %s   ·   Mini-Medaillen %d", "Gold %d   ·   %s   ·   Mini medals %d") \
		% [GameState.gold, boss_text(GameState.tiefste_ebene), GameState.medals]


## „Tiefster Boss: Ebene 27“ (Kopftafel, Spielstände). tiefste_ebene ist der
## Index der Ebene hinter dem Boss, also zugleich dessen Ebene ab 1 gezählt.
static func boss_text(tiefste_ebene: int) -> String:
	if tiefste_ebene <= 0:
		return Loc.pick("Noch kein Boss besiegt", "No boss defeated yet")
	return Loc.pick("Tiefster Boss: Ebene %d", "Deepest boss: floor %d") % tiefste_ebene


## Namen über die Gebäude setzen, im Bild gehalten. Ein Schild, das Held,
## Mitspieler, Kopftafel, Menü-Knopf, Hinweistafel oder ein anderes Schild
## verdecken würde, rückt darunter bzw. darüber; passt es nirgends, bleibt es weg.
func _ortsschilder_setzen() -> void:
	var flaeche := Rect2(Vector2.ZERO, _kulisse.size)
	var belegt: Array[Rect2] = [_kopf_tafel.get_global_rect(), _menue_knopf.get_global_rect()]
	if _schild.visible:
		belegt.append(_schild.get_global_rect())
	belegt.append_array(_kulisse.figuren_rechtecke())
	for id in _ortsschilder:
		var name_schild: Label = _ortsschilder[id]
		name_schild.visible = false
		var ort: Vector2 = StadtKulisse.ORTE[id]["pos"]
		var haus: Variant = _kulisse.bild_punkt(Vector3(ort.x, 1.0, ort.y))
		var dach: Variant = _kulisse.bild_punkt(
			Vector3(ort.x, float(StadtKulisse.ORTE[id]["schild"]), ort.y))
		# Gebäude außerhalb des Bilds: kein Schild am Rand.
		if haus == null or dach == null or not flaeche.grow(80.0).has_point(haus):
			continue
		var groesse := name_schild.get_combined_minimum_size()
		var innen := flaeche.grow(-SCHILD_RAND)
		var lage := Rect2((dach as Vector2) - Vector2(groesse.x * 0.5, groesse.y), groesse)
		lage.position = lage.position.clamp(innen.position, innen.end - groesse)
		var platz: Variant = _freier_platz(lage, belegt, innen)
		if platz == null:
			continue
		name_schild.position = (platz as Rect2).position.round()
		name_schild.size = groesse
		name_schild.visible = true
		belegt.append(platz)


## `lage` selbst oder knapp unter/über dem, was dort steht — null, wenn alles
## belegt ist oder aus `innen` ragt. Unter zuerst: über einer Figur sähe der
## Name wie ihrer aus.
static func _freier_platz(lage: Rect2, belegt: Array[Rect2], innen: Rect2) -> Variant:
	var stellen: Array[Rect2] = [lage]
	for feld in belegt:
		if feld.intersects(lage):
			stellen.append(Rect2(Vector2(lage.position.x, feld.end.y + 4.0), lage.size))
			stellen.append(Rect2(Vector2(lage.position.x, feld.position.y - lage.size.y - 4.0), lage.size))
	for stelle in stellen:
		if innen.encloses(stelle) \
				and not belegt.any(func(feld: Rect2) -> bool: return feld.intersects(stelle)):
			return stelle
	return null


## Name eines Ortes fürs Schild; beim Händler mit abgebbaren Belohnungen
## (`mit_abholbar`, das Schild über dem Stand nennt nur den Namen).
static func ort_name(id: StringName, mit_abholbar := true) -> String:
	match id:
		&"taverne":
			return Loc.pick("Taverne", "Tavern")
		&"haendler":
			var abholbar := GameState.abholbar_anzahl() if mit_abholbar else 0
			var text := Loc.pick("Händler & Alchemist", "Merchant & alchemist")
			if abholbar > 0:
				text += Loc.pick(" (%d abgebbar)", " (%d to claim)") % abholbar
			return text
		&"schmiede":
			return Loc.pick("Schmiede", "Smithy")
		&"portal":
			return Loc.pick("Dungeon-Tor", "Dungeon Gate")
		&"lagerfeuer":
			return Loc.pick("Lagerfeuer", "Campfire")
	return ""


## Was E am Ort tut (zweite Zeile des Schilds).
static func ort_aktion(id: StringName) -> String:
	match id:
		&"portal":
			return Loc.pick("Dungeon betreten", "Enter the dungeon")
		&"lagerfeuer":
			return Loc.pick("Werkstatt & Ausrüstung", "Workshop & equipment")
	return Loc.pick("Betreten", "Enter")


func _unhandled_input(event: InputEvent) -> void:
	if fenster_offen():
		return
	if event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var punkt: Variant = _kulisse.boden_punkt((event as InputEventMouseButton).position)
		if punkt != null:
			_klick_ziel = _klick_ziel_fuer(punkt)
		return
	if event.is_action_pressed(&"interact") and not event.is_echo() and not _nah.is_empty():
		get_viewport().set_input_as_handled()
		_betreten(_nah)


## Klick auf einen Ort (oder nah davor) führt vor seine Tür, sonst zur
## angeklickten Stelle (am Platzrand begrenzt).
func _klick_ziel_fuer(punkt: Vector2) -> Vector2:
	for id in StadtKulisse.ORTE:
		var o: Dictionary = StadtKulisse.ORTE[id]
		var lokal := (punkt - (o["pos"] as Vector2)).rotated(deg_to_rad(float(o["dreh"])))
		var halb: Vector2 = o["halb"]
		if absf(lokal.x) < halb.x + 0.6 and absf(lokal.y) < halb.y + 0.6 \
				or punkt.distance_to(StadtKulisse.tuer(id)) < NAH:
			return StadtKulisse.tuer(id)
	return punkt.limit_length(LAUF_RADIUS)


func _process(delta: float) -> void:
	_koop_praesenz(delta)
	if fenster_offen():
		return
	var dir := Vector2.ZERO
	if Input.is_action_pressed(&"move_left") or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_action_pressed(&"move_right") or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_action_pressed(&"move_up") or Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_action_pressed(&"move_down") or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	laufen(dir, delta)


## Ein Schritt: Tastatur-Richtung (Bildschirm = Platz, die Kamera schaut
## fest nach Norden) oder, ohne Taste, zum Klickziel. Achsen getrennt wie
## im Dungeon, damit man an Hauswänden entlanggleitet.
func laufen(dir: Vector2, delta: float) -> void:
	var weite := TEMPO * delta
	if dir != Vector2.ZERO:
		_klick_ziel = null
	elif _klick_ziel != null:
		dir = (_klick_ziel as Vector2) - held_pos
		weite = minf(weite, dir.length())
		if dir.length() < 0.05:
			_klick_ziel = null
			dir = Vector2.ZERO
	if dir != Vector2.ZERO:
		var schritt := dir.normalized() * weite
		var vorher := held_pos
		if frei(held_pos + Vector2(schritt.x, 0)):
			held_pos.x += schritt.x
		if frei(held_pos + Vector2(0, schritt.y)):
			held_pos.y += schritt.y
		if held_pos.distance_squared_to(vorher) < 0.0000001:
			_klick_ziel = null  # festgelaufen
		else:
			_atmo_nachstellen()
	_kulisse.held_pos = held_pos
	_nah_pruefen()


## Lagerfeuer und Brunnen klingen so laut, wie der Held ihnen nah ist.
func _atmo_nachstellen() -> void:
	Atmo.abstand(&"lagerfeuer", held_pos.distance_to(StadtKulisse.ORTE[&"lagerfeuer"]["pos"]))
	Atmo.abstand(&"brunnen", held_pos.distance_to(StadtKulisse.BRUNNEN))


## Darf der Held hier stehen? Platzrand, Brunnen und feste Orte.
static func frei(p: Vector2) -> bool:
	if p.length() > LAUF_RADIUS:
		return false
	if p.distance_to(StadtKulisse.BRUNNEN) < StadtKulisse.BRUNNEN_RADIUS + HALB:
		return false
	for id in StadtKulisse.ORTE:
		var o: Dictionary = StadtKulisse.ORTE[id]
		if not o["fest"]:
			continue
		var lokal := (p - (o["pos"] as Vector2)).rotated(deg_to_rad(float(o["dreh"])))
		var halb: Vector2 = o["halb"]
		if absf(lokal.x) < halb.x + HALB and absf(lokal.y) < halb.y + HALB:
			return false
	return true


## Nächster Ort, vor dessen Tür der Held steht → Schild zeigen.
func _nah_pruefen() -> void:
	var bester: StringName = &""
	var abstand := NAH
	for id in StadtKulisse.ORTE:
		var d := held_pos.distance_to(StadtKulisse.tuer(id))
		if d < abstand:
			abstand = d
			bester = id
	if bester == _nah:
		return
	_nah = bester
	_schild.visible = not _nah.is_empty()
	if _schild.visible:
		_schild.text = "%s\n[%s] %s" % [ort_name(_nah), Settings.key_name(&"interact"), ort_aktion(_nah)]


func _betreten(id: StringName) -> void:
	if id.is_empty() or _verlassen_laeuft or fenster_offen():
		return
	match id:
		&"portal":
			_portal()
		&"lagerfeuer":
			wahl_zeigen(ort_name(id), [
				[Loc.pick("Skill-Werkstatt", "Skill workshop"), _wechseln.bind(WORKSHOP_SCENE, id)],
				[Loc.pick("Ausrüstung & Inventar", "Equipment & inventory"), _wechseln.bind(INVENTORY_SCENE, id)],
			])
		_:
			_wechseln(ZIELE[id], id)


## Für die KI-Brücke: an die Tür dieses Ortes stellen und öffnen, was E dort
## öffnet. false: kein solcher Ort, oder ein Fenster bzw. ein Wechsel ist offen.
func ki_gehe_zu(ort_id: StringName) -> bool:
	if _verlassen_laeuft or fenster_offen() or not StadtKulisse.ORTE.has(ort_id):
		return false
	_klick_ziel = null
	held_pos = StadtKulisse.tuer(ort_id)
	_kulisse.springen(held_pos, StadtKulisse.front(ort_id))
	_atmo_nachstellen()
	_nah_pruefen()
	_betreten(ort_id)
	return true


## Dungeon-Tor: das Einstiegsfenster. Einen laufenden Dungeon gibt es in der
## Stadt nicht (verlassen ist verlassen) — steht hier doch einer (nach einer
## Co-op-Sitzung als Gast, siehe GameState.eigener_lauf_aktiv), führt das Tor
## ohne Wahl in ihn zurück.
func _portal() -> void:
	if Net.is_guest():
		_gast_portal()
		return
	if GameState.eigener_lauf_aktiv():
		_wechseln(DUNGEON_SCENE, &"portal")
		return
	_einstieg_zeigen()


## Einstiegsfenster: tiefster Boss, offene große Bosse, Tränke, letzter Lauf, darunter
## der Start-Knopf mit der gewählten Ebene. A/D auf ihm (oder ‹ ›) geht einen
## Abschnitt weiter, die beiden Knöpfe darunter springen an die Enden. Ohne
## besiegten Boss gibt es nur Ebene 1. Die Zeilen stehen in einer Scroll-Liste:
## Bei großer Oberfläche bleiben die Knöpfe im Bild.
func _einstieg_zeigen() -> void:
	var tiefste := GameState.tiefste_ebene
	var zeilen: Array[String] = [Loc.pick("Noch kein Boss besiegt.", "No boss defeated yet.") if tiefste <= 0
		else Loc.pick("Tiefster besiegter Boss: Ebene %d", "Deepest boss defeated: floor %d") % tiefste]
	zeilen.append_array(grosse_bosse_zeilen())
	zeilen.append(traenke_zeile())
	zeilen.append_array(portal_zeilen())
	var box := wahl_zeigen(ort_name(&"portal"), [[einstieg_knopf_text(0), _einstieg_starten]], zeilen)
	var liste := Bildschirm.liste_einbauen(box)
	(liste.liste.get_child(0) as Label).add_theme_color_override("font_color", UiTheme.GOLD)
	_einstieg_knopf = box.find_children("*", "Button", false, false)[0] as Button
	var stelle := _einstieg_knopf.get_index()
	_einstieg_vorschau = Label.new()
	_einstieg_vorschau.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_einstieg_vorschau.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_einstieg_vorschau.add_theme_color_override("font_color", UiTheme.INFO)
	box.add_child(_einstieg_vorschau)
	box.move_child(_einstieg_vorschau, stelle + 1)
	# Bricht die Vorschau um, bleibt für die Liste weniger Höhe.
	_einstieg_vorschau.minimum_size_changed.connect(liste._anpassen, CONNECT_DEFERRED)
	if tiefste > 0:
		_einstieg_wahl_bauen(box, stelle)
	_einstieg_setzen(GameState.einstieg_vorgabe())


## Auswahl der Einstiegsebene: ‹ Start › in einer Zeile (ab Platz `stelle` der
## Box), unter der Vorschau die beiden Sprungknöpfe. ‹ › sind nur für die Maus,
## der Tastatur-Fokus bleibt auf dem Start-Knopf.
func _einstieg_wahl_bauen(box: VBoxContainer, stelle: int) -> void:
	var zeile := HBoxContainer.new()
	box.remove_child(_einstieg_knopf)
	zeile.add_child(_einstieg_pfeil("‹", Loc.pick("Vorherige Einstiegsebene", "Previous entry floor"), -1))
	zeile.add_child(_einstieg_knopf)
	zeile.add_child(_einstieg_pfeil("›", Loc.pick("Nächste Einstiegsebene", "Next entry floor"), 1))
	_einstieg_knopf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_einstieg_knopf.gui_input.connect(_einstieg_taste)
	box.add_child(zeile)
	box.move_child(zeile, stelle)
	var spruenge := HBoxContainer.new()
	for sprung in [[Loc.pick("Ebene 1", "Floor 1"), 0], [Loc.pick("Tiefster Einstieg (%d)", "Deepest entry (%d)")
			% (GameState.tiefste_ebene + 1), GameState.tiefste_ebene]]:
		var knopf := Button.new()
		knopf.text = sprung[0]
		knopf.custom_minimum_size.y = 40
		knopf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		knopf.pressed.connect(func() -> void:
			_einstieg_setzen(int(sprung[1]))
			_einstieg_knopf.grab_focus())
		spruenge.add_child(knopf)
	box.add_child(spruenge)
	box.move_child(spruenge, stelle + 2)


func _einstieg_pfeil(text: String, tipp: String, schritt: int) -> Button:
	var knopf := Button.new()
	knopf.text = text
	knopf.tooltip_text = tipp
	knopf.custom_minimum_size = Vector2(36, 46)
	knopf.focus_mode = Control.FOCUS_NONE
	knopf.pressed.connect(func() -> void:
		_einstieg_setzen(einstieg_ebene + schritt * DungeonGenerator.BOSS_ALLE))
	return knopf


## A/D (ui_left/ui_right) auf dem Start-Knopf: einen Einstieg zurück oder
## weiter; gehaltene Taste wiederholt. Auch am Ende der Reihe bleibt der Fokus.
func _einstieg_taste(event: InputEvent) -> void:
	var schritt := 0
	if Settings.richtung_gedrueckt(event, &"ui_right"):
		schritt = 1
	elif Settings.richtung_gedrueckt(event, &"ui_left"):
		schritt = -1
	if schritt == 0:
		return
	_einstieg_setzen(einstieg_ebene + schritt * DungeonGenerator.BOSS_ALLE)
	accept_event()


## Einstieg wählen (Ebenen-Index, begrenzt auf die erlaubten) und das offene
## Fenster nachziehen.
func _einstieg_setzen(ebene: int) -> void:
	einstieg_ebene = clampi(ebene, 0, GameState.tiefste_ebene)
	if is_instance_valid(_einstieg_knopf):
		_einstieg_knopf.text = einstieg_knopf_text(einstieg_ebene)
	if is_instance_valid(_einstieg_vorschau):
		_einstieg_vorschau.text = einstieg_vorschau_text(einstieg_ebene)


static func einstieg_knopf_text(ebene: int) -> String:
	return Loc.pick("Betreten ab Ebene %d", "Enter from floor %d") % (ebene + 1)


## „Gegnerstufe 19 · Party-Schnitt 17 · Großer Boss auf Ebene 30“ zu einem
## Einstieg. Die Stufe ist die der Ebene selbst, wie später im Dungeon (dunkle
## Ebene: +1).
static func einstieg_vorschau_text(ebene: int) -> String:
	var boss := ebene + DungeonGenerator.BOSS_ALLE
	var ziel := (Loc.pick("Großer Boss auf Ebene %d", "great boss on floor %d")
		if DungeonGenerator.ist_grosser_boss(boss - 1)
		else Loc.pick("Boss auf Ebene %d", "boss on floor %d")) % boss
	return Loc.pick("Gegnerstufe %d  ·  Party-Schnitt %d  ·  %s",
		"Enemy tier %d  ·  party average %d  ·  %s") % [
		DungeonGenerator.gegner_stufe(HauptDungeon.karte_fuer(ebene), ebene),
		GameState.average_party_level(), ziel]


func _einstieg_starten() -> void:
	# Ein zweiter Druck darf keinen zweiten Lauf starten; als Co-op-Gast gibt es
	# keinen eigenen.
	if _verlassen_laeuft or Net.is_guest():
		return
	GameState.start_run(einstieg_ebene)
	_wechseln(DUNGEON_SCENE, &"portal")


## Offene große Bosse mit Namen: der nächste, darunter die Ebenen der offenen
## vor dem tiefsten Einstieg („Offen: Ebene 15, 30“). Leer, wenn alle zehn
## besiegt sind.
static func grosse_bosse_zeilen() -> Array[String]:
	var zeilen: Array[String] = []
	var id := GameState.naechster_grosser_boss()
	if id == &"":
		return zeilen
	zeilen.append(Loc.pick("Nächster großer Boss: Ebene %d · %s", "Next great boss: floor %d · %s")
		% [int(GrosseBosse.BOSSE[id]["ebene"]) + 1, GrosseBosse.anzeige_name(id)])
	var davor := GameState.offene_grosse_bosse_davor()
	if not davor.is_empty():
		zeilen.append((Loc.pick("Offen: Ebene %s", "Open: floor %s") if davor.size() == 1
			else Loc.pick("Offen: Ebene %s", "Open: floors %s"))
			% ", ".join(davor.map(func(ebene: int) -> String: return str(ebene))))
	return zeilen


## „Tränke im Inventar: Aldric 4 · Mira 0 · Vorrat: 6“: was in den Dungeon mitkommt
## und was in der Stadt bleibt. Es zählen die eigenen Helden, bei einem Co-op-Gast nur
## der, den er zum Host mitgebracht hat.
static func traenke_zeile() -> String:
	var helden := GameState.eigene_helden()
	if Net.is_guest() and Net.mein_held() != null:
		helden = [Net.mein_held()]
	var teile: Array[String] = []
	for held in helden:
		teile.append("%s\u00a0%d" % [held.display_name, held.items.size()])  # Name und Zahl nie getrennt umbrechen
	var vorrat := 0
	for id in GameState.consumables:
		vorrat += GameState.consumable_count(id)
	teile.append(Loc.pick("Vorrat:\u00a0%d", "Stock:\u00a0%d") % vorrat)
	return Loc.pick("Tränke im Inventar: ", "Potions in inventory: ") + "  ·  ".join(teile)


## Zeilen zum letzten Lauf mit Ausgang und Bilanz (leer, wenn es noch keinen
## gab). Läufe aus der Zeit der Karten nennen keinen Einstieg.
static func portal_zeilen() -> Array[String]:
	var lauf := GameState.letzter_lauf
	var zeilen := GameState.lauf_zeilen(lauf)
	if zeilen.is_empty():
		return zeilen
	if GameState.einstieg_text(lauf).is_empty():
		zeilen.push_front(Loc.pick("Letzter Lauf", "Last run"))
	else:
		zeilen[0] = Loc.pick("Letzter Lauf: %s", "Last run: %s") % zeilen[0]
	return zeilen


## Co-op: eigene Position melden (Net drosselt) und die Mitspieler auf dem
## Platz zeigen — auch während ein Fenster offen ist.
func _koop_praesenz(delta: float, drin := "") -> void:
	if not Net.is_online() or _kulisse == null:
		return
	Net.update_presence(held_pos * Net.STADT_PX, Net.ORT_STADT, _kulisse.blick(), drin)
	_kulisse.mitspieler_setzen(mitspieler_ziele(), delta)


## Mitspieler in der Stadt für die Kulisse: Position in Welteinheiten, Schild
## mit dem Gebäude, in dem er gerade ist („Mira · Schmiede“).
static func mitspieler_ziele() -> Dictionary:
	var ziele := {}
	for wer in Net.spieler_am_ort(Net.ORT_STADT):
		var info: Dictionary = Net.remote_players[wer]
		var drin := String(info.get("drin", ""))
		ziele[wer] = {"pos": (info["pos"] as Vector2) / Net.STADT_PX, "blick": float(info.get("blick", 0.0)),
			"aus": info.get("aus", {}), "tile": int(info.get("tile", -1)),
			"text": wer if drin.is_empty() else "%s · %s" % [wer, ort_name(StringName(drin))]}
	return ziele


## Co-op-Gast am Dungeon-Tor: Den Dungeon öffnet der Host. Läuft er, geht es
## hinein (beitreten bzw. fortsetzen), sonst ein kurzer Hinweis. Ist der Host in
## einer Portal-Karte, geht der Beitritt erst nach seiner Rückkehr.
func _gast_portal() -> void:
	if GameState.coop_guest_run and not GameState.current_run.is_empty():
		_wechseln(DUNGEON_SCENE, &"portal")
		return
	var dungeon := Net.offener_dungeon()
	if dungeon.is_empty():
		wahl_zeigen(ort_name(&"portal"), [], [Loc.pick("Der Host hat gerade keinen Dungeon geöffnet.",
			"The host has no dungeon open right now.")])
		return
	var ebene_text := Loc.pick("Ebene %d", "Floor %d") % (int(dungeon.get("ebene", 0)) + 1)
	if bool(dungeon.get("in_portal", false)):
		wahl_zeigen(ort_name(&"portal"), [], [ebene_text, Loc.pick(
			"%s ist in einer Portal-Karte. Der Beitritt ist nach der Rückkehr möglich.",
			"%s is in a portal map. Joining is possible after the return.") % String(dungeon.get("host", "?"))])
		return
	wahl_zeigen(ort_name(&"portal"), [
		[Loc.pick("Dungeon von %s beitreten", "Join %s's dungeon") % String(dungeon.get("host", "?")),
			func() -> void:
				fenster_schliessen()
				herkunft = &"portal"
				Net.request_dungeon_join()],
	], [ebene_text, traenke_zeile()])


## In ein Menü wechseln; zurück steht der Held wieder vor `von`.
func _wechseln(pfad: String, von: StringName) -> void:
	if _verlassen_laeuft:
		return
	_verlassen_laeuft = true
	# Co-op: die anderen sehen den Helden vor der Tür, „im Gebäude“.
	if Net.is_online() and StadtKulisse.ORTE.has(von):
		Net.praesenz_erneuern()
		_koop_praesenz(0.0, String(von))
	herkunft = von
	GameState.ui_return_scene = ""
	# Tür und Dungeon-Tor klingen selbst. Aus einem Fenster heraus klickt schon
	# der Knopf; ohne Fenster (E vor dem Ort) wäre der Wechsel sonst stumm.
	if pfad == DUNGEON_SCENE:
		Sfx.play(&"treppe")
	elif von in TUEREN:
		Sfx.play(&"tuer")
	elif not eigenes_fenster_offen():
		Sfx.play(&"menue")
	Blende.zu(pfad, Blende.Art.ORT if pfad == DUNGEON_SCENE else Blende.Art.MENUE)


# --- Fenster: Wahl und Stadt-Menü ------------------------------------------------

## Hält den Helden an: eigenes Fenster (Wahl, Stadt-Menü), ein Hinweis
## (Willkommen, Laden — UiTheme.show_hint) oder die Wahl nach einem ersten Sieg,
## solange es offen ist.
func fenster_offen() -> bool:
	return eigenes_fenster_offen() or hinweis_offen() or BossWahlFenster.offenes(self) != null


## Nur das eigene Fenster (Wahl, Stadt-Menü), ohne Hinweise.
func eigenes_fenster_offen() -> bool:
	return is_instance_valid(_fenster) and not _fenster.is_queued_for_deletion()


## Offener Hinweis (UiTheme.show_hint hängt eine eigene Ebene an die Szene).
func hinweis_offen() -> bool:
	return _hinweis() != null


func _hinweis() -> CanvasLayer:
	for kind in get_children():
		if kind is CanvasLayer and kind != _fenster_lage and not kind.is_queued_for_deletion() \
				and (kind as CanvasLayer).layer == UiTheme.HINWEIS_EBENE:
			return kind
	return null


func _esc() -> void:
	if hinweis_offen():
		return  # der Hinweis schließt mit OK, Esc öffnet nichts darunter
	if eigenes_fenster_offen():
		fenster_schliessen()
	elif not _verlassen_laeuft:
		stadt_menue_zeigen()


func fenster_schliessen() -> void:
	if eigenes_fenster_offen():
		Bewegung.zu(_fenster)
		if _fenster_freigeben.is_valid():
			_fenster_freigeben.call()
	_fenster = null


## Grenze der beiden Fensterflächen (Anteil der Bildbreite) und ab welcher
## Lage (x) der Held in der rechten Bildhälfte steht.
const FENSTER_ANKER := 0.5
const HELD_RECHTS_AB := 0.3


## Kleines Fenster mit Titel und Knöpfen [[Text, Callable], …] plus
## „Zurück“; WASD + E bedienbar, Esc schließt. Gibt die Tafel-Box zurück.
func wahl_zeigen(titel: String, optionen: Array, zeilen: Array[String] = []) -> VBoxContainer:
	fenster_schliessen()
	_klick_ziel = null
	Sfx.play(&"menue")
	var fenster := Bildschirm.fenster(_fenster_lage)
	_fenster = fenster["mitte"]
	# Das Fenster steht mittig in der Bildhälfte, in der der Held nicht ist.
	var held_rechts := held_pos.x > HELD_RECHTS_AB
	_fenster.anchor_left = 0.0 if held_rechts else FENSTER_ANKER
	_fenster.anchor_right = FENSTER_ANKER if held_rechts else 1.0
	_fenster.offset_left = 0.0
	_fenster.offset_right = 0.0
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	fenster["tafel"].add_child(box)
	box.add_child(Bildschirm.fenster_titel(titel))
	for zeile in zeilen:
		var label := Label.new()
		label.text = zeile
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.72))
		box.add_child(label)
	var erster: Button = null
	for option in optionen:
		var knopf := Button.new()
		knopf.text = option[0]
		knopf.custom_minimum_size = Vector2(300, 46)
		knopf.pressed.connect(option[1])
		box.add_child(knopf)
		if erster == null:
			erster = knopf
	var zurueck_knopf := Button.new()
	zurueck_knopf.text = Loc.pick("Zurück (Esc)", "Back (Esc)")
	zurueck_knopf.custom_minimum_size = Vector2(300, 40)
	zurueck_knopf.pressed.connect(fenster_schliessen)
	box.add_child(zurueck_knopf)
	_fenster_freigeben = UiTheme.fokus_einsperren(_fenster)
	(erster if erster != null else zurueck_knopf).grab_focus.call_deferred()
	return box


## Stadt-Menü (Esc): Lexikon, Speichern, Hauptmenü; dazu Spielstand und Version.
func stadt_menue_zeigen() -> void:
	var slot := Loc.pick("Spielstand-Slot %d", "Save slot %d") % SaveManager.active_slot \
		+ (Loc.pick(" (Speichern gesperrt)", " (saving locked)") if GameState.slot_gesperrt else "") \
		+ "   ·   v" + str(ProjectSettings.get_setting("application/config/version", "dev"))
	var box := wahl_zeigen(Loc.pick("Stadt-Menü", "Town menu"), [
		[Loc.pick("Lexikon", "Encyclopedia"), _lexikon],
		[Loc.pick("Speichern", "Save"), func() -> void: pass],
		[Loc.pick("Hauptmenü", "Main menu"), _hauptmenue],
	], [stand_text(), slot])
	# Speichern meldet sich im Knopf selbst („Gespeichert!“), das Fenster bleibt offen.
	for knopf in box.find_children("*", "Button", false, false):
		if (knopf as Button).text == Loc.pick("Speichern", "Save"):
			var speichern := knopf as Button
			speichern.pressed.connect(func() -> void:
				var ok := GameState.save_game()
				speichern.text = Loc.pick("Gespeichert!", "Saved!") if ok else Loc.pick("Fehler!", "Failed!")
				# Tween am Knopf: stirbt mit ihm, wenn das Fenster vorher schließt.
				var zurueck_tween := speichern.create_tween()
				zurueck_tween.tween_interval(1.5)
				zurueck_tween.tween_callback(func() -> void:
					speichern.text = Loc.pick("Speichern", "Save")))


func _lexikon() -> void:
	rueck_pos = held_pos
	_wechseln(LEXICON_SCENE, &"")


func _hauptmenue() -> void:
	if _verlassen_laeuft:
		return
	_verlassen_laeuft = true
	GameState.ui_return_scene = ""
	if Net.is_online():
		Net.update_presence(Vector2.ZERO, -1)  # vom Platz abmelden
	Blende.zu(TITLE_SCENE, Blende.Art.ORT)
