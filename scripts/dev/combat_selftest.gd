extends SceneTree
## Headless-Selbsttest fürs Kampfsystem:
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/combat_selftest.gd
## Alle Tests laufen mit deaktivierten Krits und festem RNG-Seed (deterministisch).

var failures := 0
## Zählt Laufzeitfehler vom ersten bis zum letzten Test: Sie brechen nur die laufende
## Testfunktion ab, ohne ihn bliebe der Test danach trotzdem grün.
var _waechter: FehlerWaechter


func _init() -> void:
	_waechter = FehlerWaechter.anmelden()
	_test_derived_values()
	_test_turn_order()
	_test_basic_attack()
	_test_skill_damage_and_dot()
	_test_dot_tick_and_expiry()
	_test_stun_skips_turn()
	_test_aoe_hits_all()
	_test_aura_regen()
	_test_battle_end()
	_test_weapon_techniques()
	_test_weapon_training()
	_test_weapon_element()
	_test_training_passives_and_rebirth()
	_test_weapon_sets()
	_test_new_ingredients()
	_test_flee()
	_test_zielpruefung()
	_test_spieltest3()
	_test_spieltest4()
	_test_spieltest5()
	_test_widerstand_und_ausweichen()
	_test_verteidigen_ereignis()
	_test_ruestungsluecke()


## Die Bühnen-Effekte greifen auf Autoloads zu (Sfx, Settings) und kompilieren
## im -s-Modus erst nach dem ersten Bild — ihr Test läuft deshalb hier, das
## Ergebnis aller Tests steht danach fest.
func _initialize() -> void:
	await process_frame
	_test_treffer_schritte()
	_test_zahlen_stil()
	await _test_schrift_rueckmeldung()
	failures += _waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Kampfsystem-Tests bestanden")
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


func _make_battle() -> Battle:
	var battle := Battle.new()
	battle.crit_enabled = false
	battle.rng.seed = 42
	return battle


func _block(id: StringName) -> SkillBlock:
	return BlockLibrary.get_block(id)


func _fighter(name: String, agility: int, is_player: bool, strength := 5,
		vitality := 5, spirit := 4) -> Combatant:
	var stats := StatBlock.new()
	stats.strength = strength
	stats.agility = agility
	stats.vitality = vitality
	stats.spirit = spirit
	return Combatant.create(name, stats, is_player)


func _test_derived_values() -> void:
	print("Abgeleitete Werte:")
	var c := _fighter("Test", 5, true, 5, 5, 4)
	_check(c.max_hp == 60, "HP: 20 + 5 VIT × 8 = 60")
	_check(c.max_mp == 30, "MP: 10 + 4 SPI × 5 = 30")


func _test_turn_order() -> void:
	print("Zugreihenfolge:")
	var battle := _make_battle()
	var fast := _fighter("Schnell", 9, true)
	var mid := _fighter("Mittel", 5, false)
	var slow := _fighter("Langsam", 2, true)
	battle.start([fast, slow], [mid])
	_check(battle.next_turn() == fast, "schnellster Kämpfer zuerst")
	_check(battle.next_turn() == mid, "dann der mittlere")
	_check(battle.next_turn() == slow, "dann der langsamste")
	_check(battle.round_number == 1, "alles in Runde 1")
	_check(battle.next_turn() == fast, "Runde 2 beginnt wieder beim schnellsten")


func _test_basic_attack() -> void:
	print("Basisangriff:")
	var battle := _make_battle()
	var attacker := _fighter("Angreifer", 5, true, 10)
	var target := _fighter("Ziel", 3, false)
	target.armor = 2
	battle.start([attacker], [target])
	var hp_before := target.hp
	battle.basic_attack(attacker, target)
	_check(hp_before - target.hp == 13, "Schaden: 5 Basis + 10 STR - 2 Rüstung = 13")


func _test_skill_damage_and_dot() -> void:
	print("Zauber (waffengetrieben): roher Magieschaden + Feuer-DoT:")
	var battle := _make_battle()
	var caster := _fighter("Magier", 5, true)
	caster.stats.intelligence = 5
	caster.innate_spell_damage = 10  # ohne Waffe: innewohnender Zauberschaden
	var target := _fighter("Ziel", 3, false)
	target.magic_resist = 3

	# Roher Zauber (ohne Element) = direkter Magieschaden.
	var bolt := Skill.new()
	bolt.blocks = [_block(&"src_spell")]
	battle.start([caster], [target])
	var hp_before := target.hp
	_check(battle.use_skill(caster, bolt, target), "Zauber wird ausgeführt")
	# (10 Zauber + 5 INT) × 1,3 Zauberkraft, Resistenz mindert prozentual.
	var erwartet := roundi(15 * 1.3 * (1.0 - Combatant.minderung(target.total_magic_resist(), caster.level)))
	_check(hp_before - target.hp == erwartet and erwartet < roundi(15 * 1.3),
		"Magieschaden: (10 Zauber + 5 INT) × 1,3, Resistenz mindert prozentual = %d" % erwartet)

	# Feuer-Zauber = Direktschaden + Brand-Stacks (aufbauend, halbieren sich pro Tick).
	target.hp = target.max_hp
	var fire := Skill.new()
	fire.blocks = [_block(&"src_spell"), _block(&"elem_fire")]
	_check(battle.use_skill(caster, fire, target), "Feuer-Zauber wird ausgeführt")
	_check(target.hp < target.max_hp, "Feuer trifft sofort (%d Direktschaden)" % (target.max_hp - target.hp))
	var dot := target.get_status(Enums.Status.BURN)
	_check(not dot.is_empty() and int(dot["potency"]) >= 1,
		"Feuer legt Brand-Stacks aus dem Zauberschaden an")
	var stacks_before: int = dot["potency"]
	battle.use_skill(caster, fire, target)
	_check(int(target.get_status(Enums.Status.BURN)["potency"]) > stacks_before,
		"zweiter Treffer ADDIERT Brand-Stacks")


func _test_dot_tick_and_expiry() -> void:
	print("Brand-Stacks: ticken, halbieren sich, klingen ab:")
	var battle := _make_battle()
	var victim := _fighter("Opfer", 9, false)
	var other := _fighter("Anderer", 1, true)
	victim.add_status(Enums.Status.BURN, -1, 4)  # 4 Brand-Stacks
	battle.start([other], [victim])
	var hp_before := victim.hp
	_check(battle.next_turn() == victim, "Opfer ist zuerst dran (AGI 9)")
	_check(hp_before - victim.hp == 4, "Tick 1: 4 Schaden (= Stacks)")
	_check(int(victim.get_status(Enums.Status.BURN)["potency"]) == 2,
		"Stacks nach Tick halbiert: 4 » 2")
	battle.next_turn()  # other
	battle.next_turn()  # victim: Tick 2 (2 Schaden, Stacks 2 » 1)
	_check(hp_before - victim.hp == 6, "Tick 2: +2 Schaden (insgesamt 6)")
	battle.next_turn()  # other
	battle.next_turn()  # victim: Tick 3 (1 Schaden, Stacks 1 » 0 » weg)
	_check(hp_before - victim.hp == 7, "Tick 3: +1 Schaden (insgesamt 7)")
	_check(not victim.has_status(Enums.Status.BURN), "Brand nach dem Abklingen der Stacks weg")


func _test_stun_skips_turn() -> void:
	print("Betäubung:")
	var battle := _make_battle()
	var stunned := _fighter("Betäubt", 9, true)
	var other := _fighter("Wach", 2, false)
	stunned.add_status(Enums.Status.STUN, 1, 0)
	battle.start([stunned], [other])
	_check(battle.next_turn() == other, "betäubter Kämpfer wird übersprungen")
	_check(not stunned.has_status(Enums.Status.STUN), "Betäubung danach abgelaufen")
	_check(battle.next_turn() == stunned, "nächste Runde ist er wieder dran")


func _test_aoe_hits_all() -> void:
	print("Flächenschaden:")
	var battle := _make_battle()
	var caster := _fighter("Magier", 5, true)
	var enemy_a := _fighter("A", 3, false)
	var enemy_b := _fighter("B", 2, false)

	caster.innate_spell_damage = 12
	var skill := Skill.new()
	skill.blocks = [_block(&"src_spell"), _block(&"form_aoe")]

	battle.start([caster], [enemy_a, enemy_b])
	var a_before := enemy_a.hp
	var b_before := enemy_b.hp
	battle.use_skill(caster, skill, null)
	_check(enemy_a.hp < a_before and enemy_b.hp < b_before, "AoE trifft beide Gegner")


func _test_aura_regen() -> void:
	print("Aura (Regeneration auf Party):")
	var battle := _make_battle()
	var healer := _fighter("Heiler", 5, true)
	var ally := _fighter("Verbündeter", 8, true)
	var enemy := _fighter("Gegner", 1, false)
	ally.hp = 10

	var regen := EffectBlock.new()
	regen.status = Enums.Status.REGEN
	regen.chance_percent = 100
	regen.duration_turns = 2
	regen.potency = 5
	regen.mp_cost = 4
	var skill := Skill.new()
	skill.blocks = [_block(&"src_spell"), _block(&"form_aura"), regen]

	battle.start([healer, ally], [enemy])
	battle.use_skill(healer, skill, null)
	_check(ally.has_status(Enums.Status.REGEN) and healer.has_status(Enums.Status.REGEN),
		"Aura liegt auf der ganzen Party")
	battle.next_turn()  # ally (AGI 8) » Regen-Tick
	var prozent := roundi(5 * Battle.geist_prozent_faktor(healer))
	var regen_tick := maxi(1, roundi(ally.max_hp * prozent / 100.0))
	_check(ally.hp == 10 + regen_tick and prozent >= 5,
		"Verbündeter regeneriert %d %% der Max-HP = %d HP am Zugbeginn" % [prozent, regen_tick])


