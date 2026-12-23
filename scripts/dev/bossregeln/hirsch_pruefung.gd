extends RefCounted
## Prüft „Irrlicht“ (scripts/combat/bossregeln/hirsch.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test.

const Hirsch := preload("res://scripts/combat/bossregeln/hirsch.gd")

const LEBEN := 100000000   ## Max-HP der Helden: Treffer des Bosses fallen kaum ins Gewicht


func pruefe(t) -> void:
	_test_beginn(t)
	_test_rufen(t)
	_test_bleibt_und_steigt(t)
	_test_kraft(t)
	_test_jagd(t)
	_test_provozieren(t)
	_test_taumeln(t)
	_test_tod_des_traegers(t)
	_test_begleiter_und_tod(t)
	_test_sim(t)


# --- Bausteine -------------------------------------------------------------------

func _kampf(t, anzahl := 4) -> Battle:
	var party: Array[Combatant] = t.helden(anzahl)
	for held in party:
		held.max_hp = LEBEN
		held.hp = LEBEN
	return t.kampf(&"hirsch", party)


func _auffrischen(b: Battle) -> void:
	for held in b.players:
		held.hp = held.max_hp
		held.statuses.clear()


## Der Held, an dem die Anzeige steht, null = keiner.
func _traeger(b: Battle) -> Combatant:
	for held in b.players:
		if not b.regel_anzeige(held).is_empty():
			return held
	return null


func _stufe(b: Battle) -> int:
	var traeger := _traeger(b)
	return int(b.regel_anzeige(traeger).get("wert", 0)) if traeger != null else 0


## Eine Runde, in der sich genau dieser Held konzentriert.
func _rufen(t, b: Battle, wer: Combatant) -> void:
	_auffrischen(b)
	t.runde(b, func(held: Combatant) -> void:
		if held == wer:
			b.concentrate(held)
		else:
			b.defend(held))


# --- Wer es trägt ----------------------------------------------------------------------

func _test_beginn(t) -> void:
	for anzahl in [1, 2, 3, 4]:
		var b := _kampf(t, anzahl)
		t.pruefe(b.enemies[0].stand == Hirsch.STAND and b.enemies[0].stand_max == Hirsch.STAND, "seine eigene Standfestigkeit")
		var vorher := {"anzeigen": 0}
		t.runde(b, func(wer: Combatant) -> void:
			vorher["anzeigen"] += 1 if _traeger(b) != null else 0
			b.defend(wer))
		t.pruefe(vorher["anzeigen"] == 0, "%d Helden: in Runde 1 noch kein Irrlicht" % anzahl)
		t.pruefe(_traeger(b) != null and _stufe(b) == 1, "%d Helden: am Ende von Runde 1 trägt es einer, Stufe 1" % anzahl)


## Jeder Held kann es holen; konzentrieren sich mehrere, gilt der letzte.
func _test_rufen(t) -> void:
	var b := _kampf(t)
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	var gut := true
	for held in b.players:
		zeilen.clear()
		_rufen(t, b, held)
		gut = gut and _traeger(b) == held
		var gemeldet := false
		for zeile in zeilen:
			gemeldet = gemeldet or (zeile.contains(Loc.pick("Irrlicht", "will-o'-wisp")) and zeile.contains(held.display_name)
				and zeile.contains(Loc.pick("Stufe %d", "stage %d") % _stufe(b)))
		gut = gut and gemeldet
	t.pruefe(gut, "wer sich konzentriert, zieht es auf sich, mit Name und Stufe im Log")
	_auffrischen(b)
	var letzter := {"held": null}
	t.runde(b, func(wer: Combatant) -> void:
		b.concentrate(wer)
		letzter["held"] = wer)
	t.pruefe(_traeger(b) == letzter["held"], "konzentrieren sich alle, trägt es der letzte")


func _test_bleibt_und_steigt(t) -> void:
	for anzahl in [1, 4]:
		var b := _kampf(t, anzahl)
		var held := b.players[0]
		_rufen(t, b, held)
		var gut := _traeger(b) == held and _stufe(b) == 1
		for i in Hirsch.STUFE_MAX + 1:
			_auffrischen(b)
			t.runde(b)
			var daten := b.regel_anzeige(held)
			gut = gut and _traeger(b) == held and _stufe(b) == mini(i + 2, Hirsch.STUFE_MAX) \
				and bool(daten["warnung"]) == (_stufe(b) >= Hirsch.WARNUNG_AB) \
				and GrosseBosse.anzeige_text(daten).contains(str(_stufe(b))) \
				and b.regel_anzeige(b.enemies[0]).is_empty()
		t.pruefe(gut, "%d Helden: ohne Konzentration bleibt es und steigt bis Stufe %d" % [anzahl, Hirsch.STUFE_MAX])


# --- Kraft und Jagd ---------------------------------------------------------------------

