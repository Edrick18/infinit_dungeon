extends SceneTree
## Headless-Selbsttest fürs Datenmodell:
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/data_selftest.gd
## Baut je ein Beispiel jeder Kern-Resource und prüft die Rechenlogik.

var failures := 0
## Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
## Wächter bliebe der Test danach trotzdem grün. Als Feld, weil die Tests
## über _init und _initialize verteilt sind.
var _waechter: FehlerWaechter


func _init() -> void:
	_waechter = FehlerWaechter.anmelden()
	_test_stat_block()
	_test_skill()
	_test_item()
	_test_character()
	_test_dungeon_card()
	_test_lexicon()
	_test_lexikon_abgleich()
	_test_lexikon_ohne_kartensystem()
	_test_bestiary_category()
	_test_zahl_und_anzahl()
	_test_kartennamen_sprache()
	_test_skillnamen_sprache()
	_test_texte_englisch()
	Loc.set_language("de")


## Die Werkstatt hängt an Autoloads: erst nach dem ersten Bild laden.
func _initialize() -> void:
	await process_frame
	_test_dauer_stapelnder_effekte()
	failures += _waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Datenmodell-Tests bestanden")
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


## Effekt-Klötze ohne Rundenzahl: Gift und Blutung bleiben bis zur Kur, der
## Brand halbiert sich je Zug und erlischt von selbst — „bis zur Kur“ wäre
## für ihn falsch. Wortlaut wie im Test-Protokoll der Werkstatt.
func _test_dauer_stapelnder_effekte() -> void:
	print("Werkstatt: Dauer stapelnder Effekt-Klötze:")
	var werkstatt: GDScript = load("res://scripts/ui/skill_workshop.gd")
	_check(werkstatt != null, "Werkstatt-Skript lädt")
	if werkstatt == null:
		return
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		var kur := Loc.pick("bis zur Kur", "until cured")
		var brand: String = werkstatt._block_description(BlockLibrary.get_block(&"tech_brandbolzen"))
		_check(not brand.contains(kur) and brand.contains(Loc.pick("halbiert sich je Zug", "halves every turn")),
			"%s: Brandbolzen ohne „%s“, mit Halbierung je Zug (%s)" % [sprache, kur, brand.replace("\n", " | ")])
		for id in [&"tech_giftklinge", &"tech_blutung"]:
			var text: String = werkstatt._block_description(BlockLibrary.get_block(id))
			_check(text.contains(Loc.pick("Dauer: bis zur Kur", "Duration: until cured")),
				"%s: %s bleibt bei „%s“" % [sprache, id, kur])
	Loc.set_language("de")


func _test_stat_block() -> void:
	print("StatBlock:")
	var a := StatBlock.new()
	a.strength = 5
	a.vitality = 10
	var b := StatBlock.new()
	b.strength = 3
	a.add(b)
	_check(a.strength == 8 and a.vitality == 10, "add() addiert korrekt")
	var c := StatBlock.new()
	c.agility = 2
	a.add_scaled(c, 4)
	_check(a.agility == 8, "add_scaled() multipliziert korrekt")


func _test_skill() -> void:
	print("Skill (Bauklötze, waffengetrieben):")
	# Flammenhieb: Waffennutzung (physisch) + Zauber + Feuer — alle drei Achsen.
	var weapon := SourceBlock.new()
	weapon.source = Enums.SkillSource.WEAPON
	weapon.mp_cost = 4
	var spell := SourceBlock.new()
	spell.source = Enums.SkillSource.SPELL
	spell.mp_cost = 6
	var fire := ElementBlock.new()
	fire.element = Enums.Element.FIRE

	var skill := Skill.new()
	skill.display_name = "Flammenhieb"
	skill.blocks = [weapon, spell, fire]

	_check(skill.is_valid(), "Waffennutzung + Zauber + Element ist gültig")
	_check(skill.get_sources().size() == 2, "zwei Quellen kombiniert (physisch + magisch)")
	_check(skill.get_mp_cost() == 10, "MP-Kosten ohne Anwender: 4 + 6 = 10")

	var cheaper := ModifierBlock.new()
	cheaper.modifier = Enums.SkillModifier.COST_REDUCTION
	cheaper.magnitude = 50
	skill.blocks.append(cheaper)
	_check(skill.get_mp_cost() == 5, "COST_REDUCTION 50%: 10 » 5")

	# Waffennutzung + Form ist verboten.
	var aoe := FormBlock.new()
	aoe.form = Enums.SkillForm.AOE
	skill.blocks.append(aoe)
	_check(skill.is_valid(), "Waffenangriff + Alle Gegner ist gültig (Salve)")
	aoe.form = Enums.SkillForm.ALLY
	_check(not skill.is_valid(), "Waffenangriff + Verbündeter ist ungültig")

	var no_source := Skill.new()
	no_source.blocks = [fire]
	_check(not no_source.is_valid(), "Skill ohne Quelle ist ungültig")


func _test_item() -> void:
	print("Item (Basis + Affixe):")
	var sword := ItemBase.new()
	sword.display_name = "Kurzschwert"
	sword.slot = Enums.EquipSlot.WEAPON
	sword.base_damage = 8

	var flaming := Affix.new()
	flaming.is_prefix = true
	flaming.name_part = "Flammendes"
	flaming.bonus_damage = 4

	var of_storm := Affix.new()
	of_storm.is_prefix = false
	of_storm.name_part = "des Sturms"
	of_storm.stat_bonus = StatBlock.new()
	of_storm.stat_bonus.agility = 3

	var item := ItemInstance.new()
	item.base = sword
	item.affixes = [flaming, of_storm]

	_check(item.get_display_name() == "Flammendes Kurzschwert des Sturms",
		"Namensbildung Prefix + Basis + Suffix")
	# Genus: Präfix wird passend dekliniert (Spieltest 2026-10-22).
	var namen := {}
	var basis_namen := {&"heiligstab": "Heiligstab", &"axt": "Axt", &"stiefel_schwer": "Panzerstiefel",
		&"ruestung_schwer": "Schwere Rüstung", &"amulett": "Amulett", &"helm_leicht": "Leichter Helm"}
	for id in basis_namen:
		var basis := ItemBase.new()
		basis.id = id
		basis.display_name = basis_namen[id]
		var stueck := ItemInstance.new()
		stueck.base = basis
		stueck.affixes = [flaming]
		namen[id] = stueck.get_display_name()
	_check(namen[&"heiligstab"] == "Flammender Heiligstab" and namen[&"axt"] == "Flammende Axt"
		and namen[&"stiefel_schwer"] == "Flammende Panzerstiefel" and namen[&"amulett"] == "Flammendes Amulett"
		and namen[&"ruestung_schwer"] == "Flammende schwere Rüstung" and namen[&"helm_leicht"] == "Flammender leichter Helm",
		"Präfix nach Genus/Numerus dekliniert %s" % [namen.values()])
	_check(item.get_total_damage() == 12, "Schaden: 8 Basis + 4 Affix = 12")
	_check(item.get_total_stat_bonus().agility == 3, "Stat-Boni aus Affixen summiert")


func _test_character() -> void:
	print("CharacterDef:")
	var hero := CharacterDef.new()
	hero.base_stats = StatBlock.new()
	hero.base_stats.strength = 5
	hero.growth_per_level = StatBlock.new()
	hero.growth_per_level.strength = 2

	_check(hero.stats_at_level(1).strength == 5, "Level 1 = Basiswerte")
	_check(hero.stats_at_level(10).strength == 23, "Level 10: 5 + 9×2 = 23")
	_check(CharacterDef.skill_slots_for_level(1) == 2, "Level 1: 2 Skill-Slots")
	_check(CharacterDef.skill_slots_for_level(5) == 3, "Level 5: 3 Slots")
	_check(CharacterDef.skill_slots_for_level(23) == 6, "Level 23: 6 Slots")


