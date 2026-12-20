extends SceneTree
## Headless-Selbsttest für die Standfestigkeit der Bosse („Brechen und entladen“):
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/stand_selftest.gd

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_leiste()
	_test_treffer()
	_test_schaden()
	_test_taumeln()
	_test_dot_und_vorschau()
	_test_welle_laesst_konzentration()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — Standfestigkeit der Bosse")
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


func _held() -> Combatant:
	var stats := StatBlock.new()
	stats.strength = 8
	stats.vitality = 30
	stats.agility = 5
	return Combatant.create("Held", stats, true)


func _gegner(boss: bool, stufe := 30) -> Combatant:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var g := EnemyFactory.build(EnemyLibrary.get_archetype(&"troll"), stufe, rng)
	g.is_boss = boss
	g.level = stufe
	g.boss_signature = &""
	g.eigenheit = &""
	g.max_hp = 100000
	g.hp = 100000
	return g


func _kampf(helden: Array[Combatant], gegner: Array[Combatant]) -> Battle:
	var b := Battle.new()
	b.crit_enabled = false
	b.rng.seed = 5
	b.start(helden, gegner)
	b._start_new_round()
	return b


func _test_leiste() -> void:
	print("Leiste:")
	var boss := _gegner(true)
	var diener := _gegner(false)
	var b := _kampf([_held()] as Array[Combatant], [boss, diener] as Array[Combatant])
	_check(boss.stand_max == Battle.STAND_PUNKTE and boss.stand == boss.stand_max, "der Boss hat eine volle Leiste")
	_check(diener.stand_max == 0 and b.stand_faktor(diener) == 1.0, "normale Gegner haben keine")


func _test_treffer() -> void:
	print("Treffer:")
	var held := _held()
	var boss := _gegner(true)
	var b := _kampf([held] as Array[Combatant], [boss] as Array[Combatant])
	var vorher := boss.stand
	b.basic_attack(held, boss)
	_check(boss.stand == vorher - held.weapon_hit_count(), "ein direkter Treffer nimmt 1")
	boss.is_undead = true
	b._treffer_element = Enums.Element.HOLY
	vorher = boss.stand
	b._stand_treffer(held, boss)
	b._treffer_element = -1
	_check(boss.stand == vorher - 2, "eine Element-Schwäche nimmt 2")
	vorher = boss.stand
	b._stand_treffer(boss, boss)
	_check(boss.stand == vorher, "nur Treffer der Helden zählen")


func _test_schaden() -> void:
	print("Schaden am stehenden Boss:")
	var klein := _gegner(true, Battle.STAND_AB)
	var gross := _gegner(true, Battle.STAND_VOLL)
	var mitte := _gegner(true, (Battle.STAND_AB + Battle.STAND_VOLL) / 2)
	var b := _kampf([_held()] as Array[Combatant], [klein, gross, mitte] as Array[Combatant])
	_check(is_equal_approx(b.stand_faktor(klein), 1.0), "bis Stufe %d voller Schaden" % Battle.STAND_AB)
	_check(is_equal_approx(b.stand_faktor(gross), Battle.STAND_SCHADEN), "ab Stufe %d gemindert" % Battle.STAND_VOLL)
	_check(b.stand_faktor(mitte) < 1.0 and b.stand_faktor(mitte) > Battle.STAND_SCHADEN, "dazwischen gleitend")


func _test_taumeln() -> void:
	print("Taumeln:")
	var held := _held()
	var boss := _gegner(true)
	var b := _kampf([held] as Array[Combatant], [boss] as Array[Combatant])
	boss.charge_active = true
	boss.stand = 1
	b.basic_attack(held, boss)
	_check(boss.stand == 0 and not boss.charge_active, "leere Leiste: die Aufladung ist sofort weg")
	_check(not b.taumelt(boss), "in dieser Runde taumelt er noch nicht")
	b._stand_treffer(held, boss)
	_check(boss.stand == 0 and boss.taumel_bis == b.round_number + 1, "weitere Treffer verschieben nichts")
	b._queue.clear()
	_check(b.taumelt_geplant(boss), "beim Befehlen der nächsten Runde taumelt er schon")
	_check(is_equal_approx(b.stand_faktor(boss, true), Battle.TAUMEL_SCHADEN), "die Vorschau weiß es")
	b._start_new_round()
	b._queue.clear()  # auch für den letzten Zug der Runde
	_check(b.taumelt(boss), "er taumelt die ganze Runde")
	_check(is_equal_approx(b.stand_faktor(boss), Battle.TAUMEL_SCHADEN), "er nimmt %.1f-fachen Schaden" % Battle.TAUMEL_SCHADEN)
	_check(b._process_turn_start(boss), "er setzt aus")
	_check(not b.taumelt_geplant(boss), "beim Befehlen der Runde danach steht er wieder")
	b._start_new_round()
	_check(not b.taumelt(boss) and boss.stand == boss.stand_max, "danach steht er mit voller Leiste")
	_check(not b._process_turn_start(boss), "und handelt wieder")


func _test_dot_und_vorschau() -> void:
	print("Gift und Schadensvorschau:")
	var held := _held()
	var boss := _gegner(true)
	var b := _kampf([held] as Array[Combatant], [boss] as Array[Combatant])
	boss.add_status(Enums.Status.POISON_DOT, 99, 100)
	var hp := boss.hp
	var stand := boss.stand
	b._process_turn_start(boss)
	_check(hp - boss.hp == roundi(100 * Battle.STAND_SCHADEN), "Gift am stehenden Boss ist gemindert")
	_check(boss.stand == stand, "Gift senkt die Leiste nicht")
	var stehend := b.preview_mitigated(held, boss, 1000.0, Enums.DamageAxis.PHYSICAL)
	boss.stand = 1
	b.basic_attack(held, boss)
	b._queue.clear()  # Befehlsphase der Taumel-Runde
	var taumelnd := b.preview_mitigated(held, boss, 1000.0, Enums.DamageAxis.PHYSICAL)
	var soll := Battle.TAUMEL_SCHADEN / Battle.STAND_SCHADEN
	_check(absf(float(taumelnd) / stehend - soll) < 0.05, "die Vorschau rechnet die Leiste mit (×%.2f)" % soll)


func _test_welle_laesst_konzentration() -> void:
	print("Bannwelle und Konzentration:")
	var held := _held()
	var boss := _gegner(true)
	var b := _kampf([held] as Array[Combatant], [boss] as Array[Combatant])
	b.concentrate(held)
	b.concentrate(held)
	held.stufen_status_setzen(Enums.Status.DEF_UP, 5, 30)
	held.stufen_status_setzen(Enums.Status.DEF_UP, 5, 30)
	held.add_status(Enums.Status.REGEN, 3, 5)
	var welle := false
	for i in 30:
		b._bannwelle_pause[boss] = 0
		if b._bannwelle(boss):
			welle = true
			break
	_check(welle, "Stärkungen rufen die Welle weiterhin")
	_check(held.has_status(Enums.Status.FOCUS) and not held.has_status(Enums.Status.DEF_UP),
		"die Welle nimmt Stärkungen, nicht die Konzentration")
