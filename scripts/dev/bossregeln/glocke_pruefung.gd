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


## Mit voller Glocke: Zwischen Aufladen und Entfesseln liegt immer ein
## Rundenwechsel, sonst gäbe die Party dazwischen keine Befehle.
func _test_aufladung(t) -> void:
	for pause in range(1, Battle.BOSS_CHARGE_COOLDOWN + 1):
		var b := _kampf(t)
		var boss := b.enemies[0]
		_voll(t, b)
		boss.charge_cooldown = pause
		var geladen: Array[int] = []
		var entfesselt: Array[int] = []
		b.effekt.connect(func(daten: Dictionary) -> void:
			if daten.get("art") == &"aufladung":
				geladen.append(b.round_number)
			elif daten.get("art") == &"entfesselt":
				entfesselt.append(b.round_number))
		for i in 8:
			for held in b.players:
				held.hp = held.max_hp
			_runde(b)
		var getrennt := not geladen.is_empty() and not entfesselt.is_empty()
		for i in mini(geladen.size(), entfesselt.size()):
			getrennt = getrennt and entfesselt[i] == geladen[i] + 1
		t.pruefe(getrennt, "volle Glocke, Pause %d: lädt in den Runden %s, entfesselt in %s" % [pause, str(geladen), str(entfesselt)])
	# Zwischen seinen beiden Zügen betäubt: Der zweite fällt aus, die Aufladung auch.
	var b := _kampf(t)
	var boss := b.enemies[0]
	_voll(t, b)
	boss.charge_active = true
	boss.add_status(Enums.Status.STUN, 1, 0)
	t.pruefe(b._zusatzzug_faellt_aus(boss) and not boss.charge_active, "Betäubung vor dem zweiten Zug bricht die Aufladung")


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
	t.pruefe(_schlaege(b) == 0, "Brechen setzt die Schläge auf null")
	t.pruefe(folge.count(boss) == 1, "der zweite Zug dieser Runde entfällt, der erste bleibt")
	t.pruefe(b.upcoming_turns(20).count(boss) == 1, "auch die Vorschau zeigt ihn nur noch einmal")
	folge = _runde(b)
	t.pruefe(folge.count(boss) == 0 and _schlaege(b) == 0, "im Taumeln kein Zug und kein Schlag")
	folge = _runde(b)
	t.pruefe(folge.count(boss) == 1 and _schlaege(b) == 1, "steht er wieder, beginnt er bei eins")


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
	t.pruefe(b.regel.sim_ziel(held) == null, "Sim: anfangs freie Zielwahl")
	for i in Glocke.SIM_BRECHEN_AB:
		_runde(b)
	t.pruefe(b.regel.sim_ziel(held) == boss, "Sim: ab %d Schlägen auf den Wächter" % Glocke.SIM_BRECHEN_AB)
	t.pruefe(not b.regel.sim_zurueckhalten(held), "Sim: niemand hält sich zurück")
	boss.hp = 0
	t.pruefe(b.regel.sim_ziel(held) == null, "Sim: kein toter Wächter als Ziel")
