extends SceneTree
## Headless-Selbsttest für Dungeon-Portale: wo sie stehen (DungeonPortale), die
## Portal-Karte (PortalKarte) und der Lauf-Stapel in GameState. Der Haupt-Lauf
## muss nach dem Portal wieder genau so dastehen wie davor, auch wenn
## unterwegs gespeichert und geladen wird.
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/portal_selftest.gd
##
## Dateien schreibt der Test nur auf TEST_PFAD, nie in einen Slot.

const TEST_PFAD := "user://selftest_portal.json"
## Ebenen-Trennung der Ereignis-IDs in "events_used" (wie dungeon_scene.gd).
const ID_VERSATZ := 1000
const PORTAL := DungeonGenerator.EventType.PORTAL

var failures := 0
var _waechter: FehlerWaechter


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	_waechter = FehlerWaechter.anmelden()
	_test_platzierung()
	_test_portal_karte()
	_test_seltene_karten()
	_test_kartenfabrik()
	_test_betreten()
	_test_ruecksprung()
	_test_im_portal()
	_test_praemie()
	_test_abgelehnt()
	_test_speichern_an_jeder_stelle()
	_test_kampf_im_portal()
	_test_dateigroesse()
	_test_niederlage()
	_test_neuer_lauf()
	_test_kaputte_daten()
	_test_koop_gast()
	SaveManager.delete_save(TEST_PFAD)
	failures += _waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Portal-Tests bestanden")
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

func _state() -> Node:
	return load("res://autoload/game_state.gd").new()


## Inhalt als Text zum Vergleichen, über JSON (int und float gelten als gleich).
func _text(wert: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(wert)), "", true)


## Der ganze Spielstand ohne Zeitstempel als Text.
func _stand_text(state: Node) -> String:
	var daten: Dictionary = state.to_save_dict()
	daten.erase("saved_at")
	return _text(daten)


## Erste Stelle, an der sich zwei Stand-Texte unterscheiden (für die Meldung).
func _abweichung(soll: String, ist: String) -> String:
	for i in mini(soll.length(), ist.length()):
		if soll[i] != ist[i]:
			return "%s | %s" % [soll.substr(maxi(0, i - 60), 110), ist.substr(maxi(0, i - 60), 110)]
	return "Länge %d | %d" % [soll.length(), ist.length()]


## Der laufende Lauf als Text, ohne die genannten Felder.
func _lauf_text(state: Node, ohne: Array = []) -> String:
	var daten: Dictionary = state._run_to_dict(state.current_run)
	for feld: String in ohne:
		daten.erase(feld)
	return _text(daten)


## Speichert in die Testdatei und lädt sie in ein frisches GameState; das alte
## wird freigegeben.
func _speichern_und_laden(state: Node) -> Node:
	SaveManager.delete_save(TEST_PFAD)
	if not state.save_game(TEST_PFAD):
		_check(false, "Teststand lässt sich speichern")
	state.free()
	var neu := _state()
	if not neu.load_game(TEST_PFAD) or neu.slot_gesperrt:
		_check(false, "Teststand lässt sich laden")
	return neu


func _portal_ereignis(map: DungeonMap) -> Dictionary:
	for event in map.events:
		if event["type"] == PORTAL:
			return event
	return {}


## Eine echte Ebene mit Portal: {"ebene", "run_seed", "event_id"}. Sucht ab
## Ebene 11, damit Biom, Stufe und Serie etwas hergeben.
func _fundort() -> Dictionary:
	for ebene in range(10, 30):
		for run_seed in range(1, 60):
			if not DungeonPortale.hat_portal(ebene, run_seed):
				continue
			var event := _portal_ereignis(DungeonGenerator.generate(HauptDungeon.karte_fuer(ebene), ebene, -1, -1, run_seed))
			if not event.is_empty():
				return {"ebene": ebene, "run_seed": run_seed, "event_id": ebene * ID_VERSATZ + int(event["id"])}
	_check(false, "eine Ebene mit Portal gefunden")
	return {"ebene": 10, "run_seed": 1, "event_id": 10 * ID_VERSATZ + 5}


## Party und Lauf mitten auf der Ebene, mit Inhalt in jedem Feld des Laufs.
func _voller_lauf(ort: Dictionary) -> Node:
	var state := _state()
	state.party = TestContent.make_party()
	for held: Combatant in state.party:
		held.level = 12
		held.peak_level = 12
	state.tiefste_ebene = 30
	state.echo = {4: 2}
	state.spielzeit_s = 500.0
	var ebene: int = ort["ebene"]
	state.start_run(ebene - ebene % 3, ort["run_seed"])
	state.merchant_orders = [{"type": "hunt", "count": 9, "progress": 2, "reward": {"kind": "gold", "gold": 50}}] as Array[Dictionary]
	while int(state.current_run["floor"]) < ebene:
		state.ebene_wechseln(int(state.current_run["floor"]) + 1)
	var basis := ebene * ID_VERSATZ
	var run: Dictionary = state.current_run
	run["serie"] = 2
	run["defeated"] = [basis + 1, basis + 4]
	run["opened"] = [basis + 2]
	run["events_used"] = [basis + 0]
	run["tresore"] = [ebene]
	run["hinweise"] = [ebene]
	run["schluessel"] = [ebene]
	run["player_pos"] = Vector2(321.5, 98.25)
	run["explored_by_floor"] = {ebene: {Vector2i(3, 4): true, Vector2i(3, 5): true, Vector2i(9, 1): true}}
	run["gegner_by_floor"] = {str(ebene): [[2, 7, 8], [3, 11, 5]]}
	run["blessing"] = &"segen_kraft"
	run["haendler_genutzt"] = {str(basis + 1): [0, 2]}
	state.bilanz_add("gold", 120)
	state.bilanz_add("kaempfe", 3)
	state.bilanz_item(Enums.Rarity.RARE)
	state.party[0].hp = 7
	state.party[1].hp = 0
	state.party[2].mp = 1
	return state


func _werte(state: Node) -> Array:
	return state.party.map(func(h: Combatant) -> Array: return [h.hp, h.mp])


# --- Platzierung ----------------------------------------------------------------

