extends SceneTree
## Headless-Selbsttest für Paket „Bedienung und Inventar“: Taschenlimit mit
## Warteliste (auch speichern/laden), „Gewöhnliche verkaufen“, das Taschen-
## voll-Fenster, Inventar per Tastatur (Fokus, E wählt/legt an, Auswahl ohne
## Neuaufbau, Seiten), zweiter Klick beim Verkaufen und Karten-Löschen, das
## Notiz-Fenster (Strg+Enter), die Belohnungs-Knöpfe und die gekürzte
## Knopfliste der KI-Brücke.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/inventar_selftest.gd
##
## Szenen greifen auf Autoloads zu: sie werden erst nach dem ersten Bild per
## load() geladen. Speichern ist gesperrt (GameState.slot_gesperrt), der
## Datei-Rundweg nutzt einen eigenen Testpfad.

const TEST_PFAD := "user://selftest_inventar.json"

var failures := 0


func _initialize() -> void:
	await process_frame
	var waechter := FehlerWaechter.anmelden()
	_test_limit_und_warteliste()
	_test_warteliste_speichern()
	_test_gewoehnliche()
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs != null:
		# Nie den echten Spielstand schreiben: Speichern sperren, Wegwerf-Slot.
		gs.slot_gesperrt = true
		SaveManager.active_slot = 98
		await _test_taschen_fenster(gs)
		await _test_inventar_szene(gs)
		await _test_auto_verkauf(gs)
		_test_fund_marken(gs)
		_test_gast_beute(gs)
		await _test_gast_helden_gesperrt(gs)
		await _test_wunschkarte_lager_voll(gs)
		await _test_stufe_lager_voll(gs)
		await _test_traenke_ergebnis(gs)
		await _test_heldenleiste_zustand(gs)
		await _test_traenke_umpacken(gs)
		await _test_fokus_nach_kauf(gs)
		await _test_bedienung_pruefung(gs)
		await _test_kartenlager(gs)
		_test_belohnungs_knoepfe()
		await _test_ki_knopfliste()
		_test_ki_nur_quelltext(gs)
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Inventar-/Bedienungs-Tests bestanden")
		quit(0)
	else:
		print("SELFTEST FEHLGESCHLAGEN — %d Fehler" % failures)
		quit(1)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		failures += 1
		printerr("  FEHLER: " + label)


func _bilder(anzahl: int) -> void:
	for i in anzahl:
		await process_frame


func _item(rarity: Enums.Rarity, seed_wert: int) -> ItemInstance:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_wert
	return LootGenerator.roll_item_with_rarity(5, rarity, rng)


func _fuellen(state: Node, anzahl: int, rarity := Enums.Rarity.MAGIC) -> void:
	var liste: Array[ItemInstance] = []
	for i in anzahl:
		liste.append(_item(rarity, 1000 + i))
	state.inventory = liste


# --- Reine Logik (eigene GameState-Instanz) --------------------------------------

func _test_limit_und_warteliste() -> void:
	print("Taschenlimit und Warteliste:")
	var state: Node = load("res://autoload/game_state.gd").new()
	var limit: int = state.TASCHEN_LIMIT
	_check(limit == 300, "Limit ist 300 Teile")
	_fuellen(state, limit - 1)
	_check(state.item_aufnehmen(_item(Enums.Rarity.RARE, 1)), "letzter freier Platz nimmt auf")
	_check(state.inventory.size() == limit and state.taschen_frei() == 0, "Taschen jetzt voll")
	var a := _item(Enums.Rarity.EPIC, 2)
	var b := _item(Enums.Rarity.RARE, 3)
	_check(not state.item_aufnehmen(a) and not state.item_aufnehmen(b), "volle Taschen: neue Beute wartet")
	_check(state.inventory.size() == limit and state.beute_warteliste.size() == 2, "Warteliste hält beide")
	# Angelegte Ausrüstung zählt nicht: ein angelegtes Teil macht Platz.
	state.inventory.pop_back()
	_check(state.warteliste_nachruecken() == 1 and state.inventory.has(a), "ein Platz frei: der erste Wartende rückt nach")
	_check(state.beute_warteliste.size() == 1 and state.beute_warteliste[0] == b, "Reihenfolge der Warteliste bleibt")
	# Neues stellt sich hinten an, auch wenn gerade Platz frei wird.
	state.inventory.pop_back()
	var c := _item(Enums.Rarity.MAGIC, 4)
	_check(not state.item_aufnehmen(c) and state.inventory.has(b), "Platz geht zuerst an den Wartenden")
	_check(state.beute_warteliste.size() == 1 and state.beute_warteliste[0] == c, "das neue Teil wartet hinten")
	_check(state.warteliste_verwerfen() == 1 and state.beute_warteliste.is_empty(), "Liegen lassen: Warteliste leer")
	# Alte Stände über dem Limit behalten alles, nehmen aber nichts Neues.
	_fuellen(state, limit + 10)
	_check(not state.item_aufnehmen(_item(Enums.Rarity.MAGIC, 5)), "über dem Limit: keine neue Beute")
	_check(state.inventory.size() == limit + 10, "über dem Limit: nichts geht verloren")
	_check(state.warteliste_nachruecken() == 0, "über dem Limit: nichts rückt nach")
	state.reset_to_new_game()
	_check(state.beute_warteliste.is_empty() and state.inventory.is_empty(), "Neues Spiel leert Taschen und Warteliste")
	state.free()


func _test_warteliste_speichern() -> void:
	print("Warteliste übersteht Speichern/Laden (eigener Testpfad):")
	var state: Node = load("res://autoload/game_state.gd").new()
	_fuellen(state, state.TASCHEN_LIMIT)
	var wartend := _item(Enums.Rarity.LEGENDARY, 7)
	state.item_aufnehmen(wartend)
	var daten: Dictionary = state.to_save_dict()
	_check((daten["beute_warteliste"] as Array).size() == 1, "Warteliste steht im Spielstand")
	var neu: Node = load("res://autoload/game_state.gd").new()
	neu.apply_save_dict(JSON.parse_string(JSON.stringify(daten)))
	_check(neu.beute_warteliste.size() == 1 and neu.inventory.size() == state.TASCHEN_LIMIT,
		"Rundweg (JSON): Taschen und Warteliste")
	_check(neu.beute_warteliste[0].get_display_name() == wartend.get_display_name()
		and neu.beute_warteliste[0].rarity == wartend.rarity, "wartender Gegenstand unverändert")
	# Echte Datei-I/O auf dem Testpfad.
	SaveManager.delete_save(TEST_PFAD)
	_check(state.save_game(TEST_PFAD), "Speichern auf den Testpfad")
	var geladen: Node = load("res://autoload/game_state.gd").new()
	_check(geladen.load_game(TEST_PFAD) and geladen.beute_warteliste.size() == 1, "Laden vom Testpfad: Warteliste da")
	SaveManager.delete_save(TEST_PFAD)
	# Alte Spielstände ohne Feld: leere Warteliste.
	daten.erase("beute_warteliste")
	geladen.apply_save_dict(daten)
	_check(geladen.beute_warteliste.is_empty(), "alter Spielstand ohne Warteliste lädt leer")
	state.free()
	neu.free()
	geladen.free()


func _test_gewoehnliche() -> void:
	print("Gewöhnliche verkaufen:")
	var state: Node = load("res://autoload/game_state.gd").new()
	var liste: Array[ItemInstance] = []
	var erwartet := 0
	for i in 5:
		var grau := _item(Enums.Rarity.COMMON, 100 + i)
		erwartet += LootGenerator.sell_price(grau)
		liste.append(grau)
	liste.append(_item(Enums.Rarity.EPIC, 200))
	state.inventory = liste
	state.gold = 10
	var wert: Dictionary = state.gewoehnliche_wert()
	_check(int(wert["anzahl"]) == 5 and int(wert["gold"]) == erwartet, "Vorschau: Anzahl und Goldsumme")
	_check(state.inventory.size() == 6, "Vorschau verkauft nichts")
	var ergebnis: Dictionary = state.gewoehnliche_verkaufen()
	_check(int(ergebnis["anzahl"]) == 5 and state.gold == 10 + erwartet, "Verkauf: Gold gutgeschrieben")
	_check(state.inventory.size() == 1 and state.inventory[0].rarity == Enums.Rarity.EPIC, "nur Gewöhnliche verkauft")
	state.free()


# --- Szenen (mit Autoloads) -----------------------------------------------------

func _knopf_mit(wurzel: Node, anfang: Array) -> Button:
	for knoten in wurzel.find_children("*", "Button", true, false):
		var knopf := knoten as Button
		if knopf.is_queued_for_deletion() or not knopf.is_visible_in_tree():
			continue
		for text in anfang:
			if knopf.text.begins_with(text):
				return knopf
	return null


func _test_taschen_fenster(gs: Node) -> void:
	print("Taschen-voll-Fenster:")
	var taschen_voll = load("res://scripts/ui/taschen_voll.gd")  # untypisiert: nutzt Autoloads
	_fuellen(gs, gs.TASCHEN_LIMIT - 3)
	for i in 3:
		gs.inventory.append(_item(Enums.Rarity.COMMON, 300 + i))
	var wartend: Array[ItemInstance] = []
	for i in 4:
		var item := _item(Enums.Rarity.RARE, 400 + i)
		wartend.append(item)
		gs.item_aufnehmen(item)
	_check(gs.beute_warteliste.size() == 4, "vier Gegenstände warten")
	var buehne := Control.new()
	root.add_child(buehne)
	var aufgeraeumt := [false]
	var fenster: CanvasLayer = taschen_voll.pruefen(buehne, func() -> void: aufgeraeumt[0] = true)
	await _bilder(2)
	_check(fenster != null, "Fenster erscheint, wenn Beute wartet")
	var texte := ""
	for label in fenster.find_children("*", "Label", true, false):
		texte += (label as Label).text + "\n"
	_check(texte.contains("%d/%d" % [gs.TASCHEN_LIMIT, gs.TASCHEN_LIMIT]), "zeigt den Taschen-Stand N/300")
	_check(texte.contains(wartend[0].get_display_name()) and texte.contains("Lv %d" % wartend[0].item_level),
		"zeigt Name und Stufe der wartenden Gegenstände")
	var fokus := root.get_viewport().gui_get_focus_owner()
	_check(fokus != null and fenster.is_ancestor_of(fokus), "Fokus liegt im Fenster")
	var verkaufen := _knopf_mit(fenster, ["Gewöhnliche verkaufen (3 Teile", "Sell commons (3 items"])
	_check(verkaufen != null, "Knopf nennt die Anzahl der Gewöhnlichen")
	if verkaufen != null:
		verkaufen.pressed.emit()
		_check(gs.beute_warteliste.size() == 4 and int(gs.gewoehnliche_wert()["anzahl"]) == 3
			and verkaufen.text.begins_with(Loc.pick("Wirklich", "Really")), "Verkaufen: erster Klick fragt nur nach")
		verkaufen.pressed.emit()
		await _bilder(2)
		_check(gs.beute_warteliste.size() == 1 and gs.inventory.size() == gs.TASCHEN_LIMIT,
			"nach dem Verkauf rücken 3 Wartende nach, einer wartet weiter")
	_check(taschen_voll.pruefen(buehne, Callable()) == fenster, "zweiter Aufruf befüllt dasselbe Fenster neu")
	var aufraeumen := _knopf_mit(fenster, ["Inventar aufräumen", "Tidy up inventory"])
	_check(aufraeumen != null, "Knopf „Inventar aufräumen“")
	if aufraeumen != null:
		aufraeumen.pressed.emit()
		await _bilder(2)
		_check(aufgeraeumt[0] and gs.beute_warteliste.size() == 1, "Aufräumen: Inventar öffnen, Warteliste bleibt")
	fenster = taschen_voll.pruefen(buehne, Callable())
	await _bilder(2)
	var liegen := _knopf_mit(fenster, ["Liegen lassen", "Leave behind"])
	var liegen_da := liegen != null  # nach dem Schließen ist der Knopf freigegeben
	if liegen_da:
		liegen.pressed.emit()
		_check(gs.beute_warteliste.size() == 1 and liegen.text.begins_with(Loc.pick("Wirklich", "Really")),
			"Liegen lassen: erster Klick fragt nur nach")
		liegen.pressed.emit()
		await _bilder(2)
	_check(liegen_da and gs.beute_warteliste.is_empty(), "Liegen lassen: die Wartenden verfallen")
	_check(taschen_voll.pruefen(buehne, Callable()) == null, "ohne Warteliste kein Fenster")
	# Platz frei geworden (z. B. im Inventar angelegt): erst nachrücken —
	# passt alles, kommt kein Fenster.
	var spaeter := _item(Enums.Rarity.RARE, 450)
	gs.item_aufnehmen(spaeter)
	gs.inventory.pop_back()
	_check(taschen_voll.pruefen(buehne, Callable()) == null and gs.inventory.has(spaeter)
		and gs.beute_warteliste.is_empty(), "Platz frei: Wartendes rückt nach, kein Fenster")
	# Offenes Fenster, dann passt alles: es wird neu befüllt statt verloren.
	gs.item_aufnehmen(_item(Enums.Rarity.RARE, 451))
	fenster = taschen_voll.pruefen(buehne, Callable())
	await _bilder(1)
	gs.inventory.pop_back()
	_check(taschen_voll.pruefen(buehne, Callable()) == fenster and gs.beute_warteliste.is_empty(),
		"offenes Fenster bleibt erreichbar, auch wenn nichts mehr wartet")
	await _bilder(2)
	var ok_knopf := _knopf_mit(fenster, ["OK"])
	_check(ok_knopf != null, "dann nur noch „OK“")
	if ok_knopf != null:
		ok_knopf.pressed.emit()
	buehne.queue_free()
	await _bilder(2)


