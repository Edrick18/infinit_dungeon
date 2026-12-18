class_name DungeonHud
extends Control
## HUD des Dungeons im STIL-3D-Look: oben links Kartentitel mit Wert-Chips,
## unten links die Party als Mini-Karten (Porträt, Name mit Level, HP- und
## MP-Balken mit Zahl, Marken für Brand/Gift/Blutung), unten rechts die
## Tasten, oben mittig Meldungen. Die Minimap hängt die Dungeon-Szene selbst
## oben rechts ein.

const CHIP_FARBE := Color(UiTheme.TEXT, 0.07)
## Minimap-Rand zum Bildrand + Luft zur Meldung (meldung_zeigen).
const MELDUNG_ABSTAND := 24.0

## Schaden durch Brand/Gift/Blutung beim Laufen: so lange steht die Zahl an
## der Party-Karte, dann blendet sie aus — zusammen kürzer als der Takt der
## Ticks (DOT_TAKT der Dungeon-Szene), jede Zahl ist weg, bevor die nächste kommt.
const SCHADEN_STEHT := 0.9
const SCHADEN_BLENDET := 0.6

var _titel: Label
var _kopf: PanelContainer      ## Tafel oben links (Titel + Chips)
var _chips := {}       ## Schlüssel » Label
var _chip_reihe: HFlowContainer
var _party_leiste: HBoxContainer
var _tasten: GridContainer     ## Tastenhinweise unten rechts
var _karten := {}      ## Combatant » Karte (Schlüssel siehe _party_karte)
var _studio: PortraitStudio
var _meldung: Label
var _meldung_tafel: PanelContainer
## Icon-Zeile über dem Meldungstext (Truhe, Tresor, Risiko-Truhe): Gold,
## Item, Mini-Medaille, Material. Texturen erst im nächsten Bild (wie die
## Beute im Sieg-Fenster) — das Öffnen der Truhe ruckelt nicht.
const MELDUNG_ICON := 30
var _meldung_icons: HBoxContainer
var _icons_offen: Array = []  ## [TextureRect, Dictionary]


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_studio = PortraitStudio.new()
	add_child(_studio)

	# Oben links: Titel + Chips
	_kopf = _tafel()
	_kopf.position = Vector2(10, 8)
	add_child(_kopf)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kopf.add_child(box)
	_titel = Label.new()
	_titel.add_theme_font_size_override("font_size", 18)
	_titel.add_theme_color_override("font_color", UiTheme.GOLD)
	box.add_child(_titel)
	_chip_reihe = HFlowContainer.new()
	_chip_reihe.add_theme_constant_override("h_separation", 6)
	# Zeilen eng: auch mit umgebrochenen Chips endet die Tafel über der
	# Meldung in der Bildmitte (deren offset_top weiter unten).
	_chip_reihe.add_theme_constant_override("v_separation", 2)
	_chip_reihe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_chip_reihe)
	for schluessel in ["stufe", "ebene", "ziel", "serie", "gegner", "gold", "regel", "tresor", "segen"]:
		_chip_reihe.add_child(_chip(schluessel))
	resized.connect(_chips_einpassen)

	# Unten links: Party-Karten (wachsen nach oben)
	_party_leiste = HBoxContainer.new()
	_party_leiste.add_theme_constant_override("separation", 8)
	_party_leiste.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_leiste.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_party_leiste.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 10)
	add_child(_party_leiste)

	# Unten rechts: Tasten
	_tasten = GridContainer.new()
	_tasten.columns = 8  # vier Paare in einer Zeile (_tasten_einpassen)
	_tasten.add_theme_constant_override("h_separation", 6)
	_tasten.add_theme_constant_override("v_separation", 4)
	_tasten.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tasten.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_tasten.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_tasten.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	add_child(_tasten)
	for paar in [[Settings.key_name(&"open_inventory"), Loc.pick("Inventar & Tränke", "Inventory & potions")],
			[Settings.key_name(&"open_workshop"), Loc.pick("Werkstatt", "Workshop")],
			["Esc", Loc.pick("Verlassen", "Leave")], [Loc.pick("Mausrad", "Wheel"), "Zoom"]]:
		var kappe := _taste(paar[0])
		kappe.size_flags_horizontal = Control.SIZE_SHRINK_END  # nicht auf die Spaltenbreite ziehen
		_tasten.add_child(kappe)
		var text := Label.new()
		text.text = paar[1] + "   "
		text.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		text.modulate = UiTheme.HALB
		_tasten.add_child(text)
	resized.connect(_tasten_einpassen)
	_party_leiste.minimum_size_changed.connect(_tasten_einpassen)

	# Oben mittig: Meldungen (nur sichtbar, wenn es etwas zu sagen gibt)
	var mitte := CenterContainer.new()
	mitte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mitte.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	mitte.grow_horizontal = Control.GROW_DIRECTION_BOTH  # sonst wächst die Meldung nur nach rechts
	mitte.offset_top = 92
	add_child(mitte)
	_meldung_tafel = _tafel()
	_meldung_tafel.visible = false
	mitte.add_child(_meldung_tafel)
	var meldung_box := VBoxContainer.new()
	meldung_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meldung_box.add_theme_constant_override("separation", 4)
	_meldung_tafel.add_child(meldung_box)
	_meldung_icons = HBoxContainer.new()
	_meldung_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meldung_icons.alignment = BoxContainer.ALIGNMENT_CENTER
	_meldung_icons.add_theme_constant_override("separation", 6)
	_meldung_icons.visible = false
	meldung_box.add_child(_meldung_icons)
	_meldung = Label.new()
	_meldung.add_theme_font_size_override("font_size", 16)
	_meldung.add_theme_color_override("font_color", UiTheme.BELOHNUNG)
	_meldung.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meldung_box.add_child(_meldung)


