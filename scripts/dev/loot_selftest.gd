extends SceneTree
## Headless-Selbsttest für Loot-Generierung und Ausrüstungs-Wirkung:
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/loot_selftest.gd

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_item_generation()
	_test_tier_gating()
	_test_equipment_effects()
	_test_battle_loot()
	_test_element_affixes()
	_test_skill_affixes()
	_test_affix_rolls_and_rarities()
	_test_boss_beute()
	_test_funde_deckel()
	_test_boss_mindestbeute()
	_test_boss_gold()
	_test_boss_lohn()
	_test_wandel_teil()
	_test_boss_wahl()
	_test_lexikon_funde()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Loot-Tests bestanden")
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


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _test_item_generation() -> void:
	print("Item-Generierung:")
	var a := LootGenerator.roll_item(3, _rng(42))
	var b := LootGenerator.roll_item(3, _rng(42))
	_check(a.get_display_name() == b.get_display_name() and a.rarity == b.rarity,
		"gleicher RNG-Seed » gleiches Item")

	var counts_ok := true
	var name_ok := true
	var rarities := {}
	for i in 300:
		var item := LootGenerator.roll_item(3, _rng(i))
		rarities[item.rarity] = true
		if item.affixes.size() != LootGenerator.AFFIX_COUNT[item.rarity]:
			counts_ok = false
		if item.base.display_name.to_lower() not in item.get_display_name().to_lower():
			name_ok = false
	_check(counts_ok, "Affix-Anzahl passt immer zur Rarity (0/1/2/3/4)")
	_check(name_ok, "Basisname steckt immer im Item-Namen")
	_check(rarities.size() >= 4, "über 300 Rolls kommen ≥4 Raritäten vor (%d)" % rarities.size())


func _test_tier_gating() -> void:
	print("Tier-Begrenzung:")
	var ok := true
	for i in 200:
		var item := LootGenerator.roll_item(1, _rng(i))
		if item.base.min_tier > 1:
			ok = false
		for affix in item.affixes:
			if affix.tier > 1:
				ok = false
	_check(ok, "Tier-1-Drops enthalten keine höherstufigen Basen/Affixe")
	_check(ItemLibrary.bases_for_tier(4).size() > ItemLibrary.bases_for_tier(1).size(),
		"höhere Stufen schalten mehr Basis-Items frei")


func _test_equipment_effects() -> void:
	print("Ausrüstung wirkt im Kampf:")
	var stats := StatBlock.new()
	stats.strength = 5
	stats.vitality = 5
	var hero := Combatant.create("Held", stats, true)

	var sword := ItemInstance.new()
	sword.base = ItemLibrary.bases_for_tier(1)[0]  # Schwert, +8 Schaden
	var vit_affix: Affix = null
	for affix in ItemLibrary.affixes_for_tier(1, false):
		if affix.id == &"vitalitaet":
			vit_affix = affix
	sword.affixes = [vit_affix]

	var hp_before := hero.max_hp
	var replaced := hero.equip(sword)
	_check(replaced.is_empty(), "Slot war leer » nichts ersetzt")
	_check(hero.weapon_damage() == 8, "Waffenschaden +8 vom Schwert")
	_check(hero.max_hp == hp_before + 3 * Combatant.HP_PER_VIT,
		"'der Vitalität' erhöht Max-HP (+3 VIT)")

	# Basisangriff nutzt Waffe: 5 Basis + 5 STR + 8 Waffe = 18
	var battle := Battle.new()
	battle.crit_enabled = false
	battle.rng.seed = 1
	var dummy := Combatant.create("Ziel", StatBlock.new(), false)
	battle.start([hero], [dummy])
	var target_hp := dummy.hp
	battle.basic_attack(hero, dummy)
	_check(target_hp - dummy.hp == 18, "Basisangriff: 5 + 5 STR + 8 Waffe = 18")

	# Ringe: zweiter Ring wandert in Slot 2.
	var ring_base: ItemBase = null
	for base in ItemLibrary.bases_for_tier(1):
		if base.slot == Enums.EquipSlot.RING_1:
			ring_base = base
	var ring1 := ItemInstance.new()
	ring1.base = ring_base
	var ring2 := ItemInstance.new()
	ring2.base = ring_base
	hero.equip(ring1)
	var replaced_ring := hero.equip(ring2)
	_check(replaced_ring.is_empty() and hero.equipment.has(Enums.EquipSlot.RING_2),
		"zweiter Ring belegt Ring-Slot 2 statt zu ersetzen")

	var removed := hero.unequip(Enums.EquipSlot.WEAPON)
	_check(removed == sword and hero.weapon_damage() == 0, "Ablegen entfernt Waffenbonus")


func _test_battle_loot() -> void:
	print("Kampf-Beute:")
	var stats := StatBlock.new()
	var normal := Combatant.create("Gegner", stats, false)
	var elite := Combatant.create("Elite", stats, false)
	elite.loot_mult = 1.5

	var loot := LootGenerator.roll_battle_loot([normal, elite], 2, false, _rng(1))
	_check(loot["gold"] > 0, "Kills geben Gold")

	var boss_loot := LootGenerator.roll_battle_loot([normal], 2, true, _rng(1))
	_check(boss_loot["items"].size() >= LootGenerator.BOSS_ITEM_COUNT,
		"Boss droppt garantiert %d+ Items" % LootGenerator.BOSS_ITEM_COUNT)
	_check(boss_loot["materials"].size() >= 2, "Boss droppt garantiert Materialien")

	var material_found := false
	var potion_free := true
	for i in 40:
		var roll := LootGenerator.roll_battle_loot([normal, elite], 1, false, _rng(i))
		if not roll["materials"].is_empty():
			material_found = true
		if roll.has("consumables"):
			potion_free = false
	_check(material_found, "Materialien droppen aus normalen Kämpfen")
	_check(potion_free, "Tränke droppen NICHT mehr von Gegnern")

	# Serie (Bonus für „Weiter hinab“): Faktor auf Gold, Item- und
	# Material-Chance. Mit 1.0 bleibt die Würfelfolge dieselbe.
	var ohne := LootGenerator.roll_battle_loot([normal, elite], 12, false, _rng(77))
	var eins := LootGenerator.roll_battle_loot([normal, elite], 12, false, _rng(77), 0, false, 1.0)
	_check(ohne["gold"] == eins["gold"] and ohne["items"].size() == eins["items"].size()
		and ohne["materials"] == eins["materials"], "Serie 1.0: dieselbe Beute wie ohne (gleicher Seed)")
	# Gold eines Gegners: derselbe erste Zufallswert, Beutefaktor × 1,5. Aus
	# einem eigenen Generator hergeleitet — mit Serie fallen danach mehr Würfe.
	var gold_rng := _rng(5)
	var gold_erwartet := roundi(LootGenerator.gold_for_kill(12, normal.loot_mult * 1.5, gold_rng)
		* DungeonGenerator.beute_faktor(12))
	var mit_serie := LootGenerator.roll_battle_loot([normal], 12, false, _rng(5), 0, false, 1.5)
	var gold_ohne: int = LootGenerator.roll_battle_loot([normal], 12, false, _rng(5))["gold"]
	_check(mit_serie["gold"] == gold_erwartet and gold_erwartet > gold_ohne,
		"Serie +50 %%: Gold %d statt %d" % [mit_serie["gold"], gold_ohne])
	var items := [0, 0]
	var materialien := [0, 0]
	for i in 2000:
		var basis := LootGenerator.roll_battle_loot([normal], 1, false, _rng(3000 + i))
		var bonus := LootGenerator.roll_battle_loot([normal], 1, false, _rng(3000 + i), 0, false, 1.5)
		items[0] += basis["items"].size()
		items[1] += bonus["items"].size()
		materialien[0] += basis["materials"].size()
		materialien[1] += bonus["materials"].size()
	var item_faktor := float(items[1]) / maxi(1, items[0])
	var material_faktor := float(materialien[1]) / maxi(1, materialien[0])
	_check(item_faktor > 1.35 and item_faktor < 1.65 and material_faktor > 1.35 and material_faktor < 1.65,
		"Serie +50 %%: Items ×%.2f, Materialien ×%.2f über 2000 Kämpfe" % [item_faktor, material_faktor])
	# Die festen Boss-Zugaben wachsen nicht mit: Mindestzahl Items, zwei Boss-Materialien.
	var boss_ohne := 0
	var boss_mit := 0
	for i in 200:
		boss_ohne += LootGenerator.roll_battle_loot([normal], 2, true, _rng(6000 + i))["items"].size()
		boss_mit += LootGenerator.roll_battle_loot([normal], 2, true, _rng(6000 + i), 0, false, 1.5)["items"].size()
	_check(boss_ohne == 200 * LootGenerator.BOSS_ITEM_COUNT and boss_mit == boss_ohne,
		"Boss: die garantierten Items bleiben %d je Kampf, auch mit Serie" % LootGenerator.BOSS_ITEM_COUNT)

	var item := LootGenerator.roll_item(2, _rng(5))
	_check(LootGenerator.sell_price(item) > 0, "Verkaufspreis ist positiv")