func _test_platzierung() -> void:
	print("Wo Portale stehen:")
	var wuerfe := 0
	var treffer := 0
	var falsche_ebene: Array = []
	for run_seed in range(1, 201):
		for ebene in 60:
			var hat := DungeonPortale.hat_portal(ebene, run_seed)
			if ebene < DungeonPortale.AB_EBENE or (ebene + 1) % 3 == 0:
				if hat:
					falsche_ebene.append(ebene)
			else:
				wuerfe += 1
				treffer += int(hat)
	_check(falsche_ebene.is_empty(), "nie auf den Ebenen 1 bis 3 und nie auf Boss-Ebenen %s" % [falsche_ebene.slice(0, 5)])
	var anteil := float(treffer) / wuerfe
	_check(anteil > 0.08 and anteil < 0.12, "rund 10 %% der normalen Ebenen haben ein Portal (%.1f %% von %d)" % [anteil * 100.0, wuerfe])

	var gebaut := 0
	var portale := 0
	var arenen := 0
	var welt_gleich := true
	var wuerfel_gleich := true
	var ort_ok := true
	var wiederholbar := true
	for ebene in range(0, 40):
		var karte := HauptDungeon.karte_fuer(ebene)
		var ohne := DungeonGenerator.generate(karte, ebene)
		if not _portal_ereignis(ohne).is_empty():
			welt_gleich = false  # die Welt ohne Lauf kennt keine Portale
		var geprueft_mit := 0
		var geprueft_ohne := 0
		for run_seed in range(1, 120):
			var hat := DungeonPortale.hat_portal(ebene, run_seed)
			if (hat and geprueft_mit >= 2) or (not hat and geprueft_ohne >= 1):
				continue
			geprueft_mit += int(hat)
			geprueft_ohne += int(not hat)
			gebaut += 1
			var map := DungeonGenerator.generate(karte, ebene, -1, -1, run_seed)
			# Alles außer dem Portal ist bei jedem Lauf gleich.
			var rest := map.events.filter(func(e: Dictionary) -> bool: return e["type"] != PORTAL)
			welt_gleich = welt_gleich and map.cells == ohne.cells and map.enemies == ohne.enemies \
				and map.chests == ohne.chests and rest == ohne.events and map.spawn == ohne.spawn \
				and map.stairs_cell == ohne.stairs_cell and map.tresor_cell == ohne.tresor_cell
			var event := _portal_ereignis(map)
			var arena: bool = map.ebenen_art == DungeonGenerator.EbenenArt.ARENA
			arenen += int(arena and hat)
			wuerfel_gleich = wuerfel_gleich and event.is_empty() == (not hat or arena) \
				and map.events.size() - rest.size() <= 1
			if event.is_empty():
				continue
			portale += 1
			var zelle: Vector2i = event["cell"]
			var weg: Dictionary = map.distances_from(map.spawn)
			var belegt: Array = [map.spawn, map.stairs_cell, map.tresor_cell, map.boss_cell]
			for liste in [map.enemies, map.chests, ohne.events]:
				for eintrag in liste:
					belegt.append(eintrag["cell"])
			ort_ok = ort_ok and map.is_floor(zelle) and int(weg.get(zelle, -1)) >= DungeonPortale.MIN_ABSTAND \
				and zelle not in belegt and int(event["id"]) == ohne.events.size()
			wiederholbar = wiederholbar and DungeonGenerator.generate(HauptDungeon.karte_fuer(ebene), ebene, -1, -1, run_seed).events == map.events
	_check(portale >= 20 and wuerfel_gleich, "das Portal folgt dem Wurf, höchstens eins je Ebene (%d Portale auf %d Ebenen, %d Arenen ohne)" % [portale, gebaut, arenen])
	_check(welt_gleich, "der Lauf-Seed ändert an der Ebene nichts außer dem Portal")
	_check(ort_ok, "freies, erreichbares Feld mit Abstand zum Start, eigene Ereignis-ID am Ende")
	_check(wiederholbar, "gleicher Lauf, gleiche Ebene: gleiches Portal")

	var portal_im_portal := 0
	for run_seed in range(1, 40):
		var karte := TestContent.portal_karte(12, run_seed, 2)
		for ebene in 3:
			if not _portal_ereignis(DungeonGenerator.generate(karte, ebene, -1, -1, run_seed)).is_empty():
				portal_im_portal += 1
	_check(portal_im_portal == 0, "in einer Portal-Karte steht kein Portal")


# --- Portal-Karte ---------------------------------------------------------------

func _test_portal_karte() -> void:
	print("Portal-Karte (aus Lauf-Seed und Ebene):")
	var zuschlaege := {}
	var laengen := {}
	var gleich := true
	var fremd := true
	var merkmale_ok := true
	var form_ok := true
	var bosse_ok := true
	var kein_portal_boss := ""
	var karten := {}
	var anzahl := 0
	for run_seed in range(1, 101):
		for ebene in [3, 10, 25, 60]:
			anzahl += 1
			var karte := PortalKarte.fuer_portal(run_seed, ebene)
			karten[_text(karte.to_dict())] = true
			gleich = gleich and _text(PortalKarte.fuer_portal(run_seed, ebene).to_dict()) == _text(karte.to_dict())
			zuschlaege[karte.tier - HauptDungeon.stufe(ebene)] = true
			laengen[karte.portal_ebenen] = true
			fremd = fremd and karte.biome != HauptDungeon.biom_fuer(ebene)
			form_ok = form_ok and not karte.legendary and karte.times_completed == 0 and not karte.stufe_fest \
				and karte.haupt_ebene == -1 and not karte.display_name.is_empty() \
				and PortalKarte.ebenen_gesamt(karte) == karte.portal_ebenen + 1
			for id in karte.modifier_ids:
				var merkmal := EnemyLibrary.get_modifier(id)
				merkmale_ok = merkmale_ok and merkmal != null and merkmal.min_tier <= karte.tier
			for lokal in PortalKarte.ebenen_gesamt(karte):
				bosse_ok = bosse_ok and DungeonGenerator.ist_boss_ebene(karte, lokal) == (lokal == karte.portal_ebenen)
			if EnemyFactory.boss_figur_id(karte, karte.portal_ebenen) == &"":
				kein_portal_boss = karte.display_name
	_check(gleich, "%d Karten: gleicher Lauf und gleiche Ebene ergeben dieselbe Karte" % anzahl)
	_check(karten.size() > anzahl * 0.95, "andere Läufe und Ebenen ergeben andere Karten (%d verschiedene)" % karten.size())
	var stufen: Array = zuschlaege.keys()
	stufen.sort()
	_check(stufen == [0, 1, 2, 3], "Stufe 0 bis 3 über der Ebene %s" % [stufen])
	_check(laengen.size() == 2 and laengen.has(1) and laengen.has(2), "ein oder zwei normale Ebenen vor dem Boss")
	_check(fremd, "immer ein anderes Biom als die Haupt-Ebene")
	_check(form_ok, "mit Namen, ohne Echo, ohne Bindung an eine Haupt-Ebene")
	_check(merkmale_ok, "Elite-Merkmale bekannt und für die Stufe freigeschaltet")
	_check(bosse_ok and kein_portal_boss.is_empty(), "Boss genau auf der letzten Ebene, für jede Karte einer da %s" % kein_portal_boss)

	# Echte Ebenen: Treppe auf den normalen, Boss auf der letzten Ebene.
	var ebenen_ok := true
	for run_seed in range(1, 13):
		var karte := PortalKarte.fuer_portal(run_seed, 10)
		for lokal in PortalKarte.ebenen_gesamt(karte):
			var map := DungeonGenerator.generate(karte, lokal)
			ebenen_ok = ebenen_ok and map.has_boss == (lokal == karte.portal_ebenen) \
				and (map.has_boss or map.stairs_cell != Vector2i(-1, -1) or map.ebenen_art == DungeonGenerator.EbenenArt.ARENA)
	_check(ebenen_ok, "die Ebenen der Karte lassen sich bauen: Treppe, am Ende der Boss")

	# Über JSON (Spielstand, Netz): dieselbe Karte mit derselben Welt.
	var rundweg_ok := true
	for run_seed in range(1, 41):
		var karte := PortalKarte.fuer_portal(run_seed, 25)
		var zurueck := DungeonCard.from_dict(JSON.parse_string(JSON.stringify(karte.to_dict())))
		rundweg_ok = rundweg_ok and _text(zurueck.to_dict()) == _text(karte.to_dict()) and zurueck.seed == karte.seed \
			and zurueck.portal_ebenen == karte.portal_ebenen
		if run_seed <= 5:
			rundweg_ok = rundweg_ok and DungeonGenerator.generate(zurueck).cells == DungeonGenerator.generate(karte).cells \
				and EnemyFactory.boss_figur_id(zurueck, karte.portal_ebenen) == EnemyFactory.boss_figur_id(karte, karte.portal_ebenen)
	_check(rundweg_ok, "die Karte übersteht den JSON-Rundweg samt Seed, Ebenen und Boss")


