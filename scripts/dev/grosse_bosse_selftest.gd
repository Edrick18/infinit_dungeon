extends SceneTree
## Headless-Selbsttest der zehn großen Bosse mit Namen (GrosseBosse, BossRegel):
##   godot\Godot_v4.7-stable_win64_console.exe --headless -s scripts/dev/grosse_bosse_selftest.gd
## Die Kampfregel jedes Bosses prüft scripts/dev/bossregeln/<id>_pruefung.gd
## (Funktion pruefe(t), t = dieser Test).

var failures := 0


func _init() -> void:
	# Ein Laufzeitfehler bricht nur die laufende Testfunktion ab; ohne den
	# Wächter bliebe der Test danach trotzdem grün.
	var waechter := FehlerWaechter.anmelden()
	_test_tabelle()
	_test_begegnung()
	_test_haken()
	for id in GrosseBosse.REIHE:
		print("— %s —" % GrosseBosse.anzeige_name(id))
		_test_voller_kampf(id)
		var pfad := "res://scripts/dev/bossregeln/%s_pruefung.gd" % id
		pruefe(ResourceLoader.exists(pfad), "%s hat eine eigene Prüfung" % id)
		if ResourceLoader.exists(pfad):
			var skript := load(pfad) as GDScript
			skript.new().pruefe(self)
	failures += waechter.fehler_melden()
	if failures == 0:
		print("SELFTEST OK — Große Bosse")
		quit(0)
	else:
		print("SELFTEST FEHLGESCHLAGEN — %d Fehler" % failures)
		quit(1)


func pruefe(bedingung: bool, was: String) -> void:
	if bedingung:
		print("  ok: " + was)
	else:
		failures += 1
		printerr("  FEHLER: " + was)


# --- Bausteine für die Einzelprüfungen ----------------------------------------------

## Ein Held mit viel Leben, der nicht von selbst stirbt.
func held(name := "Held", leben := 0) -> Combatant:
	var werte := StatBlock.new()
	werte.strength = 8
	werte.vitality = 30
	werte.agility = 5
	var h := Combatant.create(name, werte, true)
	h.max_hp = leben if leben > 0 else 1000000
	h.hp = h.max_hp
	return h


func helden(anzahl := 4) -> Array[Combatant]:
	var liste: Array[Combatant] = []
	for i in anzahl:
		liste.append(held("Held %d" % (i + 1)))
	return liste


## Gegnergruppe genau wie auf der Haupt-Ebene dieses Bosses.
func gruppe(id: StringName) -> Array[Combatant]:
	var ebene := int(GrosseBosse.BOSSE[id]["ebene"])
	var karte := HauptDungeon.karte_fuer(ebene)
	var rng := RandomNumberGenerator.new()
	rng.seed = EnemyFactory.encounter_seed(karte, ebene, -1)
	return EnemyFactory.make_encounter(karte, rng, true, ebene)


## Gestarteter Kampf ohne Krits, mit festem Würfel.
func kampf(id: StringName, party: Array[Combatant] = helden()) -> Battle:
	var b := Battle.new()
	b.crit_enabled = false
	b.rng.seed = 5
	b.start(party, gruppe(id))
	return b


## Genau diese Skills des Bosses sind schwächer als im Grundtyp, um diesen Faktor.
## Ein Schreibfehler im Namen fiele sonst nicht auf.
func pruefe_abschwaechung(id: StringName, schwaecher: Dictionary) -> void:
	var basis: StringName = GrosseBosse.BOSSE[id]["basis"]
	var stufe := HauptDungeon.stufe(int(GrosseBosse.BOSSE[id]["ebene"]))
	var normal := {}
	for skill: Skill in EnemyLibrary.get_archetype(basis).skill_pool + EnemyLibrary.kombos_fuer(basis, stufe):
		normal[String(skill.get_meta(&"fx_id", ""))] = skill.schaden_faktor()
	var gefunden: Array[String] = []
	var falsch: Array[String] = []
	for skill in GrosseBosse.regel_fuer(id).skills(stufe):
		var name := String(skill.get_meta(&"fx_id", ""))
		var soll: float = normal[name] * float(schwaecher.get(name, 1.0))
		if schwaecher.has(name):
			gefunden.append(name)
		if absf(skill.schaden_faktor() - soll) > 0.001:
			falsch.append(name)
	pruefe(gefunden.size() == schwaecher.size() and falsch.is_empty(),
		"%s: abgeschwächt sind genau %s (falsch: %s)" % [id, gefunden, falsch])


