extends SceneTree
## Headless-Selbsttest des endlosen Haupt-Dungeons (2026-12-21): feste Welt
## (gleiche Ebene bei jedem Aufruf und jedem Spielstand), Rhythmus der Bosse,
## Stufen-Kurve, Biom-Blöcke, jede Ebene begehbar, Portale verändern die Ebene
## nicht, Tiefe (Licht, Kampfregel), Einstieg, Echo, kleiner Spielstand,
## Rastlager und Serie.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/tiefe_selftest.gd
##
## Speichern ist gesperrt (GameState.slot_gesperrt), Wegwerf-Slot 99.

## Prüfsumme der Welt (HauptDungeon.pruefsumme). Weicht sie ab, hat sich der
## Haupt-Dungeon ALLER Spieler geändert. War das Absicht (Kurve, Generator,
## WeltHash …): neuen Wert eintragen und Net.PROTOCOL_VERSION erhöhen, sonst
## stehen Host und Gast auf verschiedenen Ebenen.
const PRUEFSUMME_SOLL := 564018420
## Dieselbe Frage gründlicher: alle Ebenen aus _test_begehbar samt Karte und
## Boss. Die Prüfsumme oben kennt nur 15 Ebenen, eine Regel für einzelne Ebenen
## (etwa die Schatzebenen) rutscht ihr durch.
const WELT_SOLL := 3198435257
## Gegnergruppen der Ebenen 1 bis 15 (ein Wert je Ebene): Grundtyp, Variante,
## Element, Stufe, Rolle und Merkmale jedes Gegners, ohne Kampfwerte. Beide
## Summen oben kennen nur Ort und ID der Gruppen: Neue Rollen oder eine andere
## Gegnerliste ändern die Welt aller Spieler, ohne dort aufzufallen.
const GRUPPEN_SOLL := [2158689970, 142542458, 1249945926, 4253329141, 4097745249, 3356742642, 1362873936, 2672224565,
	1406484117, 2079267748, 1662255769, 87521110, 3910064249, 3639999995, 2287868606]

## So viele Ebenen ab Ebene 1 baut _welt_ablaufen, dazu die tiefen.
const ABLAUF_EBENEN := 300
const TIEFE_EBENEN := [499, 500, 999, 1000, 2999, 3000, 9998, 30001, 100000]

var failures := 0


func _initialize() -> void:
	await process_frame
	var waechter := FehlerWaechter.anmelden()
	_test_welt_hash()
	_test_rhythmus()
	_test_kurve()
	_test_biome()
	_test_karten()
	_test_einstiegsebenen()
	_test_vorgaben()
	_test_pruefsumme()
	_test_begehbar()
	_test_gruppen()
	_test_gegnerstufe()
	_test_grosser_boss()
	_test_truhen()
	_test_tiefe()
	_test_ereignisse()
	_test_portale()
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs != null:
		gs.slot_gesperrt = true
		SaveManager.active_slot = 99
		var party_vorher: Array[Combatant] = gs.party
		_test_unabhaengig(gs)
		await _test_spielzeit(gs)
		_test_einstieg(gs)
		_test_lauf(gs)
		_test_echo(gs)
		gs.boss_wahlen.clear()  # nur Läufe und Rastlager, ohne die Wahl davor
		_test_alte_laeufe(gs)
		await _test_laeufe_version_3(gs)
		await _test_rastlager(gs)
		await _test_serie(gs)
		gs.clear_run()
		gs.party = party_vorher
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Tests des Haupt-Dungeons bestanden")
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


func _bilder(anzahl: int) -> void:
	for i in anzahl:
		await process_frame


## Fenster mit Kopfzone (Bildschirm.fenster_titel): Zeilenabstand der Seite
## unter jedem Titel. Die Kopfzone ragt in diesen Abstand, er muss der des
## Themes sein (UiTheme.FENSTER_ABSTAND).
func _kopf_abstaende(fenster: Node) -> Array[int]:
	var abstaende: Array[int] = []
	for knoten in fenster.find_children("*", "Label", true, false):
		var kopf := (knoten as Label).get_theme_stylebox("normal") as StyleBoxTexture
		if kopf != null and kopf.expand_margin_bottom > 0.0 and knoten.get_parent() is VBoxContainer:
			abstaende.append((knoten.get_parent() as VBoxContainer).get_theme_constant("separation"))
	return abstaende