func _test_battle_end() -> void:
	print("Kampfende:")
	var battle := _make_battle()
	var attacker := _fighter("Held", 5, true, 20)
	var target := _fighter("Letzter Gegner", 3, false)
	target.hp = 5
	battle.start([attacker], [target])

	var results: Array = []
	battle.battle_ended.connect(func(victory: bool) -> void: results.append(victory))
	battle.basic_attack(attacker, target)
	_check(not target.is_alive(), "Gegner besiegt")
	_check(results == [true], "battle_ended mit Sieg gefeuert")
	_check(battle.next_turn() == null, "next_turn liefert null nach Kampfende")

func _test_weapon_techniques() -> void:
	print("Waffentechniken (gattungs-gebundene Bausteine, DQ-Stil):")
	var falkenschlag := Skill.new()
	falkenschlag.display_name = "Doppelhieb"
	falkenschlag.blocks.append(_block(&"src_weapon"))
	falkenschlag.blocks.append(_block(&"tech_duellstoss"))
	_check(falkenschlag.is_valid(), "Waffennutzung + Technik ist ein gültiger Skill")
	_check(falkenschlag.has_technique() and &"schwert" in falkenschlag.required_weapon_families(),
		"Duellstoß verlangt die Schwert-Gattung")

	var swordsman := HeroLibrary.create_hero("Klingenhand", &"schwert_schild")
	var rogue := HeroLibrary.create_hero("Schleicher", &"dolche")
	_check(falkenschlag.usable_with_weapon(swordsman),
		"mit Schwert ist die Technik einsetzbar")
	_check(not falkenschlag.usable_with_weapon(rogue),
		"mit Dolchen ist die Schwert-Technik gesperrt")

	# Kampf-Guard: der Skill wird ohne passende Waffe abgewiesen (kein MP-Verlust).
	var battle := _make_battle()
	var foe := _fighter("Übungspuppe", 3, false)
	battle.start([rogue] as Array[Combatant], [foe] as Array[Combatant])
	rogue.reset_for_battle(true)
	var mp_before := rogue.mp
	_check(not battle.use_skill(rogue, falkenschlag, foe),
		"use_skill weist die Technik ohne passende Waffe ab")
	_check(rogue.mp == mp_before, "die Abweisung kostet keine MP")

	# Widersprüchliche Techniken (Schwert vs. Bogen) machen den Skill ungültig.
	var unsinn := Skill.new()
	unsinn.blocks.append(_block(&"src_weapon"))
	unsinn.blocks.append(_block(&"tech_duellstoss"))
	unsinn.blocks.append(_block(&"tech_zielen"))
	_check(not unsinn.is_valid(), "Schwert-Technik + Bogen-Technik = ungültig")

	# Stab-Techniken verstärken auch ZAUBER (Quelle egal, Gattung zählt).
	var zaubertrick := Skill.new()
	zaubertrick.blocks.append(_block(&"src_spell"))
	zaubertrick.blocks.append(_block(&"tech_echo"))
	_check(zaubertrick.is_valid(), "Zauber + Stab-Technik ist gültig")
	var mage := HeroLibrary.create_hero("Stabschwinger", &"feuerstab")
	_check(zaubertrick.usable_with_weapon(mage), "mit Stab einsetzbar")
	_check(not zaubertrick.usable_with_weapon(rogue), "ohne Stab gesperrt")

	# Schild-Techniken zählen über die NEBENHAND.
	var schildstoss := Skill.new()
	schildstoss.blocks.append(_block(&"src_weapon"))
	schildstoss.blocks.append(_block(&"tech_sh_stun2"))
	_check(schildstoss.usable_with_weapon(swordsman),
		"Schild-Technik zählt über die Nebenhand (Schwert & Schild)")
	_check(not schildstoss.usable_with_weapon(rogue), "ohne Schild gesperrt")


## Pläne von außen (Koop-Gast, KI-Brücke): Ziel muss zur Seite passen,
## kein stiller Ersatz bei unbekannter ID.
func _test_zielpruefung() -> void:
	print("Zielprüfung für Pläne von außen:")
	var held := _fighter("Heilerin", 10, true)
	var feind := _fighter("Ork", 5, false)
	var toter := _fighter("Gefallener", 5, false)
	var battle := _make_battle()
	battle.start([held] as Array[Combatant], [feind, toter] as Array[Combatant])
	toter.hp = 0
	_check(battle.ziel_fehler("gegner", feind, 2) == "", "lebender Gegner ist gültiges Angriffsziel")
	_check(battle.ziel_fehler("verbuendeter", held, 1) == "", "Verbündeter ist gültiges Heilziel")
	_check(battle.ziel_fehler("gegner", null, 99).contains("#99"), "unbekannte ID wird gemeldet statt ersetzt")
	_check(not battle.ziel_fehler("gegner", null, -1).is_empty(), "fehlendes Ziel wird gemeldet")
	_check(not battle.ziel_fehler("gegner", held, 1).is_empty(), "eigener Held ist kein Angriffsziel")
	_check(not battle.ziel_fehler("gegner", toter, 3).is_empty(), "besiegter Gegner ist kein Angriffsziel")
	_check(not battle.ziel_fehler("verbuendeter", feind, 2).is_empty(),
		"Heil-/Buff-Skill auf einen Gegner wird abgelehnt")
	_check(battle.ziel_fehler("", null, -1) == "", "Flächen-/Selbst-Formen brauchen kein Ziel")
	var heilung := Skill.new()
	heilung.blocks = [_block(&"src_spell"), _block(&"form_ally")]
	_check(Battle.ziel_seite(heilung) == "verbuendeter", "ALLY-Skill braucht einen Verbündeten")
	var hieb := Skill.new()
	hieb.blocks = [_block(&"src_weapon")]
	_check(Battle.ziel_seite(hieb) == "gegner", "Einzelziel-Skill braucht einen Gegner")


func _test_flee() -> void:
	print("Fliehen (nie bei Bossen, Geschick entscheidet):")
	var runner := _fighter("Hasenfuß", 30, true)  # riesiger Geschick-Vorsprung
	var slowpoke := _fighter("Schnecke", 1, false)
	var battle := _make_battle()
	battle.start([runner] as Array[Combatant], [slowpoke] as Array[Combatant])
	var fled := {"done": false}
	battle.battle_fled.connect(func() -> void: fled["done"] = true)
	# Chance ist auf 95% gedeckelt — ein paar Versuche erlauben (Fehlversuch
	# verbraucht im echten Spiel den Zug, hier zählt nur die Mechanik).
	var success := false
	for i in 50:
		if battle.attempt_flee(runner):
			success = true
			break
	_check(success and fled["done"] and battle.is_over,
		"Flucht gelingt und beendet den Kampf über battle_fled")

	# Boss-Kampf: Fliehen ist grundsätzlich unmöglich.
	var boss := _fighter("Endgegner", 1, false)
	boss.is_boss = true
	var boss_battle := _make_battle()
	boss_battle.start([runner] as Array[Combatant], [boss] as Array[Combatant])
	var blocked := true
	for i in 20:
		if boss_battle.attempt_flee(runner):
			blocked = false
	_check(blocked and not boss_battle.is_over, "vor Bossen gibt es kein Entkommen")
	_check(boss_battle.has_boss(), "has_boss erkennt den Boss")

func _test_weapon_training() -> void:
	print("Waffen-Training (Skillpunkte, DQ9-Stil):")
	var hero := HeroLibrary.create_hero("Lehrling", &"schwert_schild")
	_check(hero.skill_points == 0, "Level 1 startet ohne Skillpunkte")
	hero.gain_xp(10000)  # einige Level-Ups
	_check(hero.level > 1 and hero.skill_points
		== Combatant.skill_punkte_bis(hero.level),
		"+%d Skillpunkte pro Level-Up" % Combatant.SKILL_POINTS_PER_LEVEL)
	var konter := _block(&"tech_konter")
	_check(not BlockLibrary.is_unlocked(konter, hero.level, [], hero),
		"Waffen-Klotz ohne Training gesperrt (auch auf hohem Level)")
	_check(hero.invest_point(&"schwert", 4), "4 Punkte in Schwert investieren")
	_check(BlockLibrary.is_unlocked(konter, hero.level, [], hero),
		"Schwelle 3 schaltet Klingenwall frei")
	_check(not BlockLibrary.is_unlocked(_block(&"tech_entwaffnen"), hero.level, [], hero),
		"Schwelle 10 (Entwaffnen) bleibt gesperrt")
	_check(not hero.invest_point(&"axt", 9999),
		"mehr investieren als vorhanden geht nicht")
	_check(BlockLibrary.is_unlocked(_block(&"eff_protect"), 1, [&"eff_protect"], hero),
		"früher erforschter Schutzwall bleibt frei (Migration)")
	_check(BlockLibrary.tree_blocks(&"schwert").size() >= 10
		and BlockLibrary.tree_blocks(&"schild").size() >= 7,
		"jeder Baum hat viele Waffen-Klötze (Schwert %d, Schild %d)"
		% [BlockLibrary.tree_blocks(&"schwert").size(), BlockLibrary.tree_blocks(&"schild").size()])

	var restored := Combatant.from_dict(hero.to_dict())
	_check(restored.skill_points == hero.skill_points
		and restored.invested(&"schwert") == 4,
		"Training übersteht den Speicher-Rundweg")
	var old_data := hero.to_dict()
	old_data.erase("skill_points")
	old_data.erase("weapon_invest")
	var migrated := Combatant.from_dict(old_data)
	_check(migrated.skill_points
		== Combatant.skill_punkte_bis(migrated.level),
		"Altbestand bekommt Punkte rückwirkend gutgeschrieben")


