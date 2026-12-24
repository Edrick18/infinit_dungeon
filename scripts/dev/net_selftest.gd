extends SceneTree
## Headless-Selbsttest fürs Co-op-Netzwerk: Host + Gast als ECHTE
## ENet-Loopback-Verbindung im selben Prozess (kein Mock):
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/net_selftest.gd
##
## Erst eine Session von vorn bis hinten (Helden, Beute, Dungeon, Stadt, Kampf,
## Abstimmung), dann je Thema eine eigene (_runde): Ablehnung, gleiche Ebenen,
## Portale, Trennung mitten im Portal, kaputte Nachrichten.

const TEST_PORT := 34567
const PUMP_LIMIT := 400  # × 10 ms = max. 4 s pro Wartephase

var failures := 0


## Erst nach dem ersten Bild starten: net.gd hängt über UiTheme an Skripten,
## die das Autoload GameState beim Namen nennen. In _init kennt die Engine
## die Autoload-Namen noch nicht; das Laden meldete dann „Identifier not
## found: GameState“ (harmlos, aber als Skriptfehler gezählt).
func _initialize() -> void:
	await process_frame
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_coop_session()
	_test_ablehnungen()
	_test_gleiche_ebene()
	_test_portal_abstimmung()
	_test_portal_abschluss()
	_test_portal_start_gestoert()
	_test_trennung_im_portal()
	_test_portal_praemie_sicher()
	_test_boss_beute_ort()
	_test_grosser_boss_gast()
	_test_schmiede_teile()
	_test_abstimmung_kommen_gehen()
	_test_stand_und_laufende()
	_test_kein_alleingang()
	_test_bilanz_beim_beitritt()
	_test_portal_vorher_benutzt()
	_test_kaputte_nachrichten()
	failures += waechter.fehler_melden()
	var skript_waechter := SkriptWaechter.new()
	OS.add_logger(skript_waechter)
	_test_rohdaten()
	failures += skript_waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Netzwerk-Tests bestanden")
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


func _make_net(gs: Node) -> Node:
	var net: Node = load("res://autoload/net.gd").new()
	net._gs = gs  # GameState injizieren: Host und Gast brauchen je einen eigenen Zustand
	net.autosave = false  # der echte Spielstand darf im Test nie angefasst werden
	return net


func _make_gs() -> Node:
	# Nicht im Baum » _ready() (und damit load_game) läuft nie: frischer Zustand.
	return load("res://autoload/game_state.gd").new()


## Pumpt alle Netze, bis `done` true liefert oder das Limit reißt.
func _pump(nets: Array, done: Callable) -> bool:
	for i in PUMP_LIMIT:
		for net in nets:
			net._process(0.016)
		if done.call():
			return true
		OS.delay_msec(10)
	return false