func _rng(seed_wert: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_wert
	return rng


func _knopf_mit(wurzel: Node, anfang: Array) -> Button:
	for knoten in wurzel.find_children("*", "Button", true, false):
		var knopf := knoten as Button
		if knopf.is_queued_for_deletion() or not knopf.is_visible_in_tree():
			continue
		for text in anfang:
			if knopf.text.begins_with(text):
				return knopf
	return null


## Texte aller sichtbaren Labels unter `wurzel`, in Baum-Reihenfolge.
func _label_texte(wurzel: Node) -> Array[String]:
	var texte: Array[String] = []
	for knoten in wurzel.find_children("*", "Label", true, false):
		if (knoten as Label).is_visible_in_tree():
			texte.append((knoten as Label).text)
	return texte


## Ebene des Haupt-Dungeons (Index ab 0), run_seed 0 = ohne Portale.
func _ebene(index: int, run_seed := 0) -> DungeonMap:
	return DungeonGenerator.generate(HauptDungeon.karte_fuer(index), index, -1, -1, run_seed)


## Alles, was eine Ebene ausmacht, als Text (zum Vergleichen).
func _abdruck(map: DungeonMap, mit_portal := true) -> String:
	var events: Array = map.events
	if not mit_portal:
		events = events.filter(func(event: Dictionary) -> bool:
			return int(event["type"]) != DungeonGenerator.EventType.PORTAL)
	return str([map.width, map.height, map.cells.hex_encode().md5_text(), map.spawn, map.has_boss,
		map.boss_cell, map.stairs_cell, map.enemies, map.chests, events, map.tresor_cell,
		map.schluessel_id, map.ebenen_art, map.arena_wellen, map.arena_treppe, map.arena_truhe])


## Alles, was die Karte einer Ebene festlegt, dazu Gegnerstufe und Boss.
func _karten_abdruck(index: int) -> String:
	var karte := HauptDungeon.karte_fuer(index)
	return str([karte.to_dict(), karte.stufe_fest, karte.haupt_ebene, karte.tiefen_regel,
		DungeonGenerator.gegner_stufe(karte, index), HauptDungeon.boss_figur_id(index)])


# --- Feste Welt ---------------------------------------------------------------------

## Sollwerte aus einer unabhängigen Rechnung (FNV-1a + fmix32 in Python).
func _test_welt_hash() -> void:
	print("WeltHash:")
	_check(WeltHash.mische([0]) == 517664885 and WeltHash.mische([-1, "tresor"]) == 2574074505
		and WeltHash.mische([20261221, "block", 7]) == 973070273
		and WeltHash.mische([true, "Größe", 1 << 40]) == 4222979473 and WeltHash.text("abc") == 440920331,
		"Sollwerte für Zahl, Text, Umlaut, Wahrheitswert und negative Zahl")
	_check(WeltHash.mische([&"tresor"]) == WeltHash.mische(["tresor"])
		and WeltHash.mische(["ab", "c"]) != WeltHash.mische(["a", "bc"]), "StringName wie String, Grenzen der Teile zählen")


func _test_rhythmus() -> void:
	print("Rhythmus der Ebenen:")
	var bosse := []
	var grosse := []
	for ebene in 61:
		if DungeonGenerator.ist_boss_ebene(HauptDungeon.karte_fuer(ebene), ebene):
			bosse.append(ebene + 1)
		if DungeonGenerator.ist_grosser_boss(ebene):
			grosse.append(ebene + 1)
	_check(bosse == range(3, 62, 3), "Boss auf Ebene 3, 6, 9 … (%s)" % [bosse])
	_check(DungeonGenerator.boss_nummer(2) == 1 and DungeonGenerator.boss_nummer(14) == 5
		and DungeonGenerator.boss_nummer(3) == 0, "Bossnummer: Ebene 3 = 1., Ebene 15 = 5., Ebene 4 keiner")
	_check(grosse == [15, 30, 45, 60], "großer Boss auf Ebene 15, 30, 45, 60 (%s)" % [grosse])
	# Die zehn mit Namen stehen auf den ersten zehn dieser Ebenen, danach keiner.
	var benannt := []
	for ebene in 400:
		if GrosseBosse.auf_karte(HauptDungeon.karte_fuer(ebene), ebene) != &"":
			benannt.append(ebene + 1)
	_check(benannt == range(15, 151, 15), "große Bosse mit Namen auf Ebene 15, 30 … 150 (%s)" % [benannt])
	_check(DungeonGenerator.tiefe(9) == 0 and DungeonGenerator.tiefe(10) == 1 and DungeonGenerator.tiefe(29) == 2,
		"Tiefe: Ebene 1–10 = 0, Ebene 11 = 1, Ebene 30 = 2")
	var boni := []
	for ebene in 7:
		boni.append(DungeonGenerator.tiefen_bonus(ebene))
	_check(boni == [0, 0, 0, 1, 1, 1, 2], "Karten ohne feste Stufe: Gegner +1 alle drei Ebenen (%s)" % [boni])


func _test_kurve() -> void:
	print("Stufen-Kurve:")
	_check(HauptDungeon.stufe(0) == 1 and HauptDungeon.stufe(1) == 1 and HauptDungeon.stufe(2) == 1,
		"Ebene 1 bis 3: Stufe 1")
	var punkte_ok := true
	for punkt: Array in HauptDungeon.KURVE:
		for ebene in 3:
			punkte_ok = punkte_ok and HauptDungeon.stufe(int(punkt[0]) * 3 + ebene) == int(punkt[1])
	_check(punkte_ok, "jeder Punkt der Kurve gilt für alle drei Ebenen seines Abschnitts")
	# Dazwischen linear, gerundet wie roundi.
	var linear := true
	for i in range(1, HauptDungeon.KURVE.size()):
		var a: Array = HauptDungeon.KURVE[i - 1]
		var b: Array = HauptDungeon.KURVE[i]
		for nr in range(int(a[0]), int(b[0]) + 1):
			var soll := roundi(lerpf(a[1], b[1], float(nr - int(a[0])) / (int(b[0]) - int(a[0]))))
			linear = linear and HauptDungeon.stufe_fuer_abschnitt(nr) == soll
	_check(linear, "zwischen den Punkten linear und gerundet")
	var steigt := true
	var groesster := 0
	for b in 1000:
		var schritt := HauptDungeon.stufe_fuer_abschnitt(b + 1) - HauptDungeon.stufe_fuer_abschnitt(b)
		steigt = steigt and schritt >= 0
		groesster = maxi(groesster, schritt)
	_check(steigt and groesster <= 2, "sinkt nie und steigt je Boss um höchstens 2 Stufen (größter Schritt %d)" % groesster)
	var ende: Array = HauptDungeon.KURVE[-1]
	var weiter := HauptDungeon.stufe_fuer_abschnitt(int(ende[0]) + 10 * HauptDungeon.KURVE_JENSEITS_BOSSE_JE_STUFE)
	_check(weiter == int(ende[1]) + 10 and HauptDungeon.stufe(-5) == 1,
		"hinter der Kurve endlos weiter (+1 je %d Bosse)" % HauptDungeon.KURVE_JENSEITS_BOSSE_JE_STUFE)
	# Umkehrung: der tiefste Einstieg, dessen Stufe s nicht übersteigt.
	var umkehr := true
	for s in range(1, int(ende[1]) + 20):
		var ebene := HauptDungeon.ebene_fuer_stufe(s)
		umkehr = umkehr and ebene % 3 == 0 and HauptDungeon.stufe(ebene) <= s and HauptDungeon.stufe(ebene + 3) > s
	_check(umkehr, "ebene_fuer_stufe: Anfang des tiefsten Abschnitts bis zu dieser Stufe")


func _test_biome() -> void:
	print("Biome je Block:")
	var bloecke: Array = []
	var einheitlich := true
	for ebene in 1200:
		var biom := HauptDungeon.biom_fuer(ebene)
		if ebene % HauptDungeon.BLOCK == 0:
			bloecke.append(biom)
		einheitlich = einheitlich and biom == bloecke[-1]
	_check(einheitlich, "je zehn Ebenen ein Biom")
	_check(bloecke.slice(0, 5) == [Enums.Biome.FOREST, Enums.Biome.CAVE, Enums.Biome.RUINS, Enums.Biome.CRYPT,
		Enums.Biome.INFERNAL], "Anfang: Wald, Höhle, Ruinen, Krypta, Höllenschlund (Ebene 41 bis 50)")
	var wechsel := true
	var frei := true
	var gesehen := {}
	var fest := HauptDungeon.BIOME_ANFANG.size()
	for nr in bloecke.size():
		gesehen[bloecke[nr]] = true
		wechsel = wechsel and (nr == 0 or bloecke[nr] != bloecke[nr - 1])
		frei = frei and (nr < fest or HauptDungeon.stufe(nr * HauptDungeon.BLOCK) >= int(CardFactory.BIOME_UNLOCK_TIER.get(bloecke[nr], 1)))
	_check(wechsel, "nie zweimal dasselbe Biom hintereinander (120 Blöcke)")
	_check(frei, "nach dem festen Anfang nur Biome, die auf der Stufe freigeschaltet sind")
	# Auch der feste Anfang braucht Gegner und einen Boss für seine Stufe.
	var besetzt := true
	for nr in fest:
		var stufe := HauptDungeon.stufe(nr * HauptDungeon.BLOCK)
		besetzt = besetzt and not EnemyLibrary.archetypes_for_biome(bloecke[nr], false, stufe).is_empty()
	_check(besetzt, "jedes Biom des Anfangs hat Gegner für die Stufe seines Blocks")
	_check(gesehen.size() == Enums.Biome.size(), "jedes Biom kommt vor (%d von %d)" % [gesehen.size(), Enums.Biome.size()])
	# Die Reihe wächst bei Bedarf: tief zuerst gefragt ergibt dasselbe.
	HauptDungeon._biome.clear()
	_check(HauptDungeon.biom_fuer(1199) == bloecke[119] and HauptDungeon.biom_fuer(505) == bloecke[50],
		"Reihenfolge der Abfragen ist egal")


func _test_karten() -> void:
	print("Ebenen-Karte (Parametersatz):")
	var form_ok := true
	var block_ok := true
	var merkmale_ok := true
	var bekannt := {}
	for ebene in 600:
		var karte := HauptDungeon.karte_fuer(ebene)
		form_ok = form_ok and karte.stufe_fest and karte.haupt_ebene == ebene and karte.portal_ebenen == 0 \
			and karte.card_rarity == Enums.Rarity.COMMON and karte.card_affix_ids.is_empty() \
			and Sonderregeln.regeln(karte) == ([karte.tiefen_regel] if karte.tiefen_regel != &"" else []) \
			and not karte.legendary and karte.times_completed == 0 and not karte.display_name.is_empty()
		var block := HauptDungeon.block(ebene)
		var stand := [karte.seed, karte.biome, karte.name_teile]
		block_ok = block_ok and bekannt.get(block, stand) == stand
		bekannt[block] = stand
		if karte.tier < EnemyFactory.ELITE_AB_STUFE:
			merkmale_ok = merkmale_ok and karte.modifier_ids.is_empty()
	_check(form_ok, "ohne Seltenheit, Affixe, Sonderregel und Echo, mit fester Stufe (600 Ebenen)")
	_check(block_ok, "Seed, Biom und Name gelten für den ganzen Block")
	_check(merkmale_ok, "unter Stufe %d keine Elite-Merkmale" % EnemyFactory.ELITE_AB_STUFE)
	var karte_a := HauptDungeon.karte_fuer(40)
	karte_a.tier = 99
	karte_a.modifier_ids.clear()
	karte_a.legendary = true
	_check(HauptDungeon.karte_fuer(40).tier == HauptDungeon.stufe(40) and not HauptDungeon.karte_fuer(40).legendary,
		"jeder Aufruf liefert eine eigene Karte (Änderungen färben nicht ab)")


## Die Welt steht fest: Eine Schatzebene direkt am Einstieg ließe sich durch
## erneutes Betreten beliebig oft leeren.
func _test_einstiegsebenen() -> void:
	print("Einstiegsebenen sind nie Schatzebenen:")
	var schatz_am_einstieg: Array = []
	var arten := {}
	var schatz_dahinter := 0
	var einstiege := 0
	for ebene in range(0, 15000):
		if ebene % 3 == 2:
			continue
		var karte := HauptDungeon.karte_fuer(ebene)
		var art := DungeonGenerator.ebenen_art(karte, ebene)
		if ebene % 3 == 1:
			schatz_dahinter += 1 if art == DungeonGenerator.EbenenArt.SCHATZ else 0
			continue
		einstiege += 1
		arten[art] = int(arten.get(art, 0)) + 1
		if art == DungeonGenerator.EbenenArt.SCHATZ:
			schatz_am_einstieg.append(ebene + 1)
	_check(schatz_am_einstieg.is_empty(), "keine von %d Einstiegsebenen ist eine Schatzebene %s" % [einstiege, schatz_am_einstieg.slice(0, 5)])
	# Je Art rund 1/24 der Ebenen (Chance 1/6, vier Arten): 208 von 5000.
	_check(schatz_dahinter > 150 and schatz_dahinter < 270 and arten.size() == DungeonGenerator.EbenenArt.size() - 1,
		"auf der Ebene dahinter bleiben sie (%d), am Einstieg die übrigen Arten (%s)" % [schatz_dahinter, arten])
	# Die gebaute Ebene folgt der Art, Ebene 13 war der Anlass.
	var ebene_13 := _ebene(12)
	_check(ebene_13.ebenen_art != DungeonGenerator.EbenenArt.SCHATZ and not ebene_13.enemies.is_empty(),
		"Ebene 13: %d Gegnergruppen, %d Truhen" % [ebene_13.enemies.size(), ebene_13.chests.size()])
	var portal_schatz := 0
	for karten_seed in 2000:
		var karte := TestContent.karte(karten_seed, 10)
		portal_schatz += 1 if DungeonGenerator.ebenen_art(karte, 3) == DungeonGenerator.EbenenArt.SCHATZ else 0
	_check(portal_schatz > 0, "die Regel gilt nur im Haupt-Dungeon, andere Karten behalten ihre Schatzebenen (%d von 2000)" % portal_schatz)


## Von Hand gesetzte Ebenen (HauptDungeon.VORGABEN): Labyrinth auf Ebene 5, fester
## Boss auf Ebene 6, Arena auf Ebene 14, auf Ebene 1 höchstens seltene Truhen.
func _test_vorgaben() -> void:
	print("Vorgaben einzelner Ebenen:")
	var Art := DungeonGenerator.EbenenArt
	_check(_ebene(4).ebenen_art == Art.LABYRINTH and _ebene(13).ebenen_art == Art.ARENA, "Ebene 5 Labyrinth, Ebene 14 Arena")
	_check(HauptDungeon.boss_figur_id(5) == &"verfluchtbock", "Ebene 6: Verfluchter Bock (%s)" % HauptDungeon.boss_figur_id(5))
	var truhen: Array = _ebene(0).chests.map(func(truhe: Dictionary) -> int: return int(truhe["rarity"]))
	_check(truhen.size() == DungeonGenerator.CHEST_COUNT and truhen.max() <= int(Enums.Rarity.RARE), "Ebene 1: Truhen höchstens Selten %s" % [truhen])
	# Wo nichts vorgegeben ist, gilt der Wurf.
	var frei := HauptDungeon.vorgabe_boss(-1) == &"" and HauptDungeon.vorgabe_art(-1) == -1
	for ebene in 400:
		if HauptDungeon.VORGABEN.has(ebene):
			continue
		frei = frei and HauptDungeon.vorgabe_boss(ebene) == &"" and HauptDungeon.vorgabe_art(ebene) == -1 \
			and HauptDungeon.truhen_max(ebene) == int(Enums.Rarity.LEGENDARY)
	_check(frei, "alle übrigen Ebenen ohne Vorgabe")
	# Jede Vorgabe liegt auf einer Ebene, auf der sie wirken kann, und in der Prüfsumme.
	var falsch: Array = []
	for ebene: int in HauptDungeon.VORGABEN:
		var ist_boss := DungeonGenerator.ist_boss_ebene(null, ebene)
		var art := HauptDungeon.vorgabe_art(ebene)
		var boss := HauptDungeon.vorgabe_boss(ebene)
		if ebene not in HauptDungeon.PRUEFSUMME_EBENEN or (art >= 0 and (ist_boss or ebene < DungeonGenerator.EBENEN_ART_AB
				or art != DungeonGenerator.ebenen_art(HauptDungeon.karte_fuer(ebene), ebene))) \
				or (boss != &"" and (not ist_boss or GrosseBosse.auf_ebene(ebene) != &"" or EnemyLibrary.get_archetype(boss) == null)):
			falsch.append(ebene + 1)
	_check(falsch.is_empty(), "jede Vorgabe passt zu ihrer Ebene %s" % [falsch])
	# Dieselben Seeds ohne Haupt-Dungeon (wie in Portal-Karten): Es gilt der Wurf.
	var ohne := true
	for ebene: int in [4, 13]:
		var karte := HauptDungeon.karte_fuer(ebene)
		karte.haupt_ebene = -1
		ohne = ohne and DungeonGenerator.ebenen_art(karte, ebene) == Art.NORMAL
	_check(ohne, "außerhalb des Haupt-Dungeons gelten die Vorgaben nicht")


func _test_pruefsumme() -> void:
	print("Prüfsumme der Welt:")
	HauptDungeon._biome.clear()
	HauptDungeon._pruefsumme = -1
	var start := Time.get_ticks_usec()
	var summe := HauptDungeon.pruefsumme()
	var ms := (Time.get_ticks_usec() - start) / 1000.0
	start = Time.get_ticks_usec()
	HauptDungeon.pruefsumme()
	var nochmal_us := Time.get_ticks_usec() - start
	print("  Kosten: %.1f ms beim ersten Aufruf (%d Ebenen), danach %d µs"
		% [ms, HauptDungeon.PRUEFSUMME_EBENEN.size(), nochmal_us])
	_check(summe == PRUEFSUMME_SOLL, "die Welt ist unverändert (Prüfsumme %d, Soll %d)" % [summe, PRUEFSUMME_SOLL])
	# Großzügig (Rechner unter Last): Sie läuft beim Verbinden im Co-op.
	_check(ms < 3000.0, "die Rechnung bleibt unter 3 s (%.1f ms)" % ms)
	HauptDungeon._pruefsumme = -1
	Loc.set_language("en")
	seed(12345)
	var englisch := HauptDungeon.pruefsumme()
	Loc.set_language("de")
	_check(englisch == summe, "gleich in jeder Sprache und bei anderem globalen Zufall")


## Jede Ebene lässt sich zu Ende spielen: Vom Start führt ein Weg zur Treppe
## (Arena: zur Treppe nach dem Sieg, Boss-Ebene: zum Boss) und zu allem, was
## auf der Ebene steht.
func _test_begehbar() -> void:
	print("Begehbar (Ebenen 1 bis %d und %d tiefe bis Ebene %d):" % [ABLAUF_EBENEN, TIEFE_EBENEN.size(), TIEFE_EBENEN[-1] + 1])
	var ebenen: Array = range(ABLAUF_EBENEN)
	ebenen.append_array(TIEFE_EBENEN)
	var ohne_weg: Array = []
	var ohne_zugang: Array = []
	var doppelt: Array = []
	var leer: Array = []
	var arten := {}
	var welt: Array = []
	var start := Time.get_ticks_msec()
	for ebene: int in ebenen:
		var map := _ebene(ebene)
		var karte := HauptDungeon.karte_fuer(ebene)
		welt.append(WeltHash.text(_abdruck(map) + str([karte.seed, karte.tier, int(karte.biome), karte.name_teile,
			karte.modifier_ids, karte.tiefen_regel, HauptDungeon.boss_figur_id(ebene)])))
		arten[map.ebenen_art] = int(arten.get(map.ebenen_art, 0)) + 1
		var dist := map.distances_from(map.spawn)
		var ziel := map.boss_cell if map.has_boss else \
			(map.arena_treppe if map.ebenen_art == DungeonGenerator.EbenenArt.ARENA else map.stairs_cell)
		if map.has_boss != ((ebene + 1) % 3 == 0) or not map.is_floor(map.spawn) or not dist.has(ziel) or int(dist[ziel]) < 5:
			ohne_weg.append(ebene + 1)
		var listen: Array = [map.enemies, map.chests, map.events]
		listen.append_array(map.arena_wellen)
		var zugang := dist.size() == map.floor_cells().size() and (map.tresor_cell.x < 0 or dist.has(map.tresor_cell)) \
			and (map.arena_truhe.is_empty() or dist.has(map.arena_truhe["cell"]))
		for liste: Array in listen:
			var ids := {}
			for eintrag: Dictionary in liste:
				zugang = zugang and dist.has(eintrag["cell"])
				ids[int(eintrag["id"])] = true
			if ids.size() != liste.size():
				doppelt.append(ebene + 1)
		if not zugang:
			ohne_zugang.append(ebene + 1)
		if not map.has_boss and map.enemies.is_empty():
			leer.append(ebene + 1)
	print("  %d Ebenen in %.1f s gebaut, Arten %s" % [ebenen.size(), (Time.get_ticks_msec() - start) / 1000.0, arten])
	_check(ohne_weg.is_empty(), "vom Start führt ein Weg zur Treppe bzw. zum Boss %s" % [ohne_weg])
	_check(ohne_zugang.is_empty(), "jedes Feld, jeder Gegner, jede Truhe, jedes Ereignis und der Tresor sind erreichbar %s" % [ohne_zugang])
	_check(doppelt.is_empty(), "eindeutige IDs je Liste %s" % [doppelt])
	_check(leer.is_empty(), "auf jeder normalen Ebene stehen Gegner %s" % [leer])
	_check(arten.size() == DungeonGenerator.EbenenArt.size(), "alle besonderen Ebenen kommen vor")
	var summe := WeltHash.mische(welt)
	_check(summe == WELT_SOLL, "alle %d Ebenen sind unverändert (Summe %d, Soll %d)" % [ebenen.size(), summe, WELT_SOLL])
	_check(_abdruck(_ebene(40)) != _abdruck(_ebene(41)) and _ebene(40).cells != _ebene(41).cells,
		"benachbarte Ebenen eines Blocks unterscheiden sich")


## Zusammensetzung aller Gruppen einer Ebene, gebaut wie im Spiel
## (DungeonScene._start_battle), ohne Kampfwerte.
func _gruppen_abdruck(ebene: int) -> String:
	var karte := HauptDungeon.karte_fuer(ebene)
	var map := _ebene(ebene)
	var ids: Array = [-1] if map.has_boss else []
	for liste: Array in (map.arena_wellen if not map.arena_wellen.is_empty() else [map.enemies]):
		for eintrag: Dictionary in liste:
			ids.append(int(eintrag["id"]))
	var gruppen: Array = []
	for id: int in ids:
		for gegner in EnemyFactory.make_encounter(karte, _rng(EnemyFactory.encounter_seed(karte, ebene, id)), map.has_boss, ebene):
			gruppen.append([id, gegner.archetype_id, gegner.get_meta(&"variante", ""), gegner.get_meta(&"element_schicht", -1),
				gegner.level, gegner.rolle, gegner.merkmale, gegner.get_meta(&"rang", ""), gegner.has_meta(&"gulden"), gegner.has_meta(&"sonder")])
	return str(gruppen)


func _test_gruppen() -> void:
	print("Gegnergruppen der Ebenen 1 bis 15:")
	var summen: Array = []
	var anders: Array = []
	for ebene in 15:
		summen.append(WeltHash.text(_gruppen_abdruck(ebene)))
		if ebene >= GRUPPEN_SOLL.size() or summen[ebene] != GRUPPEN_SOLL[ebene]:
			anders.append(ebene + 1)
	_check(anders.is_empty(), "unverändert (abweichende Ebenen %s, Werte %s)" % [anders, summen])


# --- Gegner, Beute, Tiefe -----------------------------------------------------------

func _test_gegnerstufe() -> void:
	print("Gegnerstufe (kein doppelter Tiefenbonus):")
	var falsch: Array = []
	var figur_falsch: Array = []
	for ebene in [0, 2, 3, 5, 12, 14, 30, 59, 89, 90, 149, 299, 600]:
		var karte := HauptDungeon.karte_fuer(ebene)
		var boss := DungeonGenerator.ist_boss_ebene(karte, ebene)
		var dunkel := 1 if DungeonGenerator.ebenen_art(karte, ebene) == DungeonGenerator.EbenenArt.DUNKEL else 0
		var soll := HauptDungeon.stufe(ebene) + dunkel
		var gruppe := EnemyFactory.make_encounter(karte, _rng(5), boss, ebene)
		# Begleiter eines Bosses und Horden dürfen darunter liegen, keiner darüber.
		var hoechste := 0
		for gegner in gruppe:
			hoechste = maxi(hoechste, gegner.level)
		if DungeonGenerator.gegner_stufe(karte, ebene) != soll or hoechste != soll or karte.rarity_level_bonus() != 0:
			falsch.append([ebene + 1, soll, hoechste])
		if boss:
			var rng := _rng(EnemyFactory.encounter_seed(karte, ebene, -1))
			if EnemyFactory.make_encounter(karte, rng, true, ebene)[0].archetype_id != HauptDungeon.boss_figur_id(ebene):
				figur_falsch.append(ebene + 1)
	_check(falsch.is_empty(), "Gegner und Bosse haben genau die Stufe der Kurve, die Tiefe zählt nicht noch einmal %s" % [falsch])
	_check(figur_falsch.is_empty() and HauptDungeon.boss_figur_id(3) == &"", "Boss-Figur = Boss im Kampf %s" % [figur_falsch])
	var portal := TestContent.portal_karte(10, 3)
	_check(DungeonGenerator.gegner_stufe(portal, 0) == 10 + portal.rarity_level_bonus() \
		+ (1 if DungeonGenerator.ebenen_art(portal, 0) == DungeonGenerator.EbenenArt.DUNKEL else 0),
		"Portal-Karte: Kartenstufe und Bonus der Seltenheit")


func _test_grosser_boss() -> void:
	print("Großer Boss:")
	# Ebene 165 ist der erste gewürfelte große Boss; Vergleich: dieselbe Karte auf
	# einer Boss-Ebene ohne den großen Boss (fünfte Bossnummer).
	var karte := HauptDungeon.karte_fuer(164)
	var gross := EnemyFactory.make_encounter(karte, _rng(7), true, 164)[0]
	var normal := EnemyFactory.make_encounter(karte, _rng(7), true, 161)[0]
	_check(gross.level == normal.level and gross.archetype_id == normal.archetype_id, "Vergleichs-Boss: gleiche Stufe, gleicher Typ")
	var merkmale := EnemyFactory.grosser_boss_merkmale(karte, 164, gross.level, [])
	var ohne_aura := true
	for merkmal in merkmale:
		ohne_aura = ohne_aura and merkmal.aura_status < 0
	_check(merkmale.size() == EnemyFactory.GROSSER_BOSS_MERKMALE and merkmale[0] != merkmale[1] and ohne_aura,
		"zwei verschiedene zusätzliche Merkmale, keine Anführer-Auren")
	_check(merkmale == EnemyFactory.grosser_boss_merkmale(HauptDungeon.karte_fuer(164), 164, gross.level, []),
		"Merkmale fest aus Welt und Ebene")
	_check(gross.display_name != normal.display_name, "die Merkmale stehen im Namen (%s)" % gross.display_name)
	_check(gross.loot_mult >= normal.loot_mult * EnemyFactory.GROSSER_BOSS_BEUTE - 0.001,
		"doppelte Beute (×%.2f gegen ×%.2f)" % [gross.loot_mult, normal.loot_mult])
	# Ebene 45 steht fest: der Boss mit Namen, ebenfalls mit doppelter Beute.
	var fest := HauptDungeon.karte_fuer(44)
	var schmied := EnemyFactory.make_encounter(fest, _rng(7), true, 44)[0]
	var sonst := EnemyFactory.make_encounter(fest, _rng(7), true, 41)[0]
	_check(schmied.display_name == GrosseBosse.anzeige_name(&"schmied") and schmied.level == DungeonGenerator.gegner_stufe(fest, 44)
		and schmied.loot_mult >= 1.5 * EnemyFactory.GROSSER_BOSS_BEUTE - 0.001, "Ebene 45: %s, Stufe %d, Beute ×%.2f"
		% [schmied.display_name, schmied.level, schmied.loot_mult])
	_check(sonst.display_name != schmied.display_name, "dieselbe Karte auf einer anderen Boss-Ebene: kein Boss mit Namen")


func _test_truhen() -> void:
	print("Truhen in der Tiefe:")
	var gold := [0, 0]
	var zahl := [0, 0]
	for i in 30:
		for lage in 2:
			var ebene: int = [0, 150][lage] + i
			for truhe in _ebene(ebene).chests:
				gold[lage] += int(truhe["gold"])
				zahl[lage] += 1
	var oben := float(gold[0]) / maxi(1, zahl[0])
	var tief := float(gold[1]) / maxi(1, zahl[1])
	_check(tief > oben * 2.0, "Truhen-Gold folgt der Gegnerstufe (Ebene 1–30: %d, Ebene 151–180: %d je Truhe)" % [oben, tief])
	_check(DungeonGenerator.TRUHEN_TIEFE_MAX == 4, "Seltenheits-Bonus der Tiefe auf 4 Würfe gedeckelt")


func _test_tiefe() -> void:
	print("Tiefe: Licht und Kampfregel:")
	_check(is_equal_approx(DungeonGenerator.tiefen_licht_faktor(0), 1.0)
		and is_equal_approx(DungeonGenerator.tiefen_licht_faktor(1), 0.92)
		and is_equal_approx(DungeonGenerator.tiefen_licht_faktor(50), DungeonGenerator.TIEFE_LICHT_MIN),
		"Licht: 100 %, Tiefe 1 92 %, gedeckelt bei 60 %")
	var stil := {"ambient_energie": 0.5, "licht_energie": 0.8}
	DungeonGenerator.tiefen_licht_anwenden(stil, 2)
	_check(is_equal_approx(stil["ambient_energie"], 0.42) and is_equal_approx(stil["licht_energie"], 0.672),
		"Licht wird im Stil gedimmt (Umgebung und Hauptlicht)")
	# Haupt-Dungeon: Regel erst, wenn ihre Mindeststufe erreicht ist.
	var zu_frueh: Array = []
	var fremd: Array = []
	var erste := -1
	var arten := {}
	var je_block := {}
	var gemischt: Array = []
	for ebene in 3000:
		var karte := HauptDungeon.karte_fuer(ebene)
		var regel := karte.tiefen_regel
		if regel != Sonderregeln.tiefen_regel_fuer(karte, ebene) or (regel != &"" and regel not in Sonderregeln.KAMPF_REGELN):
			fremd.append(ebene + 1)
		# Ein großer Boss mit Namen bringt seine eigene Regel mit; auf seiner Ebene
		# ruht die der Tiefe.
		if GrosseBosse.auf_ebene(ebene) != &"":
			if regel != &"":
				fremd.append(ebene + 1)
			continue
		var block := HauptDungeon.block(ebene)
		if je_block.get_or_add(block, regel) != regel and block not in gemischt:
			gemischt.append(block)
		if regel == &"":
			continue
		if erste < 0:
			erste = ebene
		arten[regel] = true
		if DungeonGenerator.gegner_stufe(karte, ebene) < int(Sonderregeln.MIN_STUFE.get(regel, 1)):
			zu_frueh.append(ebene + 1)
	_check(fremd.is_empty() and zu_frueh.is_empty(), "immer eine freigeschaltete Kampfregel %s %s" % [fremd, zu_frueh])
	_check(erste > 9 and HauptDungeon.stufe(erste) >= int(Sonderregeln.MIN_STUFE[Sonderregeln.AUSWEGLOS]),
		"erste Regel auf Ebene %d (Stufe %d)" % [erste + 1, HauptDungeon.stufe(erste)])
	_check(arten.size() == Sonderregeln.KAMPF_REGELN.size(), "alle Kampfregeln kommen vor (%d)" % arten.size())
	# Die Szene nennt die Regel nur beim Betreten einer neuen Tiefe.
	_check(gemischt.is_empty(), "eine Regel je Zehnerblock, auch wenn mitten darin eine weitere frei wird (%d Blöcke) %s"
		% [je_block.size(), gemischt])
	var folge := 0
	for block: int in je_block:
		folge += 1 if block > 0 and je_block[block] != je_block[block - 1] else 0
	_check(folge > je_block.size() / 2, "die nächste Tiefe bringt meist eine andere Regel (%d Wechsel)" % folge)
	# Einzelheiten der Auswahl an einer freien Karte.
	var hoch := TestContent.karte(77, 50)
	var regel_eins := Sonderregeln.tiefen_regel_fuer(hoch, 10)
	_check(Sonderregeln.tiefen_regel_fuer(hoch, 9) == &"" and regel_eins != &"", "Tiefe 0: keine Regel, Tiefe 1: eine (%s)" % regel_eins)
	hoch.sonderregel = regel_eins
	_check(Sonderregeln.tiefen_regel_fuer(hoch, 10) != regel_eins, "nie eine Regel, die die Karte schon trägt")
	var tief := HauptDungeon.karte_fuer(200)
	_check(Sonderregeln.hat(tief, tief.tiefen_regel) and tief.tiefen_regel in Sonderregeln.regeln(tief)
		and not DungeonGenerator.tiefen_hinweis(tief, 200).is_empty(), "die Regel der Tiefe wirkt und hat einen Hinweistext")
	_check(DungeonGenerator.ebenen_text(14, true) == Loc.pick("Die Blinde Ahnin · Ebene 15  · Tiefe 1", "The Blind Ancestress · floor 15  · depth 1")
		and DungeonGenerator.ebenen_text(164, true).begins_with(Loc.pick("Großer Boss · Ebene 165", "Great boss · floor 165"))
		and DungeonGenerator.ebenen_text(11, true).begins_with(Loc.pick("Boss-Ebene 12", "Boss floor 12")),
		"HUD: großer Boss mit seinem Namen, ab Ebene 165 ohne („%s“)" % DungeonGenerator.ebenen_text(14, true))
	_check(DungeonGenerator.boss_ziel_text(12, false) == Loc.pick("Großer Boss auf Ebene 15", "Great boss on floor 15")
		and DungeonGenerator.boss_ziel_text(162, false) == Loc.pick("Großer Boss auf Ebene 165", "Great boss on floor 165")
		and DungeonGenerator.boss_ziel_text(15, false) == Loc.pick("Boss auf Ebene 18", "Boss on floor 18")
		and DungeonGenerator.boss_ziel_text(12, false, TestContent.portal_karte(10, 1, 14)) == Loc.pick("Boss auf Ebene 15", "Boss on floor 15"),
		"HUD: das Ziel kündigt den großen Boss ohne Namen an, nie in einer Portal-Karte")
	_check(DungeonGenerator.ebenen_text(12, false) == Loc.pick("Ebene 13  · Tiefe 1", "Floor 13  · depth 1")
		and DungeonGenerator.ebenen_text(3, false) == Loc.pick("Ebene 4", "Floor 4"),
		"HUD: Ebene und Tiefe, ohne Zuschlag auf die Gegner („%s“)" % DungeonGenerator.ebenen_text(12, false))


func _test_ereignisse() -> void:
	print("Ereignisse folgen der Gegnerstufe:")
	var tief_ebene := 30
	while DungeonGenerator.ist_boss_ebene(null, tief_ebene) or HauptDungeon.stufe(tief_ebene) < 15:
		tief_ebene += 1
	var trank := ["", ""]
	for lage in 2:
		var ebene: int = [0, tief_ebene][lage]
		for angebot in DungeonEreignisse.angebote(HauptDungeon.karte_fuer(ebene), ebene, 3):
			if angebot["trank"] and String(angebot["gibt"][0]).ends_with("trank"):
				trank[lage] = String(angebot["gibt"][0])
	_check(not String(trank[0]).begins_with("grosser") and String(trank[1]).begins_with("grosser"),
		"Händler: ab Stufe 15 (Ebene %d) große Tränke (%s » %s)" % [tief_ebene + 1, trank[0], trank[1]])
	var karte := HauptDungeon.karte_fuer(tief_ebene)
	var held := DungeonEreignisse.held_erzeugen(karte, tief_ebene, 2, 99, [])
	var hoechstes := 0
	for item in held.equipment.values():
		if item != null:
			hoechstes = maxi(hoechstes, item.item_level)
	_check(hoechstes == DungeonGenerator.gegner_stufe(karte, tief_ebene),
		"Gefangener: Ausrüstung auf Gegnerstufe der Ebene (%d)" % hoechstes)
	# Ob Händler, Gefangener und Tresor erscheinen, folgt der Gegnerstufe der Ebene.
	var zu_frueh := 0
	var haendler := 0
	var gefangene := 0
	var tresore := 0
	for ebene in 160:
		var map := _ebene(ebene)
		var stufe := DungeonGenerator.gegner_stufe(HauptDungeon.karte_fuer(ebene), ebene)
		for event in map.events:
			match int(event["type"]):
				DungeonGenerator.EventType.HAENDLER:
					haendler += 1
					zu_frueh += 1 if stufe < DungeonEreignisse.HAENDLER_AB_STUFE else 0
				DungeonGenerator.EventType.GEFANGENER:
					gefangene += 1
					zu_frueh += 1 if stufe < DungeonEreignisse.GEFANGENER_AB_STUFE else 0
		if map.tresor_cell.x >= 0:
			tresore += 1
			zu_frueh += 1 if stufe < DungeonGenerator.TRESOR_AB_STUFE else 0
	_check(zu_frueh == 0, "unter ihrer Mindeststufe kein Händler, Gefangener oder Tresor")
	_check(haendler > 0 and gefangene > 0 and tresore > 0,
		"Ebene 1 bis 160: Händler %d, Gefangene %d, Tresore %d" % [haendler, gefangene, tresore])


## Portale hängen am Lauf, die Ebene darunter bleibt für alle gleich.
func _test_portale() -> void:
	print("Portale auf den Haupt-Ebenen:")
	var veraendert: Array = []
	var verdeckt: Array = []
	var portale := 0
	var normale := 0
	for ebene in range(3, 150):
		var rein := _ebene(ebene)
		var abdruck := _abdruck(rein)
		for run_seed in [77, 4000000000]:
			var map := _ebene(ebene, run_seed)
			if _abdruck(map, false) != abdruck:
				veraendert.append(ebene + 1)
			if map.has_boss or map.ebenen_art == DungeonGenerator.EbenenArt.ARENA:
				continue
			normale += 1
			for event in map.events:
				if int(event["type"]) != DungeonGenerator.EventType.PORTAL:
					continue
				portale += 1
				var frei: bool = map.distances_from(map.spawn).has(event["cell"]) \
					and int(event["id"]) == rein.events.size() and map.events[-1] == event
				for liste in [rein.enemies, rein.chests, rein.events]:
					for eintrag in liste:
						frei = frei and eintrag["cell"] != event["cell"]
				if not frei or event["cell"] in [map.spawn, map.stairs_cell, map.tresor_cell]:
					verdeckt.append(ebene + 1)
	_check(veraendert.is_empty(), "ein Portal ändert an der Ebene nichts (147 Ebenen, 2 Läufe) %s" % [veraendert])
	_check(portale > 0 and verdeckt.is_empty(), "freies, erreichbares Feld, als letztes Ereignis angehängt (%d Portale) %s" % [portale, verdeckt])
	# Quote über viele Läufe (nur der Würfel): 20000 normale Ebenen, ±1 Punkt
	# sind fast fünf Standardabweichungen.
	var treffer := 0
	var wuerfe := 0
	for run_seed in range(1, 101):
		for ebene in range(3, 303):
			if DungeonGenerator.ist_boss_ebene(null, ebene):
				continue
			wuerfe += 1
			treffer += 1 if DungeonPortale.hat_portal(ebene, run_seed * 7919) else 0
	var quote := 100.0 * treffer / wuerfe
	_check(quote > 9.0 and quote < 11.0, "%.1f %% der normalen Ebenen ab Ebene 4 (%d Würfe; gebaut %d auf %d)"
		% [quote, wuerfe, portale, normale])


## Der Spielstand ändert die Welt nicht: Echo, Level, Fortschritt, Lauf-Seed,
## globaler Zufall und Reihenfolge der Aufrufe.
func _test_unabhaengig(gs: Node) -> void:
	print("Unabhängig vom Spielstand:")
	var proben := [0, 1, 2, 5, 14, 23, 44, 61, 100, 149, 299]
	gs.echo.clear()
	gs.tiefste_ebene = 0
	gs.party = TestContent.make_party()
	gs.clear_run()
	var vorher := {}
	for ebene: int in proben:
		vorher[ebene] = [_abdruck(_ebene(ebene)), _karten_abdruck(ebene)]
	gs.tiefste_ebene = 400
	for nummer in range(1, 134):
		gs.echo[nummer] = 7
	# Bei den großen Bossen mit Namen wirkt es erst nach dem ersten Sieg.
	var ruht := GrosseBosse.REIHE.all(func(id: StringName) -> bool:
		return not gs.ebenen_karte_bauen(int(GrosseBosse.BOSSE[id]["ebene"])).legendary)
	_check(ruht, "das Echo ruht bei großen Bossen mit Namen bis zum ersten Sieg")
	for id in GrosseBosse.REIHE:
		gs.grosse_bosse[id] = {"zeit": 1, "level": 1}
	for held: Combatant in gs.party:
		held.level = 90
	gs.start_run(300, 987654321)
	seed(4242)
	var anders: Array = []
	var echo_anders: Array = []
	var umgekehrt := proben.duplicate()
	umgekehrt.reverse()
	for ebene: int in umgekehrt:
		randi()
		if [_abdruck(_ebene(ebene)), _karten_abdruck(ebene)] != vorher[ebene]:
			anders.append(ebene + 1)
		# Die Karte des Laufs trägt das Echo, die Ebene darunter bleibt dieselbe.
		var karte: DungeonCard = gs.ebenen_karte_bauen(ebene)
		if _abdruck(DungeonGenerator.generate(karte, ebene)) != vorher[ebene][0] \
				or karte.legendary != DungeonGenerator.ist_boss_ebene(null, ebene):
			echo_anders.append(ebene + 1)
	_check(anders.is_empty(), "gleiche Ebenen bei anderem Level, Fortschritt, Echo und Lauf-Seed %s" % [anders])
	_check(echo_anders.is_empty(), "das Echo steht nur auf Boss-Ebenen und ändert ihren Aufbau nicht %s" % [echo_anders])
	gs.clear_run()
	gs.echo.clear()
	gs.grosse_bosse.clear()
	gs.tiefste_ebene = 0
	gs.party = TestContent.make_party()


# --- Lauf ---------------------------------------------------------------------------

## Spielzeit des echten Autoloads über echte Bilder bei Kampftempo 3×,
## gemessen gegen die Uhr.
func _test_spielzeit(gs: Node) -> void:
	print("Spielzeit bei Kampftempo 3× (echte Bilder):")
	Engine.time_scale = 3.0
	# Jedes Bild dauert gleich lang, auch die zwei vor der Messung: das delta
	# eines Bilds ist die Dauer des vorigen.
	for i in 2:
		OS.delay_msec(10)
		await process_frame
	var start_s: float = gs.spielzeit_s
	var start_us := Time.get_ticks_usec()
	for i in 30:
		OS.delay_msec(10)
		await process_frame
	var vergangen := (Time.get_ticks_usec() - start_us) / 1000000.0
	var gezaehlt: float = gs.spielzeit_s - start_s
	Engine.time_scale = 1.0
	# Großzügige Grenze (Rechner unter Last); der Fehler wäre Faktor 3.
	_check(gezaehlt > vergangen * 0.75 and gezaehlt < vergangen * 1.25,
		"Spielzeit läuft in Echtzeit (%.3f s gezählt, %.3f s vergangen)" % [gezaehlt, vergangen])


func _test_einstieg(gs: Node) -> void:
	print("Einstieg (nie ausgesperrt):")
	gs.tiefste_ebene = 0
	gs.start_run()
	_check(gs.einstiegs_ebenen() == [0] and int(gs.current_run["floor"]) == 0 and gs.current_run["card"].tier == 1
		and gs.einstieg_vorgabe() == 0, "frischer Stand: Ebene 1 auf Stufe 1 ist offen und vorgewählt")
	gs.clear_run(GameState.AUSGANG_NIEDERLAGE)
	_check(gs.einstiegs_ebenen() == [0], "auch nach einer Niederlage")
	var ausgesperrt: Array = []
	var zu_tief: Array = []
	for tiefste in range(0, 200):
		gs.tiefste_ebene = tiefste
		var ebenen: Array[int] = gs.einstiegs_ebenen()
		if not ebenen.has(0) or gs.einstieg_vorgabe() not in ebenen \
				or ebenen.any(func(e: int) -> bool: return e % 3 != 0 or DungeonGenerator.ist_boss_ebene(null, e)):
			ausgesperrt.append(tiefste)
		if ebenen.max() > tiefste or ebenen.max() + 3 <= tiefste:
			zu_tief.append(tiefste)
	_check(ausgesperrt.is_empty(), "Ebene 1 bleibt immer offen, jeder Einstieg liegt am Anfang eines Abschnitts %s" % [ausgesperrt])
	_check(zu_tief.is_empty(), "der tiefste Einstieg ist der Abschnitt hinter dem tiefsten Boss %s" % [zu_tief])
	# Vorgabe: der tiefste Abschnitt, dessen Stufe die Party erreicht.
	gs.tiefste_ebene = 150
	var vorgabe_ok := true
	for level in [1, 5, 20, 40, 99]:
		for held: Combatant in gs.party:
			held.level = level
		var ebene: int = gs.einstieg_vorgabe()
		vorgabe_ok = vorgabe_ok and HauptDungeon.stufe(ebene) <= level \
			and (ebene + 3 > 150 or HauptDungeon.stufe(ebene + 3) > level)
	_check(vorgabe_ok, "Vorgabe folgt dem Level der Party")
	gs.tiefste_ebene = 7
	gs.start_run(999)
	var zu_weit := int(gs.current_run["floor"])
	gs.start_run(5)
	_check(zu_weit == 6 and int(gs.current_run["floor"]) == 3 and int(gs.current_run["einstieg"]) == 3,
		"ein unerlaubter Einstieg fällt auf den nächsten erlaubten davor (Ebene %d und %d)" % [zu_weit + 1, 4])
	gs.clear_run()
	gs.tiefste_ebene = 0
	gs.party = TestContent.make_party()


func _test_lauf(gs: Node) -> void:
	print("Lauf: Ebenenwechsel und Fortschritt:")
	gs.tiefste_ebene = 6
	gs.start_run(6, 5)
	_check(int(gs.current_run["floor"]) == 6 and int(gs.current_run["run_seed"]) == 5
		and gs.current_run["card"].haupt_ebene == 6, "Einstieg ab Ebene 7 mit der Karte dieser Ebene")
	gs.current_run["defeated"].append(6001)
	gs.current_run["opened"].append(6002)
	gs.current_run["explored_by_floor"] = {6: {Vector2i(1, 1): true}}
	gs.current_run["gegner_by_floor"] = {"6": [[1, 2, 3]]}
	gs.current_run["tresore"] = [6]
	gs.ebene_wechseln(7)
	var leer := true
	for liste in GameState.EBENEN_DATEN:
		leer = leer and (gs.current_run[liste] as Array).is_empty()
	_check(int(gs.current_run["floor"]) == 7 and leer and (gs.current_run["explored_by_floor"] as Dictionary).is_empty()
		and not gs.current_run.has("gegner_by_floor") and not gs.current_run["boss_defeated"],
		"Treppe: alle Daten der alten Ebene fallen weg")
	_check(gs.current_run["card"].haupt_ebene == 7 and gs.current_run["card"].tier == HauptDungeon.stufe(7)
		and int(gs.current_run["run_seed"]) == 5, "Treppe: neue Karte der Ebene, der Lauf-Seed bleibt")
	gs.ebene_wechseln(8)
	_check(gs.tiefste_ebene == 6, "eine erreichte Boss-Ebene schaltet noch nichts frei")
	gs.boss_besiegt(8)
	_check(gs.tiefste_ebene == 9 and gs.current_run.get("neuer_rekord") == true and gs.einstiegs_ebenen().max() == 9,
		"Bosssieg auf Ebene 9: Einstieg ab Ebene 10, als Rekord vermerkt")
	gs.start_run(0)
	gs.ebene_wechseln(2)
	gs.boss_besiegt(2)
	_check(gs.tiefste_ebene == 9 and not gs.current_run.has("neuer_rekord"), "ein Boss weiter oben senkt den Fortschritt nie")
	gs.coop_guest_run = true
	gs.boss_besiegt(11)
	gs.ebene_wechseln(12)
	_check(gs.tiefste_ebene == 9, "der Lauf eines Co-op-Hosts ändert den eigenen Fortschritt nicht")
	gs.coop_guest_run = false
	gs.tiefste_ebene_gutschreiben(149)
	_check(gs.tiefste_ebene == 12, "Gast-Gutschrift: höchstens ein Abschnitt weiter")
	gs.tiefste_ebene_gutschreiben(5)
	gs.tiefste_ebene_gutschreiben(13)
	_check(gs.tiefste_ebene == 12, "Gutschrift senkt nie und zählt nur Boss-Ebenen")
	gs.clear_run()
	# Spielstand wächst nicht mit der Tiefe.
	gs.grosse_bosse.clear()
	gs.start_run(0, 4000000000)
	var groessen := {}
	for ebene in range(1, 101):
		gs.current_run["defeated"].append(ebene * 1000 + 1)
		gs.current_run["explored_by_floor"][ebene] = {Vector2i(ebene, 1): true}
		if DungeonGenerator.ist_boss_ebene(null, ebene - 1):
			gs.current_run["boss_defeated"] = true
			gs.serien_boss_merken(gs.party)
			gs.boss_besiegt(ebene - 1)
		gs.ebene_wechseln(ebene)
		if ebene in [10, 100]:
			groessen[ebene] = JSON.stringify(gs.to_save_dict()["current_run"]).length()
	# Nur längere Zahlen dürfen dazukommen: Ebene (10 » 100), Serie (3 » 33) und
	# in der Bilanz das Gold der ersten Siege (0 » fünfstellig).
	_check(groessen[100] <= groessen[10] + 7, "Laufdaten wachsen nicht mit der Tiefe (Ebene 11: %d, Ebene 101: %d Zeichen)"
		% [groessen[10], groessen[100]])
	_check(gs.grosse_bosse.keys() == [&"ahnin", &"koenig", &"schmied", &"wurm", &"glocke", &"wurzel"]
		and int(gs.current_run["bilanz"]["materialien"]) == 1, "bis Ebene 100: sechs erste Siege, eine Rune %s" % [gs.grosse_bosse.keys()])
	_check(gs.tiefste_ebene == 99 and JSON.stringify(gs.to_save_dict()["echo"]).length() < 33 * 8 + 3,
		"Fortschritt und Echo bleiben klein (%d Zeichen für 33 Bosse)" % JSON.stringify(gs.to_save_dict()["echo"]).length())
	gs.clear_run()
	gs.echo.clear()
	gs.grosse_bosse.clear()
	gs.tiefste_ebene = 0


## Echo: jeder Sieg macht genau diesen Boss stärker, aber nur, wenn die Party
## nicht überlegen war. (Stufe, Beute und Erfahrung prüft boss_selftest.)
func _test_echo(gs: Node) -> void:
	print("Echo der Bosse:")
	gs.party = TestContent.make_party()
	gs.echo.clear()
	gs.tiefste_ebene = 12
	gs.start_run(6)
	gs.ebene_wechseln(8)
	var vorher: int = EnemyFactory.boss_stufe(gs.current_run["card"], 8)
	_check(not gs.current_run["card"].legendary and vorher == HauptDungeon.stufe(8), "erster Kampf: ohne Echo auf der Stufe der Ebene")
	gs.boss_besiegt(8)
	var karte: DungeonCard = gs.ebenen_karte_bauen(8)
	_check(gs.echo_siege(3) == 1 and karte.legendary and karte.times_completed == 1
		and EnemyFactory.boss_stufe(karte, 8) == vorher + DungeonCard.LEGACY_STUFEN_PRO_ABSCHLUSS,
		"nach einem Sieg: derselbe Boss +%d Stufen" % DungeonCard.LEGACY_STUFEN_PRO_ABSCHLUSS)
	_check(not gs.ebenen_karte_bauen(5).legendary and not gs.ebenen_karte_bauen(7).legendary,
		"andere Bosse und normale Ebenen bleiben, wie sie sind")
	gs.party[0].level = HauptDungeon.stufe(8) + DungeonGenerator.UEBERLEGEN_AB
	gs.boss_besiegt(8)
	_check(gs.echo_siege(3) == 1, "überlegene Party (%d Level darüber): das Echo wächst nicht" % DungeonGenerator.UEBERLEGEN_AB)
	gs.party[0].level = HauptDungeon.stufe(8) + DungeonGenerator.UEBERLEGEN_AB - 1
	gs.boss_besiegt(8)
	_check(gs.echo_siege(3) == 2, "ein Level weniger: es wächst")
	gs.coop_guest_run = true
	gs.boss_besiegt(8)
	_check(gs.echo_siege(3) == 2 and not gs.ebenen_karte_bauen(8).legendary, "im Lauf eines Hosts zählt das eigene Echo nicht")
	gs.coop_guest_run = false
	gs.clear_run()
	gs.echo.clear()
	gs.tiefste_ebene = 0
	gs.party = TestContent.make_party()


func _test_alte_laeufe(gs: Node) -> void:
	print("Läufe beim Laden:")
	gs.tiefste_ebene = 9
	gs.start_run(3, 77)
	gs.ebene_wechseln(4)
	var daten: Dictionary = JSON.parse_string(JSON.stringify(gs.to_save_dict()))
	_check(int(daten["current_run"].get("ebenen_version", 0)) == GameState.EBENEN_VERSION
		and not daten["current_run"].has("card"), "Lauf trägt die Ebenen-Version, aber keine Karte")
	gs.apply_save_dict(daten.duplicate(true))
	_check(not gs.current_run.is_empty() and int(gs.current_run["floor"]) == 4 and int(gs.current_run["einstieg"]) == 3
		and int(gs.current_run["run_seed"]) == 77 and gs.current_run["card"].haupt_ebene == 4 and gs.tiefste_ebene == 9,
		"Lauf und Fortschritt überstehen Speichern/Laden, die Karte entsteht neu aus der Ebene")
	for version in [0, 1, 2]:
		var alt: Dictionary = daten.duplicate(true)
		alt["current_run"]["ebenen_version"] = version
		gs.apply_save_dict(alt)
		_check(gs.current_run.is_empty() and gs.party.size() == 4 and gs.tiefste_ebene == 9,
			"Lauf aus der Zeit der Karten (Version %d) wird beendet, der Rest bleibt" % version)
	gs.lade_hinweis = {}
	_test_laden_auf_besonderen(gs)
	gs.tiefste_ebene = 0


## Mitten im Labyrinth (Ebene 5) und in der Arena (Ebene 14, zweite Welle)
## gespeichert: Nach dem Laden steht dieselbe Ebene mit denselben Gegnern da.
func _test_laden_auf_besonderen(gs: Node) -> void:
	const OFFSET := 1000  # DungeonScene.FLOOR_ID_OFFSET
	for ebene: int in [4, 13]:
		var map := DungeonGenerator.generate(HauptDungeon.karte_fuer(ebene), ebene)
		gs.start_run(ebene - 1, 77)
		gs.ebene_wechseln(ebene)
		var run: Dictionary = gs.current_run
		GegnerNachschub.bestand(run, map, ebene, OFFSET)
		run["defeated"].append(ebene * OFFSET + int(map.enemies[0]["id"]))
		run["opened"].append(ebene * OFFSET + 1)
		var bestand := GegnerNachschub.bestand(run, map, ebene, OFFSET)
		EbenenArten.nachruecken(map, bestand, run["defeated"], ebene, OFFSET)
		var ort := DungeonMap.cell_center_px(Vector2i(int(bestand[0][1]), int(bestand[0][2])))
		run["player_pos"] = ort
		gs.apply_save_dict(JSON.parse_string(JSON.stringify(gs.to_save_dict())))
		var danach: Dictionary = gs.current_run
		var neu := DungeonGenerator.generate(danach["card"], ebene, -1, -1, int(danach["run_seed"]))
		var geladen := GegnerNachschub.bestand(danach, neu, ebene, OFFSET)
		var rueckt := EbenenArten.nachruecken(neu, geladen, danach["defeated"], ebene, OFFSET)
		_check(int(danach["floor"]) == ebene and neu.ebenen_art == map.ebenen_art and neu.cells == map.cells
			and danach["player_pos"] == ort and neu.is_floor(Vector2i(ort / DungeonMap.TILE_SIZE)),
			"Ebene %d (%s) geladen: gleiche Ebene, der Held steht, wo er stand" % [ebene + 1, EbenenArten.name_von(map.ebenen_art)])
		_check(geladen == bestand and not geladen.is_empty() and not rueckt and danach["opened"] == run["opened"]
			and EbenenArten.welle(neu, danach["defeated"], ebene, OFFSET) == EbenenArten.welle(map, run["defeated"], ebene, OFFSET),
			"Ebene %d geladen: dieselben Gegner, Truhen und Welle %s" % [ebene + 1, geladen])


## Läufe der Ebenen-Version 3, erzeugt mit dem Code vor den Vorgaben (Commit
## 3222bb4, zwei Helden, etwas gespielt): "stand" ohne Lauf, "laeufe" nach Namen.
const FIXTURE_V3 := "res://scripts/dev/fixtures/stand_v3_laeufe.json"


## Ebene 5 und 14 haben seitdem einen anderen Grundriss: Ein alter Lauf beginnt
## dort die Ebene frisch und behält alles übrige. Andere Ebenen laden, wie sie waren.
func _test_laeufe_version_3(gs: Node) -> void:
	print("Läufe von vor der Änderung an Ebene 5 und 14:")
	var daten: Variant = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE_V3))
	if not daten is Dictionary:
		_check(false, "Fixture %s ist vorhanden und lesbar" % FIXTURE_V3)
		return
	var laeufe: Dictionary = daten["laeufe"]
	var laden := func(lauf: Dictionary) -> void:
		var stand: Dictionary = (daten["stand"] as Dictionary).duplicate(true)
		stand["current_run"] = lauf.duplicate(true)
		gs.lade_hinweis = {}
		gs.apply_save_dict(stand)
	# Als Text verglichen: JSON macht aus ganzen Zahlen Kommazahlen.
	var text := func(wert: Variant) -> String:
		return JSON.stringify(JSON.parse_string(JSON.stringify(wert)), "", true)
	var gespeichert := func() -> Dictionary: return JSON.parse_string(JSON.stringify(gs.to_save_dict()["current_run"]))

	# Unverändert: Ebene 1 (nur Truhen-Seltenheit), 6 (nur der Boss) und 8 (ohne Vorgabe).
	for name in ["ebene_1", "ebene_6", "ebene_8"]:
		laden.call(laeufe[name])
		var jetzt: Dictionary = gespeichert.call()
		var vorher: Dictionary = laeufe[name].duplicate(true)
		jetzt.erase("ebenen_version")
		_check(vorher["ebenen_version"] == 3.0 and vorher.erase("ebenen_version") and text.call(jetzt) == text.call(vorher)
			and gs.lade_hinweis.is_empty(), "%s: lädt genau so, wie der Lauf gespeichert war" % name)

	for ebene: int in [4, 13]:
		var alt: Dictionary = laeufe["ebene_%d" % (ebene + 1)]
		laden.call(alt)
		var run: Dictionary = gs.current_run
		var map := DungeonGenerator.generate(HauptDungeon.karte_fuer(ebene), ebene, -1, -1, int(alt["run_seed"]))
		var alter_ort := Vector2(alt["player_pos"][0], alt["player_pos"][1])
		_check(not map.is_floor(Vector2i(alter_ort / DungeonMap.TILE_SIZE)) and not (alt["defeated"] as Array).is_empty()
			and not (alt["gegner_by_floor"] as Dictionary).is_empty(), "Ebene %d: Der alte Ort des Helden ist jetzt Wand" % (ebene + 1))
		_check(int(run["floor"]) == ebene and run["card"].haupt_ebene == ebene and _ist_frisch(run) and gs.lade_hinweis.is_empty(),
			"Ebene %d: Der Lauf geht weiter, die Ebene beginnt frisch" % (ebene + 1))
		_check(text.call(gs._bilanz_to_dict(run["bilanz"])) == text.call(alt["bilanz"]) and int(run["bilanz"]["gold"]) > 0
			and int(run["serie"]) == 2 and run["blessing"] == &"segen_kraft" and int(run["einstieg"]) == int(alt["einstieg"])
			and int(run["run_seed"]) == int(alt["run_seed"]) and gs.party[0].hp == 17 and gs.gold == 1234 and gs.tiefste_ebene == 12,
			"Ebene %d: Bilanz, Serie, Segen, Einstieg, Lauf-Seed und die Wunden bleiben" % (ebene + 1))
		# In der echten Szene: Held am Eingang, jeder Gegner auf Boden.
		var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
		root.add_child(szene)
		await _bilder(2)
		var im_freien: bool = not szene._enemies.is_empty()
		for enemy: Dictionary in szene._enemies:
			im_freien = im_freien and szene.map.is_floor(Vector2i(enemy["pos"] / DungeonMap.TILE_SIZE))
		_check(szene.map.cells == map.cells and szene.player_pos == DungeonMap.cell_center_px(map.spawn) and im_freien,
			"Ebene %d in der Szene: Held am Eingang, %d Gegner auf Boden" % [ebene + 1, szene._enemies.size()])
		szene.queue_free()
		await _bilder(2)
		# Neu gespeichert ist es ein gewöhnlicher Lauf: kein zweites Mal von vorn.
		run["defeated"] = [ebene * 1000 + int(map.enemies[0]["id"])]
		run["opened"] = [ebene * 1000 + 1]
		run["player_pos"] = DungeonMap.cell_center_px(map.enemies[0]["cell"])
		var neu: Dictionary = gespeichert.call()
		laden.call(neu)
		_check(int(neu["ebenen_version"]) == GameState.EBENEN_VERSION and text.call(gespeichert.call()) == text.call(neu)
			and gs.current_run["player_pos"] == run["player_pos"] and gs.current_run["defeated"] == run["defeated"],
			"Ebene %d: Der neu gespeicherte Lauf wird nicht noch einmal zurückgesetzt" % (ebene + 1))

		# Im Portal gespeichert: Der Portal-Lauf bleibt, darunter beginnt die Ebene frisch.
		var portal: Dictionary = laeufe["portal_ab_ebene_%d" % (ebene + 1)]
		laden.call(portal)
		run = gs.current_run
		_check(gs.im_portal() and int(run["floor"]) == 0 and run["defeated"] == [1] and run["player_pos"] == Vector2(321, 123)
			and gs.haupt_ebene() == ebene and _ist_frisch(gs._haupt_lauf()) and int(run["portal"]["event_id"]) == -1,
			"Portal ab Ebene %d: Die Portal-Karte bleibt, wie sie war, die Ebene darunter ist frisch" % (ebene + 1))
		neu = gespeichert.call()
		laden.call(neu)
		_check(gs.im_portal() and text.call(gespeichert.call()) == text.call(neu), "Portal ab Ebene %d: Speichern und Laden ändert nichts mehr" % (ebene + 1))
		var gold := int(gs.current_run["bilanz"]["gold"])
		gs.portal_verlassen(false)
		_check(not gs.im_portal() and _ist_frisch(gs.current_run) and int(gs.current_run["bilanz"]["gold"]) == gold
			and gold == int(portal["bilanz"]["gold"]) and gold > int(alt["bilanz"]["gold"]) and int(gs.current_run["serie"]) == 2,
			"Portal ab Ebene %d: Rückkehr an den Eingang, kein fremdes Ereignis gilt als benutzt, die Bilanz bleibt" % (ebene + 1))

	# Koop: Der beiseitegelegte eigene Lauf eines Gasts ist längst umgestellt.
	laden.call(laeufe["ebene_14"])
	gs.koop_lauf_beginnen(gs.lauf_dict_neu(4, 7))
	gs.current_run["defeated"].append(4001)
	var eigener: Dictionary = gespeichert.call()
	_check(int(eigener["floor"]) == 13 and int(eigener["ebenen_version"]) == GameState.EBENEN_VERSION and eigener["defeated"] == [],
		"als Koop-Gast gespeichert: der eigene Lauf, umgestellt")
	gs.koop_lauf_beenden()
	_check(int(gs.current_run["floor"]) == 13 and _ist_frisch(gs.current_run) and int(gs.current_run["serie"]) == 2,
		"nach der Koop-Sitzung geht der eigene Lauf weiter")
	gs.reset_to_new_game()
	gs.lade_hinweis = {}
	gs.party = TestContent.make_party()


