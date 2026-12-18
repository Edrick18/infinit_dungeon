extends Control
## Kartenlager: gesammelte Dungeon-Karten ansehen, betreten, löschen,
## Lager gegen Gold erweitern. Der Einstiegspunkt in jeden Dungeon-Run.
## Favoriten (★) stehen oben und sind vor dem Löschen geschützt; das Archiv
## bewahrt besondere Farm-Karten (Boss, Gegner, Affixe) außerhalb des Lagers auf.
## Ganz oben steht immer der Streifzug: keine gespeicherte Karte, sondern bei
## jedem Betreten eine neue Zufallskarte auf dem Party-Durchschnitt — so kann
## man sich mit leerem Lager nie aussperren.

const MAIN_SCENE := "res://scenes/main.tscn"
const DUNGEON_SCENE := "res://scenes/dungeon/dungeon_scene.tscn"
## Kartenkachel im Raster und Breite des Detailfelds daneben.
const KACHEL := Vector2(116, 122)
const KACHEL_BILD := 82
const DETAIL_BREITE := 452.0

var _gold_label: Label
var _capacity_label: Label
var _expand_button: Button
var _card_list: HFlowContainer  ## Kartenkacheln (Meta &"karte")
## Detailfeld der gewählten Karte: Angaben (scrollt notfalls) und Knöpfe.
var _detail: PanelContainer
var _detail_info: VBoxContainer
var _detail_knoepfe: VBoxContainer
var _gewaehlt: DungeonCard = null
var _gewaehlt_index := 0
## Karte, für die „Löschen“ schon einmal gedrückt wurde (zweiter Klick löscht),
## und ihr Knopf (wird zurückgesetzt, wenn eine andere Karte fragt).
var _loeschen_karte: DungeonCard = null
var _loeschen_knopf: Button = null
var _ansicht := &"lager"  ## &"lager" oder &"archiv"
var _tab_lager: Button
var _tab_archiv: Button
var _studio: PortraitStudio  ## rendert die Biom-Miniaturen der Karten
## Streifzug-Zeile (über der Liste, nur in der Lager-Ansicht).
var _streifzug_box: VBoxContainer
## „Alle löschen“: erster Klick fragt nur nach (wie das Einzel-Löschen).
var _alle_loeschen: Button
var _alle_loeschen_gefragt := false


func _ready() -> void:
	theme = UiTheme.get_theme()
	_studio = PortraitStudio.new()
	add_child(_studio)
	Music.play(&"menu")
	_build_layout()
	_refresh()
	# Start auf der gezeigten Karte; ohne Karten auf dem ersten Knopf.
	if _kacheln().is_empty():
		UiTheme.focus_first_button(self)
	else:
		_kacheln()[0].grab_focus.call_deferred()


## ab_ebene: 0 = Ebene 1, sonst der gesicherte Fortschritt der Karte. Ein
## laufender Dungeon kann hier nicht verloren gehen: In der Stadt gibt es
## keinen (verlassen ist verlassen), das Portal führte sonst in ihn zurück.
func _on_enter(card: DungeonCard, ab_ebene := 0) -> void:
	if Net.is_guest():
		# Co-op-Gast: eigene Karten sind waehrend der Session gesperrt.
		Sfx.play(&"fehler")
		return
	GameState.start_run(card, ab_ebene)
	Blende.zu(DUNGEON_SCENE, Blende.Art.ORT)


## Streifzug: würfelt erst beim Betreten — jede Runde eine neue Karte.
func _on_streifzug() -> void:
	if Net.is_guest():
		Sfx.play(&"fehler")
		return
	GameState.start_run(CardFactory.make_streifzug_card(GameState.average_party_level()))
	Blende.zu(DUNGEON_SCENE, Blende.Art.ORT)


func _streifzug_fokus() -> void:
	# Nach _refresh hängt die alte Zeile noch (queue_free) — die neue nehmen.
	for zeile in _streifzug_box.get_children():
		if zeile.is_queued_for_deletion():
			continue
		var knopf := UiTheme._find_first_button(zeile)
		if knopf != null:
			knopf.grab_focus.call_deferred()
		return


