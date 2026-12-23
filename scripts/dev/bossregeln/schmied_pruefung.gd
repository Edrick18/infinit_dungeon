extends RefCounted
## Prüft „Hitze“ (scripts/combat/bossregeln/schmied.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test. Der Schmied handelt hier immer
## als Letzter.

const Schmied := preload("res://scripts/combat/bossregeln/schmied.gd")


func pruefe(t) -> void:
	_test_anzeige(t)
	_test_verrechnen(t)
	_test_wer_zaehlt(t)
	_test_schaden(t)
	_test_skills(t)
	_test_ausbruch(t)
	_test_brechen(t)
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


func _wert(b: Battle) -> int:
	return int(b.regel_anzeige(b.enemies[0]).get("wert", -1))


func _setzen(b: Battle, hitze: int) -> void:
	b.regel.set(&"_hitze", hitze)


## Eine Runde, in der genau diese Helden ihn angreifen, die übrigen verteidigen.
func _runde(t, b: Battle, angreifer: Array[int]) -> void:
	t.runde(b, func(wer: Combatant) -> void:
		if b.players.find(wer) in angreifer:
			b.basic_attack(wer, b.enemies[0])
		else:
			b.defend(wer))


## Voller Schaden eines Ausbruchs ohne Verteidigung.
func _ausbruch(held: Combatant) -> int:
	return roundi(held.max_hp * Schmied.AUSBRUCH_HP)


func _verlust(held: Combatant) -> int:
	return held.max_hp - held.hp


## Bis auf den schwachen Hieb des Schmieds genau dieser Verlust?
func _etwa(ist: int, soll: int, held: Combatant) -> bool:
	return ist >= soll and (ist - soll) * 100 < held.max_hp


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

func _test_anzeige(t) -> void:
	var frisch: Combatant = (t.kampf(&"schmied", t.helden(1)) as Battle).enemies[0]
	t.pruefe(frisch.stand == Schmied.STANDFESTIGKEIT and frisch.stand_max == Schmied.STANDFESTIGKEIT,
		"%d Standfestigkeit ab Kampfbeginn" % frisch.stand)
	t.pruefe(Schmied.LEISTE > 4 * Schmied.HITZE_TREFFER, "vier Angreifer füllen die leere Leiste nicht")
	for anzahl: int in [1, 4]:
		var b := _kampf(t, anzahl)
		var daten := b.regel_anzeige(b.enemies[0])
		t.pruefe(daten.get("art") == &"hitze" and daten.get("wert") == 0 and daten.get("max") == Schmied.LEISTE
			and daten.get("warnung") == false, "%d Helden: Hitze 0/%d" % [anzahl, Schmied.LEISTE])
		var ab := Schmied.LEISTE - Schmied.HITZE_TREFFER
		_setzen(b, ab - 1)
		var darunter: bool = b.regel_anzeige(b.enemies[0]).get("warnung")
		_setzen(b, ab)
		var darauf: bool = b.regel_anzeige(b.enemies[0]).get("warnung")
		t.pruefe(not darunter and darauf, "Warnung ab %d: Ein Angreifer kann die Leiste füllen" % ab)
		t.pruefe(b.regel_anzeige(b.players[0]).is_empty(), "keine Anzeige an den Helden")
	for text: String in GrosseBosse.BOSSE[&"schmied"]["regel"]:
		t.pruefe(text.contains("+%d" % Schmied.HITZE_TREFFER) and text.contains("−%d" % Schmied.HITZE_RUHE)
			and text.contains("%d" % roundi(Schmied.SCHADEN_JE_HITZE * 100.0)), "Regeltext nennt die Zahlen")


