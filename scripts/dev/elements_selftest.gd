extends SceneTree
## Headless-Selbsttest für Element-Signaturen (Phase 3, Schritt 2) und die
## neuen Modifikatoren:
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/elements_selftest.gd

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_burn_stacks()
	_test_poison_stacks()
	_test_ice()
	_test_lightning()
	_test_holy()
	_test_dark()
	_test_fokus_und_stacks()
	_test_new_modifiers()
	_test_enum_stabil()
	_test_wasser()
	_test_erde()
	_test_gegner_tabelle()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Element-/Modifikator-Tests bestanden")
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


func _battle(seed_value := 1) -> Battle:
	var battle := Battle.new()
	battle.crit_enabled = false
	battle.rng.seed = seed_value
	return battle


func _fighter(name: String, is_player := true, vitality := 50) -> Combatant:
	var stats := StatBlock.new()
	stats.vitality = vitality
	stats.spirit = 10
	var fighter := Combatant.create(name, stats, is_player)
	fighter.mp = 999
	return fighter


func _caster(spell_damage := 20) -> Combatant:
	var caster := _fighter("Zauberer")
	caster.innate_spell_damage = spell_damage
	caster.mp = 999
	return caster


func _spell(element_id: StringName, extra_ids: Array = []) -> Skill:
	var skill := Skill.new()
	skill.display_name = "Test"
	skill.blocks.append(BlockLibrary.get_block(&"src_spell"))
	if element_id != StringName():
		skill.blocks.append(BlockLibrary.get_block(element_id))
	for id in extra_ids:
		skill.blocks.append(BlockLibrary.get_block(id))
	return skill


## Ein Elementtreffer mit festem Rohwert an einem frischen Ziel ohne
## Magieresistenz: {"direkt", "stacks", "rueckgabe"}.
func _elementtreffer(element_id: StringName, roh: float, bonus_stacks := 0.0,
		ziel_status := -1, eigenheit := &"") -> Dictionary:
	var battle := _battle()
	var caster := _caster(20)
	var target := _fighter("Ziel", false, 500)
	target.eigenheit = eigenheit
	battle.start([caster], [target])
	target.hp = target.max_hp - 50  # Platz für die Heilung der Feuerseele
	if ziel_status >= 0:
		target.add_status(ziel_status as Enums.Status, 3, 25)
	battle._bonus_stacks = bonus_stacks
	var hp := target.hp
	var block := BlockLibrary.get_block(element_id) as ElementBlock
	var rueckgabe := battle._apply_elemental_hit(caster, target, roh, block)
	var status := Enums.Status.BURN if element_id == &"elem_fire" else Enums.Status.POISON_DOT
	return {"direkt": hp - target.hp, "rueckgabe": rueckgabe,
		"stacks": int(target.get_status(status).get("potency", 0))}


## Feuer und Gift teilen ihre Wirkung: ein Teil der alten Stack-Zahl trifft
## sofort, der Rest wird Stacks (Feuer 70/30, Gift 30/70 bei halber Stärke).
func _test_burn_stacks() -> void:
	print("Feuer und Gift: Direktschaden und Stacks teilen sich die Wirkung:")
	# Alte Regel: Rohwert 100 » 100 Brand-Stacks bzw. 50 Gift-Stacks, kein Treffer.
	var feuer := _elementtreffer(&"elem_fire", 100.0)
	_check(feuer["direkt"] == 70 and feuer["rueckgabe"] == 70,
		"Feuer: 70 %% der alten Stack-Zahl treffen sofort, Rückgabe = Direktschaden (%d/%d)"
		% [feuer["direkt"], feuer["rueckgabe"]])
	_check(feuer["stacks"] == 30, "Feuer: 30 %% der alten Stack-Zahl werden Brand (%d)" % feuer["stacks"])
	var gift := _elementtreffer(&"elem_poison", 100.0)
	_check(gift["direkt"] == 15 and gift["rueckgabe"] == 15,
		"Gift: 30 %% der alten Stack-Zahl (50) treffen sofort, Rückgabe = Direktschaden (%d/%d)"
		% [gift["direkt"], gift["rueckgabe"]])
	_check(gift["stacks"] == 35, "Gift: 70 %% der alten Stack-Zahl werden Gift-Stacks (%d)" % gift["stacks"])
	_check(is_equal_approx(Battle.FEUER_TREFFER_ANTEIL + Battle.FEUER_BRAND_ANTEIL, 1.0)
		and is_equal_approx(Battle.GIFT_TREFFER_ANTEIL + Battle.GIFT_STACK_ANTEIL, 1.0),
		"die Anteile ergeben zusammen die alte Wirkung")
	# Affix „+% Stacks“ hebt nur den Stack-Teil.
	var feuer_plus := _elementtreffer(&"elem_fire", 100.0, 50.0)
	var gift_plus := _elementtreffer(&"elem_poison", 100.0, 50.0)
	_check(feuer_plus["direkt"] == 70 and feuer_plus["stacks"] == 45,
		"+50 %% Stacks: Feuer-Direktschaden bleibt, Brand 30 » 45 (%d/%d)" % [feuer_plus["direkt"], feuer_plus["stacks"]])
	_check(gift_plus["direkt"] == 15 and absi(int(gift_plus["stacks"]) - 53) <= 1,
		"+50 %% Stacks: Gift-Direktschaden bleibt, Stacks 35 » 53 (%d/%d)" % [gift_plus["direkt"], gift_plus["stacks"]])
	# Markiert verstärkt nur den Direktteil.
	var feuer_markiert := _elementtreffer(&"elem_fire", 100.0, 0.0, Enums.Status.MARKED)
	_check(absi(int(feuer_markiert["direkt"]) - 88) <= 1 and feuer_markiert["stacks"] == 30,
		"Markiert +25 %%: Direktschaden steigt, Brand-Stacks nicht (%d/%d)"
		% [feuer_markiert["direkt"], feuer_markiert["stacks"]])
	# Eigenheiten: Feuerseele heilt, Gesteinskörper lässt Gift ganz abperlen.
	var seele := _elementtreffer(&"elem_fire", 40.0, 0.0, -1, &"feuerseele")
	_check(seele["direkt"] == -40 and seele["rueckgabe"] == 0 and seele["stacks"] == 0,
		"Feuerseele: heilt statt Schaden, kein Brand, Rückgabe 0 (%d HP)" % -int(seele["direkt"]))
	var stein := _elementtreffer(&"elem_poison", 100.0, 0.0, -1, &"gesteinskoerper")
	_check(stein["direkt"] == 0 and stein["rueckgabe"] == 0 and stein["stacks"] == 0,
		"Gesteinskörper: Gift macht weder Treffer noch Stacks")

	print("Brand (aufbauend, abklingend):")
	var battle := _battle()
	var caster := _caster(20)
	var target := _fighter("Ziel", false)
	battle.start([caster], [target])
	# Vergleichswert: derselbe Zauber ohne Element trifft mit dem vollen Rohwert.
	var hp_roh := target.hp
	battle.use_skill(caster, _spell(StringName()), target)
	var roh := hp_roh - target.hp

	# Die Bühne färbt eine Zahl nach dem Treffer-Ereignis davor
	# (KampfEffekte.zahlen_merkmale): erst "element" Feuer, dann die Zahl.
	var ereignisse: Array = []
	battle.effekt.connect(func(d: Dictionary) -> void: ereignisse.append(d))
	var hp_feuer := target.hp
	battle.use_skill(caster, _spell(&"elem_fire"), target)
	var direkt := hp_feuer - target.hp
	var stacks_1: int = target.get_status(Enums.Status.BURN)["potency"]
	_check(absi(direkt - roundi(roh * 0.7)) <= 1 and absi(stacks_1 - roundi(roh * 0.3)) <= 1,
		"Feuerzauber: Rohwert %d » %d Direktschaden + %d Brand" % [roh, direkt, stacks_1])
	var arten: Array = ereignisse.map(func(d: Dictionary) -> StringName: return d.get("art"))
	var stelle := arten.find(&"zahl")
	_check(arten.count(&"zahl") == 1 and stelle > 0 and int(ereignisse[stelle].get("wert", 0)) == direkt
		and arten.find(&"element") >= 0 and arten.find(&"element") < stelle
		and int(ereignisse[arten.find(&"element")].get("element", -1)) == Enums.Element.FIRE
		and not arten.slice(0, stelle).has(&"magie") and not arten.slice(0, stelle).has(&"waffe"),
		"der Feuertreffer meldet eine Schadenszahl nach dem Element-Ereignis (Feuerfarbe)")
	battle.use_skill(caster, _spell(&"elem_fire"), target)
	var stacks_2: int = target.get_status(Enums.Status.BURN)["potency"]
	_check(stacks_2 == stacks_1 * 2, "zweiter Treffer addiert Stacks (%d » %d)" % [stacks_1, stacks_2])

	# Tick: Schaden = Stacks, danach halbiert.
	var hp_before := target.hp
	battle.next_turn()  # Zauberer (AGI 0 vs 0 — Reihenfolge egal, wir suchen das Ziel)
	while battle.get_turn_preview().size() > 0 and target.hp == hp_before:
		battle.next_turn()
	_check(hp_before - target.hp == stacks_2, "Tick-Schaden = Stacks (%d)" % stacks_2)
	_check(int(target.get_status(Enums.Status.BURN)["potency"]) == int(stacks_2 / 2.0),
		"Stacks nach Tick halbiert")


