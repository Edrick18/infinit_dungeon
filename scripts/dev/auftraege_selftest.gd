extends SceneTree
## Headless-Selbsttest für die Händler-Aufträge (MerchantOrders, GameState):
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/auftraege_selftest.gd

## So viele Gruppen je normaler Ebene aus der echten Welt lesen (Gegner-IDs 0
## aufwärts: der Anfangsbestand und wenige Nachrücker).
const GRUPPEN_PROBE := 10

var failures := 0
var _welt := {}  ## Ebene » was dort wirklich steht (_ebene_lesen)


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_merchant_orders()
	_test_bestiarium_auftraege()
	_test_karten_belohnung_alter_staende()
	_test_ziele_erreichbar()
	_test_hinfaellige_ersetzen()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Auftrags-Tests bestanden")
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


func _test_merchant_orders() -> void:
	print("Händler-Aufträge:")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7

	# Generierung: alle drei Auftragstypen kommen vor, Texte sind vollständig.
	var types := {}
	var texts_ok := true
	var belohnungen := {}
	for i in 200:
		var order := MerchantOrders.make_order(5, rng)
		types[order["type"]] = true
		belohnungen[order["reward"]["kind"]] = true
		if MerchantOrders.describe(order) == "?" or MerchantOrders.reward_text(order) == "?":
			texts_ok = false
	_check(types.size() >= 6, "die Auftragsarten kommen vor (%d: %s)" % [types.size(), types.keys()])
	_check(texts_ok, "jeder Auftrag hat Beschreibung und Belohnungstext")
	_check(belohnungen.size() == 2 and belohnungen.has("gold") and belohnungen.has("materials"),
		"Belohnungen sind Gold oder Material %s" % [belohnungen.keys()])

	var state: Node = load("res://autoload/game_state.gd").new()
	state.ensure_orders()
	_check(state.merchant_orders.size() == MerchantOrders.ORDER_SLOTS,
		"ensure_orders füllt auf %d Slots" % MerchantOrders.ORDER_SLOTS)

	# Aufträge entstehen beim Start eines Laufs, nicht erst beim ersten
	# Händlerbesuch: sonst zählt der erste Lauf eines neuen Spielstands nicht.
	var gezaehlt := false
	for versuch in 40:  # Art der Aufträge ist Zufall: bis ein Jagdauftrag dabei ist
		var neuling: Node = load("res://autoload/game_state.gd").new()
		neuling.party = TestContent.make_party()
		var vorher_leer: bool = neuling.merchant_orders.is_empty()
		neuling.start_run()
		if versuch == 0:
			_check(vorher_leer and neuling.merchant_orders.size() == MerchantOrders.ORDER_SLOTS,
				"neuer Stand ohne Händlerbesuch: start_run legt %d Aufträge an" % MerchantOrders.ORDER_SLOTS)
		neuling.note_kills(3)
		for order in neuling.merchant_orders:
			gezaehlt = gezaehlt or (order["type"] == "hunt" and int(order["progress"]) == 3)
		neuling.free()
		if gezaehlt:
			break
	_check(gezaehlt, "erster Lauf ohne Händlerbesuch: Kills zählen auf den Jagdauftrag")
	# Vorhandene Aufträge samt Fortschritt bleiben; nur freie Slots füllen sich.
	var begonnen := {"type": "hunt", "count": 9, "progress": 2, "reward": {"kind": "gold", "gold": 50}}
	state.merchant_orders = [begonnen] as Array[Dictionary]
	state.start_run()
	_check(state.merchant_orders.size() == MerchantOrders.ORDER_SLOTS and state.merchant_orders[0] == begonnen
		and int(begonnen["progress"]) == 2, "start_run lässt begonnene Aufträge unberührt")
	state.clear_run()

	# Lieferauftrag: erst unerfüllt, mit Material erfüllbar, Abgabe zieht ein.
	var deliver := {"type": "deliver", "material": &"heilkraut", "count": 3,
		"reward": {"kind": "gold", "gold": 80}}
	state.merchant_orders = [deliver] as Array[Dictionary]
	_check(not MerchantOrders.is_complete(deliver, state), "Lieferauftrag: ohne Material unerfüllt")
	state.add_material(&"heilkraut", 3)
	_check(MerchantOrders.is_complete(deliver, state), "Lieferauftrag: mit Material erfüllt")
	var gold_before: int = state.gold
	_check(state.claim_order(deliver), "Abgeben klappt")
	_check(state.gold == gold_before + 80, "Gold-Belohnung wird gutgeschrieben")
	_check(state.material_count(&"heilkraut") == 0, "gelieferte Materialien werden eingezogen")
	_check(state.merchant_orders.size() == MerchantOrders.ORDER_SLOTS,
		"nach der Abgabe rückt ein neuer Auftrag nach")

	# Jagdauftrag: Kills zählen mit, dann abgeben.
	var hunt := {"type": "hunt", "count": 5, "progress": 0,
		"reward": {"kind": "materials", "materials": {&"eisenerz": 2}}}
	state.merchant_orders = [hunt] as Array[Dictionary]
	state.note_kills(3)
	_check(int(hunt["progress"]) == 3, "note_kills zählt Kills auf Jagdaufträge")
	_check(not MerchantOrders.is_complete(hunt, state), "3/5: noch nicht fertig")
	state.note_kills(4)
	_check(int(hunt["progress"]) == 5, "Fortschritt ist bei der Zielzahl gedeckelt")
	_check(state.claim_order(hunt), "Jagdauftrag abgeben")
	_check(state.material_count(&"eisenerz") == 2, "Material-Belohnung kommt an")

	# Abschlussauftrag: nur ein Boss im passenden Biom ab der Stufe erfüllt ihn.
	var clear := {"type": "clear", "biome": int(Enums.Biome.CAVE), "min_tier": 4,
		"count": 1, "progress": 0, "reward": {"kind": "gold", "gold": 90}}
	state.merchant_orders = [clear] as Array[Dictionary]
	state.note_boss_cleared(Enums.Biome.FOREST, 9)
	state.note_boss_cleared(Enums.Biome.CAVE, 3)
	_check(int(clear["progress"]) == 0, "falsches Biom / zu niedrige Stufe zählen nicht")
	state.note_boss_cleared(Enums.Biome.CAVE, 4)
	state.note_boss_cleared(Enums.Biome.CAVE, 5)
	_check(int(clear["progress"]) == 1, "passender Boss erfüllt den Abschlussauftrag, gedeckelt")
	gold_before = state.gold
	_check(state.claim_order(clear) and state.gold == gold_before + 90, "Abschlussauftrag abgeben")

	# Serialisierung: Rundweg erhält Beschreibung und Fortschritt.
	var order := MerchantOrders.make_order(8, rng)
	var restored := MerchantOrders.from_dict(MerchantOrders.to_dict(order))
	_check(MerchantOrders.describe(restored) == MerchantOrders.describe(order)
		and MerchantOrders.reward_text(restored) == MerchantOrders.reward_text(order),
		"Auftrag übersteht den Serialisierungs-Rundweg")
	state.free()


