extends Control
## Ausrüstung & Inventar (Lutz 2026-10-14): Reiter Ausrüstung | Werte |
## Tränke & Feldzauber | Materialien. Oben die Heldenleiste (je Held HP- und
## MP-Balken, Leiden, „gefallen“), darunter eingerückt die Reiter: Ausrüstung
## und Werte in der Tafel des gewählten Helden, Tränke und Materialien in der
## Tafel „Gruppe“ (Taschen, Gold und Materialien sind gemeinsam).
## Tränke: Jeder Held trägt bis zu 10 im eigenen Inventar (Combatant.items) —
## der Reiter zeigt die Plätze aller Helden, in der Stadt daneben den Vorrat.
## Der in der Heldenleiste gewählte Held ist das Ziel für Benutzen, Geben und
## Einstecken. In der Stadt füllt ein Knopf die Inventare auf den selbst
## gepackten Stand auf; fehlende Stücke stehen blass in ihren Plätzen.
## Ausrüstung: links die Figur mit den Ausrüstungs-Slots, rechts die Taschen
## als Raster aus Icons (wächst mit der Anzahl). Ein Klick auf einen Slot
## zeigt nur, was dort hineinpasst. Fährt die Maus über einen Gegenstand,
## erscheint seine Karte — Strg schaltet den Vergleich mit dem Ausgerüsteten
## an/aus (besser grün, schlechter rot). Ausrüsten per Drag & Drop (Taschen »
## Slot, Slot » Taschen) oder Doppelklick.
## Tastatur (WASD + E): Kacheln sind fokussierbar — E wählt aus, E auf dem
## Ausgewählten legt an bzw. ab; die Karte steht dann neben der Kachel.
## Die Taschen sind begrenzt (GameState.TASCHEN_LIMIT); das Raster zeigt
## Seiten und baut beim Auswählen nichts neu (Spieltest: 0,2 s je Klick).

const MAIN_SCENE := "res://scenes/main.tscn"
const KACHEL := 64
const ALLE := -1
## Zustandsstreifen im Heldenknopf: so hoch wie eine Leiden-Marke und immer
## gleich hoch — die Seite springt nicht, wenn ein Leiden kommt oder geht, und
## bei 720 px zählt jede Zeile. Die Balken bleiben auch neben drei Marken lesbar.
const STREIFEN_HOEHE := 16
const STREIFEN_ABSTAND := 2
const STREIFEN_BALKEN_BREITE := 56

## Slot-Anordnung um die Figur: [Slot, Spalte, Zeile].
const PUPPE := [
	[Enums.EquipSlot.AMULET, 0, 0], [Enums.EquipSlot.HELMET, 1, 0], [Enums.EquipSlot.RING_1, 2, 0],
	[Enums.EquipSlot.WEAPON, 0, 1], [Enums.EquipSlot.ARMOR, 1, 1], [Enums.EquipSlot.OFF_HAND, 2, 1],
	[Enums.EquipSlot.GLOVES, 0, 2], [Enums.EquipSlot.BOOTS, 1, 2], [Enums.EquipSlot.RING_2, 2, 2],
]

var _selected: Combatant = null
## Held, für den „Umskillen“ schon einmal angeklickt wurde (zweiter Klick bestätigt).
var _respec_id := 0
## Statuspunkte-Verteilung der aktuellen Seite und Held, für den schon vor dem Verwerfen gewarnt wurde.
var _alloc: StatAllocator = null
## Ziel des Wechsels, vor dem der Planungs-Hinweis gewarnt hat (Held,
## Reiter-ID oder &"zurueck"); erst derselbe Wechsel noch einmal führt aus.
var _wechsel_warnung: Variant = null
var _gold_label: Label
var _vergleich_label: Label
var _char_bar: HFlowContainer
## Knopf-Stil des Themes » Kopie mit Platz für den Zustandsstreifen.
var _held_stile: Dictionary = {}
## Name des gewählten Helden vor seinen Reitern (Ausrüstung, Werte).
var _held_titel: Label
var _studio: PortraitStudio
var _vorschau: FigurenVorschau

var _tab := &"ausruestung"
var _tab_buttons: Dictionary = {}
var _seiten: Dictionary = {}

# Ausrüstung
var _set_zeile: HBoxContainer
var _puppe: GridContainer
var _filter_leiste: HFlowContainer
var _raster: HFlowContainer
var _aktion_zeile: HBoxContainer
var _slot_filter := ALLE
var _auswahl: ItemInstance = null
var _auswahl_ausgeruestet := false
## Drag & Drop: Slot-Kacheln (zum Einfärben beim Ziehen) und der gezogene Gegenstand.
var _slot_kacheln: Dictionary = {}
var _gezogen: ItemInstance = null
## Taschen-Raster: Kacheln je Gegenstand (nur die aktuelle Seite) werden
## wiederverwendet; Auswahl färbt nur um.
const SEITE_GROESSE := 60
## Kacheln je Seite und Zahl der gefilterten Teile (letzter Aufbau).
var _je_seite := SEITE_GROESSE
var _teile_gefiltert := 0
## Markierung „keine“ (Grundstil der Kachel).
const KEIN_RAHMEN := Color(0, 0, 0, 0)
const FILTER := [ALLE, Enums.EquipSlot.WEAPON, Enums.EquipSlot.OFF_HAND, Enums.EquipSlot.HELMET,
	Enums.EquipSlot.ARMOR, Enums.EquipSlot.GLOVES, Enums.EquipSlot.BOOTS,
	Enums.EquipSlot.RING_1, Enums.EquipSlot.AMULET]
var _bag_kacheln: Dictionary = {}  ## ItemInstance » Kachel
var _filter_knoepfe: Dictionary = {}  ## Filter » Button
var _raster_scroll: ScrollContainer
var _leer_label: Label
var _seiten_zeile: HBoxContainer
var _seite := 0
var _seite_zurueck: Button
var _seite_weiter: Button
var _seite_label: Label
var _taschen_label: Label
## Zweiter Klick: Verkaufen ab Episch (es gibt keinen Rückkauf) und
## „Gewöhnliche verkaufen“ immer.
var _verkauf_fragt: ItemInstance = null
var _commons_fragt := false
## Sachliche Rückmeldung in der Aktionszeile (z. B. nach dem Verkaufen).
var _meldung := ""

# Werte / Tränke / Materialien
var _stats_label: Label
var _stats_box: VBoxContainer
var _inventory_list: VBoxContainer
var _material_list: VBoxContainer
## Reiter Tränke: Vorrat (nur in der Stadt sichtbar), der gewählte Platz
## ({"held": Combatant, "platz": int}, leer = keiner) und wohin der Fokus nach
## dem Neuaufbau soll (Anfänge der Meta TRANK_KNOPF, der erste bedienbare
## Treffer gewinnt).
const TRANK_KNOPF := &"trank_knopf"
const PLATZ_GROESSE := 40
## Namensspalte vor den Plätzen: so breit, dass Name, Zähler und zehn Plätze
## bei 1280 px neben den Vorrat passen (längere Namen enden mit „…“).
const PLATZ_NAME_BREITE := 220
var _vorrat_tafel: PanelContainer
var _vorrat_kopf: VBoxContainer
var _vorrat_list: VBoxContainer
var _trank_wahl := {}
var _trank_fokus: Array[String] = []

# Hover-Karte
var _popup_ebene: CanvasLayer
var _popup: Control = null
## Wann zuletzt eine Karte wegging: Beim Durchblättern (gleich die nächste)
## ploppt sie nicht jedes Mal neu auf.
var _popup_weg_msec := -KARTE_RUHE_MSEC
const KARTE_RUHE_MSEC := 250
var _hover_item: ItemInstance = null
var _vergleich := true
## Karte neben dieser (per Tastatur fokussierten) Kachel statt an der Maus.
var _popup_anker: Control = null
## Letzte Eingabe kam von der Tastatur (dann zeigt der Fokus die Karte).
var _tastatur := false


func _ready() -> void:
	theme = UiTheme.get_theme()
	Music.play(&"menu")
	_selected = GameState.eigene_helden()[0]  # nie ein Co-op-Gast-Held
	_build_layout()
	_refresh()
	UiTheme.focus_first_button(self)


## Name des Zurück-Ziels: Dungeon, Händler/Schmiede (Taschen-voll-Fenster
## dort) oder die Stadt (das alte Hub leitet weiter; Co-op-Gäste: Menü).
static func ziel_name(szene: String) -> String:
	if szene.is_empty():
		return Loc.pick("Stadt", "Town")  # auch Co-op-Gäste landen in der Stadt
	if szene.ends_with("shop_scene.tscn"):
		return Loc.pick("Händler", "Merchant")
	if szene.ends_with("smith.tscn"):
		return Loc.pick("Schmiede", "Smithy")
	return Loc.pick("Dungeon", "Dungeon")


## Geplante, unbestätigte Statuspunkte gehen bei jedem Wechsel (Held, Reiter,
## Zurück) verloren: der erste Versuch zeigt den Hinweis, erst derselbe Wechsel
## noch einmal führt aus. Ändert sich die Planung dazwischen, fragt er neu.
func _wechsel_erlaubt(ziel: Variant) -> bool:
	if _alloc == null or not is_instance_valid(_alloc) or _alloc.geplant() <= 0:
		_wechsel_warnung = null
		return true
	if _alloc.warnung_aktiv() and typeof(_wechsel_warnung) == typeof(ziel) \
			and _wechsel_warnung == ziel:
		_wechsel_warnung = null
		return true
	_wechsel_warnung = ziel
	_alloc.warnung_zeigen()
	return false


## Zurück dorthin, wo das Inventar geöffnet wurde (Dungeon, Stadt oder Menü).
func _go_back() -> void:
	if not _wechsel_erlaubt(&"zurueck"):
		return
	var target := GameState.ui_return_scene
	GameState.ui_return_scene = ""
	if target.is_empty():
		target = MAIN_SCENE
	Blende.zu(target, Blende.Art.MENUE)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		_tastatur = true
	elif event is InputEventMouseButton and event.pressed:
		_tastatur = false


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	# Esc übernimmt die Bildschirm-Vorlage; die Inventar-Taste schließt auch.
	if event.is_action_pressed(&"open_inventory"):
		get_viewport().set_input_as_handled()
		_go_back()
	elif event.keycode == KEY_CTRL:
		_vergleich = not _vergleich
		_vergleich_aktualisieren()
		_popup_zeigen(_hover_item, false, _popup_anker)


## Wenig Breite (Oberfläche größer gestellt): der Tränke-Reiter rückt zusammen.
## Die breite Anordnung braucht gemessen etwa 1250 px.
func _schmal() -> bool:
	return get_viewport_rect().size.x < 1250.0


## Kantenlänge eines Trankplatzes.
func _platz_groesse() -> int:
	return 34 if _schmal() else PLATZ_GROESSE


func _process(_delta: float) -> void:
	if _popup == null or not is_instance_valid(_popup):
		return
	_popup.reset_size()  # ohne Container wächst die Karte sonst nie zurück
	var groesse := _popup.size
	# Höher als der Schirm (Oberfläche größer gestellt): die Karte verkleinern —
	# über die Ebene, damit das Einblenden der Karte ungestört bleibt.
	var f := minf(1.0, (get_viewport_rect().size.y - 16.0) / maxf(1.0, groesse.y))
	_popup_ebene.scale = Vector2(f, f)
	var bild := get_viewport_rect().size / f
	# Tastatur: Karte neben der fokussierten Kachel, nie aus dem Bild.
	if _popup_anker != null and is_instance_valid(_popup_anker) and _popup_anker.is_visible_in_tree():
		var rahmen := _popup_anker.get_global_rect()
		rahmen = Rect2(rahmen.position / f, rahmen.size / f)
		var stelle := Vector2(rahmen.end.x + 10, rahmen.position.y)
		if stelle.x + groesse.x > bild.x - 8:
			stelle.x = rahmen.position.x - groesse.x - 10
		stelle.y = clampf(stelle.y, 8, maxf(8, bild.y - groesse.y - 8))
		_popup.position = stelle
		return
	_popup.position = karte_an_maus(get_viewport().get_mouse_position() / f, groesse, bild)


