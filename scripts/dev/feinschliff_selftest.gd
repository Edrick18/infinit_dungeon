extends SceneTree
## Headless-Selbsttest „Feinschliff“ (2026-11-02): englische Item-Namen ganz
## englisch (alle Basis×Präfix×Suffix-Kombinationen), deutsche Namen
## unverändert (Prüfsumme über alle Kombinationen), Namen hängen nur an IDs
## (Sprachwechsel bei schon erzeugten Items), gesperrte Knöpfe sind nicht
## per Tastatur erreichbar (zentral über UiTheme, auch im Taschen-voll-
## Fenster), Icons in der Dungeon-Meldung und in der Neu-würfeln-Liste,
## Party-Zustand im Dungeon (Party-Karte mit MP, Level, Leiden, offenen
## Punkten; Segen-Chip; Schaden beim Laufen an der Karte statt in der
## Meldungszeile), Rückmeldung an der Dungeon-Figur (Leidens-Blitz, Alarm,
## Truhen-Schein) und die Sicht-Regel (Wände senken sich vor dem Helden).
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/feinschliff_selftest.gd
##
## Szenen greifen auf Autoloads zu: sie werden erst nach dem ersten Bild per
## load() geladen. Speichern ist gesperrt, Wegwerf-Slot 99.

## Prüfsumme aller deutschen Namen (Basis × [kein]+Präfixe × [kein]+Suffixe
## inkl. Regelbrecher, Katalog-Reihenfolge), ermittelt VOR der Übersetzung
## der Affixe (HEAD 7fd60f6): Deutsch darf sich dadurch nicht ändern.
## Einzige gewollte Änderung danach (2026-11-02): „Ring“ ist maskulin
## („Flammender Ring“ statt „Flammendes Ring“); Boss-Affixe zählen nicht mit.
const DE_ANZAHL := 11968
const DE_MD5 := "95a7c670a8d01f0d74d1160aa5daa810"

## Affixe, die nach der Prüfsumme dazukamen (2026-11-11, Wasser und Erde):
## Sie zählen dort nicht mit, damit die Prüfsumme weiter genau die alten
## Namen sichert; ihre eigenen Namen prüft die Stichprobe darunter.
const NACH_PRUEFSUMME: Array[StringName] = [&"triefend", &"felsig", &"flutabwehr", &"steinabwehr"]

## Ebenen-Index der Dungeon-Szenen: Ebene 16, Gegnerstufe 8.
const EBENE := 15

var failures := 0


func _initialize() -> void:
	await process_frame
	var waechter := FehlerWaechter.anmelden()
	var sprache_vorher := Loc.language
	_test_deutsch_unveraendert()
	_test_englisch_ganz()
	_test_sprachwechsel_bestehender_items()
	Loc.set_language("de")
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs != null:
		gs.slot_gesperrt = true
		SaveManager.active_slot = 99
		await _test_gesperrte_knoepfe()
		await _test_taschen_fenster(gs)
		await _test_meldung_icons()
		await _test_party_karten()
		await _test_laufschaden(gs)
		await _test_dungeon_rueckmeldung(gs)
		await _test_schmiede_icons(gs)
		_test_quelltext()
	Loc.set_language(sprache_vorher)
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Feinschliff-Tests bestanden")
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


# --- Item-Namen ------------------------------------------------------------------

func _suffixe(mit_neuen := true) -> Array[Affix]:
	var liste := _nur_alte(ItemLibrary.affixes_for_tier(999, false), mit_neuen)
	if mit_neuen:
		liste.append_array(ItemLibrary.skill_affixes_for_tier(999))
	liste.append_array(ItemLibrary.regel_affixe())
	return liste


## Ohne die Affix-Arten von 2026-11-02 (prozentual, Skill-Affix) — die
## Prüfsumme sichert die Namen von vorher.
func _nur_alte(liste: Array[Affix], mit_neuen: bool) -> Array[Affix]:
	if mit_neuen:
		return liste
	var result: Array[Affix] = []
	for affix in liste:
		if affix.prozent_art == &"" and not affix.ist_skill_affix() and affix.id not in NACH_PRUEFSUMME:
			result.append(affix)
	return result


## Alle Namen der aktuellen Sprache (Reihenfolge wie der Katalog).
## mit_neuen = false: nur die Affixe vor den Prozent- und Skill-Affixen.
func _alle_namen(mit_neuen := false) -> Array[String]:
	var namen: Array[String] = []
	var praefixe: Array = [null]
	praefixe.append_array(_nur_alte(ItemLibrary.affixes_for_tier(999, true), mit_neuen))
	var suffixe: Array = [null]
	suffixe.append_array(_suffixe(mit_neuen))
	for base in ItemLibrary.bases_for_tier(999):
		for p in praefixe:
			for s in suffixe:
				var item := ItemInstance.new()
				item.base = base
				if p != null:
					item.affixes.append(p)
				if s != null:
					item.affixes.append(s)
				namen.append(item.get_display_name())
	return namen


