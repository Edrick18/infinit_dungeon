extends Control
## Schmiede (Lutz 2026-10-14): Reiter je Gegenstandsart. Man wählt nur die
## Werkstoff-Stufe, das Item-Level und optional eine Rune — welche Basis,
## Rarität und welche Affixe herauskommen, entscheidet der Amboss.
## Dazu ein Reiter „Neu würfeln“ für die Affixe vorhandener Items, zwei Reiter
## für Affix-Splitter: „Zerlegen“ (Funde zu Splittern) und „Affix setzen“ (mit
## Splittern gezielt einen Affix setzen, Fenster AffixWahlFenster), „Nachschmieden“
## (ein Teil auf das Party-Level heben) und „Prägen“ (Boss-Affix aus einer Essenz).

const NEU_WUERFELN := &"neu_wuerfeln"
const ZERLEGEN := &"zerlegen"
const AFFIX_SETZEN := &"affix_setzen"
const NACHSCHMIEDEN := &"nachschmieden"
const PRAEGEN := &"praegen"
const SMITH_SCENE := "res://scenes/hub/smith.tscn"
## Icon vor jeder möglichen Basis („Kann werden“).
const BASIS_ICON := 26
## Icon je Eintrag in der Auswahlliste „Neu würfeln“.
const REROLL_ICON := 24
## Icon je Zeile im Reiter „Zerlegen“ und je Splitter-Stufe im Vorrat.
const ZERLEGE_ICON := 32
const SPLITTER_ICON := 26
## Höchstens so viele Teile als Einzelzeilen im Reiter „Zerlegen“; die Sammelknöpfe
## nehmen auch den Rest.
const ZERLEGEN_ZEILEN := 100
## Seltenheiten der Sammelknöpfe (Episch und höher nur einzeln).
const SAMMEL_SELTENHEITEN := [Enums.Rarity.MAGIC, Enums.Rarity.RARE]
## Ein bestätigender Druck kürzer als das nach dem Erscheinen der Rückfrage zählt nicht
## (ein Doppelklick soll die Rückfrage nicht überspringen). Ebenso „Schmieden“ gleich
## nach dem Materialkauf: Der Fokus rückt dorthin.
const DOPPELKLICK_MS := 400

var _gold_label: Label
var _splitter_label: Label
var _tab_leiste: HFlowContainer
var _tabs: Dictionary = {}           ## Kategorie-ID » Button
var _links: VBoxContainer            ## Auftrag (Stufe, Level, Rune, Kosten)
var _rechts: VBoxContainer           ## Chancen + Ergebnis
var _vorschau: GegenstandVorschau    ## drehend: was entstehen kann
var _kategorie: StringName = &"nahkampf"
var _stufe := 1
var _level := 1
var _rune: StringName = &""
var _material_ms := -DOPPELKLICK_MS  ## Zeitpunkt des letzten Materialkaufs (Time.get_ticks_msec)
var _ergebnis: ItemInstance = null
var _ergebnis_text := ""
var _reroll_item: ItemInstance = null
var _studio: PortraitStudio  ## rendert die Ausrüstungs-Icons
## Reiter „Zerlegen“: Meldung der letzten Aktion, Schlüssel der offenen Rückfrage
## (ein zweiter Druck auf denselben Knopf führt aus), Platz der Vorschau-Karte.
var _zerlege_text := ""
var _fragt := ""
var _fragt_ms := 0  ## Zeitpunkt (Time.get_ticks_msec), zu dem die Rückfrage erschien
var _karte_box: VBoxContainer
## Reiter „Affix setzen“: Ziel-Item und die Stelle, die ersetzt wird (−1 = noch keine).
var _setzen_item: ItemInstance = null
var _setzen_stelle := -1
var _schmieden_knopf: Button  ## „Schmieden“ (je Neuaufbau neu)
var _wahl_knopf: Button  ## „Affix wählen …“ (Fokus nach dem Schließen des Fensters)
var _heben_item: ItemInstance = null  ## Reiter „Nachschmieden“: gewähltes Teil
## Reiter „Prägen“: großer Boss, sein Affix und das Ziel-Teil.
var _praege_boss: StringName = &""
var _praege_affix: StringName = &""
var _praege_item: ItemInstance = null
var _tat_knopf: Button  ## Hauptknopf der beiden Reiter (je Neuaufbau neu)


func _ready() -> void:
	theme = UiTheme.get_theme()
	Music.play(&"stadt")
	_level = GameState.average_party_level()
	_stufe = _beste_stufe_mit_material()
	_studio = PortraitStudio.new()
	add_child(_studio)
	_build_layout()
	_refresh()
	UiTheme.focus_first_button(self)
	# Nach dem Start-Fokus (sonst griffe er nach einem gesperrten Knopf).
	_taschen_pruefen.call_deferred()


## Taschen voll: wartende Beute zeigen; „Aufräumen“ führt hierher zurück.
func _taschen_pruefen() -> void:
	TaschenVoll.pruefen(self, func() -> void:
		TaschenVoll.inventar_oeffnen(get_tree(), SMITH_SCENE))


func _build_layout() -> void:
	var b := Bildschirm.bauen(self, Loc.pick("Schmiede", "Smithy"), &"schmiede",
		func() -> void: StadtSzene.zurueck(get_tree(), &"schmiede"), Loc.pick("Stadt", "Town"))
	_gold_label = b.info("")
	_splitter_label = b.info("", UiTheme.WERKSTOFF)
	b.setze_untertitel(Loc.pick("Art, Werkstoff und Level sind wählbar, das Ergebnis ist Zufall. Edlere Werkstoffe: höhere Level und bessere Chancen. Runen garantieren eine Mindest-Rarität.",
		"Type, material and level are your choice, the result is luck. Finer materials: higher levels and better odds. Runes guarantee a minimum rarity."))

	# Elf Reiter passen nicht in eine Zeile: die Leiste bricht um.
	_tab_leiste = HFlowContainer.new()
	_tab_leiste.add_theme_constant_override("h_separation", 6)
	_tab_leiste.add_theme_constant_override("v_separation", 6)
	# Fest über der scrollenden Seite: bei großer Oberfläche rutscht die Leiste so nie
	# aus dem Bild (der Start-Fokus liegt auf einem Reiter, bevor das Layout steht).
	_tab_leiste.theme = UiTheme.innen_theme()
	b.wurzel.add_child(_tab_leiste)
	b.wurzel.move_child(_tab_leiste, b.seite.get_index())
	for k in Smith.KATEGORIEN:
		_tab(k["id"], Smith.kategorie_name(k))
	_tab(NEU_WUERFELN, Loc.pick("Neu würfeln", "Reroll"))
	_tab(ZERLEGEN, Loc.pick("Zerlegen", "Dismantle"))
	_tab(AFFIX_SETZEN, Loc.pick("Affix setzen", "Set affix"))
	_tab(NACHSCHMIEDEN, Loc.pick("Nachschmieden", "Upgrade"))
	_tab(PRAEGEN, Loc.pick("Prägen", "Imprint"))

	var spalten := HBoxContainer.new()
	spalten.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spalten.add_theme_constant_override("separation", 16)
	b.inhalt.add_child(spalten)
	_links = VBoxContainer.new()
	_links.add_theme_constant_override("separation", 10)
	var links_tafel := Bildschirm.tafel(_links)
	links_tafel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	links_tafel.size_flags_stretch_ratio = 1.3
	spalten.add_child(links_tafel)
	var rechts_spalte := VBoxContainer.new()
	rechts_spalte.add_theme_constant_override("separation", 8)
	_vorschau = GegenstandVorschau.new()
	_vorschau.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rechts_spalte.add_child(_vorschau)
	_rechts = VBoxContainer.new()
	_rechts.add_theme_constant_override("separation", 8)
	rechts_spalte.add_child(_rechts)
	var rechts_tafel := Bildschirm.tafel(rechts_spalte)
	rechts_tafel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spalten.add_child(rechts_tafel)


func _tab(id: StringName, text: String) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(120, 34)
	button.pressed.connect(func() -> void:
		_kategorie = id
		_ergebnis = null
		_zerlege_text = ""
		_fragt = ""
		_refresh())
	_tab_leiste.add_child(button)
	_tabs[id] = button


## Ist der gewählte Reiter einer ohne Schmiede-Auftrag (keine Basis-Vorschau)?
func _ist_werkbank() -> bool:
	return _kategorie in [NEU_WUERFELN, ZERLEGEN, AFFIX_SETZEN, NACHSCHMIEDEN, PRAEGEN]


