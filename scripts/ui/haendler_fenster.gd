class_name HaendlerFenster
extends RefCounted
## Fahrender Händler im Dungeon (DungeonEreignisse), zwei Reiter:
##  • Tausch: Angebote gegen Materialien, jedes gilt einmal. Tränke gehen in die
##    Inventare der Helden (der Vorrat liegt in der Stadt): Passt ein Trank-Angebot
##    nicht ganz hinein, ist es gesperrt.
##  • Ausrüstung: ein offen gezeigtes und ein verdecktes Teil gegen Gold, höchstens
##    eines davon. Gekauft wird mit einem zweiten Druck nach der Rückfrage.
## Bedienung WASD + E (Fokus eingesperrt), Esc schließt (DungeonScene).

const META := &"haendler_fenster"
## Kennung eines Knopfs („reiter:tausch“, „angebot:0“, „kauf:100“, „zu“).
const KNOPF := &"haendler_knopf"
const REITER_TAUSCH := &"tausch"
const REITER_AUSRUESTUNG := &"ausruestung"
## Breite des Inhalts: Item-Karte und daneben die beiden Waren.
const BREITE := 740
const WAREN_BREITE := 370
## So lange nach jedem Aufbau und jeder Rückfrage tauscht, kauft und schließt kein Druck:
## Ein zweites E gilt noch dem Öffnen, dem letzten Tausch oder der Frage davor.
const DOPPELKLICK_MS := 400


## Öffnet das Fenster. `waren` (DungeonEreignisse.waren), `genutzt` (Stellen der
## getauschten Angebote und der Kauf, wird ergänzt) liegt im Run; `fertig` wird beim
## Schließen gerufen (true = nichts mehr zu holen).
static func oeffnen(parent: Node, angebote: Array, waren: Array, genutzt: Array, fertig: Callable) -> CanvasLayer:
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
	layer.set_meta(&"angebote", angebote)
	layer.set_meta(&"waren", waren)
	layer.set_meta(&"genutzt", genutzt)
	layer.set_meta(&"fertig", fertig)
	layer.set_meta(&"reiter", REITER_TAUSCH)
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
	var angebote: Array = layer.get_meta(&"angebote")
	var genutzt: Array = layer.get_meta(&"genutzt")
	Bewegung.zu(layer)
	if fertig.is_valid():
		fertig.call(DungeonEreignisse.ausverkauft(angebote, genutzt))


## Zählt ein Druck auf die Knöpfe gerade (Sperre DOPPELKLICK_MS vorbei)? Auch für die
## KI-Brücke. Die Reiter sind nie gesperrt.
static func bereit(layer: CanvasLayer) -> bool:
	return Time.get_ticks_msec() >= int(layer.get_meta(&"gesperrt_bis", 0))


static func _sperren(layer: CanvasLayer) -> void:
	layer.set_meta(&"gesperrt_bis", Time.get_ticks_msec() + DOPPELKLICK_MS)


## Reiter wechseln (REITER_*). Der Fokus bleibt auf dem Reiter, zur Ware führt S.
static func reiter_waehlen(layer: CanvasLayer, id: StringName) -> void:
	layer.set_meta(&"reiter", id)
	_fuellen(layer, "", true)