## Seltene Portal-Karten: im Schnitt deutlich bessere Truhen (gleiche Seeds).
func _test_seltene_karten() -> void:
	print("Rarität der Portal-Karte und Truhen:")
	var summe_normal := 0
	var summe_selten := 0
	for i in 40:
		var normal := TestContent.portal_karte(6, 100 + i)
		normal.card_rarity = Enums.Rarity.COMMON
		var selten := DungeonCard.from_dict(normal.to_dict())
		selten.card_rarity = Enums.Rarity.LEGENDARY
		for truhe in DungeonGenerator.generate(normal).chests:
			summe_normal += int(truhe["rarity"])
		for truhe in DungeonGenerator.generate(selten).chests:
			summe_selten += int(truhe["rarity"])
	_check(summe_selten > summe_normal * 1.3, "legendäre Karten haben bessere Truhen (%d gegen %d)" % [summe_selten, summe_normal])


## Die Kartenfabrik unter den Portal-Karten.
func _test_kartenfabrik() -> void:
	print("Kartenfabrik:")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var alle_ok := true
	var biome := {}
	for i in 50:
		var karte := CardFactory.make_card(3, rng)
		biome[karte.biome] = true
		alle_ok = alle_ok and not karte.display_name.is_empty() and karte.tier == 3 and not karte.modifier_ids.is_empty()
		for id in karte.modifier_ids:
			var merkmal := EnemyLibrary.get_modifier(id)
			alle_ok = alle_ok and merkmal != null and merkmal.min_tier <= 3
	_check(alle_ok, "50 Karten: Name, Stufe und gültige Merkmale (min_tier)")
	_check(biome.size() == 2, "Stufe 3: genau zwei Biome freigeschaltet (Wald und Höhle)")


# --- Betreten und Rücksprung ----------------------------------------------------

func _test_betreten() -> void:
	print("Portal betreten:")
	var ort := _fundort()
	var state := _voller_lauf(ort)
	var haupt: Dictionary = state.current_run
	var vorher := _lauf_text(state, ["blessing"])
	var werte := _werte(state)
	var karte := PortalKarte.fuer_portal(ort["run_seed"], ort["ebene"])
	state.flee_grace_enemy = 5
	_check(state.ort_id_aktuell() == ort["ebene"] and not state.im_portal(), "vorher: auf der Haupt-Ebene")
	_check(state.portal_betreten(karte, ort["event_id"], 7), "betreten klappt")
	_check(state.im_portal() and state.current_run["card"] == karte and int(state.current_run["floor"]) == 0
		and not state.current_run["boss_defeated"], "Lauf in der Portal-Karte, erste Ebene")
	_check((state.current_run["defeated"] as Array).is_empty() and (state.current_run["opened"] as Array).is_empty()
		and (state.current_run["events_used"] as Array).is_empty() and (state.current_run["explored_by_floor"] as Dictionary).is_empty()
		and not state.current_run.has("gegner_by_floor"),
		"Gegner, Truhen und Erkundung der Haupt-Ebene gelten hier nicht")
	_check(state.current_run.get("blessing") == &"segen_kraft" and not haupt.has("blessing"),
		"der Segen für den nächsten Kampf geht mit in die Portal-Karte")
	_check(state.current_run["stapel"][0] == haupt and _text(state._run_to_dict(haupt)) == vorher, "der Haupt-Lauf liegt unverändert auf dem Stapel")
	_check(_werte(state) == werte, "keine Heilung beim Betreten %s" % [_werte(state)])
	_check(state.haupt_ebene() == ort["ebene"] and state.ort_id_aktuell() == state.PORTAL_ORT_BASIS + 7,
		"Haupt-Ebene bleibt bekannt, die Ort-ID ist die des Portals")
	_check(state.flee_grace_enemy == -1, "die Flucht-Schonfrist eines Gegners der Haupt-Ebene gilt nicht weiter")
	_check(state.serie() == 0 and state.serie_gespeichert() == 2, "die Serie wirkt in der Portal-Karte nicht, bleibt aber gespeichert")
	_check(state.eigener_lauf_aktiv(), "es ist weiter der eigene Lauf (Laden führt in den Dungeon)")
	state.free()


