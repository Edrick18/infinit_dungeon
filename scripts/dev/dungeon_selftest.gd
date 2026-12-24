extends SceneTree
## Headless-Selbsttest für die Dungeon-Generierung:
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/dungeon_selftest.gd

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_determinism()
	_test_connectivity()
	_test_placements()
	_test_floors()
	_test_line_of_sight()
	_test_layout_variety()
	_test_grundriss_neigung()
	_test_card_affix_generation()
	_test_events()
	_test_seltene_ereignisse()
	_test_haendler_waren()
	_test_haendler_je_lauf()
	_test_zusatzereignisse()
	_test_ebenen_arten()
	_test_raststaette()
	_test_chest_rarities()
	_test_map_growth()
	_test_gegner_nachschub()
	_test_boss_ebene()
	_test_boss_figur()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Dungeon-Tests bestanden")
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


func _card(seed_value: int, tier := 1) -> DungeonCard:
	var card := DungeonCard.new()
	card.seed = seed_value
	card.tier = tier
	return card


func _test_determinism() -> void:
	print("Determinismus (Kern der festen Welt):")
	var a := DungeonGenerator.generate(_card(12345))
	var b := DungeonGenerator.generate(_card(12345))
	_check(a.cells == b.cells, "gleicher Seed » identisches Layout")
	_check(a.boss_cell == b.boss_cell, "gleicher Seed » gleiche Boss-Position")
	_check(str(a.enemies) == str(b.enemies), "gleicher Seed » gleiche Gegner-Platzierung")
	_check(str(a.chests) == str(b.chests), "gleicher Seed » gleiche Truhen (inkl. Gold)")
	var c := DungeonGenerator.generate(_card(99999))
	_check(a.cells != c.cells, "anderer Seed » anderes Layout")


func _test_connectivity() -> void:
	print("Erreichbarkeit:")
	for seed_value in [1, 777, 424242]:
		var map := DungeonGenerator.generate(_card(seed_value))
		var dist := map.distances_from(map.spawn)
		_check(dist.size() == map.floor_cells().size(),
			"Seed %d: jede Bodenzelle vom Spawn erreichbar" % seed_value)


func _test_placements() -> void:
	print("Platzierungen:")
	var map := DungeonGenerator.generate(_card(2026, 3))
	var dist := map.distances_from(map.spawn)
	_check(map.is_floor(map.spawn), "Spawn liegt auf Boden")
	_check(not map.has_boss and map.is_floor(map.stairs_cell),
		"normale Ebene: Treppe statt Boss")
	_check(dist[map.stairs_cell] >= 10, "Treppe liegt weit weg vom Spawn (%d Tiles)" % dist[map.stairs_cell])
	_check(map.enemies.size() == DungeonGenerator.gegner_gruppen(3),
		"Gegneranzahl wie gegner_gruppen (%d)" % map.enemies.size())
	_check("3" in DungeonGenerator.boss_ziel_text(0, false) and "3" in DungeonGenerator.boss_ziel_text(1, false)
		and "6" in DungeonGenerator.boss_ziel_text(3, false) and DungeonGenerator.boss_ziel_text(2, true).is_empty(),
		"Kopfzeile nennt die nächste Boss-Ebene")
	# Haupt-Dungeon: Ebene 1 und 2 haben weniger Gruppen, danach eine gewöhnliche
	# Ebene nehmen (besondere Ebenen verteilen die Gegner anders).
	var auftakt_ok := true
	for ebene in 2:
		auftakt_ok = auftakt_ok and DungeonGenerator.generate(TestContent.haupt_karte(ebene), ebene).enemies.size() \
			== DungeonGenerator.AUFTAKT_GRUPPEN
	var danach_ebene := 3
	while DungeonGenerator.ist_boss_ebene(null, danach_ebene) or DungeonGenerator.ebenen_art(
			TestContent.haupt_karte(danach_ebene), danach_ebene) != DungeonGenerator.EbenenArt.NORMAL:
		danach_ebene += 1
	var start := TestContent.haupt_karte(0)
	var danach_karte := TestContent.haupt_karte(danach_ebene)
	var danach := DungeonGenerator.generate(danach_karte, danach_ebene)
	_check(auftakt_ok and danach.enemies.size() == DungeonGenerator.gegner_gruppen(danach_karte.tier),
		"Haupt-Dungeon: %d Gruppen bis zum ersten Boss, auf Ebene %d dann %d"
		% [DungeonGenerator.AUFTAKT_GRUPPEN, danach_ebene + 1, danach.enemies.size()])
	_check(is_equal_approx(DungeonGenerator.auftakt_faktor(start, 0) * DungeonGenerator.AUFTAKT_GRUPPEN,
		float(DungeonGenerator.gegner_gruppen(start.tier)))
		and DungeonGenerator.auftakt_faktor(danach_karte, danach_ebene) == 1.0,
		"Auftakt: je Ebene gleich viel XP und Beute")
	var portal := TestContent.portal_karte(1, 5)
	_check(DungeonGenerator.gruppen_auf(portal, 0) >= DungeonGenerator.gegner_gruppen(1)
		and DungeonGenerator.auftakt_faktor(portal, 0) == 1.0, "Portal-Karten haben keinen Auftakt")
	_check(DungeonGenerator.gegner_gruppen(1) == 4 and DungeonGenerator.gegner_gruppen(200) == 9
		and DungeonGenerator.beute_faktor(200) > 3.5,
		"4 bis 9 Gruppen, dafür lohnendere Gegner (Faktor %.2f)" % DungeonGenerator.beute_faktor(200))

	var all_valid := true
	for enemy in map.enemies:
		if not map.is_floor(enemy["cell"]) or dist[enemy["cell"]] < DungeonGenerator.MIN_ENEMY_SPAWN_DIST:
			all_valid = false
	_check(all_valid, "alle Gegner auf Boden und mit Abstand zum Spawn")
	_check(map.chests.size() == DungeonGenerator.CHEST_COUNT, "Truhen platziert")
	var gold_ok := true
	for chest in map.chests:
		if chest["gold"] < 20 + 3 * 10:
			gold_ok = false
	_check(gold_ok, "Truhen-Gold skaliert mit Tier")


func _test_floors() -> void:
	print("Ebenen (endlos, jede dritte Boss-Ebene):")
	var card := _card(777, 6)

	var top := DungeonGenerator.generate(card, 0)
	var mid := DungeonGenerator.generate(card, 1)
	var boss := DungeonGenerator.generate(card, 2)
	var weiter := DungeonGenerator.generate(card, 3)
	_check(not top.has_boss and top.stairs_cell.x >= 0,
		"Ebene 1: kein Boss, aber Treppe nach unten")
	_check(not mid.has_boss and mid.stairs_cell.x >= 0,
		"Ebene 2: kein Boss, Treppe zur Boss-Ebene")
	_check(boss.has_boss and boss.stairs_cell.x < 0, "Ebene 3 ist die Boss-Ebene: Boss statt Treppe")
	_check(not weiter.has_boss and weiter.stairs_cell.x >= 0, "Ebene 4: nach dem Boss geht es weiter")
	_check(top.cells != mid.cells, "jede Ebene hat ein eigenes Layout")
	var top_again := DungeonGenerator.generate(card, 0)
	_check(top.cells == top_again.cells, "Ebenen sind je Seed deterministisch")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1

	# Höhere Stufen schalten mehr Biome frei.
	var low_biomes := {}
	var high_biomes := {}
	for i in 60:
		var roll_rng := RandomNumberGenerator.new()
		roll_rng.seed = i
		low_biomes[CardFactory.make_card(1, roll_rng).biome] = true
		high_biomes[CardFactory.make_card(8, roll_rng).biome] = true
	_check(low_biomes.size() == 1, "Stufe 1: nur Wald")
	_check(high_biomes.size() == 4, "Stufe 8: alle vier Biome im Pool")


func _test_line_of_sight() -> void:
	print("Sichtlinie (Fog of War / Gegner-Wahrnehmung):")
	var map := DungeonMap.new()
	map.width = 5
	map.height = 5
	map.cells.resize(25)
	# Freies 5x5-Feld, dann eine durchgehende Wand in Spalte 2 (x=2).
	for y in 5:
		for x in 5:
			if x != 2:
				map.set_floor(Vector2i(x, y))

	_check(map.has_line_of_sight(Vector2i(0, 2), Vector2i(1, 2)),
		"freie Sicht über offenen Boden")
	_check(not map.has_line_of_sight(Vector2i(0, 2), Vector2i(4, 2)),
		"durchgehende Wand blockiert die Sicht komplett")
	_check(map.has_line_of_sight(Vector2i(1, 1), Vector2i(1, 1)),
		"Sicht auf die eigene Zelle ist immer frei")

	# Lücke in der Wand bei y=0 öffnet eine Sichtachse.
	map.set_floor(Vector2i(2, 0))
	_check(map.has_line_of_sight(Vector2i(0, 0), Vector2i(4, 0)),
		"Lücke in der Wand öffnet die Sichtlinie")
	_check(not map.has_line_of_sight(Vector2i(0, 2), Vector2i(4, 2)),
		"andere Zeile bleibt weiter blockiert")


func _test_layout_variety() -> void:
	print("Layout-Vielfalt (3 Generierungs-Stile):")
	var seen := {}
	for i in 40:
		var card := _card(i * 7 + 1)
		seen[DungeonGenerator.layout_for(card, 0)] = true
	_check(seen.size() == 3, "über 40 Karten kommen alle 3 Layout-Stile vor (%d)" % seen.size())

	var multi := _card(99, 9)
	var floor_layouts := {}
	for f in 3:
		floor_layouts[DungeonGenerator.layout_for(multi, f)] = true
	_check(DungeonGenerator.layout_for(multi, 0) == DungeonGenerator.layout_for(multi, 0),
		"Layout pro Ebene ist deterministisch")

	# Jeder Stil erzeugt begehbare, zusammenhängende Karten (Prune-Garantie).
	for seed_value in [11, 22, 33, 44, 55, 66]:
		var card := _card(seed_value, 4)
		var map := DungeonGenerator.generate(card)
		var dist := map.distances_from(map.spawn)
		if dist.size() != map.floor_cells().size():
			_check(false, "Seed %d: unerreichbare Zellen trotz Prune!" % seed_value)
			return
	_check(true, "alle Stile: jede Bodenzelle vom Spawn erreichbar (6 Seeds)")