func _item_with_affix(base_id: StringName, affix_id: StringName,
		item_level := 1) -> ItemInstance:
	var item := ItemLibrary.make_item(base_id, item_level)
	item.affixes = [ItemLibrary.get_affix(affix_id)] as Array[Affix]
	return item


func _test_element_affixes() -> void:
	print("Element-Affixe (Rider + Resistenzen):")
	# Slot-Bindung: Rider landen nie auf Rüstung, Resistenzen nie auf Waffen.
	var slots_ok := true
	for i in 400:
		var item := LootGenerator.roll_item(10, _rng(i))
		for affix in item.affixes:
			if affix.element_damage > 0 and item.base.slot != Enums.EquipSlot.WEAPON:
				slots_ok = false
			if affix.element_resist > 0 and item.base.slot == Enums.EquipSlot.WEAPON:
				slots_ok = false
	_check(slots_ok, "Slot-Bindung: Rider nur auf Waffen, Resistenzen nie auf Waffen")

	# Rider: Waffennutzung trägt Elementschaden mit voller Signatur (Brand-Stacks).
	var stats := StatBlock.new()
	stats.strength = 5
	var hero := Combatant.create("Held", stats, true)
	hero.equip(_item_with_affix(&"schwert", &"lodernd"))
	_check(hero.element_riders().get(Enums.Element.FIRE, 0) == 4,
		"'Loderndes' Schwert: +4 Feuer-Rider")
	var battle := Battle.new()
	battle.crit_enabled = false
	battle.rng.seed = 1
	var dummy := Combatant.create("Ziel", StatBlock.new(), false)
	dummy.max_hp = 500
	dummy.hp = 500
	battle.start([hero], [dummy])
	var weapon_skill := Skill.new()
	weapon_skill.blocks.append(BlockLibrary.get_block(&"src_weapon"))
	hero.skills = [weapon_skill]
	hero.mp = 99
	battle.use_skill(hero, weapon_skill, dummy)
	_check(dummy.has_status(Enums.Status.BURN),
		"Feuer-Rider baut Brand-Stacks über Waffennutzung auf")

	# Resistenz: senkt Elementschaden und damit auch die aufgebauten Stacks.
	var resist_hero := Combatant.create("Verteidiger", StatBlock.new(), true)
	resist_hero.equip(_item_with_affix(&"ruestung_leicht", &"feuerabwehr"))
	_check(resist_hero.element_resist(Enums.Element.FIRE) == 8,
		"'der Feuerabwehr': +8 % Feuer-Resistenz")
	_check(resist_hero.element_resist(Enums.Element.ICE) == 0,
		"Feuer-Resistenz wirkt nicht gegen Eis")
	var banish_hero := Combatant.create("Bannträger", StatBlock.new(), true)
	banish_hero.equip(_item_with_affix(&"ruestung_leicht", &"bannung"))
	_check(banish_hero.element_resist(Enums.Element.DARK) == 6
		and banish_hero.element_resist(Enums.Element.FIRE) == 6,
		"'der Bannung' wirkt gegen alle Elemente")

	var naked := Combatant.create("Nackt", StatBlock.new(), true)
	var fire_block: ElementBlock = BlockLibrary.element_block(Enums.Element.FIRE)
	var battle2 := Battle.new()
	battle2.crit_enabled = false
	battle2.rng.seed = 1
	battle2.start([hero], [naked, resist_hero])
	# Rohwert 100: Nur 30 % werden Brand — bei 10 rundeten beide auf 3 Stacks.
	for ziel: Combatant in [naked, resist_hero]:
		ziel.max_hp = 1000
		ziel.hp = 1000
	battle2._apply_elemental_hit(hero, naked, 100.0, fire_block)
	battle2._apply_elemental_hit(hero, resist_hero, 100.0, fire_block)
	var naked_stacks: int = naked.get_status(Enums.Status.BURN)["potency"]
	var resist_stacks: int = resist_hero.get_status(Enums.Status.BURN)["potency"]
	_check(resist_stacks < naked_stacks,
		"Resistenz senkt Brand-Stacks (%d < %d)" % [resist_stacks, naked_stacks])
	_check(resist_hero.hp > naked.hp and naked.hp < 1000,
		"Resistenz senkt auch den Direktschaden des Feuers (%d < %d)" % [1000 - resist_hero.hp, 1000 - naked.hp])

	# Prozent statt flach: auf hohem Level wiegt dieselbe Resistenz genauso viel.
	var hoch := ItemLibrary.make_item(&"ruestung_leicht", 80)
	hoch.affixes.append(ItemLibrary.get_affix(&"feuerabwehr"))
	hoch.affix_rolls.append(1.0)
	_check(hoch.get_element_resist(Enums.Element.FIRE) == 8,
		"Resistenz ist Prozent und hängt nicht am Item-Level")
	var wall := Combatant.create("Wall", StatBlock.new(), true)
	for i in 12:
		wall.equip(_item_with_affix(&"ring", &"bannung"))
	_check(wall.element_resist(Enums.Element.FIRE) <= Combatant.ELEMENT_RESIST_MAX,
		"Resistenz ist gedeckelt (höchstens %d %%)" % Combatant.ELEMENT_RESIST_MAX)

	# Zauberkraft skaliert jetzt mit dem Item-Level (Caster-Endgame-Fix).
	var staff_low := ItemLibrary.make_item(&"offensivstab", 1)
	var staff_high := ItemLibrary.make_item(&"offensivstab", 12)
	_check(staff_high.get_total_spell_damage() > staff_low.get_total_spell_damage(),
		"Zauberkraft skaliert mit Item-Level (%d > %d)"
		% [staff_high.get_total_spell_damage(), staff_low.get_total_spell_damage()])
	var arcane_staff := _item_with_affix(&"offensivstab", &"arkan")
	_check(arcane_staff.get_total_spell_damage() == 12,
		"'Arkanes': +3 Zauberkraft (9 + 3)")


