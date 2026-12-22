extends BossRegel
## Kampfregel des Glockenwächters (GrosseBosse, Ebene 75), „Glockenschlag“:
## Jeder Zugbeginn, an dem er weder aussetzt noch gebrochen ist, ist ein Schlag.
## Ab der Runde nach dem vierten handelt er zweimal je Runde, bis er gebrochen
## wird; das setzt die Schläge auf null.
##
## Phasen wie üblich mit einem Begleiter: Treffer auf ihn fehlen beim Brechen,
## die Party muss also wählen. Ohne Begleiter gingen alle Treffer ohnehin auf
## den Wächter.

const SCHLAEGE_MAX := 4    ## so viele zählen, ab hier handelt er zweimal je Runde
const SIM_BRECHEN_AB := 2  ## Sim: ab so vielen Schlägen gehen alle auf den Wächter

var _schlaege := 0
var _zusatz_steht := false  ## diese Runde begann mit einem zweiten Zug am Ende der Zugfolge


func zug_beginn(kaempfer: Combatant) -> void:
	if kaempfer != boss:
		return
	# Betäubt, eingefroren oder taumelnd (Battle._process_turn_start). Er setzt
	# die ganze Runde aus: Die Betäubung ist nach diesem Zugbeginn abgelaufen
	# und hielte den zweiten Zug nicht mehr auf.
	if boss.get_meta(&"setzt_aus", false):
		_zusatz_streichen()
		return
	if boss.stand <= 0 or _schlaege >= SCHLAEGE_MAX:
		return
	_schlaege += 1
	kampf._fx(&"status", boss, boss, {"status": Enums.Status.ATK_UP})
	var zeile := Loc.pick("Die Glocke schlägt: %d von %d.", "The bell tolls: %d of %d.") % [_schlaege, SCHLAEGE_MAX]
	if _schlaege >= SCHLAEGE_MAX:
		zeile += Loc.pick(" Ab der nächsten Runde handelt %s zweimal je Runde.",
			" From the next round on, %s acts twice per round.") % boss.display_name
	kampf.log_line.emit(zeile)


## Handelt er diese Runde noch einmal, lädt er im ersten Zug nicht auf: Sonst
## entfesselte er im zweiten, ohne dass die Party dazwischen Befehle gibt.
## Gleich danach zählt battle.gd einen Zug herunter und lüde bei 0 auf.
func gegner_zug(handelnder: Combatant) -> bool:
	if handelnder == boss and _zusatz_steht and kampf._queue.has(boss):
		boss.charge_cooldown = maxi(boss.charge_cooldown, 2)
	return false


func zusatzzuege(geplant: bool) -> Array[Combatant]:
	var zuege: Array[Combatant] = []
	if _schlaege >= SCHLAEGE_MAX and boss.is_alive():
		zuege.append(boss)
	if not geplant:
		_zusatz_steht = not zuege.is_empty()
	return zuege


func gebrochen(wer: Combatant) -> void:
	if wer != boss:
		return
	if _schlaege > 0:
		_schlaege = 0
		kampf.log_line.emit(Loc.pick("Die Glocke verstummt, die Schläge beginnen wieder bei null.",
			"The bell falls silent, the tolls start again from zero."))
	_zusatz_streichen()


func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive():
		return {}
	return {"art": &"schlag", "wert": _schlaege, "max": SCHLAEGE_MAX, "runden": 0,
		"warnung": _schlaege >= SCHLAEGE_MAX}


## Zuschlagen, solange er taumelt, und brechen, bevor der vierte Schlag fällt.
## Davor freie Wahl, auch auf Begleiter.
func sim_ziel(_held: Combatant) -> Combatant:
	if boss.is_alive() and (kampf.taumelt(boss) or _schlaege >= SIM_BRECHEN_AB):
		return boss
	return null


## Nimmt den zweiten Zug dieser Runde aus der Zugfolge, falls er noch aussteht.
## Er steht immer hinter dem ersten (Battle._start_new_round).
func _zusatz_streichen() -> void:
	if not _zusatz_steht:
		return
	_zusatz_steht = false
	var stelle := kampf._queue.rfind(boss)
	if stelle >= 0:
		kampf._queue.remove_at(stelle)