## Konzentrieren, Stärken und Markiert wirken nur auf direkte Treffer, nicht
## auf Brand-/Gift-Stacks. Feuer und Gift haben einen Direktteil: Er wird
## verstärkt und verbraucht die Konzentration. Trifft nichts (Feuerseele,
## Gesteinskörper), bleibt sie stehen.
func _test_fokus_und_stacks() -> void:
	print("Konzentrieren, Direktteil und Brand-/Gift-Stacks:")
	for element_id: StringName in [&"elem_fire", &"elem_poison"]:
		var status := Enums.Status.BURN if element_id == &"elem_fire" else Enums.Status.POISON_DOT
		var name := "Feuer" if element_id == &"elem_fire" else "Gift"
		var kampf := _battle()
		var zauberer := _caster(200)
		var ziel := _fighter("Ziel", false, 5000)
		kampf.start([zauberer], [ziel])
		var hp := ziel.hp
		kampf.use_skill(zauberer, _spell(element_id), ziel)
		var direkt_ohne := hp - ziel.hp
		var stacks_ohne: int = ziel.get_status(status)["potency"]
		kampf.concentrate(zauberer)
		hp = ziel.hp
		kampf.use_skill(zauberer, _spell(element_id), ziel)
		var direkt_mit := hp - ziel.hp
		var stacks_mit: int = int(ziel.get_status(status)["potency"]) - stacks_ohne
		_check(direkt_ohne > 0 and absi(direkt_mit - direkt_ohne * 2) <= 2,
			"%s: Konzentration +100 %% verdoppelt den Direktteil (%d statt %d)" % [name, direkt_mit, direkt_ohne])
		_check(stacks_mit == stacks_ohne,
			"%s: Konzentration verändert die Stacks nicht (%d wie %d)" % [name, stacks_mit, stacks_ohne])
		_check(not zauberer.has_status(Enums.Status.FOCUS),
			"%s-Zauber verbraucht die Konzentration" % name)

	var battle := _battle()
	var caster := _caster(20)
	var target := _fighter("Ziel", false, 500)
	battle.start([caster], [target])
	# Trifft nichts, bleibt die Konzentration für den nächsten Angriff. Nur
	# gegen Bosse: sonst höbe der konzentrierte Treffer die Eigenheit auf.
	battle.concentrate(caster)
	target.is_boss = true
	target.eigenheit = &"feuerseele"
	battle.use_skill(caster, _spell(&"elem_fire"), target)
	_check(int(caster.get_status(Enums.Status.FOCUS).get("potency", 0)) == 100
		and not target.has_status(Enums.Status.BURN),
		"Feuerseele saugt das Feuer auf: kein Treffer, kein Brand, Konzentration bleibt")
	target.eigenheit = &"gesteinskoerper"
	battle.use_skill(caster, _spell(&"elem_poison"), target)
	_check(int(caster.get_status(Enums.Status.FOCUS).get("potency", 0)) == 100
		and not target.has_status(Enums.Status.POISON_DOT),
		"Gesteinskörper: Gift trifft nicht, Konzentration bleibt")
	target.is_boss = false
	battle.use_skill(caster, _spell(&"elem_poison"), target)
	_check(not caster.has_status(Enums.Status.FOCUS) and target.eigenheit == &""
		and target.has_status(Enums.Status.POISON_DOT),
		"kein Boss: der konzentrierte Treffer hebt den Gesteinskörper auf und verbraucht die Konzentration")
	target.statuses.clear()
	target.eigenheit = &""
	battle.concentrate(caster)
	target.hp = target.max_hp
	# Der nächste direkte Treffer bekommt den Bonus — und verbraucht ihn.
	var hp := target.hp
	battle.use_skill(caster, _spell(StringName()), target)
	var fokussiert := hp - target.hp
	_check(not caster.has_status(Enums.Status.FOCUS), "der nächste Direkttreffer verbraucht die Konzentration")
	hp = target.hp
	battle.use_skill(caster, _spell(StringName()), target)
	var normal := hp - target.hp
	_check(normal > 0 and absi(fokussiert - normal * 2) <= 2,
		"… und trifft mit +100 %% (%d statt %d)" % [fokussiert, normal])
	# Waffenhieb mit Feuer-Klotz: direkter Treffer plus Stacks » verbraucht.
	var klinge := Skill.new()
	klinge.display_name = "Flammenklinge"
	klinge.blocks.append(BlockLibrary.get_block(&"src_weapon"))
	klinge.blocks.append(BlockLibrary.get_block(&"elem_fire"))
	battle.concentrate(caster)
	_check(battle.use_skill(caster, klinge, target) and not caster.has_status(Enums.Status.FOCUS),
		"Waffenhieb mit Feuer (Direktschaden + Stacks) verbraucht die Konzentration")
	# Regelzeile und Statustext nennen die Stacks als ausgenommen, den Direktteil nicht.
	var regel := Battle.fokus_regel()
	_check((regel.contains("Feuer und Gift") or regel.contains("fire and poison"))
		and not regel.contains("verbrauchen") and not regel.contains("consume"),
		"Regelzeile Konzentrieren: Direktschaden von Feuer und Gift zählt, kein Skill mehr ausgenommen („%s“)" % regel)
	var text := Battle.status_effect_text(Enums.Status.MARKED, 25)
	_check(text.contains("25") and not text.contains("ALLEN") and not text.contains("EVERYONE")
		and (text.contains("Brand") or text.contains("burn")),
		"Statustext Markiert nennt die Ausnahme Brand/Gift („%s“)" % text)


