extends BossRegel
## Kampfregel des Schlundwurms (GrosseBosse, Ebene 60), „Im Rachen“: Ist sein
## Maul leer, verschluckt er in seinem Zug einen Helden. Den erreicht kein
## Gegner, er handelt weiter und nimmt dem Wurm doppelt Standfestigkeit, verliert
## aber ab der nächsten Runde zu Beginn jedes eigenen Zugs HP, jedes Mal mehr.
## Frei kommt er durch Brechen, nach RUNDEN ganzen Runden, mit dem Tod des Wurms
## oder sobald er der letzte lebende Held ist.
##
## Bricht der Verschluckte ihn selbst (Bruch von innen), richten direkte Treffer
## im Taumeln TAUMEL_FAKTOR-mal so viel an. Die Party entscheidet also in jeder
## Runde mit vollem Maul, wer den letzten Punkt Standfestigkeit nimmt: von außen
## brechen und ihn befreien oder sich zurückhalten und ihm den Schlag lassen.
##
## Höchstens einer steckt im Rachen, nie zweimal hintereinander derselbe. Das
## Verschlucken kostet den Wurm keinen Zug. Gebrochen, im Taumeln, beim
## Entfesseln seiner Aufladung und in der Runde, in der jemand frei kam,
## verschluckt er nicht. So steht vor jeder
## Befehlsphase fest, wer drin ist.
##
## Sim: Wer die Regel kennt, lässt dem Verschluckten den letzten Schlag, wenn er
## ihn in dieser oder der nächsten Runde führen kann (sim_*).

const ERSTES_AB_RUNDE := 2       ## frühestens in dieser Runde
const RUNDEN := 3                ## ganze Runden im Rachen, die des Verschluckens zählt nicht
const SCHADEN_ANFANG := 0.15     ## Anteil der Max-HP beim ersten Verlust im Rachen
const SCHADEN_MEHR := 0.10       ## … bei jedem weiteren so viel mehr
const STAND_FAKTOR := 2          ## so viel Standfestigkeit nimmt ein Treffer des Verschluckten
const TAUMEL_FAKTOR := 5.0 / 3.0 ## Bruch von innen: fünf- statt dreifacher Schaden im Taumeln
## Gedämpft, damit kein Treffer ohne Krit einen vollen Tank fällt. „Trollzorn“
## wächst mit seinen fehlenden HP bis ×1,8.
const ZORN_SCHADEN := 0.58
const AUFLADUNG_SCHADEN := 0.9

var _verschluckt: Combatant = null
var _runden := 0        ## so viele ganze Runden steckt er noch drin
var _seit_runde := 0    ## Runde, in der er verschluckt wurde
var _frei_runde := 0    ## Runde, in der zuletzt jemand frei kam
var _zuege := 0         ## eigene Züge im Rachen bisher
var _letztes_opfer: Combatant = null
var _von_innen := false ## der laufende Treffer kommt aus dem Rachen
var _bonus_runde := 0   ## Taumel-Runde nach einem Bruch von innen, 0 = keine
var _kraft := {}        ## nur Sim: Held » Standfestigkeit seines letzten Angriffs ohne STAND_FAKTOR
var _kraft_jetzt := 0


func skills(stufe: int) -> Array[Skill]:
	return grund_skills(GrosseBosse.BOSSE[&"wurm"]["basis"], stufe, {"Trollzorn": ZORN_SCHADEN})


func zug_beginn(kaempfer: Combatant) -> void:
	_kraft_jetzt = 0
	if _verschluckt == null:
		return
	if kaempfer == boss:
		_schutz_abstreifen()
	elif kaempfer == _verschluckt and kampf.round_number > _seit_runde:
		var schaden := kampf.regel_schaden(kaempfer,
			maxi(1, roundi(kaempfer.max_hp * _naechster_schaden())), Enums.Element.POISON)
		_zuege += 1
		if schaden > 0:
			kampf.log_line.emit(Loc.pick("%s verliert im Rachen %d HP.", "%s loses %d HP in the maw.")
				% [kaempfer.display_name, schaden])


## Verschlucken kostet keinen Zug: Danach greift er wie üblich an.
func gegner_zug(handelnder: Combatant) -> bool:
	if handelnder == boss and _faellig():
		_verschlucken()
	return false


## Ohne Begleiter: Sie stünden zwischen der Party und dem Brechen, das den
## Verschluckten befreit.
func phase(_wer: Combatant, _nummer: int) -> int:
	return 0


func stand_verlust(angreifer: Combatant, ziel: Combatant, menge: int) -> int:
	if ziel != boss:
		return menge
	_kraft_jetzt += menge
	_von_innen = _verschluckt != null and angreifer == _verschluckt
	return menge * STAND_FAKTOR if _von_innen else menge


func nach_treffer(_angreifer: Combatant, _ziel: Combatant, _schaden: int) -> void:
	_von_innen = false


func nach_aktion(handelnder: Combatant) -> void:
	if handelnder.is_player and _kraft_jetzt > 0:
		# Der brechende Angriff zählt nur bis 0 mit und wäre zu klein.
		_kraft[handelnder] = _kraft_jetzt if boss.stand > 0 else maxi(_kraft_jetzt, int(_kraft.get(handelnder, 0)))
	_kraft_jetzt = 0


func schaden_faktor(angreifer: Combatant, ziel: Combatant, geplant: bool) -> float:
	if angreifer == boss and kampf.aufladung_bricht_los:
		return AUFLADUNG_SCHADEN
	if ziel != boss or _bonus_runde == 0 or boss.taumel_bis != _bonus_runde:
		return 1.0
	return TAUMEL_FAKTOR if (kampf.taumelt_geplant(boss) if geplant else kampf.taumelt(boss)) else 1.0