func _test_skill_affixes() -> void:
	print("Skill-Affixe (MP-Kosten):")
	var stats := StatBlock.new()
	stats.intelligence = 5
	var mage := Combatant.create("Magier", stats, true)
	var spell := Skill.new()
	spell.blocks.append(BlockLibrary.get_block(&"src_spell"))
	var cost_before := spell.get_mp_cost(mage)
	mage.equip(_item_with_affix(&"ring", &"fokus"))
	_check(mage.mp_cost_reduction() == 5, "'des Fokus': −5 % MP-Kosten")
	_check(spell.get_mp_cost(mage) <= cost_before,
		"MP-Kosten steigen nie durch den Affix (%d » %d)" % [cost_before, spell.get_mp_cost(mage)])
	# Prozent statt flach: ein teurer Endgame-Zauber spart genauso 5 %.
	var teuer := Skill.new()
	for id in [&"src_spell", &"elem_fire", &"form_aoe", &"mod_overload"]:
		teuer.blocks.append(BlockLibrary.get_block(id))
	var stark := Combatant.create("Erzmagier", stats, true)
	stark.level = 90
	var ohne := teuer.get_mp_cost(stark)
	stark.equip(_item_with_affix(&"ring", &"fokus"))
	var mit := teuer.get_mp_cost(stark)
	_check(absf(float(ohne - mit) / ohne - 0.05) < 0.02,
		"Endgame: weiterhin ~5 %% gespart (%d » %d MP)" % [ohne, mit])

func _test_affix_rolls_and_rarities() -> void:
	print("Affix-Qualität (Wertstreuung) und Affix-Raritäten:")
	# Qualitäts-Roll: "+5 Schaden" (der Verwüstung) wird zu +5 bis +8.
	var seen_values := {}
	var in_band := true
	for i in 80:
		var item := ItemLibrary.make_item(&"schwert", 1)
		item.affixes = [ItemLibrary.get_affix(&"verwuestung")] as Array[Affix]
		var roll_rng := _rng(i)
		var rolls: Array[float] = [snappedf(roll_rng.randf_range(
			LootGenerator.AFFIX_ROLL_MIN, LootGenerator.AFFIX_ROLL_MAX), 0.01)]
		item.affix_rolls = rolls
		var bonus := item.get_total_damage() - 8  # Basis Schwert = 8
		seen_values[bonus] = true
		if bonus < 5 or bonus > 8:
			in_band = false
	_check(in_band, "'der Verwüstung' rollt +5 bis +8 (Basis 5 × 1,0–1,6)")
	_check(seen_values.size() >= 3, "Werte streuen (%d verschiedene)" % seen_values.size())

	# Der Loot-Generator würfelt die Qualität automatisch mit.
	var rolls_ok := true
	for i in 60:
		var item := LootGenerator.roll_item(6, _rng(i * 13))
		if item.affix_rolls.size() != item.affixes.size():
			rolls_ok = false
		for roll in item.affix_rolls:
			if roll < LootGenerator.AFFIX_ROLL_MIN or roll > LootGenerator.AFFIX_ROLL_MAX:
				rolls_ok = false
	_check(rolls_ok, "jeder gedroppte Affix bekommt einen Qualitäts-Roll in der Spanne")

	# Affix-Raritäten: der Katalog nutzt mehrere Stufen …
	var rarities := {}
	for is_prefix in [true, false]:
		for affix in ItemLibrary.affixes_for_tier(99, is_prefix):
			rarities[affix.rarity] = true
	_check(rarities.size() >= 4, "Affix-Katalog nutzt ≥4 Raritätsstufen (%d)" % rarities.size())

	# … und die Gewichtung wirkt: häufige Affixe fallen öfter als legendäre.
	var common_hits := 0
	var legendary_hits := 0
	for i in 400:
		var item := LootGenerator.roll_item_with_rarity(9, Enums.Rarity.RARE, _rng(i * 7))
		for affix in item.affixes:
			if affix.rarity == Enums.Rarity.COMMON:
				common_hits += 1
			elif affix.rarity == Enums.Rarity.LEGENDARY:
				legendary_hits += 1
	_check(common_hits > legendary_hits * 3,
		"Gewichtung: häufige Affixe %d× vs. legendäre %d×" % [common_hits, legendary_hits])

	# Qualitäts-Rolls überstehen den Speicher-Rundweg.
	var original := LootGenerator.roll_item_with_rarity(6, Enums.Rarity.EPIC, _rng(42))
	var restored := ItemInstance.from_dict(original.to_dict())
	_check(restored.affix_rolls.size() == original.affix_rolls.size()
		and restored.get_total_damage() == original.get_total_damage()
		and restored.get_total_armor() == original.get_total_armor()
		and restored.get_total_stat_bonus().strength == original.get_total_stat_bonus().strength,
		"Qualitäts-Rolls überstehen den Speicher-Rundweg (Werte identisch)")


# --- Funde je Kampf --------------------------------------------------------------

func _teil(rarity: Enums.Rarity, stufe := 5, base_id := &"schwert") -> ItemInstance:
	var item := ItemLibrary.make_item(base_id, stufe)
	item.rarity = rarity
	return item


func _wert(teile: Array) -> int:
	var summe := 0
	for item: ItemInstance in teile:
		summe += LootGenerator.sell_price(item)
	return summe


func _test_funde_deckel() -> void:
	print("Funde je Kampf (Deckel, Überschuss zu Gold):")
	var normal := Combatant.create("Gegner", StatBlock.new(), false)
	var champion := Combatant.create("Champion", StatBlock.new(), false)
	champion.set_meta(&"rang", "champion")
	var elite := Combatant.create("Elite", StatBlock.new(), false)
	elite.set_meta(&"rang", "elite")
	var gulden := Combatant.create("Güldener", StatBlock.new(), false)
	gulden.set_meta(&"gulden", true)
	_check(LootGenerator.fund_deckel([normal, elite] as Array[Combatant], false) == 2, "normaler Kampf: 2 Teile")
	_check(LootGenerator.fund_deckel([normal, champion] as Array[Combatant], false) == 3
		and LootGenerator.fund_deckel([gulden] as Array[Combatant], false) == 3
		and LootGenerator.fund_deckel([normal] as Array[Combatant], true) == 3,
		"Champion, güldener Gegner und Boss: 3 Teile")

	var teile: Array[ItemInstance] = [_teil(Enums.Rarity.COMMON), _teil(Enums.Rarity.RARE),
		_teil(Enums.Rarity.MAGIC), _teil(Enums.Rarity.EPIC), _teil(Enums.Rarity.MAGIC)]
	var res := LootGenerator.funde_deckeln(teile, 2)
	_check(res["items"] == [teile[1], teile[3]], "die zwei seltensten bleiben, in Würfelfolge")
	_check(res["gold"] == _wert([teile[0], teile[2], teile[4]]) and res["anzahl"] == 3,
		"Rest zum vollen Verkaufspreis (%d Gold für 3 Teile)" % res["gold"])
	_check(LootGenerator.funde_deckeln(teile, 3)["items"] == [teile[1], teile[2], teile[3]],
		"Gleichstand: der früher gewürfelte bleibt")

	var grau_frueh := _teil(Enums.Rarity.COMMON, 9)
	var grau := _teil(Enums.Rarity.COMMON, 10)
	_check(LootGenerator.funde_deckeln([grau_frueh] as Array[ItemInstance], 2)["items"].size() == 1,
		"Gewöhnliches unter Itemstufe 10 bleibt")
	var grau_res := LootGenerator.funde_deckeln([grau] as Array[ItemInstance], 2)
	_check(grau_res["items"].is_empty() and grau_res["gold"] == LootGenerator.sell_price(grau),
		"Gewöhnliches ab Itemstufe 10 wird Gold")

	var besonders := _boss_item(&"boss_schleimgott_schlund")
	var mit_boss: Array[ItemInstance] = [_teil(Enums.Rarity.LEGENDARY), _teil(Enums.Rarity.LEGENDARY), besonders]
	res = LootGenerator.funde_deckeln(mit_boss, 2)
	_check(BossBeute.hat_boss_affix(besonders) and res["items"] == [mit_boss[0], besonders],
		"Boss-Affix bleibt und belegt einen der Plätze")
	var voll: Array[ItemInstance] = [_boss_item(&"boss_schleimgott_schlund"), _boss_item(&"boss_golem_haut"),
		_teil(Enums.Rarity.EPIC), _teil(Enums.Rarity.RARE)]
	_check(LootGenerator.funde_deckeln(voll, 2)["items"] == [voll[0], voll[1], voll[2]],
		"besondere füllen die Plätze: das seltenste Teil bleibt trotzdem")

	# Der Auto-Verkauf des Empfängers zählt nicht zum Deckel.
	var magisch := func(item: ItemInstance) -> bool: return item.rarity == Enums.Rarity.MAGIC
	res = LootGenerator.funde_deckeln(teile, 2, magisch)
	_check(res["items"] == [teile[1], teile[2], teile[3], teile[4]]
		and res["gold"] == LootGenerator.sell_price(teile[0]),
		"vom Filter Getroffenes bleibt für den Verkauf in der Liste")

	# Behalten-Regel: nie zu Gold (auch graues ab Stufe 10), belegt einen Platz.
	var geschuetzt := func(item: ItemInstance) -> bool: return item == grau
	var mit_grau: Array[ItemInstance] = [grau, _teil(Enums.Rarity.MAGIC, 12), _teil(Enums.Rarity.RARE, 12)]
	res = LootGenerator.funde_deckeln(mit_grau, 2, Callable(), geschuetzt)
	_check(res["items"] == [grau, mit_grau[2]] and res["gold"] == LootGenerator.sell_price(mit_grau[1]),
		"Behalten-Regel: das graue Teil bleibt und belegt einen der Plätze")

	# Echte Würfe: die Liste bleibt ungekürzt, der Deckel steht dabei.
	var elite_stark := Combatant.create("Elite", StatBlock.new(), false)
	elite_stark.loot_mult = 8.0
	var loot := LootGenerator.roll_battle_loot([elite_stark] as Array[Combatant], 30, false, _rng(11))
	_check(loot["deckel"] == 2 and loot["items"].size() > 2
		and LootGenerator.funde_deckeln(loot["items"], loot["deckel"])["items"].size() <= 2,
		"%d gewürfelte Teile, höchstens 2 bleiben" % loot["items"].size())


