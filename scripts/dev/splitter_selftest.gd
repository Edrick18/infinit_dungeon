extends SceneTree
## Headless-Selbsttest für die Affix-Splitter der Schmiede: fünf Splitter-Stufen
## (Material), Ertrag je Affix beim Zerlegen, Kosten und Grenzen beim gezielten
## Setzen (höchstens ein gezielter Affix je Item, Boss-Affixe und Regelbrecher
## bleiben), Neuwürfeln, Speichern, die Rechnung zum Gold-Gleichgewicht, dazu die
## Reiter „Zerlegen“ und „Affix setzen“ und das Auswahlfenster (WASD + E, Esc,
## Fokus nach dem Neuaufbau, alles im Bild bei 100 % und 130 %). Dazu das
## Nachschmieden (Ziel-Level, Preis, keine Gewinne, Splitter der Ursprungsstufe) und
## das Prägen mit Boss-Essenzen samt ihren beiden Reitern.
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
	_test_neuwurf_kristalle()
	_test_speichern()
	_test_wirtschaft()
	_test_heben()
	_test_heben_preise()
	_test_umweg()
	_test_unlesbare_teile()
	_test_heben_kein_gewinn()
	_test_essenzen()
	_test_praegen()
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
			await _test_reiter_heben(gs, sprache)
			await _test_reiter_praegen(gs, sprache)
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
	var neuwurf_gold: int = Smith.reroll_gold(ziel)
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
		and int(kosten["gold"]) == int(Smith.reroll_gold(ziel)) * 3, "selten: 10 Splitter ab Stufe 3, Neuwurf-Gold × 3")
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
		% [stufe, epic_gold, Smith.reroll_gold(probe_item), Smith.kosten(&"nahkampf", 1, stufe)["gold"],
		LootGenerator.sell_price(probe_item)])
	_check(epic_gold > LootGenerator.sell_price(probe_item) and epic_gold > int(Smith.reroll_gold(probe_item)),
		"Setzen kostet mehr Gold als ein Neuwurf und als der Verkauf eines Teils derselben Seltenheit")


# --- Nachschmieden ------------------------------------------------------------------------------

## Spielstand mit einer Party auf diesen Leveln, viel Gold und je 50 Werkstoffen.
func _schmiede_stand(level: Array) -> Node:
	var state := _zustand()
	var party: Array[Combatant] = []
	for i in level.size():
		var held := HeroLibrary.create_hero("Held %d" % i, &"krieger")
		held.level = level[i]
		party.append(held)
	state.party = party
	state.gold = 1000000000
	for id in MaterialLibrary.MATERIALS:
		state.add_material(id, 50)
	return state


## Alles, was eine Hebung nicht ändern darf, als Text.
func _bleibendes(item: ItemInstance) -> String:
	var daten := item.to_dict()
	for feld in ["item_level", "hebungen", "herkunft"]:
		daten.erase(feld)
	return JSON.stringify(daten)


func _test_heben() -> void:
	print("Nachschmieden: Ziel-Level, was bleibt und was wächst, Grenzen:")
	var state := _schmiede_stand([30, 35, 36])
	_check(Smith.hebe_ziel(state) == 34 and Smith.hebe_ziel(state) == state.average_party_level(),
		"Ziel ist das durchschnittliche Party-Level (30, 35, 36: 34)")
	# Ein Teil mit allem, was es gibt.
	var teil := _item(&"ruestung_schwer", 10, [&"robust", &"wandel_bedacht", &"baumeister", &"boss_golem_haut"],
		Enums.Rarity.LEGENDARY)
	teil.affix_rolls.assign([1.33, 1.17, 1.0, 1.6])
	teil.gezielt_id = &"robust"
	teil.gemacht = true
	state.inventory.assign([teil])
	var vorher := _bleibendes(teil)
	var name_vorher := teil.get_display_name()
	var ruestung_vorher := teil.get_total_armor()
	var vorschau := Smith.gehoben(teil, 34)
	_check(teil.item_level == 10 and teil.hebungen == 0, "die Vorschau ändert das Teil nicht")
	_check(Smith.heben(state, teil) == &"" and teil.item_level == 34, "gehoben auf Level 34")
	_check(_bleibendes(teil) == vorher and teil.get_display_name() == name_vorher,
		"Basis, Seltenheit, Affixe samt Güte, Boss-Affix, Regelbrecher, Wandel, gezielter Affix und Name bleiben")
	_check(vorschau.to_dict() == teil.to_dict(), "die Vorschau zeigt genau das Ergebnis")
	var frisch := ItemInstance.from_dict(teil.to_dict().merged({"item_level": 34}, true))
	frisch.hebungen = 0
	frisch.herkunft_level = 0
	_check(teil.get_total_armor() == frisch.get_total_armor() and teil.get_total_armor() > ruestung_vorher
		and teil.affix_wert(0) == frisch.affix_wert(0) and ItemInfo.werte(teil) == ItemInfo.werte(frisch),
		"Werte wie bei einem gleich guten Teil auf Level 34 (Rüstung %d » %d)" % [ruestung_vorher, teil.get_total_armor()])
	_check(teil.hebungen == 3 and teil.herkunft_level == 10 and teil.ursprungs_level() == 10, "24 Level: Zähler 3, Ursprung Level 10")
	# Um 0 Level und nach unten: gesperrt, nichts wird bezahlt.
	var gold: int = state.gold
	var hoch := _item(&"schwert", 40, [&"flammend"])
	state.inventory.append(hoch)
	_check(Smith.heben(state, teil) == Smith.GRUND_LEVEL and teil.hebungen == 3 and state.gold == gold,
		"ein Teil auf dem Party-Level lässt sich nicht heben (0 Level), nichts wird bezahlt")
	_check(Smith.heben(state, hoch) == Smith.GRUND_LEVEL and hoch.item_level == 40 and hoch.hebungen == 0,
		"ein Teil über dem Party-Level wird nicht gesenkt")
	# Zweite Hebung: der Ursprung bleibt das erste Level.
	for held: Combatant in state.party:
		held.level = 50
	_check(Smith.heben(state, teil) == &"" and teil.item_level == 50 and teil.hebungen == 5 and teil.ursprungs_level() == 10,
		"weiter auf Level 50 (16 Level): Zähler 5, der Ursprung bleibt Level 10")
	state.free()

	# Angelegte Teile: eigene Helden, zweiter Waffensatz, Bank. HP und MP folgen.
	state = _schmiede_stand([30, 30])
	var held: Combatant = state.party[0]
	var bank := HeroLibrary.create_hero("Bank", &"krieger")
	state.reserve = [bank] as Array[Combatant]
	var amulett := _item(&"amulett", 5, [])
	held.equipment[Enums.EquipSlot.AMULET] = amulett
	held.recompute_derived()
	held.hp = held.max_hp
	var hp_vorher := held.max_hp
	var mp_vorher := held.max_mp
	var zweitwaffe := _item(&"axt", 5, [])
	held.weapon_set_b[Enums.EquipSlot.WEAPON] = zweitwaffe
	var bankteil := _item(&"axt", 5, [])
	bank.equipment[Enums.EquipSlot.WEAPON] = bankteil
	_check(Smith.heben(state, amulett) == &"" and held.max_hp > hp_vorher and held.max_mp > mp_vorher and held.hp == hp_vorher
		and Smith.traeger(state, amulett) == held, "angelegtes Amulett: Max-HP %d » %d folgen sofort" % [hp_vorher, held.max_hp])
	_check(Smith.heben(state, zweitwaffe) == &"" and Smith.heben(state, bankteil) == &"", "zweiter Waffensatz und Bank zählen")
	var fremd := _item(&"axt", 5, [])
	var wartend := _item(&"axt", 5, [])
	state.beute_warteliste.assign([wartend])
	_check(Smith.heben(state, fremd) == Smith.GRUND_BESITZ and Smith.heben(state, wartend) == Smith.GRUND_BESITZ
		and Smith.heben(state, null) == Smith.GRUND_BESITZ, "Fremdes, Wartendes und nichts lassen sich nicht heben")
	# Koop: Ein Gast mit hohem Level hebt das Ziel nicht, seine Teile gehören nicht dazu.
	var gast := HeroLibrary.create_hero("Gast", &"krieger")
	gast.level = 90
	gast.set_meta(&"guest_peer", 7)
	var gastteil := _item(&"axt", 5, [])
	gast.equipment[Enums.EquipSlot.WEAPON] = gastteil
	state.party.append(gast)
	_check(state.average_party_level() == 50 and Smith.hebe_ziel(state) == 30, "Gast mit Level 90: das Ziel bleibt Level 30")
	_check(Smith.heben(state, gastteil) == Smith.GRUND_BESITZ and not Smith.eigene_teile(state).has(gastteil),
		"die Ausrüstung eines Gasts lässt sich nicht heben")
	gast.level = 3
	_check(Smith.hebe_ziel(state) == state.average_party_level() and Smith.hebe_ziel(state) == 21,
		"nie über das durchschnittliche Party-Level (30, 30, 3: 21)")
	state.free()


