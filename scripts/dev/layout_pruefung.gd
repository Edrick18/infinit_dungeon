extends Node
## Dev-Werkzeug (UI-Layout-Prüfung): baut eine Szene mit Stress-Daten (nur im
## Speicher, Slot 99) und meldet Elemente außerhalb des Bildschirms, abgeschnittene
## Texte, Kinder, die aus ihrem Container ragen, und den Tastatur-Fokus nach
## einer Tastenfolge.
##   godot --path . res://scripts/dev/layout_pruefung.tscn -- --szene=res://… [--shot=pfad.png]
##     [--fenster=WxH] [--skala=1.15] [--filter=glatt|hart] [--englisch] [--stress] [--heldstufe=N] [--langnamen] [--helligkeit=0..2]
##     [--ebene=N (Dungeon, Kampf: Ebene N des Haupt-Dungeons statt einer Testkarte der --stufe)]
##     [--ebenenart=arena|labyrinth|schatz|dunkel [--arena-welle=N] (Dungeon: die erste solche Ebene des
##       Haupt-Dungeons ab --ebene; --arena-welle=N: N Wellen schon besiegt)]
##     [--serie=N] [--rastlager (Dungeon: mit --ebene=3, 6, 9 …: Rastlager nach dem Boss)]
##     [--bosswahl=N[,M] (Dungeon, Stadt: offene Wahl nach dem ersten Sieg auf Ebene N, danach M)]
##     [--tiefste=N (tiefster Einstieg, Ebenen-Index 0, 3, 6 …; z. B. fürs Einstiegsfenster der Stadt:
##       --szene=res://scenes/hub/stadt.tscn --tiefste=27 --tasten=E)]
##     [--wiedergeburten=9,1 (Taverne: die ersten Bank-Helden auf Level 1 mit so vielen Wiedergeburten)]
##     [--stufe=S] [--boss] [--feinde=a,b,c] [--riesen (Riesenwuchs-Größe ×1.3)] [--beute=F] [--sieg]
##     [--taschen-voll] [--warteliste=N] [--aufstieg] [--punkte]
##     [--klicks=Text1|Text2] [--tasten=S*5,D,E] [--hinweise] [--warte=s]
##     [--aufloesung=WxH (Optionsmenü-Fenstermodus, misst das Fensterrechteck)]
##     [--namenlaenge=N] [--warteliste-lang=N] [--inventar-lang] [--vieleskills]
##     [--coop-sieg [--coop-items=N]] [--truhe] [--tresor-auf] [--meldung=Text]
##     [--methoden=_a|_b] [--hover [--regelbruch] [--bossaffix=boss_id]] [--regel=id] [--vorlauf=s]
##     [--hover --hover-affixe=id,id [--hover-basis=id] [--hover-stufe=N] [--hover-wuerfe=1.3,1.0]
##       [--hover-raritaet=0..4] (genau dieses Item auf der Item-Karte)] [--werkstatt-boni]
##     [--auftraege-neu [--auftraege-neu-eigenheit=id] (Händler: Aufträge der neuen Arten)]
##     [--ereignis=haendler|gefangener|raststaette|truhe|risiko|brunnen|portal (Dungeon: Ereignis neben dem Helden,
##       --nur-figur: Brunnen und Portal ohne Rückfrage; bei der
##       Raststätte öffnet --rast=brauen|umpacken ihr Fenster auf diesem Reiter, Kräuter liegen bereit;
##       beim Händler zeigt --haendler=ausruestung|offen|verdeckt|frage den Reiter „Ausrüstung“, offen
##       und verdeckt nach dem Kauf dieses Teils, frage mit offener Rückfrage)]
##     [--im-lauf (Inventar wie aus dem Dungeon geöffnet: laufender Lauf, kein Vorrat)]
##     [--trank-wahl (Inventar: Reiter Tränke, zweiter Held verwundet und Ziel, erster Trank gewählt)]
##     [--inventare=voll|gemischt (Helden-Inventare: alle voll, z. B. für den fahrenden Händler,
##       oder 7, 3, 0 und 10 Tränke)]
##     [--item-menue (Kampf: Item-Menü des Helden, der dran ist)]
##     [--gold=N (Goldstand fürs Bild, Mini-Medaillen 7)]
##     [--schmiede-probe=N (Schmiede, Nachschmieden und Prägen: Teile in den Taschen und angelegt N Level
##       unter den Helden, jedes dritte schon einmal gehoben, dazu Essenzen aller großen Bosse)]
##     [--kristalle=0,1,2,0,0 (Schmiede: genau so viele Kristalle je Stufe im Vorrat)]
##     [--follow (Gegenprobe: alle Scroll-Listen folgen dem Fokus)]
##     [--zeit (Szenenaufbau, Sieg-Fenster-Aufbau und längstes Bild danach)]
##     [--fuehrung=N (Werkstatt, mit --hinweise: geführter Einstieg bis Schritt N, 2 = Slot gewählt,
##       3 = Waffenangriff eingesetzt und Reiter Element, 4 = Feuer eingesetzt)]
##     [--live [--bilder=Ordner] [--praefix=kampf_live] [--runden-zeit=s] (Kampfbühne im echten
##       Kampfablauf: 6 » Teilung 7 » Verstärkung 8 » Runden » Zerfall 6, je Bild gemessen)]
##     [--zahlen (Kampf: je eine Schadenszahl jeder Art über den Gegnern, Treffer, Heilung und
##       Gift-Tick auf den Party-Karten; mit --warte=0.15 fürs Bild; --zahlen-ab=N überspringt die
##       ersten N Arten, 6 = ab Wasser)] [--zielwahl (Kampf: Zielwahl
##       des Basisangriffs, Fokus auf dem ersten Gegner)]
## Layout-Pass 2026-11; der Test dazu: layout_selftest.gd.

const TEST_SLOT := 99
var _args: PackedStringArray


func _wert(name: String, standard := "") -> String:
	for a in _args:
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return standard


func _hat(name: String) -> bool:
	return ("--" + name) in _args


