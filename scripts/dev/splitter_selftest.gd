extends SceneTree
## Headless-Selbsttest für die Affix-Splitter der Schmiede: fünf Splitter-Stufen
## (Material), Ertrag je Affix beim Zerlegen, Kosten und Grenzen beim gezielten
## Setzen (höchstens ein gezielter Affix je Item, Boss-Affixe und Regelbrecher
## bleiben), Neuwürfeln, Speichern, die Rechnung zum Gold-Gleichgewicht, dazu die
## Reiter „Zerlegen“ und „Affix setzen“ und das Auswahlfenster (WASD + E, Esc,
## Fokus nach dem Neuaufbau, alles im Bild bei 100 % und 130 %).
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/splitter_selftest.gd
##
## Szenen greifen auf Autoloads zu: sie werden erst nach dem ersten Bild per
## load() geladen. Speichern ist gesperrt (GameState.slot_gesperrt).

## Szenen-Skripte nutzen Autoloads: erst nach dem ersten Bild laden (nicht als Klassenname).
var _fenster_klasse: GDScript
var _bildschirm: GDScript

const RAENGE := [Enums.Rarity.COMMON, Enums.Rarity.MAGIC, Enums.Rarity.RARE, Enums.Rarity.EPIC,
	Enums.Rarity.LEGENDARY]

var failures := 0


func _initialize() -> void:
	await process_frame
	var waechter := FehlerWaechter.anmelden()
	_fenster_klasse = load("res://scripts/ui/affix_wahl_fenster.gd")
	_bildschirm = load("res://scripts/ui/bildschirm.gd")
	_test_material()
	_test_ertrag_und_zerlegen()
	_test_vorrat_und_kosten()
	_test_pool_und_setzen()
	_test_reroll()
	_test_speichern()
	_test_wirtschaft()
	var gs: Node = root.get_node_or_null(^"GameState")
	_check(gs != null, "GameState-Autoload vorhanden")
	if gs != null:
		# Nie den echten Spielstand schreiben: Speichern sperren, Wegwerf-Slot.
		gs.slot_gesperrt = true
		SaveManager.active_slot = 98
		var sprache_vorher := Loc.language
		for sprache in ["de", "en"]:
			Loc.set_language(sprache)
			ItemLibrary.reset_cache()
			await _test_reiter(gs, sprache)
			await _test_ein_ziel(gs, sprache)
			await _test_neu_wuerfeln(gs, sprache)
		root.content_scale_factor = 1.3
		await _test_layout(gs)
		root.content_scale_factor = 1.0
		Loc.set_language(sprache_vorher)
		ItemLibrary.reset_cache()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Splitter-Tests bestanden")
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


## Wartet, bis ein bestätigender Druck zählt (Doppelklick-Schutz von 0,4 s).
func _warte_frage() -> void:
	await create_timer(0.45).timeout


## Liegt der Fokus auf einem bedienbaren Knopf der Szene — nicht im (schließenden) Fenster,
## nicht auf etwas, das gleich freigegeben wird?
func _fokus_ok(szene: Node) -> bool:
	var f := root.gui_get_focus_owner()
	if not (f is BaseButton) or (f as BaseButton).disabled or not f.is_visible_in_tree():
		return false
	var n: Node = f
	while n != null and n != szene:
		if n.is_queued_for_deletion() or n is CanvasLayer:
			return false
		n = n.get_parent()
	return n == szene


func _bilder(anzahl: int) -> void:
	for i in anzahl:
		await process_frame


