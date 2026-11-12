extends SceneTree
## Headless-Selbsttest für Lauf-Bilanz, Chronik, Bestiarium-Stufen,
## Rüstungsfarben und die Zahl abholbarer Belohnungen (Stadt-Knopf):
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/fortschritt_selftest.gd
## Schreibt nichts auf die Platte (nur to_save_dict/apply_save_dict).

var failures := 0


func _init() -> void:
	var waechter := FehlerWaechter.anmelden()
	_test_bilanz()
	_test_bilanz_alter_stand()
	_test_spielzeit_kampftempo()
	_test_letzter_lauf()
	_test_chronik()
	_test_chronik_alter_stand()
	_test_bestiarium_stufen()
	_test_farben()
	_test_abholbar()
	_test_speicher_rundweg()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Fortschritts-Tests bestanden")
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


func _state() -> Node:
	return load("res://autoload/game_state.gd").new()


func _test_bilanz() -> void:
	print("Lauf-Bilanz:")
	var state := _state()
	state.bilanz_add("gold", 50)
	_check(not state.current_run.has("bilanz") and state.chronik_wert("gold") == 50,
		"ohne Lauf: keine Bilanz, verdientes Gold zählt nur in der Chronik")
	state.spielzeit_s = 600.0
	state.start_run(CardFactory.make_starter_card())
	var bilanz: Dictionary = state.current_run["bilanz"]
	_check(not bilanz["teilweise"] and is_equal_approx(float(bilanz["start_s"]), 600.0),
		"start_run legt eine volle Bilanz an (Startzeit 600 s)")
	state.bilanz_add("gold", 120)
	state.bilanz_add("gold", 30)
	state.bilanz_add("xp", 400)
	state.bilanz_add("kaempfe")
	state.bilanz_add("kaempfe")
	state.bilanz_add("level_auf", 0)
	state.bilanz_add("level_auf", 2)
	state.bilanz_add("materialien", 3)
	state.bilanz_item(Enums.Rarity.EPIC)
	state.bilanz_item(Enums.Rarity.RARE)
	state.bilanz_item(Enums.Rarity.RARE)
	state.medaille(2)
	_check(int(bilanz["gold"]) == 150 and int(bilanz["xp"]) == 400 and int(bilanz["kaempfe"]) == 2
		and int(bilanz["level_auf"]) == 2 and int(bilanz["materialien"]) == 3 and int(bilanz["medaillen"]) == 2,
		"Gold, XP, Kämpfe, Level-Aufstiege, Materialien und Medaillen werden summiert")
	_check(int(bilanz["items"][Enums.Rarity.RARE]) == 2 and int(bilanz["items"][Enums.Rarity.EPIC]) == 1,
		"Items nach Seltenheit gezählt")
	_check(state.chronik_wert("gold") == 200, "Chronik: Gold über alle Läufe (200)")
	Loc.set_language("de")
	var zeilen: Array[String] = state.bilanz_zeilen(bilanz, 600.0 + 23 * 60.0)
	var text := "\n".join(zeilen)
	_check(text.contains("Kämpfe 2") and text.contains("+400 XP") and text.contains("+150 Gold"),
		"Zeile 1: Kämpfe, XP, Gold (%s)" % zeilen[0])
	_check(text.contains("1 Episch") and text.contains("2 Selten") and text.find("Episch") < text.find("Selten"),
		"Zeile 2: Items, die seltensten zuerst (%s)" % zeilen[1])
	_check(text.contains("+2 Mini-Medaillen") and text.contains("2 Level-Aufstiege") and text.contains("23 Min."),
		"Zeile 3: Medaillen, Aufstiege, Dauer (%s)" % zeilen[2])
	Loc.set_language("en")
	_check("\n".join(state.bilanz_zeilen(bilanz, 600.0)).contains("Battles 2"), "auch auf Englisch")
	Loc.set_language("de")
	_check(state.bilanz_zeilen({}, 0.0).is_empty(), "leere Bilanz: keine Zeilen")
	state.clear_run()
	state.bilanz_item(Enums.Rarity.EPIC)  # ohne Lauf: kein Absturz
	state.free()


