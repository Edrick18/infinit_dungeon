extends Node
## Dev-Werkzeug (Optik-Runde Dungeon): stellt den Helden gezielt hinter eine
## verdeckende Wand (Sicht-Regel) bzw. in eine Übersicht und speichert ein Bild.
## Die Welt steht dabei still (Gegner laufen nicht) — Vorher/Nachher-Bilder
## zeigen so dasselbe Motiv.
##   godot --path . res://scripts/dev/dungeon_optik_shot.tscn -- --shot=<pfad.png>
##     [--biom=0..4] [--stufe=S] (Testkarte statt Haupt-Dungeon) [--zoom=10.5] [--frames=90]
##     [--motiv=wand|uebersicht] (wand: Zelle mit den meisten Wänden vor dem Helden)
##     [--wahl=N] (N-beste Zelle statt der besten) [--zelle=x,y] (feste Zelle)
##     [--leiden=brand|gift|blutung] (Leidens-Blitz an der Heldenfigur, Bild im Blitz)
##     [--truhe=0..4] (Truhe dieser Seltenheit hinter dem Helden öffnen, Bild im Schein)
##     [--marker] (ein Gegner neben dem Helden bemerkt ihn: „!“)
##     [--nach=s] (Sekunden zwischen Auslösen und Bild, Standard 0.12)
##     [--helligkeit=0..2] (Dunkler/Normal/Heller, nur im Speicher)
## Schreibt nie einen Spielstand (Slot 99, nur im Speicher).

const TEST_SLOT := 99
var _args: PackedStringArray


func _wert(name: String, standard := "") -> String:
	for a in _args:
		if a.begins_with("--%s=" % name):
			return a.substr(name.length() + 3)
	return standard


func _ready() -> void:
	_args = OS.get_cmdline_user_args()
	SaveManager.active_slot = TEST_SLOT
	if _wert("helligkeit") != "":
		Settings.helligkeit = clampi(int(_wert("helligkeit")), 0, Settings.HELLIGKEITEN.size() - 1)
	for h in ["dungeon", "kampf", "menu", "werkstatt", "inventar", "schmiede", "haendler", "taverne", "portal"]:
		GameState.first_time(h)
	GameState.party.clear()
	GameState.reserve.clear()
	var kits := HeroLibrary.STARTER_LOADOUTS.keys()
	var namen := ["Aldric", "Mira", "Talin", "Runa"]
	for i in namen.size():
		GameState.recruit(namen[i], kits[i % kits.size()])
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	seed(4711)
	var karte := CardFactory.make_card(int(_wert("stufe", "20")), rng, int(_wert("biom", "-1")))
	GameState.start_run()
	GameState.current_run["card"] = karte
	var map := DungeonGenerator.generate(karte, 0)
	var zelle := map.spawn
	if _wert("motiv", "wand") == "wand":
		zelle = _wand_zelle(map, int(_wert("wahl", "0")))
	if _wert("zelle") != "":
		var t := _wert("zelle").split(",")
		zelle = Vector2i(int(t[0]), int(t[1]))
	print("OPTIK Zelle ", zelle)
	GameState.current_run["player_pos"] = DungeonMap.cell_center_px(zelle)
	var szene: Node = load("res://scenes/dungeon/dungeon_scene.tscn").instantiate()
	add_child(szene)
	if _wert("zoom") != "":
		szene._welt._zoom = float(_wert("zoom"))
	for i in int(_wert("frames", "90")):
		szene._fokus_weg = true  # Welt steht still: gleiches Motiv in jedem Lauf
		await get_tree().process_frame
	await _ausloesen(szene)
	await RenderingServer.frame_post_draw
	var pfad := _wert("shot")
	if pfad != "":
		get_viewport().get_texture().get_image().save_png(pfad)
	get_tree().quit()


## Die Rückmeldungen der Figur (Leidens-Blitz, Truhen-Schein, Marker) im Bild.
func _ausloesen(szene: Node) -> void:
	var etwas := false
	var leiden := _wert("leiden")
	if leiden != "":
		var status: Enums.Status = {"brand": Enums.Status.BURN, "gift": Enums.Status.POISON_DOT,
			"blutung": Enums.Status.BLEED}.get(leiden, Enums.Status.BURN)
		szene._welt.held_blitz(PartyZustand.LEIDEN_FARBEN[status])
		etwas = true
	if _wert("truhe") != "" and not szene._chests.is_empty():
		var truhe: Dictionary = szene._chests[0]
		truhe["rarity"] = int(_wert("truhe")) as Enums.Rarity
		truhe["pos"] = szene.player_pos + Vector2(-34, -34)
		for i in 3:
			await get_tree().process_frame
		szene._open_chest(truhe)
		etwas = true
	if "--marker" in _args and not szene._enemies.is_empty():
		var gegner: Dictionary = szene._enemies[0]
		gegner["pos"] = szene.player_pos + Vector2(70, -30)
		szene._setze_marker(gegner, "!")
		etwas = true
	if etwas:
		await get_tree().create_timer(float(_wert("nach", "0.12"))).timeout


## Bodenzelle mit möglichst vielen Wandzellen zwischen Held und Kamera (die
## Kamera schaut aus +x/+z): dort greift die Sicht-Regel am stärksten.
func _wand_zelle(map: DungeonMap, wahl: int) -> Vector2i:
	var vor := [Vector2i(1, 1), Vector2i(2, 2), Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2)]
	var liste: Array = []
	for c in map.floor_cells():
		var punkte := 0
		for v: Vector2i in vor:
			if not map.is_floor(c + v):
				punkte += 2
		# Ein Ziel in der Nähe (Truhe, Gegner) gehört mit ins Bild.
		for ziele in [map.chests, map.enemies]:
			for z: Dictionary in ziele:
				var d: Vector2i = z["cell"] - c
				if absi(d.x) + absi(d.y) <= 6:
					punkte += 1
					break
		# Freier Raum hinter dem Helden: kein Bild aus einer Sackgasse.
		for v: Vector2i in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
			if map.is_floor(c + v):
				punkte += 1
		liste.append([punkte, c])
	liste.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] or (a[0] == b[0] and (a[1].x * 1000 + a[1].y) < (b[1].x * 1000 + b[1].y)))
	return liste[mini(wahl, liste.size() - 1)][1]
