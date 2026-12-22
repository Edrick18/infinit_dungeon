extends RefCounted
## Prüft „Gezeiten“ (scripts/combat/bossregeln/ahnin.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test. Die Soll-Folge steht hier noch
## einmal für sich, statt die Rechnung der Regel zu benutzen.

const Ahnin := preload("res://scripts/combat/bossregeln/ahnin.gd")


func pruefe(t) -> void:
	_test_ablauf(t)
	_test_vorschau(t)
	_test_taumeln(t)
	_test_phasen(t)
	_test_tod(t)
	_test_sim(t)


# --- Bausteine -------------------------------------------------------------------

## Kampf gegen die Ahnin, die nur schwach zuschlägt und keine Zustände wirkt.
func _kampf(t, anzahl: int) -> Battle:
	var b: Battle = t.kampf(&"ahnin", t.helden(anzahl))
	_zaehmen(b.enemies[0])
	return b


func _zaehmen(boss: Combatant) -> void:
	boss.stats.strength = 0
	boss.stats.intelligence = 0
	boss.innate_weapon_damage = 0
	boss.innate_spell_damage = 0
	boss.skills = [] as Array[Skill]
	boss.charge_cooldown = 999
	boss.max_hp = 100000000
	boss.hp = boss.max_hp


## Erwarteter Zustand dieser Runde: [Art, Runden, Faktor].
func _soll(runde: int) -> Array:
	var folge: Array = []
	for i in Ahnin.EBBE_RUNDEN:
		folge.append([&"ebbe", Ahnin.EBBE_RUNDEN - i, Ahnin.EBBE_SCHADEN])
	for i in Ahnin.FLUT_RUNDEN:
		folge.append([&"flut", Ahnin.FLUT_RUNDEN - i, Ahnin.FLUT_SCHADEN])
	return folge[(runde - 1) % folge.size()]


func _anzeige_stimmt(b: Battle, runde: int) -> bool:
	var daten := b.regel_anzeige(b.enemies[0])
	var soll := _soll(runde)
	return daten.get("art") == soll[0] and daten.get("runden") == soll[1]


## Rohwert eines Grundangriffs wie in Battle.basic_attack.
func _angriff_roh(wer: Combatant) -> float:
	return float(Battle.BASIC_ATTACK_BASE + wer.stat(&"strength") + wer.weapon_damage()) * wer.training_weapon_mult()


func _angriff_vorschau(b: Battle, wer: Combatant, ziel: Combatant) -> int:
	return b.preview_mitigated(wer, ziel, _angriff_roh(wer), Enums.DamageAxis.PHYSICAL,
		wer.weapon_subtypes(), wer.weapon_armor_pierce())


# --- Prüfungen -------------------------------------------------------------------

func _test_ablauf(t) -> void:
	var b := Battle.new()
	b.crit_enabled = false
	b.rng.seed = 5
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	var party: Array[Combatant] = t.helden(1)
	b.start(party, t.gruppe(&"ahnin"))
	var boss := b.enemies[0]
	_zaehmen(boss)
	t.pruefe(zeilen.size() == 1 and zeilen[0].begins_with("Ebbe:"), "die erste Ebbe steht zu Kampfbeginn im Log")
	var kreis := Ahnin.EBBE_RUNDEN + Ahnin.FLUT_RUNDEN
	for i in kreis * 2:
		var runde := i + 1
		var soll := _soll(runde)
		t.pruefe(_anzeige_stimmt(b, runde), "vor Runde %d: %s, noch %d" % [runde, soll[0], soll[1]])
		var faktor: Array[float] = []
		t.runde(b, func(_wer: Combatant) -> void: faktor.append(b.regel.schaden_faktor(party[0], boss, false)))
		t.pruefe(faktor.size() == 1 and faktor[0] == soll[2], "in Runde %d wirkt der angezeigte Zustand" % runde)
	t.pruefe(b.regel_anzeige(party[0]).is_empty(), "keine Anzeige an den Helden")
	var ebbe := 0
	var flut := 0
	for zeile in zeilen:
		ebbe += 1 if zeile.begins_with("Ebbe:") else 0
		flut += 1 if zeile.begins_with("Flut:") else 0
	# Am Ende von Runde 2 × kreis ist die dritte Ebbe schon gemeldet.
	t.pruefe(ebbe == 3 and flut == 2, "eine Logzeile je Wechsel, vor den Befehlen (%d Ebbe, %d Flut)" % [ebbe, flut])


