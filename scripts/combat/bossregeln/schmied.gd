extends BossRegel
## Kampfregel des Kettenschmieds (GrosseBosse, Ebene 45), „Hitze“: Am Rundenende
## heizt ihn jeder Held auf, der ihn in seinem Zug direkt getroffen hat, jeder
## andere kühlt ihn ab. Je Hitze erleidet er mehr Schaden. Ist die Leiste voll,
## trifft ein Feuerausbruch alle Helden, und seine Standfestigkeit füllt sich:
## Die Party will ihn heiß halten, aber nicht überkochen lassen.
##
## Verrechnet wird nur am Rundenende. Während der Runde steht die Hitze fest: Die
## Schadensvorschau stimmt, die Zugfolge ist egal, und vor den Befehlen lässt
## sich ausrechnen, ob die Leiste voll wird (Hitze + 2 je Angreifer − 1 je
## anderem). Treffer außerhalb des eigenen Zugs (Konter), Beschwörungen und
## Schaden über Zeit zählen nicht.
##
## Bricht er, gibt es keinen Ausbruch. Die Hitze bleibt für das Taumeln stehen,
## danach ist sie leer.
##
## Der Ausbruch ist ein direkter Treffer (_deal_damage) und kein regel_schaden:
## So mindern ihn Verteidigen, Schwächung und Schutz wie jeden anderen Treffer.
## Rüstung und Magieresistenz zählen nicht, dafür die Feuerresistenz.
##
## Phasen wie üblich mit einem Begleiter: ein Ziel, das ihn nicht aufheizt.

const LEISTE := 9               ## vier Angreifer füllen sie aus dem Kalten noch nicht
const HITZE_TREFFER := 2        ## je Held, der ihn getroffen hat
const HITZE_RUHE := 1           ## … und so viel weniger je anderem lebenden Helden
const SCHADEN_JE_HITZE := 0.10  ## auf direkten Schaden der Party an ihm
const AUSBRUCH_HP := 0.35       ## Anteil der Max-HP jedes Helden
const STANDFESTIGKEIT := 15     ## statt Battle.STAND_PUNKTE
## Kein Treffer ohne Krit fällt einen vollen Tank, auch nicht in Phase 3.
const GLUTFAUST_SCHADEN := 0.65
const AUFLADUNG_SCHADEN := 0.76
## Trifft alle, den Tank nur schwach: So wird der Kampf härter ohne höhere Einzeltreffer.
const LAVASTROM_SCHADEN := 3.5

var _hitze := 0
var _treffer: Array[Combatant] = []  ## Helden, die ihn in dieser Runde in ihrem Zug getroffen haben


## Seine Skills: Die Glutfaust ist schwächer, der Lavastrom stärker. Das Aschebeben
## gehört nicht dazu.
func skills(stufe: int) -> Array[Skill]:
	return grund_skills(GrosseBosse.BOSSE[&"schmied"]["basis"], stufe,
			{"Glutfaust": GLUTFAUST_SCHADEN, "Lavastrom": LAVASTROM_SCHADEN}) \
		.filter(func(skill: Skill) -> bool: return skill.get_meta(&"fx_id", "") != "Aschebeben")


func kampfstart() -> void:
	boss.stand_max = STANDFESTIGKEIT
	boss.stand = STANDFESTIGKEIT


func rundenbeginn() -> void:
	_treffer.clear()


func schaden_faktor(angreifer: Combatant, ziel: Combatant, _geplant: bool) -> float:
	if angreifer == boss:
		return AUFLADUNG_SCHADEN if kampf.aufladung_bricht_los else 1.0
	return 1.0 + SCHADEN_JE_HITZE * _hitze if ziel == boss and angreifer.is_player else 1.0


func nach_treffer(angreifer: Combatant, ziel: Combatant, schaden: int) -> void:
	if ziel == boss and schaden > 0 and angreifer.is_player and not angreifer.is_summon \
			and angreifer == kampf._am_zug and not _treffer.has(angreifer):
		_treffer.append(angreifer)


func rundenende() -> void:
	if not boss.is_alive():
		return
	if kampf.taumelt(boss):
		_setzen(0)
		return
	var neu := _hitze + HITZE_TREFFER * _treffer.size()
	for held in kampf.regel_helden():
		if not _treffer.has(held):
			neu -= HITZE_RUHE
	_setzen(neu)
	if _hitze >= LEISTE and boss.stand > 0:
		_ausbruch()


