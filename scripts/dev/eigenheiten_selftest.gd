extends SceneTree
## Headless-Selbsttest für die Gegner-Eigenheiten (Eigenheiten.gd):
##   godot\Godot_v4.7-stable_win64_console.exe --headless --path . -s scripts/dev/eigenheiten_selftest.gd

var failures := 0


func _init() -> void:
	var waechter := FehlerWaechter.anmelden()
	_test_zuordnung()
	_test_schaden_regeln()
	_test_tod_regeln()
	_test_merkmale()
	_test_rollen()
	_test_rufer()
	_test_gerufene()
	_test_parierer()
	_test_schirm()
	_test_trommler()
	_test_tritt()
	_test_fokus_bricht()
	_test_blitzsieg()
	_test_neue_typen()
	_test_zugbeginn_regeln()
	_test_dieb()
	_test_gestein_sofort()
	_test_entdeckung()
	_test_gegenwege()
	_test_hoehle()
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — alle Eigenheiten-Tests bestanden")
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


func _stats(wert: int) -> StatBlock:
	var stats := StatBlock.new()
	for stat in StatBlock.STAT_NAMES:
		stats.set(stat, wert)
	return stats


func _gegner(archetyp: StringName, stufe := 5) -> Combatant:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return EnemyFactory.build(EnemyLibrary.get_archetype(archetyp), stufe, rng, [], -1, Enums.Element.NONE, false)


func _held(name := "Held") -> Combatant:
	var held := Combatant.create(name, _stats(20), true)
	held.max_hp = 100000
	held.hp = held.max_hp
	return held


func _kampf(helden: Array[Combatant], gegner: Array[Combatant]) -> Battle:
	var battle := Battle.new()
	battle.crit_enabled = false
	battle.rng.seed = 3
	battle.start(helden, gegner)
	return battle


func _test_zuordnung() -> void:
	print("Zuordnung:")
	var ohne: Array[String] = []
	for archetyp in EnemyLibrary.all_archetypes():
		if not archetyp.boss_only and Eigenheiten.fuer(archetyp.id) == &"":
			ohne.append(String(archetyp.id))
	_check(ohne.is_empty(), "jeder normale Grundtyp hat eine Eigenheit %s" % [ohne])
	var ohne_text: Array[String] = []
	for id in Eigenheiten.ZUORDNUNG.values():
		if Eigenheiten.name_von(id).is_empty() or Eigenheiten.text_von(id).is_empty():
			ohne_text.append(String(id))
	_check(ohne_text.is_empty(), "jede Eigenheit hat Name und Text %s" % [ohne_text])
	_check(_gegner(&"wolf").eigenheit == &"rudel", "gebauter Wolf trägt „Rudel“")


