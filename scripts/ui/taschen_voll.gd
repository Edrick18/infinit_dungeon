class_name TaschenVoll
extends RefCounted
## Taschen voll (Lutz 2026-10-31, Taschenlimit GameState.TASCHEN_LIMIT):
## passt neue Beute nicht mehr in die Taschen, wartet sie in
## GameState.beute_warteliste. Dieses Fenster zeigt sie und bietet drei Wege:
##  • Gewöhnliche verkaufen — danach rückt die Warteliste nach, soweit Platz ist.
##  • Inventar aufräumen — die Warteliste bleibt (gespeichert); das Fenster
##    kommt bei der nächsten Gelegenheit wieder, solange etwas wartet.
##  • Liegen lassen — die wartenden Gegenstände verfallen.
## Gold und Materialien kommen immer an. Im Koop ist das Fenster nur lokal.

const INVENTORY_SCENE := "res://scenes/inventory/inventory_scene.tscn"
## So viele wartende Gegenstände werden einzeln genannt.
const MAX_ZEILEN := 10
const META := &"taschen_voll"
## Item-Icon vor jeder wartenden Zeile (wie die Beute im Sieg-Fenster).
const ICON := 28


## Zeigt das Fenster, wenn Beute wartet (sonst null). Ist es schon offen,
## wird es nur neu befüllt. `aufraeumen` öffnet das Inventar (der Aufrufer
## merkt sich vorher, wohin es zurückgeht — siehe inventar_oeffnen).
static func pruefen(parent: Node, aufraeumen: Callable) -> CanvasLayer:
	if not parent.is_inside_tree():
		return null
	# Ist inzwischen Platz (z. B. im Inventar angelegt), rückt erst das nach.
	var aufgenommen := GameState.warteliste_nachruecken()
	var ergebnis := Loc.pick("Aufgenommen: %d.", "Taken in: %d.") % aufgenommen if aufgenommen > 0 else ""
	# Ein offenes Fenster wird nur neu befüllt (auch wenn nichts mehr wartet).
	for kind in parent.get_children():
		if kind is CanvasLayer and kind.has_meta(META) and not kind.is_queued_for_deletion():
			_fuellen(kind, ergebnis)
			return kind
	if GameState.beute_warteliste.is_empty():
		return null
	var layer := CanvasLayer.new()
	layer.layer = 88
	layer.set_meta(META, true)
	var fokus := parent.get_viewport().gui_get_focus_owner()
	if fokus != null:
		layer.set_meta(&"fokus_vorher", fokus)
	parent.add_child(layer)
	# Rendert die Item-Icons der Zeilen (fertige liegen im geteilten Speicher).
	var studio := PortraitStudio.new()
	layer.add_child(studio)
	layer.set_meta(&"studio", studio)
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
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	panel.add_child(box)
	layer.set_meta(&"box", box)
	layer.set_meta(&"aufraeumen", aufraeumen)
	_fuellen(layer, "")
	Bewegung.ebene_auf(layer)
	layer.set_meta(&"freigeben", UiTheme.fokus_einsperren(center))
	Sfx.play(&"menue")
	return layer


## Inventar öffnen; „Zurück“ führt nach `zurueck` (Szenenpfad).
## `_baum` bleibt für Aufrufer erhalten; den Wechsel macht die Blende.
static func inventar_oeffnen(_baum: SceneTree, zurueck: String) -> void:
	GameState.ui_return_scene = zurueck
	Blende.zu(INVENTORY_SCENE, Blende.Art.MENUE)


