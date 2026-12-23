extends BossRegel
## Kampfregel der Weberin (GrosseBosse, Ebene 135), „Gelege“: Alle
## GELEGE_ABSTAND Runden legt sie statt eines Angriffs Kokons. Ein Kokon greift
## nie an; nach SCHLUPF_RUNDEN ganzen Runden schlüpft daraus ein Begleiter. Wer
## ihn vorher zerstört, verhindert das. Wird die Weberin gebrochen, zerfallen
## alle Kokons; fällt sie, verschwinden sie.
##
## Kokons zählen nicht für den Sieg und geben nichts (is_summon). Schlüpflinge
## sind gewöhnliche Gegner, aber nur die ersten BEUTE_SCHLUEPFLINGE geben Beute
## und Erfahrung, sonst ließe sich der Kampf zum Sammeln strecken. Die Phasen
## rufen niemanden dazu.
##
## Kokons reifen am Rundenende, die Runde des Legens zählt nicht: Gelegt in
## Runde 1, schlüpft er am Ende von Runde 3. Die Party hat also zwei ganze
## Runden, auch für Wucht-Skills, die nach allen anderen handeln.

const STANDFESTIGKEIT := 14     ## statt Battle.STAND_PUNKTE
const MANA := 6.0               ## Faktor auf ihre MP: Sonst reichten sie für ein bis zwei Zauber, danach griffe sie nur noch an
const ERSTES_GELEGE := 1        ## in dieser Runde frühestens das erste Gelege
const GELEGE_ABSTAND := 4       ## Runden von einem Gelege zum nächsten
const KOKONS_JE_GELEGE := 3
const SCHLUPF_RUNDEN := 2       ## ganze Runden bis zum Schlüpfen
const KOKON_HP := 0.045         ## Anteil der Max-HP der Weberin
const SCHLUEPFLING := &"spinne"
const SCHLUEPFLING_STUFE := 2   ## so viele Stufen unter der Weberin (wie gerufene Begleiter)
const SCHLUEPFLING_HP := 0.145  ## Anteil der Max-HP der Weberin
const SCHLUEPFLING_SCHADEN := 10.0  ## Faktor auf den Schaden eines normalen Begleiters
const BEUTE_SCHLUEPFLINGE := 3  ## so viele je Kampf geben Beute und Erfahrung
const OHNE_ABLAUF := 9999       ## Züge, nach denen ein Kokon sich auflöste (nie)
const SIM_TREFFER := 0.75       ## Sim: Anteil der möglichen Treffer, mit dem die Party beim Brechen rechnet
## Ihre Zauber und die Aufladung, gedämpft: Kein Treffer ohne Krit fällt einen vollen Tank.
const ZAUBER_SCHADEN := {"Verfluchter Pilz": 0.37, "Hexenfeuer": 0.68, "Fluchblick": 0.3, "Bannfluch": 0.47}
const AUFLADUNG_SCHADEN := 0.38
const OHNE_ZAUBER := "Hexenschild"  ## kennt ihr Grundtyp, sie nicht: Mit Schild dauert der Kampf zu lange

var _naechstes_gelege := ERSTES_GELEGE
var _reife := {}         ## Kokon » ganze Runden bis zum Schlüpfen
var _gelegt_in := 0      ## Runde des letzten Geleges
var _geschluepft := 0
var _zerfall := false    ## gebrochen: Kokons zerfallen nach der laufenden Aktion


func skills(stufe: int) -> Array[Skill]:
	var eigene: Array[Skill] = []
	for skill in grund_skills(GrosseBosse.BOSSE[&"weberin"]["basis"], stufe, ZAUBER_SCHADEN):
		if String(skill.get_meta(&"fx_id", "")) != OHNE_ZAUBER:
			eigene.append(skill)
	return eigene


func kampfstart() -> void:
	boss.stand_max = STANDFESTIGKEIT
	boss.stand = STANDFESTIGKEIT
	boss.max_mp = roundi(boss.max_mp * MANA)
	boss.mp = boss.max_mp


func schaden_faktor(angreifer: Combatant, _ziel: Combatant, _geplant: bool) -> float:
	return AUFLADUNG_SCHADEN if angreifer == boss and kampf.aufladung_bricht_los else 1.0


