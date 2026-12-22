extends Control
## Spielstände: 5 Slots zum Speichern, Laden, Neustarten und Löschen.
## Slot 1 ist der klassische Spielstand (alte Saves laufen dort weiter);
## der aktive Slot wird in den Einstellungen gemerkt.

const MAIN_SCENE := "res://scenes/main.tscn"
const PORTRAIT := 48  ## Heldenbild in belegten Slots
const HELD_BREITE := 84.0

var _slot_list: VBoxContainer
## Zerstörerische Aktionen brauchen einen zweiten Klick ("Wirklich?").
var _pending_confirm := ""
var _studio: PortraitStudio  ## rendert die Heldenporträts
var _zurueck_knopf: Button


func _ready() -> void:
	theme = UiTheme.get_theme()
	Music.play(&"menu")
	_studio = PortraitStudio.new()
	add_child(_studio)
	_build_layout()
	_refresh()
	UiTheme.focus_first_button(self)


## Zurück dorthin, wo die Spielstände geöffnet wurden (Titelbildschirm oder Hub).
func _zurueck() -> void:
	var ziel := GameState.ui_return_scene
	GameState.ui_return_scene = ""
	Blende.zu(MAIN_SCENE if ziel.is_empty() else ziel, Blende.Art.MENUE)


## Laden oder neues Spiel: immer in den Hub (dort ggf. die Heldenerstellung).
func _in_den_hub() -> void:
	GameState.ui_return_scene = ""
	Blende.zu(MAIN_SCENE, Blende.Art.ORT)


func _build_layout() -> void:
	var b := Bildschirm.bauen(self, Loc.pick("Spielstände", "Save games"), &"lager",
		_zurueck, Loc.pick("Menü", "Menu") if GameState.ui_return_scene.is_empty() \
			else Loc.pick("Hauptmenü", "Main menu"))
	_zurueck_knopf = b.zurueck
	b.setze_untertitel(Loc.pick("Der aktive Slot wird beim Spielen automatisch gesichert. Laden wechselt den Slot dauerhaft. „Hierher speichern“ kopiert den Stand in diesen Slot und spielt dort weiter.",
		"The active slot autosaves while you play. Loading switches the slot permanently. 'Save here' copies the game into this slot and continues there."))
	var teile := Bildschirm.scroll_liste(8)
	b.inhalt.add_child(teile[0])
	_slot_list = teile[1]


func _refresh() -> void:
	UiTheme.fokus_retten(self)  # Neuaufbau: Tastatur-Fokus bleibt an seinem Platz
	for child in _slot_list.get_children():
		child.queue_free()
	var erster: BaseButton = null
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		var zeile := _slot_row(slot)
		_slot_list.add_child(zeile)
		if erster == null:
			erster = Fokus.bester_knopf(zeile)
	# „Zurück“ liegt über der Liste: Auch W führt von dort zu den Slots, nicht nur S.
	if erster != null:
		_zurueck_knopf.focus_neighbor_top = _zurueck_knopf.get_path_to(erster)