func _test_heben_preise() -> void:
	print("Nachschmieden: Preis:")
	# Party-Level und Gegnerstufe der Ebenen, auf denen es gemessen wurde.
	var daneben := []
	for paar in [[1, 1], [3, 3], [9, 7], [16, 14], [25, 22], [34, 29], [47, 42], [58, 53], [68, 63]]:
		if absi(Smith.stufe_fuer_party(paar[0]) - int(paar[1])) > 1:
			daneben.append(paar)
	_check(daneben.is_empty(), "übliche Gegnerstufe einer Party: wie gemessen, höchstens eine Stufe daneben %s" % [daneben])
	var teil := _item(&"schwert", 26, [&"flammend"])
	var stufe := Smith.stufe_fuer_party(34)
	var preise := []
	for n in 4:
		teil.hebungen = n
		preise.append(int(Smith.heben_kosten(teil, 34)["gold"]))
	_check(preise[0] == LootGenerator.kampf_preis(2.0, stufe) and preise[1] == LootGenerator.kampf_preis(3.0, stufe)
		and preise[2] == LootGenerator.kampf_preis(4.5, stufe) and preise[3] == LootGenerator.kampf_preis(6.75, stufe),
		"2 Kämpfe, jede weitere Hebung desselben Teils × 1,5: %s" % [preise])
	teil.hebungen = 0
	_check(Smith.heben_kosten(teil, 34)["materials"] == {&"mithrilerz": 1} and Smith.heben_kosten(_auf_level(teil, 4), 12)["materials"] == {&"eisenerz": 1}
		and Smith.heben_kosten(_auf_level(teil, 55), 63)["materials"] == {&"sternenmetall": 1}, "ein Werkstoff der Stufe des neuen Levels")
	# Je angefangene 10 Level zählt eine Hebung, alle zusammen zum Preis des Ziel-Levels.
	var spruenge := []
	for level in [33, 26, 24, 23, 14, 13, 4, 1]:
		spruenge.append(Smith.hebe_zahl(_auf_level(teil, level), 34))
	_check(spruenge == [1, 1, 1, 2, 2, 3, 3, 4] and Smith.hebe_zahl(teil, 26) == 0 and Smith.hebe_zahl(teil, 10) == 0,
		"Sprung um 1, 8, 10, 11, 20, 21, 30, 33 Level zählt %s Hebungen, um 0 und nach unten keine" % [spruenge])
	var weit := _auf_level(teil, 1)
	var ab_36 := Smith.stufe_fuer_party(36)
	_check(Smith.heben_kosten(weit, 36) == {"gold": LootGenerator.kampf_preis(16.25, ab_36), "materials": {&"mithrilerz": 4}},
		"+35 Level: 4 Hebungen, 16,25 Kämpfe (%d G) und 4 Werkstoffe" % Smith.heben_kosten(weit, 36)["gold"])
	_check(Smith.heben_kosten(_auf_level(_gehoben_oft(teil, 1), 20), 34)["gold"] == LootGenerator.kampf_preis(7.5, stufe),
		"schon einmal gehoben, +14 Level: die zweite und dritte Hebung (3 + 4,5 Kämpfe)")
	_check(Smith.gehoben(weit, 36).hebungen == 4 and Smith.gehoben(_auf_level(_gehoben_oft(teil, 1), 20), 34).hebungen == 3,
		"der Zähler steigt um die gezählten Hebungen (4, 1 + 2)")
	# Auf Stufe 10 gibt ein Kampf 1 % weniger Gold als auf 9 (LootGenerator.kampf_gold).
	var letzter := 0
	var faellt := []
	for level in range(2, 200):
		var gold: int = Smith.heben_kosten(_auf_level(teil, level - 1), level)["gold"]
		if gold < letzter * 0.98:
			faellt.append(level)
		letzter = gold
	_check(faellt.is_empty(), "der Preis steigt mit dem Level (höchstens 2 %% Rückgang) %s" % [faellt.slice(0, 3)])
	var ohne := []
	for k in Smith.KATEGORIEN:
		for base_id in k["bases"]:
			for level in [2, 13, 27, 43, 63]:
				var mats: Dictionary = Smith.heben_kosten(_item(base_id, 1, []), level)["materials"]
				if mats.size() != 1 or not MaterialLibrary.MATERIALS.has(mats.keys()[0]):
					ohne.append([base_id, level])
	_check(ohne.is_empty(), "jede Basis hat auf jeder Stufe ihren Werkstoff %s" % [ohne.slice(0, 3)])
	_check(int(Smith.heben_kosten(_gehoben_oft(teil, 5000), 34)["gold"]) == Smith.PREIS_MAX, "sehr viele Hebungen: der Preis läuft nicht über")
	for level in [2, 4, 8, 16, 34, 68]:
		print("    Auf Level %d (Stufe %d): +1 Level %s, ab Level 1 %s" % [level, Smith.stufe_fuer_party(level),
			Smith.heben_kosten(_auf_level(teil, level - 1), level), Smith.heben_kosten(weit, level)])

	# Fehlt Gold oder Werkstoff, bleibt alles unberührt.
	var state := _schmiede_stand([34])
	state.inventory.assign([teil])
	state.gold = int(preise[0]) - 1
	_check(Smith.heben(state, teil) == Smith.GRUND_GOLD and teil.item_level == 26 and state.gold == int(preise[0]) - 1
		and state.material_count(&"mithrilerz") == 50, "ein Gold zu wenig: nichts geschieht")
	state.gold += 1
	state.materials.erase(&"mithrilerz")
	_check(Smith.heben(state, teil) == Smith.GRUND_WERKSTOFF and teil.hebungen == 0 and state.gold == int(preise[0]), "kein Werkstoff: nichts geschieht")
	state.add_material(&"mithrilerz", 1)
	_check(Smith.heben(state, teil) == &"" and state.gold == 0 and state.material_count(&"mithrilerz") == 0, "genau passend: beides ist bezahlt")
	weit = _auf_level(teil, 1)
	weit.hebungen = 0
	weit.herkunft_level = 0
	state.inventory.assign([weit])
	state.gold = 1000000000
	state.add_material(&"mithrilerz", 3)
	_check(Smith.heben(state, weit) == Smith.GRUND_WERKSTOFF and weit.item_level == 1 and state.material_count(&"mithrilerz") == 3,
		"vier Hebungen mit drei Werkstoffen: nichts geschieht")
	state.add_material(&"mithrilerz", 1)
	_check(Smith.heben(state, weit) == &"" and weit.item_level == 34 and weit.hebungen == 4 and state.material_count(&"mithrilerz") == 0
		and state.gold == 1000000000 - LootGenerator.kampf_preis(16.25, stufe), "mit vieren: ein Druck, vier Hebungen bezahlt")
	state.free()


func _gehoben_oft(vorlage: ItemInstance, hebungen: int) -> ItemInstance:
	var kopie := ItemInstance.from_dict(vorlage.to_dict())
	kopie.hebungen = hebungen
	kopie.herkunft_level = vorlage.ursprungs_level()
	return kopie


