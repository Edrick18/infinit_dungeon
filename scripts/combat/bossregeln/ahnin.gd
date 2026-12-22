extends BossRegel
## Kampfregel der Blinden Ahnin (GrosseBosse, Ebene 15), „Gezeiten“: Auf die
## Ebbe folgt die Flut, dann von vorn. In der Ebbe richtet jeder direkte Treffer
## mehr Schaden an, in der Flut weniger, auf beiden Seiten gleich.
##
## Der Zustand folgt allein aus der Rundennummer. Zwischen zwei Runden zeigen
## Vorschau und Anzeige deshalb schon die kommende Runde (wie
## Battle.taumelt_geplant).
##
## Keine Begleiter in den Phasen: Der Kampf lebt davon, in der Flut Kraft zu
## sammeln und in der Ebbe zuzuschlagen. Begleiter gäben auch der Flut immer
## ein Ziel und machten den Takt belanglos.

const EBBE_RUNDEN := 2     ## zuerst, ab Runde 1
const FLUT_RUNDEN := 2
const EBBE_SCHADEN := 1.3  ## Faktor auf direkten Schaden, beide Seiten
const FLUT_SCHADEN := 0.7


func kampfstart() -> void:
	_wechsel_melden(1)


func schaden_faktor(_angreifer: Combatant, _ziel: Combatant, geplant: bool) -> float:
	return EBBE_SCHADEN if ist_ebbe(_runde(geplant)) else FLUT_SCHADEN


func phase(_wer: Combatant, _nummer: int) -> int:
	return 0


## Schon am Ende der Vorrunde: So steht der Wechsel vor den Befehlen im Log.
func rundenende() -> void:
	var naechste := kampf.round_number + 1
	if ist_ebbe(naechste) != ist_ebbe(kampf.round_number):
		_wechsel_melden(naechste)


func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive():
		return {}
	var runde := _runde(true)
	return {"art": &"ebbe" if ist_ebbe(runde) else &"flut", "wert": 0, "max": 0,
		"runden": noch_runden(runde), "warnung": false}


## In der letzten Runde der Flut sammeln, außer sie taumelt gerade. Davor
## zuschlagen: Die Treffer der Flut kosten sie Standfestigkeit wie sonst auch.
func sim_zurueckhalten(held: Combatant) -> bool:
	var am_zug := kampf._am_zug == held
	if kampf.taumelt(boss) if am_zug else kampf.taumelt_geplant(boss):
		return false
	var runde := _runde(not am_zug)
	return not ist_ebbe(runde) and noch_runden(runde) == 1


static func ist_ebbe(runde: int) -> bool:
	return _stelle(runde) < EBBE_RUNDEN


## So viele Runden hält der Zustand noch, diese eingerechnet.
static func noch_runden(runde: int) -> int:
	var stelle := _stelle(runde)
	return EBBE_RUNDEN - stelle if stelle < EBBE_RUNDEN else EBBE_RUNDEN + FLUT_RUNDEN - stelle


## Stelle der Runde (ab 1) im Kreislauf, ab 0.
static func _stelle(runde: int) -> int:
	return (maxi(1, runde) - 1) % (EBBE_RUNDEN + FLUT_RUNDEN)


## Laufende Runde; geplant und zwischen zwei Runden die kommende.
func _runde(geplant: bool) -> int:
	var zwischen := kampf._queue.is_empty() and kampf._am_zug == null
	return kampf.round_number + 1 if geplant and zwischen else kampf.round_number


func _wechsel_melden(runde: int) -> void:
	if ist_ebbe(runde):
		kampf.log_line.emit(Loc.pick("Ebbe: Das Wasser zieht sich zurück. %d Runden lang richten alle %d %% mehr Schaden an.",
			"Ebb: the water recedes. For %d rounds everyone deals %d%% more damage.")
			% [EBBE_RUNDEN, roundi((EBBE_SCHADEN - 1.0) * 100.0)])
	else:
		kampf.log_line.emit(Loc.pick("Flut: Das Wasser steigt. %d Runden lang richten alle %d %% weniger Schaden an.",
			"Flood: the water rises. For %d rounds everyone deals %d%% less damage.")
			% [FLUT_RUNDEN, roundi((1.0 - FLUT_SCHADEN) * 100.0)])