## Der Ort im Namen neigt den Grundriss (Grundriss-Version 1), im Haupt-Dungeon
## und in Portalen. Schlichte Karten ohne Version würfeln gleichverteilt.
func _test_grundriss_neigung() -> void:
	print("Grundriss-Neigung je Ort:")
	var treffer := 0
	var gesamt := 0
	for i in 60:
		var card := _card(i * 13 + 5, 9)
		card.biome = Enums.Biome.CAVE
		card.name_teile = [0, 0, 0]  # Stollen » Tunnel
		card.grundriss_version = 1
		for f in 3:
			gesamt += 1
			if DungeonGenerator.layout_for(card, f) == DungeonGenerator.Layout.TUNNELS:
				treffer += 1
	_check(treffer > gesamt / 2 and treffer < gesamt, "Stollen meist Tunnel, aber nicht immer (%d/%d)" % [treffer, gesamt])
	for biome in Enums.Biome.values():
		var orte: Array = DungeonGenerator.ORT_GRUNDRISS.get(biome, [])
		_check(orte.size() == (CardFactory.BIOME_PLACES[biome] as Array).size(),
			"Biom %d: jeder Ort hat eine Grundriss-Neigung" % biome)
	var alle := true
	for ebene in range(0, 200, 10):
		alle = alle and DungeonGenerator.grundriss_neigung(TestContent.haupt_karte(ebene)) >= 0
	var portal := TestContent.portal_karte(5, 4)
	_check(alle and DungeonGenerator.grundriss_neigung(portal) >= 0, "jeder Block und jede Portal-Karte hat eine Neigung")
	_check(DungeonGenerator.grundriss_neigung(_card(3)) == -1, "schlichte Karte ohne Namensteile: keine Neigung")
	_check(DungeonGenerator.grundriss_neigung(DungeonCard.from_dict(portal.to_dict())) == DungeonGenerator.grundriss_neigung(portal),
		"Neigung einer Portal-Karte übersteht Speichern/Laden")


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _test_card_affix_generation() -> void:
	print("Karten-Affixe wirken auf die Generierung:")
	var plain := _card(500, 3)
	var crowded := _card(500, 3)
	crowded.card_affix_ids = [&"bevoelkert"] as Array[StringName]
	var rich := _card(500, 3)
	rich.card_affix_ids = [&"schatz"] as Array[StringName]

	var plain_map := DungeonGenerator.generate(plain)
	var crowded_map := DungeonGenerator.generate(crowded)
	var rich_map := DungeonGenerator.generate(rich)
	_check(crowded_map.enemies.size() == plain_map.enemies.size() + 2,
		"'Bevölkert': +2 Gegner (%d » %d)" % [plain_map.enemies.size(), crowded_map.enemies.size()])
	_check(rich_map.chests.size() == plain_map.chests.size() + 2,
		"'Schatzkammer': +2 Truhen (%d » %d)" % [plain_map.chests.size(), rich_map.chests.size()])

	# Grundriss-Affixe (2026-12-18): Weitläufig, Verwinkelt, Verschlossen.
	_check(plain_map.width == DungeonGenerator.BASE_WIDTH + DungeonGenerator.size_steps(3) * DungeonGenerator.SIZE_STEP,
		"ohne Affix: Kartengröße wie früher")
	var weit := _card(500, 3)
	weit.card_affix_ids = [&"weitlaeufig"] as Array[StringName]
	var weit_map := DungeonGenerator.generate(weit)
	_check(weit_map.width == plain_map.width + DungeonGenerator.SIZE_STEP
		and weit_map.height == plain_map.height + DungeonGenerator.SIZE_STEP,
		"'Weitläufig': Ebene 10 Felder breiter und höher (%dx%d » %dx%d)" % [
			plain_map.width, plain_map.height, weit_map.width, weit_map.height])
	_check(weit_map.enemies.size() == plain_map.enemies.size() + DungeonGenerator.WEITLAEUFIG_GRUPPEN,
		"'Weitläufig': +2 Gegnergruppen (%d » %d)" % [plain_map.enemies.size(), weit_map.enemies.size()])
	_check(weit_map.chests.size() == plain_map.chests.size() + 1, "'Weitläufig': +1 Truhe")
	var gross := _card(501, 40)
	var gross_weit := _card(501, 40)
	gross_weit.card_affix_ids = [&"weitlaeufig"] as Array[StringName]
	_check(DungeonGenerator.generate(gross_weit).width == DungeonGenerator.generate(gross).width + DungeonGenerator.SIZE_STEP,
		"'Weitläufig' wirkt auch über den Deckel der Größenstufen hinaus")
	var weit_noch_mal := DungeonGenerator.generate(weit)
	_check(weit_noch_mal.cells == weit_map.cells and weit_noch_mal.enemies == weit_map.enemies,
		"'Weitläufig': gleiche Karte, gleiche Ebene (Seed)")

	var winding := _card(500, 3)
	winding.card_affix_ids = [&"verwinkelt"] as Array[StringName]
	var alle_gaenge := true
	for ebene in 12:
		if DungeonGenerator.layout_for(winding, ebene) != DungeonGenerator.Layout.TUNNELS:
			alle_gaenge = false
	_check(alle_gaenge, "'Verwinkelt': jede Ebene ist ein Ganggeflecht")
	var winding_map := DungeonGenerator.generate(winding)
	_check(winding_map.chests.size() == plain_map.chests.size() + 1, "'Verwinkelt': +1 Truhe")
	_check(winding_map.width == plain_map.width, "'Verwinkelt': Kartengröße unverändert")
	var ohne_gaenge := false
	for ebene in 12:
		if DungeonGenerator.layout_for(plain, ebene) != DungeonGenerator.Layout.TUNNELS:
			ohne_gaenge = true
	_check(ohne_gaenge, "ohne Affix gibt es auch andere Grundrisse")

	var sealed := _card(500, 3)
	sealed.card_affix_ids = [&"verschlossen"] as Array[StringName]
	var tresore := 0
	var ebenen := 0
	var schluessel_ok := true
	var ohne_affix_tresore := 0
	for ebene in 12:
		if DungeonGenerator.ist_boss_ebene(sealed, ebene):
			continue
		ebenen += 1
		var karte := DungeonGenerator.generate(sealed, ebene)
		if karte.tresor_cell != Vector2i(-1, -1):
			tresore += 1
			var traeger := false
			for gegner in karte.enemies:
				if int(gegner["id"]) == karte.schluessel_id:
					traeger = true
			if not traeger:
				schluessel_ok = false
		if DungeonGenerator.generate(plain, ebene).tresor_cell != Vector2i(-1, -1):
			ohne_affix_tresore += 1
	_check(ebenen >= 6 and tresore == ebenen, "'Verschlossen': jede normale Ebene hat einen Tresor (%d von %d)" % [tresore, ebenen])
	_check(schluessel_ok, "'Verschlossen': den Schlüssel trägt ein Gegner der Ebene")
	_check(ohne_affix_tresore < ebenen, "ohne Affix hat nicht jede Ebene einen Tresor (%d von %d)" % [ohne_affix_tresore, ebenen])

	# Die neuen Affixe werden gewürfelt, nie doppelt, und haben Texte in beiden Sprachen.
	var gesehen := {}
	var doppelt := false
	for i in 600:
		var wurf := RandomNumberGenerator.new()
		wurf.seed = i
		var ids := CardFactory.roll_card_affixes(20, wurf)
		for id in ids:
			gesehen[id] = true
		for a in ids.size():
			for b in range(a + 1, ids.size()):
				if ids[a] == ids[b]:
					doppelt = true
	_check(not doppelt, "gewürfelte Affixe sind nie doppelt")
	for id in [&"weitlaeufig", &"verwinkelt", &"verschlossen"]:
		_check(gesehen.has(id), "'%s' wird gewürfelt" % id)
		var eintrag: Dictionary = CardFactory.CARD_AFFIXES[id]
		_check(String(eintrag["name"]) != "" and String(eintrag["name_en"]) != ""
			and String(eintrag["desc"]) != "" and String(eintrag["desc_en"]) != "", "'%s' hat Namen und Beschreibung (DE und EN)" % id)

	# Elitär: doppelte Elite-Chance in Encountern.
	var elite_card := _card(700, 3)
	elite_card.modifier_ids = [&"gepanzert"] as Array[StringName]
	elite_card.card_affix_ids = [&"elitaer"] as Array[StringName]
	var base_card := _card(700, 3)
	base_card.modifier_ids = [&"gepanzert"] as Array[StringName]
	var elite_hits := 0
	var base_hits := 0
	for i in 60:
		var rng_a := RandomNumberGenerator.new()
		rng_a.seed = i
		for enemy in EnemyFactory.make_encounter(elite_card, rng_a):
			if "[" in enemy.display_name:
				elite_hits += 1
		var rng_b := RandomNumberGenerator.new()
		rng_b.seed = i
		for enemy in EnemyFactory.make_encounter(base_card, rng_b):
			if "[" in enemy.display_name:
				base_hits += 1
	_check(elite_hits > base_hits,
		"'Elitär' erzeugt mehr Eliten (%d > %d über 60 Encounter)" % [elite_hits, base_hits])

	# Gefährlich: Gegner stärker + mehr Beute (höhere Stufe, damit die
	# 15% nicht in der Ganzzahl-Rundung kleiner Werte verschwinden).
	var danger_card := _card(800, 8)
	danger_card.card_affix_ids = [&"gefaehrlich"] as Array[StringName]
	var normal_card := _card(800, 8)
	var rng_danger := RandomNumberGenerator.new()
	rng_danger.seed = 5
	var rng_normal := RandomNumberGenerator.new()
	rng_normal.seed = 5
	var dangerous := EnemyFactory.make_encounter(danger_card, rng_danger)[0]
	var normal := EnemyFactory.make_encounter(normal_card, rng_normal)[0]
	var danger_power := dangerous.innate_weapon_damage + dangerous.innate_spell_damage \
		+ dangerous.stats.strength + dangerous.stats.intelligence
	var normal_power := normal.innate_weapon_damage + normal.innate_spell_damage \
		+ normal.stats.strength + normal.stats.intelligence
	_check(danger_power > normal_power, "'Gefährlich': Gegner sind stärker")
	_check(dangerous.loot_mult > normal.loot_mult, "'Gefährlich': mehr Beute als Ausgleich")


func _test_events() -> void:
	print("Dungeon-Events (Schreine, Opfersteine, Risiko-Truhen):")
	var a := DungeonGenerator.generate(_card(3131, 3))
	var b := DungeonGenerator.generate(_card(3131, 3))
	_check(str(a.events) == str(b.events),
		"gleicher Seed » identische Events (Position und Typ)")
	# Gezählt werden die normalen Events (Händler/Gefangener kommen extra, selten,
	# die Raststätte kommt extra auf jeder Ebene).
	_check(_normale_events(a) == DungeonGenerator.EVENT_COUNT,
		"Stufe 3: %d Events pro Ebene" % DungeonGenerator.EVENT_COUNT)
	var high := DungeonGenerator.generate(_card(3131, 8))
	_check(_normale_events(high) == DungeonGenerator.EVENT_COUNT + 2,
		"Stufe 8: mehr Events (+1 ab Stufe 5, +1 pro Größenschritt)")

	# Platzierung: begehbar, erreichbar, mit Abstand, kollisionsfrei.
	var placement_ok := true
	for seed_value in [7, 88, 999]:
		var map := DungeonGenerator.generate(_card(seed_value, 4))
		var dist := map.distances_from(map.spawn)
		var taken := {map.boss_cell: true, map.stairs_cell: true}
		for enemy in map.enemies:
			taken[enemy["cell"]] = true
		for chest in map.chests:
			taken[chest["cell"]] = true
		for event in map.events:
			var cell: Vector2i = event["cell"]
			if not map.is_floor(cell) or not dist.has(cell):
				placement_ok = false
			if dist.get(cell, 0) < DungeonGenerator.MIN_EVENT_DIST:
				placement_ok = false
			if taken.has(cell):
				placement_ok = false
			taken[cell] = true
	_check(placement_ok, "Events liegen begehbar, erreichbar und kollisionsfrei")

	# Über viele Karten kommen alle Event-Typen vor.
	var types := {}
	for i in 80:
		for event in DungeonGenerator.generate(_card(i * 13 + 5, 3)).events:
			if _ist_normal(event["type"]):
				types[event["type"]] = true
	_check(types.size() == 6, "über 80 Karten kommen alle 6 Event-Typen vor (%d)" % types.size())

	# Mimic: existiert als Archetyp, lauert aber in keinem Biom-Pool.
	_check(EnemyLibrary.get_archetype(&"mimic") != null, "Mimic-Archetyp existiert")
	var in_pool := false
	for biome in [Enums.Biome.FOREST, Enums.Biome.CAVE, Enums.Biome.RUINS, Enums.Biome.CRYPT]:
		for archetype in EnemyLibrary.archetypes_for_biome(biome, false, 999):
			if archetype.id == &"mimic":
				in_pool = true
	_check(not in_pool, "Mimic taucht in keinem Biom-Pool auf (nur in Risiko-Truhen)")


func _normale_events(map: DungeonMap) -> int:
	var anzahl := 0
	for event in map.events:
		if _ist_normal(event["type"]):
			anzahl += 1
	return anzahl


## Schreine, Opferstein, Risiko-Truhe: die Ereignisse aus dem Würfel der Ebene.
func _ist_normal(typ: int) -> bool:
	return not DungeonEreignisse.ist_sonderereignis(typ) and typ != DungeonGenerator.EventType.RASTSTAETTE