## Hin und zurück, einmal mit und einmal ohne Erfolg, dazwischen wird im Portal
## alles verändert, was ein Lauf an Feldern hat.
func _test_ruecksprung() -> void:
	print("Rücksprung: der Haupt-Lauf steht wieder da wie zuvor:")
	var ort := _fundort()
	for erfolg in [true, false]:
		var fall := "Erfolg" if erfolg else "Abbruch"
		var state := _voller_lauf(ort)
		var haupt: Dictionary = state.current_run
		var bilanz_vorher: Dictionary = state.current_run["bilanz"].duplicate(true)
		var ohne := ["events_used", "bilanz", "blessing"]
		var vorher := _lauf_text(state, ohne)
		var karte_vorher := _text((haupt["card"] as DungeonCard).to_dict())
		var fortschritt := [state.tiefste_ebene, state.echo.duplicate(), state.chronik_wert("hoechste_ebene")]
		_portal_durchspielen(state, ort, erfolg)
		var werte := _werte(state)
		var ergebnis: Dictionary = state.portal_verlassen(erfolg)
		_check(not state.im_portal() and state.current_run == haupt and not state.current_run.has("portal")
			and not state.current_run.has("stapel"), "%s: zurück im Haupt-Lauf, Stapel und Portal sind weg" % fall)
		_check(_lauf_text(state, ohne) == vorher,
			"%s: besiegte Gegner, Truhen, Position, Erkundung, Serie, Schlüssel, Bestand und Händler wie zuvor" % fall)
		# Dieselben Werte noch einmal am lebenden Lauf, ohne den Weg über die Speicherform.
		_check(state.current_run["player_pos"] == Vector2(321.5, 98.25)
			and (state.current_run["explored_by_floor"][ort["ebene"]] as Dictionary).size() == 3
			and state.current_run["explored_by_floor"][ort["ebene"]].has(Vector2i(9, 1))
			and state.serie() == 2, "%s: Position, Erkundung und Serie im laufenden Spiel" % fall)
		_check(state.current_run.get("blessing") == &"segen_schutz",
			"%s: ein im Portal erhaltener, unbenutzter Segen kommt mit zurück" % fall)
		_check(_text((state.current_run["card"] as DungeonCard).to_dict()) == karte_vorher
			and (state.current_run["card"] as DungeonCard).haupt_ebene == ort["ebene"], "%s: die Karte der Haupt-Ebene gilt wieder" % fall)
		_check(state.current_run["events_used"] == [ort["ebene"] * ID_VERSATZ, ort["event_id"]],
			"%s: das Portal ist verbraucht, sonst kein Ereignis" % fall)
		_check(_werte(state) == werte and state.party[1].hp == 0, "%s: keine Heilung beim Verlassen" % fall)
		_check([state.tiefste_ebene, state.echo, state.chronik_wert("hoechste_ebene")] == fortschritt,
			"%s: Einstieg und Echo unverändert" % fall)
		_check(state.haupt_ebene() == ort["ebene"] and state.ort_id_aktuell() == ort["ebene"] and int(ergebnis["ebene"]) == ort["ebene"],
			"%s: Ort und Rückgabe nennen die Haupt-Ebene" % fall)
		# Bilanz: was vorher drin stand, plus der Gewinn aus dem Portal.
		var bilanz: Dictionary = state.current_run["bilanz"]
		_check(int(bilanz["gold"]) == int(bilanz_vorher["gold"]) + 40 + int(ergebnis["gold"])
			and int(bilanz["kaempfe"]) == int(bilanz_vorher["kaempfe"]) + 2
			and int(bilanz["items"][Enums.Rarity.RARE]) == 1 and int(bilanz["items"].get(Enums.Rarity.EPIC, 0)) == 1
			and int(bilanz["portale"]) == int(erfolg) and is_equal_approx(float(bilanz["start_s"]), float(bilanz_vorher["start_s"])),
			"%s: Bilanz läuft durch (Gold %d, Kämpfe %d)" % [fall, int(bilanz["gold"]), int(bilanz["kaempfe"])])
		# Danach geht es im Haupt-Dungeon normal weiter.
		state.ebene_wechseln(int(ort["ebene"]) + 1)
		_check(int(state.current_run["floor"]) == int(ort["ebene"]) + 1
			and (state.current_run["card"] as DungeonCard).haupt_ebene == int(ort["ebene"]) + 1
			and (state.current_run["events_used"] as Array).is_empty() and not state.im_portal(), "%s: danach geht es weiter hinab" % fall)
		state.free()
	# Im Portal verbraucht (battle_scene.gd entfernt den Eintrag): danach keiner.
	var verbraucht := _voller_lauf(ort)
	verbraucht.portal_betreten(PortalKarte.fuer_portal(ort["run_seed"], ort["ebene"]), ort["event_id"], 1)
	verbraucht.current_run.erase("blessing")
	verbraucht.portal_verlassen(false)
	_check(not verbraucht.current_run.has("blessing"), "ein im Portal verbrauchter Segen ist auch danach weg")
	_check(not verbraucht.portal_betreten(PortalKarte.fuer_portal(ort["run_seed"], ort["ebene"]), ort["event_id"], 1)
		and not verbraucht.im_portal(), "ein verbrauchtes Portal lässt sich nicht noch einmal betreten")
	verbraucht.free()


## Betritt das Portal und spielt bis nach dem Boss (erfolg) oder nur die erste
## Ebene. Ohne Heilung, mit festen Funden.
func _portal_durchspielen(state: Node, ort: Dictionary, erfolg: bool) -> void:
	var karte := PortalKarte.fuer_portal(ort["run_seed"], ort["ebene"])
	state.portal_betreten(karte, ort["event_id"], 1)
	_portal_ebene_spielen(state, 0)
	if not erfolg:
		return
	for lokal in range(1, karte.portal_ebenen + 1):
		state.ebene_wechseln(lokal)
	_portal_boss_besiegen(state)


func _portal_ebene_spielen(state: Node, lokal: int) -> void:
	var run: Dictionary = state.current_run
	run["defeated"].append(lokal * ID_VERSATZ + 3)
	run["opened"].append(lokal * ID_VERSATZ + 1)
	run["events_used"].append(lokal * ID_VERSATZ + 2)
	run["explored_by_floor"][lokal] = {Vector2i(1, 1): true}
	run["gegner_by_floor"] = {str(lokal): [[9, 2, 2]]}
	run["player_pos"] = Vector2(55, 66)
	run["blessing"] = &"segen_schutz"
	run["schluessel"] = [lokal]
	state.bilanz_add("gold", 40)
	state.bilanz_add("kaempfe", 2)
	state.bilanz_item(Enums.Rarity.EPIC)


## Was der Kampf nach dem Sieg über den Portal-Boss bucht (battle_scene.gd).
func _portal_boss_besiegen(state: Node) -> void:
	state.serien_boss_merken(state.party)
	state.current_run["boss_defeated"] = true
	state.boss_besiegt(int(state.current_run["floor"]))


