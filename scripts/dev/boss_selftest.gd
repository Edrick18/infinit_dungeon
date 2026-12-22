extends SceneTree
## Headless-Selbsttest für Boss-Mechaniken und Schleim-Stapeln:
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/boss_selftest.gd

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_boss_setup()
	_test_lern_treppe()
	_test_boss_vorgabe()
	_test_aufladung_wucht()
	_test_bilanz()
	_test_charge_cycle()
	_test_stun_breaks_charge()
	_test_phases_and_adds()
	_test_boss_ruf()
	_test_aufstieg()
	_test_besonderheiten()
	_test_signatures()
	_test_slime_stack()
	_test_slime_god()
	_test_metal_slime()
	_test_reinforcements()
	_test_floor_scaling()
	_test_chest_depth()
	_test_namen_und_seltenheit()
	_test_echo()
	_test_themed_materials()
	_test_concentrate()
	_test_bannwelle()
	_test_schutzwall_pause()
	_test_rundenschutz_ausfall()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Boss-/Mechanik-Tests bestanden")
		quit(0)
	else:
		print("SELFTEST FEHLGESCHLAGEN — %d Fehler" % failures)
		quit(1)


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		failures += 1
		printerr("  FEHLER: " + label)


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _card(seed_value: int, tier: int, biome: Enums.Biome) -> DungeonCard:
	var card := DungeonCard.new()
	card.seed = seed_value
	card.tier = tier
	card.biome = biome
	return card


func _hero(vitality := 30) -> Combatant:
	var stats := StatBlock.new()
	stats.strength = 8
	stats.vitality = vitality
	stats.agility = 5
	return Combatant.create("Held", stats, true)


func _battle(players: Array[Combatant], foes: Array[Combatant], seed_value := 1) -> Battle:
	var battle := Battle.new()
	battle.crit_enabled = false
	battle.rng.seed = seed_value
	battle.start(players, foes)
	return battle


## Boss eines bestimmten Archetyps mit Mechaniken bauen (Stufe ≥ 3).
func _make_boss(archetype_id: StringName, tier := 5) -> Combatant:
	var boss := EnemyFactory.build(EnemyLibrary.get_archetype(archetype_id), tier, _rng(1))
	boss.is_boss = true
	boss.boss_signature = EnemyFactory.BOSS_SIGNATURES.get(archetype_id, &"")
	boss.charge_cooldown = 4
	boss.boss_add_id = &"wolf"
	if boss.boss_signature == &"steinpanzer":
		boss.armor += EnemyFactory.STONE_ARMOR_BONUS
	boss.max_hp = 200
	boss.hp = 200
	return boss


func _test_boss_setup() -> void:
	print("Boss-Setup (alle Mechaniken ab Stufe %d):" % EnemyFactory.BOSS_MECHANICS_MIN_TIER)
	var high := EnemyFactory.make_encounter(_card(5, 5, Enums.Biome.CAVE), _rng(2), true)[0]
	_check(high.is_boss, "Stufe-5-Boss hat Mechaniken")
	_check(high.boss_add_id != &"", "Boss kennt seinen Add-Archetyp")
	var all_signatures := {}
	for id in EnemyFactory.BOSS_SIGNATURES:
		all_signatures[EnemyFactory.BOSS_SIGNATURES[id]] = true
	_check(all_signatures.size() >= 5, "5 Signature-Mechaniken definiert")


## Stufe 1: nur Standfestigkeit. Stufe 2: dazu die Aufladung. Ab Stufe 3 alles.
func _test_lern_treppe() -> void:
	print("Lern-Treppe der Bosse:")
	for stufe in [1, 2, 3]:
		var boss := EnemyFactory.make_encounter(_card(5, stufe, Enums.Biome.FOREST), _rng(2), true)[0]
		var alles: bool = stufe >= EnemyFactory.BOSS_MECHANICS_MIN_TIER
		_check(boss.is_boss and boss.ist_bossgegner, "Stufe %d: ist ein Boss" % stufe)
		_check((boss.boss_add_id != &"") == alles and (alles or (boss.boss_signature == &""
			and boss.boss_besonderheit == &"" and boss.boss_aufstiege.is_empty())),
			"Stufe %d: Ruf, Signatur und Besonderheit %s" % [stufe, "ja" if alles else "nein"])
		boss.max_hp = 100000
		boss.hp = boss.max_hp
		boss.boss_besonderheit = &""
		boss.skills.clear()
		var hero := _hero(3000)
		var battle := _battle([hero], [boss])
		_check(boss.stand_max == Battle.STAND_PUNKTE and boss.stand == boss.stand_max, "Stufe %d: Standfestigkeit" % stufe)
		var geladen := 0
		for i in 12:
			battle.ai_take_turn(boss)
			geladen += 1 if boss.charge_active else 0
		_check((geladen > 0) == (stufe >= EnemyFactory.BOSS_AUFLADUNG_AB),
			"Stufe %d: %d Aufladungen in 12 Zügen" % [stufe, geladen])
		boss.hp = roundi(boss.max_hp * 0.2)
		battle._check_battle_end()
		_check((boss.boss_phase > 1) == alles, "Stufe %d: Phasen %s" % [stufe, "ja" if alles else "nein"])
		# Vernichtende Treffer: höhere Krit-Chance, Krit ×2 statt ×1,5.
		battle.crit_enabled = true
		var vernichtend := [0]
		battle.log_line.connect(func(zeile: String) -> void:
			vernichtend[0] += 1 if zeile.contains(Loc.pick("VERNICHTENDER", "DEVASTATING")) else 0)
		for i in 200:
			hero.hp = hero.max_hp
			battle.basic_attack(boss, hero)
		_check((vernichtend[0] > 0) == alles, "Stufe %d: vernichtende Treffer %s" % [stufe, "ja" if alles else "nein"])


## Der von Hand gesetzte Boss gilt im Haupt-Dungeon, für Kampf und Figur, und nie in Portalen.
func _test_boss_vorgabe() -> void:
	print("Vorgegebener Boss:")
	var gesetzt := 0
	for ebene in range(DungeonGenerator.BOSS_ALLE - 1, 30, DungeonGenerator.BOSS_ALLE):
		var vorgabe := HauptDungeon.vorgabe_boss(ebene)
		if vorgabe == &"":
			continue
		gesetzt += 1
		var karte := HauptDungeon.karte_fuer(ebene)
		var boss := EnemyFactory.make_encounter(karte, _rng(EnemyFactory.encounter_seed(karte, ebene, -1)), true, ebene)[0]
		_check(boss.archetype_id == vorgabe and EnemyFactory.boss_figur_id(karte, ebene) == vorgabe,
			"Ebene %d: Kampf und Figur zeigen %s" % [ebene + 1, vorgabe])
		var portal := _card(karte.seed, karte.tier, karte.biome)
		var stufe := EnemyFactory.boss_stufe(portal, ebene, true)
		var im_pool := EnemyFactory.boss_pool(portal.biome, stufe).any(func(a: EnemyArchetype) -> bool: return a.id == vorgabe)
		var in_portalen := 0
		for i in 40:
			portal.seed = 700 + i
			in_portalen += 1 if EnemyFactory.boss_figur_id(portal, ebene) == vorgabe else 0
		_check(portal.haupt_ebene < 0 and (im_pool or in_portalen == 0), "Portal: es gilt der Wurf (%d von 40)" % in_portalen)
	_check(gesetzt > 0, "der Haupt-Dungeon gibt mindestens einen Boss vor")