func _test_boss_mindestbeute() -> void:
	print("Boss-Mindestbeute:")
	var boss := Combatant.create("Boss: Schleimgott", StatBlock.new(), false)
	boss.archetype_id = &"schleimgott"
	boss.ist_bossgegner = true
	var alle_magisch := true
	var eines_selten := true
	var gross_episch := true
	var affixe_passen := true
	for i in 300:
		for gross in [false, true]:
			var loot := LootGenerator.roll_battle_loot([boss] as Array[Combatant], 30, true,
				_rng(31000 + i), 0, false, 1.0, gross)
			var beste := 0
			for item: ItemInstance in loot["items"]:
				beste = maxi(beste, item.rarity)
				alle_magisch = alle_magisch and item.rarity >= Enums.Rarity.MAGIC
				var ids := {}
				for affix in item.affixes:
					ids[affix.id] = true
				affixe_passen = affixe_passen and ids.size() == item.affixes.size() \
					and item.affixes.size() >= LootGenerator.AFFIX_COUNT[item.rarity] \
					and item.affixes.size() == item.affix_rolls.size()
			if gross:
				gross_episch = gross_episch and beste >= Enums.Rarity.EPIC
			else:
				eines_selten = eines_selten and beste >= Enums.Rarity.RARE
			var bleibt: Array = LootGenerator.funde_deckeln(loot["items"], loot["deckel"])["items"]
			var beste_bleibt := 0
			for item: ItemInstance in bleibt:
				beste_bleibt = maxi(beste_bleibt, item.rarity)
			eines_selten = eines_selten and beste_bleibt == beste
	_check(alle_magisch, "jedes Boss-Teil ist mindestens Magisch")
	_check(eines_selten, "eines ist mindestens Selten und bleibt auch unter dem Deckel")
	_check(gross_episch, "großer Boss: eines ist mindestens Episch")
	_check(affixe_passen, "angehobene Teile tragen die Affixe ihrer Seltenheit, keinen doppelt")


## Mittleres Gold und XP eines Kampfs auf dieser Haupt-Ebene.
func _lohn(ebene: int, id: int, boss: bool, wuerfe: int) -> Array[float]:
	var karte := HauptDungeon.karte_fuer(ebene)
	var stufe := DungeonGenerator.gegner_stufe(karte, ebene)
	var gegner := EnemyFactory.make_encounter(karte, _rng(EnemyFactory.encounter_seed(karte, ebene, id)), boss, ebene)
	for g in gegner:
		# Ausreißer zählen nicht mit: güldene, fliehende und Sondergegner.
		if not boss and (bool(g.get_meta(&"gulden", false)) or g.has_meta(&"sonder") or g.xp_mult >= 4.0 or g.flee_chance > 0.0):
			return []
	var wurf := _rng(4711)
	var gold := 0.0
	for i in wuerfe:
		gold += int(LootGenerator.roll_battle_loot(gegner, stufe, boss, wurf, 5, false, 1.0,
			boss and DungeonGenerator.ist_grosser_boss(ebene))["gold"])
	return [gold / wuerfe, float(LootGenerator.xp_fuer(gegner, boss, []))]


## Mittleres Gold eines Boss-Körpers allein, ohne Glück und Serie.
func _boss_koerper_gold(boss: Combatant, stufe: int, gross: bool, serie := 1.0) -> float:
	var wurf := _rng(99)
	var gold := 0.0
	for i in 400:
		gold += int(LootGenerator.roll_battle_loot([boss] as Array[Combatant], stufe, true, wurf, 0, false, serie, gross)["gold"])
	return gold / 400.0


## Boss-Gold vor der Regel „2 bzw. 3 Kämpfe“ (bis Stufe 7 der Ausgleich der Gruppen,
## darüber auslaufend auf 1; das Doppelte jedes Bosskampfs), Mittelwert.
func _boss_gold_frueher(boss: Combatant, stufe: int) -> float:
	var betrag := LootGenerator._gold_grundwert(stufe)
	var voll := DungeonGenerator.beute_faktor(mini(stufe, 7)) * LootGenerator._gold_grundwert(mini(stufe, 7))
	return 2.0 * boss.loot_mult * maxf(betrag, voll)


