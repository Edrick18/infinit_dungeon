class_name RaststaetteFenster
extends RefCounted
## Fenster der Raststätte im Dungeon (Raststaette): ein Ort mit mehreren
## Funktionen, je eine als Reiter. Heute:
##  • Brauen: Rezepte des Alchemisten aus Materialien; der Trank geht in das
##    Inventar des gewählten Helden.
##  • Umpacken: Tränke zwischen den Helden.
## Eine weitere Funktion ist ein weiterer Eintrag in funktionen() mit eigener
## Bau-Funktion — der Rahmen (Reiter, Fokus, Schließen) bleibt.
## Bedienung WASD + E (Fokus eingesperrt), Esc schließt (DungeonScene).

const META := &"raststaette_fenster"
## Kennung eines Knopfs: Nach dem Neuaufbau bekommt derselbe wieder den Fokus.
const KNOPF := &"rast_knopf"
## Auswahlknöpfe (Ziel-Held): bekommen den Start-Fokus nur, wenn sonst nichts
## bedienbar ist.
const AUSWAHL := &"rast_auswahl"
## Breit genug für eine Zeile mit zehn verschiedenen Tränken (Umpacken).
const BREITE := 780
const LISTEN_HOEHE := 264
const NAME_BREITE := 160


## Die Funktionen in der Reihenfolge der Reiter:
## {"id", "titel", "bauen": Callable(layer, inhalt: VBoxContainer)}.
static func funktionen() -> Array:
	return [
		{"id": &"brauen", "titel": Loc.pick("Brauen", "Brew"),
			"bauen": func(layer: CanvasLayer, inhalt: VBoxContainer) -> void: _brauen_bauen(layer, inhalt)},
		{"id": &"umpacken", "titel": Loc.pick("Umpacken", "Repack"),
			"bauen": func(layer: CanvasLayer, inhalt: VBoxContainer) -> void: _umpacken_bauen(layer, inhalt)},
	]


## Öffnet das Fenster; `fertig` wird beim Schließen gerufen.
static func oeffnen(parent: Node, fertig: Callable) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 88
	layer.set_meta(META, true)
	parent.add_child(layer)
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
	layer.set_meta(&"fertig", fertig)
	layer.set_meta(&"funktion", funktionen()[0]["id"])
	layer.set_meta(&"held", 0)
	layer.set_meta(&"wahl", {})
	layer.set_meta(&"ergebnis", "")
	_fuellen(layer, "")
	layer.set_meta(&"freigeben", UiTheme.fokus_einsperren(center))
	Bewegung.ebene_auf(layer)
	Sfx.play(&"menue")
	return layer


static func ist_offen(layer: CanvasLayer) -> bool:
	return layer != null and is_instance_valid(layer) and not layer.is_queued_for_deletion()


## Fenster schließen (auch per Esc aus der Dungeon-Szene).
static func schliessen(layer: CanvasLayer) -> void:
	if not ist_offen(layer):
		return
	var freigeben: Variant = layer.get_meta(&"freigeben", null)
	if freigeben is Callable and (freigeben as Callable).is_valid():
		(freigeben as Callable).call()
	layer.remove_meta(&"freigeben")
	var fertig: Callable = layer.get_meta(&"fertig")
	Bewegung.zu(layer)
	if fertig.is_valid():
		fertig.call()


## Reiter wechseln (id aus funktionen()).
static func funktion_waehlen(layer: CanvasLayer, id: StringName) -> void:
	layer.set_meta(&"funktion", id)
	layer.set_meta(&"ergebnis", "")
	layer.set_meta(&"wahl", {})
	_fuellen(layer, "")


