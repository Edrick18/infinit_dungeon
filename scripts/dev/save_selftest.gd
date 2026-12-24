extends SceneTree
## Headless-Selbsttest für das Speichersystem: Serialisierungs-Rundwege und
## echte Datei-I/O (auf einem eigenen Testpfad — NIE dem echten Spielstand).
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/save_selftest.gd

const TEST_SAVE_PATH := "user://selftest_savegame.json"

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_stat_block_roundtrip()
	_test_skill_roundtrip()
	_test_item_instance_roundtrip()
	_test_portal_karte_roundtrip()
	_test_combatant_roundtrip()
	_test_gamestate_roundtrip()
	_test_file_io()
	_test_atomar_und_sicherung()
	_test_gamestate_datei()
	_test_aenderung_von_aussen()
	_test_defekter_slot_wechsel()
	_test_neuere_version()
	_test_formpruefung()
	_test_alter_stand()
	_test_inventar_ueberschuss()
	_test_unbekannte_gegenstaende()
	_test_abgebrochene_uebernahme()
	_test_altstaende()
	_test_autosave_nur_bei_aenderung()
	_test_beenden_modus()
	_test_fenster_x_nach_kampf()
	_test_fortschritt_rundweg()
	_test_rastlager_im_spielstand()
	_test_grosse_bosse_im_spielstand()
	_test_boss_wahl_im_spielstand()
	_test_unbrauchbarer_lauf()
	_test_serie_im_spielstand()
	_test_lauf_laedt_in_den_dungeon()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Speichersystem-Tests bestanden")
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


func _test_stat_block_roundtrip() -> void:
	print("StatBlock-Rundweg:")
	var stats := StatBlock.new()
	stats.strength = 12
	stats.vitality = 7
	stats.luck = 3
	var restored := StatBlock.from_dict(stats.to_dict())
	_check(restored.strength == 12 and restored.vitality == 7 and restored.luck == 3,
		"alle Attribute überstehen den Rundweg")


func _test_skill_roundtrip() -> void:
	print("Skill-Rundweg:")
	var skill := Skill.new()
	skill.display_name = "Feuerball"
	skill.blocks = [
		BlockLibrary.get_block(&"src_spell"),
		BlockLibrary.get_block(&"elem_fire"),
	]
	var restored := Skill.from_dict(skill.to_dict())
	_check(restored.display_name == "Feuerball", "Name übersteht den Rundweg")
	_check(restored.blocks.size() == 2, "alle Bausteine übernommen")
	_check(restored.is_valid(), "wiederhergestellter Skill ist gültig")
	_check(restored.get_mp_cost() == skill.get_mp_cost(), "MP-Kosten identisch")
	# Bausteine sind dieselben kanonischen Objekte aus der Bibliothek, nicht Kopien.
	_check(restored.blocks[0] == BlockLibrary.get_block(&"src_spell"),
		"Bausteine sind die geteilten Bibliotheks-Objekte (keine Duplikate)")
	# Wasser und Erde (neue Klötze, Enum-Werte 7 und 8) überstehen den Rundweg.
	for element_id: StringName in [&"elem_water", &"elem_earth"]:
		var neu := Skill.new()
		neu.display_name = "Neu"
		neu.blocks = [BlockLibrary.get_block(&"src_spell"), BlockLibrary.get_block(element_id)]
		var zurueck := Skill.from_dict(neu.to_dict())
		_check(zurueck.is_valid() and zurueck.get_element() == BlockLibrary.get_block(element_id)
			and zurueck.get_mp_cost() == neu.get_mp_cost(),
			"Skill mit %s übersteht den Rundweg" % element_id)


func _test_item_instance_roundtrip() -> void:
	print("ItemInstance-Rundweg:")
	var item := LootGenerator.roll_item(3, _rng(42))
	while item.affixes.is_empty():
		item = LootGenerator.roll_item(3, _rng(randi()))
	var restored := ItemInstance.from_dict(item.to_dict())
	_check(restored != null, "Wiederherstellung liefert ein Item")
	_check(restored.base.id == item.base.id, "Basis-Item-ID übersteht den Rundweg")
	_check(restored.affixes.size() == item.affixes.size(), "Affix-Anzahl übersteht den Rundweg")
	_check(restored.get_display_name() == item.get_display_name(), "Anzeigename identisch")
	_check(restored.item_level == item.item_level, "Item-Level identisch")

	# Gegenstände mit den Affixen der neuen Elemente (Rider, Resistenz, Skill-Affix).
	var waffe := ItemLibrary.make_item(&"knueppel", 20)
	waffe.affixes = [ItemLibrary.get_affix(&"triefend"), ItemLibrary.get_affix(&"felsig")] as Array[Affix]
	var waffe_zurueck := ItemInstance.from_dict(waffe.to_dict())
	_check(waffe_zurueck.get_element_riders().has(Enums.Element.WATER)
		and waffe_zurueck.get_element_riders() == waffe.get_element_riders()
		and waffe_zurueck.get_element_riders().has(Enums.Element.EARTH),
		"Waffe mit Wasser- und Erd-Rider übersteht den Rundweg")
	var ruestung := ItemLibrary.make_item(&"ruestung_leicht", 20)
	ruestung.affixes = [ItemLibrary.get_affix(&"flutabwehr"), ItemLibrary.get_affix(&"steinabwehr"),
		ItemLibrary.get_affix(&"s_flut"), ItemLibrary.get_affix(&"s_gestein")] as Array[Affix]
	var ruestung_zurueck := ItemInstance.from_dict(ruestung.to_dict())
	_check(ruestung_zurueck.affixes.size() == 4
		and ruestung_zurueck.get_element_resist(Enums.Element.WATER) == ruestung.get_element_resist(Enums.Element.WATER)
		and ruestung_zurueck.get_element_resist(Enums.Element.WATER) > 0
		and ruestung_zurueck.get_element_resist(Enums.Element.EARTH) > 0
		and ruestung_zurueck.get_element_resist(Enums.Element.FIRE) == 0,
		"Rüstung mit Wasser-/Erd-Resistenz und den Skill-Affixen übersteht den Rundweg")

	# Spuren der Schmiede: Hebungen mit Ursprungs-Level und die Essenz des Boss-Affixes.
	_check(item.to_dict().size() == 5, "ohne Spuren der Schmiede bleibt das Format wie bisher (5 Felder)")
	var ring := ItemLibrary.make_item(&"ring", 34)
	ring.affixes = [ItemLibrary.get_affix(&"boss_kristall_splitter")] as Array[Affix]
	ring.affix_rolls = [1.4] as Array[float]
	ring.hebungen = 2
	ring.herkunft_level = 8
	ring.essenz = &"ahnin"
	var daten: Dictionary = JSON.parse_string(JSON.stringify(ring.to_dict()))
	var ring_zurueck := ItemInstance.from_dict(daten)
	_check(ring_zurueck.hebungen == 2 and ring_zurueck.ursprungs_level() == 8 and ring_zurueck.item_level == 34
		and ring_zurueck.essenz == &"ahnin" and ring_zurueck.to_dict() == ring.to_dict()
		and ring_zurueck.get_display_name() == ring.get_display_name(), "Hebungen, Ursprungs-Level und Essenz überstehen den JSON-Rundweg")
	for feld in ["hebungen", "herkunft", "essenz"]:
		daten.erase(feld)
	ring_zurueck = ItemInstance.from_dict(daten)
	_check(ring_zurueck.hebungen == 0 and ring_zurueck.ursprungs_level() == 34 and ring_zurueck.essenz == &"" and ring_zurueck.to_dict().size() == 5,
		"ein Teil aus einem älteren Stand: nie gehoben, Boss-Affix ohne Essenz bleibt")
	var krumm := []
	for unsinn in [null, true, "x", [], {}, -3, 1.0e300]:
		var teil := daten.duplicate(true)
		teil.merge({"hebungen": unsinn, "herkunft": unsinn, "essenz": unsinn}, true)
		var gelesen := ItemInstance.from_dict(teil)
		if gelesen == null or gelesen.hebungen < 0 or gelesen.essenz != &"" or gelesen.ursprungs_level() < 1 or gelesen.ursprungs_level() > 34:
			krumm.append(unsinn)
		teil["hebungen"] = 1
		if ItemInstance.from_dict(teil).ursprungs_level() > 34:
			krumm.append(unsinn)
	_check(krumm.is_empty(), "falsche Typen in den neuen Feldern: brauchbare Werte, kein Absturz %s" % [krumm])
	daten["essenz"] = "koenig"
	_check(ItemInstance.from_dict(daten).essenz == &"", "eine Essenz, die nicht zum Boss-Affix passt, zählt nicht")

	var broken := ItemInstance.from_dict({"base_id": "nicht_vorhanden"})
	_check(broken == null, "unbekannte Basis-ID liefert null statt Absturz")


## Nur Portal-Karten stehen im Spielstand; die Karte einer Haupt-Ebene folgt
## aus der Ebene. Geprüft über JSON, also mit den Typen der echten Datei.
func _test_portal_karte_roundtrip() -> void:
	print("Portal-Karte-Rundweg:")
	var alle_gleich := true
	var layout_gleich := true
	for i in 30:
		var karte := TestContent.portal_karte(6 + i, 7 + i, 1 + i % 2)
		var kopie := DungeonCard.from_dict(JSON.parse_string(JSON.stringify(karte.to_dict())))
		alle_gleich = alle_gleich and kopie.seed == karte.seed and kopie.tier == karte.tier \
			and kopie.biome == karte.biome and kopie.portal_ebenen == karte.portal_ebenen \
			and kopie.modifier_ids == karte.modifier_ids and kopie.card_affix_ids == karte.card_affix_ids \
			and kopie.card_rarity == karte.card_rarity and kopie.sonderregel == karte.sonderregel \
			and kopie.sonderregel_2 == karte.sonderregel_2 and kopie.sonder_element == karte.sonder_element \
			and kopie.display_name == karte.display_name and kopie.grundriss_version == karte.grundriss_version
		# Determinismus bleibt erhalten: gleicher Seed -> gleiches Layout.
		if i < 6:
			layout_gleich = layout_gleich and DungeonGenerator.generate(karte).cells == DungeonGenerator.generate(kopie).cells
	_check(alle_gleich, "30 Karten: alle Felder überstehen den Rundweg")
	_check(layout_gleich, "wiederhergestellte Karte generiert dasselbe Layout")
	var haupt := HauptDungeon.karte_fuer(20).to_dict()
	_check(not haupt.has("haupt_ebene") and not haupt.has("stufe_fest"),
		"die Bindung an eine Haupt-Ebene steht nie in den Daten einer Karte")
	var alt := DungeonCard.from_dict({"display_name": "Alter Wald", "tier": 4, "favorit": true, "notiz": "x",
		"fortschritt_ebene": 6, "name_key": "start", "biome": 99})
	_check(alt.tier == 4 and alt.display_name == "Alter Wald" and alt.biome == Enums.Biome.FOREST and alt.portal_ebenen == 0,
		"alte und fremde Felder werden übergangen")


