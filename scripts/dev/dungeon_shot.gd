extends Node
## Dev-Werkzeug: startet eine echte Spielszene (Standard: Dungeon) und
## speichert einen Screenshot.
##   godot --path . res://scripts/dev/dungeon_shot.tscn -- --shot=<pfad.png>
##     [--frames=60] [--zoom=10.5] [--taste=move_up] [--szene=res://…]
##     Lauf: [--ebene=N] (Ebenen-Index ab 0 des Haupt-Dungeons) [--stufe=S] (stattdessen eine
##            Testkarte dieser Gegnerstufe; --ebene ist dann ihre Ebene)
##            [--party=L] (vier Helden auf Level L mit Ausrüstung, nur im Speicher)
##     Portal: [--portal=ebene|frage|karte|ergebnis] (ein Lauf, in dem ab --ebene (Standard 3) ein Portal
##            steht; der Held steht daneben | die Rückfrage ist offen | die Party ist in der
##            Portal-Karte | ihr Boss ist besiegt, das Ergebnisfenster steht)
##            [--rastlager] (Dungeon mit --ebene=2, 5, 8 …: der Boss ist besiegt, das Rastlager steht)
##     Stadt: [--einstieg] (Einstiegsfenster am Dungeon-Tor) [--tiefste=N] (tiefster Einstieg, Index)
##            [--trophaeen=N] (Trophäen der ersten N großen Bosse stehen in der Stadt)
##     Kampf: [--ebene=N] (Gegner dieser Haupt-Ebene; mit --boss auf 14, 29, 44 … der große Boss)
##            [--feinde=wolf,baer,schleim] (feste Archetypen) [--boss] [--schmuck] [--animtest] [--ueberraschung=1|-1] [--wissen]
##     Optik: [--biom=0..4] (Wald, Höhle, Ruinen, Krypta, Höllenschlund; mit --stufe)
##            [--namen=P,O,S] (Namensteile = Varianten der Umgebung) [--kartenseed=N]
##            [--neben-treppe] (Held zwei Felder neben der Treppe, ohne sie zu betreten)
##            [--boss-raum] (mit --ebene=Boss-Ebene: Held am Eingang der Boss-Arena)
##            [--boss-gang] (Boss-Ebene: Held einige Felder vor der Arena im Gang)
##            [--truhe=0..4] (Truhe dieser Seltenheit öffnen: Lichtsäule + Namensschild)
##     Menüs: [--reiter=werte|traenke|material] (Inventar) [--hinweis] (Hinweis-Popup)
##            [--treppe-frage] (Dungeon: Rückfrage vor der Treppe mit Testzeilen)
##            [--ohne-party] (Hauptmenü: Heldenerstellung, nur im Speicher)
##            [--abschnitt=<id>] (Händler-Reiter) [--hover] (Inventar-Karte)
##     Leistung: [--ohne-vsync] (FPS ohne Bildschirm-Grenze messen, nur im Speicher)
##               [--fxschleife] (Kampf: Effekte + Treffer-Blitze alle 0.6 s während der Messung)
##               [--bildzeit] (die vier längsten Einzelbilder seit Szenenstart: Hänger)
##     Posen: [--posetest=<Kennung>] (erster Gegner wirkt z. B. Stachelpanzer, [--fxzeit=s])
##            [--phasekampf] (mit --boss: Phase 2 im laufenden Kampf, Bild bei Pose-Sekunde --fxzeit)
##     Sieg-Fenster: [--siegtest] [--vielbeute] (Gegner mit 8-facher Beute) [--taschen-voll]
##            (Taschen bis zum Limit gefüllt) [--aufstieg] (jeder Held knapp vor dem Level-Up)
##            [--siegseite=N] (Bild auf Seite N des Fensters, „Weiter »“ per Knopfdruck)
##     Sprache: [--englisch] (Englisch nur im Speicher, Slot 99)
##     Tooltip: [--tooltip] (ersten sichtbaren Knopf mit Tooltip-Text: Tooltip erzwingen)
##     Wiederbesuch: [--zweimal] (Szene bauen, verwerfen, NEU bauen — gemessen wird der
##            zweite Besuch: szenenübergreifende Caches)

## Eigener Speicher-Slot: das Werkzeug schreibt NIE in einen echten Spielstand (2026-10-19 überschrieb ein Testlauf
## Lutz' laufenden Run). Slot 99 taucht in der Spielstand-Übersicht nicht auf.
const TEST_SLOT := 99