func _ready() -> void:
	_args = OS.get_cmdline_user_args()
	SaveManager.active_slot = TEST_SLOT
	if _hat("englisch"):
		GameState.language = "en"
	var fenster := _wert("fenster")
	if fenster != "":
		var t := fenster.split("x")
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(int(t[0]), int(t[1])))
	# --helligkeit=0..2: Dunkler/Normal/Heller (Dungeon, Stadt, Menü), nur im Speicher.
	if _wert("helligkeit") != "":
		Settings.helligkeit = clampi(int(_wert("helligkeit")), 0, Settings.HELLIGKEITEN.size() - 1)
	# --skala=F: ganze 2D-Oberfläche vergrößert (nur für diesen Lauf).
	if _wert("skala") != "":
		get_tree().root.content_scale_factor = float(_wert("skala"))
	# --filter=glatt|hart: Bildfilter der Oberfläche (Gegenprobe Schriftbild).
	if _wert("filter") != "":
		get_tree().root.canvas_item_default_texture_filter = \
			Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR if _wert("filter") == "glatt" \
			else Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	var aufl := _wert("aufloesung")
	if aufl != "":
		# Wie das Optionsmenü (nur im Speicher, nie gespeichert).
		var t2 := aufl.split("x")
		Settings.window_mode = Settings.WindowMode.WINDOWED
		Settings.resolution = Vector2i(int(t2[0]), int(t2[1]))
		Settings.apply_window()
		for i in 10:
			await get_tree().process_frame
		var fenster_rect := Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())
		var deko := Rect2i(DisplayServer.window_get_position_with_decorations(),
			DisplayServer.window_get_size_with_decorations())
		var nutzbar := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
		print("AUFLOESUNG %s: Fenster %s  mit Rahmen %s  Bildschirm nutzbar %s  ganz sichtbar: %s" % [aufl,
			fenster_rect, deko, nutzbar, Rect2(nutzbar).encloses(Rect2(deko))])
	if not _hat("hinweise"):
		for h in ["dungeon", "kampf", "menu", "werkstatt", "inventar", "schmiede", "haendler", "taverne", "portal"]:
			GameState.first_time(h)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	if _hat("stress"):
		_stress(rng)
	# --gold=N: glaubwürdiger Goldstand für Bilder zum Vorzeigen (Stress setzt 999999999).
	if _wert("gold") != "":
		GameState.gold = int(_wert("gold"))
		GameState.medals = 7
	# Taverne: Bank-Helden mit Wiedergeburten (Aufpreis im Trainingspreis).
	var wiedergeburten := _wert("wiedergeburten").split(",", false)
	for i in mini(wiedergeburten.size(), GameState.reserve.size()):
		for n in int(wiedergeburten[i]):
			GameState.reserve[i].level = Combatant.REBIRTH_LEVEL
			GameState.reserve[i].rebirth()
	if _wert("tiefste") != "":
		GameState.tiefste_ebene = maxi(0, int(_wert("tiefste")))
	if _hat("werkstatt-boni"):
		_werkstatt_boni(rng)
	if _hat("auftraege-neu"):
		_auftraege_neu()
	var stufe := int(_wert("stufe", "20"))
	var szenen_pfad := _wert("szene", "res://scenes/main.tscn")
	if "battle" in szenen_pfad or "dungeon" in szenen_pfad:
		# Lauf-Stand vor dem Bau der Szene: Ebene, Serie, Rastlager nach dem Boss.
		if _wert("ebenenart") != "":
			_ebenenart_einstellen()
		elif _wert("ebene") != "":
			haupt_lauf(maxi(0, int(_wert("ebene")) - 1))
		else:
			GameState.start_run()
			GameState.current_run["card"] = CardFactory.make_card(stufe, rng)
		GameState.current_run["serie"] = int(_wert("serie", "0"))
		if _hat("rastlager"):
			GameState.current_run["boss_defeated"] = true
			GameState.boss_besiegt(int(GameState.current_run["floor"]))
			GameState.boss_wahlen.clear()  # nur das Rastlager, die Wahl zeigt --bosswahl
		if _wert("regel") != "":
			GameState.current_run["card"].sonderregel = StringName(_wert("regel"))
			GameState.current_run["card"].sonder_element = Enums.Element.FIRE
	# Inventar wie aus dem Dungeon geöffnet (Taste I): laufender Lauf.
	if _hat("im-lauf") and GameState.current_run.is_empty():
		GameState.start_run()
		GameState.ui_return_scene = "res://scenes/dungeon/dungeon_scene.tscn"
	if _wert("inventare") == "voll":
		for held in GameState.party:
			while held.items_frei() > 0:
				held.item_einstecken(&"heiltrank")
	elif _wert("inventare") == "gemischt":
		for h in GameState.party.size():
			GameState.party[h].items.resize(mini(GameState.party[h].items.size(), [7, 3, 0, 10][h % 4]))
	if _hat("taschen-voll"):
		while GameState.inventory.size() < GameState.TASCHEN_LIMIT:
			GameState.inventory.append(LootGenerator.roll_item_with_rarity(stufe, Enums.Rarity.COMMON, rng))
	var warte_n := int(_wert("warteliste", "0"))
	for i in warte_n:
		GameState.beute_warteliste.append(LootGenerator.roll_item_with_rarity(stufe,
			[Enums.Rarity.LEGENDARY, Enums.Rarity.EPIC, Enums.Rarity.RARE][i % 3], rng))
	var lang_n := int(_wert("warteliste-lang", "0"))
	if lang_n > 0:
		GameState.beute_warteliste.append_array(lange_items(lang_n, stufe, rng))
	if _hat("inventar-lang"):
		GameState.inventory = lange_items(GameState.inventory.size(), stufe, rng)
	if _wert("schmiede-probe") != "":
		_schmiede_probe(int(_wert("schmiede-probe")))
	var kristalle := _wert("kristalle").split(",", false)
	for i in kristalle.size():
		GameState.materials[MaterialLibrary.werkstoff(&"kristall", i + 1)] = int(kristalle[i])
	for nummer in _wert("bosswahl").split(",", false):
		GameState.boss_wahlen.append(BossWahl.angebote(int(nummer) - 1, GameState.party, rng))
	if "battle" in szenen_pfad:
		_kampf_vorbereiten(rng)
	var szene: Node = load(szenen_pfad).instantiate()
	var t0 := Time.get_ticks_usec()
	add_child(szene)
	var aufbau := Time.get_ticks_usec() - t0
	var laengstes := await _laengstes_bild(30)
	if _hat("zeit"):
		print("ZEIT Szenenaufbau: %.1f ms  längstes Bild (30): %.1f ms" % [aufbau / 1000.0, laengstes / 1000.0])
	if _wert("vorlauf") != "":
		await get_tree().create_timer(float(_wert("vorlauf"))).timeout
	if _hat("live") and "battle" in szene:
		await _kampf_live(szene)
	if _hat("zahlen") and "battle" in szene:
		await _zahlen_zeigen(szene)
	if _hat("zielwahl") and "battle" in szene:
		UiTheme._tastatur = true
		szene._begin_target_selection(null)
		for i in 30:
			await get_tree().process_frame
	if _hat("sieg") and "battle" in szene:
		await _sieg(szene)
	if _hat("coop-sieg") and "_last_gains" in szene:
		var items: Array = []
		for item in lange_items(int(_wert("coop-items", "20")), 60, rng):
			items.append(item.to_dict())
		var mats := {}
		for id in MaterialLibrary.MATERIALS:
			mats[String(id)] = 3
		szene._last_gains = {"xp": 123456, "gold": 999999, "items": items, "items_wartend": 7,
			"materials": mats, "levels_gained": 5, "hero_level": 60}
		szene._on_battle_ended({"victory": true})
		for i in 10:
			await get_tree().process_frame
	if _hat("truhe") and "_chests" in szene and not szene._chests.is_empty():
		var truhe: Dictionary = szene._chests[0]
		truhe["rarity"] = Enums.Rarity.LEGENDARY
		truhe["gold"] = 12345
		szene._open_chest(truhe)
		for i in 5:
			await get_tree().process_frame
	if _hat("tresor-auf") and szene.has_method(&"_tresor_oeffnen"):
		szene._tresor_oeffnen()
		for i in 5:
			await get_tree().process_frame
	if _hat("item-menue") and szene.has_method(&"_show_item_menu") and szene.get(&"_active") != null:
		szene._show_item_menu()
		for i in 10:
			await get_tree().process_frame
	if _hat("trank-wahl") and "_trank_wahl" in szene:
		var ziel: Combatant = GameState.party[mini(1, GameState.party.size() - 1)]
		ziel.hp = maxi(1, ziel.max_hp / 3)
		ziel.mp = maxi(1, ziel.max_mp / 2)
		szene._selected = ziel
		szene._tab = &"traenke"
		if not GameState.party[0].items.is_empty():
			szene._trank_wahl = {"held": GameState.party[0], "platz": 0}
		szene._refresh()
		for i in 10:
			await get_tree().process_frame
	if _wert("ereignis") != "" and "_events" in szene:
		await _ereignis_zeigen(szene)
	if _wert("meldung") != "" and szene.has_method(&"_show_message"):
		szene._show_message(_wert("meldung"))
		for i in 5:
			await get_tree().process_frame
	if _hat("hover") and szene.has_method(&"_popup_zeigen"):
		var bestes: ItemInstance = null
		for item in GameState.inventory:
			if bestes == null or item.affixes.size() > bestes.affixes.size():
				bestes = item
		if _hat("regelbruch"):
			LootGenerator.regelbruch_hinzufuegen(bestes, rng)
		if _wert("bossaffix") != "":
			BossBeute.boss_affix_hinzufuegen(bestes, StringName(_wert("bossaffix")), rng)
		if _wert("hover-affixe") != "":
			bestes = _hover_item(rng)
		get_viewport().warp_mouse(Vector2(1200, 650))
		szene._popup_zeigen(bestes)
		for i in 5:
			await get_tree().process_frame
	for m in _wert("methoden").split("|", false):
		print("METHODE ", m, ": ", szene.has_method(StringName(m)))
		if szene.has_method(StringName(m)):
			szene.call(StringName(m))
			for i in 10:
				await get_tree().process_frame
	if _wert("fuehrung") != "" and "_fuehrung_slot" in szene and szene._fuehrung_slot >= 0:
		var schritt := int(_wert("fuehrung"))
		if schritt >= 2:
			szene._slot_zeigen(szene._fuehrung_slot)
		if schritt >= 3:
			szene.klotz_hinzufuegen(BlockLibrary.get_block(&"src_weapon"))
			szene._kategorie_waehlen(2)
		if schritt >= 4:
			szene.klotz_hinzufuegen(BlockLibrary.get_block(&"elem_fire"))
		for i in 10:
			await get_tree().process_frame
	for klick in _wert("klicks").split("|", false):
		await _klick(szene, klick)
	if _hat("follow"):
		# Gegenprobe: alle Scroll-Listen folgen dem Fokus.
		for sc in get_tree().root.find_children("*", "ScrollContainer", true, false):
			(sc as ScrollContainer).follow_focus = true
	var tasten := _wert("tasten")
	if tasten != "":
		await _tasten(tasten)
	var warte := float(_wert("warte", "0.5"))
	await get_tree().create_timer(warte).timeout
	_pruefen(self)
	await RenderingServer.frame_post_draw
	var pfad := _wert("shot")
	if pfad != "":
		get_viewport().get_texture().get_image().save_png(pfad)
	print("FENSTER ", DisplayServer.window_get_size(), " Viewport ", get_viewport().get_visible_rect().size)
	get_tree().quit()