## Gold in normalen Kämpfen bemessen: 2 je Boss, 3 je großer Boss, auf jeder Tiefe.
## Der eigene Beutefaktor zählt darin nicht noch einmal, Echo und Serie schon.
func _test_boss_gold() -> void:
	print("Boss-Gold in normalen Kämpfen:")
	var daneben: Array[String] = []
	var weniger: Array[String] = []
	var grund_verschieden := {}
	for ebene in range(2, 300, 3):
		var karte := HauptDungeon.karte_fuer(ebene)
		var stufe := DungeonGenerator.gegner_stufe(karte, ebene)
		var gross := DungeonGenerator.ist_grosser_boss(ebene)
		var boss := EnemyFactory.make_encounter(karte, _rng(EnemyFactory.encounter_seed(karte, ebene, -1)), true, ebene)[0]
		grund_verschieden[snappedf(boss.beute_grund, 0.01)] = true
		var rest := boss.loot_mult / boss.beute_grund  # Sonderregel, Rarität, „Gefährlich“ der Ebene
		var kaempfe := _boss_koerper_gold(boss, stufe, gross) / LootGenerator.kampf_gold(stufe) / rest
		if absf(kaempfe - (3.0 if gross else 2.0)) > 0.1:
			daneben.append("Ebene %d: %.2f" % [ebene + 1, kaempfe])
		if ebene < 15 and _boss_koerper_gold(boss, stufe, gross) < _boss_gold_frueher(boss, stufe):
			weniger.append("Ebene %d" % (ebene + 1))
	_check(daneben.is_empty(), "Ebene 3 bis 300: 2 Kämpfe je Boss, 3 je großer Boss%s" % ("" if daneben.is_empty() else " — " + ", ".join(daneben)))
	_check(grund_verschieden.size() >= 5, "bei verschiedenen eigenen Beutefaktoren (%d)" % grund_verschieden.size())
	# Portal-Karten der Ebenen 4 bis 15: Ihre Bosse tragen Merkmale der Karte.
	var portale := 0
	for lauf in 60:
		for ebene in [3, 6, 9, 12, 13]:
			var karte := PortalKarte.fuer_portal(lauf * 71 + 5, ebene)
			var stufe := DungeonGenerator.gegner_stufe(karte, karte.portal_ebenen)
			var boss := EnemyFactory.make_encounter(karte, _rng(lauf), true, karte.portal_ebenen)[0]
			var jetzt := LootGenerator._gold_grundwert(stufe) * boss.loot_mult / boss.beute_grund \
				* LootGenerator.boss_gold_faktor(stufe, false, boss.beute_grund)
			portale += 1
			if jetzt < _boss_gold_frueher(boss, stufe) - 0.01:
				weniger.append("Portal %d/%d" % [lauf, ebene + 1])
	_check(weniger.is_empty(), "Ebene 1 bis 15 und %d ihrer Portal-Bosse: keiner zahlt weniger als vorher%s"
		% [portale, "" if weniger.is_empty() else " — " + ", ".join(weniger)])
	# Echo und Serie wirken auf das ganze Boss-Gold, der eigene Faktor nicht.
	var karte := HauptDungeon.karte_fuer(29)
	var stufe := DungeonGenerator.gegner_stufe(karte, 29)
	var ohne := EnemyFactory.make_encounter(karte, _rng(3), true, 29)[0]
	karte.legendary = true
	karte.times_completed = DungeonCard.LEGACY_BELOHNUNG_DECKEL
	var mit := EnemyFactory.make_encounter(karte, _rng(3), true, 29)[0]
	var basis := _boss_koerper_gold(ohne, stufe, true)
	_check(is_equal_approx(ohne.beute_grund, mit.beute_grund)
		and absf(_boss_koerper_gold(mit, stufe, true) / basis - karte.legacy_beute_faktor()) < 0.02,
		"Echo mit %d Siegen: Gold ×%.2f" % [karte.times_completed, _boss_koerper_gold(mit, stufe, true) / basis])
	_check(absf(_boss_koerper_gold(ohne, stufe, true, 1.5) / basis - 1.5) < 0.02, "Serie ×1,5 wirkt auch auf den Boss")
	var schwach := _feind(20)
	schwach.ist_bossgegner = true
	schwach.loot_mult = 1.5
	schwach.beute_grund = 1.5
	var stark := _feind(20)
	stark.ist_bossgegner = true
	stark.loot_mult = 6.0
	stark.beute_grund = 6.0
	_check(absf(_boss_koerper_gold(schwach, 20, false) / _boss_koerper_gold(stark, 20, false) - 1.0) < 0.03,
		"Merkmale und „großer Boss“ (loot_mult 1,5 oder 6) ändern das Gold nicht")
	var material := [0, 0]
	for i in 60:
		material[0] += (LootGenerator.roll_battle_loot([schwach] as Array[Combatant], 20, true, _rng(i))["materials"] as Array).size()
		material[1] += (LootGenerator.roll_battle_loot([stark] as Array[Combatant], 20, true, _rng(i))["materials"] as Array).size()
	_check(material[1] > material[0] + 60, "die Chance auf Material und Funde hängt weiter daran (%d gegen %d)" % [material[0], material[1]])
	# Begleiter zahlen wie immer: doppeltes Gold des Bosskampfs, kein Ausgleich.
	var begleiter := _feind(20)
	var allein := _boss_koerper_gold(schwach, 20, false)
	var wurf := _rng(99)
	var summe := 0.0
	for i in 400:
		summe += int(LootGenerator.roll_battle_loot([schwach, begleiter] as Array[Combatant], 20, true, wurf)["gold"])
	_check(absf((summe / 400.0 - allein) / (2.0 * LootGenerator._gold_grundwert(20)) - 1.0) < 0.1,
		"Begleiter zahlen ×2 ohne Ausgleich wie bisher (%d)" % roundi(summe / 400.0 - allein))


## Der Boss zahlt mehr als die normalen Gruppen der zwei Ebenen vor ihm.
func _test_boss_lohn() -> void:
	print("Boss-Lohn:")
	var steigt := true
	var davor := [0.0, 0.0]
	for stufe in range(1, 121):
		var jetzt := [LootGenerator._gold_grundwert(stufe) * LootGenerator.boss_gold_faktor(stufe),
			LootGenerator._xp_grundwert(stufe) * LootGenerator.boss_xp_faktor(stufe)]
		# Das Gold folgt dem normalen Kampf: Eine Größenstufe mehr (Stufe 10) gibt je
		# Gruppe rund 1 % weniger, dafür zwei Gruppen mehr.
		steigt = steigt and jetzt[0] >= davor[0] * 0.98 and jetzt[1] >= davor[1] - 0.01
		davor = jetzt
	_check(steigt, "je Stufe fällt das Gold höchstens um 2 %, die XP nie, auch nicht mit Echo")
	_check(is_equal_approx(LootGenerator.boss_xp_faktor(7), DungeonGenerator.beute_faktor(7))
		and is_equal_approx(LootGenerator.boss_xp_faktor(40), 1.0), "XP: bis Stufe 7 der Ausgleich der Gruppen, weit unten kein Zuschlag")
	var e12: Array[float] = []
	for ebene in [2, 5, 8, 11, 14, 17]:
		var boss := _lohn(ebene, -1, true, 300)
		if ebene == 11:
			e12 = boss
		if ebene == 17:
			_check(boss[0] >= e12[0] and boss[1] >= e12[1], "Ebene 18 zahlt nicht weniger als Ebene 12")
			continue
		var summe := [0.0, 0.0, 0]
		for e: int in [ebene - 2, ebene - 1]:
			var map := DungeonGenerator.generate(HauptDungeon.karte_fuer(e), e)
			var gruppen := map.enemies.duplicate()
			for welle in map.arena_wellen:
				gruppen.append_array(welle)
			for g in gruppen:
				var wert := _lohn(e, int(g["id"]), false, 150)
				if not wert.is_empty():
					summe = [summe[0] + wert[0], summe[1] + wert[1], summe[2] + 1]
		var n := maxi(1, summe[2])
		_check(int(summe[2]) > 0 and boss[0] >= 1.1 * summe[0] / n and boss[1] >= 1.1 * summe[1] / n,
			"Ebene %d: Gold ×%.2f, XP ×%.2f der %d Gruppen davor" % [ebene + 1, boss[0] * n / summe[0], boss[1] * n / summe[1], n])
	# Funde und Material ändert der Zuschlag nicht: dieselben Würfe wie ohne Boss-Marke.
	var chef := _feind(10)
	var gleich := true
	for i in 100:
		chef.ist_bossgegner = false
		var ohne := LootGenerator.roll_battle_loot([chef] as Array[Combatant], 5, true, _rng(i), 5)
		chef.ist_bossgegner = true
		var mit := LootGenerator.roll_battle_loot([chef] as Array[Combatant], 5, true, _rng(i), 5)
		gleich = gleich and (ohne["items"] as Array).size() == (mit["items"] as Array).size() \
			and ohne["materials"] == mit["materials"] and int(mit["gold"]) > int(ohne["gold"])
	_check(gleich, "nur Gold und XP steigen, Funde und Material bleiben")


