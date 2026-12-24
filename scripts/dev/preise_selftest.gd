extends SceneTree
## Headless-Selbsttest für die Preise im Dorf: Tränke, Werkstoffe, Umskillen
## und Händler-Aufträge wachsen mit der Stufe wie das Gold aus
## Kämpfen (Scaling.gold_preis). Auf Stufe 1 bleibt alles wie früher.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/preise_selftest.gd

var failures := 0


func _init() -> void:
	var waechter := FehlerWaechter.anmelden()
	_test_kurve()
	_test_traenke()
	_test_sonstiges()
	_test_auftraege()
	_test_fahrender_haendler()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Preis-Tests bestanden")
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


func _zustand(stufe: int) -> Node:
	var state: Node = load("res://autoload/game_state.gd").new()
	var party: Array[Combatant] = []
	for name in ["Aldric", "Mira"]:
		var held := HeroLibrary.create_hero(name, &"krieger")
		held.level = stufe
		party.append(held)
	state.party = party
	return state


func _test_kurve() -> void:
	print("Preiskurve:")
	for basis in [12, 25, 80, 150]:
		_check(Scaling.gold_preis(basis, 1) == basis, "Stufe 1 bleibt beim Grundpreis (%d)" % basis)
	_check(Scaling.gold_preis(25, 0) == 25 and Scaling.gold_preis(25, -5) == 25, "Stufe unter 1 zählt als 1")
	var davor := 0
	var steigt := true
	for stufe in range(1, 101):
		var preis := Scaling.gold_preis(25, stufe)
		if preis <= davor:
			steigt = false
		davor = preis
	_check(steigt, "der Preis steigt mit jeder Stufe")
	# Ein Heiltrank kostet auf jeder Stufe etwa gleich viele Kämpfe: Gold je Kampf
	# ist (8 + 4 × Stufe + 0..6) × Wachstum, im Schnitt +3.
	var verhaeltnis_1 := 25.0 / (8 + 4 + 3)
	for stufe: int in [10, 30, 60, 100]:
		var kampf: float = (8 + 4 * stufe + 3) * Scaling.factor(stufe)
		var verhaeltnis: float = Scaling.gold_preis(25, stufe) / kampf
		_check(absf(verhaeltnis - verhaeltnis_1) / verhaeltnis_1 < 0.15,
			"Stufe %d: Heiltrank kostet %.1f Kämpfe (Stufe 1: %.1f)" % [stufe, verhaeltnis, verhaeltnis_1])


func _test_traenke() -> void:
	print("Tränke:")
	var heil := ConsumableLibrary.get_def(&"heiltrank")
	var nicht_kaufbar := ConsumableLibrary.get_def(&"allheilmittel")
	var neu := _zustand(1)
	_check(neu.preisstufe() == 1 and neu.trank_preis(heil) == 25, "Stufe 1: Heiltrank 25 G wie früher")
	_check(neu.trank_preis(nicht_kaufbar) == 0, "Nicht Käufliches hat keinen Preis")
	neu.free()
	var leer: Node = load("res://autoload/game_state.gd").new()
	_check(leer.preisstufe() == 1 and leer.trank_preis(heil) == 25, "ohne Party: Stufe 1")
	leer.free()
	var weit := _zustand(40)
	var preis: int = weit.trank_preis(heil)
	_check(preis == Scaling.gold_preis(25, 40) and preis > 25 * 30, "Stufe 40: Heiltrank kostet %d G" % preis)
	_check(weit.trank_preis(ConsumableLibrary.get_def(&"grosser_heiltrank")) > preis, "großer Heiltrank teurer")
	weit.gold = preis - 1
	_check(not weit.buy(heil) and weit.consumable_count(&"heiltrank") == 0 and weit.gold == preis - 1,
		"einen Gold zu wenig: kein Kauf, nichts abgebucht")
	weit.gold = preis + 7
	_check(weit.buy(heil) and weit.consumable_count(&"heiltrank") == 1 and weit.gold == 7,
		"genug Gold: genau der Stufenpreis wird abgebucht")
	_check(not weit.buy(nicht_kaufbar), "Nicht Käufliches lässt sich nicht kaufen")
	weit.free()
	# Gemischte Gruppe: Schnitt zählt.
	var gemischt := _zustand(10)
	gemischt.party[1].level = 30
	_check(gemischt.preisstufe() == 20, "Preisstufe ist der Party-Schnitt")
	gemischt.free()


