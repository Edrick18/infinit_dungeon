extends RefCounted
## Prüft „Irrlicht“ (scripts/combat/bossregeln/hirsch.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test. Die Helden sind schneller als
## der Hirsch: HP, die einem Helden bis zu seinem Zug fehlen, nahm das Irrlicht.

const Hirsch := preload("res://scripts/combat/bossregeln/hirsch.gd")

const TEMPO := 1000000     ## Beweglichkeit der Helden
const LEBEN := 100000000   ## Max-HP der Helden: Treffer des Bosses fallen kaum ins Gewicht


func pruefe(t) -> void:
	_test_beginn(t)
	_test_springen(t)
	_test_allein(t)
	_test_laesst_einen_hp(t)
	_test_brechen(t)
	_test_brechen_in_runde_1(t)
	_test_tod_des_traegers(t)
	_test_begleiter_und_tod(t)
	_test_sim_ziel(t)


# --- Bausteine -------------------------------------------------------------------

func _kampf(t, anzahl := 4) -> Battle:
	var party: Array[Combatant] = t.helden(anzahl)
	for held in party:
		held.stats.agility = TEMPO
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


## Hat keiner der übrigen lebenden Helden einen höheren HP-Anteil?
func _am_gesuendesten(b: Battle, wer: Combatant, ohne: Combatant) -> bool:
	for held in b.regel_helden():
		if held != ohne and float(held.hp) / held.max_hp > float(wer.hp) / wer.max_hp:
			return false
	return true


## Spielt Runden mit frischen Helden, bis das Irrlicht diese Stufe hat.
func _bis_stufe(t, b: Battle, stufe: int) -> void:
	for i in stufe:
		_auffrischen(b)
		t.runde(b)
	t.pruefe(_stufe(b) == stufe, "das Irrlicht hat Stufe %d" % stufe)


# --- Tragen und Springen -------------------------------------------------------------

func _test_beginn(t) -> void:
	for anzahl in [1, 2, 3, 4]:
		var b := _kampf(t, anzahl)
		var vorher := {"anzeigen": 0, "verlust": 0}
		t.runde(b, func(wer: Combatant) -> void:
			vorher["anzeigen"] += 1 if _traeger(b) != null else 0
			vorher["verlust"] += wer.max_hp - wer.hp
			b.defend(wer))
		t.pruefe(vorher["anzeigen"] == 0 and vorher["verlust"] == 0, "%d Helden: in Runde 1 noch kein Irrlicht" % anzahl)
		var traeger := _traeger(b)
		t.pruefe(traeger != null and _stufe(b) == 1 and _am_gesuendesten(b, traeger, null),
			"%d Helden: am Ende von Runde 1 trägt es der Gesündeste, Stufe 1" % anzahl)


