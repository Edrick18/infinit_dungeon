extends RefCounted
## Prüfung der Kampfregel „Gelege“ (scripts/combat/bossregeln/weberin.gd),
## gerufen vom grosse_bosse_selftest (t).

const ID := &"weberin"
const Regel := preload("res://scripts/combat/bossregeln/weberin.gd")


func pruefe(t) -> void:
	_test_gelege(t)
	_test_zerstoeren(t)
	_test_brechen(t)
	_test_gebrochen_legt_nicht(t)
	_test_volle_buehne(t)
	_test_phasen(t)
	_test_kampfende(t)
	_test_beute(t)
	_test_ein_held(t)
	_test_sim(t)


# --- Hilfen ---------------------------------------------------------------------------

func _kokons(b: Battle) -> Array[Combatant]:
	var liste: Array[Combatant] = []
	for g in b.enemies:
		if g.boss_figur == &"kokon" and g.is_alive():
			liste.append(g)
	return liste


## Geschlüpfte (oder vom Test gestellte) Begleiter, lebend, in Reihenfolge.
func _begleiter(b: Battle) -> Array[Combatant]:
	var liste: Array[Combatant] = []
	for g in b.enemies:
		if not g.is_boss and not g.is_summon and g.is_alive():
			liste.append(g)
	return liste


func _leben(liste: Array[Combatant]) -> int:
	var summe := 0
	for c in liste:
		summe += c.hp
	return summe


func _spinne(b: Battle) -> Combatant:
	return EnemyFactory.build(EnemyLibrary.get_archetype(Regel.SCHLUEPFLING), 1, b.rng)


# --- Prüfungen ------------------------------------------------------------------------