func _refresh() -> void:
	UiTheme.fokus_retten(self)  # Neuaufbau: Tastatur-Fokus bleibt an seinem Platz
	_gold_label.text = "Gold: %d" % GameState.gold
	_splitter_label.text = Loc.pick("Splitter: %d", "Shards: %d") % Smith.splitter_vorrat(GameState, 1)
	for id in _tabs:
		UiTheme.als_aktiv(_tabs[id], id == _kategorie)
	for child in _links.get_children():
		child.queue_free()
	for child in _rechts.get_children():
		child.queue_free()
	_karte_box = null
	_wahl_knopf = null
	_schmieden_knopf = null
	_tat_knopf = null
	# Mit Ergebnis (oder in einem Reiter ohne Auftrag) braucht die Tafel den Platz.
	_vorschau.visible = not _ist_werkbank() and _ergebnis == null
	if _kategorie == NEU_WUERFELN:
		_baue_neu_wuerfeln()
	elif _kategorie == ZERLEGEN:
		_baue_zerlegen()
	elif _kategorie == AFFIX_SETZEN:
		_baue_affix_setzen()
	elif _kategorie == NACHSCHMIEDEN:
		_baue_nachschmieden()
	elif _kategorie == PRAEGEN:
		_baue_praegen()
	else:
		_baue_auftrag()
		_baue_chancen()
		if _vorschau.visible:
			_vorschau.setze(Smith.moegliche_basen(_kategorie, _level), GegenstandLook.stufe(_level))
	_baue_ergebnis()


# --- Schmieden -----------------------------------------------------------------

func _baue_auftrag() -> void:
	var k := Smith.kategorie(_kategorie)
	var max_level := Smith.max_level(_stufe, GameState.highest_party_level())
	_level = clampi(_level, 1, max_level)

	_links.add_child(Bildschirm.ueberschrift(Smith.kategorie_name(k)))
	# Mögliche Basen mit Icon (fließend umbrochen, wie vorher die Namensliste).
	_links.add_child(_hinweis(Loc.pick("Kann werden:", "Can become:")))
	var basen := HFlowContainer.new()
	basen.add_theme_constant_override("h_separation", 14)
	basen.add_theme_constant_override("v_separation", 4)
	_links.add_child(basen)
	for base in Smith.moegliche_basen(_kategorie, _level):
		var name_label := _hinweis(base.display_name)
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		basen.add_child(name_label)
		UiHolz.icon_im_text(name_label, BASIS_ICON).texture = GegenstandIcons.textur(_studio, base,
			GegenstandLook.stufe(_level))

	# Werkstoff-Stufe: ein Knopf je Stufe mit Vorrat des Rezepts.
	_links.add_child(_zwischentitel(Loc.pick("Werkstoff", "Material")))
	var stufen := HFlowContainer.new()
	stufen.add_theme_constant_override("h_separation", 6)
	stufen.add_theme_constant_override("v_separation", 6)
	_links.add_child(stufen)
	for s in range(1, 6):
		var knopf := Button.new()
		var kosten := Smith.kosten(_kategorie, s, _level)
		var genug := _material_reicht(kosten)
		knopf.text = "%s%s" % [MaterialLibrary.stufen_name(s), "" if genug else " ✕"]
		knopf.tooltip_text = _vorrat_text(kosten) + "\n" + Loc.pick("Bis Level %s", "Up to level %s") \
			% (str(MaterialLibrary.STUFE_MAX_LEVEL[s - 1]) if MaterialLibrary.STUFE_MAX_LEVEL[s - 1] > 0 else "∞")
		knopf.custom_minimum_size = Vector2(96, 32)
		UiTheme.als_aktiv(knopf, s == _stufe)
		var stufe := s
		knopf.pressed.connect(func() -> void:
			_stufe = stufe
			_refresh())
		stufen.add_child(knopf)
	_links.add_child(_hinweis(_vorrat_text(Smith.kosten(_kategorie, _stufe, _level))))

	# Item-Level: −5 −1 [Regler] +1 +5 — höher kostet mehr Gold.
	_links.add_child(_zwischentitel(Loc.pick("Item-Level %d  (höchstens %d)", "Item level %d  (max %d)") % [_level, max_level]))
	var zeile := HBoxContainer.new()
	zeile.add_theme_constant_override("separation", 6)
	_links.add_child(zeile)
	for schritt in [-5, -1]:
		zeile.add_child(_level_knopf(schritt, max_level))
	var regler := HSlider.new()
	regler.min_value = 1
	regler.max_value = max_level
	regler.value = _level
	regler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	regler.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Ziehen: erst beim Loslassen übernehmen. Tastatur (A/D, Pfeile) und
	# Mausrad melden nur value_changed — auch die zählen (Prüfung 2026-11-09).
	regler.drag_started.connect(func() -> void: regler.set_meta(&"zieht", true))
	regler.drag_ended.connect(func(_geaendert: bool) -> void:
		regler.set_meta(&"zieht", false)
		_level = int(regler.value)
		_refresh())
	regler.value_changed.connect(func(wert: float) -> void:
		if regler.get_meta(&"zieht", false) or int(wert) == _level:
			return
		_level = int(wert)
		_refresh.call_deferred())
	zeile.add_child(regler)
	for schritt in [1, 5]:
		zeile.add_child(_level_knopf(schritt, max_level))

	# Rune (optional).
	_links.add_child(_zwischentitel(Loc.pick("Rune", "Rune")))
	var runen := OptionButton.new()
	runen.add_item(Loc.pick("Keine Rune", "No rune"))
	runen.set_item_metadata(0, &"")
	for id in MaterialLibrary.RUNEN_RARITAET:
		var anzahl := GameState.material_count(id)
		if anzahl > 0:
			runen.add_item("%s ×%d — %s" % [MaterialLibrary.display_name(id), anzahl,
				Loc.pick("mindestens %s", "at least %s") % ItemInfo.raritaet_name(MaterialLibrary.RUNEN_RARITAET[id])])
			runen.set_item_metadata(runen.item_count - 1, id)
			if id == _rune:
				runen.select(runen.item_count - 1)
	if GameState.material_count(_rune) <= 0:
		_rune = &""
	runen.disabled = runen.item_count <= 1
	runen.tooltip_text = Loc.pick("Runen droppen selten von Bossen.", "Runes rarely drop from bosses.")
	runen.item_selected.connect(func(index: int) -> void:
		_rune = runen.get_item_metadata(index)
		_refresh())
	_links.add_child(runen)

	# Kosten + Schmieden.
	var kosten := _kosten()
	var schmiedbar := not Smith.moegliche_basen(_kategorie, _level).is_empty()
	var schmieden := Button.new()
	schmieden.text = Loc.pick("Schmieden  —  %s", "Forge  —  %s") % _kosten_text(kosten)
	if not schmiedbar:
		# Fernkampf gibt es erst ab Level 2: der Grund steht am gesperrten Knopf.
		schmieden.text = Loc.pick("Schmieden  —  erst ab Item-Level %d", "Forge  —  from item level %d") \
			% Smith.kleinstes_level(_kategorie)
	schmieden.custom_minimum_size = Vector2(0, 44)
	schmieden.disabled = not GameState.can_pay(kosten) or not schmiedbar
	schmieden.pressed.connect(_schmieden)
	_schmieden_knopf = schmieden
	var luecke := Control.new()
	luecke.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_links.add_child(luecke)
	# Fehlt nur, was der Händler führt (Werkstoffe der Stufe 1): gleich hier kaufen.
	var fehlt := Haendler.fehlendes_material(GameState, kosten)
	if fehlt["kaeuflich"] and schmiedbar:
		var kaufen := Button.new()
		kaufen.text = Loc.pick("Fehlendes Material kaufen (%s Gold)", "Buy missing material (%s gold)") \
			% Loc.ganzzahl(int(fehlt["preis"]))
		kaufen.custom_minimum_size = Vector2(0, 36)
		kaufen.disabled = GameState.gold < int(fehlt["preis"])
		kaufen.pressed.connect(_material_kaufen)
		_links.add_child(kaufen)
	_links.add_child(schmieden)