## Neuwurf: ein Kristall der passenden Stufe, sonst der nächsthöheren, nie ein niedrigerer.
## Alles andere nimmt weiter genau seine Stufe.
func _test_neuwurf_kristalle() -> void:
	print("Neu würfeln: Kristalle ab der passenden Stufe:")
	var state := _zustand()
	var szene = load("res://scripts/ui/smith_scene.gd")
	var stand := func() -> Array:
		return range(1, 6).map(func(s: int) -> int: return state.material_count(MaterialLibrary.werkstoff(&"kristall", s)))
	var vorrat := func(mengen: Array) -> void:
		state.materials.clear()
		for s in mengen.size():
			if int(mengen[s]) > 0:
				state.add_material(MaterialLibrary.werkstoff(&"kristall", s + 1), int(mengen[s]))
	# Ein Teil auf Level 20 (Stufe 2) würfeln, bis nichts mehr geht.
	var teil := _item(&"schwert", 20, [&"robust", &"abwehr"], Enums.Rarity.RARE)
	var gold := Smith.reroll_gold(teil)
	state.gold = gold * 10
	vorrat.call([3, 2, 1, 0, 1])
	var folge := []
	var anzeige_ok := true
	for i in 4:
		var zahlung := Smith.reroll_zahlung(state, teil)
		var text: String = szene._kosten_text(zahlung)
		var vorher: Array = stand.call()
		if Smith.neu_wuerfeln(state, teil, _rng(i)) != &"":
			break
		var nachher: Array = stand.call()
		for s in 5:
			if nachher[s] != vorher[s]:
				var id := MaterialLibrary.werkstoff(&"kristall", s + 1)
				folge.append([s + 1, int(vorher[s]) - int(nachher[s])])
				anzeige_ok = anzeige_ok and zahlung["materials"] == {id: 1} and text == "%d G, 1 %s" % [gold, MaterialLibrary.display_name(id)]
	_check(folge == [[2, 1], [2, 1], [3, 1], [5, 1]], "die passende Stufe zuerst, dann die nächsthöhere, je Wurf einer %s" % [folge])
	_check(anzeige_ok, "die Kosten nennen vorher genau den Kristall, der dann fehlt")
	var affixe := teil.affixes.duplicate()
	_check(stand.call() == [3, 0, 0, 0, 0] and state.gold == gold * 6 and Smith.reroll_pruefen(state, teil) == Smith.GRUND_KRISTALL
		and Smith.neu_wuerfeln(state, teil, _rng(9)) == Smith.GRUND_KRISTALL and teil.affixes == affixe
		and stand.call() == [3, 0, 0, 0, 0] and state.gold == gold * 6, "nur noch niedrigere Kristalle: kein Wurf, nichts bezahlt, nichts verändert")
	_check(Smith.reroll_zahlung(state, teil) == {"gold": gold, "materials": {&"mondkristall": 1}} and not state.can_pay(Smith.reroll_zahlung(state, teil)),
		"dann nennen die Kosten den passenden Kristall")
	vorrat.call([0, 0, 0, 1, 0])
	state.gold = gold - 1
	_check(Smith.neu_wuerfeln(state, teil, _rng(1)) == Smith.GRUND_GOLD and stand.call() == [0, 0, 0, 1, 0] and state.gold == gold - 1,
		"ohne Gold: der Grund ist das Gold, der Kristall bleibt")
	state.gold = 1 << 40
	teil.affixes.assign([teil.affixes[0]])
	teil.gezielt_id = teil.affixes[0].id
	teil.rarity = Enums.Rarity.MAGIC
	_check(Smith.neu_wuerfeln(state, teil, _rng(1)) == Smith.GRUND_NICHTS and stand.call() == [0, 0, 0, 1, 0], "nur der gezielte Affix: nichts zu würfeln, nichts bezahlt")
	# Höchste Stufe: nur sie selbst zählt.
	var hoch := _item(&"schwert", 90, [&"robust", &"abwehr"], Enums.Rarity.RARE)
	vorrat.call([9, 9, 9, 9, 0])
	_check(Smith.neu_wuerfeln(state, hoch, _rng(1)) == Smith.GRUND_KRISTALL and stand.call() == [9, 9, 9, 9, 0], "Level 90: Stufe 4 reicht nicht")
	vorrat.call([9, 9, 9, 9, 1])
	_check(Smith.neu_wuerfeln(state, hoch, _rng(1)) == &"" and stand.call() == [9, 9, 9, 9, 0], "Level 90: der Ätherkristall wird verbraucht")

	_test_neuwurf_stufe(state, stand, vorrat)

	# Mehrere Stücke auf einmal: gemischt, ganz oder gar nicht; für Splitter dieselbe Funktion.
	for art: StringName in [&"kristall", &"splitter"]:
		state.materials.clear()
		for menge: Array in [[1, 2], [2, 1], [4, 3]]:
			state.add_material(MaterialLibrary.werkstoff(art, menge[0]), menge[1])
		var id := func(s: int) -> StringName: return MaterialLibrary.werkstoff(art, s)
		_check(Smith.verbrauch_ab(state, art, 3, 1) == {id.call(1): 2, id.call(2): 1}
			and Smith.verbrauch_ab(state, art, 5, 1) == {id.call(1): 2, id.call(2): 1, id.call(4): 2}
			and Smith.verbrauch_ab(state, art, 3, 2) == {id.call(2): 1, id.call(4): 2}
			and Smith.verbrauch_ab(state, art, 2, 3) == {id.call(4): 2}, "%s: gemischt, die niedrigste passende Stufe zuerst" % art)
		_check(Smith.vorrat_ab(state, art, 1) == 6 and Smith.vorrat_ab(state, art, 2) == 4 and Smith.vorrat_ab(state, art, 5) == 0
			and Smith.verbrauch_ab(state, art, 7, 1).is_empty() and Smith.verbrauch_ab(state, art, 5, 2).is_empty()
			and Smith.verbrauch_ab(state, art, 1, 5).is_empty(), "%s: zu wenig ab dieser Stufe: nichts" % art)
	state.materials.clear()
	state.add_material(&"kristallstaub", 2)
	state.add_material(&"mondkristall", 1)
	_check(szene._kosten_text({"gold": 9, "materials": Smith.verbrauch_ab(state, &"kristall", 3, 1)}) == "9 G, 2 %s, 1 %s"
		% [MaterialLibrary.display_name(&"kristallstaub"), MaterialLibrary.display_name(&"mondkristall")], "gemischter Verbrauch steht Stück für Stück im Text")

	# Nichts anderes wird billiger: Schmieden, Nachschmieden, Aufträge und Tausch bei vollem Vorrat aller anderen Stufen.
	var billiger := []
	var fuelle_ohne := func(stufe: int) -> void:
		state.materials.clear()
		for mat in MaterialLibrary.MATERIALS:
			if MaterialLibrary.art(mat) not in [&"erz", &"leder", &"kristall"] or int(MaterialLibrary.MATERIALS[mat]["stufe"]) != stufe:
				state.add_material(mat, 99)
	state.gold = 1 << 40
	state.party.assign(TestContent.make_party())
	for stufe in range(1, 6):
		var level: int = [10, 20, 34, 50, 90][stufe - 1]
		fuelle_ohne.call(stufe)
		var vorher := JSON.stringify(state.materials)
		for kategorie in Smith.KATEGORIEN:
			if state.can_pay(Smith.kosten(kategorie["id"], stufe, level)):
				billiger.append(["schmieden", kategorie["id"], stufe])
		for held: Combatant in state.party:
			held.level = level
		var ring := _item(&"ring", maxi(1, level - 5), [&"fokus"])
		state.inventory.assign([ring])
		if Smith.heben(state, ring) != Smith.GRUND_WERKSTOFF:
			billiger.append(["heben", stufe])
		for art: StringName in [&"erz", &"leder", &"kristall"]:
			var id := MaterialLibrary.werkstoff(art, stufe)
			var auftrag := {"type": "deliver", "material": id, "count": 1, "reward": {"kind": "gold", "gold": 5}}
			state.merchant_orders.assign([auftrag])
			if state.claim_order(auftrag):
				billiger.append(["auftrag", id])
			if DungeonEreignisse.tauschen({"gibt": [&"heilkraut", 1], "nimmt": [[id, 1]], "trank": false}, state):
				billiger.append(["tausch", id])
		if JSON.stringify(state.materials) != vorher:
			billiger.append(["verbraucht", stufe])
	_check(billiger.is_empty(), "Schmieden, Nachschmieden, Aufträge und Tausch nehmen keinen edleren Werkstoff %s" % [billiger.slice(0, 4)])
	state.free()


## Kristall-Stufe eines Neuwurfs: nach dem höheren von Item-Level und Party-Level
## (hebe_ziel), das Gold nach dem Item-Level.
func _test_neuwurf_stufe(state: Node, stand: Callable, vorrat: Callable) -> void:
	var held := HeroLibrary.create_hero("Held", &"krieger")
	state.party.assign([held])
	var falsch := []
	for fall: Array in [[20, 1, 2], [20, 20, 2], [20, 26, 2], [20, 27, 3], [20, 45, 4], [20, 90, 5], [1, 12, 1], [1, 13, 2],
			[12, 3, 1], [50, 20, 4], [90, 1, 5]]:  # [Item-Level, Party-Level, Stufe]
		var teil := _item(&"schwert", fall[0], [&"robust", &"abwehr"], Enums.Rarity.RARE)
		var stufe: int = fall[2]
		held.level = fall[1]
		state.gold = 1 << 40
		var gold := roundi((15 + int(fall[0]) * 5) * Scaling.factor(fall[0]))
		var darunter := range(1, 6).map(func(s: int) -> int: return 9 if s < stufe else 0)
		vorrat.call(darunter)
		if Smith.reroll_stufe(state, teil) != stufe or Smith.neu_wuerfeln(state, teil, _rng(1)) != Smith.GRUND_KRISTALL \
				or Smith.reroll_zahlung(state, teil) != {"gold": gold, "materials": {MaterialLibrary.werkstoff(&"kristall", stufe): 1}}:
			falsch.append([fall, "nur niedrigere"])
		for s in range(stufe, 6):
			vorrat.call(darunter)
			state.add_material(MaterialLibrary.werkstoff(&"kristall", s), 1)
			var vorher: int = state.gold
			if Smith.neu_wuerfeln(state, teil, _rng(s)) != &"" or stand.call() != darunter or state.gold != vorher - gold:
				falsch.append([fall, s])
	_check(falsch.is_empty(), "die Stufe folgt dem höheren von Item-Level und Party-Level, das Gold dem Item-Level %s" % [falsch.slice(0, 3)])
	# Niemand sitzt fest: Was eine Party braucht, fällt, wo sie üblicherweise kämpft, oder steht beim Händler.
	var fest := []
	for level in range(1, 201):
		held.level = level
		var braucht := Smith.reroll_stufe(state, _item(&"schwert", 1, []))
		if MaterialLibrary.stufe_fuer_karte(Smith.stufe_fuer_party(level)) < braucht and not Haendler.fuehrt(MaterialLibrary.werkstoff(&"kristall", braucht)):
			fest.append(level)
	_check(fest.is_empty() and Haendler.fuehrt(&"kristallstaub"), "Party-Level 1 bis 200: passende Kristalle fallen auf ihren Ebenen oder stehen beim Händler %s" % [fest])
	# Koop: Ein Gast mit hohem Level hebt die Stufe nicht. Der Gast selbst rechnet in seiner
	# Stadt mit den eigenen Helden, auch solange er im Lauf eines Hosts ist.
	var zwanzig := _item(&"schwert", 20, [])
	held.level = 30
	var gast := HeroLibrary.create_hero("Gast", &"krieger")
	gast.set_meta(&"guest_peer", 7)
	gast.level = 90
	state.party.append(gast)
	var stufe_host := Smith.reroll_stufe(state, zwanzig)
	state.party.assign([held])
	state.coop_guest_run = true
	_check(stufe_host == 3 and Smith.reroll_stufe(state, zwanzig) == 3, "Koop: es zählen die eigenen Helden, beim Host und beim Gast")
	state.coop_guest_run = false
	state.party.clear()
	_check(Smith.reroll_stufe(state, zwanzig) == 2, "ohne Party zählt das Item-Level")


## Umweg gegen direkten Weg, in normalen Kämpfen der Party von `state` (leerer Vorrat): ein
## Teil auf Level `ab` neu würfeln, einen legendären Affix setzen und auf das Party-Level
## heben, oder dasselbe an einem Teil auf Party-Level. Kristalle und Werkstoffe zum
## Händlerwert; edlere und Splitter führt er nicht, sie stehen mit 0 darin.
func _umweg(state: Node, ab: int, wuerfe: int) -> Dictionary:
	var party := Smith.hebe_ziel(state)
	var kampf := LootGenerator.kampf_gold(Smith.stufe_fuer_party(party))
	var legendaer := Affix.new()
	legendaer.rarity = Enums.Rarity.LEGENDARY
	var e := {}
	for weg in [["direkt", party], ["umweg", ab]]:
		var teil := _item(&"schwert", weg[1], [&"flammend"])
		var wurf := Smith.reroll_zahlung(state, teil)
		var heben := Smith.heben_kosten(teil, party)
		e[weg[0] + "_stufe"] = Smith.reroll_stufe(state, teil)
		e[weg[0] + "_wurf"] = wuerfe * int(wurf["gold"]) / kampf
		e[weg[0] + "_kristall"] = wuerfe * Haendler.material_preis(wurf["materials"].keys()[0], party) / kampf
		e[weg[0] + "_setzen"] = int(Smith.setzen_kosten(teil, legendaer)["gold"]) / kampf
		e[weg[0] + "_heben"] = 0.0 if weg[1] == party else int(heben["gold"]) / kampf
		e[weg[0]] = e[weg[0] + "_wurf"] + e[weg[0] + "_kristall"] + e[weg[0] + "_setzen"] + e[weg[0] + "_heben"]
	return e