## Die Karte ist der Parametersatz einer Ebene: Im Spielstand steht nur, was
## eine Portal-Karte braucht. stufe_fest und haupt_ebene gehören zu den
## flüchtigen Karten des Haupt-Dungeons und dürfen nie aus einer Datei kommen
## (sonst zählte der Tiefenbonus einer Portal-Karte nicht mehr).
func _test_dungeon_card() -> void:
	print("DungeonCard:")
	var karte := TestContent.portal_karte(9, 4711, 2)
	karte.modifier_ids = [&"burning", &"armored"]
	karte.stufe_fest = true
	karte.haupt_ebene = 12
	var kopie: DungeonCard = karte.duplicate()
	_check(kopie.stufe_fest and kopie.haupt_ebene == 12 and kopie.portal_ebenen == 2,
		"duplicate() nimmt stufe_fest, haupt_ebene und portal_ebenen mit")
	var daten := karte.to_dict()
	_check(not daten.has("stufe_fest") and not daten.has("haupt_ebene") and int(daten.get("portal_ebenen", 0)) == 2,
		"to_dict: portal_ebenen steht drin, stufe_fest und haupt_ebene nie")
	# Durch JSON, wie Spielstand und Netz: Zahlen kommen als Kommazahlen zurück.
	var gelesen: Dictionary = JSON.parse_string(JSON.stringify(daten))
	gelesen["stufe_fest"] = true
	gelesen["haupt_ebene"] = 12
	var zurueck := DungeonCard.from_dict(gelesen)
	_check(zurueck.to_dict() == daten, "Rundweg durch JSON ändert keine Eigenschaft")
	_check(not zurueck.stufe_fest and zurueck.haupt_ebene == -1,
		"from_dict übernimmt stufe_fest und haupt_ebene auch dann nicht, wenn sie in den Daten stehen")
	# Karten aus der Zeit des Kartenlagers (Rohdaten in alten Spielständen).
	var alt := DungeonCard.from_dict({"seed": 7.0, "tier": 4.0, "biome": 1.0, "fortschritt_ebene": 30,
		"favorit": true, "notiz": "x", "name_key": "start", "modifier_ids": "kaputt", "name_teile": null})
	_check(alt.seed == 7 and alt.tier == 4 and alt.biome == Enums.Biome.CAVE and alt.portal_ebenen == 0
		and alt.modifier_ids.is_empty() and alt.name_teile.is_empty(),
		"alte und kaputte Felder werden übergangen, der Rest gelesen")
	_check(DungeonCard.from_dict({"biome": 99, "tier": -3}).biome == Enums.Biome.FOREST
		and DungeonCard.from_dict({"tier": -3}).tier == 1, "unbekanntes Biom und Stufe unter 1 werden zum Grundwert")


func _test_zahl_und_anzahl() -> void:
	print("Loc.zahl / Loc.anzahl:")
	Loc.set_language("de")
	_check(Loc.zahl(1.5) == "1,5" and Loc.zahl(2.0, 2) == "2,00", "DE: Komma (1,5 / 2,00)")
	_check(Loc.anzahl(1, "Runde", "Runden", "round", "rounds") == "1 Runde"
		and Loc.anzahl(3, "Runde", "Runden", "round", "rounds") == "3 Runden", "DE: 1 Runde / 3 Runden")
	Loc.set_language("en")
	_check(Loc.zahl(1.5) == "1.5" and Loc.zahl(1.15, 2) == "1.15", "EN: Punkt (1.5 / 1.15)")
	_check(Loc.anzahl(1, "Punkt", "Punkte", "point", "points") == "1 point"
		and Loc.anzahl(0, "Punkt", "Punkte", "point", "points") == "0 points", "EN: 1 point / 0 points")
	# Ganze Zahlen mit Tausendertrennung (Trainingspreise nach einer Wiedergeburt).
	_check(Loc.ganzzahl(17252250) == "17,252,250" and Loc.ganzzahl(1000) == "1,000" and Loc.ganzzahl(-1500) == "-1,500",
		"EN: Komma als Tausendertrennung (17,252,250)")
	Loc.set_language("de")
	_check(Loc.ganzzahl(0) == "0" and Loc.ganzzahl(999) == "999" and Loc.ganzzahl(1000) == "1.000"
		and Loc.ganzzahl(17252250) == "17.252.250" and Loc.ganzzahl(-1500) == "-1.500"
		and Loc.ganzzahl(1725225000000000) == "1.725.225.000.000.000", "DE: Punkt als Tausendertrennung (17.252.250)")
	_test_lexikon_lauf_und_training()


## Lexikon gegen die Regeln zu Lauf, Serie und Tavernen-Training: Die Zahlen
## kommen aus den Konstanten, und die zurückgebauten Portal-Knöpfe stehen
## nirgends mehr.
func _test_lexikon_lauf_und_training() -> void:
	print("Lexikon: Verlassen, Serie, Training nach Wiedergeburt:")
	var gs_skript: GDScript = load("res://autoload/game_state.gd")
	var faktor: int = gs_skript.TRAINING_WIEDERGEBURT_FAKTOR
	var alt: Array[String] = []
	var wiedergeburt := {"b_de": "", "b_en": ""}
	var ebenen := {"b_de": "", "b_en": ""}
	var level := {"b_de": "", "b_en": ""}
	for entry in LexiconLibrary.all_entries():
		for sprache in ["b_de", "b_en"]:
			var text := String(entry[sprache])
			for wort in ["Dungeon fortsetzen", "Resume dungeon", "Lauf beenden", "End run", "Fortschritt bleibt", "progress is kept"]:
				if text.contains(wort):
					alt.append("%s: %s" % [entry["t_de"], wort])
			if String(entry["t_de"]).begins_with("Wiedergeburt"):
				wiedergeburt[sprache] = text
			if text.contains("[b]Serie:[/b]") or text.contains("[b]Streak:[/b]"):
				ebenen[sprache] = text
			if text.contains("Nachzügler-Bonus:") or text.contains("Catch-up bonus:"):
				level[sprache] = text
	_check(alt.is_empty(), "kein Eintrag nennt „Dungeon fortsetzen“ oder „Lauf beenden“ %s" % [alt])
	_check(String(wiedergeburt["b_de"]).contains("×%d" % faktor) and String(wiedergeburt["b_en"]).contains("×%d" % faktor)
		and String(wiedergeburt["b_de"]).contains("unter %d" % Combatant.REBIRTH_LEVEL)
		and String(wiedergeburt["b_en"]).contains("below %d" % Combatant.REBIRTH_LEVEL)
		and String(wiedergeburt["b_de"]).contains("×1.000.000.000") and String(wiedergeburt["b_en"]).contains("×1,000,000,000")
		and gs_skript.training_aufpreis(99) == 1000000000,
		"„Wiedergeburt“ nennt Faktor ×%d, die Grenze %d und den Deckel" % [faktor, Combatant.REBIRTH_LEVEL])
	_check(String(level["b_de"]).contains("unter %d je Wiedergeburt das Zehnfache" % Combatant.REBIRTH_LEVEL)
		and String(level["b_en"]).contains("ten times as much per rebirth for each level below %d" % Combatant.REBIRTH_LEVEL)
		and faktor == 10, "„Level, XP & Party“ nennt den Aufpreis des Trainings")
	_check(not String(level["b_de"]).contains("heilen nicht") and not String(level["b_en"]).contains("do not heal")
		and String(level["b_de"]).contains("Dungeon verlassen") and String(level["b_en"]).contains("leaving the dungeon"),
		"Heilregel: Start und Ende eines Laufs (auch Verlassen) und Level-Up")
	var prozent := roundi(DungeonGenerator.SERIE_SCHRITT * 100)
	var deckel := prozent * DungeonGenerator.SERIE_DECKEL
	_check(String(ebenen["b_de"]).contains("+%d %% XP und Beute" % prozent)
		and String(ebenen["b_de"]).contains("höchstens +%d %% ab Serie %d" % [deckel, DungeonGenerator.SERIE_DECKEL])
		and String(ebenen["b_de"]).contains("%d oder mehr Level" % DungeonGenerator.UEBERLEGEN_AB)
		and String(ebenen["b_en"]).contains("+%d%% XP and loot" % prozent)
		and String(ebenen["b_en"]).contains("at most +%d%% from streak %d" % [deckel, DungeonGenerator.SERIE_DECKEL])
		and String(ebenen["b_en"]).contains("%d or more levels" % DungeonGenerator.UEBERLEGEN_AB),
		"„Serie“ nennt +%d %% je Stufe, Deckel +%d %% ab Serie %d und die Grenze %d Level"
		% [prozent, deckel, DungeonGenerator.SERIE_DECKEL, DungeonGenerator.UEBERLEGEN_AB])