## Steht die Party am Eingang einer unberührten Ebene?
func _ist_frisch(run: Dictionary) -> bool:
	return run["player_pos"] == Vector2.ZERO and not run["boss_defeated"] and (run["explored_by_floor"] as Dictionary).is_empty() \
		and not run.has("gegner_by_floor") and not run.has("haendler_genutzt") \
		and GameState.EBENEN_DATEN.all(func(liste: String) -> bool: return (run[liste] as Array).is_empty())


# --- Rastlager und Serie ------------------------------------------------------------

func _test_rastlager(gs: Node) -> void:
	print("Rastlager nach dem Boss:")
	var pz = load("res://scripts/ui/party_zustand.gd")
	gs.first_time("dungeon")  # Onboarding-Hinweis nicht ins Bild
	gs.party = TestContent.make_party()
	gs.echo.clear()
	gs.tiefste_ebene = 3
	gs.start_run(3)
	_check(gs.serie() == 0 and int(gs.current_run["serie"]) == 0, "neuer Lauf (auch ab einer tieferen Ebene): Serie 0")
	gs.ebene_wechseln(5)
	gs.current_run["boss_defeated"] = true
	gs.serien_boss_merken(gs.party)  # wie der Kampf beim Bosssieg, vor den Sieg-XP
	gs.boss_besiegt(5)  # wie der Kampf beim Bosssieg: sichert den Fortschritt
	gs.boss_wahlen.clear()  # die Wahl davor prüft durchlauf_selftest
	# Die Party kommt verwundet aus dem Bosskampf: einer fast tot und
	# vergiftet, einer mit halbem Mana, einer gefallen.
	var held: Combatant = gs.party[0]
	held.hp = 1
	held.add_status(Enums.Status.POISON_DOT, -1, 3)
	gs.party[1].mp = gs.party[1].max_mp / 2
	gs.party[2].hp = 0
	var zeilen: Array[String] = pz.zeilen(gs.party)
	var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	_check(szene._abschluss != null, "nach dem Boss öffnet das Rastlager")
	var weiter: Button = null
	if szene._abschluss != null:
		weiter = _knopf_mit(szene._abschluss, [Loc.pick("Weiter hinab", "Descend further")])
		var zurueck := _knopf_mit(szene._abschluss, [Loc.pick("Zurück in die Stadt", "Back to town")])
		_check(weiter != null and zurueck != null, "Wahl: weiter hinab oder zurück in die Stadt")
		_check(_kopf_abstaende(szene._abschluss) == [load("res://scripts/ui/ui_theme.gd").FENSTER_ABSTAND],
			"Rastlager: Zeilenabstand des Themes unter dem Fenstertitel %s" % [_kopf_abstaende(szene._abschluss)])
		_check(root.gui_get_focus_owner() == zurueck, "ein Held liegt am Boden: Fokus auf „Zurück in die Stadt“")
		# Zustand der Party über den Knöpfen, Knöpfe nennen die Folge für die Heilung.
		var texte := _label_texte(szene._abschluss)
		_check(Loc.pick("Boss der Ebene 6 besiegt.", "Boss of floor 6 defeated.") in texte
			and Loc.pick("Neuer tiefster Boss.", "New deepest boss.") in texte
			and Loc.pick("Einstieg bis Ebene 7 möglich.", "Entry up to floor 7 available.") in texte,
			"nennt den Boss, den Rekord und den neuen Einstieg %s" % [texte.slice(0, 4)])
		_check(zeilen.size() == 4 and zeilen.all(func(z: String) -> bool: return z in texte),
			"Party-Zustand im Fenster: %s" % [zeilen])
		_check(zeilen[0].contains("1/%d HP" % held.max_hp) and zeilen[0].contains("×3")
			and zeilen[2].contains(Loc.pick("gefallen", "fallen")), "Zeilen nennen HP, Gift und Gefallene")
		var serien_zeile := Loc.pick("Weiter hinab: Serie 1  ·  +10 % XP und Beute",
			"Descend further: streak 1  ·  +10% XP and loot")
		_check(serien_zeile in texte, "Rastlager nennt die Serie nach „Weiter hinab“ („%s“)" % serien_zeile)
		_check(not "\n".join(texte).contains(Loc.pick("endet", "ends")), "ohne laufende Serie keine Zeile zu ihrem Ende")
		if weiter != null and zurueck != null:
			var zeile_unten := 0.0
			var gefunden := 0
			for knoten in szene._abschluss.find_children("*", "Label", true, false):
				var text := (knoten as Label).text
				if text in zeilen or text == serien_zeile:
					gefunden += 1
					zeile_unten = maxf(zeile_unten, (knoten as Label).get_global_rect().end.y)
			_check(gefunden == 5 and zeile_unten <= weiter.get_global_rect().position.y,
				"Zustand und Serie stehen über den Knöpfen")
			_check(weiter.text == Loc.pick("Weiter hinab (Ebene 7) — ohne Heilung", "Descend further (floor 7) — no healing"),
				"„Weiter hinab“ sagt: Ebene 7, ohne Heilung („%s“)" % weiter.text)
			_check(zurueck.text == Loc.pick("Zurück in die Stadt — Party wird geheilt", "Back to town — party is healed"),
				"„Zurück in die Stadt“ sagt: Heilung („%s“)" % zurueck.text)
			_check(weiter.get_global_rect().position.x < zurueck.get_global_rect().position.x
				and root.get_visible_rect().encloses(weiter.get_global_rect())
				and root.get_visible_rect().encloses(zurueck.get_global_rect()),
				"weiter steht links, beide Knöpfe im Bild")
	# Der echte Knopf: nächste Ebene, die Wunden bleiben (das Rastlager heilt
	# nicht). Die Szene lädt sich dabei selbst neu — dafür muss sie die
	# aktuelle Szene des Baums sein.
	if weiter != null:
		current_scene = szene
		weiter.pressed.emit()
		await _bilder(4)
		_check(int(gs.current_run["floor"]) == 6 and not gs.current_run["boss_defeated"],
			"nächste Ebene, Boss-Status zurückgesetzt")
		_check(held.hp == 1 and not held.get_status(Enums.Status.POISON_DOT).is_empty() and gs.party[1].mp == gs.party[1].max_mp / 2
			and not gs.party[2].is_alive(), "„Weiter hinab“ heilt nicht: HP, MP, Gift und Gefallene bleiben")
		_check(current_scene != null and current_scene != szene and current_scene.get("_abschluss") == null
			and int(current_scene.get("floor_index")) == 6, "die Szene der nächsten Ebene läuft, ohne Rastlager")
		_check(int(gs.current_run["serie"]) == 1 and gs.serie() == 1 and not gs.current_run.has("boss_zaehlt"),
			"„Weiter hinab“ nach dem Boss: Serie 1")
		if current_scene != null and current_scene.get("_hud") != null:
			var chip: Label = current_scene._hud._chips["serie"]
			_check(chip.text == Loc.pick("Serie 1 · +10 %", "Streak 1 · +10%") and chip.is_visible_in_tree(),
				"HUD der nächsten Ebene zeigt den Chip („%s“)" % chip.text)
		if current_scene != null:
			current_scene.queue_free()
	else:
		szene.queue_free()
	await _bilder(2)

	# Noch einmal von oben: Der Boss der Ebene 3 ist kein Rekord, der Einstieg
	# bleibt der tiefste.
	gs.tiefste_ebene = 9
	gs.start_run(0)
	gs.ebene_wechseln(2)
	gs.current_run["boss_defeated"] = true
	gs.boss_besiegt(2)
	var oben: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(oben)
	await _bilder(3)
	var oben_texte := _label_texte(oben._abschluss) if oben._abschluss != null else ([] as Array[String])
	_check(Loc.pick("Einstieg bis Ebene 10 möglich.", "Entry up to floor 10 available.") in oben_texte
		and not Loc.pick("Neuer tiefster Boss.", "New deepest boss.") in oben_texte,
		"Boss über dem tiefsten: kein Rekord, der Einstieg bleibt bei Ebene 10 %s" % [oben_texte.slice(0, 3)])
	oben.queue_free()
	await _bilder(2)
	gs.clear_run()
	gs.echo.clear()
	gs.tiefste_ebene = 0


