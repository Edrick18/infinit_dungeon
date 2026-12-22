extends Node
## Dev-Werkzeug: Bild mitten in einem Szenenübergang (Autoload „Blende“).
## Lädt die Szene `--von`, wechselt über die Blende nach `--nach`, hält die
## Blende an der Stelle `--halt` an (0..1: unter 0.5 dunkelt das Standbild der
## alten Szene ab, ab 0.5 gibt der Schleier die neue Szene frei) und
## speichert das Bild. Nur im Speicher, Slot 99.
##   godot --path . res://scripts/dev/blende_shot.tscn -- --shot=<pfad.png>
##     [--von=res://…] [--nach=res://…] [--art=menue|ort|kampf] [--halt=0.25]
##     [--stufe=20] [--englisch] [--vorlauf=s (Zeit in der ersten Szene)]
##     [--halt=-1 (läuft durch und misst: Wechsel, Sperre und Blende in Echtzeit)]

const TEST_SLOT := 99
const DUNGEON := "res://scenes/dungeon/dungeon_scene.tscn"
const KAMPF := "res://scenes/battle/battle_scene.tscn"
const ARTEN := {"menue": Blende.Art.MENUE, "ort": Blende.Art.ORT, "kampf": Blende.Art.KAMPF}

var _args: PackedStringArray
var _laeuft := false


func _wert(schalter: String, standard := "") -> String:
	for a in _args:
		if a.begins_with("--%s=" % schalter):
			return a.substr(schalter.length() + 3)
	return standard


func _ready() -> void:
	if _laeuft:
		return
	# Unter die Wurzel umziehen: die Hauptszene wird gleich gewechselt.
	var treiber: Node = (get_script() as GDScript).new()
	treiber._laeuft = true
	treiber.name = "BlendeShotTreiber"
	get_tree().root.add_child.call_deferred(treiber)
	treiber._ablauf.call_deferred()


func _ablauf() -> void:
	_args = OS.get_cmdline_user_args()
	SaveManager.active_slot = TEST_SLOT
	if "--englisch" in _args:
		GameState.language = "en"
	for h in ["dungeon", "kampf", "menu", "werkstatt", "inventar", "schmiede", "haendler", "taverne", "stadt", "portal"]:
		GameState.first_time(h)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	_party(rng)
	var von := _wert("von", "res://scenes/hub/stadt.tscn")
	var nach := _wert("nach", "res://scenes/inventory/inventory_scene.tscn")
	var stufe := int(_wert("stufe", "20"))
	if von in [DUNGEON, KAMPF] or nach in [DUNGEON, KAMPF]:
		GameState.start_run()
		GameState.current_run["card"] = CardFactory.make_card(stufe, rng)
	if von == KAMPF:
		_kampf_vormerken(rng)
	Blende.sofort = true
	Blende.zu(von)
	await _echtzeit(float(_wert("vorlauf", "1.5")))
	if nach == KAMPF:
		_kampf_vormerken(rng)
	Blende.sofort = false
	Blende.halt_bei = float(_wert("halt", "0.25"))
	var t0 := Time.get_ticks_usec()
	Blende._standbild()
	print("BLENDE Standbild holen: %.1f ms bei %s" % [(Time.get_ticks_usec() - t0) / 1000.0, DisplayServer.window_get_size()])
	var start := Time.get_ticks_usec()
	Blende.zu(nach, ARTEN.get(_wert("art", "menue"), Blende.Art.MENUE))
	if Blende.halt_bei < 0.0:
		await _messen(start)
	await _echtzeit(1.2)
	print("BLENDE Phase %d Fortschritt %.2f gesperrt %s Szene %s" % [Blende.phase(), Blende.fortschritt(),
		Blende.sperrt(), get_tree().current_scene.scene_file_path if get_tree().current_scene != null else "-"])
	await RenderingServer.frame_post_draw
	var pfad := _wert("shot")
	if pfad != "":
		get_viewport().get_texture().get_image().save_png(pfad)
	get_tree().quit()


## Echtzeit ab dem Wechselwunsch: bis die neue Szene steht, bis die Eingaben
## frei sind, bis die Blende endet (jeweils ms).
func _messen(start: int) -> void:
	var szene_ms := -1.0
	var frei_ms := -1.0
	while Blende.laeuft():
		await get_tree().process_frame
		var ms := (Time.get_ticks_usec() - start) / 1000.0
		if szene_ms < 0.0 and get_tree().current_scene != null:
			szene_ms = ms
		if frei_ms < 0.0 and not Blende.sperrt():
			frei_ms = ms
	print("BLENDE Messung: Szene steht nach %.0f ms, Eingaben frei nach %.0f ms (%.0f ms nach der Szene), Ende nach %.0f ms" % [
		szene_ms, frei_ms, frei_ms - szene_ms, (Time.get_ticks_usec() - start) / 1000.0])


func _echtzeit(sekunden: float) -> void:
	var ende := Time.get_ticks_msec() + int(sekunden * 1000.0)
	while Time.get_ticks_msec() < ende:
		await get_tree().process_frame


func _party(rng: RandomNumberGenerator) -> void:
	GameState.party.clear()
	GameState.reserve.clear()
	var kits := HeroLibrary.STARTER_LOADOUTS.keys()
	var namen := ["Aldric", "Mira", "Talin", "Runa"]
	for i in namen.size():
		GameState.recruit(namen[i], kits[i % kits.size()])
	for held: Combatant in GameState.party:
		while held.level < 20:
			held.gain_xp(held.xp_to_next())
		for j in 8:
			held.equip(LootGenerator.roll_item_with_rarity(20, Enums.Rarity.RARE, rng))
		held.recompute_derived()
		held.hp = held.max_hp
		held.mp = held.max_mp
	GameState.gold = 12345


func _kampf_vormerken(rng: RandomNumberGenerator) -> void:
	var feinde := EnemyFactory.make_encounter(GameState.current_run["card"], rng, false)
	GameState.pending_battle = {"enemy_id": -1, "is_boss": false, "enemies": feinde, "ueberraschung": 0}
