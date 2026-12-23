extends RefCounted
## Prüft „Dornenrinde“ (scripts/combat/bossregeln/wurzel.gd). Gerufen von
## grosse_bosse_selftest.gd, t ist dieser Test.

const Wurzel := preload("res://scripts/combat/bossregeln/wurzel.gd")


func pruefe(t) -> void:
	_test_grenze(t)
	_test_level(t)
	_test_standfestigkeit(t)
	_test_mehrere_treffer(t)
	_test_deckel(t)
	_test_nur_direkte_treffer(t)
	_test_krit(t)
	_test_taumeln(t)
	_test_anzeige(t)
	_test_tod(t)
	_test_vorschau(t)
	_test_echo(t)
	_test_prankenhieb(t)
	_test_aufladung(t)
	_test_ganze_kaempfe(t)


# --- Bausteine -------------------------------------------------------------------

## Kampf gegen den Wurzelvater mit runden HP. Er ist dauerhaft betäubt: Was die
## Helden verlieren, kommt nur von den Dornen. Phase 3 ist seine letzte, es
## kommen also auch keine Begleiter.
func _kampf(t, anzahl := 4) -> Battle:
	var b: Battle = t.kampf(&"wurzel", t.helden(anzahl))
	var boss := b.enemies[0]
	boss.armor = 0
	boss.magic_resist = 0
	boss.max_hp = 100000
	boss.hp = boss.max_hp
	for held in b.players:
		held.level = boss.level
	boss.boss_phase = 3
	boss.add_status(Enums.Status.STUN, 99, 0)
	return b


## Ein direkter Treffer, der den Boss genau so viele HP kostet.
func _treffen(b: Battle, held: Combatant, schaden: int) -> void:
	var boss := b.enemies[0]
	b._deal_damage(held, boss, schaden / b.stand_faktor(boss), Enums.DamageAxis.MAGICAL)


## Eine Runde, in der der erste Held diese Treffer setzt und sonst niemand etwas
## tut. Liefert [seinen HP-Verlust, die verlorene Standfestigkeit].
func _runde(t, b: Battle, treffer: Array) -> Array[int]:
	var boss := b.enemies[0]
	boss.hp = boss.max_hp
	var hp := b.players[0].hp
	var stand := boss.stand
	t.runde(b, func(wer: Combatant) -> void:
		if wer == b.players[0]:
			for schaden: int in treffer:
				_treffen(b, wer, schaden))
	return [hp - b.players[0].hp, stand - boss.stand]


## Die Grenze wächst mit dem höchsten Level der Party und steht im Kampf fest.
func _test_level(t) -> void:
	for fall: Array in [[0, 1.0], [5, 1.3], [20, 2.2], [-5, 0.7], [-40, Wurzel.GRENZE_MIN]]:
		var b := _kampf(t, 2)
		b.players[1].level = b.enemies[0].level + int(fall[0])
		b.players[0].level = 1
		var soll := roundi(100000 * Wurzel.GRENZE * float(fall[1]) / Wurzel.GRENZE_STUFE) * Wurzel.GRENZE_STUFE
		t.pruefe(_grenze(b) == soll, "Level %+d: Grenze %d (soll %d)" % [fall[0], _grenze(b), soll])
		b.players[1].hp = 0
		t.pruefe(_grenze(b) == soll, "… auch wenn der stärkste Held gefallen ist")