## Aufträge aus der Zeit der Karten: Eine versprochene Karte wird beim Laden zu
## Gold. Kennt das Spiel eine Belohnung nicht, bleibt der Auftrag samt Ware offen.
func _test_karten_belohnung_alter_staende() -> void:
	print("Aufträge mit Karten-Belohnung aus alten Ständen:")
	var alt := {"type": "clear", "count": 1, "progress": 1, "min_tier": 6, "biome": 2,
		"reward": {"kind": "card", "biome": 1}}
	var state: Node = load("res://autoload/game_state.gd").new()
	for level in [1, 12, 60]:
		var order := MerchantOrders.from_dict(alt, level)
		var gold: int = MerchantOrders.karte_in_gold(level)
		_check(order["type"] == "clear" and order["reward"] == {"kind": "gold", "gold": gold} and gold > 0
			and MerchantOrders.reward_text(order) == "%d Gold" % gold, "Party-Schnitt %d: %d Gold statt der Karte" % [level, gold])
		state.merchant_orders = [order] as Array[Dictionary]
		var vorher: int = state.gold
		_check(state.claim_order(order) and state.gold == vorher + gold, "abgeben zahlt es aus")
	_check(MerchantOrders.karte_in_gold(60) > MerchantOrders.karte_in_gold(12), "der Gegenwert wächst mit dem Party-Schnitt")

	# Über den ganzen Spielstand: Der Stand der Version 2 lädt mit Gold-Auftrag.
	var daten: Dictionary = JSON.parse_string(JSON.stringify(state.to_save_dict()))
	daten["version"] = 2
	daten["merchant_orders"] = [alt]
	var neu: Node = load("res://autoload/game_state.gd").new()
	neu.apply_save_dict(daten)
	_check(neu.merchant_orders.size() == 1 and neu.merchant_orders[0]["reward"]["kind"] == "gold"
		and MerchantOrders.is_complete(neu.merchant_orders[0], neu), "alter Spielstand: Auftrag und Fortschritt bleiben, Belohnung ist Gold")
	neu.free()

	var fremd := {"type": "deliver", "material": &"heilkraut", "count": 3, "reward": {"kind": "zukunft"}}
	state.merchant_orders = [fremd] as Array[Dictionary]
	state.add_material(&"heilkraut", 3)
	_check(not state.claim_order(fremd) and state.material_count(&"heilkraut") == 3 and fremd in state.merchant_orders,
		"unbekannte Belohnung: nichts eingezogen, der Auftrag bleibt")
	state.free()


