extends BossRegel
## Kampfregel des Laternenhirschs (GrosseBosse, Ebene 120), „Irrlicht“: Ab dem
## Ende der ersten Runde trägt ein Held das Irrlicht. Der Hirsch jagt den Träger:
## Seine Einzelangriffe gehen auf ihn (Provozieren geht vor), Flächenangriffe und
## die Aufladung treffen weiter alle. Dafür richten die direkten Treffer des
## Trägers je Stufe mehr Schaden an.
##
## Wer es trägt, bestimmt die Party: Am Rundenende springt es zu dem Helden, der
## sich in der Runde zuletzt konzentriert hat. Konzentriert sich niemand, bleibt
## es. Am Anfang und nach dem Tod des Trägers sucht es sich selbst einen Helden.
## Jede Runde steigt es um eine Stufe; mit dem Ende der Taumelrunde erlischt es
## und beginnt eine Runde später wieder bei Stufe 1.
##
## Phasen rufen wie üblich einen Begleiter (er beachtet das Irrlicht nicht), machen
## den Hirsch aber nicht stärker: Er schlägt von Anfang an voll zu. So ist er
## gefährlich, ohne dass seine letzten Treffer einen vollen Tank fällen.

const STAND := 14              ## Standfestigkeit, sonst Battle.STAND_PUNKTE
const KRAFT_JE_STUFE := 0.15   ## mehr direkter Schaden des Trägers je Stufe
const STUFE_MAX := 5
const WARNUNG_AB := 3         ## ab dieser Stufe warnt die Anzeige
## Seine härtesten Hiebe, gedämpft: Kein Treffer ohne Krit fällt einen vollen Tank.
const AUFLADUNG_SCHADEN := 0.6
const HIEBE := {"Verfluchthufschlag": 0.85, "Geweihstoß": 0.85, "Hufstampfer": 0.92}
const SIM_BRUCH_NAH := 5      ## Sim: ab so wenig Standfestigkeit holt es sich der Schläger
const SIM_WECHSEL_AB := 1.3   ## Sim: so viel zäher muss ein anderer sein, damit sich der Zug lohnt

var _traeger: Combatant = null
var _stufe := 0                    ## 0 = gerade kein Irrlicht
var _gerufen: Combatant = null     ## wer sich in dieser Runde zuletzt konzentriert hat


func skills(stufe: int) -> Array[Skill]:
	return grund_skills(GrosseBosse.BOSSE[&"hirsch"]["basis"], stufe, HIEBE)


func kampfstart() -> void:
	boss.stand_max = STAND
	boss.stand = STAND


func rundenbeginn() -> void:
	_gerufen = null


func konzentriert(wer: Combatant) -> void:
	if wer.is_player and not wer.is_summon:
		_gerufen = wer


func bevorzugtes_ziel(angreifer: Combatant, ziele: Array[Combatant]) -> Combatant:
	return _traeger if angreifer == boss and _traeger != null and ziele.has(_traeger) else null


func schaden_faktor(angreifer: Combatant, _ziel: Combatant, _geplant: bool) -> float:
	if angreifer == boss and kampf.aufladung_bricht_los:
		return AUFLADUNG_SCHADEN
	return 1.0 + KRAFT_JE_STUFE * _stufe if _traeger != null and angreifer == _traeger else 1.0


func phase(wer: Combatant, _nummer: int) -> int:
	if wer == boss:
		boss.statuses.erase(boss.get_status(Enums.Status.ATK_UP))
	return -1


func tod(wer: Combatant) -> bool:
	if wer == boss:
		_erlischt()
	return false


func rundenende() -> void:
	var k := kampf
	if k == null or boss == null or not boss.is_alive():
		return
	if k.taumelt(boss):
		_erlischt()
		return
	var neuer := _naechster(k)
	if neuer == null:
		return
	var zeile := Loc.pick("Das Irrlicht springt zu %s (Stufe %d).", "The will-o'-wisp leaps to %s (stage %d).")
	if _stufe == 0:
		zeile = Loc.pick("Ein Irrlicht heftet sich an %s (Stufe %d).", "A will-o'-wisp clings to %s (stage %d).")
	elif neuer == _traeger:
		zeile = Loc.pick("Das Irrlicht bleibt bei %s (Stufe %d).", "The will-o'-wisp stays with %s (stage %d).")
	_traeger = neuer
	_stufe = mini(_stufe + 1, STUFE_MAX)
	k.log_line.emit(zeile % [neuer.display_name, _stufe])


