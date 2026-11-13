extends "res://scripts/dev/balance_sim.gd"
## Balance-Wächter: rechnet eine verkürzte Boss-Tabelle und prüft, dass die
## Kennzahlen in ihren ZIELKORRIDOREN bleiben. Schlägt Alarm, wenn eine
## Änderung (Rüstung, Kosten, Skalierung …) die Balance unbemerkt kippt —
## am 2026-10-15/16 ist das dreimal passiert, bevor die Boss-Tabelle lief.
## Dazu der Verschleiß über einen ganzen Abschnitt (_test_verschleiss).
## Deterministisch (feste Seeds), läuft rund 75 Sekunden (davon rund 35 für
## den Verschleiß):
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/balance_selftest.gd
## Korridore bewusst großzügig (24 Kämpfe je Zelle) — sie fangen Kipper, keine
## Feinjustage. Wer die Balance ABSICHTLICH verschiebt, passt sie hier an.

const KAEMPFE := 24

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_bosse()
	_test_boss_typen()
	_test_one_shots()
	_test_ruestung()
	_test_grind()
	_test_verschleiss()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — Balance im Zielkorridor")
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


## Sieg-Anteil und Ø Runden aus KAEMPFE Kämpfen (Party-Level, Kartenstufe).
func _messen(level: int, stufe: int, boss: bool) -> Dictionary:
	var siege := 0
	var runden := 0
	for i in KAEMPFE:
		var rng := RandomNumberGenerator.new()
		rng.seed = 900000 + i * 613 + stufe * 17 + (1 if boss else 0)
		var card := CardFactory.make_card(stufe, rng)
		# Je Kampf eine andere Ausrüstung (seit den Skill-Affixen schwankt ein
		# einzelner Gear-Satz je Stufe zu stark für einen Korridor).
		_gear_salz = i
		var party := _make_party(level, level)
		var foes := EnemyFactory.make_encounter(card, rng, boss, _alte_boss_ebene(card) if boss else 0)
		var ergebnis := _run_battle(party, foes, rng.randi())
		runden += int(ergebnis["rounds"])
		if ergebnis["won"]:
			siege += 1
	_gear_salz = 0
	return {"sieg": 100.0 * siege / KAEMPFE, "runden": float(runden) / KAEMPFE}


func _im_korridor(wert: float, von: float, bis: float, label: String) -> void:
	_check(wert >= von and wert <= bis, "%s: %.1f (Ziel %.1f-%.1f)" % [label, wert, von, bis])