func _test_im_portal() -> void:
	print("In der Portal-Karte:")
	var ort := _fundort()
	var state := _voller_lauf(ort)
	var karte := TestContent.portal_karte(14, 3, 2)
	state.portal_betreten(karte, ort["event_id"])
	var stapel_vorher := _text(state._run_to_dict(state.current_run["stapel"][0]))
	var werte := _werte(state)
	_portal_ebene_spielen(state, 0)
	var bilanz_im_portal: Dictionary = state.current_run["bilanz"]
	state.ebene_wechseln(1)
	_check(int(state.current_run["floor"]) == 1 and state.current_run["card"] == karte and state.im_portal(),
		"Treppe: nächste Ebene derselben Karte")
	_check((state.current_run["defeated"] as Array).is_empty() and (state.current_run["explored_by_floor"] as Dictionary).is_empty()
		and not state.current_run.has("gegner_by_floor") and state.current_run["bilanz"] == bilanz_im_portal,
		"die Daten der Ebene sind weg, die Bilanz läuft weiter")
	_check(_werte(state) == werte, "keine Heilung zwischen den Ebenen")
	state.ebene_wechseln(2)
	var bosse: int = state.chronik_wert("bosse")
	var fortschritt := [state.tiefste_ebene, state.echo.duplicate(), state.chronik_wert("hoechste_ebene"), state.serie_gespeichert()]
	_portal_boss_besiegen(state)
	_check([state.tiefste_ebene, state.echo, state.chronik_wert("hoechste_ebene"), state.serie_gespeichert()] == fortschritt,
		"der Portal-Boss zählt weder für Einstieg, Echo noch Serie")
	_check(state.current_run["boss_zaehlt"] == false and state.serie_nach_abstieg() == 2, "auch das Merkfeld der Serie sagt nein")
	_check(state.chronik_wert("bosse") == bosse + 1 and state.chronik_wert("hoechste_stufe") == EnemyFactory.boss_stufe(karte, 2),
		"in der Chronik zählt er, mit seiner Stufe (%d)" % state.chronik_wert("hoechste_stufe"))
	var gold: int = state.gold
	_check(state.boss_besiegt(14) == {"erstsieg": {}} and state.grosse_bosse.is_empty() and state.gold == gold,
		"in einer Portal-Karte gibt es keinen ersten Sieg über einen großen Boss")
	var ohne_bilanz: Dictionary = state._run_to_dict(state.current_run["stapel"][0])
	var stapel_soll: Dictionary = JSON.parse_string(stapel_vorher)
	ohne_bilanz.erase("bilanz")
	stapel_soll.erase("bilanz")
	_check(_text(ohne_bilanz) == _text(stapel_soll), "der Haupt-Lauf auf dem Stapel bleibt dabei unberührt")
	state.free()


func _test_praemie() -> void:
	print("Abschlussprämie:")
	var ort := _fundort()
	var state := _voller_lauf(ort)
	var karte := PortalKarte.fuer_portal(ort["run_seed"], ort["ebene"])
	_portal_durchspielen(state, ort, true)
	var gold: int = state.gold
	var chronik_gold: int = state.chronik_wert("gold")
	var ergebnis: Dictionary = state.portal_verlassen(true)
	var soll := roundi(Scaling.gold_preis(20, karte.tier) * karte.rarity_loot_mult())
	_check(bool(ergebnis["erfolg"]) and int(ergebnis["gold"]) == soll and state.gold == gold + soll and soll > 0
		and state.chronik_wert("gold") == chronik_gold + soll, "Gold nach Stufe und Rarität der Karte (+%d)" % soll)
	var material: StringName = ergebnis["material_id"]
	_check(int(ergebnis["material_menge"]) == 2 and state.material_count(material) == 2
		and MaterialLibrary.stufe(material) == MaterialLibrary.stufe_fuer_karte(karte.tier),
		"zwei Werkstoffe der passenden Stufe (%s)" % MaterialLibrary.display_name(material))
	_check(state.chronik_wert("portale") == 1 and int(state.lauf_stand()["portale"]) == 1
		and state.lauf_zeilen(state.lauf_stand()).has("Portal-Karten: 1"), "Chronik und Lauf zählen die Karte")
	# Noch einmal verlassen: nichts mehr da.
	var danach := _stand_text(state)
	var nochmal: Dictionary = state.portal_verlassen(true)
	_check(not nochmal["erfolg"] and int(nochmal["gold"]) == 0 and _stand_text(state) == danach, "ein zweites Mal gibt es nichts")
	state.free()

	state = _voller_lauf(ort)
	_portal_durchspielen(state, ort, false)
	gold = state.gold
	ergebnis = state.portal_verlassen(false)
	_check(not ergebnis["erfolg"] and state.gold == gold and state.materials.is_empty() and state.chronik_wert("portale") == 0
		and not state.lauf_zeilen(state.lauf_stand()).any(func(z: String) -> bool: return z.begins_with("Portal-Karten")),
		"vorzeitig verlassen: keine Prämie, zählt nicht")
	state.free()

	# Jede Stufe, jedes Biom: die Prämie nennt immer einen echten Werkstoff.
	var fehlend: Array = []
	for biom: int in Enums.Biome.values():
		for stufe in [1, 4, 12, 30, 75, 140]:
			var probe := TestContent.karte(1, stufe, biom as Enums.Biome)
			var praemie: Dictionary = _skript().portal_praemie(probe)
			if not MaterialLibrary.MATERIALS.has(praemie["material_id"]) or int(praemie["gold"]) <= 0:
				fehlend.append([biom, stufe])
	_check(fehlend.is_empty(), "Prämie in jedem Biom und auf jeder Stufe %s" % [fehlend])


func _skript() -> GDScript:
	return load("res://autoload/game_state.gd")


func _test_abgelehnt() -> void:
	print("Betreten abgelehnt, nichts verändert:")
	var ort := _fundort()
	var karte := TestContent.portal_karte(10, 5)
	var ohne_lauf := _state()
	_check(not ohne_lauf.portal_betreten(karte, 1) and ohne_lauf.current_run.is_empty(), "ohne Lauf")
	var stand := _stand_text(ohne_lauf)
	_check(not ohne_lauf.portal_verlassen(true)["erfolg"] and _stand_text(ohne_lauf) == stand, "Verlassen ohne Lauf bewirkt nichts")
	ohne_lauf.free()
	var state := _voller_lauf(ort)
	var vorher := _stand_text(state)
	_check(not state.portal_betreten(null, 1) and not state.portal_betreten(HauptDungeon.karte_fuer(4), 1)
		and _stand_text(state) == vorher, "keine Karte oder keine Portal-Karte")
	_check(not state.portal_verlassen(true)["erfolg"] and _stand_text(state) == vorher, "Verlassen außerhalb eines Portals bewirkt nichts")
	state.portal_betreten(karte, ort["event_id"])
	vorher = _stand_text(state)
	_check(not state.portal_betreten(TestContent.portal_karte(10, 6), 2) and _stand_text(state) == vorher
		and (state.current_run["stapel"] as Array).size() == 1, "Portal im Portal")
	state.free()


# --- Speichern und Laden --------------------------------------------------------

## Wo _weg speichert und lädt (Index = laufende Nummer des Halts).
const STELLEN := ["nie", "vor dem Portal", "beim Betreten", "mitten im Portal", "vor dem Portal-Boss",
	"nach dem Portal-Boss", "nach dem Rücksprung", "überall"]