func anzeige(kaempfer: Combatant) -> Dictionary:
	if _traeger == null or kaempfer != _traeger or not kaempfer.is_alive():
		return {}
	return {"art": &"irrlicht", "wert": _stufe, "max": STUFE_MAX, "runden": 0,
		"warnung": _stufe >= WARNUNG_AB}


## Wer sich zuletzt konzentriert hat, sonst der bisherige Träger, sonst irgendein Held.
func _naechster(k: Battle) -> Combatant:
	for held: Combatant in [_gerufen, _traeger]:
		if held != null and held.is_alive():
			return held
	var helden := k.regel_helden()
	return helden[k.rng.randi_range(0, helden.size() - 1)] if not helden.is_empty() else null


func _erlischt() -> void:
	if _stufe == 0:
		return
	_traeger = null
	_stufe = 0
	var k := kampf
	if k != null:
		k.log_line.emit(Loc.pick("Das Irrlicht erlischt.", "The will-o'-wisp goes out."))


# --- Balance-Sim --------------------------------------------------------------
# Die Party liest nur, was am Bildschirm steht: Träger, Standfestigkeit, HP,
# Zustände. Solange kein Bruch ansteht, trägt es, wer am meisten aushält. Ist die
# Standfestigkeit fast leer, holt es sich der stärkste Schläger für das Taumeln.

var _sim_runde := -1
var _sim_rufer: Combatant = null


func sim_ziel(_held: Combatant) -> Combatant:
	var k := kampf
	if k == null or boss == null or not boss.is_alive():
		return null
	return boss if k.taumelt(boss) or _bruch_nah() else null


func sim_zurueckhalten(held: Combatant) -> bool:
	return held == _rufer()


## Hat der Schläger es (oder holt er es sich), ruft es ihm keiner mehr weg.
func sim_nicht_konzentrieren(held: Combatant) -> bool:
	var rufer := _rufer()
	var schlaeger := _schlaeger()
	return held != rufer and held != schlaeger \
		and (rufer == schlaeger or (_traeger == schlaeger and _bruch_nah()))


func _bruch_nah() -> bool:
	return boss.stand <= SIM_BRUCH_NAH


## Wer es in dieser Runde zu sich rufen soll, null = keiner. Einmal je Runde
## entschieden, vor dem ersten Zug eines Helden, wie in der Befehlsphase.
func _rufer() -> Combatant:
	var k := kampf
	if _sim_runde == k.round_number:
		return _sim_rufer
	_sim_runde = k.round_number
	_sim_rufer = null
	if k.taumelt(boss):
		return null
	var koennen: Array[Combatant] = []
	for held in k.regel_helden():
		if (held == k._am_zug or k._queue.has(held)) and not held.has_status(Enums.Status.EXHAUSTED) \
				and not held.has_status(Enums.Status.STUN) and not held.has_status(Enums.Status.FROZEN):
			koennen.append(held)
	var schlaeger := _schlaeger()
	if _bruch_nah() and (schlaeger == _traeger or koennen.has(schlaeger)):
		_sim_rufer = schlaeger if schlaeger != _traeger else null
		return _sim_rufer
	var zaehester: Combatant = null
	for held in koennen:
		if zaehester == null or _haelt_aus(held) > _haelt_aus(zaehester):
			zaehester = held
	if zaehester != null and zaehester != _traeger and (_traeger == null or not _traeger.is_alive()
			or _haelt_aus(zaehester) > SIM_WECHSEL_AB * _haelt_aus(_traeger)):
		_sim_rufer = zaehester
	return _sim_rufer


## Der Held mit dem dicksten Schlag nach den Werten auf seinem Bogen.
func _schlaeger() -> Combatant:
	var bester: Combatant = null
	for held in kampf.regel_helden():
		if bester == null or _wucht(held) > _wucht(bester):
			bester = held
	return bester


static func _wucht(held: Combatant) -> float:
	return maxf(held.weapon_damage() + held.stat(&"strength"), held.spell_damage() + held.stat(&"intelligence")) \
		* (Combatant.AXT_WUCHT if held.weapon_family() == &"axt" else 1.0)


## Wie viele gewöhnliche Hiebe des Hirsches der Held noch übersteht.
func _haelt_aus(held: Combatant) -> float:
	return float(held.hp) / maxf(1.0, kampf.preview_mitigated(boss, held,
		float(boss.weapon_damage() + boss.stat(&"strength")), Enums.DamageAxis.PHYSICAL, boss.weapon_subtypes()))