## Alle Lagerkarten außer Favoriten löschen — erst der zweite Klick löscht.
## Das Archiv bleibt unberührt.
func _on_alle_loeschen() -> void:
	if not _alle_loeschen_gefragt:
		_loeschen_zuruecksetzen()
		_alle_loeschen_gefragt = true
		_alle_loeschen.text = Loc.pick("Wirklich %s löschen?", "Really delete %s?") \
			% Loc.anzahl(_loeschbare_karten(), "Karte", "Karten", "map", "maps")
		return
	_alle_loeschen_gefragt = false
	GameState.delete_all_cards()
	GameState.save_game()
	Sfx.play(&"bestaetigen")
	_refresh()
	# Der Knopf ist jetzt gesperrt: Fokus auf den Streifzug.
	_streifzug_fokus()


func _loeschbare_karten() -> int:
	var anzahl := 0
	for card in GameState.cards:
		if not card.favorit:
			anzahl += 1
	return anzahl


func _alle_loeschen_zuruecksetzen() -> void:
	_alle_loeschen_gefragt = false
	if _alle_loeschen != null:
		_alle_loeschen.text = Loc.pick("Alle löschen", "Delete all")


## Endgültig — erst der zweite Klick löscht. Der erste ändert nur den
## Knopftext (kein Neuaufbau: der Tastatur-Fokus bleibt auf dem Knopf).
func _on_delete(card: DungeonCard, knopf: Button) -> void:
	if _loeschen_karte != card:
		_loeschen_zuruecksetzen()
		_alle_loeschen_zuruecksetzen()
		_loeschen_karte = card
		_loeschen_knopf = knopf
		knopf.text = Loc.pick("Wirklich löschen?", "Really delete?")
		return
	_loeschen_karte = null
	_loeschen_knopf = null
	var zeile := 0
	for i in _card_list.get_child_count():
		if _card_list.get_child(i).get_meta(&"karte", null) == card:
			zeile = i
	GameState.delete_card(card)
	GameState.save_game()
	Sfx.play(&"bestaetigen")
	_refresh()
	_fokus_auf_zeile(zeile)


func _loeschen_zuruecksetzen() -> void:
	if _loeschen_knopf != null and is_instance_valid(_loeschen_knopf):
		_loeschen_knopf.text = Loc.pick("Löschen", "Delete")
	_loeschen_karte = null
	_loeschen_knopf = null


## Die Kacheln der Liste (ohne die gerade entfernten).
func _kacheln() -> Array[Button]:
	var kacheln: Array[Button] = []
	for kind in _card_list.get_children():
		if not kind.is_queued_for_deletion() and kind.has_meta(&"karte"):
			kacheln.append(kind)
	return kacheln


## Nach dem Löschen: Fokus auf die Karte, die jetzt an derselben Stelle steht.
func _fokus_auf_zeile(index: int) -> void:
	var kacheln := _kacheln()
	if kacheln.is_empty():
		_streifzug_fokus()
		return
	var kachel := kacheln[clampi(index, 0, kacheln.size() - 1)]
	_waehlen(kachel.get_meta(&"karte"))
	kachel.grab_focus.call_deferred()


func _on_expand() -> void:
	if GameState.expand_storage():
		Sfx.play(&"bestaetigen")
		_refresh()


