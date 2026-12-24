extends SceneTree
## Headless-Selbsttest für die Umwandlung alter Spielstände (StandMigration):
## Karten-Stände der Versionen 1 und 2 werden zu Ständen mit einem Haupt-Dungeon.
## Die Nachbauten in scripts/dev/fixtures/ haben die Form echter Stände, aber
## erfundene Inhalte.
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/migration_selftest.gd
##
## Dateien schreibt der Test nur auf TEST_PFAD. Die Prüfung der Sicherungskopie
## braucht echte Slot-Pfade und läuft deshalb nur im umgeleiteten
## Benutzerordner von tests-laufen.ps1 (_benutzerordner_umgeleitet).

const FIXTURES := "res://scripts/dev/fixtures/%s.json"
const V1_SLOT1 := "stand_v1_slot1_nachbau"
const V2_SLOT3 := "stand_v2_slot3_nachbau"
const V2_LAUF := "stand_v2_lauf_mit_karten"
const TEST_PFAD := "user://selftest_migration.json"
const ALTE_FELDER := ["cards", "card_archive", "card_capacity", "storage_expansions"]
## Rarität » Gold-Faktor, hier eigens notiert statt aus StandMigration gelesen.
const GOLD_FAKTOR := [1.0, 1.5, 2.0, 4.0, 8.0]

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_slot1()
	_test_slot3()
	_test_lauf()
	_test_lauf_varianten()
	_test_idempotent()
	_test_werte()
	_test_tiefste_ebene()
	_test_ohne_karten()
	_test_neuere_versionen()
	_test_fehlformen()
	_test_gamestate()
	_test_slot_uebersicht()
	_test_sicherungskopie()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Migrations-Tests bestanden")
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


# --- Helfer ---------------------------------------------------------------------

## Ein Nachbau aus scripts/dev/fixtures/, wie ihn das Spiel aus der Datei läse
## (alle Zahlen float). Fehlt er, ist der Test rot und das Ergebnis leer.
func _fixture(fixture: String) -> Dictionary:
	var text := _lies_roh(FIXTURES % fixture)
	var json := JSON.new()
	if text.is_empty() or json.parse(text) != OK or not json.data is Dictionary:
		_check(false, "Nachbau %s ist vorhanden und lesbar" % fixture)
		return {}
	return json.data


## Inhalt als Text zum Vergleichen; int und float gelten als gleich (wie nach
## dem Weg durch die Datei).
func _text(wert: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(wert)))


func _lies_roh(pfad: String) -> String:
	if not FileAccess.file_exists(pfad):
		return ""
	var file := FileAccess.open(pfad, FileAccess.READ)
	if file == null:
		return ""
	var text := file.get_as_text()
	file.close()
	return text


func _schreibe_roh(pfad: String, text: String) -> void:
	var file := FileAccess.open(pfad, FileAccess.WRITE)
	if file == null:
		_check(false, "Testdatei %s lässt sich schreiben" % pfad)
		return
	file.store_string(text)
	file.close()


func _gold_soll(karten: Array) -> int:
	var summe := 0
	for karte: Dictionary in karten:
		summe += roundi(Scaling.gold_preis(30, maxi(1, int(karte["tier"])))
			* float(GOLD_FAKTOR[int(karte["card_rarity"])]))
	return summe


func _ohne_alte_felder(data: Dictionary) -> bool:
	for feld: String in ALTE_FELDER:
		if data.has(feld):
			return false
	return true


func _gleich_geblieben(alt: Dictionary, neu: Dictionary, felder: Array) -> bool:
	for feld: String in felder:
		if alt.has(feld) != neu.has(feld) or _text(alt.get(feld)) != _text(neu.get(feld)):
			printerr("    geändert: " + feld)
			return false
	return true


func _neuer_gamestate() -> Node:
	return load("res://autoload/game_state.gd").new()


# --- Umwandlung der Nachbauten --------------------------------------------------