func _test_coop_session() -> void:
	print("Co-op-Session (Handshake, Helden-Transfer, Beute, Trennung):")
	# Ohne diesen Wächter würde ein Compile-Fehler in net.gd alle Checks
	# überspringen und die Suite fälschlich "OK" melden.
	var net_script: Script = load("res://autoload/net.gd")
	_check(net_script != null and net_script.can_instantiate(), "net.gd kompiliert")
	if net_script == null or not net_script.can_instantiate():
		return
	var host_gs := _make_gs()
	host_gs.party.append(Combatant.from_dict({"name": "Gastgeber", "level": 5}))
	var host := _make_net(host_gs)
	var guest_gs := _make_gs()
	var guest_hero := Combatant.from_dict({"name": "Reisende Lyra", "level": 3})
	guest_gs.party.append(guest_hero)
	# Inventar des Gast-Helden und der Vorrat des Gasts (bleibt zu Hause).
	for id in [&"heiltrank", &"heiltrank", &"manatrank"]:
		guest_hero.item_einstecken(id)
	guest_gs.add_consumable(&"heiltrank", 5)
	var guest := _make_net(guest_gs)

	# Lambdas fangen lokale Werte per KOPIE — Flags müssen deshalb in ein
	# Dictionary (per Referenz), sonst sieht der Test die Signale nie.
	var flags := {"accepted": false, "gains": false, "rejection": ""}

	# --- Hosten + Beitreten (UPnP im Test aus — kein Router, kein Thread) ---
	_check(host.host_game(TEST_PORT, false), "Host öffnet die Welt auf Port %d" % TEST_PORT)
	guest.join_accepted.connect(func() -> void: flags["accepted"] = true)
	_check(guest.join_game("127.0.0.1", TEST_PORT, guest_hero), "Gast startet den Beitritt")
	_check(_pump([host, guest], func() -> bool: return flags["accepted"]),
		"Handshake kommt durch (welcome empfangen)")

	# --- Helden-Transfer: Gast-Held sitzt in der Host-Party, aber nie im Save ---
	_check(host_gs.party.size() == 2, "Gast-Held belegt einen Party-Slot beim Host")
	var transferred: Combatant = host_gs.party[1] if host_gs.party.size() > 1 else null
	_check(transferred != null and transferred.display_name == "Reisende Lyra"
		and transferred.level == 3, "Held kommt mit Name und Level an")
	_check(transferred != null and transferred.has_meta(&"guest_peer"),
		"Gast-Held ist als Gast markiert")
	_check(transferred != null and transferred.items == [&"heiltrank", &"heiltrank", &"manatrank"]
		and host_gs.consumables.is_empty(),
		"Gast-Held bringt sein Inventar mit, der Vorrat des Gasts reist nicht mit")
	_check(host_gs.to_save_dict()["party"].size() == 1,
		"Host-Spielstand enthält den Gast-Helden NICHT")
	_check(guest.roster.size() == 2, "Gast sieht das volle Roster")
	var guest_flags := 0
	for entry in guest.roster:
		if entry.get("guest", false):
			guest_flags += 1
	_check(guest_flags == 1, "genau ein Roster-Eintrag ist als Gast markiert")

	# --- Beute-Heimnahme: XP/Gold/Materialien landen im Gast-Spielstand ---
	var gold_before: int = guest_gs.gold
	guest.gains_received.connect(func(_gains: Dictionary) -> void: flags["gains"] = true)
	var ids: Array = host.guest_ids()
	_check(ids.size() == 1, "Host kennt genau einen Gast")
	host.award_guest(ids[0], {"xp": 50, "gold": 30, "materials": {"eisenerz": 2}, "items": []})
	_check(_pump([host, guest], func() -> bool: return flags["gains"]), "Beute-Paket kommt an")
	_check(guest_gs.gold == gold_before + 30, "Gold wandert in den Gast-Spielstand")
	_check(guest_gs.material_count(&"eisenerz") == 2, "Materialien wandern mit")
	_check(guest_hero.xp > 0 or guest_hero.level > 3, "XP landet auf dem mitgebrachten Helden")
	# Boss-Medaille und eigener Einstieg: Der Gast wächst mit, höchstens um einen
	# Abschnitt, und nur durch Bosse des Haupt-Dungeons. Ab hier zählt gains_received
	# die Pakete.
	_check(guest_gs.tiefste_ebene == 0, "vor dem ersten Boss hat der Gast nur Ebene 1 als Einstieg")
	var beute: Array = []
	guest.gains_received.connect(func(gains: Dictionary) -> void: beute.append(gains))
	# [Boss-Ebene (Index), Portal-Boss?, tiefste Ebene danach, neuer Einstieg in der Anzeige (0 = keiner)]
	for fall in [[8, true, 0, 0], [8, false, 3, 4], [8, false, 6, 7], [2, false, 6, 0], [7, false, 6, 0]]:
		beute.clear()
		host.award_guest(ids[0], {"xp": 0, "gold": 0, "materials": {}, "items": [], "medaillen": 1,
			"boss": true, "boss_ebene": fall[0], "portal": fall[1]})
		_check(_pump([host, guest], func() -> bool: return beute.size() == 1) and guest_gs.tiefste_ebene == fall[2]
			and int(beute[0].get("neuer_einstieg", 0)) == fall[3],
			"%s auf Ebene %d: tiefster besiegter Boss danach Ebene %d" % ["Portal-Boss" if fall[1] else "Boss", fall[0] + 1, fall[2]])
	_check(guest_gs.medaillen_gesamt == 5 and guest_gs.chronik_wert("bosse") == 5,
		"Boss-Medaillen und Chronik landen im Gast-Spielstand")

	# --- Dungeon teilen: Angebot » Beitritt » Welt-Sync » Positionen ---
	print("Dungeon-Beitritt & Welt-Sync:")
	host_gs.tiefste_ebene = 6
	host_gs.start_run(6, 4242)  # Host beginnt tiefer (Ebene 7)
	var offer_flags := {"host": "", "ebene": -1, "joined": false, "updated": false}
	guest.dungeon_offered.connect(func(host_name: String, ebene: int) -> void:
		offer_flags["host"] = host_name
		offer_flags["ebene"] = ebene)
	guest.dungeon_joined.connect(func() -> void: offer_flags["joined"] = true)
	guest.run_updated.connect(func() -> void: offer_flags["updated"] = true)
	_check(guest.offener_dungeon().is_empty(), "vorher ist kein Dungeon offen")
	host.notify_dungeon_opened()
	_check(_pump([host, guest], func() -> bool: return offer_flags["host"] != ""),
		"Gast bekommt das Dungeon-Angebot")
	_check(offer_flags["host"] == "Gastgeber" and offer_flags["ebene"] == 6
		and guest.offener_dungeon() == {"host": "Gastgeber", "ebene": 6, "in_portal": false},
		"Angebot nennt den Host-Namen und den Index seiner Ebene")
	guest.request_dungeon_join()
	_check(_pump([host, guest], func() -> bool: return offer_flags["joined"]),
		"Dungeon-Zustand kommt beim Gast an")
	var host_card: DungeonCard = host_gs.current_run["card"]
	var guest_card: DungeonCard = guest_gs.current_run.get("card")
	_check(guest_card != null and guest_card.to_dict() == host_card.to_dict() and guest_card.haupt_ebene == 6
		and guest_gs.current_run["run_seed"] == host_gs.current_run["run_seed"],
		"Gast baut dieselbe Karte selbst (gleicher Welt-Seed, gleicher Lauf-Seed)")
	_check(guest_gs.coop_guest_run, "Gast-Run ist als Co-op-Run markiert")
	_check(int(guest_gs.current_run.get("floor", -1)) == 6 and guest_gs.haupt_ebene() == 6,
		"Gast steigt auf der Ebene des Hosts ein (Ebene 7), nicht auf Ebene 1")

	# Gast-Held-Abgleich: Punkte/Skills, die der Gast danach ändert, kommen an;
	# HP und Session-Name beim Host bleiben.
	var lokal: Combatant = guest.my_local_hero()
	var kopie: Combatant = host.guest_hero(host.guest_ids()[0])
	_check(lokal != null and kopie != null, "lokaler Gast-Held und Host-Kopie vorhanden")
	if lokal != null and kopie != null:
		kopie.hp = maxi(1, kopie.max_hp / 2)
		var hp_kopie := kopie.hp
		lokal.stat_points = 7
		lokal.stats.strength += 5
		var neuer_skill := Skill.new()
		neuer_skill.display_name = "Abgleich-Test"
		neuer_skill.blocks = [BlockLibrary.get_block(&"src_weapon")] as Array[SkillBlock]
		lokal.skills.insert(0, neuer_skill)
		guest.held_abgleichen()
		_check(_pump([host, guest], func() -> bool: return kopie.stat_points == 7),
			"Host übernimmt den neuen Stand des Gast-Helden")
		_check(kopie.stats.strength == lokal.stats.strength and kopie.skills[0].display_name == "Abgleich-Test",
			"Werte und Skills (gleiche Skill-Nummern) stimmen überein")
		_check(kopie.hp == hp_kopie and kopie.display_name == "Reisende Lyra" and kopie.has_meta(&"guest_peer"),
			"HP, Session-Name und Gast-Markierung bleiben beim Host")
		lokal.skills.remove_at(0)
		guest.held_abgleichen()
		_pump([host, guest], func() -> bool: return kopie.skills.size() == lokal.skills.size())
		# Kampf-Item: Der Host setzt es an der Kopie ein und meldet es — der
		# Gast zieht es beim Original ab. Nichts verdoppelt sich, nichts fehlt.
		_check(kopie.items == lokal.items and lokal.items.size() == 3, "vor dem Kampf: Kopie und Original tragen dasselbe")
		_check(kopie.item_nehmen(&"heiltrank"), "Host: der Gast-Held nutzt einen Heiltrank aus seinem Inventar")
		host.send_to_guest(host.guest_ids()[0], "item_used", {"id": "heiltrank"})
		_check(_pump([host, guest], func() -> bool: return lokal.items.size() == 2),
			"der Verbrauch kommt beim Gast an")
		_check(lokal.items == [&"heiltrank", &"manatrank"] and kopie.items == lokal.items
			and guest_gs.consumable_count(&"heiltrank") == 5 and host_gs.consumables.is_empty(),
			"genau ein Trank weg, beim Helden des Gasts — sein Vorrat und der des Hosts bleiben unberührt")
		# Der Gast packt um (im Dungeon zwischen seinen Helden): der Host erfährt es.
		lokal.item_einstecken(&"gegengift")
		guest.held_abgleichen()
		_check(_pump([host, guest], func() -> bool: return kopie.items.size() == 3) and kopie.items == lokal.items,
			"Abgleich überträgt das Inventar %s" % [kopie.items])
		# Eine Meldung für ein Item, das der Gast nicht trägt, nimmt ihm nichts.
		host.send_to_guest(host.guest_ids()[0], "item_used", {"id": "belebungselixier"})
		guest.held_abgleichen()
		lokal.stat_points = 8
		guest.held_abgleichen()
		_pump([host, guest], func() -> bool: return kopie.stat_points == 8)
		_check(lokal.items.size() == 3 and kopie.items == lokal.items, "fremde Verbrauchsmeldung: Inventar unverändert")
	_check(not guest_gs.to_save_dict().has("current_run"),
		"Co-op-Run wird NIE in den Gast-Spielstand geschrieben")

	# Welt-Update: der Host besiegt einen Gegner, der Gast sieht es.
	host_gs.current_run["defeated"].append(6001)
	host.notify_run_update()
	_check(_pump([host, guest], func() -> bool: return offer_flags["updated"]),
		"Welt-Update erreicht den Gast")
	_check(guest_gs.current_run["defeated"] == [6001],
		"besiegter Gegner ist auch beim Gast abgehakt")
	# Welt-Zustand einer ANDEREN Ebene bleibt beim Gast außen vor.
	offer_flags["updated"] = false
	host_gs.ebene_wechseln(8)
	host_gs.current_run["defeated"] = [8002]
	host_gs.current_run["boss_defeated"] = true
	host.notify_run_update()
	_check(_pump([host, guest], func() -> bool: return guest.offener_dungeon()["ebene"] == 8),
		"der Gast erfährt, dass der Host auf Ebene 9 ist")
	_ruhen_netze([host, guest])
	_check(not offer_flags["updated"] and guest_gs.current_run["defeated"] == [6001] and not guest_gs.current_run["boss_defeated"]
		and guest_gs.haupt_ebene() == 6, "Welt-Zustand der Host-Ebene 9 überschreibt den Gast auf Ebene 7 nicht")
	host_gs.ebene_wechseln(6)
	host_gs.current_run["defeated"] = [6001]
	# Truhen und Ereignisse sind PRO SPIELER (DQ9-Grotten): der Schrein des Hosts bleibt für den Gast.
	guest_gs.current_run["events_used"] = [6007]
	host_gs.current_run["events_used"].append(6003)
	host_gs.current_run["opened"].append(6004)
	offer_flags["updated"] = false
	host.notify_run_update()
	_check(_pump([host, guest], func() -> bool: return offer_flags["updated"]),
		"zweites Welt-Update erreicht den Gast")
	_check(guest_gs.current_run["events_used"] == [6007] and guest_gs.current_run["opened"].is_empty(),
		"Truhen und Ereignisse bleiben pro Spieler (Host-Schrein nicht beim Gast verbraucht)")

	# Positions-Sync in beide Richtungen (über den Host als Drehscheibe).
	guest.update_presence(Vector2(96, 64), 6)
	_check(_pump([host, guest], func() -> bool:
		return host.remote_players.get("Reisende Lyra", {}).get("pos", Vector2.ZERO) == Vector2(96, 64)),
		"Host sieht die Position des Gasts")
	host.update_presence(Vector2(200, 120), 7)
	_check(_pump([host, guest], func() -> bool:
		return guest.remote_players.has("Gastgeber")),
		"Gast sieht die Position des Hosts")
	_check(int(guest.remote_players.get("Gastgeber", {}).get("floor", -1)) == 7 and guest.host_ort == 7
		and guest.host_am_ort(7) and not guest.host_am_ort(6),
		"Ebenen-Info wandert mit (Kampf-Beitritt, Treppe und Portal brauchen sie)")

	# Koop Phase 1: gemeinsame Stadt — Ort, Blickrichtung, Ausrüstung, Gebäude.
	print("Stadt-Präsenz:")
	var stadt_pos := Vector2(1.5, 2.0) * float(guest.STADT_PX)
	guest.update_presence(stadt_pos, guest.ORT_STADT, 1.25)
	_check(_pump([host, guest], func() -> bool:
		return int(host.remote_players.get("Reisende Lyra", {}).get("floor", -9)) == host.ORT_STADT),
		"Host sieht den Gast auf dem Stadtplatz")
	var lyra: Dictionary = host.remote_players.get("Reisende Lyra", {})
	_check(is_equal_approx(float(lyra.get("blick", 0.0)), 1.25), "Blickrichtung kommt mit")
	_check((lyra.get("aus", {}) as Dictionary).get("bekannt", false), "Ausrüstung kommt mit (%s)" % [lyra.get("aus", {})])
	_check(host.spieler_am_ort(host.ORT_STADT) == ["Reisende Lyra"], "spieler_am_ort: der Gast steht in der Stadt")
	_check(host.guests_on_floor(6).is_empty(), "wer in der Stadt steht, kämpft im Dungeon nicht mit")
	OS.delay_msec(100)
	guest.update_presence(stadt_pos, guest.ORT_STADT, 1.25, "schmiede")
	_check(_pump([host, guest], func() -> bool:
		return String(host.remote_players.get("Reisende Lyra", {}).get("drin", "")) == "schmiede"),
		"Gebäude betreten geht raus, auch ohne Bewegung")
	OS.delay_msec(100)
	guest.update_presence(stadt_pos + Vector2(40, 0), guest.ORT_STADT, 1.25)
	_check(_pump([host, guest], func() -> bool:
		return (host.remote_players.get("Reisende Lyra", {}).get("pos", Vector2.ZERO) as Vector2).x > stadt_pos.x + 30.0),
		"Bewegung in der Stadt kommt an")
	_check((host.remote_players["Reisende Lyra"].get("aus", {}) as Dictionary).get("bekannt", false),
		"Ausrüstung bleibt bekannt, auch wenn sie nicht jedes Mal mitkommt")
	host.dungeon_praesenz_loeschen()
	_check(host.remote_players.has("Reisende Lyra"), "Dungeon zu: wer in der Stadt steht, bleibt sichtbar")
	# Zurück auf Ebene 7 für die folgenden Tests.
	OS.delay_msec(100)
	guest.update_presence(Vector2(96, 64), 6)
	_check(_pump([host, guest], func() -> bool:
		return int(host.remote_players.get("Reisende Lyra", {}).get("floor", -9)) == 6),
		"Gast wieder im Dungeon (Ebene 7)")

	# Kampf-Beitritt: Nur Gäste auf DERSELBEN Ebene kämpfen mit.
	print("Kampf-Beitritt (gleiche Ebene):")
	_check(host.guests_on_floor(6).size() == 1,
		"Gast auf Ebene 7 wird in Kämpfe auf Ebene 7 gezogen")
	_check(host.guests_on_floor(8).is_empty(),
		"auf Ebene 9 kämpft der Gast NICHT mit")
	var fighter_id: int = host.guests_on_floor(6)[0]
	var fighter: Combatant = host.guest_hero(fighter_id)
	_check(fighter != null and fighter.display_name == "Reisende Lyra",
		"guest_hero liefert den mitkämpfenden Helden")
	# Schrein/Opferstein des Gasts wirkt auf seinen Helden beim Host.
	fighter.hp = maxi(1, fighter.max_hp / 4)
	var hp_vorher := fighter.hp
	guest.send_to_host("guest_event", {"art": "heilung"})
	_check(_pump([host, guest], func() -> bool: return fighter.hp > hp_vorher),
		"Heilschrein des Gasts heilt seinen Helden beim Host")
	fighter.hp = fighter.max_hp
	guest.send_to_host("guest_event", {"art": "opfer"})
	_check(_pump([host, guest], func() -> bool: return fighter.hp < fighter.max_hp),
		"Opferstein des Gasts kostet seinen Helden beim Host HP")

	# Bereit-Abstimmung: beide auf Ebene 7 » Treppe nur gemeinsam.
	print("Bereit-Abstimmung:")
	host.update_presence(Vector2(30, 30), 6)
	_check(_pump([host, guest], func() -> bool:
		return int(guest.remote_players.get("Gastgeber", {}).get("floor", -1)) == 6),
		"Host steht jetzt auch auf Ebene 7")
	var ende := {"host": {}, "guest": {}}
	host.abstimmung_beendet.connect(func(d: Dictionary) -> void: ende["host"] = d)
	guest.abstimmung_beendet.connect(func(d: Dictionary) -> void: ende["guest"] = d)
	_check(host.abstimmung_starten("treppe", 6), "Treppe mit Mitspieler auf der Ebene » Abstimmung")
	_check(_pump([host, guest], func() -> bool: return not guest.abstimmung.is_empty()),
		"Gast sieht die Abstimmung")
	_check(guest.abstimmung.get("teilnehmer", []).size() == 2 and "Gastgeber" in guest.abstimmung["ja"],
		"Teilnehmer: Host und Gast, der Host ist bereit")
	guest.abstimmung_antworten(true)
	_check(_pump([host, guest], func() -> bool:
		return not ende["host"].is_empty() and not ende["guest"].is_empty()),
		"Ergebnis kommt bei beiden an")
	_check(bool(ende["host"].get("ok", false)) and bool(ende["guest"].get("ok", false))
		and String(ende["guest"].get("art", "")) == "treppe", "alle bereit » die Treppe gilt")
	ende["host"] = {}
	ende["guest"] = {}
	_check(guest.abstimmung_starten("boss", 6), "Gast schlägt den Bosskampf vor")
	_check(_pump([host, guest], func() -> bool: return not host.abstimmung.is_empty()),
		"Host sieht den Vorschlag des Gasts")
	host.abstimmung_antworten(false)
	_check(_pump([host, guest], func() -> bool: return not ende["guest"].is_empty()),
		"Ablehnung kommt beim Gast an")
	_check(not bool(ende["guest"].get("ok", true)) and String(ende["guest"].get("nein", "")) == "Gastgeber",
		"ein Nein beendet die Abstimmung (wer: Gastgeber)")
	# Allein am Ort: Auch dann fragt der Gast den Host, der allein weiß, wer wo steht.
	ende["guest"] = {}
	_check(guest.abstimmung_starten("treppe", 9) and _pump([host, guest], func() -> bool: return not ende["guest"].is_empty())
		and not ende["guest"]["ok"] and ende["guest"]["grund"] == "host_fehlt", "Treppe, wo der Host nicht steht » abgelehnt")
	ende["guest"] = {}
	_check(guest.abstimmung_starten("portal_zurueck", 9) and _pump([host, guest], func() -> bool: return not ende["guest"].is_empty())
		and ende["guest"]["ok"] and ende["guest"]["teilnehmer"] == ["Reisende Lyra"] and host.abstimmung.is_empty(),
		"nur ihn selbst betrifft es » sofort frei, ohne Abstimmung")
	_check(not host.abstimmung_starten("treppe", 9), "Host allein auf einer Ebene » keine Abstimmung")
	var battle_flags := {"started": {}, "ended": {}}
	guest.coop_battle_started.connect(func(data: Dictionary) -> void:
		battle_flags["started"] = data)
	guest.coop_battle_ended.connect(func(data: Dictionary) -> void:
		battle_flags["ended"] = data)
	host.broadcast("battle_started", {"host": "Gastgeber",
		"fighters": ["Reisende Lyra"], "is_boss": false})
	_check(_pump([host, guest], func() -> bool:
		return not (battle_flags["started"] as Dictionary).is_empty()),
		"Kampf-Start erreicht den Gast")
	_check("Reisende Lyra" in (battle_flags["started"] as Dictionary).get("fighters", []),
		"der Gast weiß, dass sein Held mitkämpft")
	_check(not (guest.laufender_kampf as Dictionary).is_empty(),
		"der Gast merkt sich den laufenden Kampf (falls er gerade nicht im Dungeon ist)")
	host.broadcast("battle_ended", {"victory": true})
	_check(_pump([host, guest], func() -> bool:
		return not (battle_flags["ended"] as Dictionary).is_empty()),
		"Kampf-Ende erreicht den Gast")
	_check((guest.laufender_kampf as Dictionary).is_empty(), "nach dem Kampf ist nichts mehr gemerkt")

	# Gast verlässt den Dungeon: Run verworfen, Avatar verschwindet beim Host.
	guest.leave_map()
	_check(_pump([host, guest], func() -> bool:
		return not host.remote_players.has("Reisende Lyra")),
		"nach dem Verlassen ist der Gast-Avatar beim Host weg")
	_check(guest_gs.current_run.is_empty() and not guest_gs.coop_guest_run,
		"der Gast-Run wird lokal verworfen")
	_check(guest.is_online() and guest.offener_dungeon().get("host", "") == "Gastgeber",
		"der Dungeon des Hosts bleibt offen, er kann wieder beitreten")

	# Freie Namen: Kollision mit dem Host-Helden bekommt einen Beinamen.
	print("Namens-Kollision (freie Helden-Namen):")
	var twin_gs := _make_gs()
	var twin_hero := Combatant.from_dict({"name": "Gastgeber", "level": 2})
	twin_gs.party.append(twin_hero)
	var twin := _make_net(twin_gs)
	var twin_flags := {"ok": false}
	twin.join_accepted.connect(func() -> void: twin_flags["ok"] = true)
	var twin_angebot: Array = []
	twin.dungeon_offered.connect(func(wer: String, ebene: int) -> void: twin_angebot.append([wer, ebene]))
	twin.join_game("127.0.0.1", TEST_PORT, twin_hero)
	_check(_pump([host, guest, twin], func() -> bool: return twin_flags["ok"]),
		"Namensvetter des Hosts darf trotzdem joinen")
	var session_names: Array[String] = []
	for member in host_gs.party:
		session_names.append(member.display_name)
	_check("Gastgeber (Gast)" in session_names,
		"Kollision wird zum Session-Namen 'Gastgeber (Gast)'")
	_check(twin.my_hero_name() == "Gastgeber (Gast)",
		"der Gast kennt seinen Session-Namen (welcome/your_name)")
	_check(_pump([host, guest, twin], func() -> bool: return not twin_angebot.is_empty())
		and twin_angebot == [["Gastgeber", 6]], "läuft beim Host schon ein Dungeon, bekommt der Neue das Angebot sofort")
	twin.stop()
	_check(_pump([host], func() -> bool: return host_gs.party.size() == 2),
		"Namensvetter verlässt die Session sauber")
	twin.free()
	twin_gs.free()

	# --- Volle Party lehnt weitere Gäste ab ---
	host_gs.party.append(Combatant.from_dict({"name": "Dummy A", "level": 1}))
	host_gs.party.append(Combatant.from_dict({"name": "Dummy B", "level": 1}))
	var late_gs := _make_gs()
	var late_hero := Combatant.from_dict({"name": "Zu Spät", "level": 2})
	late_gs.party.append(late_hero)
	var late := _make_net(late_gs)
	late.join_rejected.connect(func(reason: String) -> void: flags["rejection"] = reason)
	late.join_game("127.0.0.1", TEST_PORT, late_hero)
	_check(_pump([host, guest, late], func() -> bool: return flags["rejection"] != ""),
		"volle Party » Beitritt wird abgelehnt")
	_check(host_gs.party.size() == 4, "abgelehnter Gast landet nie in der Party")

	# --- Trennung: Gast geht, Host räumt den Slot wieder frei ---
	guest.abstimmung = {"id": 99, "art": "treppe"}  # hängengebliebene Tafel
	guest.stop()
	_check(guest.abstimmung.is_empty() and guest.remote_players.is_empty() and guest.roster.is_empty()
		and guest.offener_dungeon().is_empty(), "Gast räumt beim Trennen Abstimmung, Mitspieler, Roster und Angebot auf")
	_check(_pump([host], func() -> bool: return host_gs.party.size() == 3),
		"nach der Trennung ist der Gast-Slot wieder frei")
	var still_there := false
	for member in host_gs.party:
		if member.has_meta(&"guest_peer"):
			still_there = true
	_check(not still_there, "kein Gast-Held bleibt zurück")
	_check(guest_gs.party.size() == 1 and guest_gs.party[0] == guest_hero,
		"das lokale Original des Gast-Helden bleibt unberührt")

	late.stop()
	host.stop()
	late.free()
	guest.free()
	host.free()
	late_gs.free()
	guest_gs.free()
	host_gs.free()


