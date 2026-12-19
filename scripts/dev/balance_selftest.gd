extends "res://scripts/dev/balance_sim.gd"
## Balance-Wächter: rechnet eine verkürzte Boss-Tabelle und prüft, dass die
## Kennzahlen in ihren ZIELKORRIDOREN bleiben. Schlägt Alarm, wenn eine
## Änderung (Rüstung, Kosten, Skalierung …) die Balance unbemerkt kippt —
## am 2026-10-15/16 ist das dreimal passiert, bevor die Boss-Tabelle lief.
## Dazu der Verschleiß über einen ganzen Abschnitt (_test_verschleiss).
## Deterministisch (feste Seeds), läuft knapp zwei Minuten (je rund 40 Sekunden
## für die Boss-Zellen und den Verschleiß):
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/balance_selftest.gd
## Die Korridore fangen Kipper, keine Feinjustage. Wer die Balance ABSICHTLICH
## verschiebt, passt sie hier an.

const KAEMPFE := 24
## Kämpfe je Boss-Zelle (Stufe bzw. „mit Level N“). Mit 24 Kämpfen streute
## eine Zelle um rund 10 Punkte: Stufe 150 fiel am 2026-11-13 von 50 auf 25 %,
## obwohl der Wert über 240 Kämpfe bei 42 % blieb. STREUUNG=1 misst die
## Streuung über Seed-Blöcke nach.
const BOSS_KAEMPFE := 96

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	if OS.get_environment("STREUUNG") == "1":
		_streuung()
		quit(0)
		return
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


## Sieg-Anteil und Ø Runden aus `kaempfe` Kämpfen (Party-Level, Kartenstufe).
## block: weiterer Seed-Block gleicher Größe (0 = der des Tests).
func _messen(level: int, stufe: int, boss: bool, kaempfe := KAEMPFE, block := 0) -> Dictionary:
	var siege := 0
	var runden := 0
	for i in range(block * kaempfe, (block + 1) * kaempfe):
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
	return {"sieg": 100.0 * siege / kaempfe, "runden": float(runden) / kaempfe}


## STREUUNG=1 [BLOECKE=8]: jede Boss-Zelle über mehrere Seed-Blöcke von
## BOSS_KAEMPFE Kämpfen — Mittel und Streuung (Standardabweichung der Blöcke)
## von Sieg-% und Runden. Grundlage der Korridore in _test_bosse.
func _streuung() -> void:
	var bloecke := int(OS.get_environment("BLOECKE")) if OS.get_environment("BLOECKE") != "" else 8
	print("Boss-Zellen: %d Blöcke zu %d Kämpfen" % [bloecke, BOSS_KAEMPFE])
	print("Level | Stufe | Sieg-%: Block 0 | Mittel | Streuung | kleinster | größter | Runden: Mittel | größter")
	for zelle: Array in BOSS_KORRIDORE:
		var siege: Array[float] = []
		var runden: Array[float] = []
		for block in bloecke:
			var m := _messen(zelle[0], zelle[1], true, BOSS_KAEMPFE, block)
			siege.append(float(m["sieg"]) / 100.0)
			runden.append(m["runden"])
		var werte := _mittel_streuung(siege)
		print("%5d | %5d | %15.1f | %6.1f | %8.1f | %9.1f | %7.1f | %14.1f | %7.1f" % [zelle[0], zelle[1],
			siege[0] * 100.0, werte[0], werte[1], siege.min() * 100.0, siege.max() * 100.0,
			_mittel_streuung(runden)[0] / 100.0, runden.max()])


func _im_korridor(wert: float, von: float, bis: float, label: String) -> void:
	_check(wert >= von and wert <= bis, "%s: %.1f (Ziel %.1f-%.1f)" % [label, wert, von, bis])


