extends RefCounted
## Prüft „Hofstaat“ (scripts/combat/bossregeln/koenig.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test.

const Koenig := preload("res://scripts/combat/bossregeln/koenig.gd")


func pruefe(t) -> void:
	t.pruefe_abschwaechung(&"koenig", Koenig.ZAUBER_SCHADEN)
	_test_aufladung(t)
	_test_mana(t)
	_test_aufbau(t)
	_test_treffer(t)
	_test_diener_fallen(t)
	_test_alle_auf_einmal(t)
	_test_phasen(t)
	_test_volle_buehne(t)
	_test_gefallen_im_taumeln(t)
	_test_koenig_zuerst(t)
	_test_sim(t)


# --- Bausteine -------------------------------------------------------------------

## Kampf gegen den Hofstaat: alle schlagen nur einfach zu, der König hält viel aus.
func _kampf(t, anzahl: int) -> Battle:
	var b: Battle = t.kampf(&"koenig", t.helden(anzahl))
	for gegner in b.enemies:
		gegner.skills = [] as Array[Skill]
		gegner.charge_cooldown = 999
	var boss := b.enemies[0]
	boss.max_hp = 100000000
	boss.hp = boss.max_hp
	return b


func _diener(b: Battle) -> Array[Combatant]:
	var liste: Array[Combatant] = []
	for gegner in b.enemies:
		if gegner.boss_figur == &"diener" and gegner.is_alive():
			liste.append(gegner)
	return liste


## Lässt so viele lebende Diener auf einmal fallen.
func _faellen(b: Battle, anzahl: int) -> void:
	var liste := _diener(b)
	for i in mini(anzahl, liste.size()):
		liste[i].hp = 0
	b._check_battle_end()


func _hof(b: Battle, leben: int, von: int) -> bool:
	var daten := b.regel_anzeige(b.enemies[0])
	return daten.get("art") == &"hofstaat" and daten.get("wert") == leben and daten.get("max") == von


func _zeilen_mit(zeilen: Array[String], text: String) -> int:
	var zahl := 0
	for zeile in zeilen:
		zahl += 1 if zeile.contains(text) else 0
	return zahl


# --- Prüfungen -------------------------------------------------------------------

