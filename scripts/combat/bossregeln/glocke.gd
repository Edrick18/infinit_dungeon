extends BossRegel
## Kampfregel des Glockenwächters (GrosseBosse, Ebene 75), „Glockenschlag“:
## Jeder Zugbeginn, an dem er weder aussetzt noch gebrochen ist, ist ein Schlag.
## Im Taumeln nimmt er je Schlag dreifachen direkten Schaden (1 Schlag ×3 …
## 4 Schläge ×12), danach zählt er neu. Ab der Runde nach dem vierten Schlag handelt er
## zweimal je Runde.
##
## Die Party entscheidet jede Runde: jetzt brechen oder die Standfestigkeit
## stehen lassen und auf einen Schlag mehr warten. Damit die Wette offen bleibt,
## hat er keine Aufladung (der doppelte Zug steht an ihrer Stelle), keine Züge
## ohne Wirkung und in allen Phasen dieselbe Stärke: Kein einzelner Treffer ohne
## Krit soll einen vollen Tank fällen.

const SCHLAEGE_MAX := 4      ## so viele zählen, ab hier handelt er zweimal je Runde
const KEINE_AUFLADUNG := 99  ## Pause bis zur Aufladung, je eigenem Zug neu gesetzt

var _schlaege := 0
var _gebrochen := false      ## vom Bruch bis zum Ende des Taumelns stehen die Schläge
var _zusatz_steht := false   ## diese Runde begann mit einem zweiten Zug am Ende der Zugfolge


## Nur die Angriffe mit der Waffe: Er hat keine Zauberkraft, „Beben“ richtete
## keinen Schaden an, Steinhaut und Granitwall wären verschenkte Züge.
func skills(stufe: int) -> Array[Skill]:
	return grund_skills(GrosseBosse.BOSSE[&"glocke"]["basis"], stufe, {}) \
		.filter(func(skill: Skill) -> bool: return skill.has_source(Enums.SkillSource.WEAPON))


func kampfstart() -> void:
	boss.charge_cooldown = KEINE_AUFLADUNG


func zug_beginn(kaempfer: Combatant) -> void:
	if kaempfer != boss:
		return
	boss.charge_cooldown = KEINE_AUFLADUNG
	# Betäubt, eingefroren oder taumelnd (Battle._process_turn_start). Er setzt
	# die ganze Runde aus: Die Betäubung ist nach diesem Zugbeginn abgelaufen
	# und hielte den zweiten Zug nicht mehr auf.
	if boss.get_meta(&"setzt_aus", false):
		_zusatz_streichen()
		return
	if _gebrochen or boss.stand <= 0 or _schlaege >= SCHLAEGE_MAX:
		return
	_schlaege += 1
	kampf._fx(&"status", boss, boss, {"status": Enums.Status.ATK_UP})
	var zeile := Loc.pick("Die Glocke schlägt: %d von %d.", "The bell tolls: %d of %d.") % [_schlaege, SCHLAEGE_MAX]
	if _schlaege >= SCHLAEGE_MAX:
		zeile += Loc.pick(" Ab der nächsten Runde handelt %s zweimal je Runde.",
			" From the next round on, %s acts twice per round.") % boss.display_name
	kampf.log_line.emit(zeile)


func zusatzzuege(geplant: bool) -> Array[Combatant]:
	var zuege: Array[Combatant] = []
	if _schlaege >= SCHLAEGE_MAX and not _gebrochen and boss.is_alive():
		zuege.append(boss)
	if not geplant:
		_zusatz_steht = not zuege.is_empty()
	return zuege


## battle.gd rechnet im Taumeln schon ×3 (TAUMEL_SCHADEN), hier kommt die Zahl
## der Schläge dazu. Ohne Schlag bleibt es beim Dreifachen.
func schaden_faktor(_angreifer: Combatant, ziel: Combatant, geplant: bool) -> float:
	if ziel == boss and (kampf.taumelt_geplant(boss) if geplant else kampf.taumelt(boss)):
		return maxi(1, _schlaege)
	return 1.0


func gebrochen(wer: Combatant) -> void:
	if wer != boss:
		return
	_gebrochen = true
	_zusatz_streichen()
	kampf.log_line.emit(Loc.pick("Schläge bisher: %d. Im Taumeln nimmt %s %d-fachen direkten Schaden.",
		"Tolls so far: %d. While staggered, %s takes %d times the direct damage.")
		% [_schlaege, boss.display_name, roundi(Battle.TAUMEL_SCHADEN) * maxi(1, _schlaege)])


## Die Phasen rufen wie üblich einen Begleiter, stärken ihn aber nicht.
func phase(wer: Combatant, _nummer: int) -> int:
	if wer == boss:
		boss.statuses.erase(boss.get_status(Enums.Status.ATK_UP))
	return -1


func rundenende() -> void:
	if boss.is_alive() and kampf.taumelt(boss):
		_gebrochen = false
		_schlaege = 0


func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive():
		return {}
	return {"art": &"schlag", "wert": _schlaege, "max": SCHLAEGE_MAX, "runden": 0,
		"warnung": _schlaege >= SCHLAEGE_MAX}


# --- Balance-Sim: eine Party, die die Regel kennt --------------------------------

## Beim Warten auf Begleiter schlagen, im Taumeln und mit vollen Schlägen auf ihn.
func sim_ziel(held: Combatant) -> Combatant:
	if not boss.is_alive():
		return null
	if kampf.taumelt(boss):
		return boss
	if _warten(held):
		return null if _trifft_alle(held) else _begleiter()
	return boss if _schlaege >= SCHLAEGE_MAX else null


func sim_zurueckhalten(held: Combatant) -> bool:
	return _warten(held) and sim_ziel(held) == null


## Beim Warten auch keine Schwächung, die ihn trifft.
func sim_schonen(held: Combatant) -> bool:
	return _warten(held)


## Der Bruch ist in dieser Runde zu schaffen, und er hat volle Schläge: brechen statt
## stärken oder verteidigen.
func sim_brechen(held: Combatant) -> bool:
	if not boss.is_alive() or boss.stand <= 0 or kampf.taumelt(boss) or _schlaege < SCHLAEGE_MAX:
		return false
	var treffer := 1
	for wer in kampf._queue:
		if wer != held and wer.is_player and not wer.is_summon and wer.is_alive():
			treffer += 1
	return treffer >= boss.stand


## Der Angriff dieses Helden könnte ihn brechen, und es fehlen noch Schläge.
func _warten(held: Combatant) -> bool:
	return boss.is_alive() and boss.stand > 0 and not _gebrochen and not kampf.taumelt(boss) \
		and _schlaege < SCHLAEGE_MAX and boss.stand <= _hoechster_verlust(held)


func _hoechster_verlust(held: Combatant) -> int:
	var beste := held.weapon_hit_count()
	for skill in held.skills:
		if Battle.ki_rolle(skill) in [&"heilen", &"helfen"] or not skill.is_valid(held) or held.mp < skill.get_mp_cost(held):
			continue
		var element := skill.get_element()
		beste = maxi(beste, skill.treffer() * (2 if element != null and boss.element_faktor(element.element) > 1.0 else 1))
	return beste


static func _trifft_alle(held: Combatant) -> bool:
	for skill in held.skills:
		if skill.get_form() == Enums.SkillForm.AOE and Battle.ki_rolle(skill) not in [&"heilen", &"helfen"]:
			return true
	return false


func _begleiter() -> Combatant:
	for gegner in kampf._living(kampf.enemies):
		if gegner != boss:
			return gegner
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