## Boss-Zellen aus BOSS_KAEMPFE Kämpfen (2026-11-13, vorher 24): Mit 24
## Kämpfen streute eine Zelle um rund 10 Punkte, die Untergrenzen mussten
## deshalb weit unter dem echten Wert liegen (Stufe 150: Grenze 12 bei
## echten 42 %). Mit 96 Kämpfen streut eine Zelle um 2 bis 5 Punkte (gemessen
## über 8 Seed-Blöcke, STREUUNG=1). Jede Grenze liegt drei Streuungen vom
## Mittel der 8 Blöcke (768 Kämpfe), auf ganze Prozent zur weiten Seite
## gerundet: Eine verschobene Würfelfolge reißt sie nicht, eine echte
## Verschiebung um 15 Punkte schon.
## Was die Zeilen sagen sollen, bleibt (Design 2026-10-16, Feuer/Gift
## 2026-11-11): auf gleichem Level fair, aber gefährlich; Rückstand tut weh
## und bleibt gewinnbar (darum dort auch eine Obergrenze); Farmen hilft.
## Stufe 10 und 30 neu am 2026-12-09 (frühe Bosse als Hürde,
## EnemyFactory.BOSS_FRUEH): vorher Mittel 70,8 und 75,7. Der einzelne Kampf
## hier läuft ohne Tränke; mit Tränken über einen Abschnitt sind es rund 90 %
## (VERSCHLEISS_IST).
## 2026-12-11 (frühe Bosse kürzer statt zäher, ~10 statt ~16 Runden): Stufe 10
## Mittel 37,8 → 36,1, Stufe 30 56,4 → 64,5; Grenzen wieder drei Streuungen darunter.
## 2026-12-19 (späte Bosse stärker, EnemyFactory.BOSS_SPAET_*): die Zeilen der
## Kartenstufen 100 und 150 neu vermessen, Mittel 56,9 → 40,5, 44,8 → 32,7,
## 31,0 → 19,1, 12,1 → 6,0, 94,9 → 88,9. Die Untergrenze bei Level 90 steht bei 1
## statt drei Streuungen darunter (unter 0): Der Kampf bleibt gewinnbar.
## [Party-Level, Kartenstufe, Sieg von, Sieg bis, Mittel, Streuung]
const BOSS_KORRIDORE := [
	[10, 10, 19, 100, 36.1, 5.7], [30, 30, 47, 100, 64.5, 5.7], [50, 50, 49, 100, 61.5, 4.1],
	[100, 100, 33, 100, 40.5, 2.2], [150, 150, 22, 100, 32.7, 3.5],
	[45, 50, 10, 41, 25.5, 4.9], [95, 100, 5, 33, 19.1, 4.4], [90, 100, 1, 14, 6.0, 2.6],
	[110, 100, 81, 100, 88.9, 2.4],
]