func _test_deutsch_unveraendert() -> void:
	print("Deutsche Item-Namen unverändert:")
	Loc.set_language("de")
	var namen := _alle_namen()
	_check(namen.size() == DE_ANZAHL, "alle Kombinationen (%d)" % namen.size())
	_check("\n".join(namen).md5_text() == DE_MD5, "Prüfsumme aller deutschen Namen wie vorher")
	_check(_name(&"robe_schaden", &"flammend", &"schattenabwehr") == "Flammende Schadensrobe der Schattenabwehr",
		"Stichprobe Genus f: " + _name(&"robe_schaden", &"flammend", &"schattenabwehr"))
	_check(_name(&"relikt", &"flink", &"staerke") == "Flinkes Relikt der Stärke",
		"Stichprobe Neutrum: " + _name(&"relikt", &"flink", &"staerke"))
	_check(_name(&"ruestung_schwer", &"flink", &"") == "Flinke schwere Rüstung",
		"zweites Adjektiv klein: " + _name(&"ruestung_schwer", &"flink", &""))
	_check(_name(&"dolch", &"grausam", &"sturm") == "Grausamer Dolch des Sturms",
		"Stichprobe Genus m: " + _name(&"dolch", &"grausam", &"sturm"))
	_check(_name(&"dolch", &"triefend", &"flutabwehr") == "Triefender Dolch der Flutabwehr"
		and _name(&"robe_schaden", &"felsig", &"steinabwehr") == "Felsige Schadensrobe der Steinabwehr",
		"Affixe von Wasser und Erde beugen sich wie die alten: %s, %s"
		% [_name(&"dolch", &"triefend", &"flutabwehr"), _name(&"robe_schaden", &"felsig", &"steinabwehr")])


func _test_englisch_ganz() -> void:
	print("Englische Item-Namen ohne deutsche Teile:")
	# Alle deutschen Namensteile samt Genus-Endungen sammeln.
	Loc.set_language("de")
	var deutsch: Array[String] = []
	var praefixe := ItemLibrary.affixes_for_tier(999, true)
	for affix in praefixe:
		deutsch.append(affix.name_part)
		var stamm := affix.name_part.left(affix.name_part.length() - 2)
		for endung in ["er", "e", "es"]:
			deutsch.append(stamm + endung)
	for affix in _suffixe():
		deutsch.append(affix.name_part)
	var de_teile := {}
	for affix in praefixe:
		de_teile[affix.id] = affix.name_part
	for affix in _suffixe():
		de_teile[affix.id] = affix.name_part
	Loc.set_language("en")
	var gleich: Array[String] = []
	for affix in ItemLibrary.affixes_for_tier(999, true) + _suffixe():
		if affix.name_part == de_teile.get(affix.id, ""):
			gleich.append(String(affix.id))
	_check(gleich.is_empty(), "jeder Affix hat einen englischen Namensteil %s" % [gleich])
	var namen := _alle_namen(true)
	var schlecht: Array[String] = []
	var umlaut := RegEx.create_from_string("[äöüÄÖÜß]")
	for name in namen:
		var mit_rand := " %s " % name
		var treffer := umlaut.search(name) != null or mit_rand.contains(" der ") or mit_rand.contains(" des ")
		if not treffer:
			for wort in deutsch:
				if mit_rand.contains(" %s " % wort):
					treffer = true
					break
		if treffer:
			schlecht.append(name)
	_check(namen.size() > DE_ANZAHL and schlecht.is_empty(),
		"%d englische Namen ohne deutsche Wörter %s" % [namen.size(), schlecht.slice(0, 5)])
	_check(_name(&"robe_schaden", &"flammend", &"schattenabwehr") == "Flaming Sorcerer's Robe of Shadow Warding",
		"Beispiel: " + _name(&"robe_schaden", &"flammend", &"schattenabwehr"))
	_check(_name(&"relikt", &"flink", &"staerke") == "Nimble Relic of Strength",
		"Beispiel: " + _name(&"relikt", &"flink", &"staerke"))
	_check(_name(&"ruestung_schwer", &"brutal", &"titanen") == "Brutal Heavy Armor of the Titans",
		"englische Wortstellung, Großschreibung bleibt: " + _name(&"ruestung_schwer", &"brutal", &"titanen"))
	Loc.set_language("de")


## Name aus Basis-/Affix-IDs in der aktuellen Sprache.
func _name(base_id: StringName, praefix: StringName, suffix: StringName) -> String:
	var item := ItemInstance.new()
	item.base = ItemLibrary.get_base(base_id)
	for id in [praefix, suffix]:
		if id != &"":
			item.affixes.append(ItemLibrary.get_affix(id))
	return item.get_display_name()