# --- Runde: Host und Gäste nach dem Handschlag -----------------------------------

## Host „Wirt“ mit Gästen („Lyra“, „Kai“), jeder mit eigenem Zustand. Was die
## Netze melden, steht je Netz in _post(net): Arrays, denn Lambdas fangen lokale
## Werte per Kopie. Die Dungeon-Szene fehlt hier; ihre Aufrufe (Präsenz,
## notify_run_update, Ebenenwechsel nach der Abstimmung) macht der Test selbst.
class Runde:
	var host: Node
	var host_gs: Node
	var gaeste: Array[Node] = []
	var gaeste_gs: Array[Node] = []
	var port := 0

	func netze() -> Array:
		return [host] + gaeste


const GAST_NAMEN := ["Lyra", "Kai"]
var _naechster_port := TEST_PORT + 1


func _runde(anzahl: int) -> Runde:
	var r := Runde.new()
	r.port = _naechster_port
	_naechster_port += 1
	r.host_gs = _make_gs()
	r.host_gs.party.append(Combatant.from_dict({"name": "Wirt", "level": 6}))
	r.host = _make_net(r.host_gs)
	_mithoeren(r.host)
	_check(r.host.host_game(r.port, false), "Host öffnet Port %d" % r.port)
	for i in anzahl:
		var gs := _make_gs()
		var held := Combatant.from_dict({"name": GAST_NAMEN[i], "level": 4})
		gs.party.append(held)
		var gast := _make_net(gs)
		_mithoeren(gast)
		r.gaeste.append(gast)
		r.gaeste_gs.append(gs)
		gast.join_game("127.0.0.1", r.port, held)
		_check(_pump(r.netze(), func() -> bool: return _post(gast)["dabei"].size() == 1),
			"%s ist in der Session" % GAST_NAMEN[i])
	return r


func _schliessen(r: Runde) -> void:
	for net in r.gaeste + [r.host]:
		net.stop()
		net.free()
	for gs in r.gaeste_gs + [r.host_gs]:
		gs.free()


func _mithoeren(net: Node) -> void:
	var post := {"dabei": [], "abgelehnt": [], "angebot": [], "beitritt": [], "stand": [], "ende": [],
		"portal_an": [], "portal_aus": [], "kampf": [], "kampf_ende": [], "nachricht": [], "beute": []}
	net.set_meta(&"post", post)
	net.join_accepted.connect(func() -> void: post["dabei"].append(true))
	net.join_rejected.connect(func(grund: String) -> void: post["abgelehnt"].append(grund))
	net.dungeon_offered.connect(func(wer: String, ebene: int) -> void: post["angebot"].append([wer, ebene]))
	net.dungeon_joined.connect(func() -> void: post["beitritt"].append(true))
	net.run_updated.connect(func() -> void: post["stand"].append(true))
	net.abstimmung_beendet.connect(func(daten: Dictionary) -> void: post["ende"].append(daten))
	net.portal_gestartet.connect(func(ort: int) -> void: post["portal_an"].append(ort))
	net.portal_beendet.connect(func(ort: int) -> void: post["portal_aus"].append(ort))
	net.coop_battle_started.connect(func(daten: Dictionary) -> void: post["kampf"].append(daten))
	net.coop_battle_ended.connect(func(daten: Dictionary) -> void: post["kampf_ende"].append(daten))
	net.message_received.connect(func(wer: int, art: String, daten: Dictionary) -> void:
		post["nachricht"].append([wer, art, daten]))
	net.gains_received.connect(func(beute: Dictionary) -> void: post["beute"].append(beute))


func _post(net: Node) -> Dictionary:
	return net.get_meta(&"post")


## Letztes Ergebnis einer Abstimmung, das bei diesem Netz ankam ({} = keins).
func _ende(net: Node) -> Dictionary:
	return {} if _post(net)["ende"].is_empty() else _post(net)["ende"].back()


## Wartet auf ein neues Abstimmungs-Ergebnis bei allen `wer`; vorher
## _ende_vergessen rufen.
func _ende_abwarten(r: Runde, wer: Array) -> bool:
	return _pump(r.netze(), func() -> bool:
		return wer.all(func(net: Node) -> bool: return not _post(net)["ende"].is_empty()))


func _ende_vergessen(r: Runde) -> void:
	for net in r.netze():
		_post(net)["ende"].clear()


## Eine Weile pumpen, wenn NICHTS passieren soll (dann gibt es kein Signal, auf
## das man warten könnte).
func _ruhen(r: Runde, runden := 15) -> void:
	for i in runden:
		for net in r.netze():
			net._process(0.016)
		OS.delay_msec(5)


## Was die Dungeon-Szene beim Start und je Bild meldet.
func _szene(net: Node, gs: Node, pos := Vector2(96, 64)) -> void:
	if net.role == net.Role.HOST:
		net.notify_run_update()
	net.update_presence(pos, gs.ort_id_aktuell())


## Wo der Host einen Gast sieht (Ort-ID, -99 = gar nicht).
func _gesehen(r: Runde, wer: String) -> int:
	return int(r.host.remote_players.get(wer, {}).get("floor", -99))


## Host beginnt einen Lauf auf einer Einstiegsebene (Index 0, 3, 6 …).
func _lauf_beginnen(r: Runde, ebene: int, run_seed: int) -> void:
	r.host_gs.tiefste_ebene = maxi(int(r.host_gs.tiefste_ebene), ebene)
	r.host_gs.start_run(ebene, run_seed)
	r.host.notify_dungeon_opened()
	_szene(r.host, r.host_gs)


## Gast i tritt bei; true, wenn beide Seiten ihn dort sehen, wo der Host steht,
## und die Antwort auf seine erste Anfrage (state_request) da ist.
func _beitreten(r: Runde, i: int) -> bool:
	var gast := r.gaeste[i]
	var gs := r.gaeste_gs[i]
	gast.request_dungeon_join()
	if not _pump(r.netze(), func() -> bool: return gs.coop_guest_run):
		return false
	var stand: Array = _post(gast)["stand"]
	var bisher := stand.size()
	_szene(gast, gs)
	var ort: int = r.host_gs.ort_id_aktuell()
	return _pump(r.netze(), func() -> bool:
		return stand.size() > bisher and _gesehen(r, gast.my_hero_name()) == ort and gast.host_ort == ort and gs.ort_id_aktuell() == ort)


## Erster Lauf-Seed ab `ab_seed`, bei dem auf der Ebene wirklich ein Portal
## steht: [Lauf-Seed, Ebenen-ID des Portals].
func _portal_suchen(ebene: int, ab_seed := 1) -> Array:
	for run_seed in range(ab_seed, ab_seed + 400):
		if not DungeonPortale.hat_portal(ebene, run_seed):
			continue
		for ereignis in DungeonGenerator.generate(HauptDungeon.karte_fuer(ebene), ebene, -1, -1, run_seed).events:
			if ereignis["type"] == DungeonGenerator.EventType.PORTAL:
				return [run_seed, ebene * 1000 + int(ereignis["id"])]
	return [0, -1]


## Alle an einem Ort gehen durchs Portal (Vorschlag vom Host).
func _ins_portal(r: Runde, event_id: int) -> bool:
	r.host.portal_anfragen(r.host_gs.ort_id_aktuell(), event_id)
	var drin := func() -> bool: return r.host_gs.im_portal() and r.gaeste_gs[0].im_portal()
	if not _pump(r.netze(), func() -> bool: return not r.gaeste[0].abstimmung.is_empty()):
		return false
	r.gaeste[0].abstimmung_antworten(true)
	return _pump(r.netze(), drin)


## Alles, was eine Ebene ausmacht, als Text zum Vergleichen: Grundriss, Inhalt,
## Gegnerstufe und Boss-Figur.
func _abdruck(karte: DungeonCard, ebene: int, run_seed: int) -> String:
	var map := DungeonGenerator.generate(karte, ebene, -1, -1, run_seed)
	return var_to_str([map.width, map.height, map.cells, map.spawn, map.has_boss, map.boss_cell, map.stairs_cell,
		map.enemies, map.chests, map.events, map.tresor_cell, map.schluessel_id, map.ebenen_art, map.arena_wellen,
		map.arena_treppe, map.arena_truhe, karte.biome, karte.sonderregel, karte.modifier_ids,
		DungeonGenerator.gegner_stufe(karte, ebene),
		EnemyFactory.boss_figur_id(karte, ebene) if map.has_boss else &""])


func _lauf_abdruck(gs: Node) -> String:
	var run: Dictionary = gs.current_run
	return _abdruck(run["card"], int(run["floor"]), int(run["run_seed"]))


# --- Ablehnung beim Handschlag ------------------------------------------------------

func _test_ablehnungen() -> void:
	print("Ablehnung beim Handschlag (Version, Welt, Held):")
	var r := _runde(0)
	var host := r.host
	var welt: int = host.welt_pruefsumme
	_check(welt == HauptDungeon.pruefsumme() and welt >= 0, "der Host prüft gegen die Prüfsumme seiner Welt")
	var version: int = host.PROTOCOL_VERSION
	var text_version := "Spielversionen passen nicht zusammen (Host: %d, Gast: %d)."
	var text_welt := "Dungeon-Version passt nicht."
	var text_held := "Held konnte nicht übertragen werden."
	# [Fall, geänderte Felder des hello (null = fehlt), erwarteter Grund]
	var faelle := [
		["ältere Protokollversion", {"version": version - 1, "welt": null}, text_version % [version, version - 1]],
		["Version fehlt", {"version": null}, text_version % [version, 0]],
		["Version als Text", {"version": str(version)}, text_version % [version, 0]],
		["andere Welt-Prüfsumme", {"welt": welt + 1}, text_welt],
		["Welt-Prüfsumme fehlt", {"welt": null}, text_welt],
		["Welt-Prüfsumme als Text", {"welt": str(welt)}, text_welt],
		["Held mit falschen Typen", {"hero": {"name": 7, "level": "x"}}, text_held],
		["Held ohne Namen", {"hero": {"name": "", "level": 3}}, text_held],
		["Held fehlt", {"hero": null}, text_held],
		["Held mit Level 0", {"hero": {"name": "Null", "level": 0}}, text_held],
	]
	for fall in faelle:
		var gs := _make_gs()
		var held := Combatant.from_dict({"name": "Fremder", "level": 3})
		gs.party.append(held)
		var fremder := _make_net(gs)
		_mithoeren(fremder)
		fremder.join_game("127.0.0.1", r.port, held)
		fremder._hello_sent = true  # das echte hello bleibt aus, das geänderte geht von Hand raus
		_pump([host, fremder], func() -> bool:
			return fremder._server_peer.get_state() == ENetPacketPeer.STATE_CONNECTED and host._guests.size() == 1)
		var hello := {"version": version, "welt": welt, "name": "Fremder", "hero": held.to_dict()}
		for feld in fall[1]:
			if fall[1][feld] == null:
				hello.erase(feld)
			else:
				hello[feld] = fall[1][feld]
		fremder._send(fremder._server_peer, "hello", hello)
		var kam := _pump([host, fremder], func() -> bool:
			return not _post(fremder)["abgelehnt"].is_empty() and not fremder.is_online() and host._guests.is_empty())
		_check(kam and _post(fremder)["abgelehnt"] == [fall[2]] and _post(fremder)["dabei"].is_empty(),
			"%s » abgelehnt und getrennt: %s" % [fall[0], _post(fremder)["abgelehnt"]])
		_check(r.host_gs.party.size() == 1 and host.guest_ids().is_empty(), "%s: kein Platz in der Party belegt" % fall[0])
		fremder.stop()
		fremder.free()
		gs.free()
	# Derselbe Weg, den das Spiel geht: Der Gast rechnet eine andere Welt aus.
	var anders_gs := _make_gs()
	var anders_held := Combatant.from_dict({"name": "Alte Welt", "level": 3})
	anders_gs.party.append(anders_held)
	var anders := _make_net(anders_gs)
	_mithoeren(anders)
	anders.welt_pruefsumme = welt + 1
	anders.join_game("127.0.0.1", r.port, anders_held)
	_check(_pump([host, anders], func() -> bool: return not _post(anders)["abgelehnt"].is_empty() and not anders.is_online())
		and _post(anders)["abgelehnt"] == [text_welt], "Gast mit anderer Welt kommt nicht herein")
	# Gleiche Welt beim zweiten Versuch: Die Ablehnung hinterlässt nichts.
	anders.welt_pruefsumme = -1
	anders.join_game("127.0.0.1", r.port, anders_held)
	_check(_pump([host, anders], func() -> bool: return _post(anders)["dabei"].size() == 1)
		and r.host_gs.party.size() == 2, "mit gleicher Welt klappt derselbe Gast danach")
	# Ein zweites hello ändert nichts mehr.
	anders._send(anders._server_peer, "hello", {"version": version, "welt": welt, "hero": {"name": "Doppelt", "level": 1}})
	_ruhen_netze([host, anders])
	_check(r.host_gs.party.size() == 2 and r.host_gs.party[1].display_name == "Alte Welt", "zweites hello: kein zweiter Held")
	anders.stop()
	_pump([host], func() -> bool: return host._guests.is_empty())
	# Wer nie hello sagt, kann nichts auslösen und fliegt nach der Frist.
	r.host_gs.start_run(0, 5)
	anders.join_game("127.0.0.1", r.port, anders_held)
	anders._hello_sent = true
	_pump([host, anders], func() -> bool:
		return anders._server_peer.get_state() == ENetPacketPeer.STATE_CONNECTED and host._guests.size() == 1)
	for art in ["join_dungeon", "state_request", "vote_request", "guest_contact", "pos"]:
		anders._send(anders._server_peer, art, {"art": "treppe", "floor": 0, "enemy": 1})
	_ruhen_netze([host, anders])
	_check(_post(host)["nachricht"].is_empty() and host.abstimmung.is_empty() and host.remote_players.is_empty()
		and not anders_gs.coop_guest_run, "ohne hello gilt keine Nachricht")
	for peer_id in host._guests:
		host._guests[peer_id]["joined_ms"] -= host.HELLO_TIMEOUT_MS + 1
	_check(_pump([host, anders], func() -> bool: return host._guests.is_empty() and not anders.is_online()),
		"ohne hello trennt der Host nach der Frist")
	anders.stop()
	anders.free()
	anders_gs.free()
	_schliessen(r)