func _gegner(archetype: StringName, name := "") -> Combatant:
	var c := Combatant.create(name if not name.is_empty() else String(archetype), StatBlock.new(), false)
	c.archetype_id = archetype
	c.hp = 0
	return c


func _test_bestiarium_auftraege() -> void:
	print("Händler-Aufträge mit Bestiarium-Bezug:")
	var state: Node = load("res://autoload/game_state.gd").new()
	state.tiefste_ebene = HauptDungeon.ebene_fuer_stufe(12)
	# Häufigkeit und Mengen (ob es die Ziele gibt, prüft _test_ziele_erreichbar).
	var arten := {}
	var mengen := {"hunt": {}, "hunt_type": {}}
	for i in 1000:
		var rng := RandomNumberGenerator.new()
		rng.seed = 3000 + i
		var order := MerchantOrders.make_order(12, rng, state)
		arten[order["type"]] = int(arten.get(order["type"], 0)) + 1
		if mengen.has(order["type"]):
			mengen[order["type"]][int(order["count"])] = true
	print("  Verteilung (1000 Aufträge, Party-Schnitt 12): %s" % arten)
	_check(arten.size() == 7, "alle 7 Auftragsarten kommen vor")
	for eintrag: Array in [["hunt", 6, 11], ["hunt_type", 3, 6]]:
		var werte: Array = (mengen[eintrag[0]] as Dictionary).keys()
		werte.sort()
		_check(werte == range(eintrag[1], eintrag[2] + 1),
			"%s: %d bis %d Gegner %s" % [eintrag[0], eintrag[1], eintrag[2], werte])
	var niedrig := {}
	for i in 300:
		var rng := RandomNumberGenerator.new()
		rng.seed = 9000 + i
		niedrig[MerchantOrders.make_order(1, rng)["type"]] = true
	_check(not niedrig.has("elite") and not niedrig.has("boss"), "Party-Schnitt 1: keine Elite- oder Boss-Aufträge")

	# Fortschritt: Grundtyp.
	var typ := {"type": "hunt_type", "archetype": &"wolf", "count": 3, "progress": 0,
		"reward": {"kind": "gold", "gold": 100}}
	state.merchant_orders = [typ] as Array[Dictionary]
	MerchantOrders.kampf_zaehlen(state.merchant_orders, [_gegner(&"wolf"), _gegner(&"bandit"), _gegner(&"wolf")], false, null)
	_check(int(typ["progress"]) == 2 and not MerchantOrders.is_complete(typ, state), "Grundtyp: nur Wölfe zählen (2/3)")
	MerchantOrders.kampf_zaehlen(state.merchant_orders, [_gegner(&"wolf"), _gegner(&"wolf")], false, null)
	_check(int(typ["progress"]) == 3 and MerchantOrders.is_complete(typ, state), "Grundtyp: gedeckelt und erfüllt")
	_check(MerchantOrders.describe(typ).contains("Wolf") and MerchantOrders.describe(typ).contains("3/3"),
		"Text: %s" % MerchantOrders.describe(typ))

	# Elite mit Merkmal: Name + Rang entscheiden.
	var gepanzert := EnemyLibrary.get_modifier(&"gepanzert").display_name
	var elite := {"type": "elite", "modifier": &"gepanzert", "count": 2, "progress": 0,
		"reward": {"kind": "gold", "gold": 100}}
	state.merchant_orders = [elite] as Array[Dictionary]
	var e1 := _gegner(&"wolf", "Wald-Wolf [%s]" % gepanzert)
	e1.set_meta(&"rang", "elite")
	var e2 := _gegner(&"bandit", "Champion: Bandit [Schnell, %s]" % gepanzert)
	e2.set_meta(&"rang", "champion")
	var e3 := _gegner(&"wolf", "Wald-Wolf [Schnell]")
	e3.set_meta(&"rang", "elite")
	var e4 := _gegner(&"wolf", "Gepanzerter Wolf")
	MerchantOrders.kampf_zaehlen(state.merchant_orders, [e1, e3, e4], false, null)
	_check(int(elite["progress"]) == 1, "Elite: nur Elite mit dem Merkmal zählt (1/2)")
	MerchantOrders.kampf_zaehlen(state.merchant_orders, [e2], false, null)
	_check(MerchantOrders.is_complete(elite, state), "Elite: auch Champions mit dem Merkmal zählen")
	# Echt erzeugter Elite-Gegner trägt das Merkmal im Namen.
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 1
	var echt := EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 10, rng2,
		[EnemyLibrary.get_modifier(&"gepanzert")] as Array[EnemyModifier])
	echt.set_meta(&"rang", "elite")
	_check(MerchantOrders.traegt_merkmal(echt, &"gepanzert") and not MerchantOrders.traegt_merkmal(echt, &"schnell"),
		"echter Elite-Gegner: Merkmal erkannt (%s)" % echt.display_name)

	# Eigenheit auslösen.
	var eig := {"type": "eigenheit", "eigenheit": &"rudel", "count": 2, "progress": 0,
		"reward": {"kind": "gold", "gold": 100}}
	state.merchant_orders = [eig] as Array[Dictionary]
	state.note_eigenheit(&"netz")
	state.note_eigenheit(&"rudel")
	_check(int(eig["progress"]) == 1, "Eigenheit: nur die verlangte zählt")
	state.note_eigenheit(&"rudel")
	state.note_eigenheit(&"rudel")
	_check(int(eig["progress"]) == 2 and MerchantOrders.is_complete(eig, state), "Eigenheit: erfüllt und gedeckelt")

	# Boss eines Bioms ab Stufe N.
	var boss_auftrag := {"type": "boss", "biome": int(Enums.Biome.CAVE), "archetype": &"golem", "min_tier": 10,
		"count": 1, "progress": 0, "reward": {"kind": "gold", "gold": 300}}
	state.merchant_orders = [boss_auftrag] as Array[Dictionary]
	var golem := _gegner(&"golem", "Boss: Höhlen-Golem")
	golem.ist_bossgegner = true
	var karte := DungeonCard.new()
	karte.biome = Enums.Biome.CAVE
	karte.tier = 9
	MerchantOrders.kampf_zaehlen(state.merchant_orders, [golem], true, karte)
	_check(int(boss_auftrag["progress"]) == 0, "Boss: zu niedrige Stufe zählt nicht")
	karte.tier = 12
	MerchantOrders.kampf_zaehlen(state.merchant_orders, [_gegner(&"golem")], false, karte)
	_check(int(boss_auftrag["progress"]) == 0, "Boss: normaler Golem zählt nicht")
	var troll := _gegner(&"troll")
	troll.ist_bossgegner = true
	MerchantOrders.kampf_zaehlen(state.merchant_orders, [troll], true, karte)
	_check(int(boss_auftrag["progress"]) == 0, "Boss: anderer Boss zählt nicht")
	MerchantOrders.kampf_zaehlen(state.merchant_orders, [golem], true, karte)
	_check(MerchantOrders.is_complete(boss_auftrag, state), "Boss: passender Boss ab Stufe 10 erfüllt")
	var gold_vorher: int = state.gold
	_check(state.claim_order(boss_auftrag) and state.gold == gold_vorher + 300, "Boss-Auftrag abgeben")
	# Seltene Portal-Karten legen Stufen obendrauf: Es zählt die Stufe der Ebene
	# (dieselbe wie für „clear“), nicht die der Karte.
	karte.tier = 11
	karte.portal_ebenen = 1
	karte.card_rarity = Enums.Rarity.EPIC
	var stufe := DungeonGenerator.gegner_stufe(karte, karte.portal_ebenen)
	var portal_auftrag := {"type": "boss", "biome": int(Enums.Biome.CAVE), "archetype": &"golem", "min_tier": stufe,
		"count": 1, "progress": 0, "reward": {"kind": "gold", "gold": 300}}
	MerchantOrders.kampf_zaehlen([portal_auftrag], [golem], true, karte, stufe - 1)
	_check(stufe > karte.tier and int(portal_auftrag["progress"]) == 0, "Portal-Boss: eine Stufe zu niedrig zählt nicht")
	MerchantOrders.kampf_zaehlen([portal_auftrag], [golem], true, karte, stufe)
	_check(int(portal_auftrag["progress"]) == 1,
		"Portal-Boss: Kartenstufe %d, Gegnerstufe %d erfüllt „Stufe %d+“" % [karte.tier, stufe, stufe])

	# Texte DE/EN und Speichern (neue Felder) + alte Spielstände.
	for order in [typ, elite, eig, boss_auftrag]:
		var zurueck := MerchantOrders.from_dict(JSON.parse_string(JSON.stringify(MerchantOrders.to_dict(order))))
		_check(MerchantOrders.describe(zurueck) == MerchantOrders.describe(order) and zurueck["type"] == order["type"],
			"Rundweg %s: %s" % [order["type"], MerchantOrders.describe(zurueck)])
	Loc.set_language("en")
	EnemyLibrary.reset_cache()
	var texte_en := [MerchantOrders.describe(typ), MerchantOrders.describe(elite), MerchantOrders.describe(eig),
		MerchantOrders.describe(boss_auftrag)]
	Loc.set_language("de")
	EnemyLibrary.reset_cache()
	_check(texte_en[0].begins_with("Defeat 3 enemies of the base type Wolf") and texte_en[1].contains("Armored")
		and texte_en[2].contains("Pack") and texte_en[3].contains("Golem") and texte_en[3].contains("biome Cave"),
		"Texte englisch: %s" % " | ".join(texte_en))
	var alt := {"type": "hunt", "count": 9, "progress": 4, "min_tier": 0, "biome": -1,
		"reward": {"kind": "gold", "gold": 77}}
	var alt_clear := {"type": "clear", "count": 1, "progress": 0, "min_tier": 6, "biome": 2,
		"reward": {"kind": "gold", "gold": 40}}
	var geladen := MerchantOrders.from_dict(alt)
	var geladen_clear := MerchantOrders.from_dict(alt_clear)
	_check(geladen["type"] == "hunt" and int(geladen["progress"]) == 4 and geladen_clear["type"] == "clear"
		and int(geladen_clear["min_tier"]) == 6, "alte gespeicherte Aufträge laden unverändert")
	var kaputt := MerchantOrders.from_dict({"type": "hunt_type", "count": 4, "progress": 1,
		"reward": {"kind": "gold", "gold": 10}})
	_check(kaputt["type"] == "hunt" and MerchantOrders.describe(kaputt) != "?", "Auftrag ohne Ziel wird zum Jagd-Auftrag")
	var unbekannt := MerchantOrders.from_dict({"type": "zukunft", "count": 2, "reward": {"kind": "gold", "gold": 10}})
	_check(unbekannt["type"] == "hunt", "unbekannte Auftragsart lädt als Jagd-Auftrag")
	state.free()