## Kauft alles Material, das dem gewählten Schmiedestück fehlt, oder nichts.
func _material_kaufen() -> void:
	if Haendler.fehlendes_kaufen(GameState, _kosten()) != &"":
		Sfx.play(&"fehler")
		return
	_material_ms = Time.get_ticks_msec()
	GameState.save_game()
	Sfx.play(&"gold")
	_fokus_auf_schmieden.call_deferred()
	_refresh()


## Nach Materialkauf und Schmieden steht der Fokus auf „Schmieden“, auch gesperrt. Sonst
## spränge er auf Level oder Rune, nach dem Schmieden auf „Fehlendes Material kaufen“,
## und ein weiterer Druck löste das aus.
func _fokus_auf_schmieden() -> void:
	UiTheme.fokus_auf(_schmieden_knopf)


func _level_knopf(schritt: int, max_level: int) -> Button:
	var knopf := Button.new()
	knopf.text = "%+d" % schritt
	knopf.custom_minimum_size = Vector2(44, 30)
	knopf.disabled = (schritt < 0 and _level <= 1) or (schritt > 0 and _level >= max_level)
	knopf.pressed.connect(func() -> void:
		_level = clampi(_level + schritt, 1, max_level)
		_refresh())
	return knopf


## Kosten inkl. Rune (die Rune wird verbraucht).
func _kosten() -> Dictionary:
	var kosten := Smith.kosten(_kategorie, _stufe, _level)
	if _rune != &"":
		var mats: Dictionary = kosten["materials"]
		mats[_rune] = 1
	return kosten


func _baue_chancen() -> void:
	var chancen := Smith.raritaets_chancen(_stufe, _rune)
	if _ergebnis != null:
		# Unter den Chancen steht schon die Tafel des Ergebnisses: eine Zeile reicht.
		var teile: Array[String] = []
		for r in [Enums.Rarity.MAGIC, Enums.Rarity.RARE, Enums.Rarity.EPIC, Enums.Rarity.LEGENDARY]:
			teile.append("%s %d %%" % [ItemInfo.raritaet_name(r), roundi(float(chancen.get(r, 0.0)) * 100)])
		var kurz := Label.new()
		kurz.text = Loc.pick("Chancen: ", "Odds: ") + " · ".join(teile)
		kurz.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		kurz.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		kurz.modulate = UiTheme.HALB
		_rechts.add_child(kurz)
		return
	_rechts.add_child(Bildschirm.ueberschrift(Loc.pick("Chancen", "Odds")))
	for r in [Enums.Rarity.MAGIC, Enums.Rarity.RARE, Enums.Rarity.EPIC, Enums.Rarity.LEGENDARY]:
		var anteil: float = chancen.get(r, 0.0)
		var zeile := HBoxContainer.new()
		zeile.add_theme_constant_override("separation", 8)
		_rechts.add_child(zeile)
		var titel := Label.new()
		titel.text = ItemInfo.raritaet_name(r)
		titel.custom_minimum_size = Vector2(90, 0)
		titel.add_theme_color_override("font_color", LootGenerator.RARITY_COLORS[r])
		zeile.add_child(titel)
		var balken := ProgressBar.new()
		balken.max_value = 1.0
		balken.value = anteil
		balken.show_percentage = false
		balken.custom_minimum_size = Vector2(0, 14)
		balken.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		balken.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fuellung := StyleBoxFlat.new()
		fuellung.bg_color = LootGenerator.RARITY_COLORS[r]
		fuellung.set_corner_radius_all(3)
		balken.add_theme_stylebox_override("fill", fuellung)
		zeile.add_child(balken)
		var prozent := Label.new()
		prozent.text = "%d %%" % roundi(anteil * 100)
		prozent.custom_minimum_size = Vector2(48, 0)
		prozent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		zeile.add_child(prozent)


func _schmieden() -> void:
	if Time.get_ticks_msec() - _material_ms < DOPPELKLICK_MS:
		return
	var kosten := _kosten()
	if not GameState.pay(kosten):
		Sfx.play(&"fehler")
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var item := Smith.schmieden(_kategorie, _stufe, _level, _rune, rng)
	if item == null:
		Sfx.play(&"fehler")
		return
	var drin := GameState.item_aufnehmen(item)
	GameState.save_game()
	Sfx.play(&"schmiede")
	_ergebnis = item
	_ergebnis_text = Loc.pick("Geschmiedet!", "Forged!")
	if not drin:
		_ergebnis_text += Loc.pick(" Taschen voll (%d/%d), wartet.", " Bags full (%d/%d), waiting.") \
			% [GameState.inventory.size(), GameState.TASCHEN_LIMIT]
	_fokus_auf_schmieden.call_deferred()
	_refresh()
	_taschen_pruefen()


# --- Neu würfeln ---------------------------------------------------------------

func _baue_neu_wuerfeln() -> void:
	_links.add_child(Bildschirm.ueberschrift(Loc.pick("Affixe neu würfeln", "Reroll affixes")))
	_links.add_child(_hinweis(Loc.pick("Basis, Level und Rarität bleiben — Affixe und ihre Qualität werden neu ausgewürfelt. Ein gezielt gesetzter Affix und ein Boss-Affix bleiben.",
		"Base, level and rarity stay — affixes and their quality are rerolled. A targeted affix and a boss affix stay.")))
	var auswahl := _auswahl_liste()
	var kandidaten: Array[ItemInstance] = []
	for item in GameState.inventory:
		if item.rarity != Enums.Rarity.COMMON:
			kandidaten.append(item)
	if not kandidaten.has(_reroll_item):
		_reroll_item = kandidaten[0] if not kandidaten.is_empty() else null
	# Item-Icon vor jedem Eintrag (Liste und gewählter Eintrag); Figuren erst
	# beim Rendern bauen, die Schmiede steht sofort.
	auswahl.add_theme_constant_override("icon_max_width", REROLL_ICON)
	auswahl.texture_filter = UiHolz.ICON_FILTER
	auswahl.get_popup().add_theme_constant_override("icon_max_width", REROLL_ICON)
	_studio.bauen_verzoegern = true
	for item in kandidaten:
		auswahl.add_icon_item(GegenstandIcons.textur_item(_studio, item),
			"%s (Lv %d, %s)" % [item.get_display_name(), item.item_level,
			ItemInfo.raritaet_name(item.rarity)])
		auswahl.set_item_metadata(auswahl.item_count - 1, item)
		if item == _reroll_item:
			auswahl.select(auswahl.item_count - 1)
	_studio.bauen_verzoegern = false
	auswahl.item_selected.connect(func(index: int) -> void:
		_reroll_item = auswahl.get_item_metadata(index)
		_ergebnis = null  # die Tafel zeigt wieder den gewählten Gegenstand
		_refresh())
	_links.add_child(auswahl)
	# Marke: welcher Affix gezielt gesetzt ist (er bleibt beim Neuwürfeln).
	if _reroll_item != null and _reroll_item.gezielt_id != &"":
		for i in _reroll_item.affixes.size():
			if _reroll_item.affixes[i].id == _reroll_item.gezielt_id:
				var marke := _hinweis(Loc.pick("Gezielt gesetzt (bleibt): %s", "Targeted (stays): %s")
					% ItemInfo.affix_zeile(_reroll_item, i))
				marke.add_theme_color_override("font_color", UiTheme.WERKSTOFF)
				marke.modulate = Color.WHITE
				_links.add_child(marke)
				break
	var knopf := Button.new()
	knopf.custom_minimum_size = Vector2(0, 44)
	if _reroll_item == null:
		knopf.text = Loc.pick("Kein Gegenstand mit Affixen im Inventar", "No item with affixes in the inventory")
		knopf.disabled = true
		auswahl.disabled = true
	elif Smith.reroll_wuerfelt(_reroll_item) <= 0:
		# Nichts zu würfeln (nur der gezielte Affix): Gold und Kristall wären umsonst.
		knopf.text = Loc.pick("Nichts neu zu würfeln — der gezielte Affix bleibt",
			"Nothing to reroll — the targeted affix stays")
		knopf.disabled = true
	else:
		# Der Knopf nennt, was dieser Wurf verbraucht: Fehlt die passende Stufe, einen edleren Kristall.
		var stufe := Smith.reroll_stufe(GameState, _reroll_item)
		_links.add_child(_hinweis(Loc.pick("Kristall-Stufe nach dem höheren Wert: Item-Level %d, durchschnittliches Party-Level %d",
			"Crystal tier by the higher value: item level %d, average party level %d")
			% [_reroll_item.item_level, Smith.hebe_ziel(GameState)]))
		_links.add_child(_hinweis(Loc.pick("Vorrat: %d Kristalle ab Stufe %s, die niedrigste Stufe wird zuerst verbraucht",
			"In stock: %d crystals of tier %s or better, the lowest tier is used first")
			% [Smith.vorrat_ab(GameState, &"kristall", stufe), MaterialLibrary.stufen_name(stufe)]))
		var grund := Smith.reroll_pruefen(GameState, _reroll_item)
		if grund != &"":
			var sperre := _hinweis(Loc.pick("Gold fehlt", "Not enough gold") if grund == Smith.GRUND_GOLD
				else Loc.pick("Kein Kristall ab Stufe %s", "No crystal of tier %s or better") % MaterialLibrary.stufen_name(stufe))
			sperre.add_theme_color_override("font_color", UiTheme.SCHLECHT)
			sperre.modulate = Color.WHITE
			_links.add_child(sperre)
		knopf.text = Loc.pick("Neu würfeln  —  %s", "Reroll  —  %s") % _kosten_text(Smith.reroll_zahlung(GameState, _reroll_item))
		knopf.disabled = grund != &""
		knopf.pressed.connect(func() -> void:
			var rng := RandomNumberGenerator.new()
			rng.randomize()
			if Smith.neu_wuerfeln(GameState, _reroll_item, rng) != &"":
				Sfx.play(&"fehler")
				return
			GameState.save_game()
			Sfx.play(&"schmiede")
			_ergebnis = _reroll_item
			_ergebnis_text = Loc.pick("Neu gewürfelt!", "Rerolled!")
			_refresh())
	if _reroll_item != null:
		_rechts.add_child(Bildschirm.ueberschrift(Loc.pick("Aktuell", "Current")))
		if _ergebnis != _reroll_item:
			_rechts.add_child(ItemInfo.karte(_reroll_item, null, false, _studio, true))
	var luecke := Control.new()
	luecke.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_links.add_child(luecke)
	_links.add_child(knopf)


