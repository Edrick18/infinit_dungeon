extends RefCounted
## Prüfung der Kampfregel „Zwei Arme“ (scripts/combat/bossregeln/torwaechter.gd),
## gerufen vom grosse_bosse_selftest (t).

const ID := &"torwaechter"
const Regel := preload("res://scripts/combat/bossregeln/torwaechter.gd")


func pruefe(t) -> void:
	_test_aufbau(t)
	_test_schutz(t)
	_test_standfestigkeit(t)
	_test_schlagarm(t)
	_test_provokation(t)
	_test_aufladung(t)
	_test_nachwachsen(t)
	_test_taumeln(t)
	_test_kampfende(t)
	_test_ein_held(t)
	_test_sim(t)


# --- Hilfen ---------------------------------------------------------------------------

func _arm(b: Battle, gestalt: StringName) -> Combatant:
	for g in b.enemies:
		if g.boss_figur == gestalt:
			return g
	return null


## Lässt einen Gegner fallen, wie nach einem tödlichen Treffer.
func _faellen(b: Battle, wer: Combatant) -> void:
	wer.hp = 0
	b._check_battle_end()


func _leben(liste: Array[Combatant]) -> int:
	var summe := 0
	for c in liste:
		summe += c.hp
	return summe


## Schreibt jeden Schlag eines Arms mit: [Gestalt, getroffener Held].
func _schlaege_mitschreiben(b: Battle) -> Array:
	var schlaege: Array = []
	b.effekt.connect(func(daten: Dictionary) -> void:
		var von: Combatant = daten["von"]
		if daten["art"] == &"waffe" and von != null and von.boss_figur in [&"schildarm", &"schlagarm"]:
			schlaege.append([von.boss_figur, daten["an"]]))
	return schlaege


# --- Prüfungen ------------------------------------------------------------------------

