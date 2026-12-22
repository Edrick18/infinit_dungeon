extends RefCounted
## Prüft „Zwillingsseelen“ (scripts/combat/bossregeln/zwillinge.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test. Die Helden sind schneller als
## beide Zwillinge: Was sie in ihrem Zug auslösen, steht vor deren Zügen fest.

const Zwillinge := preload("res://scripts/combat/bossregeln/zwillinge.gd")

const TEMPO := 1000000     ## Beweglichkeit der Helden
const LEBEN := 100000000   ## Max-HP der Helden: Treffer des Bosses fallen kaum ins Gewicht


func pruefe(t) -> void:
	_test_koerper(t)
	_test_beute(t)
	for anzahl in [1, 4]:
		_test_fallen_und_aufstehen(t, anzahl)
		_test_beide_zugleich(t, anzahl)
		_test_nacheinander(t, anzahl)
	_test_fall_im_taumeln(t)
	_test_phase(t)
	_test_aufladung(t, Zwillinge.AUFLADUNG_VERSATZ)
	_test_aufladung(t, 0)
	_test_bannwelle(t)
	_test_sim_ziel(t)


# --- Bausteine -------------------------------------------------------------------

func _kampf(t, anzahl := 4) -> Battle:
	var party: Array[Combatant] = t.helden(anzahl)
	for held in party:
		held.stats.agility = TEMPO
		held.max_hp = LEBEN
		held.hp = LEBEN
	return t.kampf(&"zwillinge", party)


## Volle HP, keine Status: Die Helden sollen viele Runden überstehen.
func _auffrischen(b: Battle) -> void:
	for held in b.players:
		held.hp = held.max_hp
		held.statuses.clear()


## Eine Runde, in der die Genannten im ersten Heldenzug fallen.
func _runde_mit_fall(t, b: Battle, opfer: Array[Combatant]) -> void:
	_auffrischen(b)
	t.runde(b, func(wer: Combatant) -> void:
		for einer in opfer:
			einer.hp = 0
		b.defend(wer))


func _text(b: Battle, wer: Combatant) -> String:
	return GrosseBosse.anzeige_text(b.regel_anzeige(wer))


# --- Aufbau ------------------------------------------------------------------------

func _test_koerper(t) -> void:
	var gegner: Array[Combatant] = t.gruppe(&"zwillinge")
	t.pruefe(gegner.size() == 2, "zwei Körper, keine Begleiter")
	if gegner.size() != 2:
		return
	var glut := gegner[0]
	var frost := gegner[1]
	t.pruefe(glut.display_name == Loc.pick("Glutzwilling", "Ember Twin")
		and frost.display_name == Loc.pick("Frostzwilling", "Frost Twin"), "jeder trägt seinen Namen")
	t.pruefe(frost.is_boss and frost.ist_bossgegner and frost.grosser_boss == &""
		and frost.boss_figur == Zwillinge.FROST and glut.boss_figur == &"zwillinge",
		"Frost ist ein Boss mit eigener Gestalt, löst aber keine zweite Regel aus")
	var gleich := glut.max_hp == frost.max_hp and glut.max_mp == frost.max_mp and glut.level == frost.level \
		and glut.armor == frost.armor and glut.magic_resist == frost.magic_resist \
		and glut.natur_klasse == frost.natur_klasse and frost.hp == frost.max_hp \
		and glut.innate_weapon_damage == frost.innate_weapon_damage \
		and glut.innate_spell_damage == frost.innate_spell_damage
	for wert in StatBlock.STAT_NAMES:
		gleich = gleich and glut.stats.get(wert) == frost.stats.get(wert)
	t.pruefe(gleich and glut.stats != frost.stats, "gleiche Werte, aber nicht derselbe Wertesatz")
	# Zum Vergleich ein ganzer Boss derselben Stufe.
	var karte := HauptDungeon.karte_fuer(int(GrosseBosse.BOSSE[&"zwillinge"]["ebene"]))
	var ganz := EnemyFactory.grosser_boss_koerper(&"zwillinge", EnemyLibrary.get_archetype(glut.archetype_id),
		glut.level, karte.biome, RandomNumberGenerator.new())
	t.pruefe(absi(glut.max_hp - roundi(ganz.max_hp * Zwillinge.HP_JE_KOERPER)) <= 1,
		"HP je Körper: %d von %d eines ganzen Bosses" % [glut.max_hp, ganz.max_hp])
	t.pruefe(absi(glut.stats.strength - roundi(ganz.stats.strength * Zwillinge.SCHADEN_JE_KOERPER)) <= 1
		and absi(glut.innate_spell_damage - roundi(ganz.innate_spell_damage * Zwillinge.SCHADEN_JE_KOERPER)) <= 1,
		"Angriffswerte je Körper nach SCHADEN_JE_KOERPER")
	t.pruefe(glut.element_faktor(Enums.Element.FIRE) < 1.0 and glut.element_faktor(Enums.Element.ICE) > 1.0
		and frost.element_faktor(Enums.Element.ICE) < 1.0 and frost.element_faktor(Enums.Element.FIRE) > 1.0,
		"Glut: Feuer schwach, Eis stark; Frost umgekehrt")
	t.pruefe(glut.wissens_schluessel() != frost.wissens_schluessel(), "Element-Wissen gilt je Zwilling")
	t.pruefe(_skills_mit(glut, Enums.Element.FIRE) > 0 and _skills_mit(frost, Enums.Element.FIRE) == 0
		and _skills_mit(frost, Enums.Element.ICE) > 0, "Frost wirkt Eis statt Feuer")
	var gueltig := true
	for skill in frost.skills:
		gueltig = gueltig and skill.is_valid(frost) and skill.display_name != "" \
			and frost.max_mp >= skill.get_mp_cost(frost)
	t.pruefe(gueltig, "alle Skills des Frosts sind gültig und bezahlbar")