func _ready() -> void:
	SaveManager.active_slot = TEST_SLOT
	if "--englisch" in OS.get_cmdline_user_args():
		# Nur im Speicher: Sprache des Spielstands (Slot 99), nie die echten Slots.
		GameState.language = "en"
	var pfad := ""
	var frames := 60
	var zoom := -1.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			pfad = arg.substr(7)
		elif arg.begins_with("--frames="):
			frames = int(arg.substr(9))
		elif arg.begins_with("--zoom="):
			zoom = float(arg.substr(7))
	for hinweis in ["dungeon", "portal", "menu"]:
		GameState.first_time(hinweis)  # Onboarding-Hinweise nicht ins Bild
	if "--ohne-vsync" in OS.get_cmdline_user_args():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	if "--bankheld" in OS.get_cmdline_user_args():
		# Bank-Training prüfen: Party auf 30, ein frischer Held auf der Bank.
		for member in GameState.party:
			member.level = 30
		GameState.recruit("Edda", &"krieger")
		if GameState.party.size() > 4 or GameState.reserve.is_empty():
			GameState.bench_hero(GameState.party.back())
		GameState.gold = 50000
	GameState.first_time("kampf")
	if "--ohne-party" in OS.get_cmdline_user_args():
		# Hauptmenü: Heldenerstellung zeigen (nur im Speicher, Slot 99).
		GameState.party.clear()
	if _wert("party") != "":
		_test_party(int(_wert("party")))
	for i in mini(int(_wert("trophaeen", "0")), GrosseBosse.REIHE.size()):
		GameState.grosse_bosse[GrosseBosse.REIHE[i]] = {"zeit": 1, "level": 1}
	if _wert("tiefste") != "":
		GameState.tiefste_ebene = maxi(0, int(_wert("tiefste")))
	var szenen_pfad := "res://scenes/dungeon/dungeon_scene.tscn"
	var biom := -1  # --biom=N erzwingt das Biom der --stufe-Karte (nur Optik-Vergleich)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--biom="):
			biom = int(arg.substr(7))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stufe="):
			var rng := RandomNumberGenerator.new()
			rng.seed = 4711
			GameState.start_run()
			GameState.current_run["card"] = CardFactory.make_card(int(arg.substr(8)), rng, biom)
		elif arg.begins_with("--szene="):
			szenen_pfad = arg.substr(8)
	# --namen=P,O,S: Namensteile der --stufe-Karte setzen (Karten-Varianten,
	# BiomStil.fuer_karte); --kartenseed=N setzt ihren Seed (nur im Speicher).
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--namen=") and GameState.current_run.has("card"):
			var teile: Array[int] = []
			for t in arg.substr(8).split(","):
				teile.append(int(t))
			GameState.current_run["card"].name_teile = teile
		elif arg.begins_with("--kartenseed=") and GameState.current_run.has("card"):
			GameState.current_run["card"].seed = int(arg.substr(13))
	# Ohne Testkarte: der Haupt-Dungeon. Ein Portal sucht sich seinen Lauf selbst.
	if "dungeon" in szenen_pfad or "battle" in szenen_pfad:
		if _wert("portal") != "":
			_portal_vorbereiten()
		elif GameState.current_run.is_empty():
			_haupt_lauf(int(_wert("ebene", "0")))
	# --verletzt: Party auf halbe HP (Heilschrein testen).
	if "--verletzt" in OS.get_cmdline_user_args():
		for held in GameState.party:
			held.hp = maxi(1, held.max_hp / 2)
	# --ebene=N mit --stufe: direkt auf Ebene N (0-basiert) der Testkarte starten.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ebene=") and _wert("stufe") != "" and GameState.current_run.has("card"):
			GameState.current_run["floor"] = int(arg.substr(8))
			GameState.current_run["player_pos"] = Vector2.ZERO
	# --rastlager: der Boss der Ebene ist besiegt (Bilanz und Serie als Beispiel).
	if "--rastlager" in OS.get_cmdline_user_args() and GameState.current_run.has("card"):
		_bilanz_fuellen()
		GameState.current_run["boss_defeated"] = true
		GameState.boss_besiegt(int(GameState.current_run["floor"]))
		GameState.boss_wahlen.clear()  # nur das Rastlager, nicht die Wahl davor
		GameState.serien_boss_merken(GameState.party)
	# --treppe: Held steht neben der Treppe der aktuellen Ebene (Ebenenwechsel testen).
	if "--treppe" in OS.get_cmdline_user_args() and GameState.current_run.has("card"):
		var treppen_karte := DungeonGenerator.generate(GameState.current_run["card"],
			int(GameState.current_run.get("floor", 0)))
		GameState.current_run["player_pos"] = DungeonMap.cell_center_px(treppen_karte.stairs_cell) + Vector2(0, 1)
	# --neben-treppe: Held steht zwei Felder neben der Treppe (Treppen-Optik).
	if "--neben-treppe" in OS.get_cmdline_user_args() and GameState.current_run.has("card"):
		var karte_t := DungeonGenerator.generate(GameState.current_run["card"],
			int(GameState.current_run.get("floor", 0)))
		for versatz in [Vector2i(0, 2), Vector2i(2, 0), Vector2i(0, -2), Vector2i(-2, 0), Vector2i(2, 2)]:
			if karte_t.is_floor(karte_t.stairs_cell + versatz):
				GameState.current_run["player_pos"] = DungeonMap.cell_center_px(karte_t.stairs_cell + versatz)
				break
	# --boss-raum: Held steht im Eingang der Boss-Arena (Boss-Ebene, Optik).
	if "--boss-raum" in OS.get_cmdline_user_args() and GameState.current_run.has("card"):
		var karte_b := DungeonGenerator.generate(GameState.current_run["card"],
			int(GameState.current_run.get("floor", 0)))
		var eingang := WeltBau.boss_eingang(karte_b, WeltBau.boss_raum(karte_b))
		if eingang.x >= 0:
			GameState.current_run["player_pos"] = DungeonMap.cell_center_px(eingang + Vector2i(1, 0))
	# --boss-gang: Held steht einige Felder vor der Boss-Arena im Gang
	# (Boss-Lichtsäule als Wegweiser, Optik).
	if "--boss-gang" in OS.get_cmdline_user_args() and GameState.current_run.has("card"):
		var karte_g := DungeonGenerator.generate(GameState.current_run["card"],
			int(GameState.current_run.get("floor", 0)))
		var eingang_g := WeltBau.boss_eingang(karte_g, WeltBau.boss_raum(karte_g))
		for abstand in [7, 6, 5, 8, 4, 3]:
			var zelle: Vector2i = eingang_g - Vector2i(abstand, 0)
			if eingang_g.x >= 0 and karte_g.is_floor(zelle):
				GameState.current_run["player_pos"] = DungeonMap.cell_center_px(zelle)
				break
	# Besondere Dungeons: --regel=<id> setzt die Sonderregel, --tresor sucht
	# eine Karte mit Tresor auf Ebene 1 und stellt den Helden daneben.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--regel=") and GameState.current_run.has("card"):
			GameState.current_run["card"].sonderregel = StringName(arg.substr(8))
			GameState.current_run["card"].sonder_element = Enums.Element.FIRE
	if "--tresor" in OS.get_cmdline_user_args() and GameState.current_run.has("card"):
		var karte: DungeonCard = GameState.current_run["card"]
		for versuch in 200:
			var map := DungeonGenerator.generate(karte, 0)
			if map.tresor_cell.x >= 0:
				var traeger: Vector2i = map.enemies[0]["cell"]
				for gegner in map.enemies:
					if int(gegner["id"]) == map.schluessel_id:
						traeger = gegner["cell"]
				GameState.current_run["player_pos"] = DungeonMap.cell_center_px(map.tresor_cell) \
					+ Vector2(0, 40)
				if "--offen" in OS.get_cmdline_user_args():
					GameState.current_run["tresore"] = [0]
				if "--traeger" in OS.get_cmdline_user_args():
					GameState.current_run["player_pos"] = DungeonMap.cell_center_px(traeger) + Vector2(0, 60)
				break
			karte.seed += 1
	# Kampf mit echter Begegnung der aktuellen Karte (statt Menü-Testkampf).
	if "battle" in szenen_pfad and GameState.current_run.has("card"):
		var boss := "--boss" in OS.get_cmdline_user_args()
		var rng := RandomNumberGenerator.new()
		rng.seed = 99
		var feinde := EnemyFactory.make_encounter(GameState.current_run["card"], rng, boss,
			int(GameState.current_run.get("floor", 0)))
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--feinde="):
				# Optik-Prüfung: Begegnung aus festen Archetypen (z. B. wolf,baer,schleim);
				# beim Boss wird der erste zum Boss.
				var liste: Array[Combatant] = []
				for id in arg.substr(9).split(","):
					var gegner := EnemyFactory.build(EnemyLibrary.get_archetype(StringName(id)), 3, rng)
					gegner.is_boss = boss and liste.is_empty()
					liste.append(gegner)
				feinde = liste
		if "--schmuck" in OS.get_cmdline_user_args():
			# Rang-Optik prüfen: 1. gülden, 2. Elite, 3. Champion.
			EnemyFactory._gild(feinde[0])
			if feinde.size() > 1:
				feinde[1].set_meta(&"rang", "elite")
			if feinde.size() > 2:
				feinde[2].set_meta(&"rang", "champion")
		if "--sonder" in OS.get_cmdline_user_args():
			# Sondergegner-Optik: 1. gülden, 2. strahlend.
			EnemyFactory._gild(feinde[0])
			if feinde.size() > 1:
				EnemyFactory._strahlen(feinde[1])
		if "--vielbeute" in OS.get_cmdline_user_args():
			# Sieg-Fenster mit viel Beute (nur im Speicher): 8-fache Drop-Chance.
			for feind: Combatant in feinde:
				feind.loot_mult *= 8.0
		if "--taschen-voll" in OS.get_cmdline_user_args():
			# Volle Taschen: jede Beute-Zeile bekommt den „wartet“-Zusatz.
			var tier: int = GameState.current_run["card"].tier
			while GameState.inventory.size() < GameState.TASCHEN_LIMIT:
				GameState.inventory.append(LootGenerator.roll_item(tier, rng))
		if "--aufstieg" in OS.get_cmdline_user_args():
			for held: Combatant in GameState.party:
				held.xp = held.xp_to_next() - 1
		var ueberraschung := 0
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--ueberraschung="):
				ueberraschung = int(arg.substr(16))
		if "--wissen" in OS.get_cmdline_user_args():
			# Schwächen-Chips prüfen: alles als entdeckt markieren (nur im Speicher).
			for feind: Combatant in feinde:
				for element in feind.element_faktoren:
					GameState.entdecke_element(feind.wissens_schluessel(), int(element))
		GameState.pending_battle = {"enemy_id": -1, "is_boss": boss, "enemies": feinde,
			"ueberraschung": ueberraschung}
	if "--direkt" in OS.get_cmdline_user_args():
		# Wie im echten Spiel als Hauptszene (Szenenwechsel/Neuladen testbar);
		# mit --quit-after=<frames> beenden, Ausgabe = Log.
		get_tree().change_scene_to_file.call_deferred(szenen_pfad)
		return
	if "--zweimal" in OS.get_cmdline_user_args():
		# Erster Besuch: bauen, Reiter öffnen, Icons fertig rendern lassen,
		# wieder verwerfen — gemessen wird danach der zweite Besuch.
		var erst: Node = load(szenen_pfad).instantiate()
		add_child(erst)
		for i in 10:
			await get_tree().process_frame
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--abschnitt=") and erst.has_method(&"_open_section"):
				erst._open_section(StringName(arg.substr(12)))
		for i in 60:
			await get_tree().process_frame
		erst.queue_free()
		for i in 3:
			await get_tree().process_frame
	var szene: Node = load(szenen_pfad).instantiate()
	var aufbau_start := Time.get_ticks_usec()
	add_child(szene)
	if "--bildzeit" in OS.get_cmdline_user_args():
		print("Bildzeit Szenenaufbau (_ready): %.1f ms" % ((Time.get_ticks_usec() - aufbau_start) / 1000.0))
	if _wert("portal") != "" and "_enemies" in szene:
		_umgebung_raeumen(szene)
	if zoom > 0.0 and "_welt" in szene:
		szene._welt._zoom = zoom
	var taste := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--taste="):
			taste = arg.substr(8)
	var start: Vector2 = szene.player_pos if "player_pos" in szene else Vector2.ZERO
	if taste != "":
		Input.action_press(StringName(taste))
	var messbeginn := 0
	# --fxschleife: während der Messung alle 0.6 s die --fxtest-Effekte und
	# Treffer-Blitze auslösen (FPS im Kampf mit vielen Effekten).
	var schleife := "--fxschleife" in OS.get_cmdline_user_args() and "battle" in szene
	var naechster_fx := 0
	var erster_fx := -1  # Bild des ersten Effekts (Hänger durch Shader-Kompilierung?)
	var erster_fx_ms := 0
	var max_bildzeit := 0
	var max_bei_ms := 0
	var bildzeit := "--bildzeit" in OS.get_cmdline_user_args()
	var bildzeiten: Array = []
	var letzte := Time.get_ticks_usec()
	# Erster Effekt frühestens 1 s nach Szenenstart (wie im Spiel: Auftritt,
	# Befehlswahl) — das Vorwärmen der Bühne läuft in den ersten 0.4 s.
	var fx_ab := Time.get_ticks_msec() + 1000
	for i in frames:
		if i == frames / 2:
			messbeginn = Time.get_ticks_usec()
		if schleife and Time.get_ticks_msec() >= maxi(naechster_fx, fx_ab) and i > 20:
			naechster_fx = Time.get_ticks_msec() + 600
			if erster_fx < 0:
				erster_fx = i
				erster_fx_ms = Time.get_ticks_msec()
			szene._buehne.effekte.abspielen(_fx_ereignisse(szene), szene._ort_fuer)
			for feind: Combatant in szene.battle.enemies:
				szene._flash_sprite(feind, false)
		await get_tree().process_frame
		var jetzt := Time.get_ticks_usec()
		# Zeit- statt Bildfenster: ohne VSync sind 60 Bilder nur ~40 ms — die
		# Einschläge (Explosionen, Krit, Hit-Stop) kämen erst danach.
		if erster_fx >= 0 and Time.get_ticks_msec() - erster_fx_ms < 1500 and jetzt - letzte > max_bildzeit:
			max_bildzeit = jetzt - letzte
			max_bei_ms = Time.get_ticks_msec() - erster_fx_ms
		if bildzeit:
			bildzeiten.append([jetzt - letzte, i])
		letzte = jetzt
	if bildzeit:
		# Längste Einzelbilder seit Szenenstart (Bild 0 = erster _process nach
		# _ready: Figurenbau, Porträts) — Hänger vorher/nachher vergleichen.
		bildzeiten.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		var text := ""
		for eintrag in bildzeiten.slice(0, 4):
			text += "  %.1f ms (Bild %d)" % [float(eintrag[0]) / 1000.0, int(eintrag[1])]
		print("Bildzeit-Max:" + text)
	if schleife:
		print("Bildzeit-Max in 1.5 s nach dem ersten Effekt: %.1f ms (bei +%d ms)" % [max_bildzeit / 1000.0,
			max_bei_ms])
	if frames >= 20:
		# Mittel über die zweite Hälfte: die erste schluckt Shader-Kompilierung.
		var dauer := float(Time.get_ticks_usec() - messbeginn) / 1000000.0
		print("FPS-Mittel (2. Hälfte): %.1f" % (float(frames - frames / 2) / maxf(dauer, 0.0001)))
		print("Zeichenaufrufe/Bild: %d  Objekte: %d  Primitive: %d" % [
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	if "--mehrfach" in OS.get_cmdline_user_args() and "battle" in szene:
		# Mehrfachtreffer im Bild: erster Held haut mit Waffenangriff + 2 Zusatztreffern.
		var skill := Skill.new()
		skill.display_name = "Dreifachhieb"
		for id in [&"src_weapon", &"mod_treffer", &"mod_treffer"]:
			skill.blocks.append(BlockLibrary.get_block(id))
		for feind: Combatant in szene.battle.enemies:
			feind.max_hp *= 20
			feind.hp = feind.max_hp
		var erster := true
		for held: Combatant in szene._pending_local.duplicate():
			var ziel: Combatant = szene.battle.enemies.front()
			if erster:
				held.mp = 999
				szene._set_plan(held, {"kind": "skill", "skill": skill, "target": ziel})
				erster = false
			else:
				szene._set_plan(held, {"kind": "defend"})
		var sek := float(OS.get_environment("MEHRFACH_SEK")) if OS.get_environment("MEHRFACH_SEK") != "" else 1.3
		await get_tree().create_timer(sek).timeout
	if "--schild" in OS.get_cmdline_user_args() and "battle" in szene:
		# Überheilung im Bild: erster Held (Heiligstab) heilt den fast vollen zweiten.
		var heil := Skill.new()
		heil.display_name = "Heilung"
		for id in [&"src_spell", &"elem_holy", &"form_ally", &"tech_ueberheilung"]:
			heil.blocks.append(BlockLibrary.get_block(id))
		for feind: Combatant in szene.battle.enemies:
			feind.max_hp *= 20
			feind.hp = feind.max_hp
		var helden: Array = szene._pending_local.duplicate()
		var heiler: Combatant = helden[0]
		var patient: Combatant = helden[1] if helden.size() > 1 else heiler
		heiler.equip(ItemLibrary.make_item(&"heiligstab"))
		heiler.mp = 999
		patient.hp = patient.max_hp - 1
		for held: Combatant in helden:
			if held == heiler:
				szene._set_plan(held, {"kind": "skill", "skill": heil, "target": patient})
			else:
				szene._set_plan(held, {"kind": "defend"})
		var sek := float(OS.get_environment("MEHRFACH_SEK")) if OS.get_environment("MEHRFACH_SEK") != "" else 1.3
		await get_tree().create_timer(sek).timeout
	if "--siegtest" in OS.get_cmdline_user_args() and "battle" in szene:
		# Sieg herbeiführen und prüfen, ob „Weiter“ erreichbar ist: Maus drauf,
		# was liegt darunter, wer hat den Tastatur-Fokus?
		if "--punkte" in OS.get_cmdline_user_args():
			for held: Combatant in szene.battle.players:
				held.stat_points = 5
		for runde in 6:
			if szene.battle.is_over:
				break
			for feind: Combatant in szene.battle.enemies:
				feind.hp = mini(feind.hp, 1)
			for held: Combatant in szene._pending_local.duplicate():
				var ziel: Combatant = szene.battle.enemies.filter(
					func(c: Combatant) -> bool: return c.is_alive()).front()
				szene._set_plan(held, {"kind": "attack", "target": ziel})
			await get_tree().create_timer(6.0).timeout
		await get_tree().create_timer(1.0).timeout
		var knopf: Button = null
		for b in szene.find_children("*", "Button", true, false):
			if (b as Button).text in ["Weiter", "Continue", "Weiter »", "Next »"] \
					and (b as Button).is_visible_in_tree():
				knopf = b
		print("SIEGTEST Knopf: ", knopf.text if knopf else "-", "  disabled: ", knopf.disabled if knopf else "-")
		if knopf != null:
			# Ganz im Bild? (Viel Beute schob „Weiter“ früher unten hinaus.)
			print("SIEGTEST im Bild: ", get_viewport().get_visible_rect().encloses(knopf.get_global_rect()),
				"  ", knopf.get_global_rect())
		if knopf != null:
			get_viewport().warp_mouse(knopf.get_global_rect().get_center())
			await get_tree().process_frame
			await get_tree().process_frame
			var unter := get_viewport().gui_get_hovered_control()
			print("SIEGTEST unter der Maus: ", unter, " ", unter.get_path() if unter else "")
		var fokus := get_viewport().gui_get_focus_owner()
		print("SIEGTEST Fokus: ", fokus, " ", fokus.get_path() if fokus else "")
		# Sicherheitsnetz: Fokus weg, Taste D » Fokus muss zurückkommen.
		get_viewport().gui_release_focus()
		for gedrueckt in [true, false]:
			var druck := InputEventKey.new()
			druck.physical_keycode = KEY_D
			druck.pressed = gedrueckt
			Input.parse_input_event(druck)
			await get_tree().process_frame
		var neu := get_viewport().gui_get_focus_owner()
		print("SIEGTEST nach D: ", neu.get_path() if neu else "kein Fokus")
		print("SIEGTEST E bestätigt: ", InputMap.action_has_event(&"ui_accept", _taste(KEY_E)))
		if "--listentest" in OS.get_cmdline_user_args():
			# Scroll-Liste per Tastatur: W » Liste, S scrollt, am Ende S » Weiter.
			for zug in ["W", "S", "S", "S", "W", "S", "S", "S", "S", "S", "S", "S", "S", "S", "S", "S", "S", "S", "S", "S"]:
				for gedrueckt in [true, false]:
					var ev := InputEventKey.new()
					ev.physical_keycode = KEY_W if zug == "W" else KEY_S
					ev.pressed = gedrueckt
					Input.parse_input_event(ev)
					await get_tree().process_frame
				await get_tree().process_frame
				var f := get_viewport().gui_get_focus_owner()
				print("LISTE %s » %s  scroll=%s" % [zug, (f as Button).text if f is Button else f.get_class() if f else "-",
					(f as ScrollContainer).scroll_vertical if f is ScrollContainer else "-"])
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--siegseite="):
				for seite in int(arg.substr(12)) - 1:
					for b in szene.find_children("*", "Button", true, false):
						if (b as Button).text in ["Weiter »", "Next »"] and (b as Button).is_visible_in_tree():
							(b as Button).pressed.emit()
							break
					for i in 4:
						await get_tree().process_frame
				var f := get_viewport().gui_get_focus_owner()
				print("SIEGTEST Seite %s, Fokus: %s" % [arg.substr(12), (f as Button).text if f is Button else str(f)])
				for b in szene.find_children("*", "Button", true, false):
					if (b as Button).is_visible_in_tree():
						print("SIEGTEST   Knopf '%s' im Bild: %s" % [(b as Button).text.replace("\n", " ").left(40),
							get_viewport().get_visible_rect().encloses((b as Button).get_global_rect())])
	if "--tastentest" in OS.get_cmdline_user_args() and "battle" in szene:
		# Ganzer Kampfende-Ablauf NUR mit Tasten (E, W/A/S/D) — Fokus nach jedem Schritt.
		for zug in ["E", "E", "D", "D", "S", "D", "A", "S", "S", "S", "S", "S", "E", "E", "S", "E"]:
			var code: Key = {"E": KEY_E, "W": KEY_W, "A": KEY_A, "S": KEY_S, "D": KEY_D}[zug]
			for gedrueckt in [true, false]:
				var ev := InputEventKey.new()
				ev.physical_keycode = code
				ev.pressed = gedrueckt
				Input.parse_input_event(ev)
				await get_tree().process_frame
			await get_tree().process_frame
			var f := get_viewport().gui_get_focus_owner()
			var name := "-"
			if f is Button:
				name = (f as Button).text.replace("\n", " ")
				if name == "":
					name = "%s %s" % [f.get_path(), f.get_global_rect()]
			print("TASTE %s » Fokus: %s" % [zug, name])
	if "--abstimmung" in OS.get_cmdline_user_args() and szene.has_method(&"_abstimmung_anzeigen"):
		szene._abstimmung_anzeigen({"id": 1, "art": "treppe", "floor": 0, "von": "Lyra",
			"teilnehmer": ["Lyra", Net.my_hero_name(), "Bram"], "ja": ["Lyra"]})
		await get_tree().process_frame
	if "--animtest" in OS.get_cmdline_user_args() and "battle" in szene:
		# Kampfanimationen im Standbild prüfen: Blitz+Wackeln, Puls, Verpuffen.
		var feinde: Array = szene.battle.enemies
		szene._flash_sprite(feinde[0], false)
		szene._shake_sprite(feinde[0])
		if feinde.size() > 1:
			szene._pulse_sprite(feinde[1])
		if feinde.size() > 2:
			feinde[2].hp = 0
		for i in 5:
			await get_tree().process_frame
	if "--ringtest" in OS.get_cmdline_user_args() and szene.has_method(&"_auf_slot_ablegen"):
		# Inventar: einen Ring per Drop-Logik in Ring 2 legen und seine Karte zeigen
		# (nur im Speicher — die Szene speichert dabei nicht).
		for item in GameState.inventory:
			if item.base.slot == Enums.EquipSlot.RING_1:
				szene._auf_slot_ablegen({"item": item, "slot": -1}, Enums.EquipSlot.RING_2)
				await get_tree().process_frame
				szene._popup_zeigen(item, true)
				break
		for i in 5:
			await get_tree().process_frame
	if "--hover" in OS.get_cmdline_user_args() and szene.has_method(&"_popup_zeigen") \
			and not GameState.inventory.is_empty():
		szene._popup_zeigen(GameState.inventory[0])  # Inventar: Hover-Karte zeigen
		for i in 5:
			await get_tree().process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--reiter=") and "_tab_buttons" in szene:
			# Inventar: Reiter per Knopfdruck öffnen (werte, traenke, material …).
			var knopf: Button = szene._tab_buttons.get(StringName(arg.substr(9)))
			if knopf != null:
				knopf.pressed.emit()
				for i in 5:
					await get_tree().process_frame
	if "--hinweis" in OS.get_cmdline_user_args():
		# Popup-Optik prüfen (Hinweisfenster, nur Werkzeug-Text).
		UiTheme.show_hint(szene, "Hinweis (Testbild)", "Popup im Holz-Look: Titel, Fließtext und OK — bedienbar mit WASD + E.")
		for i in 5:
			await get_tree().process_frame
	if "--treppe-frage" in OS.get_cmdline_user_args() and szene.has_method(&"_treppe_fragen"):
		var offen: Array[String] = ["3 Truhen", "Tresor (Schlüssel gefunden)"]
		if GameState.language == "en":
			offen = ["3 chests", "Vault (key found)"]
		szene._treppe_fragen(offen)
		for i in 40:  # die Tafel ploppt erst auf (Bewegung)
			await get_tree().process_frame
	if _wert("portal") == "frage" and szene.has_method(&"_portal_fragen"):
		for event: Dictionary in szene._events:
			if event["type"] == DungeonGenerator.EventType.PORTAL:
				szene._portal_fragen(event)
		for i in 40:  # die Tafel ploppt erst auf (Bewegung)
			await get_tree().process_frame
	if "--einstieg" in OS.get_cmdline_user_args() and szene.has_method(&"ki_gehe_zu"):
		_letzter_lauf_beispiel()
		szene.ki_gehe_zu(&"portal")
		for i in 40:
			await get_tree().process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--abschnitt=") and szene.has_method(&"_open_section"):
			szene._open_section(StringName(arg.substr(12)))  # Händler-Reiter
			for i in 5:
				await get_tree().process_frame
	if "_ziehen" in szene:
		# Werkstatt: --held=<Party-Index> wählt den Helden, --ziehen=<Klotz-ID>
		# zeigt die Sockel so, als würde dieser Klotz gerade gezogen.
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--held="):
				szene._selected = GameState.party[int(arg.substr(7))]
				szene._rebuild_all()
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--vorlage="):  # Vorlage N in Slot 2 (Vorschau prüfen)
				var angebot: Array = szene._vorlagen_fuer_helden()
				var nr := int(arg.substr(10))
				if nr < angebot.size() and szene._selected.skills.size() > 1:
					szene._vorlage_anwenden(szene._selected.skills[1], angebot[nr])
					szene._geaendert = false  # Werkzeug: nie den Spielstand anfassen
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--ziehen="):
				szene._ziehen = BlockLibrary.get_block(StringName(arg.substr(9)))
				szene._refresh_editors()
		for i in 20:
			await get_tree().process_frame
		if "--buch" in OS.get_cmdline_user_args():  # Rezeptbuch mit allen Vorlagen
			for vorlage in szene._vorlagen_fuer_helden():
				WerkstattLogik.ins_buch(szene._selected, vorlage)
			szene._rechts_zeigen(&"buch")
			szene._geaendert = false  # Werkzeug: nie den Spielstand anfassen
			for i in 5:
				await get_tree().process_frame
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--bib="):  # Klotz-Liste um N Pixel scrollen
				var scroll := szene._library_list.get_parent() as ScrollContainer
				if scroll != null:
					scroll.scroll_vertical = int(arg.substr(6))
				for i in 5:
					await get_tree().process_frame
	if "--auto" in OS.get_cmdline_user_args() and "battle" in szene:
		# Echte Runde durchspielen: jeder Held wirkt seinen ersten Skill (sonst
		# Angriff) auf den ersten Gegner — prüft Effekte im echten Ablauf.
		for runde in 2:
			for held: Combatant in szene._pending_local.duplicate():
				var ziel: Combatant = szene.battle.enemies.filter(
					func(c: Combatant) -> bool: return c.is_alive()).front()
				var skill: Skill = held.skills[0] if not held.skills.is_empty() \
					and held.skills[0].is_valid(held) else null
				if skill != null:
					szene._set_plan(held, {"kind": "skill", "skill": skill, "target": ziel})
				else:
					szene._set_plan(held, {"kind": "attack", "target": ziel})
			var sek := float(OS.get_environment("AUTO_SEK")) if OS.get_environment("AUTO_SEK") != "" else 7.0
			await get_tree().create_timer(sek).timeout
			if szene.battle.is_over:
				break
	if "--fxtest" in OS.get_cmdline_user_args() and "battle" in szene:
		# Kampf-Effekte im Standbild: je Gegner ein Element (mit Schwäche/
		# Resistenz/Krit), auf den Helden Heilung und Buffs.
		var feinde: Array = szene.battle.enemies
		var ereignisse := _fx_ereignisse(szene)
		# Dauerhafte Status-Anzeigen an den Figuren.
		var zustaende := [[Enums.Status.BURN, Enums.Status.ATK_UP], [Enums.Status.STUN, Enums.Status.MARKED],
			[Enums.Status.SHIELD, Enums.Status.POISON_DOT], [Enums.Status.FROZEN]]
		for i in feinde.size():
			for status in zustaende[i % zustaende.size()]:
				feinde[i].add_status(status, 3, 5)
		szene._refresh_all()
		szene._buehne.effekte.abspielen(ereignisse, szene._ort_fuer)
		var fx_zeit := 0.3  # Sekunden nach dem Auslösen (Bildzahl schwankt beim Shader-Kompilieren)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--fxzeit="):
				fx_zeit = float(arg.substr(9))
		await get_tree().create_timer(fx_zeit).timeout
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--posetest=") and "battle" in szene:
			# Sonderpose im echten Ablauf: der erste Gegner wirkt die Fähigkeit mit
			# dieser Kennung (eigene Skills, sonst seine Kombo-Skills) — Battle-
			# Ereignis "faehigkeit" » KampfEffekte » Bühne » Gliederpuppe.
			var kennung := arg.substr(11)
			var feind: Combatant = szene.battle.enemies[0]
			var auswahl: Skill = null
			var kandidaten: Array = feind.skills.duplicate()
			kandidaten.append_array(EnemyLibrary.kombos_fuer(feind.archetype_id, 999))
			for skill: Skill in kandidaten:
				if String(skill.get_meta(&"fx_id", "")) == kennung:
					auswahl = skill
			print("POSETEST %s: %s" % [kennung, "gefunden" if auswahl != null else "fehlt"])
			if auswahl != null:
				feind.mp = 9999
				szene._fx_puffer.clear()
				szene._pulse_sprite(feind)
				var ziel: Combatant = feind if auswahl.get_form() in [Enums.SkillForm.SELF, Enums.SkillForm.AURA,
					Enums.SkillForm.ALLY] else szene.battle.players[0]
				szene.battle.use_skill(feind, auswahl, ziel)
				szene._effekte_abspielen()
				var e: Dictionary = szene._buehne._eintraege.get(feind, {})
				print("POSETEST Pose: '%s'" % e.get("pose", ""))
				var warte := 0.6
				for a in OS.get_cmdline_user_args():
					if a.begins_with("--fxzeit="):
						warte = float(a.substr(9))
				await get_tree().create_timer(warte).timeout
				print("POSETEST Angriff unterdrückt: %s" % (float(e.get("aktion", -1.0)) < 0.0))
	if "--phasekampf" in OS.get_cmdline_user_args() and "battle" in szene:
		# Phasenwechsel im LAUFENDEN Kampf (nicht von Hand ausgelöst): der Boss
		# steht knapp über 66 %, die Helden greifen an, Battle löst Phase 2 aus
		# » Ereignis » KampfUi.phasen_auftritt » Bühne. Bild mitten in der Pose.
		var boss_k: Combatant = null
		for feind: Combatant in szene.battle.enemies:
			if feind.is_boss:
				boss_k = feind
		if boss_k != null:
			boss_k.hp = int(boss_k.max_hp * 0.66) + 2
			for held: Combatant in szene._pending_local.duplicate():
				szene._set_plan(held, {"kind": "attack", "target": boss_k})
			var e: Dictionary = szene._buehne._eintraege.get(boss_k, {})
			var mitte := 0.5
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--fxzeit="):
					mitte = float(a.substr(9))
			var gesehen := false
			for i in 1200:
				await get_tree().process_frame
				if float(e.get("phase_t", -1.0)) >= mitte:
					gesehen = true
					break
			print("PHASEKAMPF Phase %d, Phasen-Pose im laufenden Kampf: %s" % [boss_k.boss_phase, gesehen])
	if "--phasetest" in OS.get_cmdline_user_args() and "battle" in szene:
		# Boss-Phasenwechsel im Bild: Phase 2 (bzw. --phase=N) am Boss auslösen.
		var phase := 2
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--phase="):
				phase = int(arg.substr(8))
		for feind: Combatant in szene.battle.enemies:
			if feind.is_boss:
				for p in range(2, phase + 1):
					KampfUi.phasen_auftritt(szene, szene._buehne, feind, p)
		var warte := 1.6
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--fxzeit="):
				warte = float(arg.substr(9))
		await get_tree().create_timer(warte).timeout
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--kit="):
			# Heldenerstellung (--ohne-party): Startausrüstung N wählen (zweite Auswahlliste).
			var listen := szene.find_children("*", "OptionButton", true, false)
			if listen.size() >= 2:
				var kit := listen[1] as OptionButton
				kit.select(int(arg.substr(6)))
				kit.item_selected.emit(int(arg.substr(6)))
			for i in 10:
				await get_tree().process_frame
	for arg in OS.get_cmdline_user_args():
		if arg == "--tooltip" or arg.begins_with("--tooltip="):
			# Pergament-Tooltip im Bild: Mausbewegung (nur als Ereignis, der
			# echte Zeiger bleibt) auf das erste sichtbare Element mit Tooltip —
			# mit --tooltip=<Text> auf einen Knopf, dessen Text das enthält.
			var such := arg.substr(10) if arg.begins_with("--tooltip=") else ""
			var ziel: Control = null
			for k in szene.find_children("*", "Control", true, false):
				var c := k as Control
				if c.tooltip_text.is_empty() or not c.is_visible_in_tree():
					continue
				if such != "" and not (c is Button and (c as Button).text.contains(such)):
					continue
				ziel = c
				break
			print("TOOLTIP Ziel: ", ziel.get_path() if ziel else "keins")
			if ziel != null:
				# Ereignisse kommen in Fensterkoordinaten (Fenster ≠ 1280×720).
				var fenster_pos: Vector2 = get_viewport().get_final_transform() \
					* ziel.get_global_rect().get_center()
				for schritt in 3:
					var bewegung := InputEventMouseMotion.new()
					bewegung.position = fenster_pos + Vector2(schritt, 0)
					bewegung.global_position = bewegung.position
					bewegung.relative = Vector2(1, 0)
					Input.parse_input_event(bewegung)
					await get_tree().process_frame
				await get_tree().create_timer(1.4).timeout
				print("TOOLTIP unter der Maus: ", get_viewport().gui_get_hovered_control())
	# --truhe=<0..4>: eine Truhe dieser Seltenheit am Helden öffnen (Beute-
	# Inszenierung: Lichtsäule und Namensschild), Bild kurz danach.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--truhe=") and "_open_chest" in szene:
			var kiste := {"id": 9000, "gold": 5, "rarity": int(arg.substr(8)), "pos": szene.player_pos}
			szene._chests.append(kiste)
			szene._open_chest(kiste)
			await get_tree().create_timer(0.45).timeout
	if taste != "":
		Input.action_release(StringName(taste))
		var weg: Vector2 = szene.player_pos - start
		print("BEWEGUNG %s: Karte %s  (Welt-Bodenrichtung %s)" % [taste, weg.round(), weg.normalized()])
	if "map" in szene:
		print("FPS: ", Engine.get_frames_per_second(), "  Karte: ", szene.map.width, "x", szene.map.height)
	else:
		print("FPS: ", Engine.get_frames_per_second())
	await RenderingServer.frame_post_draw
	if pfad != "":
		get_viewport().get_texture().get_image().save_png(pfad)
	get_tree().quit()


func _wert(name: String, standard := "") -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % name):
			return arg.substr(name.length() + 3)
	return standard


## --party=L: vier Helden auf Level L mit seltener Ausrüstung, nur im Speicher.
func _test_party(level: int) -> void:
	GameState.party.clear()
	GameState.reserve.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	var kits := HeroLibrary.STARTER_LOADOUTS.keys()
	var namen := ["Aldric", "Mira", "Talin", "Runa"]
	for i in namen.size():
		GameState.recruit(namen[i], kits[i % kits.size()])
	for held: Combatant in GameState.party:
		while held.level < level:
			held.gain_xp(held.xp_to_next())
		for i in 8:
			held.equip(LootGenerator.roll_item_with_rarity(clampi(level, 1, 60), Enums.Rarity.RARE, rng))
		held.stat_points = 0
		held.recompute_derived()
		held.hp = held.max_hp
		held.mp = held.max_mp
	GameState.gold = 4321
	GameState.medals = 7


## Lauf im Haupt-Dungeon, der auf dieser Ebene (Index) steht.
func _haupt_lauf(ebene: int, run_seed := 1) -> void:
	var einstieg := ebene - ebene % DungeonGenerator.BOSS_ALLE
	GameState.tiefste_ebene = maxi(GameState.tiefste_ebene, einstieg)
	GameState.start_run(einstieg, run_seed)
	if ebene != einstieg:
		GameState.ebene_wechseln(ebene)


## Bilanz und Wunden eines längeren Laufs (Beispielwerte für die Fenster).
func _bilanz_fuellen() -> void:
	GameState.current_run["bilanz"] = {"gold": 1840, "xp": 5230, "items": {Enums.Rarity.RARE: 3, Enums.Rarity.MAGIC: 6,
		Enums.Rarity.COMMON: 4}, "medaillen": 1, "materialien": 14, "kaempfe": 11, "level_auf": 3, "portale": 0,
		"start_s": GameState.spielzeit_s - 1500.0, "teilweise": false}
	GameState.current_run["serie"] = 1
	for i in GameState.party.size():
		var held: Combatant = GameState.party[i]
		held.hp = maxi(1, held.max_hp * (i + 2) / 6)
		held.mp = held.max_mp / (i + 1)


func _letzter_lauf_beispiel() -> void:
	_haupt_lauf(maxi(0, GameState.tiefste_ebene - 3))
	_bilanz_fuellen()
	GameState.current_run["bilanz"]["portale"] = 1
	GameState.clear_run(GameState.AUSGANG_NIEDERLAGE)


## --portal: einen Lauf suchen, in dem auf der gewünschten oder der nächsten
## passenden Ebene ein Portal steht, und den Helden daneben stellen. Für „karte“
## und „ergebnis“ ist die Party schon hindurch.
func _portal_vorbereiten() -> void:
	var ebene := maxi(DungeonPortale.AB_EBENE, int(_wert("ebene", "3")))
	while DungeonGenerator.ist_boss_ebene(null, ebene) or DungeonGenerator.ebenen_art(
			HauptDungeon.karte_fuer(ebene), ebene) != DungeonGenerator.EbenenArt.NORMAL:
		ebene += 1
	for run_seed in range(1, 5000):
		if not DungeonPortale.hat_portal(ebene, run_seed) or PortalKarte.fuer_portal(run_seed, ebene).portal_ebenen != 2:
			continue
		var map := DungeonGenerator.generate(HauptDungeon.karte_fuer(ebene), ebene, -1, -1, run_seed)
		for event: Dictionary in map.events:
			if event["type"] != DungeonGenerator.EventType.PORTAL:
				continue
			# Der Held steht vor dem Portal, nicht dahinter (die Kamera schaut aus +x/+z).
			for versatz: Vector2i in [Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1)]:
				if not map.is_floor(event["cell"] + versatz):
					continue
				print("PORTAL Ebene %d, Lauf %d, Zelle %s" % [ebene + 1, run_seed, event["cell"]])
				_haupt_lauf(ebene, run_seed)
				GameState.current_run["player_pos"] = DungeonMap.cell_center_px(event["cell"] + versatz)
				if _wert("portal") in ["karte", "ergebnis"]:
					GameState.portal_betreten(PortalKarte.fuer_portal(run_seed, ebene), int(event["id"]), ebene)
				if _wert("portal") == "ergebnis":
					_bilanz_fuellen()
					# Die Dauer zählt sonst ab dem Laden der ersten Portal-Ebene.
					GameState.current_run["portal"]["bilanz_start"]["start_s"] = GameState.spielzeit_s - 540.0
					GameState.ebene_wechseln((GameState.current_run["card"] as DungeonCard).portal_ebenen)
					GameState.current_run["boss_defeated"] = true
				return


