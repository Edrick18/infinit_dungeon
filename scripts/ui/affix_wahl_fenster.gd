class_name AffixWahlFenster
extends RefCounted
## Fenster „Affix wählen“ der Schmiede (Reiter „Affix setzen“): zeigt alle Affixe,
## die anstelle eines vorhandenen auf den Gegenstand gesetzt werden dürfen
## (Smith.setzbare_affixe), mit Wirkung, Spanne und Kosten. Ein Eintrag wird mit
## einem zweiten Druck gesetzt (es gibt keinen Rückweg; ein Druck in den ersten 0,4 s nach
## der Rückfrage zählt nicht). Alles ist mit WASD + E
## bedienbar, Esc schließt. Die Auswahlknöpfe oben filtern die Liste nach Gruppe.
## Die Regeln (Kosten, Grenzen) stehen in Smith, das Fenster nur die Anzeige.

const META := &"affix_wahl_fenster"
const BREITE := 700
## Ein bestätigender Druck kürzer als das nach dem Erscheinen der Rückfrage zählt nicht
## (ein Doppelklick soll die Rückfrage nicht überspringen).
const DOPPELKLICK_MS := 400
## Gruppen der Filterleiste in der Reihenfolge des Fensters (&"alle" = ohne Filter).
const GRUPPEN: Array[StringName] = [&"alle", &"werte", &"prozent", &"element", &"skill"]


## Offenes Fenster unter `parent` oder null.
static func offenes(parent: Node) -> CanvasLayer:
	for kind in parent.get_children():
		if kind is CanvasLayer and kind.has_meta(META) and not kind.is_queued_for_deletion():
			return kind
	return null


## Öffnet das Fenster für Stelle `index` von `item` (liegt in den Taschen).
## `gesetzt` (Callable(Affix)) wird nach dem Setzen gerufen, `zu` beim Schließen.
static func oeffnen(parent: Node, item: ItemInstance, index: int, gesetzt := Callable(),
		zu := Callable()) -> CanvasLayer:
	var vorhanden := offenes(parent)
	if vorhanden != null:
		return vorhanden
	var layer := CanvasLayer.new()
	layer.layer = 90
	layer.set_meta(META, true)
	layer.set_meta(&"gesetzt", gesetzt)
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
	_bauen(layer, box, item, index)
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
	var freigeben: Variant = layer.get_meta(&"freigeben", null)
	if freigeben is Callable and (freigeben as Callable).is_valid():
		(freigeben as Callable).call()
	layer.remove_meta(&"freigeben")
	var zu: Variant = layer.get_meta(&"zu", null)
	Bewegung.zu(layer)
	if zu is Callable and (zu as Callable).is_valid():
		(zu as Callable).call()


