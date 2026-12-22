extends Control
## Skill-Werkstatt (Baukasten 2.0): Bausteine per Drag&Drop ODER Klick in die
## Sockel der Skills stecken. Jeder Klotz hat ein 3D-Icon (KlotzIcons); beim
## Ziehen zeigen die Sockel grün/rot, ob der Klotz dort passt (und warum
## nicht). Unter jedem Skill steht live, was er tut (Vorschau gegen eine
## Trainingspuppe). Vorlagen füllen einen Slot mit einem fertigen Rezept aus
## freigeschalteten Klötzen. Rechtsklick leert einen Sockel.

const MAIN_SCENE := "res://scenes/main.tscn"
const OK_FARBE := UiTheme.GUT
const NEIN_FARBE := UiTheme.SCHLECHT
const VORSCHAU_FARBE := UiTheme.INFO
## Bibliothek als Raster unter den Skills: Spalten der Klotz- bzw. Buch-Karten.
const BIB_SPALTEN := 3  # breit genug für die Kurzbeschreibung in einer Zeile
const BUCH_SPALTEN := 2
## Mindesthöhe des Test-Protokolls. Die Skills oben sind genau einen Skill
## hoch, den Rest bekommt die Bibliothek (720p: drei Reihen Klötze im Bild).
const TEST_LOG_HOEHE := 48
const BIBLIOTHEK_MIN_HOEHE := 150
## Klotz-Gruppen: Quelle, Element, Form, Effekt, Eigenschaft (Bibliothek UND Sockel).
const KLOTZ_FARBEN: Array[Color] = [Stil3D.PAL["ui_klotz_quelle"], Stil3D.PAL["ui_klotz_element"],
	Stil3D.PAL["ui_klotz_form"], Stil3D.PAL["ui_klotz_effekt"], Stil3D.PAL["ui_klotz_technik"]]

var _selected: Combatant = null
var _studio: PortraitStudio

var _gold_label: Label
var _training_knopf: Button  ## Kopfzeile, nennt die freien Skillpunkte des gewählten Helden
var _char_bar: HBoxContainer
var _editor_list: VBoxContainer
var _library_list: VBoxContainer
var _test_log: RichTextLabel
var _slot_leiste: HFlowContainer  ## Überblick aller Slots (Icon, Nummer, Status)
var _slot_knoepfe: Array[Button] = []
static var _rezepte: Array = []  ## Vorlagen-Rezepte in Kettenfolge (einmal sortiert)
var _editor_scroll: ScrollContainer
var _gesperrte_zeigen := true
## Skill, in den ein Klick auf einen Klotz geht (goldener Rahmen).
var _aktiv_index := 0
## Gerade gezogener Klotz — die Sockel zeigen dann grün/rot.
var _ziehen: SkillBlock = null
## Ungespeicherte Änderungen (gespeichert wird beim Verlassen).
## Welche Vorlage zuletzt vor dem Ersetzen eines belegten Slots gewarnt hat.
var _vorlage_warnung := ""
var _geaendert := false
## Pro Skill: {"skill", "panel", "cost_label", "valid_label", "vorschau", "sockets"}
var _editors: Array[Dictionary] = []
## Bibliothek unter den Skills: &"bausteine" oder &"buch" (Rezeptbuch).
var _rechts_modus := &"bausteine"
var _tab_bausteine: Button   ## Reiter „Alle“ (alle Kategorien untereinander)
var _tab_buch: Button
## Kategorie-Reiter der Bibliothek: ALLE oder Index in _kategorien().
const ALLE := -1
## Zuletzt gewählte Kategorie — gilt auch beim nächsten Öffnen (0 = Quelle).
static var letzte_kategorie := 0
var _kategorie := 0
var _kat_tabs: Array[Button] = []
var _suche: LineEdit
var _filter: CheckButton
## Geführter Einstieg (einmal je Spielstand): der erste eigene Skill in vier
## Schritten. Die Tafel sperrt nichts; der Schritt ergibt sich allein aus dem
## Zustand des Ziel-Slots. Der Merker wird gesetzt, wenn die Führung endet
## (fertig, übersprungen oder nichts zu führen) — bis dahin setzt sie beim
## nächsten Besuch fort.
const FUEHRUNG_MERKER := "werkstatt"
const FUEHRUNG_SCHRITTE := 4
var _fuehrung_held: Combatant = null  ## null = keine Führung
var _fuehrung_slot := -1              ## Ziel-Slot (Index in den Skills des Helden)
var _fuehrung_schritt := 0            ## 1..FUEHRUNG_SCHRITTE, 0 = keine Führung
var _fuehrung_tafel: PanelContainer
var _fuehrung_zaehler: Label
var _fuehrung_text: Label
var _fuehrung_knopf: Button


func _ready() -> void:
	theme = UiTheme.get_theme()
	Music.play(&"menu")
	_studio = PortraitStudio.new()
	add_child(_studio)
	_kategorie = letzte_kategorie
	_build_layout()
	_selected = GameState.eigene_helden()[0]  # nie ein Co-op-Gast-Held
	_rebuild_all()
	UiTheme.focus_first_button(self)
	_fuehrung_starten()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_BEGIN:
		var daten: Variant = get_viewport().gui_get_drag_data()
		if daten is Dictionary and daten.has("block"):
			_ziehen = daten["block"]
			_refresh_editors()
	elif what == NOTIFICATION_DRAG_END and _ziehen != null:
		_ziehen = null
		_refresh_editors()


func _exit_tree() -> void:
	if _geaendert:
		GameState.save_game()


func _zurueck() -> void:
	var ziel := GameState.ui_return_scene
	GameState.ui_return_scene = ""
	Blende.zu(ziel if not ziel.is_empty() else MAIN_SCENE, Blende.Art.MENUE)


func _unhandled_input(event: InputEvent) -> void:
	# Esc übernimmt die Bildschirm-Vorlage; die Werkstatt-Taste schließt auch.
	if event is InputEventKey and event.pressed and not event.echo \
			and event.is_action_pressed(&"open_workshop"):
		get_viewport().set_input_as_handled()
		_zurueck()


# --- Drag&Drop-Ziel: Sockel ---------------------------------------------------

class SocketSlot:
	extends PanelContainer
	## Ein Sockel eines Skills: Icon + Name. Nimmt passende Klötze an.

	var workshop: Control
	var skill: Skill
	var index: int
	var icon: TextureRect
	var label: Label
	## Puzzle-Form (KlotzKette): Kerbe links, Nase rechts, Farben.
	var links: Array = []
	var rechts: Array = []
	var fuellung := Color.TRANSPARENT
	var rand := Color.WHITE
	var gestrichelt := false

	func _init(p_workshop: Control, p_skill: Skill, p_index: int) -> void:
		workshop = p_workshop
		skill = p_skill
		index = p_index
		custom_minimum_size = Vector2(84 + KlotzKette.NASE, 92)
		add_theme_stylebox_override("panel", form_rand(KlotzKette.NASE + 2))
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation", 2)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(box)
		icon = TextureRect.new()
		icon.custom_minimum_size = Vector2(54, 54)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(icon)
		label = Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.custom_minimum_size = Vector2(82, 0)  # „Weapon attack“ braucht 80 px
		label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(label)
		# Tastatur (WASD + E): Fokus macht diesen Skill zum Ziel, E leert den Sockel.
		focus_mode = Control.FOCUS_ALL
		var rahmen := fokus_rahmen(self)
		focus_entered.connect(func() -> void:
			rahmen.visible = true
			workshop.aktiv_waehlen(skill))
		focus_exited.connect(func() -> void: rahmen.visible = false)
		# KI-Brücke: ein belegter Sockel lässt sich leeren (wie Rechtsklick).
		set_meta(&"ki_text", func() -> String:
			if index >= skill.blocks.size():
				return ""
			return Loc.pick("Sockel %d leeren: %s", "Clear socket %d: %s") \
				% [index + 1, skill.blocks[index].display_name])
		set_meta(&"ki_klick", func() -> void: workshop.clear_socket(self))

	func _draw() -> void:
		KlotzKette.zeichnen(self, size, links, rechts, fuellung, rand, gestrichelt)

	## Leerer Rahmen mit Innenrand: Platz für Kerbe (links) und Nase (rechts).
	static func form_rand(rechts_rand: float) -> StyleBoxEmpty:
		var stil := StyleBoxEmpty.new()
		stil.content_margin_left = KlotzKette.NASE + 4
		stil.content_margin_right = rechts_rand
		stil.content_margin_top = 4
		stil.content_margin_bottom = 4
		return stil

	func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("block") \
			and workshop.passt(skill, index, data["block"]).is_empty()

	func _drop_data(_pos: Vector2, data: Variant) -> void:
		workshop.place_block(self, data["block"])

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_RIGHT:
				workshop.clear_socket(self)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				workshop.aktiv_waehlen(skill)
		elif event.is_action_pressed(&"ui_accept"):
			accept_event()
			workshop.clear_socket(self)


	## Goldener Fokusrahmen obenauf (wie die Inventar-Kacheln), nur mit Fokus sichtbar.
	static func fokus_rahmen(kachel: PanelContainer) -> Panel:
		var rahmen := Panel.new()
		rahmen.add_theme_stylebox_override("panel", UiTheme.fokus_rahmen())
		rahmen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rahmen.visible = false
		kachel.add_child(rahmen)
		return rahmen


# --- Drag&Drop-Quelle: Baustein-Karte ------------------------------------------

class BlockCard:
	extends PanelContainer
	## Ein Baustein in der Bibliothek: ziehen ODER anklicken.

	var workshop: Control
	var block: SkillBlock
	var locked := false
	var icon_tex: Texture2D
	## Passt der Klotz gerade an den gold umrandeten Skill? (_bibliothek_markieren)
	var passt_jetzt := true
	var beschreibung := ""
	var links: Array = []
	var rechts: Array = []
	var fuellung := Color.TRANSPARENT
	var rand := Color.WHITE

	func _draw() -> void:
		KlotzKette.zeichnen(self, size, links, rechts, fuellung, rand)

	func _init(p_workshop: Control, p_block: SkillBlock, p_locked: bool, p_icon: Texture2D) -> void:
		workshop = p_workshop
		block = p_block
		locked = p_locked
		icon_tex = p_icon
		custom_minimum_size = Vector2(0, 50)
		mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_POINTING_HAND
		# Tastatur (WASD + E): freie Klötze sind fokussierbar, E setzt sie in den
		# gold umrandeten Skill (wie ein Klick).
		if not locked:
			focus_mode = Control.FOCUS_ALL
		# KI-Brücke: freie Klötze wie ein Klick (landet im aktiven Skill).
		if not locked:
			set_meta(&"ki_text", Loc.pick("Klotz: %s", "Block: %s") % block.display_name)
			set_meta(&"ki_klick", func() -> void: workshop.klotz_hinzufuegen(block))

	func _get_drag_data(_pos: Vector2) -> Variant:
		if locked:
			return null
		var vorschau := HBoxContainer.new()
		var bild := TextureRect.new()
		bild.texture = icon_tex
		bild.custom_minimum_size = Vector2(44, 44)
		bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		vorschau.add_child(bild)
		var name_label := Label.new()
		name_label.text = block.display_name
		vorschau.add_child(name_label)
		set_drag_preview(vorschau)
		return {"block": block}

	func _gui_input(event: InputEvent) -> void:
		if locked:
			return
		if event is InputEventMouseButton and not event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			workshop.klotz_hinzufuegen(block)
		elif event.is_action_pressed(&"ui_accept"):
			accept_event()
			workshop.klotz_hinzufuegen(block)


# --- Bearbeitungslogik ---------------------------------------------------------

## Passt `block` in Sockel `index`? "" = ja, sonst der Grund (WerkstattLogik).
func passt(skill: Skill, index: int, block: SkillBlock) -> String:
	return KlotzKette.passt_ablegen(skill, index, block, _selected)