## Einmal pro Bild: Titel, Werte und Zustand der Party spiegeln. Balken und
## Sichtbarkeit setzen sich nur bei neuem Wert; Marken und Level-Text werden
## nur bei Änderung neu gebaut.
func aktualisieren(titel: String, werte: Dictionary, party: Array) -> void:
	_titel.text = titel
	var chips_neu := false
	for schluessel in werte:
		if _chips.has(schluessel) and _chips[schluessel].text != werte[schluessel]:
			_chips[schluessel].text = werte[schluessel]
			_chips[schluessel].get_parent().visible = not String(werte[schluessel]).is_empty()
			chips_neu = true
	if chips_neu:
		_chips_einpassen()
	for held in _karten.keys():
		if held not in party:
			_karten[held]["root"].queue_free()
			_karten.erase(held)
	for held: Combatant in party:
		if not _karten.has(held):
			_karten[held] = _party_karte(held)
		var karte: Dictionary = _karten[held]
		PartyZustand.balken_spiegeln(karte["hp"], karte["mp"], held)
		PartyZustand.marken_setzen(karte["marken"], held)
		if karte["stufe_wert"] != held.level:
			karte["stufe_wert"] = held.level
			karte["stufe"].text = PartyZustand.stufe_text(held)
		karte["punkte"].visible = PartyZustand.offene_punkte(held) > 0
		karte["root"].modulate = Color.WHITE if held.is_alive() else UiTheme.INAKTIV


## Schaden, den Brand, Gift oder Blutung einem Helden beim Laufen zufügen:
## kurze Zahl über seinem Porträt. Die Meldungszeile bleibt dabei frei — der
## Tick kommt alle paar Sekunden und verdrängte dort Truhen und Ereignisse.
func schaden_zeigen(held: Combatant, schaden: int) -> void:
	if schaden <= 0 or not _karten.has(held) or not is_inside_tree():
		return
	var karte: Dictionary = _karten[held]
	var zahl: Label = karte["schaden"]
	var laeuft: Tween = karte["tween"]
	if laeuft != null and laeuft.is_valid():
		laeuft.kill()
	zahl.text = "−%d" % schaden
	zahl.modulate.a = 1.0
	zahl.visible = true
	var tween := zahl.create_tween()
	tween.tween_interval(SCHADEN_STEHT)
	tween.tween_property(zahl, ^"modulate:a", 0.0, SCHADEN_BLENDET)
	tween.tween_callback(zahl.hide)
	karte["tween"] = tween


## Gerade gezeigte Schadenszahl an der Karte des Helden, sonst leer
## (Dev/Selbsttest).
func schaden_text(held: Combatant) -> String:
	if not _karten.has(held):
		return ""
	var zahl: Label = _karten[held]["schaden"]
	return zahl.text if zahl.visible else ""


