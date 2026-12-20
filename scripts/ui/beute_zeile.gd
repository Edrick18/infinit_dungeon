class_name BeuteZeile
extends PanelContainer
## Ein Fund im Sieg-Fenster: Name und Marken, mit W/S anwählbar. Mit Fokus oder
## Maus steht neben dem Fenster die Item-Karte mit dem Vergleich zum Getragenen;
## sie nimmt keine Eingaben an.

const LUFT := 12.0
const BILDRAND := 8.0
const INNEN := 3
## Kleiner als so wird die Karte nicht, um neben das Fenster zu passen.
const KARTE_MIN_SKALA := 0.6

var gegenstand: ItemInstance
var inhalt: VBoxContainer  ## Namenszeile (vom Aufrufer), darunter die Marken
var _studio: PortraitStudio
var _fenster: Control      ## Tafel des Fensters: die Karte steht daneben
var _karte: Control
var _erste := false
var _letzte := false


static func bauen(item: ItemInstance, studio: PortraitStudio, fenster: Control) -> BeuteZeile:
	var zeile := BeuteZeile.new()
	zeile.gegenstand = item
	zeile._studio = studio
	zeile._fenster = fenster
	zeile.focus_mode = Control.FOCUS_ALL
	zeile.mouse_filter = Control.MOUSE_FILTER_PASS  # Mausrad scrollt die Liste
	zeile._rahmen(false)
	zeile.inhalt = VBoxContainer.new()
	zeile.inhalt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	zeile.inhalt.add_theme_constant_override("separation", 0)
	zeile.add_child(zeile.inhalt)
	zeile.focus_entered.connect(zeile._fokus_da)
	zeile.focus_exited.connect(zeile._fokus_weg)
	zeile.mouse_entered.connect(zeile.karte_zeigen)
	zeile.mouse_exited.connect(zeile._maus_weg)
	zeile.visibility_changed.connect(zeile._sichtbarkeit)
	return zeile


## Marken unter den Namen: „Neu“ und „Besser für …“ (BeuteMarken.marken).
func marken_zeigen(marken: Dictionary) -> void:
	if bool(marken.get("neu", false)):
		inhalt.add_child(_marke(BeuteMarken.neu_text(), UiTheme.BELOHNUNG))
	var besser := BeuteMarken.besser_text(marken.get("besser", []))
	if not besser.is_empty():
		inhalt.add_child(_marke(besser, UiTheme.GUT))


## W/S läuft durch die Funde und weiter durch alle Knöpfe, die auf `seite` unter
## der Liste stehen (Punkte verteilen, Weiter). Ein gesperrter Knopf ohne Fokus
## wird so übersprungen.
static func verketten(zeilen: Array[BeuteZeile], seite: Control) -> void:
	if zeilen.is_empty():
		return
	var kette: Array[Control] = []
	kette.assign(zeilen)
	for kind in seite.get_children():
		if kind is BaseButton:
			kette.append(kind)
	for i in kette.size():
		var hier := kette[i]
		hier.focus_neighbor_top = hier.get_path_to(kette[maxi(0, i - 1)])
		hier.focus_neighbor_bottom = hier.get_path_to(kette[mini(i + 1, kette.size() - 1)])
	for i in zeilen.size():
		var zeile := zeilen[i]
		zeile.focus_neighbor_left = zeile.get_path_to(zeile)
		zeile.focus_neighbor_right = zeile.get_path_to(zeile)
		zeile._erste = i == 0
		zeile._letzte = i == zeilen.size() - 1


func karte_offen() -> bool:
	return _karte != null and is_instance_valid(_karte)