func place_block(socket: SocketSlot, block: SkillBlock) -> void:
	var blocks := socket.skill.blocks
	if socket.index < blocks.size():
		blocks[socket.index] = block
	else:
		blocks.append(block)
	Sfx.play(&"bestaetigen")
	aktiv_waehlen(socket.skill)
	_aendern()


func clear_socket(socket: SocketSlot) -> void:
	var blocks := socket.skill.blocks
	if socket.index < blocks.size():
		blocks.remove_at(socket.index)
		_aendern()


## Klick auf einen Klotz: in den nächsten freien Sockel des aktiven Skills.
func klotz_hinzufuegen(block: SkillBlock) -> void:
	if _editors.is_empty():
		return
	var editor: Dictionary = _editors[clampi(_aktiv_index, 0, _editors.size() - 1)]
	var skill: Skill = editor["skill"]
	# Der Klotz rückt an seine Stelle in der Kette (Quelle → Form → Element →
	# Effekte → Eigenschaften), die Klötze dahinter rücken nach.
	var index := KlotzKette.einfuege_index(skill, block)
	var grund := KlotzKette.passt_einfuegen(skill, index, block, _selected)
	if not grund.is_empty():
		Sfx.play(&"fehler")
		editor["valid_label"].text = "✕ " + grund
		editor["valid_label"].modulate = NEIN_FARBE
		return
	skill.blocks.insert(index, block)
	Sfx.play(&"bestaetigen")
	_aendern()


func aktiv_waehlen(skill: Skill) -> void:
	var vorher := _aktiv_index
	for i in _editors.size():
		if _editors[i]["skill"] == skill:
			_aktiv_index = i
	_refresh_editors()
	if _rechts_modus == &"buch" and vorher != _aktiv_index:
		_rebuild_library()  # „In Slot N“ zeigt den neuen Ziel-Slot


func _aendern() -> void:
	_geaendert = true
	_refresh_editors()


## Vorlagen, die dieser Held bauen kann (alle Klötze frei, passt in die Sockel).
func _vorlagen_fuer_helden() -> Array[Skill]:
	if _rezepte.is_empty():
		_rezepte = KlotzKette.rezepte_sortiert(WerkstattLogik.REZEPTE)  # Kettenfolge
	return WerkstattLogik.vorlagen(_rezepte, _selected, func(block: SkillBlock) -> bool:
		return GameState.is_block_unlocked(block, _selected.level, _selected))


## Alte Skills (vor den Bauregeln) auf gültige Klötze zurückstutzen.
func _reparieren(skill: Skill) -> void:
	# Erst in Kettenfolge bringen, dann Unpassendes entfernen.
	skill.blocks = WerkstattLogik.repariert(Skill.sortiert(skill.blocks), _selected)
	Sfx.play(&"bestaetigen")
	_geaendert = true
	_rebuild_editors()


func _vorlage_anwenden(skill: Skill, vorlage: Skill) -> void:
	# Ein belegter Slot wird erst beim zweiten Wählen derselben Vorlage ersetzt.
	if not skill.get_sources().is_empty():
		var schluessel := "%d:%s" % [skill.get_instance_id(), vorlage.display_name]
		if _vorlage_warnung != schluessel:
			_vorlage_warnung = schluessel
			_test_log.text = Loc.pick("„%s“ ersetzt den Skill „%s“ in diesem Slot. Vorlage noch einmal wählen zum Bestätigen.",
				"\"%s\" replaces the skill \"%s\" in this slot. Pick the template again to confirm.") \
				% [vorlage.display_name, skill.display_name]
			return
	_vorlage_warnung = ""
	skill.blocks = vorlage.blocks.duplicate()
	skill.display_name = vorlage.display_name
	skill.name_key = vorlage.name_key  # Vorlagen-Name folgt der Sprache
	_geaendert = true
	Sfx.play(&"bestaetigen")
	_test_log.text = ""  # der Ersetzen-Hinweis ist erledigt
	_rebuild_editors()


# --- Geführter Einstieg ----------------------------------------------------------

## Schmale Zeile über den Skills: „Schritt n von m“, ein Satz, ein Knopf.
## Sie nimmt sich nie selbst den Fokus; der Knopf ist per WASD erreichbar.
func _fuehrung_tafel_bauen() -> PanelContainer:
	_fuehrung_tafel = PanelContainer.new()
	_fuehrung_tafel.visible = false
	_fuehrung_tafel.set_meta(&"nicht_zuerst", true)  # nie der Start-Fokus
	var zeile := HBoxContainer.new()
	zeile.add_theme_constant_override("separation", 12)
	_fuehrung_tafel.add_child(zeile)
	_fuehrung_zaehler = Label.new()
	_fuehrung_zaehler.add_theme_color_override("font_color", UiTheme.GOLD)
	zeile.add_child(_fuehrung_zaehler)
	_fuehrung_text = Label.new()
	_fuehrung_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fuehrung_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	zeile.add_child(_fuehrung_text)
	_fuehrung_knopf = Button.new()
	_fuehrung_knopf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fuehrung_knopf.pressed.connect(_fuehrung_beenden)
	zeile.add_child(_fuehrung_knopf)
	return _fuehrung_tafel


func _fuehrung_starten() -> void:
	if FUEHRUNG_MERKER in GameState.hints_seen:
		return
	_fuehrung_held = _selected
	_fuehrung_slot = _fuehrung_ziel(_selected)
	_fuehrung_aktualisieren()


## Ziel-Slot: der erste leere; sonst (Führung beim letzten Besuch begonnen)
## der erste hinter Slot 1, in dem bisher nur eine Quelle steckt. -1 = keiner.
static func _fuehrung_ziel(held: Combatant) -> int:
	var anzahl := mini(held.skills.size(), held.skill_slots())
	for i in anzahl:
		if held.skills[i].blocks.is_empty():
			return i
	for i in range(1, anzahl):
		if held.skills[i].blocks.all(func(b: SkillBlock) -> bool: return b is SourceBlock):
			return i
	return -1


## Der Schritt, der für den Ziel-Slot jetzt ansteht (0 = nichts zu führen):
## 1 Slot wählen, 2 Quelle, 3 Feuer, 4 fertig.
func _fuehrung_schritt_jetzt() -> int:
	var held := _fuehrung_held
	var feuer := BlockLibrary.get_block(&"elem_fire")
	if feuer == null or _fuehrung_slot < 0 \
			or _fuehrung_slot >= mini(held.skills.size(), held.skill_slots()):
		return 0
	var skill: Skill = held.skills[_fuehrung_slot]
	if skill.blocks.any(func(b: SkillBlock) -> bool: return b is ElementBlock):
		# Mit Element gebaut (Feuer oder ein anderes): fertig, wenn er einsetzbar ist.
		return FUEHRUNG_SCHRITTE if KlotzKette.werkstatt_fehler(skill, held).is_empty() \
			and skill.usable_with_weapon(held) else 0
	if not GameState.is_block_unlocked(feuer, held.level, held):
		return 0
	var schritt := 3
	if skill.get_sources().is_empty():
		var quelle_frei := BlockLibrary.all_blocks().any(func(b: SkillBlock) -> bool:
			return b is SourceBlock and GameState.is_block_unlocked(b, held.level, held))
		if not skill.blocks.is_empty() or not quelle_frei:
			return 0
		schritt = 2
	elif not KlotzKette.passt_einfuegen(skill, KlotzKette.einfuege_index(skill, feuer), feuer, held).is_empty():
		return 0  # Feuer passt an diesen Bau nicht
	return schritt if _aktiv_index == _fuehrung_slot else 1


static func _fuehrung_satz(schritt: int, slot_nummer: int) -> String:
	match schritt:
		1: return Loc.pick("Wähle oben rechts Slot %d für deinen neuen Skill.",
			"Select slot %d at the top right for your new skill.") % slot_nummer
		2: return Loc.pick("Setze eine Quelle ein: Reiter „Quelle“, dann Klick oder E auf einen Klotz.",
			"Add a source: tab \"Source\", then click a block or press E on it.")
		3: return Loc.pick("Setze das Element Feuer ein (Reiter „Element“). Viele Gegner der ersten Ebenen sind gegen Feuer schwach.",
			"Add the fire element (tab \"Element\"). Many enemies on the first floors are weak to fire.")
		4: return Loc.pick("Fertig. Im Kampf steht der Skill unter „Skills“ zur Wahl.",
			"Done. In battle the skill is available under \"Skills\".")
	return ""


## Nach jeder Änderung (_refresh_editors): Schritt aus dem Zustand ablesen.
func _fuehrung_aktualisieren() -> void:
	if _fuehrung_held == null or _fuehrung_tafel == null:
		return
	if _fuehrung_schritt == FUEHRUNG_SCHRITTE:
		return  # Abschluss steht, bis „Schließen“ gedrückt wird
	if _selected != _fuehrung_held:
		_fuehrung_tafel.visible = false  # anderer Held: Pause, kein Ende
		return
	_fuehrung_schritt = _fuehrung_schritt_jetzt()
	if _fuehrung_schritt == 0:
		_fuehrung_beenden()
		return
	if _fuehrung_schritt == FUEHRUNG_SCHRITTE:
		GameState.first_time(FUEHRUNG_MERKER)  # gebaut: kommt nicht wieder
	_fuehrung_zaehler.text = Loc.pick("Schritt %d von %d", "Step %d of %d") % [_fuehrung_schritt, FUEHRUNG_SCHRITTE]
	_fuehrung_text.text = _fuehrung_satz(_fuehrung_schritt, _fuehrung_slot + 1)
	_fuehrung_knopf.text = Loc.pick("Schließen", "Close") if _fuehrung_schritt == FUEHRUNG_SCHRITTE \
		else Loc.pick("Überspringen", "Skip")
	_fuehrung_tafel.visible = true


## Ende für diesen Spielstand: „Überspringen“, „Schließen“ oder nichts zu
## führen. Lag der Fokus auf dem Knopf der Tafel, geht er an die Sockel.
func _fuehrung_beenden() -> void:
	GameState.first_time(FUEHRUNG_MERKER)
	_fuehrung_held = null
	_fuehrung_schritt = 0
	var hatte_fokus := _fuehrung_knopf.has_focus()
	_fuehrung_tafel.visible = false
	if not hatte_fokus or _editors.is_empty():
		return
	var sockel: Array = _editors[clampi(_aktiv_index, 0, _editors.size() - 1)]["sockets"]
	if not sockel.is_empty() and is_instance_valid(sockel[0]):
		(sockel[0] as Control).grab_focus()


# --- Skill-Test ----------------------------------------------------------------
# Probiert den Skill in einem simulierten Kampf aus, damit der Spieler prüfen
# kann, ob sein Bau das tut, was er sich vorstellt: Schaden gegen Puppen mit
# und ohne Rüstung, DoTs, Buffs/Heilung auf die Party, Schutzwall etc.

func _run_skill_test(skill: Skill) -> void:
	_test_log.text = ""
	if not skill.is_valid(_selected):
		_append_test(Loc.pick("%s ist noch nicht einsatzbereit — siehe Hinweis am Skill.",
			"%s is not ready yet — see the note on the skill.") % skill.display_name)
		return
	_append_test("=== Test: %s (%s) ===" % [skill.display_name, _selected.display_name])
	_append_test(Loc.pick("MP-Kosten für %s: %d", "MP cost for %s: %d") % [_selected.display_name, skill.get_mp_cost(_selected)])

	match skill.get_form():
		Enums.SkillForm.SINGLE, Enums.SkillForm.AOE:
			_test_offensive(skill, false)
			_test_offensive(skill, true)
		Enums.SkillForm.ALLY, Enums.SkillForm.AURA, Enums.SkillForm.SELF:
			_test_supportive(skill)
		Enums.SkillForm.SUMMON:
			_test_summon(skill)