## Spielt eine Runde: Helden rufen befehl(held) auf (ohne: verteidigen),
## Gegner handeln selbst. Danach steht die nächste Befehlsphase an.
func runde(b: Battle, befehl := Callable()) -> void:
	var erster := true
	while not b.is_over:
		var wer := b.next_turn(not erster)
		erster = false
		if wer == null:
			break
		if not wer.is_player or wer.is_summon:
			b.ai_take_turn(wer)
		elif befehl.is_valid():
			befehl.call(wer)
		else:
			b.defend(wer)
		# Wie die Kampfszene: Mit Boss-Regel schließt next_turn(true) die Runde ab.
		if b.round_pending() and b.regel == null:
			break
	if not b.is_over:
		b.runden_schutz_aufheben()


# --- Gemeinsame Prüfungen -------------------------------------------------------------

func _test_tabelle() -> void:
	print("— Tabelle —")
	pruefe(GrosseBosse.REIHE.size() == 10 and GrosseBosse.BOSSE.size() == 10, "zehn Bosse")
	for i in GrosseBosse.REIHE.size():
		var id := GrosseBosse.REIHE[i]
		var daten: Dictionary = GrosseBosse.BOSSE[id]
		var ebene := int(daten["ebene"])
		pruefe(ebene == 15 * (i + 1) - 1 and DungeonGenerator.ist_grosser_boss(ebene),
			"%s steht auf Ebene %d" % [id, ebene + 1])
		pruefe(EnemyLibrary.get_archetype(daten["basis"]) != null, "%s: Grundtyp vorhanden" % id)
		pruefe(Stil3D.PAL.has(daten["farbe"]), "%s: Leitfarbe in der Palette" % id)
		pruefe(daten["rune"] == &"" or MaterialLibrary.RUNEN_RARITAET.has(daten["rune"]), "%s: Rune bekannt" % id)
		for feld in ["name", "titel", "regel"]:
			var paar: Array = daten[feld]
			pruefe(paar.size() == 2 and paar[0] != "" and paar[1] != "" and paar[0] != paar[1],
				"%s: %s in beiden Sprachen" % [id, feld])
		var regel := GrosseBosse.regel_fuer(id)
		pruefe(regel != null, "%s: Regel lädt" % id)
	for art: StringName in GrosseBosse.ANZEIGEN:
		var text := GrosseBosse.anzeige_text({"art": String(art), "wert": 3.0, "max": 7.0, "runden": 2.0})
		pruefe(text != "" and not text.contains("{") and not text.contains(".0"), "Anzeige „%s“" % text)
	pruefe(GrosseBosse.anzeige_text({}) == "", "ohne Zustand kein Text")


func _test_begegnung() -> void:
	print("— Begegnung —")
	for id in GrosseBosse.REIHE:
		var ebene := int(GrosseBosse.BOSSE[id]["ebene"])
		var karte := HauptDungeon.karte_fuer(ebene)
		var gegner := gruppe(id)
		var boss := gegner[0]
		pruefe(boss.grosser_boss == id and boss.is_boss and boss.ist_bossgegner, "%s führt die Gruppe an" % id)
		# Die Zwillinge heißen einzeln, den gemeinsamen Namen trägt der Auftritt.
		pruefe(boss.display_name == GrosseBosse.anzeige_name(id) or id == &"zwillinge",
			"%s trägt seinen Namen" % id)
		pruefe(boss.archetype_id == GrosseBosse.BOSSE[id]["basis"]
			and EnemyFactory.boss_figur_id(karte, ebene) == boss.archetype_id, "%s: Grundtyp wie auf der Ebene" % id)
		pruefe(boss.boss_signature == &"" and boss.boss_besonderheit == &"" and boss.boss_aufstiege.is_empty()
			and boss.merkmale.is_empty(), "%s: nichts Gewürfeltes" % id)
		pruefe(karte.tiefen_regel == &"", "%s: keine Regel der Tiefe" % id)
		pruefe(gegner.size() <= EnemyFactory.BOSS_RUF_MAX_GEGNER - 2, "%s: Platz auf der Bühne" % id)
	var fremd := HauptDungeon.karte_fuer(14)
	fremd.haupt_ebene = -1
	pruefe(GrosseBosse.auf_karte(fremd, 14) == &"", "Karten außerhalb des Haupt-Dungeons haben keine")
	pruefe(GrosseBosse.auf_ebene(164) == &"", "Ebene 165 hat keinen Boss mit Namen")