func _test_kartennamen_sprache() -> void:
	print("Kartennamen DE/EN:")
	Loc.set_language("de")
	var card := TestContent.portal_karte(9, 4711)
	var name_de := card.display_name
	_check(card.name_teile.size() == 3, "neue Karte speichert die Namens-Indizes")
	_check(name_de.begins_with(CardFactory.NAME_PREFIXES[card.name_teile[0]]), "DE-Name aus dem DE-Pool: " + name_de)
	Loc.set_language("en")
	var name_en := card.display_name
	_check(name_en != name_de and name_en.begins_with(CardFactory.NAME_PREFIXES_EN[card.name_teile[0]])
		and name_en.ends_with(CardFactory.NAME_SUFFIXES_EN[card.name_teile[2]]),
		"nach set_language(en) heißt dieselbe Karte englisch: " + name_en)
	Loc.set_language("de")
	# Spielstand und Co-op: Der deutsche Host schickt die Portal-Karte
	# (Net "portal_start"), der englische Gast liest sie in seiner Sprache.
	var paket: Dictionary = JSON.parse_string(JSON.stringify(card.to_dict()))
	_check(String(paket["display_name"]) == name_de, "das Paket trägt den Namen in der Sprache des Hosts")
	Loc.set_language("en")
	var zurueck := DungeonCard.from_dict(paket)
	_check(zurueck.name_teile == card.name_teile and zurueck.display_name == name_en,
		"beim Lesen gelten die Teile, nicht der mitgeschickte Text: " + zurueck.display_name)
	Loc.set_language("de")
	_check(zurueck.display_name == name_de, "zurück auf Deutsch: wieder der DE-Name")
	var gleich := TestContent.portal_karte(9, 4711)
	_check(gleich.to_dict() == card.to_dict(), "gleicher RNG » gleiche Karte und Namens-Teile")

	# Haupt-Dungeon: ein Name je Block von zehn Ebenen, in beiden Sprachen.
	for block in [0, 1, 4, 30]:
		var teile: Array[int] = HauptDungeon.karte_fuer(block * HauptDungeon.BLOCK).name_teile
		var gemeinsam := teile.size() == 3
		for i in HauptDungeon.BLOCK:
			gemeinsam = gemeinsam and HauptDungeon.karte_fuer(block * HauptDungeon.BLOCK + i).name_teile == teile
		Loc.set_language("de")
		var block_de := HauptDungeon.karte_fuer(block * HauptDungeon.BLOCK).display_name
		Loc.set_language("en")
		var block_en := HauptDungeon.karte_fuer(block * HauptDungeon.BLOCK).display_name
		_check(gemeinsam and not block_de.is_empty() and not block_en.is_empty() and block_de != block_en,
			"Block %d: ein Name für alle zehn Ebenen (%s / %s)" % [block, block_de, block_en])
	Loc.set_language("de")

	# Fester Text (ohne Namens-Teile) bleibt in jeder Sprache, wie er ist.
	card.display_name = "Meine Karte"
	_check(card.name_teile.is_empty() and card.display_name == "Meine Karte", "Text zuweisen setzt einen festen Namen")
	var fest := DungeonCard.from_dict(card.to_dict())
	Loc.set_language("en")
	_check(fest.name_teile.is_empty() and fest.display_name == "Meine Karte",
		"fester Text übersteht den Rundweg und den Sprachwechsel")
	Loc.set_language("de")
	var kaputt := DungeonCard.from_dict({"display_name": "Ersatz", "name_teile": [99, 0, 0]})
	_check(kaputt.display_name.is_empty() or kaputt.display_name == "Ersatz",
		"Namens-Teile außerhalb der Pools: kein Absturz („%s“)" % kaputt.display_name)


func _test_skillnamen_sprache() -> void:
	print("Skillnamen DE/EN:")
	Loc.set_language("de")
	var held := HeroLibrary.create_hero("Testheld", &"feuerstab")
	var start: Skill = held.skills[0]
	_check(start.display_name == "Feuerball" and start.name_key == "kit:feuerstab", "Start-Skill mit Schlüssel")
	Loc.set_language("en")
	_check(start.display_name == "Fireball", "Start-Skill wechselt nach set_language(en)")
	var vorlage := Skill.new()
	vorlage.blocks.append(BlockLibrary.get_block(&"src_weapon"))
	vorlage.display_name = "Double strike"
	vorlage.name_key = "rezept:doppelschlag"
	WerkstattLogik.ins_buch(held, vorlage)
	var buch: Skill = held.rezeptbuch.back()
	_check(buch.name_key == "rezept:doppelschlag", "Rezeptbuch-Kopie behält den Schlüssel")
	var eigen := Skill.new()
	eigen.display_name = "Mein Ball"
	var zurueck := Skill.from_dict(start.to_dict())
	Loc.set_language("de")
	_check(zurueck.display_name == "Feuerball" and buch.display_name == "Doppelschlag",
		"Roundtrip + Rückwechsel: Feuerball / Doppelschlag")
	_check(Skill.from_dict(eigen.to_dict()).display_name == "Mein Ball", "eigener Name bleibt")
	start.display_name = "Umbenannt"
	Loc.set_language("en")
	_check(start.display_name == "Umbenannt" and start.name_key.is_empty(), "umbenannter Skill behält seinen Namen")
	# Migration alter Spielstände ohne name_key.
	var alt_vorlage := Skill.from_dict({"name": "Doppelschlag", "block_ids": []})
	var alt_en := Skill.from_dict({"name": "New skill", "block_ids": []})
	var alt_kit := Skill.from_dict({"name": "Weapon Strike", "block_ids": []})
	var alt_frei := Skill.from_dict({"name": "Mein Hieb", "block_ids": []})
	_check(alt_vorlage.display_name == "Double strike", "Alt-Vorlage DE » EN: " + alt_vorlage.display_name)
	_check(alt_frei.name_key.is_empty() and alt_frei.display_name == "Mein Hieb", "Alt-Eigenname bleibt")
	Loc.set_language("de")
	_check(alt_en.display_name == "Neuer Skill" and alt_kit.display_name == "Waffenhieb",
		"Alt-Namen EN » DE: Neuer Skill / Waffenhieb")
	_check(Skill.from_dict({"name": "Feuerball", "name_key": "", "block_ids": []}).name_key.is_empty(),
		"gespeichertes leeres name_key bleibt leer (kein Migrieren)")
	var schluessel := {}
	for rezept in WerkstattLogik.REZEPTE:
		schluessel[rezept[3]] = true
	_check(schluessel.size() == WerkstattLogik.REZEPTE.size(), "Vorlagen-Schlüssel eindeutig")