## Beschwörungs-Test: zeigt, welche Kreatur mit welchen Werten erscheint.
func _test_summon(skill: Skill) -> void:
	var caster := _clone_for_test(_selected)
	var dummy := _make_dummy(false)
	var battle := _make_test_battle([caster], [dummy])
	var lines: Array[String] = []
	battle.log_line.connect(func(text: String) -> void: lines.append(text))
	battle.use_skill(caster, skill, null)
	_append_test(Loc.pick("— Beschwörung —", "— Summon —"))
	for line in WerkstattLogik.ohne_einsatz_zeile(lines, caster, skill):
		_append_test("  " + line)
	for ally in battle.players:
		if ally.is_summon:
			var damage_note := Loc.pick("%d Waffenschaden", "%d weapon damage") % ally.innate_weapon_damage \
				if ally.innate_weapon_damage > 0 \
				else Loc.pick("%d Zauberschaden", "%d spell damage") % ally.innate_spell_damage
			_append_test(Loc.pick("  Werte: %d HP · %s · %s", "  Stats: %d HP · %s · %s")
				% [ally.max_hp, damage_note, Loc.anzahl(ally.summon_turns_left, "Zug", "Züge", "turn", "turns")])
			_append_status_list(ally, Loc.pick("  Status auf der Beschwörung", "  Status on the summon"))


## Offensiv-Test gegen eine Trainingspuppe (wahlweise gepanzert).
func _test_offensive(skill: Skill, armored: bool) -> void:
	var caster := _clone_for_test(_selected)
	var dummy := _make_dummy(armored)
	var battle := _make_test_battle([caster], [dummy])
	var lines: Array[String] = []
	battle.log_line.connect(func(text: String) -> void: lines.append(text))

	var hp_before := dummy.hp
	battle.use_skill(caster, skill, dummy)
	_append_test(Loc.pick("— Gegen %s —", "— Against %s —") % dummy.display_name)
	for line in WerkstattLogik.ohne_einsatz_zeile(lines, caster, skill):
		_append_test("  " + line)
	var direct := hp_before - dummy.hp
	var summary := Loc.pick("  Direktschaden: %d", "  Direct damage: %d") % direct
	var dot_total := ueber_zeit(dummy.statuses)
	if dot_total > 0:
		summary += Loc.pick("  ·  dazu ≈ %d Schaden über Zeit", "  ·  plus ≈ %d damage over time") % dot_total
	_append_test(summary)
	var gezaehlt := ueber_zeit_hinweis(dummy.statuses)
	if not gezaehlt.is_empty():
		_append_test("  " + gezaehlt)
	_append_status_list(dummy, Loc.pick("  Status auf dem Ziel", "  Status on the target"))


## Züge, die Gift und Blutung in der Schätzung zählen: sie bleiben bis zur
## Kur, eine Gesamtsumme haben sie nicht.
const UEBER_ZEIT_ZUEGE := 3


## Schätzung „Schaden über Zeit“ aus den stapelnden Zuständen eines Ziels —
## EINE Formel für Test-Protokoll und Vorschauzeile. (Das Protokoll rechnete
## Stacks × Runden; stapelnde Zustände haben turns = −1, die Summe erschien
## deshalb nie, und Blutung fehlte.) Brand: alle Ticks, bis er erlischt
## (Schaden = Stacks, danach halbiert). Gift und Blutung: UEBER_ZEIT_ZUEGE
## Ticks mit allen Stacks. Der Tick-Deckel (Battle.DOT_DECKEL_PROZENT der
## Max-HP des Ziels) zählt hier nicht: an der Puppe mit ihren wenigen HP
## griffe er fast immer und sagte nichts über echte Gegner — das Protokoll
## nennt ihn stattdessen (ueber_zeit_hinweis).
static func ueber_zeit(statuses: Array) -> int:
	var summe := 0
	for entry in statuses:
		var stacks := int(entry["potency"])
		match entry["status"]:
			Enums.Status.BURN:
				while stacks >= 1:
					summe += stacks
					stacks = int(stacks / 2.0)
			Enums.Status.POISON_DOT, Enums.Status.BLEED:
				summe += stacks * UEBER_ZEIT_ZUEGE
	return summe


## Was die Summe aus ueber_zeit zählt, als Zeile fürs Protokoll ("" = kein
## stapelnder Zustand am Ziel).
static func ueber_zeit_hinweis(statuses: Array) -> String:
	var teile: Array[String] = []
	var bleibend: Array[String] = []
	for entry in statuses:
		match entry["status"]:
			Enums.Status.BURN:
				teile.append(Loc.pick("Brand, bis er erlischt", "burn until it dies out"))
			Enums.Status.POISON_DOT, Enums.Status.BLEED:
				bleibend.append(Battle.status_display_name(entry["status"]))
	if not bleibend.is_empty():
		teile.append(Loc.pick("%s über %d Züge mit allen Stacks; der Deckel im Kampf (je Zug höchstens %d %% der Max-HP des Ziels) ist nicht eingerechnet",
			"%s over %d turns at full stacks; the in-combat cap (at most %d%% of the target's max HP per turn) is not included")
			% ["/".join(bleibend), UEBER_ZEIT_ZUEGE, roundi(Battle.DOT_DECKEL_PROZENT)])
	if teile.is_empty():
		return ""
	return Loc.pick("Über Zeit gezählt: %s", "Counted over time: %s") % "; ".join(teile)


## Support-Test: Wirkung auf die eigene Party (Buffs, Heilung, Wiederbelebung).
func _test_supportive(skill: Skill) -> void:
	var caster := _clone_for_test(_selected)
	var ally := _make_dummy(false)
	ally.display_name = Loc.pick("Verbündeter", "Ally")
	ally.is_player = true
	ally.hp = roundi(ally.max_hp * 0.5)
	ally.mp = 0
	# Bei Wiederbelebungs-Skills liegt der Verbündete am Boden.
	var has_revive := false
	for effect in skill.get_effect_blocks():
		if effect.status == Enums.Status.REVIVE:
			has_revive = true
	if has_revive:
		ally.hp = 0
	var enemy := _make_dummy(false)
	var battle := _make_test_battle([caster, ally], [enemy])
	var lines: Array[String] = []
	battle.log_line.connect(func(text: String) -> void: lines.append(text))

	var ally_hp_before := ally.hp
	var ally_mp_before := ally.mp
	battle.use_skill(caster, skill, null)
	_append_test(Loc.pick("— Wirkung auf die Party (Verbündeter mit halben HP) —",
		"— Effect on the party (ally at half HP) —"))
	for line in WerkstattLogik.ohne_einsatz_zeile(lines, caster, skill):
		_append_test("  " + line)
	if ally.hp != ally_hp_before:
		_append_test(Loc.pick("  %s: %+d HP (jetzt %d/%d)", "  %s: %+d HP (now %d/%d)")
			% [ally.display_name, ally.hp - ally_hp_before, ally.hp, ally.max_hp])
	if ally.mp != ally_mp_before:
		_append_test("  %s: %+d MP" % [ally.display_name, ally.mp - ally_mp_before])
	_append_status_list(caster, Loc.pick("  Status auf %s", "  Status on %s") % caster.display_name)
	_append_status_list(ally, Loc.pick("  Status auf dem Verbündeten", "  Status on the ally"))

	# Einen Zug simulieren, damit Regeneration/Mana-Fluss sichtbar ticken.
	if ally.is_alive() and not ally.statuses.is_empty():
		lines.clear()
		while true:
			var actor := battle.next_turn()
			if actor == ally or actor == null:
				break
		if not lines.is_empty():
			_append_test(Loc.pick("  Nächster Zug des Verbündeten:", "  The ally's next turn:"))
			for line in lines:
				_append_test("    " + line)


## Wie ein stapelnder Zustand endet — EIN Wortlaut für Test-Protokoll und
## Klotz-Beschreibung. Der Brand halbiert seine Stacks nach jedem Tick und
## erlischt von selbst; Gift und Blutung bleiben.
static func _stapel_ende(status: Enums.Status) -> String:
	if status == Enums.Status.BURN:
		return Loc.pick("halbiert sich je Zug", "halves every turn")
	return Loc.pick("bis zur Kur", "until cured")


func _append_status_list(target: Combatant, prefix: String) -> void:
	if target.statuses.is_empty():
		return
	var parts: Array[String] = []
	for entry in target.statuses:
		# Brand, Gift und Blutung haben keine Rundenzahl (turns = −1, hier
		# stand „für -1 Runden“): Stacks wie im Kampf, dazu wie sie enden.
		if entry["status"] in Combatant.STACKING_STATUSES:
			parts.append("%s (%s)" % [Battle.status_label(entry), _stapel_ende(entry["status"])])
			continue
		var text := Battle.status_display_name(entry["status"])
		if entry["potency"] > 0:
			text += " (%d)" % entry["potency"]
		text += Loc.pick(" für %s", " for %s") % Loc.anzahl(entry["turns"], "Runde", "Runden", "round", "rounds")
		parts.append(text)
	_append_test("%s: %s" % [prefix, ", ".join(parts)])


func _append_test(text: String) -> void:
	_test_log.append_text(text + "\n")


static func _clone_for_test(source: Combatant) -> Combatant:
	var copy := Combatant.create(source.display_name, source.stats.duplicated(), true)
	copy.level = source.level
	copy.peak_level = source.peak_level
	copy.rebirths = source.rebirths
	copy.weapon_invest = source.weapon_invest.duplicate()  # Trainings-Boni zählen mit
	copy.equipment = source.equipment.duplicate()
	copy.recompute_derived()
	copy.hp = copy.max_hp
	copy.mp = 999999  # Kosten sollen den Test nicht blockieren
	return copy


static func _make_dummy(armored: bool) -> Combatant:
	var stats := StatBlock.new()
	stats.vitality = 100
	var dummy := Combatant.create(
		Loc.pick("Trainingspuppe (gepanzert)", "Training dummy (armored)") if armored
		else Loc.pick("Trainingspuppe (ungepanzert)", "Training dummy (unarmored)"),
		stats, false)
	if armored:
		dummy.armor = 10
		dummy.magic_resist = 8
	return dummy


static func _make_test_battle(players: Array[Combatant], enemies: Array[Combatant]) -> Battle:
	var battle := Battle.new()
	battle.crit_enabled = false  # deterministisches Ergebnis
	battle.rng.seed = 1
	battle.start(players, enemies)
	return battle


func _select_character(member: Combatant) -> void:
	_selected = member
	_rebuild_all()


# --- UI-Aufbau -------------------------------------------------------------------

