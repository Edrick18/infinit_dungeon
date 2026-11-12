extends SceneTree
## Headless-Selbsttest Ausrüstungsfenster (Spieltest v0.2.0):
##  • FigurenVorschau dreht sich nicht mehr von selbst (Grundpose
##    PortraitStudio.DREHUNG_GRAD), sondern per Maus-Ziehen links/rechts und
##    mit gehaltenem Komma/Punkt — nicht, solange ein Textfeld den Fokus hat.
##  • Inventar: Heldenleiste oben, darunter die Reiter — Ausrüstung und Werte
##    in der Tafel des gewählten Helden (mit seinem Namen), Tränke und
##    Materialien in der Tafel „Gruppe“. Mit 4 Helden mit langen Namen
##    (deutsch und englisch, 1280×720) liegt alles im Bild; W/S wechselt
##    zwischen Heldenleiste und Reitern. Die Heldenknöpfe zeigen den Zustand
##    (HP-/MP-Balken, Leiden, „gefallen“): auch mit drei Leiden je Held
##    bleibt die Leiste eine Zeile und die Ausrüstungsseite behält ihren Platz.
##    Reiter Tränke: 4 volle Helden-Inventare (40 Plätze) und der Vorrat mit
##    allen Sorten liegen nebeneinander im Bild; im Dungeon fehlt der Vorrat.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/ausruestung_ansicht_selftest.gd
##
## Szenen und UI-Skripte hängen an Autoloads: erst nach dem ersten Bild per
## load() laden. Speichern ist gesperrt (Wegwerf-Slot 99), alles im Speicher.

const NAMEN := ["Wilhelmina-Kunigunde Abc", "Maximilian von Eschenba", "Bartholomäus Grünwaldt",
	"Konstantinopel-Reisende"]

var failures := 0


func _initialize() -> void:
	await process_frame
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs == null:
		_ende()
		return
	gs.slot_gesperrt = true
	SaveManager.active_slot = 99
	root.size = Vector2i(1280, 720)
	for hinweis in ["dungeon", "kampf", "menu", "werkstatt", "inventar", "schmiede", "haendler", "taverne"]:
		gs.first_time(hinweis)
	var waechter := FehlerWaechter.anmelden()
	await _test_vorschau()
	_party(gs)
	for sprache in ["de", "en"]:
		await _test_inventar(gs, sprache)
	gs.language = "de"
	failures += waechter.fehler_melden()
	_ende()


func _ende() -> void:
	if failures == 0:
		print("SELFTEST OK — Ausrüstungsfenster und Figuren-Vorschau")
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