func _test_texte_englisch() -> void:
	print("Texte im Englisch-Modus:")
	Loc.set_language("en")
	_check(LootGenerator.rarity_name(Enums.Rarity.EPIC) == "Epic"
		and ItemInfo.raritaet_name(Enums.Rarity.MAGIC) == "Magic", "Seltenheit englisch")
	# ItemInfo bleibt ohne UiTheme-Abhängigkeit: UiTheme braucht über
	# MenueKulisse den Autoload GameState und kompiliert hier (-s) nicht.
	_check(not FileAccess.get_file_as_string("res://scripts/ui/item_info.gd").contains("UiTheme."),
		"ItemInfo kompiliert ohne Autoloads (Farben aus Stil3D.PAL)")
	_check(LootGenerator.truhen_name(Enums.Rarity.RARE) == "Rare chest", "Truhe englisch")
	_check(CardFactory.card_affix_name(&"reich") == "Rich"
		and CardFactory.card_affix_desc(&"reich") == "+60% gold from battles", "Karten-Affix englisch")
	var deutsche_skillnamen := EnemyLibrary.SKILL_NAMEN_EN.keys()
	var deutsch_gefunden := ""
	for archetype in EnemyLibrary.all_archetypes():
		for skill in archetype.skill_pool:
			if skill.display_name in deutsche_skillnamen \
					and EnemyLibrary.SKILL_NAMEN_EN[skill.display_name] != skill.display_name:
				deutsch_gefunden = skill.display_name
	_check(deutsch_gefunden.is_empty(), "keine deutschen Gegner-Skills im Englisch-Modus " + deutsch_gefunden)
	_check(EnemyLibrary.get_archetype(&"baer").skill_pool[0].display_name == "Paw Swipe", "Prankenhieb » Paw Swipe")
	# Ein Grund-Skill ohne Eintrag in SKILL_NAMEN_EN bliebe still deutsch:
	# DE- und EN-Bibliothek Skill für Skill vergleichen.
	var namen_en: Array[String] = []
	for archetype in EnemyLibrary.all_archetypes():
		for gegner_skill in archetype.skill_pool:
			namen_en.append(gegner_skill.display_name)
	Loc.set_language("de")
	var namen_de: Array[String] = []
	for archetype in EnemyLibrary.all_archetypes():
		for gegner_skill in archetype.skill_pool:
			namen_de.append(gegner_skill.display_name)
	var unuebersetzt := ""
	for i in mini(namen_de.size(), namen_en.size()):
		if namen_de[i] == namen_en[i] and EnemyLibrary.SKILL_NAMEN_EN.get(namen_de[i], "") != namen_de[i]:
			unuebersetzt += " " + namen_de[i]
	_check(not namen_de.is_empty() and namen_de.size() == namen_en.size() and unuebersetzt.is_empty(),
		"jeder Gegner-Skill hat einen englischen Namen" + unuebersetzt)
	Loc.set_language("en")
	var hinweis := DungeonGenerator.ereignis_hinweis(DungeonGenerator.EventType.SHRINE_WARD, "E")
	var ergebnis := DungeonGenerator.schrein_ergebnis(DungeonGenerator.EventType.SHRINE_WARD)
	var notiz := DungeonGenerator.segen_notiz(&"segen_schutz")
	var zahl := "%d%%" % DungeonGenerator.SEGEN_SCHUTZ
	_check(zahl in hinweis and zahl in ergebnis and zahl in notiz, "Schutzschrein nennt überall Rüstung +30%")
	_check(DungeonGenerator.segen_status(&"segen_schutz") == [Enums.Status.DEF_UP, DungeonGenerator.SEGEN_SCHUTZ],
		"Segen-Wirkung aus derselben Quelle")
	var alle := hinweis + ergebnis + notiz + DungeonGenerator.mimic_meldung() + DungeonGenerator.opfer_meldung(5) \
		+ DungeonGenerator.truhen_meldung(Enums.Rarity.EPIC, 5)
	_check(not "Rüstung" in alle and not "Truhe" in alle and not "Gold" in alle, "Ereignis-Meldungen englisch: " + alle)
	var held := Combatant.create("Hero", StatBlock.new(), true)
	var skill := Skill.new()
	skill.display_name = "Fireball"
	var zeilen: Array[String] = [Battle.einsatz_zeile(held, skill), "Dummy takes 5 damage."]
	_check(WerkstattLogik.ohne_einsatz_zeile(zeilen, held, skill) == (["Dummy takes 5 damage."] as Array[String]),
		"Skill-Test filtert die Ansage auch auf Englisch")
	var portal_en := DungeonGenerator.ereignis_hinweis(DungeonGenerator.EventType.PORTAL, "E")
	Loc.set_language("de")
	var portal_de := DungeonGenerator.ereignis_hinweis(DungeonGenerator.EventType.PORTAL, "E")
	_check("portal map" in portal_en and "[E]" in portal_en and "Portal-Karte" in portal_de and "[E]" in portal_de
		and portal_de != portal_en, "Portal-Hinweis in beiden Sprachen mit Taste (%s / %s)" % [portal_de, portal_en])
	zeilen = [Battle.einsatz_zeile(held, skill), "x"]
	_check(WerkstattLogik.ohne_einsatz_zeile(zeilen, held, skill).size() == 1, "… und auf Deutsch")


func _test_lexicon() -> void:
	print("Lexikon (Spielhilfe, zweisprachig):")
	_check(LexiconLibrary.categories().size() >= 6, "mindestens 6 Kategorien")
	_check(LexiconLibrary.all_entries().size() >= 20,
		"mindestens 20 Einträge (%d)" % LexiconLibrary.all_entries().size())

	# Jeder Eintrag ist vollständig zweisprachig und einer Kategorie zugeordnet.
	var category_ids := {}
	for category in LexiconLibrary.categories():
		category_ids[category["id"]] = true
	var complete := true
	for entry in LexiconLibrary.all_entries():
		if not category_ids.has(entry["cat"]):
			complete = false
			printerr("    Eintrag ohne Kategorie: %s" % entry.get("t_de", "?"))
		for key in ["t_de", "t_en", "b_de", "b_en"]:
			if String(entry.get(key, "")).is_empty():
				complete = false
				printerr("    unvollständig: %s (%s)" % [entry.get("t_de", "?"), key])
	_check(complete, "jeder Eintrag hat Titel + Inhalt in Deutsch UND Englisch")

	# Jede Kategorie hat Einträge, und die Sprache schaltet die Inhalte um.
	var all_filled := true
	for category in LexiconLibrary.categories():
		if LexiconLibrary.entries(category["id"]).is_empty():
			all_filled = false
	_check(all_filled, "keine leere Kategorie")

	# Werte aus dem Spiel stehen als Platzhalter im Text (z. B. der Armbrust-
	# Durchschlag) und sind beim Abruf in beiden Sprachen eingesetzt.
	var offen: Array[String] = []
	var platzhalter := RegEx.create_from_string("\\{[a-z_]+\\}")
	for sprache in ["de", "en"]:
		Loc.language = sprache
		for category in LexiconLibrary.categories():
			if category["id"] == &"bestiarium" or category["id"] == &"chronik":
				continue
			for eintrag in LexiconLibrary.entries(category["id"]):
				var treffer := platzhalter.search(String(eintrag["body"]))
				if treffer != null:
					offen.append("%s: %s" % [eintrag["title"], treffer.get_string()])
	_check(offen.is_empty(), "kein offener Platzhalter im Lexikon %s" % [offen])

	# Konzentrieren: Die Konzentration verbraucht nur ein direkter Treffer
	# (Battle.fokus_regel). Der alte Satz „beim nächsten offensiven Einsatz“
	# stimmt für reine Brand-/Gift-Skills nicht mehr.
	for sprache in ["de", "en"]:
		Loc.language = sprache
		var fokus_text := ""
		for eintrag in LexiconLibrary.entries(&"kampf"):
			if eintrag["title"] == Loc.pick("Konzentrieren (Fokus)", "Focus (psyche up)"):
				fokus_text = String(eintrag["body"])
		_check(not fokus_text.is_empty()
			and not fokus_text.contains(Loc.pick("offensiven Einsatz", "offensive action"))
			and fokus_text.contains(Loc.pick("direktem Treffer", "direct hit"))
			and fokus_text.contains(Loc.pick("Brand", "burn")),
			"%s: Lexikon „Konzentrieren“ nennt direkte Treffer und die Brand-/Gift-Ausnahme" % sprache)

	# Beschwörungs-HP: Sockel × Wachstumskurve + Geist × Faktor (wie
	# Battle._summon). Der alte Satz „15 + Willenskraft×5“ ließ die Kurve aus.
	# Das Attribut heißt wie in der Oberfläche „Geist“ (HeroLibrary.STAT_LABELS).
	for sprache in ["de", "en"]:
		Loc.language = sprache
		var summon_text := ""
		for eintrag in LexiconLibrary.entries(&"kampf"):
			if eintrag["title"] == Loc.pick("Beschwörungen", "Summons"):
				summon_text = String(eintrag["body"])
		_check(not summon_text.is_empty()
			and not summon_text.contains(Loc.pick("15 + Willenskraft", "15 + spirit"))
			and not summon_text.contains(Loc.pick("15 + Geist", "15 + spirit"))
			and summon_text.contains("15 × %s^" % Loc.zahl(Scaling.GROWTH_PER_LEVEL, 2))
			and summon_text.contains(Loc.pick("Geist × %d", "spirit × %d") % Battle.SUMMON_HP_PER_SPIRIT),
			"%s: Lexikon „Beschwörungen“ nennt Sockel × Wachstum je Level + Geist × %d"
			% [sprache, Battle.SUMMON_HP_PER_SPIRIT])

	Loc.language = "de"
	var de_title: String = LexiconLibrary.entries(&"kampf")[0]["title"]
	Loc.language = "en"
	var en_title: String = LexiconLibrary.entries(&"kampf")[0]["title"]
	Loc.language = "de"
	_check(de_title != en_title, "Sprachumschaltung liefert andere Texte (%s / %s)"
		% [de_title, en_title])
	_check(Loc.pick("Hallo", "Hello") == "Hallo", "Loc.pick: Deutsch als Standard")
	Loc.language = "en"
	_check(Loc.pick("Hallo", "Hello") == "Hello", "Loc.pick: Englisch nach Umschaltung")
	Loc.language = "de"

	# Eigennamen-Lokalisierung: set_language() leert die Definitions-Caches,
	# danach bauen die Bibliotheken ihre Namen in der neuen Sprache.
	Loc.set_language("en")
	var sword_found := false
	for base in ItemLibrary.bases_for_tier(1):
		if base.display_name == "Sword":
			sword_found = true
	_check(sword_found, "EN: Item-Basis heißt 'Sword'")
	_check(ConsumableLibrary.get_def(&"heiltrank").display_name == "Healing Potion",
		"EN: Heiltrank heißt 'Healing Potion'")
	_check(MaterialLibrary.display_name(&"eisenerz") == "Iron Ore",
		"EN: Material heißt 'Iron Ore'")
	_check(EnemyLibrary.get_archetype(&"wolf").display_name == "Wolf",
		"EN: Wolf bleibt Wolf")
	Loc.set_language("de")
	_check(ConsumableLibrary.get_def(&"heiltrank").display_name == "Heiltrank",
		"Rückschaltung: wieder 'Heiltrank' (Cache-Reset wirkt)")