func _build_layout() -> void:
	# Aus dem Dungeon geöffnet (Taste K) » zurück an dieselbe Stelle.
	# Sonst zurück in die Stadt (das alte Hub leitet weiter; Co-op-Gäste: Menü).
	var ziel := Loc.pick("Dungeon", "Dungeon") if not GameState.ui_return_scene.is_empty() \
		else Loc.pick("Stadt", "Town")  # auch Co-op-Gäste landen in der Stadt
	var b := Bildschirm.bauen(self, Loc.pick("Skill-Werkstatt", "Skill workshop"), &"lager", _zurueck, ziel)
	b.zurueck.tooltip_text = Loc.pick("Zurück (Esc / %s)", "Back (Esc / %s)") % Settings.key_name(&"open_workshop")
	_gold_label = b.info("")
	_training_knopf = Button.new()
	_training_knopf.pressed.connect(func() -> void:
		Blende.zu("res://scenes/workshop/training.tscn", Blende.Art.MENUE))
	b.kopf_info.add_child(_training_knopf)
	var main := b.inhalt
	main.add_theme_constant_override("separation", 8)

	# Helden links, rechts die Slot-Leiste: alle Skills auf einen Blick
	# (Icon, Nummer, Status) — ein Klick holt den Slot in die Bearbeitung.
	var kopf := HBoxContainer.new()
	kopf.add_theme_constant_override("separation", 12)
	main.add_child(kopf)
	_char_bar = HBoxContainer.new()
	_char_bar.add_theme_constant_override("separation", 8)
	# Bricht die Slot-Leiste um (viele Slots), bleiben die Heldenknöpfe normal hoch.
	_char_bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	kopf.add_child(_char_bar)

	_slot_leiste = HFlowContainer.new()
	_slot_leiste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_leiste.alignment = FlowContainer.ALIGNMENT_END
	_slot_leiste.add_theme_constant_override("h_separation", 4)
	_slot_leiste.add_theme_constant_override("v_separation", 4)
	kopf.add_child(_slot_leiste)

	main.add_child(_fuehrung_tafel_bauen())

	# Hauptbereich: oben die Skills (Ziel), darunter die Bibliothek (Quelle) —
	# Klötze wandern von unten nach oben in die Sockel.
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	main.add_child(body)

	var editor_scroll := ScrollContainer.new()
	_editor_scroll = editor_scroll
	editor_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Genau ein ganzer Skill hoch (_skill_hoehe_setzen), die Bibliothek nimmt den Rest.
	editor_scroll.size_flags_vertical = Control.SIZE_FILL
	editor_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	editor_scroll.follow_focus = true  # Tastatur: Slot/Sockel im Fokus bleibt im Bild
	body.add_child(editor_scroll)
	_editor_list = VBoxContainer.new()
	_editor_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_editor_list.add_theme_constant_override("separation", 10)
	editor_scroll.add_child(_editor_list)

	var unten := VBoxContainer.new()
	unten.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unten.size_flags_vertical = Control.SIZE_EXPAND_FILL
	unten.add_theme_constant_override("separation", 6)
	body.add_child(unten)
	# Reiter: Alle | je Kategorie einer (kurze Listen statt einer langen) |
	# Rezeptbuch (gespeicherte Bauten); rechts Suche über alle Klötze.
	# Bricht um, wenn die Oberfläche größer gestellt ist (Optionen).
	var bib_kopf := HFlowContainer.new()
	bib_kopf.add_theme_constant_override("h_separation", 6)
	bib_kopf.add_theme_constant_override("v_separation", 6)
	unten.add_child(bib_kopf)
	_tab_bausteine = Button.new()
	_tab_bausteine.text = Loc.pick("Alle", "All")
	_tab_bausteine.pressed.connect(_kategorie_waehlen.bind(ALLE))
	bib_kopf.add_child(_tab_bausteine)
	_kat_tabs.clear()
	for k in _kategorien().size():
		var tab := Button.new()
		tab.pressed.connect(_kategorie_waehlen.bind(k))
		bib_kopf.add_child(tab)
		_kat_tabs.append(tab)
	var trenner := VSeparator.new()
	bib_kopf.add_child(trenner)
	_tab_buch = Button.new()
	_tab_buch.tooltip_text = Loc.pick("Deine gespeicherten Bauten — beliebig viele. In den Kampf gehen nur die Skills in den Slots.",
		"Your saved builds — as many as you like. Only the skills in the slots go into battle.")
	_tab_buch.pressed.connect(_rechts_zeigen.bind(&"buch"))
	bib_kopf.add_child(_tab_buch)
	var luecke := Control.new()
	luecke.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bib_kopf.add_child(luecke)
	_suche = LineEdit.new()
	_suche.placeholder_text = Loc.pick("Suchen (alle Klötze)", "Search (all blocks)")
	_suche.custom_minimum_size = Vector2(190, 0)
	_suche.clear_button_enabled = true
	# Nur per Klick: WASD-Navigation soll nicht im Suchfeld hängen bleiben.
	_suche.focus_mode = Control.FOCUS_CLICK
	_suche.text_changed.connect(func(_text: String) -> void: _rebuild_library())
	bib_kopf.add_child(_suche)
	_filter = CheckButton.new()
	_filter.text = Loc.pick("Gesperrte zeigen", "Show locked")
	_filter.button_pressed = _gesperrte_zeigen
	_filter.toggled.connect(func(an: bool) -> void:
		_gesperrte_zeigen = an
		_rebuild_library())
	bib_kopf.add_child(_filter)
	var library_scroll := ScrollContainer.new()
	Bildschirm.kanten(library_scroll)
	library_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	library_scroll.custom_minimum_size.y = BIBLIOTHEK_MIN_HOEHE  # auch in der scrollenden Seite
	library_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	library_scroll.follow_focus = true
	unten.add_child(library_scroll)
	_library_list = VBoxContainer.new()
	_library_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_library_list.add_theme_constant_override("separation", 5)
	library_scroll.add_child(_library_list)

	var hint := Label.new()
	hint.text = Loc.pick("Klick/E: Klotz rückt an seine Stelle · Ziehen: auf einen Sockel · Rechtsklick/E: Sockel leeren · Kerben: oben eckig Waffe, Mitte rund Zauber, unten spitz Körper · ◆ einer je Gruppe · ★ ein Kern je Skill",
		"Click/E: block moves to its place · drag: onto a socket · right-click/E: clear socket · notches: top square weapon, middle round spell, bottom pointed body · ◆ one per group · ★ one core per skill")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = UiTheme.BLASS
	hint.add_theme_font_size_override("font_size", 12)
	hint.visible = not Bildschirm.ist_niedrig(self)  # Platz geht an die Klötze
	main.add_child(hint)

	_test_log = RichTextLabel.new()
	_test_log.custom_minimum_size = Vector2(0, TEST_LOG_HOEHE)
	_test_log.scroll_following = true
	_test_log.add_theme_stylebox_override("normal", UiTheme.glas_tafel())
	_test_log.text = Loc.pick("Skill-Test: \"Testen\" zeigt ausführlich, was ein Skill gegen Trainingspuppen tut.",
		"Skill test: \"Test\" shows in detail what a skill does against training dummies.")
	main.add_child(_test_log)


func _rebuild_all() -> void:
	_gold_label.text = "Gold: %d" % GameState.gold
	_training_knopf.text = _training_text(_selected)
	_rebuild_char_bar()
	_rebuild_editors()
	_rebuild_library()


## Knopf zum Waffen-Training mit den freien Skillpunkten des gewählten Helden.
static func _training_text(held: Combatant) -> String:
	if held.skill_points <= 0:
		return Loc.pick("Waffen-Training »", "Weapon training »")
	return Loc.pick("Waffen-Training (%d frei) »", "Weapon training (%d free) »") % held.skill_points


func _rebuild_char_bar() -> void:
	for child in _char_bar.get_children():
		child.queue_free()
	for member in GameState.eigene_helden():  # Gast-Helden gehören dem Gast
		var button := Button.new()
		button.text = "%s (Lv. %d)" % [member.display_name, member.level]
		button.icon = _studio.textur(FigurenBau.schluessel_fuer(member),
			func() -> Node3D: return FigurenBau.held_aus(member))
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 30)
		UiTheme.als_aktiv(button, member == _selected)
		button.pressed.connect(func() -> void:
			_aktiv_index = 0
			_select_character(member))
		_char_bar.add_child(button)


func _rebuild_editors() -> void:
	for child in _editor_list.get_children():
		child.queue_free()
	_editors.clear()

	# Skill-Liste auf Slot-Anzahl auffüllen (+1 Slot alle 5 Level).
	while _selected.skills.size() < _selected.skill_slots():
		var empty := Skill.new()
		empty.display_name = Loc.pick("Neuer Skill", "New skill")
		empty.name_key = Skill.NAME_NEU
		_selected.skills.append(empty)

	# Genau ein Editor pro freigeschaltetem Slot, dazu ein Knopf in der Slot-Leiste.
	_aktiv_index = clampi(_aktiv_index, 0, _selected.skill_slots() - 1)
	for child in _slot_leiste.get_children():
		child.queue_free()
	_slot_knoepfe.clear()
	var titel := Label.new()
	titel.text = Loc.pick("Skills", "Skills")
	titel.modulate = UiTheme.BLASS
	titel.custom_minimum_size = Vector2(0, 38)
	titel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_slot_leiste.add_child(titel)
	for i in _selected.skill_slots():
		_editor_list.add_child(_make_skill_editor(_selected.skills[i], i))
		var knopf := _slot_knopf(i)
		_slot_leiste.add_child(knopf)
		_slot_knoepfe.append(knopf)
	_refresh_editors()


## Knopf der Slot-Leiste: Nummer + Icon des Skills; Klick wählt den Slot und
## holt ihn ins Bild.
## Ab so vielen Slots zeigt die Leiste nur Nummer und Statusfarbe (kein Icon),
## damit sie neben den Helden in eine Zeile passt.
const SLOTS_KOMPAKT_AB := 9


func _slot_knopf(i: int) -> Button:
	var knopf := Button.new()
	knopf.text = str(i + 1)
	var kompakt := _selected.skill_slots() >= SLOTS_KOMPAKT_AB
	knopf.custom_minimum_size = Vector2(40 if kompakt else 52, 38)
	knopf.expand_icon = true
	knopf.add_theme_constant_override("icon_max_width", 24)
	knopf.set_meta(&"kompakt", kompakt)
	knopf.pressed.connect(_slot_zeigen.bind(i))
	return knopf


## Slot i wird Ziel und steht oben in der Skill-Liste — ein Bild später, wenn
## Rahmen (aktiv/inaktiv) und Skill-Höhe neu gesetzt sind.
func _slot_zeigen(i: int) -> void:
	if i >= _editors.size():
		return
	var panel: Control = _editors[i]["panel"]
	aktiv_waehlen(_editors[i]["skill"])
	await get_tree().process_frame
	if is_instance_valid(panel) and panel.is_inside_tree():
		_editor_scroll.scroll_vertical = int(panel.position.y)


## Slot-Leiste: Icon (letzter Klotz), Status-Farbe, aktiver Slot hervorgehoben.
func _slot_leiste_aktualisieren() -> void:
	for i in mini(_slot_knoepfe.size(), _editors.size()):
		var knopf := _slot_knoepfe[i]
		var skill: Skill = _editors[i]["skill"]
		knopf.icon = KlotzIcons.textur(_studio, skill.blocks.back()) \
			if not skill.blocks.is_empty() and not knopf.get_meta(&"kompakt", false) else null
		var grund := KlotzKette.werkstatt_fehler(skill, _selected)
		var farbe := UiTheme.BLASS
		var status := Loc.pick("leer", "empty")
		if not skill.blocks.is_empty():
			if not grund.is_empty():
				farbe = UiTheme.ACHTUNG
				status = grund
			elif skill.usable_with_weapon(_selected):
				farbe = UiTheme.GUT
				status = Loc.pick("einsatzbereit", "ready")
			else:
				farbe = UiTheme.ACHTUNG
				status = Loc.pick("braucht %s", "needs %s") % BlockLibrary.families_label(skill.required_weapon_families())
		knopf.add_theme_color_override("font_color", farbe)
		knopf.add_theme_color_override("font_focus_color", farbe)
		knopf.add_theme_color_override("font_hover_color", farbe)
		knopf.tooltip_text = "Slot %d: %s\n%s" % [i + 1, skill.display_name, status]
		UiTheme.als_aktiv(knopf, i == _aktiv_index)


## Die Skill-Liste oben ist so hoch wie der höchste einzelne Skill — mehr
## braucht das Ziel nicht, der Platz geht an die Bibliothek darunter.
func _skill_hoehe_setzen() -> void:
	var hoehe := 0.0
	for editor in _editors:
		var panel: Control = editor["panel"]
		if is_instance_valid(panel):
			hoehe = maxf(hoehe, panel.get_combined_minimum_size().y)
	_editor_scroll.custom_minimum_size.y = hoehe


