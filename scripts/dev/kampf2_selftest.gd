extends SceneTree
## Headless-Selbsttest für „Kampf, zweiter Teil“ (Lutz 2026-12-20): Gruppen-Rolle Jäger,
## Konzentrieren hebt nur eine Sache auf.
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/kampf2_selftest.gd

var failures := 0
## Wer wie oft getroffen wurde (Schadenszahl-Ereignisse des Kampfs), je Zielname.
var _treffer: Dictionary = {}


func _init() -> void:
	var waechter := FehlerWaechter.anmelden()
	_test_jaeger_rolle()
	_test_jaeger_ziel()
	_test_jaeger_gegenwege()
	_test_jaeger_flaechen()
	_test_fokus_eine_sache()
	_test_fokus_hauptziel()
	_test_texte()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Tests zu Kampf, zweiter Teil bestanden")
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


# --- Bausteine -----------------------------------------------------------------------

func _stats(wert: int) -> StatBlock:
	var stats := StatBlock.new()
	for stat in StatBlock.STAT_NAMES:
		stats.set(stat, wert)
	return stats


func _gegner(archetyp: StringName, stufe := 5) -> Combatant:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return EnemyFactory.build(EnemyLibrary.get_archetype(archetyp), stufe, rng, [], -1, Enums.Element.NONE, false)


## Held mit riesigen HP (stirbt nie), Level 100 für Skill-Sockel.
func _held(name := "Held") -> Combatant:
	var held := Combatant.create(name, _stats(20), true)
	held.level = 100
	held.peak_level = 100
	held.max_hp = 100000
	held.hp = held.max_hp
	held.max_mp = 100000
	held.mp = held.max_mp
	return held


func _kampf(helden: Array[Combatant], gegner: Array[Combatant]) -> Battle:
	var battle := Battle.new()
	battle.crit_enabled = false
	battle.rng.seed = 3
	battle.start(helden, gegner)
	battle.effekt.connect(func(daten: Dictionary) -> void:
		if daten.get("art") == &"zahl" and daten.get("an") != null and daten.get("von") != null \
				and not (daten["von"] as Combatant).is_player:
			var name := (daten["an"] as Combatant).display_name
			_treffer[name] = int(_treffer.get(name, 0)) + 1)
	return battle


## Gegner ohne Eigenheit, Verstärkungsruf und Flucht, mit viel HP und MP.
func _stark(archetyp := &"wolf") -> Combatant:
	var g := _gegner(archetyp)
	g.eigenheit = &""
	g.can_call_reinforcements = false
	g.flee_chance = 0.0
	g.max_hp = 1000000
	g.hp = g.max_hp
	g.max_mp = 100000
	g.mp = g.max_mp
	g.skills = []
	return g


func _jaeger() -> Combatant:
	var j := _stark()
	j.rolle = GruppenRollen.JAEGER
	j.display_name = GruppenRollen.name_von(GruppenRollen.JAEGER) + ": " + j.display_name
	return j


func _skill(extra: Array) -> Skill:
	var skill := Skill.new()
	skill.display_name = "Probe"
	skill.blocks = [BlockLibrary.get_block(&"src_weapon")]
	for id: StringName in extra:
		skill.blocks.append(BlockLibrary.get_block(id))
	return skill


func _zauber(extra: Array) -> Skill:
	var skill := Skill.new()
	skill.display_name = "Zauber"
	skill.blocks = [BlockLibrary.get_block(&"src_spell")]
	for id: StringName in extra:
		skill.blocks.append(BlockLibrary.get_block(id))
	return skill


## Vier Helden: A voll, B bei 60 %, C bei 90 %, D voll.
func _party() -> Array[Combatant]:
	var party: Array[Combatant] = []
	for name in ["A", "B", "C", "D"]:
		party.append(_held(name))
	_hp_setzen(party)
	return party