## Die Chip-Zeile ist so breit wie ihre Chips, höchstens bis vor die Minimap
## oben rechts. Was nicht mehr passt (mehrere Sonderregeln, Tresor und Segen
## zugleich), bricht in eine zweite Zeile um, statt unter die Minimap zu
## laufen. Eine Flow-Zeile kennt ihre Wunschbreite nicht selbst — sie wird
## hier gesetzt, nur wenn sich ein Chip oder die Bildgröße ändert.
## Ist das Bild schmal (Oberfläche größer gestellt), stehen die Hinweise in
## mehreren Zeilen — sonst lägen sie unter den Party-Karten. Gemessen: so
## wenige Zeilen wie möglich.
func _tasten_einpassen() -> void:
	# 10 und 12 = Abstände links der Party-Karten und rechts der Hinweise.
	var frei := size.x - 10.0 - _party_leiste.get_combined_minimum_size().x - 12.0 - 12.0
	for spalten: int in [8, 4, 2]:
		_tasten.columns = spalten
		if _tasten.get_combined_minimum_size().x <= frei:
			return


func _chips_einpassen() -> void:
	var abstand := _chip_reihe.get_theme_constant(&"h_separation")
	var breite := 0.0
	for chip: Control in _chip_reihe.get_children():
		if chip.visible:
			breite += chip.get_combined_minimum_size().x + (abstand if breite > 0.0 else 0)
	if size.x > 0.0:
		var rand := _kopf.get_theme_stylebox(&"panel").get_minimum_size().x
		breite = minf(breite, size.x - _kopf.position.x - rand - Minimap.MAX_GROESSE - MELDUNG_ABSTAND)
	_chip_reihe.custom_minimum_size.x = maxf(breite, 0.0)


## `icons`: Einträge {"symbol": &"gold"|&"medaille"|&"schatzkarte"},
## {"base": ItemBase} oder {"material": id} — in dieser Reihenfolge über dem Text.
func meldung_zeigen(text: String, icons: Array = []) -> void:
	_meldung.autowrap_mode = TextServer.AUTOWRAP_OFF
	_meldung.custom_minimum_size.x = 0
	_meldung.text = text
	_meldung_tafel.visible = text != ""
	_icons_bauen(icons if text != "" else [])
	# Lange Meldungen (Truhe mit langem Itemnamen, Gold, Medaille …) brechen
	# um, statt unter die Minimap oben rechts zu wachsen: höchstens so breit,
	# dass links und rechts die Minimap samt Rand frei bleibt.
	if _meldung.is_inside_tree():
		var rand := _meldung_tafel.get_theme_stylebox(&"panel").get_minimum_size().x
		var grenze := get_viewport_rect().size.x - 2.0 * (Minimap.MAX_GROESSE + MELDUNG_ABSTAND) - rand
		if _meldung.get_minimum_size().x > grenze:
			_meldung.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_meldung.custom_minimum_size.x = grenze


func meldung() -> String:
	return _meldung.text


## Anzahl der Icons über der Meldung (Dev/Selbsttest).
func meldung_icons() -> int:
	return _meldung_icons.get_child_count() if _meldung_icons.visible else 0


func _icons_bauen(icons: Array) -> void:
	for kind in _meldung_icons.get_children():
		_meldung_icons.remove_child(kind)
		kind.queue_free()
	_icons_offen.clear()
	_meldung_icons.visible = not icons.is_empty()
	for eintrag: Dictionary in icons:
		var bild := UiHolz.icon(null, MELDUNG_ICON)
		_meldung_icons.add_child(bild)
		_icons_offen.append([bild, eintrag])
	if not _icons_offen.is_empty():
		_icons_setzen.call_deferred()


func _icons_setzen() -> void:
	var liste := _icons_offen.duplicate()
	_icons_offen.clear()
	if _studio == null or not is_instance_valid(_studio):
		return
	for e in liste:
		var bild: TextureRect = e[0]
		var eintrag: Dictionary = e[1]
		if not is_instance_valid(bild):
			continue
		# Figuren erst beim Rendern bauen (verteilt auf die nächsten Bilder).
		_studio.bauen_verzoegern = true
		if eintrag.get("item") is ItemInstance:
			bild.texture = GegenstandIcons.textur_item(_studio, eintrag["item"])
		elif eintrag.get("base") is ItemBase:
			bild.texture = GegenstandIcons.textur(_studio, eintrag["base"])
		elif eintrag.has("material"):
			bild.texture = VorratIcons.material(_studio, StringName(eintrag["material"]))
		else:
			bild.texture = VorratIcons.symbol(_studio, StringName(eintrag.get("symbol", &"gold")))
		_studio.bauen_verzoegern = false


