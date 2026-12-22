extends BossRegel
## Kampfregel des Laternenhirschs (GrosseBosse, Ebene 120), „Irrlicht“: Ab dem
## Ende der ersten Runde trägt ein Held das Irrlicht und verliert an jedem
## eigenen Zugbeginn HP. Am Rundenende springt es zum gesündesten anderen Helden
## und steigt eine Stufe; ist der Träger allein, bleibt es bei ihm und steigt
## trotzdem. Brechen löscht es für die Taumelrunde, danach beginnt es wieder bei
## Stufe 1. Ohne den Hirsch gibt es kein Irrlicht.
##
## Phasen wie üblich mit einem Begleiter: Treffer auf ihn fehlen beim Brechen.

const HP_JE_STUFE := 0.05   ## Anteil der Max-HP je Stufe und Zugbeginn, lässt 1 HP
const STUFE_MAX := 5
const WARNUNG_AB := 3       ## ab dieser Stufe warnt die Anzeige
const SIM_BRECHEN_AB := 3   ## Sim: ab dieser Stufe gehen alle auf den Hirsch

var _traeger: Combatant = null
var _stufe := 0   ## 0 = gerade kein Irrlicht


func zug_beginn(kaempfer: Combatant) -> void:
	var k := kampf
	if k == null or _traeger == null or kaempfer != _traeger:
		return
	var schaden := k.regel_schaden(kaempfer, maxi(1, roundi(kaempfer.max_hp * HP_JE_STUFE * _stufe)),
		Enums.Element.HOLY, true)
	if schaden > 0:
		k.log_line.emit(Loc.pick("Das Irrlicht nimmt %s %d HP.", "The will-o'-wisp drains %s for %d HP.")
			% [kaempfer.display_name, schaden])


func gebrochen(wer: Combatant) -> void:
	if wer == boss:
		_erlischt()


func tod(wer: Combatant) -> bool:
	if wer == boss:
		_erlischt()
	return false


func rundenende() -> void:
	var k := kampf
	if k == null or boss == null or not boss.is_alive():
		return
	# Gebrochen: Die nächste Runde ist die Taumelrunde.
	if boss.taumel_bis > k.round_number:
		return
	var neuer := _gesuendester(k.regel_helden())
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


## Der lebende Held mit dem höchsten HP-Anteil, bei Gleichstand der vordere. Den
## bisherigen Träger nur, wenn sonst keiner mehr lebt.
func _gesuendester(helden: Array[Combatant]) -> Combatant:
	var bester: Combatant = null
	for held in helden:
		if held == _traeger:
			continue
		if bester == null or float(held.hp) / held.max_hp > float(bester.hp) / bester.max_hp:
			bester = held
	if bester == null and not helden.is_empty():
		return helden[0]
	return bester


func _erlischt() -> void:
	if _stufe == 0:
		return
	_traeger = null
	_stufe = 0
	var k := kampf
	if k != null:
		k.log_line.emit(Loc.pick("Das Irrlicht erlischt.", "The will-o'-wisp goes out."))


# --- Balance-Sim --------------------------------------------------------------

## Brechen setzt das Irrlicht zurück: ab SIM_BRECHEN_AB und solange der Hirsch
## taumelt auf ihn, sonst freie Wahl, auch auf Begleiter. Zurückhalten ändert
## am Sprung nichts, deshalb bleibt sim_zurueckhalten bei der Vorgabe.
func sim_ziel(_held: Combatant) -> Combatant:
	var k := kampf
	if k == null or boss == null or not boss.is_alive():
		return null
	return boss if _stufe >= SIM_BRECHEN_AB or k.taumelt(boss) else null