## Frühe Aufladung: deutlich härter als ein gewöhnlicher Schlag, aber nicht bei großen Bossen.
func _test_aufladung_wucht() -> void:
	print("Wucht der Aufladung:")
	var kurve: Array = Battle.BOSS_CHARGE_KURVE
	var frueh := _make_boss(&"baer", int(kurve[0][0]))
	var spaet := _make_boss(&"baer", int(kurve[-1][0]))
	var gross := _make_boss(&"baer", int(kurve[0][0]))
	gross.grosser_boss = &"ahnin"
	_check(Battle.aufladung_faktor(frueh) == float(kurve[0][1])
		and Battle.aufladung_faktor(spaet) == Battle.BOSS_CHARGE_MULT
		and Battle.aufladung_faktor(gross) == Battle.BOSS_CHARGE_MULT, "Faktor je Stufe, große Bosse unverändert")
	# Über alle Bosse ab ihrer Freischaltung: Eine höhere Stufe (Tiefe, Echo) lädt nicht spürbar schwächer auf.
	const SPUERBAR := 0.03
	var tiefster := [0.0, ""]
	for typ in EnemyLibrary.all_archetypes():
		if not typ.is_boss_capable:
			continue
		var davor := 0.0
		for stufe in range(maxi(2, typ.unlock_tier), 21):
			var roh := _aufladung_roh(typ, stufe)
			if davor > 0.0 and roh / davor - 1.0 < float(tiefster[0]):
				tiefster = [roh / davor - 1.0, "%s, Stufe %d" % [typ.id, stufe]]
			davor = roh
	_check(float(tiefster[0]) >= -SPUERBAR, "Stufe 2 bis 20: Rohschaden je Stufe höchstens %.1f %% schwächer als davor (%s)"
		% [-100.0 * float(tiefster[0]), tiefster[1]])
	for ebene in range(DungeonGenerator.BOSS_ALLE - 1, 30, DungeonGenerator.BOSS_ALLE):
		if GrosseBosse.auf_ebene(ebene) != &"":
			continue
		var typ := EnemyLibrary.get_archetype(EnemyFactory.boss_figur_id(HauptDungeon.karte_fuer(ebene), ebene))
		var reihe: Array = range(HauptDungeon.stufe(ebene), 21, 2).filter(func(s: int) -> bool: return s >= EnemyFactory.BOSS_AUFLADUNG_AB) \
			.map(func(s: int) -> int: return roundi(_aufladung_roh(typ, s)))
		var waechst := true
		for i in range(1, reihe.size()):
			waechst = waechst and reihe[i] >= reihe[i - 1] * (1.0 - SPUERBAR)
		_check(waechst, "Ebene %d (%s): kein Echo-Sieg macht die Aufladung spürbar schwächer %s" % [ebene + 1, typ.id, reihe])
	for stufe in [2, 3, 4]:
		var boss := _make_boss(&"baer", stufe)
		var hero := _hero(3000)
		var battle := _battle([hero], [boss])
		var hp := hero.hp
		battle.basic_attack(boss, hero)
		var schlag := hp - hero.hp
		hero.hp = hp
		battle._unleash_charge(boss)
		_check(hp - hero.hp >= 1.4 * schlag, "Stufe %d: Aufladung %d gegen Schlag %d" % [stufe, hp - hero.hp, schlag])
	# Auf der Lern-Treppe kritisiert sie nie, sonst fiele dort ein unverletzter Held.
	for stufe in [EnemyFactory.BOSS_AUFLADUNG_AB, EnemyFactory.BOSS_MECHANICS_MIN_TIER]:
		var boss := EnemyFactory.make_encounter(_card(5, stufe, Enums.Biome.FOREST), _rng(2), true)[0]
		boss.boss_besonderheit = &""
		var hero := _hero(100000)
		var battle := _battle([hero], [boss])
		battle.crit_enabled = true
		var kritisch := [0]
		battle.effekt.connect(func(daten: Dictionary) -> void:
			kritisch[0] += 1 if daten["art"] == &"krit" else 0)
		for i in 200:
			hero.hp = hero.max_hp
			battle._unleash_charge(boss)
		_check((kritisch[0] > 0) == (stufe >= EnemyFactory.BOSS_MECHANICS_MIN_TIER) and battle.crit_enabled,
			"Stufe %d: %d von 200 Aufladungen kritisch, danach gelten Krits wieder" % [stufe, kritisch[0]])


## Rohschaden der Aufladung vor Rüstung, ohne Merkmale und Varianten (wie Battle._unleash_charge).
func _aufladung_roh(typ: EnemyArchetype, stufe: int) -> float:
	var boss := EnemyFactory.build(typ, stufe, _rng(1), [] as Array[EnemyModifier], -1, Enums.Element.NONE, false)
	var schlag := EnemyFactory.boss_schaden_faktor(stufe) * EnemyFactory.boss_typ_schaden(typ.id, stufe)
	boss.stats.strength = roundi(boss.stats.strength * schlag)
	boss.stats.intelligence = roundi(boss.stats.intelligence * schlag)
	var roh := boss.weapon_damage() + boss.stat(&"strength") if boss.innate_weapon_damage >= boss.innate_spell_damage \
		else boss.spell_damage() + boss.stat(&"intelligence")
	return roh * Battle.aufladung_faktor(boss)


## Bilanz für das Niederlagen-Fenster: je Kampf neu, jede Aufladung zählt höchstens einmal als verhindert.
func _test_bilanz() -> void:
	print("Bilanz des Bosskampfs:")
	var leer := {"brueche": 0, "aufladungen": 0, "verhindert": 0}
	var boss := _make_boss(&"troll")
	boss.boss_signature = &""
	boss.max_hp = 100000
	boss.hp = boss.max_hp
	var hero := _hero(3000)
	var battle := _battle([hero], [boss])
	_check(battle.bilanz == leer, "zu Kampfbeginn null")
	var laden := func() -> void:
		boss.charge_active = false
		boss.charge_cooldown = 1
		battle.ai_take_turn(boss)
	battle.log_line.connect(func(zeile: String) -> void:
		if zeile.begins_with("⚡"):
			_check(zeile.contains(Loc.pick("Betäuben", "Stunning")) and zeile.contains(Loc.pick("Einfrieren", "freezing"))
				and zeile.contains(Loc.pick("Standfestigkeit", "poise")), "die Ansage nennt alle drei Wege"),
		CONNECT_ONE_SHOT)
	laden.call()
	_check(battle.bilanz == {"brueche": 0, "aufladungen": 1, "verhindert": 0}, "eine Aufladung begonnen")
	battle.ai_take_turn(boss)
	_check(battle.bilanz["verhindert"] == 0, "losgebrochen: nicht verhindert")
	for zustand in [Enums.Status.STUN, Enums.Status.FROZEN]:
		laden.call()
		boss.add_status(zustand, 1, 0)
		battle._process_turn_start(boss)
		boss.statuses.clear()
	_check(battle.bilanz == {"brueche": 0, "aufladungen": 3, "verhindert": 2}, "Betäuben und Einfrieren verhindern %s" % [battle.bilanz])
	laden.call()
	battle.stand_senken(boss, 99, hero)
	_check(battle.bilanz == {"brueche": 1, "aufladungen": 4, "verhindert": 3}, "ein Bruch verhindert und zählt als Bruch %s" % [battle.bilanz])
	battle._process_turn_start(boss)
	battle.round_number = boss.taumel_bis
	battle._process_turn_start(boss)
	_check(battle.bilanz["verhindert"] == 3, "das Taumeln zählt sie nicht noch einmal")
	battle.start([hero] as Array[Combatant], [boss] as Array[Combatant])
	_check(battle.bilanz == leer, "im nächsten Kampf wieder null")


func _test_charge_cycle() -> void:
	print("Aufgeladener Spezialangriff:")
	var boss := _make_boss(&"baer")
	var hero := _hero(30)
	var battle := _battle([hero], [boss])
	# Cooldown runterspielen: Boss handelt 4x » Aufladung beginnt.
	var charged := false
	for i in 10:
		battle.ai_take_turn(boss)
		if boss.charge_active:
			charged = true
			break
	_check(charged, "Boss lädt nach einigen Zügen den Spezialangriff auf")
	var hp_before := hero.hp
	battle.ai_take_turn(boss)  # Entfesselung
	_check(not boss.charge_active, "Aufladung ist nach der Entfesselung verbraucht")
	_check(hero.hp < hp_before, "der entfesselte Angriff trifft die Party hart (−%d HP)"
		% (hp_before - hero.hp))


func _test_stun_breaks_charge() -> void:
	print("Betäubung bricht die Aufladung:")
	var boss := _make_boss(&"troll")
	boss.boss_signature = &""  # Regeneration hier nicht mittesten
	var hero := _hero()
	var battle := _battle([hero], [boss])
	boss.charge_active = true
	boss.add_status(Enums.Status.STUN, 1, 0)
	battle._process_turn_start(boss)
	_check(not boss.charge_active, "Betäubung unterbricht die Aufladung (Gegenspiel!)")