func _hp_setzen(party: Array[Combatant]) -> void:
	party[0].hp = party[0].max_hp
	party[1].hp = roundi(party[1].max_hp * 0.6)
	party[2].hp = roundi(party[2].max_hp * 0.9)
	party[3].hp = party[3].max_hp


## Lässt `akteur` n Züge der Gegner-KI nehmen; nach jedem Zug stehen die HP wieder wie
## vorher. Gibt zurück, wie oft jeder Held (nach Name) getroffen wurde.
func _lauf(battle: Battle, akteur: Combatant, n: int, party: Array[Combatant]) -> Dictionary:
	_treffer.clear()
	for i in n:
		_hp_setzen(party)
		for held in party:
			held.statuses = held.statuses.filter(func(e: Dictionary) -> bool:
				return e["status"] in [Enums.Status.PROVOKATION, Enums.Status.DECKUNG, Enums.Status.PROTECT])
		akteur.mp = akteur.max_mp  # Waffen-Skills kosten MP (3 % der Max-MP)
		battle.ai_take_turn(akteur)
	return _treffer.duplicate()


func _nur(treffer: Dictionary, name: String, n: int) -> bool:
	return int(treffer.get(name, 0)) == n and treffer.size() == 1


# --- Jäger ---------------------------------------------------------------------------

func _test_jaeger_rolle() -> void:
	print("Jäger: Rolle:")
	_check(GruppenRollen.JAEGER in GruppenRollen.ALLE and GruppenRollen.ALLE.size() == 7,
		"der Jäger gehört zu den sieben Rollen")
	Loc.set_language("de")
	var de := GruppenRollen.name_von(GruppenRollen.JAEGER)
	Loc.set_language("en")
	var en := GruppenRollen.name_von(GruppenRollen.JAEGER)
	Loc.set_language("de")
	_check(de == "Jäger" and en == "Hunter", "Name zweisprachig: %s / %s" % [de, en])
	var gesehen := 0
	for zustand in 800:
		var gruppe: Array[Combatant] = [_gegner(&"wolf"), _gegner(&"wolf"), _gegner(&"wolf")]
		GruppenRollen.vergeben(gruppe, 8, zustand)
		for g in gruppe:
			if g.rolle == GruppenRollen.JAEGER:
				gesehen += 1
				if not g.display_name.begins_with("Jäger: ") or g.loot_mult <= 1.0:
					gesehen -= 1000
	_check(gesehen > 40, "bei der Rollenvergabe kommt der Jäger vor, mit Namen und Beute-Bonus (%d von 800)" % gesehen)