## Lage der Karte neben der Maus: rechts unten davon, sonst links, und immer
## ganz im Bild — auch wenn der Zeiger schon außerhalb des Fensters steht.
static func karte_an_maus(maus: Vector2, groesse: Vector2, bild: Vector2) -> Vector2:
	var pos := maus + Vector2(18, 18)
	if pos.x + groesse.x > bild.x - 8:
		pos.x = maus.x - groesse.x - 18
	return Vector2(clampf(pos.x, 8, maxf(8, bild.x - groesse.x - 8)),
		clampf(pos.y, 8, maxf(8, bild.y - groesse.y - 8)))


# --- Aktionen -------------------------------------------------------------------

func _on_equip(item: ItemInstance) -> void:
	GameState.inventory.erase(item)
	# Kann mehrere Items verdrängen (z.B. Zweihänder ersetzt Waffe + Schild).
	for replaced in _selected.equip(item):
		GameState.inventory.append(replaced)
	_auswahl = item
	_auswahl_ausgeruestet = true
	Sfx.play(&"ausruesten")
	_refresh()


func _on_unequip(slot: Enums.EquipSlot) -> void:
	var item := _selected.unequip(slot)
	if item != null:
		GameState.inventory.append(item)
		_auswahl = item
		_auswahl_ausgeruestet = false
	_refresh()


func _on_sell(item: ItemInstance) -> void:
	var stelle := _raster_stelle(item)
	var preis := LootGenerator.sell_price(item)
	GameState.inventory.erase(item)
	GameState.gold += preis
	if _auswahl == item:
		_auswahl = null
	_verkauf_fragt = null
	_meldung = Loc.pick("Verkauft: %s, +%d Gold", "Sold: %s, +%d gold") % [item.get_display_name(), preis]
	Sfx.play(&"gold")
	_taschen_geaendert()
	_fokus_ins_raster(stelle)


## QoL: der Stapel grauer Items geht mit einem Klick zu Gold (zweiter Klick bestätigt).
func _on_sell_commons() -> void:
	var ergebnis := GameState.gewoehnliche_verkaufen()
	_commons_fragt = false
	if _auswahl != null and not _auswahl_ausgeruestet and not GameState.inventory.has(_auswahl):
		_auswahl = null
	_meldung = Loc.pick("Gewöhnliche verkauft: %d Teile, +%d Gold", "Commons sold: %d items, +%d gold") \
		% [int(ergebnis["anzahl"]), int(ergebnis["gold"])]
	Sfx.play(&"gold")
	_taschen_geaendert()
	_fokus_ins_raster(0)


## Nach einem Verkauf: wartende Beute nachrücken, Zähler, Raster und
## Aktionen auffrischen — Figur und Slots bleiben, wie sie sind.
func _taschen_geaendert() -> void:
	var aufgenommen := GameState.warteliste_nachruecken()
	if aufgenommen > 0:
		_meldung += Loc.pick(" · aus der Warteliste aufgenommen: %d", " · taken in from the waiting list: %d") % aufgenommen
	_gold_label.text = "Gold: %d" % GameState.gold
	_taschen_anzeigen()
	_filter_aktualisieren()
	_raster_aufbauen()
	_markierungen()
	_refresh_aktionen()


## Auswahl ändern, ohne etwas neu zu bauen: Markierung + Aktionszeile.
func _auswahl_setzen(item: ItemInstance, ausgeruestet: bool) -> void:
	_auswahl = item
	_auswahl_ausgeruestet = ausgeruestet and item != null
	_verkauf_fragt = null
	_commons_fragt = false
	_meldung = ""
	_markierungen()
	_refresh_aktionen()


## Slot angeklickt: zeigt im Raster, was hineinpasst, und wählt sein Item.
func _slot_waehlen(slot: Enums.EquipSlot, item: ItemInstance) -> void:
	var filter := _filter_fuer(slot)
	if filter != _slot_filter:
		_slot_filter = filter
		_seite = 0
		_filter_aktualisieren()
		_raster_aufbauen()
	_auswahl_setzen(item, item != null)


func _filter_waehlen(filter: int) -> void:
	_slot_filter = filter
	_seite = 0
	_filter_aktualisieren()
	_raster_aufbauen()
	_markierungen()


# --- UI-Aufbau ------------------------------------------------------------------

func _build_layout() -> void:
	var b := Bildschirm.bauen(self, Loc.pick("Ausrüstung & Inventar", "Equipment & inventory"), &"lager",
		_go_back, ziel_name(GameState.ui_return_scene))
	b.zurueck.tooltip_text = Loc.pick("Zurück (Esc / %s)", "Back (Esc / %s)") % Settings.key_name(&"open_inventory")
	_vergleich_label = b.info("", UiTheme.INFO)
	_taschen_label = b.info("", UiTheme.TEXT)
	_gold_label = b.info("")
	_studio = PortraitStudio.new()
	add_child(_studio)
	_popup_ebene = CanvasLayer.new()
	_popup_ebene.layer = 80
	add_child(_popup_ebene)

	# Oben die Heldenleiste über die volle Breite (bricht bei 4 langen Namen
	# notfalls um, statt die Szene über den Bildrand zu schieben).
	_char_bar = HFlowContainer.new()
	_char_bar.add_theme_constant_override("h_separation", 8)
	_char_bar.add_theme_constant_override("v_separation", 6)
	b.inhalt.add_child(_char_bar)
	# Tastatur: Die Tafel mit den Zahlen eines Helden steht unter der Leiste,
	# nicht über den Nachbarn, zu denen A/D führt.
	UiTheme.fokus_tafel_platz(_char_bar, SIDE_BOTTOM, [_char_bar])
	# Darunter, eingerückt, die Reiter (Spieltest: neben Name und Level wirkte
	# alles wie EIN gemeinsames Inventar). Links eine Tafel des gewählten
	# Helden mit seinem Namen — Ausrüstung und Werte gehören ihm. Rechts eine
	# eigene Tafel „Gruppe“: Taschen, Gold und Materialien teilen sich alle
	# Helden (GameState.inventory/materials); der Reiter Tränke zeigt die
	# Inventare aller Helden und den gemeinsamen Vorrat.
	var reiter_zeile := HBoxContainer.new()
	reiter_zeile.add_theme_constant_override("separation", 16)
	var einzug := MarginContainer.new()
	einzug.add_theme_constant_override("margin_left", 24)
	einzug.add_child(reiter_zeile)
	b.inhalt.add_child(einzug)
	var held_reiter := HBoxContainer.new()
	held_reiter.add_theme_constant_override("separation", 6)
	# Goldener Rahmen wie der gewählte Helden-Knopf darüber.
	var held_tafel := _reiter_tafel(held_reiter, "tafel_aktiv")
	held_tafel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reiter_zeile.add_child(held_tafel)
	_held_titel = Label.new()
	_held_titel.add_theme_color_override("font_color", UiTheme.GOLD)
	held_reiter.add_child(_held_titel)
	var gruppe_reiter := HBoxContainer.new()
	gruppe_reiter.add_theme_constant_override("separation", 6)
	reiter_zeile.add_child(_reiter_tafel(gruppe_reiter, "tafel"))
	var gruppe_titel := Label.new()
	gruppe_titel.text = Loc.pick("Gruppe (gemeinsam):", "Party (shared):")
	gruppe_titel.add_theme_color_override("font_color", UiTheme.GOLD)
	gruppe_reiter.add_child(gruppe_titel)
	for eintrag in [[&"ausruestung", Loc.pick("Ausrüstung", "Equipment"), held_reiter],
			[&"werte", Loc.pick("Werte & Statuspunkte", "Stats & points"), held_reiter],
			[&"traenke", Loc.pick("Tränke & Feldzauber", "Potions & field spells"), gruppe_reiter],
			[&"material", Loc.pick("Materialien", "Materials"), gruppe_reiter]]:
		var knopf := Button.new()
		knopf.text = eintrag[1]
		# Breit: W/S von der Heldenleiste und vom Inhalt landen auf dem Reiter
		# darunter/darüber, statt über die Zeile hinwegzuspringen.
		knopf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id: StringName = eintrag[0]
		knopf.pressed.connect(func() -> void:
			if id == _tab or not _wechsel_erlaubt(id):
				return
			_tab = id
			# Die Ergebniszeile gehört zu dem Reiter, in dem sie entstand — sonst
			# stand das Feldzauber-Ergebnis später veraltet bei der Ausrüstung.
			_meldung = ""
			_popup_zeigen(null)
			_refresh())
		(eintrag[2] as Control).add_child(knopf)
		_tab_buttons[id] = knopf

	# Container, damit die Höhe der Seite bei der Bildschirm-Vorlage ankommt
	# (sonst scrollt sie bei großer Oberfläche nicht).
	var seiten := MarginContainer.new()
	seiten.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.inhalt.add_child(seiten)
	_seiten[&"ausruestung"] = _baue_ausruestung_seite()
	_seiten[&"werte"] = _baue_werte_seite()
	_seiten[&"traenke"] = _baue_traenke_seite()
	_seiten[&"material"] = _baue_listen_seite(Loc.pick("Materialien", "Materials"))
	_material_list = _seiten[&"material"].get_meta(&"liste")
	for id in _seiten:
		seiten.add_child(_seiten[id])


## Flache Tafel um eine Reiter-Zeile: oben/unten knapp (die Ausrüstungs-
## Seite braucht bei 720 px jede Zeile), seitlich Luft zum Rahmen.
func _reiter_tafel(kind: Control, art: String) -> PanelContainer:
	var tafel := Bildschirm.tafel(kind)
	var stil := UiHolz.box_mit_rand(art, 6)
	stil.content_margin_left = 12
	stil.content_margin_right = 12
	tafel.add_theme_stylebox_override("panel", stil)
	return tafel