func _test_bilanz_alter_stand() -> void:
	print("Bilanz und alte Spielstände:")
	var state := _state()
	state.start_run(CardFactory.make_starter_card())
	var daten: Dictionary = state.to_save_dict()
	(daten["current_run"] as Dictionary).erase("bilanz")
	var alt := _state()
	alt.spielzeit_s = 100.0
	alt.apply_save_dict(daten)
	var bilanz: Dictionary = alt.current_run.get("bilanz", {})
	_check(not bilanz.is_empty() and bilanz["teilweise"] == true and int(bilanz["gold"]) == 0,
		"laufender Lauf ohne Bilanz-Daten: Teil-Bilanz ab jetzt, kein Absturz")
	_check("\n".join(alt.bilanz_zeilen(bilanz, alt.spielzeit_s)).contains("unvollständig"),
		"Teil-Bilanz wird als unvollständig ausgewiesen")
	# Ganz ohne Bilanz-Schlüssel im Lauf (z. B. Co-op-Lauf von außen): legt sie bei Bedarf an.
	alt.current_run.erase("bilanz")
	alt.bilanz_add("gold", 5)
	_check(int(alt.current_run["bilanz"]["gold"]) == 5, "fehlende Bilanz wird beim ersten Zählen angelegt")
	state.free()
	alt.free()


## Godot skaliert das delta von _process mit Engine.time_scale (Kampftempo
## bis 3×). Spielzeit und Bilanz-Minuten zählen trotzdem echte Sekunden.
func _test_spielzeit_kampftempo() -> void:
	print("Spielzeit bei Kampftempo:")
	var state := _state()
	state.start_run(CardFactory.make_starter_card())
	Engine.time_scale = 3.0
	for i in 23 * 60:
		state._process(3.0)  # eine echte Sekunde bei 3×
	_check(is_equal_approx(state.spielzeit_s, 23 * 60.0),
		"23 echte Minuten bei 3×: Spielzeit %.0f s (nicht das Dreifache)" % state.spielzeit_s)
	Loc.set_language("de")
	var zeilen: Array[String] = state.bilanz_zeilen(state.current_run["bilanz"], state.spielzeit_s)
	_check("\n".join(zeilen).contains("23 Min."), "Bilanz nennt die echte Dauer (%s)" % zeilen[2])
	Engine.time_scale = 1.0
	state._process(0.5)
	_check(is_equal_approx(state.spielzeit_s, 23 * 60.0 + 0.5), "bei 1× unverändert: delta zählt voll")
	Engine.time_scale = 0.0
	state._process(0.0)
	_check(is_equal_approx(state.spielzeit_s, 23 * 60.0 + 0.5), "angehaltene Zeit: nichts zählt, keine Division durch 0")
	Engine.time_scale = 1.0
	state.free()