func _stress(rng: RandomNumberGenerator) -> void:
	GameState.party.clear()
	GameState.reserve.clear()
	var namen := ["Wilhelmina-Kunigunde Abc", "Maximilian von Eschenba", "Bartholomäus Grünwaldt",
		"Konstantinopel-Reisende", "Friederike Sonnenschein", "Hildegard von Bingenhaus",
		"Theodora Wellenbrecherin", "Leopoldine Morgenstern", "Gottfried Eisenschmied", "Adalbert Wolkenstürmer"]
	if not _hat("langnamen"):
		namen = ["Aldric", "Mira", "Talin", "Runa", "Edda", "Björn", "Liora", "Kaspar", "Selma", "Dorn"]
	var laenge := int(_wert("namenlaenge", "0"))
	if laenge > 0:
		namen.clear()
		for i in 10:
			namen.append(("Friedericke Sonnenwald Xyz".left(laenge - 1)) + str(i))
	var kits := HeroLibrary.STARTER_LOADOUTS.keys()
	var heldstufe := int(_wert("heldstufe", "60"))
	for i in namen.size():
		GameState.recruit(namen[i], kits[i % kits.size()])
	for held: Combatant in GameState.party + GameState.reserve:
		while held.level < heldstufe:
			held.gain_xp(held.xp_to_next())
		for j in 14:
			held.equip(LootGenerator.roll_item_with_rarity(clampi(heldstufe, 1, 60), Enums.Rarity.LEGENDARY, rng))
		held.recompute_derived()
		held.hp = held.max_hp
		held.mp = held.max_mp
	GameState.gold = 999999999
	GameState.medals = 9999
	var tier := clampi(heldstufe, 1, 60)
	while GameState.inventory.size() < GameState.TASCHEN_LIMIT - 10:
		GameState.inventory.append(LootGenerator.roll_item_with_rarity(tier,
			[Enums.Rarity.COMMON, Enums.Rarity.MAGIC, Enums.Rarity.RARE, Enums.Rarity.EPIC,
			Enums.Rarity.LEGENDARY][rng.randi_range(0, 4)], rng))
	var sorten := ConsumableLibrary.all_defs()
	for def in sorten:
		GameState.add_consumable(def.id, 999)
	# Volle Inventare, je Held andere Sorten.
	for h in GameState.party.size():
		var held: Combatant = GameState.party[h]
		held.items.clear()
		for i in Combatant.ITEM_PLAETZE:
			held.item_einstecken(sorten[(h * 3 + i) % sorten.size()].id)
	for id in MaterialLibrary.MATERIALS:
		GameState.add_material(id, 9999)