func _make_skill_editor(skill: Skill, slot_index: int) -> Control:
	var panel := PanelContainer.new()
	panel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			aktiv_waehlen(skill))
	panel.set_meta(&"ki_text", func() -> String:
		return "" if _editors.size() < 2 else Loc.pick("Slot %d bearbeiten", "Edit slot %d") % (slot_index + 1))
	panel.set_meta(&"ki_klick", func() -> void: aktiv_waehlen(skill))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	var slot_label := Label.new()
	slot_label.text = "Slot %d" % (slot_index + 1)
	slot_label.modulate = UiTheme.BLASS
	head.add_child(slot_label)
	var name_edit := LineEdit.new()
	name_edit.text = skill.display_name
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(text: String) -> void:
		skill.display_name = text  # eigener Name: löscht name_key, bleibt beim Sprachwechsel
		_geaendert = true)
	head.add_child(name_edit)
	var cost_label := Label.new()
	cost_label.add_theme_color_override("font_color", UiTheme.GOLD)
	cost_label.add_theme_font_size_override("font_size", 16)
	head.add_child(cost_label)

	# Vorlagen als Menü (Text bleibt "Vorlage ▾" — nichts wirkt vorausgewählt).
	var vorlagen := MenuButton.new()
	vorlagen.text = Loc.pick("Vorlage ▾", "Template ▾")
	vorlagen.flat = false
	var angebot := _vorlagen_fuer_helden()
	for i in angebot.size():
		var vorlage: Skill = angebot[i]
		vorlagen.get_popup().add_icon_item(KlotzIcons.textur(_studio, vorlage.blocks.back()), vorlage.display_name, i)
	vorlagen.get_popup().add_theme_constant_override("icon_max_width", 26)
	vorlagen.disabled = angebot.is_empty()
	vorlagen.tooltip_text = Loc.pick("Fertige Rezepte aus deinen freigeschalteten Klötzen — ersetzt diesen Slot.",
		"Ready-made recipes from your unlocked blocks — replaces this slot.")
	vorlagen.get_popup().id_pressed.connect(func(id: int) -> void:
		_vorlage_anwenden(skill, angebot[id]))
	head.add_child(vorlagen)

	var reparieren := Button.new()
	reparieren.text = Loc.pick("Reparieren", "Repair")
	reparieren.tooltip_text = Loc.pick("Entfernt doppelte und unverträgliche Klötze und alles über der Sockelzahl — der erste passende Klotz bleibt.",
		"Removes duplicate and conflicting blocks and anything beyond the socket count — the first fitting block stays.")
	reparieren.pressed.connect(func() -> void: _reparieren(skill))
	head.add_child(reparieren)

	var ins_buch := Button.new()
	ins_buch.text = Loc.pick("Ins Buch", "To book")
	ins_buch.tooltip_text = Loc.pick("Speichert eine Kopie dieses Baus im Rezeptbuch — so kannst du im Slot weiterbasteln und später zurücktauschen.",
		"Saves a copy of this build in the recipe book — keep tinkering in the slot and swap back later.")
	ins_buch.pressed.connect(func() -> void:
		if WerkstattLogik.ins_buch(_selected, skill):
			_geaendert = true
			_test_log.text = Loc.pick("„%s“ liegt jetzt im Rezeptbuch.", "\"%s\" is now in the recipe book.") % skill.display_name
		else:
			_test_log.text = Loc.pick("Schon im Rezeptbuch (oder leer).", "Already in the recipe book (or empty).")
		_tabs_aktualisieren()
		if _rechts_modus == &"buch":
			_rebuild_library())
	head.add_child(ins_buch)

	var test_button := Button.new()
	test_button.text = Loc.pick("Testen", "Test")
	test_button.tooltip_text = Loc.pick("Probiert den Skill gegen Trainingspuppen aus:\nSchaden, DoTs, Buffs, Heilung — ohne Risiko.",
		"Tries the skill against training dummies:\ndamage, DoTs, buffs, healing — risk-free.")
	test_button.pressed.connect(_run_skill_test.bind(skill))
	head.add_child(test_button)

	# Sockel links, Status und Vorschau rechts daneben — spart die Zeilen
	# darunter, die Bibliothek bekommt mehr Platz (viele Sockel, hohe Level).
	var mitte := HBoxContainer.new()
	mitte.add_theme_constant_override("separation", 16)
	box.add_child(mitte)
	var socket_row := HBoxContainer.new()
	# Die Nase eines Teils greift in die Kerbe des nächsten.
	socket_row.add_theme_constant_override("separation", -int(KlotzKette.NASE) + 1)
	socket_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	mitte.add_child(socket_row)
	var infos := VBoxContainer.new()
	infos.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	infos.alignment = BoxContainer.ALIGNMENT_CENTER
	infos.add_theme_constant_override("separation", 4)
	mitte.add_child(infos)
	var sockets: Array = []
	for i in maxi(_selected.block_sockets(), skill.blocks.size()):
		var socket := SocketSlot.new(self, skill, i)
		socket_row.add_child(socket)
		sockets.append(socket)
	var naechster := CharacterDef.next_socket_level(maxi(_selected.level, _selected.peak_level))
	if naechster > 0:
		socket_row.add_child(_naechster_sockel(naechster))

	var valid_label := Label.new()
	valid_label.add_theme_font_size_override("font_size", 12)
	valid_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	infos.add_child(valid_label)
	var vorschau := Label.new()
	vorschau.add_theme_font_size_override("font_size", 12)
	vorschau.add_theme_color_override("font_color", VORSCHAU_FARBE)
	vorschau.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	infos.add_child(vorschau)

	_editors.append({
		"skill": skill, "panel": panel, "cost_label": cost_label,
		"valid_label": valid_label, "vorschau": vorschau, "sockets": sockets,
		"reparieren": reparieren,
	})
	return panel


## Bibliothek: freie Klötze, die an den gold umrandeten Skill passen, hell;
## die anderen abgedunkelt mit dem Grund im Tooltip (schon vor dem Ziehen).
func _bibliothek_markieren() -> void:
	if _library_list == null or _editors.is_empty() or _rechts_modus != &"bausteine":
		return
	var skill: Skill = _editors[clampi(_aktiv_index, 0, _editors.size() - 1)]["skill"]
	for karte in _library_list.find_children("*", "PanelContainer", true, false):
		if not karte is BlockCard or (karte as BlockCard).locked:
			continue
		var k := karte as BlockCard
		var grund := KlotzKette.passt_einfuegen(skill, KlotzKette.einfuege_index(skill, k.block), k.block, _selected)
		k.passt_jetzt = grund.is_empty()
		k.modulate = Color.WHITE if k.passt_jetzt else Color(Color.WHITE, 0.42)
		k.tooltip_text = k.beschreibung if k.passt_jetzt \
			else "✕ %s\n\n%s" % [grund, k.beschreibung]


## „Form, Element, Effekt oder Eigenschaft“ ab Rang r (Tooltip des leeren Platzes).
func _kette_rest_text(r: int) -> String:
	var namen: Array[String] = []
	for i in range(r, 5):
		namen.append(Skill.rang_name(i))
	return ", ".join(namen)


## Gesperrte Kachel hinter den Sockeln: ab welchem Level der nächste kommt.
func _naechster_sockel(level: int) -> Control:
	var kachel := PanelContainer.new()
	kachel.custom_minimum_size = Vector2(84, 92)
	kachel.modulate = UiTheme.INAKTIV
	kachel.mouse_filter = Control.MOUSE_FILTER_PASS
	kachel.tooltip_text = Loc.pick("Nächster Sockel ab Level %d", "Next socket at level %d") % level
	kachel.set_meta(&"naechster_sockel", level)
	var text := Label.new()
	text.text = Loc.pick("+1 Sockel\nab Lv. %d", "+1 socket\nat lv. %d") % level
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kachel.add_child(text)
	return kachel


## Aktualisiert Sockel, Kosten, Gültigkeit und Vorschau ohne Neuaufbau.
## Beim Ziehen färbt jeder Sockel grün (passt) oder rot (mit Grund).
func _refresh_editors() -> void:
	for i in _editors.size():
		var editor: Dictionary = _editors[i]
		var skill: Skill = editor["skill"]
		KampfUi.aktiv_setzen(editor["panel"], i == _aktiv_index)
		var kette := KlotzKette.ketten_typen(skill)
		for socket: SocketSlot in editor["sockets"]:
			var belegt := socket.index < skill.blocks.size()
			socket.gestrichelt = false
			if belegt:
				var block: SkillBlock = skill.blocks[socket.index]
				socket.icon.texture = KlotzIcons.textur(_studio, block)
				socket.label.text = _block_badge(block) + _block_short_name(block)
				socket.label.modulate = _category_color(block)
				socket.tooltip_text = _block_description(block)
				socket.links = [] if block is SourceBlock else KlotzKette.quelle_typen(block)
				socket.rechts = kette
				socket.rand = _category_color(block)
				socket.fuellung = Stil3D.PAL["ui_holz_tief"].lerp(_category_color(block), 0.22)
			else:
				# Der nächste freie Platz zeigt, was jetzt kommt: Startkante
				# (Quelle) oder die Kerbe der Kette; weitere Plätze nur blass.
				var naechster := socket.index == skill.blocks.size()
				socket.icon.texture = null
				socket.links = kette if naechster else []
				socket.rechts = []
				socket.gestrichelt = true
				socket.fuellung = Color.TRANSPARENT
				socket.rand = Color(UiTheme.GOLD, 0.8) if naechster else Color(UiTheme.BLASS, 0.5)
				if naechster:
					var r := KlotzKette.naechster_rang(skill)
					# Nach einer Quelle käme höchstens noch eine zweite (Waffe +
					# Zauber) — die Beschriftung nennt die nächste neue Stufe.
					socket.label.text = Skill.rang_name(0) if skill.blocks.is_empty() \
						else Loc.pick("ab %s", "from %s") % Skill.rang_name(maxi(r, 1))
					socket.label.modulate = UiTheme.GOLD
					socket.tooltip_text = Loc.pick("Nächster Platz der Kette: %s",
						"Next place in the chain: %s") % _kette_rest_text(r)
				else:
					socket.label.text = Loc.pick("· leer ·", "· empty ·")
					socket.label.modulate = UiTheme.BLASS
					socket.tooltip_text = ""
			socket.queue_redraw()
			var ueber_limit := socket.index >= _selected.block_sockets()
			socket.modulate = UiTheme.SCHLECHT if ueber_limit \
				else (Color.WHITE if belegt else UiTheme.BLASS)
			if _ziehen != null and not ueber_limit and socket.index <= skill.blocks.size():
				var grund := passt(skill, socket.index, _ziehen)
				socket.modulate = OK_FARBE if grund.is_empty() else NEIN_FARBE
				socket.tooltip_text = grund
		var grund := KlotzKette.werkstatt_fehler(skill, _selected)
		editor["reparieren"].visible = not grund.is_empty() and not skill.get_sources().is_empty()
		if skill.blocks.is_empty():
			editor["cost_label"].text = ""
			editor["valid_label"].text = Loc.pick("Leer — Klötze hineinziehen oder eine Vorlage wählen.",
				"Empty — drag blocks in or pick a template.")
			editor["valid_label"].modulate = UiTheme.BLASS
			editor["vorschau"].text = ""
		elif grund.is_empty():
			editor["cost_label"].text = "%d MP" % skill.get_mp_cost(_selected)
			var faktor := skill.kosten_faktor()
			var passende_waffe := skill.usable_with_weapon(_selected)
			editor["valid_label"].text = Loc.pick("✔ Einsatzbereit", "✔ Ready") if passende_waffe \
				else Loc.pick("✕ Nicht einsatzbereit", "✕ Not ready")
			if not is_equal_approx(faktor, 1.0):
				editor["valid_label"].text += Loc.pick("   ·   Kostenfaktor ×%s", "   ·   cost factor ×%s") % Loc.zahl(faktor, 2)
			if not passende_waffe:
				editor["valid_label"].text += Loc.pick("   ·   braucht %s", "   ·   needs %s") \
					% BlockLibrary.families_label(skill.required_weapon_families())
			editor["valid_label"].modulate = OK_FARBE if passende_waffe else UiTheme.ACHTUNG
			editor["vorschau"].text = _vorschau(skill)
			var boni := ItemInfo.skill_boni_text(_selected, skill)
			if not boni.is_empty():
				editor["vorschau"].text += "\n" + boni
		else:
			editor["cost_label"].text = "—"
			editor["valid_label"].text = "✕ " + grund
			editor["valid_label"].modulate = UiTheme.ACHTUNG
			editor["vorschau"].text = ""
	_slot_leiste_aktualisieren()
	_bibliothek_markieren()
	_fuehrung_aktualisieren()
	# Texte ändern die Skill-Höhe (Zeilen kommen und gehen).
	_skill_hoehe_setzen.call_deferred()


