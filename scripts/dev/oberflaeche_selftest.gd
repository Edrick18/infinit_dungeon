extends SceneTree
## Headless-Selbsttest für geteilte Oberflächen-Bausteine: Minimap zeichnet
## nur bei Änderung neu (TECH-5), Skill-Knopf und Punkte-Knopf kommen für
## Host und Co-op-Gast aus KampfUi (TECH-7), Ergebnis-/Abschlussfenster aus
## der Bildschirm-Vorlage (UI-Layout-Pass). Grafik-Paket 5: Holz-/Messing-
## Theme aus EINER Farbquelle (Stil3D.PAL), eigene Fokus-Rolle, nahtlose
## 9-Slice-Texturen, neue Icons (Tränke, Materialien, Biome, Körper-Quelle),
## gedrosselte Menü-Kulisse mit Filmic. Party-Zustand außerhalb des Kampfs
## (PartyZustand): Textzeile, bleibende Leiden, Marken, MP-Balken.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/oberflaeche_selftest.gd
##
## Minimap, KampfUi, Bildschirm und UiTheme hängen (über andere Skripte) an
## Autoloads: Sie werden erst nach dem ersten Bild per load() geladen, sonst
## kompiliert dieser Test im -s-Modus nicht. Speichern ist gesperrt.

var failures := 0


## Ersatz für die Dungeon-Szene: genau die Felder, die die Minimap liest.
class FakeDungeon:
	extends Node2D
	var map: DungeonMap
	var player_pos := Vector2.ZERO
	var _explored_cells: Dictionary = {}
	var _visible_cells: Dictionary = {}
	var _chests: Array = []
	var _events: Array = []
	var _enemies: Array = []
	var _tresor: Dictionary = {}
	var _boss_alive := false

	func _pos_to_cell(pos: Vector2) -> Vector2i:
		return Vector2i(floori(pos.x / DungeonMap.TILE_SIZE), floori(pos.y / DungeonMap.TILE_SIZE))


func _initialize() -> void:
	await process_frame
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs == null:
		_ende()
		return
	# Nie den echten Spielstand schreiben: Speichern sperren, Wegwerf-Slot.
	gs.slot_gesperrt = true
	SaveManager.active_slot = 98
	var waechter := FehlerWaechter.anmelden()
	await _test_minimap()
	await _test_dungeon_szene(gs)
	await _test_kampf_knoepfe()
	await _test_fenster()
	_test_holz_theme()
	_test_ruhiger_grund()
	_test_icons()
	await _test_icon_pass()
	_test_kulisse()
	await _test_reste_paket5()
	await _test_party_zustand()
	await _test_fokus_tafel()
	await _test_ui_groesse()
	await _test_liste_kommt_zur_ruhe()
	await _test_fensterbewegung()
	failures += waechter.fehler_melden()
	_ende()


func _ende() -> void:
	if failures == 0:
		print("SELFTEST OK — alle Oberflächen-Tests bestanden")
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


## Ein Bild wie in der Dungeon-Szene: aktualisieren() und warten.
func _bild(minimap: Control) -> void:
	minimap.aktualisieren()
	await process_frame


func _test_minimap() -> void:
	print("Minimap: Boden und Marker nur bei Änderung neu gezeichnet:")
	var card := DungeonCard.new()
	card.seed = 4242
	card.tier = 20
	var dungeon := FakeDungeon.new()
	dungeon.map = DungeonGenerator.generate(card)
	root.add_child(dungeon)
	var boden: Array[Vector2i] = []
	for y in dungeon.map.height:
		for x in dungeon.map.width:
			if dungeon.map.is_floor(Vector2i(x, y)):
				boden.append(Vector2i(x, y))
	for i in 40:
		dungeon._explored_cells[boden[i]] = true
		dungeon._visible_cells[boden[i]] = true
	dungeon.player_pos = DungeonMap.cell_center_px(boden[0])
	dungeon._enemies = [{"pos": DungeonMap.cell_center_px(boden[5])},
		{"pos": DungeonMap.cell_center_px(boden[200])}]

	var minimap_skript = load("res://scripts/ui/minimap.gd")
	var minimap = minimap_skript.new()
	minimap.dungeon = dungeon
	minimap.size = minimap_skript.masse(dungeon.map)["groesse"]
	root.add_child(minimap)
	await _bild(minimap)
	await _bild(minimap)
	_check(minimap.boden_gezeichnet == 1 and minimap.marker_gezeichnet == 1, "erstes Bild zeichnet beide Ebenen")

	for i in 10:
		await _bild(minimap)
	_check(minimap.boden_gezeichnet == 1 and minimap.marker_gezeichnet == 1,
		"10 Bilder ohne Änderung: kein Neuzeichnen")

	# Held läuft innerhalb seiner Zelle: nichts neu.
	dungeon.player_pos += Vector2(1, 1)
	await _bild(minimap)
	await _bild(minimap)
	_check(minimap.marker_gezeichnet == 1, "Bewegung in derselben Zelle: Marker bleiben")
	# Held wechselt die Zelle: nur die Marker.
	dungeon.player_pos = DungeonMap.cell_center_px(boden[1])
	await _bild(minimap)
	await _bild(minimap)
	_check(minimap.marker_gezeichnet == 2 and minimap.boden_gezeichnet == 1, "neue Spielerzelle: nur Marker neu")
	# Sichtbarer Gegner wechselt die Zelle: Marker neu.
	dungeon._enemies[0]["pos"] = DungeonMap.cell_center_px(boden[6])
	await _bild(minimap)
	await _bild(minimap)
	_check(minimap.marker_gezeichnet == 3 and minimap.boden_gezeichnet == 1, "sichtbarer Gegner zieht weiter: Marker neu")
	# Unsichtbarer Gegner läuft: die Minimap zeigt ihn nicht, also nichts neu.
	dungeon._enemies[1]["pos"] = DungeonMap.cell_center_px(boden[201])
	await _bild(minimap)
	await _bild(minimap)
	_check(minimap.marker_gezeichnet == 3, "unsichtbarer Gegner: kein Neuzeichnen")
	# Neue Zelle erkundet: Boden und Marker (Marker erscheinen erst erkundet).
	dungeon._explored_cells[boden[41]] = true
	await _bild(minimap)
	await _bild(minimap)
	_check(minimap.boden_gezeichnet == 2 and minimap.marker_gezeichnet == 4, "neu erkundet: Boden und Marker neu")
	# Truhe geöffnet (fällt aus der Liste): Marker neu.
	dungeon._chests = [{"pos": DungeonMap.cell_center_px(boden[3]), "rarity": 0}]
	await _bild(minimap)
	dungeon._chests = []
	await _bild(minimap)
	await _bild(minimap)
	_check(minimap.marker_gezeichnet == 6, "Truhe dazu und weg: Marker je einmal neu")
	# Kartenbild: nur erkundeter Boden ist gemalt (dazugemalt, nie alles neu).
	var erkundeter_boden := 0
	for zelle in dungeon._explored_cells:
		if dungeon.map.is_floor(zelle):
			erkundeter_boden += 1
	_check(minimap._gemalt.size() == erkundeter_boden, "Kartenbild enthält genau den erkundeten Boden")
	_check(minimap._gelesen == dungeon._explored_cells.size(), "Kartenbild liest nur neue Zellen (Stand gemerkt)")
	# Neue Quelle (andere Dictionary-Referenz, z. B. Co-op-Stand): von vorn lesen.
	var kopie: Dictionary = dungeon._explored_cells.duplicate()
	kopie[boden[42]] = true
	dungeon._explored_cells = kopie
	await _bild(minimap)
	_check(minimap._gemalt.has(boden[42]) and minimap._gelesen == kopie.size(),
		"neue Erkundungs-Quelle: neu gelesen, neue Zelle gemalt")
	var masse: Dictionary = minimap_skript.masse(dungeon.map)
	_check(masse["groesse"].x <= minimap_skript.MAX_GROESSE and masse["karte"].x > masse["groesse"].x,
		"große Karte: festes Fenster, Ausschnitt folgt dem Spieler")
	# Pfeil zeigt in Laufrichtung (letzter Zellschritt).
	var start: Vector2i = boden[1]
	for r in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
		if dungeon.map.is_floor(start + r):
			dungeon.player_pos = DungeonMap.cell_center_px(start + r)
			await _bild(minimap)
			_check(minimap._richtung == r, "Spieler-Pfeil zeigt in Laufrichtung %s" % r)
			break
	minimap.queue_free()
	dungeon.queue_free()
	await _bilder(1)


## Echte Dungeon-Szene: steht der Held, bleiben Sichtfeld, Boden der
## Minimap und Boss-Figur unverändert (TECH-5). Gegner werden vorher
## entfernt, damit kein Kampf (Szenenwechsel) dazwischenkommt.
func _test_dungeon_szene(gs: Node) -> void:
	print("Dungeon-Szene: stehender Held zeichnet und schreibt nichts neu:")
	var card := TestContent.karte(777, 8)
	for hinweis in ["dungeon", "portal"]:
		gs.first_time(hinweis)  # Onboarding-Hinweise nicht ins Bild
	var run_vorher: Dictionary = gs.current_run
	gs.start_run()
	gs.current_run["card"] = card
	var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(szene)
	szene._enemies.clear()
	szene._gegner_max = 0  # kein Nachschub
	await _bilder(3)
	var minimap = szene._minimap
	_check(minimap != null and minimap.boden_gezeichnet >= 1 and minimap.marker_gezeichnet >= 1,
		"Minimap hat beide Ebenen gezeichnet")
	var bereich: Array[int] = szene._sicht_bereich.duplicate()
	var sichtbar: int = szene._visible_cells.size()
	_check(bereich.size() == 4 and sichtbar > 0 and szene._explored_cells.size() >= sichtbar,
		"Sichtfeld geschrieben und erkundet")
	var boden_vorher: int = minimap.boden_gezeichnet if minimap != null else -1
	var marker_vorher: int = minimap.marker_gezeichnet if minimap != null else -1
	await _bilder(10)
	_check(szene._sicht_bereich == bereich and szene._visible_cells.size() == sichtbar,
		"10 Bilder stehen: Sichtfeld unverändert")
	if minimap != null:
		_check(minimap.boden_gezeichnet == boden_vorher and minimap.marker_gezeichnet == marker_vorher,
			"10 Bilder stehen: Minimap zeichnet nicht neu")
	var fabrik = load("res://scripts/combat/enemy_factory.gd")
	var boss_id: StringName = szene._boss_archetyp_id()
	_check(boss_id != &"" and szene._boss_archetyp_id() == boss_id
		and boss_id == fabrik.boss_figur_id(card, szene.floor_index),
		"Boss-Figur einmal gewürfelt, gleich der Kampf-Formel")
	szene.queue_free()
	await _bilder(2)  # erst weg, dann den Lauf zurücksetzen
	gs.current_run = run_vorher


func _test_kampf_knoepfe() -> void:
	print("KampfUi: Skill-Knopf und Punkte-Knopf für Host und Gast:")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var party: Array[Combatant] = TestContent.make_party()
	var held: Combatant = party[0]
	var skill: Skill = null
	for s: Skill in held.skills:
		if s.fehler(held).is_empty() and s.usable_with_weapon(held):
			skill = s
			break
	_check(skill != null, "Testheld hat einen gültigen Skill")
	if skill != null:
		var cost := skill.get_mp_cost(held)
		var knopf: Button = kampf_ui.skill_knopf(skill, held, cost)
		_check(not knopf.disabled and knopf.text.contains("%d MP" % cost), "genug MP: Knopf frei, Kosten im Text")
		_check(knopf.tooltip_text == kampf_ui.skill_tooltip(skill, cost) and not knopf.tooltip_text.is_empty(),
			"Tooltip mit Bausteinen und Kosten")
		var knapp: Button = kampf_ui.skill_knopf(skill, held, cost - 1)
		_check(knapp.disabled, "zu wenig MP: Knopf gesperrt")
		knopf.free()
		knapp.free()
	# Ungültig: Waffenangriff auf Verbündete (Werkstatt-Regel, Skill.fehler).
	var ungueltig := Skill.new()
	ungueltig.display_name = "Falsch"
	ungueltig.blocks = [BlockLibrary.get_block(&"src_weapon"), BlockLibrary.get_block(&"form_ally")]
	var grund := ungueltig.fehler(held)
	var kaputt: Button = kampf_ui.skill_knopf(ungueltig, held, 999)
	_check(not grund.is_empty() and kaputt.disabled and kaputt.tooltip_text == grund, "ungültiger Skill: gesperrt, Grund als Tooltip")
	kaputt.free()
	# Beide Kampfszenen nutzen die geteilten Bausteine (keine Kopien mehr).
	for pfad in ["res://scripts/ui/battle_scene.gd", "res://scripts/ui/coop_battle_scene.gd"]:
		var quelle := FileAccess.get_file_as_string(pfad)
		_check(quelle.contains("KampfUi.skill_knopf(") and quelle.contains("KampfUi.punkte_knopf(")
			and not quelle.contains("func _make_alloc_button"), "%s nutzt KampfUi" % pfad.get_file())

	held.stat_points = 3
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	panel.add_child(box)
	root.add_child(panel)
	var punkte: Button = kampf_ui.punkte_knopf(panel, box, held, false)
	box.add_child(punkte)
	_check(punkte.text == kampf_ui.punkte_text(held) and punkte.text.contains("3"), "Punkte-Knopf nennt freie Punkte")
	_check(punkte.is_in_group(&"punkte_knopf") and punkte.get_meta(&"held") == held, "KI-Brücke findet den Knopf")
	punkte.pressed.emit()
	await _bilder(1)
	_check(not box.visible and panel.get_child_count() == 2, "Verteilung klappt auf, Übersicht weicht")
	var allocs := panel.find_children("*", "StatAllocator", true, false)
	_check(allocs.size() == 1 and not allocs[0].speichern, "speichern = false wird durchgereicht")
	var fertig: Button = null
	for b in panel.find_children("*", "Button", true, false):
		if (b as Button).text == Loc.pick("« Fertig", "« Done"):
			fertig = b
	_check(fertig != null, "Fertig-Knopf vorhanden")
	if fertig != null:
		fertig.pressed.emit()
		await _bilder(1)
		_check(box.visible, "Fertig führt zur Übersicht zurück")
	panel.queue_free()
	await _bilder(1)


