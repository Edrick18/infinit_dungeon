extends BossRegel
## Kampfregel der Blinden Ahnin (GrosseBosse, Ebene 15), „Gezeiten“: Auf die
## Ebbe folgt die Flut, dann von vorn. In der Ebbe richtet jeder direkte Treffer
## mehr Schaden an, in der Flut weniger, auf beiden Seiten gleich. Standfestigkeit
## verliert sie nur in der Ebbe, dort doppelt: Wer in der Flut sammelt, verschenkt
## keinen Bruch. Für ihre Aufladung gelten die Gezeiten nicht.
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
const FLUT_SCHADEN := 0.75
const EBBE_STAND := 2      ## Faktor auf die Standfestigkeit, die ein Treffer nimmt
const FLUT_STAND := 0
## Ihre Aufladung bleibt der schwerste Schlag, liegt aber wie alle anderen unter den HP
## eines vollen Tanks mit seltener Ausrüstung auf Level 9 (ohne Krit).
const AUFLADUNG_SCHADEN := 1.4
## Prismenstrahl trifft über die Magieresistenz und damit den Tank am härtesten.
const STRAHL_SCHADEN := 0.8


## Die Skills des Grundtyps, nur der Prismenstrahl ist schwächer.
func skills(stufe: int) -> Array[Skill]:
	var basis: StringName = GrosseBosse.BOSSE[&"ahnin"]["basis"]
	var eigene: Array[Skill] = []
	var archetyp := EnemyLibrary.get_archetype(basis)
	if archetyp != null:
		eigene.append_array(archetyp.skill_pool)
	eigene.append_array(EnemyLibrary.kombos_fuer(basis, stufe))
	for i in eigene.size():
		if eigene[i].get_meta(&"fx_id", "") == "Prismenstrahl":
			eigene[i] = _abgeschwaecht(eigene[i], STRAHL_SCHADEN)
	return eigene


## Eine eigene Kopie: Skill und Klötze der Vorlage teilen sich alle Kämpfe.
static func _abgeschwaecht(vorlage: Skill, faktor: float) -> Skill:
	var skill := Skill.new()
	skill.display_name = vorlage.display_name
	skill.set_meta(&"fx_id", vorlage.get_meta(&"fx_id", ""))
	skill.blocks.assign(vorlage.blocks)
	var quelle: SkillBlock = vorlage.blocks[0].duplicate()
	quelle.schaden_faktor *= faktor
	skill.blocks[0] = quelle
	return skill


func kampfstart() -> void:
	_wechsel_melden(1)


func schaden_faktor(angreifer: Combatant, _ziel: Combatant, geplant: bool) -> float:
	if angreifer == boss and kampf.aufladung_bricht_los:
		return AUFLADUNG_SCHADEN
	return EBBE_SCHADEN if ist_ebbe(_runde(geplant)) else FLUT_SCHADEN


func stand_verlust(_angreifer: Combatant, _ziel: Combatant, menge: int) -> int:
	return menge * (EBBE_STAND if ist_ebbe(kampf.round_number) else FLUT_STAND)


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


## In der Flut sammeln, außer sie taumelt gerade: Dort kosten Treffer sie keine
## Standfestigkeit und richten weniger an.
func sim_zurueckhalten(held: Combatant) -> bool:
	var am_zug := kampf._am_zug == held
	if kampf.taumelt(boss) if am_zug else kampf.taumelt_geplant(boss):
		return false
	return not ist_ebbe(_runde(not am_zug))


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
		kampf.log_line.emit(Loc.pick("Ebbe: %d Runden lang richten alle direkten Treffer %d %% mehr Schaden an und nehmen ihr doppelt so viel Standfestigkeit.",
			"Ebb: for %d rounds all direct hits deal %d%% more damage and take twice as much poise from her.")
			% [EBBE_RUNDEN, roundi((EBBE_SCHADEN - 1.0) * 100.0)])
	else:
		kampf.log_line.emit(Loc.pick("Flut: %d Runden lang richten alle direkten Treffer %d %% weniger Schaden an und nehmen ihr keine Standfestigkeit.",
			"Flood: for %d rounds all direct hits deal %d%% less damage and take no poise from her.")
			% [FLUT_RUNDEN, roundi((1.0 - FLUT_SCHADEN) * 100.0)])
