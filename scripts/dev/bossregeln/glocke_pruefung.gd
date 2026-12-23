extends RefCounted
## Prüft „Glockenschlag“ (scripts/combat/bossregeln/glocke.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test. Die Helden sind schneller als
## der Wächter: Er handelt nach ihnen.

const Glocke := preload("res://scripts/combat/bossregeln/glocke.gd")


func pruefe(t) -> void:
	_test_schlaege(t, 4)
	_test_schlaege(t, 1)
	_test_aussetzen(t)
	_test_brechen(t)
	_test_taumeln(t)
	_test_skills_und_phasen(t)
	_test_zwischen_den_zuegen(t)
	_test_aufladung(t)
	_test_begleiter_und_tod(t)
	_test_sim(t)


# --- Bausteine -------------------------------------------------------------------

## Kampf gegen den Wächter, dessen Angriffe je Treffer nur wenige HP kosten.
func _kampf(t, anzahl := 4) -> Battle:
	var b: Battle = t.kampf(&"glocke", t.helden(anzahl))
	var boss := b.enemies[0]
	boss.stats.strength = 0
	boss.stats.intelligence = 0
	boss.innate_weapon_damage = 0
	boss.innate_spell_damage = 0
	boss.skills = [] as Array[Skill]
	boss.charge_cooldown = 99
	return b


## Spielt eine Runde wie t.runde und liefert, wer der Reihe nach gehandelt hat.
func _runde(b: Battle, befehl := Callable()) -> Array[Combatant]:
	var folge: Array[Combatant] = []
	var wer := b.next_turn()
	while wer != null:
		folge.append(wer)
		if not wer.is_player:
			b.ai_take_turn(wer)
		elif befehl.is_valid():
			befehl.call(wer)
		else:
			b.defend(wer)
		wer = b.next_turn(true)
	b.runden_schutz_aufheben()
	return folge


func _schlaege(b: Battle) -> int:
	return int(b.regel_anzeige(b.enemies[0]).get("wert", -1))


## Spielt, bis die Glocke voll ist.
func _voll(t, b: Battle) -> void:
	for i in Glocke.SCHLAEGE_MAX:
		_runde(b)
	t.pruefe(_schlaege(b) == Glocke.SCHLAEGE_MAX, "nach %d Runden ist die Glocke voll" % Glocke.SCHLAEGE_MAX)


# --- Prüfungen -------------------------------------------------------------------

func _test_schlaege(t, anzahl: int) -> void:
	var b := _kampf(t, anzahl)
	var boss := b.enemies[0]
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	t.pruefe(_schlaege(b) == 0, "%d Helden: beginnt bei null Schlägen" % anzahl)
	for i in Glocke.SCHLAEGE_MAX:
		var vorschau := b.upcoming_turns(20)
		var folge := _runde(b)
		t.pruefe(folge.count(boss) == 1 and folge == vorschau, "Runde %d: ein Zug, wie in der Vorschau" % (i + 1))
		var anzeige := b.regel_anzeige(boss)
		t.pruefe(anzeige.get("art") == &"schlag" and anzeige.get("wert") == i + 1
			and anzeige.get("max") == Glocke.SCHLAEGE_MAX
			and anzeige.get("warnung") == (i + 1 == Glocke.SCHLAEGE_MAX), "Anzeige nach Schlag %d" % (i + 1))
	for i in 2:
		var vorschau := b.upcoming_turns(20)
		var folge := _runde(b)
		t.pruefe(folge.count(boss) == 2 and folge == vorschau,
			"danach zwei Züge je Runde, wie in der Vorschau (%d)" % (i + 1))
	t.pruefe(_schlaege(b) == Glocke.SCHLAEGE_MAX, "mehr als %d zählen nicht" % Glocke.SCHLAEGE_MAX)
	var schlagzeilen := zeilen.filter(func(zeile: String) -> bool: return zeile.begins_with("Die Glocke schlägt"))
	t.pruefe(schlagzeilen.size() == Glocke.SCHLAEGE_MAX, "eine Logzeile je Schlag")
	t.pruefe(not schlagzeilen.is_empty() and String(schlagzeilen[-1]).contains("zweimal je Runde"),
		"die letzte nennt die Folge")
	t.pruefe(b.regel_anzeige(b.players[0]).is_empty(), "keine Anzeige an den Helden")