func _test_phases_and_adds() -> void:
	print("Phasen bei 66%/33% + Adds:")
	var boss := _make_boss(&"baer")
	var hero := _hero()
	var battle := _battle([hero], [boss])
	var enemies_before := battle.enemies.size()
	var phasen_fx: Array = []
	battle.effekt.connect(func(daten: Dictionary) -> void:
		if daten.get("art") == &"phase":
			phasen_fx.append(daten))
	boss.hp = roundi(boss.max_hp * 0.5)  # unter 66%
	battle._check_battle_end()
	_check(boss.boss_phase == 2, "Phase 2 bei ≤66% HP")
	_check(phasen_fx.size() == 1 and phasen_fx[0].get("an") == boss and int(phasen_fx[0].get("phase")) == 2,
		"Phase 2 sendet ein Bühnen-Ereignis (Banner, Beben, Klang)")
	_check(boss.has_status(Enums.Status.ATK_UP), "Phase 2: Boss wird stärker")
	_check(battle.enemies.size() == enemies_before + 1, "Phase 2 ruft einen Add")
	boss.hp = roundi(boss.max_hp * 0.2)  # unter 33%
	battle._check_battle_end()
	_check(boss.boss_phase == 2, "Phase 3 nicht in derselben Runde wie Phase 2")
	battle.round_number += 1
	battle._check_battle_end()
	_check(boss.boss_phase == 3, "Phase 3 bei ≤33% HP (nächste Runde)")
	_check(phasen_fx.size() == 2 and int(phasen_fx[1].get("phase")) == 3, "Phase 3 sendet ihr Ereignis")
	_check(battle.enemies.size() == enemies_before + 2, "Phase 3 ruft den nächsten Add")

	# Adds-Signature (Kultist/Nekromant): doppelt so viele Begleiter.
	var summoner := _make_boss(&"kultist")
	var battle2 := _battle([_hero()], [summoner])
	var ruf_zeilen: Array[String] = []
	battle2.log_line.connect(func(zeile: String) -> void:
		if zeile.contains(Loc.pick("herbei", "summons")):
			ruf_zeilen.append(zeile))
	summoner.hp = roundi(summoner.max_hp * 0.5)
	battle2._check_battle_end()
	_check(battle2.enemies.size() == 3, "Adds-Signature: Phase 2 ruft ZWEI Begleiter")
	_check(ruf_zeilen.size() == 2 and battle2.enemies.size() == 3
		and ruf_zeilen[0].contains(battle2.enemies[1].display_name)
		and ruf_zeilen[1].contains(battle2.enemies[2].display_name),
		"eine Logzeile je Begleiter: %s" % [ruf_zeilen])


func _boss_mit(besonderheit: StringName, archetyp := &"baer") -> Combatant:
	var boss := _make_boss(archetyp)
	boss.boss_besonderheit = besonderheit
	boss.max_hp = 1000
	boss.hp = 1000
	return boss


func _test_besonderheiten() -> void:
	print("Boss-Besonderheiten:")
	# Wahl: deterministisch, erst ab Stufe, nicht für die ausgenommenen Bosse.
	var gesehen := {}
	var kaputt := 0
	for seed_wert in 400:
		var a := BossBesonderheiten.waehlen(seed_wert, 2, &"baer", 8)
		var b := BossBesonderheiten.waehlen(seed_wert, 2, &"baer", 8)
		gesehen[a] = true
		kaputt += 0 if (a == b and a in BossBesonderheiten.ALLE) else 1
	_check(kaputt == 0 and gesehen.size() == BossBesonderheiten.ALLE.size(),
		"alle %d Besonderheiten kommen vor, dieselbe Karte hat immer dieselbe (%d Fehler)"
		% [BossBesonderheiten.ALLE.size(), kaputt])
	_check(BossBesonderheiten.waehlen(5, 2, &"baer", BossBesonderheiten.AB_STUFE - 1) == &"",
		"unter Kartenstufe %d keine Besonderheit" % BossBesonderheiten.AB_STUFE)
	var ausgenommen := 0
	for id in BossBesonderheiten.OHNE:
		for seed_wert in 50:
			ausgenommen += 0 if BossBesonderheiten.waehlen(seed_wert, 2, id, 20) == &"" else 1
	_check(ausgenommen == 0, "Todesmeister und Dämonen-König bleiben ohne")
	var echt := 0
	for seed_wert in 40:
		var boss := EnemyFactory.make_encounter(_card(seed_wert, 8, Enums.Biome.FOREST),
			_rng(seed_wert), true, 2)[0]
		echt += 1 if boss.boss_besonderheit in BossBesonderheiten.ALLE else 0
	_check(echt == 40, "gebaute Bosse (Stufe 8) tragen eine Besonderheit (%d von 40)" % echt)
	var klein := EnemyFactory.make_encounter(_card(5, 4, Enums.Biome.FOREST), _rng(2), true, 2)[0]
	_check(klein.boss_besonderheit == &"", "Stufe-4-Boss trägt noch keine")

	# Schildphase: Schild beim Eintritt in Phase 2 und 3, sonst keiner.
	var boss := _boss_mit(BossBesonderheiten.SCHILDPHASE)
	var kampf := _battle([_hero()], [boss])
	boss.hp = roundi(boss.max_hp * 0.6)
	kampf._check_battle_end()
	var schild := int(boss.get_status(Enums.Status.SHIELD).get("potency", 0))
	_check(boss.boss_phase == 2 and schild == roundi(boss.max_hp * BossBesonderheiten.SCHILD_PHASE2),
		"Schildphase: Phase 2 beginnt mit %d %% Schild (%d)" % [roundi(BossBesonderheiten.SCHILD_PHASE2 * 100), schild])
	boss.statuses.clear()
	boss.hp = roundi(boss.max_hp * 0.2)
	kampf.round_number += 1
	kampf._check_battle_end()
	schild = int(boss.get_status(Enums.Status.SHIELD).get("potency", 0))
	_check(boss.boss_phase == 3 and schild == roundi(boss.max_hp * BossBesonderheiten.SCHILD_PHASE3),
		"Schildphase: Phase 3 beginnt mit %d %% Schild (%d)" % [roundi(BossBesonderheiten.SCHILD_PHASE3 * 100), schild])
	var held_a := _hero()
	var ohne := _boss_mit(&"")
	var kampf_ohne := _battle([held_a], [ohne])
	ohne.hp = roundi(ohne.max_hp * 0.6)
	kampf_ohne._check_battle_end()
	_check(not ohne.has_status(Enums.Status.SHIELD), "ohne Besonderheit entsteht kein Schild")

	# Zielmarke: der Held mit den meisten HP, nur für diese Phase, nur der Boss trifft ×1,25.
	var markenboss := _boss_mit(BossBesonderheiten.ZIELMARKE)
	var stark := _hero(60)
	var schwach := _hero(10)
	var kampf_marke := _battle([stark, schwach], [markenboss, _boss_mit(&"")])
	kampf_marke._boss_zielmarke(markenboss)
	_check(markenboss.get_meta(&"zielmarke", null) == stark,
		"Zielmarke: der Held mit den meisten HP ist markiert")
	_check(is_equal_approx(kampf_marke._boss_besonderheit_vorher(markenboss, stark), BossBesonderheiten.MARKE_FAKTOR)
		and is_equal_approx(kampf_marke._boss_besonderheit_vorher(markenboss, schwach), 1.0),
		"Zielmarke: ×%s Schaden vom Boss auf den Gemarkten, sonst ×1" % BossBesonderheiten.MARKE_FAKTOR)
	_check(is_equal_approx(kampf_marke._boss_besonderheit_vorher(kampf_marke.enemies[1], stark), 1.0),
		"Zielmarke: andere Gegner treffen den Gemarkten nicht härter")
	stark.hp = 1
	kampf_marke._boss_zielmarke(markenboss)
	_check(markenboss.get_meta(&"zielmarke", null) == stark, "Zielmarke: innerhalb einer Phase bleibt die Marke")
	markenboss.boss_phase = 2
	kampf_marke._boss_zielmarke(markenboss)
	_check(markenboss.get_meta(&"zielmarke", null) == schwach, "Zielmarke: mit der neuen Phase wird neu markiert")

	# Wundfenster: nur nach der Entfesselung, bis zum nächsten Zug des Bosses.
	var fensterboss := _boss_mit(BossBesonderheiten.WUNDFENSTER)
	var tank := _hero(400)
	var kampf_fenster := _battle([tank], [fensterboss])
	_check(is_equal_approx(kampf_fenster._boss_besonderheit_vorher(tank, fensterboss), 1.0),
		"Wundfenster: vor der Aufladung kein Bonus")
	fensterboss.charge_active = true
	kampf_fenster.ai_take_turn(fensterboss)
	_check(is_equal_approx(kampf_fenster._boss_besonderheit_vorher(tank, fensterboss), BossBesonderheiten.FENSTER_FAKTOR),
		"Wundfenster: nach der Entfesselung ×%s Schaden auf den Boss" % BossBesonderheiten.FENSTER_FAKTOR)
	kampf_fenster.ai_take_turn(fensterboss)
	_check(is_equal_approx(kampf_fenster._boss_besonderheit_vorher(tank, fensterboss), 1.0),
		"Wundfenster: schließt sich mit dem nächsten Zug des Bosses")

	# Letzte Kraft: einmal aufstehen.
	var kraftboss := _boss_mit(BossBesonderheiten.LETZTE_KRAFT)
	var angreifer := _hero(400)
	var kampf_kraft := _battle([angreifer], [kraftboss])
	kampf_kraft._deal_damage(angreifer, kraftboss, 999999.0, Enums.DamageAxis.MAGICAL)
	kampf_kraft._check_battle_end()
	_check(kraftboss.is_alive() and kraftboss.hp == roundi(kraftboss.max_hp * BossBesonderheiten.KRAFT_HP)
		and not kampf_kraft.is_over,
		"Letzte Kraft: der Boss steht mit %d %% HP wieder auf (HP %d)"
		% [roundi(BossBesonderheiten.KRAFT_HP * 100), kraftboss.hp])
	_check(kraftboss.has_status(Enums.Status.ATK_UP), "Letzte Kraft: danach stärker")
	kampf_kraft._deal_damage(angreifer, kraftboss, 999999.0, Enums.DamageAxis.MAGICAL)
	kampf_kraft._check_battle_end()
	_check(not kraftboss.is_alive(), "Letzte Kraft: nur einmal")
	var normal := _boss_mit(&"")
	var kampf_normal := _battle([_hero(400)], [normal])
	kampf_normal._deal_damage(kampf_normal.players[0], normal, 999999.0, Enums.DamageAxis.MAGICAL)
	kampf_normal._check_battle_end()
	_check(not normal.is_alive() and kampf_normal.is_over, "ohne Besonderheit fällt derselbe Boss")


