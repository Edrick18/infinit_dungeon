extends BossRegel
## Kampfregel des Kettenschmieds (GrosseBosse, Ebene 45), „Hitze“: Treffer der
## Helden heizen ihn auf, am Rundenende kühlt er ab. Ist die Leiste voll, ist
## sein nächster eigener Zug ein Feuerausbruch auf alle Helden. Brechen leert sie
## und verhindert den Ausbruch.
##
## Er handelt fast immer als Letzter, der Ausbruch fällt also meist noch in die
## Runde, in der die Leiste voll wurde. Vorhersehbar ist er trotzdem: Die Leiste
## steht vor den Befehlen da, und mehr als HITZE_JE_AKTION je Held kommt nicht
## dazu. Kommt er nicht zum Zug (betäubt, Entfesselung), bleibt sie voll.
##
## Der Ausbruch ist ein direkter Treffer (_deal_damage) und kein
## regel_schaden: So mindern ihn Verteidigen, Schwächung und Schutz genau wie
## jeden anderen Treffer. Rüstung und Magieresistenz zählen nicht, dafür die
## Feuerresistenz.
##
## Phasen wie üblich mit einem Begleiter: ein Ziel, das ihn nicht aufheizt.

const LEISTE_GRUND := 4
const LEISTE_JE_HELD := 4      ## je lebendem Helden, ohne Beschwörungen
const HITZE_JE_AKTION := 2     ## 1 je Treffer, höchstens so viel je Aktion
const ABKUEHLUNG := 3          ## je Rundenende, höchstens
const ABKUEHLUNG_JE_HELD := 1  ## … und höchstens so viel je Held: einer allein käme sonst nie an die volle Leiste
const WARNUNG_AB := 0.75       ## Teil der Leiste
const AUSBRUCH_HP := 0.22      ## Anteil der Max-HP jedes Helden
const SIM_BRECHEN_AB := 2      ## Sim: bei so wenig Standfestigkeit lieber brechen als warten

var _hitze := 0
var _leiste := LEISTE_GRUND
var _aktion := -1   ## Battle._zug_serial der letzten Aktion, die ihn getroffen hat
var _treffer := 0   ## davon gezählte Treffer


func kampfstart() -> void:
	_leiste_anpassen()


func nach_treffer(angreifer: Combatant, ziel: Combatant, schaden: int) -> void:
	if ziel != boss or schaden <= 0 or not angreifer.is_player or angreifer.is_summon:
		return
	# Gebrochen und im Taumeln heizt nichts: Das Fenster gehört der Party.
	if not boss.is_alive() or boss.stand <= 0 or _voll():
		return
	if _aktion != kampf._zug_serial:
		_aktion = kampf._zug_serial
		_treffer = 0
	if _treffer >= HITZE_JE_AKTION:
		return
	_treffer += 1
	_hitze += 1
	if _voll():
		kampf.log_line.emit(Loc.pick("Die Hitze von %s ist voll.", "The heat of %s is full.") % boss.display_name)


func gegner_zug(handelnder: Combatant) -> bool:
	if handelnder != boss or not _voll():
		return false
	_ausbruch()
	return true


func gebrochen(wer: Combatant) -> void:
	if wer != boss or _hitze <= 0:
		return
	_hitze = 0
	kampf.log_line.emit(Loc.pick("%s verliert alle Hitze.", "%s loses all heat.") % boss.display_name)


func tod(_wer: Combatant) -> bool:
	_leiste_anpassen()
	return false


## Auch nach einer Wiederbelebung.
func nach_aktion(_handelnder: Combatant) -> void:
	_leiste_anpassen()


func rundenende() -> void:
	if not _voll():
		_hitze = maxi(0, _hitze - mini(ABKUEHLUNG, ABKUEHLUNG_JE_HELD * kampf.regel_helden().size()))


func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive():
		return {}
	return {"art": &"hitze", "wert": _hitze, "max": _leiste, "runden": 0,
		"warnung": _hitze >= WARNUNG_AB * _leiste}


## Im Taumeln der Schmied, kurz vor der vollen Leiste lieber ein Begleiter.
func sim_ziel(_held: Combatant) -> Combatant:
	if not boss.is_alive():
		return null
	if kampf.taumelt(boss):
		return boss
	if _sim_knapp():
		for gegner in kampf._living(kampf.enemies):
			if gegner != boss:
				return gegner
	return null


## Bei voller Leiste den Ausbruch abwarten, kurz davor nur zuschlagen, wenn ein
## anderes Ziel da ist.
func sim_zurueckhalten(held: Combatant) -> bool:
	return _sim_knapp() and (_voll() or sim_ziel(held) == null)


## Machte die nächste Aktion die Leiste voll, ohne ihn wohl zu brechen?
func _sim_knapp() -> bool:
	return boss.is_alive() and boss.stand > SIM_BRECHEN_AB and _hitze + HITZE_JE_AKTION >= _leiste


func _voll() -> bool:
	return _hitze >= _leiste


## Fällt ein Held oder steht einer wieder auf, wächst die Hitze im selben
## Verhältnis mit: Ein Tod allein löst nie einen Ausbruch aus.
func _leiste_anpassen() -> void:
	var neu := LEISTE_GRUND + LEISTE_JE_HELD * kampf.regel_helden().size()
	if neu == _leiste:
		return
	@warning_ignore("integer_division")
	_hitze = _hitze * neu / _leiste
	_leiste = neu


func _ausbruch() -> void:
	_hitze = 0
	kampf.log_line.emit(Loc.pick("%s entlädt seine Hitze in einem Feuerausbruch!", "%s releases his heat in a fire eruption!")
		% boss.display_name)
	kampf._fx(&"entfesselt", boss, boss)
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
	kampf._check_battle_end()
