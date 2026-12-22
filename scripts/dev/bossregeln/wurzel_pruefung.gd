extends RefCounted
## Prüft „Dornenrinde“ (scripts/combat/bossregeln/wurzel.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test.

const Wurzel := preload("res://scripts/combat/bossregeln/wurzel.gd")


func pruefe(t) -> void:
	_test_grenze(t)
	_test_deckel(t)
	_test_nur_direkte_treffer(t)
	_test_taumeln(t)
	_test_anzeige(t)
	_test_gefallene(t)
	_test_tod_des_bosses(t)
	_test_toedlich(t)
	_test_sim(t)
	_test_ganze_kaempfe(t)


# --- Bausteine -------------------------------------------------------------------

## Kampf gegen den Wurzelvater mit runden HP. Er ist dauerhaft betäubt: Was die
## Helden verlieren, kommt nur von den Dornen. Phase 3 ist seine letzte, es
## kommen also auch keine Begleiter.
func _kampf(t, anzahl := 4) -> Battle:
	var b: Battle = t.kampf(&"wurzel", t.helden(anzahl))
	var boss := b.enemies[0]
	boss.armor = 0
	boss.magic_resist = 0
	boss.max_hp = 100000
	boss.hp = boss.max_hp
	boss.boss_phase = 3
	boss.add_status(Enums.Status.STUN, 99, 0)
	return b


## Ein direkter Treffer, der den Boss diesen Anteil seiner Max-HP kostet.
func _treffen(b: Battle, held: Combatant, prozent: float) -> void:
	var boss := b.enemies[0]
	b._deal_damage(held, boss, boss.max_hp * prozent / 100.0 / b.stand_faktor(boss), Enums.DamageAxis.MAGICAL)


## Eine Runde, in der der erste Held den Boss so viel Prozent kostet. Liefert
## den HP-Verlust jedes Helden.
func _runde(t, b: Battle, prozent: float) -> Array[int]:
	b.enemies[0].hp = b.enemies[0].max_hp
	var vorher := _hp(b)
	t.runde(b, func(wer: Combatant) -> void:
		if wer == b.players[0] and prozent > 0.0:
			_treffen(b, wer, prozent))
	return _verlust(b, vorher)


func _hp(b: Battle) -> Array[int]:
	var liste: Array[int] = []
	for held in b.players:
		liste.append(held.hp)
	return liste


func _verlust(b: Battle, vorher: Array[int]) -> Array[int]:
	var liste: Array[int] = []
	for i in vorher.size():
		liste.append(vorher[i] - b.players[i].hp)
	return liste


## Derselbe Verlust bei allen.
func _alle(anzahl: int, menge: int) -> Array[int]:
	var liste: Array[int] = []
	for i in anzahl:
		liste.append(menge)
	return liste


func _grenze(anzahl: int) -> int:
	return Wurzel.GRENZE_PROZENT[anzahl - 1]


## Dornen je Held, wenn der Boss so viele Prozentpunkte über der Grenze liegt.
func _dornen(held: Combatant, anzahl: int, darueber: float) -> int:
	return roundi(held.max_hp * darueber * Wurzel.ANTEIL * Wurzel.HELDEN_PROZENT / anzahl / 100.0)


# --- Prüfungen -------------------------------------------------------------------

