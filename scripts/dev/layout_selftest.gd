extends SceneTree
## Headless-Selbsttest Layout-Pass 2026-11 (Lutz: „da verschwinden Sachen
## vom Bildschirm, z. B. bei den Drops nach einem Kampf“): die betroffenen
## Fenster unter Stress-Daten — jedes bedienbare Element liegt im Bild oder
## steckt in einer Scroll-Liste, die selbst im Bild liegt.
##  • Taschen voll mit 40 wartenden Teilen (lange Namen): Knöpfe im Bild.
##  • Kampf mit 8 Gegnern (lange Namen), allen Tränken, allen Skill-Slots:
##    Gegnerreihe, Befehlsspalte, Log und Party-Karten im Bild.
##  • Kampfbühne: breite 3D-Figuren (Golem, Troll, Riesenwuchs, 6 Riesen-Golems,
##    Boss mit Begleitern) werden nach Messung verkleinert, sobald sie über den
##    Rand ragen oder sich zu stark überlappen — dann ganz im Bild und kaum
##    überlappend; bei 7–8 Gegnern bleibt der Boss in Höhe und Fläche der
##    Größte; was schon passt, bleibt unverändert (Faktor genau 1).
##  • Sieg mit 8-facher Beute, Aufstiegen, langen Bank-Namen: Fenster im Bild,
##    Punkte-Knöpfe UNTER der Liste (W vom ersten Knopf erreicht die Liste).
##  • Inventar mit 24-Zeichen-Namen; Dungeon-Meldung neben der Minimap.
##  • Dungeon-HUD: 4 Party-Karten (lange Namen, Koop-Gast) mit MP, Level,
##    allen Leiden und Punkte-Zeichen, dazu alle Chips samt Segen — nichts
##    überdeckt Tastenhinweise oder Minimap (DE + EN).
##    Auch bei 130 % Oberfläche, in der Portal-Karte mit ihrem langen Chip.
##  • Rastlager, Rückfragen (Dungeon verlassen, Portal-Karte verlassen, Portal
##    betreten), Ergebnis der Portal-Karte und Einstiegsfenster der Stadt mit
##    ihren längsten Texten: im Bild, Fokus im Fenster eingesperrt (DE + EN,
##    100 % und 130 % Oberfläche).
##  • Scroll-Listen aller Hub-Bildschirme folgen dem Tastatur-Fokus.
##  • Item-Icons (Icon-Pass 2): Beute-Zeilen im Sieg-Fenster, wartende Teile
##    bei „Taschen voll“, Händler-Ausrüstung, Schmiede „Kann werden“ und die
##    Item-Karte haben ihr Icon, und keins ragt aus Zeile oder Bild.
##  • Raststätte: Fenster (Brauen mit 17 Rezepten, Umpacken mit 4 vollen
##    Inventaren und langen Namen) im Bild, ganz per Tastatur bedienbar (DE + EN);
##    in der Dungeon-Szene öffnet [E] es, Esc schließt, die Raststätte bleibt.
##  • Fenstermodus: Auflösung passt samt Rahmen in den nutzbaren Bereich.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/layout_selftest.gd
##
## Szenen und UI-Skripte hängen an Autoloads: erst nach dem ersten Bild per
## load() laden. Speichern ist gesperrt (Wegwerf-Slot 98), alles im Speicher.

var failures := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	# Prüfbild fest 1280×720 (das Spiel selbst füllt breitere Fenster per „expand“).
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	await process_frame
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs == null:
		_ende()
		return
	gs.slot_gesperrt = true
	SaveManager.active_slot = 98
	_rng.seed = 4711
	for hinweis in ["dungeon", "kampf", "menu", "werkstatt", "inventar", "schmiede", "haendler", "taverne", "portal"]:
		gs.first_time(hinweis)
	var waechter := FehlerWaechter.anmelden()
	# Gemessen wird die ruhende Bühne (ohne Auftritt und Hüpfen).
	load("res://scripts/stil3d/kampf_leben.gd").set("bewegt", false)
	_test_fenster_rechteck()
	_stress(gs)
	await _test_taschen_voll(gs)
	await _test_haendler_fenster(gs)
	await _test_boss_wahl(gs)
	await _test_haendler_waren(gs)
	await _test_haendler_doppeldruck(gs)
	await _test_gefangener_szene(gs)
	await _test_raststaette(gs)
	await _test_kampf_und_sieg(gs)
	await _test_inventar()
	await _test_meldung()
	await _test_dungeon_hud(gs)
	await _test_rastlager(gs)
	await _test_verlassen_fenster(gs)
	await _test_portal_fenster(gs)
	await _test_einstiegsfenster(gs)
	await _test_taverne_training(gs)
	await _test_kampf_figuren(gs)
	await _test_follow_focus()
	await _test_haendler_schmiede_icons()
	await _test_spielstand_portraets(gs)
	await _test_item_karte_affixe()
	failures += waechter.fehler_melden()
	_ende()


func _ende() -> void:
	if failures == 0:
		print("SELFTEST OK — alle Layout-Tests bestanden")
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


## Fenster mit Kopfzone (Bildschirm.fenster_titel): Zeilenabstand der Seite
## unter jedem Titel. Die Kopfzone ragt in diesen Abstand, er muss der des
## Themes sein (UiTheme.FENSTER_ABSTAND).
func _kopf_abstaende(fenster: Node) -> Array[int]:
	var abstaende: Array[int] = []
	for knoten in fenster.find_children("*", "Label", true, false):
		var kopf := (knoten as Label).get_theme_stylebox("normal") as StyleBoxTexture
		if kopf != null and kopf.expand_margin_bottom > 0.0 and knoten.get_parent() is VBoxContainer:
			abstaende.append((knoten.get_parent() as VBoxContainer).get_theme_constant("separation"))
	return abstaende


## Wartet die Verzögerung der Tooltip-Tafel ab (echte Zeit, wie die Tafel).
func _tafel_abwarten(ui_theme: Variant) -> void:
	await create_timer(ui_theme.FOKUS_TAFEL_VERZUG + 0.2, true, false, true).timeout
	await process_frame


## Die sichtbare Tooltip-Tafel (null = keine).
func _fokus_tafel(ui_theme: Variant) -> PanelContainer:
	var ebene: Variant = ui_theme._tafel
	if not is_instance_valid(ebene) or (ebene as Node).is_queued_for_deletion() or not (ebene as CanvasLayer).visible:
		return null
	return (ebene as Node).get_child(0) as PanelContainer


## Liegt die Tafel im Bild, ohne eines der Elemente zu verdecken? ("" = ja)
func _tafel_verdeckt(ui_theme: Variant, elemente: Array) -> String:
	var tafel := _fokus_tafel(ui_theme)
	if tafel == null:
		return "keine Tafel"
	var feld := tafel.get_global_rect()
	if not root.get_visible_rect().encloses(feld):
		return "nicht im Bild %s" % feld
	for element in elemente:
		if element != null and feld.intersects((element as Control).get_global_rect()):
			return "verdeckt %s %s (Tafel %s)" % [(element as Control).get_class(), (element as Control).get_global_rect(), feld]
	return ""


## Bedienbare Elemente und Texte außerhalb des Bildes (Elemente in einer
## Scroll-Liste zählen, wenn die Liste selbst im Bild liegt).
func _ausserhalb(wurzel: Node) -> Array[String]:
	var bild := root.get_visible_rect().grow(1.0)
	var fehler: Array[String] = []
	for knoten in wurzel.find_children("*", "Control", true, false):
		var c := knoten as Control
		if not (c is BaseButton or c is Label or c is LineEdit) or not c.is_visible_in_tree():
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


## Icons in Text-Zeilen (UiHolz.icon_im_text): [Anzahl mit Textur, Fehler].
## Jedes Icon liegt in seinem Label und — samt Label bzw. dessen Scroll-
## Liste — im Bild.
func _zeilen_icons(wurzel: Node) -> Array:
	var bild := root.get_visible_rect().grow(1.0)
	var mit := 0
	var fehler: Array[String] = []
	for knoten in wurzel.find_children("*", "TextureRect", true, false):
		var icon := knoten as TextureRect
		var label := icon.get_parent() as Label
		if label == null or not icon.is_visible_in_tree():
			continue
		if icon.texture != null:
			mit += 1
		if not label.get_global_rect().grow(1.0).encloses(icon.get_global_rect()):
			fehler.append("Icon ragt aus '%s'" % label.text.left(30))
		var scroll := _scroll_vorfahr(label)
		var r := scroll.get_global_rect() if scroll != null else icon.get_global_rect()
		if not bild.encloses(r):
			fehler.append("Icon außerhalb: '%s' %s" % [label.text.left(30), r])
	return [mit, fehler]


func _scroll_vorfahr(c: Node) -> ScrollContainer:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null


## Die n Gegenstände mit den längsten Namen aus vielen Würfen.
func _lange_items(n: int, stufe: int) -> Array[ItemInstance]:
	var alle: Array[ItemInstance] = []
	for i in maxi(1500, n * 4):
		alle.append(LootGenerator.roll_item_with_rarity(stufe, Enums.Rarity.LEGENDARY, _rng))
	alle.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool:
		return a.get_display_name().length() > b.get_display_name().length())
	return alle.slice(0, n)


## 4 Party- und 6 Bank-Helden mit 24 Zeichen langen Namen, alle Tränke.
func _stress(gs: Node) -> void:
	gs.party.clear()
	gs.reserve.clear()
	var kits: Array = load("res://scripts/data/hero_library.gd").STARTER_LOADOUTS.keys()
	for i in 10:
		gs.recruit("Friederike Sonnenwald X%d" % i, kits[i % kits.size()])
	var sorten: Array = load("res://scripts/data/consumable_library.gd").all_defs()
	for def in sorten:
		gs.add_consumable(def.id, 99)
	# Volle Inventare mit je 10 verschiedenen Sorten (längstes Item-Menü im Kampf).
	for h in gs.party.size():
		var held: Combatant = gs.party[h]
		held.items.clear()
		for i in Combatant.ITEM_PLAETZE:
			held.item_einstecken(sorten[(h * 3 + i) % sorten.size()].id)


## Größen der Oberfläche, bei denen die Fenster des Dungeons und des
## Dungeon-Tors passen müssen (Optionen: bis 130 %).
const GROESSEN: Array[float] = [1.0, 1.3]


## Ein Fenster, das alles dahinter sperrt: seine Tafel liegt ganz im Bild, kein
## Text und kein Knopf ragt hinaus oder über einen anderen Knopf, der Fokus
## liegt auf einem Knopf darin und nichts dahinter ist mit der Tastatur
## erreichbar. Rückgabe: die Verstöße (leer = in Ordnung).
func _fenster_fehler(fenster: Control) -> Array[String]:
	var fehler := _ausserhalb(fenster)
	var bild := root.get_visible_rect().grow(1.0)
	var tafel: Control = null
	for kind in fenster.get_children():
		if kind is PanelContainer:
			tafel = kind
	if tafel == null:
		return ["keine Tafel"] as Array[String]
	if not bild.encloses(tafel.get_global_rect()):
		fehler.append("Tafel ragt hinaus %s aus %s" % [tafel.get_global_rect(), bild])
	var knoepfe: Array[Button] = []
	for knoten in fenster.find_children("*", "Button", true, false):
		var knopf := knoten as Button
		if not knopf.is_visible_in_tree():
			continue
		if not tafel.get_global_rect().grow(1.0).encloses(knopf.get_global_rect()):
			fehler.append("Knopf „%s“ ragt aus der Tafel" % knopf.text)
		for anderer in knoepfe:
			if anderer.get_global_rect().grow(-1.0).intersects(knopf.get_global_rect()):
				fehler.append("„%s“ liegt auf „%s“" % [knopf.text, anderer.text])
		knoepfe.append(knopf)
	var fokus := root.gui_get_focus_owner()
	if not (fokus is Button and fenster.is_ancestor_of(fokus) and not (fokus as Button).disabled):
		fehler.append("kein Fokus im Fenster (%s)" % fokus)
	for knoten in root.find_children("*", "Control", true, false):
		var c := knoten as Control
		if c != fenster and not fenster.is_ancestor_of(c) and c.is_visible_in_tree() \
				and c.focus_mode != Control.FOCUS_NONE:
			fehler.append("dahinter erreichbar: %s" % c.get_path())
	return fehler


## Texte aller Labels bzw. Knöpfe eines Fensters.
func _texte(fenster: Node, klasse := "Label") -> Array[String]:
	var texte: Array[String] = []
	for knoten in fenster.find_children("*", klasse, true, false):
		if (knoten as Control).is_visible_in_tree():
			texte.append(String(knoten.get("text")))
	return texte


## Zeilen aus `erwartet`, die im Fenster fehlen.
func _fehlende(erwartet: Array[String], texte: Array[String]) -> Array[String]:
	return erwartet.filter(func(zeile: String) -> bool: return zeile not in texte)


## Enthält eine der Zeilen beide Teile?
func _zeile_mit(texte: Array[String], teil_1: String, teil_2: String) -> bool:
	return texte.any(func(t: String) -> bool: return t.contains(teil_1) and t.contains(teil_2))


## Bilanz eines sehr langen Laufs: jede Zahl groß, jede Seltenheit dabei.
## teilweise: mit dem Vermerk eines Laufs aus einem alten Spielstand.
func _grosse_bilanz(teilweise := false) -> Dictionary:
	var items := {}
	for rarity: int in Enums.Rarity.values():
		items[rarity] = 1234
	return {"gold": 98765432, "xp": 87654321, "items": items, "medaillen": 345, "materialien": 6789,
		"kaempfe": 1234, "level_auf": 456, "portale": 12, "start_s": -360000.0, "teilweise": teilweise}


## Dungeon-Szene auf der angegebenen Haupt-Ebene, ohne Gegner und Nachschub.
func _dungeon_laden() -> Node:
	var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(szene)
	szene._enemies.clear()
	szene._gegner_max = 0
	await _bilder(4)
	return szene


func _test_fenster_rechteck() -> void:
	print("Fenstermodus: Auflösung passt samt Rahmen in den nutzbaren Bereich:")
	var settings = load("res://autoload/settings.gd")
	var nutzbar := Rect2i(0, 74, 1920, 1032)  # 1080p-Monitor mit Taskleiste
	var rahmen := Vector2i(16, 39)
	for aufl: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		var r: Rect2i = settings.fenster_rechteck(aufl, nutzbar, rahmen)
		var ganz := Rect2i(r.position, r.size + rahmen)
		_check(nutzbar.encloses(ganz), "%s: ganzes Fenster im nutzbaren Bereich (%s)" % [aufl, ganz])
		_check(absf(float(r.size.x) / r.size.y - float(aufl.x) / aufl.y) < 0.01,
			"%s: Seitenverhältnis bleibt (%s)" % [aufl, r.size])
	var klein: Rect2i = settings.fenster_rechteck(Vector2i(1280, 720), nutzbar, rahmen)
	_check(klein.size == Vector2i(1280, 720), "passt die Auflösung, bleibt sie unverändert")


func _test_taschen_voll(gs: Node) -> void:
	print("Taschen voll: 40 wartende Teile mit langen Namen:")
	var inventar_vorher: Array = gs.inventory.duplicate()
	while gs.inventory.size() < gs.TASCHEN_LIMIT:
		gs.inventory.append(LootGenerator.roll_item_with_rarity(30, Enums.Rarity.COMMON, _rng))
	gs.beute_warteliste.clear()
	gs.beute_warteliste.append_array(_lange_items(40, 99))
	var szene := Control.new()
	szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(szene)
	var taschen = load("res://scripts/ui/taschen_voll.gd")
	var layer: CanvasLayer = taschen.pruefen(szene, Callable())
	await _bilder(5)
	_check(layer != null, "Fenster erscheint")
	if layer != null:
		var raus := _ausserhalb(layer)
		_check(raus.is_empty(), "alle Zeilen und Knöpfe im Bild %s" % [raus])
		var listen := layer.find_children("*", "ScrollContainer", true, false)
		_check(listen.size() == 1 and listen[0].laeuft_ueber() and listen[0].focus_mode == Control.FOCUS_ALL,
			"Item-Zeilen in einer Scroll-Liste, per Tastatur erreichbar")
		var fokus := root.gui_get_focus_owner()
		_check(fokus is Button and not listen.is_empty() and fokus.find_valid_focus_neighbor(SIDE_TOP) == listen[0],
			"W vom ersten Knopf führt in die Liste")
		var icons := _zeilen_icons(layer)
		_check(int(icons[0]) == taschen.MAX_ZEILEN and (icons[1] as Array).is_empty(),
			"jede genannte Item-Zeile mit Icon, keins ragt heraus (%d) %s" % [icons[0], icons[1]])
		taschen._schliessen(layer)
	szene.queue_free()
	gs.beute_warteliste.clear()
	gs.inventory = inventar_vorher
	await _bilder(2)