func _test_chest_rarities() -> void:
	print("Truhen-Raritäten:")
	var a := DungeonGenerator.generate(_card(6161, 4))
	var b := DungeonGenerator.generate(_card(6161, 4))
	_check(str(a.chests) == str(b.chests),
		"gleicher Seed » gleiche Truhen-Raritäten (deterministisch)")
	var has_rarity := true
	for chest in a.chests:
		if not chest.has("rarity"):
			has_rarity = false
	_check(has_rarity, "jede Truhe trägt eine Rarität")

	var rarities := {}
	for i in 50:
		for chest in DungeonGenerator.generate(_card(i * 11 + 3, 4)).chests:
			rarities[chest["rarity"]] = true
	_check(rarities.size() >= 3, "Truhen-Raritäten streuen (%d Stufen über 50 Karten)"
		% rarities.size())

	# Die Truhen-Rarität bestimmt die Rarität des Items — nicht die Häufigkeit.
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var legendary := LootGenerator.roll_item_with_rarity(4, Enums.Rarity.LEGENDARY, rng)
	_check(legendary.rarity == Enums.Rarity.LEGENDARY
		and legendary.affixes.size() == LootGenerator.AFFIX_COUNT[Enums.Rarity.LEGENDARY],
		"legendäre Truhe » legendäres Item (4 Affixe)")
	var common := LootGenerator.roll_item_with_rarity(4, Enums.Rarity.COMMON, rng)
	_check(common.rarity == Enums.Rarity.COMMON and common.affixes.is_empty(),
		"gewöhnliche Truhe » gewöhnliches Item")


func _test_map_growth() -> void:
	print("Kartengröße wächst mit der Stufe (alle 5 Stufen +10):")
	var t1 := DungeonGenerator.generate(_card(70, 1))
	_check(t1.width == 48 and t1.height == 36, "Stufe 1: 48×36 (Basisgröße)")
	var t5 := DungeonGenerator.generate(_card(70, 5))
	_check(t5.width == 58 and t5.height == 46, "Stufe 5: 58×46 (+10)")
	var t10 := DungeonGenerator.generate(_card(70, 10))
	_check(t10.width == 68 and t10.height == 56, "Stufe 10: 68×56 (+20)")
	var t99 := DungeonGenerator.generate(_card(70, 99))
	_check(t99.width == 88 and t99.height == 76, "Stufe 99: gedeckelt bei 88×76")

	# Große Karten bleiben zusammenhängend und dichter bevölkert.
	var dist := t10.distances_from(t10.spawn)
	_check(dist.size() == t10.floor_cells().size(),
		"Stufe-10-Karte: jede Bodenzelle erreichbar (Prune-Garantie)")
	var mehr := DungeonGenerator.gegner_gruppen(10) - DungeonGenerator.gegner_gruppen(1)
	_check(mehr > 0 and t10.enemies.size() == t1.enemies.size() + mehr,
		"größere Karte » etwas mehr Gegner (%d = %d + %d)" % [t10.enemies.size(), t1.enemies.size(), mehr])
	_check(t10.chests.size() == DungeonGenerator.CHEST_COUNT + 2,
		"größere Karte » mehr Truhen (%d)" % t10.chests.size())


func _test_gegner_nachschub() -> void:
	print("Dynamische Gegner (Höchstzahl, Nachrücken, Bestand):")
	var map := DungeonGenerator.generate(TestContent.haupt_karte(0), 0)
	var run := {"defeated": []}
	var bestand := GegnerNachschub.bestand(run, map, 0, 1000)
	_check(bestand.size() == map.enemies.size() and run.has("gegner_by_floor"),
		"erstes Betreten: Bestand = Generator-Gegner (%d)" % bestand.size())
	run["defeated"].append(int(bestand[0][0]))
	_check(GegnerNachschub.bestand(run, map, 0, 1000).size() == map.enemies.size() - 1,
		"besiegte Gegner fallen aus dem Bestand")
	bestand = GegnerNachschub.bestand(run, map, 0, 1000)
	var id := GegnerNachschub.neue_id(bestand, run["defeated"], 0, map.enemies.size(), 1000)
	_check(id >= map.enemies.size() and id < 1000, "neue ID über den Generator-IDs (%d)" % id)
	# Voller Bereich: alte Besiegt-Einträge werden aufgeräumt statt zu blockieren.
	var voll: Array = []
	for i in range(map.enemies.size(), 1000):
		voll.append(i)
	var wieder := GegnerNachschub.neue_id([], voll, 0, map.enemies.size(), 1000)
	_check(wieder >= map.enemies.size(), "IDs gehen nie aus (Aufräumen, dann %d)" % wieder)
	# Schlüsselträger: fehlt er im Bestand und ist nicht besiegt, kommt er zurück.
	var tresor_karte := _card(500, 3)
	tresor_karte.card_affix_ids = [&"verschlossen"] as Array[StringName]
	var tresor_map := DungeonGenerator.generate(tresor_karte, 1)
	var traeger_id := tresor_map.schluessel_id
	var tresor_lauf := {"defeated": []}
	var alle := GegnerNachschub.bestand(tresor_lauf, tresor_map, 1, 1000)
	var ist_traeger := func(eintrag: Array) -> bool: return int(eintrag[0]) == traeger_id
	_check(traeger_id >= 0 and alle.filter(ist_traeger).size() == 1, "Ebene mit Tresor: der Schlüsselträger steht im Bestand")
	tresor_lauf["gegner_by_floor"]["1"] = alle.filter(func(eintrag: Array) -> bool: return int(eintrag[0]) != traeger_id)
	var zurueck := GegnerNachschub.bestand(tresor_lauf, tresor_map, 1, 1000)
	_check(zurueck.size() == tresor_map.enemies.size() and zurueck.filter(ist_traeger).size() == 1
		and GegnerNachschub.bestand(tresor_lauf, tresor_map, 1, 1000).size() == zurueck.size(),
		"fehlender Schlüsselträger wird wieder angelegt, aber nur einmal")
	tresor_lauf["defeated"].append(1000 + traeger_id)
	_check(GegnerNachschub.bestand(tresor_lauf, tresor_map, 1, 1000).filter(ist_traeger).is_empty(),
		"besiegter Schlüsselträger kommt nicht wieder")
	# Neue Gegner tauchen auf Boden auf, weit weg vom Helden.
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var weit := true
	var boden := true
	for i in 30:
		var zelle := GegnerNachschub.spawn_zelle(map, rng, map.spawn, [])
		if zelle.x < 0:
			continue
		if not map.is_floor(zelle):
			boden = false
		if absi(zelle.x - map.spawn.x) + absi(zelle.y - map.spawn.y) < GegnerNachschub.MIN_ABSTAND_ZELLEN:
			weit = false
	_check(boden and weit, "Nachschub erscheint auf Boden und weit weg vom Helden")
	# Nie im sichtbaren Bild (Bereich um den Helden).
	var sicht := [map.spawn.x - 14, map.spawn.y - 14, map.spawn.x + 15, map.spawn.y + 15]
	var drin := 0
	for i in 60:
		var zelle := GegnerNachschub.spawn_zelle(map, rng, map.spawn, [], sicht)
		if zelle.x >= sicht[0] and zelle.x < sicht[2] and zelle.y >= sicht[1] and zelle.y < sicht[3]:
			drin += 1
	_check(drin == 0, "Nachschub taucht nie im sichtbaren Bereich auf")



## Boss-Ebene (Lutz 2026-10-24): nur ein Gang zum Boss-Raum, sonst nichts.
func _test_boss_ebene() -> void:
	print("Boss-Ebene:")
	for stufe in [1, 6, 30]:
		var card := _card(4000 + stufe, stufe)
		_check(DungeonGenerator.ist_boss_ebene(card, 2) and not DungeonGenerator.ist_boss_ebene(card, 1)
			and DungeonGenerator.ist_boss_ebene(card, 5) and not DungeonGenerator.ist_boss_ebene(card, 3),
			"Stufe %d: Ebene 3 und 6 sind Boss-Ebenen, Ebene 1, 2 und 4 normal" % stufe)
		var map := DungeonGenerator.generate(card, 2)
		_check(map.has_boss and map.is_floor(map.boss_cell) and map.stairs_cell.x < 0,
			"Stufe %d: Boss im Raum, keine Treppe" % stufe)
		_check(map.enemies.is_empty() and map.chests.is_empty() and map.events.is_empty()
			and map.tresor_cell.x < 0, "Stufe %d: nur der Boss — keine Gegner, Truhen, Events, Tresor" % stufe)
		var dist := map.distances_from(map.spawn)
		_check(dist.size() == map.floor_cells().size() and dist[map.boss_cell] >= DungeonGenerator.BOSS_GANG_LAENGE,
			"Stufe %d: alles erreichbar, der Boss liegt am Ende des Gangs (%d Felder)" % [stufe, dist[map.boss_cell]])
	var karte := DungeonGenerator.generate(_card(5, 5), 2)
	var gang_breite := 0
	for y in karte.height:
		if karte.is_floor(Vector2i(karte.spawn.x + 3, y)):
			gang_breite += 1
	_check(gang_breite == DungeonGenerator.BOSS_GANG_BREITE, "der Gang ist 3 Felder breit (%d)" % gang_breite)
	_check(karte.boss_cell.y < karte.spawn.y - 5 and karte.boss_cell.x > karte.spawn.x + 20,
		"der Gang verläuft nach rechts oben (Spawn %s, Boss %s)" % [karte.spawn, karte.boss_cell])
	var raum_breite := 0
	for y in karte.height:
		if karte.is_floor(Vector2i(karte.boss_cell.x - 3, y)):
			raum_breite += 1
	_check(raum_breite == DungeonGenerator.BOSS_RAUM, "am Ende ein Raum (%d Felder breit)" % raum_breite)
	var a := DungeonGenerator.generate(_card(1, 5), 5)
	var b := DungeonGenerator.generate(_card(99, 5), 5)
	_check(a.cells == b.cells and a.boss_cell == b.boss_cell, "die Boss-Ebene ist immer gleich")


## Die Boss-Figur auf der Boss-Ebene ist derselbe Grundtyp wie der Boss im
## Kampf — über alle Biome, Raritäten, Stufen und Echo-Stärken.
func _test_boss_figur() -> void:
	print("Boss-Figur = Boss im Kampf:")
	var geprueft := 0
	var abweichungen := 0
	var unterschiedlich := {}
	for biome in Enums.Biome.values():
		for rarity in Enums.Rarity.values():
			for stufe in [1, 2, 4, 5, 6, 9, 12, 25]:
				for abschluesse in [0, 2, 5]:
					for seed_value in [11, 4711]:
						var card := _card(seed_value * 13 + stufe * 7 + biome, stufe)
						card.biome = biome
						card.card_rarity = rarity
						card.legendary = rarity == Enums.Rarity.LEGENDARY
						card.times_completed = abschluesse
						# Boss-Ebenen 3, 6, 9, 12 (Index 2, 5, 8, 11).
						var ebene: int = DungeonGenerator.BOSS_ALLE * (1 + (seed_value + stufe) % 4) - 1
						var figur := EnemyFactory.boss_figur_id(card, ebene)
						var rng := RandomNumberGenerator.new()
						rng.seed = EnemyFactory.encounter_seed(card, ebene, -1)
						var foes := EnemyFactory.make_encounter(card, rng, true, ebene)
						geprueft += 1
						if foes.is_empty() or foes[0].archetype_id != figur:
							abweichungen += 1
						unterschiedlich[figur] = true
	_check(abweichungen == 0, "%d Karten: Figur und Kampf-Boss gleich (%d Abweichungen)" % [geprueft, abweichungen])
	_check(unterschiedlich.size() >= 4, "verschiedene Bosse kommen vor (%d Grundtypen)" % unterschiedlich.size())
	# Stufe 1, gewöhnlich: Fallback = frühester Boss, nie zufällig.
	var start := _card(1, 1)
	var figuren := {}
	for seed_value in 40:
		start.seed = seed_value
		figuren[EnemyFactory.boss_figur_id(start, 0)] = true
	_check(figuren.size() == 1, "Stufe-1-Karten zeigen immer den frühesten Boss (%s)" % [figuren.keys()])


# --- Raststätte (Raststaette) -----------------------------------------------------