func _skills_mit(wer: Combatant, element: Enums.Element) -> int:
	var zahl := 0
	for skill in wer.skills:
		var klotz := skill.get_element()
		if klotz != null and klotz.element == element:
			zahl += 1
	return zahl


func _test_beute(t) -> void:
	var gegner: Array[Combatant] = t.gruppe(&"zwillinge")
	if gegner.size() != 2:
		return
	var nur_glut: Array[Combatant] = [gegner[0]]
	var nur_frost: Array[Combatant] = [gegner[1]]
	t.pruefe(gegner[0].loot_mult > 0.0 and gegner[0].xp_mult > 0.0, "Glut gibt Beute und Erfahrung")
	t.pruefe(LootGenerator.xp_fuer(nur_glut, true, []) == LootGenerator.xp_fuer(gegner, true, []),
		"Erfahrung nur einmal")
	var leer := true
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 20:
		var beute := LootGenerator.roll_battle_loot(nur_frost, nur_frost[0].level, false, rng)
		leer = leer and int(beute["gold"]) == 0 and (beute["items"] as Array).is_empty() \
			and (beute["materials"] as Array).is_empty()
	t.pruefe(leer, "Frost lässt kein Gold, kein Item und kein Material fallen")


# --- Fallen und Aufstehen ------------------------------------------------------------