func _test_weapon_element() -> void:
	print("Elemente auf Waffenangriffen:")
	var battle := _make_battle()
	var knight := HeroLibrary.create_hero("Flammenritter", &"schwert_schild")
	var foe := _fighter("Ziel", 3, false)
	var flame_slash := Skill.new()
	flame_slash.blocks.append(_block(&"src_weapon"))
	flame_slash.blocks.append(_block(&"elem_fire"))
	_check(flame_slash.is_valid(), "Waffennutzung + Feuer ist ein gültiger Skill")
	battle.start([knight] as Array[Combatant], [foe] as Array[Combatant])
	knight.reset_for_battle(true)
	knight.mp = 99
	battle.use_skill(knight, flame_slash, foe)
	_check(foe.has_status(Enums.Status.BURN),
		"Flammenklinge legt Brand-Stacks an (Element wirkt auf dem Waffenangriff)")


func _test_training_passives_and_rebirth() -> void:
	print("Trainings-Passive + Wiedergeburt (Endlos-Progression):")
	var hero := HeroLibrary.create_hero("Veteran", &"schwert_schild")
	hero.skill_points = 200
	var base_mult := hero.training_weapon_mult()
	_check(is_equal_approx(base_mult, 1.0), "ohne Training kein Schadensbonus")
	hero.invest_point(&"schwert", 7)
	_check(is_equal_approx(hero.training_weapon_mult(), 1.1),
		"Schwelle 7: +10% Waffenschaden mit geführtem Schwert")
	hero.invest_point(&"schwert", 15)  # 22 gesamt
	_check(is_equal_approx(hero.training_weapon_mult(), 1.2),
		"Schwelle 22: +20% gesamt")
	_check(hero.training_crit_bonus() == 5, "Schwelle 14: +5% Kritchance")
	var armor_before := hero.total_armor()
	hero.invest_point(&"schild", 7)
	_check(hero.training_armor_percent() == 5, "Schild-Schwelle 7: +5% Rüstung")
	hero.invest_point(&"schild", 43)  # 50 gesamt » +30%
	_check(hero.training_armor_percent() == 30 and hero.total_armor() > armor_before,
		"Rüstungs-Passive erhöhen die Gesamt-Rüstung prozentual")

	# Passive gelten nur mit passender Waffe in der Hand.
	var dagger_hero := HeroLibrary.create_hero("Falschhand", &"dolche")
	dagger_hero.skill_points = 50
	dagger_hero.invest_point(&"schwert", 22)
	_check(is_equal_approx(dagger_hero.training_weapon_mult(), 1.0),
		"Schwert-Passive wirken NICHT mit Dolchen")

	# Stab: Zauberkraft + MP-Ersparnis.
	var mage := HeroLibrary.create_hero("Weise", &"feuerstab")
	mage.skill_points = 50
	mage.invest_point(&"offensivstab", 14)
	_check(is_equal_approx(mage.training_spell_mult(), 1.1),
		"Offensivstab-Schwelle 7: +10% Zauberkraft")
	_check(mage.training_mp_percent() == 5, "Offensivstab-Schwelle 14: −5% MP-Kosten")

	# Bäume reichen bis 100 (12 Waffen-Klötze + 7 Passive beim Schwert).
	_check(BlockLibrary.tree_blocks(&"schwert").size() == 12
		and BlockLibrary.tree_blocks(&"schwert").back().tree_points == 100,
		"Schwert-Baum hat 12 Waffen-Klötze bis Schwelle 100")
	_check(BlockLibrary.passives_for(&"schwert").size() == 7,
		"7 Passiv-Boni pro Baum")

	# Wiedergeburt: Level zurück, Training bleibt.
	var elder := HeroLibrary.create_hero("Uralt", &"schwert_schild")
	elder.skill_points = 40
	elder.invest_point(&"schwert", 28)
	_check(not elder.can_rebirth(), "unter Level 100 keine Wiedergeburt")
	elder.level = Combatant.REBIRTH_LEVEL
	elder.stats.strength = 90
	_check(elder.can_rebirth() and elder.rebirth(), "ab Level 100 klappt sie")
	_check(elder.level == 1 and elder.stats.strength == 5,
		"Level und Stats sind zurückgesetzt")
	_check(elder.invested(&"schwert") == 28 and elder.skill_points == 12,
		"Waffen-Training und freie Punkte BLEIBEN")
	_check(elder.rebirths == 1, "Wiedergeburts-Zähler zählt")
	_check(elder.stat(&"luck") == roundi(5 * 1.1), "Wiedergeburt: +10 %% auf alle Werte (Glück 5 » %d)" % elder.stat(&"luck"))
	_check(Combatant.stat_points_for_level(50, 3) == Combatant.POINTS_PER_LEVEL,
		"Statuspunkte je Level bleiben 5 (der Bonus kommt prozentual)")
	_check(elder.skills.size() == 1
		and elder.equipment.has(Enums.EquipSlot.WEAPON),
		"Skills und Ausrüstung bleiben erhalten")
	var reloaded := Combatant.from_dict(elder.to_dict())
	_check(reloaded.rebirths == 1, "Wiedergeburt übersteht den Rundweg")

func _test_weapon_sets() -> void:
	print("Zweites Waffenset (freier Wechsel):")
	var hero := HeroLibrary.create_hero("Wechsler", &"schwert_schild")
	_check(not hero.has_second_weapon_set(), "Set B startet leer")
	hero.swap_weapon_set()  # auf leeres Set B — Hände frei zum Bestücken
	_check(hero.weapon_family() == &"" and hero.active_weapon_set == 1,
		"Wechsel auf leeres Set B entwaffnet (zum Bestücken)")
	hero.equip(ItemLibrary.make_item(&"bogen"))
	hero.equip(ItemLibrary.make_item(&"koecher"))
	hero.swap_weapon_set()
	_check(hero.weapon_family() == &"schwert" and hero.active_weapon_set == 0,
		"zurück auf Set A: Schwert & Schild wieder in der Hand")
	_check(hero.has_second_weapon_set(), "Set B (Bogen & Köcher) ist gemerkt")
	hero.swap_weapon_set()
	_check(hero.weapon_family() == &"bogen"
		and hero.equipment[Enums.EquipSlot.OFF_HAND].base.quiver,
		"Set B: Bogen & Köcher komplett in der Hand")
	var falken := Skill.new()
	falken.blocks.append(_block(&"src_weapon"))
	falken.blocks.append(_block(&"tech_duellstoss"))
	_check(not falken.usable_with_weapon(hero),
		"Schwert-Technik ist mit dem Bogen-Set gesperrt")
	hero.swap_weapon_set()
	_check(falken.usable_with_weapon(hero), "… und mit dem Schwert-Set wieder frei")
	var restored := Combatant.from_dict(hero.to_dict())
	_check(restored.has_second_weapon_set()
		and restored.weapon_set_b[Enums.EquipSlot.WEAPON].base.id == &"bogen",
		"Set B übersteht den Speicher-Rundweg")


