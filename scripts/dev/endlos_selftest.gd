extends SceneTree
## Headless-Selbsttest endlose Ebenen (2026-11-09): jede dritte Ebene Boss,
## jeder fünfte Boss groß, +1 Gegnerstufe alle drei Ebenen, Truhen/Beute auf
## Gegnerstufe, Tiefe alle zehn Ebenen (Licht + Kampfregel), Rastlager,
## Fortschritt pro Karte, kleiner Spielstand, alte Läufe werden beendet.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/endlos_selftest.gd
##
## Speichern ist gesperrt (GameState.slot_gesperrt), Wegwerf-Slot 99.

var failures := 0


func _initialize() -> void:
	await process_frame
	var waechter := FehlerWaechter.anmelden()
	_test_rhythmus()
	_test_generator()
	_test_gegnerstufe()
	_test_grosser_boss()
	_test_truhen()
	_test_tiefe()
	_test_ereignisse()
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs != null:
		gs.slot_gesperrt = true
		SaveManager.active_slot = 99
		await _test_spielzeit(gs)
		_test_lauf(gs)
		_test_alte_laeufe(gs)
		await _test_kartenlager(gs)
		await _test_rastlager(gs)
		gs.clear_run()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Tests der endlosen Ebenen bestanden")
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


func _karte(seed_wert: int, stufe: int, biom := Enums.Biome.CAVE) -> DungeonCard:
	var karte := DungeonCard.new()
	karte.seed = seed_wert
	karte.tier = stufe
	karte.biome = biom
	return karte