func _test_bosse() -> void:
	print("Bosse (gleiches Level = Kartenstufe):")
	# Design (2026-10-16): auf gleichem Level FAIR (keine One-Shots), schwer wird
	# es mit Rückstand — und den bringt der Grind ab Stufe 50 von selbst.
	## 2026-11-11, Entscheidung Lutz: Feuer teilt sich 70 % Direkttreffer / 30 %
	## Brand, Gift 30 % / 70 %. Beide Elemente sind damit schwächer, die Bosse
	## bewusst härter. Gemessen: Stufe 50 = 66,7 %, Stufe 100 = 62,5 %,
	## Stufe 150 = 50,0 %. Untergrenzen (vorher 70/70/50) mit drei Kämpfen Luft.
	## 2026-11-13: Die Kombo-Skills aufgestiegener Bosse hingen an der Reihenfolge,
	## in der Kennungen im Programm entstanden (EnemyFactory.aufstieg_kombos,
	## jetzt nach Text sortiert). Die Korrektur gibt diesen Bossen einmalig
	## andere Zusatz-Skills. In den 24 Kämpfen hier: Stufe 50 79,2 → 75,0 %,
	## Stufe 100 54,2 → 66,7 %, Stufe 150 50,0 → 25,0 %. Über 240 Kämpfe liegt
	## Stufe 150 bei 42,1 % (mit der alten Sortierung 45,8 %): Der Boss ist kaum
	## schwerer geworden, die 24 Kämpfe fallen nur ungünstiger. Untergrenze
	## Stufe 150 deshalb 35 → 12 (wieder drei Kämpfe Luft).
	# [Stufe, Sieg von, Sieg bis]
	for zeile in [[10, 60, 100], [30, 65, 100], [50, 55, 100], [100, 50, 100], [150, 12, 100]]:
		var m := _messen(zeile[0], zeile[0], true)
		_im_korridor(m["sieg"], zeile[1], zeile[2], "Stufe %d Boss Sieg-%%" % zeile[0])
		if zeile[0] <= 100:
			# Stufe 30 liegt bei ~15-18 (Schleimgott hält lange) — Kandidat zum Nachschärfen.
			_im_korridor(m["runden"], 6, 20, "Stufe %d Boss Ø Runden (Ziel ~10)" % zeile[0])
	print("Rückstand tut weh (Party unter der Kartenstufe):")
	## 2026-11-11, Entscheidung Lutz (Feuer 70/30, Gift 30/70, Bosse bewusst
	## härter): Rückstand kostet jetzt deutlich mehr. Gemessen: Level 45 = 12,5 %,
	## Level 95 = 25,0 %, Level 90 = 12,5 %. Untergrenzen vorher 30/25/10; die
	## neuen lassen zwei bis drei Kämpfe Luft, ein Rückstand bleibt aber gewinnbar.
	_im_korridor(_messen(45, 50, true)["sieg"], 4, 80, "Stufe 50 Boss mit Level 45 Sieg-%")
	# Seit dem Boss-Aufstieg (2026-11-02, zwei Stärken ab Stufe 100) kostet der
	# Rückstand von 5 Level spürbar mehr (davor Korridor 40-85).
	_im_korridor(_messen(95, 100, true)["sieg"], 12, 85, "Stufe 100 Boss mit Level 95 Sieg-%")
	_im_korridor(_messen(90, 100, true)["sieg"], 4, 60, "Stufe 100 Boss mit Level 90 Sieg-%")
	print("Farmen hilft (10 Level Vorsprung):")
	_im_korridor(_messen(110, 100, true)["sieg"], 75, 100, "Stufe 100 Boss mit Level 110 Sieg-%")
	print("Normale Gegner bleiben Alltag:")
	for stufe in [10, 50, 100]:
		_im_korridor(_messen(stufe, stufe, false)["sieg"], 92, 100, "Stufe %d normal Sieg-%%" % stufe)


## Kein Boss-Typ darf aus der Reihe tanzen (2026-10-16: Schleimgott 25 Runden,
## Dämonenkönig 0 % — erst die Aufschlüsselung je Typ zeigte es).
##
## 2026-11-12: Die Prüfung rechnete 72 Kämpfe mit EINEM gewürfelten
## Ausrüstungssatz der Party. Damit hing das Ergebnis am Zufall dieses einen
## Wurfs: Sechs neue Affixe (Wasser/Erde) verschoben die Würfelfolge, der neue
## Satz war schwächer, und alle Typen fielen gemeinsam (Dämonenkönig 57 → 29 %,
## alle Bosse 79 → 69 %), obwohl sich an den Kämpfen nichts geändert hatte.
## Der alte Satz war überdurchschnittlich gut, die alte Messung also zu gut.
## Jetzt würfelt jeder Kampf seinen eigenen Satz (wie _messen), und es sind
## 360 Kämpfe statt 72 (rund 16 bis 38 je Typ statt 2 bis 10). Feste Seeds:
## der Test bleibt reproduzierbar.
##
## Untergrenze JE TYP statt einer gemeinsamen: Die Typen liegen zwischen rund
## 38 % (Dämonenkönig, von Lutz so gewollt) und 96 % (Schleimgott). Eine
## gemeinsame Grenze müsste unter dem Dämonenkönig liegen und bemerkte dann
## nicht, wenn Schleimgott oder Golem von 95 auf 50 % fielen. Jede Grenze
## liegt etwa anderthalb bis zwei Standardabweichungen (bei der Zahl der
## Kämpfe dieses Typs) unter dem Mittel aus 2160 Kämpfen, abgerundet: eine
## verschobene Würfelfolge reißt sie nicht, ein echter Einbruch schon. Seltene
## Typen (13 bis 21 Kämpfe) streuen stärker und haben darum mehr Abstand.
## Dämonenkönig: Lutz will ihn so hart, wie er ist (rund 38 %), Grenze 28.
## Typ » [Sieg-% mindestens, Mittel aus 2160 Kämpfen am 2026-11-12]. Die
## Schlüssel sind bewusst Strings, keine StringNames (&"…"): Mit StringNames
## der Gegner-IDs in dieser Tabelle fielen die Kämpfe der ganzen Sim anders
## aus (Stufe 100 Boss 54,2 → 58,3 %), mit Strings nicht.
const BOSS_TYP_GRENZEN := {
	"schleimgott": [85, 96], "golem": [85, 95], "baer": [85, 95],
	"kultist": [65, 81], "aschekoloss": [55, 71], "verfluchtbock": [50, 71],
	"kristallkoenigin": [45, 70], "nekromant": [40, 66], "schattenbestie": [40, 55],
	"troll": [30, 56], "todesmeister": [20, 55], "hexenmeisterin": [20, 44],
	"demonenkonig": [28, 38],
}
## Typen ohne eigenen Eintrag (ein neuer Boss): die niedrigste Grenze.
const BOSS_TYP_GRENZE_SONST := 20.0
const BOSS_TYP_KAEMPFE := 360