func _test_slot1() -> void:
	print("Version 1, 24 Karten, ohne Chronik und Lauf:")
	var waechter := FehlerWaechter.anmelden()
	var alt := _fixture(V1_SLOT1)
	if alt.is_empty():
		waechter.fehler_melden()
		return
	var vorher := _text(alt)
	_check(StandMigration.braucht_migration(alt), "Version 1 braucht die Umwandlung")
	var neu := StandMigration.migrieren(alt)
	_check(_text(alt) == vorher, "die übergebenen Daten bleiben unverändert")
	var bericht: Dictionary = neu["_migration"]

	var gold := _gold_soll(alt["cards"])
	var erstattung := roundi(100 * Scaling.factor(33))
	_check(int(bericht["karten"]) == 24 and int(bericht["gold"]) == gold and int(bericht["erstattung"]) == erstattung,
		"Bericht: 24 Karten, %d Gold, %d Gold Erstattung" % [gold, erstattung])
	_check(int(neu["gold"]) == 615667 + gold + erstattung, "Gold gutgeschrieben: %d" % int(neu["gold"]))
	# 4 epische Karten je 1, legendär 3 + 1 Abschluss, legendär 3 + 0.
	_check(int(bericht["medaillen"]) == 11 and int(neu["medals"]) == 18 and int(neu["medaillen_gesamt"]) == 42
		and int(neu["medaillen_stufen"]) == 4, "Medaillen: +11 im Beutel und in der Summe, abgeholte Stufen bleiben")
	_check(int(neu["tiefste_ebene"]) == HauptDungeon.ebene_fuer_stufe(36) and int(neu["tiefste_ebene"]) % 3 == 0
		and int(bericht["tiefste_ebene"]) == int(neu["tiefste_ebene"]),
		"tiefste Ebene nach Stufe 36: %d" % int(neu["tiefste_ebene"]))
	var chronik: Dictionary = neu["chronik"]
	_check(int(chronik["dungeons"]) == 10 and int(chronik["bosse"]) == 10 and int(chronik["hoechste_stufe"]) == 19
		and int(chronik["wiedergeburten"]) == 0 and int(chronik["portale"]) == 0
		and int(chronik["hoechste_ebene"]) == int(neu["tiefste_ebene"]) + 1, "Chronik aus den Karten: 10 / 10 / 19")

	var auftrag: Dictionary = neu["merchant_orders"][0]
	_check(int(bericht["auftraege_gewandelt"]) == 1 and str(auftrag["reward"]["kind"]) == "gold"
		and int(auftrag["reward"]["gold"]) == MerchantOrders.karte_in_gold(33) and int(auftrag["reward"]["gold"]) > 0,
		"Auftrag mit Wunschkarte zahlt %d Gold" % int(auftrag["reward"].get("gold", 0)))
	_check(_gleich_geblieben(alt["merchant_orders"][0], auftrag, ["type", "biome", "min_tier", "count", "progress"])
		and _text(alt["merchant_orders"].slice(1)) == _text(neu["merchant_orders"].slice(1)),
		"der Auftrag bleibt sonst gleich (erfüllt), die anderen Aufträge auch")

	_check(_gleich_geblieben(alt, neu, ["party", "reserve", "inventory", "consumables", "materials", "bestiary",
		"element_wissen", "eigenheit_wissen", "researched", "hints_seen", "language", "playtime_s", "saved_at",
		"current_run", "letzter_lauf"]), "Helden, Inventar, Materialien, Bestiarium und Rest unverändert")
	_check(_text(neu["karten_alt"]) == _text(alt["cards"]) and (neu["karten_alt_archiv"] as Array).is_empty()
		and _ohne_alte_felder(neu), "Karten liegen als Rohdaten in karten_alt, die alten Felder sind weg")
	_check(int(neu["version"]) == 3 and not bericht["lauf_beendet"] and not bericht["heilen"],
		"Version 3, kein Lauf beendet")
	_check(SaveManager.form_fehler(neu).is_empty(), "das Ergebnis besteht die Formprüfung")
	failures += waechter.fehler_melden()


func _test_slot3() -> void:
	print("Version 2, Party Stufe 5, Chronik vorhanden:")
	var waechter := FehlerWaechter.anmelden()
	var alt := _fixture(V2_SLOT3)
	if alt.is_empty():
		waechter.fehler_melden()
		return
	var neu := StandMigration.migrieren(alt)
	_check(int(neu["gold"]) == 337 + _gold_soll(alt["cards"]) and int(neu["_migration"]["erstattung"]) == 0,
		"Gold für 4 Karten, keine Erstattung ohne Erweiterung")
	_check(int(neu["medals"]) == 5 and int(neu["medaillen_gesamt"]) == 5, "keine Medaillen unter Selten")
	_check(int(neu["tiefste_ebene"]) == HauptDungeon.ebene_fuer_stufe(7), "tiefste Ebene nach Stufe 7")
	var chronik: Dictionary = neu["chronik"]
	_check(_gleich_geblieben(alt["chronik"], chronik, (alt["chronik"] as Dictionary).keys())
		and int(chronik["portale"]) == 0 and int(chronik["hoechste_ebene"]) == int(neu["tiefste_ebene"]) + 1,
		"vorhandene Chronik bleibt, neue Zähler kommen dazu")
	_check(_gleich_geblieben(alt, neu, ["party", "reserve", "inventory", "materials", "merchant_orders",
		"beute_warteliste", "farben_frei", "bestiarium_stufen"]), "alles andere unverändert")
	_check(SaveManager.form_fehler(neu).is_empty(), "das Ergebnis besteht die Formprüfung")
	failures += waechter.fehler_melden()