func rundenbeginn() -> void:
	# Zerstörte Kokons abräumen: Ihre Felder nähmen den übrigen Gegnern Platz.
	for gegner in kampf.enemies.duplicate():
		if _ist_kokon(gegner) and not gegner.is_alive():
			_reife.erase(gegner)
			kampf.regel_gegner_weg(gegner)
	if _zerfall:
		_zerfallen()


func gegner_zug(handelnder: Combatant) -> bool:
	if handelnder == boss:
		return _legen()
	return _ist_kokon(handelnder)


func rundenende() -> void:
	if _zerfall:
		_zerfallen()
	for kokon: Combatant in _reife.keys():
		if kokon.is_alive() and not (_gelegt_in == kampf.round_number and int(_reife[kokon]) == SCHLUPF_RUNDEN):
			_reifen(kokon)


func nach_aktion(_handelnder: Combatant) -> void:
	if _zerfall:
		_zerfallen()


## Kommt mitten in einem Treffer; die Kokons fallen erst nach der ganzen Aktion.
func gebrochen(wer: Combatant) -> void:
	if wer == boss:
		_zerfall = true


func phase(_wer: Combatant, _nummer: int) -> int:
	return 0


func tod(wer: Combatant) -> bool:
	if wer == boss:
		_reife.clear()
		for gegner in kampf.enemies.duplicate():
			if _ist_kokon(gegner):
				kampf.regel_gegner_weg(gegner)
	else:
		_reife.erase(wer)
	return false


func anzeige(kaempfer: Combatant) -> Dictionary:
	if not kaempfer.is_alive() or not _reife.has(kaempfer):
		return {}
	var rest := int(_reife[kaempfer])
	return {"art": &"kokon", "wert": rest, "max": SCHLUPF_RUNDEN, "runden": rest, "warnung": rest <= 1}


## Reichen die Treffer bis zum Schlüpfen für den Bruch, geht alles auf die
## Weberin, sonst auf die Kokons, den ältesten und schwächsten zuerst.
func sim_ziel(_held: Combatant) -> Combatant:
	if kampf.taumelt(boss):
		return boss
	var kokon := _naechster_kokon()
	if kokon == null or not boss.is_alive():
		return kokon
	if boss.stand <= 0 or boss.stand <= _treffer_bis(kokon) * SIM_TREFFER:
		return boss
	return kokon


## Schwächungen gehören auf die Weberin, nicht auf einen Kokon.
func sim_schonen(held: Combatant) -> bool:
	return _ist_ziel_kokon(sim_ziel(held))


## Schlüpft er am Ende dieser Runde, wird nicht mehr gespart.
func sim_dringend(held: Combatant) -> bool:
	var ziel := sim_ziel(held)
	return _ist_ziel_kokon(ziel) and _runden_danach(ziel) == 0


func _ist_ziel_kokon(ziel: Combatant) -> bool:
	return ziel != null and _ist_kokon(ziel)


func _naechster_kokon() -> Combatant:
	var wahl: Combatant = null
	for kokon: Combatant in _reife:
		if not kokon.is_alive():
			continue
		if wahl == null or int(_reife[kokon]) < int(_reife[wahl]) \
				or (int(_reife[kokon]) == int(_reife[wahl]) and kokon.hp < wahl.hp):
			wahl = kokon
	return wahl


## Ganze Runden nach der laufenden, bis er schlüpft.
func _runden_danach(kokon: Combatant) -> int:
	return int(_reife[kokon]) - (0 if _gelegt_in == kampf.round_number else 1)


## So viele Treffer schaffen die Helden höchstens, bevor er schlüpft.
func _treffer_bis(kokon: Combatant) -> int:
	var summe := 0
	for held in kampf.regel_helden():
		var zuege := _runden_danach(kokon)
		if (held == kampf._am_zug or kampf._queue.has(held)) and not held.has_status(Enums.Status.EXHAUSTED):
			zuege += 1
		summe += zuege * held.weapon_hit_count()
	return summe


func _ist_kokon(wer: Combatant) -> bool:
	return wer.boss_figur == &"kokon"