func _test_boss_typen() -> void:
	print("Boss-Typen auf Stufe 60 (%d Kämpfe, je Kampf eigene Ausrüstung; Untergrenze je Typ, höchstens 20 Runden):"
		% BOSS_TYP_KAEMPFE)
	var je_typ := {}
	for i in BOSS_TYP_KAEMPFE:
		var rng := RandomNumberGenerator.new()
		rng.seed = 900000 + i * 613 + 60 * 17 + 1
		var card := CardFactory.make_card(60, rng)
		_gear_salz = i
		var party := _make_party(60, 60)
		var foes := EnemyFactory.make_encounter(card, rng, true, _alte_boss_ebene(card))
		var typ := String(foes[0].archetype_id)
		var ergebnis := _run_battle(party, foes, rng.randi())
		var info: Dictionary = je_typ.get(typ, {"n": 0, "sieg": 0, "runden": 0})
		info["n"] += 1
		info["runden"] += int(ergebnis["rounds"])
		if ergebnis["won"]:
			info["sieg"] += 1
		je_typ[typ] = info
	_gear_salz = 0
	for typ in je_typ:
		var info: Dictionary = je_typ[typ]
		if info["n"] < 4:
			continue
		var sieg: float = 100.0 * info["sieg"] / info["n"]
		var runden: float = float(info["runden"]) / info["n"]
		var grenze := float((BOSS_TYP_GRENZEN.get(typ, [BOSS_TYP_GRENZE_SONST]) as Array)[0])
		_check(sieg >= grenze and runden <= 20.0, "%s: %.0f %% Sieg (mindestens %.0f), %.1f Runden (%d Kämpfe)"
			% [typ, sieg, grenze, runden, info["n"]])