func _baue_ergebnis() -> void:
	if _ergebnis == null:
		return
	_rechts.add_child(HSeparator.new())
	_rechts.add_child(Bildschirm.ueberschrift(_ergebnis_text))
	var karte := ItemInfo.karte(_ergebnis, null, false, _studio, true)
	Bewegung.beim_einhaengen(karte)
	_rechts.add_child(karte)


# --- Zerlegen ------------------------------------------------------------------

## Teile in den Taschen, die beim Zerlegen etwas geben, die meisten Splitter zuerst
## (bei Gleichstand in Taschen-Reihenfolge).
func _zerlegbar() -> Array[ItemInstance]:
	var liste: Array[ItemInstance] = []
	for item in GameState.inventory:
		if Smith.zerlege_ertrag(item) > 0:
			liste.append(item)
	var stelle := {}
	for i in liste.size():
		stelle[liste[i]] = i
	liste.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool:
		var ertrag_a := Smith.zerlege_ertrag(a)
		var ertrag_b := Smith.zerlege_ertrag(b)
		if ertrag_a != ertrag_b:
			return ertrag_a > ertrag_b
		return stelle[a] < stelle[b])
	return liste


## Teile dieser Seltenheit, die ein Sammelknopf nimmt: ohne besondere Teile (Boss-
## Affix, Regelbruch, Wandel), ohne gezielt gesetzten Affix, ohne Nachgeschmiedetes
## und ohne das, was die Behalten-Liste des Auto-Verkaufs schützt (auch bei ausgeschaltetem Auto-Verkauf).
func _sammel_teile(seltenheit: Enums.Rarity) -> Array[ItemInstance]:
	var behalten: Array = GameState.beute_filter()["werte"]
	var liste: Array[ItemInstance] = []
	for item in GameState.inventory:
		if item.rarity == seltenheit and Smith.zerlege_ertrag(item) > 0 \
				and item.gezielt_id == &"" and item.hebungen == 0 and not BeuteFilter.ist_besonders(item) \
				and not _traegt_behalten_wert(item, behalten):
			liste.append(item)
	return liste


## Trägt das Teil einen Wert aus der Behalten-Liste? (BeuteFilter.behaelt gilt nur bei
## eingeschaltetem Auto-Verkauf; die Sammelknöpfe schützen die Liste immer.)
static func _traegt_behalten_wert(item: ItemInstance, behalten: Array) -> bool:
	for wert in BeuteFilter.werte_von(item):
		if behalten.has(String(wert)):
			return true
	return false


## Stellt die Rückfrage zu `schluessel` und merkt den Zeitpunkt (Doppelklick-Schutz).
func _frage_stellen(schluessel: String) -> void:
	_fragt = schluessel
	_fragt_ms = Time.get_ticks_msec()
	_refresh()


## Ist die Rückfrage erst eben erschienen? Dann zählt ein weiterer Druck nicht.
func _frage_zu_frisch() -> bool:
	return Time.get_ticks_msec() - _fragt_ms < DOPPELKLICK_MS


func _baue_zerlegen() -> void:
	var e: Dictionary = Smith.SPLITTER_ERTRAG
	_links.add_child(Bildschirm.ueberschrift(Loc.pick("Zerlegen", "Dismantle")))
	_links.add_child(_hinweis(Loc.pick(
		"Ein Fund wird zu Affix-Splittern. Ertrag je Affix: gewöhnlich %d, magisch %d, selten %d, episch %d, legendär %d. Die Stufe der Splitter folgt dem Item-Level, bei nachgeschmiedeten Teilen dem Level davor. Graues, selbst Geschmiedetes und Gekauftes gibt keine Splitter.",
		"A find becomes affix shards. Yield per affix: common %d, magic %d, rare %d, epic %d, legendary %d. The shards' tier follows the item level, for upgraded items the level before the upgrade. Gray items and anything forged or bought yield no shards.")
		% [e[Enums.Rarity.COMMON], e[Enums.Rarity.MAGIC], e[Enums.Rarity.RARE], e[Enums.Rarity.EPIC],
		e[Enums.Rarity.LEGENDARY]]))

	# Sammelknöpfe: alle Teile einer Seltenheit auf einmal, nach einer Rückfrage.
	var sammel := HFlowContainer.new()
	sammel.add_theme_constant_override("h_separation", 8)
	sammel.add_theme_constant_override("v_separation", 6)
	_links.add_child(sammel)
	for seltenheit in SAMMEL_SELTENHEITEN:
		var teile := _sammel_teile(seltenheit)
		var summe := 0
		for teil in teile:
			summe += Smith.zerlege_ertrag(teil)
		var schluessel := "sammel:%d" % int(seltenheit)
		var knopf := Button.new()
		knopf.custom_minimum_size = Vector2(0, 36)
		var namen := Loc.pick("magischen Teile", "magic items") if seltenheit == Enums.Rarity.MAGIC \
			else Loc.pick("seltenen Teile", "rare items")
		if _fragt == schluessel:
			knopf.text = Loc.pick("Wirklich %d zerlegen für %d Splitter?", "Really dismantle %d for %d shards?") \
				% [teile.size(), summe]
		else:
			knopf.text = Loc.pick("Alle %s zerlegen (%d Teile, +%d Splitter)",
				"Dismantle all %s (%d items, +%d shards)") % [namen, teile.size(), summe]
		knopf.disabled = teile.is_empty()
		knopf.pressed.connect(func() -> void:
			if _fragt != schluessel:
				_frage_stellen(schluessel)
				return
			if _frage_zu_frisch():
				return
			_zerlegen_ausfuehren(teile))
		sammel.add_child(knopf)

	var liste := _zerlegbar()
	var ohne := GameState.inventory.size() - liste.size()
	if ohne > 0:
		_links.add_child(_hinweis(Loc.pick("%d Teile ohne Ertrag (Graues, Geschmiedetes, Gekauftes) stehen nicht in der Liste.",
			"%d items without yield (gray, forged, bought) are not listed.") % ohne))
	if liste.is_empty():
		_links.add_child(_hinweis(Loc.pick("Keine Teile in den Taschen, die Splitter geben.",
			"No items in the bags that yield shards.")))
		_links.add_child(_luecke())
	else:
		var scroll_liste := Bildschirm.scroll_liste(6)
		var scroll: ScrollContainer = scroll_liste[0]
		scroll.custom_minimum_size.y = 140
		_links.add_child(scroll)
		_studio.bauen_verzoegern = true
		for item in liste.slice(0, ZERLEGEN_ZEILEN):
			(scroll_liste[1] as VBoxContainer).add_child(_zerlege_zeile(item))
		_studio.bauen_verzoegern = false
		if liste.size() > ZERLEGEN_ZEILEN:
			(scroll_liste[1] as VBoxContainer).add_child(_hinweis(Loc.pick("+%d weitere (Sammelknöpfe oben)",
				"+%d more (collective buttons above)") % (liste.size() - ZERLEGEN_ZEILEN)))

	# Rechts: Vorrat je Stufe, Meldung der letzten Aktion, Karte des gewählten Teils.
	_baue_splitter_vorrat()
	if not _zerlege_text.is_empty():
		var meldung := _hinweis(_zerlege_text)
		meldung.add_theme_color_override("font_color", UiTheme.WERKSTOFF)
		meldung.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_UNTER)
		meldung.modulate = Color.WHITE
		_rechts.add_child(meldung)
	_karte_box = VBoxContainer.new()
	_rechts.add_child(_karte_box)
	if not liste.is_empty():
		_zeige_karte(liste[0])