func _test_poison_stacks() -> void:
	print("Gift (halbe Stärke, mehr Stacks als Treffer, permanent):")
	var battle := _battle()
	var caster := _caster(20)
	var target := _fighter("Ziel", false)
	battle.start([caster], [target])

	var hp := target.hp
	battle.use_skill(caster, _spell(&"elem_fire"), target)
	var burn_stacks: int = target.get_status(Enums.Status.BURN)["potency"]
	var feuer_wirkung := hp - target.hp + burn_stacks
	hp = target.hp
	battle.use_skill(caster, _spell(&"elem_poison"), target)
	var poison_stacks: int = target.get_status(Enums.Status.POISON_DOT)["potency"]
	var gift_direkt := hp - target.hp
	_check(gift_direkt > 0 and poison_stacks > gift_direkt,
		"Gift trifft direkt und legt mehr Stacks, als es trifft (%d Treffer, %d Stacks)" % [gift_direkt, poison_stacks])
	_check(absi((gift_direkt + poison_stacks) * 2 - feuer_wirkung) <= 2,
		"Gift wirkt halb so stark wie Feuer (Treffer + Stacks: %d gegen %d)" % [gift_direkt + poison_stacks, feuer_wirkung])

	# Zwei Ticks: Gift bleibt konstant, klingt nie ab.
	for i in 4:
		battle.next_turn()
	var after_ticks: int = target.get_status(Enums.Status.POISON_DOT)["potency"]
	_check(after_ticks == poison_stacks, "Gift-Stacks bleiben nach Ticks unverändert")
	_check(target.has_status(Enums.Status.POISON_DOT), "Gift läuft nie von selbst ab")

	# Nur Kurieren entfernt Gift.
	var cure := ConsumableLibrary.get_def(&"gegengift")
	battle.use_consumable(caster, cure, target)
	_check(not target.has_status(Enums.Status.POISON_DOT), "Gegengift entfernt Gift-Stacks")


func _test_ice() -> void:
	print("Eis (Einfrieren + Zerschmettern):")
	var battle := _battle(3)
	var caster := _caster(20)
	var attacker := _fighter("Nahkämpfer")
	attacker.stats.strength = 10
	attacker.innate_weapon_damage = 10
	var target := _fighter("Ziel", false, 80)
	battle.start([caster, attacker], [target])

	# Einfrieren erzwingen (Chance): so oft wirken, bis FROZEN liegt.
	var zustaende: Array = []
	battle.effekt.connect(func(d: Dictionary) -> void:
		if d.get("art") == &"zustand":
			zustaende.append(d))
	var frozen := false
	for i in 20:
		battle.use_skill(caster, _spell(&"elem_ice"), target)
		if target.has_status(Enums.Status.FROZEN):
			frozen = true
			break
	_check(frozen, "Eis friert das Ziel ein (über mehrere Versuche)")
	_check(zustaende.size() == 1 and zustaende[0].get("an") == target
		and int(zustaende[0].get("status", -1)) == Enums.Status.FROZEN,
		"Einfrieren meldet den Zustand einmal an die Bühne, das bloße Unterkühlen nicht (%d)" % zustaende.size())

	# Physischer Treffer zerschmettert: Bonusschaden + Eis weg.
	target.hp = target.max_hp
	var hp_before := target.hp
	battle.basic_attack(attacker, target)
	var shatter_damage := hp_before - target.hp
	_check(not target.has_status(Enums.Status.FROZEN), "physischer Treffer bricht das Eis")

	target.statuses.clear()
	target.hp = target.max_hp
	hp_before = target.hp
	battle.basic_attack(attacker, target)
	var normal_damage := hp_before - target.hp
	_check(shatter_damage > normal_damage,
		"Zerschmettern macht Bonusschaden (%d > %d)" % [shatter_damage, normal_damage])