func _test_fenster() -> void:
	print("Bildschirm-Vorlage: Ergebnis- und Abschlussfenster:")
	var bildschirm = load("res://scripts/ui/bildschirm.gd")
	var szene := Control.new()
	szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(szene)
	var fenster: Dictionary = bildschirm.fenster(szene)
	var mitte: CenterContainer = fenster["mitte"]
	var tafel: PanelContainer = fenster["tafel"]
	_check(mitte.get_parent() == szene and tafel.get_parent() == mitte, "Mitte in der Szene, Tafel in der Mitte")
	_check(mitte.anchor_right == 1.0 and mitte.anchor_bottom == 1.0, "Fenster füllt den Bildschirm (zentriert)")
	var stil := tafel.get_theme_stylebox("panel")
	_check(stil != null and is_equal_approx(stil.get_content_margin(SIDE_LEFT), bildschirm.RAND)
		and is_equal_approx(stil.get_content_margin(SIDE_BOTTOM), bildschirm.RAND), "Innenrand = Rand der Vorlage")
	_check(tafel.custom_minimum_size.x == bildschirm.FENSTER_BREITE, "feste Mindestbreite")
	var titel: Label = bildschirm.fenster_titel("Sieg!")
	_check(titel.get_theme_font_size("font_size") == bildschirm.FENSTER_TITEL_GROESSE
		and titel.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "Fenstertitel groß und mittig")
	titel.free()
	# Tastatur: der erste Knopf im Fenster bekommt den Fokus.
	var box := VBoxContainer.new()
	tafel.add_child(box)
	var knopf := Button.new()
	knopf.text = "Weiter"
	box.add_child(knopf)
	await _bilder(1)
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var alt_fokus := root.gui_get_focus_owner()
	if alt_fokus != null:
		alt_fokus.release_focus()
	var freigeben: Callable = ui_theme.fokus_einsperren(mitte)
	ui_theme.focus_first_button(box)
	await _bilder(1)  # grab_focus läuft deferred
	_check(knopf.has_focus(), "Fokus liegt im Fenster")
	freigeben.call()
	szene.queue_free()
	await _bilder(1)
	# Gegenstands-Tafel an der Maus: ganz im Bild, egal wo der Zeiger steht.
	var inventar = load("res://scripts/ui/inventory_scene.gd")
	var bild := Vector2(1280, 720)
	var karte := Vector2(340, 520)
	var draussen: Array[Vector2] = []
	for maus in [Vector2(10, 10), Vector2(640, 360), Vector2(1270, 700), Vector2(1600, 900),
			Vector2(-300, -200), Vector2(1200, 650)]:
		var ort: Vector2 = inventar.karte_an_maus(maus, karte, bild)
		if not Rect2(Vector2.ZERO, bild).encloses(Rect2(ort, karte)):
			draussen.append(maus)
	_check(draussen.is_empty(), "Gegenstands-Tafel bleibt ganz im Bild %s" % [draussen])
	# Listenkanten: weich nur dort, wo noch etwas folgt, nie über der Auswahl.
	var teile: Array = bildschirm.scroll_liste(4)
	var rollen: ScrollContainer = teile[0]
	var zeilen: VBoxContainer = teile[1]
	rollen.size = Vector2(300, 140)
	root.add_child(rollen)
	for i in 20:
		var zeile := Button.new()
		zeile.text = "Zeile %d" % i
		zeilen.add_child(zeile)
	await _bilder(3)
	var blende: Control
	for kind in rollen.get_children(true):
		if kind.has_method(&"_blende"):
			blende = kind
	_check(blende != null and blende.oben == 0.0 and blende.unten > 0.0, "Listenkante: am Anfang nur unten weich")
	rollen.scroll_vertical = 100000
	await _bilder(3)
	_check(blende.oben > 0.0 and blende.unten == 0.0, "Listenkante: am Ende nur oben weich")
	rollen.scroll_vertical = 0
	await _bilder(2)
	var gewaehlt: Button = zeilen.get_child(8)
	gewaehlt.grab_focus()
	await _bilder(4)
	var oben_rest := gewaehlt.get_global_rect().position.y - rollen.get_global_rect().position.y
	var rest := rollen.get_global_rect().end.y - gewaehlt.get_global_rect().end.y
	_check(oben_rest >= 0.0 and rest >= 5.0 and rest <= 8.0 and blende.unten <= rest,
		"Listenkante: Auswahl unten sichtbar, mit Abstand, ohne Blende (%.0f px)" % rest)
	rollen.scroll_vertical = 100000
	await _bilder(3)
	var weiter_oben: Button = zeilen.get_child(3)
	weiter_oben.grab_focus()
	await _bilder(4)
	oben_rest = weiter_oben.get_global_rect().position.y - rollen.get_global_rect().position.y
	_check(oben_rest >= 5.0 and oben_rest <= 8.0 and blende.oben <= oben_rest,
		"Listenkante: Auswahl oben sichtbar, mit Abstand, ohne Blende (%.0f px)" % oben_rest)
	# Absichtlich weggescrollt (Werkstatt-Slot, Mausrad): nichts holt zurück.
	rollen.scroll_vertical = 100000
	await _bilder(3)
	var am_ende := rollen.scroll_vertical
	await _bilder(3)
	_check(rollen.scroll_vertical == am_ende and am_ende > 200 and blende.oben > 0.0,
		"Listenkante: weggescrollt bleibt weggescrollt, Kante weich")
	rollen.queue_free()
	await _bilder(1)


