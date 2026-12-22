extends BossRegel
## Kampfregel des Schlundwurms (GrosseBosse, Ebene 60), „Im Rachen“: In jeder
## Phase verschluckt er einen Helden. Den erreicht kein Gegner, er handelt
## weiter, verliert je eigenem Zug HP und nimmt dem Wurm doppelt
## Standfestigkeit. Frei kommt er durch Brechen, nach RUNDEN ganzen Runden, mit
## dem Tod des Wurms oder sobald er der letzte lebende Held ist.
##
## Höchstens einer steckt im Rachen. Beim Phasenwechsel verschluckt der Wurm
## sofort. Ist das Maul da noch voll oder der Wurm gebrochen, holt er es in
## seinem nächsten freien Zug nach; das kostet ihn dann den Zug (wie immer in
## Phase 1). So steht es vor der nächsten Befehlsphase fest.
##
## Für die Sim bleibt es bei den Vorgaben der Grundklasse: Der Wurm hat keine
## Begleiter, und Zuschlagen befreit den Verschluckten.

const ERSTES_AB_RUNDE := 2     ## in Phase 1 frühestens in dieser Runde
const RUNDEN := 3              ## ganze Runden im Rachen, die des Verschluckens zählt nicht
const SCHADEN_JE_ZUG := 0.08   ## Anteil der Max-HP je eigenem Zugbeginn
const STAND_FAKTOR := 2        ## so viel Standfestigkeit nimmt ein Treffer des Verschluckten

var _verschluckt: Combatant = null
var _runden := 0        ## so viele ganze Runden steckt er noch drin
var _seit_runde := 0    ## Runde, in der er verschluckt wurde
var _letzte_phase := 0  ## Phase des letzten Verschluckens, je Phase nur eins


func zug_beginn(kaempfer: Combatant) -> void:
	if _verschluckt == null:
		return
	if kaempfer == boss:
		_schutz_abstreifen()
	elif kaempfer == _verschluckt:
		var schaden := kampf.regel_schaden(kaempfer,
			maxi(1, roundi(kaempfer.max_hp * SCHADEN_JE_ZUG)), Enums.Element.POISON)
		if schaden > 0:
			kampf.log_line.emit(Loc.pick("%s verliert im Rachen %d HP.", "%s loses %d HP in the maw.")
				% [kaempfer.display_name, schaden])


func gegner_zug(handelnder: Combatant) -> bool:
	if handelnder != boss or not _faellig():
		return false
	_verschlucken()
	return true


## Ohne Begleiter: Sie stünden zwischen der Party und dem Brechen, das den
## Verschluckten befreit.
func phase(wer: Combatant, _nummer: int) -> int:
	if wer == boss and _faellig():
		_verschlucken()
	return 0


func stand_verlust(angreifer: Combatant, ziel: Combatant, menge: int) -> int:
	return menge * STAND_FAKTOR if ziel == boss and angreifer == _verschluckt else menge


func gebrochen(wer: Combatant) -> void:
	if wer == boss:
		_freigeben(Loc.pick("%s kommt aus dem Rachen frei.", "%s gets out of the maw."))


func tod(wer: Combatant) -> bool:
	if wer == _verschluckt:
		_freigeben(Loc.pick("%s wird leblos ausgespuckt.", "%s is spat out, lifeless."))
	elif wer == boss:
		_freigeben(Loc.pick("%s kommt aus dem Rachen frei.", "%s gets out of the maw."))
	elif kampf.regel_helden().size() <= 1:
		_freigeben(Loc.pick("%s wird ausgespuckt.", "%s is spat out."))
	return false


func rundenende() -> void:
	if _verschluckt == null or kampf.round_number <= _seit_runde:
		return
	_runden -= 1
	if _runden <= 0:
		_freigeben(Loc.pick("%s wird ausgespuckt.", "%s is spat out."))


func angreifbar(held: Combatant) -> bool:
	return held != _verschluckt


func anzeige(kaempfer: Combatant) -> Dictionary:
	if _verschluckt == null:
		return {}
	if kaempfer == boss:
		return {"art": &"rachen_boss", "wert": 0, "max": 0, "runden": _runden, "warnung": false}
	if kaempfer == _verschluckt:
		return {"art": &"rachen_held", "wert": 0, "max": 0, "runden": _runden, "warnung": true}
	return {}


## Steht ein Verschlucken an, und geht es gerade? Gebrochen (Standfestigkeit 0,
## auch im Taumeln) und mit vollem Maul nicht, und nie der letzte Held.
func _faellig() -> bool:
	if boss.boss_phase <= _letzte_phase or _verschluckt != null:
		return false
	if boss.boss_phase == 1 and kampf.round_number < ERSTES_AB_RUNDE:
		return false
	return boss.is_alive() and boss.stand > 0 and kampf.regel_helden().size() >= 2


func _verschlucken() -> void:
	var helden := kampf.regel_helden()
	_verschluckt = helden[kampf.rng.randi_range(0, helden.size() - 1)]
	_runden = RUNDEN
	_seit_runde = kampf.round_number
	_letzte_phase = boss.boss_phase
	kampf._fx(&"waffe", boss, _verschluckt, {"fern": false})
	kampf.log_line.emit(Loc.pick("%s verschluckt %s! Im Rachen erreicht den Helden kein Gegner, jeder eigene Zug kostet %d %% HP, und seine Treffer nehmen doppelt Standfestigkeit.",
		"%s swallows %s! No enemy can reach the hero in the maw, every own turn costs %d%% HP, and the hero's hits take double poise.")
		% [boss.display_name, _verschluckt.display_name, roundi(SCHADEN_JE_ZUG * 100.0)])
	_schutz_abstreifen()


## text enthält den Namen des Helden als %s.
func _freigeben(text: String) -> void:
	if _verschluckt == null:
		return
	kampf.log_line.emit(text % _verschluckt.display_name)
	_verschluckt = null
	_runden = 0


## Aus dem Rachen fängt niemand Angriffe für andere ab: Schutzwall und Deckung
## des Verschluckten enden, bevor der Wurm handelt. Das genügt, weil er der
## einzige Gegner ist.
func _schutz_abstreifen() -> void:
	var weg := false
	var wall := _verschluckt.get_status(Enums.Status.PROTECT)
	if not wall.is_empty():
		_verschluckt.statuses.erase(wall)
		weg = true
	for held in kampf.players:
		var deckung := held.get_status(Enums.Status.DECKUNG)
		if not deckung.is_empty() and deckung.get("beschuetzer") == _verschluckt:
			held.statuses.erase(deckung)
			weg = true
	if weg:
		kampf.log_line.emit(Loc.pick("%s kann im Rachen niemanden schützen.", "%s cannot protect anyone from inside the maw.")
			% _verschluckt.display_name)