func _test_sprachwechsel_bestehender_items() -> void:
	print("Namen hängen nur an IDs:")
	Loc.set_language("de")
	var item := ItemInstance.new()
	item.base = ItemLibrary.get_base(&"robe_schaden")
	item.affixes.append(ItemLibrary.get_affix(&"flammend"))
	item.affixes.append(ItemLibrary.get_affix(&"schattenabwehr"))
	item.affix_rolls = [1.2, 1.3]
	var daten := item.to_dict()
	_check(not daten.has("name") and not daten.has("display_name") and daten.has("base_id")
		and daten.has("affix_ids"), "Spielstand speichert nur IDs, keinen Anzeigenamen")
	# Das Inventar hält Items, die vor dem Sprachwechsel erzeugt wurden.
	Loc.set_language("en")
	_check(item.get_display_name() == "Flaming Sorcerer's Robe of Shadow Warding",
		"vorher erzeugtes Item heißt nach dem Wechsel englisch: " + item.get_display_name())
	_check(item.basis_name() == "Sorcerer's Robe", "basis_name() in der aktuellen Sprache")
	var geladen := ItemInstance.from_dict(daten)
	_check(geladen != null and geladen.get_display_name() == item.get_display_name(),
		"geladenes Item heißt gleich")
	Loc.set_language("de")
	_check(item.get_display_name() == "Flammende Schadensrobe der Schattenabwehr",
		"zurück auf Deutsch: " + item.get_display_name())


# --- Gesperrte Knöpfe -----------------------------------------------------------------

func _test_gesperrte_knoepfe() -> void:
	print("Gesperrte Knöpfe nicht fokussierbar:")
	var box := VBoxContainer.new()
	var ui_theme = load("res://scripts/ui/ui_theme.gd")  # untypisiert: nutzt Autoloads
	box.theme = ui_theme.get_theme()  # setzt den Haken (wie jede Szene)
	root.add_child(box)
	var oben := Button.new()
	oben.text = "oben"
	var mitte := Button.new()
	mitte.text = "mitte"
	mitte.disabled = true
	var unten := Button.new()
	unten.text = "unten"
	for k in [oben, mitte, unten]:
		box.add_child(k)
	await _bilder(2)
	_check(mitte.focus_mode == Control.FOCUS_NONE, "gesperrt eingehängt » nicht fokussierbar")
	_check(oben.focus_mode == Control.FOCUS_ALL and unten.focus_mode == Control.FOCUS_ALL,
		"aktive Knöpfe bleiben fokussierbar")
	unten.grab_focus()
	_check(unten.find_valid_focus_neighbor(SIDE_TOP) == oben, "W von unten springt über den gesperrten Knopf")
	mitte.disabled = false
	await _bilder(2)
	_check(mitte.focus_mode == Control.FOCUS_ALL, "entsperrt » wieder fokussierbar")
	_check(unten.find_valid_focus_neighbor(SIDE_TOP) == mitte, "W landet wieder auf dem entsperrten Knopf")
	# Fokussierter Knopf wird gesperrt: Fokus wandert weiter, Tastatur bleibt bedienbar.
	mitte.grab_focus()
	mitte.disabled = true
	await _bilder(2)
	var fokus := root.get_viewport().gui_get_focus_owner()
	_check(mitte.focus_mode == Control.FOCUS_NONE and fokus != null and fokus != mitte,
		"gesperrt während fokussiert » Fokus wandert weiter")
	# Fenster sperrt den Fokus ein: ein dahinter entsperrter Knopf bleibt draußen.
	var fenster := VBoxContainer.new()
	root.add_child(fenster)
	var ok := Button.new()
	ok.text = "ok"
	fenster.add_child(ok)
	await _bilder(1)
	var freigeben: Callable = ui_theme.fokus_einsperren(fenster)
	mitte.disabled = false
	await _bilder(2)
	_check(mitte.focus_mode == Control.FOCUS_NONE, "hinter einem Fenster entsperrt » bleibt eingesperrt")
	freigeben.call()
	_check(mitte.focus_mode == Control.FOCUS_ALL and oben.focus_mode == Control.FOCUS_ALL,
		"Fenster zu » alle wieder fokussierbar")
	mitte.disabled = true
	freigeben = ui_theme.fokus_einsperren(fenster)
	freigeben.call()
	await _bilder(1)
	_check(mitte.focus_mode == Control.FOCUS_NONE, "gesperrt bleibt nach dem Fenster nicht fokussierbar")
	box.queue_free()
	fenster.queue_free()
	await _bilder(2)