func _build_layout() -> void:
	var b := Bildschirm.bauen(self, Loc.pick("Kartenlager", "Map storage"), &"lager",
		func() -> void: Blende.zu(MAIN_SCENE, Blende.Art.MENUE), Loc.pick("Stadt", "Town"))
	_gold_label = b.info("")
	_capacity_label = b.info("", UiTheme.TEXT)
	_expand_button = Button.new()
	_expand_button.pressed.connect(_on_expand)
	b.kopf_info.add_child(_expand_button)
	b.setze_untertitel(Loc.pick("Nach jedem Abschluss gibt es eine neue Karte auf Stufe −2 bis +5. Karten sind wiederholbar — gleiche Karte, gleiches Layout, gleiche Elite-Typen.",
		"Every completion grants a new map at tier −2 to +5. Maps are repeatable — same map, same layout, same elite types."))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	_tab_lager = Button.new()
	_tab_lager.pressed.connect(func() -> void:
		_ansicht = &"lager"
		_refresh())
	tabs.add_child(_tab_lager)
	_tab_archiv = Button.new()
	_tab_archiv.tooltip_text = Loc.pick("Besondere Karten aufbewahren, ohne Lagerplatz zu belegen — betreten geht auch von hier.",
		"Keep special maps without using storage slots — you can enter them from here too.")
	_tab_archiv.pressed.connect(func() -> void:
		_ansicht = &"archiv"
		_refresh())
	tabs.add_child(_tab_archiv)
	var luecke := Control.new()
	luecke.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(luecke)
	_alle_loeschen = Button.new()
	UiTheme.gefahr(_alle_loeschen)
	_alle_loeschen.tooltip_text = Loc.pick("Löscht alle Karten im Lager außer Favoriten (★). Das Archiv bleibt.",
		"Deletes every map in storage except favorites (★). The archive stays.")
	_alle_loeschen.pressed.connect(_on_alle_loeschen)
	tabs.add_child(_alle_loeschen)
	var spalten := HBoxContainer.new()
	spalten.add_theme_constant_override("separation", 12)
	spalten.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.inhalt.add_child(spalten)
	var links := VBoxContainer.new()
	links.add_theme_constant_override("separation", 8)
	links.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spalten.add_child(links)
	links.add_child(tabs)  # links: das Detailfeld bekommt die volle Höhe
	_streifzug_box = VBoxContainer.new()
	links.add_child(_streifzug_box)
	var scroll := ScrollContainer.new()
	Bildschirm.kanten(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	links.add_child(scroll)
	# Rand für den Fokusring der äußeren Kacheln (Scroll-Liste schneidet ab).
	var rand := MarginContainer.new()
	rand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for seite in ["left", "right", "top", "bottom"]:
		rand.add_theme_constant_override("margin_" + seite, 5)
	scroll.add_child(rand)
	_card_list = HFlowContainer.new()
	_card_list.add_theme_constant_override("h_separation", 10)
	_card_list.add_theme_constant_override("v_separation", 10)
	rand.add_child(_card_list)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_detail = Bildschirm.tafel(box, 14)
	_detail.custom_minimum_size = Vector2(DETAIL_BREITE, 0)
	spalten.add_child(_detail)
	var angaben := Bildschirm.TastenScroll.new()
	angaben.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(angaben)
	_detail_info = VBoxContainer.new()
	_detail_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_info.add_theme_constant_override("separation", 4)
	angaben.add_child(_detail_info)
	_detail_knoepfe = VBoxContainer.new()
	_detail_knoepfe.add_theme_constant_override("separation", 6)
	box.add_child(_detail_knoepfe)


func _refresh() -> void:
	UiTheme.fokus_retten(self)  # Rückfragen/Neuaufbau: Fokus bleibt an seinem Platz
	_gold_label.text = "Gold: %d" % GameState.gold
	_capacity_label.text = Loc.pick("Karten: %d/%d", "Maps: %d/%d") % [GameState.cards.size(), GameState.card_capacity]
	_expand_button.text = Loc.pick("Lager erweitern +5 (%s G)", "Expand storage +5 (%s G)") % Loc.ganzzahl(GameState.storage_expansion_cost())
	_expand_button.disabled = not GameState.can_expand_storage()

	_tab_lager.text = Loc.pick("Lager (%d/%d)", "Storage (%d/%d)") % [GameState.cards.size(), GameState.card_capacity]
	_tab_archiv.text = Loc.pick("Archiv (%d/%d)", "Archive (%d/%d)") % [GameState.card_archive.size(), GameState.ARCHIV_PLAETZE]
	UiTheme.als_aktiv(_tab_lager, _ansicht == &"lager")
	UiTheme.als_aktiv(_tab_archiv, _ansicht == &"archiv")

	_loeschen_karte = null
	_loeschen_knopf = null
	_alle_loeschen_zuruecksetzen()
	_alle_loeschen.visible = _ansicht == &"lager"
	_alle_loeschen.disabled = _loeschbare_karten() == 0
	for child in _streifzug_box.get_children():
		child.queue_free()
	_streifzug_box.visible = _ansicht == &"lager"
	if _ansicht == &"lager":
		_streifzug_box.add_child(_make_streifzug_row())
	for child in _card_list.get_children():
		_card_list.remove_child(child)
		child.queue_free()
	var liste: Array[DungeonCard] = GameState.cards if _ansicht == &"lager" else GameState.card_archive
	if liste.is_empty():
		var empty := Label.new()
		empty.text = Loc.pick("Keine Karten im Lager — schließe Dungeons ab, um neue zu erhalten.", "No maps in storage — complete dungeons to earn new ones.") if _ansicht == &"lager" \
			else Loc.pick("Das Archiv ist leer — „Archivieren“ legt eine Karte hier ab.", "The archive is empty — \"Archive\" puts a map here.")
		empty.modulate = UiTheme.BLASS
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(520, 0)
		_card_list.add_child(empty)
	# Favoriten zuerst, sonst die gewohnte Reihenfolge.
	var sortiert: Array[DungeonCard] = []
	for card in liste:
		if card.favorit:
			sortiert.append(card)
	for card in liste:
		if not card.favorit:
			sortiert.append(card)
	for card in sortiert:
		_card_list.add_child(_kachel(card))
	# Die gewählte Karte bleibt gewählt; ist sie weg, rückt die nächste nach.
	if not sortiert.has(_gewaehlt):
		_gewaehlt = null if sortiert.is_empty() else sortiert[clampi(_gewaehlt_index, 0, sortiert.size() - 1)]
	_gewaehlt_index = maxi(sortiert.find(_gewaehlt), 0)
	_kacheln_markieren()
	_detail_aufbauen()


## Feste Streifzug-Zeile: kein Stern, keine Notiz, nicht archivier- oder
## löschbar — nur Betreten. Stufe = aktueller Party-Durchschnitt.
func _make_streifzug_row() -> Control:
	var panel := PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var name_label := Label.new()
	name_label.text = Loc.pick("Streifzug  —  Stufe %d (Party-Durchschnitt), Ort zufällig",
		"Foray  —  tier %d (party average), random location") % GameState.average_party_level()
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_label)
	var detail := Label.new()
	detail.text = Loc.pick("Jedes Betreten würfelt eine neue Karte. Belegt keinen Lagerplatz, kann nicht gelöscht werden.",
		"Every entry rolls a new map. Uses no storage slot, can't be deleted.")
	detail.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	detail.modulate = UiTheme.BLASS
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(detail)
	var enter := Button.new()
	enter.text = Loc.pick("Betreten", "Enter")
	enter.pressed.connect(_on_streifzug)
	row.add_child(enter)
	return panel