## Prüfsumme über 240 Ebenen (5 Stufen × 12 Karten × 4 normale Ebenen) OHNE
## die Raststätte, gemessen am Stand vor ihrem Einbau (Commit eccb899): Layout,
## Spawn, Treppe, Tresor, Schlüsselträger, Gegner, Truhen und alle anderen
## Ereignisse (mit ihren IDs) müssen gleich bleiben.
## 2026-12-11: neu gemessen, weil je Ebene zwei Gruppen weniger stehen. Boden,
## Start, Treppe und Tresor sind dabei unverändert geblieben (verglichen).
## 2026-12-18: bewachte Truhe und Wunschbrunnen sind wie die Raststätte
## ausgeblendet (sie kommen ganz hinten dazu); die Summe blieb dabei gleich.
## 2026-12-18: besondere Ebenen (EbenenArten) sind ausgespart; die Summe der
## übrigen Ebenen ist neu gemessen. Vorher gegen den Stand davor geprüft: alle
## 1.302 normalen Ebenen einer Stichprobe (60 Karten × 24 Ebenen, mit Boss-
## Ebenen) hatten denselben Hash, nur die 138 besonderen Ebenen wichen ab.
## 2026-12-19: weniger Gegnergruppen je Ebene (vorher 2472090848). Gegenprobe:
## mit den alten Gruppenzahlen kommt wieder exakt die alte Summe heraus.
## 2026-12-21 (Haupt-Dungeon): neu gemessen (vorher 1366291706), weil die
## Seeds von Ebenenart, Tresor, Truhen und Ereignissen über WeltHash statt hash()
## laufen. Gegenprobe: mit hash() an diesen Stellen kommt wieder exakt die alte
## Summe heraus.
const KARTEN_PRUEFSUMME := 1870633188
const SPAETE_ARTEN: Array[int] = [DungeonGenerator.EventType.RASTSTAETTE,
	DungeonGenerator.EventType.WAECHTER_TRUHE, DungeonGenerator.EventType.BRUNNEN,
	DungeonGenerator.EventType.PORTAL]


func _karten_pruefsumme() -> int:
	var summen: Array = []
	for stufe in [1, 3, 8, 30, 100]:
		for i in 12:
			var card := _card(910000 + i * 7919 + stufe, stufe)
			for ebene in [0, 1, 3, 4]:
				if DungeonGenerator.ebenen_art(card, ebene) != DungeonGenerator.EbenenArt.NORMAL:
					continue
				var map := DungeonGenerator.generate(card, ebene)
				var events: Array = []
				for event in map.events:
					if int(event["type"]) not in SPAETE_ARTEN:
						events.append(event)
				summen.append(hash(str([map.cells, map.spawn, map.stairs_cell, map.tresor_cell,
					map.schluessel_id, map.enemies, map.chests, events])))
	return hash(summen)


func _raststaetten(map: DungeonMap) -> Array:
	return map.events.filter(func(event: Dictionary) -> bool:
		return event["type"] == DungeonGenerator.EventType.RASTSTAETTE)


func _test_raststaette() -> void:
	print("Raststätte (eine je normaler Ebene):")
	_check(_karten_pruefsumme() == KARTEN_PRUEFSUMME,
		"bestehende Karten unverändert: Layout, Gegner, Truhen, alte Ereignisse (Prüfsumme %d)" % _karten_pruefsumme())
	var ebenen := 0
	var genau_eine := true
	var platz_ok := true
	var letzte := true
	var nah := 0
	for stufe in [1, 2, 5, 12, 30, 100]:
		for i in 40:
			var karte := _card(60000 + i * 31 + stufe, stufe)
			if i % 4 == 0:
				karte.card_affix_ids = [&"bevoelkert", &"schatz"] as Array[StringName]
			for ebene in [0, 1, 3, 4, 7]:
				var map := DungeonGenerator.generate(karte, ebene)
				if map.ebenen_art == DungeonGenerator.EbenenArt.ARENA:
					continue  # die Arena hat keine Raststätte (siehe _test_ebenen_arten)
				ebenen += 1
				var rast := _raststaetten(map)
				if rast.size() != 1:
					genau_eine = false
					continue
				var zelle: Vector2i = rast[0]["cell"]
				var belegt := {map.boss_cell: true, map.stairs_cell: true, map.spawn: true, map.tresor_cell: true}
				var hoechste := -1
				for liste in [map.enemies, map.chests, map.events]:
					for eintrag in liste:
						if eintrag != rast[0]:
							belegt[eintrag["cell"]] = true
				# Bewachte Truhe und Brunnen kommen noch nach der Raststätte dazu.
				var ohne_neue: Array = map.events.filter(func(event: Dictionary) -> bool:
					return int(event["type"]) != DungeonGenerator.EventType.WAECHTER_TRUHE \
						and int(event["type"]) != DungeonGenerator.EventType.BRUNNEN)
				for event in ohne_neue:
					if event != rast[0]:
						hoechste = maxi(hoechste, int(event["id"]))
				var zur_treppe := int(map.distances_from(map.stairs_cell).get(zelle, -1))
				platz_ok = platz_ok and map.is_floor(zelle) and map.distances_from(map.spawn).has(zelle) \
					and not belegt.has(zelle) and zur_treppe >= 1
				letzte = letzte and ohne_neue.back() == rast[0] and int(rast[0]["id"]) == hoechste + 1
				if zur_treppe >= Raststaette.TREPPE_MIN and zur_treppe <= Raststaette.TREPPE_MAX:
					nah += 1
	_check(genau_eine, "%d normale Ebenen (Stufe 1 bis 100, mit Affixen): je genau eine Raststätte" % ebenen)
	_check(platz_ok, "begehbar, vom Spawn erreichbar, auf keinem belegten Feld")
	_check(letzte, "hinten angehängt: eigene ID nach allen anderen Ereignissen")
	_check(nah == ebenen, "liegt %d bis %d Wegfelder vor der Treppe (%d von %d)"
		% [Raststaette.TREPPE_MIN, Raststaette.TREPPE_MAX, nah, ebenen])
	var boss_ok := true
	for stufe in [1, 30]:
		for ebene in [2, 5, 14]:
			boss_ok = boss_ok and _raststaetten(DungeonGenerator.generate(_card(77 + stufe, stufe), ebene)).is_empty()
	_check(boss_ok, "Boss-Ebene: keine Raststätte")
	var a := DungeonGenerator.generate(_card(4711, 12), 1)
	var b := DungeonGenerator.generate(_card(4711, 12), 1)
	_check(str(_raststaetten(a)) == str(_raststaetten(b)), "fest je Karte und Ebene")
	var orte := {}
	for i in 30:
		orte[_raststaetten(DungeonGenerator.generate(_card(500 + i, 12), 0))[0]["cell"]] = true
	_check(orte.size() > 20, "andere Karte, anderer Ort (%d Orte auf 30 Karten)" % orte.size())
	_check(not DungeonEreignisse.ist_sonderereignis(DungeonGenerator.EventType.RASTSTAETTE)
		and DungeonGenerator.EventType.RASTSTAETTE == 8 and DungeonGenerator.EventType.GEFANGENER == 7,
		"neuer Typ hinten im Enum, alte Typ-Nummern bleiben")
	var de := DungeonGenerator.ereignis_hinweis(DungeonGenerator.EventType.RASTSTAETTE, "E")
	Loc.set_language("en")
	var en := DungeonGenerator.ereignis_hinweis(DungeonGenerator.EventType.RASTSTAETTE, "E")
	Loc.set_language("de")
	_check(de.begins_with("Raststätte [E]") and en.begins_with("Rest site [E]"), "Hinweis DE/EN: %s / %s" % [de, en])
	# Lexikon: der Eintrag zu den Ereignissen nennt die Raststätte und ihren Ort.
	var lexikon := {}
	for entry in LexiconLibrary.all_entries():
		if entry["t_de"] == "Dungeon-Events":
			lexikon = entry
	_check(String(lexikon.get("b_de", "")).contains("[b]Raststätte[/b] (auf jeder normalen Ebene eine, kurz vor der Treppe; nicht auf der Boss-Ebene)")
		and String(lexikon.get("b_en", "")).contains("[b]Rest site[/b] (one on every normal floor, shortly before the stairs; not on the boss floor)"),
		"Lexikon „Dungeon-Events“ nennt die Raststätte (DE/EN)")


# --- Seltene Ereignisse: Händler und Gefangener (DungeonEreignisse) ----------------

## Drei normale Ebenen (Index 2 ist eine Boss-Ebene).
const NORMALE_EBENEN := [0, 1, 3]


