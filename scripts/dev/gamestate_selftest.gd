extends SceneTree
## Headless-Selbsttest für GameState: Lauf-Verwaltung (Einstieg, Fortschritt,
## Echo, Fog of War über Szenenwechsel, Co-op-Gast), Taverne und Bestiarium:
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/gamestate_selftest.gd

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_explored_survives_scene_reload()
	_test_explored_resets_on_new_floor()
	_test_explored_resets_on_new_run()
	_test_einstieg()
	_test_boss_fortschritt()
	_test_erstsieg()
	_test_erstsieg_teil()
	_test_boss_wahl()
	_test_naechster_grosser_boss()
	_test_gast_gutschrift()
	_test_recruiting()
	_test_bank_training()
	_test_training_wiedergeburt()
	_test_serie_im_koop()
	_test_leerer_slot_bleibt_leer()
	_test_koop_eigener_run()
	_test_bestiary()
	_test_bank_reihenfolge()
	_test_flucht_schonfrist()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle GameState-Tests bestanden")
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


## Flucht-Schonfrist: endet bei Abstand ODER nach Ablauf der Zeit.
func _test_flucht_schonfrist() -> void:
	print("Flucht-Schonfrist (Abstand oder Zeit):")
	var state: Node = load("res://autoload/game_state.gd").new()
	var kontakt := 26.0
	var bis := 10000
	_check(state.schonfrist_aktiv(kontakt, kontakt, 9000, bis), "nah und in der Zeit: aktiv")
	_check(not state.schonfrist_aktiv(kontakt * 2.6, kontakt, 9000, bis), "auf Abstand: beendet")
	_check(state.schonfrist_aktiv(kontakt * 2.5, kontakt, 9000, bis), "genau an der Grenze: noch aktiv")
	_check(not state.schonfrist_aktiv(kontakt, kontakt, 10001, bis), "Zeit abgelaufen: beendet, auch wenn nah")
	_check(state.schonfrist_aktiv(0.0, kontakt, bis, bis), "letzte Millisekunde zählt noch")
	state.free()


func _test_explored_survives_scene_reload() -> void:
	print("Fog of War übersteht Szenenwechsel (z.B. Kampf):")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.start_run()

	# Simuliert, was dungeon_scene.gd in _ready() tut: lazy anlegen, dieselbe
	# Referenz holen.
	if not state.current_run.has("explored_by_floor"):
		state.current_run["explored_by_floor"] = {}
	var explored_by_floor: Dictionary = state.current_run["explored_by_floor"]
	if not explored_by_floor.has(0):
		explored_by_floor[0] = {}
	var explored: Dictionary = explored_by_floor[0]
	explored[Vector2i(5, 5)] = true
	explored[Vector2i(6, 5)] = true

	# "Kampf-Szenenwechsel": current_run bleibt unangetastet, nur eine neue
	# Referenz wird wie in _ready() erneut geholt.
	var explored_after: Dictionary = state.current_run["explored_by_floor"][0]
	_check(explored_after.has(Vector2i(5, 5)) and explored_after.size() == 2,
		"erkundete Zellen sind nach simuliertem Kampf noch da")
	state.free()