func _test_umweg() -> void:
	print("Umweg über ein niedriges Teil (in normalen Kämpfen):")
	var state := _zustand()
	var held := HeroLibrary.create_hero("Held", &"krieger")
	state.party.assign([held])
	for party in [20, 45, 90]:
		held.level = party
		var e := _umweg(state, 1, 20)
		print("    Party %d, 20 Neuwürfe, je 20 Kristalle ab %s: Umweg ab Level 1: Gold %.2f + Heben %.2f, direkt: Gold %.2f"
			% [party, MaterialLibrary.stufen_name(e["umweg_stufe"]), e["umweg_wurf"], e["umweg_heben"], e["direkt_wurf"]])
		print("      Einen legendären Affix setzen: Umweg %.2f + Heben, 25 Splitter der Stufe 1, direkt %.2f, 25 der Stufe %d; 20 Würfe und Setzen: %.2f gegen %.2f"
			% [e["umweg_setzen"], e["direkt_setzen"], Smith.splitter_stufe(party), e["umweg"], e["direkt"]])
		_check(e["umweg_wurf"] + e["umweg_heben"] > e["direkt_wurf"] and e["umweg_setzen"] + e["umweg_heben"] > e["direkt_setzen"],
			"Party %d: in Gold ist der Umweg teurer" % party)
	# Kristalle: jeder Abstand braucht dieselben. In Gold spart ein Umweg mit 20 Würfen fast nichts.
	var andere := []
	var groesster := [0.0]
	for party in range(2, 151):
		held.level = party
		for ab in range(1, party):
			var e := _umweg(state, ab, 20)
			if e["umweg_stufe"] != e["direkt_stufe"] or e["umweg_stufe"] != Smith.stufe_fuer_level(party) or e["umweg_kristall"] != e["direkt_kristall"]:
				andere.append([party, ab])
			var spart: float = e["direkt_wurf"] - e["umweg_wurf"] - e["umweg_heben"]
			if spart > groesster[0]:
				groesster = [spart, party, ab]
	_check(andere.is_empty(), "jeder Umweg nimmt dieselben Kristalle wie der direkte Weg %s" % [andere.slice(0, 3)])
	_check(groesster[0] < 0.5, "mit 20 Würfen spart kein Umweg einen halben Kampf Gold %s" % [groesster])
	# Jeder Abstand über 20 Level, auch mit vielen Würfen.
	var billiger := []
	for party in range(22, 151):
		held.level = party
		# Die Enden der Kristall-Stufen und die kürzesten Sprünge mit drei und vier Hebungen.
		for ab: int in [1, 12, 26, 42, 62, party - 31, party - 30, party - 21]:
			if ab < 1 or ab > party - 21:
				continue
			for wuerfe in [0, 20, 100]:
				var e := _umweg(state, ab, wuerfe)
				if e["umweg"] <= e["direkt"]:
					billiger.append([party, ab, wuerfe])
	_check(billiger.is_empty(), "Abstand über 20 Level: mit bis zu 100 Würfen und einem Setzen in Gold nie billiger %s" % [billiger.slice(0, 3)])
	state.free()


## Spielstand oder Netz mit falschen Typen: Das Teil lädt mit brauchbaren Werten, das
## Laden bricht nicht ab.
func _test_unlesbare_teile() -> void:
	print("Teile mit falschen Typen:")
	var gut: Dictionary = JSON.parse_string(JSON.stringify(_item(&"ring", 20, [&"fokus", &"boss_kristall_splitter"]).to_dict()))
	var unsinn := [null, true, 5, -3.5, "x", "", [], {}, [[]], {"a": 1}, INF]
	var falsch := []
	for wert in unsinn:
		if ItemInstance.from_dict(gut.merged({"base_id": wert}, true)) != null or ItemInstance.ist_bekannt(gut.merged({"base_id": wert}, true)):
			falsch.append(["base_id", wert])
		var teil := ItemInstance.from_dict(gut.merged({"affix_ids": wert}, true))
		if teil == null or not teil.affixes.is_empty() or teil.item_level != 20 or not JSON.parse_string(JSON.stringify(teil.to_dict())) is Dictionary:
			falsch.append(["affix_ids", wert])
		teil = ItemInstance.from_dict(gut.merged({"affix_ids": [wert, "fokus"], "affix_rolls": [1.5, 1.3]}, true))
		if teil == null or teil.affixes.size() != 1 or teil.affixes[0].id != &"fokus" or not is_equal_approx(teil.affix_roll(0), 1.3):
			falsch.append(["eine affix_id", wert])
		teil = ItemInstance.from_dict(gut.merged({"affix_rolls": wert}, true))
		if teil == null or teil.affixes.size() != 2 or teil.affix_rolls != ([1.0, 1.0] as Array[float]):
			falsch.append(["affix_rolls", wert])
		var zahl: bool = (wert is int or wert is float) and is_finite(float(wert))
		teil = ItemInstance.from_dict(gut.merged({"affix_rolls": [wert, 1.4]}, true))
		if teil == null or not is_equal_approx(teil.affix_roll(0), float(wert) if zahl else 1.0) or not is_equal_approx(teil.affix_roll(1), 1.4):
			falsch.append(["ein affix_roll", wert])
		teil = ItemInstance.from_dict(gut.merged({"item_level": wert}, true))
		if teil == null or teil.item_level != (maxi(1, int(wert)) if zahl else 1) or teil.affixes.size() != 2 or teil.get_display_name().is_empty():
			falsch.append(["item_level", wert])
		teil = ItemInstance.from_dict(gut.merged({"rarity": wert}, true))
		if teil == null or not LootGenerator.RARITY_COLORS.has(teil.rarity):
			falsch.append(["rarity", wert])
	for feld in ["affix_ids", "affix_rolls", "item_level", "rarity"]:
		var ohne := gut.duplicate(true)
		ohne.erase(feld)
		if ItemInstance.from_dict(ohne) == null:
			falsch.append([feld, "fehlt"])
	_check(falsch.is_empty(), "jedes Feld mit %d falschen Werten: brauchbares Teil oder null %s" % [unsinn.size(), falsch.slice(0, 4)])
	_check(ItemInstance.from_dict({}) == null, "leere Daten: null")
	# Fremde Affixe einer anderen Spielversion bleiben erhalten.
	var fremd := ItemInstance.from_dict(gut.merged({"affix_ids": ["fokus", "aus_der_zukunft"]}, true))
	_check(fremd.affixes.size() == 1 and fremd.to_dict()["affix_ids"] == ["fokus", "aus_der_zukunft"], "unbekannte Affix-IDs werden zurückgeschrieben")

	# Über die offenen Wahlen nach einem ersten Sieg: Das Teil fehlt oder ist brauchbar, der Rest bleibt.
	falsch.clear()
	for wert in unsinn:
		for feld in ["base_id", "affix_ids", "affix_rolls", "item_level", "rarity"]:
			var roh := {"ebene": 2, "boss": "baer", "teil": gut.merged({feld: wert}, true), "rune": "rune_selten", "buendel": {"eisenerz": 4}}
			var wahlen := BossWahl.liste_lesen([roh, roh])
			if wahlen.size() != 2 or wahlen[1]["rune"] != &"rune_selten" or (wahlen[0]["teil"] == null) != (feld == "base_id"):
				falsch.append([feld, wert])
		if BossWahl.liste_lesen([{"ebene": 2, "boss": "baer", "teil": wert, "rune": "rune_selten", "buendel": {}}]).size() != 1:
			falsch.append(["teil", wert])
	_check(falsch.is_empty(), "boss_wahlen: jede Wahl lädt mit Rune und Bündel %s" % [falsch.slice(0, 4)])
	# Ein ganzer Stand: Taschen, Warteliste, angelegt und offene Wahl zugleich.
	var state := _schmiede_stand([20])
	state.party[0].equipment[Enums.EquipSlot.RING_1] = _item(&"ring", 20, [&"fokus"])
	state.inventory.assign([_item(&"ring", 20, [&"fokus"])])
	var daten: Dictionary = JSON.parse_string(JSON.stringify(state.to_save_dict()))
	var kaputt := gut.merged({"base_id": 7}, true)
	var krumm := gut.merged({"affix_rolls": "x", "affix_ids": [[], "fokus"], "item_level": []}, true)
	daten["inventory"].append_array([kaputt, krumm])
	daten["beute_warteliste"] = [krumm, kaputt]
	for eintrag in daten["party"][0]["equipment"]:
		eintrag["item"]["affix_rolls"] = {"a": 1}
		eintrag["item"]["item_level"] = "hoch"
	daten["boss_wahlen"] = [{"ebene": 2, "boss": "baer", "teil": krumm, "rune": 3, "buendel": []}]
	var geladen := _zustand()
	geladen.apply_save_dict(daten)
	_check(geladen.inventory.size() == 2 and geladen.inventory[1].item_level == 1 and geladen.inventory[1].affixes.size() == 1
		and geladen.beute_warteliste.size() == 1 and geladen.unbekannte_items.size() == 2 and geladen.boss_wahlen.size() == 1
		and geladen.boss_wahlen[0]["teil"].item_level == 1 and geladen.gold == state.gold
		and geladen.party[0].equipment[Enums.EquipSlot.RING_1].item_level == 1, "ein Stand mit unlesbaren Teilen lädt ganz")
	geladen.free()
	state.free()


