extends RefCounted
## Prüft „Im Rachen“ (scripts/combat/bossregeln/wurm.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test. Die Helden sind schneller als
## der Wurm: Er handelt in jeder Runde als Letzter.

const Wurm := preload("res://scripts/combat/bossregeln/wurm.gd")


func pruefe(t) -> void:
	_test_ablauf(t)
	_test_unerreichbar(t)
	_test_standfestigkeit(t)
	_test_phasen(t)
	_test_letzter_held(t)
	_test_tod(t)
	_test_schutz(t)
	_test_ganze_kaempfe(t)


# --- Bausteine -------------------------------------------------------------------

## Kampf gegen den Wurm, dessen Angriffe je Treffer nur wenige HP kosten.
func _kampf(t, anzahl: int) -> Battle:
	var b: Battle = t.kampf(&"wurm", t.helden(anzahl))
	var boss := b.enemies[0]
	boss.stats.strength = 0
	boss.stats.intelligence = 0
	boss.innate_weapon_damage = 0
	boss.innate_spell_damage = 0
	boss.skills = [] as Array[Skill]
	boss.charge_cooldown = 99
	return b


func _im_rachen(b: Battle) -> Combatant:
	for held in b.players:
		if not b.regel.angreifbar(held):
			return held
	return null


## Spielt bis zum ersten Verschlucken und liefert den Helden.
func _verschlucken_lassen(t, b: Battle) -> Combatant:
	for i in Wurm.ERSTES_AB_RUNDE:
		t.runde(b)
	var opfer := _im_rachen(b)
	t.pruefe(opfer != null, "in Runde %d verschluckt er einen Helden" % Wurm.ERSTES_AB_RUNDE)
	return opfer


func _anderer(b: Battle, opfer: Combatant) -> Combatant:
	for held in b.players:
		if held != opfer and held.is_alive():
			return held
	return null


## HP aller anderen Helden zusammen.
func _hp_ohne(b: Battle, opfer: Combatant) -> int:
	var summe := 0
	for held in b.players:
		if held != opfer:
			summe += held.hp
	return summe


func _verdauung(opfer: Combatant) -> int:
	return roundi(opfer.max_hp * Wurm.SCHADEN_JE_ZUG)


# --- Prüfungen -------------------------------------------------------------------