func _test_taschen_fenster(gs: Node) -> void:
	print("Taschen voll ohne Gewöhnliche:")
	var taschen_voll = load("res://scripts/ui/taschen_voll.gd")  # untypisiert: nutzt Autoloads
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var liste: Array[ItemInstance] = []
	for i in gs.TASCHEN_LIMIT:
		liste.append(LootGenerator.roll_item_with_rarity(5, Enums.Rarity.MAGIC, rng))
	gs.inventory = liste
	gs.beute_warteliste.clear()
	gs.item_aufnehmen(LootGenerator.roll_item_with_rarity(5, Enums.Rarity.RARE, rng))
	var buehne := Control.new()
	root.add_child(buehne)
	var fenster: CanvasLayer = taschen_voll.pruefen(buehne, Callable())
	await _bilder(3)
	var verkaufen: Button = null
	var aufraeumen: Button = null
	for k in fenster.find_children("*", "Button", true, false):
		var knopf := k as Button
		if knopf.text.begins_with(Loc.pick("Gewöhnliche verkaufen", "Sell commons")):
			verkaufen = knopf
		elif knopf.text.begins_with(Loc.pick("Inventar aufräumen", "Tidy up inventory")):
			aufraeumen = knopf
	_check(verkaufen != null and verkaufen.disabled and verkaufen.focus_mode == Control.FOCUS_NONE,
		"„Gewöhnliche verkaufen (0 Teile)“ gesperrt und nicht fokussierbar")
	var fokus := root.get_viewport().gui_get_focus_owner()
	_check(fokus == aufraeumen, "Fokus startet auf „Inventar aufräumen“")
	_check(aufraeumen != null and aufraeumen.find_valid_focus_neighbor(SIDE_TOP) != verkaufen,
		"W von „Inventar aufräumen“ überspringt den gesperrten Knopf")
	taschen_voll._schliessen(fenster)
	gs.beute_warteliste.clear()
	gs.inventory = [] as Array[ItemInstance]
	buehne.queue_free()
	await _bilder(2)


# --- Icons --------------------------------------------------------------------------

func _test_meldung_icons() -> void:
	print("Icons in der Dungeon-Meldung:")
	var hud: Control = load("res://scripts/ui/dungeon_hud.gd").new()  # untypisiert: nutzt Autoloads
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(hud)
	await _bilder(1)
	var material: StringName = MaterialLibrary.MATERIALS.keys()[0]
	hud.meldung_zeigen("Seltene Truhe: +40 Gold!  Schwert!  +1 Mini-Medaille!", [{"symbol": &"gold"},
		{"base": ItemLibrary.get_base(&"schwert")}, {"symbol": &"medaille"}, {"material": material}])
	_check(hud.meldung_icons() == 4, "vier Icons über der Meldung")
	var bilder: Array = []
	for k in hud.find_children("*", "TextureRect", true, false):
		if (k as TextureRect).custom_minimum_size.x == hud.MELDUNG_ICON:
			bilder.append(k)
	_check(bilder.size() == 4 and bilder.all(func(b: TextureRect) -> bool: return b.texture == null),
		"Texturen noch leer beim Zeigen (verzögert, kein Ruckeln)")
	await _bilder(2)
	_check(bilder.all(func(b: TextureRect) -> bool: return is_instance_valid(b) and b.texture != null),
		"Texturen im nächsten Bild gesetzt")
	hud.meldung_zeigen("Text ohne Icons")
	_check(hud.meldung_icons() == 0, "Meldung ohne Icons zeigt keine Icon-Zeile")
	hud.meldung_zeigen("Tresor", [{"symbol": &"gold"}])
	hud.meldung_zeigen("")
	_check(hud.meldung_icons() == 0, "leere Meldung räumt die Icons ab")
	hud.queue_free()
	await _bilder(2)


# --- Party-Zustand im Dungeon ----------------------------------------------------------