## Legt so viele Kokons, wie auf die Bühne passen. Schlüpfen ersetzt den Kokon,
## braucht also keinen weiteren Platz. Ohne Platz oder gebrochen (Standfestigkeit
## 0) handelt sie wie üblich und versucht es in der nächsten Runde wieder.
func _legen() -> bool:
	if boss.stand <= 0 or kampf.round_number < _naechstes_gelege:
		return false
	var gelegt := 0
	for i in KOKONS_JE_GELEGE:
		var kokon := _kokon_bauen()
		_reife[kokon] = SCHLUPF_RUNDEN  # vorher: Die Anzeige liest es beim Erscheinen
		if not kampf.regel_gegner_dazu(kokon):
			_reife.erase(kokon)
			break
		gelegt += 1
		kampf._fx(&"beschwoerung", boss, kokon)
	if gelegt == 0:
		return false
	_gelegt_in = kampf.round_number
	_naechstes_gelege = _gelegt_in + GELEGE_ABSTAND
	if gelegt == 1:
		kampf.log_line.emit(Loc.pick("%s legt einen Kokon.", "%s lays a cocoon.") % boss.display_name)
	else:
		kampf.log_line.emit(Loc.pick("%s legt %d Kokons.", "%s lays %d cocoons.") % [boss.display_name, gelegt])
	return true


## Von Hand gebaut: keine Rüstung, keine Skills, keine Eigenheit. Grundtyp und
## Schwächen sind die des Schlüpflings.
func _kokon_bauen() -> Combatant:
	var kokon := Combatant.create(GrosseBosse.koerper_name(&"kokon"), StatBlock.new(), false)
	kokon.boss_figur = &"kokon"
	kokon.level = boss.level
	kokon.max_hp = maxi(1, roundi(boss.max_hp * KOKON_HP))
	kokon.hp = kokon.max_hp
	kokon.archetype_id = SCHLUEPFLING
	kokon.sprite = SpriteLib.enemy(SCHLUEPFLING)
	var archetyp := EnemyLibrary.get_archetype(SCHLUEPFLING)
	if archetyp != null:
		kokon.element_faktoren = archetyp.element_faktoren.duplicate()
	kokon.is_summon = true
	kokon.summon_turns_left = OHNE_ABLAUF
	kokon.loot_mult = 0.0
	kokon.xp_mult = 0.0
	return kokon


func _reifen(kokon: Combatant) -> void:
	var rest := int(_reife[kokon]) - 1
	_reife[kokon] = rest
	if rest <= 0:
		_schluepfen(kokon)


func _schluepfen(kokon: Combatant) -> void:
	_reife.erase(kokon)
	kampf.regel_gegner_weg(kokon)
	var archetyp := EnemyLibrary.get_archetype(SCHLUEPFLING)
	if archetyp == null:
		return
	var neu := EnemyFactory.build(archetyp, maxi(1, boss.level - SCHLUEPFLING_STUFE), kampf.rng, [], -1,
		Enums.Element.NONE, false)
	neu.max_hp = maxi(1, roundi(boss.max_hp * SCHLUEPFLING_HP))
	neu.hp = neu.max_hp
	EnemyFactory.daempfe_schaden(neu, SCHLUEPFLING_SCHADEN)
	_geschluepft += 1
	if _geschluepft > BEUTE_SCHLUEPFLINGE:
		neu.loot_mult = 0.0
		neu.xp_mult = 0.0
	if not kampf.regel_gegner_dazu(neu):
		return
	kampf._fx(&"beschwoerung", boss, neu)
	kampf.log_line.emit(Loc.pick("Aus dem Kokon schlüpft %s.", "%s hatches from the cocoon.") % neu.display_name)


func _zerfallen() -> void:
	_zerfall = false
	var anzahl := 0
	for kokon: Combatant in _reife:
		if kokon.is_alive():
			kokon.statuses.clear()
			kokon.hp = 0
			anzahl += 1
	_reife.clear()
	if anzahl > 0:
		kampf.log_line.emit(Loc.pick("Die Kokons zerfallen.", "The cocoons crumble."))
