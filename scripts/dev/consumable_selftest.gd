extends SceneTree
## Headless-Selbsttest für Verbrauchsgegenstände, Kaufen & Alchemie:
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/consumable_selftest.gd

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_library()
	_test_percent_healing()
	_test_cures()
	_test_shop_and_crafting()
	_test_helden_inventar()
	_test_startausstattung_und_bank()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Consumable-Tests bestanden")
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


func _fighter(vitality: int) -> Combatant:
	var stats := StatBlock.new()
	stats.vitality = vitality
	stats.spirit = 4
	return Combatant.create("Test", stats, true)


func _test_library() -> void:
	print("Katalog:")
	_check(ConsumableLibrary.all_defs().size() >= 11, "mindestens 11 Consumables")
	_check(ConsumableLibrary.buyable_defs().size() >= 2,
		"einfache Tränke sind kaufbar (Heil-/Manatrank)")
	var all_craftable := true
	for def in ConsumableLibrary.all_defs():
		if not def.is_craftable():
			all_craftable = false
	_check(all_craftable, "ALLE Tränke sind craftbar")

	# Ein Kur-Trank pro Statuseffekt + Allheilmittel aus allen zusammen.
	var covered := {}
	for def in ConsumableLibrary.all_defs():
		if def.effect == Enums.ConsumableEffect.CURE_AILMENTS and def.cures.size() == 1:
			covered[def.cures[0]] = true
	_check(covered.size() == Battle.CURABLE_STATUSES.size(),
		"pro heilbarem Statuseffekt genau ein eigener Kur-Trank (%d)" % covered.size())
	var panacea := ConsumableLibrary.get_def(&"allheilmittel")
	_check(panacea.cures.size() == Battle.CURABLE_STATUSES.size(),
		"Allheilmittel entfernt alle Statuseffekte")
	_check(panacea.craft_consumables.size() == Battle.CURABLE_STATUSES.size(),
		"Allheilmittel wird aus ALLEN Kur-Tränken gecraftet (%d)"
		% panacea.craft_consumables.size())


func _test_percent_healing() -> void:
	print("Prozent-Heilung (Skalierung bis Level 100):")
	var battle := Battle.new()
	var actor := _fighter(5)
	var small := _fighter(5)     # 60 Max-HP » Flat 30 greift (20% wären nur 12)
	var big := _fighter(100)     # 820 Max-HP » 20% = 164 schlägt Flat 30
	battle.start([actor, small, big], [_fighter(1)])

	var heal := ConsumableLibrary.get_def(&"heiltrank")
	small.hp = 1
	battle.use_consumable(actor, heal, small)
	_check(small.hp == 31, "kleiner Charakter: Flat-Wert greift (1 + 30)")
	big.hp = 1
	battle.use_consumable(actor, heal, big)
	_check(big.hp == 1 + roundi(big.max_hp * 0.2),
		"großer Charakter: Prozent-Wert greift (+%d HP)" % roundi(big.max_hp * 0.2))

	var mana := ConsumableLibrary.get_def(&"manatrank")
	big.stats.spirit = 100
	big.recompute_derived()
	big.mp = 0
	battle.use_consumable(actor, mana, big)
	_check(big.mp == roundi(big.max_mp * 0.2), "Manatrank skaliert ebenfalls prozentual")


func _test_cures() -> void:
	print("Kur-Tränke:")
	var battle := Battle.new()
	var actor := _fighter(5)
	var target := _fighter(5)
	battle.start([actor, target], [_fighter(1)])

	target.add_status(Enums.Status.BURN, 3, 5)
	target.add_status(Enums.Status.POISON_DOT, 3, 5)
	battle.use_consumable(actor, ConsumableLibrary.get_def(&"brandsalbe"), target)
	_check(not target.has_status(Enums.Status.BURN), "Brandsalbe entfernt Brand")
	_check(target.has_status(Enums.Status.POISON_DOT), "… aber nicht Gift (spezifisch!)")

	target.add_status(Enums.Status.STUN, 1, 0)
	target.add_status(Enums.Status.SLOW, 2, 30)
	target.add_status(Enums.Status.SHIELD, 3, 10)
	battle.use_consumable(actor, ConsumableLibrary.get_def(&"allheilmittel"), target)
	_check(not target.has_status(Enums.Status.POISON_DOT)
		and not target.has_status(Enums.Status.STUN)
		and not target.has_status(Enums.Status.SLOW),
		"Allheilmittel entfernt alle Leiden")
	_check(target.has_status(Enums.Status.SHIELD), "positive Effekte (Schild) bleiben")