## Party-Karte des Dungeon-HUDs: MP-Balken, Level, Marken für Brand, Gift und
## Blutung mit Stack-Zahl, Zeichen für offene Punkte, Chip für den Segen.
## aktualisieren() läuft jedes Bild — Marken werden nur bei Änderung gebaut.
func _test_party_karten() -> void:
	print("Dungeon-HUD: Party-Karte zeigt MP, Level, Leiden und offene Punkte:")
	var pz = load("res://scripts/ui/party_zustand.gd")
	var hud: Control = load("res://scripts/ui/dungeon_hud.gd").new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(hud)
	var party: Array[Combatant] = TestContent.make_party()
	var held: Combatant = party[0]
	held.level = 12
	held.max_hp = 60
	held.hp = 45
	held.max_mp = 20
	held.mp = 10
	held.stat_points = 0
	held.skill_points = 0
	hud.aktualisieren("Probe", {"segen": ""}, party)
	await _bilder(2)
	var karte: Dictionary = hud._karten.get(held, {})
	var teile := ["hp", "mp", "marken", "stufe", "punkte"]
	_check(teile.all(func(t: String) -> bool: return karte.has(t)), "Karte hat HP, MP, Marken, Level und Punkte-Zeichen")
	if not teile.all(func(t: String) -> bool: return karte.has(t)):
		hud.queue_free()
		await _bilder(1)
		return
	var mp: Range = karte["mp"]
	var marken: Control = karte["marken"]
	var stufe: Label = karte["stufe"]
	var punkte: Label = karte["punkte"]
	_check(mp.is_visible_in_tree() and is_equal_approx(mp.max_value, 20.0) and is_equal_approx(mp.value, 10.0),
		"MP-Balken zeigt 10/20")
	_check(is_equal_approx(karte["hp"].value, 45.0), "HP-Balken zeigt 45/60")
	_check(stufe.is_visible_in_tree() and stufe.text == "L12", "Level neben dem Namen („%s“)" % stufe.text)
	_check(not marken.is_visible_in_tree() and not punkte.is_visible_in_tree(),
		"gesund und ohne offene Punkte: keine Marke, kein Zeichen")
	held.add_status(Enums.Status.POISON_DOT, -1, 3)
	held.add_status(Enums.Status.BLEED, -1, 2)
	held.mp = 4
	held.skill_points = 1
	hud.aktualisieren("Probe", {}, party)
	await _bilder(1)
	_check(marken.is_visible_in_tree() and pz.marken_texte(marken) == ["Gi ×3", "Bl ×2"],
		"Marken mit Stack-Zahl: %s" % [pz.marken_texte(marken)])
	_check(is_equal_approx(mp.value, 4.0), "MP-Balken folgt (4/20)")
	_check(punkte.is_visible_in_tree() and punkte.text == "+", "offener Skillpunkt: Zeichen „+“")
	var aufbauten: int = pz.marken_aufbauten(marken)
	for i in 5:
		hud.aktualisieren("Probe", {}, party)
	_check(pz.marken_aufbauten(marken) == aufbauten, "fünf Bilder ohne Änderung: Marken nicht neu gebaut")
	held.add_status(Enums.Status.POISON_DOT, -1, 2)
	held.level = 13
	held.skill_points = 0
	hud.aktualisieren("Probe", {}, party)
	_check(pz.marken_texte(marken) == ["Gi ×5", "Bl ×2"] and pz.marken_aufbauten(marken) == aufbauten + 1,
		"mehr Gift: Marken einmal neu (%s)" % [pz.marken_texte(marken)])
	_check(stufe.text == "L13" and not punkte.visible, "Aufstieg und verteilte Punkte kommen an")
	held.hp = 0
	hud.aktualisieren("Probe", {}, party)
	_check(not marken.visible and karte["root"].modulate == load("res://scripts/ui/ui_theme.gd").INAKTIV,
		"gefallen: Karte grau, keine Marken")
	held.hp = 30

	# Segen: eigener Chip, nur solange einer auf der Party liegt.
	var chip: Label = hud._chips.get("segen")
	_check(chip != null and not chip.is_visible_in_tree(), "ohne Segen kein Chip")
	if chip != null:
		hud.aktualisieren("Probe", {"segen": "Segen: Angriff +25%"}, party)
		_check(chip.is_visible_in_tree() and chip.text == "Segen: Angriff +25%", "Segen steht als Chip im Kopf")

	# Schaden beim Laufen: Zahl an der Karte des Helden, die Meldung bleibt.
	hud.meldung_zeigen("Seltene Truhe: +40 Gold!")
	hud.schaden_zeigen(held, 7)
	_check(hud.schaden_text(held) == "−7" and hud.schaden_text(party[1]) == "",
		"Zahl nur an der Karte des betroffenen Helden („%s“)" % hud.schaden_text(held))
	_check(hud.meldung() == "Seltene Truhe: +40 Gold!", "die Meldungszeile bleibt stehen")
	await create_timer(hud.SCHADEN_STEHT + hud.SCHADEN_BLENDET + 0.3).timeout
	_check(hud.schaden_text(held) == "", "die Zahl verschwindet von selbst")
	hud.queue_free()
	await _bilder(2)


## Ersatz für die KI-Brücke (kein Autoload, im Spiel nur mit --ki): merkt
## sich, was die Dungeon-Szene meldet.
func _ki_ersatz() -> Node:
	var skript := GDScript.new()
	skript.source_code = "\n".join(["extends Node", "var aktiv := false", "var zeilen: Array[String] = []",
		"func melden(text: String) -> void:", "\tzeilen.append(text)",
		"func autopilot_richtung(_szene: Node) -> Vector2:", "\treturn Vector2.ZERO",
		"func denkpause() -> bool:", "\treturn false", "func autopilot_stoppen() -> void:", "\tpass", ""])
	skript.reload()
	var knoten := Node.new()
	knoten.set_script(skript)
	knoten.name = "KiBruecke"
	return knoten