func _test_lightning() -> void:
	print("Blitz (Kette + Betäubungs-Chance):")
	var battle := _battle(2)
	var caster := _caster(20)
	var target_a := _fighter("A", false, 60)
	var target_b := _fighter("B", false, 60)
	battle.start([caster], [target_a, target_b])

	var b_before := target_b.hp
	battle.use_skill(caster, _spell(&"elem_lightning"), target_a)
	_check(target_b.hp < b_before, "Blitz springt auf das zweite Ziel über")
	_check(b_before - target_b.hp < target_a.max_hp - target_a.hp,
		"Ketten-Sprung macht weniger Schaden als der Haupttreffer")

	var zustaende: Array = []
	battle.effekt.connect(func(d: Dictionary) -> void:
		if d.get("art") == &"zustand":
			zustaende.append(d))
	var stunned := false
	for i in 30:
		target_a.statuses.clear()
		zustaende.clear()
		battle.use_skill(caster, _spell(&"elem_lightning"), target_a)
		if target_a.has_status(Enums.Status.STUN):
			stunned = true
			break
	_check(stunned, "Blitz betäubt gelegentlich (über mehrere Versuche)")
	_check(zustaende.size() == 1 and zustaende[0].get("an") == target_a
		and int(zustaende[0].get("status", -1)) == Enums.Status.STUN,
		"die Betäubung durch den Blitz meldet den Zustand an die Bühne (%d)" % zustaende.size())


func _test_holy() -> void:
	print("Heilig (Anti-Untot + Heilung):")
	var battle := _battle()
	var caster := _caster(20)
	var ally := _fighter("Verbündeter")
	var mortal := _fighter("Sterblicher", false, 80)
	var undead := _fighter("Untoter", false, 80)
	undead.is_undead = true
	battle.start([caster, ally], [mortal, undead])

	battle.use_skill(caster, _spell(&"elem_holy"), mortal)
	var mortal_damage := mortal.max_hp - mortal.hp
	battle.use_skill(caster, _spell(&"elem_holy"), undead)
	var undead_damage := undead.max_hp - undead.hp
	_check(undead_damage > mortal_damage,
		"Heilig macht Bonusschaden gegen Untote (%d > %d)" % [undead_damage, mortal_damage])

	# Heilig + Form „Verbündeter" = gezielte Einzelheilung.
	ally.hp = 10
	battle.use_skill(caster, _spell(&"elem_holy", [&"form_ally"]), ally)
	_check(ally.hp > 10, "Heilig-Zauber auf Verbündeten heilt statt zu schaden (+%d HP)" % (ally.hp - 10))


func _test_dark() -> void:
	print("Dunkel (Lebensraub + Fluch):")
	var battle := _battle()
	var caster := _caster(20)
	var target := _fighter("Ziel", false, 80)
	battle.start([caster], [target])
	var flueche: Array = []
	battle.effekt.connect(func(d: Dictionary) -> void:
		if d.get("art") == &"zustand" and int(d.get("status", -1)) == Enums.Status.CURSED:
			flueche.append(d))

	caster.hp = 30
	battle.use_skill(caster, _spell(&"elem_dark"), target)
	_check(caster.hp > 30, "Dunkel raubt Leben (+%d HP)" % (caster.hp - 30))
	_check(target.has_status(Enums.Status.CURSED), "Ziel ist verflucht")
	_check(flueche.size() == 1 and flueche[0].get("an") == target,
		"der Fluch meldet sich beim Anlegen an die Bühne (%d)" % flueche.size())

	# Fluch: Ziel nimmt mehr Schaden.
	target.hp = target.max_hp
	var cursed_before := target.hp
	battle.use_skill(caster, _spell(StringName()), target)  # roher Zauber
	var cursed_damage := cursed_before - target.hp
	target.statuses.clear()
	target.hp = target.max_hp
	battle.use_skill(caster, _spell(StringName()), target)
	var clean_damage := target.max_hp - target.hp
	_check(cursed_damage > clean_damage,
		"Verfluchte nehmen mehr Schaden (%d > %d)" % [cursed_damage, clean_damage])
	# Zwei weitere Dunkeltreffer: der erste verflucht neu, der zweite trifft
	# einen schon Verfluchten.
	flueche.clear()
	target.hp = target.max_hp
	battle.use_skill(caster, _spell(&"elem_dark"), target)
	battle.use_skill(caster, _spell(&"elem_dark"), target)
	_check(flueche.size() == 1, "ein schon Verfluchter meldet den Fluch nicht bei jedem Treffer neu (%d)" % flueche.size())


func _test_new_modifiers() -> void:
	print("Neue Modifikatoren:")
	# Durchdringung: ignoriert Teil der Resistenz.
	var battle := _battle()
	var caster := _caster(20)
	var armored := _fighter("Gepanzert", false, 80)
	armored.magic_resist = 15
	battle.start([caster], [armored])
	battle.use_skill(caster, _spell(StringName()), armored)
	var without_pierce := armored.max_hp - armored.hp
	armored.hp = armored.max_hp
	battle.use_skill(caster, _spell(StringName(), [&"mod_pierce"]), armored)
	var with_pierce := armored.max_hp - armored.hp
	_check(with_pierce > without_pierce,
		"Durchdringung erhöht Schaden gegen Resistenz (%d > %d)" % [with_pierce, without_pierce])

	# Hinrichtung: Bonus unter 30% HP.
	var victim := _fighter("Opfer", false, 80)
	var battle_2 := _battle()
	battle_2.start([caster], [victim])
	victim.hp = roundi(victim.max_hp * 0.2)
	var low_before := victim.hp
	battle_2.use_skill(caster, _spell(StringName(), [&"mod_execute"]), victim)
	var execute_low := low_before - victim.hp
	victim.hp = victim.max_hp
	battle_2.use_skill(caster, _spell(StringName(), [&"mod_execute"]), victim)
	var execute_high := victim.max_hp - victim.hp
	_check(execute_low > execute_high,
		"Hinrichtung: mehr Schaden unter 30%% HP (%d > %d)" % [execute_low, execute_high])

	# Überladung: mehr Schaden, mehr Kosten.
	var plain := _spell(StringName())
	var overloaded := _spell(StringName(), [&"mod_overload"])
	_check(overloaded.get_mp_cost(caster) > plain.get_mp_cost(caster),
		"Überladung erhöht die MP-Kosten")

