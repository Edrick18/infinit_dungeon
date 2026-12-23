extends BossRegel
## Kampfregel des Wurzelvaters (GrosseBosse, Ebene 90), „Dornenrinde“: Ein
## Angriff ist hier alles, was ein Zug ihm an direktem Schaden zufügt. Liegt das
## über der Grenze, trifft der Überschuss den Angreifer. Bleibt es darunter,
## nimmt der Angriff STAND_BONUS Standfestigkeit zusätzlich. Gebrochen und im
## Taumeln gilt beides nicht, für Brand, Gift und Blutung nie.
##
## So stehen jedem Helden drei Befehle offen: schwach angreifen und brechen
## helfen, stark angreifen und die Dornen hinnehmen, oder Kraft für das Taumeln
## sammeln. Beschwörungen bekommen den Bonus nicht: Sie blieben immer unter der
## Grenze und brächen ihn ohne Entscheidung. Springt Überschuss von einem
## besiegten Begleiter auf ihn über, zählt das nicht als Angriff.
##
## Die Grenze gilt je Angriff und nicht je Runde: Wer befiehlt, vergleicht sie
## mit der Schadensvorschau an seinem Ziel. Deshalb steht sie in HP da und ist
## für jede Heldenzahl gleich, sie wächst nur mit dem Level. Krits und
## Schwachstellen zählen einfach, denn die Vorschau kennt sie nicht
## (Battle.treffer_mult).
##
## Mit dem Bonus wäre er bei der üblichen Standfestigkeit nach vier Angriffen
## gebrochen, also in jeder Runde. Deshalb hat er mehr: Vier Helden brauchen
## zwei volle Runden unter der Grenze (STAND).
##
## Gewertet wird erst nach dem ganzen Zug: Vorher steht nicht fest, ob ein
## Angriff mit mehreren Treffern unter der Grenze bleibt. Nur ein Echo zählt für sich.

const GRENZE := 0.005        ## Anteil seiner Max-HP je Angriff, wenn die Party auf seinem Level ist
const GRENZE_JE_LEVEL := 0.06  ## … und so viel mehr (Anteil davon) je Level darüber: Leveln soll helfen
const GRENZE_MIN := 0.5      ## unter seinem Level sinkt sie höchstens auf diesen Anteil
const GRENZE_STUFE := 50     ## gerundet auf diese Schrittweite, damit sie sich leicht vergleicht
const STAND_BONUS := 2       ## Standfestigkeit zusätzlich je Angriff bis zur Grenze
const STAND := 22            ## Standfestigkeit, sonst Battle.STAND_PUNKTE
const DORNEN_DECKEL := 0.5   ## höchstens dieser Anteil der Max-HP des Angreifers je Angriff
## Der „Zermalmende Prankenhieb“ (Wucht, ×1,5) fiele sonst einen vollen Tank ohne Krit.
const HIEB_SCHADEN := 0.65
const AUFLADUNG_SCHADEN := 0.95  ## … und seine Aufladung fast auch

var _angreifer: Combatant = null  ## wer im laufenden Zug getroffen hat
var _schaden := 0                 ## … und wie viel, Krits einfach gezählt
var _stand := 0                   ## Standfestigkeit, die seine Treffer nehmen


## Die Skills des Grundtyps, nur der schwere Prankenhieb ist schwächer.
func skills(stufe: int) -> Array[Skill]:
	return grund_skills(GrosseBosse.BOSSE[&"wurzel"]["basis"], stufe, {"Zermalmender Prankenhieb": HIEB_SCHADEN})


func kampfstart() -> void:
	boss.stand_max = STAND
	boss.stand = STAND


## Die Treffer eines Zugs werden erst in nach_aktion gewertet.
func stand_verlust(_wer: Combatant, ziel: Combatant, menge: int) -> int:
	if ziel != boss:
		return menge
	_stand += menge
	return 0


func nach_treffer(angreifer: Combatant, ziel: Combatant, schaden: int) -> void:
	if ziel != boss or schaden <= 0 or not angreifer.is_player or not _rinde():
		return
	_angreifer = angreifer
	_schaden += roundi(schaden / maxf(1.0, kampf.treffer_mult))


func nach_aktion(_handelnder: Combatant) -> void:
	_werten(STAND_BONUS)


## Ein Echo zündet vor diesem Haken, am Zugbeginn. Es zählt für sich und nicht zum
## Angriff, den der Held gleich befiehlt: Die Vorschau zeigt nur den. Den Bonus gab
## es schon für den ersten Schlag.
func zug_beginn(_kaempfer: Combatant) -> void:
	_werten(0)


func _werten(bonus: int) -> void:
	var held := _angreifer
	var schaden := _schaden
	var stand := _stand
	_angreifer = null
	_schaden = 0
	_stand = 0
	if held == null or not _rinde():
		return
	var ueber := schaden - grenze()
	if ueber > 0:
		_dornen(held, ueber)
	elif not held.is_summon:
		stand += bonus
	kampf.stand_senken(boss, stand, held)


func schaden_faktor(angreifer: Combatant, _ziel: Combatant, _geplant: bool) -> float:
	return AUFLADUNG_SCHADEN if angreifer == boss and kampf.aufladung_bricht_los else 1.0


func anzeige(kaempfer: Combatant) -> Dictionary:
	if kaempfer != boss or not boss.is_alive() or kampf.taumelt_geplant(boss):
		return {}
	return {"art": &"dornen", "wert": 0, "max": grenze(), "runden": 0, "warnung": false}


## So viel direkter Schaden je Angriff bleibt ohne Dornen. Es zählt das höchste
## Level der Party, auch das eines gefallenen Helden: Die Grenze steht im
## ganzen Kampf fest.
func grenze() -> int:
	var level := 1
	for held in kampf.players:
		if not held.is_summon:
			level = maxi(level, held.level)
	var faktor := maxf(GRENZE_MIN, 1.0 + GRENZE_JE_LEVEL * (level - boss.level))
	return maxi(1, roundi(boss.max_hp * GRENZE * faktor / GRENZE_STUFE) * GRENZE_STUFE)


## Ohne den Bonus unter der Grenze, den rechnet der Rundenplan der Sim selbst.
func sim_stand(_angreifer: Combatant, _ziel: Combatant, menge: int) -> int:
	return menge


## Im Taumeln alles auf den Wurzelvater.
func sim_ziel(_held: Combatant) -> Combatant:
	return boss if boss.is_alive() and kampf.taumelt(boss) else null


## Steht er, und gilt die Rinde damit? Gebrochen und im Taumeln nicht.
func _rinde() -> bool:
	return boss.is_alive() and boss.stand > 0 and not kampf.taumelt(boss)


func _dornen(held: Combatant, ueber: int) -> void:
	var schaden := kampf.regel_schaden(held, mini(ueber, roundi(held.max_hp * DORNEN_DECKEL)))
	if schaden <= 0:
		return
	kampf.log_line.emit(Loc.pick("Dornenrinde: Der Angriff liegt %d Schaden über der Grenze von %d. %s verliert %d HP.",
		"Thorn bark: the attack is %d damage above the limit of %d. %s loses %d HP.")
		% [ueber, grenze(), held.display_name, schaden])
	if not held.is_alive():
		kampf.log_line.emit(Loc.pick("%s geht zu Boden!", "%s goes down!") % held.display_name)