## Wahl beim ersten Sieg: in jeder Fenstergröße und Sprache drei Angebote im Bild,
## mit langen Namen, und die Item-Karte ganz daneben.
func _test_boss_wahl(gs: Node) -> void:
	print("Wahl beim ersten Sieg: Fenster und Item-Karte passen ins Bild:")
	var skript = load("res://scripts/ui/boss_wahl_fenster.gd")
	var sprache_vorher := Loc.language
	var aspekt_vorher := root.content_scale_aspect
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND  # wie im Spiel
	for lage: Array in HAENDLER_FENSTER:
		root.size = lage[0]
		root.content_scale_factor = lage[1]
		for sprache in ["de", "en"]:
			Loc.set_language(sprache)
			var wer := "%s, %d×%d, %d %%" % [sprache, lage[0].x, lage[0].y, roundi(float(lage[1]) * 100.0)]
			var wahl := BossWahl.angebote(149, gs.party, _rng)
			var teil: ItemInstance = _lange_items(1, 99)[0]
			BossBeute.boss_affix_hinzufuegen(teil, &"todesmeister", _rng)
			wahl["teil"] = teil
			gs.boss_wahlen.assign([wahl])
			var szene := Control.new()
			szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			root.add_child(szene)
			var fenster = skript.pruefen(szene)
			await _bilder(6)
			var zeile = fenster.find_children("*", "BeuteZeile", true, false)[0]
			var karte: Control = zeile._karte
			var tafel: Control = fenster._mitte.get_child(0)
			var bild := root.get_visible_rect().grow(1.0)
			_check(karte != null and karte.is_visible_in_tree() and bild.encloses(Rect2(karte.global_position, karte.size * karte.scale))
				and not Rect2(karte.global_position, karte.size * karte.scale).intersects(tafel.get_global_rect().grow(-1.0)),
				"%s: die Item-Karte steht neben dem Fenster, ganz im Bild" % wer)
			await _fokus_weiter(SIDE_BOTTOM)
			var fehler := _fenster_fehler(fenster._mitte)
			_check(fehler.is_empty() and not zeile.karte_offen(), "%s: Fenster im Bild, ein Angebot weiter unten schließt die Karte %s" % [wer, fehler.slice(0, 4)])
			var knoepfe := _texte(fenster, "Button")
			_check(knoepfe.size() == 3 and knoepfe[0].contains(teil.get_display_name())
				and knoepfe[1] == "1 × " + MaterialLibrary.display_name(&"rune_episch")
				and _texte(fenster).any(func(t: String) -> bool: return t.contains(GrosseBosse.anzeige_name(&"torwaechter"))),
				"%s: drei Knöpfe, der Boss steht darüber %s" % [wer, knoepfe])
			skript.schliessen(szene)
			szene.queue_free()
			await _bilder(2)
	gs.boss_wahlen.clear()
	Loc.set_language(sprache_vorher)
	root.content_scale_factor = 1.0
	root.size = Vector2i(1280, 720)
	root.content_scale_aspect = aspekt_vorher
	await _bilder(2)


func _fokus_weiter(seite: Side) -> void:
	var hier := root.gui_get_focus_owner()
	var ziel := hier.find_valid_focus_neighbor(seite) if hier != null else null
	if ziel != null:
		ziel.grab_focus()
	await _bilder(2)


## Fahrender Händler (DungeonEreignisse): Fenster mit den meisten Angeboten
## (Stufe 60, Belebungselixier dabei) passt ins Bild, Fokus auf einem Knopf,
## W/S wandern durch die Knöpfe, Schließen ruft „fertig“.
func _test_haendler_fenster(gs: Node) -> void:
	print("Fahrender Händler: Fenster passt ins Bild, Tastatur-Fokus:")
	var angebote: Array = []
	for s in 200:
		var karte := TestContent.karte(s, 60)
		karte.biome = (s % Enums.Biome.size()) as Enums.Biome
		var liste := DungeonEreignisse.angebote(karte, 0, 3)
		if liste.size() > angebote.size():
			angebote = liste
	var waren := DungeonEreignisse.waren(TestContent.karte(1, 60), 0, 3, 1)
	for id in MaterialLibrary.MATERIALS:
		gs.add_material(id, 20)
	var szene := Control.new()
	szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(szene)
	var fenster = load("res://scripts/ui/haendler_fenster.gd")
	var ergebnis := {"fertig": false}
	var genutzt: Array = []
	var layer: CanvasLayer = fenster.oeffnen(szene, angebote, waren, genutzt, func(_ausverkauft: bool) -> void:
		ergebnis["fertig"] = true)
	await _bilder(5)
	var raus := _ausserhalb(layer)
	_check(angebote.size() == 4 and raus.is_empty(), "4 Angebote, alle Zeilen und Knöpfe im Bild %s" % [raus])
	# Titel wie in jedem Meldungsfenster: zentraler Fenstertitel mit Kopfzone.
	var abstand: int = load("res://scripts/ui/ui_theme.gd").FENSTER_ABSTAND
	var kopf_abstaende := _kopf_abstaende(layer)
	var erste: Node = (layer.get_meta(&"box") as Node).get_child(0)
	_check(kopf_abstaende == [abstand] and erste is Label and (erste as Label).text == Loc.pick("Fahrender Händler", "Travelling merchant")
		and (erste as Label).get_theme_font_size("font_size") == load("res://scripts/ui/ui_theme.gd").SCHRIFT_FENSTER_KLEIN,
		"Titel in der Kopfzone (kleiner Fenstertitel), Zeilenabstand des Themes %s" % [kopf_abstaende])
	var fokus := root.gui_get_focus_owner()
	_check(fokus is Button and not (fokus as Button).disabled and layer.is_ancestor_of(fokus), "Fokus auf dem ersten Angebot")
	var naechster: Control = fokus.find_valid_focus_neighbor(SIDE_BOTTOM) if fokus != null else null
	_check(naechster is Button and layer.is_ancestor_of(naechster), "S führt zum nächsten Knopf im Fenster")
	var reiter: Control = fokus.find_valid_focus_neighbor(SIDE_TOP) if fokus != null else null
	_check(reiter is Button and String(reiter.get_meta(fenster.KNOPF, "")).begins_with("reiter:"), "W führt vom ersten Angebot zu den Reitern")
	await _haendler_bereit(layer)
	(fokus as Button).pressed.emit()
	await _bilder(2)
	_check(genutzt == [0], "Tausch über den Knopf: Angebot 1 ist getauscht")
	fenster.schliessen(layer)
	await _bilder(2)
	_check(ergebnis["fertig"], "Schließen meldet sich zurück")
	szene.queue_free()
	await _bilder(2)


## Wartet die Sperre des Händler-Fensters ab (400 ms nach jedem Aufbau).
func _haendler_bereit(layer: CanvasLayer) -> void:
	var hf = load("res://scripts/ui/haendler_fenster.gd")
	for i in 60:
		if hf.bereit(layer):
			return
		await create_timer(0.02, true, false, true).timeout


## Knopf des Händler-Fensters mit dieser Kennung (null = keiner).
func _haendler_knopf(layer: Node, kennung: String) -> Button:
	for knoten in layer.find_children("*", "Button", true, false):
		if String(knoten.get_meta(&"haendler_knopf", "")) == kennung and not knoten.is_queued_for_deletion() \
				and (knoten as Button).is_visible_in_tree():
			return knoten
	return null


## Sichtbare Item-Karten eines Fensters.
func _item_karten(layer: Node) -> Array[Node]:
	return layer.find_children("*", "PanelContainer", true, false).filter(func(k: Node) -> bool:
		return k.has_meta(&"item_karte") and (k as Control).is_visible_in_tree())


## Alles, was der Fokus von hier aus mit den vier Richtungen erreicht.
func _per_tasten_erreichbar(start: Control) -> Dictionary:
	var erreicht := {}
	var offen: Array[Control] = []
	if start != null:
		offen.append(start)
	while not offen.is_empty():
		var c: Control = offen.pop_back()
		if erreicht.has(c):
			continue
		erreicht[c] = true
		for seite: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var weiter := c.find_valid_focus_neighbor(seite)
			if weiter != null and not erreicht.has(weiter):
				offen.append(weiter)
	return erreicht


## Fenstergrößen (Bildpunkte) und Oberfläche, in die der Reiter „Ausrüstung“ passen muss.
const HAENDLER_FENSTER := [[Vector2i(1280, 720), 1.0], [Vector2i(1280, 720), 1.3],
	[Vector2i(1024, 768), 1.0], [Vector2i(1024, 768), 1.3]]


## Reiter „Ausrüstung“ des fahrenden Händlers: das offene Teil mit Karte, Vergleich
## und Marken, das verdeckte nur mit Stufe und Chancen; Kauf mit Rückfrage und Sperre,
## höchstens einer, alles per WASD + E. Danach der Weg durch die Dungeon-Szene:
## Schließen, neue Szene, Speichern und Laden ändern die Ware nicht.
func _test_haendler_waren(gs: Node) -> void:
	print("Fahrender Händler: Ausrüstung gegen Gold:")
	var hf = load("res://scripts/ui/haendler_fenster.gd")
	var einstellungen: Node = root.get_node(^"Settings")
	var gold_vorher: int = gs.gold
	var taschen_vorher: Array[ItemInstance] = gs.inventory.duplicate()
	var filter_vorher: Dictionary = einstellungen.beute_filter
	# Der Auto-Verkauf nähme jedes Teil: Gekauftes nicht.
	var filter := BeuteFilter.standard()
	filter["an"] = true
	filter["seltenheit"] = [0, 1, 2, 3, 4]
	einstellungen.beute_filter = filter
	# Die Ware mit den meisten Zeilen auf der Karte (lange Namen und Affixe).
	var karte: DungeonCard = null
	var laenge := -1
	for s in 400:
		var probe := TestContent.karte(s, 63)
		var w := DungeonEreignisse.waren(probe, 0, 3, 1)
		var teil: ItemInstance = w[0]["teil"]
		var text := teil.get_display_name() + (w[1]["teil"] as ItemInstance).get_display_name()
		for i in teil.affixes.size():
			text += ItemInfo.affix_zeile(teil, i)
		if text.length() > laenge and teil.base.id != (w[1]["teil"] as ItemInstance).base.id:
			laenge = text.length()
			karte = probe
	var angebote := DungeonEreignisse.angebote(karte, 0, 3)
	var sprache_vorher := Loc.language
	var aspekt_vorher := root.content_scale_aspect
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND  # wie im Spiel
	for lage: Array in HAENDLER_FENSTER:
		root.size = lage[0]
		root.content_scale_factor = lage[1]
		for sprache in ["de", "en"]:
			Loc.set_language(sprache)
			var wer := "%s, %d×%d, %d %%" % [sprache, lage[0].x, lage[0].y, roundi(float(lage[1]) * 100.0)]
			var waren := DungeonEreignisse.waren(karte, 0, 3, 1)
			var offen: ItemInstance = waren[0]["teil"]
			var verdeckt: ItemInstance = waren[1]["teil"]
			var preis := int(waren[1]["preis"])
			gs.gold = int(waren[0]["preis"]) + preis
			var szene := Control.new()
			szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			root.add_child(szene)
			var genutzt: Array = []
			var layer: CanvasLayer = hf.oeffnen(szene, angebote, waren, genutzt, Callable())
			await _bilder(4)
			var raus := _ausserhalb(layer)
			_check(raus.is_empty(), "%s: Reiter „Tausch“ im Bild %s" % [wer, raus.slice(0, 3)])
			_haendler_knopf(layer, "reiter:ausruestung").pressed.emit()
			await _bilder(6)
			raus = _ausserhalb(layer)
			var tafel: Control = (layer.get_meta(&"box") as Control).get_parent()
			var karten := _item_karten(layer)
			_check(raus.is_empty() and root.get_visible_rect().grow(1.0).encloses(tafel.get_global_rect())
				and karten.size() == 1, "%s: Reiter „Ausrüstung“ im Bild, eine Item-Karte %s" % [wer, raus.slice(0, 3)])
			var karten_texte := _texte(karten[0]) if not karten.is_empty() else ([] as Array[String])
			_check(offen.get_display_name() in karten_texte
				and (_zeile_mit(karten_texte, Loc.pick("Vergleich mit", "Compared to"), ": ")
				or _zeile_mit(karten_texte, Loc.pick("Nichts ausgerüstet", "Nothing equipped"), Loc.pick("Vergleich", "compare"))),
				"%s: Karte des offenen Teils mit Vergleich" % wer)
			# Vom verdeckten Teil verrät das Fenster nur Stufe und Chancen.
			var texte := _texte(layer)
			var verraten: Array[String] = []
			for text in texte + _texte(layer, "Button"):
				if text.contains(verdeckt.base.display_name) or text.contains(verdeckt.get_display_name()):
					verraten.append(text)
			for knoten in layer.find_children("*", "Control", true, false):
				if (knoten as Control).tooltip_text.contains(verdeckt.get_display_name()):
					verraten.append((knoten as Control).tooltip_text)
			var erwartet: Array[String] = []
			for seltenheit: Enums.Rarity in DungeonEreignisse.VERDECKT_CHANCEN:
				erwartet.append(DungeonEreignisse.chance_text(seltenheit))
			_check(verraten.is_empty() and _fehlende(erwartet, texte).is_empty()
				and _zeile_mit(texte, Loc.pick("Stufe 63.", "Level 63."), Loc.pick("nach dem Kauf", "after buying")),
				"%s: verdecktes Teil nennt Stufe und Chancen, sonst nichts %s" % [wer, verraten])
			var fokus := root.gui_get_focus_owner()
			var kauf := _haendler_knopf(layer, "kauf:%d" % DungeonEreignisse.KAUF_VERDECKT)
			var kauf_offen := _haendler_knopf(layer, "kauf:%d" % DungeonEreignisse.KAUF_OFFEN)
			_check(fokus == _haendler_knopf(layer, "reiter:ausruestung") and fokus.find_valid_focus_neighbor(SIDE_BOTTOM) == kauf_offen
				and kauf_offen.find_valid_focus_neighbor(SIDE_BOTTOM) == kauf, "%s: Fokus bleibt auf dem Reiter, S führt zum offenen, dann zum verdeckten Teil" % wer)
			# Alles mit WASD: Knöpfe und, wenn die Karte nicht ganz ins Bild passt, die
			# Liste, die im Fokus mit W/S scrollt.
			var erreicht := _per_tasten_erreichbar(fokus)
			var unerreicht: Array[String] = []
			for knoten in layer.find_children("*", "Button", true, false):
				var b := knoten as Button
				if b.is_visible_in_tree() and not b.disabled and not erreicht.has(b):
					unerreicht.append(b.text)
			for knoten in layer.find_children("*", "ScrollContainer", true, false):
				if knoten.has_method(&"laeuft_ueber") and knoten.laeuft_ueber() and not erreicht.has(knoten):
					unerreicht.append("Liste")
			_check(unerreicht.is_empty(), "%s: alles mit WASD erreichbar %s" % [wer, unerreicht])
			# Rückfrage: erster Druck fragt, ein zweiter in der Sperre zählt nicht.
			var beschriftung := kauf.text
			kauf.grab_focus()
			await _haendler_bereit(layer)
			kauf.pressed.emit()
			var frage := kauf.text
			kauf.pressed.emit()
			_check(frage != beschriftung and frage.contains(str(preis)) and genutzt.is_empty()
				and gs.gold == int(waren[0]["preis"]) + preis, "%s: erster Druck fragt nach („%s“), ein Doppelklick kauft nicht" % [wer, frage])
			# Eine Frage auf dem anderen Knopf nimmt diese zurück.
			await _haendler_bereit(layer)
			kauf_offen.pressed.emit()
			_check(kauf.text == beschriftung and genutzt.is_empty(), "%s: höchstens eine offene Rückfrage" % wer)
			await _haendler_bereit(layer)
			kauf.pressed.emit()
			await create_timer(0.45, true, false, true).timeout
			_check(kauf.has_focus() and _ausserhalb(layer).is_empty(), "%s: Rückfrage im Bild, der Fokus bleibt" % wer)
			kauf.pressed.emit()
			await _bilder(5)
			_check(genutzt == [DungeonEreignisse.KAUF_VERDECKT] and gs.gold == int(waren[0]["preis"])
				and gs.inventory.back() == verdeckt, "%s: zweiter Druck kauft das verdeckte Teil, der Filter verkauft es nicht" % wer)
			karten = _item_karten(layer)
			var anderer := _haendler_knopf(layer, "kauf:%d" % DungeonEreignisse.KAUF_OFFEN)
			fokus = root.gui_get_focus_owner()
			_check(karten.size() == 1 and verdeckt.get_display_name() in _texte(karten[0]) and anderer.disabled
				and _haendler_knopf(layer, "kauf:%d" % DungeonEreignisse.KAUF_VERDECKT).disabled
				and not _zeile_mit(_texte(layer), Loc.pick("Eines der beiden", "One of the two"), "Gold")
				and _ausserhalb(layer).is_empty() and fokus is Button and layer.is_ancestor_of(fokus)
				and not (fokus as Button).disabled, "%s: danach steht das gekaufte Teil auf der Karte, beide Knöpfe gesperrt" % wer)
			anderer.pressed.emit()
			await create_timer(0.45, true, false, true).timeout
			anderer.pressed.emit()
			_check(gs.gold == int(waren[0]["preis"]) and genutzt.size() == 1, "%s: kein zweiter Kauf" % wer)
			_haendler_knopf(layer, "reiter:tausch").pressed.emit()
			await _bilder(4)
			_check(not _haendler_knopf(layer, "angebot:0").disabled, "%s: der Tausch bleibt nach dem Kauf offen" % wer)
			hf.schliessen(layer)
			szene.queue_free()
			await _bilder(2)
	Loc.set_language(sprache_vorher)
	root.content_scale_factor = 1.0
	root.size = Vector2i(1280, 720)
	root.content_scale_aspect = aspekt_vorher
	await _bilder(2)

	# Zu wenig Gold sperrt den Knopf; volle Taschen: Das Teil wartet.
	var arm := Control.new()
	root.add_child(arm)
	var ware := DungeonEreignisse.waren(karte, 0, 3, 1)
	gs.gold = int(ware[1]["preis"])
	var liste: Array = []
	var fenster: CanvasLayer = hf.oeffnen(arm, angebote, ware, liste, Callable())
	hf.reiter_waehlen(fenster, hf.REITER_AUSRUESTUNG)
	await _bilder(4)
	_check(_haendler_knopf(fenster, "kauf:%d" % DungeonEreignisse.KAUF_OFFEN).disabled
		and not _haendler_knopf(fenster, "kauf:%d" % DungeonEreignisse.KAUF_VERDECKT).disabled
		and _per_tasten_erreichbar(root.gui_get_focus_owner()).has(_haendler_knopf(fenster, "kauf:%d" % DungeonEreignisse.KAUF_VERDECKT)),
		"Gold reicht nur für das verdeckte Teil: das offene ist gesperrt, das andere mit WASD erreichbar")
	while gs.inventory.size() < gs.TASCHEN_LIMIT:
		gs.inventory.append(ItemLibrary.make_item(&"ring", 1))
	hf._kaufen(fenster, ware[1])
	await _bilder(3)
	_check(gs.beute_warteliste == ([ware[1]["teil"]] as Array[ItemInstance])
		and _zeile_mit(_texte(fenster), Loc.pick("Gekauft", "Bought"), Loc.pick("Taschen voll", "bags full")),
		"volle Taschen: das Teil wartet, das Fenster sagt es")
	hf.schliessen(fenster)
	arm.queue_free()
	gs.beute_warteliste.clear()
	gs.inventory.assign(taschen_vorher)
	await _bilder(2)
	await _test_haendler_szene(gs, hf)
	einstellungen.beute_filter = filter_vorher
	gs.gold = gold_vorher
	gs.inventory.assign(taschen_vorher)