# --- Wasser und Erde (2026-11-11) ---------------------------------------------

## Ein Elementtreffer mit festem Rohwert auf ein Gegner-Ziel, das `bereiten`
## vorher zurechtmacht (Rüstung, Zustände …). Gibt Kampf, Ziel und den
## Direktschaden zurück: {"battle", "ziel", "schaden"}.
func _treffer_auf(element_id: StringName, roh: float, bereiten: Callable = Callable(),
		pierce := 0.0, signatur := 1.0, seed_value := 1) -> Dictionary:
	var battle := _battle(seed_value)
	var caster := _caster(20)
	var target := _fighter("Ziel", false, 2000)
	battle.start([caster], [target])
	if bereiten.is_valid():
		bereiten.call(target)
	var hp := target.hp
	battle._apply_elemental_hit(caster, target, roh,
		BlockLibrary.get_block(element_id) as ElementBlock, pierce, signatur)
	return {"battle": battle, "ziel": target, "schaden": hp - target.hp}


func _test_enum_stabil() -> void:
	print("Enums: alte Zahlenwerte bleiben (Spielstände und Netz speichern Zahlen):")
	_check(Enums.Element.NONE == 0 and Enums.Element.FIRE == 1 and Enums.Element.ICE == 2
		and Enums.Element.LIGHTNING == 3 and Enums.Element.POISON == 4 and Enums.Element.HOLY == 5
		and Enums.Element.DARK == 6, "die sechs alten Elemente tragen ihre Zahlen 1–6")
	_check(Enums.Element.WATER == 7 and Enums.Element.EARTH == 8 and Enums.Element.size() == 9,
		"Wasser = 7 und Erde = 8 hängen hinten an")
	_check(Enums.Status.FROZEN == 15 and Enums.Status.EXHAUSTED == 24 and Enums.Status.MANARAUB == 39
		and Enums.Status.DURCHNAESST == 40 and Enums.Status.AUS_DEM_TRITT == 41 and Enums.Status.size() == 42,
		"Durchnässt = 40 und Aus dem Tritt = 41 hängen hinter Manaraub (39), nichts hat sich verschoben")
	var ohne: Array = []
	for element: int in Enums.Element.values():
		if element == Enums.Element.NONE:
			continue
		if BlockLibrary.element_block(element) == null or not Stil3D.ELEMENT_FARBEN.has(element) \
				or not Eigenheiten.ELEMENT_ART.has(element) \
				or not Eigenheiten.TREFFER_NAMEN.has(Eigenheiten.ELEMENT_ART.get(element, &"")) \
				or element not in Skill.BEZUG_ELEMENT.values():
			ohne.append(Enums.Element.keys()[element])
	_check(ohne.is_empty(), "jedes Element hat Klotz, Farbe, Treffer-Art und Affix-Bezug (offen: %s)" % str(ohne))
	_check(BlockLibrary.get_block(&"elem_water").unlock_level == 8
		and BlockLibrary.get_block(&"elem_earth").unlock_level == 12,
		"Klötze: Wasser ab Level 8, Erde ab Level 12")
	var farben := Stil3D.ELEMENT_FARBEN
	var abstand := func(a: Color, b: Color) -> float:
		return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()
	_check(abstand.call(farben[Enums.Element.WATER], farben[Enums.Element.ICE]) > 0.4
		and abstand.call(farben[Enums.Element.EARTH], farben[Enums.Element.FIRE]) > 0.3,
		"Wasser hebt sich von Eis ab, Erde von Feuer (Farbabstand)")