func gebrochen(wer: Combatant) -> void:
	if wer != boss:
		return
	_bonus_runde = boss.taumel_bis if _von_innen else 0
	if _von_innen:
		kampf.log_line.emit(Loc.pick("Bruch von innen: Im Taumeln erleidet %s %s-fachen statt %s-fachen direkten Schaden.",
			"Broken from within: while staggering, %s takes %s times instead of %s times the direct damage.")
			% [boss.display_name, _mal(Battle.TAUMEL_SCHADEN * TAUMEL_FAKTOR), _mal(Battle.TAUMEL_SCHADEN)])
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


## Am Helden steht, wie viel Prozent seiner HP der nächste Zugbeginn kostet; am
## Wurm in der Runde nach einem Bruch von innen der höhere Schaden.
func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer == boss and _bonus_runde > 0 and boss.taumel_bis == _bonus_runde \
			and (kampf.taumelt(boss) or kampf.taumelt_geplant(boss)):
		return {"art": &"rachen_bruch", "wert": roundi(Battle.TAUMEL_SCHADEN * TAUMEL_FAKTOR), "max": 0,
			"runden": 0, "warnung": false}
	if _verschluckt == null:
		return {}
	if kaempfer == boss:
		return {"art": &"rachen_boss", "wert": 0, "max": 0, "runden": _runden, "warnung": false}
	if kaempfer == _verschluckt:
		return {"art": &"rachen_held", "wert": roundi(_naechster_schaden() * 100.0), "max": 0,
			"runden": _runden, "warnung": true}
	return {}


## Anteil der Max-HP, den sein nächster Zugbeginn im Rachen kostet.
func _naechster_schaden() -> float:
	return SCHADEN_ANFANG + SCHADEN_MEHR * _zuege


## Maul leer, er steht (auch im Taumeln ist die Standfestigkeit 0), und es bliebe
## mindestens ein Held draußen.
func _faellig() -> bool:
	return _verschluckt == null and boss.is_alive() and boss.stand > 0 \
		and kampf.round_number >= ERSTES_AB_RUNDE and kampf.round_number > _frei_runde \
		and kampf.regel_helden().size() >= 2


func _verschlucken() -> void:
	var helden := kampf.regel_helden()
	helden.erase(_letztes_opfer)
	_verschluckt = helden[kampf.rng.randi_range(0, helden.size() - 1)]
	_letztes_opfer = _verschluckt
	_runden = RUNDEN
	_zuege = 0
	_seit_runde = kampf.round_number
	kampf._fx(&"waffe", boss, _verschluckt, {"fern": false})
	kampf.log_line.emit(Loc.pick("%s verschluckt %s! Im Rachen erreicht den Helden kein Gegner, ab der nächsten Runde kostet jeder eigene Zug erst %d %%, dann je %d %% mehr HP, und seine Treffer nehmen doppelt Standfestigkeit.",
		"%s swallows %s! No enemy can reach the hero in the maw, from the next round on the first own turn costs %d%% HP, each further one %d%% more, and the hero's hits take double poise.")
		% [boss.display_name, _verschluckt.display_name, roundi(SCHADEN_ANFANG * 100.0), roundi(SCHADEN_MEHR * 100.0)])
	_schutz_abstreifen()


## text enthält den Namen des Helden als %s.
func _freigeben(text: String) -> void:
	if _verschluckt == null:
		return
	kampf.log_line.emit(text % _verschluckt.display_name)
	_verschluckt = null
	_frei_runde = kampf.round_number
	_runden = 0


static func _mal(faktor: float) -> String:
	return Loc.zahl(faktor, 1).trim_suffix(",0").trim_suffix(".0")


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


# --- Balance-Sim -------------------------------------------------------------------

## Standfestigkeit, die ein Angriff dieses Helden nimmt: was der letzte nahm (an
## der Leiste zu sehen), vor dem ersten die Treffer seiner Waffe.
func _nimmt(held: Combatant) -> int:
	return int(_kraft.get(held, held.weapon_hit_count()))


## Erschöpft, betäubt, eingefroren: steht sichtbar am Helden.
static func _setzt_aus(held: Combatant) -> bool:
	return held.has_status(Enums.Status.EXHAUSTED) or held.has_status(Enums.Status.STUN) \
		or held.has_status(Enums.Status.FROZEN)


func sim_stand(angreifer: Combatant, ziel: Combatant, menge: int) -> int:
	return menge * STAND_FAKTOR if ziel == boss and angreifer == _verschluckt else menge


## Kann der Verschluckte ihn mit einem Schlag brechen, schlägt er zu, statt zu
## heilen oder zu verteidigen.
func sim_zuschlagen(held: Combatant) -> bool:
	return _verschluckt != null and held == _verschluckt and boss.stand > 0 \
		and boss.stand <= _nimmt(held) * STAND_FAKTOR


## Die anderen halten sich zurück, wenn er noch in dieser Runde brechen kann. Ist
## er schon durch, nur vor dem brechenden Schlag und nur, wenn er bis zu seinem
## nächsten Zug drin bleibt und ihn erlebt.
func sim_zurueckhalten(held: Combatant) -> bool:
	if _verschluckt == null or held == _verschluckt or boss.stand <= 0:
		return false
	var wartet := kampf._queue.has(_verschluckt)
	var kommt_dran := wartet and not _setzt_aus(_verschluckt)
	if kommt_dran and boss.stand <= _nimmt(_verschluckt) * STAND_FAKTOR:
		return true
	if boss.stand > _nimmt(held):
		return false
	if kommt_dran:
		return true
	var runden := 1 if wartet or not _setzt_aus(_verschluckt) else 2
	return _runden > runden and float(_verschluckt.hp) / _verschluckt.max_hp > _naechster_schaden() * runden