## Bewachte Truhe und Wunschbrunnen (2026-12-18): Platzierung mit eigenem Würfel,
## Werte, Hinweistexte.
func _test_zusatzereignisse() -> void:
	print("Bewachte Truhe und Wunschbrunnen:")
	var truhen := 0
	var brunnen := 0
	var ebenen := 0
	var platz_ok := true
	var ids_ok := true
	var hinten_ok := true
	var gleich_ok := true
	var neue_arten := [DungeonGenerator.EventType.WAECHTER_TRUHE, DungeonGenerator.EventType.BRUNNEN]
	for i in 600:
		var karte := _card(90000 + i, 30)
		var ebene: int = NORMALE_EBENEN[i % 3]
		var map := DungeonGenerator.generate(karte, ebene)
		var nochmal := DungeonGenerator.generate(karte, ebene)
		gleich_ok = gleich_ok and nochmal.events == map.events
		ebenen += 1
		var dist := map.distances_from(map.spawn)
		var belegt := {map.boss_cell: true, map.stairs_cell: true, map.spawn: true, map.tresor_cell: true}
		for liste in [map.enemies, map.chests]:
			for eintrag in liste:
				belegt[eintrag["cell"]] = true
		var ids := {}
		var letzte_alte_id := -1
		var erste_neue_id := 1 << 30
		for event in map.events:
			ids_ok = ids_ok and not ids.has(int(event["id"]))
			ids[int(event["id"])] = true
			platz_ok = platz_ok and not belegt.has(event["cell"])
			belegt[event["cell"]] = true
			if event["type"] in neue_arten:
				erste_neue_id = mini(erste_neue_id, int(event["id"]))
				platz_ok = platz_ok and dist.get(event["cell"], 0) >= DungeonEreignisse.MIN_ABSTAND
				if event["type"] == DungeonGenerator.EventType.WAECHTER_TRUHE:
					truhen += 1
				else:
					brunnen += 1
			else:
				letzte_alte_id = maxi(letzte_alte_id, int(event["id"]))
		hinten_ok = hinten_ok and erste_neue_id > letzte_alte_id
	print("  %d Ebenen (Stufe 30): %d bewachte Truhen, %d Brunnen" % [ebenen, truhen, brunnen])
	_check(truhen > ebenen * 0.07 and truhen < ebenen * 0.18, "bewachte Truhe auf etwa 12 %% der Ebenen (%d)" % truhen)
	_check(brunnen > ebenen * 0.09 and brunnen < ebenen * 0.22, "Wunschbrunnen auf etwa 15 %% der Ebenen (%d)" % brunnen)
	_check(platz_ok and ids_ok, "begehbar, mit Abstand, kollisionsfrei, eindeutige IDs")
	_check(hinten_ok, "neue Ereignisse tragen die höchsten IDs: alle bisherigen behalten ihre ID")
	_check(gleich_ok, "gleiche Karte, gleiche Ereignisse (Seed)")
	var unter := 0
	for i in 300:
		for event in DungeonGenerator.generate(_card(95000 + i, 2)).events:
			if event["type"] in neue_arten:
				unter += 1
	_check(unter == 0, "Stufe 1–2: keine bewachte Truhe, kein Brunnen")
	_check(DungeonGenerator.generate(_card(4242, 30), 2).events.is_empty(), "Boss-Ebene: keine Ereignisse")
	for art in neue_arten:
		_check(DungeonEreignisse.ist_sonderereignis(art), "Art %d gilt als Sonderereignis (nicht im Koop)" % art)
	_check(not DungeonEreignisse.ist_sonderereignis(DungeonGenerator.EventType.RASTSTAETTE)
		and not DungeonEreignisse.ist_sonderereignis(DungeonGenerator.EventType.SHRINE_HEAL),
		"Raststätte und Schreine bleiben, wie sie waren")

	# Werte der bewachten Truhe.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var selten := {Enums.Rarity.RARE: 0, Enums.Rarity.EPIC: 0, Enums.Rarity.LEGENDARY: 0}
	var andere := 0
	for i in 2000:
		var seltenheit := DungeonEreignisse.truhe_seltenheit(rng)
		if selten.has(seltenheit):
			selten[seltenheit] += 1
		else:
			andere += 1
	_check(andere == 0, "bewachte Truhe: nie unter Selten")
	_check(selten[Enums.Rarity.RARE] > 900 and selten[Enums.Rarity.RARE] < 1100
		and selten[Enums.Rarity.EPIC] > 700 and selten[Enums.Rarity.EPIC] < 900
		and selten[Enums.Rarity.LEGENDARY] > 120 and selten[Enums.Rarity.LEGENDARY] < 280,
		"bewachte Truhe: 50 %% Selten, 40 %% Episch, 10 %% Legendär (%s)" % [selten])
	var gold_ok := true
	for stufe in [1, 10, 30, 60]:
		for i in 50:
			var gold := DungeonEreignisse.truhe_gold(stufe, rng)
			var unten := roundi((30 + stufe * 15) * 2.0 * DungeonEreignisse.TRUHE_GOLD_FAKTOR * Scaling.factor(stufe))
			var oben := roundi((50 + stufe * 15) * 2.0 * DungeonEreignisse.TRUHE_GOLD_FAKTOR * Scaling.factor(stufe))
			gold_ok = gold_ok and gold >= unten and gold <= oben
	_check(gold_ok, "bewachte Truhe: Gold folgt der Welt-Kurve (1,5-faches Risiko-Truhen-Gold, sicher)")

	# Werte des Brunnens.
	_check(DungeonEreignisse.brunnen_preis(1) == DungeonEreignisse.BRUNNEN_PREIS, "Brunnen: Stufe 1 kostet den Grundpreis")
	_check(DungeonEreignisse.brunnen_preis(40) == Scaling.gold_preis(DungeonEreignisse.BRUNNEN_PREIS, 40)
		and DungeonEreignisse.brunnen_preis(40) > DungeonEreignisse.brunnen_preis(10), "Brunnen: der Preis wächst wie ein Trank")
	var wuerfe := {}
	for i in 4000:
		var wurf := DungeonEreignisse.brunnen_wurf(rng)
		wuerfe[wurf] = int(wuerfe.get(wurf, 0)) + 1
	_check(wuerfe.size() == 4, "Brunnen: vier Ausgänge (%s)" % [wuerfe])
	_check(wuerfe[DungeonEreignisse.BRUNNEN_NICHTS] > 1250 and wuerfe[DungeonEreignisse.BRUNNEN_NICHTS] < 1550
		and wuerfe[DungeonEreignisse.BRUNNEN_SEGEN] > 850 and wuerfe[DungeonEreignisse.BRUNNEN_SEGEN] < 1150
		and wuerfe[DungeonEreignisse.BRUNNEN_TRAENKE_WURF] > 850 and wuerfe[DungeonEreignisse.BRUNNEN_TRAENKE_WURF] < 1150
		and wuerfe[DungeonEreignisse.BRUNNEN_FUND] > 480 and wuerfe[DungeonEreignisse.BRUNNEN_FUND] < 720,
		"Brunnen: nichts 35 %, Segen 25 %, Tränke 25 %, Fund 15 %")
	var fund_ok := true
	for i in 300:
		var seltenheit := DungeonEreignisse.brunnen_seltenheit(rng)
		fund_ok = fund_ok and (seltenheit == Enums.Rarity.MAGIC or seltenheit == Enums.Rarity.RARE)
	_check(fund_ok, "Brunnen: der Fund ist Magisch oder Selten")

	# Hinweistexte in beiden Sprachen.
	var sprache := Loc.language
	for code in ["de", "en"]:
		Loc.language = code
		for art in neue_arten + [DungeonGenerator.EventType.RISK_CHEST]:
			var hinweis := DungeonGenerator.ereignis_hinweis(art, "E")
			_check(hinweis.contains("[E]") and hinweis.length() > 30, "Hinweis (%s) für Art %d" % [code, art])
	Loc.language = sprache


# --- Besondere Ebenen (EbenenArten) --------------------------------------------------

## Höchstens so viele Beispiel-Ebenen je Art werden im Einzelnen geprüft.
const EBENEN_BEISPIELE := 40


func _test_ebenen_arten() -> void:
	print("Besondere Ebenen (Schatzebene, Arena, Labyrinth, Dunkle Ebene):")
	var Art := DungeonGenerator.EbenenArt
	var zaehl := {Art.NORMAL: 0, Art.SCHATZ: 0, Art.ARENA: 0, Art.LABYRINTH: 0, Art.DUNKEL: 0}
	var beispiele := {Art.SCHATZ: [], Art.ARENA: [], Art.LABYRINTH: [], Art.DUNKEL: []}
	var frueh_normal := true
	var gleich := true
	for i in 500:
		var karte := _card(70000 + i * 17, 1 + i % 40)
		for ebene in 36:
			var art := DungeonGenerator.ebenen_art(karte, ebene)
			gleich = gleich and art == DungeonGenerator.ebenen_art(karte, ebene)
			if ebene < DungeonGenerator.EBENEN_ART_AB or DungeonGenerator.ist_boss_ebene(karte, ebene):
				frueh_normal = frueh_normal and art == Art.NORMAL
				continue
			zaehl[art] += 1
			if art != Art.NORMAL and beispiele[art].size() < EBENEN_BEISPIELE:
				beispiele[art].append([karte, ebene])
	var geeignet: int = zaehl.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	var besonders: int = geeignet - int(zaehl[Art.NORMAL])
	print("  %d geeignete Ebenen: %s" % [geeignet, zaehl])
	_check(frueh_normal, "Ebenen 1 bis 3 und alle Boss-Ebenen bleiben gewöhnlich")
	_check(gleich, "gleiche Karte, gleiche Art (Seed)")
	_check(besonders > geeignet * 0.13 and besonders < geeignet * 0.20,
		"etwa jede 6. normale Ebene ist besonders (%d von %d)" % [besonders, geeignet])
	for art in [Art.SCHATZ, Art.ARENA, Art.LABYRINTH, Art.DUNKEL]:
		_check(int(zaehl[art]) > geeignet * 0.025 and int(zaehl[art]) < geeignet * 0.07,
			"Art %d kommt in etwa gleich oft vor (%d)" % [art, int(zaehl[art])])

	# Schatzebene: viele Truhen, wenige Gegner.
	var schatz_ok := true
	for paar in beispiele[Art.SCHATZ]:
		var karte: DungeonCard = paar[0]
		var map := DungeonGenerator.generate(karte, int(paar[1]))
		var dist := map.distances_from(map.spawn)
		var basis := DungeonGenerator.CHEST_COUNT + DungeonGenerator.size_steps(karte.tier)
		schatz_ok = schatz_ok and map.ebenen_art == Art.SCHATZ and map.chests.size() >= basis * 2 \
			and map.enemies.size() <= maxi(1, DungeonGenerator.gruppen_auf(karte, int(paar[1])) / 3) \
			and dist.has(map.stairs_cell)
	_check(schatz_ok, "Schatzebene: mindestens doppelt so viele Truhen wie sonst, höchstens ein Drittel der Gegner")

	# Labyrinth: nur 2 Felder breite Gänge, wenige Gegner, große Truhe weit von der Treppe.
	var labyrinth_ok := true
	var gaenge_ok := true
	var truhe_ok := true
	for paar in beispiele[Art.LABYRINTH]:
		var karte: DungeonCard = paar[0]
		var map := DungeonGenerator.generate(karte, int(paar[1]))
		var dist := map.distances_from(map.spawn)
		labyrinth_ok = labyrinth_ok and map.ebenen_art == Art.LABYRINTH and dist.has(map.stairs_cell) \
			and map.enemies.size() <= maxi(2, DungeonGenerator.gruppen_auf(karte, int(paar[1])) / 2)
		for cell in map.floor_cells():
			var block := true
			for dx in 3:
				for dy in 3:
					block = block and map.is_floor(cell + Vector2i(dx, dy))
			if block:
				gaenge_ok = false
		var ab_treppe := map.distances_from(map.stairs_cell)
		var grosse := map.chests.filter(func(truhe: Dictionary) -> bool:
			return int(truhe["rarity"]) >= int(Enums.Rarity.RARE) \
				and int(ab_treppe.get(truhe["cell"], 0)) >= DungeonGenerator.LABYRINTH_TRUHE_ABSTAND)
		truhe_ok = truhe_ok and not grosse.is_empty()
	_check(labyrinth_ok, "Labyrinth: Treppe erreichbar, wenige Gegner")
	_check(gaenge_ok, "Labyrinth: nirgends ein 3×3-Block Boden, nur Gänge")
	_check(truhe_ok, "Labyrinth: große Truhe (mindestens Selten) weit von der Treppe")

	# Arena: Halle, drei Wellen, verborgene Treppe, Beute-Truhe, nichts sonst.
	var arena_ok := true
	var wellen_ok := true
	var leer_ok := true
	for paar in beispiele[Art.ARENA]:
		var karte: DungeonCard = paar[0]
		var map := DungeonGenerator.generate(karte, int(paar[1]))
		var dist := map.distances_from(map.spawn)
		arena_ok = arena_ok and map.ebenen_art == Art.ARENA and map.width == DungeonGenerator.ARENA_BREITE \
			and dist.has(map.arena_treppe) and map.stairs_cell == map.arena_treppe and not map.has_boss \
			and dist.has(map.arena_truhe["cell"]) and int(map.arena_truhe["rarity"]) >= int(Enums.Rarity.EPIC)
		wellen_ok = wellen_ok and map.arena_wellen.size() == EbenenArten.WELLEN and map.enemies == map.arena_wellen[0]
		var ids := {}
		for w in map.arena_wellen.size():
			wellen_ok = wellen_ok and map.arena_wellen[w].size() == EbenenArten.WELLEN_GRUPPEN[w]
			for gegner: Dictionary in map.arena_wellen[w]:
				wellen_ok = wellen_ok and not ids.has(int(gegner["id"])) and dist.get(gegner["cell"], 0) >= DungeonGenerator.ARENA_MIN_START
				ids[int(gegner["id"])] = true
		leer_ok = leer_ok and map.events.is_empty() and map.chests.is_empty() and map.tresor_cell.x < 0
	_check(arena_ok, "Arena: Halle, Treppe und Beute-Truhe (mindestens Episch) erreichbar")
	_check(wellen_ok, "Arena: drei Wellen mit %s Gruppen, die erste steht in `enemies`" % [EbenenArten.WELLEN_GRUPPEN])
	_check(leer_ok, "Arena: keine Ereignisse, keine Truhen vor dem Sieg, kein Tresor")

	# Dunkle Ebene: eine Stufe höher.
	var dunkel_ok := true
	for paar in beispiele[Art.DUNKEL]:
		var karte: DungeonCard = paar[0]
		var ebene := int(paar[1])
		dunkel_ok = dunkel_ok and DungeonGenerator.gegner_stufe(karte, ebene) \
			== karte.tier + DungeonGenerator.tiefen_bonus(ebene) + karte.rarity_level_bonus() + 1 \
			and DungeonGenerator.generate(karte, ebene).ebenen_art == Art.DUNKEL
	_check(dunkel_ok, "Dunkle Ebene: Gegnerstufe +1")
	var haupt_dunkel := 0
	var haupt_ok := true
	for ebene in 300:
		var karte := TestContent.haupt_karte(ebene)
		var dunkel := DungeonGenerator.ebenen_art(karte, ebene) == Art.DUNKEL
		haupt_dunkel += 1 if dunkel else 0
		haupt_ok = haupt_ok and DungeonGenerator.gegner_stufe(karte, ebene) \
			== HauptDungeon.stufe(ebene) + (1 if dunkel else 0)
	_check(haupt_ok and haupt_dunkel > 0,
		"Haupt-Dungeon: ebenso, sonst genau die Stufe der Kurve (300 Ebenen, %d dunkel)" % haupt_dunkel)
	var normal := _card(5, 5)
	_check(DungeonGenerator.generate(normal, 0).ebenen_art == Art.NORMAL, "gewöhnliche Ebene: Art 0")

	# Wellen-Logik der Arena (EbenenArten).
	if beispiele[Art.ARENA].is_empty():
		_check(false, "es gibt eine Arena zum Prüfen")
		return
	var arena_karte: DungeonCard = beispiele[Art.ARENA][0][0]
	var arena_ebene := int(beispiele[Art.ARENA][0][1])
	var map := DungeonGenerator.generate(arena_karte, arena_ebene)
	var offset := 1000
	var besiegt: Array = []
	_check(EbenenArten.welle(map, besiegt, arena_ebene, offset) == 0 and not EbenenArten.geschafft(map, besiegt, arena_ebene, offset),
		"Welle 1 läuft, solange nichts besiegt ist")
	var bestand: Array = []
	for gegner: Dictionary in map.enemies:
		bestand.append([int(gegner["id"]), gegner["cell"].x, gegner["cell"].y])
	var welle_1: int = EbenenArten.WELLEN_GRUPPEN[0]
	var welle_2: int = EbenenArten.WELLEN_GRUPPEN[1]
	_check(not EbenenArten.nachruecken(map, bestand, besiegt, arena_ebene, offset) and bestand.size() == welle_1,
		"Welle 1: nichts rückt nach, %d Gruppen stehen" % welle_1)
	EbenenArten.ausgang_anwenden(map, besiegt, [], arena_ebene, offset)
	_check(map.stairs_cell.x < 0 and map.chests.is_empty(), "vor dem Sieg: keine Treppe, keine Truhe")
	for w in EbenenArten.WELLEN:
		for gegner: Dictionary in map.arena_wellen[w]:
			besiegt.append(arena_ebene * offset + int(gegner["id"]))
		if w == 0:
			_check(EbenenArten.welle(map, besiegt, arena_ebene, offset) == 1, "Welle 1 besiegt: Welle 2 läuft")
			_check(EbenenArten.nachruecken(map, bestand, besiegt, arena_ebene, offset) and bestand.size() == welle_1 + welle_2
				and not EbenenArten.nachruecken(map, bestand, besiegt, arena_ebene, offset),
				"Welle 2 rückt nach (%d Gruppen, zweimal gerufen: nur einmal)" % welle_2)
		elif w == 1:
			_check(EbenenArten.welle(map, besiegt, arena_ebene, offset) == 2, "Welle 2 besiegt: Welle 3 läuft")
	_check(EbenenArten.geschafft(map, besiegt, arena_ebene, offset)
		and EbenenArten.welle(map, besiegt, arena_ebene, offset) == EbenenArten.WELLEN, "alle Wellen besiegt: geschafft")
	EbenenArten.ausgang_anwenden(map, besiegt, [], arena_ebene, offset)
	EbenenArten.ausgang_anwenden(map, besiegt, [], arena_ebene, offset)
	_check(map.stairs_cell == map.arena_treppe and map.chests.size() == 1, "nach dem Sieg: Treppe da, genau eine Beute-Truhe (auch bei zweimal Anwenden)")
	var offen_map := DungeonGenerator.generate(arena_karte, arena_ebene)
	EbenenArten.ausgang_anwenden(offen_map, besiegt, [arena_ebene * offset + int(offen_map.arena_truhe["id"])], arena_ebene, offset)
	_check(offen_map.chests.is_empty() and offen_map.stairs_cell == offen_map.arena_treppe, "geöffnete Beute-Truhe kommt nicht wieder")
	var andere_ebene := DungeonGenerator.generate(arena_karte, arena_ebene)
	_check(not EbenenArten.geschafft(andere_ebene, besiegt, arena_ebene + 1, offset),
		"Besiegte einer anderen Ebene zählen nicht (Ebenen-IDs)")

	# Texte, Chip, Licht.
	var sprache := Loc.language
	for code in ["de", "en"]:
		Loc.language = code
		var alle_da := true
		for art in [Art.SCHATZ, Art.ARENA, Art.LABYRINTH, Art.DUNKEL]:
			alle_da = alle_da and not EbenenArten.name_von(art).is_empty() and EbenenArten.hinweis(art).length() > 20
		_check(alle_da and EbenenArten.hinweis(Art.NORMAL).is_empty(), "Namen und Hinweise (%s)" % code)
		_check(EbenenArten.chip(map, [], arena_ebene, offset).contains("1/3")
			and EbenenArten.chip(map, besiegt, arena_ebene, offset) != EbenenArten.chip(map, [], arena_ebene, offset),
			"Chip der Arena nennt die Welle (%s)" % code)
		_check(EbenenArten.wellen_meldung(map, [], arena_ebene, offset).contains("1")
			and not EbenenArten.wellen_meldung(map, besiegt, arena_ebene, offset).is_empty()
			and EbenenArten.wellen_meldung(offen_map, [], arena_ebene, offset).length() > 5
			and EbenenArten.wellen_meldung(DungeonGenerator.generate(normal, 0), [], 0, offset).is_empty(),
			"Wellenmeldungen (%s)" % code)
	Loc.language = sprache
	var stil := {"ambient_energie": 1.0, "licht_energie": 2.0}
	EbenenArten.licht_anwenden(stil, Art.SCHATZ)
	_check(is_equal_approx(float(stil["ambient_energie"]), 1.0), "Licht bleibt auf gewöhnlichen besonderen Ebenen")
	EbenenArten.licht_anwenden(stil, Art.DUNKEL)
	_check(is_equal_approx(float(stil["ambient_energie"]), EbenenArten.DUNKEL_LICHT)
		and is_equal_approx(float(stil["licht_energie"]), 2.0 * EbenenArten.DUNKEL_LICHT), "Dunkle Ebene: weniger Licht")