## Kurzfassung des Skill-Tests in einer Zeile: was der Skill gegen eine
## ungepanzerte Puppe bzw. auf die Party tut (ohne Krits, fester Würfel).
func _vorschau(skill: Skill) -> String:
	var caster := _clone_for_test(_selected)
	match skill.get_form():
		Enums.SkillForm.SINGLE, Enums.SkillForm.AOE:
			var dummy := _make_dummy(false)
			var battle := _make_test_battle([caster], [dummy])
			var vorher := dummy.hp
			battle.use_skill(caster, skill, dummy)
			var teile: Array[String] = [Loc.pick("≈ %d Schaden", "≈ %d damage") % (vorher - dummy.hp)]
			var zustaende: Array[String] = []
			for entry in dummy.statuses:
				if not entry["status"] in Combatant.STACKING_STATUSES:
					zustaende.append(Battle.status_display_name(entry["status"]))
			var dot := ueber_zeit(dummy.statuses)  # dieselbe Zahl wie im Test-Protokoll
			if dot > 0:
				teile.append(Loc.pick("+ ≈ %d über Zeit", "+ ≈ %d over time") % dot)
			if skill.get_form() == Enums.SkillForm.AOE:
				teile.append(Loc.pick("trifft alle Gegner", "hits all enemies"))
			if not zustaende.is_empty():
				teile.append(", ".join(zustaende))
			return Loc.pick("Vorschau: ", "Preview: ") + "  ·  ".join(teile)
		Enums.SkillForm.SUMMON:
			var battle := _make_test_battle([caster], [_make_dummy(false)])
			battle.use_skill(caster, skill, null)
			for ally in battle.players:
				if ally.is_summon:
					return Loc.pick("Vorschau: beschwört %s (%d HP, %d Züge)", "Preview: summons %s (%d HP, %d turns)") \
						% [ally.display_name, ally.max_hp, ally.summon_turns_left]
			return ""
		_:
			var ally := _make_dummy(false)
			ally.is_player = true
			ally.hp = roundi(ally.max_hp * 0.5)
			var battle := _make_test_battle([caster, ally], [_make_dummy(false)])
			var vorher := ally.hp
			battle.use_skill(caster, skill, ally)
			var teile: Array[String] = []
			if ally.hp > vorher:
				teile.append(Loc.pick("heilt ≈ %d", "heals ≈ %d") % (ally.hp - vorher))
			var ziel := ally if skill.get_form() != Enums.SkillForm.SELF else caster
			for entry in ziel.statuses:
				var text := Battle.status_display_name(entry["status"])
				if int(entry["potency"]) > 0:
					text += " %d" % int(entry["potency"])
				teile.append(text)
			if skill.get_form() == Enums.SkillForm.AURA:
				teile.append(Loc.pick("ganze Party", "whole party"))
			return Loc.pick("Vorschau: ", "Preview: ") + ("  ·  ".join(teile) if not teile.is_empty()
				else Loc.pick("keine sichtbare Wirkung", "no visible effect"))


func _rebuild_library() -> void:
	for child in _library_list.get_children():
		child.queue_free()

	_tabs_aktualisieren()
	if _rechts_modus == &"buch":
		_rebuild_buch()
		return
	_bibliothek_markieren.call_deferred()  # nach dem Aufbau: passt / passt nicht

	var suche := _suche.text.strip_edges().to_lower()
	var gezeigt := 0
	var categories := _kategorien()
	for k in categories.size():
		# Ohne Suche nur der gewählte Reiter (oder alle); die Suche geht über alle.
		if suche.is_empty() and _kategorie != ALLE and k != _kategorie:
			continue
		var category: Array = categories[k]
		var bloecke: Array[SkillBlock] = []
		var frei := 0
		for block in BlockLibrary.all_blocks():
			if category[1].call(block):
				var offen: bool = GameState.is_block_unlocked(block, _selected.level, _selected)
				if offen:
					frei += 1
				# Gesperrte Klötze fremder Waffen nicht zeigen — die Bäume
				# stehen im Waffen-Training, hier wäre es nur eine lange Liste.
				if not (offen or (_gesperrte_zeigen and not _fremde_waffe(block))):
					continue
				if not suche.is_empty() and not _passt_zur_suche(block, suche):
					continue
				bloecke.append(block)
		if not suche.is_empty() and bloecke.is_empty():
			continue
		gezeigt += bloecke.size()
		_kategorie_zeigen(category, frei, bloecke)
	if gezeigt == 0:
		var leer := Label.new()
		leer.text = Loc.pick("Kein Klotz zu „%s“.", "No block for \"%s\".") % _suche.text.strip_edges() \
			if not suche.is_empty() else Loc.pick("Keine Klötze.", "No blocks.")
		leer.modulate = UiTheme.BLASS
		_library_list.add_child(leer)


## Suche: Name oder Beschreibung enthält den Text (ohne Groß/klein).
static func _passt_zur_suche(block: SkillBlock, suche: String) -> bool:
	return block.display_name.to_lower().contains(suche) \
		or _block_description(block).to_lower().contains(suche)


func _kategorie_waehlen(k: int) -> void:
	_kategorie = k
	letzte_kategorie = k
	_rechts_modus = &"bausteine"
	_rebuild_library()


## Die fünf Klotz-Kategorien in Kettenfolge: [Name, Filter, Regeltext, Farbe].
func _kategorien() -> Array:
	return [
		[Loc.pick("Quelle", "Source"), func(b: SkillBlock) -> bool: return b is SourceBlock,
			Loc.pick("Pflicht: mindestens eine, je Art höchstens eine. Der Waffenangriff ist billiger und nutzt die Besonderheit deiner Waffe, Zauber können dafür Heilung, Support und volle Element-Effekte.",
				"Required: at least one, at most one of each kind. The weapon attack is cheaper and uses your weapon's trait; spells get healing, support and full element effects."), KLOTZ_FARBEN[0]],
		[Loc.pick("Form", "Form"), func(b: SkillBlock) -> bool: return b is FormBlock,
			Loc.pick("Höchstens eine: wen der Skill trifft (ohne = ein Gegner). Waffenangriffe nur mit „Alle Gegner“.",
				"At most one: whom the skill hits (none = one enemy). Weapon attacks only with 'all enemies'."), KLOTZ_FARBEN[2]],
		[Loc.pick("Element", "Element"), func(b: SkillBlock) -> bool: return b is ElementBlock,
			Loc.pick("Höchstens eins. Am Zauber volle Wirkung, an der Waffe als halber Zusatztreffer.",
				"At most one. Full effect on spells, a half extra hit on weapons."), KLOTZ_FARBEN[1]],
		[Loc.pick("Effekte", "Effects"), func(b: SkillBlock) -> bool: return b is EffectBlock,
			Loc.pick("Jeder Effekt nur einmal pro Skill. Kosten addieren sich; Schutz-Effekte wachsen mit Geist.",
				"Each effect once per skill. Costs add up; protective effects grow with spirit."), KLOTZ_FARBEN[3]],
		[Loc.pick("Eigenschaften", "Traits"), func(b: SkillBlock) -> bool: return b is ModifierBlock,
			Loc.pick("Treffer, Zielwahl, Krit, Zeitpunkt, Kombos … Zusatztreffer ist stapelbar, sonst jede nur einmal. Sie MULTIPLIZIEREN MP-Kosten und Schaden des ganzen Skills.",
				"Hits, targeting, crits, timing, combos … extra hit stacks, everything else once. They MULTIPLY the MP cost and damage of the whole skill."), KLOTZ_FARBEN[4]],
	]


## Freie Klötze einer Kategorie für den gewählten Helden.
func _frei_in(category: Array) -> int:
	var frei := 0
	for block in BlockLibrary.all_blocks():
		if category[1].call(block) and GameState.is_block_unlocked(block, _selected.level, _selected):
			frei += 1
	return frei


## Überschrift mit Regeltext und Raster einer Kategorie.
func _kategorie_zeigen(category: Array, frei: int, bloecke: Array[SkillBlock]) -> void:
	var header := Label.new()
	header.text = "%s  (%d)" % [category[0], frei]
	header.add_theme_font_size_override("font_size", 16)
	header.modulate = category[3]
	# Regel-Text neben der Überschrift: spart eine Zeile, mehr Raster im Bild.
	var kopf := HBoxContainer.new()
	kopf.add_theme_constant_override("separation", 12)
	_library_list.add_child(kopf)
	kopf.add_child(header)
	var hint := Label.new()
	hint.text = category[2]
	hint.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	hint.modulate = UiTheme.BLASS
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	kopf.add_child(hint)
	var raster := _raster(BIB_SPALTEN)
	_library_list.add_child(raster)
	# Freigeschaltete zuerst, gesperrte danach: was als Nächstes kommt, oben.
	bloecke.sort_custom(func(a: SkillBlock, b: SkillBlock) -> bool:
		var fa: bool = GameState.is_block_unlocked(a, _selected.level, _selected)
		var fb: bool = GameState.is_block_unlocked(b, _selected.level, _selected)
		if fa != fb:
			return fa
		return _schwelle(a) < _schwelle(b))
	for block in bloecke:
		raster.add_child(_make_block_card(block))


## Waffen-Klotz einer Gattung, die der Held gerade nicht führt?
func _fremde_waffe(block: SkillBlock) -> bool:
	for family in block.weapon_families:
		if _selected.wields_family(family):
			return false
	return not block.weapon_families.is_empty()


## Sortier-Schlüssel für Gesperrte: Level bzw. Trainings-Schwelle.
static func _schwelle(block: SkillBlock) -> int:
	return block.tree_points if block.unlock_kind == Enums.UnlockKind.TRAINING else block.unlock_level


func _rechts_zeigen(modus: StringName) -> void:
	_rechts_modus = modus
	_rebuild_library()


func _tabs_aktualisieren() -> void:
	_tab_buch.text = Loc.pick("Rezeptbuch (%d)", "Recipe book (%d)") % _selected.rezeptbuch.size()
	var bausteine := _rechts_modus == &"bausteine"
	var sucht := not _suche.text.strip_edges().is_empty()
	UiTheme.als_aktiv(_tab_bausteine, bausteine and (_kategorie == ALLE or sucht))
	var kategorien := _kategorien()
	for k in _kat_tabs.size():
		var category: Array = kategorien[k]
		_kat_tabs[k].text = "%s %d" % [category[0], _frei_in(category)]
		_kat_tabs[k].add_theme_color_override("font_color", category[3])
		_kat_tabs[k].tooltip_text = category[2]
		UiTheme.als_aktiv(_kat_tabs[k], bausteine and not sucht and _kategorie == k)
	UiTheme.als_aktiv(_tab_buch, _rechts_modus == &"buch")
	_filter.visible = bausteine
	_suche.visible = bausteine


## Rezeptbuch: gespeicherte Bauten mit Klotz-Icons, Kosten und Status;
## „In Slot N“ tauscht mit dem gold umrandeten Slot (nichts geht verloren).
func _rebuild_buch() -> void:
	var hinweis := Label.new()
	hinweis.text = Loc.pick("Beliebig viele Bauten speichern („Ins Buch“ am Skill). In den Kampf gehen nur die Skills in den Slots — „In Slot %d“ tauscht mit dem gold umrandeten Slot, der alte Skill kommt dafür ins Buch.",
		"Save as many builds as you like (\"To book\" on a skill). Only the skills in the slots go into battle — \"Into slot %d\" swaps with the gold-framed slot; the old skill goes into the book.") % (_aktiv_index + 1)
	hinweis.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	hinweis.modulate = UiTheme.BLASS
	hinweis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_library_list.add_child(hinweis)
	if _selected.rezeptbuch.is_empty():
		var leer := Label.new()
		leer.text = Loc.pick("Noch leer.", "Still empty.")
		leer.modulate = UiTheme.BLASS
		_library_list.add_child(leer)
		return
	var raster := _raster(BUCH_SPALTEN)
	_library_list.add_child(raster)
	for i in _selected.rezeptbuch.size():
		raster.add_child(_buch_eintrag(_selected.rezeptbuch[i], i))