## Echter Tastendruck: drücken und loslassen.
func _taste_druecken(code: Key) -> void:
	for unten in [true, false]:
		var ereignis := InputEventKey.new()
		ereignis.keycode = code
		ereignis.physical_keycode = code
		ereignis.pressed = unten
		root.push_input(ereignis)
	await _bilder(2)


## Ein zweites E tauscht nichts, was man nicht gesehen hat: nicht nach dem Öffnen,
## nicht nach einem Tausch und nicht nach dem Reiterwechsel, auch langsam gedrückt.
## Alles mit echten Tasten.
func _test_haendler_doppeldruck(gs: Node) -> void:
	print("Fahrender Händler: doppeltes E:")
	var hf = load("res://scripts/ui/haendler_fenster.gd")
	var gold_vorher: int = gs.gold
	var material_vorher: Dictionary = gs.materials.duplicate()
	for id in MaterialLibrary.MATERIALS:
		gs.add_material(id, 50)
	# Reine Materialtausche: Tränke wären bei vollen Inventaren gesperrt.
	var angebote: Array = []
	for s in 200:
		for angebot: Dictionary in DungeonEreignisse.angebote(TestContent.karte(s, 30), 0, 3):
			if not bool(angebot["trank"]) and angebote.size() < 3:
				angebote.append(angebot)
	var waren := DungeonEreignisse.waren(TestContent.karte(1, 30), 0, 3, 1)
	gs.gold = 1 << 40
	var gold: int = gs.gold
	var szene := Control.new()
	szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(szene)
	var genutzt: Array = []
	var layer: CanvasLayer = hf.oeffnen(szene, angebote, waren, genutzt, Callable())
	await _bilder(4)
	var fokus := root.gui_get_focus_owner()
	_check(fokus == _haendler_knopf(layer, "angebot:0") and not hf.bereit(layer), "geöffnet: Fokus auf dem ersten Angebot, noch gesperrt")
	await _taste_druecken(KEY_E)
	_check(genutzt.is_empty(), "zweites E gleich nach dem Öffnen: kein Tausch")
	await _haendler_bereit(layer)
	await _taste_druecken(KEY_E)
	var einmal := genutzt.duplicate()
	await _taste_druecken(KEY_E)
	_check(einmal == [0] and genutzt == [0], "nach der Sperre tauscht E, ein Doppeldruck nicht auch das nächste Angebot %s" % [genutzt])
	# Reiter: W hinauf, D hinüber, E öffnet; ob schnell oder langsam doppelt gedrückt,
	# der Reiter bleibt gewählt.
	await _haendler_bereit(layer)
	await _taste_druecken(KEY_W)
	var auf_reiter := String(root.gui_get_focus_owner().get_meta(hf.KNOPF, "")) if root.gui_get_focus_owner() != null else ""
	if auf_reiter == "reiter:tausch":
		await _taste_druecken(KEY_D)
	_check(root.gui_get_focus_owner() == _haendler_knopf(layer, "reiter:ausruestung"), "W und D führen auf den Reiter „Ausrüstung“ (%s)" % auf_reiter)
	for reiter: String in ["ausruestung", "tausch"]:
		if reiter == "tausch":
			await _taste_druecken(KEY_A)
		for druck in 4:
			await _taste_druecken(KEY_E)
			if druck >= 1:
				await _haendler_bereit(layer)
		_check(StringName(layer.get_meta(&"reiter")) == StringName(reiter) and genutzt == [0] and gs.gold == gold
			and (layer.get_meta(&"fragt") as Dictionary).is_empty()
			and root.gui_get_focus_owner() == _haendler_knopf(layer, "reiter:" + reiter),
			"viermal E auf „%s“: kein Tausch, keine Rückfrage, der Fokus bleibt auf dem Reiter %s" % [reiter, genutzt])
	await _taste_druecken(KEY_S)
	await _taste_druecken(KEY_E)
	_check(genutzt.size() == 2, "S führt zur Ware, dort tauscht E %s" % [genutzt])
	hf.schliessen(layer)
	szene.queue_free()
	gs.gold = gold_vorher
	gs.materials = material_vorher
	await _bilder(2)


## Ein Händler auf einer echten Haupt-Ebene: Kauf in der Szene, dann Esc, Szene neu
## (wie nach einem Kampf) und Lauf aus dem Spielstand.
func _test_haendler_szene(gs: Node, hf: Variant) -> void:
	var run_vorher: Dictionary = gs.current_run
	var tiefste_vorher: int = gs.tiefste_ebene
	var ebene := 3
	var event := {}
	while event.is_empty():
		ebene += 1
		for e in DungeonGenerator.generate(HauptDungeon.karte_fuer(ebene), ebene).events:
			if e["type"] == DungeonGenerator.EventType.HAENDLER:
				event = e
	_lauf_auf(gs, ebene, 4711)
	var ist_haendler := func(e: Dictionary) -> bool: return e["type"] == DungeonGenerator.EventType.HAENDLER
	var szene := await _dungeon_laden()
	var hier: Array = szene._events.filter(ist_haendler)
	_check(hier.size() == 1, "Ebene %d: ein Händler steht dort" % (ebene + 1))
	if hier.size() != 1:
		szene.queue_free()
		await _bilder(2)
		return
	gs.gold = 1 << 40
	var ware_texte := func(fenster: CanvasLayer) -> Array:
		return (fenster.get_meta(&"waren") as Array).map(func(w: Dictionary) -> String:
			return "%d %s" % [int(w["preis"]), JSON.stringify((w["teil"] as ItemInstance).to_dict())])
	szene._haendler_oeffnen(hier[0])
	await _bilder(3)
	var zuerst: Array = ware_texte.call(szene._haendler_fenster)
	var stufe: int = szene._stufe()
	var erste: Dictionary = (szene._haendler_fenster.get_meta(&"waren") as Array)[0]
	_check((erste["teil"] as ItemInstance).item_level == stufe and int(erste["preis"]) == LootGenerator.kampf_preis(3.0, stufe),
		"Ware auf der Stufe der Ebene (%d), %d Gold" % [stufe, int(erste["preis"])])
	# Schließen und wieder öffnen, ohne zu kaufen: dieselbe Ware.
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	szene._unhandled_input(esc)
	await _bilder(3)
	_check(not hf.ist_offen(szene._haendler_fenster) and not szene.verlassen_offen(), "Esc schließt das Fenster")
	szene._haendler_oeffnen(hier[0])
	_check(ware_texte.call(szene._haendler_fenster) == zuerst, "wieder geöffnet: dieselbe Ware")
	# Volle Taschen: Nach dem Schließen fragt das Taschen-Fenster wie bei jedem Fund.
	while gs.inventory.size() < gs.TASCHEN_LIMIT:
		gs.inventory.append(ItemLibrary.make_item(&"ring", 1))
	hf._kaufen(szene._haendler_fenster, (szene._haendler_fenster.get_meta(&"waren") as Array)[0])
	var gold: int = gs.gold
	_check(gold == (1 << 40) - int(erste["preis"]), "Kauf in der Szene kostet genau den Preis")
	hf.schliessen(szene._haendler_fenster)
	await _bilder(3)
	_check(is_instance_valid(szene._taschen_fenster) and hier[0] in szene._events,
		"volle Taschen: danach das Taschen-Fenster; der Händler bleibt, solange er noch tauscht")
	szene.queue_free()
	gs.inventory.clear()
	gs.beute_warteliste.clear()
	await _bilder(2)
	# Neue Szene nach einem Kampf, dann derselbe Lauf aus dem Spielstand.
	for weg in ["Kampf dazwischen", "Portal betreten und verlassen", "Speichern und Laden"]:
		if weg == "Portal betreten und verlassen":
			var drin: bool = gs.portal_betreten(PortalKarte.fuer_portal(4711, ebene), 999999)
			gs.portal_verlassen(false)
			_check(drin and not gs.im_portal() and int(gs.current_run["floor"]) == ebene, "im Portal gewesen, zurück auf der Ebene")
		if weg == "Speichern und Laden":
			gs.current_run = gs._run_from_dict(JSON.parse_string(JSON.stringify(gs._run_to_dict(gs.current_run))))
		szene = await _dungeon_laden()
		hier = szene._events.filter(ist_haendler)
		szene._haendler_oeffnen(hier[0])
		hf.reiter_waehlen(szene._haendler_fenster, hf.REITER_AUSRUESTUNG)
		await _bilder(3)
		var fenster: CanvasLayer = szene._haendler_fenster
		var knopf := _haendler_knopf(fenster, "kauf:%d" % DungeonEreignisse.KAUF_VERDECKT)
		hf._kaufen(fenster, (fenster.get_meta(&"waren") as Array)[1])
		_check(ware_texte.call(fenster) == zuerst and knopf.disabled and gs.gold == gold and gs.inventory.is_empty(),
			"%s: dieselbe Ware, kein zweiter Kauf" % weg)
		if weg == "Speichern und Laden":
			# Alles getauscht und gekauft: Er zieht weiter.
			var genutzt: Array = fenster.get_meta(&"genutzt")
			for i in (fenster.get_meta(&"angebote") as Array).size():
				genutzt.append(i)
		hf.schliessen(fenster)
		await _bilder(2)
		if weg == "Speichern und Laden":
			_check(not hier[0] in szene._events, "alle Angebote getauscht und ein Teil gekauft: der Händler zieht weiter")
		szene.queue_free()
		await _bilder(2)
	# Ein neuer Lauf auf derselben Ebene: Das offene Teil ist dasselbe, das verdeckte
	# ein anderes, und gekauft ist noch nichts.
	_lauf_auf(gs, ebene, 4712)
	szene = await _dungeon_laden()
	hier = szene._events.filter(ist_haendler)
	szene._haendler_oeffnen(hier[0])
	await _bilder(3)
	var neu: Array = ware_texte.call(szene._haendler_fenster)
	_check(neu[0] == zuerst[0] and neu[1] != zuerst[1]
		and DungeonEreignisse.gekauft(szene._haendler_fenster.get_meta(&"genutzt")) < 0,
		"neuer Lauf: offenes Teil wie zuvor, ein anderes verdecktes, wieder ein Kauf frei")
	hf.schliessen(szene._haendler_fenster)
	szene.queue_free()
	await _bilder(2)
	# Koop-Gast: kein Händler (die Szene steht nur für diesen Blick).
	_lauf_auf(gs, ebene)
	gs.coop_guest_run = true
	var koop: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(koop)
	var im_koop: int = koop._events.filter(ist_haendler).size()
	koop.free()
	gs.coop_guest_run = false
	_check(im_koop == 0, "Koop-Gast: kein fahrender Händler")
	await _bilder(2)
	gs.current_run = run_vorher
	gs.tiefste_ebene = tiefste_vorher


## Gefangener Held in der Dungeon-Szene: nach dem Sieg über die Wächter wird
## er befreit und wartet auf der Bank; bei vollem Heldenbestand bleibt er.
## Der Händler zieht weiter, wenn alle Angebote getauscht sind und ein Teil gekauft ist.
func _test_gefangener_szene(gs: Node) -> void:
	print("Dungeon-Szene: Gefangener befreien, Händler zieht weiter:")
	var karte := TestContent.karte(77, 20)
	var run_vorher: Dictionary = gs.current_run
	var party_vorher: Array = gs.party.duplicate()
	var bank_vorher: Array = gs.reserve.duplicate()
	gs.start_run()
	gs.current_run["card"] = karte
	var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(szene)
	szene._enemies.clear()
	szene._gegner_max = 0
	await _bilder(3)
	var event := {"id": 991, "type": DungeonGenerator.EventType.GEFANGENER, "pos": szene.player_pos}
	szene._events.append(event)
	gs.current_run["defeated"].append(DungeonEreignisse.WAECHTER_ID + szene._floor_id(991))
	while gs.hero_count() < HeroLibrary.MAX_HEROES:
		gs.reserve.append(HeroLibrary.create_hero("Bank %d" % gs.hero_count(), &"axt"))
	szene._gefangene_pruefen()
	_check(event in szene._events and gs.hero_count() == HeroLibrary.MAX_HEROES,
		"volle Taverne: der Gefangene bleibt, bis ein Platz frei ist")
	gs.reserve.pop_back()
	var bank: int = gs.reserve.size()
	szene._gefangene_pruefen()
	_check(gs.reserve.size() == bank + 1 and not event in szene._events
		and szene._floor_id(991) in gs.current_run["events_used"], "befreit: wartet auf der Bank, Ereignis verbraucht")
	var neu: Combatant = gs.reserve.back()
	_check(neu.level == clampi(karte.tier, 1, gs.highest_party_level()) and gs.party.size() <= HeroLibrary.MAX_PARTY_SIZE,
		"Level nach Gegnerstufe (%s Lv %d), Party bleibt höchstens 4" % [neu.display_name, neu.level])
	# Händler: alle Angebote getauscht und ein Teil gekauft » Ereignis verbraucht.
	var haendler := {"id": 992, "type": DungeonGenerator.EventType.HAENDLER, "pos": szene.player_pos}
	szene._events.append(haendler)
	for id in MaterialLibrary.MATERIALS:
		gs.add_material(id, 50)
	szene._haendler_oeffnen(haendler)
	await _bilder(3)
	var fenster: CanvasLayer = szene._haendler_fenster
	var hf = load("res://scripts/ui/haendler_fenster.gd")
	_check(hf.ist_offen(fenster), "Händler-Fenster offen")
	var angebote := DungeonEreignisse.angebote(karte, 0, 992)
	var genutzt: Array = gs.current_run["haendler_genutzt"][str(szene._floor_id(992))]
	for i in angebote.size():
		DungeonEreignisse.tauschen(angebote[i], gs)
		genutzt.append(i)
	hf.schliessen(fenster)
	await _bilder(2)
	_check(haendler in szene._events, "alle Angebote getauscht, nichts gekauft: der Händler bleibt mit seiner Ware")
	szene._haendler_oeffnen(haendler)
	genutzt.append(DungeonEreignisse.KAUF_OFFEN)
	hf.schliessen(szene._haendler_fenster)
	await _bilder(2)
	_check(not haendler in szene._events and szene._floor_id(992) in gs.current_run["events_used"],
		"alles getauscht und ein Teil gekauft: der Händler zieht weiter")
	szene.queue_free()
	await _bilder(2)
	gs.current_run = run_vorher
	gs.party.assign(party_vorher)
	gs.reserve.assign(bank_vorher)


## Knopf des Raststätten-Fensters mit dieser Kennung (null = keiner).
func _rast_knopf(layer: Node, kennung: String) -> Button:
	for knoten in layer.find_children("*", "Button", true, false):
		if String(knoten.get_meta(&"rast_knopf", "")) == kennung and not knoten.is_queued_for_deletion() \
				and (knoten as Button).is_visible_in_tree():
			return knoten
	return null