func _test_sonstiges() -> void:
	print("Werkstoffe, Umskillen:")
	for id in Haendler.MATERIAL_PREIS:
		_check(Haendler.material_preis(id, 1) == Haendler.MATERIAL_PREIS[id], "Stufe 1: %s wie früher" % id)
		_check(Haendler.material_preis(id, 30) == Scaling.gold_preis(Haendler.MATERIAL_PREIS[id], 30),
			"Stufe 30: %s folgt der Preiskurve" % id)
	_check(Haendler.material_preis(&"gibt_es_nicht", 30) == 0, "unbekannter Werkstoff hat keinen Preis")
	var neu := _zustand(1)
	_check(neu.umskill_kosten(0) == 100 and neu.umskill_kosten(10) == 300, "Stufe 1: Umskillen 100 + 20 je Punkt wie früher")
	neu.free()
	var weit := _zustand(40)
	var faktor := Scaling.factor(40)
	_check(weit.umskill_kosten(10) == roundi(300 * faktor), "Stufe 40: Umskillen wächst mit der Welt")
	weit.free()


func _test_auftraege() -> void:
	print("Händler-Aufträge:")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for stufe: int in [1, 30, 60]:
		var gesehen := 0
		var im_rahmen := true
		var niedrigster := 1 << 60
		for i in 300:
			var auftrag := MerchantOrders.make_order(stufe, rng)
			var belohnung: Dictionary = auftrag["reward"]
			if belohnung["kind"] != "gold":
				continue
			gesehen += 1
			var gold := int(belohnung["gold"])
			niedrigster = mini(niedrigster, gold)
			var faktor := Scaling.factor(stufe)
			var unten := roundi((40 + 12 * stufe) * 1.0 * faktor)
			var oben := roundi((60 + 12 * stufe) * 2.0 * faktor)
			if gold < unten or gold > oben:
				im_rahmen = false
		_check(gesehen > 20 and im_rahmen, "Stufe %d: Gold-Aufträge zahlen mit der Welt (%d gesehen, kleinster %d G)" % [stufe, gesehen, niedrigster])


## Waren des fahrenden Händlers: Sie kosten auf jeder Tiefe gleich viele normale
## Kämpfe, und kein Teil bringt beim Verkauf seinen Preis zurück.
func _test_fahrender_haendler() -> void:
	print("Fahrender Händler:")
	for stufe: int in [1, 4, 7, 14, 29, 63]:
		print("  Stufe %d: offen %d G, verdeckt %d G" % [stufe,
			LootGenerator.kampf_preis(DungeonEreignisse.OFFEN_KAEMPFE, stufe),
			LootGenerator.kampf_preis(DungeonEreignisse.VERDECKT_KAEMPFE, stufe)])
	var gewinn: Array[int] = []
	var daneben: Array[int] = []
	var probe := ItemLibrary.make_item(&"ring", 1)
	for stufe in range(DungeonEreignisse.HAENDLER_AB_STUFE, 251):
		var karte := TestContent.karte(stufe, stufe)
		karte.stufe_fest = true
		var waren := DungeonEreignisse.waren(karte, 0, 1, 1)
		var kampf := LootGenerator.kampf_gold(stufe)
		if absf(int(waren[0]["preis"]) / kampf - 3.0) > 0.01 or absf(int(waren[1]["preis"]) / kampf - 1.0) > 0.01:
			daneben.append(stufe)
		probe.item_level = stufe
		probe.rarity = Enums.Rarity.EPIC
		var episch := LootGenerator.sell_price(probe)
		probe.rarity = Enums.Rarity.LEGENDARY
		if episch >= int(waren[0]["preis"]) or LootGenerator.sell_price(probe) >= int(waren[1]["preis"]):
			gewinn.append(stufe)
	_check(daneben.is_empty(), "auf jeder Stufe 3 normale Kämpfe (offen) und 1 (verdeckt) %s" % [daneben])
	_check(gewinn.is_empty(), "selbst ein legendäres verdecktes Teil bringt im Verkauf weniger als seinen Preis %s" % [gewinn])