func _test_jaeger_ziel() -> void:
	print("Jäger: Zielwahl:")
	var party := _party()
	var jaeger := _jaeger()
	var b := _kampf(party, [jaeger] as Array[Combatant])
	# Grundangriff: immer der Schwächste (B, 60 %).
	var t := _lauf(b, jaeger, 120, party)
	_check(_nur(t, "B", 120), "Grundangriff: jeder Treffer auf den Helden mit dem kleinsten HP-Anteil (%s)" % [t])
	# Einzel-Skill (60 % der Züge) und Grundangriff gemischt.
	jaeger.skills = [_skill([])]
	var skill_zuege := [0]
	b.log_line.connect(func(text: String) -> void:
		if text.contains("Probe"):
			skill_zuege[0] += 1)
	t = _lauf(b, jaeger, 200, party)
	_check(_nur(t, "B", 200) and skill_zuege[0] > 80 and skill_zuege[0] < 160,
		"Einzel-Skill (%d Züge) und Grundangriff: alles auf den Schwächsten (%s)" % [skill_zuege[0], t])
	# Beschwörungen sind keine Helden.
	var geist := _held("Geist")
	geist.is_summon = true
	geist.max_hp = 1000
	geist.hp = 50
	var mit_geist: Array[Combatant] = [party[0], party[1], party[2], party[3], geist]
	var b2 := _kampf(mit_geist, [jaeger] as Array[Combatant])
	_treffer.clear()
	for i in 60:
		_hp_setzen(party)
		geist.hp = 50
		b2.ai_take_turn(jaeger)
	_check(int(_treffer.get("B", 0)) == 60 and not _treffer.has("Geist"),
		"Beschwörungen zählen nicht als Helden (%s)" % [_treffer])
	# Gleichstand: zufällig unter den Gleichen.
	var gleich := _party()
	var bg := _kampf(gleich, [jaeger] as Array[Combatant])
	_treffer.clear()
	for i in 200:
		for held in gleich:
			held.hp = held.max_hp
		bg.ai_take_turn(jaeger)
	_check(_treffer.size() == 4 and _treffer.values().all(func(n: int) -> bool: return n >= 20),
		"bei Gleichstand zufällig (%s)" % [_treffer])
	# Gleichstand nur unter den Schwächsten: B und C gleich schwach, A und D voller.
	for held in gleich:
		held.hp = held.max_hp
	_treffer.clear()
	for i in 200:
		gleich[1].hp = roundi(gleich[1].max_hp * 0.5)
		gleich[2].hp = roundi(gleich[2].max_hp * 0.5)
		gleich[0].hp = gleich[0].max_hp
		gleich[3].hp = roundi(gleich[3].max_hp * 0.8)
		bg.ai_take_turn(jaeger)
	_check(_treffer.size() == 2 and int(_treffer.get("B", 0)) >= 40 and int(_treffer.get("C", 0)) >= 40,
		"Gleichstand zwischen den Schwächsten: zufällig nur unter ihnen (%s)" % [_treffer])
	# Ein Gegner ohne die Rolle wählt weiter zufällig.
	var normal := _stark()
	var party2 := _party()
	var b3 := _kampf(party2, [normal] as Array[Combatant])
	t = _lauf(b3, normal, 200, party2)
	_check(t.size() == 4 and t.values().all(func(n: int) -> bool: return n >= 20),
		"ohne Rolle bleibt die Zielwahl zufällig (%s)" % [t])
	# Der Schwächste ist der kleinste ANTEIL, nicht die kleinste Zahl.
	var klein := _held("Klein")
	klein.max_hp = 100
	klein.hp = 90
	var gross := _held("Gross")
	gross.max_hp = 100000
	gross.hp = 50000
	var anteil: Array[Combatant] = [klein, gross]
	var b4 := _kampf(anteil, [jaeger] as Array[Combatant])
	_treffer.clear()
	for i in 40:
		gross.hp = 50000
		klein.hp = 90
		b4.ai_take_turn(jaeger)
	_check(int(_treffer.get("Gross", 0)) == 40 and not _treffer.has("Klein"),
		"gezählt wird der HP-Anteil, nicht die HP-Zahl (%s)" % [_treffer])
	# Gefallene werden nicht gewählt.
	party[1].hp = 0
	var b5 := _kampf(party, [jaeger] as Array[Combatant])
	_treffer.clear()
	for i in 40:
		party[1].hp = 0
		party[2].hp = roundi(party[2].max_hp * 0.9)
		b5.ai_take_turn(jaeger)
	_check(int(_treffer.get("C", 0)) == 40 and not _treffer.has("B"), "ein Gefallener wird nicht gewählt (%s)" % [_treffer])