func _test_aufbau(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var boss := b.enemies[0]
	var schild := _arm(b, &"schildarm")
	var schlag := _arm(b, &"schlagarm")
	t.pruefe(b.enemies.size() == 3 and schild != null and schlag != null, "Körper mit zwei Armen")
	if schild == null or schlag == null:
		return
	t.pruefe(schild.display_name == Loc.pick("Schildarm", "Shield Arm")
		and schlag.display_name == Loc.pick("Schlagarm", "Striking Arm"), "beide tragen ihren Namen")
	t.pruefe(absi(schild.max_hp - roundi(boss.max_hp * Regel.SCHILDARM_HP)) <= 1
		and absi(schlag.max_hp - roundi(boss.max_hp * Regel.SCHLAGARM_HP)) <= 1,
		"HP der Arme: %d und %d (Körper %d)" % [schild.max_hp, schlag.max_hp, boss.max_hp])
	for arm in [schild, schlag]:
		t.pruefe(arm.is_summon and arm.summoner == null and not arm.is_boss and arm.level == boss.level
			and arm.loot_mult == 0.0 and arm.xp_mult == 0.0, "%s zählt nicht und gibt nichts" % arm.display_name)
	var nur_boss: Array[Combatant] = [boss]
	t.pruefe(LootGenerator.xp_fuer(b.enemies, true, []) == LootGenerator.xp_fuer(nur_boss, true, []),
		"Erfahrung nur für den Körper")
	t.pruefe(boss.skills.size() >= 3, "der Körper hat seine Skills (%d)" % boss.skills.size())
	for skill in boss.skills:
		t.pruefe(not skill.hat(Enums.SkillModifier.AUFLADEN), "%s lädt nicht auf" % skill.display_name)


func _test_schutz(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(1))
	var boss := b.enemies[0]
	var held := b.players[0]
	var schild := _arm(b, &"schildarm")
	var roh := boss.max_hp * 0.5
	for achse in [Enums.DamageAxis.PHYSICAL, Enums.DamageAxis.MAGICAL]:
		schild.hp = schild.max_hp
		var vorschau_mit := b.preview_mitigated(held, boss, roh, achse)
		boss.hp = boss.max_hp
		var echt_mit := b._deal_damage(held, boss, roh, achse)
		schild.hp = 0
		var vorschau_ohne := b.preview_mitigated(held, boss, roh, achse)
		boss.hp = boss.max_hp
		var echt_ohne := b._deal_damage(held, boss, roh, achse)
		t.pruefe(absf(vorschau_ohne * Regel.SCHUTZ_FAKTOR - vorschau_mit) <= 2.0,
			"Vorschau: Schildarm mildert (%d statt %d)" % [vorschau_mit, vorschau_ohne])
		t.pruefe(absf(echt_ohne * Regel.SCHUTZ_FAKTOR - echt_mit) <= 2.0,
			"Treffer: Schildarm mildert (%d statt %d)" % [echt_mit, echt_ohne])
		t.pruefe(absi(vorschau_mit - echt_mit) <= 1, "Vorschau und Treffer stimmen überein")
	schild.hp = schild.max_hp
	t.pruefe(b.regel.schaden_faktor(held, schild, false) == 1.0
		and b.regel.schaden_faktor(boss, held, false) == 1.0, "der Schutz gilt nur dem Körper")
	# Anzeige: am Körper, nicht an den Armen.
	boss.hp = boss.max_hp  # sonst wüchse der Arm beim Phasenwechsel nach
	var stand := b.regel_anzeige(boss)
	t.pruefe(stand.get("art") == &"schildarm" and stand.get("wert") == roundi((1.0 - Regel.SCHUTZ_FAKTOR) * 100.0),
		"Anzeige am Körper: Schutz")
	t.pruefe(b.regel_anzeige(schild).is_empty(), "an den Armen steht nichts")
	_faellen(b, schild)
	t.pruefe(b.regel_anzeige(boss).is_empty(), "ohne Schildarm steht kein Schutz mehr da")
	_faellen(b, _arm(b, &"schlagarm"))
	t.pruefe(b.regel_anzeige(boss).get("art") == &"schlagarm", "Anzeige am Körper: Schlagarm fehlt")


func _test_standfestigkeit(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(1))
	var boss := b.enemies[0]
	var held := b.players[0]
	for gestalt in [&"schildarm", &"schlagarm"]:
		var arm := _arm(b, gestalt)
		var hp := arm.hp
		b.basic_attack(held, arm)
		t.pruefe(arm.hp < hp and boss.stand == boss.stand_max and arm.stand_max == 0,
			"Treffer auf %s nehmen keine Standfestigkeit" % arm.display_name)
	b.basic_attack(held, boss)
	t.pruefe(boss.stand == boss.stand_max - 1, "Treffer auf den Körper schon")


func _test_schlagarm(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var schlaege := _schlaege_mitschreiben(b)
	for i in 3:
		t.runde(b)
		t.pruefe(schlaege.size() == i + 1, "Runde %d: ein Schlag des Schlagarms (%d)" % [i + 1, schlaege.size()])
	for schlag in schlaege:
		t.pruefe(schlag[0] == &"schlagarm" and schlag[1].is_player, "der Schildarm greift nie an")
	_faellen(b, _arm(b, &"schlagarm"))
	var bisher := schlaege.size()
	t.runde(b)
	t.pruefe(schlaege.size() == bisher, "gefallen schlägt er nicht mehr")


func _test_provokation(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var schlaege := _schlaege_mitschreiben(b)
	var tank := b.players[2]
	for i in 4:
		tank.add_status(Enums.Status.PROVOKATION, 3, 0)
		t.runde(b)
	var treffer := schlaege.filter(func(schlag: Array) -> bool: return schlag[1] == tank)
	t.pruefe(schlaege.size() == 4 and treffer.size() == 4, "der Schlagarm folgt der Provokation (%d von %d)"
		% [treffer.size(), schlaege.size()])


func _test_aufladung(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var boss := b.enemies[0]
	var schlag := _arm(b, &"schlagarm")
	var runden := 0
	while not boss.charge_active and runden < 10:
		runden += 1
		t.runde(b)
	t.pruefe(boss.charge_active, "mit Schlagarm lädt der Körper auf (Runde %d)" % runden)
	schlag.hp = 1
	b.basic_attack(b.players[0], schlag)
	t.pruefe(not schlag.is_alive() and not boss.charge_active, "fällt der Schlagarm, verfällt die Aufladung")
	var geladen: Array = []
	b.effekt.connect(func(daten: Dictionary) -> void:
		if daten["art"] in [&"aufladung", &"entfesselt"]:
			geladen.append(daten["art"]))
	for i in 2 * Battle.BOSS_CHARGE_COOLDOWN + 1:
		t.runde(b)
	t.pruefe(geladen.is_empty() and not schlag.is_alive(), "ohne Schlagarm lädt er nie auf")
	# Phase 2: Der Arm wächst nach, damit kommt die Aufladung wieder.
	boss.hp = roundi(boss.max_hp * 0.6)
	b._check_battle_end()
	t.pruefe(schlag.is_alive() and boss.charge_cooldown >= Regel.LADE_PAUSE, "nachgewachsen: erst nach einer Pause wieder")
	runden = 0
	while not boss.charge_active and runden < 10:
		runden += 1
		t.runde(b)
	t.pruefe(boss.charge_active and runden >= Regel.LADE_PAUSE, "die Aufladung kommt nach %d Runden wieder" % runden)


func _test_nachwachsen(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var boss := b.enemies[0]
	var schild := _arm(b, &"schildarm")
	var schlag := _arm(b, &"schlagarm")
	t.runde(b)
	_faellen(b, schild)
	_faellen(b, schlag)
	t.pruefe(not b.is_over and b.enemies.size() == 3, "ohne Arme geht der Kampf weiter")
	t.runde(b)
	t.runde(b)
	t.pruefe(not schild.is_alive() and not schlag.is_alive(), "in derselben Phase wächst nichts nach")
	schild.armor_shred = 30
	schild.add_status(Enums.Status.BURN, -1, 500)
	b._queue.append(schlag)  # in dieser Runde vor seinem Zug gefallen
	boss.hp = roundi(boss.max_hp * 0.6)
	b._check_battle_end()
	t.pruefe(boss.boss_phase == 2 and schild.hp == roundi(schild.max_hp * Regel.NACHWACHSEN_HP)
		and schlag.hp == roundi(schlag.max_hp * Regel.NACHWACHSEN_HP), "Phase 2: beide wachsen nach")
	t.pruefe(schild.statuses.is_empty() and schild.armor_shred == 0, "ohne die Leiden von vorher")
	t.pruefe(not b._queue.has(schlag), "nachgewachsen handelt er erst in der nächsten Runde")
	t.pruefe(b.enemies.size() == 3, "Phase 2 ruft keine Begleiter")
	# Phase 3 bei lebendem Schildarm: der bleibt, wie er ist.
	t.runde(b)
	schild.hp = roundi(schild.max_hp * 0.4)
	var schild_hp := schild.hp
	_faellen(b, schlag)
	boss.hp = roundi(boss.max_hp * 0.3)
	b._check_battle_end()
	t.pruefe(boss.boss_phase == 3 and schild.hp == schild_hp, "ein lebender Arm bleibt beim Phasenwechsel unverändert")
	t.pruefe(schlag.is_alive() and b.enemies.size() == 3, "Phase 3: der gefallene wächst nach")


func _test_taumeln(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var boss := b.enemies[0]
	var schlaege := _schlaege_mitschreiben(b)
	b.stand_senken(boss, boss.stand, b.players[0])
	var vorher := _leben(b.players)
	t.runde(b)
	t.pruefe(schlaege.is_empty() and _leben(b.players) == vorher, "taumelt der Körper, setzen die Arme mit aus")
	t.runde(b)
	t.pruefe(schlaege.size() == 1, "danach schlägt der Schlagarm wieder")


func _test_kampfende(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var ende: Array[bool] = []
	b.battle_ended.connect(func(sieg: bool) -> void: ende.append(sieg))
	t.runde(b)
	_faellen(b, b.enemies[0])
	t.pruefe(b.is_over and ende.size() == 1 and ende[0], "fällt der Körper bei lebenden Armen, ist der Kampf gewonnen")


func _test_ein_held(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(1))
	var schlaege := _schlaege_mitschreiben(b)
	t.runde(b)
	t.runde(b)
	t.pruefe(schlaege.size() == 2 and schlaege[0][1] == b.players[0], "ein Held: der Schlagarm trifft ihn jede Runde")


func _test_sim(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var boss := b.enemies[0]
	var held := b.players[0]
	var schild := _arm(b, &"schildarm")
	var schlag := _arm(b, &"schlagarm")
	t.pruefe(b.regel.sim_ziel(held) == schild, "Sim: zuerst der Schildarm")
	_faellen(b, schild)
	t.pruefe(b.regel.sim_ziel(held) == schlag, "Sim: dann der Schlagarm")
	boss.hp = roundi(boss.max_hp * (Regel.PHASEN_GRENZEN[0] + 0.5 * Regel.SIM_PHASE_NAH))
	t.pruefe(b.regel.sim_ziel(held) == boss, "Sim: kurz vor der Phase der Körper")
	boss.hp = boss.max_hp
	_faellen(b, schlag)
	t.pruefe(b.regel.sim_ziel(held) == boss, "Sim: ohne Arme der Körper")
	t.pruefe(not b.regel.sim_zurueckhalten(held), "Sim: niemand hält sich zurück")

	var c: Battle = t.kampf(ID, t.helden(4))
	c.stand_senken(c.enemies[0], c.enemies[0].stand, c.players[0])
	var ziele: Array[Combatant] = []
	t.runde(c, func(wer: Combatant) -> void:
		ziele.append(c.regel.sim_ziel(wer))
		c.defend(wer))
	t.pruefe(ziele.size() == 4 and ziele.count(c.enemies[0]) == 4, "Sim: im Taumeln alle auf den Körper")