# --- Ziele am echten Haupt-Dungeon ---------------------------------------------------

## Was auf einer Haupt-Ebene wirklich kämpft, aus denselben Aufrufen wie im
## Spiel (DungeonScene._start_battle): der Boss oder die Gegner der Gruppen.
func _ebene_lesen(ebene: int) -> Dictionary:
	if _welt.has(ebene):
		return _welt[ebene]
	var karte := HauptDungeon.karte_fuer(ebene)
	var ist_boss := DungeonGenerator.ist_boss_ebene(karte, ebene)
	var gelesen := {"biom": int(karte.biome), "stufe": DungeonGenerator.gegner_stufe(karte, ebene),
		"ist_boss": ist_boss, "boss": &"", "typen": {}, "merkmale": {}, "eigenheiten": {}}
	var ids: Array = range(GRUPPEN_PROBE)
	if ist_boss:
		ids = [-1]
	elif DungeonGenerator.ebenen_art(karte, ebene) == DungeonGenerator.EbenenArt.ARENA:
		ids = []
		for welle in EbenenArten.WELLEN:
			for nr in EbenenArten.WELLEN_GRUPPEN[welle]:
				ids.append(welle * EbenenArten.WELLEN_ID_SCHRITT + nr)
	for id: int in ids:
		var rng := RandomNumberGenerator.new()
		rng.seed = EnemyFactory.encounter_seed(karte, ebene, id)
		for gegner in EnemyFactory.make_encounter(karte, rng, ist_boss, ebene):
			if ist_boss:
				if gegner.ist_bossgegner:
					gelesen["boss"] = gegner.archetype_id
				continue
			gelesen["typen"][gegner.archetype_id] = true
			gelesen["eigenheiten"][gegner.eigenheit] = true
			for merkmal in gegner.merkmale:
				if MerchantOrders.traegt_merkmal(gegner, merkmal):
					gelesen["merkmale"][merkmal] = true
	_welt[ebene] = gelesen
	return gelesen