func _schmiede_probe(abstand: int) -> void:
	var ziel := GameState.average_party_level()
	var teile := Smith.eigene_teile(GameState)
	for i in teile.size():
		teile[i].item_level = maxi(1, ziel - abstand)
		if i % 3 == 0 and ziel > 2 * abstand:
			teile[i].hebungen = ceili(abstand / float(Smith.HEBEN_SPRUNG))
			teile[i].herkunft_level = ziel - 2 * abstand
	for i in GrosseBosse.REIHE.size():
		var id := GrosseBosse.REIHE[i]
		GameState.grosse_bosse[id] = {"zeit": 1700000000, "level": ziel}
		GameState.echo[DungeonGenerator.boss_nummer(int(GrosseBosse.BOSSE[id]["ebene"]))] = [1, 2, 3, 5][i % 4]


## Lauf im Haupt-Dungeon, der auf dieser Ebene (Index) steht; alle Einstiege
## bis dorthin gelten als frei.
static func haupt_lauf(ebene: int, run_seed := 1) -> void:
	var einstieg := ebene - ebene % DungeonGenerator.BOSS_ALLE
	GameState.tiefste_ebene = maxi(GameState.tiefste_ebene, einstieg)
	GameState.start_run(einstieg, run_seed)
	if ebene != einstieg:
		GameState.ebene_wechseln(ebene)


## --hover-affixe=id1,id2 [--hover-basis=id] [--hover-stufe=N] [--hover-wuerfe=1.3,1.0]
## [--hover-raritaet=0..4]: genau dieses Item für die Item-Karte (Affix-Anzeige).
func _hover_item(rng: RandomNumberGenerator) -> ItemInstance:
	var item := ItemLibrary.make_item(StringName(_wert("hover-basis", "ruestung_schwer")),
		int(_wert("hover-stufe", "60")))
	item.rarity = int(_wert("hover-raritaet", "4")) as Enums.Rarity
	var wuerfe := _wert("hover-wuerfe").split(",", false)
	var ids := _wert("hover-affixe").split(",", false)
	for i in ids.size():
		var affix := ItemLibrary.get_affix(StringName(ids[i]))
		if affix == null:
			continue
		item.affixes.append(affix)
		var wurf := snappedf(rng.randf_range(LootGenerator.AFFIX_ROLL_MIN, LootGenerator.AFFIX_ROLL_MAX), 0.01)
		if i < wuerfe.size():
			wurf = float(wuerfe[i])
		item.affix_rolls.append(wurf if affix.rollt() else 1.0)
	return item


## --werkstatt-boni: der erste Held trägt Ring und Amulett mit Skill-Affixen,
## die auf seine Skills passen (Werkstatt-Anzeige der Item-Boni).
func _werkstatt_boni(rng: RandomNumberGenerator) -> void:
	var held: Combatant = GameState.party[0]
	var slots := [&"ring", &"amulett", &"handschuhe_leicht"]
	for affix in ItemLibrary.skill_affixes_for_tier(9999):
		if slots.is_empty():
			break
		for skill in held.skills:
			if skill.passt_bezug(affix.klotz_bezug):
				var item := ItemLibrary.make_item(slots.pop_front(), held.level)
				item.rarity = Enums.Rarity.RARE
				item.affixes.append(affix)
				item.affix_rolls.append(snappedf(rng.randf_range(1.0, 1.6), 0.01) if affix.rollt() else 1.0)
				held.equip(item)
				break
	held.recompute_derived()


## Dungeon: ein Ereignis (--ereignis) direkt neben den Helden stellen; beim
## Händler, Brunnen und Portal das Fenster öffnen, bei der Raststätte mit
## --rast ebenso, sonst den Hinweis zeigen.
func _ereignis_zeigen(szene: Node) -> void:
	var typ: int = {"haendler": DungeonGenerator.EventType.HAENDLER,
		"raststaette": DungeonGenerator.EventType.RASTSTAETTE,
		"truhe": DungeonGenerator.EventType.WAECHTER_TRUHE,
		"risiko": DungeonGenerator.EventType.RISK_CHEST,
		"portal": DungeonGenerator.EventType.PORTAL,
		"brunnen": DungeonGenerator.EventType.BRUNNEN}.get(_wert("ereignis"), DungeonGenerator.EventType.GEFANGENER)
	var event := {"id": 990, "type": typ, "pos": szene.player_pos + Vector2(40, -8)}
	szene._events.append(event)
	for i in 10:
		await get_tree().process_frame
	if typ == DungeonGenerator.EventType.HAENDLER:
		szene._haendler_oeffnen(event)
		if _wert("haendler") != "":
			var fenster: CanvasLayer = szene._haendler_fenster
			HaendlerFenster.reiter_waehlen(fenster, HaendlerFenster.REITER_AUSRUESTUNG)
			var waren: Array = fenster.get_meta(&"waren")
			if _wert("haendler") in ["offen", "verdeckt"]:
				HaendlerFenster._kaufen(fenster, waren[0 if _wert("haendler") == "offen" else 1])
			elif _wert("haendler") == "frage":
				await get_tree().create_timer(HaendlerFenster.DOPPELKLICK_MS / 1000.0 + 0.05).timeout
				for knoten in fenster.find_children("*", "Button", true, false):
					if String(knoten.get_meta(HaendlerFenster.KNOPF, "")) == "kauf:%d" % DungeonEreignisse.KAUF_OFFEN:
						(knoten as Button).pressed.emit()
	elif typ == DungeonGenerator.EventType.BRUNNEN and not _hat("nur-figur"):
		GameState.gold = maxi(GameState.gold, 99999)
		szene._brunnen_fragen(event)
	elif typ == DungeonGenerator.EventType.PORTAL and not _hat("nur-figur"):
		szene._portal_fragen(event)
	elif typ == DungeonGenerator.EventType.RASTSTAETTE and _wert("rast") != "":
		for id in MaterialLibrary.ids_der_art(&"kraut"):
			GameState.add_material(id, 9)
		szene._raststaette_oeffnen()
		RaststaetteFenster.funktion_waehlen(szene._raststaette_fenster, StringName(_wert("rast")))
		if _wert("rast") == "umpacken" and not GameState.party.is_empty() and not GameState.party[0].items.is_empty():
			szene._raststaette_fenster.set_meta(&"wahl", {"held": GameState.party[0], "id": GameState.party[0].items[0]})
			RaststaetteFenster._fuellen(szene._raststaette_fenster, "")
	else:
		szene._show_message(szene.ereignis_text(event))
	for i in 10:
		await get_tree().process_frame


