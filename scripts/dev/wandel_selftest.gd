extends SceneTree
## Headless-Selbsttest für die Wandel-Affixe (Funde, die Skills verändern):
## Katalog, Würfeln, Anzahl-Regeln, die sechs Wirkungen mit Preis und Grenze,
## Gegner/Bosse, Anzeige, Speichern.
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/wandel_selftest.gd

var failures := 0
var _log: Array[String] = []


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_katalog()
	_test_wuerfeln()
	_test_anzahl_regeln()
	_test_nur_helden()
	_test_weitergabe()
	_test_bedachtheit()
	_test_abwechslung()
	_test_aufschub()
	_test_verglueh()
	_test_streifschuss()
	_test_kein_wandel_aus_wandel()
	_test_gleichzeitige_tode()
	_test_anzeige_und_schutz()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Wandel-Tests bestanden")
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


# --- Bausteine ---------------------------------------------------------------------

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _battle(seed_value := 1) -> Battle:
	var battle := Battle.new()
	battle.crit_enabled = false
	battle.rng.seed = seed_value
	_log.clear()
	battle.log_line.connect(func(text: String) -> void: _log.append(text))
	return battle


## Item mit genau dem Wandel-Affix (feste Güte `roll`).
func _wandel_item(base_id: StringName, wandel_id: StringName, roll := 1.0, level := 60) -> ItemInstance:
	var item := ItemLibrary.make_item(base_id, level)
	item.rarity = Enums.Rarity.RARE
	item.affixes.append(ItemLibrary.get_affix(wandel_id))
	item.affix_rolls.append(roll)
	return item


func _held(items: Array = [], held_name := "Held") -> Combatant:
	var stats := StatBlock.new()
	for stat in StatBlock.STAT_NAMES:
		stats.set(stat, 10)
	var held := Combatant.create(held_name, stats, true)
	held.level = 30
	held.innate_weapon_damage = 40
	held.innate_spell_damage = 40
	for item in items:
		held.equip(item)
	held.recompute_derived()
	held.hp = held.max_hp
	held.max_mp = 5000
	held.mp = held.max_mp
	return held


## Kontrollheld: derselbe Ring-Grundwert wie bei den Wandel-Trägern, aber ohne Affix —
## so unterscheiden sich Schaden und Kosten nur durch den Wandel.
func _kontrolle(basis: StringName = &"ring") -> Combatant:
	return _held([ItemLibrary.make_item(basis, 60)], "Kontrolle")


## Zieht ein Teil an und stellt MP/HP wieder voll (equip rechnet die Werte neu).
func _ausruesten(held: Combatant, item: ItemInstance) -> void:
	held.equip(item)
	held.max_mp = 5000
	held.mp = held.max_mp
	held.hp = held.max_hp


func _gegner(gegner_name: String, hp := 100000) -> Combatant:
	var stats := StatBlock.new()
	var gegner := Combatant.create(gegner_name, stats, false)
	gegner.level = 30
	gegner.max_hp = hp
	gegner.hp = hp
	gegner.armor = 0
	gegner.magic_resist = 0
	return gegner


func _skill(ids: Array, skill_name := "Test") -> Skill:
	var skill := Skill.new()
	skill.display_name = skill_name
	for id in ids:
		skill.blocks.append(BlockLibrary.get_block(id))
	return skill