## Baut den Inhalt neu; `fokus` = Kennung des Knopfs, der den Fokus bekommt
## (leer oder gesperrt: der erste bedienbare des Inhalts, sonst „Schließen“).
static func _fuellen(layer: CanvasLayer, fokus: String) -> void:
	var box: VBoxContainer = layer.get_meta(&"box")
	# Ausblenden statt aushängen: der gedrückte Knopf sendet gerade noch.
	for kind in box.get_children():
		kind.hide()
		kind.queue_free()
	var titel_platz := box.get_child_count()  # davor nur noch das Ausgeblendete
	box.add_child(Bildschirm.fenster_titel(Loc.pick("Raststätte", "Rest site"), true))
	var aktuell: StringName = layer.get_meta(&"funktion")
	var reiter := HBoxContainer.new()
	reiter.add_theme_constant_override("separation", 8)
	reiter.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(reiter)
	var inhalt := VBoxContainer.new()
	inhalt.add_theme_constant_override("separation", 6)
	inhalt.custom_minimum_size.x = BREITE
	for funktion: Dictionary in funktionen():
		var knopf := Button.new()
		knopf.text = funktion["titel"]
		knopf.custom_minimum_size = Vector2(150, 34)
		knopf.set_meta(KNOPF, "reiter:%s" % funktion["id"])
		UiTheme.als_aktiv(knopf, funktion["id"] == aktuell)
		var id: StringName = funktion["id"]
		knopf.pressed.connect(func() -> void:
			Sfx.play(&"menue")
			funktion_waehlen(layer, id))
		reiter.add_child(knopf)
		if id == aktuell:
			(funktion["bauen"] as Callable).call(layer, inhalt)
	box.add_child(inhalt)
	var zu := Button.new()
	zu.text = Loc.pick("Schließen", "Close")
	zu.custom_minimum_size = Vector2(BREITE, 38)
	zu.set_meta(KNOPF, "zu")
	zu.pressed.connect(func() -> void: schliessen(layer))
	box.add_child(zu)
	# Bei wenig Höhe (Oberfläche größer gestellt) scrollt alles zwischen Titel
	# und „Schließen“.
	if box.is_inside_tree() and Bildschirm.ist_niedrig(box):
		Bildschirm.liste_einbauen(box, titel_platz + 1, 6)
	var ziel: Button = null
	var erster: Button = null
	var auswahl: Button = null
	for knoten in inhalt.find_children("*", "Button", true, false):
		var knopf := knoten as Button
		if knopf.disabled:
			continue
		if knopf.has_meta(AUSWAHL):
			if auswahl == null:
				auswahl = knopf
		elif erster == null:
			erster = knopf
		if not fokus.is_empty() and String(knopf.get_meta(KNOPF, "")) == fokus:
			ziel = knopf
	for kandidat: Button in [erster, auswahl, zu]:
		if ziel == null:
			ziel = kandidat
	ziel.grab_focus.call_deferred()
	_ins_bild(ziel)


## Die Liste scrollt dem Fokus beim Fokussieren nach — ein umbrochenes Rezept
## bekommt seine volle Höhe aber erst danach und stünde unten abgeschnitten.
## Steht das Fenster, den Knopf ganz ins Bild rücken.
static func _ins_bild(knopf: Button) -> void:
	var baum := Engine.get_main_loop() as SceneTree
	for i in 2:
		await baum.process_frame
	if not is_instance_valid(knopf) or not knopf.is_inside_tree() or not knopf.has_focus():
		return
	var knoten := knopf.get_parent()
	while knoten != null and not knoten is ScrollContainer:
		knoten = knoten.get_parent()
	if knoten != null:
		(knoten as ScrollContainer).ensure_control_visible(knopf)


static func _helden() -> Array[Combatant]:
	return GameState.eigene_helden()


## „Aldric 8/10“, Gefallene mit Zusatz.
static func _held_text(held: Combatant) -> String:
	var name := held.display_name if held.is_alive() \
		else "%s (%s)" % [held.display_name, PartyZustand.gefallen_text()]
	return "%s  %d/%d" % [name, held.items.size(), Combatant.ITEM_PLAETZE]


# --- Brauen ----------------------------------------------------------------------