## Baut den Inhalt neu; `ergebnis` = sachliche Zeile nach einem Tausch oder Kauf. Der
## Fokus geht auf die erste nutzbare Ware, mit `auf_reiter` auf den offenen Reiter.
static func _fuellen(layer: CanvasLayer, ergebnis: String, auf_reiter := false) -> void:
	var box: VBoxContainer = layer.get_meta(&"box")
	# Ausblenden statt aushängen: der gedrückte Knopf sendet gerade noch.
	for kind in box.get_children():
		kind.hide()
		kind.queue_free()
	layer.set_meta(&"fragt", {})
	_sperren(layer)
	var titel_platz := box.get_child_count()  # davor nur noch das Ausgeblendete
	box.add_child(Bildschirm.fenster_titel(Loc.pick("Fahrender Händler", "Travelling merchant"), true))
	var aktuell: StringName = layer.get_meta(&"reiter")
	var reihe := HBoxContainer.new()
	reihe.add_theme_constant_override("separation", 8)
	reihe.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(reihe)
	var offener_reiter: Button = null
	for reiter: Array in [[REITER_TAUSCH, Loc.pick("Tausch", "Trade")],
			[REITER_AUSRUESTUNG, Loc.pick("Ausrüstung", "Equipment")]]:
		var id: StringName = reiter[0]
		var knopf := _knopf(reiter[1], "reiter:%s" % id)
		knopf.custom_minimum_size = Vector2(150, 34)
		knopf.set_meta(&"fokus_trotz_gesperrt", true)  # der offene behält den Fokus
		UiTheme.als_aktiv(knopf, id == aktuell)
		knopf.pressed.connect(func() -> void:
			Sfx.play(&"menue")
			reiter_waehlen(layer, id))
		reihe.add_child(knopf)
		if id == aktuell:
			offener_reiter = knopf
	var inhalt := VBoxContainer.new()
	inhalt.custom_minimum_size = Vector2(BREITE, 0)
	inhalt.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	if aktuell == REITER_AUSRUESTUNG:
		_ausruestung_bauen(layer, inhalt, ergebnis)
	else:
		_tausch_bauen(layer, inhalt, ergebnis)
	box.add_child(inhalt)
	var zu := _knopf(Loc.pick("Schließen", "Close"), "zu")
	zu.custom_minimum_size = Vector2(BREITE, 38)
	zu.pressed.connect(func() -> void:
		if bereit(layer):
			schliessen(layer))
	box.add_child(zu)
	# Wird es zu hoch (Oberfläche größer gestellt), scrollt alles zwischen Titel und
	# „Schließen“.
	var liste := Bildschirm.liste_einbauen(box, titel_platz + 1, UiTheme.FENSTER_ABSTAND)
	var ziel := zu
	for knoten in inhalt.find_children("*", "Button", true, false):
		if not (knoten as Button).disabled:
			ziel = knoten
			break
	if auf_reiter and offener_reiter != null:
		ziel = offener_reiter
	ziel.grab_focus.call_deferred()
	_ins_bild(liste, ziel)


## Die Liste misst ihre Höhe erst nach den ersten Bildern, ein Fokus-Scroll davor
## verrutscht sie: danach ganz nach oben und den Knopf in den Blick holen.
static func _ins_bild(liste: ScrollContainer, knopf: Button) -> void:
	var baum := Engine.get_main_loop() as SceneTree
	for i in 3:
		await baum.process_frame
	if not is_instance_valid(liste) or not liste.is_inside_tree() or not is_instance_valid(knopf):
		return
	liste.scroll_vertical = 0
	if liste.is_ancestor_of(knopf) and knopf.has_focus():
		liste.ensure_control_visible(knopf)


# --- Tausch ------------------------------------------------------------------------

static func _tausch_bauen(layer: CanvasLayer, inhalt: VBoxContainer, ergebnis: String) -> void:
	var angebote: Array = layer.get_meta(&"angebote")
	var genutzt: Array = layer.get_meta(&"genutzt")
	inhalt.add_child(_zeile(Loc.pick("Jedes Angebot gilt einmal.", "Each offer can be taken once."), UiTheme.TEXT_DIM))
	if not ergebnis.is_empty():
		inhalt.add_child(_zeile(ergebnis, UiTheme.WERKSTOFF))
	for i in angebote.size():
		var angebot: Dictionary = angebote[i]
		var knopf := _knopf(DungeonEreignisse.angebot_text(angebot), "angebot:%d" % i)
		knopf.tooltip_text = knopf.text
		if i in genutzt:
			knopf.text = Loc.pick("Getauscht: ", "Traded: ") + knopf.text
			knopf.disabled = true
		elif not DungeonEreignisse.bezahlbar(angebot, GameState) \
				or DungeonEreignisse.platz_fehlt(angebot, GameState) > 0:
			knopf.disabled = true
		knopf.pressed.connect(func() -> void:
			if not bereit(layer):
				return
			if i in genutzt or not DungeonEreignisse.tauschen(angebot, GameState):
				Sfx.play(&"fehler")
				return
			genutzt.append(i)
			GameState.save_game()
			Sfx.play(&"gold")
			_fuellen(layer, Loc.pick("Erhalten: %d× %s", "Received: %d× %s")
				% [int(angebot["gibt"][1]), DungeonEreignisse.teil_name(angebot["gibt"][0])]))
		# Angebot und sein Vorrat gehören zusammen: enger als der Fensterabstand.
		var paar := VBoxContainer.new()
		paar.add_theme_constant_override("separation", 4)
		paar.add_child(knopf)
		paar.add_child(_zeile(_vorrat_text(angebot), UiTheme.TEXT_DIM))
		if bool(angebot["trank"]) and i not in genutzt:
			paar.add_child(_zeile(_platz_text(angebot), UiTheme.TEXT_DIM))
		inhalt.add_child(paar)