func _test_gelege(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var boss := b.enemies[0]
	t.pruefe(b.enemies.size() == 1, "die Weberin beginnt allein")
	# Alles, was von einem Kokon ausgeht und einen Helden trifft.
	var angriffe: Array = []
	b.effekt.connect(func(daten: Dictionary) -> void:
		var von: Combatant = daten["von"]
		var an: Combatant = daten["an"]
		if von != null and an != null and von.boss_figur == &"kokon" and an.is_player:
			angriffe.append(daten["art"]))
	var vorher := _leben(b.players)
	t.runde(b)
	var kokons := _kokons(b)
	t.pruefe(b.round_number == Regel.ERSTES_GELEGE and kokons.size() == Regel.KOKONS_JE_GELEGE,
		"in Runde 1 legt sie zwei Kokons (%d)" % kokons.size())
	t.pruefe(_leben(b.players) == vorher, "das Legen verbraucht ihren Zug")
	if kokons.size() < 2:
		return
	var erster := kokons[0]
	t.pruefe(erster.display_name == Loc.pick("Kokon", "Cocoon") and erster.is_summon and erster.summoner == null,
		"Kokon heißt so und zählt nicht für den Sieg")
	t.pruefe(erster.max_hp == maxi(1, roundi(boss.max_hp * Regel.KOKON_HP)) and erster.hp == erster.max_hp,
		"Kokon hat %d HP (Weberin %d)" % [erster.max_hp, boss.max_hp])
	var stand := b.regel_anzeige(erster)
	t.pruefe(stand.get("art") == &"kokon" and stand.get("runden") == 2 and not stand.get("warnung"),
		"Anzeige: schlüpft in 2 Runden")
	t.pruefe(b.regel_anzeige(boss).is_empty(), "an der Weberin steht nichts")
	t.runde(b)
	stand = b.regel_anzeige(erster)
	t.pruefe(_kokons(b).size() == 2 and stand.get("runden") == 1 and stand.get("warnung") == true,
		"nach einer ganzen Runde: noch 1 Runde, mit Warnung")
	# Auch wer nach den Kokons handelt (Wucht), trifft sie noch.
	for held in b.players:
		held.stats.agility = -1000
	var gesehen: Array[int] = []
	t.runde(b, func(wer: Combatant) -> void:
		gesehen.append(_kokons(b).size())
		b.defend(wer))
	t.pruefe(gesehen.size() == 4 and gesehen.count(2) == 4, "bis zum Rundenende sind beide noch da %s" % str(gesehen))
	var begleiter := _begleiter(b)
	t.pruefe(_kokons(b).is_empty() and not b.enemies.has(erster), "nach zwei ganzen Runden sind die Kokons weg")
	t.pruefe(begleiter.size() == 2, "aus zwei Kokons schlüpfen zwei Begleiter (%d)" % begleiter.size())
	for g in begleiter:
		t.pruefe(g.archetype_id == Regel.SCHLUEPFLING and g.level == boss.level - Regel.SCHLUEPFLING_STUFE,
			"Schlüpfling %s auf Stufe %d" % [g.display_name, g.level])
	t.pruefe(angriffe.is_empty(), "ein Kokon greift nie an")
	t.runde(b)
	t.pruefe(_kokons(b).is_empty(), "in Runde 4 kein neues Gelege")
	# Eine Entfesselung geht vor, dann kommt das Gelege eine Runde später.
	t.runde(b)
	if _kokons(b).is_empty():
		t.runde(b)
	t.pruefe(_kokons(b).size() == 2, "nächstes Gelege nach %d Runden (Runde %d)" % [Regel.GELEGE_ABSTAND, b.round_number])


func _test_zerstoeren(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	t.runde(b)
	var opfer := _kokons(b)[0]
	var stand_vorher := b.enemies[0].stand
	opfer.hp = 1
	b.basic_attack(b.players[0], opfer)
	t.pruefe(not opfer.is_alive() and not b.is_over, "ein Kokon lässt sich zerstören")
	t.pruefe(b.enemies[0].stand == stand_vorher and opfer.stand_max == 0, "Treffer auf Kokons nehmen keine Standfestigkeit")
	t.pruefe(b.regel_anzeige(opfer).is_empty(), "am zerstörten Kokon steht nichts mehr")
	t.runde(b)
	t.pruefe(not b.enemies.has(opfer), "der zerstörte Kokon ist zur nächsten Runde abgeräumt")
	t.runde(b)
	t.pruefe(_begleiter(b).size() == 1, "nur aus dem anderen schlüpft etwas")


func _test_brechen(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var boss := b.enemies[0]
	t.runde(b)
	boss.stand = 1
	var gesehen: Array[int] = []
	t.runde(b, func(wer: Combatant) -> void:
		gesehen.append(_kokons(b).size())
		boss.statuses.clear()  # ein Schild finge den Treffer ab
		b.basic_attack(wer, boss))
	t.pruefe(gesehen.size() == 4 and gesehen[0] == 2 and gesehen[1] == 0,
		"beim Brechen zerfallen die Kokons gleich nach der Aktion %s" % str(gesehen))
	t.runde(b)
	t.pruefe(_begleiter(b).is_empty() and b.enemies.size() == 1, "aus zerfallenen Kokons schlüpft nichts")

	# Zwischen zwei Runden gebrochen: zum nächsten Rundenbeginn.
	var c: Battle = t.kampf(ID, t.helden(2))
	t.runde(c)
	c.stand_senken(c.enemies[0], c.enemies[0].stand, c.players[0])
	t.runde(c)
	t.pruefe(_kokons(c).is_empty() and _begleiter(c).is_empty(), "auch zwischen zwei Runden gebrochen: Kokons zerfallen")


func _test_gebrochen_legt_nicht(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(1))
	var boss := b.enemies[0]
	b.round_number = Regel.ERSTES_GELEGE
	boss.stand = 0
	t.pruefe(not b.regel.gegner_zug(boss) and _kokons(b).is_empty(), "gebrochen legt sie nicht")
	boss.stand = boss.stand_max
	t.pruefe(b.regel.gegner_zug(boss) and _kokons(b).size() == 2, "wieder im Stand holt sie das Gelege nach")
	t.pruefe(not b.regel.gegner_zug(boss) and _kokons(b).size() == 2, "danach handelt sie wie üblich")


func _test_volle_buehne(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var hoechstens := EnemyFactory.BOSS_RUF_MAX_GEGNER
	while b._living(b.enemies).size() < hoechstens - 1:
		b.regel_gegner_dazu(_spinne(b))
	t.runde(b)
	t.pruefe(_kokons(b).size() == 1 and b._living(b.enemies).size() == hoechstens, "ein freier Platz: ein Kokon")
	t.runde(b)
	t.runde(b)
	t.pruefe(_kokons(b).is_empty() and b._living(b.enemies).size() == hoechstens, "Schlüpfen geht auch auf voller Bühne")

	var c: Battle = t.kampf(ID, t.helden(4))
	while c.regel_gegner_dazu(_spinne(c)):
		pass
	t.runde(c)
	t.pruefe(_kokons(c).is_empty() and c._living(c.enemies).size() == hoechstens, "volle Bühne: kein Kokon")
	_begleiter(c)[0].hp = 0
	t.runde(c)
	t.pruefe(_kokons(c).size() == 1, "sobald Platz ist, legt sie")


func _test_phasen(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var boss := b.enemies[0]
	boss.hp = roundi(boss.max_hp * 0.6)
	b._check_battle_end()
	t.pruefe(boss.boss_phase == 2 and b.enemies.size() == 1, "Phase 2 ruft niemanden")


func _test_kampfende(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var ende: Array[bool] = []
	b.battle_ended.connect(func(sieg: bool) -> void: ende.append(sieg))
	t.runde(b)
	b.enemies[0].hp = 0
	b._check_battle_end()
	t.pruefe(b.is_over and ende.size() == 1 and ende[0], "fällt sie bei lebenden Kokons, ist der Kampf gewonnen")
	t.pruefe(b.enemies.size() == 1, "ihre Kokons sind dann weg")

	# Mit geschlüpften Begleitern und neuen Kokons.
	var c: Battle = t.kampf(ID, t.helden(4))
	var runden := 0
	while runden < 8 and (_kokons(c).is_empty() or _begleiter(c).is_empty()):
		runden += 1
		t.runde(c)
	t.pruefe(_kokons(c).size() == 2 and _begleiter(c).size() == 2, "Begleiter und Kokons stehen nebeneinander")
	c.enemies[0].hp = 0
	c._check_battle_end()
	t.pruefe(not c.is_over and _kokons(c).is_empty() and _begleiter(c).size() == 2,
		"fällt sie, verschwinden die Kokons, die Begleiter kämpfen weiter")
	t.runde(c)
	t.pruefe(_kokons(c).is_empty(), "nach ihrem Tod kommt kein Gelege mehr")
	for g in _begleiter(c):
		g.hp = 0
	c._check_battle_end()
	t.pruefe(c.is_over, "danach endet der Kampf")


func _test_beute(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	t.runde(b)
	t.pruefe(LootGenerator.xp_fuer(_kokons(b), true, []) == 0, "Kokons geben keine Erfahrung")
	for k in _kokons(b):
		t.pruefe(k.loot_mult == 0.0 and k.xp_mult == 0.0, "Kokon ohne Beute")
	var runden := 0
	while _begleiter(b).size() < Regel.BEUTE_SCHLUEPFLINGE + 1 and runden < 20:
		runden += 1
		t.runde(b)
	var begleiter := _begleiter(b)
	t.pruefe(begleiter.size() > Regel.BEUTE_SCHLUEPFLINGE, "genug Schlüpflinge für die Beutegrenze (%d)" % begleiter.size())
	for i in begleiter.size():
		var gibt := begleiter[i].loot_mult > 0.0 and begleiter[i].xp_mult > 0.0
		var nichts := begleiter[i].loot_mult == 0.0 and begleiter[i].xp_mult == 0.0
		t.pruefe(gibt if i < Regel.BEUTE_SCHLUEPFLINGE else nichts,
			"Schlüpfling %d %s Beute" % [i + 1, "gibt" if i < Regel.BEUTE_SCHLUEPFLINGE else "gibt keine"])


func _test_ein_held(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(1))
	t.runde(b)
	t.pruefe(_kokons(b).size() == Regel.KOKONS_JE_GELEGE, "ein Held: gleiches Gelege")
	t.runde(b)
	t.runde(b)
	t.pruefe(_kokons(b).is_empty() and _begleiter(b).size() == 2 and not b.is_over, "ein Held: beide schlüpfen")


func _test_sim(t) -> void:
	var b: Battle = t.kampf(ID, t.helden(4))
	var boss := b.enemies[0]
	var held := b.players[0]
	var regel := b.regel as Regel
	t.pruefe(regel != null and regel.sim_ziel(held) == null, "Sim: ohne Kokon freie Wahl")
	if regel == null:
		return
	t.runde(b)
	var kokons := _kokons(b)
	regel._reife[kokons[1]] = 1
	t.pruefe(regel.sim_ziel(held) == kokons[1], "Sim: der Kokon, der zuerst schlüpft")
	boss.stand = Regel.SIM_BRUCH_NAH
	t.pruefe(regel.sim_ziel(held) == boss, "Sim: kurz vor dem Brechen die Weberin")
	b.stand_senken(boss, boss.stand, held)
	var ziele: Array[Combatant] = []
	t.runde(b, func(wer: Combatant) -> void:
		ziele.append(regel.sim_ziel(wer))
		b.defend(wer))
	t.pruefe(ziele.size() == 4 and ziele.count(boss) == 4, "Sim: im Taumeln alle auf die Weberin")
	t.pruefe(not regel.sim_zurueckhalten(held), "Sim: niemand hält sich zurück")