func _test_grenze(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		var b := _kampf(t, anzahl)
		var grenze := _grenze(anzahl)
		t.pruefe(b.regel_anzeige(b.enemies[0]).get("max") == grenze, "%d Helden: Grenze %d %% steht vor der ersten Runde" % [anzahl, grenze])
		t.pruefe(_runde(t, b, grenze) == _alle(anzahl, 0), "genau an der Grenze passiert nichts")
		var je_held := _dornen(b.players[0], anzahl, 1.0)
		var verlust := _runde(t, b, grenze + 1.0)
		t.pruefe(je_held > 0 and verlust == _alle(anzahl, je_held),
			"einen Punkt darüber verliert jeder %d HP (%s)" % [je_held, verlust])
		t.pruefe(_runde(t, b, 0.0) == _alle(anzahl, 0), "in der nächsten Runde zählt das nicht mehr")
	# Mehrere Treffer verschiedener Helden zählen zusammen und kommen als ein Schlag.
	var vier := _kampf(t)
	var zeilen: Array[String] = []
	vier.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	var vorher := _hp(vier)
	var soll := _dornen(vier.players[0], 4, 2.0)
	t.runde(vier, func(wer: Combatant) -> void: _treffen(vier, wer, (_grenze(4) + 2.0) / 4.0))
	t.pruefe(_verlust(vier, vorher) == _alle(4, soll), "die Treffer aller Helden zählen zusammen")
	var dornenzeilen := zeilen.filter(func(zeile: String) -> bool: return zeile.begins_with("Dornenrinde:"))
	t.pruefe(dornenzeilen.size() == 1 and String(dornenzeilen[0]).contains("Held 4 %d" % soll),
		"eine Logzeile mit Grund und Schaden")


func _test_deckel(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		var b := _kampf(t, anzahl)
		var bis_deckel := Wurzel.DECKEL_PROZENT * anzahl / (Wurzel.ANTEIL * Wurzel.HELDEN_PROZENT)
		var deckel := roundi(b.players[0].max_hp * Wurzel.DECKEL_PROZENT / 100.0)
		t.pruefe(_runde(t, b, minf(90.0, _grenze(anzahl) + 2.0 * bis_deckel)) == _alle(anzahl, deckel),
			"%d Helden: höchstens %d %% je Runde" % [anzahl, roundi(Wurzel.DECKEL_PROZENT)])


func _test_nur_direkte_treffer(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	boss.add_status(Enums.Status.BURN, 99, boss.max_hp)
	t.pruefe(_runde(t, b, 0.0) == _alle(4, 0) and boss.hp < boss.max_hp * (100 - _grenze(4)) / 100.0,
		"Brand über der Grenze löst keine Dornen aus")


func _test_taumeln(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	# Die Runde des Bruchs zählt noch, das Taumeln beginnt erst mit der nächsten.
	boss.stand = 1
	t.pruefe(_runde(t, b, _grenze(4) + 1.0) == _alle(4, _dornen(b.players[0], 4, 1.0)), "in der Runde des Bruchs gelten die Dornen")
	t.pruefe(b.taumelt_geplant(boss), "in der nächsten Runde taumelt er")
	t.pruefe(_runde(t, b, 80.0) == _alle(4, 0), "im Taumeln nicht, auch bei 80 %")
	t.pruefe(_runde(t, b, _grenze(4) + 1.0) == _alle(4, _dornen(b.players[0], 4, 1.0)), "danach gelten sie wieder")


func _test_anzeige(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	var staende: Array[Dictionary] = []
	staende.append(b.regel_anzeige(boss))
	t.runde(b, func(wer: Combatant) -> void:
		if wer != b.players[0]:
			return
		_treffen(b, wer, _grenze(4))
		staende.append(b.regel_anzeige(boss))
		_treffen(b, wer, 0.4)
		staende.append(b.regel_anzeige(boss)))
	staende.append(b.regel_anzeige(boss))
	var soll := [[0, false], [_grenze(4), false], [_grenze(4) + 1, true], [0, false]]
	for i in soll.size():
		t.pruefe(i < staende.size() and staende[i].get("art") == &"dornen" and staende[i].get("wert") == soll[i][0]
			and staende[i].get("max") == _grenze(4) and staende[i].get("warnung") == soll[i][1],
			"Anzeige %s" % ["vor der Runde", "an der Grenze", "darüber, aufgerundet", "nach der Runde wieder 0"][i])
	t.pruefe(b.regel_anzeige(b.players[0]).is_empty(), "keine Anzeige an den Helden")


func _test_gefallene(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	var vorher := _hp(b)
	t.runde(b, func(wer: Combatant) -> void:
		if wer == b.players[0]:
			b.players[3].hp = 0
			_treffen(b, wer, _grenze(4)))
	var verlust := _verlust(b, vorher)
	t.pruefe(verlust.slice(0, 3) == _alle(3, 0), "fällt jemand mitten in der Runde, bleibt die Grenze dieser Runde")
	t.pruefe(b.regel_anzeige(boss).get("max") == _grenze(3), "ab der nächsten gilt die kleinere")
	verlust = _runde(t, b, _grenze(3) + 1.0)
	t.pruefe(verlust.slice(0, 3) == _alle(3, _dornen(b.players[0], 3, 1.0)) and verlust[3] == 0,
		"die Dornen verteilen sich auf die drei Lebenden")


## Fällt er mitten in der Runde, bleiben die Dornen aus, auch wenn ein
## Begleiter den Kampf weiterführt.
func _test_tod_des_bosses(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	var begleiter := b._spawn_boss_add(boss)
	t.pruefe(begleiter != null, "ein Begleiter steht bereit")
	if begleiter == null:
		return
	b._queue.clear()  # er käme sonst vor der Runde dran
	begleiter.add_status(Enums.Status.STUN, 99, 0)
	var vorher := _hp(b)
	t.runde(b, func(wer: Combatant) -> void:
		if wer == b.players[0]:
			_treffen(b, wer, 50.0)
			boss.hp = 0)
	t.pruefe(not b.is_over and _verlust(b, vorher) == _alle(4, 0), "mit seinem Tod entfallen die Dornen dieser Runde")
	t.pruefe(b.regel.sim_ziel(b.players[0]) == null and not b.regel.sim_zurueckhalten(b.players[0]),
		"Sim: danach freie Wahl")


func _test_toedlich(t) -> void:
	var b := _kampf(t, 2)
	b.players[1].hp = 1
	_runde(t, b, _grenze(2) + 1.0)
	t.pruefe(not b.players[1].is_alive() and not b.is_over, "die Dornen können töten, der andere kämpft weiter")
	t.pruefe(b.regel_anzeige(b.enemies[0]).get("max") == _grenze(1), "danach gilt die Grenze für einen Helden")
	b.players[0].hp = 1
	_runde(t, b, _grenze(1) + 1.0)
	t.pruefe(b.is_over and not b.players[0].is_alive(), "fällt der letzte Held durch Dornen, ist der Kampf verloren")


func _test_sim(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	var held := b.players[0]
	t.runde(b)
	t.pruefe(b.regel.sim_ziel(held) == null and not b.regel.sim_zurueckhalten(held), "Sim: zu Rundenbeginn freie Wahl")
	_treffen(b, held, _grenze(4) * Wurzel.SIM_VORSICHT + 0.1)
	t.pruefe(b.regel.sim_ziel(held) == null and b.regel.sim_zurueckhalten(held), "Sim: kurz vor der Grenze hält sie sich zurück")
	var begleiter := b._spawn_boss_add(boss)
	t.pruefe(begleiter != null and b.regel.sim_ziel(held) == begleiter and not b.regel.sim_zurueckhalten(held),
		"Sim: mit Begleiter schlägt sie auf ihn")
	boss.taumel_bis = b.round_number
	t.pruefe(b.regel.sim_ziel(held) == boss and not b.regel.sim_zurueckhalten(held), "Sim: im Taumeln alles auf den Boss")


## Der Wurzelvater mit voller Kraft gegen sterbliche Helden, bis zum Ende. Jeder
## Held kostet ihn 5 % je Zug, jede Runde liegt also über der Grenze.
func _test_ganze_kaempfe(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		var party: Array[Combatant] = []
		for i in anzahl:
			party.append(t.held("Held %d" % (i + 1), 8000))
		var b: Battle = t.kampf(&"wurzel", party)
		var boss := b.enemies[0]
		var runden := 0
		while not b.is_over and runden < 60:
			runden += 1
			t.runde(b, func(wer: Combatant) -> void:
				if boss.is_alive():
					_treffen(b, wer, 5.0))
			for gegner in b.enemies.duplicate():
				if not b.is_over and gegner != boss and gegner.is_alive():
					@warning_ignore("integer_division")
					gegner.take_damage(maxi(1, gegner.max_hp / 4))
		t.pruefe(b.is_over, "%d Helden: Kampf endet nach %d Runden" % [anzahl, runden])