## Karte eines Helden: "root" (Tafel), "name", "stufe" (Label „L12“) mit
## "stufe_wert" (gezeigtes Level), "punkte" (Zeichen für unverteilte Status-
## oder Skillpunkte), "hp", "mp", "marken" (Brand/Gift/Blutung,
## PartyZustand.marken), "schaden" (Zahl über dem Porträt) mit "tween".
func _party_karte(held: Combatant) -> Dictionary:
	var tafel := _tafel()
	tafel.custom_minimum_size = Vector2(176, 0)
	_party_leiste.add_child(tafel)
	var reihe := HBoxContainer.new()
	reihe.add_theme_constant_override("separation", 8)
	reihe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tafel.add_child(reihe)
	var bild := TextureRect.new()
	bild.texture = _studio.textur(FigurenBau.schluessel_fuer(held),
		func() -> Node3D: return FigurenBau.held_aus(held))
	bild.custom_minimum_size = Vector2(40, 40)
	bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	reihe.add_child(bild)
	var schaden := Label.new()
	schaden.mouse_filter = Control.MOUSE_FILTER_IGNORE
	schaden.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	schaden.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	schaden.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	schaden.add_theme_font_size_override("font_size", 15)
	schaden.add_theme_color_override("font_color", KampfUi.HP_KRITISCH.lightened(0.25))
	schaden.add_theme_constant_override("outline_size", 4)
	schaden.add_theme_color_override("font_outline_color", UiTheme.KERBE)
	schaden.visible = false
	bild.add_child(schaden)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reihe.add_child(box)
	# Kopfzeile: der Name kürzt sich, Level und Punkte-Zeichen bleiben ganz.
	var kopf := HBoxContainer.new()
	kopf.add_theme_constant_override("separation", 4)
	kopf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(kopf)
	var name_label := Label.new()
	name_label.text = held.display_name
	name_label.add_theme_font_size_override("font_size", 13)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # gekürzt = „…“
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kopf.add_child(name_label)
	var stufe := Label.new()
	stufe.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	stufe.modulate = UiTheme.HALB
	kopf.add_child(stufe)
	var punkte := Label.new()
	punkte.text = "+"
	punkte.add_theme_font_size_override("font_size", 13)
	punkte.add_theme_color_override("font_color", UiTheme.GOLD)
	punkte.visible = false
	kopf.add_child(punkte)
	var hp := PartyZustand.hp_balken()
	box.add_child(hp)
	var mp := PartyZustand.mp_balken()
	box.add_child(mp)
	var marken := PartyZustand.marken()
	box.add_child(marken)
	return {"root": tafel, "name": name_label, "stufe": stufe, "stufe_wert": -1, "punkte": punkte,
		"hp": hp, "mp": mp, "marken": marken, "schaden": schaden, "tween": null}


func _tafel() -> PanelContainer:
	var tafel := PanelContainer.new()
	tafel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stil := UiTheme.glas_tafel()
	stil.set_corner_radius_all(10)
	stil.border_width_top = 2
	stil.border_color = Color(UiTheme.TEXT, 0.1)
	tafel.add_theme_stylebox_override("panel", stil)
	return tafel


## Chip ohne Text: unsichtbar, bis aktualisieren() ihm einen Wert gibt.
func _chip(schluessel: String) -> Control:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.visible = false
	var stil := StyleBoxFlat.new()
	stil.bg_color = CHIP_FARBE
	stil.set_corner_radius_all(9)
	stil.content_margin_left = 8
	stil.content_margin_right = 8
	stil.content_margin_top = 1
	stil.content_margin_bottom = 1
	chip.add_theme_stylebox_override("panel", stil)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	chip.add_child(label)
	_chips[schluessel] = label
	return chip


## Tastenkappe im Knopf-Look (Unterkante wie die UI-Knöpfe).
func _taste(text: String) -> Control:
	var kappe := PanelContainer.new()
	kappe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stil := StyleBoxFlat.new()
	stil.bg_color = UiTheme.BUTTON
	stil.set_corner_radius_all(5)
	stil.border_width_bottom = 3
	stil.border_color = UiTheme.BUTTON_KANTE
	stil.content_margin_left = 7
	stil.content_margin_right = 7
	stil.content_margin_top = 1
	stil.content_margin_bottom = 1
	kappe.add_theme_stylebox_override("panel", stil)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	label.add_theme_color_override("font_color", UiTheme.GOLD)
	kappe.add_child(label)
	return kappe