func _test_fallen_und_aufstehen(t, anzahl: int) -> void:
	var wie := "%d Helden: " % anzahl
	var b := _kampf(t, anzahl)
	var held := b.players[0]
	var glut := b.enemies[0]
	var frost := b.enemies[1]
	t.runde(b)
	t.pruefe(b.regel_anzeige(glut).is_empty() and b.regel_anzeige(frost).is_empty()
		and is_equal_approx(b.regel.schaden_faktor(frost, held, false), 1.0), wie + "stehen beide, gilt nichts")
	# Runde 2: Die Glut ist in Phase 3, brennt, holt aus, ist angeschlagen und fällt.
	glut.boss_phase = 3
	glut.charge_active = true
	glut.add_status(Enums.Status.BURN, -1, 50)
	glut.stand = 4
	_runde_mit_fall(t, b, [glut] as Array[Combatant])
	t.pruefe(not b.is_over and not glut.is_alive() and frost.is_alive(), wie + "fällt nur einer, geht es weiter")
	t.pruefe(int(b.regel_anzeige(glut).get("runden", 0)) == 1 and _text(b, glut) != ""
		and _text(b, frost) == "" and _text(b, held) == "", wie + "am Gefallenen steht „%s“" % _text(b, glut))
	t.pruefe(is_equal_approx(b.regel.schaden_faktor(frost, held, false), Zwillinge.WUT_FAKTOR)
		and is_equal_approx(b.regel.schaden_faktor(held, frost, false), 1.0), wie + "der andere trifft härter")
	# Runde 3: die eine volle Befehlsphase ohne ihn.
	_auffrischen(b)
	var befehle := {"ohne": 0, "mit": 0}
	t.runde(b, func(wer: Combatant) -> void:
		befehle["mit" if glut.is_alive() else "ohne"] += 1
		b.defend(wer))
	t.pruefe(befehle["ohne"] == anzahl and befehle["mit"] == 0, wie + "eine ganze Runde lang liegt er")
	t.pruefe(glut.is_alive() and glut.hp == roundi(glut.max_hp * Zwillinge.AUFSTEHEN_HP),
		wie + "vor der nächsten Befehlsphase steht er mit %d von %d HP" % [glut.hp, glut.max_hp])
	t.pruefe(glut.stand == glut.stand_max and glut.stand_max > 0 and glut.taumel_bis == 0,
		wie + "Standfestigkeit wieder voll")
	t.pruefe(not glut.has_status(Enums.Status.BURN) and not glut.charge_active, wie + "ohne Leiden und Aufladung")
	t.pruefe(glut.boss_phase == 3 and int(glut.get_status(Enums.Status.ATK_UP).get("potency", 0)) == 20,
		wie + "Phase und ihre Stärke bleiben")
	t.pruefe(b.regel_anzeige(glut).is_empty()
		and is_equal_approx(b.regel.schaden_faktor(frost, held, false), 1.0), wie + "danach gilt nichts mehr")
	# Runde 4: Er handelt wieder.
	_auffrischen(b)
	t.runde(b)
	t.pruefe(b._zug_begonnen.has(glut) and b.enemies.size() == 2, wie + "in der Runde danach ist er am Zug")
	# Runde 5 und 6: Ein zweiter Fall zählt genauso.
	_runde_mit_fall(t, b, [glut] as Array[Combatant])
	t.pruefe(not b.is_over and int(b.regel_anzeige(glut).get("runden", 0)) == 1, wie + "auch der zweite Fall wird gemeldet")
	_auffrischen(b)
	t.runde(b)
	t.pruefe(glut.is_alive(), wie + "und er steht noch einmal auf")


func _test_beide_zugleich(t, anzahl: int) -> void:
	var b := _kampf(t, anzahl)
	_runde_mit_fall(t, b, b.enemies.duplicate())
	t.pruefe(b.is_over and b.round_number == 1 and b._living(b.enemies).is_empty()
		and not b._living(b.players).is_empty(), "%d Helden: beide zugleich gefällt ist gewonnen" % anzahl)


func _test_nacheinander(t, anzahl: int) -> void:
	for erster in 2:
		var b := _kampf(t, anzahl)
		var a := b.enemies[erster]
		var z := b.enemies[1 - erster]
		var name_a := a.display_name
		_runde_mit_fall(t, b, [a] as Array[Combatant])
		t.pruefe(not b.is_over and not b.regel_anzeige(a).is_empty(), "%d Helden: %s fällt zuerst" % [anzahl, name_a])
		_runde_mit_fall(t, b, [z] as Array[Combatant])
		t.pruefe(b.is_over and not a.is_alive() and not z.is_alive() and b.round_number == 2,
			"%d Helden: der andere fällt vor dem Aufstehen, gewonnen" % anzahl)
		t.pruefe(b.regel_anzeige(a).is_empty() and b.regel_anzeige(z).is_empty(),
			"%d Helden: nach dem Sieg steht niemand mehr auf" % anzahl)


## Frost bricht in Runde 1, fällt in der Taumelrunde und steht am Ende von
## Runde 3 auf, ohne sich als Toter „wieder zu fangen“.
func _test_fall_im_taumeln(t) -> void:
	var b := _kampf(t)
	var frost := b.enemies[1]
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	t.runde(b, func(wer: Combatant) -> void:
		b.stand_senken(frost, frost.stand, wer)
		b.defend(wer))
	t.pruefe(b.taumelt_geplant(frost), "Frost ist gebrochen")
	_runde_mit_fall(t, b, [frost] as Array[Combatant])
	t.pruefe(not frost.is_alive() and frost.taumel_bis == 0, "fällt er im Taumeln, endet es")
	zeilen.clear()
	_auffrischen(b)
	t.runde(b)
	var gefangen := false
	for zeile in zeilen:
		gefangen = gefangen or zeile.contains(Loc.pick("fängt sich", "recovers its footing"))
	t.pruefe(not gefangen, "ein Gefallener fängt sich nicht")
	t.pruefe(frost.is_alive() and frost.stand == frost.stand_max and not b.taumelt_geplant(frost),
		"er steht mit voller Standfestigkeit auf")