func _test_combatant_roundtrip() -> void:
	print("Combatant-Rundweg (Held mit Ausrüstung + Skills):")
	var hero := TestContent.make_party()[0]
	hero.level = 7
	hero.xp = 15
	hero.stat_points = 3
	hero.spend_stat_point(&"vitality")
	hero.equip(_test_weapon())
	hero.hp = hero.max_hp - 10  # angeschlagen, wie mitten im Dungeon
	var hp_before := hero.hp
	var mp_before := hero.mp
	var max_hp_before := hero.max_hp

	var restored := Combatant.from_dict(hero.to_dict())
	_check(restored.display_name == hero.display_name, "Name übersteht den Rundweg")
	_check(restored.level == 7 and restored.xp == 15, "Level und XP übersteht den Rundweg")
	_check(restored.stats.vitality == hero.stats.vitality, "verteilte Statuspunkte übersteht den Rundweg")
	_check(restored.max_hp == max_hp_before, "Max-HP inkl. Ausrüstungsbonus korrekt neu berechnet")
	_check(restored.hp == hp_before, "aktuelle (angeschlagene) HP übersteht den Rundweg — kein Auto-Heal")
	_check(restored.mp == mp_before, "aktuelle MP übersteht den Rundweg")
	_check(restored.equipment.has(Enums.EquipSlot.WEAPON), "Ausrüstung übersteht den Rundweg")
	_check(restored.skills.size() == hero.skills.size(), "Skills übersteht den Rundweg")
	_check(restored.items.is_empty(), "leeres Inventar bleibt leer")
	for id in [&"heiltrank", &"manatrank", &"heiltrank", &"trockentuch"]:
		hero.item_einstecken(id)
	restored = Combatant.from_dict(hero.to_dict())
	_check(restored.items == [&"heiltrank", &"manatrank", &"heiltrank", &"trockentuch"],
		"Inventar übersteht den Rundweg, Platz für Platz %s" % [restored.items])
	_check(restored.sprite != null, "Sprite wird beim Laden neu zugewiesen")


func _test_gamestate_roundtrip() -> void:
	print("GameState-Gesamt-Rundweg:")
	var original: Node = load("res://autoload/game_state.gd").new()
	original.party = TestContent.make_party()
	original.party[0].equip(_test_weapon())
	var bench_hero := Combatant.from_dict({"name": "Edda", "level": 7})
	original.reserve.append(bench_hero)
	original.gold = 777
	var researched_list: Array[StringName] = [&"eff_stun", &"eff_shield"]
	original.researched = researched_list
	var inventory_list: Array[ItemInstance] = [LootGenerator.roll_item(2, _rng(3))]
	original.inventory = inventory_list
	original.consumables = {&"heiltrank": 5}
	original.party[1].item_einstecken(&"manatrank")
	original.party[1].item_einstecken(&"belebungselixier")
	bench_hero.item_einstecken(&"gegengift")
	original.materials = {&"heilkraut": 2}
	original.tiefste_ebene = 9
	original.echo = {2: 3, 3: 1}
	original.karten_alt = [{"display_name": "Alter Wald", "tier": 4}]
	original.karten_alt_archiv = [{"display_name": "Alte Höhle", "tier": 7}]
	var hunt_order := {"type": "hunt", "count": 10, "progress": 4,
		"reward": {"kind": "gold", "gold": 90}}
	original.merchant_orders = [hunt_order] as Array[Dictionary]
	original.language = "en"
	original.spielzeit_s = 3725.5
	original.start_run(6, 4711)
	original.ebene_wechseln(7)
	original.current_run["explored_by_floor"] = {7: {Vector2i(3, 3): true, Vector2i(3, 4): true}}
	original.current_run["defeated"] = [1001, 1002]
	original.current_run["events_used"] = [2, 1001]
	original.current_run["blessing"] = &"segen_kraft"
	original.current_run["player_pos"] = Vector2(123.0, 456.0)
	original.current_run["tresore"] = [0]
	original.current_run["hinweise"] = [0, 1]
	original.current_run["schluessel"] = [7]
	original.current_run["gegner_by_floor"] = {"7": [[2, 5, 6]]}
	# Zwei Angebote getauscht, dazu das verdeckte Teil gekauft.
	original.current_run["haendler_genutzt"] = {"7003": [0, 2]}
	var ware: Dictionary = DungeonEreignisse.waren(original.current_run["card"], 7, 3, 4711)[1]
	original.gold = 777 + int(ware["preis"])
	var gekauft := DungeonEreignisse.kaufen(ware, original.current_run["haendler_genutzt"]["7003"], original)

	# Über JSON, wie aus der Datei (Zahlen kommen als float an).
	var daten: Dictionary = JSON.parse_string(JSON.stringify(original.to_save_dict()))
	var restored: Node = load("res://autoload/game_state.gd").new()
	restored.apply_save_dict(daten)

	_check(restored.gold == 777, "Gold übersteht den Rundweg")
	_check(restored.researched.size() == 2 and &"eff_stun" in restored.researched,
		"erforschte Bausteine überstehen den Rundweg")
	_check(restored.party.size() == original.party.size(), "Party-Größe übersteht den Rundweg")
	_check(restored.party[0].equipment.has(Enums.EquipSlot.WEAPON),
		"Party-Ausrüstung übersteht den Rundweg")
	_check(restored.reserve.size() == 1 and restored.reserve[0].display_name == "Edda"
		and restored.reserve[0].level == 7, "Taverne-Bank übersteht den Rundweg")
	_check(gekauft and restored.inventory.size() == 2 and restored.inventory[1].gemacht
		and restored.inventory[1].to_dict() == original.inventory[1].to_dict(),
		"Inventar übersteht den Rundweg, samt dem beim fahrenden Händler gekauften Teil")
	_check(restored.consumable_count(&"heiltrank") == 5 and restored.consumables.size() == 1,
		"Tränke im Vorrat überstehen den Rundweg")
	_check(restored.party[1].items == [&"manatrank", &"belebungselixier"] and restored.party[0].items.is_empty()
		and restored.reserve[0].items == [&"gegengift"],
		"Inventare der Helden überstehen den Rundweg (Party und Bank), getrennt vom Vorrat")
	_check(restored.material_count(&"heilkraut") == 2, "Materialien überstehen den Rundweg")
	_check(restored.tiefste_ebene == 9 and restored.echo == {2: 3, 3: 1},
		"tiefste Ebene und Echo überstehen den Rundweg")
	_check(JSON.stringify(restored.to_save_dict()["karten_alt"]) == JSON.stringify(daten["karten_alt"])
		and JSON.stringify(restored.to_save_dict()["karten_alt_archiv"]) == JSON.stringify(daten["karten_alt_archiv"])
		and restored.karten_alt[0]["display_name"] == "Alter Wald", "Rohdaten alter Karten bleiben unverändert im Stand")
	for feld in ["cards", "card_archive", "card_capacity", "storage_expansions"]:
		_check(not daten.has(feld), "das alte Feld „%s“ wird nicht mehr geschrieben" % feld)

	_check(not restored.current_run.is_empty(), "laufender Dungeon-Run übersteht den Rundweg")
	var restored_card: DungeonCard = restored.current_run["card"]
	_check(not (daten["current_run"] as Dictionary).has("card") and restored_card.haupt_ebene == 7
		and int(restored.current_run["floor"]) == 7 and restored_card.seed == HauptDungeon.karte_fuer(7).seed,
		"gespeichert ist nur die Ebene, die Karte wird daraus neu gebaut")
	_check(int(restored.current_run["run_seed"]) == 4711 and int(restored.current_run["einstieg"]) == 6,
		"Lauf-Seed und Einstieg überstehen den Rundweg")
	var ware_danach: Dictionary = DungeonEreignisse.waren(restored_card, 7, 3, int(restored.current_run["run_seed"]))[1]
	_check((ware_danach["teil"] as ItemInstance).to_dict() == (ware["teil"] as ItemInstance).to_dict(),
		"fahrender Händler: nach dem Laden dasselbe verdeckte Teil")
	# Der Wächter steht hier außen: So fällt auch ein Abbruch mitten in der Prüfung auf.
	var waechter := FehlerWaechter.anmelden()
	_test_haendler_alter_lauf(daten)
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")
	var pos: Vector2 = restored.current_run["player_pos"]
	_check(pos.is_equal_approx(Vector2(123.0, 456.0)), "Spielerposition übersteht den Rundweg")
	_check(restored.current_run["defeated"] == [1001, 1002],
		"besiegte Gegner überstehen den Rundweg")
	var explored: Dictionary = restored.current_run["explored_by_floor"][7]
	_check(explored.size() == 2 and explored.has(Vector2i(3, 3)),
		"Fog of War übersteht den Rundweg (der ursprüngliche Bugfix)")
	_check(restored.current_run["events_used"] == [2, 1001],
		"verbrauchte Dungeon-Events überstehen den Rundweg")
	_check(restored.current_run.get("blessing", &"") == &"segen_kraft",
		"aktiver Schrein-Segen übersteht den Rundweg")
	_check(restored.current_run.get("tresore", []) == [0],
		"geöffnete Tresore überstehen den Rundweg (sonst erneut öffenbar)")
	_check(restored.current_run.get("hinweise", []) == [0, 1],
		"gezeigte Ebenen-Hinweise überstehen den Rundweg")
	_check(restored.current_run["schluessel"] == [7] and restored.current_run["gegner_by_floor"] == {"7": [[2, 5, 6]]}
		and restored.current_run["haendler_genutzt"] == {"7003": [0, 2, DungeonEreignisse.KAUF_VERDECKT]},
		"Schlüssel, Gegner-Bestand, Händler-Tausch und Händler-Kauf überstehen den Rundweg")
	# start_run füllt die freien Auftrags-Slots auf; der begonnene bleibt vorn.
	var auftraege_gleich: bool = restored.merchant_orders.size() == MerchantOrders.ORDER_SLOTS
	for i in mini(restored.merchant_orders.size(), original.merchant_orders.size()):
		auftraege_gleich = auftraege_gleich and MerchantOrders.describe(restored.merchant_orders[i]) \
			== MerchantOrders.describe(original.merchant_orders[i])
	_check(auftraege_gleich and int(restored.merchant_orders[0]["progress"]) == 4,
		"Händler-Aufträge samt Fortschritt überstehen den Rundweg")
	_check(restored.language == "en", "Sprach-Einstellung übersteht den Rundweg")
	_check(is_equal_approx(restored.spielzeit_s, 3725.5), "Spielzeit des Slots übersteht den Rundweg")
	restored.language = "de"  # globalen Loc-Zustand für weitere Tests zurücksetzen

	original.free()
	restored.free()