## Text eines festen Lexikon-Eintrags in der aktuellen Sprache (Schlüssel ist
## der deutsche Titel), so wie der Spieler ihn liest: mit eingesetzten Werten.
## Leer, wenn es den Eintrag nicht gibt.
func _lexikon_text(titel_de: String) -> String:
	for entry in LexiconLibrary.all_entries():
		if entry["t_de"] == titel_de:
			var titel := Loc.pick(entry["t_de"], entry["t_en"])
			for eintrag in LexiconLibrary.entries(entry["cat"]):
				if eintrag["title"] == titel:
					return String(eintrag["body"])
	return ""


## Erste Zeile eines Textes, die `teil` enthält (ohne Groß-/Kleinschreibung).
func _zeile_mit(text: String, teil: String) -> String:
	for zeile in text.split("\n"):
		if zeile.to_lower().contains(teil.to_lower()):
			return zeile
	return ""


## Prozentangabe in der Schreibweise des Lexikons („12 %“ / „12%“).
func _prozent(wert: int) -> String:
	return Loc.pick("%d %%", "%d%%") % wert


## Faktor ohne überflüssige Nullen (1,2 · 1,12 · 2).
func _kurz(wert: float) -> String:
	return Loc.zahl(wert, 2).rstrip("0").rstrip(",.")