func _rng(seed_wert: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_wert
	return rng


func _zustand() -> Node:
	return load("res://autoload/game_state.gd").new()


## Gegenstand mit bestimmten Affixen (Wurf 1,2).
func _item(base_id: StringName, level: int, ids: Array, rarity := Enums.Rarity.MAGIC) -> ItemInstance:
	var item := ItemLibrary.make_item(base_id, level)
	item.rarity = rarity
	for id in ids:
		item.affixes.append(ItemLibrary.get_affix(id))
		item.affix_rolls.append(1.2)
	return item


func _hat_id(affixe: Array, id: StringName) -> bool:
	for affix: Affix in affixe:
		if affix.id == id:
			return true
	return false


# --- Material ---------------------------------------------------------------------

func _test_material() -> void:
	print("Material: fünf Splitter-Stufen:")
	var ids := MaterialLibrary.ids_der_art(&"splitter")
	var ok := ids.size() == 5
	for s in range(1, 6):
		var id := Smith.splitter_id(s)
		ok = ok and id == StringName("splitter_%d" % s) and MaterialLibrary.stufe(id) == s \
			and MaterialLibrary.MATERIALS[id]["name"] != MaterialLibrary.MATERIALS[id]["name_en"]
	_check(ok, "splitter_1 bis splitter_5, Stufe 1 bis 5, deutscher und englischer Name")
	var nie := true
	for id in MaterialLibrary.basis_ids():
		nie = nie and MaterialLibrary.art(id) not in [&"splitter", &"rune"]
	_check(nie, "Aufträge und Händler-Belohnungen (basis_ids) nennen nie Splitter oder Runen")
	var rng := _rng(5)
	var gewuerfelt := false
	for i in 800:
		gewuerfelt = gewuerfelt or MaterialLibrary.art(MaterialLibrary.roll(rng, 1 + i % 60, i % 5 == 0)) == &"splitter"
	_check(not gewuerfelt, "Splitter fallen nie als Beute (nur Zerlegen)")
	_check(Smith.splitter_stufe(12) == 1 and Smith.splitter_stufe(13) == 2 and Smith.splitter_stufe(42) == 3
		and Smith.splitter_stufe(62) == 4 and Smith.splitter_stufe(63) == 5,
		"Stufe folgt dem Item-Level wie bei den Werkstoffen (12/26/42/62)")


# --- Ertrag und Zerlegen ------------------------------------------------------------

func _test_ertrag_und_zerlegen() -> void:
	print("Zerlegen: Ertrag je Affix, Stufe, Grenzen:")
	var grau := _item(&"schwert", 10, [], Enums.Rarity.COMMON)
	var magisch := _item(&"schwert", 10, [&"grausam"])
	var selten := _item(&"schwert", 10, [&"flammend", &"brutal"], Enums.Rarity.RARE)
	var boss := _item(&"ruestung_schwer", 60, [&"robust", &"boss_golem_panzer"], Enums.Rarity.EPIC)
	var regel := _item(&"schwert", 60, [&"flammend", &"baumeister"], Enums.Rarity.LEGENDARY)
	var episch := _item(&"schwert", 70, [&"geweiht"], Enums.Rarity.EPIC)
	_check(Smith.zerlege_ertrag(grau) == 0, "Graues gibt 0 Splitter")
	_check(Smith.zerlege_ertrag(magisch) == 2, "ein magischer Affix gibt 2")
	_check(Smith.zerlege_ertrag(selten) == 1 + 3, "gewöhnlich 1 + selten 3 = 4")
	_check(Smith.zerlege_ertrag(episch) == 5, "ein epischer Affix gibt 5")
	_check(Smith.zerlege_ertrag(boss) == 1 + 8, "Boss-Affix zählt als legendärer Affix: 8 (+1)")
	_check(Smith.zerlege_ertrag(regel) == 1 + 8, "Regelbrecher zählt als legendärer Affix: 8 (+1)")
	var gemacht := _item(&"schwert", 10, [&"grausam"])
	gemacht.gemacht = true
	_check(Smith.zerlege_ertrag(gemacht) == 0, "selbst Gemachtes (Schmiede, Händler, Medaillen) gibt 0")

	var state := _zustand()
	var draussen := _item(&"schwert", 5, [&"grausam"])
	var a := _item(&"schwert", 5, [&"grausam"])
	var b := _item(&"schwert", 30, [&"brutal", &"flammend"], Enums.Rarity.RARE)
	var c := _item(&"schwert", 70, [&"geweiht"], Enums.Rarity.EPIC)
	state.inventory.assign([a, b, c, grau, gemacht])
	state.gold = 123
	var ergebnis: Dictionary = Smith.zerlegen(state, [a, b, c, grau, gemacht, draussen])
	_check(int(ergebnis["teile"]) == 3 and int(ergebnis["splitter"]) == 2 + 4 + 5,
		"3 Teile zerlegt, 11 Splitter (Graues, Gemachtes und Fremdes bleiben)")
	_check(state.material_count(&"splitter_1") == 2 and state.material_count(&"splitter_3") == 4
		and state.material_count(&"splitter_5") == 5, "Stufe 1, 3 und 5 nach Item-Level 5, 30 und 70")
	_check(state.inventory.size() == 2 and state.inventory.has(grau) and state.inventory.has(gemacht),
		"nur die zerlegten Teile sind aus den Taschen")
	_check(state.gold == 123, "Zerlegen gibt und kostet kein Gold")
	_check(int(Smith.zerlegen(state, [a])["teile"]) == 0 and state.material_count(&"splitter_1") == 2,
		"ein zweites Mal zerlegt nichts mehr")
	state.free()

	# Volle Taschen: das Zerlegen schafft Platz, die Warteliste rückt nach.
	var voll := _zustand()
	var fuell: Array[ItemInstance] = []
	for i in voll.TASCHEN_LIMIT - 1:
		fuell.append(_item(&"schwert", 5, [], Enums.Rarity.COMMON))
	var ziel := _item(&"schwert", 5, [&"grausam"])
	fuell.append(ziel)
	voll.inventory.assign(fuell)
	var wartend := _item(&"schwert", 5, [&"flammend"])
	voll.beute_warteliste.assign([wartend])
	Smith.zerlegen(voll, [ziel])
	_check(voll.inventory.size() == voll.TASCHEN_LIMIT and voll.inventory.has(wartend)
		and voll.beute_warteliste.is_empty(), "volle Taschen: die Warteliste rückt nach dem Zerlegen nach")
	voll.free()


# --- Vorrat und Kosten ----------------------------------------------------------------

func _test_vorrat_und_kosten() -> void:
	print("Splitter-Vorrat, Abzug und Kosten:")
	var state := _zustand()
	state.add_material(&"splitter_2", 3)
	state.add_material(&"splitter_4", 5)
	state.add_material(&"splitter_5", 2)
	_check(Smith.splitter_vorrat(state, 1) == 10 and Smith.splitter_vorrat(state, 2) == 10
		and Smith.splitter_vorrat(state, 3) == 7 and Smith.splitter_vorrat(state, 5) == 2,
		"Vorrat zählt die Stufe und edlere")
	_check(Smith.splitter_abziehen(state, 4, 2) and state.material_count(&"splitter_2") == 0
		and state.material_count(&"splitter_4") == 4 and state.material_count(&"splitter_5") == 2,
		"Abzug: die niedrigste passende Stufe zuerst")
	_check(not Smith.splitter_abziehen(state, 7, 2) and state.material_count(&"splitter_4") == 4
		and state.material_count(&"splitter_5") == 2, "zu wenig: ganz oder gar nicht")
	state.free()

	var ziel := _item(&"schwert", 30, [&"flammend"])
	var vorher := -1
	var ok_ertrag := true
	var ok_kosten := true
	var ok_gold := true
	var neuwurf_gold: int = Smith.reroll_cost(ziel)["gold"]
	for r in RAENGE:
		var probe := Affix.new()
		probe.rarity = r
		var kosten := Smith.setzen_kosten(ziel, probe)
		var ertrag: int = Smith.SPLITTER_ERTRAG[r]
		ok_ertrag = ok_ertrag and ertrag > vorher
		vorher = ertrag
		ok_kosten = ok_kosten and int(kosten["splitter"]) >= 3 * ertrag
		ok_gold = ok_gold and int(kosten["gold"]) == neuwurf_gold * (1 + int(r)) and int(kosten["stufe"]) == 3
	_check(ok_ertrag, "Ertrag wächst mit der Seltenheit (1/2/3/5/8)")
	_check(ok_kosten, "Kosten mindestens das Dreifache des Ertrags (4/7/10/16/25)")
	_check(ok_gold, "Gold = Neuwurf-Gold × (1 + Seltenheit), Stufe nach Item-Level")


# --- Pool und gezieltes Setzen -----------------------------------------------------------

func _test_pool_und_setzen() -> void:
	print("Affix setzen: Pool, Grenzen, Kosten:")
	var schwert := _item(&"schwert", 60, [&"flammend", &"grausam"], Enums.Rarity.RARE)
	var pool := Smith.setzbare_affixe(schwert, 1)
	var rein := true
	for affix in pool:
		rein = rein and affix.boss_id == &"" and affix.regelbruch == &"" and affix.tier <= 60 \
			and (affix.allowed_slots.is_empty() or Enums.EquipSlot.WEAPON in affix.allowed_slots)
	_check(rein and pool.size() > 20, "Pool: nur Pool-Affixe für Level und Slot, ohne Boss und Regelbruch (%d)" % pool.size())
	_check(not _hat_id(pool, &"flammend") and not _hat_id(pool, &"grausam") and _hat_id(pool, &"brutal")
		and _hat_id(pool, &"lodernd"), "ohne schon vorhandene, mit Waffen-Rider und festem Schaden")
	var ring := _item(&"ring", 60, [&"staerke", &"sturm"], Enums.Rarity.RARE)
	var ring_ok := true
	for affix in Smith.setzbare_affixe(ring, 0):
		ring_ok = ring_ok and (affix.allowed_slots.is_empty() or Enums.EquipSlot.RING_1 in affix.allowed_slots)
	_check(ring_ok and not _hat_id(Smith.setzbare_affixe(ring, 0), &"lodernd"), "Slot-Bindung: kein Waffen-Rider auf dem Ring")
	var klein := _item(&"schwert", 1, [&"flammend"])
	var klein_ok := true
	for affix in Smith.setzbare_affixe(klein, 0):
		klein_ok = klein_ok and affix.tier <= 1 and not String(affix.id).begins_with("p_")
	_check(klein_ok, "Level 1: keine Prozent-Affixe, nur Tier 1")
	var mit_prozent := _item(&"schwert", 60, [&"p_schaden_1", &"robust"], Enums.Rarity.RARE)
	var ohne_schaden := true
	for affix in Smith.setzbare_affixe(mit_prozent, 1):
		ohne_schaden = ohne_schaden and affix.bonus_damage == 0 and affix.prozent_art != &"schaden"
	_check(ohne_schaden, "Konflikt: neben „+x % Schaden“ kein fester oder zweiter Prozent-Schaden")
	_check(_hat_id(Smith.setzbare_affixe(mit_prozent, 0), &"brutal"),
		"ersetzt man das Prozent-Affix selbst, ist fester Schaden wieder frei")
	var gruppen := {}
	for affix in pool:
		gruppen[Smith.affix_gruppe(affix)] = true
	_check(gruppen.has(&"werte") and gruppen.has(&"element") and gruppen.has(&"skill") and gruppen.has(&"prozent"),
		"vier Gruppen im Pool: Werte, Prozent, Element, Skills")

	# Setzen: Kosten, Ersatz, Güte, Markierung.
	var state := _zustand()
	state.gold = 1000000
	state.add_material(&"splitter_3", 100)
	var ziel := _item(&"schwert", 30, [&"flammend", &"robust"], Enums.Rarity.RARE)
	state.inventory.assign([ziel])
	var neu := ItemLibrary.get_affix(&"brutal")
	var kosten := Smith.setzen_kosten(ziel, neu)
	_check(int(kosten["splitter"]) == 10 and int(kosten["stufe"]) == 3
		and int(kosten["gold"]) == int(Smith.reroll_cost(ziel)["gold"]) * 3, "selten: 10 Splitter ab Stufe 3, Neuwurf-Gold × 3")
	var gold_vorher: int = state.gold
	var grund := Smith.affix_setzen(state, ziel, 0, neu, _rng(3))
	_check(grund == &"" and ziel.affixes[0] == neu and ziel.affixes[1].id == &"robust" and ziel.affixes.size() == 2,
		"gesetzt: Stelle 0 ersetzt, der andere Affix bleibt")
	_check(ziel.gezielt_id == &"brutal" and ziel.affix_rolls[0] >= 1.0 and ziel.affix_rolls[0] <= 1.6
		and is_equal_approx(ziel.affix_rolls[1], 1.2), "gezielt gemerkt, Güte neu gewürfelt (1,0 bis 1,6), der andere Wurf bleibt")
	_check(state.gold == gold_vorher - int(kosten["gold"]) and state.material_count(&"splitter_3") == 90,
		"Gold und Splitter genau abgezogen")
	var gold_nach: int = state.gold
	_check(Smith.affix_setzen(state, ziel, 1, ItemLibrary.get_affix(&"abwehr"), _rng(4)) == Smith.GRUND_GEZIELT
		and ziel.affixes[1].id == &"robust" and state.gold == gold_nach, "höchstens ein gezielter Affix je Item")
	_check(not Smith.ist_zielbar(ziel), "ein Item mit gezieltem Affix ist kein Ziel mehr")

	# Boss-Affix und Regelbrecher: weder ersetzbar noch setzbar.
	state.add_material(&"splitter_5", 100)  # Level 60 braucht Stufe 4 oder besser
	var boss := _item(&"ruestung_schwer", 60, [&"robust", &"boss_golem_panzer"], Enums.Rarity.EPIC)
	var regel := _item(&"schwert", 60, [&"flammend", &"baumeister"], Enums.Rarity.LEGENDARY)
	state.inventory.assign([boss, regel])
	var stellen_boss := Smith.ersetzbare_stellen(boss)
	var stellen_regel := Smith.ersetzbare_stellen(regel)
	_check(stellen_boss.size() == 1 and stellen_boss[0] == 0 and stellen_regel.size() == 1 and stellen_regel[0] == 0,
		"ersetzbar sind nur die Pool-Affixe")
	_check(Smith.affix_setzen(state, boss, 1, ItemLibrary.get_affix(&"abwehr"), _rng(5)) == Smith.GRUND_STELLE
		and Smith.affix_setzen(state, regel, 1, ItemLibrary.get_affix(&"brutal"), _rng(5)) == Smith.GRUND_STELLE,
		"Boss-Affix und Regelbrecher lassen sich nicht ersetzen")
	_check(Smith.affix_setzen(state, boss, 0, ItemLibrary.get_affix(&"boss_golem_haut"), _rng(6)) == Smith.GRUND_AFFIX
		and Smith.affix_setzen(state, regel, 0, ItemLibrary.get_affix(&"waffenfreiheit"), _rng(6)) == Smith.GRUND_AFFIX,
		"Boss-Affixe und Regelbrecher lassen sich nicht setzen")
	_check(Smith.affix_setzen(state, regel, 0, ItemLibrary.get_affix(&"grausam"), _rng(7)) == &""
		and regel.affixes[1].id == &"baumeister", "der Regelbrecher bleibt beim Setzen auf einer anderen Stelle")

	# Wandel-Affixe bleiben reine Funde: weder im Pool noch ersetzbar. Ein Teil mit Wandel-Affix
	# ist weiter ein Ziel (die übrigen Affixe), und es lässt sich zerlegen (besonders).
	var ruest := _item(&"ruestung_schwer", 60, [&"robust", &"abwehr"], Enums.Rarity.RARE)
	var waffe_selten := _item(&"schwert", 60, [&"flammend", &"grausam"], Enums.Rarity.RARE)
	var wandel_im_pool := false
	for kandidat_item in [ruest, waffe_selten, _item(&"ruestung_schwer", 60, [&"robust"], Enums.Rarity.EPIC)]:
		for affix in Smith.setzbare_affixe(kandidat_item, 0):
			wandel_im_pool = wandel_im_pool or affix.ist_wandel()
	for affix in LootGenerator.affix_pool(ruest):
		wandel_im_pool = wandel_im_pool or affix.ist_wandel()
	_check(not wandel_im_pool, "Wandel-Affixe stehen nicht im Pool des gezielten Setzens (auch nicht ab Selten)")
	state.inventory.assign([ruest])
	var wandel := ItemLibrary.get_affix(&"wandel_bedacht")
	var gold_wandel: int = state.gold
	var splitter_wandel: int = Smith.splitter_vorrat(state, 1)
	_check(Smith.affix_setzen(state, ruest, 1, wandel, _rng(31)) == Smith.GRUND_AFFIX and ruest.gezielt_id == &""
		and state.gold == gold_wandel and Smith.splitter_vorrat(state, 1) == splitter_wandel,
		"ein Wandel-Affix lässt sich nicht setzen (nichts bezahlt, nichts geändert)")
	var mit_wandel := _item(&"ruestung_schwer", 60, [&"robust", &"wandel_bedacht"], Enums.Rarity.RARE)
	var wandel_stellen := Smith.ersetzbare_stellen(mit_wandel)
	_check(wandel_stellen.size() == 1 and wandel_stellen[0] == 0 and not Smith.ist_ersetzbar(wandel),
		"der Wandel-Affix ist nicht ersetzbar, wie ein Boss-Affix")
	state.inventory.assign([mit_wandel])
	_check(Smith.ist_zielbar(mit_wandel) and Smith.affix_setzen(state, mit_wandel, 1, ItemLibrary.get_affix(&"abwehr"),
		_rng(32)) == Smith.GRUND_STELLE, "ein Teil mit Wandel-Affix ist Ziel; die Stelle des Wandels bleibt gesperrt")
	_check(Smith.affix_setzen(state, mit_wandel, 0, ItemLibrary.get_affix(&"abwehr"), _rng(33)) == &""
		and mit_wandel.affixes[1].id == &"wandel_bedacht", "die übrigen Affixe lassen sich setzen, der Wandel bleibt")
	var nur_wandel := _item(&"ruestung_schwer", 60, [&"wandel_bedacht"], Enums.Rarity.MAGIC)
	_check(not Smith.ist_zielbar(nur_wandel), "nur ein Wandel-Affix: kein Ziel (nichts zu ersetzen)")
	var wandel_teil := _item(&"ruestung_schwer", 60, [&"robust", &"wandel_bedacht"], Enums.Rarity.RARE)
	_check(Smith.zerlege_ertrag(wandel_teil) == 1 + int(Smith.SPLITTER_ERTRAG[wandel.rarity])
		and BeuteFilter.ist_besonders(wandel_teil), "Wandel-Teil zerlegbar: Ertrag nach Seltenheit, gilt als besonders (Rückfrage)")

	# Gründe: nichts ändert sich, wenn es nicht geht.
	var probe_item := _item(&"schwert", 30, [&"flammend", &"robust"], Enums.Rarity.RARE)
	state.inventory.assign([probe_item])
	_check(Smith.affix_setzen(state, probe_item, 0, ItemLibrary.get_affix(&"flammend"), _rng(8)) == Smith.GRUND_AFFIX,
		"ein Affix, den das Item schon trägt, wird nicht gesetzt")
	_check(Smith.affix_setzen(state, probe_item, 0, ItemLibrary.get_affix(&"p_schaden_3"), _rng(8)) == Smith.GRUND_AFFIX,
		"Affix mit höherer Kartenstufe als das Item-Level wird nicht gesetzt")
	_check(Smith.affix_setzen(state, _item(&"schwert", 30, [&"flammend"]), 0, neu, _rng(8)) == Smith.GRUND_TASCHEN,
		"nur Teile aus den Taschen")
	var gold_sperre: int = state.gold
	state.gold = 0
	_check(Smith.affix_setzen(state, probe_item, 0, neu, _rng(9)) == Smith.GRUND_GOLD and probe_item.gezielt_id == &""
		and state.material_count(&"splitter_3") == 90, "zu wenig Gold: nichts passiert")
	state.gold = gold_sperre
	var mats_sperre: int = state.material_count(&"splitter_3")
	state.materials.clear()
	state.add_material(&"splitter_2", 500)  # zu niedrig für Level 30 (Stufe 3)
	_check(Smith.affix_setzen(state, probe_item, 0, neu, _rng(10)) == Smith.GRUND_SPLITTER
		and probe_item.gezielt_id == &"" and state.gold == gold_sperre, "zu niedrige Splitter-Stufe zählt nicht")
	state.add_material(&"splitter_5", 12)
	_check(Smith.affix_setzen(state, probe_item, 0, neu, _rng(11)) == &"" and state.material_count(&"splitter_5") == 2
		and state.material_count(&"splitter_2") == 500, "edlere Splitter ersetzen niedrigere, niedrigere bleiben liegen")
	_check(mats_sperre == 90, "Vorrat vor der Probe war 90")
	state.free()


# --- Neuwürfeln ----------------------------------------------------------------------------

func _test_reroll() -> void:
	print("Neuwürfeln behält den gezielten Affix:")
	var state := _zustand()
	state.gold = 1000000
	state.add_material(&"splitter_3", 200)
	state.add_material(&"splitter_5", 200)
	var ziel := _item(&"schwert", 40, [&"flammend", &"robust"], Enums.Rarity.RARE)
	state.inventory.assign([ziel])
	Smith.affix_setzen(state, ziel, 1, ItemLibrary.get_affix(&"brutal"), _rng(1))
	var wurf := ziel.affix_roll(1)
	var ok := true
	for i in 40:
		Smith.reroll(ziel, _rng(100 + i))
		var doppelt := ziel.affixes.size() != 2 or ziel.affixes[0] != ziel.affixes[1]
		ok = ok and ziel.affixes.size() == 2 and ziel.affix_rolls.size() == 2 and ziel.affixes[0].id == &"brutal" \
			and is_equal_approx(ziel.affix_rolls[0], wurf) and doppelt and ziel.gezielt_id == &"brutal"
	_check(ok, "40 Würfe: gezielter Affix samt Güte bleibt, Affix-Anzahl passt zur Seltenheit")
	var boss := _item(&"ruestung_schwer", 60, [&"robust", &"boss_golem_panzer"], Enums.Rarity.EPIC)
	state.inventory.assign([boss])
	Smith.affix_setzen(state, boss, 0, ItemLibrary.get_affix(&"abwehr"), _rng(2))
	var boss_ok := true
	for i in 40:
		Smith.reroll(boss, _rng(300 + i))
		boss_ok = boss_ok and boss.affixes.size() == 4 and _hat_id(boss.affixes, &"boss_golem_panzer") \
			and _hat_id(boss.affixes, &"abwehr") and boss.affixes[0].id == &"abwehr"
	_check(boss_ok, "mit Boss-Affix: gezielter und Boss-Affix bleiben, zwei weitere würfeln neu (3 + Boss)")
	# Ohne gezielten Affix wie bisher.
	var plain := _item(&"schwert", 40, [&"flammend", &"robust"], Enums.Rarity.RARE)
	Smith.reroll(plain, _rng(7))
	_check(plain.affixes.size() == 2 and plain.gezielt_id == &"", "ohne gezielten Affix würfeln alle neu")

	# Was würfelt „Neu würfeln“ tatsächlich neu? Nichts → der Knopf ist gesperrt (Gold und Kristall nicht umsonst).
	var grau := _item(&"schwert", 40, [], Enums.Rarity.COMMON)
	var magisch := _item(&"schwert", 40, [&"flammend"], Enums.Rarity.MAGIC)
	var magisch_gezielt := _item(&"schwert", 40, [&"flammend"], Enums.Rarity.MAGIC)
	magisch_gezielt.gezielt_id = &"flammend"
	var selten_gezielt := _item(&"schwert", 40, [&"flammend", &"robust"], Enums.Rarity.RARE)
	selten_gezielt.gezielt_id = &"robust"
	var episch_boss := _item(&"ruestung_schwer", 60, [&"robust", &"abwehr", &"staerke", &"boss_golem_panzer"], Enums.Rarity.EPIC)
	var episch_boss_gezielt := _item(&"ruestung_schwer", 60, [&"robust", &"abwehr", &"staerke", &"boss_golem_panzer"],
		Enums.Rarity.EPIC)
	episch_boss_gezielt.gezielt_id = &"abwehr"
	_check(Smith.reroll_wuerfelt(grau) == 0 and Smith.reroll_wuerfelt(magisch) == 1
		and Smith.reroll_wuerfelt(magisch_gezielt) == 0 and Smith.reroll_wuerfelt(selten_gezielt) == 1
		and Smith.reroll_wuerfelt(episch_boss) == 3 and Smith.reroll_wuerfelt(episch_boss_gezielt) == 2
		and Smith.reroll_wuerfelt(null) == 0,
		"reroll_wuerfelt: Affix-Anzahl minus gezielter Affix; der Boss-Affix liegt darüber und zählt nicht")

	# Vorbelegte Affixe nie doppelt: der Vergleich geht nach id, nicht nach Objekt.
	var kopie: Affix = ItemLibrary.get_affix(&"brutal").duplicate()
	var pool: Array[Affix] = [ItemLibrary.get_affix(&"brutal"), ItemLibrary.get_affix(&"flammend")]
	var vorbelegt: Array[Affix] = [kopie]
	var uebrig := LootGenerator._ohne_konflikt(pool, vorbelegt)
	_check(not _hat_id(uebrig, &"brutal") and _hat_id(uebrig, &"flammend"),
		"_ohne_konflikt: eine Kopie desselben Affixes (gleiche id) schließt den Affix aus")
	state.free()


# --- Speichern --------------------------------------------------------------------------------

func _test_speichern() -> void:
	print("Speichern: nur gesetzte Felder, Rundweg:")
	var item := _item(&"schwert", 30, [&"flammend", &"robust"], Enums.Rarity.RARE)
	_check(item.to_dict().keys().size() == 5, "ohne Spuren bleibt das Format wie bisher (5 Felder)")
	item.gezielt_id = &"flammend"
	_check(item.to_dict().keys().size() == 6 and item.to_dict()["gezielt"] == "flammend", "gezielt steht nur, wenn gesetzt")
	item.gemacht = true
	var daten := item.to_dict()
	_check(daten.keys().size() == 7 and daten["gemacht"] == true, "gemacht steht nur, wenn gesetzt")
	var zurueck := ItemInstance.from_dict(JSON.parse_string(JSON.stringify(daten)))
	_check(zurueck.gezielt_id == &"flammend" and zurueck.gemacht, "JSON-Rundweg erhält beide Felder")
	var alt := ItemInstance.from_dict({"base_id": "schwert", "affix_ids": ["flammend"], "rarity": 1, "item_level": 3})
	_check(alt.gezielt_id == &"" and not alt.gemacht, "alter Spielstand: kein gezielter Affix, ein Fund")
	var kaputt := ItemInstance.from_dict({"base_id": "schwert", "affix_ids": [], "gezielt": 5, "gemacht": "ja"})
	_check(kaputt != null and kaputt.gezielt_id == &"" and not kaputt.gemacht, "falsche Typen fallen auf die Standardwerte")

	var rng := _rng(21)
	_check(Smith.schmieden(&"nahkampf", 1, 10, &"", rng).gemacht, "Geschmiedetes ist „gemacht“")
	_check(Haendler.ausruestung_kaufen(&"ruestung", 10, rng).gemacht, "Händler-Ausrüstung ist „gemacht“")
	_check(not LootGenerator.roll_item(10, rng).gemacht, "Beute ist ein Fund")

	var state := _zustand()
	state.add_material(&"splitter_3", 7)
	var ziel := _item(&"schwert", 30, [&"flammend"], Enums.Rarity.MAGIC)
	ziel.gezielt_id = &"flammend"
	state.inventory.assign([ziel])
	var neu := _zustand()
	neu.apply_save_dict(JSON.parse_string(JSON.stringify(state.to_save_dict())))
	_check(neu.material_count(&"splitter_3") == 7 and neu.inventory.size() == 1 and neu.inventory[0].gezielt_id == &"flammend",
		"Spielstand-Rundweg: Splitter und gezielter Affix")
	state.free()
	neu.free()


# --- Wirtschaft ---------------------------------------------------------------------------------

## Rechnung zum Gold-Gleichgewicht: Zerlegen und neu Setzen bringt nie Gewinn; Beute-Deckel
## und Auto-Verkauf sind von den neuen Feldern unberührt.
func _test_wirtschaft() -> void:
	print("Wirtschaft (Rechnung):")
	# 1) Je Affix-Seltenheit: Der Wert, den man bekommt, ist höchstens ein Drittel des
	# Werts, den man zahlt — ein Rundweg über beliebige Seltenheiten verliert immer.
	var schlechtester := 1.0
	for r in RAENGE:
		schlechtester = minf(schlechtester, float(Smith.SPLITTER_ERTRAG[r]) / float(Smith.SPLITTER_KOSTEN[r]))
	_check(schlechtester <= 1.0 / 3.0 + 0.0001 and schlechtester > 0.0,
		"Ertrag ÷ Kosten höchstens 1/3 je Seltenheit (größtes Verhältnis %.3f)" % schlechtester)
	var groesstes := 0.0
	for r in RAENGE:
		groesstes = maxf(groesstes, float(Smith.SPLITTER_ERTRAG[r]) / float(Smith.SPLITTER_KOSTEN[r]))
	_check(groesstes < 0.3334, "größtes Ertrag/Kosten-Verhältnis %.3f < 1" % groesstes)

	# 2) Messung über viele Funde: Splitter je Fund und was ein Epic-Affix an Funden kostet.
	var rng := _rng(2026)
	var stufe := 20
	var funde := 6000
	var summe := 0
	var ohne_ertrag := 0
	for i in funde:
		var teil := LootGenerator.roll_item(stufe, rng)
		var ertrag := Smith.zerlege_ertrag(teil)
		summe += ertrag
		ohne_ertrag += 1 if ertrag == 0 else 0
	var je_fund := float(summe) / funde
	var je_affixfund := float(summe) / maxi(1, funde - ohne_ertrag)
	var epic_kosten: int = Smith.SPLITTER_KOSTEN[Enums.Rarity.EPIC]
	print("    Messung Lv %d, %d Funde: %.2f Splitter je Fund, %.2f je Fund mit Affix (%.0f %% ohne Ertrag)"
		% [stufe, funde, je_fund, je_affixfund, 100.0 * ohne_ertrag / funde])
	print("    Ein epischer Affix (16 Splitter) = %.1f Funde mit Affix zerlegt; legendär (25) = %.1f"
		% [epic_kosten / je_affixfund, Smith.SPLITTER_KOSTEN[Enums.Rarity.LEGENDARY] / je_affixfund])
	_check(je_affixfund > 1.5 and je_affixfund < 6.0, "Ertrag je Fund mit Affix liegt bei %.2f (1,5 bis 6)" % je_affixfund)
	# Rundweg: alle Funde zerlegen, daraus so viele gezielte Epic-Affixe kaufen wie möglich.
	var gekauft := summe / epic_kosten
	var zurueck := gekauft * int(Smith.SPLITTER_ERTRAG[Enums.Rarity.EPIC])
	print("    Rundweg: %d Splitter » %d epische Affixe, deren Zerlegewert %d Splitter wäre (%.0f %% des Eingesetzten)"
		% [summe, gekauft, zurueck, 100.0 * zurueck / maxi(1, summe)])
	_check(zurueck * 3 <= summe, "Rundweg Zerlegen » Setzen » Zerlegen behält höchstens ein Drittel")

	# 3) Gold: Zerlegen gibt kein Gold, Setzen kostet Gold; die Funde der Beute-Deckel-Rechnung.
	var normal := Combatant.create("Gegner", StatBlock.new(), false)
	var kaempfe := 3000
	var roh := 0
	var bleibt := 0
	var ueberschuss_gold := 0
	var kampf_gold := 0
	var verzicht := 0
	var splitter := 0
	var deckel_ok := true
	var identisch := true
	for i in kaempfe:
		var loot := LootGenerator.roll_battle_loot([normal, normal, normal] as Array[Combatant], stufe, false, _rng(9000 + i))
		var items: Array[ItemInstance] = loot["items"]
		var gekuerzt := LootGenerator.funde_deckeln(items, int(loot["deckel"]))
		var behalten: Array[ItemInstance] = gekuerzt["items"]
		roh += items.size()
		bleibt += behalten.size()
		ueberschuss_gold += int(gekuerzt["gold"])
		kampf_gold += int(loot["gold"])
		var geschuetzt := 0
		for teil in items:
			geschuetzt += 1 if BeuteFilter.ist_besonders(teil) else 0
		var grenze := int(loot["deckel"]) if geschuetzt < int(loot["deckel"]) else geschuetzt + 1
		deckel_ok = deckel_ok and behalten.size() <= grenze
		for teil in behalten:
			verzicht += LootGenerator.sell_price(teil)
			splitter += Smith.zerlege_ertrag(teil)
		# Die neuen Felder ändern den Deckel nicht.
		var markiert: Array[ItemInstance] = []
		for teil in items:
			var kopie := ItemInstance.from_dict(teil.to_dict())
			kopie.gezielt_id = &"x"
			kopie.gemacht = true
			markiert.append(kopie)
		var gekuerzt_2 := LootGenerator.funde_deckeln(markiert, int(loot["deckel"]))
		identisch = identisch and int(gekuerzt_2["gold"]) == int(gekuerzt["gold"]) \
			and gekuerzt_2["items"].size() == behalten.size()
	print("    Beute-Deckel (Lv %d, 3 Gegner, %d Kämpfe): %.2f Funde gewürfelt, %.2f bleiben, Überschuss %.0f Gold, Kampf-Gold %.0f"
		% [stufe, kaempfe, float(roh) / kaempfe, float(bleibt) / kaempfe, float(ueberschuss_gold) / kaempfe,
		float(kampf_gold) / kaempfe])
	print("    Würde man alles Behaltene zerlegen: %.1f Splitter je Kampf, Verzicht auf %.0f Gold Verkaufswert (%.0f %% des Kampf-Golds)"
		% [float(splitter) / kaempfe, float(verzicht) / kaempfe, 100.0 * verzicht / maxi(1, kampf_gold)])
	_check(deckel_ok, "Beute-Deckel: nie mehr als der Deckel bleibt (2, bei Champion/Gülden/Boss 3; geschützte Teile zählen zuerst)")
	_check(identisch, "„gezielt“ und „gemacht“ ändern den Beute-Deckel nicht")
	_check(ueberschuss_gold > 0 and float(bleibt) / kaempfe <= 2.0, "Überschuss wird weiter zu Gold, im Mittel höchstens 2 Teile bleiben")
	# Auto-Verkauf-Filter unverändert: dieselben Teile treffen, ob gemacht oder nicht.
	var filter := BeuteFilter.normalisieren({"an": true, "seltenheit": [0, 1]})
	var treffer_gleich := true
	for i in 300:
		var teil := LootGenerator.roll_item(stufe, rng)
		var vorher := BeuteFilter.trifft(teil, filter, 20)
		teil.gemacht = true
		teil.gezielt_id = &"x"
		treffer_gleich = treffer_gleich and BeuteFilter.trifft(teil, filter, 20) == vorher
	_check(treffer_gleich, "Auto-Verkauf-Filter: gleiche Treffer mit und ohne die neuen Felder")
	# Kosten in Gold: ein epischer Affix auf Lv 20 gegenüber dem Verkaufswert eines Funds.
	var probe_item := ItemLibrary.make_item(&"schwert", stufe)
	var epic_affix := Affix.new()
	epic_affix.rarity = Enums.Rarity.EPIC
	var epic_gold: int = Smith.setzen_kosten(probe_item, epic_affix)["gold"]
	probe_item.rarity = Enums.Rarity.EPIC
	print("    Gold für einen epischen Affix auf Lv %d: %d (Neuwurf %d, Schmieden %d, Verkauf eines epischen Teils %d)"
		% [stufe, epic_gold, Smith.reroll_cost(probe_item)["gold"], Smith.kosten(&"nahkampf", 1, stufe)["gold"],
		LootGenerator.sell_price(probe_item)])
	_check(epic_gold > LootGenerator.sell_price(probe_item) and epic_gold > int(Smith.reroll_cost(probe_item)["gold"]),
		"Setzen kostet mehr Gold als ein Neuwurf und als der Verkauf eines Teils derselben Seltenheit")


# --- Reiter und Fenster --------------------------------------------------------------------------

func _knoepfe(wurzel: Node, anfaenge: Array) -> Array[Button]:
	var liste: Array[Button] = []
	for knoten in wurzel.find_children("*", "Button", true, false):
		var knopf := knoten as Button
		if knopf.is_queued_for_deletion() or not knopf.is_visible_in_tree():
			continue
		for text in anfaenge:
			if knopf.text.begins_with(text):
				liste.append(knopf)
				break
	return liste


func _scroll_vorfahr(c: Node) -> ScrollContainer:
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null


## Bedienelemente, die (samt ihrer Scroll-Liste) aus dem Bild ragen.
func _ausserhalb(wurzel: Node) -> Array[String]:
	var bild := root.get_visible_rect().grow(1.0)
	var fehler: Array[String] = []
	for knoten in wurzel.find_children("*", "Control", true, false):
		var c := knoten as Control
		if not (c is BaseButton or c is Label) or not c.is_visible_in_tree() or c.is_queued_for_deletion():
			continue
		if c.size.x < 2.0 or c.size.y < 2.0:
			continue
		var scroll := _scroll_vorfahr(c)
		var r := scroll.get_global_rect() if scroll != null else c.get_global_rect()
		if not bild.encloses(r):
			var text := ""
			if c is Button:
				text = (c as Button).text
			elif c is Label:
				text = (c as Label).text
			fehler.append("%s '%s' %s" % [c.get_class(), text.left(30), r])
	return fehler


## Liegt das Bedienelement ganz im sichtbaren Teil seiner Scroll-Liste?
func _im_blick(c: Node) -> bool:
	var control := c as Control
	if control == null:
		return false
	var scroll := _scroll_vorfahr(control)
	if scroll == null:
		return true
	return scroll.get_global_rect().grow(1.0).encloses(control.get_global_rect())


func _vorbereiten(gs: Node) -> Array[ItemInstance]:
	gs.party.assign(TestContent.make_party())
	gs.gold = 1000000
	gs.materials.clear()
	gs.add_material(&"splitter_5", 500)
	var liste: Array[ItemInstance] = [
		_item(&"schwert", 20, [&"grausam"]),                                          # +2 magisch
		_item(&"schwert", 20, [&"gehaertet"]),                                        # +2 magisch
		_item(&"schwert", 20, [&"flammend", &"brutal"], Enums.Rarity.RARE),           # +4
		_item(&"schwert", 20, [&"geweiht", &"flammend", &"robust"], Enums.Rarity.EPIC),  # +7 episch
		_item(&"ruestung_schwer", 60, [&"robust", &"boss_golem_panzer"], Enums.Rarity.EPIC),  # +9 besonders
		_item(&"schwert", 20, [], Enums.Rarity.COMMON),                               # grau
	]
	var gemacht := _item(&"schwert", 20, [&"grausam", &"flammend"], Enums.Rarity.RARE)
	gemacht.gemacht = true
	liste.append(gemacht)
	gs.inventory.assign(liste)
	gs.beute_warteliste.clear()
	return liste


func _test_reiter(gs: Node, sprache: String) -> void:
	print("Schmiede, Reiter Zerlegen und Affix setzen (%s):" % sprache)
	var einst: Node = root.get_node(^"Settings")
	var filter_vorher: Variant = einst.beute_filter
	einst.beute_filter = BeuteFilter.standard()
	var liste := _vorbereiten(gs)
	var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
	root.add_child(schmiede)
	await _bilder(3)
	_check(schmiede._tabs.size() == Smith.KATEGORIEN.size() + 3 and schmiede._tab_leiste is HFlowContainer
		and schmiede._tabs.has(&"zerlegen") and schmiede._tabs.has(&"affix_setzen"),
		"%d Reiter, die Leiste bricht um" % schmiede._tabs.size())

	# --- Zerlegen ---
	schmiede._tabs[&"zerlegen"].pressed.emit()
	await _bilder(3)
	var zeilen := _knoepfe(schmiede, [Loc.pick("Zerlegen (+", "Dismantle (+")])
	_check(zeilen.size() == 5, "Zerlegen: fünf Zeilen (Graues und Gemachtes fehlen), %d" % zeilen.size())
	var raus := _ausserhalb(schmiede)
	_check(raus.is_empty(), "Zerlegen: alles im Bild %s" % [raus.slice(0, 3)])
	var magisch: Array[Button] = []
	for k in zeilen:
		if k.text.contains("+2)"):
			magisch.append(k)
	_check(magisch.size() == 2, "zwei magische Zeilen (+2)")
	var inventar_vorher: int = gs.inventory.size()
	var knopf: Button = magisch[0]
	knopf.grab_focus()
	knopf.pressed.emit()
	await _bilder(3)
	_check(gs.inventory.size() == inventar_vorher - 1 and gs.material_count(&"splitter_2") == 2,
		"Magisches: ein Druck zerlegt (Item-Level 20 = Stufe 2: 2 Splitter)")
	var fokus := root.gui_get_focus_owner()
	_check(fokus is Button and not (fokus as Button).disabled and schmiede.is_ancestor_of(fokus),
		"nach dem Neuaufbau liegt der Fokus auf einem Knopf der Schmiede (%s)" % [fokus.get_class() if fokus != null else "-"])
	# Episch und besondere Teile: erst der zweite Druck.
	for ziel_text in ["+7)", "+9)"]:
		var zeile: Button = null
		for k in _knoepfe(schmiede, [Loc.pick("Zerlegen (+", "Dismantle (+")]):
			if k.text.contains(ziel_text):
				zeile = k
		_check(zeile != null, "Zeile %s da" % ziel_text)
		if zeile == null:
			continue
		var vorher: int = gs.inventory.size()
		zeile.pressed.emit()
		await _bilder(3)
		var frage: Array[Button] = _knoepfe(schmiede, [Loc.pick("Wirklich? (", "Really? (")])
		_check(gs.inventory.size() == vorher and frage.size() == 1, "%s: der erste Druck fragt nur nach" % ziel_text)
		if frage.size() == 1:
			if ziel_text == "+7)":
				# Doppelklick: ein Druck gleich nach der Rückfrage zählt nicht.
				frage[0].pressed.emit()
				await _bilder(3)
				_check(gs.inventory.size() == vorher, "%s: ein Druck sofort nach der Rückfrage zerlegt nichts" % ziel_text)
				frage = _knoepfe(schmiede, [Loc.pick("Wirklich? (", "Really? (")])
			await _warte_frage()
			if frage.size() == 1:
				frage[0].pressed.emit()
			await _bilder(3)
			_check(gs.inventory.size() == vorher - 1, "%s: der zweite Druck zerlegt" % ziel_text)
	_check(gs.material_count(&"splitter_2") == 2 + 7 and gs.material_count(&"splitter_4") == 9,
		"Splitter nach Stufen: Level 20 » Stufe 2, Level 60 » Stufe 4 (Boss-Affix 8 + 1)")

	# Sammelknopf: schützt besondere Teile, gezielt gesetzte Affixe und die Behalten-Liste des
	# Auto-Verkaufs (auch bei ausgeschaltetem Auto-Verkauf).
	var m1 := _item(&"schwert", 20, [&"gesegnet"])             # frei (magischer Affix: +2)
	var m2 := _item(&"schwert", 20, [&"gehaertet"])            # Behalten: Rüstung
	var m3 := _item(&"ruestung_schwer", 60, [&"boss_golem_panzer"])  # besonders
	var m4 := _item(&"schwert", 20, [&"grausam"])              # frei
	var m5 := _item(&"ruestung_schwer", 60, [&"robust", &"wandel_bedacht"], Enums.Rarity.RARE)  # besonders (Wandel)
	var m6 := _item(&"schwert", 20, [&"brutal"])               # gezielt gesetzt
	m6.gezielt_id = &"brutal"
	gs.inventory.assign([m1, m2, m3, m4, m5, m6])
	for schalter in [true, false]:
		einst.beute_filter = BeuteFilter.normalisieren({"an": schalter, "seltenheit": [], "werte": ["ruestung"]})
		gs.inventory.assign([m1, m2, m3, m4, m5, m6])
		schmiede._fragt = ""
		schmiede._refresh()
		await _bilder(3)
		var sammel := _knoepfe(schmiede, [Loc.pick("Alle magischen Teile zerlegen (", "Dismantle all magic items (")])
		_check(sammel.size() == 1 and not sammel[0].disabled and sammel[0].text.contains("2 ")
			and sammel[0].text.contains("+4"), "Sammelknopf (Auto-Verkauf %s) nennt 2 Teile und +4 Splitter" % schalter)
		var seltene := _knoepfe(schmiede, [Loc.pick("Alle seltenen Teile zerlegen (", "Dismantle all rare items (")])
		_check(seltene.size() == 1 and seltene[0].disabled, "„seltenen Teile“: das Wandel-Teil ist besonders, nichts zu nehmen")
		if sammel.size() == 1 and schalter:
			sammel[0].pressed.emit()
			await _bilder(3)
			_check(gs.inventory.size() == 6 and not _knoepfe(schmiede, [Loc.pick("Wirklich ", "Really ")]).is_empty(),
				"Sammelknopf: der erste Druck fragt nur nach")
			# Doppelklick: sofort ein zweiter Druck zählt nicht.
			_knoepfe(schmiede, [Loc.pick("Wirklich ", "Really ")])[0].pressed.emit()
			await _bilder(3)
			_check(gs.inventory.size() == 6, "Sammelknopf: ein Druck sofort nach der Rückfrage zerlegt nichts")
			await _warte_frage()
			_knoepfe(schmiede, [Loc.pick("Wirklich ", "Really ")])[0].pressed.emit()
			await _bilder(3)
			_check(gs.inventory.size() == 4 and gs.inventory.has(m2) and gs.inventory.has(m3) and gs.inventory.has(m5)
				and gs.inventory.has(m6),
				"Sammelknopf nimmt nur freie Teile; Behalten-Liste, Boss-, Wandel-Affix und gezielter Affix bleiben")
	# Einzelzeile eines gezielt gesetzten Teils: immer erst die Rückfrage.
	gs.inventory.assign([m6])
	schmiede._fragt = ""
	schmiede._refresh()
	await _bilder(3)
	var gezielt_zeile := _knoepfe(schmiede, [Loc.pick("Zerlegen (+", "Dismantle (+")])
	_check(gezielt_zeile.size() == 1, "gezielt gesetztes Teil steht als Zeile in der Liste")
	if gezielt_zeile.size() == 1:
		gezielt_zeile[0].pressed.emit()
		await _bilder(3)
		_check(gs.inventory.size() == 1 and _knoepfe(schmiede, [Loc.pick("Wirklich? (", "Really? (")]).size() == 1,
			"gezielt gesetztes Teil: der erste Druck fragt nur nach")
	einst.beute_filter = BeuteFilter.standard()

	# --- Affix setzen ---
	var ziel := _item(&"schwert", 20, [&"flammend", &"robust", &"abwehr"], Enums.Rarity.EPIC)
	var boss := _item(&"ruestung_schwer", 20, [&"robust", &"boss_golem_panzer"], Enums.Rarity.EPIC)
	gs.inventory.assign([ziel, boss])
	schmiede._setzen_item = null
	schmiede._tabs[&"affix_setzen"].pressed.emit()
	await _bilder(3)
	_check(schmiede._setzen_item == ziel and schmiede._setzen_stelle == 0 and schmiede._wahl_knopf != null,
		"Affix setzen: erstes Ziel gewählt, erste ersetzbare Stelle, Knopf „Affix wählen“")
	raus = _ausserhalb(schmiede)
	_check(raus.is_empty(), "Affix setzen: alles im Bild %s" % [raus.slice(0, 3)])
	# Boss-Item: der Boss-Affix ist gesperrt.
	schmiede._setzen_item = boss
	schmiede._setzen_stelle = -1
	schmiede._refresh()
	await _bilder(3)
	var gesperrt := 0
	for k in schmiede.find_children("*", "Button", true, false):
		var knopf_gesperrt := k as Button
		if not knopf_gesperrt.is_queued_for_deletion() and knopf_gesperrt.disabled \
				and knopf_gesperrt.text.contains(Loc.pick("nicht ersetzbar", "cannot be replaced")):
			gesperrt += 1
	_check(gesperrt == 1, "Boss-Affix: Knopf gesperrt, mit dem Vermerk „nicht ersetzbar“ (%d)" % gesperrt)
	schmiede._setzen_item = ziel
	schmiede._setzen_stelle = 1
	schmiede._refresh()
	await _bilder(3)

	# Fenster
	schmiede._wahl_knopf.pressed.emit()
	await _bilder(4)
	var fenster: CanvasLayer = _fenster_klasse.offenes(schmiede)
	_check(fenster != null, "der Knopf öffnet das Auswahlfenster")
	if fenster == null:
		schmiede.queue_free()
		await _bilder(2)
		return
	await _bilder(4)
	var alle := _knoepfe(fenster, [""])
	var erwartet := Smith.setzbare_affixe(ziel, 1).size()
	_check(alle.size() == erwartet + 5 + 1, "Fenster: %d Zeilen + 5 Filter + Abbrechen (%d Knöpfe)" % [erwartet, alle.size()])
	fokus = root.gui_get_focus_owner()
	_check(fokus is Button and fenster.is_ancestor_of(fokus) and not (fokus as Button).disabled,
		"Fokus liegt im Fenster auf einem bedienbaren Knopf (WASD + E)")
	_check(_im_blick(fokus), "die fokussierte erste Zeile liegt vollständig im sichtbaren Teil der Liste")
	raus = _ausserhalb(fenster)
	_check(raus.is_empty(), "Fenster: alles im Bild %s" % [raus.slice(0, 3)])
	# Filter „Skills“.
	var skill_knopf := _knoepfe(fenster, [Loc.pick("Skills (", "Skills (")])
	_check(skill_knopf.size() == 1, "Filterknopf Skills da")
	if skill_knopf.size() == 1:
		skill_knopf[0].button_pressed = true
		await _bilder(2)
		var skill_anzahl := 0
		for affix in Smith.setzbare_affixe(ziel, 1):
			skill_anzahl += 1 if Smith.affix_gruppe(affix) == &"skill" else 0
		var sichtbar := 0
		for k in _knoepfe(fenster, [""]):
			if k.toggle_mode or k.text.begins_with(Loc.pick("Abbrechen", "Cancel")):
				continue
			sichtbar += 1
		_check(sichtbar == skill_anzahl and skill_anzahl > 0, "Filter Skills zeigt nur die %d Skill-Zeilen" % skill_anzahl)
		await _bilder(4)
		var erste_zeile: Button = null
		for k in _knoepfe(fenster, [""]):
			if not k.toggle_mode and not k.text.begins_with(Loc.pick("Abbrechen", "Cancel")):
				erste_zeile = k
				break
		var liste_scroll := _scroll_vorfahr(erste_zeile) if erste_zeile != null else null
		_check(liste_scroll != null and liste_scroll.scroll_vertical == 0 and _im_blick(erste_zeile),
			"nach dem Filtern beginnt die Liste oben, die erste Zeile ist zu sehen")
		_knoepfe(fenster, [Loc.pick("Alle (", "All (")])[0].button_pressed = true
		await _bilder(2)
	# Esc schließt; der Fokus bleibt in der Schmiede.
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	var waechter: Node = null
	for kind in fenster.get_children():
		if kind.get_script() == _bildschirm.EscWaechter:
			waechter = kind
	_check(waechter != null, "das Fenster hat einen Esc-Wächter")
	if waechter != null:
		waechter._unhandled_input(esc)
	await _bilder(4)
	_check(_fenster_klasse.offenes(schmiede) == null, "Esc schließt das Fenster")
	_check(_fokus_ok(schmiede), "nach Esc liegt der Fokus auf einem Knopf der Schmiede")
	_check(ziel.gezielt_id == &"", "Esc ändert nichts")

	# Setzen mit zwei Drücken.
	var gold_vorher: int = gs.gold
	var splitter_vorher := Smith.splitter_vorrat(gs, 1)
	schmiede._wahl_knopf.pressed.emit()
	await _bilder(4)
	fenster = _fenster_klasse.offenes(schmiede)
	fokus = root.gui_get_focus_owner()
	_check(fenster != null and fokus is Button and fenster.is_ancestor_of(fokus), "Fenster wieder offen, Fokus auf der ersten Zeile")
	if fenster != null and fokus is Button:
		var erste: Button = fokus
		var erster_text := erste.text
		erste.pressed.emit()
		await _bilder(4)
		_check(ziel.gezielt_id == &"" and erste.text.begins_with(Loc.pick("Wirklich setzen?", "Really set?")),
			"erster Druck fragt nur nach")
		_check(_im_blick(erste), "die Rückfrage steht vollständig im sichtbaren Teil der Liste")
		# Doppelklick: ein Druck sofort nach der Rückfrage setzt nichts.
		erste.pressed.emit()
		await _bilder(4)
		_check(_fenster_klasse.offenes(schmiede) != null and ziel.gezielt_id == &"",
			"Fenster: ein Druck sofort nach der Rückfrage setzt nichts")
		await _warte_frage()
		erste.pressed.emit()
		await _bilder(4)
		_check(_fenster_klasse.offenes(schmiede) == null and ziel.gezielt_id != &"" and ziel.affixes[1].id == ziel.gezielt_id,
			"zweiter Druck setzt den Affix an Stelle 1 und schließt das Fenster (%s)" % erster_text.left(30))
		_check(gs.gold < gold_vorher and Smith.splitter_vorrat(gs, 1) < splitter_vorher, "Gold und Splitter sind bezahlt")
		_check(schmiede._ergebnis == ziel and schmiede._ergebnis_text.begins_with(Loc.pick("Gesetzt", "Set")),
			"die Schmiede zeigt das Ergebnis")
		_check(_fokus_ok(schmiede), "nach dem Setzen liegt der Fokus auf einem Knopf der Schmiede")
		_check(schmiede._setzen_item != ziel, "das fertige Item ist kein Ziel mehr")
		# Eine neue Wahl räumt das Ergebnis weg: die Tafel zeigt wieder den gewählten Gegenstand.
		var auswahl_liste: Array = schmiede._links.find_children("*", "OptionButton", true, false)
		if auswahl_liste.size() == 1 and (auswahl_liste[0] as OptionButton).item_count >= 1:
			(auswahl_liste[0] as OptionButton).item_selected.emit(0)
			await _bilder(3)
			_check(schmiede._ergebnis == null, "eine neue Wahl des Gegenstands löscht das Ergebnis der Tafel")
	einst.beute_filter = filter_vorher
	schmiede.queue_free()
	await _bilder(2)
	_check(liste.size() > 0, "Probe-Items vorhanden")


## Schließt das Fenster über seinen Esc-Wächter.
func _esc(fenster: CanvasLayer) -> void:
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	for kind in fenster.get_children():
		if kind.get_script() == _bildschirm.EscWaechter:
			kind._unhandled_input(esc)


## Mit nur EINEM Ziel: nach dem Setzen (das letzte Ziel ist weg) und nach Esc muss ein Knopf
## der Schmiede den Fokus haben (Prüfung 2026-12-21: sonst war der Fokus weg).
func _test_ein_ziel(gs: Node, sprache: String) -> void:
	print("Affix setzen mit nur einem Ziel: Fokus (%s):" % sprache)
	var einst: Node = root.get_node(^"Settings")
	var filter_vorher: Variant = einst.beute_filter
	einst.beute_filter = BeuteFilter.standard()
	gs.party.assign(TestContent.make_party())
	gs.gold = 1000000
	gs.materials.clear()
	gs.add_material(&"splitter_5", 500)
	var ziel := _item(&"schwert", 20, [&"flammend", &"robust"], Enums.Rarity.RARE)
	var kein_ziel := _item(&"ruestung_schwer", 20, [&"boss_golem_panzer"], Enums.Rarity.MAGIC)
	gs.inventory.assign([ziel, kein_ziel])
	gs.beute_warteliste.clear()
	var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
	root.add_child(schmiede)
	await _bilder(3)
	schmiede._tabs[&"affix_setzen"].pressed.emit()
	await _bilder(3)
	_check(schmiede._setzen_item == ziel and schmiede._wahl_knopf != null, "genau ein Ziel, „Affix wählen“ da")
	# Esc schließt: der Fokus kehrt auf „Affix wählen“ zurück.
	schmiede._wahl_knopf.pressed.emit()
	await _bilder(5)
	var fenster: CanvasLayer = _fenster_klasse.offenes(schmiede)
	_check(fenster != null, "Fenster offen")
	if fenster == null:
		schmiede.queue_free()
		await _bilder(2)
		return
	_esc(fenster)
	await _bilder(5)
	_check(_fokus_ok(schmiede) and root.gui_get_focus_owner() == schmiede._wahl_knopf,
		"ein Ziel, Esc: der Fokus liegt wieder auf „Affix wählen“")
	# Setzen: danach gibt es kein Ziel mehr.
	schmiede._wahl_knopf.pressed.emit()
	await _bilder(5)
	fenster = _fenster_klasse.offenes(schmiede)
	var erste := root.gui_get_focus_owner()
	_check(fenster != null and erste is Button and fenster.is_ancestor_of(erste), "Fenster wieder offen, Fokus auf der ersten Zeile")
	if fenster != null and erste is Button:
		(erste as Button).pressed.emit()
		await _warte_frage()
		(erste as Button).pressed.emit()
		await _bilder(6)
		_check(_fenster_klasse.offenes(schmiede) == null and ziel.gezielt_id != &"", "gesetzt, Fenster zu")
		_check(schmiede._setzen_item == null and schmiede._wahl_knopf == null,
			"kein weiteres Ziel: der Reiter zeigt nur den Hinweis")
		_check(_fokus_ok(schmiede), "letztes Ziel gesetzt: ein Knopf der Schmiede hat den Fokus (%s)"
			% [root.gui_get_focus_owner()])
		# Der Fokus trägt weiter: ein Tastendruck (E) löst den fokussierten Knopf aus, nicht ins Leere.
		var fokus_knopf := root.gui_get_focus_owner() as Button
		_check(fokus_knopf != null and not fokus_knopf.disabled, "der fokussierte Knopf ist bedienbar")
	einst.beute_filter = filter_vorher
	schmiede.queue_free()
	await _bilder(2)


## „Neu würfeln“: ohne etwas zu würfeln (nur der gezielte Affix) ist der Knopf gesperrt und
## nimmt weder Gold noch Kristall; der gezielte Affix trägt eine Marke; eine neue Wahl räumt
## das Ergebnis weg.
func _test_neu_wuerfeln(gs: Node, sprache: String) -> void:
	print("Neu würfeln: Sperre, Marke, Hinweis (%s):" % sprache)
	gs.party.assign(TestContent.make_party())
	gs.gold = 100000
	gs.materials.clear()
	for s in range(1, 6):
		gs.add_material(MaterialLibrary.werkstoff(&"kristall", s), 5)
	var nur_gezielt := _item(&"schwert", 20, [&"flammend"], Enums.Rarity.MAGIC)
	nur_gezielt.gezielt_id = &"flammend"
	var normal := _item(&"schwert", 20, [&"robust", &"abwehr"], Enums.Rarity.RARE)
	gs.inventory.assign([nur_gezielt])
	gs.beute_warteliste.clear()
	var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
	root.add_child(schmiede)
	await _bilder(3)
	schmiede._tabs[&"neu_wuerfeln"].pressed.emit()
	await _bilder(3)
	var gesperrt := _knoepfe(schmiede, [Loc.pick("Nichts neu zu würfeln", "Nothing to reroll")])
	_check(gesperrt.size() == 1 and gesperrt[0].disabled,
		"nur der gezielte Affix: Knopf gesperrt, mit sachlichem Grund im Text")
	var marke := false
	var hinweis := false
	for l in schmiede._links.find_children("*", "Label", true, false):
		var text := (l as Label).text
		marke = marke or text.begins_with(Loc.pick("Gezielt gesetzt (bleibt)", "Targeted (stays)"))
		hinweis = hinweis or text.contains(Loc.pick("Ein gezielt gesetzter Affix und ein Boss-Affix bleiben",
			"A targeted affix and a boss affix stay"))
	_check(marke, "der gezielt gesetzte Affix trägt eine Marke („bleibt“)")
	_check(hinweis, "der Hinweistext nennt, dass der gezielte Affix bleibt")
	var gold_vorher: int = gs.gold
	var affixe_vorher := nur_gezielt.affixes.duplicate()
	if gesperrt.size() == 1:
		gesperrt[0].pressed.emit()  # auch ein erzwungenes Signal darf nichts bezahlen
		await _bilder(2)
	_check(gs.gold == gold_vorher and nur_gezielt.affixes == affixe_vorher and gs.material_count(
		MaterialLibrary.werkstoff(&"kristall", 2)) == 5, "nichts bezahlt, nichts verändert")
	# Mit einem Teil, das etwas zu würfeln hat: Knopf frei, Ergebnis wird von einer neuen Wahl gelöscht.
	gs.inventory.assign([normal, nur_gezielt])
	schmiede._reroll_item = normal
	schmiede._refresh()
	await _bilder(3)
	var frei := _knoepfe(schmiede, [Loc.pick("Neu würfeln  —", "Reroll  —")])
	_check(frei.size() == 1 and not frei[0].disabled, "ein Teil mit etwas zu würfeln: Knopf frei")
	if frei.size() == 1:
		frei[0].pressed.emit()
		await _bilder(3)
		_check(schmiede._ergebnis == normal and gs.gold < gold_vorher, "gewürfelt und bezahlt, Ergebnis gemerkt")
		var auswahl: Array = schmiede._links.find_children("*", "OptionButton", true, false)
		if auswahl.size() == 1:
			(auswahl[0] as OptionButton).item_selected.emit(1)
			await _bilder(3)
			_check(schmiede._ergebnis == null and schmiede._reroll_item == nur_gezielt,
				"eine neue Wahl löscht das Ergebnis der Tafel")
	schmiede.queue_free()
	await _bilder(2)


## Dieselben Bilder bei Oberfläche 1,3: nichts darf aus dem Bild ragen.
func _test_layout(gs: Node) -> void:
	print("Schmiede bei Oberfläche 1,3:")
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		ItemLibrary.reset_cache()
		_vorbereiten(gs)
		var ziel := _item(&"schwert", 20, [&"flammend", &"robust", &"abwehr"], Enums.Rarity.EPIC)
		gs.inventory.append(ziel)
		var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
		root.add_child(schmiede)
		await _bilder(3)
		for reiter in [&"zerlegen", &"affix_setzen"]:
			schmiede._tabs[reiter].pressed.emit()
			await _bilder(3)
			var raus := _ausserhalb(schmiede)
			_check(raus.is_empty(), "%s %s bei 1,3: alles im Bild %s" % [sprache, reiter, raus.slice(0, 3)])
		schmiede._setzen_item = ziel
		schmiede._setzen_stelle = 1
		schmiede._refresh()
		await _bilder(3)
		schmiede._wahl_knopf.pressed.emit()
		await _bilder(4)
		var fenster: CanvasLayer = _fenster_klasse.offenes(schmiede)
		_check(fenster != null, "%s: Fenster bei 1,3 offen" % sprache)
		if fenster != null:
			var raus := _ausserhalb(fenster)
			_check(raus.is_empty(), "%s: Fenster bei 1,3 im Bild %s" % [sprache, raus.slice(0, 3)])
		schmiede.queue_free()
		await _bilder(2)