func _test_new_ingredients() -> void:
	print("Neue Trainings-Zutaten (Blutung/Konter/Markieren/Riss/Wut/Echo/…):")
	var battle := _make_battle()
	var hero := HeroLibrary.create_hero("Prüfer", &"schwert_schild")
	var foe := _fighter("Ziel", 3, false, 5, 30)
	battle.start([hero] as Array[Combatant], [foe] as Array[Combatant])
	hero.reset_for_battle(true)
	hero.mp = 99

	# Blutung: Stacks aus dem Schaden, ticken wie Gift, kurierbar.
	var bleed_skill := Skill.new()
	bleed_skill.blocks.append(_block(&"src_weapon"))
	bleed_skill.blocks.append(_block(&"tech_blutung"))
	hero.equip(ItemLibrary.make_item(&"dolch"))  # Blutung ist Dolch-gebunden
	battle.use_skill(hero, bleed_skill, foe)
	_check(foe.has_status(Enums.Status.BLEED), "Blutung legt Stacks an")
	_check(Enums.Status.BLEED in Battle.CURABLE_STATUSES, "Blutung ist kurierbar")

	# Markiert: Ziel nimmt von allen mehr Schaden.
	foe.hp = foe.max_hp
	var plain := battle.preview_mitigated(hero, foe, 40.0, Enums.DamageAxis.MAGICAL)
	foe.add_status(Enums.Status.MARKED, 2, 25)
	var marked := battle.preview_mitigated(hero, foe, 40.0, Enums.DamageAxis.MAGICAL)
	_check(marked > plain, "Markiert erhöht den erlittenen Schaden (+25%)")

	# Rüstungsriss: senkt die effektive Rüstung prozentual.
	foe.armor = 20
	var armor_before := foe.total_armor()
	foe.add_status(Enums.Status.ARMOR_BREAK, 2, 40)
	_check(foe.total_armor() < armor_before, "Rüstungsriss senkt die Rüstung")

	# Konter-Haltung: physische Angreifer kassieren zurück.
	hero.add_status(Enums.Status.COUNTER, 2, 60)
	var foe_hp := foe.hp
	battle._deal_damage(foe, hero, 10.0, Enums.DamageAxis.PHYSICAL)
	_check(foe.hp < foe_hp, "Konter-Haltung schlägt zurück")

	# Besonderheiten (Rest siehe skillbau_selftest): Turmschild, Gnade.
	var tower := HeroLibrary.create_hero("Wall", &"schwert_schild")
	tower.equip(ItemLibrary.make_item(&"turmschild"))
	_check(tower.wields_tower_shield() and tower.weapon_damage() > 2,
		"Turmschild: Angriffe nutzen die Rüstung als Waffe")
	var priest := HeroLibrary.create_hero("Gnade", &"heiligstab")
	priest.take_damage(99999)
	_check(priest.hp == 1 and priest.mercy_used,
		"Gnade (Heiligstab): tödlicher Schaden lässt 1 HP übrig")
	priest.take_damage(99999)
	_check(not priest.is_alive(), "… aber nur einmal pro Kampf")

	# Erstschlag: handelt nächste Runde zuerst (trotz weniger Tempo).
	var slow_hero := _fighter("Langsam", 1, true)
	var fast_foe := _fighter("Flink", 20, false)
	var battle2 := _make_battle()
	battle2.start([slow_hero] as Array[Combatant], [fast_foe] as Array[Combatant])
	slow_hero.add_status(Enums.Status.FIRST_STRIKE, 1, 0)
	_check(battle2.next_turn() == slow_hero, "Erstschlag: der Langsame ist zuerst dran")
	_check(not slow_hero.has_status(Enums.Status.FIRST_STRIKE),
		"Erstschlag wird dabei verbraucht")

	# Echo: der Zauber wiederholt sich beim nächsten eigenen Zug.
	var mage := HeroLibrary.create_hero("Hallende", &"feuerstab")
	var dummy := _fighter("Puppe", 1, false, 5, 50)
	var battle3 := _make_battle()
	battle3.start([mage] as Array[Combatant], [dummy] as Array[Combatant])
	mage.reset_for_battle(true)
	mage.mp = 99
	var echo_skill := Skill.new()
	echo_skill.blocks.append(_block(&"src_spell"))
	echo_skill.blocks.append(_block(&"tech_echo"))
	battle3.use_skill(mage, echo_skill, dummy)
	var after_cast := dummy.hp
	battle3.next_turn()  # Puppe (AGI 1) … Reihenfolge egal:
	battle3.next_turn()  # spätestens jetzt war der Magier dran » Echo zündet
	_check(dummy.hp < after_cast, "Echo wiederholt den Zauber automatisch")

	# Überheilung: Überschuss der Heilig-Heilung wird zu Schild-HP.
	var healer := HeroLibrary.create_hero("Barmherz", &"heiligstab")
	var patient := _fighter("Patient", 5, true)
	var battle4 := _make_battle()
	battle4.start([healer, patient] as Array[Combatant],
		[_fighter("Nichts", 1, false)] as Array[Combatant])
	healer.reset_for_battle(true)
	healer.mp = 99
	healer.peak_level = 8  # 4 Klötze brauchen 4 Sockel (ab Level 8)
	patient.hp = patient.max_hp - 1  # fast voll » fette Überheilung
	var overheal := Skill.new()
	overheal.blocks.append(_block(&"src_spell"))
	overheal.blocks.append(_block(&"elem_holy"))
	overheal.blocks.append(_block(&"form_ally"))
	overheal.blocks.append(_block(&"tech_ueberheilung"))
	battle4.use_skill(healer, overheal, patient)
	_check(patient.has_status(Enums.Status.SHIELD),
		"Überheilung: Überschuss wird zu Schild-HP")


## Spieltest 2026-10-23 (Bericht 3): leere Runde, Zugvorschau, Tod durch
## Vergeltung, Gift-Anzeige.
func _test_spieltest3() -> void:
	print("Spieltest 3:")
	# Leere Runde: der LETZTE der Runde ist betäubt » Runde endet, keine
	# neue Runde ohne Befehlsphase.
	var battle := _make_battle()
	var schnell := _fighter("Schnell", 9, true)
	var langsam := _fighter("Langsam", 1, false)
	battle.start([schnell], [langsam])
	_check(battle.next_turn() == schnell, "Runde 1: der Schnelle zuerst")
	langsam.add_status(Enums.Status.STUN, 1, 0)
	var runde := battle.round_number
	_check(battle.next_turn(true) == null and battle.round_number == runde and battle.round_pending(),
		"übersprungener Letzter beendet die Runde, statt die nächste ohne Befehle zu starten")
	_check(battle.next_turn() == schnell and battle.round_number == runde + 1,
		"die nächste Runde beginnt erst mit dem nächsten Aufruf")

	# Zugvorschau: Wucht (−1) schiebt nach hinten, Kampfende = leer.
	var b2 := _make_battle()
	var held_a := _fighter("A", 9, true)
	var held_b := _fighter("B", 5, true)
	var feind := _fighter("F", 1, false)
	b2.start([held_a, held_b], [feind])
	var vorschau := b2.upcoming_turns(10, false, {held_a: -1})
	_check(vorschau.size() == 3 and vorschau[2] == held_a,
		"Vorschau: mit Wucht handelt der Schnelle zuletzt (%s)" % [vorschau.map(func(c): return c.display_name)])
	_check(b2.upcoming_turns(10, true).is_empty(), "Vorschau nur laufende Runde: vor Rundenbeginn leer")
	feind.hp = 0
	b2._check_battle_end()
	_check(b2.upcoming_turns(10).is_empty(), "nach Kampfende keine Zugfolge mehr")

	# Tod durch Vergeltung wird gemeldet.
	var b3 := _make_battle()
	var stachel := _fighter("Stachel", 5, true, 5, 50)
	var angreifer := _fighter("Fledermaus", 5, false, 30)
	b3.start([stachel], [angreifer])
	var zweiter := _fighter("Zweiter", 1, false)
	b3.enemies.append(zweiter)
	stachel.add_status(Enums.Status.THORNS, 3, 500)
	angreifer.hp = 1
	var zeilen: Array[String] = []
	b3.log_line.connect(func(t: String) -> void: zeilen.append(t))
	b3.basic_attack(angreifer, stachel)
	_check(not angreifer.is_alive() and zeilen.any(func(t: String) -> bool: return "Fledermaus wurde besiegt" in t),
		"Tod durch Vergeltung steht im Log")

	# Gift-Anzeige zeigt den gedeckelten Schaden pro Zug.
	var traeger := _fighter("Tank", 5, true, 5, 100)
	var eintrag := {"status": Enums.Status.POISON_DOT, "turns": -1, "potency": 500}
	var text := Battle.status_label(eintrag, traeger)
	_check("×500" in text and "/Zug" in text, "Gift zeigt gedeckelten Schaden pro Zug (%s)" % text)


## Spieltest 2026-10-23 (Bericht 4): Punkte füllen auf, Regeneration unter
## Brand, Log-Reihenfolge bei tödlicher Vergeltung.
func _test_spieltest4() -> void:
	print("Spieltest 4:")
	var held := _fighter("Held", 5, true)
	held.stat_points = 2
	held.hp = held.max_hp - 10
	var vorher_max := held.max_hp
	held.spend_stat_point(&"vitality")
	_check(held.max_hp > vorher_max and held.hp == held.max_hp - 10,
		"VIT verteilt: aktuelle HP steigen mit (%d/%d)" % [held.hp, held.max_hp])

	var battle := _make_battle()
	var brennend := _fighter("Brennend", 9, false)
	var anderer := _fighter("Anderer", 1, true)
	battle.start([anderer], [brennend])
	brennend.max_hp = 1000
	brennend.hp = 500
	brennend.add_status(Enums.Status.REGEN, 3, 20)
	brennend.add_status(Enums.Status.BURN, -1, 10)
	battle._process_turn_start(brennend)
	_check(brennend.hp == 490, "Regeneration heilt nicht, solange Brand tickt (HP %d)" % brennend.hp)

	var b2 := _make_battle()
	var stachel := _fighter("Stachel", 5, true, 5, 50)
	var angreifer := _fighter("Fledermaus", 5, false, 30)
	b2.start([stachel], [angreifer])
	stachel.add_status(Enums.Status.THORNS, 3, 500)
	angreifer.hp = 1
	var zeilen: Array[String] = []
	b2.log_line.connect(func(t: String) -> void: zeilen.append(t))
	b2.basic_attack(angreifer, stachel)
	var sieg := -1
	var treffer := -1
	for i in zeilen.size():
		if "Sieg!" in zeilen[i]:
			sieg = i
		if "Schaden an Stachel" in zeilen[i] or "» " in zeilen[i]:
			treffer = i
	_check(sieg > treffer and treffer >= 0, "„Sieg!“ steht nach dem auslösenden Treffer (%s)" % [zeilen])