func _test_lauf() -> void:
	print("Version 2 mit laufendem Karten-Lauf:")
	var waechter := FehlerWaechter.anmelden()
	var alt := _fixture(V2_LAUF)
	if alt.is_empty():
		waechter.fehler_melden()
		return
	var neu := StandMigration.migrieren(alt)
	var bericht: Dictionary = neu["_migration"]
	_check((neu["current_run"] as Dictionary).is_empty() and bericht["lauf_beendet"] and bericht["heilen"],
		"der Lauf ist beendet, die Party wird geheilt")
	var lauf: Dictionary = neu["letzter_lauf"]
	_check(lauf["ausgang"] == "abbruch" and int(lauf["einstieg"]) == 1 and int(lauf["ebene"]) == 20
		and int(lauf["serie"]) == 2 and int(lauf["portale"]) == 0 and is_equal_approx(float(lauf["ende_s"]), 21600.0)
		and _text(lauf["bilanz"]) == _text(alt["current_run"]["bilanz"]) and not lauf.has("karte"),
		"er steht als letzter Lauf da: beendet auf Ebene 20, Serie und Bilanz übernommen")
	# Lauf: Stufe 12, selten (+1), Index 19 (+6) = 19. Lager und Archiv: höchstens 16.
	_check(int(neu["tiefste_ebene"]) == HauptDungeon.ebene_fuer_stufe(19)
		and int(neu["tiefste_ebene"]) > HauptDungeon.ebene_fuer_stufe(16),
		"der Stand des Laufs zählt für die tiefste Ebene, auch ohne Karte im Lager")
	var karten: Array = alt["cards"] + alt["card_archive"]
	var erstattung := roundi((100 + 150) * Scaling.factor(12))
	_check(int(bericht["karten"]) == 4 and int(neu["gold"]) == 2500 + _gold_soll(karten) + erstattung,
		"Lager und Archiv zählen, zwei Erweiterungen erstattet (%d Gold)" % erstattung)
	_check(int(bericht["medaillen"]) == 7 and int(neu["medals"]) == 19 and int(neu["medaillen_gesamt"]) == 29
		and int(neu["medaillen_stufen"]) == 3, "Medaillen: 2 × selten, legendär 3 + 2")
	_check(_text(neu["karten_alt_archiv"]) == _text(alt["card_archive"]) and _ohne_alte_felder(neu),
		"Archivkarten liegen in karten_alt_archiv")
	_check(int(bericht["auftraege_gewandelt"]) == 2
		and _text(neu["merchant_orders"][1]) == _text(alt["merchant_orders"][1]),
		"zwei Kartenbelohnungen gewandelt, die Goldbelohnung bleibt")
	_check(SaveManager.form_fehler(neu).is_empty(), "das Ergebnis besteht die Formprüfung")
	failures += waechter.fehler_melden()


func _test_lauf_varianten() -> void:
	print("Läufe: Boss besiegt, alte Ebenen-Zählung, neuer Lauf:")
	var waechter := FehlerWaechter.anmelden()
	var alt := _fixture(V2_LAUF)
	if alt.is_empty():
		waechter.fehler_melden()
		return
	var am_rastlager := alt.duplicate(true)
	am_rastlager["current_run"]["floor"] = 20.0
	am_rastlager["current_run"]["boss_defeated"] = true
	_check(StandMigration.tiefste_ebene_aus_alt(am_rastlager) == HauptDungeon.ebene_fuer_stufe(20),
		"nach dem Boss gilt schon die Ebene darunter")

	var uralt := alt.duplicate(true)
	uralt["current_run"].erase("ebenen_version")
	var neu := StandMigration.migrieren(uralt)
	_check((neu["current_run"] as Dictionary).is_empty() and _text(neu["letzter_lauf"]) == _text(alt["letzter_lauf"]),
		"Lauf ohne ebenen_version wird verworfen, der letzte Lauf bleibt")
	_check(int(neu["tiefste_ebene"]) == HauptDungeon.ebene_fuer_stufe(16), "er zählt nicht für die tiefste Ebene")

	var haupt := alt.duplicate(true)
	haupt["current_run"] = {"ebenen_version": 3, "floor": 4, "run_seed": 7}
	neu = StandMigration.migrieren(haupt)
	_check(_text(neu["current_run"]) == _text(haupt["current_run"]) and not neu["_migration"]["lauf_beendet"],
		"ein Lauf der neuen Form bleibt unangetastet")

	var ohne := alt.duplicate(true)
	ohne["current_run"] = {}
	_check(not StandMigration.migrieren(ohne)["_migration"]["lauf_beendet"], "ein leerer Lauf ist kein Lauf")
	failures += waechter.fehler_melden()