## Teil aus dem ersten Sieg über die Ahnin: selten, sicherer Wandel, für einen
## Helden gleich brauchbar, auch weit unter der Mindeststufe der Wandel.
func _test_wandel_teil() -> void:
	print("Seltenes Teil mit sicherem Wandel:")
	var party := TestContent.make_party()
	for held in party:
		held.level = 6
	var ohne_skill := _held_mit(null)
	ohne_skill.skills.clear()
	var form_ok := true
	var passt := true
	var ohne_ok := true
	var arten := {}
	for i in 400:
		var item := LootGenerator.wandel_teil(7, party, _rng(i))
		var wandel := item.affixes.filter(func(a: Affix) -> bool: return a.ist_wandel())
		form_ok = form_ok and item.rarity == Enums.Rarity.RARE and item.item_level == 7 and not item.gemacht \
			and wandel.size() == 1 and item.affixes.size() == LootGenerator.AFFIX_COUNT[Enums.Rarity.RARE] \
			and item.affix_rolls.size() == item.affixes.size()
		var affix: Affix = wandel[0]
		arten[affix.klotz_wirkung] = true
		form_ok = form_ok and (affix.allowed_slots.is_empty() or item.base.slot in affix.allowed_slots)
		passt = passt and party.any(func(held: Combatant) -> bool:
			return Wandel.nutzbar(held, affix) and (item.base.slot in [Enums.EquipSlot.RING_1, Enums.EquipSlot.AMULET]
				or held.equipment.values().any(func(t: ItemInstance) -> bool: return t != null and t.base.id == item.base.id)))
		var wer: Array[Combatant] = []
		if i % 2 == 0:
			wer.append(ohne_skill)
		var leer := LootGenerator.wandel_teil(7, wer, _rng(i))
		ohne_ok = ohne_ok and leer.affixes.any(func(a: Affix) -> bool: return a.klotz_wirkung == Wandel.BEDACHT)
	_check(form_ok, "selten, genau ein Wandel, zwei Affixe, erlaubter Platz, Stufe 7")
	_check(passt, "ein Held hat die Skills dazu und trägt die Art, sonst Schmuck")
	_check(arten.size() >= 2, "nicht immer derselbe Wandel %s" % [arten.keys()])
	_check(ohne_ok, "ohne passende Skills oder Helden: Bedachtheit")
	var hoch := party[0]
	hoch.level = 30
	_check(LootGenerator.wandel_teil(7, [hoch] as Array[Combatant], _rng(1)).item_level == 30, "nie unter dem Level des Helden")
	var normal := false
	for i in 1500:
		normal = normal or LootGenerator.roll_item(7, _rng(i)).affixes.any(func(a: Affix) -> bool: return a.ist_wandel())
	_check(not normal, "gewöhnliche Funde auf Stufe 7 tragen weiter keinen Wandel")


## Die drei Angebote nach einem ersten Sieg (BossWahl): seltenes Teil mit Boss-Affix
## dieses Bosses, Rune, Bündel der passenden Stufe.
func _test_boss_wahl() -> void:
	print("Wahl beim ersten Sieg:")
	var party := TestContent.make_party()
	# Teil: jeder Boss-Grundtyp, jede Basis, die herauskommen kann.
	var form_ok := true
	var brauchbar := true
	var bosse := {}
	for eintrag in ItemLibrary.BOSS_AFFIXE:
		bosse[eintrag[1]] = true
	var basen := {}
	for boss: StringName in bosse:
		for i in 60:
			var teil := LootGenerator.boss_teil(23, boss, party, _rng(i))
			var eigene := teil.affixes.filter(func(a: Affix) -> bool: return a.boss_id != &"")
			form_ok = form_ok and teil.rarity == Enums.Rarity.RARE and teil.item_level == 23 and not teil.gemacht \
				and eigene.size() == 1 and (eigene[0] as Affix).boss_id == boss \
				and ((eigene[0] as Affix).allowed_slots.is_empty() or teil.base.slot in (eigene[0] as Affix).allowed_slots) \
				and teil.affixes.size() == LootGenerator.AFFIX_COUNT[Enums.Rarity.RARE] + 1 \
				and teil.affix_rolls.size() == teil.affixes.size()
			basen[teil.base.id] = true
			brauchbar = brauchbar and (teil.base.slot in [Enums.EquipSlot.RING_1, Enums.EquipSlot.AMULET]
				or party.any(func(held: Combatant) -> bool: return held.equipment.values().any(
					func(t: ItemInstance) -> bool: return t != null and t.base.id == teil.base.id)))
	_check(bosse.size() >= 10 and form_ok, "Teil: selten, Stufe des Bosses, zwei Affixe und genau einer aus dem Pool von %d Bossen" % bosse.size())
	_check(brauchbar and basen.size() > 4, "Teil: Schmuck oder etwas, das ein Held der Party trägt (%d Arten)" % basen.size())
	_check(LootGenerator.boss_teil(5, &"baer", [] as Array[Combatant], _rng(1)).base.slot in [Enums.EquipSlot.RING_1, Enums.EquipSlot.AMULET],
		"ohne Helden: Schmuck")
	# Angebote der ersten 60 Boss-Ebenen.
	var angebote_ok := true
	var stufen_ok := true
	for nummer in range(1, 61):
		var ebene := nummer * DungeonGenerator.BOSS_ALLE - 1
		var karte := HauptDungeon.karte_fuer(ebene)
		var stufe := DungeonGenerator.gegner_stufe(karte, ebene)
		var wahl := BossWahl.angebote(ebene, party, _rng(nummer))
		var teil: ItemInstance = wahl["teil"]
		angebote_ok = angebote_ok and BossWahl.ANGEBOTE.all(func(was: StringName) -> bool: return BossWahl.hat(wahl, was)) \
			and int(wahl["ebene"]) == ebene and wahl["boss"] == HauptDungeon.boss_figur_id(ebene) and teil.item_level == stufe \
			and teil.affixes.any(func(a: Affix) -> bool: return a.boss_id == BossBeute.pool_boss(wahl["boss"]))
		var tief := ebene + 1 >= 45
		var buendel: Dictionary = wahl["buendel"]
		stufen_ok = stufen_ok and wahl["rune"] == (&"rune_episch" if tief else &"rune_selten") and buendel.size() == 4 \
			and int(buendel.get(Smith.splitter_id(Smith.splitter_stufe(stufe)), 0)) == int(Smith.SPLITTER_KOSTEN[
				Enums.Rarity.EPIC if tief else Enums.Rarity.RARE])
		for art: StringName in [&"erz", &"leder", &"kristall"]:
			stufen_ok = stufen_ok and int(buendel.get(MaterialLibrary.werkstoff(art, MaterialLibrary.stufe_fuer_karte(stufe)), 0)) == (6 if tief else 4)
	_check(angebote_ok, "Ebene 3 bis 180: alle drei Angebote, das Teil vom Boss dieser Ebene")
	_check(stufen_ok, "Rune der Seltenheit, ab Ebene 45 der Pracht; das Bündel hat die Splitter eines gewählten Affixes und Werkstoffe der Stufe")
	# Spielstand: hin und zurück gleich, Unlesbares fällt weg.
	var offen: Array[Dictionary] = [BossWahl.angebote(2, party, _rng(1)), BossWahl.angebote(47, party, _rng(2))]
	offen[1]["nur_einstieg"] = true
	var roh: Array = JSON.parse_string(JSON.stringify(BossWahl.liste_schreiben(offen)))
	var zurueck := BossWahl.liste_lesen(roh)
	(roh[1] as Dictionary).erase("nur_einstieg")
	_check(not zurueck[0]["nur_einstieg"] and zurueck[1]["nur_einstieg"] and not BossWahl.liste_lesen(roh)[1]["nur_einstieg"],
		"„nur Einstieg“ übersteht ihn, ein Stand ohne das Feld heißt: Boss besiegt")
	roh = JSON.parse_string(JSON.stringify(BossWahl.liste_schreiben(offen)))
	_check(JSON.stringify(BossWahl.liste_schreiben(BossWahl.liste_lesen(roh))) == JSON.stringify(BossWahl.liste_schreiben(offen)),
		"zwei offene Wahlen überstehen den JSON-Rundweg")
	(roh[0]["teil"] as Dictionary)["base_id"] = "gibt_es_nicht"
	roh[1] = {"ebene": "neun", "teil": 3, "rune": "kraut", "buendel": {"gold": 5.0, "splitter_1": -3.0}}
	roh.append(7)
	var gelesen := BossWahl.liste_lesen(roh)
	_check(gelesen.size() == 1 and not BossWahl.hat(gelesen[0], BossWahl.TEIL) and BossWahl.hat(gelesen[0], BossWahl.RUNE)
		and BossWahl.hat(gelesen[0], BossWahl.BUENDEL), "unbekanntes Teil: die beiden anderen Angebote bleiben, eine Wahl ohne Angebot fällt weg")
	_check(BossWahl.liste_lesen(null).is_empty() and BossWahl.liste_lesen({"a": 1}).is_empty(), "ohne Feld oder falsche Form: keine")