func _test_inventar_szene(gs: Node) -> void:
	print("Inventar: Tastatur, Auswahl ohne Neuaufbau, Seiten, Rückfragen:")
	gs.party = TestContent.make_party()
	gs.beute_warteliste.clear()
	gs.current_run = {}
	gs.ui_return_scene = ""
	var liste: Array[ItemInstance] = []
	for i in 130:
		liste.append(_item(Enums.Rarity.MAGIC, 500 + i))
	var episch := _item(Enums.Rarity.EPIC, 900)
	liste.append(episch)
	var grau_summe := 0
	for i in 4:
		var grau := _item(Enums.Rarity.COMMON, 950 + i)
		grau_summe += LootGenerator.sell_price(grau)
		liste.append(grau)
	gs.inventory = liste
	gs.gold = 100
	var szene = load("res://scenes/inventory/inventory_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	var kacheln: Dictionary = szene._bag_kacheln
	await _bilder(2)  # die Seitengröße richtet sich nach dem fertigen Layout
	_check(kacheln.size() == szene._je_seite and szene._je_seite >= 13,
		"Seite 1 zeigt %d Kacheln (von 135)" % szene._je_seite)
	var raster_hoehe: float = szene._raster.get_combined_minimum_size().y
	_check(raster_hoehe <= szene._raster_scroll.size.y + 0.5,
		"Seite passt in ganzen Reihen, ohne Scrollen (%.0f ≤ %.0f)" % [raster_hoehe, szene._raster_scroll.size.y])
	# Spielfenster 1280×720: 13 Spalten, 4 ganze Reihen über der Seitenzeile.
	_check(szene.kacheln_je_seite(Vector2(910, 340), 46, 290) == 52
		and szene.kacheln_je_seite(Vector2(910, 340), 46, 50) == 50
		and szene.kacheln_je_seite(Vector2(910, 857), 46, 290) == szene.SEITE_GROESSE
		and szene.kacheln_je_seite(Vector2(0, 0), 46, 290) == szene.SEITE_GROESSE,
		"Seitengröße: nur ganze Reihen")
	_check(szene._seiten_zeile.visible and szene._seite_label.text.contains("1/3"), "Seitenzeile: Seite 1/3")
	# Filterzahlen stimmen mit der Zählung von Hand.
	var waffen := 0
	for item in gs.inventory:
		if szene._passt(item, Enums.EquipSlot.WEAPON):
			waffen += 1
	var waffen_knopf: Button = szene._filter_knoepfe[Enums.EquipSlot.WEAPON]
	_check(waffen_knopf.text.ends_with("(%d)" % waffen), "Filterzahl Waffen in einem Durchlauf")

	# Zwei magische Kacheln (die epische steht vorn und wird später verkauft).
	var magische: Array[ItemInstance] = []
	for i in range(1, szene._raster.get_child_count()):
		for item in kacheln:
			if kacheln[item] == szene._raster.get_child(i) and item.rarity == Enums.Rarity.MAGIC:
				magische.append(item)
		if magische.size() >= 2:
			break
	var item_a: ItemInstance = magische[0]
	var erste: PanelContainer = kacheln[item_a]
	var zweite: PanelContainer = kacheln[magische[1]]
	_check(erste.focus_mode == Control.FOCUS_ALL, "Kacheln sind fokussierbar")
	szene._tastatur = true
	erste.grab_focus()
	await _bilder(1)
	var rahmen_sichtbar := false
	for panel in erste.find_children("*", "Panel", true, false):
		rahmen_sichtbar = rahmen_sichtbar or (panel as Panel).visible
	_check(rahmen_sichtbar, "Fokusrahmen sichtbar")
	_check(szene._popup != null and szene._popup_anker == erste, "Werte-Karte steht an der fokussierten Kachel")
	# Die Werte-Karte IST die Tastatur-Anzeige der Kachel: Die Tooltip-Tafel
	# (UiTheme) legt sich nicht noch darüber.
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	ui_theme._tastatur = true
	zweite.grab_focus()
	erste.grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(szene._popup != null and szene._popup_anker == erste and _tafel_text(ui_theme) == "~",
		"Kachel im Tastaturfokus: Werte-Karte, keine Tooltip-Tafel darüber")
	ui_theme._tastatur = false
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	erste.gui_input.emit(accept)
	await _bilder(1)
	_check(szene._auswahl == item_a, "E wählt aus")
	_check(szene._bag_kacheln.get(item_a) == erste and is_instance_valid(zweite) and zweite.get_parent() == szene._raster,
		"Auswahl ohne Neuaufbau: Kacheln bleiben dieselben")
	erste.gui_input.emit(accept)
	await _bilder(2)
	_check(item_a in szene._selected.equipment.values() and not gs.inventory.has(item_a), "zweites E legt an")
	var fokus := root.get_viewport().gui_get_focus_owner()
	_check(fokus != null and fokus.get_parent() == szene._raster, "Fokus rückt auf die nächste Taschen-Kachel")
	_check(is_instance_valid(zweite) and zweite.get_parent() == szene._raster, "andere Kacheln wiederverwendet")

	# Maus: Auswahl beim Loslassen, ebenfalls ohne Neuaufbau.
	var los := InputEventMouseButton.new()
	los.button_index = MOUSE_BUTTON_LEFT
	los.pressed = false
	zweite.gui_input.emit(los)
	await _bilder(1)
	_check(szene._auswahl == magische[1] and szene._bag_kacheln.get(magische[1]) == zweite,
		"Mausklick wählt aus, Kachel bleibt")
	# Messung (nur Ausgabe): Auswahl und Raster-Neuaufbau.
	var t0 := Time.get_ticks_usec()
	szene._auswahl_setzen(magische[0] if gs.inventory.has(magische[0]) else magische[1], false)
	var t1 := Time.get_ticks_usec()
	szene._raster_aufbauen()
	var t2 := Time.get_ticks_usec()
	print("  Messung: Auswahl %.1f ms, Raster-Auffrischung %.1f ms (%d Teile)" % [
		(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, gs.inventory.size()])

	# Seiten blättern.
	szene._seite_weiter.pressed.emit()
	await _bilder(1)
	_check(szene._seite == 1 and szene._seite_label.text.contains("2/3"), "Seite vor: 2/3")
	szene._seite_zurueck.pressed.emit()
	await _bilder(1)

	# Episch: erst der zweite Klick verkauft.
	szene._auswahl_setzen(episch, false)
	await _bilder(1)
	var verkaufen := _knopf_mit(szene._aktion_zeile, ["Verkaufen", "Sell ("])
	var gold_vorher: int = gs.gold
	if verkaufen != null:
		verkaufen.pressed.emit()
	_check(verkaufen != null and gs.inventory.has(episch) and verkaufen.text.begins_with(Loc.pick("Wirklich", "Really")),
		"Episch: erster Klick fragt nach")
	if verkaufen != null:
		verkaufen.pressed.emit()
		await _bilder(1)
	_check(not gs.inventory.has(episch) and gs.gold == gold_vorher + LootGenerator.sell_price(episch),
		"Episch: zweiter Klick verkauft")
	# Magisch: ein Klick reicht.
	var magisch: ItemInstance = null
	for item in szene._bag_kacheln:
		if item.rarity == Enums.Rarity.MAGIC:
			magisch = item
			break
	szene._auswahl_setzen(magisch, false)
	await _bilder(1)
	verkaufen = _knopf_mit(szene._aktion_zeile, ["Verkaufen", "Sell ("])
	if verkaufen != null:
		verkaufen.pressed.emit()
		await _bilder(1)
	_check(not gs.inventory.has(magisch), "Magisch: verkauft ohne Rückfrage")
	# Gewöhnliche: Knopf mit Anzahl und Summe, zweiter Klick. (Beim Anlegen
	# kam das gewöhnliche Startteil des Helden in die Taschen.)
	var wert: Dictionary = gs.gewoehnliche_wert()
	var grau_anzahl := int(wert["anzahl"])
	grau_summe = int(wert["gold"])
	var commons := _knopf_mit(szene._aktion_zeile, ["Gewöhnliche verkaufen", "Sell commons"])
	_check(grau_anzahl >= 4 and commons != null and commons.text.contains("(%d " % grau_anzahl)
		and commons.text.contains("+%d " % grau_summe),
		"„Gewöhnliche verkaufen“ nennt Anzahl und Goldsumme")
	gold_vorher = gs.gold
	if commons != null:
		commons.pressed.emit()
		_check(int(gs.gewoehnliche_wert()["anzahl"]) == grau_anzahl, "Gewöhnliche: erster Klick fragt nach")
		commons.pressed.emit()
		await _bilder(1)
	_check(int(gs.gewoehnliche_wert()["anzahl"]) == 0 and gs.gold == gold_vorher + grau_summe,
		"Gewöhnliche: zweiter Klick verkauft alle")
	_check(String(szene._meldung).contains("+%d" % grau_summe), "Rückmeldung nennt die Goldsumme")
	# Platz frei (etwa in einen leeren Slot angelegt): beim Auffrischen rückt
	# Wartendes nach und steht in Kopfzeile und Raster.
	var wartet := _item(Enums.Rarity.RARE, 990)
	gs.beute_warteliste.append(wartet)
	szene._auswahl = null
	szene._refresh()
	await _bilder(1)
	_check(gs.inventory.has(wartet) and gs.beute_warteliste.is_empty()
		and String(szene._meldung).contains("1"), "Auffrischen nimmt Wartendes auf")
	_check(szene._taschen_label.text.contains("%d/%d" % [gs.inventory.size(), gs.TASCHEN_LIMIT])
		and not szene._taschen_label.text.contains(Loc.pick("wartend", "waiting")), "Kopfzeile ohne Wartende")
	await _test_werte_planung(szene, gs)
	szene.queue_free()
	await _bilder(2)


## Spieltest 11, Funde 1 und 2: Hinweis nur einmal; jede Änderung der Planung
## macht den nächsten Wechsel (Held, Reiter, Zurück) wieder zur Rückfrage.
func _test_werte_planung(szene: Node, gs: Node) -> void:
	print("Werte-Seite: geplante Punkte und Wechsel:")
	var held: Combatant = gs.party[0]
	held.stat_points = 5
	szene._selected = held
	szene._tab = &"werte"
	szene._refresh()
	await _bilder(1)
	var alloc = szene._alloc  # untypisiert: StatAllocator braucht Autoloads
	var hinweis := Loc.pick("gehen verloren", "are lost")
	alloc._nudge(&"strength", 1)
	_check(not szene._wechsel_erlaubt(gs.party[1]), "1. Wechsel mit Planung: Rückfrage")
	_check(not szene._wechsel_erlaubt(gs.party[2]), "anderer Held: wieder Rückfrage")
	_check(not szene._wechsel_erlaubt(gs.party[1]), "und zurück: Rückfrage")
	_check(alloc._points_label.text.count(hinweis) == 1, "Hinweis steht genau einmal da")
	alloc._nudge(&"strength", 1)
	_check(alloc._points_label.text.count(hinweis) == 0, "Änderung der Planung nimmt den Hinweis weg")
	_check(not szene._wechsel_erlaubt(gs.party[1]), "nach der Änderung fragt derselbe Wechsel neu")
	_check(szene._wechsel_erlaubt(gs.party[1]), "zweiter gleicher Wechsel führt aus")
	_check(not szene._wechsel_erlaubt(&"ausruestung"), "Reiterwechsel mit Planung: Rückfrage")
	_check(not szene._wechsel_erlaubt(&"zurueck"), "Zurück mit Planung: Rückfrage")
	_check(szene._wechsel_erlaubt(&"zurueck"), "zweites Zurück führt aus")
	alloc._pending.clear()
	_check(szene._wechsel_erlaubt(&"ausruestung"), "ohne Planung: sofort")
	szene._tab = &"ausruestung"
	held.stat_points = 0


## Co-op: Gast-Helden (Meta guest_peer) sind Kopien beim Host — Inventar und
## Werkstatt bieten sie nicht an (sonst Item-Duplikat / Verlust beim Trennen).
## Auto-Verkauf (BeuteFilter): der Einlass für Beute, Vorschau und Verkauf,
## das Fenster im Inventar. Die Einstellungen gehen in eine Wegwerf-Datei.
## Marken „Neu“ und „Besser für X“ samt Gedächtnis im Spielstand.
func _test_fund_marken(gs: Node) -> void:
	print("Fund-Marken:")
	var held := Combatant.create("Mira", StatBlock.new(), true)
	var helm := ItemLibrary.make_item(&"helm_leicht", 5)
	_check(BeuteMarken.ist_besser(helm, held), "freier Helmplatz: besser")
	_check(not BeuteMarken.ist_besser(ItemLibrary.make_item(&"schwert", 5), held), "freie Waffenhand zählt nicht")
	held.equip(helm)
	_check(BeuteMarken.ist_besser(ItemLibrary.make_item(&"helm_leicht", 12), held), "gleiche Basis, höhere Stufe: besser")
	_check(not BeuteMarken.ist_besser(ItemLibrary.make_item(&"helm_leicht", 5), held), "gleich gut: keine Marke")
	_check(not BeuteMarken.ist_besser(ItemLibrary.make_item(&"helm_schwer", 40), held), "andere Basis: nicht eindeutig")
	var flink := ItemLibrary.make_item(&"helm_leicht", 5)
	flink.affixes.append(ItemLibrary.get_affix(&"flink"))
	flink.affix_rolls.append(1.0)
	_check(BeuteMarken.ist_besser(flink, held), "zusätzlicher Wert: besser")
	held.equip(flink)
	_check(not BeuteMarken.ist_besser(ItemLibrary.make_item(&"helm_leicht", 40), held),
		"höhere Stufe, aber ein Wert fehlt: keine Marke")
	held.equip(ItemLibrary.make_item(&"ring", 9))
	_check(BeuteMarken.ist_besser(ItemLibrary.make_item(&"ring", 1), held), "zweiter Ringplatz frei: besser")
	held.equip(ItemLibrary.make_item(&"schwert", 3))
	_check(not BeuteMarken.ist_besser(ItemLibrary.make_item(&"koecher", 20), held), "Köcher ohne Fernkampfwaffe: keine Marke")
	var helden: Array[Combatant] = [held]
	_check(BeuteMarken.besser_fuer(ItemLibrary.make_item(&"schwert", 30), helden) == ["Mira"], "Name des Helden")
	var wahl := BeuteMarken.vergleich(ItemLibrary.make_item(&"schwert", 30), helden)
	_check(wahl["held"] == held and wahl["teil"] == held.equipment[Enums.EquipSlot.WEAPON],
		"Vergleich mit der angelegten Waffe")

	var einst: Node = root.get_node(^"Settings")
	var filter_vorher: Dictionary = einst.beute_filter.duplicate(true)
	einst.beute_filter = BeuteFilter.standard()
	gs.party = [held] as Array[Combatant]
	gs.reserve.clear()
	gs.inventory.clear()
	gs.beute_warteliste.clear()
	gs.funde.clear()
	var erste := ItemLibrary.make_item(&"armbrust", 5)
	gs.beute_aufnehmen(erste)
	_check(erste.has_meta(BeuteMarken.META_NEU), "erste Armbrust: Neu")
	gs.inventory.clear()  # verkauft: bleibt gefunden
	var zweite := ItemLibrary.make_item(&"armbrust", 6)
	gs.beute_aufnehmen(zweite)
	_check(not zweite.has_meta(BeuteMarken.META_NEU), "zweite Armbrust nach dem Verkauf: nicht Neu")
	var getragen := ItemLibrary.make_item(&"schwert", 6)
	gs.beute_aufnehmen(getragen)
	_check(not getragen.has_meta(BeuteMarken.META_NEU), "Basis, die ein Held trägt: nicht Neu")
	einst.beute_filter = BeuteFilter.normalisieren({"an": true, "seltenheit": [0]})
	gs.beute_aufnehmen(ItemLibrary.make_item(&"dolch", 6))
	einst.beute_filter = BeuteFilter.standard()
	var dolch := ItemLibrary.make_item(&"dolch", 6)
	gs.beute_aufnehmen(dolch)
	_check(dolch.has_meta(BeuteMarken.META_NEU), "automatisch Verkauftes zählt nicht als gefunden")

	# Speichern und Laden; Stände ohne das Feld kennen nur den Besitz.
	gs.inventory.clear()
	var daten: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	_check(SaveManager.form_fehler(daten) == "" and "basis:armbrust" in daten["funde"], "„funde“ steht im Spielstand")
	var geladen: Node = load("res://autoload/game_state.gd").new()
	geladen.apply_save_dict(daten)
	_check(geladen.funde.has("basis:armbrust") and geladen.funde.has("basis:schwert"), "Gefundenes übersteht das Laden")
	daten.erase("funde")
	geladen.apply_save_dict(daten)
	_check(not geladen.funde.has("basis:armbrust") and geladen.funde.has("basis:schwert")
		and geladen.funde.has("basis:helm_leicht"), "alter Stand: nur der Besitz beim Laden zählt")
	geladen.free()

	# Deckel mit dem eigenen Filter.
	var teile: Array[ItemInstance] = [_item(Enums.Rarity.MAGIC, 5001), _item(Enums.Rarity.RARE, 5002),
		_item(Enums.Rarity.EPIC, 5003), _item(Enums.Rarity.MAGIC, 5004)]
	_check(gs.beute_deckeln(teile, 2)["items"].size() == 2, "Filter aus: 2 Teile bleiben")
	einst.beute_filter = BeuteFilter.normalisieren({"an": true, "seltenheit": [1]})
	_check(gs.beute_deckeln(teile, 2)["items"].size() == 4, "Filter an: seine Treffer zählen nicht zum Deckel")
	_check(root.get_node(^"Net").BEUTE_VERKAUFT == gs.BeuteWeg.VERKAUFT, "Koop: dieselbe Zahl wie BeuteWeg.VERKAUFT")

	# Behalten-Liste des eingeschalteten Filters: nie zu Gold, auch graue ab Stufe 10.
	var ring := ItemLibrary.make_item(&"ring", 20)  # grau, trägt Glück
	var zwei: Array[ItemInstance] = [ring, _item(Enums.Rarity.EPIC, 5005)]
	einst.beute_filter = BeuteFilter.normalisieren({"an": true, "seltenheit": [0], "werte": ["luck"]})
	_check(gs.beute_deckeln(zwei, 2)["items"] == zwei and gs.beute_deckeln([ring] as Array[ItemInstance], 2)["gold"] == 0,
		"Behalten-Liste: der graue Ring bleibt")
	einst.beute_filter = BeuteFilter.normalisieren({"an": false, "seltenheit": [0], "werte": ["luck"]})
	_check(gs.beute_deckeln(zwei, 2)["items"] == [zwei[1]], "Filter aus: der graue Ring wird Gold wie bisher")
	einst.beute_filter = filter_vorher
	gs.inventory.clear()


## Koop-Gast: Das Beute-Paket des Hosts wird mit dem eigenen Stand gedeckelt
## und bringt fürs Panel die behaltenen Teile samt Marken mit.
func _test_gast_beute(gs: Node) -> void:
	print("Koop-Gast: Beute-Paket mit Deckel und Marken:")
	var einst: Node = root.get_node(^"Settings")
	var filter_vorher: Dictionary = einst.beute_filter.duplicate(true)
	einst.beute_filter = BeuteFilter.standard()
	var held := Combatant.create("Gastheld", StatBlock.new(), true)
	gs.party = [held] as Array[Combatant]
	gs.reserve.clear()
	gs.inventory.clear()
	gs.beute_warteliste.clear()
	gs.funde.clear()
	var teile: Array = []
	var rarities := [Enums.Rarity.MAGIC, Enums.Rarity.EPIC, Enums.Rarity.RARE, Enums.Rarity.MAGIC]
	for i in rarities.size():
		var teil := ItemLibrary.make_item(&"helm_leicht", 5)
		teil.rarity = rarities[i]
		teile.append(teil.to_dict())
	var rest := 0
	for i in [0, 3]:
		rest += LootGenerator.sell_price(ItemInstance.from_dict(teile[i]))
	var net: Node = load("res://autoload/net.gd").new()
	net._gs = gs
	net.autosave = false
	var paket := {"xp": 0, "gold": 10, "materials": {}, "items": teile, "deckel": 2.0}  # JSON: Kommazahl
	var gold_vorher: int = gs.gold
	net._apply_gains(paket)
	_check(gs.inventory.size() == 2 and paket["items"].size() == 2, "Gast: 2 Teile bleiben")
	_check(gs.gold == gold_vorher + 10 + rest and paket["gold"] == 10 + rest and paket["ueberschuss"] == 2,
		"Gast: der Rest ist Gold (+%d)" % rest)
	_check(paket["marken"].size() == 2 and paket["marken"][0]["neu"] and not paket["marken"][1]["neu"]
		and paket["marken"][0]["besser"] == ["Gastheld"], "Gast: Marken je Teil %s" % [paket["marken"]])
	# Automatisch Verkauftes: nicht in der Fundliste, sondern Anzahl und Gold.
	gs.inventory.clear()
	einst.beute_filter = BeuteFilter.normalisieren({"an": true, "seltenheit": [1]})
	var zweites := {"xp": 0, "gold": 10, "materials": {}, "items": [teile[0], teile[1], teile[3]], "deckel": 2.0}
	gold_vorher = gs.gold
	net._apply_gains(zweites)
	_check(zweites["items"].size() == 1 and zweites["marken"].size() == 1 and gs.inventory.size() == 1,
		"Gast: verkaufte Teile stehen nicht in der Fundliste")
	_check(zweites["verkauft_anzahl"] == 2 and zweites["verkauft_gold"] == rest and zweites["gold"] == 10
		and gs.gold == gold_vorher + 10 + rest, "Gast: Anzahl und Gold des Verkaufs (%d, +%d)"
		% [zweites["verkauft_anzahl"], zweites["verkauft_gold"]])
	net.free()
	einst.beute_filter = filter_vorher
	gs.inventory.clear()


func _test_auto_verkauf(gs: Node) -> void:
	print("Auto-Verkauf:")
	var einst: Node = root.get_node(^"Settings")
	# Fenster und Bildschirm hängen an Autoloads: erst jetzt per load() laden.
	var fenster_klasse: GDScript = load("res://scripts/ui/beute_filter_fenster.gd")
	var bildschirm: GDScript = load("res://scripts/ui/bildschirm.gd")
	var leer: Array[ItemInstance] = []
	var filter_vorher: Dictionary = einst.beute_filter.duplicate(true)
	var pfad_vorher: String = einst.speicher_pfad
	einst.speicher_pfad = "user://selftest_auto_verkauf.json"
	gs.party = TestContent.make_party()
	for held in gs.party:
		held.level = 30
	gs.beute_warteliste.clear()
	gs.current_run = {}
	gs.ui_return_scene = ""
	gs.inventory = leer.duplicate()
	gs.gold = 100
	_check(gs.schwaechste_stufe() == 30, "schwächster Held: Stufe 30")
	_check(root.get_node(^"Net").BEUTE_WARTET == gs.BeuteWeg.WARTET, "Koop-Zähler nutzt dieselbe Zahl wie BeuteWeg.WARTET")

	# --- Einlass für Beute ---
	var grau := _item(Enums.Rarity.COMMON, 4001)
	var blau := _item(Enums.Rarity.MAGIC, 4002)
	einst.beute_filter = BeuteFilter.normalisieren({"an": false, "seltenheit": [0, 1]})
	_check(gs.beute_aufnehmen(grau) == gs.BeuteWeg.TASCHEN and gs.inventory.has(grau),
		"Filter aus: Beute kommt in die Taschen")
	gs.inventory.clear()
	einst.beute_filter = BeuteFilter.normalisieren({"an": true, "seltenheit": [0]})
	var gold_vorher: int = gs.gold
	_check(gs.beute_aufnehmen(grau) == gs.BeuteWeg.VERKAUFT, "Filter an, Treffer: Beute wird verkauft")
	_check(gs.gold == gold_vorher + LootGenerator.sell_price(grau) and gs.inventory.is_empty(),
		"Verkaufte Beute: Gold gutgeschrieben, nichts in den Taschen")
	_check(gs.beute_aufnehmen(blau) == gs.BeuteWeg.TASCHEN and gs.inventory.has(blau),
		"Filter an, kein Treffer: Beute kommt in die Taschen")
	var gekauft := _item(Enums.Rarity.COMMON, 4003)
	_check(gs.item_aufnehmen(gekauft) and gs.inventory.has(gekauft),
		"Händler und Schmiede (item_aufnehmen): Gekauftes bleibt, auch wenn der Filter es träfe")
	_fuellen(gs, gs.TASCHEN_LIMIT)
	_check(gs.beute_aufnehmen(_item(Enums.Rarity.COMMON, 4005)) == gs.BeuteWeg.VERKAUFT
		and gs.beute_warteliste.is_empty(), "volle Taschen: ein Treffer wird verkauft, statt zu warten")
	_check(gs.beute_aufnehmen(_item(Enums.Rarity.MAGIC, 4006)) == gs.BeuteWeg.WARTET
		and gs.beute_warteliste.size() == 1, "volle Taschen: ein Nichttreffer wartet")
	gs.beute_warteliste.clear()
	# Stufen-Grenze gegen den schwächsten Helden (30).
	einst.beute_filter = BeuteFilter.normalisieren({"an": true, "seltenheit": [0], "stufe": 5})
	gs.inventory = leer.duplicate()
	var tief := ItemLibrary.make_item(&"schwert", 25)
	var hoch := ItemLibrary.make_item(&"schwert", 26)
	_check(gs.beute_aufnehmen(tief) == gs.BeuteWeg.VERKAUFT and gs.beute_aufnehmen(hoch) == gs.BeuteWeg.TASCHEN,
		"Stufen-Grenze 5 bei Held 30: Stufe 25 verkauft, Stufe 26 bleibt")

	# --- Vorschau und Verkauf ---
	var drei_grau: Array[ItemInstance] = []
	var erwartet := 0
	for i in 3:
		var g := _item(Enums.Rarity.COMMON, 4100 + i)
		erwartet += LootGenerator.sell_price(g)
		drei_grau.append(g)
	var episch := _item(Enums.Rarity.EPIC, 4110)
	einst.beute_filter = BeuteFilter.normalisieren({"an": false, "seltenheit": [0]})
	gs.inventory = drei_grau.duplicate()
	gs.inventory.append(episch)
	var wert: Dictionary = gs.beute_filter_wert()
	_check(int(wert["anzahl"]) == 3 and int(wert["gold"]) == erwartet, "Vorschau: Anzahl und Gold (auch bei „aus“)")
	_check(gs.inventory.size() == 4, "Vorschau verkauft nichts")
	var gold_davor: int = gs.gold
	var ergebnis: Dictionary = gs.beute_filter_verkaufen()
	_check(int(ergebnis["anzahl"]) == 3 and gs.gold == gold_davor + erwartet, "Jetzt verkaufen: Gold gutgeschrieben")
	_check(gs.inventory.size() == 1 and gs.inventory[0] == episch, "Jetzt verkaufen: nur Treffer weg")

	# --- Das Fenster im Inventar ---
	gs.inventory = drei_grau.duplicate()
	gs.inventory.append(episch)
	var szene = load("res://scenes/inventory/inventory_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	var knopf := _knopf_mit(szene, ["Auto-Verkauf", "Auto-sell"])
	_check(knopf != null, "Inventar hat den Knopf „Auto-Verkauf …“")
	if knopf == null:
		szene.queue_free()
		return
	einst.beute_filter = BeuteFilter.standard()
	knopf.pressed.emit()
	await _bilder(3)
	var fenster: CanvasLayer = fenster_klasse.offenes(szene)
	_check(fenster != null, "der Knopf öffnet das Fenster")
	if fenster == null:
		szene.queue_free()
		return
	var vorschau: Label = fenster.get_meta(&"vorschau")
	var verkaufen: Button = fenster.get_meta(&"verkaufen")
	_check(vorschau.text.contains("0") and verkaufen.disabled, "Standard: nichts angehakt, nichts zu verkaufen")
	var grau_knopf := _knopf_mit(fenster, [LootGenerator.rarity_name(Enums.Rarity.COMMON)])
	_check(grau_knopf != null and grau_knopf.toggle_mode, "Seltenheiten sind Umschalter")
	grau_knopf.button_pressed = true
	_check((einst.beute_filter["seltenheit"] as Array).has(0), "Anhaken ändert den Filter")
	_check(vorschau.text.contains("3") and not verkaufen.disabled, "Vorschau zählt 3 Treffer")
	var art_knopf := _knopf_mit(fenster, [BlockLibrary.family_label(&"schwert")])
	_check(art_knopf != null and art_knopf.button_pressed, "Arten sind alle angehakt")
	art_knopf.button_pressed = false
	_check(not (einst.beute_filter["arten"] as Array).has("schwert"), "Abhaken nimmt die Art heraus")
	art_knopf.button_pressed = true
	var an_knopf := fenster.find_children("*", "CheckButton", true, false)[0] as CheckButton
	an_knopf.button_pressed = true
	_check(bool(einst.beute_filter["an"]), "Schalter „Beute automatisch verkaufen“ wirkt")
	# Zweiter Klick verkauft.
	var gold_fenster: int = gs.gold
	verkaufen.pressed.emit()
	_check(verkaufen.text.contains("Wirklich") or verkaufen.text.contains("Really"), "erster Klick fragt nach")
	_check(gs.inventory.size() == 4, "erster Klick verkauft noch nichts")
	verkaufen.pressed.emit()
	_check(gs.inventory.size() == 1 and gs.gold == gold_fenster + erwartet, "zweiter Klick verkauft die Treffer")
	_check(vorschau.text.contains("3") and verkaufen.disabled, "danach: Ergebnis steht da, nichts mehr zu verkaufen")
	# Esc schließt und speichert.
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	var waechter: Node = null
	for kind in fenster.get_children():
		if kind.get_script() == bildschirm.EscWaechter:
			waechter = kind
	_check(waechter != null, "das Fenster hat einen Esc-Wächter")
	if waechter != null:
		waechter._unhandled_input(esc)
	await _bilder(3)
	_check(fenster_klasse.offenes(szene) == null, "Esc schließt das Fenster")
	_check(FileAccess.file_exists(einst.speicher_pfad), "Schließen speichert die Einstellungen")
	for endung in ["", ".bak", ".tmp"]:
		var datei: String = ProjectSettings.globalize_path(einst.speicher_pfad + endung)
		if FileAccess.file_exists(datei):
			DirAccess.remove_absolute(datei)
	szene.queue_free()
	await _bilder(2)
	einst.beute_filter = filter_vorher
	einst.speicher_pfad = pfad_vorher


func _test_gast_helden_gesperrt(gs: Node) -> void:
	print("Co-op: Gast-Helden im Inventar und in der Werkstatt gesperrt:")
	gs.party = TestContent.make_party()
	var gast: Combatant = gs.party.back()
	gast.set_meta(&"guest_peer", 1)
	# Auch an erster Stelle darf der Gast nie gewählt sein.
	gs.party.erase(gast)
	gs.party.push_front(gast)
	_check(not gs.eigene_helden().has(gast) and gs.eigene_helden().size() == gs.party.size() - 1,
		"eigene_helden ohne Gast")
	for pfad in ["res://scenes/inventory/inventory_scene.tscn", "res://scenes/workshop/skill_workshop.tscn"]:
		var szene: Node = load(pfad).instantiate()
		root.add_child(szene)
		await _bilder(3)
		var namen: Array[String] = []
		for knopf in szene._char_bar.get_children():
			if knopf is Button:
				namen.append((knopf as Button).text)
		var gast_da := namen.any(func(t: String) -> bool: return t.begins_with(gast.display_name + " "))
		_check(szene._selected != gast and not gast_da,
			"%s: Gast-Held weder gewählt noch in der Heldenleiste %s" % [pfad.get_file(), namen])
		if "_geaendert" in szene:
			szene._geaendert = false
		szene.queue_free()
		await _bilder(2)
	gast.remove_meta(&"guest_peer")


## Händler: Medaillen-Tausch „Wunsch-Karte“ bei vollem Kartenlager ist
## gesperrt — keine Medaillen weg, keine verfallene Karte.
func _test_wunschkarte_lager_voll(gs: Node) -> void:
	print("Händler: Wunsch-Karte bei vollem Kartenlager:")
	gs.party = TestContent.make_party()
	var karten_vorher: Array = gs.cards.duplicate()
	gs.cards.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	while gs.cards.size() < gs.card_capacity:
		gs.cards.append(CardFactory.make_card(1, rng))
	var medaillen_vorher: int = gs.medals
	gs.medals = 9
	var shop: Node = load("res://scenes/hub/shop_scene.tscn").instantiate()
	root.add_child(shop)
	await _bilder(3)
	var knopf: Button = null
	for b in shop.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(Loc.pick("5 Medaillen", "5 medals")):
			knopf = b
	_check(knopf != null and knopf.disabled, "Wunsch-Karte gesperrt, solange das Lager voll ist (%s)" % [knopf.text if knopf else "-"])
	if knopf != null:
		knopf.pressed.emit()  # auch erzwungen: nichts passiert
	_check(gs.medals == 9 and gs.cards.size() == gs.card_capacity, "keine Medaillen abgezogen")
	shop.queue_free()
	await _bilder(2)
	gs.medals = medaillen_vorher
	gs.cards.clear()
	gs.cards.append_array(karten_vorher)


## Händler: Medaillen-Stufe „Schatzkarte“ bei vollem Kartenlager — der Knopf
## ist gesperrt und nennt den Zustand; die Stufe bleibt abholbar und klappt,
## sobald ein Platz frei ist.
func _test_stufe_lager_voll(gs: Node) -> void:
	print("Händler: Stufe „Schatzkarte“ bei vollem Kartenlager:")
	gs.party = TestContent.make_party()
	var karten_vorher: Array = gs.cards.duplicate()
	var gesamt_vorher: int = gs.medaillen_gesamt
	var stufen_vorher: int = gs.medaillen_stufen
	gs.cards.clear()
	while gs.cards.size() < gs.card_capacity:
		gs.cards.append(CardFactory.make_starter_card())
	gs.medaillen_gesamt = 20
	gs.medaillen_stufen = 2
	var shop: Node = load("res://scenes/hub/shop_scene.tscn").instantiate()
	root.add_child(shop)
	await _bilder(3)
	shop._open_section(&"medaillen")
	await _bilder(1)
	# Der erste „Abholen“-Knopf der Medaillen-Liste gehört zu den Medaillen-Stufen.
	var knopf := _knopf_mit(shop._medal_list, [Loc.pick("Abholen", "Claim")])
	_check(knopf != null and knopf.disabled and knopf.text.contains(Loc.pick("Kartenlager voll", "map storage full")),
		"Abholen gesperrt mit Zustandstext (%s)" % [knopf.text if knopf else "-"])
	if knopf != null:
		knopf.pressed.emit()  # auch erzwungen: nichts verfällt
	_check(gs.medaillen_stufen == 2 and gs.cards.size() == gs.card_capacity, "die Stufe bleibt offen, keine Karte verfallen")
	gs.cards.pop_back()
	shop._refresh()
	await _bilder(2)
	knopf = _knopf_mit(shop._medal_list, [Loc.pick("Abholen", "Claim")])
	_check(knopf != null and not knopf.disabled and knopf.text == Loc.pick("Abholen", "Claim"),
		"ein Platz frei: Abholen wieder bedienbar (%s)" % [knopf.text if knopf else "-"])
	if knopf != null:
		knopf.pressed.emit()
		await _bilder(2)
	_check(gs.medaillen_stufen == 3 and gs.cards.size() == gs.card_capacity, "Schatzkarte liegt im Lager, Stufe abgeholt")
	shop.queue_free()
	await _bilder(2)
	gs.medaillen_gesamt = gesamt_vorher
	gs.medaillen_stufen = stufen_vorher
	gs.cards.clear()
	gs.cards.append_array(karten_vorher)


## Wartet die Verzögerung der Tooltip-Tafel ab (echte Zeit, wie die Tafel).
func _tafel_abwarten(ui_theme: Variant) -> void:
	await create_timer(ui_theme.FOKUS_TAFEL_VERZUG + 0.2, true, false, true).timeout
	await process_frame


## Text der sichtbaren Tooltip-Tafel ("~" = keine Tafel).
func _tafel_text(ui_theme: Variant) -> String:
	var ebene: Variant = ui_theme._tafel
	if not is_instance_valid(ebene) or (ebene as Node).is_queued_for_deletion() or not (ebene as CanvasLayer).visible:
		return "~"
	return ((ebene as Node).get_child(0).get_child(0) as Label).text


## Steht `text` als sichtbares Label in `zeile`?
func _zeile_zeigt(zeile: Node, text: String) -> bool:
	for knoten in zeile.find_children("*", "Label", true, false):
		if (knoten as Label).text == text and (knoten as Label).is_visible_in_tree():
			return true
	return false


func _label_texte(wurzel: Node) -> String:
	var texte := ""
	for knoten in wurzel.find_children("*", "Label", true, false):
		if not knoten.is_queued_for_deletion():
			texte += (knoten as Label).text + "\n"
	return texte


## Inventar » Tränke & Feldzauber: das Ergebnis von Feldzauber UND Trank steht
## im selben Reiter (vorher gar nicht bzw. später veraltet im Ausrüstungs-
## reiter), der Fokus bleibt auf dem gedrückten Knopf, und beim Reiterwechsel
## verschwindet die Zeile.
func _test_traenke_ergebnis(gs: Node) -> void:
	print("Inventar: Ergebnis von Feldzauber und Trank im Reiter Tränke:")
	gs.party = TestContent.make_party()
	gs.beute_warteliste.clear()
	gs.inventory.clear()
	gs.current_run = {}
	gs.ui_return_scene = ""
	var traenke_vorher: Dictionary = gs.consumables.duplicate()
	gs.consumables.clear()
	gs.add_consumable(&"heiltrank", 7)  # Vorrat: bleibt beim Benutzen unberührt
	# Patient mit vielen HP: weder Zauber noch Trank heilen ihn voll, die Knöpfe
	# bleiben bedienbar (der Fokus soll auf DEMSELBEN Knopf wieder landen).
	var patient: Combatant = gs.party[0]
	patient.item_einstecken(&"heiltrank")
	patient.item_einstecken(&"heiltrank")
	patient.stats.vitality = 400
	patient.recompute_derived()
	patient.hp = 1
	var heiler: Combatant = gs.party[2]
	heiler.level = 30
	heiler.peak_level = 30
	heiler.recompute_derived()
	heiler.mp = heiler.max_mp
	var heilung := Skill.new()
	heilung.display_name = "Probeheilung"
	heilung.blocks = [BlockLibrary.get_block(&"src_spell"), BlockLibrary.get_block(&"form_ally"),
		BlockLibrary.get_block(&"elem_holy")] as Array[SkillBlock]
	var skills: Array[Skill] = [heilung]
	heiler.skills = skills
	var szene = load("res://scenes/inventory/inventory_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._tab_buttons[&"traenke"].pressed.emit()
	await _bilder(2)
	_check(szene._tab == &"traenke" and szene._selected == patient, "Reiter Tränke offen, Ziel ist der Patient")

	var wirken := _knopf_mit(szene._inventory_list, ["Wirken", "Cast"])
	_check(wirken != null and not wirken.disabled, "Feldzauber „Wirken“ bedienbar")
	if wirken != null:
		var knopf_text := wirken.text  # der Knopf selbst wird beim Neuaufbau freigegeben
		wirken.grab_focus()
		await _bilder(1)
		var hp_vorher := patient.hp
		wirken.pressed.emit()
		await _bilder(2)
		var zeile := "%s: %s +%d HP" % [heilung.display_name, patient.display_name, patient.hp - hp_vorher]
		_check(patient.hp > hp_vorher and _label_texte(szene._inventory_list).contains(zeile),
			"Feldzauber-Ergebnis steht im Reiter Tränke (%s)" % zeile)
		var fokus := root.get_viewport().gui_get_focus_owner() as Button
		_check(fokus != null and not fokus.is_queued_for_deletion() and szene._inventory_list.is_ancestor_of(fokus)
			and fokus.text == knopf_text, "Fokus liegt wieder auf „Wirken“ (%s)" % [fokus.text if fokus else "-"])

	var heil := ConsumableLibrary.get_def(&"heiltrank")
	# Trank im Inventar des Patienten wählen: der Fokus springt auf seine Aktion.
	var platz_knopf := _platz_knopf(szene, &"heiltrank")
	_check(platz_knopf != null, "Heiltrank steht als Platz im Inventar des Patienten")
	if platz_knopf != null:
		platz_knopf.grab_focus()
		platz_knopf.pressed.emit()
		await _bilder(2)
	var benutzen := _knopf_mit(szene._inventory_list, ["Benutzen", "Use:"])
	_check(benutzen != null and not benutzen.disabled, "Trank „Benutzen“ bedienbar")
	_check(benutzen != null and root.get_viewport().gui_get_focus_owner() == benutzen,
		"nach dem Wählen liegt der Fokus auf „Benutzen“")
	var trank_zeile := ""
	if benutzen != null:
		var knopf_text := benutzen.text
		benutzen.grab_focus()
		await _bilder(1)
		var hp_vorher := patient.hp
		benutzen.pressed.emit()
		await _bilder(2)
		trank_zeile = "%s: %s +%d HP" % [heil.display_name, patient.display_name, patient.hp - hp_vorher]
		var texte := _label_texte(szene._inventory_list)
		_check(patient.hp > hp_vorher and texte.contains(trank_zeile),
			"Trank-Ergebnis steht im Reiter Tränke (%s)" % trank_zeile)
		_check(not texte.contains(heilung.display_name + ": "), "die Zeile davor ist ersetzt, nicht angehängt")
		var fokus := root.get_viewport().gui_get_focus_owner() as Button
		_check(fokus != null and not fokus.is_queued_for_deletion() and szene._inventory_list.is_ancestor_of(fokus)
			and fokus.text == knopf_text, "Fokus liegt wieder auf „Benutzen“ (%s)" % [fokus.text if fokus else "-"])
		_check(patient.items == [&"heiltrank"] and gs.consumable_count(&"heiltrank") == 7,
			"genau ein Trank verbraucht — aus dem Inventar des Helden, nicht aus dem Vorrat")

	# Reiterwechsel: nichts Veraltetes, weder drüben noch nach der Rückkehr.
	szene._tab_buttons[&"ausruestung"].pressed.emit()
	await _bilder(2)
	_check(not _label_texte(szene._aktion_zeile).contains(" HP"),
		"Ausrüstungsreiter zeigt kein Ergebnis aus dem Reiter Tränke nachträglich")
	szene._tab_buttons[&"traenke"].pressed.emit()
	await _bilder(2)
	_check(not trank_zeile.is_empty() and not _label_texte(szene._inventory_list).contains(trank_zeile),
		"zurück im Reiter Tränke: die alte Zeile ist weg")

	# Innere Ruhe mit Form Verbündeter trifft wie im Kampf den Wirkenden, nicht
	# den gewählten Helden: Ist der Wirkende gesund, bleibt der Knopf gesperrt
	# und nennt ihn — auch wenn der gewählte Held verwundet ist.
	var ruhe := Skill.new()
	ruhe.display_name = "Proberuhe"
	ruhe.blocks = [BlockLibrary.get_block(&"src_koerper"), BlockLibrary.get_block(&"form_ally"),
		BlockLibrary.get_block(&"eff_innere_ruhe")] as Array[SkillBlock]
	var nur_ruhe: Array[Skill] = [ruhe]
	heiler.skills = nur_ruhe
	heiler.statuses.clear()
	heiler.hp = heiler.max_hp
	patient.hp = 1
	szene._refresh()
	await _bilder(2)
	var ruhe_knopf := _knopf_mit(szene._inventory_list, ["Wirken", "Cast"])
	_check(ruhe.is_valid(heiler) and szene._selected == patient and ruhe_knopf != null and ruhe_knopf.disabled
		and ruhe_knopf.tooltip_text.contains(heiler.display_name)
		and not ruhe_knopf.tooltip_text.contains(patient.display_name),
		"Innere Ruhe auf Verbündeten, Wirkender gesund: gesperrt, der Hinweis nennt den Wirkenden (%s)"
		% [ruhe_knopf.tooltip_text if ruhe_knopf else "-"])

	# Der Grund steht sichtbar in der Zeile: Ein gesperrter Knopf ist per
	# Tastatur nicht erreichbar, sein Tooltip also nie zu sehen.
	var ohne_wirkung := Loc.pick("Keine Wirkung auf %s", "No effect on %s")
	_check(ruhe_knopf != null and ruhe_knopf.focus_mode == Control.FOCUS_NONE
		and _zeile_zeigt(ruhe_knopf.get_parent(), ohne_wirkung % heiler.display_name),
		"gesperrter Feldzauber: per Tastatur nicht erreichbar, Grund steht als Nebenzeile in der Zeile")
	var trank_frei := _knopf_mit(szene._inventory_list, ["Benutzen", "Use:"])
	_check(trank_frei != null and not trank_frei.disabled
		and _label_texte(trank_frei.get_parent().get_parent()).count("\n") == 1,
		"bedienbarer Trank: keine Nebenzeile (%s)"
		% _label_texte(trank_frei.get_parent().get_parent()).strip_edges().replace("\n", " | "))
	# Trank ohne Bedarf: gesperrt, bisher ganz ohne Grund.
	patient.hp = patient.max_hp
	patient.statuses.clear()
	szene._refresh()
	await _bilder(2)
	var trank_voll := _knopf_mit(szene._inventory_list, ["Benutzen", "Use:"])
	_check(trank_voll != null and trank_voll.disabled
		and _zeile_zeigt(trank_voll.get_parent().get_parent(), ohne_wirkung % patient.display_name),
		"gesperrter Trank (volle HP): Grund steht als Nebenzeile unter den Aktionen")
	# Feldzauber mit Nutzen, aber ohne Mana: der andere Grund.
	heiler.skills = skills
	patient.hp = 1
	heiler.mp = 0
	szene._refresh()
	await _bilder(2)
	var ohne_mana := _knopf_mit(szene._inventory_list, ["Wirken", "Cast"])
	_check(ohne_mana != null and ohne_mana.disabled
		and _zeile_zeigt(ohne_mana.get_parent(), Loc.pick("Zu wenig MP", "Not enough MP"))
		and not _label_texte(ohne_mana.get_parent()).contains(ohne_wirkung % patient.display_name),
		"Feldzauber ohne Mana: Nebenzeile nennt die MP, nicht „Keine Wirkung“")
	heiler.mp = heiler.max_mp
	szene._refresh()
	await _bilder(2)
	var mit_mana := _knopf_mit(szene._inventory_list, ["Wirken", "Cast"])
	_check(mit_mana != null and not mit_mana.disabled and _label_texte(mit_mana.get_parent()).count("\n") == 1,
		"bedienbarer Feldzauber: keine Nebenzeile")
	szene.queue_free()
	await _bilder(2)
	gs.consumables.clear()
	gs.consumables.merge(traenke_vorher)


## Was ein Knopf der Heldenleiste zeigt — gelesen aus dem Knopf selbst, nicht
## aus dem Helden: "hp"/"mp" als [Wert, Maximum] der Balken (HP zuerst),
## "marken" (Texte der Leiden) und "gefallen".
func _knopf_zustand(knopf: Button, pz: Variant) -> Dictionary:
	var zustand := {"hp": [-1, -1], "mp": [-1, -1], "marken": [], "gefallen": false}
	var balken := knopf.find_children("*", "ProgressBar", true, false)
	if balken.size() == 2:
		zustand["hp"] = [roundi(balken[0].value), roundi(balken[0].max_value)]
		zustand["mp"] = [roundi(balken[1].value), roundi(balken[1].max_value)]
	for reihe in knopf.find_children("*", "HFlowContainer", true, false):
		if (reihe as Control).is_visible_in_tree():
			zustand["marken"].append_array(pz.marken_texte(reihe))
	for label in knopf.find_children("*", "Label", true, false):
		if (label as Label).is_visible_in_tree() and (label as Label).text == pz.gefallen_text():
			zustand["gefallen"] = true
	return zustand


## Die Anzeige im Heldenknopf liegt ganz im Knopf und unter Bild und Name,
## nimmt weder Maus noch Fokus an (der Knopf bleibt der Knopf). Leer = in
## Ordnung, sonst der erste Verstoß.
func _knopf_anzeige_fehler(knopf: Button) -> String:
	var rahmen := knopf.get_global_rect().grow(0.5)
	var stil := knopf.get_theme_stylebox("disabled" if knopf.disabled else "normal")
	var inhalt_unten := knopf.get_global_rect().end.y - stil.get_margin(SIDE_BOTTOM)
	var balken := 0
	for knoten in knopf.find_children("*", "Control", true, false):
		var c := knoten as Control
		if c.mouse_filter != Control.MOUSE_FILTER_IGNORE or c.focus_mode != Control.FOCUS_NONE:
			return "%s nimmt Maus oder Fokus an" % c.get_class()
		if not c.is_visible_in_tree():
			continue
		if not rahmen.encloses(c.get_global_rect()):
			return "%s ragt aus dem Knopf %s" % [c.get_class(), c.get_global_rect()]
		if c is ProgressBar:
			balken += 1
			if c.get_global_rect().position.y < inhalt_unten - 0.5:
				return "Balken liegt auf Bild oder Name"
			if c.size.x < 40.0:
				return "Balken nur %d px breit" % roundi(c.size.x)
	return "" if balken == 2 else "%d statt 2 Balken" % balken


## Belegter Platz mit diesem Trank im Reiter Tränke (erster Treffer; `held`
## >= 0: nur in der Zeile dieses Helden).
func _platz_knopf(szene: Node, id: StringName, held := -1) -> Button:
	var name := ConsumableLibrary.get_def(id).display_name + " ("
	var anfang := "platz:" if held < 0 else "platz:%d:" % held
	for knoten in szene._inventory_list.find_children("*", "Button", true, false):
		var knopf := knoten as Button
		if not knopf.is_queued_for_deletion() and knopf.tooltip_text.begins_with(name) \
				and String(knopf.get_meta(&"trank_knopf", "")).begins_with(anfang):
			return knopf
	return null


## Wählt den Trank (aus dem Inventar irgendeines Helden) und gibt den
## „Benutzen“-Knopf seiner Aktionen zurück.
func _trank_knopf(szene: Node, id: StringName) -> Button:
	var platz := _platz_knopf(szene, id)
	if platz == null:
		return null
	platz.pressed.emit()
	return _knopf_mit(szene._inventory_list, ["Benutzen", "Use:"])


## Texte der Knöpfe unter `wurzel` mit Meta „trank_knopf“, die mit `anfang` beginnt.
func _trank_knoepfe(wurzel: Node, anfang: String) -> Array[Button]:
	var liste: Array[Button] = []
	for knoten in wurzel.find_children("*", "Button", true, false):
		var knopf := knoten as Button
		if not knopf.is_queued_for_deletion() and knopf.is_visible_in_tree() \
				and String(knopf.get_meta(&"trank_knopf", "")).begins_with(anfang):
			liste.append(knopf)
	return liste


## Reiter Tränke: Plätze je Held, Vorrat nur in der Stadt, Umpacken und Geben
## mit der Tastatur (der Fokus bleibt nach jeder Aktion auf einem Knopf).
func _test_traenke_umpacken(gs: Node) -> void:
	print("Inventar: Helden-Inventare, Vorrat und Umpacken:")
	gs.party = TestContent.make_party()
	gs.beute_warteliste.clear()
	gs.inventory.clear()
	gs.current_run = {}
	gs.eigener_run = {}
	gs.ui_return_scene = ""
	var traenke_vorher: Dictionary = gs.consumables.duplicate()
	gs.consumables.clear()
	gs.add_consumable(&"heiltrank", 12)
	gs.add_consumable(&"manatrank", 1)
	var a: Combatant = gs.party[0]
	var b: Combatant = gs.party[1]
	var szene = load("res://scenes/inventory/inventory_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	szene._tab_buttons[&"traenke"].pressed.emit()
	await _bilder(2)
	var fokus_knopf := func() -> Button:
		var besitzer := root.get_viewport().gui_get_focus_owner() as Button
		return besitzer if besitzer != null and not besitzer.is_queued_for_deletion() else null
	var faecher := func() -> int:
		var anzahl := 0
		for knoten in szene._inventory_list.find_children("*", "Panel", true, false):
			if not knoten.is_queued_for_deletion() and (knoten as Control).is_visible_in_tree():
				anzahl += 1
		return anzahl
	_check(szene._vorrat_tafel.visible and _trank_knoepfe(szene._vorrat_list, "vorrat:").size() == 2,
		"in der Stadt steht der Vorrat daneben (2 Sorten)")
	_check(_trank_knoepfe(szene._inventory_list, "platz:").is_empty() and faecher.call() == 40,
		"4 Helden, 40 freie Plätze, kein belegter (%d)" % faecher.call())
	var texte := _label_texte(szene._inventory_list)
	_check(texte.count("0/10") == 4 and texte.contains(Loc.pick("Die Inventare der Helden sind leer.", "The heroes' inventories are empty.")),
		"Zähler 0/10 je Held, sachliche Zeile für leere Inventare")

	# In Inventar legen: mehrmals E auf demselben Knopf.
	var legen: Button = _trank_knoepfe(szene._vorrat_list, "vorrat:heiltrank")[0]
	legen.grab_focus()
	await _bilder(1)
	for i in 3:
		(fokus_knopf.call() as Button).pressed.emit()
		await _bilder(2)
	var nach_drei: Button = fokus_knopf.call()
	_check(a.items == [&"heiltrank", &"heiltrank", &"heiltrank"] and gs.consumable_count(&"heiltrank") == 9
		and nach_drei != null and String(nach_drei.get_meta(&"trank_knopf", "")) == "vorrat:heiltrank",
		"dreimal E: drei Tränke beim Ziel-Helden, der Fokus bleibt auf „In Inventar legen“")
	_check(_trank_knoepfe(szene._inventory_list, "platz:0:").size() == 3 and faecher.call() == 37
		and _label_texte(szene._inventory_list).contains("3/10"), "Plätze und Zähler folgen (3/10)")
	for i in 7:
		var knopf: Button = fokus_knopf.call()
		if knopf != null and String(knopf.get_meta(&"trank_knopf", "")) == "vorrat:heiltrank":
			knopf.pressed.emit()
			await _bilder(2)
	var nach_voll: Button = fokus_knopf.call()
	_check(a.items.size() == 10 and gs.consumable_count(&"heiltrank") == 2 and gs.consumable_count(&"manatrank") == 1,
		"zehn Plätze belegt, der Rest bleibt im Vorrat")
	var gesperrt := true
	for knopf in _trank_knoepfe(szene._vorrat_list, "vorrat:"):
		gesperrt = gesperrt and knopf.disabled
	_check(gesperrt and _label_texte(szene._vorrat_kopf).contains(Loc.pick("Inventar von %s ist voll", "%s's inventory is full") % a.display_name),
		"volles Inventar: „In Inventar legen“ gesperrt, der Grund steht beim Vorrat")
	_check(nach_voll != null and not nach_voll.disabled and szene.is_ancestor_of(nach_voll),
		"der Fokus liegt weiter auf einem bedienbaren Knopf (%s)" % [nach_voll.get_meta(&"trank_knopf", "-") if nach_voll else "weg"])

	# Ziel wechseln (Heldenleiste), Trank von A wählen, an B geben.
	(szene._char_bar.get_child(1) as Button).pressed.emit()
	await _bilder(2)
	var platz: Button = _trank_knoepfe(szene._inventory_list, "platz:0:")[0]
	platz.grab_focus()
	platz.pressed.emit()
	await _bilder(2)
	var geben: Button = fokus_knopf.call()
	_check(szene._selected == b and geben != null and String(geben.get_meta(&"trank_knopf", "")) == "aktion:geben"
		and geben.text == Loc.pick("An %s geben", "Give to %s") % b.display_name,
		"Trank gewählt, Ziel gesund: „Benutzen“ gesperrt, der Fokus liegt auf „An … geben“ (%s)" % [geben.text if geben else "-"])
	for i in 2:
		(fokus_knopf.call() as Button).pressed.emit()
		await _bilder(2)
	var nach_geben: Button = fokus_knopf.call()
	_check(a.items.size() == 8 and b.items == [&"heiltrank", &"heiltrank"]
		and nach_geben != null and String(nach_geben.get_meta(&"trank_knopf", "")) == "aktion:geben",
		"zweimal E: zwei Tränke bei B, der Fokus bleibt auf „An … geben“")
	# Zurück in den Vorrat.
	var zurueck: Button = _trank_knoepfe(szene._inventory_list, "aktion:vorrat")[0]
	zurueck.grab_focus()
	zurueck.pressed.emit()
	await _bilder(2)
	var nach_zurueck: Button = fokus_knopf.call()
	_check(a.items.size() == 7 and gs.consumable_count(&"heiltrank") == 3
		and nach_zurueck != null and String(nach_zurueck.get_meta(&"trank_knopf", "")) == "aktion:vorrat",
		"„Zurück in den Vorrat“: ein Trank zurück, Fokus bleibt")

	# Im Dungeon: kein Vorrat, kein Zurücklegen — Geben und Benutzen gehen weiter.
	gs.current_run = {"card": CardFactory.make_starter_card(), "floor": 0}
	szene._refresh()
	await _bilder(2)
	_check(not szene._vorrat_tafel.visible and _trank_knoepfe(szene, "vorrat:").is_empty()
		and _trank_knoepfe(szene, "aktion:vorrat").is_empty()
		and _label_texte(szene._inventory_list).contains(Loc.pick("Vorrat: in der Stadt.", "Stock: in town.")),
		"im Dungeon: Vorrat nicht angezeigt, nur der Vermerk „in der Stadt“")
	var geben_dungeon := _trank_knoepfe(szene._inventory_list, "aktion:geben")
	_check(geben_dungeon.size() == 1 and not geben_dungeon[0].disabled, "im Dungeon: Geben zwischen Helden bleibt")
	if geben_dungeon.size() == 1:
		geben_dungeon[0].pressed.emit()
		await _bilder(2)
	_check(a.items.size() == 6 and b.items.size() == 3 and gs.consumable_count(&"heiltrank") == 3,
		"im Dungeon gegeben, der Vorrat unverändert")
	# Trank von A auf den verwundeten B anwenden (fremdes Inventar, anderes Ziel).
	b.stats.vitality = 400
	b.recompute_derived()
	b.hp = 1
	szene._refresh()
	await _bilder(2)
	var benutzen := _knopf_mit(szene._inventory_list, ["Benutzen", "Use:"])
	_check(benutzen != null and not benutzen.disabled and benutzen.text.ends_with(b.display_name),
		"Trank aus A's Inventar auf B: „Benutzen“ nennt das Ziel (%s)" % [benutzen.text if benutzen else "-"])
	if benutzen != null:
		benutzen.pressed.emit()
		await _bilder(2)
	_check(b.hp > 1 and a.items.size() == 5 and b.items.size() == 3, "B geheilt, der Trank fehlt bei A")
	# Gefallene behalten ihr Inventar; es lässt sich umpacken.
	a.hp = 0
	szene._refresh()
	await _bilder(2)
	var von_gefallen := _trank_knoepfe(szene._inventory_list, "aktion:geben")
	_check(_trank_knoepfe(szene._inventory_list, "platz:0:").size() == 5 and von_gefallen.size() == 1
		and not von_gefallen[0].disabled, "gefallener Held: Plätze bleiben, Geben geht")
	a.hp = a.max_hp
	szene.queue_free()
	await _bilder(2)
	gs.current_run = {}
	gs.consumables.clear()
	gs.consumables.merge(traenke_vorher)


## Heldenleiste: jeder Knopf zeigt den Zustand seines Helden (HP- und
## MP-Balken, Leiden mit Stacks, „gefallen“) — Tränke und Feldzauber wirken auf
## den dort gewählten Helden. Die Anzeige stimmt sofort nach dem Wirken; die
## Knöpfe bleiben Knöpfe mit demselben Text, Fokus und Auswahl ändern sich
## dadurch nicht; Gast-Helden stehen nicht in der Leiste.
func _test_heldenleiste_zustand(gs: Node) -> void:
	print("Inventar: Heldenleiste zeigt HP, MP, Leiden und Gefallene:")
	var pz = load("res://scripts/ui/party_zustand.gd")  # untypisiert: hängt an Autoloads
	gs.party = TestContent.make_party()
	gs.beute_warteliste.clear()
	gs.inventory.clear()
	gs.current_run = {}
	gs.ui_return_scene = ""
	var traenke_vorher: Dictionary = gs.consumables.duplicate()
	gs.consumables.clear()
	# Verwundet und vergiftet (viele HP: kein Trank heilt ihn voll), gefallen
	# (ihr Brand zählt erst wieder, wenn sie steht), gesund, Gast.
	var wund: Combatant = gs.party[0]
	wund.stats.vitality = 400
	wund.recompute_derived()
	wund.hp = roundi(wund.max_hp * 0.25)
	wund.mp = 1
	wund.add_status(Enums.Status.POISON_DOT, -1, 3)
	wund.add_status(Enums.Status.BLEED, -1, 2)
	var gefallen: Combatant = gs.party[1]
	gefallen.add_status(Enums.Status.BURN, -1, 5)
	gefallen.hp = 0
	var heiler: Combatant = gs.party[2]
	heiler.level = 30
	heiler.peak_level = 30
	heiler.recompute_derived()
	heiler.hp = heiler.max_hp
	heiler.mp = heiler.max_mp
	var heilung := Skill.new()
	heilung.display_name = "Probeheilung"
	heilung.blocks = [BlockLibrary.get_block(&"src_spell"), BlockLibrary.get_block(&"form_ally"),
		BlockLibrary.get_block(&"elem_holy")] as Array[SkillBlock]
	var skills: Array[Skill] = [heilung]
	heiler.skills = skills
	# Die Tränke trägt der Heiler: Sie wirken auf den in der Leiste gewählten Helden.
	for id in [&"heiltrank", &"gegengift", &"belebungselixier"]:
		heiler.item_einstecken(id)
	var gast: Combatant = gs.party[3]
	gast.set_meta(&"guest_peer", 1)
	gast.hp = 1
	var eigene: Array[Combatant] = [wund, gefallen, heiler]

	var szene = load("res://scenes/inventory/inventory_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	var leiste: Control = szene._char_bar
	var knoepfe_ok := leiste.get_child_count() == eigene.size()
	for i in eigene.size():
		var knopf: Button = leiste.get_child(i) as Button if i < leiste.get_child_count() else null
		knoepfe_ok = knoepfe_ok and knopf != null \
			and knopf.text == "%s (Lv. %d)" % [eigene[i].display_name, eigene[i].level]
	_check(knoepfe_ok, "ein Knopf je eigenem Helden, Text „Name (Lv. N)“ wie bisher, kein Gast")
	if not knoepfe_ok:
		szene.queue_free()
		await _bilder(2)
		gast.remove_meta(&"guest_peer")
		gs.consumables.clear()
		gs.consumables.merge(traenke_vorher)
		return
	for i in eigene.size():
		var held := eigene[i]
		var z := _knopf_zustand(leiste.get_child(i), pz)
		_check(z["hp"] == [held.hp, held.max_hp] and z["mp"] == [held.mp, held.max_mp],
			"%s: Balken zeigen %d/%d HP und %d/%d MP (%s, %s)" % [held.display_name, held.hp, held.max_hp,
			held.mp, held.max_mp, z["hp"], z["mp"]])
		var fehler := _knopf_anzeige_fehler(leiste.get_child(i))
		_check(fehler.is_empty(), "%s: Anzeige im Knopf, unter Bild und Name, ohne Maus und Fokus (%s)"
			% [held.display_name, fehler])
		_check((leiste.get_child(i) as Button).tooltip_text == pz.zeile(held),
			"%s: Tooltip nennt die Zahlen (%s)" % [held.display_name, (leiste.get_child(i) as Button).tooltip_text])
	var z_wund := _knopf_zustand(leiste.get_child(0), pz)
	_check(z_wund["marken"] == ["Gi ×3", "Bl ×2"] and not z_wund["gefallen"],
		"Leiden mit Kürzel und Stacks (%s)" % [z_wund["marken"]])
	var z_gefallen := _knopf_zustand(leiste.get_child(1), pz)
	_check(z_gefallen["gefallen"] and z_gefallen["marken"].is_empty(),
		"Gefallene ist gekennzeichnet, ihre Leiden ruhen (%s)" % [z_gefallen["marken"]])
	var z_gesund := _knopf_zustand(leiste.get_child(2), pz)
	_check(not z_gesund["gefallen"] and z_gesund["marken"].is_empty(), "gesunder Held: weder Marke noch „gefallen“")
	# Namen der Leiden und „gefallen“ folgen der Sprache.
	gs.language = "en"
	szene._refresh()
	await _bilder(2)
	_check(_knopf_zustand(leiste.get_child(0), pz)["marken"] == ["Po ×3", "Bl ×2"]
		and _knopf_zustand(leiste.get_child(1), pz)["gefallen"], "englisch: „Po ×3“, „fallen“")
	gs.language = "de"
	szene._refresh()
	await _bilder(2)

	# Auswahl wie ohne Anzeige: Drücken wählt den Helden, nur sein Knopf ist der aktive.
	for i in [2, 0]:
		(leiste.get_child(i) as Button).pressed.emit()
		await _bilder(2)
		var aktive: Array[int] = []
		for k in leiste.get_child_count():
			if (leiste.get_child(k) as Button).disabled:
				aktive.append(k)
		_check(szene._selected == eigene[i] and aktive == [i] and leiste.get_child_count() == eigene.size(),
			"Held %d gedrückt: gewählt, sein Knopf ist der aktive %s" % [i + 1, aktive])
	# Fokus wie ohne Anzeige: liegt er auf einem Heldenknopf, bleibt er beim
	# Neuaufbau der Leiste an derselben Stelle.
	(leiste.get_child(2) as Button).grab_focus()
	await _bilder(1)
	szene._refresh()
	await _bilder(2)
	var fokus := root.get_viewport().gui_get_focus_owner()
	_check(leiste.get_child_count() == eigene.size() and fokus != null and fokus == leiste.get_child(2),
		"Fokus auf dem dritten Helden bleibt nach dem Neuaufbau dort")
	# Tastatur: Der fokussierte Heldenknopf zeigt seine Zahlen als Tafel —
	# derselbe Text wie der Maus-Tooltip.
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	ui_theme._tastatur = true
	(leiste.get_child(1) as Button).grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(_tafel_text(ui_theme).replace("\n", " ") == String(pz.zeile(eigene[1])).replace("\n", " "),
		"Heldenknopf im Tastaturfokus: Tafel nennt die Zahlen (%s)" % _tafel_text(ui_theme).replace("\n", " "))
	# Die Tafel steht unter der Leiste, nicht über den Nachbarn, zu denen A/D führt.
	var tafel_feld := Rect2()
	if is_instance_valid(ui_theme._tafel):
		tafel_feld = ((ui_theme._tafel as Node).get_child(0) as Control).get_global_rect()
	var verdeckt: Array[String] = []
	for knopf in leiste.get_children():
		if tafel_feld.intersects((knopf as Control).get_global_rect()):
			verdeckt.append((knopf as Button).text)
	_check(tafel_feld.has_area() and verdeckt.is_empty(), "die Tafel verdeckt keinen Heldenknopf %s" % str(verdeckt))
	ui_theme._tastatur = false
	(leiste.get_child(2) as Button).grab_focus()
	_check(_tafel_text(ui_theme) == "~", "Fokus weiter: Tafel weg")

	# Trank und Feldzauber auf den gewählten Helden: der Knopf zeigt sofort den neuen Stand.
	szene._tab_buttons[&"traenke"].pressed.emit()
	await _bilder(2)
	var hp_vorher := wund.hp
	var trank := _trank_knopf(szene, &"heiltrank")
	_check(trank != null and not trank.disabled, "Heiltrank für den Verwundeten bedienbar")
	if trank != null:
		trank.pressed.emit()
		await _bilder(2)
	_check(wund.hp > hp_vorher and _knopf_zustand(leiste.get_child(0), pz)["hp"] == [wund.hp, wund.max_hp],
		"nach dem Heiltrank zeigt der HP-Balken %d/%d" % [wund.hp, wund.max_hp])
	trank = _trank_knopf(szene, &"gegengift")
	if trank != null:
		trank.pressed.emit()
		await _bilder(2)
	_check(not wund.has_status(Enums.Status.POISON_DOT)
		and _knopf_zustand(leiste.get_child(0), pz)["marken"] == ["Bl ×2"],
		"nach dem Gegengift bleibt nur die Blutung (%s)" % [_knopf_zustand(leiste.get_child(0), pz)["marken"]])
	hp_vorher = wund.hp
	var wirken := _knopf_mit(szene._inventory_list, ["Wirken", "Cast"])
	_check(wirken != null and not wirken.disabled, "Feldzauber „Wirken“ bedienbar")
	if wirken != null:
		wirken.pressed.emit()
		await _bilder(2)
	_check(wund.hp > hp_vorher and heiler.mp < heiler.max_mp
		and _knopf_zustand(leiste.get_child(0), pz)["hp"] == [wund.hp, wund.max_hp]
		and _knopf_zustand(leiste.get_child(2), pz)["mp"] == [heiler.mp, heiler.max_mp],
		"nach dem Feldzauber: HP-Balken des Ziels %d/%d, MP-Balken des Wirkenden %d/%d"
		% [wund.hp, wund.max_hp, heiler.mp, heiler.max_mp])
	_check(szene._selected == wund and szene._tab == &"traenke", "Auswahl und Reiter unverändert")
	# Belebung: „gefallen“ verschwindet, der Brand der Heldin zählt wieder.
	(leiste.get_child(1) as Button).pressed.emit()
	await _bilder(2)
	trank = _trank_knopf(szene, &"belebungselixier")
	_check(szene._selected == gefallen and trank != null and not trank.disabled, "Belebungselixier für die Gefallene bedienbar")
	if trank != null:
		trank.pressed.emit()
		await _bilder(2)
	z_gefallen = _knopf_zustand(leiste.get_child(1), pz)
	_check(gefallen.is_alive() and not z_gefallen["gefallen"] and z_gefallen["marken"] == ["Br ×5"]
		and z_gefallen["hp"] == [gefallen.hp, gefallen.max_hp],
		"nach der Belebung: nicht mehr „gefallen“, %d/%d HP, Brand sichtbar (%s)"
		% [gefallen.hp, gefallen.max_hp, z_gefallen["marken"]])
	szene.queue_free()
	await _bilder(2)
	gast.remove_meta(&"guest_peer")
	gs.consumables.clear()
	gs.consumables.merge(traenke_vorher)


## Händler: dreimal E auf „Kaufen“ kauft dreimal — der Fokus bleibt nach dem
## Neuaufbau der Liste auf dem Kauf-Knopf (vorher sprang er auf einen Reiter).
func _test_fokus_nach_kauf(gs: Node) -> void:
	print("Händler: Fokus bleibt nach dem Kauf:")
	gs.party = TestContent.make_party()
	var gold_vorher: int = gs.gold
	gs.gold = 100000
	var shop: Node = load("res://scenes/hub/shop_scene.tscn").instantiate()
	root.add_child(shop)
	await _bilder(3)
	var kaufen: Button = null
	for b in shop.find_children("*", "Button", true, false):
		var knopf := b as Button
		if knopf.is_visible_in_tree() and not knopf.disabled \
				and knopf.text.begins_with(Loc.pick("Kaufen (", "Buy (")):
			kaufen = knopf
			break
	_check(kaufen != null, "Kauf-Knopf gefunden")
	if kaufen != null:
		var text := kaufen.text
		kaufen.grab_focus()
		await _bilder(1)
		var gold_start: int = gs.gold
		for i in 3:
			var fokus := shop.get_viewport().gui_get_focus_owner() as Button
			if fokus == null:
				break
			fokus.pressed.emit()
			await _bilder(2)
		var jetzt := shop.get_viewport().gui_get_focus_owner() as Button
		_check(jetzt != null and jetzt.text == text, "Fokus wieder auf „%s“ (%s)" % [text, jetzt.text if jetzt else "-"])
		_check(gold_start - gs.gold > 0 and (gold_start - gs.gold) % 3 == 0,
			"dreimal E = dreimal gekauft (%d Gold)" % (gold_start - gs.gold))
	shop.queue_free()
	await _bilder(2)
	gs.gold = gold_vorher


## Prüfung 2026-11-09: Tränke ohne Bedarf; Schmiede-Regler per Tastatur.
func _test_bedienung_pruefung(gs: Node) -> void:
	print("Tränke ohne Bedarf, Schmiede-Regler per Tastatur:")
	gs.party = TestContent.make_party()
	var held: Combatant = gs.party[0]
	var inv: GDScript = load("res://scripts/ui/inventory_scene.gd")
	var heil := ConsumableLibrary.get_def(&"heiltrank")
	held.hp = held.max_hp
	_check(heil != null and not inv.trank_wirkt(heil, held), "volle HP: Heiltrank wirkt nicht (wird nicht verbraucht)")
	held.hp = held.max_hp - 1
	_check(inv.trank_wirkt(heil, held), "angeschlagen: Heiltrank wirkt")
	var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
	root.add_child(schmiede)
	await _bilder(3)
	var regler: HSlider = null
	for k in schmiede.find_children("*", "HSlider", true, false):
		regler = k
	_check(regler != null, "Level-Regler der Schmiede gefunden")
	if regler != null and regler.max_value > regler.min_value:
		var ziel := int(regler.min_value) + 1
		regler.value = ziel  # wie A/D, Pfeiltaste oder Mausrad (nur value_changed)
		await _bilder(3)
		_check(schmiede._level == ziel, "Regler per Tastatur übernommen (Level %d)" % schmiede._level)
	schmiede.queue_free()
	await _bilder(2)


func _test_kartenlager(gs: Node) -> void:
	print("Kartenlager: Löschen mit Rückfrage, Notiz per Tastatur:")
	var karte_a := CardFactory.make_starter_card()
	var karte_b := CardFactory.make_starter_card()
	var karten: Array[DungeonCard] = [karte_a, karte_b]
	gs.cards = karten
	gs.card_archive.clear()
	gs.current_run = {}
	var szene = load("res://scenes/hub/card_storage.tscn").instantiate()
	root.add_child(szene)
	await _bilder(2)
	# Kacheln links, Angaben und Knöpfe der gewählten Karte rechts.
	var kacheln: Array[Button] = szene._kacheln()
	_check(kacheln.size() == 2 and kacheln[0].has_focus(), "zwei Kacheln, die erste hat den Fokus")
	kacheln[1].grab_focus()
	await _bilder(1)
	_check(szene._gewaehlt == karte_b, "Fokus auf einer Kachel zeigt diese Karte")
	kacheln[1].pressed.emit()
	await _bilder(1)
	var am_fokus := root.gui_get_focus_owner() as Button
	_check(am_fokus != null and am_fokus.text == Loc.pick("Betreten", "Enter"), "E auf der Kachel springt auf „Betreten“")
	var loeschen := _knopf_mit(szene._detail, ["Löschen", "Delete"])
	_check(loeschen != null, "Löschen-Knopf da")
	if loeschen != null:
		loeschen.pressed.emit()
		_check(gs.cards.size() == 2 and loeschen.text == Loc.pick("Wirklich löschen?", "Really delete?"),
			"erster Klick fragt nur nach")
		loeschen.pressed.emit()
		await _bilder(2)
		_check(gs.cards.size() == 1, "zweiter Klick löscht")
	# Notiz-Fenster: Fokus gesperrt, Strg+Enter speichert.
	var karte: DungeonCard = gs.cards[0]
	szene._notiz_bearbeiten(karte)
	await _bilder(2)
	var feld: TextEdit = szene.find_children("*", "TextEdit", true, false)[0]
	var zeilen_knopf := _knopf_mit(szene._detail, ["Betreten", "Enter"])
	_check(zeilen_knopf != null and zeilen_knopf.focus_mode == Control.FOCUS_NONE, "Fokus im Notiz-Fenster gesperrt")
	feld.text = "Runen-Farm"
	var taste := InputEventKey.new()
	taste.keycode = KEY_ENTER
	taste.ctrl_pressed = true
	taste.pressed = true
	feld.gui_input.emit(taste)
	await _bilder(2)
	_check(karte.notiz == "Runen-Farm", "Strg+Enter speichert die Notiz")
	zeilen_knopf = _knopf_mit(szene._detail, ["Betreten", "Enter"])
	_check(zeilen_knopf != null and zeilen_knopf.focus_mode != Control.FOCUS_NONE, "Sperre nach dem Speichern frei")
	_check(szene.find_children("*", "TextEdit", true, false).is_empty(), "Notiz-Fenster geschlossen")
	szene.queue_free()
	await _bilder(2)


func _test_belohnungs_knoepfe() -> void:
	print("Belohnungskarte: alles auf dem Knopf:")
	var karte := CardFactory.make_starter_card()
	karte.card_rarity = Enums.Rarity.EPIC
	karte.legendary = true
	karte.card_affix_ids = [&"gefaehrlich"]
	var zeilen: Array[String] = load("res://scripts/ui/battle_scene.gd")._belohnung_zeilen(karte)
	var text := "\n".join(zeilen)
	_check(text.contains("[%s]" % LootGenerator.rarity_name(Enums.Rarity.EPIC)), "Seltenheit im Kopf")
	_check(text.contains("[LEGACY]") and text.contains("Lv %d" % CardFactory.legacy_boss_level(karte)), "Legacy und Boss-Lv")
	_check(text.contains(CardFactory.card_affix_desc(&"gefaehrlich")), "Affix mit Wirkung")
	var battle_skript = load("res://scripts/ui/battle_scene.gd")
	_check(battle_skript.lager_text(12, 25).ends_with("12/25"), "Kartenlager: nur die Zahl")
	_check(battle_skript.lager_text(25, 25) == Loc.pick("Kartenlager: 25/25 (voll)", "Map storage: 25/25 (full)"),
		"volles Lager sachlich vermerkt, ohne Warnung")
	# Zurück-Knopf im Inventar nennt das echte Ziel (Taschen-voll-Fenster in der Stadt).
	var inventar_skript = load("res://scripts/ui/inventory_scene.gd")
	_check(inventar_skript.ziel_name("res://scenes/hub/shop_scene.tscn") == Loc.pick("Händler", "Merchant")
		and inventar_skript.ziel_name("res://scenes/hub/smith.tscn") == Loc.pick("Schmiede", "Smithy")
		and inventar_skript.ziel_name("res://scenes/dungeon/dungeon_scene.tscn") == "Dungeon"
		and inventar_skript.ziel_name("") == Loc.pick("Stadt", "Town"), "Zurück-Ziel des Inventars (ohne Ziel: die Stadt)")


func _test_ki_knopfliste() -> void:
	print("KI-Brücke: Knopfliste begrenzt, Taschen-Kacheln zusammengefasst:")
	# Kein Autoload mehr: das Skript direkt laden (ohne --ki bleibt es still).
	var ki_skript: Script = load("res://autoload/ki_bruecke.gd")
	_check(ki_skript != null, "KI-Brücken-Skript ladbar")
	if ki_skript == null:
		return
	var ki: Node = ki_skript.new()
	root.add_child(ki)
	_check(not ki.aktiv, "ohne --ki bleibt die Brücke aus")
	var test := Control.new()
	root.add_child(test)
	for i in 80:
		var kachel := Control.new()
		kachel.set_meta(&"ki_text", "Tasche %d" % i)
		kachel.set_meta(&"ki_klick", func() -> void: pass)
		kachel.set_meta(&"ki_gruppe", "tasche")
		test.add_child(kachel)
	for i in 200:
		var knopf := Button.new()
		knopf.text = "Knopf %d" % i
		test.add_child(knopf)
	await _bilder(1)
	var liste: Array = ki._knoepfe_listen(null)
	var nummeriert := 0
	var taschen := 0
	var hinweise: Array[String] = []
	for eintrag in liste:
		if int(eintrag["nr"]) > 0:
			nummeriert += 1
			if String(eintrag["text"]).begins_with("Tasche"):
				taschen += 1
		else:
			hinweise.append(String(eintrag["text"]))
	_check(nummeriert == ki.KNOEPFE_MAX, "höchstens %d nummerierte Knöpfe" % ki.KNOEPFE_MAX)
	_check(taschen == ki.GRUPPE_MAX, "höchstens %d Taschen-Kacheln einzeln" % ki.GRUPPE_MAX)
	var ok_nummern := true
	for i in nummeriert:
		ok_nummern = ok_nummern and int(liste[i]["nr"]) == i + 1
	_check(ok_nummern, "Nummern bleiben durchgehend")
	_check(hinweise.size() == 2 and hinweise[0].begins_with("+20 ") and hinweise[1].begins_with("+%d " % (280 - 20 - ki.KNOEPFE_MAX)),
		"Rest als „+N weitere“ am Ende")
	test.queue_free()
	ki.queue_free()
	await _bilder(1)


## Release ohne KI (Lutz): kein Autoload, Skript im Export ausgeschlossen,
## eingehängt nur im Editor-Build mit Startschalter --ki.
func _test_ki_nur_quelltext(gs: Node) -> void:
	print("KI-Brücke: nur aus dem Quelltext mit --ki:")
	_check(not ProjectSettings.has_setting("autoload/KiBruecke"), "KiBruecke ist kein Autoload")
	_check(root.get_node_or_null(^"KiBruecke") == null, "ohne --ki kein /root/KiBruecke")
	var gs_skript: Script = gs.get_script()
	_check(gs_skript.ki_bruecke_gewuenscht(PackedStringArray(["--ki"]), true), "Editor-Build + --ki: Brücke an")
	_check(not gs_skript.ki_bruecke_gewuenscht(PackedStringArray(["--ki"]), false), "Release-Build + --ki: Brücke aus")
	_check(not gs_skript.ki_bruecke_gewuenscht(PackedStringArray(["--ki-echtzeit"]), true), "nur --ki zählt als Schalter")
	_check(not gs_skript.ki_bruecke_gewuenscht(PackedStringArray(), true), "ohne Schalter: Brücke aus")
	var presets := ConfigFile.new()
	_check(presets.load("res://export_presets.cfg") == OK, "Export-Presets lesbar")
	var filter := String(presets.get_value("preset.0", "exclude_filter", ""))
	_check("autoload/ki_bruecke.gd" in filter and "scripts/dev/*" in filter,
		"Export schließt KI-Brücke und Dev-Werkzeuge aus")
	# Der Schaukasten liegt außerhalb von scripts/dev: Der Ordner-Eintrag
	# erfasst ihn nicht, er braucht eigene Einträge für Skript und Szene.
	_check("scripts/stil3d/stil_showcase.gd*" in filter and "scenes/stil3d/stil_showcase.tscn" in filter,
		"Export schließt den Stil-Schaukasten aus")