func _test_idempotent() -> void:
	print("Mehrfach umwandeln:")
	var waechter := FehlerWaechter.anmelden()
	for fixture: String in [V1_SLOT1, V2_SLOT3, V2_LAUF]:
		var alt := _fixture(fixture)
		if alt.is_empty():
			continue
		var eins := StandMigration.migrieren(alt)
		_check(_text(StandMigration.migrieren(alt)) == _text(eins), "%s: gleicher Stand, gleiches Ergebnis" % fixture)
		_check(_text(StandMigration.migrieren(eins)) == _text(eins) and not StandMigration.braucht_migration(eins),
			"%s: ein umgewandelter Stand ändert sich nicht mehr" % fixture)
		_check(StandMigration.tiefste_ebene_aus_alt(eins) == int(eins["tiefste_ebene"]),
			"%s: tiefste Ebene danach aus dem Stand gelesen" % fixture)
	failures += waechter.fehler_melden()


# --- Einzelne Werte -------------------------------------------------------------

func _test_werte() -> void:
	print("Gutschriften im Einzelnen:")
	var waechter := FehlerWaechter.anmelden()
	_check(StandMigration.karte_in_gold({"tier": 1.0}) == 30, "Karte Stufe 1 ohne Rarität: 30 Gold")
	var steigend := true
	for rar in range(1, 5):
		steigend = steigend and StandMigration.karte_in_gold({"tier": 10, "card_rarity": rar}) \
			> StandMigration.karte_in_gold({"tier": 10, "card_rarity": rar - 1})
	_check(steigend, "Gold steigt mit der Rarität")
	var medaillen: Array[int] = []
	for rar in 5:
		medaillen.append(StandMigration.karte_in_medaillen({"tier": 10, "card_rarity": rar, "times_completed": 2}))
	_check(medaillen == [0, 0, 1, 1, 5], "Medaillen je Rarität %s" % [medaillen])
	_check(StandMigration.karte_in_medaillen({"card_rarity": 4, "times_completed": 50}) == 23,
		"Legacy-Bosse zählen bis 20")
	_check(StandMigration.karte_in_medaillen({"legendary": true, "times_completed": 1}) == 4,
		"legendäre Karte aus der Zeit vor den Raritäten")

	# Erstattung: 100 + 150 + 200 bei drei Erweiterungen, Party Stufe 1.
	var stand := {"version": 2, "gold": 10, "storage_expansions": 3, "party": [{"level": 1}]}
	_check(int(StandMigration.migrieren(stand)["gold"]) == 460, "drei Lager-Erweiterungen: 450 Gold")
	stand.erase("storage_expansions")
	stand["card_capacity"] = 40
	_check(int(StandMigration.migrieren(stand)["gold"]) == 460, "ohne Zähler aus der Lagergröße abgelesen")
	stand["card_capacity"] = 25
	_check(int(StandMigration.migrieren(stand)["gold"]) == 10, "Lager in Grundgröße: keine Erstattung")

	var ohne_gold := StandMigration.migrieren({"cards": [{"tier": 1}]})
	_check(int(ohne_gold["gold"]) == 180, "Stand ohne Goldfeld: Startgold 150 plus 30")
	var ohne_summe := StandMigration.migrieren({"medals": 6, "cards": [{"tier": 1, "card_rarity": 2}]})
	_check(int(ohne_summe["medals"]) == 7 and int(ohne_summe["medaillen_gesamt"]) == 7,
		"Stand ohne Medaillen-Summe: vorhandene zählen als gesammelt")
	var wieder := StandMigration.migrieren({"party": [{"level": 3, "rebirths": 2}], "reserve": [{"rebirths": 1}]})
	_check(int(wieder["chronik"]["wiedergeburten"]) == 3, "Wiedergeburten aus Party und Bank")
	failures += waechter.fehler_melden()


