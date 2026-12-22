extends RefCounted
## Prüft „Hitze“ (scripts/combat/bossregeln/schmied.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test. Der Schmied handelt hier immer
## als Letzter.

const Schmied := preload("res://scripts/combat/bossregeln/schmied.gd")


func pruefe(t) -> void:
	_test_leiste(t)
	_test_heizen(t)
	_test_abkuehlen(t)
	_test_ausbruch(t)
	_test_von_selbst(t)
	_test_brechen(t)
	_test_kein_zug(t)
	_test_tod(t)
	_test_kampfende(t)
	_test_phase(t)
	_test_sim(t)


# --- Bausteine -------------------------------------------------------------------

## Kampf gegen den Schmied, der nur schwach zuschlägt und sehr viel aushält.
func _kampf(t, anzahl: int) -> Battle:
	var b: Battle = t.kampf(&"schmied", t.helden(anzahl))
	var boss := b.enemies[0]
	boss.stats.strength = 0
	boss.stats.intelligence = 0
	boss.stats.agility = 1
	boss.innate_weapon_damage = 0
	boss.innate_spell_damage = 0
	boss.skills = [] as Array[Skill]
	boss.charge_cooldown = 999
	boss.max_hp = 100000000
	boss.hp = boss.max_hp
	boss.stand_max = 1000
	boss.stand = boss.stand_max
	return b


func _voll(helden: int) -> int:
	return Schmied.LEISTE_GRUND + Schmied.LEISTE_JE_HELD * helden


func _abkuehlung(helden: int) -> int:
	return mini(Schmied.ABKUEHLUNG, Schmied.ABKUEHLUNG_JE_HELD * helden)


func _wert(b: Battle) -> int:
	return int(b.regel_anzeige(b.enemies[0]).get("wert", -1))


func _max(b: Battle) -> int:
	return int(b.regel_anzeige(b.enemies[0]).get("max", -1))


func _setzen(b: Battle, hitze: int) -> void:
	b.regel.set(&"_hitze", hitze)


## Voller Schaden eines Ausbruchs ohne Verteidigung.
func _ausbruch(held: Combatant) -> int:
	return roundi(held.max_hp * Schmied.AUSBRUCH_HP)


func _verlust(held: Combatant) -> int:
	return held.max_hp - held.hp


## Kein Ausbruch: höchstens ein schwacher Hieb des Schmieds.
func _unversehrt(b: Battle) -> bool:
	for held in b.players:
		if held.is_alive() and _verlust(held) * 10 > held.max_hp:
			return false
	return true


func _mitschreiben(b: Battle) -> Array[String]:
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	return zeilen


func _zeilen_mit(zeilen: Array[String], text: String) -> int:
	var zahl := 0
	for zeile in zeilen:
		zahl += 1 if zeile.contains(text) else 0
	return zahl


# --- Prüfungen -------------------------------------------------------------------