func _baue_ausruestung_seite() -> Control:
	var zeile := HBoxContainer.new()
	zeile.add_theme_constant_override("separation", 16)

	# Links: Figur, Waffenset, Slots. Bei wenig Höhe (Oberfläche größer
	# gestellt) steht die Figur neben den Plätzen statt darüber.
	var niedrig := Bildschirm.ist_niedrig(self)
	var links := VBoxContainer.new()
	links.add_theme_constant_override("separation", 8)
	var links_tafel := Bildschirm.tafel(links)
	zeile.add_child(links_tafel)
	_vorschau = FigurenVorschau.new(Vector2i(120, 150) if niedrig else Vector2i(150, 170))
	if not niedrig:
		var figur_zeile := HBoxContainer.new()
		figur_zeile.alignment = BoxContainer.ALIGNMENT_CENTER
		links.add_child(figur_zeile)
		figur_zeile.add_child(_vorschau)
	_set_zeile = HBoxContainer.new()
	_set_zeile.add_theme_constant_override("separation", 8)
	links.add_child(_set_zeile)
	_puppe = GridContainer.new()
	_puppe.columns = 3
	_puppe.add_theme_constant_override("h_separation", 8)
	_puppe.add_theme_constant_override("v_separation", 8)
	var puppe_zeile := HBoxContainer.new()
	puppe_zeile.alignment = BoxContainer.ALIGNMENT_CENTER
	puppe_zeile.add_theme_constant_override("separation", 8)
	if niedrig:
		puppe_zeile.add_child(_vorschau)
	puppe_zeile.add_child(_puppe)
	links.add_child(puppe_zeile)

	# Rechts: Filter, Raster, Aktionen.
	var rechts := VBoxContainer.new()
	rechts.add_theme_constant_override("separation", 8)
	var rechts_tafel := Bildschirm.tafel(rechts)
	rechts_tafel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zeile.add_child(rechts_tafel)
	_filter_leiste = HFlowContainer.new()
	_filter_leiste.add_theme_constant_override("h_separation", 6)
	_filter_leiste.add_theme_constant_override("v_separation", 6)
	rechts.add_child(_filter_leiste)
	# Die Taschen gehören der ganzen Gruppe, nicht dem gewählten Helden.
	var taschen_titel := Label.new()
	taschen_titel.text = Loc.pick("Taschen der Gruppe:", "Party bags:")
	taschen_titel.add_theme_color_override("font_color", UiTheme.GOLD)
	taschen_titel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_filter_leiste.add_child(taschen_titel)
	# Filter: Alle + je Slot-Art (mit Anzahl) — einmal gebaut, nur aufgefrischt.
	for filter in FILTER:
		var knopf := Button.new()
		var f: int = filter
		knopf.pressed.connect(func() -> void: _filter_waehlen(f))
		_filter_leiste.add_child(knopf)
		_filter_knoepfe[filter] = knopf
	var scroll := ScrollContainer.new()
	Bildschirm.kanten(scroll)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true  # Tastatur: die fokussierte Kachel bleibt im Bild
	if niedrig:
		scroll.custom_minimum_size.y = 150.0  # zwei Kachelreihen
	# Leere Taschenfläche nimmt ausgerüstete Gegenstände an (= ablegen).
	scroll.set_drag_forwarding(Callable(), _passt_in_taschen, _in_taschen_ablegen)
	rechts.add_child(scroll)
	_raster_scroll = scroll
	scroll.resized.connect(func() -> void: _seite_pruefen.call_deferred())
	_raster = HFlowContainer.new()
	_raster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_raster.add_theme_constant_override("h_separation", 6)
	_raster.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_raster)
	_leer_label = Label.new()
	_leer_label.text = Loc.pick("Nichts Passendes in den Taschen — Beute gibt es in den Dungeons, in der Schmiede und beim Händler.",
		"Nothing fitting in your bags — loot awaits in the dungeons, at the smithy and the merchant.")
	_leer_label.modulate = UiTheme.BLASS
	_leer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_leer_label.custom_minimum_size = Vector2(300, 0)
	_raster.add_child(_leer_label)
	# Seiten (_je_seite Kacheln je Seite), nur sichtbar, wenn es mehrere gibt.
	_seiten_zeile = HBoxContainer.new()
	_seiten_zeile.alignment = BoxContainer.ALIGNMENT_CENTER
	_seiten_zeile.add_theme_constant_override("separation", 8)
	rechts.add_child(_seiten_zeile)
	_seite_zurueck = Button.new()
	_seite_zurueck.text = Loc.pick("« Seite zurück", "« Previous page")
	_seite_zurueck.pressed.connect(func() -> void: _seite_blaettern(-1))
	_seiten_zeile.add_child(_seite_zurueck)
	_seite_label = Label.new()
	_seiten_zeile.add_child(_seite_label)
	_seite_weiter = Button.new()
	_seite_weiter.text = Loc.pick("Seite vor »", "Next page »")
	_seite_weiter.pressed.connect(func() -> void: _seite_blaettern(1))
	_seiten_zeile.add_child(_seite_weiter)
	_aktion_zeile = HBoxContainer.new()
	_aktion_zeile.add_theme_constant_override("separation", 8)
	rechts.add_child(_aktion_zeile)
	return zeile


func _baue_werte_seite() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_stats_label = Label.new()
	_stats_label.add_theme_font_size_override("font_size", 14)
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_stats_label)
	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 2)
	box.add_child(_stats_box)
	var scroll := ScrollContainer.new()
	Bildschirm.kanten(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true  # Tastatur: Punkte-Knöpfe unten scrollen ins Bild
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return Bildschirm.tafel(scroll)


func _baue_listen_seite(_titel: String) -> Control:
	var teile := Bildschirm.scroll_liste(4)
	var tafel := Bildschirm.tafel(teile[0])
	tafel.set_meta(&"liste", teile[1])
	return tafel


## Reiter Tränke: links Feldzauber und die Inventare der Helden, rechts der
## Vorrat. Jede Seite scrollt für sich — die Plätze der Helden bleiben im
## Bild, während man durch einen langen Vorrat geht.
func _baue_traenke_seite() -> Control:
	var zeile := HBoxContainer.new()
	zeile.add_theme_constant_override("separation", 16)
	var links := Bildschirm.scroll_liste(6)
	_inventory_list = links[1]
	var links_tafel := Bildschirm.tafel(links[0])
	links_tafel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zeile.add_child(links_tafel)
	var spalte := VBoxContainer.new()
	spalte.add_theme_constant_override("separation", 8)
	_vorrat_kopf = VBoxContainer.new()
	_vorrat_kopf.add_theme_constant_override("separation", 2)
	spalte.add_child(_vorrat_kopf)
	var rechts := Bildschirm.scroll_liste(4)
	_vorrat_list = rechts[1]
	spalte.add_child(rechts[0])
	_vorrat_tafel = Bildschirm.tafel(spalte)
	_vorrat_tafel.custom_minimum_size.x = 345 if _schmal() else 430
	zeile.add_child(_vorrat_tafel)
	return zeile


# --- Aktualisieren --------------------------------------------------------------

func _refresh() -> void:
	# Beim Öffnen und wenn Platz frei wurde (z. B. in einen leeren Slot
	# angelegt): wartende Beute rückt nach.
	var aufgenommen := GameState.warteliste_nachruecken()
	if aufgenommen > 0:
		_meldung = Loc.pick("Aus der Warteliste aufgenommen: %d", "Taken in from the waiting list: %d") % aufgenommen
	_gold_label.text = "Gold: %d" % GameState.gold
	_taschen_anzeigen()
	_verkauf_fragt = null
	_commons_fragt = false
	_vergleich_aktualisieren()
	for id in _seiten:
		_seiten[id].visible = id == _tab
		UiTheme.als_aktiv(_tab_buttons[id], id == _tab)

	# Tastatur: lag der Fokus auf einem Helden-Knopf, bleibt er an derselben Stelle.
	var fokus_held := -1
	for child in _char_bar.get_children():
		if (child as Control).has_focus():
			fokus_held = child.get_index()
		child.queue_free()
	# S aus der Heldenleiste immer auf die Reiter darunter (unter dem ersten
	# Helden steht sonst nur der Name, und WASD sprang ins Raster).
	var reiter_ziel: Button = _tab_buttons[&"werte" if _tab == &"ausruestung" else &"ausruestung"]
	var eigene := GameState.eigene_helden()
	for member in eigene:
		var button := Button.new()
		button.text = "%s (Lv. %d)" % [member.display_name, member.level]
		button.icon = _studio.textur(FigurenBau.schluessel_fuer(member),
			func() -> Node3D: return FigurenBau.held_aus(member))
		button.add_theme_constant_override("icon_max_width", 30)
		UiTheme.als_aktiv(button, member == _selected)
		button.pressed.connect(func() -> void:
			if member == _selected or not _wechsel_erlaubt(member):
				return
			_respec_id = 0
			_selected = member
			if _auswahl_ausgeruestet:
				_auswahl = null
			_refresh())
		_char_bar.add_child(button)
		_zustand_zeigen(button, member)
		button.focus_neighbor_bottom = button.get_path_to(reiter_ziel)
		if eigene.find(member) == fokus_held:
			button.grab_focus.call_deferred()
	_held_titel.text = "%s:" % _selected.display_name

	match _tab:
		&"ausruestung":
			_refresh_ausruestung()
		&"werte":
			_stats_label.text = _char_summary(_selected)
			_rebuild_stat_allocation()
		&"traenke":
			_refresh_traenke()
		&"material":
			_refresh_material()


## Zustand des Helden in seinem Knopf der Heldenleiste: unter Bild und Name
## ein Streifen mit HP- und MP-Balken, daneben die Leiden (Kürzel und Stacks)
## oder „gefallen“; die genauen Zahlen stehen im Tooltip. Tränke und
## Feldzauber wirken auf den hier gewählten Helden — wer was braucht, steht so
## vor dem Wirken da. Der Knopf muss im Baum hängen (Stile und Maße kommen aus
## dem Theme). Alles im Streifen lässt Maus und Fokus durch: der Knopf bleibt
## der Knopf.
func _zustand_zeigen(button: Button, held: Combatant) -> void:
	button.tooltip_text = PartyZustand.zeile(held)
	# Platz schaffen: dieselben Knopf-Stile, unten um den Streifen höher — Bild
	# und Name rücken nach oben, statt vom Streifen überdeckt zu werden.
	for zustand in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.add_theme_stylebox_override(zustand, _stil_mit_streifen(button.get_theme_stylebox(zustand)))
	var rand := button.get_theme_stylebox("normal")
	var streifen := HBoxContainer.new()
	streifen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	streifen.add_theme_constant_override("separation", 6)
	button.add_child(streifen)
	streifen.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	streifen.offset_left = rand.get_margin(SIDE_LEFT)
	streifen.offset_right = -rand.get_margin(SIDE_RIGHT)
	streifen.offset_bottom = STREIFEN_HOEHE + STREIFEN_ABSTAND - rand.get_margin(SIDE_BOTTOM)
	streifen.offset_top = streifen.offset_bottom - STREIFEN_HOEHE

	var balken := VBoxContainer.new()
	balken.mouse_filter = Control.MOUSE_FILTER_IGNORE
	balken.alignment = BoxContainer.ALIGNMENT_CENTER
	balken.add_theme_constant_override("separation", 2)
	balken.custom_minimum_size.x = STREIFEN_BALKEN_BREITE
	balken.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	streifen.add_child(balken)
	var hp := PartyZustand.hp_balken(6, false)
	var mp := PartyZustand.mp_balken(4, false)
	for leiste: ProgressBar in [hp, mp]:
		leiste.mouse_filter = Control.MOUSE_FILTER_IGNORE
		balken.add_child(leiste)
	PartyZustand.balken_spiegeln(hp, mp, held)

	var marken := PartyZustand.marken()
	marken.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	streifen.add_child(marken)
	PartyZustand.marken_setzen(marken, held)
	# Die Marken-Reihe bräche neben den Balken auf ihre schmalste Breite um
	# (drei Zeilen): die Breite einer Zeile fordern.
	var breite := 0.0
	for marke: Control in marken.get_children():
		breite += marke.get_combined_minimum_size().x
	marken.custom_minimum_size.x = breite \
		+ marken.get_theme_constant("h_separation") * maxi(0, marken.get_child_count() - 1)
	if not held.is_alive():
		var gefallen := KampfUi.chip(PartyZustand.gefallen_text(), KampfUi.HP_KRITISCH)
		gefallen.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		streifen.add_child(gefallen)
	# Kurzer Name, mehrere Leiden: der Knopf wird so breit wie sein Streifen.
	button.custom_minimum_size.x = streifen.get_combined_minimum_size().x \
		+ rand.get_margin(SIDE_LEFT) + rand.get_margin(SIDE_RIGHT)


## Knopf-Stil mit Platz für den Zustandsstreifen unter dem Inhalt — je Stil
## des Themes eine Kopie, die sich alle Heldenknöpfe teilen.
func _stil_mit_streifen(stil: StyleBox) -> StyleBox:
	if not _held_stile.has(stil):
		var kopie := stil.duplicate() as StyleBox
		kopie.content_margin_bottom = stil.get_margin(SIDE_BOTTOM) + STREIFEN_HOEHE + STREIFEN_ABSTAND
		_held_stile[stil] = kopie
	return _held_stile[stil]


## Kopfzeile: Taschen-Stand und wartende Beute (Taschenlimit).
func _taschen_anzeigen() -> void:
	_taschen_label.text = Loc.pick("Taschen: %d/%d", "Bags: %d/%d") \
		% [GameState.inventory.size(), GameState.TASCHEN_LIMIT]
	if not GameState.beute_warteliste.is_empty():
		_taschen_label.text += Loc.pick("  ·  wartend: %d", "  ·  waiting: %d") % GameState.beute_warteliste.size()


func _vergleich_aktualisieren() -> void:
	_vergleich_label.text = Loc.pick("Vergleich: %s  [Strg]", "Compare: %s  [Ctrl]") \
		% (Loc.pick("an", "on") if _vergleich else Loc.pick("aus", "off"))


func _refresh_ausruestung() -> void:
	# Figur neu aufbauen: Waffenwechsel/Ablegen sieht man sofort am Helden.
	_vorschau.zeige(FigurenBau.held_aus(_selected))
	if _auswahl_ausgeruestet and not _selected.equipment.values().has(_auswahl):
		_auswahl = null
	if not _auswahl_ausgeruestet and _auswahl != null and not GameState.inventory.has(_auswahl):
		_auswahl = null

	# Waffenset-Umschalter: Haupt-/Nebenhand existieren doppelt (Set A/B).
	for child in _set_zeile.get_children():
		child.queue_free()
	var set_label := Label.new()
	set_label.text = Loc.pick("Waffenset %s", "Weapon set %s") % ("A" if _selected.active_weapon_set == 0 else "B")
	set_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_set_zeile.add_child(set_label)
	var set_swap := Button.new()
	var other_weapon: ItemInstance = _selected.weapon_set_b.get(Enums.EquipSlot.WEAPON)
	set_swap.text = Loc.pick("Wechseln » %s", "Swap » %s") \
		% (other_weapon.basis_name() if other_weapon != null else Loc.pick("(leer)", "(empty)"))
	set_swap.tooltip_text = Loc.pick(
		"Tauscht Haupt- und Nebenhand gegen das andere Set.\nZum Bestücken: wechseln, dann Waffen anlegen.\nIm Kampf ist der Wechsel eine freie Aktion.",
		"Swaps main and off hand with the other set.\nTo fill it: swap, then equip weapons.\nSwapping in battle is a free action.")
	set_swap.pressed.connect(func() -> void:
		_selected.swap_weapon_set()
		GameState.save_game()
		Sfx.play(&"bestaetigen")
		_refresh())
	_set_zeile.add_child(set_swap)

	# Slots um die Figur (neu gebaut — der Tastatur-Fokus bleibt auf dem Slot).
	var fokus_slot := -1
	for slot in _slot_kacheln:
		if is_instance_valid(_slot_kacheln[slot]) and (_slot_kacheln[slot] as Control).has_focus():
			fokus_slot = slot
	for child in _puppe.get_children():
		child.queue_free()
	_slot_kacheln.clear()
	for eintrag in PUPPE:
		var slot: Enums.EquipSlot = eintrag[0]
		var item: ItemInstance = _selected.equipment.get(slot)
		var kachel := _kachel(item, ItemInfo.slot_name(slot), 72)
		# Auswahl erst beim Loslassen — ein Neuaufbau beim Drücken würde das
		# Ziehen abbrechen. Doppelklick legt ab. E: auswählen, nochmal E legt ab.
		kachel.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed and event.double_click and item != null:
					_on_unequip(slot)
				elif not event.pressed:
					_slot_waehlen(slot, item)
			elif event.is_action_pressed(&"ui_accept"):
				kachel.accept_event()
				if item != null and item == _auswahl and _auswahl_ausgeruestet:
					_on_unequip(slot)
				else:
					_slot_waehlen(slot, item))
		kachel.mouse_entered.connect(func() -> void: _popup_zeigen(item, true))
		kachel.mouse_exited.connect(_popup_maus_weg)
		kachel.focus_entered.connect(func() -> void: _kachel_fokus(kachel, item, true))
		kachel.focus_exited.connect(func() -> void: _kachel_fokus_weg(kachel))
		# KI-Brücke: Kachel wie ein Knopf (Auswahl + Info-Karte).
		kachel.set_meta(&"ki_text", "%s: %s" % [ItemInfo.slot_name(slot),
			"%s (Lv %d) — %s" % [item.get_display_name(), item.item_level, ItemInfo.kurz(item)]
			if item != null else Loc.pick("leer", "empty")])
		kachel.set_meta(&"ki_klick", func() -> void:
			_slot_waehlen(slot, item)
			_popup_zeigen(item, true))
		# Drag & Drop: Gegenstand auf den Slot ziehen = anlegen; vom Slot in
		# die Taschen ziehen = ablegen.
		kachel.set_drag_forwarding(
			func(_pos: Vector2) -> Variant: return _ziehen_starten(item, slot),
			func(_pos: Vector2, daten: Variant) -> bool: return _passt_auf_slot(daten, slot),
			func(_pos: Vector2, daten: Variant) -> void: _auf_slot_ablegen(daten, slot))
		_slot_kacheln[slot] = kachel
		_puppe.add_child(kachel)
		if slot == fokus_slot:
			kachel.grab_focus()

	_filter_aktualisieren()
	_raster_aufbauen()
	_markierungen()
	_refresh_aktionen()