func _taste(code: Key, gedrueckt: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = gedrueckt
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _test_vorschau() -> void:
	print("Figuren-Vorschau: ruhig, Drehen nur auf Wunsch:")
	var vorschau := FigurenVorschau.new(Vector2i(150, 170))
	root.add_child(vorschau)
	vorschau.zeige(FigurenBau.starter_held(SpriteLib.HERO_PORTRAITS[0], HeroLibrary.STARTER_LOADOUTS.keys()[0]))
	await _bilder(20)
	_check(is_equal_approx(vorschau.drehung_grad(), PortraitStudio.DREHUNG_GRAD),
		"keine Selbstdrehung: steht nach 20 Bildern in der Grundpose (%.1f°)" % vorschau.drehung_grad())
	_check(vorschau.mouse_filter == Control.MOUSE_FILTER_STOP and not vorschau.tooltip_text.is_empty(),
		"nimmt die Maus an und erklärt sich im Tooltip")

	# Maus: drücken, 40 px nach rechts ziehen, loslassen; danach dreht Bewegung nicht mehr.
	var druck := InputEventMouseButton.new()
	druck.button_index = MOUSE_BUTTON_LEFT
	druck.pressed = true
	vorschau._gui_input(druck)
	var zug := InputEventMouseMotion.new()
	zug.relative = Vector2(40, 0)
	vorschau._gui_input(zug)
	var nach_rechts := vorschau.drehung_grad()
	_check(nach_rechts > PortraitStudio.DREHUNG_GRAD + 10.0, "Ziehen nach rechts dreht (%.1f°)" % nach_rechts)
	zug.relative = Vector2(-80, 0)
	vorschau._gui_input(zug)
	_check(vorschau.drehung_grad() < nach_rechts - 20.0, "Ziehen nach links dreht zurück (%.1f°)" % vorschau.drehung_grad())
	druck.pressed = false
	vorschau._gui_input(druck)
	var losgelassen := vorschau.drehung_grad()
	vorschau._gui_input(zug)
	_check(is_equal_approx(vorschau.drehung_grad(), losgelassen), "ohne gedrückte Taste dreht Mausbewegung nicht")

	# Tastatur: Punkt halten dreht nach rechts, Komma nach links.
	var vorher := vorschau.drehung_grad()
	_taste(FigurenVorschau.TASTE_RECHTS, true)
	await _bilder(10)
	_taste(FigurenVorschau.TASTE_RECHTS, false)
	var mit_punkt := vorschau.drehung_grad()
	_check(mit_punkt > vorher + 1.0, "Punkt gehalten dreht (%.1f° » %.1f°)" % [vorher, mit_punkt])
	_taste(FigurenVorschau.TASTE_LINKS, true)
	await _bilder(10)
	_taste(FigurenVorschau.TASTE_LINKS, false)
	_check(vorschau.drehung_grad() < mit_punkt - 1.0, "Komma gehalten dreht zurück (%.1f°)" % vorschau.drehung_grad())
	await _bilder(5)
	var still := vorschau.drehung_grad()
	await _bilder(5)
	_check(is_equal_approx(vorschau.drehung_grad(), still), "losgelassen bleibt die Figur stehen")

	# Textfeld mit Fokus (Heldenname): Komma tippt, dreht aber nicht.
	var feld := LineEdit.new()
	root.add_child(feld)
	feld.grab_focus()
	await _bilder(1)
	_taste(FigurenVorschau.TASTE_LINKS, true)
	await _bilder(10)
	_taste(FigurenVorschau.TASTE_LINKS, false)
	_check(is_equal_approx(vorschau.drehung_grad(), still), "im Textfeld dreht Komma nicht")
	feld.queue_free()
	vorschau.queue_free()
	await _bilder(2)


## 4 Helden mit langen Namen, alle Tränke, ein paar Materialien. Für die
## Heldenleiste der breiteste Zustand: alle drei Leiden mit zweistelligen
## Stacks, dazu eine Gefallene und ein Gesunder.
func _party(gs: Node) -> void:
	gs.party.clear()
	gs.reserve.clear()
	var kits: Array = HeroLibrary.STARTER_LOADOUTS.keys()
	for i in NAMEN.size():
		gs.recruit(NAMEN[i], kits[i % kits.size()])
	for held: Combatant in gs.party:
		held.level = 60
	for i in [0, 2]:
		for status in Combatant.BLEIBENDE_DOTS:
			gs.party[i].add_status(status, -1, 12 if i == 0 else 99)
	gs.party[0].hp = maxi(1, roundi(gs.party[0].max_hp / 3.0))
	gs.party[1].hp = 0
	var sorten := ConsumableLibrary.all_defs()
	for def in sorten:
		gs.add_consumable(def.id, 99)
	# Volle Inventare, je Held andere Sorten.
	for h in gs.party.size():
		var held: Combatant = gs.party[h]
		held.items.clear()
		for i in Combatant.ITEM_PLAETZE:
			held.item_einstecken(sorten[(h * 3 + i) % sorten.size()].id)


func _test_inventar(gs: Node, sprache: String) -> void:
	gs.language = sprache
	print("Inventar (%s): Heldenleiste, Reiter des Helden, Gruppe:" % sprache)
	var szene = load("res://scenes/inventory/inventory_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(6)
	var bild := root.get_visible_rect().grow(1.0)

	# Zuordnung: Ausrüstung/Werte in der Helden-Tafel, Tränke/Materialien in der Gruppen-Tafel.
	var held_tafel: Control = szene._held_titel.get_parent().get_parent()
	var ausruestung: Button = szene._tab_buttons[&"ausruestung"]
	var werte: Button = szene._tab_buttons[&"werte"]
	var traenke: Button = szene._tab_buttons[&"traenke"]
	var material: Button = szene._tab_buttons[&"material"]
	_check(held_tafel.is_ancestor_of(ausruestung) and held_tafel.is_ancestor_of(werte),
		"Ausrüstung und Werte stehen in der Tafel des Helden")
	_check(not held_tafel.is_ancestor_of(traenke) and not held_tafel.is_ancestor_of(material)
		and traenke.get_parent() == material.get_parent(), "Tränke und Materialien stehen gemeinsam in der Gruppen-Tafel")
	var gruppe_titel := traenke.get_parent().get_child(0) as Label
	_check(gruppe_titel != null and gruppe_titel.text.begins_with(Loc.pick("Gruppe", "Party")),
		"Gruppen-Tafel ist beschriftet (%s)" % (gruppe_titel.text if gruppe_titel else "-"))
	_check(szene._held_titel.text.begins_with(gs.party[0].display_name), "Helden-Tafel trägt den Namen des gewählten Helden")

	# Hierarchie: Heldenleiste über den Reitern, Reiter eingerückt; nichts ragt aus dem Bild.
	var leiste: Rect2 = szene._char_bar.get_global_rect()
	var reiter: Rect2 = held_tafel.get_global_rect().merge(traenke.get_parent().get_parent().get_global_rect())
	_check(leiste.end.y <= reiter.position.y, "Heldenleiste steht über den Reitern")
	_check(reiter.position.x > leiste.position.x + 8.0, "Reiter sind unter der Heldenleiste eingerückt")
	_check(bild.encloses(reiter), "Reiter-Zeile im Bild (%s)" % reiter)
	var raus := _ausserhalb(szene)
	_check(raus.is_empty(), "Heldenleiste, Reiter, Raster und Knöpfe im Bild %s" % [raus.slice(0, 4)])
	# Zustand im Heldenknopf: Balken und Marken liegen im Knopf, die Leiste
	# bleibt eine Zeile, und die Ausrüstungsseite (bei 720 px zählt jede Zeile)
	# passt weiter in ihren Platz.
	var knoepfe: Array = szene._char_bar.get_children()
	var eine_zeile: bool = knoepfe.size() == NAMEN.size()
	var im_knopf := true
	var marken := 0
	for k in knoepfe:
		var knopf := k as Button
		eine_zeile = eine_zeile and is_equal_approx(knopf.position.y, (knoepfe[0] as Control).position.y)
		im_knopf = im_knopf and knopf.find_children("*", "ProgressBar", true, false).size() == 2
		for teil in knopf.find_children("*", "Control", true, false):
			var c := teil as Control
			if c.is_visible_in_tree() and not knopf.get_global_rect().grow(0.5).encloses(c.get_global_rect()):
				im_knopf = false
			if c is PanelContainer and c.is_visible_in_tree():
				marken += 1
	_check(eine_zeile, "4 Helden mit langen Namen und Leiden stehen in einer Zeile (Leiste %s)" % leiste)
	_check(im_knopf and marken == 7, "HP-/MP-Balken und %d Marken (3 + 3 Leiden, „gefallen“) liegen in ihren Knöpfen" % marken)
	var seite: Control = szene._seiten[&"ausruestung"]
	var platz: Rect2 = (seite.get_parent() as Control).get_global_rect()
	_check(platz.grow(1.0).encloses(seite.get_global_rect()) and bild.encloses(platz),
		"Ausrüstungsseite passt in ihren Platz unter den Reitern (%s in %s)" % [seite.get_global_rect(), platz])

	# Heldenwechsel: der Name der Tafel folgt.
	var zweiter: Button = szene._char_bar.get_child(1)
	zweiter.pressed.emit()
	await _bilder(3)
	_check(szene._held_titel.text.begins_with(gs.party[1].display_name), "nach dem Wechsel trägt die Tafel den neuen Namen")

	# WASD: S von einem Helden-Knopf landet auf einem Reiter, W von dort wieder in der Heldenleiste.
	var start: Button = szene._char_bar.get_child(0)
	start.grab_focus()
	await _bilder(1)
	var unten := start.find_valid_focus_neighbor(SIDE_BOTTOM)
	_check(unten != null and szene._tab_buttons.values().has(unten),
		"S von der Heldenleiste » Reiter (%s)" % [(unten as Button).text if unten is Button else unten])
	if unten != null:
		var oben := unten.find_valid_focus_neighbor(SIDE_TOP)
		_check(oben != null and szene._char_bar.is_ancestor_of(oben), "W vom Reiter » Heldenleiste")
	# Vom Inhalt (Filter-Knopf mitten im Bild) mit W auf einen Reiter, nicht über ihn hinweg.
	var filter: Button = szene._filter_knoepfe[Enums.EquipSlot.HELMET]
	var ueber := filter.find_valid_focus_neighbor(SIDE_TOP)
	_check(ueber != null and szene._tab_buttons.values().has(ueber),
		"W vom Inhalt » Reiter (%s)" % [(ueber as Button).text if ueber is Button else ueber])

	# Reiter Tränke in der Stadt: die 40 Plätze der Helden und der Vorrat.
	gs.current_run = {}
	traenke.pressed.emit()
	await _bilder(4)
	raus = _ausserhalb(szene)
	_check(raus.is_empty(), "Reiter Tränke (Stadt): alles im Bild oder in einer Liste %s" % [raus.slice(0, 4)])
	var links: ScrollContainer = _scroll_vorfahr(szene._inventory_list)
	var vorrat: Rect2 = szene._vorrat_tafel.get_global_rect()
	var plaetze := _plaetze(szene)
	var schnitt := _plaetze_fehler(plaetze, links)
	_check(plaetze.size() == NAMEN.size() * Combatant.ITEM_PLAETZE and schnitt.is_empty(),
		"%d belegte Plätze, jeder ganz in der linken Tafel, keiner überlappt %s" % [plaetze.size(), schnitt])
	_check(szene._vorrat_tafel.visible and bild.encloses(vorrat) and vorrat.position.x >= links.get_global_rect().end.x
		and szene._vorrat_list.get_child_count() == ConsumableLibrary.all_defs().size(),
		"der Vorrat steht rechts daneben im Bild, alle Sorten in seiner Liste (%s)" % vorrat)
	_check(szene._inventory_list.size.x <= links.size.x + 0.5 and szene._vorrat_list.size.x <= _scroll_vorfahr(szene._vorrat_list).size.x + 0.5,
		"keine der beiden Listen ist breiter als ihr Platz")
	# Ein gewählter Trank: seine Aktionen (drei Knöpfe mit langem Heldennamen) passen in die Tafel.
	(plaetze[0] as Button).pressed.emit()
	await _bilder(3)
	var aktionen: Array[Button] = []
	for knoten in szene._inventory_list.find_children("*", "Button", true, false):
		if (knoten as Button).is_visible_in_tree() and String(knoten.get_meta(&"trank_knopf", "")).begins_with("aktion:"):
			aktionen.append(knoten)
	var aktionen_ok := aktionen.size() == 3
	for knopf in aktionen:
		var r := knopf.get_global_rect()
		aktionen_ok = aktionen_ok and r.position.x >= links.get_global_rect().position.x - 0.5 \
			and r.end.x <= links.get_global_rect().end.x + 0.5
	_check(aktionen_ok and szene._inventory_list.size.x <= links.size.x + 0.5,
		"Benutzen, Geben und Zurück in den Vorrat passen nebeneinander in die Tafel (%d Knöpfe)" % aktionen.size())
	# Im Dungeon: kein Vorrat, die Inventare nutzen die ganze Breite.
	gs.current_run = {"card": CardFactory.make_starter_card(), "floor": 0}
	szene._refresh()
	await _bilder(4)
	raus = _ausserhalb(szene)
	plaetze = _plaetze(szene)
	schnitt = _plaetze_fehler(plaetze, links)
	_check(raus.is_empty() and not szene._vorrat_tafel.visible and plaetze.size() == NAMEN.size() * Combatant.ITEM_PLAETZE
		and schnitt.is_empty(), "Reiter Tränke (Dungeon): ohne Vorrat, alle Plätze im Bild %s %s" % [raus.slice(0, 4), schnitt])
	gs.current_run = {}
	szene.queue_free()
	await _bilder(2)


## Belegte Plätze (Knöpfe) der Helden-Inventare im Reiter Tränke.
func _plaetze(szene: Node) -> Array:
	var liste: Array = []
	for knoten in szene._inventory_list.find_children("*", "Button", true, false):
		if (knoten as Button).is_visible_in_tree() and String(knoten.get_meta(&"trank_knopf", "")).begins_with("platz:"):
			liste.append(knoten)
	return liste


## Plätze, die seitlich aus ihrer Liste ragen, zu klein sind oder einen
## anderen überlappen (leer = in Ordnung).
func _plaetze_fehler(plaetze: Array, liste: ScrollContainer) -> Array[String]:
	var fehler: Array[String] = []
	var rahmen := liste.get_global_rect()
	for i in plaetze.size():
		var r: Rect2 = (plaetze[i] as Control).get_global_rect()
		if r.position.x < rahmen.position.x - 0.5 or r.end.x > rahmen.end.x + 0.5 or r.size.x < 40.0 or r.size.y < 40.0:
			fehler.append("Platz %d %s" % [i, r])
		for k in range(i + 1, plaetze.size()):
			if r.grow(-0.5).intersects((plaetze[k] as Control).get_global_rect()):
				fehler.append("Platz %d überlappt %d" % [i, k])
	return fehler


## Bedienbare Elemente und Texte außerhalb des Bildes (Elemente in einer
## Scroll-Liste zählen, wenn die Liste selbst im Bild liegt).
func _ausserhalb(wurzel: Node) -> Array[String]:
	var bild := root.get_visible_rect().grow(1.0)
	var fehler: Array[String] = []
	for knoten in wurzel.find_children("*", "Control", true, false):
		var c := knoten as Control
		if not (c is BaseButton or c is Label) or not c.is_visible_in_tree():
			continue
		if c.size.x < 2.0 or c.size.y < 2.0:
			continue
		var scroll := _scroll_vorfahr(c)
		var r := scroll.get_global_rect() if scroll != null else c.get_global_rect()
		if not bild.encloses(r):
			var text := ""
			if c is Button:
				text = (c as Button).text
			elif c is Label:
				text = (c as Label).text
			fehler.append("%s '%s' %s" % [c.get_class(), text.left(30), r])
	return fehler


func _scroll_vorfahr(c: Node) -> ScrollContainer:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null