## Eine Zeile der Liste: Icon, Name, Angaben und der Knopf „Zerlegen“. Ab Episch, bei
## besonderen Teilen (Boss-Affix, Regelbruch), gezieltem Affix und Nachgeschmiedetem
## erst der zweite Druck.
func _zerlege_zeile(item: ItemInstance) -> Control:
	var ertrag := Smith.zerlege_ertrag(item)
	var stufe := Smith.zerlege_stufe(item)
	var besonders := BeuteFilter.ist_besonders(item)
	var gezielt := item.gezielt_id != &""
	var gehoben := item.hebungen > 0
	var fragen := besonders or gezielt or gehoben or item.rarity >= Enums.Rarity.EPIC
	var schluessel := "teil:%d" % item.get_instance_id()
	var fach := PanelContainer.new()
	var zeile := HBoxContainer.new()
	zeile.add_theme_constant_override("separation", 8)
	fach.add_child(zeile)
	zeile.add_child(UiHolz.icon(GegenstandIcons.textur_item(_studio, item), ZERLEGE_ICON))
	var spalte := VBoxContainer.new()
	spalte.add_theme_constant_override("separation", 0)
	spalte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zeile.add_child(spalte)
	var name_label := Label.new()
	name_label.text = item.get_display_name()
	name_label.add_theme_color_override("font_color", LootGenerator.RARITY_COLORS[item.rarity])
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spalte.add_child(name_label)
	var teile: Array[String] = [Loc.pick("Lv %d", "Lv %d") % item.item_level,
		LootGenerator.rarity_name(item.rarity)]
	if besonders:
		teile.append(Loc.pick("besonderer Affix", "special affix"))
	if gezielt:
		teile.append(Loc.pick("gezielter Affix", "targeted affix"))
	if gehoben:
		teile.append(Loc.pick("nachgeschmiedet", "upgraded"))
	var marken := BeuteMarken.zeile(BeuteMarken.marken(item, GameState.eigene_helden()))
	if not marken.is_empty():
		teile.append(marken.strip_edges())
	var info := _hinweis("  ·  ".join(teile))
	info.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	spalte.add_child(info)
	var knopf := Button.new()
	knopf.custom_minimum_size = Vector2(150, 34)
	knopf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var stufen_name := MaterialLibrary.display_name(Smith.splitter_id(stufe))
	if _fragt == schluessel:
		knopf.text = Loc.pick("Wirklich? (+%d)", "Really? (+%d)") % ertrag
	else:
		knopf.text = Loc.pick("Zerlegen (+%d)", "Dismantle (+%d)") % ertrag
	knopf.tooltip_text = "+%d %s" % [ertrag, stufen_name]
	knopf.pressed.connect(func() -> void:
		if fragen and _fragt != schluessel:
			_frage_stellen(schluessel)
			return
		if fragen and _frage_zu_frisch():
			return
		_zerlegen_ausfuehren([item]))
	knopf.focus_entered.connect(func() -> void: _zeige_karte(item))
	knopf.mouse_entered.connect(func() -> void: _zeige_karte(item))
	zeile.add_child(knopf)
	return fach


## Zerlegt die Teile, speichert und zeigt, was herauskam.
func _zerlegen_ausfuehren(teile: Array) -> void:
	_fragt = ""
	var ergebnis := Smith.zerlegen(GameState, teile)
	if int(ergebnis["teile"]) <= 0:
		Sfx.play(&"fehler")
		_refresh()
		return
	GameState.save_game()
	Sfx.play(&"schmiede")
	var stufen: Dictionary = ergebnis["stufen"]
	var stufen_keys := stufen.keys()
	stufen_keys.sort()
	var nach_stufe: Array[String] = []
	for s in stufen_keys:
		nach_stufe.append("%d %s" % [int(stufen[s]), MaterialLibrary.display_name(Smith.splitter_id(int(s)))])
	_zerlege_text = Loc.pick("Zerlegt: %d Teile, +%d Splitter (%s).", "Dismantled: %d items, +%d shards (%s).") \
		% [int(ergebnis["teile"]), int(ergebnis["splitter"]), ", ".join(nach_stufe)]
	_refresh()
	_taschen_pruefen()


## Karte des Teils im rechten Feld (ersetzt die bisherige).
func _zeige_karte(item: ItemInstance) -> void:
	if _karte_box == null or not is_instance_valid(_karte_box) or not _karte_box.is_inside_tree():
		return
	for kind in _karte_box.get_children():
		kind.queue_free()
	_karte_box.add_child(ItemInfo.karte(item, null, false, _studio, true))


## Vorrat je Splitter-Stufe, eine Zeile (bricht um), mit der Level-Grenze je Stufe.
func _baue_splitter_vorrat() -> void:
	_rechts.add_child(_zwischentitel(Loc.pick("Splitter-Vorrat", "Shard stock")))
	var fluss := HFlowContainer.new()
	fluss.add_theme_constant_override("h_separation", 14)
	fluss.add_theme_constant_override("v_separation", 4)
	_rechts.add_child(fluss)
	for s in range(1, 6):
		var id := Smith.splitter_id(s)
		var anzahl := GameState.material_count(id)
		var label := Label.new()
		label.text = "%s  ×%d" % [MaterialLibrary.stufen_name(s), anzahl]
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		var grenze: int = MaterialLibrary.STUFE_MAX_LEVEL[s - 1]
		label.tooltip_text = "%s — %s" % [MaterialLibrary.display_name(id),
			Loc.pick("bis Level %s", "up to level %s") % (str(grenze) if grenze > 0 else "∞")]
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		if anzahl <= 0:
			label.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		fluss.add_child(label)
		UiHolz.icon_im_text(label, SPLITTER_ICON).texture = VorratIcons.material(_studio, id)
	_rechts.add_child(_hinweis(Loc.pick("Stufe nach Item-Level: Eisen bis Lv %d, Stahl bis %d, Mithril bis %d, Adamant bis %d, Stern darüber. Edlere Splitter ersetzen niedrigere.",
		"Tier by item level: iron up to Lv %d, steel up to %d, mithril up to %d, adamant up to %d, star above. Finer shards replace lower ones.")
		% [MaterialLibrary.STUFE_MAX_LEVEL[0], MaterialLibrary.STUFE_MAX_LEVEL[1],
		MaterialLibrary.STUFE_MAX_LEVEL[2], MaterialLibrary.STUFE_MAX_LEVEL[3]]))


# --- Affix setzen ---------------------------------------------------------------