## Spieltest 2026-10-24 (Bericht 5): Boss-Phasen, Erstschlag, erste Karten.
func _test_spieltest5() -> void:
	print("Spieltest 5:")
	var battle := _make_battle()
	var held := _fighter("Held", 5, true)
	var boss := _fighter("Boss", 1, false)
	boss.is_boss = true
	boss.boss_add_id = &"wolf"
	boss.max_hp = 1000
	boss.hp = 1000
	battle.start([held], [boss])
	battle.next_turn()  # Runde 1 beginnt
	boss.hp = 200  # 74 % » 20 % in einem Zug
	battle._update_boss_phases()
	var adds := battle.enemies.size() - 1
	_check(boss.boss_phase == 2, "nur Phase 2 in dieser Runde (Phase %d)" % boss.boss_phase)
	_check(adds >= 1, "Phase 2 ruft Begleiter")
	battle.round_number += 1
	battle._update_boss_phases()
	_check(boss.boss_phase == 3, "Phase 3 in der nächsten Runde")

	# Erstschlag nicht gegen einen jagenden Gegner, der sich noch umdreht.
	var gegner := {"pos": Vector2(0, 0), "kurs": Vector2(-1, 0), "jagd": false}
	_check(Anschleichen.ueberraschung(Vector2(20, 0), Vector2(-1, 0), gegner) == Battle.ERSTSCHLAG,
		"von hinten an einen ahnungslosen Gegner: Erstschlag")
	gegner["jagd"] = true
	_check(Anschleichen.ueberraschung(Vector2(20, 0), Vector2(-1, 0), gegner) != Battle.ERSTSCHLAG,
		"jagender Gegner: kein Erstschlag, auch wenn sein Kurs noch wegzeigt")

	# Erste Ebenen (Stufe 1–2): keine Eliten, auch wenn die Karte Merkmale trägt.
	var frueh: Array[int] = []
	for ebene in 30:
		if HauptDungeon.stufe(ebene) < EnemyFactory.ELITE_AB_STUFE:
			frueh.append(ebene)
	_check(frueh.has(0) and frueh.has(2), "der erste Abschnitt liegt unter der Elite-Schwelle (Ebenen-Index %s)" % [frueh])
	var eliten := 0
	var ohne_merkmale := true
	for s in 30:
		var ebene: int = frueh[s % frueh.size()]
		if DungeonGenerator.ist_boss_ebene(null, ebene):
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = 700 + s
		var karte := TestContent.haupt_karte(ebene)
		ohne_merkmale = ohne_merkmale and karte.modifier_ids.is_empty()
		karte.modifier_ids = EnemyLibrary.roll_modifiers(5, rng)
		for feind in EnemyFactory.make_encounter(karte, rng, false, ebene):
			if "[" in feind.display_name:
				eliten += 1
	_check(ohne_merkmale, "frühe Haupt-Ebenen tragen keine Merkmale")
	_check(eliten == 0, "Stufe 1–2: keine Elite-Gegner (%d gefunden)" % eliten)
	# Auch der Boss: kein Merkmal auf Stufe 1–2.
	var boss_elite := 0
	for s in 20:
		var rng2 := RandomNumberGenerator.new()
		rng2.seed = 900 + s
		var karte1 := TestContent.haupt_karte(2)
		karte1.modifier_ids = EnemyLibrary.roll_modifiers(5, rng2)
		if "[" in EnemyFactory.make_encounter(karte1, rng2, true, 2)[0].display_name:
			boss_elite += 1
	_check(boss_elite == 0, "Stufe 1: der Boss trägt kein Elite-Merkmal (%d gefunden)" % boss_elite)
	# Keine Flucht vor jedem Boss, auch ohne Mechaniken (Stufe 1–2).
	var rng4 := RandomNumberGenerator.new()
	rng4.seed = 11
	var boss1 := EnemyFactory.make_encounter(TestContent.haupt_karte(2), rng4, true, 2)
	var flieher := _fighter("Flieher", 1, true)
	var fluchtkampf := _make_battle()
	fluchtkampf.start([flieher] as Array[Combatant], boss1)
	_check(boss1[0].ist_bossgegner and fluchtkampf.has_boss(), "Stufe-1-Boss gilt als Boss-Kampf")
	_check(not fluchtkampf.attempt_flee(flieher), "Stufe-1-Boss: keine Flucht möglich")
	var rng3 := RandomNumberGenerator.new()
	rng3.seed = 5
	var karte2 := CardFactory.make_card(20, rng3)
	var tief := EnemyFactory.make_encounter(karte2, RandomNumberGenerator.new(), true, 1)[0].level
	var boss_ebene := EnemyFactory.make_encounter(karte2, RandomNumberGenerator.new(), true, 2)[0].level
	_check(tief == boss_ebene, "Boss auf der Boss-Ebene hat das Level der Ebenen seines Abschnitts (%d)" % boss_ebene)
	var abschnitt_ok := true
	for ebene in [2, 5, 29, 59, 149, 299]:
		var boss_karte := TestContent.haupt_karte(ebene)
		abschnitt_ok = abschnitt_ok and boss_karte.tier == TestContent.haupt_karte(ebene - 1).tier \
			and EnemyFactory.make_encounter(boss_karte, RandomNumberGenerator.new(), true, ebene)[0].level == boss_karte.tier
	_check(abschnitt_ok, "Haupt-Dungeon: ebenso, der Boss hat die Stufe der zwei Ebenen vor ihm")


## Abgewehrte Kontrolle und Ausweichen melden sich als eigenes Ereignis an die
## Bühne. Vorher stand beides nur im Log: an der Figur war nicht zu sehen,
## warum ein Zug nichts bewirkt hat.
func _test_widerstand_und_ausweichen() -> void:
	print("Widerstand und Ausweichen als Bühnen-Ereignis:")
	var battle := _make_battle()
	var held := _fighter("Held", 9, true)
	held.mp = 999
	var boss := _fighter("Boss", 1, false, 5, 60)
	boss.is_boss = true
	boss.kontroll_resistenz = 100000.0  # jede Kontrolle scheitert
	var opfer := _fighter("Opfer", 1, false, 5, 60)
	battle.start([held], [boss, opfer])
	var ereignisse: Array = []
	battle.effekt.connect(func(d: Dictionary) -> void: ereignisse.append(d))
	var arten := func(art: StringName) -> Array:
		return ereignisse.filter(func(d: Dictionary) -> bool: return d.get("art") == art)
	# Sichere Betäubung ohne Waffenbindung (die Technik verlangt sonst eine
	# stumpfe Waffe und würfelt mit 60 %).
	var stun: EffectBlock = _block(&"eff_stun").duplicate()
	stun.chance_percent = 100
	var ohne_waffe: Array[StringName] = []
	stun.weapon_families = ohne_waffe
	var hieb := Skill.new()
	hieb.display_name = "Betäubungshieb"
	hieb.blocks = [_block(&"src_weapon"), stun]
	battle.use_skill(held, hieb, boss)
	var abgewehrt: Array = arten.call(&"widerstand")
	_check(abgewehrt.size() == 1 and abgewehrt[0].get("an") == boss and abgewehrt[0].get("von") == held
		and int(abgewehrt[0].get("status", -1)) == Enums.Status.STUN,
		"abgewehrte Betäubung: genau ein Ereignis „widerstand“ am Ziel (%d)" % abgewehrt.size())
	_check(not boss.has_status(Enums.Status.STUN) and arten.call(&"status").is_empty(),
		"die abgewehrte Betäubung liegt nicht an und meldet keinen Zustand")
	ereignisse.clear()
	battle.use_skill(held, hieb, opfer)
	var angelegt: Array = arten.call(&"status")
	_check(opfer.has_status(Enums.Status.STUN) and arten.call(&"widerstand").is_empty()
		and angelegt.size() == 1 and int(angelegt[0].get("status", -1)) == Enums.Status.STUN,
		"gelungene Betäubung: ein Zustands-Ereignis, kein Widerstand")

	# Flatterhaft: ein ausgewichener Hieb hat keine Schadenszahl — an ihrer
	# Stelle steht genau ein Ereignis „ausweichen“.
	var kampf := _make_battle()
	var schlaeger := _fighter("Schläger", 9, true)
	var flatter := _fighter("Flatter", 1, false, 5, 400)
	flatter.eigenheit = &"flatterhaft"
	kampf.start([schlaeger], [flatter])
	var folge: Array = []
	kampf.effekt.connect(func(d: Dictionary) -> void: folge.append(d))
	var ausgewichen := 0
	var getroffen := 0
	var stimmig := true
	for i in 40:
		folge.clear()
		var hp := flatter.hp
		kampf.basic_attack(schlaeger, flatter)
		var ausweichen: Array = folge.filter(func(d: Dictionary) -> bool: return d.get("art") == &"ausweichen")
		var zahlen: Array = folge.filter(func(d: Dictionary) -> bool: return d.get("art") == &"zahl")
		if flatter.hp == hp:
			ausgewichen += 1
			if ausweichen.size() != 1 or not zahlen.is_empty() or ausweichen[0].get("an") != flatter \
					or ausweichen[0].get("von") != schlaeger:
				stimmig = false
			# Reihenfolge für die Bühne: erst der Hieb, dann das Ausweichen.
			if folge.is_empty() or folge[0].get("art") != &"waffe" or folge[folge.size() - 1].get("art") != &"ausweichen":
				stimmig = false
		else:
			getroffen += 1
			if not ausweichen.is_empty() or zahlen.size() != 1:
				stimmig = false
	_check(ausgewichen > 0 and getroffen > 0 and stimmig,
		"flatterhaft: jeder ausgewichene Hieb meldet „ausweichen“ statt einer Zahl (%d ausgewichen, %d getroffen)"
		% [ausgewichen, getroffen])