static func _bauen(layer: CanvasLayer, box: VBoxContainer, item: ItemInstance, index: int) -> void:
	box.add_child(Bildschirm.fenster_titel(Loc.pick("Affix wählen", "Choose affix"), true))
	box.add_child(_text("%s  (Lv %d)" % [item.get_display_name(), item.item_level],
		LootGenerator.RARITY_COLORS[item.rarity]))
	box.add_child(_text(Loc.pick("Ersetzt: %s", "Replaces: %s") % ItemInfo.affix_zeile(item, index),
		UiTheme.TEXT))
	var stufe := Smith.splitter_stufe(item.item_level)
	var vorrat := _text("", UiTheme.WERKSTOFF)
	vorrat.text = Loc.pick("Vorrat: %d Splitter ab Stufe %s  ·  %d Gold",
		"In stock: %d shards of tier %s or better  ·  %d gold") % [Smith.splitter_vorrat(GameState, stufe),
		MaterialLibrary.stufen_name(stufe), GameState.gold]
	box.add_child(vorrat)
	layer.set_meta(&"vorrat", vorrat)

	var kandidaten := Smith.setzbare_affixe(item, index)
	var zeilen: Array[Dictionary] = []  # {"zeile": Control, "gruppe": StringName}
	var anzahl := {}
	for affix in kandidaten:
		var gruppe := Smith.affix_gruppe(affix)
		anzahl[gruppe] = int(anzahl.get(gruppe, 0)) + 1

	var liste_ref: Array = [null]  # die Scroll-Liste (entsteht erst weiter unten)

	# Filterleiste: genau eine Gruppe gedrückt (golden), die Liste zeigt nur sie.
	var filter := HFlowContainer.new()
	filter.add_theme_constant_override("h_separation", 6)
	filter.add_theme_constant_override("v_separation", 6)
	box.add_child(filter)
	var knopf_gruppe := ButtonGroup.new()
	for g in GRUPPEN:
		var n := kandidaten.size() if g == &"alle" else int(anzahl.get(g, 0))
		var knopf := Button.new()
		knopf.text = "%s (%d)" % [_gruppe_name(g), n]
		knopf.toggle_mode = true
		knopf.button_group = knopf_gruppe
		knopf.button_pressed = g == &"alle"
		knopf.disabled = n == 0 and g != &"alle"
		for zustand in ["pressed", "hover_pressed"]:
			knopf.add_theme_stylebox_override(zustand, UiHolz.box("knopf_aktiv"))
		knopf.toggled.connect(func(gedrueckt: bool) -> void:
			if not gedrueckt:
				return
			for eintrag in zeilen:
				(eintrag["zeile"] as Control).visible = g == &"alle" or eintrag["gruppe"] == g
			_anfang(liste_ref[0], null))
		filter.add_child(knopf)

	# Zeilen: Wirkung links (Knopf), Kosten rechts. Der erste Druck fragt nach.
	var anfang := box.get_child_count()
	var status := _text("", UiTheme.TEXT_DIM)
	var fragt := {"knopf": null, "text": "", "ms": 0}
	var erster: Button = null
	for affix in kandidaten:
		var kosten := Smith.setzen_kosten(item, affix)
		var grund := Smith.setzen_pruefen(GameState, item, index, affix)
		var zeile := HBoxContainer.new()
		zeile.add_theme_constant_override("separation", 10)
		var knopf := Button.new()
		knopf.text = _zeilen_text(item, index, affix)
		knopf.alignment = HORIZONTAL_ALIGNMENT_LEFT
		knopf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		knopf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		knopf.custom_minimum_size = Vector2(BREITE - 250, 0)
		knopf.add_theme_color_override("font_color", LootGenerator.RARITY_COLORS[affix.rarity])
		knopf.disabled = grund != &""
		zeile.add_child(knopf)
		var preis := _text(Loc.pick("%d Splitter  ·  %d G", "%d shards  ·  %d G") % [int(kosten["splitter"]),
			int(kosten["gold"])], UiTheme.TEXT if grund == &"" else UiTheme.SCHLECHT)
		if grund != &"":
			preis.text += "\n" + _grund_text(grund)
		preis.custom_minimum_size = Vector2(190, 0)
		preis.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		zeile.add_child(preis)
		box.add_child(zeile)
		zeilen.append({"zeile": zeile, "gruppe": Smith.affix_gruppe(affix)})
		if erster == null and grund == &"":
			erster = knopf
		knopf.pressed.connect(func() -> void:
			var frage := Loc.pick("Wirklich setzen? (%d Splitter, %d G)", "Really set? (%d shards, %d G)") \
				% [int(kosten["splitter"]), int(kosten["gold"])]
			if fragt["knopf"] != knopf:
				var vorher: Variant = fragt["knopf"]
				if vorher != null and is_instance_valid(vorher):
					(vorher as Button).text = String(fragt["text"])
				fragt["knopf"] = knopf
				fragt["text"] = knopf.text
				fragt["ms"] = Time.get_ticks_msec()
				knopf.text = frage + "\n" + knopf.text
				_sichtbar(liste_ref[0], knopf)
				return
			if Time.get_ticks_msec() - int(fragt["ms"]) < DOPPELKLICK_MS:
				return  # Doppelklick: die Rückfrage war noch gar nicht zu lesen
			_setzen(layer, item, index, affix, status))
	if kandidaten.is_empty():
		box.add_child(_text(Loc.pick("Kein Affix passt auf diesen Gegenstand.",
			"No affix fits this item."), UiTheme.TEXT_DIM))
	# Alles ab den Zeilen scrollt; Meldung und Knopf darunter bleiben im Bild.
	liste_ref[0] = Bildschirm.liste_einbauen(box, anfang, int(box.get_theme_constant("separation")))
	box.add_child(status)
	var abbrechen := Button.new()
	abbrechen.text = Loc.pick("Abbrechen (Esc)", "Cancel (Esc)")
	abbrechen.custom_minimum_size = Vector2(320, 40)
	abbrechen.pressed.connect(func() -> void: schliessen(layer))
	box.add_child(abbrechen)
	(erster if erster != null else abbrechen).grab_focus.call_deferred()
	_anfang(liste_ref[0], erster)