func _test_signatures() -> void:
	print("Signature-Mechaniken:")
	# Golem: Steinpanzer bricht beim ersten stumpfen Treffer.
	var golem := _make_boss(&"golem")
	var armor_before := golem.armor
	var battle := _battle([_hero()], [golem])
	var blunt: Array[Enums.PhysicalSubtype] = [Enums.PhysicalSubtype.BLUNT]
	battle._deal_damage(battle.players[0], golem, 20.0, Enums.DamageAxis.PHYSICAL, blunt)
	_check(golem.armor == armor_before - EnemyFactory.STONE_ARMOR_BONUS,
		"Steinpanzer: stumpfer Treffer sprengt +%d Rüstung" % EnemyFactory.STONE_ARMOR_BONUS)
	_check(not golem.signature_active, "Steinpanzer bricht nur einmal")

	# Troll: regeneriert — außer unter Brand/Gift.
	var troll := _make_boss(&"troll")
	var battle2 := _battle([_hero()], [troll])
	troll.hp = 100
	battle2._process_turn_start(troll)
	_check(troll.hp > 100, "Troll regeneriert am Zugbeginn")
	troll.hp = 100
	troll.add_status(Enums.Status.BURN, -1, 1)
	battle2._process_turn_start(troll)
	_check(troll.hp <= 100, "Brand stoppt die Troll-Regeneration")

	# Schattenbestie: Haltungswechsel verschiebt Rüstung ↔ Resistenz.
	var beast := _make_boss(&"schattenbestie")
	beast.boss_signature = &"haltung"
	beast.armor += 8
	var battle3 := _battle([_hero()], [beast])
	var armor_start := beast.armor
	battle3._toggle_stance(beast)
	_check(beast.armor < armor_start and beast.magic_resist > 0,
		"Haltungswechsel: Rüstung sinkt, Resistenz steigt")


## Baut einen Trupp identischer Schleim-Familienmitglieder (ohne Varianten).
func _plain_slimes(archetype_id: StringName, count: int, tier := 3) -> Array[Combatant]:
	var archetype := EnemyLibrary.get_archetype(archetype_id)
	var result: Array[Combatant] = []
	var attempt := 0
	while result.size() < count and attempt < 200:
		attempt += 1
		var slime := EnemyFactory.build(archetype, tier, _rng(500 + attempt))
		if slime.display_name == archetype.display_name:  # keine Metall-/Gift-Variante
			result.append(slime)
	return result


func _test_slime_stack() -> void:
	print("Schleim-Evolutionskette (DQ-Prinzip):")
	_check(EnemyLibrary.get_archetype(&"schleimstapel") != null
		and EnemyLibrary.get_archetype(&"koenigschleim") != null
		and EnemyLibrary.get_archetype(&"schleimgott") != null,
		"Schleimstapel, König-Schleim und Schleimgott existieren als Archetypen")
	_check(EnemyLibrary.get_archetype(&"schleimgott").boss_only,
		"der Schleimgott spawnt NUR als Boss")
	var normal_pool := EnemyLibrary.archetypes_for_biome(Enums.Biome.CAVE, false, 99)
	var god_in_pool := false
	for archetype in normal_pool:
		if archetype.id == &"schleimgott":
			god_in_pool = true
	_check(not god_in_pool, "Schleimgott taucht nie in normalen Encountern auf")

	# Stufe 1: drei Schleime » Schleimstapel.
	var slimes := _plain_slimes(&"schleim", 3)
	var total_hp := 0
	for slime in slimes:
		total_hp += slime.hp
	var battle := _battle([_hero()], slimes, 3)
	var merged := false
	for i in 30:
		if battle._try_slime_merge(slimes[0]):
			merged = true
			break
	_check(merged, "drei Schleime stapeln sich")
	var stack: Combatant = battle.enemies[0]
	_check(stack.display_name == "Schleimstapel", "das Ergebnis ist ein SCHLEIMSTAPEL")
	_check(stack.hp == mini(stack.max_hp, total_hp),
		"die HP der Teile bleiben erhalten (gedeckelt): %d" % stack.hp)
	_check(battle.enemies.size() == 1, "die verschmolzenen Schleime sind vom Feld")
	_check(stack.loot_mult >= 3.0, "der Stapel trägt die Beute aller drei")

	# Stufe 2: zwei Schleimstapel » König-Schleim.
	var stacks := _plain_slimes(&"schleimstapel", 2, 5)
	var battle2 := _battle([_hero()], stacks, 3)
	var king_merged := false
	for i in 30:
		if battle2._try_slime_merge(stacks[0]):
			king_merged = true
			break
	_check(king_merged and battle2.enemies[0].display_name == "König-Schleim",
		"zwei Schleimstapel türmen sich zum KÖNIG-SCHLEIM")

	# Stufe 3: zwei Könige » Schleimgott.
	var kings := _plain_slimes(&"koenigschleim", 2, 9)
	var battle3 := _battle([_hero()], kings, 3)
	var god_merged := false
	for i in 30:
		if battle3._try_slime_merge(kings[0]):
			god_merged = true
			break
	_check(god_merged and battle3.enemies[0].display_name == "Schleimgott",
		"zwei König-Schleime verschmelzen zum SCHLEIMGOTT")

	# Ein einzelner Schleim stapelt nicht.
	var lonely := _plain_slimes(&"schleim", 1)
	var battle4 := _battle([_hero()], lonely, 3)
	var lonely_merged := false
	for i in 30:
		if battle4._try_slime_merge(lonely[0]):
			lonely_merged = true
	_check(not lonely_merged, "ein einzelner Schleim bleibt ein Schleim")


func _test_slime_god() -> void:
	print("Schleimgott-Boss (ruft Schleime und verschlingt sie):")
	var god := EnemyFactory.build(EnemyLibrary.get_archetype(&"schleimgott"), 10, _rng(1))
	god.is_boss = true
	god.boss_signature = &"verschlingen"
	god.boss_add_id = &"schleim"
	god.charge_cooldown = 99
	var snack := _plain_slimes(&"schleim", 1, 10)[0]
	var battle := _battle([_hero()], [god, snack], 3)
	god.hp = roundi(god.max_hp * 0.5)
	var hp_before := god.hp
	var consumed := battle._boss_pre_turn(god)
	_check(consumed, "Verschlingen verbraucht den Zug")
	_check(god.hp > hp_before, "der Gott heilt sich um die HP des Schleims")
	_check(god.has_status(Enums.Status.ATK_UP), "… und wird dauerhaft stärker")
	_check(battle.enemies.size() == 1, "der verschlungene Schleim ist vom Feld")


func _test_metal_slime() -> void:
	print("Metallschleim (XP-Jackpot, DQ-Prinzip):")
	var slime_archetype := EnemyLibrary.get_archetype(&"schleim")
	var metal: Combatant = null
	for i in 300:
		var candidate := EnemyFactory.build(slime_archetype, 5, _rng(i))
		if candidate.display_name == "Metallschleim":
			metal = candidate
			break
	_check(metal != null, "Metallschleime spawnen als Variante")
	_check(metal.xp_mult >= 8.0, "Metallschleim: 8-fache Erfahrung")
	_check(metal.flee_chance > 0.0, "Metallschleim flüchtet gern")
	_check(metal.armor >= 35, "Metallschleim ist fast unverwundbar (Rüstung %d)" % metal.armor)
	_check(metal.max_hp < 15, "… hat dafür kaum HP (%d)" % metal.max_hp)

	# Flucht: verschwindet aus dem Kampf (kein XP, keine Beute).
	var hero := _hero()
	var battle := _battle([hero], [metal], 7)
	var fled := false
	for i in 40:
		if battle._try_flee(metal):
			fled = true
			break
	_check(fled, "Metallschleim entwischt irgendwann")
	_check(not battle.enemies.has(metal), "der Flüchtige ist aus dem Kampf verschwunden")