## Der beendete Lauf bleibt als „letzter Lauf“ stehen (Niederlage, Rückkehr
## nach dem Boss, Verlassen des Dungeons) und übersteht das Speichern; die
## Zeilen dazu sind sachlich und zweisprachig. Eine Serie nennen sie mit.
func _test_letzter_lauf() -> void:
	print("Letzter Lauf:")
	Loc.set_language("de")
	var state := _state()
	state.party = TestContent.make_party()
	_check(state.letzter_lauf.is_empty() and state.lauf_zeilen(state.letzter_lauf).is_empty()
		and state.lauf_stand().is_empty(), "frischer Stand: kein letzter Lauf, keine Zeilen")
	_check(not state.to_save_dict().has("letzter_lauf"), "ohne beendeten Lauf fehlt der Schlüssel im Spielstand")
	state.clear_run()
	_check(state.letzter_lauf.is_empty(), "clear_run ohne Lauf merkt nichts")

	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var karte := CardFactory.make_card(3, rng)
	state.cards.append(karte)
	state.spielzeit_s = 100.0
	state.start_run(karte, 3)
	state.current_run["floor"] = 4
	state.bilanz_add("gold", 70)
	state.bilanz_add("kaempfe")
	state.bilanz_item(Enums.Rarity.RARE)
	state.spielzeit_s = 100.0 + 12 * 60.0
	var zeilen: Array[String] = state.lauf_zeilen(state.lauf_stand())
	_check(zeilen.size() >= 5 and zeilen[0] == "%s (Stufe %d)" % [karte.display_name, karte.tier]
		and zeilen[1] == "Erreicht: Ebene 5", "laufender Lauf: Karte mit Stufe, erreichte Ebene (%s | %s)"
		% [zeilen[0] if zeilen.size() > 0 else "", zeilen[1] if zeilen.size() > 1 else ""])
	_check("\n".join(zeilen).contains("+70 Gold") and "\n".join(zeilen).contains("12 Min."),
		"darunter die Bilanz mit Dauer")

	# Niederlage: was bleibt, wo die Karte wieder beginnt, dass die Stadt heilt.
	karte.fortschritt_ebene = 3
	var niederlage: Array[String] = state.niederlage_zeilen()
	_check(niederlage.size() >= 3 and niederlage[0] == "Der Lauf endet. XP, Beute und die Karte bleiben."
		and niederlage[1] == "Wiedereinstieg ab Ebene 4." and niederlage[2] == "Die Party wird geheilt.",
		"Niederlage: drei sachliche Zeilen %s" % [niederlage.slice(0, 3)])
	_check(niederlage.has("Erreicht: Ebene 5") and "\n".join(niederlage).contains("+70 Gold"),
		"Niederlage: danach erreichte Ebene und Bilanz")
	karte.fortschritt_ebene = 0
	_check(not "\n".join(state.niederlage_zeilen()).contains("Wiedereinstieg"),
		"ohne gesicherten Fortschritt: keine Zeile zum Wiedereinstieg")
	karte.fortschritt_ebene = 3
	state.cards.erase(karte)
	_check(not "\n".join(state.niederlage_zeilen()).contains("Wiedereinstieg"),
		"Karte nicht im Lager (Streifzug): keine Zeile zum Wiedereinstieg")
	_check(state.niederlage_zeilen()[0] == "Der Lauf endet. XP und Beute bleiben.",
		"Karte nicht im Lager: die Karte bleibt nicht („%s“)" % state.niederlage_zeilen()[0])
	state.cards.append(karte)
	state.coop_guest_run = true
	var als_gast := "\n".join(state.niederlage_zeilen())
	_check(not als_gast.contains("Wiedereinstieg") and not als_gast.contains("Erreicht")
		and als_gast.contains("Die Party wird geheilt."),
		"Co-op-Gast: weder Wiedereinstieg noch fremde Bilanz")
	_check(state.niederlage_zeilen()[0] == "Der Lauf endet. XP und Beute bleiben.",
		"Co-op-Gast: die Karte des Hosts bleibt ihm nicht („%s“)" % state.niederlage_zeilen()[0])
	state.coop_guest_run = false
	Loc.set_language("en")
	state.cards.erase(karte)
	_check(state.niederlage_zeilen()[0] == "The run ends. XP and loot are kept.", "ohne Lagerkarte auch auf Englisch")
	state.cards.append(karte)
	Loc.set_language("de")
	Loc.set_language("en")
	_check(state.niederlage_zeilen()[1] == "Re-entry from floor 4."
		and state.niederlage_zeilen().has("Reached: floor 5"), "Niederlage-Zeilen auch auf Englisch")
	Loc.set_language("de")

	# Serie: Niederlage und Verlassen nennen ihr Ende, vor der Zeile zur Heilung.
	state.current_run["serie"] = 2
	var mit_serie: Array[String] = state.lauf_ende_zeilen()
	var erwartet: Array[String] = ["Der Lauf endet. XP, Beute und die Karte bleiben.", "Wiedereinstieg ab Ebene 4.",
		"Serie 2 endet.", "Die Party wird geheilt."]
	_check(mit_serie == erwartet, "Ende des Laufs mit Serie 2: %s" % [mit_serie])
	_check(state.niederlage_zeilen().has("Serie 2 endet.")
		and state.niederlage_zeilen().has("Erreicht: Ebene 5  ·  Serie 2"),
		"Niederlage nennt das Ende der Serie und die Serie am Stand")
	Loc.set_language("en")
	_check(state.lauf_ende_zeilen().has("Streak 2 ends.") and state.niederlage_zeilen().has("Reached: floor 5  ·  streak 2"),
		"Serie auch auf Englisch")
	Loc.set_language("de")
	state.coop_guest_run = true
	_check(not "
".join(state.lauf_ende_zeilen()).contains("Serie") and state.serie() == 0 and state.serie_gespeichert() == 0,
		"Co-op-Gast: der Lauf des Hosts trägt keine eigene Serie")
	state.coop_guest_run = false
	_check(state.serie() == 2, "danach gilt die eigene Serie wieder")
	state.current_run["serie"] = 0
	_check(not "
".join(state.niederlage_zeilen()).contains("Serie"), "Serie 0: keine Zeile zur Serie")

	var held: Combatant = state.party[0]
	held.hp = 1
	state.clear_run(state.AUSGANG_NIEDERLAGE)
	var letzter: Dictionary = state.letzter_lauf
	_check(state.current_run.is_empty() and held.hp == held.max_hp, "clear_run beendet den Lauf und heilt")
	_check(String(letzter.get("ausgang", "")) == "niederlage" and int(letzter.get("ebene", 0)) == 5
		and int(letzter.get("stufe", 0)) == karte.tier, "letzter Lauf: Niederlage auf Ebene 5 gemerkt")
	state.spielzeit_s += 3600.0  # Stunden später in der Stadt
	zeilen = state.lauf_zeilen(state.letzter_lauf)
	_check(zeilen.size() >= 5 and zeilen[1] == "Erreicht: Ebene 5  ·  Niederlage"
		and "\n".join(zeilen).contains("+70 Gold") and "\n".join(zeilen).contains("12 Min."),
		"letzter Lauf: Ausgang, Bilanz und die Dauer bis zum Ende (%s)" % [zeilen])

	# Über JSON wie die echte Datei; die Karte heißt danach in jeder Sprache richtig.
	var daten: Dictionary = JSON.parse_string(JSON.stringify(state.to_save_dict()))
	var neu := _state()
	neu.apply_save_dict(daten)
	_check(neu.lauf_zeilen(neu.letzter_lauf) == zeilen and typeof(neu.letzter_lauf.get("ebene")) == TYPE_INT,
		"letzter Lauf übersteht den JSON-Rundweg (%s)" % [neu.lauf_zeilen(neu.letzter_lauf)])
	Loc.set_language("en")
	var englisch: Array[String] = neu.lauf_zeilen(neu.letzter_lauf)
	_check(englisch[0] == "%s (tier %d)" % [karte.display_name, karte.tier]
		and englisch[1] == "Reached: floor 5  ·  defeat", "auf Englisch mit englischem Kartennamen (%s)" % [englisch.slice(0, 2)])
	Loc.set_language("de")
	daten.erase("letzter_lauf")
	neu.apply_save_dict(daten)
	_check(neu.letzter_lauf.is_empty(), "alter Spielstand ohne den Schlüssel: kein letzter Lauf, kein Absturz")

	# Ausgang ohne Angabe: Boss der Ebene besiegt (Rastlager » Stadt) oder vorher beendet.
	state.start_run(karte)
	state.current_run["floor"] = 2
	state.current_run["boss_defeated"] = true
	state.clear_run()
	_check(String(state.letzter_lauf["ausgang"]) == "sieg"
		and state.lauf_zeilen(state.letzter_lauf)[1] == "Erreicht: Ebene 3  ·  Boss besiegt",
		"Rückkehr nach dem Bosssieg (%s)" % state.lauf_zeilen(state.letzter_lauf)[1])
	state.start_run(karte)
	state.current_run["floor"] = 1
	state.clear_run()
	_check(String(state.letzter_lauf["ausgang"]) == "abbruch"
		and state.lauf_zeilen(state.letzter_lauf)[1] == "Erreicht: Ebene 2  ·  beendet",
		"vorher beendet (%s)" % state.lauf_zeilen(state.letzter_lauf)[1])
	# Dungeon verlassen (Esc) mit Serie: Ausgang „beendet“, der letzte Lauf
	# nennt die Serie, auch nach dem JSON-Rundweg.
	state.start_run(karte, 3)
	state.current_run["serie"] = 3
	held.hp = 1
	state.clear_run(state.AUSGANG_ABBRUCH)
	_check(state.current_run.is_empty() and held.hp == held.max_hp and String(state.letzter_lauf["ausgang"]) == "abbruch"
		and state.lauf_zeilen(state.letzter_lauf)[1] == "Erreicht: Ebene 4  ·  beendet  ·  Serie 3",
		"Dungeon verlassen: Lauf beendet, Party geheilt (%s)" % state.lauf_zeilen(state.letzter_lauf)[1])
	neu.apply_save_dict(JSON.parse_string(JSON.stringify(state.to_save_dict())))
	_check(typeof(neu.letzter_lauf.get("serie")) == TYPE_INT and int(neu.letzter_lauf["serie"]) == 3
		and neu.lauf_zeilen(neu.letzter_lauf) == state.lauf_zeilen(state.letzter_lauf),
		"letzter Lauf mit Serie übersteht den JSON-Rundweg")
	# Sicherung: Startet doch eine Karte, während ein Lauf läuft, wird er gemerkt.
	state.start_run(karte)
	state.current_run["floor"] = 7
	state.bilanz_add("xp", 33)
	state.start_run(CardFactory.make_starter_card())
	_check(int(state.letzter_lauf["ebene"]) == 8 and String(state.letzter_lauf["ausgang"]) == "abbruch"
		and int(state.letzter_lauf["bilanz"]["xp"]) == 33 and int(state.current_run["floor"]) == 0,
		"verworfener Lauf wird gemerkt, der neue läuft")
	# Co-op-Gast: der Lauf des Hosts ist nicht der eigene.
	state.koop_lauf_beginnen({"card": CardFactory.make_starter_card(), "floor": 9, "boss_defeated": true})
	state.clear_run()
	_check(int(state.letzter_lauf["ebene"]) == 8 and int(state.current_run.get("floor", -1)) == 0,
		"Gast verlässt die Karte des Hosts: letzter Lauf unverändert, eigener Lauf zurück")
	state.reset_to_new_game()
	_check(state.letzter_lauf.is_empty(), "neues Spiel: kein letzter Lauf")
	state.free()
	neu.free()


func _test_chronik() -> void:
	print("Chronik-Zähler:")
	var state := _state()
	var karte := CardFactory.make_starter_card()
	karte.tier = 7
	state.chronik_dungeon(karte)
	karte.tier = 4
	state.chronik_dungeon(karte)
	state.chronik_add("kaempfe", 3)
	state.chronik_add("helden_gefallen")
	state.chronik_add("wiedergeburten")
	_check(state.chronik_wert("dungeons") == 2 and state.chronik_wert("bosse") == 2,
		"Dungeons und Bosse zählen je Abschluss")
	_check(state.chronik_wert("hoechste_stufe") == 7, "höchste Kartenstufe bleibt das Maximum (7)")
	_check(state.chronik_wert("kaempfe") == 3 and state.chronik_wert("helden_gefallen") == 1
		and state.chronik_wert("wiedergeburten") == 1 and state.chronik_wert("unbekannt") == 0,
		"Kämpfe, gefallene Helden, Wiedergeburten; Unbekanntes = 0")
	var eintraege := LexiconLibrary.chronik_entries(state)
	var alles := ""
	for eintrag in eintraege:
		alles += String(eintrag["title"]) + "\n" + String(eintrag["body"]) + "\n"
	_check(alles.contains("Abgeschlossene Dungeons:[/b] 2") and alles.contains("Kartenstufe:[/b] 7")
		and alles.contains("Gefallene Helden:[/b] 1"), "Lexikon-Kategorie Chronik zeigt die Zahlen")
	_check(LexiconLibrary.chronik_entries(null).size() == eintraege.size(), "ohne Spielstand: alles 0, kein Absturz")
	var gefunden := false
	for kategorie in LexiconLibrary.categories():
		gefunden = gefunden or kategorie["id"] == &"chronik"
	_check(gefunden, "Chronik ist eine Lexikon-Kategorie")
	state.free()


func _test_chronik_alter_stand() -> void:
	print("Chronik aus alten Spielständen:")
	var state := _state()
	var a := CardFactory.make_starter_card()
	a.tier = 9
	a.times_completed = 3
	var b := CardFactory.make_starter_card()
	b.tier = 12
	var c := CardFactory.make_starter_card()
	c.tier = 5
	c.times_completed = 1
	state.cards.append(a)
	state.cards.append(b)
	state.card_archive.append(c)
	state.party = TestContent.make_party()
	state.party[0].rebirths = 2
	var daten: Dictionary = state.to_save_dict()
	daten.erase("chronik")
	var alt := _state()
	alt.apply_save_dict(daten)
	_check(alt.chronik_wert("dungeons") == 4 and alt.chronik_wert("bosse") == 4,
		"Abschlüsse aus den vorhandenen Karten (4)")
	_check(alt.chronik_wert("hoechste_stufe") == 9, "höchste abgeschlossene Stufe 9 (die 12 ist nicht abgeschlossen)")
	_check(alt.chronik_wert("wiedergeburten") == 2 and alt.chronik_wert("helden_gefallen") == 0,
		"Wiedergeburten aus den Helden, gefallene Helden starten bei 0")
	state.free()
	alt.free()


func _test_bestiarium_stufen() -> void:
	print("Bestiarium-Stufen:")
	var gesamt := BestiariumStufen.grundtypen()
	_check(BestiariumStufen.schwelle(0) == 5 and BestiariumStufen.schwelle(1) == 10,
		"alle 5 Grundtypen eine Stufe")
	_check(BestiariumStufen.schwelle(BestiariumStufen.anzahl() - 1) == gesamt
		and BestiariumStufen.schwelle(BestiariumStufen.anzahl() - 2) < gesamt,
		"die letzte Stufe gilt für alle %d Grundtypen (%d Stufen)" % [gesamt, BestiariumStufen.anzahl()])
	var state := _state()
	state.party = TestContent.make_party()
	var archetypen := EnemyLibrary.all_archetypes()
	for i in 4:
		state.record_kill(archetypen[i].id)
		state.record_kill(archetypen[i].id)  # mehrfach zählt einmal
	_check(state.entdeckte_grundtypen() == 4, "entdeckt = Grundtypen mit mindestens einem Kill (4)")
	_check(BestiariumStufen.abholen(state).is_empty() and state.bestiarium_stufen == 0,
		"4 entdeckt: Stufe 1 noch nicht abholbar")
	state.record_kill(archetypen[4].id)
	var medaillen_vorher: int = state.medaillen_gesamt
	var text := BestiariumStufen.abholen(state)
	_check(not text.is_empty() and state.bestiarium_stufen == 1 and state.medaillen_gesamt == medaillen_vorher + 1,
		"Stufe 1: 1 Mini-Medaille (%s)" % text)
	_check(state.farben_frei.size() == 1 and state.farben_frei[0] == FigurenBau.SONDER_FARBEN[0][0],
		"Stufe 1 schaltet die erste Rüstungsfarbe frei")
	_check(BestiariumStufen.abholen(state).is_empty(), "jede Stufe nur einmal")
	for i in range(5, 10):
		state.record_kill(archetypen[i].id)
	var gold_vorher: int = state.gold
	var level: int = state.average_party_level()
	BestiariumStufen.abholen(state)
	_check(state.gold == gold_vorher + BestiariumStufen.gold_betrag(1, level) and state.gold > gold_vorher,
		"Stufe 2: Gold nach Party-Level (+%d)" % (state.gold - gold_vorher))
	_check(BestiariumStufen.gold_betrag(1, 30) > BestiariumStufen.gold_betrag(1, 5),
		"Gold-Belohnung skaliert mit dem Level")
	for archetyp in archetypen:
		state.record_kill(archetyp.id)
	var stufen := 0
	while not BestiariumStufen.abholen(state).is_empty():
		stufen += 1
	_check(state.bestiarium_stufen == BestiariumStufen.anzahl() and stufen == BestiariumStufen.anzahl() - 2,
		"alle entdeckt: die übrigen %d Stufen nacheinander abholbar" % stufen)
	_check(state.farben_frei.size() == mini(BestiariumStufen.anzahl(), FigurenBau.SONDER_FARBEN.size()),
		"je Stufe eine neue Farbe (%d)" % state.farben_frei.size())
	_check(not BestiariumStufen.abholbar(gesamt, BestiariumStufen.anzahl()), "nach der letzten Stufe ist Schluss")
	state.free()


func _test_farben() -> void:
	print("Rüstungsfarben:")
	var gesamt_ok := true
	for eintrag in FigurenBau.SONDER_FARBEN:
		if not Stil3D.PAL.has(String(eintrag[0])):
			gesamt_ok = false
	_check(gesamt_ok, "jede Sonderfarbe steht in der Hauspalette (STIL-3D)")
	_check(FigurenBau.farb_tiles().size() == SpriteLib.HERO_PORTRAITS.size(),
		"ohne Freischaltung nur die Grundfarben")
	var frei: Array = [FigurenBau.SONDER_FARBEN[2][0], FigurenBau.SONDER_FARBEN[0][0]]
	var tiles := FigurenBau.farb_tiles(frei)
	_check(tiles.size() == SpriteLib.HERO_PORTRAITS.size() + 2
		and tiles[-2] == FigurenBau.SONDER_FARBE_BASIS and tiles[-1] == FigurenBau.SONDER_FARBE_BASIS + 2,
		"freigeschaltete Farben hängen in Stufen-Reihenfolge an")
	var sonder := FigurenBau.held_farbe_aus(FigurenBau.SONDER_FARBE_BASIS + 1, "Edda")
	_check(sonder.is_equal_approx(Stil3D.farbe(String(FigurenBau.SONDER_FARBEN[1][0]))),
		"portrait_tile einer Sonderfarbe ergibt diese Rüstungsfarbe")
	_check(FigurenBau.held_farbe_aus(SpriteLib.HERO_PORTRAITS[0], "Edda").is_equal_approx(Stil3D.farbe("ruestung")),
		"Grundfarben unverändert")
	_check(FigurenBau.held_farbe_aus(-1, "Edda").is_equal_approx(FigurenBau.held_farbe("Edda")),
		"ohne Wahl weiter nach Namen")
	Loc.set_language("en")
	_check(FigurenBau.farb_name(FigurenBau.SONDER_FARBE_BASIS + 1) == "Emerald", "Farbname auf Englisch")
	Loc.set_language("de")
	_check(FigurenBau.farb_name(FigurenBau.SONDER_FARBE_BASIS + 1) == "Smaragd", "… und auf Deutsch")


func _test_abholbar() -> void:
	print("Abholbare Belohnungen (Stadt-Knopf):")
	var state := _state()
	_check(state.abholbar_anzahl() == 0, "frischer Stand: nichts abholbar")
	state.merchant_orders = [{"type": "hunt", "count": 5, "progress": 5, "reward": {"kind": "gold", "gold": 10}},
		{"type": "hunt", "count": 5, "progress": 2, "reward": {"kind": "gold", "gold": 10}}] as Array[Dictionary]
	_check(state.abholbar_anzahl() == 1, "ein erfüllter Auftrag zählt (1)")
	state.medaille(10)
	_check(state.abholbar_anzahl() == 3, "+ zwei erreichte Medaillen-Stufen (5, 10) = 3")
	for i in 5:
		state.record_kill(EnemyLibrary.all_archetypes()[i].id)
	_check(state.abholbar_anzahl() == 4, "+ eine Bestiarium-Stufe = 4")
	MedaillenStufen.abholen(state)
	_check(state.abholbar_anzahl() == 3, "nach dem Abholen zählt es nicht mehr")
	state.free()
	# Text des Stadt-Knopfs: ohne Abholbares der alte Wortlaut, sonst die Zahl.
	var menue: GDScript = load("res://autoload/game_state.gd")
	Loc.set_language("de")
	_check(menue.stadt_text(0) == "Stadt  —  Taverne · Händler · Schmiede", "Stadt-Knopf ohne Zahl")
	_check(menue.stadt_text(3) == "Stadt  —  Taverne · Händler (3 abgebbar) · Schmiede",
		"Stadt-Knopf mit Zahl (%s)" % menue.stadt_text(3))
	Loc.set_language("en")
	_check(menue.stadt_text(2) == "Town  —  tavern · merchant (2 to claim) · smithy",
		"Stadt-Knopf auf Englisch (%s)" % menue.stadt_text(2))
	Loc.set_language("de")


func _test_speicher_rundweg() -> void:
	print("Speicher-Rundweg:")
	var state := _state()
	state.party = TestContent.make_party()
	state.bestiarium_stufen = 3
	state.farben_frei.append(&"smaragd")
	state.farben_frei.append(&"obsidian")
	state.chronik_add("bosse", 7)
	state.chronik_add("helden_gefallen", 2)
	state.spielzeit_s = 50.0
	state.start_run(CardFactory.make_starter_card())
	state.bilanz_add("gold", 99)
	state.bilanz_item(Enums.Rarity.LEGENDARY)
	# Über JSON wie die echte Datei (Schlüssel werden zu Strings).
	var daten: Dictionary = JSON.parse_string(JSON.stringify(state.to_save_dict()))
	var neu := _state()
	neu.apply_save_dict(daten)
	_check(neu.bestiarium_stufen == 3 and Array(neu.farben_frei) == [&"smaragd", &"obsidian"],
		"Bestiarium-Stufen und freigeschaltete Farben überstehen den Rundweg")
	_check(neu.chronik_wert("bosse") == 7 and neu.chronik_wert("helden_gefallen") == 2,
		"Chronik übersteht den Rundweg")
	var bilanz: Dictionary = neu.current_run["bilanz"]
	_check(int(bilanz["gold"]) == 99 and int(bilanz["items"].get(Enums.Rarity.LEGENDARY, 0)) == 1
		and not bilanz["teilweise"] and is_equal_approx(float(bilanz["start_s"]), 50.0),
		"Lauf-Bilanz übersteht den Rundweg (Items nach Seltenheit, Startzeit)")
	var alt := daten.duplicate(true)
	for schluessel in ["bestiarium_stufen", "farben_frei", "chronik"]:
		alt.erase(schluessel)
	neu.apply_save_dict(alt)
	_check(neu.bestiarium_stufen == 0 and neu.farben_frei.is_empty() and neu.chronik_wert("bosse") == 0,
		"alter Spielstand ohne neue Schlüssel: Startwerte, kein Absturz")
	neu.reset_to_new_game()
	_check(neu.chronik.is_empty() and neu.farben_frei.is_empty(), "neues Spiel setzt alles zurück")
	state.free()
	neu.free()