## Das Lexikon nennt die Ausnahmen vom Deckel in beiden Sprachen.
func _test_lexikon_funde() -> void:
	print("Lexikon „Funde & Marken“:")
	var sprache := Loc.language
	for probe in [["de", "Funde & Marken", ["in der Regel höchstens", "Behalten-Liste", "seltenste andere"]],
			["en", "Finds & marks", ["as a rule at most", "keep list", "rarest other"]]]:
		Loc.language = probe[0]
		var text := ""
		for eintrag in LexiconLibrary.entries(&"items"):
			if eintrag["title"] == probe[1]:
				text = eintrag["body"]
		_check((probe[2] as Array).all(func(wort: String) -> bool: return text.contains(wort)),
			"%s: Höchstzahl mit ihren Ausnahmen" % probe[0])
	Loc.language = sprache


# --- Boss-Beute (BossBeute) ------------------------------------------------------

func _held_mit(item: ItemInstance) -> Combatant:
	var stats := StatBlock.new()
	for stat in StatBlock.STAT_NAMES:
		stats.set(stat, 10)
	var held := Combatant.create("Held", stats, true)
	if item != null:
		held.equip(item)
	return held


func _boss_item(affix_id: StringName, base_id := &"ring") -> ItemInstance:
	var item := ItemLibrary.make_item(base_id, 10)
	item.affixes = [ItemLibrary.get_affix(affix_id)] as Array[Affix]
	item.affix_rolls = [1.0] as Array[float]
	return item


func _feind(hp: int) -> Combatant:
	var feind := Combatant.create("Feind", StatBlock.new(), false)
	feind.max_hp = hp
	feind.hp = hp
	return feind


func _kampf(held: Combatant, feind: Combatant) -> Battle:
	var battle := Battle.new()
	battle.crit_enabled = false
	battle.start([held] as Array[Combatant], [feind] as Array[Combatant])
	return battle


