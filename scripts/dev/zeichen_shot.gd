extends Node
## Dev-Werkzeug (Kampf-Statuszeichen, STIL-3D.md 7f): Bilder der Zeichen an den
## 3D-Figuren der Kampfbühne. Slot 99, nur im Speicher.
##   godot --path . res://scripts/dev/zeichen_shot.tscn -- --shot=<pfad.png>
##     Kampf:  [--feinde=wolf,baer,troll] [--boss] [--stufe=20] [--englisch]
##             [--ebene=N] (statt --stufe: Karte der Haupt-Ebene N, Index ab 0;
##             mit --boss auf 14, 29, 44 … der große Boss)
##             [--zustaende=WEAKEN+SCHWEIGEN+SLOW,STUN+MARKED] (je Gegner eine
##             Gruppe, Namen aus Enums.Status; fehlt eine Gruppe, gilt die letzte)
##             [--verteidigen] (erster Held und erster Gegner verteidigen: Rückmeldung
##             an Karte und Figur; mit --warte=0.2 fürs Bild) [--warte=s]
##     Musterbogen: --muster (alle Zustände aus Enums.Status an Testfiguren, mit
##             Namen; Zustände ohne Zeichen stehen als „—“ darunter)
##             [--figur=skelett]

const TEST_SLOT := 99
const KAMPF_SZENE := "res://scenes/battle/battle_scene.tscn"
## Musterbogen: Spalten, Platz je Figur (wie ein gewöhnlicher Gegner im Kampf).
## 12 Spalten: 34 Zeichen stehen in drei Reihen auf dem Bild.
const MUSTER_SPALTEN := 12
const MUSTER_PLATZ := Vector2(102, 120)
## Luft über jeder Figur: dort steht die Kopfreihe.
const MUSTER_LUFT := 66

var _args: PackedStringArray


func _wert(name: String, standard := "") -> String:
	for a in _args:
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return standard


func _ready() -> void:
	_args = OS.get_cmdline_user_args()
	SaveManager.active_slot = TEST_SLOT
	if "--englisch" in _args:
		GameState.language = "en"
	for h in ["dungeon", "kampf", "menu", "portal"]:
		GameState.first_time(h)
	if "--muster" in _args:
		await _musterbogen()
	else:
		await _kampf()
	await get_tree().create_timer(float(_wert("warte", "0.6"))).timeout
	await RenderingServer.frame_post_draw
	var pfad := _wert("shot")
	if pfad != "":
		get_viewport().get_texture().get_image().save_png(pfad)
	print("ZEICHEN fertig: ", pfad)
	get_tree().quit()


static func _status(name: String) -> int:
	return int(Enums.Status.get(name.strip_edges().to_upper(), -1))