## Raster der Bibliothek: gleich breite Spalten über die volle Breite.
func _raster(spalten: int) -> GridContainer:
	var raster := GridContainer.new()
	raster.columns = spalten
	raster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	raster.add_theme_constant_override("h_separation", 6)
	raster.add_theme_constant_override("v_separation", 5)
	return raster


func _buch_eintrag(skill: Skill, index: int) -> Control:
	var karte := PanelContainer.new()
	karte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var zeile := HBoxContainer.new()
	zeile.add_theme_constant_override("separation", 8)
	karte.add_child(zeile)
	var icons := HBoxContainer.new()
	icons.add_theme_constant_override("separation", 1)
	for block in skill.blocks:
		var bild := TextureRect.new()
		bild.texture = KlotzIcons.textur(_studio, block)
		bild.custom_minimum_size = Vector2(26, 26)
		bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bild.tooltip_text = block.display_name
		icons.add_child(bild)
	zeile.add_child(icons)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 0)
	zeile.add_child(text)
	var titel := Label.new()
	titel.text = skill.display_name
	titel.clip_text = true
	text.add_child(titel)
	var status := Label.new()
	status.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	var grund := skill.fehler(_selected)
	if not grund.is_empty():
		status.text = "✕ " + grund
		status.modulate = UiTheme.ACHTUNG
	elif not skill.usable_with_weapon(_selected):
		status.text = Loc.pick("%d MP  ·  ⚠ braucht %s", "%d MP  ·  ⚠ needs %s") \
			% [skill.get_mp_cost(_selected), BlockLibrary.families_label(skill.required_weapon_families())]
		status.modulate = UiTheme.BELOHNUNG
	else:
		status.text = "%d MP" % skill.get_mp_cost(_selected)
		status.modulate = OK_FARBE
	status.clip_text = true
	text.add_child(status)
	var ausruesten := Button.new()
	ausruesten.text = Loc.pick("In Slot %d", "Into slot %d") % (_aktiv_index + 1)
	ausruesten.pressed.connect(func() -> void:
		WerkstattLogik.ausruesten(_selected, index, _aktiv_index)
		_geaendert = true
		_test_log.text = ""  # „liegt jetzt im Rezeptbuch“ ist erledigt
		_rebuild_editors()
		_rebuild_library())
	zeile.add_child(ausruesten)
	var loeschen := Button.new()
	loeschen.text = "✕"
	loeschen.tooltip_text = Loc.pick("Aus dem Rezeptbuch löschen", "Delete from the recipe book")
	loeschen.pressed.connect(func() -> void:
		_selected.rezeptbuch.remove_at(index)
		_geaendert = true
		_rebuild_library())
	zeile.add_child(loeschen)
	return karte


## Kategorie-Farben: gleiche Farbe in Bibliothek UND Sockeln.
static func _category_color(block: SkillBlock) -> Color:
	if block is SourceBlock:
		return KLOTZ_FARBEN[0]   # Orange: Quelle
	if block is ElementBlock:
		return KLOTZ_FARBEN[1]    # Hellblau: Element
	if block is FormBlock:
		return KLOTZ_FARBEN[2]    # Grün: Form
	if block is EffectBlock:
		return KLOTZ_FARBEN[3]   # Violett: Effekt
	if block is ModifierBlock:
		return KLOTZ_FARBEN[4]   # Gelb: Eigenschaften
	return Color.WHITE


func _make_block_card(block: SkillBlock) -> Control:
	var unlocked: bool = GameState.is_block_unlocked(block, _selected.level, _selected)
	var tex := KlotzIcons.textur(_studio, block)
	var card := BlockCard.new(self, block, not unlocked, tex)
	card.tooltip_text = _block_description(block)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL  # Rasterzelle ganz füllen

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	if not card.locked:
		var rahmen := SocketSlot.fokus_rahmen(card)
		card.focus_entered.connect(func() -> void: rahmen.visible = true)
		card.focus_exited.connect(func() -> void: rahmen.visible = false)

	# Puzzle-Form: Kerbe = an welchen Quellen er geht, Quellen als Startstück
	# mit der Nase ihres Typs.
	var quelle := block is SourceBlock
	card.links = [] if quelle else KlotzKette.quelle_typen(block)
	card.rechts = KlotzKette.quelle_typen(block) if quelle else []
	card.rand = _category_color(block)
	card.fuellung = Stil3D.PAL["ui_holz_tief"].lerp(_category_color(block), 0.16)
	card.add_theme_stylebox_override("panel", SocketSlot.form_rand(KlotzKette.NASE + 8 if quelle else 8.0))
	card.beschreibung = _block_description(block) + "\n" + Loc.pick("Geht an: %s", "Fits: %s") \
		% KlotzKette.typen_text(KlotzKette.quelle_typen(block))
	card.tooltip_text = card.beschreibung

	var bild := TextureRect.new()
	bild.texture = tex
	bild.custom_minimum_size = Vector2(40, 40)
	bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bild.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(bild)

	var texte := VBoxContainer.new()
	texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texte.alignment = BoxContainer.ALIGNMENT_CENTER
	texte.add_theme_constant_override("separation", 0)
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texte)
	var name_label := Label.new()
	name_label.text = _block_badge(block) + block.display_name
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.clip_text = true  # lange Namen sprengen die Rasterspalte nicht
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texte.add_child(name_label)
	var info := Label.new()
	info.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Bis zu zwei Zeilen: die Kurzbeschreibung bleibt ganz lesbar.
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.max_lines_visible = 2
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texte.add_child(info)

	if unlocked:
		var lines := _block_description(block).split("\n")
		info.text = lines[0] if not lines.is_empty() else ""
		info.modulate = UiTheme.BLASS
		if not block.weapon_families.is_empty():
			var tech := Label.new()
			tech.text = BlockLibrary.families_label(block.weapon_families)
			tech.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
			tech.modulate = Color(UiTheme.BELOHNUNG, 0.8)
			tech.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tech.clip_text = true
			tech.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			texte.add_child(tech)
	elif block.unlock_kind == Enums.UnlockKind.TRAINING:
		card.modulate = UiTheme.INAKTIV
		info.text = Loc.pick("Training %s %d (hat: %d)", "training %s %d (has: %d)") \
			% [BlockLibrary.family_label(block.tree_family), block.tree_points,
			_selected.invested(block.tree_family)]
	else:
		card.modulate = UiTheme.INAKTIV
		info.text = Loc.pick("ab Lv. %d", "from lv. %d") % block.unlock_level
	return card


# --- Baustein-Beschreibungen ------------------------------------------------------

## Regel-Abzeichen vor dem Namen: ★ Kern-Klotz, ◆ Variantengruppe.
static func _block_badge(block: SkillBlock) -> String:
	if block.kern:
		return "★ "
	if block.gruppe != &"":
		return "◆ "
	return ""


static func _block_short_name(block: SkillBlock) -> String:
	return block.display_name if not block.display_name.is_empty() else "Baustein"


static func _block_short_summary(block: SkillBlock) -> String:
	if block is SourceBlock:
		match block.source:
			Enums.SkillSource.WEAPON: return Loc.pick("Waffenangriff", "Weapon attack")
			Enums.SkillSource.KOERPER: return Loc.pick("Körper", "Body")
		return Loc.pick("Zauber", "Spell")
	if block is ElementBlock:
		return Loc.pick("Element", "Element")
	if block is FormBlock:
		return Loc.pick("Form", "Form")
	if block is EffectBlock:
		return Loc.pick("Effekt", "Effect")
	if block is ModifierBlock:
		return Loc.pick("Eigenschaft", "Property")
	return ""