func _ruhen_netze(netze: Array, runden := 15) -> void:
	for i in runden:
		for net in netze:
			net._process(0.016)
		OS.delay_msec(5)


# --- Erster Sieg über einen großen Boss im Stand des Gasts ---------------------------

## Der Gast erkennt den Boss selbst aus boss_ebene und portal; er zählt nur,
## wenn er nach der Gutschrift im eigenen Einstieg liegt.
func _test_grosser_boss_gast() -> void:
	print("Großer Boss: erster Sieg im Stand des Gasts:")
	var r := _runde(1)
	var lyra := r.gaeste[0]
	var gs := r.gaeste_gs[0]
	# [eigener Einstieg vorher, Boss-Ebene (Index), Portal?, erwarteter Boss]
	for fall in [[0, 14, false, &""], [0, 17, false, &""], [12, 14, true, &""], [12, 14, false, &"ahnin"], [15, 14, false, &""],
			[60, 74, false, &""], [72, 74, false, &"glocke"], [75, 77, false, &""]]:
		gs.tiefste_ebene = fall[0]
		var gold: int = gs.gold
		var bekannt: int = gs.grosse_bosse.size()
		var level: int = gs.party[0].level
		_post(lyra)["beute"].clear()
		r.host.award_guest(r.host.guest_ids()[0], {"xp": 100000, "gold": 10, "materials": {}, "items": [], "medaillen": 0,
			"boss": true, "boss_ebene": fall[1], "portal": fall[2]})
		var kam := _pump(r.netze(), func() -> bool: return _post(lyra)["beute"].size() == 1)
		var erstsieg: Dictionary = _post(lyra)["beute"][0].get("erstsieg", {}) if kam else {}
		_check(kam and erstsieg.get("id", &"") == fall[3] and gs.gold == gold + 10 + int(erstsieg.get("gold", 0))
			and gs.grosse_bosse.size() == bekannt + (0 if fall[3] == &"" else 1),
			"Einstieg bis Ebene %d, %s auf Ebene %d: %s" % [int(fall[0]) + 1, "Portal-Boss" if fall[2] else "Boss", int(fall[1]) + 1,
				"zählt, +%d Gold" % int(erstsieg.get("gold", 0)) if fall[3] != &"" else "zählt nicht"])
		# Wächst der Einstieg, gibt es die Wahl des Bosses, über den er gewachsen ist.
		var waechst: bool = not fall[2] and int(fall[1]) + 1 > int(fall[0])
		var wahl_ebene: int = int(fall[0]) + 2
		_check(gs.boss_wahlen.size() == (1 if waechst else 0) and (not waechst or (int(gs.boss_wahlen[0]["ebene"]) == wahl_ebene
			and gs.boss_wahlen[0]["nur_einstieg"] == (wahl_ebene != int(fall[1])))),
			"dazu %s" % ("die Wahl der Ebene %d" % (wahl_ebene + 1) if waechst else "keine Wahl"))
		gs.boss_wahlen.clear()
		if fall[3] != &"":
			_check(int(gs.grosse_bosse.get(fall[3], {}).get("level", 0)) == level and gs.party[0].level > level,
				"gemerkt ist das Party-Level vor den Sieg-XP (%d, danach %d)" % [level, gs.party[0].level])
	_check(gs.material_count(&"rune_legendaer") == 1 and r.host_gs.grosse_bosse.is_empty() and r.host_gs.boss_wahlen.is_empty(),
		"Rune im eigenen Stand, der Stand des Hosts bleibt")
	_check(gs.essenzen_frei(&"ahnin") == 1 and gs.essenzen_frei(&"glocke") == 1 and gs.essenzen_frei(&"koenig") == 0
		and r.host_gs.essenzen_frei(&"ahnin") == 0, "je erstem Sieg hat der Gast eine eigene Boss-Essenz, der Host keine")
	_schliessen(r)


## Gehobene und geprägte Teile: am Helden des Gasts und in der Beute vom Host.
func _test_schmiede_teile() -> void:
	print("Teile aus der Schmiede im Netz:")
	var r := _runde(1)
	var lyra := r.gaeste[0]
	var gs := r.gaeste_gs[0]
	var ring := ItemLibrary.make_item(&"ring", 9)
	ring.affixes = [ItemLibrary.get_affix(&"boss_kristall_splitter")] as Array[Affix]
	ring.affix_rolls = [1.4] as Array[float]
	ring.essenz = &"ahnin"
	ring.hebungen = 2
	ring.herkunft_level = 3
	var held: Combatant = gs.party[0]
	held.equipment[Enums.EquipSlot.AMULET] = ring
	lyra.held_abgleichen()
	var kopie: Combatant = r.host.guest_hero(r.host.guest_ids()[0])
	var kam := _pump(r.netze(), func() -> bool: return kopie.equipment.has(Enums.EquipSlot.AMULET))
	_check(kam and (kopie.equipment[Enums.EquipSlot.AMULET] as ItemInstance).to_dict() == ring.to_dict(), "der Host sieht das Teil des Gasts mit allen Feldern")
	# Das Aufnehmen fragt den Auto-Verkauf, den es ohne Autoloads nicht gibt: nur gelesen.
	var gewinn: Dictionary = lyra._gewinn_lesen(JSON.parse_string(JSON.stringify({"gold": 1, "items": [ring.to_dict()]})))
	_check(gewinn["items"].size() == 1 and ItemInstance.from_dict(gewinn["items"][0]).to_dict() == ring.to_dict(),
		"Beute vom Host behält beim Gast alle Felder")
	_schliessen(r)


# --- Host und Gast bauen dieselbe Ebene ----------------------------------------------

func _test_gleiche_ebene() -> void:
	print("Host und Gast bauen dieselbe Ebene:")
	var r := _runde(1)
	var lyra_gs := r.gaeste_gs[0]
	# Verschiedene Spielstände: Echo und Fortschritt dürfen die Welt nicht ändern.
	r.host_gs.echo = {3: 4}
	lyra_gs.echo = {1: 7, 3: 9}
	lyra_gs.tiefste_ebene = 0
	# Lauf-Seed am oberen Rand von 32 Bit: Er muss exakt durch JSON kommen.
	var fund := _portal_suchen(6, 0xFFFFFFFF - 399)
	_check(int(fund[1]) >= 0, "Lauf-Seed nahe 2^32 mit Portal auf Ebene 7 gefunden (%d)" % fund[0])
	_lauf_beginnen(r, 6, int(fund[0]))
	_check(_beitreten(r, 0), "Lyra steht beim Host")
	_check(int(lyra_gs.current_run["run_seed"]) == int(fund[0]) and lyra_gs.current_run["run_seed"] is int,
		"der Lauf-Seed kommt exakt an")
	for ebene in [6, 7, 8]:
		if ebene > 6:
			for gs: Node in [r.host_gs, lyra_gs]:
				gs.ebene_wechseln(ebene)
		_check(_lauf_abdruck(r.host_gs) == _lauf_abdruck(lyra_gs),
			"Ebene %d: Grundriss, Gegner, Truhen, Ereignisse, Stufe%s gleich" % [ebene + 1, " und Boss-Figur" if ebene == 8 else ""])
	_check(r.host_gs.current_run["card"].times_completed == 4 and lyra_gs.current_run["card"].times_completed == 0
		and not lyra_gs.current_run["card"].legendary,
		"Boss-Ebene: beim Host zählt sein Echo, beim Gast keins, auch nicht sein eigenes")
	# Gegenprobe: Der Abdruck merkt einen anderen Lauf-Seed (dort steht kein Portal) und eine andere Ebene.
	var ohne_portal := int(fund[0]) - 1
	while DungeonPortale.hat_portal(6, ohne_portal):
		ohne_portal -= 1
	_check(_abdruck(HauptDungeon.karte_fuer(6), 6, int(fund[0])) != _abdruck(HauptDungeon.karte_fuer(6), 6, ohne_portal)
		and _abdruck(HauptDungeon.karte_fuer(6), 6, ohne_portal) != _abdruck(HauptDungeon.karte_fuer(7), 7, ohne_portal),
		"Gegenprobe: der Vergleich unterscheidet Lauf-Seeds und Ebenen")
	# Gegner-Bestand: Der Host würfelt, der Gast übernimmt ihn zahlengenau.
	for gs: Node in [r.host_gs, lyra_gs]:
		gs.ebene_wechseln(9)
	var map := DungeonGenerator.generate(r.host_gs.current_run["card"], 9, -1, -1, int(fund[0]))
	var bestand := GegnerNachschub.bestand(r.host_gs.current_run, map, 9, 1000)
	bestand.append([500, map.spawn.x, map.spawn.y])
	r.host_gs.current_run["defeated"] = [9000 + int(bestand[0][0])]
	_szene(r.host, r.host_gs)
	_szene(r.gaeste[0], lyra_gs)
	_check(_pump(r.netze(), func() -> bool: return lyra_gs.current_run.has("gegner_by_floor"))
		and lyra_gs.current_run["gegner_by_floor"] == r.host_gs.current_run["gegner_by_floor"]
		and lyra_gs.current_run["defeated"] == r.host_gs.current_run["defeated"],
		"Gegner-Bestand samt Nachschub und Besiegten ist gleich")
	_schliessen(r)


# --- Portal: Abstimmung ---------------------------------------------------------------