func _baue_affix_setzen() -> void:
	_links.add_child(Bildschirm.ueberschrift(Loc.pick("Affix setzen", "Set affix")))
	_links.add_child(_hinweis(Loc.pick(
		"Setzt einen gewählten Affix anstelle eines vorhandenen. Höchstens ein gezielter Affix je Gegenstand, seine Güte wird neu gewürfelt. Boss-Affixe, Regelbrecher und Wandel-Affixe lassen sich weder ersetzen noch setzen. Kosten: Splitter ab der Stufe des Item-Levels und Gold.",
		"Sets a chosen affix in place of an existing one. At most one targeted affix per item, its quality is rolled anew. Boss affixes, rule breakers and transformation affixes can neither be replaced nor set. Cost: shards of the item level's tier or better, and gold.")))
	var kandidaten: Array[ItemInstance] = []
	for item in GameState.inventory:
		if Smith.ist_zielbar(item):
			kandidaten.append(item)
	if not kandidaten.has(_setzen_item):
		_setzen_item = kandidaten[0] if not kandidaten.is_empty() else null
		_setzen_stelle = -1
	_links.add_child(_zwischentitel(Loc.pick("Gegenstand", "Item")))
	if _setzen_item == null:
		_links.add_child(_hinweis(Loc.pick("Kein Gegenstand in den Taschen, der einen gezielten Affix bekommen kann (mit ersetzbarem Affix, ohne gezielten Affix).",
			"No item in the bags can take a targeted affix (needs a replaceable affix and no targeted affix yet).")))
		_links.add_child(_luecke())
		_baue_splitter_vorrat()
		return
	_links.add_child(_item_auswahl(kandidaten, _setzen_item, func(item: ItemInstance) -> void:
		_setzen_item = item
		_setzen_stelle = -1
		_ergebnis = null  # die Tafel zeigt wieder den gewählten Gegenstand
		_refresh()))

	# Welcher Affix weicht? Ein Knopf je Affix; Boss-Affixe und Regelbrecher sind gesperrt.
	_links.add_child(_zwischentitel(Loc.pick("Ersetzen", "Replace")))
	var stellen := Smith.ersetzbare_stellen(_setzen_item)
	if not stellen.has(_setzen_stelle):
		_setzen_stelle = stellen[0]
	for i in _setzen_item.affixes.size():
		var knopf := Button.new()
		knopf.text = ItemInfo.affix_zeile(_setzen_item, i)
		knopf.alignment = HORIZONTAL_ALIGNMENT_LEFT
		knopf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		knopf.custom_minimum_size = Vector2(0, 32)
		if Smith.ist_ersetzbar(_setzen_item.affixes[i]):
			UiTheme.als_aktiv(knopf, i == _setzen_stelle)
			var stelle := i
			knopf.pressed.connect(func() -> void:
				_setzen_stelle = stelle
				_ergebnis = null
				_refresh())
		else:
			knopf.text += Loc.pick("  (nicht ersetzbar)", "  (cannot be replaced)")
			knopf.disabled = true
		_links.add_child(knopf)

	# Kosten je Seltenheit des neuen Affixes und der Vorrat, der dafür zählt.
	var stufe := Smith.splitter_stufe(_setzen_item.item_level)
	var preise: Array[String] = []
	for r in [Enums.Rarity.COMMON, Enums.Rarity.MAGIC, Enums.Rarity.RARE, Enums.Rarity.EPIC,
			Enums.Rarity.LEGENDARY]:
		var probe := Affix.new()
		probe.rarity = r
		var kosten := Smith.setzen_kosten(_setzen_item, probe)
		preise.append("%s %d + %d G" % [LootGenerator.rarity_name(r), int(kosten["splitter"]), int(kosten["gold"])])
	_links.add_child(_hinweis(Loc.pick("Kosten je Seltenheit des neuen Affixes (Splitter + Gold): %s",
		"Cost by rarity of the new affix (shards + gold): %s") % "  ·  ".join(preise)))
	_links.add_child(_hinweis(Loc.pick("Vorrat: %d Splitter ab Stufe %s", "In stock: %d shards of tier %s or better")
		% [Smith.splitter_vorrat(GameState, stufe), MaterialLibrary.stufen_name(stufe)]))
	_links.add_child(_luecke())
	_wahl_knopf = Button.new()
	_wahl_knopf.text = Loc.pick("Affix wählen …", "Choose affix …")
	_wahl_knopf.custom_minimum_size = Vector2(0, 44)
	_wahl_knopf.pressed.connect(_affix_waehlen)
	_links.add_child(_wahl_knopf)

	_baue_splitter_vorrat()
	if _ergebnis == null:  # mit Ergebnis zeigt die Tafel darunter den Gegenstand
		_rechts.add_child(Bildschirm.ueberschrift(Loc.pick("Aktuell", "Current")))
		_rechts.add_child(ItemInfo.karte(_setzen_item, null, false, _studio, true))


## Öffnet das Auswahlfenster für die gewählte Stelle.
func _affix_waehlen() -> void:
	if _setzen_item == null or _setzen_stelle < 0:
		Sfx.play(&"fehler")
		return
	AffixWahlFenster.oeffnen(self, _setzen_item, _setzen_stelle, _affix_gesetzt, _fenster_zu)


## Das Fenster hat `affix` gesetzt: Ergebnis rechts zeigen.
func _affix_gesetzt(affix: Affix) -> void:
	var bezeichnung := ItemInstance.affix_name(affix)
	if affix.is_prefix:
		bezeichnung = ItemInstance.praefix_fuer(bezeichnung, _setzen_item.base)
	_ergebnis = _setzen_item
	_ergebnis_text = Loc.pick("Gesetzt: %s", "Set: %s") % bezeichnung


func _fenster_zu() -> void:
	_refresh()
	_fokus_nach_fenster.call_deferred()


## Nach dem Schließen des Fensters: der Fokus kehrt auf den Knopf zurück, der es
## geöffnet hat (oder, gibt es ihn nicht mehr, auf den ersten bedienbaren Knopf links).
func _fokus_nach_fenster() -> void:
	if not is_inside_tree():
		return
	# Der Fokus im schließenden Fenster zählt nicht (es wird gleich freigegeben).
	var besitzer := get_viewport().gui_get_focus_owner()
	var ahn: Node = besitzer
	while ahn != null:
		if ahn.is_queued_for_deletion():
			besitzer = null
			break
		ahn = ahn.get_parent()
	if besitzer != null:
		return
	if _wahl_knopf != null and is_instance_valid(_wahl_knopf) and not _wahl_knopf.disabled:
		_wahl_knopf.grab_focus()
		return
	for knoten in _links.find_children("*", "BaseButton", true, false):
		var knopf := knoten as BaseButton
		if not knopf.disabled and knopf.is_visible_in_tree() and not knopf.is_queued_for_deletion():
			knopf.grab_focus()
			return
	# Links ist nichts mehr bedienbar (das letzte Ziel wurde gesetzt): ein Reiter.
	for id in _tabs:
		var reiter: Button = _tabs[id]
		if not reiter.disabled and reiter.is_visible_in_tree() and not reiter.is_queued_for_deletion():
			reiter.grab_focus()
			return


## Auswahlliste, die nie breiter wird als ihre Spalte (sonst schiebt der längste
## Eintrag bei großer Oberfläche die Seite aus dem Bild); lange Texte enden mit „…“.
static func _auswahl_liste() -> OptionButton:
	var auswahl := OptionButton.new()
	auswahl.fit_to_longest_item = false
	auswahl.clip_text = true
	auswahl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return auswahl


## Auswahlliste von Items mit Icon vor jedem Eintrag und, bei angelegten, dem Namen
## des Helden; `bei_wahl(item)` wird nach der Wahl gerufen.
func _item_auswahl(kandidaten: Array[ItemInstance], gewaehlt: ItemInstance, bei_wahl: Callable) -> OptionButton:
	var auswahl := _auswahl_liste()
	auswahl.add_theme_constant_override("icon_max_width", REROLL_ICON)
	auswahl.texture_filter = UiHolz.ICON_FILTER
	auswahl.get_popup().add_theme_constant_override("icon_max_width", REROLL_ICON)
	var traeger := {}
	for eintrag: Array in Smith.getragenes(GameState):
		traeger[eintrag[1]] = (eintrag[0] as Combatant).display_name
	_studio.bauen_verzoegern = true
	for item in kandidaten:
		auswahl.add_icon_item(GegenstandIcons.textur_item(_studio, item),
			"%s (Lv %d, %s)%s" % [item.get_display_name(), item.item_level, ItemInfo.raritaet_name(item.rarity),
			" — " + String(traeger[item]) if traeger.has(item) else ""])
		auswahl.set_item_metadata(auswahl.item_count - 1, item)
		if item == gewaehlt:
			auswahl.select(auswahl.item_count - 1)
	_studio.bauen_verzoegern = false
	auswahl.item_selected.connect(func(index: int) -> void:
		bei_wahl.call(auswahl.get_item_metadata(index)))
	return auswahl


# --- Nachschmieden ---------------------------------------------------------------