## Raststätte (Raststaette, RaststaetteFenster): beide Reiter unter Stress im
## Bild, Bedienung nur über Fokus und Knopfdruck (wie WASD + E), dazu der Weg
## durch die Dungeon-Szene ([E] öffnet, Esc schließt, nichts wird verbraucht).
func _test_raststaette(gs: Node) -> void:
	print("Raststätte: Fenster im Bild, Brauen und Umpacken per Tastatur:")
	var rf = load("res://scripts/ui/raststaette_fenster.gd")
	var run_vorher: Dictionary = gs.current_run
	var material_vorher: Dictionary = gs.materials.duplicate()
	var vorrat_vorher: Dictionary = gs.consumables.duplicate()
	var inventare: Array = []
	for held: Combatant in gs.party:
		inventare.append(held.items.duplicate())
	gs.start_run()
	gs.materials.clear()
	for id in MaterialLibrary.ids_der_art(&"kraut"):
		gs.add_material(id, 999)
	var sprache_vorher := Loc.language
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		ConsumableLibrary.reset_cache()
		var szene := Control.new()
		szene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(szene)
		var ergebnis := {"fertig": false}
		var layer: CanvasLayer = rf.oeffnen(szene, func() -> void: ergebnis["fertig"] = true)
		await _bilder(5)
		var titel: Node = (layer.get_meta(&"box") as Node).get_child(0)
		var reiter: Array = rf.funktionen().map(func(f: Dictionary) -> StringName: return f["id"])
		_check(titel is Label and (titel as Label).text == Loc.pick("Raststätte", "Rest site")
			and reiter == [&"brauen", &"umpacken"] and _rast_knopf(layer, "reiter:brauen") != null
			and _rast_knopf(layer, "reiter:umpacken") != null,
			"%s: Titel und je Funktion ein Reiter %s" % [sprache, reiter])
		# Alle Inventare voll (Stress): kein Rezept geht, der Fokus liegt trotzdem im Fenster.
		var raus := _ausserhalb(layer)
		var rezepte := 0
		var gesperrt := 0
		for def in Raststaette.rezepte():
			var knopf := _rast_knopf(layer, "rezept:%s" % def.id)
			if knopf != null:
				rezepte += 1
				gesperrt += 1 if knopf.disabled else 0
		var fokus := root.gui_get_focus_owner()
		_check(raus.is_empty() and rezepte == Raststaette.rezepte().size() and gesperrt == rezepte - 1,
			"%s: Brauen mit %d Rezepten im Bild; volle Inventare sperren alle bis auf das Allheilmittel (%d) %s"
			% [sprache, rezepte, gesperrt, raus])
		_check(fokus is Button and not (fokus as Button).disabled and layer.is_ancestor_of(fokus),
			"%s: Fokus auf einem bedienbaren Knopf im Fenster" % sprache)
		# Platz schaffen: Held 2 gibt drei Tränke ab, dann ihn als Ziel wählen.
		var ziel: Combatant = gs.party[1]
		for i in 3:
			ziel.items.pop_back()
		_rast_knopf(layer, "held:1").pressed.emit()
		await _bilder(3)
		fokus = root.gui_get_focus_owner()
		_check(fokus is Button and String(fokus.get_meta(&"rast_knopf", "")).begins_with("rezept:")
			and _rast_knopf(layer, "held:1").disabled and _ausserhalb(layer).is_empty(),
			"%s: Held 2 gewählt, Fokus auf dem ersten Rezept" % sprache)
		var unten: Control = fokus.find_valid_focus_neighbor(SIDE_BOTTOM) if fokus != null else null
		var oben: Control = fokus.find_valid_focus_neighbor(SIDE_TOP) if fokus != null else null
		_check(unten is Button and layer.is_ancestor_of(unten) and oben is Button and layer.is_ancestor_of(oben),
			"%s: S und W führen zu Knöpfen im Fenster" % sprache)
		var mana := _rast_knopf(layer, "rezept:manatrank")
		var blueten: int = gs.material_count(&"manabluete")
		mana.grab_focus()
		mana.pressed.emit()
		await _bilder(3)
		fokus = root.gui_get_focus_owner()
		_check(ziel.items.size() == 8 and ziel.items.back() == &"manatrank" and gs.material_count(&"manabluete") == blueten - 2
			and fokus is Button and String(fokus.get_meta(&"rast_knopf", "")) == "rezept:manatrank",
			"%s: E auf „Manatrank“ braut für Held 2, der Fokus bleibt auf dem Rezept" % sprache)
		(fokus as Button).pressed.emit()
		await _bilder(2)
		(root.gui_get_focus_owner() as Button).pressed.emit()
		await _bilder(3)
		fokus = root.gui_get_focus_owner()
		_check(ziel.items.size() == 10 and _rast_knopf(layer, "rezept:manatrank").disabled
			and fokus is Button and not (fokus as Button).disabled and layer.is_ancestor_of(fokus),
			"%s: zweimal weiter gebraut, Held voll: Rezept gesperrt, Fokus bleibt im Fenster" % sprache)
		# Umpacken: Trank wählen, „Hierher“ beim Empfänger.
		var geber: Combatant = gs.party[0]
		var nehmer: Combatant = gs.party[2]
		nehmer.items.pop_back()
		nehmer.items.pop_back()
		_rast_knopf(layer, "reiter:umpacken").pressed.emit()
		await _bilder(3)
		raus = _ausserhalb(layer)
		fokus = root.gui_get_focus_owner()
		var trank_knoepfe := 0
		for knoten in layer.find_children("*", "Button", true, false):
			if String(knoten.get_meta(&"rast_knopf", "")).begins_with("trank:") and not knoten.is_queued_for_deletion():
				trank_knoepfe += 1
		_check(raus.is_empty() and trank_knoepfe >= 30 and fokus is Button
			and String(fokus.get_meta(&"rast_knopf", "")).begins_with("trank:"),
			"%s: Umpacken mit vier Inventaren (%d Trank-Knöpfe) im Bild, Fokus auf einem Trank %s"
			% [sprache, trank_knoepfe, raus])
		var sorte: StringName = geber.items[0]
		var davon := geber.item_anzahl(sorte)
		_rast_knopf(layer, "trank:0:%s" % sorte).pressed.emit()
		await _bilder(3)
		fokus = root.gui_get_focus_owner()
		_check(fokus is Button and String(fokus.get_meta(&"rast_knopf", "")) == "geben:2"
			and _rast_knopf(layer, "geben:1").disabled and _rast_knopf(layer, "geben:0") == null
			and _ausserhalb(layer).is_empty(),
			"%s: Trank gewählt, Fokus auf „Hierher“ beim Helden mit Platz; volle Helden gesperrt" % sprache)
		(fokus as Button).pressed.emit()
		await _bilder(3)
		_check(geber.item_anzahl(sorte) == davon - 1 and nehmer.items.back() == sorte and nehmer.items.size() == 9,
			"%s: E gibt einen Trank von Held 1 an Held 3" % sprache)
		fokus = root.gui_get_focus_owner()
		_check(fokus is Button and not (fokus as Button).disabled and layer.is_ancestor_of(fokus),
			"%s: danach liegt der Fokus weiter auf einem bedienbaren Knopf" % sprache)
		_check(gs.consumables == vorrat_vorher, "%s: der Vorrat bleibt unberührt" % sprache)
		rf.schliessen(layer)
		await _bilder(2)
		_check(ergebnis["fertig"] and not is_instance_valid(layer), "%s: Schließen meldet sich zurück" % sprache)
		szene.queue_free()
		await _bilder(2)
		for i in gs.party.size():
			(gs.party[i] as Combatant).items.assign(inventare[i])
	Loc.set_language(sprache_vorher)
	ConsumableLibrary.reset_cache()

	# Dungeon-Szene: [E] an der Raststätte öffnet das Fenster, Esc schließt es,
	# die Raststätte bleibt stehen (beliebig oft benutzbar).
	var dungeon: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(dungeon)
	dungeon._enemies.clear()
	dungeon._gegner_max = 0
	await _bilder(3)
	var rast: Array = dungeon._events.filter(func(e: Dictionary) -> bool:
		return e["type"] == DungeonGenerator.EventType.RASTSTAETTE)
	_check(rast.size() == 1, "Dungeon-Szene: die Ebene hat eine Raststätte")
	if rast.size() == 1:
		# Die Karte ist zufällig: ein Nachbar-Ereignis (Risiko-Truhe mit Mimic)
		# würde sonst einen Kampf starten, dessen Szene im Baum bliebe.
		dungeon._events.assign(rast)
		dungeon.player_pos = rast[0]["pos"] + Vector2(20, 0)
		await _bilder(3)
		_check(dungeon._ereignis_nah == rast[0] and dungeon.ereignis_text(rast[0]).begins_with(Loc.pick("Raststätte", "Rest site")),
			"neben der Raststätte: Hinweis mit [E]")
		dungeon.ereignis_benutzen()
		await _bilder(3)
		var ort: Vector2 = dungeon.player_pos
		_check(rf.ist_offen(dungeon._raststaette_fenster), "[E] öffnet das Fenster")
		Input.action_press(&"move_right")
		await _bilder(3)
		Input.action_release(&"move_right")
		_check(rf.ist_offen(dungeon._raststaette_fenster) and dungeon.player_pos == ort,
			"offenes Fenster hält den Helden an")
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.pressed = true
		dungeon._unhandled_input(esc)
		await _bilder(3)
		_check(not rf.ist_offen(dungeon._raststaette_fenster) and not dungeon.verlassen_offen(),
			"Esc schließt das Fenster (keine Rückfrage zum Verlassen)")
		_check(rast[0] in dungeon._events and not dungeon._floor_id(rast[0]["id"]) in gs.current_run["events_used"],
			"die Raststätte bleibt stehen und wird nicht verbraucht")
		dungeon.ereignis_benutzen()
		await _bilder(2)
		_check(rf.ist_offen(dungeon._raststaette_fenster), "ein zweites Mal benutzbar")
		rf.schliessen(dungeon._raststaette_fenster)
		await _bilder(2)
	dungeon.queue_free()
	await _bilder(2)
	_check(current_scene == null, "die Raststätten-Prüfung hat keinen Szenenwechsel ausgelöst")
	# Koop-Gast: Die Szene blendet die Raststätte beim Aufbau aus (nur _ready,
	# danach sofort wieder weg — ohne Sitzung ginge sie sonst ins Menü).
	gs.coop_guest_run = true
	var koop: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(koop)
	var koop_rast: int = koop._events.filter(func(e: Dictionary) -> bool:
		return e["type"] == DungeonGenerator.EventType.RASTSTAETTE).size()
	var koop_andere: int = koop._events.size()
	koop.free()
	gs.coop_guest_run = false
	_check(koop_rast == 0 and koop_andere > 0, "Koop-Gast: keine Raststätte, die übrigen Ereignisse bleiben (%d)" % koop_andere)
	await _bilder(2)
	gs.current_run = run_vorher
	gs.materials = material_vorher
	gs.consumables = vorrat_vorher


## Kampfbühne: die Breitenbegrenzung greift nach Messung (KampfBuehne3D.
## reihe_messung: Körper-Umriss über den Bildrand oder Nachbarn überlappen
## mehr als UEBERLAPP_TOLERANZ), unabhängig von der Gegnerzahl. Dann liegen
## die 3D-Figuren (Körper-Umriss ins Bild projiziert, bild_umriss) im Viewport,
## Nachbarn überlappen höchstens geringfügig, jede Figur steht über ihrem
## Panel. Bei 7–8 Gegnern ist der Boss in Höhe UND Fläche die größte Figur
## (Ring/Siegel/Orbit zählen nicht zur Breite, Boss-Panel breiter). Wo schon
## alles passt (normale Kämpfe mit 1–6 Gegnern, Boss mit 2 Begleitern), bleibt
## alles unverändert: nicht eng, Faktor genau 1. Panels: bis SCHILD_WUNSCH_BIS
## Gegner mindestens SCHILD_WUNSCH breit (flache Schilder), bei 6 wie
## vorgesehen.
func _test_kampf_figuren(gs: Node) -> void:
	print("Kampfbühne: breite Figuren, Verkleinern nach Messung:")
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	var ab: int = kampf_ui.FIGUR_BREITE_AB
	# [Name, Teile [Art, Anzahl, Größe, Boss], erwartet: "eng" | "passt"]
	var faelle: Array = [
		["8 Riesen-Golems", [[&"golem", 8, 1.3, false]], "eng"],
		["8 gemischt breit (Riesen)", [[&"golem", 2, 1.3, false], [&"troll", 2, 1.3, false],
			[&"baer", 2, 1.3, false], [&"schattenbestie", 2, 1.3, false]], "eng"],
		["7 Riesen-Golems", [[&"golem", 7, 1.3, false]], "eng"],
		["6 Riesen-Golems (Teilung)", [[&"golem", 6, 1.3, false]], "eng"],
		["5 Riesen-Golems", [[&"golem", 5, 1.3, false]], "passt"],
		["6 Fledermäuse", [[&"fledermaus", 6, 1.0, false]], "passt"],
		["6 Schleime", [[&"schleim", 6, 1.0, false]], "passt"],
		["Boss + 2 Golems", [[&"todesmeister", 1, 1.0, true], [&"golem", 2, 1.0, false]], "passt"],
	]
	for n in range(1, 7):
		faelle.append(["%d Golems" % n, [[&"golem", n, 1.0, false]], "passt"])
	# Bosse mit Begleitern (7 und 8 Gegner): flach/breit (Schleimgott,
	# Schattenbestie), gleich gebaut wie die Begleiter (Golem), hoch (Hexe),
	# mit Orbit (Todesmeister).
	for b in [[&"schleimgott", 6], [&"schleimgott", 7], [&"golem", 6], [&"golem", 7], [&"schattenbestie", 7],
			[&"hexenmeisterin", 7], [&"todesmeister", 6]]:
		faelle.append(["Boss %s + %d Golems" % [b[0], b[1]], [[b[0], 1, 1.0, true], [&"golem", b[1], 1.0, false]],
			"eng"])
	faelle.append(["Boss Schleimgott + 7 Riesen-Golems (Riesenwuchs)", [[&"schleimgott", 1, 1.3, true],
		[&"golem", 7, 1.3, false]], "eng"])
	for fall in faelle:
		var feinde: Array[Combatant] = []
		for teil in fall[1]:
			for i in int(teil[1]):
				var f: Combatant = EnemyFactory.build(EnemyLibrary.get_archetype(teil[0]), 3, _rng)
				f.sprite_scale *= float(teil[2])
				f.is_boss = bool(teil[3])
				feinde.append(f)
		var mit_boss := bool(fall[1][0][3])
		gs.start_run()
		gs.current_run["card"] = TestContent.karte(4711, 20)
		gs.pending_battle = {"enemy_id": -1, "is_boss": false, "enemies": feinde, "ueberraschung": 0}
		var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
		root.add_child(szene)
		await _bilder(12)
		if mit_boss:
			# Boss-Auftritt abwarten (Letterbox, Beben): danach steht die Bühne.
			await create_timer(4.0).timeout
		var buehne = szene._buehne
		var messung: Dictionary = buehne.reihe_messung()
		var rechtecke: Array[Rect2] = []
		var unter_panel := true
		var faktor_eins := true
		var panels_soll := true
		var panels_wunsch := true
		for f in feinde:
			rechtecke.append(buehne.bild_umriss(f))
			var panel: Control = szene._enemy_buttons[f]
			var fuss_x: float = buehne._kamera.unproject_position((buehne._eintraege[f]["fig"] as Node3D).global_position).x
			var pr := panel.get_global_rect()
			unter_panel = unter_panel and fuss_x > pr.position.x and fuss_x < pr.end.x
			faktor_eins = faktor_eins and float(buehne._eintraege[f]["breite_faktor"]) == 1.0 \
				and float(buehne._eintraege[f]["platz_glatt"]) < 0.0
			var soll := float(panel.get_meta(&"soll_breite"))
			panels_soll = panels_soll and is_equal_approx(panel.custom_minimum_size.x, floorf(soll))
			panels_wunsch = panels_wunsch and is_equal_approx(panel.custom_minimum_size.x,
				floorf(maxf(soll, kampf_ui.SCHILD_WUNSCH)))
		var name: String = fall[0]
		if String(fall[2]) == "passt":
			_check(not bool(messung["eng"]) and faktor_eins,
				"%s: unverändert (passt, Faktor genau 1; Ränder %.0f/%.0f px, Überlappung %.0f %%)" % [name,
				messung["links"], messung["rechts"], float(messung["ueberlapp"]) * 100.0])
			if feinde.size() <= int(kampf_ui.SCHILD_WUNSCH_BIS):
				_check(panels_wunsch, "%s: Panels mindestens in Wunschbreite (Boss-Panel nur ab %d Gegnern breiter)"
					% [name, ab])
			elif feinde.size() < ab:
				_check(panels_soll, "%s: Panels so breit wie vorgesehen (Boss-Panel nur ab %d Gegnern breiter)"
					% [name, ab])
		else:
			var bild := root.get_visible_rect().grow(1.0)
			var raus := 0
			var rand := INF
			for r in rechtecke:
				if not bild.encloses(r):
					raus += 1
				rand = minf(rand, minf(r.position.x, bild.end.x - 1.0 - r.end.x))
			var ueber := 0.0
			for i in rechtecke.size() - 1:
				var a := rechtecke[i]
				var b := rechtecke[i + 1]
				ueber = maxf(ueber, (a.end.x - b.position.x) / minf(a.size.x, b.size.x))
			_check(bool(messung["eng"]) and not faktor_eins, "%s: gemessen zu eng, Höchstbreite greift" % name)
			_check(raus == 0, "%s: alle Figuren ganz im Bild (%d ragen hinaus, kleinster Rand %.0f px)"
				% [name, raus, rand])
			_check(ueber <= 0.06, "%s: Nachbarn überlappen höchstens geringfügig (%.0f %%)" % [name, ueber * 100.0])
		_check(unter_panel, "%s: jede Figur steht über ihrem Panel" % name)
		var schilder := _schilder_frei(szene, feinde)
		_check(schilder.is_empty(), "%s: Gegner-Schilder im Bild, keines überlappt den Nachbarn %s" % [name, schilder])
		if mit_boss and feinde.size() >= ab:
			var boss_r := rechtecke[0]
			var hoch := 0.0
			var flaeche := 0.0
			for i in range(1, rechtecke.size()):
				hoch = maxf(hoch, rechtecke[i].size.y)
				flaeche = maxf(flaeche, rechtecke[i].get_area())
			_check(boss_r.size.y > hoch * 1.08 and boss_r.get_area() > flaeche * 1.15,
				"%s: Boss bleibt die größte Figur (Höhe %.0f vs. %.0f px, Fläche %.0f vs. %.0f px²)"
				% [name, boss_r.size.y, hoch, boss_r.get_area(), flaeche])
		var zeichen := await _kopfreihen_frei(szene, feinde)
		_check(zeichen.is_empty(), "%s: Kopfzeichen im Bild, frei von Schild, Nachbarreihe und Zugleiste %s"
			% [name, zeichen])
		szene.queue_free()
		await _bilder(2)
	# Ring/Siegel/Orbit zählen nicht zur Körperbreite: Schleimgott (Orbit und
	# Glutscheibe ragen weit über den Körper), Todesmeister (Orbit erkannt).
	# Skript per load(): es hängt an Autoloads.
	var buehne_skript = load("res://scripts/stil3d/kampf_buehne_3d.gd")
	var bau = load("res://scripts/stil3d/figuren_bau.gd")
	for id in [&"schleimgott", &"todesmeister"]:
		var boss: Combatant = EnemyFactory.build(EnemyLibrary.get_archetype(id), 3, _rng)
		boss.is_boss = true
		var figur: Node3D = bau.fuer_kaempfer(boss)
		var koerper: AABB = buehne_skript.koerper_umriss(figur)
		var glieder: Dictionary = figur.get_meta("glieder", {})
		var hat_orbit := glieder.has("orbit")
		# Gegenprobe: dieselbe Messung mit Orbit und Bodenschmuck.
		var ohne_meta := glieder.duplicate()
		ohne_meta.erase("orbit")
		figur.set_meta("glieder", ohne_meta)
		var boden: Array = figur.get_meta("boden_teile", [])
		figur.set_meta("boden_teile", [])
		var ganz: AABB = buehne_skript.koerper_umriss(figur)
		figur.set_meta("boden_teile", boden)
		figur.set_meta("glieder", glieder)
		var schmaler := koerper.size.x < ganz.size.x - 0.01
		_check(hat_orbit and schmaler, "%s: Körperbreite ohne Orbit/Ring/Siegel (%.2f, mit: %.2f)"
			% [id, koerper.size.x, ganz.size.x])
		figur.free()