func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive():
		return {}
	return {"art": &"hitze", "wert": _hitze, "max": LEISTE, "runden": 0, "warnung": _hitze + HITZE_TREFFER >= LEISTE}


func _setzen(neu: int) -> void:
	neu = clampi(neu, 0, LEISTE)
	if neu != _hitze:
		kampf.log_line.emit(Loc.pick("%s: Hitze %d » %d von %d.", "%s: heat %d » %d of %d.")
			% [boss.display_name, _hitze, neu, LEISTE])
	_hitze = neu


func _ausbruch() -> void:
	_hitze = 0
	boss.stand = boss.stand_max
	kampf.log_line.emit(Loc.pick("%s entlädt seine Hitze in einem Feuerausbruch! Seine Standfestigkeit ist wieder voll.",
		"%s releases his heat in a fire eruption! His poise is full again.") % boss.display_name)
	kampf._fx(&"entfesselt", boss, boss)
	# Nie kritisch: Die Party soll vorher ausrechnen können, was er kostet. Mit
	# den Phasen wächst er wie jeder seiner Treffer.
	var krit := kampf.crit_enabled
	kampf.crit_enabled = false
	for held in kampf.regel_helden():
		var opfer := kampf._apply_protection(held)
		if opfer == null or not opfer.is_alive():
			continue
		var roh := held.max_hp * AUSBRUCH_HP * (1.0 - opfer.element_resist(Enums.Element.FIRE) / 100.0) \
			* opfer.element_status_faktor(Enums.Element.FIRE)
		kampf._fx(&"element", boss, opfer, {"element": Enums.Element.FIRE, "faktor": 1.0})
		var schaden := kampf._deal_damage(boss, opfer, roh, Enums.DamageAxis.ELEMENTAL)
		kampf.log_line.emit(Loc.pick("» %d Feuerschaden an %s.", "» %d fire damage to %s.") % [schaden, opfer.display_name])
		if not opfer.is_alive():
			kampf.log_line.emit(Loc.pick("%s wurde besiegt!", "%s was defeated!") % opfer.display_name)
		if not boss.is_alive():
			break  # an der Vergeltung eines Helden gefallen
	kampf.crit_enabled = krit
	kampf._check_battle_end()


# --- Balance-Sim ------------------------------------------------------------------

## Im Taumeln der Schmied. Wer ihn gerade nicht treffen soll, nimmt einen Begleiter.
func sim_ziel(held: Combatant) -> Combatant:
	if not boss.is_alive():
		return null
	if kampf.taumelt(boss):
		return boss
	if kampf._am_zug == held and not _sim_darf_treffen(held):
		for gegner in kampf._living(kampf.enemies):
			if gegner != boss:
				return gegner
	return null


func sim_zurueckhalten(held: Combatant) -> bool:
	return boss.is_alive() and not kampf.taumelt(boss) and not _sim_darf_treffen(held) and sim_ziel(held) == null


## Rechnet wie ein Mensch vor den Befehlen: Wie viele der übrigen Helden dürfen ihn
## noch treffen, ohne dass die Leiste voll wird? Die mit dem stärksten Hieb (samt
## Konzentration) zuerst. Reichen die Treffer zum Brechen, schlagen alle zu.
func _sim_darf_treffen(held: Combatant) -> bool:
	if boss.stand <= 0:
		return true
	var uebrig: Array[Combatant] = [held]
	for wer in kampf._queue:
		if wer != held and wer.is_player and not wer.is_summon and wer.is_alive():
			uebrig.append(wer)
	var treffer := 0
	for wer in uebrig:
		treffer += wer.weapon_hit_count()
	if treffer >= boss.stand:
		return true
	var ruhende := 0
	for wer in kampf.regel_helden():
		ruhende += 0 if wer in _treffer else 1
	# Hitze am Rundenende, wenn keiner der übrigen trifft; jeder Treffer mehr hebt sie um beide Werte.
	var platz := LEISTE - 1 - (_hitze + HITZE_TREFFER * _treffer.size() - HITZE_RUHE * ruhende)
	var vor_mir := 0
	for wer in uebrig:
		vor_mir += 1 if wer != held and _sim_wucht(wer) > _sim_wucht(held) else 0
	return (vor_mir + 1) * (HITZE_TREFFER + HITZE_RUHE) <= platz


static func _sim_wucht(held: Combatant) -> float:
	return maxf(held.weapon_damage() + held.stat(&"strength"), held.spell_damage() + held.stat(&"intelligence")) \
		* (1.0 + int(held.get_status(Enums.Status.FOCUS).get("potency", 0)) / 100.0)