func _test_tiefste_ebene() -> void:
	print("Tiefste Ebene:")
	var waechter := FehlerWaechter.anmelden()
	var stand := {"version": 2, "party": [{"level": 10}, {"level": 10}]}
	_check(StandMigration.tiefste_ebene_aus_alt(stand) == HauptDungeon.ebene_fuer_stufe(10), "ohne Karten: Party-Schnitt")
	stand["cards"] = [{"tier": 40}]
	_check(StandMigration.tiefste_ebene_aus_alt(stand) == HauptDungeon.ebene_fuer_stufe(15),
		"ungespielte Karte: höchstens 5 Stufen über der Party")
	stand["cards"] = [{"tier": 40, "times_completed": 1}]
	_check(StandMigration.tiefste_ebene_aus_alt(stand) == HauptDungeon.ebene_fuer_stufe(40), "abgeschlossene Karte: voll")
	stand["cards"] = [{"tier": 20, "card_rarity": 3, "fortschritt_ebene": 30}]
	_check(StandMigration.tiefste_ebene_aus_alt(stand) == HauptDungeon.ebene_fuer_stufe(32),
		"Rarität (+2) und gesicherter Fortschritt (30 Ebenen = +10) zählen")
	stand["cards"] = []
	stand["chronik"] = {"hoechste_stufe": 25}
	_check(StandMigration.tiefste_ebene_aus_alt(stand) == HauptDungeon.ebene_fuer_stufe(25), "Chronik zählt")
	stand["chronik"] = {}
	stand["letzter_lauf"] = {"ausgang": "sieg", "stufe": 22}
	_check(StandMigration.tiefste_ebene_aus_alt(stand) == HauptDungeon.ebene_fuer_stufe(22), "gewonnener letzter Lauf zählt")
	stand["letzter_lauf"]["ausgang"] = "niederlage"
	_check(StandMigration.tiefste_ebene_aus_alt(stand) == HauptDungeon.ebene_fuer_stufe(10), "verlorener zählt nicht")
	stand["tiefste_ebene"] = 600
	_check(StandMigration.tiefste_ebene_aus_alt(stand) == 600, "ein vorhandener höherer Wert bleibt")
	_check(StandMigration.tiefste_ebene_aus_alt({}) == HauptDungeon.ebene_fuer_stufe(1), "leerer Stand: ganz oben")
	failures += waechter.fehler_melden()


func _test_ohne_karten() -> void:
	print("Stand ohne Karten-Felder:")
	var waechter := FehlerWaechter.anmelden()
	var alt := {"gold": 300, "party": [{"name": "Held 1", "level": 1}], "materials": {"eisenerz": 2},
		"medals": 3, "zukunftsfeld": [1, "a"]}
	var neu := StandMigration.migrieren(alt)
	_check(int(neu["version"]) == 3 and int(neu["tiefste_ebene"]) == 0, "Version 3, Einstieg auf Ebene 1")
	_check(_gleich_geblieben(alt, neu, alt.keys()), "alle vorhandenen Felder unverändert, auch unbekannte")
	var dazu: Array = []
	for feld: String in neu:
		if not alt.has(feld):
			dazu.append(feld)
	dazu.sort()
	_check(dazu == ["_migration", "chronik", "tiefste_ebene", "version"], "keine weiteren Felder %s" % [dazu])
	failures += waechter.fehler_melden()


func _test_neuere_versionen() -> void:
	print("Version 3 und neuer bleiben unangetastet:")
	var waechter := FehlerWaechter.anmelden()
	for version in [3, 3.0, 99]:
		var stand := _fixture(V2_LAUF)
		stand["version"] = version
		_check(not StandMigration.braucht_migration(stand) and _text(StandMigration.migrieren(stand)) == _text(stand),
			"Version %s wird nicht umgewandelt" % str(version))
	var zu_neu := _fixture(V2_SLOT3)
	zu_neu["version"] = 99
	SaveManager.delete_save(TEST_PFAD)
	_schreibe_roh(TEST_PFAD, JSON.stringify(zu_neu))
	_check(SaveManager.lesen(TEST_PFAD)["zustand"] == SaveManager.ZU_NEU, "Version 99 wird nicht geladen")
	SaveManager.delete_save(TEST_PFAD)
	failures += waechter.fehler_melden()