func _test_wasser() -> void:
	print("Wasser (Faktor, Durchnässt und seine Wechselwirkungen):")
	var dunkel := _treffer_auf(&"elem_dark", 400.0)
	var wasser := _treffer_auf(&"elem_water", 400.0)
	_check(absi(int(wasser["schaden"]) - roundi(int(dunkel["schaden"]) * Battle.WASSER_SCHADEN)) <= 1
		and is_equal_approx(Battle.WASSER_SCHADEN, 0.8),
		"Wasser trifft magisch mit Faktor 0,8 (%d gegen %d ohne Faktor)" % [wasser["schaden"], dunkel["schaden"]])
	var ziel: Combatant = wasser["ziel"]
	var nass: Dictionary = ziel.get_status(Enums.Status.DURCHNAESST)
	_check(not nass.is_empty() and int(nass["turns"]) == 2 and Battle.DURCHNAESST_ZUEGE == 2,
		"das Ziel ist 2 Züge durchnässt")
	var resistent := _treffer_auf(&"elem_water", 400.0, func(z: Combatant) -> void: z.magic_resist = 20)
	_check(int(resistent["schaden"]) < int(wasser["schaden"]), "Magieresistenz mindert den Wassertreffer")
	_check(Enums.Status.DURCHNAESST in Battle.CURABLE_STATUSES
		and ConsumableLibrary.get_def(&"trockentuch").cures == [Enums.Status.DURCHNAESST],
		"Durchnässt ist heilbar (Trockentuch, Allheilmittel, Reinigen)")

	# Der Zustand wird einmal gemeldet, ein zweiter Treffer frischt nur auf.
	var battle := _battle()
	var caster := _caster(20)
	var gegner := _fighter("Nass", false, 2000)
	battle.start([caster], [gegner])
	var meldungen: Array = []
	battle.effekt.connect(func(d: Dictionary) -> void:
		if d.get("art") == &"zustand" and int(d.get("status", -1)) == Enums.Status.DURCHNAESST:
			meldungen.append(d))
	battle.use_skill(caster, _spell(&"elem_water"), gegner)
	gegner.get_status(Enums.Status.DURCHNAESST)["turns"] = 1
	battle.use_skill(caster, _spell(&"elem_water"), gegner)
	_check(meldungen.size() == 1 and int(gegner.get_status(Enums.Status.DURCHNAESST)["turns"]) == 2,
		"„Durchnässt“ erscheint einmal an der Figur, der zweite Treffer erneuert die Dauer")

	var nass_machen := func(z: Combatant) -> void: z.add_status(Enums.Status.DURCHNAESST, 2, 0)
	# Blitz ×1,5.
	var blitz_trocken := _treffer_auf(&"elem_lightning", 400.0)
	var blitz_nass := _treffer_auf(&"elem_lightning", 400.0, nass_machen)
	_check(absi(int(blitz_nass["schaden"]) - roundi(int(blitz_trocken["schaden"]) * Battle.NASS_BLITZ_FAKTOR)) <= 1
		and is_equal_approx(Battle.NASS_BLITZ_FAKTOR, 1.5),
		"Blitz trifft ein durchnässtes Ziel ×1,5 (%d gegen %d)" % [blitz_nass["schaden"], blitz_trocken["schaden"]])
	# Eis: doppelte Chance.
	_check(is_equal_approx(Battle.eis_einfrier_chance(1.0, false), Battle.ICE_FREEZE_CHANCE)
		and is_equal_approx(Battle.eis_einfrier_chance(1.0, true), 2.0 * Battle.ICE_FREEZE_CHANCE)
		and is_equal_approx(Battle.eis_einfrier_chance(0.5, true), 2.0 * Battle.eis_einfrier_chance(0.5, false))
		and is_equal_approx(Battle.eis_einfrier_chance(3.0, true), 100.0),
		"Eis friert Durchnässte mit doppelter Chance ein (höchstens 100 %)")
	var immer := true
	var trocken_frei := false
	for i in 12:
		var eis_nass := _treffer_auf(&"elem_ice", 50.0, nass_machen, 0.0, 1.0, 100 + i)
		immer = immer and (eis_nass["ziel"] as Combatant).has_status(Enums.Status.FROZEN)
		var eis_trocken := _treffer_auf(&"elem_ice", 50.0, Callable(), 0.0, 1.0, 100 + i)
		trocken_frei = trocken_frei or not (eis_trocken["ziel"] as Combatant).has_status(Enums.Status.FROZEN)
	_check(immer and trocken_frei, "12 Eistreffer: durchnässt friert jeder ein (2 × 50 %), trocken nicht jeder")
	# Feuer: halber Brand, und Wasser löscht.
	var feuer := BlockLibrary.get_block(&"elem_fire") as ElementBlock
	_check(Battle.element_stack_zahl(400.0, feuer, 1.0, 0.0, true) * 2 == Battle.element_stack_zahl(400.0, feuer, 1.0)
		and Battle.element_stack_zahl(400.0, BlockLibrary.get_block(&"elem_poison") as ElementBlock, 1.0, 0.0, true)
			== Battle.element_stack_zahl(400.0, BlockLibrary.get_block(&"elem_poison") as ElementBlock, 1.0),
		"Stack-Formel: Feuer legt auf Durchnässte halben Brand, Gift bleibt")
	var brand_trocken := _treffer_auf(&"elem_fire", 400.0)
	var brand_nass := _treffer_auf(&"elem_fire", 400.0, nass_machen)
	var stacks_trocken := int((brand_trocken["ziel"] as Combatant).get_status(Enums.Status.BURN)["potency"])
	var stacks_nass := int((brand_nass["ziel"] as Combatant).get_status(Enums.Status.BURN)["potency"])
	_check(stacks_nass * 2 == stacks_trocken and int(brand_nass["schaden"]) == int(brand_trocken["schaden"]),
		"im Kampf: halbe Brand-Stacks (%d statt %d), der Direkttreffer bleibt" % [stacks_nass, stacks_trocken])
	var geloescht := _treffer_auf(&"elem_water", 100.0, func(z: Combatant) -> void:
		z.add_status(Enums.Status.BURN, -1, 41))
	_check(int((geloescht["ziel"] as Combatant).get_status(Enums.Status.BURN)["potency"]) == 20,
		"ein Wassertreffer halbiert den vorhandenen Brand (41 → 20)")
	var letzter := _treffer_auf(&"elem_water", 100.0, func(z: Combatant) -> void:
		z.add_status(Enums.Status.BURN, -1, 1))
	_check(not (letzter["ziel"] as Combatant).has_status(Enums.Status.BURN), "der letzte Brand-Stack erlischt ganz")
	# Wasser bleibt ein Angriffselement: auf Verbündete wirkt es nicht.
	var kampf := _battle()
	var magier := _caster(20)
	var freund := _fighter("Freund")
	kampf.start([magier, freund], [_fighter("Gegner", false, 100)])
	freund.add_status(Enums.Status.BURN, -1, 40)
	var hp := freund.hp
	kampf.use_skill(magier, _spell(&"elem_water", [&"form_ally"]), freund)
	_check(freund.hp == hp and not freund.has_status(Enums.Status.DURCHNAESST)
		and int(freund.get_status(Enums.Status.BURN)["potency"]) == 40,
		"Wasser auf einen Verbündeten: kein Schaden, keine Nässe, der Brand bleibt")
	# Gegenweg: Wasser hebt die Feuerseele auf wie Eis.
	var seele := _treffer_auf(&"elem_water", 100.0, func(z: Combatant) -> void: z.eigenheit = &"feuerseele")
	_check((seele["ziel"] as Combatant).eigenheit == &"" and (seele["ziel"] as Combatant).eigenheit_aufgehoben == &"feuerseele",
		"ein Wassertreffer hebt die Feuerseele auf")