## Gegner-Schilder (Plaketten unter den Figuren): jedes ganz im Bild, keines
## überlappt das des Nachbarn. Liefert die Verstöße (leer = alles frei).
func _schilder_frei(szene: Node, feinde: Array[Combatant]) -> Array[String]:
	var verstoesse: Array[String] = []
	var bild := root.get_visible_rect().grow(1.0)
	var vorher := Rect2()
	for i in feinde.size():
		var schild: Dictionary = szene._panels[feinde[i]].get("schild", {})
		var tafel := schild.get("root") as Control
		if tafel == null:
			verstoesse.append("#%d ohne Schild" % i)
			continue
		var r := tafel.get_global_rect()
		if not bild.encloses(r):
			verstoesse.append("#%d ragt hinaus %s" % [i, r])
		if i > 0 and r.intersects(vorher):
			verstoesse.append("#%d überlappt #%d" % [i, i - 1])
		vorher = r
	return verstoesse


## Kopfzeichen der Zustände (KampfBuehne3D, fünf je Gegner): jede Reihe ganz
## im Bild, über dem Schild ihres Gegners, neben der Reihe des Nachbarn und
## nicht hinter einem Feld der Zugleiste. Liefert die Verstöße (leer = frei).
func _kopfreihen_frei(szene: Node, feinde: Array[Combatant]) -> Array[String]:
	for f in feinde:
		for zustand in [Enums.Status.MARKED, Enums.Status.CURSED, Enums.Status.WEAKEN,
				Enums.Status.ARMOR_BREAK, Enums.Status.SLOW]:
			f.add_status(zustand, 3, 5)
	szene._refresh_all()
	await _bilder(3)
	var verstoesse: Array[String] = []
	var bild := root.get_visible_rect().grow(1.0)
	var felder: Array[Rect2] = []
	for feld in szene._turn_bar.get_children():
		if feld is Control and not feld.is_queued_for_deletion() and (feld as Control).is_visible_in_tree():
			felder.append((feld as Control).get_global_rect())
	var vorher := Rect2()
	for i in feinde.size():
		var r: Rect2 = szene._buehne.kopfreihe_bild(feinde[i])
		if not r.has_area():
			verstoesse.append("#%d ohne Reihe" % i)
			continue
		if not bild.encloses(r):
			verstoesse.append("#%d ragt hinaus %s" % [i, r])
		var tafel := (szene._panels[feinde[i]].get("schild", {}) as Dictionary).get("root") as Control
		if tafel != null and r.end.y > tafel.get_global_rect().position.y:
			verstoesse.append("#%d liegt auf dem Schild" % i)
		if i > 0 and r.intersects(vorher):
			verstoesse.append("#%d überlappt #%d" % [i, i - 1])
		for feld in felder:
			if r.intersects(feld):
				verstoesse.append("#%d hinter der Zugleiste" % i)
				break
		vorher = r
	return verstoesse