## One-Shots auf gleichem Level: sie sollen VORKOMMEN (Lutz: Magier und Heiler
## sollen auch mal mit einem Schlag fallen, Wiederbeleben gehört dazu), aber
## kein Dauerzustand sein (×2,6 ohne Schutzwall-Pause: jeder 5. Treffer).
func _test_one_shots() -> void:
	print("One-Shots auf gleichem Level (Anteil der Treffer auf Nicht-Tanks, Ziel 1-20 %):")
	var schutz_voll := 0
	var schutz_tod := 0
	for level in [50, 100]:
		var treffer := 0
		var one_shots := 0
		for i in 24:
			var rng := RandomNumberGenerator.new()
			rng.seed = 900000 + i * 613 + level * 17 + 1
			var card := CardFactory.make_card(level, rng)
			var party := _make_party(level, level)
			var foes := EnemyFactory.make_encounter(card, rng, true, _alte_boss_ebene(card))
			var battle := Battle.new()
			battle.rng.seed = rng.randi()
			battle.start(party, foes)
			var abgefangen := [0]
			battle.log_line.connect(func(t: String) -> void:
				if "schützend" in t:
					abgefangen[0] += 1)
			var zuege := 0
			while not battle.is_over and zuege < MAX_TURNS:
				_runde_planen(battle, party)
				var actor := battle.next_turn()
				if actor == null:
					break
				if actor.is_player and not actor.is_summon:
					if _boss_is_charging(battle):
						_gegen_aufladung(battle, actor)
					else:
						_spieler_zug(battle, actor)
				else:
					var vorher := {}
					for held in party:
						vorher[held] = held.hp
					abgefangen[0] = 0
					battle.ai_take_turn(actor)
					# Tank fängt eine Fläche für mehrere ab — aus voller HP?
					var tank: Combatant = party[0]
					if abgefangen[0] >= 2 and float(vorher[tank]) / tank.max_hp >= 0.9:
						schutz_voll += 1
						if not tank.is_alive():
							schutz_tod += 1
					for held in party.slice(1):  # ohne Tank
						if int(vorher[held]) > held.hp:
							treffer += 1
							if float(vorher[held]) / held.max_hp >= 0.9 and not held.is_alive():
								one_shots += 1
				zuege += 1
		_im_korridor(100.0 * one_shots / maxi(1, treffer), 1, 20,
			"Stufe %d: %d One-Shots in %d Treffern (%%)" % [level, one_shots, treffer])
	# Lutz: wer sich mit dem Schutzwall vor alle stellt, kann daran sterben —
	# auch aus voller HP, aber nicht fast immer (sonst wäre Schutzwall Selbstmord).
	_im_korridor(100.0 * schutz_tod / maxi(1, schutz_voll), 5, 85,
		"Schutzwall-Tank stirbt an abgefangener Fläche aus voller HP: %d von %d (%%)" % [schutz_tod, schutz_voll])


func _test_ruestung() -> void:
	print("Rüstung mindert prozentual — auf beiden Seiten spürbar:")
	for level in [10, 50, 100]:
		var party := _make_party(level, level)
		var tank: Combatant = party[0]
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var troll := EnemyFactory.build(EnemyLibrary.get_archetype(&"troll"), level, rng, [], Enums.Biome.FOREST)
		var tank_m := 100.0 * Combatant.minderung(tank.armor_against(Enums.PhysicalSubtype.SLASH), level)
		var boss_m := 100.0 * Combatant.minderung(troll.armor_against(Enums.PhysicalSubtype.SLASH), level)
		_im_korridor(tank_m, 35, 65, "Lv %d Tank (schwer) mindert %%" % level)
		_im_korridor(boss_m, 8, 30, "Lv %d Troll mindert %%" % level)


## Levels pro Lauf auf eigener Stufe (4er-Party, jede 2. Gruppe) im Modell
## VOR den endlosen Ebenen: 1 bis 5 Ebenen je nach Kartenstufe, jede eine
## Gegnerstufe tiefer, ohne Boss; XP je Gegner und Gruppengröße sind hier von
## Hand nachgerechnet. Für dieses Modell hat Lutz die Zielkorridore gesetzt,
## deshalb bleibt die Rechnung, bis es Ziele für das Endlosmodell gibt. Sie
## prüft weiter die XP-Kurve (xp_bedarf, Level- und Beutefaktor). Was das
## Spiel heute je Abschnitt wirklich gibt, misst _level_pro_abschnitt.
func _level_pro_lauf(stufe: int) -> float:
	var ebenen := clampi(1 + (stufe - 1) / 4, 1, 5)
	var gruppen := DungeonGenerator.gegner_gruppen(stufe)
	var groesse := (1.0 + (2 if stufe <= 2 else 3)) / 2.0 + mini(2, stufe / 8) / 2.0
	var level := stufe
	var xp := 0.0
	for ebene in ebenen:
		var gegner_level := stufe + ebene
		var pro_gegner := (8 + gegner_level * 4 + gegner_level * gegner_level / 20.0) \
			* LootGenerator.xp_level_faktor(level, gegner_level) * DungeonGenerator.beute_faktor(gegner_level)
		xp += gruppen * 0.5 * groesse * pro_gegner / 4.0
	var gewonnen := 0.0
	while xp >= Combatant.xp_bedarf(level):
		xp -= Combatant.xp_bedarf(level)
		level += 1
		gewonnen += 1.0
	return gewonnen + xp / Combatant.xp_bedarf(level)