## Letzte Ebene, die ein Auftrag verlangen darf: der Abschnitt des passenden
## Einstiegs und drei weitere, bis Party-Schnitt 5 höchstens Ebene 6.
func _grenze(schnitt: int, tiefste: int) -> int:
	var grenze := mini(HauptDungeon.ebene_fuer_stufe(schnitt), tiefste) + 4 * DungeonGenerator.BOSS_ALLE - 1
	return mini(grenze, 5) if schnitt <= 5 else grenze


## Lässt sich der Auftrag bis zur Ebene `bis` erfüllen? Eigene Rechnung aus der
## gelesenen Welt, ohne MerchantOrders.erfuellbar.
func _kommt_vor(order: Dictionary, schnitt: int, bis: int) -> bool:
	var art: String = order["type"]
	if art in ["deliver", "hunt"]:
		return true
	var boss_ziel := art in ["clear", "boss"]
	for ebene in range(bis, -1, -1):
		# Dunkle Ebenen liegen eine Stufe höher.
		if HauptDungeon.stufe(ebene) + 1 < (int(order["min_tier"]) if boss_ziel else schnitt - DungeonGenerator.UEBERLEGEN_AB):
			return false
		if DungeonGenerator.ist_boss_ebene(null, ebene) != boss_ziel:
			continue
		var da := _ebene_lesen(ebene)
		if boss_ziel:
			if da["biom"] == int(order["biome"]) and da["stufe"] >= int(order["min_tier"]) \
					and (art == "clear" or da["boss"] == order["archetype"]):
				return true
		elif schnitt - int(da["stufe"]) < DungeonGenerator.UEBERLEGEN_AB:  # sonst Sofortsieg ohne Zählung
			if (art == "hunt_type" and da["typen"].has(order["archetype"])) \
					or (art == "elite" and da["merkmale"].has(order["modifier"])) \
					or (art == "eigenheit" and da["eigenheiten"].has(order["eigenheit"])):
				return true
	return false


