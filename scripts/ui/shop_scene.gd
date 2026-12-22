extends Control
## Händler & Alchemist: Tränke, Kräuter und einfache Werkstoffe kaufen,
## zufällige Ausrüstung um den Party-Schnitt (nur Gold), Tränke brauen.
## Ein Kur-Trank pro Statuseffekt; das Allheilmittel wird aus allen
## Kur-Tränken zusammen gebraut.

const SHOP_SCENE := "res://scenes/hub/shop_scene.tscn"
## Spalte „Name · im Vorrat“ der Trank-Liste.
const NAME_BREITE := 300.0
## Knöpfe je Ware (Tränke, Kräuter, Werkstoffe): so viele Stück auf einmal.
const KAUF_MENGEN: Array[int] = [1, 5]

var _medaillen_ergebnis := ""  ## Text des letzten Medaillen-Tauschs
var _gold_label: Label
var _materials_label: Label
var _buy_list: VBoxContainer
var _craft_list: VBoxContainer
var _orders_list: VBoxContainer
var _medal_list: VBoxContainer
var _material_list: VBoxContainer
var _gear_list: VBoxContainer
var _studio: PortraitStudio  ## rendert Trank-, Material- und Ausrüstungs-Icons
## Zuletzt gekaufter Gegenstand (wird groß angezeigt).
var _gekauft: ItemInstance = null
## Ware » ihre Kauf-Knöpfe in der Reihenfolge von KAUF_MENGEN (je Neuaufbau neu).
var _kauf_knoepfe: Dictionary = {}
var _brau_knoepfe: Dictionary = {}  ## Trank » [„Craften“] (je Neuaufbau neu)
var _medaillen_knoepfe: Dictionary = {}  ## Zeile im Medaillen-Tausch » [Knopf] (je Neuaufbau neu)

## Untertabs (Kaufen/Alchemie/Aufträge/Medaillen): id → Bereichs-Container
## bzw. Tab-Button. Getrennt statt alles nebeneinander — Übersicht.
var _sections: Dictionary = {}
var _section_buttons: Dictionary = {}


func _ready() -> void:
	GameState.ensure_orders()
	theme = UiTheme.get_theme()
	_studio = PortraitStudio.new()
	add_child(_studio)
	Music.play(&"stadt")
	_build_layout()
	_refresh()
	_open_section(&"kaufen")
	UiTheme.focus_first_button(self)
	# Nach dem Start-Fokus (sonst griffe er nach einem gesperrten Knopf).
	_taschen_pruefen.call_deferred()


## Taschen voll: wartende Beute zeigen; „Aufräumen“ führt hierher zurück.
func _taschen_pruefen() -> void:
	TaschenVoll.pruefen(self, func() -> void:
		TaschenVoll.inventar_oeffnen(get_tree(), SHOP_SCENE))


func _open_section(id: StringName) -> void:
	for key in _sections:
		_sections[key].visible = key == id
		UiTheme.als_aktiv(_section_buttons[key], key == id)


## Die Kauf-Knöpfe einer Ware, einer je Menge. `kaufen(menge)` zahlt und bucht, alles
## oder nichts. Gilt der angezeigte Preis nicht mehr (im Koop ändert ein neuer
## Mitspieler den Party-Schnitt), zeigt der Druck nur den neuen.
func _kauf_knoepfe_bauen(ware: StringName, stueckpreis: Callable, kaufen: Callable) -> Array[Button]:
	var knoepfe: Array[Button] = []
	for menge in KAUF_MENGEN:
		var preis: int = stueckpreis.call() * menge
		var knopf := Button.new()
		knopf.text = Loc.pick("%d× kaufen (%s G)", "Buy %d× (%s G)") % [menge, Loc.ganzzahl(preis)]
		knopf.disabled = GameState.gold < preis
		knopf.pressed.connect(func() -> void:
			if stueckpreis.call() * menge != preis:
				Sfx.play(&"fehler")
			elif GameState.gold < preis:
				Sfx.play(&"fehler")
				return
			else:
				kaufen.call(menge)
				Sfx.play(&"gold")
			# Vor _refresh() anmelden: kommt damit vor UiTheme.fokus_retten an die Reihe.
			_fokus_an_ware.call_deferred(_kauf_knoepfe, ware, KAUF_MENGEN.find(menge))
			_refresh())
		knoepfe.append(knopf)
	_kauf_knoepfe[ware] = knoepfe
	return knoepfe