## Filterknöpfe: Anzahl je Slot-Art in EINEM Durchlauf (statt 9 × alle Teile).
func _filter_aktualisieren() -> void:
	var anzahl := {ALLE: GameState.inventory.size()}
	for item in GameState.inventory:
		var slot := int(item.base.slot)
		anzahl[slot] = int(anzahl.get(slot, 0)) + 1
		# Leichte Waffen passen auch in die Nebenhand (wie _passt).
		if item.base.light and item.base.slot == Enums.EquipSlot.WEAPON:
			anzahl[Enums.EquipSlot.OFF_HAND] = int(anzahl.get(Enums.EquipSlot.OFF_HAND, 0)) + 1
	for filter in _filter_knoepfe:
		var knopf: Button = _filter_knoepfe[filter]
		knopf.text = "%s (%d)" % [Loc.pick("Alle", "All") if filter == ALLE else ItemInfo.slot_name(filter),
			int(anzahl.get(filter, 0))]
		UiTheme.als_aktiv(knopf, filter == _slot_filter)


## Taschen-Raster: beste Rarität zuerst, dann höheres Level — seitenweise.
## Vorhandene Kacheln bleiben (gleicher Gegenstand = gleiche Kachel), nur
## Neue werden gebaut und Verschwundene entfernt.
func _raster_aufbauen() -> void:
	var liste: Array[ItemInstance] = []
	for item in GameState.inventory:
		if _passt(item, _slot_filter):
			liste.append(item)
	liste.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool:
		if a.rarity != b.rarity:
			return a.rarity > b.rarity
		if a.item_level != b.item_level:
			return a.item_level > b.item_level
		return a.base.slot < b.base.slot)
	_teile_gefiltert = liste.size()
	_je_seite = _seiten_groesse(liste.size())
	var seiten := maxi(1, ceili(liste.size() / float(_je_seite)))
	_seite = clampi(_seite, 0, seiten - 1)
	var seite := liste.slice(_seite * _je_seite, (_seite + 1) * _je_seite)
	var auf_seite := {}
	for item in seite:
		auf_seite[item] = true

	# Verschwundene entfernen. Lag der Fokus auf einer davon, rückt er auf
	# die Kachel, die danach an derselben Stelle steht.
	var fokus := get_viewport().gui_get_focus_owner()
	var fokus_stelle := -1
	if fokus != null and fokus.get_parent() == _raster and fokus is PanelContainer:
		fokus_stelle = fokus.get_index() - 1  # Index 0 ist der Leer-Hinweis
	for item in _bag_kacheln.keys():
		if auf_seite.has(item):
			continue
		var alt: Control = _bag_kacheln[item]
		if alt == _popup_anker:
			_popup_zeigen(null)
		_raster.remove_child(alt)
		alt.queue_free()
		_bag_kacheln.erase(item)
	_leer_label.visible = liste.is_empty()
	for i in seite.size():
		var item: ItemInstance = seite[i]
		var kachel: PanelContainer = _bag_kacheln.get(item)
		if kachel == null:
			kachel = _bag_kachel(item)
			_bag_kacheln[item] = kachel
			_raster.add_child(kachel)
		_raster.move_child(kachel, i + 1)

	_seiten_zeile.visible = seiten > 1
	_seite_label.text = Loc.pick("Seite %d/%d  ·  %d Teile", "Page %d/%d  ·  %d items") \
		% [_seite + 1, seiten, liste.size()]
	_seite_zurueck.disabled = _seite <= 0
	_seite_weiter.disabled = _seite >= seiten - 1
	if fokus_stelle >= 0 and get_viewport().gui_get_focus_owner() == null:
		_fokus_ins_raster(fokus_stelle)


## Seitengröße für das Raster, so wie es gerade steht.
func _seiten_groesse(teile: int) -> int:
	var zeile := _seiten_zeile.get_combined_minimum_size().y \
		+ (_seiten_zeile.get_parent() as Control).get_theme_constant("separation")
	var flaeche := _raster_scroll.size
	if _seiten_zeile.visible:
		flaeche.y += zeile  # Fläche ohne Seitenzeile
	return kacheln_je_seite(flaeche, zeile, teile)


## So viele Kacheln, wie in ganzen Reihen passen (höchstens SEITE_GROESSE):
## keine Reihe steht halb abgeschnitten über der Seitenzeile. `flaeche` ist
## das Raster ohne Seitenzeile; die kostet `zeile` an Höhe, sobald nicht alle
## `teile` auf eine Seite gehen.
static func kacheln_je_seite(flaeche: Vector2, zeile: float, teile: int) -> int:
	const ABSTAND := 6.0
	var schritt := KACHEL + ABSTAND
	var spalten := int((flaeche.x + ABSTAND) / schritt)
	if spalten < 1 or flaeche.y < KACHEL:
		return SEITE_GROESSE  # noch kein Layout — _seite_pruefen holt es nach
	if teile <= mini(spalten * int((flaeche.y + ABSTAND) / schritt), SEITE_GROESSE):
		return maxi(teile, 1)
	var reihen := maxi(1, int((flaeche.y - zeile + ABSTAND) / schritt))
	return mini(spalten * reihen, SEITE_GROESSE)


## Nach einer Größenänderung: passt die Seite noch in ganzen Reihen?
func _seite_pruefen() -> void:
	if is_inside_tree() and _seiten_groesse(_teile_gefiltert) != _je_seite:
		_raster_aufbauen()
		_markierungen()