## Der ganze Weg (Ebene mit Portal » Portal » Boss » zurück » Treppe), dabei an
## der genannten Stelle über die Datei gespeichert und geladen. Rückgabe: der
## Spielstand am Ende als Text und das Gold.
func _weg(ort: Dictionary, stelle: int, erfolg: bool) -> Dictionary:
	var state := _voller_lauf(ort)
	var schritt := [0]
	var halt := func(s: Node) -> Node:
		schritt[0] += 1
		if stelle != schritt[0] and stelle != STELLEN.size() - 1:
			return s
		var vorher := _stand_text(s)
		var portal: bool = s.im_portal()
		var geladen := _speichern_und_laden(s)
		if _stand_text(geladen) != vorher or geladen.im_portal() != portal:
			_check(false, "%s: der geladene Stand gleicht dem gespeicherten (%s)"
				% [STELLEN[schritt[0]], _abweichung(vorher, _stand_text(geladen))])
		if not geladen.lade_hinweis_text().is_empty():
			_check(false, "%s: Laden ohne Meldung („%s“)" % [STELLEN[schritt[0]], geladen.lade_hinweis_text()])
		return geladen
	state = halt.call(state)
	var karte := PortalKarte.fuer_portal(ort["run_seed"], ort["ebene"])
	state.portal_betreten(karte, ort["event_id"], 3)
	state = halt.call(state)
	_portal_ebene_spielen(state, 0)
	state = halt.call(state)
	if erfolg:
		for lokal in range(1, karte.portal_ebenen + 1):
			state.ebene_wechseln(lokal)
		state = halt.call(state)
		_portal_boss_besiegen(state)
		state = halt.call(state)
	else:
		schritt[0] += 2
	var ergebnis: Dictionary = state.portal_verlassen(erfolg)
	state = halt.call(state)
	var zurueck := _lauf_text(state)
	state.ebene_wechseln(int(ort["ebene"]) + 1)
	var ende := {"stand": _stand_text(state), "gold": state.gold, "praemie": int(ergebnis["gold"]),
		"zurueck": zurueck, "portale": state.chronik_wert("portale")}
	state.free()
	return ende


func _test_speichern_an_jeder_stelle() -> void:
	print("Speichern und Laden an jeder Stelle (echte Datei):")
	var ort := _fundort()
	for erfolg in [true, false]:
		var soll := _weg(ort, 0, erfolg)
		_check((int(soll["praemie"]) > 0) == erfolg and int(soll["portale"]) == int(erfolg),
			"Vergleichsweg ohne Laden, %s" % ("mit Boss-Sieg" if erfolg else "vorzeitig verlassen"))
		for stelle in range(1, STELLEN.size()):
			if not erfolg and stelle in [4, 5]:
				continue
			var ist := _weg(ort, stelle, erfolg)
			_check(ist["stand"] == soll["stand"] and ist["zurueck"] == soll["zurueck"] and ist["gold"] == soll["gold"]
				and ist["portale"] == soll["portale"],
				"%s, geladen %s: gleiches Ende, Prämie genau einmal (Gold %d)"
				% ["Sieg" if erfolg else "Abbruch", STELLEN[stelle], int(ist["gold"])])

	# Typen nach dem Laden: der Haupt-Lauf auf dem Stapel ist wieder lebendig.
	var state := _voller_lauf(ort)
	_portal_durchspielen(state, ort, false)
	state = _speichern_und_laden(state)
	var haupt: Dictionary = state.current_run["stapel"][0]
	_check(haupt["card"] is DungeonCard and (haupt["card"] as DungeonCard).haupt_ebene == ort["ebene"]
		and haupt["player_pos"] is Vector2 and haupt["explored_by_floor"][ort["ebene"]].has(Vector2i(3, 4))
		and typeof(haupt["defeated"][0]) == TYPE_INT and state.current_run.get("blessing") is StringName, "Haupt-Lauf auf dem Stapel: Karte, Position, Felder und IDs mit den richtigen Typen")
	_check(state.current_run["bilanz"] == haupt["bilanz"], "Portal und Haupt-Lauf teilen sich wieder eine Bilanz")
	state.bilanz_add("gold", 5)
	_check(int(haupt["bilanz"]["gold"]) == int(state.current_run["bilanz"]["gold"]), "ein Fund im Portal zählt auch nach dem Laden für den Haupt-Lauf")
	_check(int(state.current_run["run_seed"]) == ort["run_seed"] and int(state.current_run["portal"]["event_id"]) == ort["event_id"]
		and state.ort_id_aktuell() == state.PORTAL_ORT_BASIS + 1, "Lauf-Seed, Ereignis und Ort-ID bleiben")
	# Nach dem Laden steht auf der Haupt-Ebene dasselbe Portal, und es ist verbraucht.
	state.portal_verlassen(false)
	state = _speichern_und_laden(state)
	var event := _portal_ereignis(DungeonGenerator.generate(state.current_run["card"], ort["ebene"], -1, -1, int(state.current_run["run_seed"])))
	_check(not event.is_empty() and ort["ebene"] * ID_VERSATZ + int(event["id"]) in state.current_run["events_used"],
		"nach Rücksprung und Laden bleibt genau dieses Portal verbraucht")
	state.free()


## Fenster-X mitten im Kampf: gespeichert wird der Stand davor, auch im Portal.
func _test_kampf_im_portal() -> void:
	print("Kampf im Portal, Fenster geschlossen:")
	var ort := _fundort()
	var state := _voller_lauf(ort)
	_portal_durchspielen(state, ort, false)
	state.stand_vor_kampf_merken()
	var vorher := _text(state.stand_vor_kampf)
	state.current_run["defeated"].append(77)
	state.current_run["stapel"][0]["defeated"].append(78)
	state.bilanz_add("gold", 999)
	_check(_text(state.stand_vor_kampf) == vorher, "der Stand vor dem Kampf teilt nichts mit dem laufenden, auch nicht auf dem Stapel")
	var neu := _state()
	neu.apply_save_dict(JSON.parse_string(JSON.stringify(state.stand_vor_kampf)))
	_check(neu.im_portal() and 77 not in neu.current_run["defeated"] and 78 not in neu.current_run["stapel"][0]["defeated"],
		"er lädt zurück in die Portal-Karte vor den Kampf")
	state.free()
	neu.free()


func _test_dateigroesse() -> void:
	print("Größe des Stands:")
	var ort := _fundort()
	var state := _voller_lauf(ort)
	var felder := {}
	for x in 60:
		for y in 40:
			felder[Vector2i(x, y)] = true
	state.current_run["explored_by_floor"] = {ort["ebene"]: felder}
	var haupt := _lauf_text(state).length()
	_portal_durchspielen(state, ort, false)
	state.current_run["explored_by_floor"] = {0: felder.duplicate()}
	var portal := _lauf_text(state).length()
	_check(portal < haupt * 2 + 2500, "Portal mit Stapel: höchstens das Doppelte des Haupt-Laufs (%d gegen %d Zeichen)" % [portal, haupt])
	state.portal_verlassen(false)
	_check(_lauf_text(state).length() < haupt + 200, "danach ist der Stand wieder so klein wie zuvor")
	state.free()


# --- Ende des Laufs -------------------------------------------------------------