## „Material: 5× Stahlerz“ — was die Party von den Zutaten hat.
static func _vorrat_text(angebot: Dictionary) -> String:
	var teile: Array[String] = []
	for teil in angebot["nimmt"]:
		teile.append("%d× %s" % [GameState.material_count(teil[0]), DungeonEreignisse.teil_name(teil[0])])
	return Loc.pick("Material: ", "Materials: ") + ", ".join(teile)


## Zustand der Inventare zu einem Trank-Angebot: freie Plätze der Helden und
## wie viele das Angebot braucht.
static func _platz_text(angebot: Dictionary) -> String:
	var frei := GameState.inventar_frei()
	var noetig := int(angebot["gibt"][1])
	if frei == 0:
		return Loc.pick("Inventare der Helden voll (nötig: %s)", "Hero inventories full (needed: %s)") \
			% Loc.anzahl(noetig, "Platz", "Plätze", "slot", "slots")
	return Loc.pick("Freie Plätze in den Inventaren: %d (nötig: %d)", "Free inventory slots: %d (needed: %d)") \
		% [frei, noetig]


# --- Ausrüstung gegen Gold -------------------------------------------------------------

## Links die Karte des offenen Teils (nach dem Kauf die des gekauften) mit dem Vergleich
## zum Getragenen, rechts die beiden Waren.
static func _ausruestung_bauen(layer: CanvasLayer, inhalt: VBoxContainer, ergebnis: String) -> void:
	var waren: Array = layer.get_meta(&"waren")
	var gekauft := DungeonEreignisse.gekauft(layer.get_meta(&"genutzt"))
	var auswahl := Loc.pick("Eines der beiden Teile ist zu kaufen.  ·  ", "One of the two items can be bought.  ·  ")
	inhalt.add_child(_zeile((auswahl if gekauft < 0 else "") + "Gold: %d" % GameState.gold, UiTheme.TEXT_DIM))
	if not ergebnis.is_empty():
		inhalt.add_child(_zeile(ergebnis, UiTheme.WERKSTOFF))
	var spalten := HBoxContainer.new()
	spalten.add_theme_constant_override("separation", 16)
	spalten.alignment = BoxContainer.ALIGNMENT_CENTER
	inhalt.add_child(spalten)
	var rechts := VBoxContainer.new()
	rechts.custom_minimum_size = Vector2(WAREN_BREITE, 0)
	rechts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rechts.add_theme_constant_override("separation", UiTheme.FENSTER_ABSTAND)
	for ware: Dictionary in waren:
		var art := int(ware["art"])
		if art == gekauft or (gekauft < 0 and art == DungeonEreignisse.KAUF_OFFEN):
			var karte := _karte(ware["teil"], layer.get_meta(&"studio", null))
			karte.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			spalten.add_child(karte)
		rechts.add_child(_ware_bauen(layer, ware, gekauft))
	spalten.add_child(rechts)


static func _karte(teil: ItemInstance, studio: PortraitStudio) -> Control:
	var wahl := BeuteMarken.vergleich(teil, GameState.eigene_helden())
	var held: Combatant = wahl.get("held")
	return ItemInfo.karte(teil, wahl.get("teil"), held != null, studio, true,
		held.display_name if held != null else "")