func _test_erde() -> void:
	print("Erde (gegen Rüstung als Stumpf, zertrümmert):")
	var mit_klasse := func(klasse: Enums.ArmorClass, mres := 0) -> Callable:
		return func(z: Combatant) -> void:
			z.armor = 6
			z.natur_klasse = klasse
			z.magic_resist = mres
	var leder := _treffer_auf(&"elem_earth", 400.0, mit_klasse.call(Enums.ArmorClass.LEATHER))
	var platte := _treffer_auf(&"elem_earth", 400.0, mit_klasse.call(Enums.ArmorClass.PLATE))
	var knochen := _treffer_auf(&"elem_earth", 400.0, mit_klasse.call(Enums.ArmorClass.KNOCHEN))
	var ungeruestet := _treffer_auf(&"elem_earth", 400.0)
	_check(int(platte["schaden"]) > int(leder["schaden"]) and int(knochen["schaden"]) == int(platte["schaden"])
		and int(leder["schaden"]) < int(ungeruestet["schaden"]),
		"gleiche Rüstungszahl: Platte und Knochen halten den Erdtreffer schlechter aus als Leder (%d > %d, ohne Rüstung %d)"
		% [platte["schaden"], leder["schaden"], ungeruestet["schaden"]])
	var magiefest := _treffer_auf(&"elem_earth", 400.0, mit_klasse.call(Enums.ArmorClass.LEATHER, 40))
	_check(int(magiefest["schaden"]) == int(leder["schaden"]),
		"Magieresistenz ändert den Erdtreffer nicht (%d = %d)" % [magiefest["schaden"], leder["schaden"]])
	var dunkel_fest := _treffer_auf(&"elem_dark", 400.0, mit_klasse.call(Enums.ArmorClass.LEATHER, 40))
	var dunkel := _treffer_auf(&"elem_dark", 400.0, mit_klasse.call(Enums.ArmorClass.LEATHER))
	_check(int(dunkel_fest["schaden"]) < int(dunkel["schaden"]), "… einen magischen Treffer mindert sie (Gegenprobe)")

	# Was an der Rüstung hängt, wirkt; was am Magieschaden hängt, nicht.
	var mit_status := func(status: Enums.Status) -> Callable:
		return func(z: Combatant) -> void:
			z.armor = 6
			z.natur_klasse = Enums.ArmorClass.LEATHER
			z.add_status(status, 3, 50)
	_check(int(_treffer_auf(&"elem_earth", 400.0, mit_status.call(Enums.Status.DEF_UP))["schaden"]) < int(leder["schaden"]),
		"Wappnen mindert den Erdtreffer")
	_check(int(_treffer_auf(&"elem_earth", 400.0, mit_status.call(Enums.Status.ARMOR_BREAK))["schaden"]) > int(leder["schaden"]),
		"Rüstungsriss verstärkt ihn")
	_check(int(_treffer_auf(&"elem_earth", 400.0, mit_status.call(Enums.Status.EISERNE_ABWEHR))["schaden"]) < int(leder["schaden"]),
		"Eiserne Abwehr mindert ihn")
	_check(int(_treffer_auf(&"elem_earth", 400.0, mit_status.call(Enums.Status.MAGIE_SCHUTZ))["schaden"]) == int(leder["schaden"])
		and int(_treffer_auf(&"elem_earth", 400.0, mit_status.call(Enums.Status.MAGIE_BRUCH))["schaden"]) == int(leder["schaden"]),
		"Magieschild und Magiebruch wirken nicht")
	_check(int(_treffer_auf(&"elem_earth", 400.0, mit_status.call(Enums.Status.ELEMENT_SCHUTZ))["schaden"]) < int(leder["schaden"]),
		"Elementschutz wirkt (es bleibt ein Elementtreffer)")
	_check(int(_treffer_auf(&"elem_earth", 400.0, mit_klasse.call(Enums.ArmorClass.LEATHER), 0.5)["schaden"]) > int(leder["schaden"]),
		"Durchschlag hebelt die Rüstung aus wie bei einem Waffenhieb")

	# Zertrümmern: 10 % je Treffer im Zähler der Stumpf-Waffen, Deckel 50 %.
	var battle := _battle()
	var caster := _caster(20)
	var target := _fighter("Ziel", false, 5000)
	battle.start([caster], [target])
	target.armor = 6
	var erde := BlockLibrary.get_block(&"elem_earth") as ElementBlock
	var ruestung_vorher := target.armor_against(Enums.PhysicalSubtype.SLASH)
	var erster := battle._apply_elemental_hit(caster, target, 400.0, erde)
	_check(target.armor_shred == 10 and Battle.ERDE_ZERTRUEMMERN == 10, "ein Erdtreffer zertrümmert 10 % Rüstung")
	_check(target.armor_against(Enums.PhysicalSubtype.SLASH) < ruestung_vorher
		and target.armor_against(Enums.PhysicalSubtype.PIERCE) < ruestung_vorher,
		"davon profitieren danach auch Schnitt und Stich")
	var zweiter := battle._apply_elemental_hit(caster, target, 400.0, erde)
	_check(zweiter > erster, "der nächste Erdtreffer trifft die zertrümmerte Rüstung härter (%d > %d)" % [zweiter, erster])
	for i in 6:
		battle._apply_elemental_hit(caster, target, 400.0, erde)
	_check(target.armor_shred == 50 and Combatant.ZERTRUEMMERN_MAX == 50, "Deckel 50 % nach acht Treffern")
	target.armor_shred = 45  # neun Hiebe einer Stumpf-Waffe
	battle._apply_elemental_hit(caster, target, 400.0, erde)
	_check(target.armor_shred == 50, "Stumpf-Waffe und Erde teilen sich Zähler und Deckel (45 + 10 → 50)")
	target.armor_shred = 0
	battle._apply_elemental_hit(caster, target, 400.0, erde, 0.0, 2.0)
	_check(target.armor_shred == 20 and Battle.erde_zertruemmern(1.5) == 15,
		"die Element-Signatur skaliert das Zertrümmern (×2 → 20 %, Stab ×1,5 → 15 %)")

	# Schlamm nur auf Durchnässte.
	var schlamm := _treffer_auf(&"elem_earth", 100.0, func(z: Combatant) -> void:
		z.add_status(Enums.Status.DURCHNAESST, 2, 0))
	var slow: Dictionary = (schlamm["ziel"] as Combatant).get_status(Enums.Status.SLOW)
	_check(not slow.is_empty() and int(slow["potency"]) == Battle.SCHLAMM_TEMPO and int(slow["turns"]) == Battle.SCHLAMM_ZUEGE
		and not (ungeruestet["ziel"] as Combatant).has_status(Enums.Status.SLOW),
		"Erde verlangsamt ein durchnässtes Ziel (Schlamm), ein trockenes nicht")

	# Für Eigenheiten und Waffen-Reaktionen bleibt der Erdtreffer ein Zauber.
	var immer := true
	for i in 20:
		var flatter := _treffer_auf(&"elem_earth", 100.0, func(z: Combatant) -> void: z.eigenheit = &"flatterhaft",
			0.0, 1.0, 200 + i)
		immer = immer and int(flatter["schaden"]) > 0
	_check(immer, "Flatterhaft weicht dem Erdzauber nie aus (20 Treffer)")
	var kristall := _treffer_auf(&"elem_earth", 400.0, func(z: Combatant) -> void: z.eigenheit = &"kristallpanzer")
	_check(absi(int(kristall["schaden"]) * 2 - int(ungeruestet["schaden"])) <= 2
		and (kristall["ziel"] as Combatant).eigenheit == &"kristallpanzer",
		"der Kristallpanzer halbiert ihn wie jeden Zauber und zerbricht nicht (stumpfe Gegenwege brauchen die Waffe)")
	var konter := _treffer_auf(&"elem_earth", 100.0, func(z: Combatant) -> void:
		z.innate_weapon_damage = 50
		z.add_status(Enums.Status.COUNTER, 3, 100))
	var magier: Combatant = (konter["battle"] as Battle).players[0]
	_check(magier.hp == magier.max_hp, "die Konter-Haltung antwortet nicht auf den Erdzauber")
	var keule := _battle()
	var schlaeger := _caster(20)
	schlaeger.equip(ItemLibrary.make_item(&"knueppel", 1))
	var opfer := _fighter("Opfer", false, 5000)
	keule.start([schlaeger], [opfer])
	keule._apply_elemental_hit(schlaeger, opfer, 100.0, erde)
	_check(schlaeger.weapon_family() == &"stumpf" and opfer.armor_shred == 10,
		"die Stumpf-Eigenheit der Waffe zählt beim Erdzauber nicht mit (10 %, nicht 15 %)")
	# Zerschmettern: ein Erdtreffer bricht das Eis mit Bonus.
	var eis := _treffer_auf(&"elem_earth", 400.0, func(z: Combatant) -> void: z.add_status(Enums.Status.FROZEN, 1, 0))
	_check(int(eis["schaden"]) > int(ungeruestet["schaden"]) and not (eis["ziel"] as Combatant).has_status(Enums.Status.FROZEN),
		"ein Erdtreffer zerschmettert Eingefrorene (Bonus, das Eis bricht)")
	# Zauber bleibt Zauber: Schweigen verhindert ihn.
	var stumm := _battle()
	var stiller := _caster(20)
	var ziel := _fighter("Ziel", false, 500)
	stumm.start([stiller], [ziel])
	stiller.add_status(Enums.Status.SCHWEIGEN, 2, 0)
	var hp := ziel.hp
	stumm.use_skill(stiller, _spell(&"elem_earth"), ziel)
	_check(ziel.hp == hp, "Schweigen verhindert den Erdzauber")