## Level je Abschnitt auf eigener Stufe im Endlosmodell (4er-Party, jede 2.
## Gruppe der beiden normalen Ebenen, dann der Boss). XP, Gruppen und Aufstieg
## kommen aus dem Spielcode (EnemyFactory.make_encounter mit dem Seed des
## Spiels, LootGenerator.xp_fuer_helden, Combatant.gain_xp): Ändert sich dort
## die XP-Formel, ändert sich diese Zahl. Gemittelt über GRIND_KARTEN
## gewöhnliche Karten ohne Affixe.
const GRIND_KARTEN := 8
## IST-WERTE vom 2026-11-13, KEINE ZIELE (Schutz vor ungewollten
## Verschiebungen, Toleranz ±15 %): [Kartenstufe, Level je Abschnitt].
const GRIND_IST := [[10, 3.13], [30, 1.56], [50, 0.94], [100, 0.33]]
const GRIND_TOLERANZ := 0.15


func _level_pro_abschnitt(stufe: int) -> float:
	var summe := 0.0
	for k in GRIND_KARTEN:
		var rng := RandomNumberGenerator.new()
		rng.seed = 600000 + k * 419 + stufe
		var card := CardFactory.make_card(stufe, rng)
		card.card_rarity = Enums.Rarity.COMMON
		card.legendary = false
		card.card_affix_ids.clear()
		var party: Array[Combatant] = []
		for i in 4:
			party.append(_hero("Grind", stufe, {&"vitality": 1.0}))
		# [Ebene, Gegner-ID, Boss?]
		var kaempfe: Array = []
		for ebene in DungeonGenerator.BOSS_ALLE - 1:
			for id in range(0, DungeonGenerator.gegner_gruppen(stufe), 2):
				kaempfe.append([ebene, id, false])
		kaempfe.append([DungeonGenerator.BOSS_ALLE - 1, -1, true])
		for kampf: Array in kaempfe:
			var gruppe_rng := RandomNumberGenerator.new()
			gruppe_rng.seed = EnemyFactory.encounter_seed(card, kampf[0], kampf[1])
			var gegner := EnemyFactory.make_encounter(card, gruppe_rng, kampf[2], kampf[0])
			var xp := LootGenerator.xp_fuer_helden(gegner, kampf[2], card.card_affix_ids, party)
			for held in party:
				held.gain_xp(int(xp[held]))
		for held in party:
			summe += held.level - stufe + float(held.xp) / held.xp_to_next()
	return summe / (GRIND_KARTEN * 4)


func _test_grind() -> void:
	print("Grind (Level pro Lauf auf eigener Stufe, 4er-Party; Modell vor den endlosen Ebenen):")
	_im_korridor(_level_pro_lauf(10), 2.5, 6.0, "Stufe 10")
	_im_korridor(_level_pro_lauf(30), 2.0, 4.0, "Stufe 30")
	_im_korridor(_level_pro_lauf(50), 1.2, 2.6, "Stufe 50 (Karten steigen ~2,5 — hier beginnt der Grind)")
	_im_korridor(_level_pro_lauf(100), 0.3, 1.2, "Stufe 100")
	print("Grind im Endlosmodell (Level je Abschnitt: jede 2. Gruppe und der Boss; Ist-Werte vom 2026-11-13, keine Ziele):")
	for zeile: Array in GRIND_IST:
		var wert := _level_pro_abschnitt(zeile[0])
		var ist := float(zeile[1])
		_check(absf(wert - ist) <= ist * GRIND_TOLERANZ, "Stufe %d: %.2f (Ist %.2f ± %.0f %%)"
			% [zeile[0], wert, ist, GRIND_TOLERANZ * 100])


