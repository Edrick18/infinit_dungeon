extends Control
## Taverne: Helden kostenlos anheuern, bis die Party voll ist (4).
## Jeder Rekrut startet identisch (Level 1, überall 5) — nur das gewählte
## Starter-Kit (Waffe + erster Skill) gibt eine Richtung vor.
## Neues Spiel (Stufe b, 2026-11-09): ohne Helden beginnt das Spiel hier —
## der erste Held entsteht in diesem Formular; bis dahin führt Zurück zum
## Titelbildschirm, danach in die Stadt.

const TITLE_SCENE := "res://scenes/title.tscn"
## Schmaler als das passen Farbwahl und Knopf nicht nebeneinander.
const SCHMAL := 1100.0
## Breite der Heldenerstellung, solange es noch keinen Helden gibt.
const ERSTER_BREITE := 520.0

var _party_box: VBoxContainer
## Die Tafel um „Neuer Held“ und die beiden daneben (ohne Helden ausgeblendet).
var _neu_tafel: Control
var _helden_tafeln: Array[Control] = []
var _reserve_box: VBoxContainer
var _recruit_box: VBoxContainer
var _msg_label: Label
var _studio: PortraitStudio  ## 3D-Porträts der Helden
## Held, dessen Farbwahl nach dem Neuaufbau den Fokus zurückbekommt.
var _farb_fokus: Combatant = null
## Held, der gerade zwischen Party und Bank gewechselt hat: Der Fokus geht auf
## seinen Gegenknopf, nie auf das Training daneben (ein Doppeldruck kaufte es).
var _wechsel_fokus: Combatant = null
var _zurueck_knopf: Button
## Training mit Wiedergeburts-Aufpreis kauft erst der zweite Druck auf
## denselben Knopf: der Held, dessen Knopf gerade nachfragt. _refresh nimmt
## die Frage in _frage_jetzt mit und leert sie — jeder weitere Neuaufbau
## (andere Aktion) verwirft sie.
var _training_frage: Combatant = null
var _frage_jetzt: Combatant = null


func _ready() -> void:
	theme = UiTheme.get_theme()
	Music.play(&"stadt")
	_build_layout()
	_refresh()
	UiTheme.focus_first_button(self)
	# Meldung vom Laden (neues Spiel in einem unlesbaren Slot …), einmal.
	var lade_text := GameState.lade_hinweis_text()
	if not lade_text.is_empty():
		GameState.lade_hinweis = {}
		UiTheme.show_hint(self, Loc.pick("Spielstand", "Save game"), lade_text)


## Zurück: ohne Helden zum Titelbildschirm, sonst vor die Taverne in der Stadt.
func _zurueck() -> void:
	if GameState.party.is_empty():
		GameState.ui_return_scene = ""
		Blende.zu(TITLE_SCENE, Blende.Art.ORT)
	else:
		StadtSzene.zurueck(get_tree(), &"taverne")


static func zurueck_ziel_name() -> String:
	return Loc.pick("Hauptmenü", "Main menu") if GameState.party.is_empty() else Loc.pick("Stadt", "Town")


func _build_layout() -> void:
	var b := Bildschirm.bauen(self, Loc.pick("Taverne", "Tavern"), &"taverne", _zurueck, zurueck_ziel_name())
	_zurueck_knopf = b.zurueck
	_studio = PortraitStudio.new()
	add_child(_studio)
	# Eine Zeile: XP-Teilung, Nachzügler und Bank-Training stehen im Lexikon
	# („Level, XP & Party“).
	b.setze_untertitel(Loc.pick("Neue Helden sind kostenlos. Höchstens %d Helden, davon %d in der Party.",
		"New heroes are free. At most %d heroes, %d of them in the party.")
		% [HeroLibrary.MAX_HEROES, HeroLibrary.MAX_PARTY_SIZE])
	var root := b.inhalt

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(columns)

	_party_box = _column(columns, Loc.pick("Deine Party", "Your party"), 8, 1.15)
	_reserve_box = _column(columns, Loc.pick("Auf der Bank", "On the bench"), 8, 1.1)
	_recruit_box = _column(columns, Loc.pick("Neuer Held", "New hero"), 10, 0.75)
	_helden_tafeln = [columns.get_child(0), columns.get_child(1)]
	_neu_tafel = columns.get_child(2)

	_msg_label = Label.new()
	_msg_label.modulate = UiTheme.BELOHNUNG
	root.add_child(_msg_label)