func _baue_nachschmieden() -> void:
	var ziel := Smith.hebe_ziel(GameState)
	_links.add_child(Bildschirm.ueberschrift(Loc.pick("Nachschmieden", "Upgrade")))
	_links.add_child(_hinweis(Loc.pick(
		"Hebt einen Gegenstand auf das durchschnittliche Party-Level (jetzt %d). Basis, Seltenheit und Affixe samt Güte bleiben, die Werte wachsen mit dem Level. Je angefangene %d Level zählt eine Hebung. Jede weitere Hebung desselben Gegenstands kostet das %s-Fache. Zerlegt gibt er Splitter der Stufe vor der ersten Hebung.",
		"Raises an item to the average party level (now %d). Base, rarity and affixes with their quality stay, the values grow with the level. Every %d levels or part thereof count as one upgrade. Each further upgrade of the same item costs %s times as much. Dismantled, it yields shards of the tier before its first upgrade.")
		% [ziel, Smith.HEBEN_SPRUNG, Loc.zahl(Smith.HEBEN_FAKTOR, 1)]))
	var kandidaten: Array[ItemInstance] = []
	for item in Smith.eigene_teile(GameState):
		# Das eben gehobene Teil bleibt gewählt: Ein weiterer Druck trifft kein anderes.
		if item.item_level < ziel or (item == _heben_item and item == _ergebnis):
			kandidaten.append(item)
	if not kandidaten.has(_heben_item):
		_heben_item = kandidaten[0] if not kandidaten.is_empty() else null
	_links.add_child(_zwischentitel(Loc.pick("Gegenstand", "Item")))
	if _heben_item == null:
		_links.add_child(_hinweis(Loc.pick("Kein Gegenstand, angelegt oder in den Taschen, liegt unter Level %d.",
			"No item, equipped or in the bags, is below level %d.") % ziel))
		_links.add_child(_luecke())
		return
	_links.add_child(_item_auswahl(kandidaten, _heben_item, func(item: ItemInstance) -> void:
		_heben_item = item
		_ergebnis = null  # die Tafel zeigt wieder die Vorschau
		_refresh()))
	var item := _heben_item
	var hebbar := item.item_level < ziel
	var kosten := Smith.heben_kosten(item, ziel)
	var danach := Smith.gehoben(item, ziel) if hebbar else null
	var sprung: Array[String] = []
	if hebbar:
		sprung.append(Loc.pick("Sprung um %d Level: zählt %s", "Jump of %d levels: counts as %s")
			% [ziel - item.item_level, _hebungen_text(Smith.hebe_zahl(item, ziel))])
	if item.hebungen > 0:
		sprung.append(Loc.pick("bisher %s, zuerst Level %d", "so far %s, first level %d")
			% [_hebungen_text(item.hebungen), item.ursprungs_level()])
	if not sprung.is_empty():
		_links.add_child(_hinweis("  ·  ".join(sprung)))
	if hebbar:
		var preis := _hinweis(Loc.pick("Preis jetzt: %d G  ·  %s", "Price now: %d G  ·  %s")
			% [kosten["gold"], _vorrat_liste(kosten)])
		preis.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_TEXT)
		preis.modulate = Color.WHITE
		_links.add_child(preis)
	# Gleich unter dem Preis: Die Karte rechts ist hoch, unten läge der Knopf außer Sicht.
	_tat_knopf = _haupt_knopf(Loc.pick("Auf Level %d heben  —  %s", "Raise to level %d  —  %s") % [ziel, _kosten_text(kosten)]
		if hebbar else Loc.pick("Schon auf Level %d", "Already at level %d") % item.item_level)
	_tat_knopf.disabled = Smith.heben_pruefen(GameState, item) != &""
	_tat_knopf.pressed.connect(_nachschmieden)
	_links.add_child(_tat_knopf)
	if danach != null:
		_links.add_child(_hinweis(Loc.pick("Die nächste Hebung danach: %s (auf Level %d, steigt mit dem Level)",
			"The next upgrade after that: %s (to level %d, grows with the level)")
			% [_kosten_text(Smith.heben_kosten(danach, ziel + 1)), ziel + 1]))
	_links.add_child(_luecke())

	if _ergebnis != null or danach == null:
		return
	_rechts.add_child(Bildschirm.ueberschrift(Loc.pick("Level %d » %d", "Level %d » %d") % [item.item_level, ziel]))
	var aenderungen := VBoxContainer.new()
	aenderungen.add_theme_constant_override("separation", 0)
	_rechts.add_child(aenderungen)
	for zeile in _hebe_zeilen(item, danach):
		var label := _hinweis(zeile)
		label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_TEXT)
		label.modulate = Color.WHITE
		aenderungen.add_child(label)
	_rechts.add_child(ItemInfo.karte(danach, null, false, _studio, true))


static func _hebungen_text(anzahl: int) -> String:
	if anzahl == 1:
		return Loc.pick("1 Hebung", "1 upgrade")
	return Loc.pick("%d Hebungen", "%d upgrades") % anzahl


## Was die Hebung ändert, je Zeile vorher » nachher: die Werte des Teils, dann jeder
## Affix, dessen Wert mit dem Level wächst.
static func _hebe_zeilen(vorher: ItemInstance, nachher: ItemInstance) -> Array[String]:
	var zeilen: Array[String] = []
	var neu := {}
	for w in ItemInfo.werte(nachher):
		neu[w[0]] = int(w[2])
	for w in ItemInfo.werte(vorher):
		var wert := int(neu.get(w[0], 0))
		if wert != int(w[2]):
			zeilen.append("%s: %d » %d" % [w[1], int(w[2]), wert])
	for i in mini(vorher.affixes.size(), nachher.affixes.size()):
		var alt_text := ItemInfo.affix_text(vorher, i)
		var neu_text := ItemInfo.affix_text(nachher, i)
		if alt_text != neu_text:
			zeilen.append("%s » %s" % [alt_text, neu_text])
	return zeilen


func _nachschmieden() -> void:
	var item := _heben_item
	if Smith.heben(GameState, item) != &"":
		Sfx.play(&"fehler")
		return
	GameState.save_game()
	Sfx.play(&"schmiede")
	_ergebnis = item
	_ergebnis_text = Loc.pick("Gehoben auf Level %d", "Raised to level %d") % item.item_level
	_fokus_auf_tat.call_deferred()
	_refresh()


## Nach der Tat bleibt der Fokus auf dem Hauptknopf, auch wenn er jetzt gesperrt ist.
func _fokus_auf_tat() -> void:
	UiTheme.fokus_auf(_tat_knopf)


## Hauptknopf eines Reiters; lange Texte brechen um. Auch gesperrt nimmt er den Fokus
## an: Sonst käme er bei großer Oberfläche per Tastatur nie samt Preis ins Bild.
static func _haupt_knopf(text: String) -> Button:
	var knopf := Button.new()
	knopf.text = text
	knopf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	knopf.custom_minimum_size = Vector2(0, 44)
	knopf.set_meta(&"fokus_trotz_gesperrt", true)
	return knopf


# --- Prägen ----------------------------------------------------------------------