## Inhalt (neu) aufbauen. `ergebnis` = sachliche Zeile nach dem Verkaufen.
static func _fuellen(layer: CanvasLayer, ergebnis: String) -> void:
	var box: VBoxContainer = layer.get_meta(&"box")
	# Ausblenden statt aushängen: der gedrückte Knopf sendet gerade noch.
	for kind in box.get_children():
		kind.hide()
		kind.queue_free()
	var wartend := GameState.beute_warteliste
	box.add_child(Bildschirm.fenster_titel(Loc.pick("Taschen voll", "Bags full") if not wartend.is_empty()
		else Loc.pick("Taschen", "Bags"), true))
	if not ergebnis.is_empty():
		box.add_child(_zeile(ergebnis, UiTheme.WERKSTOFF))
	var stand := _zeile(Loc.pick("Taschen: %d/%d", "Bags: %d/%d")
		% [GameState.inventory.size(), GameState.TASCHEN_LIMIT], UiTheme.TEXT)
	box.add_child(stand)
	if wartend.is_empty():
		box.add_child(_zeile(Loc.pick("Alle wartenden Gegenstände sind in den Taschen.",
			"All waiting items are in the bags."), UiTheme.TEXT))
		var ok := _knopf("OK")
		ok.pressed.connect(func() -> void: _schliessen(layer))
		box.add_child(ok)
		ok.grab_focus.call_deferred()
		return
	box.add_child(_zeile(Loc.pick("Diese Gegenstände passen nicht mehr hinein (%d):",
		"These items no longer fit (%d):") % wartend.size(), UiTheme.TEXT))
	# Die Item-Zeilen kommen in eine Scroll-Liste mit Höchsthöhe (lange Namen
	# brechen um): Hinweis und Knöpfe darunter bleiben immer im Bild. Ab hier
	# (die alten, noch nicht freigegebenen Kinder stehen davor).
	var listen_start := box.get_child_count()
	var studio: PortraitStudio = layer.get_meta(&"studio", null)
	for i in mini(wartend.size(), MAX_ZEILEN):
		var item: ItemInstance = wartend[i]
		var zeile := _zeile("%s — %s, Lv %d" % [item.get_display_name(),
			LootGenerator.rarity_name(item.rarity), item.item_level],
			LootGenerator.RARITY_COLORS[item.rarity])
		zeile.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		if studio != null:
			# Icon links im Text (Einzug wie vorher die Leerzeichen); Figuren
			# erst beim Rendern bauen, das Fenster steht sofort.
			studio.bauen_verzoegern = true
			UiHolz.icon_im_text(zeile, ICON).texture = GegenstandIcons.textur_item(studio, item)
			studio.bauen_verzoegern = false
		box.add_child(zeile)
	if wartend.size() > MAX_ZEILEN:
		box.add_child(_zeile(Loc.pick("   +%d weitere", "   +%d more") % (wartend.size() - MAX_ZEILEN),
			UiTheme.TEXT_DIM))
	Bildschirm.liste_einbauen(box, listen_start, int(box.get_theme_constant("separation")))
	box.add_child(_zeile(Loc.pick("Gold und Materialien kommen immer an.",
		"Gold and materials always arrive."), UiTheme.TEXT_DIM))

	var knoepfe := VBoxContainer.new()
	knoepfe.add_theme_constant_override("separation", 6)
	box.add_child(knoepfe)
	# Zweiter Klick (wie im Inventar): Verkaufen und Liegenlassen sind
	# endgültig. Der erste Klick ändert nur den Text, der Fokus bleibt.
	var fragt := {"knopf": null, "text": ""}
	var nachfragen := func(knopf: Button, frage: String) -> bool:
		if fragt["knopf"] == knopf:
			return false
		var vorher: Variant = fragt["knopf"]
		if vorher != null and is_instance_valid(vorher):
			(vorher as Button).text = String(fragt["text"])
		fragt["knopf"] = knopf
		fragt["text"] = knopf.text
		knopf.text = frage
		return true
	var wert := GameState.gewoehnliche_wert()
	var anzahl := int(wert["anzahl"])
	var gold := int(wert["gold"])
	var verkaufen := _knopf(Loc.pick("Gewöhnliche verkaufen (%d Teile, +%d Gold)",
		"Sell commons (%d items, +%d gold)") % [anzahl, gold])
	verkaufen.disabled = anzahl == 0
	verkaufen.pressed.connect(func() -> void:
		if nachfragen.call(verkaufen, Loc.pick("Wirklich %d verkaufen für %d Gold?",
				"Really sell %d for %d gold?") % [anzahl, gold]):
			return
		var verkauft := GameState.gewoehnliche_verkaufen()
		var aufgenommen := GameState.warteliste_nachruecken()
		GameState.save_game()
		Sfx.play(&"gold")
		_fuellen(layer, Loc.pick("Verkauft: %d Teile, +%d Gold. Aufgenommen: %d.",
			"Sold: %d items, +%d gold. Taken in: %d.")
			% [int(verkauft["anzahl"]), int(verkauft["gold"]), aufgenommen]))
	knoepfe.add_child(verkaufen)
	var aufraeumen := _knopf(Loc.pick("Inventar aufräumen", "Tidy up inventory"))
	aufraeumen.pressed.connect(func() -> void:
		var weiter: Callable = layer.get_meta(&"aufraeumen")
		GameState.save_game()
		_schliessen(layer)
		if weiter.is_valid():
			weiter.call())
	knoepfe.add_child(aufraeumen)
	var liegen := _knopf(Loc.pick("Liegen lassen (%d Teile verfallen)", "Leave behind (%d items are lost)")
		% wartend.size())
	liegen.pressed.connect(func() -> void:
		if nachfragen.call(liegen, Loc.pick("Wirklich liegen lassen? (%d Teile verfallen)",
				"Really leave behind? (%d items are lost)") % wartend.size()):
			return
		GameState.warteliste_verwerfen()
		GameState.save_game()
		Sfx.play(&"bestaetigen")
		_schliessen(layer))
	knoepfe.add_child(liegen)
	(verkaufen if not verkaufen.disabled else aufraeumen).grab_focus.call_deferred()


## Der Fokus geht dorthin zurück, wo er vor dem Fenster lag (Rastlager, Händler,
## Schmiede; beim Laufen im Dungeon lag er nirgends).
static func _schliessen(layer: CanvasLayer) -> void:
	var freigeben: Variant = layer.get_meta(&"freigeben", null)
	if freigeben is Callable and (freigeben as Callable).is_valid():
		(freigeben as Callable).call()
	layer.remove_meta(&"freigeben")
	Bewegung.zu(layer)
	DruckSperre.starten(layer.get_parent())
	if not layer.has_meta(&"fokus_vorher"):
		return
	var vorher: Variant = layer.get_meta(&"fokus_vorher")
	if is_instance_valid(vorher) and (vorher as Control).is_visible_in_tree() \
			and (vorher as Control).focus_mode != Control.FOCUS_NONE:
		(vorher as Control).grab_focus()


static func _zeile(text: String, farbe: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", farbe)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(460, 0)
	return label


static func _knopf(text: String) -> Button:
	var knopf := Button.new()
	knopf.text = text
	knopf.custom_minimum_size = Vector2(320, 40)
	return knopf