## Jeder gewürfelte Auftrag ist auf den Ebenen erfüllbar, die der Spieler von
## seinem Stand aus erreicht, für viele Party-Schnitte und Einstiege.
func _test_ziele_erreichbar() -> void:
	print("Aufträge am Haupt-Dungeon:")
	var state: Node = load("res://autoload/game_state.gd").new()
	# Alle Eigenheiten bekannt, auch die des Mimics (sie löst nie aus).
	for archetype in EnemyLibrary.all_archetypes():
		state.eigenheit_wissen.append(String(archetype.id))
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var geprueft := 0
	var schlecht: Array[String] = []
	var uneinig: Array[String] = []
	var arten := {}
	for schnitt: int in [1, 2, 3, 4, 5, 6, 8, 10, 12, 16, 20, 25, 30, 40, 50, 64, 80, 100, 125, 150, 200]:
		var passend := HauptDungeon.ebene_fuer_stufe(schnitt)
		# Ganz am Anfang, auf halbem Weg, passend zur Stufe und weit voraus.
		var staende := {0: true, HauptDungeon.abschnitt(passend) / 2 * 3: true, passend: true, passend + 60: true}
		for tiefste: int in staende:
			state.tiefste_ebene = tiefste
			var bis := _grenze(schnitt, tiefste)
			for i in 120:
				var order := MerchantOrders.make_order(schnitt, rng, state)
				geprueft += 1
				arten[order["type"]] = int(arten.get(order["type"], 0)) + 1
				var wo := "Schnitt %d, Einstieg %d: %s" % [schnitt, tiefste + 1, MerchantOrders.describe(order)]
				if not _kommt_vor(order, schnitt, bis):
					schlecht.append(wo)
				if MerchantOrders.ist_hinfaellig(order, schnitt, state):
					uneinig.append(wo)
	_check(schlecht.is_empty() and geprueft > 8000,
		"%d Aufträge, davon %d auf den erreichbaren Ebenen unerfüllbar %s" % [geprueft, schlecht.size(), schlecht.slice(0, 5)])
	_check(uneinig.is_empty(), "kein frischer Auftrag gilt als hinfällig %s" % [uneinig.slice(0, 5)])
	_check(arten.size() == 7, "alle 7 Arten geprüft %s" % arten)
	state.free()