## --ebenenart: die erste Ebene des Haupt-Dungeons ab --ebene (Standard: Ebene 4),
## die so eine besondere Ebene ist; --arena-welle=N markiert N Wellen als besiegt.
func _ebenenart_einstellen() -> void:
	var art: int = {"schatz": DungeonGenerator.EbenenArt.SCHATZ, "arena": DungeonGenerator.EbenenArt.ARENA,
		"labyrinth": DungeonGenerator.EbenenArt.LABYRINTH, "dunkel": DungeonGenerator.EbenenArt.DUNKEL}.get(
		_wert("ebenenart"), DungeonGenerator.EbenenArt.NORMAL)
	var ebene := maxi(DungeonGenerator.EBENEN_ART_AB, int(_wert("ebene", "1")) - 1)
	for versuch in 5000:
		if DungeonGenerator.ebenen_art(HauptDungeon.karte_fuer(ebene), ebene) == art:
			break
		ebene += 1
	print("EBENENART %s: Ebene %d" % [_wert("ebenenart"), ebene + 1])
	haupt_lauf(ebene)
	var karte: DungeonCard = GameState.current_run["card"]
	var map := DungeonGenerator.generate(karte, ebene)
	for welle in clampi(int(_wert("arena-welle", "0")), 0, map.arena_wellen.size()):
		for gegner: Dictionary in map.arena_wellen[welle]:
			GameState.current_run["defeated"].append(ebene * 1000 + int(gegner["id"]))


## Händler: drei Aufträge der neuen Arten (Grundtyp, Elite-Merkmal, Boss),
## der erste erfüllt.
func _auftraege_neu() -> void:
	GameState.merchant_orders = [
		{"type": "hunt_type", "archetype": &"schattenkrieger", "count": 6, "progress": 6,
			"reward": {"kind": "gold", "gold": 98765}},
		{"type": "elite", "modifier": &"bannertraeger", "count": 3, "progress": 1,
			"reward": {"kind": "materials", "materials": {&"sternenmetall": 3, &"aetherkristall": 3}}},
		{"type": "boss", "archetype": &"todesmeister", "biome": int(Enums.Biome.CRYPT), "min_tier": 58,
			"count": 1, "progress": 0, "reward": {"kind": "gold", "gold": 12345}},
	] as Array[Dictionary]
	if _wert("auftraege-neu-eigenheit") != "":
		GameState.merchant_orders[1] = {"type": "eigenheit", "eigenheit": StringName(_wert("auftraege-neu-eigenheit")),
			"count": 3, "progress": 2, "reward": {"kind": "gold", "gold": 4321}}


## Die n Gegenstände mit den längsten Namen aus vielen Würfen (legendär).
static func lange_items(n: int, stufe: int, rng: RandomNumberGenerator) -> Array[ItemInstance]:
	var alle: Array[ItemInstance] = []
	for i in maxi(3000, n * 4):
		alle.append(LootGenerator.roll_item_with_rarity(stufe, Enums.Rarity.LEGENDARY, rng))
	alle.sort_custom(func(a: ItemInstance, b: ItemInstance) -> bool:
		return a.get_display_name().length() > b.get_display_name().length())
	return alle.slice(0, n)


func _kampf_vorbereiten(rng: RandomNumberGenerator) -> void:
	var boss := _hat("boss")
	var feinde := EnemyFactory.make_encounter(GameState.current_run["card"], rng, boss)
	var liste_text := _wert("feinde")
	if liste_text != "":
		var liste: Array[Combatant] = []
		for id in liste_text.split(","):
			var g := EnemyFactory.build(EnemyLibrary.get_archetype(StringName(id)), 3, rng)
			g.is_boss = boss and liste.is_empty()
			liste.append(g)
		feinde = liste
	if _hat("riesen"):
		for f: Combatant in feinde:
			f.sprite_scale *= 1.3
	var beute := float(_wert("beute", "1"))
	for f: Combatant in feinde:
		f.loot_mult *= beute
	if _hat("aufstieg"):
		for held: Combatant in GameState.party:
			held.xp = held.xp_to_next() - 1
	if _hat("vieleskills"):
		for held: Combatant in GameState.party:
			var vorlage: Skill = held.skills[0]
			while held.skills.size() < held.skill_slots():
				var neu := Skill.new()
				neu.display_name = "Langer Skillname Nummer %d" % held.skills.size()
				neu.blocks = vorlage.blocks.duplicate()
				held.skills.append(neu)
			print("SKILLS ", held.display_name, ": ", held.skills.size(), " / Slots ", held.skill_slots())
	if _hat("punkte"):
		for held: Combatant in GameState.party:
			held.stat_points = 999
	GameState.pending_battle = {"enemy_id": -1, "is_boss": boss, "enemies": feinde, "ueberraschung": 0}


## --zahlen: spielt Treffer jeder Art als Bühnen-Ereignisse ab (ohne zu
## rechnen) — Waffe, Feuer kritisch, Eis, Blitz, Gift, Dunkel, Wasser, Erde, Magie auf die
## Gegner der Reihe nach, ein Hieb auf die erste Party-Karte; dazu Heilung und
## Gift-Tick, wie sie die Szene selbst setzt.
func _zahlen_zeigen(szene: Node) -> void:
	var battle = szene.battle
	var held: Combatant = battle.players[0]
	var arten: Array = [
		{"art": &"waffe", "fern": false, "wert": 48},
		{"art": &"element", "element": Enums.Element.FIRE, "faktor": 1.0, "krit": true, "wert": 136},
		{"art": &"element", "element": Enums.Element.ICE, "faktor": 1.0, "wert": 57},
		{"art": &"element", "element": Enums.Element.LIGHTNING, "faktor": 1.0, "wert": 61},
		{"art": &"element", "element": Enums.Element.POISON, "faktor": 1.0, "wert": 39},
		{"art": &"element", "element": Enums.Element.DARK, "faktor": 1.0, "wert": 44},
		{"art": &"element", "element": Enums.Element.WATER, "faktor": 1.0, "wert": 46},
		{"art": &"element", "element": Enums.Element.EARTH, "faktor": 1.0, "wert": 63},
		{"art": &"magie", "wert": 52},
	]
	# --zahlen-ab=N: die ersten N Arten überspringen (z. B. 6 = ab Wasser).
	arten = arten.slice(clampi(int(_wert("zahlen-ab", "0")), 0, arten.size() - 1))
	var ereignisse: Array = []
	for i in mini(arten.size(), battle.enemies.size()):
		var treffer: Dictionary = (arten[i] as Dictionary).duplicate()
		var ziel: Combatant = battle.enemies[i]
		var wert := int(treffer["wert"])
		var krit := bool(treffer.get("krit", false))
		treffer.erase("wert")
		treffer.erase("krit")
		treffer.merge({"von": held, "an": ziel})
		ereignisse.append(treffer)
		if krit:
			ereignisse.append({"art": &"krit", "von": held, "an": ziel})
		ereignisse.append({"art": &"zahl", "von": held, "an": ziel, "wert": wert})
	ereignisse.append({"art": &"waffe", "von": battle.enemies[0], "an": held, "fern": false})
	ereignisse.append({"art": &"zahl", "von": battle.enemies[0], "an": held, "wert": 23})
	await szene._buehne.effekte.abspielen(ereignisse, szene._ort_fuer)
	if battle.players.size() >= 3:
		szene._spawn_floating_number(battle.players[1], 64)
		szene._tick_merkmale[battle.players[2]] = {"element": Enums.Element.POISON}
		szene._spawn_floating_number(battle.players[2], -12)