## Die Haken selbst, mit einer Regel, die nur mitschreibt.
class Schreiber extends BossRegel:
	var ruf: Array[String] = []
	var extra := false
	func kampfstart() -> void: ruf.append("start")
	func rundenbeginn() -> void: ruf.append("beginn")
	var nachzuegler: Combatant = null
	func rundenende() -> void:
		ruf.append("ende")
		if nachzuegler != null:
			kampf.regel_gegner_dazu(nachzuegler, true)
			nachzuegler = null
	func zug_beginn(wer: Combatant) -> void: ruf.append("zug " + wer.display_name)
	func nach_aktion(wer: Combatant) -> void: ruf.append("nach " + wer.display_name)
	func zusatzzuege(_geplant: bool) -> Array[Combatant]:
		return [boss] as Array[Combatant] if extra else [] as Array[Combatant]
	func schaden_faktor(_a: Combatant, _z: Combatant, _g: bool) -> float: return 2.0
	func stand_verlust(_a: Combatant, _z: Combatant, _m: int) -> int: return 0


func _test_haken() -> void:
	print("— Haken —")
	var h := held()
	var gegner := gruppe(&"schmied")
	var b := Battle.new()
	b.crit_enabled = false
	b.start([h] as Array[Combatant], gegner)
	var s := Schreiber.new()
	s.verbinden(b, gegner[0])
	b.regel = s
	runde(b)
	pruefe(s.ruf.count("beginn") == 1 and s.ruf.count("ende") == 1, "Rundenbeginn und Rundenende je einmal")
	pruefe(s.ruf.count("nach Held") == 1 and s.ruf[-1] == "ende", "nach jeder Aktion, das Rundenende zuletzt")
	s.ruf.clear()
	s.extra = true
	pruefe(b.upcoming_turns(8).count(gegner[0]) == 2, "Zusatzzug steht in der Vorschau")
	runde(b)
	pruefe(s.ruf.count("zug " + gegner[0].display_name) == 1
		and s.ruf.count("nach " + gegner[0].display_name) == 2, "zwei Züge, aber nur ein Zugbeginn")
	s.ruf.clear()
	s.nachzuegler = EnemyFactory.build(EnemyLibrary.get_archetype(&"wolf"), 1, b.rng)
	var neuer := s.nachzuegler
	runde(b)
	pruefe(b.enemies.has(neuer) and s.ruf.count("nach " + neuer.display_name) == 1
		and s.ruf.count("ende") == 1 and b.round_pending(), "am Rundenende Gerufene handeln noch in derselben Runde")
	var mit := b.preview_mitigated(h, gegner[0], 1000.0, Enums.DamageAxis.MAGICAL)
	b.regel = null
	var ohne := b.preview_mitigated(h, gegner[0], 1000.0, Enums.DamageAxis.MAGICAL)
	pruefe(absi(mit - 2 * ohne) <= 2, "Schadensfaktor steht in der Vorschau (%d / %d)" % [mit, ohne])
	b.regel = s
	var vorher := gegner[0].stand
	b.basic_attack(h, gegner[0])
	pruefe(gegner[0].stand == vorher, "die Regel bestimmt den Verlust an Standfestigkeit")


## Ganzer Kampf bis zum Ende, ohne Laufzeitfehler: Helden greifen das erste
## lebende Ziel an und folgen dabei der Regel wie im Balance-Sim. Der Boss
## verliert dazu je Runde ein Zwölftel seiner HP.
func _test_voller_kampf(id: StringName) -> void:
	for anzahl in [1, 4]:
		var b := kampf(id, helden(anzahl))
		var boss := b.enemies[0]
		var runden := 0
		while not b.is_over and runden < 60:
			runden += 1
			runde(b, func(wer: Combatant) -> void:
				var ziele := b._living(b.enemies)
				if ziele.is_empty():
					return
				if b.regel.sim_zurueckhalten(wer):
					b.defend(wer)
					return
				var ziel := b.regel.sim_ziel(wer)
				b.basic_attack(wer, ziel if ziel != null else ziele[0]))
			for g in b.enemies.duplicate():
				if not b.is_over and g.is_alive():
					@warning_ignore("integer_division")
					g.take_damage(maxi(1, g.max_hp / 12))
		# Allein darf man verlieren, der Kampf muss aber zu einem Ende kommen.
		pruefe(b.is_over and (anzahl == 1 or not boss.is_alive()),
			"%s: Kampf mit %d Helden endet (Runde %d, %s)" % [id, anzahl, runden,
			"Niederlage" if boss.is_alive() else "Sieg"])