## Vorhandene Aufträge: Unerfüllbare ohne Fortschritt weichen beim Auffüllen,
## alles andere bleibt.
func _test_hinfaellige_ersetzen() -> void:
	print("Hinfällige Aufträge:")
	var schnitt := 10
	var state: Node = load("res://autoload/game_state.gd").new()
	_party_auf_stufe(state, schnitt)
	state.tiefste_ebene = HauptDungeon.ebene_fuer_stufe(schnitt)
	var bis := _grenze(schnitt, state.tiefste_ebene)
	# Ein Merkmal, das bis zur Grenze keine Ebene führt, und eines, das dort steht.
	var gefuehrt: Array[StringName] = []
	for ebene in bis + 1:
		gefuehrt.append_array(HauptDungeon.karte_fuer(ebene).modifier_ids)
	var fern := &""
	var nah := &""
	for modifier in EnemyLibrary.all_modifiers():
		if modifier.id not in gefuehrt:
			fern = modifier.id
		elif _kommt_vor(_auftrag("elite", {"modifier": modifier.id}), schnitt, bis):
			nah = modifier.id
	_check(fern != &"" and nah != &"", "Schnitt %d: „%s“ kommt bis Ebene %d vor, „%s“ nicht" % [schnitt, nah, bis + 1, fern])
	var hoelle := int(Enums.Biome.INFERNAL)
	for fall: Array in [
		["Elite-Merkmal fern", _auftrag("elite", {"modifier": fern, "count": 3}), false],
		["Elite-Merkmal fern, 1/3 begonnen", _auftrag("elite", {"modifier": fern, "count": 3, "progress": 1}), true],
		["Elite-Merkmal nah", _auftrag("elite", {"modifier": nah}), true],
		["Boss-Biom fern", _auftrag("clear", {"biome": hoelle, "min_tier": 20}), false],
		["Boss-Biom fern, erfüllt", _auftrag("clear", {"biome": hoelle, "min_tier": 20, "progress": 1}), true],
		["Boss-Biom nah, Stufe zu hoch", _auftrag("clear", {"biome": int(Enums.Biome.FOREST), "min_tier": 90}), false],
		["Boss nicht in diesem Biom", _auftrag("boss", {"biome": hoelle, "min_tier": 1, "archetype": &"baer"}), false],
		["Grundtyp fern", _auftrag("hunt_type", {"archetype": &"peiniger"}), false],
		["Eigenheit des Mimics", _auftrag("eigenheit", {"eigenheit": &"zuschnappen"}), false],
		["unbekanntes Merkmal", _auftrag("elite", {"modifier": &"gibtsnicht"}), false],
		["Jagd", _auftrag("hunt", {"count": 9}), true],
		["Lieferung", _auftrag("deliver", {"material": &"heilkraut", "count": 3}), true],
	]:
		var alt: Dictionary = fall[1]
		var nachbar := _auftrag("hunt", {"count": 7, "progress": 2})
		state.merchant_orders = [alt, nachbar] as Array[Dictionary]
		state.ensure_orders()
		var neu: Dictionary = state.merchant_orders[0]
		var bleibt := is_same(neu, alt)
		_check(bleibt == fall[2] and (bleibt or _kommt_vor(neu, schnitt, bis)) and is_same(state.merchant_orders[1], nachbar)
			and state.merchant_orders.size() == MerchantOrders.ORDER_SLOTS,
			"%s: %s" % [fall[0], "bleibt" if bleibt else "weicht für „%s“" % MerchantOrders.describe(neu)])

	# Derselbe Auftrag bleibt, sobald die Party in die Nähe seiner Ebenen kommt.
	var ebene := bis + 1
	while ebene < 3000 and not _ebene_lesen(ebene)["merkmale"].has(fern):
		ebene += 1
	var spaeter := _auftrag("elite", {"modifier": fern, "count": 3})
	state.tiefste_ebene = ebene - ebene % DungeonGenerator.BOSS_ALLE
	_party_auf_stufe(state, HauptDungeon.stufe(ebene))
	state.merchant_orders = [spaeter] as Array[Dictionary]
	state.ensure_orders()
	_check(is_same(state.merchant_orders[0], spaeter), "ab Ebene %d bleibt der Auftrag „%s“" % [ebene + 1, fern])
	# Zu flach geht auch: Dort siegt die Party sofort, und nichts zählt.
	var zu_leicht := _auftrag("hunt_type", {"archetype": &"wolf"})
	_party_auf_stufe(state, 200)
	state.tiefste_ebene = 0
	state.merchant_orders = [zu_leicht] as Array[Dictionary]
	state.ensure_orders()
	_check(not is_same(state.merchant_orders[0], zu_leicht), "Grundtyp nur auf weit unterlegenen Ebenen: weicht")

	# Umgewandelter alter Stand: laden, dann auffüllen (Händler oder Laufstart).
	_party_auf_stufe(state, schnitt)
	var daten: Dictionary = JSON.parse_string(JSON.stringify(state.to_save_dict()))
	daten["version"] = 2
	daten["merchant_orders"] = []
	for fortschritt in [0, 1]:
		daten["merchant_orders"].append({"type": "clear", "count": 1, "progress": fortschritt, "min_tier": 60, "biome": 2,
			"reward": {"kind": "card", "biome": 1}})
	var geladen: Node = load("res://autoload/game_state.gd").new()
	geladen.apply_save_dict(daten)
	_check(geladen.merchant_orders.size() == 2 and int(geladen.merchant_orders[0]["min_tier"]) == 60, "alter Stand lädt beide Aufträge")
	geladen.start_run()
	var grenze := _grenze(geladen.average_party_level(), geladen.tiefste_ebene)
	_check(geladen.merchant_orders.size() == MerchantOrders.ORDER_SLOTS
		and geladen.merchant_orders.all(func(o: Dictionary) -> bool:
			return MerchantOrders.is_complete(o, geladen) or _kommt_vor(o, geladen.average_party_level(), grenze))
		and int(geladen.merchant_orders[1].get("min_tier", 0)) == 60 and MerchantOrders.is_complete(geladen.merchant_orders[1], geladen),
		"beim Laufstart weicht der unerfüllbare, der erfüllte bleibt")
	geladen.free()
	state.free()


func _auftrag(art: String, felder: Dictionary) -> Dictionary:
	var order := {"type": art, "count": 1, "progress": 0, "reward": {"kind": "gold", "gold": 10}}
	order.merge(felder, true)
	return order


func _party_auf_stufe(state: Node, stufe: int) -> void:
	state.party = TestContent.make_party()
	for held: Combatant in state.party:
		held.level = stufe
		held.peak_level = stufe