## Kachel eines Taschen-Gegenstands (mit Maus, Tastatur, Drag & Drop, KI).
func _bag_kachel(item: ItemInstance) -> PanelContainer:
	var kachel := _kachel(item, "", KACHEL)
	kachel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if not GameState.inventory.has(item):
				return  # gerade angelegt oder verkauft (Doppelklick-Rest)
			if event.pressed and event.double_click:
				_on_equip(item)
			elif not event.pressed:
				_auswahl_setzen(item, false)
		elif event.is_action_pressed(&"ui_accept") and GameState.inventory.has(item):
			kachel.accept_event()
			# E: erst auswählen, E auf dem Ausgewählten legt an (wie Doppelklick).
			if item == _auswahl and not _auswahl_ausgeruestet:
				_on_equip(item)
			else:
				_auswahl_setzen(item, false))
	kachel.mouse_entered.connect(func() -> void: _popup_zeigen(item))
	kachel.mouse_exited.connect(_popup_maus_weg)
	kachel.focus_entered.connect(func() -> void: _kachel_fokus(kachel, item, false))
	kachel.focus_exited.connect(func() -> void: _kachel_fokus_weg(kachel))
	kachel.set_meta(&"ki_text", Loc.pick("Tasche: %s (%s, Lv %d) — %s", "Bag: %s (%s, lv %d) — %s")
		% [item.get_display_name(), ItemInfo.raritaet_name(item.rarity), item.item_level, ItemInfo.kurz(item)])
	# KI-Brücke: Taschen-Kacheln bilden eine Gruppe (wird bei vielen gekürzt).
	kachel.set_meta(&"ki_gruppe", "tasche")
	kachel.set_meta(&"ki_klick", func() -> void:
		_auswahl_setzen(item, false)
		_popup_zeigen(item))
	kachel.set_drag_forwarding(
		func(_pos: Vector2) -> Variant: return _ziehen_starten(item, -1),
		_passt_in_taschen, _in_taschen_ablegen)
	return kachel


func _seite_blaettern(richtung: int) -> void:
	_seite += richtung
	_raster_aufbauen()
	_markierungen()
	_raster_scroll.scroll_vertical = 0


## Stelle eines Gegenstands auf der aktuellen Seite (-1 = nicht da).
func _raster_stelle(item: ItemInstance) -> int:
	var kachel: Control = _bag_kacheln.get(item)
	return kachel.get_index() - 1 if kachel != null else -1


## Tastatur: Fokus auf die Taschen-Kachel an Stelle `stelle` (sonst die
## letzte); gibt es keine, auf die Aktionszeile. Nur, wenn der Fokus gerade
## nirgends oder auf einem sterbenden Knopf liegt.
func _fokus_ins_raster(stelle: int) -> void:
	if stelle < 0:
		return
	var besitzer := get_viewport().gui_get_focus_owner()
	if besitzer != null and not besitzer.is_queued_for_deletion() and besitzer.is_visible_in_tree():
		return
	var kacheln: Array[Control] = []
	for kind in _raster.get_children():
		if kind is PanelContainer and not kind.is_queued_for_deletion():
			kacheln.append(kind)
	if kacheln.is_empty():
		(func() -> void: UiTheme.focus_first_button(_aktion_zeile)).call_deferred()
		return
	kacheln[clampi(stelle, 0, kacheln.size() - 1)].grab_focus()


## Rahmen: Gold = aktiver Slot-Filter, Weiß = Auswahl. Nur Stile, kein Neubau.
func _markierungen() -> void:
	for slot in _slot_kacheln:
		var kachel: PanelContainer = _slot_kacheln[slot]
		var item: ItemInstance = _selected.equipment.get(slot)
		var farbe := KEIN_RAHMEN
		if _filter_fuer(slot) == _slot_filter:
			farbe = UiTheme.GOLD
		if item != null and item == _auswahl:
			farbe = Color.WHITE
		_markieren(kachel, farbe)
	for item in _bag_kacheln:
		var gewaehlt: bool = item == _auswahl and not _auswahl_ausgeruestet
		_markieren(_bag_kacheln[item], Color.WHITE if gewaehlt else KEIN_RAHMEN)


func _refresh_aktionen() -> void:
	for child in _aktion_zeile.get_children():
		child.queue_free()
	# Umbrechen statt abschneiden: Hinweis, Meldung und Item-Name bleiben ganz lesbar.
	var info := Label.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_aktion_zeile.add_child(info)
	if _auswahl == null:
		if not _meldung.is_empty():
			info.text = _meldung
			info.add_theme_color_override("font_color", UiTheme.WERKSTOFF)
		else:
			info.text = Loc.pick("Ziehen auf einen Slot rüstet aus, zurück in die Taschen legt ab · Doppelklick oder zweimal E geht auch · Maus oder Fokus zeigt die Werte",
				"Drag onto a slot to equip, back into the bags to unequip · double-click or E twice works too · hover or focus shows the stats")
			info.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
			info.modulate = UiTheme.BLASS
	else:
		info.text = _auswahl.get_display_name()
		info.add_theme_color_override("font_color", LootGenerator.RARITY_COLORS[_auswahl.rarity])
		if _auswahl_ausgeruestet:
			var ablegen := Button.new()
			ablegen.text = Loc.pick("Ablegen", "Unequip")
			var slot := _slot_von(_auswahl)
			ablegen.pressed.connect(func() -> void: _on_unequip(slot))
			_aktion_zeile.add_child(ablegen)
		else:
			var anlegen := Button.new()
			anlegen.text = Loc.pick("Ausrüsten (%s)", "Equip (%s)") % _selected.display_name
			var item := _auswahl
			anlegen.pressed.connect(func() -> void: _on_equip(item))
			_aktion_zeile.add_child(anlegen)
			var verkaufen := Button.new()
			var preis := LootGenerator.sell_price(item)
			verkaufen.text = Loc.pick("Verkaufen (%d G)", "Sell (%d G)") % preis
			if _verkauf_fragt == item:
				verkaufen.text = Loc.pick("Wirklich verkaufen? (%d G)", "Really sell? (%d G)") % preis
			verkaufen.pressed.connect(func() -> void:
				# Ab Episch erst der zweite Klick (kein Rückkauf). Der erste
				# ändert nur den Text — der Fokus bleibt auf dem Knopf.
				if item.rarity >= Enums.Rarity.EPIC and _verkauf_fragt != item:
					_verkauf_fragt = item
					verkaufen.text = Loc.pick("Wirklich verkaufen? (%d G)", "Really sell? (%d G)") % preis
					return
				_on_sell(item))
			_aktion_zeile.add_child(verkaufen)
	var wert := GameState.gewoehnliche_wert()
	var anzahl := int(wert["anzahl"])
	if anzahl > 0:
		var sell_commons := Button.new()
		var gold := int(wert["gold"])
		sell_commons.text = Loc.pick("Gewöhnliche verkaufen (%d Teile, +%d Gold)",
			"Sell commons (%d items, +%d gold)") % [anzahl, gold]
		if _commons_fragt:
			sell_commons.text = Loc.pick("Wirklich %d verkaufen für %d Gold?", "Really sell %d for %d gold?") % [anzahl, gold]
		sell_commons.pressed.connect(func() -> void:
			if not _commons_fragt:
				_commons_fragt = true
				sell_commons.text = Loc.pick("Wirklich %d verkaufen für %d Gold?", "Really sell %d for %d gold?") % [anzahl, gold]
				return
			_on_sell_commons())
		_aktion_zeile.add_child(sell_commons)
	# Auto-Verkauf: Filter für Seltenheit, Art, Stufe und Werte (BeuteFilter).
	var auto_verkauf := Button.new()
	auto_verkauf.text = Loc.pick("Auto-Verkauf …", "Auto-sell …")
	auto_verkauf.pressed.connect(func() -> void: BeuteFilterFenster.oeffnen(self, _taschen_geaendert))
	_aktion_zeile.add_child(auto_verkauf)


func _refresh_traenke() -> void:
	# Die Zeilen werden neu gebaut: der Fokus bleibt auf dem gedrückten Knopf
	# (mehrmals E heilt mehrmals, statt dass der Fokus verloren geht). Nach
	# einer Trank-Aktion ändert sich die Zahl der Plätze davor — dann bestimmt
	# _trank_fokus das Ziel.
	if _trank_fokus.is_empty():
		UiTheme.fokus_retten(_inventory_list)
	# Ausblenden: Die alten Zeilen leben bis zum Ende des Bilds — ihre Knöpfe
	# dürfen bis dahin weder Fokus noch Druck bekommen.
	for child in _inventory_list.get_children():
		child.hide()
		child.queue_free()
	# Ergebnis des letzten Feldzaubers oder Tranks: hier, wo gewirkt wurde
	# (_meldung stand sonst nur in der Aktionszeile der Ausrüstungsseite).
	if not _meldung.is_empty():
		var ergebnis := Label.new()
		ergebnis.text = _meldung
		ergebnis.add_theme_color_override("font_color", UiTheme.WERKSTOFF)
		ergebnis.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inventory_list.add_child(ergebnis)
	_build_field_skill_section()
	_baue_helden_inventare()
	_baue_vorrat()
	_trank_fokus_setzen()


## Materialien nach Art gruppiert, mit Stufe.
func _refresh_material() -> void:
	for child in _material_list.get_children():
		child.queue_free()
	var arten := [[&"kraut", Loc.pick("Kräuter & Salze (Alchemie)", "Herbs & salts (alchemy)")],
		[&"erz", Loc.pick("Erz (Schmiede)", "Ore (smithy)")],
		[&"leder", Loc.pick("Leder (Schmiede)", "Leather (smithy)")],
		[&"kristall", Loc.pick("Kristall (Schmiede)", "Crystal (smithy)")],
		[&"rune", Loc.pick("Runen (Schmiede, garantieren Mindest-Rarität)", "Runes (smithy, guarantee a minimum rarity)")],
		[&"splitter", Loc.pick("Affix-Splitter (Schmiede, aus zerlegten Funden)", "Affix shards (smithy, from dismantled finds)")]]
	var irgendwas := false
	for art in arten:
		var zeilen: Array = []  # [Material-ID, Text]
		for id in MaterialLibrary.ids_der_art(art[0]):
			var anzahl := GameState.material_count(id)
			if anzahl > 0:
				var stufe := "" if art[0] in [&"kraut", &"rune"] \
					else "  (%s)" % MaterialLibrary.stufen_name(MaterialLibrary.stufe(id))
				zeilen.append([id, "%s ×%d%s" % [MaterialLibrary.display_name(id), anzahl, stufe]])
		if zeilen.is_empty():
			continue
		irgendwas = true
		_material_list.add_child(Bildschirm.ueberschrift(art[1]))
		for eintrag in zeilen:
			var zeile := HBoxContainer.new()
			zeile.add_theme_constant_override("separation", 8)
			zeile.add_child(UiHolz.icon(VorratIcons.material(_studio, eintrag[0]), 32))
			var text := Label.new()
			text.text = eintrag[1]
			zeile.add_child(text)
			_material_list.add_child(zeile)
	if not irgendwas:
		var leer := Label.new()
		leer.text = Loc.pick("Noch keine Materialien — Gegner und Truhen lassen sie fallen.",
			"No materials yet — enemies and chests drop them.")
		leer.modulate = UiTheme.BLASS
		_material_list.add_child(leer)


# --- Kacheln & Hover-Karte -----------------------------------------------------