## Lexikon gegen den Code: Namen und Werte, die das Spiel aus seinen Tabellen
## nimmt, müssen im Lexikon stehen — sonst veraltet es unbemerkt (ein neuer
## Boss fehlte in Signaturen und Boss-Beute, die Elite-Modifikatoren fehlten
## ganz, die englische Fassung hatte weniger Punkte als die deutsche).
func _test_lexikon_abgleich() -> void:
	print("Lexikon gegen den Code (Bosse, Modifikatoren, Schichten, Echo):")
	# Gleiche Gliederung in beiden Sprachen: fehlt drüben ein Punkt oder ein
	# Absatz, fehlt dort eine Regel.
	var ungleich: Array[String] = []
	for entry in LexiconLibrary.all_entries():
		var de := String(entry["b_de"])
		var en := String(entry["b_en"])
		if de.count("•") != en.count("•") or de.count("\n") != en.count("\n"):
			ungleich.append("%s (Punkte %d/%d, Absätze %d/%d)" % [entry["t_de"],
				de.count("•"), en.count("•"), de.count("\n") + 1, en.count("\n") + 1])
	_check(ungleich.is_empty(),
		"je Eintrag gleich viele Aufzählungspunkte und Absätze in DE und EN %s" % [ungleich])

	# Echo eines Bosses: an der Karte gemessen statt aus den Konstanten gerechnet,
	# mit denen auch das Lexikon seine Zahlen einsetzt.
	var echo_karte := DungeonCard.new()
	echo_karte.legendary = true
	echo_karte.times_completed = 1
	var echo_stufen := echo_karte.legacy_boss_bonus()
	var echo_beute := roundi((echo_karte.legacy_beute_faktor() - 1.0) * 100)
	var echo_xp := roundi((echo_karte.legacy_xp_faktor() - 1.0) * 100)
	echo_karte.times_completed = 100000
	var echo_stufen_max := echo_karte.legacy_boss_bonus()
	var echo_beute_max := roundi((echo_karte.legacy_beute_faktor() - 1.0) * 100)
	var echo_xp_max := roundi((echo_karte.legacy_xp_faktor() - 1.0) * 100)
	# Der Deckel: so viele Siege, bis nichts mehr wächst, für alle drei Werte gleich.
	var deckel_siege: Array[int] = []
	for wert: Array in [[&"legacy_boss_bonus", echo_stufen_max], [&"legacy_beute_faktor", 1.0 + echo_beute_max / 100.0],
			[&"legacy_xp_faktor", 1.0 + echo_xp_max / 100.0]]:
		echo_karte.times_completed = 0
		while echo_karte.times_completed < 1000 and not is_equal_approx(float(echo_karte.call(wert[0])), float(wert[1])):
			echo_karte.times_completed += 1
		deckel_siege.append(echo_karte.times_completed)
	_check(deckel_siege[0] == deckel_siege[1] and deckel_siege[1] == deckel_siege[2],
		"Echo: Stufen, Beute und Erfahrung enden beim selben Sieg %s" % [deckel_siege])

	# Portale: Spannen aus vielen gewürfelten Portal-Karten.
	var portal := _portale_messen()

	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		var en: bool = sprache == "en"

		# Boss-Signaturen: jeder Boss mit Signatur in der Signatur-Zeile, die
		# übrigen Bosse wenigstens im Eintrag (dort steht, dass sie keine haben).
		var mechanik := _lexikon_text("Boss-Mechaniken")
		var signaturen := _zeile_mit(mechanik, "[b]Signatures:[/b]").to_lower()
		var boss_fehlt: Array[String] = []
		for archetype in EnemyLibrary.all_archetypes():
			var name := archetype.display_name.to_lower()
			if EnemyFactory.BOSS_SIGNATURES.has(archetype.id):
				if not signaturen.contains(name):
					boss_fehlt.append(archetype.display_name)
			elif archetype.is_boss_capable and not mechanik.to_lower().contains(name):
				boss_fehlt.append(archetype.display_name)
		for id in EnemyFactory.BOSS_SIGNATURES:
			if EnemyLibrary.get_archetype(id) == null:
				boss_fehlt.append(String(id))
		_check(not signaturen.is_empty() and boss_fehlt.is_empty(),
			"%s: „Boss-Mechaniken“ nennt jeden Boss, alle mit Signatur in der Signatur-Zeile %s"
			% [sprache, boss_fehlt])

		# Boss-Besonderheiten: jede mit ihren Werten, dazu die ausgenommenen Bosse.
		var besonder := _zeile_mit(mechanik, Loc.pick("[b]Besonderheiten[/b]", "[b]Quirks[/b]"))
		var besonder_text := mechanik.substr(mechanik.find(besonder)) if not besonder.is_empty() else ""
		var bes_fehlt: Array[String] = []
		for teil: String in [_prozent(roundi(BossBesonderheiten.SCHILD_PHASE2 * 100)),
				_prozent(roundi(BossBesonderheiten.SCHILD_PHASE3 * 100)),
				"×" + _kurz(BossBesonderheiten.MARKE_FAKTOR), "×" + _kurz(BossBesonderheiten.FENSTER_FAKTOR),
				_prozent(roundi(BossBesonderheiten.KRAFT_HP * 100)),
				_prozent(BossBesonderheiten.KRAFT_ANGRIFF),
				Loc.pick("ab Gegnerstufe %d", "from enemy tier %d") % BossBesonderheiten.AB_STUFE]:
			if not besonder_text.contains(teil):
				bes_fehlt.append(teil)
		for id in BossBesonderheiten.OHNE:
			var ohne_name := EnemyLibrary.get_archetype(id).display_name
			if not besonder.contains(ohne_name):
				bes_fehlt.append(ohne_name)
		_check(not besonder.is_empty() and bes_fehlt.is_empty(),
			"%s: „Boss-Mechaniken“ führt die Boss-Besonderheiten mit allen Werten und den Ausnahmen %s"
			% [sprache, bes_fehlt])

		# Lern-Treppe: Aufladung ab dem zweiten Boss, der Rest ab dem dritten; die
		# ersten beiden Gruppen-Rollen ab Ebene 7, alle ab Ebene 10.
		var rollen_zeile := _lexikon_text("Gruppen-Rollen").get_slice("\n", 0)
		var treppe_fehlt: Array[String] = []
		for ebene: int in [6, 9]:
			if not mechanik.get_slice("\n", 0).contains(Loc.pick("ab Ebene %d)", "from floor %d)") % ebene):
				treppe_fehlt.append("Boss: Ebene %d" % ebene)
		for ebene: int in [7, 10]:
			if not rollen_zeile.contains(Loc.pick("ab Ebene %d)", "from floor %d)") % ebene):
				treppe_fehlt.append("Rollen: Ebene %d" % ebene)
		_check(treppe_fehlt.is_empty(), "%s: Lexikon nennt, ab welcher Ebene Bosse und Gruppen mehr können %s" % [sprache, treppe_fehlt])
		var risiko := _zeile_mit(_lexikon_text("Dungeon-Events"), Loc.pick("[b]Risiko-Truhe", "[b]Risk chest"))
		_check(risiko.contains("[E]") and risiko.contains(_prozent(roundi(DungeonGenerator.RISIKO_MIMIC * 100))),
			"%s: Lexikon nennt Taste und Chance der Risiko-Truhe" % sprache)

		# Boss-Beute: je Boss eine Zeile mit den Grundwerten seiner Boss-Affixe.
		var beute := _lexikon_text("Boss-Beute")
		var beute_fehlt: Array[String] = []
		for eintrag in ItemLibrary.BOSS_AFFIXE:
			var boss: EnemyArchetype = EnemyLibrary.get_archetype(eintrag[1])
			if boss == null:
				beute_fehlt.append(String(eintrag[1]))
				continue
			var zeile := _zeile_mit(beute, "[b]%s:[/b]" % boss.display_name)
			var art := String(eintrag[6])
			var wert := ""  # Element-Rider stehen ohne Zahl in der Zeile
			if art.is_empty() or art == "mp":
				wert = _prozent(int(eintrag[5]))
			elif art == "ruestung" or art.begins_with("stat:"):
				wert = "+%d" % int(eintrag[5])
			if zeile.is_empty() or (not wert.is_empty() and not zeile.contains(wert)):
				beute_fehlt.append("%s (%s: %s)" % [boss.display_name, eintrag[0], wert])
		_check(not beute.is_empty() and beute_fehlt.is_empty()
			and beute.contains(_prozent(roundi(BossBeute.CHANCE * 100)))
			and beute.contains(_prozent(roundi(BossBeute.CHANCE_LEGACY * 100))),
			"%s: „Boss-Beute“ führt jeden Boss aus BOSS_AFFIXE mit seinen Werten und beide Chancen %s"
			% [sprache, beute_fehlt])

		# Elite-Modifikatoren: jeder Modifikator der Bibliothek mit seiner Wirkung.
		var elite := _lexikon_text("Elite-Modifikatoren")
		var mod_fehlt: Array[String] = []
		for modifier in EnemyLibrary.all_modifiers():
			var zeile := _zeile_mit(elite, "[b]" + modifier.display_name)
			if zeile.is_empty():
				mod_fehlt.append(modifier.display_name)
				continue
			# Anführer-Affixe teilen ihre Faktoren: die stehen in ihrer Überschrift.
			var wo := elite if modifier.aura_status >= 0 else zeile
			for faktor: float in [modifier.hp_multiplier, modifier.damage_multiplier,
					modifier.speed_multiplier, modifier.loot_multiplier, modifier.xp_multiplier]:
				if not is_equal_approx(faktor, 1.0) and not wo.contains("×" + _kurz(faktor)):
					mod_fehlt.append("%s ×%s" % [modifier.display_name, _kurz(faktor)])
			if modifier.armor_bonus != 0 and not zeile.contains("+%d" % modifier.armor_bonus):
				mod_fehlt.append("%s +%d" % [modifier.display_name, modifier.armor_bonus])
			if modifier.aura_status >= 0 and not zeile.contains(_prozent(modifier.aura_potency)):
				mod_fehlt.append("%s %s" % [modifier.display_name, _prozent(modifier.aura_potency)])
			var ab := Loc.pick("ab Stufe %d", "from tier %d") % modifier.min_tier
			if modifier.min_tier > EnemyFactory.ELITE_AB_STUFE and not zeile.contains(ab):
				mod_fehlt.append("%s %s" % [modifier.display_name, ab])
		_check(not elite.is_empty() and mod_fehlt.is_empty()
			and elite.to_lower().contains(Loc.pick("ab stufe %d", "from tier %d") % EnemyFactory.ELITE_AB_STUFE)
			and elite.contains(_prozent(roundi(EnemyFactory.ELITE_CHANCE * 100)))
			and elite.contains(_prozent(roundi(EnemyFactory.CHAMPION_CHANCE * 100))),
			"%s: „Elite-Modifikatoren“ führt jeden Modifikator mit Wirkung, dazu Elite- und Champion-Chance %s"
			% [sprache, mod_fehlt])

		# Schichten der Gegner-Generierung: alle Regionen, alle Klassen und
		# Sorten, die Kombo-Schicht mit ihrer Chance.
		var schichten := _lexikon_text("Geschichtete Gegner-Generierung").to_lower()
		var schicht_fehlt: Array[String] = []
		for biome in EnemyFactory.BIOME_VARIANTS:
			var region: Dictionary = EnemyFactory.BIOME_VARIANTS[biome]
			var praefix := String(region["prefix_en" if en else "prefix"]).strip_edges()
			if not schichten.contains(praefix.to_lower()):
				schicht_fehlt.append(praefix)
		for gruppe in EnemyFactory.VARIANT_GROUPS:
			for variante: Dictionary in EnemyFactory.VARIANT_GROUPS[gruppe]:
				var name := String(variante.get("name_en", variante["name"]) if en else variante["name"])
				if not schichten.contains(name.to_lower()):
					schicht_fehlt.append("%s/%s" % [gruppe, name])
		_check(not schichten.is_empty() and schicht_fehlt.is_empty()
			and schichten.contains(Loc.pick("kombo", "combo"))
			and schichten.contains(_prozent(roundi(EnemyFactory.KOMBO_CHANCE * 100)))
			and schichten.contains(_prozent(roundi(EnemyFactory.VARIANT_CHANCE * 100))),
			"%s: „Geschichtete Gegner-Generierung“ nennt alle Regionen, Klassen/Sorten und die Kombo-Schicht %s"
			% [sprache, schicht_fehlt])

		# Gruppen-Deckel: der Deckel und die beiden Beispiele (vier und fünf Gegner).
		var deckel := EnemyFactory.GRUPPEN_DECKEL_HP
		_check(schichten.contains(Loc.pick("gruppen-deckel", "group cap"))
			and schichten.contains(Loc.pick("summe über %s", "sum is above %s") % _kurz(deckel))
			and schichten.contains("×" + _kurz(deckel / 4.0)) and schichten.contains("×" + _kurz(deckel / 5.0))
			and schichten.contains(Loc.pick("mal %s", "times %s") % _kurz(EnemyFactory.CHAMPION_HP_MULT)),
			"%s: „Geschichtete Gegner-Generierung“ nennt den Gruppen-Deckel (%s) mit Beispielen" % [sprache, _kurz(deckel)])

		# Echo der Bosse: Wirkung je Sieg, die Regel „zählt nicht“ und der Deckel.
		var echo := _lexikon_text("Echo der Bosse")
		_check(echo.contains(Loc.pick("+%d Stufen", "+%d tiers") % echo_stufen)
			and echo.contains(Loc.pick("+%d %% Beute und +%d %% Erfahrung", "+%d%% loot and +%d%% experience") % [echo_beute, echo_xp])
			and echo.contains(Loc.pick("mit %s statt %s", "with a %s chance instead of %s")
				% [_prozent(roundi(BossBeute.CHANCE_LEGACY * 100)), _prozent(roundi(BossBeute.CHANCE * 100))])
			and echo.contains(Loc.pick("%d oder mehr über", "%d or more above") % DungeonGenerator.UEBERLEGEN_AB),
			"%s: „Echo der Bosse“ nennt je Sieg +%d Stufen, +%d %% Beute, +%d %% Erfahrung, die Boss-Affix-Chance und die Grenze %d Level"
			% [sprache, echo_stufen, echo_beute, echo_xp, DungeonGenerator.UEBERLEGEN_AB])
		_check(echo.contains(Loc.pick("Nach %d gezählten Siegen", "after %d counted victories") % deckel_siege[0])
			and echo.contains("+%d," % echo_stufen_max)
			and echo.contains("+%s (×%s)" % [_prozent(echo_beute_max), _kurz(1.0 + echo_beute_max / 100.0)])
			and echo.contains("+%s (×%s)" % [_prozent(echo_xp_max), _kurz(1.0 + echo_xp_max / 100.0)]),
			"%s: „Echo der Bosse“ nennt den Deckel nach %d Siegen (+%d Stufen, +%d %%, +%d %%)"
			% [sprache, deckel_siege[0], echo_stufen_max, echo_beute_max, echo_xp_max])

		# Große Bosse: der Regel-Eintrag mit Spanne und Runen, dahinter je Boss aus
		# GrosseBosse einer mit Ebene, Beiname, Kampfregel und Belohnung.
		var grosse := _lexikon_text(LexiconLibrary.TITEL_GROSSE_BOSSE)
		var gegner_eintraege := LexiconLibrary.entries(&"gegner")
		var stelle := -1
		for i in gegner_eintraege.size():
			if gegner_eintraege[i]["title"] == Loc.pick(LexiconLibrary.TITEL_GROSSE_BOSSE, "The great bosses"):
				stelle = i + 1
		var gross_fehlt: Array[String] = []
		for i in GrosseBosse.REIHE.size():
			var id: StringName = GrosseBosse.REIHE[i]
			var gross_daten: Dictionary = GrosseBosse.BOSSE[id]
			var eintrag: Dictionary = gegner_eintraege[stelle + i] if stelle > 0 and stelle + i < gegner_eintraege.size() else {}
			var text := String(eintrag.get("body", ""))
			var gold := Loc.ganzzahl(Scaling.gold_preis(GrosseBosse.GOLD_BASIS, HauptDungeon.stufe(int(gross_daten["ebene"]))))
			var pflicht: Array[String] = [Loc.pick("Ebene %d", "Floor %d") % (int(gross_daten["ebene"]) + 1),
				GrosseBosse.titel(id), GrosseBosse.regel_text(id), Loc.pick("%s Gold", "%s gold") % gold]
			if gross_daten["rune"] != &"":
				pflicht.append(MaterialLibrary.display_name(gross_daten["rune"]))
				if not grosse.contains(MaterialLibrary.display_name(gross_daten["rune"])):
					gross_fehlt.append("%s: Rune im Regel-Eintrag" % id)
			if eintrag.get("title", "") != GrosseBosse.anzeige_name(id):
				gross_fehlt.append("%s: Eintrag" % id)
			for teil in pflicht:
				if teil.is_empty() or not text.contains(teil):
					gross_fehlt.append("%s: %s" % [id, teil])
		_check(GrosseBosse.REIHE.size() == 10 and gross_fehlt.is_empty(),
			"%s: das Lexikon führt jeden großen Boss mit Ebene, Kampfregel und Belohnung %s" % [sprache, gross_fehlt])
		_check(grosse.contains(Loc.pick("Auf Ebene 15 bis 150", "From floor 15 to 150"))
			and grosse.contains(Loc.pick("Ab Ebene 165", "From floor 165")) and DungeonGenerator.ist_grosser_boss(164)
			and GrosseBosse.auf_ebene(164) == &"", "%s: „Die großen Bosse“ nennt die Ebenen 15 bis 150 und den Wechsel ab 165" % sprache)

		# Portale & Portal-Karten: Chance, erste Ebene, Länge, Stufen, Legendär.
		var portale := _lexikon_text("Portale & Portal-Karten")
		_check(portale.contains(Loc.pick("mit %s Chance", "with a %s chance") % _prozent(portal["chance"]))
			and portale.contains(Loc.pick("ab Ebene %d und", "from floor %d and") % portal["ab_ebene"])
			and portale.contains(Loc.pick("%d bis %d normale Ebenen", "%d to %d normal floors") % [portal["ebenen_min"], portal["ebenen_max"]])
			and portale.contains(Loc.pick("%d bis %d Stufen über", "%d to %d tiers above") % [portal["stufen_min"], portal["stufen_max"]]),
			"%s: „Portale & Portal-Karten“ nennt die gemessenen Werte %s" % [sprache, portal])
		_check(portale.contains(Loc.pick("Legendär gibt es ab Stufe %d", "Legendary exists from tier %d") % portal["legendaer_ab"]),
			"%s: „Portale & Portal-Karten“ nennt die erste Stufe legendärer Karten (%d)" % [sprache, portal["legendaer_ab"]])
		var affix_fehlt: Array[String] = []
		for id: StringName in CardFactory.CARD_AFFIXES:
			if not portale.contains("%s (%s)" % [CardFactory.card_affix_name(id), CardFactory.card_affix_desc(id)]):
				affix_fehlt.append(String(id))
		_check(affix_fehlt.is_empty(), "%s: „Portale & Portal-Karten“ führt jeden Karten-Affix mit Wirkung %s" % [sprache, affix_fehlt])

		# Haupt-Dungeon: Gegnerstufen der Beispiel-Ebenen und das Ende der Kurve,
		# gerechnet wie im Spiel (Karte der Ebene, DungeonGenerator.gegner_stufe).
		var haupt := _lexikon_text("Der Haupt-Dungeon")
		var stufen_fehlt: Array[String] = []
		for ebene: int in [1, 16, 31, 61, 151, 301]:
			var beispiel := Loc.pick("Ebene %d: %d", "floor %d: %d") % [ebene, HauptDungeon.karte_fuer(ebene - 1).tier]
			if not haupt.contains(beispiel):
				stufen_fehlt.append(beispiel)
		_check(not haupt.is_empty() and stufen_fehlt.is_empty(),
			"%s: „Der Haupt-Dungeon“ nennt die Gegnerstufen der Beispiel-Ebenen %s" % [sprache, stufen_fehlt])
		var ende := _erste_zahl_nach(haupt, Loc.pick("Ab Ebene ", "From floor "))
		var je_bosse := _erste_zahl_nach(haupt, Loc.pick("kommt alle ", ", every "))
		_check(ende > 0 and je_bosse > 0
			and HauptDungeon.stufe(ende - 1 + 3 * je_bosse) == HauptDungeon.stufe(ende - 1) + 1
			and HauptDungeon.stufe(ende - 1 + 30 * je_bosse) == HauptDungeon.stufe(ende - 1) + 10,
			"%s: ab Ebene %d kommt wirklich alle %d Bosse eine Stufe dazu" % [sprache, ende, je_bosse])

		# Element-Resistenz wirkt in Prozent mit Deckel (Combatant.element_resist).
		var elemente := _lexikon_text("Elemente & ihre Signaturen")
		_check(not elemente.contains(Loc.pick("flach", "flat"))
			and elemente.contains(_prozent(Combatant.ELEMENT_RESIST_MAX)),
			"%s: „Elemente“ nennt die Element-Resistenz in Prozent mit Deckel %s"
			% [sprache, _prozent(Combatant.ELEMENT_RESIST_MAX)])

		# Wasser und Erde: Zahlen und Wechselwirkungen aus den Kampf-Konstanten.
		var wasser_zeile := _zeile_mit(elemente, Loc.pick("[b]Wasser:[/b]", "[b]Water:[/b]"))
		_check(wasser_zeile.contains("×" + _kurz(Battle.WASSER_SCHADEN))
			and wasser_zeile.contains(Loc.anzahl(Battle.DURCHNAESST_ZUEGE, "Zug", "Züge", "turn", "turns"))
			and wasser_zeile.contains("×" + _kurz(Battle.NASS_BLITZ_FAKTOR))
			and wasser_zeile.contains(_prozent(Battle.SCHLAMM_TEMPO))
			and wasser_zeile.contains(_prozent(roundi(Battle.NASS_BRAND_FAKTOR * 100)))
			and wasser_zeile.contains(Loc.pick("doppelter", "double")) and is_equal_approx(Battle.NASS_EIS_FAKTOR, 2.0)
			and wasser_zeile.contains(Battle.status_display_name(Enums.Status.DURCHNAESST).to_lower()),
			"%s: „Elemente“ nennt Wasser mit Faktor, Dauer und den vier Wechselwirkungen" % sprache)
		var erd_zeile := _zeile_mit(elemente, Loc.pick("[b]Erde:[/b]", "[b]Earth:[/b]"))
		_check(erd_zeile.contains(_prozent(Battle.ERDE_ZERTRUEMMERN))
			and erd_zeile.contains(_prozent(Combatant.ZERTRUEMMERN_MAX))
			and erd_zeile.contains(Loc.pick("Rüstung", "armor")) and erd_zeile.contains(Loc.pick("Stumpf", "blunt"))
			and erd_zeile.contains("×" + _kurz(Combatant.ARMOR_CLASS_MULT[Enums.ArmorClass.PLATE][Enums.PhysicalSubtype.BLUNT])),
			"%s: „Elemente“ nennt Erde gegen Rüstung als Stumpf, %s je Treffer, Deckel %s"
			% [sprache, _prozent(Battle.ERDE_ZERTRUEMMERN), _prozent(Combatant.ZERTRUEMMERN_MAX)])
		_check(_lexikon_text("Schadensarten & Rüstungsklassen").contains(Loc.pick("[b]Erde:[/b]", "[b]Earth:[/b]")),
			"%s: „Schadensarten & Rüstungsklassen“ nennt den Erdzauber" % sprache)

		# Attribute heißen im Lexikon wie in der Oberfläche.
		var attribute := _lexikon_text("Attribute & abgeleitete Werte")
		var attr_fehlt: Array[String] = []
		for stat in HeroLibrary.STAT_LABELS:
			var label := String(HeroLibrary.STAT_LABELS[stat][1 if en else 0])
			if not attribute.contains("[b]%s:[/b]" % label):
				attr_fehlt.append(label)
		_check(attr_fehlt.is_empty(), "%s: „Attribute“ nutzt die Namen der Oberfläche %s" % [sprache, attr_fehlt])
	Loc.set_language("de")