func _test_reinforcements() -> void:
	print("Verstärkung rufen (Rudeltiere):")
	var wolf := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 3, _rng(4))
	_check(wolf.can_call_reinforcements, "Wölfe können Verstärkung rufen")
	# Jeder Gegner würfelt nur EINMAL (25%) — über viele Wölfe ruft einer.
	var called_battle: Battle = null
	var caller: Combatant = null
	for i in 60:
		var candidate := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 3, _rng(4))
		var battle := _battle([_hero()], [candidate], 100 + i)
		if battle._try_call_reinforcements(candidate):
			called_battle = battle
			caller = candidate
			break
	_check(called_battle != null, "manche Wölfe rufen Verstärkung (25%-Wurf)")
	_check(called_battle.enemies.size() == 2, "ein zweiter Gegner erscheint")
	_check(called_battle.enemies[1].archetype_id == &"wolf", "die Verstärkung ist ein Artgenosse")
	_check(called_battle.enemies[1].reinforcement_called,
		"Gerufene rufen nicht weiter (Kettenschutz)")
	var again := false
	for i in 60:
		if called_battle._try_call_reinforcements(caller):
			again = true
	_check(not again, "jeder Gegner würfelt höchstens EINMAL")

	var bear := EnemyFactory.build(EnemyLibrary.get_archetype(&"baer"), 3, _rng(4))
	_check(not bear.can_call_reinforcements, "Bären rufen keine Verstärkung (Einzelgänger)")


func _test_chest_depth() -> void:
	print("Truhen-Qualität steigt mit der Tiefe (DQ9-Prinzip):")
	var deep_better := 0
	var top_better := 0
	for i in 40:
		var card := DungeonCard.new()
		card.seed = i * 17 + 3
		card.tier = 9
		var top := DungeonGenerator.generate(card, 0)
		var deep := DungeonGenerator.generate(card, 4)  # Ebene 5 (Index 2 ist Boss-Ebene)
		for chest in top.chests:
			top_better += int(chest["rarity"])
		for chest in deep.chests:
			deep_better += int(chest["rarity"])
	_check(deep_better > top_better,
		"unterste Ebene hat im Schnitt bessere Truhen (%d > %d Raritätspunkte)"
		% [deep_better, top_better])


func _test_floor_scaling() -> void:
	print("Tiefere Ebenen = stärkere Gegner (DQ9-Prinzip):")
	var card := _card(9, 4, Enums.Biome.CAVE)
	var top := EnemyFactory.make_encounter(card, _rng(5), false, 0)
	var deep := EnemyFactory.make_encounter(card, _rng(5), false, 6)
	_check(deep[0].level == top[0].level + 2,
		"Karte ohne feste Stufe: Ebene 7 ist +2 Stufen (+1 alle drei Ebenen, %d » %d)" % [top[0].level, deep[0].level])
	# Haupt-Dungeon: Die Stufe steht schon auf der Karte der Ebene, die Tiefe
	# zählt nicht noch einmal dazu.
	var ok := true
	for ebene in [0, 6, 30, 90]:
		var karte := TestContent.haupt_karte(ebene)
		ok = ok and EnemyFactory.make_encounter(karte, _rng(5), false, ebene)[0].level \
			== DungeonGenerator.gegner_stufe(karte, ebene)
	_check(ok and HauptDungeon.stufe(90) > HauptDungeon.stufe(30) and HauptDungeon.stufe(30) > HauptDungeon.stufe(0),
		"Haupt-Dungeon: Gegner auf der Stufe der Ebene, tiefer stärker (Ebene 1, 31, 91: Stufe %d, %d, %d)"
		% [HauptDungeon.stufe(0), HauptDungeon.stufe(30), HauptDungeon.stufe(90)])


func _test_namen_und_seltenheit() -> void:
	print("Namen (DQ9-Stil) und Seltenheit der Portal-Karten:")
	var names := {}
	var parts_ok := true
	for i in 30:
		var card := CardFactory.make_card(6, _rng(i * 3))
		names[card.display_name] = true
		if card.display_name.split(" ").size() < 3:
			parts_ok = false
	_check(parts_ok, "Namen haben das Muster 'Adjektiv Ort des …'")
	_check(names.size() >= 10, "Namen sind abwechslungsreich (%d über 30 Karten)" % names.size())
	var found := 0
	var echo := 0
	for i in 300:
		if CardFactory.make_card(8, _rng(i * 13 + 1)).card_rarity == Enums.Rarity.LEGENDARY:
			found += 1
		if PortalKarte.erzeugen(_rng(i * 13 + 1), 8, Enums.Biome.FOREST).legendary:
			echo += 1
	_check(found > 0 and found < 60,
		"legendäre Karten sind selten, aber existieren (%d/300)" % found)
	_check(echo == 0, "Portal-Karten tragen nie ein Echo, auch legendäre nicht")
	var low_found := false
	for i in 200:
		if CardFactory.make_card(2, _rng(i)).card_rarity == Enums.Rarity.LEGENDARY:
			low_found = true
	_check(not low_found, "unter Stufe 4 gibt es keine legendären Karten")


## Echo: Der Boss einer Haupt-Ebene wird je früherem Sieg stärker. Es nutzt die
## Werte LEGACY_* und die Felder legendary/times_completed der Karte.
func _test_echo() -> void:
	print("Echo (der Boss wächst je früherem Sieg):")
	# Boss-Auswahl, Element und Merkmale bleiben mit Echo dieselben.
	var gleich := true
	for ebene in [2, 14, 44, 89, 149]:
		var ohne := TestContent.haupt_karte(ebene)
		var ohne_id := EnemyFactory.boss_figur_id(ohne, ebene)
		var ohne_boss := EnemyFactory.make_encounter(ohne, _rng(3), true, ebene)[0]
		for siege in [1, 5, 20, 100]:
			var mit := TestContent.haupt_karte(ebene)
			mit.legendary = true
			mit.times_completed = siege
			var mit_boss := EnemyFactory.make_encounter(mit, _rng(3), true, ebene)[0]
			gleich = gleich and EnemyFactory.boss_figur_id(mit, ebene) == ohne_id \
				and mit_boss.archetype_id == ohne_boss.archetype_id \
				and mit_boss.level == ohne_boss.level + mit.legacy_boss_bonus() \
				and mit_boss.get_meta(&"element_schicht", -1) == ohne_boss.get_meta(&"element_schicht", -1)
	_check(gleich, "Haupt-Bosse: Grundtyp und Element bleiben mit Echo, nur die Stufe steigt")

	var card := _card(9, 6, Enums.Biome.CAVE)
	card.legendary = true
	card.times_completed = 3
	var fresh := _card(9, 6, Enums.Biome.CAVE)
	var boss := EnemyFactory.make_encounter(card, _rng(2), true)[0]
	var normal_boss := EnemyFactory.make_encounter(fresh, _rng(2), true)[0]
	_check(boss.level == normal_boss.level + 6,
		"3 frühere Siege » der Boss ist +6 Stufen (%d vs %d)"
		% [boss.level, normal_boss.level])
	_check(boss.loot_mult > normal_boss.loot_mult, "Echo-Boss gibt mehr Beute")
	_check(boss.xp_mult > normal_boss.xp_mult, "Echo-Boss gibt mehr XP")

	# Deckel: Beute und XP wachsen je besiegtem Boss bis LEGACY_BELOHNUNG_DECKEL,
	# danach nicht mehr; der Stufenbonus endet beim selben Stand.
	var deckel := DungeonCard.LEGACY_BELOHNUNG_DECKEL
	_check(DungeonCard.LEGACY_STUFEN_PRO_ABSCHLUSS * deckel == DungeonCard.LEGACY_STUFEN_DECKEL,
		"Beute-Deckel und Stufen-Deckel enden beim selben Stand (%d besiegte Bosse)" % deckel)
	var faktor := {}  # besiegte Bosse » [Beute-Faktor, XP-Faktor, Stufe, Boss-Gruppe]
	var vergleich_gleich := true
	for abschluesse in [0, 1, 3, deckel - 1, deckel, deckel + 1, 100]:
		var legacy_karte := _card(9, 6, Enums.Biome.CAVE)
		legacy_karte.legendary = true
		legacy_karte.times_completed = abschluesse
		var gruppe := EnemyFactory.make_encounter(legacy_karte, _rng(2), true)
		# Vergleichs-Boss: dieselbe Stufe über die Kartenstufe, aber kein Echo.
		var vergleich := EnemyFactory.make_encounter(
			_card(9, 6 + legacy_karte.legacy_boss_bonus(), Enums.Biome.CAVE), _rng(2), true)[0]
		vergleich_gleich = vergleich_gleich and vergleich.level == gruppe[0].level
		faktor[abschluesse] = [gruppe[0].loot_mult / vergleich.loot_mult,
			gruppe[0].xp_mult / vergleich.xp_mult, gruppe[0].level, gruppe]
	_check(vergleich_gleich, "Vergleichs-Boss ohne Echo hat jeweils dieselbe Stufe")
	_check(is_equal_approx(faktor[0][0], 1.0) and is_equal_approx(faktor[0][1], 1.0),
		"ohne besiegten Boss: Faktor 1 für Beute und XP")
	_check(is_equal_approx(faktor[3][0], 1.0 + DungeonCard.LEGACY_BEUTE_PRO_ABSCHLUSS * 3)
		and is_equal_approx(faktor[3][1], 1.0 + DungeonCard.LEGACY_XP_PRO_ABSCHLUSS * 3),
		"3 besiegte Bosse: Beute ×%.2f, XP ×%.2f" % [faktor[3][0], faktor[3][1]])
	_check(is_equal_approx(faktor[deckel][0], 1.0 + DungeonCard.LEGACY_BEUTE_PRO_ABSCHLUSS * deckel)
		and is_equal_approx(faktor[deckel][1], 1.0 + DungeonCard.LEGACY_XP_PRO_ABSCHLUSS * deckel),
		"am Deckel (%d): Beute ×%.2f, XP ×%.2f" % [deckel, faktor[deckel][0], faktor[deckel][1]])
	_check(faktor[deckel - 1][0] < faktor[deckel][0] and faktor[deckel - 1][1] < faktor[deckel][1],
		"bis zum Deckel wächst jeder besiegte Boss die Belohnung")
	_check(is_equal_approx(faktor[deckel + 1][0], faktor[deckel][0]) and is_equal_approx(faktor[deckel + 1][1], faktor[deckel][1])
		and is_equal_approx(faktor[100][0], faktor[deckel][0]) and is_equal_approx(faktor[100][1], faktor[deckel][1]),
		"darüber bleibt der Faktor gleich (100 besiegte Bosse = %d)" % deckel)
	_check(faktor[100][2] == faktor[deckel][2] and faktor[deckel][2] == normal_boss.level + DungeonCard.LEGACY_STUFEN_DECKEL,
		"Stufenbonus bleibt am Deckel bei +%d (Lv %d)" % [DungeonCard.LEGACY_STUFEN_DECKEL, faktor[100][2]])
	# Ganze Kette: dieselbe Gruppe und derselbe Würfel geben bei 100 und bei
	# 20 besiegten Bossen dieselbe Beute und XP, bei 20 aber mehr als bei 0.
	var beute := {}
	var xp := {}
	for abschluesse in [0, deckel, 100]:
		var gruppe: Array[Combatant] = faktor[abschluesse][3]
		var wurf := LootGenerator.roll_battle_loot(gruppe, 12, true, _rng(77), 0, true)
		beute[abschluesse] = wurf
		xp[abschluesse] = LootGenerator.xp_fuer(gruppe, true, [])
	_check(beute[100]["gold"] == beute[deckel]["gold"] and beute[100]["materials"].size() == beute[deckel]["materials"].size()
		and beute[100]["items"].size() == beute[deckel]["items"].size() and xp[100] == xp[deckel],
		"Gold, Material, Funde und XP bei 100 = bei %d (Gold %d, XP %d)" % [deckel, beute[100]["gold"], xp[100]])
	_check(beute[deckel]["gold"] > beute[0]["gold"] and xp[deckel] > xp[0],
		"am Deckel mehr Gold und XP als ohne Abschluss (%d » %d Gold, %d » %d XP)"
		% [beute[0]["gold"], beute[deckel]["gold"], xp[0], xp[deckel]])
	var gewoehnlich := _card(9, 6, Enums.Biome.CAVE)
	gewoehnlich.times_completed = 100
	_check(is_equal_approx(gewoehnlich.legacy_beute_faktor(), 1.0) and is_equal_approx(gewoehnlich.legacy_xp_faktor(), 1.0)
		and gewoehnlich.legacy_boss_bonus() == 0, "ohne Echo (legendary aus) kein Zuwachs, auch nicht bei vielen Siegen")