## Echter Sieg über die Battle-Signale (Beute, XP, Level-Up wie im Spiel).
func _sieg(szene: Node) -> void:
	var battle = szene.battle
	for f: Combatant in battle.enemies:
		f.hp = 0
	battle.is_over = true
	var t0 := Time.get_ticks_usec()
	battle.battle_ended.emit(true)
	var aufbau := Time.get_ticks_usec() - t0
	var laengstes := await _laengstes_bild(20)
	if _hat("zeit"):
		print("ZEIT Sieg-Fenster: %.1f ms  längstes Bild (20): %.1f ms" % [aufbau / 1000.0, laengstes / 1000.0])


## Längstes Einzelbild der nächsten n Bilder (µs).
func _laengstes_bild(n: int) -> int:
	var laengstes := 0
	var letzte := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		var jetzt := Time.get_ticks_usec()
		laengstes = maxi(laengstes, jetzt - letzte)
		letzte = jetzt
	return laengstes


func _klick(szene: Node, text: String) -> void:
	var treffer: Button = null
	for b in get_tree().root.find_children("*", "BaseButton", true, false):
		var k := b as Button
		if k != null and k.is_visible_in_tree() and k.text.contains(text):
			treffer = k
			break
	print("KLICK '%s': %s" % [text, treffer.get_path() if treffer else "nicht gefunden"])
	if treffer != null:
		treffer.pressed.emit()
	for i in 15:
		await get_tree().process_frame


func _tasten(folge: String) -> void:
	var codes := {"W": KEY_W, "A": KEY_A, "S": KEY_S, "D": KEY_D, "E": KEY_E, "Q": KEY_Q, "ESC": KEY_ESCAPE,
		"TAB": KEY_TAB}
	var schritte: Array[String] = []
	for teil in folge.split(",", false):
		if "*" in teil:
			var p := teil.split("*")
			for i in int(p[1]):
				schritte.append(p[0])
		else:
			schritte.append(teil)
	var n := 0
	for s in schritte:
		n += 1
		for gedrueckt in [true, false]:
			var ev := InputEventKey.new()
			ev.physical_keycode = codes[s]
			ev.keycode = codes[s]
			ev.pressed = gedrueckt
			Input.parse_input_event(ev)
			await get_tree().process_frame
		for i in 3:
			await get_tree().process_frame
		var f := get_viewport().gui_get_focus_owner()
		if f == null:
			print("TASTE %d %s » kein Fokus" % [n, s])
			continue
		var r := f.get_global_rect()
		var sicht := _sichtbar(f)
		var anteil := (sicht.get_area() / r.get_area()) if r.get_area() > 0 else 0.0
		var text := ""
		if f is Button:
			text = (f as Button).text.replace("\n", " ").left(50)
		elif f is LineEdit:
			text = "%s%s" % [(f as LineEdit).text.left(40), " [tippt]" if (f as LineEdit).is_editing() else ""]
		var scrolls := ""
		for sc in get_tree().root.find_children("*", "ScrollContainer", true, false):
			if (sc as Control).is_visible_in_tree() and (sc as ScrollContainer).get_v_scroll_bar().max_value \
					> (sc as Control).size.y + 1:
				scrolls += " scroll=%d/%d" % [(sc as ScrollContainer).scroll_vertical,
					int((sc as ScrollContainer).get_v_scroll_bar().max_value - (sc as Control).size.y)]
		print("TASTE %d %s » %s '%s' %s sichtbar=%d%%%s%s" % [n, s, f.get_class(), text, r, int(anteil * 100),
			scrolls, "  <<< UNSICHTBAR" if anteil < 0.9 else ""])


## Lage im Bild, auch unter einer verschobenen oder verkleinerten CanvasLayer.
func _rechteck(c: Control) -> Rect2:
	return c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)


## Sichtbarer Teil: Schnitt mit allen beschneidenden Vorfahren und dem Bild.
func _sichtbar(c: Control) -> Rect2:
	var r := _rechteck(c)
	var p := c.get_parent()
	while p != null:
		if p is Control and ((p as Control).clip_contents or p is ScrollContainer):
			r = r.intersection(_rechteck(p as Control))
		p = p.get_parent()
	return r.intersection(get_viewport().get_visible_rect())


func _pfad(c: Node) -> String:
	var teile: Array[String] = []
	var n := c
	while n != null and n != self:
		teile.push_front(n.get_class().left(4) + (":" + n.name if not String(n.name).begins_with("@") else ""))
		n = n.get_parent()
	return "/".join(teile)


func _beschreibung(c: Control) -> String:
	var t := ""
	if c is Label:
		t = (c as Label).text
	elif c is Button:
		t = (c as Button).text
	elif c is RichTextLabel:
		t = (c as RichTextLabel).get_parsed_text()
	return "%s '%s' %s" % [c.get_class(), t.replace("\n", "⏎").left(60), c.get_global_rect()]