## Echter Kampf: Gegner tragen die verlangten Zustände (Combatant.add_status),
## die Szene zeigt sie wie im Spiel (_refresh_all » KampfBuehne3D.status_setzen).
func _kampf() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	GameState.party.clear()
	GameState.reserve.clear()
	var kits := HeroLibrary.STARTER_LOADOUTS.keys()
	var namen := ["Aldric", "Mira", "Talin", "Runa"]
	for i in namen.size():
		GameState.recruit(namen[i], kits[i % kits.size()])
	for held: Combatant in GameState.party:
		while held.level < 20:
			held.gain_xp(held.xp_to_next())
		held.recompute_derived()
		held.hp = held.max_hp
		held.mp = held.max_mp
	GameState.start_run()
	GameState.current_run["card"] = CardFactory.make_card(int(_wert("stufe", "20")), rng)
	var ebene := 0
	if _wert("ebene") != "":
		ebene = maxi(0, int(_wert("ebene")))
		GameState.current_run["card"] = HauptDungeon.karte_fuer(ebene)
	GameState.current_run["floor"] = ebene
	var boss := "--boss" in _args
	var feinde := EnemyFactory.make_encounter(GameState.current_run["card"], rng, boss, ebene)
	if _wert("feinde") != "":
		var liste: Array[Combatant] = []
		for id in _wert("feinde").split(","):
			var g := EnemyFactory.build(EnemyLibrary.get_archetype(StringName(id)), 3, rng)
			g.is_boss = boss and liste.is_empty()
			liste.append(g)
		feinde = liste
	GameState.pending_battle = {"enemy_id": -1, "is_boss": boss, "enemies": feinde, "ueberraschung": 0}
	var szene: Node = load(KAMPF_SZENE).instantiate()
	add_child(szene)
	if boss:
		await get_tree().create_timer(4.2).timeout  # Boss-Auftritt (Letterbox) abwarten
	for i in 20:
		await get_tree().process_frame
	var gruppen := _wert("zustaende").split(",", false)
	var gegner: Array = szene.battle.enemies
	for i in gegner.size():
		if gruppen.is_empty():
			break
		for name in gruppen[mini(i, gruppen.size() - 1)].split("+", false):
			var id := _status(name)
			if id >= 0:
				(gegner[i] as Combatant).add_status(id, 3, 5)
			else:
				print("ZEICHEN unbekannter Zustand: ", name)
	if "--verteidigen" in _args:
		szene.battle.defend(szene.battle.players[0])
		szene.battle.defend(gegner[0])
		szene._effekte_abspielen()
	szene._refresh_all()


## Alle Zustände aus Enums.Status nebeneinander: je eine Testfigur mit genau
## einem Zustand, darunter sein Name (Battle.status_display_name).
func _musterbogen() -> void:
	var ebene := Control.new()
	ebene.set_anchors_preset(Control.PRESET_FULL_RECT)
	ebene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ebene)
	var buehne := KampfBuehne3D.new()
	add_child(buehne)
	buehne.aufbauen(BiomStil.fuer(Enums.Biome.CAVE))
	buehne.effekte.ui = ebene
	var raster := GridContainer.new()
	raster.columns = MUSTER_SPALTEN
	raster.add_theme_constant_override("h_separation", 4)
	raster.add_theme_constant_override("v_separation", MUSTER_LUFT)
	var mitte := CenterContainer.new()
	mitte.set_anchors_preset(Control.PRESET_FULL_RECT)
	mitte.offset_top = MUSTER_LUFT - 24
	mitte.offset_bottom = -24
	ebene.add_child(mitte)
	mitte.add_child(raster)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var figur_id := StringName(_wert("figur", "skelett"))
	var ohne: Array[String] = []
	for id in Enums.Status.values():
		if not KampfBuehne3D.hat_zeichen(id):
			ohne.append(Battle.status_display_name(id))
			continue
		var zelle := VBoxContainer.new()
		zelle.add_theme_constant_override("separation", 0)
		var platz := Control.new()
		platz.custom_minimum_size = MUSTER_PLATZ
		zelle.add_child(platz)
		var name := Label.new()
		name.text = Battle.status_display_name(id)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.add_theme_font_size_override("font_size", 13)
		name.add_theme_constant_override("outline_size", 5)
		name.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.08, 0.95))
		zelle.add_child(name)
		raster.add_child(zelle)
		var gegner := EnemyFactory.build(EnemyLibrary.get_archetype(figur_id), 3, rng)
		buehne.anmelden(id, platz, FigurenBau.fuer_kaempfer(gegner), func() -> bool: return true)
	var fuss := Label.new()
	fuss.text = Loc.pick("Ohne Zeichen (wirken sofort): ", "No sign (instant effects): ") + ", ".join(ohne)
	fuss.add_theme_font_size_override("font_size", 13)
	fuss.add_theme_constant_override("outline_size", 5)
	fuss.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.08, 0.95))
	fuss.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	fuss.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fuss.offset_top = -26
	ebene.add_child(fuss)
	for i in 20:
		await get_tree().process_frame
	for id in Enums.Status.values():
		if buehne.hat(id):
			buehne.status_setzen(id, [id])