func _test_themed_materials() -> void:
	print("Themen-Material-Drops (gezieltes Farmen):")
	var wolf := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 3, _rng(1))
	var slime := EnemyFactory.build(EnemyLibrary.get_archetype(&"schleim"), 3, _rng(1))
	var wolf_leather := 0
	var slime_crystal := 0
	for i in 200:
		if LootGenerator.material_for_enemy(wolf, _rng(i)) == &"lederreste":
			wolf_leather += 1
		if LootGenerator.material_for_enemy(slime, _rng(i + 999)) == &"kristallstaub":
			slime_crystal += 1
	_check(wolf_leather > 100, "Wölfe droppen bevorzugt Lederreste (%d/200)" % wolf_leather)
	_check(slime_crystal > 100, "Schleime droppen bevorzugt Kristallstaub (%d/200)" % slime_crystal)
	var hero := _hero()
	var herbs_possible := false
	for i in 300:
		var material := LootGenerator.material_for_enemy(wolf, _rng(i * 7))
		if material == &"heilkraut" or material == &"manabluete":
			herbs_possible = true
	_check(herbs_possible, "Kräuter droppen weiterhin (globale Tabelle bleibt im Spiel)")


func _test_concentrate() -> void:
	print("Konzentrieren (DQ-Psyche-Up):")
	var hero := _hero()
	var dummy := _hero(40)
	dummy.is_player = false
	var battle := _battle([hero], [dummy], 11)

	battle.concentrate(hero)
	var focus := hero.get_status(Enums.Status.FOCUS)
	_check(not focus.is_empty() and int(focus["potency"]) == 100,
		"einmal konzentrieren: +100%")
	battle.concentrate(hero)
	_check(int(hero.get_status(Enums.Status.FOCUS)["potency"]) == 200,
		"stapelt: zweimal = +200%")
	for i in 10:
		battle.concentrate(hero)
	_check(int(hero.get_status(Enums.Status.FOCUS)["potency"]) == battle.FOCUS_MAX,
		"gedeckelt bei +%d%%" % battle.FOCUS_MAX)

	# Fokussierter Angriff macht mehr Schaden — und verbraucht den Fokus.
	var plain_hero := _hero()
	var plain_dummy := _hero(40)
	plain_dummy.is_player = false
	var plain_battle := _battle([plain_hero], [plain_dummy], 11)
	var hp_a := plain_dummy.hp
	plain_battle.basic_attack(plain_hero, plain_dummy)
	var normal_damage := hp_a - plain_dummy.hp

	var hp_b := dummy.hp
	battle.basic_attack(hero, dummy)
	var focused_damage := hp_b - dummy.hp
	_check(focused_damage > normal_damage * 2,
		"voll fokussiert schlägt deutlich härter (%d vs %d)" % [focused_damage, normal_damage])
	_check(not hero.has_status(Enums.Status.FOCUS), "der Fokus ist nach dem Angriff verbraucht")


func _test_bannwelle() -> void:
	print("Bannwelle (DQ9 Disruptive Wave):")
	# Unter Stufe 20: nie.
	var klein := _make_boss(&"troll", 10)
	var h1 := _hero()
	h1.stufen_status_setzen(Enums.Status.ATK_UP, 5, 25)
	h1.stufen_status_setzen(Enums.Status.ATK_UP, 5, 25)
	var b1 := _battle([h1] as Array[Combatant], [klein] as Array[Combatant])
	b1._bannwelle_pause[klein] = 0
	var kein := false
	for i in 20:
		kein = kein or b1._bannwelle(klein)
	_check(not kein, "unter Kartenstufe %d keine Bannwelle" % Battle.BANNWELLE_AB_STUFE)

	var boss := _make_boss(&"troll", 30)
	var held := _hero()
	var b := _battle([held] as Array[Combatant], [boss] as Array[Combatant], 3)
	b._bannwelle_pause[boss] = 0
	held.stufen_status_setzen(Enums.Status.DEF_UP, 5, 30)
	var wenig := false
	for i in 20:
		b._bannwelle_pause[boss] = 0
		wenig = wenig or b._bannwelle(boss)
	_check(not wenig and held.has_status(Enums.Status.DEF_UP), "eine Stufe lohnt keine Welle")
	held.stufen_status_setzen(Enums.Status.DEF_UP, 5, 30)
	held.add_status(Enums.Status.REGEN, 3, 5)
	boss.stufen_status_setzen(Enums.Status.WEAKEN, 3, 25)
	var welle := false
	for i in 20:
		b._bannwelle_pause[boss] = 0
		if b._bannwelle(boss):
			welle = true
			break
	_check(welle, "Stufe 2 + Regeneration (3 Stufen) ruft die Welle")
	_check(not held.has_status(Enums.Status.DEF_UP) and not held.has_status(Enums.Status.REGEN),
		"alle Stärkungen der Helden verflogen")
	_check(not boss.has_status(Enums.Status.WEAKEN), "der Boss schüttelt seine Schwächung ab")
	_check(b._bannwelle_pause[boss] == Battle.BANNWELLE_PAUSE, "danach %d Züge Pause" % Battle.BANNWELLE_PAUSE)