func _test_seltene_ereignisse() -> void:
	print("Seltene Ereignisse (Händler, Gefangener):")
	var ebenen := 0
	var haendler := 0
	var gefangene := 0
	var platz_ok := true
	var ids_ok := true
	for i in 400:
		var karte := _card(70000 + i, 30)
		var map := DungeonGenerator.generate(karte, NORMALE_EBENEN[i % 3])
		ebenen += 1
		var dist := map.distances_from(map.spawn)
		var ids := {}
		var belegt := {map.boss_cell: true, map.stairs_cell: true, map.spawn: true, map.tresor_cell: true}
		for liste in [map.enemies, map.chests]:
			for eintrag in liste:
				belegt[eintrag["cell"]] = true
		for event in map.events:
			ids_ok = ids_ok and not ids.has(int(event["id"]))
			ids[int(event["id"])] = true
			platz_ok = platz_ok and not belegt.has(event["cell"])
			belegt[event["cell"]] = true
			if event["type"] == DungeonGenerator.EventType.HAENDLER:
				haendler += 1
				platz_ok = platz_ok and dist.get(event["cell"], 0) >= DungeonEreignisse.MIN_ABSTAND
			elif event["type"] == DungeonGenerator.EventType.GEFANGENER:
				gefangene += 1
				platz_ok = platz_ok and dist.get(event["cell"], 0) >= DungeonEreignisse.MIN_ABSTAND
	print("  %d Ebenen (Stufe 30): %d Händler, %d Gefangene" % [ebenen, haendler, gefangene])
	_check(haendler > ebenen * 0.12 and haendler < ebenen * 0.25, "Händler auf etwa 18 % der Ebenen")
	_check(gefangene > ebenen * 0.03 and gefangene < ebenen * 0.1, "Gefangener selten (etwa 6 % der Ebenen)")
	_check(platz_ok and ids_ok, "seltene Ereignisse begehbar, mit Abstand, kollisionsfrei, eindeutige IDs")
	var unter := 0
	for i in 200:
		for event in DungeonGenerator.generate(_card(80000 + i, 2)).events:
			if DungeonEreignisse.ist_sonderereignis(event["type"]):
				unter += 1
	_check(unter == 0, "Stufe 1–2: keine Händler oder Gefangenen")
	var boss_karte := _card(4242, 30)
	var boss_map := DungeonGenerator.generate(boss_karte, 2)
	_check(boss_map.events.is_empty(), "Boss-Ebene: keine Ereignisse")
	# Fest je Karte: gleiche Karte, gleiche Ereignisse; normale Ereignisse zuerst.
	var mit := -1
	for i in 400:
		var probe := _card(70000 + i, 30)
		var map := DungeonGenerator.generate(probe, NORMALE_EBENEN[i % 3])
		for event in map.events:
			if event["type"] == DungeonGenerator.EventType.GEFANGENER:
				mit = i
		if mit >= 0:
			break
	var karte_g := _card(70000 + mit, 30)
	var m1 := DungeonGenerator.generate(karte_g, NORMALE_EBENEN[mit % 3])
	var m2 := DungeonGenerator.generate(karte_g, NORMALE_EBENEN[mit % 3])
	_check(str(m1.events) == str(m2.events), "seltene Ereignisse fest je Karte und Ebene")
	var normal_zuerst := true
	var sonder_gesehen := false
	for event in m1.events:
		if DungeonEreignisse.ist_sonderereignis(event["type"]):
			sonder_gesehen = true
		elif sonder_gesehen and _ist_normal(event["type"]):
			normal_zuerst = false
	_check(normal_zuerst, "normale Ereignisse behalten ihre IDs (seltene hängen hinten an)")

	# Gefangener Held: prozedural, fest je Karte, Level/Werte/Ausrüstung nach Stufe.
	var event_id := -1
	for event in m1.events:
		if event["type"] == DungeonGenerator.EventType.GEFANGENER:
			event_id = int(event["id"])
	var held := DungeonEreignisse.held_erzeugen(karte_g, mit % 3, event_id, 28, ["Aldric"])
	var gleich := DungeonEreignisse.held_erzeugen(karte_g, mit % 3, event_id, 28, ["Aldric"])
	_check(held.display_name == gleich.display_name and held.stats.strength == gleich.stats.strength
		and held.equipment.size() == gleich.equipment.size(), "gleicher Gefangener je Karte/Ebene/Ereignis (%s)" % held.display_name)
	_check(held.is_player and held.level == 28 and held.stat_points == 0, "Level 28, alle Statuspunkte verteilt")
	var summe := 0
	for stat in StatBlock.STAT_NAMES:
		summe += int(held.stats.get(stat))
	_check(summe == 6 * 5 + 27 * held.stat_points_per_level(), "Startwerte: 5 je Wert + Punkte aus 27 Aufstiegen (%d)" % summe)
	var teile_ok := held.equipment.size() >= 4
	for slot in held.equipment:
		var item: ItemInstance = held.equipment[slot]
		teile_ok = teile_ok and item.item_level == 28 and item.rarity >= Enums.Rarity.MAGIC and not item.affixes.is_empty()
	_check(teile_ok, "Ausrüstung: %d Teile auf Item-Level 28, mindestens Magisch" % held.equipment.size())
	_check(held.hp == held.max_hp and held.mp == held.max_mp, "volle HP/MP")
	var namen: Array = []
	var namen_ok := true
	for i in 60:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var name := DungeonEreignisse.held_name(rng, namen)
		namen_ok = namen_ok and name not in namen and name.length() >= 3
		namen.append(name)
	_check(namen_ok, "Namen eindeutig gegenüber vergebenen (%s …)" % ", ".join(namen.slice(0, 5)))
	var niedrig := DungeonEreignisse.held_erzeugen(karte_g, 0, 1, 1, [])
	_check(niedrig.level == 1, "Ziel-Level 1 bleibt Level 1")
	var gespeichert := Combatant.from_dict(JSON.parse_string(JSON.stringify(held.to_dict())))
	_check(gespeichert.level == held.level and gespeichert.equipment.size() == held.equipment.size()
		and gespeichert.display_name == held.display_name, "Gefangener übersteht den Speicher-Rundweg")

	# Fahrender Händler: Angebote nach Biom und Stufe, fest je Karte, Tausch.
	var wald := _card(9001, 40)
	wald.biome = Enums.Biome.FOREST
	var hoehle := _card(9001, 40)
	hoehle.biome = Enums.Biome.CAVE
	var a1 := DungeonEreignisse.angebote(wald, 0, 4)
	_check(str(a1) == str(DungeonEreignisse.angebote(wald, 0, 4)), "Angebote fest je Karte/Ebene/Ereignis")
	_check(a1.size() >= 3 and a1[0]["gibt"][0] == MaterialLibrary.werkstoff(&"leder", MaterialLibrary.stufe_fuer_karte(40)),
		"Wald: Händler bietet Leder der Kartenstufe (%s)" % a1[0]["gibt"][0])
	var a2 := DungeonEreignisse.angebote(hoehle, 0, 4)
	_check(a2[0]["gibt"][0] == MaterialLibrary.werkstoff(&"erz", MaterialLibrary.stufe_fuer_karte(40)),
		"Höhle: Händler bietet Erz (%s)" % a2[0]["gibt"][0])
	var trank_da := false
	for angebot in a1:
		trank_da = trank_da or (bool(angebot["trank"]) and ConsumableLibrary.get_def(angebot["gibt"][0]) != null)
	_check(trank_da, "ein Trank-Angebot ist dabei")
	var klein := _card(9001, 4)
	var a3 := DungeonEreignisse.angebote(klein, 0, 4)
	_check(MaterialLibrary.stufe(a3[0]["gibt"][0]) == 1 and a3[2]["gibt"][0] in [&"heiltrank", &"manatrank"],
		"Stufe 4: Eisen-Stufe und einfache Tränke")
	var text := DungeonEreignisse.angebot_text(a1[0])
	_check(text.contains("für") and text.contains("×"), "Angebotstext: %s" % text)
	var state: Node = load("res://autoload/game_state.gd").new()
	var angebot: Dictionary = a1[0]
	_check(not DungeonEreignisse.bezahlbar(angebot, state) and not DungeonEreignisse.tauschen(angebot, state),
		"ohne Material kein Tausch")
	for teil in angebot["nimmt"]:
		state.add_material(teil[0], int(teil[1]))
	_check(DungeonEreignisse.tauschen(angebot, state), "Tausch mit genug Material")
	var preis_weg := true
	for teil in angebot["nimmt"]:
		preis_weg = preis_weg and state.material_count(teil[0]) == 0
	_check(preis_weg and state.material_count(angebot["gibt"][0]) == int(angebot["gibt"][1]),
		"Preis abgezogen, Ware erhalten")
	var trank_angebot: Dictionary = a1[2]
	for teil in trank_angebot["nimmt"]:
		state.add_material(teil[0], int(teil[1]))
	# Tränke gehen in die Inventare der Helden (Reihenfolge der Party), nicht in
	# den Vorrat: Der liegt in der Stadt.
	var traeger_a := Combatant.create("A", StatBlock.new(), true)
	var traeger_b := Combatant.create("B", StatBlock.new(), true)
	state.party.append(traeger_a)
	state.party.append(traeger_b)
	var trank_id: StringName = trank_angebot["gibt"][0]
	var trank_zahl := int(trank_angebot["gibt"][1])
	while traeger_a.items_frei() > 1:
		traeger_a.item_einstecken(&"gegengift")
	_check(DungeonEreignisse.platz_fehlt(trank_angebot, state) == 0 and DungeonEreignisse.tauschen(trank_angebot, state)
		and state.consumable_count(trank_id) == 0
		and traeger_a.item_anzahl(trank_id) + traeger_b.item_anzahl(trank_id) == trank_zahl
		and traeger_a.items_frei() == 0,
		"Trank-Tausch füllt freie Plätze der Helden, der Vorrat bleibt unberührt")
	# Volle Inventare: gesperrt, der Preis bleibt.
	while traeger_b.items_frei() > 0:
		traeger_b.item_einstecken(&"gegengift")
	for teil in trank_angebot["nimmt"]:
		state.add_material(teil[0], int(teil[1]))
	var material_vorher: int = state.material_count(trank_angebot["nimmt"][0][0])
	_check(DungeonEreignisse.platz_fehlt(trank_angebot, state) == trank_zahl
		and not DungeonEreignisse.tauschen(trank_angebot, state)
		and state.material_count(trank_angebot["nimmt"][0][0]) == material_vorher,
		"volle Inventare: Trank-Angebot gesperrt, nichts bezahlt")
	if trank_zahl > 1:
		traeger_b.items.pop_back()
		_check(DungeonEreignisse.platz_fehlt(trank_angebot, state) == trank_zahl - 1
			and not DungeonEreignisse.tauschen(trank_angebot, state) and traeger_b.items_frei() == 1,
			"passt das Angebot nicht ganz, bleibt es gesperrt")
	# Material-Angebote sind nie betroffen.
	for teil in angebot["nimmt"]:
		state.add_material(teil[0], int(teil[1]))
	_check(DungeonEreignisse.platz_fehlt(angebot, state) == 0 and DungeonEreignisse.tauschen(angebot, state),
		"Material-Angebot bei vollen Inventaren weiter möglich")
	state.free()
	# Texte DE/EN.
	_check(not DungeonGenerator.ereignis_hinweis(DungeonGenerator.EventType.HAENDLER, "E").is_empty()
		and not DungeonGenerator.ereignis_hinweis(DungeonGenerator.EventType.GEFANGENER, "E").is_empty(),
		"Hinweise für Händler und Gefangenen")
	Loc.set_language("en")
	var en := DungeonGenerator.ereignis_hinweis(DungeonGenerator.EventType.GEFANGENER, "E") + " " \
		+ DungeonEreignisse.angebot_text(a1[0])
	Loc.set_language("de")
	_check(en.begins_with("Captive hero") and en.contains(" for "), "Texte englisch: %s" % en)
	# Getauschte Angebote überstehen Speichern/Laden (kein zweiter Tausch).
	var gs: Node = load("res://autoload/game_state.gd").new()
	var lauf := TestContent.lauf_dict(1)
	lauf["haendler_genutzt"] = {"1004": [0, 2]}
	lauf["defeated"] = [DungeonEreignisse.WAECHTER_ID + 1007]
	var zurueck: Dictionary = gs._run_from_dict(JSON.parse_string(JSON.stringify(gs._run_to_dict(lauf))))
	_check(zurueck.get("haendler_genutzt", {}).get("1004", []) == [0, 2]
		and DungeonEreignisse.WAECHTER_ID + 1007 in zurueck.get("defeated", []),
		"Händler-Tausch und besiegte Wächter überstehen den Speicher-Rundweg")
	var ohne: Dictionary = gs._run_from_dict(JSON.parse_string(JSON.stringify(gs._run_to_dict(TestContent.lauf_dict(1)))))
	_check(not ohne.is_empty() and not ohne.has("haendler_genutzt"), "Lauf ohne Händler lädt")
	gs.free()