## Kachel: Ort als Bild, Stufe darunter, Rand in der Kartenfarbe. Fokus oder
## Klick zeigt die Karte im Detailfeld; E (bzw. Klick) springt auf „Betreten“.
func _kachel(card: DungeonCard) -> Button:
	var kachel := Button.new()
	kachel.set_meta(&"karte", card)
	kachel.custom_minimum_size = KACHEL
	kachel.icon = VorratIcons.biom(_studio, card.biome)
	kachel.expand_icon = true
	kachel.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kachel.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	kachel.add_theme_constant_override("icon_max_width", KACHEL_BILD)
	kachel.text = ("★ " if card.favorit else "") + Loc.pick("Stufe %d", "Tier %d") % card.tier
	var farbe: Color = LootGenerator.RARITY_COLORS[card.card_rarity]
	for zustand in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		kachel.add_theme_color_override(zustand, farbe)
	var rahmen := Panel.new()
	var stil := StyleBoxFlat.new()
	stil.draw_center = false
	stil.border_color = Color(farbe, 0.85)
	stil.set_border_width_all(2)
	stil.set_corner_radius_all(4)
	rahmen.add_theme_stylebox_override("panel", stil)
	rahmen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rahmen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 4)
	kachel.add_child(rahmen)
	if card.legendary:
		kachel.add_child(_marke("LEGACY", LootGenerator.RARITY_COLORS[Enums.Rarity.LEGENDARY],
			Control.PRESET_TOP_LEFT))
	if not card.notiz.is_empty():
		kachel.add_child(_marke("✎", UiTheme.GOLD, Control.PRESET_TOP_RIGHT))
	kachel.focus_entered.connect(func() -> void: _waehlen(card))
	kachel.pressed.connect(func() -> void:
		_waehlen(card)
		var betreten := UiTheme._find_first_button(_detail_knoepfe)
		if betreten != null:
			betreten.grab_focus.call_deferred())
	return kachel


func _marke(text: String, farbe: Color, ecke: Control.LayoutPreset) -> Label:
	var marke := Label.new()
	marke.text = text
	marke.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	marke.add_theme_color_override("font_color", farbe)
	marke.add_theme_color_override("font_outline_color", UiTheme.KERBE)
	marke.add_theme_constant_override("outline_size", 4)
	marke.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marke.set_anchors_and_offsets_preset(ecke, Control.PRESET_MODE_MINSIZE, 8)
	if ecke == Control.PRESET_TOP_RIGHT:
		marke.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	return marke