func _test_file_io() -> void:
	print("Datei-I/O (eigener Testpfad, NICHT der echte Spielstand):")
	SaveManager.delete_save(TEST_SAVE_PATH)
	_check(not SaveManager.has_save(TEST_SAVE_PATH), "kein Test-Save zu Beginn")

	var data := {"gold": 42, "nested": {"a": [1, 2, 3]}}
	_check(SaveManager.save(data, TEST_SAVE_PATH), "Speichern auf Testpfad klappt")
	_check(SaveManager.has_save(TEST_SAVE_PATH), "Datei existiert danach")

	var loaded := SaveManager.load_data(TEST_SAVE_PATH)
	_check(int(loaded.get("gold", 0)) == 42, "geladene Daten stimmen")
	var nested_array: Array = loaded.get("nested", {}).get("a", [])
	_check(nested_array.size() == 3 and nested_array[0] == 1
		and nested_array[1] == 2 and nested_array[2] == 3, "verschachtelte Daten stimmen")

	SaveManager.delete_save(TEST_SAVE_PATH)
	_check(not SaveManager.has_save(TEST_SAVE_PATH), "Löschen entfernt die Testdatei")
	_check(SaveManager.load_data(TEST_SAVE_PATH).is_empty(),
		"Laden ohne Datei liefert leeres Dictionary statt Absturz")

	# Spielstand-Slots: Slot 1 = klassischer Pfad (Altbestand kompatibel).
	print("Spielstand-Slots:")
	_check(SaveManager.path_for_slot(1) == SaveManager.SAVE_PATH,
		"Slot 1 nutzt den klassischen Pfad (alte Spielstände laufen weiter)")
	_check(SaveManager.path_for_slot(2) != SaveManager.path_for_slot(3),
		"jeder Slot hat eine eigene Datei")
	var previous_slot := SaveManager.active_slot
	SaveManager.active_slot = 3
	_check(SaveManager.active_path() == SaveManager.path_for_slot(3),
		"active_path folgt dem aktiven Slot")
	SaveManager.active_slot = previous_slot
	var info: Dictionary = SaveManager.slot_info(SaveManager.SLOT_COUNT)
	_check(info.is_empty() or info.has("heroes") or info.has("defekt"),
		"slot_info liefert leer (kein Save), eine vollständige Kurzinfo oder „unlesbar“")