## Sechs Sprünge mit wechselnden HP: Schaden, Ziel, Stufe und Anzeige.
func _test_springen(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	var zeilen: Array[String] = []
	b.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	t.runde(b)
	var gut := {"schaden": true, "ziel": true, "stufe": true, "anzeige": true, "log": true}
	for i in 6:
		_auffrischen(b)
		for j in b.players.size():
			var held := b.players[j]
			held.hp = roundi(held.max_hp * (1.0 - 0.1 * ((i + j) % 4)))
		var alt := _traeger(b)
		var stufe := _stufe(b)
		if alt == null:
			break
		var hp_vorher := {}
		for held in b.players:
			hp_vorher[held] = held.hp
		var verlust := {}
		zeilen.clear()
		t.runde(b, func(wer: Combatant) -> void:
			verlust[wer] = int(hp_vorher[wer]) - wer.hp
			b.defend(wer))
		for held in b.players:
			var erwartet := roundi(held.max_hp * Hirsch.HP_JE_STUFE * stufe) if held == alt else 0
			gut["schaden"] = gut["schaden"] and int(verlust.get(held, -1)) == erwartet
		var neu := _traeger(b)
		gut["ziel"] = gut["ziel"] and neu != null and neu != alt and _am_gesuendesten(b, neu, alt)
		gut["stufe"] = gut["stufe"] and _stufe(b) == mini(stufe + 1, Hirsch.STUFE_MAX)
		if neu == null:
			break
		var daten := b.regel_anzeige(neu)
		gut["anzeige"] = gut["anzeige"] and bool(daten["warnung"]) == (_stufe(b) >= Hirsch.WARNUNG_AB) \
			and GrosseBosse.anzeige_text(daten).contains(str(_stufe(b))) and b.regel_anzeige(hirsch).is_empty()
		for held in b.players:
			gut["anzeige"] = gut["anzeige"] and (held == neu or b.regel_anzeige(held).is_empty())
		var gemeldet := false
		for zeile in zeilen:
			gemeldet = gemeldet or (zeile.contains(Loc.pick("Irrlicht", "will-o'-wisp"))
				and zeile.contains(neu.display_name)
				and zeile.contains(Loc.pick("Stufe %d", "stage %d") % _stufe(b)))
		gut["log"] = gut["log"] and gemeldet
	t.pruefe(gut["schaden"], "nur der Träger verliert HP, je Stufe %d %%" % roundi(Hirsch.HP_JE_STUFE * 100.0))
	t.pruefe(gut["ziel"], "es springt immer zum gesündesten anderen Helden")
	t.pruefe(gut["stufe"] and _stufe(b) == Hirsch.STUFE_MAX, "je Sprung eine Stufe, höchstens %d" % Hirsch.STUFE_MAX)
	t.pruefe(gut["anzeige"], "Anzeige nur am Träger, Warnung ab Stufe %d" % Hirsch.WARNUNG_AB)
	t.pruefe(gut["log"], "jeder Sprung steht mit Name und Stufe im Log")


func _test_allein(t) -> void:
	var b := _kampf(t, 1)
	var held := b.players[0]
	var gut := true
	for i in Hirsch.STUFE_MAX + 2:
		_auffrischen(b)
		t.runde(b)
		gut = gut and _traeger(b) == held and _stufe(b) == mini(i + 1, Hirsch.STUFE_MAX)
	t.pruefe(gut, "ein einzelner Held behält es, und es steigt weiter")


func _test_laesst_einen_hp(t) -> void:
	var b := _kampf(t)
	_bis_stufe(t, b, Hirsch.STUFE_MAX)
	_auffrischen(b)
	var alt := _traeger(b)
	alt.hp = 2
	var im_zug := {"hp": -1}
	t.runde(b, func(wer: Combatant) -> void:
		if wer == alt:
			im_zug["hp"] = wer.hp
		b.defend(wer))
	t.pruefe(im_zug["hp"] == 1, "das Irrlicht allein tötet nicht, es lässt 1 HP")


# --- Brechen -------------------------------------------------------------------------

func _test_brechen(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	_bis_stufe(t, b, 3)
	_auffrischen(b)
	t.runde(b, func(wer: Combatant) -> void:
		b.stand_senken(hirsch, hirsch.stand, wer)
		b.defend(wer))
	t.pruefe(b.taumelt_geplant(hirsch) and _traeger(b) == null, "Brechen löscht das Irrlicht")
	_auffrischen(b)
	var ohne := {"zuege": 0, "verlust": 0}
	t.runde(b, func(wer: Combatant) -> void:
		ohne["zuege"] += 1 if _traeger(b) == null else 0
		ohne["verlust"] += wer.max_hp - wer.hp
		b.defend(wer))
	t.pruefe(ohne["zuege"] == b.players.size() and ohne["verlust"] == 0, "in der Taumelrunde trägt es niemand")
	t.pruefe(_traeger(b) != null and _stufe(b) == 1, "am Ende der Taumelrunde beginnt es bei Stufe 1")


func _test_brechen_in_runde_1(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	t.runde(b, func(wer: Combatant) -> void:
		b.stand_senken(hirsch, hirsch.stand, wer)
		b.defend(wer))
	t.pruefe(_traeger(b) == null, "in Runde 1 gebrochen: es kommt noch nicht")
	_auffrischen(b)
	t.runde(b)
	t.pruefe(_stufe(b) == 1, "sondern erst am Ende der Taumelrunde")


# --- Tod -----------------------------------------------------------------------------

func _test_tod_des_traegers(t) -> void:
	var b := _kampf(t, 2)
	t.runde(b)
	_auffrischen(b)
	var alt := _traeger(b)
	t.runde(b, func(wer: Combatant) -> void:
		if wer == alt:
			alt.hp = 0
			return
		b.defend(wer))
	var neu := _traeger(b)
	t.pruefe(not b.is_over and not alt.is_alive() and neu != null and neu != alt and _stufe(b) == 2,
		"stirbt der Träger, springt es am Rundenende weiter")
	if neu == null:
		return
	neu.hp = neu.max_hp
	neu.statuses.clear()
	t.runde(b)
	t.pruefe(_traeger(b) == neu and _stufe(b) == 3, "der letzte Lebende behält es")


func _test_begleiter_und_tod(t) -> void:
	var b := _kampf(t)
	var hirsch := b.enemies[0]
	t.runde(b, func(wer: Combatant) -> void:
		hirsch.hp = roundi(hirsch.max_hp * 0.6)
		b.defend(wer))
	t.pruefe(hirsch.boss_phase == 2 and b.enemies.size() == 2, "Phase 2 ruft genau einen Begleiter")
	t.pruefe(_traeger(b) != null, "das Irrlicht brennt")
	_auffrischen(b)
	t.runde(b, func(wer: Combatant) -> void:
		hirsch.hp = 0
		b.defend(wer))
	t.pruefe(not b.is_over and _traeger(b) == null, "mit dem Hirsch erlischt es, der Begleiter kämpft weiter")
	_auffrischen(b)
	t.runde(b)
	t.pruefe(not b.is_over and _traeger(b) == null, "und es kommt nicht wieder")


func _test_sim_ziel(t) -> void:
	var b := _kampf(t)
	var held := b.players[0]
	var hirsch := b.enemies[0]
	_bis_stufe(t, b, Hirsch.SIM_BRECHEN_AB - 1)
	t.pruefe(b.regel.sim_ziel(held) == null, "Sim: bei niedriger Stufe freie Wahl")
	_auffrischen(b)
	t.runde(b)
	t.pruefe(b.regel.sim_ziel(held) == hirsch, "Sim: ab Stufe %d brechen" % Hirsch.SIM_BRECHEN_AB)
	t.pruefe(not b.regel.sim_zurueckhalten(held), "Sim: Zurückhalten hilft hier nicht")