## Zahl direkt hinter dem ersten Vorkommen von `anker` (-1 = keine).
func _erste_zahl_nach(text: String, anker: String) -> int:
	var treffer := RegEx.create_from_string("%s(\\d+)" % anker).search(text)
	return int(treffer.get_string(1)) if treffer != null else -1


## Portale so, wie das Spiel sie würfelt: Anteil der Ebenen mit Portal, erste
## Ebene (ab 1), Zahl der normalen Ebenen und Stufen über der Haupt-Ebene.
func _portale_messen() -> Dictionary:
	var wuerfe := 0
	var portale := 0
	var ab_ebene := 1 << 30
	for run_seed in range(1, 3001):
		for ebene in 8:
			var da := DungeonPortale.hat_portal(ebene, run_seed)
			if da:
				ab_ebene = mini(ab_ebene, ebene + 1)
			if ebene in [3, 4, 6, 7]:  # normale Ebenen ab Ebene 4
				wuerfe += 1
				portale += 1 if da else 0
	var gemessen := {"chance": roundi(100.0 * portale / wuerfe), "ab_ebene": ab_ebene,
		"ebenen_min": 1 << 30, "ebenen_max": 0, "stufen_min": 1 << 30, "stufen_max": -(1 << 30)}
	for run_seed in range(1, 401):
		var karte := PortalKarte.fuer_portal(run_seed, 33)
		var plus := karte.tier - HauptDungeon.karte_fuer(33).tier
		gemessen["ebenen_min"] = mini(gemessen["ebenen_min"], karte.portal_ebenen)
		gemessen["ebenen_max"] = maxi(gemessen["ebenen_max"], karte.portal_ebenen)
		gemessen["stufen_min"] = mini(gemessen["stufen_min"], plus)
		gemessen["stufen_max"] = maxi(gemessen["stufen_max"], plus)
	# Erste Stufe, auf der eine Portal-Karte legendär sein kann.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	gemessen["legendaer_ab"] = -1
	for stufe in range(1, 11):
		for i in 1000:
			if CardFactory.roll_rarity(stufe, rng) == Enums.Rarity.LEGENDARY:
				gemessen["legendaer_ab"] = stufe
				break
		if int(gemessen["legendaer_ab"]) > 0:
			break
	return gemessen


