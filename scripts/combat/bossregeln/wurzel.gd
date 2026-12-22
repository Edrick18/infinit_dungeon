extends BossRegel
## Kampfregel des Wurzelvaters (GrosseBosse, Ebene 90), „Dornenrinde“: Verliert
## er in einer Runde durch direkte Treffer mehr als die Grenze, kommt die Hälfte
## des Überschusses am Rundenende als ein Schlag auf die Party zurück. Im
## Taumeln zählt sein Schaden nicht mit, Brand, Gift und Blutung nie.
##
## Gerechnet wird in Prozent, nicht in HP: Auf Stufe 42 hat er rund 33 000 HP,
## ein Held rund 1400 bis 3100. 1 % der Boss-HP ist damit so viel wie knapp 18 %
## der HP eines mittleren Helden (HELDEN_PROZENT). Dieser Betrag verteilt sich
## gleichmäßig auf die lebenden Helden.
##
## Weniger Helden richten weniger Schaden an, deshalb sinkt die Grenze mit ihrer
## Zahl. Sie steht zu Rundenbeginn fest: Fällt jemand, gilt die kleinere erst in
## der nächsten Runde.

const GRENZE_PROZENT: Array[int] = [4, 7, 10, 12]  ## Prozent der Boss-HP je Runde, bei 1, 2, 3, 4 lebenden Helden
const ANTEIL := 0.5            ## so viel vom Überschuss kommt zurück
const HELDEN_PROZENT := 16.0   ## 1 % der Boss-HP, umgerechnet in Prozent der HP eines Helden
const DECKEL_PROZENT := 25.0   ## höchstens je Held und Runde, Prozent seiner Max-HP
const SIM_VORSICHT := 0.75     ## Sim: ab diesem Teil der Grenze hält sich die Party zurück

var _verloren := 0  ## direkter Schaden dieser Runde
var _grenze := 0    ## Grenze dieser (zwischen zwei Runden: der kommenden) Runde in Prozent


func kampfstart() -> void:
	_grenze = _grenze_jetzt()


func rundenbeginn() -> void:
	_verloren = 0
	_grenze = _grenze_jetzt()


func nach_treffer(angreifer: Combatant, ziel: Combatant, schaden: int) -> void:
	if ziel == boss and schaden > 0 and angreifer.is_player and not kampf.taumelt(boss):
		_verloren += schaden


func rundenende() -> void:
	var verloren := _verloren
	_verloren = 0
	if boss.is_alive() and _zu_viel(verloren):
		_dornen(100.0 * verloren / boss.max_hp)
	_grenze = _grenze_jetzt()


func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive():
		return {}
	# Aufgerundet: Die Zahl liegt genau dann über der Grenze, wenn die Dornen treffen.
	return {"art": &"dornen", "wert": ceili(100.0 * _verloren / boss.max_hp), "max": _grenze,
		"runden": 0, "warnung": _zu_viel(_verloren)}


## Im Taumeln alles auf den Wurzelvater, kurz vor der Grenze lieber auf seine
## Begleiter.
func sim_ziel(_held: Combatant) -> Combatant:
	if not boss.is_alive():
		return null
	if kampf.taumelt(boss):
		return boss
	if _sim_genug():
		for gegner in kampf._living(kampf.enemies):
			if gegner != boss:
				return gegner
	return null


## Kurz vor der Grenze und niemand sonst da: Kraft für das Taumeln sammeln.
func sim_zurueckhalten(held: Combatant) -> bool:
	return _sim_genug() and sim_ziel(held) == null


func _sim_genug() -> bool:
	return boss.is_alive() and not kampf.taumelt(boss) \
		and 100.0 * _verloren >= SIM_VORSICHT * _grenze * boss.max_hp


func _grenze_jetzt() -> int:
	return GRENZE_PROZENT[clampi(kampf.regel_helden().size(), 1, GRENZE_PROZENT.size()) - 1]


func _zu_viel(verloren: int) -> bool:
	return verloren * 100 > _grenze * boss.max_hp


## Ein Schlag auf alle lebenden Helden, Schilde fangen ihn wie jeden Schaden ab.
func _dornen(prozent: float) -> void:
	var helden := kampf.regel_helden()
	if helden.is_empty():
		return
	var je_held := minf(DECKEL_PROZENT, (prozent - _grenze) * ANTEIL * HELDEN_PROZENT / helden.size())
	var treffer: Array[String] = []
	for held in helden:
		var schaden := kampf.regel_schaden(held, maxi(1, roundi(held.max_hp * je_held / 100.0)))
		treffer.append("%s %d" % [held.display_name, schaden])
	kampf.log_line.emit(Loc.pick("Dornenrinde: %s verlor in dieser Runde %s %% seiner HP, die Grenze liegt bei %d %%. Schaden der Dornen: %s.",
		"Thorn bark: %s lost %s%% of his HP this round, the limit is %d%%. Thorn damage: %s.")
		% [boss.display_name, Loc.zahl(prozent), _grenze, ", ".join(treffer)])
	for held in helden:
		if not held.is_alive():
			kampf.log_line.emit(Loc.pick("%s geht zu Boden!", "%s goes down!") % held.display_name)