## Kachel mit Item-Icon, Raritäts-Rahmen und Level (leer: Slot-Name).
## Fokussierbar (WASD + E) mit goldenem Fokusrahmen.
func _kachel(item: ItemInstance, leer_text: String, groesse: int) -> PanelContainer:
	var kachel := PanelContainer.new()
	kachel.custom_minimum_size = Vector2(groesse, groesse)
	kachel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	kachel.focus_mode = Control.FOCUS_ALL
	var stil := StyleBoxFlat.new()
	stil.set_corner_radius_all(8)
	stil.set_border_width_all(2)
	stil.set_content_margin_all(3)
	if item != null:
		var farbe: Color = LootGenerator.RARITY_COLORS[item.rarity]
		stil.bg_color = Color(UiTheme.HOLZ_TIEF.lerp(farbe, 0.1), 0.95)
		stil.border_color = farbe
	else:
		stil.bg_color = Color(UiTheme.KERBE, 0.8)
		stil.border_color = Color(UiTheme.MESSING, 0.25)
	kachel.add_theme_stylebox_override("panel", stil)
	kachel.set_meta(&"stil", stil)
	var lage := Control.new()
	lage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kachel.add_child(lage)
	if item != null:
		# Seltenheits-Schein hinter dem Icon (UiHolz.glanz), Icon mit Randlicht.
		var schein := TextureRect.new()
		schein.texture = UiHolz.glanz(LootGenerator.RARITY_COLORS[item.rarity])
		schein.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		schein.stretch_mode = TextureRect.STRETCH_SCALE
		schein.mouse_filter = Control.MOUSE_FILTER_IGNORE
		schein.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lage.add_child(schein)
		var bild := TextureRect.new()
		bild.texture = GegenstandIcons.textur_item(_studio, item)
		bild.texture_filter = UiHolz.ICON_FILTER
		bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bild.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bild.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lage.add_child(bild)
		# Item-Level als Messing-Chip unten rechts (nie direkt auf dem Icon).
		var stufe := UiHolz.level_chip(item.item_level)
		stufe.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)  # vor add_child
		stufe.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		stufe.grow_vertical = Control.GROW_DIRECTION_BEGIN
		stufe.offset_right = 1
		stufe.offset_bottom = 1
		lage.add_child(stufe)
	else:
		var text := Label.new()
		text.text = leer_text
		text.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MARKE)
		text.add_theme_color_override("font_color", Color(UiTheme.TEXT, 0.45))
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lage.add_child(text)
	# Fokusrahmen obenauf, nur solange die Kachel den Fokus hat.
	var rahmen := Panel.new()
	rahmen.add_theme_stylebox_override("panel", UiTheme.fokus_rahmen())
	rahmen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rahmen.visible = false
	rahmen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lage.add_child(rahmen)
	kachel.focus_entered.connect(func() -> void: rahmen.visible = true)
	kachel.focus_exited.connect(func() -> void: rahmen.visible = false)
	return kachel


## Rahmenfarbe setzen (KEIN_RAHMEN = Grundstil). Unverändertes wird übersprungen.
func _markieren(kachel: PanelContainer, farbe: Color) -> void:
	if kachel.get_meta(&"markiert", KEIN_RAHMEN) == farbe:
		return
	kachel.set_meta(&"markiert", farbe)
	var basis: StyleBoxFlat = kachel.get_meta(&"stil")
	if farbe == KEIN_RAHMEN:
		kachel.add_theme_stylebox_override("panel", basis)
		return
	var stil := basis.duplicate() as StyleBoxFlat
	stil.border_color = farbe
	stil.set_border_width_all(3)
	kachel.add_theme_stylebox_override("panel", stil)


## Kachel per Tastatur fokussiert: Werte-Karte daneben zeigen.
func _kachel_fokus(kachel: Control, item: ItemInstance, ausgeruestet: bool) -> void:
	if _tastatur:
		_popup_zeigen(item, ausgeruestet, kachel)


func _kachel_fokus_weg(kachel: Control) -> void:
	if _popup_anker == kachel:
		_popup_zeigen(null)


## Maus verlässt eine Kachel: eine Tastatur-Karte bleibt stehen.
func _popup_maus_weg() -> void:
	if _popup_anker == null or not is_instance_valid(_popup_anker):
		_popup_zeigen(null)


## Hover-Karte zeigen (null = verstecken). Ausgerüstete Items ohne Vergleich.
## `anker`: neben dieser Kachel statt an der Maus (Tastatur).
func _popup_zeigen(item: ItemInstance, ausgeruestet := false, anker: Control = null) -> void:
	if _popup != null and is_instance_valid(_popup):
		_popup.queue_free()
		_popup_weg_msec = Time.get_ticks_msec()
	_popup = null
	_popup_anker = anker if item != null else null
	_hover_item = item if not ausgeruestet else null
	if item == null:
		return
	var gegenstueck: ItemInstance = null if ausgeruestet else _ausgeruestet_fuer(item)
	_popup = ItemInfo.karte(item, gegenstueck, _vergleich and not ausgeruestet, _studio)
	if Time.get_ticks_msec() - _popup_weg_msec >= KARTE_RUHE_MSEC:
		Bewegung.beim_einhaengen(_popup)
	_popup_ebene.add_child(_popup)
	_process(0.0)


## Das Item, mit dem `item` verglichen wird: gleicher Slot beim Helden
## (Ringe: Ring 1, sonst Ring 2; leichte Waffen auch gegen die Nebenhand).
func _ausgeruestet_fuer(item: ItemInstance) -> ItemInstance:
	var slot := item.base.slot
	var gegen: ItemInstance = _selected.equipment.get(slot)
	if gegen == null and slot == Enums.EquipSlot.RING_1:
		gegen = _selected.equipment.get(Enums.EquipSlot.RING_2)
	if gegen == null and _slot_filter == Enums.EquipSlot.OFF_HAND:
		gegen = _selected.equipment.get(Enums.EquipSlot.OFF_HAND)
	return gegen


# --- Drag & Drop ----------------------------------------------------------------

## Ziehen beginnt: Vorschau-Icon am Mauszeiger, passende Slots leuchten grün.
## `von_slot` = -1 für Taschen-Gegenstände.
func _ziehen_starten(item: ItemInstance, von_slot: int) -> Variant:
	if item == null:
		return null
	_popup_zeigen(null)
	var bild := TextureRect.new()
	bild.texture = GegenstandIcons.textur_item(_studio, item)
	bild.texture_filter = UiHolz.ICON_FILTER
	bild.custom_minimum_size = Vector2(56, 56)
	bild.size = Vector2(56, 56)
	bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bild.modulate.a = 0.85
	set_drag_preview(bild)
	_gezogen = item
	for slot in _slot_kacheln:
		var kachel: Control = _slot_kacheln[slot]
		if von_slot < 0:
			kachel.modulate = UiTheme.GUT if _passt_in_slot(item, slot) else UiTheme.INAKTIV
	return {"item": item, "slot": von_slot}


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _gezogen != null:
		_gezogen = null
		for slot in _slot_kacheln:
			if is_instance_valid(_slot_kacheln[slot]):
				_slot_kacheln[slot].modulate = Color.WHITE


func _passt_auf_slot(daten: Variant, slot: Enums.EquipSlot) -> bool:
	return daten is Dictionary and int(daten.get("slot", 0)) < 0 \
		and _passt_in_slot(daten["item"], slot)


## Kann `item` in genau diesen Slot? Ringe in beide Ring-Slots, leichte
## Waffen (Dolch) auch in die Nebenhand — aber nicht neben einem Zweihänder.
func _passt_in_slot(item: ItemInstance, slot: Enums.EquipSlot) -> bool:
	match slot:
		Enums.EquipSlot.RING_1, Enums.EquipSlot.RING_2:
			return item.base.slot == Enums.EquipSlot.RING_1
		Enums.EquipSlot.OFF_HAND:
			if item.base.slot == Enums.EquipSlot.OFF_HAND:
				return true
			var haupt: ItemInstance = _selected.equipment.get(Enums.EquipSlot.WEAPON)
			return item.base.light and item.base.slot == Enums.EquipSlot.WEAPON \
				and (haupt == null or not haupt.base.two_handed)
	return item.base.slot == slot


## Auf einen Slot fallen lassen: Ringe und Zweitdolch landen GENAU dort,
## alles andere geht durch die normalen Ausrüst-Regeln.
func _auf_slot_ablegen(daten: Variant, slot: Enums.EquipSlot) -> void:
	var item: ItemInstance = daten["item"]
	var genau := slot in [Enums.EquipSlot.RING_1, Enums.EquipSlot.RING_2] \
		or (slot == Enums.EquipSlot.OFF_HAND and item.base.slot == Enums.EquipSlot.WEAPON)
	if not genau:
		_on_equip(item)
		return
	GameState.inventory.erase(item)
	var alt := _selected.unequip(slot)
	if alt != null:
		GameState.inventory.append(alt)
	_selected.equipment[slot] = item
	_selected.recompute_derived()
	_auswahl = item
	_auswahl_ausgeruestet = true
	Sfx.play(&"bestaetigen")
	_refresh()


## Taschen nehmen ausgerüstete Gegenstände an (= ablegen).
func _passt_in_taschen(_pos: Vector2, daten: Variant) -> bool:
	return daten is Dictionary and int(daten.get("slot", -1)) >= 0


func _in_taschen_ablegen(_pos: Vector2, daten: Variant) -> void:
	_on_unequip(int(daten["slot"]) as Enums.EquipSlot)


## Filter-Schlüssel eines Slots (beide Ringe teilen sich einen Filter).
static func _filter_fuer(slot: Enums.EquipSlot) -> int:
	return Enums.EquipSlot.RING_1 if slot == Enums.EquipSlot.RING_2 else slot


## Passt das Item in den gefilterten Slot? Leichte Waffen auch in die Nebenhand.
static func _passt(item: ItemInstance, filter: int) -> bool:
	if filter == ALLE:
		return true
	if filter == Enums.EquipSlot.OFF_HAND and item.base.light and item.base.slot == Enums.EquipSlot.WEAPON:
		return true
	return item.base.slot == filter


func _slot_von(item: ItemInstance) -> Enums.EquipSlot:
	for slot in _selected.equipment:
		if _selected.equipment[slot] == item:
			return slot
	return item.base.slot


## Nach dem Bestätigen wird alles neu gebaut — der Fokus lag auf dem
## sterbenden Bestätigen-Knopf: freigeben und in der Verteilung neu setzen.
func _nach_verteilung() -> void:
	var besitzer := get_viewport().gui_get_focus_owner()
	if besitzer != null:
		besitzer.release_focus()
	_refresh()
	(func() -> void: UiTheme.focus_first_button(_stats_box)).call_deferred()


## Statuspunkte verteilen: geteiltes StatAllocator-Widget (Planen »
## Bestätigen, Gedrückthalten = Auto-Klick) + Umskillen gegen Gold.
func _rebuild_stat_allocation() -> void:
	for child in _stats_box.get_children():
		child.queue_free()

	var alloc := StatAllocator.create(_selected)
	_alloc = alloc
	alloc.changed.connect(_nach_verteilung)
	_stats_box.add_child(alloc)

	# Umskillen gegen Gold: alle verteilten Punkte zurück in den freien Pool
	# (Attribute auf Basis 5) — für alle, die sich verskillt haben.
	var invested := 0
	for stat in StatBlock.STAT_NAMES:
		invested += maxi(0, _selected.stats.get(stat) - 5)
	if invested > 0:
		var cost: int = GameState.umskill_kosten(invested)
		var respec_button := Button.new()
		var respec_fragt := _respec_id == _selected.get_instance_id()
		respec_button.text = Loc.pick("Umskillen — %s zurück (%s Gold)",
			"Respec — refund %s (%s gold)") % [
			Loc.anzahl(invested, "Punkt", "Punkte", "point", "points"), Loc.ganzzahl(cost)]
		if respec_fragt:
			respec_button.text = Loc.pick("Wirklich umskillen? %s Gold, alle Punkte zurück",
				"Really respec? %s gold, all points refunded") % Loc.ganzzahl(cost)
		respec_button.disabled = GameState.gold < cost
		respec_button.tooltip_text = Loc.pick(
			"Setzt alle Attribute auf die Basis 5 zurück;\ndie Punkte landen im freien Pool.",
			"Resets all attributes to the base of 5;\nthe points return to the free pool.")
		respec_button.pressed.connect(func() -> void:
			if _respec_id != _selected.get_instance_id():
				# Kein _refresh: eine laufende Planung bleibt bis zur Bestätigung erhalten.
				_respec_id = _selected.get_instance_id()
				respec_button.text = Loc.pick("Wirklich umskillen? %s Gold, alle Punkte zurück",
					"Really respec? %s gold, all points refunded") % Loc.ganzzahl(cost)
				return
			_respec_id = 0
			GameState.gold -= cost
			_selected.respec()
			GameState.save_game()
			Sfx.play(&"bestaetigen")
			_refresh())
		_stats_box.add_child(respec_button)