func _pruefen(wurzel: Node) -> void:
	var bild := get_viewport().get_visible_rect().grow(1.0)
	var gemeldet := 0
	for k in wurzel.find_children("*", "Control", true, false):
		var c := k as Control
		if not c.is_visible_in_tree() or c.size.x < 2 or c.size.y < 2:
			continue
		if c.modulate.a < 0.05 or c.self_modulate.a < 0.05:
			continue
		var r := _rechteck(c)
		var interessant := c is Label or c is BaseButton or c is RichTextLabel or c is LineEdit \
			or c is Range or c is TextureRect or c is PanelContainer
		if not interessant:
			continue
		# Vollbild-Hintergründe überspringen.
		if r.size.x >= bild.size.x - 4 and r.size.y >= bild.size.y - 4:
			continue
		var sicht := _sichtbar(c)
		var anteil := sicht.get_area() / maxf(1.0, r.get_area())
		if not bild.encloses(r):
			# Liegt ein Scroll-Vorfahr dazwischen, der selbst im Bild ist? Dann
			# ist das Element nur weggescrollt (kein Fehler).
			if _scrollbar_erreichbar(c, bild):
				continue
			print("AUSSERHALB (%d%% sichtbar) %s  [%s]" % [int(anteil * 100), _beschreibung(c), _pfad(c)])
			gemeldet += 1
			continue
		# Von einem nicht scrollenden Vorfahr beschnitten?
		if anteil < 0.98 and _scroll_vorfahr(c) == null:
			print("BESCHNITTEN (%d%% sichtbar) %s  [%s]" % [int(anteil * 100), _beschreibung(c), _pfad(c)])
			gemeldet += 1
		# Von einer Scroll-Fläche beschnitten, die gar nicht dorthin scrollen
		# kann (ihr Inhalt meldet seine Größe nicht): unerreichbar.
		var was: Control = c
		var kind: Node = c
		var oben := c.get_parent()
		while oben != null:
			if oben is ScrollContainer:
				if not _rechteck(kind as Control).grow(3.0).encloses(_rechteck(was)):
					print("UNERREICHBAR %s  [%s]" % [_beschreibung(c), _pfad(c)])
					gemeldet += 1
					break
				was = oben
			kind = oben
			oben = oben.get_parent()
		# Ragt aus dem Eltern-Container?
		var eltern := c.get_parent() as Container
		if eltern != null and eltern.is_visible_in_tree() and not (eltern is ScrollContainer):
			var er := _rechteck(eltern).grow(2.0)
			if not er.encloses(r):
				print("RAGT HERAUS %s aus %s %s  [%s]" % [_beschreibung(c), eltern.get_class(), eltern.get_global_rect(), _pfad(c)])
				gemeldet += 1
		# Gekürzter einzeiliger Text?
		if c is Label and (c as Label).autowrap_mode == TextServer.AUTOWRAP_OFF:
			var l := c as Label
			if l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
				var breite := 0.0
				for zeile in l.text.split("\n"):
					breite = maxf(breite, l.get_theme_font("font").get_string_size(zeile,
						HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x)
				if breite > l.size.x + 2:
					print("GEKUERZT %s (Text %d px > %d px)  [%s]" % [_beschreibung(c), int(breite), int(l.size.x), _pfad(c)])
					gemeldet += 1
		if c is Button and ((c as Button).clip_text or (c as Button).text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
			var b := c as Button
			var bb := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				b.get_theme_font_size("font_size")).x
			if bb > b.size.x - 8:
				print("GEKUERZT %s (Text %d px > %d px)  [%s]" % [_beschreibung(c), int(bb), int(b.size.x), _pfad(c)])
				gemeldet += 1
	print("PRUEFUNG fertig: %d Meldungen" % gemeldet)


## Liegt irgendeine Scroll-Fläche darüber ganz im Bild? Dann ist das Element
## nur weggescrollt.
func _scrollbar_erreichbar(c: Control, bild: Rect2) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer and bild.encloses(_rechteck(p as Control)):
			return true
		p = p.get_parent()
	return false


func _scroll_vorfahr(c: Control) -> ScrollContainer:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null


# --- Live-Prüfung Kampfbühne (--live) ------------------------------------------

## Echter Kampfablauf mit wechselnder Gegnerzahl (Slot 99, nur im Speicher):
## 6 Gegner » Teilung (_eigenheit_spawn) » 7 » Verstärkung/Boss-Ruf » 8, dann
## laufen echte Runden (Helden greifen die Randfiguren an, Gegner-KI greift
## an), am Ende Zerfall/Verschmelzen (combatant_removed) zurück auf 6. Jedes
## Bild gemessen: Körper-Umriss außerhalb des Bildes, Figur neben ihrem
## Platzhalter, Größensprünge in Ruhe (ohne Ausfallschritt, Wackeln,
## Treffer-Squash, Rückstoß, Hit-Stop, Tod) — getrennt nach „Umbau“ (1 s nach einem
## Gegnerwechsel) und sonst. Bilder: --bilder=<Ordner> (<praefix>_*.png).
var _live := {}


func _kampf_live(szene: Node) -> void:
	var battle = szene.battle
	var buehne = szene._buehne
	var ordner := _wert("bilder", "")
	var praefix := _wert("praefix", "kampf_live")
	_live = {"raus_ruhig": 0.0, "raus_angriff": 0.0, "raus_wo": "", "versatz": 0.0, "versatz_wo": "",
		"sprung": 0.0, "sprung_wo": "", "sprung_umbau": 0.0, "umbau_bis": 0, "bilder": 0, "vorher": {}}
	var boss: Combatant = null
	for f: Combatant in battle.enemies:
		if f.is_boss:
			boss = f
	if boss != null:
		await get_tree().create_timer(4.0).timeout  # Boss-Auftritt (Letterbox) abwarten
	await _live_laufen(szene, 1.0)
	print("LIVE Start: Gegner ", battle.enemies.size(), " ", _live_reihe(buehne))
	await _live_bild(ordner, praefix + "_6.png")
	# 6 » 7: Teilung (wie Eigenheit „Teilung“: halbe Beute, teilt sich nicht weiter).
	_live_umbau()
	var letzter: Combatant = battle.enemies[battle.enemies.size() - 1]
	var neu: Combatant = battle._eigenheit_spawn(letzter, letzter.archetype_id)
	print("LIVE Teilung: ", neu != null, " Gegner ", battle.enemies.size())
	await _live_laufen(szene, 0.12)
	await _live_bild(ordner, praefix + "_7_uebergang.png")
	await _live_laufen(szene, 1.0)
	await _live_bild(ordner, praefix + "_7.png")
	print("LIVE nach 7: ", _live_reihe(buehne))
	# 7 » 8: Boss ruft einen Begleiter bzw. ein Gegner ruft Verstärkung.
	_live_umbau()
	if boss != null:
		if boss.boss_add_id == &"":
			boss.boss_add_id = &"golem"
		battle._spawn_boss_add(boss)
	else:
		var rufer: Combatant = battle.enemies[0]
		rufer.reinforcement_called = false
		var gerufen: bool = battle._try_call_reinforcements(rufer)
		if not gerufen:
			battle._eigenheit_spawn(rufer, rufer.archetype_id)
		print("LIVE Verstärkung gewürfelt: ", gerufen, " (sonst Teilung)")
	print("LIVE Gegner ", battle.enemies.size())
	await _live_laufen(szene, 1.0)
	await _live_bild(ordner, praefix + "_8.png")
	print("LIVE nach 8: ", _live_reihe(buehne))
	# Echte Runden: Helden schlagen auf die Randfiguren, die Gegner-KI greift
	# an. Bilder vom Ausfallschritt am Rand, einem Treffer, einem Tod.
	var gezeigt := {}
	var ende := Time.get_ticks_msec() + int(float(_wert("runden-zeit", "40")) * 1000.0)
	while Time.get_ticks_msec() < ende and not battle.is_over and is_instance_valid(szene):
		if not szene._resolving and not szene._pending_local.is_empty() and szene._active != null:
			var lebende: Array = battle.enemies.filter(func(f: Combatant) -> bool: return f.is_alive())
			if lebende.size() > 2:
				szene._plan_action(null, lebende[lebende.size() - 1] if randi() % 2 == 0 else lebende[1])
			else:
				szene._set_plan(szene._active, {"kind": "defend"})
		await get_tree().process_frame
		_live_messen(szene)
		var lage := _live_lage(szene)
		for art in ["angriff_rand", "treffer", "tod"]:
			if not gezeigt.has(art) and bool(lage[art]):
				gezeigt[art] = true
				await _live_bild(ordner, praefix + "_" + art + ".png")
		var lebend_n: int = battle.enemies.filter(func(f: Combatant) -> bool: return f.is_alive()).size()
		if gezeigt.size() >= 3 and lebend_n <= 6:
			break
	print("LIVE Runden: ", battle.round_number, " lebend ", battle.enemies.filter(
		func(f: Combatant) -> bool: return f.is_alive()).size(), " gezeigt ", gezeigt.keys())
	# Zerfall/Verschmelzen: zwei Gegner verlassen die Reihe (wie beim Stapeln).
	if not battle.is_over:
		_live_umbau()
		for i in 2:
			if battle.enemies.size() > 6:
				var weg: Combatant = battle.enemies[battle.enemies.size() - 1]
				battle.enemies.erase(weg)
				battle.combatant_removed.emit(weg)
		await _live_laufen(szene, 0.12)
		await _live_bild(ordner, praefix + "_zurueck_uebergang.png")
		await _live_laufen(szene, 1.0)
		await _live_bild(ordner, praefix + "_zurueck.png")
		print("LIVE zurück: Gegner ", battle.enemies.size(), " ", _live_reihe(buehne))
	print(("LIVE ERGEBNIS: außerhalb in Ruhe max %.1f px, in Bewegung max %.1f px (%s) | Figur neben Platz "
		+ "max %.1f px (%s) | Größensprung in Ruhe max %.1f %% (%s), beim Umbau max %.1f %% | Bilder %d") % [
		_live["raus_ruhig"], _live["raus_angriff"], _live["raus_wo"], _live["versatz"], _live["versatz_wo"],
		float(_live["sprung"]) * 100.0, _live["sprung_wo"], float(_live["sprung_umbau"]) * 100.0, _live["bilder"]])


func _live_umbau() -> void:
	_live["umbau_bis"] = Time.get_ticks_msec() + 1000


func _live_reihe(buehne: Node) -> String:
	var m: Dictionary = buehne.reihe_messung()
	var fk: Array = []
	for f in buehne._eintraege:
		fk.append(snappedf(float(buehne._eintraege[f]["breite_faktor"]), 0.01))
	return "eng=%s Ränder %.0f/%.0f Faktoren %s" % [m["eng"], m["links"], m["rechts"], fk]


func _live_laufen(szene: Node, sekunden: float) -> void:
	var ende := Time.get_ticks_msec() + int(sekunden * 1000.0)
	while Time.get_ticks_msec() < ende:
		await get_tree().process_frame
		_live_messen(szene)


func _live_bild(ordner: String, datei: String) -> void:
	await RenderingServer.frame_post_draw
	if ordner != "":
		get_viewport().get_texture().get_image().save_png(ordner.path_join(datei))
		_live["bilder"] = int(_live["bilder"]) + 1


## Was gerade passiert: Randfigur im Ausfallschritt, schwebende Schadenszahl,
## Figur im Verpuffen.
func _live_lage(szene: Node) -> Dictionary:
	var buehne = szene._buehne
	var lage := {"angriff_rand": false, "treffer": false, "tod": false}
	var reihe: Array = szene.battle.enemies.filter(func(f: Combatant) -> bool: return buehne.hat(f))
	for i in reihe.size():
		var e: Dictionary = buehne._eintraege[reihe[i]]
		var ph: Control = e["ph"]
		if ph.scale.x > 1.18 and (i == 0 or i == reihe.size() - 1):
			lage["angriff_rand"] = true
		if float(e["tot"]) > 0.25 and float(e["tot"]) < 0.7:
			lage["tod"] = true
	for k in szene.get_children():
		if k is Label and (k as Label).z_index == 44 and (k as Label).modulate.a > 0.9:
			lage["treffer"] = true
	return lage


func _live_messen(szene: Node) -> void:
	if not is_instance_valid(szene):
		return
	var buehne = szene._buehne
	var kamera: Camera3D = buehne._kamera
	var bild_b := get_viewport().get_visible_rect().size.x
	var umbau := Time.get_ticks_msec() < int(_live["umbau_bis"])
	var vorher: Dictionary = _live["vorher"]
	var jetzt := {}
	for f: Combatant in szene.battle.enemies:
		if not buehne.hat(f):
			continue
		var e: Dictionary = buehne._eintraege[f]
		var ph: Control = e["ph"]
		var fig: Node3D = e["fig"]
		if not fig.visible or not f.is_alive() or float(e["tot"]) > 0.0:
			continue
		var r: Rect2 = buehne.bild_umriss(f)
		var raus := maxf(0.0, maxf(-r.position.x, r.end.x - bild_b))
		var ruhig: bool = absf(ph.scale.x - 1.0) < 0.01 and absf(ph.rotation) < 0.01 \
			and float(e["quetsch"]) >= buehne.QUETSCH_DAUER and float(e["stopp"]) <= 0.0 			and float(e["rueck"]) <= 0.0
		var wer := "%s #%d" % [f.display_name, szene.battle.enemies.find(f)]
		if ruhig:
			if raus > 2.0 and OS.has_environment("LIVE_DEBUG"):
				print("RAUS %s %.1f px r %s faktor %.3f mix %.2f eng %s ph %s" % [wer, raus, r,
					float(e["breite_faktor"]), float(e["platz_glatt"]), buehne._eng, ph.get_global_rect()])
			if raus > float(_live["raus_ruhig"]):
				_live["raus_ruhig"] = raus
			var fuss := kamera.unproject_position(Vector3(fig.global_position.x, 0.0, fig.global_position.z))
			var versatz := absf(fuss.x - ph.get_global_rect().get_center().x)
			if not umbau and versatz > float(_live["versatz"]):
				_live["versatz"] = versatz
				_live["versatz_wo"] = wer
			jetzt[f] = r.size.y
			if vorher.has(f) and float(vorher[f]) > 1.0:
				var sprung := absf(r.size.y / float(vorher[f]) - 1.0)
				if sprung > 0.03 and OS.has_environment("LIVE_DEBUG"):
					print("SPRUNG %s %.1f%% h %.0f>%.0f faktor %.3f mix %.2f ph %s umbau %s" % [wer, sprung * 100.0,
						float(vorher[f]), r.size.y, float(e["breite_faktor"]), float(e["platz_glatt"]), ph.get_global_rect(), umbau])
				if umbau:
					_live["sprung_umbau"] = maxf(float(_live["sprung_umbau"]), sprung)
				elif sprung > float(_live["sprung"]):
					_live["sprung"] = sprung
					_live["sprung_wo"] = wer
		elif raus > float(_live["raus_angriff"]):
			_live["raus_angriff"] = raus
			_live["raus_wo"] = wer
	_live["vorher"] = jetzt