func _test_schutzwall_pause() -> void:
	print("Schutzwall: ab Rundenbeginn, nur diese Runde, keine Abklingzeit:")
	var tank := _hero()
	tank.equip(ItemLibrary.make_item(&"schild", 1))  # Schutzwall ist ein Schild-Klotz
	tank.mp = 999
	tank.stats.agility = 1  # langsamer als der Boss
	var boss := _make_boss(&"troll", 10)
	boss.stats.agility = 50
	var b := _battle([tank] as Array[Combatant], [boss] as Array[Combatant])
	var wall := Skill.new()
	wall.blocks = [BlockLibrary.get_block(&"src_koerper"), BlockLibrary.get_block(&"form_self"),
		BlockLibrary.get_block(&"eff_protect")]
	b.schutz_vormerken(tank, wall, tank)
	var erster := b.next_turn()
	_check(erster == boss and tank.has_status(Enums.Status.PROTECT),
		"geplant: Schutz steht schon, wenn der schnellere Boss zuerst handelt")
	b._queue.clear()
	b.next_turn()  # nächste Runde beginnt
	_check(not tank.has_status(Enums.Status.PROTECT), "nächste Runde: Schutz ist weg")
	b.use_skill(tank, wall, tank)
	_check(tank.has_status(Enums.Status.PROTECT), "sofort wieder einsetzbar (keine Abklingzeit)")


## Tank (Schild, Schutzwall), langsamerer Magier und ein Boss, der vor
## beiden handelt: {"b", "tank", "magier", "boss", "wall"}.
func _schutz_kampf() -> Dictionary:
	var tank := _hero()
	tank.equip(ItemLibrary.make_item(&"schild", 1))
	tank.mp = 999
	var magier := _hero()
	magier.stats.agility = 1
	var boss := _make_boss(&"troll", 10)
	boss.stats.agility = 50
	var wall := Skill.new()
	wall.blocks = [BlockLibrary.get_block(&"src_koerper"), BlockLibrary.get_block(&"form_self"),
		BlockLibrary.get_block(&"eff_protect")]
	return {"b": _battle([tank, magier] as Array[Combatant], [boss] as Array[Combatant]),
		"tank": tank, "magier": magier, "boss": boss, "wall": wall}


## Vorab gestellter Schutz darf nicht gratis wirken. Ohne Aussicht auf den
## Zug wird er gar nicht erst gestellt; fällt der Zug doch aus oder scheitert
## der Skill, fällt der Schutz wieder weg.
func _test_rundenschutz_ausfall() -> void:
	print("Rundenschutz: kein Schutz ohne Kosten:")
	var k := _schutz_kampf()
	var b: Battle = k["b"]
	var tank: Combatant = k["tank"]
	var wall: Skill = k["wall"]
	# Bezahlt: der Schutz bleibt bis zum Rundenende.
	b.schutz_vormerken(tank, wall, tank)
	var mp := tank.mp
	_check(b.next_turn() == k["boss"] and tank.has_status(Enums.Status.PROTECT) and tank.mp == mp,
		"steht ab Rundenbeginn, bezahlt wird erst im eigenen Zug")
	_check(b.next_turn() == tank and b.use_skill(tank, wall, tank) and tank.mp == mp - wall.get_mp_cost(tank),
		"im eigenen Zug kostet der Schutzwall seine MP")
	_check(b.next_turn() == k["magier"] and tank.has_status(Enums.Status.PROTECT),
		"bezahlt: der Schutz steht weiter bis zum Rundenende")

	# Betäubt vor dem eigenen Zug: der Schutz fällt weg, MP bleiben.
	k = _schutz_kampf()
	b = k["b"]
	tank = k["tank"]
	b.schutz_vormerken(tank, k["wall"], tank)
	mp = tank.mp
	b.next_turn()
	tank.add_status(Enums.Status.STUN, 1, 0)  # der Boss betäubt den Tank
	_check(b.next_turn() == k["magier"] and not tank.has_status(Enums.Status.PROTECT) and tank.mp == mp,
		"vor dem eigenen Zug betäubt: der Schutz fällt weg, keine MP bezahlt")

	# MP reichen im eigenen Zug nicht mehr: nach dem Zug ist der Schutz weg.
	k = _schutz_kampf()
	b = k["b"]
	tank = k["tank"]
	b.schutz_vormerken(tank, k["wall"], tank)
	b.next_turn()
	tank.mp = 0  # ausgesaugt, bevor er dran ist
	_check(b.next_turn() == tank and not b.use_skill(tank, k["wall"], tank), "ohne MP scheitert der Schutzwall im eigenen Zug")
	b.basic_attack(tank, k["boss"])  # Ersatz wie in der Kampfszene
	_check(b.next_turn() == k["magier"] and not tank.has_status(Enums.Status.PROTECT),
		"gescheitert: der Schutz fällt nach dem Zug weg")

	# Gefallen vor dem eigenen Zug: der Schutz ist weg, auch nach einer Belebung.
	k = _schutz_kampf()
	b = k["b"]
	tank = k["tank"]
	b.schutz_vormerken(tank, k["wall"], tank)
	b.next_turn()
	tank.hp = 0  # der Boss streckt den Tank nieder
	_check(b.next_turn() == k["magier"], "der Gefallene wird übersprungen")
	tank.hp = 1  # wiederbelebt, sein Zug ist vorbei
	_check(not tank.has_status(Enums.Status.PROTECT), "vor dem eigenen Zug gefallen: der Schutz ist weg")

	# Etwas anderes getan (Plan ersetzt): ebenfalls kein Schutz ohne Kosten.
	k = _schutz_kampf()
	b = k["b"]
	tank = k["tank"]
	b.schutz_vormerken(tank, k["wall"], tank)
	b.next_turn()
	b.next_turn()
	b.defend(tank)
	_check(b.next_turn() == k["magier"] and not tank.has_status(Enums.Status.PROTECT),
		"anderer Befehl im eigenen Zug: der Schutz fällt weg")

	# Schon am Rundenbeginn absehbar: gar nicht erst stellen.
	k = _schutz_kampf()
	b = k["b"]
	tank = k["tank"]
	tank.mp = 0
	b.schutz_vormerken(tank, k["wall"], tank)
	_check(b.next_turn() == k["boss"] and not tank.has_status(Enums.Status.PROTECT),
		"zu wenig MP am Rundenbeginn: kein Schutz vorab")
	k = _schutz_kampf()
	b = k["b"]
	tank = k["tank"]
	tank.add_status(Enums.Status.STUN, 1, 0)
	b.schutz_vormerken(tank, k["wall"], tank)
	_check(b.next_turn() == k["boss"] and not tank.has_status(Enums.Status.PROTECT),
		"am Rundenbeginn betäubt: kein Schutz vorab")
	k = _schutz_kampf()
	b = k["b"]
	tank = k["tank"]
	b.ueberraschung = Battle.HINTERHALT
	b.schutz_vormerken(tank, k["wall"], tank)
	_check(b.next_turn() == k["boss"] and not tank.has_status(Enums.Status.PROTECT),
		"Hinterhalt (kein eigener Zug in Runde 1): kein Schutz vorab")
	# Aufgeladener Schutzwall wirkt erst im Folgezug — kein Schutz in der Laderunde.
	k = _schutz_kampf()
	b = k["b"]
	tank = k["tank"]
	var geladen := Skill.new()
	geladen.blocks = (k["wall"] as Skill).blocks.duplicate()
	geladen.blocks.append(BlockLibrary.get_block(&"mod_aufladen"))
	b.schutz_vormerken(tank, geladen, tank)
	_check(b.next_turn() == k["boss"] and not tank.has_status(Enums.Status.PROTECT),
		"aufgeladener Schutzwall: in der Laderunde steht noch kein Schutz")