func _test_portal_abstimmung() -> void:
	print("Portal-Abstimmung (allein, Host fehlt, Nein, verbraucht, Ja):")
	var r := _runde(2)
	var host := r.host
	var lyra := r.gaeste[0]
	var lyra_gs := r.gaeste_gs[0]
	var kai := r.gaeste[1]
	var kai_gs := r.gaeste_gs[1]
	var fund := _portal_suchen(3)
	var event_id := int(fund[1])
	var portal_ort: int = host.PORTAL_ORT_BASIS + 3
	_lauf_beginnen(r, 3, int(fund[0]))
	_check(host.portal_anfragen(3, event_id) == host.PORTAL_ALLEIN and host.abstimmung.is_empty(),
		"Host allein auf der Ebene: keine Abstimmung")
	_check(_beitreten(r, 0), "Lyra ist mit dem Host auf Ebene 4")
	kai.update_presence(Vector2(40, 40), kai.ORT_STADT)
	_pump(r.netze(), func() -> bool: return _gesehen(r, "Kai") == host.ORT_STADT)

	# --- Der Host ist nicht auf dieser Ebene ---
	r.host_gs.ebene_wechseln(4)
	_szene(host, r.host_gs)
	_pump(r.netze(), func() -> bool: return lyra.host_ort == 4)
	_check(lyra_gs.haupt_ebene() == 3, "geht der Host allein tiefer, bleibt der Gast, wo er ist")
	_check(lyra.portal_anfragen(3, event_id) == lyra.PORTAL_HOST_FEHLT and not lyra.host_am_ort(3),
		"Portal ohne den Host auf der Ebene: PORTAL_HOST_FEHLT")
	_ruhen(r)
	_check(host.abstimmung.is_empty() and _post(lyra)["ende"].is_empty(), "dabei geht keine Anfrage raus")
	# Wettlauf: Der Host ist eben gegangen, die Meldung noch unterwegs.
	lyra.host_ort = 3
	_check(lyra.portal_anfragen(3, event_id) == lyra.PORTAL_ABSTIMMUNG and _ende_abwarten(r, [lyra])
		and not _ende(lyra)["ok"] and _ende(lyra)["grund"] == "host_fehlt", "der Host lehnt selbst ab, wenn er dort nicht steht")
	_ende_vergessen(r)
	lyra.send_to_host("vote_request", {"art": "treppe", "floor": 3})
	_check(_ende_abwarten(r, [lyra]) and _ende(lyra)["grund"] == "host_fehlt", "ebenso die Treppe")
	_check(not lyra_gs.im_portal() and not r.host_gs.im_portal() and host.abstimmung.is_empty(), "niemand ist im Portal")
	r.host_gs.ebene_wechseln(3)
	_szene(host, r.host_gs)
	_pump(r.netze(), func() -> bool: return lyra.host_ort == 3)

	# --- Ein Nein, von beiden Seiten ---
	_ende_vergessen(r)
	_check(lyra.portal_anfragen(3, event_id) == lyra.PORTAL_ABSTIMMUNG
		and _pump(r.netze(), func() -> bool: return not host.abstimmung.is_empty()), "Lyra schlägt das Portal vor")
	_check(host.abstimmung["art"] == "portal" and int(host.abstimmung["event_id"]) == event_id
		and host.abstimmung["teilnehmer"].size() == 2 and "Kai" not in host.abstimmung["teilnehmer"],
		"es stimmen nur die beiden auf der Ebene ab: %s" % [host.abstimmung["teilnehmer"]])
	_ruhen(r)
	_check(kai.abstimmung.is_empty(), "wer in der Stadt steht, sieht keine Abstimmung")
	host.abstimmung_antworten(false)
	_check(_ende_abwarten(r, [lyra, host]) and not _ende(lyra)["ok"] and _ende(lyra)["nein"] == "Wirt"
		and not _ende(host)["ok"], "Nein des Hosts beendet sie")
	_ende_vergessen(r)
	_check(host.portal_anfragen(3, event_id) == host.PORTAL_ABSTIMMUNG
		and _pump(r.netze(), func() -> bool: return not lyra.abstimmung.is_empty()), "der Host schlägt das Portal vor")
	lyra.abstimmung_antworten(false)
	_check(_ende_abwarten(r, [lyra, host]) and _ende(host)["nein"] == "Lyra", "Nein des Gasts beendet sie")
	_ruhen(r)
	_check(not r.host_gs.im_portal() and not lyra_gs.im_portal() and r.host_gs.current_run["events_used"].is_empty()
		and lyra_gs.current_run["events_used"].is_empty() and lyra._portal_frist_ms == 0,
		"nach einem Nein ist das Portal unbenutzt und niemand wartet auf eine Karte")

	# --- Portal, das es nicht (mehr) gibt ---
	for fall in [["verbraucht", event_id, true], ["ID einer anderen Ebene", 4001, false], ["ohne ID", -1, false]]:
		_ende_vergessen(r)
		r.host_gs.current_run["events_used"] = [event_id] if fall[2] else []
		lyra.portal_anfragen(3, int(fall[1]))
		_check(_ende_abwarten(r, [lyra]) and _ende(lyra)["grund"] == "portal_weg" and host.abstimmung.is_empty(),
			"%s » „Portal ist schon benutzt“ statt einer Abstimmung" % fall[0])
	r.host_gs.current_run["events_used"] = []

	# --- Alle bereit ---
	_ende_vergessen(r)
	var angebote_kai: int = _post(kai)["angebot"].size()
	host.update_presence(Vector2(320, 96), 3)
	lyra.update_presence(Vector2(300, 100), 3)
	lyra.portal_anfragen(3, event_id)
	_pump(r.netze(), func() -> bool: return not host.abstimmung.is_empty())
	host.abstimmung_antworten(true)
	_check(r.host_gs.im_portal() and _post(host)["portal_an"] == [portal_ort], "alle bereit: der Host ist sofort im Portal")
	_check(host.guests_on_floor(portal_ort).size() == 1 and host.guests_on_floor(3).is_empty(),
		"der nächste Kampf im Portal schließt Lyra ein, noch bevor ihre Meldung da ist")
	_check(_pump(r.netze(), func() -> bool: return lyra_gs.im_portal()) and _post(lyra)["portal_an"] == [portal_ort],
		"portal_start führt Lyra hinein")
	_check(r.host_gs.ort_id_aktuell() == portal_ort and lyra_gs.ort_id_aktuell() == portal_ort,
		"die Ort-ID ist %d: Basis + Index der Haupt-Ebene" % portal_ort)
	var karte_host: DungeonCard = r.host_gs.current_run["card"]
	var karte_lyra: DungeonCard = lyra_gs.current_run["card"]
	_check(karte_lyra.to_dict() == karte_host.to_dict() and karte_host.to_dict() == PortalKarte.fuer_portal(int(fund[0]), 3).to_dict(),
		"beide haben dieselbe Portal-Karte (%s)" % karte_host.display_name)
	var gleich := true
	for ebene in karte_host.portal_ebenen + 1:
		gleich = gleich and _abdruck(karte_host, ebene, int(fund[0])) == _abdruck(karte_lyra, ebene, int(fund[0]))
	_check(gleich, "alle %d Ebenen der Portal-Karte sind bei beiden gleich" % (karte_host.portal_ebenen + 1))
	_check(lyra_gs.haupt_ebene() == 3 and lyra_gs._haupt_lauf()["player_pos"] == Vector2(300, 100)
		and r.host_gs._haupt_lauf()["player_pos"] == Vector2(320, 96), "jeder merkt sich seine Stelle am Portal")
	_check(lyra.host_ort == portal_ort and lyra._portal_frist_ms == 0, "Lyra weiß, wo der Host ist, und wartet nicht mehr")

	# --- Beitritt, während der Host im Portal ist ---
	print("Beitritt während eines Portals:")
	_check(_pump(r.netze(), func() -> bool: return bool(kai.offener_dungeon().get("in_portal", false)))
		and _post(kai)["angebot"].size() == angebote_kai, "Kai erfährt davon still (kein neues Angebot): %s" % [kai.offener_dungeon()])
	kai.request_dungeon_join()
	_check(_pump(r.netze(), func() -> bool: return not kai._beitritt_offen), "seine Anfrage wird beantwortet")
	_ruhen(r)
	_check(not kai_gs.coop_guest_run and kai_gs.current_run.is_empty() and _post(kai)["beitritt"].is_empty()
		and kai.offener_dungeon()["in_portal"], "der Beitritt ist gesperrt, das Angebot bleibt")
	_check(_gesehen(r, "Kai") == host.ORT_STADT, "der Host hält ihn nicht für beigetreten")

	# --- Zweite Ebene der Portal-Karte: Zustand gilt je Ebene ---
	print("In der Portal-Karte:")
	_szene(host, r.host_gs)
	_szene(lyra, lyra_gs)
	_ruhen(r)
	_ende_vergessen(r)
	_check(host.abstimmung_starten("treppe", portal_ort)
		and _pump(r.netze(), func() -> bool: return not lyra.abstimmung.is_empty()), "Treppe: Abstimmung im Portal")
	lyra.abstimmung_antworten(true)
	_check(_ende_abwarten(r, [host, lyra]) and _ende(lyra)["ok"] and int(_ende(lyra)["floor"]) == portal_ort, "beide gehen hinab")
	r.host_gs.ebene_wechseln(1)
	r.host_gs.current_run["defeated"] = [1002]
	_szene(host, r.host_gs)
	_ruhen(r)
	_check(lyra_gs.current_run["defeated"].is_empty(), "der Stand der zweiten Ebene gilt nicht für die erste")
	lyra_gs.ebene_wechseln(1)
	_szene(lyra, lyra_gs)
	_check(_pump(r.netze(), func() -> bool: return lyra_gs.current_run["defeated"] == [1002]),
		"unten angekommen holt Lyra ihn nach (state_request)")

	# --- Abbruch ohne besiegten Boss: Net holt den Gast zurück ---
	print("Portal verlassen ohne Boss-Sieg:")
	var gold_vorher: int = lyra_gs.gold
	r.host_gs.portal_verlassen(false)
	_szene(host, r.host_gs, Vector2(320, 96))
	_check(_post(host)["portal_aus"] == [portal_ort] and _gesehen(r, "Lyra") == 3, "der Host meldet portal_end und rechnet Lyra auf Ebene 4")
	_check(_pump(r.netze(), func() -> bool: return not lyra_gs.im_portal()) and _post(lyra)["portal_aus"] == [portal_ort]
		and lyra_gs.ort_id_aktuell() == 3 and lyra_gs.current_run["player_pos"] == Vector2(300, 100),
		"Lyra steht wieder am Portal der Ebene 4")
	_check(event_id in lyra_gs.current_run["events_used"] and event_id in r.host_gs.current_run["events_used"]
		and lyra_gs.gold == gold_vorher, "das Portal ist bei beiden verbraucht, eine Prämie gibt es nicht")
	_ende_vergessen(r)
	_pump(r.netze(), func() -> bool: return lyra.host_ort == 3)
	lyra.portal_anfragen(3, event_id)
	_check(_ende_abwarten(r, [lyra]) and _ende(lyra)["grund"] == "portal_weg", "noch einmal hinein geht nicht")
	_check(_pump(r.netze(), func() -> bool: return not kai.offener_dungeon().get("in_portal", true)), "Kai sieht den Dungeon wieder offen")
	_check(_beitreten(r, 1) and event_id in kai_gs.current_run["events_used"],
		"Kai kann jetzt beitreten, das benutzte Portal ist auch bei ihm weg")
	_check(int(kai.remote_players.get("Lyra", {}).get("floor", -99)) == 3 and int(kai.remote_players.get("Wirt", {}).get("floor", -99)) == 3,
		"er sieht die anderen sofort, auch wenn sie stillstehen")
	_schliessen(r)


# --- Portal: Abschluss --------------------------------------------------------------------

func _test_portal_abschluss() -> void:
	print("Portal-Boss besiegt (Beute, jeder geht selbst zurück, dem Host hinterher):")
	var r := _runde(1)
	var host := r.host
	var lyra := r.gaeste[0]
	var lyra_gs := r.gaeste_gs[0]
	var fund := _portal_suchen(3)
	var portal_ort: int = host.PORTAL_ORT_BASIS + 3
	_lauf_beginnen(r, 3, int(fund[0]))
	_check(_beitreten(r, 0) and _ins_portal(r, int(fund[1])), "beide sind im Portal")
	var karte: DungeonCard = r.host_gs.current_run["card"]
	for gs: Node in [r.host_gs, lyra_gs]:
		gs.ebene_wechseln(karte.portal_ebenen)
	_szene(host, r.host_gs)
	_szene(lyra, lyra_gs)
	_ruhen(r)
	# Beute wie aus battle_scene._show_result: Portal-Bosse zählen nicht für den Einstieg.
	host.award_guest(host.guest_ids()[0], {"xp": 5, "gold": 10, "materials": {}, "items": [], "kampf": true,
		"boss": true, "boss_ebene": 5, "portal": true})
	_check(_pump(r.netze(), func() -> bool: return not _post(lyra)["beute"].is_empty()) and lyra_gs.current_run["boss_defeated"],
		"mit der Beute gilt der Boss auch bei Lyra als besiegt, noch bevor der Host sein Ergebnisfenster schließt")
	# Eine Antwort des Hosts von vor dem Sieg kann nach der Beute ankommen.
	host.notify_run_update()
	_ruhen(r)
	_check(lyra_gs.current_run["boss_defeated"], "ein älterer Stand des Hosts nimmt ihr den Sieg nicht wieder")
	r.host_gs.current_run["boss_defeated"] = true
	host.notify_run_update()
	_ruhen(r)
	_check(lyra_gs.tiefste_ebene == 0 and lyra_gs.chronik_wert("bosse") == 1 and not _post(lyra)["beute"][0].has("neuer_einstieg"),
		"der Portal-Boss zählt in der Chronik, nicht für den Einstieg")
	# Der Host geht zuerst zurück und dann allein weiter.
	r.host_gs.portal_verlassen(true)
	_szene(host, r.host_gs)
	_check(_pump(r.netze(), func() -> bool: return not _post(lyra)["portal_aus"].is_empty()), "portal_end kommt an")
	_check(lyra_gs.im_portal() and _gesehen(r, "Lyra") == portal_ort, "Lyra behält ihr Abschlussfenster und geht selbst")
	r.host_gs.ebene_wechseln(4)
	r.host_gs.current_run["defeated"] = [4001]
	_szene(host, r.host_gs)
	_ruhen(r)
	_check(lyra_gs.im_portal() and lyra_gs.haupt_ebene() == 3, "auch wenn der Host schon weitergeht")
	var gold_vorher: int = lyra_gs.gold
	var praemie: Dictionary = lyra_gs.portal_verlassen(true)
	_check(praemie["erfolg"] and int(praemie["gold"]) > 0 and lyra_gs.gold == gold_vorher + int(praemie["gold"])
		and lyra_gs.material_count(praemie["material_id"]) == int(praemie["material_menge"]),
		"Lyra bekommt die Abschlussprämie in ihren Spielstand (+%d Gold)" % praemie["gold"])
	_szene(lyra, lyra_gs)
	_check(_pump(r.netze(), func() -> bool: return lyra_gs.haupt_ebene() == 4 and _gesehen(r, "Lyra") == 4)
		and lyra_gs.current_run["defeated"] == [4001], "danach kommt sie dem Host auf Ebene 5 nach, mit seinem Stand")
	_check(int(lyra_gs.current_run["bilanz"]["gold"]) == 10 + int(praemie["gold"]), "die Bilanz ihres Besuchs läuft durch")
	_schliessen(r)


# --- Portal: Karte kommt nicht oder ist unbrauchbar -----------------------------------------

func _test_portal_start_gestoert() -> void:
	print("Portal-Karte unbrauchbar oder bleibt aus:")
	var r := _runde(1)
	var host := r.host
	var lyra := r.gaeste[0]
	var lyra_gs := r.gaeste_gs[0]
	var peer_id: int = host.guest_ids()[0]
	var fund := _portal_suchen(3)
	var portal_ort: int = host.PORTAL_ORT_BASIS + 3
	_lauf_beginnen(r, 3, int(fund[0]))
	_check(_beitreten(r, 0), "Lyra ist mit dem Host auf Ebene 4")
	var karte := PortalKarte.fuer_portal(int(fund[0]), 3).to_dict()
	var gut := {"ort": portal_ort, "ruecksprung": 3, "event_id": int(fund[1]), "karte": karte, "teilnehmer": ["Wirt", "Lyra"]}
	var faelle := [["Karte fehlt", {"karte": null}], ["falscher Rücksprung", {"ruecksprung": 4}],
		["Ort ist kein Portal", {"ort": 3}], ["ohne Ereignis", {"event_id": -1}]]
	for paar in [["portal_ebenen", 0], ["portal_ebenen", 99], ["biome", 77], ["tier", 0], ["tier", "x"], ["seed", -1],
			["sonderregel", "gibtsnicht"], ["card_rarity", 50], ["sonder_element", 400], ["modifier_ids", [1, 2]]]:
		var kaputt := karte.duplicate(true)
		kaputt[paar[0]] = paar[1]
		faelle.append(["Karte mit %s = %s" % paar, {"karte": kaputt}])
	var schlecht: Array[String] = []
	for fall in faelle:
		_ende_vergessen(r)
		host._ort_setzen(peer_id, portal_ort)  # der Host rechnet schon mit ihr im Portal
		var paket := gut.duplicate(true)
		paket.merge(fall[1], true)
		host.send_to_guest(peer_id, "portal_start", paket)
		if not (_ende_abwarten(r, [lyra]) and _ende(lyra)["grund"] == "karte" and not lyra_gs.im_portal()
				and lyra_gs.ort_id_aktuell() == 3 and _pump(r.netze(), func() -> bool: return _gesehen(r, "Lyra") == 3)):
			schlecht.append(fall[0])
	_check(schlecht.is_empty(), "%d unbrauchbare portal_start: Lyra bleibt, meldet den Grund, und der Host sieht sie auf Ebene 4 %s"
		% [faelle.size(), schlecht])
	_ende_vergessen(r)
	var fremd := gut.duplicate(true)
	fremd["teilnehmer"] = ["Wirt"]
	host.send_to_guest(peer_id, "portal_start", fremd)
	_ruhen(r)
	_check(not lyra_gs.im_portal() and _post(lyra)["ende"].is_empty(), "portal_start ohne sie als Teilnehmerin lässt sie in Ruhe")
	# Der Host schweigt nach der Abstimmung.
	host.send_to_guest(peer_id, "vote_result", {"id": 9, "art": "portal", "floor": 3, "event_id": int(fund[1]), "von": "Wirt",
		"teilnehmer": ["Wirt", "Lyra"], "ja": ["Wirt", "Lyra"], "ok": true, "nein": "", "grund": ""})
	_check(_ende_abwarten(r, [lyra]) and lyra._portal_frist_ms > Time.get_ticks_msec(), "nach dem Ja wartet Lyra auf die Karte")
	_check(lyra.portal_anfragen(3, int(fund[1])) == lyra.PORTAL_ABSTIMMUNG, "solange fragt sie nicht noch einmal an")
	_ruhen(r)
	_check(host.abstimmung.is_empty() and not lyra_gs.im_portal(), "und betritt nichts allein")
	_ende_vergessen(r)
	lyra._portal_frist_ms = 1  # die Frist ist abgelaufen
	_check(_ende_abwarten(r, [lyra]) and _ende(lyra)["grund"] == "host_schweigt" and lyra._portal_frist_ms == 0,
		"nach der Frist endet das Warten mit einem Grund")
	# Danach geht es ganz normal.
	_check(_ins_portal(r, int(fund[1])), "ein neuer Versuch klappt")
	_schliessen(r)