func _test_heben_kein_gewinn() -> void:
	print("Nachschmieden bringt nie Gewinn:")
	# Splitter: Ein billiges Teil gibt nach der Hebung keine edleren.
	var state := _schmiede_stand([70])
	var teil := _item(&"schwert", 10, [&"flammend", &"brutal"], Enums.Rarity.RARE)
	state.inventory.assign([teil])
	for id in [&"splitter_1", &"splitter_5"]:
		state.materials.erase(id)
	Smith.heben(state, teil)
	var ertrag := Smith.zerlege_ertrag(teil)
	var ergebnis := Smith.zerlegen(state, [teil])
	_check(ergebnis["stufen"] == {1: ertrag} and state.material_count(&"splitter_1") == ertrag and state.material_count(&"splitter_5") == 0,
		"Level 10 auf 70 gehoben: %d Splitter der Stufe 1, keine der Stufe 5" % ertrag)
	# Auch nach Speichern und Laden.
	teil = ItemInstance.from_dict(JSON.parse_string(JSON.stringify(teil.to_dict())))
	_check(teil.item_level == 70 and Smith.zerlege_stufe(teil) == 1, "nach dem Laden zählt weiter die Ursprungsstufe")
	# Gemachtes (Schmiede, Händler, Medaillen-Tausch) bleibt gemacht.
	var medaille := _item(&"schwert", 10, [&"geweiht"], Enums.Rarity.EPIC)
	medaille.gemacht = true
	state.inventory.assign([medaille])
	_check(Smith.heben(state, medaille) == &"" and medaille.gemacht and Smith.zerlege_ertrag(medaille) == 0,
		"ein Teil aus dem Medaillen-Tausch gibt auch gehoben keine Splitter")
	state.free()
	# Verkauf: Der Preis steigt nie um so viel, wie die billigste Hebung kostet.
	var gewinn := []
	var knappster := 0.0
	for r in RAENGE:
		var probe := _item(&"schwert", 1, [], r)
		for ziel in range(2, 121):
			var danach := LootGenerator.sell_price(_auf_level(probe, ziel))
			for ab in [1, maxi(1, ziel / 2), maxi(1, ziel - 10), ziel - 1]:
				var preis: int = Smith.heben_kosten(_auf_level(probe, ab), ziel)["gold"]
				var mehr := danach - LootGenerator.sell_price(_auf_level(probe, ab))
				knappster = maxf(knappster, float(mehr) / preis)
				if mehr >= preis:
					gewinn.append([r, ab, ziel])
	_check(gewinn.is_empty() and knappster > 0.0, "Heben und Verkaufen: höchstens %d %% des Preises kommen zurück %s"
		% [ceili(knappster * 100), gewinn.slice(0, 3)])
	# Aufträge verlangen weder Teile noch Splitter: nichts, was eine Hebung wertvoller macht.
	var fremd := []
	var rng := _rng(5)
	for i in 400:
		var auftrag := MerchantOrders.make_order(1 + i % 80, rng)
		if auftrag["type"] == "deliver" and MaterialLibrary.art(auftrag["material"]) == &"splitter" or auftrag.has("item"):
			fremd.append(auftrag)
	_check(fremd.is_empty(), "kein Auftrag verlangt Teile oder Splitter %s" % [fremd.slice(0, 2)])


func _auf_level(vorlage: ItemInstance, level: int) -> ItemInstance:
	var kopie := ItemInstance.from_dict(vorlage.to_dict())
	kopie.item_level = level
	return kopie


# --- Boss-Essenz und Prägen ------------------------------------------------------------------------

## Ein erster Sieg über die Ahnin (Echo 10: drei Essenzen) und den Leeren König (eine).
func _essenzen_geben(gs: Node) -> void:
	gs.grosse_bosse = {&"ahnin": {"zeit": 1700000000, "level": 9}, &"koenig": {"zeit": 1700000000, "level": 18}}
	gs.echo = {5: 3}
	gs.essenzen_verbraucht = {}


func _test_essenzen() -> void:
	print("Boss-Essenzen: aus dem Stand gerechnet:")
	var state := _zustand()
	_check(state.essenzen_verdient(&"ahnin") == 0, "ohne Sieg keine")
	state.echo = {5: 12}
	_check(state.essenzen_verdient(&"ahnin") == 0, "Echo aus der Zeit vor dem ersten Sieg gibt allein keine")
	state.grosse_bosse = {&"ahnin": {"zeit": 1700000000, "level": 9}}
	var gezaehlt := []
	for siege in [0, 1, 2, 3, 4, 5, 6, 500]:
		state.echo = {5: siege}
		gezaehlt.append(state.essenzen_verdient(&"ahnin"))
	_check(gezaehlt == [1, 1, 2, 3, 3, 4, 4, 4], "erster Sieg 1, bei 2, 3 und 5 gezählten je eine mehr, höchstens 4 %s" % [gezaehlt])
	_check(state.essenzen_verdient(&"koenig") == 0 and state.essenzen_verdient(&"gibt_es_nicht") == 0
		and state.essenzen_frei(&"gibt_es_nicht") == 0, "je Boss für sich, Unbekanntes gibt nichts")
	state.echo = {5: 2}
	_check(state.essenz_verbrauchen(&"ahnin") and state.essenz_verbrauchen(&"ahnin") and not state.essenz_verbrauchen(&"ahnin")
		and state.essenzen_frei(&"ahnin") == 0 and state.essenzen_verbraucht == {&"ahnin": 2}, "zwei verdient, zwei verbraucht, keine dritte")
	state.echo = {5: 3}
	_check(state.essenzen_frei(&"ahnin") == 1, "die nächste kommt mit dem Echo dazu")
	state.free()
	# Echte Siege: Der erste zählt als Nummer 1, außer die Party war überlegen.
	for fall: Array in [[9, [1, 2, 3, 3, 4, 4], 6], [90, [1, 1, 2, 3, 3, 4], 5]]:  # [Level beim ersten Sieg, Essenzen je Sieg, Echo]
		state = _zustand()
		state.party = TestContent.make_party()
		state.tiefste_ebene = 12
		state.start_run(12, 1)
		while int(state.current_run["floor"]) < 14:
			state.ebene_wechseln(int(state.current_run["floor"]) + 1)
		var je_sieg := []
		for i in 6:
			for held: Combatant in state.party:
				held.level = fall[0] if i == 0 else 9
			state.boss_besiegt(14)
			je_sieg.append(state.essenzen_verdient(&"ahnin"))
		_check(je_sieg == fall[1] and state.echo == {5: fall[2]}, "erster Sieg mit Level %d, dann fünf mit Level 9: Essenzen %s, Echo %s" % [fall[0], je_sieg, state.echo])
		state.free()