## Eine Spalte mit Überschrift; liefert die Inhalts-Box zurück. `anteil` =
## Breitenanteil (die Party-Spalte trägt Farbwahl und Knopf nebeneinander).
func _column(columns: HBoxContainer, title_text: String, separation: int, anteil: float) -> VBoxContainer:
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 8)
	var tafel := Bildschirm.tafel(panel)
	tafel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tafel.size_flags_stretch_ratio = anteil
	columns.add_child(tafel)
	panel.add_child(Bildschirm.ueberschrift(title_text))
	var scroll := ScrollContainer.new()
	Bildschirm.kanten(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true  # Tastatur: der fokussierte Eintrag bleibt im Bild
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", separation)
	scroll.add_child(box)
	return box


func _refresh() -> void:
	UiTheme.fokus_retten(self)  # Neuaufbau: Tastatur-Fokus bleibt an seinem Platz
	_frage_jetzt = _training_frage
	_training_frage = null
	for box in [_party_box, _reserve_box, _recruit_box]:
		for child in box.get_children():
			child.queue_free()

	# Erster Held: Party und Bank wären zwei leere Flächen — die Erstellung
	# steht allein und breit in der Mitte.
	var erster := _noch_kein_held()
	for tafel in _helden_tafeln:
		tafel.visible = not erster
	_neu_tafel.custom_minimum_size.x = ERSTER_BREITE if erster else 0.0
	_neu_tafel.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER if erster \
		else Control.SIZE_EXPAND_FILL

	for member in GameState.party:
		_party_box.add_child(_member_row(member, true))

	if GameState.reserve.is_empty():
		var empty := Label.new()
		empty.text = Loc.pick("Niemand wartet — Party-Helden hier ablegen,\num Platz zu schaffen (z.B. für Co-op-Gäste).",
			"Nobody waiting — bench party heroes here\nto free up slots (e.g. for co-op guests).")
		empty.modulate = UiTheme.BLASS
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_reserve_box.add_child(empty)
	for member in GameState.reserve:
		_reserve_box.add_child(_member_row(member, false))

	_recruit_box.add_child(_creation_form())
	# Erster Held: Hinweis, und Zurück führt erst danach in die Stadt.
	if GameState.party.is_empty() and _msg_label.text.is_empty():
		_msg_label.text = Loc.pick("Erstelle deinen ersten Helden. Weitere Gefährten heuerst du hier kostenlos an.",
			"Create your first hero. More companions can be recruited here for free.")
	if _zurueck_knopf != null:
		_zurueck_knopf.text = "‹ " + zurueck_ziel_name()


func _member_row(member: Combatant, in_party: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(_portrait(_studio.textur(FigurenBau.schluessel_fuer(member),
		func() -> Node3D: return FigurenBau.held_aus(member))))
	var label := Label.new()
	label.text = Loc.pick("%s — Level %d   HP %d/%d", "%s — level %d   HP %d/%d") % [member.display_name, member.level,
		member.hp, member.max_hp]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 120  # bricht um, statt die Spalte zu sprengen
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(label)
	row.add_child(info)

	if member.has_meta(&"guest_peer"):
		var guest_tag := Label.new()
		guest_tag.text = Loc.pick("Co-op-Gast", "co-op guest")
		guest_tag.modulate = UiTheme.INFO
		row.add_child(guest_tag)
		return row

	var swap := Button.new()
	# Bei wenig Breite (Oberfläche sehr groß) stehen die Knöpfe unter der
	# Farbwahl statt daneben.
	var knopf_platz: Control = info if get_viewport_rect().size.x < SCHMAL else row
	# Co-op-Gast: Party-Umbau gesperrt — der eigene Held ist gerade in der
	# Welt des Hosts unterwegs, Umbauten würden die XP-Heimnahme zerreißen.
	if Net.is_guest():
		swap.text = Loc.pick("Gesperrt (Co-op)", "Locked (co-op)")
		swap.disabled = true
		swap.tooltip_text = Loc.pick("Erst die Co-op-Session verlassen.",
			"Leave the co-op session first.")
		row.add_child(swap)
		return row
	var farbe := _farb_wahl(member)
	info.add_child(farbe)
	if in_party:
		swap.text = Loc.pick("Auf die Bank", "To the bench")
		swap.disabled = not _can_bench(member)
		swap.pressed.connect(func() -> void:
			if GameState.bench_hero(member):
				GameState.save_game()
				Sfx.play(&"bestaetigen")
				_wechsel_fokus = member
				_refresh())
	else:
		# Taverne-Training: gegen Gold auf 5 Level unter den Schwächsten der Party.
		var ziel := GameState.bank_ziel_level()
		if member.level < ziel:
			var kosten := GameState.training_kosten(member)
			# Der Aufpreis steht sichtbar in der Zeile (Tooltips sieht man per
			# Tastatur nicht), der Knopf fragt vor dem Kauf einmal nach.
			var aufpreis := GameState.training_hat_aufpreis(member)
			if aufpreis:
				var aufpreis_label := Label.new()
				aufpreis_label.text = GameState.training_aufpreis_zeile(member)
				aufpreis_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				aufpreis_label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
				aufpreis_label.modulate = UiTheme.INFO
				info.add_child(aufpreis_label)
				info.move_child(aufpreis_label, label.get_index() + 1)
			var trainieren := Button.new()
			trainieren.text = GameState.training_knopf_text(ziel, kosten, member == _frage_jetzt)
			trainieren.disabled = GameState.gold < kosten
			trainieren.tooltip_text = Loc.pick(
				"Holt den Helden auf 5 Level unter den Schwächsten der Party — mit allen Status- und Skillpunkten. Nach einer Wiedergeburt kostet jedes Level unter %d je Wiedergeburt das %d-Fache, Level ab %d kosten den Grundpreis.",
				"Brings the hero up to 5 levels below the party's weakest — with all stat and skill points. After a rebirth, each level below %d costs %d times as much per rebirth; levels from %d on cost the base price.") \
				% [Combatant.REBIRTH_LEVEL, GameState.TRAINING_WIEDERGEBURT_FAKTOR, Combatant.REBIRTH_LEVEL]
			trainieren.pressed.connect(func() -> void:
				if aufpreis and member != _frage_jetzt:
					_training_frage = member
					Sfx.play(&"menue")
					_refresh()
					return
				if GameState.bank_trainieren(member):
					GameState.save_game()
					Sfx.play(&"level_up")
					_refresh())
			knopf_platz.add_child(trainieren)
		swap.text = Loc.pick("In die Party", "Into the party")
		swap.disabled = GameState.party.size() >= HeroLibrary.MAX_PARTY_SIZE
		swap.pressed.connect(func() -> void:
			if GameState.activate_hero(member):
				GameState.save_game()
				Sfx.play(&"bestaetigen")
				_wechsel_fokus = member
				_refresh())
	knopf_platz.add_child(swap)
	if member == _wechsel_fokus:
		_wechsel_fokus = null
		# Gegenknopf gesperrt: die Farbwahl desselben Helden kostet nichts.
		(farbe if swap.disabled else swap).grab_focus.call_deferred()
	return row


## Rüstungsfarbe eines Helden umfärben (kosmetisch) — Grundfarben plus die
## über die Bestiarium-Stufen freigeschalteten Sonderfarben.
func _farb_wahl(member: Combatant) -> OptionButton:
	var auswahl := _schmal(FigurenBau.farb_auswahl(_studio, GameState.farben_frei))
	var aktuell := FigurenBau.farb_tiles(GameState.farben_frei).find(member.portrait_tile)
	auswahl.select(aktuell)
	if aktuell < 0:
		auswahl.text = Loc.pick("Rüstung: nach Name", "Armor: by name")
	# Nach dem Neuaufbau bleibt der Tastatur-Fokus auf der Farbwahl dieses Helden.
	if member == _farb_fokus:
		_farb_fokus = null
		auswahl.grab_focus.call_deferred()
	auswahl.item_selected.connect(func(index: int) -> void:
		member.portrait_tile = int(auswahl.get_item_metadata(index))
		# 2D-Porträt wie beim Laden (Sonderfarben haben kein Tile, dann das 3D-Porträt).
		member.sprite = SpriteLib.tile(member.portrait_tile)
		GameState.save_game()
		Sfx.play(&"ausruesten")
		_farb_fokus = member
		_refresh())
	return auswahl


## Der letzte eigene Held ist nicht ablegbar (Party darf nie leer sein).
func _can_bench(member: Combatant) -> bool:
	var own_count := 0
	for hero in GameState.party:
		if not hero.has_meta(&"guest_peer"):
			own_count += 1
	return own_count > 1 and not member.has_meta(&"guest_peer")


func _noch_kein_held() -> bool:
	return GameState.party.is_empty() and GameState.reserve.is_empty()


## Charakter-Erstellung: freier Name, wählbares Porträt, Starter-Kit.
func _creation_form() -> Control:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var counter := Label.new()
	counter.text = Loc.pick("Helden: %d/%d", "Heroes: %d/%d") \
		% [GameState.hero_count(), HeroLibrary.MAX_HEROES]
	counter.modulate = UiTheme.BLASS
	box.add_child(counter)

	if GameState.hero_count() >= HeroLibrary.MAX_HEROES:
		var full := Label.new()
		full.text = Loc.pick("Alle Helden-Slots sind belegt.", "All hero slots are taken.")
		full.modulate = UiTheme.BLASS
		box.add_child(full)
		return panel

	# Name (mit freiem Vorschlag vorbelegt).
	var name_edit := LineEdit.new()
	name_edit.text = HeroLibrary.suggest_name(GameState.party + GameState.reserve)
	name_edit.max_length = 24
	name_edit.placeholder_text = Loc.pick("Name des Helden", "Hero name")
	box.add_child(name_edit)

	# 3D-Vorschau (per Ziehen drehbar), darunter Rüstungsfarbe + Startwaffe
	# über die volle Spaltenbreite.
	var preview := FigurenVorschau.new(Vector2i(150, 170) if _noch_kein_held() else Vector2i(110, 124))
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(preview)
	var waehler := VBoxContainer.new()
	waehler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(waehler)
	var portrait_select := _schmal(FigurenBau.farb_auswahl(_studio, GameState.farben_frei))
	portrait_select.select(GameState.hero_count() % SpriteLib.HERO_PORTRAITS.size())
	waehler.add_child(portrait_select)

	# Startwaffe wählen (keine Klasse!) — mit den echten Waffenwerten.
	var loadout_select := _schmal(OptionButton.new())
	for loadout_id in HeroLibrary.STARTER_LOADOUTS:
		loadout_select.add_item(HeroLibrary.loadout_label(loadout_id))
		loadout_select.set_item_metadata(loadout_select.item_count - 1, loadout_id)
	waehler.add_child(loadout_select)
	var vorschau_zeigen := func(_index := 0) -> void:
		preview.zeige(FigurenBau.starter_held(
			portrait_select.get_item_metadata(portrait_select.selected),
			loadout_select.get_item_metadata(loadout_select.selected)))
	portrait_select.item_selected.connect(vorschau_zeigen)
	loadout_select.item_selected.connect(vorschau_zeigen)
	vorschau_zeigen.call()
	var stats_label := Label.new()
	stats_label.add_theme_font_size_override("font_size", 12)
	stats_label.modulate = UiTheme.INFO
	stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stats_label.text = HeroLibrary.loadout_description(
		loadout_select.get_item_metadata(0))
	loadout_select.item_selected.connect(func(index: int) -> void:
		stats_label.text = HeroLibrary.loadout_description(
			loadout_select.get_item_metadata(index)))
	box.add_child(stats_label)

	var create := Button.new()
	var to_bench := GameState.party.size() >= HeroLibrary.MAX_PARTY_SIZE
	create.text = Loc.pick("Erstellen (kostenlos)", "Create (free)") \
		+ (Loc.pick(" » Bank", " » bench") if to_bench else "")
	create.pressed.connect(func() -> void:
		if Net.is_guest():
			Sfx.play(&"fehler")
			_msg_label.text = Loc.pick("Als Co-op-Gast gesperrt — erst die Session verlassen.",
				"Locked as a co-op guest — leave the session first.")
			return
		var hero_name := name_edit.text.strip_edges()
		var kit_id: StringName = loadout_select.get_item_metadata(loadout_select.selected)
		var tile: int = portrait_select.get_item_metadata(portrait_select.selected)
		if GameState.recruit(hero_name, kit_id, tile):
			GameState.save_game()
			Sfx.play(&"bestaetigen")
			_msg_label.text = Loc.pick("%s schließt sich der Party an!", "%s joins the party!") % hero_name \
				if not to_bench else Loc.pick("%s wartet auf der Bank.", "%s waits on the bench.") % hero_name
			_refresh()
		else:
			Sfx.play(&"fehler")
			_msg_label.text = Loc.pick("Name fehlt oder ist schon vergeben.",
				"Name missing or already taken."))
	box.add_child(create)
	return panel


## Auswahlliste, die sich der Spalte anpasst: nicht so breit wie ihr längster
## Eintrag, zu langer Text wird abgeschnitten (sonst ragt die Taverne aus dem Bild).
func _schmal(auswahl: OptionButton) -> OptionButton:
	auswahl.fit_to_longest_item = false
	auswahl.clip_text = true
	auswahl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return auswahl


func _portrait(texture: Texture2D) -> Control:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = Vector2(48, 48)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return rect