## Nach Kauf, Brauen und Medaillen-Tausch bleibt der Fokus bei derselben Ware: auf derselben Menge, sonst
## auf der kleineren, und geht auch die nicht mehr, auf deren gesperrtem Knopf. Sonst
## spränge er zur nächsten Ware, und ein weiterer Druck kaufte oder braute die.
func _fokus_an_ware(knoepfe_je_ware: Dictionary, ware: StringName, stelle: int) -> void:
	var knoepfe: Array = knoepfe_je_ware.get(ware, [])
	if knoepfe.is_empty():
		return
	while stelle > 0 and (knoepfe[stelle] as Button).disabled:
		stelle -= 1
	UiTheme.fokus_auf(knoepfe[stelle])


func _on_craft(def: ConsumableDef) -> void:
	if GameState.craft(def):
		Sfx.play(&"trank")
		_fokus_an_ware.call_deferred(_brau_knoepfe, def.id, 0)
		_refresh()
	else:
		Sfx.play(&"fehler")


func _build_layout() -> void:
	var b := Bildschirm.bauen(self, Loc.pick("Händler & Alchemist", "Merchant & alchemist"), &"laden",
		func() -> void: StadtSzene.zurueck(get_tree(), &"haendler"), Loc.pick("Stadt", "Town"))
	_gold_label = b.info("")
	_materials_label = b.untertitel  # Materialien-Zeile (wird in _refresh gefüllt)
	_materials_label.visible = true
	var main := b.inhalt

	# Untertabs: Kaufen · Alchemie · Aufträge · Medaillen — jede Sektion
	# eine eigene, ruhige Ansicht (User-Wunsch: mehr Übersicht).
	var section_bar := HFlowContainer.new()  # bricht bei großer Oberfläche um
	section_bar.add_theme_constant_override("h_separation", 8)
	section_bar.add_theme_constant_override("v_separation", 8)
	main.add_child(section_bar)
	for entry in [[&"kaufen", Loc.pick("Tränke", "Potions")],
			[&"materialien", Loc.pick("Kräuter & Werkstoffe", "Herbs & materials")],
			[&"ausruestung", Loc.pick("Ausrüstung", "Equipment")],
			[&"alchemie", Loc.pick("Alchemie (Brauen)", "Alchemy (brewing)")],
			[&"auftraege", Loc.pick("Aufträge", "Orders")],
			[&"medaillen", Loc.pick("Medaillen-Tausch", "Medal exchange")]]:
		var section_button := Button.new()
		section_button.text = entry[1]
		section_button.custom_minimum_size = Vector2(150, 34)
		section_button.pressed.connect(_open_section.bind(entry[0]))
		section_bar.add_child(section_button)
		_section_buttons[entry[0]] = section_button

	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(body)

	_buy_list = _make_section(body, &"kaufen")
	_craft_list = _make_section(body, &"alchemie")
	_orders_list = _make_section(body, &"auftraege")
	_medal_list = _make_section(body, &"medaillen")
	_material_list = _make_section(body, &"materialien")
	_gear_list = _make_section(body, &"ausruestung")


## Eine Untertab-Sektion: Scroll-Bereich über die volle Fläche, darin die
## Inhaltsliste. Sichtbarkeit steuert _open_section.
func _make_section(body: Control, id: StringName) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	Bildschirm.kanten(scroll)
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.follow_focus = true  # Tastatur: der fokussierte Eintrag bleibt im Bild
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED  # nie quer
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	_sections[id] = scroll
	return list