## Die Liste misst ihre Höhe erst nach den ersten Bildern; ein Fokus-Scroll davor
## verrutscht sie, und die erste Zeile läge außerhalb. Darum nach dem Layout:
## ganz nach oben, dann die fokussierte Zeile in den Blick holen.
static func _anfang(liste: Variant, fokus: Variant) -> void:
	if not (liste is ScrollContainer) or not is_instance_valid(liste) or not (liste as Node).is_inside_tree():
		return
	var baum := (liste as Node).get_tree()
	for i in 3:
		await baum.process_frame
		if not is_instance_valid(liste):
			return
	(liste as ScrollContainer).scroll_vertical = 0
	if fokus is Control and is_instance_valid(fokus):
		(liste as ScrollContainer).ensure_control_visible(fokus)


## Holt eine Zeile (nach dem Aufklappen der Rückfrage) vollständig in den Blick.
static func _sichtbar(liste: Variant, zeile: Control) -> void:
	if not (liste is ScrollContainer) or not is_instance_valid(liste) or not (liste as Node).is_inside_tree():
		return
	var baum := (liste as Node).get_tree()
	for i in 2:
		await baum.process_frame
		if not is_instance_valid(liste) or not is_instance_valid(zeile):
			return
	(liste as ScrollContainer).ensure_control_visible(zeile)


## Setzt den Affix (zweiter Druck). Bei einem Grund bleibt das Fenster offen und
## nennt ihn; sonst Speichern, Rückmeldung an die Schmiede und Schließen.
static func _setzen(layer: CanvasLayer, item: ItemInstance, index: int, affix: Affix, status: Label) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var grund := Smith.affix_setzen(GameState, item, index, affix, rng)
	if grund != &"":
		Sfx.play(&"fehler")
		status.text = _grund_text(grund)
		status.add_theme_color_override("font_color", UiTheme.SCHLECHT)
		return
	GameState.save_game()
	Sfx.play(&"schmiede")
	var gesetzt: Variant = layer.get_meta(&"gesetzt", null)
	if gesetzt is Callable and (gesetzt as Callable).is_valid():
		(gesetzt as Callable).call(affix)
	schliessen(layer)


## „Flammendes: +3 Schaden [3–5]“ — Name, Wirkung und mögliche Spanne (Wurf 1,0 bis 1,6).
static func _zeilen_text(item: ItemInstance, index: int, affix: Affix) -> String:
	var probe := ItemInstance.new()
	probe.base = item.base
	probe.item_level = item.item_level
	probe.rarity = item.rarity
	probe.affixes = item.affixes.duplicate()
	probe.affix_rolls = item.affix_rolls.duplicate()
	while probe.affix_rolls.size() < probe.affixes.size():
		probe.affix_rolls.append(1.0)
	probe.affixes[index] = affix
	probe.affix_rolls[index] = 1.0
	var bezeichnung := ItemInstance.affix_name(affix)
	if affix.is_prefix:
		bezeichnung = ItemInstance.praefix_fuer(bezeichnung, item.base)
	# affix_rolle liefert „[a–b] · Güte“: die Güte gibt es erst nach dem Wurf.
	var spanne := ItemInfo.affix_rolle(probe, index).split("·")[0].strip_edges()
	return "%s: %s %s" % [bezeichnung, ItemInfo.affix_text(probe, index), spanne]


static func _grund_text(grund: StringName) -> String:
	match grund:
		Smith.GRUND_SPLITTER:
			return Loc.pick("Splitter fehlen", "Not enough shards")
		Smith.GRUND_GOLD:
			return Loc.pick("Gold fehlt", "Not enough gold")
		Smith.GRUND_GEZIELT:
			return Loc.pick("Schon ein gezielter Affix", "Already has a targeted affix")
	return Loc.pick("Nicht möglich", "Not possible")


static func _gruppe_name(gruppe: StringName) -> String:
	match gruppe:
		&"werte":
			return Loc.pick("Werte", "Stats")
		&"prozent":
			return Loc.pick("Prozent", "Percent")
		&"element":
			return Loc.pick("Element", "Element")
		&"skill":
			return Loc.pick("Skills", "Skills")
	return Loc.pick("Alle", "All")


static func _text(text: String, farbe: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", farbe)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