## Abstand zweier Farben im RGB-Raum (0..~1.7).
func _farbabstand(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _test_holz_theme() -> void:
	print("Grafik-Paket 5: Holz-/Messing-Theme, Farbquelle, Fokus-Rolle:")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var holz = load("res://scripts/ui/ui_holz.gd")
	var bildschirm = load("res://scripts/ui/bildschirm.gd")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var loot = load("res://scripts/loot/loot_generator.gd")
	# Eine Farbquelle: die Rollenfarben des Themes SIND PAL-Einträge.
	_check(ui_theme.GOLD == Stil3D.PAL["gold"] and ui_theme.FOKUS == Stil3D.PAL["fokus"]
		and ui_theme.TEXT == Stil3D.PAL["ui_text"] and ui_theme.ACCENT == Stil3D.PAL["warnrot"]
		and ui_theme.MESSING == Stil3D.PAL["messing"], "UiTheme-Farben kommen aus Stil3D.PAL")
	_check(kampf_ui.HP_GUT == Stil3D.PAL["hp_gut"] and kampf_ui.MP_FARBE == Stil3D.PAL["mana"]
		and kampf_ui.HP_KRITISCH == Stil3D.PAL["warnrot"], "Kampf-Balken nutzen PAL-Farben")
	var theme: Theme = ui_theme.get_theme()
	var knopf: StyleBox = theme.get_stylebox("normal", "Button")
	_check(knopf is StyleBoxTexture and knopf == holz.box("knopf"), "Knöpfe = Holz-StyleBoxTexture (gecacht, geteilt)")
	_check(theme.get_stylebox("panel", "PanelContainer") is StyleBoxTexture
		and theme.get_stylebox("panel", "TooltipPanel") == holz.box("pergament"), "Tafeln aus Holz, Tooltips aus Pergament")
	var arten := ["normal", "hover", "pressed", "disabled"]
	var verschieden := true
	for i in arten.size():
		for j in range(i + 1, arten.size()):
			if theme.get_stylebox(arten[i], "Button") == theme.get_stylebox(arten[j], "Button"):
				verschieden = false
	_check(verschieden, "Knopfzustände normal/hover/gedrückt/gesperrt sehen verschieden aus")
	# Fokus = eigene Rolle: kräftiger Ring ohne Außenrand (sonst in Listen
	# abgeschnitten), farblich weit weg von Gold/Messing und jeder Seltenheit.
	var fokus := theme.get_stylebox("focus", "Button") as StyleBoxFlat
	_check(fokus != null and fokus.border_color == ui_theme.FOKUS and fokus.border_width_left >= 3
		and not fokus.draw_center and is_zero_approx(fokus.expand_margin_left),
		"Fokusrahmen: 3-px-Ring in FOKUS, innen liegend")
	var nah := false
	var vergleich: Array = [ui_theme.GOLD, ui_theme.MESSING, Stil3D.PAL["messing_hell"]]
	vergleich.append_array(loot.RARITY_COLORS.values())
	for farbe in vergleich:
		if _farbabstand(ui_theme.FOKUS, farbe) < 0.3:
			nah = true
	_check(not nah, "Fokusfarbe unterscheidet sich von Gold, Messing und allen Seltenheiten")
	_check(ui_theme.fokus_rahmen() == fokus, "Kachel-Fokusrahmen = Knopf-Fokusrahmen")
	for typ in ["OptionButton", "LineEdit", "TextEdit", "CheckButton", "HSlider"]:
		_check(theme.get_stylebox("focus", typ) == fokus, "%s: gleicher Fokusrahmen" % typ)
	# Texturen: einmal erzeugt, 9-Slice-Rand passt, Mitte kachelt nahtlos.
	for art in holz.ARTEN:
		var d: Dictionary = holz.ARTEN[art]
		var bild: Image = holz.bild(art)
		var box: StyleBoxTexture = holz.box(art)
		var rand := float(d["rand"]) + float(d.get("schein", 0))
		_check(bild.get_width() == d["w"] and bild.get_height() == d["h"] and holz.bild(art) == bild
			and is_equal_approx(box.texture_margin_left, rand) and box.texture.get_width() == d["w"],
			"%s: Bild %dx%d, gecacht, 9-Slice-Rand %d" % [art, d["w"], d["h"], int(rand)])
	var tafel: Image = holz.bild("tafel")
	var r: int = holz.ARTEN["tafel"]["rand"]
	var naht := 0.0
	for y in range(r, tafel.get_height() - r):
		naht = maxf(naht, _farbabstand(tafel.get_pixel(r, y), tafel.get_pixel(tafel.get_width() - r, y)))
	_check(naht < 0.02, "Holzmaserung der Tafel ist periodisch (Mitte kachelt ohne Naht)")
	_check(holz.box("knopf").axis_stretch_horizontal == StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT,
		"Mitte wird gekachelt, nicht gestreckt")
	# Tafeln: Zeilen darin werden Fächer; Fenster und Held am Zug.
	var t: PanelContainer = bildschirm.tafel(Label.new(), 24)
	_check(t.theme == ui_theme.innen_theme() and t.get_theme_stylebox("panel") is StyleBoxTexture
		and is_equal_approx(t.get_theme_stylebox("panel").get_content_margin(SIDE_LEFT), 24.0)
		and ui_theme.innen_theme().get_stylebox("panel", "PanelContainer") == holz.box("fach"),
		"Bildschirm.tafel: Holztafel, Zeilen darin = Fächer")
	t.free()
	var karte := PanelContainer.new()
	kampf_ui.aktiv_setzen(karte, true)
	var aktiv := karte.get_theme_stylebox("panel")
	kampf_ui.aktiv_setzen(karte, false)
	_check(aktiv == holz.box("tafel_aktiv") and holz.box("tafel_aktiv").expand_margin_left > 0.0
		and not karte.has_theme_stylebox_override("panel"), "Held am Zug: Goldtafel mit Schein, danach zurück")
	karte.free()
	var knopf_aktiv := Button.new()
	ui_theme.als_aktiv(knopf_aktiv, true)
	_check(knopf_aktiv.disabled and knopf_aktiv.get_theme_stylebox("disabled") == holz.box("knopf_aktiv"),
		"Gewählter Reiter: gesperrt, aber Gold-Holz statt ergraut")
	knopf_aktiv.free()
	# Schalter (CheckButton): eigene Icons, „aus“ sichtbar auf dunklem Holz.
	var aus: Texture2D = theme.get_icon("unchecked", "CheckButton")
	var an: Texture2D = theme.get_icon("checked", "CheckButton")
	_check(aus == holz.schalter(false) and an == holz.schalter(true) and aus != an
		and theme.get_icon("unchecked_disabled", "CheckButton") == holz.schalter(false, true),
		"Schalter: eigene Holz-/Messing-Icons je Zustand (gecacht)")
	var aus_bild := aus.get_image()
	var rand_px := aus_bild.get_pixel(aus_bild.get_width() / 2, 0)
	var rand_px2 := aus_bild.get_pixel(aus_bild.get_width() / 2, 1)
	var hell := maxf(rand_px.get_luminance() * rand_px.a, rand_px2.get_luminance() * rand_px2.a)
	_check(hell > 0.3, "Schalter „aus“: Messing-Schiene hebt sich vom dunklen Holz ab")
	# Held am Zug: Rahmen deutlich heller als der Messingrahmen der anderen Karten.
	var tafel_bild: Image = holz.bild("tafel")
	var aktiv_bild: Image = holz.bild("tafel_aktiv")
	var s_aktiv: int = holz.ARTEN["tafel_aktiv"]["schein"]
	var rahmen_n := tafel_bild.get_pixel(tafel_bild.get_width() / 2, 3).get_luminance()
	var rahmen_a := aktiv_bild.get_pixel(aktiv_bild.get_width() / 2, s_aktiv + 3).get_luminance()
	_check(rahmen_a > rahmen_n + 0.1, "Held am Zug: Rahmen klar heller als Messing (%.2f vs %.2f)" % [rahmen_a, rahmen_n])
	var loeschen := Button.new()
	ui_theme.gefahr(loeschen)
	_check(loeschen.get_theme_color("font_color") == ui_theme.ACCENT.lightened(0.25)
		and loeschen.get_theme_color("font_focus_color") == ui_theme.ACCENT.lightened(0.4),
		"Gefahr-Knopf: Warnrot auch mit Tastatur-Fokus")
	loeschen.free()
	var chip: PanelContainer = holz.level_chip(23)
	_check((chip.get_child(0) as Label).text == "23", "Item-Level als eigener Chip")
	chip.free()
	var glanz_a: Texture2D = holz.glanz(loot.RARITY_COLORS[Enums.Rarity.EPIC])
	_check(glanz_a == holz.glanz(loot.RARITY_COLORS[Enums.Rarity.EPIC])
		and glanz_a != holz.glanz(loot.RARITY_COLORS[Enums.Rarity.RARE]), "Seltenheits-Schein je Farbe gecacht")


## Mittelwert und größte Abweichung der Helligkeit in der gekachelten Mitte
## einer Holz-Art (die Fläche hinter dem Inhalt).
func _mitte_helligkeit(holz: Variant, art: String) -> Vector2:
	var bild: Image = holz.bild(art)
	var d: Dictionary = holz.ARTEN[art]
	var r: int = int(d["rand"]) + int(d.get("schein", 0))
	var summe := 0.0
	var kleinste := 1.0
	var groesste := 0.0
	var anzahl := 0
	for y in range(r, bild.get_height() - r):
		for x in range(r, bild.get_width() - r):
			var l := bild.get_pixel(x, y).get_luminance()
			summe += l
			kleinste = minf(kleinste, l)
			groesste = maxf(groesste, l)
			anzahl += 1
	return Vector2(summe / anzahl, groesste - kleinste)


## Optik-Runde 2026-11: Der Inhalt steht auf ruhigem Grund (Holz und Messing
## sind Rahmen und Knopf-Material), Fenstertitel haben eine Kopfzone, die
## Knopfzustände sind auf einen Blick verschieden, Schrift in wenigen Stufen.
func _test_ruhiger_grund() -> void:
	print("Optik: ruhiger Grund, Kopfzone, Knopfzustände, Schriftstufen:")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var holz = load("res://scripts/ui/ui_holz.gd")
	var bildschirm = load("res://scripts/ui/bildschirm.gd")
	var theme: Theme = ui_theme.get_theme()
	# Ruhiger Grund: kaum Maserung hinter dem Text, Rahmen bleibt Messing.
	for art in ["tafel", "tafel_aktiv", "fach"]:
		var h := _mitte_helligkeit(holz, art)
		_check(h.y < 0.035, "%s: ruhiger Grund (Helligkeit schwankt um %.3f, Grenze 0.035)" % [art, h.y])
	var grund: Color = holz._p("grund")
	_check(_kontrast(ui_theme.TEXT, grund) >= 12.0 and _kontrast(grund.lerp(ui_theme.TEXT, ui_theme.BLASS.a), grund) >= 5.5,
		"Text auf dem Grund %.1f:1, Nebentext %.1f:1" % [_kontrast(ui_theme.TEXT, grund),
		_kontrast(grund.lerp(ui_theme.TEXT, ui_theme.BLASS.a), grund)])
	var tafel: Image = holz.bild("tafel")
	var mitte_x := tafel.get_width() / 2
	_check(_farbabstand(tafel.get_pixel(mitte_x, 1), Stil3D.PAL["ui_bronze"].lightened(0.22).lightened(0.18)) < 0.05
		and tafel.get_pixel(mitte_x, 6).get_luminance() > tafel.get_pixel(mitte_x, 7).get_luminance() + 0.02,
		"Tafel: Bronzerahmen, dahinter eine klare innere Kante")
	_check(holz._p("grund") == Stil3D.PAL["ui_holz_tief"].lerp(Stil3D.PAL["ui_holz"], 0.3),
		"der Grund ist eine Mischung zweier Palettenfarben (keine eigene Farbe)")
	# Knöpfe bleiben Holz, heller als der Grund; die Zustände unterscheiden sich
	# in Helligkeit, Sättigung und Rahmen — nicht nur im Text.
	var normal := _mitte_helligkeit(holz, "knopf")
	_check(normal.x > _mitte_helligkeit(holz, "tafel").x + 0.06 and normal.y < 0.12,
		"Knopf: Holz hebt sich vom Grund ab (%.2f gegen %.2f), Maserung gedämpft (%.3f)" % [
		normal.x, _mitte_helligkeit(holz, "tafel").x, normal.y])
	var knopf: Image = holz.bild("knopf")
	var aus: Image = holz.bild("knopf_aus")
	var aktiv: Image = holz.bild("knopf_aktiv")
	var hover: Image = holz.bild("knopf_hover")
	var m := Vector2i(knopf.get_width() / 2, knopf.get_height() / 2)
	_check(aus.get_pixel(m.x, m.y).s < 0.25 and knopf.get_pixel(m.x, m.y).s > 0.45 and aus.get_pixel(m.x, m.y).a < 0.85
		and _farbabstand(aus.get_pixel(m.x, 2), aus.get_pixel(m.x, m.y)) < 0.02,
		"gesperrt: ergraut, durchscheinend und flach (keine Lichtkante)")
	_check(_farbabstand(aktiv.get_pixel(m.x, 2), ui_theme.GOLD) < 0.02 and _farbabstand(aktiv.get_pixel(2, m.y), ui_theme.GOLD) < 0.02
		and _farbabstand(knopf.get_pixel(2, m.y), ui_theme.GOLD) > 0.4
		and _mitte_helligkeit(holz, "knopf_aktiv").x < normal.x,
		"gewählt: Goldrahmen ringsum auf dunklerem Holz — anders als normal")
	_check(_farbabstand(ui_theme.GOLD, ui_theme.FOKUS) > 0.6 and theme.get_stylebox("focus", "Button") is StyleBoxFlat
		and not (theme.get_stylebox("focus", "Button") as StyleBoxFlat).draw_center,
		"gewählt (Gold, gefüllt) und Fokus (kühler Ring ohne Füllung) sind nicht zu verwechseln")
	var hover_h := _mitte_helligkeit(holz, "knopf_hover").x
	_check(hover_h > normal.x + 0.01 and hover_h < normal.x + 0.12
		and _farbabstand(hover.get_pixel(2, m.y), ui_theme.MESSING) < 0.02,
		"Maus darüber: etwas helleres Holz mit Messingsaum (dezent, %.2f gegen %.2f)" % [hover_h, normal.x])
	# Kopfzone: Holzleiste hinter dem Fenstertitel, ganz im Rand — der Titel
	# und damit jedes Fenster behalten ihre Maße.
	var titel: Label = bildschirm.fenster_titel("Sieg!")
	var kopf := titel.get_theme_stylebox("normal") as StyleBoxTexture
	var aus_rand: float = bildschirm.RAND - holz.RAHMEN_BREITE
	_check(kopf != null and kopf == holz.kopf_box(bildschirm.RAND, bildschirm.RAND)
		and is_equal_approx(kopf.expand_margin_left, aus_rand) and is_equal_approx(kopf.expand_margin_top, aus_rand)
		and is_equal_approx(kopf.expand_margin_right, aus_rand) and kopf.expand_margin_bottom > 0.0,
		"Fenstertitel: Kopfzone füllt den Fensterrand bis an den Rahmen (gecacht)")
	_check(kopf != null and kopf.get_minimum_size() == Vector2.ZERO, "Kopfzone ändert die Größe des Titels nicht")
	titel.free()
	var klein: Label = bildschirm.fenster_titel("Hinweis", true)
	var innen: Array = holz.ARTEN["tafel"]["innen"]
	_check(klein.get_theme_font_size("font_size") == ui_theme.SCHRIFT_FENSTER_KLEIN
		and klein.get_theme_stylebox("normal") == holz.kopf_box(innen[0], innen[1]),
		"kleiner Fenstertitel (Hinweise): eigene Stufe, Kopfzone für den Innenrand der Tafel")
	klein.free()
	var kopf_bild: Image = holz.bild("kopf")
	_check(_farbabstand(kopf_bild.get_pixel(kopf_bild.get_width() / 2, kopf_bild.get_height() - 2), ui_theme.MESSING.lightened(0.15)) < 0.02,
		"Kopfzone endet unten mit einem Messingfaden")
	# Schriftstufen: wenige, klar gestaffelt; das Theme und die Vorlage nutzen sie.
	var stufen: Array = [ui_theme.SCHRIFT_FENSTER, ui_theme.SCHRIFT_TITEL, ui_theme.SCHRIFT_FENSTER_KLEIN, ui_theme.SCHRIFT_KOPF,
		ui_theme.SCHRIFT_MENUE, ui_theme.SCHRIFT_TEXT, ui_theme.SCHRIFT_UNTER, ui_theme.SCHRIFT_NEBEN, ui_theme.SCHRIFT_MARKE]
	var fallend := true
	for i in range(1, stufen.size()):
		fallend = fallend and stufen[i] < stufen[i - 1]
	_check(fallend and ui_theme.SCHRIFT_MARKE >= 11 and theme.default_font_size == ui_theme.SCHRIFT_TEXT
		and bildschirm.TITEL_GROESSE == ui_theme.SCHRIFT_TITEL and bildschirm.FENSTER_TITEL_GROESSE == ui_theme.SCHRIFT_FENSTER,
		"Schriftstufen fallend von %d bis %d, kleinste nicht unter 11" % [stufen[0], stufen[-1]])
	# Kein Bildschirm setzt eine feste Schrift unter der kleinsten Stufe —
	# Menüs wie Kampf- und Dungeon-HUD.
	var winzig := RegEx.create_from_string("font_size\", *([0-9]+)\\)")
	var zu_klein: Array[String] = []
	for datei in ["ui_holz.gd", "ui_theme.gd", "bildschirm.gd", "title_scene.gd", "inventory_scene.gd",
			"options_scene.gd", "shop_scene.gd", "skill_workshop.gd", "stat_allocator.gd", "smith_scene.gd", "tavern_scene.gd",
			"saves_scene.gd", "lexicon_scene.gd", "stadt_scene.gd", "training_scene.gd", "item_info.gd", "taschen_voll.gd",
			"battle_scene.gd", "coop_battle_scene.gd", "kampf_ui.gd", "dungeon_hud.gd", "party_zustand.gd", "haendler_fenster.gd",
			"raststaette_fenster.gd"]:
		var zeilen := FileAccess.get_file_as_string("res://scripts/ui/" + datei).split("\n")
		for i in zeilen.size():
			var treffer := winzig.search(zeilen[i])
			if treffer != null and int(treffer.get_string(1)) < ui_theme.SCHRIFT_MARKE:
				zu_klein.append("%s:%d" % [datei, i + 1])
	_check(zu_klein.is_empty(), "Menüs, Kampf und Dungeon-HUD: keine feste Schrift unter %d px %s" % [ui_theme.SCHRIFT_MARKE, zu_klein])
	# Zahlen in den HP-/MP-Balken (Kampf 16/12 px hoch, Dungeon-HUD 14/10):
	# nie unter der kleinsten Stufe, und mittig auch im schmalen Balken.
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var schmal := true
	for hoehe: int in [10, 12, 14, 16]:
		var leiste: ProgressBar = kampf_ui.balken(hoehe, ui_theme.HP_FILL)
		var zahl := leiste.get_child(0) as Label
		schmal = schmal and zahl != null and zahl.get_theme_font_size("font_size") >= ui_theme.SCHRIFT_MARKE \
			and zahl.grow_vertical == Control.GROW_DIRECTION_BOTH
		leiste.free()
	_check(schmal, "Balken-Zahlen: mindestens %d px, mittig im Balken" % ui_theme.SCHRIFT_MARKE)
	# Trennlinie, Scrollbalken, Chips: je einmal gebaut und geteilt.
	_check(theme.get_stylebox("separator", "HSeparator") == holz.linie() and holz.linie() is StyleBoxTexture
		and theme.get_stylebox("separator", "VSeparator") == holz.linie(true)
		and is_equal_approx(holz.linie().get_minimum_size().y, 2.0),
		"Trennlinien: ein geteilter Messingfaden, 2 px stark")
	var enden: Image = (holz.linie() as StyleBoxTexture).texture.get_image()
	_check(enden.get_pixel(0, 0).a < 0.05 and enden.get_pixel(enden.get_width() / 2, 0).a > 0.8, "Trennlinie läuft an den Enden aus")
	_check(is_equal_approx(theme.get_stylebox("scroll", "VScrollBar").get_minimum_size().x, ui_theme.SCROLL_BREITE)
		and is_equal_approx(theme.get_stylebox("grabber", "VScrollBar").get_minimum_size().x, ui_theme.SCROLL_BREITE)
		and theme.get_stylebox("grabber", "VScrollBar") != theme.get_stylebox("grabber_pressed", "VScrollBar"),
		"Scrollbalken: schlank (%d px), Griff ändert sich beim Greifen" % ui_theme.SCROLL_BREITE)
	_check(holz.chip_box(ui_theme.GOLD) == holz.chip_box(ui_theme.GOLD) and holz.chip_box(ui_theme.GOLD) != holz.chip_box(ui_theme.INFO)
		and holz.chip_box(ui_theme.GOLD).bg_color.a > 0.9
		and _farbabstand(holz.chip_box(ui_theme.GOLD).bg_color, holz._p("grund_tief")) < 0.001,
		"Chips: Plakette auf dem Grundton, je Farbe eine geteilte StyleBox")
	var chip: PanelContainer = holz.level_chip(7)
	_check(chip.get_theme_stylebox("panel") == holz.chip_box(ui_theme.MESSING, true)
		and (chip.get_child(0) as Label).get_theme_font_size("font_size") == ui_theme.SCHRIFT_MARKE,
		"Item-Level-Chip: dieselbe Plakette, Schriftstufe Marke")
	chip.free()


func _test_icons() -> void:
	print("Grafik-Paket 5: neue Icons (Tränke, Materialien, Biome, Körper-Quelle):")
	var vorrat = load("res://scripts/stil3d/vorrat_icons.gd")
	var klotz = load("res://scripts/stil3d/klotz_icons.gd")
	var alle_ok := true
	for def in ConsumableLibrary.all_defs():
		var n: Node3D = vorrat.trank_bauen(def.id)
		if n.find_children("*", "MeshInstance3D", true, false).is_empty():
			alle_ok = false
		n.free()
	_check(alle_ok, "jeder Trank/Verbrauchsgegenstand hat ein Icon (%d)" % ConsumableLibrary.all_defs().size())
	alle_ok = true
	for id in MaterialLibrary.MATERIALS:
		var n: Node3D = vorrat.material_bauen(id)
		if n.find_children("*", "MeshInstance3D", true, false).is_empty():
			alle_ok = false
		n.free()
	_check(alle_ok, "jedes Material hat ein Icon (%d)" % MaterialLibrary.MATERIALS.size())
	var flaechen: Array = []
	for biom in [Enums.Biome.FOREST, Enums.Biome.CAVE, Enums.Biome.RUINS, Enums.Biome.CRYPT]:
		var n: Node3D = vorrat.biom_bauen(biom)
		var mis := n.find_children("*", "MeshInstance3D", true, false)
		_check(not mis.is_empty() and n.has_meta("icon_blick"), "Biom %d: Miniatur gebaut, Blick von schräg oben" % biom)
		if not mis.is_empty():
			flaechen.append((mis[0] as MeshInstance3D).mesh.get_faces().size())
		n.free()
	var verschieden := flaechen.size() == 4
	for i in flaechen.size():
		for j in range(i + 1, flaechen.size()):
			if flaechen[i] == flaechen[j]:
				verschieden = false
	_check(verschieden, "die vier Biom-Miniaturen unterscheiden sich")
	var zauber: Node3D = klotz.bauen(BlockLibrary.get_block(&"src_spell"))
	var koerper: Node3D = klotz.bauen(BlockLibrary.get_block(&"src_koerper"))
	_check(koerper.get_child_count() != zauber.get_child_count(), "Körper-Quelle hat ein eigenes Icon (nicht die Zauber-Kugel)")
	koerper.free()
	zauber.free()


## Unterschrift eines Icons: Art und Farbe jedes Grundkörpers (sortiert) —
## zwei Icons mit gleicher Unterschrift sähen gleich aus (nur skaliert).
func _icon_unterschrift(n: Node3D) -> String:
	var teile: Array[String] = []
	for knoten in n.find_children("*", "MeshInstance3D", true, false):
		var mi := knoten as MeshInstance3D
		var farbe: Variant = null
		if mi.material_override is ShaderMaterial:
			farbe = (mi.material_override as ShaderMaterial).get_shader_parameter("farbe")
		teile.append("%s:%s" % [mi.mesh.get_class(), (farbe as Color).to_html() if farbe is Color else "-"])
	teile.sort()
	return "|".join(teile)


## Form-Unterschrift: Art und Maße jedes Grundkörpers, OHNE Farbe — zwei
## Icons mit gleicher Form-Unterschrift unterschieden sich nur farblich.
func _form_unterschrift(n: Node3D) -> String:
	var teile: Array[String] = []
	for knoten in n.find_children("*", "MeshInstance3D", true, false):
		var mi := knoten as MeshInstance3D
		var g := mi.mesh.get_aabb().size.snapped(Vector3.ONE * 0.01)
		teile.append("%s:%s" % [mi.mesh.get_class(), g])
	teile.sort()
	return "|".join(teile)


func _alle_verschieden(namen: Array, unterschriften: Array) -> String:
	for i in unterschriften.size():
		for j in range(i + 1, unterschriften.size()):
			if unterschriften[i] == unterschriften[j]:
				return "%s = %s" % [namen[i], namen[j]]
	return ""


func _test_icon_pass() -> void:
	print("Icon-Pass: Item-Icons unterscheidbar, eingerahmt, weich verkleinert:")
	var icons = load("res://scripts/stil3d/gegenstand_icons.gd")
	var vorrat = load("res://scripts/stil3d/vorrat_icons.gd")
	var studio_skript = load("res://scripts/stil3d/portrait_studio.gd")
	var holz = load("res://scripts/ui/ui_holz.gd")
	# Jede Ausrüstungsbasis: eigenes Icon (Silhouette, nicht nur Größe), mit Rand.
	var namen: Array = []
	var unterschriften: Array = []
	var mit_rand := true
	for base in ItemLibrary.bases_for_tier(999):
		var n: Node3D = icons.bauen(base)
		namen.append(String(base.id))
		unterschriften.append(_icon_unterschrift(n))
		mit_rand = mit_rand and n.has_meta("icon_rand") and float(n.get_meta("icon_rand")) >= 1.2
		n.free()
	var gleich := _alle_verschieden(namen, unterschriften)
	_check(gleich == "", "jede Ausrüstungsbasis hat ein eigenes Icon (%d)%s" % [namen.size(),
		"" if gleich == "" else ", gleich: " + gleich])
	_check(mit_rand, "Ausrüstungs-Icons mit Luft zum Raritätsrahmen (icon_rand ≥ 1,2)")
	var dolch: Node3D = icons.bauen(ItemLibrary.get_base(&"dolch"))
	var schwert: Node3D = icons.bauen(ItemLibrary.get_base(&"schwert"))
	_check(float(dolch.get_meta("icon_rand")) > float(schwert.get_meta("icon_rand")),
		"Dolch steht sichtbar kleiner in der Kachel als das Schwert")
	dolch.free()
	schwert.free()
	# Tränke und Materialien: keine zwei gleich; Rand gesetzt.
	namen.clear()
	unterschriften.clear()
	for def in ConsumableLibrary.all_defs():
		var n: Node3D = vorrat.trank_bauen(def.id)
		namen.append(String(def.id))
		unterschriften.append(_icon_unterschrift(n))
		n.free()
	gleich = _alle_verschieden(namen, unterschriften)
	_check(gleich == "", "jeder Trank hat ein eigenes Icon%s" % ("" if gleich == "" else ", gleich: " + gleich))
	_check(vorrat.TRANK_FARBE[&"staerkungstonikum"] != vorrat.TRANK_FARBE[&"heiltrank"]
		and vorrat.TRANK_FARBE[&"staerkungstonikum"] != "daemon", "Stärkungstonikum nicht mehr rot wie der Heiltrank")
	var klein: Node3D = vorrat.trank_bauen(&"heiltrank")
	var gross: Node3D = vorrat.trank_bauen(&"grosser_heiltrank")
	_check(klein.find_children("*", "MeshInstance3D", true, false).size()
		!= gross.find_children("*", "MeshInstance3D", true, false).size(),
		"Großer Heiltrank: andere Flaschenform, nicht nur größer")
	klein.free()
	gross.free()
	# Icon-Pass 2: jeder Trank auch OHNE Farbe unterscheidbar (Form-Unterschrift:
	# Art und Maße der Grundkörper, keine Farbe) — Heil-/Manatrank,
	# Gegengift/Allheilmittel, Wärmetrank/Weckelixier, Fluchbrecher.
	namen.clear()
	unterschriften.clear()
	for def in ConsumableLibrary.all_defs():
		var n: Node3D = vorrat.trank_bauen(def.id)
		namen.append(String(def.id))
		unterschriften.append(_form_unterschrift(n))
		n.free()
	gleich = _alle_verschieden(namen, unterschriften)
	_check(gleich == "", "jeder Trank auch ohne Farbe an der Form erkennbar%s" % ("" if gleich == "" else ", gleich: " + gleich))
	# Symbole (Gold, Mini-Medaille, Portal-Karte): gebaut, verschieden, im
	# geteilten Speicher und mit Mipmaps.
	namen.clear()
	unterschriften.clear()
	var symbole_ok := true
	for id in vorrat.SYMBOLE:
		var n: Node3D = vorrat.symbol_bauen(id)
		symbole_ok = symbole_ok and not n.find_children("*", "MeshInstance3D", true, false).is_empty() 			and n.has_meta("icon_rand")
		namen.append(String(id))
		unterschriften.append(_form_unterschrift(n))
		n.free()
	_check(symbole_ok and vorrat.SYMBOLE.size() == 3 and _alle_verschieden(namen, unterschriften) == "",
		"Gold, Mini-Medaille und Portal-Karte haben eigene Icons")
	_check(studio_skript.ist_geteilt("symbol|gold") and studio_skript.mit_mipmaps("symbol|gold"),
		"Symbol-Icons im geteilten Icon-Speicher, mit Mipmaps")
	# Erze und Leder füllen die Kachel (vorher bei 32 px zu klein), ohne
	# herauszuragen: Rand ≥ 1 (Kontur steckt im Rahmen). Erze (vorher breiter
	# flacher Brocken, ≈ 74 %) jetzt ≥ 85 %, Leder ≥ 50 %.
	var zu_klein: Array[String] = []
	var erz_fuellung: Array[String] = []
	for id in [&"eisenerz", &"stahlerz", &"mithrilerz", &"adamanterz", &"sternenmetall",
			&"lederreste", &"feines_leder", &"wyvernleder", &"drachenleder", &"urzeitleder"]:
		var n: Node3D = vorrat.material_bauen(id)
		root.add_child(n)
		var blick: Vector3 = n.get_meta("icon_blick", Vector3(1.2, 0.7, 4.0))
		var r: Array = studio_skript.bild_rahmen(n, blick)
		var rand := float(n.get_meta("icon_rand"))
		var flaeche: Vector2 = r[2]
		var fuellung := flaeche.x * flaeche.y / pow(float(r[1]) * rand, 2)
		var erz := MaterialLibrary.art(id) == &"erz"
		if erz:
			erz_fuellung.append("%d" % roundi(fuellung * 100))
		if rand < 1.0 or fuellung < (0.85 if erz else 0.5):
			zu_klein.append("%s (Rand %.2f, Fläche %d %%)" % [id, rand, roundi(fuellung * 100)])
		n.free()
	_check(zu_klein.is_empty(), "Erze (≥ 85 %%, jetzt %s %%) und Leder (≥ 50 %%) füllen die Kachel, ragen nicht heraus %s"
		% [", ".join(erz_fuellung), zu_klein])
	# Genauer Rahmen: Prismen mit ihren sechs Ecken (nicht der AABB), Kästen
	# samt Kontur an den Ecken (Kontur-Shader bläht je Achse um die Dicke).
	var probe_teil := func(mesh: PrimitiveMesh, kontur: bool) -> Vector2:
		var k := Node3D.new()
		root.add_child(k)
		Stil3D.teil(k, mesh, Color.WHITE, Vector3.ZERO, Vector3.ZERO, kontur)
		var a: Vector2 = studio_skript.bild_rahmen(k, Vector3(0, 0, 4))[2]
		k.free()
		return a
	var d := Stil3D.KONTUR_DICKE
	var kasten: Vector2 = probe_teil.call(Stil3D.box(0.4, 0.4, 0.4), true)
	var kasten_ohne: Vector2 = probe_teil.call(Stil3D.box(0.4, 0.4, 0.4), false)
	var schraeg := Node3D.new()
	root.add_child(schraeg)
	Stil3D.teil(schraeg, Stil3D.prisma(0.4, 0.4, 0.4), Color.WHITE, Vector3.ZERO, Vector3(0, 0, 45), false)
	# 45° gekippt: Spitze und Bodenecken 0.2·(sin 45° + 2·sin 45°) hoch, die
	# AABB-Ecken des Prismas ergäben 0.4·√2 ≈ 0.566.
	var prisma_hoehe: float = (studio_skript.bild_rahmen(schraeg, Vector3(0, 0, 4))[2] as Vector2).y
	schraeg.free()
	_check(is_equal_approx(kasten_ohne.x, 0.4)
		and is_equal_approx(kasten.x, 0.4 + 2.0 * d) and absf(prisma_hoehe - 0.6 * sin(PI / 4.0)) < 0.002,
		"Icon-Rahmen misst genau: Kasten mit Kontur %.3f (0.4 + 2×Kontur), ohne %.3f, Prisma %.3f" % [kasten.x, kasten_ohne.x, prisma_hoehe])
	namen.clear()
	unterschriften.clear()
	for id in MaterialLibrary.MATERIALS:
		var n: Node3D = vorrat.material_bauen(id)
		namen.append(String(id))
		unterschriften.append(_icon_unterschrift(n))
		n.free()
	gleich = _alle_verschieden(namen, unterschriften)
	_check(gleich == "", "jedes Material hat ein eigenes Icon%s" % ("" if gleich == "" else ", gleich: " + gleich))
	var stufen_farben := {}
	for f in vorrat.ERZ_FARBE:
		stufen_farben[Stil3D.farbe(f).to_html()] = true
	_check(stufen_farben.size() == 5 and vorrat.ERZ_FARBE[0] != "eisen",
		"Erz-Adern in fünf kräftigen Stufenfarben (Eisen nicht mehr grau auf grau)")
	# Rahmen im Kamerablick: die Armbrust (schräg in die Tiefe) passt ganz ins Bild.
	var armbrust: Node3D = icons.bauen(ItemLibrary.get_base(&"armbrust"))
	root.add_child(armbrust)
	var blick := Vector3(1.2, 0.7, 4.0)
	var rahmen: Array = studio_skript.bild_rahmen(armbrust, blick)
	var basis := Basis.looking_at(-blick, Vector3.UP)
	var aussen := 0.0
	for knoten in armbrust.find_children("*", "MeshInstance3D", true, false):
		var mi := knoten as MeshInstance3D
		var a := mi.get_aabb()
		for i in 8:
			var w: Vector3 = mi.global_transform * a.get_endpoint(i) - (rahmen[0] as Vector3)
			aussen = maxf(aussen, maxf(absf(w.dot(basis.x)), absf(w.dot(basis.y))))
	var bild := float(rahmen[1]) * float(armbrust.get_meta("icon_rand"))
	_check(aussen * 2.0 <= bild * 1.02, "Armbrust: Bildausschnitt fasst die ganze Waffe (%.2f ≤ %.2f)" % [aussen * 2.0, bild])
	armbrust.queue_free()
	await _bilder(1)
	# Mipmaps nur für Item-Icons; Anzeige weich gefiltert.
	_check(studio_skript.mit_mipmaps("item|schwert") and studio_skript.mit_mipmaps("trank|heiltrank")
		and studio_skript.mit_mipmaps("material|eisenerz") and studio_skript.mit_mipmaps("biom|1")
		and not studio_skript.mit_mipmaps("klotz|x") and not studio_skript.mit_mipmaps("held|Lyra|3"),
		"Mipmaps für Item-Icons, nicht für Klötze und Porträts")
	# Porträts enden am Rundrahmen; Helm und Hut dürfen oben hinausragen.
	var voll := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	voll.fill(Color.WHITE)
	var rund: Image = studio_skript.beschnitten(voll)
	_check(rund.get_pixel(64, 64).a > 0.5 and rund.get_pixel(64, 1).a > 0.5
		and rund.get_pixel(1, 126).a < 0.5 and rund.get_pixel(126, 126).a < 0.5
		and rund.get_pixel(1, 64 - 30).a < 0.5,
		"Porträt: Ecken frei, Mitte und Scheitel bleiben")
	var probe := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	var icon: TextureRect = holz.icon(probe, 32)
	_check(icon.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		and holz.ICON_FILTER_KNOPF == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,
		"Icon-Bilder weich verkleinert, Knöpfe mit Icon ebenso")
	# „nearest“ (0) ließ bei 1,38facher Vergrößerung Pixelzeilen der Schrift
	# ausfallen (i ohne Punkt, angeschnittene Ziffern).
	_check(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")) == 1,
		"Oberfläche glatt gefiltert: Schrift bleibt in jeder Fenstergröße ganz")
	icon.free()


func _test_kulisse() -> void:
	print("Grafik-Paket 5: Menü-Kulisse gedrosselt, Filmic wie Dungeon/Kampf:")
	_check(not Stil3D.bild_faellig(0.02, 30.0) and Stil3D.bild_faellig(0.034, 30.0)
		and Stil3D.bild_faellig(0.07, 15.0) and not Stil3D.bild_faellig(0.05, 15.0), "bild_faellig: Takt nach Bildrate")
	var kulisse_skript = load("res://scripts/stil3d/menue_kulisse.gd")
	for ruhig in [false, true]:
		var k: Control = kulisse_skript.new(&"lager", ruhig)
		var envs := k.find_children("*", "WorldEnvironment", true, false)
		var vp: SubViewport = k.find_children("*", "SubViewport", true, false)[0]
		var behaelter: SubViewportContainer = vp.get_parent()
		_check(not envs.is_empty() and (envs[0] as WorldEnvironment).environment.tonemap_mode == Environment.TONE_MAPPER_FILMIC,
			"Kulisse (ruhig=%s): Filmic wie Dungeon/Kampf" % ruhig)
		_check(k._rate == (kulisse_skript.BILDRATE_RUHIG if ruhig else kulisse_skript.BILDRATE)
			and behaelter.stretch_shrink == (2 if ruhig else 1), "Kulisse (ruhig=%s): Bildrate und Auflösung gedrosselt" % ruhig)
		_check(not ruhig or behaelter.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR,
			"Kulisse (ruhig=%s): halbe Auflösung weich gefiltert, keine Pixeltreppen" % ruhig)
		k.free()
	var studio_licht := Node.new()
	PortraitStudio.licht_aufbauen(studio_licht)
	var env: Environment = (studio_licht.get_child(0) as WorldEnvironment).environment
	_check(env.tonemap_mode == Environment.TONE_MAPPER_FILMIC, "Porträts/Vorschau: dieselbe Filmic-Umgebung")
	studio_licht.free()
	var rand := PortraitStudio.randlicht()
	_check(rand.light_energy > 1.0 and rand.light_color == Stil3D.farbe("stern"), "Icons: kühles Randlicht")
	rand.free()


## Relativer Leuchtwert (WCAG) und Kontrastverhältnis zweier Farben.
func _leuchtwert(c: Color) -> float:
	var kanal := func(v: float) -> float:
		return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * kanal.call(c.r) + 0.7152 * kanal.call(c.g) + 0.0722 * kanal.call(c.b)


func _kontrast(a: Color, b: Color) -> float:
	var la := _leuchtwert(a)
	var lb := _leuchtwert(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _test_reste_paket5() -> void:
	print("Rest Paket 5: Sieg-Liste, Icon-Cache, Farbquelle, Tooltips, Holz parallel:")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var holz = load("res://scripts/ui/ui_holz.gd")
	var bildschirm = load("res://scripts/ui/bildschirm.gd")
	var studio_skript = load("res://scripts/stil3d/portrait_studio.gd")

	# Eine Farbquelle: keine eigenen Farbwerte mehr in den Szenen (nur die
	# Deckkraft-Stufen in UiTheme und durchsichtiges Schwarz sind erlaubt).
	var regex := RegEx.create_from_string("Color\\(\\s*[0-9\"]")
	var fremde: Array[String] = []
	for datei in DirAccess.get_files_at("res://scripts/ui"):
		if not datei.ends_with(".gd"):
			continue
		var zeilen := FileAccess.get_file_as_string("res://scripts/ui/" + datei).split("\n")
		for i in zeilen.size():
			var zeile: String = zeilen[i]
			if regex.search(zeile) == null or zeile.contains("Color(0, 0, 0, 0)"):
				continue
			if datei == "ui_theme.gd" and zeile.begins_with("const ") and zeile.contains("Color(1, 1, 1, "):
				continue
			fremde.append("%s:%d" % [datei, i + 1])
	_check(fremde.is_empty(), "Szenen färben nur über Stil3D.PAL/UiTheme %s" % [fremde])
	var holz_farbe: Color = Stil3D.PAL["ui_holz"]
	var rollen := {"GUT": ui_theme.GUT, "SCHLECHT": ui_theme.SCHLECHT, "INFO": ui_theme.INFO,
		"WERKSTOFF": ui_theme.WERKSTOFF, "BELOHNUNG": ui_theme.BELOHNUNG, "ACHTUNG": ui_theme.ACHTUNG}
	for name in rollen:
		_check(_kontrast(rollen[name], holz_farbe) >= 4.5, "Textrolle %s: Kontrast %.1f:1 auf dem Holz" % [
			name, _kontrast(rollen[name], holz_farbe)])
	var nebentext: Color = holz_farbe.lerp(ui_theme.TEXT, ui_theme.BLASS.a)
	_check(_kontrast(nebentext, holz_farbe) >= 4.5, "Nebentext (BLASS) ≥ 4,5:1 (%.1f:1)" % _kontrast(nebentext, holz_farbe))
	_check(ui_theme.GUT == Stil3D.PAL["ui_gut"] and ui_theme.INFO == Stil3D.PAL["ui_info"], "Textrollen sind PAL-Einträge")

	# Holz-Texturen: parallel gemalt = genau dasselbe Bild wie einzeln.
	for art in ["knopf", "pergament", "tafel_aktiv"]:
		var einzeln: Image = holz._malen(holz.ARTEN[art])
		_check(einzeln.get_data() == holz.bild(art).get_data(), "%s: parallel gemalt wie einzeln" % art)

	# Sieg-Fenster: viel Beute scrollt, „Weiter“ bleibt im Bild.
	var szene := Control.new()
	szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(szene)
	var fenster: Dictionary = bildschirm.fenster(szene)
	var seite := VBoxContainer.new()
	seite.add_theme_constant_override("separation", 16)
	(fenster["tafel"] as PanelContainer).add_child(seite)
	seite.add_child(bildschirm.fenster_titel("Sieg!"))
	for i in 60:
		var zeile := Label.new()
		zeile.text = "Gegenstand %d (Selten) — Taschen voll (300/300), wartet" % i
		seite.add_child(zeile)
	var liste: ScrollContainer = bildschirm.liste_einbauen(seite)
	var weiter := Button.new()
	weiter.text = "Weiter"
	seite.add_child(weiter)
	await _bilder(4)
	var bild := szene.get_viewport_rect()
	_check(liste.get_parent() == seite and seite.get_child(1) == liste and liste.liste.get_child_count() == 60,
		"Beute-Zeilen liegen in der Liste zwischen Titel und Knopf")
	_check(liste.laeuft_ueber() and liste.focus_mode == Control.FOCUS_ALL, "60 Zeilen: Liste scrollt, per Tastatur erreichbar")
	_check(bild.encloses(weiter.get_global_rect()) and bild.encloses((fenster["tafel"] as Control).get_global_rect()),
		"„Weiter“ und das ganze Fenster bleiben im Bild (%s)" % weiter.get_global_rect())
	liste.grab_focus()
	var ab := InputEventAction.new()
	ab.action = &"ui_down"
	ab.pressed = true
	liste._gui_input(ab)
	_check(liste.scroll_vertical > 0, "S scrollt die fokussierte Liste")
	# Stick: ein Ausschlag scrollt einen Schritt, auch wenn er als mehrere
	# Achsen-Ereignisse im selben Bild ankommt (Settings.richtung_gedrueckt).
	# Zugestellt über das Fenster, wie vom Gamepad.
	var vor_stick: int = liste.scroll_vertical
	for wert in [0.6, 1.0]:
		Input.parse_input_event(_stick_y(wert))
	Input.flush_buffered_events()
	_check(liste.scroll_vertical - vor_stick == liste.SCHRITT,
		"Stick nach unten, zwei Achsen-Ereignisse im selben Bild: ein Schritt (%d px)" % (liste.scroll_vertical - vor_stick))
	Input.parse_input_event(_stick_y(0.0))  # Stick wieder in Ruhe
	Input.flush_buffered_events()
	szene.queue_free()
	await _bilder(1)
	var szene2 := Control.new()
	szene2.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(szene2)
	var fenster2: Dictionary = bildschirm.fenster(szene2)
	var seite2 := VBoxContainer.new()
	(fenster2["tafel"] as PanelContainer).add_child(seite2)
	seite2.add_child(bildschirm.fenster_titel("Sieg!"))
	var kurz := Label.new()
	kurz.text = "+12 Gold"
	seite2.add_child(kurz)
	var liste2: ScrollContainer = bildschirm.liste_einbauen(seite2)
	await _bilder(4)
	_check(not liste2.laeuft_ueber() and liste2.focus_mode == Control.FOCUS_NONE
		and is_equal_approx(liste2.custom_minimum_size.y, liste2.liste.get_combined_minimum_size().y),
		"wenig Beute: Liste so hoch wie ihr Inhalt, kein Fokus-Halt")
	szene2.queue_free()
	await _bilder(1)

	# Szenenübergreifender Icon-Cache: begrenzt, nur Icons (keine Porträts).
	_check(studio_skript.ist_geteilt("trank|heiltrank") and studio_skript.ist_geteilt("item|schwert")
		and studio_skript.ist_geteilt("biom|2") and not studio_skript.ist_geteilt("held|Lyra|3"),
		"geteilt werden Icons, keine Figuren-Porträts")
	var tex := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	studio_skript._merken("trank|probe", tex)
	var studio: Node = studio_skript.new()
	root.add_child(studio)
	var gebaut := [false]
	var zurueck: Texture2D = studio.textur("trank|probe", func() -> Node3D:
		gebaut[0] = true
		return Node3D.new())
	_check(zurueck == tex and not gebaut[0], "neues Studio (nächster Szenenbesuch) nimmt das fertige Icon, baut nichts")
	studio.queue_free()
	for i in studio_skript.GETEILT_MAX + 5:
		studio_skript._merken("material|probe%d" % i, tex)
	_check(studio_skript.geteilt_anzahl() == studio_skript.GETEILT_MAX
		and not studio_skript._geteilt.has("trank|probe") and not studio_skript._geteilt.has("material|probe0")
		and studio_skript._geteilt.has("material|probe%d" % (studio_skript.GETEILT_MAX + 4)),
		"Speicher begrenzt: höchstens %d Icons, die ältesten fallen heraus" % studio_skript.GETEILT_MAX)
	studio_skript._geteilt.clear()
	await _bilder(1)

	# Pergament-Tooltip: lange Texte werden umbrochen.
	ui_theme.get_theme()
	var schrift: Font = ThemeDB.fallback_font
	var lang := "Speichert eine Kopie dieses Baus im Rezeptbuch — so kannst du im Slot weiterbasteln und später zurücktauschen."
	var umbrochen: String = ui_theme.umbrechen(lang, schrift, 14, ui_theme.TOOLTIP_BREITE)
	var breit_ok := true
	for zeile in umbrochen.split("\n"):
		if schrift.get_string_size(zeile, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x > ui_theme.TOOLTIP_BREITE:
			breit_ok = false
	_check(umbrochen.split("\n").size() >= 2 and breit_ok and umbrochen.replace("\n", " ") == lang,
		"Umbruch: mehrere Zeilen, keine breiter als %d px, kein Wort verloren" % int(ui_theme.TOOLTIP_BREITE))
	var tip := Label.new()
	tip.theme_type_variation = &"TooltipLabel"
	tip.text = lang
	root.add_child(tip)
	_check(tip.text.contains("\n"), "Tooltip-Label wird beim Einhängen umbrochen")
	var normal := Label.new()
	normal.text = lang
	root.add_child(normal)
	_check(not normal.text.contains("\n"), "normale Labels bleiben unberührt")
	tip.queue_free()
	normal.queue_free()
	await _bilder(1)


## HoehenListe an ihren Kippstellen: ein Text, der je nach Breite in eine oder
## zwei Zeilen passt, und Inhalte knapp unter und über der Höchsthöhe, dazu ein
## umbrechender Text außerhalb der Liste, bei allen Größen der Oberfläche. Jede
## kommt mit wenigen Schritten zur Ruhe. Bis 2026-12-22 schaukelten sich Breite
## und Höhe endlos auf (Absturz im Sieg-Fenster).
func _test_liste_kommt_zur_ruhe() -> void:
	print("Scroll-Liste kommt an den Kippstellen zur Ruhe:")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var breite := int(ThemeDB.fallback_font.get_string_size(KIPP_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, ui_theme.SCHRIFT_TEXT).x)
	var faktor_vorher := root.content_scale_factor
	var bild_vorher := root.size
	root.size = Vector2i(1280, 720)
	for groesse: float in [1.0, 1.15, 1.3]:
		root.content_scale_factor = groesse
		await _bilder(2)
		var probe := _kipp_fenster(breite + 30, 120)
		await _bilder(3)
		var grenze := int(probe["liste"].hoechsthoehe())
		probe["szene"].queue_free()
		# [Zeilenbreite, Füllhöhe, Seitenwechsel, Text unter der Liste]. Beim
		# Wechsel kommt die Liste erst nach einer breiteren Seite ins Bild.
		var faelle: Array = []
		for b in range(breite - 24, breite + 25, 4):
			for wechsel: bool in [false, true]:
				faelle.append([b, 120, wechsel, false])
				faelle.append([b, 120, wechsel, true])
		# Bei breite - 28 bricht der Text unter der Liste nur ohne Balken um: Der
		# Balken macht das Fenster breiter und damit die Höchsthöhe größer.
		for b in [breite - 28, breite - 6, breite + 6]:
			for h in range(grenze - 76, grenze + 13, 8):
				faelle.append([b, h, false, true])
				faelle.append([b, h, true, true])
		var meiste := 0
		var gescrollt := 0
		var gehalten := 0
		var fehler: Array[String] = []
		for fall: Array in faelle:
			var f := _kipp_fenster(fall[0], fall[1], fall[3], breite + 60 if fall[2] else 0)
			await _bilder(3)
			if fall[2]:
				(f["davor"] as Control).visible = false
				(f["seite"] as Control).visible = true
				await _bilder(3)
			var bis_hier: int = f["schritte"][0]
			await _bilder(2)
			var liste: ScrollContainer = f["liste"]
			var schritte: int = f["schritte"][0]
			meiste = maxi(meiste, schritte)
			gescrollt += 1 if liste.laeuft_ueber() else 0
			gehalten += 1 if liste._grenze_an < INF else 0
			var was := _liste_maengel(f)
			if schritte > liste.SCHRITTE_JE_BILD or schritte != bis_hier:
				was += " keine Ruhe (%d)" % schritte
			if not was.is_empty():
				fehler.append("%d×%d %s:%s" % [fall[0], fall[1], "nach Wechsel" if fall[2] else "frisch", was])
			f["szene"].queue_free()
		_check(fehler.is_empty() and gescrollt >= 4 and gescrollt <= faelle.size() - 20,
			"%d %%: %d Größen, höchstens %d Anpassungen, %d mit Balken, davon %d gehalten %s"
			% [roundi(groesse * 100.0), faelle.size(), meiste, gescrollt, gehalten, fehler.slice(0, 4)])
	root.content_scale_factor = faktor_vorher
	root.size = bild_vorher
	await _bilder(2)
	await _test_liste_waechst_und_schrumpft()
	await _test_liste_sicherung()


const KIPP_TEXT := "Neuer Klotz: Blitz — trifft das Ziel und springt auf einen zweiten Gegner über"


## Fenster mit einer Liste (Füllfläche und umbrechender Text), auf Wunsch mit
## demselben Text darunter (aussen) und hinter einer Seite "davor" dieser Breite.
## "schritte" zählt die Änderungen ihrer Mindestgröße.
func _kipp_fenster(breite: int, hoehe: int, aussen := true, davor := 0) -> Dictionary:
	var bildschirm = load("res://scripts/ui/bildschirm.gd")
	var szene := Control.new()
	szene.theme = load("res://scripts/ui/ui_theme.gd").get_theme()
	szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(szene)
	var fenster: Dictionary = bildschirm.fenster(szene)
	var seite := VBoxContainer.new()
	(fenster["tafel"] as PanelContainer).add_child(seite)
	var erste := Control.new()
	erste.custom_minimum_size = Vector2(davor, 300)
	erste.visible = davor > 0
	(fenster["tafel"] as PanelContainer).add_child(erste)
	seite.visible = davor == 0
	seite.add_child(bildschirm.fenster_titel("Aufstieg"))
	var block := Control.new()
	block.custom_minimum_size = Vector2(breite, hoehe)
	seite.add_child(block)
	var texte: Array[Label] = []
	var liste: ScrollContainer = null
	for i in 2 if aussen else 1:
		var label := Label.new()
		label.text = KIPP_TEXT
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		seite.add_child(label)
		texte.append(label)
		if i == 0:
			liste = bildschirm.liste_einbauen(seite)
	var schritte := [0]
	liste.minimum_size_changed.connect(func() -> void:
		schritte[0] += 1
		if schritte[0] == 400:  # sonst hinge der Test hier fest
			for label in texte:
				label.text = "")
	return {"szene": szene, "tafel": fenster["tafel"], "seite": seite, "liste": liste, "texte": texte,
		"block": block, "schritte": schritte, "davor": erste}


## Balken und sein Platz genau bei Überlauf, sonst steht der ganze Inhalt da;
## kein Text abgeschnitten, das Fenster im Bild. Leer, wenn alles stimmt.
func _liste_maengel(f: Dictionary) -> String:
	var liste: ScrollContainer = f["liste"]
	var was := ""
	var ueber: bool = liste.laeuft_ueber()
	var inhalt: float = liste.liste.get_combined_minimum_size().y
	if liste.get_v_scroll_bar().visible != ueber:
		was += " Balken %s bei Überlauf %s" % [not ueber, ueber]
	if (liste._rand.get_theme_constant("margin_right") > liste.POLSTER) != ueber:
		was += " Balkenplatz falsch"
	if not ueber and inhalt > liste.size.y + 0.5:
		was += " Inhalt %d in %d" % [int(inhalt), int(liste.size.y)]
	for label: Label in f["texte"]:
		if is_instance_valid(label) and label.is_visible_in_tree() and label.size.y + 0.5 < label.get_minimum_size().y:
			was += " Text abgeschnitten"
	if not root.get_visible_rect().encloses((f["tafel"] as Control).get_global_rect()):
		was += " Fenster ragt hinaus"
	return was


## Zeilen kommen dazu, gehen weg, die Seite wechselt; der Fokus scrollt mit.
func _test_liste_waechst_und_schrumpft() -> void:
	var f := _kipp_fenster(500, 100)
	var liste: ScrollContainer = f["liste"]
	await _bilder(3)
	var klein := liste.size.y
	_check(not liste.laeuft_ueber() and _liste_maengel(f).is_empty(), "kurze Liste: kein Balken%s" % _liste_maengel(f))
	var knoepfe: Array[Button] = []
	for i in 30:
		var knopf := Button.new()
		knopf.text = "Zeile %d" % i
		liste.liste.add_child(knopf)
		knoepfe.append(knopf)
	await _bilder(3)
	_check(liste.laeuft_ueber() and _liste_maengel(f).is_empty(), "30 Zeilen dazu: Balken da%s" % _liste_maengel(f))
	knoepfe[29].grab_focus()
	await _bilder(2)
	_check(liste.get_global_rect().grow(1.0).encloses(knoepfe[29].get_global_rect()) and liste.scroll_vertical > 0,
		"der Fokus auf der letzten Zeile scrollt sie ins Bild")
	knoepfe[0].grab_focus()
	await _bilder(2)
	_check(liste.get_global_rect().grow(1.0).encloses(knoepfe[0].get_global_rect()), "und zurück zur ersten")
	(f["seite"] as Control).visible = false
	await _bilder(2)
	(f["seite"] as Control).visible = true
	await _bilder(2)
	_check(liste.laeuft_ueber() and _liste_maengel(f).is_empty(), "Seite weg und wieder da: wie vorher%s" % _liste_maengel(f))
	for knopf in knoepfe:
		knopf.queue_free()
	await _bilder(3)
	_check(not liste.laeuft_ueber() and is_equal_approx(liste.size.y, klein) and _liste_maengel(f).is_empty(),
		"Zeilen wieder weg: so hoch wie am Anfang (%d px), Balken und sein Platz weg%s" % [int(liste.size.y), _liste_maengel(f)])
	f["szene"].queue_free()
	await _bilder(1)


## Inhalt, der auf jede Änderung der Liste selbst die Höhe wechselt: Nach
## SCHRITTE_JE_BILD Anpassungen bleibt die größere Höhe stehen.
func _test_liste_sicherung() -> void:
	var f := _kipp_fenster(500, 100)
	var liste: ScrollContainer = f["liste"]
	var block: Control = f["block"]
	await _bilder(3)
	var rufe := [0]
	liste.minimum_size_changed.connect(func() -> void:
		rufe[0] += 1
		if rufe[0] < 400:
			block.custom_minimum_size.y = 100.0 if block.custom_minimum_size.y > 125.0 else 150.0)
	block.custom_minimum_size.y = 150.0
	var gross: float = liste.liste.get_combined_minimum_size().y
	await _bilder(3)
	_check(rufe[0] <= liste.SCHRITTE_JE_BILD + 2 and is_equal_approx(liste.size.y, gross),
		"Sicherung: nach %d Anpassungen ist Schluss, die größere Höhe bleibt (%d px)" % [rufe[0], int(liste.size.y)])
	f["szene"].queue_free()
	await _bilder(1)


## Achsen-Ereignis des linken Sticks, hoch/runter (ui_up/ui_down).
func _stick_y(wert: float) -> InputEventJoypadMotion:
	var ev := InputEventJoypadMotion.new()
	ev.axis = JOY_AXIS_LEFT_Y
	ev.axis_value = wert
	return ev


## Texte der Marken eines Marken-Controls, mit Komma verbunden.
func _marken_text(pz: Variant, marken: Control) -> String:
	return ", ".join(pz.marken_texte(marken))


## Party-Zustand außerhalb des Kampfs: EIN Baustein für Dungeon-HUD, Inventar-
## Heldenleiste, Portal-Fenster und Rastlager. Seit HP, MP und
## Brand/Gift/Blutung über den Kampf hinaus bleiben, müssen alle Bildschirme
## dasselbe zeigen — mit den Namen und Farben des Kampfs.
func _test_party_zustand() -> void:
	print("PartyZustand: Textzeile, bleibende Leiden, Marken und MP-Balken:")
	var pz = load("res://scripts/ui/party_zustand.gd")
	_check(pz != null, "Baustein scripts/ui/party_zustand.gd lädt")
	if pz == null:
		return
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var effekte = load("res://scripts/stil3d/kampf_effekte.gd")
	var party: Array[Combatant] = TestContent.make_party()
	var held: Combatant = party[0]
	held.level = 12
	held.max_hp = 60
	held.hp = 45
	held.max_mp = 20
	held.mp = 12
	held.stat_points = 0
	held.skill_points = 0
	Loc.set_language("de")

	# Textzeile: Name, Level, HP, MP — Leiden nur, wenn welche da sind.
	_check(pz.zeile(held) == "Aldric L12 · 45/60 HP · 12/20 MP", "gesunder Held: „%s“" % pz.zeile(held))
	held.add_status(Enums.Status.ATK_UP, 3, 20)
	_check(pz.leiden(held).is_empty() and pz.zeile(held) == "Aldric L12 · 45/60 HP · 12/20 MP",
		"Stärkung endet mit dem Kampf und steht nicht in der Zeile")
	held.add_status(Enums.Status.POISON_DOT, -1, 3)
	_check(pz.zeile(held) == "Aldric L12 · 45/60 HP · 12/20 MP · Gift ×3", "vergiftet: „%s“" % pz.zeile(held))
	held.add_status(Enums.Status.BURN, -1, 2)
	_check(pz.zeile(held) == "Aldric L12 · 45/60 HP · 12/20 MP · Brand ×2, Gift ×3",
		"mehrere Leiden in fester Reihenfolge (Brand, Gift, Blutung), egal was zuerst kam")
	var liste: Array = pz.leiden(held)
	_check(liste.size() == 2 and liste[0]["status"] == Enums.Status.BURN and liste[0]["stacks"] == 2
		and liste[1]["status"] == Enums.Status.POISON_DOT and liste[1]["stacks"] == 3,
		"Leiden-Liste: Status und Stacks")
	_check(liste[1]["text"] == Battle.status_label(held.get_status(Enums.Status.POISON_DOT))
		and liste[1]["name"] == Battle.status_display_name(Enums.Status.POISON_DOT)
		and liste[1]["kurz"] == "Gi ×3" and liste[1]["kuerzel"] == "Gi"
		and liste[1]["farbe"] == pz.farbe(Enums.Status.POISON_DOT),
		"Leiden-Liste: Name und Stack-Zahl wie im Kampf (Battle.status_label), dazu Kürzel und Farbe")
	# Der Kampf hängt am Träger den gedeckelten Schaden an (3 % von 60 HP = 2):
	# „/Zug“ passt außerhalb des Kampfs nicht, die Liste nennt nur die Stacks.
	var im_kampf := Battle.status_label(held.get_status(Enums.Status.POISON_DOT), held)
	_check(im_kampf == "Gift ×3 (2/Zug)" and liste[1]["text"] == "Gift ×3",
		"im Kampf „%s“, außerhalb ohne den Schaden je Zug („%s“)" % [im_kampf, liste[1]["text"]])
	_check(pz.leiden_text(held) == "Brand ×2, Gift ×3" and pz.leiden_text(held, true) == "Br ×2, Gi ×3",
		"Leiden als Text, lang und als Kürzel")
	Loc.set_language("en")
	_check(pz.zeile(held) == "Aldric L12 · 45/60 HP · 12/20 MP · Burn ×2, Poison ×3",
		"englisch: „%s“" % pz.zeile(held))
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		var kuerzel := {}
		for status in Combatant.BLEIBENDE_DOTS:
			kuerzel[pz.kuerzel(status)] = true
		_check(kuerzel.size() == Combatant.BLEIBENDE_DOTS.size(),
			"Kürzel eindeutig (%s): %s" % [sprache, ", ".join(kuerzel.keys())])
	Loc.set_language("de")

	# Farben: aus der Palette, je Leiden eine eigene, dieselben wie die Funken im Kampf.
	var palette: Array = Stil3D.PAL.values() + Stil3D.ELEMENT_FARBEN.values()
	var farben := {}
	var in_palette := true
	for status in Combatant.BLEIBENDE_DOTS:
		var farbe: Color = pz.farbe(status)
		farben[farbe] = true
		in_palette = in_palette and farbe in palette
	_check(in_palette and farben.size() == Combatant.BLEIBENDE_DOTS.size(), "je Leiden eine eigene Palettenfarbe")
	_check(pz.farbe(Enums.Status.BURN) == effekte.ELEMENT_FARBEN[Enums.Element.FIRE]
		and pz.farbe(Enums.Status.POISON_DOT) == effekte.ELEMENT_FARBEN[Enums.Element.POISON]
		and pz.farbe(Enums.Status.BLEED) == effekte.BLUT_FARBE, "Leiden-Farben = Farben der Kampf-Effekte")

	# Offene Punkte: eigener Text, in der Zeile nur auf Wunsch.
	_check(pz.offene_punkte(held) == 0 and pz.punkte_text(held) == "", "keine offenen Punkte: leerer Text")
	held.stat_points = 3
	held.skill_points = 1
	_check(pz.offene_punkte(held) == 4 and pz.punkte_text(held) == "frei: 3 Statuspunkte, 1 Skillpunkt",
		"offene Punkte: „%s“" % pz.punkte_text(held))
	_check(pz.zeile(held, true) == pz.zeile(held) + " · frei: 3 Statuspunkte, 1 Skillpunkt"
		and not pz.zeile(held).contains("Statuspunkt"), "Punkte stehen nur auf Wunsch in der Zeile")

	# Mehrere Helden, auch Koop-Gäste; Gefallene sachlich benannt.
	party[1].set_meta(&"guest_peer", 7)
	var gemischt: Array = [held, party[1]]
	var zeilen: Array = pz.zeilen(party)
	_check(zeilen.size() == 4 and zeilen[0] == pz.zeile(held) and zeilen[1] == pz.zeile(party[1])
		and String(zeilen[1]).begins_with("Mira L") and pz.zeilen(gemischt).size() == 2
		and pz.zeilen(party, true)[0] == pz.zeile(held, true), "Zeilen für die ganze Party, Gast-Held eingeschlossen")
	held.hp = 0
	_check(pz.zeile(held) == "Aldric L12 · gefallen" and pz.gefallen_text() == "gefallen" and pz.leiden(held).is_empty(),
		"Gefallener: „%s“, ohne Leiden" % pz.zeile(held))
	Loc.set_language("en")
	_check(pz.zeile(held) == "Aldric L12 · fallen" and pz.gefallen_text() == "fallen",
		"Gefallener englisch: „%s“" % pz.zeile(held))
	Loc.set_language("de")
	held.hp = 45

	# Marken: Kürzel + Stack-Zahl in der Farbe des Leidens, nur bei Änderung neu.
	held.statuses.clear()
	var marken: Control = pz.marken()
	root.add_child(marken)
	_check(not pz.marken_setzen(marken, held) and not marken.visible and marken.get_child_count() == 0
		and pz.marken_aufbauten(marken) == 0, "gesund: keine Marke, nichts gebaut, Reihe unsichtbar")
	held.add_status(Enums.Status.POISON_DOT, -1, 3)
	_check(pz.marken_setzen(marken, held) and marken.visible and _marken_text(pz, marken) == "Gi ×3",
		"Gift ×3: eine Marke „%s“" % _marken_text(pz, marken))
	var erste: Node = marken.get_child(0)
	var neu := 0
	for i in 10:
		if pz.marken_setzen(marken, held):
			neu += 1
	_check(neu == 0 and pz.marken_aufbauten(marken) == 1 and marken.get_child(0) == erste,
		"10 Bilder ohne Änderung: kein Neuaufbau")
	held.add_status(Enums.Status.POISON_DOT, -1, 2)
	held.add_status(Enums.Status.BLEED, -1, 4)
	_check(pz.marken_setzen(marken, held) and _marken_text(pz, marken) == "Gi ×5, Bl ×4"
		and pz.marken_aufbauten(marken) == 2, "mehr Stacks und neues Leiden: einmal neu, „%s“" % _marken_text(pz, marken))
	var rahmen := (marken.get_child(0) as Control).get_theme_stylebox("panel") as StyleBoxFlat
	_check(rahmen != null and rahmen.border_color == pz.farbe(Enums.Status.POISON_DOT)
		and marken.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Marke in der Farbe des Leidens, klick-durchlässig")
	# Beim Laufen halbiert sich der Brand (Battle.feld_tick): die Marke folgt.
	held.statuses.clear()
	held.add_status(Enums.Status.BURN, -1, 3)
	pz.marken_setzen(marken, held)
	Battle.feld_tick(held)
	_check(pz.marken_setzen(marken, held) and _marken_text(pz, marken) == "Br ×1", "Brand nach einem Lauf-Tick: „%s“" % _marken_text(pz, marken))
	Battle.feld_tick(held)
	_check(pz.marken_setzen(marken, held) and marken.get_child_count() == 0 and not marken.visible,
		"Brand erloschen: Marke weg, Reihe unsichtbar")
	held.add_status(Enums.Status.POISON_DOT, -1, 3)
	pz.marken_setzen(marken, held)
	held.hp = 0
	_check(pz.marken_setzen(marken, held) and marken.get_child_count() == 0 and not marken.visible, "Gefallener: keine Marken")
	held.hp = 45
	var lang: Control = pz.marken(false)
	root.add_child(lang)
	pz.marken_setzen(lang, held)
	_check(_marken_text(pz, lang) == "Gift ×3", "lange Marken: „%s“" % _marken_text(pz, lang))
	Loc.set_language("en")
	_check(pz.marken_setzen(lang, held) and _marken_text(pz, lang) == "Poison ×3", "Sprachwechsel baut die Marken neu")
	Loc.set_language("de")
	marken.queue_free()
	lang.queue_free()

	# Balken: MP in der Kampf-Farbe, schmaler als HP; Werte aus dem Helden.
	var hp: ProgressBar = pz.hp_balken()
	var mp: ProgressBar = pz.mp_balken()
	var kampf_balken: ProgressBar = kampf_ui.balken(14, kampf_ui.HP_GUT, true)
	root.add_child(hp)
	root.add_child(mp)
	held.mp = 12
	pz.balken_spiegeln(hp, mp, held)
	await _bilder(1)
	_check(mp.get_script() == kampf_balken.get_script() and hp.get_script() == kampf_balken.get_script(),
		"HP- und MP-Balken sind der Balken des Kampfs")
	_check((mp.get_theme_stylebox("fill") as StyleBoxFlat).bg_color == kampf_ui.MP_FARBE
		and mp.custom_minimum_size.y < hp.custom_minimum_size.y, "MP-Balken: Mana-Farbe, schmaler als der HP-Balken")
	var zahl := mp.get_child(0) as Label
	_check(is_equal_approx(mp.value, 12.0) and is_equal_approx(mp.max_value, 20.0) and is_equal_approx(hp.value, 45.0)
		and is_equal_approx(hp.max_value, 60.0) and zahl != null and zahl.visible and zahl.text == "12/20",
		"Balken spiegeln HP 45/60 und MP 12/20, Zahl sichtbar")
	held.hp = 10
	pz.balken_spiegeln(hp, null, held)
	_check((hp.get_theme_stylebox("fill") as StyleBoxFlat).bg_color == kampf_ui.HP_KRITISCH
		and is_equal_approx(mp.value, 12.0), "HP unter 25 %: Rot wie im Kampf; ohne MP-Balken bleibt der unberührt")
	var klein: ProgressBar = pz.mp_balken(4, false)
	_check(is_equal_approx(klein.custom_minimum_size.y, 4.0) and not (klein.get_child(0) as Label).visible,
		"kleiner MP-Balken ohne Zahl (Heldenleiste)")
	klein.free()
	kampf_balken.free()
	hp.queue_free()
	mp.queue_free()
	await _bilder(1)


## Tastendruck ohne Belegung, zugestellt wie von der Tastatur (über das
## Fenster, also auch an den Autoload Fokus): ab da gilt „zuletzt Taste“.
func _taste() -> void:
	for gedrueckt in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_F15
		ev.physical_keycode = KEY_F15
		ev.pressed = gedrueckt
		Input.parse_input_event(ev)
	Input.flush_buffered_events()


## Mausklick in die leere Bildecke: ab da gilt „zuletzt Maus“.
func _mausklick() -> void:
	for gedrueckt in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = Vector2(2, 2)
		ev.global_position = Vector2(2, 2)
		ev.pressed = gedrueckt
		Input.parse_input_event(ev)
	Input.flush_buffered_events()


## Wartet die Verzögerung der Fokus-Tafel ab (echte Zeit, wie die Tafel).
func _tafel_abwarten(ui_theme: Variant) -> void:
	await create_timer(ui_theme.FOKUS_TAFEL_VERZUG + 0.2, true, false, true).timeout
	await process_frame


## Die sichtbare Fokus-Tafel (null = keine).
func _fokus_tafel(ui_theme: Variant) -> PanelContainer:
	var ebene: Variant = ui_theme._tafel
	if not is_instance_valid(ebene) or (ebene as Node).is_queued_for_deletion() or not (ebene as CanvasLayer).visible:
		return null
	return (ebene as Node).get_child(0) as PanelContainer


func _tafel_text(ui_theme: Variant) -> String:
	var tafel := _fokus_tafel(ui_theme)
	if tafel == null:
		return ""
	return (tafel.get_child(0) as Label).text


## Fokus-Tafel (UiTheme): Wer mit Tasten bedient, sieht den Tooltip des
## fokussierten Elements als Pergament daneben — zentral für jedes Element,
## nicht je Bildschirm. Mit der Maus bleibt alles beim Maus-Tooltip. Die Tafel
## ist kein Fenster (kein Fokus, keine Maus, kein Knopf) und steht nicht im
## Bildschirmtext der KI-Brücke.
func _test_fokus_tafel() -> void:
	print("Fokus-Tafel: Tooltip bei Tastaturfokus:")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	var szene := Control.new()
	szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	szene.theme = ui_theme.get_theme()
	root.add_child(szene)
	var bild := root.get_visible_rect()
	var mit := Button.new()
	mit.text = "Feuerball (12 MP)"
	mit.position = Vector2(400, 300)
	szene.add_child(mit)
	var ohne := Button.new()
	ohne.text = "Angriff"
	ohne.position = Vector2(400, 360)
	szene.add_child(ohne)
	# Der Tooltip kommt erst NACH dem Einhängen (im Spiel der Normalfall).
	var tipp := "Bausteine: Zauber + Feuer\nKosten: 12 MP"
	mit.tooltip_text = tipp
	await _bilder(1)

	# Maus: Fokus per Klick oder Skript zeigt keine Tafel.
	_mausklick()
	mit.grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(mit.has_focus() and _fokus_tafel(ui_theme) == null, "letzte Eingabe Maus: keine Tafel")
	ohne.grab_focus()

	# Taste: Tafel nach kurzer Verzögerung, nicht im selben Bild.
	_taste()
	mit.grab_focus()
	await _bilder(1)
	_check(_fokus_tafel(ui_theme) == null, "Tafel erscheint nicht sofort (kurze Verzögerung)")
	await _tafel_abwarten(ui_theme)
	var tafel := _fokus_tafel(ui_theme)
	_check(tafel != null and _tafel_text(ui_theme) == tipp, "letzte Eingabe Taste: Tafel mit dem Tooltip-Text („%s“)"
		% _tafel_text(ui_theme).replace("\n", " · "))
	if tafel != null:
		var feld := tafel.get_global_rect()
		_check(bild.encloses(feld) and feld.size.x > 20.0 and feld.size.y > 20.0, "Tafel liegt im Bild (%s)" % feld)
		_check(not feld.intersects(mit.get_global_rect()), "Tafel verdeckt das fokussierte Element nicht")
		_check(feld.position.x >= mit.get_global_rect().end.x, "Platz rechts frei: Tafel steht rechts daneben")
		var thema: Theme = ui_theme.get_theme()
		var label := tafel.get_child(0) as Label
		_check(tafel.get_theme_stylebox("panel") == thema.get_stylebox("panel", "TooltipPanel")
			and label.get_theme_color("font_color") == thema.get_color("font_color", "TooltipLabel"),
			"dieselbe Pergament-Tafel wie der Maus-Tooltip (Pergament, Tinte)")
		# Kein Fenster: fängt weder Maus noch Fokus, enthält keinen Knopf.
		var ebene := tafel.get_parent()
		var harmlos := ebene is CanvasLayer and ebene.get_parent() == root and ebene.has_meta(ui_theme.FOKUS_TAFEL)
		for knoten in ebene.find_children("*", "Control", true, false):
			var c := knoten as Control
			harmlos = harmlos and c.focus_mode == Control.FOCUS_NONE and c.mouse_filter == Control.MOUSE_FILTER_IGNORE \
				and not c is BaseButton
		_check(harmlos, "Tafel ist kein Fenster: eigene Ebene, kein Fokus, keine Maus, kein Knopf")
		_check(mit.has_focus(), "der Fokus bleibt auf dem Element")
		var netz: Node = root.get_node(^"Fokus")
		var bester: BaseButton = netz.bester_knopf(root)
		_check(bester != null and szene.is_ancestor_of(bester), "Fokus-Netz wählt weiter einen Knopf der Szene")
		# fokus_einsperren eines Fensters: die Tafel wird nicht mit eingesperrt.
		var freigeben: Callable = ui_theme.fokus_einsperren(ohne)
		_check(not tafel.has_meta(ui_theme.FOKUS_EINGESPERRT) and tafel.focus_mode == Control.FOCUS_NONE,
			"fokus_einsperren lässt die Tafel in Ruhe")
		freigeben.call()

		# KI-Brücke: liest Tooltips selbst (Taste „details“), die Tafel nicht noch einmal.
		var ki: Node = (load("res://autoload/ki_bruecke.gd") as Script).new()
		root.add_child(ki)
		var ohne_details: String = ki._texte(szene)
		ki._details = true
		var mit_details: String = ki._texte(szene)
		_check(not ohne_details.contains("Bausteine") and mit_details.count("Bausteine") == 1,
			"KI-Brücke: Tafel nicht im Bildschirmtext, Tooltip mit „details“ genau einmal")
		ki.queue_free()

	# Fokus wandert zu einem Element ohne Tooltip: Tafel weg, keine neue.
	_taste()
	ohne.grab_focus()
	_check(_fokus_tafel(ui_theme) == null, "Fokus wandert weiter: Tafel sofort weg")
	await _tafel_abwarten(ui_theme)
	_check(_fokus_tafel(ui_theme) == null, "Element ohne Tooltip: keine Tafel")
	# Fokus wird abgegeben.
	mit.grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(_fokus_tafel(ui_theme) != null, "zurück auf dem Element: Tafel wieder da")
	mit.release_focus()
	_check(_fokus_tafel(ui_theme) == null, "Fokus abgegeben: Tafel weg")
	_check(not mit.focus_exited.is_connected(ui_theme.fokus_tafel_weg)
		and not mit.tree_exiting.is_connected(ui_theme.fokus_tafel_weg), "keine Verbindung bleibt am Element hängen")
	# Mausklick räumt die Tafel weg, auch wenn der Fokus bleibt.
	mit.grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(_fokus_tafel(ui_theme) != null, "Testaufbau: Tafel steht vor dem Mausklick")
	_mausklick()
	_check(mit.has_focus() and _fokus_tafel(ui_theme) == null, "Mausklick: Tafel weg, ab da gilt der Maus-Tooltip")
	# Auch die bewegte Maus zählt als Mausbedienung (wer nur das Inventar per
	# Taste öffnet und sonst mit der Maus spielt); eine Meldung ohne Weg nicht.
	_taste()
	ohne.grab_focus()
	mit.grab_focus()
	await _tafel_abwarten(ui_theme)
	var bewegung := InputEventMouseMotion.new()
	bewegung.position = Vector2(2, 2)
	bewegung.global_position = Vector2(2, 2)
	Input.parse_input_event(bewegung)
	Input.flush_buffered_events()
	_check(_fokus_tafel(ui_theme) != null, "Mausmeldung ohne Bewegung: Tafel bleibt")
	bewegung = bewegung.duplicate()
	bewegung.relative = Vector2(3, 0)
	Input.parse_input_event(bewegung)
	Input.flush_buffered_events()
	_check(_fokus_tafel(ui_theme) == null, "Maus bewegt: Tafel weg")
	ohne.grab_focus()
	mit.grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(_fokus_tafel(ui_theme) == null, "nach der Mausbewegung: Fokuswechsel ohne Taste zeigt keine Tafel")
	# Fokus kurz da und wieder weg: die verzögerte Tafel kommt nicht nach.
	_taste()
	ohne.grab_focus()
	mit.grab_focus()
	ohne.grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(_fokus_tafel(ui_theme) == null, "Fokus schon weitergewandert: keine verspätete Tafel")

	# Tooltip = Beschriftung (voller Name für Listenknöpfe): nur, wenn gekürzt.
	var ganz := Button.new()
	ganz.text = "Eintrag"
	ganz.tooltip_text = ganz.text
	ganz.position = Vector2(400, 420)
	szene.add_child(ganz)
	var gekuerzt := Button.new()
	gekuerzt.text = "Ein sehr langer Eintrag im Lexikon der Gegner"
	gekuerzt.tooltip_text = gekuerzt.text
	gekuerzt.clip_text = true
	gekuerzt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	gekuerzt.position = Vector2(400, 480)
	gekuerzt.size = Vector2(120, 32)
	szene.add_child(gekuerzt)
	await _bilder(1)
	ganz.grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(_fokus_tafel(ui_theme) == null, "Tooltip wiederholt nur die ganz lesbare Beschriftung: keine Tafel")
	gekuerzt.grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(_tafel_text(ui_theme).replace("\n", " ") == gekuerzt.text, "gekürzte Beschriftung: Tafel zeigt den vollen Text")

	# Langer Tooltip: umbrochen wie der Maus-Tooltip, am Bildrand im Bild.
	var lang := Button.new()
	lang.text = "Wirken"
	lang.tooltip_text = "Entfernt doppelte und unverträgliche Klötze und alles über der Sockelzahl. ".repeat(6).strip_edges()
	szene.add_child(lang)
	lang.position = Vector2(bild.size.x - 90.0, bild.size.y - 40.0)
	await _bilder(1)
	lang.grab_focus()
	await _tafel_abwarten(ui_theme)
	tafel = _fokus_tafel(ui_theme)
	_check(tafel != null and tafel.size.x <= ui_theme.TOOLTIP_BREITE + 60.0 and _tafel_text(ui_theme).count("\n") >= 3,
		"langer Tooltip bricht um (%d px breit)" % (int(tafel.size.x) if tafel else -1))
	if tafel != null:
		var feld := tafel.get_global_rect()
		_check(bild.encloses(feld) and not feld.intersects(lang.get_global_rect()),
			"Element in der Bildecke: Tafel im Bild und neben dem Element (%s)" % feld)
	# Das Element verschwindet (Neuaufbau einer Liste, Szenenwechsel).
	lang.queue_free()
	await _bilder(2)
	_check(_fokus_tafel(ui_theme) == null, "Element verschwindet: Tafel weg")
	gekuerzt.grab_focus()
	await _tafel_abwarten(ui_theme)
	_check(_fokus_tafel(ui_theme) != null, "Testaufbau: Tafel steht vor dem Szenenwechsel")
	szene.queue_free()
	await _bilder(2)
	_check(_fokus_tafel(ui_theme) == null and root.find_children("*", "CanvasLayer", false, false).filter(
		func(e: Node) -> bool: return e.has_meta(ui_theme.FOKUS_TAFEL)).is_empty(), "Szene weg: Tafel weg, nichts bleibt unter root")

	# Platzwahl (reine Rechnung): Bild 1280×720, Tafel 300×120.
	var gr := Vector2(300, 120)
	var b := Vector2(1280, 720)
	var bildflaeche := Rect2(Vector2.ZERO, b)
	var anker := Rect2(1030, 400, 230, 36)  # Knopf der Befehlsspalte am rechten Rand
	var stelle: Vector2 = ui_theme.tafel_stelle(anker, gr, b)
	_check(stelle.x + gr.x <= anker.position.x and bildflaeche.encloses(Rect2(stelle, gr)),
		"Element am rechten Rand: Tafel links daneben (%s)" % stelle)
	anker = Rect2(40, 690, 1200, 24)  # breite Zeile am unteren Rand
	stelle = ui_theme.tafel_stelle(anker, gr, b)
	_check(stelle.y + gr.y <= anker.position.y and bildflaeche.encloses(Rect2(stelle, gr)),
		"breite Zeile unten: Tafel darüber (%s)" % stelle)
	# Wunschseite und freizuhaltende Flächen (Gegnerreihe, Befehlsspalte).
	var reihe := Rect2(100, 100, 1100, 250)
	var spalte := Rect2(1020, 470, 244, 238)
	var frei: Array[Rect2] = [reihe, spalte]
	anker = Rect2(1068, 100, 132, 250)  # Gegner ganz rechts, über der Befehlsspalte
	stelle = ui_theme.tafel_stelle(anker, Vector2(300, 220), b, SIDE_BOTTOM, frei)
	var feld_gegner := Rect2(stelle, Vector2(300, 220))
	_check(stelle.y >= reihe.end.y and not feld_gegner.intersects(reihe) and not feld_gegner.intersects(spalte)
		and bildflaeche.encloses(feld_gegner), "Gegner rechts außen: Tafel darunter, neben der Befehlsspalte (%s)" % stelle)
	anker = Rect2(300, 100, 132, 250)
	stelle = ui_theme.tafel_stelle(anker, Vector2(300, 220), b, SIDE_BOTTOM, frei)
	_check(is_equal_approx(stelle.x + 150.0, anker.get_center().x) and stelle.y >= reihe.end.y,
		"Gegner in der Mitte: Tafel mittig darunter (%s)" % stelle)


# --- Größe der Oberfläche (Optionen) ----------------------------------------

## Bildhöhe und -breite bei 130 % in einem 1280×720-Fenster.
const BILD_GROSS := Vector2i(985, 554)
const BILD_NORMAL := Vector2i(1280, 720)


func _flaeche(groesse: Vector2i) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = groesse
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	return vp


func _test_ui_groesse() -> void:
	print("Größe der Oberfläche:")
	var kampf_ui: GDScript = load("res://scripts/ui/kampf_ui.gd")
	var bildschirm: GDScript = load("res://scripts/ui/bildschirm.gd")
	var ui_theme: GDScript = load("res://scripts/ui/ui_theme.gd")
	var fokus_vorher := root.gui_get_focus_owner()
	if fokus_vorher != null:
		fokus_vorher.release_focus()

	for groesse: Vector2i in [BILD_NORMAL, BILD_GROSS]:
		var gross := groesse == BILD_GROSS
		var vp := _flaeche(groesse)
		var reihe: HBoxContainer = kampf_ui.HeldenReihe.new()
		reihe.add_theme_constant_override("separation", 10)
		var befehle := Control.new()
		befehle.custom_minimum_size = Vector2(270, 0)
		reihe.befehle = befehle
		vp.add_child(befehle)
		vp.add_child(reihe)
		var plaetze: Array[Control] = []
		for name in ["Aldric", "Mira", "Talin", "Runa"]:
			var platz := Control.new()
			plaetze.append(platz)
			reihe.add_child(kampf_ui.party_karte(platz, name)["spalte"])
		await _bilder(3)
		var soll: Vector2 = kampf_ui.HELD_PLATZ
		if gross:
			var breite := reihe.get_combined_minimum_size().x + 270.0 + 16.0 + 32.0
			_check(plaetze[0].custom_minimum_size.x < soll.x and plaetze[0].custom_minimum_size.y < soll.y,
				"großes Bild: Heldenplätze schrumpfen (%s)" % plaetze[0].custom_minimum_size)
			_check(breite <= groesse.x, "großes Bild: Gruppe passt neben das Befehlsfenster (%d ≤ %d)" % [breite, groesse.x])
			_check(kampf_ui.figur_faktor(reihe) < kampf_ui.hoehen_faktor(reihe) and kampf_ui.hoehen_faktor(reihe) < 0.8,
				"großes Bild: Figurenplätze rücken zusammen")
		else:
			_check(plaetze[0].custom_minimum_size == soll, "100 %%: Heldenplätze unverändert (%s)" % plaetze[0].custom_minimum_size)
			_check(kampf_ui.hoehen_faktor(reihe) == 1.0 and kampf_ui.figur_faktor(reihe) == 1.0,
				"100 %: Kampf unverändert")
		vp.queue_free()

		# Bildschirm-Vorlage: Zu Hohes scrollt, die Kopfzeile bleibt stehen.
		vp = _flaeche(groesse)
		var szene := Control.new()
		szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vp.add_child(szene)
		var b: Variant = bildschirm.bauen(szene, "Probe", &"lager", func() -> void: pass)
		var block := Control.new()
		block.custom_minimum_size = Vector2(0, 560)
		b.inhalt.add_child(block)
		await _bilder(3)
		var balken: VScrollBar = b.seite.get_v_scroll_bar()
		if gross:
			_check(balken.max_value - balken.page > 1.0, "großes Bild: zu hoher Inhalt scrollt")
			_check(b.zurueck.get_global_rect().end.y < 100.0, "Kopfzeile steht über der Scroll-Fläche")
		else:
			_check(balken.max_value - balken.page <= 1.0 and absf(b.inhalt.size.y - b.seite.size.y) < 1.0,
				"100 %%: nichts scrollt, der Inhalt füllt die Seite (%d/%d)" % [b.inhalt.size.y, b.seite.size.y])
		vp.queue_free()

	# Startfokus in einer überlaufenden Liste: Sie beginnt oben.
	var vp2 := _flaeche(BILD_NORMAL)
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.size = Vector2(300, 200)
	vp2.add_child(scroll)
	var liste := VBoxContainer.new()
	scroll.add_child(liste)
	var kopf := Control.new()
	kopf.custom_minimum_size = Vector2(0, 40)
	liste.add_child(kopf)
	for i in 12:
		var knopf := Button.new()
		knopf.text = "Zeile %d" % i
		liste.add_child(knopf)
	await _bilder(3)
	scroll.scroll_vertical = 150
	ui_theme.focus_first_button(scroll)
	await _bilder(5)
	_check(scroll.scroll_vertical == 0, "Startfokus: die Liste beginnt oben (scroll=%d)" % scroll.scroll_vertical)
	vp2.queue_free()
	await _bilder(2)


## Fensterbewegung (Settings.fensterbewegung): an = ein Fenster ploppt auf
## (klein und durchsichtig zu Beginn), aus = es ist sofort da, wie es ist;
## Schließen gibt es in beiden Fällen sofort frei, aus ohne Schrumpf-Abbild.
func _test_fensterbewegung() -> void:
	print("Fensterbewegung:")
	var bewegung: GDScript = load("res://scripts/ui/bewegung.gd")
	var blende: Node = root.get_node(^"Blende")
	var einstellungen: Node = root.get_node(^"Settings")
	var sofort_vorher: bool = blende.sofort
	var an_vorher: bool = einstellungen.fensterbewegung
	blende.sofort = false  # wie im Spiel: es darf sich bewegen
	einstellungen.fensterbewegung = true
	var fenster := Control.new()
	root.add_child(fenster)
	_check(bewegung.an(fenster), "an: Bewegung ist erlaubt")
	bewegung.auf(fenster)
	_check(fenster.offset_transform_enabled and is_equal_approx(fenster.modulate.a, 0.0),
		"an: das Fenster startet klein und durchsichtig")
	fenster.queue_free()
	einstellungen.fensterbewegung = false
	var ruhig := Control.new()
	root.add_child(ruhig)
	_check(not bewegung.an(ruhig), "aus: keine Bewegung")
	bewegung.auf(ruhig)
	_check(not ruhig.offset_transform_enabled and is_equal_approx(ruhig.modulate.a, 1.0),
		"aus: das Fenster ist sofort da, unverändert")
	var kinder := root.get_child_count()
	bewegung.zu(ruhig)
	_check(ruhig.is_queued_for_deletion(), "aus: Schließen gibt das Fenster sofort frei")
	_check(root.get_child_count() == kinder, "aus: kein Schrumpf-Abbild kommt dazu")
	blende.sofort = sofort_vorher
	einstellungen.fensterbewegung = an_vorher
	await _bilder(2)
