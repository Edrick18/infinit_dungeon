extends SceneTree
## Headless-Selbsttest für GameState-Run-Verwaltung, insbesondere den
## Fog-of-War-Fix (persistiert über Szenenwechsel, aber nicht über
## Ebenen-/Run-Wechsel hinweg):
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/gamestate_selftest.gd

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_explored_survives_scene_reload()
	_test_explored_resets_on_new_floor()
	_test_explored_resets_on_new_run()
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
	var card := DungeonCard.new()
	card.seed = 1
	card.tier = 1
	state.start_run(card)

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
	print("Fog of War ist pro Ebene getrennt:")
	var state: Node = load("res://autoload/game_state.gd").new()
	var card := DungeonCard.new()
	card.seed = 1
	card.tier = 5
	state.start_run(card)

	state.current_run["explored_by_floor"] = {}
	var explored_by_floor: Dictionary = state.current_run["explored_by_floor"]
	explored_by_floor[0] = {Vector2i(1, 1): true}

	# Treppe: floor hochzählen (wie in dungeon_scene.gd bei Treppen-Kontakt).
	state.current_run["floor"] = 1
	var new_floor_explored: Dictionary = explored_by_floor.get(1, {})
	_check(new_floor_explored.is_empty(), "neue Ebene startet mit leerem Fog")
	_check(explored_by_floor[0].size() == 1, "Fog der vorherigen Ebene bleibt unangetastet")
	state.free()


func _test_explored_resets_on_new_run() -> void:
	print("Fog of War resettet bei neuem Dungeon-Run:")
	var state: Node = load("res://autoload/game_state.gd").new()
	var card_a := DungeonCard.new()
	card_a.seed = 1
	card_a.tier = 1
	state.start_run(card_a)
	state.current_run["explored_by_floor"] = {0: {Vector2i(2, 2): true}}

	var card_b := DungeonCard.new()
	card_b.seed = 2
	card_b.tier = 1
	state.start_run(card_b)
	_check(not state.current_run.has("explored_by_floor"),
		"neuer Run baut current_run komplett neu auf — kein alter Fog übrig")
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


## Co-op-Gast tritt der Host-Karte bei: der eigene laufende Dungeon bleibt
## im Spielstand und ist nach dem Verlassen wieder da.
func _test_koop_eigener_run() -> void:
	print("Co-op: eigener Run bleibt beim Beitritt erhalten:")
	var state = load("res://autoload/game_state.gd").new()
	state.party = TestContent.make_party()
	var eigene_karte := CardFactory.make_starter_card()
	state.start_run(eigene_karte)
	state.current_run["floor"] = 4
	var host_run := {"card": CardFactory.make_starter_card(), "floor": 0, "defeated": [], "opened": [],
		"events_used": [], "player_pos": Vector2.ZERO, "boss_defeated": false, "explored_by_floor": {}}
	state.koop_lauf_beginnen(host_run)
	_check(state.coop_guest_run and state.current_run == host_run, "Gast spielt im Run des Hosts")
	var daten: Dictionary = state.to_save_dict()
	_check(daten.has("current_run") and int(daten["current_run"].get("floor", -1)) == 4,
		"gespeichert wird der EIGENE Run (Ebene 5), nicht der des Hosts")
	state.koop_lauf_beenden()
	_check(not state.coop_guest_run and int(state.current_run.get("floor", -1)) == 4
		and state.current_run.get("card") == eigene_karte, "nach dem Verlassen ist der eigene Run wieder da")
	state.koop_lauf_beginnen(host_run)
	state.clear_run()
	_check(int(state.current_run.get("floor", -1)) == 4, "auch clear_run im Gast-Run holt den eigenen zurück")
	var ohne = load("res://autoload/game_state.gd").new()
	ohne.koop_lauf_beginnen(host_run)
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
	state.start_run(CardFactory.make_starter_card())
	state.current_run["serie"] = 2
	_check(state.serie() == 2 and state.serie_gespeichert() == 2, "eigener Lauf: Serie 2")
	state.koop_lauf_beginnen({"card": CardFactory.make_starter_card(), "floor": 2, "boss_defeated": true})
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