# --- Trennung mitten im Portal, Solo-Lauf des Gasts ---------------------------------------------

## Eigener Lauf des Gasts, selbst in einer Portal-Karte: Der Beitritt legt ihn
## beiseite. Rückgabe: sein gespeicherter Stand als Text.
func _solo_lauf(gs: Node) -> String:
	gs.tiefste_ebene = 3
	gs.start_run(3, 99)
	gs.current_run["defeated"] = [3002]
	gs.current_run["opened"] = [3001]
	gs.current_run["player_pos"] = Vector2(111, 222)
	gs.current_run["serie"] = 2
	gs.current_run["explored_by_floor"] = {3: {Vector2i(1, 2): true}}
	gs.bilanz_add("gold", 77)
	gs.portal_betreten(TestContent.portal_karte(6, 5, 2), 3005, 3)
	gs.ebene_wechseln(1)
	gs.current_run["defeated"] = [1004]
	gs.current_run["player_pos"] = Vector2(50, 60)
	return _gespeicherter_lauf(gs)


func _gespeicherter_lauf(gs: Node) -> String:
	return JSON.stringify(gs.to_save_dict().get("current_run", {}))


func _test_trennung_im_portal() -> void:
	print("Trennung mitten im Portal, Solo-Lauf des Gasts:")
	for art in ["Host beendet die Session", "Gast beendet die Session", "Gast verlässt den Dungeon", "Host beendet den Lauf"]:
		var r := _runde(1)
		var host := r.host
		var lyra := r.gaeste[0]
		var lyra_gs := r.gaeste_gs[0]
		var solo := _solo_lauf(lyra_gs)
		var fund := _portal_suchen(3)
		var portal_ort: int = host.PORTAL_ORT_BASIS + 3
		_lauf_beginnen(r, 3, int(fund[0]))
		_check(_beitreten(r, 0) and lyra_gs.haupt_ebene() == 3 and not lyra_gs.im_portal()
			and _ins_portal(r, int(fund[1])), "%s: beide sind im Portal des Hosts" % art)
		_check(solo.contains("\"portal\"") and _gespeicherter_lauf(lyra_gs) == solo,
			"%s: gespeichert wird solange nur der eigene Lauf" % art)
		var gold_vorher: int = lyra_gs.gold
		host.award_guest(host.guest_ids()[0], {"xp": 0, "gold": 30, "materials": {}, "items": [], "kampf": true})
		_pump(r.netze(), func() -> bool: return lyra_gs.gold == gold_vorher + 30)
		# Eine Abstimmung läuft, während es passiert.
		_szene(host, r.host_gs)
		_szene(lyra, lyra_gs)
		_ruhen(r)
		host.abstimmung_starten("portal_zurueck", portal_ort)
		_check(_pump(r.netze(), func() -> bool: return not lyra.abstimmung.is_empty()), "%s: dabei läuft eine Abstimmung" % art)
		_ende_vergessen(r)
		match art:
			"Host beendet die Session":
				host.stop()
				_check(_pump([lyra], func() -> bool: return not lyra.is_online()) and lyra.coop_run_closed
					and lyra_gs.coop_guest_run, "%s: Lyra merkt es, der Lauf wartet auf die Szene" % art)
				lyra_gs.koop_lauf_beenden()  # macht die Dungeon-Szene
				_check(r.host_gs.im_portal() and r.host_gs.party.size() == 1, "%s: sein Lauf geht im Portal weiter, ohne Gast-Helden" % art)
			"Gast beendet die Session":
				lyra.stop()
				lyra_gs.koop_lauf_beenden()
				_check(_pump([host], func() -> bool: return host._guests.is_empty()) and r.host_gs.im_portal()
					and r.host_gs.party.size() == 1 and host.guests_on_floor(portal_ort).is_empty(),
					"%s: der Host bleibt im Portal, der Platz ist frei" % art)
				_check(host.abstimmung.is_empty() and not _ende(host).is_empty() and _ende(host)["nein"] == "Lyra",
					"%s: die Abstimmung ist beendet" % art)
				_check(host.portal_anfragen(3, 3999) == host.PORTAL_ALLEIN and not host.abstimmung_starten("treppe", portal_ort),
					"%s: allein handelt der Host sofort" % art)
			"Gast verlässt den Dungeon":
				lyra.leave_map()
				_check(_pump(r.netze(), func() -> bool: return _gesehen(r, "Lyra") == -99 and host.abstimmung.is_empty())
					and lyra.is_online(), "%s: sie ist aus dem Portal, aber noch in der Session" % art)
				_check(_ende(host)["ok"] and r.host_gs.im_portal(), "%s: der Host entscheidet jetzt allein" % art)
				_ruhen(r)
				_check(lyra.offener_dungeon().get("in_portal", false) and not lyra_gs.coop_guest_run,
					"%s: beitreten könnte sie erst nach dem Portal wieder" % art)
			"Host beendet den Lauf":
				r.host_gs.clear_run()
				host.notify_dungeon_closed()
				_check(_pump(r.netze(), func() -> bool: return lyra.coop_run_closed) and lyra.offener_dungeon().is_empty()
					and lyra.is_online(), "%s: Lyra erfährt es, die Session bleibt" % art)
				lyra_gs.koop_lauf_beenden()
				_check(host.abstimmung.is_empty() and r.host_gs.current_run.is_empty(), "%s: Host räumt auf" % art)
		_check(lyra.abstimmung.is_empty() and lyra._portal_frist_ms == 0, "%s: keine Abstimmung bleibt beim Gast hängen" % art)
		_check(not lyra_gs.coop_guest_run and lyra_gs.eigener_run.is_empty() and lyra_gs.im_portal()
			and _gespeicherter_lauf(lyra_gs) == solo, "%s: der Solo-Lauf ist unversehrt zurück (Portal, Stelle, Bilanz)" % art)
		_check(lyra_gs.gold == gold_vorher + 30, "%s: die Beute bleibt, eine Prämie ohne Boss gibt es nicht" % art)
		_schliessen(r)


## Der Boss ist besiegt und die Beute da, aber der Host hat sein Ergebnisfenster
## noch nicht geschlossen (sein Lauf sagt noch „Boss lebt“). Wer jetzt geht oder
## die Verbindung verliert, behält die Abschlussprämie, und zwar genau einmal.
func _test_portal_praemie_sicher() -> void:
	print("Portal-Boss besiegt, Host noch im Ergebnisfenster:")
	for art in ["Host weg", "Gast trennt", "Esc", "Host beendet den Lauf", "Host kehrt zurück, dann Esc"]:
		var r := _runde(1)
		var host := r.host
		var lyra := r.gaeste[0]
		var lyra_gs := r.gaeste_gs[0]
		var solo := _solo_lauf(lyra_gs)
		var fund := _portal_suchen(3)
		_lauf_beginnen(r, 3, int(fund[0]))
		_check(_beitreten(r, 0) and _ins_portal(r, int(fund[1])), "%s: beide sind im Portal" % art)
		host.award_guest(host.guest_ids()[0], {"xp": 0, "gold": 0, "materials": {}, "items": [], "boss": true,
			"boss_ebene": 3, "portal": true})
		_pump(r.netze(), func() -> bool: return not _post(lyra)["beute"].is_empty())
		_check(lyra_gs.current_run["boss_defeated"] and not r.host_gs.current_run["boss_defeated"],
			"%s: Lyra weiß vom Sieg, der Lauf des Hosts noch nicht" % art)
		var praemie: Dictionary = lyra_gs.portal_praemie(lyra_gs.current_run["card"])
		var gold_vorher: int = lyra_gs.gold
		match art:
			"Host weg":
				host.stop()
				_pump([lyra], func() -> bool: return not lyra.is_online())
				lyra_gs.koop_lauf_beenden()  # macht die Dungeon-Szene
			"Gast trennt":
				lyra.stop()
				lyra_gs.koop_lauf_beenden()
			"Esc":
				lyra.leave_map()
			"Host beendet den Lauf":
				r.host_gs.clear_run()
				host.notify_dungeon_closed()
				_pump(r.netze(), func() -> bool: return lyra.coop_run_closed)
				lyra_gs.koop_lauf_beenden()
			"Host kehrt zurück, dann Esc":
				r.host_gs.portal_verlassen(true)
				_szene(host, r.host_gs)
				_pump(r.netze(), func() -> bool: return not _post(lyra)["portal_aus"].is_empty())
				lyra.leave_map()
		# Was danach noch kommt oder aufräumt, bringt keine zweite.
		_ruhen(r)
		lyra.leave_map()
		lyra.stop()
		_check(lyra_gs.gold == gold_vorher + int(praemie["gold"]) and lyra_gs.chronik_wert("portale") == 1
			and lyra_gs.material_count(praemie["material_id"]) == int(praemie["material_menge"]),
			"%s: die Prämie (+%d Gold) ist genau einmal gebucht" % [art, praemie["gold"]])
		_check(not lyra_gs.coop_guest_run and _gespeicherter_lauf(lyra_gs) == solo, "%s: der Solo-Lauf kommt unversehrt zurück" % art)
		_schliessen(r)


## Boss-Beute setzt den Boss nur dort auf besiegt, wo er stand.
func _test_boss_beute_ort() -> void:
	print("Boss-Beute gilt nur am Ort des Bosses:")
	var r := _runde(1)
	var host := r.host
	var lyra := r.gaeste[0]
	var lyra_gs := r.gaeste_gs[0]
	var fund := _portal_suchen(3)
	var portal_ort: int = host.PORTAL_ORT_BASIS + 3
	_lauf_beginnen(r, 3, int(fund[0]))
	_check(_beitreten(r, 0) and _ins_portal(r, int(fund[1])), "beide sind im Portal")
	var peer_id: int = host.guest_ids()[0]
	# [ort, lokal, danach besiegt?]; null = Feld fehlt
	for fall in [[3, 0, false], [portal_ort + 1, 0, false], [portal_ort, 1, false], [null, 0, false], [portal_ort, null, false],
			["x", 0, false], [portal_ort, 0, true]]:
		_post(lyra)["beute"].clear()
		var paket := {"xp": 0, "gold": 0, "items": [], "boss": true, "portal": true}
		if fall[0] != null:
			paket["ort"] = fall[0]
		if fall[1] != null:
			paket["lokal"] = fall[1]
		host.send_to_guest(peer_id, "gains", paket)
		_check(_pump(r.netze(), func() -> bool: return not _post(lyra)["beute"].is_empty())
			and lyra_gs.current_run["boss_defeated"] == fall[2], "Beute mit ort %s, lokal %s: Boss %s"
			% [fall[0], fall[1], "besiegt" if fall[2] else "unverändert"])
	# award_guest trägt beides selbst ein.
	r.host_gs.ebene_wechseln(1)
	lyra_gs.ebene_wechseln(1)
	_check(not lyra_gs.current_run["boss_defeated"], "auf der nächsten Ebene lebt der Boss")
	_post(lyra)["beute"].clear()
	host.award_guest(peer_id, {"xp": 0, "gold": 0, "items": [], "boss": true, "portal": true})
	_check(_pump(r.netze(), func() -> bool: return not _post(lyra)["beute"].is_empty()) and lyra_gs.current_run["boss_defeated"]
		and int(_post(lyra)["beute"][0]["ort"]) == portal_ort and int(_post(lyra)["beute"][0]["lokal"]) == 1, "award_guest nennt Ort und Ebene des Hosts")
	_schliessen(r)


# --- Wer geht, wer kommt: laufende Abstimmungen ---------------------------------------------------