func _test_praegen() -> void:
	print("Prägen: Affixe, Regeln, Preis:")
	var fehler := []
	for id in GrosseBosse.REIHE:
		var affixe := Smith.praege_affixe(id)
		if affixe.size() != 2 or GrosseBosse.wessen(id).is_empty() or GrosseBosse.grundtyp(id) == &"":
			fehler.append(id)
		for affix in affixe:
			var plaetze := 0
			for k in Smith.KATEGORIEN:
				for base_id in k["bases"]:
					plaetze += 1 if Smith.praege_passt(_item(base_id, 10, []), affix) == &"" else 0
			if plaetze == 0:
				fehler.append(affix.id)
	_check(fehler.is_empty(), "jeder große Boss hat zwei Affixe, jeder passt auf eine Basis, und einen Namensteil %s" % [fehler])

	var state := _schmiede_stand([34])
	_essenzen_geben(state)
	var rache := ItemLibrary.get_affix(&"boss_kristall_splitter")
	var glanz := ItemLibrary.get_affix(&"boss_kristall_glanz")
	var ring := _item(&"ring", 20, [&"fokus"])
	state.inventory.assign([ring])
	var gold: int = state.gold
	var preis: int = Smith.praege_kosten(ring, &"ahnin")["gold"]
	_check(preis == LootGenerator.kampf_preis(10.0, 20) and GrosseBosse.stufe(&"ahnin") < 20, "rund 10 Kämpfe auf der Stufe des Teils (20): %d Gold" % preis)
	_check(int(Smith.praege_kosten(_item(&"ring", 1, []), &"ahnin")["gold"]) == LootGenerator.kampf_preis(10.0, GrosseBosse.stufe(&"ahnin"))
		and int(Smith.praege_kosten(_item(&"ring", 1, []), &"torwaechter")["gold"]) > preis, "ist der Boss höher, zählt seine Stufe")
	var gehoben := _gehoben_oft(_item(&"ring", 20, []), 1)
	gehoben.item_level = 34
	_check(int(Smith.praege_kosten(gehoben, &"ahnin")["gold"]) == LootGenerator.kampf_preis(10.0, Smith.stufe_fuer_party(34)),
		"ein auf Party-Level 34 gehobenes Teil zählt wie die Gegnerstufe dieser Party")
	_check(Smith.praegen(state, ring, &"ahnin", rache, _rng(3)) == &"" and state.gold == gold - preis and state.essenzen_frei(&"ahnin") == 2
		and ring.affixes.size() == 2 and ring.affixes[1].id == &"boss_kristall_splitter" and ring.essenz == &"ahnin",
		"geprägt: Gold und eine Essenz bezahlt, der Affix kommt dazu")
	_check(ring.affix_rolls.size() == 2 and ring.affix_roll(1) >= LootGenerator.AFFIX_ROLL_MIN and ring.affix_roll(1) <= LootGenerator.AFFIX_ROLL_MAX,
		"die Güte liegt im normalen Bereich (%.2f)" % ring.affix_roll(1))
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		_check(ring.get_display_name().contains(Loc.pick("der Blinden Ahnin", "of the Blind Ancestress"))
			and BossBeute.eigenschaft_text(ring, 1).begins_with(Loc.pick("Geprägt (Die Blinde Ahnin): wirft", "Imprinted (The Blind Ancestress): reflects")),
			"der Name nennt den großen Boss: %s" % ring.get_display_name())
	Loc.set_language("de")
	ItemLibrary.reset_cache()
	rache = ItemLibrary.get_affix(&"boss_kristall_splitter")
	glanz = ItemLibrary.get_affix(&"boss_kristall_glanz")
	var beute := _item(&"ring", 20, [&"boss_kristall_splitter"])
	_check(beute.get_display_name().contains("der Kristallkönigin") and BossBeute.eigenschaft_text(beute, 0).begins_with("Boss-Beute (Kristallkönigin)"),
		"Boss-Beute ohne Essenz behält ihren Namen: %s" % beute.get_display_name())
	# Höchstens ein Boss-Affix: ein vorhandener weicht, der Rest bleibt.
	state.inventory.append(beute)
	_check(Smith.praegen(state, ring, &"ahnin", glanz, _rng(4)) == &"" and Smith.boss_affix_stelle(ring) == 1 and ring.affixes.size() == 2
		and ring.affixes[0].id == &"fokus" and is_equal_approx(ring.affix_roll(0), 1.2) and ring.affixes[1].id == &"boss_kristall_glanz",
		"zweite Prägung ersetzt den Boss-Affix, der andere Affix bleibt")
	_check(Smith.praegen(state, beute, &"koenig", ItemLibrary.get_affix(&"boss_nekromant_raub"), _rng(5)) == &"" and beute.affixes.size() == 1
		and beute.essenz == &"koenig" and beute.get_display_name().contains("des Leeren Königs"), "auch ein gefundener Boss-Affix weicht")
	# Neuwürfeln lässt den geprägten Affix samt Namen stehen.
	ring.rarity = Enums.Rarity.RARE
	var guete := ring.affix_roll(1)
	Smith.reroll(ring, _rng(6))
	var stelle := Smith.boss_affix_stelle(ring)
	_check(stelle >= 0 and ring.affixes[stelle].id == &"boss_kristall_glanz" and is_equal_approx(ring.affix_roll(stelle), guete)
		and ring.get_display_name().contains("der Blinden Ahnin"), "Neuwürfeln lässt den geprägten Affix stehen")

	# Sperren: jede lässt Teil, Gold und Essenzen unberührt.
	_check(state.essenzen_frei(&"ahnin") == 1 and state.essenzen_frei(&"koenig") == 0, "noch eine Essenz der Ahnin, keine des Königs")
	var schwert := _item(&"schwert", 20, [&"flammend"])
	var panzer := _item(&"ruestung_schwer", 20, [&"p_ruestung_1"])
	state.inventory.append_array([schwert, panzer])
	gold = state.gold
	var stand := JSON.stringify([schwert.to_dict(), panzer.to_dict()])
	_check(Smith.praegen(state, schwert, &"koenig", ItemLibrary.get_affix(&"boss_nekromant_schatten"), _rng(1)) == Smith.GRUND_ESSENZ,
		"ohne freie Essenz geht nichts")
	_check(Smith.praegen(state, schwert, &"ahnin", ItemLibrary.get_affix(&"boss_golem_haut"), _rng(1)) == Smith.GRUND_AFFIX
		and Smith.praegen(state, schwert, &"ahnin", null, _rng(1)) == Smith.GRUND_AFFIX, "nur die Affixe dieses Bosses")
	_check(Smith.praegen(state, panzer, &"ahnin", glanz, _rng(1)) == Smith.GRUND_SLOT, "MP-Ersparnis gibt es nicht auf Rüstungen")
	_check(Smith.praegen(state, _item(&"ring", 5, []), &"ahnin", rache, _rng(1)) == Smith.GRUND_BESITZ, "nur eigene Teile")
	state.gold = 5
	_check(Smith.praegen(state, schwert, &"ahnin", rache, _rng(1)) == Smith.GRUND_GOLD and state.gold == 5, "ohne Gold geht nichts")
	state.gold = gold
	_check(JSON.stringify([schwert.to_dict(), panzer.to_dict()]) == stand and state.essenzen_frei(&"ahnin") == 1,
		"nach allen Sperren sind Teile und Essenzen unverändert")

	# „+x Rüstung“ neben „+x % Rüstung“: erlaubt wie bei Boss-Beute, im Kampf und in der Anzeige richtig gerechnet.
	state.grosse_bosse[&"glocke"] = {"zeit": 1700000000, "level": 40}
	var plus := ItemLibrary.get_affix(&"boss_golem_panzer")
	var ohne_plus := panzer.get_total_armor()
	_check(Smith.praegen(state, panzer, &"glocke", plus, _rng(1)) == &"" and panzer.affixes.size() == 2 and panzer.affixes[1] == plus,
		"„+x Rüstung“ lässt sich neben „+x % Rüstung“ prägen")
	var boss_fund := _item(&"ruestung_schwer", 20, [&"p_ruestung_1"])
	for i in 50:
		if boss_fund.affixes.size() == 2 and boss_fund.affixes[1] == plus:
			break
		boss_fund = _item(&"ruestung_schwer", 20, [&"p_ruestung_1"])
		BossBeute.boss_affix_hinzufuegen(boss_fund, GrosseBosse.grundtyp(&"glocke"), _rng(i))
	_check(boss_fund.affixes.size() == 2 and boss_fund.affixes[1] == plus, "Boss-Beute darf dasselbe Paar tragen")
	boss_fund.affix_rolls.assign(panzer.affix_rolls)
	var traeger: Combatant = state.party[0]
	traeger.equipment.clear()
	var nackt := traeger.total_armor()
	traeger.equipment[Enums.EquipSlot.ARMOR] = panzer
	var prozent: int = panzer.get_prozent(&"ruestung")
	var summe := (maxi(0, traeger.armor) + panzer.get_total_armor()) * (1.0 + (traeger.training_armor_percent() + prozent) / 100.0)
	var im_kampf := traeger.total_armor()
	var gegen_hieb := traeger.armor_against(Enums.PhysicalSubtype.SLASH)
	_check(prozent > 0 and im_kampf == roundi(summe) and im_kampf > nackt + panzer.get_total_armor(),
		"im Kampf: (%d vom Teil samt Boss-Affix) + %d %% = %d Rüstung" % [panzer.get_total_armor(), prozent, im_kampf])
	_check(absi(panzer.get_total_armor() - ohne_plus - panzer.affix_wert(1)) <= 1 and ItemInfo.affix_text(panzer, 1).contains(str(panzer.affix_wert(1))),
		"die Karte zeigt den Zuwachs: %d » %d, „%s“" % [ohne_plus, panzer.get_total_armor(), ItemInfo.affix_text(panzer, 1)])
	traeger.equipment[Enums.EquipSlot.ARMOR] = boss_fund
	_check(traeger.total_armor() == im_kampf and traeger.armor_against(Enums.PhysicalSubtype.SLASH) == gegen_hieb
		and ItemInfo.werte(boss_fund) == ItemInfo.werte(panzer), "Kampf und Anzeige wie bei gleicher Boss-Beute")

	# Obergrenze: neun Plätze mit Rache in bester Güte bleiben bei BossBeute.DECKEL.
	var held: Combatant = state.party[0]
	held.equipment.clear()
	for platz in Enums.EquipSlot.values():
		var stueck := _item(&"ring", 20, [&"boss_kristall_splitter"])
		stueck.affix_rolls[0] = 1.6
		stueck.essenz = &"ahnin"
		held.equipment[platz] = stueck
	_check(BossBeute.wert(held, &"rache") == int(BossBeute.DECKEL[&"rache"]), "die Obergrenze gilt auch für geprägte Affixe (%d %%)" % BossBeute.wert(held, &"rache"))
	state.free()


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


## Der Hauptknopf des Reiters steht im Bild, ohne dass jemand gescrollt hat.
func _ohne_scrollen_da(schmiede: Node) -> bool:
	var scroll := _scroll_vorfahr(schmiede._tat_knopf)
	return scroll != null and scroll.scroll_vertical == 0 and _im_blick(schmiede._tat_knopf)


