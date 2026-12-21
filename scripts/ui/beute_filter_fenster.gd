class_name BeuteFilterFenster
extends RefCounted
## Fenster „Auto-Verkauf“ (Lutz 2026-12-18: ein Filter für Seltenheit, Arten,
## Werte — alles einstellbar). Öffnet im Inventar; die Regeln stehen in
## BeuteFilter, gespeichert werden sie in Settings.beute_filter.
## Alles ist mit WASD + E bedienbar, Esc schließt. Die Auswahlknöpfe sind
## Umschalter: gedrückt (golden) = angehakt.

const META := &"beute_filter_fenster"
const BREITE := 600


## Offenes Fenster unter `parent` oder null.
static func offenes(parent: Node) -> CanvasLayer:
	for kind in parent.get_children():
		if kind is CanvasLayer and kind.has_meta(META) and not kind.is_queued_for_deletion():
			return kind
	return null


## Öffnet das Fenster. `geaendert` wird nach jedem Verkauf gerufen (das Inventar
## frischt Taschen und Raster auf), `zu` beim Schließen.
static func oeffnen(parent: Node, geaendert := Callable(), zu := Callable()) -> CanvasLayer:
	var vorhanden := offenes(parent)
	if vorhanden != null:
		return vorhanden
	var layer := CanvasLayer.new()
	layer.layer = 90
	layer.set_meta(META, true)
	layer.set_meta(&"geaendert", geaendert)
	layer.set_meta(&"zu", zu)
	parent.add_child(layer)
	# Merksatz: Anker VOR dem Einhängen setzen.
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.KERBE, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.theme = UiTheme.get_theme()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(BREITE, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	panel.add_child(box)
	_bauen(layer, box)
	Bewegung.ebene_auf(layer)
	layer.set_meta(&"freigeben", UiTheme.fokus_einsperren(center))
	var esc := Bildschirm.EscWaechter.new()
	esc.aktion = func() -> void: schliessen(layer)
	layer.add_child(esc)
	Sfx.play(&"menue")
	return layer


static func schliessen(layer: CanvasLayer) -> void:
	if layer.is_queued_for_deletion():
		return
	Settings.save_settings()
	var freigeben: Variant = layer.get_meta(&"freigeben", null)
	if freigeben is Callable and (freigeben as Callable).is_valid():
		(freigeben as Callable).call()
	layer.remove_meta(&"freigeben")
	var zu: Variant = layer.get_meta(&"zu", null)
	Bewegung.zu(layer)
	if zu is Callable and (zu as Callable).is_valid():
		(zu as Callable).call()


static func _bauen(layer: CanvasLayer, box: VBoxContainer) -> void:
	var filter: Dictionary = Settings.beute_filter
	box.add_child(Bildschirm.fenster_titel(Loc.pick("Auto-Verkauf", "Auto-sell"), true))
	var anfang := box.get_child_count()

	var an := CheckButton.new()
	an.text = Loc.pick("Beute automatisch verkaufen", "Sell loot automatically")
	an.button_pressed = bool(filter["an"])
	box.add_child(an)
	box.add_child(_text(Loc.pick(
		"Verkauft wird, was alle Bedingungen erfüllt. Aus: nur „Jetzt verkaufen“ wendet den Filter an.",
		"Sold is what meets every condition. Off: only “Sell now” applies the filter."), UiTheme.TEXT_DIM))

	var seltenheit := _abschnitt(box, Loc.pick("Seltenheit", "Rarity"))
	for r in Enums.Rarity.values():
		var knopf := _umschalter(LootGenerator.rarity_name(r), (filter["seltenheit"] as Array).has(int(r)),
			LootGenerator.RARITY_COLORS[r])
		knopf.toggled.connect(func(gedrueckt: bool) -> void:
			_aendern(filter["seltenheit"], int(r), gedrueckt)
			_vorschau(layer))
		seltenheit.add_child(knopf)

	var arten := _abschnitt(box, Loc.pick("Art", "Kind"))
	for art in BeuteFilter.ARTEN:
		var knopf := _umschalter(_art_name(art), (filter["arten"] as Array).has(String(art)))
		knopf.toggled.connect(func(gedrueckt: bool) -> void:
			_aendern(filter["arten"], String(art), gedrueckt)
			_vorschau(layer))
		arten.add_child(knopf)

	box.add_child(_text(Loc.pick("Stufe", "Level"), UiTheme.GOLD))
	var stufe := OptionButton.new()
	for abstand in BeuteFilter.STUFEN:
		stufe.add_item(_stufe_name(abstand))
	stufe.select(maxi(BeuteFilter.STUFEN.find(int(filter["stufe"])), 0))
	stufe.item_selected.connect(func(index: int) -> void:
		filter["stufe"] = BeuteFilter.STUFEN[index]
		_vorschau(layer))
	box.add_child(stufe)

	var werte := _abschnitt(box, Loc.pick("Behalten, wenn das Teil diesen Wert trägt", "Keep if the item has this stat"))
	for wert in BeuteFilter.WERTE:
		var knopf := _umschalter(_wert_name(wert), (filter["werte"] as Array).has(String(wert)))
		knopf.toggled.connect(func(gedrueckt: bool) -> void:
			_aendern(filter["werte"], String(wert), gedrueckt)
			_vorschau(layer))
		werte.add_child(knopf)

	var besonderes := CheckButton.new()
	besonderes.text = Loc.pick("Besondere Teile behalten (Boss-Effekt, Regelbruch, Wandel)",
		"Keep special items (boss effect, rule breaker, transformation)")
	besonderes.button_pressed = bool(filter["besonderes"])
	besonderes.toggled.connect(func(gedrueckt: bool) -> void:
		filter["besonderes"] = gedrueckt
		_vorschau(layer))
	box.add_child(besonderes)
	an.toggled.connect(func(gedrueckt: bool) -> void:
		filter["an"] = gedrueckt)

	var vorschau := _text("", UiTheme.TEXT)
	vorschau.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(vorschau)
	layer.set_meta(&"vorschau", vorschau)
	# Alles bis hierher scrollt; Vorschau und Knöpfe darunter bleiben im Bild.
	Bildschirm.liste_einbauen(box, anfang, int(box.get_theme_constant("separation")))

	var verkaufen := Button.new()
	verkaufen.custom_minimum_size = Vector2(320, 40)
	verkaufen.pressed.connect(func() -> void: _verkaufen(layer))
	box.add_child(verkaufen)
	layer.set_meta(&"verkaufen", verkaufen)
	var fertig := Button.new()
	fertig.text = Loc.pick("Fertig (Esc)", "Done (Esc)")
	fertig.custom_minimum_size = Vector2(320, 40)
	fertig.pressed.connect(func() -> void: schliessen(layer))
	box.add_child(fertig)
	_vorschau(layer)
	an.grab_focus.call_deferred()


## Zählt, was der Filter jetzt in den Taschen träfe, und beschriftet danach den
## Verkaufsknopf neu (eine angefangene Bestätigung ist damit abgebrochen).
static func _vorschau(layer: CanvasLayer, ergebnis := "") -> void:
	var wert := GameState.beute_filter_wert()
	var anzahl := int(wert["anzahl"])
	var gold := int(wert["gold"])
	var vorschau: Label = layer.get_meta(&"vorschau")
	vorschau.text = ergebnis if not ergebnis.is_empty() else Loc.pick(
		"Trifft jetzt in den Taschen: %d Teile, +%d Gold", "Matches in the bags now: %d items, +%d gold") % [anzahl, gold]
	var verkaufen: Button = layer.get_meta(&"verkaufen")
	verkaufen.text = Loc.pick("Jetzt verkaufen (%d Teile, +%d Gold)", "Sell now (%d items, +%d gold)") % [anzahl, gold]
	verkaufen.disabled = anzahl == 0
	layer.set_meta(&"fragt", false)


## Zweiter Klick verkauft (es gibt keinen Rückkauf).
static func _verkaufen(layer: CanvasLayer) -> void:
	var verkaufen: Button = layer.get_meta(&"verkaufen")
	if not bool(layer.get_meta(&"fragt", false)):
		var wert := GameState.beute_filter_wert()
		layer.set_meta(&"fragt", true)
		verkaufen.text = Loc.pick("Wirklich %d verkaufen für %d Gold?", "Really sell %d for %d gold?") \
			% [int(wert["anzahl"]), int(wert["gold"])]
		return
	var ergebnis := GameState.beute_filter_verkaufen()
	GameState.warteliste_nachruecken()
	GameState.save_game()
	Sfx.play(&"gold")
	_vorschau(layer, Loc.pick("Verkauft: %d Teile, +%d Gold", "Sold: %d items, +%d gold")
		% [int(ergebnis["anzahl"]), int(ergebnis["gold"])])
	var geaendert: Variant = layer.get_meta(&"geaendert", null)
	if geaendert is Callable and (geaendert as Callable).is_valid():
		(geaendert as Callable).call()


static func _aendern(liste: Array, wert: Variant, angehakt: bool) -> void:
	if angehakt and not liste.has(wert):
		liste.append(wert)
	elif not angehakt:
		liste.erase(wert)


static func _abschnitt(box: VBoxContainer, titel: String) -> HFlowContainer:
	box.add_child(_text(titel, UiTheme.GOLD))
	var fluss := HFlowContainer.new()
	fluss.add_theme_constant_override("h_separation", 6)
	fluss.add_theme_constant_override("v_separation", 6)
	fluss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(fluss)
	return fluss


## Umschalter: gedrückt = angehakt (Gold und eingesunken wie der Auswahlknopf).
static func _umschalter(text: String, gedrueckt: bool, farbe := Color(0, 0, 0, 0)) -> Button:
	var knopf := Button.new()
	knopf.text = text
	knopf.toggle_mode = true
	knopf.button_pressed = gedrueckt
	for zustand in ["pressed", "hover_pressed"]:
		knopf.add_theme_stylebox_override(zustand, UiHolz.box("knopf_aktiv"))
	if farbe.a > 0.0:
		knopf.add_theme_color_override("font_color", farbe)
	return knopf


static func _text(text: String, farbe: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", farbe)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func _art_name(art: StringName) -> String:
	match art:
		&"waffe_sonst":
			return Loc.pick("Waffe (andere)", "Weapon (other)")
		&"nebenhand":
			return Loc.pick("Nebenhand (Köcher, Fokus)", "Off-hand (quiver, focus)")
		&"helm":
			return ItemInfo.slot_name(Enums.EquipSlot.HELMET)
		&"koerper":
			return ItemInfo.slot_name(Enums.EquipSlot.ARMOR)
		&"handschuhe":
			return ItemInfo.slot_name(Enums.EquipSlot.GLOVES)
		&"stiefel":
			return ItemInfo.slot_name(Enums.EquipSlot.BOOTS)
		&"ring":
			return Loc.pick("Ring", "Ring")
		&"halskette":
			return ItemInfo.slot_name(Enums.EquipSlot.AMULET)
	return BlockLibrary.family_label(art)


static func _wert_name(wert: StringName) -> String:
	match wert:
		&"strength":
			return Loc.pick("Stärke", "Strength")
		&"intelligence":
			return Loc.pick("Intelligenz", "Intelligence")
		&"vitality":
			return Loc.pick("Vitalität", "Vitality")
		&"spirit":
			return Loc.pick("Geist", "Spirit")
		&"agility":
			return Loc.pick("Geschick", "Agility")
		&"luck":
			return Loc.pick("Glück", "Luck")
		&"schaden":
			return Loc.pick("Schaden", "Damage")
		&"ruestung":
			return Loc.pick("Rüstung", "Armor")
		&"zauberkraft":
			return Loc.pick("Zauberkraft", "Spell power")
		&"element_schaden":
			return Loc.pick("Elementschaden", "Element damage")
		&"resistenz":
			return Loc.pick("Resistenz", "Resistance")
		&"mp_ersparnis":
			return Loc.pick("MP-Ersparnis", "MP savings")
	return String(wert)


static func _stufe_name(abstand: int) -> String:
	if abstand <= 0:
		return Loc.pick("Egal", "Any")
	if abstand == 1:
		return Loc.pick("Mindestens 1 Stufe unter dem schwächsten Helden",
			"At least 1 level below the weakest hero")
	return Loc.pick("Mindestens %d Stufen unter dem schwächsten Helden",
		"At least %d levels below the weakest hero") % abstand