func _test_aufbau(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var diener := _diener(b)
	t.pruefe(diener.size() == Koenig.DIENER and b.enemies.size() == Koenig.DIENER + 1, "drei Diener stehen beim König")
	var normal := EnemyFactory.build(EnemyLibrary.get_archetype(&"skelett"), maxi(1, boss.level + Koenig.DIENER_STUFE),
		b.rng, [], -1, Enums.Element.NONE, false)
	for d in diener:
		t.pruefe(d.display_name == "Diener des Throns" and d.level == normal.level
			and not d.is_boss and not d.ist_bossgegner and not d.is_summon,
			"Diener: Name, Stufe %d, normaler Gegner" % d.level)
		t.pruefe(d.hp == d.max_hp and d.max_hp == roundi(normal.max_hp * Koenig.DIENER_HP), "Diener: %d HP statt %d" % [d.max_hp, normal.max_hp])
	t.pruefe(_hof(b, Koenig.DIENER, Koenig.DIENER), "Anzeige am König: alle Diener leben")
	t.pruefe(b.regel_anzeige(diener[0]).is_empty(), "keine Anzeige an den Dienern")


## Treffer nehmen nichts, solange einer lebt; danach wieder.
func _test_treffer(t) -> void:
	var b := _kampf(t, 4)
	var boss := b.enemies[0]
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	var hp := boss.hp
	for i in 2:
		t.runde(b, func(wer: Combatant) -> void: b.basic_attack(wer, boss))
	t.pruefe(boss.hp < hp and boss.stand == boss.stand_max, "acht Treffer: Schaden ja, Standfestigkeit nein")
	t.pruefe(_zeilen_mit(zeilen, "solange ein Diener lebt") == 1, "der Grund steht genau einmal im Log")
	# Auch der letzte lebende Diener schützt noch.
	_faellen(b, 2)
	var stand := boss.stand
	b.basic_attack(b.players[0], boss)
	t.pruefe(_hof(b, 1, Koenig.DIENER) and stand > 0 and boss.stand == stand, "ein einziger Diener genügt")


## Einer nach dem anderen, durch echte Angriffe und mit einem einzigen Helden.
func _test_diener_fallen(t) -> void:
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	for i in Koenig.DIENER:
		var vorher := boss.stand
		t.runde(b, func(wer: Combatant) -> void:
			var opfer := _diener(b)[0]
			opfer.hp = 1
			b.basic_attack(wer, opfer))
		t.pruefe(_hof(b, Koenig.DIENER - 1 - i, Koenig.DIENER), "Diener %d fällt, die Anzeige zählt mit" % (i + 1))
		if i < Koenig.DIENER - 1:
			t.pruefe(vorher - boss.stand == Koenig.STAND_JE_DIENER and boss.taumel_bis == 0,
				"er nimmt dem König %d Standfestigkeit" % Koenig.STAND_JE_DIENER)
	t.pruefe(boss.stand == 0 and b.taumelt_geplant(boss), "beim dritten bricht der König")
	# Taumeln, danach volle Leiste und gewöhnliche Treffer.
	var im_taumeln: Array[bool] = []
	t.runde(b, func(wer: Combatant) -> void:
		im_taumeln.append(b.taumelt(boss))
		b.basic_attack(wer, boss))
	t.pruefe(im_taumeln.size() == 1 and im_taumeln[0], "in der nächsten Runde taumelt er")
	var staende: Array[int] = []
	t.runde(b, func(wer: Combatant) -> void:
		staende.append(boss.stand)
		b.basic_attack(wer, boss)
		staende.append(boss.stand))
	t.pruefe(staende.size() == 2 and staende[0] == boss.stand_max, "danach gilt wieder die volle Leiste")
	t.pruefe(staende.size() == 2 and staende[1] == staende[0] - 1, "ohne Diener nehmen Treffer wieder Standfestigkeit")


func _test_alle_auf_einmal(t) -> void:
	for zusammen: int in [2, 3]:
		var b := _kampf(t, 4)
		var boss := b.enemies[0]
		var zeilen: Array[String] = []
		b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
		t.runde(b)
		_faellen(b, zusammen)
		if zusammen < Koenig.DIENER:
			t.pruefe(boss.stand == boss.stand_max - zusammen * Koenig.STAND_JE_DIENER, "zwei auf einmal zählen doppelt")
			_faellen(b, Koenig.DIENER)
		t.pruefe(boss.stand == 0 and b.taumelt_geplant(boss) and _hof(b, 0, Koenig.DIENER),
			"%d auf einmal: beim dritten gebrochen" % zusammen)
		t.pruefe(_zeilen_mit(zeilen, "ist gebrochen") == 1 and _zeilen_mit(zeilen, "Ein Diener ist gefallen") == Koenig.DIENER,
			"eine Logzeile je Diener, einmal gebrochen")


## Phase 2 und 3 rufen je einen Diener; ein Held genügt für den Test.
func _test_phasen(t) -> void:
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	var phase := 1
	for anteil: float in [0.6, 0.3]:
		phase += 1
		t.runde(b, func(wer: Combatant) -> void:
			boss.hp = roundi(boss.max_hp * anteil)
			b.basic_attack(wer, boss))
		var leben := Koenig.DIENER + phase - 1
		t.pruefe(boss.boss_phase == phase and b.enemies.size() == leben + 1, "Phase %d bringt genau einen Gegner" % phase)
		t.pruefe(_hof(b, leben, leben), "es ist ein Diener, die Anzeige zählt %d" % leben)
		t.pruefe(b._zug_begonnen.has(b.enemies[-1]), "er handelt noch in dieser Runde")
	t.pruefe(_zeilen_mit(zeilen, "herbei!") == 2, "eine Logzeile je gerufenem Diener")
	t.pruefe(boss.stand == boss.stand_max, "der Neue schützt den König wie die anderen")
	# Drei Tode brechen ihn, auch wenn noch welche stehen.
	_faellen(b, Koenig.DIENER)
	t.pruefe(boss.stand == 0 and _diener(b).size() == 2, "der dritte Tod bricht ihn, zwei Diener stehen noch")


func _test_volle_buehne(t) -> void:
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	var art := EnemyLibrary.get_archetype(&"skelett")
	while b._living(b.enemies).size() < EnemyFactory.BOSS_RUF_MAX_GEGNER:
		b.regel_gegner_dazu(EnemyFactory.build(art, 1, b.rng))
	var zahl := b.enemies.size()
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	t.runde(b, func(wer: Combatant) -> void:
		boss.hp = roundi(boss.max_hp * 0.6)
		b.basic_attack(wer, boss))
	t.pruefe(boss.boss_phase == 2 and b.enemies.size() == zahl, "volle Bühne: in Phase 2 kommt niemand dazu")
	t.pruefe(_zeilen_mit(zeilen, "herbei!") == 0 and _hof(b, Koenig.DIENER, Koenig.DIENER), "keine Logzeile, die Zählung stimmt")
	_faellen(b, Koenig.DIENER)
	t.pruefe(boss.stand == 0, "die drei Diener brechen ihn trotzdem")


## Ein Diener, der im Taumeln fällt, nimmt nichts; spätere wieder nur ihren Teil.
func _test_gefallen_im_taumeln(t) -> void:
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	t.runde(b, func(_wer: Combatant) -> void: _faellen(b, Koenig.DIENER))
	t.pruefe(boss.stand == 0, "gebrochen")
	t.runde(b, func(wer: Combatant) -> void:
		boss.hp = roundi(boss.max_hp * 0.6)
		b.basic_attack(wer, boss)
		_faellen(b, 1))
	t.pruefe(boss.boss_phase == 2 and _hof(b, 0, Koenig.DIENER) and boss.stand == 0,
		"der Diener aus Phase 2 fällt im Taumeln ohne Wirkung")
	var staende: Array[int] = []
	t.runde(b, func(wer: Combatant) -> void:
		staende.append(boss.stand)
		boss.hp = roundi(boss.max_hp * 0.3)
		b.basic_attack(wer, boss)
		staende.append(boss.stand)
		_faellen(b, 1)
		staende.append(boss.stand))
	t.pruefe(staende.size() == 3 and staende[0] == boss.stand_max, "nach dem Taumeln volle Leiste")
	t.pruefe(staende.size() == 3 and staende[1] - staende[2] == Koenig.STAND_JE_DIENER,
		"der Diener aus Phase 3 nimmt wieder nur %d" % Koenig.STAND_JE_DIENER)


func _test_koenig_zuerst(t) -> void:
	var b := _kampf(t, 1)
	var boss := b.enemies[0]
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	boss.hp = 0
	b._check_battle_end()
	t.pruefe(not b.is_over and b.regel_anzeige(boss).is_empty(), "fällt der König zuerst, kämpfen die Diener weiter")
	t.runde(b)
	_faellen(b, Koenig.DIENER)
	t.pruefe(b.is_over and _zeilen_mit(zeilen, "Standfestigkeit") == 0, "danach zählen ihre Tode nur noch für den Sieg")


## Wer der Regel folgt, bricht den König auch allein.
func _test_sim(t) -> void:
	for anzahl: int in [1, 4]:
		var b := _kampf(t, anzahl)
		var boss := b.enemies[0]
		for held in b.players:
			held.stats.strength = 1000000
		var runden := 0
		while boss.stand > 0 and runden < 10:
			runden += 1
			t.runde(b, func(wer: Combatant) -> void:
				var ziel: Combatant = b.regel.sim_ziel(wer)
				if ziel == null:
					b.defend(wer)
				else:
					b.basic_attack(wer, ziel))
		t.pruefe(b.taumelt_geplant(boss) and _diener(b).is_empty() and boss.hp == boss.max_hp,
			"Sim mit %d Helden: erst die Diener, gebrochen nach Runde %d" % [anzahl, runden])
		var ziele: Array[Combatant] = []
		t.runde(b, func(wer: Combatant) -> void: ziele.append(b.regel.sim_ziel(wer)))
		t.pruefe(ziele.size() == anzahl and ziele.count(boss) == anzahl, "im Taumeln schlagen alle auf den König")


func _test_aufladung(t) -> void:
	var b: Battle = t.kampf(&"koenig", t.helden(1))
	t.pruefe(b.regel.schaden_faktor(b.enemies[0], b.players[0], false) == 1.0, "seine Angriffe sonst wie immer")
	b.aufladung_bricht_los = true
	t.pruefe(b.regel.schaden_faktor(b.enemies[0], b.players[0], false) == Koenig.AUFLADUNG_SCHADEN
		and b.regel.schaden_faktor(b.players[0], b.enemies[0], false) == 1.0, "nur die Aufladung ist schwächer")


## Seine MP-Kosten wachsen mit dem Schaden aus der Tabelle, sein Mana nicht.
func _test_mana(t) -> void:
	var b: Battle = t.kampf(&"koenig", t.helden(1))
	var boss := b.enemies[0]
	for skill in boss.skills:
		if Koenig.ZAUBER_SCHADEN.has(String(skill.get_meta(&"fx_id", ""))):
			var kosten := skill.get_mp_cost(boss)
			t.pruefe(kosten <= boss.max_mp, "%s: das Mana reicht (%d von %d)" % [skill.display_name, kosten, boss.max_mp])