func _test_bosse() -> void:
	print("Bosse (%d Kämpfe je Zeile; gleiches Level, Rückstand, Vorsprung):" % BOSS_KAEMPFE)
	for zeile: Array in BOSS_KORRIDORE:
		var m := _messen(zeile[0], zeile[1], true, BOSS_KAEMPFE)
		var gleich: bool = zeile[0] == zeile[1]
		_im_korridor(m["sieg"], zeile[2], zeile[3], "Stufe %d Boss %sSieg-%%" % [zeile[1],
			"" if gleich else "mit Level %d " % zeile[0]])
		if gleich and int(zeile[1]) <= 100:
			_im_korridor(m["runden"], 6, 20, "Stufe %d Boss Ø Runden (Ziel ~10)" % zeile[1])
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
## 2026-12-18: Neue Grundtypen im Pool verschoben die Würfelfolge: 22 % bei 37
## Kämpfen (Standardabweichung dort rund 8 Punkte). Die Gegenprobe mit 436
## Dämonenkönig-Kämpfen (4320 Kämpfe, nur dieser Typ gerechnet) ergab 35 % bei
## unveränderten Boss-Regeln (er ist von den Boss-Besonderheiten ausgenommen).
## Darum jetzt 1080 statt 360 Kämpfe: dreimal so viele je Typ, die Streuung
## sinkt um rund 40 %, und eine verschobene Würfelfolge reißt die Grenzen
## nicht mehr so leicht.
## Typ » [Sieg-% mindestens, Mittel aus 2160 Kämpfen am 2026-11-12]. Die
## Schlüssel sind bewusst Strings, keine StringNames (&"…"): Mit StringNames
## der Gegner-IDs in dieser Tabelle fielen die Kämpfe der ganzen Sim anders
## aus (Stufe 100 Boss 54,2 → 58,3 %), mit Strings nicht.
const BOSS_TYP_GRENZEN := {
	"schleimgott": [85, 96], "golem": [85, 95], "baer": [85, 95],
	"kultist": [65, 81], "aschekoloss": [55, 71], "verfluchtbock": [50, 71],
	"kristallkoenigin": [45, 70], "nekromant": [40, 66], "schattenbestie": [40, 55],
	"troll": [30, 56], "todesmeister": [20, 55], "hexenmeisterin": [20, 44],
	"demonenkonig": [28, 35],
}
## Typen ohne eigenen Eintrag (ein neuer Boss): die niedrigste Grenze.
const BOSS_TYP_GRENZE_SONST := 20.0
const BOSS_TYP_KAEMPFE := 1080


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
## Stufe 10 und 30 neu am 2026-12-09 (Combatant.XP_FRUEH, vorher 3,13 und 1,56).
const GRIND_IST := [[10, 1.42], [30, 1.41], [50, 0.94], [100, 0.33]]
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
	# Stufe 10: Korridor am 2026-12-09 von 2,5-6,0 gesenkt (gleichmäßigeres
	# Leveln am Anfang, Lutz).
	_im_korridor(_level_pro_lauf(10), 1.0, 2.5, "Stufe 10")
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
## ZIELE VON LUTZ, 2026-11-13 (Party auf eigener Stufe, Ausstattung „standard“,
## alle Gruppen bekämpft, ein Abschnitt): Boss erreichen rund 95 / 85 / 70 %
## auf Stufe 30 / 50 / 100, Boss besiegen aus diesem Stand rund 90 / 70 / 50 %.
## Stufe 10 bleibt leicht. Für Stufe 30 und 50 sind das hier Ziel-Korridore
## (VERSCHLEISS_ZIELE). Die große Tabelle (60 Läufe) soll die Ziele auf ±7
## Punkte treffen; hier kommen zwei Standardfehler der WAECHTER_LAEUFE Läufe
## dazu.
## Stufe 100 (Lutz 2026-12-19): Ab Stufe 60 haben Bosse zusätzlich Leben und
## Schaden (EnemyFactory.BOSS_SPAET_*). Gemessen mit 240 Läufen: Boss erreicht
## 85 %, Boss-Sieg 53 % (vorher 83 / 69 %). „Boss erreicht“ bleibt damit über dem
## Ziel von 70. Die beiden Zahlen der Stufe 100 sind unten Ist-Werte; weicht eine
## mehr als 7 Punkte vom Ziel ab, nennt der Test das in einer Zeile „OFFEN: …“.
## Auch Stufe 50 liegt über dem Ziel (93 / 89 statt 85 / 70), noch in den
## Korridoren hier.
##
## Alle anderen Kennzahlen sind IST-WERTE vom 2026-11-13 (nach dem
## Gruppen-Deckel und mit der Raststätte; „Tränke verbraucht“ zählt gebraute
## mit), keine Ziele: Sie halten fest, wie das Spiel an diesem Tag
## war, und schützen vor ungewollten Verschiebungen. Die Toleranz deckt die
## Streuung der Läufe (rund zwei Standardfehler). Wer die Balance absichtlich
## ändert, trägt die neuen Werte hier ein. Die große Tabelle mit allen
## Ausstattungen druckt das Messwerkzeug.
const WAECHTER_LAEUFE := 30
## [Stufe, Ausstattung, Boss erreicht %, HP beim Boss %, MP beim Boss %,
##  Boss-Sieg %, Tränke, Level-Ups je Held, Gefallene]
const VERSCHLEISS_IST := [
	# Stufe 10 und 30: Ist-Werte vom 2026-12-11 (6 statt 8 Gruppen je Ebene,
	# kürzere frühe Bosse); vorher 12 bzw. 13 Tränke je Abschnitt.
	[10, "standard", 100.0, 97.1, 84.0, 100.0, 6.8, 2.9, 0.1],
	[30, "standard", 100.0, 96.3, 90.2, 93.3, 10.9, 2.7, 0.4],
	[50, "standard", 93.3, 98.0, 82.1, 89.3, 20.0, 1.6, 0.9],
	# Stufe 100: Ist-Werte vom 2026-12-19 (späte Bosse stärker).
	[100, "standard", 76.7, 98.0, 73.4, 43.5, 26.2, 0.1, 2.9],
]
const VERSCHLEISS_KENNZAHLEN := ["boss_erreicht", "hp", "mp", "boss_sieg", "traenke", "aufstiege", "gefallene"]
const VERSCHLEISS_NAMEN := ["Boss erreicht %", "HP beim Boss %", "MP beim Boss %", "Boss-Sieg %",
	"Tränke verbraucht", "Level-Ups je Held", "Gefallene"]