static func _char_summary(member: Combatant) -> String:
	return Loc.pick("Level %d (%d/%d XP)  ·  HP %d/%d  ·  MP %d/%d  ·  Rüstung %d (−%d %% gg. Lv %d)  ·  Waffenschaden +%d\nSTR %d  INT %d  VIT %d  SPI %d  AGI %d  LCK %d",
		"Level %d (%d/%d XP)  ·  HP %d/%d  ·  MP %d/%d  ·  Armor %d (−%d %% vs Lv %d)  ·  Weapon damage +%d\nSTR %d  INT %d  VIT %d  SPI %d  AGI %d  LCK %d") % [
		member.level, member.xp, member.xp_to_next(),
		member.hp, member.max_hp, member.mp, member.max_mp,
		member.total_armor(), roundi(100.0 * Combatant.minderung(member.total_armor(), member.level)),
		member.level, member.weapon_damage(),
		member.stat(&"strength"), member.stat(&"intelligence"), member.stat(&"vitality"),
		member.stat(&"spirit"), member.stat(&"agility"), member.stat(&"luck"),
	]



# --- Tränke & Feldzauber (außerhalb des Kampfs) ---------------------------------

## Die Inventare der eigenen Helden: je Held eine Zeile mit Name, Zähler und
## seinen Plätzen (belegte als Knopf mit dem Trank, freie als leeres Fach).
## E auf einem Trank wählt ihn; darunter stehen dann seine Aktionen.
func _baue_helden_inventare() -> void:
	var eigene := GameState.eigene_helden()
	var wahl_held: Combatant = _trank_wahl.get("held")
	if wahl_held == null or wahl_held not in eigene or int(_trank_wahl["platz"]) >= wahl_held.items.size():
		_trank_wahl = {}
		wahl_held = null
	var header := Label.new()
	header.text = Loc.pick("Tränke der Helden (Ziel: %s)", "Hero potions (target: %s)") % _selected.display_name
	header.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_MENUE)
	_inventory_list.add_child(header)
	var getragen := 0
	for h in eigene.size():
		var held := eigene[h]
		getragen += held.items.size()
		# Name, Zähler und Plätze stehen dicht beieinander (links), auch wenn die
		# Tafel im Dungeon die ganze Breite hat.
		var zeile := HBoxContainer.new()
		zeile.add_theme_constant_override("separation", 4)
		zeile.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var name_label := Label.new()
		name_label.text = held.display_name if held.is_alive() \
			else "%s (%s)" % [held.display_name, PartyZustand.gefallen_text()]
		name_label.custom_minimum_size.x = 76 if _schmal() else PLATZ_NAME_BREITE
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.tooltip_text = name_label.text
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		name_label.add_theme_color_override("font_color", UiTheme.GOLD if held == _selected else UiTheme.TEXT)
		zeile.add_child(name_label)
		var zaehler := Label.new()
		zaehler.text = "%d/%d" % [held.items.size(), Combatant.ITEM_PLAETZE]
		zaehler.custom_minimum_size.x = 52
		zaehler.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		zeile.add_child(zaehler)
		# Nur in der Stadt: was zum gepackten Stand fehlt, der Reihe nach in den
		# freien Plätzen.
		var fehlt: Array[StringName] = []
		if GameState.vorrat_erreichbar():
			fehlt = held.gepackt_fehlt()
		for platz in Combatant.ITEM_PLAETZE:
			if platz >= held.items.size():
				var stelle := platz - held.items.size()
				zeile.add_child(_leerer_platz(fehlt[stelle] if stelle < fehlt.size() else &""))
				continue
			var gewaehlt := held == wahl_held and platz == int(_trank_wahl["platz"])
			zeile.add_child(_trank_platz(held, h, platz, gewaehlt))
		_inventory_list.add_child(zeile)
	_inventory_list.add_child(_trank_aktionen(getragen))
	if not GameState.vorrat_erreichbar():
		var fern := Label.new()
		fern.text = Loc.pick("Vorrat: in der Stadt.", "Stock: in town.")
		fern.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		fern.modulate = UiTheme.BLASS
		_inventory_list.add_child(fern)


## Belegter Platz: Knopf mit dem Icon des Tranks, Name und Wirkung im Tooltip
## (per Tastatur als Tafel am Fokus). Der gewählte trägt den Goldrahmen.
func _trank_platz(held: Combatant, held_index: int, platz: int, gewaehlt: bool) -> Button:
	var def := ConsumableLibrary.get_def(held.items[platz])
	var knopf := Button.new()
	knopf.custom_minimum_size = Vector2(_platz_groesse(), _platz_groesse())
	knopf.icon = VorratIcons.trank(_studio, def.id)
	knopf.texture_filter = UiHolz.ICON_FILTER_KNOPF
	knopf.expand_icon = true
	knopf.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	knopf.tooltip_text = "%s (%s)\n%s" % [def.display_name, held.display_name, def.description]
	knopf.set_meta(TRANK_KNOPF, "platz:%d:%d" % [held_index, platz])
	for zustand in ["normal", "hover", "pressed"]:
		knopf.add_theme_stylebox_override(zustand, UiHolz.box_mit_rand("knopf_aktiv" if gewaehlt else "fach", 5))
	knopf.pressed.connect(func() -> void:
		_trank_wahl = {"held": held, "platz": platz}
		_trank_fokus = ["aktion:", "platz:%d:%d" % [held_index, platz]]
		_refresh_traenke())
	return knopf


## Freier Platz: leeres Fach, nicht bedienbar. `fehlt` = dort fehlt dieser Trank
## zum gepackten Stand (blasses Icon, Name im Tooltip).
func _leerer_platz(fehlt := &"") -> Panel:
	var fach := Panel.new()
	fach.custom_minimum_size = Vector2(_platz_groesse(), _platz_groesse())
	fach.add_theme_stylebox_override("panel", UiHolz.box("fach"))
	fach.modulate = UiTheme.INAKTIV
	fach.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var def: ConsumableDef = ConsumableLibrary.get_def(fehlt) if fehlt != &"" else null
	if def == null:
		return fach
	var bild := UiHolz.icon(VorratIcons.trank(_studio, fehlt), 0)
	bild.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # vor add_child
	fach.add_child(bild)
	fach.set_meta(&"fehlt", fehlt)
	fach.mouse_filter = Control.MOUSE_FILTER_PASS
	fach.tooltip_text = Loc.pick("Fehlt: %s", "Missing: %s") % def.display_name
	return fach


## Aktionen für den gewählten Trank: benutzen (auf das Ziel), an das Ziel
## geben, in der Stadt zurück in den Vorrat. Gesperrte Knöpfe nennen ihren
## Grund als Nebenzeile (per Tastatur sind sie nicht erreichbar).
func _trank_aktionen(getragen: int) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var info := Label.new()
	info.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_UNTER)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)
	if _trank_wahl.is_empty():
		info.text = Loc.pick("Kein Trank gewählt.", "No potion selected.") if getragen > 0 \
			else Loc.pick("Die Inventare der Helden sind leer.", "The heroes' inventories are empty.")
		info.modulate = UiTheme.BLASS
		return box
	var held: Combatant = _trank_wahl["held"]
	var platz := int(_trank_wahl["platz"])
	var def := ConsumableLibrary.get_def(held.items[platz])
	info.text = "%s (%s)  —  %s" % [def.display_name, held.display_name, def.description]
	var held_index := GameState.eigene_helden().find(held)
	var knoepfe := HBoxContainer.new()
	knoepfe.add_theme_constant_override("separation", 8)
	box.add_child(knoepfe)
	var gruende: Array[String] = []
	var benutzen := Button.new()
	benutzen.text = Loc.pick("Benutzen: %s", "Use: %s") % _selected.display_name
	benutzen.set_meta(TRANK_KNOPF, "aktion:benutzen")
	benutzen.disabled = not trank_wirkt(def, _selected)  # ohne Bedarf nichts verbrauchen
	if benutzen.disabled:
		gruende.append(FeldZauber.ohne_wirkung(_selected.display_name))
	benutzen.pressed.connect(_use_consumable.bind(held, held_index, platz))
	knoepfe.add_child(benutzen)
	if held != _selected:
		var geben := Button.new()
		geben.text = Loc.pick("An %s geben", "Give to %s") % _selected.display_name
		geben.set_meta(TRANK_KNOPF, "aktion:geben")
		geben.disabled = _selected.items_frei() <= 0
		if geben.disabled:
			gruende.append(_inventar_voll(_selected))
		geben.pressed.connect(func() -> void:
			if GameState.trank_geben(held, platz, _selected):
				_trank_bewegt(def, held, held_index, platz, "aktion:geben"))
		knoepfe.add_child(geben)
	if GameState.vorrat_erreichbar():
		var zurueck := Button.new()
		zurueck.text = Loc.pick("Zurück in den Vorrat", "Back to stock")
		zurueck.set_meta(TRANK_KNOPF, "aktion:vorrat")
		zurueck.pressed.connect(func() -> void:
			if GameState.in_vorrat_legen(held, platz):
				_trank_bewegt(def, held, held_index, platz, "aktion:vorrat"))
		knoepfe.add_child(zurueck)
	if not gruende.is_empty():
		var grund := Label.new()
		grund.text = "  ·  ".join(gruende)
		grund.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		grund.modulate = UiTheme.BLASS
		box.add_child(grund)
	return box


static func _inventar_voll(held: Combatant) -> String:
	return Loc.pick("Inventar von %s ist voll", "%s's inventory is full") % held.display_name


## Der Vorrat (Händler, Alchemist) neben den Inventaren — nur in der Stadt.
## „In Inventar legen“ steckt ein Exemplar beim Ziel-Helden ein.
func _baue_vorrat() -> void:
	_vorrat_tafel.visible = GameState.vorrat_erreichbar()
	for liste in [_vorrat_kopf, _vorrat_list]:
		for child in liste.get_children():
			child.hide()
			child.queue_free()
	if not _vorrat_tafel.visible:
		return
	_vorrat_kopf.add_child(Bildschirm.ueberschrift(Loc.pick("Vorrat", "Stock")))
	var ziel := Label.new()
	ziel.text = Loc.pick("Inventar von %s: %d/%d", "%s's inventory: %d/%d") \
		% [_selected.display_name, _selected.items.size(), Combatant.ITEM_PLAETZE]
	ziel.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	ziel.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	_vorrat_kopf.add_child(ziel)
	_baue_auffuellen()
	var voll := _selected.items_frei() <= 0
	var zeilen := 0
	for id in GameState.consumables:
		var def := ConsumableLibrary.get_def(id)
		if def == null or GameState.consumable_count(id) <= 0:
			continue
		zeilen += 1
		var panel := PanelContainer.new()
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		panel.add_child(row)
		row.add_child(UiHolz.icon(VorratIcons.trank(_studio, id), 32))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 0)
		row.add_child(info)
		var name_label := Label.new()
		name_label.text = def.display_name
		name_label.tooltip_text = def.description
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info.add_child(name_label)
		var anzahl := Label.new()
		anzahl.text = Loc.pick("im Vorrat: %d", "in stock: %d") % GameState.consumable_count(id)
		anzahl.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		anzahl.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
		info.add_child(anzahl)
		var legen := Button.new()
		legen.text = Loc.pick("Nehmen", "Take") if _schmal() \
			else Loc.pick("In Inventar legen", "Put in inventory")
		legen.tooltip_text = def.description
		legen.set_meta(TRANK_KNOPF, "vorrat:%s" % id)
		legen.disabled = voll
		legen.pressed.connect(func() -> void:
			if GameState.in_inventar_legen(_selected, id):
				_meldung = ""
				_trank_fokus = ["vorrat:%s" % id, "vorrat:", "platz:"]
				Sfx.play(&"bestaetigen")
				_trank_geaendert())
		row.add_child(legen)
		_vorrat_list.add_child(panel)
	var hinweis := ""
	if zeilen == 0:
		hinweis = Loc.pick("Der Vorrat ist leer. Der Händler verkauft Tränke, der Alchemist braut sie.",
			"The stock is empty. The merchant sells potions, the alchemist brews them.")
	elif voll:
		hinweis = _inventar_voll(_selected) + "."
	if not hinweis.is_empty():
		var zeile := Label.new()
		zeile.text = hinweis
		zeile.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
		zeile.modulate = UiTheme.BLASS
		zeile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_vorrat_kopf.add_child(zeile)