func _waehlen(card: DungeonCard) -> void:
	if card == _gewaehlt:
		return
	_loeschen_zuruecksetzen()
	_gewaehlt = card
	for i in _kacheln().size():
		if _kacheln()[i].get_meta(&"karte") == card:
			_gewaehlt_index = i
	_kacheln_markieren()
	_detail_aufbauen()


## Die gezeigte Karte trägt den Gold-Knopf (auch während der Fokus rechts steht).
func _kacheln_markieren() -> void:
	for kachel in _kacheln():
		if kachel.get_meta(&"karte") == _gewaehlt:
			kachel.add_theme_stylebox_override("normal", UiHolz.box("knopf_aktiv"))
		else:
			kachel.remove_theme_stylebox_override("normal")


func _zeile(text: String, farbe: Color, groesse := UiTheme.SCHRIFT_NEBEN) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", groesse)
	label.add_theme_color_override("font_color", farbe)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_info.add_child(label)
	return label


func _reihe(abstand := 4) -> HFlowContainer:
	var reihe := HFlowContainer.new()
	reihe.add_theme_constant_override("h_separation", abstand)
	reihe.add_theme_constant_override("v_separation", abstand)
	return reihe


func _figur_bild(archetyp: EnemyArchetype, boss: bool, groesse: int) -> TextureRect:
	var id := archetyp.id
	var bild := UiHolz.icon(_studio.textur("arch:%s|karte|%s" % [id, boss],
		func() -> Node3D: return FigurenBau.fuer_archetyp(id, {"boss": boss})), groesse)
	bild.tooltip_text = archetyp.display_name
	bild.mouse_filter = Control.MOUSE_FILTER_PASS
	return bild