## Verteidigen meldet sich an der Bühne: genau ein Zustands-Ereignis am
## Verteidiger selbst. Vorher gab es nur den Status und eine Logzeile — der
## Befehl blieb an der Figur stumm.
func _test_verteidigen_ereignis() -> void:
	print("Verteidigen als Bühnen-Ereignis:")
	var battle := _make_battle()
	var held := _fighter("Held", 9, true)
	var gegner := _fighter("Gegner", 1, false, 5, 60)
	battle.start([held], [gegner])
	var ereignisse: Array = []
	battle.effekt.connect(func(d: Dictionary) -> void: ereignisse.append(d))
	battle.defend(held)
	_check(held.has_status(Enums.Status.GUARD) and ereignisse.size() == 1
		and ereignisse[0].get("art") == &"status" and int(ereignisse[0].get("status", -1)) == Enums.Status.GUARD
		and ereignisse[0].get("von") == held and ereignisse[0].get("an") == held,
		"Verteidigen: genau ein Ereignis „status“ (Verteidigt) am Verteidiger selbst (%d)" % ereignisse.size())
	ereignisse.clear()
	battle.is_over = true
	battle.defend(held)
	_check(ereignisse.is_empty(), "nach dem Kampfende meldet Verteidigen nichts mehr")


func _schriften(ebene: Control) -> Array:
	var texte: Array = []
	for kind in ebene.get_children():
		if kind is Label:
			texte.append((kind as Label).text)
	return texte


func _schrift_oben(ebene: Control, text: String) -> float:
	for kind in ebene.get_children():
		if kind is Label and (kind as Label).text == text:
			return (kind as Label).global_position.y
	return INF


func _ebene_leeren(ebene: Control) -> void:
	for kind in ebene.get_children():
		ebene.remove_child(kind)
		kind.free()


## Treffer-Schritte der Bühne (KampfEffekte.in_schritte): Reine Schrift
## (Zustand, Widerstand) bleibt im Schritt ihres Treffers — ein Flächentreffer
## trifft weiter alle Ziele gleichzeitig, auch wenn jedes dabei einen Zustand
## bekommt. Ein ausgewichener Hieb zählt wie ein Treffer: Der nächste Hieb auf
## dasselbe Ziel ist ein eigener Schritt.
func _test_treffer_schritte() -> void:
	print("Treffer-Schritte (Bühnen-Effekte):")
	var ke: GDScript = load("res://scripts/stil3d/kampf_effekte.gd")  # Skript erst zur Laufzeit
	var dunkel: Array = []
	var stumpf: Array = []
	for ziel in [2, 3, 4]:
		dunkel.append_array([{"art": &"element", "von": 1, "an": ziel, "element": Enums.Element.DARK},
			{"art": &"zahl", "von": 1, "an": ziel, "wert": 9},
			{"art": &"zustand", "von": 1, "an": ziel, "status": Enums.Status.CURSED}])
		stumpf.append_array([{"art": &"waffe", "von": 1, "an": ziel, "fern": false},
			{"art": &"zahl", "von": 1, "an": ziel, "wert": 9},
			{"art": &"zustand", "von": 1, "an": ziel, "status": Enums.Status.STUN}])
	_check(ke.in_schritte(dunkel).size() == 1,
		"Dunkel-Fläche auf drei Ziele mit Fluch: ein Schritt (%d)" % ke.in_schritte(dunkel).size())
	_check(ke.in_schritte(stumpf).size() == 1,
		"stumpfer Flächenhieb mit Wucht-Betäubung: ein Schritt (%d)" % ke.in_schritte(stumpf).size())
	# Koop-Gast: dieselbe Folge als JSON (Art als Text).
	var netz: Array = JSON.parse_string(JSON.stringify(dunkel))
	_check(ke.in_schritte(netz).size() == 1, "dieselbe Dunkel-Fläche beim Gast: ein Schritt (%d)" % ke.in_schritte(netz).size())
	var einzel: Array = [{"art": &"waffe", "von": 1, "an": 2, "fern": false}, {"art": &"zahl", "von": 1, "an": 2, "wert": 9},
		{"art": &"zustand", "von": 1, "an": 2, "status": Enums.Status.STUN}]
	var abgewehrt: Array = [{"art": &"waffe", "von": 1, "an": 2, "fern": false}, {"art": &"zahl", "von": 1, "an": 2, "wert": 9},
		{"art": &"widerstand", "von": 1, "an": 2, "status": Enums.Status.STUN}]
	_check(ke.in_schritte(einzel).size() == 1 and ke.in_schritte(abgewehrt).size() == 1,
		"Einzeltreffer mit Zustand oder Widerstand: ein Schritt (%d, %d)"
		% [ke.in_schritte(einzel).size(), ke.in_schritte(abgewehrt).size()])
	# Gegenproben: Mehrfachtreffer bleiben Treffer für Treffer sichtbar.
	var doppelt: Array = einzel + [{"art": &"waffe", "von": 1, "an": 2, "fern": false},
		{"art": &"zahl", "von": 1, "an": 2, "wert": 9}]
	var schritte: Array = ke.in_schritte(doppelt)
	_check(schritte.size() == 2 and (schritte[0] as Array).size() == 3 and (schritte[1] as Array).size() == 2,
		"zwei Hiebe auf dasselbe Ziel, Zustand dazwischen: zwei Schritte, die Schrift beim ersten (%d)" % schritte.size())
	var leiden: Array = [einzel[0], einzel[1], {"art": &"status", "von": 1, "an": 2, "status": Enums.Status.WEAKEN}]
	_check(ke.in_schritte(leiden).size() == 2,
		"ein Zustand mit eigenem Einschlag (Ring, Funken) folgt weiter einen Schritt nach dem Treffer (%d)"
		% ke.in_schritte(leiden).size())
	var ausgewichen: Array = [{"art": &"waffe", "von": 1, "an": 2, "fern": false}, {"art": &"ausweichen", "von": 1, "an": 2},
		{"art": &"waffe", "von": 1, "an": 2, "fern": false}, {"art": &"zahl", "von": 1, "an": 2, "wert": 9}]
	var zweimal: Array = [ausgewichen[0], ausgewichen[1], ausgewichen[0], ausgewichen[1]]
	_check(ke.in_schritte(ausgewichen).size() == 2 and ke.in_schritte(zweimal).size() == 2,
		"Doppelhieb, dem das Ziel ausweicht: jeder Hieb ein eigener Schritt (%d, %d)"
		% [ke.in_schritte(ausgewichen).size(), ke.in_schritte(zweimal).size()])