func _baue_praegen() -> void:
	_links.add_child(Bildschirm.ueberschrift(Loc.pick("Prägen", "Imprint")))
	_links.add_child(_hinweis(Loc.pick(
		"Eine Boss-Essenz setzt einen der Boss-Affixe ihres Bosses auf einen Gegenstand. Höchstens ein Boss-Affix je Gegenstand, ein vorhandener wird ersetzt. Die Güte wird gewürfelt.",
		"A boss essence puts one of its boss's affixes on an item. At most one boss affix per item, an existing one is replaced. The quality is rolled.")))
	_links.add_child(_zwischentitel(Loc.pick("Essenz", "Essence")))
	var bosse: Array[StringName] = []
	for id in GrosseBosse.REIHE:
		if GameState.essenzen_verdient(id) > 0:
			bosse.append(id)
	if bosse.is_empty():
		_links.add_child(_hinweis(Loc.pick("Noch keine Boss-Essenz. Der erste Sieg über einen großen Boss gibt eine, sein Echo später bis zu %d weitere.",
			"No boss essence yet. The first victory over a great boss yields one, its echo up to %d more later.") % GrosseBosse.ESSENZ_ECHO_SIEGE.size()))
		_links.add_child(_luecke())
		return
	if not bosse.has(_praege_boss):
		_praege_boss = bosse[0]
		for id in bosse:
			if GameState.essenzen_frei(id) > 0:
				_praege_boss = id
				break
	var essenzen := _auswahl_liste()
	for id in bosse:
		var frei := GameState.essenzen_frei(id)
		essenzen.add_item("%s ×%d" % [GrosseBosse.essenz_name(id), frei])
		essenzen.set_item_metadata(essenzen.item_count - 1, id)
		essenzen.set_item_disabled(essenzen.item_count - 1, frei <= 0)
		if id == _praege_boss:
			essenzen.select(essenzen.item_count - 1)
	essenzen.item_selected.connect(func(index: int) -> void:
		_praege_waehlen(essenzen.get_item_metadata(index), &"", _praege_item))
	_links.add_child(essenzen)

	# Die Boss-Affixe dieser Essenz.
	var affixe := Smith.praege_affixe(_praege_boss)
	var affix: Affix = affixe[0]
	for moeglich in affixe:
		if moeglich.id == _praege_affix:
			affix = moeglich
	_praege_affix = affix.id
	var kandidaten: Array[ItemInstance] = []
	for item in Smith.eigene_teile(GameState):
		if Smith.praege_passt(item, affix) == &"":
			kandidaten.append(item)
	if not kandidaten.has(_praege_item):
		_praege_item = kandidaten[0] if not kandidaten.is_empty() else null
	_links.add_child(_zwischentitel(Loc.pick("Boss-Affix", "Boss affix")))
	var level := _praege_item.item_level if _praege_item != null else GameState.average_party_level()
	for moeglich in affixe:
		var knopf := Button.new()
		knopf.text = _praege_affix_text(moeglich, level)
		knopf.alignment = HORIZONTAL_ALIGNMENT_LEFT
		knopf.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		knopf.custom_minimum_size = Vector2(0, 32)
		UiTheme.als_aktiv(knopf, moeglich.id == _praege_affix)
		var gewaehlt := moeglich.id
		knopf.pressed.connect(func() -> void: _praege_waehlen(_praege_boss, gewaehlt, _praege_item))
		_links.add_child(knopf)

	_links.add_child(_zwischentitel(Loc.pick("Gegenstand", "Item")))
	if _praege_item == null:
		_links.add_child(_hinweis(Loc.pick("Kein Gegenstand, angelegt oder in den Taschen, kann diesen Affix tragen.",
			"No item, equipped or in the bags, can carry this affix.")))
		_links.add_child(_luecke())
		return
	_links.add_child(_item_auswahl(kandidaten, _praege_item, func(item: ItemInstance) -> void:
		_praege_waehlen(_praege_boss, _praege_affix, item)))
	var item := _praege_item
	var stelle := Smith.boss_affix_stelle(item)
	if stelle >= 0:
		var ersetzt := _hinweis(Loc.pick("Wird ersetzt: %s", "Will be replaced: %s") % ItemInfo.affix_zeile(item, stelle))
		ersetzt.add_theme_color_override("font_color", UiTheme.ACHTUNG)
		ersetzt.modulate = Color.WHITE
		_links.add_child(ersetzt)
	var grund := Smith.praege_pruefen(GameState, item, _praege_boss, affix)
	var preis := "1 %s, %s" % [GrosseBosse.essenz_name(_praege_boss), _kosten_text(Smith.praege_kosten(item, _praege_boss))]
	var schluessel := "praegen:%s:%s:%d" % [_praege_boss, _praege_affix, item.get_instance_id()]
	var text := Loc.pick("Prägen  —  %s", "Imprint  —  %s") % preis
	if grund == Smith.GRUND_ESSENZ:
		text = Loc.pick("Keine %s mehr", "No %s left") % GrosseBosse.essenz_name(_praege_boss)
	elif _fragt == schluessel:
		text = Loc.pick("Wirklich prägen? %s", "Really imprint? %s") % preis
		if stelle >= 0:
			text = Loc.pick("Wirklich? Der vorhandene Boss-Affix geht verloren. %s",
				"Really? The existing boss affix is lost. %s") % preis
	_tat_knopf = _haupt_knopf(text)
	_tat_knopf.disabled = grund != &""
	_tat_knopf.pressed.connect(func() -> void:
		if _fragt != schluessel:
			_frage_stellen(schluessel)
		elif not _frage_zu_frisch():
			_praegen(item, affix))
	_links.add_child(_tat_knopf)
	_links.add_child(_luecke())

	if _ergebnis == null:  # mit Ergebnis zeigt die Tafel darunter den Gegenstand
		_rechts.add_child(Bildschirm.ueberschrift(Loc.pick("Aktuell", "Current")))
		_rechts.add_child(ItemInfo.karte(item, null, false, _studio, true))


## Andere Essenz, anderer Affix oder anderes Teil: Rückfrage und Ergebnis verfallen.
func _praege_waehlen(boss: StringName, affix_id: StringName, item: ItemInstance) -> void:
	_praege_boss = boss
	_praege_affix = affix_id
	_praege_item = item
	_fragt = ""
	_ergebnis = null
	_refresh()


## „wirft 6 % des erlittenen Schadens … zurück [6–10 %]“: Wirkung und mögliche Spanne
## auf einem Teil dieses Levels, dahinter die Plätze, falls es nicht alle sind.
static func _praege_affix_text(affix: Affix, level: int) -> String:
	var probe := ItemLibrary.make_item(&"ring", level)
	probe.affixes.append(affix)
	probe.affix_rolls.append(1.0)
	var text := ItemInfo.affix_text(probe, 0).trim_prefix(BossBeute.herkunft_text(probe, 0) + ": ")
	# affix_rolle liefert „[a–b] · Güte“: die Güte gibt es erst nach dem Wurf.
	text += " " + ItemInfo.affix_rolle(probe, 0).split("·")[0].strip_edges()
	if affix.allowed_slots.is_empty():
		return text
	var plaetze: Array[String] = []
	for platz in affix.allowed_slots:
		if not plaetze.has(ItemInfo.slot_name(platz)):
			plaetze.append(ItemInfo.slot_name(platz))
	return "%s  (%s)" % [text, Loc.pick("nur %s", "only %s") % ", ".join(plaetze)]


func _praegen(item: ItemInstance, affix: Affix) -> void:
	_fragt = ""
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	if Smith.praegen(GameState, item, _praege_boss, affix, rng) != &"":
		Sfx.play(&"fehler")
		_refresh()
		return
	GameState.save_game()
	Sfx.play(&"schmiede")
	_ergebnis = item
	_ergebnis_text = Loc.pick("Geprägt: %s", "Imprinted: %s") % GrosseBosse.essenz_name(_praege_boss)
	_fokus_auf_tat.call_deferred()
	_refresh()


static func _luecke() -> Control:
	var luecke := Control.new()
	luecke.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return luecke


# --- Helfer --------------------------------------------------------------------

## Höchste Werkstoff-Stufe, für die das Material der Kategorie reicht.
func _beste_stufe_mit_material() -> int:
	var beste := 1
	for s in range(1, 6):
		if _material_reicht(Smith.kosten(_kategorie, s, 1)):
			beste = s
	return beste


static func _material_reicht(kosten: Dictionary) -> bool:
	var mats: Dictionary = kosten.get("materials", {})
	for id in mats:
		if GameState.material_count(id) < mats[id]:
			return false
	return true


## „Braucht: 3 Mithrilerz (hast 5) · 1 Wyvernleder (hast 0)“
static func _vorrat_text(kosten: Dictionary) -> String:
	return Loc.pick("Braucht: ", "Needs: ") + _vorrat_liste(kosten)


static func _vorrat_liste(kosten: Dictionary) -> String:
	var teile: Array[String] = []
	var mats: Dictionary = kosten.get("materials", {})
	for id in mats:
		teile.append(Loc.pick("%d %s (hast %d)", "%d %s (have %d)") % [mats[id],
			MaterialLibrary.display_name(id), GameState.material_count(id)])
	return "  ·  ".join(teile)


static func _kosten_text(cost: Dictionary) -> String:
	var parts: Array[String] = ["%d G" % cost.get("gold", 0)]
	var mats: Dictionary = cost.get("materials", {})
	for id in mats:
		parts.append("%d %s" % [mats[id], MaterialLibrary.display_name(id)])
	return ", ".join(parts)


static func _hinweis(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 12)
	label.modulate = UiTheme.HALB
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func _zwischentitel(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 15)
	return label