func _detail_aufbauen() -> void:
	for kinder in [_detail_info.get_children(), _detail_knoepfe.get_children()]:
		for kind in kinder:
			kind.get_parent().remove_child(kind)
			kind.queue_free()
	var card := _gewaehlt
	_detail.visible = card != null
	if card == null:
		return
	var seltenheits_farbe: Color = LootGenerator.RARITY_COLORS[card.card_rarity]

	# Kopf: Ort groß, daneben Name, Stufe und die Karten-Eigenschaften.
	var kopf := HBoxContainer.new()
	kopf.add_theme_constant_override("separation", 10)
	_detail_info.add_child(kopf)
	kopf.add_child(UiHolz.icon(VorratIcons.biom(_studio, card.biome), 72))
	var titel := VBoxContainer.new()
	titel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titel.add_theme_constant_override("separation", 2)
	kopf.add_child(titel)
	var name_label := Label.new()
	# Kopf wie in der Belohnungswahl: „[LEGACY] [Episch] Name“ (CardFactory.karten_kopf).
	name_label.text = CardFactory.karten_kopf(card)
	name_label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_KOPF)
	name_label.add_theme_color_override("font_color", seltenheits_farbe)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if card.card_rarity != Enums.Rarity.COMMON:
		name_label.tooltip_text = Loc.pick(
			"%s-Karte: Gegner +%s, Beute ×%s, XP ×%s, bessere Truhen",
			"%s map: enemies +%s, loot ×%s, XP ×%s, better chests") % [
			LootGenerator.rarity_name(card.card_rarity),
			Loc.anzahl(card.rarity_level_bonus(), "Stufe", "Stufen", "tier", "tiers"),
			Loc.zahl(card.rarity_loot_mult(), 2), Loc.zahl(card.rarity_xp_mult(), 2)]
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	titel.add_child(name_label)
	var ort := Label.new()
	ort.text = Loc.pick("Stufe %d  ·  %s", "Tier %d  ·  %s") % [card.tier, CardFactory.biome_name(card.biome)]
	ort.modulate = UiTheme.HALB
	titel.add_child(ort)
	# Karten-Affixe: das Risiko/Belohnungs-Profil dieser Karte (gold hervorgehoben).
	if not card.card_affix_ids.is_empty():
		var affix_label := Label.new()
		affix_label.text = "  ·  ".join(CardFactory.affix_texte(card))
		affix_label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		affix_label.modulate = UiTheme.BELOHNUNG
		affix_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		titel.add_child(affix_label)

	if card.sonderregel != &"":
		_zeile(Sonderregeln.zeile(card), UiTheme.INFO)
	# Legendäre Karte: der Legacy-Boss levelt mit jedem Abschluss.
	if card.legendary:
		# Echtes Boss-Level: Kartenstufe + tiefste Ebene + Karten-Rarität +
		# Legacy (Spieltest 2026-10-23: „Boss-Stufe 19“, der Boss war Lv25).
		_zeile(Loc.pick("LEGENDÄR — erster Boss Lv %d (+2 pro besiegtem Boss, mehr Beute & XP)",
			"LEGENDARY — first boss Lv %d (+2 per boss defeated, more loot & XP)")
			% CardFactory.legacy_boss_level(card), LootGenerator.RARITY_COLORS[Enums.Rarity.LEGENDARY])

	var modifier_names: Array[String] = []
	for id in card.modifier_ids:
		var modifier := EnemyLibrary.get_modifier(id)
		if modifier != null:
			modifier_names.append(modifier.display_name)
	var stand: Array[String] = []
	# Erste Karten haben keine Eliten (auch alte Karten mit Merkmalen).
	if not modifier_names.is_empty() and card.tier >= EnemyFactory.ELITE_AB_STUFE:
		stand.append(Loc.pick("Eliten: ", "Elites: ") + ", ".join(modifier_names))
	if card.times_completed > 0:
		stand.append(Loc.pick("%d Bosse besiegt", "%d bosses defeated") % card.times_completed)
	if card.fortschritt_ebene > 0:
		stand.append(Loc.pick("Fortschritt: Ebene %d", "Progress: floor %d") % (card.fortschritt_ebene + 1))
	_zeile("  ·  ".join(stand) if not stand.is_empty() else Loc.pick("Noch unerkundet", "Unexplored"),
		Color(UiTheme.TEXT, 0.6))

	# Karten-Vorschau (alles deterministisch) als Bilder.
	var vorschau := _vorschau(card)
	_zeile(Loc.pick("Gegner", "Enemies"), UiTheme.GOLD)
	_detail_info.add_child(_gegner_feld(vorschau["gegner"]))
	_zeile(Loc.pick("Boss", "Boss"), UiTheme.GOLD)
	var bosse := _reihe(8)
	_detail_info.add_child(bosse)
	for archetyp: EnemyArchetype in vorschau["boss"]:
		var spalte := VBoxContainer.new()
		spalte.add_theme_constant_override("separation", 0)
		bosse.add_child(spalte)
		var bild := _figur_bild(archetyp, true, 48)
		bild.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		spalte.add_child(bild)
		var boss_name := Label.new()
		boss_name.text = archetyp.display_name
		boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		boss_name.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		boss_name.modulate = UiTheme.HALB
		spalte.add_child(boss_name)
	if not vorschau["materialien"].is_empty():
		_zeile(Loc.pick("Materialien", "Materials"), UiTheme.GOLD)
		var stoffe := _reihe(12)
		_detail_info.add_child(stoffe)
		for id: StringName in vorschau["materialien"]:
			var paar := HBoxContainer.new()
			paar.add_theme_constant_override("separation", 4)
			stoffe.add_child(paar)
			paar.add_child(UiHolz.icon(VorratIcons.material(_studio, id), 26))
			var stoff := Label.new()
			stoff.text = MaterialLibrary.display_name(id)
			stoff.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
			paar.add_child(stoff)
	if not card.notiz.is_empty():
		_zeile(Loc.pick("Notiz: %s", "Note: %s") % card.notiz, UiTheme.GOLD)

	_detail_knoepfe_aufbauen(card)


## Alle Gegnertypen als Porträtfeld. Ein Fokus-Halt für die Tastatur: die
## Tafel daran nennt alle Namen (Maus: je Bild).
func _gegner_feld(archetypen: Array) -> Control:
	var feld := PanelContainer.new()
	feld.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	feld.focus_mode = Control.FOCUS_ALL
	var reihe := _reihe(2)
	reihe.mouse_filter = Control.MOUSE_FILTER_PASS
	feld.add_child(reihe)
	var namen: Array[String] = []
	for archetyp: EnemyArchetype in archetypen:
		namen.append(archetyp.display_name)
		reihe.add_child(_figur_bild(archetyp, false, 40))
	feld.tooltip_text = ", ".join(namen)
	var ring := Panel.new()
	ring.add_theme_stylebox_override("panel", UiTheme.fokus_rahmen())
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.visible = false
	feld.add_child(ring)
	feld.focus_entered.connect(func() -> void: ring.visible = true)
	feld.focus_exited.connect(func() -> void: ring.visible = false)
	return feld