func karte_zeigen() -> void:
	if karte_offen() or not is_visible_in_tree():
		return
	# Nur eine Karte: die einer anderen Zeile weicht.
	for andere in get_parent().get_children():
		if andere is BeuteZeile and andere != self:
			(andere as BeuteZeile).karte_weg()
	var wahl := BeuteMarken.vergleich(gegenstand, GameState.eigene_helden())
	var held: Combatant = wahl.get("held")
	_karte = ItemInfo.karte(gegenstand, wahl.get("teil"), held != null, _studio, true,
		held.display_name if held != null else "")
	_karte.top_level = true  # außerhalb der Scroll-Liste, unbeschnitten
	_karte.z_index = 30
	add_child(_karte)
	_karte.minimum_size_changed.connect(_karte_setzen)
	_karte_setzen.call_deferred()


func karte_weg() -> void:
	if karte_offen():
		_karte.hide()
		_karte.queue_free()
	_karte = null


## Rechts neben dem Fenster, ohne Platz dort links; immer ganz im Bild. Reicht
## keine Seite (große Oberfläche), schrumpft die Karte auf den größeren Platz,
## statt auf dem Fenster zu liegen.
func _karte_setzen() -> void:
	if not karte_offen() or not is_inside_tree():
		return
	_karte.reset_size()
	var bild := get_viewport_rect().size
	var natuerlich := _karte.get_combined_minimum_size()
	var rahmen := _fenster.get_global_rect() if is_instance_valid(_fenster) else get_global_rect()
	var platz_rechts := bild.x - rahmen.end.x - LUFT - BILDRAND
	var platz_links := rahmen.position.x - LUFT - BILDRAND
	var faktor := minf(1.0, maxf(platz_rechts, platz_links) / maxf(1.0, natuerlich.x))
	faktor = minf(faktor, (bild.y - 2.0 * BILDRAND) / maxf(1.0, natuerlich.y))
	faktor = clampf(faktor, KARTE_MIN_SKALA, 1.0)
	_karte.scale = Vector2.ONE * faktor
	var groesse := natuerlich * faktor
	var x := rahmen.end.x + LUFT
	if x + groesse.x > bild.x - BILDRAND:
		x = rahmen.position.x - LUFT - groesse.x
	x = clampf(x, BILDRAND, maxf(BILDRAND, bild.x - groesse.x - BILDRAND))
	var y := clampf(get_global_rect().get_center().y - groesse.y * 0.5, BILDRAND,
		maxf(BILDRAND, bild.y - groesse.y - BILDRAND))
	_karte.position = Vector2(x, y)


func _rahmen(mit_fokus: bool) -> void:
	var stil: StyleBox
	if mit_fokus:
		stil = UiTheme.fokus_rahmen().duplicate()
	else:
		stil = StyleBoxEmpty.new()
	stil.set_content_margin_all(INNEN)
	add_theme_stylebox_override("panel", stil)


func _fokus_da() -> void:
	_rahmen(true)
	karte_zeigen()
	_rand_zeigen.call_deferred()


func _fokus_weg() -> void:
	_rahmen(false)
	karte_weg()


func _maus_weg() -> void:
	if not is_inside_tree() or has_focus():
		return
	karte_weg()
	var fokus := get_viewport().gui_get_focus_owner()
	if fokus is BeuteZeile:
		(fokus as BeuteZeile).karte_zeigen()


func _sichtbarkeit() -> void:
	if not is_visible_in_tree():
		karte_weg()


## Am ersten und letzten Fund zeigt die Liste auch die Zeilen davor und danach.
func _rand_zeigen() -> void:
	if not is_inside_tree() or not has_focus():
		return
	var eltern := get_parent()
	while eltern != null and not eltern is ScrollContainer:
		eltern = eltern.get_parent()
	if eltern == null:
		return
	var rolle := eltern as ScrollContainer
	if _erste:
		rolle.scroll_vertical = 0
	elif _letzte:
		rolle.scroll_vertical = int(rolle.get_v_scroll_bar().max_value)
	rolle.ensure_control_visible(self)


static func _marke(text: String, farbe: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiTheme.SCHRIFT_NEBEN)
	label.add_theme_color_override("font_color", farbe)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