func _slot_row(slot: int) -> Control:
	var panel := PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var is_active := slot == SaveManager.active_slot
	var kopf := VBoxContainer.new()
	kopf.alignment = BoxContainer.ALIGNMENT_CENTER
	kopf.add_theme_constant_override("separation", 0)
	kopf.custom_minimum_size = Vector2(96, 0)
	row.add_child(kopf)
	var name_label := Label.new()
	name_label.text = Loc.pick("Slot %d", "Slot %d") % slot
	name_label.add_theme_font_size_override("font_size", 18)
	kopf.add_child(name_label)
	if is_active:
		name_label.modulate = UiTheme.GUT
		var aktiv := Label.new()
		aktiv.text = Loc.pick("AKTIV", "ACTIVE")
		aktiv.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		aktiv.modulate = UiTheme.GUT
		kopf.add_child(aktiv)

	var data := SaveManager.slot_info(slot)
	# Datei vorhanden, aber weder sie noch eine Sicherung ladbar (oder aus
	# einer neueren Spielversion): nie als leer zeigen (sonst überschreibt
	# „Neues Spiel“ sie ohne Rückfrage).
	var defekt := bool(data.get("defekt", false))
	var belegt := not data.is_empty() and not defekt
	if belegt:
		row.add_child(_helden_reihe(data["party"]))
	var detail := Label.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if defekt:
		detail.text = Loc.pick("— Stand aus einer neueren Spielversion, wird nicht geladen —",
			"— saved by a newer game version, not loaded —") if bool(data.get("zu_neu", false)) \
			else Loc.pick("— Datei nicht lesbar, keine Sicherung —", "— file unreadable, no backup —")
		detail.modulate = UiTheme.SCHLECHT
	elif data.is_empty():
		detail.text = Loc.pick("— leer —", "— empty —")
		detail.modulate = UiTheme.BLASS
	else:
		var stand: Array[String] = []
		stand.append("%d Gold" % int(data["gold"]))
		stand.append(StadtSzene.boss_text(int(data.get("tiefste_ebene", 0))))
		if int(data["reserve_count"]) > 0:
			stand.append(Loc.pick("+%d auf der Bank", "+%d on the bench") % int(data["reserve_count"]))
		var zeilen: Array[String] = ["  ·  ".join(stand)]
		var minuten := int(float(data["playtime_s"]) / 60.0)
		zeilen.append(Loc.pick("Spielzeit %d Std. %02d Min.", "playtime %d h %02d min") % [minuten / 60, minuten % 60])
		if data["saved_at"] != "":
			zeilen.append(Loc.pick("zuletzt gespielt %s", "last played %s") % String(data["saved_at"]))
		if bool(data.get("sicherung", false)):
			zeilen.append(Loc.pick("aus der Sicherung (Datei nicht lesbar)", "from the backup (file unreadable)"))
		detail.text = "\n".join(zeilen)
		detail.modulate = UiTheme.HALB
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(detail)

	var exists := not data.is_empty()
	# Während einer Co-op-Session (Host UND Gast) ist der Slot-Wechsel
	# gesperrt — er würde Party, Gast-Helden und XP-Heimnahme zerreißen.
	var locked := Net.is_online()
	if exists and not is_active and not defekt:
		var load_button := Button.new()
		load_button.text = Loc.pick("Laden", "Load") if not locked \
			else Loc.pick("Gesperrt (Co-op)", "Locked (co-op)")
		load_button.disabled = locked
		load_button.pressed.connect(func() -> void:
			GameState.switch_to_slot(slot)
			Sfx.play(&"bestaetigen")
			_in_den_hub())
		row.add_child(load_button)

	if not exists:
		var new_button := Button.new()
		new_button.text = Loc.pick("Neues Spiel", "New game") if not locked \
			else Loc.pick("Gesperrt (Co-op)", "Locked (co-op)")
		new_button.disabled = locked
		new_button.pressed.connect(func() -> void:
			GameState.switch_to_slot(slot)
			Sfx.play(&"bestaetigen")
			_in_den_hub())
		row.add_child(new_button)

	# Ohne Helden (Titelbildschirm vor der Heldenerstellung) gibt es nichts zu kopieren.
	if not is_active and not GameState.party.is_empty():
		var copy_button := Button.new()
		var copy_key := "copy_%d" % slot
		copy_button.text = Loc.pick("Wirklich überschreiben?", "Really overwrite?") \
			if _pending_confirm == copy_key and exists \
			else Loc.pick("Hierher speichern", "Save here")
		copy_button.pressed.connect(func() -> void:
			if exists and _pending_confirm != copy_key:
				_pending_confirm = copy_key
				_refresh()
				return
			_pending_confirm = ""
			# Aktuellen Stand in diesen Slot legen und ihn aktiv machen.
			GameState.switch_to_active_copy(slot)
			Sfx.play(&"bestaetigen")
			_zurueck_knopf.grab_focus()  # wie nach dem Löschen
			_refresh())
		row.add_child(copy_button)

	# Ein unlesbarer Slot lässt sich auch als aktiver löschen (er ist nicht geladen).
	if exists and (not is_active or defekt):
		var delete_button := Button.new()
		var delete_key := "delete_%d" % slot
		delete_button.text = Loc.pick("Wirklich löschen?", "Really delete?") \
			if _pending_confirm == delete_key else Loc.pick("Löschen", "Delete")
		UiTheme.gefahr(delete_button)
		delete_button.pressed.connect(func() -> void:
			if _pending_confirm != delete_key:
				_pending_confirm = delete_key
				_refresh()
				return
			_pending_confirm = ""
			SaveManager.delete_save(SaveManager.path_for_slot(slot))
			if slot == SaveManager.active_slot:
				GameState.slot_gesperrt = false  # leer: ab jetzt wird wieder gespeichert
			Sfx.play(&"fehler")
			# Nie auf einen Knopf eines Slots: Weitere Drücke auf E dürfen dort nichts
			# überschreiben, laden oder löschen.
			_zurueck_knopf.grab_focus()
			_refresh())
		row.add_child(delete_button)

	for kind in row.get_children():
		if kind is Button:
			(kind as Button).size_flags_vertical = Control.SIZE_SHRINK_CENTER
			(kind as Button).custom_minimum_size.y = 40
	return panel


## Die Helden eines Stands als Porträts mit Name und Level.
func _helden_reihe(party: Array) -> HBoxContainer:
	var reihe := HBoxContainer.new()
	reihe.add_theme_constant_override("separation", 4)
	for member_data in party:
		if not member_data is Dictionary:
			continue
		var held := Combatant.from_dict(member_data)
		var spalte := VBoxContainer.new()
		spalte.add_theme_constant_override("separation", 0)
		spalte.custom_minimum_size = Vector2(HELD_BREITE, 0)
		reihe.add_child(spalte)
		var bild := UiHolz.icon(_studio.textur(FigurenBau.schluessel_fuer(held),
			func() -> Node3D: return FigurenBau.fuer_kaempfer(held)), PORTRAIT)
		bild.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		spalte.add_child(bild)
		for text in [held.display_name, "Lv %d" % held.level]:
			var label := Label.new()
			label.text = text
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
			if text != held.display_name:
				label.modulate = UiTheme.BLASS
			spalte.add_child(label)
	return reihe