# --- Fahrender Händler: Ausrüstung gegen Gold -----------------------------------------

## Lauf-Seed der Proben, bei denen es auf den Lauf nicht ankommt.
const LAUF := 4711


## Alles, was eine Ware ausmacht (zum Vergleichen).
func _ware_text(ware: Dictionary) -> String:
	return "%d %d %s" % [int(ware["art"]), int(ware["preis"]), JSON.stringify((ware["teil"] as ItemInstance).to_dict())]


func _waren_text(liste: Array) -> String:
	return "\n".join(liste.map(_ware_text))


## Wert einer Seltenheit in normalen Kämpfen: Maßstab ist das offene Teil (episch
## zum Preis OFFEN_KAEMPFE), jede Seltenheit dreimal so viel wert wie die darunter.
const WERT_JE_STUFE := 3.0


func _wert_kaempfe(seltenheit: Enums.Rarity) -> float:
	return DungeonEreignisse.OFFEN_KAEMPFE * pow(WERT_JE_STUFE, int(seltenheit) - int(Enums.Rarity.EPIC))


func _test_haendler_waren() -> void:
	print("Fahrender Händler: Ausrüstung gegen Gold:")
	var offen := DungeonEreignisse.KAUF_OFFEN
	var verdeckt := DungeonEreignisse.KAUF_VERDECKT
	var karte := _card(9001, 14)
	var w := DungeonEreignisse.waren(karte, 0, 4, LAUF)
	_check(w.size() == 2 and int(w[0]["art"]) == offen and int(w[1]["art"]) == verdeckt, "zwei Waren: offen und verdeckt")
	# Fest je Karte, Ebene und Ereignis, unabhängig vom globalen Zufall.
	randomize()
	randi()
	_check(_waren_text(DungeonEreignisse.waren(karte, 0, 4, LAUF)) == _waren_text(w), "jeder weitere Aufruf bringt dieselbe Ware")
	var verschieden := {}
	for lage: Array in [[karte, 0, 4], [karte, 1, 4], [karte, 0, 5], [_card(9002, 14), 0, 4]]:
		verschieden[_waren_text(DungeonEreignisse.waren(lage[0], lage[1], lage[2], LAUF))] = true
	_check(verschieden.size() == 4, "andere Ebene, anderes Ereignis oder andere Karte: andere Ware")

	# Stufe, Preis und Eigenschaften, Seltenheiten des verdeckten Teils.
	var gezaehlt := {}
	var falsch: Array[String] = []
	var gesamt := 0
	var tabelle: Array[String] = []
	for stufe: int in [3, 4, 7, 14, 29, 63, 150]:
		var erloes := 0.0
		var erloes_max := 0
		var erloes_offen_max := 0
		const WUERFE := 1500
		for i in WUERFE:
			var probe := _card(500000 + stufe * 10000 + i, stufe)
			var ware := DungeonEreignisse.waren(probe, i % 2, i % 9, LAUF)
			var a: ItemInstance = ware[0]["teil"]
			var b: ItemInstance = ware[1]["teil"]
			gesamt += 1
			gezaehlt[b.rarity] = int(gezaehlt.get(b.rarity, 0)) + 1
			erloes += LootGenerator.sell_price(b)
			erloes_max = maxi(erloes_max, LootGenerator.sell_price(b))
			erloes_offen_max = maxi(erloes_offen_max, LootGenerator.sell_price(a))
			if a.rarity != Enums.Rarity.EPIC or a.affixes.size() != LootGenerator.AFFIX_COUNT[Enums.Rarity.EPIC]:
				falsch.append("offenes Teil nicht episch")
			if b.rarity < Enums.Rarity.MAGIC or b.affixes.is_empty():
				falsch.append("verdecktes Teil unter Magisch")
			for teil: ItemInstance in [a, b]:
				if teil.item_level != stufe or teil.base.min_tier > stufe:
					falsch.append("Stufe %d statt %d" % [teil.item_level, stufe])
				if not teil.gemacht or Smith.zerlege_ertrag(teil) != 0:
					falsch.append("gibt Splitter")
				if teil.affixes.any(func(x: Affix) -> bool: return x.boss_id != &""):
					falsch.append("Boss-Affix")
		var preis_offen: int = DungeonEreignisse.waren(_card(1, stufe), 0, 0, LAUF)[0]["preis"]
		var preis_verdeckt: int = DungeonEreignisse.waren(_card(1, stufe), 0, 0, LAUF)[1]["preis"]
		_check(preis_offen == LootGenerator.kampf_preis(3.0, stufe) and preis_verdeckt == LootGenerator.kampf_preis(1.0, stufe),
			"Stufe %d: offen 3 normale Kämpfe (%d Gold), verdeckt 1 (%d Gold)" % [stufe, preis_offen, preis_verdeckt])
		var mittel := erloes / WUERFE
		tabelle.append("Stufe %d: verdeckt %d, Verkauf im Mittel %.0f (%.0f %%), höchstens %d; offen %d, Verkauf höchstens %d"
			% [stufe, preis_verdeckt, mittel, mittel / preis_verdeckt * 100.0, erloes_max, preis_offen, erloes_offen_max])
		_check(mittel < preis_verdeckt * 0.5 and erloes_max < preis_verdeckt and erloes_offen_max < preis_offen,
			"Stufe %d: Kaufen und Verkaufen bringt nie Gewinn" % stufe)
	print("  " + "\n  ".join(tabelle))
	_check(falsch.is_empty(), "%d Waren: offen episch, verdeckt ab Magisch, auf Gegnerstufe der Ebene, ohne Splitter und Boss-Affix %s"
		% [gesamt, falsch.slice(0, 3)])
	# Gegenprobe zum Splitter-Fall: ohne die Markierung gäbe dasselbe Teil welche.
	var fund: ItemInstance = DungeonEreignisse.waren(karte, 0, 4, LAUF)[0]["teil"]
	fund.gemacht = false
	_check(Smith.zerlege_ertrag(fund) > 0, "dasselbe Teil als Fund gäbe Splitter")

	# Chancen: Summe 100, die Würfe treffen sie, der Wert deckt den Preis.
	var summe := 0
	var wert := 0.0
	var daneben: Array[String] = []
	for seltenheit: Enums.Rarity in DungeonEreignisse.VERDECKT_CHANCEN:
		var chance := int(DungeonEreignisse.VERDECKT_CHANCEN[seltenheit])
		summe += chance
		wert += chance / 100.0 * _wert_kaempfe(seltenheit)
		var anteil := 100.0 * int(gezaehlt.get(seltenheit, 0)) / gesamt
		if absf(anteil - chance) > 1.5:
			daneben.append("%s %.1f statt %d %%" % [LootGenerator.rarity_name(seltenheit), anteil, chance])
	_check(summe == 100 and daneben.is_empty() and gezaehlt.size() == DungeonEreignisse.VERDECKT_CHANCEN.size(),
		"verdecktes Teil: %d Würfe treffen die genannten Chancen %s" % [gesamt, daneben])
	var gemessen := 0.0
	for seltenheit: Enums.Rarity in gezaehlt:
		gemessen += float(gezaehlt[seltenheit]) / gesamt * _wert_kaempfe(seltenheit)
	print("  Wert des verdeckten Teils: %.2f Kämpfe (gemessen %.2f), Preis %.1f" % [wert, gemessen, DungeonEreignisse.VERDECKT_KAEMPFE])
	_check(wert >= DungeonEreignisse.VERDECKT_KAEMPFE and wert < DungeonEreignisse.VERDECKT_KAEMPFE * 1.25
		and absf(gemessen - wert) < 0.12, "verdecktes Teil: im Mittel seinen Preis wert, nicht viel mehr")

	# Auf echten Ebenen: Stufe wie die übrigen Funde, auch auf einer dunklen Ebene.
	var dunkel := 3
	while DungeonGenerator.ebenen_art(HauptDungeon.karte_fuer(dunkel), dunkel) != DungeonGenerator.EbenenArt.DUNKEL:
		dunkel += 1
	var dunkle := HauptDungeon.karte_fuer(dunkel)
	var im_dunkeln := DungeonEreignisse.waren(dunkle, dunkel, 7, LAUF)
	_check((im_dunkeln[0]["teil"] as ItemInstance).item_level == dunkle.tier + 1
		and int(im_dunkeln[0]["preis"]) == LootGenerator.kampf_preis(3.0, dunkle.tier + 1),
		"dunkle Ebene %d: Ware und Preis eine Stufe höher wie jeder Fund dort" % (dunkel + 1))

	# Kaufen: Gold, Taschen, höchstens eine Ware je Händler.
	var state: Node = load("res://autoload/game_state.gd").new()
	var genutzt: Array = [0]
	var preis := int(w[1]["preis"])
	state.gold = preis - 1
	_check(not DungeonEreignisse.kaufen(w[1], genutzt, state) and state.gold == preis - 1 and genutzt == [0]
		and state.inventory.is_empty(), "ein Gold zu wenig: kein Kauf, nichts verändert")
	state.gold = preis + int(w[0]["preis"]) + 5
	_check(DungeonEreignisse.kaufen(w[1], genutzt, state) and state.gold == int(w[0]["preis"]) + 5
		and state.inventory == ([w[1]["teil"]] as Array[ItemInstance]) and DungeonEreignisse.gekauft(genutzt) == verdeckt,
		"Kauf: genau der Preis geht ab, das Teil liegt in den Taschen")
	_check(not DungeonEreignisse.kaufen(w[0], genutzt, state) and not DungeonEreignisse.kaufen(w[1], genutzt, state)
		and state.gold == int(w[0]["preis"]) + 5 and state.inventory.size() == 1,
		"danach verkauft er nichts mehr, weder das andere noch dasselbe Teil")
	# Volle Taschen: Das Teil wartet wie jeder Fund.
	state.inventory.clear()
	while state.inventory.size() < state.TASCHEN_LIMIT:
		state.inventory.append(ItemLibrary.make_item(&"ring", 1))
	var voll: Array = []
	state.gold = int(w[0]["preis"])
	_check(DungeonEreignisse.kaufen(w[0], voll, state) and state.gold == 0 and state.inventory.size() == state.TASCHEN_LIMIT
		and state.beute_warteliste == ([w[0]["teil"]] as Array[ItemInstance]), "volle Taschen: das gekaufte Teil wartet, es geht nicht verloren")
	state.free()

	# Der Kauf übersteht Speichern und Laden; eine neue Ebene fängt neu an.
	var gs: Node = load("res://autoload/game_state.gd").new()
	var lauf := TestContent.lauf_dict(1)
	lauf["haendler_genutzt"] = {"1004": genutzt}
	var zurueck: Dictionary = gs._run_from_dict(JSON.parse_string(JSON.stringify(gs._run_to_dict(lauf))))
	var geladen: Array = zurueck["haendler_genutzt"]["1004"]
	gs.gold = 1 << 40
	_check(DungeonEreignisse.gekauft(geladen) == verdeckt and 0 in geladen
		and not DungeonEreignisse.kaufen(w[0], geladen, gs) and not DungeonEreignisse.kaufen(w[1], geladen, gs),
		"nach Speichern und Laden kein zweiter Kauf, der Tausch bleibt vermerkt")
	gs._ebene_frisch(zurueck)
	_check(not zurueck.has("haendler_genutzt"), "neue Ebene: Tausch und Kauf fangen von vorn an")
	gs.free()

	# Er zieht erst weiter, wenn nichts mehr zu holen ist.
	var tausch := DungeonEreignisse.angebote(karte, 0, 4)
	var alle: Array = range(tausch.size())
	_check(not DungeonEreignisse.ausverkauft(tausch, alle) and not DungeonEreignisse.ausverkauft(tausch, [offen])
		and not DungeonEreignisse.ausverkauft(tausch, [verdeckt] + alle.slice(1))
		and DungeonEreignisse.ausverkauft(tausch, alle + [offen]) and DungeonEreignisse.ausverkauft(tausch, [verdeckt] + alle),
		"ausverkauft erst nach allen Angeboten und einem Kauf")

	# Texte DE/EN: Hinweis und Lexikon nennen die Ausrüstung, das Lexikon die Chancen.
	var sprache := Loc.language
	for code in ["de", "en"]:
		Loc.set_language(code)
		var hinweis := DungeonGenerator.ereignis_hinweis(DungeonGenerator.EventType.HAENDLER, "E")
		var lexikon := ""
		for entry in LexiconLibrary.entries(&"dungeon"):
			if entry["title"] == Loc.pick("Dungeon-Events", "Dungeon events"):
				lexikon = String(entry["body"])
		var fehlt: Array[String] = []
		for seltenheit: Enums.Rarity in DungeonEreignisse.VERDECKT_CHANCEN:
			if not lexikon.contains(DungeonEreignisse.chance_text(seltenheit)):
				fehlt.append(DungeonEreignisse.chance_text(seltenheit))
		_check(hinweis.contains(Loc.pick("Ausrüstung gegen Gold", "equipment for gold")) and fehlt.is_empty()
			and not lexikon.contains("{haendler"), "Hinweis und Lexikon (%s) nennen Ware und Chancen %s" % [code, fehlt])
	Loc.set_language(sprache)