## Schadenszahlen (KampfEffekte.zahl_stil, zahlen_merkmale): Die Farbe nennt
## die Art des Treffers (Element, Magie, Waffe), ein kritischer Treffer ist
## größer und trägt ein „!“, Heilung ist grün mit „+“ und eigener Kontur.
## Vorher hatten alle Zahlen dieselbe helle Farbe, die Größe hing nur am Wert.
func _test_zahlen_stil() -> void:
	print("Schadenszahlen (Bühnen-Effekte):")
	Loc.set_language("de")
	var ke: GDScript = load("res://scripts/stil3d/kampf_effekte.gd")  # Skript erst zur Laufzeit
	var waffe: Dictionary = ke.zahl_stil(48)
	_check(waffe["text"] == "48" and not waffe["krit"], "Waffentreffer: die bloße Zahl (%s)" % waffe["text"])
	var farben := {}
	var lesbar := true
	for element in Stil3D.ELEMENT_FARBEN:
		var stil: Dictionary = ke.zahl_stil(48, {"element": element})
		var farbe: Color = stil["farbe"]
		var grund: Color = Stil3D.ELEMENT_FARBEN[element]
		farben[farbe.to_html()] = true
		# Aufgehellt: heller als die Effektfarbe, im selben Farbton, hell genug als Schrift.
		lesbar = lesbar and farbe != waffe["farbe"] and farbe.get_luminance() > grund.get_luminance() \
			and farbe.get_luminance() >= 0.5 and absf(farbe.h - grund.h) < 0.02 and stil["groesse"] == waffe["groesse"]
	_check(farben.size() == Stil3D.ELEMENT_FARBEN.size() and lesbar,
		"jedes Element färbt seine Zahl in der eigenen, aufgehellten Farbe (%d Farben)" % farben.size())
	var magie: Dictionary = ke.zahl_stil(48, {"magie": true})
	var blutung: Dictionary = ke.zahl_stil(48, {"blutung": true})
	_check(magie["farbe"] != waffe["farbe"] and blutung["farbe"] != waffe["farbe"] and magie["farbe"] != blutung["farbe"],
		"Magie ohne Element und Blutung haben eigene Farben")
	var feuer: Dictionary = ke.zahl_stil(136, {"element": Enums.Element.FIRE})
	var feuer_krit: Dictionary = ke.zahl_stil(136, {"element": Enums.Element.FIRE, "krit": true})
	var krit: Dictionary = ke.zahl_stil(48, {"krit": true})
	_check(krit["text"] == "48!" and int(krit["groesse"]) > int(waffe["groesse"]) and krit["krit"]
		and feuer_krit["text"] == "136!" and int(feuer_krit["groesse"]) > int(feuer["groesse"])
		and feuer_krit["farbe"] == feuer["farbe"],
		"kritisch: größer und mit Ausrufezeichen, die Farbe bleibt die des Treffers (%s, %d > %d px)"
		% [feuer_krit["text"], feuer_krit["groesse"], feuer["groesse"]])
	_check(int(feuer["groesse"]) > int(waffe["groesse"]), "dreistellige Zahlen bleiben größer als zweistellige")
	var heilung: Dictionary = ke.zahl_stil(64, {"heilt": true})
	var gift: Dictionary = ke.zahl_stil(64, {"element": Enums.Element.POISON})
	_check(heilung["text"] == "+64" and heilung["farbe"] == Stil3D.PAL["ui_gut"]
		and heilung["kontur"] != gift["kontur"] and heilung["farbe"] != gift["farbe"]
		and gift["kontur"] == waffe["kontur"] and gift["text"] == "64",
		"Heilung: grün mit „+“ und eigener Kontur — auch neben einem Gift-Treffer zu unterscheiden")
	var gesamt: Dictionary = ke.zahl_stil(200, {"gesamt": true, "krit": true})
	_check(gesamt["text"] == "Gesamt 200" and gesamt["farbe"] == Stil3D.PAL["gold"]
		and int(gesamt["groesse"]) >= int(feuer["groesse"]), "die Gesamtzahl bleibt golden (%s)" % gesamt["text"])
	# Vor heller wie dunkler Halle lesbar: dunkle Kontur und weicher Schatten.
	var label: Label = ke.zahl_label(feuer_krit)
	_check(label.text == "136!" and label.get_theme_constant("outline_size") >= 7
		and label.get_theme_color("font_outline_color").get_luminance() < 0.2
		and label.has_theme_color_override("font_shadow_color") and label.get_theme_constant("shadow_outline_size") > 0
		and label.get_theme_color("font_color") == feuer_krit["farbe"],
		"Zahl mit dunkler Kontur und Schatten (lesbar vor heller und dunkler Halle)")
	label.free()

	# Die Merkmale kommen aus der Ereignisfolge des Kampfs: Art des Treffers,
	# dann bei einem kritischen "krit", zuletzt die Zahl.
	var folge := func() -> Array:
		return [
			{"art": &"element", "von": 1, "an": 2, "element": Enums.Element.FIRE, "faktor": 1.0},
			{"art": &"krit", "von": 1, "an": 2}, {"art": &"zahl", "von": 1, "an": 2, "wert": 136},
			{"art": &"waffe", "von": 1, "an": 3, "fern": false}, {"art": &"zahl", "von": 1, "an": 3, "wert": 20},
			{"art": &"magie", "von": 1, "an": 4}, {"art": &"krit", "von": 1, "an": 4, "schwach": true},
			{"art": &"zahl", "von": 1, "an": 4, "wert": 30},
			{"art": &"zahl", "von": 1, "an": 1, "wert": 5},
			{"art": &"waffe", "von": 1, "an": 2, "fern": false}, {"art": &"zahl", "von": 1, "an": 2, "wert": 9},
			{"art": &"element", "von": 1, "an": 5, "element": Enums.Element.HOLY, "heilt": true},
			{"art": &"zahl", "von": 1, "an": 5, "wert": 7},
		]
	var pruefen := func(e: Array) -> bool:
		return int(e[2].get("element", -1)) == Enums.Element.FIRE and e[2].get("krit", false) \
			and not e[4].has("element") and not e[4].has("krit") and not e[4].has("magie") \
			and e[7].get("magie", false) and not e[7].has("krit") \
			and not e[8].has("element") and not e[8].has("krit") \
			and not e[10].has("element") and not e[10].has("krit") \
			and not e[12].has("element")
	var lokal: Array = folge.call()
	ke.zahlen_merkmale(lokal)
	_check(pruefen.call(lokal),
		"Feuer kritisch, Waffe, Magie mit „Schwachstelle“ (kein Krit), Rückschlag, zweiter Hieb: jede Zahl trägt nur ihre Merkmale")
	_check(ke.zahl_stil(136, lokal[2])["text"] == "136!" and ke.zahl_stil(136, lokal[2])["farbe"] == feuer["farbe"]
		and ke.zahl_stil(20, lokal[4]) == ke.zahl_stil(20), "die Zahl des Feuer-Krits erscheint feuerfarben mit „!“")
	# Koop-Gast: dieselbe Folge als JSON (Art als Text, Zahlen als Kommazahl).
	var netz: Array = JSON.parse_string(JSON.stringify(folge.call()))
	ke.zahlen_merkmale(netz)
	_check(pruefen.call(netz) and ke.zahl_stil(136, netz[2]) == ke.zahl_stil(136, lokal[2]),
		"Gast: dieselben Farben und Größen aus den Netz-Ereignissen")
	_check(ke.dot_merkmale({"art": &"dot", "element": Enums.Element.POISON}) == {"element": Enums.Element.POISON}
		and ke.dot_merkmale({"art": &"dot", "element": -1}) == {"blutung": true},
		"Brand/Gift ticken in ihrer Elementfarbe, Blutung in Blutrot")
	# Feuer und Gift treffen seit der Teilung auch direkt: die Zahl des echten
	# Treffers erscheint in der Elementfarbe.
	for element_id: StringName in [&"elem_fire", &"elem_poison"]:
		var element: Enums.Element = (_block(element_id) as ElementBlock).element
		var kampf := _make_battle()
		var zauberer := _fighter("Zauberer", 5, true)
		zauberer.innate_spell_damage = 40
		zauberer.mp = 99
		var ziel := _fighter("Ziel", 1, false)
		kampf.start([zauberer] as Array[Combatant], [ziel] as Array[Combatant])
		var echte: Array = []
		kampf.effekt.connect(func(d: Dictionary) -> void: echte.append(d))
		var zauber := Skill.new()
		zauber.blocks = [_block(&"src_spell"), _block(element_id)]
		var hp_vorher := ziel.hp
		kampf.use_skill(zauberer, zauber, ziel)
		ke.zahlen_merkmale(echte)
		var zahlen := echte.filter(func(d: Dictionary) -> bool: return d.get("art") == &"zahl")
		_check(zahlen.size() == 1 and int(zahlen[0]["wert"]) == hp_vorher - ziel.hp and hp_vorher > ziel.hp
			and ke.zahl_stil(int(zahlen[0]["wert"]), zahlen[0])["farbe"]
				== ke.zahl_stil(int(zahlen[0]["wert"]), {"element": element})["farbe"],
			"%s: der Direktschaden des Zaubers erscheint in der Elementfarbe (%d)"
			% [(_block(element_id) as ElementBlock).display_name, hp_vorher - ziel.hp])