func _test_niederlage() -> void:
	print("Niederlage in der Portal-Karte beendet den ganzen Lauf:")
	Loc.set_language("de")
	var ort := _fundort()
	for laden in [false, true]:
		var fall := " (geladen)" if laden else ""
		var state := _voller_lauf(ort)
		_portal_durchspielen(state, ort, false)
		if laden:
			state = _speichern_und_laden(state)
		var zeilen: Array[String] = state.niederlage_zeilen()
		_check(zeilen.has("Die Portal-Karte endet mit dem Lauf.") and zeilen.has("Wiedereinstieg bis Ebene 31.")
			and zeilen.has("Serie 2 endet.") and zeilen.has("Erreicht: Ebene %d  ·  Serie 2" % (int(ort["ebene"]) + 1)),
			"der Niederlage-Bildschirm nennt es, mit der Ebene des Haupt-Dungeons" + fall)
		var gold: int = state.gold
		state.clear_run(state.AUSGANG_NIEDERLAGE)
		_check(state.current_run.is_empty() and not state.im_portal() and state.eigener_run.is_empty()
			and not state.to_save_dict().has("current_run"), "kein Lauf mehr da, auch nicht im Spielstand" + fall)
		_check(state.letzter_lauf["ausgang"] == "niederlage" and int(state.letzter_lauf["ebene"]) == int(ort["ebene"]) + 1
			and int(state.letzter_lauf["bilanz"]["gold"]) == 160 and int(state.letzter_lauf["portale"]) == 0,
			"letzter Lauf: Niederlage, Haupt-Ebene, Bilanz mit den Funden aus dem Portal" + fall)
		_check(state.gold == gold and state.materials.is_empty() and state.chronik_wert("portale") == 0, "keine Prämie" + fall)
		_check(state.party.all(func(h: Combatant) -> bool: return h.hp == h.max_hp and h.mp == h.max_mp), "die Party ist geheilt" + fall)
		_check(state.tiefste_ebene == 30 and state.echo == {4: 2}, "Einstieg und Echo bleiben" + fall)
		var neu := _speichern_und_laden(state)
		_check(neu.current_run.is_empty() and not neu.portal_verlassen(true)["erfolg"], "nach dem Laden lässt sich nichts zurückholen" + fall)
		neu.free()
	# Dungeon über das Verlassen-Fenster aufgeben, während man im Portal steht.
	var abbruch := _voller_lauf(ort)
	_portal_durchspielen(abbruch, ort, true)
	abbruch.clear_run()
	_check(abbruch.current_run.is_empty() and abbruch.letzter_lauf["ausgang"] == "abbruch",
		"ein besiegter Portal-Boss macht aus dem Ende des Laufs keinen Sieg im Haupt-Dungeon")
	abbruch.free()


func _test_neuer_lauf() -> void:
	print("Neuer Lauf, andere Portale:")
	var ort := _fundort()
	var state := _voller_lauf(ort)
	_portal_durchspielen(state, ort, false)
	var alt: int = state.current_run["run_seed"]
	state.start_run(int(ort["ebene"]) - int(ort["ebene"]) % 3)
	_check(not state.im_portal() and (state.current_run["events_used"] as Array).is_empty() and int(state.current_run["run_seed"]) != alt,
		"ein neuer Start verwirft Portal und Stapel und würfelt einen neuen Lauf-Seed")
	_check(state.letzter_lauf["ausgang"] == "abbruch" and int(state.letzter_lauf["ebene"]) == int(ort["ebene"]) + 1,
		"der verworfene Lauf wird mit seiner Haupt-Ebene gemerkt")
	var seeds := {}
	var gueltig := true
	var muster := {}
	for i in 30:
		state.start_run()
		var run_seed: int = state.current_run["run_seed"]
		seeds[run_seed] = true
		gueltig = gueltig and run_seed > 0 and run_seed <= 0xFFFFFFFF
		var ebenen: Array = range(60).filter(func(e: int) -> bool: return DungeonPortale.hat_portal(e, run_seed))
		muster[str(ebenen)] = true
	_check(seeds.size() == 30 and gueltig, "30 Läufe: 30 Lauf-Seeds in 32 Bit, nie 0")
	_check(muster.size() >= 28, "die Portale liegen jedes Mal auf anderen Ebenen (%d Muster)" % muster.size())
	state.free()


# --- Kaputte Daten --------------------------------------------------------------

## Setzt den Wert an einem Weg aus Schlüsseln und Indizes.
func _setzen(daten: Variant, weg: Array, wert: Variant) -> void:
	var ziel: Variant = daten
	for i in weg.size() - 1:
		ziel = ziel[weg[i]]
	ziel[weg[-1]] = wert


func _erase(daten: Variant, weg: Array) -> void:
	var ziel: Variant = daten
	for i in weg.size() - 1:
		ziel = ziel[weg[i]]
	(ziel as Dictionary).erase(weg[-1])


## Lädt den Stand und prüft, dass ein spielbarer Zustand herauskommt. Leer =
## in Ordnung, sonst was nicht stimmt.
func _laden_pruefen(daten: Dictionary) -> String:
	var fehler_vorher := _waechter.anzahl
	var state := _state()
	state.apply_save_dict(daten)
	var grund := ""
	if not state._stand_uebernommen or state.party.size() != 4 or state.gold != 777:
		grund = "Stand nicht übernommen"
	elif not state.current_run.is_empty():
		var karte: Variant = state.current_run.get("card")
		if not karte is DungeonCard:
			grund = "Lauf ohne Karte"
		else:
			var ebene := int(state.current_run["floor"])
			if DungeonGenerator.generate(karte, ebene, -1, -1, int(state.current_run["run_seed"])).floor_cells().is_empty():
				grund = "Ebene ohne Boden"
			CardFactory.karten_kopf(karte)
			state.niederlage_zeilen()
			state.portal_verlassen(false)
			state.ebene_wechseln(4)
			state.to_save_dict()
	if grund.is_empty() and _waechter.anzahl > fehler_vorher:
		grund = "%d Skriptfehler" % (_waechter.anzahl - fehler_vorher)
	state.free()
	return grund