func _test_kampf_und_sieg(gs: Node) -> void:
	print("Kampf mit 8 Gegnern, allen Tränken und allen Skill-Slots:")
	gs.start_run()
	gs.current_run["card"] = TestContent.karte(4711, 60)
	for held: Combatant in gs.party:
		held.xp = held.xp_to_next() - 1  # Aufstieg nach dem Sieg
		var vorlage: Skill = held.skills[0]
		for stufe in 60:
			held.gain_xp(held.xp_to_next())  # Level 60+: alle Skill-Slots
		while held.skills.size() < held.skill_slots():
			var neu := Skill.new()
			neu.display_name = "Sehr langer Skillname Nummer %d" % held.skills.size()
			neu.blocks = vorlage.blocks.duplicate()
			held.skills.append(neu)
	var feinde: Array[Combatant] = []
	for id in [&"wolf", &"baer", &"troll", &"skelett", &"golem", &"mimic", &"spinne", &"golem"]:
		var f: Combatant = EnemyFactory.build(EnemyLibrary.get_archetype(id), 3, _rng)
		f.display_name = "Strahlender " + f.display_name
		f.loot_mult *= 8.0
		feinde.append(f)
	gs.pending_battle = {"enemy_id": -1, "is_boss": false, "enemies": feinde, "ueberraschung": 0}
	var szene = load("res://scenes/battle/battle_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(8)
	var raus := _ausserhalb(szene)
	_check(raus.is_empty(), "Befehlsmenü, Gegnerreihe und Party-Karten im Bild %s" % [raus.slice(0, 4)])
	var schilder := _schilder_frei(szene, feinde)
	_check(schilder.is_empty(), "8 Gegner mit langen Namen: Schilder im Bild, keines überlappt den Nachbarn %s" % [schilder])
	szene._show_item_menu()
	await _bilder(4)
	raus = _ausserhalb(szene)
	_check(raus.is_empty(), "Item-Menü mit allen Tränken: im Bild oder in der Liste %s" % [raus.slice(0, 4)])
	# Startfokus: der erste Trank direkt unter der Überschrift, nicht erst nach
	# einem Tastendruck, den das Fokus-Netz verbraucht.
	var item_fokus := root.gui_get_focus_owner()
	_check(item_fokus is Button and item_fokus.get_parent() == szene._action_box and item_fokus.get_index() == 1,
		"Item-Menü: Startfokus auf dem ersten Trank")
	var spalte: ScrollContainer = _scroll_vorfahr(szene._action_box)
	var kampf_ui = load("res://scripts/ui/kampf_ui.gd")
	_check(spalte != null and spalte.laeuft_ueber() and spalte.size.y <= kampf_ui.AKTIONEN_MAX_HOEHE + 0.5,
		"Befehlsspalte scrollt und bleibt höchstens %d px hoch" % int(kampf_ui.AKTIONEN_MAX_HOEHE))
	szene._show_skill_menu()
	await _bilder(4)
	raus = _ausserhalb(szene)
	_check(raus.is_empty(), "Skill-Menü mit allen Slots: im Bild oder in der Liste %s" % [raus.slice(0, 4)])
	var breit := 0.0
	for knopf in szene._action_box.get_children():
		breit = maxf(breit, (knopf as Control).size.x)
	_check(breit <= kampf_ui.AKTIONEN_MAX_BREITE + 0.5, "lange Skillnamen verbreitern die Spalte nicht (%d px)" % int(breit))
	# Nach dem langen Item-Menü: Die Spalte zeigt den vorgewählten Skill (den
	# ersten, also die Liste von oben), statt an der Stelle zu bleiben, an der
	# er beim Einhängen noch stand.
	var start_skill := root.gui_get_focus_owner()
	_check(start_skill is Button and start_skill.get_parent() == szene._action_box
		and spalte.get_global_rect().grow(1.0).encloses(start_skill.get_global_rect()) and spalte.scroll_vertical == 0,
		"Skill-Menü nach dem Item-Menü: der vorgewählte Skill liegt sichtbar in der Spalte, die Liste beginnt oben (%s, Scroll %d)"
		% [start_skill.get_global_rect() if start_skill else "-", spalte.scroll_vertical])

	print("Tooltip-Tafel bei Tastaturfokus (1280×720, 8 Gegner, volle Befehlsspalte):")
	var ui_theme = load("res://scripts/ui/ui_theme.gd")
	ui_theme._tastatur = true
	szene._show_skill_menu()
	await _tafel_abwarten(ui_theme)
	var skill_fokus := root.gui_get_focus_owner()
	var verdeckt := _tafel_verdeckt(ui_theme, [skill_fokus, spalte, szene._enemy_row])
	_check(skill_fokus is Button and skill_fokus.get_parent() == szene._action_box and verdeckt.is_empty(),
		"erster Skill: Tafel im Bild, Knopf, Befehlsspalte und Gegnerreihe frei (%s)" % verdeckt)
	# Zuletzt gewählt: der letzte Skill der langen Liste. Der Startfokus liegt
	# auf ihm, die Spalte zeigt ihn (unten am Bildrand), die Tafel steht daneben.
	var am_zug: Combatant = szene._active
	var letzter_skill: Skill = am_zug.skills[am_zug.skill_slots() - 1]
	szene._zeiger_merken(am_zug, {"kind": "skill", "skill": letzter_skill})
	szene._show_skill_menu()
	await _tafel_abwarten(ui_theme)
	var letzter := root.gui_get_focus_owner() as Button
	_check(letzter != null and letzter != skill_fokus and letzter.text.begins_with(letzter_skill.display_name)
		and spalte.scroll_vertical > 0 and spalte.get_global_rect().grow(1.0).encloses(letzter.get_global_rect()),
		"gemerkter letzter Skill: Startfokus liegt sichtbar in der gescrollten Spalte (%s)"
		% (letzter.get_global_rect() if letzter else "-"))
	verdeckt = _tafel_verdeckt(ui_theme, [letzter, spalte, szene._enemy_row])
	_check(verdeckt.is_empty(), "letzter Skill am unteren Bildrand: Tafel im Bild, nichts verdeckt (%s)" % verdeckt)
	# Zielwahl: Gegner ganz links und ganz rechts (über der Befehlsspalte).
	szene._begin_target_selection(null)
	await _tafel_abwarten(ui_theme)
	var ziel_fokus := root.gui_get_focus_owner()
	verdeckt = _tafel_verdeckt(ui_theme, [szene._enemy_row, spalte])
	_check(ziel_fokus == szene._enemy_buttons[feinde[0]] and verdeckt.is_empty(),
		"Zielwahl, Gegner links außen: Tafel im Bild, Gegnerreihe und Befehlsspalte frei (%s)" % verdeckt)
	(szene._enemy_buttons[feinde[7]] as Button).grab_focus()
	await _tafel_abwarten(ui_theme)
	verdeckt = _tafel_verdeckt(ui_theme, [szene._enemy_row, spalte])
	_check(verdeckt.is_empty(),
		"Zielwahl, Gegner rechts außen: Tafel im Bild, Gegnerreihe und Befehlsspalte frei (%s)" % verdeckt)
	var zurueck: Button = kampf_ui.zurueck_knopf(szene._action_box)
	_check(zurueck != null, "Zielwahl: „Zurück“ gefunden (KampfUi.zurueck_knopf)")
	if zurueck != null:
		zurueck.pressed.emit()
	await _bilder(2)
	_check(not szene._selecting_target and _fokus_tafel(ui_theme) == null, "Zielwahl verlassen: Tafel weg")
	ui_theme._tastatur = false

	print("Sieg mit 8-facher Beute, Aufstiegen und langen Bank-Namen:")
	var battle = szene.battle
	# Jeder Held steht eine XP vor dem Aufstieg: Die Level-Seite kommt sicher,
	# egal wie viel XP die Gruppe gibt (XP-Kurve geändert am 2026-12-09).
	for h: Combatant in battle.players:
		h.xp = h.xp_to_next() - 1
	for f: Combatant in battle.enemies:
		f.hp = 0
	battle.is_over = true
	battle.battle_ended.emit(true)
	await _bilder(10)
	var fenster: CenterContainer = null
	for kind in szene.get_children():
		if kind is CenterContainer:
			fenster = kind
	_check(fenster != null, "Ergebnisfenster offen")
	if fenster != null:
		raus = _ausserhalb(fenster)
		_check(raus.is_empty(), "Seite 1: Beute und „Weiter“ im Bild %s" % [raus.slice(0, 4)])
		var seiten_abstaende := _kopf_abstaende(fenster)
		_check(seiten_abstaende.size() >= 2 and seiten_abstaende.all(func(a: int) -> bool: return a == ui_theme.FENSTER_ABSTAND),
			"Ergebnisfenster: jede Seite mit Titel hält den Zeilenabstand des Themes %s" % [seiten_abstaende])
		# Beute-Icons: Gold + jedes Item + jedes Material (Texturen kommen im
		# nächsten Bild, verteilt) — alle gesetzt, keins ragt heraus.
		var icons := _zeilen_icons(fenster)
		# Gold, höchstens 2 Teile (Deckel) und mehrere Materialien.
		_check(int(icons[0]) >= 5 and (icons[1] as Array).is_empty(),
			"Beute-Zeilen mit Icon (%d), keins ragt heraus %s" % [icons[0], icons[1]])
		var gold_icon := false
		for l in fenster.find_children("*", "Label", true, false):
			if (l as Label).text.ends_with(" Gold") and (l as Label).get_child_count() > 0:
				gold_icon = ((l as Label).get_child(0) as TextureRect).texture != null
		_check(gold_icon, "Gold-Zeile hat das Gold-Icon")
		# Funde: W vom Knopf erreicht sie, ihre Karte steht im Bild neben dem Fenster.
		var funde := fenster.find_children("*", "BeuteZeile", true, false)
		# Besondere Teile (Boss-Affix, Regelbrecher, Wandel) wandelt der Deckel nie in
		# Gold um; bei dieser 8-fachen Beute auf hoher Stufe fallen einige davon mit.
		var normale := funde.filter(func(z: Node) -> bool: return not BeuteFilter.ist_besonders(z.gegenstand))
		var besondere := funde.size() - normale.size()
		var frei := maxi(0, 2 - besondere)  # besondere Teile belegen die Plätze zuerst
		_check(normale.size() == frei or (besondere >= 2 and normale.size() == 1),
			"Deckel: 2 Plätze, besondere Teile zuerst (%d besondere, %d gewöhnliche)" % [besondere, normale.size()])
		var start := root.gui_get_focus_owner()
		_check(start is Button, "Startfokus auf dem Knopf, nicht auf einem Fund")
		if funde.size() >= 2 and start is Button:
			var letzte = funde[funde.size() - 1]
			var vorletzte = funde[funde.size() - 2]
			var oben: Control = start.find_valid_focus_neighbor(SIDE_TOP)
			_check(oben == letzte and oben.find_valid_focus_neighbor(SIDE_TOP) == vorletzte
				and oben.find_valid_focus_neighbor(SIDE_BOTTOM) == start, "W/S läuft durch die Funde und zurück")
			oben.grab_focus()
			await _bilder(4)
			var karte: Control = letzte._karte
			var tafel_rect := (fenster.get_child(0) as Control).get_global_rect()
			_check(karte != null and karte.is_visible_in_tree()
				and root.get_visible_rect().grow(1.0).encloses(karte.get_global_rect())
				and not karte.get_global_rect().intersects(tafel_rect.grow(-1.0)),
				"Item-Karte neben dem Fenster und im Bild (%s)" % (karte.get_global_rect() if karte else "-"))
			# Große Oberfläche: die Karte schrumpft neben das Fenster, statt darauf zu liegen.
			(start as Button).grab_focus()
			await _bilder(2)
			root.content_scale_factor = 1.3
			await _bilder(4)
			oben.grab_focus()
			await _bilder(4)
			var gross: Control = letzte._karte
			var gross_rect := Rect2(gross.global_position, gross.size * gross.scale) if gross != null else Rect2()
			_check(gross != null and root.get_visible_rect().grow(1.0).encloses(gross_rect)
				and not gross_rect.intersects((fenster.get_child(0) as Control).get_global_rect().grow(-1.0)),
				"Item-Karte bei Oberfläche 1,3 neben dem Fenster und im Bild (%s)" % gross_rect)
			root.content_scale_factor = 1.0
			await _bilder(3)
			(start as Button).grab_focus()
			await _bilder(2)
			_check(not letzte.karte_offen(), "Fokus weg: Karte weg")
		var weiter: Button = null
		for b in fenster.find_children("*", "Button", true, false):
			if (b as Button).is_visible_in_tree() and (b as Button).text == Loc.pick("Weiter »", "Next »"):
				weiter = b
		_check(weiter != null, "Level-Seite folgt")
		if weiter != null:
			weiter.pressed.emit()
			await _bilder(6)
			raus = _ausserhalb(fenster)
			_check(raus.is_empty(), "Level-Seite: Bank-Zeile umbrochen, Fenster im Bild %s" % [raus.slice(0, 4)])
			var tafel := fenster.get_child(0) as Control
			_check(root.get_visible_rect().encloses(tafel.get_global_rect()), "Fenster ragt nicht aus dem Bild (%s)" % tafel.get_global_rect())
			# Abnahme: die lange Bank-Zeile bricht auf die Breite der übrigen
			# Zeilen um, statt das Fenster auf fast die ganze Bildbreite zu ziehen.
			_check(tafel.size.x < 1000.0, "Bank-Zeile zieht das Fenster nicht auf volle Breite (%d px)" % int(tafel.size.x))
			var punkte: Array[Node] = get_nodes_in_group(&"punkte_knopf")
			var draussen: bool = not punkte.is_empty()
			for knopf in punkte:
				if _scroll_vorfahr(knopf) != null:
					draussen = false
			_check(draussen, "Punkte-Knöpfe stehen unter der Liste, nicht darin (%d)" % punkte.size())
	szene.queue_free()
	gs.clear_run()
	await _bilder(3)


func _test_inventar() -> void:
	print("Inventar: 4 Helden mit 24 Zeichen langen Namen:")
	var szene = load("res://scenes/inventory/inventory_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(6)
	var raus := _ausserhalb(szene)
	_check(raus.is_empty(), "Kopfzeile, Reiter, Raster und Knöpfe im Bild %s" % [raus.slice(0, 4)])
	szene.queue_free()
	await _bilder(2)


func _test_meldung() -> void:
	print("Dungeon-Meldung: lange Truhen-Meldung bleibt neben der Minimap:")
	var hud = load("res://scripts/ui/dungeon_hud.gd").new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(hud)
	await _bilder(1)
	hud.meldung_zeigen("Legendäre Truhe: +123456 Gold!  Flammende leichte Handschuhe der Schattenabwehr!"
		+ "  (Taschen voll, wartet)  +1 Mini-Medaille!  +2 Seelenkristall!")
	await _bilder(3)
	var tafel: Control = hud._meldung_tafel
	var minimap_breite: float = load("res://scripts/ui/minimap.gd").MAX_GROESSE + 12.0
	var frei := root.get_visible_rect().size.x - minimap_breite
	_check(tafel.get_global_rect().end.x <= frei and tafel.get_global_rect().position.x >= minimap_breite,
		"Tafel endet vor der Minimap (%s)" % tafel.get_global_rect())
	hud.meldung_zeigen("+12 Gold")
	await _bilder(2)
	_check((hud._meldung as Label).autowrap_mode == TextServer.AUTOWRAP_OFF and tafel.size.x < 300.0,
		"kurze Meldung bleibt einzeilig und schmal")
	# Fund-Karte am linken Rand (vier Affixe), ohne Fokus.
	var fund := LootGenerator.roll_item_with_rarity(60, Enums.Rarity.LEGENDARY, _rng)
	hud.fund_karte_zeigen(fund, {})
	await _bilder(3)
	var karte: Control = hud._fund_karte
	_check(karte != null and root.get_visible_rect().grow(1.0).encloses(karte.get_global_rect())
		and karte.get_global_rect().end.x < frei * 0.5 and root.gui_get_focus_owner() == null,
		"Fund-Karte links im Bild, ohne Fokus (%s)" % (karte.get_global_rect() if karte else "-"))
	hud.fund_karte_weg()
	_check(not hud.fund_karte_offen(), "Fund-Karte lässt sich abräumen")
	hud.queue_free()
	await _bilder(1)


## Party-Karten unten links wachsen mit MP-Balken und Leiden-Marken in die
## Höhe, der Kopf oben links mit dem Segen-Chip in die Breite: beides bleibt
## neben Tastenhinweisen (unten rechts) und Minimap (oben rechts).
func _test_dungeon_hud(gs: Node) -> void:
	print("Dungeon-HUD: 4 Party-Karten mit allen Leiden, alle Chips samt Segen:")
	var pz = load("res://scripts/ui/party_zustand.gd")
	var minimap = load("res://scripts/ui/minimap.gd")
	var party: Array[Combatant] = gs.party
	_check(party.size() == HeroLibrary.MAX_PARTY_SIZE, "volle Party (%d)" % party.size())
	var stufen: Array[int] = []
	for held in party:
		stufen.append(held.level)
		held.level = 100
		held.stat_points = 120
		held.skill_points = 120
		held.mp = held.max_mp / 2
		for status in Combatant.BLEIBENDE_DOTS:
			held.add_status(status, -1, 12)
	party[3].set_meta(&"guest_peer", 2)  # Koop-Gast: dieselbe Karte
	var regeln: Array = Array(Sonderregeln.ALLE).map(func(r: StringName) -> String: return Sonderregeln.regel_name(r))
	regeln.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	var bild := root.get_visible_rect()
	var minimap_rect := Rect2(bild.size.x - minimap.MAX_GROESSE - 12.0, 12.0, minimap.MAX_GROESSE, minimap.MAX_GROESSE)
	var sprache_vorher := Loc.language
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		var hud = load("res://scripts/ui/dungeon_hud.gd").new()
		hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(hud)
		var werte := {
			"stufe": Loc.pick("Gegnerstufe %d", "Enemy tier %d") % 100,
			"ebene": DungeonGenerator.ebenen_text(299, true),
			"ziel": DungeonGenerator.boss_ziel_text(298, false),
			"portal": Loc.pick("Portal-Karte · zurück zu Ebene %d", "Portal map · back to floor %d") % 300,
			"serie": DungeonGenerator.serien_chip(112),
			"gegner": Loc.pick("Gegner %d", "Enemies %d") % 99,
			"gold": "Gold %d" % 9999999,
			"regel": " · ".join(regeln.slice(0, 3)),
			"tresor": Loc.pick("Tresor: Schlüssel fehlt", "Vault: key missing"),
			"segen": Loc.pick("Segen: %s", "Blessing: %s") % DungeonGenerator.segen_wirkung(&"segen_schutz"),
		}
		for i in 4:
			hud.aktualisieren("Legendäre Kristallhöhle der Stürme", werte, party)
			await _bilder(1)
		for held in party:
			hud.schaden_zeigen(held, 888)
		await _bilder(2)
		var raus := _ausserhalb(hud)
		_check(raus.is_empty(), "%s: alle Texte des HUDs im Bild %s" % [sprache, raus.slice(0, 4)])
		var leiste: Rect2 = hud._party_leiste.get_global_rect()
		var tasten: Rect2 = hud._tasten.get_global_rect()
		var kopf: Rect2 = hud._kopf.get_global_rect()
		_check(hud._karten.size() == 4 and bild.encloses(leiste), "%s: vier Karten im Bild (%s)" % [sprache, leiste])
		_check(not leiste.grow(4.0).intersects(tasten),
			"%s: Party-Karten enden vor den Tastenhinweisen (%s | %s)" % [sprache, leiste, tasten])
		# Drei eigene Helden mit je 120 Punkten; der Koop-Gast zählt nicht mit.
		_check((hud._inventar_label as Label).text.strip_edges() == Loc.pick("Inventar (360 Punkte)", "Inventory (360 points)")
			and (hud._werkstatt_label as Label).text.strip_edges() == Loc.pick("Werkstatt (360 Punkte)", "Workshop (360 points)"),
			"%s: Inventar und Werkstatt nennen die freien Punkte („%s“, „%s“)" % [sprache,
			(hud._inventar_label as Label).text.strip_edges(), (hud._werkstatt_label as Label).text.strip_edges()])
		_check(not leiste.intersects(minimap_rect) and not leiste.intersects(kopf),
			"%s: Party-Karten unter Minimap und Kopf (%s)" % [sprache, leiste])
		_check(bild.encloses(kopf) and not kopf.grow(4.0).intersects(minimap_rect),
			"%s: Kopf mit allen Chips endet vor der Minimap (%s)" % [sprache, kopf])
		hud.meldung_zeigen("Legendäre Truhe: +123456 Gold!  Flammende leichte Handschuhe der Schattenabwehr!"
			+ "  (Taschen voll, wartet)  +1 Mini-Medaille!  +2 Seelenkristall!")
		await _bilder(2)
		_check(not kopf.intersects((hud._meldung_tafel as Control).get_global_rect()),
			"%s: Kopf mit umgebrochenen Chips bleibt über der Meldung (%s | %s)" % [
			sprache, kopf, (hud._meldung_tafel as Control).get_global_rect()])
		hud.meldung_zeigen("")
		# Der Normalfall bleibt eine Zeile, so breit wie die Chips.
		var kurz := werte.duplicate()
		kurz["serie"] = ""
		kurz["regel"] = ""
		kurz["tresor"] = ""
		kurz["segen"] = ""
		kurz["portal"] = ""
		hud.aktualisieren("Legendäre Kristallhöhle der Stürme", kurz, party)
		await _bilder(2)
		var zeilen := {}
		for knoten in hud._chip_reihe.get_children():
			if (knoten as Control).visible:
				zeilen[(knoten as Control).position.y] = true
		_check(zeilen.size() == 1 and hud._kopf.size.x < kopf.size.x,
			"%s: vier Chips stehen in einer Zeile, der Kopf ist nur so breit wie nötig (%d px)" % [sprache, hud._kopf.size.x])
		hud.aktualisieren("Legendäre Kristallhöhle der Stürme", werte, party)
		await _bilder(2)
		var chip: Label = hud._chips["segen"]
		_check(chip.is_visible_in_tree() and kopf.encloses(chip.get_global_rect()), "%s: Segen-Chip im Kopf" % sprache)
		var serien_chip: Label = hud._chips["serie"]
		_check(serien_chip.is_visible_in_tree() and kopf.encloses(serien_chip.get_global_rect())
			and serien_chip.text == DungeonGenerator.serien_chip(112),
			"%s: Serien-Chip im Kopf („%s“)" % [sprache, serien_chip.text])
		var portal_chip: Label = hud._chips["portal"]
		_check(portal_chip.is_visible_in_tree() and kopf.encloses(portal_chip.get_global_rect())
			and portal_chip.text == String(werte["portal"]) and portal_chip.size.x >= portal_chip.get_combined_minimum_size().x,
			"%s: Portal-Chip im Kopf, nicht abgeschnitten („%s“)" % [sprache, portal_chip.text])
		var innen := true
		var marken_da := true
		var namen_breite := INF
		for held in party:
			var karte: Dictionary = hud._karten[held]
			var rahmen: Rect2 = (karte["root"] as Control).get_global_rect()
			for teil in ["hp", "mp", "marken", "stufe", "punkte", "name", "schaden"]:
				var c: Control = karte[teil]
				innen = innen and c.is_visible_in_tree() and rahmen.encloses(c.get_global_rect())
			marken_da = marken_da and pz.marken_texte(karte["marken"]).size() == Combatant.BLEIBENDE_DOTS.size()
			namen_breite = minf(namen_breite, (karte["name"] as Control).size.x)
		_check(innen, "%s: MP, Level, Marken, Zeichen und Schadenszahl liegen in ihrer Karte" % sprache)
		_check(marken_da, "%s: jede Karte zeigt alle drei Leiden" % sprache)
		_check(namen_breite >= 60.0, "%s: neben Level und Zeichen bleibt Platz für den Namen (%d px)" % [sprache, namen_breite])
		hud.queue_free()
		await _bilder(1)
	await _test_hud_gross(party, regeln)
	Loc.set_language(sprache_vorher)
	party[3].remove_meta(&"guest_peer")
	for i in party.size():
		party[i].level = stufen[i]
		party[i].stat_points = 0
		party[i].skill_points = 0
		party[i].mp = party[i].max_mp
		party[i].statuses.clear()


## Dasselbe HUD bei 130 % Oberfläche, so voll, wie es im Spiel werden kann:
## einmal die Portal-Karte (Portal-Chip, zwei Sonderregeln, Esc-Text mit der
## Haupt-Ebene, keine Serie), einmal der Haupt-Dungeon (Serie, Tiefenregel,
## „Portal entdeckt“), einmal die Ebene des großen Bosses mit dem längsten Namen.
func _test_hud_gross(party: Array[Combatant], regeln: Array) -> void:
	var minimap = load("res://scripts/ui/minimap.gd")
	root.content_scale_factor = 1.3
	await _bilder(2)
	var bild := root.get_visible_rect()
	var minimap_rect := Rect2(bild.size.x - minimap.MAX_GROESSE - 12.0, 12.0, minimap.MAX_GROESSE, minimap.MAX_GROESSE)
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		for art: String in ["Portal-Karte", "Haupt-Ebene", "Letzter Torwächter"]:
			var im_portal := art == "Portal-Karte"
			var beim_boss := art == "Letzter Torwächter"
			var wer := "%s, 130 %%, %s" % [sprache, art]
			var hud = load("res://scripts/ui/dungeon_hud.gd").new()
			hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			root.add_child(hud)
			if im_portal:
				hud.set_esc_text(Loc.pick("Zurück zu Ebene %d", "Back to floor %d") % 299)
			var werte := {
				"stufe": Loc.pick("Gegnerstufe %d", "Enemy tier %d") % 100,
				"ebene": Loc.pick("Boss-Ebene %d/%d", "Boss floor %d/%d") % [3, 3] if im_portal else DungeonGenerator.ebenen_text(298, false),
				"ziel": "" if im_portal else DungeonGenerator.boss_ziel_text(298, false),
				"portal": Loc.pick("Portal-Karte · zurück zu Ebene %d", "Portal map · back to floor %d") % 299 if im_portal
					else Loc.pick("Portal entdeckt", "Portal discovered"),
				"serie": "" if im_portal else DungeonGenerator.serien_chip(112),
				"gegner": Loc.pick("Gegner %d", "Enemies %d") % 99,
				"gold": "Gold %d" % 9999999,
				"regel": " · ".join(regeln.slice(0, 2 if im_portal else 1)),
				"tresor": Loc.pick("Tresor: Schlüssel fehlt", "Vault: key missing"),
				"segen": Loc.pick("Segen: %s", "Blessing: %s") % DungeonGenerator.segen_wirkung(&"segen_schutz"),
			}
			if beim_boss:  # nur Gang und Boss-Raum: kein Portal, kein Tresor, keine Regel der Tiefe
				werte.merge({"ebene": DungeonGenerator.ebenen_text(149, true), "ziel": DungeonGenerator.boss_ziel_text(149, true),
					"portal": "", "regel": "", "tresor": ""}, true)
			for i in 5:
				hud.aktualisieren("Legendäre Kristallhöhle der Stürme", werte, party)
				await _bilder(1)
			var raus := _ausserhalb(hud)
			var leiste := _hud_rect(hud._party_leiste)
			var tasten := _hud_rect(hud._tasten)
			var kopf := _hud_rect(hud._kopf)
			_check(raus.is_empty() and bild.grow(1.0).encloses(leiste) and bild.grow(1.0).encloses(kopf),
				"%s: alles im Bild %s" % [wer, raus.slice(0, 4)])
			_check(not leiste.grow(2.0).intersects(tasten), "%s: Party-Karten vor den Tastenhinweisen (%s | %s)" % [wer, leiste, tasten])
			_check(not leiste.intersects(kopf) and not leiste.intersects(minimap_rect) and not kopf.grow(2.0).intersects(minimap_rect),
				"%s: Kopf, Minimap und Party-Karten getrennt (%s | %s)" % [wer, kopf, leiste])
			var chip_name := "ebene" if beim_boss else "portal"
			var chip: Label = hud._chips[chip_name]
			_check(chip.is_visible_in_tree() and kopf.encloses(_hud_rect(chip)) and chip.text == String(werte[chip_name])
				and chip.size.x >= chip.get_combined_minimum_size().x, "%s: Chip im Kopf, nicht abgeschnitten („%s“)" % [wer, chip.text])
			if beim_boss:
				_check(chip.text.contains(GrosseBosse.anzeige_name(&"torwaechter")), "%s: die Boss-Ebene trägt seinen Namen" % wer)
			hud.queue_free()
			await _bilder(1)
	root.content_scale_factor = 1.0
	await _bilder(2)


## Rechteck samt eigener Skalierung des Knotens.
func _hud_rect(c: Control) -> Rect2:
	return Rect2(c.global_position, c.size * c.scale)


## Lauf auf dieser Haupt-Ebene (Index); alle Einstiege bis dorthin sind frei.
func _lauf_auf(gs: Node, ebene: int, run_seed := 0) -> void:
	gs.tiefste_ebene = maxi(gs.tiefste_ebene, ebene - ebene % DungeonGenerator.BOSS_ALLE)
	gs.start_run(ebene - ebene % DungeonGenerator.BOSS_ALLE, run_seed)
	if int(gs.current_run["floor"]) != ebene:
		gs.ebene_wechseln(ebene)


## Party auf Level 100 mit allen Leiden (längste Party-Zeilen).
func _party_leidend(party: Array[Combatant]) -> void:
	for held in party:
		held.level = 100
		for status in Combatant.BLEIBENDE_DOTS:
			held.add_status(status, -1, 12)


## Rastlager nach einem tiefen Boss: neuer Rekord, Einstieg, Bilanz, vier
## Party-Zeilen mit langen Namen und allen Leiden, zwei Zeilen zur Serie,
## darunter Inventar und Werkstatt mit den freien Punkten und beide Wege mit
## ihrem Zusatz zur Heilung. Bei 130 % dazu der große
## Boss mit dem längsten Namen.
func _test_rastlager(gs: Node) -> void:
	print("Rastlager: Party-Zeilen mit langen Namen und allen Leiden, beschriftete Knöpfe:")
	var run_vorher: Dictionary = gs.current_run
	var tiefste_vorher: int = gs.tiefste_ebene
	var grosse_vorher: Dictionary = gs.grosse_bosse.duplicate(true)
	var gold_vorher: int = gs.gold
	var material_vorher: Dictionary = gs.materials.duplicate()
	var party: Array[Combatant] = gs.party
	var stufen: Array[int] = []
	for held in party:
		stufen.append(held.level)
	var sprache_vorher := Loc.language
	for groesse in GROESSEN:
		root.content_scale_factor = groesse
		# [Sprache, Boss-Ebene (Index)]: Ebene 300 (dreistellig im Knopf), bei
		# 130 % dazu Ebene 150 („Der Letzte Torwächter“).
		var faelle: Array = [["de", 299], ["en", 299]]
		if groesse > 1.0:
			faelle.append_array([["de", 149], ["en", 149]])
		for fall: Array in faelle:
			var sprache: String = fall[0]
			var ebene: int = fall[1]
			Loc.set_language(sprache)
			var wer := "%s, %d %%, Ebene %d" % [sprache, roundi(groesse * 100.0), ebene + 1]
			gs.tiefste_ebene = ebene - 2
			_lauf_auf(gs, ebene)
			gs.current_run["bilanz"] = _grosse_bilanz()
			gs.current_run["boss_defeated"] = true
			gs.boss_besiegt(ebene)  # wie der Kampf: der Einstieg ist gesichert
			gs.boss_wahlen.clear()  # nur das Rastlager, die Wahl hat ihre eigene Prüfung
			# Die längsten Zeilen zur Serie: Der Boss zählt nicht, und die
			# Rückkehr nennt das Ende einer dreistelligen Serie.
			gs.current_run["serie"] = 112
			gs.current_run["boss_zaehlt"] = false
			_party_leidend(party)
			for held in party:
				held.stat_points = 2
				held.skill_points = 1 if held == party[0] else 0
			var szene := await _dungeon_laden()
			_check(szene._abschluss != null, "%s: Rastlager offen" % wer)
			if szene._abschluss != null:
				var fehler := _fenster_fehler(szene._abschluss)
				_check(fehler.is_empty(), "%s: Fenster im Bild, Fokus eingesperrt %s" % [wer, fehler.slice(0, 5)])
				var texte := _texte(szene._abschluss)
				var knoepfe := _texte(szene._abschluss, "Button")
				var zeilen := 0
				for held in party:
					for text in texte:
						if text.begins_with(held.display_name):
							zeilen += 1
							break
				_check(zeilen == party.size() and knoepfe == ([
					"[I] " + Loc.pick("Inventar (8 Punkte)", "Inventory (8 points)"),
					"[K] " + Loc.pick("Werkstatt (1 Punkt)", "Workshop (1 point)"),
					Loc.pick("Weiter hinab (Ebene %d) — ohne Heilung", "Descend further (floor %d) — no healing") % (ebene + 2),
					Loc.pick("Zurück in die Stadt — Party wird geheilt", "Back to town — party is healed")] as Array[String]),
					"%s: %d Party-Zeilen, vier Knöpfe %s" % [wer, zeilen, knoepfe])
				var fokus := root.gui_get_focus_owner() as Button
				_check(fokus != null and fokus.text.begins_with(Loc.pick("Weiter hinab", "Descend further")),
					"%s: der Vorfokus liegt auf „Weiter hinab“" % wer)
				var erwartet: Array[String] = [Loc.pick("Boss der Ebene 300 besiegt.", "Boss of floor 300 defeated.") if ebene == 299
						else Loc.pick("Der Letzte Torwächter, großer Boss der Ebene 150, besiegt.",
						"The Last Gatekeeper, great boss of floor 150, defeated."),
					Loc.pick("Neuer tiefster Boss.", "New deepest boss."),
					Loc.pick("Einstieg bis Ebene %d möglich.", "Entry up to floor %d available.") % (ebene + 2)]
				erwartet.append_array(szene.rastlager_serie_zeilen())
				var fehlend := _fehlende(erwartet, texte)
				_check(erwartet.size() == 5 and erwartet[3].contains("112") and erwartet[4].contains("112") and fehlend.is_empty(),
					"%s: Boss, Rekord, Einstieg und zwei Zeilen zur Serie — fehlend: %s" % [wer, fehlend])
			szene.queue_free()
			await _bilder(2)
	root.content_scale_factor = 1.0
	Loc.set_language(sprache_vorher)
	for i in party.size():
		party[i].level = stufen[i]
		party[i].stat_points = 0
		party[i].skill_points = 0
		party[i].statuses.clear()
	gs.current_run = run_vorher
	gs.tiefste_ebene = tiefste_vorher
	gs.grosse_bosse = grosse_vorher
	gs.gold = gold_vorher
	gs.materials = material_vorher
	await _bilder(2)


## Rückfrage nach Esc. Im Haupt-Dungeon mit allen Zeilen: was bleibt,
## Wiedereinstieg, Ende einer dreistelligen Serie, Heilung. In der Portal-Karte
## endet nur sie. Vorfokus auf „Zurück“.
func _test_verlassen_fenster(gs: Node) -> void:
	print("Dungeon verlassen: Rückfrage im Haupt-Dungeon und in der Portal-Karte:")
	var run_vorher: Dictionary = gs.current_run
	var tiefste_vorher: int = gs.tiefste_ebene
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	var sprache_vorher := Loc.language
	for groesse in GROESSEN:
		root.content_scale_factor = groesse
		for sprache in ["de", "en"]:
			Loc.set_language(sprache)
			for im_portal in [false, true]:
				var wer := "%s, %d %%, %s" % [sprache, roundi(groesse * 100.0), "Portal-Karte" if im_portal else "Haupt-Dungeon"]
				gs.tiefste_ebene = 300
				_lauf_auf(gs, 300)
				gs.current_run["serie"] = 112
				var erwartet: Array[String] = gs.lauf_ende_zeilen()
				var titel := Loc.pick("Dungeon verlassen?", "Leave the dungeon?")
				var gehen := Loc.pick("Dungeon verlassen", "Leave the dungeon")
				if im_portal:
					gs.portal_betreten(TestContent.portal_karte(95, 3), 1, 300)
					erwartet = [Loc.pick("Die Portal-Karte endet. XP und Beute bleiben.", "The portal map ends. XP and loot are kept."),
						Loc.pick("Rückkehr zu Ebene 301, ohne Heilung.", "Return to floor 301, no healing.")]
					titel = Loc.pick("Portal-Karte verlassen?", "Leave the portal map?")
					gehen = Loc.pick("Portal-Karte verlassen", "Leave the portal map")
				var szene := await _dungeon_laden()
				szene._unhandled_input(esc)
				await _bilder(3)
				_check(szene.verlassen_offen(), "%s: Esc öffnet die Rückfrage" % wer)
				if szene.verlassen_offen():
					var fenster: Control = szene._verlassen_fenster
					var texte := _texte(fenster)
					var fehlend := _fehlende(erwartet, texte)
					_check(erwartet.size() == (2 if im_portal else 4) and fehlend.is_empty() and titel in texte
						and texte.size() == erwartet.size() + 1, "%s: Titel und genau diese Zeilen — fehlend: %s" % [wer, fehlend])
					var fehler := _fenster_fehler(fenster)
					_check(fehler.is_empty(), "%s: Fenster im Bild, Fokus eingesperrt %s" % [wer, fehler.slice(0, 5)])
					var knoepfe := _texte(fenster, "Button")
					var fokus := root.gui_get_focus_owner() as Button
					_check(knoepfe == ([Loc.pick("Zurück (Esc)", "Back (Esc)"), gehen] as Array[String])
						and fokus != null and fokus.text == knoepfe[0], "%s: Vorfokus auf „Zurück“ %s" % [wer, knoepfe])
				szene.queue_free()
				await _bilder(2)
	root.content_scale_factor = 1.0
	Loc.set_language(sprache_vorher)
	gs.current_run = run_vorher
	gs.tiefste_ebene = tiefste_vorher
	await _bilder(2)


## Rückfrage vor dem Portal und Ergebnis der Portal-Karte: die Portal-Karte mit
## den längsten Affix- und Regeltexten aus vielen Läufen, große Bilanz, Party
## mit langen Namen und allen Leiden.
func _test_portal_fenster(gs: Node) -> void:
	print("Portal: Rückfrage und Ergebnisfenster mit langen Texten:")
	const EBENE := 298  # Ebene 299: normale Ebene, Rückweg dreistellig
	var run_vorher: Dictionary = gs.current_run
	var tiefste_vorher: int = gs.tiefste_ebene
	var party: Array[Combatant] = gs.party
	var stufen: Array[int] = []
	for held in party:
		stufen.append(held.level)
	# Der Lauf, dessen Portal-Karte am meisten zu sagen hat.
	var bester := 0
	var laenge := -1
	for run_seed in range(1, 3000):
		if not DungeonPortale.hat_portal(EBENE, run_seed):
			continue
		var karte := PortalKarte.fuer_portal(run_seed, EBENE)
		var text := "".join(CardFactory.affix_texte(karte)) + Sonderregeln.zeile(karte)
		if text.length() > laenge:
			laenge = text.length()
			bester = run_seed
	_check(laenge > 100, "Portal-Karte mit langen Affixen und Regeln gefunden (Lauf %d, %d Zeichen)" % [bester, laenge])
	var sprache_vorher := Loc.language
	for groesse in GROESSEN:
		root.content_scale_factor = groesse
		for sprache in ["de", "en"]:
			Loc.set_language(sprache)
			var wer := "%s, %d %%" % [sprache, roundi(groesse * 100.0)]
			_lauf_auf(gs, EBENE, bester)
			_party_leidend(party)
			var ziel := PortalKarte.fuer_portal(bester, EBENE)
			var szene := await _dungeon_laden()
			var portale: Array = szene._events.filter(func(e: Dictionary) -> bool:
				return e["type"] == DungeonGenerator.EventType.PORTAL)
			_check(portale.size() == 1, "%s: ein Portal auf der Ebene" % wer)
			if portale.size() == 1:
				szene._portal_fragen(portale[0])
				await _bilder(3)
				_check(szene.portal_offen(), "%s: Rückfrage offen" % wer)
				if szene.portal_offen():
					var fenster: Control = szene._portal_fenster
					var fehler := _fenster_fehler(fenster)
					_check(fehler.is_empty(), "%s: Rückfrage im Bild, Fokus eingesperrt %s" % [wer, fehler.slice(0, 5)])
					var erwartet: Array[String] = [Loc.pick("Portal betreten?", "Enter the portal?"),
						CardFactory.karten_kopf(ziel), "  ·  ".join(CardFactory.affix_texte(ziel)), Sonderregeln.zeile(ziel),
						Loc.pick("Die Party wird nicht geheilt.", "The party is not healed."),
						Loc.pick("Rückkehr zu Ebene 299. Eine Niederlage beendet den ganzen Lauf.",
							"Return to floor 299. A defeat ends the whole run.")]
					var texte := _texte(fenster)
					var fehlend := _fehlende(erwartet, texte)
					var stufe_text := Loc.pick("Gegnerstufe %d", "Enemy tier %d") % DungeonGenerator.gegner_stufe(ziel, ziel.portal_ebenen)
					_check(fehlend.is_empty() and _zeile_mit(texte, stufe_text, CardFactory.biome_name(ziel.biome)),
						"%s: Karte, Stufe, Biom, Affixe, Regel, Heilung und Rückweg — fehlend: %s" % [wer, fehlend])
					var knoepfe := _texte(fenster, "Button")
					var fokus := root.gui_get_focus_owner() as Button
					_check(knoepfe == ([Loc.pick("Zurück (Esc)", "Back (Esc)"), Loc.pick("Portal betreten", "Enter the portal")] as Array[String])
						and fokus != null and fokus.text == knoepfe[0], "%s: Vorfokus auf „Zurück“ %s" % [wer, knoepfe])
			szene.queue_free()
			await _bilder(2)
			# Der Portal-Boss ist besiegt: das Ergebnisfenster.
			_check(gs.portal_betreten(ziel, 1, EBENE), "%s: Portal betreten" % wer)
			gs.ebene_wechseln(ziel.portal_ebenen)
			gs.current_run["boss_defeated"] = true
			gs.current_run["bilanz"] = _grosse_bilanz()
			szene = await _dungeon_laden()
			_check(szene._abschluss != null, "%s: Ergebnisfenster offen" % wer)
			if szene._abschluss != null:
				var fehler := _fenster_fehler(szene._abschluss)
				_check(fehler.is_empty(), "%s: Ergebnis im Bild, Fokus eingesperrt %s" % [wer, fehler.slice(0, 5)])
				var texte := _texte(szene._abschluss)
				var praemie: Dictionary = gs.portal_praemie(ziel)
				var fehlend := _fehlende([Loc.pick("Portal-Karte abgeschlossen", "Portal map completed"),
					CardFactory.karten_kopf(ziel), Loc.pick("Die Party wird nicht geheilt.", "The party is not healed.")] as Array[String], texte)
				_check(fehlend.is_empty() and _zeile_mit(texte, "+%d" % int(praemie["gold"]), MaterialLibrary.display_name(praemie["material_id"])),
					"%s: Titel, Karte und Abschlussprämie — fehlend: %s" % [wer, fehlend])
				var knoepfe := _texte(szene._abschluss, "Button")
				_check(knoepfe == ([Loc.pick("Zurück zu Ebene 299", "Back to floor 299")] as Array[String]),
					"%s: ein Knopf zurück %s" % [wer, knoepfe])
			szene.queue_free()
			await _bilder(2)
	root.content_scale_factor = 1.0
	Loc.set_language(sprache_vorher)
	for i in party.size():
		party[i].level = stufen[i]
		party[i].statuses.clear()
	gs.current_run = run_vorher
	gs.tiefste_ebene = tiefste_vorher
	await _bilder(2)


## Einstiegsfenster am Dungeon-Tor: dreistellige Ebenen, Auswahl und ein
## langer letzter Lauf. Der Lauf steckt in der Scroll-Liste, Start, Vorschau,
## Sprünge und Zurück bleiben im Bild.
func _test_einstiegsfenster(gs: Node) -> void:
	print("Einstiegsfenster der Stadt mit langem letzten Lauf:")
	var run_vorher: Dictionary = gs.current_run
	var tiefste_vorher: int = gs.tiefste_ebene
	var letzter_vorher: Dictionary = gs.letzter_lauf
	var grosse_vorher: Dictionary = gs.grosse_bosse
	gs.current_run = {}
	gs.tiefste_ebene = 300
	gs.grosse_bosse = {}  # alle zehn offen: der längste Name und die längste Liste
	gs.letzter_lauf = {"einstieg": 298, "ebene": 300, "ausgang": gs.AUSGANG_NIEDERLAGE, "serie": 112,
		"bilanz": _grosse_bilanz(true), "ende_s": 0.0, "portale": 12}
	var sprache_vorher := Loc.language
	for groesse in GROESSEN:
		root.content_scale_factor = groesse
		for sprache in ["de", "en"]:
			Loc.set_language(sprache)
			var wer := "%s, %d %%" % [sprache, roundi(groesse * 100.0)]
			var stadt: Node = load("res://scenes/hub/stadt.tscn").instantiate()
			root.add_child(stadt)
			await _bilder(4)
			stadt._betreten(&"portal")
			await _bilder(4)
			_check(stadt.eigenes_fenster_offen(), "%s: Fenster offen" % wer)
			if stadt.eigenes_fenster_offen():
				stadt._einstieg_setzen(300)
				await _bilder(3)
				var fenster: Control = stadt._fenster
				var fehler := _fenster_fehler(fenster)
				_check(fehler.is_empty(), "%s: Fenster im Bild, Fokus eingesperrt %s" % [wer, fehler.slice(0, 5)])
				var texte := _texte(fenster)
				var erwartet: Array[String] = [Loc.pick("Dungeon-Tor", "Dungeon Gate"),
					Loc.pick("Tiefster besiegter Boss: Ebene 300", "Deepest boss defeated: floor 300"), stadt.einstieg_vorschau_text(300)]
				var grosse: Array[String] = stadt.grosse_bosse_zeilen()
				_check(grosse.size() == 2 and grosse[0].contains(GrosseBosse.anzeige_name(&"torwaechter")) and grosse[1].ends_with(" 15, 30, 45, 60, 75, 90, 105, 120, 135"),
					"%s: nächster großer Boss mit dem längsten Namen, neun weitere offen %s" % [wer, grosse])
				erwartet.append_array(grosse)
				erwartet.append(stadt.traenke_zeile())
				erwartet.append_array(stadt.portal_zeilen())
				var fehlend := _fehlende(erwartet, texte)
				_check(fehlend.is_empty() and erwartet.size() >= 12, "%s: tiefster Boss, große Bosse, Tränke, letzter Lauf und Vorschau — fehlend: %s" % [wer, fehlend])
				stadt._einstieg_setzen(147)  # Vorschau „Großer Boss auf Ebene 150“
				await _bilder(3)
				fehler = _fenster_fehler(fenster)
				_check(fehler.is_empty() and _texte(fenster).has(stadt.einstieg_vorschau_text(147)),
					"%s: auch mit der Vorschau auf den großen Boss im Bild %s" % [wer, fehler.slice(0, 5)])
				stadt._einstieg_setzen(300)
				await _bilder(3)
				var knoepfe := _texte(fenster, "Button")
				_check(knoepfe == (["‹", Loc.pick("Betreten ab Ebene 301", "Enter from floor 301"), "›", Loc.pick("Ebene 1", "Floor 1"),
					Loc.pick("Tiefster Einstieg (301)", "Deepest entry (301)"), Loc.pick("Zurück (Esc)", "Back (Esc)")] as Array[String]),
					"%s: alle Knöpfe da %s" % [wer, knoepfe])
				# Nur der letzte Lauf darf scrollen; Vorschau und Knöpfe stehen frei.
				var in_liste := 0
				for knoten in fenster.find_children("*", "Button", true, false):
					in_liste += 1 if _scroll_vorfahr(knoten) != null else 0
				var listen := fenster.find_children("*", "ScrollContainer", true, false)
				_check(in_liste == 0 and _scroll_vorfahr(stadt._einstieg_vorschau) == null and listen.size() == 1
					and (listen[0] as ScrollContainer).follow_focus and (listen[0] as Control).size.y >= 40.0,
					"%s: nur die Zeilen des Laufs liegen in der Scroll-Liste (%d px hoch)" % [wer,
					int((listen[0] as Control).size.y) if not listen.is_empty() else 0])
			stadt.queue_free()
			await _bilder(2)
	root.content_scale_factor = 1.0
	Loc.set_language(sprache_vorher)
	gs.current_run = run_vorher
	gs.tiefste_ebene = tiefste_vorher
	gs.grosse_bosse = grosse_vorher
	gs.letzter_lauf = letzter_vorher
	await _bilder(2)


## Taverne: Trainingspreis nach Wiedergeburten. Der Aufpreis steht als Zeile
## am Helden, der Preis mit Tausendertrennung; auch der Deckelpreis (neun
## Wiedergeburten, 22 Ziffern mit Trennern) bleibt in der Spalte. Ein Preis
## mit Aufpreis kauft erst beim zweiten Druck auf denselben Knopf.
func _test_taverne_training(gs: Node) -> void:
	print("Taverne: Training mit Wiedergeburts-Aufpreis:")
	var party: Array[Combatant] = gs.party
	var stufen: Array[int] = []
	for held in party:
		stufen.append(held.level)
		held.level = 105
	var deckel: Combatant = gs.reserve[0]
	var einmal: Combatant = gs.reserve[1]
	var ohne: Combatant = gs.reserve[2]
	# Die Bank hat in den Kämpfen davor mittrainiert: zurück auf Level 1.
	var bank_stand: Array = []
	for held: Combatant in [deckel, einmal, ohne]:
		bank_stand.append([held, held.level, held.xp])
		held.level = 1
		held.xp = 0
	deckel.rebirths = 9
	einmal.rebirths = 1
	var gold_vorher: int = gs.gold
	var preis_einmal: int = gs.training_kosten(einmal)
	var preis_ohne: int = gs.training_kosten(ohne)
	var sprache_vorher := Loc.language
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		gs.gold = preis_einmal + preis_ohne
		var szene: Node = load("res://scenes/hub/tavern.tscn").instantiate()
		root.add_child(szene)
		await _bilder(4)
		var raus := _ausserhalb(szene)
		var spalte: Rect2 = _scroll_vorfahr(szene._reserve_box).get_global_rect().grow(1.0)
		var ragt: Array[String] = []
		for knoten in szene._reserve_box.find_children("*", "Control", true, false):
			var c := knoten as Control
			if (c is BaseButton or c is Label) and c.is_visible_in_tree() \
					and (c.get_global_rect().position.x < spalte.position.x or c.get_global_rect().end.x > spalte.end.x):
				ragt.append("%s %s" % [c.get_class(), c.get_global_rect()])
		_check(raus.is_empty() and ragt.is_empty(), "%s: Bank-Zeilen bleiben in Bild und Spalte %s %s" % [sprache, raus.slice(0, 3), ragt.slice(0, 3)])
		var zeilen: Array = szene._reserve_box.get_children()
		var texte_deckel: Array[String] = []
		for label in (zeilen[0] as Node).find_children("*", "Label", true, false):
			texte_deckel.append((label as Label).text)
		var knopf_deckel := _training_knopf(zeilen[0])
		_check(gs.training_aufpreis_zeile(deckel) in texte_deckel and knopf_deckel != null and knopf_deckel.disabled
			and knopf_deckel.text.contains(Loc.ganzzahl(gs.training_kosten(deckel)))
			and knopf_deckel.text.contains("1%s725%s225%s000" % ([".", ".", "."] if sprache == "de" else [",", ",", ","])),
			"%s: Deckelpreis mit Tausendertrennung im Knopf, Aufpreis als Zeile („%s“)" % [sprache, gs.training_aufpreis_zeile(deckel)])
		var texte_ohne: Array[String] = []
		for label in (zeilen[2] as Node).find_children("*", "Label", true, false):
			texte_ohne.append((label as Label).text)
		_check(not "\n".join(texte_ohne).contains("×"), "%s: Held ohne Wiedergeburt hat keine Aufpreis-Zeile" % sprache)
		if sprache == "de":
			# Erster Druck: nur die Rückfrage im Knopf, der Fokus bleibt darauf.
			var knopf := _training_knopf(zeilen[1])
			knopf.grab_focus()
			knopf.pressed.emit()
			await _bilder(3)
			knopf = _training_knopf(szene._reserve_box.get_children()[1])
			_check(einmal.level == 1 and gs.gold == preis_einmal + preis_ohne and knopf != null
				and knopf.text == gs.training_knopf_text(100, preis_einmal, true),
				"erster Druck kauft nicht: Rückfrage im Knopf („%s“)" % (knopf.text.replace("\n", " · ") if knopf != null else ""))
			_check(root.gui_get_focus_owner() == knopf, "der Fokus bleibt auf dem Trainingsknopf")
			# Jeder andere Neuaufbau verwirft die Rückfrage.
			szene._refresh()
			await _bilder(3)
			knopf = _training_knopf(szene._reserve_box.get_children()[1])
			_check(knopf != null and knopf.text == gs.training_knopf_text(100, preis_einmal) and einmal.level == 1,
				"ein Neuaufbau verwirft die Rückfrage")
			# Zwei Drücke hintereinander kaufen.
			knopf.grab_focus()
			knopf.pressed.emit()
			await _bilder(3)
			knopf = _training_knopf(szene._reserve_box.get_children()[1])
			knopf.pressed.emit()
			await _bilder(3)
			_check(einmal.level == 100 and gs.gold == preis_ohne, "zweiter Druck auf denselben Knopf kauft (Level %d)" % einmal.level)
			# Ohne Aufpreis kauft der erste Druck wie bisher.
			knopf = _training_knopf(szene._reserve_box.get_children()[2])
			knopf.pressed.emit()
			await _bilder(3)
			_check(ohne.level == 100 and gs.gold == 0, "ohne Aufpreis kauft der erste Druck (Level %d)" % ohne.level)
			einmal.level = 1
			einmal.xp = 0
			ohne.level = 1
			ohne.xp = 0
		szene.queue_free()
		await _bilder(2)
	Loc.set_language(sprache_vorher)
	deckel.rebirths = 0
	einmal.rebirths = 0
	for stand in bank_stand:
		(stand[0] as Combatant).level = stand[1]
		(stand[0] as Combatant).xp = stand[2]
	gs.gold = gold_vorher
	for i in party.size():
		party[i].level = stufen[i]


## Der Trainingsknopf einer Bank-Zeile der Taverne (zweizeilig, mit Preis).
func _training_knopf(zeile: Node) -> Button:
	for knoten in zeile.find_children("*", "Button", true, false):
		if (knoten as Button).text.contains("\n") and not knoten is OptionButton:
			return knoten
	return null


func _test_follow_focus() -> void:
	print("Scroll-Listen folgen dem Tastatur-Fokus (WASD erreicht alles):")
	for pfad in ["res://scenes/hub/shop_scene.tscn", "res://scenes/hub/tavern.tscn", "res://scenes/hub/lexicon.tscn",
			"res://scenes/workshop/training.tscn", "res://scenes/workshop/skill_workshop.tscn",
			"res://scenes/inventory/inventory_scene.tscn"]:
		var szene: Node = load(pfad).instantiate()
		root.add_child(szene)
		await _bilder(3)
		var ohne: Array[String] = []
		var listen := szene.find_children("*", "ScrollContainer", true, false)
		for sc in listen:
			if (sc as Control).get_window() != root:
				continue  # Listen in Aufklapp-Menüs (PopupMenu) scrollen selbst
			if not (sc as ScrollContainer).follow_focus:
				ohne.append(str(sc.get_path()).get_file())
		_check(not listen.is_empty() and ohne.is_empty(), "%s: %d Listen, alle folgen dem Fokus %s" % [
			pfad.get_file(), listen.size(), ohne])
		szene.queue_free()
		await _bilder(2)


func _test_haendler_schmiede_icons() -> void:
	print("Icons bei Händler (Ausrüstung) und Schmiede („Kann werden“, Ergebnis):")
	var shop: Node = load("res://scenes/hub/shop_scene.tscn").instantiate()
	root.add_child(shop)
	await _bilder(3)
	var mit_icon := 0
	for k in Smith.KATEGORIEN:
		for b in shop.find_children("*", "Button", true, false):
			if (b as Button).text.begins_with(Smith.kategorie_name(k) + "\n") and (b as Button).icon != null:
				mit_icon += 1
	_check(mit_icon == Smith.KATEGORIEN.size(), "Ausrüstungs-Knöpfe mit Icon (%d/%d)" % [mit_icon, Smith.KATEGORIEN.size()])
	shop._gekauft = LootGenerator.roll_item_with_rarity(20, Enums.Rarity.EPIC, _rng)
	shop._refresh()
	await _bilder(3)
	_check(_karten_icon(shop), "gekaufte Item-Karte zeigt das Icon im Kopf")
	shop.queue_free()
	await _bilder(2)
	var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
	root.add_child(schmiede)
	for kategorie in [&"ruestung", &"nebenhand"]:
		schmiede._kategorie = kategorie
		schmiede._level = 60
		schmiede._refresh()
		await _bilder(3)
		var icons := _zeilen_icons(schmiede)
		var soll: int = Smith.moegliche_basen(kategorie, schmiede._level).size()
		_check(int(icons[0]) == soll and (icons[1] as Array).is_empty(),
			"Schmiede %s: jede mögliche Basis mit Icon (%d/%d), keins ragt heraus %s" % [kategorie, icons[0], soll, icons[1]])
		# Große drehende Vorschau: zeigt nur, was entstehen kann, und wechselt durch.
		var basen: Array = Smith.moegliche_basen(kategorie, schmiede._level)
		var gesehen := {}
		for i in basen.size():
			gesehen[schmiede._vorschau.gezeigt().id] = true
			schmiede._vorschau.weiter()
		_check(schmiede._vorschau.is_visible_in_tree() and gesehen.size() == soll,
			"Schmiede %s: Vorschau zeigt jede mögliche Basis (%d/%d)" % [kategorie, gesehen.size(), soll])
	var vorher: ItemBase = schmiede._vorschau.gezeigt()
	schmiede._refresh()
	_check(schmiede._vorschau.gezeigt() == vorher, "Vorschau läuft beim Neuzeichnen weiter")
	schmiede._ergebnis = LootGenerator.roll_item_with_rarity(20, Enums.Rarity.RARE, _rng)
	schmiede._ergebnis_text = "Probe"
	schmiede._refresh()
	await _bilder(3)
	_check(_karten_icon(schmiede), "Schmiede-Ergebnis: Item-Karte mit Icon")
	_check(not schmiede._vorschau.visible, "mit Ergebnis macht die Vorschau der Karte Platz")
	var raus := _ausserhalb(schmiede)
	_check(raus.is_empty(), "Schmiede mit Icons: alles im Bild %s" % [raus.slice(0, 4)])
	schmiede.queue_free()
	await _bilder(2)


## Spielstände: ein belegter Slot zeigt jeden Helden mit Bild, Name und Level.
func _test_spielstand_portraets(gs: Node) -> void:
	print("Spielstände: Heldenporträts in belegten Slots:")
	var szene: Node = load("res://scenes/hub/saves.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	var party: Array = []
	for member in gs.party:
		party.append(member.to_dict())
	var reihe: Control = szene._helden_reihe(party)
	szene.add_child(reihe)
	await _bilder(1)
	var texte: Array[String] = []
	for label in reihe.find_children("*", "Label", true, false):
		texte.append((label as Label).text)
	var bilder := reihe.find_children("*", "TextureRect", true, false).size()
	_check(not party.is_empty() and bilder == party.size() and texte.has(gs.party[0].display_name)
		and texte.has("Lv %d" % gs.party[0].level), "je Held Bild, Name und Level (%d/%d)" % [bilder, party.size()])
	szene.queue_free()
	await _bilder(2)


## Item-Karte mit allen Affix-Arten (fest, prozentual, Skill-Affix, Boss-Affix,
## Regelbrecher) samt Spanne und Güte, mit Vergleich: bleibt im Bild (DE + EN).
func _test_item_karte_affixe() -> void:
	print("Item-Karte: längste Affix-Zeilen mit Spanne und Güte:")
	var sprache_vorher := Loc.language
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		ItemLibrary.reset_cache()
		BlockLibrary.reset_cache()
		var item := ItemLibrary.make_item(&"ruestung_schwer", 999)
		item.rarity = Enums.Rarity.LEGENDARY
		for id in [&"gehaertet", &"p_vitality_3", &"s_faeulnis_2", &"s_nachschlag", &"boss_golem_panzer",
				&"waffenfreiheit"]:
			item.affixes.append(ItemLibrary.get_affix(id))
			item.affix_rolls.append(1.37)
		var vergleich := ItemLibrary.make_item(&"ruestung_schwer", 990)
		var karte := ItemInfo.karte(item, vergleich, true)
		root.add_child(karte)
		await _bilder(3)
		var bild := root.get_visible_rect()
		_check(bild.encloses(Rect2(Vector2.ZERO, karte.size)) and karte.size.y <= bild.size.y * 0.85,
			"%s: Item-Karte %s passt ins Bild %s" % [sprache, karte.size, bild.size])
		karte.queue_free()
		await _bilder(1)
	Loc.set_language(sprache_vorher)
	ItemLibrary.reset_cache()
	BlockLibrary.reset_cache()


## Eine Item-Karte (Rand in Raritätsfarbe) mit Icon im Kopf?
func _karten_icon(szene: Node) -> bool:
	# Item-Karte (ItemInfo.karte) mit dem Item-Icon im Kopf.
	for k in szene.find_children("*", "PanelContainer", true, false):
		if not k.has_meta(&"item_karte"):
			continue
		for bild in k.find_children("*", "TextureRect", true, false):
			if (bild as TextureRect).texture != null:
				return true
	return false