## Verschleiß über einen Abschnitt (zwei Ebenen ohne Auffrischen, dann der
## Boss; Modell siehe balance_sim.gd, VERSCHLEISS=1). Die Einzelkämpfe oben
## beginnen alle mit vollen HP; seit „keine Heilung nach dem Kampf“ entscheidet
## aber, was beim Boss noch da ist.
##
## IST-WERTE vom 2026-11-13 (nach der Korrektur der Kombo-Sortierung in
## EnemyFactory.aufstieg_kombos), KEINE ZIELE: Die Zahlen halten fest, wie das Spiel
## an diesem Tag war, und schützen vor ungewollten Verschiebungen. Ob sie so
## sein sollen, hat niemand entschieden. Wer die Balance absichtlich ändert
## (oder Ziele setzt), trägt die neuen Werte hier ein.
## Die Toleranz deckt die Streuung von WAECHTER_LAEUFE Läufen (rund zwei
## Standardfehler): Eine verschobene Würfelfolge reißt sie nicht, ein echter
## Einbruch schon. Die große Tabelle mit allen Ausstattungen druckt das
## Messwerkzeug.
const WAECHTER_LAEUFE := 20
## [Stufe, Ausstattung, Boss erreicht %, HP beim Boss %, MP beim Boss %,
##  Boss-Sieg %, Tränke, Level-Ups je Held, Gefallene]
const VERSCHLEISS_IST := [
	[10, "standard", 100.0, 97.0, 83.5, 100.0, 5.8, 5.3, 0.0],
	[30, "standard", 95.0, 97.3, 78.6, 100.0, 12.6, 3.0, 0.3],
	[30, "leer", 75.0, 98.1, 74.2, 86.7, 0.0, 2.5, 1.9],
	[50, "standard", 50.0, 97.3, 61.8, 70.0, 19.6, 1.0, 2.7],
	[100, "standard", 35.0, 92.4, 45.4, 28.6, 22.8, 0.1, 4.0],
]
const VERSCHLEISS_KENNZAHLEN := ["boss_erreicht", "hp", "mp", "boss_sieg", "traenke", "aufstiege", "gefallene"]
const VERSCHLEISS_NAMEN := ["Boss erreicht %", "HP beim Boss %", "MP beim Boss %", "Boss-Sieg %",
	"Tränke verbraucht", "Level-Ups je Held", "Gefallene"]
const VERSCHLEISS_TOLERANZ := [25.0, 8.0, 14.0, 30.0, 4.0, 0.5, 1.0]
## Stand beim Boss und Boss-Sieg zählen nur über die Läufe, die ihn erreichen:
## mit weniger Läufen als hier wird die Zahl genannt, aber nicht geprüft.
const VERSCHLEISS_MIN_LAEUFE := 8


func _test_verschleiss() -> void:
	print("Verschleiß über einen Abschnitt (alle Gruppen, %d Läufe je Zeile; Ist-Werte vom 2026-11-13, keine Ziele):"
		% WAECHTER_LAEUFE)
	for zeile: Array in VERSCHLEISS_IST:
		var m := _verschleiss_messen(zeile[0], zeile[1], 1.0, WAECHTER_LAEUFE, 1)
		var beim_boss := roundi(float(m["boss_erreicht"]) * WAECHTER_LAEUFE / 100.0)
		for i in VERSCHLEISS_KENNZAHLEN.size():
			var wert: float = m[VERSCHLEISS_KENNZAHLEN[i]]
			var ist := float(zeile[i + 2])
			var toleranz: float = VERSCHLEISS_TOLERANZ[i]
			var label := "Stufe %d, %s: %s %.1f (Ist %.1f ± %.1f)" % [zeile[0], zeile[1], VERSCHLEISS_NAMEN[i],
				wert, ist, toleranz]
			if VERSCHLEISS_KENNZAHLEN[i] in ["hp", "mp", "boss_sieg"] and beim_boss < VERSCHLEISS_MIN_LAEUFE:
				print("  ohne Prüfung (nur %d Läufe beim Boss): %s" % [beim_boss, label])
			else:
				_check(absf(wert - ist) <= toleranz, label)