func _test_shop_and_crafting() -> void:
	print("Kaufen & Alchemie:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.gold = 30

	var heal := ConsumableLibrary.get_def(&"heiltrank")
	_check(state.buy(heal) and state.consumable_count(&"heiltrank") == 1
		and state.gold == 5, "Heiltrank kaufen: Gold runter, Bestand hoch")
	_check(not state.buy(heal), "zu wenig Gold » Kauf abgelehnt")
	var nicht_kaufbar := ConsumableLibrary.get_def(&"allheilmittel")
	state.gold = 9999
	_check(not state.buy(nicht_kaufbar), "das Allheilmittel kann man nicht kaufen (nur brauen)")

	# Heiltrank craften: 2× Heilkraut.
	_check(not state.can_craft(heal), "ohne Materialien kein Craften")
	state.add_material(&"heilkraut", 2)
	_check(state.craft(heal) and state.consumable_count(&"heiltrank") == 2
		and state.material_count(&"heilkraut") == 0,
		"Heiltrank gecraftet, Materialien verbraucht")

	# Allheilmittel: erst ALLE Kur-Tränke craften, dann kombinieren.
	var panacea := ConsumableLibrary.get_def(&"allheilmittel")
	state.add_material(&"reinigungssalz", 2 * panacea.craft_consumables.size())
	for id in panacea.craft_consumables:
		state.craft(ConsumableLibrary.get_def(id))
	_check(state.can_craft(panacea), "alle Kur-Tränke vorhanden » Allheilmittel craftbar")
	_check(state.craft(panacea) and state.consumable_count(&"allheilmittel") == 1,
		"Allheilmittel gecraftet")
	_check(state.consumable_count(&"brandsalbe") == 0,
		"Zutaten-Tränke wurden dabei verbraucht")
	state.free()


## Helden-Inventar (Lutz 2026-11-12): 10 Plätze je Held, ein Platz je Trank,
## nur Verbrauchsgüter; der Vorrat ist davon getrennt und nur in der Stadt
## erreichbar. Zwischen Helden lässt sich überall umpacken.
func _test_helden_inventar() -> void:
	print("Helden-Inventar:")
	var state: Node = load("res://autoload/game_state.gd").new()
	var a := _fighter(5)
	var b := _fighter(5)
	state.party.append(a)
	state.party.append(b)
	_check(Combatant.ITEM_PLAETZE == 10 and a.items.is_empty() and a.items_frei() == 10,
		"jeder Held hat 10 leere Plätze")
	state.gold = 10000
	var heil := ConsumableLibrary.get_def(&"heiltrank")
	for i in 12:
		state.buy(heil)
	_check(state.consumable_count(&"heiltrank") == 12 and a.items.is_empty() and b.items.is_empty(),
		"Kauf füllt den Vorrat, nicht die Inventare")
	state.add_material(&"manabluete", 2)
	state.craft(ConsumableLibrary.get_def(&"manatrank"))
	_check(state.consumable_count(&"manatrank") == 1 and a.items.is_empty(), "Brauen füllt den Vorrat")

	_check(state.vorrat_erreichbar(), "in der Stadt (kein Lauf) ist der Vorrat erreichbar")
	var gelegt := 0
	for i in 12:
		if state.in_inventar_legen(a, &"heiltrank"):
			gelegt += 1
	_check(gelegt == 10 and a.items.size() == 10 and a.items_frei() == 0
		and state.consumable_count(&"heiltrank") == 2,
		"10 Tränke passen hinein, der elfte bleibt im Vorrat (%d gelegt, Vorrat %d)"
		% [gelegt, state.consumable_count(&"heiltrank")])
	_check(not state.in_inventar_legen(b, &"grosser_heiltrank") and b.items.is_empty(),
		"was nicht im Vorrat liegt, lässt sich nicht einstecken")
	_check(not b.item_einstecken(&"heilkraut") and not b.item_einstecken(&"eisenschwert")
		and not b.item_einstecken(&"") and b.items.is_empty(),
		"Materialien und Ausrüstung gehören nicht ins Inventar")
	_check(b.item_einstecken(&"trockentuch") and b.item_einstecken(&"belebungselixier")
		and b.item_einstecken(&"allheilmittel") and b.items.size() == 3,
		"jedes Verbrauchsgut der Bibliothek passt hinein")

	# Zwischen Helden verschieben.
	_check(state.trank_geben(a, 0, b) and a.items.size() == 9 and b.items.size() == 4
		and b.item_anzahl(&"heiltrank") == 1, "Trank von A an B gegeben")
	_check(not state.trank_geben(a, 0, a) and not state.trank_geben(a, 99, b) and a.items.size() == 9,
		"an sich selbst oder von einem leeren Platz: nichts passiert")
	while b.items_frei() > 0:
		b.item_einstecken(&"manatrank")
	_check(not state.trank_geben(a, 0, b) and a.items.size() == 9 and b.items.size() == 10,
		"volles Inventar nimmt nichts an")
	# Zurück in den Vorrat.
	_check(state.in_vorrat_legen(a, 0) and a.items.size() == 8 and state.consumable_count(&"heiltrank") == 3,
		"Trank zurück in den Vorrat gelegt")

	# Im Dungeon: der Vorrat ist nicht erreichbar, Verschieben zwischen Helden geht.
	state.current_run = {"card": CardFactory.make_starter_card(), "floor": 0}
	_check(not state.vorrat_erreichbar(), "im Dungeon ist der Vorrat nicht erreichbar")
	_check(not state.in_inventar_legen(a, &"heiltrank") and a.items.size() == 8
		and state.consumable_count(&"heiltrank") == 3, "im Dungeon: nichts aus dem Vorrat ins Inventar")
	_check(not state.in_vorrat_legen(a, 0) and a.items.size() == 8, "im Dungeon: nichts zurück in den Vorrat")
	b.item_nehmen(&"manatrank")
	_check(state.trank_geben(a, 0, b) and a.items.size() == 7 and b.items.size() == 10,
		"im Dungeon: Verschieben zwischen Helden geht")
	# Gefallene behalten ihr Inventar und lassen sich umpacken.
	a.hp = 0
	b.item_nehmen(&"manatrank")
	_check(a.items.size() == 7 and state.trank_geben(a, 0, b) and a.items.size() == 6,
		"gefallener Held behält sein Inventar, es lässt sich umpacken")
	# Co-op-Gast mit wartendem eigenem Lauf: ebenfalls gesperrt.
	state.eigener_run = state.current_run
	state.current_run = {}
	_check(not state.vorrat_erreichbar(), "wartender eigener Lauf (Co-op-Gast): Vorrat gesperrt")
	state.eigener_run = {}
	_check(state.vorrat_erreichbar(), "ohne Lauf wieder erreichbar")

	# Fahrender Händler: Tränke in freie Plätze, Reihenfolge der Party.
	a.items.clear()
	b.items.clear()
	while a.items_frei() > 1:
		a.item_einstecken(&"heiltrank")
	_check(state.inventar_frei() == 11, "freie Plätze der Party: 1 + 10")
	_check(state.trank_einstecken(&"manatrank") and a.items.size() == 10 and a.items[9] == &"manatrank",
		"erster freier Platz: beim ersten Helden")
	_check(state.trank_einstecken(&"manatrank") and b.items == [&"manatrank"], "danach beim zweiten")
	var gast := _fighter(5)
	gast.set_meta(&"guest_peer", 7)
	state.party.append(gast)
	while b.items_frei() > 0:
		b.item_einstecken(&"heiltrank")
	_check(state.inventar_frei() == 0 and not state.trank_einstecken(&"manatrank") and gast.items.is_empty(),
		"alles voll: nichts geht hinein, der Gast-Held zählt nicht mit")
	state.free()


## Startausstattung liegt beim ersten Helden; die Bank und die Wiedergeburt
## lassen das Inventar unberührt.
func _test_startausstattung_und_bank() -> void:
	print("Startausstattung, Bank, Wiedergeburt:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.reset_to_new_game()
	_check(state.consumables.is_empty(), "neuer Spielstand: der Vorrat ist leer")
	state.recruit("Erste", &"krieger")
	var erste: Combatant = state.party[0]
	_check(erste.item_anzahl(&"heiltrank") == 3 and erste.item_anzahl(&"manatrank") == 1 and erste.items.size() == 4,
		"der erste Held trägt 3 Heiltränke und 1 Manatrank %s" % [erste.items])
	state.recruit("Zweiter", &"krieger")
	_check(state.party[1].items.is_empty() and state.consumables.is_empty(),
		"ein später rekrutierter Held startet leer")
	# Bank und zurück.
	var zweiter: Combatant = state.party[1]
	zweiter.item_einstecken(&"gegengift")
	_check(state.bench_hero(zweiter) and zweiter.items == [&"gegengift"], "auf der Bank: Inventar bleibt beim Helden")
	_check(state.activate_hero(zweiter) and zweiter.items == [&"gegengift"], "zurück in der Party: Inventar unverändert")
	# Wiedergeburt.
	erste.level = Combatant.REBIRTH_LEVEL
	erste.peak_level = erste.level
	var vorher: Array = erste.items.duplicate()
	_check(erste.rebirth() and erste.items == vorher, "Wiedergeburt lässt das Inventar unberührt")
	state.free()