## Gegenwege: Provozieren, Deckung, Schutzwall, den Schwächsten heilen, den Jäger
## zuerst ausschalten, seine Rolle mit einem konzentrierten Treffer aufheben.
func _test_jaeger_gegenwege() -> void:
	print("Jäger: Gegenwege:")
	var party := _party()
	var jaeger := _jaeger()
	jaeger.skills = [_skill([])]
	var b := _kampf(party, [jaeger] as Array[Combatant])

	# Provozieren: der bestehende Status geht vor.
	party[2].add_status(Enums.Status.PROVOKATION, 3, 0)
	var t := _lauf(b, jaeger, 150, party)
	_check(_nur(t, "C", 150), "Provozieren: alle Einzelangriffe auf den Provokateur statt auf den Schwächsten (%s)" % [t])
	party[2].statuses.clear()

	# Deckung: der Beschützer fängt für den Schwächsten ab.
	party[1].add_status(Enums.Status.DECKUNG, 99, 0)
	party[1].get_status(Enums.Status.DECKUNG)["beschuetzer"] = party[3]
	t = _lauf(b, jaeger, 150, party)
	_check(_nur(t, "D", 150), "Deckung: der Beschützer trifft es statt des Schwächsten (%s)" % [t])
	party[1].statuses.clear()

	# Schutzwall: der Beschützer fängt alles ab.
	party[3].add_status(Enums.Status.PROTECT, 1, 0)
	t = _lauf(b, jaeger, 150, party)
	_check(_nur(t, "D", 150), "Schutzwall: alle Einzelangriffe beim Beschützer (%s)" % [t])
	party[3].statuses.clear()

	# Den Schwächsten heilen: das Ziel wechselt zum nächsten.
	var geheilt := _party()
	var bh := _kampf(geheilt, [jaeger] as Array[Combatant])
	_treffer.clear()
	bh.ai_take_turn(jaeger)
	_check(int(_treffer.get("B", 0)) == 1, "vor der Heilung trifft es B")
	geheilt[1].heal(geheilt[1].max_hp)
	_treffer.clear()
	for i in 80:
		geheilt[0].hp = geheilt[0].max_hp
		geheilt[2].hp = roundi(geheilt[2].max_hp * 0.9)
		geheilt[3].hp = geheilt[3].max_hp
		geheilt[1].hp = geheilt[1].max_hp
		bh.ai_take_turn(jaeger)
	_check(_nur(_treffer, "C", 80), "nach der Heilung des Schwächsten jagt er den nächsten (%s)" % [_treffer])

	# Den Jäger zuerst ausschalten: ohne ihn wählen die anderen wieder zufällig.
	var rudel := _stark()
	var party3 := _party()
	var b3 := _kampf(party3, [jaeger, rudel] as Array[Combatant])
	jaeger.hp = 0
	_check(jaeger.rolle == GruppenRollen.JAEGER and not jaeger.is_alive(), "der Jäger ist ausgeschaltet")
	t = _lauf(b3, rudel, 200, party3)
	_check(t.size() == 4 and t.values().all(func(n: int) -> bool: return n >= 20),
		"die übrigen Gegner wählen zufällig (%s)" % [t])
	jaeger.hp = jaeger.max_hp

	# Konzentrierter Treffer: die Rolle ist weg, die Zielwahl wieder zufällig.
	var held := _held("Brecher")
	var jaeger2 := _jaeger()
	jaeger2.skills = []
	var bf := _kampf([held] as Array[Combatant], [jaeger2] as Array[Combatant])
	bf.concentrate(held)
	bf.basic_attack(held, jaeger2)
	_check(jaeger2.rolle == &"" and not jaeger2.display_name.begins_with("Jäger"),
		"der konzentrierte Treffer hebt die Rolle auf (%s)" % jaeger2.display_name)
	var party4 := _party()
	var b4 := _kampf(party4, [jaeger2] as Array[Combatant])
	t = _lauf(b4, jaeger2, 200, party4)
	_check(t.size() == 4 and t.values().all(func(n: int) -> bool: return n >= 20),
		"ohne Rolle wieder zufällige Ziele (%s)" % [t])