func _refresh() -> void:
	UiTheme.fokus_retten(self)  # Neuaufbau: Tastatur-Fokus bleibt an seinem Platz
	_gold_label.text = "Gold: %d" % GameState.gold

	var material_parts: Array[String] = []
	for id in MaterialLibrary.ids_der_art(&"kraut"):
		material_parts.append("%s ×%d" % [MaterialLibrary.display_name(id),
			GameState.material_count(id)])
	_materials_label.text = Loc.pick("Materialien:  ", "Materials:  ") + "   ".join(material_parts)

	_kauf_knoepfe.clear()
	_brau_knoepfe.clear()
	for child in _buy_list.get_children():
		child.queue_free()
	_buy_list.add_child(_abschnitt_hinweis(Loc.pick("Gekauftes liegt im Vorrat.", "Purchases go into the stock.")
		+ " " + vorrat_satz()))
	for def in ConsumableLibrary.buyable_defs():
		_buy_list.add_child(_make_buy_row(def))

	for child in _craft_list.get_children():
		child.queue_free()
	_craft_list.add_child(_abschnitt_hinweis(Loc.pick("Gebrautes liegt im Vorrat.", "Brews go into the stock.")
		+ " " + vorrat_satz()))
	for def in ConsumableLibrary.craftable_defs():
		_craft_list.add_child(_make_craft_row(def))

	for child in _orders_list.get_children():
		child.queue_free()
	for order in GameState.merchant_orders:
		_orders_list.add_child(_make_order_row(order))

	for child in _medal_list.get_children():
		child.queue_free()
	var medal_count := Label.new()
	medal_count.text = Loc.pick("Im Besitz: %d (aus Truhen, Risiko-Truhen, Tresoren und Bossen)",
		"Owned: %d (from chests, risk chests, vaults and bosses)") % GameState.medals
	medal_count.modulate = UiTheme.BELOHNUNG
	medal_count.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_medal_list.add_child(medal_count)
	# Was der letzte Tausch gebracht hat (Spieltest 2026-10-24: nur der
	# Zähler änderte sich).
	if not _medaillen_ergebnis.is_empty():
		var ergebnis := Label.new()
		ergebnis.text = Loc.pick("Erhalten: %s", "Received: %s") % _medaillen_ergebnis
		ergebnis.add_theme_color_override("font_color", UiTheme.GOLD)
		ergebnis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_medal_list.add_child(ergebnis)
	_baue_medaillen_stufen()
	_baue_bestiarium_stufen()
	_medal_list.add_child(_medal_offer(
		Loc.pick("3 Medaillen » Schmiede-Paket (je 3× Erz/Leder/Kristall)",
			"3 medals » smithing bundle (3× ore/leather/crystal each)"), 3,
		func() -> String:
			var teile: Array[String] = []
			for material in [&"eisenerz", &"lederreste", &"kristallstaub"]:
				GameState.add_material(material, 3)
				teile.append("3× %s" % MaterialLibrary.display_name(material))
			return ", ".join(teile)))
	_medal_list.add_child(_medal_offer(
		Loc.pick("8 Medaillen » garantiert EPISCHES Item (Party-Schnitt)",
			"8 medals » guaranteed EPIC item (party average)"), 8,
		func() -> String:
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			var item := LootGenerator.roll_item_with_rarity(
				GameState.average_party_level(), Enums.Rarity.EPIC, rng)
			item.gemacht = true  # Medaillen-Tausch: kein Fund, keine Splitter
			var drin := GameState.item_aufnehmen(item)
			return "%s (%s)%s" % [item.get_display_name(), LootGenerator.rarity_name(item.rarity),
				"" if drin else Loc.pick(" — Taschen voll, wartet", " — bags full, waiting")]))

	_baue_materialien()
	_baue_ausruestung()


## Tränke und Alchemie: Der Vorrat bleibt in der Stadt.
static func vorrat_satz() -> String:
	return Loc.pick("In den Dungeon kommt nur mit, was die Helden im Inventar tragen (Lagerfeuer » Ausrüstung & Inventar).",
		"Only what the heroes carry in their inventory comes along into the dungeon (Campfire » Equipment & inventory).")