## Serie: Zahl der Bosse eines Laufs, nach denen die Party „Weiter hinab“
## gewählt hat. +10 % XP und Beute je Stufe bis +50 %; ein Boss zählt nicht,
## wenn die Party überlegen war; sie endet mit dem Lauf und ruht im Co-op.
func _test_serie(gs: Node) -> void:
	print("Serie (Weiter hinab):")
	_check(is_equal_approx(DungeonGenerator.serien_faktor(0), 1.0) and is_equal_approx(DungeonGenerator.serien_faktor(1), 1.1)
		and is_equal_approx(DungeonGenerator.serien_faktor(5), 1.5) and is_equal_approx(DungeonGenerator.serien_faktor(7), 1.5)
		and is_equal_approx(DungeonGenerator.serien_faktor(-3), 1.0), "Faktor: +10 % je Stufe, Deckel +50 % ab Serie 5")
	_check(DungeonGenerator.serien_chip(0) == "" and DungeonGenerator.serien_zeile(0) == ""
		and DungeonGenerator.serie_endet_zeile(0) == "", "ohne Serie: kein Chip, keine Zeilen")
	_check(DungeonGenerator.serien_chip(3) == Loc.pick("Serie 3 · +30 %", "Streak 3 · +30%")
		and DungeonGenerator.serien_chip(7) == Loc.pick("Serie 7 · +50 %", "Streak 7 · +50%"),
		"Chip nennt Serie und Bonus, der Zähler läuft über den Deckel („%s“)" % DungeonGenerator.serien_chip(7))
	gs.first_time("dungeon")
	gs.party = TestContent.make_party()
	gs.tiefste_ebene = 6
	gs.start_run()
	gs.ebene_wechseln(1)
	_check(gs.serie() == 0, "Treppe ohne Boss: Serie bleibt 0")
	gs.ebene_wechseln(2)
	gs.current_run["boss_defeated"] = true
	gs.serien_boss_merken(gs.party)
	_check(gs.current_run.get("boss_zaehlt") == true and gs.serie() == 0 and gs.serie_nach_abstieg() == 1,
		"Bosssieg auf eigener Stufe zählt; die Serie steigt erst mit „Weiter hinab“")
	gs.ebene_wechseln(3)
	_check(gs.serie() == 1 and not gs.current_run.has("boss_zaehlt") and gs.serie_nach_abstieg() == 1,
		"„Weiter hinab“: Serie 1, das Merkfeld ist weg")
	gs.ebene_wechseln(5)
	gs.current_run["boss_defeated"] = true
	# Überlegen: Es zählt das höchste Level im Kampf, nicht der Schnitt.
	var stufe := DungeonGenerator.gegner_stufe(gs.current_run["card"], 5)
	var starker: Combatant = gs.party[0]
	var level_vorher := starker.level
	starker.level = stufe + DungeonGenerator.UEBERLEGEN_AB
	gs.serien_boss_merken(gs.party)
	_check(gs.current_run.get("boss_zaehlt") == false and gs.serie_nach_abstieg() == 1,
		"stärkster Held %d Level über den Gegnern: der Boss zählt nicht (auch mit schwachen Begleitern)" % DungeonGenerator.UEBERLEGEN_AB)
	starker.level = stufe + DungeonGenerator.UEBERLEGEN_AB - 1
	gs.serien_boss_merken(gs.party)
	_check(gs.current_run.get("boss_zaehlt") == true, "%d Level Vorsprung: der Boss zählt" % (DungeonGenerator.UEBERLEGEN_AB - 1))
	_check(not gs.serien_boss_zaehlt([starker], stufe - 1) and gs.serien_boss_zaehlt([starker], stufe),
		"Grenze: Level − Gegnerstufe ab %d zählt nicht" % DungeonGenerator.UEBERLEGEN_AB)
	# Rastlager, wenn der Boss nicht zählt: Serie bleibt, Rückkehr nennt ihr Ende.
	gs.current_run["boss_zaehlt"] = false
	var rast: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(rast)
	await _bilder(3)
	var rast_texte := _label_texte(rast._abschluss) if rast._abschluss != null else ([] as Array[String])
	_check(Loc.pick("Weiter hinab: Serie bleibt 1. Dieser Boss zählt nicht (Party 8 oder mehr Level über den Gegnern).",
		"Descend further: streak stays 1. This boss does not count (party 8 or more levels above the enemies).") in rast_texte,
		"Rastlager: „Serie bleibt“, wenn der Boss nicht zählt")
	_check(Loc.pick("Zurück in die Stadt: Serie 1 endet.", "Back to town: streak 1 ends.") in rast_texte,
		"Rastlager nennt, was die Rückkehr kostet")
	# Im Rastlager öffnet Esc keine Rückfrage: Die Rückkehr steht als Knopf da,
	# Esc wählt ihn nur vor.
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	rast._unhandled_input(esc)
	await _bilder(1)
	var rast_fokus := root.gui_get_focus_owner()
	_check(not rast.verlassen_offen() and not gs.current_run.is_empty() and rast_fokus is Button
		and (rast_fokus as Button).text.begins_with(Loc.pick("Zurück in die Stadt", "Back to town")),
		"Esc im Rastlager: keine Rückfrage, der Lauf läuft, Fokus auf „Zurück in die Stadt“")
	rast.queue_free()
	await _bilder(2)
	gs.ebene_wechseln(6)
	_check(gs.serie() == 1, "„Weiter hinab“ nach einem Boss, der nicht zählt: Serie bleibt 1")
	starker.level = level_vorher

	# Hohe Serie auf einer normalen Ebene: Chip, Gold-Bonus, Rückfrage beim Verlassen.
	gs.current_run["serie"] = 7
	var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	root.add_child(szene)
	await _bilder(3)
	var chip: Label = szene._hud._chips["serie"]
	_check(chip.text == Loc.pick("Serie 7 · +50 %", "Streak 7 · +50%") and chip.is_visible_in_tree(),
		"HUD-Chip bei Serie 7: „%s“" % chip.text)
	_check(szene._serien_gold(100) == 150, "Gold aus Truhen/Tresor/Opferstein: +50 %% (%d)" % szene._serien_gold(100))
	szene._unhandled_input(esc)
	await _bilder(2)
	_check(szene.verlassen_offen(), "Esc auf einer normalen Ebene: Rückfrage")
	if szene.verlassen_offen():
		var frage := _label_texte(szene._verlassen_fenster)
		var ende := frage.find(Loc.pick("Serie 7 endet.", "Streak 7 ends."))
		_check(ende >= 0 and ende < frage.find(Loc.pick("Die Party wird geheilt.", "The party is healed.")),
			"Rückfrage nennt das Ende der Serie %s" % [frage])
		var zurueck := _knopf_mit(szene._verlassen_fenster, [Loc.pick("Zurück", "Back")])
		_check(zurueck != null and root.gui_get_focus_owner() == zurueck, "Vorfokus der Rückfrage liegt auf „Zurück“")
		if zurueck != null:
			zurueck.pressed.emit()
		await _bilder(2)
		_check(not szene.verlassen_offen() and int(gs.current_run["serie"]) == 7, "„Zurück“: der Lauf und die Serie bleiben")
	# Co-op: Die Serie ruht online — kein Bonus, kein Chip, kein Zählen. Das
	# Ende des Laufs nennt sie trotzdem (auch der Lauf eines Hosts verliert sie).
	var net: Node = root.get_node_or_null(^"Net")
	_check(net != null, "Net-Autoload vorhanden")
	if net != null:
		net.role = net.Role.HOST
		_check(gs.serie() == 0 and gs.serie_gespeichert() == 7 and szene._serien_gold(100) == 100
			and DungeonGenerator.serien_chip(gs.serie()) == "", "online: Serie ruht (kein Bonus, kein Chip), der Zähler bleibt")
		_check(Loc.pick("Serie 7 endet.", "Streak 7 ends.") in gs.lauf_ende_zeilen(),
			"online: das Ende des Laufs nennt die gespeicherte Serie")
		gs.current_run["boss_defeated"] = true
		gs.serien_boss_merken(gs.party)
		_check(gs.current_run.get("boss_zaehlt") == false and gs.serie_nach_abstieg() == 7,
			"online besiegter Boss zählt nicht")
		net.role = net.Role.OFFLINE
		_check(gs.serie() == 7 and gs.serie_nach_abstieg() == 7,
			"danach offline weiter: Bonus wieder da, der online besiegte Boss zählt weiter nicht")
		gs.current_run["boss_defeated"] = false
		gs.current_run.erase("boss_zaehlt")
	szene.queue_free()
	await _bilder(2)
	# Die Serie endet mit dem Lauf; der letzte Lauf nennt sie.
	gs.clear_run(gs.AUSGANG_ABBRUCH)
	_check(gs.serie() == 0 and int(gs.letzter_lauf.get("serie", 0)) == 7
		and gs.lauf_zeilen(gs.letzter_lauf)[1].ends_with(Loc.pick("Serie 7", "streak 7")),
		"Lauf beendet: Serie weg, der letzte Lauf nennt sie („%s“)" % gs.lauf_zeilen(gs.letzter_lauf)[1])
	gs.start_run(6)
	_check(gs.serie() == 0 and gs.serie_gespeichert() == 0, "Wiedereinstieg auf Ebene 7: neuer Lauf, Serie 0")
	gs.clear_run()
	gs.letzter_lauf = {}
	gs.tiefste_ebene = 0