func _test_jaeger_flaechen() -> void:
	print("Jäger: Flächen und Zufallsziele:")
	var party := _party()
	var jaeger := _jaeger()
	var b := _kampf(party, [jaeger] as Array[Combatant])
	var einzel := _skill([])
	var flaeche := _skill([&"form_aoe"])
	var zufall := _skill([&"mod_ziel_zufall"])
	_check(b._jaeger_waehlt(jaeger, einzel), "Einzelskill: wählt der Jäger")
	_check(not b._jaeger_waehlt(jaeger, flaeche), "Flächenskill: kein Ziel, unberührt")
	_check(not b._jaeger_waehlt(jaeger, zufall), "Zufallsziel: unberührt")
	var normal := _stark()
	_check(not b._jaeger_waehlt(normal, einzel), "ohne Rolle: nichts ändert sich")
	# Zug für Zug: die Fläche trifft alle Helden, nur der Grundangriff den Schwächsten.
	jaeger.skills = [flaeche]
	var t := _lauf(b, jaeger, 200, party)
	_check(t.size() == 4 and int(t.get("A", 0)) >= 60 and int(t.get("A", 0)) < int(t.get("B", 0)),
		"Fläche trifft alle (je rund 60 %% der Züge), der Grundangriff nur den Schwächsten (%s)" % [t])


# --- Konzentrieren hebt nur EINE Sache auf -------------------------------------------

## Geist: Eigenheit Körperlos (zuverlässig ohne passende Waffe aufzuheben) plus Rolle Trommler.
func _geist_mit_rolle() -> Combatant:
	var geist := _gegner(&"geist")
	geist.max_hp = 1000000
	geist.hp = geist.max_hp
	geist.rolle = GruppenRollen.TROMMLER
	geist.display_name = GruppenRollen.name_von(GruppenRollen.TROMMLER) + ": " + geist.display_name
	return geist