## Vorschau beim Befehlen = echter Schaden, in beide Richtungen.
func _test_vorschau(t) -> void:
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	var held := b.players[0]
	held.stats.strength = 5000  # damit das Runden nicht zählt
	boss.stand_max = 1000
	boss.stand = 1000
	var schaden := {}  # Art » Schaden des Helden
	for i in Ahnin.EBBE_RUNDEN + Ahnin.FLUT_RUNDEN:
		var runde := i + 1
		var vor_held := _angriff_vorschau(b, held, boss)
		var vor_boss := b.preview_mitigated(boss, held, 1000.0, Enums.DamageAxis.MAGICAL)
		var echt := {}
		t.runde(b, func(wer: Combatant) -> void:
			var hp := boss.hp
			b.basic_attack(wer, boss)
			echt["held"] = hp - boss.hp
			echt["boss"] = b._deal_damage(boss, wer, 1000.0, Enums.DamageAxis.MAGICAL))
		t.pruefe(echt.get("held", -1) == vor_held, "Runde %d: Vorschau %d = Schaden des Helden" % [runde, vor_held])
		t.pruefe(echt.get("boss", -1) == vor_boss, "Runde %d: Vorschau %d = Schaden der Ahnin" % [runde, vor_boss])
		schaden[_soll(runde)[0]] = float(vor_held)
	var verhaeltnis: float = schaden[&"ebbe"] / schaden[&"flut"]
	t.pruefe(absf(verhaeltnis - Ahnin.EBBE_SCHADEN / Ahnin.FLUT_SCHADEN) < 0.02,
		"Ebbe zu Flut wie eingestellt (%s)" % Loc.zahl(verhaeltnis, 2))


## Taumeln verschiebt die Gezeiten nicht, beide Faktoren gelten zusammen.
func _test_taumeln(t) -> void:
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	var held := b.players[0]
	held.stats.strength = 5000
	for i in Ahnin.EBBE_RUNDEN - 1:
		t.runde(b)
	t.runde(b, func(_wer: Combatant) -> void: b.stand_senken(boss, 99))
	var runde := Ahnin.EBBE_RUNDEN + 1
	t.pruefe(b.taumelt_geplant(boss) and _anzeige_stimmt(b, runde), "gebrochen in der Ebbe, das Taumeln fällt in die Flut")
	t.pruefe(not b.regel.sim_zurueckhalten(held), "Sim: im Taumeln wird auch in der Flut zugeschlagen")
	var vorschau := _angriff_vorschau(b, held, boss)
	var echt := {}
	t.runde(b, func(wer: Combatant) -> void:
		var hp := boss.hp
		b.basic_attack(wer, boss)
		echt["schaden"] = hp - boss.hp)
	t.pruefe(echt.get("schaden", -1) == vorschau, "Vorschau = Schaden im Taumeln (%d)" % vorschau)
	t.pruefe(_anzeige_stimmt(b, runde + 1), "danach läuft die Flut weiter")


func _test_phasen(t) -> void:
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	for anteil: float in [0.6, 0.3]:
		t.runde(b, func(wer: Combatant) -> void:
			boss.hp = roundi(boss.max_hp * anteil)
			b.basic_attack(wer, boss))
	t.pruefe(boss.boss_phase == 3 and b.enemies.size() == 1, "in Phase 2 und 3 kommt kein Begleiter")
	t.pruefe(_anzeige_stimmt(b, 3), "ein Phasenwechsel ändert die Gezeiten nicht")


func _test_tod(t) -> void:
	var b := _kampf(t, 2)
	var boss := b.enemies[0]
	t.runde(b, func(wer: Combatant) -> void:
		if wer == b.players[0]:
			b.players[1].hp = 0
			b._check_battle_end())
	t.pruefe(not b.is_over and _anzeige_stimmt(b, 2), "fällt ein Held mitten in der Runde, läuft der Takt weiter")
	boss.hp = 1
	b.basic_attack(b.players[0], boss)
	t.pruefe(b.is_over and b.regel_anzeige(boss).is_empty(), "nach ihrem Tod keine Anzeige mehr")


func _test_sim(t) -> void:
	var b := _kampf(t, 4)
	var held := b.players[0]
	for i in Ahnin.EBBE_RUNDEN + Ahnin.FLUT_RUNDEN:
		var soll := _soll(i + 1)
		var sammeln: bool = soll[0] == &"flut" and int(soll[1]) == 1  # nur die letzte Runde der Flut
		t.pruefe(b.regel.sim_zurueckhalten(held) == sammeln, "Sim vor Runde %d: %s" % [i + 1, "sammeln" if sammeln else "zuschlagen"])
		var im_zug: Array[bool] = []
		t.runde(b, func(wer: Combatant) -> void:
			im_zug.append(b.regel.sim_zurueckhalten(wer))
			b.defend(wer))
		t.pruefe(im_zug.size() == 4 and im_zug.count(sammeln) == 4, "Sim in Runde %d: im eigenen Zug dasselbe" % (i + 1))