## Hitze am Rundenende = vorher + 2 je Angreifer − 1 je anderem, bei jeder Heldenzahl.
func _test_verrechnen(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		for angreifer in range(0, anzahl + 1):
			var b := _kampf(t, anzahl)
			_setzen(b, 3)
			var waehrend: Array[int] = []
			t.runde(b, func(wer: Combatant) -> void:
				# Die letzten der Party greifen an: Die Reihenfolge ist egal.
				if b.players.find(wer) >= anzahl - angreifer:
					b.basic_attack(wer, b.enemies[0])
				else:
					b.defend(wer)
				waehrend.append(_wert(b)))
			var soll := 3 + Schmied.HITZE_TREFFER * angreifer - Schmied.HITZE_RUHE * (anzahl - angreifer)
			soll = maxi(0, soll) if soll < Schmied.LEISTE else 0
			t.pruefe(_wert(b) == soll and waehrend.all(func(w: int) -> bool: return w == 3),
				"%d von %d greifen an: Hitze 3 » %d, erst am Rundenende" % [angreifer, anzahl, _wert(b)])
	var leer := _kampf(t, 4)
	_runde(t, leer, [])
	t.pruefe(_wert(leer) == 0, "nie unter 0")


func _test_wer_zaehlt(t) -> void:
	var b := _kampf(t, 2)
	t.runde(b, func(wer: Combatant) -> void:
		for i in 3:
			b.basic_attack(wer, b.enemies[0]))
	t.pruefe(_wert(b) == 2 * Schmied.HITZE_TREFFER, "mehrere Treffer eines Zugs zählen einmal")
	# Konter im Zug des Schmieds und Beschwörungen zählen nicht.
	b = _kampf(t, 1)
	var boss := b.enemies[0]
	var wolf: Combatant = t.held("Wolf")
	wolf.is_summon = true
	wolf.summoner = b.players[0]
	wolf.summon_turns_left = 9
	b.players.append(wolf)
	b.players[0].add_status(Enums.Status.THORNS, 9, 100)
	_setzen(b, 3)
	t.runde(b, func(wer: Combatant) -> void: b.concentrate(wer))
	b._am_zug = wolf
	b.basic_attack(wolf, boss)
	t.pruefe(boss.hp < boss.max_hp and _wert(b) == 3 - Schmied.HITZE_RUHE, "Vergeltung und Beschwörungen heizen nicht")
	# Ein Gefallener kühlt nicht, sein Treffer zählt trotzdem.
	b = _kampf(t, 3)
	_setzen(b, 3)
	t.runde(b, func(wer: Combatant) -> void:
		if wer == b.players[0]:
			b.basic_attack(wer, b.enemies[0])
			wer.hp = 0
			b.players[1].hp = 0
		elif wer.is_alive():
			b.defend(wer))
	t.pruefe(_wert(b) == 3 + Schmied.HITZE_TREFFER - Schmied.HITZE_RUHE, "Gefallene kühlen nicht (%d)" % _wert(b))


func _test_schaden(t) -> void:
	var schaeden: Array[int] = []
	var vorschau: Array[int] = []
	for hitze: int in [0, 5]:
		var b := _kampf(t, 1)
		var boss := b.enemies[0]
		_setzen(b, hitze)
		vorschau.append(b.preview_mitigated(b.players[0], boss, 1000000.0, Enums.DamageAxis.ELEMENTAL))
		schaeden.append(b._deal_damage(b.players[0], boss, 1000000.0, Enums.DamageAxis.ELEMENTAL))
		t.pruefe(b.regel.schaden_faktor(boss, b.players[0], false) == 1.0, "Hitze %d: sein eigener Schaden bleibt" % hitze)
	var faktor := 1.0 + 5 * Schmied.SCHADEN_JE_HITZE
	t.pruefe(absf(float(schaeden[1]) / schaeden[0] - faktor) < 0.001 and absf(float(vorschau[1]) / vorschau[0] - faktor) < 0.001,
		"Hitze 5: Schaden und Vorschau ×%.1f" % faktor)


## Glutfaust und Aufladung sind schwächer, der Lavastrom stärker. Die Vorlage bleibt,
## wie sie ist.
func _test_skills(t) -> void:
	var stufe := HauptDungeon.stufe(int(GrosseBosse.BOSSE[&"schmied"]["ebene"]))
	var basis: StringName = GrosseBosse.BOSSE[&"schmied"]["basis"]
	var faktor := {}
	for skill in EnemyLibrary.get_archetype(basis).skill_pool + EnemyLibrary.kombos_fuer(basis, stufe):
		faktor[skill.get_meta(&"fx_id", "")] = skill.schaden_faktor()
	var eigene: Array[Skill] = GrosseBosse.regel_fuer(&"schmied").skills(stufe)
	var stimmt := eigene.size() == 3
	var eigen := {"Glutfaust": Schmied.GLUTFAUST_SCHADEN, "Lavastrom": Schmied.LAVASTROM_SCHADEN}
	for skill in eigene:
		var name := String(skill.get_meta(&"fx_id", ""))
		var soll: float = faktor[name] * float(eigen.get(name, 1.0))
		stimmt = stimmt and absf(skill.schaden_faktor() - soll) < 0.001
	t.pruefe(stimmt, "%d eigene Skills: Glutfaust schwächer, Lavastrom stärker" % eigene.size())
	var b := _kampf(t, 1)
	b.aufladung_bricht_los = true
	t.pruefe(b.regel.schaden_faktor(b.enemies[0], b.players[0], false) == Schmied.AUFLADUNG_SCHADEN, "seine Aufladung ist schwächer")


func _test_ausbruch(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var zeilen := _mitschreiben(b)
	_setzen(b, Schmied.LEISTE - 1)
	boss.stand = 5
	_runde(t, b, [0, 1])
	var ganz := _ausbruch(b.players[0])
	t.pruefe(_zeilen_mit(zeilen, "Feuerausbruch!") == 1 and _wert(b) == 0, "volle Leiste: Ausbruch am Rundenende, danach Hitze 0")
	t.pruefe(boss.stand == boss.stand_max, "seine Standfestigkeit ist wieder voll")
	t.pruefe(_etwa(_verlust(b.players[0]), ganz, b.players[0]), "ohne Schutz %d %% der Max-HP" % roundi(Schmied.AUSBRUCH_HP * 100.0))
	t.pruefe(_etwa(_verlust(b.players[3]), roundi(ganz * 0.5), b.players[3]), "Verteidigen halbiert ihn")
	# Einer weniger, und die Leiste bleibt darunter.
	b = _kampf(t, 4)
	zeilen = _mitschreiben(b)
	_setzen(b, Schmied.LEISTE - 1)
	_runde(t, b, [0])
	t.pruefe(_zeilen_mit(zeilen, "Feuerausbruch!") == 0 and _wert(b) == Schmied.LEISTE - 1 + Schmied.HITZE_TREFFER - 3 * Schmied.HITZE_RUHE,
		"ein Angreifer weniger: kein Ausbruch")
	# Schwächung und Schild wirken wie bei jedem Treffer.
	b = _kampf(t, 2)
	b.enemies[0].add_status(Enums.Status.WEAKEN, 9, 50)
	b.enemies[0].add_status(Enums.Status.STUN, 1, 0)
	b.players[0].add_status(Enums.Status.SHIELD, 9, 1000)
	_setzen(b, Schmied.LEISTE - 1)
	_runde(t, b, [0, 1])
	ganz = _ausbruch(b.players[1])
	t.pruefe(_verlust(b.players[1]) == roundi(ganz * 0.5), "Schwächung mindert ihn, Betäubung hält ihn nicht auf")
	t.pruefe(_verlust(b.players[0]) == roundi(ganz * 0.5) - 1000, "ein Schild fängt seinen Teil ab")


func _test_brechen(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var zeilen := _mitschreiben(b)
	_setzen(b, 5)
	boss.stand = 2
	_runde(t, b, [0, 1, 2, 3])
	t.pruefe(b.taumelt_geplant(boss) and _zeilen_mit(zeilen, "Feuerausbruch!") == 0 and _wert(b) == Schmied.LEISTE,
		"Brechen verhindert den Ausbruch, die Hitze bleibt")
	var faktor: float = b.regel.schaden_faktor(b.players[0], boss, true)
	t.pruefe(absf(faktor - (1.0 + Schmied.LEISTE * Schmied.SCHADEN_JE_HITZE)) < 0.001, "sie gilt im Taumeln (×%.1f)" % faktor)
	_runde(t, b, [0, 1, 2, 3])
	t.pruefe(_wert(b) == 0 and _zeilen_mit(zeilen, "Feuerausbruch!") == 0, "nach dem Taumeln ist sie leer")
	_runde(t, b, [0, 1])
	t.pruefe(_wert(b) == 2 * Schmied.HITZE_TREFFER - 2 * Schmied.HITZE_RUHE and boss.stand > 0, "danach heizt er wieder auf")


func _test_kampfende(t) -> void:
	# Der letzte Held fällt im Ausbruch.
	var b := _kampf(t, 1)
	b.players[0].max_hp = 1000
	b.players[0].hp = 200
	_setzen(b, Schmied.LEISTE - 1)
	_runde(t, b, [0])
	t.pruefe(b.is_over and not b.players[0].is_alive() and b.enemies[0].is_alive(), "der Ausbruch kann den Kampf beenden")
	# Der Schmied fällt mitten im Ausbruch an der Vergeltung.
	b = _kampf(t, 3)
	var boss := b.enemies[0]
	boss.add_status(Enums.Status.STUN, 1, 0)
	boss.boss_phase = 3
	for held in b.players:
		held.add_status(Enums.Status.THORNS, 9, 100)
	_setzen(b, Schmied.LEISTE - 1)
	t.runde(b, func(wer: Combatant) -> void:
		boss.hp = boss.max_hp
		b.basic_attack(wer, boss)
		boss.hp = 1)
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
	_setzen(b, Schmied.LEISTE - 1)
	var wunsch: Array = []
	t.runde(b, func(wer: Combatant) -> void:
		wunsch.append_array([b.regel.sim_ziel(wer), b.regel.sim_zurueckhalten(wer)])
		b.basic_attack(wer, begleiter))
	t.pruefe(_wert(b) == Schmied.LEISTE - 1 - Schmied.HITZE_RUHE, "wer den Begleiter trifft, kühlt den Schmied")
	t.pruefe(wunsch == [begleiter, false], "Sim: kurz vor der vollen Leiste auf den Begleiter")


func _test_sim(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		for kennt: bool in [true, false]:
			var b := _kampf(t, anzahl)
			var zeilen := _mitschreiben(b)
			var angriffe: Array[int] = [0]
			for i in 20:
				for held in b.players:
					held.hp = held.max_hp
				t.runde(b, func(wer: Combatant) -> void:
					if kennt and b.regel.sim_zurueckhalten(wer):
						b.concentrate(wer)
						return
					angriffe[0] += 1
					b.basic_attack(wer, b.enemies[0]))
			var ausbrueche := _zeilen_mit(zeilen, "Feuerausbruch!")
			if kennt:
				t.pruefe(ausbrueche == 0 and angriffe[0] >= 6 * anzahl, "Sim, %d Helden: 20 Runden ohne Ausbruch, %d Angriffe" % [anzahl, angriffe[0]])
			else:
				t.pruefe(ausbrueche >= 4, "wer immer angreift, löst ihn aus (%d mal)" % ausbrueche)
	var b := _kampf(t, 4)
	_setzen(b, Schmied.LEISTE - 1)
	b.enemies[0].stand = 4
	var haelt: Array[bool] = []
	t.runde(b, func(wer: Combatant) -> void:
		haelt.append(b.regel.sim_zurueckhalten(wer))
		b.basic_attack(wer, b.enemies[0]))
	t.pruefe(haelt == [false, false, false, false], "Sim: Reicht es zum Brechen, schlagen alle zu")