func _test_kaputte_daten() -> void:
	print("Unbrauchbare Portal- und Stapel-Daten im Spielstand:")
	var ort := _fundort()
	var state := _voller_lauf(ort)
	state.gold = 777
	_portal_durchspielen(state, ort, false)
	var gut: Dictionary = JSON.parse_string(JSON.stringify(state.to_save_dict()))
	state.free()
	_check(_laden_pruefen(gut).is_empty(), "der unveränderte Stand lädt")

	# Was daraus wird: [Name, Änderung, "leer"/"haupt"/"portal", Vermerk].
	var faelle := [
		["Portal kein Dictionary", func(l: Dictionary) -> void: l["portal"] = 5, "leer", "lauf_verworfen"],
		["Portal ohne Stapel", func(l: Dictionary) -> void: l.erase("stapel"), "leer", "lauf_verworfen"],
		["Stapel ohne Portal", func(l: Dictionary) -> void: l.erase("portal"), "leer", "lauf_verworfen"],
		["Stapel leer", func(l: Dictionary) -> void: l["stapel"] = [], "leer", "lauf_verworfen"],
		["Stapel zu tief", func(l: Dictionary) -> void: l["stapel"].append(l["stapel"][0].duplicate(true)), "leer", "lauf_verworfen"],
		["Stapel im Stapel", func(l: Dictionary) -> void: l["stapel"][0]["stapel"] = [{"floor": 1}], "leer", "lauf_verworfen"],
		["Haupt-Lauf ohne Ebene", func(l: Dictionary) -> void: l["stapel"][0].erase("floor"), "leer", "lauf_verworfen"],
		["Karte fehlt", func(l: Dictionary) -> void: l["portal"].erase("karte"), "haupt", "portal_verworfen"],
		["Karte ohne Stufe", func(l: Dictionary) -> void: l["portal"]["karte"]["tier"] = "viel", "haupt", "portal_verworfen"],
		["Karte mit fremdem Biom", func(l: Dictionary) -> void: l["portal"]["karte"]["biome"] = 77, "haupt", "portal_verworfen"],
		["Karte ohne Ebenen", func(l: Dictionary) -> void: l["portal"]["karte"]["portal_ebenen"] = 0, "haupt", "portal_verworfen"],
		["Ebene hinter dem Boss", func(l: Dictionary) -> void: l["floor"] = 9, "haupt", "portal_verworfen"],
		["Bilanz des Starts fehlt", func(l: Dictionary) -> void: l["portal"].erase("bilanz_start"), "portal", ""],
	]
	for fall in faelle:
		var daten := gut.duplicate(true)
		(fall[1] as Callable).call(daten["current_run"])
		var neu := _state()
		neu.apply_save_dict(daten)
		var ist := "leer" if neu.current_run.is_empty() else ("portal" if neu.im_portal() else "haupt")
		var vermerk: String = fall[3]
		_check(ist == fall[2] and neu.gold == 777 and neu.party.size() == 4
			and (vermerk.is_empty() == neu.lade_hinweis_text().is_empty()) and (vermerk.is_empty() or neu.lade_hinweis.has(vermerk)),
			"%s: %s, „%s“" % [fall[0], ist, neu.lade_hinweis_text()])
		if ist == "haupt":
			_check(int(neu.current_run["floor"]) == ort["ebene"] and neu.current_run["player_pos"] == Vector2(321.5, 98.25)
				and neu.serie() == 2 and ort["event_id"] not in neu.current_run["events_used"],
				"%s: der Lauf geht vor dem Portal weiter, es ist noch offen" % fall[0])
		elif ist == "leer":
			_check(neu.party.all(func(h: Combatant) -> bool: return h.hp == h.max_hp), "%s: der Lauf ist beendet, die Party geheilt" % fall[0])
		neu.free()

	# Jedes Feld einmal mit jedem falschen Typ: laden, Ebene bauen, weiterspielen.
	var wege: Array = []
	for basis: Array in [["current_run"], ["current_run", "portal"], ["current_run", "portal", "karte"],
			["current_run", "portal", "bilanz_start"], ["current_run", "stapel", 0], ["current_run", "stapel", 0, "bilanz"]]:
		var ziel: Variant = gut
		for teil in basis:
			ziel = ziel[teil]
		for feld in (ziel as Dictionary):
			wege.append(basis + [feld])
	var geprueft := 0
	var schlecht: Array[String] = []
	for weg: Array in wege:
		for muell: Variant in [null, "kaputt", [], [[]], {}, {"x": null}, true, -7, 2.5, 99]:
			var daten := gut.duplicate(true)
			_setzen(daten, weg, muell)
			geprueft += 1
			var grund := _laden_pruefen(daten)
			if not grund.is_empty():
				schlecht.append("%s = %s: %s" % ["/".join(weg.slice(1).map(func(t: Variant) -> String: return str(t))), JSON.stringify(muell), grund])
		var ohne := gut.duplicate(true)
		_erase(ohne, weg)
		geprueft += 1
		var grund_ohne := _laden_pruefen(ohne)
		if not grund_ohne.is_empty():
			schlecht.append("%s fehlt: %s" % ["/".join(weg.slice(1).map(func(t: Variant) -> String: return str(t))), grund_ohne])
	for zeile in schlecht:
		printerr("    " + zeile)
	_check(schlecht.is_empty(), "%d verdorbene Stände: jeder lädt spielbar (%d nicht)" % [geprueft, schlecht.size()])


# --- Co-op ----------------------------------------------------------------------

func _test_koop_gast() -> void:
	print("Co-op-Gast und Portale:")
	var ort := _fundort()
	var state := _voller_lauf(ort)
	_portal_durchspielen(state, ort, false)
	var eigener := _lauf_text(state)
	var stand := _text(state.to_save_dict()["current_run"])
	# Der Host ist tiefer und geht mit dem Gast durch ein eigenes Portal.
	state.koop_lauf_beginnen(state.lauf_dict_neu(45, 99))
	_check(not state.im_portal() and state.haupt_ebene() == 45, "Beitritt aus dem eigenen Portal heraus: der Lauf des Hosts gilt")
	_check(_text(state.to_save_dict()["current_run"]) == stand, "gespeichert wird der eigene Lauf mit Portal und Stapel")
	_check(state.portal_betreten(PortalKarte.fuer_portal(99, 45), 45 * ID_VERSATZ + 6, 2) and state.im_portal(), "der Gast geht mit ins Portal des Hosts")
	_check(_text(state.to_save_dict()["current_run"]) == stand, "auch dort steht nur der eigene Lauf im Spielstand")
	var fortschritt := [state.tiefste_ebene, state.echo.duplicate()]
	state.ebene_wechseln(1)
	state.boss_besiegt(1)
	state.portal_verlassen(true)
	_check(state.haupt_ebene() == 45 and not state.im_portal() and state.coop_guest_run
		and 45 * ID_VERSATZ + 6 in state.current_run["events_used"], "zurück auf der Ebene des Hosts, Portal verbraucht")
	state.boss_besiegt(47)
	state.ebene_wechseln(48)
	_check([state.tiefste_ebene, state.echo] == fortschritt, "Einstieg und Echo des Gasts bleiben")
	state.portal_betreten(PortalKarte.fuer_portal(99, 48), 48 * ID_VERSATZ, 3)
	state.koop_lauf_beenden()
	_check(state.im_portal() and _lauf_text(state) == eigener and not state.coop_guest_run,
		"Sitzung endet im Portal des Hosts: der eigene Lauf ist wieder da, samt eigenem Portal")
	state.portal_verlassen(false)
	_check(state.haupt_ebene() == ort["ebene"] and state.current_run["player_pos"] == Vector2(321.5, 98.25), "und führt auf die eigene Haupt-Ebene zurück")
	state.free()