func _rng(seed_wert: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_wert
	return rng


func _knopf_mit(wurzel: Node, anfang: Array) -> Button:
	for knoten in wurzel.find_children("*", "Button", true, false):
		var knopf := knoten as Button
		if knopf.is_queued_for_deletion() or not knopf.is_visible_in_tree():
			continue
		for text in anfang:
			if knopf.text.begins_with(text):
				return knopf
	return null


func _test_rhythmus() -> void:
	print("Rhythmus der Ebenen:")
	var karte := _karte(1, 5)
	var bosse := []
	for ebene in 31:
		if DungeonGenerator.ist_boss_ebene(karte, ebene):
			bosse.append(ebene + 1)
	_check(bosse == [3, 6, 9, 12, 15, 18, 21, 24, 27, 30],
		"Boss auf Ebene 3, 6, 9 … (%s)" % [bosse])
	_check(DungeonGenerator.boss_nummer(2) == 1 and DungeonGenerator.boss_nummer(14) == 5
		and DungeonGenerator.boss_nummer(3) == 0, "Bossnummer: Ebene 3 = 1., Ebene 15 = 5., Ebene 4 keiner")
	var grosse := []
	for ebene in 61:
		if DungeonGenerator.ist_grosser_boss(ebene):
			grosse.append(ebene + 1)
	_check(grosse == [15, 30, 45, 60], "großer Boss auf Ebene 15, 30, 45, 60 (%s)" % [grosse])
	var boni := []
	for ebene in 7:
		boni.append(DungeonGenerator.tiefen_bonus(ebene))
	_check(boni == [0, 0, 0, 1, 1, 1, 2], "Gegner +1 alle drei Ebenen (%s)" % [boni])
	_check(DungeonGenerator.tiefe(9) == 0 and DungeonGenerator.tiefe(10) == 1 and DungeonGenerator.tiefe(29) == 2,
		"Tiefe: Ebene 1–10 = 0, Ebene 11 = 1, Ebene 30 = 2")
	var selten := _karte(1, 10)
	selten.card_rarity = Enums.Rarity.RARE
	_check(DungeonGenerator.gegner_stufe(selten, 31) == 10 + 10 + selten.rarity_level_bonus(),
		"Gegnerstufe = Kartenstufe + Tiefen-Bonus + Raritäts-Bonus")


func _test_generator() -> void:
	print("Generator mit beliebig tiefen Ebenen:")
	var karte := _karte(4711, 12)
	var ok := true
	for ebene in [2, 5, 8, 14, 299]:
		var map := DungeonGenerator.generate(karte, ebene)
		ok = ok and map.has_boss and map.stairs_cell.x < 0
	_check(ok, "Boss-Ebenen (auch Ebene 300) sind der Boss-Gang")
	for ebene in [3, 30, 1000]:
		var map := DungeonGenerator.generate(karte, ebene)
		var dist := map.distances_from(map.spawn)
		_check(not map.has_boss and map.stairs_cell.x >= 0 and dist.has(map.stairs_cell) and not map.enemies.is_empty(),
			"Ebene %d: normale Ebene mit erreichbarer Treppe und Gegnern" % (ebene + 1))
	var a := DungeonGenerator.generate(karte, 1000)
	var b := DungeonGenerator.generate(karte, 1000)
	_check(a.cells == b.cells and str(a.chests) == str(b.chests), "Ebene 1001 ist bei gleicher Karte gleich (Seed + Ebene)")
	_check(DungeonGenerator.generate(karte, 999).cells != a.cells, "benachbarte Ebenen unterscheiden sich")


func _test_gegnerstufe() -> void:
	print("Gegnerstufe und Bossstufe:")
	var karte := _karte(9, 9)
	var oben := EnemyFactory.make_encounter(karte, _rng(5), false, 0)[0].level
	var dritte := EnemyFactory.make_encounter(karte, _rng(5), false, 3)[0].level
	var tief := EnemyFactory.make_encounter(karte, _rng(5), false, 30)[0].level
	_check(dritte == oben + 1 and tief == oben + 10, "Ebene 4 +1, Ebene 31 +10 (%d, %d, %d)" % [oben, dritte, tief])
	var boss := EnemyFactory.make_encounter(karte, _rng(5), true, 5)[0]
	_check(boss.ist_bossgegner and boss.level == DungeonGenerator.gegner_stufe(karte, 5),
		"Boss auf Ebene 6 hat die Stufe seines Abschnitts (Lv %d)" % boss.level)
	var legacy := _karte(31, 8)
	legacy.legendary = true
	legacy.card_rarity = Enums.Rarity.LEGENDARY
	legacy.times_completed = 3
	var erster := EnemyFactory.make_encounter(legacy, _rng(2), true, 2)[0]
	_check(erster.level == CardFactory.legacy_boss_level(legacy),
		"Legacy-Anzeige = Level des ersten Bosses (Lv %d)" % erster.level)
	var spaeter := EnemyFactory.make_encounter(legacy, _rng(2), true, 8)[0]
	_check(spaeter.level == erster.level + 2, "Legacy-Bonus gilt zusätzlich zur Tiefe (Lv %d » %d)"
		% [erster.level, spaeter.level])
	var figur := EnemyFactory.boss_figur_id(karte, 14)
	var rng := RandomNumberGenerator.new()
	rng.seed = EnemyFactory.encounter_seed(karte, 14, -1)
	_check(EnemyFactory.make_encounter(karte, rng, true, 14)[0].archetype_id == figur,
		"Boss-Figur = Boss im Kampf, auch auf Ebene 15")


func _test_grosser_boss() -> void:
	print("Großer Boss:")
	var karte := _karte(1234, 12)
	var gross := EnemyFactory.make_encounter(karte, _rng(7), true, 14)[0]
	# Gleicher Abschnitt, gleiche Stufe, aber kein großer Boss (Ebene 13).
	var normal := EnemyFactory.make_encounter(karte, _rng(7), true, 12)[0]
	_check(gross.level == normal.level and gross.archetype_id == normal.archetype_id, "Vergleichs-Boss: gleiche Stufe, gleicher Typ")
	var merkmale := EnemyFactory.grosser_boss_merkmale(karte, 14, gross.level, [])
	var ohne_aura := true
	for merkmal in merkmale:
		ohne_aura = ohne_aura and merkmal.aura_status < 0
	_check(merkmale.size() == EnemyFactory.GROSSER_BOSS_MERKMALE and merkmale[0] != merkmale[1] and ohne_aura,
		"zwei verschiedene zusätzliche Merkmale, keine Anführer-Auren")
	var nochmal := EnemyFactory.grosser_boss_merkmale(karte, 14, gross.level, [])
	_check(merkmale == nochmal, "Merkmale fest aus Seed und Ebene")
	_check(gross.display_name != normal.display_name, "die Merkmale stehen im Namen (%s)" % gross.display_name)
	_check(gross.loot_mult >= normal.loot_mult * EnemyFactory.GROSSER_BOSS_BEUTE - 0.001,
		"doppelte Beute (×%.2f gegen ×%.2f)" % [gross.loot_mult, normal.loot_mult])


func _test_truhen() -> void:
	print("Truhen in der Tiefe:")
	var gold_oben := 0
	var gold_tief := 0
	for i in 20:
		var karte := _karte(500 + i, 6)
		for truhe in DungeonGenerator.generate(karte, 0).chests:
			gold_oben += int(truhe["gold"])
		for truhe in DungeonGenerator.generate(karte, 30).chests:
			gold_tief += int(truhe["gold"])
	_check(gold_tief > gold_oben, "Truhen-Gold folgt der Gegnerstufe (%d > %d)" % [gold_tief, gold_oben])
	_check(DungeonGenerator.TRUHEN_TIEFE_MAX == 4, "Seltenheits-Bonus der Tiefe auf 4 Würfe gedeckelt")


func _test_tiefe() -> void:
	print("Tiefe: Licht und Kampfregel:")
	_check(is_equal_approx(DungeonGenerator.tiefen_licht_faktor(0), 1.0)
		and is_equal_approx(DungeonGenerator.tiefen_licht_faktor(1), 0.92)
		and is_equal_approx(DungeonGenerator.tiefen_licht_faktor(50), DungeonGenerator.TIEFE_LICHT_MIN),
		"Licht: 100 %, Tiefe 1 92 %, gedeckelt bei 60 %")
	var stil := {"ambient_energie": 0.5, "licht_energie": 0.8}
	DungeonGenerator.tiefen_licht_anwenden(stil, 2)
	_check(is_equal_approx(stil["ambient_energie"], 0.42) and is_equal_approx(stil["licht_energie"], 0.672),
		"Licht wird im Stil gedimmt (Umgebung und Hauptlicht)")
	var hoch := _karte(77, 50)
	_check(Sonderregeln.tiefen_regel_fuer(hoch, 9) == &"", "Tiefe 0: keine Regel")
	var regel := Sonderregeln.tiefen_regel_fuer(hoch, 10)
	_check(regel in Sonderregeln.KAMPF_REGELN, "Tiefe 1: eine Kampfregel (%s)" % regel)
	_check(Sonderregeln.tiefen_regel_fuer(hoch, 19) == regel, "gleiche Regel in der ganzen Tiefe")
	var wechsel := false
	for s in 10:
		var probe := _karte(900 + s, 50)
		if Sonderregeln.tiefen_regel_fuer(probe, 10) != Sonderregeln.tiefen_regel_fuer(probe, 20):
			wechsel = true
	_check(wechsel, "mit der nächsten Tiefe kommt eine neue Regel")
	var eigene := _karte(77, 50)
	eigene.sonderregel = regel
	_check(Sonderregeln.tiefen_regel_fuer(eigene, 10) != regel, "nie die Regel, die die Karte schon trägt")
	var klein := _karte(77, 1)
	_check(Sonderregeln.tiefen_regel_fuer(klein, 10) == &"", "Mindeststufen gelten (Stufe-1-Karte, Tiefe 1: keine)")
	var mittel := _karte(77, 12)
	var mittel_regel := Sonderregeln.tiefen_regel_fuer(mittel, 10)
	_check(mittel_regel == Sonderregeln.AUSWEGLOS, "Gegnerstufe 15: nur Ausweglos möglich (%s)" % mittel_regel)
	hoch.tiefen_regel = regel
	_check(Sonderregeln.hat(hoch, regel) and regel in Sonderregeln.regeln(hoch), "die Regel der Tiefe wirkt (hat/regeln)")
	_check(not DungeonGenerator.tiefen_hinweis(hoch, 10).is_empty(), "Hinweistext zur Regel der Tiefe")
	_check(DungeonGenerator.ebenen_text(14, true).contains("15") and DungeonGenerator.ebenen_text(14, true) != DungeonGenerator.ebenen_text(11, true),
		"HUD: großer Boss eigens benannt")
	_check(DungeonGenerator.ebenen_text(12, false).contains("+4") and DungeonGenerator.ebenen_text(12, false).contains("1"),
		"HUD: Ebene 13 zeigt Gegner +4 und Tiefe 1 (%s)" % DungeonGenerator.ebenen_text(12, false))


func _test_ereignisse() -> void:
	print("Ereignisse folgen der Gegnerstufe:")
	var karte := _karte(31337, 5)
	var oben := DungeonEreignisse.angebote(karte, 0, 3)
	var tief := DungeonEreignisse.angebote(karte, 30, 3)
	var trank_oben := ""
	var trank_tief := ""
	for angebot in oben:
		if angebot["trank"] and String(angebot["gibt"][0]).ends_with("trank"):
			trank_oben = String(angebot["gibt"][0])
	for angebot in tief:
		if angebot["trank"] and String(angebot["gibt"][0]).ends_with("trank"):
			trank_tief = String(angebot["gibt"][0])
	_check(not trank_oben.begins_with("grosser") and trank_tief.begins_with("grosser"),
		"Händler: auf Ebene 31 (Gegnerstufe 15) große Tränke (%s » %s)" % [trank_oben, trank_tief])
	var held := DungeonEreignisse.held_erzeugen(karte, 30, 2, 99, [])
	var hoechstes := 0
	for item in held.equipment.values():
		if item != null:
			hoechstes = maxi(hoechstes, item.item_level)
	_check(hoechstes == DungeonGenerator.gegner_stufe(karte, 30),
		"Gefangener: Ausrüstung auf Gegnerstufe der Ebene (%d)" % hoechstes)
	# Ob Händler, Gefangener und Tresor erscheinen, folgt der Gegnerstufe der
	# Ebene: eine Stufe-1-Karte hat sie oben nie, tief unten schon.
	var niedrig := _karte(4242, 1)
	var oben_sonder := 0
	var tief_haendler := 0
	var tief_gefangener := 0
	var tief_tresor := 0
	var oben_tresor := 0
	for ebene in 160:
		if DungeonGenerator.ist_boss_ebene(niedrig, ebene):
			continue
		var map := DungeonGenerator.generate(niedrig, ebene)
		var stufe := DungeonGenerator.gegner_stufe(niedrig, ebene)
		for event in map.events:
			if DungeonEreignisse.ist_sonderereignis(int(event["type"])):
				if stufe < DungeonEreignisse.HAENDLER_AB_STUFE:
					oben_sonder += 1
				elif int(event["type"]) == DungeonGenerator.EventType.HAENDLER:
					tief_haendler += 1
				elif stufe >= DungeonEreignisse.GEFANGENER_AB_STUFE:
					tief_gefangener += 1
		if map.tresor_cell != Vector2i(-1, -1):
			if stufe < DungeonGenerator.TRESOR_AB_STUFE:
				oben_tresor += 1
			else:
				tief_tresor += 1
	_check(oben_sonder == 0 and oben_tresor == 0, "Stufe-1-Karte oben: kein Händler, Gefangener oder Tresor")
	_check(tief_haendler > 0 and tief_gefangener > 0 and tief_tresor > 0,
		"Stufe-1-Karte tief unten: Händler %d, Gefangener %d, Tresor %d" % [tief_haendler, tief_gefangener, tief_tresor])


## Spielzeit des echten Autoloads über echte Bilder bei Kampftempo 3×,
## gemessen gegen die Uhr.
func _test_spielzeit(gs: Node) -> void:
	print("Spielzeit bei Kampftempo 3× (echte Bilder):")
	Engine.time_scale = 3.0
	# Jedes Bild dauert gleich lang, auch die zwei vor der Messung: das delta
	# eines Bilds ist die Dauer des vorigen.
	for i in 2:
		OS.delay_msec(10)
		await process_frame
	var start_s: float = gs.spielzeit_s
	var start_us := Time.get_ticks_usec()
	for i in 30:
		OS.delay_msec(10)
		await process_frame
	var vergangen := (Time.get_ticks_usec() - start_us) / 1000000.0
	var gezaehlt: float = gs.spielzeit_s - start_s
	Engine.time_scale = 1.0
	# Großzügige Grenze (Rechner unter Last); der Fehler wäre Faktor 3.
	_check(gezaehlt > vergangen * 0.75 and gezaehlt < vergangen * 1.25,
		"Spielzeit läuft in Echtzeit (%.3f s gezählt, %.3f s vergangen)" % [gezaehlt, vergangen])


func _test_lauf(gs: Node) -> void:
	print("Lauf: Einstieg, Ebenenwechsel, Fortschritt:")
	var lager_karte := CardFactory.make_starter_card()
	var karten: Array[DungeonCard] = [lager_karte]
	gs.cards = karten
	gs.start_run(lager_karte, 6)
	_check(int(gs.current_run["floor"]) == 6, "Einstieg ab gesichertem Fortschritt (Ebene 7)")
	gs.current_run["defeated"].append(6001)
	gs.current_run["opened"].append(6002)
	gs.current_run["explored_by_floor"] = {6: {Vector2i(1, 1): true}}
	gs.current_run["gegner_by_floor"] = {"6": [[1, 2, 3]]}
	gs.current_run["tresore"] = [6]
	gs.ebene_wechseln(7)
	var leer := true
	for liste in GameState.EBENEN_DATEN:
		leer = leer and (gs.current_run[liste] as Array).is_empty()
	_check(int(gs.current_run["floor"]) == 7 and leer and (gs.current_run["explored_by_floor"] as Dictionary).is_empty()
		and not gs.current_run.has("gegner_by_floor") and not gs.current_run["boss_defeated"],
		"Treppe: alle Daten der alten Ebene fallen weg")
	# Nach dem Laden trägt der Lauf eine Kopie der Karte.
	var kopie := DungeonCard.from_dict(lager_karte.to_dict())
	gs.boss_besiegt(kopie, 8)
	_check(lager_karte.fortschritt_ebene == 9 and kopie.fortschritt_ebene == 9
		and lager_karte.times_completed == 1 and kopie.times_completed == 1,
		"Bosssieg sichert Fortschritt und Abschluss, auch auf der Lagerkarte")
	gs.boss_besiegt(lager_karte, 2)
	_check(lager_karte.fortschritt_ebene == 9 and lager_karte.times_completed == 2, "Fortschritt sinkt nie")
	var streifzug := CardFactory.make_streifzug_card(5)
	gs.boss_besiegt(streifzug, 2)
	_check(gs.lager_karte(streifzug) == null and streifzug.fortschritt_ebene == 3, "Streifzug: kein Lagereintrag")
	lager_karte.tiefen_regel = Sonderregeln.WACHSAM
	gs.clear_run()
	_check(lager_karte.tiefen_regel == &"", "Zurück in der Stadt: keine Regel der Tiefe mehr auf der Karte")
	# Spielstand wächst nicht mit der Tiefe.
	gs.start_run(lager_karte)
	gs.current_run["explored_by_floor"] = {}
	var groessen := {}
	for ebene in range(1, 101):
		gs.current_run["defeated"].append(ebene * 1000 + 1)
		gs.current_run["explored_by_floor"][ebene] = {Vector2i(ebene, 1): true}
		gs.ebene_wechseln(ebene)
		if ebene in [10, 100]:
			groessen[ebene] = JSON.stringify(gs.to_save_dict()["current_run"]).length()
	# Nur die längere Ebenen-Nummer darf dazukommen (10 » 100: eine Ziffer).
	_check(groessen[100] <= groessen[10] + 2, "Laufdaten wachsen nicht mit der Tiefe (Ebene 11: %d, Ebene 101: %d Zeichen)"
		% [groessen[10], groessen[100]])
	gs.clear_run()


func _test_alte_laeufe(gs: Node) -> void:
	print("Alte Läufe beim Laden:")
	var karte := CardFactory.make_starter_card()
	var karten: Array[DungeonCard] = [karte]
	gs.cards = karten
	gs.start_run(karte, 3)
	var daten: Dictionary = gs.to_save_dict()
	_check(int(daten["current_run"].get("ebenen_version", 0)) == GameState.EBENEN_VERSION, "Lauf trägt die Ebenen-Version")
	gs.apply_save_dict(daten.duplicate(true))
	_check(not gs.current_run.is_empty() and int(gs.current_run["floor"]) == 3, "neuer Lauf übersteht Speichern/Laden")
	var alt: Dictionary = daten.duplicate(true)
	alt["current_run"].erase("ebenen_version")
	gs.apply_save_dict(alt)
	_check(gs.current_run.is_empty() and gs.cards.size() == 1, "alter Lauf wird einmal beendet, Karten bleiben")


func _test_kartenlager(gs: Node) -> void:
	print("Kartenlager: Einstieg ab Fortschritt:")
	var karte := CardFactory.make_starter_card()
	karte.fortschritt_ebene = 6
	var neu := CardFactory.make_starter_card()
	var karten: Array[DungeonCard] = [karte, neu]
	gs.cards = karten
	gs.current_run = {}
	var szene: Node = load("res://scenes/hub/card_storage.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	var ab := _knopf_mit(szene._card_list, [Loc.pick("Ab Ebene 7", "From floor 7")])
	_check(ab != null, "Knopf „Ab Ebene 7“ bei gesichertem Fortschritt")
	var zeilen := 0
	for knoten in szene._card_list.find_children("*", "Button", true, false):
		if (knoten as Button).text.begins_with(Loc.pick("Ab Ebene", "From floor")):
			zeilen += 1
	_check(zeilen == 1, "nur Karten mit Fortschritt haben den Knopf (%d)" % zeilen)
	# Laufender Dungeon: der erste Klick fragt nach.
	gs.current_run = {"card": neu}
	szene._refresh()
	await _bilder(2)
	_knopf_mit(szene._card_list, [Loc.pick("Ab Ebene 7", "From floor 7")]).pressed.emit()
	await _bilder(2)
	_check(_knopf_mit(szene._card_list, [Loc.pick("Laufenden Dungeon verwerfen?", "Discard the current dungeon?")]) != null
		and _knopf_mit(szene._card_list, [Loc.pick("Ab Ebene 7", "From floor 7")]) == null,
		"laufender Dungeon: erster Klick auf „Ab Ebene 7“ fragt nach")
	gs.current_run = {}
	szene.queue_free()
	await _bilder(1)


## Texte aller sichtbaren Labels unter `wurzel`, in Baum-Reihenfolge.
func _label_texte(wurzel: Node) -> Array[String]:
	var texte: Array[String] = []
	for knoten in wurzel.find_children("*", "Label", true, false):
		if (knoten as Label).is_visible_in_tree():
			texte.append((knoten as Label).text)
	return texte


func _test_rastlager(gs: Node) -> void:
	print("Rastlager nach dem Boss:")
	var pz = load("res://scripts/ui/party_zustand.gd")
	var karte := DungeonCard.new()
	karte.seed = 4242
	karte.tier = 8
	gs.first_time("dungeon")  # Onboarding-Hinweis nicht ins Bild
	var karten: Array[DungeonCard] = [karte]
	gs.cards = karten
	var party_vorher: Array[Combatant] = gs.party
	gs.party = TestContent.make_party()
	gs.start_run(karte, 5)
	gs.current_run["boss_defeated"] = true
	gs.boss_besiegt(karte, 5)  # wie der Kampf beim Bosssieg: sichert den Fortschritt
	# Die Party kommt verwundet aus dem Bosskampf: einer fast tot und
	# vergiftet, einer mit halbem Mana, einer gefallen.
	var held: Combatant = gs.party[0]
	held.hp = 1
	held.add_status(Enums.Status.POISON_DOT, -1, 3)
	gs.party[1].mp = gs.party[1].max_mp / 2
	gs.party[2].hp = 0
	var zeilen: Array[String] = pz.zeilen(gs.party)
	var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	_check(szene._abschluss != null, "nach dem Boss öffnet das Rastlager")
	var weiter: Button = null
	if szene._abschluss != null:
		weiter = _knopf_mit(szene._abschluss, [Loc.pick("Weiter hinab", "Descend further")])
		var zurueck := _knopf_mit(szene._abschluss, [Loc.pick("Zurück in die Stadt", "Back to town")])
		_check(weiter != null and zurueck != null, "Wahl: weiter hinab oder zurück in die Stadt")
		_check(_kopf_abstaende(szene._abschluss) == [load("res://scripts/ui/ui_theme.gd").FENSTER_ABSTAND],
			"Rastlager: Zeilenabstand des Themes unter dem Fenstertitel %s" % [_kopf_abstaende(szene._abschluss)])
		_check(weiter != null and weiter.text.contains("7"), "„Weiter hinab“ nennt Ebene 7")
		_check(root.gui_get_focus_owner() == weiter, "Fokus liegt auf „Weiter hinab“")
		# Zustand der Party über den Knöpfen, Knöpfe nennen die Folge für die Heilung.
		var texte := _label_texte(szene._abschluss)
		_check(zeilen.size() == 4 and zeilen.all(func(z: String) -> bool: return z in texte),
			"Party-Zustand im Fenster: %s" % [zeilen])
		_check(zeilen[0].contains("1/%d HP" % held.max_hp) and zeilen[0].contains("×3")
			and zeilen[2].contains(Loc.pick("gefallen", "fallen")), "Zeilen nennen HP, Gift und Gefallene")
		if weiter != null and zurueck != null:
			var zeile_unten := 0.0
			for knoten in szene._abschluss.find_children("*", "Label", true, false):
				if (knoten as Label).text in zeilen:
					zeile_unten = maxf(zeile_unten, (knoten as Label).get_global_rect().end.y)
			_check(zeile_unten > 0.0 and zeile_unten <= weiter.get_global_rect().position.y,
				"die Zeilen stehen über den Knöpfen")
			_check(weiter.text == Loc.pick("Weiter hinab (Ebene 7) — ohne Heilung", "Descend further (floor 7) — no healing"),
				"„Weiter hinab“ sagt: ohne Heilung („%s“)" % weiter.text)
			_check(zurueck.text == Loc.pick("Zurück in die Stadt — Party wird geheilt, Einstieg ab Ebene 7",
				"Back to town — party is healed, entry from floor 7"),
				"„Zurück in die Stadt“ sagt: Heilung und Einstieg („%s“)" % zurueck.text)
			_check(weiter.get_global_rect().position.x < zurueck.get_global_rect().position.x
				and root.get_visible_rect().encloses(weiter.get_global_rect())
				and root.get_visible_rect().encloses(zurueck.get_global_rect()),
				"Reihenfolge bleibt (weiter links), beide Knöpfe im Bild")
	# Der echte Knopf: nächste Ebene, die Wunden bleiben (das Rastlager heilt
	# nicht). Die Szene lädt sich dabei selbst neu — dafür muss sie die
	# aktuelle Szene des Baums sein.
	if weiter != null:
		current_scene = szene
		weiter.pressed.emit()
		await _bilder(4)
		_check(int(gs.current_run["floor"]) == 6 and not gs.current_run["boss_defeated"],
			"nächste Ebene, Boss-Status zurückgesetzt")
		_check(held.hp == 1 and not held.get_status(Enums.Status.POISON_DOT).is_empty() and gs.party[1].mp == gs.party[1].max_mp / 2
			and not gs.party[2].is_alive(), "„Weiter hinab“ heilt nicht: HP, MP, Gift und Gefallene bleiben")
		_check(current_scene != null and current_scene != szene and current_scene.get("_abschluss") == null
			and int(current_scene.get("floor_index")) == 6, "die Szene der nächsten Ebene läuft, ohne Rastlager")
		if current_scene != null:
			current_scene.queue_free()
	else:
		szene.queue_free()
	await _bilder(2)

	# Karte mit tieferem Fortschritt, von Ebene 1 an neu gespielt: Der Boss
	# der Ebene 3 senkt den Fortschritt nicht, das Kartenlager bietet weiter
	# „Ab Ebene 10“ — das nennen Zeile und Knopf.
	var tiefe := DungeonCard.new()
	tiefe.seed = 4343
	tiefe.tier = 8
	tiefe.fortschritt_ebene = 9
	gs.cards.append(tiefe)
	gs.start_run(tiefe, 2)
	gs.current_run["boss_defeated"] = true
	gs.boss_besiegt(tiefe, 2)
	var oben: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(oben)
	await _bilder(3)
	_check(tiefe.fortschritt_ebene == 9 and oben._abschluss != null, "Boss über dem gesicherten Fortschritt: Fortschritt bleibt")
	if oben._abschluss != null:
		var heim_tief := _knopf_mit(oben._abschluss, [Loc.pick("Zurück in die Stadt", "Back to town")])
		_check(heim_tief != null and heim_tief.text == Loc.pick("Zurück in die Stadt — Party wird geheilt, Einstieg ab Ebene 10",
			"Back to town — party is healed, entry from floor 10"),
			"Knopf nennt den Einstieg des Kartenlagers („%s“)" % (heim_tief.text if heim_tief != null else ""))
		var stand_zeile := Loc.pick("Boss der Ebene 3 besiegt. Fortschritt gesichert: Einstieg ab Ebene 10.",
			"Boss of floor 3 defeated. Progress saved: you can start from floor 10.")
		_check(stand_zeile in _label_texte(oben._abschluss), "Zeile „Fortschritt gesichert“ nennt dieselbe Ebene")
	oben.queue_free()
	await _bilder(2)

	# Streifzug-Karten merken keinen Fortschritt: kein Einstieg im Knopftext.
	var streifzug := CardFactory.make_streifzug_card(5)
	gs.start_run(streifzug, 2)
	gs.current_run["boss_defeated"] = true
	var ohne: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(ohne)
	await _bilder(3)
	var heim: Button = _knopf_mit(ohne._abschluss, [Loc.pick("Zurück in die Stadt", "Back to town")]) \
		if ohne._abschluss != null else null
	_check(heim != null and heim.text == Loc.pick("Zurück in die Stadt — Party wird geheilt", "Back to town — party is healed"),
		"Karte ohne Lagereintrag: nur die Heilung im Knopf („%s“)" % (heim.text if heim != null else ""))
	ohne.queue_free()
	await _bilder(2)
	gs.party = party_vorher