## Keine Gegner in der Nähe des Helden und kein Nachschub: Ein Kampf mitten in
## der Aufnahme wechselte die Szene, und das Werkzeug wartete ewig.
func _umgebung_raeumen(szene: Node) -> void:
	szene._gegner_max = 0
	szene._enemies.assign(szene._enemies.filter(func(e: Dictionary) -> bool:
		return (e["pos"] as Vector2).distance_to(szene.player_pos) > 12.0 * DungeonMap.TILE_SIZE))


## Testereignisse für --fxtest/--fxschleife: je Gegner ein Element (mit
## Schwäche/Resistenz), Krit, Heilung und ein Nahkampftreffer auf den Helden.
func _fx_ereignisse(szene: Node) -> Array:
	var feinde: Array = szene.battle.enemies
	var helden: Array = szene.battle.players
	var elemente := [Enums.Element.FIRE, Enums.Element.LIGHTNING, Enums.Element.ICE,
		Enums.Element.HOLY, Enums.Element.DARK, Enums.Element.POISON]
	var ereignisse: Array = []
	for i in feinde.size():
		ereignisse.append({"art": &"element", "von": helden[i % helden.size()], "an": feinde[i],
			"element": elemente[(i + int(OS.get_environment("FX_OFFSET"))) % elemente.size()],
			"faktor": [1.5, 1.0, 0.5][i % 3]})
	ereignisse.append({"art": &"krit", "von": helden[0], "an": feinde[0], "voll": true})
	if helden.size() > 1:
		ereignisse.append({"art": &"heilung", "von": helden[0], "an": helden[1]})
	ereignisse.append({"art": &"waffe", "von": feinde[0], "an": helden[0], "fern": false})
	return ereignisse


func _taste(code: Key) -> InputEventKey:
	var taste := InputEventKey.new()
	taste.physical_keycode = code
	return taste