func _wandel_ids(wandel: Array[Affix]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for affix in wandel:
		ids.append(affix.klotz_wirkung)
	return ids


func _wuerfeln(base_id: StringName, rarity: Enums.Rarity, level: int, anzahl: int, seed_value: int) -> Array[ItemInstance]:
	var rng := _rng(seed_value)
	var items: Array[ItemInstance] = []
	for i in anzahl:
		var item := ItemLibrary.make_item(base_id, level)
		item.rarity = rarity
		LootGenerator.apply_random_affixes(item, rng)
		items.append(item)
	return items


func _wandel_anzahl(item: ItemInstance) -> int:
	var anzahl := 0
	for affix in item.affixes:
		if affix.ist_wandel():
			anzahl += 1
	return anzahl


# --- Katalog -----------------------------------------------------------------------

func _test_katalog() -> void:
	print("Katalog:")
	var alle := ItemLibrary.wandel_affixes_for_tier(9999)
	_check(alle.size() == 6, "sechs Wandel-Affixe (%d)" % alle.size())
	var ids := _wandel_ids(alle)
	var vollstaendig := true
	for id in Wandel.ALLE:
		vollstaendig = vollstaendig and id in ids
	_check(vollstaendig and Wandel.ALLE.size() == 6, "alle sechs Wandel-IDs sind im Katalog")
	var preise := true
	var skill_affixe := true
	for affix in alle:
		preise = preise and affix.preis_art != &"" and affix.preis_wert > 0
		skill_affixe = skill_affixe and affix.ist_skill_affix() and affix.ist_wandel() \
			and affix.id == affix.klotz_wirkung
	_check(preise, "jeder Wandel trägt einen festen Preis (Art und Wert)")
	_check(skill_affixe, "Wandel sind Skill-Affixe mit ihrer ID als Wirkung")
	var skill_pool := ItemLibrary.skill_affixes_for_tier(9999)
	var frei := true
	for affix in skill_pool:
		frei = frei and not affix.ist_wandel()
	_check(frei and skill_pool.size() <= 25, "der Skill-Affix-Pool bleibt ohne Wandel (%d)" % skill_pool.size())
	var werte_pool := ItemLibrary.affixes_for_tier(9999, true) + ItemLibrary.affixes_for_tier(9999, false)
	var kein_wandel := true
	for affix in werte_pool:
		kein_wandel = kein_wandel and not affix.ist_wandel()
	_check(kein_wandel, "die Werte-Pools enthalten keinen Wandel")
	# Mindeststufen: späte Klötze erst ab ihrem Freischaltlevel.
	_check(ItemLibrary.wandel_affixes_for_tier(9).is_empty(), "unter Stufe 10 fällt kein Wandel")
	_check(ItemLibrary.wandel_affixes_for_tier(10).size() == 4, "Stufe 10: vier Wandel (%d)"
		% ItemLibrary.wandel_affixes_for_tier(10).size())
	_check(not Wandel.WEITERGABE in _wandel_ids(ItemLibrary.wandel_affixes_for_tier(19))
		and Wandel.WEITERGABE in _wandel_ids(ItemLibrary.wandel_affixes_for_tier(20)),
		"Weitergabe (Verlangsamen) erst ab Stufe 20")
	_check(not Wandel.VERGLUEHT in _wandel_ids(ItemLibrary.wandel_affixes_for_tier(31))
		and Wandel.VERGLUEHT in _wandel_ids(ItemLibrary.wandel_affixes_for_tier(32)),
		"Verglühen (Beschwörung) erst ab Stufe 32")
	# Würfel: feste Wandel rollen nicht, die übrigen ×1,0–1,6.
	var fest := true
	var rollt := true
	for affix in alle:
		if affix.klotz_wirkung in [Wandel.WEITERGABE, Wandel.BEDACHT]:
			fest = fest and not affix.rollt() and affix.grundwert() == 0
		else:
			rollt = rollt and affix.rollt() and affix.grundwert() > 0
	_check(fest, "Weitergabe und Bedachtheit sind fest (kein Roll, kein Zahlenwert)")
	_check(rollt, "Abwechslung, Aufschub, Verglühen und Streifschuss tragen eine rollende Zahl")
	var abwechslung := ItemLibrary.get_affix(Wandel.ABWECHSLUNG)
	_check(LootGenerator.wert_spanne(abwechslung.grundwert()) == Vector2(15, 24), "Abwechslung rollt 15–24 %")
	_check(LootGenerator.wert_spanne(ItemLibrary.get_affix(Wandel.AUFSCHUB).grundwert()) == Vector2(20, 32),
		"Aufschub rollt 20–32 %")
	_check(LootGenerator.wert_spanne(ItemLibrary.get_affix(Wandel.VERGLUEHT).grundwert()) == Vector2(150, 240),
		"Verglühen rollt 150–240 %")
	_check(LootGenerator.wert_spanne(ItemLibrary.get_affix(Wandel.STREIFSCHUSS).grundwert()) == Vector2(30, 48),
		"Streifschuss rollt 30–48 %")
	# Höchstens ein Wandel je Item.
	var a := ItemLibrary.get_affix(Wandel.WEITERGABE)
	var b := ItemLibrary.get_affix(Wandel.BEDACHT)
	var normal := ItemLibrary.get_affix(&"s_salve_1")
	_check(a.konflikt(b) and b.konflikt(a) and a.konflikt(a), "zwei Wandel schließen sich auf einem Item aus")
	_check(not a.konflikt(normal) and not normal.konflikt(a), "Wandel und ein gewöhnlicher Skill-Affix vertragen sich")


# --- Würfeln -----------------------------------------------------------------------

func _test_wuerfeln() -> void:
	print("Würfeln:")
	for rarity in [Enums.Rarity.COMMON, Enums.Rarity.MAGIC]:
		var ohne := 0
		for item in _wuerfeln(&"ring", rarity, 60, 3000, 11):
			ohne += _wandel_anzahl(item)
		_check(ohne == 0, "%s: nie ein Wandel (%d)" % [LootGenerator.rarity_name(rarity), ohne])
	var niedrig := 0
	for item in _wuerfeln(&"ring", Enums.Rarity.LEGENDARY, 9, 2000, 12):
		niedrig += _wandel_anzahl(item)
	_check(niedrig == 0, "unter Kartenstufe 10 fällt kein Wandel (%d)" % niedrig)
	# Selten, Ring (alle sechs möglich), Stufe 60: zwei Plätze zu je 6 %.
	var seltene := _wuerfeln(&"ring", Enums.Rarity.RARE, 60, 8000, 13)
	var mit := 0
	var mehr := 0
	for item in seltene:
		var n := _wandel_anzahl(item)
		mit += 1 if n > 0 else 0
		mehr += 1 if n > 1 else 0
	var anteil := float(mit) / seltene.size()
	_check(anteil > 0.09 and anteil < 0.14, "Selten: rund 11 %% der Teile tragen einen Wandel (%.1f %%)" % (100.0 * anteil))
	_check(mehr == 0, "Selten: nie zwei Wandel auf einem Teil (%d)" % mehr)
	var legendaere := _wuerfeln(&"ring", Enums.Rarity.LEGENDARY, 60, 4000, 14)
	var legendaer_mit := 0
	var legendaer_mehr := 0
	var plaetze_voll := true
	for item in legendaere:
		var n := _wandel_anzahl(item)
		legendaer_mit += 1 if n > 0 else 0
		legendaer_mehr += 1 if n > 1 else 0
		plaetze_voll = plaetze_voll and item.affixes.size() >= 4
	_check(legendaer_mit > 0 and legendaer_mehr == 0, "Legendär: Wandel fallen, nie zwei auf einem Teil (%d/%d)"
		% [legendaer_mit, legendaer_mehr])
	_check(plaetze_voll, "ein Wandel belegt einen normalen Affix-Platz (Legendär bleibt bei 4 Affixen)")
	# Anteil an allen Funden (Gewichte der Seltenheiten).
	var rng := _rng(15)
	var funde := 0
	var funde_mit := 0
	for i in 20000:
		var item := ItemLibrary.make_item(&"ring", 60)
		item.rarity = LootGenerator.roll_rarity(rng)
		LootGenerator.apply_random_affixes(item, rng)
		funde += 1
		funde_mit += 1 if _wandel_anzahl(item) > 0 else 0
	var gesamt := float(funde_mit) / funde
	_check(gesamt > 0.025 and gesamt < 0.05, "rund 3,5 %% aller Funde tragen einen Wandel (%.2f %%)" % (100.0 * gesamt))
	# Stufen-Grenzen beim Würfeln selbst.
	var gesehen_20 := {}
	for item in _wuerfeln(&"ring", Enums.Rarity.LEGENDARY, 19, 3000, 16):
		for affix in item.affixes:
			if affix.ist_wandel():
				gesehen_20[affix.klotz_wirkung] = true
	_check(not gesehen_20.has(Wandel.WEITERGABE) and not gesehen_20.has(Wandel.VERGLUEHT) and gesehen_20.size() > 0,
		"Stufe 19: weder Weitergabe noch Verglühen, aber andere Wandel")
	var gesehen_32 := {}
	for item in _wuerfeln(&"ring", Enums.Rarity.LEGENDARY, 32, 6000, 17):
		for affix in item.affixes:
			if affix.ist_wandel():
				gesehen_32[affix.klotz_wirkung] = true
	_check(gesehen_32.size() == 6, "Stufe 32: alle sechs Wandel fallen (%d)" % gesehen_32.size())
	# Roll nur auf der Zahl, Preis und Regel fest.
	var rolls_ok := true
	var spanne_ok := true
	for item in _wuerfeln(&"ring", Enums.Rarity.LEGENDARY, 60, 3000, 18):
		for i in item.affixes.size():
			var affix := item.affixes[i]
			if not affix.ist_wandel():
				continue
			var roll := item.affix_roll(i)
			if affix.rollt():
				rolls_ok = rolls_ok and roll >= 1.0 and roll <= 1.6
				var wert := item.affix_wert(i)
				var spanne := LootGenerator.wert_spanne(affix.grundwert())
				spanne_ok = spanne_ok and wert >= spanne.x and wert <= spanne.y
			else:
				rolls_ok = rolls_ok and is_equal_approx(roll, 1.0)
	_check(rolls_ok, "der Qualitätswurf (1,0–1,6) wirkt nur auf rollende Wandel, feste bleiben bei 1,0")
	_check(spanne_ok, "der Wirkwert liegt in der Spanne des Affixes")
	var preis_fest := true
	var item_a := _wandel_item(&"ring", Wandel.STREIFSCHUSS, 1.0)
	var item_b := _wandel_item(&"ring", Wandel.STREIFSCHUSS, 1.6)
	preis_fest = item_a.affixes[0].preis_wert == item_b.affixes[0].preis_wert
	_check(preis_fest and item_a.affix_wert(0) == 30 and item_b.affix_wert(0) == 48,
		"Streifschuss: Wirkwert 30 bis 48, Preis +15 %% MP fest (%d/%d)" % [item_a.affix_wert(0), item_b.affixes[0].preis_wert])
	# Schmiede: Neuwürfeln würfelt den Wandel mit neu.
	var item := _wandel_item(&"ring", Wandel.STREIFSCHUSS, 1.3)
	var zweiter := ItemLibrary.get_affix(&"s_salve_1")
	item.affixes.append(zweiter)
	item.affix_rolls.append(1.0)
	var rng2 := _rng(19)
	var behalten := 0
	var gueltig := true
	for i in 300:
		Smith.reroll(item, rng2)
		behalten += _wandel_anzahl(item)
		gueltig = gueltig and item.affixes.size() == 2 and _wandel_anzahl(item) <= 1
	_check(gueltig and behalten < 300 and behalten > 0,
		"Neuwürfeln: der Wandel wird mit neu gewürfelt (%d von 300 behalten ihn)" % behalten)


# --- Anzahl-Regeln ------------------------------------------------------------------

func _test_anzahl_regeln() -> void:
	print("Anzahl je Held:")
	var ring := _wandel_item(&"ring", Wandel.BEDACHT)
	var amulett := _wandel_item(&"amulett", Wandel.ABWECHSLUNG)
	var waffe := _wandel_item(&"schwert", Wandel.STREIFSCHUSS)
	var held := _held([waffe, ring, amulett])
	var ids := Wandel.wirksame_ids(held)
	_check(ids.size() == Wandel.MAX_JE_HELD, "drei verschiedene Wandel getragen: höchstens %d wirken (%d)"
		% [Wandel.MAX_JE_HELD, ids.size()])
	var plaetze: Array = held.equipment.keys()
	plaetze.sort()
	var erwartet: Array[StringName] = []
	for slot in plaetze:
		var wandel_id: StringName = (held.equipment[slot] as ItemInstance).affixes[0].klotz_wirkung
		if not wandel_id in erwartet and erwartet.size() < Wandel.MAX_JE_HELD:
			erwartet.append(wandel_id)
	_check(ids == erwartet, "es zählen die ersten Plätze in fester Reihenfolge")
	_check(Wandel.wirksame_ids(held) == ids, "das Ergebnis ist bei jedem Aufruf gleich")
	var dritter: StringName = &""
	for id in [Wandel.BEDACHT, Wandel.ABWECHSLUNG, Wandel.STREIFSCHUSS]:
		if not id in ids:
			dritter = id
	_check(dritter != &"" and not Wandel.aktiv(held, dritter), "der dritte Wandel wirkt nicht (%s)" % dritter)
	var boni_gesamt := 0
	var einzel := _skill([&"src_weapon"])
	for eintrag in held.skill_boni(einzel):
		if (eintrag["affix"] as Affix).ist_wandel():
			boni_gesamt += 1
	_check(boni_gesamt <= Wandel.MAX_JE_HELD, "auch die Skill-Boni zeigen höchstens zwei Wandel")
	# Gleiche Art auf zwei Items zählt einmal (der bessere Wurf gilt, keine Summe).
	var ring1 := _wandel_item(&"ring", Wandel.ABWECHSLUNG, 1.0)
	var ring2 := _wandel_item(&"ring", Wandel.ABWECHSLUNG, 1.6)
	var doppelt := _held([ring1, ring2])
	_check(Wandel.wirksame_ids(doppelt).size() == 1, "dieselbe Art zweimal getragen: eine Art")
	var beste := Wandel.eintrag(doppelt, Wandel.ABWECHSLUNG)
	_check(int(beste["wert"]) == 24, "es gilt der bessere Wurf, nicht die Summe (%d)" % int(beste["wert"]))
	var skill := _skill([&"src_weapon"])
	doppelt.wandel_letzter = _skill([&"src_spell"], "Anderer")
	_check(is_equal_approx(Wandel.rabatt(doppelt, skill), 24.0), "der Rabatt addiert nicht (24 %, nicht 39 %)")
	var nur_eins := 0
	for eintrag in doppelt.skill_boni(skill):
		nur_eins += 1 if (eintrag["affix"] as Affix).ist_wandel() else 0
	_check(nur_eins == 1, "die Skill-Boni führen die Art nur einmal")


func _test_nur_helden() -> void:
	print("Nur Helden:")
	var skill := _skill([&"src_weapon"])
	var gegner := _gegner("Gegner")
	gegner.equip(_wandel_item(&"ring", Wandel.STREIFSCHUSS))
	_check(Wandel.wirksame(gegner).is_empty(), "ein Gegner erbt keinen Wandel, auch mit dem Teil in der Hand")
	_check(is_equal_approx(Wandel.kosten_faktor(gegner, skill), 1.0) and gegner.skill_boni(skill).is_empty(),
		"Gegner: kein Preis, keine Skill-Boni")
	var held := _held([_wandel_item(&"ring", Wandel.VERGLUEHT)])
	var summon := _held([_wandel_item(&"ring", Wandel.STREIFSCHUSS)], "Wolf")
	summon.is_summon = true
	_check(Wandel.wirksame(summon).is_empty(), "eine Beschwörung trägt keine Wandel")
	_check(Wandel.wirksame(null).is_empty() and Wandel.wirksame_ids(null).is_empty(), "ohne Kämpfer: nichts, kein Absturz")
	_check(not Wandel.aktiv(null, Wandel.BEDACHT) and Wandel.tooltip(null, skill).is_empty()
		and Wandel.verteidigen_text(null).is_empty(), "Anzeige-Hilfen vertragen null")
	_check(is_equal_approx(Wandel.kosten_faktor(held, null), 1.0) and Wandel.rabatt(null, skill) == 0.0,
		"Kosten-Hilfen vertragen null")
	# Boss-Merkmale: ein Boss bekommt durch Wandel nichts dazu.
	var boss := _gegner("Boss")
	boss.is_boss = true
	boss.equip(_wandel_item(&"ring", Wandel.BEDACHT))
	_check(Wandel.wirksame(boss).is_empty(), "ein Boss erbt keinen Wandel")


# --- Weitergabe ---------------------------------------------------------------------

func _verlangsamen_auf(battle: Battle, held: Combatant, skill: Skill, ziel: Combatant) -> void:
	battle._skill_boni_setzen(held, skill)
	for effect in skill.get_effect_blocks():
		battle._effekt_anwenden(held, effect, ziel, 0)
	battle._skill_boni_setzen(null, null)


func _test_weitergabe() -> void:
	print("Weitergabe:")
	var slow_skill := _skill([&"src_weapon", &"eff_slow"], "Lähmen")
	var kontrolle := _kontrolle()
	var held := _held([_wandel_item(&"ring", Wandel.WEITERGABE)])
	var e1 := _gegner("E1")
	var e2 := _gegner("E2")
	var e3 := _gegner("Hüter")
	e3.ist_bossgegner = true
	var e4 := _gegner("E4")
	var battle := _battle()
	battle.start([held, kontrolle], [e1, e2, e3, e4])
	_verlangsamen_auf(battle, kontrolle, slow_skill, e2)
	var ohne := e2.get_status(Enums.Status.SLOW)
	_check(not ohne.is_empty() and int(ohne["turns"]) == 2 and not ohne.has("weitergabe"),
		"ohne Wandel: Verlangsamen hält 2 Runden und ist nicht weitergabefähig")
	_verlangsamen_auf(battle, held, slow_skill, e1)
	var mit := e1.get_status(Enums.Status.SLOW)
	_check(not mit.is_empty() and int(mit["turns"]) == 1 and bool(mit.get("weitergabe", false)),
		"Preis: mit Weitergabe 1 Runde kürzer (1 statt 2), markiert")
	_check(Wandel.dauer_abzug(held, slow_skill) == 1 and Wandel.dauer_abzug(held, _skill([&"src_weapon"])) == 0,
		"der Abzug gilt nur für Skills mit Verlangsamen")
	# Tod des Verlangsamten: die Verlangsamung geht auf einen lebenden Nicht-Boss über.
	e1.hp = 0
	battle._check_battle_end()
	var traeger: Array[Combatant] = []
	for gegner in [e2, e3, e4]:
		if gegner.has_status(Enums.Status.SLOW) and gegner != e2:
			traeger.append(gegner)
	_check(traeger.size() == 1 and traeger[0] == e4, "Weitergabe: sie geht auf den einzigen Nicht-Boss ohne Verlangsamung (E4)")
	var neu := e4.get_status(Enums.Status.SLOW)
	_check(not neu.is_empty() and int(neu.get("stufe", 0)) == 1 and not neu.has("weitergabe") and int(neu["turns"]) >= 1,
		"Grenze: Stufe 1, Restdauer, ohne Markierung")
	_check(not e3.has_status(Enums.Status.SLOW), "ein Boss bekommt sie nie")
	_check(int(e2.get_status(Enums.Status.SLOW)["turns"]) == 2, "E2 behält seine eigene Verlangsamung unverändert")
	# Kein Kettensprung: der Träger ohne Markierung gibt nichts weiter.
	var e5 := _gegner("E5")
	battle.enemies.append(e5)
	e4.hp = 0
	battle._check_battle_end()
	_check(not e5.has_status(Enums.Status.SLOW), "kein Kettensprung (einmal je Tod, übergebene Verlangsamung ohne Markierung)")
	# Eine Verlangsamung ohne Wandel wandert nie.
	var e6 := _gegner("E6")
	var e7 := _gegner("E7")
	var b2 := _battle()
	b2.start([kontrolle], [e6, e7])
	_verlangsamen_auf(b2, kontrolle, slow_skill, e6)
	e6.hp = 0
	b2._check_battle_end()
	_check(not e7.has_status(Enums.Status.SLOW), "Verlangsamung ohne Weitergabe bleibt beim Gefallenen")
	# Das Echo bekommt keinen Wandel.
	b2._skill_boni_setzen(held, slow_skill, false)
	_check(b2._bonus_dauer == 0 and not b2._weitergabe, "Echo: weder Preis noch Weitergabe")
	b2._skill_boni_setzen(held, slow_skill)
	_check(b2._bonus_dauer == -1 and b2._weitergabe, "ohne Echo: −1 Runde und Weitergabe aktiv")
	b2._skill_boni_setzen(null, null)
	_check(b2._bonus_dauer == 0 and not b2._weitergabe, "nach dem Skill ist alles zurückgesetzt")
	# Mindestdauer 1.
	var kurz := _skill([&"src_weapon", &"eff_slow"])
	var e8 := _gegner("E8")
	b2.enemies.append(e8)
	b2._bonus_dauer = -5
	for effect in kurz.get_effect_blocks():
		b2._effekt_anwenden(held, effect, e8, 0)
	b2._bonus_dauer = 0
	_check(int(e8.get_status(Enums.Status.SLOW)["turns"]) == 1, "die Wirkdauer sinkt nie unter 1 Runde")


# --- Bedachtheit --------------------------------------------------------------------

func _test_bedachtheit() -> void:
	print("Bedachtheit:")
	var kontrolle := _kontrolle()
	var held := _held([_wandel_item(&"ring", Wandel.BEDACHT)])
	var battle := _battle()
	battle.start([held, kontrolle], [_gegner("E")])
	battle.defend(kontrolle)
	_check(int(kontrolle.get_status(Enums.Status.GUARD)["potency"]) == 50 and not kontrolle.has_status(Enums.Status.FOCUS)
		and not kontrolle.has_status(Enums.Status.SLOW), "ohne Wandel: Verteidigen mindert 50 %, keine Konzentration, kein Tempo-Abzug")
	var tempo := held.effective_speed()
	battle.defend(held)
	_check(int(held.get_status(Enums.Status.GUARD)["potency"]) == 35 and Wandel.BEDACHT_SCHUTZ == 35,
		"Preis: Verteidigen mindert nur 35 %% statt 50 %%")
	var fokus := held.get_status(Enums.Status.FOCUS)
	_check(not fokus.is_empty() and int(fokus["potency"]) == 100 and int(fokus["turns"]) == 2,
		"Wirkung: +100 % Konzentration für den nächsten eigenen Zug")
	var slow := held.get_status(Enums.Status.SLOW)
	_check(not slow.is_empty() and int(slow["potency"]) == 15 and int(slow["turns"]) == 1,
		"Preis: Tempo −15 %% bis zum nächsten Zug")
	_check(held.effective_speed() < tempo and absf(float(held.effective_speed()) / tempo - 0.85) < 0.02,
		"das Tempo sinkt wirklich um 15 %% (%d von %d)" % [held.effective_speed(), tempo])
	battle.defend(held)
	_check(int(held.get_status(Enums.Status.FOCUS)["potency"]) == 100, "Grenze: nie über +100 % aus dieser Quelle")
	# Ein bestehendes Konzentrieren (bis +200 %) bleibt unberührt.
	var b2 := _battle()
	var h2 := _held([_wandel_item(&"ring", Wandel.BEDACHT)])
	b2.start([h2], [_gegner("E")])
	b2.concentrate(h2)
	b2.concentrate(h2)
	b2.defend(h2)
	_check(int(h2.get_status(Enums.Status.FOCUS)["potency"]) == 200, "Konzentrieren (+200 %) wird nicht überschrieben")
	# Der Fokus hält bis zum nächsten eigenen Zug; Tempo-Abzug und Haltung enden dort.
	var b3 := _battle()
	var h3 := _held([_wandel_item(&"ring", Wandel.BEDACHT)])
	b3.start([h3], [_gegner("E")])
	b3.defend(h3)
	b3._process_turn_start(h3)
	_check(h3.has_status(Enums.Status.FOCUS) and not h3.has_status(Enums.Status.SLOW)
		and not h3.has_status(Enums.Status.GUARD), "im nächsten eigenen Zug: Konzentration da, Tempo-Abzug und Haltung vorbei")
	b3._process_turn_start(h3)
	_check(not h3.has_status(Enums.Status.FOCUS), "ungenutzt verfällt sie nach diesem Zug")
	# Der Fokus verstärkt den nächsten Angriff wirklich (Bedachtheit macht Verteidigen produktiv).
	var b4 := _battle()
	var h4 := _held([_wandel_item(&"ring", Wandel.BEDACHT)])
	var z4 := _gegner("Z")
	b4.start([h4], [z4])
	var angriff := _skill([&"src_weapon"])
	b4.use_skill(h4, angriff, z4)
	var normal_schaden := z4.max_hp - z4.hp
	z4.hp = z4.max_hp
	b4.defend(h4)
	b4.use_skill(h4, angriff, z4)
	var mit_fokus := z4.max_hp - z4.hp
	_check(mit_fokus > normal_schaden * 1.8 and mit_fokus < normal_schaden * 2.2,
		"der nächste Angriff trifft doppelt (%d gegen %d)" % [mit_fokus, normal_schaden])
	_check(Wandel.verteidigen_text(held) != "" and Wandel.verteidigen_text(kontrolle) == "",
		"Tooltip von Verteidigen nur mit Bedachtheit")


# --- Abwechslung --------------------------------------------------------------------

func _test_abwechslung() -> void:
	print("Abwechslung:")
	var kontrolle := _kontrolle()
	var held := _held([_wandel_item(&"ring", Wandel.ABWECHSLUNG, 1.0)])
	var a := _skill([&"src_weapon"], "A")
	var b := _skill([&"src_spell"], "B")
	var basis_a := float(a.get_mp_cost(kontrolle))
	var basis_b := float(b.get_mp_cost(kontrolle))
	_check(a.get_mp_cost(held) == a.get_mp_cost(kontrolle) and b.get_mp_cost(held) == b.get_mp_cost(kontrolle),
		"ohne zuletzt gewirkten Skill: kein Rabatt und kein Aufschlag (Feldzauber unberührt)")
	var battle := _battle()
	var e := _gegner("E")
	battle.start([held, kontrolle], [e])
	var vorher := held.mp
	var kosten_a := a.get_mp_cost(held)
	battle.use_skill(held, a, e)
	_check(vorher - held.mp == kosten_a, "A kostet beim ersten Wirken, was die Vorschau zeigt (%d)" % kosten_a)
	_check(held.wandel_letzter == a, "der Held merkt sich den letzten Skill")
	var kosten_b := b.get_mp_cost(held)
	_check(absf(kosten_b - basis_b * 0.85) <= 1.0, "anderer Skill: 15 %% weniger MP (%d statt %d)" % [kosten_b, int(basis_b)])
	var kosten_a2 := a.get_mp_cost(held)
	_check(absf(kosten_a2 - basis_a * 1.25) <= 1.0, "derselbe Skill zweimal in Folge: 25 %% mehr MP (%d statt %d)" % [kosten_a2, int(basis_a)])
	var mp0 := held.mp
	battle.use_skill(held, b, e)
	_check(mp0 - held.mp == kosten_b, "abgezogene MP = Vorschau (%d)" % kosten_b)
	_check(held.wandel_letzter == b and a.get_mp_cost(held) < basis_a, "nach dem Wechsel wieder A mit Rabatt")
	var mp1 := held.mp
	var kosten_b2 := b.get_mp_cost(held)
	battle.use_skill(held, b, e)
	_check(mp1 - held.mp == kosten_b2 and kosten_b2 > basis_b, "Wiederholung: Aufschlag wird wirklich abgezogen (%d)" % kosten_b2)
	# Die Kontrolle ohne Wandel zahlt immer gleich viel.
	battle.use_skill(kontrolle, a, e)
	_check(a.get_mp_cost(kontrolle) == int(basis_a) and b.get_mp_cost(kontrolle) == int(basis_b), "ohne Wandel ändert sich nichts")
	# Deckel: Rabatt zählt in die 50 % der Skill-Affixe.
	var viele := _held([_wandel_item(&"ring", Wandel.ABWECHSLUNG, 1.6)])
	var weite := ItemLibrary.make_item(&"schwert", 60)
	for id in [&"s_weite_1", &"s_weite_2"]:
		weite.affixes.append(ItemLibrary.get_affix(id))
		weite.affix_rolls.append(1.6)
	_ausruesten(viele, weite)
	var kontrolle_deckel := _kontrolle()
	_ausruesten(kontrolle_deckel, ItemLibrary.make_item(&"schwert", 60))
	var aoe := _skill([&"src_weapon", &"form_aoe"], "AoE")
	viele.wandel_letzter = a
	var ohne_deckel := (viele.skill_bonus(aoe, &"mp") + Wandel.rabatt(viele, aoe))
	_check(ohne_deckel > 50.0, "Testaufbau: Summe über 50 %% (%.0f)" % ohne_deckel)
	var kontrolle_aoe := float(aoe.get_mp_cost(kontrolle_deckel))
	var gedeckelt := float(aoe.get_mp_cost(viele))
	_check(absf(gedeckelt / kontrolle_aoe - 0.5) < 0.02, "Rabatt und Skill-Affixe zusammen höchstens 50 %% (Faktor %.2f)" % (gedeckelt / kontrolle_aoe))
	# Koop-Gast: der Host schickt den Index des letzten Skills, der Gast rechnet danach
	# dieselben Kosten (mit eigenen Skill-Objekten, wie im Spiel).
	var host_held := _held([_wandel_item(&"ring", Wandel.ABWECHSLUNG, 1.0)])
	host_held.skills = [_skill([&"src_weapon"], "A"), _skill([&"src_spell"], "B")]
	var gast_held := _held([_wandel_item(&"ring", Wandel.ABWECHSLUNG, 1.0)])
	gast_held.skills = [_skill([&"src_weapon"], "A"), _skill([&"src_spell"], "B")]
	_check(Wandel.gedaechtnis_index(host_held) == -1, "Koop: ohne Skill im Kampf ist der Index -1")
	var host_kampf := _battle()
	var host_ziel := _gegner("G")
	host_kampf.start([host_held], [host_ziel])
	host_kampf.use_skill(host_held, host_held.skills[0], host_ziel)
	var wl := Wandel.gedaechtnis_index(host_held)
	_check(wl == 0, "Koop: der Host meldet den Index des letzten Skills (%d)" % wl)
	_check(gast_held.skills[1].get_mp_cost(gast_held) > host_held.skills[1].get_mp_cost(host_held),
		"Testaufbau: ohne den Index rechnet der Gast B teurer als der Host")
	Wandel.gedaechtnis_setzen(gast_held, wl)
	var gleich := true
	for i in 2:
		gleich = gleich and gast_held.skills[i].get_mp_cost(gast_held) == host_held.skills[i].get_mp_cost(host_held)
	_check(gleich and gast_held.wandel_letzter == gast_held.skills[0],
		"Koop: der Gast zeigt dieselben Kosten wie der Host (A %d, B %d)"
		% [gast_held.skills[0].get_mp_cost(gast_held), gast_held.skills[1].get_mp_cost(gast_held)])
	Wandel.gedaechtnis_setzen(gast_held, -1)
	_check(gast_held.wandel_letzter == null, "Koop: Index -1 leert das Gedächtnis des Gastes")
	Wandel.gedaechtnis_setzen(gast_held, 99)
	Wandel.gedaechtnis_setzen(null, 0)
	_check(gast_held.wandel_letzter == null and Wandel.gedaechtnis_index(null) == -1, "Koop: ungültiger Index und null sind sicher")
	var szene := FileAccess.get_file_as_string("res://scripts/ui/battle_scene.gd")
	var gast_szene := FileAccess.get_file_as_string("res://scripts/ui/coop_battle_scene.gd")
	_check("\"wl\": Wandel.gedaechtnis_index(combatant)" in szene, "Koop: der Host sendet \"wl\" im Kampfstand")
	_check("Wandel.gedaechtnis_setzen(Net.my_local_hero()" in gast_szene and "hero.wandel_letzter = null" in gast_szene,
		"Koop: der Gast übernimmt \"wl\" und leert das Gedächtnis beim Verlassen")
	# Kampfende: das Gedächtnis ist leer.
	battle._kampfende_aufraeumen()
	_check(held.wandel_letzter == null, "nach dem Kampf ist das Gedächtnis leer")
	var neu := _battle()
	held.wandel_letzter = a
	neu.start([held], [_gegner("E2")])
	_check(held.wandel_letzter == null, "ein neuer Kampf beginnt ohne Gedächtnis")
	# Reset im Spielstand: nichts davon wird gespeichert.
	_check(not held.to_dict().has("wandel_letzter"), "das Gedächtnis kommt nicht in den Spielstand")


# --- Aufschub -----------------------------------------------------------------------

func _test_aufschub() -> void:
	print("Aufschub:")
	var heilen := _skill([&"src_spell", &"elem_holy", &"form_ally"], "Heilung")
	var kontrolle := _kontrolle()
	var held := _held([_wandel_item(&"ring", Wandel.AUFSCHUB, 1.0)])
	var ziel_k := _held([], "ZielK")
	ziel_k.max_hp = 100000
	ziel_k.hp = 1
	var b1 := _battle()
	b1.start([kontrolle, ziel_k], [_gegner("E")])
	b1.use_skill(kontrolle, heilen, ziel_k)
	var sofort := ziel_k.hp - 1
	_check(sofort > 20, "Testaufbau: die Heilung ohne Wandel wirkt sofort (%d HP)" % sofort)
	var ziel := _held([], "Ziel")
	ziel.max_hp = 100000
	ziel.hp = 1
	var battle := _battle()
	battle.start([held, ziel], [_gegner("E")])
	battle.use_skill(held, heilen, ziel)
	_check(ziel.hp == 1, "Preis: keine Sofortheilung")
	var regen := ziel.get_status(Enums.Status.REGEN)
	_check(not regen.is_empty() and int(regen["turns"]) == 3, "die Heilung kommt als Regeneration über 3 Runden")
	var erwartet := roundi(sofort * 1.2 / 3.0)
	_check(absi(int(regen.get("fest", 0)) - erwartet) <= 1, "Betrag je Zug = Heilung × 1,2 ÷ 3 (%d, erwartet %d)" % [int(regen.get("fest", 0)), erwartet])
	var summe := 0
	for runde in 3:
		var vor := ziel.hp
		battle._process_turn_start(ziel)
		summe += ziel.hp - vor
	_check(absi(summe - roundi(sofort * 1.2)) <= 2, "Gesamtmenge +20 %% (%d statt %d)" % [summe, sofort])
	_check(not ziel.has_status(Enums.Status.REGEN), "nach 3 Runden ist die Regeneration vorbei")
	# Brand und Gift blockieren die Regeneration.
	var ziel2 := _held([], "Ziel2")
	ziel2.max_hp = 100000
	ziel2.hp = 1000
	var b2 := _battle()
	b2.start([held, ziel2], [_gegner("E")])
	b2.use_skill(held, heilen, ziel2)
	ziel2.add_status(Enums.Status.POISON_DOT, -1, 1)
	var hp_vor := ziel2.hp
	b2._process_turn_start(ziel2)
	var geblockt := false
	for zeile in _log:
		geblockt = geblockt or "regenerieren" in zeile or "regenerate" in zeile
	_check(ziel2.hp <= hp_vor and geblockt, "Gift blockiert die Regeneration")
	# Stapelt nicht.
	var b3 := _battle()
	var ziel3 := _held([], "Ziel3")
	ziel3.max_hp = 100000
	ziel3.hp = 1
	b3.start([held, ziel3], [_gegner("E")])
	b3.use_skill(held, heilen, ziel3)
	b3.use_skill(held, heilen, ziel3)
	var anzahl := 0
	for eintrag in ziel3.statuses:
		anzahl += 1 if eintrag["status"] == Enums.Status.REGEN else 0
	_check(anzahl == 1, "mehrere Heilzauber stapeln nicht (ein Eintrag)")
	b3._kampfende_aufraeumen()
	_check(not ziel3.has_status(Enums.Status.REGEN), "die Regeneration endet mit dem Kampf")
	# Grenzen des Bezugs: Vollheilung und Selbst/Aura zählen, Vollheilung nicht.
	var voll := _skill([&"src_spell", &"elem_holy", &"form_ally", &"mod_vollheilung"])
	_check(Wandel.eintrag_fuer(held, Wandel.AUFSCHUB, voll).is_empty(), "Vollheilung ist ausgenommen")
	var selbst := _skill([&"src_spell", &"elem_holy", &"form_self"])
	_check(not Wandel.eintrag_fuer(held, Wandel.AUFSCHUB, selbst).is_empty(), "Heilzauber auf sich selbst zählen")
	var angriff := _skill([&"src_spell", &"elem_holy"])
	_check(Wandel.eintrag_fuer(held, Wandel.AUFSCHUB, angriff).is_empty(), "ein Angriffszauber ist kein Heilzauber")
	var feuer := _skill([&"src_spell", &"elem_fire", &"form_ally"])
	_check(Wandel.eintrag_fuer(held, Wandel.AUFSCHUB, feuer).is_empty(), "nur Heilig-Zauber heilen")
	# Bestehende, stärkere Regeneration: die größere gilt, nichts addiert sich.
	var b4 := _battle()
	var ziel4 := _held([], "Ziel4")
	ziel4.max_hp = 1000
	ziel4.hp = 1
	b4.start([held, ziel4], [_gegner("E")])
	ziel4.add_status(Enums.Status.REGEN, 2, 20)
	Wandel.regeneration_legen(ziel4, 5, 3)
	var regen4 := ziel4.get_status(Enums.Status.REGEN)
	_check(int(regen4["potency"]) == 20 and int(regen4["turns"]) == 3 and not regen4.has("fest"),
		"eine stärkere laufende Regeneration bleibt, die Dauer wird verlängert")
	# Die Logzeile nennt, was wirklich läuft.
	var ziel5 := _held([], "Ziel5")
	ziel5.max_hp = 100000
	ziel5.hp = 1
	var b5 := _battle()
	b5.start([held, ziel5], [_gegner("E")])
	b5.use_skill(held, heilen, ziel5)
	var fest5 := int(ziel5.get_status(Enums.Status.REGEN).get("fest", 0))
	var zeile5 := ""
	for zeile in _log:
		if "regeneriert" in zeile or "regenerates" in zeile:
			zeile5 = zeile
	_check(fest5 > 0 and str(fest5) in zeile5, "Log: die Zeile nennt den Betrag je Zug, der wirklich läuft (%s)" % zeile5)
	var ziel6 := _held([], "Ziel6")
	ziel6.max_hp = 1000
	ziel6.hp = 1
	var b6 := _battle()
	b6.start([held, ziel6], [_gegner("E")])
	ziel6.add_status(Enums.Status.REGEN, 2, 20)  # 200 HP je Zug, stärker als die neue
	b6.use_skill(held, heilen, ziel6)
	var zeile6 := ""
	for zeile in _log:
		if "Regeneration" in zeile or "regeneration" in zeile:
			zeile6 = zeile
	_check(("200" in zeile6) and ("behält" in zeile6 or "keeps" in zeile6),
		"Log: bleibt die stärkere Regeneration, steht das und ihr Betrag da (%s)" % zeile6)
	_check(ziel6.get_status(Enums.Status.REGEN).get("fest", -1) == -1 and int(ziel6.get_status(Enums.Status.REGEN)["potency"]) == 20,
		"die stärkere laufende Regeneration bleibt unverändert")


# --- Verglühen ----------------------------------------------------------------------

func _beschwoerer(wandel := true) -> Combatant:
	var held := _held([_wandel_item(&"ring", Wandel.VERGLUEHT, 1.0)] if wandel \
		else [ItemLibrary.make_item(&"ring", 60)])
	held.innate_spell_damage = 100
	held.innate_weapon_damage = 0
	return held


func _beschwoerung_von(battle: Battle, held: Combatant) -> Combatant:
	for kaempfer in battle.players:
		if kaempfer.is_summon and kaempfer.summoner == held:
			return kaempfer
	return null


func _test_verglueh() -> void:
	print("Verglühen:")
	var beschwoeren := _skill([&"src_spell", &"form_summon"], "Wolf")
	var kontrolle := _beschwoerer(false)
	var held := _beschwoerer(true)
	var e1 := _gegner("E1")
	var e2 := _gegner("E2")
	var b0 := _battle()
	var ek := _gegner("EK")
	b0.start([kontrolle], [ek])
	b0.use_skill(kontrolle, beschwoeren, ek)
	var wolf0 := _beschwoerung_von(b0, kontrolle)
	_check(wolf0 != null and wolf0.summon_turns_left == Battle.SUMMON_DURATION, "ohne Wandel: Beschwörung hält %d Züge" % Battle.SUMMON_DURATION)
	var battle := _battle()
	battle.start([held], [e1, e2])
	battle.use_skill(held, beschwoeren, e1)
	var wolf := _beschwoerung_von(battle, held)
	_check(wolf != null and wolf.summon_turns_left == Battle.SUMMON_DURATION - 1, "Preis: die Beschwörung hält 1 Zug weniger (%d)" % wolf.summon_turns_left)
	_check(wolf.max_hp == roundi(wolf0.max_hp * 0.75), "Preis: 25 %% weniger HP (%d statt %d)" % [wolf.max_hp, wolf0.max_hp])
	var erste_log := ""
	for zeile in _log:
		if "erscheint" in zeile or "appears" in zeile:
			erste_log = zeile
	_check(("%d Züge" % wolf.summon_turns_left) in erste_log or ("%d turns" % wolf.summon_turns_left) in erste_log,
		"die Logzeile nennt die echte Zugzahl (%s)" % erste_log)
	# Ablauf: ein Treffer von 150 % für alle Gegner, einmal.
	var treffer := maxi(wolf.innate_weapon_damage, wolf.innate_spell_damage)
	var erwartet := roundi(treffer * 1.5)
	wolf.summon_turns_left = 0
	var runde := 0
	while battle.players.has(wolf) and runde < 30:
		battle.next_turn()
		runde += 1
	var v1 := e1.max_hp - e1.hp
	var v2 := e2.max_hp - e2.hp
	_check(not battle.players.has(wolf) and v1 == erwartet and v2 == erwartet,
		"Ablauf: alle Gegner erleiden %d (150 %% von %d): %d/%d" % [erwartet, treffer, v1, v2])
	battle._check_battle_end()
	battle._check_battle_end()
	_check(e1.max_hp - e1.hp == erwartet, "einmal je Beschwörung (kein zweiter Treffer)")
	# Tod der Beschwörung löst ebenfalls einmal aus.
	var e3 := _gegner("E3")
	var b2 := _battle()
	var h2 := _beschwoerer(true)
	b2.start([h2], [e3])
	b2.use_skill(h2, beschwoeren, e3)
	var wolf2 := _beschwoerung_von(b2, h2)
	wolf2.hp = 0
	b2._check_battle_end()
	var tod_schaden := e3.max_hp - e3.hp
	b2._check_battle_end()
	_check(tod_schaden == roundi(maxi(wolf2.innate_weapon_damage, wolf2.innate_spell_damage) * 1.5) and e3.max_hp - e3.hp == tod_schaden,
		"fällt die Beschwörung, gilt dasselbe, einmal (%d)" % tod_schaden)
	# Ersetzen löst nichts aus.
	var e4 := _gegner("E4")
	var b3 := _battle()
	var h3 := _beschwoerer(true)
	b3.start([h3], [e4])
	b3.use_skill(h3, beschwoeren, e4)
	b3.use_skill(h3, beschwoeren, e4)
	_check(e4.hp == e4.max_hp, "Ersetzen durch eine neue Beschwörung löst kein Verglühen aus")
	# Ohne Wandel bleibt es beim Ablauf ohne Schaden.
	var e5 := _gegner("E5")
	var b4 := _battle()
	b4.start([kontrolle], [e5])
	b4.use_skill(kontrolle, beschwoeren, e5)
	var wolf4 := _beschwoerung_von(b4, kontrolle)
	wolf4.summon_turns_left = 0
	var l4 := 0
	while b4.players.has(wolf4) and l4 < 30:
		b4.next_turn()
		l4 += 1
	_check(e5.hp == e5.max_hp, "ohne Wandel verglüht nichts")
	# Boss: bekommt den Schaden, verliert aber keine Standfestigkeit.
	var boss := _gegner("Boss")
	boss.stand_max = 12
	boss.stand = 12
	var b5 := _battle()
	var h5 := _beschwoerer(true)
	b5.start([h5], [boss])
	b5.use_skill(h5, beschwoeren, boss)
	var wolf5 := _beschwoerung_von(b5, h5)
	wolf5.hp = 0
	b5._check_battle_end()
	_check(boss.hp < boss.max_hp and boss.stand == 12, "Boss: Schaden ja, Standfestigkeit unberührt (%d)" % boss.stand)
	# Der letzte Gegner fällt: der Kampf endet.
	var e6 := _gegner("Letzter", 5)
	var b6 := _battle()
	var h6 := _beschwoerer(true)
	b6.start([h6], [e6])
	b6.use_skill(h6, beschwoeren, e6)
	var wolf6 := _beschwoerung_von(b6, h6)
	wolf6.summon_turns_left = 0
	var l6 := 0
	while b6.players.has(wolf6) and not b6.is_over and l6 < 30:
		b6.next_turn()
		l6 += 1
	_check(b6.is_over and not e6.is_alive(), "der Burst darf den Kampf beenden")


# --- Streifschuss -------------------------------------------------------------------

func _test_streifschuss() -> void:
	print("Streifschuss:")
	var angriff := _skill([&"src_weapon"], "Hieb")
	var kontrolle := _kontrolle()
	var held := _held([_wandel_item(&"ring", Wandel.STREIFSCHUSS, 1.0)])
	var e1 := _gegner("E1")
	var e2 := _gegner("E2")
	var e3 := _gegner("E3")
	var battle := _battle()
	battle.start([held, kontrolle], [e1, e2, e3])
	battle.use_skill(held, angriff, e1)
	var haupt := e1.max_hp - e1.hp
	var v2 := e2.max_hp - e2.hp
	var v3 := e3.max_hp - e3.hp
	var erwartet := maxi(1, roundi(battle._skill_summe * 0.30))
	_check(battle._skill_summe == haupt, "Testaufbau: der Hauptschaden ist die Bezugsgröße (%d)" % haupt)
	_check(haupt > 0 and ((v2 == erwartet and v3 == 0) or (v3 == erwartet and v2 == 0)),
		"genau ein zweiter Gegner erleidet 30 %% des Hauptschadens (%d von %d: %d/%d)" % [erwartet, haupt, v2, v3])
	var e4 := _gegner("E4")
	var b0 := _battle()
	b0.start([kontrolle], [e4, _gegner("Z")])
	b0.use_skill(kontrolle, angriff, e4)
	_check(e4.max_hp - e4.hp == haupt, "der Hauptschaden ist derselbe wie ohne Wandel (%d)" % haupt)
	_check(e2.statuses.is_empty() and e3.statuses.is_empty(), "keine Effekte auf den zweiten Gegner")
	# Kosten: +15 % MP, Vorschau = abgezogene MP.
	var basis := float(angriff.get_mp_cost(kontrolle))
	var kosten := angriff.get_mp_cost(held)
	_check(absf(kosten - basis * 1.15) <= 1.0, "Preis: 15 %% mehr MP (%d statt %d)" % [kosten, int(basis)])
	var mp := held.mp
	battle.use_skill(held, angriff, e1)
	_check(mp - held.mp == kosten, "abgezogene MP = Vorschau (%d)" % kosten)
	# Nur mit gewähltem Ziel: Fläche, Zufalls- und Wechselziel zählen nicht.
	for ids in [[&"src_weapon", &"form_aoe"], [&"src_weapon", &"mod_ziel_zufall"], [&"src_weapon", &"mod_ziel_wechsel"]]:
		var skill := _skill(ids)
		_check(Wandel.eintrag_fuer(held, Wandel.STREIFSCHUSS, skill).is_empty()
			and is_equal_approx(Wandel.kosten_faktor(held, skill), 1.0), "%s: weder Wirkung noch Preis" % str(ids))
	_check(not Wandel.eintrag_fuer(held, Wandel.STREIFSCHUSS, _skill([&"src_spell", &"elem_fire"])).is_empty(),
		"Einzelziel-Zauber zählen")
	# Ein einziger Gegner: kein zweites Ziel, kein Fehler.
	var allein := _gegner("Allein")
	var b1 := _battle()
	var h1 := _held([_wandel_item(&"ring", Wandel.STREIFSCHUSS)])
	b1.start([h1], [allein])
	b1.use_skill(h1, angriff, allein)
	_check(allein.hp < allein.max_hp, "ohne zweiten Gegner trifft nur das Hauptziel")
	# Armbrust: Waffen-Skills ausgenommen (Wirkung und Preis), Zauber mit Armbrust gelten.
	var schuetze := _held([_wandel_item(&"ring", Wandel.STREIFSCHUSS), ItemLibrary.make_item(&"armbrust", 60)])
	_check(schuetze.weapon_family() == &"armbrust", "Testaufbau: Armbrust in der Hand")
	_check(is_equal_approx(Wandel.kosten_faktor(schuetze, angriff), 1.0), "Armbrust, Waffen-Skill: kein Aufpreis")
	_check(is_equal_approx(Wandel.kosten_faktor(schuetze, _skill([&"src_spell"])), 1.15), "Armbrust, Zauber: Aufpreis gilt")
	var z1 := _gegner("Z1")
	var z2 := _gegner("Z2")
	var b2 := _battle()
	b2.start([schuetze], [z1, z2])
	b2.use_skill(schuetze, angriff, z1)
	var durch := z2.max_hp - z2.hp
	var b3 := _battle()
	var ohne_streif := _held([ItemLibrary.make_item(&"ring", 60), ItemLibrary.make_item(&"armbrust", 60)])
	var y1 := _gegner("Y1")
	var y2 := _gegner("Y2")
	b3.start([ohne_streif], [y1, y2])
	b3.use_skill(ohne_streif, angriff, y1)
	_check(z2.max_hp - z2.hp == y2.max_hp - y2.hp and (z1.max_hp - z1.hp) == (y1.max_hp - y1.hp) and durch >= 0,
		"Armbrust: der Waffen-Skill trifft genau wie ohne Wandel (Durchschuss bleibt der Armbrust)")
	# Boss: Schaden ja, Standfestigkeit unberührt.
	var boss := _gegner("Boss")
	boss.stand_max = 12
	boss.stand = 12
	var haupt_ziel := _gegner("Haupt")
	var b4 := _battle()
	var h4 := _held([_wandel_item(&"ring", Wandel.STREIFSCHUSS)])
	b4.start([h4], [haupt_ziel, boss])
	b4.use_skill(h4, angriff, haupt_ziel)
	_check(boss.hp < boss.max_hp and boss.stand == 12, "Boss als zweites Ziel: Schaden ja, Standfestigkeit bleibt (%d)" % boss.stand)
	# Echo: keine Wandel-Preise im Skill-Setzen.
	b4._skill_boni_setzen(h4, angriff, false)
	_check(not b4._weitergabe, "Echo: keine Wandel")
	b4._skill_boni_setzen(null, null)


func _test_kein_wandel_aus_wandel() -> void:
	print("Ein Wandel löst keinen Wandel aus:")
	# Streifschuss tötet einen weitergabefähig Verlangsamten: die Weitergabe bleibt aus.
	var angriff := _skill([&"src_weapon"], "Hieb")
	var held := _held([_wandel_item(&"ring", Wandel.STREIFSCHUSS), _wandel_item(&"amulett", Wandel.WEITERGABE)])
	var e1 := _gegner("E1")
	var e2 := _gegner("E2", 1)
	var battle := _battle()
	battle.start([held], [e1, e2])
	e2.stufen_status_setzen(Enums.Status.SLOW, 2, 30)
	e2.get_status(Enums.Status.SLOW)["weitergabe"] = true
	battle.use_skill(held, angriff, e1)
	_check(not e2.is_alive(), "Testaufbau: der Streifschuss tötet E2")
	_check(not e1.has_status(Enums.Status.SLOW), "der Tod durch Streifschuss löst keine Weitergabe aus")
	# Gegenprobe: derselbe Tod ohne Wandel-Zusatzschaden gibt die Verlangsamung weiter.
	var direkt := _battle()
	var e5 := _gegner("E5")
	var e6 := _gegner("E6")
	direkt.start([held], [e5, e6])
	e6.stufen_status_setzen(Enums.Status.SLOW, 2, 30)
	e6.get_status(Enums.Status.SLOW)["weitergabe"] = true
	e6.hp = 0
	direkt._check_battle_end()
	_check(e5.has_status(Enums.Status.SLOW), "Gegenprobe: ein normaler Tod gibt die Verlangsamung weiter")
	# Verglühen tötet einen weitergabefähig Verlangsamten: ebenfalls keine Weitergabe.
	var beschwoeren := _skill([&"src_spell", &"form_summon"], "Wolf")
	var h2 := _beschwoerer(true)
	_ausruesten(h2, _wandel_item(&"amulett", Wandel.WEITERGABE))
	var f1 := _gegner("F1")
	var f2 := _gegner("F2", 1)
	var b3 := _battle()
	b3.start([h2], [f1, f2])
	f2.stufen_status_setzen(Enums.Status.SLOW, 2, 30)
	f2.get_status(Enums.Status.SLOW)["weitergabe"] = true
	b3.use_skill(h2, beschwoeren, f1)
	var wolf := _beschwoerung_von(b3, h2)
	wolf.hp = 0
	b3._check_battle_end()
	_check(not f2.is_alive() and not f1.has_status(Enums.Status.SLOW), "der Tod durch Verglühen löst keine Weitergabe aus")
	_check(b3._wandel_opfer.is_empty(), "die Markierungen sind danach verbraucht")


## Gleichzeitige Tode: der Wandel schluckt nur, was er selbst getötet hat.
func _test_gleichzeitige_tode() -> void:
	print("Gleichzeitige Tode:")
	var angriff := _skill([&"src_weapon"], "Hieb")
	# Hauptziel (weitergabefähig verlangsamt) und Zweitziel des Streifschusses fallen in
	# derselben Aktion: die Weitergabe des Hauptziels geht trotzdem auf den Dritten über.
	var geprueft := 0
	for seed_value in range(1, 31):
		var held := _held([_wandel_item(&"ring", Wandel.STREIFSCHUSS), _wandel_item(&"amulett", Wandel.WEITERGABE)])
		var e1 := _gegner("E1", 1)
		var e2 := _gegner("E2", 1)
		var e3 := _gegner("E3")
		var battle := _battle(seed_value)
		battle.start([held], [e1, e2, e3])
		e1.stufen_status_setzen(Enums.Status.SLOW, 2, 30)
		e1.get_status(Enums.Status.SLOW)["weitergabe"] = true
		battle.use_skill(held, angriff, e1)
		if e1.is_alive() or e2.is_alive():
			continue  # der Streifschuss hat den Dritten getroffen: anderer Wurf
		geprueft += 1
		_check(e3.has_status(Enums.Status.SLOW) and int(e3.get_status(Enums.Status.SLOW)["turns"]) >= 1,
			"Streifschuss tötet das Zweitziel, das Hauptziel fällt mit: die Weitergabe des Hauptziels bleibt (Wurf %d)" % seed_value)
		_check(not e3.get_status(Enums.Status.SLOW).has("weitergabe"), "die übergebene Verlangsamung trägt keine Markierung")
		break
	_check(geprueft == 1, "Testaufbau: ein Wurf, in dem der Streifschuss das Zweitziel tötet")
	# Zwei Beschwörungen fallen gleichzeitig: beide verglühen, jede einmal.
	var beschwoeren := _skill([&"src_spell", &"form_summon"], "Wolf")
	var ha := _beschwoerer(true)
	var hb := _beschwoerer(true)
	hb.display_name = "Zweiter"
	var ziel := _gegner("Ziel")
	var b2 := _battle()
	b2.start([ha, hb], [ziel])
	b2.use_skill(ha, beschwoeren, ziel)
	b2.use_skill(hb, beschwoeren, ziel)
	var wolf_a := _beschwoerung_von(b2, ha)
	var wolf_b := _beschwoerung_von(b2, hb)
	_check(wolf_a != null and wolf_b != null and wolf_a != wolf_b, "Testaufbau: zwei Beschwörungen")
	var treffer := maxi(wolf_a.innate_weapon_damage, wolf_a.innate_spell_damage)
	var einer := roundi(treffer * 1.5)
	wolf_a.hp = 0
	wolf_b.hp = 0
	b2._check_battle_end()
	b2._check_battle_end()
	_check(ziel.max_hp - ziel.hp == 2 * einer,
		"zwei gleichzeitig gefallene Beschwörungen verglühen beide, je einmal (%d von 2 x %d)" % [ziel.max_hp - ziel.hp, einer])
	# Verglühen tötet einen Gegner, während eine zweite Beschwörung mitfällt: keine Weitergabe
	# von dem durch Verglühen Gefallenen, aber das zweite Verglühen läuft.
	var f1 := _gegner("F1")
	var f2 := _gegner("F2", einer)
	var hc := _beschwoerer(true)
	var hd := _beschwoerer(true)
	hc.equip(_wandel_item(&"amulett", Wandel.WEITERGABE))
	var b3 := _battle()
	b3.start([hc, hd], [f1, f2])
	b3.use_skill(hc, beschwoeren, f1)
	b3.use_skill(hd, beschwoeren, f1)
	f2.stufen_status_setzen(Enums.Status.SLOW, 2, 30)
	f2.get_status(Enums.Status.SLOW)["weitergabe"] = true
	var wc := _beschwoerung_von(b3, hc)
	var wd := _beschwoerung_von(b3, hd)
	wc.hp = 0
	wd.hp = 0
	b3._check_battle_end()
	_check(not f2.is_alive() and not f1.has_status(Enums.Status.SLOW),
		"der durch Verglühen Gefallene gibt keine Weitergabe weiter")
	_check(f1.max_hp - f1.hp == 2 * einer, "das zweite Verglühen läuft trotzdem (%d)" % (f1.max_hp - f1.hp))
	_check(b3._wandel_opfer.is_empty(), "die Markierungen sind verbraucht")


# --- Anzeige, Schutz, Speichern --------------------------------------------------------

func _test_anzeige_und_schutz() -> void:
	print("Anzeige, Schutz, Speichern:")
	for id in Wandel.ALLE:
		var item := _wandel_item(&"ring", id, 1.3)
		var text := ItemInfo.affix_text(item, 0)
		var preis_da := "Preis" in text or "Price" in text
		_check(text.length() > 20 and preis_da, "%s: Text nennt Wirkung und Preis" % id)
		var rolle := ItemInfo.affix_rolle(item, 0)
		var soll_rolle := item.affixes[0].rollt()
		_check(rolle.is_empty() == not soll_rolle, "%s: Spanne und Güte nur bei rollenden Wandel" % id)
		var kurz := Wandel.kurz(id, item.affix_wert(0), item.affixes[0].preis_wert)
		_check(kurz != "" and kurz.length() < text.length()
			and ItemInfo.eigenschaften(item).any(func(z: String) -> bool: return z == kurz),
			"%s: Kurzzeile (%s) erscheint in den Eigenschaften" % [id, kurz])
	# Die Kurzzeilen nennen die Preise.
	var k_bedacht := Wandel.kurz(Wandel.BEDACHT, 0, 15)
	_check("100" in k_bedacht and "15" in k_bedacht and str(Wandel.BEDACHT_SCHUTZ) in k_bedacht,
		"Kurzzeile Bedachtheit: Konzentration, Tempo und die schwächere Haltung (%s)" % k_bedacht)
	var k_verglueht := Wandel.kurz(Wandel.VERGLUEHT, 150, 25)
	_check("150" in k_verglueht and "25" in k_verglueht, "Kurzzeile Verglühen: Anteil und HP-Preis (%s)" % k_verglueht)
	var k_aufschub := Wandel.kurz(Wandel.AUFSCHUB, 20, 3)
	_check("20" in k_aufschub and ("Sofortheilung" in k_aufschub or "instant" in k_aufschub),
		"Kurzzeile Aufschub: Mehrmenge und keine Sofortheilung (%s)" % k_aufschub)
	var t_bedacht := Wandel.text_fuer(Wandel.BEDACHT, 0, 15)
	_check(("Rolle" in t_bedacht or "role" in t_bedacht) and str(Wandel.BEDACHT_SCHUTZ) in t_bedacht,
		"Text Bedachtheit: hebt Rolle oder Eigenheit auf, Haltung schwächer")
	var t_aufschub := Wandel.text_fuer(Wandel.AUFSCHUB, 20, 3)
	_check(("Bannwelle" in t_aufschub or "disruptive" in t_aufschub), "Text Aufschub nennt, was die Regeneration aufhebt")
	var t_verglueht := Wandel.text_fuer(Wandel.VERGLUEHT, 150, 25)
	_check(("Angriffswert" in t_verglueht or "attack value" in t_verglueht), "Text Verglühen: wovon der Anteil gilt")
	var lexikon := ""
	for eintrag in LexiconLibrary.entries(&"items"):
		if "Wandel" in String(eintrag["title"]) or "ransformation" in String(eintrag["title"]):
			lexikon = String(eintrag["body"])
	_check(("Reihenfolge der Ausrüstungsplätze" in lexikon or "order of the equipment slots" in lexikon),
		"Lexikon: die Auswahl bei mehr als zwei Arten ist erklärt")
	_check(("Besondere Teile behalten" in lexikon or "Keep special items" in lexikon),
		"Lexikon: besondere Teile nur, solange der Schalter an ist")
	var streif := _wandel_item(&"ring", Wandel.STREIFSCHUSS, 1.6)
	_check("48" in ItemInfo.affix_text(streif, 0), "der gewürfelte Wert steht im Text (48)")
	var held := _held([streif])
	var einzel := _skill([&"src_weapon"], "Hieb")
	_check(ItemInfo.skill_boni_text(held, einzel) != "" and "48" in ItemInfo.skill_boni_text(held, einzel),
		"Werkstatt: die Item-Boni nennen den Streifschuss")
	_check(ItemInfo.skill_boni_text(held, _skill([&"src_weapon", &"form_aoe"])) == "", "Werkstatt: nichts für Skills, auf die er nicht wirkt")
	_check(Wandel.tooltip(held, einzel) != "" and Wandel.tooltip(held, _skill([&"src_weapon", &"form_aoe"])) == "",
		"Kampfmenü-Tooltip nur für passende Skills")
	var tipp := Wandel.tooltip(held, einzel)
	_check("48" in tipp and "15" in tipp, "der Tooltip nennt Wirkwert und Preis (%s)" % tipp.replace("\n", " | "))
	# Besondere Teile, Fund-Marken, Speichern.
	_check(BeuteFilter.ist_besonders(streif), "ein Wandel macht das Teil zum besonderen Teil")
	_check(not BeuteFilter.ist_besonders(ItemLibrary.make_item(&"ring", 60)), "ein gewöhnliches Teil bleibt ungeschützt")
	_check("affix:%s" % Wandel.STREIFSCHUSS in BeuteMarken.schluessel(streif), "ein neuer Wandel bekommt die Marke „Neu“")
	# „Besser für“: ein Wandel zählt nicht in der Wertung, und ein Teil mit anderem
	# Wandel ist nie eindeutig besser.
	var profil_key_wandel := false
	for key in BeuteMarken._profil(streif):
		profil_key_wandel = profil_key_wandel or "wandel" in String(key)
	_check(not profil_key_wandel, "Marken: der Wandel steht nicht im Wertungsprofil")
	var schlicht_alt := ItemLibrary.make_item(&"ring", 60)
	var schlicht_neu := ItemLibrary.make_item(&"ring", 70)
	var wandel_alt := _wandel_item(&"ring", Wandel.STREIFSCHUSS, 1.0, 60)
	var wandel_neu := _wandel_item(&"ring", Wandel.STREIFSCHUSS, 1.0, 70)
	var wandel_anderer := _wandel_item(&"ring", Wandel.BEDACHT, 1.0, 70)
	_check(BeuteMarken.dominiert(schlicht_neu, schlicht_alt), "Marken: Testaufbau, ohne Wandel ist das höhere Teil besser")
	_check(BeuteMarken.dominiert(wandel_neu, wandel_alt), "Marken: gleicher Wandel, höhere Werte: besser")
	_check(not BeuteMarken.dominiert(schlicht_neu, wandel_alt), "Marken: ohne Wandel ersetzt kein Teil mit Wandel")
	_check(not BeuteMarken.dominiert(wandel_neu, schlicht_alt), "Marken: mit Wandel ist es nicht eindeutig besser als ohne")
	_check(not BeuteMarken.dominiert(wandel_anderer, wandel_alt), "Marken: ein anderer Wandel ist nicht eindeutig besser")
	# Mit einem vollen Helm-Platz (ein freier Ringplatz zählte allein schon als besser).
	var helm_alt := _wandel_item(&"helm_leicht", Wandel.STREIFSCHUSS, 1.0, 60)
	var traeger := _held([helm_alt])
	_check(not BeuteMarken.ist_besser(ItemLibrary.make_item(&"helm_leicht", 70), traeger)
			and BeuteMarken.ist_besser(_wandel_item(&"helm_leicht", Wandel.STREIFSCHUSS, 1.0, 70), traeger),
		"Marken: „Besser für“ stimmt mit dem Wandel des Trägers überein")
	var geladen := ItemInstance.from_dict(streif.to_dict())
	_check(geladen.affixes.size() == 1 and geladen.affixes[0].ist_wandel() and is_equal_approx(geladen.affix_roll(0), 1.6)
		and geladen.affix_wert(0) == 48, "Speichern und Laden behalten Wandel und Wurf")
	var alter_stand := streif.to_dict()
	alter_stand["affix_ids"] = ["wandel_gibt_es_nicht"]
	_check(ItemInstance.from_dict(alter_stand) != null, "ein unbekannter Wandel (anderer Stand) lädt ohne Absturz")
	# Koop: neue Affix-IDs auf der Ausrüstung — die Protokollversion muss angehoben sein
	# (der Quelltext wird gelesen: der Autoload Net lässt sich im Test nicht laden).
	var quelle := FileAccess.get_file_as_string("res://autoload/net.gd")
	var regex := RegEx.create_from_string("const PROTOCOL_VERSION := (\\d+)")
	var treffer := regex.search(quelle)
	_check(treffer != null and int(treffer.get_string(1)) >= 4, "Koop: Protokollversion angehoben")