# --- Zwei Bosse in einem Kampf ---------------------------------------------------------

func _test_phase(t) -> void:
	var b := _kampf(t)
	var glut := b.enemies[0]
	t.runde(b, func(wer: Combatant) -> void:
		glut.hp = roundi(glut.max_hp * 0.6)
		b.defend(wer))
	t.pruefe(glut.boss_phase == 2 and b.enemies[1].boss_phase == 1 and b.enemies.size() == 2,
		"Phasen zählen je Körper und rufen keine Begleiter")


## versatz 0: Beide wären immer in derselben Runde so weit.
func _test_aufladung(t, versatz: int) -> void:
	var b := _kampf(t)
	var glut := b.enemies[0]
	var frost := b.enemies[1]
	t.pruefe(frost.charge_cooldown == glut.charge_cooldown + Zwillinge.AUFLADUNG_VERSATZ,
		"Frost holt später zum ersten Mal aus")
	frost.charge_cooldown = glut.charge_cooldown + versatz
	var zahl := {glut: 0, frost: 0, "zugleich": 0}
	b.effekt.connect(func(daten: Dictionary) -> void:
		if daten["art"] == &"aufladung":
			zahl[daten["von"]] += 1
			if glut.charge_active and frost.charge_active:
				zahl["zugleich"] += 1)
	for i in 30:
		_auffrischen(b)
		t.runde(b)
	t.pruefe(not b.is_over and zahl["zugleich"] == 0 and zahl[glut] >= 3 and zahl[frost] >= 3,
		"Versatz %d: nie holen beide zugleich aus (%d und %d Aufladungen)" % [versatz, zahl[glut], zahl[frost]])


## Die Helden tragen immer genug Stärkungen, dass sich eine Bannwelle lohnt.
func _test_bannwelle(t) -> void:
	var b := _kampf(t)
	var jetzt := [0]
	var wellen: Array[int] = []
	b.effekt.connect(func(daten: Dictionary) -> void:
		if daten["art"] == &"bannwelle":
			wellen.append(jetzt[0]))
	for i in 30:
		_auffrischen(b)
		for held in b.players:
			held.add_status(Enums.Status.ATK_UP, 99, 10)
			held.add_status(Enums.Status.DEF_UP, 99, 10)
		jetzt[0] = i + 1
		t.runde(b)
		if i == 0:
			t.pruefe(b._bannwelle_pause.get(b.enemies[0]) == Battle.BANNWELLE_START - 1
				and b._bannwelle_pause.get(b.enemies[1]) == Battle.BANNWELLE_START + Zwillinge.BANNWELLE_VERSATZ - 1,
				"nach Runde 1 zählt jeder für sich herunter: %s" % str(b._bannwelle_pause.values()))
	var abstand := 99
	for i in range(1, wellen.size()):
		abstand = mini(abstand, wellen[i] - wellen[i - 1])
	t.pruefe(wellen.size() >= 2 and abstand >= Battle.BANNWELLE_PAUSE,
		"zusammen bannen sie nicht öfter als ein Boss (Runden %s)" % str(wellen))


func _test_sim_ziel(t) -> void:
	var b := _kampf(t)
	var held := b.players[0]
	var glut := b.enemies[0]
	var frost := b.enemies[1]
	t.runde(b)
	glut.hp = roundi(glut.max_hp * 0.5)
	t.pruefe(b.regel.sim_ziel(held) == frost, "Sim: Ziel ist der mit mehr HP")
	frost.hp = roundi(frost.max_hp * 0.4)
	t.pruefe(b.regel.sim_ziel(held) == glut, "Sim: das Ziel wechselt mit den HP")
	frost.taumel_bis = b.round_number
	t.pruefe(b.regel.sim_ziel(held) == frost, "Sim: ein Taumelnder geht vor")
	glut.hp = glut.max_hp
	t.pruefe(b.regel.sim_ziel(held) == glut, "Sim: aber nicht, wenn der andere weit zurückliegt")
	glut.hp = 0
	t.pruefe(b.regel.sim_ziel(held) == frost, "Sim: liegt einer, geht alles auf den anderen")
	t.pruefe(not b.regel.sim_zurueckhalten(held), "Sim: Zurückhalten hilft hier nicht")