func _test_leiste(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		var b := _kampf(t, anzahl)
		var daten := b.regel_anzeige(b.enemies[0])
		t.pruefe(daten.get("art") == &"hitze" and daten.get("wert") == 0 and daten.get("max") == _voll(anzahl)
			and daten.get("warnung") == false, "%d Helden: Hitze 0/%d" % [anzahl, _voll(anzahl)])
		var ab := ceili(Schmied.WARNUNG_AB * _voll(anzahl))
		_setzen(b, ab - 1)
		var darunter: bool = b.regel_anzeige(b.enemies[0]).get("warnung")
		_setzen(b, ab)
		var darauf: bool = b.regel_anzeige(b.enemies[0]).get("warnung")
		t.pruefe(not darunter and darauf, "Warnung ab %d" % ab)
		t.pruefe(b.regel_anzeige(b.players[0]).is_empty(), "keine Anzeige an den Helden")


func _test_heizen(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var werte: Array[int] = []
	t.runde(b, func(wer: Combatant) -> void:
		b.basic_attack(wer, boss)
		werte.append(_wert(b)))
	t.pruefe(werte == [1, 2, 3, 4], "jeder Treffer heizt um 1 (%s)" % str(werte))
	t.pruefe(_wert(b) == 4 - _abkuehlung(4), "am Rundenende kühlt er ab")
	# Drei Treffer in einer Aktion zählen nur bis zur Grenze.
	var vorher := _wert(b)
	werte.clear()
	t.runde(b, func(wer: Combatant) -> void:
		for i in 3:
			b.basic_attack(wer, boss)
		werte.append(_wert(b)))
	t.pruefe(werte.size() == 4 and werte[0] == vorher + Schmied.HITZE_JE_AKTION
		and werte[3] == vorher + 4 * Schmied.HITZE_JE_AKTION, "höchstens %d je Aktion (%s)" % [Schmied.HITZE_JE_AKTION, str(werte)])
	# Beschwörungen heizen nicht.
	b = _kampf(t, 1)
	boss = b.enemies[0]
	var wolf: Combatant = t.held("Wolf")
	wolf.is_summon = true
	wolf.summoner = b.players[0]
	b.basic_attack(wolf, boss)
	t.pruefe(boss.hp < boss.max_hp and _wert(b) == 0, "eine Beschwörung trifft, heizt aber nicht")


func _test_abkuehlen(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		var b := _kampf(t, anzahl)
		_setzen(b, 5)
		t.runde(b)
		t.pruefe(_wert(b) == 5 - _abkuehlung(anzahl), "%d Helden: −%d je Runde" % [anzahl, _abkuehlung(anzahl)])
		_setzen(b, 1)
		t.runde(b)
		t.pruefe(_wert(b) == 0, "nie unter 0")


## Ein Held macht die Leiste voll, die anderen verteidigen in derselben Runde.
func _test_ausbruch(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var zeilen := _mitschreiben(b)
	_setzen(b, _voll(4) - 1)
	var nach_dem_treffer := {}
	t.runde(b, func(wer: Combatant) -> void:
		if wer != b.players[0]:
			b.defend(wer)
			return
		b.basic_attack(wer, boss)
		nach_dem_treffer["wert"] = _wert(b)
		nach_dem_treffer["verlust"] = _verlust(wer))
	t.pruefe(nach_dem_treffer.get("wert") == _voll(4) and nach_dem_treffer.get("verlust") == 0,
		"volle Leiste, aber noch kein Ausbruch")
	t.pruefe(_zeilen_mit(zeilen, "ist voll.") == 1 and _zeilen_mit(zeilen, "Feuerausbruch!") == 1,
		"der Ausbruch folgt als sein eigener Zug")
	var ganz := _ausbruch(b.players[0])
	t.pruefe(_verlust(b.players[0]) == ganz, "ohne Schutz %d Schaden, der Schmied greift nicht zusätzlich an" % ganz)
	for i: int in [1, 2, 3]:
		t.pruefe(_verlust(b.players[i]) == roundi(ganz * 0.5), "Verteidigen halbiert ihn")
	t.pruefe(_wert(b) == 0, "danach ist die Hitze 0")
	# Schwächung und Schild wirken wie bei jedem Treffer.
	b = _kampf(t, 2)
	b.enemies[0].add_status(Enums.Status.WEAKEN, 9, 50)
	b.players[0].add_status(Enums.Status.SHIELD, 9, 1000)
	_setzen(b, _voll(2))
	t.runde(b, func(_wer: Combatant) -> void: pass)
	ganz = _ausbruch(b.players[1])
	t.pruefe(_verlust(b.players[1]) == roundi(ganz * 0.5), "Schwächung mindert den Ausbruch")
	t.pruefe(_verlust(b.players[0]) == roundi(ganz * 0.5) - 1000, "ein Schild fängt seinen Teil ab")


## Ohne eingreifende Prüfung: zwei Treffer je Aktion, bis er ausbricht.
func _test_von_selbst(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		var b := _kampf(t, anzahl)
		var boss := b.enemies[0]
		var zeilen := _mitschreiben(b)
		var runden := 0
		while _zeilen_mit(zeilen, "Feuerausbruch!") == 0 and runden < 40:
			runden += 1
			t.runde(b, func(wer: Combatant) -> void:
				b.basic_attack(wer, boss)
				b.basic_attack(wer, boss))
		t.pruefe(_zeilen_mit(zeilen, "Feuerausbruch!") == 1, "%d Helden mit je zwei Treffern: Ausbruch in Runde %d" % [anzahl, runden])


func _test_brechen(t) -> void:
	# Der Treffer, der die Leiste füllen würde, bricht ihn.
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	var zeilen := _mitschreiben(b)
	_setzen(b, _voll(1) - 1)
	boss.stand = 1
	t.runde(b, func(wer: Combatant) -> void: b.basic_attack(wer, boss))
	t.pruefe(b.taumelt_geplant(boss) and _wert(b) == 0, "Brechen leert die Leiste sofort")
	t.pruefe(_zeilen_mit(zeilen, "verliert alle Hitze") == 1 and _zeilen_mit(zeilen, "ist voll.") == 0, "mit einer Logzeile")
	var werte: Array[int] = []
	for i in 2:
		t.runde(b, func(wer: Combatant) -> void:
			b.basic_attack(wer, boss)
			werte.append(_wert(b)))
	t.pruefe(werte == [0, 1], "im Taumeln heizt nichts, danach wieder (%s)" % str(werte))
	# Der erste füllt sie, der zweite bricht ihn: kein Ausbruch.
	b = _kampf(t, 2)
	var schmied := b.enemies[0]
	zeilen = _mitschreiben(b)
	_setzen(b, _voll(2) - 1)
	schmied.stand = 2
	t.runde(b, func(wer: Combatant) -> void: b.basic_attack(wer, schmied))
	t.pruefe(_zeilen_mit(zeilen, "ist voll.") == 1 and b.taumelt_geplant(schmied), "voll, dann gebrochen")
	t.runde(b)
	t.pruefe(_zeilen_mit(zeilen, "Feuerausbruch!") == 0 and _unversehrt(b) and _wert(b) == 0,
		"Brechen verhindert den angekündigten Ausbruch")


## Betäubt oder mit einer Entfesselung beschäftigt: aufgeschoben, nicht aufgehoben.
func _test_kein_zug(t) -> void:
	for fall: String in ["betäubt", "Entfesselung"]:
		var b := _kampf(t, 2)
		var boss := b.enemies[0]
		var zeilen := _mitschreiben(b)
		_setzen(b, _voll(2))
		if fall == "betäubt":
			boss.add_status(Enums.Status.STUN, 1, 0)
		else:
			boss.charge_active = true
		t.runde(b)
		t.pruefe(_zeilen_mit(zeilen, "Feuerausbruch!") == 0 and _wert(b) == _voll(2), "%s: kein Ausbruch, die Leiste bleibt voll" % fall)
		t.runde(b)
		t.pruefe(_zeilen_mit(zeilen, "Feuerausbruch!") == 1 and _wert(b) == 0, "%s: er folgt eine Runde später" % fall)


## Fällt ein Held mitten in der Runde, schrumpft die Leiste mit der Hitze.
func _test_tod(t) -> void:
	for frei: int in [5, 1]:
		var b := _kampf(t, 4)
		var zeilen := _mitschreiben(b)
		_setzen(b, _voll(4) - frei)
		var danach := {}
		t.runde(b, func(wer: Combatant) -> void:
			b.defend(wer)
			if wer == b.players[0]:
				b.players[3].hp = 0
				b._check_battle_end()
				danach["wert"] = _wert(b)
				danach["max"] = _max(b))
		@warning_ignore("integer_division")
		var soll := (_voll(4) - frei) * _voll(3) / _voll(4)
		t.pruefe(danach.get("max") == _voll(3) and danach.get("wert") == soll, "ein Held fällt: %d/%d wird zu %d/%d"
			% [_voll(4) - frei, _voll(4), soll, _voll(3)])
		t.pruefe(soll < _voll(3) and _zeilen_mit(zeilen, "Feuerausbruch!") == 0, "ein Tod allein löst keinen Ausbruch aus")
		t.runde(b, func(wer: Combatant) -> void:
			b.defend(wer)
			b.players[3].hp = 1000)
		t.pruefe(_max(b) == _voll(4), "wieder aufgestanden zählt er wieder")
	# Voll bleibt voll, der Ausbruch trifft nur die Lebenden.
	var voll := _kampf(t, 4)
	_setzen(voll, _voll(4))
	t.runde(voll, func(wer: Combatant) -> void:
		if wer == voll.players[0]:
			voll.players[3].hp = 0
			voll._check_battle_end())
	t.pruefe(not voll.players[3].is_alive() and _verlust(voll.players[0]) == _ausbruch(voll.players[0]), "voll bleibt voll")


func _test_kampfende(t) -> void:
	# Der letzte Held fällt im Ausbruch.
	var b := _kampf(t, 1)
	b.players[0].max_hp = 1000
	b.players[0].hp = 100
	_setzen(b, _voll(1))
	t.runde(b)
	t.pruefe(b.is_over and not b.players[0].is_alive() and b.enemies[0].is_alive(), "der Ausbruch kann den Kampf beenden")
	# Der Schmied fällt mitten im Ausbruch an der Vergeltung.
	b = _kampf(t, 3)
	var boss := b.enemies[0]
	boss.hp = 1
	boss.boss_phase = 3
	for held in b.players:
		held.add_status(Enums.Status.THORNS, 9, 100)
	_setzen(b, _voll(3))
	t.runde(b)
	var getroffen := 0
	for held in b.players:
		getroffen += 1 if _verlust(held) > 0 else 0
	t.pruefe(b.is_over and not boss.is_alive() and getroffen == 1, "fällt er an der Vergeltung, trifft er niemanden mehr")
	t.pruefe(b.regel_anzeige(boss).is_empty(), "nach seinem Tod keine Anzeige")


func _test_phase(t) -> void:
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	t.runde(b, func(wer: Combatant) -> void:
		boss.hp = roundi(boss.max_hp * 0.6)
		b.basic_attack(wer, boss)
		for gegner in b.enemies:  # der Begleiter soll nur zuhauen
			gegner.skills = [] as Array[Skill]
			gegner.can_call_reinforcements = false)
	t.pruefe(boss.boss_phase == 2 and b.enemies.size() == 2, "Phase 2 bringt den üblichen Begleiter")
	if b.enemies.size() < 2:
		return
	var begleiter := b.enemies[1]
	begleiter.max_hp = 1000000
	begleiter.hp = begleiter.max_hp
	var werte: Array[int] = []
	t.runde(b, func(wer: Combatant) -> void:
		werte.append(_wert(b))
		b.basic_attack(wer, begleiter)
		werte.append(_wert(b)))
	t.pruefe(werte.size() == 2 and werte[0] == werte[1], "Treffer auf den Begleiter heizen den Schmied nicht")
	_setzen(b, _voll(1) - 1)
	t.pruefe(b.regel.sim_ziel(b.players[0]) == begleiter and not b.regel.sim_zurueckhalten(b.players[0]),
		"Sim: kurz vor der vollen Leiste auf den Begleiter")


func _test_sim(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var held := b.players[0]
	t.pruefe(not b.regel.sim_zurueckhalten(held) and b.regel.sim_ziel(held) == null, "Sim: kalt wird zugeschlagen")
	_setzen(b, _voll(4) - Schmied.HITZE_JE_AKTION)
	t.pruefe(b.regel.sim_zurueckhalten(held), "Sim: kurz vor der vollen Leiste hält sie sich zurück")
	boss.stand = Schmied.SIM_BRECHEN_AB
	t.pruefe(not b.regel.sim_zurueckhalten(held), "Sim: außer sie kann ihn brechen")
	_setzen(b, 0)
	boss.stand = boss.stand_max
	# Wer der Regel folgt, sieht in 20 Runden keinen Ausbruch und greift trotzdem an.
	var zeilen := _mitschreiben(b)
	var angriffe: Array[int] = [0]
	for i in 20:
		t.runde(b, func(wer: Combatant) -> void:
			if b.regel.sim_zurueckhalten(wer):
				b.defend(wer)
				return
			angriffe[0] += 1
			b.basic_attack(wer, boss)
			b.basic_attack(wer, boss))
	t.pruefe(_zeilen_mit(zeilen, "Feuerausbruch!") == 0 and angriffe[0] > 20, "Sim: 20 Runden ohne Ausbruch, %d Angriffe" % angriffe[0])