## Echte Dungeon-Szene: der Tick von Brand/Gift/Blutung beim Laufen schreibt
## nicht mehr in die Meldungszeile (dort stehen Truhen und Ereignisse),
## sondern an die Party-Karte; die KI-Brücke bekommt die Zeile weiter.
func _test_laufschaden(gs: Node) -> void:
	print("Dungeon: Schaden beim Laufen steht an der Party-Karte, der Segen als Chip:")
	gs.first_time("dungeon")  # Onboarding-Hinweis nicht ins Bild
	var run_vorher: Dictionary = gs.current_run
	var party_vorher: Array[Combatant] = gs.party
	var tiefste_vorher: int = gs.tiefste_ebene
	gs.party = TestContent.make_party()
	gs.tiefste_ebene = EBENE
	gs.start_run(EBENE, 777)
	gs.tiefste_ebene = tiefste_vorher
	var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(szene)
	szene._enemies.clear()
	szene._gegner_max = 0  # kein Kampf, kein Nachschub
	await _bilder(3)
	var held: Combatant = gs.party[0]
	var gesund: Combatant = gs.party[1]
	held.add_status(Enums.Status.POISON_DOT, -1, 5)
	var hp_vorher := held.hp
	var ki := _ki_ersatz()
	root.add_child(ki)
	szene._show_message("Seltene Truhe: +40 Gold!")
	szene._dots_beim_laufen(szene.DOT_TAKT + 0.1)
	root.remove_child(ki)
	var schaden := hp_vorher - held.hp
	_check(schaden > 0, "Gift tickt beim Laufen (−%d)" % schaden)
	_check(szene._hud.meldung() == "Seltene Truhe: +40 Gold!",
		"die Truhen-Meldung bleibt stehen („%s“)" % szene._hud.meldung())
	_check(szene._hud.has_method(&"schaden_text") and szene._hud.schaden_text(held) == "−%d" % schaden
		and szene._hud.schaden_text(gesund) == "", "der Schaden steht an der Karte des Vergifteten")
	var zeilen: Array = ki.zeilen
	_check(zeilen.size() == 2 and zeilen[0] == "Seltene Truhe: +40 Gold!"
		and zeilen[1].contains("%s −%d" % [held.display_name, schaden]),
		"die KI-Brücke bekommt Truhe und Schaden gemeldet %s" % [zeilen])
	ki.free()

	var chip: Label = szene._hud._chips.get("segen")
	_check(chip != null and not chip.is_visible_in_tree(), "ohne Schrein-Segen kein Chip")
	gs.current_run["blessing"] = &"segen_schutz"
	await _bilder(2)
	_check(chip != null and chip.is_visible_in_tree()
		and chip.text.contains(DungeonGenerator.segen_wirkung(&"segen_schutz")),
		"Schutzschrein genutzt: Chip nennt die Wirkung („%s“)" % (chip.text if chip != null else ""))
	gs.current_run.erase("blessing")
	await _bilder(2)
	_check(chip != null and not chip.is_visible_in_tree(), "Segen verbraucht: Chip weg")
	# Koop-Gast: Den Segen verbraucht der Kampf beim Host, der eigene Lauf
	# erfährt davon nichts. In einem Zug geprüft — über Bilder hinweg würde
	# die Szene den Gast ohne Verbindung aus dem Lauf werfen.
	gs.current_run["blessing"] = &"segen_kraft"
	gs.coop_guest_run = true
	var als_gast: String = szene._segen_text()
	gs.coop_guest_run = false
	gs.current_run.erase("blessing")
	_check(als_gast == "", "Koop-Gast: kein Segen-Chip aus dem eigenen Lauf („%s“)" % als_gast)
	szene.queue_free()
	await _bilder(2)  # erst weg, dann den Lauf zurücksetzen
	gs.current_run = run_vorher
	gs.party = party_vorher