## Boss-Ruf (Lutz 2026-11-02): passende Begleiter aus dem Biom, Gefolge,
## eine Logzeile je Begleiter, höchstens 8 Gegner.
func _test_boss_ruf() -> void:
	print("Boss-Ruf und Gefolge:")
	var falsch: Array[String] = []
	for boss_id in EnemyFactory.BOSS_RUF:
		var boss_arch := EnemyLibrary.get_archetype(boss_id)
		if boss_arch == null:
			falsch.append(String(boss_id))
			continue
		for add_id in EnemyFactory.BOSS_RUF[boss_id]:
			var add := EnemyLibrary.get_archetype(add_id)
			var gemeinsam := false
			if add != null:
				for biom in boss_arch.biomes:
					gemeinsam = gemeinsam or biom in add.biomes
			if not gemeinsam:
				falsch.append("%s>%s" % [boss_id, add_id])
	_check(falsch.is_empty(), "Boss-Rufe teilen ein Biom mit ihrem Boss %s" % [falsch])
	var ohne_ruf: Array[String] = []
	for arch in EnemyLibrary.all_archetypes():
		if arch.is_boss_capable and arch.id != &"schleimgott" and not EnemyFactory.BOSS_RUF.has(arch.id):
			ohne_ruf.append(String(arch.id))
	_check(ohne_ruf.is_empty(), "jeder bossfähige Grundtyp hat einen passenden Ruf %s" % [ohne_ruf])
	# Ruf nur aus dem Pool der Karte, deterministisch je Seed.
	var pool := EnemyLibrary.archetypes_for_biome(Enums.Biome.FOREST, false, 10)
	var ruf := EnemyFactory.boss_ruf_id(&"baer", pool, 1234)
	_check(ruf in [&"wolf", &"verfluchtkatz"] and ruf == EnemyFactory.boss_ruf_id(&"baer", pool, 1234),
		"Bär ruft Wolf oder Katze, gleich je Seed (%s)" % ruf)
	var leer: Array[EnemyArchetype] = []
	_check(EnemyFactory.boss_ruf_id(&"baer", leer, 1) == &"", "ohne passenden Grundtyp im Pool: kein fester Ruf")
	var karte := _card(5, 12, Enums.Biome.CAVE)
	var boss := EnemyFactory.make_encounter(karte, _rng(3), true)[0]
	var cave_pool := EnemyLibrary.archetypes_for_biome(Enums.Biome.CAVE, false, boss.level)
	var im_pool := false
	for a in cave_pool:
		im_pool = im_pool or a.id == boss.boss_add_id
	_check(im_pool, "Höhlen-Boss ruft einen Höhlen-Gegner (%s ruft %s)" % [boss.archetype_id, boss.boss_add_id])

	# Gefolge: Phase 2 ein Begleiter, Phase 3 zwei — je eine Logzeile.
	var hexe := _make_boss(&"hexenmeisterin")
	_check(hexe.boss_signature == &"gefolge", "Hexenmeisterin hat ein Gefolge")
	var b := _battle([_hero()], [hexe])
	var zeilen: Array[String] = []
	b.log_line.connect(func(t: String) -> void:
		if t.contains(Loc.pick("herbei", "summons")):
			zeilen.append(t))
	hexe.hp = roundi(hexe.max_hp * 0.5)
	b._check_battle_end()
	var nach2 := b.enemies.size()
	b.round_number += 1
	hexe.hp = roundi(hexe.max_hp * 0.2)
	b._check_battle_end()
	_check(nach2 == 2 and b.enemies.size() == 4 and zeilen.size() == 3,
		"Gefolge: Phase 2 ruft 1, Phase 3 ruft 2, je eine Logzeile (%d/%d, %d Zeilen)" % [nach2, b.enemies.size(), zeilen.size()])

	# Höchstens 8 lebende Gegner.
	var kultist := _make_boss(&"kultist")
	var gruppe: Array[Combatant] = [kultist]
	for i in 6:
		gruppe.append(EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 5, _rng(10 + i)))
	var b2 := _battle([_hero()], gruppe)
	kultist.hp = roundi(kultist.max_hp * 0.5)
	b2._check_battle_end()
	_check(b2.enemies.size() == EnemyFactory.BOSS_RUF_MAX_GEGNER,
		"Ruf endet bei %d Gegnern (%d)" % [EnemyFactory.BOSS_RUF_MAX_GEGNER, b2.enemies.size()])


## Boss-Aufstieg (M1): ab Stufe 50 je Schwelle eine Stärke, deterministisch je Karte.
func _test_aufstieg() -> void:
	print("Boss-Aufstieg:")
	_check(EnemyFactory.aufstieg_anzahl(49) == 0 and EnemyFactory.aufstieg_anzahl(50) == 1
		and EnemyFactory.aufstieg_anzahl(100) == 2 and EnemyFactory.aufstieg_anzahl(150) == 3
		and EnemyFactory.aufstieg_anzahl(200) == 4 and EnemyFactory.aufstieg_anzahl(250) == 5
		and EnemyFactory.aufstieg_anzahl(9999) == EnemyFactory.AUFSTIEG_MAX,
		"Schwellen 50/100/150/200, danach alle 50, gedeckelt")
	_check(EnemyFactory.boss_aufstiege(77, &"baer", 40).is_empty(), "unter Stufe 50: keine Aufstiege")
	var a200 := EnemyFactory.boss_aufstiege(77, &"baer", 200)
	var alle := true
	for st in EnemyFactory.AUFSTIEGE:
		alle = alle and st in a200
	_check(alle and a200 == EnemyFactory.boss_aufstiege(77, &"baer", 200), "Stufe 200: alle vier Stärken, gleich je Seed %s" % [a200])
	var erste_nie_aufladung := true
	var verschieden := {}
	for seed_nr in 40:
		var a := EnemyFactory.boss_aufstiege(seed_nr, &"golem", 50)
		erste_nie_aufladung = erste_nie_aufladung and a[0] != EnemyFactory.AUFSTIEG_ERSTE_NICHT
		verschieden[a[0]] = true
	_check(erste_nie_aufladung and verschieden.size() >= 3, "Stufe 50: verschiedene erste Stärken, nie die Aufladung %s" % [verschieden.keys()])
	var tm := EnemyFactory.boss_aufstiege(5, &"todesmeister", 200)
	_check(&"signatur" not in tm and tm.count(&"kombo") == 2, "Boss ohne Signatur: Kombo statt Signatur-Stufe %s" % [tm])

	# Frühe Karten bleiben gleich: gleicher Boss mit gleicher Skill-Zahl wie ohne Aufstieg.
	var frueh := EnemyFactory.make_encounter(_card(9, 30, Enums.Biome.CRYPT), _rng(4), true)[0]
	_check(frueh.boss_aufstiege.is_empty(), "Stufe-30-Boss ohne Aufstieg")
	var spaet_karte := _card(9, 200, Enums.Biome.CRYPT)
	var spaet := EnemyFactory.make_encounter(spaet_karte, _rng(4), true)[0]
	var spaet2 := EnemyFactory.make_encounter(spaet_karte, _rng(4), true)[0]
	_check(spaet.boss_aufstiege.size() == 4 and spaet.boss_aufstiege == spaet2.boss_aufstiege
		and spaet.skills.size() == spaet2.skills.size(), "Stufe-200-Boss: vier Aufstiege, gleich je Karte")
	_check(spaet.charge_cooldown == 3, "Aufstieg Aufladung: erste Aufladung früher")
	var normale_kombos := EnemyLibrary.kombos_fuer(spaet.archetype_id, spaet.level).size()
	_check(spaet.skills.size() > normale_kombos, "Aufstieg Kombo: ein zusätzlicher Skill (%d Skills)" % spaet.skills.size())

	# Vierte Phase bei 15 %.
	var baer := _make_boss(&"baer")
	baer.boss_aufstiege = [&"phase"]
	var b := _battle([_hero()], [baer])
	baer.hp = roundi(baer.max_hp * 0.5)
	b._check_battle_end()
	b.round_number += 1
	baer.hp = roundi(baer.max_hp * 0.3)
	b._check_battle_end()
	b.round_number += 1
	baer.hp = roundi(baer.max_hp * 0.1)
	b._check_battle_end()
	_check(baer.boss_phase == 4 and int(baer.get_status(Enums.Status.ATK_UP)["potency"]) == 30,
		"Aufstieg Phase: Phase 4 bei 15 %% (+30 %%), Phase %d" % baer.boss_phase)
	var ohne := _make_boss(&"baer")
	var b0 := _battle([_hero()], [ohne])
	for r in 3:
		ohne.hp = roundi(ohne.max_hp * [0.5, 0.3, 0.1][r])
		b0._check_battle_end()
		b0.round_number += 1
	_check(ohne.boss_phase == 3, "ohne Aufstieg bleibt es bei drei Phasen")

	# Zweite Signatur-Stufe: Adds rufen drei, der Steinpanzer wächst nach.
	var kult := _make_boss(&"kultist")
	kult.boss_aufstiege = [&"signatur"]
	var b2 := _battle([_hero()], [kult])
	kult.hp = roundi(kult.max_hp * 0.5)
	b2._check_battle_end()
	_check(b2.enemies.size() == 4, "Signatur-Stufe 2: Adds-Boss ruft drei Begleiter")
	var golem := _make_boss(&"golem")
	golem.boss_aufstiege = [&"signatur"]
	var b3 := _battle([_hero()], [golem])
	var mit_panzer := golem.armor
	var blunt: Array[Enums.PhysicalSubtype] = [Enums.PhysicalSubtype.BLUNT]
	b3._deal_damage(b3.players[0], golem, 5.0, Enums.DamageAxis.PHYSICAL, blunt)
	golem.hp = roundi(golem.max_hp * 0.5)
	b3._check_battle_end()
	_check(golem.signature_active and golem.armor == mit_panzer, "Signatur-Stufe 2: Steinpanzer wächst in der neuen Phase nach")