func _test_explored_resets_on_new_floor() -> void:
	print("Neue Ebene beginnt frisch:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.start_run(0, 9)
	state.current_run["explored_by_floor"] = {0: {Vector2i(1, 1): true}}
	state.current_run["player_pos"] = Vector2(5, 5)
	for liste in state.EBENEN_DATEN:
		state.current_run[liste] = [1, 2]
	state.current_run["gegner_by_floor"] = {"0": [[1, 2, 3]]}
	state.current_run["haendler_genutzt"] = {"1": [0]}
	state.current_run["blessing"] = &"segen_kraft"
	state.bilanz_add("gold", 10)
	state.ebene_wechseln(1)
	var leer: bool = (state.current_run["explored_by_floor"] as Dictionary).is_empty()
	for liste in state.EBENEN_DATEN:
		leer = leer and (state.current_run[liste] as Array).is_empty()
	_check(leer and state.current_run["player_pos"] == Vector2.ZERO and not state.current_run.has("gegner_by_floor")
		and not state.current_run.has("haendler_genutzt"), "Fog, Gegner, Truhen und Position der alten Ebene sind weg")
	_check(int(state.current_run["floor"]) == 1 and (state.current_run["card"] as DungeonCard).haupt_ebene == 1,
		"die Karte gehört zur neuen Ebene")
	_check(state.current_run["blessing"] == &"segen_kraft" and int(state.current_run["bilanz"]["gold"]) == 10
		and int(state.current_run["run_seed"]) == 9, "Segen, Bilanz und Lauf-Seed gehen mit")
	state.free()


func _test_explored_resets_on_new_run() -> void:
	print("Fog of War resettet bei neuem Dungeon-Run:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.start_run()
	state.current_run["explored_by_floor"] = {0: {Vector2i(2, 2): true}}
	state.start_run()
	_check((state.current_run["explored_by_floor"] as Dictionary).is_empty(),
		"neuer Run baut current_run komplett neu auf — kein alter Fog übrig")
	state.free()


## Einstieg: Ebene 1 und jeder Abschnittsanfang bis hinter den tiefsten
## besiegten Boss.
func _test_einstieg() -> void:
	print("Einstieg in den Haupt-Dungeon:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.party = TestContent.make_party()
	_check(state.einstiegs_ebenen() == ([0] as Array[int]) and state.einstieg_vorgabe() == 0, "frischer Stand: nur Ebene 1")
	state.start_run(9)
	_check(int(state.current_run["floor"]) == 0 and (state.current_run["card"] as DungeonCard).haupt_ebene == 0,
		"ein zu tiefer Einstieg beginnt auf Ebene 1")
	state.tiefste_ebene = 9
	_check(state.einstiegs_ebenen() == ([0, 3, 6, 9] as Array[int]), "drei Bosse besiegt: Ebenen 1, 4, 7 und 10")
	for fall in [[9, 9], [7, 6], [99, 9], [3, 3], [-4, 0]]:
		state.start_run(fall[0])
		_check(int(state.current_run["floor"]) == fall[1] and int(state.current_run["einstieg"]) == fall[1]
			and (state.current_run["card"] as DungeonCard).tier == HauptDungeon.stufe(fall[1]),
			"Einstieg %d gewünscht » %d" % [fall[0], fall[1]])
	# Vorgabe: tiefster Einstieg, dessen Gegnerstufe der Party-Schnitt erreicht.
	state.tiefste_ebene = 45
	for fall in [[1, 0], [8, 15], [200, 45]]:
		for held: Combatant in state.party:
			held.level = fall[0]
		_check(state.einstieg_vorgabe() == fall[1], "Party-Schnitt %d: vorgewählt ist Ebene %d" % [fall[0], int(fall[1]) + 1])
	state.free()


func _bis_ebene(state: Node, ebene: int) -> void:
	while int(state.current_run["floor"]) < ebene:
		state.ebene_wechseln(int(state.current_run["floor"]) + 1)


func _test_boss_fortschritt() -> void:
	print("Boss besiegt: Einstieg und Echo:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.party = TestContent.make_party()
	state.start_run(0, 1)
	_bis_ebene(state, 2)
	_check(state.tiefste_ebene == 0 and state.chronik_wert("hoechste_ebene") == 3 and not (state.current_run["card"] as DungeonCard).legendary,
		"eine Boss-Ebene zu erreichen gibt noch keinen Einstieg")
	state.boss_besiegt(2)
	_check(state.tiefste_ebene == 3 and state.echo == {1: 1} and state.current_run["neuer_rekord"] == true
		and state.chronik_wert("bosse") == 1 and state.chronik_wert("hoechste_stufe") == 1, "erster Boss: Einstieg ab Ebene 4, Echo 1, Rekord")
	# Derselbe Boss noch einmal: stärker, aber derselbe Gegner.
	state.start_run(0, 2)
	_bis_ebene(state, 2)
	var karte: DungeonCard = state.current_run["card"]
	_check(karte.legendary and karte.times_completed == 1 and EnemyFactory.boss_stufe(karte, 2) == HauptDungeon.stufe(2) + 2
		and DungeonGenerator.gegner_stufe(karte, 2) == HauptDungeon.stufe(2), "Echo 1: der Boss ist zwei Stufen stärker, die Ebene nicht")
	_check(EnemyFactory.boss_figur_id(karte, 2) == HauptDungeon.boss_figur_id(2), "es ist weiter derselbe Boss")
	state.boss_besiegt(2)
	_check(state.tiefste_ebene == 3 and state.echo == {1: 2} and not state.current_run.has("neuer_rekord")
		and state.chronik_wert("hoechste_stufe") == 3, "zweiter Sieg: Echo 2, kein Rekord, Chronik mit der Stufe des Echos")
	# Überlegene Party: Der Weg geht auf, das Echo wächst nicht.
	for held: Combatant in state.party:
		held.level = 1
	state.party[2].level = 1 + DungeonGenerator.UEBERLEGEN_AB
	_check(state.partei_ueberlegen(1) and not state.partei_ueberlegen(2), "überlegen ab %d Leveln über der Stufe, ein Held reicht" % DungeonGenerator.UEBERLEGEN_AB)
	state.boss_besiegt(2)
	_check(state.echo == {1: 2}, "überlegen besiegt: kein Echo")
	state.party[2].level = 60
	state.start_run(3)
	_bis_ebene(state, 5)
	state.boss_besiegt(5)
	_check(state.tiefste_ebene == 6 and state.echo == {1: 2}, "der Einstieg wächst auch dann")
	state.start_run(0)
	_bis_ebene(state, 2)
	state.boss_besiegt(2)
	_check(state.tiefste_ebene == 6, "ein flacherer Boss setzt ihn nie zurück")
	# Deckel des Echos.
	var stufen: Array[int] = []
	for siege in [20, 21, 500]:
		state.echo = {1: siege}
		stufen.append(EnemyFactory.boss_stufe(state.ebenen_karte_bauen(2), 2))
	_check(stufen == ([41, 41, 41] as Array[int]), "ab 20 Siegen wächst der Boss nicht weiter %s" % [stufen])
	_check(not state.ebenen_karte_bauen(1).legendary and not state.ebenen_karte_bauen(5).legendary,
		"normale Ebenen und andere Bosse tragen kein Echo")
	state.free()


## Großer Boss mit Namen: Der erste Sieg zählt genau einmal und gibt seine
## Belohnung, auch einer überlegenen Party.
func _test_erstsieg() -> void:
	print("Große Bosse: erster Sieg:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.party = TestContent.make_party()
	for held: Combatant in state.party:
		held.level = 9
	state.tiefste_ebene = 12
	state.echo = {5: 2}  # Echo aus der Zeit vor den Bossen mit Namen
	state.start_run(12, 1)
	_bis_ebene(state, 14)
	_check(not (state.current_run["card"] as DungeonCard).legendary and state.echo_siege(5) == 2,
		"vor dem ersten Sieg wirkt ein vorhandenes Echo nicht")
	var gold: int = state.gold
	var soll := Scaling.gold_preis(GrosseBosse.GOLD_BASIS, HauptDungeon.stufe(14))
	var ergebnis: Dictionary = state.boss_besiegt(14)
	_check(ergebnis["erstsieg"].get("id", &"") == &"ahnin" and ergebnis["erstsieg"].get("gold", 0) == soll
		and ergebnis["erstsieg"].get("rune", &"x") == &"" and state.gold == gold + soll,
		"Ebene 15: +%d Gold, keine Rune %s" % [soll, ergebnis])
	_check(int(state.current_run["bilanz"].get("gold", 0)) == soll and state.grosse_bosse.size() == 1
		and int(state.grosse_bosse[&"ahnin"]["level"]) == 9 and int(state.grosse_bosse[&"ahnin"]["zeit"]) > 0,
		"Gold steht in der Bilanz, Zeit und Party-Level sind gemerkt")
	_check(state.echo == {5: 3} and state.ebenen_karte_bauen(14).times_completed == 3, "danach wirkt das Echo samt den alten Siegen")
	_check(state.boss_besiegt(14)["erstsieg"].is_empty() and state.gold == gold + soll and state.echo == {5: 4},
		"zweiter Sieg: nur noch das Echo wächst")
	# Überlegene Party, Boss mit Rune.
	for held: Combatant in state.party:
		held.level = 90
	state.tiefste_ebene = 72
	state.start_run(72, 1)
	_bis_ebene(state, 74)
	var glocke: Dictionary = state.boss_besiegt(74)["erstsieg"]
	_check(glocke.get("id", &"") == &"glocke" and glocke.get("rune", &"") == &"rune_legendaer"
		and state.material_count(&"rune_legendaer") == 1 and int(state.current_run["bilanz"].get("materialien", 0)) == 1,
		"Ebene 75: dazu eine Rune, auch bei überlegener Party")
	_check(state.echo_siege(25) == 0, "ihr Echo wächst dabei nicht")
	# Andere Bosse geben nichts dergleichen: gewöhnliche und gewürfelte große.
	for ebene in [74, 77, 164]:
		state.tiefste_ebene = maxi(state.tiefste_ebene, ebene - 2)
		state.start_run(ebene - 2, 1)
		_bis_ebene(state, ebene)
		_check(state.boss_besiegt(ebene) == {"erstsieg": {}}, "Ebene %d: kein erster Sieg" % (ebene + 1))
	# Im Lauf eines Hosts bucht der Gast hier nichts.
	state.koop_lauf_beginnen(state.lauf_dict_neu(29, 7))
	_check(state.boss_besiegt(29) == {"erstsieg": {}} and not state.grosse_bosse.has(&"koenig"), "als Gast: nichts")
	state.koop_lauf_beenden()
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		var zeilen: Array[String] = state.erstsieg_texte(glocke)
		_check(zeilen.size() == 4 and zeilen[0].contains(GrosseBosse.anzeige_name(&"glocke"))
			and zeilen[1].contains(Loc.ganzzahl(int(glocke["gold"]))) and zeilen[2].contains(MaterialLibrary.display_name(&"rune_legendaer"))
			and state.erstsieg_texte(ergebnis["erstsieg"]).size() == 3 and state.erstsieg_texte({}).is_empty(),
			"%s: Zeilen fürs Ergebnisfenster %s" % [sprache, zeilen])
	Loc.set_language("de")
	state.free()


func _wandel_teile(items: Array) -> Array:
	return items.filter(func(item: ItemInstance) -> bool:
		return item.affixes.any(func(a: Affix) -> bool: return a.ist_wandel()))


## GameState mit eigenem Auto-Verkauf-Filter: Settings gibt es in diesem Test nicht.
func _zustand_mit_filter() -> Node:
	var skript := GDScript.new()
	skript.source_code = "extends \"res://autoload/game_state.gd\"\nvar probe_filter := BeuteFilter.standard()\n" \
		+ "func beute_filter() -> Dictionary:\n\treturn probe_filter\n"
	skript.reload()
	return skript.new()


## Die Ahnin gibt beim ersten Sieg ein seltenes Teil mit Wandel, genau einmal je
## Stand. Es liegt in den Funden des Siegs (beute_deckeln).
func _test_erstsieg_teil() -> void:
	print("Blinde Ahnin: Teil aus dem ersten Sieg:")
	var neu := func() -> Node:
		var state := _zustand_mit_filter()
		state.party = TestContent.make_party()
		state.tiefste_ebene = 12
		state.start_run(12, 1)
		_bis_ebene(state, 14)
		return state
	var state: Node = neu.call()
	# Mehr Funde als der Deckel.
	var funde: Array[ItemInstance] = []
	for i in 6:
		var fund := ItemLibrary.make_item(&"schwert", 1)
		fund.rarity = Enums.Rarity.EPIC
		funde.append(fund)
	state.boss_besiegt(14)
	var ergebnis: Dictionary = state.beute_deckeln(funde, 3)
	var teile: Array = ergebnis["items"]
	_check(teile.size() == 4 and _wandel_teile(teile) == [teile[0]] and int(ergebnis["anzahl"]) == 3,
		"liegt vorn bei den Funden und zählt nicht zum Deckel (%d Teile)" % teile.size())
	var teil: ItemInstance = teile[0]
	_check(teil.rarity == Enums.Rarity.RARE and teil.item_level >= HauptDungeon.stufe(14), "selten, Stufe %d" % teil.item_level)
	# Alles verkaufen, auch Besonderes; volle Taschen: Das Teil wartet.
	state.probe_filter["an"] = true
	state.probe_filter["besonderes"] = false
	state.probe_filter["seltenheit"] = [0, 1, 2, 3, 4]
	_check(BeuteFilter.trifft(teil, state.beute_filter(), state.schwaechste_stufe()), "der Auto-Verkauf ist so eingestellt, dass er es nähme")
	for i in state.TASCHEN_LIMIT:
		state.inventory.append(ItemLibrary.make_item(&"schwert", 1))
	var gold: int = state.gold
	_check(state.beute_aufnehmen(teil) == state.BeuteWeg.WARTET and state.gold == gold
		and state.beute_warteliste == ([teil] as Array[ItemInstance]), "volle Taschen: es wartet, der Auto-Verkauf nimmt es nicht")
	state.probe_filter = BeuteFilter.standard()
	_check(_wandel_teile(state.beute_deckeln([] as Array[ItemInstance], 3)["items"]).is_empty(), "nur einmal ausgegeben")
	state.boss_besiegt(14)
	_check((state.beute_deckeln([] as Array[ItemInstance], 3)["items"] as Array).is_empty(), "zweiter Sieg: keines mehr")
	# Alter Stand mit besiegter Ahnin.
	var stand: Dictionary = state.to_save_dict()
	var alt := _zustand_mit_filter()
	alt.apply_save_dict(stand)
	_check(alt.grosse_bosse.has(&"ahnin") and (alt.beute_deckeln([] as Array[ItemInstance], 3)["items"] as Array).is_empty(),
		"Stand mit besiegter Ahnin: nichts nachträglich")
	alt.start_run(12, 1)
	_bis_ebene(alt, 14)
	alt.boss_besiegt(14)
	_check((alt.beute_deckeln([] as Array[ItemInstance], 3)["items"] as Array).is_empty(), "auch nicht beim nächsten Sieg")
	alt.free()
	state.free()
	# Andere große Bosse geben keines; ein Neubeginn verwirft ein offenes.
	state = neu.call()
	state.tiefste_ebene = 27
	state.start_run(27, 1)
	_bis_ebene(state, 29)
	_check(state.boss_besiegt(29)["erstsieg"].get("id", &"") == &"koenig"
		and (state.beute_deckeln([] as Array[ItemInstance], 3)["items"] as Array).is_empty(), "anderer großer Boss: keines")
	state.free()
	state = neu.call()
	state.boss_besiegt(14)
	state.reset_to_new_game()
	_check((state.beute_deckeln([] as Array[ItemInstance], 3)["items"] as Array).is_empty(), "neues Spiel: keines aus dem alten")
	state.free()
	# Koop-Gast: sein eigener erster Sieg.
	state = _zustand_mit_filter()
	state.party = TestContent.make_party()
	state.tiefste_ebene = 15
	state.erstsieg_als_gast(14, 7)
	_check(_wandel_teile(state.beute_deckeln([] as Array[ItemInstance], 3)["items"]).size() == 1, "Koop-Gast: eigenes Teil")
	state.erstsieg_als_gast(14, 7)
	_check((state.beute_deckeln([] as Array[ItemInstance], 3)["items"] as Array).is_empty(), "Koop-Gast: genau einmal")
	state.free()


## Wahl beim ersten Sieg: genau dann, wenn tiefste_ebene wächst, und jede genau einmal.
func _test_boss_wahl() -> void:
	print("Wahl beim ersten Sieg:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.party = TestContent.make_party()
	state.start_run(0, 1)
	_bis_ebene(state, 2)
	_check(state.boss_wahlen.is_empty(), "vor dem Sieg: keine")
	state.boss_besiegt(2)
	_check(state.boss_wahlen.size() == 1 and int(state.boss_wahlen[0]["ebene"]) == 2
		and BossWahl.ANGEBOTE.all(func(was: StringName) -> bool: return BossWahl.hat(state.boss_wahlen[0], was)),
		"gewöhnlicher Boss auf Ebene 3: eine Wahl mit drei Angeboten")
	state.ebene_wechseln(3)
	_check(state.boss_wahlen.size() == 1, "der Weg weiter hinab legt keine zweite an")
	# Große Bosse und eine überlegene Party ebenso; derselbe oder ein flacherer Boss nicht.
	for held: Combatant in state.party:
		held.level = 90
	state.tiefste_ebene = 12
	state.start_run(12, 1)
	_bis_ebene(state, 14)
	state.boss_besiegt(14)
	_check(state.boss_wahlen.size() == 2 and int(state.boss_wahlen[1]["ebene"]) == 14 and state.boss_wahlen[1]["boss"] == HauptDungeon.boss_figur_id(14),
		"großer Boss, überlegene Party: ebenso, die ältere bleibt vorn")
	state.boss_besiegt(14)
	state.start_run(0, 1)
	_bis_ebene(state, 2)
	state.boss_besiegt(2)
	_check(state.boss_wahlen.size() == 2, "zweiter Sieg und flacherer Boss: keine")
	# Portal-Boss: ein Lauf mit Portal, dessen Tiefe über dem Einstieg läge.
	state.current_run["portal"] = {}
	state.current_run["stapel"] = [{}]
	state.boss_besiegt(17)
	_check(state.im_portal() and state.boss_wahlen.size() == 2 and state.tiefste_ebene == 15, "Portal-Boss: keine")
	state.current_run.erase("portal")
	state.current_run.erase("stapel")
	# Im Lauf eines Hosts bucht nur boss_wahl_als_gast.
	state.koop_lauf_beginnen(state.lauf_dict_neu(17, 7))
	state.boss_besiegt(17)
	_check(state.boss_wahlen.size() == 2, "als Gast: boss_besiegt legt keine an")
	# [Einstieg vorher, besiegter Boss (Ebenen-Index), Boss der Wahl (Ebenen-Index, -1 = keine)]
	for fall in [[15, 17, 17], [18, 17, -1], [18, 14, -1], [0, 17, 2], [12, 32, 14], [3, -1, -1]]:
		state.boss_wahlen.clear()
		state.tiefste_ebene = fall[0]
		state.tiefste_ebene_gutschreiben(fall[1])
		state.boss_wahl_als_gast(fall[1], fall[0])
		var kommt: bool = int(fall[2]) >= 0
		_check(state.boss_wahlen.size() == (1 if kommt else 0) and (not kommt or (int(state.boss_wahlen[0]["ebene"]) == int(fall[2])
			and state.boss_wahlen[0]["boss"] == HauptDungeon.boss_figur_id(fall[2])
			and state.boss_wahlen[0]["nur_einstieg"] == (fall[2] != fall[1]))),
			"Gast, Einstieg bis Ebene %d, Boss auf Ebene %d: %s" % [int(fall[0]) + 1, int(fall[1]) + 1,
				"Wahl der Ebene %d" % (int(fall[2]) + 1) if kommt else "keine"])
	# Immer beim selben tiefen Boss geholfen: je Boss-Ebene genau eine, bis der Einstieg dort ist.
	state.boss_wahlen.clear()
	state.tiefste_ebene = 0
	for i in 8:
		var vorher: int = state.tiefste_ebene
		state.tiefste_ebene_gutschreiben(17)
		state.boss_wahl_als_gast(17, vorher)
	_check(state.boss_wahlen.map(func(w: Dictionary) -> int: return int(w["ebene"])) == [2, 5, 8, 11, 14, 17],
		"achtmal beim Boss der Ebene 18 geholfen: je Boss-Ebene von 3 bis 18 genau eine Wahl")
	state.koop_lauf_beenden()
	# Nehmen: genau eines, genau einmal.
	state.reset_to_new_game()
	_check(state.boss_wahlen.is_empty(), "ein neues Spiel hat keine offene")
	state.party = TestContent.make_party()
	state.materials.clear()
	state.inventory.clear()
	state.start_run(0, 1)
	for ebene in [2, 5, 8]:
		state.tiefste_ebene = ebene - 2
		state.boss_besiegt(ebene)
	var teil: ItemInstance = state.boss_wahlen[1]["teil"]
	var buendel: Dictionary = (state.boss_wahlen[2]["buendel"] as Dictionary).duplicate()
	_check(not state.boss_wahl_nehmen(3, BossWahl.RUNE) and not state.boss_wahl_nehmen(-1, BossWahl.RUNE)
		and not state.boss_wahl_nehmen(0, &"alles") and state.boss_wahlen.size() == 3 and state.materials.is_empty(),
		"falsche Nummer oder unbekanntes Angebot: nichts ändert sich")
	_check(state.boss_wahl_nehmen(0, BossWahl.RUNE) and state.materials == {&"rune_selten": 1} and state.inventory.is_empty()
		and state.boss_wahlen.size() == 2 and int(state.current_run["bilanz"].get("materialien", 0)) == 1, "Rune: eine Rune, sonst nichts, die Wahl ist weg")
	for i in state.TASCHEN_LIMIT:
		state.inventory.append(ItemLibrary.make_item(&"schwert", 1))
	_check(state.boss_wahl_nehmen(0, BossWahl.TEIL) and state.beute_warteliste == ([teil] as Array[ItemInstance])
		and state.materials == {&"rune_selten": 1} and int(state.current_run["bilanz"]["items"].get(Enums.Rarity.RARE, 0)) == 1,
		"Teil bei vollen Taschen: es wartet, nichts geht verloren")
	state.materials.clear()
	_check(state.boss_wahl_nehmen(0, BossWahl.BUENDEL) and state.materials == buendel and buendel.size() == 4, "Bündel: Splitter und Werkstoffe %s" % [buendel])
	_check(state.boss_wahlen.is_empty() and not state.boss_wahl_nehmen(0, BossWahl.BUENDEL) and state.materials == buendel, "ein zweites Mal gibt es nichts")
	state.free()


## Anzeige am Dungeon-Tor: der flachste offene hinter dem tiefsten Einstieg,
## sonst der tiefste offene davor; dazu die übrigen offenen davor.
func _test_naechster_grosser_boss() -> void:
	print("Große Bosse: der nächste und die offenen davor:")
	var state: Node = load("res://autoload/game_state.gd").new()
	var alle: Array[int] = [15, 30, 45, 60, 75, 90, 105, 120, 135]
	# [tiefste Ebene (Index), nächster, offene davor (ab 1 gezählt)]
	for fall in [[0, &"ahnin", 0], [12, &"ahnin", 0], [15, &"koenig", 1], [72, &"glocke", 4], [75, &"wurzel", 5], [150, &"torwaechter", 9]]:
		state.tiefste_ebene = fall[0]
		_check(state.naechster_grosser_boss() == fall[1] and state.offene_grosse_bosse_davor() == alle.slice(0, fall[2]),
			"Einstieg bis Ebene %d: %s, davor %s" % [int(fall[0]) + 1, state.naechster_grosser_boss(), state.offene_grosse_bosse_davor()])
	var sieg := {"zeit": 1, "level": 1}
	state.tiefste_ebene = 60
	state.grosse_bosse = {&"ahnin": sieg, &"schmied": sieg}
	_check(state.naechster_grosser_boss() == &"glocke" and state.offene_grosse_bosse_davor() == ([30, 60] as Array[int]),
		"besiegte fallen aus der Liste")
	state.tiefste_ebene = 300
	state.grosse_bosse.erase(&"schmied")
	state.grosse_bosse[&"torwaechter"] = sieg
	_check(state.naechster_grosser_boss() == &"weberin" and state.offene_grosse_bosse_davor() == ([30, 45, 60, 75, 90, 105, 120] as Array[int]),
		"alles schon passiert: der tiefste offene, die übrigen darunter")
	for id in GrosseBosse.REIHE:
		state.grosse_bosse[id] = sieg
	_check(state.naechster_grosser_boss() == &"" and state.offene_grosse_bosse_davor().is_empty(), "alle zehn besiegt: keiner mehr")
	state.free()


## Mitgekämpfter Boss des Hosts: höchstens ein Abschnitt über dem eigenen Stand.
func _test_gast_gutschrift() -> void:
	print("Gutschrift für Co-op-Gäste:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.tiefste_ebene = 3
	for fall in [[4, 3], [2, 3], [5, 6], [32, 9], [8, 9], [-1, 9]]:
		state.tiefste_ebene_gutschreiben(fall[0])
		_check(state.tiefste_ebene == fall[1], "Boss auf Index %d: Einstieg bis Index %d" % [fall[0], fall[1]])
	_check(state.echo.is_empty(), "ohne Echo")
	# Erster Sieg nur innerhalb des eigenen Einstiegs (nach der Gutschrift).
	var gold: int = state.gold
	_check(state.erstsieg_als_gast(14, 7).is_empty() and state.gold == gold and state.grosse_bosse.is_empty(),
		"großer Boss jenseits des eigenen Einstiegs: bleibt offen")
	state.tiefste_ebene_gutschreiben(14)
	state.tiefste_ebene_gutschreiben(14)
	var erstsieg: Dictionary = state.erstsieg_als_gast(14, 7)
	_check(state.tiefste_ebene == 15 and erstsieg.get("id", &"") == &"ahnin" and int(erstsieg.get("gold", 0)) > 0
		and state.gold == gold + int(erstsieg.get("gold", 0)) and int(state.grosse_bosse[&"ahnin"]["level"]) == 7,
		"im eigenen Einstieg: erster Sieg samt Gold")
	_check(state.erstsieg_als_gast(14, 7).is_empty() and state.erstsieg_als_gast(11, 7).is_empty() and state.erstsieg_als_gast(-1, 7).is_empty(),
		"noch einmal, gewöhnlicher Boss, keine Ebene: nichts")
	state.free()


func _test_recruiting() -> void:
	print("Taverne / Rekrutierung (Ein-Helden-Start):")
	var state: Node = load("res://autoload/game_state.gd").new()
	_check(state.party.is_empty(), "frischer Start: Party ist leer (Held wird im Menü erstellt)")

	_check(state.recruit("Aldric", &"krieger"), "erster Held wird rekrutiert")
	_check(state.party.size() == 1, "Party hat 1 Helden")
	var aldric: Combatant = state.party[0]
	_check(aldric.level == 1 and aldric.stats.strength == 5 and aldric.stats.luck == 5,
		"Rekrut startet identisch: Level 1, überall 5")
	_check(aldric.equipment.has(Enums.EquipSlot.WEAPON), "Kit-Startwaffe ist angelegt")
	_check(aldric.skills.size() == 1 and aldric.skills[0].is_valid(),
		"Kit-Skill ist gelernt und gültig")

	_check(not state.recruit("Aldric", &"feuermagier"),
		"derselbe Held kann nicht doppelt angeheuert werden")

	var mage_ok: bool = state.recruit("Mira", &"feuermagier")
	var mira: Combatant = state.party[1]
	var mira_fire := mira.skills[0].get_element() != null \
		and mira.skills[0].get_element().element == Enums.Element.FIRE
	_check(mage_ok and mira_fire, "Kits unterscheiden sich (Mira startet mit Feuerzauber)")

	state.recruit("Talin", &"heiler")
	state.recruit("Runa", &"giftmischer")
	_check(state.party.size() == 4, "Party lässt sich in der Taverne auf 4 füllen")
	_check(not state.recruit("Aldric", &"krieger"),
		"derselbe Held nie doppelt (auch bei voller Party)")

	# Taverne-Bank: mehr Helden als Party-Plätze, Austauschen jederzeit.
	_check(state.recruit("Edda", &"krieger"), "5. Held ist anheuerbar")
	_check(state.party.size() == 4 and state.reserve.size() == 1,
		"5. Held landet auf der Bank, Party bleibt bei 4")
	var edda: Combatant = state.reserve[0]
	_check(not state.activate_hero(edda),
		"volle Party: Bank-Held kann nicht nachrücken")
	var talin: Combatant = state.party[2]
	_check(state.bench_hero(talin), "Party-Held lässt sich auf die Bank legen")
	_check(state.party.size() == 3 and state.reserve.size() == 2,
		"nach dem Ablegen: 3 aktiv, 2 auf der Bank")
	_check(state.activate_hero(edda), "Bank-Held rückt in den freien Slot nach")
	_check(edda in state.party and edda not in state.reserve,
		"Aktivieren verschiebt wirklich (Bank » Party)")
	while state.party.size() > 1:
		state.bench_hero(state.party[state.party.size() - 1])
	_check(state.party.size() == 1 and not state.bench_hero(state.party[0]),
		"der letzte eigene Held bleibt immer in der Party")
	_check(HeroLibrary.available_names(state.party + state.reserve).size()
		== HeroLibrary.HERO_NAMES.size() - 5,
		"Namensvorschläge kennen Party UND Bank")

	# Charakter-Erstellung: freie Namen + Porträt, Limit 10 Helden.
	_check(not state.recruit("   ", &"krieger"), "leerer Name wird abgelehnt")
	_check(state.recruit("Zora die Kühne", &"feuermagier", 104),
		"eigener Name + Porträt sind erlaubt (Char-Erstellung)")
	_check(not state.recruit("Zora die Kühne", &"heiler"),
		"doppelter Name wird abgelehnt")
	var zora: Combatant = null
	for member in state.party + state.reserve:
		if member.display_name == "Zora die Kühne":
			zora = member
	_check(zora != null and zora.portrait_tile == 104 and zora.sprite != null,
		"gewähltes Porträt sitzt am Helden")
	var extra := 0
	while state.hero_count() < HeroLibrary.MAX_HEROES:
		extra += 1
		state.recruit("Recke %d" % extra, &"krieger")
	_check(not state.recruit("Der Elfte", &"krieger"),
		"mehr als %d Helden gehen nicht" % HeroLibrary.MAX_HEROES)
	state.free()

	# Start-Loadouts: WAFFE wählen statt Klasse — inkl. Nebenhand.
	var sword_board := HeroLibrary.create_hero("Testfried", &"schwert_schild")
	_check(sword_board.equipment.has(Enums.EquipSlot.WEAPON)
		and sword_board.equipment.has(Enums.EquipSlot.OFF_HAND),
		"Schwert & Schild belegt Haupt- UND Nebenhand")
	var twin_daggers := HeroLibrary.create_hero("Testine", &"dolche")
	_check(twin_daggers.equipment.has(Enums.EquipSlot.OFF_HAND)
		and twin_daggers.equipment[Enums.EquipSlot.OFF_HAND].base.id == &"dolch",
		"Zwei Dolche: der zweite sitzt in der Nebenhand (Dual Wield)")
	var archer := HeroLibrary.create_hero("Testbrand", &"bogen")
	_check(archer.equipment.has(Enums.EquipSlot.OFF_HAND)
		and archer.equipment[Enums.EquipSlot.OFF_HAND].base.quiver,
		"Bogen kommt mit Köcher in der Nebenhand")
	var legacy := HeroLibrary.create_hero("Testwig", &"feuermagier")
	_check(legacy.skills[0].get_element() != null
		and legacy.skills[0].get_element().element == Enums.Element.FIRE,
		"alte Kit-IDs (feuermagier) mappen aufs neue Loadout")
	_check(legacy.equipment.has(Enums.EquipSlot.OFF_HAND)
		and legacy.equipment[Enums.EquipSlot.OFF_HAND].base.id == &"relikt",
		"Offensivstab kommt mit Relikt in der Nebenhand")
	var healer := HeroLibrary.create_hero("Testrud", &"heiligstab")
	_check(healer.equipment.has(Enums.EquipSlot.OFF_HAND)
		and healer.equipment[Enums.EquipSlot.OFF_HAND].base.id == &"heiligkreuz",
		"Heiligstab kommt mit Heiligem Kreuz in der Nebenhand")
	_check(healer.spell_damage() > HeroLibrary.create_hero("Testlos",
		&"schwert_schild").spell_damage(),
		"die Zauber-Nebenhand zählt in die Zauberkraft")
	var descriptions_ok := true
	for loadout_id in HeroLibrary.STARTER_LOADOUTS:
		if HeroLibrary.loadout_description(loadout_id).is_empty():
			descriptions_ok = false
	_check(descriptions_ok, "jedes Loadout hat eine Werte-Beschreibung")
	_check("Schaden" in HeroLibrary.loadout_description(&"schwert_schild")
		and "Rüstung" in HeroLibrary.loadout_description(&"schwert_schild"),
		"Beschreibung zeigt Waffen- UND Nebenhand-Werte")


func _test_bestiary() -> void:
	print("Bestiarium (Kill-Zähler):")
	var state: Node = load("res://autoload/game_state.gd").new()
	_check(state.kills_of(&"wolf") == 0, "unbekannte Gegner starten bei 0")
	state.record_kill(&"wolf")
	state.record_kill(&"wolf")
	state.record_kill(&"schleim")
	state.record_kill(&"")  # leere ID (z.B. Beschwörungen) zählt nicht
	_check(state.kills_of(&"wolf") == 2 and state.kills_of(&"schleim") == 1,
		"Kills werden pro Grundtyp gezählt")
	_check(state.bestiary.size() == 2, "leere IDs landen nicht im Bestiarium")

	state.medals = 7
	var restored: Node = load("res://autoload/game_state.gd").new()
	restored.apply_save_dict(state.to_save_dict())
	_check(restored.kills_of(&"wolf") == 2, "Bestiarium übersteht den Speicher-Rundweg")
	_check(restored.medals == 7, "Mini-Medaillen überstehen den Speicher-Rundweg")
	state.free()
	restored.free()


## Co-op-Gast tritt dem Dungeon des Hosts bei: der eigene laufende Dungeon
## bleibt im Spielstand und ist nach dem Verlassen wieder da. Der Lauf des Hosts
## wird nie gespeichert und ändert den eigenen Fortschritt nicht.
func _test_koop_eigener_run() -> void:
	print("Co-op: eigener Run bleibt beim Beitritt erhalten:")
	var pfad := "user://selftest_koop_gast.json"
	SaveManager.delete_save(pfad)
	var state = load("res://autoload/game_state.gd").new()
	state.party = TestContent.make_party()
	state.tiefste_ebene = 6
	state.echo = {1: 2, 3: 4}
	state.start_run(3, 11)
	state.ebene_wechseln(4)
	state.current_run["defeated"] = [4001]
	state.current_run["player_pos"] = Vector2(40, 50)
	var eigener: Dictionary = state.current_run
	var host_run: Dictionary = state.lauf_dict_neu(8, 77)
	state.koop_lauf_beginnen(host_run)
	_check(state.coop_guest_run and is_same(state.current_run, host_run), "Gast spielt im Run des Hosts")
	_check(not (state.current_run["card"] as DungeonCard).legendary and (state.current_run["card"] as DungeonCard).haupt_ebene == 8,
		"der Boss des Hosts trägt nicht das Echo des Gasts")
	var daten: Dictionary = state.to_save_dict()
	_check(daten.has("current_run") and int(daten["current_run"].get("floor", -1)) == 4 and int(daten["current_run"]["run_seed"]) == 11,
		"gespeichert wird der EIGENE Run (Ebene 5), nicht der des Hosts")
	# Alles, was der Lauf des Hosts an Fortschritt bringen könnte.
	var vorher := [state.tiefste_ebene, state.echo.duplicate(), state.chronik.duplicate(), state.letzter_lauf.duplicate()]
	state.serien_boss_merken(state.party)
	state.current_run["boss_defeated"] = true
	state.boss_besiegt(8)
	state.ebene_wechseln(9)
	state.ebene_wechseln(30)
	_check([state.tiefste_ebene, state.echo, state.chronik, state.letzter_lauf] == vorher and state.lauf_stand().is_empty(),
		"Einstieg, Echo, Chronik und letzter Lauf des Gasts bleiben, wie sie sind")
	_check(state.save_game(pfad), "Speichern während der Sitzung")
	var geladen = load("res://autoload/game_state.gd").new()
	_check(geladen.load_game(pfad) and not geladen.coop_guest_run and int(geladen.current_run["floor"]) == 4
		and geladen.current_run["defeated"] == [4001] and geladen.current_run["player_pos"] == Vector2(40, 50)
		and int(geladen.current_run["run_seed"]) == 11 and geladen.tiefste_ebene == 6 and geladen.echo == {1: 2, 3: 4},
		"aus der Datei kommt der eigene Lauf mit eigenem Fortschritt")
	geladen.free()
	SaveManager.delete_save(pfad)
	state.koop_lauf_beenden()
	_check(not state.coop_guest_run and is_same(state.current_run, eigener) and state.current_run["defeated"] == [4001],
		"nach dem Verlassen ist der eigene Run wieder da")
	state.koop_lauf_beginnen(host_run)
	state.clear_run()
	_check(is_same(state.current_run, eigener) and not state.coop_guest_run, "auch clear_run im Gast-Run holt den eigenen zurück")
	var ohne = load("res://autoload/game_state.gd").new()
	ohne.koop_lauf_beginnen(host_run)
	_check(not ohne.to_save_dict().has("current_run"), "ohne eigenen Run: im Stand steht kein Lauf")
	ohne.koop_lauf_beenden()
	_check(ohne.current_run.is_empty(), "ohne eigenen Run: danach leer wie bisher")
	state.free()
	ohne.free()


## Prüfung 2026-11-09: ohne Helden und ohne Datei legt Autosave keinen Slot an.
func _test_leerer_slot_bleibt_leer() -> void:
	print("Leerer Slot bleibt leer:")
	var state = load("res://autoload/game_state.gd").new()
	var slot_vorher := SaveManager.active_slot
	SaveManager.active_slot = 97
	if state.has_save_file():
		print("  (Slot 97 hat eine Datei — Prüfung übersprungen)")
	else:
		state.slot_gesperrt = false
		state.party.clear()
		_check(not state.autosave() and not state.has_save_file(), "Autosave ohne Helden schreibt nichts")
	SaveManager.active_slot = slot_vorher
	state.free()


func _test_bank_training() -> void:
	print("Bank-Training (Mittraining + Taverne):")
	var state: Node = load("res://autoload/game_state.gd").new()
	for name in ["A", "B", "C", "D", "E"]:
		state.recruit(name, &"krieger")
	for member in state.party:
		member.level = 30
	state.party[3].level = 25
	var bank: Combatant = state.reserve[0]
	_check(state.bank_ziel_level() == 20, "Ziel: 5 Level unter dem Schwächsten (25 » 20)")
	var vorher := bank.xp
	state.bank_mittraining(1000)
	_check(bank.level > 1 or bank.xp > vorher, "Bank-Held trainiert mit (10 % der Kampf-XP)")
	state.bank_mittraining(10000000)
	_check(bank.level == 20, "Mittraining stoppt an der Grenze (Lv %d)" % bank.level)
	bank.level = 3
	bank.xp = 0
	var kosten: int = state.training_kosten(bank)
	state.gold = kosten - 1
	_check(not state.bank_trainieren(bank), "zu wenig Gold: kein Training")
	state.gold = kosten
	var punkte_vorher := bank.stat_points
	_check(state.bank_trainieren(bank) and bank.level == 20 and state.gold == 0,
		"Taverne-Training: Lv 3 » 20 für %d Gold" % kosten)
	_check(bank.stat_points > punkte_vorher, "mit allen Statuspunkten")
	_check(not state.bank_trainieren(bank), "am Ziel kein weiteres Training")
	state.free()


## Taverne-Training nach einer Wiedergeburt: Level unter 100 kosten je
## Wiedergeburt das Zehnfache (Deckel 10^9), Level ab 100 und Helden ohne
## Wiedergeburt den Grundpreis. Die festen Zahlen sind die Zielgröße aus
## DESIGN.md; ändert sich die Preisformel, müssen sie neu bestimmt werden.
func _test_training_wiedergeburt() -> void:
	print("Taverne-Training nach Wiedergeburt:")
	var state: Node = load("res://autoload/game_state.gd").new()
	for name in ["A", "B", "C", "D", "E"]:
		state.recruit(name, &"krieger")
	var bank: Combatant = state.reserve[0]
	var party_level := func(level: int) -> void:
		for member in state.party:
			member.level = level
	# Grundpreis unverändert: Summe der alten Formel über Stufe 1..99.
	party_level.call(105)
	var grund := 0
	for stufe in range(1, 100):
		grund += roundi(10 * (8 + stufe * 4) * Scaling.factor(stufe))
	_check(state.bank_ziel_level() == 100 and state.training_kosten(bank) == grund and grund == 1725225,
		"ohne Wiedergeburt: 1 » 100 kostet den alten Preis (%d Gold)" % state.training_kosten(bank))
	_check(state.training_preis_je_level(1) == 120 and state.training_preis_je_level(99) == 73186
		and state.training_preis_je_level(99, 0) == 73186, "Grundpreis je Level: 120 (Lv 1), 73186 (Lv 99)")
	_check(state.training_aufpreis(0) == 1 and state.training_aufpreis(-1) == 1 and state.training_aufpreis(1) == 10
		and state.training_aufpreis(3) == 1000 and state.training_aufpreis(9) == 1000000000
		and state.training_aufpreis(30) == 1000000000, "Aufpreis: 10^Wiedergeburten, Deckel 10^9")
	# Aufpreis: genau ×10 und ×100.
	bank.rebirths = 1
	_check(state.training_kosten(bank) == 17252250, "eine Wiedergeburt: ×10 (%d Gold)" % state.training_kosten(bank))
	bank.rebirths = 2
	_check(state.training_kosten(bank) == 172522500, "zwei Wiedergeburten: ×100 (%d Gold)" % state.training_kosten(bank))
	# Deckel: 9 und 30 Wiedergeburten kosten gleich, der Preis bleibt exakt.
	bank.rebirths = 9
	var deckel: int = state.training_kosten(bank)
	bank.rebirths = 30
	_check(deckel == 1725225 * 1000000000 and state.training_kosten(bank) == deckel and deckel > 0
		and deckel < 9007199254740992, "Deckel bei 9 Wiedergeburten, Preis unter 2^53 (%d)" % deckel)
	# Level ab 100 kosten den Grundpreis.
	party_level.call(160)
	bank.level = 120
	bank.rebirths = 2
	var ab_100: int = state.training_kosten(bank)
	bank.rebirths = 0
	_check(ab_100 == state.training_kosten(bank) and ab_100 == 11570348 and not state.training_hat_aufpreis(bank),
		"Level 120 » 155: mit zwei Wiedergeburten wie ohne (%d Gold)" % ab_100)
	# Gemischt: unter 100 mit Aufpreis, darüber Grundpreis.
	party_level.call(150)
	bank.level = 1
	bank.rebirths = 1
	_check(state.training_kosten(bank) == 10 * grund + 8916278 and state.training_kosten(bank) == 26168528,
		"Level 1 » 145 mit einer Wiedergeburt: 10 × (1 » 100) + Grundpreis (100 » 145) = %d" % state.training_kosten(bank))
	# Teilstrecke.
	party_level.call(105)
	bank.level = 90
	_check(state.training_kosten(bank) == 6159230, "Level 90 » 100 mit einer Wiedergeburt: %d Gold" % state.training_kosten(bank))
	# Kauf und Schleife: Nach der nächsten Wiedergeburt kostet dieselbe Strecke das Zehnfache.
	bank.level = 1
	bank.xp = 0
	var preis: int = state.training_kosten(bank)
	state.gold = preis - 1
	_check(not state.bank_trainieren(bank) and bank.level == 1, "ein Gold zu wenig: kein Training")
	state.gold = preis
	_check(state.bank_trainieren(bank) and state.gold == 0 and bank.level == 100 and bank.can_rebirth(),
		"Kauf: Level 100, Gold aufgebraucht, Wiedergeburt möglich")
	_check(bank.rebirth() and bank.rebirths == 2 and bank.level == 1 and state.training_kosten(bank) == preis * 10,
		"nach der Wiedergeburt kostet 1 » 100 das Zehnfache (%d)" % state.training_kosten(bank))
	# Kein neues Speicherfeld: Der Preis folgt dem Zähler im Helden.
	var kopie := Combatant.from_dict(bank.to_dict())
	_check(state.training_kosten(kopie) == state.training_kosten(bank), "Speicher-Rundweg des Helden: derselbe Preis")
	var alt_daten: Dictionary = bank.to_dict()
	alt_daten.erase("rebirths")
	var alt := Combatant.from_dict(alt_daten)
	_check(alt.rebirths == 0 and state.training_kosten(alt) == grund, "Held aus altem Stand ohne Feld: Grundpreis")
	# Das kostenlose Mittraining bleibt, auch für Wiedergeborene.
	var xp_vorher := bank.xp
	state.bank_mittraining(1000)
	_check(bank.level > 1 or bank.xp > xp_vorher, "Mittraining gibt Wiedergeborenen weiter XP")
	# Texte der Taverne (sachlich, zweisprachig, mit Tausendertrennung).
	bank.level = 1
	bank.rebirths = 2
	Loc.set_language("de")
	_check(state.training_aufpreis_zeile(bank) == "Wiedergeburt ×2: Level unter 100 kosten ×100."
		and state.training_hat_aufpreis(bank), "Zeile der Taverne: „%s“" % state.training_aufpreis_zeile(bank))
	_check(state.training_knopf_text(100, 172522500) == "Training » Lv 100\n172.522.500 Gold"
		and state.training_knopf_text(100, 172522500, true) == "Wirklich trainieren?\n172.522.500 Gold",
		"Knopf und Rückfrage nennen den Preis mit Tausenderpunkten")
	bank.rebirths = 12
	_check(state.training_aufpreis_zeile(bank) == "Wiedergeburt ×12: Level unter 100 kosten ×1.000.000.000.",
		"Deckel in der Zeile: „%s“" % state.training_aufpreis_zeile(bank))
	Loc.set_language("en")
	bank.rebirths = 2
	_check(state.training_aufpreis_zeile(bank) == "Rebirth ×2: levels below 100 cost ×100."
		and state.training_knopf_text(100, 172522500) == "Train » lv 100\n172,522,500 gold"
		and state.training_knopf_text(100, 172522500, true) == "Really train?\n172,522,500 gold", "auf Englisch mit Kommas")
	Loc.set_language("de")
	bank.rebirths = 0
	_check(state.training_aufpreis_zeile(bank) == "" and not state.training_hat_aufpreis(bank), "ohne Wiedergeburt: keine Zeile")
	bank.rebirths = 2
	bank.level = 120
	_check(state.training_aufpreis_zeile(bank) == "", "ab Level 100: keine Zeile (kein Aufpreis im Preis)")
	state.free()


## Serie und Co-op: Als Gast gehört der Lauf dem Host — die eigene Serie liegt
## mit dem eigenen Lauf beiseite und ist danach wieder da.
func _test_serie_im_koop() -> void:
	print("Serie als Co-op-Gast:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.start_run()
	state.current_run["serie"] = 2
	_check(state.serie() == 2 and state.serie_gespeichert() == 2, "eigener Lauf: Serie 2")
	var host_run: Dictionary = state.lauf_dict_neu(2, 7)
	host_run["boss_defeated"] = true
	host_run.erase("serie")  # der Host schickt sie nicht
	state.koop_lauf_beginnen(host_run)
	_check(state.serie() == 0 and state.serie_gespeichert() == 0 and state.serie_nach_abstieg() == 0,
		"als Gast: keine Serie, obwohl der eigene Lauf Serie 2 trägt")
	state.serien_boss_merken(state.party)
	state.ebene_wechseln(3)
	_check(not state.current_run.has("boss_zaehlt") and not state.current_run.has("serie")
		and int(state.eigener_run.get("serie", -1)) == 2, "Ebenenwechsel als Gast: weder Zählen noch Merkfeld im Lauf des Hosts")
	_check(int(state.to_save_dict()["current_run"].get("serie", -1)) == 2, "gespeichert wird der eigene Lauf mit Serie 2")
	state.koop_lauf_beenden()
	_check(state.serie() == 2, "nach der Sitzung gilt die eigene Serie wieder")
	state.free()


## Spieltest 2026-10-24: Bank und Zurückholen änderte die Party-Reihenfolge.
func _test_bank_reihenfolge() -> void:
	print("Bank-Reihenfolge:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.party.clear()
	for name in ["Tank", "dps", "mage", "healer"]:
		var stats := StatBlock.new()
		state.party.append(Combatant.create(name, stats, true))
	var dps: Combatant = state.party[1]
	state.bench_hero(dps)
	state.activate_hero(dps)
	var namen: Array = state.party.map(func(c: Combatant) -> String: return c.display_name)
	_check(namen == ["Tank", "dps", "mage", "healer"], "zurückgeholter Held steht wieder an seinem Platz %s" % [namen])
	state.free()