func _test_abstimmung_kommen_gehen() -> void:
	print("Abstimmung, während jemand geht oder kommt:")
	var r := _runde(2)
	var host := r.host
	var lyra := r.gaeste[0]
	var lyra_gs := r.gaeste_gs[0]
	var kai := r.gaeste[1]
	var fund := _portal_suchen(3)
	_lauf_beginnen(r, 3, int(fund[0]))
	_check(_beitreten(r, 0), "Lyra ist mit dem Host auf Ebene 4")
	# Kai tritt mitten in der Abstimmung bei und stimmt mit.
	host.abstimmung_starten("treppe", 3)
	_pump(r.netze(), func() -> bool: return not lyra.abstimmung.is_empty())
	_check(_beitreten(r, 1) and "Kai" in host.abstimmung["teilnehmer"]
		and _pump(r.netze(), func() -> bool: return not kai.abstimmung.is_empty()), "wer dazukommt, stimmt mit")
	lyra.abstimmung_antworten(true)
	_pump(r.netze(), func() -> bool: return "Lyra" in host.abstimmung.get("ja", []))
	_check(not host.abstimmung.is_empty() and _post(host)["ende"].is_empty(), "ohne seine Antwort geht es nicht weiter")
	# Er geht wieder: Die anderen beiden sind bereit, das genügt.
	kai.leave_map()
	_check(_ende_abwarten(r, [host, lyra]) and _ende(host)["ok"] and _ende(lyra)["ok"]
		and _ende(host)["teilnehmer"] == ["Wirt", "Lyra"], "geht er wieder, zählen nur die Übrigen")
	# Der Vorschlagende geht: Sie ist hinfällig.
	_ende_vergessen(r)
	host.abstimmung_starten("treppe", 3)
	_pump(r.netze(), func() -> bool: return not lyra.abstimmung.is_empty())
	host.update_presence(Vector2(10, 10), 4)
	_check(_ende_abwarten(r, [lyra]) and not _ende(lyra)["ok"] and lyra.abstimmung.is_empty() and host.abstimmung.is_empty(),
		"verlässt der Host die Ebene, endet seine Abstimmung")
	host.update_presence(Vector2(96, 64), 3)
	_pump(r.netze(), func() -> bool: return lyra.host_ort == 3)

	# Beide haben zugestimmt, aber keine Dungeon-Szene hört zu (Inventar offen):
	# Der Lauf wechselt trotzdem mit.
	for net: Node in [host, lyra]:
		for verbindung in net.abstimmung_beendet.get_connections():
			net.abstimmung_beendet.disconnect(verbindung["callable"])
	host.abstimmung_starten("treppe", 3)
	_pump(r.netze(), func() -> bool: return not lyra.abstimmung.is_empty())
	lyra.abstimmung_antworten(true)
	_check(_pump(r.netze(), func() -> bool:
		return r.host_gs.haupt_ebene() == 4 and lyra_gs.haupt_ebene() == 4 and _gesehen(r, "Lyra") == 4 and lyra.host_ort == 4),
		"hört gerade keine Dungeon-Szene zu, geht der Lauf trotzdem mit hinab")
	_schliessen(r)

	# Der Gast geht aus einer Portal-Abstimmung allein davon.
	r = _runde(1)
	host = r.host
	lyra = r.gaeste[0]
	lyra_gs = r.gaeste_gs[0]
	_lauf_beginnen(r, 3, int(fund[0]))
	_beitreten(r, 0)
	host.portal_anfragen(3, int(fund[1]))
	_pump(r.netze(), func() -> bool: return not lyra.abstimmung.is_empty())
	lyra.leave_map()
	_check(_pump(r.netze(), func() -> bool: return r.host_gs.im_portal()), "geht der Gast allein, betritt der Host das Portal ohne ihn")
	_ruhen(r)
	_check(not lyra_gs.coop_guest_run and lyra_gs.current_run.is_empty() and _post(lyra)["portal_an"].is_empty()
		and lyra.offener_dungeon().get("in_portal", false), "der Gast wird nicht mitgezogen")
	# Ein Kampf und eine Befehlsphase, die den Gegangenen noch einschließen.
	host.broadcast("battle_started", {"host": "Wirt", "fighters": ["Wirt", "Lyra"], "is_boss": false})
	host.broadcast("cmd_phase", {"runde": 1})
	_check(_pump(r.netze(), func() -> bool: return not _post(host)["nachricht"].is_empty())
		and _post(host)["nachricht"][0].slice(1) == ["cmd_pick", {"kind": "defend"}] and lyra.laufender_kampf.is_empty(),
		"kämpft sein Held noch mit, verteidigt er, und der Host wartet nicht")
	r.host_gs.portal_verlassen(true)
	_szene(host, r.host_gs)
	_check(_pump(r.netze(), func() -> bool: return not lyra.offener_dungeon().get("in_portal", true)) and _beitreten(r, 0)
		and int(fund[1]) in lyra_gs.current_run["events_used"], "nach dem Portal kann er wieder beitreten")
	_post(host)["nachricht"].clear()
	host.broadcast("cmd_phase", {"runde": 2})
	_check(_pump(r.netze(), func() -> bool: return not _post(host)["nachricht"].is_empty())
		and _post(host)["nachricht"][0].slice(1) == ["cmd_pick", {"kind": "defend"}] and _post(lyra)["nachricht"].is_empty(),
		"wieder im Dungeon, aber nicht in diesem Kampf: Sein Held verteidigt weiter")
	host.broadcast("battle_started", {"host": "Wirt", "fighters": ["Wirt", "Lyra"], "is_boss": false})
	host.broadcast("cmd_phase", {"runde": 1})
	_check(_pump(r.netze(), func() -> bool: return not _post(lyra)["nachricht"].is_empty())
		and _post(lyra)["nachricht"][0][1] == "cmd_phase" and _post(host)["nachricht"].size() == 1,
		"im nächsten Kampf bekommt die Kampfansicht die Befehlsphase")
	_schliessen(r)


# --- Stand des Hosts holen, Lauf zu Ende ------------------------------------------------------------

func _test_stand_und_laufende() -> void:
	print("Stand des Hosts (state_request) und Ende seines Laufs:")
	var r := _runde(1)
	var host := r.host
	var lyra := r.gaeste[0]
	var lyra_gs := r.gaeste_gs[0]
	lyra.request_dungeon_join()
	_check(_pump(r.netze(), func() -> bool: return not lyra._beitritt_offen) and not lyra_gs.coop_guest_run,
		"Beitritt ohne laufenden Dungeon: nichts passiert")
	_lauf_beginnen(r, 3, 1234)
	_check(_pump(r.netze(), func() -> bool: return _post(lyra)["angebot"] == [["Wirt", 3]]), "das Angebot nennt Host und Ebenen-Index")
	_check(lyra.offener_dungeon() == {"host": "Wirt", "ebene": 3, "in_portal": false}, "offener_dungeon: %s" % [lyra.offener_dungeon()])
	_check(_beitreten(r, 0), "Lyra tritt bei")
	# Der Host ist zuerst unten und besiegt gleich jemanden: Diese Meldung verpasst Lyra.
	r.host_gs.ebene_wechseln(4)
	r.host_gs.current_run["defeated"] = [4001]
	_szene(host, r.host_gs)
	_ruhen(r)
	_check(lyra_gs.haupt_ebene() == 3 and lyra_gs.current_run["defeated"].is_empty(), "noch auf der alten Ebene gilt sein Stand nicht")
	lyra_gs.ebene_wechseln(4)
	_check(lyra_gs.current_run["defeated"].is_empty(), "beim Ankommen fehlt er noch")
	_szene(lyra, lyra_gs)
	_check(_pump(r.netze(), func() -> bool: return lyra_gs.current_run["defeated"] == [4001]), "state_request holt ihn nach")
	_check(lyra.offener_dungeon()["ebene"] == 4 and _post(lyra)["angebot"].size() == 1, "das Angebot zieht still mit (Ebene 5)")
	# Je Ort nur eine Anfrage, nicht jedes Bild.
	var antworten: int = _post(lyra)["stand"].size()
	for i in 5:
		lyra.praesenz_erneuern()
		lyra.update_presence(Vector2(96 + i * 10, 64), 4)
	_ruhen(r)
	_check(_post(lyra)["stand"].size() == antworten, "auf derselben Ebene fragt sie nicht noch einmal")
	# Der Host beginnt einen anderen Lauf, während Lyra noch im alten steht.
	r.host_gs.start_run(0, 4321)
	host.notify_dungeon_opened()
	_check(_pump(r.netze(), func() -> bool: return lyra.coop_run_closed) and _post(lyra)["angebot"].back() == ["Wirt", 0],
		"neuer Lauf des Hosts: Der alte ist für Lyra vorbei, das Angebot kommt neu")
	r.host_gs.current_run["defeated"] = [1, 2]
	host.notify_run_update()
	_ruhen(r)
	_check(lyra_gs.current_run["defeated"] == [4001], "Meldungen aus dem neuen Lauf ändern den alten nicht")
	lyra_gs.koop_lauf_beenden()
	lyra.coop_run_closed = false
	_szene(host, r.host_gs)
	_check(_beitreten(r, 0) and int(lyra_gs.current_run["run_seed"]) == 4321 and lyra_gs.current_run["defeated"] == [1, 2],
		"dem neuen Lauf kann sie beitreten")
	# Lauf zu Ende.
	r.host_gs.clear_run()
	host.notify_dungeon_closed()
	_check(_pump(r.netze(), func() -> bool: return lyra.coop_run_closed) and lyra.offener_dungeon().is_empty()
		and lyra.host_ort == -1 and lyra.spieler_im_dungeon() == ["Lyra"], "Host beendet den Lauf: Angebot und Mitspieler sind weg")
	lyra.send_to_host("state_request", {})
	lyra_gs.koop_lauf_beenden()
	_ruhen(r)
	_check(lyra_gs.current_run.is_empty(), "eine späte Anfrage bringt nichts zurück")
	_schliessen(r)


## Ein Gast weiß womöglich nicht, wo die anderen stehen (nach Esc und
## Wiederbeitritt vergisst er alle Positionen, und wer stillsteht, meldet nichts).
## Treppe und Boss entscheidet deshalb immer der Host, nie der Gast allein.
func _test_kein_alleingang() -> void:
	print("Gast ohne bekannte Positionen handelt nicht allein:")
	var r := _runde(1)
	var host := r.host
	var lyra := r.gaeste[0]
	var lyra_gs := r.gaeste_gs[0]
	_lauf_beginnen(r, 3, 1234)
	_check(_beitreten(r, 0), "Lyra ist mit dem Host auf Ebene 4")
	# Ab hier meldet der Host nichts mehr von sich aus: Er steht still.
	lyra.leave_map()
	_check(lyra.remote_players.is_empty(), "nach Esc kennt sie keine Position im Dungeon mehr")
	_pump(r.netze(), func() -> bool: return _gesehen(r, "Lyra") == -99)
	_check(_beitreten(r, 0) and int(lyra.remote_players.get("Wirt", {}).get("floor", -99)) == 3,
		"beim Wiederbeitritt kommt die Position des stehenden Hosts mit")
	for art in ["treppe", "boss"]:
		_ende_vergessen(r)
		lyra.remote_players.clear()
		_check(lyra.abstimmung_starten(art, 3) and _pump(r.netze(), func() -> bool: return not host.abstimmung.is_empty()),
			"%s ohne bekannte Mitspieler: Sie fragt den Host" % art)
		_check(host.abstimmung["art"] == art and host.abstimmung["von"] == "Lyra" and "Wirt" in host.abstimmung["teilnehmer"]
			and _post(lyra)["ende"].is_empty(), "%s: Der Host nimmt sich selbst auf, frei ist noch nichts" % art)
		host.abstimmung_antworten(false)
		_check(_ende_abwarten(r, [lyra]) and not _ende(lyra)["ok"] and _ende(lyra)["nein"] == "Wirt", "%s: Sein Nein gilt" % art)
	_check(lyra_gs.haupt_ebene() == 3 and r.host_gs.haupt_ebene() == 3, "niemand hat die Ebene gewechselt")
	_schliessen(r)


func _test_bilanz_beim_beitritt() -> void:
	print("Bilanz des Besuchs beim Beitritt:")
	var r := _runde(1)
	var host := r.host
	var lyra := r.gaeste[0]
	var lyra_gs := r.gaeste_gs[0]
	_lauf_beginnen(r, 3, 1234)
	_check(_beitreten(r, 0), "Lyra ist mit dem Host auf Ebene 4")
	host.award_guest(host.guest_ids()[0], {"xp": 0, "gold": 30, "items": [], "kampf": true})
	_pump(r.netze(), func() -> bool: return not _post(lyra)["beute"].is_empty())
	_check(int(lyra_gs.current_run["bilanz"]["gold"]) == 30, "Beute steht in der Bilanz")
	# Derselbe Lauf, dem Host hinterher.
	r.host_gs.ebene_wechseln(4)
	_szene(host, r.host_gs)
	lyra.request_dungeon_join()
	_check(_pump(r.netze(), func() -> bool: return _post(lyra)["beitritt"].size() == 2) and lyra_gs.haupt_ebene() == 4
		and int(lyra_gs.current_run["bilanz"]["gold"]) == 30 and int(lyra_gs.current_run["bilanz"]["kaempfe"]) == 1,
		"noch einmal in denselben Lauf: Die Bilanz läuft weiter")
	# Neuer Lauf des Hosts, bevor ihre Szene den alten weggeräumt hat.
	r.host_gs.start_run(0, 4321)
	host.notify_dungeon_opened()
	_szene(host, r.host_gs)
	_pump(r.netze(), func() -> bool: return lyra.coop_run_closed)
	lyra.request_dungeon_join()
	_check(_pump(r.netze(), func() -> bool: return _post(lyra)["beitritt"].size() == 3) and lyra_gs.haupt_ebene() == 0
		and int(lyra_gs.current_run["run_seed"]) == 4321 and int(lyra_gs.current_run["bilanz"]["gold"]) == 0
		and int(lyra_gs.current_run["bilanz"]["kaempfe"]) == 0, "neuer Lauf: Die Bilanz beginnt bei null")
	_check(lyra_gs.gold == 150 + 30, "am Gold im Spielstand ändert das nichts")
	_schliessen(r)


## Der Host hat sein Portal benutzt, bevor er die Session öffnete (oder den Lauf
## geladen): Net hat davon nichts mitbekommen und liest es aus dem Lauf.
func _test_portal_vorher_benutzt() -> void:
	print("Portal schon vor der Session benutzt:")
	var r := _runde(1)
	var fund := _portal_suchen(3)
	r.host_gs.tiefste_ebene = 3
	r.host_gs.start_run(3, int(fund[0]))
	var schrein := 3000 if int(fund[1]) != 3000 else 3001
	r.host_gs.current_run["events_used"] = [schrein, int(fund[1])]
	r.host.notify_dungeon_opened()
	_szene(r.host, r.host_gs)
	_check(_beitreten(r, 0) and r.gaeste_gs[0].current_run["events_used"] == [int(fund[1])],
		"der Gast bekommt genau das Portal als benutzt, nicht den Schrein des Hosts")
	_schliessen(r)


# --- Kaputte Nachrichten -------------------------------------------------------------------------------

## Werte vom falschen Typ, je einer statt eines Felds.
const MUELL := [null, true, "x", -1, 3.7, 1.0e300, [], {}, [null], [[1, "x"]], {"x": []}]


## Alle Abwandlungen eines gültigen Pakets, in denen genau ein Feld kaputt ist
## (auch eine Ebene tiefer), dazu Pakete ohne das Feld und ganz falsche.
func _verdorben(gut: Dictionary) -> Array:
	var out: Array = []
	for feld in gut:
		for wert in MUELL:
			var paket := gut.duplicate(true)
			paket[feld] = wert
			out.append(paket)
		var ohne := gut.duplicate(true)
		ohne.erase(feld)
		out.append(ohne)
		if gut[feld] is Dictionary:
			for innen in gut[feld]:
				for wert in MUELL:
					var tief := gut.duplicate(true)
					tief[feld][innen] = wert
					out.append(tief)
	return out