static func _brauen_bauen(layer: CanvasLayer, inhalt: VBoxContainer) -> void:
	var helden := _helden()
	var gewaehlt := clampi(int(layer.get_meta(&"held")), 0, maxi(0, helden.size() - 1))
	inhalt.add_child(_zeile(Loc.pick("Heilt nicht. Der Trank geht in das Inventar des gewählten Helden. Der Vorrat liegt in der Stadt.",
		"Does not heal. The potion goes into the selected hero's inventory. The stock is in town."), UiTheme.TEXT_DIM))
	var reihe := HBoxContainer.new()
	reihe.add_theme_constant_override("separation", 8)
	reihe.alignment = BoxContainer.ALIGNMENT_CENTER
	inhalt.add_child(reihe)
	for i in helden.size():
		var knopf := Button.new()
		knopf.text = _held_text(helden[i])
		knopf.custom_minimum_size = Vector2(0, 34)
		knopf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		knopf.clip_text = true
		knopf.tooltip_text = knopf.text
		knopf.set_meta(KNOPF, "held:%d" % i)
		knopf.set_meta(AUSWAHL, true)
		UiTheme.als_aktiv(knopf, i == gewaehlt)
		knopf.pressed.connect(func() -> void:
			layer.set_meta(&"held", i)
			layer.set_meta(&"ergebnis", "")
			Sfx.play(&"menue")
			_fuellen(layer, ""))
		reihe.add_child(knopf)
	var kraeuter: Array[String] = []
	for id in MaterialLibrary.ids_der_art(&"kraut"):
		kraeuter.append("%s ×%d" % [MaterialLibrary.display_name(id), GameState.material_count(id)])
	inhalt.add_child(_zeile(Loc.pick("Materialien:  ", "Materials:  ") + "   ".join(kraeuter), UiTheme.WERKSTOFF))
	var ergebnis := String(layer.get_meta(&"ergebnis"))
	inhalt.add_child(_zeile(ergebnis if not ergebnis.is_empty() else " ", UiTheme.BELOHNUNG))
	if helden.is_empty():
		return
	var held := helden[gewaehlt]
	var teile := Bildschirm.scroll_liste(4)
	var scroll: ScrollContainer = teile[0]
	scroll.size_flags_vertical = Control.SIZE_FILL
	scroll.custom_minimum_size = Vector2(BREITE, LISTEN_HOEHE)
	inhalt.add_child(scroll)
	var studio: PortraitStudio = layer.get_meta(&"studio")
	for def in Raststaette.rezepte():
		var grund := Raststaette.pruefen(def, held, GameState)
		var knopf := Button.new()
		knopf.text = "%s  —  %s" % [def.display_name, Raststaette.rezept_text(def)]
		if grund != Raststaette.OK:
			knopf.text += "  (%s)" % Raststaette.grund_text(grund, held)
			knopf.disabled = true
		knopf.tooltip_text = def.description
		knopf.alignment = HORIZONTAL_ALIGNMENT_LEFT
		knopf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		knopf.custom_minimum_size = Vector2(0, 36)
		knopf.icon = VorratIcons.trank(studio, def.id)
		knopf.texture_filter = UiHolz.ICON_FILTER_KNOPF
		knopf.add_theme_constant_override("icon_max_width", 26)
		knopf.set_meta(KNOPF, "rezept:%s" % def.id)
		knopf.pressed.connect(func() -> void: _brauen(layer, def, held))
		(teile[1] as VBoxContainer).add_child(knopf)


static func _brauen(layer: CanvasLayer, def: ConsumableDef, held: Combatant) -> void:
	if not Raststaette.brauen(def, held, GameState):
		Sfx.play(&"fehler")
		return
	GameState.save_game()
	Sfx.play(&"trank")
	layer.set_meta(&"ergebnis", Loc.pick("Gebraut: %s für %s", "Brewed: %s for %s") % [def.display_name, held.display_name])
	_fuellen(layer, "rezept:%s" % def.id)


# --- Umpacken --------------------------------------------------------------------