## Fremde Formen: kein Skriptfehler, kein Verlust, brauchbares Ergebnis.
func _test_fehlformen() -> void:
	print("Fremde Formen:")
	var waechter := FehlerWaechter.anmelden()
	var unsinn: Array = [null, "viel", "", [], [1, [2]], {}, {"a": null}, true, -5, 2.7, INF, -INF, NAN, 1.0e300]
	# Jedes Feld einzeln durch jeden Unsinn ersetzt: oben, in Karte, Held, Auftrag, Lauf.
	var basis := _fixture(V2_LAUF)
	if basis.is_empty():
		waechter.fehler_melden()
		return
	var faelle := 0
	var schlecht: Array[String] = []
	for ort: Array in [[], ["cards", 0], ["party", 0], ["merchant_orders", 0], ["merchant_orders", 0, "reward"],
			["current_run"], ["current_run", "card"], ["current_run", "bilanz"], ["letzter_lauf"], ["chronik"]]:
		for feld in (_stelle(basis, ort) as Dictionary).keys():
			for wert: Variant in unsinn:
				var stand := basis.duplicate(true)
				(_stelle(stand, ort) as Dictionary)[feld] = wert
				faelle += 1
				if not _ergebnis_brauchbar(stand, ort.is_empty() and feld in ["gold", "version"]):
					schlecht.append("%s.%s = %s" % [str(ort), feld, str(wert)])
	# Listeneinträge, die keine Dictionaries sind.
	for liste: String in ["cards", "card_archive", "party", "reserve", "merchant_orders"]:
		for wert: Variant in unsinn:
			var stand := basis.duplicate(true)
			(stand[liste] as Array).append(wert)
			faelle += 1
			if not _ergebnis_brauchbar(stand, false):
				schlecht.append("%s[] = %s" % [liste, str(wert)])
	_check(schlecht.is_empty(), "%d fremde Formen ergeben einen brauchbaren Stand %s" % [faelle, schlecht.slice(0, 5)])
	_check(StandMigration.karte_in_gold({"tier": "viel", "card_rarity": 77}) == 30
		and StandMigration.karte_in_gold({"tier": -4}) == 30 and StandMigration.karte_in_medaillen({"card_rarity": []}) == 0,
		"unlesbare Karte zählt wie eine gewöhnliche der Stufe 1")
	var gemischt := StandMigration.migrieren({"cards": [5, {"tier": 2}, "x"]})
	_check((gemischt["karten_alt"] as Array).size() == 1 and SaveManager.form_fehler(gemischt).is_empty(),
		"karten_alt enthält nur Karten, der neue Stand bleibt ladbar")
	failures += waechter.fehler_melden()


## Das Dictionary an einer Stelle des Stands (Schlüssel und Listenplätze).
func _stelle(stand: Dictionary, weg: Array) -> Variant:
	var ziel: Variant = stand
	for schritt: Variant in weg:
		ziel = ziel[schritt]
	return ziel


## Neue Form, Einstiegsebene gültig, Gold nicht weniger als vorher.
func _ergebnis_brauchbar(stand: Dictionary, wert_egal: bool) -> bool:
	var neu := StandMigration.migrieren(stand)
	if wert_egal:
		return not neu.is_empty()
	var ebene: Variant = neu.get("tiefste_ebene")
	return int(neu["version"]) == 3 and ebene is int and ebene >= 0 and ebene % 3 == 0 \
		and int(neu["gold"]) >= int(stand["gold"]) and _ohne_alte_felder(neu)


# --- Zusammen mit GameState und SaveManager -------------------------------------