## Er lädt nie auf, auch wenn seine Pause schon abgelaufen ist.
func _test_aufladung(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	boss.charge_cooldown = 1
	var geladen: Array[int] = []
	b.effekt.connect(func(daten: Dictionary) -> void:
		if daten.get("art") == &"aufladung":
			geladen.append(b.round_number))
	for i in Battle.BOSS_CHARGE_COOLDOWN * 3:
		for held in b.players:
			held.hp = held.max_hp
		_runde(b)
	t.pruefe(geladen.is_empty() and not boss.charge_active, "keine Aufladung in %d Runden" % (Battle.BOSS_CHARGE_COOLDOWN * 3))
	# Zwischen seinen beiden Zügen betäubt: Der zweite fällt aus.
	b = _kampf(t)
	boss = b.enemies[0]
	_voll(t, b)
	boss.add_status(Enums.Status.STUN, 1, 0)
	t.pruefe(b._zusatzzug_faellt_aus(boss), "Betäubung vor dem zweiten Zug: Er fällt aus")


func _test_aussetzen(t) -> void:
	for status: Enums.Status in [Enums.Status.STUN, Enums.Status.FROZEN]:
		var name := Battle.status_display_name(status)
		var b := _kampf(t)
		var boss := b.enemies[0]
		_runde(b)
		boss.add_status(status, 1, 0)
		var folge := _runde(b)
		t.pruefe(folge.count(boss) == 0 and _schlaege(b) == 1, "%s: Er setzt aus, der Schlag zählt nicht" % name)
		_runde(b)
		t.pruefe(_schlaege(b) == 2, "%s: Danach zählt er weiter" % name)
		b = _kampf(t)
		boss = b.enemies[0]
		_voll(t, b)
		boss.add_status(status, 1, 0)
		folge = _runde(b)
		t.pruefe(folge.count(boss) == 0, "%s mit voller Glocke: Beide Züge fallen aus" % name)
		folge = _runde(b)
		t.pruefe(folge.count(boss) == 2 and _schlaege(b) == Glocke.SCHLAEGE_MAX,
			"%s: In der Runde darauf handelt er wieder zweimal" % name)


func _test_brechen(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	_voll(t, b)
	# Noch vor seinem ersten Zug gebrochen.
	var folge := _runde(b, func(wer: Combatant) -> void: b.stand_senken(boss, 99, wer))
	t.pruefe(_schlaege(b) == Glocke.SCHLAEGE_MAX, "nach dem Bruch bleiben die Schläge bis zum Taumeln stehen")
	t.pruefe(folge.count(boss) == 1, "der zweite Zug dieser Runde entfällt, der erste bleibt")
	t.pruefe(b.upcoming_turns(20).count(boss) == 1, "auch die Vorschau zeigt ihn nur noch einmal")
	folge = _runde(b)
	t.pruefe(folge.count(boss) == 0 and _schlaege(b) == 0, "im Taumeln kein Zug, danach null Schläge")
	folge = _runde(b)
	t.pruefe(folge.count(boss) == 1 and _schlaege(b) == 1, "steht er wieder, beginnt er bei eins")
	# In der Runde des Bruchs zählt sein Zug nicht mehr als Schlag.
	b = _kampf(t)
	boss = b.enemies[0]
	_runde(b)
	_runde(b, func(wer: Combatant) -> void: b.stand_senken(boss, 99, wer))
	t.pruefe(_schlaege(b) == 1, "gebrochen zählt sein Zug nicht als Schlag")


## Dreifacher Schaden je Schlag, mindestens dreifach; steht er, gilt nichts davon.
func _test_taumeln(t) -> void:
	for anzahl in Glocke.SCHLAEGE_MAX + 1:
		var b := _kampf(t)
		var boss := b.enemies[0]
		var held := b.players[0]
		for i in anzahl:
			_runde(b)
		t.pruefe(b.regel.schaden_faktor(held, boss, true) == 1.0, "%d Schläge, er steht: Faktor 1" % anzahl)
		_runde(b, func(wer: Combatant) -> void: b.stand_senken(boss, 99, wer))
		var soll := float(maxi(1, anzahl))
		t.pruefe(b.regel.schaden_faktor(held, boss, true) == soll, "%d Schläge: Vorschau vor dem Taumeln ×%d" % [anzahl, roundi(3 * soll)])
		var gesehen: Array[float] = []
		_runde(b, func(wer: Combatant) -> void:
			gesehen.append(b.stand_faktor(boss) * b.regel.schaden_faktor(wer, boss, false))
			b.defend(wer))
		t.pruefe(gesehen.size() == 4 and gesehen.all(func(f: float) -> bool: return is_equal_approx(f, Battle.TAUMEL_SCHADEN * soll)),
			"%d Schläge: im Taumeln für jeden Helden ×%d" % [anzahl, roundi(3 * soll)])
		t.pruefe(b.regel.schaden_faktor(held, boss, true) == 1.0 and b.regel.schaden_faktor(boss, held, false) == 1.0,
			"%d Schläge: danach wieder Faktor 1, sein eigener Schaden bleibt gleich" % anzahl)


func _test_skills_und_phasen(t) -> void:
	var regel := Glocke.new()
	for stufe in [1, 35]:
		var liste := regel.skills(stufe)
		t.pruefe(not liste.is_empty() and liste.all(func(s: Skill) -> bool: return s.has_source(Enums.SkillSource.WEAPON)),
			"Stufe %d: nur Angriffe mit der Waffe" % stufe)
	t.pruefe_abschwaechung(&"glocke", {})
	var b := _kampf(t)
	var boss := b.enemies[0]
	b._enter_boss_phase(boss, 2)
	t.pruefe(boss.boss_phase == 2 and not boss.has_status(Enums.Status.ATK_UP) and b.enemies.size() == 2,
		"Phase 2 ruft einen Begleiter und stärkt ihn nicht")


## Bruch, nachdem er schon einmal gehandelt hat.
func _test_zwischen_den_zuegen(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	_voll(t, b)
	var wer := b.next_turn()
	while wer != null and wer != boss:
		b.defend(wer)
		wer = b.next_turn(true)
	t.pruefe(wer == boss and b.upcoming_turns(20, true) == ([boss] as Array[Combatant]),
		"nach seinem ersten Zug steht noch der zweite aus")
	b.ai_take_turn(boss)
	b.stand_senken(boss, 99)
	t.pruefe(b.next_turn(true) == null, "zwischen den Zügen gebrochen: Der zweite entfällt")
	b.runden_schutz_aufheben()


func _test_begleiter_und_tod(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	_runde(b, func(wer: Combatant) -> void:
		if boss.boss_phase == 1:
			boss.hp = roundi(boss.max_hp * 0.6)
			b.basic_attack(wer, boss)
			t.pruefe(boss.boss_phase == 2 and b.enemies.size() == 2, "Phase 2 ruft einen Begleiter"))
	t.pruefe(_schlaege(b) == 1, "der Phasenwechsel ändert die Schläge nicht")
	for i in Glocke.SCHLAEGE_MAX - 1:
		_runde(b)
	t.pruefe(b.upcoming_turns(20).count(boss) == 2, "die Glocke ist voll")
	var folge := _runde(b, func(_wer: Combatant) -> void: boss.hp = 0)
	t.pruefe(folge.count(boss) == 0 and not b.is_over, "mitten in der Runde gefallen handelt er nicht mehr, der Begleiter kämpft weiter")
	t.pruefe(b.upcoming_turns(20).count(boss) == 0 and _runde(b).count(boss) == 0, "auch in der nächsten Runde nicht")


func _test_sim(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	var held := b.players[0]
	t.pruefe(b.regel.sim_ziel(held) == null and not b.regel.sim_zurueckhalten(held), "Sim: volle Leiste, freie Wahl")
	boss.stand = 1
	t.pruefe(b.regel.sim_ziel(held) == null and b.regel.sim_zurueckhalten(held) and b.regel.sim_schonen(held),
		"Sim: Der nächste Treffer bräche ihn zu früh, der Held hält sich zurück")
	boss.stand = boss.stand_max
	_voll(t, b)
	boss.stand = 1
	t.pruefe(b.regel.sim_ziel(held) == boss and not b.regel.sim_zurueckhalten(held) and b.regel.sim_brechen(held),
		"Sim: mit vollen Schlägen auf den Wächter")
	boss.hp = 0
	t.pruefe(b.regel.sim_ziel(held) == null and not b.regel.sim_brechen(held), "Sim: kein toter Wächter als Ziel")