## Kräuter & Werkstoffe: Kräuter fürs Brauen, Werkstoffe der Stufe 1 für die
## Schmiede — jeweils einzeln oder im Fünferpack.
func _baue_materialien() -> void:
	for child in _material_list.get_children():
		child.queue_free()
	_material_list.add_child(_abschnitt_hinweis(Loc.pick("Edlere Werkstoffe (Stahl, Mithril …) und Runen verkauft niemand — die gibt es nur als Beute.",
		"Finer materials (steel, mithril …) and runes aren't for sale — they only come as loot.")))
	for id in Haendler.MATERIAL_PREIS:
		var preis: int = Haendler.material_preis(id, GameState.preisstufe())
		var panel := PanelContainer.new()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		panel.add_child(row)
		row.add_child(UiHolz.icon(VorratIcons.material(_studio, id), 36))
		var info := Label.new()
		info.text = "%s   (%s %d)" % [MaterialLibrary.display_name(id), Loc.pick("hast", "have"),
			GameState.material_count(id)]
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var kaufen := func(menge: int) -> void:
			GameState.gold -= preis * menge
			GameState.add_material(id, menge)
			GameState.save_game()
		var stueckpreis := func() -> int: return Haendler.material_preis(id, GameState.preisstufe())
		for knopf in _kauf_knoepfe_bauen(id, stueckpreis, kaufen):
			row.add_child(knopf)
		_material_list.add_child(panel)


## Ausrüstung: Art wählen, bezahlen, überraschen lassen. Level ≈ Party-Schnitt,
## alles andere Zufall — teurer als die Schmiede, dafür ohne Materialien.
func _baue_ausruestung() -> void:
	for child in _gear_list.get_children():
		child.queue_free()
	var schnitt := GameState.average_party_level()
	var preis := Haendler.ausruestung_preis(schnitt)
	_gear_list.add_child(_abschnitt_hinweis(Loc.pick("Die Händlerin zwinkert: „Sag mir die Art, leg das Gold hin — was im Sack steckt, siehst du danach.“  Level etwa %d (Party-Schnitt), mindestens Magisch.",
		"The merchant winks: \"Name the kind, put down the gold — you'll see what's in the bag afterwards.\"  Level about %d (party average), at least magic.") % schnitt))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	_gear_list.add_child(flow)
	for k in Smith.KATEGORIEN:
		var knopf := Button.new()
		knopf.text = "%s\n%d Gold" % [Smith.kategorie_name(k), preis]
		knopf.custom_minimum_size = Vector2(170, 56)
		knopf.disabled = GameState.gold < preis
		var kategorie_id: StringName = k["id"]
		# Stellvertreter-Icon der Art (wie die Tränke im Kampf-Item-Menü).
		knopf.icon = GegenstandIcons.kategorie(_studio, kategorie_id)
		knopf.texture_filter = UiHolz.ICON_FILTER_KNOPF
		knopf.add_theme_constant_override("icon_max_width", 36)
		knopf.pressed.connect(func() -> void:
			if GameState.gold < preis:
				Sfx.play(&"fehler")
				return
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			var item := Haendler.ausruestung_kaufen(kategorie_id, schnitt, rng)
			if item == null:
				Sfx.play(&"fehler")
				return
			GameState.gold -= preis
			GameState.item_aufnehmen(item)
			GameState.save_game()
			Sfx.play(&"kaufen")
			_gekauft = item
			_refresh()
			_taschen_pruefen())
		flow.add_child(knopf)
	if _gekauft != null:
		var titel := Label.new()
		titel.text = Loc.pick("Gekauft:", "Bought:")
		titel.add_theme_font_size_override("font_size", 16)
		_gear_list.add_child(titel)
		var karte := ItemInfo.karte(_gekauft, null, false, _studio)
		karte.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		Bewegung.beim_einhaengen(karte)
		_gear_list.add_child(karte)