## Eine Ware: Überschrift, was man vor dem Kauf weiß, und der Kaufknopf. Das verdeckte
## Teil nennt Stufe und Chancen, seinen Namen erst, wenn es gekauft ist.
static func _ware_bauen(layer: CanvasLayer, ware: Dictionary, gekauft: int) -> Control:
	var art := int(ware["art"])
	var teil: ItemInstance = ware["teil"]
	var preis := int(ware["preis"])
	var offen := art == DungeonEreignisse.KAUF_OFFEN
	var tafel := PanelContainer.new()
	tafel.theme = UiTheme.innen_theme()  # eingelassenes Fach
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	tafel.add_child(box)
	box.add_child(_ware_zeile(Loc.pick("Offenes Teil", "Open item") if offen else Loc.pick("Verdecktes Teil", "Hidden item"),
		UiTheme.GOLD, UiTheme.SCHRIFT_KOPF))
	if offen or art == gekauft:
		box.add_child(_ware_zeile(teil.get_display_name(), LootGenerator.RARITY_COLORS[teil.rarity], UiTheme.SCHRIFT_TEXT))
		if gekauft < 0 or art == gekauft:
			_marken_bauen(box, teil, art == gekauft)
	else:
		box.add_child(_ware_zeile(Loc.pick("Stufe %d. Basis, Seltenheit und Affixe zeigen sich nach dem Kauf.",
			"Level %d. Base, rarity and affixes are revealed after buying.") % teil.item_level, UiTheme.TEXT))
		var chancen := HFlowContainer.new()
		chancen.alignment = FlowContainer.ALIGNMENT_CENTER
		chancen.add_theme_constant_override("h_separation", 14)
		chancen.add_theme_constant_override("v_separation", 2)
		for seltenheit: Enums.Rarity in DungeonEreignisse.VERDECKT_CHANCEN:
			chancen.add_child(_text(DungeonEreignisse.chance_text(seltenheit),
				LootGenerator.RARITY_COLORS[seltenheit], UiTheme.SCHRIFT_UNTER))
		box.add_child(chancen)
	var knopf := _knopf(Loc.pick("Kaufen für %d Gold", "Buy for %d gold") % preis, "kauf:%d" % art)
	box.add_child(knopf)
	if gekauft >= 0:
		knopf.text = Loc.pick("Gekauft", "Bought") if art == gekauft \
			else Loc.pick("Nicht mehr zu kaufen", "No longer for sale")
		knopf.disabled = true
	elif GameState.gold < preis:
		knopf.text += Loc.pick("  (zu wenig Gold)", "  (not enough gold)")
		knopf.disabled = true
	knopf.pressed.connect(func() -> void:
		if _bestaetigt(layer, knopf, Loc.pick("Wirklich kaufen? (%d Gold)", "Really buy? (%d gold)") % preis):
			_kaufen(layer, ware))
	return tafel


## Marken wie an jedem Fund: „Neu“ und „Besser für …“ (BeuteMarken). Vor dem Kauf
## trägt das Teil noch keine Marke, da zählt der Vergleich mit allem Gefundenen.
static func _marken_bauen(box: VBoxContainer, teil: ItemInstance, im_besitz: bool) -> void:
	var marken := BeuteMarken.marken(teil, GameState.eigene_helden())
	if bool(marken["neu"]) or (not im_besitz and BeuteMarken.ist_neu(teil, GameState.gefundenes())):
		box.add_child(_ware_zeile(BeuteMarken.neu_text(), UiTheme.BELOHNUNG))
	var besser := BeuteMarken.besser_text(marken["besser"])
	if not besser.is_empty():
		box.add_child(_ware_zeile(besser, UiTheme.GUT))


## Der erste Druck stellt die Rückfrage auf dem Knopf (eine offene auf einem anderen
## verfällt), der zweite bestätigt sie. Während der Sperre zählt keiner von beiden.
static func _bestaetigt(layer: CanvasLayer, knopf: Button, frage: String) -> bool:
	if not bereit(layer):
		return false
	var fragt: Dictionary = layer.get_meta(&"fragt")
	var vorher: Variant = fragt.get("knopf")
	if is_instance_valid(vorher) and vorher == knopf:
		return true
	if is_instance_valid(vorher):
		(vorher as Button).text = String(fragt["text"])
	layer.set_meta(&"fragt", {"knopf": knopf, "text": knopf.text})
	knopf.text = frage
	_sperren(layer)
	return false


static func _kaufen(layer: CanvasLayer, ware: Dictionary) -> void:
	if not DungeonEreignisse.kaufen(ware, layer.get_meta(&"genutzt"), GameState):
		Sfx.play(&"fehler")
		return
	GameState.save_game()
	var teil: ItemInstance = ware["teil"]
	Sfx.play(&"seltener_fund" if teil.rarity >= Enums.Rarity.EPIC else &"kaufen")
	_fuellen(layer, Loc.pick("Gekauft: %s", "Bought: %s") % teil.get_display_name()
		+ (Loc.pick("  (Taschen voll, wartet)", "  (bags full, waiting)") if teil in GameState.beute_warteliste else ""))


# --- Bausteine -------------------------------------------------------------------------

static func _knopf(text: String, kennung: String) -> Button:
	var knopf := Button.new()
	knopf.text = text
	knopf.custom_minimum_size = Vector2(0, 38)
	knopf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	knopf.set_meta(KNOPF, kennung)
	return knopf


static func _text(text: String, farbe: Color, groesse: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", farbe)
	label.add_theme_font_size_override("font_size", groesse)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## Umbrechende Zeile einer Ware.
static func _ware_zeile(text: String, farbe: Color, groesse := UiTheme.SCHRIFT_UNTER) -> Label:
	var label := _text(text, farbe, groesse)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Umbrechende Zeile über die ganze Breite.
static func _zeile(text: String, farbe: Color) -> Label:
	var label := _ware_zeile(text, farbe)
	label.custom_minimum_size = Vector2(BREITE, 0)
	return label