func _test_gamestate() -> void:
	print("Laden, erneut laden, speichern (eigener Testpfad):")
	var waechter := FehlerWaechter.anmelden()
	for fixture: String in [V1_SLOT1, V2_SLOT3, V2_LAUF]:
		var alt := _fixture(fixture)
		if alt.is_empty():
			continue
		var soll := StandMigration.migrieren(alt)
		var text := _lies_roh(FIXTURES % fixture)
		SaveManager.delete_save(TEST_PFAD)
		_schreibe_roh(TEST_PFAD, text)
		var gs := _neuer_gamestate()
		_check(gs.load_game(TEST_PFAD) and not gs.slot_gesperrt, "%s lädt" % fixture)
		_check(gs.gold == int(soll["gold"]) and gs.medals == int(soll["medals"])
			and gs.medaillen_gesamt == int(soll["medaillen_gesamt"]) and gs.tiefste_ebene == int(soll["tiefste_ebene"])
			and gs.chronik_wert("bosse") == int(soll["chronik"]["bosse"]),
			"%s: Gold, Medaillen, tiefste Ebene und Chronik übernommen" % fixture)
		_check(gs.party.size() == (alt["party"] as Array).size() and gs.inventory.size() == (alt["inventory"] as Array).size()
			and gs.party[0].level == int(alt["party"][0]["level"]) and gs.unbekannte_items.is_empty(),
			"%s: Helden und Gegenstände vollständig" % fixture)
		_check(gs.lade_hinweis.has("umbau"), "%s: der Lade-Hinweis meldet die Umwandlung" % fixture)
		_check(gs.current_run.is_empty(), "%s: kein laufender Dungeon" % fixture)
		if fixture == V2_LAUF:
			var gesund := true
			for held in gs.party:
				gesund = gesund and held.hp == held.max_hp
			_check(gesund and String(gs.letzter_lauf.get("ausgang", "")) == "abbruch",
				"beendeter Lauf: Party geheilt, als letzter Lauf vermerkt")

		# Ohne Speichern bleibt die Datei alt; erneutes Laden ergibt dasselbe.
		var stand_hash: int = gs.inhalt_hash(gs.to_save_dict())
		_check(gs.load_game(TEST_PFAD) and gs.inhalt_hash(gs.to_save_dict()) == stand_hash,
			"%s: zweimal geladen, nichts doppelt gutgeschrieben" % fixture)
		var frisch := _neuer_gamestate()
		_check(frisch.load_game(TEST_PFAD) and frisch.inhalt_hash(frisch.to_save_dict()) == stand_hash
			and _lies_roh(TEST_PFAD) == text, "%s: ebenso nach einem Neustart, die Datei ist unberührt" % fixture)
		frisch.language = "de"
		frisch.free()

		_check(gs.save_game(TEST_PFAD), "%s: speichern klappt" % fixture)
		var datei := SaveManager.load_data(TEST_PFAD)
		_check(int(datei.get("version", 0)) == 3 and _ohne_alte_felder(datei) and not datei.has("_migration")
			and _text(datei.get("karten_alt")) == _text(alt["cards"])
			and _text(datei.get("karten_alt_archiv")) == _text(alt["card_archive"]),
			"%s: die Datei hat die neue Form, die Karten-Rohdaten sind dabei" % fixture)
		_check(gs.load_game(TEST_PFAD) and gs.gold == int(soll["gold"]) and gs.tiefste_ebene == int(soll["tiefste_ebene"])
			and not gs.lade_hinweis.has("umbau"), "%s: danach wird nichts mehr umgewandelt" % fixture)
		gs.language = "de"
		gs.free()

	# Falsche Typen in Karten und Aufträgen sieht die Formprüfung nicht.
	_schreibe_roh(TEST_PFAD, JSON.stringify({"version": 1, "gold": 5, "party": [{"name": "Held 1", "level": 4}],
		"cards": [{"tier": "viel", "card_rarity": [], "times_completed": null}],
		"merchant_orders": [{"type": "clear", "biome": 1, "count": 1, "progress": 1, "reward": {"kind": "card"}}]}))
	var gs_fremd := _neuer_gamestate()
	_check(gs_fremd.load_game(TEST_PFAD) and gs_fremd.gold == 35 and gs_fremd.merchant_orders.size() == 1,
		"Karte mit fremden Werten: der Stand lädt trotzdem")
	gs_fremd.language = "de"
	gs_fremd.free()
	SaveManager.delete_save(TEST_PFAD)
	failures += waechter.fehler_melden()


func _test_slot_uebersicht() -> void:
	print("Slot-Übersicht:")
	var waechter := FehlerWaechter.anmelden()
	for fixture: String in [V1_SLOT1, V2_SLOT3, V2_LAUF]:
		var alt := _fixture(fixture)
		if alt.is_empty():
			continue
		SaveManager.delete_save(TEST_PFAD)
		_schreibe_roh(TEST_PFAD, JSON.stringify(alt))
		var info := SaveManager.info_aus_pfad(TEST_PFAD)
		_check(int(info.get("tiefste_ebene", -1)) == StandMigration.tiefste_ebene_aus_alt(alt),
			"%s: tiefste Ebene ohne Umwandlung der Datei" % fixture)
		var neu := StandMigration.migrieren(alt)
		neu.erase("_migration")
		_schreibe_roh(TEST_PFAD, JSON.stringify(neu))
		info = SaveManager.info_aus_pfad(TEST_PFAD)
		_check(int(info.get("tiefste_ebene", -1)) == int(neu["tiefste_ebene"]) and int(info.get("cards", -1)) == 0,
			"%s: nach der Umwandlung derselbe Wert, keine Karten" % fixture)
	SaveManager.delete_save(TEST_PFAD)
	failures += waechter.fehler_melden()