func _test_boss_beute() -> void:
	print("Boss-Beute:")
	# Jeder Boss-Grundtyp hat einen Pool; nichts davon rollt im normalen Pool.
	# (Neue Bosse ohne Pool geben einfach keine Boss-Affixe — hier gelistet.)
	var ohne_pool: Array[String] = []
	for archetype in EnemyLibrary.all_archetypes():
		if archetype.is_boss_capable and ItemLibrary.boss_affixe(archetype.id).size() < 2:
			ohne_pool.append(String(archetype.id))
	if not ohne_pool.is_empty():
		print("  Hinweis: Bosse ohne Boss-Affix-Pool: %s" % ", ".join(ohne_pool))
	var pools_ok := true
	for boss_id in [&"baer", &"schleimgott", &"golem", &"troll", &"kultist", &"nekromant",
			&"schattenbestie", &"todesmeister", &"verfluchtbock", &"hexenmeisterin", &"demonenkonig"]:
		pools_ok = pools_ok and ItemLibrary.boss_affixe(boss_id).size() >= 2
	_check(pools_ok, "jeder Boss-Grundtyp hat mindestens 2 Boss-Affixe")
	var im_normalen_pool := false
	for tier in [1, 20, 100]:
		for prefix in [true, false]:
			for affix in ItemLibrary.affixes_for_tier(tier, prefix):
				im_normalen_pool = im_normalen_pool or affix.boss_id != &""
	_check(not im_normalen_pool, "Boss-Affixe rollen nie im normalen Affix-Pool")
	var normal_mit_boss := false
	for i in 300:
		normal_mit_boss = normal_mit_boss or BossBeute.hat_boss_affix(LootGenerator.roll_item(40, _rng(i)))
	_check(not normal_mit_boss, "normale Drops tragen keinen Boss-Affix")

	# Bosskampf-Beute: Chance je Item, Pool passt zum Boss, beliebige Basis.
	var boss := Combatant.create("Boss: Schleimgott", StatBlock.new(), false)
	boss.archetype_id = &"schleimgott"
	boss.ist_bossgegner = true
	var items_gesamt := 0
	var mit_affix := 0
	var passend := true
	var basen := {}
	for i in 600:
		var loot := LootGenerator.roll_battle_loot([boss] as Array[Combatant], 30, true, _rng(9000 + i))
		for item: ItemInstance in loot["items"]:
			items_gesamt += 1
			for affix in item.affixes:
				if affix.boss_id != &"":
					mit_affix += 1
					passend = passend and affix.boss_id == &"schleimgott"
					basen[item.base.id] = true
	var anteil := float(mit_affix) / maxi(1, items_gesamt)
	_check(anteil > 0.08 and anteil < 0.16, "etwa 12 %% der Boss-Items tragen einen Boss-Affix (%.1f %%)" % (anteil * 100))
	_check(passend, "Boss-Affixe stammen aus dem Pool des besiegten Bosses")
	_check(basen.size() >= 8, "Boss-Affixe auf vielen Basen (%d)" % basen.size())
	# Echo-Boss (letzter Parameter): 20 statt 12 %.
	var echo := 0
	var echo_items := 0
	for i in 600:
		var loot := LootGenerator.roll_battle_loot([boss] as Array[Combatant], 30, true, _rng(19000 + i), 0, true)
		for item: ItemInstance in loot["items"]:
			echo_items += 1
			if BossBeute.hat_boss_affix(item):
				echo += 1
	_check(float(echo) / maxi(1, echo_items) > anteil, "Echo-Bosse geben öfter Boss-Beute (%d/%d)" % [echo, echo_items])
	var normal := Combatant.create("Wolf", StatBlock.new(), false)
	normal.archetype_id = &"wolf"
	var ohne_boss := 0
	for i in 200:
		for item: ItemInstance in LootGenerator.roll_battle_loot([normal] as Array[Combatant], 30, true, _rng(i))["items"]:
			if BossBeute.hat_boss_affix(item):
				ohne_boss += 1
	_check(ohne_boss == 0, "ohne Boss im Kampf keine Boss-Affixe")

	# Slot-Bindung: Rider nur auf Waffen; höchstens ein Boss-Affix je Item.
	var slot_ok := true
	for i in 50:
		var probe := ItemLibrary.make_item(&"ring", 5)
		BossBeute.boss_affix_hinzufuegen(probe, &"schleimgott", _rng(i))
		for affix in probe.affixes:
			slot_ok = slot_ok and affix.element_damage == 0
	_check(slot_ok, "Gift-Rider des Schleimgotts landet nie auf einem Ring")
	var ring := ItemLibrary.make_item(&"ring", 5)
	_check(BossBeute.boss_affix_hinzufuegen(ring, &"golem", _rng(1))
		and not BossBeute.boss_affix_hinzufuegen(ring, &"golem", _rng(2)), "höchstens ein Boss-Affix je Item")

	# Name: Boss-Suffix, deutsches Genus (Ring maskulin), Englisch ganz englisch.
	var name_item := _boss_item(&"boss_schleimgott_schlund")
	name_item.affixes.push_front(ItemLibrary.get_affix(&"flammend"))
	name_item.affixes.append(ItemLibrary.get_affix(&"sturm"))
	name_item.affix_rolls = [1.0, 1.0, 1.0] as Array[float]
	_check(name_item.get_display_name() == "Flammender Ring des Schleimgotts",
		"Name DE: %s" % name_item.get_display_name())
	_check(ItemLibrary.make_item(&"ring").get_display_name() == "Ring", "Ring ohne Affix")
	var gespeichert_name := name_item.to_dict()
	Loc.set_language("en")
	ItemLibrary.reset_cache()
	EnemyLibrary.reset_cache()
	var name_en := ItemInstance.from_dict(gespeichert_name).get_display_name()
	var text_en := " · ".join(ItemInfo.eigenschaften(ItemInstance.from_dict(gespeichert_name)))
	Loc.set_language("de")
	ItemLibrary.reset_cache()
	EnemyLibrary.reset_cache()
	_check(name_en == "Flaming Ring of the Slime God", "Name EN: %s" % name_en)
	_check(text_en.contains("Boss loot (Slime God)") and text_en.contains("when defeating an enemy"),
		"Item-Karte EN: %s" % text_en)
	var text_de := " · ".join(ItemInfo.eigenschaften(_boss_item(&"boss_schleimgott_schlund")))
	_check(text_de.contains("Boss-Beute (Schleimgott)") and text_de.contains("heilt 4 %"),
		"Item-Karte DE: %s" % text_de)
	var mechanik := " · ".join(ItemInfo.eigenschaften(_boss_item(&"boss_daemonenkoenig_glut", &"axt")))
	_check(mechanik.contains("Boss-Beute (Dämonen-König)") and mechanik.contains("Feuer"),
		"Boss-Affix über normale Mechanik (Feuer-Rider): %s" % mechanik)

	# Speichern: nur IDs, Roll bleibt; Schmiede-Neuwürfeln behält den Boss-Affix.
	var gespeichert := _boss_item(&"boss_golem_haut", &"ruestung_schwer")
	gespeichert.affix_rolls = [1.4] as Array[float]
	var daten := gespeichert.to_dict()
	var geladen := ItemInstance.from_dict(JSON.parse_string(JSON.stringify(daten)))
	_check(daten["affix_ids"] == ["boss_golem_haut"] and geladen.affixes[0].boss_effekt == &"steinhaut"
		and is_equal_approx(geladen.affix_roll(0), 1.4), "Speicherformat: nur Affix-ID + Roll")
	geladen.rarity = Enums.Rarity.EPIC
	Smith.reroll(geladen, _rng(3))
	var behalten := false
	for i in geladen.affixes.size():
		behalten = behalten or (geladen.affixes[i].id == &"boss_golem_haut" and is_equal_approx(geladen.affix_roll(i), 1.4))
	_check(behalten and geladen.affixes.size() == 4,
		"Neuwürfeln behält den Boss-Affix samt Roll (%d Affixe)" % geladen.affixes.size())

	# Kampfwirkung: Faktoren.
	var held := _held_mit(_boss_item(&"boss_bock_zorn"))
	var feind := _feind(1000)
	_kampf(held, feind)
	_check(is_equal_approx(BossBeute.schadens_faktor(held, feind), 1.0), "Wut: volle HP, kein Bonus")
	held.hp = held.max_hp / 3
	_check(is_equal_approx(BossBeute.schadens_faktor(held, feind), 1.12), "Wut: unter 50 % HP +12 %")
	var jaeger := _held_mit(_boss_item(&"boss_todesmeister_ende"))
	feind.hp = 400
	_check(is_equal_approx(BossBeute.schadens_faktor(jaeger, feind), 1.12), "Jäger: Ziel unter 50 % HP +12 %")
	var stein := _held_mit(_boss_item(&"boss_golem_haut"))
	_check(is_equal_approx(BossBeute.schadens_faktor(feind, stein), 0.94), "Steinhaut: 6 % weniger Schaden")
	var viel := _held_mit(null)
	for slot_base in [&"ring", &"amulett", &"helm_schwer", &"ruestung_schwer", &"stiefel_schwer"]:
		var teil := _boss_item(&"boss_golem_haut", slot_base)
		teil.affix_rolls = [1.6] as Array[float]
		viel.equip(teil)
	_check(BossBeute.wert(viel, &"steinhaut") == BossBeute.DECKEL[&"steinhaut"],
		"Deckel: Steinhaut höchstens %d %%" % BossBeute.DECKEL[&"steinhaut"])
	_check(BossBeute.wert(feind, &"wut") == 0, "Gegner haben keine Boss-Beute-Werte")
	# Echter Treffer: Steinhaut senkt den Schaden.
	var ohne := _held_mit(null)
	var a := _feind(100)
	var b1 := _kampf(ohne, a)
	var voll := b1._deal_damage(a, ohne, 40.0, Enums.DamageAxis.ELEMENTAL)
	var stein2 := _held_mit(_boss_item(&"boss_golem_haut"))
	var b2 := _kampf(stein2, a)
	var weniger := b2._deal_damage(a, stein2, 40.0, Enums.DamageAxis.ELEMENTAL)
	_check(weniger < voll, "Steinhaut im echten Treffer (%d statt %d)" % [weniger, voll])

	# Lebensraub / Verschlingen / Opfergabe / Rache / Regeneration über echte Treffer.
	var vampir := _held_mit(_boss_item(&"boss_nekromant_raub"))
	vampir.hp = 10
	var ziel := _feind(5000)
	var schaden := _kampf(vampir, ziel)._deal_damage(vampir, ziel, 200.0, Enums.DamageAxis.ELEMENTAL)
	_check(vampir.hp == mini(vampir.max_hp, 10 + maxi(1, roundi(schaden * 0.04))),
		"Lebensraub: heilt 4 %% des Schadens (%d Schaden, %d HP)" % [schaden, vampir.hp])
	var fresser := _held_mit(_boss_item(&"boss_schleimgott_schlund"))
	fresser.hp = 10
	var opfer := _feind(5)
	_kampf(fresser, opfer)._deal_damage(fresser, opfer, 500.0, Enums.DamageAxis.ELEMENTAL)
	_check(not opfer.is_alive() and fresser.hp == 10 + maxi(1, roundi(fresser.max_hp * 0.04)),
		"Verschlingen: heilt 4 %% Max-HP beim Besiegen (%d HP)" % fresser.hp)
	var priester := _held_mit(_boss_item(&"boss_kultist_opfer"))
	priester.mp = 0
	var opfer2 := _feind(5)
	_kampf(priester, opfer2)._deal_damage(priester, opfer2, 500.0, Enums.DamageAxis.ELEMENTAL)
	_check(priester.mp == maxi(1, roundi(priester.max_mp * 0.04)),
		"Opfergabe: 4 %% Max-MP beim Besiegen (%d MP)" % priester.mp)
	var raecher := _held_mit(_boss_item(&"boss_daemonenkoenig_rache"))
	raecher.max_hp = 10000
	raecher.hp = 10000
	var angreifer := _feind(1000)
	var erlitten := _kampf(raecher, angreifer)._deal_damage(angreifer, raecher, 300.0, Enums.DamageAxis.ELEMENTAL)
	_check(angreifer.hp == 1000 - maxi(1, roundi(erlitten * 0.1)),
		"Rache: 10 %% des erlittenen Schadens zurück (%d, %d)" % [erlitten, 1000 - angreifer.hp])
	var troll := _held_mit(_boss_item(&"boss_troll_regen"))
	var kampf5 := _kampf(troll, _feind(50))
	troll.hp = 10
	kampf5._process_turn_start(troll)
	_check(troll.hp == 10 + maxi(1, roundi(troll.max_hp * 0.02)), "Regeneration: 2 %% Max-HP je Zug (%d)" % troll.hp)
	troll.hp = 10
	troll.add_status(Enums.Status.POISON_DOT, -1, 1)
	kampf5._process_turn_start(troll)
	_check(troll.hp <= 10, "Regeneration: Gift blockiert sie (%d)" % troll.hp)