func _test_kraft(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	var held := b.players[0]
	_rufen(t, b, held)
	_auffrischen(b)
	var anderer := b.players[1]
	var roh := 100000.0
	var mit := b.preview_mitigated(held, hirsch, roh, Enums.DamageAxis.MAGICAL)
	var ohne := b.preview_mitigated(anderer, hirsch, roh, Enums.DamageAxis.MAGICAL)
	var soll := (1.0 + Hirsch.KRAFT_JE_STUFE) * b.preview_mitigated(anderer, hirsch, roh, Enums.DamageAxis.MAGICAL)
	t.pruefe(held.level == anderer.level and absf(mit - soll) <= 0.01 * soll and mit > ohne,
		"Treffer des Trägers: +%d %% je Stufe, auch in der Vorschau" % roundi(Hirsch.KRAFT_JE_STUFE * 100.0))
	t.pruefe(is_equal_approx(b.regel.schaden_faktor(hirsch, held, false), 1.0), "der Hirsch trifft den Träger nicht härter")
	t.pruefe_abschwaechung(&"hirsch", Hirsch.HIEBE)
	b.aufladung_bricht_los = true
	t.pruefe(is_equal_approx(b.regel.schaden_faktor(hirsch, held, false), Hirsch.AUFLADUNG_SCHADEN), "seine Aufladung ist schwächer")
	b.aufladung_bricht_los = false


## Einzelangriffe gehen auf den Träger, Flächen weiter auf alle.
func _test_jagd(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	var held := b.players[2]
	_rufen(t, b, held)
	hirsch.skills.clear()       # nur noch Grundangriffe
	hirsch.charge_cooldown = 99
	var fehl := {"zahl": 0}
	for i in 12:
		_auffrischen(b)
		hirsch.hp = hirsch.max_hp
		t.runde(b)
		for wer in b.players:
			fehl["zahl"] += 1 if wer != held and wer.hp < wer.max_hp else 0
	t.pruefe(fehl["zahl"] == 0 and _traeger(b) == held, "der Hirsch greift nur den Träger an")
	_auffrischen(b)
	b._unleash_charge(hirsch)
	t.pruefe(b.players.all(func(wer: Combatant) -> bool: return wer.hp < wer.max_hp), "seine Aufladung trifft weiter alle")


func _test_provozieren(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	_rufen(t, b, b.players[0])
	hirsch.skills.clear()
	hirsch.charge_cooldown = 99
	_auffrischen(b)
	var tank := b.players[1]
	tank.add_status(Enums.Status.PROVOKATION, 5, 0)
	b.ai_take_turn(hirsch)
	t.pruefe(tank.hp < tank.max_hp and b.players[0].hp == b.players[0].max_hp, "Provozieren geht vor")


# --- Brechen ----------------------------------------------------------------------------

func _test_taumeln(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	var held := b.players[0]
	_rufen(t, b, held)
	_auffrischen(b)
	t.runde(b, func(wer: Combatant) -> void:
		b.stand_senken(hirsch, hirsch.stand, wer)
		b.defend(wer))
	t.pruefe(b.taumelt_geplant(hirsch) and _traeger(b) == held and _stufe(b) == 2,
		"beim Brechen bleibt es und steigt")
	_auffrischen(b)
	var getragen := {"zuege": 0}
	t.runde(b, func(wer: Combatant) -> void:
		getragen["zuege"] += 1 if _traeger(b) == held else 0
		b.defend(wer))
	t.pruefe(getragen["zuege"] == b.players.size() and _traeger(b) == null, "es hält durch die Taumelrunde und erlischt mit ihr")
	_auffrischen(b)
	t.runde(b)
	t.pruefe(_traeger(b) != null and _stufe(b) == 1, "eine Runde später beginnt es bei Stufe 1")


# --- Tod --------------------------------------------------------------------------------

func _test_tod_des_traegers(t) -> void:
	var b := _kampf(t, 2)
	_rufen(t, b, b.players[0])
	_auffrischen(b)
	t.runde(b, func(wer: Combatant) -> void:
		b.players[0].hp = 0
		if wer != b.players[0]:
			b.defend(wer))
	t.pruefe(not b.is_over and _traeger(b) == b.players[1] and _stufe(b) == 2, "stirbt der Träger, springt es zu einem anderen")


func _test_begleiter_und_tod(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	t.runde(b, func(wer: Combatant) -> void:
		hirsch.hp = roundi(hirsch.max_hp * 0.6)
		b.defend(wer))
	t.pruefe(hirsch.boss_phase == 2 and b.enemies.size() == 2, "Phase 2 ruft genau einen Begleiter")
	t.pruefe(not hirsch.has_status(Enums.Status.ATK_UP), "Phase 2 macht den Hirsch nicht stärker")
	t.pruefe(b.regel.bevorzugtes_ziel(b.enemies[1], b.players) == null and b.regel.bevorzugtes_ziel(hirsch, b.players) == _traeger(b),
		"der Begleiter beachtet das Irrlicht nicht")
	_auffrischen(b)
	t.runde(b, func(wer: Combatant) -> void:
		hirsch.hp = 0
		b.defend(wer))
	t.pruefe(not b.is_over and _traeger(b) == null, "mit dem Hirsch erlischt es, der Begleiter kämpft weiter")
	_auffrischen(b)
	t.runde(b)
	t.pruefe(not b.is_over and _traeger(b) == null, "und es kommt nicht wieder")


## Die Sim holt es zum Zähesten und vor dem Bruch zum stärksten Schläger.
func _test_sim(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	var zaeher := b.players[1]
	var schlaeger := b.players[3]
	zaeher.armor = 100000
	schlaeger.stats.strength += 5000
	_rufen(t, b, b.players[2])
	hirsch.stand = hirsch.stand_max
	t.pruefe(_sim_runde(t, b) == [zaeher] and _traeger(b) == zaeher, "Sim: ohne nahen Bruch holt es der Zäheste")
	t.pruefe(_sim_runde(t, b) == [] and _traeger(b) == zaeher, "Sim: hat er es, holt es keiner mehr")
	hirsch.stand = 1
	t.pruefe(_sim_runde(t, b) == [schlaeger] and _traeger(b) == schlaeger, "Sim: vor dem Bruch holt es der stärkste Schläger")


## Eine Runde nach der Sim, ohne Angriffe. Liefert, wer es zu sich rief.
func _sim_runde(t, b: Battle) -> Array:
	_auffrischen(b)
	var rufer := []
	t.runde(b, func(wer: Combatant) -> void:
		if b.regel.sim_zurueckhalten(wer):
			rufer.append(wer)
			b.concentrate(wer)
		else:
			b.defend(wer))
	return rufer