## Liegt user:// im Ordner von tests-laufen.ps1? Nur dort gehören die Slots 1
## bis 5 niemandem.
func _benutzerordner_umgeleitet() -> bool:
	var testordner := ProjectSettings.globalize_path("res://build/testlauf").replace("\\", "/").to_lower()
	return OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(testordner + "/")


## Entfernt Slot-Datei und alle Kopien daneben (auch .v<n>.sicherung).
func _slot_raeumen(pfad: String) -> void:
	SaveManager.delete_save(pfad)
	for datei in DirAccess.get_files_at("user://"):
		if datei.begins_with(pfad.get_file() + "."):
			DirAccess.remove_absolute("user://" + datei)


func _sicherungen(pfad: String) -> Array[String]:
	var liste: Array[String] = []
	for datei in DirAccess.get_files_at("user://"):
		if datei.begins_with(pfad.get_file() + ".") and datei.contains("sicherung"):
			liste.append(datei)
	return liste


func _test_sicherungskopie() -> void:
	print("Sicherungskopie vor dem ersten Überschreiben:")
	if not _benutzerordner_umgeleitet():
		print("  ÜBERSPRUNGEN: echter Benutzerordner — nur über tests-laufen.ps1, damit kein Slot überschrieben wird")
		return
	var waechter := FehlerWaechter.anmelden()
	for slot in range(1, SaveManager.SLOT_COUNT + 1):
		var pfad := SaveManager.path_for_slot(slot)
		_slot_raeumen(pfad)
		var fixture := V1_SLOT1 if slot == 1 else V2_SLOT3
		var text := _lies_roh(FIXTURES % fixture)
		var alt := _fixture(fixture)
		if alt.is_empty():
			continue
		_schreibe_roh(pfad, text)
		var kopie := "%s.v%d.sicherung" % [pfad, int(alt["version"])]
		var neu := StandMigration.migrieren(alt)
		neu.erase("_migration")
		_check(SaveManager.save(neu, pfad) and _lies_roh(kopie) == text,
			"Slot %d: der alte Stand liegt unverändert als %s" % [slot, kopie.get_file()])
		neu["gold"] = 1
		_check(SaveManager.save(neu, pfad) and SaveManager.save(neu, pfad) and _lies_roh(kopie) == text
			and _sicherungen(pfad).size() == 1, "Slot %d: weitere Speicherungen legen keine zweite an" % slot)
		SaveManager.delete_save(pfad)
		_check(_lies_roh(kopie) == text, "Slot %d: Löschen lässt sie liegen" % slot)
		_slot_raeumen(pfad)
	var dev_pfad := SaveManager.path_for_slot(99)
	for pfad: String in [dev_pfad, TEST_PFAD]:
		_slot_raeumen(pfad)
		_schreibe_roh(pfad, _lies_roh(FIXTURES % V2_SLOT3))
		_check(SaveManager.save({"version": 3, "gold": 1, "party": []}, pfad) and _sicherungen(pfad).is_empty(),
			"%s: keine Sicherungskopie" % pfad.get_file())
		_slot_raeumen(pfad)
	failures += waechter.fehler_melden()

	# Scheitert die Kopie (hier: ein Ordner gleichen Namens), wird nicht
	# geschrieben. Ohne Wächter: Die Engine darf den Fehlschlag melden.
	var letzter_slot := SaveManager.path_for_slot(SaveManager.SLOT_COUNT)
	var inhalt := _lies_roh(FIXTURES % V2_SLOT3)
	var sperre := letzter_slot + ".v2.sicherung"
	_schreibe_roh(letzter_slot, inhalt)
	DirAccess.make_dir_absolute(sperre)
	_check(not SaveManager.save({"version": 3, "gold": 1, "party": []}, letzter_slot) and _lies_roh(letzter_slot) == inhalt,
		"ohne Sicherungskopie bleibt der alte Stand unangetastet")
	DirAccess.remove_absolute(sperre)
	_slot_raeumen(letzter_slot)
