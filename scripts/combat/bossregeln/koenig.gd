extends BossRegel
## Kampfregel des Leeren Königs (GrosseBosse, Ebene 30), „Hofstaat“: Solange ein
## Diener lebt, nehmen ihm Treffer keine Standfestigkeit. Jeder gefallene Diener
## senkt sie um STAND_JE_DIENER, beim dritten bricht er. In Phase 2 und 3 ruft
## er je einen neuen Diener.
##
## Diener sind normale Gegner mit Beute, erkannt an ihrer Gestalt: Die Gruppe
## baut eine andere Instanz dieser Klasse (EnemyFactory) als der Kampf. Fällt ein
## Diener, während der König gebrochen ist, ist nichts zu nehmen; danach steht er
## wieder mit voller Leiste.

const DIENER := 3             ## zu Kampfbeginn, und so viele Tode brechen ihn
const DIENER_ART := &"skelett"
const DIENER_GESTALT := &"diener"
const DIENER_STUFE := -2      ## Stufe gegenüber dem König
const DIENER_HP := 3.5        ## Faktor auf die HP eines normalen Begleiters
const DIENER_SCHADEN := 9.0   ## Faktor auf seinen Schaden: Von ihnen kommt mehr als die Hälfte des Schadens
const STAND_JE_DIENER := 4
## Seine Zauber und die Aufladung, gedämpft: Kein Treffer ohne Krit fällt einen vollen Tank.
## Mit `schaden` aus der Tabelle steigen auch seine MP-Kosten: Ab 7 reicht sein Mana
## für Lebensentzug nicht mehr, ab 8 zaubert er gar nicht.
const ZAUBER_SCHADEN := {"Schattenlanze": 0.38, "Lebensentzug": 0.38}
const AUFLADUNG_SCHADEN := 0.38

var _gefallen := 0
var _grund_gemeldet := false


func skills(stufe: int) -> Array[Skill]:
	return grund_skills(GrosseBosse.BOSSE[&"koenig"]["basis"], stufe, ZAUBER_SCHADEN)


func schaden_faktor(angreifer: Combatant, _ziel: Combatant, _geplant: bool) -> float:
	return AUFLADUNG_SCHADEN if angreifer == boss and kampf.aufladung_bricht_los else 1.0


func mitkaempfer(_boss: Combatant, stufe: int, rng: RandomNumberGenerator) -> Array[Combatant]:
	var liste: Array[Combatant] = []
	for i in DIENER:
		var diener := _diener_bauen(stufe, rng)
		if diener != null:
			liste.append(diener)
	return liste


func stand_verlust(_angreifer: Combatant, ziel: Combatant, menge: int) -> int:
	if ziel != boss or _lebende_diener().is_empty():
		return menge
	if not _grund_gemeldet:
		_grund_gemeldet = true
		kampf.log_line.emit(Loc.pick("%s verliert durch Treffer keine Standfestigkeit, solange ein Diener lebt.",
			"%s loses no poise from hits while a servant lives.") % boss.display_name)
	return 0


func tod(wer: Combatant) -> bool:
	if wer.boss_figur != DIENER_GESTALT:
		return false
	_gefallen += 1
	if not boss.is_alive() or boss.stand <= 0:
		return false
	# Der dritte nimmt den ganzen Rest, wie die Leiste auch eingestellt ist.
	var verlust := boss.stand if _gefallen == DIENER else mini(STAND_JE_DIENER, boss.stand)
	kampf.log_line.emit(Loc.pick("Ein Diener ist gefallen: %s verliert %d Standfestigkeit.",
		"A servant has fallen: %s loses %d poise.") % [boss.display_name, verlust])
	kampf.stand_senken(boss, verlust)
	return false


## Statt eines üblichen Begleiters ein Diener. Bei voller Bühne kommt keiner.
func phase(wer: Combatant, _nummer: int) -> int:
	if wer == boss:
		var neu := _diener_bauen(boss.level, kampf.rng)
		if kampf.regel_gegner_dazu(neu, true):
			kampf.log_line.emit(Loc.pick("%s ruft %s herbei!", "%s summons %s!")
				% [boss.display_name, neu.display_name])
	return 0


## Mit dem Diener einer Phase können es mehr als DIENER sein.
func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive():
		return {}
	var leben := _lebende_diener().size()
	return {"art": &"hofstaat", "wert": leben, "max": maxi(DIENER, leben), "runden": 0, "warnung": false}


## Im Taumeln der König, sonst der schwächste Diener.
func sim_ziel(_held: Combatant) -> Combatant:
	if boss.is_alive() and kampf.taumelt(boss):
		return boss
	var ziel: Combatant = null
	for diener in _lebende_diener():
		if ziel == null or diener.hp < ziel.hp:
			ziel = diener
	return ziel


func sim_stand(_angreifer: Combatant, ziel: Combatant, menge: int) -> int:
	return 0 if ziel == boss and sim_leiste_fest() else menge


func sim_leiste_fest() -> bool:
	return not _lebende_diener().is_empty()


func _lebende_diener() -> Array[Combatant]:
	var liste: Array[Combatant] = []
	for gegner in kampf.enemies:
		if gegner.boss_figur == DIENER_GESTALT and gegner.is_alive():
			liste.append(gegner)
	return liste


## stufe: Stufe des Königs. null, wenn es den Grundtyp nicht gibt.
func _diener_bauen(stufe: int, rng: RandomNumberGenerator) -> Combatant:
	var art := EnemyLibrary.get_archetype(DIENER_ART)
	if art == null:
		return null
	var diener := EnemyFactory.build(art, maxi(1, stufe + DIENER_STUFE), rng, [], -1, Enums.Element.NONE, false)
	diener.display_name = GrosseBosse.koerper_name(DIENER_GESTALT)
	diener.boss_figur = DIENER_GESTALT
	diener.eigenheit = &""  # ohne die Wiederkehr der Skelette: gefallen ist gefallen
	diener.max_hp = maxi(1, roundi(diener.max_hp * DIENER_HP))
	diener.hp = diener.max_hp
	EnemyFactory.daempfe_schaden(diener, DIENER_SCHADEN)
	return diener