## Echte Dungeon-Szene (Optik-Runde 2026-11-10): Rückmeldung an der Figur —
## Leidens-Blitz und leiser Klang beim Tick, Alarm und Entwarnung an den
## Markern, Truhen-Klang und Schein ab „Selten“ — und die Sicht-Regel: Wände
## zwischen Held und Kamera senken sich ab (statt durchsichtig zu werden) und
## stehen wieder auf, sobald er weg ist.
func _test_dungeon_rueckmeldung(gs: Node) -> void:
	print("Dungeon: Rückmeldung an der Figur, Wände senken sich vor dem Helden:")
	var sfx: Node = root.get_node(^"Sfx")
	gs.first_time("dungeon")
	var run_vorher: Dictionary = gs.current_run
	var party_vorher: Array[Combatant] = gs.party
	var tiefste_vorher: int = gs.tiefste_ebene
	var gold_vorher: int = gs.gold
	var medaillen_vorher: int = gs.medals
	var taschen_vorher: Array[ItemInstance] = gs.inventory.duplicate()
	var warteliste_vorher: Array[ItemInstance] = gs.beute_warteliste.duplicate()
	var material_vorher: Dictionary = gs.materials.duplicate()
	gs.party = TestContent.make_party()
	gs.tiefste_ebene = EBENE
	gs.start_run(EBENE, 777)
	gs.tiefste_ebene = tiefste_vorher
	var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(szene)
	szene._enemies.clear()
	szene._gegner_max = 0  # kein Kampf, kein Nachschub
	await _bilder(3)
	# Ohne Typ und per load(): die Klassen hängen an Autoloads (siehe Kopf).
	var welt: Node3D = szene._welt

	# Brand/Gift/Blutung ticken: Figur blitzt in der Farbe des Leidens, leiser Klang.
	var held: Combatant = gs.party[0]
	held.add_status(Enums.Status.POISON_DOT, -1, 5)
	_check(not welt.held_blitzt(), "ohne Tick blitzt die Heldenfigur nicht")
	sfx._zuletzt.erase(&"dot")
	szene._dots_beim_laufen(szene.DOT_TAKT + 0.1)
	var gift: Color = load("res://scripts/ui/party_zustand.gd").LEIDEN_FARBEN[Enums.Status.POISON_DOT]
	var blitz: Color = welt._blitz_mat.get_shader_parameter("farbe")
	_check(welt.held_blitzt() and blitz.is_equal_approx(Color(gift.r, gift.g, gift.b, 1.0)),
		"Gift tickt: die Heldenfigur blitzt in der Farbe des Leidens auf (%s)" % blitz.to_html())
	var kampf_blitz: String = load("res://scripts/stil3d/kampf_buehne_3d.gd").BLITZ_CODE
	_check("uniform vec4 farbe" in kampf_blitz and (welt._blitz_mat.shader as Shader).code == kampf_blitz,
		"der Blitz ist der Fresnel-Rand aus dem Kampf")
	var held_figur: Node3D = welt._figuren["spieler"]
	var mit_blitz := 0
	var falsch := 0
	for mi: MeshInstance3D in held_figur.find_children("*", "MeshInstance3D", true, false):
		if mi.material_overlay == welt._blitz_mat:
			mit_blitz += 1
			var schmuck: bool = mi == held_figur.get_meta("blob") or mi == held_figur.get_meta("ring")
			if schmuck or Stil3D.ist_kontur(mi.material_override):
				falsch += 1
	_check(mit_blitz > 0 and falsch == 0,
		"der Blitz liegt auf den Figurteilen (%d), nicht auf Kontur, Schatten und Bodenring" % mit_blitz)
	_check(sfx._zuletzt.has(&"dot"), "der Tick spielt den Klang „dot“")
	held.statuses.clear()
	sfx._zuletzt.erase(&"dot")
	szene._dots_beim_laufen(szene.DOT_TAKT + 0.1)
	_check(not sfx._zuletzt.has(&"dot"), "ohne Leiden kein Klang")

	# Marker: „!“ Alarm, „?“ Entwarnung.
	var gegner := {"id": 99}
	sfx._zuletzt.erase(&"alarm")
	sfx._zuletzt.erase(&"entwarnung")
	szene._setze_marker(gegner, "!")
	_check(sfx._zuletzt.has(&"alarm") and not sfx._zuletzt.has(&"entwarnung"), "„!“ spielt den Alarm")
	szene._setze_marker(gegner, "?")
	_check(sfx._zuletzt.has(&"entwarnung"), "„?“ spielt die Entwarnung")
	var fehlend: Array[StringName] = []
	for klang: StringName in [&"dot", &"alarm", &"entwarnung", &"truhe"]:
		if not sfx.hat(klang):
			fehlend.append(klang)
	_check(fehlend.is_empty(), "die Klänge der Rückmeldung existieren %s" % [fehlend])

	# Truhen: Klang und Namensschild immer, Lichtsäule ab „Magisch“.
	var gewoehnlich := {"id": 900, "gold": 5, "rarity": Enums.Rarity.COMMON, "pos": szene.player_pos}
	var selten := {"id": 901, "gold": 5, "rarity": Enums.Rarity.RARE, "pos": szene.player_pos}
	szene._chests.append(gewoehnlich)
	szene._chests.append(selten)
	sfx._zuletzt.erase(&"truhe")
	szene._open_chest(gewoehnlich)
	_check(sfx._zuletzt.has(&"truhe") and welt._scheine == 0, "gewöhnliche Truhe: Klang „truhe“, keine Lichtsäule")
	var schilder: Array = szene._hud.find_children("*", "BeuteSchild", false, false)
	_check(schilder.size() == 1, "gewöhnliche Truhe: das Fundstück bekommt ein Namensschild")
	szene._open_chest(selten)
	_check(welt._scheine == 1, "seltene Truhe: Lichtsäule in der Seltenheitsfarbe")
	_check(szene._hud.find_children("*", "BeuteSchild", false, false).size() == 2, "seltene Truhe: zweites Namensschild")

	# Tresor: Fundstück, Gold und Medaille als Icons; einer überlegenen Party
	# gibt er keine Medaille, dann fehlt auch ihr Icon.
	for ueberlegen in [false, true]:
		for h: Combatant in gs.party:
			h.level = 90 if ueberlegen else 1
		var medaillen: int = gs.medals
		szene._tresor_oeffnen()
		var mehr: int = gs.medals - medaillen
		_check(szene._hud.meldung_icons() == 2 + mehr and mehr == (0 if ueberlegen else 1),
			"Tresor%s: %d Icons, %d Medaille" % [" (Party überlegen)" if ueberlegen else "", szene._hud.meldung_icons(), mehr])

	# Sicht-Regel: nur Wände zwischen Held und Kamera senken sich.
	var zelle := Vector2i(-1, -1)
	for c in szene.map.floor_cells():
		if welt._waende.has(c + Vector2i(1, 1)):
			zelle = c
			break
	_check(zelle.x >= 0, "Bodenzelle mit einer Wand davor gefunden")
	if zelle.x >= 0:
		var ort := Vector2(zelle.x + 0.5, zelle.y + 0.5)
		var keine: Array[Vector2] = []
		welt._kamera_folgen(100.0, Vector3(ort.x, 0.0, ort.y))
		welt._sicht_aktualisieren(1.0, ort, keine)
		var vorn: Dictionary = welt._waende[zelle + Vector2i(1, 1)]
		var bereich: Array[int] = welt.sichtbarer_bereich(2)
		var gesenkt := 0
		var stehend := 0
		var hinten_gesenkt := 0
		for y in range(bereich[1], bereich[3]):
			for x in range(bereich[0], bereich[2]):
				var w = welt._waende.get(Vector2i(x, y))
				if w == null:
					continue
				if w["stand"] == 0.0:
					gesenkt += 1
					if (Vector2(x + 0.5, y + 0.5) - ort).dot(welt._vor) > 0.0:
						hinten_gesenkt += 1
				elif w["stand"] == 1.0:
					stehend += 1
		_check(vorn["stand"] == 0.0, "die Wand zwischen Held und Kamera ist abgesenkt")
		_check(gesenkt >= 1 and stehend > gesenkt and hinten_gesenkt == 0,
			"nur Wände vor dem Helden sinken (%d gesenkt, %d stehen, %d hinter ihm)" % [gesenkt, stehend,
			hinten_gesenkt])
		welt._sicht_aktualisieren(welt.ABSENK_DAUER * 0.5, Vector2(-100, -100), keine)
		_check(vorn["stand"] > 0.4 and vorn["stand"] < 0.6, "sie richtet sich weich wieder auf (Stand %.2f)" % vorn["stand"])
		welt._sicht_aktualisieren(1.0, Vector2(-100, -100), keine)
		_check(vorn["stand"] == 1.0, "Held weg: die Wand steht wieder")

	szene.queue_free()
	await _bilder(2)  # erst weg, dann den Lauf zurücksetzen
	gs.current_run = run_vorher
	gs.party = party_vorher
	gs.gold = gold_vorher
	gs.medals = medaillen_vorher
	gs.inventory = taschen_vorher
	gs.beute_warteliste = warteliste_vorher
	gs.materials = material_vorher