const VERSCHLEISS_TOLERANZ := [20.0, 8.0, 12.0, 25.0, 4.0, 0.5, 1.0]
## Ziele von Lutz, 2026-11-13. Stufe » {Kennzahl: [Ziel, Toleranz]}.
const VERSCHLEISS_ZIELE := {
	30: {"boss_erreicht": [95.0, 15.0], "boss_sieg": [90.0, 18.0]},
	50: {"boss_erreicht": [85.0, 20.0], "boss_sieg": [70.0, 25.0]},
}
## Ziele, die das Spiel nicht auf ±7 trifft (siehe oben). Stufe » {Kennzahl: Ziel}.
const VERSCHLEISS_OFFEN := {100: {"boss_erreicht": 70.0, "boss_sieg": 50.0}}
## Stand beim Boss und Boss-Sieg zählen nur über die Läufe, die ihn erreichen:
## mit weniger Läufen als hier wird die Zahl genannt, aber nicht geprüft.
const VERSCHLEISS_MIN_LAEUFE := 8


func _test_verschleiss() -> void:
	print("Verschleiß über einen Abschnitt (Ausstattung „standard“, alle Gruppen, %d Läufe je Zeile; Ziele von Lutz, sonst Ist-Werte vom 2026-11-13):"
		% WAECHTER_LAEUFE)
	for zeile: Array in VERSCHLEISS_IST:
		var stufe: int = zeile[0]
		var m := _verschleiss_messen(stufe, zeile[1], 1.0, WAECHTER_LAEUFE, 1)
		var beim_boss := roundi(float(m["boss_erreicht"]) * WAECHTER_LAEUFE / 100.0)
		var manatraenke := float(m["grosser_manatrank"]) + float(m["manatrank"])
		_check(float(m["manabluete"]) >= 2.0 and manatraenke > 0.0 and manatraenke * 2.0 <= float(m["manabluete"]),
			"Stufe %d: die Raststätte ist Teil der Messung (%.1f Manablüten gefallen, %.1f Manatränke gebraut)"
			% [stufe, m["manabluete"], manatraenke])
		for i in VERSCHLEISS_KENNZAHLEN.size():
			var kennzahl: String = VERSCHLEISS_KENNZAHLEN[i]
			var wert: float = m[kennzahl]
			var soll := float(zeile[i + 2])
			var toleranz: float = VERSCHLEISS_TOLERANZ[i]
			var art := "Ist"
			var ziel: Array = (VERSCHLEISS_ZIELE.get(stufe, {}) as Dictionary).get(kennzahl, [])
			if not ziel.is_empty():
				soll = ziel[0]
				toleranz = ziel[1]
				art = "Ziel"
			var label := "Stufe %d: %s %.1f (%s %.1f ± %.1f)" % [stufe, VERSCHLEISS_NAMEN[i], wert, art, soll, toleranz]
			if kennzahl in ["hp", "mp", "boss_sieg"] and beim_boss < VERSCHLEISS_MIN_LAEUFE:
				print("  ohne Prüfung (nur %d Läufe beim Boss): %s" % [beim_boss, label])
			else:
				_check(absf(wert - soll) <= toleranz, label)
			var offen: Dictionary = VERSCHLEISS_OFFEN.get(stufe, {})
			if offen.has(kennzahl) and absf(wert - float(offen[kennzahl])) > 7.0:
				print("  OFFEN: Stufe %d: %s %.1f, Ziel von Lutz %.0f — %s dem Ziel (mit Raststätte)"
					% [stufe, VERSCHLEISS_NAMEN[i], wert, offen[kennzahl], "über" if wert > float(offen[kennzahl]) else "unter"])