func _test_kaputte_nachrichten() -> void:
	print("Kaputte Nachrichten (kein Absturz, kein Schaden):")
	var r := _runde(1)
	var host := r.host
	var lyra := r.gaeste[0]
	var lyra_gs := r.gaeste_gs[0]
	var peer_id: int = host.guest_ids()[0]
	var fund := _portal_suchen(3)
	_lauf_beginnen(r, 3, int(fund[0]))
	_check(_beitreten(r, 0), "Lyra ist mit dem Host auf Ebene 4")
	var kopie: Combatant = host.guest_hero(peer_id)

	# --- Gast » Host ---
	var held_voll := HeroLibrary.create_hero("Lyra", &"feuermagier").to_dict()
	var an_host := {
		"guest_event": {"art": "heilung"},
		"hero_sync": {"hero": held_voll},
		"vote_request": {"art": "portal", "floor": 3, "event_id": int(fund[1])},
		"vote_answer": {"id": 1, "ja": true},
		"pos": {"name": "Lyra", "floor": 3, "x": 96, "y": 64, "tile": 1, "blick": 0.5, "drin": "",
			"aus": {"bekannt": true, "waffe": "schwert", "ruestung": 1, "haar": 2, "look": {"farbe": 1}}},
		"guest_contact": {"enemy": 1, "floor": 3},
		"guest_mimic": {"id": 1, "floor": 3},
		"cmd_pick": {"kind": "attack", "target": 1, "skill": 0, "item": ""},
		"cmd_vorschau": {"skill": 0},
	}
	var anzahl := 0
	for art: String in an_host:
		for paket in _verdorben(an_host[art]):
			lyra.send_to_host(art, paket)
			anzahl += 1
			if not host.abstimmung.is_empty():
				host.abstimmung_antworten(false)
			if anzahl % 20 == 0:
				_ruhen(r, 2)
	_ruhen(r)
	if not host.abstimmung.is_empty():
		host.abstimmung_antworten(false)
	_check(lyra.is_online() and host.guest_ids() == [peer_id] and r.host_gs.party.size() == 2,
		"%d kaputte Nachrichten an den Host: Die Session steht" % anzahl)
	_check(not r.host_gs.im_portal() and r.host_gs.haupt_ebene() == 3 and r.host_gs.current_run["defeated"].is_empty()
		and r.host_gs.current_run["events_used"].is_empty(), "sein Lauf ist unverändert")
	_check(kopie.display_name == "Lyra" and kopie.has_meta(&"guest_peer") and kopie.level >= 1 and kopie.hp <= kopie.max_hp,
		"der Gast-Held ist noch ein Held")
	# Weitergereicht wird nur Bekanntes mit passenden Typen.
	var formen: Dictionary = host.GAST_NACHRICHTEN
	var falsch: Array = []
	for nachricht in _post(host)["nachricht"]:
		if not formen.has(nachricht[1]):
			falsch.append(nachricht)
			continue
		for feld in nachricht[2]:
			if not formen[nachricht[1]].has(feld) or typeof(nachricht[2][feld]) != typeof(formen[nachricht[1]][feld]):
				falsch.append(nachricht)
	_check(not _post(host)["nachricht"].is_empty() and falsch.is_empty(),
		"die Szenen bekommen nur geprüfte Felder (%d Meldungen) %s" % [_post(host)["nachricht"].size(), falsch.slice(0, 3)])
	# Unlesbare Helden ändern die Kopie nicht, ein lesbarer danach schon.
	var stand := JSON.stringify(kopie.to_dict())
	for unsinn: Variant in [{"level": -3}, {"level": 1.0e12}, {"equipment": [{"slot": 99, "item": {"base_id": "kurzschwert"}}]},
			{"equipment": [{"slot": 0, "item": {"base_id": 5}}]}, {"skills": [7]}, {"skills": [{"block_ids": [3]}]}, {"items": [1]},
			{"stats": {"strength": "viel"}}, {"weapon_invest": []}]:
		var kaputt := held_voll.duplicate(true)
		kaputt.merge(unsinn, true)
		lyra.send_to_host("hero_sync", {"hero": kaputt})
	_ruhen(r)
	_check(JSON.stringify(kopie.to_dict()) == stand, "ein unlesbarer Held ändert nichts")
	var unbekannt := held_voll.duplicate(true)
	unbekannt.merge({"equipment": [{"slot": 0, "item": {"base_id": "gibt_es_nicht", "rarity": 0}}], "items": ["auch_nicht"],
		"skills": [{"name": "Leer", "block_ids": ["fehlt"]}], "stat_points": 41}, true)
	lyra.send_to_host("hero_sync", {"hero": unbekannt})
	_check(_pump(r.netze(), func() -> bool: return kopie.stat_points == 41) and kopie.items.is_empty() and kopie.equipment.is_empty(),
		"unbekannte Teile und Items fallen weg, der Held kommt an")
	# Vorgetäuschter Name, Nachrichten des Hosts vom Gast, Unbekanntes.
	_post(host)["nachricht"].clear()
	var gold_host: int = r.host_gs.gold
	lyra.praesenz_erneuern()
	lyra.send_to_host("pos", {"name": "Wirt", "floor": 3, "x": 500, "y": 500, "host": true})
	lyra.send_to_host("gains", {"gold": 9999, "xp": 9999})
	lyra.send_to_host("dungeon_closed", {})
	lyra.send_to_host("portal_start", {"ort": host.PORTAL_ORT_BASIS + 3})
	lyra.send_to_host("run_update", {"defeated": [1], "floor": 3, "lokal": 3})
	lyra.send_to_host("gibt_es_nicht", {"a": 1})
	_check(_pump(r.netze(), func() -> bool: return (host.remote_players.get("Lyra", {}).get("pos", Vector2.ZERO) as Vector2).x == 500.0)
		and not host.remote_players.has("Wirt"), "der Name einer Meldung kommt vom Host, nicht aus dem Paket")
	_ruhen(r)
	_check(r.host_gs.gold == gold_host and not r.host_gs.current_run.is_empty() and r.host_gs.current_run["defeated"].is_empty()
		and not r.host_gs.im_portal() and _post(host)["nachricht"].is_empty(), "Host-Nachrichten von einem Gast gelten nicht")

	# --- Host » Gast ---
	var karte := PortalKarte.fuer_portal(int(fund[0]), 3).to_dict()
	var stand_gut := {"floor": 3, "lokal": 3, "ebene": 3, "in_portal": false, "run_seed": int(fund[0]), "defeated": [3001],
		"boss_defeated": false, "gegner_by_floor": {"3": [[1, 5, 6]]}, "portale": []}
	var an_gast := {
		"welcome": {"host_name": "Wirt", "roster": [{"name": "Lyra", "level": 4, "guest": true}], "your_name": "Lyra"},
		"roster": {"list": [{"name": "Lyra", "level": 4, "guest": true}]},
		"gains": {"xp": 1, "gold": 1, "materials": {"eisenerz": 1}, "items": [], "medaillen": 1, "kampf": true, "boss": true,
			"boss_ebene": 4, "portal": false, "ort": 3, "lokal": 3},
		"item_used": {"id": "heiltrank"},
		"run_update": stand_gut,
		"dungeon_state": stand_gut,
		"dungeon_opened": {"host": "Wirt", "ebene": 3, "in_portal": false, "run_seed": int(fund[0]), "still": true, "gesperrt": false},
		"portal_start": {"ort": host.PORTAL_ORT_BASIS + 3, "ruecksprung": 4, "event_id": int(fund[1]), "karte": karte,
			"teilnehmer": ["Wirt", "Lyra"]},
		"portal_end": {"ort": host.PORTAL_ORT_BASIS + 3, "event_id": 4001, "erfolg": true},
		"pos": {"name": "Wirt", "floor": 3, "x": 1, "y": 2, "tile": 1, "blick": 0, "drin": "", "host": true,
			"aus": {"bekannt": true, "waffe": "schwert", "haar": 3, "look": {"a": 1}}},
		"battle_started": {"host": "Wirt", "fighters": ["Lyra"], "is_boss": false},
		"battle_ended": {"victory": true, "fled": false},
		"vote_open": {"id": 7, "art": "treppe", "floor": 3, "event_id": -1, "von": "Wirt", "teilnehmer": ["Wirt", "Lyra"], "ja": ["Wirt"]},
		"vote_result": {"id": 7, "art": "treppe", "floor": 3, "event_id": -1, "von": "Wirt", "teilnehmer": ["Wirt", "Lyra"],
			"ja": ["Wirt"], "ok": false, "nein": "Wirt", "grund": ""},
	}
	var gold_lyra: int = lyra_gs.gold
	anzahl = 0
	for art: String in an_gast:
		for paket in _verdorben(an_gast[art]):
			host.send_to_guest(peer_id, art, paket)
			anzahl += 1
			if anzahl % 20 == 0:
				_ruhen(r, 2)
	_ruhen(r)
	_check(lyra.is_online() and lyra_gs.party.size() == 1 and lyra_gs.party[0].display_name == "Lyra",
		"%d kaputte Nachrichten an den Gast: Die Session steht" % anzahl)
	_check(lyra_gs.gold >= gold_lyra and lyra_gs.materials.values().all(func(n: int) -> bool: return n >= 0)
		and lyra_gs.tiefste_ebene == 0, "keine Beute unter null, kein erschlichener Einstieg")
	# "deckel" fragt die Einstellungen, die es ohne Autoloads nicht gibt: nur gelesen.
	_check(MUELL.all(func(wert: Variant) -> bool:
		var gelesen: Dictionary = lyra._gewinn_lesen({"deckel": wert, "items": wert})
		return gelesen["items"] is Array and (not gelesen.has("deckel") or (gelesen["deckel"] is int and gelesen["deckel"] >= 0))),
		"auch die Obergrenze der Beute wird geprüft gelesen")
	var formtreu: Callable = func(daten: Dictionary) -> bool:
		return daten["id"] is int and daten["floor"] is int and daten["art"] is String and daten["ok"] is bool \
			and daten["teilnehmer"].all(func(n: Variant) -> bool: return n is String)
	_check(_post(lyra)["ende"].all(formtreu) and _post(lyra)["kampf"].all(func(d: Dictionary) -> bool:
		return d["fighters"].all(func(n: Variant) -> bool: return n is String) and d["is_boss"] is bool),
		"die Dungeon-Szene bekommt nur geprüfte Typen")
	if not lyra_gs.current_run.is_empty():
		_check(lyra_gs.current_run["defeated"].all(func(n: Variant) -> bool: return n is int)
			and lyra_gs.current_run["boss_defeated"] is bool and lyra_gs.current_run["card"] is DungeonCard,
			"der Lauf beim Gast ist noch lesbar")
	# Ein zweites welcome gilt nicht, auch kein heiles: Der Session-Name bleibt.
	host.send_to_guest(peer_id, "roster", {"list": [{"name": "Wirt", "level": 6, "guest": false}]})
	host.send_to_guest(peer_id, "welcome", {"host_name": "Wirt", "roster": [], "your_name": "Jemand"})
	_check(_pump(r.netze(), func() -> bool: return lyra.roster.size() == 1), "die Mitspielerliste kommt an")
	_ruhen(r)
	_check(lyra.my_hero_name() == "Lyra" and lyra.roster.size() == 1 and _post(lyra)["dabei"].size() == 1,
		"zweites welcome mit anderem Namen wird übergangen")
	# Das erste darf ebenso kaputt sein wie alles andere.
	var neuling := _make_net(lyra_gs)
	neuling._net_name = "Lyra"
	var namen_ok := true
	for paket in _verdorben(an_gast["welcome"]):
		neuling._willkommen = false
		neuling._handle_guest_message("welcome", paket)
		namen_ok = namen_ok and neuling._net_name != "" and neuling.roster is Array
	_check(namen_ok, "ein kaputtes erstes welcome lässt einen Namen übrig")
	neuling.free()
	# Danach spielt es sich normal weiter.
	lyra.leave_map()
	_szene(host, r.host_gs)
	_pump(r.netze(), func() -> bool: return _gesehen(r, "Lyra") == -99)
	host.notify_dungeon_opened()
	_check(_beitreten(r, 0) and _lauf_abdruck(lyra_gs) == _lauf_abdruck(r.host_gs), "danach klappt der Beitritt wie immer")
	lyra._portal_frist_ms = 0
	_check(_ins_portal(r, int(fund[1])), "und das Portal auch")
	_schliessen(r)


## Bytes, die nicht einmal JSON sind. JSON.parse_string meldet sie als
## Engine-Fehler; gezählt werden hier deshalb nur Skriptfehler.
class SkriptWaechter extends FehlerWaechter:
	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			super(function, file, line, code, rationale, editor_notify, error_type, script_backtraces)


func _test_rohdaten() -> void:
	print("Rohdaten statt JSON (Engine-Meldungen „Parse JSON failed“ sind hier erwartet):")
	var r := _runde(1)
	var host := r.host
	var lyra := r.gaeste[0]
	_lauf_beginnen(r, 3, 1)
	_check(_beitreten(r, 0), "Lyra ist mit dem Host auf Ebene 4")
	var pakete: Array[PackedByteArray] = [PackedByteArray([0]), PackedByteArray([255, 254, 0, 128, 7])]
	for text in ["{", "[]", "null", "5", "\"x\"", "{}", "{\"t\":5}", "{\"t\":[]}", "{\"t\":\"pos\"}", "{\"t\":\"pos\",\"d\":[]}",
			"{\"t\":\"pos\",\"d\":null}", "{\"d\":{}}", "{\"t\":\"pos\",\"d\":{\"x\":1e999,\"y\":-1e999,\"floor\":1e999}}", "[".repeat(3000)]:
		pakete.append(String(text).to_utf8_buffer())
	for paket in pakete:
		lyra._server_peer.send(0, paket, ENetPacketPeer.FLAG_RELIABLE)
		host._guests[host.guest_ids()[0]]["peer"].send(0, paket, ENetPacketPeer.FLAG_RELIABLE)
	_ruhen(r, 30)
	_check(lyra.is_online() and host.guest_ids().size() == 1 and r.host_gs.party.size() == 2, "%d Rohpakete je Seite: Die Session steht" % pakete.size())
	lyra.praesenz_erneuern()
	lyra.update_presence(Vector2(77, 88), 3)
	_check(_pump(r.netze(), func() -> bool: return host.remote_players.get("Lyra", {}).get("pos", Vector2.ZERO) == Vector2(77, 88)),
		"danach kommt eine normale Meldung an")
	_schliessen(r)