func _test_fokus_eine_sache() -> void:
	print("Konzentrieren: nur eine Sache:")
	var geist := _geist_mit_rolle()
	var held := _held()
	var b := _kampf([held] as Array[Combatant], [geist] as Array[Combatant])
	b.concentrate(held)
	b.basic_attack(held, geist)
	_check(geist.rolle == &"" and geist.eigenheit == &"koerperlos" and not geist.has_status(Enums.Status.AUS_DEM_TRITT),
		"erster konzentrierter Treffer: die Rolle ist weg, die Eigenheit bleibt, nicht aus dem Tritt")
	b.concentrate(held)
	b.basic_attack(held, geist)
	_check(geist.eigenheit == &"" and geist.eigenheit_aufgehoben == &"koerperlos"
		and geist.has_status(Enums.Status.AUS_DEM_TRITT),
		"zweiter konzentrierter Treffer: nun die Eigenheit, der Gegner ist aus dem Tritt")

	# Ohne Rolle hebt der Treffer die Eigenheit auf, wie bisher.
	var ohne := _geist_mit_rolle()
	ohne.rolle = &""
	b = _kampf([held] as Array[Combatant], [ohne] as Array[Combatant])
	b.concentrate(held)
	b.basic_attack(held, ohne)
	_check(ohne.eigenheit == &"" and ohne.has_status(Enums.Status.AUS_DEM_TRITT), "ohne Rolle: die Eigenheit wird aufgehoben")

	# Ein Angriff mit zwei Hieben (Dolch) hebt trotzdem nur eine Sache auf.
	var dolch := _held("Dolch")
	dolch.equip(ItemLibrary.make_item(&"dolch"))
	var zwei := _geist_mit_rolle()
	b = _kampf([dolch] as Array[Combatant], [zwei] as Array[Combatant])
	b.concentrate(dolch)
	b.basic_attack(dolch, zwei)
	_check(zwei.rolle == &"" and zwei.eigenheit == &"koerperlos",
		"zwei Hiebe einer konzentrierten Aktion: nur die Rolle fällt")

	# Eine Fläche wählt kein Ziel: der konzentrierte Flächentreffer hebt nichts auf, hat aber
	# trotzdem die volle Konzentrations-Wucht und verbraucht sie.
	var magier := _held("Magier")
	var ziele: Array[Combatant] = []
	for i in 2:
		var wolf := _stark()
		wolf.eigenheit = &"rudel"
		wolf.rolle = GruppenRollen.TROMMLER
		ziele.append(wolf)
	b = _kampf([magier] as Array[Combatant], ziele)
	var normal_vor := ziele[0].hp
	b.use_skill(magier, _zauber([&"form_aoe"]), ziele[0])
	var normal_schaden := normal_vor - ziele[0].hp
	for w in ziele:
		w.hp = w.max_hp
	b.concentrate(magier)
	b.use_skill(magier, _zauber([&"form_aoe"]), ziele[0])
	var fokus_schaden := ziele[0].max_hp - ziele[0].hp
	_check(ziele.all(func(w: Combatant) -> bool: return w.rolle == GruppenRollen.TROMMLER and w.eigenheit == &"rudel")
		and not ziele[0].has_status(Enums.Status.AUS_DEM_TRITT) and not magier.has_status(Enums.Status.FOCUS)
		and normal_schaden > 0 and fokus_schaden > normal_schaden,
		"konzentrierte Fläche: hebt nichts auf, wirkt aber (%d statt %d Schaden)" % [fokus_schaden, normal_schaden])
	for w in ziele:
		w.hp = w.max_hp
	b.concentrate(magier)
	b.use_skill(magier, _zauber([]), ziele[0])
	_check(ziele[0].rolle == &"" and ziele[0].eigenheit == &"rudel" and ziele[1].rolle == GruppenRollen.TROMMLER,
		"konzentrierter Einzelzauber: nur das Ziel, nur die Rolle")

	# Der Gegenweg über die Treffer-Art bleibt unabhängig davon: ein stumpfer Treffer hebt den
	# Gesteinskörper auf, die Konzentration zusätzlich die Rolle.
	var golem := _stark(&"golem")
	golem.eigenheit = &"gesteinskoerper"
	golem.rolle = GruppenRollen.SCHIRM
	b = _kampf([held] as Array[Combatant], [golem] as Array[Combatant])
	b.concentrate(held)
	b.basic_attack(held, golem)
	_check(golem.rolle == &"" and golem.eigenheit == &"" and golem.eigenheit_aufgehoben == &"gesteinskoerper",
		"passende Treffer-Art (stumpf): Gegenweg wirkt wie sonst, die Rolle fällt zusätzlich")

	# Ohne Konzentration: nichts fällt.
	var ruhig := _geist_mit_rolle()
	b = _kampf([held] as Array[Combatant], [ruhig] as Array[Combatant])
	b.basic_attack(held, ruhig)
	_check(ruhig.rolle == GruppenRollen.TROMMLER and ruhig.eigenheit == &"koerperlos", "ohne Konzentration bleibt alles")

	# Bosse: nichts.
	var boss := _gegner(&"wolf")
	boss.is_boss = true
	boss.eigenheit = &"koerperlos"
	boss.rolle = GruppenRollen.TROMMLER
	b = _kampf([held] as Array[Combatant], [boss] as Array[Combatant])
	b.concentrate(held)
	b.basic_attack(held, boss)
	_check(boss.eigenheit == &"koerperlos" and boss.rolle == GruppenRollen.TROMMLER, "bei Bossen hebt die Konzentration nichts auf")


## Gruppe starker Gegner mit Rolle Trommler, ohne Eigenheit (nur die Rolle kann fallen).
func _rudel(n: int) -> Array[Combatant]:
	var gruppe: Array[Combatant] = []
	for i in n:
		var g := _stark()
		g.rolle = GruppenRollen.TROMMLER
		g.display_name = "Wolf %d" % (i + 1)
		gruppe.append(g)
	return gruppe


func _ohne_rolle(gruppe: Array[Combatant]) -> int:
	return gruppe.filter(func(g: Combatant) -> bool: return g.rolle == &"").size()


func _verletzt(gruppe: Array[Combatant]) -> int:
	return gruppe.filter(func(g: Combatant) -> bool: return g.hp < g.max_hp).size()