func _test_gegner_tabelle() -> void:
	print("Gegner: Schwächen und Resistenzen der neuen Elemente:")
	var ungueltig: Array = []
	var zahl := {}
	for element: int in [Enums.Element.WATER, Enums.Element.EARTH]:
		zahl[element] = {"schwach": [], "resistent": []}
	for archetype in EnemyLibrary.all_archetypes():
		for element: int in Enums.Element.values():
			if element == Enums.Element.NONE:
				continue
			var faktor := float(archetype.element_faktoren.get(element, 1.0))
			if not (is_equal_approx(faktor, 0.5) or is_equal_approx(faktor, 1.0) or is_equal_approx(faktor, 1.5)):
				ungueltig.append("%s/%s" % [archetype.id, Enums.Element.keys()[element]])
			if zahl.has(element) and faktor > 1.0:
				zahl[element]["schwach"].append(archetype.id)
			elif zahl.has(element) and faktor < 1.0:
				zahl[element]["resistent"].append(archetype.id)
	_check(ungueltig.is_empty(), "jeder Grundtyp hat für jedes Element einen gültigen Faktor (0,5 / 1 / 1,5) %s" % str(ungueltig))
	for element: int in zahl:
		var name: String = Enums.Element.keys()[element]
		var schwach: Array = zahl[element]["schwach"]
		var resistent: Array = zahl[element]["resistent"]
		_check(schwach.size() >= 6 and schwach.size() <= 9,
			"%s: 6–9 Grundtypen sind schwach (%d: %s)" % [name, schwach.size(), str(schwach)])
		_check(resistent.size() >= 5 and resistent.size() <= 8,
			"%s: 5–8 Grundtypen sind resistent (%d: %s)" % [name, resistent.size(), str(resistent)])
		var luecken: Array = []
		for biom: int in Enums.Biome.values():
			var hat_schwach := false
			var hat_resistent := false
			for archetype in EnemyLibrary.archetypes_for_biome(biom):
				hat_schwach = hat_schwach or archetype.id in schwach
				hat_resistent = hat_resistent or archetype.id in resistent
			if not (hat_schwach and hat_resistent):
				luecken.append(Enums.Biome.keys()[biom])
		_check(luecken.is_empty(), "%s: jedes Biom hat Schwäche-Ziele und Resistenzen %s" % [name, str(luecken)])
	# Gepanzerte und Skelette sind über die Rüstungsklasse erdanfällig, nicht doppelt.
	var doppelt: Array = []
	for archetype in EnemyLibrary.all_archetypes():
		if archetype.armor_class in [Enums.ArmorClass.PLATE, Enums.ArmorClass.KNOCHEN] \
				and float(archetype.element_faktoren.get(Enums.Element.EARTH, 1.0)) > 1.0:
			doppelt.append(archetype.id)
	_check(doppelt.is_empty(), "Platte und Knochen stehen nicht zusätzlich als erdschwach in der Tabelle %s" % str(doppelt))