func _detail_knoepfe_aufbauen(card: DungeonCard) -> void:
	# Einstieg: Ebene 1 oder (mit Fortschritt) direkt nach dem tiefsten Boss.
	var einstiege := HBoxContainer.new()
	einstiege.add_theme_constant_override("separation", 8)
	_detail_knoepfe.add_child(einstiege)
	var ebenen := [0]
	if card.fortschritt_ebene > 0:
		ebenen.append(card.fortschritt_ebene)
	for ab in ebenen:
		var enter := Button.new()
		enter.text = Loc.pick("Betreten", "Enter") if ab == 0 \
			else Loc.pick("Ab Ebene %d", "From floor %d") % (ab + 1)
		enter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		enter.custom_minimum_size = Vector2(0, 46)
		enter.pressed.connect(_on_enter.bind(card, ab))
		einstiege.add_child(enter)

	var verwalten := HBoxContainer.new()
	verwalten.add_theme_constant_override("separation", 6)
	_detail_knoepfe.add_child(verwalten)
	# Favorit-Stern: Favoriten stehen oben und sind vor dem Löschen geschützt.
	var stern := Button.new()
	stern.text = "★" if card.favorit else "☆"
	stern.custom_minimum_size = Vector2(44, 0)
	stern.tooltip_text = Loc.pick("Favorit: steht oben, kann nicht gelöscht werden", "Favorite: listed first, can't be deleted")
	if card.favorit:
		stern.add_theme_color_override("font_color", UiTheme.GOLD)
	stern.pressed.connect(func() -> void:
		card.favorit = not card.favorit
		GameState.save_game()
		_refresh())
	verwalten.add_child(stern)

	var notiz := Button.new()
	notiz.text = Loc.pick("Notiz", "Note")
	notiz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notiz.tooltip_text = Loc.pick("Eigene Notiz zu dieser Karte", "Your own note for this map")
	notiz.pressed.connect(func() -> void:
		_loeschen_zuruecksetzen()
		_notiz_bearbeiten(card))
	verwalten.add_child(notiz)

	var verschieben := Button.new()
	verschieben.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _ansicht == &"lager":
		verschieben.text = Loc.pick("Archivieren", "Archive")
		verschieben.disabled = GameState.card_archive.size() >= GameState.ARCHIV_PLAETZE
		verschieben.tooltip_text = Loc.pick("Ins Archiv (gibt den Lagerplatz frei)", "To the archive (frees the storage slot)")
		verschieben.pressed.connect(func() -> void:
			if GameState.archive_card(card):
				GameState.save_game()
			_refresh())
	else:
		verschieben.text = Loc.pick("Ins Lager", "To storage")
		verschieben.disabled = GameState.cards.size() >= GameState.card_capacity
		verschieben.pressed.connect(func() -> void:
			if GameState.unarchive_card(card):
				GameState.save_game()
			_refresh())
	verwalten.add_child(verschieben)

	var delete := Button.new()
	delete.text = Loc.pick("Löschen", "Delete")
	delete.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Gefahr-Knopf: Schrift in Warnrot — nicht mit „Betreten“ zu verwechseln.
	UiTheme.gefahr(delete)
	delete.disabled = card.favorit
	if card.favorit:
		delete.tooltip_text = Loc.pick("Favoriten zuerst entsternen", "Unstar favorites first")
	delete.pressed.connect(func() -> void: _on_delete(card, delete))
	verwalten.add_child(delete)