## Das verdeckte Teil hängt am Lauf-Seed: im selben Lauf immer dasselbe, im nächsten
## ein anderes. Das offene bleibt wie der Tausch in jedem Lauf gleich.
func _test_haendler_je_lauf() -> void:
	print("Fahrender Händler: das verdeckte Teil je Lauf:")
	var offen_anders: Array[int] = []
	var verdeckt_gleich: Array[int] = []
	var unstet: Array[int] = []
	var preis_anders: Array[int] = []
	var ebenen := 0
	# Mehrere Läufe auf jeder Ebene, darunter Nachbar-Seeds und der größte (32 Bit).
	var laeufe := [1, 2, 3, 4711, 0xFFFFFFFF]
	for ebene in range(6, 156, 5):
		ebenen += 1
		var karte := HauptDungeon.karte_fuer(ebene)
		var offene := {}
		var verdeckte := {}
		var preise := {}
		for lauf: int in laeufe:
			var w := DungeonEreignisse.waren(karte, ebene, 3, lauf)
			# Die Karte entsteht beim Laden und nach jeder Szene neu.
			if _waren_text(w) != _waren_text(DungeonEreignisse.waren(HauptDungeon.karte_fuer(ebene), ebene, 3, lauf)):
				unstet.append(ebene)
			offene[_ware_text(w[0])] = true
			verdeckte[_ware_text(w[1])] = true
			preise[int(w[1]["preis"])] = true
		if offene.size() != 1:
			offen_anders.append(ebene)
		if verdeckte.size() != laeufe.size():
			verdeckt_gleich.append(ebene)
		if preise.size() != 1:
			preis_anders.append(ebene)
	_check(verdeckt_gleich.is_empty(), "%d Ebenen, je %d Läufe: jeder Lauf hat ein anderes verdecktes Teil %s" % [ebenen, laeufe.size(), verdeckt_gleich])
	_check(offen_anders.is_empty(), "das offene Teil ist in jedem Lauf dasselbe %s" % [offen_anders])
	_check(unstet.is_empty(), "gleicher Lauf-Seed: beide Waren gleich %s" % [unstet])
	_check(preis_anders.is_empty(), "der Preis des verdeckten Teils hängt nicht am Lauf %s" % [preis_anders])

	# Auch auf einer einzigen Ebene gelten über viele Läufe die genannten Chancen.
	var feste := HauptDungeon.karte_fuer(20)
	var gezaehlt := {}
	const LAEUFE := 4000
	for lauf in range(1, LAEUFE + 1):
		var seltenheit: int = (DungeonEreignisse.waren(feste, 20, 3, lauf)[1]["teil"] as ItemInstance).rarity
		gezaehlt[seltenheit] = int(gezaehlt.get(seltenheit, 0)) + 1
	var daneben: Array[String] = []
	for seltenheit: Enums.Rarity in DungeonEreignisse.VERDECKT_CHANCEN:
		var anteil := 100.0 * int(gezaehlt.get(seltenheit, 0)) / LAEUFE
		if absf(anteil - int(DungeonEreignisse.VERDECKT_CHANCEN[seltenheit])) > 2.5:
			daneben.append("%s %.1f %%" % [LootGenerator.rarity_name(seltenheit), anteil])
	_check(daneben.is_empty(), "%d Läufe auf derselben Ebene treffen die Chancen %s" % [LAEUFE, daneben])

	# Portal-Karten: Stufe und Preis nach ihrer eigenen Ebene, je Lauf neue Ware, nach
	# dem Speichern (Karte als Dictionary, Lauf-Seed vom Haupt-Lauf) dieselbe.
	var falsch: Array[String] = []
	var portal_teile := {}
	for lauf in range(1, 41):
		var karte := PortalKarte.fuer_portal(lauf, 30)
		var stufe := DungeonGenerator.gegner_stufe(karte, 0)
		var w := DungeonEreignisse.waren(karte, 0, 3, lauf)
		if (w[1]["teil"] as ItemInstance).item_level != stufe or int(w[1]["preis"]) != LootGenerator.kampf_preis(1.0, stufe):
			falsch.append("Lauf %d: Stufe" % lauf)
		var geladen := DungeonCard.from_dict(JSON.parse_string(JSON.stringify(karte.to_dict())))
		if _waren_text(DungeonEreignisse.waren(geladen, 0, 3, lauf)) != _waren_text(w):
			falsch.append("Lauf %d: nach dem Laden anders" % lauf)
		portal_teile[_ware_text(w[1])] = true
	_check(falsch.is_empty() and portal_teile.size() == 40, "40 Portal-Karten: Stufe, Preis und Ware stimmen, auch nach dem Laden %s" % [falsch.slice(0, 3)])