static func _block_description(block: SkillBlock) -> String:
	var lines: Array[String] = []
	if block is SourceBlock:
		if block.source == Enums.SkillSource.WEAPON:
			lines.append(Loc.pick("Physischer Angriff: Schaden + Art von der Waffe (Einzelziel)",
				"Physical attack: damage + type from the weapon (single target)"))
		elif block.source == Enums.SkillSource.KOERPER:
			lines.append(Loc.pick("Körpertreffer: stumpf, Schaden aus Max-HP + Rüstung (Einzelziel)",
				"Body blow: blunt, damage from max HP + armor (single target)"))
			lines.append(Loc.pick("Mit Selbst/Verbündeter/Aura nur Effekte — sie skalieren mit VIT",
				"With self/ally/aura effects only — they scale with VIT"))
		else:
			lines.append(Loc.pick("Zauber: Zauberschaden der Waffe + INT (Standard Einzelziel)",
				"Spell: weapon spell damage + INT (single target by default)"))
	elif block is ElementBlock:
		match block.element:
			Enums.Element.FIRE:
				lines.append(Loc.pick("Feuer: %d %% als Direktschaden, %d %% als Brand-Stacks",
					"Fire: %d%% as direct damage, %d%% as burn stacks")
					% [roundi(Battle.FEUER_TREFFER_ANTEIL * 100.0), roundi(Battle.FEUER_BRAND_ANTEIL * 100.0)])
				lines.append(Loc.pick("Brand-Stacks halbieren sich nach jedem Tick",
					"Burn stacks are halved after every tick"))
			Enums.Element.POISON:
				lines.append(Loc.pick("Gift: %d %% als Direktschaden, %d %% als Gift-Stacks (halbe Stärke von Feuer)",
					"Poison: %d%% as direct damage, %d%% as poison stacks (half the strength of fire)")
					% [roundi(Battle.GIFT_TREFFER_ANTEIL * 100.0), roundi(Battle.GIFT_STACK_ANTEIL * 100.0)])
				lines.append(Loc.pick("Gift-Stacks bleiben bis zur Kur",
					"Poison stacks stay until cured"))
			Enums.Element.ICE:
				lines.append(Loc.pick("Eis: Chance einzufrieren (setzt aus)",
					"Ice: chance to freeze (skips a turn)"))
				lines.append(Loc.pick("Physische Treffer zerschmettern das Eis für Bonusschaden",
					"Physical hits shatter the ice for bonus damage"))
			Enums.Element.LIGHTNING:
				lines.append(Loc.pick("Blitz: springt auf ein weiteres Ziel über, Chance zu betäuben",
					"Lightning: jumps to another target, chance to stun"))
			Enums.Element.HOLY:
				lines.append(Loc.pick("Heilig: Bonus gegen Untote",
					"Holy: bonus against undead"))
				lines.append(Loc.pick("Mit Form Verbündeter/Aura/Selbst wird Schaden zu Heilung",
					"With form ally/aura/self, damage becomes healing"))
			Enums.Element.DARK:
				lines.append(Loc.pick("Dunkel: raubt Leben, verflucht das Ziel (nimmt mehr Schaden)",
					"Dark: drains life, curses the target (takes more damage)"))
			Enums.Element.WATER:
				lines.append(Loc.pick("Wasser: Direktschaden ×%s, das Ziel ist %d Züge durchnässt",
					"Water: direct damage ×%s, the target is soaked for %d turns")
					% [Loc.zahl(Battle.WASSER_SCHADEN), Battle.DURCHNAESST_ZUEGE])
				lines.append(Loc.pick("Durchnässt: %s", "Soaked: %s") % Battle.durchnaesst_text())
				lines.append(Loc.pick("Jeder Wassertreffer löscht %d %% des Brands am Ziel",
					"Every water hit puts out %d%% of the burn on the target")
					% roundi((1.0 - Battle.WASSER_LOESCHT) * 100.0))
			Enums.Element.EARTH:
				lines.append(Loc.pick("Erde: Schaden rechnet gegen Rüstung als Stumpf, nicht gegen Magieresistenz",
					"Earth: damage is reduced by armor as blunt, not by magic resistance"))
				lines.append(Loc.pick("Jeder Treffer zertrümmert %d %% Rüstung (höchstens %d %%, gemeinsam mit Stumpf-Waffen)",
					"Every hit shatters %d%% armor (at most %d%%, shared with blunt weapons)")
					% [Battle.ERDE_ZERTRUEMMERN, Combatant.ZERTRUEMMERN_MAX])
				lines.append(Loc.pick("Durchnässte Ziele werden um %d %% verlangsamt",
					"Soaked targets are slowed by %d%%") % Battle.SCHLAMM_TEMPO)
	elif block is FormBlock:
		match block.form:
			Enums.SkillForm.AOE: lines.append(Loc.pick("Fläche: trifft alle Gegner (schwächer, teurer)",
				"Area: hits all enemies (weaker, costlier)"))
			Enums.SkillForm.ALLY: lines.append(Loc.pick("Verbündeter: ein gewählter Kamerad",
				"Ally: one chosen companion"))
			Enums.SkillForm.AURA: lines.append(Loc.pick("Aura: wirkt auf die ganze Party",
				"Aura: affects the whole party"))
			Enums.SkillForm.SELF: lines.append(Loc.pick("Selbst: nur der Anwender", "Self: the user only"))
			Enums.SkillForm.SUMMON:
				lines.append(Loc.pick("Beschwört einen Verbündeten (ohne Element: Wolf, mit Element: Elementar)",
					"Summons an ally (no element: wolf, with element: elemental)"))
				lines.append(Loc.pick("Effekte wirken auf die Beschwörung", "Effects apply to the summon"))
	elif block is EffectBlock:
		var wirkung := Battle.status_effect_text(block.status, block.potency)
		var status_name := Battle.status_display_name(block.status)
		# Gift, Brand & Co. nennen ihren Namen schon im Wirkungstext.
		if not wirkung.to_lower().begins_with(status_name.to_lower()):
			lines.append("Status: %s" % status_name)
		lines.append(wirkung)
		match block.ziel:
			EffectBlock.Ziel.ANWENDER:
				lines.append(Loc.pick("Wirkt auf DICH — auch an einem Angriff", "Affects YOU — even on an attack"))
			EffectBlock.Ziel.PARTY:
				lines.append(Loc.pick("Wirkt auf die ganze PARTY", "Affects the whole PARTY"))
			EffectBlock.Ziel.ALLE_GEGNER:
				lines.append(Loc.pick("Wirkt auf ALLE GEGNER", "Affects ALL ENEMIES"))
		var effect_terms: Array[String] = []
		if block.chance_percent < 100:
			effect_terms.append(Loc.pick("%d%% Auslöse-Chance", "%d%% trigger chance")
				% block.chance_percent)
		# Der Beschützer gilt immer nur für die Runde des Einsatzes — die Dauer-Angabe
		# des Klotzes würde dem Beschreibungstext widersprechen.
		if block.duration_turns > 0 and block.status != Enums.Status.PROTECT:
			effect_terms.append(Loc.pick("%d Runde" if block.duration_turns == 1 else "%d Runden",
				"%d round" if block.duration_turns == 1 else "%d rounds") % block.duration_turns)
		elif block.duration_turns < 0:
			# Ohne Rundenzahl: Gift und Blutung bleiben, der Brand erlischt von
			# selbst — „Dauer: bis zur Kur“ wäre für ihn falsch.
			var ende := _stapel_ende(block.status)
			effect_terms.append(ende if block.status == Enums.Status.BURN
				else Loc.pick("Dauer: %s", "Duration: %s") % ende)
		if not effect_terms.is_empty():
			lines.append(" · ".join(effect_terms))
	elif block is ModifierBlock:
		var m: int = block.magnitude
		match block.modifier:
			Enums.SkillModifier.TREFFER:
				lines.append(Loc.pick("+1 Treffer — alle Treffer teilen sich den Schaden (+15 % je Zusatztreffer); stapelbar",
					"+1 hit — all hits share the damage (+15% per extra hit); stackable"))
			Enums.SkillModifier.TREFFER_VOLL:
				lines.append(Loc.pick("Zusatztreffer verlieren keinen Schaden mehr", "Extra hits no longer lose damage"))
			Enums.SkillModifier.ZIEL_ZUFALL:
				lines.append(Loc.pick("Jeder Treffer sucht sich einen zufälligen Gegner (mit Zusatztreffern: Hagel)",
					"Each hit picks a random enemy (with extra hits: hail)"))
			Enums.SkillModifier.ZIEL_WECHSEL:
				lines.append(Loc.pick("Jeder weitere Treffer springt auf einen anderen Gegner (Fächer, Kette)",
					"Each further hit jumps to another enemy (fan, chain)"))
			Enums.SkillModifier.UEBERSCHLAG:
				lines.append(Loc.pick("Schaden über die Rest-HP hinaus trifft den nächsten Gegner",
					"Damage beyond the remaining HP hits the next enemy"))
			Enums.SkillModifier.KRIT_BONUS:
				lines.append(Loc.pick("+%d%% Krit-Chance", "+%d%% crit chance") % m)
			Enums.SkillModifier.KRIT_MULT:
				lines.append(Loc.pick("Krits treffen ×%s statt ×1,5", "Crits hit ×%s instead of ×1.5") % Loc.zahl(m / 100.0, 1))
			Enums.SkillModifier.ALLES_ODER_NICHTS:
				lines.append(Loc.pick("Krit ×3 — ohne Krit kein Schaden", "Crit ×3 — no damage without a crit"))
			Enums.SkillModifier.SCHWACHSTELLE:
				lines.append(Loc.pick("+%d%% Schwachstellen-Chance (×2, mit Krit VOLLTREFFER ×4)",
					"+%d%% weak spot chance (×2, with a crit FULL HIT ×4)") % m)
			Enums.SkillModifier.VOLLTREFFER_MULT:
				lines.append(Loc.pick("Volltreffer (Krit + Schwachstelle) ×%d statt ×4",
					"Full hits (crit + weak spot) ×%d instead of ×4") % (m / 100))
			Enums.SkillModifier.ZEIT_FLINK:
				lines.append(Loc.pick("Handelt als Erster der Runde", "Acts first in the round"))
			Enums.SkillModifier.ZEIT_WUCHT:
				lines.append(Loc.pick("Handelt als Letzter der Runde", "Acts last in the round"))
			Enums.SkillModifier.AUFLADEN:
				lines.append(Loc.pick("Lädt auf: wirkt erst in deinem nächsten Zug",
					"Charges: takes effect on your next turn"))
			Enums.SkillModifier.BLUTPREIS:
				lines.append(Loc.pick("Kostet HP statt MP (×%s)", "Costs HP instead of MP (×%s)") % Loc.zahl(Battle.BLUTPREIS_FAKTOR, 1))
			Enums.SkillModifier.COST_REDUCTION:
				lines.append(Loc.pick("−%d%% MP-Kosten", "−%d%% MP cost") % m)
			Enums.SkillModifier.PIERCE_ARMOR:
				lines.append(Loc.pick("Ignoriert %d%% der Rüstung/Resistenz", "Ignores %d%% of armor/resistance") % m)
			Enums.SkillModifier.EXECUTE:
				lines.append(Loc.pick("+%d%% Schaden gegen Ziele unter 30%% HP", "+%d%% damage vs targets below 30%% HP") % m)
			Enums.SkillModifier.OVERLOAD:
				lines.append(Loc.pick("+%d%% Schaden", "+%d%% damage") % m)
			Enums.SkillModifier.RAGE:
				lines.append(Loc.pick("Bei vollen HP −30 %%, je mehr eigene HP fehlen, desto härter (bis +%d%%)",
					"−30%% at full HP, the more HP you miss the harder (up to +%d%%)") % m)
			Enums.SkillModifier.ENTZUENDEN:
				lines.append(Loc.pick("+%d%% gegen brennende Ziele — löscht den Brand", "+%d%% vs burning targets — consumes the burn") % m)
			Enums.SkillModifier.AUSNUTZEN:
				lines.append(Loc.pick("+%d%% gegen betäubte, gefrorene oder verlangsamte Ziele",
					"+%d%% vs stunned, frozen or slowed targets") % m)
			Enums.SkillModifier.NACHSETZEN:
				lines.append(Loc.pick("+%d%% gegen Ziele, die ein Verbündeter diese Runde schon traf",
					"+%d%% vs targets an ally already hit this round") % m)
			Enums.SkillModifier.DUELL:
				lines.append(Loc.pick("+%d%% gegen das Ziel, das du zuletzt selbst getroffen hast",
					"+%d%% vs the target you hit last") % m)
			Enums.SkillModifier.KEIN_ERSCHOEPFT:
				lines.append(Loc.pick("Axt: keine Erschöpfung — dafür kein doppelter Schaden",
					"Axe: no exhaustion — but no double damage"))
			Enums.SkillModifier.ZERMALMEN:
				lines.append(Loc.pick("+%d%% gegen Ziele mit Rüstungsriss", "+%d%% vs targets with armor break") % m)
			Enums.SkillModifier.SERIE:
				lines.append(Loc.pick("+%d Treffer. Jeder Treffer auf dasselbe Ziel wird stärker: 10 %%, 15 %%, 20 %% … bis 100 %% — bleibt über die Züge erhalten.",
					"+%d hits. Every hit on the same target gets stronger: 10%%, 15%%, 20%% … up to 100%% — carries over between turns.") % m)
			Enums.SkillModifier.VOLLHEILUNG:
				lines.append(Loc.pick("Heilt die Ziele VOLL — kostet so viel MP, wie die Heilung braucht (Heil-Boni zählen mit).",
					"Heals the targets to FULL — costs as much MP as the healing needs (healing bonuses count)."))
				lines.append(Loc.pick("Reicht das Mana nicht, gehen alle MP drauf und es wird so viel geheilt wie möglich. Braucht Heilig + Verbündeter/Selbst/Aura.",
					"If MP runs short, all MP is spent and it heals as much as possible. Needs holy + ally/self/aura."))
			Enums.SkillModifier.ELEMENT_FOKUS:
				lines.append(Loc.pick("Element-Signatur (Brand, Frost, Gift …) ×2", "Element signature (burn, frost, poison …) ×2"))
			Enums.SkillModifier.ECHO:
				lines.append(Loc.pick("Echo: wiederholt sich nächste Runde mit %d%% Kraft", "Echo: repeats next round at %d%% power") % m)
			Enums.SkillModifier.OVERHEAL_SHIELD:
				lines.append(Loc.pick("Überheilung: %d%% des Überschusses werden Schild-HP (höchstens 50 %% der Max-HP)",
					"Overheal: %d%% of the excess becomes shield HP (at most 50%% of max HP)") % m)
			Enums.SkillModifier.RUECKSCHLAG:
				lines.append(Loc.pick("%d%% des verursachten Schadens trifft dich selbst", "%d%% of the damage dealt hits you as well") % m)
	if not is_equal_approx(block.schaden_faktor, 1.0):
		lines.append(Loc.pick("Schaden des Skills ×%s", "Skill damage ×%s") % Loc.zahl(block.schaden_faktor, 2))
	if block.quelle_noetig != &"":
		lines.append(Loc.pick("NUR MIT QUELLE: %s", "ONLY WITH SOURCE: %s") % Skill.quellen_name(block.quelle_noetig))
	if not block.weapon_families.is_empty():
		lines.append(Loc.pick("WAFFENTECHNIK — nur mit: %s", "WEAPON TECHNIQUE — only with: %s")
			% BlockLibrary.families_label(block.weapon_families))
	var gruppe := Skill.gruppe_von(block)
	if block.kern:
		lines.append(Loc.pick("★ KERN-KLOTZ — höchstens einer pro Skill", "★ CORE BLOCK — at most one per skill"))
	if gruppe != &"" and not (block is SourceBlock):
		lines.append(Loc.pick('◆ Gruppe "%s" — nur ein Klotz dieser Gruppe pro Skill',
			'◆ Group "%s" — only one block of this group per skill') % Skill.gruppen_name(gruppe, block))
	if block.mp_cost > 0:
		lines.append(Loc.pick("Kostenbeitrag: %d MP", "Cost contribution: %d MP") % block.mp_cost)
	if not is_equal_approx(block.kosten_faktor, 1.0):
		lines.append(Loc.pick("Kosten des Skills ×%s", "Skill cost ×%s") % Loc.zahl(block.kosten_faktor, 2))
	return "\n".join(lines)