## Ein Knopf für alle Helden der Party: auf den selbst gepackten Stand
## auffüllen. Darunter, was dazu fehlt und was der Vorrat oder der Platz nicht
## hergibt. Nichts füllt sich von selbst.
func _baue_auffuellen() -> void:
	var fehlt := {}
	var vorrat_fehlt := {}
	var platz_fehlt := {}
	var nehmen := 0
	var gepackt := 0
	var je_held: Array[String] = []
	for eintrag in GameState.auffuell_plan():
		var held: Combatant = eintrag["held"]
		gepackt += held.gepackt.size()
		nehmen += (eintrag["nehmen"] as Array).size()
		var seine := {}
		for id in held.gepackt_fehlt():
			seine[id] = int(seine.get(id, 0)) + 1
			fehlt[id] = int(fehlt.get(id, 0)) + 1
		if not seine.is_empty():
			je_held.append("%s: %s" % [held.display_name, _mengen_text(seine)])
		for paar in [[eintrag["vorrat_fehlt"], vorrat_fehlt], [eintrag["platz_fehlt"], platz_fehlt]]:
			for id in paar[0]:
				paar[1][id] = int(paar[1].get(id, 0)) + int(paar[0][id])
	var knopf := Button.new()
	knopf.text = Loc.pick("Wie gepackt auffüllen", "Refill as packed")
	knopf.set_meta(TRANK_KNOPF, "auffuellen:")
	knopf.disabled = nehmen == 0
	knopf.tooltip_text = "\n".join(je_held)
	knopf.pressed.connect(func() -> void:
		var anzahl := GameState.auffuellen()
		if anzahl <= 0:
			return
		_meldung = Loc.pick("Aufgefüllt: %d", "Refilled: %d") % anzahl
		# Der Knopf ist danach gesperrt: der Fokus geht an den ersten Knopf der
		# Szene (Heldenleiste), nie auf „In Inventar legen“ — der nächste E-Druck
		# packt nichts ein und ändert den gepackten Stand nicht.
		_trank_fokus = ["auffuellen:"]
		Sfx.play(&"bestaetigen")
		_trank_geaendert())
	_vorrat_kopf.add_child(knopf)
	var zeilen: Array[String] = []
	if gepackt == 0:
		zeilen.append(Loc.pick("Noch nichts gepackt.", "Nothing packed yet."))
	elif fehlt.is_empty():
		zeilen.append(Loc.pick("Es fehlt nichts.", "Nothing is missing."))
	else:
		zeilen.append(Loc.pick("Fehlt: %s", "Missing: %s") % _mengen_text(fehlt))
		if not vorrat_fehlt.is_empty():
			zeilen.append(Loc.pick("Nicht im Vorrat: %s", "Not in stock: %s") % _mengen_text(vorrat_fehlt))
		if not platz_fehlt.is_empty():
			zeilen.append(Loc.pick("Kein Platz: %s", "No room: %s") % _mengen_text(platz_fehlt))
	var stand := Label.new()
	stand.text = "\n".join(zeilen)
	stand.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	stand.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	stand.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vorrat_kopf.add_child(stand)


## {id: n} » „2× Heiltrank, 1× Manatrank“ — ein Eintrag bricht nicht mitten
## im Namen um (geschützte Leerzeichen).
static func _mengen_text(mengen: Dictionary) -> String:
	var teile: Array[String] = []
	for id in mengen:
		var def := ConsumableLibrary.get_def(id)
		if def != null:
			teile.append("%d×\u00a0%s" % [int(mengen[id]), def.display_name.replace(" ", "\u00a0")])
	return ", ".join(teile)


## Ein Trank hat seinen Platz verlassen (gegeben, zurückgelegt, benutzt): Die
## Auswahl geht auf den nächsten gleichen Trank des Helden, damit dieselbe
## Aktion mit E wiederholbar ist — sonst zurück auf seine Plätze.
func _trank_bewegt(def: ConsumableDef, held: Combatant, held_index: int, platz: int, aktion: String) -> void:
	var naechster := held.items.find(def.id)
	_trank_wahl = {"held": held, "platz": naechster} if naechster >= 0 else {}
	_trank_fokus.clear()
	if naechster >= 0:
		_trank_fokus.append_array([aktion, "aktion:"])
	_trank_fokus.append_array(["platz:%d:%d" % [held_index, mini(platz, held.items.size() - 1)],
		"platz:%d:" % held_index, "platz:", "vorrat:"])
	if aktion != "aktion:benutzen":
		_meldung = ""
		Sfx.play(&"bestaetigen")
	_trank_geaendert()


## Nach jeder Änderung an einem Inventar: Als Co-op-Gast erfährt der Host den
## neuen Stand des mitgebrachten Helden (sonst nähme er im Kampf Tränke an,
## die es nicht mehr gibt). Die Heldenleiste zeigt HP und MP des Ziels.
func _trank_geaendert() -> void:
	Net.held_abgleichen()
	_refresh()


## Fokus nach dem Neuaufbau: der erste bedienbare Knopf, dessen Meta
## TRANK_KNOPF mit einem der gewünschten Anfänge beginnt (in dieser Folge).
func _trank_fokus_setzen() -> void:
	if _trank_fokus.is_empty():
		return
	var wunsch := _trank_fokus.duplicate()
	_trank_fokus.clear()
	var besitzer := get_viewport().gui_get_focus_owner()
	if besitzer != null:
		besitzer.release_focus()
	(func() -> void:
		var knoepfe: Array = (_seiten[&"traenke"] as Node).find_children("*", "Button", true, false)
		for anfang: String in wunsch:
			for knoten in knoepfe:
				var knopf := knoten as Button
				if not knopf.disabled and not knopf.is_queued_for_deletion() and knopf.is_visible_in_tree() \
						and String(knopf.get_meta(TRANK_KNOPF, "")).begins_with(anfang):
					knopf.grab_focus()
					return
		_unschaedlicher_fokus()).call_deferred()


## Fokus auf einen Knopf, der nichts verändert: ein anderer Held der Heldenleiste
## oder ein Reiter. (focus_first_button fände noch die alten, zum Löschen
## vorgemerkten Heldenknöpfe.)
func _unschaedlicher_fokus() -> void:
	var kandidaten: Array[Node] = _char_bar.get_children()
	kandidaten.append_array(_tab_buttons.values())
	for knoten in kandidaten:
		var knopf := knoten as Button
		if knopf != null and not knopf.disabled and not knopf.is_queued_for_deletion() \
				and knopf.is_visible_in_tree():
			knopf.grab_focus()
			return
	UiTheme.focus_first_button(self)


## Hat `def` beim Helden eine Wirkung? (ConsumableDef.wirkt_auf)
static func trank_wirkt(def: ConsumableDef, target: Combatant) -> bool:
	return def.wirkt_auf(target)


## Benutzt den Trank auf Platz `platz` aus dem Inventar von `held` — er wirkt
## auf den in der Heldenleiste gewählten Helden.
func _use_consumable(held: Combatant, held_index: int, platz: int) -> void:
	var target := _selected
	var def := ConsumableLibrary.get_def(held.items[platz]) if platz < held.items.size() else null
	if def == null or not trank_wirkt(def, target):
		Sfx.play(&"fehler")
		return
	# Ergebniszeile wie beim Feldzauber („Heiltrank: Aldric +120 HP“).
	var wirkung := def.im_feld_anwenden(target)
	held.items.remove_at(platz)
	_meldung = "%s: %s %s" % [def.display_name, target.display_name, wirkung]
	Sfx.play(&"trank")
	_trank_bewegt(def, held, held_index, platz, "aktion:benutzen")


## Feldzauber: Heilung (Heilig), Kuren (Reinigung) und Wiederbelebung sind
## AUSSERHALB des Kampfs wirkbar (Prep vor Kämpfen) — Buffs bewusst nicht.
func _build_field_skill_section() -> void:
	var rows: Array[Control] = []
	for angebot: Array in FeldZauber.angebote(GameState.eigene_helden()):
		rows.append(_make_field_skill_row(angebot[0], angebot[1]))
	if rows.is_empty():
		return
	var header := Label.new()
	header.text = Loc.pick("Feldzauber (Heilung/Kuren — Ziel: %s)",
		"Field spells (healing/cures — target: %s)") % _selected.display_name
	header.add_theme_font_size_override("font_size", 16)
	_inventory_list.add_child(header)
	for row in rows:
		_inventory_list.add_child(row)


func _make_field_skill_row(caster: Combatant, skill: Skill) -> Control:
	var panel := PanelContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var ziele := _feld_ziele(caster, skill)
	var info := Label.new()
	info.text = "%s: %s (%s)  ·  %d/%d MP" % [caster.display_name,
		skill.display_name, FeldZauber.kosten_text(skill, caster, ziele), caster.mp, caster.max_mp]
	info.add_theme_font_size_override("font_size", 12)
	var cast := Button.new()
	cast.text = Loc.pick("Wirken", "Cast")
	# Gesperrt ohne Nutzen (alle gesund, nichts zu kurieren) oder ohne Mana —
	# es wird nie Mana für nichts verbraucht.
	cast.disabled = not FeldZauber.wirkbar(skill, caster, ziele)
	var grund := FeldZauber.sperrgrund(skill, caster, ziele, _selected)
	cast.tooltip_text = grund
	row.add_child(_info_mit_grund(info, grund))
	cast.pressed.connect(_cast_field_skill.bind(caster, skill))
	row.add_child(cast)
	return panel


## Info-Spalte einer Trank- oder Feldzauber-Zeile. Ist der Knopf der Zeile
## gesperrt, steht der Grund als Nebenzeile darunter: Ein gesperrter Knopf ist
## per Tastatur nicht erreichbar, sein Tooltip also nie zu sehen.
func _info_mit_grund(info: Label, grund: String) -> Control:
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if grund.is_empty():
		return info
	var spalte := VBoxContainer.new()
	spalte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spalte.add_theme_constant_override("separation", 0)
	spalte.add_child(info)
	var zeile := Label.new()
	zeile.text = grund
	zeile.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	zeile.modulate = UiTheme.BLASS
	spalte.add_child(zeile)
	return spalte


## Ziele eines Feldzaubers: Verbündeter = der gewählte Held, Aura = die eigene Party.
func _feld_ziele(caster: Combatant, skill: Skill) -> Array[Combatant]:
	return FeldZauber.ziele(skill, caster, _selected, GameState.eigene_helden())


func _cast_field_skill(caster: Combatant, skill: Skill) -> void:
	var ergebnis := FeldZauber.wirken(skill, caster, _feld_ziele(caster, skill))
	if ergebnis.is_empty():
		Sfx.play(&"fehler")
		return
	_meldung = ergebnis
	Sfx.play(&"heilung")
	_refresh()