## Gewählt wird eine Trank-Art bei einem Helden; „Hierher“ beim Empfänger gibt
## ein Exemplar weiter. Die Wahl bleibt, solange der Geber noch eines trägt.
static func _umpacken_bauen(layer: CanvasLayer, inhalt: VBoxContainer) -> void:
	var helden := _helden()
	var wahl: Dictionary = layer.get_meta(&"wahl")
	var von: Combatant = wahl.get("held")
	var trank: StringName = wahl.get("id", &"")
	if von == null or von not in helden or von.item_anzahl(trank) <= 0:
		wahl = {}
		von = null
		layer.set_meta(&"wahl", wahl)
	var kopf := Loc.pick("Kein Trank gewählt.", "No potion selected.")
	if von != null:
		kopf = Loc.pick("Gewählt: %s von %s", "Selected: %s from %s") \
			% [ConsumableLibrary.get_def(trank).display_name, von.display_name]
	inhalt.add_child(_zeile(kopf, UiTheme.TEXT_DIM))
	var ergebnis := String(layer.get_meta(&"ergebnis"))
	inhalt.add_child(_zeile(ergebnis if not ergebnis.is_empty() else " ", UiTheme.BELOHNUNG))
	var studio: PortraitStudio = layer.get_meta(&"studio")
	for i in helden.size():
		var held := helden[i]
		var tafel := PanelContainer.new()
		inhalt.add_child(tafel)
		var zeile := HBoxContainer.new()
		zeile.add_theme_constant_override("separation", 8)
		tafel.add_child(zeile)
		var name_label := Label.new()
		name_label.text = _held_text(held)
		name_label.custom_minimum_size.x = NAME_BREITE
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.tooltip_text = name_label.text
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		name_label.add_theme_color_override("font_color", UiTheme.GOLD if held == von else UiTheme.TEXT)
		zeile.add_child(name_label)
		var traenke := HFlowContainer.new()
		traenke.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		traenke.add_theme_constant_override("h_separation", 6)
		traenke.add_theme_constant_override("v_separation", 4)
		zeile.add_child(traenke)
		if von != null and held != von:
			var geben := Button.new()
			geben.text = Loc.pick("Hierher", "Move here")
			geben.custom_minimum_size = Vector2(0, 34)
			geben.disabled = held.items_frei() <= 0
			geben.tooltip_text = Raststaette.grund_text(Raststaette.KEIN_PLATZ, held) if geben.disabled else ""
			geben.set_meta(KNOPF, "geben:%d" % i)
			geben.pressed.connect(func() -> void: _geben(layer, von, trank, held, i))
			traenke.add_child(geben)
		for gruppe: Array in held.items_gruppiert():
			var def: ConsumableDef = gruppe[0]
			var knopf := Button.new()
			# Icon und Anzahl wie die Plätze im Inventar; Name und Wirkung im Tooltip
			# (per Tastatur als Tafel am Fokus).
			knopf.text = "%d×" % int(gruppe[1])
			knopf.tooltip_text = "%s (%s)
%s" % [def.display_name, held.display_name, def.description]
			knopf.custom_minimum_size = Vector2(0, 34)
			knopf.icon = VorratIcons.trank(studio, def.id)
			knopf.texture_filter = UiHolz.ICON_FILTER_KNOPF
			knopf.add_theme_constant_override("icon_max_width", 24)
			knopf.set_meta(KNOPF, "trank:%d:%s" % [i, def.id])
			UiTheme.als_aktiv(knopf, held == von and def.id == trank)
			knopf.pressed.connect(func() -> void:
				layer.set_meta(&"wahl", {"held": held, "id": def.id})
				layer.set_meta(&"ergebnis", "")
				Sfx.play(&"menue")
				_fuellen(layer, _erstes_ziel(held)))
			traenke.add_child(knopf)
		if held.items.is_empty() and (von == null or held == von):
			var leer := Label.new()
			leer.text = Loc.pick("leer", "empty")
			leer.modulate = UiTheme.BLASS
			traenke.add_child(leer)


## Kennung des ersten „Hierher“-Knopfs mit Platz (für den Fokus nach der Wahl).
static func _erstes_ziel(von: Combatant) -> String:
	var helden := _helden()
	for i in helden.size():
		if helden[i] != von and helden[i].items_frei() > 0:
			return "geben:%d" % i
	return ""


static func _geben(layer: CanvasLayer, von: Combatant, trank: StringName, an: Combatant, an_index: int) -> void:
	if not GameState.trank_geben(von, von.items.find(trank), an):
		Sfx.play(&"fehler")
		return
	GameState.save_game()
	Sfx.play(&"bestaetigen")
	layer.set_meta(&"ergebnis", Loc.pick("%s: von %s an %s", "%s: from %s to %s")
		% [ConsumableLibrary.get_def(trank).display_name, von.display_name, an.display_name])
	_fuellen(layer, "geben:%d" % an_index)


static func _zeile(text: String, farbe: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", farbe)
	label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_UNTER)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(BREITE, 0)
	return label