func _test_schmiede_icons(gs: Node) -> void:
	print("Icons in der Neu-würfeln-Liste:")
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var liste: Array[ItemInstance] = []
	for r in [Enums.Rarity.MAGIC, Enums.Rarity.RARE, Enums.Rarity.EPIC, Enums.Rarity.COMMON]:
		liste.append(LootGenerator.roll_item_with_rarity(10, r, rng))
	gs.inventory = liste
	var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
	root.add_child(schmiede)
	await _bilder(2)
	schmiede._kategorie = schmiede.NEU_WUERFELN
	schmiede._refresh()
	await _bilder(3)
	var auswahl: OptionButton = null
	for k in schmiede.find_children("*", "OptionButton", true, false):
		if not k.is_queued_for_deletion():
			auswahl = k
	_check(auswahl != null and auswahl.item_count == 3, "Auswahl mit den drei Items mit Affixen")
	var mit_icon := 0
	if auswahl != null:
		for i in auswahl.item_count:
			if auswahl.get_item_icon(i) != null:
				mit_icon += 1
	_check(auswahl != null and mit_icon == auswahl.item_count, "jeder Eintrag mit Item-Icon (%d)" % mit_icon)
	_check(auswahl != null and auswahl.get_theme_constant("icon_max_width") == schmiede.REROLL_ICON,
		"Icon auf Zeilengröße begrenzt")
	schmiede.queue_free()
	gs.inventory = [] as Array[ItemInstance]
	await _bilder(2)


func _test_quelltext() -> void:
	print("Truhen- und Risiko-Meldungen geben Icons mit:")
	var quelle := FileAccess.get_file_as_string("res://scripts/dungeon/dungeon_scene.gd")
	_check(quelle.contains("_show_message(message, icons)"), "normale Truhe")
	_check(quelle.contains("_show_message(DungeonGenerator.risiko_truhe_meldung(gold, item), icons)")
		and quelle.contains("var icons: Array = [{\"symbol\": &\"gold\"}, {\"base\": item.base, \"item\": item}]"), "Risiko-Truhe")
	var hud_quelle := FileAccess.get_file_as_string("res://scripts/ui/dungeon_hud.gd")
	_check(hud_quelle.contains("GegenstandIcons.textur_item(_studio, eintrag[\"item\"])"),
		"Meldung zeigt Stufe und Seltenheit des Fundstücks")