## Konzentrieren wirkt nur beim Hauptziel der Aktion (dem ersten getroffenen Gegner): nicht bei
## Sprung, Durchschuss oder weiteren Zufallszielen. Die Wucht gilt für jeden Treffer.
func _test_fokus_hauptziel() -> void:
	print("Konzentrieren: nur das Hauptziel:")
	# Zufallsziel mit vier Hieben: höchstens ein Gegner verliert die Rolle, obwohl mehrere getroffen werden.
	var breit := 0
	var immer_einer := true
	var verbraucht := true
	for lauf in 10:
		var held := _held()
		var gruppe := _rudel(4)
		var b := _kampf([held] as Array[Combatant], gruppe)
		b.rng.seed = 200 + lauf
		b.concentrate(held)
		b.use_skill(held, _skill([&"mod_ziel_zufall", &"mod_treffer", &"mod_treffer", &"mod_treffer"]), gruppe[0])
		immer_einer = immer_einer and _ohne_rolle(gruppe) == 1
		verbraucht = verbraucht and not held.has_status(Enums.Status.FOCUS)
		breit = maxi(breit, _verletzt(gruppe))
	_check(immer_einer and breit >= 2,
		"Zufallsziel mit mehreren Hieben: genau ein Gegner verliert die Rolle (bis zu %d Gegner getroffen)" % breit)
	_check(verbraucht, "die Konzentration ist nach der Aktion verbraucht")

	# Wechselziel: der erste Hieb geht aufs gewählte Ziel, die Rolle fällt nur dort.
	var held := _held()
	var gruppe := _rudel(4)
	var b := _kampf([held] as Array[Combatant], gruppe)
	b.concentrate(held)
	b.use_skill(held, _skill([&"mod_ziel_wechsel", &"mod_treffer", &"mod_treffer", &"mod_treffer"]), gruppe[2])
	_check(_ohne_rolle(gruppe) == 1 and gruppe[2].rolle == &"" and _verletzt(gruppe) >= 2,
		"Wechselziel: nur das gewählte Ziel verliert die Rolle, obwohl mehrere getroffen werden (%d)" % _verletzt(gruppe))

	# Blitz-Sprung: das Hauptziel verliert die Rolle, der Gegner, auf den der Blitz überspringt, nicht.
	held = _held()
	gruppe = _rudel(3)
	b = _kampf([held] as Array[Combatant], gruppe)
	b.concentrate(held)
	b.use_skill(held, _zauber([&"elem_lightning"]), gruppe[0])
	_check(gruppe[0].rolle == &"" and gruppe[1].rolle == GruppenRollen.TROMMLER
		and gruppe[2].rolle == GruppenRollen.TROMMLER and _verletzt(gruppe) == 2,
		"Blitz-Sprung: Rolle fällt nur beim Hauptziel, der Sprung trifft einen zweiten (%d verletzt)" % _verletzt(gruppe))

	# Armbrust-Durchschuss: der zweite getroffene Gegner behält seine Rolle ...
	var schuetze := _held("Schütze")
	schuetze.equip(ItemLibrary.make_item(&"armbrust"))
	gruppe = _rudel(3)
	b = _kampf([schuetze] as Array[Combatant], gruppe)
	b.concentrate(schuetze)
	b.basic_attack(schuetze, gruppe[0])
	_check(gruppe[0].rolle == &"" and gruppe[1].rolle == GruppenRollen.TROMMLER and gruppe[1].hp < gruppe[1].max_hp,
		"Armbrust-Durchschuss: Rolle fällt nur beim Hauptziel, der Durchschuss trifft trotzdem")
	# ... aber der Gegenweg über die Treffer-Art wirkt dort unabhängig davon (Stich gegen den Totenruf).
	gruppe = _rudel(3)
	gruppe[1].eigenheit = &"totenruf"
	b = _kampf([schuetze] as Array[Combatant], gruppe)
	b.concentrate(schuetze)
	b.basic_attack(schuetze, gruppe[0])
	_check(gruppe[0].rolle == &"" and gruppe[1].rolle == GruppenRollen.TROMMLER
		and gruppe[1].eigenheit == &"" and gruppe[1].eigenheit_aufgehoben == &"totenruf",
		"Durchschuss: die Treffer-Art hebt die Eigenheit des zweiten Ziels trotzdem auf, seine Rolle bleibt")

	# Eigenheit statt Rolle: auch hier nur beim Hauptziel.
	held = _held()
	gruppe = _rudel(3)
	for g in gruppe:
		g.rolle = &""
		g.eigenheit = &"koerperlos"
	b = _kampf([held] as Array[Combatant], gruppe)
	b.concentrate(held)
	b.use_skill(held, _zauber([&"elem_lightning"]), gruppe[0])
	_check(gruppe[0].eigenheit == &"" and gruppe[1].eigenheit == &"koerperlos" and gruppe[2].eigenheit == &"koerperlos",
		"Blitz-Sprung ohne Rollen: die Eigenheit fällt nur beim Hauptziel")

	# Ist das Hauptziel ein Boss, bleibt auch der Sprung unberührt (der Boss nimmt den Treffer, der zweite nichts).
	held = _held()
	gruppe = _rudel(2)
	gruppe[0].is_boss = true
	b = _kampf([held] as Array[Combatant], gruppe)
	b.concentrate(held)
	b.use_skill(held, _zauber([&"elem_lightning"]), gruppe[0])
	_check(gruppe[0].rolle == GruppenRollen.TROMMLER and gruppe[1].rolle == GruppenRollen.TROMMLER,
		"Boss als Hauptziel: der Sprung hebt beim Begleiter auch nichts auf")

	# Die Wucht bleibt: der konzentrierte Sprung richtet mehr an als der ruhige.
	var schaden: Array[int] = []
	for konzentriert in [false, true]:
		held = _held()
		gruppe = _rudel(2)
		b = _kampf([held] as Array[Combatant], gruppe)
		if konzentriert:
			b.concentrate(held)
		b.rng.seed = 9
		b.use_skill(held, _zauber([&"elem_lightning"]), gruppe[0])
		schaden.append((gruppe[0].max_hp - gruppe[0].hp) + (gruppe[1].max_hp - gruppe[1].hp))
	_check(schaden[1] > schaden[0], "die Konzentration wirkt auf den ganzen Treffer weiter (%d gegen %d)" % [schaden[1], schaden[0]])