static func _abschnitt_hinweis(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate = UiTheme.HALB
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Medaillen-Stufen: feste Belohnungen für insgesamt gesammelte Medaillen —
## die nächste abholbare Stufe und die zwei danach.
func _baue_medaillen_stufen() -> void:
	var titel := Label.new()
	titel.text = Loc.pick("Medaillen-Stufen — insgesamt gesammelt: %d", "Medal tiers — collected in total: %d") \
		% GameState.medaillen_gesamt
	titel.add_theme_color_override("font_color", UiTheme.GOLD)
	_medal_list.add_child(titel)
	var schnitt := GameState.average_party_level()
	for versatz in 3:
		var index := GameState.medaillen_stufen + versatz
		var zeile := HBoxContainer.new()
		zeile.add_theme_constant_override("separation", 10)
		_medal_list.add_child(zeile)
		var text := Label.new()
		text.text = "%d » %s" % [MedaillenStufen.schwelle(index),
			MedaillenStufen.text(MedaillenStufen.belohnung(index), schnitt)]
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		zeile.add_child(text)
		if versatz == 0:
			var knopf := Button.new()
			knopf.text = Loc.pick("Abholen", "Claim")
			knopf.disabled = not MedaillenStufen.abholbar(GameState.medaillen_gesamt, index)
			_medaillen_knoepfe[&"medaillen_stufe"] = [knopf]
			knopf.pressed.connect(func() -> void:
				var erhalten := MedaillenStufen.abholen(GameState)
				if erhalten.is_empty():
					Sfx.play(&"fehler")
					return
				_medaillen_ergebnis = erhalten
				GameState.save_game()
				Sfx.play(&"seltener_fund")
				_fokus_an_ware.call_deferred(_medaillen_knoepfe, &"medaillen_stufe", 0)
				_refresh())
			zeile.add_child(knopf)
		else:
			text.modulate = UiTheme.BLASS
	var trenner := HSeparator.new()
	_medal_list.add_child(trenner)


## Bestiarium-Stufen: je 5 entdeckte Grundtypen eine feste Belohnung
## (Gold oder Mini-Medaillen + Rüstungsfarbe) — wie die Medaillen-Stufen.
func _baue_bestiarium_stufen() -> void:
	var entdeckt := GameState.entdeckte_grundtypen()
	var titel := Label.new()
	titel.text = Loc.pick("Bestiarium-Stufen — entdeckte Grundtypen: %d/%d",
		"Bestiary tiers — base types discovered: %d/%d") % [entdeckt, BestiariumStufen.grundtypen()]
	titel.add_theme_color_override("font_color", UiTheme.GOLD)
	_medal_list.add_child(titel)
	var level := GameState.average_party_level()
	for versatz in 3:
		var index := GameState.bestiarium_stufen + versatz
		if index >= BestiariumStufen.anzahl():
			if versatz == 0:
				var fertig := Label.new()
				fertig.text = Loc.pick("Alle %d Stufen abgeholt.", "All %d tiers claimed.") % BestiariumStufen.anzahl()
				fertig.modulate = UiTheme.BLASS
				_medal_list.add_child(fertig)
			break
		var zeile := HBoxContainer.new()
		zeile.add_theme_constant_override("separation", 10)
		_medal_list.add_child(zeile)
		var text := Label.new()
		text.text = "%d » %s" % [BestiariumStufen.schwelle(index), BestiariumStufen.text(index, level)]
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		zeile.add_child(text)
		if versatz == 0:
			var knopf := Button.new()
			knopf.text = Loc.pick("Abholen", "Claim")
			knopf.disabled = not BestiariumStufen.abholbar(entdeckt, index)
			_medaillen_knoepfe[&"bestiarium_stufe"] = [knopf]
			knopf.pressed.connect(func() -> void:
				var erhalten: String = BestiariumStufen.abholen(GameState)
				if erhalten.is_empty():
					Sfx.play(&"fehler")
					return
				_medaillen_ergebnis = erhalten
				GameState.save_game()
				Sfx.play(&"seltener_fund")
				_fokus_an_ware.call_deferred(_medaillen_knoepfe, &"bestiarium_stufe", 0)
				_refresh())
			zeile.add_child(knopf)
		else:
			text.modulate = UiTheme.BLASS
	_medal_list.add_child(HSeparator.new())


## Tausch-Button: Medaillen gegen Belohnung (gesperrt, wenn zu wenige).
func _medal_offer(label: String, cost: int, grant: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.disabled = GameState.medals < cost
	var zeile := StringName("tausch_%d" % cost)
	_medaillen_knoepfe[zeile] = [button]
	button.pressed.connect(func() -> void:
		if GameState.medals < cost:
			Sfx.play(&"fehler")
			return
		GameState.medals -= cost
		_medaillen_ergebnis = String(grant.call())
		GameState.save_game()
		Sfx.play(&"bestaetigen")
		_fokus_an_ware.call_deferred(_medaillen_knoepfe, zeile, 0)
		_refresh()
		_taschen_pruefen())
	return button


func _make_order_row(order: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)

	var task := Label.new()
	task.text = MerchantOrders.describe(order)
	task.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(task)

	var reward := Label.new()
	reward.text = Loc.pick("Belohnung: ", "Reward: ") + MerchantOrders.reward_text(order)
	reward.modulate = UiTheme.BELOHNUNG
	reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(reward)

	var claim := Button.new()
	claim.text = Loc.pick("Abgeben", "Turn in")
	claim.disabled = not MerchantOrders.is_complete(order, GameState)
	claim.pressed.connect(func() -> void:
		if GameState.claim_order(order):
			GameState.save_game()
			Sfx.play(&"bestaetigen")
			_refresh()
		else:
			Sfx.play(&"fehler"))
	box.add_child(claim)
	return panel


func _make_buy_row(def: ConsumableDef) -> Control:
	var panel := PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	row.add_child(UiHolz.icon(VorratIcons.trank(_studio, def.id), 36))

	var info := Label.new()
	info.text = _mit_vorrat(def)
	info.tooltip_text = def.description
	info.mouse_filter = Control.MOUSE_FILTER_PASS
	info.custom_minimum_size.x = NAME_BREITE  # die Wirkungen stehen bündig
	row.add_child(info)

	# Wirkung sichtbar in der Zeile (den Tooltip sieht man per Tastatur nicht).
	var wirkung := Label.new()
	wirkung.text = def.description
	wirkung.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	wirkung.modulate = UiTheme.BLASS
	wirkung.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wirkung.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wirkung.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(wirkung)

	# Lange Preise bei großer Oberfläche: die Knöpfe brechen um.
	var knoepfe := HFlowContainer.new()
	knoepfe.alignment = FlowContainer.ALIGNMENT_END
	knoepfe.add_theme_constant_override("h_separation", 8)
	knoepfe.add_theme_constant_override("v_separation", 4)
	knoepfe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	knoepfe.size_flags_stretch_ratio = 1.4
	knoepfe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(knoepfe)
	var kaufen := func(menge: int) -> void:
		for i in menge:
			GameState.buy(def)
	for knopf in _kauf_knoepfe_bauen(def.id, GameState.trank_preis.bind(def), kaufen):
		knoepfe.add_child(knopf)
	return panel


func _make_craft_row(def: ConsumableDef) -> Control:
	var panel := PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	row.add_child(UiHolz.icon(VorratIcons.trank(_studio, def.id), 36))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var name_label := Label.new()
	name_label.text = _mit_vorrat(def)
	name_label.tooltip_text = def.description
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	info.add_child(name_label)
	var recipe_label := Label.new()
	recipe_label.text = Loc.pick("Rezept: ", "Recipe: ") + Raststaette.rezept_text(def)
	recipe_label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	recipe_label.modulate = UiTheme.BLASS
	# Umbrechen: Das Allheilmittel schob sonst die Zeile samt Knopf aus dem Bild.
	recipe_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(recipe_label)

	var craft := Button.new()
	craft.text = Loc.pick("Craften", "Craft")
	craft.disabled = not GameState.can_craft(def)
	craft.pressed.connect(_on_craft.bind(def))
	_brau_knoepfe[def.id] = [craft]
	row.add_child(craft)
	return panel


## Kauf und Brauen füllen den Vorrat (GameState.consumables); in die Inventare
## der Helden kommen Tränke über den Inventar-Bildschirm.
static func _mit_vorrat(def: ConsumableDef) -> String:
	return Loc.pick("%s  ·  im Vorrat: %d", "%s  ·  in stock: %d") % [def.display_name,
		GameState.consumable_count(def.id)]