## Schreibt beliebigen Text (z. B. kaputtes JSON) auf einen Testpfad.
func _schreibe_roh(pfad: String, text: String) -> void:
	var file := FileAccess.open(pfad, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _test_atomar_und_sicherung() -> void:
	print("Atomares Speichern und Sicherung (.tmp/.bak, eigener Testpfad):")
	var pfad := TEST_SAVE_PATH
	SaveManager.delete_save(pfad)
	var stand1 := {"gold": 1, "saved_at": "2026-10-31 12:00:00", "playtime_s": 60.0, "party": []}
	var stand2 := {"gold": 2, "saved_at": "2026-10-31 12:05:00", "playtime_s": 360.0, "party": []}
	_check(SaveManager.save(stand1, pfad), "erster Stand gespeichert")
	_check(not FileAccess.file_exists(pfad + ".tmp"), "keine .tmp-Datei bleibt liegen")
	_check(not FileAccess.file_exists(pfad + ".bak"), "erster Stand: noch keine Sicherung")
	_check(SaveManager.save(stand2, pfad), "zweiter Stand gespeichert (Umbenennen über vorhandene Datei)")
	_check(int(SaveManager.load_data(pfad).get("gold", 0)) == 2, "Hauptdatei enthält den neuen Stand")
	var bak := SaveManager.lesen(pfad + ".bak")
	_check(int(bak["daten"].get("gold", 0)) == 1, ".bak enthält den vorherigen Stand")

	# Hauptdatei kaputt (z. B. Absturz mitten im Schreiben alter Versionen).
	_schreibe_roh(pfad, "{\"gold\": 2, \"par")
	var ergebnis := SaveManager.lesen(pfad)
	_check(ergebnis["zustand"] == SaveManager.SICHERUNG, "unlesbare Datei » Sicherung wird geladen")
	_check(int(ergebnis["daten"].get("gold", 0)) == 1, "geladen wird der Stand aus der .bak")
	_check(ergebnis["sicherung_von"] == "2026-10-31 12:00:00", "Zeitpunkt der Sicherung wird gemeldet")
	var info := SaveManager.info_aus_pfad(pfad)
	_check(bool(info.get("sicherung", false)) and is_equal_approx(float(info.get("playtime_s", 0.0)), 60.0),
		"Slot-Übersicht zeigt den Stand aus der Sicherung samt Spielzeit")

	# Speichern über eine unlesbare Datei: sie wird aufgehoben, die Sicherung bleibt.
	_check(SaveManager.save(stand2, pfad), "Speichern über eine unlesbare Datei klappt")
	_check(FileAccess.file_exists(pfad + ".defekt"), "die unlesbare Datei liegt als .defekt daneben")
	_check(int(SaveManager.lesen(pfad + ".bak")["daten"].get("gold", 0)) == 1,
		"die lesbare Sicherung wird dabei nicht durch die kaputte Datei ersetzt")

	# Absturz zwischen den Umbenennungen: Hauptdatei fehlt, .bak ist da.
	DirAccess.remove_absolute(pfad)
	ergebnis = SaveManager.lesen(pfad)
	_check(ergebnis["zustand"] == SaveManager.SICHERUNG and int(ergebnis["daten"].get("gold", 0)) == 1,
		"fehlende Hauptdatei mit Sicherung » Sicherung wird geladen")
	_schreibe_roh(pfad + ".tmp", JSON.stringify({"gold": 3, "saved_at": "2026-10-31 12:10:00"}))
	ergebnis = SaveManager.lesen(pfad)
	_check(int(ergebnis["daten"].get("gold", 0)) == 3,
		"fehlende Hauptdatei mit vollständiger .tmp » der neuere .tmp-Stand wird geladen")
	DirAccess.remove_absolute(pfad + ".tmp")

	# Unlesbar ohne Sicherung: DEFEKT, nie „leer“.
	SaveManager.delete_save(pfad)
	_check(not FileAccess.file_exists(pfad + ".bak") and not FileAccess.file_exists(pfad + ".defekt"),
		"Löschen entfernt auch Sicherung und .defekt")
	_schreibe_roh(pfad, "")
	_check(SaveManager.lesen(pfad)["zustand"] == SaveManager.DEFEKT, "leere Datei ohne Sicherung gilt als defekt")
	_check(bool(SaveManager.info_aus_pfad(pfad).get("defekt", false)),
		"Slot-Übersicht meldet den Slot als unlesbar statt leer")
	_check(SaveManager.load_data(pfad).is_empty(), "load_data liefert dann nichts")

	# Spielzeit pro Slot über die echte Datei bis in die Slot-Übersicht.
	SaveManager.delete_save(pfad)
	var gs: Node = load("res://autoload/game_state.gd").new()
	gs.spielzeit_s = 3725.5
	_check(SaveManager.save(gs.to_save_dict(), pfad), "GameState-Stand gespeichert")
	_check(is_equal_approx(float(SaveManager.info_aus_pfad(pfad).get("playtime_s", 0.0)), 3725.5),
		"slot_info liefert die gespeicherte Spielzeit")
	gs.free()
	SaveManager.delete_save(pfad)


func _test_gamestate_datei() -> void:
	print("GameState: Laden aus Sicherung, gesperrter Slot (eigener Testpfad):")
	var pfad := TEST_SAVE_PATH
	SaveManager.delete_save(pfad)
	var quelle: Node = load("res://autoload/game_state.gd").new()
	quelle.gold = 4321
	_check(quelle.save_game(pfad), "Stand gespeichert")
	quelle.gold = 99
	_check(quelle.save_game(pfad), "zweiter Stand gespeichert (alter wird Sicherung)")
	quelle.free()
	_schreibe_roh(pfad, "kaputt")

	var gs: Node = load("res://autoload/game_state.gd").new()
	_check(gs.load_game(pfad) and gs.gold == 4321, "unlesbare Datei » Stand aus der Sicherung geladen")
	_check(not gs.slot_gesperrt, "mit Sicherung bleibt Speichern erlaubt")
	_check(gs.lade_hinweis_text().contains("Sicherung von"), "Hinweis nennt die geladene Sicherung")
	gs.free()

	SaveManager.delete_save(pfad)
	_schreibe_roh(pfad, "kaputt")
	gs = load("res://autoload/game_state.gd").new()
	_check(not gs.load_game(pfad) and gs.slot_gesperrt, "unlesbar ohne Sicherung » Slot gesperrt")
	_check(not gs.lade_hinweis_text().is_empty(), "Hinweis meldet die unlesbare Datei")
	_check(not gs.save_game(pfad), "gesperrter Slot wird nicht überschrieben")
	var file := FileAccess.open(pfad, FileAccess.READ)
	_check(file != null and file.get_as_text() == "kaputt", "die unlesbare Datei ist unverändert")
	if file != null:
		file.close()
	gs.free()
	SaveManager.delete_save(pfad)


## Wird die Hauptdatei NACH dem letzten Lesen/Speichern von außen kaputt
## (ohne lesen() dazwischen), darf sie nicht als .bak über der Sicherung landen.
func _test_aenderung_von_aussen() -> void:
	print("Hauptdatei von außen beschädigt (Sicherung bleibt erhalten):")
	var pfad := TEST_SAVE_PATH
	SaveManager.delete_save(pfad)
	_check(SaveManager.save({"gold": 1, "party": []}, pfad), "erster Stand gespeichert")
	_check(SaveManager.save({"gold": 2, "party": []}, pfad), "zweiter Stand gespeichert")
	_schreibe_roh(pfad, "{\"gold\": 2, \"pa")  # kein lesen() dazwischen
	_check(SaveManager.save({"gold": 3, "party": []}, pfad), "dritter Stand gespeichert")
	_check(int(SaveManager.load_data(pfad).get("gold", 0)) == 3, "Hauptdatei enthält den neuen Stand")
	_check(int(SaveManager.lesen(pfad + ".bak")["daten"].get("gold", 0)) == 1,
		"die Sicherung ist weiter der letzte lesbare Stand (nicht die kaputte Datei)")
	_check(FileAccess.file_exists(pfad + ".defekt"), "die kaputte Datei liegt als .defekt daneben")
	SaveManager.delete_save(pfad)


## Ein unlesbarer Slot ohne Sicherung wird nicht betreten und nicht
## überschrieben. Nur Wegwerf-Slots 96/97 (nie die echten Slots 1–5).
func _test_defekter_slot_wechsel() -> void:
	print("Slot-Wechsel auf einen unlesbaren Slot (Wegwerf-Slots):")
	var vorher := SaveManager.active_slot
	var ziel := SaveManager.path_for_slot(96)
	SaveManager.delete_save(ziel)
	SaveManager.delete_save(SaveManager.path_for_slot(97))
	SaveManager.active_slot = 97
	_schreibe_roh(ziel, "kaputt")
	var gs: Node = load("res://autoload/game_state.gd").new()
	gs.gold = 777
	_check(not gs.switch_to_slot(96), "Wechsel auf den unlesbaren Slot wird abgelehnt")
	_check(SaveManager.active_slot == 97 and gs.gold == 777, "aktiver Slot und Stand bleiben unverändert")
	var file := FileAccess.open(ziel, FileAccess.READ)
	_check(file != null and file.get_as_text() == "kaputt", "die unlesbare Datei bleibt unangetastet")
	if file != null:
		file.close()
	gs.free()
	SaveManager.delete_save(ziel)
	SaveManager.delete_save(SaveManager.path_for_slot(97))
	SaveManager.active_slot = vorher


## Text einer Datei ("" wenn sie fehlt) — für „unverändert auf der Platte“.
func _lies_roh(pfad: String) -> String:
	var file := FileAccess.open(pfad, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


## Ein Stand mit allen Feldern, die das Spiel schreibt (Helden, Bank, Inventar,
## laufender und letzter Lauf) — über JSON, also mit den Typen, die beim
## Laden wirklich ankommen.
func _voller_stand() -> Dictionary:
	var gs: Node = load("res://autoload/game_state.gd").new()
	gs.party = TestContent.make_party()
	gs.party[0].equip(_test_weapon())
	gs.reserve.append(Combatant.from_dict({"name": "Edda", "level": 7}))
	var inventory_list: Array[ItemInstance] = [LootGenerator.roll_item(3, _rng(42))]
	while inventory_list[0].affixes.is_empty():
		inventory_list[0] = LootGenerator.roll_item(3, _rng(randi()))
	gs.inventory = inventory_list
	gs.gold = 4321
	gs.start_run()
	gs.clear_run(gs.AUSGANG_NIEDERLAGE)
	gs.start_run()
	var daten: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	gs.free()
	return daten


## Ein Stand aus einer neueren Spielversion wird nicht geladen und nicht
## überschrieben. Eigener Testpfad und Wegwerf-Slots 97/98.
func _test_neuere_version() -> void:
	print("Speicherversion: Stand aus einer neueren Version bleibt unangetastet:")
	var waechter := FehlerWaechter.anmelden()
	var pfad := TEST_SAVE_PATH
	SaveManager.delete_save(pfad)
	var neu := _voller_stand()
	_check(int(neu.get("version", 0)) == SaveManager.VERSION,
		"to_save_dict schreibt die aktuelle Speicherversion")
	_check(not SaveManager.ist_zu_neu(neu) and not SaveManager.ist_zu_neu({"gold": 1}),
		"aktuelle Version und ein Stand ohne Versionsfeld gelten nicht als neuer")
	neu["version"] = 99
	# Eine neuere Version darf Felder umgebaut haben: es zählt die Version.
	neu["party"] = {"umgebaut": true}
	var text := JSON.stringify(neu)
	_schreibe_roh(pfad, text)
	_check(SaveManager.lesen(pfad)["zustand"] == SaveManager.ZU_NEU, "lesen() meldet „zu neu“")
	var info := SaveManager.info_aus_pfad(pfad)
	_check(bool(info.get("defekt", false)) and bool(info.get("zu_neu", false)),
		"Slot-Übersicht: nicht ladbar, als neuere Version gekennzeichnet")

	var gs: Node = load("res://autoload/game_state.gd").new()
	gs.gold = 12
	_check(not gs.load_game(pfad) and gs.slot_gesperrt, "Version 99 » nicht geladen, Slot gesperrt")
	_check(gs.gold == 12 and gs.party.is_empty(), "nichts aus dem Stand übernommen")
	_check(gs.lade_hinweis_text().contains("neueren Spielversion"), "eigener Hinweistext (Deutsch)")
	var sprache := Loc.language
	Loc.language = "en"
	_check(gs.lade_hinweis_text().contains("newer game version"), "eigener Hinweistext (Englisch)")
	Loc.language = sprache
	_check(not gs.save_game(pfad), "Speichern in den gesperrten Slot wird abgelehnt")
	_check(_lies_roh(pfad) == text, "die Datei ist unverändert auf der Platte")
	# Eine ältere Sicherung daneben ändert nichts: geladen wird sie nicht.
	_schreibe_roh(pfad + ".bak", JSON.stringify({"gold": 7, "party": []}))
	_check(not gs.load_game(pfad) and gs.slot_gesperrt and gs.gold == 12,
		"auch mit älterer Sicherung daneben: gesperrt statt Rückfall auf die Sicherung")
	gs.free()

	# Ausdrückliches Überschreiben („Hierher speichern“): der neuere Stand
	# wird aufgehoben und ersetzt nicht die Sicherung.
	_check(SaveManager.save({"gold": 5, "party": []}, pfad), "ausdrückliches Überschreiben klappt")
	_check(_lies_roh(pfad + ".defekt") == text, "der neuere Stand liegt danach als .defekt daneben")
	_check(int(SaveManager.lesen(pfad + ".bak")["daten"].get("gold", 0)) == 7,
		"die Sicherung bleibt dabei erhalten")
	SaveManager.delete_save(pfad)

	var vorher := SaveManager.active_slot
	var ziel := SaveManager.path_for_slot(98)
	SaveManager.delete_save(ziel)
	SaveManager.delete_save(SaveManager.path_for_slot(97))
	SaveManager.active_slot = 97
	_schreibe_roh(ziel, text)
	gs = load("res://autoload/game_state.gd").new()
	gs.gold = 777
	_check(not gs.switch_to_slot(98), "Wechsel auf den Slot mit neuerem Stand wird abgelehnt")
	_check(SaveManager.active_slot == 97 and gs.gold == 777 and _lies_roh(ziel) == text,
		"aktiver Slot, Stand und Datei bleiben unverändert")
	gs.free()
	SaveManager.delete_save(ziel)
	SaveManager.delete_save(SaveManager.path_for_slot(97))
	SaveManager.active_slot = vorher
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Falsch geformte Hauptfelder: erst die Sicherung, sonst sperren und melden —
## nie abstürzen, nie halb laden, nie überschreiben.
func _test_formpruefung() -> void:
	print("Formprüfung vor dem Laden (nur Typen der Hauptfelder):")
	var waechter := FehlerWaechter.anmelden()
	var voll := _voller_stand()
	_check(SaveManager.form_fehler(voll).is_empty(), "ein vom Spiel geschriebener Stand besteht die Prüfung")
	var ohne_vorgabe: Array = []
	for feld in voll:
		if not SaveManager.FELD_FORM.has(feld):
			ohne_vorgabe.append(feld)
	_check(voll.has("current_run") and voll.has("letzter_lauf") and ohne_vorgabe.is_empty(),
		"jedes Feld aus to_save_dict hat eine Formvorgabe %s" % str(ohne_vorgabe))
	_check(SaveManager.form_fehler({}).is_empty() and SaveManager.form_fehler({"gold": 5}).is_empty(),
		"fehlende Felder sind erlaubt (alte Stände)")
	var erweitert := voll.duplicate(true)
	erweitert["zukunftsfeld"] = [1, "a", {}]
	erweitert["party"][0]["traenke"] = {"heiltrank": 2}
	_check(SaveManager.form_fehler(erweitert).is_empty(),
		"unbekannte zusätzliche Felder (auch je Held) werden geduldet")

	var faelle := [
		["party kein Array", "party", "kaputt"],
		["chronik kein Dictionary", "chronik", [1, 2]],
		["Eintrag in party kein Dictionary", "party", [voll["party"][0], 5]],
		["Eintrag in inventory kein Dictionary", "inventory", ["x"]],
		["gold keine Zahl", "gold", {}],
		["Wert in consumables keine Zahl", "consumables", {"heiltrank": []}],
		["Eintrag in researched kein Text", "researched", [7]],
		["Wert in element_wissen keine Liste", "element_wissen", {"wolf": 3}],
		["current_run kein Dictionary", "current_run", 3],
		["version keine Zahl", "version", "eins"],
		["tiefste_ebene keine Zahl", "tiefste_ebene", "neun"],
		["echo kein Dictionary", "echo", [1, 2]],
		["grosse_bosse kein Dictionary", "grosse_bosse", ["ahnin"]],
		["Eintrag in boss_wahlen kein Dictionary", "boss_wahlen", ["rune"]],
		["Eintrag in karten_alt kein Dictionary", "karten_alt", [3]],
	]
	for fall in faelle:
		var kaputt := voll.duplicate(true)
		kaputt[fall[1]] = fall[2]
		_check(SaveManager.form_fehler(kaputt).begins_with(fall[1]), "%s » Prüfung nennt das Feld" % fall[0])

	var pfad := TEST_SAVE_PATH
	for fall in faelle.slice(0, 3):
		var kaputt := voll.duplicate(true)
		kaputt[fall[1]] = fall[2]
		var text := JSON.stringify(kaputt)
		# Ohne Sicherung: gesperrt, nichts übernommen, Datei bleibt.
		SaveManager.delete_save(pfad)
		_schreibe_roh(pfad, text)
		_check(SaveManager.lesen(pfad)["zustand"] == SaveManager.DEFEKT
			and bool(SaveManager.info_aus_pfad(pfad).get("defekt", false)),
			"%s: gilt als nicht ladbar, die Slot-Übersicht zeigt es" % fall[0])
		var gs: Node = load("res://autoload/game_state.gd").new()
		gs.gold = 12
		_check(not gs.load_game(pfad) and gs.slot_gesperrt, "%s: nicht geladen, Slot gesperrt" % fall[0])
		_check(gs.gold == 12 and gs.party.is_empty() and gs.inventory.is_empty(),
			"%s: nichts halb übernommen" % fall[0])
		_check(gs.lade_hinweis_text().contains(fall[1]), "%s: Hinweis nennt das Feld" % fall[0])
		_check(not gs.save_game(pfad) and _lies_roh(pfad) == text,
			"%s: Datei bleibt unverändert auf der Platte" % fall[0])
		gs.free()
		# Mit Sicherung: die Sicherung wird geladen, die falsch geformte Datei
		# verdrängt sie beim nächsten Speichern nicht.
		SaveManager.delete_save(pfad)
		var gut := voll.duplicate(true)
		_check(SaveManager.save(gut, pfad) and SaveManager.save(gut, pfad), "zwei gute Stände (Datei und Sicherung)")
		_schreibe_roh(pfad, text)
		gs = load("res://autoload/game_state.gd").new()
		_check(gs.load_game(pfad) and gs.gold == 4321 and not gs.slot_gesperrt,
			"%s: Stand aus der Sicherung geladen" % fall[0])
		_check(gs.lade_hinweis_text().contains("Sicherung von"), "%s: Hinweis nennt die Sicherung" % fall[0])
		_check(gs.save_game(pfad) and _lies_roh(pfad + ".defekt") == text,
			"%s: beim Speichern wandert die falsch geformte Datei nach .defekt" % fall[0])
		_check(int(SaveManager.lesen(pfad + ".bak")["daten"].get("gold", 0)) == 4321,
			"%s: die gute Sicherung bleibt" % fall[0])
		gs.language = "de"
		gs.free()
	SaveManager.delete_save(pfad)
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler bei falsch geformten Ständen")


## Inhalt des Spielstands ohne Zeiten, mit sortierten Schlüsseln (inhalt_hash
## hängt an ihrer Reihenfolge, und die ändert sich über die Datei).
func _inhalt_text(gs: Node) -> String:
	var daten: Dictionary = gs.to_save_dict()
	daten.erase("saved_at")
	daten.erase("playtime_s")
	return JSON.stringify(JSON.parse_string(JSON.stringify(daten)), "", true)


## Stände aus der Zeit vor Versionsprüfung und neueren Feldern laden weiter;
## ihre Karten werden einmal umgewandelt (Einzelheiten: migration_selftest).
func _test_alter_stand() -> void:
	print("Alter Stand ohne Versionsfeld, mit Karten:")
	var waechter := FehlerWaechter.anmelden()
	var pfad := TEST_SAVE_PATH
	SaveManager.delete_save(pfad)
	var karte := {"display_name": "Alter Wald", "seed": 5, "tier": 4, "biome": 0, "card_rarity": 2,
		"times_completed": 2, "fortschritt_ebene": 3}
	var alt := {"gold": 300, "party": [{"name": "Alt", "level": 3}],
		"inventory": [_test_weapon().to_dict()], "consumables": {"heiltrank": 2}, "cards": [karte]}
	_schreibe_roh(pfad, JSON.stringify(alt))
	var gs: Node = load("res://autoload/game_state.gd").new()
	_check(gs.load_game(pfad) and not gs.slot_gesperrt, "lädt und bleibt speicherbar")
	_check(gs.party.size() == 1 and gs.party[0].display_name == "Alt" and gs.party[0].level == 3
		and gs.inventory.size() == 1 and gs.consumable_count(&"heiltrank") == 2, "Inhalt übernommen, Fehlendes mit Standardwerten")
	_check(gs.party[0].items.is_empty() and gs.consumables.size() == 1,
		"Stand ohne Helden-Inventar: Tränke bleiben im Vorrat, das Inventar ist leer")
	# Seltene Karte Stufe 4 (+1), Ebene 3 gesichert (+1): Stufe 6.
	var gold := 300 + StandMigration.karte_in_gold(karte)
	_check(gs.gold == gold and gold > 300 and gs.medals == 1 and gs.tiefste_ebene == HauptDungeon.ebene_fuer_stufe(6)
		and gs.karten_alt.size() == 1, "die Karte ist umgewandelt: Gold %d, 1 Medaille, Einstieg bis Ebene %d"
		% [gs.gold, gs.tiefste_ebene + 1])
	_check(gs.lade_hinweis_text().contains("Haupt-Dungeon") and gs.lade_hinweis_text().contains("1 Karte"),
		"der Lade-Hinweis nennt die Umwandlung („%s“)" % gs.lade_hinweis_text())
	_check(gs.save_game(pfad) and int(SaveManager.load_data(pfad).get("version", 0)) == SaveManager.VERSION,
		"beim nächsten Speichern trägt der Stand die aktuelle Version")
	# Ein Stand der Version 3 wandelt sich nicht noch einmal.
	var stand := _inhalt_text(gs)
	for runde in 2:
		gs.free()
		gs = load("res://autoload/game_state.gd").new()
		_check(gs.load_game(pfad) and gs.gold == gold and gs.medals == 1 and _inhalt_text(gs) == stand
			and gs.lade_hinweis_text().is_empty() and gs.save_game(pfad), "Laden %d danach: derselbe Stand, keine Meldung" % (runde + 1))
	gs.language = "de"
	gs.free()
	SaveManager.delete_save(pfad)
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Helden-Inventar in der Datei: mehr als 10 Einträge und unbekannte IDs
## gehen nicht verloren, sie liegen nach dem Laden im Vorrat.
func _test_inventar_ueberschuss() -> void:
	print("Helden-Inventar: Überschuss und unbekannte IDs landen im Vorrat:")
	var waechter := FehlerWaechter.anmelden()
	var liste: Array = []
	for i in 12:
		liste.append("heiltrank")
	liste.insert(3, "trank_aus_der_zukunft")
	liste.insert(5, "heilkraut")  # Material: kein Verbrauchsgut
	var stand := {"gold": 1, "consumables": {"heiltrank": 1, "manatrank": 2},
		"party": [{"name": "Voll", "level": 2, "items": liste}],
		"reserve": [{"name": "Bank", "level": 2, "items": ["gegengift", "nochwas_fremdes"]}]}
	var gs: Node = load("res://autoload/game_state.gd").new()
	gs.apply_save_dict(stand)
	var held: Combatant = gs.party[0]
	_check(held.items.size() == Combatant.ITEM_PLAETZE and held.item_anzahl(&"heiltrank") == 10,
		"der Held trägt genau 10 bekannte Tränke %s" % [held.items])
	_check(gs.consumable_count(&"heiltrank") == 3 and gs.consumable_count(&"manatrank") == 2,
		"der Überschuss (2) liegt beim Vorrat (1) dabei: %d" % gs.consumable_count(&"heiltrank"))
	_check(gs.consumable_count(&"trank_aus_der_zukunft") == 1 and gs.consumable_count(&"heilkraut") == 1
		and gs.consumable_count(&"nochwas_fremdes") == 1,
		"unbekannte IDs bleiben als Rohdaten im Vorrat erhalten")
	_check(gs.reserve[0].items == [&"gegengift"], "Bank-Held: Bekanntes bleibt im Inventar")
	var neu: Dictionary = gs.to_save_dict()
	_check(int(neu["consumables"].get("trank_aus_der_zukunft", 0)) == 1
		and (neu["party"][0]["items"] as Array).size() == 10,
		"beim Speichern steht alles wieder in der Datei")
	_check(SaveManager.form_fehler(neu).is_empty(), "die Formprüfung nimmt das Feld an")
	gs.language = "de"
	gs.free()
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Gegenstand mit dieser Basis-ID in einer gespeicherten Liste (leer = fehlt).
func _roh_item(liste: Array, base_id: String) -> Dictionary:
	for eintrag in liste:
		if eintrag is Dictionary and String(eintrag.get("base_id", "")) == base_id:
			return eintrag
	return {}


## Gegenstände und Affixe, die diese Spielversion nicht kennt, überleben
## Laden + Speichern (Inventar, Warteliste, angelegte Ausrüstung).
func _test_unbekannte_gegenstaende() -> void:
	print("Unbekannte Gegenstände und Affixe bleiben im Spielstand:")
	var waechter := FehlerWaechter.anmelden()
	var pfad := TEST_SAVE_PATH
	SaveManager.delete_save(pfad)
	var stand := _voller_stand()
	var fremd: Dictionary = JSON.parse_string(JSON.stringify({"base_id": "zukunft_klinge",
		"affix_ids": ["zukunft_affix"], "affix_rolls": [1.3], "rarity": 2, "item_level": 5,
		"zukunftsfeld": {"a": 1}}))
	var fremd_liste := fremd.duplicate(true)
	fremd_liste["base_id"] = "zukunft_ring"
	var fremd_helm := fremd.duplicate(true)
	fremd_helm["base_id"] = "zukunft_helm"
	# Bekanntes Teil mit einem unbekannten Affix an erster Stelle.
	var bekannt: Dictionary = stand["inventory"][0]
	bekannt["affix_ids"].insert(0, "zukunft_affix")
	bekannt["affix_rolls"].insert(0, 1.25)
	var bekannt_vorher := JSON.stringify(bekannt)
	stand["inventory"].append(fremd)
	stand["beute_warteliste"] = [fremd_liste]
	stand["party"][0]["equipment"].append({"slot": int(Enums.EquipSlot.HELMET), "item": fremd_helm})
	_schreibe_roh(pfad, JSON.stringify(stand))

	var gs: Node = load("res://autoload/game_state.gd").new()
	_check(gs.load_game(pfad) and not gs.slot_gesperrt, "Stand lädt und bleibt speicherbar")
	_check(gs.inventory.size() == 1 and gs.beute_warteliste.is_empty()
		and not gs.party[0].equipment.has(Enums.EquipSlot.HELMET), "im Spiel liegen nur die bekannten Teile")
	_check(gs.unbekannte_items.size() == 3, "drei unbekannte Teile werden mitgeführt")
	var hinweis: String = gs.lade_hinweis_text()
	_check(hinweis.contains("Unbekannte Gegenstände: 3") and hinweis.contains("Unbekannte Affixe: 1"),
		"der Lade-Hinweis nennt die Anzahl (%s)" % hinweis)
	_check(gs.save_game(pfad), "Speichern klappt")
	var datei := SaveManager.load_data(pfad)
	var lager: Array = datei.get("inventory", [])
	_check(JSON.stringify(_roh_item(lager, "zukunft_klinge")) == JSON.stringify(fremd)
		and JSON.stringify(_roh_item(lager, "zukunft_ring")) == JSON.stringify(fremd_liste)
		and JSON.stringify(_roh_item(lager, "zukunft_helm")) == JSON.stringify(fremd_helm),
		"alle drei stehen unverändert wieder in der Datei (samt eigenen Zusatzfeldern)")
	_check(JSON.stringify(_roh_item(lager, String(bekannt["base_id"]))) == bekannt_vorher,
		"das bekannte Teil behält sein unbekanntes Affix an alter Stelle")
	gs.free()

	gs = load("res://autoload/game_state.gd").new()
	_check(gs.load_game(pfad) and gs.unbekannte_items.size() == 3 and gs.inventory.size() == 1,
		"zweites Laden: nichts verdoppelt, nichts verloren")
	gs.reset_to_new_game()
	_check(gs.unbekannte_items.is_empty(), "ein neues Spiel übernimmt sie nicht")
	gs.language = "de"
	gs.free()
	SaveManager.delete_save(pfad)

	# Würfelt die Schmiede die Affixe neu, gelten nur die neuen.
	var item := ItemInstance.from_dict(bekannt)
	_check(JSON.stringify(JSON.parse_string(JSON.stringify(item.to_dict()))) == bekannt_vorher,
		"ItemInstance-Rundweg erhält das unbekannte Affix")
	item.affixes.clear()
	item.affix_rolls.clear()
	_check(item.to_dict()["affix_ids"].is_empty(), "nach dem Neuwürfeln kehrt das unbekannte Affix nicht zurück")
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Bricht die Übernahme mittendrin ab (verschachtelte Daten in einer Form,
## die die Typprüfung der Hauptfelder nicht sieht), ist der Zustand nur halb
## geladen: Er darf die Datei nicht ersetzen.
func _test_abgebrochene_uebernahme() -> void:
	print("Abgebrochene Übernahme sperrt den Slot:")
	var waechter := FehlerWaechter.anmelden()
	var pfad := TEST_SAVE_PATH
	SaveManager.delete_save(pfad)
	var text := JSON.stringify(_voller_stand())
	_schreibe_roh(pfad, text)
	# Ein Skriptfehler beendet in GDScript nur die laufende Funktion. Hier
	# ohne echten Fehler nachgestellt: eine Übernahme, die nach dem Leeren
	# der Party aufhört.
	var skript := GDScript.new()
	skript.source_code = "extends \"res://autoload/game_state.gd\"\n\n" \
		+ "func apply_save_dict(_data: Dictionary) -> void:\n\tgold = 1\n\tparty.clear()\n"
	_check(skript.reload() == OK, "Test-Ableitung von GameState lädt")
	var gs: Node = skript.new()
	_check(not gs.load_game(pfad) and gs.slot_gesperrt, "abgebrochen » nicht als geladen gemeldet, Slot gesperrt")
	_check(gs.gold == 150, "der halb geladene Zustand ist verworfen (frischer Start)")
	_check(not gs.lade_hinweis_text().is_empty(), "Hinweis meldet es")
	_check(not gs.save_game(pfad) and _lies_roh(pfad) == text, "die Datei bleibt unverändert auf der Platte")
	gs.free()
	SaveManager.delete_save(pfad)
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Echte alte Stände gegenprüfen: Kopien als user://altstand_<name>.json
## ablegen. Sie werden nur gelesen; ohne solche Dateien prüft der Test nichts.
func _test_altstaende() -> void:
	var dateien: Array = []
	for datei in DirAccess.get_files_at("user://"):
		if datei.begins_with("altstand_") and datei.ends_with(".json"):
			dateien.append(datei)
	if dateien.is_empty():
		return
	print("Kopien echter Stände (user://altstand_*.json, nur lesen):")
	var waechter := FehlerWaechter.anmelden()
	for datei in dateien:
		var ergebnis := SaveManager.lesen("user://" + datei)
		_check(ergebnis["zustand"] == SaveManager.LESBAR,
			"%s besteht die Formprüfung %s" % [datei, ergebnis.get("grund", "")])
		var gs: Node = load("res://autoload/game_state.gd").new()
		_check(gs.load_game("user://" + datei) and not gs.slot_gesperrt,
			"%s lädt (%d Helden, %d Gegenstände, Hinweis: „%s“)" % [datei, gs.party.size() + gs.reserve.size(),
			gs.inventory.size(), gs.lade_hinweis_text()])
		gs.language = "de"
		gs.free()
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Spieltest 11, Fund 6: Spielstart, Laden und Slot-Wechsel ohne Änderung
## schreiben den Slot nicht neu. Nur Wegwerf-Slots 96/97.
func _test_autosave_nur_bei_aenderung() -> void:
	print("Autosave schreibt nur bei Änderungen (Wegwerf-Slots):")
	var vorher := SaveManager.active_slot
	var pfad := SaveManager.path_for_slot(97)
	SaveManager.delete_save(pfad)
	SaveManager.delete_save(SaveManager.path_for_slot(96))
	SaveManager.active_slot = 97
	var quelle: Node = load("res://autoload/game_state.gd").new()
	quelle.party = TestContent.make_party()
	quelle.party[0].equip(_test_weapon())
	var inventory_list: Array[ItemInstance] = [LootGenerator.roll_item(4, _rng(9))]
	quelle.inventory = inventory_list
	quelle.gold = 555
	_check(quelle.save_game(), "Ausgangsstand gespeichert")
	quelle.free()
	# Zeitstempel künstlich alt, damit jedes Neuschreiben auffällt.
	var daten := SaveManager.load_data(pfad)
	daten["saved_at"] = "2000-01-01T00:00:00"
	_schreibe_roh(pfad, JSON.stringify(daten))

	var gs: Node = load("res://autoload/game_state.gd").new()
	_check(gs.load_game(), "Stand geladen")
	gs.spielzeit_s += 30.0
	_check(not gs.autosave(), "Autosave nach dem Laden ohne Änderung schreibt nichts")
	_check(gs.switch_to_slot(96), "Wechsel auf einen leeren Slot")
	_check(String(SaveManager.load_data(pfad).get("saved_at", "")) == "2000-01-01T00:00:00",
		"Slot-Wechsel ohne Änderung lässt den alten Slot unberührt")
	_check(gs.switch_to_slot(97) and gs.gold == 555, "zurück auf den Stand")
	_check(not gs.autosave(), "Laden per Slot-Wechsel schreibt nichts")
	gs.gold += 1
	_check(gs.autosave(), "nach einer Änderung schreibt der Autosave")
	_check(int(SaveManager.load_data(pfad).get("gold", 0)) == 556
		and String(SaveManager.load_data(pfad).get("saved_at", "")) != "2000-01-01T00:00:00",
		"geänderter Stand mit neuem Zeitstempel in der Datei")
	_check(not gs.autosave(), "danach ist wieder nichts zu schreiben")
	gs.free()
	SaveManager.delete_save(pfad)
	SaveManager.delete_save(SaveManager.path_for_slot(96))
	SaveManager.active_slot = vorher


## Fortschritt im Haupt-Dungeon: Rundweg und unsinnige Werte. Die Formprüfung
## sieht nur die Typen der Hauptfelder, nicht den Inhalt von "echo".
func _test_fortschritt_rundweg() -> void:
	print("Tiefste Ebene und Echo im Spielstand:")
	var waechter := FehlerWaechter.anmelden()
	var gs = load("res://autoload/game_state.gd").new()
	gs.tiefste_ebene = 300
	gs.echo = {1: 4, 100: 20}
	var daten: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	var neu = load("res://autoload/game_state.gd").new()
	neu.apply_save_dict(daten)
	_check(typeof(neu.tiefste_ebene) == TYPE_INT and neu.tiefste_ebene == 300 and neu.echo == {1: 4, 100: 20}
		and neu.echo_siege(100) == 20 and neu.echo_siege(2) == 0 and neu.einstiegs_ebenen().size() == 101,
		"Werte und Typen überstehen den JSON-Rundweg")
	var stand: int = gs.inhalt_hash(neu.to_save_dict())
	neu.apply_save_dict(JSON.parse_string(JSON.stringify(neu.to_save_dict())))
	_check(gs.inhalt_hash(neu.to_save_dict()) == stand, "ein zweiter Rundweg ändert nichts")
	for fall in [[7.0, 6], [-9.0, 0], [2.0, 0], [null, 0]]:
		daten["tiefste_ebene"] = fall[0]
		neu.apply_save_dict(daten)
		_check(neu.tiefste_ebene == fall[1], "tiefste Ebene %s im Stand liest %d (Abschnittsanfang)" % [str(fall[0]), fall[1]])
	daten["echo"] = {"2": 3.0, "x": 1.0, "0": 5.0, "3": -1.0, "4": "viel", "5": [1], "-6": 2.0}
	neu.apply_save_dict(daten)
	_check(neu.echo == {2: 3}, "Echo: nur Einträge mit Boss-Nummer und Siegen zählen %s" % [neu.echo])
	for feld in ["tiefste_ebene", "echo", "karten_alt", "karten_alt_archiv"]:
		daten.erase(feld)
	neu.apply_save_dict(daten)
	_check(neu.tiefste_ebene == 0 and neu.echo.is_empty() and neu.karten_alt.is_empty() and neu.karten_alt_archiv.is_empty(),
		"ohne die Felder: Startwerte")
	neu.tiefste_ebene = 9
	neu.echo = {1: 1}
	neu.karten_alt = [{}]
	neu.reset_to_new_game()
	_check(neu.tiefste_ebene == 0 and neu.echo.is_empty() and neu.karten_alt.is_empty(), "ein neues Spiel beginnt ohne")
	gs.free()
	neu.free()
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Am Rastlager gespeichert: Der Boss ist gebucht und zählt beim Laden und beim
## Abstieg nicht noch einmal.
func _test_rastlager_im_spielstand() -> void:
	print("Rastlager im Spielstand:")
	var gs = load("res://autoload/game_state.gd").new()
	gs.party = TestContent.make_party()
	gs.tiefste_ebene = 3
	gs.start_run(3, 5)
	gs.ebene_wechseln(4)
	gs.ebene_wechseln(5)
	gs.serien_boss_merken(gs.party)
	gs.current_run["boss_defeated"] = true
	gs.boss_besiegt(5)
	var daten: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	# Felder aus der Zeit der Karten dürfen im Lauf nichts mehr bewirken.
	daten["current_run"]["reward"] = {"tier": 9}
	daten["current_run"]["reward_added"] = false
	daten["current_run"]["card"] = {"tier": 99, "biome": 3}
	var neu = load("res://autoload/game_state.gd").new()
	neu.apply_save_dict(daten)
	_check(neu.current_run["boss_defeated"] == true and neu.current_run["boss_zaehlt"] == true
		and neu.current_run["neuer_rekord"] == true, "Boss besiegt, zählt für die Serie, neuer Rekord: alles gemerkt")
	_check(neu.tiefste_ebene == 6 and neu.echo == {2: 1} and neu.chronik_wert("bosse") == 1, "der Boss ist genau einmal gebucht")
	_check(not neu.current_run.has("reward") and (neu.current_run["card"] as DungeonCard).tier == HauptDungeon.stufe(5),
		"alte Karten-Felder im Lauf werden übergangen")
	neu.ebene_wechseln(6)
	_check(neu.tiefste_ebene == 6 and neu.echo == {2: 1} and neu.serie() == 1 and not neu.current_run["boss_defeated"]
		and not neu.current_run.has("neuer_rekord") and int(neu.current_run["floor"]) == 6,
		"„Weiter hinab“ nach dem Laden: Serie 1, sonst nichts doppelt")
	gs.free()
	neu.free()


## Offene Wahl nach einem ersten Sieg: optionales Feld „boss_wahlen“ ohne neue
## Dateiversion. Speichern und Laden ändert kein Angebot und gibt nichts zweimal.
func _test_boss_wahl_im_spielstand() -> void:
	print("Wahl beim ersten Sieg im Spielstand:")
	var waechter := FehlerWaechter.anmelden()
	var gs = load("res://autoload/game_state.gd").new()
	gs.party = TestContent.make_party()
	# Ein Stand von vorher: Bosse längst besiegt, das Feld fehlt.
	gs.tiefste_ebene = 15
	gs.echo = {1: 2, 5: 1}
	gs.start_run(15, 3)
	var alt: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	alt.erase("boss_wahlen")
	_check(int(alt["version"]) == 3 and SaveManager.form_fehler(alt).is_empty(), "Version 3 bleibt, ein Stand ohne das Feld besteht die Formprüfung")
	gs.apply_save_dict(alt)
	_check(gs.boss_wahlen.is_empty(), "alter Stand: nichts für längst besiegte Bosse")
	for ziel in [2, 5, 14]:
		gs.boss_besiegt(ziel)
	_check(gs.boss_wahlen.is_empty(), "auch nicht, wenn sie noch einmal fallen")
	# Sieg, dann über die Datei: dieselben Angebote, mehrmals hintereinander.
	gs.start_run(15, 3)
	gs.ebene_wechseln(16)
	gs.ebene_wechseln(17)
	gs.current_run["boss_defeated"] = true
	gs.boss_besiegt(17)
	var angebote := JSON.stringify(gs.to_save_dict()["boss_wahlen"])
	var pfad := "user://selftest_boss_wahl.json"
	SaveManager.delete_save(pfad)
	var geladen = load("res://autoload/game_state.gd").new()
	var gleich: bool = gs.save_game(pfad)
	for i in 3:
		gleich = gleich and geladen.load_game(pfad) and JSON.stringify(geladen.to_save_dict()["boss_wahlen"]) == angebote and geladen.save_game(pfad)
	_check(gleich and geladen.boss_wahlen.size() == 1 and angebote.contains("rune_selten"), "dreimal geladen: dieselben drei Angebote")
	geladen.boss_besiegt(17)
	_check(geladen.boss_wahlen.size() == 1, "derselbe Boss gibt nach dem Laden keine zweite Wahl")
	var teil: Dictionary = (geladen.boss_wahlen[0]["teil"] as ItemInstance).to_dict()
	_check(geladen.boss_wahl_nehmen(0, BossWahl.TEIL) and (geladen.inventory.back() as ItemInstance).to_dict() == teil, "genommen: genau das gezeigte Teil")
	geladen.save_game(pfad)
	var danach = load("res://autoload/game_state.gd").new()
	_check(danach.load_game(pfad) and danach.boss_wahlen.is_empty() and not danach.boss_wahl_nehmen(0, BossWahl.RUNE)
		and danach.inventory.size() == geladen.inventory.size(), "danach geladen: keine offene Wahl mehr, das Teil liegt in den Taschen")
	SaveManager.delete_save(pfad)
	gs.free()
	geladen.free()
	danach.free()
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Erste Siege über die großen Bosse mit Namen: optionales Feld „grosse_bosse“
## ohne neue Dateiversion, einmal gezählt auch über Speichern und Laden hinweg.
func _test_grosse_bosse_im_spielstand() -> void:
	print("Große Bosse im Spielstand:")
	var waechter := FehlerWaechter.anmelden()
	var gs = load("res://autoload/game_state.gd").new()
	gs.party = TestContent.make_party()
	# Ein Stand der Version 3 von vorher: tiefer Einstieg und Echo, das Feld fehlt.
	gs.tiefste_ebene = 72
	gs.echo = {1: 4, 5: 3, 10: 2}
	var alt: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	_check(int(alt["version"]) == 3 and (alt["grosse_bosse"] as Dictionary).is_empty(), "Version 3 bleibt, das Feld beginnt leer")
	alt.erase("grosse_bosse")
	_check(SaveManager.form_fehler(alt).is_empty(), "ein Stand ohne das Feld besteht die Formprüfung")
	var neu = load("res://autoload/game_state.gd").new()
	neu.apply_save_dict(alt)
	_check(neu.grosse_bosse.is_empty() and neu.tiefste_ebene == 72 and neu.echo == {1: 4, 5: 3, 10: 2},
		"alter Stand: keiner der zehn gilt als besiegt, Einstieg und Echo bleiben")
	_check(not neu.ebenen_karte_bauen(14).legendary and not neu.ebenen_karte_bauen(29).legendary
		and neu.ebenen_karte_bauen(2).times_completed == 4, "vorhandenes Echo ruht bei den Bossen mit Namen, sonst wirkt es")
	# Sieg über den ersten, gespeichert zwischen Kampf und Rastlager.
	neu.start_run(12, 5)
	neu.ebene_wechseln(13)
	neu.ebene_wechseln(14)
	neu.current_run["boss_defeated"] = true
	var erstsieg: Dictionary = neu.boss_besiegt(14)["erstsieg"]
	_check(erstsieg.get("id", &"") == &"ahnin" and neu.ebenen_karte_bauen(14).legendary
		and neu.ebenen_karte_bauen(14).times_completed == neu.echo_siege(5), "erster Sieg gebucht, danach wirkt das gespeicherte Echo")
	var geladen = load("res://autoload/game_state.gd").new()
	geladen.apply_save_dict(JSON.parse_string(JSON.stringify(neu.to_save_dict())))
	var sieg: Dictionary = geladen.grosse_bosse.get(&"ahnin", {})
	_check(geladen.grosse_bosse == neu.grosse_bosse and geladen.grosse_bosse.size() == 1 and typeof(sieg.get("zeit")) == TYPE_INT
		and typeof(sieg.get("level")) == TYPE_INT and geladen.gold == neu.gold,
		"Zeit, Party-Level und Gold überstehen den JSON-Rundweg %s" % [geladen.grosse_bosse])
	_check(geladen.current_run["boss_defeated"] == true and (geladen.current_run["card"] as DungeonCard).legendary,
		"der Lauf steht am Rastlager, die Ebene trägt das Echo")
	var gold: int = geladen.gold
	_check(geladen.boss_besiegt(14)["erstsieg"].is_empty() and geladen.gold == gold and geladen.grosse_bosse == neu.grosse_bosse,
		"nach dem Laden zählt derselbe Boss nicht noch einmal als erster Sieg")
	# Unsinn im Feld: Unbekanntes und Unvollständiges fällt weg.
	alt["grosse_bosse"] = {"ahnin": {"zeit": 1700000000.0, "level": 9.0}, "koenig": {"zeit": 0.0, "level": 5.0},
		"schmied": {"zeit": 1700000000.0}, "wurm": {"zeit": "gestern", "level": 5.0}, "glocke": 3.0, "drache": {"zeit": 5.0, "level": 5.0}}
	geladen.apply_save_dict(alt)
	_check(geladen.grosse_bosse == {&"ahnin": {"zeit": 1700000000, "level": 9}}, "nur brauchbare Einträge zählen %s" % [geladen.grosse_bosse])
	alt["grosse_bosse"] = [1]
	geladen.apply_save_dict(alt)
	_check(geladen.grosse_bosse.is_empty(), "falsche Form im Feld: leer, kein Absturz")
	# Boss-Essenzen: aus Sieg und Echo gerechnet (auch für Stände ohne das Feld),
	# gespeichert wird nur der Verbrauch.
	alt["grosse_bosse"] = {"ahnin": {"zeit": 1700000000.0, "level": 9.0}}
	alt["echo"] = {"5": 7.0}
	alt.erase("essenzen_verbraucht")
	_check(SaveManager.form_fehler(alt).is_empty(), "ein Stand ohne das Essenz-Feld besteht die Formprüfung")
	geladen.apply_save_dict(alt)
	_check(geladen.essenzen_verdient(&"ahnin") == 4 and geladen.essenzen_frei(&"ahnin") == 4, "alter Stand mit Sieg und Echo 7: vier Essenzen nachträglich")
	geladen.essenz_verbrauchen(&"ahnin")
	var nochmal = load("res://autoload/game_state.gd").new()
	nochmal.apply_save_dict(JSON.parse_string(JSON.stringify(geladen.to_save_dict())))
	_check(nochmal.essenzen_verbraucht == {&"ahnin": 1} and nochmal.essenzen_frei(&"ahnin") == 3, "der Verbrauch übersteht den Rundweg, keine kommt zurück")
	alt["essenzen_verbraucht"] = {"ahnin": 99.0, "drache": 1.0, "koenig": "zwei", "wurm": -2.0}
	nochmal.apply_save_dict(alt)
	_check(nochmal.essenzen_frei(&"ahnin") == 0 and nochmal.essenzen_verbraucht == {&"ahnin": GrosseBosse.essenzen_max()},
		"Unsinn im Feld fällt weg oder wird begrenzt %s" % [nochmal.essenzen_verbraucht])
	nochmal.free()
	neu.essenzen_verbraucht = {&"ahnin": 1}
	neu.reset_to_new_game()
	_check(neu.grosse_bosse.is_empty() and neu.essenzen_verbraucht.is_empty(), "ein neues Spiel beginnt ohne besiegte große Bosse und verbrauchte Essenzen")
	gs.free()
	neu.free()
	geladen.free()
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Ein Haupt-Lauf, der sich nicht herstellen lässt: verworfen mit Vermerk, der
## Rest des Stands lädt. (Portal und Stapel: portal_selftest.)
func _test_unbrauchbarer_lauf() -> void:
	print("Unbrauchbarer Lauf im Spielstand:")
	var waechter := FehlerWaechter.anmelden()
	var voll := _voller_stand()
	voll["party"][0]["hp"] = 1
	for fall in [["alte Ebenen-Version", "ebenen_version", 2.0], ["ohne Ebenen-Version", "ebenen_version", null],
			["Ebene negativ", "floor", -3.0], ["Ebene kein Zahlwert", "floor", "zwei"], ["Ebene fehlt", "floor", null]]:
		var daten := voll.duplicate(true)
		daten["current_run"][fall[1]] = fall[2]
		if fall[2] == null:
			daten["current_run"].erase(fall[1])
		var gs = load("res://autoload/game_state.gd").new()
		gs.apply_save_dict(daten)
		_check(gs.current_run.is_empty() and gs.lade_hinweis.has("lauf_verworfen") and gs.gold == 4321
			and gs.party[0].hp == gs.party[0].max_hp and not gs.letzter_lauf.is_empty(),
			"%s: Lauf beendet, Party geheilt, der Rest geladen" % fall[0])
		gs.free()
	var ohne := voll.duplicate(true)
	ohne["current_run"] = {}
	var gs_ohne = load("res://autoload/game_state.gd").new()
	gs_ohne.apply_save_dict(ohne)
	_check(gs_ohne.current_run.is_empty() and gs_ohne.lade_hinweis_text().is_empty() and gs_ohne.party[0].hp == 1,
		"leerer Lauf: kein Lauf, keine Meldung, keine Heilung")
	gs_ohne.free()
	_check(waechter.fehler_melden() == 0, "kein Skriptfehler dabei")


## Serie des Laufs und das Merkfeld „Boss zählt“ überstehen Speichern/Laden;
## alte Stände und unsinnige Werte lesen 0.
func _test_serie_im_spielstand() -> void:
	print("Serie im Spielstand:")
	var gs = load("res://autoload/game_state.gd").new()
	gs.start_run()
	_check(gs._run_to_dict(gs.current_run).get("serie") == 0, "neuer Lauf speichert Serie 0")
	gs.current_run["serie"] = 3
	gs.current_run["boss_defeated"] = true
	gs.current_run["boss_zaehlt"] = false
	var daten: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	var neu = load("res://autoload/game_state.gd").new()
	neu.apply_save_dict(daten)
	_check(typeof(neu.current_run.get("serie")) == TYPE_INT and neu.serie() == 3
		and neu.current_run.get("boss_zaehlt") == false and neu.serie_nach_abstieg() == 3,
		"Serie 3 und „Boss zählt nicht“ überstehen den JSON-Rundweg")
	daten["current_run"]["boss_zaehlt"] = true
	neu.apply_save_dict(daten)
	_check(neu.serie_nach_abstieg() == 4, "„Boss zählt“ übersteht den Rundweg ebenfalls")
	# Stand aus der Zeit vor der Serie: Feld fehlt.
	daten["current_run"].erase("serie")
	daten["current_run"].erase("boss_zaehlt")
	neu.apply_save_dict(daten)
	_check(neu.serie() == 0 and not neu.current_run.has("boss_zaehlt") and neu.serie_nach_abstieg() == 1,
		"Lauf ohne Feld „serie“ liest 0; am Rastlager zählt der Boss")
	for unsinn in [-4, "viele", null, [1], 2.9]:
		daten["current_run"]["serie"] = unsinn
		neu.apply_save_dict(daten)
		var erwartet := 2 if unsinn is float else 0
		_check(typeof(neu.current_run.get("serie")) == TYPE_INT and neu.serie() == erwartet,
			"Serie „%s“ im Spielstand liest %d" % [str(unsinn), erwartet])
	# Der Stand vor dem Kampf (Fenster-X im laufenden Kampf) trägt die Serie.
	gs.stand_vor_kampf_merken()
	_check(int(gs.stand_vor_kampf["current_run"].get("serie", -1)) == 3, "Stand vor dem Kampf enthält die Serie")
	gs.free()
	neu.free()


## Verlassen ist verlassen: Ein Lauf existiert nur im Dungeon. Wird das Spiel
## dort beendet (Fenster-X, Absturz), bleibt er gespeichert und ist nach dem
## Laden wieder aktiv — auch bei alten Ständen, deren Lauf per Esc in der
## Stadt pausiert war. Die Weiche (main_menu.gd, im stadt_selftest geprüft)
## führt mit aktivem Lauf zurück in den Dungeon.
func _test_lauf_laedt_in_den_dungeon() -> void:
	print("Laufender Dungeon beim Laden:")
	var gs = load("res://autoload/game_state.gd").new()
	gs.reset_to_new_game()
	gs.recruit("Probe", HeroLibrary.STARTER_LOADOUTS.keys()[0])
	_check(not gs.eigener_lauf_aktiv(), "ohne Lauf: kein eigener Lauf aktiv")
	gs.tiefste_ebene = 3
	gs.start_run(3)
	gs.ebene_wechseln(4)
	gs.current_run["player_pos"] = Vector2(321, 123)
	var held: Combatant = gs.party[0]
	held.hp = 1
	var neu = load("res://autoload/game_state.gd").new()
	neu.apply_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
	_check(neu.eigener_lauf_aktiv() and int(neu.current_run["floor"]) == 4
		and neu.current_run["player_pos"] == Vector2(321, 123) and neu.party[0].hp == 1,
		"im Dungeon beendet: Lauf, Ebene, Position und Wunden sind nach dem Laden da")
	var gs_skript: GDScript = load("res://autoload/game_state.gd")
	_check(gs_skript.beenden_modus("res://scenes/dungeon/dungeon_scene.tscn", false) == gs_skript.Beenden["AKTUELL"],
		"Fenster-X im Dungeon speichert den aktuellen Stand samt Lauf")
	# Als Co-op-Gast in der Welt des Hosts: Gespeichert wird der eigene,
	# beiseitegelegte Lauf.
	gs.koop_lauf_beginnen(gs.lauf_dict_neu(9, 5))
	_check(not gs.eigener_lauf_aktiv(), "Co-op-Gast: der Lauf des Hosts ist kein eigener")
	neu.apply_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
	_check(neu.eigener_lauf_aktiv() and int(neu.current_run["floor"]) == 4, "gespeichert wird der eigene Lauf des Gasts")
	gs.koop_lauf_beenden()
	_check(gs.eigener_lauf_aktiv() and int(gs.current_run["floor"]) == 4, "nach der Sitzung ist der eigene Lauf wieder da")
	# Verlassen beendet den Lauf: danach lädt der Stand in die Stadt.
	gs.clear_run(gs.AUSGANG_ABBRUCH)
	neu.apply_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
	_check(not neu.eigener_lauf_aktiv() and neu.party[0].hp == neu.party[0].max_hp
		and String(neu.letzter_lauf.get("ausgang", "")) == "abbruch",
		"nach dem Verlassen: kein Lauf im Stand, Party geheilt")
	gs.free()
	neu.free()


## Fenster-X auf dem Ergebnisbildschirm: Abschluss läuft, kein Rücksprung.
func _test_fenster_x_nach_kampf() -> void:
	print("Fenster-X nach entschiedenem Kampf:")
	var gs = load("res://autoload/game_state.gd").new()
	gs.slot_gesperrt = true  # nie wirklich schreiben
	var aufgerufen := [0]
	gs.stand_vor_kampf = {"gold": 1}
	gs.kampf_abschluss = func() -> void: aufgerufen[0] += 1
	gs.vor_kampf_beenden()
	_check(aufgerufen[0] == 1 and not gs.kampf_abschluss.is_valid(),
		"entschiedener Kampf: Abschluss (Belohnung bzw. Lauf beenden) läuft genau einmal")
	gs.vor_kampf_beenden()
	_check(aufgerufen[0] == 1, "danach gilt wieder der normale Weg (kein zweiter Abschluss)")
	# Niederlage steht, Fenster zu: der Lauf endet als Niederlage und bleibt als letzter Lauf stehen.
	gs.start_run()
	gs.ebene_wechseln(2)
	gs.kampf_abschluss = gs.clear_run.bind(gs.AUSGANG_NIEDERLAGE)
	gs.vor_kampf_beenden()
	_check(gs.current_run.is_empty() and String(gs.letzter_lauf.get("ausgang", "")) == "niederlage"
		and int(gs.letzter_lauf.get("ebene", 0)) == 3, "Fenster-X nach der Niederlage: letzter Lauf gemerkt (Ebene 3)")
	gs.free()


func _test_beenden_modus() -> void:
	print("Fenster-X: was beim Schließen gespeichert wird:")
	var gs_skript: GDScript = load("res://autoload/game_state.gd")
	var modus: Dictionary = gs_skript.Beenden
	_check(gs_skript.beenden_modus("res://scenes/main.tscn", false) == modus["AKTUELL"],
		"Hub: aktueller Stand")
	_check(gs_skript.beenden_modus("res://scenes/dungeon/dungeon_scene.tscn", false) == modus["AKTUELL"],
		"Dungeon: aktueller Stand")
	_check(gs_skript.beenden_modus("res://scenes/battle/battle_scene.tscn", false) == modus["VOR_KAMPF"],
		"Kampf: Stand vor dem Kampf")
	_check(gs_skript.beenden_modus("res://scripts/dev/dungeon_shot.tscn", false) == modus["NICHTS"],
		"Dev-Szene: nichts")
	_check(gs_skript.beenden_modus("res://scenes/main.tscn", true) == modus["NICHTS"],
		"Co-op-Gast: nichts")
	_check(gs_skript.beenden_modus("", false) == modus["NICHTS"], "ohne Szene (Selbsttest): nichts")

	# Stand vor dem Kampf ist eine tiefe Kopie (Run-Listen werden geteilt).
	var gs: Node = load("res://autoload/game_state.gd").new()
	gs.start_run()
	gs.stand_vor_kampf_merken()
	gs.current_run["defeated"].append(4711)
	_check(not gs.stand_vor_kampf["current_run"]["defeated"].has(4711),
		"Sieg im Kampf ändert den gemerkten Stand davor nicht")
	gs.free()


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _test_weapon() -> ItemInstance:
	var item := ItemInstance.new()
	item.base = ItemLibrary.bases_for_tier(1)[0]
	item.item_level = 1
	return item


## Laufender Lauf aus einem Stand ohne brauchbaren Lauf-Seed oder ohne Händler-Feld:
## lädt ohne Fehler, der Händler hat Ware, und ab dem nächsten Speichern steht sie fest.
func _test_haendler_alter_lauf(daten: Dictionary) -> void:
	var krumm := []
	for wert: Variant in ["fehlt", null, 0, "x", -7, 4711.0]:
		var stand: Dictionary = daten.duplicate(true)
		var lauf: Dictionary = stand["current_run"]
		lauf.erase("haendler_genutzt")
		if wert is String and wert == "fehlt":
			lauf.erase("run_seed")
		else:
			lauf["run_seed"] = wert
		var gs: Node = load("res://autoload/game_state.gd").new()
		gs.apply_save_dict(stand)
		var ok: bool = not gs.current_run.is_empty() and int(gs.current_run.get("run_seed", 0)) > 0
		if ok:
			var teil := _verdecktes(gs)
			var noch_einmal: Node = load("res://autoload/game_state.gd").new()
			noch_einmal.apply_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
			ok = (teil["affix_ids"] as Array).size() > 0 and _verdecktes(noch_einmal) == teil
			noch_einmal.free()
		if not ok:
			krumm.append(wert)
		gs.free()
	_check(krumm.is_empty(),
		"laufender Lauf aus einem alten Stand (Lauf-Seed fehlt oder Unsinn): lädt, danach steht das verdeckte Teil fest %s" % [krumm])


## Das verdeckte Teil des Händlers 3 auf der Ebene des laufenden Laufs.
func _verdecktes(gs: Node) -> Dictionary:
	var lauf: Dictionary = gs.current_run
	return (DungeonEreignisse.waren(lauf["card"], int(lauf["floor"]), 3, int(lauf["run_seed"]))[1]["teil"] as ItemInstance).to_dict()