## Schrift an der Figur im Moment des Geschehens: Name eines angelegten
## Leidens, „widersteht“, „ausgewichen“ — auch beim Koop-Gast, bei dem die
## Ereignisse mit Text-Art und Netz-IDs ankommen.
func _test_schrift_rueckmeldung() -> void:
	print("Schrift-Rückmeldung an der Figur (Bühnen-Effekte):")
	Loc.set_language("de")
	var waechter := FehlerWaechter.anmelden()
	var buehne = load("res://scripts/stil3d/kampf_buehne_3d.gd").new()  # untypisiert: Skript erst zur Laufzeit
	root.add_child(buehne)
	buehne.aufbauen()
	var ui := Control.new()
	ui.size = Vector2(1280, 720)
	root.add_child(ui)
	var platz := Control.new()
	platz.position = Vector2(600, 300)
	platz.size = Vector2(100, 100)
	ui.add_child(platz)
	buehne.anmelden(2, platz, FigurenBau.truhe(), func() -> bool: return true)
	var ebene := Control.new()
	ui.add_child(ebene)
	var effekte = buehne.effekte
	effekte.ui = ebene
	var figur := {"welt": KampfHalle.MITTE, "schluessel": 2}
	var karte := {"rect": Rect2(100, 500, 140, 160)}

	_check(effekte._hat_popup({"art": &"status", "status": Enums.Status.STUN})
		and effekte._hat_popup({"art": &"status", "status": Enums.Status.WEAKEN})
		and effekte._hat_popup({"art": &"status", "status": Enums.Status.SCHWEIGEN})
		and effekte._hat_popup({"art": &"zustand", "status": Enums.Status.CURSED}),
		"ein angelegtes Leiden (Betäubt, Geschwächt, Verstummt, Verflucht) bekommt seine Schrift")
	_check(not effekte._hat_popup({"art": &"status", "status": Enums.Status.ATK_UP})
		and not effekte._hat_popup({"art": &"status", "status": Enums.Status.CLEANSE})
		and not effekte._hat_popup({"art": &"status", "status": Enums.Status.PROTECT})
		and effekte._hat_popup({"art": &"status", "status": Enums.Status.SHIELD, "schild": 12}),
		"Stärkungen und Reinigung bleiben ohne Namens-Schrift, der Schildwert bleibt")
	_check(effekte._hat_popup({"art": &"widerstand"}) and effekte._hat_popup({"art": &"ausweichen"}),
		"Widerstand und Ausweichen bekommen ihre Schrift")

	effekte._einschlag({"art": &"status", "status": Enums.Status.STUN}, figur)
	effekte._einschlag({"art": &"widerstand", "status": Enums.Status.STUN}, figur)
	effekte._einschlag({"art": &"ausweichen"}, figur)
	effekte._einschlag({"art": &"status", "status": Enums.Status.ATK_UP}, figur)
	_check(_schriften(ebene) == ["Betäubt", "widersteht", "ausgewichen"],
		"Schrift an der Figur: %s" % str(_schriften(ebene)))
	_ebene_leeren(ebene)
	Loc.set_language("en")
	effekte._einschlag({"art": &"zustand", "status": Enums.Status.CURSED}, figur)
	effekte._einschlag({"art": &"widerstand"}, figur)
	effekte._einschlag({"art": &"ausweichen"}, figur)
	_check(_schriften(ebene) == ["Cursed", "resists", "dodged"], "englisch: %s" % str(_schriften(ebene)))
	Loc.set_language("de")
	_ebene_leeren(ebene)

	# Auf einer Party-Karte ist ein reines Schrift-Ereignis nur Schrift (kein
	# Funkenregen, kein Aufblitzen wie bei einem Treffer).
	effekte._einschlag({"art": &"zustand", "status": Enums.Status.STUN}, karte)
	_check(_schriften(ebene) == ["Betäubt"] and ebene.get_child_count() == 1,
		"Karte: nur die Schrift „Betäubt“ (%d Knoten)" % ebene.get_child_count())
	_ebene_leeren(ebene)

	# Verteidigen auf einer Party-Karte: ein Schild blendet auf und die Karte
	# leuchtet — kein Funkenregen wie bei einem Treffer, keine Schrift.
	effekte._einschlag({"art": &"status", "status": Enums.Status.GUARD}, karte)
	var schilde: Array = ebene.get_children().filter(func(k: Node) -> bool:
		return k.get_child_count() > 0 and k.get_child(0) is Polygon2D)
	var funken: Array = ebene.get_children().filter(func(k: Node) -> bool: return k is CPUParticles2D)
	_check(schilde.size() == 1 and funken.is_empty() and _schriften(ebene).is_empty()
		and not effekte._hat_popup({"art": &"status", "status": Enums.Status.GUARD}),
		"Verteidigen auf der Karte: ein Schild-Zeichen, keine Funken, keine Schrift (%d Knoten)" % ebene.get_child_count())
	_ebene_leeren(ebene)
	effekte._einschlag({"art": &"status", "status": Enums.Status.ATK_UP}, karte)
	_check(ebene.get_children().filter(func(k: Node) -> bool: return k is CPUParticles2D).size() == 1,
		"andere Zustände auf der Karte behalten ihre Funken")
	_ebene_leeren(ebene)

	# Der Hieb, dem das Ziel ausweicht, trifft nicht: kein Rückstoß.
	var folge: Array = [
		{"art": &"waffe", "von": 1, "an": 2, "fern": false}, {"art": &"zahl", "von": 1, "an": 2, "wert": 7},
		{"art": &"waffe", "von": 1, "an": 2, "fern": false}, {"art": &"ausweichen", "von": 1, "an": 2},
		{"art": &"waffe", "von": 1, "an": 3, "fern": false},
	]
	effekte.verfehlte_markieren(folge)
	_check(not folge[0].get("verfehlt", false) and folge[2].get("verfehlt", false)
		and not folge[4].get("verfehlt", false), "nur der ausgewichene Hieb gilt als verfehlt")
	buehne._eintraege[2]["treffer_t"] = -1.0
	# Er leuchtet auch nicht auf (Licht-Pool der Effekte).
	var lichter: Array = effekte._lichter
	var hell := func() -> int:
		return lichter.filter(func(licht: OmniLight3D) -> bool: return licht.light_energy > 0.0).size()
	var dunkel := func() -> void:
		for licht: OmniLight3D in lichter:
			licht.light_energy = 0.0
	dunkel.call()
	effekte._einschlag(folge[2], figur)
	_check(float(buehne._eintraege[2]["treffer_t"]) < 0.0, "ein Hieb ins Leere stößt die Figur nicht zurück")
	_check(not lichter.is_empty() and hell.call() == 0, "ein Hieb ins Leere lässt die Figur nicht aufleuchten (%d Lichter an)" % hell.call())
	effekte._einschlag(folge[0], figur)
	_check(float(buehne._eintraege[2]["treffer_t"]) == 0.0, "ein echter Treffer stößt sie weiter zurück")
	_check(hell.call() == 1, "ein echter Hieb leuchtet auf (%d Lichter an)" % hell.call())
	dunkel.call()
	effekte._einschlag({"art": &"waffe", "von": 1, "an": 2, "fern": true}, figur)
	_check(hell.call() == 1, "ein Treffer aus der Ferne leuchtet auf (%d Lichter an)" % hell.call())

	# Stufen: Schrift aus einem späteren Schritt (ein Zustand mit eigenem
	# Einschlag) setzt sich über die Popups, die für dieses Ziel schon stehen.
	var gezeigt := {}
	var krit_stufe: int = effekte._popup_stufe({"art": &"krit", "an": 2}, {}, gezeigt)
	var schritt := {}
	var widerstand_stufe: int = effekte._popup_stufe({"art": &"widerstand", "an": 2}, schritt, gezeigt)
	var danach: int = effekte._popup_stufe({"art": &"krit", "an": 2}, schritt, gezeigt)
	_check(krit_stufe == 0 and widerstand_stufe == 1 and danach == 2,
		"Schrift rückt über das Popup des Treffers davor (%d/%d/%d)" % [krit_stufe, widerstand_stufe, danach])
	_check(effekte._popup_stufe({"art": &"krit", "an": 2}, {}, gezeigt) == 0
		and effekte._popup_stufe({"art": &"widerstand", "an": 3}, {}, gezeigt) == 0,
		"Treffer-Popups späterer Schritte und andere Ziele bleiben auf ihrer Stufe")

	# Koop-Gast: die Ereignisse reisen als JSON (Net) — Art als Text,
	# Kämpfer als Netz-ID, alle Zahlen als Kommazahl.
	_ebene_leeren(ebene)
	var gesendet: Array = [
		{"art": "block", "von": 1, "an": 2}, {"art": "zahl", "von": 1, "an": 2, "wert": 9},
		{"art": "widerstand", "von": 1, "an": 2, "status": Enums.Status.STUN},
		{"art": "waffe", "von": 1, "an": 2, "fern": false}, {"art": "ausweichen", "von": 1, "an": 2},
		{"art": "status", "von": 1, "an": 2, "status": Enums.Status.WEAKEN},
		{"art": "zustand", "von": 2, "an": 1, "status": Enums.Status.STUN},
		{"art": "status", "von": 1, "an": 1, "status": Enums.Status.ATK_UP},
	]
	var netz: Array = JSON.parse_string(JSON.stringify(gesendet))
	var ort_fuer := func(id: Variant) -> Variant:
		return figur if int(id) == 2 else karte
	# Die Schrift bleibt stehen, wo sie erscheint (ihr Aufsteigen ruht): Nach
	# „widersteht“ laufen noch zwei Schritte, gemessen wird die Stelle selbst.
	ebene.process_mode = Node.PROCESS_MODE_DISABLED
	await effekte.abspielen(netz, ort_fuer)
	var texte := _schriften(ebene)
	_check(texte.has("widersteht") and texte.has("ausgewichen") and texte.has("Geschwächt")
		and texte.has("Betäubt") and not texte.has("Gestärkt"),
		"Gast: die neuen Ereignisse kommen als Schrift an (%s)" % str(texte))
	_check(netz[3].get("verfehlt", false), "Gast: der ausgewichene Hieb ist als verfehlt erkannt")
	# „widersteht“ steht im Schritt von „Block!“: eine Stufe (30 px) höher
	# als dieselbe Schrift ohne Popup davor.
	var oben := _schrift_oben(ebene, "widersteht")
	_ebene_leeren(ebene)
	effekte._einschlag({"art": &"widerstand"}, figur)
	var grund := _schrift_oben(ebene, "widersteht")
	_check(absf(grund - oben - 30.0) < 1.0,
		"Gast: „widersteht“ steht eine Stufe über dem Popup des Treffers (%.0f px höher)" % (grund - oben))
	failures += waechter.fehler_melden()
	buehne.queue_free()
	ui.queue_free()


## Hiebe durch die Lücke der Rüstung melden sich (wie Element-Schwächen).
func _test_ruestungsluecke() -> void:
	print("Rüstungslücke:")
	var held := _fighter("Held", 10, true)
	var ziel := _fighter("Panzer", 5, false, 5, 40)
	ziel.armor = 60
	ziel.natur_klasse = Enums.ArmorClass.PLATE
	var kampf := _make_battle()
	kampf.start([held], [ziel])
	var luecke := ziel.ruestungs_luecke(held.level)
	_check(not luecke.is_empty() and luecke.size() < 3, "Platte hat eine Lücke (%s)" % [luecke])
	var treffer: Array = []
	kampf.effekt.connect(func(d: Dictionary) -> void:
		if d.get("art") == &"luecke":
			treffer.append(d))
	var durch: Array[Enums.PhysicalSubtype] = [luecke[0]]
	kampf._deal_damage(held, ziel, 20.0, Enums.DamageAxis.PHYSICAL, durch)
	_check(treffer.size() == 1 and treffer[0].get("an") == ziel, "Hieb durch die Lücke: ein Ereignis")
	for art in [Enums.PhysicalSubtype.SLASH, Enums.PhysicalSubtype.PIERCE, Enums.PhysicalSubtype.BLUNT]:
		if not art in luecke:
			treffer.clear()
			var daneben: Array[Enums.PhysicalSubtype] = [art]
			kampf._deal_damage(held, ziel, 20.0, Enums.DamageAxis.PHYSICAL, daneben)
			_check(treffer.is_empty(), "Hieb auf die Panzerung: kein Ereignis")
			break
	ziel.armor = 0
	_check(ziel.ruestungs_luecke(held.level).is_empty(), "ohne Rüstung keine Lücke")