# --- Texte ---------------------------------------------------------------------------

func _test_texte() -> void:
	print("Texte:")
	for sprache in ["de", "en"]:
		Loc.set_language(sprache)
		var rollen := ""
		var fokus := ""
		for e in LexiconLibrary.entries(&"gegner"):
			if str(e["title"]) in ["Gruppen-Rollen", "Group roles"]:
				rollen = str(e["body"])
		for e in LexiconLibrary.entries(&"kampf"):
			if str(e["title"]) in ["Konzentrieren (Fokus)", "Focus (psyche up)"]:
				fokus = str(e["body"])
		var name := GruppenRollen.name_von(GruppenRollen.JAEGER)
		_check(rollen.contains(name) and not rollen.contains("{") and not rollen.contains("}"),
			"%s: Lexikon nennt den %s, keine offenen Platzhalter" % [sprache, name])
		_check(not fokus.is_empty() and not fokus.contains("{") and not fokus.contains("}"),
			"%s: Eintrag Konzentrieren ohne offene Platzhalter" % sprache)
		var regel := Battle.fokus_regel()
		_check(not regel.contains("trait and group role") and not regel.contains("Eigenheit und Gruppen-Rolle"),
			"%s: die Regelzeile verspricht nicht mehr beides: %s" % [sprache, regel])
	Loc.set_language("de")