## Notiz-Fenster: mehrzeilig bearbeiten, Speichern / Löschen / Abbrechen.
func _notiz_bearbeiten(card: DungeonCard) -> void:
	var ebene := CanvasLayer.new()
	ebene.layer = 85
	add_child(ebene)
	var dunkel := ColorRect.new()
	dunkel.color = Color(UiTheme.KERBE, 0.6)
	dunkel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ebene.add_child(dunkel)
	var mitte := CenterContainer.new()
	mitte.theme = UiTheme.get_theme()
	mitte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ebene.add_child(mitte)
	Bewegung.ebene_auf(ebene)
	var panel := PanelContainer.new()
	mitte.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(Bildschirm.ueberschrift(Loc.pick("Notiz — %s", "Note — %s") % card.display_name))
	var feld := TextEdit.new()
	feld.text = card.notiz
	feld.placeholder_text = Loc.pick("z.B. „Hexenmeisterin als Boss — gut für Runen“",
		"e.g. \"Witch mistress boss — good for runes\"")
	feld.custom_minimum_size = Vector2(480, 140)
	feld.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	box.add_child(feld)
	var knoepfe := HBoxContainer.new()
	knoepfe.add_theme_constant_override("separation", 8)
	knoepfe.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(knoepfe)
	# Tastatur bleibt im Fenster; jeder Schließweg gibt die Sperre frei.
	var sperre := {"freigeben": Callable()}
	var zu := func() -> void:
		if (sperre["freigeben"] as Callable).is_valid():
			(sperre["freigeben"] as Callable).call()
		sperre["freigeben"] = Callable()
		Bewegung.zu(ebene)
	var schliessen := func(neu: String) -> void:
		card.notiz = neu.strip_edges()
		GameState.save_game()
		zu.call()
		_refresh()
	var loeschen := Button.new()
	loeschen.text = Loc.pick("Notiz löschen", "Delete note")
	loeschen.disabled = card.notiz.is_empty()
	loeschen.pressed.connect(func() -> void: schliessen.call(""))
	knoepfe.add_child(loeschen)
	var abbrechen := Button.new()
	abbrechen.text = Loc.pick("Abbrechen (Esc)", "Cancel (Esc)")
	abbrechen.pressed.connect(zu)
	knoepfe.add_child(abbrechen)
	var speichern := Button.new()
	speichern.text = Loc.pick("Speichern (Strg+Enter)", "Save (Ctrl+Enter)")
	speichern.pressed.connect(func() -> void: schliessen.call(feld.text))
	knoepfe.add_child(speichern)
	# Im Textfeld landen E, WASD und Enter als Text: Strg+Enter speichert,
	# Tab springt zu „Speichern“ (statt einzurücken).
	feld.gui_input.connect(func(event: InputEvent) -> void:
		if not (event is InputEventKey and event.pressed):
			return
		var taste := event as InputEventKey
		if taste.ctrl_pressed and taste.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			feld.accept_event()
			schliessen.call(feld.text)
		elif taste.keycode == KEY_TAB and not taste.ctrl_pressed:
			feld.accept_event()
			(abbrechen if taste.shift_pressed else speichern).grab_focus())
	# Esc schließt nur das Notiz-Fenster (nicht das Kartenlager).
	var esc := Bildschirm.EscWaechter.new()
	esc.aktion = zu
	ebene.add_child(esc)
	sperre["freigeben"] = UiTheme.fokus_einsperren(mitte)
	feld.grab_focus.call_deferred()


## Vorschau: Gegnertypen, Boss-Kandidaten und Themen-Materialien der Karte —
## komplett deterministisch aus den Karten-Daten ableitbar.
func _vorschau(card: DungeonCard) -> Dictionary:
	# Bis zur Gegnerstufe des gesicherten Fortschritts (mindestens Abschnitt 1).
	var max_tier := DungeonGenerator.gegner_stufe(card, card.fortschritt_ebene) - card.rarity_level_bonus()
	var gegner: Array = []
	var materialien: Array[StringName] = []
	for archetype in EnemyLibrary.archetypes_for_biome(card.biome, false, max_tier):
		# Alle Typen (früher nur die ersten 5 — Golem/Troll fehlten).
		gegner.append(archetype)
		var themed: StringName = LootGenerator.ARCHETYPE_MATERIALS.get(archetype.id, &"")
		if themed != &"" and themed != &"kraut":
			# Werkstoff in der Stufe, die auf dieser Karte droppt (Eisen … Sternen).
			var id := MaterialLibrary.werkstoff(themed, MaterialLibrary.stufe_fuer_karte(card.tier))
			if not materialien.has(id):
				materialien.append(id)
	var bosse: Array = []
	for archetype in EnemyLibrary.archetypes_for_biome(card.biome, true,
			max_tier + card.legacy_boss_bonus()):
		bosse.append(archetype)
	if bosse.is_empty():
		# Wie der Boss-Fallback der Factory: der am frühesten freigeschaltete.
		var all_bosses := EnemyLibrary.archetypes_for_biome(card.biome, true)
		var min_unlock := 9999
		for archetype in all_bosses:
			min_unlock = mini(min_unlock, archetype.unlock_tier)
		for archetype in all_bosses:
			if archetype.unlock_tier == min_unlock:
				bosse.append(archetype)
	return {"gegner": gegner, "boss": bosse, "materialien": materialien}