func _label_mit(wurzel: Node, text: String) -> Label:
	for knoten in wurzel.find_children("*", "Label", true, false):
		if (knoten as Label).text.contains(text) and not knoten.is_queued_for_deletion():
			return knoten
	return null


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
	_check(schmiede._tabs.size() == Smith.KATEGORIEN.size() + 5 and schmiede._tab_leiste is HFlowContainer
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
	var m7 := _item(&"schwert", 20, [&"grausam"])              # nachgeschmiedet
	m7.hebungen = 1
	m7.herkunft_level = 10
	var m8 := _item(&"schwert", 20, [&"flammend", &"brutal"], Enums.Rarity.RARE)  # nachgeschmiedet
	m8.hebungen = 1
	m8.herkunft_level = 10
	for schalter in [true, false]:
		einst.beute_filter = BeuteFilter.normalisieren({"an": schalter, "seltenheit": [], "werte": ["ruestung"]})
		gs.inventory.assign([m1, m2, m3, m4, m5, m6, m7, m8])
		schmiede._fragt = ""
		schmiede._refresh()
		await _bilder(3)
		var sammel := _knoepfe(schmiede, [Loc.pick("Alle magischen Teile zerlegen (", "Dismantle all magic items (")])
		_check(sammel.size() == 1 and not sammel[0].disabled and sammel[0].text.contains("2 ")
			and sammel[0].text.contains("+4"), "Sammelknopf (Auto-Verkauf %s) nennt 2 Teile und +4 Splitter" % schalter)
		var seltene := _knoepfe(schmiede, [Loc.pick("Alle seltenen Teile zerlegen (", "Dismantle all rare items (")])
		_check(seltene.size() == 1 and seltene[0].disabled, "„seltenen Teile“: Wandel-Teil und Nachgeschmiedetes bleiben, nichts zu nehmen")
		if sammel.size() == 1 and schalter:
			sammel[0].pressed.emit()
			await _bilder(3)
			_check(gs.inventory.size() == 8 and not _knoepfe(schmiede, [Loc.pick("Wirklich ", "Really ")]).is_empty(),
				"Sammelknopf: der erste Druck fragt nur nach")
			# Doppelklick: sofort ein zweiter Druck zählt nicht.
			_knoepfe(schmiede, [Loc.pick("Wirklich ", "Really ")])[0].pressed.emit()
			await _bilder(3)
			_check(gs.inventory.size() == 8, "Sammelknopf: ein Druck sofort nach der Rückfrage zerlegt nichts")
			await _warte_frage()
			_knoepfe(schmiede, [Loc.pick("Wirklich ", "Really ")])[0].pressed.emit()
			await _bilder(3)
			_check(gs.inventory == ([m2, m3, m5, m6, m7, m8] as Array[ItemInstance]),
				"Sammelknopf nimmt nur freie Teile; Behalten-Liste, Boss-, Wandel-, gezielter Affix und Nachgeschmiedetes bleiben")
	# Einzelzeile eines gezielt gesetzten oder nachgeschmiedeten Teils: immer erst die Rückfrage.
	for teil: ItemInstance in [m6, m7]:
		var was := "gezielt gesetztes Teil" if teil == m6 else "nachgeschmiedetes Teil"
		gs.inventory.assign([teil])
		schmiede._fragt = ""
		schmiede._refresh()
		await _bilder(3)
		var zeile := _knoepfe(schmiede, [Loc.pick("Zerlegen (+", "Dismantle (+")])
		_check(zeile.size() == 1 and _text_da(schmiede, "  ·  " + (Loc.pick("gezielter Affix", "targeted affix") if teil == m6
			else Loc.pick("nachgeschmiedet", "upgraded"))), "%s steht mit seinem Vermerk in der Liste" % was)
		if zeile.size() == 1:
			zeile[0].pressed.emit()
			await _bilder(3)
			_check(gs.inventory.size() == 1 and _knoepfe(schmiede, [Loc.pick("Wirklich? (", "Really? (")]).size() == 1,
				"%s: der erste Druck fragt nur nach" % was)
			await _warte_frage()
			var frage := _knoepfe(schmiede, [Loc.pick("Wirklich? (", "Really? (")])
			if teil == m7 and frage.size() == 1:
				frage[0].pressed.emit()
				await _bilder(3)
				_check(gs.inventory.is_empty(), "%s: der zweite Druck zerlegt" % was)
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
	# Kristalle: Der Knopf nennt den, der verbraucht wird; Vorrat und Sperrgrund stimmen dazu.
	gs.inventory.assign([normal])
	gs.gold = 100000
	for s in range(1, 6):
		gs.materials[MaterialLibrary.werkstoff(&"kristall", s)] = [7, 1, 0, 1, 0][s - 1]
	schmiede._reroll_item = normal
	schmiede._ergebnis = null
	schmiede._refresh()
	await _bilder(3)
	var stahl := MaterialLibrary.stufen_name(2)
	var folge := []
	for rest in [2, 1]:
		var wurf := _knoepfe(schmiede, [Loc.pick("Neu würfeln  —", "Reroll  —")])
		if wurf.size() != 1 or wurf[0].disabled:
			break
		var kristall := &"mondkristall" if rest == 2 else &"seelenkristall"
		var passt: bool = wurf[0].text.ends_with(", 1 " + MaterialLibrary.display_name(kristall)) \
			and _text_da(schmiede, Loc.pick("Vorrat: %d Kristalle ab Stufe %s", "In stock: %d crystals of tier %s or better") % [rest, stahl])
		wurf[0].pressed.emit()
		await _bilder(3)
		folge.append(passt and gs.material_count(kristall) == 0 and gs.material_count(&"kristallstaub") == 7)
	_check(folge == [true, true], "der Knopf nennt den Kristall, den der Wurf verbraucht, der Vorrat zählt ab der passenden Stufe %s" % [folge])
	var leer := _knoepfe(schmiede, [Loc.pick("Neu würfeln  —", "Reroll  —")])
	_check(leer.size() == 1 and leer[0].disabled and leer[0].text.ends_with(", 1 " + MaterialLibrary.display_name(&"mondkristall"))
		and _text_da(schmiede, Loc.pick("Vorrat: 0 Kristalle ab Stufe %s", "In stock: 0 crystals of tier %s or better") % stahl)
		and _text_da(schmiede, Loc.pick("Kein Kristall ab Stufe %s", "No crystal of tier %s or better") % stahl),
		"nur niedrigere übrig: Knopf gesperrt, der Grund steht da")
	if leer.size() == 1:
		gold_vorher = gs.gold
		leer[0].pressed.emit()  # auch ein erzwungenes Signal darf nichts bezahlen
		await _bilder(2)
		_check(gs.gold == gold_vorher and gs.material_count(&"kristallstaub") == 7, "gesperrt: nichts bezahlt")
	gs.add_material(&"sternkristall", 1)
	gs.gold = 1
	schmiede._refresh()
	await _bilder(3)
	leer = _knoepfe(schmiede, [Loc.pick("Neu würfeln  —", "Reroll  —")])
	_check(leer.size() == 1 and leer[0].disabled and leer[0].text.ends_with(", 1 " + MaterialLibrary.display_name(&"sternkristall"))
		and _text_da(schmiede, Loc.pick("Gold fehlt", "Not enough gold")) and not _text_da(schmiede, Loc.pick("Kein Kristall", "No crystal")),
		"zu wenig Gold: der Grund ist das Gold")
	var wonach := Loc.pick("Item-Level 20, durchschnittliches Party-Level %d", "item level 20, average party level %d")
	_check(_text_da(schmiede, wonach % 1), "die Seite nennt beide Werte, nach denen sich die Kristall-Stufe richtet")
	# Party auf Level 34 über dem Teil auf Level 20: die Stufe der Party gilt.
	for held: Combatant in gs.party:
		held.level = 34
	gs.gold = 100000
	for s in range(1, 6):
		gs.materials[MaterialLibrary.werkstoff(&"kristall", s)] = [7, 4, 1, 0, 0][s - 1]
	schmiede._refresh()
	await _bilder(3)
	var mithril := MaterialLibrary.stufen_name(3)
	var hoch := _knoepfe(schmiede, [Loc.pick("Neu würfeln  —", "Reroll  —")])
	_check(hoch.size() == 1 and not hoch[0].disabled and hoch[0].text.ends_with(", 1 " + MaterialLibrary.display_name(&"sternkristall"))
		and _text_da(schmiede, wonach % 34) and _text_da(schmiede, Loc.pick("Vorrat: 1 Kristalle ab Stufe %s", "In stock: 1 crystals of tier %s or better") % mithril),
		"Party 34, Teil Level 20: Knopf, Vorrat und Hinweis nennen die Stufe der Party")
	if hoch.size() == 1:
		hoch[0].pressed.emit()
		await _bilder(3)
	hoch = _knoepfe(schmiede, [Loc.pick("Neu würfeln  —", "Reroll  —")])
	_check(gs.material_count(&"sternkristall") == 0 and gs.material_count(&"mondkristall") == 4 and hoch.size() == 1 and hoch[0].disabled
		and _text_da(schmiede, Loc.pick("Kein Kristall ab Stufe %s", "No crystal of tier %s or better") % mithril),
		"verbraucht wird der Sternkristall, mit Mondkristallen allein ist der Knopf gesperrt")
	schmiede.queue_free()
	await _bilder(2)


func _text_da(wurzel: Node, text: String) -> bool:
	for knoten in wurzel.find_children("*", "Label", true, false):
		if not knoten.is_queued_for_deletion() and (knoten as Label).text.contains(text):
			return true
	return false


func _test_reiter_heben(gs: Node, sprache: String) -> void:
	print("Schmiede, Reiter Nachschmieden (%s):" % sprache)
	_vorbereiten(gs)
	for held: Combatant in gs.party:
		held.level = 34
		held.equipment.clear()
	var amulett := _item(&"amulett", 8, [&"boss_kristall_glanz"])
	gs.party[1].equipment[Enums.EquipSlot.AMULET] = amulett
	var schwert := _item(&"schwert", 20, [&"flammend"])
	gs.inventory.assign([schwert, _item(&"schwert", 60, []), _item(&"axt", 34, [])])
	gs.add_material(&"mithrilerz", 5)
	gs.add_material(&"sternkristall", 5)
	gs.gold = 1000000
	var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
	root.add_child(schmiede)
	await _bilder(3)
	schmiede._tabs[&"nachschmieden"].pressed.emit()
	await _bilder(3)
	var wahl: OptionButton = schmiede._links.find_children("*", "OptionButton", true, false)[-1]
	_check(wahl.item_count == 2 and wahl.get_item_text(0).contains(gs.party[1].display_name) and not wahl.get_item_text(1).contains("—"),
		"zur Wahl stehen nur Teile unter Level 34, Angelegtes zuerst mit Trägername")
	_check(schmiede._heben_item == amulett and _text_da(schmiede, "Level 8 » 34"), "Vorschau: Level 8 » 34")
	var zeilen: Array = schmiede._hebe_zeilen(schwert, Smith.gehoben(schwert, 34))
	var schaden := "%d » %d" % [schwert.get_total_damage(), Smith.gehoben(schwert, 34).get_total_damage()]
	_check(zeilen.size() == 2 and String(zeilen[0]).ends_with(schaden) and String(zeilen[1]).contains(" » +"),
		"Schwert: Schaden und Feuer-Affix stehen vorher und nachher da %s" % [zeilen])
	wahl.item_selected.emit(1)
	await _bilder(3)
	_check(_text_da(schmiede, String(zeilen[0])) and _text_da(schmiede, String(zeilen[1])), "die gewählten Werte stehen im Fenster")
	var kosten := Smith.heben_kosten(schwert, 34)
	var naechste := Smith.heben_kosten(Smith.gehoben(schwert, 34), 35)
	_check((schmiede._tat_knopf as Button).text.contains("%d G" % kosten["gold"]) and _text_da(schmiede, "%d G" % naechste["gold"]),
		"Preis am Knopf (%d) und Preis der nächsten Hebung (%d)" % [kosten["gold"], naechste["gold"]])
	_check(_ohne_scrollen_da(schmiede), "Knopf mit Preis ohne Scrollen im Bild")
	_check(_text_da(schmiede, Loc.pick("Je angefangene 10 Level zählt eine Hebung.", "Every 10 levels or part thereof count as one upgrade."))
		and _text_da(schmiede, Loc.pick("Sprung um 14 Level: zählt 2 Hebungen", "Jump of 14 levels: counts as 2 upgrades")),
		"die Seite nennt die Regel und die gezählten Hebungen")
	var preis := _label_mit(schmiede, Loc.pick("Preis jetzt: %d G", "Price now: %d G") % kosten["gold"])
	var danach := _label_mit(schmiede, "%d G" % naechste["gold"])
	_check(preis != null and danach != null and preis.global_position.y < schmiede._tat_knopf.global_position.y
		and schmiede._tat_knopf.global_position.y < danach.global_position.y,
		"Reihenfolge: Preis dieser Hebung, Knopf, Preis der nächsten")
	var raus := _ausserhalb(schmiede)
	_check(raus.is_empty(), "alles im Bild %s" % [raus.slice(0, 3)])
	# E auf dem Knopf hebt; der Fokus bleibt dort, ein weiterer Druck trifft kein anderes Teil.
	schmiede._tat_knopf.grab_focus()
	schmiede._tat_knopf.pressed.emit()
	await _bilder(3)
	_check(schwert.item_level == 34 and gs.gold == 1000000 - int(kosten["gold"]) and gs.material_count(&"mithrilerz") == 3
		and schwert.hebungen == 2, "ein Druck hebt und bezahlt beide Hebungen")
	_check(schmiede._heben_item == schwert and (schmiede._tat_knopf as Button).disabled and root.gui_get_focus_owner() == schmiede._tat_knopf
		and schmiede._ergebnis == schwert, "das gehobene Teil bleibt gewählt, der Knopf ist gesperrt und hält den Fokus")
	schmiede._nachschmieden()
	_check(amulett.item_level == 8 and gs.gold == 1000000 - int(kosten["gold"]), "ein weiterer Druck hebt nichts anderes")
	raus = _ausserhalb(schmiede)
	_check(raus.is_empty(), "mit Ergebnis: alles im Bild %s" % [raus.slice(0, 3)])
	# Nichts zu heben: ein Satz statt einer leeren Liste.
	amulett.item_level = 34
	schmiede._ergebnis = null
	schmiede._refresh()
	await _bilder(3)
	_check(schmiede._tat_knopf == null and _text_da(schmiede, Loc.pick("liegt unter Level 34", "is below level 34")), "nichts unter Party-Level: der Reiter sagt es")
	schmiede.queue_free()
	await _bilder(2)


func _test_reiter_praegen(gs: Node, sprache: String) -> void:
	print("Schmiede, Reiter Prägen (%s):" % sprache)
	_vorbereiten(gs)
	for held: Combatant in gs.party:
		held.equipment.clear()
	gs.grosse_bosse = {}
	gs.echo = {}
	gs.essenzen_verbraucht = {}
	var ring := _item(&"ring", 20, [&"boss_troll_regen"])
	var panzer := _item(&"ruestung_schwer", 20, [])
	gs.inventory.assign([panzer, ring])
	var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
	root.add_child(schmiede)
	await _bilder(3)
	schmiede._tabs[&"praegen"].pressed.emit()
	await _bilder(3)
	_check(schmiede._tat_knopf == null and _text_da(schmiede, Loc.pick("Noch keine Boss-Essenz", "No boss essence yet")), "ohne Essenz: der Reiter sagt es")
	_essenzen_geben(gs)
	schmiede._refresh()
	await _bilder(3)
	var essenzen: OptionButton = schmiede._links.find_children("*", "OptionButton", true, false)[0]
	_check(essenzen.item_count == 2 and essenzen.get_item_text(0) == GrosseBosse.essenz_name(&"ahnin") + " ×3"
		and essenzen.get_item_text(1) == GrosseBosse.essenz_name(&"koenig") + " ×1" and schmiede._praege_boss == &"ahnin",
		"zwei Essenzen mit Zahl zur Wahl: %s, %s" % [essenzen.get_item_text(0), essenzen.get_item_text(1)])
	_check(schmiede._praege_affix == &"boss_kristall_splitter" and schmiede._praege_item == panzer, "erster Affix, erstes passendes Teil")
	# Der zweite Affix passt nur auf Waffe, Nebenhand und Schmuck.
	schmiede._praege_waehlen(&"ahnin", &"boss_kristall_glanz", panzer)
	await _bilder(3)
	_check(schmiede._praege_item == ring and _text_da(schmiede, Loc.pick("Wird ersetzt:", "Will be replaced:")), "nur passende Teile; der vorhandene Boss-Affix ist angekündigt")
	_check((schmiede._tat_knopf as Button).text.contains("%d G" % Smith.praege_kosten(ring, &"ahnin")["gold"]) and _ohne_scrollen_da(schmiede),
		"Knopf mit Preis ohne Scrollen im Bild")
	var raus := _ausserhalb(schmiede)
	_check(raus.is_empty(), "alles im Bild %s" % [raus.slice(0, 3)])
	var gold: int = gs.gold
	schmiede._tat_knopf.grab_focus()
	schmiede._tat_knopf.pressed.emit()
	await _bilder(3)
	_check(gs.essenzen_frei(&"ahnin") == 3 and gs.gold == gold and (schmiede._tat_knopf as Button).text.begins_with(Loc.pick("Wirklich?", "Really?"))
		and root.gui_get_focus_owner() == schmiede._tat_knopf, "der erste Druck fragt nur nach")
	_check(_ohne_scrollen_da(schmiede), "auch die Rückfrage steht ohne Scrollen im Bild")
	schmiede._tat_knopf.pressed.emit()
	await _bilder(3)
	_check(gs.essenzen_frei(&"ahnin") == 3 and gs.gold == gold, "ein Druck sofort nach der Rückfrage zählt nicht")
	# Eine andere Wahl nimmt die Rückfrage zurück.
	schmiede._praege_waehlen(&"ahnin", &"boss_kristall_splitter", ring)
	await _bilder(3)
	_check(schmiede._fragt == "" and not (schmiede._tat_knopf as Button).text.begins_with(Loc.pick("Wirklich?", "Really?")), "eine andere Wahl nimmt die Rückfrage zurück")
	schmiede._tat_knopf.pressed.emit()
	await _bilder(3)
	await _warte_frage()
	schmiede._tat_knopf.pressed.emit()
	await _bilder(3)
	_check(ring.affixes.size() == 1 and ring.affixes[0].id == &"boss_kristall_splitter" and ring.essenz == &"ahnin" and gs.essenzen_frei(&"ahnin") == 2
		and gs.gold < gold and schmiede._ergebnis == ring, "der zweite Druck prägt und ersetzt")
	_check(root.gui_get_focus_owner() == schmiede._tat_knopf and schmiede._fragt == "", "der Fokus bleibt am Knopf, ein weiterer Druck fragt neu")
	raus = _ausserhalb(schmiede)
	_check(raus.is_empty(), "mit Ergebnis: alles im Bild %s" % [raus.slice(0, 3)])
	schmiede.queue_free()
	await _bilder(2)
	gs.grosse_bosse = {}
	gs.echo = {}
	gs.essenzen_verbraucht = {}


## Dieselben Bilder bei Oberfläche 1,3: nichts darf aus dem Bild ragen.
func _test_layout(gs: Node) -> void:
	print("Schmiede bei Oberfläche 1,3:")
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		ItemLibrary.reset_cache()
		_vorbereiten(gs)
		for held: Combatant in gs.party:
			held.level = 34  # sonst gäbe es nichts nachzuschmieden
		var ziel := _item(&"schwert", 20, [&"flammend", &"robust", &"abwehr"], Enums.Rarity.EPIC)
		gs.inventory.append(ziel)
		var schmiede: Node = load("res://scenes/hub/smith.tscn").instantiate()
		root.add_child(schmiede)
		await _bilder(3)
		_essenzen_geben(gs)
		for reiter in [&"neu_wuerfeln", &"nachschmieden", &"praegen", &"zerlegen", &"affix_setzen"]:
			schmiede._tabs[reiter].pressed.emit()
			await _bilder(3)
			var raus := _ausserhalb(schmiede)
			_check(raus.is_empty(), "%s %s bei 1,3: alles im Bild %s" % [sprache, reiter, raus.slice(0, 3)])
			if reiter in [&"nachschmieden", &"praegen"]:
				# Mit und ohne Gold: Auch der gesperrte Knopf zeigt seinen Preis.
				gs.add_material(&"mithrilerz", 5)
				for gold in [1000000, 0]:
					gs.gold = gold
					schmiede._tabs[reiter].pressed.emit()
					await _bilder(3)
					(_scroll_vorfahr(schmiede._tat_knopf) as ScrollContainer).scroll_vertical = 0
					await _bilder(2)
					schmiede._tat_knopf.grab_focus()
					await _bilder(3)
					_check((schmiede._tat_knopf as Button).disabled == (gold == 0) and root.gui_get_focus_owner() == schmiede._tat_knopf
						and _im_blick(schmiede._tat_knopf), "%s %s bei 1,3, %d G: der Fokus holt den Knopf ins Bild" % [sprache, reiter, gold])
				gs.gold = 1000000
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