## Seine eigene Standfestigkeit, für jede Heldenzahl gleich.
func _test_standfestigkeit(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		var b := _kampf(t, anzahl)
		var boss := b.enemies[0]
		var voll := Wurzel.STAND
		t.pruefe(boss.stand == voll and boss.stand_max == voll,
			"%d Helden: Standfestigkeit %d/%d (soll %d)" % [anzahl, boss.stand, boss.stand_max, voll])
		b.stand_senken(boss, boss.stand, b.players[0])
		t.runde(b)
		t.runde(b)
		t.pruefe(boss.stand == voll and not b.taumelt(boss), "nach dem Taumeln wieder %d (%d)" % [voll, boss.stand])


func _grenze(b: Battle) -> int:
	return int(b.regel_anzeige(b.enemies[0]).get("max", -1))


# --- Prüfungen -------------------------------------------------------------------

func _test_grenze(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		var b := _kampf(t, anzahl)
		var g := _grenze(b)
		t.pruefe(g == roundi(100000 * Wurzel.GRENZE), "%d Helden auf seinem Level: Grenze %d HP" % [anzahl, g])
		var genau := _runde(t, b, [g])
		t.pruefe(genau == [0, 1 + Wurzel.STAND_BONUS], "genau an der Grenze: keine Dornen, %d Standfestigkeit (%s)"
			% [1 + Wurzel.STAND_BONUS, genau])
		var darueber := _runde(t, b, [g + 300])
		t.pruefe(darueber == [300, 1], "300 darüber: 300 HP Dornen, 1 Standfestigkeit (%s)" % [darueber])
	var ruf := _kampf(t, 2)
	ruf.players[0].is_summon = true   # handelt selbst und greift den einzigen Gegner an
	ruf.players[0].summon_turns_left = 9
	var gerufen := _runde(t, ruf, [])
	t.pruefe(gerufen == [0, 1], "Beschwörungen nehmen keine Standfestigkeit zusätzlich (%s)" % [gerufen])
	# Jeder Held hat seine eigene Grenze, die Treffer anderer zählen nicht mit.
	var vier := _kampf(t)
	var hp := vier.players.map(func(h: Combatant) -> int: return h.hp)
	var g := _grenze(vier)
	var zeilen: Array[String] = []
	vier.log_line.connect(func(zeile: String) -> void: zeilen.append(zeile))
	t.runde(vier, func(wer: Combatant) -> void:
		_treffen(vier, wer, g + 100 if wer == vier.players[2] else g - 1))
	var verlust: Array = []
	for i in 4:
		verlust.append(hp[i] - vier.players[i].hp)
	t.pruefe(verlust == [0, 0, 100, 0], "nur wer über der Grenze liegt, wird getroffen (%s)" % [verlust])
	t.pruefe(zeilen.filter(func(zeile: String) -> bool: return zeile.begins_with("Dornenrinde:")).size() == 1,
		"eine Logzeile je Angriff über der Grenze")


func _test_mehrere_treffer(t) -> void:
	var b := _kampf(t)
	var g := _grenze(b)
	@warning_ignore("integer_division")
	var drittel := g / 3
	var unter := _runde(t, b, [drittel, drittel, drittel])
	t.pruefe(unter == [0, 3 + Wurzel.STAND_BONUS], "drei Treffer unter der Grenze: ein Bonus (%s)" % [unter])
	var ueber := _runde(t, b, [drittel, drittel, drittel, 200])
	t.pruefe(ueber == [3 * drittel + 200 - g, 4], "vier Treffer zählen zusammen (%s)" % [ueber])


func _test_deckel(t) -> void:
	var b := _kampf(t)
	var held := b.players[0]
	held.max_hp = 1000
	held.hp = 1000
	var weit := _runde(t, b, [_grenze(b) + 5000])
	t.pruefe(weit[0] == roundi(1000 * Wurzel.DORNEN_DECKEL), "höchstens %d %% der Max-HP (%s)"
		% [roundi(100 * Wurzel.DORNEN_DECKEL), weit])


func _test_nur_direkte_treffer(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	boss.add_status(Enums.Status.BURN, 99, 20000)
	var ohne := _runde(t, b, [])
	t.pruefe(ohne == [0, 0] and boss.hp < boss.max_hp, "Brand löst keine Dornen aus und nimmt keine Standfestigkeit")
	var hp := b.players[0].hp
	var stand := boss.stand
	t.runde(b)
	t.pruefe(b.players[0].hp == hp and boss.stand == stand, "wer nicht angreift, bekommt nichts und nimmt nichts")


## Die Vorschau kennt keine Krits, deshalb zählen sie an der Grenze einfach.
func _test_krit(t) -> void:
	var b := _kampf(t)
	var g := _grenze(b)
	b.crit_enabled = true
	b._kontext = {"krit_bonus": 1000}
	var boss := b.enemies[0]
	var krit := _runde(t, b, [g])
	t.pruefe(boss.max_hp - boss.hp > g and krit == [0, 1 + Wurzel.STAND_BONUS],
		"Krit an der Grenze: mehr Schaden, keine Dornen (%s)" % [krit])


## Ein Echo zündet am Zugbeginn: Es zählt nicht zum Angriff, den der Held danach
## befiehlt, und gibt keinen zweiten Bonus.
func _test_echo(t) -> void:
	var b := _kampf(t)
	var g := _grenze(b)
	var boss := b.enemies[0]
	var held := b.players[0]
	var vorher := [held.hp, boss.stand]
	_treffen(b, held, roundi(g * 0.7))
	b.regel.zug_beginn(held)
	var nach_echo := [vorher[0] - held.hp, vorher[1] - boss.stand]
	_treffen(b, held, roundi(g * 0.7))
	b.regel.nach_aktion(held)
	var ganz := [vorher[0] - held.hp, vorher[1] - boss.stand]
	t.pruefe(nach_echo == [0, 1] and ganz == [0, 2 + Wurzel.STAND_BONUS],
		"Echo und Angriff, jeder unter der Grenze: keine Dornen, ein Bonus (%s, %s)" % [nach_echo, ganz])


func _test_taumeln(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	var g := _grenze(b)
	boss.stand = 1 + Wurzel.STAND_BONUS
	t.pruefe(_runde(t, b, [g])[0] == 0 and boss.stand == 0 and b.taumelt_geplant(boss), "der Zuschlag bricht ihn")
	t.pruefe(_runde(t, b, [g * 20]) == [0, 0], "im Taumeln keine Dornen")
	t.pruefe(_runde(t, b, [g + 100])[0] == 100, "danach gelten sie wieder")
	# Bricht ihn jemand mitten in der Runde, gilt die Rinde für die Nächsten nicht mehr.
	boss.stand = 1
	var hp := b.players[3].hp
	t.runde(b, func(wer: Combatant) -> void:
		if wer == b.players[0]:
			_treffen(b, wer, 10)
		elif boss.stand == 0:
			_treffen(b, wer, g + 500))
	t.pruefe(b.players[3].hp == hp, "gebrochen: keine Dornen mehr")


func _test_anzeige(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	var text := GrosseBosse.anzeige_text(b.regel_anzeige(boss))
	t.pruefe(b.regel_anzeige(boss).get("art") == &"dornen" and text.contains(str(_grenze(b))), "Anzeige „%s“" % text)
	t.pruefe(b.regel_anzeige(b.players[0]).is_empty(), "keine Anzeige an den Helden")
	b.stand_senken(boss, boss.stand, b.players[0])
	t.pruefe(b.regel_anzeige(boss).is_empty(), "keine Anzeige, solange die Rinde nicht gilt")
	var im_taumeln := {"steht": false}
	t.runde(b, func(wer: Combatant) -> void:
		im_taumeln["steht"] = im_taumeln["steht"] or (wer != b.players[-1] and not b.regel_anzeige(boss).is_empty())
		b.defend(wer))
	t.pruefe(not im_taumeln["steht"], "auch nicht im Taumeln selbst")
	t.pruefe(not b.regel_anzeige(boss).is_empty(), "für die Runde danach steht sie wieder da")
	boss.hp = 0
	t.pruefe(b.regel_anzeige(boss).is_empty(), "keine Anzeige am Gefallenen")


func _test_tod(t) -> void:
	var b := _kampf(t, 2)
	var g := _grenze(b)
	b.players[0].hp = 1
	_runde(t, b, [g + 100])
	t.pruefe(not b.players[0].is_alive() and not b.is_over, "die Dornen können töten, der andere kämpft weiter")
	var allein := _kampf(t, 1)
	allein.players[0].hp = 1
	_runde(t, allein, [g + 100])
	t.pruefe(allein.is_over and not allein.players[0].is_alive(), "fällt der letzte Held durch Dornen, ist der Kampf verloren")
	# Der tödliche Schlag auf ihn kommt nicht zurück.
	var sieg := _kampf(t)
	var hp := sieg.players[0].hp
	sieg.enemies[0].hp = 10
	t.runde(sieg, func(wer: Combatant) -> void:
		if wer == sieg.players[0]:
			_treffen(sieg, wer, g + 5000))
	t.pruefe(sieg.is_over and sieg.players[0].hp == hp, "mit seinem Tod entfallen die Dornen")


## Was die Schadensvorschau nennt, entscheidet auch über die Dornen.
func _test_vorschau(t) -> void:
	var b := _kampf(t)
	var held := b.players[0]
	var boss := b.enemies[0]
	var raw := 5000.0
	var vorschau := roundi(b.preview_mitigated(held, boss, raw, Enums.DamageAxis.MAGICAL, [], 0.0))
	var hp := boss.hp
	t.runde(b, func(wer: Combatant) -> void:
		if wer == held:
			b._deal_damage(held, boss, raw, Enums.DamageAxis.MAGICAL))
	t.pruefe(absi(hp - boss.hp - vorschau) <= 1, "Vorschau %d, Schaden %d" % [vorschau, hp - boss.hp])


func _test_prankenhieb(t) -> void:
	var b := _kampf(t)
	var gefunden := 0
	for skill in b.enemies[0].skills:
		if skill.get_meta(&"fx_id", "") == "Zermalmender Prankenhieb":
			gefunden += 1
			t.pruefe(skill.schaden_faktor() < 1.5, "Prankenhieb abgeschwächt auf %.2f" % skill.schaden_faktor())
	t.pruefe(gefunden == 1, "er behält den Prankenhieb")


func _test_aufladung(t) -> void:
	var b := _kampf(t)
	var boss := b.enemies[0]
	var held := b.players[0]
	t.pruefe(b.regel.schaden_faktor(boss, held, false) == 1.0, "gewöhnliche Treffer unverändert")
	b.aufladung_bricht_los = true
	t.pruefe(b.regel.schaden_faktor(boss, held, false) == Wurzel.AUFLADUNG_SCHADEN
		and b.regel.schaden_faktor(held, boss, false) == 1.0, "nur seine Aufladung ist schwächer")


## Der Wurzelvater mit voller Kraft gegen sterbliche Helden, bis zum Ende.
func _test_ganze_kaempfe(t) -> void:
	for anzahl: int in [1, 2, 3, 4]:
		var party: Array[Combatant] = []
		for i in anzahl:
			party.append(t.held("Held %d" % (i + 1), 8000))
		var b: Battle = t.kampf(&"wurzel", party)
		var boss := b.enemies[0]
		var runden := 0
		while not b.is_over and runden < 60:
			runden += 1
			t.runde(b, func(wer: Combatant) -> void:
				if boss.is_alive():
					@warning_ignore("integer_division")
					_treffen(b, wer, boss.max_hp / 20))
			for gegner in b.enemies.duplicate():
				if not b.is_over and gegner != boss and gegner.is_alive():
					@warning_ignore("integer_division")
					gegner.take_damage(maxi(1, gegner.max_hp / 4))
		t.pruefe(b.is_over, "%d Helden: Kampf endet nach %d Runden" % [anzahl, runden])