func _test_ablauf(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	for i in Wurm.ERSTES_AB_RUNDE - 1:
		t.runde(b)
	t.pruefe(_im_rachen(b) == null and b.regel_anzeige(boss).is_empty(), "zu Beginn steckt niemand im Rachen")
	var vorher := _hp_ohne(b, null)
	t.runde(b)
	var opfer := _im_rachen(b)
	t.pruefe(opfer != null, "er verschluckt einen Helden in Runde %d" % Wurm.ERSTES_AB_RUNDE)
	if opfer == null:
		return
	t.pruefe(_hp_ohne(b, null) == vorher, "das Verschlucken kostet ihn den Zug, niemand verliert HP")
	var am_boss := b.regel_anzeige(boss)
	var am_held := b.regel_anzeige(opfer)
	t.pruefe(am_boss.get("art") == &"rachen_boss" and am_boss.get("runden") == Wurm.RUNDEN, "Anzeige am Wurm vor der Befehlsphase")
	t.pruefe(am_held.get("art") == &"rachen_held" and am_held.get("runden") == Wurm.RUNDEN and am_held.get("warnung") == true,
		"Anzeige mit Warnung am Verschluckten")
	t.pruefe(b.regel_anzeige(_anderer(b, opfer)).is_empty(), "keine Anzeige an den anderen Helden")
	for i in Wurm.RUNDEN:
		t.pruefe(_im_rachen(b) == opfer and b.regel_anzeige(opfer).get("runden") == Wurm.RUNDEN - i,
			"noch %d Runden im Rachen" % (Wurm.RUNDEN - i))
		var hp := opfer.hp
		t.runde(b)
		t.pruefe(hp - opfer.hp == _verdauung(opfer), "er verliert %d HP und sonst nichts" % (hp - opfer.hp))
	t.pruefe(_im_rachen(b) == null and b.regel_anzeige(opfer).is_empty() and b.regel_anzeige(boss).is_empty(),
		"nach %d ganzen Runden ist er frei" % Wurm.RUNDEN)
	for i in 3:
		t.runde(b)
	t.pruefe(_im_rachen(b) == null, "in Phase 1 verschluckt er nur einmal")
	var verschluckt := 0
	var frei := 0
	for zeile in zeilen:
		verschluckt += 1 if zeile.contains("verschluckt %s" % opfer.display_name) else 0
		frei += 1 if zeile == "%s wird ausgespuckt." % opfer.display_name else 0
	t.pruefe(verschluckt == 1 and frei == 1, "je eine Logzeile beim Verschlucken und beim Freikommen")


func _test_unerreichbar(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var opfer := _verschlucken_lassen(t, b)
	if opfer == null:
		return
	var hp := opfer.hp
	var andere := _hp_ohne(b, opfer)
	for i in 30:
		b.ai_take_turn(boss)
	t.pruefe(opfer.hp == hp and _hp_ohne(b, opfer) < andere, "30 Angriffe treffen nie den Verschluckten")
	andere = _hp_ohne(b, opfer)
	boss.charge_active = true
	b.ai_take_turn(boss)
	t.pruefe(opfer.hp == hp and _hp_ohne(b, opfer) < andere, "der entfesselte Angriff erreicht ihn nicht")
	var flaeche := Skill.new()
	flaeche.display_name = "Fläche"
	flaeche.blocks.append(BlockLibrary.get_block(&"src_weapon"))
	flaeche.blocks.append(BlockLibrary.get_block(&"form_aoe"))
	boss.max_mp = 9999
	boss.mp = 9999
	andere = _hp_ohne(b, opfer)
	var gewirkt := b.use_skill(boss, flaeche, _anderer(b, opfer))
	t.pruefe(gewirkt and _hp_ohne(b, opfer) < andere, "ein Flächen-Skill trifft die anderen")
	t.pruefe(opfer.hp == hp, "ein Flächen-Skill erreicht den Verschluckten nicht (Battle._offensiv_treffer)")


func _test_standfestigkeit(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var opfer := _verschlucken_lassen(t, b)
	if opfer == null:
		return
	var stand := boss.stand
	b.basic_attack(_anderer(b, opfer), boss)
	t.pruefe(stand - boss.stand == 1, "ein Treffer von außen nimmt 1 Standfestigkeit")
	stand = boss.stand
	b.basic_attack(opfer, boss)
	t.pruefe(stand - boss.stand == Wurm.STAND_FAKTOR, "ein Treffer von innen nimmt %d" % Wurm.STAND_FAKTOR)
	boss.stand = 1
	b.basic_attack(_anderer(b, opfer), boss)
	t.pruefe(b.taumelt_geplant(boss) and _im_rachen(b) == null, "Brechen befreit ihn")
	stand = boss.stand_max
	boss.stand = stand
	b.basic_attack(opfer, boss)
	t.pruefe(stand - boss.stand == 1, "wieder draußen nimmt auch er nur 1")


func _test_phasen(t) -> void:
	# Sofort beim Phasenwechsel, ohne Begleiter.
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	t.runde(b)
	boss.hp = roundi(boss.max_hp * 0.6)
	b._check_battle_end()
	var opfer := _im_rachen(b)
	t.pruefe(boss.boss_phase == 2 and opfer != null, "beim Wechsel in Phase 2 verschluckt er sofort")
	t.pruefe(b.enemies.size() == 1, "er ruft keine Begleiter")
	# Volles Maul: Phase 3 wartet.
	t.runde(b)
	boss.hp = roundi(boss.max_hp * 0.3)
	b._check_battle_end()
	t.pruefe(boss.boss_phase == 3 and _im_rachen(b) == opfer, "mit vollem Maul verschluckt er keinen zweiten")
	var runden := 0
	while _im_rachen(b) != null and runden < 10:
		runden += 1
		t.runde(b)
	t.pruefe(runden == Wurm.RUNDEN - 1, "der erste kommt nach seiner Zeit frei")
	t.runde(b)
	t.pruefe(_im_rachen(b) != null, "Phase 3 holt er danach in seinem Zug nach")
	# Gebrochen: erst wieder, wenn er steht.
	b = _kampf(t, 4)
	boss = b.enemies[0]
	t.runde(b)
	b.stand_senken(boss, 99)
	boss.hp = roundi(boss.max_hp * 0.6)
	b._check_battle_end()
	t.pruefe(boss.boss_phase == 2 and _im_rachen(b) == null, "gebrochen verschluckt er beim Phasenwechsel niemanden")
	t.runde(b)
	t.pruefe(_im_rachen(b) == null, "im Taumeln auch nicht")
	t.runde(b)
	t.pruefe(_im_rachen(b) != null, "sobald er wieder steht, holt er es nach")


func _test_letzter_held(t) -> void:
	# Allein, auch mit einer Beschwörung daneben.
	for mit_wolf in [false, true]:
		var b := _kampf(t, 1)
		var boss := b.enemies[0]
		if mit_wolf:
			var wolf: Combatant = t.held("Wolf")
			wolf.is_summon = true
			wolf.summoner = b.players[0]
			wolf.summon_turns_left = 99
			b.players.append(wolf)
		var nie := true
		for anteil: float in [1.0, 1.0, 1.0, 0.6, 0.6, 0.3, 0.3]:
			boss.hp = roundi(boss.max_hp * anteil)
			boss.stand = boss.stand_max
			t.runde(b)
			nie = nie and _im_rachen(b) == null
		t.pruefe(nie and boss.boss_phase == 3, "ein einzelner Held wird nie verschluckt%s" % (" (mit Beschwörung)" if mit_wolf else ""))
	# Zu zweit: Fällt der andere, kommt der Verschluckte frei.
	var zwei := _kampf(t, 2)
	var opfer := _verschlucken_lassen(t, zwei)
	if opfer == null:
		return
	_anderer(zwei, opfer).hp = 0
	zwei._check_battle_end()
	t.pruefe(_im_rachen(zwei) == null and not zwei.is_over, "als letzter Lebender kommt er frei, der Kampf geht weiter")
	var hp := opfer.hp
	t.runde(zwei)
	t.pruefe(opfer.hp < hp and hp - opfer.hp < _verdauung(opfer), "der Wurm trifft ihn wieder, das Verdauen ist vorbei")


func _test_tod(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var opfer := _verschlucken_lassen(t, b)
	if opfer == null:
		return
	opfer.hp = 1
	t.runde(b)
	t.pruefe(not opfer.is_alive(), "das Verdauen kann ihn töten")
	t.pruefe(_im_rachen(b) == null and b.regel_anzeige(boss).is_empty(), "ein Gefallener steckt nicht mehr im Rachen")
	opfer.hp = 1000
	b._frisch_belebt(opfer)
	t.runde(b)
	t.pruefe(opfer.is_alive() and b.regel_anzeige(opfer).is_empty(), "wiederbelebt steht er draußen und wird nicht weiter verdaut")
	b = _kampf(t, 4)
	boss = b.enemies[0]
	opfer = _verschlucken_lassen(t, b)
	if opfer == null:
		return
	boss.hp = 1
	b.basic_attack(_anderer(b, opfer), boss)
	t.pruefe(b.is_over and _im_rachen(b) == null, "der Tod des Wurms befreit ihn")


## Schutzwall und Deckung aus dem Rachen halten keinen Angriff auf.
func _test_schutz(t) -> void:
	var b := _kampf(t, 4)
	var opfer := _verschlucken_lassen(t, b)
	if opfer == null:
		return
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	var hp := opfer.hp
	var andere := _hp_ohne(b, opfer)
	t.runde(b, func(wer: Combatant) -> void:
		if wer != opfer:
			return
		opfer.add_status(Enums.Status.PROTECT, 99, 0)
		for held in b.players:
			if held != opfer:
				held.add_status(Enums.Status.DECKUNG, 99, 0)
				var deckung := held.get_status(Enums.Status.DECKUNG)
				deckung["beschuetzer"] = opfer)
	t.pruefe(hp - opfer.hp == _verdauung(opfer), "der Verschluckte fängt keinen Angriff für andere ab")
	t.pruefe(_hp_ohne(b, opfer) < andere, "der Angriff trifft einen der anderen")
	t.pruefe(zeilen.count("%s kann im Rachen niemanden schützen." % opfer.display_name) == 1, "das Log nennt den Grund")


## Der Wurm mit voller Kraft gegen sterbliche Helden, bis zum Ende.
func _test_ganze_kaempfe(t) -> void:
	for anzahl in [2, 3, 4]:
		var party: Array[Combatant] = []
		for i in anzahl:
			party.append(t.held("Held %d" % (i + 1), 4000))
		var b: Battle = t.kampf(&"wurm", party)
		var boss := b.enemies[0]
		var runden := 0
		while not b.is_over and runden < 60:
			runden += 1
			t.runde(b, func(wer: Combatant) -> void: b.basic_attack(wer, boss))
			if not b.is_over:
				@warning_ignore("integer_division")
				boss.take_damage(maxi(1, boss.max_hp / 20))
		t.pruefe(b.is_over and _im_rachen(b) == null, "%d Helden: Kampf endet nach %d Runden, niemand bleibt im Rachen" % [anzahl, runden])