## Das Karten-System gibt es nicht mehr: Kein Artikel darf noch auf Lager,
## Belohnungs- oder Legacy-Karten verweisen, auch nicht über eingesetzte Werte
## (Medaillen-Stufen).
func _test_lexikon_ohne_kartensystem() -> void:
	print("Lexikon ohne altes Karten-System:")
	var worte := {
		"de": ["Kartenlager", "Schatzkarte", "Belohnungskarte", "Streifzug", "Legacy", "Wunsch-Karte",
			"Wunschkarte", "Kartenhüter", "Kartenstufe", "Startkarte", "Karten-Archiv"],
		"en": ["map storage", "treasure map", "reward map", "foray", "legacy", "wish map", "map keeper",
			"map tier", "starter map", "map archive"],
	}
	for sprache: String in worte:
		Loc.set_language(sprache)
		var gefunden: Array[String] = []
		for category in LexiconLibrary.categories():
			for eintrag in LexiconLibrary.entries(category["id"]):
				var text := (String(eintrag["title"]) + "\n" + String(eintrag["body"])).to_lower()
				for wort: String in worte[sprache]:
					if text.contains(wort.to_lower()):
						gefunden.append("%s: %s" % [eintrag["title"], wort])
		_check(gefunden.is_empty(), "%s: kein Artikel nennt entfallene Begriffe %s" % [sprache, gefunden])
	Loc.set_language("de")


func _test_bestiary_category() -> void:
	print("Bestiarium im Lexikon:")
	var found := false
	for category in LexiconLibrary.categories():
		if category["id"] == &"bestiarium":
			found = true
	_check(found, "Bestiarium-Kategorie existiert")
	var entries := LexiconLibrary.entries(&"bestiarium")
	_check(entries.size() == EnemyLibrary.all_archetypes().size() + 1,
		"ein Eintrag pro Grundtyp + Fortschritts-Zeile (%d)" % entries.size())
	var hidden := 0
	for entry in entries:
		if entry["title"] == "???":
			hidden += 1
	_check(hidden == EnemyLibrary.all_archetypes().size(),
		"ohne Kills sind alle Einträge verborgen (???)")