func _test_schaden_regeln() -> void:
	print("Schaden:")
	# Körperlos: Waffe halb, Zauber voll.
	var held := _held()
	var geist := _gegner(&"geist")
	var normal := _gegner(&"geist")
	normal.eigenheit = &""
	var b := _kampf([held] as Array[Combatant], [geist, normal] as Array[Combatant])
	var mit := b._deal_damage(held, geist, 200.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	var ohne := b._deal_damage(held, normal, 200.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	_check(mit > 0 and absi(mit * 2 - ohne) <= 2, "Körperlos: Waffentreffer halb (%d vs %d)" % [mit, ohne])
	var zauber_mit := b._deal_damage(held, geist, 200.0, Enums.DamageAxis.MAGICAL)
	var zauber_ohne := b._deal_damage(held, normal, 200.0, Enums.DamageAxis.MAGICAL)
	_check(zauber_mit == zauber_ohne, "Körperlos: Zauber voll (%d = %d)" % [zauber_mit, zauber_ohne])

	# Rudel: +15 % je weiterem Wolf.
	var w1 := _gegner(&"wolf")
	var w2 := _gegner(&"wolf")
	var w3 := _gegner(&"wolf")
	var ziel := _held("Ziel")
	b = _kampf([ziel] as Array[Combatant], [w1, w2, w3] as Array[Combatant])
	var rudel := b._deal_damage(w1, ziel, 100.0, Enums.DamageAxis.ELEMENTAL)
	w2.hp = 0
	w3.hp = 0
	var allein := b._deal_damage(w1, ziel, 100.0, Enums.DamageAxis.ELEMENTAL)
	_check(rudel > allein and absf(float(rudel) / allein - 1.3) < 0.05,
		"Rudel: zwei weitere Wölfe = +30 %% (%d vs %d)" % [rudel, allein])

	# Feuerseele: Feuer heilt.
	var daemon := _gegner(&"kleindaemon")
	daemon.hp = daemon.max_hp / 2
	var vorher := daemon.hp
	b = _kampf([_held()] as Array[Combatant], [daemon] as Array[Combatant])
	b._apply_elemental_hit(b.players[0], daemon, 50.0, BlockLibrary.element_block(Enums.Element.FIRE))
	_check(daemon.hp > vorher and not daemon.has_status(Enums.Status.BURN), "Feuerseele: Feuer heilt, kein Brand")

	# Neun Leben: einmal mit 1 HP.
	var katze := _gegner(&"verfluchtkatz")
	b = _kampf([_held()] as Array[Combatant], [katze, _gegner(&"wolf")] as Array[Combatant])
	b._deal_damage(b.players[0], katze, 999999.0, Enums.DamageAxis.MAGICAL)
	_check(katze.hp == 1, "Neun Leben: tödlicher Treffer lässt 1 HP")
	b._deal_damage(b.players[0], katze, 999999.0, Enums.DamageAxis.MAGICAL)
	_check(not katze.is_alive(), "Neun Leben: nur einmal")

	# Stachelpanzer: Nahkampf bekommt Rückschaden.
	var igel := _gegner(&"verfluchtigel")
	var kaempfer := _held("Kämpfer")
	b = _kampf([kaempfer] as Array[Combatant], [igel] as Array[Combatant])
	var hp_vorher := kaempfer.hp
	b._deal_damage(kaempfer, igel, 100.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	_check(kaempfer.hp < hp_vorher, "Stachelpanzer: Nahkämpfer nimmt Rückschaden")

	# Netz: Treffer verlangsamt.
	var spinne := _gegner(&"spinne")
	var opfer := _held("Opfer")
	b = _kampf([opfer] as Array[Combatant], [spinne] as Array[Combatant])
	b._deal_damage(spinne, opfer, 50.0, Enums.DamageAxis.MAGICAL)
	_check(opfer.has_status(Enums.Status.SLOW), "Netz: Treffer verlangsamt")

	# Teilung: Flächentreffer spaltet einmal ab.
	var schleim := _gegner(&"schleim")
	schleim.max_hp = 100000
	schleim.hp = schleim.max_hp
	b = _kampf([_held()] as Array[Combatant], [schleim] as Array[Combatant])
	b._kontext = {"flaeche": true}
	b._deal_damage(b.players[0], schleim, 50.0, Enums.DamageAxis.MAGICAL)
	b._deal_damage(b.players[0], schleim, 50.0, Enums.DamageAxis.MAGICAL)
	_check(b.enemies.size() == 2, "Teilung: ein Flächentreffer spaltet genau einmal ab (%d Gegner)" % b.enemies.size())


func _test_tod_regeln() -> void:
	print("Tod:")
	# Wiederkehr: steht auf — außer Heilig/Stumpf.
	var skelett := _gegner(&"skelett")
	var b := _kampf([_held()] as Array[Combatant], [skelett, _gegner(&"wolf")] as Array[Combatant])
	b._deal_damage(b.players[0], skelett, 999999.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	b._check_battle_end()
	_check(skelett.is_alive() and skelett.hp == roundi(skelett.max_hp * Eigenheiten.WIEDERKEHR_HP),
		"Wiederkehr: Skelett steht nach Schnitt-Treffer wieder auf")
	b._deal_damage(b.players[0], skelett, 999999.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	b._check_battle_end()
	_check(not skelett.is_alive(), "Wiederkehr: nur einmal")
	var skelett2 := _gegner(&"skelett")
	b = _kampf([_held()] as Array[Combatant], [skelett2, _gegner(&"wolf")] as Array[Combatant])
	b._deal_damage(b.players[0], skelett2, 999999.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.BLUNT])
	b._check_battle_end()
	_check(not skelett2.is_alive(), "Wiederkehr: stumpfer Treffer verhindert das Aufstehen")

	# Zerfall + Leichenschmaus + Sporenwolke + Opfer.
	var stapel := _gegner(&"schleimstapel")
	var fresser := _gegner(&"leichenfresser")
	fresser.hp = fresser.max_hp / 2
	var hexe := _gegner(&"pilzhexe")
	var held := _held()
	b = _kampf([held] as Array[Combatant], [stapel, fresser, hexe] as Array[Combatant])
	var fresser_hp := fresser.hp
	stapel.hp = 0
	b._check_battle_end()
	_check(b.enemies.size() == 4, "Zerfall: Schleimstapel hinterlässt einen Schleim")
	_check(fresser.hp > fresser_hp, "Leichenschmaus: Fresser heilt bei einem Tod")
	hexe.hp = 0
	b._check_battle_end()
	_check(held.has_status(Enums.Status.POISON_DOT), "Sporenwolke: Pilzhexe vergiftet die Helden beim Tod")
	var kultist := _gegner(&"kultist")
	var wolf := _gegner(&"wolf")
	b = _kampf([_held()] as Array[Combatant], [kultist, wolf] as Array[Combatant])
	kultist.hp = 0
	b._check_battle_end()
	_check(wolf.has_status(Enums.Status.ATK_UP), "Opferbereit: fallender Kultist stärkt einen anderen Gegner")

	# Totenruf: Nekromant erweckt einmal.
	var nekro := _gegner(&"nekromant")
	var diener := _gegner(&"wolf")
	b = _kampf([_held()] as Array[Combatant], [nekro, diener] as Array[Combatant])
	diener.hp = 0
	b._check_battle_end()
	_check(b._eigenheit_zug(nekro) and diener.is_alive(), "Totenruf: Nekromant erweckt einen Gefallenen")
	diener.hp = 0
	b._check_battle_end()
	_check(not b._eigenheit_zug(nekro), "Totenruf: nur einmal")


## Gegner mit einem Elite-Merkmal (EnemyLibrary), gebaut wie im Spiel.
func _gegner_mit(archetyp: StringName, merkmal: StringName, stufe := 8) -> Combatant:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var liste: Array[EnemyModifier] = []
	liste.append(EnemyLibrary.get_modifier(merkmal))
	var gegner := EnemyFactory.build(EnemyLibrary.get_archetype(archetyp), stufe, rng, liste, -1,
		Enums.Element.NONE, false)
	gegner.eigenheit = &""  # nur das Merkmal prüfen
	gegner.max_hp = 100000
	gegner.hp = gegner.max_hp
	return gegner


func _test_merkmale() -> void:
	print("Elite-Merkmale:")
	for id in [Merkmale.ZAEH, Merkmale.BLUTRUENSTIG, Merkmale.RACHSUECHTIG, Merkmale.REFLEKTIEREND]:
		var modifier := EnemyLibrary.get_modifier(id)
		_check(modifier != null and not modifier.display_name.is_empty(), "Merkmal %s ist im Katalog" % id)
		_check(modifier != null and modifier.aura_status < 0, "Merkmal %s ist keine Anführer-Aura (Bosse tragen es)" % id)
	var traeger := _gegner_mit(&"wolf", Merkmale.ZAEH)
	_check(Merkmale.hat(traeger, Merkmale.ZAEH) and not Merkmale.hat(_gegner(&"wolf"), Merkmale.ZAEH),
		"gebauter Gegner trägt sein Merkmal, ein normaler nicht")

	# Zäh: einmal mit 1 HP.
	var zaeh := _gegner_mit(&"wolf", Merkmale.ZAEH)
	zaeh.max_hp = 500
	zaeh.hp = 500
	var b := _kampf([_held()] as Array[Combatant], [zaeh, _gegner(&"wolf")] as Array[Combatant])
	b._deal_damage(b.players[0], zaeh, 999999.0, Enums.DamageAxis.MAGICAL)
	_check(zaeh.hp == 1, "Zäh: tödlicher Treffer lässt 1 HP")
	b._deal_damage(b.players[0], zaeh, 999999.0, Enums.DamageAxis.MAGICAL)
	_check(not zaeh.is_alive(), "Zäh: nur einmal")
	var ohne_zaeh := _gegner(&"wolf")
	b = _kampf([_held()] as Array[Combatant], [ohne_zaeh, _gegner(&"wolf")] as Array[Combatant])
	b._deal_damage(b.players[0], ohne_zaeh, 999999.0, Enums.DamageAxis.MAGICAL)
	_check(not ohne_zaeh.is_alive(), "Zäh: ohne Merkmal fällt derselbe Treffer")

	# Reflektierend: nur Zauberschaden kommt zurück.
	var spiegel := _gegner_mit(&"wolf", Merkmale.REFLEKTIEREND)
	var magier := _held("Magier")
	b = _kampf([magier] as Array[Combatant], [spiegel] as Array[Combatant])
	var vorher := magier.hp
	var dealt := b._deal_damage(magier, spiegel, 200.0, Enums.DamageAxis.MAGICAL)
	var zurueck := vorher - magier.hp
	_check(dealt > 0 and absi(zurueck - roundi(dealt * Merkmale.REFLEXION_ANTEIL)) <= 1,
		"Reflektierend: %d%% des Zauberschadens kommen zurück (%d von %d)"
		% [roundi(Merkmale.REFLEXION_ANTEIL * 100), zurueck, dealt])
	vorher = magier.hp
	b._deal_damage(magier, spiegel, 200.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	_check(magier.hp == vorher, "Reflektierend: Waffentreffer kommen nicht zurück")

	# Blutrünstig: jeder Treffer ein Blutungs-Stapel, summiert sich.
	var blut := _gegner_mit(&"wolf", Merkmale.BLUTRUENSTIG)
	var opfer := _held("Opfer")
	b = _kampf([opfer] as Array[Combatant], [blut] as Array[Combatant])
	b._deal_damage(blut, opfer, 50.0, Enums.DamageAxis.MAGICAL)
	var erster := int(opfer.get_status(Enums.Status.BLEED).get("potency", 0))
	b._deal_damage(blut, opfer, 50.0, Enums.DamageAxis.MAGICAL)
	var zweiter := int(opfer.get_status(Enums.Status.BLEED).get("potency", 0))
	_check(erster == roundi(opfer.max_hp * Merkmale.BLUT_PROZENT) and zweiter == erster * 2,
		"Blutrünstig: jeder Treffer legt einen Blutungs-Stapel (%d, dann %d)" % [erster, zweiter])
	var normal := _gegner(&"wolf")
	normal.eigenheit = &""
	var opfer2 := _held("Opfer2")
	b = _kampf([opfer2] as Array[Combatant], [normal] as Array[Combatant])
	b._deal_damage(normal, opfer2, 50.0, Enums.DamageAxis.MAGICAL)
	_check(not opfer2.has_status(Enums.Status.BLEED), "Blutrünstig: ohne Merkmal keine Blutung")

	# Rachsüchtig: der Fall stärkt die lebenden Verbündeten.
	var rache := _gegner_mit(&"wolf", Merkmale.RACHSUECHTIG)
	var freund := _gegner(&"bandit")
	freund.eigenheit = &""
	var freund2 := _gegner(&"bandit")
	freund2.eigenheit = &""
	b = _kampf([_held()] as Array[Combatant], [rache, freund, freund2] as Array[Combatant])
	rache.hp = 0
	b._check_battle_end()
	_check(freund.has_status(Enums.Status.ATK_UP) and freund2.has_status(Enums.Status.ATK_UP),
		"Rachsüchtig: beim Fall werden alle lebenden Verbündeten gestärkt")
	var allein := _gegner_mit(&"wolf", Merkmale.RACHSUECHTIG)
	b = _kampf([_held()] as Array[Combatant], [allein] as Array[Combatant])
	allein.hp = 0
	b._check_battle_end()
	_check(not allein.has_status(Enums.Status.ATK_UP), "Rachsüchtig: ohne Verbündete passiert nichts")


func _test_neue_typen() -> void:
	print("Neue Grundtypen (je Biom einer):")
	var erwartet := {&"keiler": [Enums.Biome.FOREST, &"reizbar"], &"tunnelwurm": [Enums.Biome.CAVE, &"eingegraben"],
		&"waechterruestung": [Enums.Biome.RUINS, &"plattenpanzer"], &"seelensauger": [Enums.Biome.CRYPT, &"lebensraub"],
		&"aschenwolf": [Enums.Biome.INFERNAL, &"glutfell"]}
	for id in erwartet:
		var arch := EnemyLibrary.get_archetype(id)
		_check(arch != null and erwartet[id][0] in arch.biomes and not arch.boss_only
			and Eigenheiten.fuer(id) == erwartet[id][1] and not Eigenheiten.konter_text(erwartet[id][1]).is_empty(),
			"%s: Biom, Eigenheit „%s“ und Gegenweg" % [id, erwartet[id][1]])
		var gebaut := _gegner(id, 12)
		_check(gebaut.eigenheit == erwartet[id][1] and gebaut.max_hp > 0 and not gebaut.skills.is_empty(),
			"%s baut sich mit Eigenheit und Skill" % id)

	# Reizbar: Nahkampf stärkt, Fernkampf und Zauber nicht.
	var keiler := _gegner(&"keiler")
	keiler.max_hp = 100000
	keiler.hp = keiler.max_hp
	var kaempfer := _held("Kämpfer")
	var b := _kampf([kaempfer] as Array[Combatant], [keiler] as Array[Combatant])
	b._deal_damage(kaempfer, keiler, 50.0, Enums.DamageAxis.MAGICAL)
	_check(not keiler.has_status(Enums.Status.ATK_UP), "Reizbar: Zauber reizen nicht")
	b._deal_damage(kaempfer, keiler, 50.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	var eins := int(keiler.get_status(Enums.Status.ATK_UP).get("potency", 0))
	b._deal_damage(kaempfer, keiler, 50.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	var zwei := int(keiler.get_status(Enums.Status.ATK_UP).get("potency", 0))
	_check(eins == Eigenheiten.REIZ_STAERKE and zwei > eins, "Reizbar: jeder Nahkampf-Treffer stärkt (%d, dann %d)" % [eins, zwei])
	var schuetze := _held("Schütze")
	schuetze.equip(ItemLibrary.make_item(&"bogen"))
	var keiler2 := _gegner(&"keiler")
	keiler2.max_hp = 100000
	keiler2.hp = keiler2.max_hp
	b = _kampf([schuetze] as Array[Combatant], [keiler2] as Array[Combatant])
	b._deal_damage(schuetze, keiler2, 50.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.PIERCE])
	_check(not keiler2.has_status(Enums.Status.ATK_UP), "Reizbar: Fernkampf reizt nicht")

	# Eingegraben: Fernkampf-Waffentreffer halbiert, Nahkampf und Zauber voll.
	var wurm := _gegner(&"tunnelwurm")
	var normal := _gegner(&"tunnelwurm")
	normal.eigenheit = &""
	wurm.max_hp = 100000
	wurm.hp = wurm.max_hp
	normal.max_hp = 100000
	normal.hp = normal.max_hp
	b = _kampf([schuetze] as Array[Combatant], [wurm, normal] as Array[Combatant])
	var fern_mit := b._deal_damage(schuetze, wurm, 200.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.PIERCE])
	var fern_ohne := b._deal_damage(schuetze, normal, 200.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.PIERCE])
	_check(fern_mit > 0 and absi(fern_mit * 2 - fern_ohne) <= 2, "Eingegraben: Fernkampf halbiert (%d vs %d)" % [fern_mit, fern_ohne])
	var nah_mit := b._deal_damage(kaempfer, wurm, 200.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	var nah_ohne := b._deal_damage(kaempfer, normal, 200.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	_check(nah_mit == nah_ohne, "Eingegraben: Nahkampf voll (%d = %d)" % [nah_mit, nah_ohne])

	# Plattenpanzer: kleine Treffer 1 Schaden, große voll.
	var ruestung := _gegner(&"waechterruestung")
	ruestung.max_hp = 10000
	ruestung.hp = ruestung.max_hp
	b = _kampf([_held()] as Array[Combatant], [ruestung] as Array[Combatant])
	var klein := b._deal_damage(b.players[0], ruestung, 5.0, Enums.DamageAxis.MAGICAL)
	var gross := b._deal_damage(b.players[0], ruestung, 5000.0, Enums.DamageAxis.MAGICAL)
	_check(klein == 1 and gross > 100, "Plattenpanzer: kleiner Treffer %d Schaden, großer %d" % [klein, gross])
	var stumpf_held := _held("Hammer")
	b._deal_damage(stumpf_held, ruestung, 5.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.BLUNT])
	var nach_stumpf := b._deal_damage(stumpf_held, ruestung, 5.0, Enums.DamageAxis.MAGICAL)
	_check(ruestung.eigenheit == &"" and nach_stumpf > 1, "Plattenpanzer: ein stumpfer Treffer hebt ihn auf (%d)" % nach_stumpf)

	# Die Grenze zählt ohne die Zäh-HP (sonst prallte doppelt so viel ab), außer
	# im Bosskampf und bei fester HP-Zahl (beide haben keine Zäh-HP).
	var zaeh_panzer := _gegner(&"waechterruestung", 20)
	zaeh_panzer.max_hp = 100000000
	zaeh_panzer.hp = zaeh_panzer.max_hp
	zaeh_panzer.eigenheit = &""
	b = _kampf([_held()] as Array[Combatant], [zaeh_panzer] as Array[Combatant])
	var ohne_panzer := b._deal_damage(b.players[0], zaeh_panzer, 2000.0, Enums.DamageAxis.MAGICAL)
	var zaeh := EnemyFactory.zaeh_hp(20)
	# Grenze so legen, dass der Treffer zwischen geteilter und voller Grenze liegt.
	zaeh_panzer.max_hp = roundi(ohne_panzer * sqrt(zaeh) / Eigenheiten.PLATTE_SCHWELLE)
	zaeh_panzer.hp = zaeh_panzer.max_hp
	zaeh_panzer.eigenheit = &"plattenpanzer"
	var voll_grenze := zaeh_panzer.max_hp * Eigenheiten.PLATTE_SCHWELLE
	_check(zaeh > 1.0 and is_equal_approx(b._platten_schwelle(zaeh_panzer), voll_grenze / zaeh)
		and b._deal_damage(b.players[0], zaeh_panzer, 2000.0, Enums.DamageAxis.MAGICAL) == ohne_panzer,
		"Plattenpanzer: die Grenze rechnet ohne die Zäh-HP (%d Schaden kommen durch)" % ohne_panzer)
	zaeh_panzer.set_meta(&"feste_hp", true)
	_check(is_equal_approx(b._platten_schwelle(zaeh_panzer), voll_grenze), "Plattenpanzer: feste HP, volle Grenze")
	zaeh_panzer.remove_meta(&"feste_hp")
	var boss := _gegner(&"golem", 20)
	boss.is_boss = true
	b = _kampf([_held()] as Array[Combatant], [zaeh_panzer, boss] as Array[Combatant])
	zaeh_panzer.hp = zaeh_panzer.max_hp
	_check(is_equal_approx(b._platten_schwelle(zaeh_panzer), voll_grenze)
		and b._deal_damage(b.players[0], zaeh_panzer, 2000.0, Enums.DamageAxis.MAGICAL) == 1,
		"Plattenpanzer: im Bosskampf volle Grenze")

	# Lebensraub: heilt 30 % des angerichteten Schadens.
	var sauger := _gegner(&"seelensauger")
	sauger.max_hp = 100000
	sauger.hp = 1
	var opfer := _held("Opfer")
	b = _kampf([opfer] as Array[Combatant], [sauger] as Array[Combatant])
	b._deal_damage(sauger, opfer, 400.0, Enums.DamageAxis.MAGICAL)
	var angerichtet := opfer.max_hp - opfer.hp  # tatsächlich verlorene HP des Helden
	_check(angerichtet > 0 and sauger.hp == 1 + maxi(1, roundi(angerichtet * Eigenheiten.LEBENSRAUB_ANTEIL)),
		"Lebensraub: heilt %d %% des Schadens (%d von %d)" % [roundi(Eigenheiten.LEBENSRAUB_ANTEIL * 100), sauger.hp - 1, angerichtet])

	# Glutfell: Nahkämpfer brennen, Fernkämpfer und Zauberer nicht.
	var wolf := _gegner(&"aschenwolf")
	wolf.max_hp = 100000
	wolf.hp = wolf.max_hp
	var nahkaempfer := _held("Nahkämpfer")
	var fernkaempfer := _held("Fernkämpfer")
	fernkaempfer.equip(ItemLibrary.make_item(&"bogen"))
	b = _kampf([nahkaempfer, fernkaempfer] as Array[Combatant], [wolf] as Array[Combatant])
	b._deal_damage(fernkaempfer, wolf, 50.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.PIERCE])
	b._deal_damage(nahkaempfer, wolf, 50.0, Enums.DamageAxis.MAGICAL)
	_check(not fernkaempfer.has_status(Enums.Status.BURN) and not nahkaempfer.has_status(Enums.Status.BURN),
		"Glutfell: Fernkampf und Zauber setzen nicht in Brand")
	b._deal_damage(nahkaempfer, wolf, 50.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	_check(int(nahkaempfer.get_status(Enums.Status.BURN).get("potency", 0)) == roundi(nahkaempfer.max_hp * Eigenheiten.GLUT_PROZENT),
		"Glutfell: Nahkampf-Treffer setzt den Angreifer in Brand")


func _wolfsrudel(anzahl: int) -> Array[Combatant]:
	var gruppe: Array[Combatant] = []
	for i in anzahl:
		var wolf := _gegner(&"wolf")
		wolf.eigenheit = &""
		gruppe.append(wolf)
	return gruppe


func _test_rollen() -> void:
	print("Gruppen-Rollen:")
	var mit := 0
	var kaputt := 0
	var je_rolle := {}
	for zustand in 600:
		var gruppe := _wolfsrudel(3)
		GruppenRollen.vergeben(gruppe, 8, zustand)
		var traeger := 0
		for gegner in gruppe:
			if gegner.rolle != &"":
				traeger += 1
				if gegner.rolle not in GruppenRollen.ALLE or not gegner.display_name.begins_with(
						GruppenRollen.name_von(gegner.rolle) + ": ") or gegner.loot_mult <= 1.0:
					kaputt += 1
				je_rolle[gegner.rolle] = int(je_rolle.get(gegner.rolle, 0)) + 1
		mit += 1 if traeger > 0 else 0
		if traeger > 1:
			kaputt += 1
	_check(kaputt == 0, "höchstens eine Rolle je Gruppe, mit Namen, Beute-Bonus und gültiger Rolle (%d Fehler)" % kaputt)
	_check(absf(mit / 600.0 - GruppenRollen.CHANCE) < 0.08,
		"etwa %d%% der Dreiergruppen haben eine Rolle (%d von 600)" % [roundi(GruppenRollen.CHANCE * 100), mit])
	var selten := GruppenRollen.ALLE.filter(func(r: StringName) -> bool: return int(je_rolle.get(r, 0)) < 30)
	_check(GruppenRollen.ALLE.size() == 7 and selten.is_empty(), "alle sieben Rollen kommen vor %s" % [je_rolle])
	var zu_klein := 0
	var kleinste := 0
	var zu_niedrig := 0
	for zustand in 300:
		var klein := _wolfsrudel(GruppenRollen.MIN_GRUPPE - 1)
		GruppenRollen.vergeben(klein, 8, zustand)
		var passend := _wolfsrudel(GruppenRollen.MIN_GRUPPE)
		GruppenRollen.vergeben(passend, 8, zustand)
		var niedrig := _wolfsrudel(3)
		GruppenRollen.vergeben(niedrig, GruppenRollen.AB_STUFE - 1, zustand)
		for gegner in klein:
			zu_klein += 1 if gegner.rolle != &"" else 0
		for gegner in passend:
			kleinste += 1 if gegner.rolle != &"" else 0
		for gegner in niedrig:
			zu_niedrig += 1 if gegner.rolle != &"" else 0
	_check(zu_klein == 0 and kleinste > 0, "Rollen erst ab %d Gegnern (%d in 300 kleinsten Gruppen, %d darunter)"
		% [GruppenRollen.MIN_GRUPPE, kleinste, zu_klein])
	_check(zu_niedrig == 0, "unter Kartenstufe %d keine Rollen" % GruppenRollen.AB_STUFE)
	# Lern-Treppe: zuerst nur Leibwache und Parierer, die übrigen eine Stufe später.
	for stufe in [GruppenRollen.AB_STUFE, GruppenRollen.ALLE_AB_STUFE]:
		var dabei := {}
		for zustand in 300:
			var rudel := _wolfsrudel(3)
			GruppenRollen.vergeben(rudel, stufe, zustand)
			for gegner in rudel:
				if gegner.rolle != &"":
					dabei[gegner.rolle] = true
		var soll := GruppenRollen.EINSTIEG if stufe < GruppenRollen.ALLE_AB_STUFE else GruppenRollen.ALLE
		_check(dabei.size() == soll.size() and soll.all(func(r: StringName) -> bool: return dabei.has(r)),
			"Kartenstufe %d: %d Rollen %s" % [stufe, soll.size(), dabei.keys()])

	# Riesenwuchs („höchstens 2 Gegner pro Gruppe“): kein Rufer, andere Rollen schon.
	var riesen := 0
	var riesen_rufer := 0
	for i in 400:
		var karte := DungeonCard.new()
		karte.seed = 5000 + i
		karte.tier = 8
		karte.biome = Enums.Biome.FOREST
		karte.sonderregel = Sonderregeln.RIESENWUCHS
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		for gegner in EnemyFactory.make_encounter(karte, rng):
			if gegner.rolle != &"":
				riesen += 1
				riesen_rufer += 1 if gegner.rolle == GruppenRollen.RUFER else 0
	_check(riesen > 20 and riesen_rufer == 0, "Riesenwuchs: Rollen ja, aber kein Rufer (%d Rollen, %d Rufer)"
		% [riesen, riesen_rufer])
	var erst := _wolfsrudel(4)
	var zweit := _wolfsrudel(4)
	GruppenRollen.vergeben(erst, 8, 12345)
	GruppenRollen.vergeben(zweit, 8, 12345)
	var gleich := true
	for i in erst.size():
		gleich = gleich and erst[i].rolle == zweit[i].rolle
	_check(gleich, "dieselbe Gruppe bekommt dieselbe Rolle (deterministisch)")

	# Leibwache: fängt Einzeltreffer auf jeden anderen Verbündeten ab, Fläche nicht.
	var wache := _gegner(&"wolf")
	wache.rolle = GruppenRollen.LEIBWACHE
	var opfer := _gegner(&"wolf")
	for gegner: Combatant in [wache, opfer]:
		gegner.eigenheit = &""
		gegner.max_hp = 1000000
		gegner.hp = gegner.max_hp
	var held := _magier()
	var b := _kampf([held] as Array[Combatant], [wache, opfer] as Array[Combatant])
	var abgefangen := 0
	for i in 400:
		abgefangen += 1 if b._rolle_umlenken(held, opfer) == wache else 0
	_check(absf(abgefangen / 400.0 - GruppenRollen.LEIBWACHE_CHANCE / 100.0) < 0.08,
		"Leibwache fängt rund %d %% der Einzeltreffer ab, auch auf Unverletzte (%d von 400)"
		% [GruppenRollen.LEIBWACHE_CHANCE, abgefangen])
	var sich := true
	for i in 40:
		sich = sich and b._rolle_umlenken(held, wache) == wache
	_check(sich, "Treffer auf die Leibwache selbst bleiben bei ihr")
	var zeilen: Array[String] = []
	b.log_line.connect(func(t: String) -> void: zeilen.append(t))
	wache.display_name = "Leibwache: Wolf"
	var bei_wache := 0
	var sauber := true
	for i in 60:
		var vor_wache := wache.hp
		var vor_opfer := opfer.hp
		if i % 2 == 0:
			b.basic_attack(held, opfer)
		else:
			b.use_skill(held, _zauber_skill([]), opfer)
		held.mp = held.max_mp
		bei_wache += 1 if wache.hp < vor_wache else 0
		sauber = sauber and ((wache.hp < vor_wache) != (opfer.hp < vor_opfer))
	var falsch := zeilen.filter(func(t: String) -> bool:
		return t.begins_with("» ") and (t.contains("Schaden an " + opfer.display_name + ".")
			or t.contains("damage to " + opfer.display_name + ".")))
	var voll_ziel := b._deal_damage(held, opfer, 1000.0, Enums.DamageAxis.MAGICAL)
	var voll_wache := 0
	var halb := 0
	for i in 60:
		held.mp = held.max_mp
		var vor := wache.hp
		b.use_skill(held, _zauber_skill([]), wache)
		voll_wache = vor - wache.hp
		vor = wache.hp
		held.mp = held.max_mp
		b.use_skill(held, _zauber_skill([]), opfer)
		if wache.hp < vor:
			halb = vor - wache.hp
			break
	_check(voll_ziel > 0 and absf(float(halb) / voll_wache - GruppenRollen.LEIBWACHE_FAKTOR) < 0.03,
		"ein abgefangener Treffer richtet nur %d %% an (%d gegen %d)"
		% [roundi(GruppenRollen.LEIBWACHE_FAKTOR * 100), halb, voll_wache])
	_check(sauber and bei_wache > 15 and bei_wache < 55,
		"Angriff und Einzeltreffer-Zauber treffen ganz die Leibwache oder ganz das Ziel (%d von 60)" % bei_wache)
	_check(falsch.size() == 60 - bei_wache, "die Schadenszeile nennt, wen es wirklich trifft (%d)" % falsch.size())
	zeilen.clear()
	var flaeche := 0
	for i in 20:
		var vor_opfer := opfer.hp
		var vor_wache := wache.hp
		b.use_skill(held, _zauber_skill([&"form_aoe"]), opfer)
		held.mp = held.max_mp
		flaeche += 1 if opfer.hp < vor_opfer and wache.hp < vor_wache else 0
	_check(flaeche == 20 and not zeilen.any(func(t: String) -> bool: return t.contains("fängt den Treffer")),
		"Flächen werden nicht umgelenkt")

	# Feldscher: heilt den am schwersten Verletzten unter der Schwelle.
	var medic := _gegner(&"wolf")
	medic.eigenheit = &""
	medic.rolle = GruppenRollen.FELDSCHER
	var leicht := _gegner(&"wolf")
	leicht.eigenheit = &""
	var schwer := _gegner(&"wolf")
	schwer.eigenheit = &""
	b = _kampf([_held()] as Array[Combatant], [medic, leicht, schwer] as Array[Combatant])
	leicht.hp = roundi(leicht.max_hp * 0.6)
	schwer.hp = roundi(schwer.max_hp * 0.2)
	var leicht_vor := leicht.hp
	var schwer_vor := schwer.hp
	b._rolle_zugbeginn(medic)
	_check(schwer.hp == schwer_vor + roundi(schwer.max_hp * GruppenRollen.FELDSCHER_HEIL) and leicht.hp == leicht_vor,
		"Feldscher heilt den am schwersten Verletzten (+%d%% seiner Max-HP)" % roundi(GruppenRollen.FELDSCHER_HEIL * 100))
	schwer.hp = schwer.max_hp
	leicht.hp = roundi(leicht.max_hp * (GruppenRollen.FELDSCHER_SCHWELLE - 0.05))
	leicht_vor = leicht.hp
	b._rolle_zugbeginn(medic)
	_check(leicht.hp > leicht_vor, "Feldscher heilt knapp unter der Schwelle")
	leicht.hp = roundi(leicht.max_hp * (GruppenRollen.FELDSCHER_SCHWELLE + 0.05))
	leicht_vor = leicht.hp
	b._rolle_zugbeginn(medic)
	_check(leicht.hp == leicht_vor, "Feldscher heilt nicht über der Schwelle (%d %%)" % roundi(GruppenRollen.FELDSCHER_SCHWELLE * 100))
	var normal_zug := _gegner(&"wolf")
	normal_zug.eigenheit = &""
	schwer.hp = roundi(schwer.max_hp * 0.2)
	schwer_vor = schwer.hp
	b._rolle_zugbeginn(normal_zug)
	_check(schwer.hp == schwer_vor, "ohne Rolle heilt niemand")

	# Echte Begegnungen: Rollen kommen vor, aber nie bei Bossen oder unter Stufe 4.
	var karte := DungeonCard.new()
	karte.seed = 4242
	karte.tier = 12
	karte.biome = Enums.Biome.FOREST
	var mit_rolle := 0
	var begleiter_mit := 0
	for id in 200:
		var rng := RandomNumberGenerator.new()
		rng.seed = EnemyFactory.encounter_seed(karte, 3, id)
		for gegner in EnemyFactory.make_encounter(karte, rng, false, 3):
			mit_rolle += 1 if gegner.rolle != &"" else 0
		var boss_rng := RandomNumberGenerator.new()
		boss_rng.seed = EnemyFactory.encounter_seed(karte, 2, -1)
		for gegner in EnemyFactory.make_encounter(karte, boss_rng, true, 2):
			begleiter_mit += 1 if gegner.rolle != &"" else 0
	_check(mit_rolle > 0, "in echten Begegnungen kommen Rollen vor (%d in 200 Gruppen)" % mit_rolle)
	_check(begleiter_mit == 0, "Bosse tragen keine Rolle")


## Rufer: holt ab Runde RUFER_AB_RUNDE zu Zugbeginn alle RUFER_ABSTAND Runden
## einen seiner Art, solange weniger als RUFER_MAX_GEGNER stehen.
func _test_rufer() -> void:
	print("Rufer:")
	var rufer := _gegner(&"wolf", 20)
	rufer.eigenheit = &""
	rufer.rolle = GruppenRollen.RUFER
	var b := _kampf([_held()] as Array[Combatant], [rufer] as Array[Combatant])
	var gemeldet: Array[Combatant] = []
	b.combatant_added.connect(func(c: Combatant) -> void: gemeldet.append(c))
	b.round_number = GruppenRollen.RUFER_AB_RUNDE - 1
	b._process_turn_start(rufer)
	_check(b.enemies.size() == 1, "vor Runde %d ruft er nicht" % GruppenRollen.RUFER_AB_RUNDE)
	b.round_number = GruppenRollen.RUFER_AB_RUNDE
	b._process_turn_start(rufer)
	_check(b.enemies.size() == 2 and gemeldet.size() == 1, "ab Runde %d holt er zu Zugbeginn Verstärkung (gemeldet)"
		% GruppenRollen.RUFER_AB_RUNDE)
	if b.enemies.size() == 2:
		var neu := b.enemies[1]
		var frisch := _gegner(&"wolf", 20)
		_check(neu.is_alive() and neu.archetype_id == rufer.archetype_id and neu.level == rufer.level
			and neu.rolle == &"", "Verstärkung: gleiche Art und Stufe, ohne Rolle")
		_check(not neu.eigenheit_verbraucht, "Verstärkung: ihre Eigenheit hat einen Gegenweg wie sonst")
		_check(is_equal_approx(neu.loot_mult, frisch.loot_mult * 0.5) and is_equal_approx(neu.xp_mult, frisch.xp_mult * 0.5),
			"Verstärkung: halbe Beute und XP (×%.2f, ×%.2f)" % [neu.loot_mult, neu.xp_mult])
		_check(neu.max_hp == maxi(1, roundi(maxi(1, roundi(frisch.max_hp * EnemyFactory.NORMAL_HP))
			* EnemyFactory.zaeh_hp(rufer.level))) and neu.hp == neu.max_hp,
			"Verstärkung: so zäh wie die Gruppe (%d)" % neu.max_hp)
		# Zweimal gerundet (Zäh-Schaden, dann Normal-Schaden): 1 Punkt Spiel.
		var schaden := EnemyFactory.NORMAL_SCHADEN * EnemyFactory.zaeh_schaden(rufer.level)
		_check(absi(neu.stats.strength - roundi(frisch.stats.strength * schaden)) <= 1
			and absi(neu.innate_weapon_damage - roundi(frisch.innate_weapon_damage * schaden)) <= 1,
			"Verstärkung trifft wie ihre Gruppe (STR %d von %d)" % [neu.stats.strength, frisch.stats.strength])
	b._process_turn_start(rufer)
	b.round_number = GruppenRollen.RUFER_AB_RUNDE + GruppenRollen.RUFER_ABSTAND - 1
	b._process_turn_start(rufer)
	_check(b.enemies.size() == 2, "vor dem Abstand ruft er nicht noch einmal")
	b.round_number = GruppenRollen.RUFER_AB_RUNDE + GruppenRollen.RUFER_ABSTAND
	b._process_turn_start(rufer)
	_check(b.enemies.size() == 3, "nach %d Runden ruft er wieder" % GruppenRollen.RUFER_ABSTAND)
	for gerufen in b.enemies.slice(1):
		gerufen.hp = 0
	for i in range(2, 6):
		b.round_number = GruppenRollen.RUFER_AB_RUNDE + GruppenRollen.RUFER_ABSTAND * i
		b._process_turn_start(rufer)
	_check(GruppenRollen.RUFER_MAX_RUFE == 2 and b.enemies.size() == 3,
		"höchstens zwei Rufe je Rufer, auch wenn die Gerufenen gefallen sind (%d Gegner)" % b.enemies.size())

	# Wer aussetzt (betäubt, erschöpft), ruft in diesem Zug nicht.
	for status: Enums.Status in [Enums.Status.STUN, Enums.Status.EXHAUSTED]:
		var lahm := _gegner(&"wolf", 20)
		lahm.eigenheit = &""
		lahm.rolle = GruppenRollen.RUFER
		b = _kampf([_held()] as Array[Combatant], [lahm] as Array[Combatant])
		b.round_number = GruppenRollen.RUFER_AB_RUNDE
		lahm.add_status(status, 1, 0)
		var setzt_aus := b._process_turn_start(lahm)
		_check(setzt_aus and b.enemies.size() == 1, "setzt er aus (%s), ruft er nicht"
			% Enums.Status.find_key(status))
		b._process_turn_start(lahm)
		_check(b.enemies.size() == 2, "im nächsten freien Zug ruft er (%s)" % Enums.Status.find_key(status))

	var rudel := _wolfsrudel(GruppenRollen.RUFER_MAX_GEGNER)
	rudel[0].rolle = GruppenRollen.RUFER
	b = _kampf([_held()] as Array[Combatant], rudel)
	b.round_number = GruppenRollen.RUFER_AB_RUNDE
	b._process_turn_start(rudel[0])
	_check(b.enemies.size() == GruppenRollen.RUFER_MAX_GEGNER,
		"bei %d Gegnern ruft er nicht" % GruppenRollen.RUFER_MAX_GEGNER)
	rudel[1].hp = 0
	b._process_turn_start(rudel[0])
	_check(b.enemies.size() == GruppenRollen.RUFER_MAX_GEGNER + 1,
		"Gefallene zählen nicht: ist wieder Platz, ruft er noch")


## Aus Eigenheiten gerufene Gegner treffen außerhalb von Bosskämpfen mit
## zaeh_schaden, im Bosskampf ungedämpft.
func _test_gerufene() -> void:
	print("Gerufene Gegner:")
	var vorlage := _gegner(&"wolf", 20)
	var frisch := _gegner(&"wolf", 20)
	var faktor := EnemyFactory.zaeh_schaden(vorlage.level)
	var b := _kampf([_held()] as Array[Combatant], [vorlage] as Array[Combatant])
	var neu := b._eigenheit_spawn(vorlage, &"wolf")
	_check(neu != null and neu.stats.strength == roundi(frisch.stats.strength * faktor)
		and neu.innate_weapon_damage == maxi(1, roundi(frisch.innate_weapon_damage * faktor))
		and neu.innate_spell_damage == maxi(1, roundi(frisch.innate_spell_damage * faktor)),
		"normaler Kampf: Schaden ×%.2f" % faktor)
	var boss := _gegner(&"golem", 20)
	boss.is_boss = true
	b = _kampf([_held()] as Array[Combatant], [boss] as Array[Combatant])
	var im_boss := b._eigenheit_spawn(boss, &"wolf")
	_check(im_boss != null and im_boss.stats.strength == frisch.stats.strength
		and im_boss.innate_weapon_damage == frisch.innate_weapon_damage, "im Bosskampf ungedämpft")


## Parierer: dieselbe Angriffsart eines Helden in zwei Aktionen hintereinander
## trifft nur mit PARIER_FAKTOR, ein Wechsel hebt es auf, Gegner-Treffer zählen
## nicht. Alle Treffer einer Aktion (gleicher _zug_serial) sind ein Angriff: der
## erste legt Art und Faktor fest, auch für den Element-Zusatz.
func _test_parierer() -> void:
	print("Parierer:")
	var parierer := _gegner(&"wolf")
	var normal := _gegner(&"wolf")
	for gegner: Combatant in [parierer, normal]:
		gegner.eigenheit = &""
		gegner.max_hp = 1000000
		gegner.hp = gegner.max_hp
	parierer.rolle = GruppenRollen.PARIERER
	var held := _held()
	var zweiter := _held("Zweiter")
	var b := _kampf([held, zweiter] as Array[Combatant], [parierer, normal] as Array[Combatant])
	var zeilen: Array[String] = []
	b.log_line.connect(func(t: String) -> void: zeilen.append(t))
	var voll := _hieb(b, held, normal)
	var voll_zauber := _zauber(b, held, normal)
	_check(voll > 0 and _hieb(b, held, normal) == voll, "ohne Rolle trifft dieselbe Art in Folge voll")
	var soll := roundi(voll * GruppenRollen.PARIER_FAKTOR)
	var soll_zauber := roundi(voll_zauber * GruppenRollen.PARIER_FAKTOR)
	var erster := _hieb(b, held, parierer)
	var erster_nach := _hieb(b, held, parierer)
	var erster_zusatz := _zauber(b, held, parierer)
	_check(erster == voll and erster_nach == voll and erster_zusatz == voll_zauber,
		"Hiebe und Element-Zusatz einer Aktion treffen alle voll (%d, %d, %d)" % [erster, erster_nach, erster_zusatz])
	b._zug_serial += 1
	var folge := _hieb(b, zweiter, parierer)
	var folge_nach := _hieb(b, zweiter, parierer)
	var folge_zusatz := _zauber(b, zweiter, parierer)
	_check(absi(folge - soll) <= 1 and folge_nach == folge and absi(folge_zusatz - soll_zauber) <= 1,
		"Waffe in Folge (auch von einem anderen Helden): die ganze Aktion nur %d %% (%d, %d, %d)"
		% [roundi(GruppenRollen.PARIER_FAKTOR * 100), folge, folge_nach, folge_zusatz])
	b._zug_serial += 1
	var dritter := _hieb(b, held, parierer)
	_check(dritter == folge, "die Art der Aktion ist die ihres ersten Treffers, nicht die des Zusatzes (%d)" % dritter)
	b._zug_serial += 1
	var wechsel := _zauber(b, held, parierer)
	var wechsel_nach := _hieb(b, held, parierer)
	b._zug_serial += 1
	var zurueck := _hieb(b, held, parierer)
	_check(wechsel == voll_zauber and wechsel_nach == voll and zurueck == voll,
		"ein Wechsel der Angriffsart hebt es auf (%d, %d, %d)" % [wechsel, wechsel_nach, zurueck])
	b._zug_serial += 1
	var zauber_eins := _zauber(b, held, parierer)
	b._zug_serial += 1
	var zauber_zwei := _zauber(b, held, parierer)
	_check(zauber_eins == voll_zauber and absi(zauber_zwei - soll_zauber) <= 1,
		"gilt auch für Zauber in Folge (%d, %d)" % [zauber_eins, zauber_zwei])
	b._zug_serial += 1
	var fremd := _hieb(b, normal, parierer)
	b._zug_serial += 1
	var fremd_zwei := _hieb(b, normal, parierer)
	_check(fremd > 0 and fremd_zwei == fremd, "Gegner-Treffer werden nicht pariert (%d, %d)" % [fremd, fremd_zwei])
	b._zug_serial += 1
	var danach := _zauber(b, held, parierer)
	_check(danach == zauber_zwei, "Gegner-Treffer zählen auch nicht als Wechsel (%d)" % danach)
	var pariert := zeilen.filter(func(t: String) -> bool: return t.contains("pariert") or t.contains("parries"))
	_check(pariert.size() == 4, "jede parierte Aktion steht einmal im Log (%d)" % pariert.size())
	var zug := b._zug_serial
	b.next_turn()
	_check(b._zug_serial > zug, "im Kampfablauf zählt jeder Zug als neue Aktion")


func _hieb(battle: Battle, angreifer: Combatant, ziel: Combatant) -> int:
	return battle._deal_damage(angreifer, ziel, 1000.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])


func _zauber(battle: Battle, angreifer: Combatant, ziel: Combatant) -> int:
	return battle._deal_damage(angreifer, ziel, 1000.0, Enums.DamageAxis.MAGICAL)


## Held mit Sockeln und Mana für Test-Zauber.
func _magier() -> Combatant:
	var held := _held("Magier")
	held.level = 100
	held.peak_level = 100
	held.max_mp = 100000
	held.mp = held.max_mp
	return held


func _zauber_skill(extra: Array) -> Skill:
	var skill := Skill.new()
	skill.display_name = "Probe"
	skill.blocks = [BlockLibrary.get_block(&"src_spell")]
	for id: StringName in extra:
		skill.blocks.append(BlockLibrary.get_block(id))
	return skill


func _zwei_woelfe() -> Array[Combatant]:
	var gruppe := _wolfsrudel(2)
	for gegner in gruppe:
		gegner.max_hp = 1000000
		gegner.hp = gegner.max_hp
	return gruppe


## Schirmträger: Flächen-Skills richten gegen seine Gruppe nur die Hälfte an.
func _test_schirm() -> void:
	print("Schirmträger:")
	var gruppe := _zwei_woelfe()
	var held := _magier()
	var b := _kampf([held] as Array[Combatant], gruppe)
	var wirken := func(extra: Array) -> Array:
		for gegner in gruppe:
			gegner.hp = gegner.max_hp
			gegner.statuses.clear()
		held.mp = held.max_mp
		b.use_skill(held, _zauber_skill(extra), gruppe[1])
		return [gruppe[0].max_hp - gruppe[0].hp, gruppe[1].max_hp - gruppe[1].hp,
			int(gruppe[1].get_status(Enums.Status.BURN).get("potency", 0))]
	var ohne: Array = wirken.call([&"elem_fire", &"form_aoe"])
	var ohne_einzel: Array = wirken.call([&"elem_fire"])
	gruppe[0].rolle = GruppenRollen.SCHIRM
	var zeilen: Array[String] = []
	b.log_line.connect(func(t: String) -> void: zeilen.append(t))
	var mit: Array = wirken.call([&"elem_fire", &"form_aoe"])
	_check(ohne[0] > 0 and absi(mit[0] * 2 - ohne[0]) <= 2 and absi(mit[1] * 2 - ohne[1]) <= 2
		and absi(mit[2] * 2 - ohne[2]) <= 2,
		"Fläche: Schaden und Brand halbiert, auch am Träger (%s gegen %s)" % [mit, ohne])
	_check(zeilen.filter(func(t: String) -> bool: return t.contains("Fläche ab")).size() == 1,
		"einmal je Aktion im Log")
	var mit_einzel: Array = wirken.call([&"elem_fire"])
	_check(mit_einzel == ohne_einzel, "Einzeltreffer bleiben voll (%s = %s)" % [mit_einzel, ohne_einzel])
	var gebrochen := _zwei_woelfe()
	gebrochen[0].rolle = GruppenRollen.SCHIRM
	var zielstrebig := _magier()
	var f := _kampf([zielstrebig] as Array[Combatant], gebrochen)
	f.concentrate(zielstrebig)
	f.use_skill(zielstrebig, _zauber_skill([&"form_aoe"]), gebrochen[0])
	_check(gebrochen[0].rolle == GruppenRollen.SCHIRM and absi((gebrochen[0].max_hp - gebrochen[0].hp)
		- (gebrochen[1].max_hp - gebrochen[1].hp)) <= 2,
		"konzentrierte Fläche: gedämpft wie jede Fläche, und sie hebt die Rolle nicht auf")
	f.concentrate(zielstrebig)
	f.basic_attack(zielstrebig, gebrochen[0])
	_check(gebrochen[0].rolle == &"", "ein konzentrierter Einzeltreffer hebt die Rolle auf")
	gruppe[0].hp = 0
	held.mp = held.max_mp
	gruppe[1].hp = gruppe[1].max_hp
	b.use_skill(held, _zauber_skill([&"elem_fire", &"form_aoe"]), gruppe[1])
	_check(gruppe[1].max_hp - gruppe[1].hp == ohne[1], "ohne lebenden Träger wieder voll")


## Trommler: stärkt zu Zugbeginn die Gruppe, höchstens zwei Stufen.
func _test_trommler() -> void:
	print("Trommler:")
	var gruppe := _zwei_woelfe()
	var trommler := gruppe[0]
	var kamerad := gruppe[1]
	trommler.rolle = GruppenRollen.TROMMLER
	var held := _held()
	var b := _kampf([held] as Array[Combatant], gruppe)
	var vorher := b._deal_damage(kamerad, held, 1000.0, Enums.DamageAxis.MAGICAL)
	var staerke := func() -> int: return int(kamerad.get_status(Enums.Status.ATK_UP).get("potency", 0))
	b._process_turn_start(trommler)
	var eins: int = staerke.call()
	var danach := b._deal_damage(kamerad, held, 1000.0, Enums.DamageAxis.MAGICAL)
	_check(eins == GruppenRollen.TROMMLER_STAERKE and trommler.has_status(Enums.Status.ATK_UP)
		and absf(float(danach) / vorher - (1.0 + eins / 100.0)) < 0.02,
		"Trommeln stärkt die ganze Gruppe (+%d %%, %d » %d Schaden)" % [eins, vorher, danach])
	b._process_turn_start(trommler)
	b._process_turn_start(trommler)
	var hoechst := mini(GruppenRollen.TROMMLER_STAERKE * Combatant.STUFEN_MAX,
		int(Combatant.STUFEN_DECKEL[Enums.Status.ATK_UP]))
	_check(staerke.call() == hoechst, "höchstens zwei Stufen (+%d %%)" % staerke.call())
	kamerad.stufen_status_setzen(Enums.Status.DEF_UP, 3, 20)
	trommler.hp = 0
	b._check_battle_end()
	_check(staerke.call() == 0 and kamerad.has_status(Enums.Status.DEF_UP),
		"fällt der Trommler, endet seine Stärkung sofort, andere bleiben")
	var gebrochen := _zwei_woelfe()
	gebrochen[0].rolle = GruppenRollen.TROMMLER
	var fokussiert := _held()
	b = _kampf([fokussiert] as Array[Combatant], gebrochen)
	b._process_turn_start(gebrochen[0])
	b.concentrate(fokussiert)
	b.basic_attack(fokussiert, gebrochen[0])
	_check(gebrochen[0].rolle == &"" and not gebrochen[1].has_status(Enums.Status.ATK_UP),
		"auch mit aufgehobener Rolle endet die Stärkung")
	var lahm := _zwei_woelfe()
	lahm[0].rolle = GruppenRollen.TROMMLER
	b = _kampf([_held()] as Array[Combatant], lahm)
	lahm[0].add_status(Enums.Status.STUN, 1, 0)
	b._process_turn_start(lahm[0])
	_check(not lahm[1].has_status(Enums.Status.ATK_UP), "betäubt trommelt er nicht")

	# Fremde Stärkungen überleben den Trommler: schon vorhandene und solche, die
	# den Eintrag der Trommel danach anfassen.
	for fall: String in ["vorher", "danach", "fest"]:
		var paar := _zwei_woelfe()
		paar[0].rolle = GruppenRollen.TROMMLER
		b = _kampf([_held()] as Array[Combatant], paar)
		if fall == "vorher":
			paar[1].stufen_status_setzen(Enums.Status.ATK_UP, 3, Merkmale.RACHE_STAERKE)
		b._process_turn_start(paar[0])
		if fall == "danach":
			paar[1].stufen_status_setzen(Enums.Status.ATK_UP, 3, Eigenheiten.OPFER_STAERKE)
		elif fall == "fest":
			paar[1].add_status(Enums.Status.ATK_UP, 99, 10)
		b._process_turn_start(paar[0])  # trommelt weiter, der Eintrag bleibt gemischt
		paar[0].hp = 0
		b._check_battle_end()
		_check(paar[1].has_status(Enums.Status.ATK_UP), "fremde Stärkung bleibt beim Tod des Trommlers (%s)" % fall)
	var reiz := _zwei_woelfe()
	reiz[0].rolle = GruppenRollen.TROMMLER
	reiz[1].eigenheit = &"reizbar"
	var schlaeger := _held()
	b = _kampf([schlaeger] as Array[Combatant], reiz)
	b._process_turn_start(reiz[0])
	b._deal_damage(schlaeger, reiz[1], 10.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	reiz[0].hp = 0
	b._check_battle_end()
	_check(reiz[1].has_status(Enums.Status.ATK_UP), "Reizbar: die Stärkung bleibt beim Tod des Trommlers")

	# Verschwindet der Trommler (Entwischen, Diebesflucht), endet die Stärkung.
	for weg: String in ["entwischt", "dieb"]:
		var paar := _zwei_woelfe()
		paar[0].rolle = GruppenRollen.TROMMLER
		b = _kampf([_held()] as Array[Combatant], paar)
		b._process_turn_start(paar[0])
		var vorher_da := paar[1].has_status(Enums.Status.ATK_UP)
		if weg == "entwischt":
			paar[0].flee_chance = 1.0
			b._try_flee(paar[0])
		else:
			paar[0].eigenheit = &"taschendieb"
			b._diebe[paar[0]] = 5
			for i in 60:
				if b._eigenheit_zug(paar[0]):
					break
		_check(vorher_da and not b.enemies.has(paar[0]) and not paar[1].has_status(Enums.Status.ATK_UP),
			"Trommler weg (%s): die Stärkung endet" % weg)
	var haufen: Array[Combatant] = []
	for i in 3:
		haufen.append(_gegner(&"schleim"))
	var wolf := _gegner(&"wolf")
	haufen.append(wolf)
	haufen[0].rolle = GruppenRollen.TROMMLER
	b = _kampf([_held()] as Array[Combatant], haufen)
	b._process_turn_start(haufen[0])
	var trommelt := wolf.has_status(Enums.Status.ATK_UP)
	var erster: Combatant = b.enemies[0]
	for i in 80:
		if b._try_slime_merge(erster):
			break
	_check(trommelt and not b.enemies.has(erster) and not wolf.has_status(Enums.Status.ATK_UP),
		"Trommler im Schleim-Stapel aufgegangen: die Stärkung endet")


## Aus dem Tritt: nach dem Aufheben einer Eigenheit +30 % Schaden bis zum Ende
## der nächsten Runde; nicht für Bosse.
func _test_tritt() -> void:
	print("Aus dem Tritt:")
	var gruppe := _zwei_woelfe()
	var wolf := gruppe[0]
	var normal := gruppe[1]
	wolf.eigenheit = &"rudel"
	var held := _held()
	var b := _kampf([held] as Array[Combatant], gruppe)
	var zeilen: Array[String] = []
	var woerter: Array = []
	b.log_line.connect(func(t: String) -> void: zeilen.append(t))
	b.effekt.connect(func(d: Dictionary) -> void:
		if d["art"] == &"zustand" and int(d.get("status", -1)) == Enums.Status.AUS_DEM_TRITT:
			woerter.append(d["an"]))
	b.next_turn()
	b._apply_elemental_hit(held, wolf, 10.0, BlockLibrary.element_block(Enums.Element.FIRE))
	_check(wolf.has_status(Enums.Status.AUS_DEM_TRITT) and woerter == [wolf]
		and zeilen.any(func(t: String) -> bool: return t.contains(Eigenheiten.name_von(&"rudel")))
		and zeilen.any(func(t: String) -> bool: return t.contains("aus dem Tritt") or t.contains("off balance")),
		"Meldung, Wort über der Figur und Zustand %s" % [zeilen])
	wolf.statuses = wolf.statuses.filter(func(e: Dictionary) -> bool: return e["status"] == Enums.Status.AUS_DEM_TRITT)
	var sofort := b._deal_damage(held, wolf, 1000.0, Enums.DamageAxis.MAGICAL)
	b._zug_serial += 1
	_check(sofort == b._deal_damage(held, normal, 1000.0, Enums.DamageAxis.MAGICAL),
		"die aufhebende Aktion selbst trifft noch ohne Bonus")
	var mit := b._deal_damage(held, wolf, 1000.0, Enums.DamageAxis.MAGICAL)
	var ohne := b._deal_damage(held, normal, 1000.0, Enums.DamageAxis.MAGICAL)
	_check(absf(float(mit) / ohne - (1.0 + Battle.TRITT_PROZENT / 100.0)) < 0.02,
		"+%d %% erlittener Schaden (%d gegen %d)" % [Battle.TRITT_PROZENT, mit, ohne])
	_check(b.preview_mitigated(held, wolf, 1000.0, Enums.DamageAxis.MAGICAL) == mit, "die Vorschau rechnet ihn mit")
	while b.next_turn(true) != null:
		pass
	b.runden_schutz_aufheben()
	_check(b.round_number == 1 and wolf.has_status(Enums.Status.AUS_DEM_TRITT), "hält über das Rundenende")
	b.next_turn()
	while b.next_turn(true) != null:
		pass
	_check(b.round_number == 2 and wolf.has_status(Enums.Status.AUS_DEM_TRITT), "gilt in der ganzen nächsten Runde")
	b.runden_schutz_aufheben()
	_check(not wolf.has_status(Enums.Status.AUS_DEM_TRITT), "endet mit der nächsten Runde")
	wolf.add_status(Enums.Status.AUS_DEM_TRITT, 99, Battle.TRITT_PROZENT)
	wolf.get_status(Enums.Status.AUS_DEM_TRITT)["bis"] = b.round_number
	b.next_turn()
	_check(not wolf.has_status(Enums.Status.AUS_DEM_TRITT), "auch ohne Oberfläche: der Rundenstart räumt ab")

	var boss := _gegner(&"wolf")
	boss.is_boss = true
	boss.eigenheit = &"rudel"
	b = _kampf([_held()] as Array[Combatant], [boss] as Array[Combatant])
	b._apply_elemental_hit(b.players[0], boss, 10.0, BlockLibrary.element_block(Enums.Element.FIRE))
	_check(not boss.has_status(Enums.Status.AUS_DEM_TRITT), "Bosse geraten nicht aus dem Tritt")


## Konzentriert: hebt bei Nicht-Bossen mit jeder Waffe EINE Sache auf (Rolle vor Eigenheit).
func _test_fokus_bricht() -> void:
	print("Konzentriert:")
	var geist := _gegner(&"geist")
	geist.max_hp = 1000000
	geist.hp = geist.max_hp
	geist.rolle = GruppenRollen.TROMMLER
	var art_name := geist.display_name
	geist.display_name = GruppenRollen.name_von(GruppenRollen.TROMMLER) + ": " + art_name
	var held := _held()
	var b := _kampf([held] as Array[Combatant], [geist] as Array[Combatant])
	var schnitt := [Enums.PhysicalSubtype.SLASH] as Array[Enums.PhysicalSubtype]
	b._deal_damage(held, geist, 100.0, Enums.DamageAxis.PHYSICAL, schnitt)
	_check(geist.eigenheit == &"koerperlos" and geist.rolle == GruppenRollen.TROMMLER,
		"ohne Konzentration bleibt beides")
	b.concentrate(held)
	var zeilen: Array[String] = []
	b.log_line.connect(func(t: String) -> void: zeilen.append(t))
	b.basic_attack(held, geist)
	_check(geist.rolle == &"" and geist.display_name == art_name
		and zeilen.any(func(t: String) -> bool: return t.contains(GruppenRollen.name_von(GruppenRollen.TROMMLER))),
		"konzentriert: Rolle aufgehoben, der Name verliert den Vorsatz (%s)" % geist.display_name)
	_check(geist.eigenheit == &"koerperlos" and not geist.has_status(Enums.Status.AUS_DEM_TRITT)
		and not held.has_status(Enums.Status.FOCUS),
		"konzentriert: nur EINE Sache, die Eigenheit bleibt")
	b.concentrate(held)
	b.basic_attack(held, geist)
	_check(geist.eigenheit == &"" and geist.eigenheit_aufgehoben == &"koerperlos"
		and geist.has_status(Enums.Status.AUS_DEM_TRITT) and not held.has_status(Enums.Status.FOCUS),
		"zweiter konzentrierter Treffer: Eigenheit aufgehoben ohne passende Waffe")

	var daemon := _gegner(&"kleindaemon")
	daemon.hp = daemon.max_hp / 2
	held = _held()
	b = _kampf([held] as Array[Combatant], [daemon] as Array[Combatant])
	var vorher := daemon.hp
	b.concentrate(held)
	b._apply_elemental_hit(held, daemon, 5.0, BlockLibrary.element_block(Enums.Element.FIRE))
	_check(daemon.hp < vorher, "konzentriertes Feuer schadet trotz Feuerseele")

	var boss := _gegner(&"wolf")
	boss.is_boss = true
	boss.eigenheit = &"koerperlos"
	held = _held()
	b = _kampf([held] as Array[Combatant], [boss] as Array[Combatant])
	b.concentrate(held)
	b._deal_damage(held, boss, 5.0, Enums.DamageAxis.PHYSICAL, schnitt)
	_check(boss.eigenheit == &"koerperlos", "bei Bossen hebt die Konzentration nichts auf")


## Blitzsieg: kein Boss, gewonnen bis einschließlich Runde 2: +30 % Gold.
func _test_blitzsieg() -> void:
	print("Blitzsieg:")
	var sieg := func(runde: int, boss: bool) -> Battle:
		var gegner := _wolfsrudel(2)
		gegner[0].ist_bossgegner = boss
		var battle := _kampf([_held()] as Array[Combatant], gegner)
		battle.round_number = runde
		for g in gegner:
			g.hp = 0
		battle._check_battle_end()
		return battle
	_check(Battle.BLITZSIEG_RUNDE == 2 and is_equal_approx(Battle.BLITZSIEG_GOLD, 0.3), "Runde 2, +30 %")
	_check(sieg.call(1, false).blitzsieg_gold(100) == 30 and sieg.call(2, false).blitzsieg_gold(100) == 30,
		"Sieg bis Runde 2: +30 Gold auf 100")
	_check(sieg.call(3, false).blitzsieg_gold(100) == 0, "ab Runde 3 nichts")
	_check(sieg.call(1, true).blitzsieg_gold(100) == 0, "Bosskampf: nichts")
	var offen := _kampf([_held()] as Array[Combatant], _wolfsrudel(2))
	offen.round_number = 1
	_check(not offen.blitzsieg(), "laufender Kampf: kein Blitzsieg")
	offen.is_over = true  # Flucht: die Gegner stehen noch
	_check(offen.blitzsieg_gold(100) == 0, "Flucht: nichts")


func _test_zugbeginn_regeln() -> void:
	print("Zugbeginn:")
	var troll := _gegner(&"troll")
	troll.hp = troll.max_hp / 2
	var b := _kampf([_held()] as Array[Combatant], [troll] as Array[Combatant])
	var vorher := troll.hp
	b._process_turn_start(troll)
	_check(troll.hp > vorher, "Regeneration: Troll heilt zu Zugbeginn")
	troll.add_status(Enums.Status.BURN, -1, 1)
	vorher = troll.hp
	b._process_turn_start(troll)
	_check(troll.hp <= vorher, "Regeneration: Brand stoppt sie")

	var golem := _gegner(&"golem")
	b = _kampf([_held()] as Array[Combatant], [golem] as Array[Combatant])
	b._apply_elemental_hit(b.players[0], golem, 50.0, BlockLibrary.element_block(Enums.Element.POISON))
	golem.add_status(Enums.Status.BLEED, -1, 5)
	vorher = golem.hp
	b._process_turn_start(golem)
	_check(not golem.has_status(Enums.Status.POISON_DOT) and not golem.has_status(Enums.Status.BLEED)
		and golem.hp == vorher, "Gesteinskörper: kein Gift, keine Blutung")

	var dachs := _gegner(&"verfluchtdachs")
	b = _kampf([_held()] as Array[Combatant], [dachs] as Array[Combatant])
	dachs.add_status(Enums.Status.WEAKEN, 9, 20)
	b._process_turn_start(dachs)
	var nach_erstem := dachs.has_status(Enums.Status.WEAKEN)
	b._process_turn_start(dachs)
	_check(nach_erstem and not dachs.has_status(Enums.Status.WEAKEN), "Dickfellig: jeden 2. Zug Schwächungen weg")


func _test_dieb() -> void:
	print("Taschendieb:")
	var bandit := _gegner(&"bandit")
	var held := _held()
	var b := _kampf([held] as Array[Combatant], [bandit, _gegner(&"wolf")] as Array[Combatant])
	b._deal_damage(bandit, held, 20.0, Enums.DamageAxis.MAGICAL)
	_check(b.gestohlenes_gold(1000) == 30, "erster Treffer stiehlt 3 %% (%d von 1000)" % b.gestohlenes_gold(1000))
	_check(b.gestohlenes_gold(1000000) == Eigenheiten.DIEB_MAX_JE_STUFE * bandit.level, "höchstens 25 × Stufe")
	bandit.hp = 0
	b._check_battle_end()
	_check(b.gestohlenes_gold(1000) == 0, "besiegter Dieb gibt das Gold zurück")


func _test_entdeckung() -> void:
	print("Entdeckung:")
	var state: Node = load("res://autoload/game_state.gd").new()
	_check(state.entdecke_eigenheit("wolf") and not state.entdecke_eigenheit("wolf"), "erste Entdeckung neu, zweite nicht")
	var gespeichert: Dictionary = state.to_save_dict()
	var neu: Node = load("res://autoload/game_state.gd").new()
	neu.apply_save_dict(gespeichert)
	_check(neu.kennt_eigenheit("wolf") and not neu.kennt_eigenheit("geist"), "Wissen übersteht Speichern/Laden")
	var b := _kampf([_held()] as Array[Combatant], [_gegner(&"geist")] as Array[Combatant])
	var gemeldet: Array = []
	b.eigenheit_ausgeloest.connect(func(g: Combatant, e: StringName) -> void: gemeldet.append(e))
	b._deal_damage(b.players[0], b.enemies[0], 50.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	_check(gemeldet == [&"koerperlos"], "Signal meldet die ausgelöste Eigenheit")
	state.free()
	neu.free()


## Spieltest 2026-10-22: Blutung stand am Golem bis zu seinem Zugbeginn.
func _test_gestein_sofort() -> void:
	print("Gesteinskörper (sofort):")
	var held := _held()
	held.equip(ItemLibrary.make_item(&"dolch"))
	held.max_mp = 500
	held.mp = 500
	var golem := _gegner(&"golem")
	golem.max_hp = 100000
	golem.hp = golem.max_hp
	var battle := _kampf([held], [golem])
	var skill := Skill.new()
	skill.blocks = [BlockLibrary.get_block(&"src_weapon"), BlockLibrary.get_block(&"tech_blutung")]
	battle.use_skill(held, skill, golem)
	_check(golem.hp < golem.max_hp and not golem.has_status(Enums.Status.BLEED),
		"Blutung haftet am Golem gar nicht erst (Treffer zählt)")


## Gegenwege (Eigenheiten.KONTER, Lutz 2026-11-02): jede Eigenheit hat
## einen sachlich beschriebenen Gegenweg über Schadensart, Waffe oder Element.
func _test_gegenwege() -> void:
	print("Gegenwege:")
	var ohne: Array[String] = []
	var tipp: Array[String] = []
	var arten := {}
	for id in Eigenheiten.TEXTE:
		var k: Array = Eigenheiten.KONTER.get(id, [])
		if k.size() != 3 or String(k[1]).is_empty() or String(k[2]).is_empty():
			ohne.append(String(id))
			continue
		if k[0] != &"" and not Eigenheiten.TREFFER_NAMEN.has(k[0]):
			ohne.append("%s (Art %s)" % [id, k[0]])
		arten[k[0]] = true
		for satz in [Eigenheiten.TEXTE[id][2], Eigenheiten.TEXTE[id][3], k[1], k[2]]:
			var klein := String(satz).to_lower()
			if klein.contains("tipp") or klein.contains("versuche ") or klein.contains(" try ") or klein.contains("tip:"):
				tipp.append(String(id))
	_check(ohne.is_empty(), "jede Eigenheit hat einen Gegenweg (DE+EN) %s" % [ohne])
	_check(tipp.is_empty(), "Gegenwege sachlich, keine Tipps %s" % [tipp])
	_check(arten.size() >= 7, "Gegenwege nutzen viele Treffer-Arten (%d)" % arten.size())
	var konter_de := Eigenheiten.konter_text(&"rudel")
	_check(Eigenheiten.text_von(&"rudel").ends_with(konter_de), "Regeltext nennt den Gegenweg am Ende")

	# Feuer hebt das Rudel auf (Element-Treffer, auch über Brand-Stacks).
	var w1 := _gegner(&"wolf")
	var w2 := _gegner(&"wolf")
	var held := _held()
	var b := _kampf([held] as Array[Combatant], [w1, w2] as Array[Combatant])
	var mit := b._deal_damage(w1, held, 100.0, Enums.DamageAxis.ELEMENTAL)
	b._apply_elemental_hit(held, w1, 10.0, BlockLibrary.element_block(Enums.Element.FIRE))
	var ohne_bonus := b._deal_damage(w1, held, 100.0, Enums.DamageAxis.ELEMENTAL)
	_check(w1.eigenheit == &"" and w1.eigenheit_aufgehoben == &"rudel" and mit > ohne_bonus,
		"Feuer hebt den Rudel-Bonus auf (%d » %d)" % [mit, ohne_bonus])
	_check(w2.eigenheit == &"rudel", "nur der getroffene Wolf verliert die Eigenheit")

	# Stumpf (vorher geprüft): der stumpfe Treffer selbst wirkt schon ohne Neun Leben.
	var katze := _gegner(&"verfluchtkatz")
	b = _kampf([_held()] as Array[Combatant], [katze, _gegner(&"wolf")] as Array[Combatant])
	b._deal_damage(b.players[0], katze, 999999.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.BLUNT])
	_check(not katze.is_alive(), "stumpfer Treffer: Neun Leben greift nicht mehr")

	# Schnitt zerschlägt den Schildwall; Stich nicht.
	var krieger := _gegner(&"schattenkrieger")
	b = _kampf([_held()] as Array[Combatant], [krieger] as Array[Combatant])
	b._deal_damage(b.players[0], krieger, 10.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.PIERCE])
	_check(krieger.eigenheit == &"schildwall", "Stich lässt den Schildwall stehen")
	b._deal_damage(b.players[0], krieger, 10.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.SLASH])
	_check(krieger.eigenheit == &"" and krieger.eigenheit_aufgehoben == &"schildwall", "Schnitt hebt den Schildwall auf")

	# Fernkampf: der Dieb lässt das Gold fallen und flieht nicht mehr.
	var bandit := _gegner(&"bandit")
	var schuetze := _held("Schütze")
	schuetze.equip(ItemLibrary.make_item(&"bogen"))
	b = _kampf([schuetze] as Array[Combatant], [bandit, _gegner(&"wolf")] as Array[Combatant])
	b._deal_damage(bandit, schuetze, 20.0, Enums.DamageAxis.MAGICAL)
	var zeilen: Array[String] = []
	b.log_line.connect(func(t: String) -> void: zeilen.append(t))
	b._deal_damage(schuetze, bandit, 5.0, Enums.DamageAxis.PHYSICAL, schuetze.weapon_subtypes())
	_check(b.gestohlenes_gold(1000) == 0 and bandit.eigenheit == &"" and not b._eigenheit_zug(bandit),
		"Fernkampftreffer: Dieb lässt das Gold fallen und flieht nicht")
	_check(zeilen.any(func(t: String) -> bool: return t.contains(Eigenheiten.name_von(&"taschendieb"))),
		"gewirkte Eigenheit: das Aufheben steht im Log %s" % [zeilen])

	# Auch noch nicht gezeigt: das Aufheben steht immer im Log und entdeckt sie.
	var spinne := _gegner(&"spinne")
	b = _kampf([_held()] as Array[Combatant], [spinne] as Array[Combatant])
	var still: Array[String] = []
	var entdeckt: Array = []
	b.log_line.connect(func(t: String) -> void: still.append(t))
	var ausgeloest: Array = []
	b.eigenheit_gekontert.connect(func(_g: Combatant, e: StringName) -> void: entdeckt.append(e))
	b.eigenheit_ausgeloest.connect(func(_g: Combatant, e: StringName) -> void: ausgeloest.append(e))
	b._apply_elemental_hit(b.players[0], spinne, 10.0, BlockLibrary.element_block(Enums.Element.FIRE))
	_check(spinne.eigenheit == &"" and entdeckt == [&"netz"] and ausgeloest.is_empty()
		and still.any(func(t: String) -> bool: return t.contains(Eigenheiten.name_von(&"netz"))),
		"ungezeigte Eigenheit: Aufheben wird gemeldet und entdeckt %s" % [still])
	var opfer := _held("Opfer")
	b = _kampf([opfer] as Array[Combatant], [spinne] as Array[Combatant])
	b._deal_damage(spinne, opfer, 50.0, Enums.DamageAxis.MAGICAL)
	_check(not opfer.has_status(Enums.Status.SLOW), "aufgehobenes Netz verlangsamt nicht mehr")

	# Gegner treffen Gegner nicht über den Gegenweg; verbrauchte Einmal-Eigenheiten bleiben.
	var skelett := _gegner(&"skelett")
	skelett.eigenheit_verbraucht = true
	var nekro := _gegner(&"nekromant")
	b = _kampf([_held()] as Array[Combatant], [skelett, nekro] as Array[Combatant])
	b._deal_damage(b.players[0], nekro, 5.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.PIERCE])
	nekro.eigenheit_verbraucht = true
	_check(nekro.eigenheit == &"" and nekro.eigenheit_aufgehoben == &"totenruf", "Stich hebt den Totenruf auf")
	var golem := _gegner(&"golem")
	b = _kampf([_held()] as Array[Combatant], [golem, _gegner(&"wolf")] as Array[Combatant])
	b._deal_damage(b.enemies[1], golem, 5.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.BLUNT])
	_check(golem.eigenheit == &"gesteinskoerper", "nur Helden-Treffer heben Eigenheiten auf")


## Neue Höhlen-Eigenheiten: Seuchenbiss, Kristallpanzer, Häutung.
func _test_hoehle() -> void:
	print("Höhlen-Eigenheiten:")
	var ratte := _gegner(&"grubenratte")
	var held := _held()
	var b := _kampf([held] as Array[Combatant], [ratte] as Array[Combatant])
	b._deal_damage(ratte, held, 20.0, Enums.DamageAxis.MAGICAL)
	var gift: int = held.get_status(Enums.Status.POISON_DOT).get("potency", 0)
	b._deal_damage(ratte, held, 20.0, Enums.DamageAxis.MAGICAL)
	_check(gift == roundi(held.max_hp * Eigenheiten.SEUCHE_PROZENT)
		and int(held.get_status(Enums.Status.POISON_DOT)["potency"]) == gift,
		"Seuchenbiss: erster Treffer vergiftet (2 %%), der zweite nicht mehr (%d)" % gift)

	var kaefer := _gegner(&"kristallkaefer")
	var normal := _gegner(&"kristallkaefer")
	normal.eigenheit = &""
	b = _kampf([_held()] as Array[Combatant], [kaefer, normal] as Array[Combatant])
	var zauber_mit := b._deal_damage(b.players[0], kaefer, 400.0, Enums.DamageAxis.MAGICAL)
	var zauber_ohne := b._deal_damage(b.players[0], normal, 400.0, Enums.DamageAxis.MAGICAL)
	_check(zauber_mit > 0 and absi(zauber_mit * 2 - zauber_ohne) <= 2,
		"Kristallpanzer: Zauber halb (%d vs %d)" % [zauber_mit, zauber_ohne])
	b._deal_damage(b.players[0], kaefer, 5.0, Enums.DamageAxis.PHYSICAL, [Enums.PhysicalSubtype.BLUNT])
	b._zug_serial += 1  # nächste Aktion: aus dem Tritt
	var danach := b._deal_damage(b.players[0], kaefer, 400.0, Enums.DamageAxis.MAGICAL)
	var soll := roundi(zauber_ohne * (1.0 + Battle.TRITT_PROZENT / 100.0))
	_check(kaefer.eigenheit == &"" and absi(danach - soll) <= 2,
		"stumpfer Treffer zerschlägt den Kristallpanzer (%d, aus dem Tritt)" % danach)

	var olm := _gegner(&"blindolm")
	b = _kampf([_held()] as Array[Combatant], [olm] as Array[Combatant])
	olm.hp = roundi(olm.max_hp * 0.4)
	olm.add_status(Enums.Status.BURN, -1, 1)
	olm.add_status(Enums.Status.WEAKEN, 3, 20)
	var vorher := olm.hp
	b._process_turn_start(olm)
	_check(olm.hp > vorher and not olm.has_status(Enums.Status.WEAKEN) and not olm.has_status(Enums.Status.BURN),
		"Häutung: unter 50 %% Leiden weg und Heilung (%d » %d)" % [vorher, olm.hp])
	olm.hp = roundi(olm.max_hp * 0.3)
	vorher = olm.hp
	b._process_turn_start(olm)
	_check(olm.hp <= vorher, "Häutung: nur einmal")
	var olm2 := _gegner(&"blindolm")
	b = _kampf([_held()] as Array[Combatant], [olm2] as Array[Combatant])
	b._apply_elemental_hit(b.players[0], olm2, 5.0, BlockLibrary.element_block(Enums.Element.LIGHTNING))
	olm2.hp = roundi(olm2.max_hp * 0.3)
	vorher = olm2.hp
	b._process_turn_start(olm2)
	_check(olm2.eigenheit == &"" and olm2.hp <= vorher, "Blitztreffer hebt die Häutung auf")
